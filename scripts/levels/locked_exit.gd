class_name LockedExit
extends AnimatableBody3D
## A floor's exit door (docs/02-core-loop.md): a black slab in a doorway, on physics layer 1 so
## the lidar paints it and nothing passes, until Events.objective_completed(required_objective).
## Then it sinks into the floor over data/levels.json locked_exit.open_s and stops colliding.
## It joins group "door" so the lidar can colour it like a pickup later (doors use the amber accent,
## docs/08-art-audio.md). It is not part of the floor's navigation bake: enemies path through the
## doorway and meet the closed door, as they would meet any closed door.

signal opened

const GROUP: StringName = &"door"
const DATA_FILE: String = "levels"

## A key of data/levels.json "objectives".
@export var required_objective: String = "restore_power"

var is_open: bool = false
## True once the door has finished sinking and no longer collides.
var is_clear: bool = false


func _ready() -> void:
	add_to_group(GROUP)
	Events.objective_completed.connect(_on_objective_completed)


## Starts opening (once).
func open() -> void:
	if is_open:
		return
	is_open = true
	var tween: Tween = create_tween()
	tween.set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tween.tween_property(self, ^"position:y", position.y - Data.num(DATA_FILE, "locked_exit.sink_m"),
		Data.num(DATA_FILE, "locked_exit.open_s"))
	tween.tween_callback(_on_sunk)


func _on_sunk() -> void:
	for node: Node in find_children("*", "CollisionShape3D", false, false):
		(node as CollisionShape3D).set_deferred(&"disabled", true)
	is_clear = true
	opened.emit()


func _on_objective_completed(id: String) -> void:
	if id == required_objective:
		open()
