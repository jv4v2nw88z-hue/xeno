class_name TopDownCamera
extends Camera3D
## Fixed steep top-down camera, like Dead Ops Arcade. It follows a target but never rotates,
## so screen up is always world -Z. Tuning: data/view.json (camera_*).
##
## It never draws render layer 2, "unseen": the black stand-in geometry (walls, props, pickups,
## enemy bodies) that only exists to be scanned. Drawn black, it would still cut holes in the floor
## grid and give its shape away. The F1 debug reveal draws it again.

const DATA_FILE: String = "view"
## Render layer for geometry the player can only know about by scanning (project.godot "unseen").
const UNSEEN_RENDER_LAYER: int = 2
const UNSEEN_LAYER_BIT: int = 1 << (UNSEEN_RENDER_LAYER - 1)

## Node to follow. Empty: the first node in the "player" group.
@export var target_path: NodePath

var follow_speed: float

var _target: Node3D
var _offset: Vector3


func _ready() -> void:
	var pitch: float = deg_to_rad(Data.num(DATA_FILE, "camera_pitch_deg"))
	var distance: float = Data.num(DATA_FILE, "camera_distance_m")
	_offset = Vector3(0.0, sin(pitch) * distance, cos(pitch) * distance)
	fov = Data.num(DATA_FILE, "camera_fov_deg")
	far = Data.num(DATA_FILE, "camera_far_m")
	follow_speed = Data.num(DATA_FILE, "camera_follow_speed")
	# Run after the player has moved this physics frame.
	process_physics_priority = 100
	basis = Basis.looking_at(-_offset, Vector3.UP)
	current = true
	Events.debug_reveal_changed.connect(_on_debug_reveal_changed)
	_on_debug_reveal_changed(GameState.debug_reveal)
	_find_target()
	if _target != null:
		global_position = _target.global_position + _offset


func _physics_process(delta: float) -> void:
	if _target == null or not is_instance_valid(_target):
		_find_target()
		if _target != null:
			global_position = _target.global_position + _offset
		return
	var goal: Vector3 = _target.global_position + _offset
	global_position = global_position.lerp(goal, 1.0 - exp(-follow_speed * delta))


func _find_target() -> void:
	if not target_path.is_empty():
		_target = get_node_or_null(target_path) as Node3D
	if _target == null:
		_target = get_tree().get_first_node_in_group(Player.GROUP) as Node3D


func _on_debug_reveal_changed(enabled: bool) -> void:
	set_cull_mask_value(UNSEEN_RENDER_LAYER, enabled)
