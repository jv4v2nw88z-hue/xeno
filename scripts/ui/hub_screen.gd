class_name HubScreen
extends Control
## The hub (docs/06-progression.md "Between runs"): the sealed control room WARDEN-7 boots in, laid
## out in three zones over the 3D lab (the hub redesign plan, docs/decisions.md):
##   Top bar (no frame): the XENO logo, the run stats (runs, best time, kills) and the salvaged DATA.
##   Left: one terminal panel (UiTerminalPanel) with four tabs, a list and the chosen row's details,
##     and under it the dock: the HEAT level for the next run, RESUME RUN (when a run is saved) and
##     START RUN, always on screen.
##   Under the pod: the character plate, < name >, with what they wear.
## Tabs:
##   BASE:     the base rooms (workshop, med bay, comms) bought with salvaged data.
##   UPGRADES: the chosen character's perk tree, then their small permanent percentage buffs.
##   LOCKER:   the chosen character's outfits, then skins for their weapon (ShopRules, data/shop.json).
##             E buys an outfit or skin and wears it, or wears one already owned; E raises a buff.
##   LOGS:     story logs found in runs; the comms room decodes them, and shows a hint.
## A turning preview (HubLookPreview) shows the character in the equipped outfit and skin.
## Rules live in HubRules, ShopRules and HeatRules; costs, names and text in data/*.json (placeholders).
## Keys (hub_* actions in project.godot): W / S or arrows choose, E / Enter activates (build, buy,
## wear, read), Tab / Shift+Tab (LB / RB) change tab, A / D or arrows (LT / RT) change character,
## Z / X (d-pad left / right) change the heat, Space (Start) starts a run, R (Y) resumes a saved run,
## Esc (B) goes back to the title. A / D steps past locked characters (CharacterUnlocks).
## START RUN over a saved run asks once more first, since a new run drops it (and its data). Text:
## data/loadout.json "hub" (PLACEHOLDER).

enum Tab { BASE, UPGRADES, LOCKER, LOGS }

const HUB_FILE: String = "hub"
const UI_KEY: String = "ui."
const CHARACTERS_FILE: String = "characters"
const NAME_KEY: String = "display_name"
const TAB_NAMES: PackedStringArray = ["BASE", "UPGRADES", "LOCKER", "LOGS"]
const KIND_RESUME: String = "resume"
const KIND_START: String = "start"
const LOADOUT_FILE: String = "loadout"
const LOADOUT_HUB_KEY: String = "hub."
const KIND_ROOM: String = "room"
const KIND_PERK: String = "perk"
const KIND_LOG: String = "log"
const KIND_OUTFIT: String = "outfit"
const KIND_SKIN: String = "skin"
const KIND_BUFF: String = "buff"
## The row kinds of each tab, in Tab order; a tab with two kinds shows each under a section name.
const TAB_KINDS: Array = [["room"], ["perk", "buff"], ["outfit", "skin"], ["log"]]
const SECTION_NAMES: Dictionary = {"perk": "PERKS", "buff": "BUFFS", "outfit": "OUTFITS", "skin": "WEAPON SKINS"}
const WEAPONS_FILE: String = "weapons"
## Tabs whose rows depend on the chosen character (the cursor goes back to the top on a change).
const CHARACTER_TABS: Array[Tab] = [Tab.UPGRADES, Tab.LOCKER]
const ARROW_PREV: String = "<"
const ARROW_NEXT: String = ">"
## Trigger axes act once per pull: below this they count as let go (a fraction of full travel).
const AXIS_PRESSED: float = 0.5

var current_tab: Tab = Tab.BASE
var cursor: int = 0
## The answer to the last activation ("BUILT COMMS", "NEED 12 MORE DATA"), shown under the details.
var last_message: String = ""
## True once START RUN was pressed over a saved run; the next press abandons it.
var confirm_new_run: bool = false

