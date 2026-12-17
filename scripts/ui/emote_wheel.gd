class_name EmoteWheel
extends CanvasLayer
## The emote wheel (Brian, 2026-12-17; looks like docs/references/emote-wheel-reference.jpg): the
## emote_wheel key (V, or the right stick click) opens a round rusty metal wheel over the running
## game, and the same key closes it. Moving the mouse over a slot lights it amber; a left click
## plays that emote on the player's character and closes the wheel. With a gamepad the right stick
## picks the slot and the fire trigger plays it. The game keeps running behind it (it is not a
## pause), dimmed a little; the whole wheel is slightly see-through (data/emotes.json wheel.alpha).
##
## While it is open the mouse pointer shows (the Crosshair hides), the player doesn't aim or shoot,
## and the click that picks an emote doesn't fire the gun once the wheel closes (blocks_fire()).
## The pause menu, a death or leaving the run closes it.
##
## It is a flat picture (Brian: "doesn't need to be made a 3d object"): the metal and the six
## figures are his reference's own art, cut apart by tools/gen_emote_wheel_art.py
## (assets/ui/emote_wheel/); shaders/emote_wheel.gdshader turns the hovered slot amber. The names,
## the title, the hint bar and the lit slot's brackets and hint are drawn here in a bold condensed
## sans so they stay sharp. Where everything sits is in frame units: -1..1 across the square frame
## the art is cut to, y down (data/emotes.json slots and wheel). Child of the Player scene; plays
## emotes through the EmotePlayer in the "emote_player" group.

const EMOTES_FILE: String = "emotes"
const W: String = "wheel."
## Above the crosshair (2) and the HUD, under the pause menu (50).
const WHEEL_LAYER: int = 3
const SHADER: Shader = preload("res://shaders/emote_wheel.gdshader")
const KEY_SLOT_KB: String = "kb"
const KEY_SLOT_PAD: String = "pad"
const FIRE_ACTION: StringName = &"fire"
const MOUSE_LEFT_CODE: String = "mouse:1"
## The shader's float uniforms that come straight from data/emotes.json wheel.
const SHADER_FLOATS: PackedStringArray = [
	"band_inner", "band_outer", "lit_contrast", "lit_edge_width", "lit_edge_glow", "lit_edge_glow_alpha",
]
## DejaVu Sans Bold's capital height as a share of its font size (the font's own metric), so a
## size in data/emotes.json can be given as the capitals' height, as measured on the reference.
const CAP_HEIGHT_EM: float = 0.729
## The lit slot's brackets: the four corners of its plate, as [radius key, which spoke] (0 = the
## slot's first spoke clockwise, 1 = its second).
const BRACKET_CORNERS: Array = [["bracket_outer", 0], ["bracket_inner", 0], ["bracket_inner", 1],
	["bracket_outer", 1]]
## Hint bar and hover hint: padding inside a key box and the gap after it, in capital heights.
const KEY_PAD_CAPS: float = 0.5
const KEY_GAP_CAPS: float = 0.6
const PART_GAP_CAPS: float = 3.0
const CAPITALS: String = "ABCDEFGHIJKLMNOPQRSTUVWXYZ"
const HINT_MARK_CAPS: float = 0.5

static var _open: bool = false
static var _swallow_fire: bool = false

## The slot under the pointer or stick; -1 when none.
var hovered: int = -1
## The slots (data/emotes.json slots) in wheel order.
var slots: Array[Dictionary] = []

var _player: Player
var _root: Control
var _backdrop: ColorRect
var _face: ColorRect
var _view: Control
var _material: ShaderMaterial
var _using_pad: bool = false
var _font: FontVariation
## _font at one size, its letters pulled together to match the squeeze (size -> FontVariation).
var _sized: Dictionary = {}
var _figures: Texture2D


## True while a wheel is open.
static func is_open() -> bool:
	return _open


## True while the fire button belongs to the wheel: while it is open, and from the click that picked
## an emote until that button is let go.
static func blocks_fire() -> bool:
	return _open or _swallow_fire


