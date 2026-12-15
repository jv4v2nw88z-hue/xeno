class_name FloorTest
extends XenoTestScene
## Shared checks for a hand-built floor (FloorLevel), used by test_level_pump_halls_02 and _03.
## A test scene holds the floor (first child that is a FloorLevel), a Player, a camera, a point
## cloud and the debug HUD; the subclass sets the expectations in _init() and finishes the
## objective in _complete_objective().
## Checked: room count, one safe room, independent loops, layer rules, paired sockets; the player
## spawn in the start room; enemy spawns (none in the safe room, some far enough for the
## director); hand-placed Mimics and Listeners (counts, none in the safe room, on the navmesh);
## pickups on markers; navigation spawn -> objective -> exit and to every room; the exit locked
## until the objective is done, then open; the exit zone emitting Events.floor_completed; the
## floor order in data/levels.json.
## Placed enemies are switched off in headless runs, so the checks stay deterministic.

const DATA_FILE: String = "levels"
const ENEMY_DATA_FILE: String = "enemies"
const SOCKET_MATCH_M: float = 0.01
const NAV_SNAP_M: float = 0.6
const WORLD_MASK: int = 1
const RAY_HEIGHT_M: float = 0.9
const TOLERANCE_M: float = 0.05
## PlayerSpawn stands on the landing, clear of the first step.
const SPAWN_AT_FOOT_M: float = 1.5
## The door test ray starts this far inside the exit corridor, in front of the locked exit.
const DOOR_RAY_BACK_M: float = 3.0
const DOOR_SLAB_HALF_M: float = 0.1
## Frames of slack after a timed action (hold, door) should have finished.
const SLACK_FRAMES: int = 10
const SETTLE_FRAMES: int = 4
const PHYSICS_FPS: float = 60.0
const HALF: float = 0.5
## Drifters for a hand playtest (F6 only).
const DRIFTER_SCENE: String = "res://scenes/enemies/drifter.tscn"
const PLAY_DRIFTERS: int = 4

# Expectations, set by the subclass in _init().
var floor_id: String = ""
var start_room: String = ""
var room_range: Vector2i = Vector2i.ZERO
var min_loops: int = 0
var next_floor: String = ""
## enemy_type -> how many the floor places by hand.
var placed_enemies: Dictionary[StringName, int] = {}

var _objectives_heard: PackedStringArray = PackedStringArray()
var _completed_floor: String = ""
var _floor: FloorLevel
var _player: Player


func setup() -> void:
	for child: Node in get_children():
		if child is FloorLevel:
			_floor = child
	_player = $Player
	_player.global_position = _floor.get_spawn("PlayerSpawn")
	if is_headless():
		for enemy: Enemy in _placed():
			enemy.process_mode = Node.PROCESS_MODE_DISABLED
		return
	var spawns: Array[Marker3D] = _floor.get_markers(RoomModule.ENEMY_SPAWN_GROUP)
	for i: int in mini(PLAY_DRIFTERS, spawns.size()):
		var drifter := (load(DRIFTER_SCENE) as PackedScene).instantiate() as Node3D
		add_child(drifter)
		drifter.global_position = spawns[spawns.size() - 1 - i].global_position


func run_checks() -> void:
	await wait_physics_frames(SETTLE_FRAMES)
	Events.objective_completed.connect(func(id: String) -> void: _objectives_heard.append(id))
	Events.floor_completed.connect(func(id: String) -> void: _completed_floor = id)

	var rooms: Array[RoomModule] = _floor.get_rooms()
	check(rooms.size() >= room_range.x and rooms.size() <= room_range.y,
		"%s has %d to %d rooms (%d)" % [floor_id, room_range.x, room_range.y, rooms.size()])
	check(_safe_rooms().size() == 1, "it has one safe room")
	check(LevelRules.unseen_violations(_floor).is_empty() and LevelRules.collider_violations(_floor).is_empty(),
		"black meshes unseen, level colliders on layer 1")
	_check_sockets(rooms)
	_check_spawns(rooms)
	_check_pickups()
	_check_drops()
	await _check_navigation(rooms)
	_check_floor_order()
	await _check_objective_loop()


## Override: finish the floor's objective with the player (checks along the way).
func _complete_objective() -> void:
	await get_tree().physics_frame


## Override: where the player finishes the objective.
func _objective_position() -> Vector3:
	return Vector3.ZERO


func _check_sockets(rooms: Array[RoomModule]) -> void:
	var sockets: Array[Marker3D] = _floor.get_markers(RoomModule.SOCKET_GROUP)
	var loose := PackedStringArray()
	var pairs: int = 0
	for socket: Marker3D in sockets:
		var paired: bool = false
		for other: Marker3D in sockets:
			if other != socket and other.global_position.distance_to(socket.global_position) < SOCKET_MATCH_M \
					and other.global_basis.z.dot(socket.global_basis.z) < 0.0:
				paired = true
		if paired:
			pairs += 1
		else:
			loose.append(str(_floor.get_path_to(socket)))
	check(not sockets.is_empty() and loose.is_empty(),
		"every open door socket meets another room's socket (%d sockets; loose: %s)" % [sockets.size(), ", ".join(loose)])
	# Doorways - rooms + 1: the independent loops of a connected floor (more than one way round).
	var loops: int = floori(pairs * HALF) - rooms.size() + 1
	check(loops >= min_loops, "%s has at least %d loop(s) (%d)" % [floor_id, min_loops, loops])


