class_name OkaforBody
extends StaticBody3D
## Sgt. Okafor's body, lying beside his dog tags (docs/04-characters.md: you unlock him by finding his
## body and dog tags in a run). Like every prop it is dark to the camera (its meshes on render
## layer 2 only, in sensor black) and solid to the lidar (physics layer 1, a convex shape per part),
## so a scan draws it as a figure on the floor. CharacterUnlockTracker.place_item() puts one beside
## the tags with place_beside(). Tuning: data/models.json okafor_body.

const DATA_FILE: String = "models"
const KEY: String = "okafor_body."
const GROUP: StringName = &"okafor_body"
const UNSEEN_LAYER: int = 2
const WORLD_LAYER_BIT: int = 1
const BLACK: Material = preload("res://assets/materials/sensor_black.tres")
## The free-space check sits this many radii above the floor, clear of the floor itself.
const CLEAR_LIFT_FRAC: float = 1.0

var model: Node3D


func _ready() -> void:
	add_to_group(GROUP)
	collision_layer = WORLD_LAYER_BIT
	collision_mask = 0
	model = (load(Data.text(DATA_FILE, KEY + "model")) as PackedScene).instantiate() as Node3D
	model.name = "Model"
	add_child(model)
	for node: Node in model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		mi.layers = UNSEEN_LAYER
		mi.material_override = BLACK
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var shape := CollisionShape3D.new()
		shape.name = mi.name + "Shape"
		shape.shape = mi.mesh.create_convex_shape(true, true)
		shape.transform = _local_to(mi, self)
		add_child(shape)


## The transform of `node` relative to its ancestor `root`.
static func _local_to(node: Node3D, root: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var n: Node3D = node
	while n != null and n != root:
		t = n.transform * t
		n = n.get_parent() as Node3D
	return t


## Lays a body beside `item` (a placed pickup), on the first of the offsets in data/models.json that
## has room. Returns it, or null if none had room.
static func place_beside(item: Node3D) -> OkaforBody:
	var parent := item.get_parent() as Node3D
	if parent == null or not item.is_inside_tree():
		return null
	var space := item.get_world_3d().direct_space_state
	var radius: float = Data.num(DATA_FILE, KEY + "clear_radius_m")
	var sphere := SphereShape3D.new()
	sphere.radius = radius
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = sphere
	query.collision_mask = WORLD_LAYER_BIT
	var offsets: Array = Data.section(DATA_FILE, "okafor_body").get("body_offsets_m", []) as Array
	for offset: Variant in offsets:
		var o: Array = offset as Array
		var at: Vector3 = item.global_position + Vector3(float(o[0]), float(o[1]), float(o[2]))
		query.transform = Transform3D(Basis.IDENTITY, at + Vector3.UP * radius * (1.0 + CLEAR_LIFT_FRAC))
		if not space.intersect_shape(query, 1).is_empty():
			continue
		var body := OkaforBody.new()
		body.name = "OkaforBody"
		parent.add_child(body)
		body.global_position = Vector3(at.x, item.global_position.y, at.z)
		body.rotation.y = atan2(-float(o[0]), -float(o[2]))
		return body
	return null
