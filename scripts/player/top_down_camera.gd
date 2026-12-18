class_name TopDownCamera
extends Camera3D
## Steep top-down camera, like Dead Ops Arcade. It follows a target but never rotates, so screen
## up is always world -Z. Tuning: data/view.json (camera_*). Two modes (view.json camera_mode,
## overridden by user://settings.json "camera_mode"):
##   - "adaptive" (default): the twin-stick action camera Brian asked for, framed like the Fab
##     "Defender" template's screenshots (docs/agents/camera-fab.md): close in (about 24 x 14 m on
##     the ground, camera_adaptive_distance_m with a wide camera_adaptive_fov_deg) at
##     camera_adaptive_pitch_deg, and with the mouse it leans towards the cursor's spot on the
##     ground (camera_aim_lean_frac of its offset from the screen centre), so the player and the
##     cursor sit either side of the middle, never letting the player past
##     camera_player_screen_max_frac of the half-screen. A critically damped follow (camera_smooth_time_s), a lead towards
##     where you walk (camera_move_lead_*) on top of the aim lean, a nudge that keeps scanned
##     (tagged) threats in frame (camera_threat_*), a zoom that pulls out for tagged threats, a boss
##     and open rooms and pushes in in corridors (camera_threat_zoom_*, camera_boss_*,
##     camera_space_*), and a kick and tiny shake on every shot (camera_fire_*) and kill
##     (camera_kill_*). Untagged enemies never move the camera: you only see what you scan.
##   - "fixed": the first camera, unchanged: camera_pitch_deg, camera_distance_m, camera_fov_deg,
##     exponential follow, aim lean and pulse zoom only (about 47 x 26 m).
##
## Framing (docs/open-questions.md "Camera framing"; a pulse is 60 m across):
##   - Aim look-ahead: the camera leans towards where you aim. In fixed mode, up to
##     camera_lookahead_max_m by how far the cursor sits from the screen centre; in adaptive mode,
##     by camera_aim_lean_frac of the cursor's ground offset from the screen centre's ground point.
##     Both measure from the screen centre, not from the player, which would feed back on itself
##     as the camera moves. With the right stick, by the stick (camera_lookahead_max_m fixed,
##     camera_adaptive_lookahead_max_m adaptive).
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
## Player zoom (both modes; the CAMERA ZOOM slider, user://settings.json "camera_zoom"): the mode's
## distance is divided by it, so 1 = as built, above 1 is closer. Its ends live in data/settings.json
## ranges.camera_zoom, so the camera can't be pushed in or out to a distance that breaks the game.
## Every other zoom (pulse, rooms, threats, zones, death cam) still multiplies on top.
##
## Camera zones (adaptive mode; CameraZones, data/view.json camera_zones): in a boss's room, a
## safe room, a corridor or a hand-placed CameraZone, that zone's profile takes over the zoom, aim
## lean, pitch and a lead along the corridor, blending in and out. Death (both modes; DeathCam,
## data/view.json death_cam): the game slows and the camera pushes in towards the killer.
##
## It never draws render layer 2, "unseen": the black stand-in geometry (walls, props, pickups,
## enemy bodies) that only exists to be scanned. Drawn black, it would still cut holes in the floor
## grid and give its shape away. The F1 debug reveal draws it again.
##
## It adds the sensor HUD (scenes/ui/sensor_hud.tscn) when view.json sensor_hud_enabled is on: the
## rings, heading and edge arrows are drawn from this camera's point of view.

enum LookSource { NONE, MOUSE, STICK }
enum Mode { ADAPTIVE, FIXED }

