class_name TopDownCamera
extends Camera3D
## Fixed steep top-down camera, like Dead Ops Arcade. It follows a target but never rotates,
## so screen up is always world -Z. Tuning: data/view.json (camera_*).
##
## Framing (docs/open-questions.md "Camera framing": the view is about 47 x 26 m, a pulse 60 m):
##   - Aim look-ahead: the camera leans towards where you aim, up to camera_lookahead_max_m. With
##     the mouse it leans by how far the cursor sits from the screen centre (not from the player,
##     which would feed back on itself as the camera moves); with the right stick, by the stick.
##     No lean until the first mouse move or stick push, so headless runs stay centred.
##   - Pulse zoom: while the target's own loud pulse is travelling, the camera pulls back to
##     camera_pulse_zoom_mult of its distance, holds a moment after the wave ends, then returns.
##   - Screen shake: Events.camera_shake_requested(strength, duration_s), scaled by the player's
##     "shake_strength" setting in user://settings.json (Agent 3's pause menu). Applied through
##     h_offset/v_offset in _process, so it never fights the follow or physics interpolation.
## Smoothness above 60 Hz: the camera moves in the physics step. With data/view.json
## physics_interpolation on, the scene tree interpolates every physics body and this camera between
## physics frames (see docs/agents/1-lidar.md), so on a screen faster than the physics rate it
## still moves every rendered frame, in even steps (test_lidar_camera_smoothing).
##
## It never draws render layer 2, "unseen": the black stand-in geometry (walls, props, pickups,
## enemy bodies) that only exists to be scanned. Drawn black, it would still cut holes in the floor
## grid and give its shape away. The F1 debug reveal draws it again.
##
## It adds the sensor HUD (scenes/ui/sensor_hud.tscn) when view.json sensor_hud_enabled is on: the
## rings, heading and edge arrows are drawn from this camera's point of view.

enum LookSource { NONE, MOUSE, STICK }

const DATA_FILE: String = "view"
## Render layer for geometry the player can only know about by scanning (project.godot "unseen").
const UNSEEN_RENDER_LAYER: int = 2
const UNSEEN_LAYER_BIT: int = 1 << (UNSEEN_RENDER_LAYER - 1)
## Player setting saved by the pause menu (docs/contracts.md, "Screen shake").
const SETTINGS_PATH: String = "user://settings.json"
const SHAKE_SETTING_KEY: String = "shake_strength"
## With no saved setting, shake at full strength.
const DEFAULT_SHAKE_SETTING: float = 1.0
## The second shake axis runs at this ratio of the first, so the motion never repeats as a line.
const SHAKE_AXIS_RATIO: float = 1.37
const SENSOR_HUD_SCENE: PackedScene = preload("res://scenes/ui/sensor_hud.tscn")

## Node to follow. Empty: the first node in the "player" group.
@export var target_path: NodePath

var follow_speed: float
## Current look-ahead offset on the ground plane, in metres.
var look_offset: Vector3 = Vector3.ZERO
## Current distance multiplier (1 = normal, camera_pulse_zoom_mult = fully pulled back).
var zoom: float = 1.0
## Seconds of shake left, its starting length and its strength (0..1, already scaled by the setting).
var shake_left: float = 0.0
var shake_duration: float = 0.0
var shake_strength: float = 0.0
var look_source: LookSource = LookSource.NONE
var sensor_hud: SensorHud

var _target: Node3D
var _offset: Vector3
var _look_max: float
var _look_mouse_full: float
var _look_speed: float
var _look_deadzone: float
var _zoom_mult: float
var _zoom_out_speed: float
var _zoom_back_speed: float
var _zoom_hold_s: float
var _zoom_hold_left: float = 0.0
var _shake_max_offset: float
var _shake_frequency: float
var _shake_clock: float = 0.0
## The pulse emitter whose wave is pulling the camera back, while its wave travels.
var _zooming_emitter: PulseEmitter
## Tests set a look input here instead of moving the mouse or stick.
var _look_override: Vector2 = Vector2.ZERO
var _has_look_override: bool = false


