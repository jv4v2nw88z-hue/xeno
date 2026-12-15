class_name HoldClearance
extends RefCounted
## Measures how far a skinned character (CharacterRig, skinned mode) and the weapon it holds go into
## each other, both ways, with the mesh posed on the CPU from SkinnedPose.posed_bones (keep_bones):
## - body in rifle: body points (vertices and points along every edge) inside the rifle's closed
##   surface, so a stock pushed into the chest counts;
## - rifle in body: points on the rifle's surface inside the body's closed surface, put down to the
##   nearest body part, so a thin barrel through a thick forearm counts.
## "Inside" is a ray test against the triangles, so the hollow stock frame and the gap behind the
## pistol grip are empty space. The hands hold the grips, so they are left out of the caller's bone
## list. Used by test_model_skinned and tools/godot/hold_check.gd (docs/weapon-hold.md).
## Untyped where it touches CharacterRig, so a tool script run with -s (no autoloads) can load it.

## Bin length along the barrel for the triangle lists, and the spacing of the points sampled along
## the rifle's edges.
const BIN_M: float = 0.02
const SAMPLE_M: float = 0.02
## How far around the rifle the body is kept for rifle_in_body.
const REACH_M: float = 0.05
## Rifle points closer than this to one already taken are dropped.
const DEDUPE_M: float = 0.01
## The rays of the inside test.
const RAYS: Array[Vector3] = [Vector3.RIGHT, Vector3.LEFT, Vector3.UP]
## A vertex counts as a part's when its biggest skin weight is that part's bone and at least this.
const OWN_WEIGHT: float = 0.5
const HITS_KEY: String = "_hits"
## The muzzle flash is not part of the rifle.
const FLASH_PREFIX: String = "Flash"


## Every visible mesh of the held weapon (the body and a shown magazine; not the muzzle flash).
static func weapon_meshes(weapon: Node3D) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for node: Node in weapon.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh != null and mi.is_visible_in_tree() and not String(mi.name).begins_with(FLASH_PREFIX):
			out.append(mi)
	return out


## Points on the weapon's surface in weapon space: its vertices and points every SAMPLE_M along every
## triangle edge.
static func rifle_points(weapon: Node3D) -> PackedVector3Array:
	var out := PackedVector3Array()
	var seen: Dictionary = {}
	var to_weapon: Transform3D = weapon.global_transform.affine_inverse()
	for mi: MeshInstance3D in weapon_meshes(weapon):
		var t: Transform3D = to_weapon * mi.global_transform
		for surface: int in mi.mesh.get_surface_count():
			var arrays: Array = mi.mesh.surface_get_arrays(surface)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			var count: int = index.size() if not index.is_empty() else verts.size()
			for i: int in range(0, count - 2, 3):
				var tri: Array[Vector3] = []
				for k: int in 3:
					tri.append(t * verts[index[i + k] if not index.is_empty() else i + k])
				for k: int in 3:
					var a: Vector3 = tri[k]
					var b: Vector3 = tri[(k + 1) % 3]
					var steps: int = maxi(1, ceili(a.distance_to(b) / SAMPLE_M))
					for s: int in steps:
						var p: Vector3 = a.lerp(b, float(s) / steps)
						var key := Vector3i((p / DEDUPE_M).floor())
						if not seen.has(key):
							seen[key] = true
							out.append(p)
	return out


## The rifle's closed surface for body_in_rifle: its triangles in weapon space, filed by BIN_M bins
## along z (a triangle goes in every bin it spans), and the box around them.
static func rifle_shape(weapon: Node3D) -> Dictionary:
	var tris := PackedVector3Array()
	var to_weapon: Transform3D = weapon.global_transform.affine_inverse()
	for mi: MeshInstance3D in weapon_meshes(weapon):
		var t: Transform3D = to_weapon * mi.global_transform
		for surface: int in mi.mesh.get_surface_count():
			var arrays: Array = mi.mesh.surface_get_arrays(surface)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			var count: int = index.size() if not index.is_empty() else verts.size()
			for i: int in range(0, count - 2, 3):
				for k: int in 3:
					tris.append(t * verts[index[i + k] if not index.is_empty() else i + k])
	return shape_of(tris)