const DATA_FILE: String = "view"
## Render layer for geometry the player can only know about by scanning (project.godot "unseen").
const UNSEEN_RENDER_LAYER: int = 2
const UNSEEN_LAYER_BIT: int = 1 << (UNSEEN_RENDER_LAYER - 1)
## Player setting saved by the pause menu (docs/contracts.md, "Screen shake").
const SETTINGS_PATH: String = "user://settings.json"
const SHAKE_SETTING_KEY: String = "shake_strength"
const MODE_SETTING_KEY: String = "camera_mode"
const MODE_ADAPTIVE: String = "adaptive"
const MODE_FIXED: String = "fixed"
## Physics layer 1, "world": walls and props the space probe measures.
const WORLD_LAYER_BIT: int = 1
const ENEMY_GROUP: StringName = &"enemy"
const BOSS_GROUP: StringName = &"boss"
## Below this a firing kick counts as settled and is cleared to exactly zero.
const KICK_EPSILON_M: float = 0.001
## With no saved setting, shake at full strength.
const DEFAULT_SHAKE_SETTING: float = 1.0
## The second shake axis runs at this ratio of the first, so the motion never repeats as a line.
const SHAKE_AXIS_RATIO: float = 1.37
## Halvings used to shorten a lean that would push the target past the screen limit.
const SCREEN_CAP_STEPS: int = 12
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
var mode: Mode = Mode.ADAPTIVE
## Pulse part of the zoom (1 = none, camera_pulse_zoom_mult = fully pulled back), both modes.
var pulse_zoom: float = 1.0
## Adaptive part of the zoom: room size, tagged threats and a boss (1 in fixed mode).
var adaptive_zoom: float = 1.0
## Adaptive mode: lead towards where the target walks, on the ground plane.
var move_lead: Vector3 = Vector3.ZERO
## Adaptive mode: nudge towards the tagged threats near the target, on the ground plane.
var frame_offset: Vector3 = Vector3.ZERO
## Adaptive mode: how many tagged threats are near, whether a boss is, and how open the space is
## (mean free distance of the space probe in metres), from the last sense step.
var threats_near: int = 0
var boss_near: bool = false
var space_m: float = 0.0
## Screen-space recoil from the last shot (x = right, y = up), in metres; fades back to zero.
var kick: Vector2 = Vector2.ZERO
## Adaptive mode: camera zones (boss room, safe room, corridor, CameraZone nodes).
var zones: CameraZones
## The admin menu's camera override (Admin, set_admin_view): a fixed pitch and FOV (NAN = the
## game's own) and a distance multiplier (1 = the game's own).
var admin_pitch_deg: float = NAN
var admin_distance_mult: float = 1.0
var admin_fov_deg: float = NAN
## The slow-motion death camera (a child node).
var death_cam: DeathCam

var _target: Node3D
var _offset: Vector3
var _look_max: float
var _adaptive_look_max: float
var _aim_lean_frac: float
var _player_screen_max: float
var _fixed_shake_max_offset: float
var _adaptive_shake_max_offset: float
var _look_mouse_full: float
var _look_speed: float
var _look_deadzone: float
## The CAMERA setting this camera last followed ("adaptive" or "fixed").
var _mode_setting: String = ""
var _zoom_mult: float
var _zoom_out_speed: float
var _zoom_back_speed: float
var _zoom_hold_s: float
var _zoom_hold_left: float = 0.0
var _shake_max_offset: float
var _shake_frequency: float
var _shake_clock: float = 0.0
var _smooth_time: float
var _follow_velocity: Vector3 = Vector3.ZERO
var _move_lead_s: float
var _move_lead_max: float
var _move_lead_speed: float
var _lean_max: float
var _threat_radius: float
var _threat_tagged_only: bool
var _frame_weight: float
var _frame_max: float
var _frame_speed: float
var _threat_zoom_each: float
var _threat_zoom_max: float
var _boss_radius: float
var _boss_zoom: float
var _space_enabled: bool
var _space_probe_m: float
var _space_rays: int
var _space_height: float
var _space_tight_m: float
var _space_open_m: float
var _space_tight_zoom: float
var _space_open_zoom: float
var _sense_s: float
var _sense_left: float = 0.0
var _zoom_min: float
var _zoom_max: float
var _zoom_total_max: float
var _adaptive_out_speed: float
var _adaptive_in_speed: float
var _adaptive_zoom_goal: float = 1.0
var _frame_goal: Vector3 = Vector3.ZERO
var _fire_shake: float
var _fire_shake_s: float
var _fire_kick: float
var _kick_return_speed: float
var _kill_shake: float
var _kill_shake_s: float
var _kill_shake_radius: float
var _shake_h: float = 0.0
var _shake_v: float = 0.0
var _last_target_pos: Vector3 = Vector3.ZERO
var _has_last_target_pos: bool = false
## The gun whose shots kick the camera (the target's "gun", when it has one).
var _gun: Node
## The pulse emitter whose wave is pulling the camera back, while its wave travels.
var _zooming_emitter: PulseEmitter
## Tests set a look input here instead of moving the mouse or stick.
var _look_override: Vector2 = Vector2.ZERO
var _has_look_override: bool = false
## The mode's own pitch (degrees) and distance; zones may tilt the pitch.
var _base_pitch_deg: float = 0.0
var _distance_m: float = 0.0
var _pitch_now_deg: float = 0.0
## The mode's own distance before the player zoom.
var _mode_distance_m: float = 0.0
## The player's CAMERA ZOOM setting (1 = as built, above 1 = closer).
var player_zoom: float = 1.0


