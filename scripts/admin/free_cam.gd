class_name AdminFreeCam
extends Camera3D
## The admin menu's fly camera (docs/admin-menu.md): leaves the player where they are and lets the
## camera go anywhere. Hold the right mouse button to look, WASD to move, Q and E for down and up,
## Shift for fast, Alt for slow, the mouse wheel for speed. It runs on real time, so it still
## moves with time frozen or slowed, and it draws what the game camera draws (the same layers).
## Admin makes it (FREE CAMERA on) and frees it again (off).

const DATA_FILE: String = "admin"
const KEY: String = "free_cam."
const MOVE_ACTIONS: Array[StringName] = [&"move_left", &"move_right", &"move_up", &"move_down"]
const USEC_PER_S: float = 1000000.0
## A frame longer than this (a hitch, a breakpoint) moves the camera no further than this.
const MAX_STEP_S: float = 0.1

var speed_mps: float
var _look_deg_per_px: float
var _pitch_limit_deg: float
var _wheel_step: float
var _fast_mult: float
var _slow_mult: float
var _yaw: float = 0.0
var _pitch: float = 0.0
var _looking: bool = false
var _last_usec: int = 0
var _was_mouse_mode: Input.MouseMode = Input.MOUSE_MODE_VISIBLE


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	speed_mps = Data.num(DATA_FILE, KEY + "speed_mps")
	_look_deg_per_px = Data.num(DATA_FILE, KEY + "look_deg_per_px")
	_pitch_limit_deg = Data.num(DATA_FILE, KEY + "pitch_limit_deg")
	_wheel_step = Data.num(DATA_FILE, KEY + "wheel_speed_step")
	_fast_mult = Data.num(DATA_FILE, KEY + "fast_mult")
	_slow_mult = Data.num(DATA_FILE, KEY + "slow_mult")
	_last_usec = Time.get_ticks_usec()


## Takes over from `from`: same place, angle, lens and layers, lifted a little.
func start_from(from: Camera3D) -> void:
	global_transform = from.global_transform
	global_position += Vector3.UP * Data.num(DATA_FILE, KEY + "start_lift_m")
	fov = from.fov
	near = from.near
	far = from.far
	cull_mask = from.cull_mask
	environment = from.environment
	var euler: Vector3 = global_basis.get_euler()
	_pitch = rad_to_deg(euler.x)
	_yaw = rad_to_deg(euler.y)
	make_current()


func stop() -> void:
	if _looking:
		Input.mouse_mode = _was_mouse_mode
	queue_free()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.button_index == MOUSE_BUTTON_RIGHT:
			_set_looking(button.pressed)
		elif button.pressed and button.button_index == MOUSE_BUTTON_WHEEL_UP:
			speed_mps *= _wheel_step
		elif button.pressed and button.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			speed_mps /= _wheel_step
	elif event is InputEventMouseMotion and _looking:
		var motion := event as InputEventMouseMotion
		_yaw -= motion.relative.x * _look_deg_per_px
		_pitch = clampf(_pitch - motion.relative.y * _look_deg_per_px, -_pitch_limit_deg, _pitch_limit_deg)
		rotation_degrees = Vector3(_pitch, _yaw, 0.0)


func _set_looking(on: bool) -> void:
	if on == _looking:
		return
	_looking = on
	if on:
		_was_mouse_mode = Input.mouse_mode
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	else:
		Input.mouse_mode = _was_mouse_mode


func _process(_delta: float) -> void:
	# Real time, not game time: the camera flies while time is frozen.
	var now: int = Time.get_ticks_usec()
	var step: float = minf(float(now - _last_usec) / USEC_PER_S, MAX_STEP_S)
	_last_usec = now
	if AdminMenu.is_open():
		return
	global_position += move_vector() * step


## Where the keys held now move the camera, in metres per second.
func move_vector() -> Vector3:
	var input: Vector2 = Input.get_vector(MOVE_ACTIONS[0], MOVE_ACTIONS[1], MOVE_ACTIONS[2], MOVE_ACTIONS[3])
	var lift: float = 0.0
	if Input.is_physical_key_pressed(KEY_E):
		lift += 1.0
	if Input.is_physical_key_pressed(KEY_Q):
		lift -= 1.0
	var dir: Vector3 = global_basis * Vector3(input.x, 0.0, input.y) + Vector3.UP * lift
	if dir.length_squared() > 1.0:
		dir = dir.normalized()
	var mult: float = 1.0
	if Input.is_physical_key_pressed(KEY_SHIFT):
		mult = _fast_mult
	elif Input.is_physical_key_pressed(KEY_ALT):
		mult = _slow_mult
	return dir * speed_mps * mult
