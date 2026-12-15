class_name PointCloud
extends MultiMeshInstance3D
## The lidar point cloud: a fixed-size ring buffer of points drawn by one MultiMesh.
##
## Writers call add_point(); only that one instance is written. When the buffer is full the oldest
## point is overwritten, so memory never grows. Each instance carries custom data for the shader:
##   x = spawn time (seconds on this node's clock), y = lifetime (s), z = PointType, w = random 0..1
## Never loop over the buffer per frame in GDScript (CLAUDE.md rule 3).

## GHOST: a last-seen marker (LastSeenGhosts), dim and hollow. DOOR: a body in group "door"
## (LockedExit), amber dashes, so an exit reads as a door and not as wall. HEAT: a wall dot near an
## enemy (the heatmap upgrade, add_heat_point), its warmth stored in the type's fraction.
enum PointType { WALL = 0, ENEMY = 1, PICKUP = 2, GHOST = 3, DOOR = 4, HEAT = 5 }

## A HEAT point stores HEAT + heat x HEAT_SPAN in its type slot (heat 0..1), inside the shader's
## +-0.5 type window (shaders/point_common.gdshaderinc TYPE_HEAT, HEAT_SPAN).
const HEAT_SPAN: float = 0.45

## Bodies in this group are painted as DOOR points instead of WALL (LockedExit.GROUP).
const DOOR_GROUP: StringName = &"door"

const GROUP: StringName = &"point_cloud"
const VIEW_FILE: String = "view"
const FX_FILE: String = "fx"
const QUAD_SHADER: Shader = preload("res://shaders/point_cloud.gdshader")
const POINTS_SHADER: Shader = preload("res://shaders/point_cloud_points.gdshader")
const POINT_MESH_MODE: String = "point"
## 12 floats for the Transform3D + 4 for custom data. No per-instance colour.
const FLOATS_PER_INSTANCE: int = 16
const CUSTOM_OFFSET: int = 12
## A fixed AABB, so Godot never recomputes bounds from every instance after a write.
const BOUNDS_HALF_EXTENT_M: float = 2000.0
## Drop expired live-count batches from the front of the queue once this many have piled up.
const BATCH_COMPACT_THRESHOLD: int = 4096
## Shader colour uniforms named like their data/view.json keys, set through SensorPalette.
## Shader uniforms of the floor-change fade (shaders/point_common.gdshaderinc): cutoff, start, seconds.
const FADE_UNIFORMS: Array[StringName] = [&"fade_cutoff", &"fade_start", &"fade_s"]
const PALETTE_UNIFORMS: Array[String] = ["wall_color_near", "wall_color_far", "enemy_color", "pickup_color", "ghost_color", "door_color", "heat_color"]

## Buffer size. 0 = data/pulse.json point_buffer_size.
@export var capacity_override: int = 0
## Walls are coloured by distance from this node. Empty: the first node in the "player" group.
@export var track_path: NodePath
## Also keep every point written by add_point in CPU arrays (history_positions, history_types,
## history_lifetimes). Tests only:
## headless runs use a dummy renderer that cannot read MultiMesh instances back.
@export var record_history: bool = false

var capacity: int = 0
var total_written: int = 0
## True: hardware points (PointMesh). False: billboard quads. From data/view.json "point_mesh".
var points_mode: bool = false
## The last floor-change fade (fade_out_before): points spawned before fade_cutoff fade out over
## fade_s from fade_start, all on this node's clock. -1 = no fade yet.
var fade_cutoff: float = -1.0
var fade_start: float = 0.0
var fade_s: float = 1.0
var history_positions: PackedVector3Array = PackedVector3Array()
var history_types: PackedInt32Array = PackedInt32Array()
var history_lifetimes: PackedFloat32Array = PackedFloat32Array()