func _ready() -> void:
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
	_fixed_shake_max_offset = Data.num(DATA_FILE, "camera_shake_max_offset_m")
	_shake_max_offset = _fixed_shake_max_offset
	_shake_frequency = Data.num(DATA_FILE, "camera_shake_frequency_hz")
	_read_adaptive_tuning()
	zones = CameraZones.new()
	death_cam = DeathCam.new()
	death_cam.name = "DeathCam"
	add_child(death_cam)
	if Data.flag(DATA_FILE, "physics_interpolation"):
		get_tree().physics_interpolation = true
	# Run after the player has moved this physics frame.
	process_physics_priority = 100
	current = true
	Events.debug_reveal_changed.connect(_on_debug_reveal_changed)
	Events.pulse_emitted.connect(_on_pulse_emitted)
	Events.camera_shake_requested.connect(_on_camera_shake_requested)
	Events.enemy_killed.connect(_on_enemy_killed)
	_on_debug_reveal_changed(GameState.debug_reveal)
	_find_target()
	_mode_setting = Settings.text(PauseSettings.CAMERA_MODE_KEY)
	player_zoom = Settings.num(PauseSettings.CAMERA_ZOOM_KEY)
	set_mode(mode_from_setting(_mode_setting))
	Events.settings_applied.connect(_on_settings_applied)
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
	if _gun == null:
		_watch_gun()
	_update_look(delta)
	_update_zoom(delta)
	if mode == Mode.FIXED:
		zoom = pulse_zoom * death_cam.zoom_mult()
		global_position = global_position.lerp(goal_position(), 1.0 - exp(-follow_speed * delta))
		return
	_update_move_lead(delta)
	_sense_left -= delta
	if _sense_left <= 0.0:
		_sense_left = _sense_s
		_sense()
	frame_offset = frame_offset.lerp(_frame_goal, 1.0 - exp(-_frame_speed * delta))
	var zoom_speed: float = _adaptive_out_speed if _adaptive_zoom_goal > adaptive_zoom else _adaptive_in_speed
	adaptive_zoom = lerpf(adaptive_zoom, _adaptive_zoom_goal, 1.0 - exp(-zoom_speed * delta))
	zones.update(delta)
	_apply_pitch(zones.pitch_for(_base_pitch_deg))
	zoom = minf(zones.zoom_for(adaptive_zoom) * pulse_zoom, _zoom_total_max) * death_cam.zoom_mult()
	global_position = smooth_damp(global_position, goal_position(), delta)


func _process(delta: float) -> void:
	_update_shake(delta)
	_update_kick(delta)
	h_offset = _shake_h + kick.x
	v_offset = _shake_v + kick.y


## The settings menu changed: a new CAMERA choice switches the mode at once, and a new CAMERA ZOOM
## moves the camera in or out at once.
func _on_settings_applied() -> void:
	var setting: String = Settings.text(PauseSettings.CAMERA_MODE_KEY)
	var new_zoom: float = Settings.num(PauseSettings.CAMERA_ZOOM_KEY)
	if setting != _mode_setting:
		_mode_setting = setting
		player_zoom = new_zoom
		set_mode(mode_from_setting(setting))
	elif not is_equal_approx(new_zoom, player_zoom):
		set_player_zoom(new_zoom)


