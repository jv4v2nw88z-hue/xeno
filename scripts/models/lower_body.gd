class_name LowerBody
extends SkeletonModifier3D
## The lower-body lag and the lean of a skinned character whose clips come from a LocomotionTree
## (CharacterRig, skinned mode with a locomotion section). Runs after the AnimationTree and before
## SkinnedPose ("UpperBody") every frame:
## - yaw: the hips (and so the legs) turn by `yaw` about the skeleton's up axis while the spine is
##   turned back by the same amount, so the legs can stay where they stood while the aim (and the
##   upper body with it) turns; LocomotionTree plays a turn-in-place clip when the gap grows too big.
## - lean_pitch / lean_roll: the spine tips forward (+) or to the character's right (+), into the
##   acceleration and the turn.
## - head_lift: the neck tips back (+), so a clip that drops the head onto the stock keeps it clear.
## Works in the skeleton's own space (the Meshy model is in centimetres; its front is +Z, its right -X).

const PITCH_AXIS: Vector3 = Vector3.RIGHT
const ROLL_AXIS: Vector3 = Vector3.BACK

var hips_bone: int = -1
var spine_bone: int = -1
var neck_bone: int = -1
## Radians about up; positive turns the legs to the character's left.
var yaw: float = 0.0
## Radians; positive tips the upper body forward.
var lean_pitch: float = 0.0
## Radians; positive tips the upper body to the character's right.
var lean_roll: float = 0.0
## Radians; positive tips the head back.
var head_lift: float = 0.0
## How many times the modifier has run (tests).
var runs: int = 0


## Looks the bones up by name. Returns false if one is missing.
func setup(skeleton: Skeleton3D, hips: String, spine: String, neck: String) -> bool:
	hips_bone = skeleton.find_bone(hips)
	spine_bone = skeleton.find_bone(spine)
	neck_bone = skeleton.find_bone(neck)
	if neck_bone < 0:
		push_error("LowerBody: the skeleton has no %s" % neck)
		return false
	if hips_bone < 0 or spine_bone < 0 or skeleton.get_bone_parent(spine_bone) != hips_bone:
		push_error("LowerBody: the skeleton needs %s with %s as its child" % [hips, spine])
		return false
	return true


func _process_modification_with_delta(_delta: float) -> void:
	var sk: Skeleton3D = get_skeleton()
	if sk == null or hips_bone < 0 or spine_bone < 0:
		return
	runs += 1
	var hips_old: Quaternion = sk.get_bone_pose_rotation(hips_bone)
	var hips_new: Quaternion = hips_old
	if not is_zero_approx(yaw):
		var turn := Quaternion(Vector3.UP, yaw)
		hips_new = turn * hips_old
		sk.set_bone_pose_rotation(hips_bone, hips_new)
		sk.set_bone_pose_position(hips_bone, turn * sk.get_bone_pose_position(hips_bone))
	# The spine keeps the global turn it had before the hips moved, then leans about its own origin
	# in skeleton space (the hips' parent frame is the skeleton's when the hips are the root).
	var parent: int = sk.get_bone_parent(hips_bone)
	var above: Quaternion = sk.get_bone_global_pose(parent).basis.get_rotation_quaternion() if parent >= 0 else Quaternion.IDENTITY
	var lean := Quaternion(PITCH_AXIS, lean_pitch) * Quaternion(ROLL_AXIS, lean_roll)
	var hips_global_new: Quaternion = above * hips_new
	var spine_global: Quaternion = above * hips_old * sk.get_bone_pose_rotation(spine_bone)
	sk.set_bone_pose_rotation(spine_bone, (hips_global_new.inverse() * lean * spine_global).normalized())
	if not is_zero_approx(head_lift):
		var above_neck: Quaternion = sk.get_bone_global_pose(sk.get_bone_parent(neck_bone)).basis.get_rotation_quaternion()
		var neck_global: Quaternion = above_neck * sk.get_bone_pose_rotation(neck_bone)
		sk.set_bone_pose_rotation(neck_bone, (above_neck.inverse() * Quaternion(PITCH_AXIS, -head_lift) * neck_global).normalized())
