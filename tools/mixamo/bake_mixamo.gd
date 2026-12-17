extends SceneTree
## Bakes Mixamo clips onto WARDEN-7's own skeleton (docs/mixamo-motion.md). Run by tools/mixamo/bake.sh in
## a scratch Godot project that holds the imported clips (names made file-safe) and the game model:
##   godot --headless --path <scratch> --script bake_mixamo.gd -- <manifest.json> <out.tres> <report.json> <model res path>
## For every clip in the manifest (data/mixamo.json): the clip's bone rotations are carried over as world
## space changes from Mixamo's T-pose onto the game model's A-pose (each game bone first swung to point
## the way the Mixamo bone points at rest, so the arms come out right), the hips' height scales by the
## two hip heights, and the hips' ground motion is handled per the clip's root mode. Gait loops get a
## shorter stride (leg swing scaled toward its mean) and start on the left foot's contact. The output is
## one AnimationLibrary of rotation and hips position tracks only, optimized, as text. The report gives
## each clip's length and, for gaits, its true speed measured from the planted feet (m/s, game scale),
## for data/models.json.

const ROOT_LOOP: String = "loop"
const ROOT_STILL: String = "still"
const ROOT_KEEP: String = "keep"
const ROOT_TURN: String = "turn"
const WINDOW_START: String = "start"
const WINDOW_STOP: String = "stop"
const HIPS: String = "mixamorig_Hips"

var m: Dictionary
var game: Skeleton3D
var track_prefix: String
## Game bone index -> clip bone name; game rest globals (quaternions) and swung rests.
var mapped: Dictionary = {}
var game_rest_q: Array[Quaternion] = []
var swung_rest_q: Array[Quaternion] = []
var game_scale_m: float = 1.0


func _init() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	m = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var out_path: String = args[1]
	var report_path: String = args[2]
	var scene := (load(args[3]) as PackedScene).instantiate()
	root.add_child(scene)
	game = scene.get_node(String(m["skeleton_path"])) as Skeleton3D
	track_prefix = String(m["skeleton_path"]) + ":"
	var height: float = 0.0
	for node: Node in scene.find_children("*", "MeshInstance3D", true, false):
		height = maxf(height, (node as MeshInstance3D).get_aabb().end.y)
	# Skeleton units to metres: the Armature's own scale, then the rig's scale to height_m (as CharacterRig).
	var chain: float = 1.0
	var node: Node = game.get_parent()
	while node != null and node != scene.get_parent():
		if node is Node3D:
			chain *= (node as Node3D).scale.y
		node = node.get_parent()
	game_scale_m = float(m["height_m"]) / height * chain
	var lib := AnimationLibrary.new()
	var report: Dictionary = {}
	var first: bool = true
	for clip_name: String in (m["clips"] as Dictionary).keys():
		var entry: Dictionary = m["clips"][clip_name]
		var src := (load("res://src/" + _safe(String(entry["file"]))) as PackedScene).instantiate()
		root.add_child(src)
		var sk: Skeleton3D = src.find_children("*", "Skeleton3D", true, false)[0]
		var ap: AnimationPlayer = src.find_children("*", "AnimationPlayer", true, false)[0]
		var clip: Animation = ap.get_animation(ap.get_animation_list()[0])
		if first:
			_map_bones(sk)
			first = false
		var result: Dictionary = _bake_clip(clip_name, entry, sk, clip)
		lib.add_animation(StringName(clip_name), result["anim"])
		report[clip_name] = result["report"]
		print("%-18s %s" % [clip_name, JSON.stringify(result["report"])])
		src.queue_free()
	var err: Error = ResourceSaver.save(lib, out_path)
	if err != OK:
		push_error("bake_mixamo: could not save %s (%d)" % [out_path, err])
	var f := FileAccess.open(report_path, FileAccess.WRITE)
	f.store_string(JSON.stringify(report, "  "))
	f.close()
	quit(0 if err == OK else 1)


static func _safe(path: String) -> String:
	return path.replace(" ", "_").replace("(", "_").replace(")", "_")


