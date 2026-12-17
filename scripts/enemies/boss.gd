class_name Boss
extends Enemy
## An act boss (docs/05-enemies-director.md "Act boss": one per act, with its own scan gimmick, a
## Dead Ops-style boss fight). The designs are PLACEHOLDERS: every name, number and line of text
## lives in its section of data/enemies.json (boss_type: "boss_act1" ... "boss_act4") and is marked
## there to be replaced. One script runs every boss; each scene (scenes/enemies/boss_actN.tscn)
## sets boss_type, and the data picks the attacks, the pattern and the scan gimmick.
##   Act 1 THE FOREMAN     slam / charge / spit; armour that a pulse or the focus beam exposes.
##   Act 2 THE HOST        lash / blink / summon; only the focus beam exposes it.
##   Act 3 THE ARRAY       beam / nova / summon; a pulse exposes it, and it answers every pulse
##                         with a nova (pulse_answer), so the scan is the risk.
##   Act 4 THE DEEP        burrow / pools / nova / summon; it can't be hurt or scanned while burrowed.
##
## - Asleep until the player comes within wake_radius_m, or shoots or scans it (or, with a BossArena
##   on the floor, until the player is inside its room: held_asleep). Then it walks at the
##   player and cycles `pattern` (phase2.pattern in phase 2, if given), one attack every recover:
##     slam    wind-up with a red ring on the floor, then everyone inside radius_m is hit (shake,
##             noise). Only used inside trigger_m; otherwise a charge runs instead.
##     charge  wind-up with a red line along its aim, then a straight rush; hits once on contact,
##             stops at a wall or after max_s. Leaves a red trail.
##     spit    a fan of `count` slow red globs (BossProjectile) that stop at walls.
##     lash    wind-up with a red fan in front of it, then a swipe: hit if the player is inside the
##             fan (range_m, arc_deg).
##     blink   a red ring where it will appear (beside the player, offset_m away), then it is there:
##             a hit in radius_m on arrival.
##     summon  a ring, then `count` enemies (data ids in `enemies`) around it, up to max_alive of its
##             own at once, sent straight at the player. They die with it (die_with_boss).
##     nova    a ring of `count` globs in every direction, turned offset_deg further each time.
##     beam    a red line along its aim, then the line sweeps arc_deg over sweep_s: hit once if the
##             player is within width_m of it (and length_m of the boss). Alternates direction.
##     burrow  it sinks (no collision with the player, shots or scans), moves under the player at
##             speed_mps for up to max_s, then a red ring (erupt_windup_s) and it bursts out: a hit in
##             erupt_radius_m.
##     pools   red rings under and around the player, then hazard pools (BossHazard) that hurt
##             anyone standing in them every tick_s for lifetime_s.
## - Scan gimmick: armoured plates. Every hit does armour_damage_mult of its damage, unless a scan
##   in `exposed_by` ("pulse", "focus", "tracker"; all three if left out) touched it in the last
##   exposed_s (the health bar turns gold). "tracker" is Okafor's motion tracker ping
##   (on_tracker_hit), his only scan: he has no pulse or focus beam. The passive sweep doesn't count. pulse_answer: an attack it starts at
##   once when a pulse hits it between attacks (pulse_answer_cooldown_s apart).
## - Phase 2 below phase2.health_frac: faster walk, shorter wind-ups and recovers, more globs, adds
##   or pools (phase2.<attack>_count_add).
## - Shots don't stagger it or cancel a wind-up. An EMP does emp_damage instead of killing it.
## - It ignores noise and the director's alerts once in the arena; it only hunts the player.
## - Group "boss" (the minimap's objective tracker points at it) and `dead` (Enemy). On death it
##   emits `defeated`; BossFloor then opens the way down (or ends the run on the last floor).
## Sound: a placeholder voice (the Stalker's sounds pitched down) plus `sound_cue` for every beat of
## the fight, for the audio agent to hang real sounds on: "<attack>_windup" and "<attack>" for each
## attack above (and erupt_windup / erupt), wake, phase2, defeat.
## Health bar: BossHealthBar, a child of the boss scene.