func _ready() -> void:
	var pitch: float = deg_to_rad(Data.num(DATA_FILE, "camera_pitch_deg"))
	var distance: float = Data.num(DATA_FILE, "camera_distance_m")
	_offset = Vector3(0.0, sin(pitch) * distance, cos(pitch) * distance)
	fov = Data.num(DATA_FILE, "camera_fov_deg")
	far = Data.num(DATA_FILE, "camera_far_m")
	follow_speed = Data.num(DATA_FILE, "camera_follow_speed")
	_look_max = Data.num(DATA_FILE, "camera_lookahead_max_m")
	_look_mouse_full = Data.num(DATA_FILE, "camera_lookahead_mouse_full_frac")
	_look_speed = Data.num(DATA_FILE, "camera_lookahead_speed")
	_look_deadzone = Data.num(DATA_FILE, "camera_lookahead_stick_deadzone")
	_zoom_mult = Data.num(DATA_FILE, "camera_pulse_zoom_mult")
	_zoom_out_speed = Data.num(DATA_FILE, "camera_pulse_zoom_out_speed")
	_zoom_back_speed = Data.num(DATA_FILE, "camera_pulse_zoom_back_speed")
	_zoom_hold_s = Data.num(DATA_FILE, "camera_pulse_zoom_hold_s")
	_shake_max_offset = Data.num(DATA_FILE, "camera_shake_max_offset_m")
	_shake_frequency = Data.num(DATA_FILE, "camera_shake_frequency_hz")
	if Data.flag(DATA_FILE, "physics_interpolation"):
		get_tree().physics_interpolation = true
	# Run after the player has moved this physics frame.
	process_physics_priority = 100
	basis = Basis.looking_at(-_offset, Vector3.UP)
	current = true
	Events.debug_reveal_changed.connect(_on_debug_reveal_changed)
	Events.pulse_emitted.connect(_on_pulse_emitted)
	Events.camera_shake_requested.connect(_on_camera_shake_requested)
	_on_debug_reveal_changed(GameState.debug_reveal)
	_find_target()
	_snap_to_target()
	if Data.flag(DATA_FILE, "sensor_hud_enabled"):
		sensor_hud = SENSOR_HUD_SCENE.instantiate() as SensorHud
		add_child(sensor_hud)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		look_source = LookSource.MOUSE
	elif event is InputEventJoypadMotion and _stick().length() > _look_deadzone:
		look_source = LookSource.STICK


func _physics_process(delta: float) -> void:
	if _target == null or not is_instance_valid(_target):
		_find_target()
		_snap_to_target()
		return
	_update_look(delta)
	_update_zoom(delta)
	global_position = global_position.lerp(goal_position(), 1.0 - exp(-follow_speed * delta))


func _process(delta: float) -> void:
	_update_shake(delta)


## Where the camera would sit with no smoothing: the target, plus the lean and the zoom.
func goal_position() -> Vector3:
	if _target == null or not is_instance_valid(_target):
		return global_position
	return _target.global_position + look_offset + _offset * zoom


## The node the camera follows (may be null).
func get_target() -> Node3D:
	return _target if _target != null and is_instance_valid(_target) else null


## Tests: pretend the look input (mouse offset from centre, or stick) is `value` (-1..1 a side).
func set_look_override(value: Vector2, enabled: bool = true) -> void:
	_look_override = value
	_has_look_override = enabled


## Starts a shake of `strength` (0..1) for `duration_s`, scaled by the player's setting. A weaker
## shake never cuts a stronger one short.
func shake(strength: float, duration_s: float) -> void:
	var scaled: float = clampf(strength, 0.0, 1.0) * read_shake_setting()
	if duration_s <= 0.0 or scaled <= 0.0:
		return
	if scaled < current_shake_strength():
		return
	shake_strength = scaled
	shake_duration = duration_s
	shake_left = duration_s


## Strength of the shake running now, after its fade (0 when none).
func current_shake_strength() -> float:
	if shake_left <= 0.0 or shake_duration <= 0.0:
		return 0.0
	return shake_strength * shake_left / shake_duration


