class_name UiScanlines
extends Control
## Faint horizontal scan lines that drift down slowly, over full-screen menus (UiTheme.backdrop).
## One draw call per line, redrawn only while visible. Tuning: data/ui.json scanlines, colour
## "scanline".

var _offset: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	var spacing: float = UiTheme.num("scanlines.spacing_px")
	_offset = fposmod(_offset + UiTheme.num("scanlines.drift_px_s") * delta, spacing)
	queue_redraw()


func _draw() -> void:
	var spacing: float = UiTheme.num("scanlines.spacing_px")
	if spacing <= 0.0:
		return
	var tint: Color = UiTheme.color("scanline")
	var y: float = _offset
	while y < size.y:
		draw_rect(Rect2(0.0, y, size.x, 1.0), tint)
		y += spacing
