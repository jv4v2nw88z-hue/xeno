class_name UpgradeCard
extends Button
## One card of the upgrade pick (UpgradePickScreen deals three). A Button, so mouse, keyboard and
## controller press it like any button; it draws itself in the lidar HUD look: a dark face with a
## green grid, a dotted white border (point lines), rarity-coloured corner brackets and glow, a
## drawn icon for its category (scanner rings, weapon crosshair, body heartbeat) and its words.
## Rare cards get a light band sweeping the face; prototype cards also shed little red points.
## Face down it shows a back of dotted scan rings.
## All motion is state the screen tweens (travel, spin_deg, flip_t, lift, punch, fly_scale); this
## node composes them into its transform every frame. Tuning: data/mods.json cards, rarities,
## categories (cached by the screen into `cfg`).

const DATA_FILE: String = "mods"
const KEY_HINT: String = "[%d]"
const NEW_TAG: String = "NEW"
const LEVEL_UP_TAG: String = "LV %d  >  LV %d"
## Icon names of data/mods.json categories.*.icon.
const ICON_SCANNER: String = "scanner"
const ICON_WEAPON: String = "weapon"
const ICON_BODY: String = "body"
## Layout fractions of the card height (where each part sits; not tuning).
const ROW_TAGS: float = 0.04
const ROW_ICON: float = 0.25
const ROW_NAME: float = 0.4
const ROW_LEVEL: float = 0.48
const ROW_PIPS: float = 0.535
const ROW_DESC: float = 0.575
const ROW_EFFECT: float = 0.78
const ROW_KEY: float = 0.915
const SIDE_INSET: float = 0.07
## Lines of the description shown at most (a longer one is cut, so it never runs into the effect).
const DESC_MAX_LINES: int = 3
const PIP_SIZE_FRAC: float = 0.035
const PIP_GAP_FRAC: float = 0.02
const BRACKET_FRAC: float = 0.12
const BRACKET_WIDTH_PX: float = 2.0
const LINE_WIDTH_PX: float = 2.0
const ICON_RINGS: int = 3
const ICON_RING_DOTS: int = 18
const BACK_RINGS: int = 5
const BACK_RING_DOTS: int = 28
const ARC_POINTS: int = 32
const SHINE_ALPHA: float = 0.09
const GLOW_ALPHA: float = 0.55
const BORDER_ALPHA: float = 0.8
const DIM_ALPHA: float = 0.35
const SPARK_SPEED_PX_S: float = 34.0
const SPARK_LIFE_S: float = 1.1
const SPARK_SIZE_PX: float = 2.0
const TILT_FOLLOW: float = 10.0
const FULL_TURN: float = TAU

## Index on the screen (0-based) and the offer it shows ({id, level, is_new}).
var index: int = 0
var offer: Dictionary = {}
var upgrade_id: String = ""
var rarity_id: String = ""
var rarity_color: Color = Color.WHITE
## Values from data/mods.json the screen cached (cards.* numbers and colours).
var cfg: Dictionary = {}

## Tweened by the screen.
## The card's resting top-left on the table.
var slot: Vector2 = Vector2.ZERO
## Offset from the slot (deal-in starts below the screen and travels to zero; pick flies away).
var travel: Vector2 = Vector2.ZERO
var spin_deg: float = 0.0
## 0 face down, 1 face up; the card turns edge-on at 0.5.
var flip_t: float = 0.0
## 0 resting, 1 lifted and glowing (hover or focus).
var lift: float = 0.0
## Extra scale: the pick punch and the fly-away shrink.
var punch: float = 1.0
var fly_scale: float = 1.0
## Hover, tilt, bob and sparks only while this is true (the screen sets it once the deal is done).
var live: bool = false

var face_up: bool = false
var name_label: Label
var level_label: Label
var desc_label: Label
var effect_label: Label
var key_label: Label
var tags_label: Label
var rarity_label: Label

var _panel: StyleBoxFlat
var _tilt_deg: float = 0.0
var _time: float = 0.0
var _sparks: Array[Vector4] = []
var _spark_left: float = 0.0
var _spark_count: int = 0
var _shine: bool = false
var _icon: String = ""
var _max_level: int = 1


