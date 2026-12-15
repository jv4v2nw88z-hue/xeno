class_name HubScreen
extends Control
## The hub (docs/06-progression.md "Between runs"): the sealed control room WARDEN-7 boots in.
## What carries over between runs (runs, best time, kills, salvaged data), a line that changes as
## runs go by, the character select, and three tabs:
##   BASE:  START RUN, then the base rooms (workshop, med bay, comms) bought with salvaged data.
##   PERKS: the chosen character's perk tree (about 8 nodes, two branches), bought with data.
##   LOGS:  story logs found in runs; the comms room decodes them, and shows a hint.
## Rules live in HubRules; costs, names and text in data/hub.json and data/story.json (placeholders).
## Keys: W / S (up / down) choose, E / Enter activates (start, build, buy, read), Tab / Shift+Tab
## changes tab, A / D (left / right) changes character, Space starts a run from any tab, Esc quits.
## A / D steps past locked characters (CharacterUnlocks; all open while "_unlock_all_for_playtest").
## The heat level for the next run (HeatRules, data/heat.json) is the HEAT row on BASE: E raises it,
## wrapping back to no heat after the top level; the "Heat" label shows its name and modifiers.
## A run saved between acts (the loadout screen, GameState.pause_run) puts RESUME RUN first on BASE.
## START RUN (or Space) over a saved run asks once more first, since a new run drops it (and its
## data). Text: data/loadout.json "hub" (PLACEHOLDER).

enum Tab { BASE, PERKS, LOGS }

const HUB_FILE: String = "hub"
const UI_KEY: String = "ui."
const CHARACTERS_FILE: String = "characters"
const NAME_KEY: String = "display_name"
const TAB_NAMES: PackedStringArray = ["BASE", "PERKS", "LOGS"]
const KIND_RESUME: String = "resume"
const KIND_START: String = "start"
const LOADOUT_FILE: String = "loadout"
const LOADOUT_HUB_KEY: String = "hub."
const KIND_HEAT: String = "heat"
const KIND_ROOM: String = "room"
const KIND_PERK: String = "perk"
const KIND_LOG: String = "log"
const CURSOR: String = "> "
const NO_CURSOR: String = "  "

var current_tab: Tab = Tab.BASE
var cursor: int = 0
## The answer to the last activation ("BUILT COMMS", "NEED 12 MORE DATA"), shown under the details.
var last_message: String = ""
## True once START RUN was pressed over a saved run; the next press abandons it.
var confirm_new_run: bool = false

var _stats: Label
var _line: Label
var _character: Label
var _heat: Label
var _tabs: Label
var _list: VBoxContainer
var _detail: Label
var _message: Label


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
	var font: int = Data.integer(HUB_FILE, UI_KEY + "font_size")
	var small: int = Data.integer(HUB_FILE, UI_KEY + "small_font_size")
	column.add_child(_make_label("XENO", Data.integer(HUB_FILE, UI_KEY + "title_size")))
	column.add_child(_make_label("HUB", font))
	_line = _make_label("", small, "dim_color")
	_line.name = "Line"
	column.add_child(_line)
	_stats = _make_label("", font)
	_stats.name = "Stats"
	column.add_child(_stats)
	_character = _make_label("", font)
	_character.name = "Character"
	column.add_child(_character)
	_heat = _make_label(heat_text(), small)
	_heat.name = "Heat"
	column.add_child(_heat)
	_tabs = _make_label("", font)
	_tabs.name = "Tabs"
	column.add_child(_tabs)
	_list = VBoxContainer.new()
	_list.name = "List"
	column.add_child(_list)
	_detail = _make_label("", small, "dim_color")
	_detail.name = "Detail"
	_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail.custom_minimum_size.x = Data.num(HUB_FILE, UI_KEY + "detail_width_px")
	_detail.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(_detail)
	_message = _make_label("", small, "cursor_color")
	_message.name = "Message"
	column.add_child(_message)
	column.add_child(_make_label(
		"\nW / S: choose   E / Enter: start, build, buy, read   Tab: next tab   A / D: character   Space: start a run   Esc: quit",
		small, "dim_color"))
	refresh()


