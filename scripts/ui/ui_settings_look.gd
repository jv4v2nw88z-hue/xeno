class_name UiSettingsLook
extends RefCounted
## The settings menu's look (Brian's reference mockup, 2026-12-15): a rusted frame with no drips,
## a SETTINGS header with a subtitle and hazard icons, tabs with line icons, bordered boxes (green
## for keyboard binds, amber for gamepad binds), leader lines after captions, hatched column
## headers, a segmented amber slider bar, RESET TAB between chevrons, a green hazard-striped BACK
## and a key cap hint bar. Shared by the title screen and the pause menu (SettingsPanel).
## Every number and string: data/settings.json "look". Colours are data/ui.json colour keys, read
## at draw time (or restyled on NOTIFICATION_THEME_CHANGED), so the sensor palettes recolour it.

const DATA_FILE: String = "settings"
const LOOK: String = "look."
const ICON_SPEAKER: String = "speaker"
const ICON_MONITOR: String = "monitor"
const ICON_GEAR: String = "gear"
const ICON_GAMEPAD: String = "gamepad"
const ICON_SLIDERS: String = "sliders"
const ICON_REFRESH: String = "refresh"
const ICON_WARNING: String = "warning"
const ICON_BIOHAZARD: String = "biohazard"
const ICON_WARNING_FILLED: String = "warning_filled"
const ICON_WARNING_BIO: String = "warning_bio"
## The shape kind that cuts its own list of shapes out of what came before it.
const SHAPE_CUT: String = "cut"
## Shape constants of the icons (not tuning).
const GEAR_TEETH: int = 8
const ARC_STEPS: int = 32
const BIO_LOBES: int = 3
## Suffixes of the box kinds in look.boxes.
const FOCUS_SUFFIX: String = "_focus"
const ACTIVE_SUFFIX: String = "_active"

static var _icons: Dictionary[String, ImageTexture] = {}


static func num(key: String) -> float:
	return Data.num(DATA_FILE, LOOK + key)


static func text(key: String) -> String:
	return Data.text(DATA_FILE, LOOK + key)


## A bordered box from look.boxes.<kind>.
static func box(kind: String) -> StyleBoxFlat:
	var key: String = LOOK + "boxes." + kind + "."
	var out := StyleBoxFlat.new()
	var fill: Color = UiTheme.color(Data.text(DATA_FILE, key + "fill_key"))
	fill.a = Data.num(DATA_FILE, key + "fill_alpha")
	out.bg_color = fill
	var line: Color = UiTheme.color(Data.text(DATA_FILE, key + "line_key"))
	line.a = Data.num(DATA_FILE, key + "line_alpha")
	out.border_color = line
	out.set_border_width_all(Data.integer(DATA_FILE, key + "line_px"))
	out.set_corner_radius_all(Data.integer(DATA_FILE, key + "radius_px"))
	var pad: PackedFloat32Array = Data.floats(DATA_FILE, key + "padding_px")
	out.content_margin_left = pad[0]
	out.content_margin_right = pad[0]
	out.content_margin_top = pad[1]
	out.content_margin_bottom = pad[1]
	return out


## Styles `button` as box `kind` (normal), kind_focus (hover, focus) and kind_active if it exists
## (pressed, for tabs), with `text_key` text and `lit_key` text when lit.
static func style_button(button: Button, kind: String, text_key: String, lit_key: String) -> void:
	var lit_kind: String = kind + FOCUS_SUFFIX
	var pressed_kind: String = kind + ACTIVE_SUFFIX
	if not Data.has_value(DATA_FILE, LOOK + "boxes." + pressed_kind):
		pressed_kind = lit_kind
	button.add_theme_stylebox_override(&"normal", box(kind))
	button.add_theme_stylebox_override(&"hover", box(lit_kind))
	button.add_theme_stylebox_override(&"pressed", box(pressed_kind))
	button.add_theme_stylebox_override(&"hover_pressed", box(pressed_kind))
	button.add_theme_stylebox_override(&"focus", box(lit_kind))
	var plain: Color = UiTheme.color(text_key)
	var lit: Color = UiTheme.color(lit_key)
	for name_: StringName in [&"font_color", &"icon_normal_color"]:
		button.add_theme_color_override(name_, plain)
	for name_: StringName in [&"font_hover_color", &"font_focus_color", &"font_pressed_color",
			&"font_hover_pressed_color", &"icon_hover_color", &"icon_focus_color", &"icon_pressed_color",
			&"icon_hover_pressed_color"]:
		button.add_theme_color_override(name_, lit)