## Fills the card for `new_offer` (index `i`). Call before adding it to the tree.
func setup(i: int, new_offer: Dictionary, config: Dictionary) -> void:
	index = i
	offer = new_offer
	cfg = config
	upgrade_id = offer[UpgradeRules.OFFER_ID]
	rarity_id = UpgradeRules.rarity(upgrade_id)
	rarity_color = UpgradeRules.rarity_color(rarity_id)
	_shine = Data.flag(DATA_FILE, "rarities.%s.shine" % rarity_id)
	_spark_count = Data.integer(DATA_FILE, "rarities.%s.sparks" % rarity_id)
	_icon = UpgradeRules.category_icon(UpgradeRules.category(upgrade_id))
	_max_level = maxi(UpgradeRules.max_level(upgrade_id), 1)
	name = "Card%d" % (i + 1)
	text = ""
	flat = true
	focus_mode = Control.FOCUS_NONE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = cfg["size"]
	size = cfg["size"]
	pivot_offset = size * 0.5
	var empty := StyleBoxEmpty.new()
	for state: StringName in [&"normal", &"hover", &"pressed", &"focus", &"disabled", &"hover_pressed"]:
		add_theme_stylebox_override(state, empty)
	_panel = StyleBoxFlat.new()
	_panel.bg_color = cfg["panel"]
	_panel.set_corner_radius_all(int(cfg["corner_px"]))
	_panel.set_border_width_all(1)
	_panel.border_color = Color(rarity_color, DIM_ALPHA)
	_panel.anti_aliasing = true
	_build_labels()
	UiTheme.add_frame(self, UiGrungeFrame.STYLE_PLATE)
	_set_face(false)
	mouse_entered.connect(_on_mouse_entered)


## The words on the card, for tests and the debug log.
func card_text() -> String:
	return "%s | %s | %s | %s" % [name_label.text, level_label.text, desc_label.text, effect_label.text]


## Points the card is shedding now (prototype rarity; tests).
func spark_count() -> int:
	return _sparks.size()


## Lets the player press it (after the deal).
func set_live(on: bool) -> void:
	live = on
	focus_mode = Control.FOCUS_ALL if on else Control.FOCUS_NONE
	mouse_filter = Control.MOUSE_FILTER_STOP if on else Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	_time += delta
	if (flip_t >= 0.5) != face_up:
		_set_face(flip_t >= 0.5)
	var target_tilt: float = 0.0
	if live and is_hovered():
		var local: Vector2 = get_local_mouse_position()
		target_tilt = float(cfg["tilt_deg"]) * clampf((local.x / size.x - 0.5) * 2.0, -1.0, 1.0)
	_tilt_deg = lerpf(_tilt_deg, target_tilt, minf(delta * TILT_FOLLOW, 1.0))
	var bob: float = 0.0
	if live and has_focus():
		bob = sin(_time * FULL_TURN / float(cfg["bob_period_s"])) * float(cfg["bob_px"])
	var hover_scale: float = lerpf(1.0, float(cfg["hover_scale"]), lift)
	var s: float = hover_scale * punch * fly_scale
	position = slot + travel + Vector2(0.0, -float(cfg["hover_lift_px"]) * lift + bob)
	rotation = deg_to_rad(spin_deg + _tilt_deg)
	scale = Vector2(absf(cos(flip_t * PI)) * s, s)
	_tick_sparks(delta)
	queue_redraw()


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	var glow: float = lift
	if face_up:
		_panel.shadow_color = Color(rarity_color, GLOW_ALPHA * glow)
		_panel.shadow_size = int(float(cfg["glow_px"]) * glow)
		_panel.bg_color = cfg["panel"]
		_panel.border_color = Color(rarity_color, lerpf(DIM_ALPHA, 1.0, glow))
		draw_style_box(_panel, rect)
		_draw_grid(rect)
		_draw_scanline(rect)
		_draw_icon(Vector2(size.x * 0.5, size.y * ROW_ICON), float(cfg["icon_px"]) * 0.5)
		_draw_pips()
		if _shine:
			_draw_shine(rect)
		_draw_border(rect, cfg["edge"])
		_draw_brackets(rect)
		for spark: Vector4 in _sparks:
			var alpha: float = clampf(spark.w / SPARK_LIFE_S, 0.0, 1.0)
			draw_rect(Rect2(Vector2(spark.x, spark.y), Vector2.ONE * SPARK_SIZE_PX), Color(rarity_color, alpha))
	else:
		_panel.shadow_size = 0
		_panel.bg_color = cfg["back"]
		_panel.border_color = Color(cfg["edge"], DIM_ALPHA)
		draw_style_box(_panel, rect)
		_draw_back(rect)
		_draw_border(rect, Color(cfg["edge"], DIM_ALPHA))


