class_name PulseTag
extends MultiMeshInstance3D
## The red tag on an enemy the pulse touched (docs/03-lidar-system.md): red points stored in the
## enemy's local space, so the outline moves with it, plus a distance label. Both fade over
## data/pulse.json enemy_tag_lifetime_s. Add as a child of the enemy, at its origin (the feet).
## The label is a fallback for scenes without the sensor HUD (SensorHud): when the HUD is up it
## already marks and names contacts, so the label stays hidden instead of drawing over them. Its
## colour is the active palette's enemy colour (SensorPalette).
##
## Any scan that touches an enemy shows its whole body, not just the side the rays hit: the pulse
## writes a full shell of points over the capsule here (it follows the enemy), and the passive
## sweep calls paint_shell_world() for a snapshot in the shared cloud that stays where it was
## painted. Both use body_points(): points over the enemy's model in its current pose when the tag
## has one (model_path, a ModelShell), else shell_points(), an even spiral over the capsule's surface.
## With a model, the shell's size follows its surface area (tag_outline_points_per_m2, between
## tag_outline_points_min and _max), and each ray hit (which lands on the collision capsule) is
## moved to the nearest point of the model's surface as posed for that pulse, so the scan shows the
## body's real shape, not a pill. A skinned model (Meshy) is sampled in its current animation frame.
##
## Disguised mode (the Mimic, docs/contracts.md "disguised"): while `disguised` is on, a hit is a
## plain white wall point, with no outline, no label and no tag, and add_hit() never reports a new
## pulse, so nothing blips. Shells painted into the shared cloud are wall points too.

## Hits that can't be traced to a scan (the focus beam, direct calls) belong to different pulses
## when they are further apart than this.
const SAME_PULSE_WINDOW_S: float = 0.25
## A hit belongs to the latest scan (Events.scan_started) if it comes from within this distance of
## the scan's origin while that wave can still be travelling. Not just a time window: a pulse's
## jitter rays, queued by walls the wave reaches later, can hit an enemy in front of those walls
## half a second after its first hit, and that is still the same pulse. The jitter queue can also
## run past the end of the wave when the ray budget is short, so while the scan's emitter is still
## active its hits count as that scan however late they come.
const SCAN_ORIGIN_TOLERANCE_M: float = 0.01
const LOCAL_BOUNDS_HALF_EXTENT_M: float = 4.0
const VIEW_FILE: String = "view"
const ENEMY_COLOR_KEY: String = "enemy_color"
## Golden angle in radians: successive shell points turn by this, so they never line up in rows.
const GOLDEN_ANGLE: float = PI * (3.0 - sqrt(5.0))
## Random wobble on shell points, so the body reads as scanned rather than drawn.
const SHELL_JITTER_M: float = 0.02

## Name on the label, for example "DRIFTER".
@export var display_name: String = "CONTACT"
## Size of the synthetic outline drawn on each new tag. Match the enemy's collision shape.
@export var outline_radius_m: float = 0.4
@export var outline_height_m: float = 1.8
## The enemy's model (assets/models/enemies/): when set, shells take its shape and pose instead of
## the capsule's. The outline numbers above still size the hitbox-related checks and telegraphs.
@export var model_path: NodePath = ^""

## Show hits as wall points, never as an enemy (a disguised Mimic).
var disguised: bool = false
var lifetime: float
var tagged_until: float = -1.0
## Pulse hits received so far (tests and debug).
var hit_count: int = 0
## Pulse hits that were not allowed to tag (add_untagged_hit), tests and debug.
var untagged_hit_count: int = 0
## Full-body shells drawn: by pulses (in the tag) and by the sweep or a strike (in the shared cloud).
var pulse_shells: int = 0
var world_shells: int = 0

