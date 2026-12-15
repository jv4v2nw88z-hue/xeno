class_name CameraZone
extends Node3D
## A hand-placed camera zone (after Defender's BP_CameraVolume; docs/references/defender-fab.md):
## while the player stands in its box, the adaptive camera uses `profile` from data/view.json
## camera_zones.profiles. It wins over the automatic zones (a boss's room, room kinds). The box is
## size_m (x, z) around the node, from its floor up to height_m, in the node's own space, so a
## turned zone works. Its long side is the corridor lead's direction.

const GROUP: StringName = &"camera_zone"
## The player may stand this far below the zone's floor and still be in it (step tops, bobbing).
const FLOOR_SLACK_M: float = 0.5

## A profile name in data/view.json camera_zones.profiles.
@export var profile: String = ""
## Box size on the ground in metres (x, z).
@export var size_m: Vector2 = Vector2(8.0, 8.0)
@export var height_m: float = 4.0


func _ready() -> void:
	add_to_group(GROUP)
	if not Data.has_value("view", "camera_zones.profiles." + profile):
		push_error("CameraZone %s: no camera_zones profile named \"%s\" in data/view.json" % [name, profile])


func contains(point: Vector3) -> bool:
	var local: Vector3 = to_local(point)
	return absf(local.x) <= size_m.x * 0.5 and absf(local.z) <= size_m.y * 0.5 \
		and local.y >= -FLOOR_SLACK_M and local.y < height_m - FLOOR_SLACK_M


## The zone's long side on the ground, as a unit world direction.
func long_axis() -> Vector3:
	var axis: Vector3 = global_basis.x if size_m.x >= size_m.y else global_basis.z
	axis.y = 0.0
	return axis.normalized()
