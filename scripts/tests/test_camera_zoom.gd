extends XenoTestScene
## Test: the CAMERA ZOOM setting (data/settings.json defaults and ranges camera_zoom, PauseSettings,
## TopDownCamera.set_player_zoom). The default keeps the camera where it was built (view.json
## camera_adaptive_distance_m); a new setting moves the camera at once without resetting the mode;
## values past the ends are clamped; the fixed camera scales the same way. The ends are checked
## against the game's own rules: at the closest zoom the whole passive sweep ring
## (pulse.json passive_sweep_radius_m) still fits on screen above the player, and at the farthest the
## screen stays inside enemies.json spawn_min_distance_m, so enemies never spawn in view.
## Also the keyboard defaults Brian asked for (Dec 17, 2026): sprint on Shift, dodge on C, gamepad
## unchanged, and no other rebindable action on those keys.
## Play (F6): a stand-in target at the origin; the camera at the default zoom.

const TOLERANCE_M: float = 0.01
const SETTLE_FRAMES: int = 3
## Far past either end, to check the clamp.
const TOO_CLOSE: float = 5.0
const TOO_FAR: float = 0.1
const SPRINT_KEY: Key = KEY_SHIFT
const DODGE_KEY: Key = KEY_C
const SPRINT_PAD: JoyButton = JOY_BUTTON_LEFT_STICK
const DODGE_PAD: JoyButton = JOY_BUTTON_B
const SPRINT_ACTION: String = "sprint"
const DODGE_ACTION: String = "dodge"

@onready var _camera: TopDownCamera = $Camera

var _target: Node3D


func setup() -> void:
	_target = Node3D.new()
	_target.name = "Target"
	_target.add_to_group(Player.GROUP)
	add_child(_target)
	_camera.target_path = _camera.get_path_to(_target)


func run_checks() -> void:
	await wait_physics_frames(SETTLE_FRAMES)
	var ends: PackedFloat32Array = PauseSettings.range_of(PauseSettings.CAMERA_ZOOM_KEY)
	var nearest: float = ends[PauseSettings.RANGE_MAX]
	var farthest: float = ends[PauseSettings.RANGE_MIN]
	var built_m: float = Data.num("view", "camera_adaptive_distance_m")
	var defaults: Dictionary = PauseSettings.defaults()

	check(is_equal_approx(float(defaults[PauseSettings.CAMERA_ZOOM_KEY]), 1.0), "CAMERA ZOOM defaults to 100%")
	check(farthest < 1.0 and nearest > 1.0, "the default sits between the ends (%.2f .. %.2f)" % [farthest, nearest])
	_camera.set_mode(TopDownCamera.Mode.ADAPTIVE)
	check(absf(_camera.base_distance_m() - built_m) < TOLERANCE_M,
		"default zoom keeps the camera where it was (%.2f m)" % _camera.base_distance_m())

	# A new setting moves the camera at once, in the same mode.
	_apply_zoom(nearest)
	await wait_physics_frames(SETTLE_FRAMES)
	check(_camera.mode == TopDownCamera.Mode.ADAPTIVE, "zooming keeps the adaptive camera")
	check(absf(_camera.base_distance_m() - built_m / nearest) < TOLERANCE_M,
		"closest zoom: %.2f m" % _camera.base_distance_m())
	check(_sweep_fits(), "closest zoom still shows the whole passive sweep ring above the player (%.1f m)" % _view_extent().x)
	_apply_zoom(farthest)
	await wait_physics_frames(SETTLE_FRAMES)
	check(absf(_camera.base_distance_m() - built_m / farthest) < TOLERANCE_M,
		"farthest zoom: %.2f m" % _camera.base_distance_m())
	check(_inside_spawn_ring(), "farthest zoom keeps the screen inside the enemy spawn distance")

	# Past the ends: the saved value and the camera are both clamped.
	var clamped: Dictionary = PauseSettings.sanitize({PauseSettings.CAMERA_ZOOM_KEY: TOO_CLOSE})
	check(is_equal_approx(float(clamped[PauseSettings.CAMERA_ZOOM_KEY]), nearest), "a saved zoom too close loads as the closest end")
	clamped = PauseSettings.sanitize({PauseSettings.CAMERA_ZOOM_KEY: TOO_FAR})
	check(is_equal_approx(float(clamped[PauseSettings.CAMERA_ZOOM_KEY]), farthest), "a saved zoom too far loads as the farthest end")
	_camera.set_player_zoom(TOO_CLOSE)
	check(is_equal_approx(_camera.player_zoom, nearest), "the camera clamps a zoom past the closest end")
	_camera.set_player_zoom(TOO_FAR)
	check(is_equal_approx(_camera.player_zoom, farthest), "the camera clamps a zoom past the farthest end")

	# The fixed camera scales the same way, and switching modes keeps the zoom.
	_apply_zoom(nearest)
	_camera.set_mode(TopDownCamera.Mode.FIXED)
	check(absf(_camera.base_distance_m() - Data.num("view", "camera_distance_m") / nearest) < TOLERANCE_M,
		"the fixed camera zooms too (%.2f m)" % _camera.base_distance_m())
	_camera.set_mode(TopDownCamera.Mode.ADAPTIVE)
	_apply_zoom(1.0)
	await wait_physics_frames(SETTLE_FRAMES)
	check(absf(_camera.base_distance_m() - built_m) < TOLERANCE_M, "back to 100%, the camera is where it was built")
	_check_default_keys()