func _ready() -> void:
	layer = WHEEL_LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS
	_player = get_parent() as Player
	for entry: Variant in Data.list(EMOTES_FILE, "slots"):
		slots.append(entry as Dictionary)
	_font = FontVariation.new()
	_font.base_font = load(UiTheme.FONT_CLEAN_BOLD_PATH) as FontFile
	_font.fallbacks = [ThemeDB.fallback_font] as Array[Font]
	_font.variation_transform = Transform2D(Vector2(_num("font_condense"), 0.0), Vector2(0.0, 1.0), Vector2.ZERO)
	_figures = load(_num_text("figures")) as Texture2D
	_backdrop = ColorRect.new()
	_backdrop.name = "Backdrop"
	_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_backdrop.color = Color(UiTheme.color("outline"), Data.num(EMOTES_FILE, W + "backdrop_alpha"))
	_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_backdrop)
	_root = Control.new()
	_root.name = "Wheel"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.modulate.a = Data.num(EMOTES_FILE, W + "alpha")
	add_child(_root)
	_face = ColorRect.new()
	_face.name = "Face"
	_face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_face.material = _material
	_root.add_child(_face)
	_view = Control.new()
	_view.name = "View"
	_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_view.draw.connect(_draw_view)
	_root.add_child(_view)
	_apply_shader()
	_set_shown(false)


func _exit_tree() -> void:
	if _open:
		_open = false
		Events.emote_wheel_toggled.emit(false)
	_swallow_fire = false


## Opens the wheel (no slot lit until the pointer or stick picks one).
func open() -> void:
	if _open or not _can_open():
		return
	_open = true
	hovered = -1
	_set_shown(true)
	Events.emote_wheel_toggled.emit(true)


## Closes the wheel without playing anything.
func close() -> void:
	if not _open:
		return
	_open = false
	hovered = -1
	_set_shown(false)
	Events.emote_wheel_toggled.emit(false)


func toggle() -> void:
	if _open:
		close()
	else:
		open()


## Plays slot `index`'s emote on the player's character and closes the wheel. False when nothing
## could play it.
func pick(index: int) -> bool:
	if index < 0 or index >= slots.size():
		return false
	var id: String = str(slots[index].get("id", ""))
	close()
	var target: EmotePlayer = emote_player()
	return target != null and target.play(id)


## The EmotePlayer the wheel plays on: the one under this wheel's player, else the first in the
## "emote_player" group.
func emote_player() -> EmotePlayer:
	var fallback: EmotePlayer = null
	for node: Node in get_tree().get_nodes_in_group(EmotePlayer.GROUP):
		var target := node as EmotePlayer
		if target == null:
			continue
		if _player != null and target.player == _player:
			return target
		if fallback == null:
			fallback = target
	return fallback


## The slot at angle `deg` (clockwise from straight up).
func slot_at_angle(deg: float) -> int:
	if slots.is_empty():
		return -1
	var span: float = 360.0 / slots.size()
	var rel: float = fposmod(deg - Data.num(EMOTES_FILE, "first_slot_deg") + span * 0.5, 360.0)
	return clampi(int(floor(rel / span)), 0, slots.size() - 1)


## The slot under `point` (viewport coordinates): any point outside the hub picks by its angle, so
## the pointer needn't stay on the wheel; -1 inside the hub.
func slot_at_point(point: Vector2) -> int:
	var offset: Vector2 = point - centre()
	if offset.length() < radius() * _num("band_inner"):
		return -1
	return slot_at_angle(rad_to_deg(atan2(offset.x, -offset.y)))


## Viewport coordinates of a point given in frame units (-1..1 across the frame, y down).
func frame_point(xy: Vector2) -> Vector2:
	return centre() + xy * radius()


## Where slot `index` draws (viewport coordinates): "label", its name's centre; "icon", its
## figure's centre and "half", the figure's half size (from its figure_box); "hint", where the lit
## slot's LEFT CLICK TO ACTIVATE sits. All from the slot's entry in data/emotes.json, measured on
## the reference.
func slot_layout(index: int) -> Dictionary:
	var slot: Dictionary = slots[index]
	var box: PackedFloat32Array = PackedFloat32Array(slot.get("figure_box", [0.0, 0.0, 0.0, 0.0]) as Array)
	var lo := Vector2(box[0], box[1])
	var hi := Vector2(box[2], box[3])
	return {
		"label": frame_point(_vec(slot.get("label_at", [0.0, 0.0]))),
		"icon": frame_point((lo + hi) / 2.0),
		"half": maxf(hi.x - lo.x, hi.y - lo.y) / 2.0 * radius(),
		"box": Rect2(frame_point(lo), (hi - lo) * radius()),
		"hint": frame_point(_vec(slot.get("hint_at", [0.0, 0.0]))),
	}


