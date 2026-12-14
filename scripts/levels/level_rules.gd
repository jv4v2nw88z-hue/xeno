class_name LevelRules
extends RefCounted
## The two rules every piece of level geometry follows (docs/decisions.md, "Unscanned geometry is
## never drawn"), as checks the tests share:
##   1. Every black stand-in mesh is on render layer 2 ("unseen") and no other layer.
##   2. Every level collider (StaticBody3D, AnimatableBody3D) is on physics layer 1 ("world") only.
##      Pickups (group "pickup", physics layer 4) are Agent 3's and keep their own layer.
## The checks work on instanced scenes whether or not they are in the tree.

const WORLD_LAYER_BIT: int = 1
const PICKUP_GROUP: StringName = &"pickup"
const SENSOR_MATERIAL: StandardMaterial3D = preload("res://assets/materials/sensor_black.tres")


## Paths (relative to root) of black meshes that are not on the unseen layer only.
static func unseen_violations(root: Node) -> PackedStringArray:
	var out := PackedStringArray()
	for mesh_node: MeshInstance3D in black_meshes(root):
		if mesh_node.layers != TopDownCamera.UNSEEN_LAYER_BIT:
			out.append(str(root.get_path_to(mesh_node)))
	return out


## Every MeshInstance3D under root (root included) that draws with the black sensor material.
static func black_meshes(root: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	var nodes: Array[Node] = root.find_children("*", "MeshInstance3D", true, false)
	if root is MeshInstance3D:
		nodes.append(root)
	for node: Node in nodes:
		var mesh_node := node as MeshInstance3D
		if uses_sensor_material(mesh_node):
			out.append(mesh_node)
	return out


static func uses_sensor_material(mesh_node: MeshInstance3D) -> bool:
	if mesh_node.mesh == null:
		return false
	for surface: int in mesh_node.mesh.get_surface_count():
		if mesh_node.get_active_material(surface) == SENSOR_MATERIAL:
			return true
	return false


## Paths of level colliders that are not on physics layer 1 only, or that have no shape.
static func collider_violations(root: Node) -> PackedStringArray:
	var out := PackedStringArray()
	for body: CollisionObject3D in level_bodies(root):
		var shapes: Array[Node] = body.find_children("*", "CollisionShape3D", false, false)
		if body.collision_layer != WORLD_LAYER_BIT or shapes.is_empty():
			out.append(str(root.get_path_to(body)))
	return out


## Every StaticBody3D and AnimatableBody3D under root (root included) that is level geometry.
static func level_bodies(root: Node) -> Array[CollisionObject3D]:
	var out: Array[CollisionObject3D] = []
	var nodes: Array[Node] = root.find_children("*", "StaticBody3D", true, false)
	if root is StaticBody3D:
		nodes.append(root)
	for node: Node in nodes:
		if not _is_pickup(node):
			out.append(node as CollisionObject3D)
	return out


## Bounds of a body's collision shapes: world space, or the body's own space if `local`. The body
## must be in the tree.
static func collider_bounds(body: Node3D, local: bool = false) -> AABB:
	var to_space: Transform3D = body.global_transform.affine_inverse() if local else Transform3D.IDENTITY
	var bounds := AABB()
	var first: bool = true
	for node: Node in body.find_children("*", "CollisionShape3D", true, false):
		var shape_node := node as CollisionShape3D
		if shape_node.shape == null or shape_node.disabled:
			continue
		var box: AABB = to_space * shape_node.global_transform * shape_node.shape.get_debug_mesh().get_aabb()
		bounds = box if first else bounds.merge(box)
		first = false
	return bounds


static func _is_pickup(node: Node) -> bool:
	# Instanced but not yet in the tree, a Pickup has not joined its group: check its class too.
	return node.is_in_group(PICKUP_GROUP) or node is Pickup
