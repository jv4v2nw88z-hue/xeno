class_name Director
extends Node3D
## The AI director (docs/05-enemies-director.md): tension, a peak, then relief, instead of fixed
## waves. Put one in a floor scene (or the run scene) next to the level; it finds the player, the
## spawn markers (group "enemy_spawn") and everything else by group.
##
## Threat meter (0..1, Events.threat_changed) = pressure + heat:
##   - pressure builds with time on the floor (time_threat_per_s) and faster at low player health
##     (low_health_threat_per_s x the health missing);
##   - heat jumps with noise (noise_threat_per_m x the noise radius; one source counts at most once
##     per noise_repeat_s, so a held trigger isn't a flood), damage taken (damage_threat_per_hp) and
##     objectives (objective_threat), and cools at heat_decay_per_s.
## Phases:
##   - BUILD: Drifters answer noise early (while threat < drifter_noise_max_threat): Drifters within
##     drifter_send_radius_m are sent to it, and a fresh group may spawn at the hidden marker
##     nearest the noise. Stalkers arrive over time (from stalker_first_s, every stalker_interval_s,
##     up to a cap that grows with time). A Sponge comes later still (enemies.json sponge.spawn:
##     from first_s, every interval_s, at most max_alive). Horror tools run (HorrorTools).
##   - SURGE (threat >= surge_threshold): Events.surge_started, a Swarm pours in (swarm_count, one
##     every swarm_spawn_interval_s), threat held at 1 for surge_duration_s, then Events.surge_ended.
##   - RELIEF: a forced quiet stretch of quiet_duration_s: no spawns, no tricks, pressure cut to
##     relief_pressure_mult and heat cleared; noise counts only relief_noise_mult. Then BUILD again.
## Spawns are always out of the player's sight: at least spawn_min_distance_m away with a wall in
## between. Never more than max_alive enemies. Tuning: data/enemies.json "director" (all
## placeholders: the threat maths is an open question). F3 toggles the debug overlay.

## Every spawn, with the marker it used (tests, overlay).
signal enemy_spawned(enemy: Enemy, marker: Node3D)
signal phase_changed(phase: Phase)

enum Phase { BUILD, SURGE, RELIEF }

const GROUP: StringName = &"director"
const SPAWN_GROUP: StringName = &"enemy_spawn"
const DATA_FILE: String = "enemies"
const KEY: String = "director."
## Sight checks run from the player's chest to the marker's at this height; only the world blocks.
const EYE_HEIGHT_M: float = 1.0
const SIGHT_MASK: int = 1 << 0
const DRIFTER: StringName = &"drifter"
const STALKER: StringName = &"stalker"
const SWARM: StringName = &"swarm"
const SPONGE: StringName = &"sponge"
const SPONGE_SPAWN_KEY: String = "sponge.spawn."
const ENEMY_SCENES: Dictionary = {
	&"drifter": preload("res://scenes/enemies/drifter.tscn"),
	&"stalker": preload("res://scenes/enemies/stalker.tscn"),
	&"mimic": preload("res://scenes/enemies/mimic.tscn"),
	&"listener": preload("res://scenes/enemies/listener.tscn"),
	&"swarm": preload("res://scenes/enemies/swarm.tscn"),
	&"sponge": preload("res://scenes/enemies/sponge.tscn"),
}

## Off: the meter runs but nothing spawns (debug, tests).
@export var spawning: bool = true

var threat: float = 0.0
var phase: Phase = Phase.BUILD
var time_on_floor: float = 0.0
## The slow part of the threat (time, low health) and the fast part (noise, damage, objectives).
var pressure: float = 0.0
var heat: float = 0.0
## Seconds left in SURGE or RELIEF.
var phase_left: float = 0.0
var next_stalker_left: float = 0.0
var next_sponge_left: float = 0.0
var drifter_cooldown_left: float = 0.0
var swarm_to_spawn: int = 0
var swarm_spawn_left: float = 0.0
var surges: int = 0
var spawn_counts: Dictionary[StringName, int] = {}
var horror: HorrorTools
var overlay: EnemyDebugOverlay

