class_name UpgradeListHud
extends CanvasLayer
## The held upgrades on the run HUD (data/mods.json hud_list): a small HUD plate on the right, under
## the minimap: a dim caption, then one line per upgrade with its level ("LONGER RANGE  LV 2"),
## story upgrades first, marked and in amber. Hidden while nothing is held. RunUpgrades adds it and
## calls show_build() whenever the build changes, so it never polls.
## Position and wording: mods.json hud_list (placeholders). Look: the shared UI theme (UiTheme,
## data/ui.json); colours follow the sensor palette.

const DATA_FILE: String = "mods"
const KEY: String = "hud_list."
const SCREEN_LAYER: int = 6

## The lines shown now, top to bottom, without the title (tests and debug).
var lines: PackedStringArray = PackedStringArray()

var _plate: PanelContainer
var _list: VBoxContainer
var _title_label: Label
var _title: String
var _level_text: String
var _story_tag: String
var _story_lines: Array[Label] = []
var _text: String = ""


func _ready() -> void:
	layer = SCREEN_LAYER
	UiTheme.ensure()
	_title = Data.text(DATA_FILE, KEY + "title")
	_level_text = Data.text(DATA_FILE, KEY + "level_text")
	_story_tag = Data.text(DATA_FILE, KEY + "story_tag")
	_plate = UiTheme.panel(UiTheme.HUD_PANEL, false)
	_plate.name = "Plate"
	_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# The plate moves its brackets inside its padding when it lays out; redraw them after that.
	_plate.sort_children.connect(UiTheme.add_brackets(_plate).queue_redraw)
	add_child(_plate)
	var margin: float = Data.num(DATA_FILE, KEY + "margin_px")
	_plate.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_plate.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_plate.offset_left = -margin
	_plate.offset_right = -margin
	_plate.offset_top = Data.num(DATA_FILE, KEY + "top_px")
	_plate.offset_bottom = _plate.offset_top
	_list = VBoxContainer.new()
	_list.name = "List"
	_list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_plate.add_child(_list)
	_title_label = UiTheme.label(_title, UiTheme.HUD_SMALL)
	_title_label.name = "Title"
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_list.add_child(_title_label)
	Events.palette_changed.connect(_on_palette_changed)
	visible = false


## Shows `levels` (upgrade id -> level); ids in `story` get the story tag. Sorted: story first, then
## by name, so the list doesn't jump around as picks come in.
func show_build(levels: Dictionary, story: PackedStringArray) -> void:
	if _list == null:
		return
	var ids: Array[String] = []
	for id: Variant in levels.keys():
		ids.append(str(id))
	ids.sort_custom(func(a: String, b: String) -> bool:
		var a_story: bool = story.has(a)
		var b_story: bool = story.has(b)
		if a_story != b_story:
			return a_story
		return UpgradeRules.display_name(a) < UpgradeRules.display_name(b))
	lines = PackedStringArray()
	for child: Node in _list.get_children():
		if child != _title_label:
			_list.remove_child(child)
			child.queue_free()
	_story_lines.clear()
	for id: String in ids:
		var line: String = "%s  %s" % [UpgradeRules.display_name(id), _level_text % int(levels[id])]
		if story.has(id):
			line = "%s  %s" % [line, _story_tag]
		lines.append(line)
		var label: Label = UiTheme.label(line, UiTheme.HUD_LABEL)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		if story.has(id):
			label.add_theme_color_override(&"font_color", UiTheme.color("accent"))
			_story_lines.append(label)
		_list.add_child(label)
	_text = "%s\n%s" % [_title, "\n".join(lines)]
	_plate.reset_size()
	visible = Data.flag(DATA_FILE, KEY + "enabled") and not lines.is_empty()


func text() -> String:
	return _text


func _on_palette_changed(_palette: String) -> void:
	for label: Label in _story_lines:
		label.add_theme_color_override(&"font_color", UiTheme.color("accent"))
