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
## The floor is complete when the player reaches an ExitZone after the objective is done:
## Events.floor_completed(floor_id), once.
##
## Floor order: data/levels.json floors.<id>.next names the floor that follows ("" ends the act);
## next_floor_id() and scene_path() read it, so the run scene can load the next floor on
## Events.floor_completed without knowing the list.
## Floors: pump_halls_01 (restore power), pump_halls_02 (find a keycard), pump_halls_03 (extract
## a log), each made by tools/gen_pump_halls_0N.py.

const DATA_FILE: String = "levels"
const ROOMS_NODE: String = "NavigationRegion3D/Rooms"

const FLOORS_KEY: String = "floors.%s."

## A key of data/levels.json "floors".
@export var floor_id: String = "pump_halls_01"

var objective_id: String
var objective_done: bool = false
var completed: bool = false


func _ready() -> void:
	super._ready()
	objective_id = Data.text(DATA_FILE, FLOORS_KEY % floor_id + "objective")
	Events.objective_completed.connect(_on_objective_completed)
	for node: Node in find_children("*", "Area3D", true, false):
		if node is ExitZone:
			(node as ExitZone).reached.connect(_on_exit_reached)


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


func _on_objective_completed(id: String) -> void:
	if id == objective_id:
		objective_done = true


func _on_exit_reached() -> void:
	if objective_done and not completed:
		completed = true
		Events.floor_completed.emit(floor_id)
