class_name TitleLidar
extends MultiMeshInstance3D
## The title stage's lidar points (TitleStage, docs/title-scene.md): a small fixed-size ring buffer
## drawn by one MultiMesh, in the same layout and with the same shaders as the run's PointCloud
## (custom data: x spawn time, y lifetime, z PointType, w random), so the dots look exactly like the
## game's. It is not a PointCloud: it joins no group and adds no VisualFx, sensor contacts or
## ghosts, so the title never sets up run systems. Only new points are written (CLAUDE.md rule 3);
## fading and colour happen in the shader.

const FLOATS_PER_INSTANCE: int = PointCloud.FLOATS_PER_INSTANCE
const BOUNDS_HALF_EXTENT_M: float = 200.0

var capacity: int = 0
## Points written so far, and how many of them were enemy points (tests).
var total_written: int = 0
var enemy_written: int = 0
## Walls are coloured by distance from here (the sweep's origin).
var origin: Vector3 = Vector3.ZERO

var _mm: MultiMesh
var _material: ShaderMaterial
var _cursor: int = 0
var _clock: float = 0.0


## Makes the buffer (`size` points) and the material; `point_size_m` overrides data/view.json's
## point size, because the title camera is far closer than the run's.
func setup(size: int, point_size_m: float) -> void:
	capacity = maxi(size, 1)
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = false
	_mm.use_custom_data = true
	_mm.mesh = PointCloud.make_mesh(false)
	var bounds := AABB(Vector3.ONE * -BOUNDS_HALF_EXTENT_M, Vector3.ONE * BOUNDS_HALF_EXTENT_M * 2.0)
	_mm.custom_aabb = bounds
	_mm.instance_count = capacity
	var data := PackedFloat32Array()
	data.resize(capacity * FLOATS_PER_INSTANCE)
	data.fill(0.0)
	_mm.buffer = data
	# A CPU copy of the buffer now, so the first write needs no read-back.
	_mm.set_instance_custom_data(0, Color(0.0, 0.0, 0.0, 0.0))
	multimesh = _mm
	custom_aabb = bounds
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_material = PointCloud.make_material(false)
	_material.set_shader_parameter(&"point_size", point_size_m)
	material_override = _material


func now() -> float:
	return _clock


## Writes one point at the cursor, overwriting the oldest once the buffer is full.
func add_point(pos: Vector3, type: PointCloud.PointType, lifetime: float) -> void:
	if _mm == null:
		return
	_mm.set_instance_transform(_cursor, Transform3D(Basis.IDENTITY, pos))
	_mm.set_instance_custom_data(_cursor, Color(_clock, lifetime, float(type), randf()))
	_cursor = (_cursor + 1) % capacity
	total_written += 1
	if type == PointCloud.PointType.ENEMY:
		enemy_written += 1


func _process(delta: float) -> void:
	_clock += delta
	if _material != null:
		_material.set_shader_parameter(&"now", _clock)
		_material.set_shader_parameter(&"player_pos", origin)
