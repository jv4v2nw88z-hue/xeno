class_name Boss
extends Enemy
## The Act 1 boss (docs/05-enemies-director.md "Act boss": one per act, with its own scan gimmick, a
## Dead Ops-style boss fight). The design is a PLACEHOLDER: every name, number and line of text
## lives in data/enemies.json "boss_act1" and is marked there to be replaced.
##
## - Asleep until the player comes within wake_radius_m, or shoots or scans it. Then it walks at the
##   player and cycles `pattern`, one attack every recover:
##     slam    wind-up with a red ring on the floor, then everyone inside radius_m is hit (shake,
##             noise). Only used inside trigger_m; otherwise the next attack in the cycle runs.
##     charge  wind-up with a red line along its aim, then a straight rush; hits once on contact,
##             stops at a wall or after max_s. Leaves a red trail.
##     spit    a fan of `count` slow red globs (BossProjectile) that stop at walls.
## - Scan gimmick: armoured plates. Every hit does armour_damage_mult of its damage, unless a pulse
##   or the focus beam touched it in the last exposed_s (the health bar turns gold). The passive
##   sweep doesn't count. So the loud pulse that tells everything where you are is also the way in.
## - Phase 2 below phase2.health_frac: faster walk, shorter wind-ups and recovers, more globs.
## - Shots don't stagger it or cancel a wind-up. An EMP does emp_damage instead of killing it.
## - It ignores noise and the director's alerts once in the arena; it only hunts the player.
## - Group "boss" (the minimap's objective tracker points at it) and `dead` (Enemy). On death it
##   emits `defeated`; BossFloor then clears the act.
## Sound: a placeholder voice (the Stalker's sounds pitched down) plus `sound_cue` for every beat of
## the fight, for the audio agent to hang real sounds on.
## Health bar: BossHealthBar, a child of the boss scene (scenes/enemies/boss_act1.tscn).

## It woke up and the fight started.
signal woke
## Phase 2 started (`phase` is 2).
signal phase_changed(phase: int)
## An attack's wind-up started: &"slam", &"charge" or &"spit".
signal attack_started(attack: StringName)
## Health reached zero; emitted just before Events.enemy_killed and the body is freed.
signal defeated(boss: Boss)
## Placeholder sound hook (audio agent): &"wake", &"slam_windup", &"slam", &"charge_windup",
## &"charge", &"spit_windup", &"spit", &"phase2", &"defeat", at the boss's position.
signal sound_cue(cue: StringName, position: Vector3)

enum Attack { NONE, SLAM, CHARGE, SPIT }

const BOSS_GROUP: StringName = &"boss"
const ATTACK_NAMES: Dictionary[StringName, Attack] = {&"slam": Attack.SLAM, &"charge": Attack.CHARGE, &"spit": Attack.SPIT}
const MOAN: AudioStream = preload("res://assets/audio/sfx/stalker_moan.wav")
const DEATH_CRY: AudioStream = preload("res://assets/audio/sfx/stalker_death.wav")
const ATTACK_SNARL: AudioStream = preload("res://assets/audio/sfx/stalker_attack.wav")
const DEATH_CRY_NAME: String = "BossDeathCry"
const PHASE_ONE: int = 1
const PHASE_TWO: int = 2
## The phase-2 multipliers of phase 1 (no change).
const NO_MULT: float = 1.0
## Height of the slam ring and the charge line above the floor.
const MARK_HEIGHT_M: float = 0.15

var wake_radius: float
var repath_s: float
var armour_mult: float
var exposed_s: float
var emp_damage: float
var first_attack_delay: float
var defeat_burst_points: int
var pattern: Array[StringName] = []

var awake: bool = false
var phase: int = PHASE_ONE
var attack: Attack = Attack.NONE
## Seconds left in which hits do full damage (a pulse or the focus beam touched it).
var exposed_left: float = 0.0
## Seconds until the next attack may start while it walks.
var cooldown_left: float = 0.0
var pattern_index: int = 0
## Damage actually taken after armour (tests and tuning).
var damage_taken: float = 0.0
## Counters for tests and tuning.
var slams: int = 0
var charges: int = 0
var spits: int = 0
var slam_hits: int = 0
var charge_hits: int = 0
var spit_hits: int = 0

var _charge_dir: Vector3 = Vector3.FORWARD
var _charge_landed: bool = false
var _trail_carry: float = 0.0
var _repath_left: float = 0.0


