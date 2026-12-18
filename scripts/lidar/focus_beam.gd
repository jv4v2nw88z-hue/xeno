class_name FocusBeam
extends Node3D
## The focus beam (docs/03-lidar-system.md, "Focus beam (hold)"): while focus_beam (RMB) is held,
## a narrow cone of rays along the aim paints dense points fast and drains battery per second.
## An enemy it touches is painted red, gets on_focus_hit(world_pos, origin) once per tick
## (docs/contracts.md), and is identified: target_identified fires with its display_name and
## enemy_type, and the sensor HUD shows them while the beam stays on it (and a moment after).
## It is silent unless focus_beam.noise_radius_m is above zero.
##
## Add as a child of the player (Agent 3 adds it to player.tscn). It aims along the parent's
## aim_direction when the parent has one, and spends the battery of the parent's PulseEmitter.
## WARDEN-7: with a "scanner_power" node beside it (a child of the same parent, the player; never
## looked up tree-wide), the beam asks it can_scan() and, if it does not
## use battery, calls on_focus_tick(delta) instead of draining (docs/contracts.md).
## Cost: rays_per_frame rays each physics frame while held, nothing otherwise.
## On raised floors its rays follow the ground like the pulse's (GroundRay: up ramps, down off
## ledges), measured from the ground under the player.
## Tuning: data/pulse.json "focus_beam" (all placeholders); look: data/view.json focus_beam_*.

signal target_identified(enemy: Node3D, display_name: String, enemy_type: StringName, distance: float)

const GROUP: StringName = &"focus_beam"
const DATA_FILE: String = "pulse"
const KEY: String = "focus_beam."
const VIEW_FILE: String = "view"
const ACTION: StringName = &"focus_beam"
const ENEMY_GROUP: StringName = &"enemy"
const PICKUP_GROUP: StringName = &"pickup"
const FOCUS_HIT_METHOD: StringName = &"on_focus_hit"
## Fallback for enemies built before on_focus_hit existed: their pulse tag still shows them.
const PULSE_HIT_METHOD: StringName = &"on_pulse_hit"
const AIM_PROPERTY: StringName = &"aim_direction"
const DEAD_PROPERTY: StringName = &"dead"
const BEAM_SHADER: Shader = preload("res://shaders/focus_beam.gdshader")
## Physics layers the beam sees: 1 world, 3 enemies, 4 pickups. Not 2, the player.
const RAY_MASK: int = (1 << 0) | (1 << 2) | (1 << 3)
## Cone mesh resolution: one triangle per this many degrees.
const CONE_STEP_DEG: float = 1.0

## Read the focus_beam action each physics frame. Off for tests, which call set_held().
@export var read_input: bool = true
## The PulseEmitter whose battery the beam spends. Empty: the parent's PulseEmitter child.
@export var emitter_path: NodePath

var cone_deg: float
var range_m: float
var rays_per_frame: int
var battery_per_s: float
var min_battery: float
var dot_lifetime: float
var enemy_dot_lifetime: float
var identify_linger_s: float
var noise_radius: float
var noise_interval: float

## The trigger is held (input or set_held).
var held: bool = false
## Rays went out this frame (held, and power allowed it).
var firing: bool = false
## Stats for tests, the HUD and profiling.
var last_frame_rays: int = 0
var last_frame_usec: int = 0
var rays_cast: int = 0
var points_written: int = 0
var enemy_ticks: int = 0
## The last enemy identified, and what the beam read off it.
var target: Node3D
var target_name: String = ""
var target_type: StringName = &""
var target_distance: float = 0.0

var _clock: float = 0.0
var _target_until: float = -1.0
var _noise_left: float = 0.0
var _min_height: float
var _max_height: float
var _query: PhysicsRayQueryParameters3D
var _ground: GroundRay
var _ground_hits: Array[Dictionary] = []
var _point_cloud: PointCloud
var _emitter: PulseEmitter
var _cone: MeshInstance3D
var _cone_height: float
## Enemies hit this tick, so each gets one on_focus_hit per tick however many rays hit it.
var _hit_this_tick: Dictionary[int, bool] = {}


func _ready() -> void:
	add_to_group(GROUP)
	cone_deg = Data.num(DATA_FILE, KEY + "cone_deg")
	range_m = Data.num(DATA_FILE, KEY + "range_m")
	rays_per_frame = Data.integer(DATA_FILE, KEY + "rays_per_frame")
	battery_per_s = Data.num(DATA_FILE, KEY + "battery_per_s_pct")
	min_battery = Data.num(DATA_FILE, KEY + "min_battery_pct")
	dot_lifetime = Data.num(DATA_FILE, KEY + "dot_lifetime_s")
	enemy_dot_lifetime = Data.num(DATA_FILE, KEY + "enemy_dot_lifetime_s")
	identify_linger_s = Data.num(DATA_FILE, KEY + "identify_linger_s")
	noise_radius = Data.num(DATA_FILE, KEY + "noise_radius_m")
	noise_interval = Data.num(DATA_FILE, KEY + "noise_interval_s")
	_ground = GroundRay.new()
	# The beam scans the same band of heights as the pulse rings.
	var heights: PackedFloat32Array = Data.floats(DATA_FILE, "ray_heights_m")
	_min_height = heights[0]
	_max_height = heights[0]
	for h: float in heights:
		_min_height = minf(_min_height, h)
		_max_height = maxf(_max_height, h)
	_query = PhysicsRayQueryParameters3D.new()
	_query.collision_mask = RAY_MASK
	_query.collide_with_areas = false
	_query.collide_with_bodies = true
	_build_cone()


