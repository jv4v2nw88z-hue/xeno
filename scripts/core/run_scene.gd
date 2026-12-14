class_name RunScene
extends Node3D
## The root of a run scene (prototype: one floor, the grey box). Puts the player and the Drifters
## on the level's spawn markers and starts the run (GameState.begin_run). Death ends it; RunSummary
## shows the result and goes back to the hub.

const LEVEL_NODE: String = "Level"
const PLAYER_SPAWN: String = "PlayerSpawn"
## Drifter node name -> spawn marker in the level.
const ENEMY_SPAWNS: Dictionary[String, String] = {
	"DrifterCorridor": "DrifterSpawnCorridor",
	"DrifterFar": "DrifterSpawnFar",
}


const SPAWN_METHOD: StringName = &"get_spawn"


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
	GameState.begin_run()
