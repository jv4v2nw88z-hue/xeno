class_name LoadoutPortrait
extends Control
## The loadout screen's stand-in portrait of the character: a silhouette (a head over a body) drawn
## as a grid of lidar dots, with a slow scan line that brightens the dots it passes, like the
## character is being scanned. Shape and spacing per character in data/loadout.json
## characters.<id>.portrait (PLACEHOLDER until the character art lands). Draws only while visible.

const DATA_FILE: String = "loadout"
const UI_KEY: String = "ui."
## Seconds for the scan line to cross the portrait, and how far (0..1 of the height) its glow reaches.
const SCAN_PERIOD_S: float = 2.4
const SCAN_GLOW: float = 0.12
## Dots dim to this alpha away from the scan line, and the head sits this far (0..1) from the top.
const BASE_ALPHA: float = 0.45
const HEAD_TOP: float = 0.04
## The body's shoulders round off over this fraction of its height.
const SHOULDER_ROUND: float = 0.25

var character_id: String = ""
var _shape: Dictionary = {}
var _dot_color: Color = Color.WHITE
var _dot_px: float = 2.0
var _scan_t: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var size_px: PackedFloat32Array = Data.floats(DATA_FILE, UI_KEY + "portrait_size_px")
	custom_minimum_size = Vector2(size_px[0], size_px[1])
	_dot_color = Data.color(DATA_FILE, UI_KEY + "portrait_dot_color")
	_dot_px = Data.num(DATA_FILE, UI_KEY + "portrait_dot_px")


func set_character(id: String) -> void:
	character_id = id
	var key: String = "characters.%s.portrait" % id
	_shape = Data.section(DATA_FILE, key) if Data.has_value(DATA_FILE, key) else {}
	queue_redraw()


## How many dots the silhouette has (for tests: every character draws something).
func dot_count() -> int:
	return _dots().size()


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_scan_t = fmod(_scan_t + delta / SCAN_PERIOD_S, 1.0)
	queue_redraw()


func _draw() -> void:
	var h: float = size.y
	for dot: Vector2 in _dots():
		var glow: float = clampf(1.0 - absf(dot.y / h - _scan_t) / SCAN_GLOW, 0.0, 1.0)
		var color := _dot_color
		color.a = lerpf(BASE_ALPHA, 1.0, glow)
		draw_rect(Rect2(dot - Vector2.ONE * _dot_px * 0.5, Vector2.ONE * _dot_px * (1.0 + glow)), color)


func _dots() -> PackedVector2Array:
	var out := PackedVector2Array()
	if _shape.is_empty() or size.x <= 0.0 or size.y <= 0.0:
		return out
	var spacing: float = maxf(float(_shape.get("spacing_px", 6.0)), 1.0)
	var w: float = size.x
	var h: float = size.y
	var head_w: float = float(_shape.get("head_w", 0.3)) * w
	var head_h: float = float(_shape.get("head_h", 0.25)) * h
	var body_w: float = float(_shape.get("body_w", 0.7)) * w
	var body_h: float = float(_shape.get("body_h", 0.6)) * h
	var head_c := Vector2(w * 0.5, HEAD_TOP * h + head_h * 0.5)
	var body_top: float = h - body_h
	var y: float = spacing * 0.5
	while y < h:
		var x: float = spacing * 0.5
		while x < w:
			var p := Vector2(x, y)
			if _in_ellipse(p, head_c, head_w * 0.5, head_h * 0.5) or _in_body(p, w * 0.5, body_top, body_w, body_h):
				out.append(p)
			x += spacing
		y += spacing
	return out


static func _in_ellipse(p: Vector2, c: Vector2, rx: float, ry: float) -> bool:
	if rx <= 0.0 or ry <= 0.0:
		return false
	var d := (p - c) / Vector2(rx, ry)
	return d.length_squared() <= 1.0


## A body with rounded shoulders: full width below the shoulder band, narrowing towards the top.
static func _in_body(p: Vector2, cx: float, top: float, width: float, height: float) -> bool:
	if p.y < top or height <= 0.0:
		return false
	var t: float = (p.y - top) / (height * SHOULDER_ROUND)
	var half: float = width * 0.5 * (sqrt(clampf(t, 0.0, 1.0)) if t < 1.0 else 1.0)
	return absf(p.x - cx) <= half
