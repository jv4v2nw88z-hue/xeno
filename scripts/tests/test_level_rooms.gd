extends XenoTestScene
## Test: the room scenes (scenes/levels/rooms/, made by tools/gen_rooms.py). Each room keeps the
## layer rules, has door sockets on its edge at grid vertices facing out, enemy and pickup spawns
## standing clear of every collider, a clear square inside each doorway, and a NavigationRegion3D
## that bakes on its own and reaches every spawn and socket. Sealing a socket closes it with wall.
## Stairwells (stairs_down, stairs_up) have no enemy spawns, a kit_stairs flight and StairsHead /
## StairsFoot markers one flight (half of data/run.json floor_height_m) apart, both descending
## towards the room's -Z. The cavern rooms (cave_*) share their station twin's size, sockets and
## spawns, are lined with rock (wall rocks, corner rocks), seal with the rock wall piece, and
## cave_large has a ledge that navigation reaches up the kit ramp.
## Play (F6): the rooms stand in a row; walk with WASD, Space pulses, F1 shows the meshes.

const ROOMS_DIR: String = "res://scenes/levels/rooms/"
const SCENE_EXT: String = ".tscn"
const KINDS: PackedStringArray = ["small", "medium", "large", "corridor", "junction", "safe", "stairs_down", "stairs_up",
	"cave_small", "cave_medium", "cave_large", "cave_corridor", "cave_junction"]
const STAIR_KINDS: PackedStringArray = ["stairs_down", "stairs_up"]
const STAIRS_HEAD: String = "StairsHead"
const STAIRS_FOOT: String = "StairsFoot"
const RUN_FILE: String = "run"
const ROOM_SPACING_M: float = 40.0
const SETTLE_FRAMES: int = 2
const CELL_M: float = 2.0
const TOLERANCE_M: float = 0.01
const WORLD_MASK: int = 1
## Every spawn keeps this clear of colliders: the 0.5 m navigation agent radius and a margin.
const SPAWN_CLEARANCE_M: float = 0.6
const PROBE_HEIGHT_M: float = 1.0
## The 2 x 2 m square inside a doorway (in from the jambs) must stay empty.
const DOOR_CLEAR_HALF_WIDTH_M: float = 1.0
const DOOR_CLEAR_FROM_M: float = 0.35
const DOOR_CLEAR_TO_M: float = 2.0
const DOOR_CLEAR_HEIGHT_M: float = 1.8
## A socket's inside point, for navigation checks.
const SOCKET_INSIDE_M: float = 1.5
const NAV_SNAP_M: float = 0.6
const RAY_HEIGHT_M: float = 0.9
const RAY_LENGTH_M: float = 30.0
const SEALED_KIND: String = "medium"
const SEALED_SOCKET: String = "SocketN"
## Half the kit's wall thickness (tools/gen_kit.py WALL_T).
const WALL_HALF_M: float = 0.2
const CAVE_SEALED_KIND: String = "cave_medium"
const CAVE_PREFIX: String = "cave_"
const ROCK_WALL_PIECE: String = "rock_wall"
## Cave rooms open their sockets with the rock doorway, not the station one.
const ROCK_DOORWAY_PIECE: String = "rock_doorway"
## The ledge top's own floor grid (the floor's grid stays at y 0).
const LEDGE_GRID_NODE: NodePath = ^"NavigationRegion3D/LedgeGrid"
## How far a cave wall's rocks may stand proud of the wall face (tools/gen_kit.py, with a margin).
const ROCK_PROUD_MAX_M: float = 0.45
const LEDGE_KIND: String = "cave_large"
const LEDGE_NODE: String = "NavigationRegion3D/Ledge"
## Height of cave_large's ledge (tools/gen_rooms.py CAVE_LEDGE, the kit ramp's rise).
const LEDGE_HEIGHT_M: float = 0.5

var _rooms: Array[RoomModule] = []
var _sealed: RoomModule
var _cave_sealed: RoomModule

@onready var _player: Player = $Player


func setup() -> void:
	for i: int in KINDS.size():
		var room := (load(ROOMS_DIR + "room_" + KINDS[i] + SCENE_EXT) as PackedScene).instantiate() as RoomModule
		room.position = Vector3(i * ROOM_SPACING_M, 0.0, 0.0)
		add_child(room)
		room.bake_navigation()
		_rooms.append(room)
	_sealed = (load(ROOMS_DIR + "room_" + SEALED_KIND + SCENE_EXT) as PackedScene).instantiate() as RoomModule
	_sealed.sealed_sockets = PackedStringArray([SEALED_SOCKET])
	_sealed.position = Vector3(0.0, 0.0, ROOM_SPACING_M)
	add_child(_sealed)
	_cave_sealed = (load(ROOMS_DIR + "room_" + CAVE_SEALED_KIND + SCENE_EXT) as PackedScene).instantiate() as RoomModule
	_cave_sealed.sealed_sockets = PackedStringArray([SEALED_SOCKET])
	_cave_sealed.position = Vector3(ROOM_SPACING_M, 0.0, ROOM_SPACING_M)
	add_child(_cave_sealed)
	_player.global_position = _rooms[0].global_position


