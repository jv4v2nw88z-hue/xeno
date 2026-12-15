class_name UiHubIcon
extends Control
## A small line icon for the hub (rows, stat chips): drawn from simple strokes in a square, in a
## theme colour, so the sensor palettes recolour it. Which icon goes where: data/hub.json ui.icons.
## Size and stroke: data/hub.json ui.icon_px / icon_stroke_px.

const HUB_FILE: String = "hub"
const ANTENNA: String = "antenna"
const CROSS: String = "cross"
const GEAR: String = "gear"
const LIST: String = "list"
const CLOCK: String = "clock"
const SKULL: String = "skull"
const CHIP: String = "chip"
const CHEVRON: String = "chevron"
const BOLT: String = "bolt"
const SUIT: String = "suit"
const RIFLE: String = "rifle"
const FILE: String = "file"
## Gear teeth and chip pins (shape constants, not tuning).
const GEAR_TEETH: int = 8
const CHIP_PINS: int = 3
const ARC_POINTS: int = 24

## One of the names above.
var icon: String = ""
## A data/ui.json colour key.
var color_key: String = "text"


func _init(icon_name: String = "", key: String = "text", px: float = 0.0) -> void:
	icon = icon_name
	color_key = key
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var side: float = px if px > 0.0 else Data.num(HUB_FILE, "ui.icon_px")
	custom_minimum_size = Vector2(side, side)
	size_flags_vertical = Control.SIZE_SHRINK_CENTER


func set_icon(icon_name: String, key: String) -> void:
	icon = icon_name
	color_key = key
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED or what == NOTIFICATION_RESIZED:
		queue_redraw()


## A point in the icon's unit square (0..1, y down) in pixels.
func _p(x: float, y: float) -> Vector2:
	var side: float = minf(size.x, size.y)
	var origin: Vector2 = (size - Vector2(side, side)) * 0.5
	return origin + Vector2(x, y) * side


func _line(points: Array, tint: Color, width: float) -> void:
	var pts := PackedVector2Array()
	for p: Vector2 in points:
		pts.append(_p(p.x, p.y))
	draw_polyline(pts, tint, width, true)


func _ring(center: Vector2, radius: float, tint: Color, width: float, from: float = 0.0, to: float = TAU) -> void:
	var side: float = minf(size.x, size.y)
	draw_arc(_p(center.x, center.y), radius * side, from, to, ARC_POINTS, tint, width, true)


