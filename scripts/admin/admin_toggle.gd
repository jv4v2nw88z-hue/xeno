class_name AdminToggle
extends Control
## The admin menu's on/off switch: a rounded track with a knob that slides across and a track that
## fades to the accent colour. Click to flip. Never takes keyboard focus (Space is the pulse key).

signal toggled(on: bool)

const DATA_FILE: String = "admin"
const HALF: float = 0.5
const KNOB_INSET_PX: float = 3.0
const HOVER_LIGHTEN: float = 0.08

var on: bool = false
## 0 (off) .. 1 (on): where the knob is drawn; tweened.
var amount: float = 0.0:
	set(value):
		amount = value
		queue_redraw()

var _tween: Tween
var _hover: bool = false


func _ready() -> void:
	custom_minimum_size = Vector2(Data.num(DATA_FILE, "panel.toggle_width_px"),
		Data.num(DATA_FILE, "panel.toggle_height_px"))
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	focus_mode = Control.FOCUS_NONE
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	mouse_entered.connect(_set_hover.bind(true))
	mouse_exited.connect(_set_hover.bind(false))


func _set_hover(value: bool) -> void:
	_hover = value
	queue_redraw()


## Shows `value` (no signal). Animated unless `instant`.
func set_on(value: bool, instant: bool = false) -> void:
	on = value
	if _tween != null:
		_tween.kill()
	var goal: float = 1.0 if on else 0.0
	if instant or not is_inside_tree():
		amount = goal
		return
	_tween = create_tween().set_ignore_time_scale(true).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tween.tween_property(self, "amount", goal, Data.num(DATA_FILE, "anim.toggle_s"))


func _gui_input(event: InputEvent) -> void:
	var button := event as InputEventMouseButton
	if button != null and button.pressed and button.button_index == MOUSE_BUTTON_LEFT:
		set_on(not on)
		toggled.emit(on)
		accept_event()


func _draw() -> void:
	var off_color: Color = Data.color(DATA_FILE, "colors.toggle_off")
	var on_color: Color = Data.color(DATA_FILE, "colors.accent")
	var track: Color = off_color.lerp(on_color, clampf(amount, 0.0, 1.0))
	if _hover:
		track = track.lightened(HOVER_LIGHTEN)
	var radius: float = size.y * HALF
	var box := StyleBoxFlat.new()
	box.bg_color = track
	box.set_corner_radius_all(int(radius))
	draw_style_box(box, Rect2(Vector2.ZERO, size))
	var knob_r: float = radius - KNOB_INSET_PX
	var x: float = lerpf(radius, size.x - radius, amount)
	draw_circle(Vector2(x, radius), knob_r, Data.color(DATA_FILE, "colors.knob"))