## A white line icon (tint it with modulate or a Button's icon colours), drawn once and cached.
static func icon(icon_name: String) -> ImageTexture:
	if _icons.has(icon_name):
		return _icons[icon_name]
	var px: int = Data.integer(DATA_FILE, LOOK + "icon_texture_px")
	var image := Image.create_empty(px, px, false, Image.FORMAT_RGBA8)
	var shapes: Array = _shapes(icon_name)
	var stroke: float = num("icon_stroke") * 0.5
	for y: int in px:
		for x: int in px:
			var p := Vector2((float(x) + 0.5) / float(px), (float(y) + 0.5) / float(px))
			var cover: float = _cover_all(shapes, p, stroke, float(px))
			if cover > 0.0:
				image.set_pixel(x, y, Color(1.0, 1.0, 1.0, cover))
	var texture := ImageTexture.create_from_image(image)
	_icons[icon_name] = texture
	return texture


## A TextureRect showing icon `icon_name`, `px` square, tinted `color_key` (kept by Tinted).
static func icon_rect(icon_name: String, px: float, color_key: String) -> TextureRect:
	var out := Tinted.new()
	out.name = "Icon" + icon_name.to_pascal_case()
	out.texture = icon(icon_name)
	out.color_key = color_key
	out.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	out.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	out.custom_minimum_size = Vector2(px, px)
	out.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return out


## A label in the theme's body font at `size_px`, tinted `color_key`.
static func small_label(words: String, size_px: int, color_key: String) -> Label:
	var out: Label = UiTheme.label(words, UiTheme.DIM_LABEL)
	out.add_theme_font_size_override(&"font_size", size_px)
	out.add_theme_color_override(&"font_color", UiTheme.color(color_key))
	return out


