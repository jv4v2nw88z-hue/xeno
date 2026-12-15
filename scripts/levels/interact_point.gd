class_name InteractPoint
extends Area3D
## A spot where the player finishes a floor objective (docs/02-core-loop.md), such as restoring
## power at the Pump halls generator or extracting a log from a terminal. Stand inside it and hold
## `interact` (E / A) for data/levels.json objectives.<id>.hold_s (or interact.hold_s if the
## objective has none); letting go starts over. When it is done it emits
## Events.objective_completed(objective_id) (locked exits, the director and the run scene listen)
## and a noise (objectives.<id>.noise_radius_m), since a generator starting up is loud.
## An amber prompt shows above it only while the player is inside, so it never gives the room away.

signal completed(id: String)

const GROUP: StringName = &"interact_point"
const DATA_FILE: String = "levels"
const VIEW_FILE: String = "view"
const INTERACT_ACTION: StringName = &"interact"
## Only the player (physics layer 2) can use it.
const PLAYER_LAYER_BIT: int = 1 << 1
const PERCENT: float = 100.0

## A key of data/levels.json "objectives".
@export var objective_id: String = "restore_power"

var done: bool = false
## 0..1 of the hold.
var progress: float = 0.0

var _player: Player
var _hold_s: float
var _label: Label3D


func _ready() -> void:
	add_to_group(GROUP)
	collision_layer = 0
	collision_mask = PLAYER_LAYER_BIT
	monitorable = false
	# An objective may set its own hold time (objectives.<id>.hold_s); otherwise interact.hold_s.
	var own_hold: String = "objectives.%s.hold_s" % objective_id
	_hold_s = Data.num(DATA_FILE, own_hold if Data.has_value(DATA_FILE, own_hold) else "interact.hold_s")
	_build_shape(Data.num(DATA_FILE, "interact.radius_m"))
	_build_label()
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)


func is_player_inside() -> bool:
	return _player != null


func _physics_process(delta: float) -> void:
	if done or _player == null or _player.dead or not Input.is_action_pressed(INTERACT_ACTION):
		progress = 0.0
	elif _hold_s <= 0.0:
		complete()
	else:
		progress = minf(progress + delta / _hold_s, 1.0)
		if progress >= 1.0:
			complete()
	_update_label()


## Finishes the objective (once).
func complete() -> void:
	if done:
		return
	done = true
	progress = 1.0
	var key: String = "objectives.%s." % objective_id
	Events.noise_made.emit(global_position, Data.num(DATA_FILE, key + "noise_radius_m"), self)
	Events.objective_completed.emit(objective_id)
	completed.emit(objective_id)
	_update_label()


func _update_label() -> void:
	_label.visible = _player != null
	if not _label.visible:
		return
	var key: String = "objectives.%s." % objective_id
	if done:
		_label.text = Data.text(DATA_FILE, key + "done")
	elif progress > 0.0:
		_label.text = Data.text(DATA_FILE, key + "progress") % roundi(progress * PERCENT)
	else:
		_label.text = Data.text(DATA_FILE, key + "prompt")


func _build_shape(radius: float) -> void:
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = radius
	shape.shape = sphere
	add_child(shape)


func _build_label() -> void:
	_label = Label3D.new()
	_label.name = "Prompt"
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.fixed_size = true
	_label.no_depth_test = true
	_label.shaded = false
	_label.font_size = Data.integer(VIEW_FILE, "tag_label_font_size")
	_label.pixel_size = Data.num(VIEW_FILE, "tag_label_pixel_size")
	_label.modulate = Data.color(VIEW_FILE, "pickup_color")
	_label.outline_modulate = Color.BLACK
	_label.position = Vector3(0.0, Data.num(DATA_FILE, "interact.label_height_m"), 0.0)
	_label.visible = false
	add_child(_label)


func _on_body_entered(body: Node3D) -> void:
	if body is Player:
		_player = body


func _on_body_exited(body: Node3D) -> void:
	if body == _player:
		_player = null