## Triangles (three points each) filed for inside(): {"bins": z bin -> PackedVector3Array, "box": AABB}.
static func shape_of(tris: PackedVector3Array) -> Dictionary:
	var bins: Dictionary = {}
	var box := AABB(tris[0], Vector3.ZERO) if not tris.is_empty() else AABB()
	for i: int in range(0, tris.size() - 2, 3):
		var lo: float = minf(tris[i].z, minf(tris[i + 1].z, tris[i + 2].z))
		var hi: float = maxf(tris[i].z, maxf(tris[i + 1].z, tris[i + 2].z))
		for k: int in 3:
			box = box.expand(tris[i + k])
		for b: int in range(floori(lo / BIN_M), floori(hi / BIN_M) + 1):
			if not bins.has(b):
				bins[b] = PackedVector3Array()
			var list: PackedVector3Array = bins[b]
			list.append_array([tris[i], tris[i + 1], tris[i + 2]])
			bins[b] = list
	return {"bins": bins, "box": box}


## Whether p is inside a shape from shape_of: rays along +x, -x and +y each cross its surface an odd
## number of times, two of three agreeing (so one ray through a small gap in the mesh doesn't decide).
static func inside(shape: Dictionary, p: Vector3) -> bool:
	if not (shape["box"] as AABB).has_point(p):
		return false
	var bins: Dictionary = shape["bins"]
	var b: int = floori(p.z / BIN_M)
	if not bins.has(b):
		return false
	var tris: PackedVector3Array = bins[b]
	var odd: int = 0
	for dir: Vector3 in RAYS:
		var crossings: int = 0
		for i: int in range(0, tris.size() - 2, 3):
			if Geometry3D.ray_intersects_triangle(p, dir, tris[i], tris[i + 1], tris[i + 2]) != null:
				crossings += 1
		odd += crossings % 2
	return odd >= 2


## The posed skinned vertices of `rig`'s model (global), each with the bone that owns it (-1 when no
## weight reaches OWN_WEIGHT); and per bone the box of its own vertices in the bone's space
## (skeleton units). Empty when the pose isn't kept.
static func posed_body(rig) -> Dictionary:
	var sk: Skeleton3D = rig.skeleton
	var posed: Array[Transform3D] = rig.pose.posed_bones
	if posed.size() != sk.get_bone_count():
		return {}
	var points := PackedVector3Array()
	var owners := PackedInt32Array()
	var edge_points := PackedVector3Array()
	var edge_owners := PackedInt32Array()
	var tris := PackedVector3Array()
	var base: int = 0
	for node: Node in rig.model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.skin == null or not mi.is_visible_in_tree():
			continue
		var binds: Array[Transform3D] = []
		var bind_bone: PackedInt32Array = []
		for b: int in mi.skin.get_bind_count():
			var bone: int = mi.skin.get_bind_bone(b)
			if bone < 0:
				bone = sk.find_bone(mi.skin.get_bind_name(b))
			bind_bone.append(bone)
			binds.append(mi.skin.get_bind_pose(b))
		for surface: int in mi.mesh.get_surface_count():
			var arrays: Array = mi.mesh.surface_get_arrays(surface)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
			var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
			var per: int = bones.size() / verts.size()
			for v: int in verts.size():
				var top: int = 0
				var at := Vector3.ZERO
				for k: int in per:
					var w: float = weights[v * per + k]
					if w > weights[v * per + top]:
						top = k
					if w > 0.0:
						var b: int = bones[v * per + k]
						at += (posed[bind_bone[b]] * binds[b] * verts[v]) * w
				points.append(sk.global_transform * at)
				var owner: int = -1
				if weights[v * per + top] >= OWN_WEIGHT:
					owner = bind_bone[bones[v * per + top]]
				owners.append(owner)
			# Points along every triangle edge, owned by the edge's first vertex.
			var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			for i: int in range(0, index.size() - 2, 3):
				tris.append_array([points[base + index[i]], points[base + index[i + 1]], points[base + index[i + 2]]])
				for k: int in 3:
					var a: int = base + index[i + k]
					var b: int = base + index[i + (k + 1) % 3]
					var pa: Vector3 = points[a]
					var pb: Vector3 = points[b]
					var steps: int = ceili(pa.distance_to(pb) / SAMPLE_M)
					for s: int in range(1, steps):
						edge_points.append(pa.lerp(pb, float(s) / steps))
						edge_owners.append(owners[a])
			base = points.size()
	points.append_array(edge_points)
	owners.append_array(edge_owners)
	return {"points": points, "owners": owners, "tris": tris}


