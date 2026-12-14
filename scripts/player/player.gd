class_name Player
extends CharacterBody3D
## Capsule stand-in for WARDEN-7. Twin-stick: move with WASD or the left stick on the XZ plane,
## aim with the mouse (a ray onto the ground plane) or the right stick. The Pivot child turns to
## face the aim; the body itself never rotates, so movement stays screen-relative.
## "pulse" fires the PulseEmitter child, holding "fire" shoots the Gun (Pivot/Weapon, the
## character's starting weapon), "toggle_sweep" turns the PassiveSweep child on and off.
## Tuning: data/characters.json, keyed by character_id.

const GROUP: StringName = &"player"
const DATA_FILE: String = "characters"
const MIN_AIM_DISTANCE_M: float = 0.1
const AUDIO_FILE: String = "audio"

@export var character_id: String = "warden_7"

var move_speed: float
var acceleration: float
var deceleration: float
var turn_speed_rad: float
var aim_height: float
var aim_stick_deadzone: float

## Unit vector on the XZ plane the character is aiming along.
var aim_direction: Vector3 = Vector3.FORWARD

var _using_stick: bool = false
var _gravity: float

@onready var _pivot: Node3D = $Pivot
@onready var emitter: PulseEmitter = $PulseEmitter
@onready var sweep: PassiveSweep = $PassiveSweep
@onready var gun: Gun = $Pivot/Weapon
var ears: AudioListener3D


func _ready() -> void:
	add_to_group(GROUP)
	move_speed = Data.num(DATA_FILE, character_id + ".move_speed_mps")
	acceleration = Data.num(DATA_FILE, character_id + ".acceleration_mps2")
	deceleration = Data.num(DATA_FILE, character_id + ".deceleration_mps2")
	turn_speed_rad = deg_to_rad(Data.num(DATA_FILE, character_id + ".turn_speed_deg_s"))
	aim_height = Data.num(DATA_FILE, character_id + ".aim_height_m")
	aim_stick_deadzone = Data.num(DATA_FILE, character_id + ".aim_stick_deadzone")
	gun.load_weapon(Data.text(DATA_FILE, character_id + ".starting_weapon"))
	_add_ears()
	_gravity = ProjectSettings.get_setting("physics/3d/default_gravity")


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_using_stick = false


func _physics_process(delta: float) -> void:
	_move(delta)
	_update_aim(delta)
	if Input.is_action_just_pressed(&"pulse"):
		emitter.try_pulse()
	if Input.is_action_pressed(&"fire"):
		gun.try_fire()
	if Input.is_action_just_pressed(&"toggle_sweep"):
		sweep.enabled = not sweep.enabled


func _move(delta: float) -> void:
	var input: Vector2 = Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down")
	var desired := Vector3(input.x, 0.0, input.y) * move_speed
	var rate: float = acceleration if input != Vector2.ZERO else deceleration
	velocity.x = move_toward(velocity.x, desired.x, rate * delta)
	velocity.z = move_toward(velocity.z, desired.z, rate * delta)
	if is_on_floor():
		velocity.y = 0.0
	else:
		velocity.y -= _gravity * delta
	move_and_slide()


func _update_aim(delta: float) -> void:
	var stick: Vector2 = Input.get_vector(&"aim_left", &"aim_right", &"aim_up", &"aim_down")
	if stick.length() > aim_stick_deadzone:
		_using_stick = true
		aim_direction = Vector3(stick.x, 0.0, stick.y).normalized()
	elif not _using_stick:
		var point: Variant = _mouse_ground_point()
		if point is Vector3:
			var flat: Vector3 = (point as Vector3) - global_position
			flat.y = 0.0
			if flat.length() > MIN_AIM_DISTANCE_M:
				aim_direction = flat.normalized()
	var target_yaw: float = atan2(-aim_direction.x, -aim_direction.z)
	_pivot.rotation.y = rotate_toward(_pivot.rotation.y, target_yaw, turn_speed_rad * delta)


## Where the mouse ray meets the horizontal plane at aim height, or null.
func _mouse_ground_point() -> Variant:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return null
	var mouse: Vector2 = get_viewport().get_mouse_position()
	var plane := Plane(Vector3.UP, global_position.y + aim_height)
	return plane.intersects_ray(camera.project_ray_origin(mouse), camera.project_ray_normal(mouse))


## 3D sound is heard from the player, not from the camera 30 m above. The listener never turns
## (the body doesn't), so left and right on screen are left and right in the ears.
func _add_ears() -> void:
	ears = AudioListener3D.new()
	ears.name = "Ears"
	ears.position = Vector3(0.0, Data.num(AUDIO_FILE, "listener_height_m"), 0.0)
	add_child(ears)
	ears.make_current()
