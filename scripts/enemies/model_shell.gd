class_name ModelShell
extends RefCounted
## Points spread over an enemy model's surface in its current pose, for the lidar shell
## (PulseTag) and the death snapshots (EnemyCorpse). The model is rigid parts (one MeshInstance3D
## per body part, animated by node transforms; tools/blender/build_enemy_models.py), so a pose is
## just the parts' transforms: no skinning on the CPU.
## Each call picks fresh points (by triangle area, own random generator), then moves each by its
## part's transform into the caller's space. It runs once per scan that touches the enemy, never
## every frame. The jitter uses the global randf(), three numbers a point like the capsule shell,
## so swapping a capsule for a model doesn't change what the rest of a seeded test draws.

## Random wobble on each point, as on the capsule shell (PulseTag.SHELL_JITTER_M).
const JITTER_M: float = 0.02
const SEED: int = 0x5eed

## Triangles of each mesh resource (shared by every enemy using it): Mesh -> [PackedVector3Array
## of corners, three a triangle, PackedFloat32Array of running area].
static var _mesh_cache: Dictionary = {}

var _parts: Array[MeshInstance3D] = []
## Running area over all parts in rest scale, and the part each triangle belongs to.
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
		var tris: Array = _triangles(mi.mesh)
		var running: PackedFloat32Array = tris[1]
		if running.is_empty():
			continue
		var part: int = shell._parts.size()
		shell._parts.append(mi)
		var base: float = total
		for i: int in running.size():
			shell._running.append(base + running[i])
			shell._tri_part.append(part)
			shell._tri_index.append(i)
		total = base + running[running.size() - 1]
	return shell if not shell._parts.is_empty() else null


## Total surface area at rest (square metres), for tests.
func area() -> float:
	return _running[_running.size() - 1] if not _running.is_empty() else 0.0


func part_count() -> int:
	return _parts.size()


## `count` points on the surface as posed now, in the space of `space` (its local coordinates).
func points(count: int, space: Node3D) -> PackedVector3Array:
	var out := PackedVector3Array()
	out.resize(count)
	var to_space: Transform3D = space.global_transform.affine_inverse()
	var xforms: Array[Transform3D] = []
	for mi: MeshInstance3D in _parts:
		xforms.append(to_space * mi.global_transform)
	var total: float = area()
	for n: int in count:
		var pick: int = _running.bsearch(_rng.randf() * total)
		pick = mini(pick, _running.size() - 1)
		var part: int = _tri_part[pick]
		var corners: PackedVector3Array = _triangles(_parts[part].mesh)[0]
		var t: int = _tri_index[pick] * 3
		var u: float = _rng.randf()
		var v: float = _rng.randf()
		if u + v > 1.0:
			u = 1.0 - u
			v = 1.0 - v
		var local: Vector3 = corners[t] + (corners[t + 1] - corners[t]) * u + (corners[t + 2] - corners[t]) * v
		var jitter := Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * JITTER_M
		out[n] = xforms[part] * local + jitter
	return out


static func _triangles(mesh: Mesh) -> Array:
	if _mesh_cache.has(mesh):
		return _mesh_cache[mesh]
	var corners := PackedVector3Array()
	var running := PackedFloat32Array()
	var total: float = 0.0
	for s: int in mesh.get_surface_count():
		var arrays: Array = mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		var count: int = indices.size() if not indices.is_empty() else verts.size()
		for i: int in range(0, count - 2, 3):
			var a: Vector3 = verts[indices[i] if not indices.is_empty() else i]
			var b: Vector3 = verts[indices[i + 1] if not indices.is_empty() else i + 1]
			var c: Vector3 = verts[indices[i + 2] if not indices.is_empty() else i + 2]
			var tri_area: float = (b - a).cross(c - a).length() * 0.5
			if tri_area <= 0.0:
				continue
			corners.append(a)
			corners.append(b)
			corners.append(c)
			total += tri_area
			running.append(total)
	var entry: Array = [corners, running]
	_mesh_cache[mesh] = entry
	return entry