var _stats: Label
var _data: Label
var _line: Label
var _character: Label
var _heat: Label
var _tabs: HBoxContainer
var _actions: VBoxContainer
var _list: VBoxContainer
var _scroll: ScrollContainer
var _detail: Label
var _message: Label
var _look: Label
## The turning stand-in in the equipped outfit and skin.
var preview: HubLookPreview
var _refresh_queued: bool = false
## Trigger actions held down (so a held trigger acts once).
var _axis_held: Dictionary = {}


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	UiTheme.ensure()
	GameState.load_meta()
	# The derelict lab (3D, with the character in its pod) or the flat derelict room behind
	# everything, then scan lines.
	var in_lab: bool = Data.flag(HUB_FILE, UI_KEY + "lab_room")
	if in_lab:
		preview = HubLookPreview.new(true)
		preview.name = "LookPreview"
		preview.set_anchors_preset(Control.PRESET_FULL_RECT)
		preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(preview)
	else:
		var room := UiDerelictRoom.new()
		room.name = "Room"
		add_child(room)
	var lines := UiScanlines.new()
	lines.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(lines)
	_build_top_bar()
	_build_column()
	_build_plate()
	_build_hints()
	if not in_lab:
		# The character in a glowing glass capsule, on the right.
		preview = HubLookPreview.new()
		preview.name = "LookPreview"
		add_child(preview)
		move_child(preview, 1)
		var box: Vector2 = preview.custom_minimum_size
		preview.anchor_left = _ui("preview_center")
		preview.anchor_right = preview.anchor_left
		preview.anchor_top = 0.5
		preview.anchor_bottom = 0.5
		preview.offset_left = -box.x * 0.5
		preview.offset_right = box.x * 0.5
		preview.offset_top = -box.y * 0.5
		preview.offset_bottom = box.y * 0.5
	refresh()


func _ui(key: String) -> float:
	return Data.num(HUB_FILE, UI_KEY + key)


## The frameless top bar: logo left, run stats in the middle, DATA right.
func _build_top_bar() -> void:
	var margin: float = _ui("margin_px")
	var bar := HBoxContainer.new()
	bar.name = "TopBar"
	bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	bar.offset_left = margin
	bar.offset_right = -margin
	bar.offset_top = margin * 0.5
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bar)
	var logo := UiLogo.new(_ui("logo_width_px"))
	logo.name = "Logo"
	logo.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.add_child(logo)
	var middle := VBoxContainer.new()
	middle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	middle.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	middle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(middle)
	_stats = _make_label("", UiTheme.HEADER_LABEL)
	_stats.name = "Stats"
	middle.add_child(_stats)
	_line = _make_label("", UiTheme.DIM_LABEL)
	_line.name = "Line"
	_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_line.visible = Data.flag(HUB_FILE, UI_KEY + "show_line")
	middle.add_child(_line)
	_data = _make_label("", UiTheme.ACCENT_LABEL)
	_data.name = "Data"
	_data.add_theme_font_size_override(&"font_size", UiTheme.font_size("header"))
	_data.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.add_child(_data)


