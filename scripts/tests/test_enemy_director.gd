extends XenoTestScene
## Test: the AI director. Noise, damage and time raise the threat meter (Events.threat_changed).
## Early on a pulse sends Drifters: a group spawns at the hidden marker nearest the noise and walks
## to it. Stalkers come over time, one at a time at first. At the peak a surge (Events.surge_started)
## pours in a Swarm that heads for the player; then Events.surge_ended and a forced quiet stretch
## with no spawns, then the build starts again. Nothing ever spawns in the player's sight.
## Play (F6): pulse (Space) and shoot (LMB) to raise the threat; F3 shows the meter, the phase, the
## time to the next spawn and every enemy's state. Spawn markers: two in sight of the start
## (never used), three hidden in Room B. F1 shows the grey box.

const SETTLE_FRAMES: int = 10
const TARGET_TOLERANCE_M: float = 0.5
const THREAT_TOLERANCE: float = 0.02
const EXTRA_FRAMES: int = 20
const HIDDEN_PREFIX: String = "Hidden"
const DAMAGE: float = 10.0

var _threats: PackedFloat32Array = PackedFloat32Array()
var _surges_started: int = 0
var _surges_ended: int = 0
var _spawned: Array[Enemy] = []
var _markers_used: PackedStringArray = PackedStringArray()

@onready var _level: GreyBoxLevel = $GreyBox01
@onready var _player: Player = $Player
@onready var _director: Director = $Director


func setup() -> void:
	_player.global_position = _level.get_spawn("PlayerSpawn")
	if is_headless():
		_player.sweep.enabled = false


