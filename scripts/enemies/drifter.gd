class_name Drifter
extends CharacterBody3D
## Drifter (docs/05-enemies-director.md): slow and shambling. When a pulse goes off inside its
## hearing range (the pulse's noise radius), it walks to where that pulse started, not to where the
## player is now. Pulse, then move. A pulse that touches it tags it red (PulseTag child).
## Tuning: data/enemies.json "drifter".

enum State { IDLE, INVESTIGATING }

const ENEMY_GROUP: StringName = &"enemy"
const DATA_FILE: String = "enemies"
const DATA_KEY: String = "drifter."
## Treat a path waypoint as reached at this fraction of the arrive distance.
const WAYPOINT_FRACTION: float = 0.5
const MIN_STEER_M: float = 0.05

var move_speed: float
var acceleration: float
var turn_speed_rad: float
var arrive_distance: float
var hearing_mult: float

var state: State = State.IDLE
## Where the last pulse it heard started.
var target_position: Vector3 = Vector3.ZERO
## Pulses heard so far (tests and debug).
var heard_count: int = 0

var _gravity: float
## Our own waypoint cursor into _path; it only moves forward (see _next_flat_waypoint).
var _path: PackedVector3Array = PackedVector3Array()
var _waypoint: int = 0

@onready var _agent: NavigationAgent3D = $NavigationAgent3D
@onready var tag: PulseTag = $PulseTag


func _ready() -> void:
	add_to_group(ENEMY_GROUP)
	move_speed = Data.num(DATA_FILE, DATA_KEY + "move_speed_mps")
	acceleration = Data.num(DATA_FILE, DATA_KEY + "acceleration_mps2")
	turn_speed_rad = deg_to_rad(Data.num(DATA_FILE, DATA_KEY + "turn_speed_deg_s"))
	arrive_distance = Data.num(DATA_FILE, DATA_KEY + "arrive_distance_m")
	hearing_mult = Data.num(DATA_FILE, DATA_KEY + "hearing_radius_mult")
	tag.display_name = Data.text(DATA_FILE, DATA_KEY + "display_name")
	_agent.target_desired_distance = arrive_distance
	_agent.path_desired_distance = arrive_distance * WAYPOINT_FRACTION
	_gravity = ProjectSettings.get_setting("physics/3d/default_gravity")
	Events.pulse_emitted.connect(_on_pulse_emitted)


## Called by PulseEmitter for every ray that hits this body.
func on_pulse_hit(world_pos: Vector3, origin: Vector3) -> void:
	if tag.add_hit(world_pos, origin):
		Events.enemy_tagged.emit(self, origin.distance_to(global_position))


func _physics_process(delta: float) -> void:
	var desired := Vector3.ZERO
	if state == State.INVESTIGATING:
		desired = _investigate_velocity()
	velocity.x = move_toward(velocity.x, desired.x, acceleration * delta)
	velocity.z = move_toward(velocity.z, desired.z, acceleration * delta)
	if is_on_floor():
		velocity.y = 0.0
	else:
		velocity.y -= _gravity * delta
	move_and_slide()
	_face_movement(delta)


func _on_pulse_emitted(origin: Vector3, noise_radius: float, _source: Node) -> void:
	if global_position.distance_to(origin) > noise_radius * hearing_mult:
		return
	heard_count += 1
	target_position = origin
	_agent.target_position = origin
	state = State.INVESTIGATING


func _investigate_velocity() -> Vector3:
	var to_target: Vector3 = target_position - global_position
	to_target.y = 0.0
	if to_target.length() <= arrive_distance:
		state = State.IDLE
		return Vector3.ZERO
	var next: Vector3 = target_position
	# Until the navigation map has synced (first frames of a level), walk straight at the target.
	if NavigationServer3D.map_get_iteration_id(_agent.get_navigation_map()) > 0:
		if _agent.is_navigation_finished():
			state = State.IDLE
			return Vector3.ZERO
		_agent.get_next_path_position()  # refreshes the path and the agent's waypoint index
		next = _next_flat_waypoint()
	var to_next: Vector3 = next - global_position
	to_next.y = 0.0
	if to_next.length() < MIN_STEER_M:
		return Vector3.ZERO
	return to_next.normalized() * move_speed


## The next path point not yet reached, measured on the ground plane. The navigation mesh floats
## about half a metre above the floor, so the agent's own 3D "waypoint reached" check never fires
## and its path index stays at 0. We keep our own index instead, and only ever move it forward, so
## the Drifter can't turn back to a waypoint it has already passed.
func _next_flat_waypoint() -> Vector3:
	var path: PackedVector3Array = _agent.get_current_navigation_path()
	if path != _path:
		_path = path
		_waypoint = 0
	_waypoint = maxi(_waypoint, _agent.get_current_navigation_path_index())
	while _waypoint < path.size():
		var flat: Vector3 = path[_waypoint] - global_position
		flat.y = 0.0
		if flat.length() > _agent.path_desired_distance:
			return path[_waypoint]
		_waypoint += 1
	return target_position


func _face_movement(delta: float) -> void:
	if Vector2(velocity.x, velocity.z).length() < MIN_STEER_M:
		return
	var yaw: float = atan2(-velocity.x, -velocity.z)
	rotation.y = rotate_toward(rotation.y, yaw, turn_speed_rad * delta)
