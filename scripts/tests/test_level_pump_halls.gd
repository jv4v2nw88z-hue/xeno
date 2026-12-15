extends XenoTestScene
## Test: Pump halls floor 1 (scenes/levels/pump_halls_01.tscn, made by tools/gen_pump_halls_01.py).
## 8 to 12 rooms, one safe room, every doorway joins two rooms, pickups (ammo, medkits, one battery,
## one power-up) on pickup spawns, navigation from the start to every room, and the objective loop:
## the exit is locked, holding E at the generator restores power, the door sinks, and reaching
## the safe room behind it completes the floor.
## Play (F6): a full floor with a few Drifters. WASD, Space pulses, hold E at the generator
## (Generator hall, north), F1 shows the meshes.

const FLOOR_ID: String = "pump_halls_01"
const DATA_FILE: String = "levels"
const ROOM_RANGE: Vector2i = Vector2i(8, 12)
const POWER_UPS: PackedStringArray = ["overcharge", "floodlight", "decoy", "emp"]
const MIN_AMMO: int = 2
const MIN_MEDKITS: int = 1
const SOCKET_MATCH_M: float = 0.01
const NAV_SNAP_M: float = 0.6
const WORLD_MASK: int = 1
const RAY_HEIGHT_M: float = 0.9
const TOLERANCE_M: float = 0.05
## Where the door test ray starts: north of the locked exit, in the safe room (the exit corridor runs
## north from the Valve room since the stairs down went in north of the safe room).
const DOOR_RAY_BACK_M: float = 3.0
const DOOR_SLAB_HALF_M: float = 0.1
## Frames of slack after a timed action (hold, door) should have finished.
const SLACK_FRAMES: int = 10
const SETTLE_FRAMES: int = 4
const PHYSICS_FPS: float = 60.0
const HALF: float = 0.5
## Drifters for a hand playtest (F6 only; the headless checks run without enemies).
const DRIFTER_SCENE: String = "res://scenes/enemies/drifter.tscn"
const PLAY_DRIFTERS: int = 4

var _objectives_heard: PackedStringArray = PackedStringArray()
var _noise_radius: float = 0.0
var _completed_floor: String = ""

@onready var _floor: FloorLevel = $PumpHalls01
@onready var _player: Player = $Player


func setup() -> void:
	_player.global_position = _floor.get_spawn("PlayerSpawn")
	if not is_headless():
		var spawns: Array[Marker3D] = _floor.get_markers(RoomModule.ENEMY_SPAWN_GROUP)
		for i: int in mini(PLAY_DRIFTERS, spawns.size()):
			var drifter := (load(DRIFTER_SCENE) as PackedScene).instantiate() as Node3D
			add_child(drifter)
			drifter.global_position = spawns[spawns.size() - 1 - i].global_position


func run_checks() -> void:
	await wait_physics_frames(SETTLE_FRAMES)
	Events.objective_completed.connect(func(id: String) -> void: _objectives_heard.append(id))
	Events.noise_made.connect(_on_noise)
	Events.floor_completed.connect(func(id: String) -> void: _completed_floor = id)

	var rooms: Array[RoomModule] = _floor.get_rooms()
	var safe: Array = rooms.filter(func(r: RoomModule) -> bool: return r.is_safe_room)
	check(rooms.size() >= ROOM_RANGE.x and rooms.size() <= ROOM_RANGE.y, "floor 1 has 8 to 12 rooms (%d)" % rooms.size())
	check(safe.size() == 1, "it has one safe room")
	check(LevelRules.unseen_violations(_floor).is_empty() and LevelRules.collider_violations(_floor).is_empty(),
		"black meshes unseen, level colliders on layer 1")
	_check_sockets()
	_check_pickups()
	await _check_navigation(rooms)
	await _check_objective_loop()


func _check_sockets() -> void:
	var sockets: Array[Marker3D] = _floor.get_markers(RoomModule.SOCKET_GROUP)
	var loose := PackedStringArray()
	for socket: Marker3D in sockets:
		var paired: bool = false
		for other: Marker3D in sockets:
			if other != socket and other.global_position.distance_to(socket.global_position) < SOCKET_MATCH_M \
					and other.global_basis.z.dot(socket.global_basis.z) < 0.0:
				paired = true
		if not paired:
			loose.append(str(_floor.get_path_to(socket)))
	check(not sockets.is_empty() and loose.is_empty(),
		"every open door socket meets another room's socket (%d sockets; loose: %s)" % [sockets.size(), ", ".join(loose)])


func _check_pickups() -> void:
	var counts: Dictionary[String, int] = {}
	var off_marker := PackedStringArray()
	for node: Node in _floor.find_children("*", "StaticBody3D", true, false):
		if node is Pickup:
			var pickup := node as Pickup
			counts[pickup.pickup_id] = counts.get(pickup.pickup_id, 0) + 1
			if not pickup.get_parent().is_in_group(RoomModule.PICKUP_SPAWN_GROUP):
				off_marker.append(pickup.name)
	var power_ups: int = 0
	for id: String in POWER_UPS:
		power_ups += counts.get(id, 0)
	check(counts.get("ammo", 0) >= MIN_AMMO and counts.get("medkit", 0) >= MIN_MEDKITS,
		"ammo (%d) and medkits (%d) lie on the floor" % [counts.get("ammo", 0), counts.get("medkit", 0)])
	check(counts.get("battery", 0) == 1 and power_ups == 1,
		"one battery (%d) and one power-up (%d)" % [counts.get("battery", 0), power_ups])
	check(off_marker.is_empty(), "every pickup sits on a pickup spawn marker (not: %s)" % ", ".join(off_marker))


