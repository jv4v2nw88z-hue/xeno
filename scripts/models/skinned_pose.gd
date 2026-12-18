class_name SkinnedPose
extends SkeletonModifier3D
## The code-driven upper body of a skinned character model (CharacterRig, skinned mode), run after
## its AnimationPlayer every frame: the torso turns into the rifle stance (torso_twist_deg, the head
## turned back to face the aim), then both arms reach the weapon's grips with two-bone IK, so they
## follow the kick, the reload and the equip the rig plays on its Kick node, exactly like the rigid
## models. The baked clips (idle, walk, run) still drive the legs, hips and spine. Dead: no IK.
## Where the weapon says how a hand holds it (CharacterRig.hand_dirs: the way the knuckles point and
## the palm faces), the hand bone is turned to match and the arm reaches so the palm, grip_radius_m
## off the grip's centre, closes on it; otherwise the hand keeps the clip's turn and the palm (palm_m
## past the wrist along the forearm) lands on the grip.
## Works in the skeleton's own space (any scale; the Meshy model is in centimetres).
## Bones and tuning: data/models.json characters.<id>.skinned.

const SIDES: PackedStringArray = ["L", "R"]
## The IK never stretches an arm fully straight (a straight arm flips its elbow).
const MAX_REACH_FRAC: float = 0.995
const MIN_DISTANCE: float = 1e-4
const MIN_LENGTH_SQ: float = 1e-8

var rig: CharacterRig
var twist: float = 0.0
## Elbow pole in rig space (out, down and back for the right arm; mirrored for the left).
var pole: Vector3 = Vector3(0.6, -1.0, 0.4)
## The left elbow's own pole in rig space; zero: the right one mirrored.
var pole_l: Vector3 = Vector3.ZERO
## From the wrist (hand bone) to the palm, along the forearm, in metres.
var palm_m: float = 0.0
var shoulder_reach_m: float = 0.0
## How far the palm sits from the grip's centre line when the hand is turned onto it, in metres.
var grip_radius_m: float = 0.0
## Turns the palm axis found from the rest pose about the knuckle axis (degrees; 0 for a model
## whose rest pose has the palms facing the thighs).
var palm_roll_deg: float = 0.0
var twist_bone: int = -1
var head_bone: int = -1
## side -> [upper, lower, hand] bone indices.
var arm_bones: Dictionary = {}
## How many times the modifier has run (tests).
var runs: int = 0
## Tests: keep every bone's posed skeleton-space transform from the last run in posed_bones.
var keep_bones: bool = false
var posed_bones: Array[Transform3D] = []
var _upper_len: Dictionary = {}
var _lower_len: Dictionary = {}
## The posed palms and head (global), kept from the last run: after it the animation overwrites the
## skeleton's pose until the modifiers run again, so reading the bones then gives the clip's pose.
var _palm: Dictionary = {}
var _head: Vector3 = Vector3.ZERO
## side -> the palm's normal in the hand bone's own space (from the rest pose; the bone's Y runs
## from the wrist to the knuckles), and whether the hand was turned onto the grip in the last run.
var _palm_local: Dictionary = {}
## Finger curls (data skinned.fingers): side -> Array of {bone, axis (the joint's bone space), rest
## (its rest rotation), deg (curl at rest), finger}, built by setup_fingers().
var _fingers: Dictionary = {}
## Extra curl of the index finger's three joints (degrees) at a full trigger squeeze.
var trigger_deg: Array = []
var _turned: Dictionary = {}


## Looks the bones up by name. Returns false (and says which) if one is missing.
func setup(rig_: CharacterRig, skeleton: Skeleton3D, bones: Dictionary) -> bool:
	rig = rig_
	var ok: bool = true
	twist_bone = skeleton.find_bone(String(bones.get("twist", "")))
	head_bone = skeleton.find_bone(String(bones.get("head", "")))
	ok = ok and twist_bone >= 0 and head_bone >= 0
	for side: String in SIDES:
		var ids: Array[int] = []
		for part: String in ["upper_arm_", "forearm_", "hand_"]:
			var id: int = skeleton.find_bone(String(bones.get(part + side, "")))
			ok = ok and id >= 0
			ids.append(id)
		arm_bones[side] = ids
		if ids.min() >= 0:
			_upper_len[side] = skeleton.get_bone_rest(ids[1]).origin.length()
			_lower_len[side] = skeleton.get_bone_rest(ids[2]).origin.length()
			_palm_local[side] = _rest_palm(skeleton, ids[2])
	if not ok:
		push_error("SkinnedPose: %s lacks a bone named in data/models.json (%s)" % [skeleton.get_path() if skeleton.is_inside_tree() else skeleton.name, bones])
	return ok


