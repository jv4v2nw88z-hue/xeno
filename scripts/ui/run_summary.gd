class_name RunSummary
extends CanvasLayer
## End-of-run screen (docs/02-core-loop.md: die -> the run ends -> back to the hub, keep data,
## lose the build). Shows summary_delay_s after Events.run_ended, over a dark backdrop: time,
## kills, pulses, pickups, damage, data salvaged and banked, the ending picked at the core (a cleared
## run, data/endings.json) and the heat level's data bonus (data/heat.json). Then "restart" (R / Back)
## returns to the hub (GameState.return_to_hub). Tuning: data/run.json.

const RUN_FILE: String = "run"
const ENDINGS_FILE: String = "endings"
const FONT_SIZE: int = 26
const TITLE_SIZE: int = 44
const BACKDROP: Color = Color(0.0, 0.0, 0.0, 0.82)
const TEXT_COLOR: Color = Color(0.55, 1.0, 0.65, 1.0)
const TITLE_COLOR: Color = Color(1.0, 0.35, 0.3, 1.0)
const CLEARED_COLOR: Color = Color(0.55, 1.0, 0.65, 1.0)
const TITLE_DEAD: String = "SIGNAL LOST"
const TITLE_CLEARED: String = "RUN CLEARED"

var shown: bool = false

var _panel: ColorRect
var _title: Label
var _body: Label
var _show_in: float = -1.0


func _ready() -> void:
	_build()
	Events.run_ended.connect(_on_run_ended)


func _process(delta: float) -> void:
	if _show_in < 0.0:
		return
	_show_in -= delta
	if _show_in <= 0.0:
		_show_in = -1.0
		shown = true
		_panel.visible = true
		# The summary replaces the player's HUD (its own SIGNAL LOST would show through).
		var player := get_tree().get_first_node_in_group(Player.GROUP)
		if player != null and player.has_node(^"Hud"):
			(player.get_node(^"Hud") as CanvasLayer).visible = false


func _unhandled_input(event: InputEvent) -> void:
	if shown and event.is_action_pressed(&"restart"):
		get_viewport().set_input_as_handled()
		GameState.return_to_hub()


func body_text() -> String:
	return _body.text


static func summary_text(summary: Dictionary) -> String:
	var cleared: bool = summary.get("cleared", false)
	return "\n".join([
		"RUN %d   TIME %s" % [summary["run"], GameState.format_time(summary["time_s"])],
		"FLOORS CLEARED %d   KILLS %d" % [int(summary.get("floors", 0)), summary["kills"]],
		"PULSES %d   PICKUPS %d   DAMAGE TAKEN %d" % [summary["pulses"], summary["pickups"], roundi(summary["damage_taken"])],
		"",
		"DATA SALVAGED +%d   (KEPT %d, NOW %d BANKED)" % [summary["data"], int(summary.get("data_kept", summary["data"])), summary["data_banked"]],
		sources_text(summary.get("data_sources", {})),
		"STORY LOGS FOUND %d (read them at the hub's comms)" % (summary.get("logs_found", []) as Array).size() if not (summary.get("logs_found", []) as Array).is_empty() else "",
		"ALL 4 ACTS CLEARED (Acts 2 to 4 and their bosses are placeholders)" if cleared
			else "BUILD LOST IN ACT %d: %s" % [ActRules.current_act, ActRules.display_name()],
		ending_line(summary),
		heat_line(summary),
		"",
		"R / Back: return to the hub",
	])


## "ENDING: SEALED IN THE DARK   +50 DATA", or "" without an ending.
static func ending_line(summary: Dictionary) -> String:
	var id: String = summary.get("ending", "")
	if id.is_empty():
		return ""
	return "ENDING: %s   +%d DATA" % [Data.text(ENDINGS_FILE, "endings.%s.display_name" % id), int(summary.get("ending_bonus", 0))]


## "HEAT 2 (placeholder)   +12 DATA", or "" at no heat.
static func heat_line(summary: Dictionary) -> String:
	var heat: int = summary.get("heat", 0)
	if heat <= 0:
		return ""
	return "%s   +%d DATA" % [HeatRules.display_name(heat), int(summary.get("heat_bonus", 0))]


## "KILLS 10  OBJECTIVES 15  FLOORS 20  ACT 0" (where the run's data came from).
static func sources_text(sources: Dictionary) -> String:
	var parts := PackedStringArray()
	for key: String in sources:
		parts.append("%s %d" % [key.to_upper(), int(sources[key])])
	return "  ".join(parts)


func _on_run_ended(summary: Dictionary) -> void:
	_body.text = summary_text(summary)
	var cleared: bool = summary.get("cleared", false)
	_title.text = TITLE_CLEARED if cleared else TITLE_DEAD
	_title.add_theme_color_override(&"font_color", CLEARED_COLOR if cleared else TITLE_COLOR)
	_show_in = Data.num(RUN_FILE, "summary_delay_s")


func _build() -> void:
	_panel = ColorRect.new()
	_panel.name = "Backdrop"
	_panel.color = BACKDROP
	_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.visible = false
	add_child(_panel)
	var column := VBoxContainer.new()
	column.set_anchors_preset(Control.PRESET_FULL_RECT)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(column)
	_title = _make_label(TITLE_SIZE, TITLE_COLOR)
	_title.text = TITLE_DEAD
	column.add_child(_title)
	_body = _make_label(FONT_SIZE, TEXT_COLOR)
	_body.name = "Summary"
	column.add_child(_body)


func _make_label(font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_color_override(&"font_color", color)
	label.add_theme_font_size_override(&"font_size", font_size)
	return label
