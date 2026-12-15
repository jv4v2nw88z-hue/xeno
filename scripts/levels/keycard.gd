class_name Keycard
extends StaticBody3D
## The "find a keycard" floor objective (docs/02-core-loop.md): a card reader somewhere on the
## floor. Walk over it to take the card; that emits Events.objective_completed(objective_id), and
## the floor's LockedExit opens.
## It looks like a pickup on purpose: physics layer 4 and group "pickup", so the pulse paints it in
## the pickup colour (LevelRules leaves pickups on their own layer). A pulse that touches it shows
## its name for a few seconds, like a pickup's (data/view.json pickup_label_*). Taking it is quiet.
## Tuning: data/levels.json objectives.<objective_id> (display_name, collect_radius_m).

signal collected(id: String)

const DATA_FILE: String = "levels"
const VIEW_FILE: String = "view"
const PICKUP_GROUP: StringName = &"pickup"
## The collector only looks for the player (physics layer 2).
const PLAYER_LAYER_BIT: int = 1 << 1

## A key of data/levels.json "objectives".
@export var objective_id: String = "find_keycard"

var taken: bool = false
## Pulses that touched it (tests and debug).
var pulse_hits: int = 0

var _label: Label3D
var _label_lifetime: float
var _label_left: float = 0.0


func _ready() -> void:
	add_to_group(PICKUP_GROUP)
	var key: String = "objectives.%s." % objective_id
	_build_collector(Data.num(DATA_FILE, key + "collect_radius_m"))
	_build_label(Data.text(DATA_FILE, key + "display_name"))


## Called by PulseEmitter for every ray that hits the reader.
func on_pulse_hit(_world_pos: Vector3, _origin: Vector3) -> void:
	pulse_hits += 1
	_label_left = _label_lifetime
	_label.visible = true
	_label.modulate.a = 1.0


func is_label_shown() -> bool:
	return _label.visible


## Takes the card (once): the objective is done.
func take() -> void:
	if taken:
		return
	taken = true
	Events.objective_completed.emit(objective_id)
	collected.emit(objective_id)
	queue_free()


func _process(delta: float) -> void:
	_label_left = maxf(_label_left - delta, 0.0)
	_label.visible = _label_left > 0.0
	if _label.visible:
		_label.modulate.a = _label_left / _label_lifetime


func _build_collector(radius: float) -> void:
	var area := Area3D.new()
	area.name = "Collector"
	area.collision_layer = 0
	area.collision_mask = PLAYER_LAYER_BIT
	area.monitorable = false
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = radius
	shape.shape = sphere
	area.add_child(shape)
	add_child(area)
	area.body_entered.connect(_on_body_entered)


func _build_label(text: String) -> void:
	_label_lifetime = Data.num(VIEW_FILE, "pickup_label_lifetime_s")
	_label = Label3D.new()
	_label.name = "Label"
	_label.text = text
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.fixed_size = true
	_label.no_depth_test = true
	_label.shaded = false
	_label.font_size = Data.integer(VIEW_FILE, "tag_label_font_size")
	_label.pixel_size = Data.num(VIEW_FILE, "tag_label_pixel_size")
	_label.modulate = Data.color(VIEW_FILE, "pickup_color")
	_label.outline_modulate = Color.BLACK
	_label.position = Vector3(0.0, Data.num(VIEW_FILE, "pickup_label_height_m"), 0.0)
	_label.visible = false
	add_child(_label)


func _on_body_entered(body: Node3D) -> void:
	var player := body as Player
	if player != null and not player.dead:
		take()
