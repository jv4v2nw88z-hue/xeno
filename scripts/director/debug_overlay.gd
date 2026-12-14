class_name EnemyDebugOverlay
extends CanvasLayer
## F3 debug overlay (input action "debug_overlay"): the director's threat meter, phase and time to
## the next spawn in the top-left corner, and over each enemy (disguised Mimics too) its name,
## state and health, with a line to where it is heading. Off by default. The Director adds one as a
## child; it also works without a director (enemy lines only).
## Tuning: data/enemies.json "director.debug_overlay".

const ACTION: StringName = &"debug_overlay"
const DATA_FILE: String = "enemies"
const KEY: String = "director.debug_overlay."
const METER_FULL: String = "#"
const METER_EMPTY: String = "."
## States in which an enemy is heading somewhere, so the overlay draws its target line.
const MOVING_STATES: Array = [Enemy.State.INVESTIGATING, Enemy.State.CHASING, Enemy.State.LUNGING, Enemy.State.CHARGING]

var shown: bool = false

var _canvas: Control
var _font_size: int
var _color: Color
var _line_color: Color
var _margin: float
var _line_height: float
var _label_height: float
var _meter_cells: int


func _ready() -> void:
	layer = Data.integer(DATA_FILE, KEY + "canvas_layer")
	_font_size = Data.integer(DATA_FILE, KEY + "font_size")
	_color = Data.color(DATA_FILE, KEY + "color")
	_line_color = Data.color(DATA_FILE, KEY + "target_line_color")
	_margin = Data.num(DATA_FILE, KEY + "margin_px")
	_line_height = Data.num(DATA_FILE, KEY + "line_height_px")
	_label_height = Data.num(DATA_FILE, KEY + "label_height_m")
	_meter_cells = Data.integer(DATA_FILE, KEY + "meter_cells")
	_canvas = Control.new()
	_canvas.name = "Canvas"
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.draw.connect(_draw_overlay)
	add_child(_canvas)
	set_shown(false)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(ACTION):
		set_shown(not shown)


func set_shown(enabled: bool) -> void:
	shown = enabled
	visible = enabled
	set_process(enabled)
	_canvas.queue_redraw()


func _process(_delta: float) -> void:
	_canvas.queue_redraw()


## The corner text: threat meter, phase, what spawns next, how many are alive.
func header_lines() -> PackedStringArray:
	var lines := PackedStringArray()
	var director := get_tree().get_first_node_in_group(Director.GROUP) as Director
	if director == null:
		lines.append("NO DIRECTOR")
	else:
		var cells: int = roundi(director.threat * _meter_cells)
		lines.append("THREAT %.2f [%s%s] %s" % [director.threat, METER_FULL.repeat(cells), METER_EMPTY.repeat(_meter_cells - cells), director.phase_name()])
		lines.append(director.spawn_status())
		lines.append("floor %.0f s, alive %d, surges %d" % [director.time_on_floor, director.alive_count(), director.surges])
	return lines


## The label over one enemy: name, state, health and where it is heading.
func enemy_line(enemy: Enemy) -> String:
	return "%s %s %.0f hp -> (%.1f, %.1f)" % [enemy.display_name, enemy.state_name(), enemy.health, enemy.target_position.x, enemy.target_position.z]


func enemies() -> Array[Enemy]:
	var out: Array[Enemy] = []
	for group: StringName in [Enemy.ENEMY_GROUP, Mimic.DISGUISED_GROUP]:
		for node: Node in get_tree().get_nodes_in_group(group):
			if node is Enemy and not (node as Enemy).dead:
				out.append(node as Enemy)
	return out


func _draw_overlay() -> void:
	if not shown:
		return
	var font: Font = ThemeDB.fallback_font
	var pos := Vector2(_margin, _margin + _line_height)
	for line: String in header_lines():
		_canvas.draw_string(font, pos, line, HORIZONTAL_ALIGNMENT_LEFT, -1.0, _font_size, _color)
		pos.y += _line_height
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return
	for enemy: Enemy in enemies():
		var head: Vector3 = enemy.global_position + Vector3.UP * _label_height
		if camera.is_position_behind(head):
			continue
		var at: Vector2 = camera.unproject_position(head)
		if enemy.state in MOVING_STATES and not camera.is_position_behind(enemy.target_position):
			_canvas.draw_line(camera.unproject_position(enemy.global_position), camera.unproject_position(enemy.target_position), _line_color)
		_canvas.draw_string(font, at, enemy_line(enemy), HORIZONTAL_ALIGNMENT_LEFT, -1.0, _font_size, _color)
