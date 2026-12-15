class_name ModelShell
extends RefCounted
## Points spread over an enemy model's surface in its current pose, for the lidar shell
## (PulseTag) and the death snapshots (EnemyCorpse). Two kinds of model part:
##  - rigid parts (one MeshInstance3D per body part, animated by node transforms;
##    tools/blender/build_enemy_models.py): a pose is just the parts' transforms;
##  - skinned meshes (a Meshy model: one MeshInstance3D with a Skin on a Skeleton3D): each picked
##    point is skinned on the CPU from its triangle's three corners (bone poses times bind poses,
##    weighted), so the points follow the animation frame by frame.
## Each call picks fresh points (by triangle area as the model stands at rest, own random
## generator), then moves each into the caller's space. It runs once per scan that touches the
## enemy, never every frame; only the picked triangles' corners are skinned, not the whole mesh.
## The jitter uses the global randf(), three numbers a point like the capsule shell, so swapping a
## capsule for a model doesn't change what the rest of a seeded test draws.

## Random wobble on each point, as on the capsule shell (PulseTag.SHELL_JITTER_M).
const JITTER_M: float = 0.02
const SEED: int = 0x5eed
## Keys of a cached mesh entry.
const K_CORNERS: String = "corners"
const K_RUNNING: String = "running"
const K_IDS: String = "ids"
const K_VERTS: String = "verts"
const K_BONES: String = "bones"
const K_WEIGHTS: String = "weights"
const K_STRIDE: String = "stride"

## Triangles of each mesh resource (shared by every enemy using it): Mesh -> Dictionary with the
## corners (three a triangle), the running area at rest in mesh space, and for a skinned mesh the
## vertex ids of each corner with the vertex positions, bone ids and weights.
static var _mesh_cache: Dictionary = {}

var _parts: Array[MeshInstance3D] = []
## The skeleton each part is skinned to (null for a rigid part).
var _skeletons: Array[Skeleton3D] = []
## Bone index of each of a part's skin binds (-1 when the bind names no bone of its skeleton).
var _bind_bones: Array[PackedInt32Array] = []
## Running area over all parts in the model's own space, the part of each triangle and its index.
var _running: PackedFloat32Array = PackedFloat32Array()
var _tri_part: PackedInt32Array = PackedInt32Array()
var _tri_index: PackedInt32Array = PackedInt32Array()
var _rng := RandomNumberGenerator.new()


## A shell over every MeshInstance3D under `model` (null if it has none).
static func from_model(model: Node3D) -> ModelShell:
	if model == null:
		return null
	var shell := ModelShell.new()
	shell._rng.seed = SEED
	var total: float = 0.0
	for node: Node in model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		var entry: Dictionary = _triangles(mi.mesh)
		var running: PackedFloat32Array = entry[K_RUNNING]
		if running.is_empty():
			continue
		var part: int = shell._parts.size()
		var skeleton: Skeleton3D = _skeleton_of(mi, entry)
		shell._parts.append(mi)
		shell._skeletons.append(skeleton)
		shell._bind_bones.append(_bind_bones_of(mi, skeleton))
		# Areas in the model's own space: a part's scale counts (a scaled-up boss part draws more
		# points), and a skinned mesh is measured as skinned at rest (bind poses carry its units).
		var corners: PackedVector3Array = entry[K_CORNERS]
		if skeleton != null:
			corners = shell._skin_corners(part, true)
		var to_model: Transform3D = _relative(model, mi)
		var areas := PackedFloat32Array()
		for t: int in range(0, corners.size(), 3):
			var a: Vector3 = to_model * corners[t]
			var b: Vector3 = to_model * corners[t + 1]
			var c: Vector3 = to_model * corners[t + 2]
			areas.append((b - a).cross(c - a).length() * 0.5)
		for i: int in areas.size():
			if areas[i] <= 0.0:
				continue
			total += areas[i]
			shell._running.append(total)
			shell._tri_part.append(part)
			shell._tri_index.append(i)
	return shell if not shell._running.is_empty() else null


