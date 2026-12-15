class_name RunSummary
extends CanvasLayer
## End-of-run screen (docs/02-core-loop.md: die -> the run ends -> back to the hub, keep data,
## lose the build). Shows summary_delay_s after Events.run_ended, over a dark backdrop: time,
## kills, pulses, pickups, damage, data salvaged and banked, the ending picked at the core (a cleared
## run, data/endings.json) and the heat level's data bonus (data/heat.json). Then "restart" (R / Back)
## returns to the hub (GameState.return_to_hub). Tuning: data/run.json.
## Look (UiTheme, layout in data/screens.json summary): the dim backdrop and a bracketed panel. A
## death is a DangerPanel with red brackets and SIGNAL LOST in display-size danger red; a cleared run
## the default panel with RUN CLEARED in the ok colour. Each line of summary_text() is its own label,
## styled by its place in the text (LINE_STYLES).

const RUN_FILE: String = "run"
const ENDINGS_FILE: String = "endings"
const SCREENS_KEY: String = "summary."
## Engine.time_scale floor when turning a frame's delta back into real time.
const MIN_TIME_SCALE: float = 0.01
## The theme variation of each line of summary_text(), by its index there (keep in step with it).
## An empty line at a SEPARATOR_LINES index is a blank strip; any other empty line is left out.
## BUILD_LINE (build lost / all acts cleared) is danger red on a death and ok on a cleared run.
const LINE_STYLES: Array[StringName] = [UiTheme.HEADER_LABEL, UiTheme.BODY_LABEL, UiTheme.BODY_LABEL,
	&"", UiTheme.OK_LABEL, UiTheme.DIM_LABEL, UiTheme.BODY_LABEL, UiTheme.DANGER_LABEL,
	UiTheme.ACCENT_LABEL, UiTheme.ACCENT_LABEL, &"", UiTheme.DIM_LABEL]
const SEPARATOR_LINES: Array[int] = [3, 10]
const DATA_LINE: int = 4
const BUILD_LINE: int = 7
const TITLE_DEAD: String = "SIGNAL LOST"
const TITLE_CLEARED: String = "RUN CLEARED"

var shown: bool = false

var _panel: Control
var _plate: PanelContainer
var _brackets: UiBrackets
var _title: Label
var _body: VBoxContainer
var _body_text: String = ""
var _show_in: float = -1.0


func _ready() -> void:
	UiTheme.ensure()
	_build()
	Events.run_ended.connect(_on_run_ended)


func _process(delta: float) -> void:
	if _show_in < 0.0:
		return
	# Real time: the slow-motion death camera must not stretch the wait.
	_show_in -= delta / maxf(Engine.time_scale, MIN_TIME_SCALE)
	if _show_in <= 0.0:
		_show_in = -1.0
		shown = true
		_panel.visible = true
		EndScreenKit.fade_in(_panel)
		# The summary replaces the player's HUD (its own SIGNAL LOST would show through).
		var player := get_tree().get_first_node_in_group(Player.GROUP)
		if player != null and player.has_node(^"Hud"):
			(player.get_node(^"Hud") as CanvasLayer).visible = false


func _unhandled_input(event: InputEvent) -> void:
	if shown and event.is_action_pressed(&"restart"):
		get_viewport().set_input_as_handled()
		GameState.return_to_hub()


func body_text() -> String:
	return _body_text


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
	var cleared: bool = summary.get("cleared", false)
	_body_text = summary_text(summary)
	_show_lines(_body_text, cleared)
	_title.text = TITLE_CLEARED if cleared else TITLE_DEAD
	_title.theme_type_variation = UiTheme.OK_LABEL if cleared else UiTheme.DANGER_LABEL
	_plate.theme_type_variation = &"" if cleared else UiTheme.DANGER_PANEL
	_brackets.color_key = "border_bright" if cleared else "danger"
	_brackets.queue_redraw()
	_show_in = Data.num(RUN_FILE, "summary_delay_s")


## One label per line of `text` (summary_text()), styled by LINE_STYLES.
func _show_lines(text: String, cleared: bool) -> void:
	for child: Node in _body.get_children():
		_body.remove_child(child)
		child.queue_free()
	var lines: PackedStringArray = text.split("\n")
	for i: int in lines.size():
		if lines[i].is_empty():
			if SEPARATOR_LINES.has(i):
				_body.add_child(EndScreenKit.spacer(EndScreenKit.num(SCREENS_KEY + "blank_px")))
			continue
		var style: StringName = LINE_STYLES[i] if i < LINE_STYLES.size() else UiTheme.BODY_LABEL
		if i == BUILD_LINE and cleared:
			style = UiTheme.OK_LABEL
		var line: Label = EndScreenKit.text_label(lines[i], style)
		if i == DATA_LINE:
			EndScreenKit.enlarge(line, "header", false)
		_body.add_child(line)


func _build() -> void:
	_panel = EndScreenKit.full_screen("Screen", UiTheme.DANGER_PANEL,
		EndScreenKit.num(SCREENS_KEY + "panel_width_px"), EndScreenKit.integer(SCREENS_KEY + "row_gap_px"))
	_panel.visible = false
	add_child(_panel)
	_plate = EndScreenKit.panel_of(_panel)
	_brackets = _plate.get_node(^"Brackets") as UiBrackets
	_brackets.color_key = "danger"
	var column: VBoxContainer = EndScreenKit.column_of(_panel)
	_title = EndScreenKit.text_label(TITLE_DEAD, UiTheme.DANGER_LABEL)
	_title.name = "Title"
	EndScreenKit.enlarge(_title, "display", true)
	column.add_child(_title)
	var rule := HSeparator.new()
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(rule)
	_body = EndScreenKit.column_box(EndScreenKit.integer(SCREENS_KEY + "row_gap_px"))
	_body.name = "Summary"
	column.add_child(_body)