func centre() -> Vector2:
	return get_viewport().get_visible_rect().size / 2.0


## The half size of the square frame the wheel's art fills, in pixels.
func radius() -> float:
	var size: Vector2 = get_viewport().get_visible_rect().size
	return minf(size.x, size.y) * _num("radius_frac")


## The font size whose capitals are `cap` frame units tall.
func font_px(cap: float) -> int:
	return maxi(1, roundi(cap * radius() / CAP_HEIGHT_EM))


func _can_open() -> bool:
	if get_tree().paused:
		return false
	return _player == null or not _player.dead


func _input(event: InputEvent) -> void:
	var action := StringName(Data.text(EMOTES_FILE, "action"))
	if InputMap.has_action(action) and event.is_action_pressed(action) and not event.is_echo():
		if _open or _can_open():
			toggle()
			get_viewport().set_input_as_handled()
		return
	if not _open:
		return
	if event is InputEventMouseMotion:
		_using_pad = false
		hovered = slot_at_point((event as InputEventMouseMotion).position)
		_view.queue_redraw()
	elif event.is_action_pressed(FIRE_ACTION):
		if event is InputEventMouseButton:
			_using_pad = false
			hovered = slot_at_point((event as InputEventMouseButton).position)
		get_viewport().set_input_as_handled()
		if hovered >= 0:
			_swallow_fire = true
			pick(hovered)


func _process(_delta: float) -> void:
	if _swallow_fire and not Input.is_action_pressed(FIRE_ACTION):
		_swallow_fire = false
	if not _open:
		return
	if not _can_open():
		close()
		return
	var stick: Vector2 = Input.get_vector(&"aim_left", &"aim_right", &"aim_up", &"aim_down")
	if stick.length() > Data.num(EMOTES_FILE, "pad_select_deadzone"):
		_using_pad = true
		hovered = slot_at_angle(rad_to_deg(atan2(stick.x, -stick.y)))
	var size: Vector2 = Vector2.ONE * radius() * 2.0
	_face.size = size
	_face.position = centre() - size / 2.0
	_material.set_shader_parameter("hovered", hovered)
	_material.set_shader_parameter("frame_px", radius())
	_view.queue_redraw()


func _set_shown(shown: bool) -> void:
	_backdrop.visible = shown
	_root.visible = shown


func _apply_shader() -> void:
	_material.set_shader_parameter("plate", load(_num_text("plate")) as Texture2D)
	_material.set_shader_parameter("slots", float(maxi(slots.size(), 1)))
	_material.set_shader_parameter("first_deg", Data.num(EMOTES_FILE, "first_slot_deg"))
	for key: String in SHADER_FLOATS:
		_material.set_shader_parameter(key, _num(key))
	var tint: PackedFloat32Array = Data.floats(EMOTES_FILE, W + "lit_tint")
	_material.set_shader_parameter("lit_tint", Vector3(tint[0], tint[1], tint[2]))
	_material.set_shader_parameter("lit_edge", _color("lit_edge_color"))


func _num(key: String) -> float:
	return Data.num(EMOTES_FILE, W + key)


func _num_text(key: String) -> String:
	return Data.text(EMOTES_FILE, W + key)


func _color(key: String) -> Color:
	return Color.html(_num_text(key))


func _vec(value: Variant) -> Vector2:
	var list: Array = value as Array
	return Vector2(float(list[0]), float(list[1]))