## The left column: the terminal panel (tabs, list, details) over the dock (HEAT, START RUN).
func _build_column() -> void:
	var column := VBoxContainer.new()
	column.name = "Column"
	column.anchor_bottom = 1.0
	column.offset_left = _ui("margin_px")
	column.offset_right = column.offset_left + _ui("column_width_px")
	column.offset_top = _ui("column_top_px")
	column.offset_bottom = -_ui("column_bottom_px")
	column.add_theme_constant_override(&"separation", int(_ui("gap_px")))
	add_child(column)

	var terminal := UiTerminalPanel.new()
	terminal.name = "Terminal"
	terminal.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(terminal)
	var body := VBoxContainer.new()
	terminal.add_child(body)
	_tabs = HBoxContainer.new()
	_tabs.name = "Tabs"
	for tab_name: String in TAB_NAMES:
		var tab := VBoxContainer.new()
		tab.name = tab_name
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var label := _make_label(tab_name, UiTheme.TITLE_LABEL)
		label.name = "Name"
		label.add_theme_font_size_override(&"font_size", int(_ui("tab_font_px")))
		tab.add_child(label)
		var bar := ColorRect.new()
		bar.name = "Bar"
		bar.custom_minimum_size.y = UiTerminalPanel.num("tab_bar_px")
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tab.add_child(bar)
		_tabs.add_child(tab)
	body.add_child(_tabs)
	body.add_child(HSeparator.new())
	_scroll = ScrollContainer.new()
	_scroll.name = "Scroll"
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(_scroll)
	_list = VBoxContainer.new()
	_list.name = "List"
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_list)
	body.add_child(HSeparator.new())
	_detail = _make_label("", UiTheme.BODY_LABEL)
	_detail.add_theme_color_override(&"font_color", UiTheme.color("text_dim"))
	_detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_detail.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_detail.name = "Detail"
	_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail.custom_minimum_size.y = _ui("detail_min_height_px")
	body.add_child(_detail)
	_message = _make_label("", UiTheme.ACCENT_LABEL)
	_message.name = "Message"
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(_message)

	# The dock: the heat for the next run, then RESUME RUN / START RUN, always on screen.
	var dock := UiTerminalPanel.new()
	dock.name = "Dock"
	column.add_child(dock)
	var dock_box := VBoxContainer.new()
	dock.add_child(dock_box)
	_heat = _make_label("", UiTheme.BODY_LABEL)
	_heat.name = "Heat"
	_heat.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	dock_box.add_child(_heat)
	_actions = VBoxContainer.new()
	_actions.name = "Actions"
	dock_box.add_child(_actions)


## The character plate under the pod: < name > and what they wear.
func _build_plate() -> void:
	var plate := UiTerminalPanel.new()
	plate.name = "CharacterPlate"
	var width: float = _ui("plate_width_px")
	plate.anchor_left = _ui("plate_center")
	plate.anchor_right = plate.anchor_left
	plate.anchor_top = 1.0
	plate.anchor_bottom = 1.0
	plate.offset_left = -width * 0.5
	plate.offset_right = width * 0.5
	plate.offset_bottom = -_ui("plate_bottom_px")
	plate.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(plate)
	var row := HBoxContainer.new()
	plate.add_child(row)
	var prev := _make_label(ARROW_PREV, UiTheme.TITLE_LABEL)
	prev.name = "PrevCharacter"
	row.add_child(prev)
	var who := VBoxContainer.new()
	who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(who)
	_character = _make_label("", UiTheme.TITLE_LABEL)
	_character.name = "Character"
	who.add_child(_character)
	_look = _make_label("", UiTheme.DIM_LABEL)
	_look.name = "Look"
	_look.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	who.add_child(_look)
	var next := _make_label(ARROW_NEXT, UiTheme.TITLE_LABEL)
	next.name = "NextCharacter"
	row.add_child(next)


## The key hints along the bottom edge, no frame.
func _build_hints() -> void:
	var hint_label := _make_label(hints_text(), UiTheme.DIM_LABEL)
	hint_label.name = "Hints"
	hint_label.add_theme_font_size_override(&"font_size", int(_ui("hint_font_px")))
	hint_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	hint_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	hint_label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	hint_label.offset_bottom = -_ui("hints_bottom_px")
	add_child(hint_label)


func hints_text() -> String:
	return "W / S: choose   E: buy, wear, read   Tab: tab   A / D: character   Z / X: heat   Space: start run   R: resume   Esc: title"


## The run stats on one line: "RUNS 3   BEST 12:40   KILLS 57".
func stats_text() -> String:
	var meta: Dictionary = GameState.meta
	return "RUNS %d   BEST %s   KILLS %d" % [meta["runs"], GameState.format_time(meta["best_time_s"]), meta["total_kills"]]


## The salvaged data to spend: "DATA 40".
func data_text() -> String:
	return "DATA %d" % int(GameState.meta["data_banked"])