func _check_spawns(rooms: Array[RoomModule]) -> void:
	var spawn: Vector3 = _floor.get_spawn("PlayerSpawn")
	var start: RoomModule = _floor.get_node(FloorLevel.ROOMS_NODE + "/" + start_room) as RoomModule
	var arrival := _floor.get_stairs_marker(FloorLevel.STAIRS_UP_KIND, FloorLevel.STAIRS_FOOT)
	if arrival == null:
		check(_floor.has_node("Spawns/PlayerSpawn") and _room_contains(start, spawn),
			"Spawns/PlayerSpawn stands in the start room (%s)" % start_room)
	else:
		# docs/contracts.md: a floor with arrival stairs puts PlayerSpawn at their foot (the descent ends there).
		check(_floor.has_node("Spawns/PlayerSpawn") and spawn.distance_to(arrival.global_position) < SPAWN_AT_FOOT_M,
			"Spawns/PlayerSpawn stands at the foot of the arrival stairs")
	var safe: RoomModule = _safe_rooms()[0]
	var markers: Array[Marker3D] = _floor.get_markers(RoomModule.ENEMY_SPAWN_GROUP)
	var in_safe: int = markers.filter(func(m: Marker3D) -> bool: return _room_contains(safe, m.global_position)).size()
	var min_distance: float = Data.num(ENEMY_DATA_FILE, "director.spawn_min_distance_m")
	var far: int = markers.filter(func(m: Marker3D) -> bool: return m.global_position.distance_to(spawn) >= min_distance).size()
	check(markers.size() >= rooms.size() - 1 and in_safe == 0,
		"enemy spawns in every room but the safe room (%d markers, %d in the safe room)" % [markers.size(), in_safe])
	check(far * 2 > markers.size(), "most enemy spawns are at least %.0f m from the player spawn (%d)" % [min_distance, far])

	var counts: Dictionary[StringName, int] = {}
	var misplaced := PackedStringArray()
	for enemy: Enemy in _placed():
		counts[enemy.enemy_type] = counts.get(enemy.enemy_type, 0) + 1
		if _room_contains(safe, enemy.global_position) or not rooms.any(func(r: RoomModule) -> bool: return _room_contains(r, enemy.global_position)):
			misplaced.append(enemy.name)
	check(counts == placed_enemies, "placed by hand: %s (expected %s)" % [counts, placed_enemies])
	check(misplaced.is_empty(), "placed enemies stand in rooms, none in the safe room (not: %s)" % ", ".join(misplaced))


func _check_pickups() -> void:
	var count: int = 0
	var off_marker := PackedStringArray()
	for node: Node in _floor.find_children("*", "StaticBody3D", true, false):
		if node is Pickup:
			count += 1
			if not node.get_parent().is_in_group(RoomModule.PICKUP_SPAWN_GROUP):
				off_marker.append(node.name)
	check(count > 0 and off_marker.is_empty(), "%d pickups, each on a pickup spawn marker (not: %s)" % [count, ", ".join(off_marker)])


## Pickup drops (data/drops.json): asleep until the run enters the floor, then some empty pickup
## spawns get a pickup and the hand-placed ones stay.
func _check_drops() -> void:
	var drops: PickupDrops = _floor.drops
	check(drops != null and drops.floor_id == _floor.floor_id and not drops.live and drops.spawns_filled == 0,
		"the floor's PickupDrops waits for the run to enter the floor")
	if drops == null:
		return
	var empty: int = 0
	var full: int = 0
	for marker: Marker3D in _floor.get_markers(RoomModule.PICKUP_SPAWN_GROUP):
		if PickupDrops._holds_pickup(marker):
			full += 1
		else:
			empty += 1
	Events.floor_entered.emit(_floor.floor_id)
	var full_after: int = 0
	for marker: Marker3D in _floor.get_markers(RoomModule.PICKUP_SPAWN_GROUP):
		if PickupDrops._holds_pickup(marker):
			full_after += 1
	check(drops.live and full_after == full + drops.spawns_filled and drops.spawns_filled <= empty,
		"entering the floor fills %d of %d empty pickup spawns; the %d placed pickups stay" % [drops.spawns_filled, empty, full])