## The SETTINGS header: the corner blocks (look.corner_left, look.corner_right) each side of the
## title, and the subtitle under it.
static func header(title: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = "Header"
	row.add_child(_corner_left())
	var middle := VBoxContainer.new()
	middle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	middle.add_theme_constant_override(&"separation", 0)
	row.add_child(middle)
	var big: Label = UiTheme.label(title, UiTheme.TITLE_LABEL)
	big.name = "Title"
	big.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	middle.add_child(big)
	var sub: Label = small_label(text("subtitle"), Data.integer(DATA_FILE, LOOK + "subtitle_px"), "text_dim")
	sub.name = "Subtitle"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	middle.add_child(sub)
	row.add_child(_corner_right())
	return row


## The top-left block: a big biohazard sign with a caption under it and tiny lines beside it.
static func _corner_left() -> HBoxContainer:
	var block := HBoxContainer.new()
	block.name = "CornerLeft"
	block.custom_minimum_size.x = num("corner_block_px")
	var key: String = LOOK + "corner_left."
	var sign := VBoxContainer.new()
	sign.add_theme_constant_override(&"separation", 0)
	sign.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sign.add_child(icon_rect(Data.text(DATA_FILE, key + "icon"), Data.num(DATA_FILE, key + "icon_px"), "accent"))
	var caption: Label = small_label(Data.text(DATA_FILE, key + "caption"), _corner_text_px(), "text_dim")
	caption.name = "Caption"
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sign.add_child(caption)
	block.add_child(sign)
	block.add_child(_tiny_lines(Data.texts(DATA_FILE, key + "lines"), HORIZONTAL_ALIGNMENT_LEFT))
	return block


## The top-right block: a row of filled warning signs with tiny lines under it.
static func _corner_right() -> VBoxContainer:
	var block := VBoxContainer.new()
	block.name = "CornerRight"
	block.custom_minimum_size.x = num("corner_block_px")
	block.alignment = BoxContainer.ALIGNMENT_CENTER
	block.add_theme_constant_override(&"separation", 2)
	var key: String = LOOK + "corner_right."
	var signs := HBoxContainer.new()
	signs.name = "Signs"
	signs.alignment = BoxContainer.ALIGNMENT_END
	var side: float = Data.num(DATA_FILE, key + "icon_px")
	for icon_name: String in Data.texts(DATA_FILE, key + "icons"):
		signs.add_child(icon_rect(icon_name, side, "accent"))
	block.add_child(signs)
	block.add_child(_tiny_lines(Data.texts(DATA_FILE, key + "lines"), HORIZONTAL_ALIGNMENT_RIGHT))
	return block


static func _corner_text_px() -> int:
	return Data.integer(DATA_FILE, LOOK + "corner_text_px")


## A column of tiny dim lines (the mockup's terminal print in the corners).
static func _tiny_lines(lines: PackedStringArray, align: HorizontalAlignment) -> VBoxContainer:
	var out := VBoxContainer.new()
	out.name = "Lines"
	out.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	out.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	out.add_theme_constant_override(&"separation", 0)
	for line: String in lines:
		var label: Label = small_label(line, _corner_text_px(), "text_dim")
		label.horizontal_alignment = align
		out.add_child(label)
	return out


## The green hazard-striped BACK button.
static func back_button(words: String = "") -> Button:
	var out := Button.new()
	out.text = words if not words.is_empty() else text("back_text")
	style_button(out, "back", "border_bright", "text_bright")
	out.add_child(StripeEnds.new())
	return out


## The key cap hints under BACK and the tiny flavour lines in the corners.
static func footer() -> VBoxContainer:
	var out := VBoxContainer.new()
	out.name = "Footer"
	out.add_theme_constant_override(&"separation", 0)
	var hints := HBoxContainer.new()
	hints.name = "Hints"
	hints.alignment = BoxContainer.ALIGNMENT_CENTER
	hints.add_theme_constant_override(&"separation", Data.integer(DATA_FILE, LOOK + "hint_gap_px"))
	for hint: Variant in Data.list(DATA_FILE, LOOK + "hints"):
		var pair := hint as Array
		var one := HBoxContainer.new()
		one.add_child(UiHubParts.keycaps(str(pair[0])))
		one.add_child(UiTheme.label(str(pair[1]), UiTheme.DIM_LABEL))
		hints.add_child(one)
	out.add_child(hints)
	var corners := HBoxContainer.new()
	corners.name = "Flavour"
	var size_px: int = Data.integer(DATA_FILE, LOOK + "flavour_px")
	var lines: PackedStringArray = Data.texts(DATA_FILE, LOOK + "flavour")
	var left: Label = small_label(lines[0], size_px, "text_dim")
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	corners.add_child(left)
	var right: Label = small_label(lines[1], size_px, "text_dim")
	right.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	corners.add_child(right)
	out.add_child(corners)
	return out


## The settings frame: a PanelContainer with the rusted frame in look.frame_style (no drips).
static func frame() -> PanelContainer:
	UiTheme.ensure()
	var out := Frame.new()
	UiTheme.add_frame(out, text("frame_style"), text("frame_lip_key"))
	return out


## Coverage of a list of shapes: the most of any shape, with each "cut" entry's own list taken out
## of everything before it.
static func _cover_all(shapes: Array, p: Vector2, half: float, px: float) -> float:
	var cover: float = 0.0
	for shape: Array in shapes:
		if str(shape[0]) == SHAPE_CUT:
			cover *= 1.0 - _cover_all(shape[1], p, half, px)
		else:
			cover = maxf(cover, _cover(shape, p, half, px))
	return cover


## `shapes` scaled by `scale` about the origin, then moved by `offset` (line widths scale too).
static func _moved(shapes: Array, scale: float, offset: Vector2) -> Array:
	var out: Array = []
	for shape: Array in shapes:
		var kind: String = shape[0]
		match kind:
			"line":
				var pts: Array = []
				for point: Vector2 in shape[1]:
					pts.append(point * scale + offset)
				out.append(["line", pts, float(shape[2]) * scale])
			"arc":
				out.append(["arc", (shape[1] as Vector2) * scale + offset, float(shape[2]) * scale,
					shape[3], shape[4], float(shape[5]) * scale])
			"poly":
				var pts: Array = []
				for point: Vector2 in shape[1]:
					pts.append(point * scale + offset)
				out.append(["poly", pts])
			"dot":
				out.append(["dot", (shape[1] as Vector2) * scale + offset, float(shape[2]) * scale])
			SHAPE_CUT:
				out.append([SHAPE_CUT, _moved(shape[1], scale, offset)])
	return out


## A filled warning triangle with a thin line cut just inside its edge and `glyph` cut out of it.
static func _filled_sign(glyph: Array) -> Array:
	var tri: Array = [Vector2(0.5, 0.07), Vector2(0.95, 0.88), Vector2(0.05, 0.88)]
	var inset: Array = [Vector2(0.5, 0.21), Vector2(0.84, 0.82), Vector2(0.16, 0.82), Vector2(0.5, 0.21)]
	var closed: Array = tri.duplicate()
	closed.append(tri[0])
	return [["poly", tri], ["line", closed, 1.1], [SHAPE_CUT, [["line", inset, 0.35]]], [SHAPE_CUT, glyph]]


## Coverage (0..1) of `shape` at unit point `p`. Shapes: ["line", [points], width_scale],
## ["arc", centre, radius, from_deg, to_deg, width_scale], ["poly", [points]], ["dot", centre, r].
static func _cover(shape: Array, p: Vector2, half: float, px: float) -> float:
	var kind: String = shape[0]
	match kind:
		"line":
			var pts: Array = shape[1]
			var w: float = half * float(shape[2])
			var best: float = INF
			for i: int in pts.size() - 1:
				best = minf(best, _segment_distance(p, pts[i], pts[i + 1]))
			return clampf((w - best) * px + 0.5, 0.0, 1.0)
		"arc":
			var c: Vector2 = shape[1]
			var r: float = shape[2]
			var from: float = deg_to_rad(float(shape[3]))
			var to: float = deg_to_rad(float(shape[4]))
			var w: float = half * float(shape[5])
			var best: float = INF
			for i: int in ARC_STEPS:
				var a0: float = lerpf(from, to, float(i) / float(ARC_STEPS))
				var a1: float = lerpf(from, to, float(i + 1) / float(ARC_STEPS))
				best = minf(best, _segment_distance(p, c + Vector2(cos(a0), sin(a0)) * r,
					c + Vector2(cos(a1), sin(a1)) * r))
			return clampf((w - best) * px + 0.5, 0.0, 1.0)
		"poly":
			var pts := PackedVector2Array(shape[1])
			if Geometry2D.is_point_in_polygon(p, pts):
				return 1.0
			var best: float = INF
			for i: int in pts.size():
				best = minf(best, _segment_distance(p, pts[i], pts[(i + 1) % pts.size()]))
			return clampf(0.5 - best * px, 0.0, 1.0)
		"dot":
			var c: Vector2 = shape[1]
			return clampf((float(shape[2]) - p.distance_to(c)) * px + 0.5, 0.0, 1.0)
	return 0.0


static func _segment_distance(p: Vector2, a: Vector2, b: Vector2) -> float:
	return p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b))