var _mm: MultiMesh
var _material: ShaderMaterial
var _cursor: int = 0
var _clock: float = 0.0
var _track: Node3D
# Live-point bookkeeping without touching the buffer: one (expiry, count) batch per frame.
var _batch_expiry: PackedFloat64Array = PackedFloat64Array()
var _batch_count: PackedInt32Array = PackedInt32Array()
var _batch_head: int = 0
var _live: int = 0
var _frame_count: int = 0
var _frame_expiry: float = 0.0


func _ready() -> void:
	add_to_group(GROUP)
	# Points are written in world space and never move. Interpolating the node (or, through it, the
	# instances) would only smear a newly written point from the one it overwrote.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	capacity = capacity_override if capacity_override > 0 else Data.integer("pulse", "point_buffer_size")
	points_mode = Data.text(VIEW_FILE, "point_mesh") == POINT_MESH_MODE
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = false
	_mm.use_custom_data = true
	_mm.mesh = make_mesh(points_mode)
	_mm.custom_aabb = _bounds()
	_mm.instance_count = capacity
	_clear_buffer()
	multimesh = _mm
	custom_aabb = _bounds()
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_material = make_material(points_mode)
	material_override = _material
	_find_track()
	# What the sensor knows about enemies lives with the cloud, so every lidar scene has it.
	var contacts := SensorContacts.new()
	contacts.name = "SensorContacts"
	add_child(contacts)
	var ghosts := LastSeenGhosts.new()
	ghosts.name = "LastSeenGhosts"
	add_child(ghosts)
	# The final look (post-processing, lit moments, wave fronts, hit effects): data/fx.json. Once per
	# scene, so a second cloud (a hub preview) doesn't stack a second grade on the screen.
	if Data.flag(FX_FILE, "enabled") and get_tree().get_nodes_in_group(VisualFx.GROUP).is_empty():
		var fx := VisualFx.new()
		fx.name = "VisualFx"
		add_child(fx)


func _process(delta: float) -> void:
	_clock += delta
	_flush_frame_batch()
	_expire_batches()
	if _track == null or not is_instance_valid(_track):
		_find_track()
	_update_material()


## Seconds on this point cloud's clock. Spawn times in the buffer use it.
func now() -> float:
	return _clock


## Writes one point at the cursor, overwriting the oldest point once the buffer is full.
func add_point(pos: Vector3, type: PointType, lifetime: float) -> void:
	_mm.set_instance_transform(_cursor, Transform3D(Basis.IDENTITY, pos))
	_mm.set_instance_custom_data(_cursor, Color(_clock, lifetime, float(type), randf()))
	_cursor += 1
	if _cursor >= capacity:
		_cursor = 0
	total_written += 1
	if record_history:
		history_positions.append(pos)
		history_types.append(type)
		history_lifetimes.append(lifetime)
	_frame_count += 1
	_frame_expiry = maxf(_frame_expiry, _clock + lifetime)


## Writes one HEAT point (a wall dot warmed by a nearby enemy, the heatmap upgrade): `heat` 0..1,
## 1 = the enemy stands right there. Drawn like a wall dot, tinted towards view.json heat_color.
func add_heat_point(pos: Vector3, heat: float, lifetime: float) -> void:
	_mm.set_instance_transform(_cursor, Transform3D(Basis.IDENTITY, pos))
	_mm.set_instance_custom_data(_cursor, Color(_clock, lifetime, float(PointType.HEAT) + clampf(heat, 0.0, 1.0) * HEAT_SPAN, randf()))
	_cursor += 1
	if _cursor >= capacity:
		_cursor = 0
	total_written += 1
	if record_history:
		history_positions.append(pos)
		history_types.append(PointType.HEAT)
		history_lifetimes.append(lifetime)
	_frame_count += 1
	_frame_expiry = maxf(_frame_expiry, _clock + lifetime)


## Fades out every point spawned before `cutoff` (a time on this node's clock, see now()) over
## `seconds`, starting now. The shader does it (FADE_UNIFORMS), so no point is touched; points spawned
## at or after `cutoff` keep their own life. A floor change uses it: the old floor's dots go, the
## stairs painted for the descent stay.
func fade_out_before(cutoff: float, seconds: float) -> void:
	fade_cutoff = cutoff
	fade_start = _clock
	fade_s = seconds
	apply_fade(_material)


