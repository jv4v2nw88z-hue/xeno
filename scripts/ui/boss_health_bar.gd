class_name BossHealthBar
extends CanvasLayer
## The act boss's health bar: a wide segmented bar across the top of the screen, on a HUD plate with
## red corner brackets, the boss's name above it in the header font. Shown from the moment it wakes
## until it dies. The fill is the theme's danger red, and turns gold while the boss is exposed (a
## pulse or the focus beam touched it, so hits do full damage); in phase 2 the name gains a suffix
## and the name turns red too.
## A child of the boss scene (scenes/enemies/boss_act1.tscn); it reads its parent Boss.
## Tuning (PLACEHOLDER): data/enemies.json <boss>.health_bar (layer, width, height, top margin,
## exposed colour, phase 2 suffix). Look: the shared UI theme (UiTheme, data/ui.json); colours follow
## the sensor palette.

const GROUP: StringName = &"boss_health_bar"
const DATA_FILE: String = "enemies"
const BAR_KEY: String = "%s.health_bar."
const CAPTION_TEXT: String = "THREAT"
const PERCENT_TEXT: String = "%d%%"
const PERCENT: float = 100.0

var boss: Boss

var _root: PanelContainer
var _name_label: Label
var _percent: Label
var _caption: Label
var _fill: Fill
var _key: String
var _width: float
var _exposed_color: Color
var _phase2_suffix: String
var _danger: Color
var _bright: Color


func _ready() -> void:
	add_to_group(GROUP)
	boss = get_parent() as Boss
	if boss == null:
		push_error("BossHealthBar: its parent is not a Boss")
		return
	UiTheme.ensure()
	_key = BAR_KEY % boss.enemy_type
	layer = Data.integer(DATA_FILE, _key + "canvas_layer")
	_width = Data.num(DATA_FILE, _key + "width_px")
	_exposed_color = Data.color(DATA_FILE, _key + "exposed_fill_color")
	_phase2_suffix = Data.text(DATA_FILE, _key + "phase2_suffix")
	_read_colors()
	_build()
	Events.palette_changed.connect(_on_palette_changed)
	visible = false


func _process(_delta: float) -> void:
	if boss == null:
		return
	visible = boss.awake and not boss.dead
	if not visible:
		return
	var fraction: float = boss.health_fraction()
	_fill.value = fraction
	_fill.color = _exposed_color if boss.is_exposed() else _danger
	var phase_two: bool = boss.phase == Boss.PHASE_TWO
	var name_text: String = boss.display_name + (_phase2_suffix if phase_two else "")
	if _name_label.text != name_text:
		_name_label.text = name_text
		_name_label.add_theme_color_override(&"font_color", _danger if phase_two else _bright)
	var percent: String = PERCENT_TEXT % ceili(fraction * PERCENT)
	if _percent.text != percent:
		_percent.text = percent


## The bar's fill as a fraction of the full bar (tests).
func fill_fraction() -> float:
	return _fill.value


func name_text() -> String:
	return _name_label.text


func is_showing() -> bool:
	return visible


## The bottom edge of the plate in screen pixels (the player HUD keeps its power-ups under it).
func bottom_px() -> float:
	return _root.get_global_rect().end.y if _root != null else 0.0


func _read_colors() -> void:
	_danger = UiTheme.color("danger")
	_bright = UiTheme.color("text_bright")


func _on_palette_changed(_palette: String) -> void:
	_read_colors()
	_caption.add_theme_color_override(&"font_color", _danger)
	var phase_two: bool = boss != null and boss.phase == Boss.PHASE_TWO
	_name_label.add_theme_color_override(&"font_color", _danger if phase_two else _bright)


func _build() -> void:
	var height: float = Data.num(DATA_FILE, _key + "height_px")
	var top: float = Data.num(DATA_FILE, _key + "top_margin_px")
	_root = UiTheme.panel(UiTheme.HUD_PANEL, false)
	_root.name = "BossBar"
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# The plate moves its brackets inside its padding when it lays out; redraw them after that.
	_root.sort_children.connect(UiTheme.add_brackets(_root, "danger").queue_redraw)
	add_child(_root)
	_root.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_root.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_root.offset_left = 0.0
	_root.offset_right = 0.0
	_root.offset_top = top
	_root.offset_bottom = top
	var rows := VBoxContainer.new()
	rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(rows)
	var head := HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows.add_child(head)
	_caption = UiTheme.label(CAPTION_TEXT, UiTheme.HUD_SMALL)
	_caption.name = "Caption"
	_caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_caption.add_theme_color_override(&"font_color", _danger)
	head.add_child(_caption)
	_name_label = UiTheme.label("", UiTheme.HEADER_LABEL)
	_name_label.name = "Name"
	_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_label.add_theme_color_override(&"font_color", _bright)
	head.add_child(_name_label)
	_percent = UiTheme.label("", UiTheme.HUD_SMALL)
	_percent.name = "Percent"
	_percent.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_percent.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	head.add_child(_percent)
	# The caption and the percentage take the same width, so the name stays centred over the bar.
	var side: float = maxf(_caption.get_minimum_size().x, _percent.get_theme_font("font").get_string_size(
		PERCENT_TEXT % roundi(PERCENT), HORIZONTAL_ALIGNMENT_LEFT, -1.0, _percent.get_theme_font_size(&"font_size")).x)
	_caption.custom_minimum_size.x = side
	_percent.custom_minimum_size.x = side
	_fill = Fill.new()
	_fill.name = "Fill"
	_fill.custom_minimum_size = Vector2(_width, height)
	_fill.color = _danger
	rows.add_child(_fill)


## The boss bar: a UiBar whose `color` is its fill colour (tests read bar._fill.color).
class Fill:
	extends UiBar

	var color: Color:
		get:
			return fill_color
		set(c):
			fill_color = c
