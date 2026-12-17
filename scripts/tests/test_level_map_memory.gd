extends XenoTestScene
## Test: map memory (MapMemory, MapMemoryRules; docs/06-progression.md "Map memory").
## - The save: an empty memory on a fresh meta, bad entries dropped on load, no room twice, the
##   max_rooms cap, and a reload from disk keeps it.
## - Recording: a scan wave (Events.scan_started) that starts inside a room during a run remembers
##   that room by floor id and room name; outside a run, or outside every room, nothing is kept.
## - Showing (Brian, Dec 15: on the minimap only, permanently, no outline on the ground): nothing
##   before a room is scanned; a scanned room shows at once and again on the next load of the floor,
##   as flat strips along its wall pieces, never across a doorway. Nothing is drawn in the game
##   view; the minimap mirrors the mesh in the palette's memory_color when show_on_minimap is on
##   (off since Dec 17, Brian: only the lidar scans; then the map shows no memory line).
## Play (F6): Pump halls 1. WASD, Space pulses: rooms you pulse in stay on the minimap; R reloads the
## floor and they are still there.

const FLOOR_ID: String = "pump_halls_01"
const ROOM_A: String = "Intake"
const ROOM_B: String = "Storage"
const LEVEL_NODE: String = "Level"
const SETTLE_FRAMES: int = 4
const TOLERANCE_M: float = 0.01
## Strips sit on the room's wall pieces, so within the room's box plus a wall's half thickness.
const BOX_SLACK_M: float = 0.6
## Far outside the floor.
const NOWHERE: Vector3 = Vector3(5000.0, 0.0, 5000.0)

@onready var _player: Player = $Player

var _level: FloorLevel


func setup() -> void:
	_load_floor()
	if is_headless():
		# The player stays where the test puts them (no falling, no input).
		_player.set_physics_process(false)


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key != null and key.pressed and key.keycode == KEY_R and not is_headless():
		if not GameState.is_in_run():
			GameState.begin_run()
		_load_floor()


func run_checks() -> void:
	await wait_physics_frames(SETTLE_FRAMES)
	_check_rules()
	await _check_recording()
	await _check_showing()
	GameState.run_state = GameState.RunState.NONE


func _check_rules() -> void:
	var fresh: Dictionary = MapMemoryRules.empty_meta()
	check(fresh.get(MapMemoryRules.KEY) is Dictionary and MapMemoryRules.count(fresh) == 0, "a fresh meta holds an empty map memory")
	check(GameState.meta.get(MapMemoryRules.KEY) is Dictionary, "GameState's meta has the map memory")
	var meta: Dictionary = {}
	MapMemoryRules.read_meta(meta, {MapMemoryRules.KEY: {"f": ["a", 3, "a", "b"], "g": "bad", "h": [null]}})
	check(MapMemoryRules.rooms(meta, "f") == PackedStringArray(["a", "b"]) and not (meta[MapMemoryRules.KEY] as Dictionary).has("g"),
		"loading keeps only room names, once each")
	check(MapMemoryRules.remember(meta, "f", "c") and not MapMemoryRules.remember(meta, "f", "c"), "a room is added once")
	check(not MapMemoryRules.remember(meta, "", "c") and not MapMemoryRules.remember(meta, "f", ""), "no floor or room name, nothing kept")
	var full: Dictionary = MapMemoryRules.empty_meta()
	var names: Array = []
	for i: int in Data.integer(MapMemoryRules.DATA_FILE, "max_rooms"):
		names.append("r%d" % i)
	full[MapMemoryRules.KEY]["big"] = names
	check(not MapMemoryRules.remember(full, "other", "x"), "past max_rooms nothing new is kept")


func _check_recording() -> void:
	var memory: MapMemory = _level.map_memory
	check(memory != null and memory.is_in_group(MapMemory.GROUP), "the floor brings a map memory (group map_memory)")
	if memory == null:
		return
	check(memory.mesh == null, "first visit: nothing remembered, nothing drawn")
	check(memory.find_children("*", "VisualInstance3D", true, false).is_empty(), "nothing is ever drawn in the game view")
	var room_a := _room(ROOM_A)
	var room_b := _room(ROOM_B)
	check(room_a != null and room_b != null, "the floor has rooms %s and %s" % [ROOM_A, ROOM_B])
	if room_a == null or room_b == null:
		return
	Events.scan_started.emit(room_a.global_position, self)
	check(not MapMemoryRules.remembers(GameState.meta, FLOOR_ID, ROOM_A), "outside a run, a scan remembers nothing")
	GameState.begin_run()
	Events.scan_started.emit(room_a.global_position, self)
	check(MapMemoryRules.remembers(GameState.meta, FLOOR_ID, ROOM_A) and memory.recorded_rooms == PackedStringArray([ROOM_A]),
		"in a run, a scan from inside %s remembers it" % ROOM_A)
	Events.scan_started.emit(room_a.global_position, self)
	check(MapMemoryRules.rooms(GameState.meta, FLOOR_ID).size() == 1, "scanning it again adds nothing")
	check(memory.record_at(NOWHERE).is_empty() and MapMemoryRules.count(GameState.meta) == 1, "a scan outside every room remembers nothing")
	check(not MapMemoryRules.remembers(GameState.meta, FLOOR_ID, ROOM_B), "%s, never scanned, is not remembered" % ROOM_B)
	if _lines_on():
		check(memory.mesh != null and memory.shown_rooms == PackedStringArray([ROOM_A]), "a room scanned during this visit shows at once")
	else:
		check(memory.mesh == null and memory.shown_rooms == PackedStringArray([ROOM_A]), "lines off: the scanned room is kept but no line is built")
	check(memory.find_children("*", "VisualInstance3D", true, false).is_empty(), "still nothing in the game view")
	GameState.save_meta()
	GameState.load_meta()
	check(MapMemoryRules.rooms(GameState.meta, FLOOR_ID) == PackedStringArray([ROOM_A]), "the memory survives a save and a reload")


