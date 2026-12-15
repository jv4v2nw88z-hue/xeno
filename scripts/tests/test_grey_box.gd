extends XenoTestScene
## Test: the grey-box level. Walls block movement and rays, the doorway and corridor are open,
## the navigation mesh links both rooms, the camera never draws the unscanned geometry (so it can't
## cut holes in the floor grid), and F1 reveals it.
## The layer rule is also checked for every other scene under scenes/levels/ (kit pieces, rooms,
## floors): black meshes on render layer 2 only, level colliders on physics layer 1 only.
## Play (F6): only the floor grid shows, unbroken. Walk into walls with WASD; press F1 to see them.

const SETTLE_FRAMES: int = 10
const WALK_FRAMES: int = 240
const RAY_HEIGHT_M: float = 2.0
const RAY_LENGTH_M: float = 60.0
const ROOM_A_EAST_FACE_X: float = -0.2
const ROOM_B_EAST_FACE_X: float = 25.8
const ROOM_A_NORTH_FACE_Z: float = -5.8
const TOLERANCE_M: float = 0.05
const WORLD_MASK: int = 1
const LEVELS_DIR: String = "res://scenes/levels/"
const SCENE_EXT: String = ".tscn"
const NAV_REGION_NODE: String = "NavigationRegion3D"

@onready var _level: GreyBoxLevel = $GreyBox01
@onready var _player: Player = $Player
@onready var _camera: Camera3D = $Camera


func setup() -> void:
	_player.global_position = _level.get_spawn("PlayerSpawn")
	# The navigation region and map normally sync on worker threads, which under load can lag the
	# physics frames this test waits, so the path check below sometimes saw an empty map. Sync them
	# on the main thread instead and hand the region its baked mesh again, so the bake from
	# GreyBoxLevel._ready is in the map after the next physics frame, however busy the machine is.
	var region := _level.get_node(NAV_REGION_NODE) as NavigationRegion3D
	NavigationServer3D.region_set_use_async_iterations(region.get_rid(), false)
	NavigationServer3D.map_set_use_async_iterations(get_world_3d().navigation_map, false)
	NavigationServer3D.region_set_navigation_mesh(region.get_rid(), region.navigation_mesh)

func run_checks() -> void:
	await wait_physics_frames(SETTLE_FRAMES)
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var spawn: Vector3 = _level.get_spawn("PlayerSpawn")

	var from := Vector3(spawn.x, RAY_HEIGHT_M, -3.0)
	var hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.RIGHT * RAY_LENGTH_M, WORLD_MASK))
	check(not hit.is_empty() and absf((hit.position as Vector3).x - ROOM_A_EAST_FACE_X) < TOLERANCE_M,
		"a ray east from room A stops at room A's east wall")

	from = Vector3(spawn.x, RAY_HEIGHT_M, 0.0)
	hit = space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.RIGHT * RAY_LENGTH_M, WORLD_MASK))
	check(not hit.is_empty() and absf((hit.position as Vector3).x - ROOM_B_EAST_FACE_X) < TOLERANCE_M,
		"a ray through the doorway and corridor reaches room B's east wall")

	var map: RID = get_world_3d().navigation_map
	check(NavigationServer3D.map_get_iteration_id(map) > 0, "the navigation map has synced before the path check")
	var path: PackedVector3Array = NavigationServer3D.map_get_path(map, spawn, _level.get_spawn("DrifterSpawnFar"), true)
	check(path.size() > 2, "the navigation mesh links room A to room B (%d path points)" % path.size())

	Input.action_press(&"move_up")
	await wait_physics_frames(WALK_FRAMES)
	Input.action_release(&"move_up")
	var z: float = _player.global_position.z
	check(z > ROOM_A_NORTH_FACE_Z and z < ROOM_A_NORTH_FACE_Z + 1.0, "room A's north wall stops the player (z = %.2f)" % z)

	# The grid leak: every black stand-in mesh must be on the unseen render layer, and only there.
	var black: int = 0
	var leaking: PackedStringArray = PackedStringArray()
	for node: Node in _level.find_children("*", "MeshInstance3D", true, false):
		var mesh_node := node as MeshInstance3D
		if _uses_sensor_material(mesh_node):
			black += 1
			if mesh_node.layers != TopDownCamera.UNSEEN_LAYER_BIT:
				leaking.append(str(_level.get_path_to(mesh_node)))
	check(black > 0 and leaking.is_empty(),
		"all %d black meshes are on the unseen render layer only (not: %s)" % [black, ", ".join(leaking)])
	var scenes: PackedStringArray = _level_scenes(LEVELS_DIR)
	var broken := PackedStringArray()
	for scene_path: String in scenes:
		var root: Node = (load(scene_path) as PackedScene).instantiate()
		if not LevelRules.unseen_violations(root).is_empty() or not LevelRules.collider_violations(root).is_empty():
			broken.append(scene_path.trim_prefix(LEVELS_DIR))
		root.free()
	check(scenes.size() > 1 and broken.is_empty(),
		"all %d level scenes keep black meshes unseen and colliders on layer 1 (not: %s)" % [scenes.size(), ", ".join(broken)])
	var grid := _level.get_node("NavigationRegion3D/Floor/Grid") as MeshInstance3D
	check((grid.layers & TopDownCamera.UNSEEN_LAYER_BIT) == 0, "the floor grid stays on a seen layer")
	check((_camera.cull_mask & TopDownCamera.UNSEEN_LAYER_BIT) == 0, "the game camera does not draw the unseen layer")

	GameState.set_debug_reveal(true)
	check(GreyBoxLevel.sensor_material.albedo_color != Color.BLACK, "F1 reveal turns the grey box grey")
	check((_camera.cull_mask & TopDownCamera.UNSEEN_LAYER_BIT) != 0, "F1 reveal makes the camera draw the unseen layer")
	GameState.set_debug_reveal(false)
	check(GreyBoxLevel.sensor_material.albedo_color == Color.BLACK, "turning reveal off makes it black again")
	check((_camera.cull_mask & TopDownCamera.UNSEEN_LAYER_BIT) == 0, "turning reveal off hides the unseen layer again")


func _uses_sensor_material(mesh_node: MeshInstance3D) -> bool:
	if mesh_node.mesh == null:
		return false
	for surface: int in mesh_node.mesh.get_surface_count():
		if mesh_node.get_active_material(surface) == GreyBoxLevel.sensor_material:
			return true
	return false


## Every .tscn under dir, in subfolders too.
func _level_scenes(dir: String) -> PackedStringArray:
	var out := PackedStringArray()
	for file: String in DirAccess.get_files_at(dir):
		if file.ends_with(SCENE_EXT):
			out.append(dir + file)
	for sub: String in DirAccess.get_directories_at(dir):
		out.append_array(_level_scenes(dir + sub + "/"))
	return out