## Sets the player zoom (1 = as built, above 1 = closer), clamped to data/settings.json
## ranges.camera_zoom, and re-frames at once at the current pitch.
func set_player_zoom(value: float) -> void:
	var ends: PackedFloat32Array = PauseSettings.range_of(PauseSettings.CAMERA_ZOOM_KEY)
	player_zoom = clampf(value, ends[PauseSettings.RANGE_MIN], ends[PauseSettings.RANGE_MAX])
	_distance_m = _mode_distance_m / player_zoom
	var pitch_deg: float = _base_pitch_deg if is_nan(_pitch_now_deg) else _pitch_now_deg
	_pitch_now_deg = NAN
	_apply_pitch(pitch_deg)


## The admin menu's camera override: `pitch_deg` and `fov_deg` (NAN = the game's own) and the
## distance times `distance_mult`. Re-frames at once.
func set_admin_view(pitch_deg: float, distance_mult: float, fov_deg: float) -> void:
	admin_pitch_deg = pitch_deg
	admin_distance_mult = distance_mult
	admin_fov_deg = fov_deg
	var fov_key: String = "camera_fov_deg" if mode == Mode.FIXED else "camera_adaptive_fov_deg"
	fov = Data.num(DATA_FILE, fov_key) if is_nan(fov_deg) else fov_deg
	var pitch: float = _base_pitch_deg if is_nan(_pitch_now_deg) else _pitch_now_deg
	_pitch_now_deg = NAN
	_apply_pitch(pitch)


## The camera's distance from the target before the pulse, room and zone zooms: the mode's
## distance over the player zoom.
func base_distance_m() -> float:
	return _distance_m


## Switches between the adaptive and the fixed camera and snaps to the new framing.
func set_mode(new_mode: Mode) -> void:
	mode = new_mode
	var pitch_key: String = "camera_pitch_deg" if mode == Mode.FIXED else "camera_adaptive_pitch_deg"
	var distance_key: String = "camera_distance_m" if mode == Mode.FIXED else "camera_adaptive_distance_m"
	var fov_key: String = "camera_fov_deg" if mode == Mode.FIXED else "camera_adaptive_fov_deg"
	fov = Data.num(DATA_FILE, fov_key) if is_nan(admin_fov_deg) else admin_fov_deg
	_shake_max_offset = _fixed_shake_max_offset if mode == Mode.FIXED else _adaptive_shake_max_offset
	look_offset = Vector3.ZERO
	_base_pitch_deg = Data.num(DATA_FILE, pitch_key)
	_mode_distance_m = Data.num(DATA_FILE, distance_key)
	var ends: PackedFloat32Array = PauseSettings.range_of(PauseSettings.CAMERA_ZOOM_KEY)
	player_zoom = clampf(player_zoom, ends[PauseSettings.RANGE_MIN], ends[PauseSettings.RANGE_MAX])
	_distance_m = _mode_distance_m / player_zoom
	_pitch_now_deg = NAN
	_apply_pitch(_base_pitch_deg)
	move_lead = Vector3.ZERO
	frame_offset = Vector3.ZERO
	_frame_goal = Vector3.ZERO
	adaptive_zoom = 1.0
	_adaptive_zoom_goal = 1.0
	zoom = pulse_zoom
	_follow_velocity = Vector3.ZERO
	_has_last_target_pos = false
	_sense_left = 0.0
	zones = CameraZones.new()
	if mode == Mode.ADAPTIVE and _target != null:
		_sense()
		# A new mode snaps straight to its framing, zone included (no blend).
		zones.progress = 1.0
		adaptive_zoom = _adaptive_zoom_goal
		frame_offset = _frame_goal
		_apply_pitch(zones.pitch_for(_base_pitch_deg))
		zoom = minf(zones.zoom_for(adaptive_zoom) * pulse_zoom, _zoom_total_max)
	_snap_to_target()


## "adaptive" or "fixed" (anything else is adaptive).
static func mode_from_setting(value: String) -> Mode:
	return Mode.FIXED if value == MODE_FIXED else Mode.ADAPTIVE


## The player's camera mode from user://settings.json "camera_mode", else `fallback`.
static func read_mode_setting(fallback: String) -> String:
	if not FileAccess.file_exists(SETTINGS_PATH):
		return fallback
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(SETTINGS_PATH))
	if parsed is Dictionary and (parsed as Dictionary).get(MODE_SETTING_KEY) is String:
		return String((parsed as Dictionary)[MODE_SETTING_KEY])
	return fallback


