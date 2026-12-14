extends XenoTestScene
## Test: the point renderer. Rings of points appear every second, cycling wall (pale green,
## darker with distance), enemy (red) and pickup (amber). Older rings dim and shrink, then vanish.
## Play (F6): just watch. Press P to swap between billboard quads and hardware points.

const DEMO_RING_INTERVAL_S: float = 1.0
const DEMO_RING_POINTS: int = 360
const DEMO_LIFETIME_S: float = 8.0
const DEMO_MIN_RADIUS_M: float = 3.0
const DEMO_MAX_RADIUS_M: float = 12.0
const DEMO_RADIUS_STEP_M: float = 1.5
const DEMO_HEIGHTS_M: Array[float] = [0.3, 0.9, 1.5]
const CAMERA_HEIGHT_M: float = 28.0
const CAMERA_BACK_M: float = 12.0
const WRAP_EXTRA: int = 500
const SHORT_LIFETIME_S: float = 0.5
const EXPIRE_FRAMES: int = 60

var _demo_timer: float = 0.0
var _demo_ring: int = 0

@onready var _cloud: PointCloud = $PointCloud
@onready var _camera: Camera3D = $Camera


func setup() -> void:
	_camera.position = Vector3(0.0, CAMERA_HEIGHT_M, CAMERA_BACK_M)
	_camera.look_at(Vector3.ZERO)


func _process(delta: float) -> void:
	if is_headless():
		return
	_demo_timer -= delta
	if _demo_timer <= 0.0:
		_demo_timer = DEMO_RING_INTERVAL_S
		_write_demo_ring()


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key != null and key.pressed and key.physical_keycode == KEY_P:
		_cloud.set_points_mode(not _cloud.points_mode)


func run_checks() -> void:
	var cap: int = _cloud.capacity
	check(_cloud.material_override is ShaderMaterial, "the point cloud draws with the point shader")
	check(_cloud.multimesh.instance_count == cap, "the MultiMesh holds exactly capacity instances")
	check(_cloud.multimesh.use_custom_data and not _cloud.multimesh.use_colors, "instances carry custom data, no colours")

	for i: int in cap + WRAP_EXTRA:
		_cloud.add_point(Vector3(i % 50, 1.0, 0.0), PointCloud.PointType.WALL, SHORT_LIFETIME_S)
	check(_cloud.total_written == cap + WRAP_EXTRA, "writes past capacity are accepted (the ring wraps)")
	check(_cloud.live_count() == cap, "live count never exceeds capacity")

	await wait_physics_frames(2)
	var now_value: Variant = (_cloud.material_override as ShaderMaterial).get_shader_parameter(&"now")
	check(now_value is float and (now_value as float) > 0.0, "the shader clock advances")

	await wait_physics_frames(EXPIRE_FRAMES)
	check(_cloud.live_count() == 0, "points expire after their lifetime (%d still live)" % _cloud.live_count())

	_cloud.set_points_mode(true)
	check(_cloud.multimesh.mesh is PointMesh, "points mode swaps in a PointMesh")
	_cloud.set_points_mode(false)
	check(_cloud.multimesh.mesh is QuadMesh, "quad mode swaps the QuadMesh back")
	check(DebugHud.group_digits(200000) == "200,000", "the HUD formats point counts")


func _write_demo_ring() -> void:
	var type: PointCloud.PointType = (_demo_ring % 3) as PointCloud.PointType
	var radius: float = DEMO_MIN_RADIUS_M + fmod(_demo_ring * DEMO_RADIUS_STEP_M, DEMO_MAX_RADIUS_M - DEMO_MIN_RADIUS_M)
	for i: int in DEMO_RING_POINTS:
		var angle: float = TAU * float(i) / float(DEMO_RING_POINTS)
		var height: float = DEMO_HEIGHTS_M[i % DEMO_HEIGHTS_M.size()]
		_cloud.add_point(Vector3(cos(angle) * radius, height, sin(angle) * radius), type, DEMO_LIFETIME_S)
	_demo_ring += 1