## Gives each hand its finger curls: `curls` is side ("L"/"R") -> finger (thumb, index, middle, ring,
## pinky) -> degrees for each of its three joints. A curl turns a joint toward the palm about the axis
## at right angles to the finger and the palm normal (found from the rest pose, so it needs no per-rig
## axis), in the joint's own space. Fingers a model lacks are skipped.
func setup_fingers(skeleton: Skeleton3D, curls: Dictionary) -> void:
	_fingers.clear()
	for side: String in curls:
		var ids: Array = arm_bones.get(side, []) as Array
		if ids.size() < 3 or int(ids.min()) < 0 or not _palm_local.has(side):
			continue
		var prefix: String = "mixamorig_%sHand" % ("Left" if side == "L" else "Right")
		var palm: Vector3 = (skeleton.get_bone_global_rest(ids[2]).basis * (_palm_local[side] as Vector3)).normalized()
		var list: Array = []
		for finger: String in curls[side]:
			var degs: Array = curls[side][finger]
			for j: int in degs.size():
				var bone: int = skeleton.find_bone("%s%s%d" % [prefix, finger.capitalize(), j + 1])
				var child: int = skeleton.find_bone("%s%s%d" % [prefix, finger.capitalize(), j + 2])
				if bone < 0 or child < 0:
					continue
				var joint: Transform3D = skeleton.get_bone_global_rest(bone)
				var dir: Vector3 = (skeleton.get_bone_global_rest(child).origin - joint.origin).normalized()
				var axis: Vector3 = dir.cross(palm)
				if axis.length_squared() < MIN_LENGTH_SQ:
					continue
				list.append({"bone": bone, "axis": (joint.basis.inverse() * axis.normalized()).normalized(),
					"rest": skeleton.get_bone_rest(bone).basis.get_rotation_quaternion(),
					"deg": float(degs[j]), "finger": finger, "joint": j})
		_fingers[side] = list


## Curls the fingers (setup_fingers), the index finger's extra squeeze scaled by `squeeze` (0 .. 1).
func _curl_fingers(sk: Skeleton3D, side: String, squeeze: float) -> void:
	for f: Dictionary in _fingers.get(side, []) as Array:
		var deg: float = float(f["deg"])
		if f["finger"] == "index" and int(f["joint"]) < trigger_deg.size():
			deg += float(trigger_deg[int(f["joint"])]) * squeeze
		sk.set_bone_pose_rotation(int(f["bone"]), (f["rest"] as Quaternion) * Quaternion(f["axis"] as Vector3, deg_to_rad(deg)))


## The palm's normal in hand-bone space: in the rest pose the palm faces the body's middle (the
## hands hang by the thighs), turned palm_roll_deg about the bone.
func _rest_palm(skeleton: Skeleton3D, hand: int) -> Vector3:
	var rest: Transform3D = skeleton.get_bone_global_rest(hand)
	var inward := Vector3(-signf(rest.origin.x), 0.0, 0.0)
	var local: Vector3 = rest.basis.inverse() * inward
	local.y = 0.0
	if local.length_squared() < MIN_LENGTH_SQ:
		local = Vector3.RIGHT
	return Basis(Vector3.UP, deg_to_rad(palm_roll_deg)) * local.normalized()


## Metres per skeleton unit.
func unit_m() -> float:
	var sk: Skeleton3D = get_skeleton()
	return sk.global_basis.x.length() if sk != null else 1.0


## Where the palm of hand `side` was drawn last frame (global).
func palm_position(side: String) -> Vector3:
	return _palm.get(side, _posed_palm(side)) as Vector3


## Where the head was drawn last frame (global).
func head_position() -> Vector3:
	return _head if runs > 0 else bone_position(head_bone)


