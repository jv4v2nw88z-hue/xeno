class_name UiBar
extends Control
## A segmented read-out bar (health, heat, boss): `value` 0..1 fills whole segments from the left,
## the last one partly; the empty part shows faintly. Colour: `fill_color`, set by the owner every
## frame it changes (palette-aware owners read UiTheme.color()). Look: data/ui.json "bar".

var value: float = 1.0:
	set(v):
		var clamped: float = clampf(v, 0.0, 1.0)
		if not is_equal_approx(clamped, value):
			value = clamped
			queue_redraw()
var fill_color: Color = Color.WHITE:
	set(c):
		if c != fill_color:
			fill_color = c
			queue_redraw()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED or what == NOTIFICATION_RESIZED:
		queue_redraw()


func _draw() -> void:
	var seg: float = UiTheme.num("bar.segment_px")
	var gap: float = UiTheme.num("bar.gap_px")
	var back := Color(fill_color, fill_color.a * UiTheme.num("bar.back_alpha"))
	var count: int = maxi(1, floori((size.x + gap) / (seg + gap)))
	var width: float = (size.x - gap * (count - 1)) / count
	var filled: float = value * count
	for i: int in count:
		var x: float = i * (width + gap)
		draw_rect(Rect2(x, 0.0, width, size.y), back)
		var part: float = clampf(filled - i, 0.0, 1.0)
		if part > 0.0:
			draw_rect(Rect2(x, 0.0, width * part, size.y), fill_color)