## It woke up and the fight started.
signal woke
## Phase 2 started (`phase` is 2).
signal phase_changed(phase: int)
## An attack's wind-up started (its name in the pattern, or &"erupt" at the end of a burrow).
signal attack_started(attack: StringName)
## Health reached zero; emitted just before Events.enemy_killed and the body is freed.
signal defeated(boss: Boss)
## Placeholder sound hook (audio agent), at the boss's position: &"wake", &"phase2", &"defeat", and
## &"<attack>_windup" / &"<attack>" for every attack (slam, charge, spit, lash, blink, summon, nova,
## beam, burrow, erupt, pools).
signal sound_cue(cue: StringName, position: Vector3)

enum Attack { NONE, SLAM, CHARGE, SPIT, LASH, BLINK, SUMMON, NOVA, BEAM, BURROW, ERUPT, POOLS }

const ERUPT_ATTACK: Attack = Attack.ERUPT

const BOSS_GROUP: StringName = &"boss"
## Pattern names. &"erupt" is not one: it is the end of a burrow.
const ATTACK_NAMES: Dictionary[StringName, Attack] = {
	&"slam": Attack.SLAM, &"charge": Attack.CHARGE, &"spit": Attack.SPIT, &"lash": Attack.LASH,
	&"blink": Attack.BLINK, &"summon": Attack.SUMMON, &"nova": Attack.NOVA, &"beam": Attack.BEAM,
	&"burrow": Attack.BURROW, &"pools": Attack.POOLS,
}
const ERUPT: StringName = &"erupt"
const BURROW: StringName = &"burrow"
const EXPOSE_PULSE: String = "pulse"
const EXPOSE_FOCUS: String = "focus"
const EXPOSE_TRACKER: String = "tracker"
const ENEMY_SCENE: String = "res://scenes/enemies/%s.tscn"
## Physics layer 1 (world): what a burrowed boss still collides with.
const WORLD_LAYER: int = 1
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
## A lash fan's points: a third on each edge, the rest on the rim.
const FAN_PARTS: int = 3

var wake_radius: float
var repath_s: float
var armour_mult: float
var exposed_s: float
var emp_damage: float
var first_attack_delay: float
var defeat_burst_points: int
var pattern: Array[StringName] = []
## The phase-2 pattern (phase2.pattern), or empty for the same pattern.
var phase2_pattern: Array[StringName] = []
var exposed_by_pulse: bool = true
var exposed_by_focus: bool = true
var exposed_by_tracker: bool = true
## An attack started at once when a pulse hits it between attacks (&"" = none).
var pulse_answer: StringName = &""
var pulse_answer_cooldown: float = 0.0

## data/enemies.json section of this boss. Set in the scene; also sets enemy_type (before any
## _ready, so the health bar child already reads the right section).
@export var boss_type: StringName = &"boss_act1":
	set(value):
		boss_type = value
		enemy_type = value

var awake: bool = false
## Held asleep by its BossArena until the player is inside the arena room: wake() does nothing and
## nothing hurts it (no damage, no exposure), so it can't be woken or fought through a doorway. Scans
## still paint it. BossArena clears it and wakes the boss once the doors have shut.
var held_asleep: bool = false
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
## Every attack's starts and hits by name (&"lash": 2), for tests and tuning.
var attack_counts: Dictionary[StringName, int] = {}
var attack_hits: Dictionary[StringName, int] = {}
## True while it is underground (burrow): no collision with the player, shots or scans.
var burrowed: bool = false
## Enemies it summoned that are still alive.
var summoned: Array[Enemy] = []