## Draws the figures, the names, the lit slot's brackets and hint, the title and the hint bar over
## the metal.
func _draw_view() -> void:
	var r: float = radius()
	var c: Vector2 = centre()
	if _figures != null:
		_view.draw_texture_rect(_figures, Rect2(c - Vector2.ONE * r, Vector2.ONE * r * 2.0), false)
	var label_px: int = font_px(_num("label_cap"))
	var label_line: float = _num("label_line") * r
	for i: int in slots.size():
		var place: Dictionary = slot_layout(i)
		_draw_text_block(str(slots[i].get("label", "")), place.label, label_px, label_line,
			_color("lit_label_color" if i == hovered else "label_color"), true)
		if i == hovered:
			_draw_brackets(i)
			_draw_hover_hint(place.hint)
	_draw_text_block(_num_text("title"), frame_point(_vec(Data.list(EMOTES_FILE, W + "title_at"))),
		font_px(_num("title_cap")), 0.0, _color("title_color"), true)
	_draw_hint_bar(frame_point(_vec(Data.list(EMOTES_FILE, W + "hint_at"))))


## The word for the pick button: LEFT CLICK, or the bound key or pad input's name.
func _pick_word() -> String:
	if _using_pad:
		return InputBindings.label(InputBindings.current_code(String(FIRE_ACTION), KEY_SLOT_PAD))
	var code: String = InputBindings.current_code(String(FIRE_ACTION), KEY_SLOT_KB)
	return _num_text("mouse_pick") if code == MOUSE_LEFT_CODE else InputBindings.label(code)


