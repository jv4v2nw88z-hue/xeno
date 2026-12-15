class_name Enemy
extends CharacterBody3D
## Base for every enemy (docs/05-enemies-director.md, hooks in docs/contracts.md). It holds what all
## enemies share; each type (Drifter, Stalker, Mimic, Listener, Swarm) keeps only what is its own.
##
## - Health: take_damage() hurts and staggers (it slows to stagger_speed_mult for stagger_s); at
##   zero it bursts into red dots, cries out and is freed (Events.enemy_killed). on_emp() kills.
## - Hearing: Events.noise_made within noise radius x hearing_radius_mult (if hears_noise; a Decoy's
##   ping if hears_decoys) sends it to where the noise started, not to where the player is now.
## - Scans: on_pulse_hit / on_focus_hit tag it red (PulseTag child) and fire Events.enemy_tagged;
##   on_pulse_hit_untagged is a pulse hit that may not tag yet (tag_after_pulses): same reaction,
##   no red. on_sweep_hit lets the passive sweep give the player away (if reacts_to_sweep). Every
##   scan also calls _on_scanned(), which the Stalker uses to freeze.
## - Senses: within sense_radius_m, with a clear line between chests, it sees the player and chases.
## - Melee: in attack_range_m it winds up (attack_windup_s, a snarl), then strikes: the player takes
##   attack_damage if still within attack_reach_m, and the whole body flashes red either way. A hit
##   during the wind-up cancels the strike. Then it recovers and heads for wherever the player went.
## - Navigation: EnemyNavigator walks the NavigationAgent3D path; voice: EnemyVoice.
## Every type reads its tuning from its own section of data/enemies.json (named by enemy_type).
## Subclasses set enemy_type in _init() and override the virtual _methods below.

## Every enemy type's states in one list, so the director and the debug overlay can read any enemy.
## Each type uses only some of them.
enum State { IDLE, INVESTIGATING, CHASING, WINDUP, RECOVERING, FROZEN, LUNGING, DISGUISED, CHARGING }

const ENEMY_GROUP: StringName = &"enemy"
const DATA_FILE: String = "enemies"
const MIN_STEER_M: float = 0.05
## Line-of-sight checks run between chests at this height. Only the world (layer 1) blocks them.
const CHEST_HEIGHT_M: float = 1.0
const SIGHT_MASK: int = 1 << 0

## Which enemy this is (&"drifter", &"stalker", &"mimic", &"listener", &"swarm"): also its
## section in data/enemies.json. Set by each subclass in _init().
var enemy_type: StringName = &"enemy"
## Name shown on the tag and by the focus beam, from data ("DRIFTER").
var display_name: String = ""

var move_speed: float
var acceleration: float
var turn_speed_rad: float
var arrive_distance: float
var hearing_mult: float
var hears_noise: bool
var hears_decoys: bool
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
## After a growl, further alerts within this many seconds still send it to the new clue but stay
## silent (the player's footsteps alert it about three times a second).
var growl_cooldown: float

var state: State = State.IDLE
## Where it is heading: the last noise it heard, or the player while it chases.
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
## Alerts that came while the growl was cooling down: it went to the clue without a sound.
var alerts_silent: int = 0
## Seconds until it can growl again.
var growl_left: float = 0.0
## Attack counters, for tests and debugging.
var attacks_started: int = 0
var attacks_landed: int = 0
var attacks_missed: int = 0
var attacks_interrupted: int = 0
## Times the passive sweep gave the player away to it.
var sweep_alerts: int = 0
## Scans (pulse, sweep, focus) that touched it.
var scans_seen: int = 0

var nav: EnemyNavigator
var voice: EnemyVoice

var _key: String
var _gravity: float
## Seconds left in WINDUP, RECOVERING or any other timed state.
var _state_left: float = 0.0
var _player: Player
var _sight_query: PhysicsRayQueryParameters3D

@onready var tag: PulseTag = $PulseTag
@onready var _agent: NavigationAgent3D = $NavigationAgent3D


func _ready() -> void:
	add_to_group(ENEMY_GROUP)
	_key = String(enemy_type) + "."
	_load_tuning()
	_sight_query = PhysicsRayQueryParameters3D.new()
	_sight_query.collision_mask = SIGHT_MASK
	health = max_health
	voice = _build_voice()
	tag.display_name = display_name
	nav = EnemyNavigator.new(_agent, self, arrive_distance)
	_gravity = ProjectSettings.get_setting("physics/3d/default_gravity")
	Events.noise_made.connect(_on_noise_made)


# --- Hooks called by other systems (docs/contracts.md) ---

## Called by PulseEmitter for every ray that hits this body.
func on_pulse_hit(world_pos: Vector3, origin: Vector3) -> void:
	_scan_hit(world_pos, origin)