var _charge_dir: Vector3 = Vector3.FORWARD
var _charge_landed: bool = false
var _trail_carry: float = 0.0
var _repath_left: float = 0.0
var _answer_left: float = 0.0
var _lash_dir: Vector3 = Vector3.FORWARD
var _blink_to: Vector3 = Vector3.ZERO
var _beam_dir: Vector3 = Vector3.FORWARD
var _beam_sign: float = 1.0
var _beam_landed: bool = false
var _beam_paint_left: float = 0.0
var _nova_turns: int = 0
var _pool_spots: PackedVector3Array = PackedVector3Array()
var _saved_layer: int = 0
var _saved_mask: int = 0
var _burrow_trail_left: float = 0.0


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
	var section: Dictionary = Data.section(DATA_FILE, String(enemy_type))
	pattern = _read_pattern(section.get("pattern", []), "pattern")
	var phase2: Dictionary = section.get("phase2", {})
	if phase2.has("pattern"):
		phase2_pattern = _read_pattern(phase2["pattern"], "phase2.pattern")
	if pattern.is_empty():
		push_error("Boss %s: an empty pattern" % enemy_type)
		pattern.append(&"slam")
	if section.has("exposed_by"):
		var by: Array = section["exposed_by"]
		exposed_by_pulse = by.has(EXPOSE_PULSE)
		exposed_by_focus = by.has(EXPOSE_FOCUS)
		exposed_by_tracker = by.has(EXPOSE_TRACKER)
	if section.has("pulse_answer"):
		pulse_answer = StringName(String(section["pulse_answer"]))
		pulse_answer_cooldown = _num("pulse_answer_cooldown_s")
		if not ATTACK_NAMES.has(pulse_answer):
			push_error("Boss %s: unknown pulse_answer '%s'" % [enemy_type, pulse_answer])
			pulse_answer = &""
	voice.muted = true


# --- Hooks (docs/contracts.md) ---

func on_pulse_hit(world_pos: Vector3, origin: Vector3) -> void:
	if burrowed:
		return
	super(world_pos, origin)
	_pulsed()


func on_pulse_hit_untagged(world_pos: Vector3, origin: Vector3) -> void:
	if burrowed:
		return
	super(world_pos, origin)
	_pulsed()


func on_focus_hit(world_pos: Vector3, origin: Vector3) -> void:
	if burrowed:
		return
	super(world_pos, origin)
	if exposed_by_focus:
		_expose()
	else:
		wake()


## Okafor's motion tracker pinged it while it moved (MotionTracker): tagged like a pulse, and exposed
## if "tracker" is in exposed_by. It is silent, so it never starts the pulse_answer.
func on_tracker_hit(world_pos: Vector3, origin: Vector3) -> void:
	if burrowed:
		return
	super.on_pulse_hit(world_pos, origin)
	if exposed_by_tracker:
		_expose()
	else:
		wake()


## An EMP hurts it (emp_damage, through the armour) instead of killing it. Not while burrowed.
func on_emp(_origin: Vector3) -> void:
	if not burrowed and not held_asleep:
		_hurt(emp_damage)


## Armour cuts the damage unless it was scanned in the last exposed_s. Never staggers it. Nothing
## hurts it while it is burrowed.
func take_damage(amount: float, _hit_pos: Vector3, _from: Vector3) -> void:
	if burrowed:
		return
	_hurt(amount * (NO_MULT if is_exposed() else armour_mult))


## Ignores the director: the boss only hunts the player.
func alert_to(_origin: Vector3) -> bool:
	return false


func is_exposed() -> bool:
	return exposed_left > 0.0


func health_fraction() -> float:
	return clampf(health / max_health, 0.0, 1.0) if max_health > 0.0 else 0.0


## Wakes it (the player came close, shot or scanned it). Safe to call twice. Does nothing while
## held_asleep.
func wake() -> void:
	if awake or dead or held_asleep:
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
	_answer_left = maxf(_answer_left - delta, 0.0)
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
			match attack:
				Attack.BEAM:
					return _beam_tick(delta, player)
				Attack.BURROW:
					return _burrow_velocity(delta, player)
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
	var cycle: Array[StringName] = phase2_pattern if phase == PHASE_TWO and not phase2_pattern.is_empty() else pattern
	var next: StringName = cycle[pattern_index % cycle.size()]
	pattern_index += 1
	if next == &"slam" and _flat_distance_to(player.global_position) > _attack_num(&"slam", "trigger_m"):
		next = &"charge"
	_begin(next, player)


