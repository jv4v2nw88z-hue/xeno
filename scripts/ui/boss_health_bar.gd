class_name BossHealthBar
extends CanvasLayer
## The act boss's health bar: its name and a bar across the top of the screen, shown from the
## moment it wakes until it dies. The fill turns gold while the boss is exposed (a pulse or the
## focus beam touched it, so hits do full damage), and the name gains a suffix in phase 2.
## A child of the boss scene (scenes/enemies/boss_act1.tscn); it reads its parent Boss.
## Tuning (PLACEHOLDER): data/enemies.json <boss>.health_bar.

const DATA_FILE: String = "enemies"
const BAR_KEY: String = "%s.health_bar."
## The bar starts this many font sizes below the top of the name.
const NAME_LINE_MULT: float = 1.5

var boss: Boss

var _root: Control
var _name_label: Label
var _back: ColorRect
var _fill: ColorRect
var _key: String
var _width: float
var _fill_color: Color
var _exposed_color: Color
var _phase2_suffix: String


func _ready() -> void:
	boss = get_parent() as Boss
	if boss == null:
		push_error("BossHealthBar: its parent is not a Boss")
		return
	_key = BAR_KEY % boss.enemy_type
	layer = Data.integer(DATA_FILE, _key + "canvas_layer")
	_width = Data.num(DATA_FILE, _key + "width_px")
	_fill_color = Data.color(DATA_FILE, _key + "fill_color")
	_exposed_color = Data.color(DATA_FILE, _key + "exposed_fill_color")
	_phase2_suffix = Data.text(DATA_FILE, _key + "phase2_suffix")
	_build()
	visible = false


func _process(_delta: float) -> void:
	if boss == null:
		return
	visible = boss.awake and not boss.dead
	if not visible:
		return
	_fill.size.x = _width * boss.health_fraction()
	_fill.color = _exposed_color if boss.is_exposed() else _fill_color
	_name_label.text = boss.display_name + (_phase2_suffix if boss.phase == Boss.PHASE_TWO else "")


## The bar's fill width as a fraction of the full bar (tests).
func fill_fraction() -> float:
	return _fill.size.x / _width if _width > 0.0 else 0.0


func name_text() -> String:
	return _name_label.text


func is_showing() -> bool:
	return visible


func _build() -> void:
	var height: float = Data.num(DATA_FILE, _key + "height_px")
	var top: float = Data.num(DATA_FILE, _key + "top_margin_px")
	_root = Control.new()
	_root.name = "BossBar"
	_root.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.position = Vector2(-_width * 0.5, top)
	add_child(_root)
	_name_label = Label.new()
	_name_label.name = "Name"
	_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name_label.size = Vector2(_width, 0.0)
	_name_label.add_theme_font_size_override(&"font_size", Data.integer(DATA_FILE, _key + "font_size"))
	_name_label.add_theme_color_override(&"font_color", Data.color(DATA_FILE, _key + "name_color"))
	_name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_name_label)
	var bar_top: float = Data.integer(DATA_FILE, _key + "font_size") * NAME_LINE_MULT
	_back = ColorRect.new()
	_back.name = "Back"
	_back.color = Data.color(DATA_FILE, _key + "back_color")
	_back.position = Vector2(0.0, bar_top)
	_back.size = Vector2(_width, height)
	_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_back)
	_fill = ColorRect.new()
	_fill.name = "Fill"
	_fill.color = _fill_color
	_fill.position = _back.position
	_fill.size = Vector2(_width, height)
	_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_fill)
