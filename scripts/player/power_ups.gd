class_name PowerUps
extends Node3D
## The player's arcade power-ups (docs/06-progression.md), started by pickups (Pickup.try_collect).
##   Overcharge (timed): pulses cost no battery and recharge fast (PulseEmitter.set_overcharge).
##     They are still loud, so it trades stealth for sight.
##   Floodlight (timed): a silent, short-range scan repeats around the player every interval_s, so
##     the room stays lit as you move. Nothing hears it. Dots fade fast once it ends.
##   Decoy (carried): throw_decoy() (the "decoy" action, G / Y) throws one along your aim; it pings
##     like a pulse, drawing enemies that hear it (Decoy).
##   EMP (instant): fire_emp() kills every enemy within radius_m; loud.
## Taking a timed power-up while it runs refreshes it to its full duration.
## Tuning: data/pickups.json (overcharge, floodlight, decoy, emp).

const DATA_FILE: String = "pickups"
const KIND_OVERCHARGE: String = "overcharge"
const KIND_FLOODLIGHT: String = "floodlight"
const ENEMY_GROUP: StringName = &"enemy"
const EMP_METHOD: StringName = &"on_emp"
const DECOY_SCRIPT: Script = preload("res://scripts/pickups/decoy.gd")
## Decoys fly at this height and stop this far short of a wall.
const THROW_HEIGHT_M: float = 0.5
const WALL_MARGIN_M: float = 0.4
## Physics layer 1 (world): what a thrown decoy bounces off.
const WORLD_MASK: int = 1 << 0

## Seconds left on each timed power-up that is running, by kind.
var timers: Dictionary[String, float] = {}
var decoys: int = 0
var decoys_thrown: int = 0
var emps_fired: int = 0
## The silent scanner behind the Floodlight.
var floodlight: PulseEmitter

var _player: Player
var _flood_interval: float
var _flood_next: float = 0.0


func _ready() -> void:
	_player = get_parent() as Player
	floodlight = PulseEmitter.new()
	floodlight.name = "Floodlight"
	floodlight.silent = true
	floodlight.uses_battery = false
	floodlight.ignore_cooldown = true
	add_child(floodlight)
	floodlight.range_m = Data.num(DATA_FILE, "floodlight.range_m")
	floodlight.wave_speed = Data.num(DATA_FILE, "floodlight.wave_speed_mps")
	floodlight.dot_lifetime = Data.num(DATA_FILE, "floodlight.dot_lifetime_s")
	_flood_interval = Data.num(DATA_FILE, "floodlight.interval_s")


func is_active(kind: String) -> bool:
	return timers.has(kind)


func time_left(kind: String) -> float:
	return timers.get(kind, 0.0)


## Starts (or refreshes) a timed power-up. Returns its duration (> 0 means the pickup was used).
func start_timed(kind: String) -> float:
	var seconds: float = Data.num(DATA_FILE, kind + ".duration_s")
	var fresh: bool = not timers.has(kind)
	timers[kind] = seconds
	if fresh:
		match kind:
			KIND_OVERCHARGE:
				_player.emitter.set_overcharge(true, Data.num(DATA_FILE, "overcharge.cooldown_s"))
			KIND_FLOODLIGHT:
				_flood_next = 0.0
	Events.power_up_started.emit(kind, seconds)
	return seconds


## Adds decoys to carry, up to decoy.max_carried. Returns how many were taken (0 if full).
func add_decoys(count: int) -> int:
	var taken: int = clampi(Data.integer(DATA_FILE, "decoy.max_carried") - decoys, 0, maxi(count, 0))
	decoys += taken
	return taken


## Throws a carried decoy along `direction` (default: where the player aims). It lands throw_m away,
## or just short of the first wall. Returns the decoy, or null if none is carried.
func throw_decoy(direction: Vector3 = Vector3.ZERO) -> Decoy:
	if decoys <= 0 or _player.dead:
		return null
	if direction == Vector3.ZERO:
		direction = -_player.gun.global_basis.z
	direction.y = 0.0
	if direction.length_squared() < 0.0001:
		return null
	direction = direction.normalized()
	var from: Vector3 = _player.global_position + Vector3(0.0, THROW_HEIGHT_M, 0.0)
	var reach: float = Data.num(DATA_FILE, "decoy.throw_m")
	var query := PhysicsRayQueryParameters3D.create(from, from + direction * reach, WORLD_MASK)
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		reach = maxf(from.distance_to(hit["position"]) - WALL_MARGIN_M, 0.0)
	var landing: Vector3 = _player.global_position + direction * reach
	decoys -= 1
	decoys_thrown += 1
	var decoy := DECOY_SCRIPT.new() as Decoy
	decoy.name = "Decoy%d" % decoys_thrown
	get_tree().current_scene.add_child(decoy)
	decoy.global_position = landing
	Events.decoy_landed.emit(landing)
	return decoy


## The EMP: every enemy within emp.radius_m dies. Loud. Returns how many it killed.
func fire_emp() -> int:
	var origin: Vector3 = _player.global_position
	var radius: float = Data.num(DATA_FILE, "emp.radius_m")
	var killed: int = 0
	for node: Node in get_tree().get_nodes_in_group(ENEMY_GROUP):
		var enemy := node as Node3D
		if enemy == null or not enemy.has_method(EMP_METHOD):
			continue
		if enemy.global_position.distance_to(origin) > radius:
			continue
		if "dead" in enemy and enemy.get("dead"):
			continue
		enemy.call(EMP_METHOD, origin)
		killed += 1
	emps_fired += 1
	# The blast lights the room for a moment.
	floodlight.try_pulse()
	Events.emp_fired.emit(origin, radius, killed)
	Events.noise_made.emit(origin, Data.num(DATA_FILE, "emp.noise_radius_m"), self)
	return killed


func _physics_process(delta: float) -> void:
	for kind: String in timers.keys():
		var left: float = timers[kind] - delta
		if left <= 0.0:
			_end(kind)
		else:
			timers[kind] = left
	if timers.has(KIND_FLOODLIGHT):
		_flood_next -= delta
		if _flood_next <= 0.0 and not floodlight.active:
			floodlight.try_pulse()
			_flood_next = _flood_interval


func _end(kind: String) -> void:
	timers.erase(kind)
	if kind == KIND_OVERCHARGE:
		_player.emitter.set_overcharge(false)
	Events.power_up_ended.emit(kind)
