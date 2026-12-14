class_name ExitZone
extends Area3D
## The end of a floor: the player walking in emits `reached`. The floor (FloorLevel) decides
## whether that finishes it. Place it past the floor's LockedExit.

signal reached

const GROUP: StringName = &"exit_zone"
## Only the player (physics layer 2) can use it.
const PLAYER_LAYER_BIT: int = 1 << 1


func _ready() -> void:
	add_to_group(GROUP)
	collision_layer = 0
	collision_mask = PLAYER_LAYER_BIT
	monitorable = false
	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node3D) -> void:
	if body is Player:
		reached.emit()
