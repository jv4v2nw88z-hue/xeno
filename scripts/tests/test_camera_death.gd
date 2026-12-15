extends XenoTestScene
## Test: the slow-motion death camera (data/view.json death_cam; DeathCam under TopDownCamera). A
## stand-in target is hurt from one side and dies. Checks: the game slows to time_scale, the camera
## pushes in to `zoom` and slides towards the killer, it all lasts duration_s of real time, then the
## game runs at full speed, the framing holds and Events.death_cam_ended fires once; a key press
## skips it; a killer too far away gives no slide; switched off, nothing happens.
## Play (F6): press K to die from a random side.

const KILLER_OFFSET := Vector3(6.0, 0.0, 0.0)
const SETTLE_FRAMES: int = 60
const SPARE_FRAMES: int = 3
const EPSILON: float = 0.01
const TIME_TOLERANCE_S: float = 0.35
## Upper bound on frames to wait for the death cam to end.
const MAX_WAIT_FRAMES: int = 2000
const FAR_KILLER_EXTRA_M: float = 5.0
const SANDBOX_DIE_KEY: Key = KEY_K


class FakeTarget extends Node3D:
	pass


@onready var _camera: TopDownCamera = $Camera

var _target: FakeTarget
var _ended: int = 0


func setup() -> void:
	_target = FakeTarget.new()
	_target.name = "Target"
	_target.add_to_group(Player.GROUP)
	add_child(_target)
	_camera.target_path = _camera.get_path_to(_target)
	Events.death_cam_ended.connect(func() -> void: _ended += 1)


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if is_headless() or key == null or not key.pressed or key.echo or key.physical_keycode != SANDBOX_DIE_KEY:
		return
	_camera.death_cam.reset()
	var angle: float = randf() * TAU
	_die_from(Vector3(cos(angle), 0.0, sin(angle)) * KILLER_OFFSET.length())


func run_checks() -> void:
	await wait_physics_frames(SETTLE_FRAMES)
	var cam: DeathCam = _camera.death_cam
	var time_scale: float = Data.num("view", "death_cam.time_scale")
	var duration: float = Data.num("view", "death_cam.duration_s")
	var zoom: float = Data.num("view", "death_cam.zoom")
	var focus: float = Data.num("view", "death_cam.focus_frac")
	check(cam != null and cam.enabled and not cam.running, "the camera has a death cam, idle while alive")

	_die_from(KILLER_OFFSET)
	await get_tree().process_frame
	check(cam.running and is_equal_approx(Engine.time_scale, time_scale), "on death the game slows to %.2f" % Engine.time_scale)
	check(cam.has_killer and cam.focus_offset().is_equal_approx(KILLER_OFFSET * focus), "it slides towards the killer")
	var frames: int = 0
	var game_s: float = 0.0
	var real_s: float = 0.0
	while cam.running and frames < MAX_WAIT_FRAMES:
		await get_tree().process_frame
		frames += 1
		var step: float = get_process_delta_time()
		game_s += step
		real_s += step / maxf(Engine.time_scale, time_scale) if cam.running else step
	check(not cam.running and cam.finished, "then it ends")
	check(absf(real_s - duration) < TIME_TOLERANCE_S, "after duration_s of real time (%.2f s)" % real_s)
	check(absf(game_s - duration * time_scale) < TIME_TOLERANCE_S * time_scale,
		"while only duration_s x time_scale of game time passes (%.2f s)" % game_s)
	check(is_equal_approx(Engine.time_scale, 1.0), "the game runs at full speed again")
	check(_ended == 1, "Events.death_cam_ended fires once")
	await wait_physics_frames(SETTLE_FRAMES)
	var unpushed: float = minf(_camera.adaptive_zoom * _camera.pulse_zoom, Data.num("view", "camera_zoom_total_max"))
	check(absf(_camera.zoom - unpushed * zoom) < EPSILON, "the camera holds pushed in to %.2f of its distance (%.3f)" % [zoom, _camera.zoom / unpushed])
	check(_camera.total_lean().x > 0.0, "and leaned towards the killer")

	# Any key skips it.
	cam.reset()
	_die_from(KILLER_OFFSET)
	await get_tree().process_frame
	var press := InputEventKey.new()
	press.physical_keycode = KEY_SPACE
	press.keycode = KEY_SPACE
	press.pressed = true
	Input.parse_input_event(press)
	await wait_physics_frames(SPARE_FRAMES)
	check(not cam.running and cam.finished and is_equal_approx(Engine.time_scale, 1.0), "a key press skips to the end")
	check(is_equal_approx(cam.weight(), 1.0) and _ended == 2, "keeping the pushed-in framing")
	var release := InputEventKey.new()
	release.physical_keycode = KEY_SPACE
	release.keycode = KEY_SPACE
	Input.parse_input_event(release)

	# A killer too far away: push in, but no slide.
	cam.reset()
	var far: float = Data.num("view", "death_cam.killer_max_m") + FAR_KILLER_EXTRA_M
	_die_from(Vector3(far, 0.0, 0.0))
	await get_tree().process_frame
	check(cam.running and not cam.has_killer and cam.focus_offset() == Vector3.ZERO, "a killer past killer_max_m gives no slide")
	cam.skip()

	# Switched off: nothing.
	cam.reset()
	cam.enabled = false
	_die_from(KILLER_OFFSET)
	await get_tree().process_frame
	check(not cam.running and is_equal_approx(Engine.time_scale, 1.0) and is_equal_approx(cam.weight(), 0.0),
		"death_cam_enabled off: no slow motion, no push in")
	cam.enabled = true
	cam.reset()


func _die_from(offset: Vector3) -> void:
	var at: Vector3 = _target.global_position
	Events.player_damaged.emit(10.0, 0.0, at + offset)
	Events.player_died.emit(at)