## Copies the current floor-change fade onto `material` (a material made by make_material, such as
## the minimap's, that draws this cloud's buffer).
func apply_fade(material: ShaderMaterial) -> void:
	if material == null:
		return
	material.set_shader_parameter(FADE_UNIFORMS[0], fade_cutoff)
	material.set_shader_parameter(FADE_UNIFORMS[1], fade_start)
	material.set_shader_parameter(FADE_UNIFORMS[2], fade_s)


## 1 for a point spawned at `spawn_time` that the floor-change fade leaves alone, falling to 0 as it
## fades (the factor the shader applies; for tests and CPU-side checks).
func fade_factor(spawn_time: float) -> float:
	if spawn_time >= fade_cutoff:
		return 1.0
	return 1.0 - clampf((_clock - fade_start) / maxf(fade_s, 0.001), 0.0, 1.0)


## Approximate number of points still visible (not yet expired, not yet overwritten).
func live_count() -> int:
	return mini(_live + _frame_count, capacity)


## Switches between billboard quads and hardware points without touching the buffer.
func set_points_mode(enabled: bool) -> void:
	points_mode = enabled
	_mm.mesh = make_mesh(enabled)
	_material = make_material(enabled)
	apply_fade(_material)
	material_override = _material


## Writes a whole buffer of points at once (stress tests and level loads, never per frame).
## Replaces everything in the buffer.
func fill_bulk(positions: PackedVector3Array, type: PointType, lifetime: float) -> void:
	var count: int = mini(positions.size(), capacity)
	var data := PackedFloat32Array()
	data.resize(capacity * FLOATS_PER_INSTANCE)
	data.fill(0.0)
	# One-off setup loop. Layout per instance: 3x4 row-major transform, then custom data.
	for i: int in count:
		var p: Vector3 = positions[i]
		var o: int = i * FLOATS_PER_INSTANCE
		data[o] = 1.0
		data[o + 3] = p.x
		data[o + 5] = 1.0
		data[o + 7] = p.y
		data[o + 10] = 1.0
		data[o + 11] = p.z
		data[o + CUSTOM_OFFSET] = _clock
		data[o + CUSTOM_OFFSET + 1] = lifetime
		data[o + CUSTOM_OFFSET + 2] = float(type)
		data[o + CUSTOM_OFFSET + 3] = randf()
	_mm.buffer = data
	_cursor = count % capacity
	total_written += count
	_frame_count += count
	_frame_expiry = maxf(_frame_expiry, _clock + lifetime)


static func make_mesh(use_points: bool) -> Mesh:
	if use_points:
		return PointMesh.new()
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	return quad