func run_checks() -> void:
	await wait_physics_frames(SETTLE_FRAMES)
	Events.threat_changed.connect(_on_threat_changed)
	Events.surge_started.connect(func() -> void: _surges_started += 1)
	Events.surge_ended.connect(func() -> void: _surges_ended += 1)
	_director.enemy_spawned.connect(_on_enemy_spawned)
	var key: String = "director."
	var threshold: float = _num(key + "surge_threshold")

	check(get_tree().get_first_node_in_group(Director.GROUP) == _director, "the director is in group director")
	check(_director.phase == Director.Phase.BUILD and _director.threat < THREAT_TOLERANCE, "it starts in BUILD with an empty meter")
	check(not _director.is_hidden($EnemySpawns/VisibleNear) and not _director.is_hidden($EnemySpawns/VisibleCorridor),
		"markers in sight of the player (or too close) don't count as hidden")
	check(_director.is_hidden($EnemySpawns/HiddenB1) and _director.is_hidden($EnemySpawns/HiddenB2) and _director.is_hidden($EnemySpawns/HiddenB3),
		"markers behind walls do")

	# Early noise: the threat rises and Drifters come to it.
	var before: float = _director.threat
	var origin: Vector3 = _player.global_position
	check(_player.emitter.try_pulse(), "the player pulses")
	var gain: float = Data.num("pulse", "noise_radius_m") * _num(key + "noise_threat_per_m")
	check(_director.threat >= before + gain - THREAT_TOLERANCE, "the pulse raises the threat by noise_threat_per_m x its radius (%.3f)" % _director.threat)
	check(_threats.size() > 0 and is_equal_approx(_threats[_threats.size() - 1], _director.threat), "Events.threat_changed reports it")
	var drifters: Array[Enemy] = _of_type(&"drifter")
	check(drifters.size() >= Data.integer("enemies", "drifter.group_size_min") and drifters.size() <= Data.integer("enemies", "drifter.group_size_max"),
		"a group of Drifters spawns for the noise (%d)" % drifters.size())
	check(_markers_used.size() > 0 and _markers_used[0] == "HiddenB1", "at the hidden marker nearest the noise (%s)" % ", ".join(_markers_used))
	var all_heading: bool = not drifters.is_empty()
	for drifter: Enemy in drifters:
		all_heading = all_heading and drifter.state == Enemy.State.INVESTIGATING and _flat(drifter.target_position).distance_to(_flat(origin)) < TARGET_TOLERANCE_M
	check(all_heading, "every new Drifter heads for the noise")

	# Another noise within the cooldown: more threat, no more Drifters.
	before = _director.threat
	check(_player.gun.try_fire(), "the player fires")
	check(_director.threat > before and _of_type(&"drifter").size() == drifters.size(),
		"a gunshot raises the threat, but no new group within drifter_noise_cooldown_s")
	before = _director.threat
	_player.take_damage(DAMAGE, _player.global_position)
	check(_director.threat >= before + DAMAGE * _num(key + "damage_threat_per_hp") - THREAT_TOLERANCE, "taking damage raises the threat")
	before = _director.threat
	await wait_physics_frames(SETTLE_FRAMES)
	check(_director.time_on_floor > 0.0, "time on the floor counts up (%.2f s)" % _director.time_on_floor)

	# Stalkers come with time, one at a time at first.
	_director.next_stalker_left = 0.0
	await wait_physics_frames(2)
	check(_of_type(&"stalker").size() == 1, "when the stalker timer runs out a Stalker spawns")
	_director.next_stalker_left = 0.0
	await wait_physics_frames(2)
	check(_of_type(&"stalker").size() == 1 and _director.stalker_cap() == Data.integer("enemies", "director.stalker_max_start"),
		"early on the cap is stalker_max_start: no second Stalker")

	# A Sponge comes later still, one at a time.
	check(_of_type(&"sponge").is_empty() and _director.next_sponge_left > 0.0, "the first Sponge waits for sponge.spawn.first_s")
	_director.next_sponge_left = 0.0
	await wait_physics_frames(2)
	check(_of_type(&"sponge").size() == 1, "when the sponge timer runs out a Sponge spawns")
	_director.next_sponge_left = 0.0
	await wait_physics_frames(2)
	check(_of_type(&"sponge").size() == Data.integer("enemies", "sponge.spawn.max_alive"), "no more than sponge.spawn.max_alive at once")
	for sponge: Enemy in _of_type(&"sponge"):
		sponge.on_emp(sponge.global_position)
	await wait_physics_frames(1)

	# The peak: a surge pours in the Swarm.
	for drifter: Enemy in _of_type(&"drifter"):
		drifter.on_emp(drifter.global_position)
	_director.pressure = threshold
	await wait_physics_frames(2)
	check(_surges_started == 1 and _director.phase == Director.Phase.SURGE, "at surge_threshold the surge starts (Events.surge_started)")
	check(is_equal_approx(_director.threat, 1.0) and _threats[_threats.size() - 1] == 1.0, "the meter is full during the surge")
	var swarm_count: int = Data.integer("enemies", "director.swarm_count")
	var swarm_frames: int = ceili(swarm_count * _num(key + "swarm_spawn_interval_s") * Engine.physics_ticks_per_second) + EXTRA_FRAMES
	await wait_physics_frames(swarm_frames)
	var swarm: Array[Enemy] = _of_type(&"swarm")
	check(swarm.size() == swarm_count, "the Swarm pours in: %d of swarm_count %d" % [swarm.size(), swarm_count])
	# Each heads for roughly where the player is: its pack goal (beside, or ahead of, the player) off
	# by at most retarget_error_max_m, snapped to the navigation mesh.
	var near_enough: float = _num("swarm.pack.flank_offset_m") + _num("swarm.retarget_error_max_m") \
		+ _player.move_speed * _num("swarm.pack.intercept_lead_max_s") + TARGET_TOLERANCE_M
	var all_coming: bool = not swarm.is_empty()
	for one: Enemy in swarm:
		all_coming = all_coming and one.state == Enemy.State.INVESTIGATING \
			and _flat(one.target_position).distance_to(_flat(_player.global_position)) < near_enough
	check(all_coming, "each Swarm heads for roughly where the player is (within %.1f m)" % near_enough)
	var shell := swarm[0] as Swarm
	shell.take_damage(Data.num("weapons", "assault_rifle.damage"), shell.global_position, _player.global_position)
	check(shell.dead, "a Swarm dies to one rifle hit")
	var drifter_count: int = _of_type(&"drifter").size()
	_player.emitter.cooldown_left = 0.0
	_director.drifter_cooldown_left = 0.0
	check(_player.emitter.try_pulse(), "the player pulses during the surge")
	check(_of_type(&"drifter").size() == drifter_count, "during a surge noise spawns no Drifters")

	# Relief: a forced quiet stretch.
	var pressure_before: float = _director.pressure
	_director.phase_left = 0.0
	await wait_physics_frames(2)
	check(_surges_ended == 1 and _director.phase == Director.Phase.RELIEF, "the surge ends (Events.surge_ended) into the quiet stretch")
	check(_director.threat <= pressure_before * _num(key + "relief_pressure_mult") + THREAT_TOLERANCE,
		"the meter drops to relief_pressure_mult of the pressure (%.2f)" % _director.threat)
	var spawns_before: int = _spawned.size()
	_player.emitter.cooldown_left = 0.0
	_director.next_stalker_left = 0.0
	check(_player.emitter.try_pulse(), "the player pulses in the quiet stretch")
	await wait_physics_frames(2)
	check(_spawned.size() == spawns_before, "nothing spawns in the quiet stretch")
	_director.phase_left = 0.0
	await wait_physics_frames(2)
	check(_director.phase == Director.Phase.BUILD, "after quiet_duration_s the build starts again")

	var all_hidden: bool = true
	for marker_name: String in _markers_used:
		all_hidden = all_hidden and marker_name.begins_with(HIDDEN_PREFIX)
	check(all_hidden and _markers_used.size() == _spawned.size(), "every spawn (%d) used a hidden marker" % _spawned.size())


func _of_type(type: StringName) -> Array[Enemy]:
	var out: Array[Enemy] = []
	for enemy: Enemy in _spawned:
		if is_instance_valid(enemy) and not enemy.dead and enemy.enemy_type == type:
			out.append(enemy)
	return out


func _num(path: String) -> float:
	return Data.num("enemies", path)


func _flat(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)


func _on_threat_changed(level: float) -> void:
	_threats.append(level)


func _on_enemy_spawned(enemy: Enemy, marker: Node3D) -> void:
	_spawned.append(enemy)
	_markers_used.append(marker.name)