## The player's shake setting (0..1) from user://settings.json; full strength if none is saved.
static func read_shake_setting() -> float:
	if not FileAccess.file_exists(SETTINGS_PATH):
		return DEFAULT_SHAKE_SETTING
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(SETTINGS_PATH))
	if parsed is Dictionary and (parsed as Dictionary).has(SHAKE_SETTING_KEY):
		var value: Variant = (parsed as Dictionary)[SHAKE_SETTING_KEY]
		if value is float or value is int:
			return clampf(float(value), 0.0, 1.0)
	return DEFAULT_SHAKE_SETTING


## The lean input: -1..1 on each axis, x = screen right, y = screen down (world +Z).
func look_input() -> Vector2:
	if _has_look_override:
		return _look_override.limit_length(1.0)
	match look_source:
		LookSource.MOUSE:
			var size: Vector2 = get_viewport().get_visible_rect().size
			if size.y <= 0.0 or _look_mouse_full <= 0.0:
				return Vector2.ZERO
			var from_centre: Vector2 = get_viewport().get_mouse_position() - size * 0.5
			return (from_centre / (size.y * 0.5 * _look_mouse_full)).limit_length(1.0)
		LookSource.STICK:
			var stick: Vector2 = _stick()
			return stick.limit_length(1.0) if stick.length() > _look_deadzone else Vector2.ZERO
	return Vector2.ZERO


func _stick() -> Vector2:
	return Input.get_vector(&"aim_left", &"aim_right", &"aim_up", &"aim_down")


func _update_look(delta: float) -> void:
	var input: Vector2 = look_input()
	var goal := Vector3(input.x, 0.0, input.y) * _look_max
	look_offset = look_offset.lerp(goal, 1.0 - exp(-_look_speed * delta))


func _update_zoom(delta: float) -> void:
	if _zooming_emitter != null:
		if not is_instance_valid(_zooming_emitter) or not _zooming_emitter.active:
			_zooming_emitter = null
		else:
			_zoom_hold_left = _zoom_hold_s
	_zoom_hold_left = maxf(_zoom_hold_left - delta, 0.0)
	var pulling_back: bool = _zooming_emitter != null or _zoom_hold_left > 0.0
	var goal: float = _zoom_mult if pulling_back else 1.0
	var speed: float = _zoom_out_speed if pulling_back else _zoom_back_speed
	zoom = lerpf(zoom, goal, 1.0 - exp(-speed * delta))


func _update_shake(delta: float) -> void:
	_shake_clock += delta
	if shake_left <= 0.0:
		h_offset = 0.0
		v_offset = 0.0
		return
	shake_left = maxf(shake_left - delta, 0.0)
	var fade: float = shake_left / shake_duration
	var amount: float = _shake_max_offset * shake_strength * fade * fade
	var phase: float = _shake_clock * _shake_frequency * TAU
	h_offset = sin(phase) * amount
	v_offset = sin(phase * SHAKE_AXIS_RATIO + PI * 0.5) * amount


func _snap_to_target() -> void:
	if _target == null:
		return
	global_position = goal_position()
	reset_physics_interpolation()


func _find_target() -> void:
	if not target_path.is_empty():
		_target = get_node_or_null(target_path) as Node3D
	if _target == null:
		_target = get_tree().get_first_node_in_group(Player.GROUP) as Node3D


func _on_pulse_emitted(_origin: Vector3, _noise_radius: float, source: Node) -> void:
	# Only the followed character's own pulse pulls the camera back (not decoys or other scanners).
	var emitter := source as PulseEmitter
	var target: Node3D = get_target()
	if emitter != null and target != null and target.is_ancestor_of(emitter):
		_zooming_emitter = emitter
		_zoom_hold_left = _zoom_hold_s


func _on_camera_shake_requested(strength: float, duration_s: float) -> void:
	shake(strength, duration_s)


func _on_debug_reveal_changed(enabled: bool) -> void:
	set_cull_mask_value(UNSEEN_RENDER_LAYER, enabled)