func run_checks() -> void:
	await wait_physics_frames(SETTLE_FRAMES)
	var probe: Vector3 = _rooms[0].get_enemy_spawns()[0].global_position
	check(await LevelRules.wait_for_navigation(self, probe, NAV_SNAP_M), "the navigation map picks up the baked rooms")
	var kinds := PackedStringArray()
	for room: RoomModule in _rooms:
		kinds.append(room.room_kind)
	check(kinds == KINDS, "all %d room kinds load (%s)" % [KINDS.size(), ", ".join(kinds)])

	for room: RoomModule in _rooms:
		await _check_room(room)

	check(_sealed.get_open_sockets().size() == 3 and _sealed.find_child(SEALED_SOCKET, true, false).get_meta(&"sealed", false),
		"sealing SocketN leaves 3 open sockets on the medium room")
	var half_z: float = _sealed.size_m().y / 2.0
	var wall_face_z: float = _sealed.global_position.z - half_z + WALL_HALF_M
	var hit: Dictionary = _ray(_sealed.global_position, Vector3.FORWARD)
	check(not hit.is_empty() and absf((hit.position as Vector3).z - wall_face_z) < TOLERANCE_M,
		"a ray north from the sealed room's centre stops at the new wall")
	var open_room: RoomModule = _rooms[KINDS.find(SEALED_KIND)]
	hit = _ray(open_room.global_position, Vector3.FORWARD)
	check(hit.is_empty() or (hit.position as Vector3).z < open_room.global_position.z - half_z - TOLERANCE_M,
		"the same ray in the open medium room goes out through the doorway")

	await _check_caves()


func _check_caves() -> void:
	var socket: Node = _cave_sealed.find_child(SEALED_SOCKET, true, false)
	var plugs: Array[Node] = socket.get_children().filter(
		func(n: Node) -> bool: return n.get_meta(&"kit_piece", "") == ROCK_WALL_PIECE)
	check(_cave_sealed.get_open_sockets().size() == 3 and plugs.size() == 2,
		"sealing a cave room's socket closes it with two rock walls")
	var face_z: float = _cave_sealed.global_position.z - _cave_sealed.size_m().y / 2.0 + WALL_HALF_M
	var hit: Dictionary = _ray(_cave_sealed.global_position, Vector3.FORWARD)
	var stop: float = (hit.position as Vector3).z if not hit.is_empty() else -INF
	check(not hit.is_empty() and stop >= face_z - TOLERANCE_M and stop <= face_z + ROCK_PROUD_MAX_M,
		"a ray north from the sealed cave room's centre stops at the rock wall (%.2f m from the wall face)" % (stop - face_z))
	for room: RoomModule in _rooms:
		if not room.room_kind.begins_with(CAVE_PREFIX):
			continue
		var twin: RoomModule = _rooms[KINDS.find(room.room_kind.trim_prefix(CAVE_PREFIX))]
		var same: bool = room.size_cells == twin.size_cells and room.get_open_sockets().size() == twin.get_open_sockets().size() \
			and room.get_enemy_spawns().size() == twin.get_enemy_spawns().size() \
			and room.get_pickup_spawns().size() == twin.get_pickup_spawns().size() \
			and room.get_objective_spots().size() == twin.get_objective_spots().size()
		var rocks: int = room.find_children("Shape*", "CollisionShape3D", true, false).filter(
			func(n: Node) -> bool: return (n as CollisionShape3D).shape is ConvexPolygonShape3D).size()
		check(same and rocks > 0 and room.seal_wall_scene != null,
			"%s: same size, sockets and spawns as %s, %d rocks, seals with rock" % [room.room_kind, twin.room_kind, rocks])
		var station_doors: int = 0
		for door: Marker3D in room.get_open_sockets():
			var doorway: Node = door.get_node_or_null(^"Doorway")
			if doorway == null or doorway.get_meta(&"kit_piece", "") != ROCK_DOORWAY_PIECE:
				station_doors += 1
		check(station_doors == 0, "%s: every open socket has a rock doorway" % room.room_kind)
	var large: RoomModule = _rooms[KINDS.find(LEDGE_KIND)]
	var ledge := large.get_node_or_null(LEDGE_NODE) as StaticBody3D
	check(ledge != null, "%s has a raised ledge" % LEDGE_KIND)
	if ledge == null:
		return
	var shape := ledge.get_child(0) as CollisionShape3D
	var top: Vector3 = shape.global_position + Vector3.UP * LEDGE_HEIGHT_M * 0.5
	var grid := large.get_node_or_null(LEDGE_GRID_NODE) as MeshInstance3D
	check(ledge.is_in_group(GroundRay.RAISED_GROUP) and grid != null and grid.layers == 1
		and absf(grid.global_position.y - top.y) < TOLERANCE_M,
		"%s: the ledge is raised ground and its top has a floor grid" % LEDGE_KIND)
	var map: RID = get_world_3d().navigation_map
	var path: PackedVector3Array = NavigationServer3D.map_get_path(map, large.global_position, top, true)
	check(not path.is_empty() and path[path.size() - 1].distance_to(top) < NAV_SNAP_M,
		"%s: navigation reaches the ledge top (%.2f m up) by the ramp" % [LEDGE_KIND, top.y - large.global_position.y])


