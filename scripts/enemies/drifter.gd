class_name Drifter
extends CharacterBody3D
## Drifter (docs/05-enemies-director.md): slow and shambling. When a noise goes off inside its
## hearing range (a pulse or a gunshot, Events.noise_made), it walks to where the noise started,
## not to where the player is now. Pulse, then move. A pulse that touches it tags it red (PulseTag
## child). Shots hurt it and stagger it (it slows to a crawl for a moment); at zero health it
## bursts into red dots and is freed.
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
var max_health: float
var stagger_s: float
var stagger_speed_mult: float
var death_burst_points: int
var death_burst_lifetime: float

var state: State = State.IDLE
## Where the last pulse it heard started.
var target_position: Vector3 = Vector3.ZERO
## Noises heard so far (tests and debug).
var heard_count: int = 0
var health: float = 0.0
var dead: bool = false
## Seconds of stagger left; it moves at stagger_speed_mult while this is above zero.
var stagger_left: float = 0.0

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
	max_health = Data.num(DATA_FILE, DATA_KEY + "max_health")
	stagger_s = Data.num(DATA_FILE, DATA_KEY + "stagger_s")
	stagger_speed_mult = Data.num(DATA_FILE, DATA_KEY + "stagger_speed_mult")
	death_burst_points = Data.integer(DATA_FILE, DATA_KEY + "death_burst_points")
	death_burst_lifetime = Data.num(DATA_FILE, DATA_KEY + "death_burst_lifetime_s")
	health = max_health
	tag.display_name = Data.text(DATA_FILE, DATA_KEY + "display_name")
	_agent.target_desired_distance = arrive_distance
	_agent.path_desired_distance = arrive_distance * WAYPOINT_FRACTION
	_gravity = ProjectSettings.get_setting("physics/3d/default_gravity")
	Events.noise_made.connect(_on_noise_made)


## Called by PulseEmitter for every ray that hits this body.
func on_pulse_hit(world_pos: Vector3, origin: Vector3) -> void:
	if tag.add_hit(world_pos, origin):
		Events.enemy_tagged.emit(self, origin.distance_to(global_position))


## Called by Gun for every shot that hits this body.
func take_damage(amount: float, _hit_pos: Vector3, _from: Vector3) -> void:
	if dead:
		return
	health -= amount
	stagger_left = stagger_s
	# Flinch now, not after the acceleration catches up.
	velocity.x *= stagger_speed_mult
	velocity.z *= stagger_speed_mult
	if health <= 0.0:
		_die()


func _physics_process(delta: float) -> void:
	var desired := Vector3.ZERO
	if state == State.INVESTIGATING:
		desired = _investigate_velocity()
	if stagger_left > 0.0:
		stagger_left = maxf(stagger_left - delta, 0.0)
		desired *= stagger_speed_mult
	velocity.x = move_toward(velocity.x, desired.x, acceleration * delta)
	velocity.z = move_toward(velocity.z, desired.z, acceleration * delta)
	if is_on_floor():
		velocity.y = 0.0
	else:
		velocity.y -= _gravity * delta
	move_and_slide()
	_face_movement(delta)


func _on_noise_made(origin: Vector3, noise_radius: float, _source: Node) -> void:
	if dead or global_position.distance_to(origin) > noise_radius * hearing_mult:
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


func _die() -> void:
	dead = true
	state = State.IDLE
	var pos: Vector3 = global_position
	_burst(pos)
	Events.enemy_killed.emit(self, pos)
	queue_free()


## A one-off spray of red dots over the body's outline, so a kill in the dark reads clearly.
func _burst(pos: Vector3) -> void:
	var cloud := get_tree().get_first_node_in_group(PointCloud.GROUP) as PointCloud
	if cloud == null:
		return
	var radius: float = tag.outline_radius_m
	var height: float = tag.outline_height_m
	for _n: int in death_burst_points:
		var angle: float = randf() * TAU
		var r: float = radius * sqrt(randf())
		cloud.add_point(pos + Vector3(cos(angle) * r, randf() * height, sin(angle) * r), PointCloud.PointType.ENEMY, death_burst_lifetime)