func _check_navigation(rooms: Array[RoomModule]) -> void:
	var start: Vector3 = _floor.get_spawn("PlayerSpawn")
	check(await LevelRules.wait_for_navigation(_floor, start, NAV_SNAP_M), "the floor's navigation mesh is ready")
	var unreachable := PackedStringArray()
	for room: RoomModule in rooms:
		if not _reaches(start, room.get_pickup_spawns()[0].global_position):
			unreachable.append(room.name)
	check(unreachable.is_empty(), "navigation reaches every room from the start (not: %s)" % ", ".join(unreachable))
	var goal: Vector3 = _objective_position()
	var exit_zone: ExitZone = _exit_zone()
	check(_reaches(start, goal), "navigation: player spawn -> objective")
	check(_reaches(goal, exit_zone.global_position), "navigation: objective -> exit (through the locked door's doorway)")
	var stranded := PackedStringArray()
	var map: RID = _floor.get_world_3d().navigation_map
	for enemy: Enemy in _placed():
		if NavigationServer3D.map_get_closest_point(map, enemy.global_position).distance_to(enemy.global_position) > NAV_SNAP_M:
			stranded.append(enemy.name)
	check(stranded.is_empty(), "placed enemies stand on the navigation mesh (not: %s)" % ", ".join(stranded))


func _check_floor_order() -> void:
	check(FloorLevel.next_floor_id(floor_id) == next_floor,
		"data/levels.json: the floor after %s is '%s'" % [floor_id, next_floor])
	check(FloorLevel.scene_path(floor_id) == _floor.scene_file_path, "data/levels.json names this floor's scene")
	check(_floor.objective_id == Data.text(DATA_FILE, "floors.%s.objective" % floor_id), "the floor reads its objective")


func _check_objective_loop() -> void:
	var door: LockedExit = _first(func(n: Node) -> bool: return n is LockedExit) as LockedExit
	var exit_zone: ExitZone = _exit_zone()
	check(door.required_objective == _floor.objective_id, "the locked exit waits for '%s'" % _floor.objective_id)
	# The socket's +Z is the exit corridor side; the safe room is behind the door's -Z.
	var from: Vector3 = door.global_position + door.global_basis.z * DOOR_RAY_BACK_M + Vector3.UP * RAY_HEIGHT_M
	var forward: Vector3 = -door.global_basis.z
	var hit: Dictionary = _ray(from, forward)
	check(not hit.is_empty() and absf(from.distance_to(hit.position) - (DOOR_RAY_BACK_M - DOOR_SLAB_HALF_M)) < TOLERANCE_M,
		"the locked exit blocks the doorway to the safe room")

	_player.global_position = exit_zone.global_position
	await wait_physics_frames(SETTLE_FRAMES)
	check(_completed_floor.is_empty(), "reaching the safe room before the objective does not finish the floor")
	_player.global_position = from - Vector3.UP * RAY_HEIGHT_M
	await wait_physics_frames(SETTLE_FRAMES)
	check(not door.is_open, "the exit stays shut without the objective")

	await _complete_objective()
	check(_objectives_heard == PackedStringArray([_floor.objective_id]) and _floor.objective_done,
		"the objective emits Events.objective_completed(\"%s\") once" % _floor.objective_id)
	check(door.is_open, "the objective opens the locked exit")

	var open_frames: int = ceili(Data.num(DATA_FILE, "locked_exit.open_s") * PHYSICS_FPS)
	await wait_physics_frames(open_frames + SLACK_FRAMES)
	hit = _ray(from, forward)
	check(door.is_clear and (hit.is_empty() or from.distance_to(hit.position) > DOOR_RAY_BACK_M + TOLERANCE_M),
		"once sunk, the door lets rays through into the safe room")

	_player.global_position = exit_zone.global_position
	await wait_physics_frames(SETTLE_FRAMES)
	check(_completed_floor == floor_id, "reaching the safe room after the objective emits Events.floor_completed(\"%s\")" % floor_id)


func _placed() -> Array[Enemy]:
	var out: Array[Enemy] = []
	for node: Node in _floor.find_children("*", "CharacterBody3D", true, false):
		if node is Enemy:
			out.append(node as Enemy)
	return out


func _safe_rooms() -> Array[RoomModule]:
	var out: Array[RoomModule] = []
	for room: RoomModule in _floor.get_rooms():
		if room.is_safe_room:
			out.append(room)
	return out


func _exit_zone() -> ExitZone:
	return _first(func(n: Node) -> bool: return n is ExitZone) as ExitZone


func _room_contains(room: RoomModule, point: Vector3) -> bool:
	var local: Vector3 = room.to_local(point)
	var size: Vector2 = room.size_m()
	return absf(local.x) <= size.x * HALF and absf(local.z) <= size.y * HALF


func _reaches(from: Vector3, to: Vector3) -> bool:
	var path: PackedVector3Array = NavigationServer3D.map_get_path(_floor.get_world_3d().navigation_map, from, to, true)
	return not path.is_empty() and path[path.size() - 1].distance_to(to) < NAV_SNAP_M


## The first node in the floor that `matches` (find_children can't match script classes by name).
func _first(matches: Callable) -> Node:
	for node: Node in _floor.find_children("*", "", true, false):
		if matches.call(node):
			return node
	return null


func _ray(from: Vector3, direction: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, from + direction * (DOOR_RAY_BACK_M * 2.0), WORLD_MASK)
	return _floor.get_world_3d().direct_space_state.intersect_ray(query)
