class_name PassiveSweep
extends Node3D
## The passive sweep (docs/03-lidar-system.md): a slow rotating line around its owner that paints
## nearby walls at low density, for free. An enemy it crosses is painted whole, once per pass: a
## shell of red points over its body that stays where it was painted, so a moving enemy leaves a
## fading trail of snapshots that shows where it is heading. It never shows pickups and never tags
## (no label, no outline that follows the enemy: that takes a pulse). It makes no noise, but an
## enemy it paints notices it (on_sweep_hit, once per pass) and may come for you; enemies beyond
## its reach never do.
## Tab (toggle_sweep) turns it on and off.
##
## The line turns at a constant rate. Each physics frame it casts one ray for every angle step it
## passed, at a random height, from wherever the owner stands now; hits become short-lived wall
## points. A few rays a frame, so the cost stays flat. A dim radar wedge on the floor can show where
## the line is (data/view.json sweep_wedge_visible; off since Dec 15, 2026, for a darker screen).
## On raised floors its rays follow the ground like the pulse's (GroundRay: up ramps, down off
## ledges), measured from the ground under the owner, found once a frame.
## Tuning: data/pulse.json (passive_sweep_*) and data/view.json (sweep_*).

const GROUP: StringName = &"passive_sweep"
const DATA_FILE: String = "pulse"
const VIEW_FILE: String = "view"
const WEDGE_SHADER: Shader = preload("res://shaders/sweep_wedge.gdshader")
## Physics layers the sweep sees: 1 world, 3 enemies. Pickups (4) stay hidden.
const RAY_MASK: int = (1 << 0) | (1 << 2)
const ENEMY_GROUP: StringName = &"enemy"
## The sweep is a loud scan's little sister: an absorber (the Sponge) soaks it up too, no dot.
const ABSORBER_GROUP: StringName = PulseEmitter.ABSORBER_GROUP
const SWEEP_HIT_METHOD: StringName = &"on_sweep_hit"
## Wedge mesh resolution: one triangle per this many degrees of trail.
const WEDGE_STEP_DEG: float = 2.0

## Off: no rays, no wedge. Characters that scan differently (docs/04-characters.md) turn it off.
@export var enabled: bool = true:
	set = set_enabled

var radius_m: float
var period_s: float
var rays_per_rev: int
var dot_lifetime: float
var max_rays_per_frame: int
var enemy_shell_points: int
var enemy_shell_cooldown: float

## Where the line points now, in radians (0 = +X, turning towards +Z; clockwise on screen).
var angle: float = 0.0
## Stats for tests and the HUD.
var last_frame_rays: int = 0
var last_frame_usec: int = 0
var rays_cast: int = 0
var points_written: int = 0
## Rays an absorber (the Sponge) soaked up (tests, debug).
var absorbed_points: int = 0

var _step: float
var _next_ray_angle: float = 0.0
var _min_height: float
var _max_height: float
var _query: PhysicsRayQueryParameters3D
var _ground: GroundRay
var _ground_hits: Array[Dictionary] = []
var _point_cloud: PointCloud
var _wedge: MeshInstance3D
var _wedge_height: float
## data/view.json sweep_wedge_visible: the radar wedge is drawn only when on. Off, the sweep still
## scans and paints its dots; only the green wedge on the floor is hidden.
var _wedge_visible: bool = true


func _ready() -> void:
	add_to_group(GROUP)
	radius_m = Data.num(DATA_FILE, "passive_sweep_radius_m")
	period_s = Data.num(DATA_FILE, "passive_sweep_period_s")
	rays_per_rev = Data.integer(DATA_FILE, "passive_sweep_rays_per_rev")
	dot_lifetime = Data.num(DATA_FILE, "passive_sweep_dot_lifetime_s")
	max_rays_per_frame = Data.integer(DATA_FILE, "passive_sweep_max_rays_per_frame")
	enemy_shell_points = Data.integer(DATA_FILE, "passive_sweep_enemy_shell_points")
	_ground = GroundRay.new()
	enemy_shell_cooldown = Data.num(DATA_FILE, "passive_sweep_enemy_shell_cooldown_s")
	# The sweep scans the same band of heights as the pulse rings.
	var heights: PackedFloat32Array = Data.floats(DATA_FILE, "ray_heights_m")
	_min_height = heights[0]
	_max_height = heights[0]
	for h: float in heights:
		_min_height = minf(_min_height, h)
		_max_height = maxf(_max_height, h)
	_step = TAU / float(maxi(rays_per_rev, 1))
	_query = PhysicsRayQueryParameters3D.new()
	_query.collision_mask = RAY_MASK
	_query.collide_with_areas = false
	_query.collide_with_bodies = true
	_build_wedge()
	set_enabled(enabled)


func set_enabled(value: bool) -> void:
	enabled = value
	if _wedge != null:
		_wedge.visible = value and _wedge_visible
	if not value:
		last_frame_rays = 0
		last_frame_usec = 0