## Critically damped follow (no overshoot, no jolt when the target starts or stops), reaching the
## goal in about camera_smooth_time_s.
func smooth_damp(current_pos: Vector3, goal: Vector3, delta: float) -> Vector3:
	if _smooth_time <= 0.0:
		_follow_velocity = Vector3.ZERO
		return goal
	var omega: float = 2.0 / _smooth_time
	var x: float = omega * delta
	var decay: float = 1.0 / (1.0 + x + 0.48 * x * x + 0.235 * x * x * x)
	var change: Vector3 = current_pos - goal
	var temp: Vector3 = (_follow_velocity + change * omega) * delta
	_follow_velocity = (_follow_velocity - temp * omega) * decay
	return goal + (change + temp) * decay


## The whole lean in adaptive mode (aim, walk and threat framing), capped at camera_lean_max_m and
## shortened until the target sits within camera_player_screen_max_frac of the half-screen from the
## centre on both axes. In fixed mode, the aim lean alone.
func total_lean() -> Vector3:
	var lean: Vector3
	if mode == Mode.FIXED:
		lean = look_offset
	else:
		var aim: Vector3 = look_offset * zones.lean_mult()
		var walk: Vector3 = aim + move_lead
		lean = cap_to_screen((walk + frame_offset + zones.lead(walk)).limit_length(_lean_max))
	if death_cam == null or death_cam.weight() <= 0.0:
		return lean
	return cap_to_screen(lean.lerp(death_cam.focus_offset(), death_cam.weight()))


## Tilts the camera to `pitch_deg` (degrees down from level) at the mode's distance.
func _apply_pitch(pitch_deg: float) -> void:
	if not is_nan(admin_pitch_deg):
		pitch_deg = admin_pitch_deg
	if is_equal_approx(pitch_deg, _pitch_now_deg):
		return
	_pitch_now_deg = pitch_deg
	var pitch: float = deg_to_rad(pitch_deg)
	var distance: float = _distance_m * admin_distance_mult
	_offset = Vector3(0.0, sin(pitch) * distance, cos(pitch) * distance)
	basis = Basis.looking_at(-_offset, Vector3.UP)


## Where the target would show with the camera leaned by `lean` at the current zoom, as a fraction
## of the half-screen from the centre (x right, y up; 1 = the screen edge). Pure maths on the camera
## basis and FOV, so it works for any lean, not just the current position.
func target_screen_frac(lean: Vector3) -> Vector2:
	var rel: Vector3 = basis.inverse() * (-lean - _offset * zoom)
	var depth: float = -rel.z
	if depth <= 0.0:
		return Vector2(INF, INF)
	var half_v: float = tan(deg_to_rad(fov) * 0.5)
	var size: Vector2 = get_viewport().get_visible_rect().size if is_inside_tree() else Vector2.ZERO
	var aspect: float = size.x / size.y if size.y > 0.0 else 1.0
	return Vector2(rel.x / depth / (half_v * aspect), rel.y / depth / half_v)


## `lean` shortened (same direction) until the target stays within camera_player_screen_max_frac.
func cap_to_screen(lean: Vector3) -> Vector3:
	if _player_screen_max <= 0.0 or _fits_screen(lean):
		return lean
	var lo: float = 0.0
	var hi: float = 1.0
	for i: int in SCREEN_CAP_STEPS:
		var mid: float = (lo + hi) * 0.5
		if _fits_screen(lean * mid):
			lo = mid
		else:
			hi = mid
	return lean * lo


func _fits_screen(lean: Vector3) -> bool:
	var frac: Vector2 = target_screen_frac(lean)
	return absf(frac.x) <= _player_screen_max and absf(frac.y) <= _player_screen_max


## Where the camera would sit with no smoothing: the target, plus the lean and the zoom.
func goal_position() -> Vector3:
	if _target == null or not is_instance_valid(_target):
		return global_position
	return _target.global_position + total_lean() + _offset * zoom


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
	var goal: Vector3
	if mode == Mode.ADAPTIVE and not _has_look_override and look_source == LookSource.MOUSE:
		goal = mouse_aim_lean()
	else:
		var input: Vector2 = look_input()
		var max_m: float = _look_max if mode == Mode.FIXED else _adaptive_look_max
		goal = Vector3(input.x, 0.0, input.y) * max_m
	look_offset = look_offset.lerp(goal, 1.0 - exp(-_look_speed * delta))