var _emit_step: float
var _time_gain: float
var _low_health_gain: float
var _noise_gain: float
var _noise_repeat: float
var _damage_gain: float
var _objective_gain: float
var _heat_decay: float
var _surge_threshold: float
var _surge_s: float
var _quiet_s: float
var _relief_pressure_mult: float
var _relief_noise_mult: float
var _spawn_min_distance: float
var _max_alive: int
## The act's difficulty step (ActRules), read again at every reset (each floor).
var _act_pressure_mult: float = 1.0
var _act_max_alive_bonus: int = 0
var _group_spread: float
var _drifter_noise_max_threat: float
var _drifter_cooldown_s: float
var _drifter_send_radius: float
var _drifter_max_alive: int
var _drifter_noise_reach: float
var _stalker_first_s: float
var _stalker_interval_s: float
var _stalker_max_start: int
var _stalker_max_step_s: float
var _stalker_max: int
var _sponge_first_s: float
var _sponge_interval_s: float
var _sponge_max: int
var _swarm_count: int
var _swarm_interval: float

var _last_emitted: float = -1.0
## Instance id of each noise source -> time_on_floor when it last counted.
var _noise_times: Dictionary[int, float] = {}
var _sight_query: PhysicsRayQueryParameters3D
var _player: Player


func _ready() -> void:
	add_to_group(GROUP)
	_load_tuning()
	_sight_query = PhysicsRayQueryParameters3D.new()
	_sight_query.collision_mask = SIGHT_MASK
	horror = HorrorTools.new()
	horror.name = "HorrorTools"
	add_child(horror)
	overlay = EnemyDebugOverlay.new()
	overlay.name = "DebugOverlay"
	add_child(overlay)
	Events.noise_made.connect(_on_noise_made)
	Events.player_damaged.connect(_on_player_damaged)
	Events.objective_completed.connect(_on_objective_completed)
	Events.run_started.connect(reset)
	reset()


## Back to the start of a floor: empty meter, BUILD, timers from the top.
func reset() -> void:
	_act_pressure_mult = ActRules.num("director_pressure_mult")
	_act_max_alive_bonus = ActRules.integer("director_max_alive_bonus")
	threat = 0.0
	pressure = 0.0
	heat = 0.0
	time_on_floor = 0.0
	phase = Phase.BUILD
	phase_left = 0.0
	next_stalker_left = _stalker_first_s
	next_sponge_left = _sponge_first_s
	drifter_cooldown_left = 0.0
	swarm_to_spawn = 0
	surges = 0
	_noise_times.clear()
	_emit_threat(true)


func phase_name() -> String:
	return Phase.keys()[phase]


## Enemies alive of `type` (any type if empty), counting disguised Mimics.
func alive_count(type: StringName = &"") -> int:
	var count: int = 0
	for enemy: Enemy in _all_enemies():
		if not enemy.dead and (type == &"" or enemy.enemy_type == type):
			count += 1
	return count


## How many Stalkers may be alive now: more the longer you stay.
func stalker_cap() -> int:
	return mini(_stalker_max, _stalker_max_start + floori(time_on_floor / _stalker_max_step_s))


## One line on what comes next, for the debug overlay.
func spawn_status() -> String:
	match phase:
		Phase.SURGE:
			return "SURGE %.1f s left, swarm %d to come, next in %.1f s" % [phase_left, swarm_to_spawn, maxf(swarm_spawn_left, 0.0)]
		Phase.RELIEF:
			return "QUIET %.1f s left" % phase_left
	return "next stalker in %.1f s (%d/%d), drifters on noise in %.1f s" % [maxf(next_stalker_left, 0.0), alive_count(STALKER), stalker_cap(), maxf(drifter_cooldown_left, 0.0)]


## True if `marker` is far enough from the player and a wall hides it.
func is_hidden(marker: Node3D) -> bool:
	var player: Player = _get_player()
	if player == null:
		return true
	var flat: Vector3 = marker.global_position - player.global_position
	flat.y = 0.0
	if flat.length() < _spawn_min_distance:
		return false
	_sight_query.from = player.global_position + Vector3.UP * EYE_HEIGHT_M
	_sight_query.to = marker.global_position + Vector3.UP * EYE_HEIGHT_M
	return not get_world_3d().direct_space_state.intersect_ray(_sight_query).is_empty()


## Spawns one enemy of `type` at `marker` (offset by `offset`). Returns it, or null at the cap.
func spawn(type: StringName, marker: Node3D, offset: Vector3 = Vector3.ZERO) -> Enemy:
	if alive_count() >= _max_alive + _act_max_alive_bonus or not ENEMY_SCENES.has(type):
		return null
	var enemy := (ENEMY_SCENES[type] as PackedScene).instantiate() as Enemy
	enemy.name = "%s%d" % [String(type).capitalize(), spawn_counts.get(type, 0) + 1]
	get_parent().add_child(enemy)
	enemy.global_position = marker.global_position + offset
	spawn_counts[type] = spawn_counts.get(type, 0) + 1
	enemy_spawned.emit(enemy, marker)
	return enemy