## Called by PulseEmitter instead of on_pulse_hit while that player's pulses may not tag it yet
## (docs/contracts.md, tag_after_pulses). The same reaction (a Stalker freezes, scans_seen counts
## the pulse), but no outline, no label and no Events.enemy_tagged: the hit is a plain point.
func on_pulse_hit_untagged(world_pos: Vector3, origin: Vector3) -> void:
	if tag.add_untagged_hit(world_pos, origin):
		_scanned_by(origin)


## Called by the FocusBeam every tick it is on this body.
func on_focus_hit(world_pos: Vector3, origin: Vector3) -> void:
	_scan_hit(world_pos, origin)


## Called by PassiveSweep once per pass that paints this body; `origin` is where the sweep is.
func on_sweep_hit(origin: Vector3) -> void:
	scans_seen += 1
	_on_scanned(origin)
	if not reacts_to_sweep:
		return
	_alert(origin)
	sweep_alerts += 1


## Called by an EMP (arcade pickup) that reaches it: it dies outright.
func on_emp(_origin: Vector3) -> void:
	if dead:
		return
	health = 0.0
	_die()


## Called by Gun for every shot that hits this body.
func take_damage(amount: float, _hit_pos: Vector3, _from: Vector3) -> void:
	if dead:
		return
	health -= amount
	stagger_left = stagger_s
	if state == State.WINDUP:
		# A hit during the wind-up knocks it off balance: no strike.
		attacks_interrupted += 1
		voice.stop_snarl()
		state = State.CHASING
	# Flinch now, not after the acceleration catches up.
	velocity.x *= stagger_speed_mult
	velocity.z *= stagger_speed_mult
	if health <= 0.0:
		_die()


## Sends it to `origin` as if it heard something there (the director uses this). Returns false if
## it ignores the clue (already after the player, or dead).
func alert_to(origin: Vector3) -> bool:
	return _alert(origin)


## State name for the debug overlay ("INVESTIGATING").
func state_name() -> String:
	return State.keys()[state]


## True if `target` is alive, within sense_radius_m on the ground plane and nothing solid is between
## their chests.
func can_sense(target: Player) -> bool:
	if target == null or target.dead:
		return false
	if _flat_distance_to(target.global_position) > sense_radius:
		return false
	return _clear_line_to(target)


# --- Frame ---

func _physics_process(delta: float) -> void:
	var desired: Vector3 = _think(delta)
	if stagger_left > 0.0:
		stagger_left = maxf(stagger_left - delta, 0.0)
		desired *= stagger_speed_mult
	growl_left = maxf(growl_left - delta, 0.0)
	if voice.tick(delta):
		moans_played += 1
	velocity.x = move_toward(velocity.x, desired.x, acceleration * delta)
	velocity.z = move_toward(velocity.z, desired.z, acceleration * delta)
	if is_on_floor():
		velocity.y = 0.0
	else:
		velocity.y -= _gravity * delta
	move_and_slide()
	_face_movement(delta)


# --- Virtual: override in a subclass ---

## Decides this frame's desired ground velocity. The default hunts: chase the player in sight,
## otherwise walk to the last clue, and fight in reach.
func _think(delta: float) -> Vector3:
	_update_senses()
	match state:
		State.INVESTIGATING:
			return _investigate_velocity()
		State.CHASING:
			return _chase_velocity()
		State.WINDUP, State.RECOVERING:
			_tick_attack(delta)
	return Vector3.ZERO


## Any scan (pulse, sweep, focus beam) touched it; `origin` is where the scan came from.
func _on_scanned(_origin: Vector3) -> void:
	pass


## Builds the voice. Override to use another enemy's sounds or data keys.
func _build_voice() -> EnemyVoice:
	push_error("%s: no voice; override _build_voice()" % enemy_type)
	return null


## Speed for walking and chasing right now.
func _speed() -> float:
	return move_speed


## Busy with the player: a new clue doesn't pull it away.
func _is_busy() -> bool:
	return state == State.CHASING or state == State.WINDUP or state == State.RECOVERING


## Reached the clue it was walking to.
func _arrived() -> void:
	state = State.IDLE


## After the swing it lurches after wherever you went, so a dodge buys time, not escape.
func _after_attack() -> void:
	var player: Player = _get_player()
	if player != null and not player.dead:
		_go_to(player.global_position)
		state = State.INVESTIGATING
	else:
		state = State.IDLE


# --- Shared behaviour ---

