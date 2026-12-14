extends XenoTestScene
## Test: player movement, aim and the top-down camera.
## Play (F6): WASD or left stick to move, mouse or right stick to aim. The floor grid shows motion.

const MOVE_FRAMES: int = 60
const SETTLE_FRAMES: int = 30
const MIN_TRAVEL_M: float = 1.0
const TOLERANCE_M: float = 0.1

@onready var _player: Player = $Player
@onready var _camera: TopDownCamera = $Camera


func run_checks() -> void:
	await wait_physics_frames(SETTLE_FRAMES)
	var start: Vector3 = _player.global_position
	check(absf(start.y) < TOLERANCE_M, "player rests on the floor (y = %.3f)" % start.y)

	Input.action_press(&"move_right")
	await wait_physics_frames(MOVE_FRAMES)
	check(_player.velocity.length() <= _player.move_speed + TOLERANCE_M, "speed never exceeds move_speed")
	Input.action_release(&"move_right")
	var moved: Vector3 = _player.global_position - start
	check(moved.x > MIN_TRAVEL_M, "move_right moves the player along +X (%.2f m)" % moved.x)
	check(absf(moved.z) < TOLERANCE_M, "move_right does not drift on Z")
	await wait_physics_frames(SETTLE_FRAMES)
	var flat_speed: float = Vector2(_player.velocity.x, _player.velocity.z).length()
	check(flat_speed < TOLERANCE_M, "player stops after release (%.3f m/s)" % flat_speed)

	var before_up: float = _player.global_position.z
	Input.action_press(&"move_up")
	await wait_physics_frames(MOVE_FRAMES)
	Input.action_release(&"move_up")
	check(_player.global_position.z < before_up - MIN_TRAVEL_M, "move_up moves the player along -Z (screen up)")

	Input.action_press(&"aim_right", 1.0)
	await wait_physics_frames(SETTLE_FRAMES)
	Input.action_release(&"aim_right")
	check(_player.aim_direction.x > 0.9, "right stick aims along +X")

	await wait_physics_frames(SETTLE_FRAMES * 4)
	var to_camera: Vector3 = _camera.global_position - _player.global_position
	check(to_camera.y > 10.0 and to_camera.z > 0.0, "camera sits above and behind (+Z) the player")
	check(absf(to_camera.x) < 0.5, "camera follows the player on X (%.2f m off)" % to_camera.x)
	check(_camera.global_basis.z.y > 0.5, "camera looks steeply down")
