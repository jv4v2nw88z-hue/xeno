extends XenoTestScene
## The set dressing on every act's floors (tools/gen_dressing.py): each floor in data/levels.json
## is loaded in turn and checked for
## - props: at least one per room on average, each a kit piece on the world layer, under the
##   floor's navigation region (so the bake routes round it);
## - readable by the lidar: a pulse ray at one of the slot heights (data/pulse.json ray_heights_m)
##   from at least one side hits each prop;
## - clear paths: every enemy spawn and pickup spawn of every room is reachable on the navigation
##   mesh from the player spawn, with the props in place.
## - crew bodies: each is one of its act's body pieces (data/levels.json dressing.bodies, by the
##   floor id's prefix), at most max_bodies_per_floor a floor.
## - cave rooms (hand-dressed, dressing.cave.templates): every cave room and corridor holds at least
##   its kind's dressing.cave.min_props (the room a boss sleeps in is left bare), and at least one
##   floor with cave rooms places a crew body.
## Played normally (F6) it shows the first floor with the player at its spawn.

const LEVELS_FILE: String = "levels"
const FLOORS_KEY: String = "floors"
const PULSE_FILE: String = "pulse"
const RAY_HEIGHTS_KEY: String = "ray_heights_m"
const DRESSING_NODE: String = "NavigationRegion3D/Dressing"
const DRESSING_GROUP: StringName = &"dressing"
const KIT_META: StringName = &"kit_piece"
## Floors that are not part of an act (never dressed).
const UNDRESSED: PackedStringArray = ["grey_box_01"]
## Props per room, on average, at the least.
const MIN_PROPS_PER_ROOM: float = 1.0
const NAV_SNAP_M: float = 0.6
## Rays start this far outside a prop's collider bounds.
const RAY_BACK_M: float = 2.0
const RAY_DIRECTIONS: Array[Vector3] = [Vector3.FORWARD, Vector3.BACK, Vector3.LEFT, Vector3.RIGHT]
## Rays per side, spread evenly across the prop's width (a centre ray alone can pass through a
## gap in a piece, as between the lockers and their bench).
const LATERAL_SAMPLES: int = 7
const SETTLE_FRAMES: int = 4
const HALF: float = 0.5
const BODIES_KEY: String = "dressing.bodies"
const MAX_BODIES_KEY: String = "dressing.max_bodies_per_floor"
const CAVE_MIN_KEY: String = "dressing.cave.min_props"
const BOSS_GROUP: StringName = &"boss"

var _floor: FloorLevel
## Crew bodies on the floors with cave rooms, and how many such floors there were.
var _cave_bodies: int = 0
var _cave_floors: int = 0


func setup() -> void:
	if is_headless():
		return
	var ids: PackedStringArray = _floor_ids()
	if not ids.is_empty():
		_floor = (load(FloorLevel.scene_path(ids[0])) as PackedScene).instantiate() as FloorLevel
		add_child(_floor)
		$Player.global_position = _floor.get_spawn("PlayerSpawn")


func run_checks() -> void:
	var ids: PackedStringArray = _floor_ids()
	check(ids.size() >= 4, "%d act floors to check" % ids.size())
	for id: String in ids:
		_floor = (load(FloorLevel.scene_path(id)) as PackedScene).instantiate() as FloorLevel
		add_child(_floor)
		await wait_physics_frames(SETTLE_FRAMES)
		await _check_floor(id)
		_floor.queue_free()
		await wait_physics_frames(SETTLE_FRAMES)
	check(_cave_floors > 0 and _cave_bodies > 0,
		"%d crew bodies on the %d floors with cave rooms (at least one)" % [_cave_bodies, _cave_floors])


func _floor_ids() -> PackedStringArray:
	var ids := PackedStringArray()
	for id: String in Data.section(LEVELS_FILE, FLOORS_KEY).keys():
		if not id in UNDRESSED:
			ids.append(id)
	return ids


func _check_floor(id: String) -> void:
	var props: Array[Node] = _floor.get_node(DRESSING_NODE).get_children() if _floor.has_node(DRESSING_NODE) else []
	var rooms: Array[RoomModule] = _floor.get_rooms()
	check(props.size() >= rooms.size() * MIN_PROPS_PER_ROOM,
		"%s: %d props for %d rooms (at least %.0f a room)" % [id, props.size(), rooms.size(), MIN_PROPS_PER_ROOM])
	var not_kit := PackedStringArray()
	var unread := PackedStringArray()
	for prop: Node in props:
		var body := prop as StaticBody3D
		if body == null or not body.has_meta(KIT_META) or not body.is_in_group(DRESSING_GROUP) \
				or body.collision_layer != LevelRules.WORLD_LAYER_BIT:
			not_kit.append(prop.name)
		elif not _lidar_reads(body):
			unread.append(prop.name)
	check(not_kit.is_empty(), "%s: every prop is a kit piece on the world layer (not: %s)" % [id, ", ".join(not_kit)])
	check(unread.is_empty(), "%s: a pulse ray reads every prop (not: %s)" % [id, ", ".join(unread)])
	var bodies: int = _check_bodies(id, props)
	if _check_cave_rooms(id, props, rooms):
		_cave_floors += 1
		_cave_bodies += bodies

	var start: Vector3 = _floor.get_spawn("PlayerSpawn")
	check(await LevelRules.wait_for_navigation(_floor, start, NAV_SNAP_M), "%s: the navigation mesh is ready" % id)
	var stranded := PackedStringArray()
	for room: RoomModule in rooms:
		for marker: Marker3D in room.get_enemy_spawns() + room.get_pickup_spawns():
			if not _reaches(start, marker.global_position):
				stranded.append("%s/%s" % [room.name, marker.name])
	check(stranded.is_empty(), "%s: navigation reaches every spawn with the props in place (not: %s)" % [id, ", ".join(stranded)])


