class_name UiTerminalPanel
extends PanelContainer
## The hub's one clean panel style (the hub redesign plan): dark glass over the 3D lab, a thin green
## line, corner brackets (UiBrackets) and a black ink edge just outside the line, so the panel reads
## like the cel-shaded models behind it. Faint falling code (UiCodeRain) sits behind the glass.
## Every number and colour comes from data/ui.json "terminal", so the sensor palettes recolour it.
## Use it like a PanelContainer: add one child (a VBoxContainer, usually).

const DATA_FILE: String = "ui"
const SECTION: String = "terminal."

var _styling: bool = false


func _init() -> void:
	UiTheme.ensure()
	mouse_filter = Control.MOUSE_FILTER_STOP
	var alpha: float = num("code_alpha")
	if alpha > 0.0:
		var rain := UiCodeRain.new(alpha)
		rain.clip_contents = true
		add_child(rain, false, Node.INTERNAL_MODE_FRONT)
	add_child(_InkEdge.new(), false, Node.INTERNAL_MODE_BACK)
	UiTheme.add_brackets(self, text("bracket_key"))
	apply_style()


func _notification(what: int) -> void:
	# A palette change (UiTheme.refresh) re-colours the glass; the override itself also sends this
	# notification, so don't answer our own.
	if what == NOTIFICATION_THEME_CHANGED and not _styling:
		apply_style()


## A number from data/ui.json "terminal".
static func num(key: String) -> float:
	return Data.num(DATA_FILE, SECTION + key)


## A string (usually a colour key) from data/ui.json "terminal".
static func text(key: String) -> String:
	return Data.text(DATA_FILE, SECTION + key)


## The theme colour named by terminal `key` (a *_key entry).
static func tint(key: String) -> Color:
	return UiTheme.color(text(key))


## The glass and the green line (the ink edge and brackets are children drawn on top).
func apply_style() -> void:
	_styling = true
	var box := StyleBoxFlat.new()
	var fill: Color = tint("fill_key")
	fill.a = num("fill_alpha")
	box.bg_color = fill
	box.border_color = tint("line_key")
	box.set_border_width_all(int(num("line_px")))
	var pad: PackedFloat32Array = Data.floats(DATA_FILE, SECTION + "padding_px")
	box.content_margin_left = pad[0]
	box.content_margin_right = pad[0]
	box.content_margin_top = pad[1]
	box.content_margin_bottom = pad[1]
	box.anti_aliasing = false
	add_theme_stylebox_override(&"panel", box)
	_styling = false


## The chosen-row bar: a full-width flat box in the select colour.
static func select_box() -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = tint("select_fill_key")
	_pad_row(box)
	return box


## An unchosen row: nothing drawn, the same padding as the bar so rows don't shift.
static func row_box() -> StyleBoxEmpty:
	var box := StyleBoxEmpty.new()
	_pad_row(box)
	return box


## A bordered card inside the hub (data/ui.json terminal.cards.<kind>: row, row_selected, chip,
## chip_data, detail, heat, start, keycap, plate).
static func card_box(kind: String) -> StyleBoxFlat:
	var key: String = SECTION + "cards." + kind + "."
	var box := StyleBoxFlat.new()
	var fill: Color = UiTheme.color(Data.text(DATA_FILE, key + "fill_key"))
	fill.a = Data.num(DATA_FILE, key + "fill_alpha")
	box.bg_color = fill
	var line: Color = UiTheme.color(Data.text(DATA_FILE, key + "line_key"))
	line.a = Data.num(DATA_FILE, key + "line_alpha")
	box.border_color = line
	box.set_border_width_all(Data.integer(DATA_FILE, key + "line_px"))
	box.set_corner_radius_all(Data.integer(DATA_FILE, key + "radius_px"))
	var pad: PackedFloat32Array = Data.floats(DATA_FILE, key + "padding_px")
	box.content_margin_left = pad[0]
	box.content_margin_right = pad[0]
	box.content_margin_top = pad[1]
	box.content_margin_bottom = pad[1]
	return box


static func _pad_row(box: StyleBox) -> void:
	var pad: PackedFloat32Array = Data.floats(DATA_FILE, SECTION + "row_padding_px")
	box.content_margin_left = pad[0]
	box.content_margin_right = pad[0]
	box.content_margin_top = pad[1]
	box.content_margin_bottom = pad[1]


## The black ink line just outside the green one (drawn over the panel's own box, under its content).
class _InkEdge extends Control:
	func _ready() -> void:
		name = "InkEdge"
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_preset(Control.PRESET_FULL_RECT)
		item_rect_changed.connect(queue_redraw)
		var parent := get_parent() as Control
		if parent != null:
			parent.resized.connect(queue_redraw)

	func _notification(what: int) -> void:
		if what == NOTIFICATION_THEME_CHANGED or what == NOTIFICATION_RESIZED:
			queue_redraw()

	func _draw() -> void:
		var parent := get_parent() as Control
		var frame := Rect2(-position, parent.size if parent != null else size)
		var ink: float = UiTerminalPanel.num("ink_px")
		if ink <= 0.0:
			return
		# Four rectangles round the outside of the frame (crisp at any width).
		var color: Color = UiTerminalPanel.tint("ink_key")
		var r: Rect2 = frame.grow(ink)
		draw_rect(Rect2(r.position, Vector2(r.size.x, ink)), color)
		draw_rect(Rect2(Vector2(r.position.x, r.end.y - ink), Vector2(r.size.x, ink)), color)
		draw_rect(Rect2(r.position, Vector2(ink, r.size.y)), color)
		draw_rect(Rect2(Vector2(r.end.x - ink, r.position.y), Vector2(ink, r.size.y)), color)


## Flickers `control` on like a CRT: its alpha steps through `alphas_key` (data/ui.json terminal),
## flicker_step_s a step, after `delay_s`. Returns the tween (null if `control` isn't in a tree).
static func flicker(control: Control, alphas_key: String, delay_s: float = 0.0) -> Tween:
	if not control.is_inside_tree():
		return null
	var alphas: PackedFloat32Array = Data.floats(DATA_FILE, SECTION + alphas_key)
	var step: float = num("flicker_step_s")
	control.modulate.a = alphas[0] if not alphas.is_empty() else 1.0
	var tween: Tween = control.create_tween()
	if delay_s > 0.0:
		tween.tween_interval(delay_s)
	for alpha: float in alphas:
		tween.tween_property(control, "modulate:a", alpha, 0.0)
		tween.tween_interval(step)
	tween.tween_property(control, "modulate:a", 1.0, 0.0)
	return tween

