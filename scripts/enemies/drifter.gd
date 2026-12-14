class_name Drifter
extends CharacterBody3D
## Drifter (docs/05-enemies-director.md): slow and shambling. When a noise goes off inside its
## hearing range (a pulse or a gunshot, Events.noise_made), it walks to where the noise started,
## not to where the player is now. Pulse, then move. A pulse that touches it tags it red (PulseTag
## child). Shots hurt it and stagger it (it slows to a crawl for a moment); at zero health it
## bursts into red dots and is freed.
## The passive sweep gives you away to a Drifter it paints (so only within the sweep's reach, with
## nothing in between): it growls and walks to where you stood, as if it heard you. Drifters the
## sweep doesn't reach never notice it. Turn the sweep off to sneak.
## Up close it senses the player without a sound (within sense_radius_m, with a clear line) and
## shuffles straight at them. In reach it winds up (a rising snarl, attack_windup_s), then strikes:
## if the player is still within attack_reach_m they take attack_damage, and either way its whole
## body flashes in red so you see what swung at you. Step back during the wind-up to dodge; a shot
## during it staggers the Drifter and cancels the strike. Then it recovers, and heads for wherever
## the player is now.
## Sound (placeholder, 3D, heard from the player): a moan every few seconds, a higher growl when it
## hears a noise, a death cry that outlives the body. Often heard before it is seen.
## Tuning: data/enemies.json "drifter"; sound in data/audio.json (drifter_*).

enum State { IDLE, INVESTIGATING, CHASING, WINDUP, RECOVERING }

const ENEMY_GROUP: StringName = &"enemy"
const DATA_FILE: String = "enemies"
const DATA_KEY: String = "drifter."
## Treat a path waypoint as reached at this fraction of the arrive distance.
const WAYPOINT_FRACTION: float = 0.5
const MIN_STEER_M: float = 0.05
const AUDIO_FILE: String = "audio"
const MOAN: AudioStream = preload("res://assets/audio/sfx/drifter_moan.wav")
const DEATH_CRY: AudioStream = preload("res://assets/audio/sfx/drifter_death.wav")
const ATTACK_SNARL: AudioStream = preload("res://assets/audio/sfx/drifter_attack.wav")
## Line-of-sight checks run between chests at this height. Only the world (layer 1) blocks them.
const CHEST_HEIGHT_M: float = 1.0
const SIGHT_MASK: int = 1 << 0
## Height of the voice above the Drifter's feet.
const VOICE_HEIGHT_M: float = 1.5

var move_speed: float
var acceleration: float
var turn_speed_rad: float
var arrive_distance: float
var hearing_mult: float
var max_health: float
var stagger_s: float
var stagger_speed_mult: float
var death_burst_points: int
var death_burst_lifetime: float
var sense_radius: float
var attack_range: float
var attack_reach: float
var attack_windup: float
var attack_recover: float
var attack_damage: float
var strike_shell_points: int
var strike_shell_lifetime: float
var reacts_to_sweep: bool

var state: State = State.IDLE
## Where the last pulse it heard started.
var target_position: Vector3 = Vector3.ZERO
## Noises heard so far (tests and debug).
var heard_count: int = 0
var health: float = 0.0
var dead: bool = false
## Seconds of stagger left; it moves at stagger_speed_mult while this is above zero.
var stagger_left: float = 0.0
## Sound counters, for tests and debugging.
var moans_played: int = 0
var alerts_played: int = 0
## Attack counters, for tests and debugging.
var attacks_started: int = 0
var attacks_landed: int = 0
var attacks_missed: int = 0
var attacks_interrupted: int = 0
## Times the passive sweep gave the player away to it.
var sweep_alerts: int = 0

var _gravity: float
## Our own waypoint cursor into _path; it only moves forward (see _next_flat_waypoint).
var _path: PackedVector3Array = PackedVector3Array()
var _waypoint: int = 0
var _voice: AudioStreamPlayer3D
var _moan_left: float = 0.0
var _moan_min: float
var _moan_max: float
var _alert_pitch: float
var _pitch_variation: float
var _attack_voice: AudioStreamPlayer3D
## Seconds left in WINDUP or RECOVERING.
var _state_left: float = 0.0
var _player: Player
var _sight_query: PhysicsRayQueryParameters3D

@onready var _agent: NavigationAgent3D = $NavigationAgent3D
@onready var tag: PulseTag = $PulseTag


