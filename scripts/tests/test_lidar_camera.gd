extends XenoTestScene
## Test: the fixed camera (view.json camera_mode "fixed"; the adaptive one is test_camera_adaptive).
## Aim look-ahead (capped), the zoom-out while the player's own pulse travels
## (not for silent scans), screen shake from Events.camera_shake_requested, physics interpolation.
## Play (F6): move the mouse towards a screen edge and the view leans that way; Space pulses and
## the view pulls back while the wave runs. WASD moves.

const SETTLE_FRAMES: int = 10
const LEAN_FRAMES: int = 180
const MAX_WAVE_FRAMES: int = 240
const TOLERANCE_M: float = 0.15
const ZOOM_EPSILON: float = 0.02
const SHAKE_STRENGTH: float = 1.0
const SHAKE_S: float = 0.4
const WEAK_SHAKE: float = 0.1

@onready var _level: GreyBoxLevel = $GreyBox01
@onready var _player: Player = $Player
@onready var _camera: TopDownCamera = $Camera
@onready var _cloud: PointCloud = $PointCloud


func setup() -> void:
	_player.global_position = _level.get_spawn("PlayerSpawn")


func run_checks() -> void:
	_camera.set_mode(TopDownCamera.Mode.FIXED)
	await wait_physics_frames(SETTLE_FRAMES)
	var max_lean: float = Data.num("view", "camera_lookahead_max_m")
	var zoom_mult: float = Data.num("view", "camera_pulse_zoom_mult")

	check(get_tree().physics_interpolation == Data.flag("view", "physics_interpolation"),
		"physics interpolation follows view.json physics_interpolation")
	check(_cloud.physics_interpolation_mode == Node.PHYSICS_INTERPOLATION_MODE_OFF,
		"the point cloud is never interpolated (points are written in place)")
	check(_camera.look_offset.length() < TOLERANCE_M, "no lean before any aim input (headless stays centred)")
	check(_camera.global_position.distance_to(_camera.goal_position()) < TOLERANCE_M, "the camera starts on its goal")

	# Look-ahead.
	_camera.set_look_override(Vector2.RIGHT)
	await wait_physics_frames(LEAN_FRAMES)
	check(absf(_camera.look_offset.x - max_lean) < TOLERANCE_M,
		"full aim right leans camera_lookahead_max_m right (%.2f m)" % _camera.look_offset.x)
	var cam_lean: float = _camera.global_position.x - _player.global_position.x
	check(absf(cam_lean - max_lean) < TOLERANCE_M * 2.0, "the camera itself moves with the lean (%.2f m)" % cam_lean)
	_camera.set_look_override(Vector2(3.0, 3.0))
	await wait_physics_frames(LEAN_FRAMES)
	check(_camera.look_offset.length() <= max_lean + TOLERANCE_M, "the lean is capped (%.2f m)" % _camera.look_offset.length())
	check(_camera.look_offset.z > 0.0, "aiming down the screen leans towards +Z")
	_camera.set_look_override(Vector2.ZERO, false)
	await wait_physics_frames(LEAN_FRAMES)
	check(_camera.look_offset.length() < TOLERANCE_M, "with no aim input the lean returns to centre")

	# Silent scans (the Floodlight) never zoom.
	_player.power_ups.floodlight.try_pulse()
	await wait_physics_frames(SETTLE_FRAMES)
	check(absf(_camera.zoom - 1.0) < ZOOM_EPSILON, "a silent scan does not pull the camera back")
	while _player.power_ups.floodlight.active:
		await get_tree().physics_frame

	# Pulse zoom.
	var emitter: PulseEmitter = _player.emitter
	check(emitter.try_pulse(), "the player's pulse fires")
	var peak: float = 1.0
	var frames: int = 0
	while emitter.active and frames < MAX_WAVE_FRAMES:
		await get_tree().physics_frame
		peak = maxf(peak, _camera.zoom)
		frames += 1
	check(peak > zoom_mult - ZOOM_EPSILON * 5.0, "the camera pulls back while the wave travels (peak %.2f of %.2f)" % [peak, zoom_mult])
	check(peak <= zoom_mult + ZOOM_EPSILON, "and never past camera_pulse_zoom_mult")
	var hold_frames: int = ceili(Data.num("view", "camera_pulse_zoom_hold_s") * Engine.physics_ticks_per_second)
	await wait_physics_frames(hold_frames + LEAN_FRAMES * 2)
	check(absf(_camera.zoom - 1.0) < ZOOM_EPSILON, "after the wave it returns to normal (%.3f)" % _camera.zoom)

	# Shake.
	var setting: float = TopDownCamera.read_shake_setting()
	Events.camera_shake_requested.emit(SHAKE_STRENGTH, SHAKE_S)
	check(is_equal_approx(_camera.shake_strength, SHAKE_STRENGTH * setting) or setting <= 0.0,
		"a shake request is scaled by the player's shake setting (%.2f)" % setting)
	await get_tree().process_frame
	await get_tree().process_frame
	var moved: bool = absf(_camera.h_offset) + absf(_camera.v_offset) > 0.0
	check(moved == (setting > 0.0), "the view shakes (unless the setting is 0)")
	var before: float = _camera.current_shake_strength()
	_camera.shake(WEAK_SHAKE, SHAKE_S * 2.0)
	check(is_equal_approx(_camera.current_shake_strength(), before) or setting <= 0.0, "a weaker shake does not cut a stronger one short")
	await wait_physics_frames(ceili(SHAKE_S * 2.0 * Engine.physics_ticks_per_second) + SETTLE_FRAMES)
	check(_camera.h_offset == 0.0 and _camera.v_offset == 0.0, "the shake ends and the view settles")