func _posed_palm(side: String) -> Vector3:
	var sk: Skeleton3D = get_skeleton()
	var ids: Array = arm_bones.get(side, []) as Array
	if sk == null or ids.size() < 3 or int(ids.min()) < 0:
		return Vector3.ZERO
	var hand: Transform3D = sk.get_bone_global_pose(ids[2])
	var wrist: Vector3 = sk.global_transform * hand.origin
	if hand_turned(side):
		# The grip point: palm_m out along the knuckles, then grip_radius_m off the palm.
		var knuckles: Vector3 = (sk.global_basis * hand.basis * Vector3.UP).normalized()
		var palm: Vector3 = (sk.global_basis * hand.basis * (_palm_local[side] as Vector3)).normalized()
		return wrist + knuckles * palm_m + palm * grip_radius_m
	var elbow: Vector3 = sk.global_transform * sk.get_bone_global_pose(ids[1]).origin
	var along: Vector3 = wrist - elbow
	return wrist + (along.normalized() * palm_m if along.length_squared() > MIN_LENGTH_SQ else Vector3.ZERO)


## His right shoulder joint (the right upper arm's root) as posed now, in rig space.
func shoulder_position() -> Vector3:
	var ids: Array = arm_bones.get("R", []) as Array
	if rig == null or ids.size() < 3 or int(ids[0]) < 0:
		return Vector3.ZERO
	return rig.global_transform.affine_inverse() * bone_position(int(ids[0]))


func bone_position(bone: int) -> Vector3:
	var sk: Skeleton3D = get_skeleton()
	if sk == null or bone < 0:
		return Vector3.ZERO
	return sk.global_transform * sk.get_bone_global_pose(bone).origin


func _process_modification_with_delta(_delta: float) -> void:
	var sk: Skeleton3D = get_skeleton()
	if sk == null or rig == null or twist_bone < 0 or head_bone < 0:
		return
	runs += 1
	# Dead, or an ability clip that moves the arms itself (CharacterRig.arms_free): the clip's pose stands.
	if rig.dead or rig.arms_free():
		_keep_pose()
		return
	if not is_zero_approx(twist):
		var spine: Transform3D = sk.get_bone_global_pose(twist_bone)
		sk.set_bone_global_pose(twist_bone, Transform3D(Basis(Vector3.UP, -twist) * spine.basis, spine.origin))
		var head: Transform3D = sk.get_bone_global_pose(head_bone)
		sk.set_bone_global_pose(head_bone, Transform3D(Basis(Vector3.UP, twist) * head.basis, head.origin))
	# A shouldered rifle rides his right shoulder as the clip and the twist left it.
	if rig.shouldered:
		rig.shoulder_weapon(shoulder_position())
	var right: Variant = rig.right_hand_target()
	_turned["R"] = false
	if right != null:
		_solve_arm(sk, "R", right as Vector3, rig.hand_dirs("R"))
	var left: Variant = rig.left_hand_target()
	_turned["L"] = false
	if left != null:
		_solve_arm(sk, "L", left as Vector3, rig.hand_dirs("L"))
	for side: String in _fingers:
		_curl_fingers(sk, side, rig.trigger_squeeze() if side == "R" else 0.0)
	_keep_pose()


func _keep_pose() -> void:
	for side: String in SIDES:
		_palm[side] = _posed_palm(side)
	_head = bone_position(head_bone)
	if keep_bones:
		var sk: Skeleton3D = get_skeleton()
		posed_bones.resize(sk.get_bone_count())
		for i: int in sk.get_bone_count():
			posed_bones[i] = sk.get_bone_global_pose(i)


## Whether hand `side` was turned onto its grip in the last run.
func hand_turned(side: String) -> bool:
	return bool(_turned.get(side, false))


