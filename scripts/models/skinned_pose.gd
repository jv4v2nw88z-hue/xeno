class_name SkinnedPose
extends SkeletonModifier3D
## The code-driven upper body of a skinned character model (CharacterRig, skinned mode), run after
## its AnimationPlayer every frame: the torso turns into the rifle stance (torso_twist_deg, the head
## turned back to face the aim), then both arms reach the weapon's grips with two-bone IK, so they
## follow the kick, the reload and the equip the rig plays on its Kick node, exactly like the rigid
## models. The baked clips (idle, walk, run) still drive the legs, hips and spine. Dead: no IK.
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
## From the wrist (hand bone) to the palm, along the forearm, in metres.
var palm_m: float = 0.0
var shoulder_reach_m: float = 0.0
var twist_bone: int = -1
var head_bone: int = -1
## side -> [upper, lower, hand] bone indices.
var arm_bones: Dictionary = {}
## How many times the modifier has run (tests).
var runs: int = 0
var _upper_len: Dictionary = {}
var _lower_len: Dictionary = {}
## The posed palms and head (global), kept from the last run: after it the animation overwrites the
## skeleton's pose until the modifiers run again, so reading the bones then gives the clip's pose.
var _palm: Dictionary = {}
var _head: Vector3 = Vector3.ZERO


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
	if not ok:
		push_error("SkinnedPose: %s lacks a bone named in data/models.json (%s)" % [skeleton.get_path() if skeleton.is_inside_tree() else skeleton.name, bones])
	return ok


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
	var wrist: Vector3 = sk.global_transform * sk.get_bone_global_pose(ids[2]).origin
	var elbow: Vector3 = sk.global_transform * sk.get_bone_global_pose(ids[1]).origin
	var along: Vector3 = wrist - elbow
	return wrist + (along.normalized() * palm_m if along.length_squared() > MIN_LENGTH_SQ else Vector3.ZERO)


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
	if rig.dead:
		_keep_pose()
		return
	if not is_zero_approx(twist):
		var spine: Transform3D = sk.get_bone_global_pose(twist_bone)
		sk.set_bone_global_pose(twist_bone, Transform3D(Basis(Vector3.UP, -twist) * spine.basis, spine.origin))
		var head: Transform3D = sk.get_bone_global_pose(head_bone)
		sk.set_bone_global_pose(head_bone, Transform3D(Basis(Vector3.UP, twist) * head.basis, head.origin))
	var right: Variant = rig.right_hand_target()
	if right != null:
		_solve_arm(sk, "R", right as Vector3)
	var left: Variant = rig.left_hand_target()
	if left != null:
		_solve_arm(sk, "L", left as Vector3)
	_keep_pose()


func _keep_pose() -> void:
	for side: String in SIDES:
		_palm[side] = _posed_palm(side)
	_head = bone_position(head_bone)


## Two-bone IK in skeleton space: the upper arm and forearm turn so the palm lands on `target`
## (global), the elbow bent towards the side's pole.
func _solve_arm(sk: Skeleton3D, side: String, target: Vector3) -> void:
	var ids: Array = arm_bones.get(side, []) as Array
	if ids.size() < 3 or int(ids.min()) < 0:
		return
	var unit: float = unit_m()
	var to_skel: Transform3D = sk.global_transform.affine_inverse()
	var l1: float = _upper_len[side]
	var l2: float = _lower_len[side] + palm_m / unit
	var reach: float = (l1 + l2) * MAX_REACH_FRAC
	var upper: Transform3D = sk.get_bone_global_pose(ids[0])
	var shoulder: Vector3 = upper.origin
	var goal: Vector3 = to_skel * target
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
		pole_local.x = -pole_local.x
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


## The shortest turn from direction `from` to direction `to`.
static func _turn(from: Vector3, to: Vector3) -> Basis:
	if from.length_squared() < MIN_LENGTH_SQ or to.length_squared() < MIN_LENGTH_SQ:
		return Basis.IDENTITY
	var f: Vector3 = from.normalized()
	var t: Vector3 = to.normalized()
	if f.dot(t) < -1.0 + 1e-6:
		return Basis(f.cross(Vector3.UP).normalized() if absf(f.y) < 1.0 - 1e-3 else Vector3.RIGHT, PI)
	return Basis(Quaternion(f, t))
