extends XenoTestScene
## Test: camera smoothness above the physics rate. The camera follows its target in the physics
## step; with physics interpolation on (project.godot, view.json physics_interpolation) the scene
## tree draws both between physics frames, so at a render rate above the physics rate the camera
## still moves on every rendered frame, in even steps. With interpolation off it would stand still
## on every frame without a physics step. Here the physics rate is dropped to PHYSICS_HZ under a
## 60 fps render (tools/run_tests.sh --fixed-fps 60): two rendered frames to a physics frame, the
## same ratio as 60 Hz physics on a 120 Hz screen.
## Play (F6): a stand-in target glides east; the camera follows it.

const PHYSICS_HZ: int = 30
const SETTLE_FRAMES: int = 120
const MEASURE_FRAMES: int = 40
## The target glides at this speed (m/s) along +X.
const TARGET_SPEED: float = 4.0
## A rendered frame counts as moving if the camera moved at least this far.
const STILL_M: float = 0.0005
## Even steps: no rendered frame's step is more than this many times another's.
const MAX_STEP_RATIO: float = 1.6


## Moves at a constant speed in the physics step, like a walking player.
class Glider extends Node3D:
	var speed: float = 0.0

	func _physics_process(delta: float) -> void:
		position.x += speed * delta


@onready var _camera: TopDownCamera = $Camera

var _target: Glider
var _old_ticks: int = 0


func setup() -> void:
	_old_ticks = Engine.physics_ticks_per_second
	Engine.physics_ticks_per_second = PHYSICS_HZ
	_target = Glider.new()
	_target.name = "Target"
	_target.speed = TARGET_SPEED
	add_child(_target)
	_camera.target_path = _camera.get_path_to(_target)


func run_checks() -> void:
	await wait_physics_frames(SETTLE_FRAMES)
	check(get_tree().physics_interpolation, "physics interpolation is on (view.json physics_interpolation)")
	var smooth: Dictionary = await _measure()
	check(smooth["still"] == 0, "interpolation on: the camera moves on every rendered frame (%d of %d still)"
		% [smooth["still"], MEASURE_FRAMES])
	check(smooth["ratio"] <= MAX_STEP_RATIO, "interpolation on: its steps are even (largest %.2fx the smallest)" % smooth["ratio"])

	get_tree().physics_interpolation = false
	var stepped: Dictionary = await _measure()
	check(stepped["still"] >= MEASURE_FRAMES / 2 - 1,
		"interpolation off: the camera stands still on the frames with no physics step (%d of %d)" % [stepped["still"], MEASURE_FRAMES])
	get_tree().physics_interpolation = Data.flag("view", "physics_interpolation")
	Engine.physics_ticks_per_second = _old_ticks


## Camera movement per rendered frame, where it is drawn (the interpolated transform).
func _measure() -> Dictionary:
	await get_tree().process_frame
	var last: Vector3 = _camera.get_global_transform_interpolated().origin
	var still: int = 0
	var smallest: float = INF
	var largest: float = 0.0
	for _i: int in MEASURE_FRAMES:
		await get_tree().process_frame
		var now: Vector3 = _camera.get_global_transform_interpolated().origin
		var step: float = now.distance_to(last)
		last = now
		if step < STILL_M:
			still += 1
			continue
		smallest = minf(smallest, step)
		largest = maxf(largest, step)
	return {"still": still, "ratio": largest / smallest if smallest < INF else INF}