func _set_face(up: bool) -> void:
	face_up = up
	for label: Label in [name_label, level_label, desc_label, effect_label, key_label, tags_label, rarity_label]:
		label.visible = up


func _build_labels() -> void:
	var inset: float = size.x * SIDE_INSET
	var width: float = size.x - inset * 2.0
	var text_color: Color = cfg["text"]
	var dim_color: Color = cfg["dim_text"]
	var is_new: bool = offer[UpgradeRules.OFFER_NEW]
	var level: int = offer[UpgradeRules.OFFER_LEVEL]
	tags_label = _label(UpgradeRules.category_label(UpgradeRules.category(upgrade_id)), int(cfg["tag_font"]),
		dim_color, HORIZONTAL_ALIGNMENT_LEFT, Vector2(inset, size.y * ROW_TAGS), width)
	rarity_label = _label(UpgradeRules.rarity_label(rarity_id), int(cfg["tag_font"]), rarity_color,
		HORIZONTAL_ALIGNMENT_RIGHT, Vector2(inset, size.y * ROW_TAGS), width)
	name_label = _label(UpgradeRules.display_name(upgrade_id), int(cfg["name_font"]), text_color,
		HORIZONTAL_ALIGNMENT_CENTER, Vector2(inset, size.y * ROW_NAME), width)
	var level_text: String = NEW_TAG if is_new else LEVEL_UP_TAG % [level - 1, level]
	level_label = _label(level_text, int(cfg["tag_font"]), cfg["new"] if is_new else dim_color,
		HORIZONTAL_ALIGNMENT_CENTER, Vector2(inset, size.y * ROW_LEVEL), width)
	desc_label = _label(UpgradeRules.description(upgrade_id), int(cfg["body_font"]), Color(text_color, BORDER_ALPHA),
		HORIZONTAL_ALIGNMENT_CENTER, Vector2(inset, size.y * ROW_DESC), width)
	desc_label.max_lines_visible = DESC_MAX_LINES
	effect_label = _label(UpgradeRules.level_text(upgrade_id, level), int(cfg["body_font"]), rarity_color,
		HORIZONTAL_ALIGNMENT_CENTER, Vector2(inset, size.y * ROW_EFFECT), width)
	key_label = _label(KEY_HINT % (index + 1), int(cfg["tag_font"]), Color(dim_color, BORDER_ALPHA),
		HORIZONTAL_ALIGNMENT_CENTER, Vector2(inset, size.y * ROW_KEY), width)


func _label(words: String, font_size: int, color: Color, align: HorizontalAlignment, at: Vector2, width: float) -> Label:
	var label := Label.new()
	label.text = words
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = align
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.position = at
	label.size = Vector2(width, 0.0)
	label.custom_minimum_size = Vector2(width, 0.0)
	label.add_theme_font_size_override(&"font_size", font_size)
	label.add_theme_color_override(&"font_color", color)
	add_child(label)
	return label


func _draw_grid(rect: Rect2) -> void:
	var step: float = float(cfg["grid_px"])
	var color: Color = cfg["grid"]
	var inset: float = float(cfg["corner_px"]) * 0.5
	var x: float = step
	while x < rect.size.x:
		draw_line(Vector2(x, inset), Vector2(x, rect.size.y - inset), color, 1.0)
		x += step
	var y: float = step
	while y < rect.size.y:
		draw_line(Vector2(inset, y), Vector2(rect.size.x - inset, y), color, 1.0)
		y += step