func _load_tuning() -> void:
	display_name = Data.text(DATA_FILE, _key + "display_name")
	move_speed = _num("move_speed_mps")
	acceleration = _num("acceleration_mps2")
	turn_speed_rad = deg_to_rad(_num("turn_speed_deg_s"))
	arrive_distance = _num("arrive_distance_m")
	hearing_mult = _num("hearing_radius_mult")
	growl_cooldown = _num("growl_cooldown_s")
	hears_noise = _flag("hears_noise")
	hears_decoys = _flag("hears_decoys")
	max_health = _num("max_health")
	stagger_s = _num("stagger_s")
	stagger_speed_mult = _num("stagger_speed_mult")
	death_burst_points = _int("death_burst_points")
	death_burst_lifetime = _num("death_burst_lifetime_s")
	sense_radius = _num("sense_radius_m")
	attack_range = _num("attack_range_m")
	attack_reach = _num("attack_reach_m")
	attack_windup = _num("attack_windup_s")
	attack_recover = _num("attack_recover_s")
	attack_damage = _num("attack_damage")
	strike_shell_points = _int("strike_shell_points")
	strike_shell_lifetime = _num("strike_shell_lifetime_s")
	reacts_to_sweep = _flag("reacts_to_sweep")


func _num(key: String) -> float:
	return Data.num(DATA_FILE, _key + key)


func _int(key: String) -> int:
	return Data.integer(DATA_FILE, _key + key)


func _flag(key: String) -> bool:
	return Data.flag(DATA_FILE, _key + key)


func _scan_hit(world_pos: Vector3, origin: Vector3) -> void:
	if tag.add_hit(world_pos, origin):
		Events.enemy_tagged.emit(self, origin.distance_to(global_position))
		_scanned_by(origin)


## Once per scan that touches it, tagged or not.
func _scanned_by(origin: Vector3) -> void:
	scans_seen += 1
	_on_scanned(origin)


func _on_noise_made(origin: Vector3, noise_radius: float, source: Node) -> void:
	if dead or not _hears(source):
		return
	if global_position.distance_to(origin) > noise_radius * hearing_mult:
		return
	if _alert(origin):
		heard_count += 1


## Whether it listens to noises from `source` at all.
func _hears(source: Node) -> bool:
	return hears_noise or (hears_decoys and source is Decoy)


## Something gave the player away at `origin`: growl and go there. Returns false if it is busy
## with the player, which a new clue doesn't change.
func _alert(origin: Vector3) -> bool:
	if dead or _is_busy():
		return false
	_growl()
	_go_to(origin)
	state = State.INVESTIGATING
	return true


## The alert growl, unless one played within growl_cooldown_s.
func _growl() -> void:
	if growl_left > 0.0:
		alerts_silent += 1
		return
	voice.alert()
	alerts_played += 1
	growl_left = growl_cooldown


## Sets where it is heading and asks for a path there.
func _go_to(pos: Vector3) -> void:
	target_position = pos
	nav.set_target(pos)


func _flat_distance_to(pos: Vector3) -> float:
	var flat: Vector3 = pos - global_position
	flat.y = 0.0
	return flat.length()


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
		nav.set_target(target_position)


func _chase_velocity() -> Vector3:
	var to_player: Vector3 = target_position - global_position
	to_player.y = 0.0
	if to_player.length() <= attack_range:
		# Staggered: it can't start a swing until it has its balance back.
		if stagger_left <= 0.0:
			_start_windup()
		return Vector3.ZERO
	return to_player.normalized() * _speed()


## Walks the navigation path to target_position; _arrived() when there.
func _investigate_velocity() -> Vector3:
	if _flat_distance_to(target_position) <= arrive_distance:
		_arrived()
		return Vector3.ZERO
	var next: Variant = nav.next_point(target_position)
	if next == null:
		_arrived()
		return Vector3.ZERO
	return _steer(next as Vector3, _speed())


## Ground velocity at `speed` towards `point`, or zero if it is right there.
func _steer(point: Vector3, speed: float) -> Vector3:
	var to_next: Vector3 = point - global_position
	to_next.y = 0.0
	if to_next.length() < MIN_STEER_M:
		return Vector3.ZERO
	return to_next.normalized() * speed


func _start_windup() -> void:
	state = State.WINDUP
	_state_left = attack_windup
	attacks_started += 1
	voice.snarl()


func _tick_attack(delta: float) -> void:
	_state_left -= delta
	if _state_left > 0.0:
		return
	if state == State.WINDUP:
		_strike()
		state = State.RECOVERING
		_state_left = attack_recover
		return
	_after_attack()


## The blow lands if the player is still in reach with nothing in between. Either way the whole
## body flashes red for a moment: you see what swung at you. Returns true if it hit.
func _strike() -> bool:
	var cloud := get_tree().get_first_node_in_group(PointCloud.GROUP) as PointCloud
	tag.paint_shell_world(cloud, strike_shell_points, strike_shell_lifetime, 0.0)
	var player: Player = _get_player()
	var hit: bool = false
	if player != null and not player.dead:
		if _flat_distance_to(player.global_position) <= attack_reach and _clear_line_to(player):
			hit = player.take_damage(attack_damage, global_position)
	if hit:
		attacks_landed += 1
	else:
		attacks_missed += 1
	return hit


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
	voice.death_cry(pos)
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