func _check_room(room: RoomModule) -> void:
	var kind: String = room.room_kind
	check(LevelRules.unseen_violations(room).is_empty() and LevelRules.collider_violations(room).is_empty()
		and not LevelRules.black_meshes(room).is_empty(), "%s: black meshes unseen, colliders on layer 1" % kind)

	var sockets: Array[Marker3D] = room.get_open_sockets()
	var bad_sockets := PackedStringArray()
	for socket: Marker3D in sockets:
		if not _socket_ok(room, socket):
			bad_sockets.append(socket.name)
	check(not sockets.is_empty() and bad_sockets.is_empty(),
		"%s: %d door sockets on the edge, on grid vertices, facing out (not: %s)" % [kind, sockets.size(), ", ".join(bad_sockets)])

	var enemies: Array[Marker3D] = room.get_enemy_spawns()
	if room.is_safe_room:
		var zones: Array[Node] = room.find_children("*", "Area3D", false, false).filter(
			func(n: Node) -> bool: return n.is_in_group(RoomModule.SAFE_ROOM_GROUP))
		check(enemies.is_empty() and zones.size() == 1,
			"%s: a safe room has no enemy spawns and a safe zone" % kind)
	elif STAIR_KINDS.has(kind):
		_check_stairs(room)
	else:
		check(not enemies.is_empty(), "%s: has enemy spawns (%d)" % [kind, enemies.size()])
	var pickups: Array[Marker3D] = room.get_pickup_spawns()
	check(not pickups.is_empty(), "%s: has pickup spawns (%d)" % [kind, pickups.size()])

	var spawns: Array[Marker3D] = enemies + pickups + room.get_objective_spots()
	var blocked := PackedStringArray()
	for marker: Marker3D in spawns:
		if not _is_clear(marker.global_position + Vector3.UP * PROBE_HEIGHT_M, SPAWN_CLEARANCE_M) \
				or not _inside(room, marker.global_position):
			blocked.append(marker.name)
	check(blocked.is_empty(), "%s: every spawn is inside and %.1f m clear of colliders (not: %s)" % [kind, SPAWN_CLEARANCE_M, ", ".join(blocked)])

	var cluttered := PackedStringArray()
	for socket: Marker3D in sockets:
		if not _doorway_clear(socket):
			cluttered.append(socket.name)
	check(cluttered.is_empty(), "%s: the square inside every doorway is clear (not: %s)" % [kind, ", ".join(cluttered)])

	var region: NavigationRegion3D = room.get_nav_region()
	check(region.navigation_mesh.get_polygon_count() > 0, "%s: its navigation mesh bakes (%d polygons)" % [kind, region.navigation_mesh.get_polygon_count()])
	var map: RID = get_world_3d().navigation_map
	var start: Vector3 = _inside_point(sockets[0]) if not sockets.is_empty() else room.global_position
	var targets: Array[Marker3D] = spawns.duplicate()
	targets.append_array(sockets)
	# The navigation map updates on a worker thread, so under load a room baked in setup can join
	# it some frames after the first room did: give it up to LevelRules.NAV_WAIT_MAX_FRAMES.
	var unreachable: PackedStringArray = _unreachable(map, start, targets, sockets)
	var waited: int = 0
	while not unreachable.is_empty() and waited < LevelRules.NAV_WAIT_MAX_FRAMES:
		await get_tree().physics_frame
		waited += 1
		unreachable = _unreachable(map, start, targets, sockets)
	check(unreachable.is_empty(), "%s: navigation reaches every spawn and doorway (not: %s)" % [kind, ", ".join(unreachable)])


