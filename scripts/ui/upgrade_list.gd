class_name UpgradeListHud
extends CanvasLayer
## The held upgrades on the run HUD (data/mods.json hud_list): a short list on the right, under the
## minimap, one line per upgrade with its level ("LONGER RANGE  LV 2"), story upgrades marked. Hidden
## while nothing is held. RunUpgrades adds it and calls show_build() whenever the build changes, so
## it never polls. Position, size, colour and wording: mods.json hud_list (all placeholders).

const DATA_FILE: String = "mods"
const KEY: String = "hud_list."
const SCREEN_LAYER: int = 6
const LABEL_WIDTH_PX: float = 260.0

## The lines shown now, top to bottom, without the title (tests and debug).
var lines: PackedStringArray = PackedStringArray()

var _label: Label
var _title: String
var _level_text: String
var _story_tag: String


func _ready() -> void:
	layer = SCREEN_LAYER
	_title = Data.text(DATA_FILE, KEY + "title")
	_level_text = Data.text(DATA_FILE, KEY + "level_text")
	_story_tag = Data.text(DATA_FILE, KEY + "story_tag")
	_label = Label.new()
	_label.name = "List"
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var margin: float = Data.num(DATA_FILE, KEY + "margin_px")
	_label.offset_left = -margin - LABEL_WIDTH_PX
	_label.offset_right = -margin
	_label.offset_top = Data.num(DATA_FILE, KEY + "top_px")
	_label.add_theme_font_size_override(&"font_size", Data.integer(DATA_FILE, KEY + "font_size"))
	_label.add_theme_color_override(&"font_color", Color.html(Data.text(DATA_FILE, KEY + "color")))
	add_child(_label)
	visible = false


## Shows `levels` (upgrade id -> level); ids in `story` get the story tag. Sorted: story first, then
## by name, so the list doesn't jump around as picks come in.
func show_build(levels: Dictionary, story: PackedStringArray) -> void:
	if _label == null:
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
	for id: String in ids:
		var line: String = "%s  %s" % [UpgradeRules.display_name(id), _level_text % int(levels[id])]
		if story.has(id):
			line = "%s  %s" % [line, _story_tag]
		lines.append(line)
	_label.text = "%s\n%s" % [_title, "\n".join(lines)]
	visible = Data.flag(DATA_FILE, KEY + "enabled") and not lines.is_empty()


func text() -> String:
	return _label.text if _label != null else ""