static func _shapes(icon_name: String) -> Array:
	match icon_name:
		ICON_SPEAKER:
			return [["poly", [Vector2(0.1, 0.36), Vector2(0.3, 0.36), Vector2(0.52, 0.16), Vector2(0.52, 0.84),
				Vector2(0.3, 0.64), Vector2(0.1, 0.64)]],
				["arc", Vector2(0.52, 0.5), 0.18, -45.0, 45.0, 1.0],
				["arc", Vector2(0.52, 0.5), 0.33, -45.0, 45.0, 1.0]]
		ICON_MONITOR:
			return [["line", [Vector2(0.08, 0.14), Vector2(0.92, 0.14), Vector2(0.92, 0.7), Vector2(0.08, 0.7),
				Vector2(0.08, 0.14)], 1.0],
				["line", [Vector2(0.5, 0.7), Vector2(0.5, 0.86)], 1.0],
				["line", [Vector2(0.28, 0.88), Vector2(0.72, 0.88)], 1.0]]
		ICON_GEAR:
			var gear: Array = [["arc", Vector2(0.5, 0.5), 0.27, 0.0, 360.0, 1.6],
				["arc", Vector2(0.5, 0.5), 0.09, 0.0, 360.0, 1.0]]
			for i: int in GEAR_TEETH:
				var a: float = TAU * float(i) / float(GEAR_TEETH)
				var d := Vector2(cos(a), sin(a))
				gear.append(["line", [Vector2(0.5, 0.5) + d * 0.28, Vector2(0.5, 0.5) + d * 0.44], 1.9])
			return gear
		ICON_GAMEPAD:
			return [["line", [Vector2(0.24, 0.28), Vector2(0.76, 0.28), Vector2(0.88, 0.46), Vector2(0.95, 0.72),
				Vector2(0.84, 0.8), Vector2(0.66, 0.62), Vector2(0.34, 0.62), Vector2(0.16, 0.8),
				Vector2(0.05, 0.72), Vector2(0.12, 0.46), Vector2(0.24, 0.28)], 1.0],
				["line", [Vector2(0.21, 0.45), Vector2(0.39, 0.45)], 1.0],
				["line", [Vector2(0.3, 0.36), Vector2(0.3, 0.54)], 1.0],
				["dot", Vector2(0.66, 0.4), 0.05], ["dot", Vector2(0.76, 0.5), 0.05]]
		ICON_SLIDERS:
			var out: Array = []
			var knobs: Array[float] = [0.66, 0.3, 0.55]
			for i: int in knobs.size():
				var y: float = 0.22 + 0.28 * float(i)
				out.append(["line", [Vector2(0.06, y), Vector2(0.94, y)], 1.0])
				out.append(["dot", Vector2(knobs[i], y), 0.09])
			return out
		ICON_REFRESH:
			return [["arc", Vector2(0.5, 0.5), 0.32, 20.0, 300.0, 1.2],
				["poly", [Vector2(0.78, 0.3), Vector2(0.72, 0.1), Vector2(0.58, 0.32)]]]
		ICON_WARNING:
			return [["line", [Vector2(0.5, 0.08), Vector2(0.94, 0.88), Vector2(0.06, 0.88), Vector2(0.5, 0.08)], 1.0],
				["line", [Vector2(0.5, 0.36), Vector2(0.5, 0.62)], 1.4],
				["dot", Vector2(0.5, 0.75), 0.055]]
		ICON_BIOHAZARD:
			# Three crescents (a disc with a bigger hole pushed outward, open at the tip), a hole in
			# the middle and a thin ring over them.
			var centre := Vector2(0.5, 0.55)
			var bio: Array = []
			var holes: Array = [["dot", centre, 0.075]]
			for i: int in BIO_LOBES:
				var a: float = -PI * 0.5 + TAU * float(i) / float(BIO_LOBES)
				var d := Vector2(cos(a), sin(a))
				bio.append(["dot", centre + d * 0.2, 0.235])
				holes.append(["dot", centre + d * 0.29, 0.17])
			bio.append([SHAPE_CUT, holes])
			bio.append(["arc", centre, 0.2, 0.0, 360.0, 0.55])
			return bio
		ICON_WARNING_FILLED:
			return _filled_sign([["line", [Vector2(0.5, 0.38), Vector2(0.5, 0.6)], 1.6],
				["dot", Vector2(0.5, 0.71), 0.055]])
		ICON_WARNING_BIO:
			return _filled_sign(_moved(_shapes(ICON_BIOHAZARD), 0.46, Vector2(0.27, 0.35)))
	push_warning("UiSettingsLook: no icon named %s" % icon_name)
	return []


