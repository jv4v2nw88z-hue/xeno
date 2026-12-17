class_name EmoteWheel
extends CanvasLayer
## The emote wheel (Brian, 2026-12-17; look after docs/references/emote-wheel-reference.jpg): the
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
## The metal is shaders/emote_wheel.gdshader; the figures, labels, the gear's sign, the title and the
## hint bar are drawn here. Child of the Player scene; plays emotes through the EmotePlayer in the
## "emote_player" group. Tuning and the slots: data/emotes.json.

const EMOTES_FILE: String = "emotes"
const W: String = "wheel."
## Above the crosshair (2) and the HUD, under the pause menu (50).
const WHEEL_LAYER: int = 3
const SHADER: Shader = preload("res://shaders/emote_wheel.gdshader")
const KEY_SLOT_KB: String = "kb"
const KEY_SLOT_PAD: String = "pad"
const FIRE_ACTION: StringName = &"fire"
const MOUSE_LEFT_CODE: String = "mouse:1"
## Theme colours the shader takes (uniform name -> UiTheme colour key).
const SHADER_COLORS: Dictionary = {
	"steel": "steel", "steel_dark": "steel_dark", "rust": "rust", "rust_dark": "rust_dark",
	"hazard": "hazard", "hazard_dark": "hazard_dark", "accent": "accent",
}
## The shader's float uniforms that come straight from data/emotes.json wheel.
const SHADER_FLOATS: PackedStringArray = [
	"plate_inner", "plate_outer", "plate_half_deg", "rim_inner", "rim_outer", "stripe_inner",
	"stripe_outer", "face_inner", "hub_ring_inner", "hub_ring_outer", "gear_outer", "gear_inner",
	"gear_teeth", "disc", "spoke_width", "bolt_radius", "bolts_per_slot", "rust_scale", "rust_amount",
	"stripe_count", "hover_glow",
]
## The radiation sign's three blades: their half-width (degrees) and radii as fractions of the sign.
const BLADE_HALF_DEG: float = 30.0
const BLADE_INNER: float = 0.16
const BLADE_OUTER: float = 0.5
const BLADE_STEPS: int = 8
const BLADE_COUNT: int = 3
const SIGN_HUB: float = 0.1
## Points of the triangle round the sign, as fractions of the emblem size.
## The figures' drawing: torso and head sizes in line widths, glow passes (widths in glow_px, last
## pass the white core), the helmet brim's width and lift in head radii and its line in line widths.
const TORSO_WIDTH: float = 1.8
const HEAD_RADIUS: float = 2.4
const GLOW_WIDTHS: PackedFloat32Array = [1.0, 0.5, 0.0]
const GLOW_ALPHAS: PackedFloat32Array = [0.18, 0.35, 1.0]
const BRIM_WIDTH: float = 1.1
const BRIM_LIFT: float = 0.15
const BRIM_LINE: float = 0.5
## The lit slot's brackets sit this many half sizes round its figure; its hint centres on the
## figure's corner away from its name (in half sizes).
const BRACKET_BOX: float = 1.15
const HINT_CORNER: float = 0.9
## Hint bar: padding inside a key box, and the gap after it, in font sizes.
const KEY_PAD_EM: float = 0.4
const KEY_GAP_EM: float = 0.7
const TRIANGLE_RADIUS: float = 1.0
const TRIANGLE_DOWN: float = 0.18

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
var _font: Font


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
	_font = UiTheme.title_font()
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
	_view.draw.connect(_draw_view)
	_root.add_child(_view)
	_apply_shader()
	_set_shown(false)
	Events.palette_changed.connect(func(_palette: String) -> void: _apply_shader())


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
	if offset.length() < radius() * Data.num(EMOTES_FILE, W + "hub_ring_outer"):
		return -1
	return slot_at_angle(rad_to_deg(atan2(offset.x, -offset.y)))


## The centre of slot `index` at `fraction` of the radius (viewport coordinates).
func slot_point(index: int, fraction: float) -> Vector2:
	var deg: float = Data.num(EMOTES_FILE, "first_slot_deg") + index * 360.0 / maxi(slots.size(), 1)
	var a: float = deg_to_rad(deg)
	return centre() + Vector2(sin(a), -cos(a)) * radius() * fraction