func _ready() -> void:
	add_to_group(ENEMY_GROUP)
	move_speed = Data.num(DATA_FILE, DATA_KEY + "move_speed_mps")
	acceleration = Data.num(DATA_FILE, DATA_KEY + "acceleration_mps2")
	turn_speed_rad = deg_to_rad(Data.num(DATA_FILE, DATA_KEY + "turn_speed_deg_s"))
	arrive_distance = Data.num(DATA_FILE, DATA_KEY + "arrive_distance_m")
	hearing_mult = Data.num(DATA_FILE, DATA_KEY + "hearing_radius_mult")
	max_health = Data.num(DATA_FILE, DATA_KEY + "max_health")
	stagger_s = Data.num(DATA_FILE, DATA_KEY + "stagger_s")
	stagger_speed_mult = Data.num(DATA_FILE, DATA_KEY + "stagger_speed_mult")
	death_burst_points = Data.integer(DATA_FILE, DATA_KEY + "death_burst_points")
	death_burst_lifetime = Data.num(DATA_FILE, DATA_KEY + "death_burst_lifetime_s")
	sense_radius = Data.num(DATA_FILE, DATA_KEY + "sense_radius_m")
	attack_range = Data.num(DATA_FILE, DATA_KEY + "attack_range_m")
	attack_reach = Data.num(DATA_FILE, DATA_KEY + "attack_reach_m")
	attack_windup = Data.num(DATA_FILE, DATA_KEY + "attack_windup_s")
	attack_recover = Data.num(DATA_FILE, DATA_KEY + "attack_recover_s")
	attack_damage = Data.num(DATA_FILE, DATA_KEY + "attack_damage")
	strike_shell_points = Data.integer(DATA_FILE, DATA_KEY + "strike_shell_points")
	strike_shell_lifetime = Data.num(DATA_FILE, DATA_KEY + "strike_shell_lifetime_s")
	reacts_to_sweep = Data.flag(DATA_FILE, DATA_KEY + "reacts_to_sweep")
	_sight_query = PhysicsRayQueryParameters3D.new()
	_sight_query.collision_mask = SIGHT_MASK
	health = max_health
	_build_voice()
	tag.display_name = Data.text(DATA_FILE, DATA_KEY + "display_name")
	_agent.target_desired_distance = arrive_distance
	_agent.path_desired_distance = arrive_distance * WAYPOINT_FRACTION
	_gravity = ProjectSettings.get_setting("physics/3d/default_gravity")
	Events.noise_made.connect(_on_noise_made)


## Called by PulseEmitter for every ray that hits this body.
func on_pulse_hit(world_pos: Vector3, origin: Vector3) -> void:
	if tag.add_hit(world_pos, origin):
		Events.enemy_tagged.emit(self, origin.distance_to(global_position))


## Called by an EMP (arcade pickup) that reaches this Drifter: it dies outright.
func on_emp(_origin: Vector3) -> void:
	if dead:
		return
	health = 0.0
	_die()


## Called by PassiveSweep once per pass that paints this body; `origin` is where the sweep is.
func on_sweep_hit(origin: Vector3) -> void:
	if not reacts_to_sweep:
		return
	_alert(origin)
	sweep_alerts += 1


## Called by Gun for every shot that hits this body.
func take_damage(amount: float, _hit_pos: Vector3, _from: Vector3) -> void:
	if dead:
		return
	health -= amount
	stagger_left = stagger_s
	if state == State.WINDUP:
		# A hit during the wind-up knocks it off balance: no strike.
		attacks_interrupted += 1
		_attack_voice.stop()
		state = State.CHASING
	# Flinch now, not after the acceleration catches up.
	velocity.x *= stagger_speed_mult
	velocity.z *= stagger_speed_mult
	if health <= 0.0:
		_die()


func _physics_process(delta: float) -> void:
	var desired := Vector3.ZERO
	_update_senses()
	match state:
		State.INVESTIGATING:
			desired = _investigate_velocity()
		State.CHASING:
			desired = _chase_velocity()
		State.WINDUP, State.RECOVERING:
			_tick_attack(delta)
	if stagger_left > 0.0:
		stagger_left = maxf(stagger_left - delta, 0.0)
		desired *= stagger_speed_mult
	_moan_left -= delta
	if _moan_left <= 0.0:
		_say(1.0)
		moans_played += 1
	velocity.x = move_toward(velocity.x, desired.x, acceleration * delta)
	velocity.z = move_toward(velocity.z, desired.z, acceleration * delta)
	if is_on_floor():
		velocity.y = 0.0
	else:
		velocity.y -= _gravity * delta
	move_and_slide()
	_face_movement(delta)