## Total surface area at rest in the model's own space (square metres).
func area() -> float:
	return _running[_running.size() - 1] if not _running.is_empty() else 0.0


func part_count() -> int:
	return _parts.size()


## Whether any part is a skinned mesh (its points follow bones, not node transforms).
func is_skinned() -> bool:
	for skeleton: Skeleton3D in _skeletons:
		if skeleton != null:
			return true
	return false


## `count` points on the surface as posed now, in the space of `space` (its local coordinates).
func points(count: int, space: Node3D) -> PackedVector3Array:
	var out := PackedVector3Array()
	out.resize(count)
	if count <= 0 or _running.is_empty():
		return PackedVector3Array()
	var to_space: Transform3D = space.global_transform.affine_inverse()
	var xforms: Array[Transform3D] = []
	var bind_xforms: Array = []
	for part: int in _parts.size():
		var mi: MeshInstance3D = _parts[part]
		xforms.append(to_space * mi.global_transform)
		bind_xforms.append(_bind_xforms(part, false) if _skeletons[part] != null else [])
	var total: float = area()
	for n: int in count:
		var pick: int = _running.bsearch(_rng.randf() * total)
		pick = mini(pick, _running.size() - 1)
		var part: int = _tri_part[pick]
		var t: int = _tri_index[pick] * 3
		var entry: Dictionary = _triangles(_parts[part].mesh)
		var a: Vector3
		var b: Vector3
		var c: Vector3
		if _skeletons[part] != null:
			var ids: PackedInt32Array = entry[K_IDS]
			a = _skin_vertex(entry, ids[t], bind_xforms[part])
			b = _skin_vertex(entry, ids[t + 1], bind_xforms[part])
			c = _skin_vertex(entry, ids[t + 2], bind_xforms[part])
		else:
			var corners: PackedVector3Array = entry[K_CORNERS]
			a = corners[t]
			b = corners[t + 1]
			c = corners[t + 2]
		var u: float = _rng.randf()
		var v: float = _rng.randf()
		if u + v > 1.0:
			u = 1.0 - u
			v = 1.0 - v
		var local: Vector3 = a + (b - a) * u + (c - a) * v
		var jitter := Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * JITTER_M
		out[n] = xforms[part] * local + jitter
	return out


## The skeleton a part is skinned to, or null for a rigid part (no skin or no bone weights).
static func _skeleton_of(mi: MeshInstance3D, entry: Dictionary) -> Skeleton3D:
	if mi.skin == null or mi.skeleton.is_empty() or (entry[K_BONES] as PackedInt32Array).is_empty():
		return null
	return mi.get_node_or_null(mi.skeleton) as Skeleton3D


static func _bind_bones_of(mi: MeshInstance3D, skeleton: Skeleton3D) -> PackedInt32Array:
	var out := PackedInt32Array()
	if skeleton == null:
		return out
	for i: int in mi.skin.get_bind_count():
		var bone: int = mi.skin.get_bind_bone(i)
		if bone < 0:
			bone = skeleton.find_bone(String(mi.skin.get_bind_name(i)))
		out.append(bone)
	return out


## Each bind's skinning transform for part `part`: the bone's pose (or rest) times its bind pose.
func _bind_xforms(part: int, at_rest: bool) -> Array[Transform3D]:
	var skeleton: Skeleton3D = _skeletons[part]
	var skin: Skin = _parts[part].skin
	var out: Array[Transform3D] = []
	var bones: PackedInt32Array = _bind_bones[part]
	for i: int in bones.size():
		var bone: int = bones[i]
		if bone < 0:
			out.append(Transform3D.IDENTITY)
			continue
		var pose: Transform3D = skeleton.get_bone_global_rest(bone) if at_rest else skeleton.get_bone_global_pose(bone)
		out.append(pose * skin.get_bind_pose(i))
	return out


