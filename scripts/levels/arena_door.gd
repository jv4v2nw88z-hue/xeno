class_name ArenaDoor
extends AnimatableBody3D
## One shutter of a boss arena (BossArena): a black slab that waits under the floor of a doorway,
## not colliding, so the doorway is open and the lidar sees through it. close() turns its collision
## on and raises it into the doorway over a time; open() lowers it again and turns collision off once
## it is down. Physics layer 1 (world) while closed, so the lidar paints it, shots and pulses stop at
## it, and nothing walks through. It joins group "door", so the lidar paints it in the door accent
## like a locked exit (docs/08-art-audio.md). Its mesh is on the unseen layer only, like every black
## stand-in. It is never part of the floor's navigation bake (BossArena adds it at runtime, outside the
## NavigationRegion3D), so enemies' paths keep the doorway and meet the closed door.

signal closed
signal opened

const GROUP: StringName = &"door"

## True from close() until open(); the doorway is shut (or shutting).
var is_closed: bool = false
## True while the slab is fully down and not colliding.
var is_clear: bool = true
## How far below the doorway the slab waits (metres), set by BossArena before it enters the tree.
var sink_m: float = 0.0

var _raised_y: float = 0.0
var _tween: Tween


func _ready() -> void:
	add_to_group(GROUP)
	_raised_y = position.y
	position.y = _raised_y - sink_m
	_set_colliding(false)


## Raises the slab into the doorway over `seconds` (once).
func close(seconds: float) -> void:
	if is_closed:
		return
	is_closed = true
	is_clear = false
	_set_colliding(true)
	_move_to(_raised_y, seconds, _on_closed)


## Lowers the slab under the floor over `seconds`; it stops colliding once it is down.
func open(seconds: float) -> void:
	if not is_closed:
		return
	is_closed = false
	_move_to(_raised_y - sink_m, seconds, _on_opened)


func _move_to(y: float, seconds: float, done: Callable) -> void:
	if _tween != null:
		_tween.kill()
	_tween = create_tween()
	_tween.set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_tween.tween_property(self, ^"position:y", y, maxf(seconds, 0.0))
	_tween.tween_callback(done)


func _on_closed() -> void:
	closed.emit()


func _on_opened() -> void:
	_set_colliding(false)
	is_clear = true
	opened.emit()


func _set_colliding(on: bool) -> void:
	for node: Node in find_children("*", "CollisionShape3D", false, false):
		(node as CollisionShape3D).set_deferred(&"disabled", not on)
