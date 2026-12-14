class_name EnemyNavigator
extends RefCounted
## Walks an enemy along its NavigationAgent3D path (a component of Enemy, not a node).
## The navigation mesh floats about half a metre above the floor, so the agent's own 3D "waypoint
## reached" check never fires and its path index stays at 0. We keep our own index instead,
## measured on the ground plane, and only ever move it forward, so the enemy can't turn back to a
## waypoint it has already passed. Until the navigation map has synced (the first frames of a
## level), next_point() returns the goal itself, so the enemy walks straight at it.

## Treat a path waypoint as reached at this fraction of the arrive distance.
const WAYPOINT_FRACTION: float = 0.5

var agent: NavigationAgent3D
var body: Node3D

var _path: PackedVector3Array = PackedVector3Array()
var _waypoint: int = 0


func _init(nav_agent: NavigationAgent3D, owner_body: Node3D, arrive_distance: float) -> void:
	agent = nav_agent
	body = owner_body
	agent.target_desired_distance = arrive_distance
	agent.path_desired_distance = arrive_distance * WAYPOINT_FRACTION


## Asks the agent for a path to `goal`.
func set_target(goal: Vector3) -> void:
	agent.target_position = goal


## The next point to steer at on the way to `goal`, or null when the agent's path says it is done.
func next_point(goal: Vector3) -> Variant:
	if NavigationServer3D.map_get_iteration_id(agent.get_navigation_map()) <= 0:
		return goal
	if agent.is_navigation_finished():
		return null
	agent.get_next_path_position()  # refreshes the path and the agent's waypoint index
	return _next_flat_waypoint(goal)


## The next path point not yet reached, measured on the ground plane.
func _next_flat_waypoint(goal: Vector3) -> Vector3:
	var path: PackedVector3Array = agent.get_current_navigation_path()
	if path != _path:
		_path = path
		_waypoint = 0
	_waypoint = maxi(_waypoint, agent.get_current_navigation_path_index())
	var here: Vector3 = body.global_position
	while _waypoint < path.size():
		var flat: Vector3 = path[_waypoint] - here
		flat.y = 0.0
		if flat.length() > agent.path_desired_distance:
			return path[_waypoint]
		_waypoint += 1
	return goal