## Adaptive mode, mouse: camera_aim_lean_frac of the cursor's spot on the ground (at the target's
## height) less the screen centre's spot. Both rays come from the same camera, so the result does
## not change as the camera moves and cannot feed back on itself.
func mouse_aim_lean() -> Vector3:
	return aim_lean_at(get_viewport().get_mouse_position())


## The adaptive aim lean for a cursor at `screen_pos` (see mouse_aim_lean).
func aim_lean_at(screen_pos: Vector2) -> Vector3:
	var size: Vector2 = get_viewport().get_visible_rect().size
	if size.y <= 0.0 or _target == null or not is_instance_valid(_target):
		return Vector3.ZERO
	var height: float = _target.global_position.y
	var at_mouse: Variant = ground_point(screen_pos, height)
	var at_centre: Variant = ground_point(size * 0.5, height)
	if at_mouse == null or at_centre == null:
		return Vector3.ZERO
	var offset: Vector3 = (at_mouse as Vector3) - (at_centre as Vector3)
	offset.y = 0.0
	return offset * _aim_lean_frac


## The point where the view ray through `screen_pos` meets the level plane at `height`, or null.
func ground_point(screen_pos: Vector2, height: float) -> Variant:
	var plane := Plane(Vector3.UP, height)
	return plane.intersects_ray(project_ray_origin(screen_pos), project_ray_normal(screen_pos))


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
	pulse_zoom = lerpf(pulse_zoom, goal, 1.0 - exp(-speed * delta))
	if mode == Mode.FIXED:
		zoom = pulse_zoom


## Lead towards where the target walks, from how far it moved this physics frame.
func _update_move_lead(delta: float) -> void:
	var pos: Vector3 = _target.global_position
	var velocity := Vector3.ZERO
	if _has_last_target_pos and delta > 0.0:
		velocity = (pos - _last_target_pos) / delta
		velocity.y = 0.0
	_last_target_pos = pos
	_has_last_target_pos = true
	var goal: Vector3 = (velocity * _move_lead_s).limit_length(_move_lead_max)
	move_lead = move_lead.lerp(goal, 1.0 - exp(-_move_lead_speed * delta))


## Looks around the target a few times a second: tagged threats and a boss near it (framing and
## zoom out), and how open the space is (zoom out in big rooms, in in corridors).
func _sense() -> void:
	var centre: Vector3 = _target.global_position
	var flat_centre := Vector2(centre.x, centre.z)
	threats_near = 0
	var sum := Vector2.ZERO
	for node: Node in get_tree().get_nodes_in_group(ENEMY_GROUP):
		var enemy := node as Node3D
		if enemy == null or not is_instance_valid(enemy) or enemy.is_in_group(BOSS_GROUP):
			continue
		if _threat_tagged_only and not is_seen(enemy):
			continue
		var flat := Vector2(enemy.global_position.x, enemy.global_position.z) - flat_centre
		if flat.length() > _threat_radius:
			continue
		threats_near += 1
		sum += flat
	boss_near = false
	for node: Node in get_tree().get_nodes_in_group(BOSS_GROUP):
		var boss := node as Node3D
		if boss == null or not is_instance_valid(boss):
			continue
		var flat := Vector2(boss.global_position.x, boss.global_position.z) - flat_centre
		if flat.length() <= _boss_radius:
			boss_near = true
			sum += flat
			threats_near += 1
	var frame := Vector2.ZERO
	if threats_near > 0:
		frame = (sum / float(threats_near) * _frame_weight).limit_length(_frame_max)
	_frame_goal = Vector3(frame.x, 0.0, frame.y)
	var goal: float = space_zoom(_probe_space(centre)) if _space_enabled else 1.0
	goal += minf(float(threats_near) * _threat_zoom_each, _threat_zoom_max)
	if boss_near:
		goal += _boss_zoom
	_adaptive_zoom_goal = clampf(goal, _zoom_min, _zoom_max)
	zones.set_zone(zones.pick(get_tree(), centre))