func _on_noise_made(origin: Vector3, noise_radius: float, _source: Node) -> void:
	if dead or global_position.distance_to(origin) > noise_radius * hearing_mult:
		return
	if _alert(origin):
		heard_count += 1


## Something gave the player away at `origin`: growl and go there. Returns false if it is already
## after the player (chasing or attacking), which a new clue doesn't change.
func _alert(origin: Vector3) -> bool:
	if dead or state == State.CHASING or state == State.WINDUP or state == State.RECOVERING:
		return false
	_say(_alert_pitch)
	alerts_played += 1
	target_position = origin
	_agent.target_position = origin
	state = State.INVESTIGATING
	return true


## True if `target` is alive, within sense_radius_m on the ground plane and nothing solid is between
## their chests.
func can_sense(target: Player) -> bool:
	if target == null or target.dead:
		return false
	var flat: Vector3 = target.global_position - global_position
	flat.y = 0.0
	if flat.length() > sense_radius:
		return false
	return _clear_line_to(target)


func _clear_line_to(target: Node3D) -> bool:
	_sight_query.from = global_position + Vector3.UP * CHEST_HEIGHT_M
	_sight_query.to = target.global_position + Vector3.UP * CHEST_HEIGHT_M
	return get_world_3d().direct_space_state.intersect_ray(_sight_query).is_empty()


func _get_player() -> Player:
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group(Player.GROUP) as Player
	return _player


## Close and in sight: chase. Lost it while chasing: go to where it was last seen.
func _update_senses() -> void:
	if state == State.WINDUP or state == State.RECOVERING:
		return
	var player: Player = _get_player()
	if can_sense(player):
		state = State.CHASING
		target_position = player.global_position
	elif state == State.CHASING:
		state = State.INVESTIGATING
		_agent.target_position = target_position


func _chase_velocity() -> Vector3:
	var to_player: Vector3 = target_position - global_position
	to_player.y = 0.0
	if to_player.length() <= attack_range:
		# Staggered: it can't start a swing until it has its balance back.
		if stagger_left <= 0.0:
			_start_windup()
		return Vector3.ZERO
	return to_player.normalized() * move_speed


func _start_windup() -> void:
	state = State.WINDUP
	_state_left = attack_windup
	attacks_started += 1
	_attack_voice.pitch_scale = 1.0 + randf_range(-_pitch_variation, _pitch_variation)
	_attack_voice.play()


func _tick_attack(delta: float) -> void:
	_state_left -= delta
	if _state_left > 0.0:
		return
	if state == State.WINDUP:
		_strike()
		state = State.RECOVERING
		_state_left = attack_recover
		return
	# After the swing it lurches after wherever you went, so a dodge buys time, not escape.
	var player: Player = _get_player()
	if player != null and not player.dead:
		target_position = player.global_position
		_agent.target_position = target_position
		state = State.INVESTIGATING
	else:
		state = State.IDLE


## The blow lands if the player is still in reach with nothing in between. Either way the whole
## body flashes red for a moment: you see what swung at you.
func _strike() -> void:
	var cloud := get_tree().get_first_node_in_group(PointCloud.GROUP) as PointCloud
	tag.paint_shell_world(cloud, strike_shell_points, strike_shell_lifetime, 0.0)
	var player: Player = _get_player()
	var hit: bool = false
	if player != null and not player.dead:
		var flat: Vector3 = player.global_position - global_position
		flat.y = 0.0
		if flat.length() <= attack_reach and _clear_line_to(player):
			hit = player.take_damage(attack_damage, global_position)
	if hit:
		attacks_landed += 1
	else:
		attacks_missed += 1


func _investigate_velocity() -> Vector3:
	var to_target: Vector3 = target_position - global_position
	to_target.y = 0.0
	if to_target.length() <= arrive_distance:
		state = State.IDLE
		return Vector3.ZERO
	var next: Vector3 = target_position
	# Until the navigation map has synced (first frames of a level), walk straight at the target.
	if NavigationServer3D.map_get_iteration_id(_agent.get_navigation_map()) > 0:
		if _agent.is_navigation_finished():
			state = State.IDLE
			return Vector3.ZERO
		_agent.get_next_path_position()  # refreshes the path and the agent's waypoint index
		next = _next_flat_waypoint()
	var to_next: Vector3 = next - global_position
	to_next.y = 0.0
	if to_next.length() < MIN_STEER_M:
		return Vector3.ZERO
	return to_next.normalized() * move_speed


