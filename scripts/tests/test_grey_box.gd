extends XenoTestScene
## Test: the grey-box level. Walls block movement and rays, the doorway and corridor are open,
## the navigation mesh links both rooms, and F1 reveals the geometry.
## Play (F6): everything is black except the floor grid. Walk into walls with WASD; press F1 to see them.

const SETTLE_FRAMES: int = 10
const WALK_FRAMES: int = 240
const RAY_HEIGHT_M: float = 2.0
const RAY_LENGTH_M: float = 60.0
const ROOM_A_EAST_FACE_X: float = -0.2
const ROOM_B_EAST_FACE_X: float = 25.8
const ROOM_A_NORTH_FACE_Z: float = -5.8
const TOLERANCE_M: float = 0.05
const WORLD_MASK: int = 1

@onready var _level: GreyBoxLevel = $GreyBox01
@onready var _player: Player = $Player


func setup() -> void:
	_player.global_position = _level.get_spawn("PlayerSpawn")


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
	var path: PackedVector3Array = NavigationServer3D.map_get_path(map, spawn, _level.get_spawn("DrifterSpawnFar"), true)
	check(path.size() > 2, "the navigation mesh links room A to room B (%d path points)" % path.size())

	Input.action_press(&"move_up")
	await wait_physics_frames(WALK_FRAMES)
	Input.action_release(&"move_up")
	var z: float = _player.global_position.z
	check(z > ROOM_A_NORTH_FACE_Z and z < ROOM_A_NORTH_FACE_Z + 1.0, "room A's north wall stops the player (z = %.2f)" % z)

	GameState.set_debug_reveal(true)
	check(GreyBoxLevel.SENSOR_MATERIAL.albedo_color != Color.BLACK, "F1 reveal turns the grey box grey")
	GameState.set_debug_reveal(false)
	check(GreyBoxLevel.SENSOR_MATERIAL.albedo_color == Color.BLACK, "turning reveal off makes it black again")
