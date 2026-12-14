class_name RunScene
extends Node3D
## The root of a run scene: one floor (vertical slice: Pump halls floor 1; the grey box still works).
## Puts the player (and any named Drifters, grey box only) on the level's spawn markers and starts the
## run (GameState.begin_run). Death ends it; so does finishing the floor (Events.floor_completed, or the
## level's own floor_completed signal), as a cleared run. RunSummary shows the result and goes back to
## the hub. A Director node beside the level, if any, runs the enemies.

const LEVEL_NODE: String = "Level"
const PLAYER_SPAWN: String = "PlayerSpawn"
## Drifter node name -> spawn marker in the level.
const ENEMY_SPAWNS: Dictionary[String, String] = {
	"DrifterCorridor": "DrifterSpawnCorridor",
	"DrifterFar": "DrifterSpawnFar",
}
const SPAWN_METHOD: StringName = &"get_spawn"
const FLOOR_DONE_SIGNAL: StringName = &"floor_completed"


func _ready() -> void:
	# Any floor works if its root has get_spawn(marker_name) -> Vector3 (docs/contracts.md).
	var level := get_node(LEVEL_NODE)
	if not level.has_method(SPAWN_METHOD):
		push_error("RunScene: the level '%s' has no %s(marker_name)" % [level.name, SPAWN_METHOD])
		return
	($Player as Node3D).global_position = level.call(SPAWN_METHOD, PLAYER_SPAWN)
	for enemy_name: String in ENEMY_SPAWNS:
		var enemy := get_node_or_null(enemy_name) as Node3D
		if enemy != null:
			enemy.global_position = level.call(SPAWN_METHOD, ENEMY_SPAWNS[enemy_name])
	if level.has_signal(FLOOR_DONE_SIGNAL):
		level.connect(FLOOR_DONE_SIGNAL, _on_floor_completed)
	Events.floor_completed.connect(_on_floor_completed)
	GameState.begin_run()


## The floor is done: for the vertical slice (one floor), that ends the run as cleared.
func _on_floor_completed(_floor_id: String) -> void:
	GameState.end_run(true)