## Names of the targets (spawns, and doorways by their inside point) no path from `start` reaches.
func _unreachable(map: RID, start: Vector3, targets: Array[Marker3D], sockets: Array[Marker3D]) -> PackedStringArray:
	var names := PackedStringArray()
	for marker: Marker3D in targets:
		var goal: Vector3 = _inside_point(marker) if sockets.has(marker) else marker.global_position
		var path: PackedVector3Array = NavigationServer3D.map_get_path(map, start, goal, true)
		if path.is_empty() or path[path.size() - 1].distance_to(goal) > NAV_SNAP_M:
			names.append(marker.name)
	return names


func _check_stairs(room: RoomModule) -> void:
	var kind: String = room.room_kind
	var head := room.get_node_or_null(STAIRS_HEAD) as Marker3D
	var foot := room.get_node_or_null(STAIRS_FOOT) as Marker3D
	var flights: int = room.find_children("*", "StaticBody3D", true, false).filter(
		func(n: Node) -> bool: return n.get_meta(&"kit_piece", "") == "stairs").size()
	check(room.get_enemy_spawns().is_empty() and flights == 1 and head != null and foot != null,
		"%s: a stairwell has one flight, StairsHead and StairsFoot, and no enemy spawns" % kind)
	if head == null or foot == null:
		return
	var drop: float = head.position.y - foot.position.y
	check(is_equal_approx(drop, Data.num(RUN_FILE, "floor_transition.floor_height_m") * 0.5) and foot.position.z < head.position.z,
		"%s: the flight drops half a floor height (%.2f m) towards the room's -Z" % [kind, drop])
	# Straight down onto the flight halfway: a tread, between head and foot height.
	var mid: Vector3 = head.global_position.lerp(foot.global_position, 0.5)
	var query := PhysicsRayQueryParameters3D.create(mid + Vector3.UP * RAY_LENGTH_M * 0.1, mid + Vector3.DOWN * RAY_LENGTH_M * 0.1, WORLD_MASK)
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	check(not hit.is_empty() and (hit.position as Vector3).y < head.global_position.y and (hit.position as Vector3).y > foot.global_position.y,
		"%s: there are treads between the head and the foot" % kind)


func _socket_ok(room: RoomModule, socket: Marker3D) -> bool:
	var local: Vector3 = room.to_local(socket.global_position)
	var half: Vector2 = room.size_m() / 2.0
	var on_x_edge: bool = is_equal_approx(absf(local.x), half.x) and absf(local.z) <= half.y - CELL_M + TOLERANCE_M
	var on_z_edge: bool = is_equal_approx(absf(local.z), half.y) and absf(local.x) <= half.x - CELL_M + TOLERANCE_M
	var on_vertex: bool = is_zero_approx(fposmod(local.x, CELL_M)) and is_zero_approx(fposmod(local.z, CELL_M))
	var out_dir: Vector3 = -socket.global_basis.z
	var flat := Vector3(local.x, 0.0, local.z).normalized()
	return (on_x_edge or on_z_edge) and on_vertex and out_dir.dot(flat) > 0.0 and is_zero_approx(out_dir.y)


func _inside(room: RoomModule, pos: Vector3) -> bool:
	var local: Vector3 = room.to_local(pos)
	var half: Vector2 = room.size_m() / 2.0
	return absf(local.x) < half.x and absf(local.z) < half.y


func _inside_point(socket: Marker3D) -> Vector3:
	return socket.global_position + socket.global_basis.z * SOCKET_INSIDE_M


func _doorway_clear(socket: Marker3D) -> bool:
	var depth: float = DOOR_CLEAR_TO_M - DOOR_CLEAR_FROM_M
	var box := BoxShape3D.new()
	box.size = Vector3(DOOR_CLEAR_HALF_WIDTH_M * 2.0, DOOR_CLEAR_HEIGHT_M, depth)
	var center: Vector3 = socket.global_position + socket.global_basis.z * (DOOR_CLEAR_FROM_M + depth / 2.0) \
		+ Vector3.UP * (DOOR_CLEAR_HEIGHT_M / 2.0 + TOLERANCE_M)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = box
	query.transform = Transform3D(socket.global_basis, center)
	query.collision_mask = WORLD_MASK
	return get_world_3d().direct_space_state.intersect_shape(query).is_empty()


func _is_clear(pos: Vector3, radius: float) -> bool:
	var sphere := SphereShape3D.new()
	sphere.radius = radius
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = sphere
	query.transform = Transform3D(Basis.IDENTITY, pos)
	query.collision_mask = WORLD_MASK
	return get_world_3d().direct_space_state.intersect_shape(query).is_empty()


func _ray(from: Vector3, direction: Vector3) -> Dictionary:
	var start: Vector3 = from + Vector3.UP * RAY_HEIGHT_M
	var query := PhysicsRayQueryParameters3D.create(start, start + direction * RAY_LENGTH_M, WORLD_MASK)
	return get_world_3d().direct_space_state.intersect_ray(query)