func _init() -> void:
	enemy_type = &"boss_act1"


func _ready() -> void:
	super()
	add_to_group(BOSS_GROUP)
	wake_radius = _num("wake_radius_m")
	repath_s = _num("repath_s")
	armour_mult = _num("armour_damage_mult")
	exposed_s = _num("exposed_s")
	emp_damage = _num("emp_damage")
	first_attack_delay = _num("first_attack_delay_s")
	defeat_burst_points = _int("defeat_burst_points")
	for entry: Variant in Data.section(DATA_FILE, String(enemy_type))["pattern"]:
		var attack_name := StringName(String(entry))
		if ATTACK_NAMES.has(attack_name):
			pattern.append(attack_name)
		else:
			push_error("Boss: unknown attack '%s' in %s.pattern" % [attack_name, enemy_type])
	voice.muted = true


# --- Hooks (docs/contracts.md) ---

func on_pulse_hit(world_pos: Vector3, origin: Vector3) -> void:
	super(world_pos, origin)
	_expose()


func on_pulse_hit_untagged(world_pos: Vector3, origin: Vector3) -> void:
	super(world_pos, origin)
	_expose()


func on_focus_hit(world_pos: Vector3, origin: Vector3) -> void:
	super(world_pos, origin)
	_expose()


## An EMP hurts it (emp_damage, through the armour) instead of killing it.
func on_emp(_origin: Vector3) -> void:
	_hurt(emp_damage)


## Armour cuts the damage unless it was scanned in the last exposed_s. Never staggers it.
func take_damage(amount: float, _hit_pos: Vector3, _from: Vector3) -> void:
	_hurt(amount * (NO_MULT if is_exposed() else armour_mult))


## Ignores the director: the boss only hunts the player.
func alert_to(_origin: Vector3) -> bool:
	return false


func is_exposed() -> bool:
	return exposed_left > 0.0


func health_fraction() -> float:
	return clampf(health / max_health, 0.0, 1.0) if max_health > 0.0 else 0.0


## Wakes it (the player came close, shot or scanned it). Safe to call twice.
func wake() -> void:
	if awake or dead:
		return
	awake = true
	voice.muted = false
	_growl()
	state = State.CHASING
	cooldown_left = first_attack_delay
	_cue(&"wake")
	woke.emit()


func state_name() -> String:
	if not awake:
		return "ASLEEP"
	if attack != Attack.NONE:
		return "%s %s" % [Attack.keys()[attack], State.keys()[state]]
	return State.keys()[state]


# --- Frame ---

func _think(delta: float) -> Vector3:
	exposed_left = maxf(exposed_left - delta, 0.0)
	if dead:
		return Vector3.ZERO
	var player: Player = _get_player()
	if not awake:
		if player != null and not player.dead and _flat_distance_to(player.global_position) <= wake_radius:
			wake()
		return Vector3.ZERO
	match state:
		State.WINDUP:
			_state_left -= delta
			if _state_left <= 0.0:
				_release()
			return Vector3.ZERO
		State.LUNGING:
			return _charge_velocity(delta, player)
		State.RECOVERING:
			_state_left -= delta
			if _state_left <= 0.0:
				attack = Attack.NONE
				state = State.CHASING
			return Vector3.ZERO
	if player == null or player.dead:
		return Vector3.ZERO
	cooldown_left -= delta
	if cooldown_left <= 0.0:
		_start_attack(player)
		return Vector3.ZERO
	return _walk_velocity(delta, player)


## Walks at the player along the navigation path (repathing every repath_s), straight at them if
## there is no path yet. Stops when close.
func _walk_velocity(delta: float, player: Player) -> Vector3:
	if _flat_distance_to(player.global_position) <= arrive_distance:
		return Vector3.ZERO
	_repath_left -= delta
	if _repath_left <= 0.0:
		_repath_left = repath_s
		_go_to(player.global_position)
	var next: Variant = nav.next_point(player.global_position)
	var point: Vector3 = player.global_position if next == null else next as Vector3
	return _steer(point, _speed())


func _speed() -> float:
	return move_speed * _phase_value("speed_mult")


# --- Attacks ---