func _draw_scanline(rect: Rect2) -> void:
	var speed: float = float(cfg["scanline_speed"])
	var y: float = fmod(_time * speed, rect.size.y)
	draw_line(Vector2(0.0, y), Vector2(rect.size.x, y), Color(rarity_color, SHINE_ALPHA), float(cfg["scanline_px"]))


## The dotted border: square points every border_dot_px, inset from the edge.
func _draw_border(rect: Rect2, color: Color) -> void:
	var inset: float = float(cfg["corner_px"]) * 0.5
	var step: float = float(cfg["dot_px"])
	var dot: Vector2 = Vector2.ONE * float(cfg["dot_size_px"])
	var inner := rect.grow(-inset)
	var x: float = inner.position.x + step
	while x < inner.end.x - step * 0.5:
		draw_rect(Rect2(Vector2(x, inner.position.y), dot), Color(color, BORDER_ALPHA))
		draw_rect(Rect2(Vector2(x, inner.end.y - dot.y), dot), Color(color, BORDER_ALPHA))
		x += step
	var y: float = inner.position.y + step
	while y < inner.end.y - step * 0.5:
		draw_rect(Rect2(Vector2(inner.position.x, y), dot), Color(color, BORDER_ALPHA))
		draw_rect(Rect2(Vector2(inner.end.x - dot.x, y), dot), Color(color, BORDER_ALPHA))
		y += step


func _draw_brackets(rect: Rect2) -> void:
	var inset: float = float(cfg["corner_px"]) * 0.5
	var arm: float = rect.size.x * BRACKET_FRAC
	var inner := rect.grow(-inset)
	var color := Color(rarity_color, lerpf(BORDER_ALPHA, 1.0, lift))
	var corners: Array[Vector2] = [inner.position, Vector2(inner.end.x, inner.position.y), inner.end, Vector2(inner.position.x, inner.end.y)]
	var dirs: Array[Vector2] = [Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1), Vector2(1, -1)]
	for i: int in corners.size():
		var c: Vector2 = corners[i]
		draw_line(c, c + Vector2(dirs[i].x * arm, 0.0), color, BRACKET_WIDTH_PX)
		draw_line(c, c + Vector2(0.0, dirs[i].y * arm), color, BRACKET_WIDTH_PX)


## Filled pips for the levels the card's offer reaches, hollow ones for the rest.
func _draw_pips() -> void:
	var pip: float = size.x * PIP_SIZE_FRAC
	var gap: float = size.x * PIP_GAP_FRAC
	var level: int = offer[UpgradeRules.OFFER_LEVEL]
	var total: float = _max_level * pip + (_max_level - 1) * gap
	var x: float = (size.x - total) * 0.5
	var y: float = size.y * ROW_PIPS
	for i: int in _max_level:
		var r := Rect2(Vector2(x, y), Vector2(pip, pip))
		if i < level - 1:
			draw_rect(r, Color(cfg["dim_text"], BORDER_ALPHA))
		elif i == level - 1:
			draw_rect(r, rarity_color)
		else:
			draw_rect(r, Color(cfg["dim_text"], DIM_ALPHA), false, 1.0)
		x += pip + gap


func _draw_icon(center: Vector2, radius: float) -> void:
	var color := Color(rarity_color, lerpf(BORDER_ALPHA, 1.0, lift))
	var white: Color = cfg["edge"]
	match _icon:
		ICON_WEAPON:
			draw_arc(center, radius * 0.7, 0.0, FULL_TURN, ARC_POINTS, color, LINE_WIDTH_PX, true)
			for dir: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
				draw_line(center + dir * radius * 0.3, center + dir * radius, white, LINE_WIDTH_PX)
			draw_circle(center, LINE_WIDTH_PX * 1.5, color)
		ICON_BODY:
			var w: float = radius * 2.0
			var left: float = center.x - radius
			var points := PackedVector2Array([
				Vector2(left, center.y), Vector2(left + w * 0.3, center.y),
				Vector2(left + w * 0.38, center.y - radius * 0.3), Vector2(left + w * 0.46, center.y + radius * 0.6),
				Vector2(left + w * 0.56, center.y - radius * 0.9), Vector2(left + w * 0.64, center.y),
				Vector2(left + w, center.y)])
			draw_polyline(points, color, LINE_WIDTH_PX, true)
			# A moving blip along the line, like a heart monitor.
			var t: float = fmod(_time, 1.0)
			draw_circle(Vector2(left + w * t, center.y), LINE_WIDTH_PX, white)
		_:
			# Scanner: rings of points expanding out from a centre dot, the newest ring brightest.
			var phase: float = fmod(_time * 0.5, 1.0)
			for ring: int in ICON_RINGS:
				var r: float = radius * (float(ring) + phase) / float(ICON_RINGS)
				var alpha: float = 1.0 - (float(ring) + phase) / float(ICON_RINGS)
				for d: int in ICON_RING_DOTS:
					var a: float = FULL_TURN * float(d) / float(ICON_RING_DOTS)
					draw_rect(Rect2(center + Vector2(cos(a), sin(a)) * r, Vector2.ONE * 2.0), Color(white, alpha))
			draw_circle(center, LINE_WIDTH_PX * 2.0, color)