func _unhandled_input(event: InputEvent) -> void:
	if _pressed(event, &"hub_tab_prev"):
		_handled()
		next_tab(-1)
	elif _pressed(event, &"hub_tab_next"):
		_handled()
		next_tab(1)
	elif _pressed(event, &"hub_start"):
		_handled()
		start_new_run()
	elif _pressed(event, &"hub_resume"):
		_handled()
		if GameState.has_saved_run():
			resume_run()
	elif _pressed(event, &"hub_heat_down"):
		_handled()
		select_heat(-1)
	elif _pressed(event, &"hub_heat_up"):
		_handled()
		select_heat(1)
	elif _pressed(event, &"hub_char_prev"):
		_handled()
		select_character(-1)
	elif _pressed(event, &"hub_char_next"):
		_handled()
		select_character(1)
	elif _pressed(event, &"move_up") or _pressed(event, &"ui_up"):
		_handled()
		move_cursor(-1)
	elif _pressed(event, &"move_down") or _pressed(event, &"ui_down"):
		_handled()
		move_cursor(1)
	elif _pressed(event, &"interact") or _pressed(event, &"ui_accept"):
		_handled()
		activate()
	elif _pressed(event, &"ui_cancel") or _pressed(event, &"pause"):
		_handled()
		GameState.return_to_title()


## True on the press of `action`; a stick or trigger counts once per push, not every motion event.
func _pressed(event: InputEvent, action: StringName) -> bool:
	if not event.is_action(action):
		return false
	if event is InputEventJoypadMotion:
		var down: bool = event.get_action_strength(action) >= AXIS_PRESSED
		var was: bool = _axis_held.get(action, false)
		_axis_held[action] = down
		return down and not was
	return event.is_action_pressed(action)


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
	if CHARACTER_TABS.has(current_tab):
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
	var lines := PackedStringArray(["HEAT  %s %s %s" % [ARROW_PREV, HeatRules.display_name(), ARROW_NEXT]])
	var mods: PackedStringArray = HeatRules.describe()
	if not mods.is_empty():
		lines.append_array(mods)
		lines.append("SALVAGED DATA x%.2f" % HeatRules.data_mult())
	return "\n".join(lines)


func character_text() -> String:
	return "CHARACTER  %s %s %s" % [ARROW_PREV, character_name(), ARROW_NEXT]


func character_name() -> String:
	var id: String = GameState.selected_character
	if Data.has_value(CHARACTERS_FILE, id + "." + NAME_KEY):
		return Data.text(CHARACTERS_FILE, id + "." + NAME_KEY)
	return id


## What the chosen character wears and has bought: "OUTFIT HAZARD ORANGE   ASSAULT RIFLE: CARBON"
## and their buffs.
func look_text() -> String:
	var meta: Dictionary = GameState.meta
	var character: String = GameState.selected_character
	var worn: Dictionary = ShopRules.look(meta, character)
	var parts := PackedStringArray()
	if not (worn["outfit"] as Dictionary).is_empty():
		parts.append("OUTFIT: %s" % String(worn["outfit"]["name"]).to_upper())
	if not (worn["skin"] as Dictionary).is_empty():
		parts.append("%s: %s" % [_weapon_name(ShopRules.weapon_of(character)), String(worn["skin"]["name"]).to_upper()])
	var lines := PackedStringArray(["     ".join(parts)])
	var buffs: PackedStringArray = ShopRules.describe_buffs(meta, character)
	if not buffs.is_empty():
		lines.append("   ".join(buffs))
	return "\n".join(lines)


func _weapon_name(weapon: String) -> String:
	var key: String = weapon + "." + NAME_KEY
	return Data.text(WEAPONS_FILE, key) if Data.has_value(WEAPONS_FILE, key) else weapon.to_upper()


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


## The RESUME RUN button's text: "RESUME ACT 2 AS WARDEN-7" (data/loadout.json hub.resume).
func resume_text() -> String:
	var save: Dictionary = GameState.saved_run()
	return _hub_text("resume") % [int(save.get(RunSave.KEY_ACT, 0)), _character_name(str(save.get(RunSave.KEY_CHARACTER, ""))).to_upper()]


func select_tab(tab: Tab) -> void:
	current_tab = tab
	cursor = 0
	last_message = ""
	confirm_new_run = false
	refresh()


func next_tab(step: int) -> void:
	select_tab(posmod(int(current_tab) + step, TAB_NAMES.size()) as Tab)


