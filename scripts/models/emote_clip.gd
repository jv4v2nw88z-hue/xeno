class_name EmoteClip
extends Resource
## One emote's motion, kept apart from any model so it plays on any Mixamo-named rig
## (WARDEN-7's Meshy model today; another model with the same bone names later).
## Made by tools/godot/emote_bake.gd from a Mixamo FBX (the clip's own Y Bot mesh is dropped);
## EmoteRetarget turns it into an Animation for a given Skeleton3D when it is first played.
##
## Every pose is in the source skeleton's space (Y up, the model facing +Z), sampled `fps` times a
## second: per frame and bone a rotation (x, y, z, w), and per frame the hips' position. The rest
## pose is the source's T-pose, also in skeleton space, so the retarget can line each target bone
## up with it. Fingers and end bones are left out (WARDEN-7's model has none).

## Frames a second the clip was sampled at.
@export var fps: float = 30.0
## Length in seconds (frames - 1) / fps.
@export var length: float = 0.0
## The bones, parents before children (Mixamo names with "_" for ":", e.g. mixamorig_Hips).
@export var bones: PackedStringArray = []
## Each bone's parent as an index into `bones` (-1 for the hips).
@export var parents: PackedInt32Array = []
## Rest pose in skeleton space: 4 floats (quaternion) per bone.
@export var rest_rotations: PackedFloat32Array = []
## Rest pose in skeleton space: 3 floats (position) per bone, in the source's units.
@export var rest_positions: PackedFloat32Array = []
## Frames x bones x 4: each bone's skeleton-space rotation in each frame.
@export var rotations: PackedFloat32Array = []
## Frames x 3: the hips' skeleton-space position in each frame (sideways drift taken out).
@export var hips_positions: PackedFloat32Array = []

const QUAT_FLOATS: int = 4
const VEC_FLOATS: int = 3


func frame_count() -> int:
	return int(hips_positions.size() / VEC_FLOATS)


func bone_index(bone: String) -> int:
	return bones.find(bone)


func rest_rotation(bone: int) -> Quaternion:
	var i: int = bone * QUAT_FLOATS
	return Quaternion(rest_rotations[i], rest_rotations[i + 1], rest_rotations[i + 2], rest_rotations[i + 3])


func rest_position(bone: int) -> Vector3:
	var i: int = bone * VEC_FLOATS
	return Vector3(rest_positions[i], rest_positions[i + 1], rest_positions[i + 2])


func rotation_at(frame: int, bone: int) -> Quaternion:
	var i: int = (frame * bones.size() + bone) * QUAT_FLOATS
	return Quaternion(rotations[i], rotations[i + 1], rotations[i + 2], rotations[i + 3])


func hips_at(frame: int) -> Vector3:
	var i: int = frame * VEC_FLOATS
	return Vector3(hips_positions[i], hips_positions[i + 1], hips_positions[i + 2])