## The settings frame's panel: the theme's panel box with look.padding_px inside, re-read on a
## palette change.
class Frame extends PanelContainer:
	var _styling: bool = false

	func _init() -> void:
		_apply()

	func _notification(what: int) -> void:
		if what == NOTIFICATION_THEME_CHANGED and not _styling:
			_apply()

	func _apply() -> void:
		_styling = true
		var style := ThemeDB.get_project_theme().get_stylebox(&"panel", &"PanelContainer").duplicate() as StyleBox
		var pad: PackedFloat32Array = Data.floats(UiSettingsLook.DATA_FILE, UiSettingsLook.LOOK + "padding_px")
		style.content_margin_left = pad[0]
		style.content_margin_right = pad[0]
		style.content_margin_top = pad[1]
		style.content_margin_bottom = pad[1]
		add_theme_stylebox_override(&"panel", style)
		_styling = false


## A TextureRect that keeps its tint in colour key `color_key` across palette changes.
class Tinted extends TextureRect:
	var color_key: String = "text"

	func _notification(what: int) -> void:
		if what == NOTIFICATION_THEME_CHANGED or what == NOTIFICATION_ENTER_TREE:
			self_modulate = UiTheme.color(color_key)


## The thin line after a caption's words, out to the caption's right edge. A child of the Label.
class Leader extends Control:
	func _ready() -> void:
		name = "Leader"
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_preset(Control.PRESET_FULL_RECT)
		(get_parent() as Control).resized.connect(queue_redraw)

	func _notification(what: int) -> void:
		if what == NOTIFICATION_THEME_CHANGED or what == NOTIFICATION_RESIZED:
			queue_redraw()

	func _draw() -> void:
		var label := get_parent() as Label
		if label == null or label.text.is_empty():
			return
		var font: Font = label.get_theme_font(&"font")
		var font_px: int = label.get_theme_font_size(&"font_size")
		var gap: float = UiSettingsLook.num("leader_gap_px")
		var start: float = font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_px).x + gap
		var end: float = label.size.x - gap
		if end <= start:
			return
		var tint: Color = UiTheme.color("text_dim")
		tint.a = UiSettingsLook.num("leader_alpha")
		var y: float = roundf(label.size.y * 0.5)
		draw_set_transform(-position)
		draw_line(Vector2(start, y), Vector2(end, y), tint, UiSettingsLook.num("leader_px"))


