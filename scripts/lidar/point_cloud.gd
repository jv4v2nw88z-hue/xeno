class_name PointCloud
extends MultiMeshInstance3D
## The lidar point cloud: a fixed-size ring buffer of points drawn by one MultiMesh.
##
## Writers call add_point(); only that one instance is written. When the buffer is full the oldest
## point is overwritten, so memory never grows. Each instance carries custom data for the shader:
##   x = spawn time (seconds on this node's clock), y = lifetime (s), z = PointType, w = random 0..1
## Never loop over the buffer per frame in GDScript (CLAUDE.md rule 3).

enum PointType { WALL = 0, ENEMY = 1, PICKUP = 2 }

const GROUP: StringName = &"point_cloud"
## 12 floats for the Transform3D + 4 for custom data. No per-instance colour.
const FLOATS_PER_INSTANCE: int = 16
const CUSTOM_OFFSET: int = 12
## A fixed AABB, so Godot never recomputes bounds from every instance after a write.
const BOUNDS_HALF_EXTENT_M: float = 2000.0
## Drop expired live-count batches from the front of the queue once this many have piled up.
const BATCH_COMPACT_THRESHOLD: int = 4096

## Buffer size. 0 = data/pulse.json point_buffer_size.
@export var capacity_override: int = 0
## Walls are coloured by distance from this node. Empty: the first node in the "player" group.
@export var track_path: NodePath
## Also keep every written point in CPU arrays (history_positions, history_types). Tests only:
## headless runs use a dummy renderer that cannot read MultiMesh instances back.
@export var record_history: bool = false

var capacity: int = 0
var total_written: int = 0
var history_positions: PackedVector3Array = PackedVector3Array()
var history_types: PackedInt32Array = PackedInt32Array()

var _mm: MultiMesh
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
	capacity = capacity_override if capacity_override > 0 else Data.integer("pulse", "point_buffer_size")
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = false
	_mm.use_custom_data = true
	_mm.mesh = _make_mesh()
	_mm.custom_aabb = _bounds()
	_mm.instance_count = capacity
	_clear_buffer()
	multimesh = _mm
	custom_aabb = _bounds()
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	material_override = _make_material()
	_find_track()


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
	_frame_count += 1
	_frame_expiry = maxf(_frame_expiry, _clock + lifetime)


## Approximate number of points still visible (not yet expired, not yet overwritten).
func live_count() -> int:
	return mini(_live + _frame_count, capacity)


func _make_mesh() -> Mesh:
	var quad := QuadMesh.new()
	var size: float = Data.num("view", "point_size_m")
	quad.size = Vector2(size, size)
	return quad


func _make_material() -> Material:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.albedo_color = Data.color("view", "wall_color_near")
	return mat


func _update_material() -> void:
	pass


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