func _physics_process(delta: float) -> void:
	var player: Player = _get_player()
	if player == null or player.dead:
		return
	time_on_floor += delta
	drifter_cooldown_left = maxf(drifter_cooldown_left - delta, 0.0)
	match phase:
		Phase.BUILD:
			pressure += (_time_gain + _low_health_gain * (1.0 - player.health_fraction())) * _act_pressure_mult * delta
			_cool(delta)
			_tick_stalkers(delta)
			_tick_sponges(delta)
			if pressure + heat >= _surge_threshold:
				_start_surge()
		Phase.SURGE:
			phase_left -= delta
			_tick_swarm(delta)
			if phase_left <= 0.0:
				_end_surge()
		Phase.RELIEF:
			_cool(delta)
			phase_left -= delta
			if phase_left <= 0.0:
				_set_phase(Phase.BUILD)
	_emit_threat(false)
	horror.tick(delta, threat, phase == Phase.BUILD)


func _cool(delta: float) -> void:
	heat = maxf(heat - _heat_decay * delta, 0.0)


func _start_surge() -> void:
	surges += 1
	phase_left = _surge_s
	swarm_to_spawn = _swarm_count
	swarm_spawn_left = 0.0
	_set_phase(Phase.SURGE)
	Events.surge_started.emit()


func _end_surge() -> void:
	swarm_to_spawn = 0
	phase_left = _quiet_s
	pressure *= _relief_pressure_mult
	heat = 0.0
	_set_phase(Phase.RELIEF)
	Events.surge_ended.emit()


func _set_phase(new_phase: Phase) -> void:
	phase = new_phase
	phase_changed.emit(new_phase)


func _tick_stalkers(delta: float) -> void:
	next_stalker_left -= delta
	if next_stalker_left > 0.0:
		return
	next_stalker_left = _stalker_interval_s
	if not spawning or alive_count(STALKER) >= stalker_cap():
		return
	var marker: Node3D = _pick_marker()
	if marker != null:
		spawn(STALKER, marker)


func _tick_sponges(delta: float) -> void:
	next_sponge_left -= delta
	if next_sponge_left > 0.0:
		return
	next_sponge_left = _sponge_interval_s
	if not spawning or alive_count(SPONGE) >= _sponge_max:
		return
	var marker: Node3D = _pick_marker()
	if marker != null:
		spawn(SPONGE, marker)


func _tick_swarm(delta: float) -> void:
	swarm_spawn_left -= delta
	while swarm_spawn_left <= 0.0 and swarm_to_spawn > 0:
		swarm_spawn_left += _swarm_interval
		swarm_to_spawn -= 1
		if not spawning:
			continue
		var marker: Node3D = _pick_marker()
		if marker != null:
			spawn(SWARM, marker)


func _on_noise_made(origin: Vector3, radius: float, source: Node) -> void:
	var player: Player = _get_player()
	if player == null or player.dead or phase == Phase.SURGE:
		return
	var id: int = source.get_instance_id() if source != null else 0
	if time_on_floor - _noise_times.get(id, -INF) < _noise_repeat:
		return
	_noise_times[id] = time_on_floor
	var gain: float = radius * _noise_gain
	if phase == Phase.RELIEF:
		gain *= _relief_noise_mult
	heat += gain
	if phase == Phase.BUILD and pressure + heat < _drifter_noise_max_threat:
		_send_drifters(origin)
	_emit_threat(false)


## Early on, Drifters answer noise: those near enough are sent, and a new group may come.
func _send_drifters(origin: Vector3) -> void:
	for enemy: Enemy in _all_enemies():
		if enemy.enemy_type == DRIFTER and enemy.global_position.distance_to(origin) <= _drifter_send_radius:
			enemy.alert_to(origin)
	if not spawning or drifter_cooldown_left > 0.0 or alive_count(DRIFTER) >= _drifter_max_alive:
		return
	var marker: Node3D = _pick_marker(origin)
	if marker == null:
		return
	drifter_cooldown_left = _drifter_cooldown_s
	var size: int = randi_range(Data.integer(DATA_FILE, "drifter.group_size_min"), Data.integer(DATA_FILE, "drifter.group_size_max"))
	size = mini(size, _drifter_max_alive - alive_count(DRIFTER))
	for i: int in size:
		var angle: float = TAU * float(i) / float(size)
		var drifter: Enemy = spawn(DRIFTER, marker, Vector3(cos(angle), 0.0, sin(angle)) * _group_spread)
		if drifter != null:
			drifter.alert_to(origin)