## Slanted hazard hatching that fills its width (beside KEYBOARD and GAMEPAD).
class Hatch extends Control:
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		custom_minimum_size.y = UiSettingsLook.num("hatch_height_px")

	func _notification(what: int) -> void:
		if what == NOTIFICATION_THEME_CHANGED or what == NOTIFICATION_RESIZED:
			queue_redraw()

	func _draw() -> void:
		var stripe: float = UiSettingsLook.num("hatch_stripe_px")
		var gap: float = UiSettingsLook.num("hatch_gap_px")
		var tint: Color = UiTheme.color("text_dim")
		tint.a = UiSettingsLook.num("hatch_alpha")
		var h: float = size.y
		var x: float = 0.0
		while x + stripe + h <= size.x:
			draw_colored_polygon(PackedVector2Array([Vector2(x + h, 0.0), Vector2(x + h + stripe, 0.0),
				Vector2(x + stripe, h), Vector2(x, h)]), tint)
			x += stripe + gap


## The segmented amber bar of a settings slider, drawn behind its grabber (a child of the HSlider,
## shown behind it; the slider's own track styles are emptied).
class SegmentTrack extends Control:
	var _slider: HSlider

	func _ready() -> void:
		name = "SegmentTrack"
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		show_behind_parent = true
		set_anchors_preset(Control.PRESET_FULL_RECT)
		_slider = get_parent() as HSlider
		_slider.value_changed.connect(func(_v: float) -> void: queue_redraw())
		_slider.changed.connect(queue_redraw)
		_slider.resized.connect(queue_redraw)

	func _notification(what: int) -> void:
		if what == NOTIFICATION_THEME_CHANGED or what == NOTIFICATION_RESIZED:
			queue_redraw()

	func _draw() -> void:
		if _slider == null:
			return
		var key: String = "slider."
		var bar: float = UiSettingsLook.num(key + "bar_px")
		var stripe: float = UiSettingsLook.num(key + "stripe_px")
		var line_px: float = UiSettingsLook.num(key + "line_px")
		var tick_gap: float = UiSettingsLook.num(key + "tick_gap_px")
		var tick: float = UiSettingsLook.num(key + "tick_px")
		var grab: float = float(_slider.get_theme_icon(&"grabber").get_width())
		var span: float = _slider.max_value - _slider.min_value
		var ratio: float = (_slider.value - _slider.min_value) / span if span > 0.0 else 0.0
		# Drawn in the slider's own space (the child's size can lag the slider's).
		draw_set_transform(-position)
		var width: float = _slider.size.x
		var fill_x: float = grab * 0.5 + ratio * maxf(width - grab, 0.0)
		var mid: float = roundf(_slider.size.y * 0.5)
		var top: float = mid - bar * 0.5
		var amber: Color = UiTheme.color("accent")
		var off: Color = UiTheme.color("text_dim")
		off.a = UiSettingsLook.num(key + "off_alpha")
		# The unlit track and its ticks.
		draw_line(Vector2(fill_x, mid), Vector2(width, mid), off, line_px)
		var x: float = tick_gap
		while x < width:
			if x > fill_x:
				draw_line(Vector2(x, mid - tick * 0.5), Vector2(x, mid + tick * 0.5), off, line_px * 0.5)
			x += tick_gap
		if fill_x <= 0.0:
			return
		# The lit bar: an amber outline with slanted stripes inside.
		draw_rect(Rect2(0.0, top, fill_x, bar), amber, false, line_px * 0.5)
		var s: float = 0.0
		while s + stripe * 2.0 <= fill_x:
			draw_colored_polygon(PackedVector2Array([Vector2(s + stripe, top), Vector2(s + stripe * 2.0, top),
				Vector2(s + stripe, top + bar), Vector2(s, top + bar)]), amber)
			s += stripe * 2.0


