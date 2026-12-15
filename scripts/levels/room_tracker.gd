class_name RoomTracker
extends Node
## Which room of the floor the player is standing in (docs/04-characters.md: abilities are "once
## per room"). Watches every RoomModule (group "room") of the loaded floors each physics frame and,
## when the player walks into another one, emits room_entered and Events.room_entered with
## first_visit true the first time on this floor. Events.floor_entered starts a new floor: nothing
## is visited yet, so the room the player stands in counts again.
## A room is its box of size_cells x 2 m around its origin, in its own space (so turned rooms
## work), from its floor up to one floor height (data/run.json floor_transition.floor_height_m), so
## the floor stacked below during a descent never counts. Where two boxes touch (a doorway) the
## room the player is already in wins. A dozen boxes a frame: no per-point work.
## Abilities adds one under itself; anything can read current_room.

signal room_entered(room: RoomModule, first_visit: bool)

const LEVELS_FILE: String = "levels"
const RUN_FILE: String = "run"
const RECHARGE_PATH: String = "rooms.recharge_on_entry.%s"
## The player may stand this far below a room's floor and still be in it (step tops, bobbing).
const FLOOR_SLACK_M: float = 0.5

## The room the player is in (null between rooms or outside every room).
var current_room: RoomModule
## Rooms walked into on this floor, by instance id.
var visited: Dictionary[int, bool] = {}
var rooms_entered: int = 0

var _player: Node3D
var _height_m: float = 0.0


func setup(player: Node3D) -> void:
	_player = player


func _ready() -> void:
	_height_m = Data.num(RUN_FILE, "floor_transition.floor_height_m")
	Events.floor_entered.connect(_on_floor_entered)


## Whether walking into `room` for the first time makes a once-per-room ability ready again.
static func recharges(room: Node3D) -> bool:
	var module := room as RoomModule
	if module == null:
		return false
	var path: String = RECHARGE_PATH % module.room_kind
	if not Data.has_value(LEVELS_FILE, path):
		return true
	return Data.flag(LEVELS_FILE, path)


## Whether world point `point` is inside `room`'s box.
func contains(room: RoomModule, point: Vector3) -> bool:
	return box_contains(room, point, _height_m)


## Whether world point `point` is inside `room`'s box, for a floor `height_m` tall (the camera zones
## use the same rule).
static func box_contains(room: RoomModule, point: Vector3, height_m: float) -> bool:
	var local: Vector3 = room.to_local(point)
	var half: Vector2 = Vector2(room.size_cells) * RoomModule.CELL_M * 0.5
	return absf(local.x) <= half.x and absf(local.z) <= half.y \
		and local.y >= -FLOOR_SLACK_M and local.y < height_m - FLOOR_SLACK_M


func _physics_process(_delta: float) -> void:
	if _player == null or not is_instance_valid(_player):
		return
	if current_room != null and not is_instance_valid(current_room):
		current_room = null
	var here: Vector3 = _player.global_position
	if current_room != null and contains(current_room, here):
		return
	var found: RoomModule = null
	for node: Node in get_tree().get_nodes_in_group(RoomModule.ROOM_GROUP):
		var room := node as RoomModule
		if room != null and not room.is_queued_for_deletion() and contains(room, here):
			found = room
			break
	if found == current_room:
		return
	current_room = found
	if found == null:
		return
	var id: int = found.get_instance_id()
	var first: bool = not visited.has(id)
	visited[id] = true
	rooms_entered += 1
	room_entered.emit(found, first)
	Events.room_entered.emit(found, first)


func _on_floor_entered(_floor_id: String) -> void:
	visited.clear()
	current_room = null