## Every crew body on the floor is one of its act's body pieces, and there are few of them.
## Returns how many there are.
func _check_bodies(id: String, props: Array[Node]) -> int:
	var by_act: Dictionary = Data.section(LEVELS_FILE, BODIES_KEY)
	var act_pieces := PackedStringArray()
	for act: String in by_act:
		if id.begins_with(act):
			act_pieces = PackedStringArray(by_act[act])
	var all_pieces: PackedStringArray = BodyLogTracker.body_pieces()
	var wrong := PackedStringArray()
	var count: int = 0
	for prop: Node in props:
		var piece: String = str(prop.get_meta(KIT_META, ""))
		if not all_pieces.has(piece):
			continue
		count += 1
		if not act_pieces.has(piece):
			wrong.append("%s (%s)" % [prop.name, piece])
	check(not act_pieces.is_empty() and wrong.is_empty(),
		"%s: its %d crew bodies are the act's (%s; not: %s)" % [id, count, ", ".join(act_pieces), ", ".join(wrong)])
	check(count <= Data.integer(LEVELS_FILE, MAX_BODIES_KEY), "%s: at most %d crew bodies" % [id, Data.integer(LEVELS_FILE, MAX_BODIES_KEY)])
	return count


## Every cave room (a kind in dressing.cave.min_props) holds at least its kind's props, but the room
## a boss sleeps in. Returns whether the floor has cave rooms.
func _check_cave_rooms(id: String, props: Array[Node], rooms: Array[RoomModule]) -> bool:
	var mins: Dictionary = Data.section(LEVELS_FILE, CAVE_MIN_KEY)
	var bosses: Array[Vector3] = []
	for boss: Node in get_tree().get_nodes_in_group(BOSS_GROUP):
		if _floor.is_ancestor_of(boss):
			bosses.append((boss as Node3D).global_position)
	var has_cave: bool = false
	var bare := PackedStringArray()
	for room: RoomModule in rooms:
		if not mins.has(room.room_kind):
			continue
		has_cave = true
		if bosses.any(func(p: Vector3) -> bool: return _inside(room, p)):
			continue
		var count: int = 0
		for prop: Node in props:
			if _inside(room, (prop as Node3D).global_position):
				count += 1
		if count < int(mins[room.room_kind]):
			bare.append("%s (%s) %d of %d" % [room.name, room.room_kind, count, int(mins[room.room_kind])])
	if has_cave:
		check(bare.is_empty(), "%s: every cave room is dressed (not: %s)" % [id, ", ".join(bare)])
	return has_cave


func _inside(room: RoomModule, point: Vector3) -> bool:
	var local: Vector3 = room.to_local(point)
	var half: Vector2 = room.size_m() * HALF
	return absf(local.x) <= half.x and absf(local.z) <= half.y


## True when a ray at a pulse slot height, from outside the prop on one of four sides, hits it.
## Each side casts a row of rays across the prop's width.
func _lidar_reads(body: StaticBody3D) -> bool:
	var bounds: AABB = LevelRules.collider_bounds(body)
	var center: Vector3 = bounds.get_center()
	var reach: float = maxf(bounds.size.x, bounds.size.z) * HALF + RAY_BACK_M
	var space: PhysicsDirectSpaceState3D = _floor.get_world_3d().direct_space_state
	for y: float in Data.floats(PULSE_FILE, RAY_HEIGHTS_KEY):
		if y < bounds.position.y or y > bounds.end.y:
			continue
		for direction: Vector3 in RAY_DIRECTIONS:
			var across := Vector3(-direction.z, 0.0, direction.x)
			var width: float = absf(across.dot(bounds.size))
			for i: int in LATERAL_SAMPLES:
				var t: float = (float(i) + HALF) / float(LATERAL_SAMPLES) - HALF
				var to := Vector3(center.x, y, center.z) + across * width * t
				var query := PhysicsRayQueryParameters3D.create(to - direction * reach, to + direction * reach,
					LevelRules.WORLD_LAYER_BIT)
				var hit: Dictionary = space.intersect_ray(query)
				if not hit.is_empty() and hit["collider"] == body:
					return true
	return false


func _reaches(from: Vector3, to: Vector3) -> bool:
	var path: PackedVector3Array = NavigationServer3D.map_get_path(_floor.get_world_3d().navigation_map, from, to, true)
	return not path.is_empty() and path[path.size() - 1].distance_to(to) < NAV_SNAP_M