func stats_text() -> String:
	var meta: Dictionary = GameState.meta
	return "\n".join([
		"",
		"RUNS %d   BEST TIME %s   KILLS %d" % [meta["runs"], GameState.format_time(meta["best_time_s"]), meta["total_kills"]],
		"SALVAGED DATA %d" % meta["data_banked"],
	])


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"move_left") or event.is_action_pressed(&"ui_left"):
		_handled()
		select_character(-1)
	elif event.is_action_pressed(&"move_right") or event.is_action_pressed(&"ui_right"):
		_handled()
		select_character(1)
	elif event.is_action_pressed(&"move_up") or event.is_action_pressed(&"ui_up"):
		_handled()
		move_cursor(-1)
	elif event.is_action_pressed(&"move_down") or event.is_action_pressed(&"ui_down"):
		_handled()
		move_cursor(1)
	elif event.is_action_pressed(&"ui_focus_prev"):
		_handled()
		next_tab(-1)
	elif event.is_action_pressed(&"toggle_sweep") or event.is_action_pressed(&"ui_focus_next"):
		_handled()
		next_tab(1)
	elif event.is_action_pressed(&"pulse"):
		_handled()
		start_new_run()
	elif event.is_action_pressed(&"interact") or event.is_action_pressed(&"ui_accept"):
		_handled()
		activate()
	elif event.is_action_pressed(&"pause"):
		get_tree().quit()


func _handled() -> void:
	if is_inside_tree():
		get_viewport().set_input_as_handled()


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
	if current_tab == Tab.PERKS:
		cursor = 0
	refresh()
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


## START RUN: a new run. Over a saved run, the first press only warns (returns false); the second
## drops the saved run and starts.
func start_new_run() -> bool:
	if GameState.has_saved_run() and not confirm_new_run:
		confirm_new_run = true
		last_message = _hub_text("abandon_warning")
		refresh()
		return false
	confirm_new_run = false
	GameState.discard_saved_run()
	GameState.start_run()
	return true


## RESUME RUN: picks up the saved run (its character and heat level come with it).
func resume_run() -> bool:
	if GameState.resume_run():
		return true
	last_message = _hub_text("resume_failed")
	refresh()
	return false


func select_tab(tab: Tab) -> void:
	current_tab = tab
	cursor = 0
	last_message = ""
	confirm_new_run = false
	refresh()


func next_tab(step: int) -> void:
	select_tab(posmod(int(current_tab) + step, TAB_NAMES.size()) as Tab)


func move_cursor(step: int) -> void:
	var count: int = items().size()
	cursor = 0 if count == 0 else posmod(cursor + step, count)
	last_message = ""
	confirm_new_run = false
	refresh()


## The rows of the current tab: {kind, id}.
func items() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	match current_tab:
		Tab.BASE:
			if GameState.has_saved_run():
				out.append({"kind": KIND_RESUME, "id": ""})
			out.append({"kind": KIND_START, "id": ""})
			out.append({"kind": KIND_HEAT, "id": ""})
			for id: String in HubRules.room_ids():
				out.append({"kind": KIND_ROOM, "id": id})
		Tab.PERKS:
			for entry: Dictionary in HubRules.perks(GameState.selected_character):
				out.append({"kind": KIND_PERK, "id": String(entry["id"])})
		Tab.LOGS:
			for id: Variant in GameState.meta[HubRules.LOGS_FOUND_KEY]:
				out.append({"kind": KIND_LOG, "id": String(id)})
	return out


func selected() -> Dictionary:
	var rows: Array[Dictionary] = items()
	return {} if rows.is_empty() else rows[clampi(cursor, 0, rows.size() - 1)]