## Starts the wind-up of attack `attack_name` aimed at `player`.
func _begin(attack_name: StringName, player: Player) -> void:
	var windup_name: StringName = attack_name
	attack = ERUPT_ATTACK if attack_name == ERUPT else ATTACK_NAMES[attack_name]
	state = State.WINDUP
	_state_left = _attack_num(_data_name(attack_name), "windup_s" if attack_name != ERUPT else "erupt_windup_s") * _phase_value("windup_mult")
	if attack_name != ERUPT:
		attacks_started += 1
		attack_counts[attack_name] = attack_counts.get(attack_name, 0) + 1
	voice.snarl()
	var cloud := _cloud()
	match attack:
		Attack.SLAM:
			slams += 1
			_paint_ring(cloud, global_position, _attack_num(&"slam", "radius_m"), _attack_int(&"slam", "telegraph_points"), _state_left)
		Attack.CHARGE:
			charges += 1
			_charge_dir = _flat_dir_to(player.global_position)
			_paint_line(cloud, _charge_dir, _attack_num(&"charge", "telegraph_length_m"), _attack_int(&"charge", "telegraph_points"), _state_left)
		Attack.SPIT:
			spits += 1
		Attack.LASH:
			_lash_dir = _flat_dir_to(player.global_position)
			_paint_fan(cloud, _lash_dir, _attack_num(&"lash", "range_m"), deg_to_rad(_attack_num(&"lash", "arc_deg")), _attack_int(&"lash", "telegraph_points"), _state_left)
		Attack.BLINK:
			_blink_to = _blink_spot(player)
			_paint_ring(cloud, _blink_to, _attack_num(&"blink", "radius_m"), _attack_int(&"blink", "telegraph_points"), _state_left)
		Attack.SUMMON:
			_paint_ring(cloud, global_position, _attack_num(&"summon", "radius_m"), _attack_int(&"summon", "telegraph_points"), _state_left)
		Attack.NOVA:
			_paint_ring(cloud, global_position, tag.outline_radius_m * 2.0, _attack_int(&"nova", "telegraph_points"), _state_left)
		Attack.BEAM:
			var half: float = deg_to_rad(_attack_num(&"beam", "arc_deg")) * 0.5
			_beam_dir = _flat_dir_to(player.global_position).rotated(Vector3.UP, -half * _beam_sign)
			_paint_line(cloud, _beam_dir, _attack_num(&"beam", "length_m"), _attack_int(&"beam", "telegraph_points"), _state_left)
		Attack.BURROW:
			_paint_ring(cloud, global_position, tag.outline_radius_m * 1.5, _attack_int(&"burrow", "telegraph_points"), _state_left)
		ERUPT_ATTACK:
			windup_name = ERUPT
			_paint_ring(cloud, global_position, _attack_num(&"burrow", "erupt_radius_m"), _attack_int(&"burrow", "telegraph_points"), _state_left)
		Attack.POOLS:
			_pool_spots = _pool_positions(player)
			var radius: float = _attack_num(&"pools", "radius_m")
			for spot: Vector3 in _pool_spots:
				_paint_ring(cloud, spot, radius, _attack_int(&"pools", "telegraph_points"), _state_left)
	_cue(StringName(String(windup_name) + "_windup"))
	if cloud != null and not burrowed:
		tag.paint_shell_world(cloud, strike_shell_points, strike_shell_lifetime, 0.0)
	attack_started.emit(windup_name)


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
		Attack.LASH:
			_lash()
			_recover(&"lash")
		Attack.BLINK:
			_blink()
			_recover(&"blink")
		Attack.SUMMON:
			_summon()
			_recover(&"summon")
		Attack.NOVA:
			_nova()
			_recover(&"nova")
		Attack.BEAM:
			state = State.LUNGING
			_state_left = _attack_num(&"beam", "sweep_s")
			_beam_landed = false
			_beam_paint_left = 0.0
			_cue(&"beam")
		Attack.BURROW:
			_go_under()
			state = State.LUNGING
			_state_left = _attack_num(&"burrow", "max_s")
			_burrow_trail_left = 0.0
			_cue(&"burrow")
		ERUPT_ATTACK:
			_erupt()
			_recover(&"burrow")
		Attack.POOLS:
			_pools()
			_recover(&"pools")
		_:
			_recover(&"slam")