## Zoom for a mean free distance `free_m` around the target: camera_space_tight_zoom at
## camera_space_tight_m or less, camera_space_open_zoom at camera_space_open_m or more.
func space_zoom(free_m: float) -> float:
	if _space_open_m <= _space_tight_m:
		return 1.0
	var t: float = clampf((free_m - _space_tight_m) / (_space_open_m - _space_tight_m), 0.0, 1.0)
	return lerpf(_space_tight_zoom, _space_open_zoom, t)


## A scanned enemy: its PulseTag shows it (enemies without one always count).
static func is_seen(enemy: Node) -> bool:
	var tag: Variant = enemy.get("tag")
	if tag is Object and is_instance_valid(tag) and (tag as Object).has_method("is_tagged"):
		return bool((tag as Object).call("is_tagged"))
	return true


## Mean free distance around `centre`: camera_space_probe_rays level rays on the world layer.
func _probe_space(centre: Vector3) -> float:
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	if space == null or _space_rays <= 0:
		space_m = _space_probe_m
		return space_m
	var from: Vector3 = centre + Vector3.UP * _space_height
	var exclude: Array[RID] = []
	if _target is CollisionObject3D:
		exclude.append((_target as CollisionObject3D).get_rid())
	var total: float = 0.0
	for i: int in _space_rays:
		var angle: float = TAU * float(i) / float(_space_rays)
		var dir := Vector3(cos(angle), 0.0, sin(angle))
		var query := PhysicsRayQueryParameters3D.create(from, from + dir * _space_probe_m, WORLD_LAYER_BIT, exclude)
		var hit: Dictionary = space.intersect_ray(query)
		total += from.distance_to(hit["position"]) if not hit.is_empty() else _space_probe_m
	space_m = total / float(_space_rays)
	return space_m


func _update_kick(delta: float) -> void:
	if kick == Vector2.ZERO:
		return
	kick = kick.lerp(Vector2.ZERO, 1.0 - exp(-_kick_return_speed * delta))
	if kick.length() < KICK_EPSILON_M:
		kick = Vector2.ZERO


## A shot from `from` towards `to`: the view kicks back against the shot and shakes a touch.
func kick_from_shot(from: Vector3, to: Vector3) -> void:
	if mode == Mode.FIXED:
		return
	var dir := Vector2(to.x - from.x, to.z - from.z)
	if dir.length() <= 0.0:
		return
	dir = dir.normalized()
	var setting: float = read_shake_setting()
	# Screen right is world +X, screen up is world -Z: against the shot is (-x, +z) on screen.
	kick = Vector2(-dir.x, dir.y) * _fire_kick * setting
	shake(_fire_shake, _fire_shake_s)