## The next path point not yet reached, measured on the ground plane. The navigation mesh floats
## about half a metre above the floor, so the agent's own 3D "waypoint reached" check never fires
## and its path index stays at 0. We keep our own index instead, and only ever move it forward, so
## the Drifter can't turn back to a waypoint it has already passed.
func _next_flat_waypoint() -> Vector3:
	var path: PackedVector3Array = _agent.get_current_navigation_path()
	if path != _path:
		_path = path
		_waypoint = 0
	_waypoint = maxi(_waypoint, _agent.get_current_navigation_path_index())
	while _waypoint < path.size():
		var flat: Vector3 = path[_waypoint] - global_position
		flat.y = 0.0
		if flat.length() > _agent.path_desired_distance:
			return path[_waypoint]
		_waypoint += 1
	return target_position


func _face_movement(delta: float) -> void:
	var facing: Vector3 = velocity
	if state == State.WINDUP and _player != null:
		facing = _player.global_position - global_position
	if Vector2(facing.x, facing.z).length() < MIN_STEER_M:
		return
	var yaw: float = atan2(-facing.x, -facing.z)
	rotation.y = rotate_toward(rotation.y, yaw, turn_speed_rad * delta)


func _die() -> void:
	dead = true
	state = State.IDLE
	var pos: Vector3 = global_position
	_burst(pos)
	_death_cry(pos)
	Events.enemy_killed.emit(self, pos)
	queue_free()


## A one-off spray of red dots over the body's outline, so a kill in the dark reads clearly.
func _burst(pos: Vector3) -> void:
	var cloud := get_tree().get_first_node_in_group(PointCloud.GROUP) as PointCloud
	if cloud == null:
		return
	var radius: float = tag.outline_radius_m
	var height: float = tag.outline_height_m
	for _n: int in death_burst_points:
		var angle: float = randf() * TAU
		var r: float = radius * sqrt(randf())
		cloud.add_point(pos + Vector3(cos(angle) * r, randf() * height, sin(angle) * r), PointCloud.PointType.ENEMY, death_burst_lifetime)


func _build_voice() -> void:
	_moan_min = Data.num(AUDIO_FILE, "drifter_moan_interval_min_s")
	_moan_max = Data.num(AUDIO_FILE, "drifter_moan_interval_max_s")
	_alert_pitch = Data.num(AUDIO_FILE, "drifter_alert_pitch")
	_pitch_variation = Data.num(AUDIO_FILE, "drifter_pitch_variation")
	_voice = _make_voice(MOAN, Data.num(AUDIO_FILE, "drifter_voice_volume_db"))
	_voice.name = "Voice"
	_voice.position = Vector3(0.0, VOICE_HEIGHT_M, 0.0)
	add_child(_voice)
	_attack_voice = _make_voice(ATTACK_SNARL, Data.num(AUDIO_FILE, "drifter_attack_volume_db"))
	_attack_voice.name = "AttackVoice"
	_attack_voice.position = _voice.position
	add_child(_attack_voice)
	# Start each Drifter at a different point in its cycle, so a group doesn't moan in unison.
	_moan_left = randf_range(0.0, _moan_max)


## Plays the voice (restarting it) at `pitch`, with a little random variation, and resets the moan timer.
func _say(pitch: float) -> void:
	_voice.pitch_scale = pitch * (1.0 + randf_range(-_pitch_variation, _pitch_variation))
	_voice.play()
	_moan_left = randf_range(_moan_min, _moan_max)


## The body is freed this frame, so the cry gets its own player in the level that frees itself.
func _death_cry(pos: Vector3) -> void:
	var cry := _make_voice(DEATH_CRY, Data.num(AUDIO_FILE, "drifter_death_volume_db"))
	cry.name = "DrifterDeathCry"
	get_parent().add_child(cry)
	cry.global_position = pos + Vector3(0.0, VOICE_HEIGHT_M, 0.0)
	cry.finished.connect(cry.queue_free)
	cry.play()


func _make_voice(stream: AudioStream, volume_db: float) -> AudioStreamPlayer3D:
	var player := AudioStreamPlayer3D.new()
	player.stream = stream
	player.volume_db = volume_db
	player.unit_size = Data.num(AUDIO_FILE, "drifter_unit_size_m")
	player.max_distance = Data.num(AUDIO_FILE, "drifter_max_distance_m")
	return player