func _recover(attack_name: StringName) -> void:
	state = State.RECOVERING
	_state_left = _attack_num(attack_name, "recover_s") * _phase_value("recover_mult")
	cooldown_left = 0.0


func _slam() -> void:
	var radius: float = _attack_num(&"slam", "radius_m")
	_paint_ring(_cloud(), global_position, radius, _attack_int(&"slam", "ring_points"), _attack_num(&"slam", "ring_lifetime_s"))
	Events.camera_shake_requested.emit(_attack_num(&"slam", "shake_strength"), _attack_num(&"slam", "shake_s"))
	Events.noise_made.emit(global_position, _attack_num(&"slam", "noise_radius_m"), self)
	_cue(&"slam")
	var player: Player = _get_player()
	if player != null and not player.dead and _flat_distance_to(player.global_position) <= radius:
		if player.take_damage(_attack_num(&"slam", "damage"), global_position):
			slam_hits += 1
			_landed(&"slam")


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
			_landed(&"charge")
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
	var count: int = _count(&"spit")
	var spread: float = deg_to_rad(_attack_num(&"spit", "spread_deg"))
	for i: int in count:
		var t: float = 0.0 if count == 1 else float(i) / float(count - 1) - 0.5
		_fire_glob(&"spit", aim.rotated(Vector3.UP, t * spread))
	_cue(&"spit")


## One BossProjectile of attack `attack_name` (spit, nova) flying along `dir`.
func _fire_glob(attack_name: StringName, dir: Vector3) -> void:
	var glob := BossProjectile.new()
	glob.name = "BossGlob"
	glob.direction = dir
	glob.speed = _attack_num(attack_name, "speed_mps")
	glob.range_m = _attack_num(attack_name, "range_m")
	glob.hit_radius = _attack_num(attack_name, "hit_radius_m")
	glob.damage = _attack_num(attack_name, "damage")
	glob.trail_interval = _attack_num(attack_name, "trail_interval_s")
	glob.trail_lifetime = _attack_num(attack_name, "trail_lifetime_s")
	glob.ended.connect(_on_glob_ended.bind(attack_name))
	get_parent().add_child(glob)
	glob.global_position = global_position + Vector3.UP * _attack_num(attack_name, "height_m")


func _on_glob_ended(hit_player: bool, attack_name: StringName) -> void:
	if hit_player:
		if attack_name == &"spit":
			spit_hits += 1
		_landed(attack_name)


func _landed(attack_name: StringName) -> void:
	attack_hits[attack_name] = attack_hits.get(attack_name, 0) + 1
	attacks_landed += 1


func _lash() -> void:
	var range_m: float = _attack_num(&"lash", "range_m")
	var arc: float = deg_to_rad(_attack_num(&"lash", "arc_deg"))
	_paint_fan(_cloud(), _lash_dir, range_m, arc, _attack_int(&"lash", "swipe_points"), _attack_num(&"lash", "swipe_lifetime_s"))
	_cue(&"lash")
	var player: Player = _get_player()
	if player == null or player.dead or _flat_distance_to(player.global_position) > range_m:
		return
	if _lash_dir.angle_to(_flat_dir_to(player.global_position)) <= arc * 0.5:
		if player.take_damage(_attack_num(&"lash", "damage"), global_position):
			_landed(&"lash")