## Opens the tab that holds rows of `kind` (KIND_PERK, KIND_SKIN...) with the cursor on its first one.
func select_section(kind: String) -> void:
	for tab: int in TAB_KINDS.size():
		if (TAB_KINDS[tab] as Array).has(kind):
			select_tab(tab as Tab)
			break
	var rows: Array[Dictionary] = items()
	for i: int in rows.size():
		if rows[i]["kind"] == kind:
			cursor = i
			break
	refresh()


## The rows of `kind` in the current tab (a section).
func section_items(kind: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for row: Dictionary in items():
		if row["kind"] == kind:
			out.append(row)
	return out


func move_cursor(step: int) -> void:
	var count: int = items().size()
	cursor = 0 if count == 0 else posmod(cursor + step, count)
	last_message = ""
	confirm_new_run = false
	refresh()


## The rows of the current tab: {kind, id}, section by section.
func items() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var character: String = GameState.selected_character
	for kind: Variant in TAB_KINDS[int(current_tab)]:
		match String(kind):
			KIND_ROOM:
				for id: String in HubRules.room_ids():
					out.append({"kind": KIND_ROOM, "id": id})
			KIND_PERK:
				for entry: Dictionary in HubRules.perks(character):
					out.append({"kind": KIND_PERK, "id": String(entry["id"])})
			KIND_BUFF:
				for entry: Dictionary in ShopRules.buffs(character):
					out.append({"kind": KIND_BUFF, "id": String(entry["id"])})
			KIND_OUTFIT:
				for entry: Dictionary in ShopRules.outfits(character):
					out.append({"kind": KIND_OUTFIT, "id": String(entry["id"])})
			KIND_SKIN:
				for entry: Dictionary in ShopRules.skins(ShopRules.weapon_of(character)):
					out.append({"kind": KIND_SKIN, "id": String(entry["id"])})
			KIND_LOG:
				for id: Variant in GameState.meta[HubRules.LOGS_FOUND_KEY]:
					out.append({"kind": KIND_LOG, "id": String(id)})
	return out


func selected() -> Dictionary:
	var rows: Array[Dictionary] = items()
	return {} if rows.is_empty() else rows[clampi(cursor, 0, rows.size() - 1)]


## E / Enter on the selected row: build a room, buy a perk, buff, outfit or skin, or read a log.
## Returns true if something happened (a purchase, a read).
func activate() -> bool:
	var row: Dictionary = selected()
	if row.is_empty():
		return false
	var meta: Dictionary = GameState.meta
	var id: String = row["id"]
	var done: bool = false
	match String(row["kind"]):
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
		KIND_OUTFIT, KIND_SKIN:
			done = _activate_look(String(row["kind"]), id)
		KIND_BUFF:
			var character: String = GameState.selected_character
			var entry: Dictionary = ShopRules.buff(character, id)
			var cost: int = ShopRules.next_cost(meta, character, id)
			if cost < 0:
				last_message = "%s IS AT MAX LEVEL" % String(entry["name"]).to_upper()
			elif GameState.buy_buff(character, id):
				last_message = "%s (-%d DATA)" % [ShopRules.describe_buff(character, id, ShopRules.buff_level(meta, character, id)), cost]
				done = true
			else:
				last_message = "NEED %d MORE DATA" % (cost - int(meta["data_banked"]))
	refresh()
	return done


## E on an outfit or skin: wear it if owned, else buy it (and wear it).
func _activate_look(kind: String, id: String) -> bool:
	var meta: Dictionary = GameState.meta
	var character: String = GameState.selected_character
	var weapon: String = ShopRules.weapon_of(character)
	var outfit: bool = kind == KIND_OUTFIT
	var entry: Dictionary = ShopRules.outfit(character, id) if outfit else ShopRules.skin(weapon, id)
	var shown: String = String(entry["name"]).to_upper()
	var owned: bool = ShopRules.owns_outfit(meta, character, id) if outfit else ShopRules.owns_skin(meta, weapon, id)
	var worn: String = ShopRules.equipped_outfit(meta, character) if outfit else ShopRules.equipped_skin(meta, weapon)
	if owned:
		if worn == id:
			last_message = "%s IS EQUIPPED" % shown
			return false
		var _ok: bool = GameState.equip_outfit(character, id) if outfit else GameState.equip_skin(weapon, id)
		last_message = "EQUIPPED %s" % shown
		return true
	var bought: bool = GameState.buy_outfit(character, id) if outfit else GameState.buy_skin(weapon, id)
	if bought:
		last_message = "BOUGHT AND EQUIPPED %s (-%d DATA)" % [shown, int(entry["cost"])]
	else:
		last_message = "NEED %d MORE DATA" % (int(entry["cost"]) - int(meta["data_banked"]))
	return bought


## A room's description and, for a room that unlocks upgrades, which ones (the old locked strip).
func room_detail(id: String) -> String:
	var room: Dictionary = HubRules.room(id)
	var text: String = String(room["description"])
	var mods: Array = (room["effect"] as Dictionary).get("mods_unlocked", [])
	if mods.is_empty():
		return text
	var names := PackedStringArray()
	for mod: Variant in mods:
		names.append(String(mod).to_upper().replace("_", " "))
	var state: String = "UNLOCKED" if HubRules.owns_room(GameState.meta, id) else "UNLOCKS"
	return "%s\n%s: %s" % [text, state, ", ".join(names)]


func detail_text() -> String:
	var row: Dictionary = selected()
	var meta: Dictionary = GameState.meta
	var character: String = GameState.selected_character
	if row.is_empty():
		match current_tab:
			Tab.LOGS:
				return _logs_detail("")
			Tab.UPGRADES:
				return "This character has no upgrades yet."
			_:
				return "Nothing here yet."
	var id: String = row["id"]
	match String(row["kind"]):
		KIND_ROOM:
			return room_detail(id)
		KIND_PERK:
			return String(HubRules.perk(character, id)["description"])
		KIND_LOG:
			return _logs_detail(id)
		KIND_OUTFIT:
			return "Outfit for %s. %s\nE / Enter: buy and wear it, or wear it if you own it." % [character_name(),
				String(ShopRules.outfit(character, id)["description"])]
		KIND_SKIN:
			var weapon: String = ShopRules.weapon_of(character)
			return "Skin for the %s. %s\nE / Enter: buy and wear it, or wear it if you own it." % [_weapon_name(weapon),
				String(ShopRules.skin(weapon, id)["description"])]
		KIND_BUFF:
			var buff: Dictionary = ShopRules.buff(character, id)
			var level: int = ShopRules.buff_level(meta, character, id)
			var now: String = ShopRules.describe_buff(character, id, level) if level > 0 else "NOT BOUGHT YET"
			return "%s %s%% a level, up to %d levels. Kept for every run as %s.\nNOW: %s" % [String(buff["description"]),
				ShopRules.pct_text(float(buff["pct_per_level"])), int(buff["max_level"]), character_name(), now]
	return ""


## The LOGS details: the log's text once read, the comms hint, and how many logs are still out there.
func _logs_detail(id: String) -> String:
	var meta: Dictionary = GameState.meta
	var hidden: int = HubRules.logs().size() - (meta[HubRules.LOGS_FOUND_KEY] as Array).size()
	var more: String = "\n%d MORE LOGS ARE OUT THERE." % hidden if hidden > 0 else ""
	if not HubRules.has_comms(meta):
		return "Build the comms room (BASE) to decode logs and get hints." + more
	var hint: String = "HINT: " + HubRules.hint(meta)
	if id.is_empty():
		return hint + more
	var entry: Dictionary = HubRules.story_log(id)
	var body: String = "%s: %s" % [entry["speaker"], entry["text"]] if HubRules.is_log_read(meta, id) \
		else "E / Enter: decode and read."
	return body + "\n" + hint + more


func refresh() -> void:
	if _stats == null:
		return
	_stats.text = stats_text()
	_data.text = data_text()
	_line.text = HubRules.hub_line(GameState.meta)
	_character.text = character_name()
	_heat.text = heat_text()
	_look.text = look_text()
	if preview != null:
		preview.refresh()
	_refresh_tabs()
	_refresh_actions()
	_refresh_list()
	_detail.text = detail_text()
	_message.text = last_message
	_message.visible = not last_message.is_empty()


func _refresh_tabs() -> void:
	for i: int in _tabs.get_child_count():
		var tab: Node = _tabs.get_child(i)
		var chosen: bool = i == int(current_tab)
		var label := tab.get_node("Name") as Label
		label.add_theme_color_override(&"font_color", UiTheme.color("text_bright" if chosen else "text_dim"))
		var bar := tab.get_node("Bar") as ColorRect
		bar.color = UiTheme.color("border_bright") if chosen else Color(0, 0, 0, 0)


## RESUME RUN (when a run is saved) and START RUN, the one hazard-striped plate on screen.
func _refresh_actions() -> void:
	_clear(_actions)
	if GameState.has_saved_run():
		var resume: PanelContainer = UiTheme.panel(UiTheme.BANNER_PANEL, false)
		resume.name = "Resume"
		var box := VBoxContainer.new()
		box.add_child(_make_label("%s   [R]" % resume_text(), UiTheme.HEADER_LABEL))
		var detail := _make_label(_resume_detail(), UiTheme.DIM_LABEL)
		detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(detail)
		resume.add_child(box)
		_actions.add_child(resume)
	var start: PanelContainer = UiTheme.panel(UiTheme.HAZARD_LIT_PANEL, false)
	start.name = "Start"
	start.add_child(_make_label("START RUN", UiTheme.TITLE_LABEL))
	_actions.add_child(start)


func _refresh_list() -> void:
	_clear(_list)
	var rows: Array[Dictionary] = items()
	cursor = clampi(cursor, 0, maxi(rows.size() - 1, 0))
	if rows.is_empty():
		var empty := _make_label("(nothing here yet)", UiTheme.DIM_LABEL)
		empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		_list.add_child(empty)
	var sections: bool = (TAB_KINDS[int(current_tab)] as Array).size() > 1
	var last_kind: String = ""
	var chosen_row: Control = null
	for i: int in rows.size():
		var row: Dictionary = rows[i]
		var kind: String = row["kind"]
		if sections and kind != last_kind:
			var header := _make_label(String(SECTION_NAMES.get(kind, kind.to_upper())), UiTheme.DIM_LABEL)
			header.name = "Section" + kind.capitalize()
			header.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
			header.add_theme_color_override(&"font_color", UiTerminalPanel.tint("section_key"))
			if not last_kind.is_empty():
				header.custom_minimum_size.y = UiTerminalPanel.num("section_gap_px") + header.get_minimum_size().y
				header.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
			_list.add_child(header)
		last_kind = kind
		var chosen: bool = i == cursor
		var line := PanelContainer.new()
		line.name = "Row%d" % i
		line.add_theme_stylebox_override(&"panel", UiTerminalPanel.select_box() if chosen else UiTerminalPanel.row_box())
		var cells := HBoxContainer.new()
		line.add_child(cells)
		var parts: PackedStringArray = row_parts(row)
		var tint: Color = UiTerminalPanel.tint("select_text_key") if chosen else UiTheme.color(_row_color(row, false))
		for j: int in parts.size():
			var cell := _make_label(parts[j], UiTheme.BODY_LABEL)
			cell.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if j == 0 else HORIZONTAL_ALIGNMENT_RIGHT
			cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL if j == 0 else Control.SIZE_SHRINK_END
			cell.add_theme_color_override(&"font_color", tint)
			cells.add_child(cell)
		_list.add_child(line)
		if chosen:
			chosen_row = line
	if chosen_row != null and is_inside_tree():
		_scroll_to.call_deferred(chosen_row)


func _scroll_to(row: Control) -> void:
	if is_instance_valid(row) and row.is_inside_tree():
		_scroll.ensure_control_visible(row)


func _clear(holder: Node) -> void:
	for child: Node in holder.get_children():
		holder.remove_child(child)
		child.queue_free()


func _notification(what: int) -> void:
	# Deferred: the theme tells every Control at once while it rebuilds, and a refresh rebuilds panels.
	if what == NOTIFICATION_THEME_CHANGED and is_node_ready() and not _refresh_queued:
		_refresh_queued = true
		_refresh_after_theme.call_deferred()


func _refresh_after_theme() -> void:
	_refresh_queued = false
	refresh()


## A row as one line of text (tests, the message line): its name and its state.
func row_text(row: Dictionary) -> String:
	var parts: PackedStringArray = row_parts(row)
	return parts[0] if parts[1].is_empty() else "%s  %s" % [parts[0], parts[1]]


## A row's two columns: [name (left-aligned), state or cost (right-aligned)].
func row_parts(row: Dictionary) -> PackedStringArray:
	var meta: Dictionary = GameState.meta
	var id: String = row["id"]
	match String(row["kind"]):
		KIND_ROOM:
			var state: String = "BUILT" if HubRules.owns_room(meta, id) else "%d DATA" % int(HubRules.room(id)["cost"])
			return [_room_name(id).to_upper(), state]
		KIND_PERK:
			var character: String = GameState.selected_character
			var entry: Dictionary = HubRules.perk(character, id)
			var state: String = "%d DATA" % int(entry["cost"])
			if HubRules.owns_perk(meta, character, id):
				state = "OWNED"
			elif not HubRules.perk_reachable(meta, character, id):
				state = "LOCKED"
			var indent: String = "   " if not String(entry["requires"]).is_empty() else ""
			return [indent + String(entry["name"]).to_upper(), state]
		KIND_LOG:
			if not HubRules.has_comms(meta):
				return ["ENCRYPTED LOG", ""]
			return [String(HubRules.story_log(id)["title"]), "" if HubRules.is_log_read(meta, id) else "NEW"]
		KIND_OUTFIT, KIND_SKIN:
			var character: String = GameState.selected_character
			var weapon: String = ShopRules.weapon_of(character)
			var outfit: bool = row["kind"] == KIND_OUTFIT
			var entry: Dictionary = ShopRules.outfit(character, id) if outfit else ShopRules.skin(weapon, id)
			var state: String = "%d DATA" % int(entry["cost"])
			var worn: String = ShopRules.equipped_outfit(meta, character) if outfit else ShopRules.equipped_skin(meta, weapon)
			if worn == id:
				state = "EQUIPPED"
			elif ShopRules.owns_outfit(meta, character, id) if outfit else ShopRules.owns_skin(meta, weapon, id):
				state = "OWNED"
			return [String(entry["name"]).to_upper(), state]
		KIND_BUFF:
			var character: String = GameState.selected_character
			var entry: Dictionary = ShopRules.buff(character, id)
			var level: int = ShopRules.buff_level(meta, character, id)
			var cost: int = ShopRules.next_cost(meta, character, id)
			var state: String = "MAX" if cost < 0 else "%d DATA" % cost
			return [String(entry["name"]).to_upper(), "LV %d/%d  %s" % [level, int(entry["max_level"]), state]]
	return [id, ""]


## The theme colour key (data/ui.json) of an unchosen row: dim when done, hazard when locked.
func _row_color(row: Dictionary, _chosen: bool) -> String:
	var meta: Dictionary = GameState.meta
	match String(row["kind"]):
		KIND_ROOM:
			return "text_dim" if HubRules.owns_room(meta, row["id"]) else "text"
		KIND_PERK:
			if HubRules.owns_perk(meta, GameState.selected_character, row["id"]):
				return "text_dim"
			if not HubRules.perk_reachable(meta, GameState.selected_character, row["id"]):
				return "hazard"
		KIND_OUTFIT:
			if ShopRules.equipped_outfit(meta, GameState.selected_character) == row["id"]:
				return "text_dim"
		KIND_SKIN:
			if ShopRules.equipped_skin(meta, ShopRules.weapon_of(GameState.selected_character)) == row["id"]:
				return "text_dim"
		KIND_BUFF:
			if ShopRules.next_cost(meta, GameState.selected_character, row["id"]) < 0:
				return "text_dim"
	return "text"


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


func _make_label(text: String, variation: StringName) -> Label:
	var label: Label = UiTheme.label(text, variation)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return label
