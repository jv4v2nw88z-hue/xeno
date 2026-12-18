extends SceneTree
## Carries a baked Mixamo clip library from one game skeleton onto another that shares the rig
## (docs/mixamo-motion.md "Ines"): WARDEN-7's warden_7_mixamo.tres onto Ines's own bones, fingers
## included (they follow the hand). Run with the real project (the models are imported):
##   godot --headless --path . --script res://tools/mixamo/retarget_library.gd -- <retarget.json> <character id>
## Per clip and frame: the source bones' world-space turn away from the source rest pose is applied to
## the target's own rest pose (so each skeleton keeps its own proportions and A-pose), and the hips'
## height-relative travel scales by the two hip heights. The leg swing is shortened by the stride
## scale (data/mixamo_retarget.json) so the clips' ground speed matches her smaller legs. Rotation
## tracks plus the hips' position track only, optimised, written as one text AnimationLibrary.

const HIPS: String = "mixamorig_Hips"


func _init() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var cfg: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var entry: Dictionary = cfg["characters"][args[1]]
	var src_scene := (load(String(cfg["source_model"])) as PackedScene).instantiate()
	var dst_scene := (load(String(entry["model"])) as PackedScene).instantiate()
	root.add_child(src_scene)
	root.add_child(dst_scene)
	var src: Skeleton3D = src_scene.find_children("*", "Skeleton3D", true, false)[0]
	var dst: Skeleton3D = dst_scene.find_children("*", "Skeleton3D", true, false)[0]
	var prefix: String = String(src_scene.get_path_to(src)) + ":"
	var dst_prefix: String = String(dst_scene.get_path_to(dst)) + ":"
	var source_lib := load(String(cfg["source_library"])) as AnimationLibrary
	var out := AnimationLibrary.new()
	var fps: float = float(cfg["fps"])
	var hip_ratio: float = dst.get_bone_global_rest(dst.find_bone(HIPS)).origin.y / src.get_bone_global_rest(src.find_bone(HIPS)).origin.y
	var gait_scale: Dictionary = entry["leg_swing_scale"]
	var gait_lift: Dictionary = entry["hips_lift_frac"]
	var legs: Array = cfg["leg_bones"]
	var src_rest: Array[Quaternion] = []
	for i: int in src.get_bone_count():
		src_rest.append(src.get_bone_global_rest(i).basis.get_rotation_quaternion())
	var map: Dictionary = {}
	for i: int in dst.get_bone_count():
		var j: int = src.find_bone(dst.get_bone_name(i))
		if j >= 0:
			map[i] = j
	var alias: Dictionary = entry.get("alias", {})
	var names: Array = Array(source_lib.get_animation_list())
	for clip_name: StringName in names:
		# An aliased clip is made from another clip of the library (a sprint backwards from the back-pedal).
		var from_name: StringName = StringName(String(alias.get(String(clip_name), String(clip_name))))
		var a: Animation = source_lib.get_animation(from_name)
		var frames: int = maxi(int(round(a.length * fps)), 1)
		var swing: float = float(gait_scale.get(String(from_name).get_slice("_", 0), 1.0))
		var lift: float = float(gait_lift.get(String(from_name).get_slice("_", 0), 0.0))
		var n: Animation = Animation.new()
		n.length = a.length
		n.loop_mode = a.loop_mode
		var rot_track: Dictionary = {}
		for i: int in map:
			var k: int = n.add_track(Animation.TYPE_ROTATION_3D)
			n.track_set_path(k, NodePath(dst_prefix + dst.get_bone_name(i)))
			rot_track[i] = k
		var hips_i: int = dst.find_bone(HIPS)
		var pos_k: int = n.add_track(Animation.TYPE_POSITION_3D)
		n.track_set_path(pos_k, NodePath(dst_prefix + HIPS))
		var hips_rest: Vector3 = src.get_bone_rest(src.find_bone(HIPS)).origin
		var local_frames: Array = []
		for s: int in frames + 1:
			var t: float = minf(s / fps, a.length)
			local_frames.append(_source_locals(src, a, prefix, t))
		# Leg swing: scale the leg bones' world turn toward their mean over the clip.
		for s: int in frames + 1:
			var gq: Array[Quaternion] = _globals(src, local_frames[s])
			var delta_g: Array[Quaternion] = []
			for i: int in src.get_bone_count():
				delta_g.append(gq[i] * src_rest[i].inverse())
			local_frames[s] = {"local": local_frames[s], "delta": delta_g}
		for name_: String in legs:
			var b: int = src.find_bone(name_)
			var base: Quaternion = (local_frames[0]["delta"][b] as Quaternion)
			var ds: Array[Quaternion] = []
			var sum := Vector4.ZERO
			for s: int in frames + 1:
				var d: Quaternion = ((local_frames[s]["delta"][b] as Quaternion) * base.inverse()).normalized()
				if d.dot(Quaternion.IDENTITY) < 0.0:
					d = -d
				ds.append(d)
				sum += Vector4(d.x, d.y, d.z, d.w)
			var mean := Quaternion(sum.x, sum.y, sum.z, sum.w).normalized()
			for s: int in frames + 1:
				local_frames[s]["delta"][b] = mean.slerp(ds[s], swing) * base
		for s: int in frames + 1:
			var t3: float = minf(s / fps, a.length)
			var delta_q: Array = local_frames[s]["delta"]
			var gdst: Array[Quaternion] = []
			for i: int in dst.get_bone_count():
				var p: int = dst.get_bone_parent(i)
				var grest: Quaternion = dst.get_bone_global_rest(i).basis.get_rotation_quaternion()
				var g: Quaternion
				if map.has(i):
					g = ((delta_q[map[i]] as Quaternion) * grest).normalized()
				else:
					g = ((gdst[p] if p >= 0 else Quaternion.IDENTITY) * dst.get_bone_rest(i).basis.get_rotation_quaternion()).normalized()
				gdst.append(g)
			for i: int in map:
				var p2: int = dst.get_bone_parent(i)
				var l: Quaternion = (gdst[p2].inverse() * gdst[i]).normalized() if p2 >= 0 else gdst[i]
				n.rotation_track_insert_key(rot_track[i], t3, l)
			var hp: Vector3 = _hips_position(src, local_frames[s]["local"], prefix, a, t3, hips_rest)
			var hp_t: Vector3 = hp * hip_ratio
			hp_t.y += lift * dst.get_bone_global_rest(hips_i).origin.y
			n.position_track_insert_key(pos_k, t3, hp_t)
		n.optimize(float(cfg["optimize"]["velocity_err"]), float(cfg["optimize"]["angular_err"]), int(cfg["optimize"]["precision"]))
		if bool(cfg["optimize"]["compress"]):
			n.compress()
		out.add_animation(clip_name, n)
		print("%-18s %.2fs" % [clip_name, a.length])
	var err: Error = ResourceSaver.save(out, String(entry["output"]))
	if err != OK:
		push_error("retarget_library: could not save %s (%d)" % [entry["output"], err])
	quit(0 if err == OK else 1)