## Where a blink lands: offset_m from the player, on the side away from the boss, on the navmesh.
func _blink_spot(player: Player) -> Vector3:
	var away: Vector3 = -_flat_dir_to(player.global_position)
	var side: Vector3 = away.rotated(Vector3.UP, randf_range(-1.0, 1.0) * deg_to_rad(_attack_num(&"blink", "spread_deg")))
	return _on_navmesh(player.global_position - side * _attack_num(&"blink", "offset_m"))


func _blink() -> void:
	var radius: float = _attack_num(&"blink", "radius_m")
	global_position = Vector3(_blink_to.x, global_position.y, _blink_to.z)
	velocity = Vector3.ZERO
	_repath_left = 0.0
	_paint_ring(_cloud(), global_position, radius, _attack_int(&"blink", "ring_points"), _attack_num(&"blink", "ring_lifetime_s"))
	Events.noise_made.emit(global_position, _attack_num(&"blink", "noise_radius_m"), self)
	_cue(&"blink")
	var player: Player = _get_player()
	if player != null and not player.dead and _flat_distance_to(player.global_position) <= radius:
		if player.take_damage(_attack_num(&"blink", "damage"), global_position):
			_landed(&"blink")


## Drops the adds that died or were freed from `summoned`; returns how many are left.
func alive_summons() -> int:
	# Untyped loop: a freed add can't go through a typed loop variable or lambda argument.
	var alive: Array[Enemy] = []
	for add: Variant in summoned:
		if is_instance_valid(add) and not (add as Enemy).dead:
			alive.append(add as Enemy)
	summoned = alive
	return summoned.size()


func _summon() -> void:
	var room: int = _attack_int(&"summon", "max_alive") - alive_summons()
	var count: int = mini(_count(&"summon"), room)
	var ids: Array = Data.section(DATA_FILE, String(enemy_type) + ".summon")["enemies"]
	var radius: float = _attack_num(&"summon", "radius_m")
	var player: Player = _get_player()
	_cue(&"summon")
	for i: int in count:
		var id: String = String(ids[i % ids.size()])
		var scene := load(ENEMY_SCENE % id) as PackedScene
		if scene == null:
			push_error("Boss %s: summon.enemies has an unknown enemy '%s'" % [enemy_type, id])
			continue
		var add := scene.instantiate() as Enemy
		var angle: float = TAU * float(i) / float(maxi(count, 1)) + randf() * TAU / float(maxi(count, 1))
		var spot: Vector3 = _on_navmesh(global_position + Vector3(cos(angle), 0.0, sin(angle)) * radius)
		get_parent().add_child(add)
		add.global_position = spot
		summoned.append(add)
		if player != null and not player.dead:
			add.alert_to(player.global_position)
	_paint_ring(_cloud(), global_position, radius, _attack_int(&"summon", "telegraph_points"), _attack_num(&"summon", "ring_lifetime_s"))


func _nova() -> void:
	var count: int = _count(&"nova")
	var turn: float = deg_to_rad(_attack_num(&"nova", "offset_deg")) * _nova_turns
	_nova_turns += 1
	for i: int in count:
		_fire_glob(&"nova", Vector3.FORWARD.rotated(Vector3.UP, turn + TAU * float(i) / float(count)))
	_cue(&"nova")


## The beam sweeps from its start angle through arc_deg over sweep_s, painted as it goes.
func _beam_tick(delta: float, player: Player) -> Vector3:
	var sweep_s: float = _attack_num(&"beam", "sweep_s")
	var arc: float = deg_to_rad(_attack_num(&"beam", "arc_deg"))
	var step: float = arc * delta / sweep_s if sweep_s > 0.0 else arc
	_beam_dir = _beam_dir.rotated(Vector3.UP, step * _beam_sign)
	_state_left -= delta
	var length: float = _attack_num(&"beam", "length_m")
	_beam_paint_left -= delta
	if _beam_paint_left <= 0.0:
		_beam_paint_left = _attack_num(&"beam", "paint_interval_s")
		_paint_line(_cloud(), _beam_dir, length, _attack_int(&"beam", "line_points"), _attack_num(&"beam", "line_lifetime_s"))
	if not _beam_landed and player != null and not player.dead:
		var to: Vector3 = player.global_position - global_position
		to.y = 0.0
		var along: float = to.dot(_beam_dir)
		if along > 0.0 and along <= length and (to - _beam_dir * along).length() <= _attack_num(&"beam", "width_m"):
			_beam_landed = true
			if player.take_damage(_attack_num(&"beam", "damage"), global_position):
				_landed(&"beam")
	if _state_left <= 0.0:
		_beam_sign = -_beam_sign
		_recover(&"beam")
	return Vector3.ZERO