## Centred text (lines split on \n, `line_h` apart; 0 for the font's own) round `at`, with the
## reference's dark outline and, when `shadow`, a soft drop shadow so it reads on the metal.
func _draw_text_block(text: String, at: Vector2, size_px: int, line_h: float, color: Color,
		shadow: bool) -> void:
	var lines: PackedStringArray = text.split("\n")
	var cap: float = size_px * CAP_HEIGHT_EM
	var step: float = line_h if line_h > 0.0 else _font_at(size_px).get_height(size_px)
	var outline: Color = _color("outline_color")
	var outline_px: int = maxi(1, roundi(size_px * _num("outline_em")))
	var shadow_off: Vector2 = Vector2.ONE * size_px * _num("shadow_em")
	var shadow_col := Color(outline, _num("shadow_alpha"))
	for n: int in lines.size():
		var width: float = _font_at(size_px).get_string_size(lines[n], HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x
		var base_y: float = at.y + cap / 2.0 + (n - (lines.size() - 1) / 2.0) * step
		var pos := Vector2(at.x - width / 2.0, base_y)
		if shadow:
			_view.draw_string_outline(_font_at(size_px), pos + shadow_off, lines[n], HORIZONTAL_ALIGNMENT_LEFT, -1,
				size_px, outline_px * 2, shadow_col)
		_view.draw_string_outline(_font_at(size_px), pos, lines[n], HORIZONTAL_ALIGNMENT_LEFT, -1, size_px,
			outline_px, outline)
		_view.draw_string(_font_at(size_px), pos, lines[n], HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, color)


## Amber L brackets in the lit slot's four corners, their arms along its spokes and its rims.
func _draw_brackets(index: int) -> void:
	var span: float = TAU / maxi(slots.size(), 1)
	var start: float = deg_to_rad(Data.num(EMOTES_FILE, "first_slot_deg")) + (index - 0.5) * span
	var r: float = radius()
	var margin: float = _num("bracket_margin") * r
	var arm: float = _num("bracket_arm") * r
	var color: Color = _color("bracket_color")
	var width: float = maxf(1.0, _num("bracket_width") * r)
	for corner: Array in BRACKET_CORNERS:
		var at_r: float = _num(str(corner[0])) * r
		var side: int = int(corner[1])
		var edge: float = start + side * span
		var dir := Vector2(sin(edge), -cos(edge))
		# Into the slot across the spoke (clockwise for the first spoke, back for the second).
		var across := Vector2(cos(edge), sin(edge)) * (1.0 if side == 0 else -1.0)
		var inward: float = 1.0 if str(corner[0]) == "bracket_inner" else -1.0
		var point: Vector2 = centre() + dir * at_r + across * margin
		_view.draw_polyline(PackedVector2Array([point + across * arm, point, point + dir * inward * arm]),
			color, width, true)


## LEFT CLICK / TO ACTIVATE between thin bracket marks, centred on `at`.
func _draw_hover_hint(at: Vector2) -> void:
	var text: String = _num_text("hover_hint") % _pick_word()
	var size_px: int = font_px(_num("hover_hint_cap"))
	var line_h: float = _num("hover_hint_line") * radius()
	var color: Color = _color("label_color")
	_draw_text_block(text, at, size_px, line_h, color, false)
	var width: float = 0.0
	for line: String in text.split("\n"):
		width = maxf(width, _font_at(size_px).get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x)
	var cap: float = size_px * CAP_HEIGHT_EM
	var half_h: float = line_h / 2.0 + cap
	var mark: float = cap * HINT_MARK_CAPS
	var line_w: float = maxf(1.0, _num("hint_mark_width") * radius())
	for sx: float in [-1.0, 1.0]:
		var x: float = at.x + sx * (width / 2.0 + mark)
		_view.draw_polyline(PackedVector2Array([Vector2(x - sx * mark, at.y - half_h), Vector2(x, at.y - half_h),
			Vector2(x, at.y + half_h), Vector2(x - sx * mark, at.y + half_h)]), color, line_w, true)


## The hint bar under the wheel: [key] CLOSE and [pick] PLAY, keys in gold boxes as on the reference.
func _draw_hint_bar(at: Vector2) -> void:
	var size_px: int = font_px(_num("hint_cap"))
	var cap: float = size_px * CAP_HEIGHT_EM
	var close_key: String = InputBindings.label(InputBindings.current_code(Data.text(EMOTES_FILE, "action"),
		KEY_SLOT_PAD if _using_pad else KEY_SLOT_KB))
	var parts: Array = [[close_key, _num_text("hint_close")], [_pick_word(), _num_text("hint_pick")]]
	var pad: float = cap * KEY_PAD_CAPS
	var gap: float = cap * KEY_GAP_CAPS
	var widths: PackedFloat32Array = PackedFloat32Array()
	var total: float = 0.0
	for part: Array in parts:
		var w: float = _text_w(str(part[0]), size_px) + pad * 2.0 + gap + _text_w(str(part[1]), size_px)
		widths.append(w)
		total += w
	total += cap * PART_GAP_CAPS * (parts.size() - 1)
	var x: float = at.x - total / 2.0
	var key_col: Color = _color("key_color")
	var text_col: Color = _color("hint_color")
	var outline: Color = _color("outline_color")
	var base_y: float = at.y + cap / 2.0
	var box_line: float = maxf(1.0, _num("key_box_width") * radius())
	for n: int in parts.size():
		var key_text: String = str(parts[n][0])
		var key_w: float = _text_w(key_text, size_px) + pad * 2.0
		var box := Rect2(Vector2(x, at.y - cap / 2.0 - pad), Vector2(key_w, cap + pad * 2.0))
		_view.draw_rect(box, Color(outline, _num("key_fill_alpha")), true)
		_view.draw_rect(box, key_col, false, box_line, true)
		_view.draw_string(_font_at(size_px), Vector2(x + pad, base_y), key_text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, key_col)
		var word_x: float = x + key_w + gap
		_view.draw_string_outline(_font_at(size_px), Vector2(word_x, base_y), str(parts[n][1]), HORIZONTAL_ALIGNMENT_LEFT,
			-1, size_px, maxi(1, roundi(size_px * _num("outline_em"))), outline)
		_view.draw_string(_font_at(size_px), Vector2(word_x, base_y), str(parts[n][1]), HORIZONTAL_ALIGNMENT_LEFT, -1,
			size_px, text_col)
		x += widths[n] + cap * PART_GAP_CAPS


## The squeezed font at `size_px`. The squeeze narrows each letter but keeps its advance, so the
## letters are pulled together by the same share of an average capital's width.
func _font_at(size_px: int) -> FontVariation:
	if _sized.has(size_px):
		return _sized[size_px]
	var sized: FontVariation = _font.duplicate() as FontVariation
	var advance: float = _font.get_string_size(CAPITALS, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x / CAPITALS.length()
	sized.set_spacing(TextServer.SPACING_GLYPH, -roundi(advance * (1.0 - _num("font_condense"))))
	_sized[size_px] = sized
	return sized


func _text_w(text: String, size_px: int) -> float:
	return _font_at(size_px).get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x
