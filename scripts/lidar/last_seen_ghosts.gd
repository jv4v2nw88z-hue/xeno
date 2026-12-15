class_name LastSeenGhosts
extends MultiMeshInstance3D
## Last-seen ghosts (docs/03-lidar-system.md: "a red outline and a blip ... then a fading 'last
## seen' ghost"). When a contact's tag fades (SensorContacts.contact_faded), a dim marker is left
## where it was last seen: a ring on the floor and a sparse body outline, in the ghost colour and
## drawn as hollow rings by the point shader. It fades over pulse.json ghost_lifetime_s. A new tag
## on the same enemy, or its death, clears its ghost at once. Fake blips leave ghosts too, so they
## stay indistinguishable from real contacts.
##
## Its own small MultiMesh (max_ghosts slots of a fixed size), so a ghost can be cleared without
## touching the shared cloud. Writes happen only when a ghost appears or is cleared, never per frame.
## PointCloud adds one of these next to SensorContacts. Tuning: data/pulse.json ghost_*, colour
## data/view.json ghost_color.

const GROUP: StringName = &"last_seen_ghosts"
const DATA_FILE: String = "pulse"
const VIEW_FILE: String = "view"
const LOCAL_BOUNDS_HALF_EXTENT_M: float = 2000.0

var lifetime: float
var max_ghosts: int
## Points written so far (tests and debug).
var points_written: int = 0

## Live ghosts by slot. Each: {id, slot, position, born, type, name}
var _ghosts: Array[Dictionary] = []
var _mm: MultiMesh
var _material: ShaderMaterial
var _clock: float = 0.0
var _cursor: int = 0
var _ring_points: int
var _ring_radius: float
var _ring_height: float
var _shell_points: int
var _shell_radius: float
var _shell_height: float
var _points_per_ghost: int


func _ready() -> void:
	add_to_group(GROUP)
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	lifetime = Data.num(DATA_FILE, "ghost_lifetime_s")
	max_ghosts = Data.integer(DATA_FILE, "max_ghosts")
	_ring_points = Data.integer(DATA_FILE, "ghost_ring_points")
	_ring_radius = Data.num(DATA_FILE, "ghost_ring_radius_m")
	_ring_height = Data.num(DATA_FILE, "ghost_ring_height_m")
	_shell_points = Data.integer(DATA_FILE, "ghost_shell_points")
	_shell_radius = Data.num(DATA_FILE, "contact_shell_radius_m")
	_shell_height = Data.num(DATA_FILE, "contact_shell_height_m")
	_points_per_ghost = _ring_points + _shell_points
	var use_points: bool = Data.text(VIEW_FILE, "point_mesh") == PointCloud.POINT_MESH_MODE
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = false
	_mm.use_custom_data = true
	_mm.mesh = PointCloud.make_mesh(use_points)
	var bounds := AABB(Vector3.ONE * -LOCAL_BOUNDS_HALF_EXTENT_M, Vector3.ONE * LOCAL_BOUNDS_HALF_EXTENT_M * 2.0)
	_mm.custom_aabb = bounds
	_mm.instance_count = max_ghosts * _points_per_ghost
	var data := PackedFloat32Array()
	data.resize(_mm.instance_count * PointCloud.FLOATS_PER_INSTANCE)
	data.fill(0.0)
	_mm.buffer = data
	multimesh = _mm
	custom_aabb = bounds
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_material = PointCloud.make_material(use_points)
	material_override = _material
	Events.enemy_tagged.connect(_on_enemy_tagged)
	Events.enemy_killed.connect(_on_enemy_killed)
	var tracker := get_tree().get_first_node_in_group(SensorContacts.GROUP) as SensorContacts
	if tracker != null:
		tracker.contact_faded.connect(_on_contact_faded)


func _process(delta: float) -> void:
	_clock += delta
	_material.set_shader_parameter(&"now", _clock)
	# A few records at most. The points themselves fade in the shader.
	for i: int in range(_ghosts.size() - 1, -1, -1):
		if _clock - float(_ghosts[i]["born"]) >= lifetime:
			_ghosts.remove_at(i)