## Pairs each game bone with the clip bone of the same name, and swings each game rest bone to point
## the way its clip bone points at rest (A-pose arms to T-pose arms), keeping its own twist.
func _map_bones(sk: Skeleton3D) -> void:
	var skip: Array = m["skip_bones"]
	var dir_child: Dictionary = m["dir_child"]
	game_rest_q.resize(game.get_bone_count())
	swung_rest_q.resize(game.get_bone_count())
	for i: int in game.get_bone_count():
		var name_: String = game.get_bone_name(i)
		var gq: Quaternion = game.get_bone_global_rest(i).basis.get_rotation_quaternion()
		game_rest_q[i] = gq
		swung_rest_q[i] = gq
		var ci: int = sk.find_bone(name_)
		if name_ in skip or ci < 0:
			continue
		mapped[i] = name_
		var gchild: int = _dir_child(game, i, dir_child)
		var cchild: int = sk.find_bone(game.get_bone_name(gchild)) if gchild >= 0 else -1
		if gchild < 0 or cchild < 0:
			continue
		var gd: Vector3 = (game.get_bone_global_rest(gchild).origin - game.get_bone_global_rest(i).origin).normalized()
		var cd: Vector3 = (sk.get_bone_global_rest(cchild).origin - sk.get_bone_global_rest(ci).origin).normalized()
		if gd.length() > 0.0 and cd.length() > 0.0 and gd.dot(cd) < 0.99999:
			swung_rest_q[i] = (Quaternion(gd, cd) * gq).normalized()


func _dir_child(sk: Skeleton3D, bone: int, dir_child: Dictionary) -> int:
	var name_: String = sk.get_bone_name(bone)
	if dir_child.has(name_):
		return sk.find_bone(String(dir_child[name_]))
	var children: PackedInt32Array = sk.get_bone_children(bone)
	return children[0] if children.size() == 1 else -1


## The clip's pose at `t`: global rotations and the hips' position, per clip bone index.
func _clip_pose(sk: Skeleton3D, a: Animation, t: float) -> Dictionary:
	var n: int = sk.get_bone_count()
	var lq: Array[Quaternion] = []
	var lp: Array[Vector3] = []
	for i: int in n:
		lq.append(sk.get_bone_rest(i).basis.get_rotation_quaternion())
		lp.append(sk.get_bone_rest(i).origin)
	for k: int in a.get_track_count():
		var b: int = sk.find_bone(str(a.track_get_path(k)).get_slice(":", 1))
		if b < 0:
			continue
		match a.track_get_type(k):
			Animation.TYPE_ROTATION_3D:
				lq[b] = a.rotation_track_interpolate(k, t)
			Animation.TYPE_POSITION_3D:
				lp[b] = a.position_track_interpolate(k, t)
	var gq: Array[Quaternion] = []
	var gp: Array[Vector3] = []
	for i: int in n:
		var p: int = sk.get_bone_parent(i)
		if p < 0:
			gq.append(lq[i])
			gp.append(lp[i])
		else:
			gq.append((gq[p] * lq[i]).normalized())
			gp.append(gp[p] + gq[p] * lp[i])
	return {"q": gq, "p": gp}


