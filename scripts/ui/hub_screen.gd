class_name HubScreen
extends Control
## The hub (prototype placeholder for docs/06-progression.md "Between runs"): what carries over
## between runs (runs, best time, Drifters killed, salvaged data) and the key to start a new run.
## The base rooms, perks and story that salvaged data buys are not built yet.
## "interact" (E / A) or Enter starts a run (GameState.start_run); "pause" (Esc) quits.
## Left / right (A / D, stick, arrows) picks the character: every entry in data/characters.json
## that is unlocked (CharacterUnlocks; all of them while "_unlock_all_for_playtest" is true).
## Up / down (W / S, stick, arrows) picks the heat level for the next run (HeatRules,
## data/heat.json): the "Heat" label shows its name and modifiers. agent/endings-heat added only this
## hook (select_heat, heat_text, the Heat label); the hub rework can move it anywhere.

const TITLE_SIZE: int = 64
const FONT_SIZE: int = 24
const TEXT_COLOR: Color = Color(0.55, 1.0, 0.65, 1.0)
const CHARACTERS_FILE: String = "characters"
const NAME_KEY: String = "display_name"

var _stats: Label
var _character: Label
var _heat: Label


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
	_character = _make_label(character_text(), FONT_SIZE)
	_character.name = "Character"
	column.add_child(_character)
	_heat = _make_label(heat_text(), FONT_SIZE)
	_heat.name = "Heat"
	column.add_child(_heat)
	column.add_child(_make_label("\n< / >: character      Up / down: heat      E / A / Enter: start a run      Esc: quit", FONT_SIZE))


func stats_text() -> String:
	var meta: Dictionary = GameState.meta
	return "\n".join([
		"",
		"RUNS %d   BEST TIME %s   DRIFTERS KILLED %d" % [meta["runs"], GameState.format_time(meta["best_time_s"]), meta["total_kills"]],
		"SALVAGED DATA %d" % meta["data_banked"],
		"(workshop, med bay and comms are not built yet)",
	])


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"move_left") or event.is_action_pressed(&"ui_left"):
		get_viewport().set_input_as_handled()
		select_character(-1)
	elif event.is_action_pressed(&"move_right") or event.is_action_pressed(&"ui_right"):
		get_viewport().set_input_as_handled()
		select_character(1)
	elif event.is_action_pressed(&"move_up") or event.is_action_pressed(&"ui_up"):
		get_viewport().set_input_as_handled()
		select_heat(1)
	elif event.is_action_pressed(&"move_down") or event.is_action_pressed(&"ui_down"):
		get_viewport().set_input_as_handled()
		select_heat(-1)
	elif event.is_action_pressed(&"interact") or event.is_action_pressed(&"ui_accept"):
		get_viewport().set_input_as_handled()
		GameState.start_run()
	elif event.is_action_pressed(&"pause"):
		get_tree().quit()


## Moves the character choice step entries along data/characters.json, wrapping round, and
## stores it in GameState.selected_character. Returns the new choice.
func select_character(step: int) -> String:
	var ids: PackedStringArray = Data.entries(CHARACTERS_FILE)
	if ids.is_empty():
		push_error("HubScreen: data/characters.json has no characters")
		return GameState.selected_character
	var index: int = maxi(ids.find(GameState.selected_character), 0)
	# Step past locked characters; the starting one is always unlocked, so this ends.
	for _i: int in ids.size():
		index = posmod(index + step, ids.size())
		if CharacterUnlocks.is_unlocked(ids[index]) or step == 0:
			break
	GameState.selected_character = ids[index]
	if _character != null:
		_character.text = character_text()
	return GameState.selected_character


## Moves the heat level for the next run by `step` (clamped, HeatRules). Returns the new level.
func select_heat(step: int) -> int:
	var level: int = HeatRules.step(step)
	if _heat != null:
		_heat.text = heat_text()
	return level


func heat_text() -> String:
	var lines := PackedStringArray(["\nHEAT  < %s >" % HeatRules.display_name()])
	var mods: PackedStringArray = HeatRules.describe()
	if not mods.is_empty():
		lines.append_array(mods)
		lines.append("SALVAGED DATA x%.2f" % HeatRules.data_mult())
	return "\n".join(lines)


func character_text() -> String:
	var id: String = GameState.selected_character
	var shown: String = id
	if Data.has_value(CHARACTERS_FILE, id + "." + NAME_KEY):
		shown = Data.text(CHARACTERS_FILE, id + "." + NAME_KEY)
	return "\nCHARACTER  < %s >" % shown


func _make_label(text: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_color_override(&"font_color", TEXT_COLOR)
	label.add_theme_font_size_override(&"font_size", font_size)
	return label
