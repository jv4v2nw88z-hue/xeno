class_name GreyBoxLevel
extends Node3D
## Grey-box test level: two rooms joined by a corridor. Every wall, prop and pickup mesh is on
## render layer 2 ("unseen"), which the game camera skips (TopDownCamera), so only scanned dots show.
## Bakes its navigation mesh when it loads. While the F1 debug reveal is on the camera draws the
## unseen layer and this level tints its material dim grey (data/view.json reveal_color).

static var sensor_material: StandardMaterial3D = preload("res://assets/materials/sensor_black.tres")
const SPAWNS_NODE: String = "Spawns"

@onready var _nav_region: NavigationRegion3D = $NavigationRegion3D


func _ready() -> void:
	# Small level: a synchronous bake at load is fast and makes the map ready on the next physics frame.
	_nav_region.bake_navigation_mesh(false)
	Events.debug_reveal_changed.connect(_on_debug_reveal_changed)
	_on_debug_reveal_changed(GameState.debug_reveal)


func _exit_tree() -> void:
	# The material is shared; never leave it grey for the next scene.
	sensor_material.albedo_color = Color.BLACK


## World position of a Marker3D under Spawns/ (PlayerSpawn, DrifterSpawnCorridor, DrifterSpawnFar).
func get_spawn(spawn_name: String) -> Vector3:
	var marker := get_node_or_null(NodePath(SPAWNS_NODE + "/" + spawn_name)) as Node3D
	if marker == null:
		push_error("GreyBoxLevel: no spawn named %s" % spawn_name)
		return Vector3.ZERO
	return marker.global_position


func _on_debug_reveal_changed(enabled: bool) -> void:
	sensor_material.albedo_color = Data.color("view", "reveal_color") if enabled else Color.BLACK
