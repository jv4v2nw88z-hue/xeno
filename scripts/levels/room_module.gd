class_name RoomModule
extends Node3D
## One room built from the level kit (scenes/levels/rooms/, made by tools/gen_rooms.py). Hand-built
## floors place rooms by hand; a room-stitching generator will place the same scenes later
## (docs/agents/4-levels.md, "How a generator would use the rooms").
##
## A room holds, as Marker3D nodes:
##   door sockets (group "door_socket"): the middle of a 4 m doorway on the room's edge, local -Z
##     pointing out of the room. Two rooms join where two sockets meet face to face.
##   enemy spawns (group "enemy_spawn") and pickup spawns (group "pickup_spawn"), on the floor.
##   an objective spot (group "objective_spot") in rooms where a 4 x 2 m machine fits.
## Its geometry sits under its own NavigationRegion3D, which bakes the room alone (bake_navigation,
## for tests and previews). In a floor the floor's region bakes every room at once, so doorways
## between rooms join up; a room never bakes itself.
##
## sealed_sockets: sockets to close with wall when the room loads (the doorway is removed and the
## socket leaves the "door_socket" group), so one room scene serves many layouts. The wall is
## seal_wall_scene (the cavern rooms' rock wall), or the plain kit wall when that is unset.

## Every room joins this group (RoomTracker finds them by it).
const ROOM_GROUP: StringName = &"room"
const SOCKET_GROUP: StringName = &"door_socket"
const ENEMY_SPAWN_GROUP: StringName = &"enemy_spawn"
const PICKUP_SPAWN_GROUP: StringName = &"pickup_spawn"
const OBJECTIVE_SPOT_GROUP: StringName = &"objective_spot"
const SAFE_ROOM_GROUP: StringName = &"safe_room"
const DOORWAY_NODE: String = "Doorway"
const NAV_REGION_NODE: String = "NavigationRegion3D"
const SEALED_META: StringName = &"sealed"
const WALL_SCENE: PackedScene = preload("res://scenes/levels/kit/kit_wall.tscn")
const CELL_M: float = 2.0
## A doorway is two cells long; sealing puts one wall piece on the middle of each.
const PLUG_OFFSETS_M: PackedFloat32Array = [-1.0, 1.0]

## Room size in 2 m cells (x, z). The room's origin is its centre, on a grid vertex.
@export var size_cells: Vector2i = Vector2i.ONE
## "small", "medium", "large", "corridor", "junction", "safe", "stairs_down", "stairs_up", or a
## cavern room: "cave_small", "cave_medium", "cave_large", "cave_corridor", "cave_junction".
@export var room_kind: String = ""
## No enemy spawns; the director should leave it alone (docs/02-core-loop.md safe room).
@export var is_safe_room: bool = false
@export var sealed_sockets: PackedStringArray = PackedStringArray()
## The kit wall piece that seals a socket, one on each cell of the doorway. Unset: kit_wall.
@export var seal_wall_scene: PackedScene


func _ready() -> void:
	add_to_group(ROOM_GROUP)
	for socket_name: String in sealed_sockets:
		if not seal_socket(socket_name):
			push_error("RoomModule %s: no open socket named %s" % [name, socket_name])


## Closes a doorway with wall. Returns false if there is no open socket by that name.
func seal_socket(socket_name: String) -> bool:
	var socket := find_child(socket_name, true, false) as Marker3D
	if socket == null or not socket.is_in_group(SOCKET_GROUP):
		return false
	var doorway: Node = socket.get_node_or_null(DOORWAY_NODE)
	if doorway != null:
		# Out of the tree at once, so a navigation bake later this frame never sees it.
		socket.remove_child(doorway)
		doorway.queue_free()
	for offset: float in PLUG_OFFSETS_M:
		var wall := (seal_wall_scene if seal_wall_scene != null else WALL_SCENE).instantiate() as Node3D
		wall.position = Vector3(offset, 0.0, 0.0)
		socket.add_child(wall)
	socket.remove_from_group(SOCKET_GROUP)
	socket.set_meta(SEALED_META, true)
	return true


func get_open_sockets() -> Array[Marker3D]:
	return _markers_in(SOCKET_GROUP)


func get_enemy_spawns() -> Array[Marker3D]:
	return _markers_in(ENEMY_SPAWN_GROUP)


func get_pickup_spawns() -> Array[Marker3D]:
	return _markers_in(PICKUP_SPAWN_GROUP)


func get_objective_spots() -> Array[Marker3D]:
	return _markers_in(OBJECTIVE_SPOT_GROUP)


func size_m() -> Vector2:
	return Vector2(size_cells) * CELL_M


func get_nav_region() -> NavigationRegion3D:
	return get_node(NAV_REGION_NODE) as NavigationRegion3D


## Bakes this room on its own (synchronously). Floors bake all their rooms together instead.
func bake_navigation() -> void:
	get_nav_region().bake_navigation_mesh(false)


func _markers_in(group: StringName) -> Array[Marker3D]:
	var out: Array[Marker3D] = []
	for node: Node in find_children("*", "Marker3D", true, false):
		if node.is_in_group(group):
			out.append(node as Marker3D)
	return out