## How many body points of each part in `bone_names` are inside the rifle's closed surface
## (rifle_shape). keep_hits: also list where they are (weapon space) under HITS_KEY.
static func body_in_rifle(rig, body: Dictionary, shape: Dictionary, bone_names: PackedStringArray, keep_hits: bool = false) -> Dictionary:
	var out: Dictionary = {}
	var hits := PackedVector3Array()
	var wanted: Dictionary = _wanted(rig, bone_names, out)
	var to_weapon: Transform3D = (rig.weapon as Node3D).global_transform.affine_inverse()
	var points: PackedVector3Array = body["points"]
	var owners: PackedInt32Array = body["owners"]
	for i: int in points.size():
		if not wanted.has(owners[i]):
			continue
		var p: Vector3 = to_weapon * points[i]
		if inside(shape, p):
			out[wanted[owners[i]]] += 1
			if keep_hits:
				hits.append(p)
	if keep_hits:
		out[HITS_KEY] = hits
	return out


## How many rifle surface points (rifle_points) are inside the posed body's closed surface, each put
## down to the part that owns the nearest body point (only parts in `bone_names` count, so a rifle
## point in the hand that holds it doesn't).
static func rifle_in_body(rig, body: Dictionary, rifle: PackedVector3Array, bone_names: PackedStringArray, keep_hits: bool = false) -> Dictionary:
	var out: Dictionary = {}
	var hits: Array[String] = []
	var wanted: Dictionary = _wanted(rig, bone_names, out)
	var to_weapon: Transform3D = (rig.weapon as Node3D).global_transform.affine_inverse()
	var box := AABB(rifle[0], Vector3.ZERO) if not rifle.is_empty() else AABB()
	for p: Vector3 in rifle:
		box = box.expand(p)
	box = box.grow(REACH_M)
	# Only the body near the rifle: a ray along x or y from a rifle point meets nothing outside the
	# rifle's y and z span, so cutting the body there keeps every crossing that counts.
	var cut := PackedVector3Array()
	var tris: PackedVector3Array = body["tris"]
	for i: int in range(0, tris.size() - 2, 3):
		var a: Vector3 = to_weapon * tris[i]
		var b: Vector3 = to_weapon * tris[i + 1]
		var c: Vector3 = to_weapon * tris[i + 2]
		if maxf(a.z, maxf(b.z, c.z)) < box.position.z or minf(a.z, minf(b.z, c.z)) > box.end.z:
			continue
		cut.append_array([a, b, c])
	var near := PackedVector3Array()
	var near_owner := PackedInt32Array()
	var points: PackedVector3Array = body["points"]
	var owners: PackedInt32Array = body["owners"]
	for i: int in points.size():
		var p: Vector3 = to_weapon * points[i]
		if box.has_point(p):
			near.append(p)
			near_owner.append(owners[i])
	if cut.is_empty() or near.is_empty():
		return out
	var shape: Dictionary = shape_of(cut)
	for p: Vector3 in rifle:
		if not inside(shape, p):
			continue
		var best: int = -1
		var best_d: float = INF
		for i: int in near.size():
			var d: float = near[i].distance_squared_to(p)
			if d < best_d:
				best_d = d
				best = i
		if best >= 0 and wanted.has(near_owner[best]):
			out[wanted[near_owner[best]]] += 1
			if keep_hits:
				hits.append("%s z%.2f y%.2f x%.2f" % [String(wanted[near_owner[best]]).trim_prefix("mixamorig_"), snappedf(p.z, 0.05), snappedf(p.y, 0.05), snappedf(p.x, 0.02)])
	if keep_hits:
		out[HITS_KEY] = hits
	return out


## Bone index -> name for `bone_names`, each set to 0 in `out`.
static func _wanted(rig, bone_names: PackedStringArray, out: Dictionary) -> Dictionary:
	var wanted: Dictionary = {}
	for name_: String in bone_names:
		wanted[(rig.skeleton as Skeleton3D).find_bone(name_)] = name_
		out[name_] = 0
	return wanted


## Both counts added up per part.
static func total(a: Dictionary, b: Dictionary) -> int:
	var n: int = 0
	for v: Variant in a.values():
		n += int(v)
	for v: Variant in b.values():
		n += int(v)
	return n