func _draw() -> void:
	var tint: Color = UiTheme.color(color_key)
	var w: float = Data.num(HUB_FILE, "ui.icon_stroke_px")
	match icon:
		ANTENNA:
			_line([Vector2(0.5, 0.45), Vector2(0.5, 0.95)], tint, w)
			draw_circle(_p(0.5, 0.42), w * 1.2, tint)
			_ring(Vector2(0.5, 0.42), 0.2, tint, w, -PI * 0.25, PI * 0.25)
			_ring(Vector2(0.5, 0.42), 0.2, tint, w, PI * 0.75, PI * 1.25)
			_ring(Vector2(0.5, 0.42), 0.38, tint, w, -PI * 0.25, PI * 0.25)
			_ring(Vector2(0.5, 0.42), 0.38, tint, w, PI * 0.75, PI * 1.25)
		CROSS:
			var pts := PackedVector2Array([_p(0.35, 0.08), _p(0.65, 0.08), _p(0.65, 0.35), _p(0.92, 0.35),
				_p(0.92, 0.65), _p(0.65, 0.65), _p(0.65, 0.92), _p(0.35, 0.92), _p(0.35, 0.65),
				_p(0.08, 0.65), _p(0.08, 0.35), _p(0.35, 0.35)])
			draw_colored_polygon(pts, tint)
		GEAR:
			for i: int in GEAR_TEETH:
				var a: float = TAU * float(i) / float(GEAR_TEETH)
				var d := Vector2(cos(a), sin(a))
				_line([Vector2(0.5, 0.5) + d * 0.3, Vector2(0.5, 0.5) + d * 0.46], tint, w * 1.8)
			_ring(Vector2(0.5, 0.5), 0.3, tint, w * 1.6)
			_ring(Vector2(0.5, 0.5), 0.1, tint, w)
		LIST:
			for y: float in [0.25, 0.5, 0.75]:
				draw_circle(_p(0.12, y), w, tint)
				_line([Vector2(0.3, y), Vector2(0.92, y)], tint, w)
		CLOCK:
			_ring(Vector2(0.5, 0.56), 0.38, tint, w)
			_line([Vector2(0.5, 0.56), Vector2(0.5, 0.34)], tint, w)
			_line([Vector2(0.5, 0.56), Vector2(0.66, 0.64)], tint, w)
			_line([Vector2(0.4, 0.06), Vector2(0.6, 0.06)], tint, w)
		SKULL:
			draw_circle(_p(0.5, 0.42), minf(size.x, size.y) * 0.36, tint)
			draw_rect(Rect2(_p(0.3, 0.55), _p(0.7, 0.9) - _p(0.3, 0.55)), tint)
			var hole: Color = UiTheme.color("outline")
			draw_circle(_p(0.36, 0.45), minf(size.x, size.y) * 0.09, hole)
			draw_circle(_p(0.64, 0.45), minf(size.x, size.y) * 0.09, hole)
			_line([Vector2(0.5, 0.74), Vector2(0.5, 0.9)], hole, w)
		CHIP:
			draw_rect(Rect2(_p(0.24, 0.24), _p(0.76, 0.76) - _p(0.24, 0.24)), tint, false, w)
			draw_rect(Rect2(_p(0.4, 0.4), _p(0.6, 0.6) - _p(0.4, 0.4)), tint)
			for i: int in CHIP_PINS:
				var t: float = 0.34 + 0.16 * float(i)
				_line([Vector2(t, 0.06), Vector2(t, 0.24)], tint, w)
				_line([Vector2(t, 0.76), Vector2(t, 0.94)], tint, w)
				_line([Vector2(0.06, t), Vector2(0.24, t)], tint, w)
				_line([Vector2(0.76, t), Vector2(0.94, t)], tint, w)
		CHEVRON:
			_line([Vector2(0.2, 0.62), Vector2(0.5, 0.32), Vector2(0.8, 0.62)], tint, w * 1.6)
			_line([Vector2(0.2, 0.86), Vector2(0.5, 0.56), Vector2(0.8, 0.86)], tint, w * 1.6)
		BOLT:
			var bolt := PackedVector2Array([_p(0.58, 0.04), _p(0.22, 0.56), _p(0.48, 0.56), _p(0.4, 0.96),
				_p(0.78, 0.42), _p(0.52, 0.42)])
			draw_colored_polygon(bolt, tint)
		SUIT:
			_line([Vector2(0.3, 0.1), Vector2(0.08, 0.3), Vector2(0.2, 0.45), Vector2(0.28, 0.38),
				Vector2(0.28, 0.92), Vector2(0.72, 0.92), Vector2(0.72, 0.38), Vector2(0.8, 0.45),
				Vector2(0.92, 0.3), Vector2(0.7, 0.1), Vector2(0.6, 0.1), Vector2(0.5, 0.22),
				Vector2(0.4, 0.1), Vector2(0.3, 0.1)], tint, w)
		RIFLE:
			_line([Vector2(0.04, 0.42), Vector2(0.96, 0.42)], tint, w * 1.6)
			_line([Vector2(0.04, 0.42), Vector2(0.04, 0.62), Vector2(0.22, 0.62), Vector2(0.3, 0.46)], tint, w)
			_line([Vector2(0.44, 0.46), Vector2(0.4, 0.78)], tint, w * 1.4)
			_line([Vector2(0.56, 0.46), Vector2(0.62, 0.72)], tint, w * 1.4)
		FILE:
			_line([Vector2(0.2, 0.06), Vector2(0.62, 0.06), Vector2(0.82, 0.26), Vector2(0.82, 0.94),
				Vector2(0.2, 0.94), Vector2(0.2, 0.06)], tint, w)
			_line([Vector2(0.62, 0.06), Vector2(0.62, 0.26), Vector2(0.82, 0.26)], tint, w)
			for y: float in [0.46, 0.62, 0.78]:
				_line([Vector2(0.32, y), Vector2(0.7, y)], tint, w)
