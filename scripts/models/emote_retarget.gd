class_name EmoteRetarget
extends RefCounted
## Turns an EmoteClip (Mixamo motion in its own skeleton space) into an Animation for `skeleton`,
## matched by bone name. Each target bone is first lined up with the clip's T-pose (its rest
## direction turned onto the source bone's rest direction), then turned by the same amount the
## source bone turns from its rest in each frame. The hips' movement is scaled by the ratio of hip
## heights. Bones the clip lacks (fingers, extra bones) follow their parent in their own rest pose.
## The result is rotation tracks for every bone and one position track for the hips; WARDEN-7's
## mesh, materials and other clips are untouched.

const HIPS: String = "mixamorig_Hips"
const LEFT_LEG: String = "mixamorig_LeftUpLeg"
const RIGHT_LEG: String = "mixamorig_RightUpLeg"
const XZ: Vector3 = Vector3(1.0, 0.0, 1.0)
const MIN_LENGTH: float = 0.000001


## The Animation for `clip` on `skeleton`; `track_prefix` is the path from the AnimationPlayer's
## root node to the skeleton (e.g. "Armature/Skeleton3D"). Null when the skeleton has no hips.
static func build(clip: EmoteClip, skeleton: Skeleton3D, track_prefix: String, loop: bool) -> Animation:
	var count: int = skeleton.get_bone_count()
	var hips: int = skeleton.find_bone(HIPS)
	var src_hips: int = clip.bone_index(HIPS)
	if hips < 0 or src_hips < 0:
		return null
	# Target rest in skeleton space.
	var t_rest_rot: Array[Quaternion] = []
	var t_rest_pos: Array[Vector3] = []
	for b: int in count:
		var rest: Transform3D = skeleton.get_bone_global_rest(b)
		t_rest_rot.append(rest.basis.get_rotation_quaternion())
		t_rest_pos.append(rest.origin)
	# Turn the clip's space to face the way the target does (by the line from right to left hip).
	var yaw := Quaternion.IDENTITY
	var sl: int = clip.bone_index(LEFT_LEG)
	var sr: int = clip.bone_index(RIGHT_LEG)
	var tl: int = skeleton.find_bone(LEFT_LEG)
	var tr: int = skeleton.find_bone(RIGHT_LEG)
	if sl >= 0 and sr >= 0 and tl >= 0 and tr >= 0:
		var s_side: Vector3 = ((clip.rest_position(sl) - clip.rest_position(sr)) * XZ).normalized()
		var t_side: Vector3 = ((t_rest_pos[tl] - t_rest_pos[tr]) * XZ).normalized()
		if s_side.length() > MIN_LENGTH and t_side.length() > MIN_LENGTH:
			yaw = Quaternion(s_side, t_side)
	# Which clip bone drives each target bone, and the line-up turn of each.
	var source: PackedInt32Array = []
	var align: Array[Quaternion] = []
	for b: int in count:
		source.append(clip.bone_index(skeleton.get_bone_name(b)))
		align.append(Quaternion.IDENTITY)
	var order: PackedInt32Array = _parents_first(skeleton)
	for b: int in order:
		var parent: int = skeleton.get_bone_parent(b)
		if source[b] < 0:
			continue
		var child: int = _driven_child(skeleton, b, source)
		if child < 0:
			align[b] = align[parent] if parent >= 0 else Quaternion.IDENTITY
			continue
		var t_dir: Vector3 = t_rest_pos[child] - t_rest_pos[b]
		var s_dir: Vector3 = yaw * (clip.rest_position(source[child]) - clip.rest_position(source[b]))
		if t_dir.length() < MIN_LENGTH or s_dir.length() < MIN_LENGTH:
			align[b] = align[parent] if parent >= 0 else Quaternion.IDENTITY
			continue
		align[b] = Quaternion(t_dir.normalized(), s_dir.normalized())
	var s_rest_inv: Array[Quaternion] = []
	for b: int in count:
		s_rest_inv.append((yaw * clip.rest_rotation(source[b]) * yaw.inverse()).inverse() if source[b] >= 0 else Quaternion.IDENTITY)
	var src_hips_y: float = clip.rest_position(src_hips).y
	var scale: float = t_rest_pos[hips].y / src_hips_y if absf(src_hips_y) > MIN_LENGTH else 1.0
	var src_hips_rest: Vector3 = clip.rest_position(src_hips)
	# Tracks.
	var anim := Animation.new()
	anim.length = clip.length
	anim.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	var rot_tracks: PackedInt32Array = []
	for b: int in count:
		var track: int = anim.add_track(Animation.TYPE_ROTATION_3D)
		anim.track_set_path(track, NodePath("%s:%s" % [track_prefix, skeleton.get_bone_name(b)]))
		rot_tracks.append(track)
	var pos_track: int = anim.add_track(Animation.TYPE_POSITION_3D)
	anim.track_set_path(pos_track, NodePath("%s:%s" % [track_prefix, HIPS]))
	var hips_parent_inv := Transform3D.IDENTITY
	if skeleton.get_bone_parent(hips) >= 0:
		hips_parent_inv = skeleton.get_bone_global_rest(skeleton.get_bone_parent(hips)).affine_inverse()
	var globals: Array[Quaternion] = []
	globals.resize(count)
	for f: int in clip.frame_count():
		var time: float = float(f) / clip.fps
		for b: int in order:
			var parent: int = skeleton.get_bone_parent(b)
			var parent_global: Quaternion = globals[parent] if parent >= 0 else Quaternion.IDENTITY
			var parent_rest: Quaternion = t_rest_rot[parent] if parent >= 0 else Quaternion.IDENTITY
			var global: Quaternion
			if source[b] >= 0:
				var s_now: Quaternion = yaw * clip.rotation_at(f, source[b]) * yaw.inverse()
				global = (s_now * s_rest_inv[b] * align[b] * t_rest_rot[b]).normalized()
			else:
				global = (parent_global * parent_rest.inverse() * t_rest_rot[b]).normalized()
			globals[b] = global
			anim.rotation_track_insert_key(rot_tracks[b], time, (parent_global.inverse() * global).normalized())
		var moved: Vector3 = yaw * (clip.hips_at(f) - src_hips_rest) * scale
		anim.position_track_insert_key(pos_track, time, hips_parent_inv * (t_rest_pos[hips] + moved))
	return anim


## Bone indices with every parent before its children.
static func _parents_first(skeleton: Skeleton3D) -> PackedInt32Array:
	var order: PackedInt32Array = []
	var stack: Array[int] = []
	for b: int in skeleton.get_parentless_bones():
		stack.append(b)
	while not stack.is_empty():
		var b: int = stack.pop_back()
		order.append(b)
		for c: int in skeleton.get_bone_children(b):
			stack.append(c)
	return order


## The child of `bone` (in the target skeleton) that the clip also drives, to aim the bone along;
## the spine chain first (so the hips point up the spine, not down a leg). -1 when none.
static func _driven_child(skeleton: Skeleton3D, bone: int, source: PackedInt32Array) -> int:
	var best: int = -1
	for c: int in skeleton.get_bone_children(bone):
		if source[c] < 0:
			continue
		var name_: String = skeleton.get_bone_name(c)
		if name_.contains("Spine") or name_.contains("Neck") or name_.contains("Head"):
			return c
		if best < 0:
			best = c
	return best