## E / Enter on the selected row: start a run, build a room, buy a perk or read a log.
## Returns true if something happened (a purchase, a read, a run start).
func activate() -> bool:
	var row: Dictionary = selected()
	if row.is_empty():
		return false
	var meta: Dictionary = GameState.meta
	var id: String = row["id"]
	var done: bool = false
	match String(row["kind"]):
		KIND_RESUME:
			return resume_run()
		KIND_START:
			return start_new_run()
		KIND_HEAT:
			select_heat(1 if HeatRules.level() < HeatRules.max_level() else -HeatRules.max_level())
			last_message = "HEAT SET: %s" % HeatRules.display_name()
			done = true
		KIND_ROOM:
			var cost: int = int(HubRules.room(id)["cost"])
			if HubRules.owns_room(meta, id):
				last_message = "%s IS BUILT" % _room_name(id).to_upper()
			elif GameState.buy_room(id):
				last_message = "BUILT %s (-%d DATA)" % [_room_name(id).to_upper(), cost]
				done = true
			else:
				last_message = "NEED %d MORE DATA" % (cost - int(meta["data_banked"]))
		KIND_PERK:
			var character: String = GameState.selected_character
			var entry: Dictionary = HubRules.perk(character, id)
			if HubRules.owns_perk(meta, character, id):
				last_message = "%s IS OWNED" % String(entry["name"]).to_upper()
			elif not HubRules.perk_reachable(meta, character, id):
				last_message = "NEEDS %s FIRST" % String(HubRules.perk(character, entry["requires"])["name"]).to_upper()
			elif GameState.buy_perk(character, id):
				last_message = "BOUGHT %s (-%d DATA)" % [String(entry["name"]).to_upper(), int(entry["cost"])]
				done = true
			else:
				last_message = "NEED %d MORE DATA" % (int(entry["cost"]) - int(meta["data_banked"]))
		KIND_LOG:
			done = GameState.read_log(id)
			last_message = "" if done else "ENCRYPTED: BUILD COMMS TO DECODE IT"
	refresh()
	return done


func detail_text() -> String:
	var row: Dictionary = selected()
	var meta: Dictionary = GameState.meta
	match current_tab:
		Tab.BASE:
			var locked: PackedStringArray = HubRules.locked_mods(meta)
			var pool: String = "ALL UPGRADES UNLOCKED" if locked.is_empty() else "LOCKED UPGRADES: " + ", ".join(locked).to_upper().replace("_", " ")
			if not row.is_empty() and row["kind"] == KIND_RESUME:
				return _resume_detail()
			if not row.is_empty() and row["kind"] == KIND_HEAT:
				return "E / Enter: raise the heat for the next run (harder, more salvaged data); after the top level it goes back to none."
			if row.is_empty() or row["kind"] == KIND_START:
				return "Start a run as the character above. Salvaged data comes from kills, objectives and floors.\n" + pool
			return String(HubRules.room(row["id"])["description"]) + "\n" + pool
		Tab.PERKS:
			if row.is_empty():
				return "This character has no perks yet."
			return String(HubRules.perk(GameState.selected_character, row["id"])["description"])
		Tab.LOGS:
			var hidden: int = HubRules.logs().size() - (meta[HubRules.LOGS_FOUND_KEY] as Array).size()
			var more: String = "\n%d MORE LOGS ARE OUT THERE." % hidden if hidden > 0 else ""
			if not HubRules.has_comms(meta):
				return "Build the comms room (BASE) to decode logs and get hints." + more
			var hint: String = "HINT: " + HubRules.hint(meta)
			if row.is_empty():
				return hint + more
			var entry: Dictionary = HubRules.story_log(row["id"])
			var body: String = "%s: %s" % [entry["speaker"], entry["text"]] if HubRules.is_log_read(meta, row["id"]) \
				else "E / Enter: decode and read."
			return body + "\n" + hint + more
	return ""