## Two-bone IK in skeleton space: the upper arm and forearm turn so the palm lands on `target`
## (global), the elbow bent towards the side's pole. `dirs` (global; empty: keep the clip's hand):
## the way the knuckles point and the palm faces; the hand bone is turned to them and the wrist
## goes where that palm closes on the target.
func _solve_arm(sk: Skeleton3D, side: String, target: Vector3, dirs: PackedVector3Array) -> void:
	var ids: Array = arm_bones.get(side, []) as Array
	if ids.size() < 3 or int(ids.min()) < 0:
		return
	var unit: float = unit_m()
	var to_skel: Transform3D = sk.global_transform.affine_inverse()
	var l1: float = _upper_len[side]
	var l2: float = _lower_len[side] + palm_m / unit
	var goal: Vector3 = to_skel * target
	var hand_basis := Basis()
	var turn: bool = dirs.size() >= 2
	if turn:
		var knuckles: Vector3 = (to_skel.basis * dirs[0]).normalized()
		var palm: Vector3 = to_skel.basis * dirs[1]
		palm = (palm - knuckles * palm.dot(knuckles)).normalized()
		hand_basis = _hand_basis(side, knuckles, palm)
		goal -= knuckles * (palm_m / unit) + palm * (grip_radius_m / unit)
		l2 = _lower_len[side]
	var reach: float = (l1 + l2) * MAX_REACH_FRAC
	var upper: Transform3D = sk.get_bone_global_pose(ids[0])
	var shoulder: Vector3 = upper.origin
	var to: Vector3 = goal - shoulder
	var dist: float = to.length()
	if dist > reach:
		# Reach a little with the shoulder, as people do.
		shoulder += to / dist * minf(dist - reach, shoulder_reach_m / unit)
		to = goal - shoulder
		dist = to.length()
	dist = clampf(dist, MIN_DISTANCE, reach)
	var n: Vector3 = to.normalized()
	var pole_local: Vector3 = pole
	if side == "L":
		pole_local = pole_l if pole_l != Vector3.ZERO else Vector3(-pole.x, pole.y, pole.z)
	var p: Vector3 = (to_skel.basis * (rig.global_basis * pole_local)).normalized()
	var b: Vector3 = p - n * p.dot(n)
	if b.length_squared() < MIN_LENGTH_SQ:
		b = Vector3.RIGHT
	b = b.normalized()
	var cos_a: float = clampf((l1 * l1 + dist * dist - l2 * l2) / (2.0 * l1 * dist), -1.0, 1.0)
	var a: float = acos(cos_a)
	var elbow: Vector3 = shoulder + n * (l1 * cos(a)) + b * (l1 * sin(a))
	var lower: Transform3D = sk.get_bone_global_pose(ids[1])
	sk.set_bone_global_pose(ids[0], Transform3D(_turn(lower.origin - upper.origin, elbow - shoulder) * upper.basis, shoulder))
	lower = sk.get_bone_global_pose(ids[1])
	var hand: Transform3D = sk.get_bone_global_pose(ids[2])
	sk.set_bone_global_pose(ids[1], Transform3D(_turn(hand.origin - lower.origin, shoulder + n * dist - lower.origin) * lower.basis, lower.origin))
	if turn:
		hand = sk.get_bone_global_pose(ids[2])
		var scale_: Vector3 = hand.basis.get_scale()
		sk.set_bone_global_pose(ids[2], Transform3D(hand_basis.scaled_local(scale_), hand.origin))
		_turned[side] = true


## The hand bone's skeleton-space turn that points its Y (wrist to knuckles) along `knuckles` and
## its palm along `palm` (both unit, at right angles).
func _hand_basis(side: String, knuckles: Vector3, palm: Vector3) -> Basis:
	var p: Vector3 = _palm_local[side] as Vector3
	var local := Basis(Vector3.UP, p, Vector3.UP.cross(p))
	var want := Basis(knuckles, palm, knuckles.cross(palm))
	return (want * local.inverse()).orthonormalized()


## The shortest turn from direction `from` to direction `to`.
static func _turn(from: Vector3, to: Vector3) -> Basis:
	if from.length_squared() < MIN_LENGTH_SQ or to.length_squared() < MIN_LENGTH_SQ:
		return Basis.IDENTITY
	var f: Vector3 = from.normalized()
	var t: Vector3 = to.normalized()
	if f.dot(t) < -1.0 + 1e-6:
		return Basis(f.cross(Vector3.UP).normalized() if absf(f.y) < 1.0 - 1e-3 else Vector3.RIGHT, PI)
	return Basis(Quaternion(f, t))