## The source clip's local rotation per bone at `t` (rest where the clip has no track).
func _source_locals(sk: Skeleton3D, a: Animation, prefix: String, t: float) -> Array[Quaternion]:
	var lq: Array[Quaternion] = []
	for i: int in sk.get_bone_count():
		lq.append(sk.get_bone_rest(i).basis.get_rotation_quaternion())
	for k: int in a.get_track_count():
		if a.track_get_type(k) != Animation.TYPE_ROTATION_3D:
			continue
		var b: int = sk.find_bone(str(a.track_get_path(k)).get_slice(":", 1))
		if b >= 0:
			lq[b] = a.rotation_track_interpolate(k, t)
	return lq


func _globals(sk: Skeleton3D, lq: Array[Quaternion]) -> Array[Quaternion]:
	var gq: Array[Quaternion] = []
	for i: int in sk.get_bone_count():
		var p: int = sk.get_bone_parent(i)
		gq.append(lq[i] if p < 0 else (gq[p] * lq[i]).normalized())
	return gq


func _hips_position(sk: Skeleton3D, _lq: Array, _prefix: String, a: Animation, t: float, rest: Vector3) -> Vector3:
	for k: int in a.get_track_count():
		if a.track_get_type(k) == Animation.TYPE_POSITION_3D and str(a.track_get_path(k)).ends_with(":" + HIPS):
			return a.position_track_interpolate(k, t)
	return rest