## Underground: no collision with the player, shots or scans; it still stands on the world.
func _go_under() -> void:
	burrowed = true
	_saved_layer = collision_layer
	_saved_mask = collision_mask
	collision_layer = 0
	collision_mask = WORLD_LAYER
	exposed_left = 0.0


func _come_up() -> void:
	if not burrowed:
		return
	burrowed = false
	collision_layer = _saved_layer
	collision_mask = _saved_mask


## Burrowed, it heads under the player fast; close enough (or out of time) it winds up to erupt.
func _burrow_velocity(delta: float, player: Player) -> Vector3:
	_state_left -= delta
	_burrow_trail_left -= delta
	var cloud := _cloud()
	if cloud != null and _burrow_trail_left <= 0.0:
		_burrow_trail_left = _attack_num(&"burrow", "trail_interval_s")
		cloud.add_point(global_position + Vector3.UP * MARK_HEIGHT_M, PointCloud.PointType.ENEMY, _attack_num(&"burrow", "trail_lifetime_s"))
	if player == null or player.dead or _state_left <= 0.0 \
			or _flat_distance_to(player.global_position) <= _attack_num(&"burrow", "arrive_m"):
		velocity = Vector3.ZERO
		_begin(ERUPT, player)
		return Vector3.ZERO
	_repath_left -= delta
	if _repath_left <= 0.0:
		_repath_left = repath_s
		_go_to(player.global_position)
	var next: Variant = nav.next_point(player.global_position)
	var point: Vector3 = player.global_position if next == null else next as Vector3
	return _steer(point, _attack_num(&"burrow", "speed_mps") * _phase_value("speed_mult"))


func _erupt() -> void:
	_come_up()
	var radius: float = _attack_num(&"burrow", "erupt_radius_m")
	_paint_ring(_cloud(), global_position, radius, _attack_int(&"burrow", "ring_points"), _attack_num(&"burrow", "ring_lifetime_s"))
	Events.camera_shake_requested.emit(_attack_num(&"burrow", "shake_strength"), _attack_num(&"burrow", "shake_s"))
	Events.noise_made.emit(global_position, _attack_num(&"burrow", "noise_radius_m"), self)
	_cue(ERUPT)
	var player: Player = _get_player()
	if player != null and not player.dead and _flat_distance_to(player.global_position) <= radius:
		if player.take_damage(_attack_num(&"burrow", "damage"), global_position):
			_landed(&"burrow")


## One pool under the player, the rest scattered within spread_m of them, all on the navmesh.
func _pool_positions(player: Player) -> PackedVector3Array:
	var out := PackedVector3Array()
	var spread: float = _attack_num(&"pools", "spread_m")
	for i: int in _count(&"pools"):
		var offset := Vector3.ZERO
		if i > 0:
			var angle: float = randf() * TAU
			offset = Vector3(cos(angle), 0.0, sin(angle)) * spread * sqrt(randf())
		out.append(_on_navmesh(player.global_position + offset))
	return out


func _pools() -> void:
	_cue(&"pools")
	for spot: Vector3 in _pool_spots:
		var pool := BossHazard.new()
		pool.name = "BossPool"
		pool.radius = _attack_num(&"pools", "radius_m")
		pool.lifetime = _attack_num(&"pools", "lifetime_s")
		pool.damage = _attack_num(&"pools", "damage")
		pool.tick_s = _attack_num(&"pools", "tick_s")
		pool.ring_points = _attack_int(&"pools", "ring_points")
		pool.paint_interval = _attack_num(&"pools", "paint_interval_s")
		pool.hurt.connect(func() -> void: _landed(&"pools"))
		get_parent().add_child(pool)
		pool.global_position = Vector3(spot.x, global_position.y, spot.z)