## A point material with every look value from data/view.json, in palette `palette` (empty: the
## active one, which it then follows when the player changes it; see SensorPalette).
static func make_material(use_points: bool, palette: String = "") -> ShaderMaterial:
	var follows_active: bool = palette.is_empty()
	var mat := ShaderMaterial.new()
	mat.shader = POINTS_SHADER if use_points else QUAD_SHADER
	if use_points:
		mat.set_shader_parameter(&"point_size_px", Data.num(VIEW_FILE, "point_size_px"))
	else:
		mat.set_shader_parameter(&"point_size", Data.num(VIEW_FILE, "point_size_m"))
	mat.set_shader_parameter(&"min_size_factor", Data.num(VIEW_FILE, "point_min_size_factor"))
	mat.set_shader_parameter(&"size_variation", Data.num(VIEW_FILE, "point_size_variation"))
	mat.set_shader_parameter(&"fade_power", Data.num(VIEW_FILE, "point_fade_power"))
	mat.set_shader_parameter(&"far_distance", Data.num(VIEW_FILE, "wall_color_far_distance_m"))
	if follows_active:
		# Recoloured when the player picks another palette (pause menu).
		var uniforms: Dictionary = {}
		for key: String in PALETTE_UNIFORMS:
			uniforms[key] = key
		SensorPalette.follow(mat, uniforms)
	else:
		for key: String in PALETTE_UNIFORMS:
			mat.set_shader_parameter(StringName(key), SensorPalette.color_in(palette, key))
	mat.set_shader_parameter(&"enemy_blink_period", Data.num(VIEW_FILE, "enemy_blink_period_s"))
	mat.set_shader_parameter(&"enemy_blink_duty", Data.num(VIEW_FILE, "enemy_blink_duty"))
	mat.set_shader_parameter(&"enemy_blink_min", Data.num(VIEW_FILE, "enemy_blink_min"))
	mat.set_shader_parameter(&"enemy_size_mult", Data.num(VIEW_FILE, "enemy_point_size_mult"))
	mat.set_shader_parameter(&"ghost_ring_inner", Data.num(VIEW_FILE, "ghost_ring_inner_frac"))
	mat.set_shader_parameter(&"door_dash_frac", Data.num(VIEW_FILE, "door_dash_height_frac"))
	mat.set_shader_parameter(&"fresh_flash_s", Data.num(VIEW_FILE, "point_fresh_flash_s"))
	mat.set_shader_parameter(&"fresh_flash_boost", Data.num(VIEW_FILE, "point_fresh_flash_boost"))
	mat.set_shader_parameter(&"fresh_flash_color", Data.color(VIEW_FILE, "point_fresh_flash_color"))
	mat.set_shader_parameter(&"glow_gain", Data.num(VIEW_FILE, "point_glow_gain"))
	mat.set_shader_parameter(&"enemy_glow_gain", Data.num(VIEW_FILE, "enemy_point_glow_gain"))
	mat.set_shader_parameter(&"depth_bias_m", Data.num(VIEW_FILE, "point_depth_bias_m"))
	return mat


## The point type for a lidar hit on a non-enemy, non-pickup surface: DOOR for a body in group
## "door", otherwise WALL. Every lidar writer (pulse, sweep, focus beam) asks this.
static func surface_type(collider: Object) -> PointType:
	if collider is Node and (collider as Node).is_in_group(DOOR_GROUP):
		return PointType.DOOR
	return PointType.WALL


func _update_material() -> void:
	_material.set_shader_parameter(&"now", _clock)
	if _track != null:
		_material.set_shader_parameter(&"player_pos", _track.global_position)


func _clear_buffer() -> void:
	var data := PackedFloat32Array()
	data.resize(capacity * FLOATS_PER_INSTANCE)
	data.fill(0.0)
	_mm.buffer = data
	# Per-instance writes need a CPU copy of the buffer. Make it now, at load, instead of
	# with a GPU read-back on the first pulse.
	_mm.set_instance_custom_data(0, Color(0.0, 0.0, 0.0, 0.0))


func _bounds() -> AABB:
	return AABB(Vector3.ONE * -BOUNDS_HALF_EXTENT_M, Vector3.ONE * BOUNDS_HALF_EXTENT_M * 2.0)


func _find_track() -> void:
	if not track_path.is_empty():
		_track = get_node_or_null(track_path) as Node3D
	if _track == null:
		_track = get_tree().get_first_node_in_group(&"player") as Node3D


func _flush_frame_batch() -> void:
	if _frame_count == 0:
		return
	_batch_expiry.append(_frame_expiry)
	_batch_count.append(_frame_count)
	_live += _frame_count
	_frame_count = 0
	_frame_expiry = 0.0


func _expire_batches() -> void:
	while _batch_head < _batch_expiry.size() and _batch_expiry[_batch_head] <= _clock:
		_live -= _batch_count[_batch_head]
		_batch_head += 1
	if _batch_head > BATCH_COMPACT_THRESHOLD:
		_batch_expiry = _batch_expiry.slice(_batch_head)
		_batch_count = _batch_count.slice(_batch_head)
		_batch_head = 0
