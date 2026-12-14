class_name HubScreen
extends Control
## The hub (prototype placeholder for docs/06-progression.md "Between runs"): what carries over
## between runs (runs, best time, Drifters killed, salvaged data) and the key to start a new run.
## The base rooms, perks and story that salvaged data buys are not built yet.
## "interact" (E / A) or Enter starts a run (GameState.start_run); "pause" (Esc) quits.

const TITLE_SIZE: int = 64
const FONT_SIZE: int = 24
const TEXT_COLOR: Color = Color(0.55, 1.0, 0.65, 1.0)

var _stats: Label


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	GameState.load_meta()
	var back := ColorRect.new()
	back.color = Color.BLACK
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(back)
	var column := VBoxContainer.new()
	column.set_anchors_preset(Control.PRESET_FULL_RECT)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(column)
	column.add_child(_make_label("XENO", TITLE_SIZE))
	column.add_child(_make_label("HUB", FONT_SIZE))
	_stats = _make_label(stats_text(), FONT_SIZE)
	_stats.name = "Stats"
	column.add_child(_stats)
	column.add_child(_make_label("\nE / A / Enter: start a run      Esc: quit", FONT_SIZE))


func stats_text() -> String:
	var meta: Dictionary = GameState.meta
	return "\n".join([
		"",
		"RUNS %d   BEST TIME %s   DRIFTERS KILLED %d" % [meta["runs"], GameState.format_time(meta["best_time_s"]), meta["total_kills"]],
		"SALVAGED DATA %d" % meta["data_banked"],
		"(workshop, med bay and comms are not built yet)",
	])


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"interact") or event.is_action_pressed(&"ui_accept"):
		get_viewport().set_input_as_handled()
		GameState.start_run()
	elif event.is_action_pressed(&"pause"):
		get_tree().quit()


func _make_label(text: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_color_override(&"font_color", TEXT_COLOR)
	label.add_theme_font_size_override(&"font_size", font_size)
	return label