func _physics_process(delta: float) -> void:
	if not enabled:
		return
	var start_usec: int = Time.get_ticks_usec()
	angle += TAU / period_s * delta
	last_frame_rays = _cast_rays_up_to(angle)
	last_frame_usec = Time.get_ticks_usec() - start_usec
	# Keep both angles small so float precision never drifts over a long run.
	if angle >= TAU:
		angle -= TAU
		_next_ray_angle -= TAU
	_update_wedge()


## Casts one ray per angle step from the last cast up to `target`, capped per frame.
func _cast_rays_up_to(target: float) -> int:
	if _point_cloud == null:
		_point_cloud = get_tree().get_first_node_in_group(PointCloud.GROUP) as PointCloud
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var origin: Vector3 = global_position
	var floor_y: float = origin.y
	var raised: bool = false
	var cast: int = 0
	if _next_ray_angle < target:
		var ground: Dictionary = _ground.probe_ground(space, origin)
		if not ground.is_empty():
			floor_y = ground["y"]
			raised = ground["raised"]
	while _next_ray_angle < target and cast < max_rays_per_frame:
		# A random spot inside each step, so successive turns fill in different points.
		var a: float = _next_ray_angle + randf() * _step
		_next_ray_angle += _step
		cast += 1
		_ground_hits.clear()
		var hit: Dictionary = _ground.trace(space, _query, origin, floor_y, raised, Vector3(cos(a), 0.0, sin(a)),
			randf_range(_min_height, _max_height), radius_m, _ground_hits)
		if _point_cloud == null:
			continue
		for ground_hit: Dictionary in _ground_hits:
			points_written += _paint_hit(ground_hit["position"], ground_hit["collider"])
		if not hit.is_empty():
			points_written += _paint_hit(hit["position"], hit["collider"])
	# Over budget (a long frame): drop the rest of the arc rather than fall behind.
	if _next_ray_angle < target:
		_next_ray_angle = target
	rays_cast += cast
	return cast


## A wall hit is one dot. An enemy hit is a dot plus, once per pass, the enemy's whole body.
## An absorber (the Sponge) is nothing at all.
## Returns the number of points written.
func _paint_hit(pos: Vector3, collider: Object) -> int:
	if collider is Node and (collider as Node).is_in_group(ABSORBER_GROUP):
		absorbed_points += 1
		return 0
	if collider is Node and (collider as Node).is_in_group(ENEMY_GROUP):
		_point_cloud.add_point(pos, PointCloud.PointType.ENEMY, dot_lifetime)
		var tag := (collider as Node).get_node_or_null(^"PulseTag") as PulseTag
		if tag == null:
			return 1
		var shell: int = tag.paint_shell_world(_point_cloud, enemy_shell_points, dot_lifetime, enemy_shell_cooldown)
		# Once per pass, like the shell: the enemy notices the sweep that just painted it.
		if shell > 0 and collider.has_method(SWEEP_HIT_METHOD):
			collider.call(SWEEP_HIT_METHOD, global_position)
		return 1 + shell
	_point_cloud.add_point(pos, PointCloud.surface_type(collider), dot_lifetime)
	return 1


func _update_wedge() -> void:
	var p: Vector3 = global_position
	# Rotating by -angle about Y maps the mesh's leading edge (local +X) onto the line's direction.
	_wedge.global_transform = Transform3D(Basis(Vector3.UP, -angle), Vector3(p.x, p.y + _wedge_height, p.z))


func _build_wedge() -> void:
	_wedge_visible = Data.flag(VIEW_FILE, "sweep_wedge_visible")
	_wedge_height = Data.num(VIEW_FILE, "sweep_floor_height_m")
	var trail: float = deg_to_rad(Data.num(VIEW_FILE, "sweep_trail_deg"))
	var segments: int = maxi(ceili(rad_to_deg(trail) / WEDGE_STEP_DEG), 1)
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	# One-off mesh build: a fan of triangles from the centre, the trail behind the leading edge.
	for i: int in segments:
		var t0: float = float(i) / float(segments)
		var t1: float = float(i + 1) / float(segments)
		var a0: float = -t0 * trail
		var a1: float = -t1 * trail
		verts.append(Vector3.ZERO)
		verts.append(Vector3(cos(a0), 0.0, sin(a0)) * radius_m)
		verts.append(Vector3(cos(a1), 0.0, sin(a1)) * radius_m)
		uvs.append(Vector2(t0, 0.0))
		uvs.append(Vector2(t0, 1.0))
		uvs.append(Vector2(t1, 1.0))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat := ShaderMaterial.new()
	mat.shader = WEDGE_SHADER
	SensorPalette.follow(mat, {"sweep_color": "sweep_color"})
	mat.set_shader_parameter(&"trail_power", Data.num(VIEW_FILE, "sweep_trail_power"))
	mat.set_shader_parameter(&"trail_brightness", Data.num(VIEW_FILE, "sweep_trail_brightness"))
	_wedge = MeshInstance3D.new()
	_wedge.name = "SweepWedge"
	_wedge.mesh = mesh
	_wedge.material_override = mat
	_wedge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_wedge.top_level = true
	add_child(_wedge)
	_update_wedge()