func _start_attack(player: Player) -> void:
	var next: StringName = pattern[pattern_index % pattern.size()]
	pattern_index += 1
	if next == &"slam" and _flat_distance_to(player.global_position) > _attack_num(&"slam", "trigger_m"):
		next = &"charge"
	attack = ATTACK_NAMES[next]
	state = State.WINDUP
	_state_left = _attack_num(next, "windup_s") * _phase_value("windup_mult")
	attacks_started += 1
	voice.snarl()
	var cloud := _cloud()
	match attack:
		Attack.SLAM:
			slams += 1
			_paint_ring(cloud, _attack_num(&"slam", "radius_m"), _attack_int(&"slam", "telegraph_points"), _state_left)
			_cue(&"slam_windup")
		Attack.CHARGE:
			charges += 1
			_charge_dir = _flat_dir_to(player.global_position)
			_paint_line(cloud, _charge_dir, _attack_num(&"charge", "telegraph_length_m"), _attack_int(&"charge", "telegraph_points"), _state_left)
			_cue(&"charge_windup")
		Attack.SPIT:
			spits += 1
			_cue(&"spit_windup")
	if cloud != null:
		tag.paint_shell_world(cloud, strike_shell_points, strike_shell_lifetime, 0.0)
	attack_started.emit(next)


## The wind-up is over: the attack happens.
func _release() -> void:
	match attack:
		Attack.SLAM:
			_slam()
			_recover(&"slam")
		Attack.CHARGE:
			state = State.LUNGING
			_state_left = _attack_num(&"charge", "max_s")
			_charge_landed = false
			_trail_carry = 0.0
			velocity = Vector3.ZERO
			_cue(&"charge")
		Attack.SPIT:
			_spit()
			_recover(&"spit")
		_:
			_recover(&"slam")


func _recover(attack_name: StringName) -> void:
	state = State.RECOVERING
	_state_left = _attack_num(attack_name, "recover_s") * _phase_value("recover_mult")
	cooldown_left = 0.0


func _slam() -> void:
	var radius: float = _attack_num(&"slam", "radius_m")
	_paint_ring(_cloud(), radius, _attack_int(&"slam", "ring_points"), _attack_num(&"slam", "ring_lifetime_s"))
	Events.camera_shake_requested.emit(_attack_num(&"slam", "shake_strength"), _attack_num(&"slam", "shake_s"))
	Events.noise_made.emit(global_position, _attack_num(&"slam", "noise_radius_m"), self)
	_cue(&"slam")
	var player: Player = _get_player()
	if player != null and not player.dead and _flat_distance_to(player.global_position) <= radius:
		if player.take_damage(_attack_num(&"slam", "damage"), global_position):
			slam_hits += 1
			attacks_landed += 1


func _charge_velocity(delta: float, player: Player) -> Vector3:
	_state_left -= delta
	var cloud := _cloud()
	if cloud != null:
		_trail_carry += _attack_num(&"charge", "trail_points_per_s") * delta
		while _trail_carry >= 1.0:
			_trail_carry -= 1.0
			cloud.add_point(global_position + Vector3.UP * randf() * tag.outline_height_m, PointCloud.PointType.ENEMY, _attack_num(&"charge", "trail_lifetime_s"))
	if not _charge_landed and player != null and not player.dead \
			and _flat_distance_to(player.global_position) <= _attack_num(&"charge", "hit_radius_m"):
		_charge_landed = true
		if player.take_damage(_attack_num(&"charge", "damage"), global_position):
			charge_hits += 1
			attacks_landed += 1
	# A wall (or time) ends the rush. The first frame has no slide data yet.
	if _state_left <= 0.0 or _charge_landed or (is_on_wall() and _state_left < _attack_num(&"charge", "max_s") - delta * 2.0):
		_recover(&"charge")
		return Vector3.ZERO
	var desired: Vector3 = _charge_dir * _attack_num(&"charge", "speed_mps") * _phase_value("speed_mult")
	# Full speed at once: the rush must not ease in.
	velocity.x = desired.x
	velocity.z = desired.z
	return desired