var _mm: MultiMesh
var _material: ShaderMaterial
var _capacity: int
var _outline_points: int
var _cursor: int = 0
var _clock: float = 0.0
var _last_hit_time: float = -INF
var _last_origin: Vector3 = Vector3.ZERO
## The latest scan wave anywhere (Events.scan_started), how long a wave can travel, and the scan
## our last traced hit came from.
var _scan_time: float = -INF
var _scan_origin: Vector3 = Vector3.ZERO
var _scan_window: float
var _scan_source: Node = null
var _hit_scan_time: float = -INF
var _label: Label3D
var _last_world_shell: float = -INF
var _model_shell: ModelShell = null
## Points per shell with a model (from its area), and the model's surface as posed for the latest
## pulse (this tag's local space): the outline written for it, which ray hits snap onto.
var _model_points: int = 0
var _surface: PackedVector3Array = PackedVector3Array()
var _surface_time: float = -INF
## Ray hits moved onto the model's surface so far (tests and debug).
var snapped_hits: int = 0


func _ready() -> void:
	lifetime = Data.num("pulse", "enemy_tag_lifetime_s")
	_capacity = Data.integer("pulse", "tag_max_points")
	_outline_points = Data.integer("pulse", "tag_outline_points")
	var use_points: bool = Data.text(VIEW_FILE, "point_mesh") == PointCloud.POINT_MESH_MODE
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = false
	_mm.use_custom_data = true
	_mm.mesh = PointCloud.make_mesh(use_points)
	var bounds := AABB(Vector3.ONE * -LOCAL_BOUNDS_HALF_EXTENT_M, Vector3.ONE * LOCAL_BOUNDS_HALF_EXTENT_M * 2.0)
	_mm.custom_aabb = bounds
	_mm.instance_count = _capacity
	var data := PackedFloat32Array()
	data.resize(_capacity * PointCloud.FLOATS_PER_INSTANCE)
	data.fill(0.0)
	_mm.buffer = data
	multimesh = _mm
	custom_aabb = bounds
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_material = PointCloud.make_material(use_points)
	material_override = _material
	_build_label()
	refresh_model()
	_scan_window = Data.num("pulse", "range_m") / Data.num("pulse", "wave_speed_mps")
	Events.scan_started.connect(_on_scan_started)


func _process(delta: float) -> void:
	_clock += delta
	_material.set_shader_parameter(&"now", _clock)
	_update_label()


func is_tagged() -> bool:
	return not disguised and _clock < tagged_until


## Turns disguised mode on or off. Going into disguise drops any tag still showing.
func set_disguised(enabled: bool) -> void:
	disguised = enabled
	if enabled:
		tagged_until = -1.0


## (Re)builds the shell from the model at model_path, for example after the enemy swapped its model
## (Enemy, data/enemy_models.json models). Without a model, shells use the capsule.
func refresh_model() -> void:
	_model_shell = null
	_surface = PackedVector3Array()
	_surface_time = -INF
	if not model_path.is_empty():
		_model_shell = ModelShell.from_model(get_node_or_null(model_path) as Node3D)
	_model_points = _outline_points
	if _model_shell != null:
		_model_points = clampi(roundi(_model_shell.area() * Data.num("pulse", "tag_outline_points_per_m2")),
			Data.integer("pulse", "tag_outline_points_min"), mini(Data.integer("pulse", "tag_outline_points_max"), _capacity))


## Points in one full-body shell drawn by a pulse (the model's share, else tag_outline_points).
func outline_points() -> int:
	return _model_points if _model_shell != null else _outline_points


## Records one pulse hit at a world position. Returns true for the first hit of a new pulse.
## A disguised tag only writes a white point and returns false.
func add_hit(world_pos: Vector3, origin: Vector3) -> bool:
	hit_count += 1
	if disguised:
		_write(_hit_local(world_pos, false), PointCloud.PointType.WALL)
		return false
	var new_pulse: bool = _is_new_pulse(origin)
	_last_origin = origin
	tagged_until = _clock + lifetime
	if new_pulse:
		_write_outline()
	_write(_hit_local(world_pos, false))
	return new_pulse


