class_name FloorLevel
extends GreyBoxLevel
## A hand-built floor made of RoomModule scenes (docs/02-core-loop.md: a floor is an area with an
## objective, and its exit opens when the objective is done). The first is Pump halls floor 1
## (scenes/levels/pump_halls_01.tscn, made by tools/gen_pump_halls_01.py).
##
## Contract (docs/contracts.md, Levels): get_spawn(marker_name) and a Marker3D "Spawns/PlayerSpawn".
## It extends GreyBoxLevel, so whatever loads the grey box loads a floor the same way: one
## navigation bake of every room at load (NavigationRegion3D parses all rooms), and the F1 reveal.
## Enemy spawns, pickup spawns and door sockets are Marker3D nodes in groups (enemy_spawn,
## pickup_spawn, door_socket) inside the rooms; get_markers() lists them for this floor only.
##
## Pickups (data/drops.json): a PickupDrops child fills some empty pickup_spawn markers and drops
## pickups on kills, once the run enters this floor (Events.floor_entered); see PickupDrops.
## Map memory (data/map_memory.json): a MapMemory child remembers the rooms you scan and keeps their
## outline for the minimap, in this run and every later one; see MapMemory.
##
## The floor is complete when the player reaches an ExitZone after the objective is done:
## Events.floor_completed(floor_id), once.
##
## Floor order: data/levels.json floors.<id>.next names the floor that follows ("" ends the act);
## next_floor_id() and scene_path() read it, so the run scene can load the next floor on
## Events.floor_completed without knowing the list.
## Floors: pump_halls_01 (restore power), pump_halls_02 (find a keycard), pump_halls_03 (extract
## a log), each made by tools/gen_pump_halls_0N.py, then pump_halls_boss (BossFloor: kill the boss).

const DATA_FILE: String = "levels"
const ROOMS_NODE: String = "NavigationRegion3D/Rooms"

const FLOORS_KEY: String = "floors.%s."
## Stairwell rooms (tools/gen_rooms.py): the way down at the end of a floor, the way in at its start.
const STAIRS_DOWN_KIND: String = "stairs_down"
const STAIRS_UP_KIND: String = "stairs_up"
const STAIRS_HEAD: String = "StairsHead"
const STAIRS_FOOT: String = "StairsFoot"
const GRID_NODE: String = "Grid"
const DROPS_NODE: String = "PickupDrops"
const MAP_MEMORY_NODE: String = "MapMemory"
## sensor_grid.gdshader instance uniform: the hole over the down stairwell.
const GRID_HOLE_PARAM: StringName = &"hole_rect"

## A key of data/levels.json "floors".
@export var floor_id: String = "pump_halls_01"

var objective_id: String
var objective_done: bool = false
var completed: bool = false
var drops: PickupDrops
## Rooms scanned on this floor in any run, kept on the minimap (MapMemory).
var map_memory: MapMemory


func _ready() -> void:
	super._ready()
	objective_id = Data.text(DATA_FILE, FLOORS_KEY % floor_id + "objective")
	Events.objective_completed.connect(_on_objective_completed)
	for node: Node in find_children("*", "Area3D", true, false):
		if node is ExitZone:
			(node as ExitZone).reached.connect(_on_exit_reached)
	_open_grid_over_stairs()
	drops = PickupDrops.new()
	drops.name = DROPS_NODE
	drops.floor_id = floor_id
	add_child(drops)
	map_memory = MapMemory.new()
	map_memory.name = MAP_MEMORY_NODE
	map_memory.setup(self)
	add_child(map_memory)


## The floor after `id` in data/levels.json, or "" if `id` is the last floor of its act.
static func next_floor_id(id: String) -> String:
	return Data.text(DATA_FILE, FLOORS_KEY % id + "next")


## The scene of floor `id` (res:// path), from data/levels.json.
static func scene_path(id: String) -> String:
	return Data.text(DATA_FILE, FLOORS_KEY % id + "scene")


## World position of a spawn marker: Spawns/<name> first, then any Marker3D of that name in the
## floor (room markers repeat names such as "Enemy1"; use get_markers() for those).
func get_spawn(spawn_name: String) -> Vector3:
	var marker := get_node_or_null(NodePath(SPAWNS_NODE + "/" + spawn_name)) as Node3D
	if marker == null:
		marker = find_child(spawn_name, true, false) as Node3D
	if marker == null:
		push_error("FloorLevel %s: no spawn named %s" % [floor_id, spawn_name])
		return Vector3.ZERO
	return marker.global_position


## Every Marker3D in `group` (enemy_spawn, pickup_spawn, door_socket, objective_spot) on this floor.
func get_markers(group: StringName) -> Array[Marker3D]:
	var out: Array[Marker3D] = []
	for node: Node in find_children("*", "Marker3D", true, false):
		if node.is_in_group(group):
			out.append(node as Marker3D)
	return out


func get_rooms() -> Array[RoomModule]:
	var out: Array[RoomModule] = []
	for node: Node in get_node(ROOMS_NODE).get_children():
		if node is RoomModule:
			out.append(node as RoomModule)
	return out


## The floor's first stairwell room of `kind` (STAIRS_DOWN_KIND or STAIRS_UP_KIND), or null.
func get_stairwell(kind: String) -> RoomModule:
	for room: RoomModule in get_rooms():
		if room.room_kind == kind:
			return room
	return null


## The StairsHead (top) or StairsFoot (bottom) marker of the stairwell of `kind`, or null.
func get_stairs_marker(kind: String, marker_name: String) -> Marker3D:
	var room := get_stairwell(kind)
	return room.get_node_or_null(marker_name) as Marker3D if room != null else null


## The floor grid is one opaque plane; the down flight drops below it. Cut the stairwell out so the
## flight (and the player walking down it) shows from above.
func _open_grid_over_stairs() -> void:
	var grid := get_node_or_null(GRID_NODE) as GeometryInstance3D
	var room := get_stairwell(STAIRS_DOWN_KIND)
	var head := get_stairs_marker(STAIRS_DOWN_KIND, STAIRS_HEAD)
	var foot := get_stairs_marker(STAIRS_DOWN_KIND, STAIRS_FOOT)
	if grid == null or room == null or head == null or foot == null:
		return
	# The flight only (room width, head to foot); the landing keeps its grid.
	var half_x: float = room.size_m().x / 2.0
	var z0: float = head.position.z
	var z1: float = foot.position.z
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for corner: Vector3 in [Vector3(-half_x, 0.0, z0), Vector3(half_x, 0.0, z0),
			Vector3(-half_x, 0.0, z1), Vector3(half_x, 0.0, z1)]:
		var p: Vector3 = room.to_global(corner)
		lo = Vector2(minf(lo.x, p.x), minf(lo.y, p.z))
		hi = Vector2(maxf(hi.x, p.x), maxf(hi.y, p.z))
	grid.set_instance_shader_parameter(GRID_HOLE_PARAM, Vector4(lo.x, lo.y, hi.x, hi.y))


func _on_objective_completed(id: String) -> void:
	if id == objective_id:
		objective_done = true


func _on_exit_reached() -> void:
	if objective_done and not completed:
		completed = true
		Events.floor_completed.emit(floor_id)