func _on_player_damaged(amount: float, _health: float, _source_position: Vector3) -> void:
	if phase != Phase.SURGE:
		heat += amount * _damage_gain
		_emit_threat(false)


func _on_objective_completed(_id: String) -> void:
	if phase != Phase.SURGE:
		heat += _objective_gain
		_emit_threat(false)


## A hidden spawn marker: the one nearest `near` within drifter reach of it if given, else any.
func _pick_marker(near: Variant = null) -> Node3D:
	var best: Node3D = null
	var best_distance: float = INF
	var hidden: Array[Node3D] = []
	for node: Node in get_tree().get_nodes_in_group(SPAWN_GROUP):
		var marker := node as Node3D
		if marker == null or not is_hidden(marker):
			continue
		hidden.append(marker)
		if near is Vector3:
			var distance: float = marker.global_position.distance_to(near as Vector3)
			if distance <= _drifter_noise_reach and distance < best_distance:
				best = marker
				best_distance = distance
	if near is Vector3:
		return best
	return hidden.pick_random() if not hidden.is_empty() else null


func _all_enemies() -> Array[Enemy]:
	var out: Array[Enemy] = []
	for group: StringName in [Enemy.ENEMY_GROUP, Mimic.DISGUISED_GROUP]:
		for node: Node in get_tree().get_nodes_in_group(group):
			if node is Enemy:
				out.append(node as Enemy)
	return out


func _emit_threat(force: bool) -> void:
	threat = 1.0 if phase == Phase.SURGE else clampf(pressure + heat, 0.0, 1.0)
	if force or absf(threat - _last_emitted) >= _emit_step or (threat != _last_emitted and (threat == 0.0 or threat == 1.0)):
		_last_emitted = threat
		Events.threat_changed.emit(threat)


func _get_player() -> Player:
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group(Player.GROUP) as Player
	return _player


func _load_tuning() -> void:
	_emit_step = _num("threat_emit_step")
	_time_gain = _num("time_threat_per_s")
	_low_health_gain = _num("low_health_threat_per_s")
	_noise_gain = _num("noise_threat_per_m")
	_noise_repeat = _num("noise_repeat_s")
	_damage_gain = _num("damage_threat_per_hp")
	_objective_gain = _num("objective_threat")
	_heat_decay = _num("heat_decay_per_s")
	_surge_threshold = _num("surge_threshold")
	_surge_s = _num("surge_duration_s")
	_quiet_s = _num("quiet_duration_s")
	_relief_pressure_mult = _num("relief_pressure_mult")
	_relief_noise_mult = _num("relief_noise_mult")
	_spawn_min_distance = _num("spawn_min_distance_m")
	_max_alive = Data.integer(DATA_FILE, KEY + "max_alive")
	_group_spread = _num("group_spread_m")
	_drifter_noise_max_threat = _num("drifter_noise_max_threat")
	_drifter_cooldown_s = _num("drifter_noise_cooldown_s")
	_drifter_send_radius = _num("drifter_send_radius_m")
	_drifter_max_alive = Data.integer(DATA_FILE, KEY + "drifter_max_alive")
	_drifter_noise_reach = _num("drifter_spawn_reach_m")
	_stalker_first_s = _num("stalker_first_s")
	_stalker_interval_s = _num("stalker_interval_s")
	_stalker_max_start = Data.integer(DATA_FILE, KEY + "stalker_max_start")
	_stalker_max_step_s = _num("stalker_max_step_s")
	_stalker_max = Data.integer(DATA_FILE, KEY + "stalker_max")
	_swarm_count = Data.integer(DATA_FILE, KEY + "swarm_count")
	_sponge_first_s = Data.num(DATA_FILE, SPONGE_SPAWN_KEY + "first_s")
	_sponge_interval_s = Data.num(DATA_FILE, SPONGE_SPAWN_KEY + "interval_s")
	_sponge_max = Data.integer(DATA_FILE, SPONGE_SPAWN_KEY + "max_alive")
	_swarm_interval = _num("swarm_spawn_interval_s")


func _num(key: String) -> float:
	return Data.num(DATA_FILE, KEY + key)