## Where slot `index` draws (viewport coordinates): "label", its name's centre; "icon", the
## figure's centre; "half", the figure's half size (wheel.icon_size at most); "hint", where the lit
## slot's hint goes (the figure's corner away from the name). Slots that point up or down put the
## name outward, its far edge on wheel.label_edge, and the figure between it and the hub; slots that
## point sideways (|y| under wheel.stack_below_y) stack the name under the figure, since a wide
## name laid outward there would squeeze the figure.
func slot_layout(index: int) -> Dictionary:
	var r: float = radius()
	var span: float = TAU / maxi(slots.size(), 1)
	var a: float = deg_to_rad(Data.num(EMOTES_FILE, "first_slot_deg")) + index * span
	var dir := Vector2(sin(a), -cos(a))
	var size_px: int = int(_num("label_px"))
	var lines: PackedStringArray = str(slots[index].get("label", "")).split("\n")
	var width: float = 0.0
	for line: String in lines:
		width = maxf(width, _font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x)
	var height: float = _font.get_height(size_px) * lines.size()
	var gap: float = r * _num("icon_gap")
	var inner: float = r * _num("face_inner") + gap
	var edge: float = r * _num("label_edge")
	var max_half: float = r * _num("icon_size")
	var place: Dictionary = {}
	var corner := Vector2(signf(dir.x), -signf(dir.y))
	if absf(dir.y) < _num("stack_below_y"):
		var mid: Vector2 = centre() + dir * (inner + edge) / 2.0
		var room: float = (inner + edge) / 2.0 * tan(span / 2.0) - gap
		var half: float = clampf((2.0 * room - gap - height) / 2.0, 0.0, max_half)
		var top: float = mid.y - (2.0 * half + gap + height) / 2.0
		place = {
			"icon": Vector2(mid.x, top + half),
			"label": Vector2(mid.x, top + 2.0 * half + gap + height / 2.0),
			"half": half,
		}
		corner.y = -1.0
	else:
		# How far the text box reaches along the slot's direction from its centre.
		var reach: float = absf(dir.x) * width / 2.0 + absf(dir.y) * height / 2.0
		var label_t: float = edge - reach
		var outer: float = label_t - reach - gap
		place = {
			"label": centre() + dir * label_t,
			"icon": centre() + dir * (inner + outer) / 2.0,
			"half": clampf((outer - inner) / 2.0, 0.0, max_half),
		}
	place["hint"] = (place.icon as Vector2) + corner * float(place.half) * HINT_CORNER
	return place


func centre() -> Vector2:
	return get_viewport().get_visible_rect().size / 2.0


## The wheel's radius in pixels.
func radius() -> float:
	var size: Vector2 = get_viewport().get_visible_rect().size
	return minf(size.x, size.y) * Data.num(EMOTES_FILE, W + "radius_frac")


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
	_view.queue_redraw()


func _set_shown(shown: bool) -> void:
	_backdrop.visible = shown
	_root.visible = shown


func _apply_shader() -> void:
	_material.set_shader_parameter("slots", float(maxi(slots.size(), 1)))
	_material.set_shader_parameter("first_deg", Data.num(EMOTES_FILE, "first_slot_deg"))
	for key: String in SHADER_FLOATS:
		_material.set_shader_parameter(key, Data.num(EMOTES_FILE, W + key))
	for uniform: String in SHADER_COLORS:
		_material.set_shader_parameter(uniform, UiTheme.color(SHADER_COLORS[uniform]))


func _num(key: String) -> float:
	return Data.num(EMOTES_FILE, W + key)


## Draws the figures, labels, the lit slot's brackets and hint, the gear's sign, the title and the
## hint bar over the metal.
func _draw_view() -> void:
	var r: float = radius()
	var c: Vector2 = centre()
	var white: Color = UiTheme.color("text_bright")
	var amber: Color = UiTheme.color("accent")
	var hazard: Color = UiTheme.color("hazard")
	var outline: Color = UiTheme.color("outline")
	for i: int in slots.size():
		var lit: bool = i == hovered
		var label: String = str(slots[i].get("label", ""))
		var place: Dictionary = slot_layout(i)
		_draw_figure(str(slots[i].get("id", "")), place.icon, place.half, lit)
		_draw_text_block(label, place.label, int(_num("label_px")), white, outline)
		if lit:
			_draw_brackets(place.icon, place.half, amber)
			var hint: String = _num_text("hover_hint") % _pick_word()
			_draw_text_block(hint, place.hint,
				int(_num("hover_hint_px")), white, outline)
	_draw_emblem(c, r * _num("emblem_size"), hazard, outline)
	_draw_text_block(_num_text("title"), c + Vector2(0.0, -r * (1.0 + _num("title_gap"))),
		int(_num("title_px")), hazard, outline)
	_draw_hint_bar(c + Vector2(0.0, r * (1.0 + _num("hint_gap"))), white, hazard, outline)


