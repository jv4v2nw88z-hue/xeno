extends SceneTree
## Bakes Mixamo emote FBX files (an animation on Mixamo's Y Bot) into EmoteClip resources:
## motion only, in skeleton space, so EmoteRetarget can play it on WARDEN-7's own rig. The FBX's
## mesh and textures are not kept. Run from a Godot project that has the FBX files imported and
## scripts/models/emote_clip.gd at the same path:
##   godot --headless --path <project> -s res://tools/godot/emote_bake.gd -- <out_dir> <id>=<res path> ...
## e.g. -- res://out flair=res://src/Flair.fbx backflip=res://src/Backflip.fbx
## Writes <out_dir>/<id>.tres for each. Not tuning: a one-off import tool.

const FPS: float = 30.0
## Rounding of the stored floats (keeps the text files small; 1e-4 of a quaternion is ~0.01 deg).
const SNAP: float = 0.0001
## The body bones kept, parents before children (fingers and end bones dropped).
const BODY: PackedStringArray = [
	"mixamorig_Hips", "mixamorig_Spine", "mixamorig_Spine1", "mixamorig_Spine2", "mixamorig_Neck",
	"mixamorig_Head", "mixamorig_LeftShoulder", "mixamorig_LeftArm", "mixamorig_LeftForeArm",
	"mixamorig_LeftHand", "mixamorig_RightShoulder", "mixamorig_RightArm", "mixamorig_RightForeArm",
	"mixamorig_RightHand", "mixamorig_LeftUpLeg", "mixamorig_LeftLeg", "mixamorig_LeftFoot",
	"mixamorig_LeftToeBase", "mixamorig_RightUpLeg", "mixamorig_RightLeg", "mixamorig_RightFoot",
	"mixamorig_RightToeBase",
]
const XZ: Vector3 = Vector3(1.0, 0.0, 1.0)


func _init() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() < 2:
		printerr("usage: -- <out_dir> <id>=<fbx res path> ...")
		quit(1)
		return
	var out_dir: String = args[0]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir))
	var failed: int = 0
	for i: int in range(1, args.size()):
		var pair: PackedStringArray = args[i].split("=", true, 1)
		var clip: EmoteClip = bake(pair[1])
		if clip == null:
			failed += 1
			continue
		var path: String = out_dir.path_join(pair[0] + ".tres")
		var err: Error = ResourceSaver.save(clip, path)
		print("%s: %d frames, %.2f s -> %s (%s)" % [pair[0], clip.frame_count(), clip.length, path, error_string(err)])
	quit(failed)


func bake(path: String) -> EmoteClip:
	var scene := (load(path) as PackedScene).instantiate()
	var skeleton := scene.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var player := scene.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	var anim_name: StringName = player.get_animation_list()[0]
	var anim: Animation = player.get_animation(anim_name)
	var ids: PackedInt32Array = []
	for bone: String in BODY:
		var id: int = skeleton.find_bone(bone)
		if id < 0:
			printerr("%s has no bone %s" % [path, bone])
			return null
		ids.append(id)
	var clip := EmoteClip.new()
	clip.fps = FPS
	clip.bones = BODY
	for b: int in BODY.size():
		var parent: int = skeleton.get_bone_parent(ids[b])
		while parent >= 0 and not ids.has(parent):
			parent = skeleton.get_bone_parent(parent)
		clip.parents.append(ids.find(parent) if parent >= 0 else -1)
		var rest: Transform3D = skeleton.get_bone_global_rest(ids[b])
		_quat(clip.rest_rotations, rest.basis.get_rotation_quaternion())
		_vec(clip.rest_positions, rest.origin)
	var frames: int = int(floor(anim.length * FPS + 0.5)) + 1
	clip.length = float(frames - 1) / FPS
	# Sample the tracks directly (no AnimationPlayer processing needed): each bone's local pose is
	# its track's value or its rest, then chained up to skeleton space.
	var prefix: String = str(player.get_node(player.root_node).get_path_to(skeleton))
	var rot_tracks: PackedInt32Array = []
	var pos_tracks: PackedInt32Array = []
	for b: int in skeleton.get_bone_count():
		var track_path := NodePath("%s:%s" % [prefix, skeleton.get_bone_name(b)])
		rot_tracks.append(anim.find_track(track_path, Animation.TYPE_ROTATION_3D))
		pos_tracks.append(anim.find_track(track_path, Animation.TYPE_POSITION_3D))
	var hips: Array[Vector3] = []
	var poses: Array[Quaternion] = []
	for f: int in frames:
		var time: float = minf(float(f) / FPS, anim.length)
		var globals: Array[Transform3D] = []
		globals.resize(skeleton.get_bone_count())
		for b: int in skeleton.get_bone_count():
			var rest: Transform3D = skeleton.get_bone_rest(b)
			var rot: Quaternion = rest.basis.get_rotation_quaternion()
			var pos: Vector3 = rest.origin
			if rot_tracks[b] >= 0:
				rot = anim.rotation_track_interpolate(rot_tracks[b], time)
			if pos_tracks[b] >= 0:
				pos = anim.position_track_interpolate(pos_tracks[b], time)
			var local := Transform3D(Basis(rot).scaled(rest.basis.get_scale()), pos)
			var parent: int = skeleton.get_bone_parent(b)
			globals[b] = globals[parent] * local if parent >= 0 else local
		for b: int in BODY.size():
			poses.append(globals[ids[b]].basis.get_rotation_quaternion())
			if b == 0:
				hips.append(globals[ids[b]].origin)
	# Turn the whole clip so its first frame faces +Z (the way the player faces), then take the
	# sideways drift out, so the emote starts and ends where the player stands, facing the aim.
	var first_facing: Vector3 = poses[0] * Vector3.FORWARD * -1.0
	var face := Quaternion.IDENTITY
	if Vector2(first_facing.x, first_facing.z).length() > 0.001:
		face = Quaternion(Vector3.UP, -atan2(first_facing.x, first_facing.z))
	for i: int in poses.size():
		poses[i] = face * poses[i]
	for f: int in frames:
		hips[f] = face * hips[f]
	var start: Vector3 = hips[0] * XZ
	var drift: Vector3 = (hips[frames - 1] - hips[0]) * XZ
	var rest_xz: Vector3 = clip.rest_position(0) * XZ
	for f: int in frames:
		var t: float = float(f) / float(maxi(frames - 1, 1))
		_vec(clip.hips_positions, hips[f] - start - drift * t + rest_xz)
	for q: Quaternion in poses:
		_quat(clip.rotations, q)
	scene.free()
	return clip


func _quat(into: PackedFloat32Array, q: Quaternion) -> void:
	q = q.normalized()
	if q.w < 0.0:
		q = -q
	into.append_array([snappedf(q.x, SNAP), snappedf(q.y, SNAP), snappedf(q.z, SNAP), snappedf(q.w, SNAP)])


func _vec(into: PackedFloat32Array, v: Vector3) -> void:
	into.append_array([snappedf(v.x, SNAP), snappedf(v.y, SNAP), snappedf(v.z, SNAP)])