## Records a pulse hit that must not tag (docs/contracts.md, tag_after_pulses: Ines Varga's first
## pulse on an enemy): a plain white point like a wall, no outline, no tag, no label. Returns true
## for the first hit of a new pulse, so the enemy still reacts once per pulse; never while disguised.
func add_untagged_hit(world_pos: Vector3, origin: Vector3) -> bool:
	untagged_hit_count += 1
	if disguised:
		_write(_hit_local(world_pos, false), PointCloud.PointType.WALL)
		return false
	var new_pulse: bool = _is_new_pulse(origin)
	_write(_hit_local(world_pos, new_pulse), PointCloud.PointType.WALL)
	return new_pulse


## Where a ray hit shows, in local space: on the model's surface (the posed point nearest the hit,
## which lands on the collision capsule), else the hit itself. `fresh` re-poses the surface.
func _hit_local(world_pos: Vector3, fresh: bool) -> Vector3:
	var local: Vector3 = to_local(world_pos)
	if _model_shell == null:
		return local
	if fresh or _surface.is_empty() or _clock - _surface_time > SAME_PULSE_WINDOW_S + _scan_window:
		_pose_surface()
	var best: int = 0
	var best_d: float = INF
	for i: int in _surface.size():
		var d: float = _surface[i].distance_squared_to(local)
		if d < best_d:
			best_d = d
			best = i
	snapped_hits += 1
	var jitter := Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * SHELL_JITTER_M
	return _surface[best] + jitter


## Samples the model's surface as posed now; ray hits of this pulse snap onto it.
func _pose_surface() -> void:
	_surface = body_points(outline_points())
	_surface_time = _clock


## Whether a hit from `origin` now starts a new pulse on this enemy (and records it).
func _is_new_pulse(origin: Vector3) -> bool:
	var new_pulse: bool
	if _scan_running() and origin.distance_to(_scan_origin) <= SCAN_ORIGIN_TOLERANCE_M:
		# Traced to the latest scan: only its first hit on us is a new pulse.
		new_pulse = _hit_scan_time != _scan_time
		_hit_scan_time = _scan_time
	else:
		new_pulse = _clock - _last_hit_time > SAME_PULSE_WINDOW_S
	_last_hit_time = _clock
	return new_pulse


func _on_scan_started(origin: Vector3, source: Node) -> void:
	_scan_time = _clock
	_scan_origin = origin
	_scan_source = source


## Whether the latest scan can still be landing hits: its wave is in range, or its emitter is
## still casting (the jitter queue can outlast the wave).
func _scan_running() -> bool:
	if _clock - _scan_time <= _scan_window:
		return true
	return is_instance_valid(_scan_source) and _scan_source is PulseEmitter and (_scan_source as PulseEmitter).active


func _write(local_pos: Vector3, type: PointCloud.PointType = PointCloud.PointType.ENEMY) -> void:
	_mm.set_instance_transform(_cursor, Transform3D(Basis.IDENTITY, local_pos))
	_mm.set_instance_custom_data(_cursor, Color(_clock, lifetime, float(type), randf()))
	_cursor = (_cursor + 1) % _capacity


## The whole body as points, so even a glancing hit shows its full shape, back included.
## Runs once per pulse that touches the enemy (tag_outline_points points), not per frame.
func _write_outline() -> void:
	pulse_shells += 1
	var points: PackedVector3Array
	if _model_shell != null:
		_pose_surface()
		points = _surface
	else:
		points = body_points(_outline_points)
	for local_pos: Vector3 in points:
		_write(local_pos)


## Writes the whole body into the shared point cloud as it stands now; the points stay where they
## were painted. At most once per `cooldown` seconds, so one sweep pass draws one shell however
## many of its rays hit. Returns the number of points written.
func paint_shell_world(cloud: PointCloud, count: int, lifetime_s: float, cooldown: float) -> int:
	if cloud == null or _clock - _last_world_shell < cooldown:
		return 0
	_last_world_shell = _clock
	world_shells += 1
	var xform: Transform3D = global_transform
	var points: PackedVector3Array = body_points(count)
	var type: PointCloud.PointType = PointCloud.PointType.WALL if disguised else PointCloud.PointType.ENEMY
	for local_pos: Vector3 in points:
		cloud.add_point(xform * local_pos, type, lifetime_s)
	return points.size()