## Every triangle corner of skinned part `part`, skinned at rest (or in the current pose).
func _skin_corners(part: int, at_rest: bool) -> PackedVector3Array:
	var entry: Dictionary = _triangles(_parts[part].mesh)
	var ids: PackedInt32Array = entry[K_IDS]
	var binds: Array[Transform3D] = _bind_xforms(part, at_rest)
	var out := PackedVector3Array()
	out.resize(ids.size())
	for i: int in ids.size():
		out[i] = _skin_vertex(entry, ids[i], binds)
	return out


## Vertex `id` of a skinned mesh, moved by its weighted bones, in the mesh instance's space.
static func _skin_vertex(entry: Dictionary, id: int, binds: Array) -> Vector3:
	var verts: PackedVector3Array = entry[K_VERTS]
	var bones: PackedInt32Array = entry[K_BONES]
	var weights: PackedFloat32Array = entry[K_WEIGHTS]
	var stride: int = entry[K_STRIDE]
	var rest: Vector3 = verts[id]
	var sum := Vector3.ZERO
	var weight_sum: float = 0.0
	for k: int in stride:
		var w: float = weights[id * stride + k]
		if w <= 0.0:
			continue
		var bind: int = bones[id * stride + k]
		if bind < 0 or bind >= binds.size():
			continue
		sum += (binds[bind] as Transform3D) * rest * w
		weight_sum += w
	return sum / weight_sum if weight_sum > 0.0 else rest


## `node`'s transform relative to `model` (its parts' rest placement in the model's own space).
static func _relative(model: Node3D, node: Node3D) -> Transform3D:
	if model.is_inside_tree() and node.is_inside_tree():
		return model.global_transform.affine_inverse() * node.global_transform
	var xform: Transform3D = Transform3D.IDENTITY
	var walk: Node = node
	while walk != null and walk != model:
		if walk is Node3D:
			xform = (walk as Node3D).transform * xform
		walk = walk.get_parent()
	return xform


static func _triangles(mesh: Mesh) -> Dictionary:
	if _mesh_cache.has(mesh):
		return _mesh_cache[mesh]
	var corners := PackedVector3Array()
	var running := PackedFloat32Array()
	var ids := PackedInt32Array()
	var all_verts := PackedVector3Array()
	var all_bones := PackedInt32Array()
	var all_weights := PackedFloat32Array()
	var stride: int = 0
	var skinned: bool = true
	var total: float = 0.0
	for s: int in mesh.get_surface_count():
		var arrays: Array = mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES] if arrays[Mesh.ARRAY_BONES] != null else PackedInt32Array()
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS] if arrays[Mesh.ARRAY_WEIGHTS] != null else PackedFloat32Array()
		var surface_stride: int = bones.size() / verts.size() if not verts.is_empty() and not bones.is_empty() else 0
		if surface_stride == 0 or weights.size() != bones.size() or (stride != 0 and surface_stride != stride):
			skinned = false
		stride = surface_stride
		var base: int = all_verts.size()
		all_verts.append_array(verts)
		all_bones.append_array(bones)
		all_weights.append_array(weights)
		var count: int = indices.size() if not indices.is_empty() else verts.size()
		for i: int in range(0, count - 2, 3):
			var ia: int = indices[i] if not indices.is_empty() else i
			var ib: int = indices[i + 1] if not indices.is_empty() else i + 1
			var ic: int = indices[i + 2] if not indices.is_empty() else i + 2
			var a: Vector3 = verts[ia]
			var b: Vector3 = verts[ib]
			var c: Vector3 = verts[ic]
			var tri_area: float = (b - a).cross(c - a).length() * 0.5
			if tri_area <= 0.0 and not skinned:
				continue
			corners.append(a)
			corners.append(b)
			corners.append(c)
			ids.append(base + ia)
			ids.append(base + ib)
			ids.append(base + ic)
			total += tri_area
			running.append(total)
	var entry: Dictionary = {K_CORNERS: corners, K_RUNNING: running, K_IDS: ids, K_VERTS: all_verts,
		K_BONES: all_bones if skinned else PackedInt32Array(), K_WEIGHTS: all_weights if skinned else PackedFloat32Array(),
		K_STRIDE: stride if skinned else 0}
	_mesh_cache[mesh] = entry
	return entry