func _bake_clip(clip_name: String, entry: Dictionary, sk: Skeleton3D, a: Animation) -> Dictionary:
	var fps: float = float(m["fps"])
	var mode: String = String(entry["root"])
	var gait: String = String(entry.get("gait", ""))
	var loop: bool = mode == ROOT_LOOP or bool(entry.get("loop", false))
	var frames: int = maxi(int(round(a.length * fps)), 1)
	var hips_c: int = sk.find_bone(HIPS)
	var hips_g: int = game.find_bone(HIPS)
	var hip_ratio: float = game.get_bone_global_rest(hips_g).origin.y / sk.get_bone_global_rest(hips_c).origin.y
	var clip_rest_q: Array[Quaternion] = []
	for i: int in sk.get_bone_count():
		clip_rest_q.append(sk.get_bone_global_rest(i).basis.get_rotation_quaternion())
	# Per frame: game globals (by game bone) and the clip hips' position.
	var globals: Array = []
	var hips_pos: Array[Vector3] = []
	for s: int in frames + 1:
		var t: float = minf(s / fps, a.length)
		var pose: Dictionary = _clip_pose(sk, a, t)
		var gq: Array[Quaternion] = []
		for i: int in game.get_bone_count():
			if mapped.has(i):
				var ci: int = sk.find_bone(mapped[i])
				var delta: Quaternion = (pose["q"][ci] as Quaternion) * clip_rest_q[ci].inverse()
				gq.append((delta * swung_rest_q[i]).normalized())
			else:
				gq.append(Quaternion.IDENTITY)
		globals.append(gq)
		hips_pos.append(pose["p"][hips_c])
	var report: Dictionary = {}
	if mode == ROOT_TURN:
		report["turn_deg"] = _turn(globals)
	# Unmapped bones follow their parent (rest local).
	for s: int in globals.size():
		var gq: Array[Quaternion] = globals[s]
		for i: int in game.get_bone_count():
			if not mapped.has(i):
				var p: int = game.get_bone_parent(i)
				gq[i] = (gq[p] * game.get_bone_rest(i).basis.get_rotation_quaternion()).normalized() if p >= 0 else game_rest_q[i]
	# Hips' ground motion, in game skeleton units.
	var rest_hips: Vector3 = game.get_bone_global_rest(hips_g).origin
	var h0: Vector3 = hips_pos[0]
	var hl: Vector3 = hips_pos[frames]
	var positions: Array[Vector3] = []
	for s: int in frames + 1:
		var h: Vector3 = hips_pos[s]
		var ground := Vector3.ZERO
		match mode:
			ROOT_LOOP:
				var drift: Vector3 = h0.lerp(hl, float(s) / frames)
				ground = h - drift
			ROOT_KEEP:
				ground = h - h0
			_:
				ground = Vector3.ZERO
		positions.append(Vector3(rest_hips.x + ground.x * hip_ratio, h.y * hip_ratio, rest_hips.z + ground.z * hip_ratio))
	# Locals.
	var locals: Array = []
	for s: int in globals.size():
		var gq: Array[Quaternion] = globals[s]
		var lq: Array[Quaternion] = []
		for i: int in game.get_bone_count():
			var p: int = game.get_bone_parent(i)
			lq.append(gq[i] if p < 0 else (gq[p].inverse() * gq[i]).normalized())
		locals.append(lq)
	var times: Array[float] = []
	for s: int in frames + 1:
		times.append(minf(s / fps, a.length))
	if not gait.is_empty():
		_warp_stride(locals, positions, float(m["gaits"][gait]["stride_scale"]))
		var shift: int = _left_contact_frame(locals, positions)
		_rotate_loop(locals, positions, shift)
	var window: String = String(entry.get("window", ""))
	if not window.is_empty():
		var span: Vector2i = _window(window, hips_pos, fps)
		locals = locals.slice(span.x, span.y + 1)
		positions = positions.slice(span.x, span.y + 1)
		times.clear()
		for s: int in locals.size():
			times.append(s / fps)
		report["window_s"] = [snappedf(span.x / fps, 0.01), snappedf(span.y / fps, 0.01)]
	var anim := _build(locals, positions, times, loop)
	report["length_s"] = snappedf(anim.length, 0.01)
	if not gait.is_empty():
		var speed: Vector2 = _foot_speed(locals, positions, fps)
		report["mps"] = snappedf(speed.x, 0.01)
		report["slide_mps"] = snappedf(speed.y, 0.01)
	if mode == ROOT_KEEP:
		var end: Vector3 = positions[positions.size() - 1] - positions[0]
		report["travel_m"] = snappedf(Vector2(end.x, end.z).length() * game_scale_m, 0.01)
	return {"anim": anim, "report": report}