func _check_navigation(rooms: Array[RoomModule]) -> void:
	var start: Vector3 = _floor.get_spawn("PlayerSpawn")
	check(await LevelRules.wait_for_navigation(_floor, start, NAV_SNAP_M), "the floor's navigation mesh is ready")
	var map: RID = _floor.get_world_3d().navigation_map
	var unreachable := PackedStringArray()
	for room: RoomModule in rooms:
		var goal: Vector3 = room.get_pickup_spawns()[0].global_position
		var path: PackedVector3Array = NavigationServer3D.map_get_path(map, start, goal, true)
		if path.is_empty() or path[path.size() - 1].distance_to(goal) > NAV_SNAP_M:
			unreachable.append(room.name)
	check(unreachable.is_empty(), "navigation reaches every room from the start (not: %s)" % ", ".join(unreachable))
	var interact: InteractPoint = _interact()
	var path_to_goal: PackedVector3Array = NavigationServer3D.map_get_path(map, start, interact.global_position, true)
	check(not path_to_goal.is_empty() and path_to_goal[path_to_goal.size() - 1].distance_to(interact.global_position) < NAV_SNAP_M,
		"navigation reaches the generator's interact point")


func _check_objective_loop() -> void:
	var door: LockedExit = _door()
	var interact: InteractPoint = _interact()
	var exit_zone := _first(func(n: Node) -> bool: return n is ExitZone) as ExitZone
	var door_face_z: float = door.global_position.z - DOOR_SLAB_HALF_M
	var from := Vector3(door.global_position.x, RAY_HEIGHT_M, door.global_position.z - DOOR_RAY_BACK_M)
	var hit: Dictionary = _ray(from, Vector3.BACK)
	check(not hit.is_empty() and absf((hit.position as Vector3).z - door_face_z) < TOLERANCE_M,
		"the locked exit blocks the doorway to the safe room")

	_player.global_position = exit_zone.global_position
	await wait_physics_frames(SETTLE_FRAMES)
	check(_completed_floor.is_empty(), "reaching the safe room before the objective does not finish the floor")
	_player.global_position = from

	await wait_physics_frames(SETTLE_FRAMES)
	check(not interact.is_player_inside() and not interact.get_node("Prompt").visible, "the prompt is hidden away from the generator")
	_player.global_position = interact.global_position
	await wait_physics_frames(SETTLE_FRAMES)
	check(interact.is_player_inside() and interact.get_node("Prompt").visible, "standing at the generator shows the prompt")

	var hold_frames: int = ceili(Data.num(DATA_FILE, "interact.hold_s") * PHYSICS_FPS)
	Input.action_press(&"interact")
	await wait_physics_frames(floori(hold_frames * HALF))
	Input.action_release(&"interact")
	await wait_physics_frames(1)
	check(not interact.done and is_zero_approx(interact.progress), "letting go halfway starts the hold over")

	Input.action_press(&"interact")
	await wait_physics_frames(hold_frames + SLACK_FRAMES)
	Input.action_release(&"interact")
	check(interact.done and _objectives_heard == PackedStringArray([interact.objective_id]),
		"holding E restores power: Events.objective_completed(\"%s\")" % interact.objective_id)
	check(is_equal_approx(_noise_radius, Data.num(DATA_FILE, "objectives.restore_power.noise_radius_m")),
		"the generator starting up is a %.0f m noise" % _noise_radius)
	check(door.is_open, "the locked exit starts to open")

	var open_frames: int = ceili(Data.num(DATA_FILE, "locked_exit.open_s") * PHYSICS_FPS)
	await wait_physics_frames(open_frames + SLACK_FRAMES)
	hit = _ray(from, Vector3.BACK)
	check(door.is_clear and (hit.is_empty() or (hit.position as Vector3).z > door.global_position.z + TOLERANCE_M),
		"once sunk, the door lets rays through into the safe room")

	_player.global_position = exit_zone.global_position
	await wait_physics_frames(SETTLE_FRAMES)
	check(_completed_floor == FLOOR_ID, "reaching the safe room after the objective emits Events.floor_completed")


func _interact() -> InteractPoint:
	return _first(func(n: Node) -> bool: return n is InteractPoint) as InteractPoint


func _door() -> LockedExit:
	return _first(func(n: Node) -> bool: return n is LockedExit) as LockedExit


## The first node in the floor that `matches` (find_children can't match script classes by name).
func _first(matches: Callable) -> Node:
	for node: Node in _floor.find_children("*", "", true, false):
		if matches.call(node):
			return node
	return null


func _ray(from: Vector3, direction: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, from + direction * (DOOR_RAY_BACK_M * 2.0), WORLD_MASK)
	return _floor.get_world_3d().direct_space_state.intersect_ray(query)


func _on_noise(_origin: Vector3, radius: float, source: Node) -> void:
	if source is InteractPoint:
		_noise_radius = radius