func set_held(value: bool) -> void:
	held = value


## Whether the beam would fire now: scanner power allows it and there is battery (if it uses any).
func can_fire() -> bool:
	var power: Node = scanner_power()
	if power != null:
		if power.has_method(&"can_scan") and not power.call(&"can_scan"):
			return false
		if power.has_method(&"uses_battery") and not power.call(&"uses_battery"):
			return true
	var emitter: PulseEmitter = _find_emitter()
	return emitter == null or not emitter.uses_battery or emitter.battery_pct >= min_battery


## The scanner heat node (WARDEN-7) of this beam's player: a "scanner_power" child of its parent.
func scanner_power() -> Node:
	return PulseEmitter.find_scanner_power(get_parent())


## What the beam last read off an enemy, while it is still shown:
## {enemy, name, type, distance, life (1 fresh .. 0 gone)}, or an empty dictionary.
func readout() -> Dictionary:
	if _clock >= _target_until or target == null or not is_instance_valid(target):
		return {}
	var life: float = clampf((_target_until - _clock) / identify_linger_s, 0.0, 1.0) if identify_linger_s > 0.0 else 1.0
	return {"enemy": target, "name": target_name, "type": target_type, "distance": target_distance, "life": life}


## Unit vector on the floor the beam points along.
func aim() -> Vector3:
	var parent: Node = get_parent()
	if parent != null and AIM_PROPERTY in parent:
		var dir: Vector3 = parent.get(AIM_PROPERTY)
		dir.y = 0.0
		if dir.length_squared() > 0.0:
			return dir.normalized()
	var forward: Vector3 = -global_basis.z
	forward.y = 0.0
	return forward.normalized() if forward.length_squared() > 0.0 else Vector3.FORWARD


func _physics_process(delta: float) -> void:
	_clock += delta
	if read_input:
		held = Input.is_action_pressed(ACTION) and not EmoteWheel.is_open() \
			and not AdminMenu.blocks_actions()
	var parent: Node = get_parent()
	var owner_dead: bool = parent != null and DEAD_PROPERTY in parent and parent.get(DEAD_PROPERTY)
	firing = held and not owner_dead and can_fire()
	_cone.visible = firing
	if not firing:
		last_frame_rays = 0
		last_frame_usec = 0
		_noise_left = 0.0
		return
	var start_usec: int = Time.get_ticks_usec()
	_pay(delta)
	last_frame_rays = _cast_rays()
	rays_cast += last_frame_rays
	_make_noise(delta)
	_update_cone()
	last_frame_usec = Time.get_ticks_usec() - start_usec


func _pay(delta: float) -> void:
	var power: Node = scanner_power()
	if power != null and power.has_method(&"uses_battery") and not power.call(&"uses_battery"):
		if power.has_method(&"on_focus_tick"):
			power.call(&"on_focus_tick", delta)
		return
	var emitter: PulseEmitter = _find_emitter()
	if emitter != null and emitter.uses_battery:
		emitter.battery_pct = maxf(emitter.battery_pct - battery_per_s * delta, 0.0)


func _cast_rays() -> int:
	if _point_cloud == null:
		_point_cloud = get_tree().get_first_node_in_group(PointCloud.GROUP) as PointCloud
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var origin: Vector3 = global_position
	var dir: Vector3 = aim()
	var centre_angle: float = atan2(dir.z, dir.x)
	var half: float = deg_to_rad(cone_deg) * 0.5
	_hit_this_tick.clear()
	var floor_y: float = origin.y
	var raised: bool = false
	var ground: Dictionary = _ground.probe_ground(space, origin)
	if not ground.is_empty():
		floor_y = ground["y"]
		raised = ground["raised"]
	for _i: int in rays_per_frame:
		var a: float = centre_angle + randf_range(-half, half)
		_ground_hits.clear()
		var hit: Dictionary = _ground.trace(space, _query, origin, floor_y, raised, Vector3(cos(a), 0.0, sin(a)),
			randf_range(_min_height, _max_height), range_m, _ground_hits)
		for ground_hit: Dictionary in _ground_hits:
			_add_point(ground_hit["position"], PointCloud.surface_type(ground_hit["collider"]), dot_lifetime)
		if not hit.is_empty():
			_record_hit(hit, origin)
	return rays_per_frame