func refresh() -> void:
	if _stats == null:
		return
	_stats.text = stats_text()
	_line.text = HubRules.hub_line(GameState.meta)
	_character.text = character_text()
	_heat.text = heat_text()
	var tabs := PackedStringArray()
	for i: int in TAB_NAMES.size():
		tabs.append("[ %s ]" % TAB_NAMES[i] if i == int(current_tab) else "  %s  " % TAB_NAMES[i])
	_tabs.text = "\n" + "   ".join(tabs)
	for child: Node in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	var rows: Array[Dictionary] = items()
	cursor = clampi(cursor, 0, maxi(rows.size() - 1, 0))
	if rows.is_empty():
		_list.add_child(_make_label("(nothing here yet)", Data.integer(HUB_FILE, UI_KEY + "font_size"), "dim_color"))
	for i: int in rows.size():
		var row: Dictionary = rows[i]
		var label := _make_label((CURSOR if i == cursor else NO_CURSOR) + row_text(row),
			Data.integer(HUB_FILE, UI_KEY + "font_size"), _row_color(row, i == cursor))
		_list.add_child(label)
	_detail.text = detail_text()
	_message.text = last_message


func row_text(row: Dictionary) -> String:
	var meta: Dictionary = GameState.meta
	var id: String = row["id"]
	match String(row["kind"]):
		KIND_RESUME:
			var save: Dictionary = GameState.saved_run()
			return _hub_text("resume") % [int(save.get(RunSave.KEY_ACT, 0)), _character_name(str(save.get(RunSave.KEY_CHARACTER, ""))).to_upper()]
		KIND_START:
			return "START RUN"
		KIND_HEAT:
			return "HEAT         %s" % HeatRules.display_name().to_upper()
		KIND_ROOM:
			var state: String = "BUILT" if HubRules.owns_room(meta, id) else "%d DATA" % int(HubRules.room(id)["cost"])
			return "%-12s %s" % [_room_name(id).to_upper(), state]
		KIND_PERK:
			var character: String = GameState.selected_character
			var entry: Dictionary = HubRules.perk(character, id)
			var state: String = "%d DATA" % int(entry["cost"])
			if HubRules.owns_perk(meta, character, id):
				state = "OWNED"
			elif not HubRules.perk_reachable(meta, character, id):
				state = "LOCKED"
			var indent: String = "   " if not String(entry["requires"]).is_empty() else ""
			return "%s%-22s %s" % [indent, String(entry["name"]).to_upper(), state]
		KIND_LOG:
			if not HubRules.has_comms(meta):
				return "ENCRYPTED LOG"
			var unread: String = "" if HubRules.is_log_read(meta, id) else "  (NEW)"
			return String(HubRules.story_log(id)["title"]) + unread
	return id


func _row_color(row: Dictionary, chosen: bool) -> String:
	if chosen:
		return "cursor_color"
	if String(row["kind"]) == KIND_RESUME:
		return "cursor_color"
	var meta: Dictionary = GameState.meta
	match String(row["kind"]):
		KIND_ROOM:
			return "dim_color" if HubRules.owns_room(meta, row["id"]) else "text_color"
		KIND_PERK:
			if HubRules.owns_perk(meta, GameState.selected_character, row["id"]):
				return "dim_color"
			if not HubRules.perk_reachable(meta, GameState.selected_character, row["id"]):
				return "locked_color"
	return "text_color"


func _resume_detail() -> String:
	var save: Dictionary = GameState.saved_run()
	var act: int = int(save.get(RunSave.KEY_ACT, 0))
	var stats: Dictionary = save.get(RunSave.KEY_STATS, {})
	return _hub_text("resume_detail") % [_character_name(str(save.get(RunSave.KEY_CHARACTER, ""))),
		act, ActRules.display_name(act), HeatRules.display_name(int(save.get(RunSave.KEY_HEAT_LEVEL, 0))),
		int(stats.get("data", 0))]


func _character_name(id: String) -> String:
	if Data.has_value(CHARACTERS_FILE, id + "." + NAME_KEY):
		return Data.text(CHARACTERS_FILE, id + "." + NAME_KEY)
	return id


func _hub_text(key: String) -> String:
	return Data.text(LOADOUT_FILE, LOADOUT_HUB_KEY + key)


func _room_name(id: String) -> String:
	return String(HubRules.room(id)["name"])


func _make_label(text: String, font_size: int, color_key: String = "text_color") -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_color_override(&"font_color", Data.color(HUB_FILE, UI_KEY + color_key))
	label.add_theme_font_size_override(&"font_size", font_size)
	return label