## Turn in place: the whole clip turned so it ends facing the way it started at rest, and the upper body
## (upper_root and everything under it) kept off the hips' turn, so it faces the aim all through while the
## legs step round. Returns how far the legs turn (degrees, + to the left).
func _turn(globals: Array) -> float:
	var hips_g: int = game.find_bone(HIPS)
	var upper: Array[int] = _subtree(game.find_bone(String(m["upper_root"])))
	var yaws: Array[float] = []
	for gq: Array[Quaternion] in globals:
		var f: Vector3 = (gq[hips_g] * game_rest_q[hips_g].inverse()) * Vector3.FORWARD * -1.0
		yaws.append(atan2(f.x, f.z))
	var end_yaw: float = yaws[yaws.size() - 1]
	for s: int in globals.size():
		var gq: Array[Quaternion] = globals[s]
		var whole := Quaternion(Vector3.UP, -end_yaw)
		var undo := Quaternion(Vector3.UP, -angle_difference(end_yaw, yaws[s]))
		for i: int in gq.size():
			var q: Quaternion = whole * gq[i]
			if i in upper:
				q = undo * q
			gq[i] = q.normalized()
	return rad_to_deg(angle_difference(yaws[0], end_yaw))


func _subtree(bone: int) -> Array[int]:
	var out: Array[int] = [bone]
	var i: int = 0
	while i < out.size():
		for c: int in game.get_bone_children(out[i]):
			out.append(c)
		i += 1
	return out


## A shorter stride: every leg bone's local rotation slerped toward its mean over the cycle by `k`, and
## the hips' bob scaled with it.
func _warp_stride(locals: Array, positions: Array[Vector3], k: float) -> void:
	for name_: String in m["leg_bones"]:
		var b: int = game.find_bone(name_)
		var sum := Vector4.ZERO
		var ref: Quaternion = (locals[0] as Array[Quaternion])[b]
		for lq: Array[Quaternion] in locals:
			var q: Quaternion = lq[b]
			if q.dot(ref) < 0.0:
				q = -q
			sum += Vector4(q.x, q.y, q.z, q.w)
		sum = sum.normalized()
		var mean := Quaternion(sum.x, sum.y, sum.z, sum.w)
		for lq: Array[Quaternion] in locals:
			lq[b] = mean.slerp(lq[b], k).normalized()
	var mean_y: float = 0.0
	for p: Vector3 in positions:
		mean_y += p.y
	mean_y /= positions.size()
	for s: int in positions.size():
		positions[s].y = mean_y + (positions[s].y - mean_y) * k


## Foot positions in skeleton space from locals and the hips' position.
func _feet(lq: Array[Quaternion], hips: Vector3) -> Array[Vector3]:
	var gq: Array[Quaternion] = []
	var gp: Array[Vector3] = []
	for i: int in game.get_bone_count():
		var p: int = game.get_bone_parent(i)
		if p < 0:
			gq.append(lq[i])
			gp.append(hips)
		else:
			gq.append((gq[p] * lq[i]).normalized())
			gp.append(gp[p] + gq[p] * game.get_bone_rest(i).origin)
	var out: Array[Vector3] = []
	for name_: String in m["feet"]:
		out.append(gp[game.find_bone(name_)])
	return out


func _contact_level(locals: Array, positions: Array[Vector3], foot: int) -> float:
	var lowest: float = INF
	for s: int in locals.size():
		lowest = minf(lowest, _feet(locals[s], positions[s])[foot].y)
	return lowest + float(m["contact_m"]) / game_scale_m


## The frame where the left foot comes down (its first frame planted after a frame in the air).
func _left_contact_frame(locals: Array, positions: Array[Vector3]) -> int:
	var level: float = _contact_level(locals, positions, 0)
	var n: int = locals.size() - 1
	for s: int in n:
		var prev: int = (s - 1 + n) % n
		if _feet(locals[prev], positions[prev])[0].y > level and _feet(locals[s], positions[s])[0].y <= level:
			return s
	return 0