func _num_text(key: String) -> String:
	return Data.text(EMOTES_FILE, W + key)


## The word for the pick button: LEFT CLICK, or the bound key or pad input's name.
func _pick_word() -> String:
	if _using_pad:
		return InputBindings.label(InputBindings.current_code(String(FIRE_ACTION), KEY_SLOT_PAD))
	var code: String = InputBindings.current_code(String(FIRE_ACTION), KEY_SLOT_KB)
	return _num_text("mouse_pick") if code == MOUSE_LEFT_CODE else InputBindings.label(code)


## Centred text (lines split on \n) round `at`, with a dark outline so it reads on the metal.
func _draw_text_block(text: String, at: Vector2, size_px: int, color: Color, outline: Color) -> void:
	var lines: PackedStringArray = text.split("\n")
	var line_h: float = _font.get_height(size_px)
	var top: float = at.y - line_h * lines.size() / 2.0 + _font.get_ascent(size_px)
	for n: int in lines.size():
		var width: float = _font.get_string_size(lines[n], HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x
		var pos := Vector2(at.x - width / 2.0, top + n * line_h)
		_view.draw_string_outline(_font, pos, lines[n], HORIZONTAL_ALIGNMENT_LEFT, -1, size_px,
			maxi(2, size_px / 6), outline)
		_view.draw_string(_font, pos, lines[n], HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, color)


## Emote `id`'s glowing figure (data/emotes.json icons) in a box `half` pixels from `at`.
func _draw_figure(id: String, at: Vector2, half: float, lit: bool) -> void:
	var key: String = "icons." + id
	if not Data.has_value(EMOTES_FILE, key):
		return
	var line_px: float = _num("icon_line_px")
	var glow_px: float = _num("icon_glow_px")
	var core: Color = UiTheme.color("text_bright")
	var glow: Color = UiTheme.color("accent") if lit else core
	var chains: Array[PackedVector2Array] = []
	var widths: PackedFloat32Array = PackedFloat32Array()
	chains.append(_points(Data.floats(EMOTES_FILE, key + ".torso"), at, half))
	widths.append(line_px * TORSO_WIDTH)
	for limb: Variant in Data.list(EMOTES_FILE, key + ".limbs"):
		chains.append(_points(PackedFloat32Array(limb as Array), at, half))
		widths.append(line_px)
	var head_xy: PackedFloat32Array = Data.floats(EMOTES_FILE, key + ".head")
	var head: Vector2 = at + Vector2(head_xy[0], head_xy[1]) * half
	var head_r: float = line_px * HEAD_RADIUS
	# Glow first (wide, faint), then the white core, joints rounded with dots.
	for pass_i: int in GLOW_WIDTHS.size():
		var extra: float = glow_px * GLOW_WIDTHS[pass_i]
		var col: Color = glow if pass_i < GLOW_WIDTHS.size() - 1 else core
		col.a = GLOW_ALPHAS[pass_i]
		for k: int in chains.size():
			var width: float = widths[k] + extra
			_view.draw_polyline(chains[k], col, width, true)
			for point: Vector2 in chains[k]:
				_view.draw_circle(point, width * 0.5, col, true, -1.0, true)
		_view.draw_circle(head, head_r + extra * 0.5, col, true, -1.0, true)
	# The helmet's brim, a dark line across the head.
	var brim := Vector2(head_r * BRIM_WIDTH, 0.0)
	var lift := Vector2(0.0, -head_r * BRIM_LIFT)
	_view.draw_line(head - brim + lift, head + brim + lift, UiTheme.color("steel_dark"), line_px * BRIM_LINE, true)


func _points(flat: PackedFloat32Array, at: Vector2, half: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for n: int in range(0, flat.size() - 1, 2):
		out.append(at + Vector2(flat[n], flat[n + 1]) * half)
	return out


## Amber corner brackets round the lit slot's figure.
func _draw_brackets(at: Vector2, half: float, color: Color) -> void:
	var box: float = half * BRACKET_BOX
	var arm: float = half * _num("bracket_frac")
	for sx: float in [-1.0, 1.0]:
		for sy: float in [-1.0, 1.0]:
			var corner: Vector2 = at + Vector2(sx, sy) * box
			_view.draw_polyline(PackedVector2Array([corner - Vector2(sx * arm, 0.0), corner,
				corner - Vector2(0.0, sy * arm)]), color, _num("bracket_px"), true)


## The gear's sign: a hazard triangle with a radiation trefoil, and the EMOTES label under it.
func _draw_emblem(at: Vector2, size: float, color: Color, outline: Color) -> void:
	var tri := PackedVector2Array()
	for k: int in 4:
		var a: float = deg_to_rad(k * 120.0)
		tri.append(at + Vector2(sin(a), -cos(a)) * size * TRIANGLE_RADIUS + Vector2(0.0, -size * TRIANGLE_DOWN))
	_view.draw_polyline(tri, outline, _num("icon_line_px") * 2.0, true)
	_view.draw_polyline(tri, color, _num("icon_line_px"), true)
	var sign_at: Vector2 = at + Vector2(0.0, size * TRIANGLE_DOWN * 0.4)
	for blade: int in BLADE_COUNT:
		var mid: float = blade * 360.0 / BLADE_COUNT
		var shape := PackedVector2Array()
		for s: int in BLADE_STEPS + 1:
			var a: float = deg_to_rad(mid - BLADE_HALF_DEG + 2.0 * BLADE_HALF_DEG * s / BLADE_STEPS)
			shape.append(sign_at + Vector2(sin(a), -cos(a)) * size * BLADE_OUTER)
		for s: int in range(BLADE_STEPS, -1, -1):
			var a: float = deg_to_rad(mid - BLADE_HALF_DEG + 2.0 * BLADE_HALF_DEG * s / BLADE_STEPS)
			shape.append(sign_at + Vector2(sin(a), -cos(a)) * size * BLADE_INNER)
		_view.draw_colored_polygon(shape, color)
	_view.draw_circle(sign_at, size * SIGN_HUB, color, true, -1.0, true)
	_draw_text_block(_num_text("emblem"), at + Vector2(0.0, size * 1.05), int(_num("emblem_px")), color, outline)


## The hint bar under the wheel: [key] CLOSE and [pick] PLAY.
func _draw_hint_bar(at: Vector2, text_color: Color, key_color: Color, outline: Color) -> void:
	var size_px: int = int(_num("hint_px"))
	var close_key: String = InputBindings.label(InputBindings.current_code(Data.text(EMOTES_FILE, "action"),
		KEY_SLOT_PAD if _using_pad else KEY_SLOT_KB))
	var parts: Array = [[close_key, _num_text("hint_close")], [_pick_word(), _num_text("hint_pick")]]
	var gap: float = size_px * 2.0
	var pad: float = size_px * KEY_PAD_EM
	var widths: PackedFloat32Array = PackedFloat32Array()
	var total: float = 0.0
	for part: Array in parts:
		var w: float = _font.get_string_size(str(part[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x + pad * 2.0 \
			+ size_px * KEY_GAP_EM + _font.get_string_size(str(part[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x
		widths.append(w)
		total += w
	total += gap * (parts.size() - 1)
	var x: float = at.x - total / 2.0
	var line_h: float = _font.get_height(size_px)
	for n: int in parts.size():
		var key_text: String = str(parts[n][0])
		var key_w: float = _font.get_string_size(key_text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x + pad * 2.0
		var box := Rect2(Vector2(x, at.y - line_h / 2.0 - pad * 0.5), Vector2(key_w, line_h + pad))
		_view.draw_rect(box, Color(outline, 0.6), true)
		_view.draw_rect(box, key_color, false, 2.0, true)
		var base_y: float = at.y - line_h / 2.0 + _font.get_ascent(size_px)
		_view.draw_string(_font, Vector2(x + pad, base_y), key_text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, key_color)
		_view.draw_string_outline(_font, Vector2(x + key_w + size_px * KEY_GAP_EM, base_y), str(parts[n][1]),
			HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, maxi(2, size_px / 6), outline)
		_view.draw_string(_font, Vector2(x + key_w + size_px * KEY_GAP_EM, base_y), str(parts[n][1]),
			HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, text_color)
		x += widths[n] + gap