func _check_showing() -> void:
	_load_floor()
	await wait_physics_frames(SETTLE_FRAMES)
	var memory: MapMemory = _level.map_memory
	check(memory.shown_rooms == PackedStringArray([ROOM_A]), "the next visit shows the remembered room")
	if not _lines_on():
		await _check_lines_off(memory)
		return
	check(memory.mesh != null and memory.strip_count > 0, "it is drawn (%d wall strips)" % memory.strip_count)
	if memory.mesh == null:
		return
	var room_a := _room(ROOM_A)
	var verts: PackedVector3Array = memory.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var half: Vector2 = room_a.size_m() * 0.5 + Vector2(BOX_SLACK_M, BOX_SLACK_M)
	var lift: float = Data.num(MapMemoryRules.DATA_FILE, "lift_m")
	var inside: bool = true
	var flat: bool = true
	for vert: Vector3 in verts:
		var local: Vector3 = room_a.to_local(memory.to_global(vert))
		inside = inside and absf(local.x) <= half.x and absf(local.z) <= half.y
		flat = flat and absf(local.y - lift) < TOLERANCE_M
	check(inside, "every strip is on %s's walls, none on other rooms" % ROOM_A)
	check(flat, "flat on the room's floor, lift_m above it")
	var door_free: bool = true
	for socket: Marker3D in room_a.get_open_sockets():
		door_free = door_free and not _covered(verts, memory.global_transform.affine_inverse() * socket.global_position)
	check(door_free and not room_a.get_open_sockets().is_empty(), "no strip crosses a doorway (%d checked)" % room_a.get_open_sockets().size())
	var hud := _player.get_node_or_null("Hud") as PlayerHud
	var map: Minimap = hud.minimap() if hud != null else null
	check(map != null, "the player's HUD has a minimap")
	if map != null:
		map.follow = _player
		map.refresh()
		check(map.memory_mirror_count() == 1, "the minimap mirrors the floor's memory")
		var material := MapMemory.make_material()
		check((material.get_shader_parameter(&"memory_color") as Color).is_equal_approx(SensorPalette.color("memory_color")),
			"in the palette's memory_color")
		SensorPalette.set_active("red_green")
		check((material.get_shader_parameter(&"memory_color") as Color).is_equal_approx(SensorPalette.color_in("red_green", "memory_color")),
			"and follows a palette change")
		SensorPalette.clear_choice()


## data/map_memory.json show_on_minimap (off since Dec 17, Brian: only the lidar scans on the map).
func _lines_on() -> bool:
	return Data.flag(MapMemoryRules.DATA_FILE, "show_on_minimap")


## With the lines off: nothing is built and the minimap shows no memory line, only the lidar dots.
func _check_lines_off(memory: MapMemory) -> void:
	check(memory.mesh == null and memory.strip_count == 0, "lines off: no outline mesh is built")
	var hud := _player.get_node_or_null("Hud") as PlayerHud
	var map: Minimap = hud.minimap() if hud != null else null
	check(map != null, "the player's HUD has a minimap")
	if map == null:
		return
	map.follow = _player
	map.refresh()
	await wait_physics_frames(SETTLE_FRAMES)
	check(map.memory_mirror_count() == 0, "lines off: no faint memory lines on the minimap")


func _load_floor() -> void:
	if _level != null:
		remove_child(_level)
		_level.free()
	_level = (load(FloorLevel.scene_path(FLOOR_ID)) as PackedScene).instantiate() as FloorLevel
	_level.name = LEVEL_NODE
	add_child(_level)
	_player.global_position = _level.get_spawn("PlayerSpawn")


func _room(room_name: String) -> RoomModule:
	for room: RoomModule in _level.get_rooms():
		if room.name == room_name:
			return room
	return null


## Whether floor-space point `p` lies on a strip (quads of 4 vertices in the order MapMemory writes).
static func _covered(verts: PackedVector3Array, p: Vector3) -> bool:
	for i: int in range(0, verts.size(), 4):
		var a := Vector2(verts[i].x, verts[i].z)
		var b := Vector2(verts[i + 1].x, verts[i + 1].z)
		var d := Vector2(verts[i + 3].x, verts[i + 3].z)
		var q := Vector2(p.x, p.z) - a
		var ab: Vector2 = b - a
		var ad: Vector2 = d - a
		var u: float = q.dot(ab) / ab.length_squared()
		var v: float = q.dot(ad) / ad.length_squared()
		if u >= 0.0 and u <= 1.0 and v >= 0.0 and v <= 1.0:
			return true
	return false