func _spit() -> void:
	var player: Player = _get_player()
	var aim: Vector3 = _flat_dir_to(player.global_position) if player != null else -global_basis.z
	var count: int = _attack_int(&"spit", "count") + (_phase_int("spit_count_add") if phase == PHASE_TWO else 0)
	var spread: float = deg_to_rad(_attack_num(&"spit", "spread_deg"))
	var parent: Node = get_parent()
	for i: int in count:
		var t: float = 0.0 if count == 1 else float(i) / float(count - 1) - 0.5
		var glob := BossProjectile.new()
		glob.name = "BossGlob"
		glob.direction = aim.rotated(Vector3.UP, t * spread)
		glob.speed = _attack_num(&"spit", "speed_mps")
		glob.range_m = _attack_num(&"spit", "range_m")
		glob.hit_radius = _attack_num(&"spit", "hit_radius_m")
		glob.damage = _attack_num(&"spit", "damage")
		glob.trail_interval = _attack_num(&"spit", "trail_interval_s")
		glob.trail_lifetime = _attack_num(&"spit", "trail_lifetime_s")
		glob.ended.connect(_on_glob_ended)
		parent.add_child(glob)
		glob.global_position = global_position + Vector3.UP * _attack_num(&"spit", "height_m")
	_cue(&"spit")


func _on_glob_ended(hit_player: bool) -> void:
	if hit_player:
		spit_hits += 1
		attacks_landed += 1


# --- Health and death ---

func _expose() -> void:
	exposed_left = exposed_s
	wake()


func _hurt(amount: float) -> void:
	if dead or amount <= 0.0:
		return
	health -= amount
	damage_taken += amount
	wake()
	if phase == PHASE_ONE and health_fraction() <= _phase_num("health_frac"):
		phase = PHASE_TWO
		_cue(&"phase2")
		phase_changed.emit(phase)
	if health <= 0.0:
		_die()


func _die() -> void:
	if dead:
		return
	var cloud := _cloud()
	if cloud != null:
		# A bigger burst than a normal kill, so the end of the fight reads in the dark.
		var radius: float = tag.outline_radius_m * 2.0
		for _n: int in defeat_burst_points:
			var angle: float = randf() * TAU
			var r: float = radius * sqrt(randf())
			cloud.add_point(global_position + Vector3(cos(angle) * r, randf() * tag.outline_height_m, sin(angle) * r), PointCloud.PointType.ENEMY, death_burst_lifetime)
	_cue(&"defeat")
	# Dead before anyone hears of it, so the objective tracker already counts it out.
	dead = true
	defeated.emit(self)
	super()


func _build_voice() -> EnemyVoice:
	var prefix: String = String(enemy_type) + ".voice."
	var v := EnemyVoice.new(self, DATA_FILE, prefix, MOAN, ATTACK_SNARL, DEATH_CRY, DEATH_CRY_NAME)
	v.base_pitch = Data.num(DATA_FILE, prefix + "base_pitch")
	return v


# --- Helpers ---

func _cue(cue: StringName) -> void:
	sound_cue.emit(cue, global_position)


func _cloud() -> PointCloud:
	return get_tree().get_first_node_in_group(PointCloud.GROUP) as PointCloud


func _flat_dir_to(pos: Vector3) -> Vector3:
	var flat: Vector3 = pos - global_position
	flat.y = 0.0
	return flat.normalized() if flat.length() > MIN_STEER_M else -global_basis.z


func _paint_ring(cloud: PointCloud, radius: float, count: int, lifetime: float) -> void:
	if cloud == null:
		return
	for i: int in count:
		var angle: float = TAU * float(i) / float(count)
		cloud.add_point(global_position + Vector3(cos(angle) * radius, MARK_HEIGHT_M, sin(angle) * radius), PointCloud.PointType.ENEMY, lifetime)


func _paint_line(cloud: PointCloud, dir: Vector3, length: float, count: int, lifetime: float) -> void:
	if cloud == null:
		return
	for i: int in count:
		var along: float = length * float(i + 1) / float(count)
		cloud.add_point(global_position + dir * along + Vector3.UP * MARK_HEIGHT_M, PointCloud.PointType.ENEMY, lifetime)


func _attack_num(attack_name: StringName, key: String) -> float:
	return _num("%s.%s" % [attack_name, key])


func _attack_int(attack_name: StringName, key: String) -> int:
	return _int("%s.%s" % [attack_name, key])


func _phase_num(key: String) -> float:
	return _num("phase2." + key)


func _phase_int(key: String) -> int:
	return _int("phase2." + key)


## A phase-2 multiplier, or 1 in phase 1.
func _phase_value(key: String) -> float:
	return _phase_num(key) if phase == PHASE_TWO else NO_MULT
