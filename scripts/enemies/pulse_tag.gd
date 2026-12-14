class_name PulseTag
extends MultiMeshInstance3D
## The red tag on an enemy the pulse touched (docs/03-lidar-system.md): red points stored in the
## enemy's local space, so the outline moves with it, plus a distance label. Both fade over
## data/pulse.json enemy_tag_lifetime_s. Add as a child of the enemy, at its origin (the feet).

## Two hits further apart than this belong to different pulses (a pulse's hits on one enemy all
## land within a frame or two).
const SAME_PULSE_WINDOW_S: float = 0.25
const OUTLINE_MIN_HEIGHT_M: float = 0.1
const LOCAL_BOUNDS_HALF_EXTENT_M: float = 4.0
const VIEW_FILE: String = "view"

## Name on the label, for example "DRIFTER".
@export var display_name: String = "CONTACT"
## Size of the synthetic outline drawn on each new tag. Match the enemy's collision shape.
@export var outline_radius_m: float = 0.4
@export var outline_height_m: float = 1.8

var lifetime: float
var tagged_until: float = -1.0
## Pulse hits received so far (tests and debug).
var hit_count: int = 0

var _mm: MultiMesh
var _material: ShaderMaterial
var _capacity: int
var _outline_points: int
var _cursor: int = 0
var _clock: float = 0.0
var _last_hit_time: float = -INF
var _last_origin: Vector3 = Vector3.ZERO
var _label: Label3D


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


func _process(delta: float) -> void:
	_clock += delta
	_material.set_shader_parameter(&"now", _clock)
	_update_label()


func is_tagged() -> bool:
	return _clock < tagged_until


## Records one pulse hit at a world position. Returns true for the first hit of a new pulse.
func add_hit(world_pos: Vector3, origin: Vector3) -> bool:
	hit_count += 1
	var new_pulse: bool = _clock - _last_hit_time > SAME_PULSE_WINDOW_S
	_last_hit_time = _clock
	_last_origin = origin
	tagged_until = _clock + lifetime
	_write(to_local(world_pos))
	if new_pulse:
		_write_outline()
	return new_pulse


func _write(local_pos: Vector3) -> void:
	_mm.set_instance_transform(_cursor, Transform3D(Basis.IDENTITY, local_pos))
	_mm.set_instance_custom_data(_cursor, Color(_clock, lifetime, float(PointCloud.PointType.ENEMY), randf()))
	_cursor = (_cursor + 1) % _capacity


## A ring of points on the enemy's capsule, so even a glancing hit shows its whole shape.
## Runs once per tag (tag_outline_points points), not per frame.
func _write_outline() -> void:
	for i: int in _outline_points:
		var angle: float = TAU * float(i) / float(_outline_points)
		var height: float = randf_range(OUTLINE_MIN_HEIGHT_M, outline_height_m)
		_write(Vector3(cos(angle) * outline_radius_m, height, sin(angle) * outline_radius_m))


func _build_label() -> void:
	_label = Label3D.new()
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.fixed_size = true
	_label.no_depth_test = true
	_label.shaded = false
	_label.font_size = Data.integer(VIEW_FILE, "tag_label_font_size")
	_label.pixel_size = Data.num(VIEW_FILE, "tag_label_pixel_size")
	_label.modulate = Data.color(VIEW_FILE, "enemy_color")
	_label.outline_modulate = Color.BLACK
	_label.position = Vector3(0.0, Data.num(VIEW_FILE, "tag_label_height_m"), 0.0)
	_label.visible = false
	add_child(_label)


func _update_label() -> void:
	if not is_tagged():
		_label.visible = false
		return
	var player := get_tree().get_first_node_in_group(Player.GROUP) as Node3D
	var from: Vector3 = player.global_position if player != null else _last_origin
	var here: Vector3 = global_position
	_label.text = "%s  %.1f m\nX %.1f  Y %.1f" % [display_name, from.distance_to(here), here.x, here.z]
	_label.modulate.a = clampf((tagged_until - _clock) / lifetime, 0.0, 1.0)
	_label.visible = true