# --- Health and death ---

func _expose() -> void:
	if held_asleep:
		return
	exposed_left = exposed_s
	wake()


## A pulse hit it: exposed (if pulses expose it), and its pulse_answer between attacks.
func _pulsed() -> void:
	if held_asleep:
		return
	if exposed_by_pulse:
		_expose()
	else:
		wake()
	if pulse_answer.is_empty() or _answer_left > 0.0 or dead or attack != Attack.NONE or state != State.CHASING:
		return
	var player: Player = _get_player()
	if player == null or player.dead:
		return
	_answer_left = pulse_answer_cooldown
	_begin(pulse_answer, player)


func _hurt(amount: float) -> void:
	if dead or amount <= 0.0 or held_asleep:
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
	if Data.has_value(DATA_FILE, _key + "summon.die_with_boss") and _flag("summon.die_with_boss"):
		alive_summons()
		for add: Enemy in summoned:
			add.on_emp(global_position)
	summoned.clear()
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


func _paint_ring(cloud: PointCloud, centre: Vector3, radius: float, count: int, lifetime: float) -> void:
	if cloud == null:
		return
	var at := Vector3(centre.x, global_position.y, centre.z)
	for i: int in count:
		var angle: float = TAU * float(i) / float(count)
		cloud.add_point(at + Vector3(cos(angle) * radius, MARK_HEIGHT_M, sin(angle) * radius), PointCloud.PointType.ENEMY, lifetime)


## A fan of points in front of it: its two edges and the arc at `range_m`.
func _paint_fan(cloud: PointCloud, dir: Vector3, range_m: float, arc: float, count: int, lifetime: float) -> void:
	if cloud == null or count <= 0:
		return
	var edge: int = count / FAN_PARTS
	for i: int in edge:
		var along: float = range_m * float(i + 1) / float(edge)
		for side: float in [-0.5, 0.5]:
			cloud.add_point(global_position + dir.rotated(Vector3.UP, arc * side) * along + Vector3.UP * MARK_HEIGHT_M, PointCloud.PointType.ENEMY, lifetime)
	var rim: int = count - edge * 2
	for i: int in rim:
		var t: float = (float(i) / float(maxi(rim - 1, 1))) - 0.5
		cloud.add_point(global_position + dir.rotated(Vector3.UP, arc * t) * range_m + Vector3.UP * MARK_HEIGHT_M, PointCloud.PointType.ENEMY, lifetime)


func _paint_line(cloud: PointCloud, dir: Vector3, length: float, count: int, lifetime: float) -> void:
	if cloud == null:
		return
	for i: int in count:
		var along: float = length * float(i + 1) / float(count)
		cloud.add_point(global_position + dir * along + Vector3.UP * MARK_HEIGHT_M, PointCloud.PointType.ENEMY, lifetime)


## The data section of an attack (erupt is part of burrow).
func _data_name(attack_name: StringName) -> StringName:
	return BURROW if attack_name == ERUPT else attack_name


## An attack's count, plus phase2.<attack>_count_add in phase 2 (if given).
func _count(attack_name: StringName) -> int:
	var count: int = _attack_int(attack_name, "count")
	var add_key: String = "%s_count_add" % attack_name
	if phase == PHASE_TWO and Data.has_value(DATA_FILE, _key + "phase2." + add_key):
		count += _phase_int(add_key)
	return count


func _read_pattern(entries: Array, where: String) -> Array[StringName]:
	var out: Array[StringName] = []
	for entry: Variant in entries:
		var attack_name := StringName(String(entry))
		if ATTACK_NAMES.has(attack_name):
			out.append(attack_name)
		else:
			push_error("Boss: unknown attack '%s' in %s.%s" % [attack_name, enemy_type, where])
	return out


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