## Starts a loop (last frame == first) at frame `shift`.
func _rotate_loop(locals: Array, positions: Array[Vector3], shift: int) -> void:
	var n: int = locals.size() - 1
	if shift <= 0 or shift >= n:
		return
	var lq: Array = locals.slice(0, n)
	var ps: Array[Vector3] = positions.slice(0, n)
	var new_l: Array = lq.slice(shift) + lq.slice(0, shift)
	var new_p: Array[Vector3] = ps.slice(shift) + ps.slice(0, shift)
	new_l.append(new_l[0])
	new_p.append(new_p[0])
	locals.assign(new_l)
	positions.assign(new_p)


## The frames of a start's push-off or a stop's last steps, from the clip hips' ground speed.
func _window(kind: String, hips_pos: Array[Vector3], fps: float) -> Vector2i:
	var n: int = hips_pos.size()
	var step: int = maxi(int(round(float(m["speed_sample_s"]) * fps)), 1)
	var speeds: Array[float] = []
	var top: float = 0.0
	for s: int in n:
		var a: int = clampi(s - step / 2, 0, n - 1)
		var b: int = clampi(a + step, 0, n - 1)
		var d: Vector3 = hips_pos[b] - hips_pos[a]
		var v: float = Vector2(d.x, d.z).length() / (maxf(b - a, 1) / fps)
		speeds.append(v)
		top = maxf(top, v)
	if kind == WINDOW_START:
		var from: int = 0
		while from < n - 1 and speeds[from] < float(m["start_from_mps"]):
			from += 1
		var to: int = from
		while to < n - 1 and speeds[to] < float(m["start_to_frac"]) * top:
			to += 1
		return Vector2i(from, maxi(to, from + 1))
	var last: int = n - 1
	while last > 0 and speeds[last] < float(m["stop_from_frac"]) * top:
		last -= 1
	return Vector2i(last, n - 1)


## True ground speed from the feet: the mean velocity of the planted foot under the hips (m/s, game scale),
## and how much a planted foot still slides about that (the mean of what is left over).
func _foot_speed(locals: Array, positions: Array[Vector3], fps: float) -> Vector2:
	var vels: Array[Vector2] = []
	for foot: int in 2:
		var level: float = _contact_level(locals, positions, foot)
		for s: int in locals.size() - 1:
			var a: Vector3 = _feet(locals[s], positions[s])[foot]
			var b: Vector3 = _feet(locals[s + 1], positions[s + 1])[foot]
			if a.y <= level and b.y <= level:
				vels.append(Vector2(b.x - a.x, b.z - a.z) * fps * game_scale_m)
	if vels.is_empty():
		return Vector2.ZERO
	var mean := Vector2.ZERO
	for v: Vector2 in vels:
		mean += v
	mean /= vels.size()
	var slide: float = 0.0
	for v: Vector2 in vels:
		slide += (v - mean).length()
	return Vector2(mean.length(), slide / vels.size())


func _build(locals: Array, positions: Array[Vector3], times: Array[float], loop: bool) -> Animation:
	var anim := Animation.new()
	anim.length = times[times.size() - 1]
	anim.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	var hips_g: int = game.find_bone(HIPS)
	var pt: int = anim.add_track(Animation.TYPE_POSITION_3D)
	anim.track_set_path(pt, NodePath(track_prefix + HIPS))
	for s: int in positions.size():
		anim.position_track_insert_key(pt, times[s], positions[s])
	for i: int in game.get_bone_count():
		if not mapped.has(i):
			continue
		var rt: int = anim.add_track(Animation.TYPE_ROTATION_3D)
		anim.track_set_path(rt, NodePath(track_prefix + game.get_bone_name(i)))
		var prev := Quaternion.IDENTITY
		for s: int in locals.size():
			var q: Quaternion = (locals[s] as Array[Quaternion])[i]
			if s > 0 and q.dot(prev) < 0.0:
				q = -q
			prev = q
			anim.rotation_track_insert_key(rt, times[s], q)
	var o: Dictionary = m["optimize"]
	anim.optimize(float(o["velocity_err"]), float(o["angular_err"]), int(o["precision"]))
	if bool(o.get("compress", false)):
		anim.compress()
	return anim
