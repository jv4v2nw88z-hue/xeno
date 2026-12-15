class_name RunScene
extends Node3D
## The root of a run scene: the player, the AI director, the camera and the point cloud around one
## floor at a time (the grey box still works). Puts the player (and any named Drifters, grey box
## only) on the level's spawn markers and starts the run (GameState.begin_run). Death ends it.
## Floor to floor (docs/02-core-loop.md): when a floor ends (Events.floor_completed), the next floor
## of its act (FloorLevel.next_floor_id, data/levels.json) replaces the Level node. The Player node
## stays, so it keeps its build, health, ammo and power-ups, and moves to the new PlayerSpawn.
## Enemies the director spawned are removed, and the director starts the new floor from an empty
## meter. The last floor of the act ends the run as cleared (no act boss yet). Not built yet: the
## safe room's mod pick between floors.
## start_floor: begin on a later floor (run_pump_halls_02/03.tscn, for playtests).

## A new floor is in place and the player stands on its PlayerSpawn.
signal floor_loaded(floor_id: String)

const LEVEL_NODE: String = "Level"
const PLAYER_NODE: String = "Player"
const DIRECTOR_NODE: String = "Director"
const PLAYER_SPAWN: String = "PlayerSpawn"
## Drifter node name -> spawn marker in the level (grey box only).
const ENEMY_SPAWNS: Dictionary[String, String] = {
	"DrifterCorridor": "DrifterSpawnCorridor",
	"DrifterFar": "DrifterSpawnFar",
}
const SPAWN_METHOD: StringName = &"get_spawn"
const RESET_METHOD: StringName = &"reset"
const ENEMY_GROUPS: Array[StringName] = [&"enemy", &"disguised"]
const POINT_CLOUD_GROUP: StringName = &"point_cloud"
const CLEAR_METHOD: StringName = &"clear"

## A key of data/levels.json "floors" to start on instead of the Level in the scene ("" = that one).
@export var start_floor: String = ""

var floors_cleared: int = 0
var _changing_floor: bool = false


func _ready() -> void:
	var level := get_node(LEVEL_NODE)
	if not start_floor.is_empty() and not (level is FloorLevel and (level as FloorLevel).floor_id == start_floor):
		level = _swap_level(start_floor)
	# Any floor works if its root has get_spawn(marker_name) -> Vector3 (docs/contracts.md).
	if not level.has_method(SPAWN_METHOD):
		push_error("RunScene: the level '%s' has no %s(marker_name)" % [level.name, SPAWN_METHOD])
		return
	_place_player(level)
	for enemy_name: String in ENEMY_SPAWNS:
		var enemy := get_node_or_null(enemy_name) as Node3D
		if enemy != null:
			enemy.global_position = level.call(SPAWN_METHOD, ENEMY_SPAWNS[enemy_name])
	Events.floor_completed.connect(_on_floor_completed)
	GameState.begin_run()
	Events.floor_entered.emit(current_floor_id())


## The floor id of the Level now in place ("" for a level that isn't a FloorLevel).
func current_floor_id() -> String:
	var level := get_node_or_null(LEVEL_NODE)
	return (level as FloorLevel).floor_id if level is FloorLevel else ""


func _on_floor_completed(floor_id: String) -> void:
	if _changing_floor or GameState.run_state != GameState.RunState.RUNNING:
		return
	floors_cleared += 1
	GameState.run_floors = floors_cleared
	var next_id: String = FloorLevel.next_floor_id(floor_id)
	if next_id.is_empty():
		GameState.end_run(true)
		return
	# Deferred: the exit fires from a physics callback, where freeing bodies isn't safe.
	_changing_floor = true
	_go_to_floor.call_deferred(next_id)


func _go_to_floor(floor_id: String) -> void:
	_remove_spawned_enemies()
	var level := _swap_level(floor_id)
	_place_player(level)
	var director := get_node_or_null(DIRECTOR_NODE)
	if director != null and director.has_method(RESET_METHOD):
		director.call(RESET_METHOD)
	# The old floor's points would float over the new one; the cloud drops them if it can.
	for cloud: Node in get_tree().get_nodes_in_group(POINT_CLOUD_GROUP):
		if cloud.has_method(CLEAR_METHOD):
			cloud.call(CLEAR_METHOD)
	_changing_floor = false
	floor_loaded.emit(floor_id)
	Events.floor_entered.emit(floor_id)


## Frees the Level and puts floor `floor_id` in its place (same name, same child index).
func _swap_level(floor_id: String) -> Node:
	var old := get_node(LEVEL_NODE)
	var index: int = old.get_index()
	remove_child(old)
	old.queue_free()
	var level := (load(FloorLevel.scene_path(floor_id)) as PackedScene).instantiate()
	level.name = LEVEL_NODE
	add_child(level)
	move_child(level, index)
	return level


func _place_player(level: Node) -> void:
	var player := get_node(PLAYER_NODE) as CharacterBody3D
	player.global_position = level.call(SPAWN_METHOD, PLAYER_SPAWN)
	player.velocity = Vector3.ZERO


## Enemies outside the Level (the director spawns them beside it). Placed enemies go with their floor.
func _remove_spawned_enemies() -> void:
	var level := get_node(LEVEL_NODE)
	for group: StringName in ENEMY_GROUPS:
		for node: Node in get_tree().get_nodes_in_group(group):
			if is_ancestor_of(node) and not level.is_ancestor_of(node):
				node.queue_free()