## A slanted band of light that sweeps across the face every shine_period_s (rare and up).
func _draw_shine(rect: Rect2) -> void:
	var period: float = float(cfg["shine_period_s"])
	var t: float = fmod(_time, period) / period
	var band: float = float(cfg["shine_px"])
	var x: float = lerpf(-band * 2.0, rect.size.x + band, t)
	var slant: float = rect.size.y * 0.35
	var poly := PackedVector2Array([Vector2(x, 0.0), Vector2(x + band, 0.0),
		Vector2(x + band - slant, rect.size.y), Vector2(x - slant, rect.size.y)])
	var box := PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)])
	for part: PackedVector2Array in Geometry2D.intersect_polygons(poly, box):
		draw_colored_polygon(part, Color(Color.WHITE, SHINE_ALPHA))


## The back: dotted scan rings from the centre, all one colour, so the rarity stays hidden.
func _draw_back(rect: Rect2) -> void:
	var center: Vector2 = rect.get_center()
	var max_r: float = minf(rect.size.x, rect.size.y) * 0.42
	var color: Color = cfg["dim_text"]
	for ring: int in BACK_RINGS:
		var r: float = max_r * float(ring + 1) / float(BACK_RINGS)
		for d: int in BACK_RING_DOTS:
			var a: float = FULL_TURN * float(d) / float(BACK_RING_DOTS) + float(ring) * 0.2
			draw_rect(Rect2(center + Vector2(cos(a), sin(a)) * r, Vector2.ONE * 2.0), Color(color, BORDER_ALPHA - ring * 0.1))
	draw_circle(center, LINE_WIDTH_PX * 2.0, color)


## Prototype cards shed little points off their edge (x, y, drift direction as an angle, life left).
func _tick_sparks(delta: float) -> void:
	for i: int in range(_sparks.size() - 1, -1, -1):
		var s: Vector4 = _sparks[i]
		s.w -= delta
		if s.w <= 0.0:
			_sparks.remove_at(i)
			continue
		s.x += cos(s.z) * SPARK_SPEED_PX_S * delta
		s.y += sin(s.z) * SPARK_SPEED_PX_S * delta
		_sparks[i] = s
	if _spark_count <= 0 or not face_up:
		return
	_spark_left -= delta
	if _spark_left > 0.0:
		return
	_spark_left = SPARK_LIFE_S / float(_spark_count)
	var along: float = randf() * (size.x + size.y) * 2.0
	var at: Vector2
	var out_angle: float
	if along < size.x:
		at = Vector2(along, 0.0)
		out_angle = -PI * 0.5
	elif along < size.x + size.y:
		at = Vector2(size.x, along - size.x)
		out_angle = 0.0
	elif along < size.x * 2.0 + size.y:
		at = Vector2(along - size.x - size.y, size.y)
		out_angle = PI * 0.5
	else:
		at = Vector2(0.0, along - size.x * 2.0 - size.y)
		out_angle = PI
	_sparks.append(Vector4(at.x, at.y, out_angle + randf_range(-0.6, 0.6), SPARK_LIFE_S))


func _on_mouse_entered() -> void:
	if live and not has_focus():
		grab_focus()
