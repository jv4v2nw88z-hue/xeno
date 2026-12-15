class_name UiHubParts
extends RefCounted
## Small pieces of the hub's clean look (Brian's reference mockup, 2026-12-15): labels in the clean
## sans, bordered cards, key caps, the segmented heat meter and the hazard stripes at the ends of
## START RUN. Sizes: data/hub.json ui.look; boxes: data/ui.json terminal.cards.

const HUB_FILE: String = "hub"
const LOOK_KEY: String = "ui.look."
## Splits "A / D" into two key caps.
const KEY_SPLIT: String = " / "


## A number from data/hub.json ui.look.
static func look(key: String) -> float:
	return Data.num(HUB_FILE, LOOK_KEY + key)


## A Label in the clean sans: `size_key` names a size in ui.look, `color_key` a theme colour.
static func label(text: String, size_key: String, color_key: String = "text", bold: bool = false) -> Label:
	var out := Label.new()
	out.text = text
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	out.add_theme_font_override(&"font", UiTheme.clean_font(bold))
	out.add_theme_font_size_override(&"font_size", int(look(size_key)))
	out.add_theme_color_override(&"font_color", UiTheme.color(color_key))
	out.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return out


## A PanelContainer drawn as card `kind` (data/ui.json terminal.cards).
static func card(kind: String) -> PanelContainer:
	var out := PanelContainer.new()
	out.add_theme_stylebox_override(&"panel", UiTerminalPanel.card_box(kind))
	return out


## Key caps for a key hint: "A / D" gives two caps, "TAB" one.
static func keycaps(keys: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", int(look("key_gap_px")))
	for key: String in keys.split(KEY_SPLIT):
		var cap: PanelContainer = card("keycap")
		cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cap.add_child(label(key, "keycap_px", "text"))
		row.add_child(cap)
	return row


## The segmented heat bar: a dot, then one slanted segment a heat level, lit up to the level.
class HeatMeter extends Control:
	var level: int = 0
	var levels: int = 0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_vertical = Control.SIZE_SHRINK_CENTER

	func set_level(now: int, top: int) -> void:
		level = now
		levels = top
		var seg: PackedFloat32Array = Data.floats(HUB_FILE, LOOK_KEY + "heat_meter.segment_px")
		var gap: float = Data.num(HUB_FILE, LOOK_KEY + "heat_meter.gap_px")
		var dot: float = Data.num(HUB_FILE, LOOK_KEY + "heat_meter.dot_px")
		custom_minimum_size = Vector2(dot + gap * 2.0 + float(levels) * (seg[0] + gap), maxf(seg[1], dot))
		queue_redraw()

	func _draw() -> void:
		var seg: PackedFloat32Array = Data.floats(HUB_FILE, LOOK_KEY + "heat_meter.segment_px")
		var gap: float = Data.num(HUB_FILE, LOOK_KEY + "heat_meter.gap_px")
		var slant: float = Data.num(HUB_FILE, LOOK_KEY + "heat_meter.slant_px")
		var dot: float = Data.num(HUB_FILE, LOOK_KEY + "heat_meter.dot_px")
		var mid: float = size.y * 0.5
		var lit: Color = UiTheme.color("accent" if level > 0 else "text")
		draw_circle(Vector2(dot * 0.5, mid), dot * 0.5, lit)
		var x: float = dot + gap * 2.0
		var top: float = mid - seg[1] * 0.5
		var off: Color = UiTheme.color("text_dim")
		off.a = 0.5
		for i: int in levels:
			var tint: Color = UiTheme.color("accent") if i < level else off
			var pts := PackedVector2Array([Vector2(x + slant, top), Vector2(x + seg[0], top),
				Vector2(x + seg[0] - slant, top + seg[1]), Vector2(x, top + seg[1])])
			draw_colored_polygon(pts, tint)
			x += seg[0] + gap


## Yellow and black hazard stripes down both ends of its parent (START RUN), drawn over its box.
class HazardEnds extends Control:
	const STRIPES: int = 4

	func _ready() -> void:
		name = "HazardEnds"
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_preset(Control.PRESET_FULL_RECT)
		item_rect_changed.connect(queue_redraw)
		var parent := get_parent() as Control
		if parent != null:
			parent.resized.connect(queue_redraw)

	func _draw() -> void:
		var parent := get_parent() as Control
		var frame := Rect2(-position, parent.size if parent != null else size)
		var width: float = Data.num(HUB_FILE, LOOK_KEY + "hazard_end_px")
		var inset: float = Data.num(HUB_FILE, LOOK_KEY + "hazard_inset_px")
		for left: bool in [true, false]:
			var x0: float = frame.position.x + inset if left else frame.end.x - inset - width
			var area := Rect2(x0, frame.position.y + inset, width, frame.size.y - inset * 2.0)
			draw_rect(area, UiTheme.color("hazard_dark"))
			var step: float = area.size.y / float(STRIPES)
			for i: int in STRIPES:
				var y: float = area.position.y + step * float(i)
				var pts := PackedVector2Array([Vector2(area.position.x, y + step * 0.5),
					Vector2(area.end.x, y), Vector2(area.end.x, y + step * 0.5), Vector2(area.position.x, y + step)])
				draw_colored_polygon(pts, UiTheme.color("hazard"))