## Amber chevrons at both ends of its Button (>>>> on the left, <<<< on the right).
class ChevronEnds extends Control:
	func _ready() -> void:
		name = "ChevronEnds"
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_preset(Control.PRESET_FULL_RECT)
		(get_parent() as Control).resized.connect(queue_redraw)

	func _notification(what: int) -> void:
		if what == NOTIFICATION_THEME_CHANGED or what == NOTIFICATION_RESIZED:
			queue_redraw()

	func _draw() -> void:
		var key: String = "chevrons."
		var count: int = int(UiSettingsLook.num(key + "count"))
		var w: float = UiSettingsLook.num(key + "width_px")
		var gap: float = UiSettingsLook.num(key + "gap_px")
		var inset: float = UiSettingsLook.num(key + "inset_px")
		var stroke: float = UiSettingsLook.num(key + "stroke_px")
		var tint: Color = UiTheme.color("accent")
		var area: Vector2 = (get_parent() as Control).size
		draw_set_transform(-position)
		var h: float = area.y * 0.42
		var mid: float = area.y * 0.5
		for i: int in count:
			var lx: float = inset + float(i) * (w + gap)
			draw_polyline(PackedVector2Array([Vector2(lx, mid - h * 0.5), Vector2(lx + w, mid),
				Vector2(lx, mid + h * 0.5)]), tint, stroke, true)
			var rx: float = area.x - inset - float(i) * (w + gap)
			draw_polyline(PackedVector2Array([Vector2(rx, mid - h * 0.5), Vector2(rx - w, mid),
				Vector2(rx, mid + h * 0.5)]), tint, stroke, true)


## Green hazard stripes at both ends of its Button (BACK).
class StripeEnds extends Control:
	func _ready() -> void:
		name = "StripeEnds"
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_preset(Control.PRESET_FULL_RECT)
		(get_parent() as Control).resized.connect(queue_redraw)

	func _notification(what: int) -> void:
		if what == NOTIFICATION_THEME_CHANGED or what == NOTIFICATION_RESIZED:
			queue_redraw()

	func _draw() -> void:
		var key: String = "stripes."
		var width: float = UiSettingsLook.num(key + "width_px")
		var stripe: float = UiSettingsLook.num(key + "stripe_px")
		var inset: float = UiSettingsLook.num(key + "inset_px")
		var tint: Color = UiTheme.color("border_bright")
		var area_size: Vector2 = (get_parent() as Control).size
		draw_set_transform(-position)
		var h: float = area_size.y - inset * 2.0
		if h <= 0.0:
			return
		for left: bool in [true, false]:
			var x0: float = inset if left else area_size.x - inset - width
			var area := PackedVector2Array([Vector2(x0, inset), Vector2(x0 + width, inset),
				Vector2(x0 + width, inset + h), Vector2(x0, inset + h)])
			var x: float = x0 - h
			while x < x0 + width:
				var band := PackedVector2Array([Vector2(x + h, inset), Vector2(x + h + stripe, inset),
					Vector2(x + stripe, inset + h), Vector2(x, inset + h)])
				for piece: PackedVector2Array in Geometry2D.intersect_polygons(band, area):
					draw_colored_polygon(piece, tint)
				x += stripe * 2.0