## Live ghosts. Each: {id, slot, position, born, type, name}.
func ghosts() -> Array[Dictionary]:
	return _ghosts


func ghost_count() -> int:
	return _ghosts.size()


## 1 when the ghost appears, falling to 0 as it fades.
func life_fraction(ghost: Dictionary) -> float:
	return clampf(1.0 - (_clock - float(ghost["born"])) / lifetime, 0.0, 1.0) if lifetime > 0.0 else 0.0


## The ghost of contact `id` (an enemy's instance id), or an empty dictionary.
func ghost_for(id: int) -> Dictionary:
	for ghost: Dictionary in _ghosts:
		if int(ghost["id"]) == id:
			return ghost
	return {}


## Leaves a ghost at `position`. Replaces an older ghost of the same contact; when every slot is
## taken, the oldest ghost gives way.
func add_ghost(id: int, position: Vector3, type: StringName, display_name: String) -> void:
	clear_ghost(id)
	var slot: int = _cursor
	_cursor = (_cursor + 1) % max_ghosts
	for i: int in range(_ghosts.size() - 1, -1, -1):
		if int(_ghosts[i]["slot"]) == slot:
			_ghosts.remove_at(i)
	_ghosts.append({"id": id, "slot": slot, "position": position, "born": _clock, "type": type, "name": display_name})
	_write_slot(slot, position, lifetime)


## Clears contact `id`'s ghost, if it has one.
func clear_ghost(id: int) -> void:
	for i: int in range(_ghosts.size() - 1, -1, -1):
		if int(_ghosts[i]["id"]) == id:
			_write_slot(int(_ghosts[i]["slot"]), Vector3.ZERO, 0.0)
			_ghosts.remove_at(i)


## One-off write of a whole ghost (a ring on the floor and a sparse outline). Lifetime 0 hides it.
func _write_slot(slot: int, position: Vector3, life: float) -> void:
	var base: int = slot * _points_per_ghost
	var type: float = float(PointCloud.PointType.GHOST)
	for i: int in _ring_points:
		var angle: float = TAU * float(i) / float(_ring_points)
		var at: Vector3 = position + Vector3(cos(angle) * _ring_radius, _ring_height, sin(angle) * _ring_radius)
		_write(base + i, at, life, type)
	# The contact's own body shape (its model as it stood when it faded), else a capsule.
	var shell: PackedVector3Array = PulseTag.shell_points(_shell_radius, _shell_height, _shell_points)
	var turn := Basis.IDENTITY
	var slot_ghost: Dictionary = _ghost_in_slot(slot)
	if life > 0.0 and not slot_ghost.is_empty():
		var enemy: Object = instance_from_id(int(slot_ghost["id"])) if int(slot_ghost["id"]) > 0 else null
		var tag: PulseTag = SensorContacts._tag_of(enemy as Node) if enemy is Node else null
		if tag != null and tag.has_model_shell():
			shell = tag.body_points(_shell_points)
			turn = tag.global_transform.basis
	for i: int in shell.size():
		_write(base + _ring_points + i, position + turn * shell[i], life, type)


func _ghost_in_slot(slot: int) -> Dictionary:
	for ghost: Dictionary in _ghosts:
		if int(ghost["slot"]) == slot:
			return ghost
	return {}


func _write(index: int, at: Vector3, life: float, type: float) -> void:
	_mm.set_instance_transform(index, Transform3D(Basis.IDENTITY, at))
	_mm.set_instance_custom_data(index, Color(_clock, life, type, randf()))
	points_written += 1


func _on_contact_faded(contact: Dictionary) -> void:
	add_ghost(int(contact["id"]), contact["position"], contact["type"], contact["name"])


func _on_enemy_tagged(enemy: Node3D, _distance: float) -> void:
	if enemy != null:
		clear_ghost(enemy.get_instance_id())


func _on_enemy_killed(enemy: Node3D, _position: Vector3) -> void:
	if enemy != null:
		clear_ghost(enemy.get_instance_id())
