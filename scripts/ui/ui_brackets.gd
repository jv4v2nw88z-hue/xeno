class_name UiBrackets
extends Control
## Sensor-style corner brackets over the Control it belongs to (UiTheme.add_brackets). Fills its
## parent, ignores the mouse, and recolours with the theme (data/ui.json colours, the active palette).
## Size: data/ui.json panel.bracket_px (arm length) and panel.bracket_width_px.

## A data/ui.json colour key.
@export var color_key: String = "border_bright"
## Arm length and line width in pixels; 0 takes data/ui.json panel.bracket_px / bracket_width_px.
@export var arm_px: float = 0.0
@export var width_px: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	# A PanelContainer moves this child inside its padding without a resize, so redraw on any move.
	item_rect_changed.connect(queue_redraw)
	var parent := get_parent() as Control
	if parent != null:
		parent.resized.connect(queue_redraw)


func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED or what == NOTIFICATION_RESIZED:
		queue_redraw()


## The parent's whole rectangle in this control's space: a container (PanelContainer) fits its
## children inside its padding, but the brackets belong on its outer edge.
func _frame() -> Rect2:
	var parent := get_parent() as Control
	if parent == null:
		return Rect2(Vector2.ZERO, size)
	return Rect2(-position, parent.size)


func _draw() -> void:
	var arm: float = arm_px if arm_px > 0.0 else UiTheme.num("panel.bracket_px")
	var width: float = width_px if width_px > 0.0 else UiTheme.num("panel.bracket_width_px")
	var tint: Color = UiTheme.color(color_key)
	var r: Rect2 = _frame()
	var corners: Array[Vector2] = [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	var dirs: Array[Vector2] = [Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1), Vector2(1, -1)]
	for i: int in corners.size():
		var c: Vector2 = corners[i]
		var d: Vector2 = dirs[i]
		# Rectangles, not lines, so the arms stay crisp at any width.
		draw_rect(Rect2(c, Vector2(d.x * arm, d.y * width)).abs(), tint)
		draw_rect(Rect2(c, Vector2(d.x * width, d.y * arm)).abs(), tint)