## Whether shells follow a model (true) or the capsule (false).
func has_model_shell() -> bool:
	return _model_shell != null


## The model the shells follow (model_path), or null.
func model() -> Node3D:
	return get_node_or_null(model_path) as Node3D if not model_path.is_empty() else null


## `count` points over the whole body as it stands now, in this tag's local space (the enemy's):
## its model's surface in the current animation pose, else the capsule.
func body_points(count: int) -> PackedVector3Array:
	if _model_shell != null:
		return _model_shell.points(count, self)
	return shell_points(outline_radius_m, outline_height_m, count)


## `count` points over the body in world space, placed as the enemy stands now.
func body_points_world(count: int) -> PackedVector3Array:
	var xform: Transform3D = global_transform
	var out: PackedVector3Array = body_points(count)
	for i: int in out.size():
		out[i] = xform * out[i]
	return out


## `count` points spread evenly over a vertical capsule standing on the origin: a spiral by area
## over the bottom cap, the side and the top cap, with a little jitter.
static func shell_points(radius: float, height: float, count: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	out.resize(count)
	var side: float = maxf(height - 2.0 * radius, 0.0)
	var cap_area: float = TAU * radius * radius  # each hemisphere
	var total: float = 2.0 * cap_area + TAU * radius * side
	for i: int in count:
		var s: float = (float(i) + 0.5) / float(count) * total
		var y: float
		if s < cap_area:
			# Bottom cap; height is uniform in area on a sphere (Archimedes).
			y = radius * (s / cap_area)
		elif s < cap_area + TAU * radius * side:
			y = radius + (s - cap_area) / (TAU * radius)
		else:
			y = radius + side + radius * ((s - cap_area - TAU * radius * side) / cap_area)
		var from_centre: float = 0.0
		if y < radius:
			from_centre = radius - y
		elif y > radius + side:
			from_centre = y - radius - side
		var ring: float = sqrt(maxf(radius * radius - from_centre * from_centre, 0.0))
		var angle: float = float(i) * GOLDEN_ANGLE
		var jitter := Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * SHELL_JITTER_M
		out[i] = Vector3(cos(angle) * ring, y, sin(angle) * ring) + jitter
	return out


func _build_label() -> void:
	_label = Label3D.new()
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.fixed_size = true
	_label.no_depth_test = true
	_label.shaded = false
	_label.font_size = Data.integer(VIEW_FILE, "tag_label_font_size")
	_label.pixel_size = Data.num(VIEW_FILE, "tag_label_pixel_size")
	_label.modulate = SensorPalette.color(ENEMY_COLOR_KEY)
	_label.outline_modulate = Color.BLACK
	_label.position = Vector3(0.0, Data.num(VIEW_FILE, "tag_label_height_m"), 0.0)
	_label.visible = false
	add_child(_label)


func _update_label() -> void:
	if not is_tagged() or _hud_shown():
		_label.visible = false
		return
	var player := get_tree().get_first_node_in_group(Player.GROUP) as Node3D
	var from: Vector3 = player.global_position if player != null else _last_origin
	var here: Vector3 = global_position
	_label.text = "%s  %.1f m\nX %.1f  Y %.1f" % [display_name, from.distance_to(here), here.x, here.z]
	var color: Color = SensorPalette.color(ENEMY_COLOR_KEY)
	color.a = clampf((tagged_until - _clock) / lifetime, 0.0, 1.0)
	_label.modulate = color
	_label.visible = true


## True while the world label is drawn (tagged, and no sensor HUD in the scene).
func is_label_shown() -> bool:
	return _label != null and _label.visible


## The world label's colour, palette and fade included.
func label_color() -> Color:
	return _label.modulate


func _hud_shown() -> bool:
	return get_tree().get_first_node_in_group(SensorHud.GROUP) != null