func _apply_zoom(value: float) -> void:
	var settings: Dictionary = Settings.current.duplicate(true)
	settings[PauseSettings.CAMERA_ZOOM_KEY] = value
	Settings.apply(settings)


## Puts the camera on its unzoomed, unleaned spot above the target (no pulse, room or zone zoom).
func _place_camera() -> void:
	_camera.global_position = _target.global_position + _camera.basis.z * _camera.base_distance_m()


## The ground the screen shows: [metres above the target (screen up), metres to the right edge].
func _view_extent() -> Vector2:
	_place_camera()
	var size: Vector2 = get_viewport().get_visible_rect().size
	var top: Variant = _camera.ground_point(Vector2(size.x * 0.5, 0.0), 0.0)
	var right: Variant = _camera.ground_point(Vector2(size.x, size.y * 0.5), 0.0)
	if top == null or right == null:
		return Vector2.ZERO
	var up_m: float = _target.global_position.z - (top as Vector3).z
	var right_m: float = ((right as Vector3) - _target.global_position).length()
	return Vector2(up_m, right_m)


func _sweep_fits() -> bool:
	return _view_extent().x >= Data.num("pulse", "passive_sweep_radius_m")


func _inside_spawn_ring() -> bool:
	var extent: Vector2 = _view_extent()
	var spawn_m: float = Data.num("enemies", "director.spawn_min_distance_m")
	return extent.x > 0.0 and extent.x <= spawn_m and extent.y <= spawn_m


func _check_default_keys() -> void:
	check(_key_of(SPRINT_ACTION) == SPRINT_KEY, "sprint is on Shift by default")
	check(_key_of(DODGE_ACTION) == DODGE_KEY, "dodge is on C by default")
	check(_pad_of(SPRINT_ACTION) == SPRINT_PAD, "sprint stays on L3 on the gamepad")
	check(_pad_of(DODGE_ACTION) == DODGE_PAD, "dodge stays on B on the gamepad")
	for action: String in InputBindings.actions():
		if action == SPRINT_ACTION or action == DODGE_ACTION:
			continue
		var key: Key = _key_of(action)
		check(key != SPRINT_KEY and key != DODGE_KEY, "%s doesn't share Shift or C" % action)


func _key_of(action: String) -> Key:
	for event: InputEvent in InputMap.action_get_events(action):
		if event is InputEventKey:
			return (event as InputEventKey).physical_keycode
	return KEY_NONE


func _pad_of(action: String) -> JoyButton:
	for event: InputEvent in InputMap.action_get_events(action):
		if event is InputEventJoypadButton:
			return (event as InputEventJoypadButton).button_index
	return JOY_BUTTON_INVALID