func _read_adaptive_tuning() -> void:
	_smooth_time = Data.num(DATA_FILE, "camera_smooth_time_s")
	_adaptive_look_max = Data.num(DATA_FILE, "camera_adaptive_lookahead_max_m")
	_aim_lean_frac = Data.num(DATA_FILE, "camera_aim_lean_frac")
	_player_screen_max = Data.num(DATA_FILE, "camera_player_screen_max_frac")
	_adaptive_shake_max_offset = Data.num(DATA_FILE, "camera_adaptive_shake_max_offset_m")
	_move_lead_s = Data.num(DATA_FILE, "camera_move_lead_s")
	_move_lead_max = Data.num(DATA_FILE, "camera_move_lead_max_m")
	_move_lead_speed = Data.num(DATA_FILE, "camera_move_lead_speed")
	_lean_max = Data.num(DATA_FILE, "camera_lean_max_m")
	_threat_radius = Data.num(DATA_FILE, "camera_threat_radius_m")
	_threat_tagged_only = Data.flag(DATA_FILE, "camera_threat_tagged_only")
	_frame_weight = Data.num(DATA_FILE, "camera_threat_frame_weight")
	_frame_max = Data.num(DATA_FILE, "camera_threat_frame_max_m")
	_frame_speed = Data.num(DATA_FILE, "camera_threat_frame_speed")
	_threat_zoom_each = Data.num(DATA_FILE, "camera_threat_zoom_per_enemy")
	_threat_zoom_max = Data.num(DATA_FILE, "camera_threat_zoom_max")
	_boss_radius = Data.num(DATA_FILE, "camera_boss_radius_m")
	_boss_zoom = Data.num(DATA_FILE, "camera_boss_zoom")
	_space_enabled = Data.flag(DATA_FILE, "camera_space_zoom_enabled")
	_space_probe_m = Data.num(DATA_FILE, "camera_space_probe_m")
	_space_rays = Data.integer(DATA_FILE, "camera_space_probe_rays")
	_space_height = Data.num(DATA_FILE, "camera_space_probe_height_m")
	_space_tight_m = Data.num(DATA_FILE, "camera_space_tight_m")
	_space_open_m = Data.num(DATA_FILE, "camera_space_open_m")
	_space_tight_zoom = Data.num(DATA_FILE, "camera_space_tight_zoom")
	_space_open_zoom = Data.num(DATA_FILE, "camera_space_open_zoom")
	_sense_s = Data.num(DATA_FILE, "camera_sense_s")
	_zoom_min = Data.num(DATA_FILE, "camera_zoom_min")
	_zoom_max = Data.num(DATA_FILE, "camera_zoom_max")
	_zoom_total_max = Data.num(DATA_FILE, "camera_zoom_total_max")
	_adaptive_out_speed = Data.num(DATA_FILE, "camera_zoom_out_speed")
	_adaptive_in_speed = Data.num(DATA_FILE, "camera_zoom_in_speed")
	_fire_shake = Data.num(DATA_FILE, "camera_fire_shake_strength")
	_fire_shake_s = Data.num(DATA_FILE, "camera_fire_shake_s")
	_fire_kick = Data.num(DATA_FILE, "camera_fire_kick_m")
	_kick_return_speed = Data.num(DATA_FILE, "camera_fire_kick_return_speed")
	_kill_shake = Data.num(DATA_FILE, "camera_kill_shake_strength")
	_kill_shake_s = Data.num(DATA_FILE, "camera_kill_shake_s")
	_kill_shake_radius = Data.num(DATA_FILE, "camera_kill_shake_radius_m")


func _update_shake(delta: float) -> void:
	_shake_clock += delta
	if shake_left <= 0.0:
		_shake_h = 0.0
		_shake_v = 0.0
		return
	shake_left = maxf(shake_left - delta, 0.0)
	var fade: float = shake_left / shake_duration
	var amount: float = _shake_max_offset * shake_strength * fade * fade
	var phase: float = _shake_clock * _shake_frequency * TAU
	_shake_h = sin(phase) * amount
	_shake_v = sin(phase * SHAKE_AXIS_RATIO + PI * 0.5) * amount


func _snap_to_target() -> void:
	if _target == null:
		return
	global_position = goal_position()
	_follow_velocity = Vector3.ZERO
	reset_physics_interpolation()


func _find_target() -> void:
	if not target_path.is_empty():
		_target = get_node_or_null(target_path) as Node3D
	if _target == null:
		_target = get_tree().get_first_node_in_group(Player.GROUP) as Node3D
	_has_last_target_pos = false
	_watch_gun()


## Kicks on the target's shots: a child "gun" with a shot_fired(from, to, hit_enemy) signal.
func _watch_gun() -> void:
	var gun: Node = null
	if _target != null and is_instance_valid(_target):
		var found: Variant = _target.get("gun")
		if found is Node and is_instance_valid(found) and (found as Node).has_signal(&"shot_fired"):
			gun = found as Node
	if gun == _gun:
		return
	if _gun != null and is_instance_valid(_gun) and _gun.is_connected(&"shot_fired", _on_shot_fired):
		_gun.disconnect(&"shot_fired", _on_shot_fired)
	_gun = gun
	if _gun != null:
		_gun.connect(&"shot_fired", _on_shot_fired)


func _on_shot_fired(from: Vector3, to: Vector3, _hit_enemy: bool) -> void:
	kick_from_shot(from, to)


func _on_enemy_killed(_enemy: Node, at: Vector3) -> void:
	var target: Node3D = get_target()
	if mode == Mode.FIXED or target == null:
		return
	if Vector2(at.x - target.global_position.x, at.z - target.global_position.z).length() <= _kill_shake_radius:
		shake(_kill_shake, _kill_shake_s)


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