func _record_hit(hit: Dictionary, origin: Vector3) -> void:
	var pos: Vector3 = hit["position"]
	var collider: Object = hit["collider"]
	var node := collider as Node
	if node != null and node.is_in_group(ENEMY_GROUP):
		_add_point(pos, PointCloud.PointType.ENEMY, enemy_dot_lifetime)
		var id: int = node.get_instance_id()
		if not _hit_this_tick.has(id):
			_hit_this_tick[id] = true
			_touch_enemy(node as Node3D, pos, origin)
		return
	if node != null and node.is_in_group(PICKUP_GROUP):
		_add_point(pos, PointCloud.PointType.PICKUP, dot_lifetime)
		if node.has_method(PULSE_HIT_METHOD):
			node.call(PULSE_HIT_METHOD, pos, origin)
		return
	_add_point(pos, PointCloud.surface_type(collider), dot_lifetime)


## Once per tick per enemy: the enemy's hook, then identify it.
func _touch_enemy(enemy: Node3D, pos: Vector3, origin: Vector3) -> void:
	enemy_ticks += 1
	if enemy.has_method(FOCUS_HIT_METHOD):
		enemy.call(FOCUS_HIT_METHOD, pos, origin)
	elif enemy.has_method(PULSE_HIT_METHOD):
		enemy.call(PULSE_HIT_METHOD, pos, origin)
	var fresh: bool = enemy != target or _clock >= _target_until
	target = enemy
	target_name = SensorContacts.name_of(enemy)
	target_type = SensorContacts.type_of(enemy)
	target_distance = Vector2(enemy.global_position.x - origin.x, enemy.global_position.z - origin.z).length()
	_target_until = _clock + identify_linger_s
	if fresh:
		target_identified.emit(enemy, target_name, target_type, target_distance)


func _make_noise(delta: float) -> void:
	if noise_radius <= 0.0:
		return
	_noise_left -= delta
	if _noise_left <= 0.0:
		_noise_left = noise_interval
		Events.noise_made.emit(global_position, noise_radius, self)


func _add_point(pos: Vector3, type: PointCloud.PointType, lifetime: float) -> void:
	if _point_cloud != null:
		_point_cloud.add_point(pos, type, lifetime)
		points_written += 1


func _find_emitter() -> PulseEmitter:
	if _emitter != null and is_instance_valid(_emitter):
		return _emitter
	if not emitter_path.is_empty():
		_emitter = get_node_or_null(emitter_path) as PulseEmitter
	elif get_parent() != null:
		for child: Node in get_parent().get_children():
			var e := child as PulseEmitter
			if e != null and e.uses_battery:
				_emitter = e
				break
	return _emitter


func _update_cone() -> void:
	var p: Vector3 = global_position
	var dir: Vector3 = aim()
	# The mesh points along local +X; turn it onto the aim.
	_cone.global_transform = Transform3D(Basis(Vector3.UP, -atan2(dir.z, dir.x)), Vector3(p.x, p.y + _cone_height, p.z))


## A flat fan on the floor showing the cone. UV.x: 0..1 across the cone; UV.y: 0 at the player, 1
## at full range. Additive, never occluded (as the sweep wedge), so black walls cannot cut it.
func _build_cone() -> void:
	_cone_height = Data.num(VIEW_FILE, "focus_beam_floor_height_m")
	var half: float = deg_to_rad(cone_deg) * 0.5
	var segments: int = maxi(ceili(cone_deg / CONE_STEP_DEG), 1)
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	# One-off mesh build.
	for i: int in segments:
		var t0: float = float(i) / float(segments)
		var t1: float = float(i + 1) / float(segments)
		var a0: float = lerpf(-half, half, t0)
		var a1: float = lerpf(-half, half, t1)
		verts.append(Vector3.ZERO)
		verts.append(Vector3(cos(a0), 0.0, sin(a0)) * range_m)
		verts.append(Vector3(cos(a1), 0.0, sin(a1)) * range_m)
		uvs.append(Vector2((t0 + t1) * 0.5, 0.0))
		uvs.append(Vector2(t0, 1.0))
		uvs.append(Vector2(t1, 1.0))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat := ShaderMaterial.new()
	mat.shader = BEAM_SHADER
	SensorPalette.follow(mat, {"beam_color": "focus_beam_color"})
	mat.set_shader_parameter(&"brightness", Data.num(VIEW_FILE, "focus_beam_brightness"))
	mat.set_shader_parameter(&"edge_brightness", Data.num(VIEW_FILE, "focus_beam_edge_brightness"))
	_cone = MeshInstance3D.new()
	_cone.name = "BeamCone"
	_cone.mesh = mesh
	_cone.material_override = mat
	_cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_cone.top_level = true
	_cone.visible = false
	add_child(_cone)
