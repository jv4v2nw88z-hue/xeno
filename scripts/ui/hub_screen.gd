class_name HubScreen
extends Control
## The hub (docs/06-progression.md "Between runs"): the sealed control room WARDEN-7 boots in, laid
## out in three zones over the 3D lab (the hub redesign plan, docs/decisions.md):
##   Top bar (no frame): the XENO logo and subtitle, the run stats (runs, best time, kills) as chips
##     and the salvaged DATA in an amber chip.
##   Left: one terminal panel (UiTerminalPanel) with four tabs, a list of row cards, the chosen row's
##     details, and at its foot the dock: the HEAT level for the next run, RESUME RUN (when a run is
##     saved) and START RUN, always on screen.
##   Under the pod: the character plate, < name >, with what they wear.
##   The look follows Brian's reference mockup (docs/references/hub-reference-v2.jpg): the clean sans
##   (UiHubParts) for every word but the logo; sizes in data/hub.json ui.look.
## Tabs:
##   BASE:     the base rooms (workshop, med bay, comms) bought with salvaged data.
##   UPGRADES: the chosen character's perk tree, then their small permanent percentage buffs.
##   LOCKER:   the chosen character's outfits, then skins for their weapon (ShopRules, data/shop.json).
##             E buys an outfit or skin and wears it, or wears one already owned; E raises a buff.
##   LOGS:     story logs found in runs; the comms room decodes them, and shows a hint.
## A turning preview (HubLookPreview) shows the character in the equipped outfit and skin.
## Rules live in HubRules, ShopRules and HeatRules; costs, names and text in data/*.json (placeholders).
## Keys (hub_* actions in project.godot; mouse: hover picks, click uses, wheel scrolls; the hints
## follow the last device): W / S or arrows choose, E / Enter activates (build, buy,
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
const HINTS_KEY: String = "ui.hints."
## The zones that flicker on when the hub opens, in order (node names).
const FLICKER_ORDER: PackedStringArray = ["TopBar", "Terminal", "Dock", "CharacterPlate", "Hints"]
## Colour roles (data/ui.json colour keys) of a row's state cell.
const ROLE_COST: String = "accent"
const ROLE_NEW: String = "accent"
const ROLE_CANT_AFFORD: String = "danger"
const HINT_ACTIVATE: String = "activate"
const LOOK_KEY: String = "ui.look."
const ICONS_KEY: String = "ui.icons."
## The stat chips in the top bar, left to right (keys of data/hub.json ui.icons), and the DATA chip.
const STATS: PackedStringArray = ["runs", "best", "kills"]
const STAT_DATA: String = "data"
const PLACEHOLDER_TAG: String = "[PLACEHOLDER]"

var current_tab: Tab = Tab.BASE
var cursor: int = 0
## The answer to the last activation ("BUILT COMMS", "NEED 12 MORE DATA"), shown under the details.
var last_message: String = ""
## True once START RUN was pressed over a saved run; the next press abandons it.
var confirm_new_run: bool = false

## The stat chips' value labels by stat (STATS).
var _stat_labels: Dictionary = {}
var _data: Label
var _line: Label
var _character: Label
var _heat: Label
var _tabs: HBoxContainer
var _actions: VBoxContainer
var _list: VBoxContainer
var _scroll: ScrollContainer
var _detail: Label
var _detail_title: Label
var _heat_meter: UiHubParts.HeatMeter
## The heat's modifiers under the heat row, when the heat is on.
var _heat_mods: Label
var _message: Label
var _look: Label
## The turning stand-in in the equipped outfit and skin.
var preview: HubLookPreview
## The hints show pad buttons (true) or keys (false): whichever was used last.
var pad_glyphs: bool = false
## A purchase costing this much data or more asks once (data/hub.json ui.confirm_spend_data);
## tests set it to 0 to switch the question off.
var confirm_spend_data: int = 0
## The row ("kind:id") that asked "press again to spend", so the next press on it buys.
var _confirm_spend: String = ""
## The hint strip: key caps and words (hints_text() is the same as one line).
var _hints: HBoxContainer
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
	confirm_spend_data = int(_ui("confirm_spend_data"))
	_flicker_on.call_deferred()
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


## The frameless top bar: logo and subtitle left, the run stats as three chips in the middle,
## DATA in an amber chip on the right.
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
	var brand := VBoxContainer.new()
	brand.name = "Brand"
	brand.mouse_filter = Control.MOUSE_FILTER_IGNORE
	brand.add_theme_constant_override(&"separation", 0)
	bar.add_child(brand)
	var logo := UiLogo.new(_ui("logo_width_px"))
	logo.name = "Logo"
	brand.add_child(logo)
	var subtitle: Label = UiHubParts.label(Data.text(HUB_FILE, LOOK_KEY + "subtitle"), "subtitle_px", "text_dim")
	subtitle.name = "Subtitle"
	brand.add_child(subtitle)
	var middle := VBoxContainer.new()
	middle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	middle.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	middle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(middle)
	var stats := HBoxContainer.new()
	stats.name = "Stats"
	stats.alignment = BoxContainer.ALIGNMENT_CENTER
	stats.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stats.add_theme_constant_override(&"separation", int(UiHubParts.look("stat_gap_px")))
	middle.add_child(stats)
	for stat: String in STATS:
		var chip: PanelContainer = _chip(stat, "chip", "chip_px", "text")
		stats.add_child(chip)
		_stat_labels[stat] = chip.get_node("Row/Value")
	_line = _make_label("", UiTheme.DIM_LABEL)
	_line.name = "Line"
	_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_line.visible = Data.flag(HUB_FILE, UI_KEY + "show_line")
	middle.add_child(_line)
	var data_chip: PanelContainer = _chip(STAT_DATA, "chip_data", "data_px", "accent")
	data_chip.name = "DataChip"
	data_chip.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	bar.add_child(data_chip)
	_data = data_chip.get_node("Row/Value")
	_data.name = "Data"


## A bordered chip: an icon (data/hub.json ui.icons.<stat>) and a value label at Row/Value.
func _chip(stat: String, kind: String, size_key: String, color_key: String) -> PanelContainer:
	var chip: PanelContainer = UiHubParts.card(kind)
	chip.name = "Stat" + stat.capitalize()
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := HBoxContainer.new()
	row.name = "Row"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", int(UiHubParts.look("icon_gap_px")))
	chip.add_child(row)
	row.add_child(UiHubIcon.new(_icon_name(stat), color_key))
	var value: Label = UiHubParts.label("", size_key, color_key, kind == "chip_data")
	value.name = "Value"
	row.add_child(value)
	return chip


## The icon for a stat chip or a row kind (data/hub.json ui.icons; rooms by id).
func _icon_name(key: String, room_id: String = "") -> String:
	var room_key: String = ICONS_KEY + "rooms." + room_id
	if not room_id.is_empty() and Data.has_value(HUB_FILE, room_key):
		return Data.text(HUB_FILE, room_key)
	return Data.text(HUB_FILE, ICONS_KEY + key) if Data.has_value(HUB_FILE, ICONS_KEY + key) else ""


## The left column: the terminal panel (tabs, list, details) over the dock (HEAT, START RUN).
func _build_column() -> void:
	var column := VBoxContainer.new()
	column.name = "Column"
	column.anchor_bottom = 1.0
	column.offset_left = _ui("margin_px")
	column.offset_right = column.offset_left + _ui("column_width_px")
	column.offset_top = _ui("column_top_px")
	column.offset_bottom = -_ui("column_bottom_px")
	add_child(column)

	var terminal := UiTerminalPanel.new()
	terminal.name = "Terminal"
	terminal.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(terminal)
	var body := VBoxContainer.new()
	body.add_theme_constant_override(&"separation", int(_ui("gap_px")))
	terminal.add_child(body)
	_tabs = HBoxContainer.new()
	_tabs.name = "Tabs"
	for tab_name: String in TAB_NAMES:
		var tab := MarginContainer.new()
		tab.name = tab_name
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var pad: int = int(UiHubParts.look("tab_pad_px"))
		tab.add_theme_constant_override(&"margin_top", pad)
		tab.add_theme_constant_override(&"margin_bottom", pad)
		_clickable(tab, select_tab.bind(_tabs.get_child_count() as Tab))
		var head := HBoxContainer.new()
		head.name = "Head"
		head.alignment = BoxContainer.ALIGNMENT_CENTER
		head.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tab.add_child(head)
		var label: Label = UiHubParts.label(tab_name, "tab_px", "text_dim")
		label.name = "Name"
		head.add_child(label)
		var dot := ColorRect.new()
		dot.name = "Dot"
		dot.custom_minimum_size = Vector2.ONE * _ui("new_dot_px")
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		head.add_child(dot)
		# Corner brackets round the chosen tab.
		var marks := UiBrackets.new()
		marks.name = "Marks"
		marks.arm_px = UiHubParts.look("tab_bracket_px")
		marks.set_anchors_preset(Control.PRESET_FULL_RECT)
		marks.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tab.add_child(marks)
		_tabs.add_child(tab)
	body.add_child(_tabs)
	_scroll = ScrollContainer.new()
	_scroll.name = "Scroll"
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(_scroll)
	_list = VBoxContainer.new()
	_list.name = "List"
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override(&"separation", int(UiHubParts.look("row_gap_px")))
	_scroll.add_child(_list)

	# The chosen row's details: a bold title over a plain body.
	var detail_card: PanelContainer = UiHubParts.card("detail")
	detail_card.name = "DetailCard"
	detail_card.custom_minimum_size.y = _ui("detail_min_height_px")
	body.add_child(detail_card)
	var detail_box := VBoxContainer.new()
	detail_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	detail_card.add_child(detail_box)
	_detail_title = UiHubParts.label("", "detail_title_px", "text_bright", true)
	_detail_title.name = "DetailTitle"
	detail_box.add_child(_detail_title)
	_detail = UiHubParts.label("", "detail_px", "text")
	_detail.name = "Detail"
	_detail.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail_box.add_child(_detail)
	_message = UiHubParts.label("", "message_px", "accent")
	_message.name = "Message"
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(_message)

	# The dock: the heat for the next run, then RESUME RUN / START RUN, always on screen.
	var dock := VBoxContainer.new()
	dock.name = "Dock"
	dock.add_theme_constant_override(&"separation", int(_ui("gap_px")))
	body.add_child(dock)
	var heat_card: PanelContainer = UiHubParts.card("heat")
	heat_card.name = "HeatCard"
	dock.add_child(heat_card)
	var heat_row := HBoxContainer.new()
	heat_row.name = "HeatRow"
	heat_card.add_child(heat_row)
	_heat = UiHubParts.label("", "heat_px", "text")
	_heat.name = "Heat"
	_heat.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_heat_meter = UiHubParts.HeatMeter.new()
	_heat_meter.name = "HeatMeter"
	heat_row.add_child(_arrow("PrevHeat", ARROW_PREV, select_heat.bind(-1), "heat_px"))
	heat_row.add_child(_heat)
	heat_row.add_child(_heat_meter)
	heat_row.add_child(_arrow("NextHeat", ARROW_NEXT, select_heat.bind(1), "heat_px"))
	_heat_mods = UiHubParts.label("", "detail_px", "text_dim")
	_heat_mods.name = "HeatMods"
	_heat_mods.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dock.add_child(_heat_mods)
	_actions = VBoxContainer.new()
	_actions.name = "Actions"
	_actions.add_theme_constant_override(&"separation", int(_ui("gap_px")))
	dock.add_child(_actions)


## The character plate under the pod: < name > and what they wear.
func _build_plate() -> void:
	var plate: PanelContainer = UiHubParts.card("plate")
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
	UiTheme.add_brackets(plate)
	var who := VBoxContainer.new()
	who.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.add_child(who)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	who.add_child(row)
	row.add_child(_arrow("PrevCharacter", ARROW_PREV, select_character.bind(-1), "plate_name_px"))
	_character = UiHubParts.label("", "plate_name_px", "text_bright", true)
	_character.name = "Character"
	_character.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_character.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_character)
	row.add_child(_arrow("NextCharacter", ARROW_NEXT, select_character.bind(1), "plate_name_px"))
	var rule := ColorRect.new()
	rule.custom_minimum_size.y = 1.0
	rule.color = UiTerminalPanel.tint("section_key")
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	who.add_child(rule)
	_look = UiHubParts.label("", "plate_look_px", "text_dim")
	_look.name = "Look"
	_look.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_look.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	who.add_child(_look)


## A clickable < or > (the character plate, the heat) in the clean sans at `size_key` (ui.look).
func _arrow(arrow_name: String, arrow: String, on_click: Callable, size_key: String) -> Label:
	var label: Label = UiHubParts.label(arrow, size_key, "text_bright")
	label.name = arrow_name
	_clickable(label, on_click)
	return label


## Makes `control` take a left click (it then calls `on_click`, after the event, since a click
## can rebuild the very control that was clicked) and show the pointing hand.
func _clickable(control: Control, on_click: Callable) -> void:
	control.mouse_filter = Control.MOUSE_FILTER_STOP
	control.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	control.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			control.accept_event()
			on_click.call_deferred())


## The key hints along the bottom edge, no frame: key caps and a word each.
func _build_hints() -> void:
	_hints = HBoxContainer.new()
	_hints.name = "Hints"
	_hints.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hints.add_theme_constant_override(&"separation", int(UiHubParts.look("hint_gap_px")))
	_hints.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_hints.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_hints.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_hints.offset_bottom = -_ui("hints_bottom_px")
	add_child(_hints)
	_refresh_hints()


## Rebuilds the hint strip: per hint, its key caps then its word (upper case).
func _refresh_hints() -> void:
	if _hints == null:
		return
	_clear(_hints)
	for hint: String in Data.texts(HUB_FILE, HINTS_KEY + "order"):
		var item := HBoxContainer.new()
		item.mouse_filter = Control.MOUSE_FILTER_IGNORE
		item.add_theme_constant_override(&"separation", int(UiHubParts.look("icon_gap_px")))
		item.add_child(UiHubParts.keycaps(glyph(hint)))
		item.add_child(UiHubParts.label(_hint_word(hint).to_upper(), "hint_px", "text_dim"))
		_hints.add_child(item)


## The key hints for the current tab, in keys or pad buttons (pad_glyphs): "E build   TAB tab ...".
func hints_text() -> String:
	var device: String = "pad" if pad_glyphs else "keys"
	var parts := PackedStringArray()
	for hint: String in Data.texts(HUB_FILE, HINTS_KEY + "order"):
		parts.append("%s %s" % [glyph(hint), _hint_word(hint)])
	return "     ".join(parts)


## The key or pad button for a hint (data/hub.json ui.hints keys / pad), by the last device used.
func glyph(hint: String) -> String:
	return Data.text(HUB_FILE, HINTS_KEY + ("pad." if pad_glyphs else "keys.") + hint)


func _hint_word(hint: String) -> String:
	if hint == HINT_ACTIVATE:
		return Data.text(HUB_FILE, HINTS_KEY + "verbs." + TAB_NAMES[int(current_tab)])
	return Data.text(HUB_FILE, HINTS_KEY + "words." + hint)


## Tracks the last input device for the hints (a key or the mouse: keys; a pad button or stick: pad).
func _input(event: InputEvent) -> void:
	var pad: bool = pad_glyphs
	if event is InputEventJoypadButton:
		pad = true
	elif event is InputEventJoypadMotion:
		pad = pad or absf(event.axis_value) >= AXIS_PRESSED
	elif event is InputEventKey or event is InputEventMouseButton:
		pad = false
	if pad != pad_glyphs:
		set_pad_glyphs(pad)


func set_pad_glyphs(pad: bool) -> void:
	pad_glyphs = pad
	_refresh_hints()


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
	_refresh_heat()
	return level


## The heat row (HEAT: name and the meter) and the modifiers under it.
func _refresh_heat() -> void:
	if _heat == null:
		return
	_heat.text = "HEAT: %s" % HeatRules.display_name()
	_heat_meter.set_level(HeatRules.level(), HeatRules.max_level())
	var lines: PackedStringArray = heat_text().split("\n")
	lines.remove_at(0)
	_heat_mods.text = "   ".join(lines)
	_heat_mods.visible = not lines.is_empty()


func heat_text() -> String:
	var lines := PackedStringArray(["HEAT  %s" % HeatRules.display_name()])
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


## What the chosen character wears and has bought: "OUTFIT: HAZARD ORANGE   WEAPON: ASSAULT RIFLE - CARBON"
## and their buffs.
func look_text() -> String:
	var meta: Dictionary = GameState.meta
	var character: String = GameState.selected_character
	var worn: Dictionary = ShopRules.look(meta, character)
	var parts := PackedStringArray()
	if not (worn["outfit"] as Dictionary).is_empty():
		parts.append("OUTFIT: %s" % String(worn["outfit"]["name"]).to_upper())
	if not (worn["skin"] as Dictionary).is_empty():
		parts.append("WEAPON: %s - %s" % [_weapon_name(ShopRules.weapon_of(character)).to_upper(), String(worn["skin"]["name"]).to_upper()])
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
	_confirm_spend = ""
	refresh()
	if preview != null:
		preview.move_to_view(tab_view(tab), _ui("camera_move_s"))
	if _scroll != null:
		UiTerminalPanel.flicker(_scroll, "tab_flicker_alphas")


## The lab camera view (data/lab.json views) for `tab`: data/hub.json ui.tab_views, else default_view.
func tab_view(tab: Tab) -> String:
	var key: String = UI_KEY + "tab_views." + TAB_NAMES[int(tab)]
	return Data.text(HUB_FILE, key) if Data.has_value(HUB_FILE, key) else Data.text(HUB_FILE, UI_KEY + "default_view")


## The hub opens like a CRT powering on: each zone flickers on, one after another.
func _flicker_on() -> void:
	var stagger: float = UiTerminalPanel.num("flicker_stagger_s")
	var order: int = 0
	for zone: String in FLICKER_ORDER:
		var control := find_child(zone, true, false) as Control
		if control != null:
			UiTerminalPanel.flicker(control, "flicker_alphas", stagger * float(order))
			order += 1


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
	_confirm_spend = ""
	refresh()


## Puts the cursor on row `index` (a mouse hover); refreshes only if it moved.
func point_at(index: int) -> void:
	if index == cursor or index < 0 or index >= items().size():
		return
	move_cursor(index - cursor)


## The rows of the current tab: {kind, id}, section by section.
func items() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for kind: Variant in TAB_KINDS[int(current_tab)]:
		out.append_array(_rows_of(String(kind), GameState.selected_character))
	return out


## The rows of one kind (a section) for `character`.
func _rows_of(kind: String, character: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var entries: Array = []
	match kind:
		KIND_ROOM:
			for id: String in HubRules.room_ids():
				out.append({"kind": KIND_ROOM, "id": id})
		KIND_PERK:
			entries = HubRules.perks(character)
		KIND_BUFF:
			entries = ShopRules.buffs(character)
		KIND_OUTFIT:
			entries = ShopRules.outfits(character)
		KIND_SKIN:
			entries = ShopRules.skins(ShopRules.weapon_of(character))
		KIND_LOG:
			for id: Variant in GameState.meta[HubRules.LOGS_FOUND_KEY]:
				out.append({"kind": KIND_LOG, "id": String(id)})
	for entry: Variant in entries:
		out.append({"kind": kind, "id": String((entry as Dictionary)["id"])})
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
	var spend: int = spend_of(row)
	var key: String = "%s:%s" % [row["kind"], id]
	if confirm_spend_data > 0 and spend >= confirm_spend_data and spend <= int(meta["data_banked"]) and _confirm_spend != key:
		_confirm_spend = key
		last_message = "PRESS %s AGAIN TO SPEND %d DATA" % [glyph(HINT_ACTIVATE), spend]
		refresh()
		return false
	_confirm_spend = ""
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


## The data that activating `row` would spend now (0: nothing to buy, owned, locked or at max).
func spend_of(row: Dictionary) -> int:
	var meta: Dictionary = GameState.meta
	var character: String = GameState.selected_character
	var id: String = row["id"]
	match String(row["kind"]):
		KIND_ROOM:
			return 0 if HubRules.owns_room(meta, id) else int(HubRules.room(id)["cost"])
		KIND_PERK:
			if HubRules.owns_perk(meta, character, id) or not HubRules.perk_reachable(meta, character, id):
				return 0
			return int(HubRules.perk(character, id)["cost"])
		KIND_OUTFIT:
			return 0 if ShopRules.owns_outfit(meta, character, id) else int(ShopRules.outfit(character, id)["cost"])
		KIND_SKIN:
			var weapon: String = ShopRules.weapon_of(character)
			return 0 if ShopRules.owns_skin(meta, weapon, id) else int(ShopRules.skin(weapon, id)["cost"])
		KIND_BUFF:
			return maxi(ShopRules.next_cost(meta, character, id), 0)
	return 0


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
			var perk: Dictionary = HubRules.perk(character, id)
			var text: String = String(perk["description"])
			if not HubRules.owns_perk(meta, character, id) and not HubRules.perk_reachable(meta, character, id):
				text += "\nLOCKED: BUY %s FIRST." % String(HubRules.perk(character, perk["requires"])["name"]).to_upper()
			return text
		KIND_LOG:
			return _logs_detail(id)
		KIND_OUTFIT:
			return "Outfit for %s. %s\n%s: buy and wear it, or wear it if you own it. It shows on the pod now." % [character_name(),
				String(ShopRules.outfit(character, id)["description"]), glyph(HINT_ACTIVATE)]
		KIND_SKIN:
			var weapon: String = ShopRules.weapon_of(character)
			return "Skin for the %s. %s\n%s: buy and wear it, or wear it if you own it. It shows on the pod now." % [_weapon_name(weapon),
				String(ShopRules.skin(weapon, id)["description"]), glyph(HINT_ACTIVATE)]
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
		else "%s: decode and read." % glyph(HINT_ACTIVATE)
	return body + "\n" + hint + more


func refresh() -> void:
	if _data == null:
		return
	var meta: Dictionary = GameState.meta
	_stat_labels["runs"].text = "RUNS: %d" % int(meta["runs"])
	_stat_labels["best"].text = "BEST TIME: %s" % GameState.format_time(meta["best_time_s"])
	_stat_labels["kills"].text = "KILLS: %d" % int(meta["total_kills"])
	_data.text = "DATA: %d" % int(meta["data_banked"])
	_line.text = HubRules.hub_line(meta)
	_character.text = character_name()
	_refresh_heat()
	_look.text = look_text()
	_refresh_hints()
	if preview != null:
		preview.trial = trial_look()
		preview.refresh()
	_refresh_tabs()
	_refresh_actions()
	_refresh_list()
	var row: Dictionary = selected()
	_detail_title.text = row_parts(row)[0].strip_edges() if not row.is_empty() else TAB_NAMES[int(current_tab)]
	_detail.text = detail_text().replace(PLACEHOLDER_TAG + " ", "").replace(PLACEHOLDER_TAG, "").strip_edges()
	_message.text = last_message
	_message.visible = not last_message.is_empty()


## Try before you buy: on LOCKER, the outfit or skin under the cursor is shown on the pod.
func trial_look() -> Dictionary:
	var row: Dictionary = selected()
	if current_tab != Tab.LOCKER or row.is_empty():
		return {}
	var character: String = GameState.selected_character
	match String(row["kind"]):
		KIND_OUTFIT:
			return {"outfit": ShopRules.outfit(character, row["id"])}
		KIND_SKIN:
			return {"skin": ShopRules.skin(ShopRules.weapon_of(character), row["id"])}
	return {}


## True if `tab` holds something new: an unread log, or a room, perk or buff you can afford.
func tab_has_new(tab: Tab) -> bool:
	var meta: Dictionary = GameState.meta
	var character: String = GameState.selected_character
	match tab:
		Tab.LOGS:
			if not HubRules.has_comms(meta):
				return false
			for id: Variant in meta[HubRules.LOGS_FOUND_KEY]:
				if not HubRules.is_log_read(meta, String(id)):
					return true
		Tab.BASE, Tab.UPGRADES:
			var bank: int = int(meta["data_banked"])
			for kind: Variant in TAB_KINDS[int(tab)]:
				for row: Dictionary in _rows_of(String(kind), character):
					var spend: int = spend_of(row)
					if spend > 0 and spend <= bank:
						return true
	return false


func _refresh_tabs() -> void:
	for i: int in _tabs.get_child_count():
		var tab: Node = _tabs.get_child(i)
		var chosen: bool = i == int(current_tab)
		var dot := tab.get_node("Head/Dot") as ColorRect
		dot.color = UiTheme.color("accent") if tab_has_new(i as Tab) else Color(0, 0, 0, 0)
		var label := tab.get_node("Head/Name") as Label
		label.add_theme_color_override(&"font_color", UiTheme.color("text_bright" if chosen else "text_dim"))
		(tab.get_node("Marks") as Control).visible = chosen


## RESUME RUN (when a run is saved) and START RUN: a dark green card with hazard-striped ends and
## the start key on a badge.
func _refresh_actions() -> void:
	_clear(_actions)
	if GameState.has_saved_run():
		var resume: PanelContainer = UiHubParts.card("row")
		resume.name = "Resume"
		var box := VBoxContainer.new()
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var head := HBoxContainer.new()
		head.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var title: Label = UiHubParts.label(resume_text(), "row_px", "text_bright", true)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(title)
		head.add_child(UiHubParts.keycaps(glyph_resume()))
		box.add_child(head)
		var detail: Label = UiHubParts.label(_resume_detail(), "detail_px", "text_dim")
		detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(detail)
		resume.add_child(box)
		_clickable(resume, resume_run)
		_actions.add_child(resume)
	var start: PanelContainer = UiHubParts.card("start")
	start.name = "Start"
	var face := HBoxContainer.new()
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	start.add_child(face)
	var words: Label = UiHubParts.label("START RUN", "start_px", "text_bright", true)
	words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	face.add_child(words)
	var badge: HBoxContainer = UiHubParts.keycaps(glyph("start"))
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	face.add_child(badge)
	var stripes := UiHubParts.HazardEnds.new()
	stripes.name = "Stripes"
	start.add_child(stripes)
	_clickable(start, start_new_run)
	_actions.add_child(start)


## The resume key or pad button (data/hub.json ui.hints keys / pad "resume").
func glyph_resume() -> String:
	return glyph("resume")


func _refresh_list() -> void:
	_clear(_list)
	var rows: Array[Dictionary] = items()
	cursor = clampi(cursor, 0, maxi(rows.size() - 1, 0))
	if rows.is_empty():
		_list.add_child(UiHubParts.label("Nothing here yet.", "row_px", "text_dim"))
	var sections: bool = (TAB_KINDS[int(current_tab)] as Array).size() > 1
	var last_kind: String = ""
	var chosen_row: Control = null
	for i: int in rows.size():
		var row: Dictionary = rows[i]
		var kind: String = row["kind"]
		if sections and kind != last_kind:
			var header: Label = UiHubParts.label(String(SECTION_NAMES.get(kind, kind.to_upper())), "detail_px", "text_dim")
			header.name = "Section" + kind.capitalize()
			if not last_kind.is_empty():
				header.custom_minimum_size.y = UiTerminalPanel.num("section_gap_px") + header.get_minimum_size().y
				header.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
			_list.add_child(header)
		last_kind = kind
		var chosen: bool = i == cursor
		var line: PanelContainer = UiHubParts.card("row_selected" if chosen else "row")
		line.name = "Row%d" % i
		# Hover picks the row, a click uses it; PASS lets the wheel reach the scroll container.
		line.mouse_filter = Control.MOUSE_FILTER_PASS
		line.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		line.mouse_entered.connect(point_at.bind(i))
		line.gui_input.connect(_on_row_input.bind(i))
		var cells := HBoxContainer.new()
		cells.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cells.add_theme_constant_override(&"separation", int(UiHubParts.look("icon_gap_px")))
		line.add_child(cells)
		var parts: PackedStringArray = row_parts(row)
		var roles: PackedStringArray = row_roles(row)
		var icon: String = _icon_name(kind, String(row["id"]) if kind == KIND_ROOM else "")
		if not icon.is_empty():
			cells.add_child(UiHubIcon.new(icon, "text_bright" if chosen else roles[0]))
		for j: int in parts.size():
			# The name is bright unless it's done or locked; the state keeps its colour role.
			var key: String = roles[j]
			if j == 0 and key == "text":
				key = "text_bright"
			var cell: Label = UiHubParts.label(parts[j], "row_px", key)
			if key == ROLE_CANT_AFFORD:
				# A cost you can't afford stays amber, only leaning red (ui.look.cant_afford_mix).
				cell.add_theme_color_override(&"font_color",
					UiTheme.color(ROLE_COST).lerp(UiTheme.color(ROLE_CANT_AFFORD), UiHubParts.look("cant_afford_mix")))
			cell.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if j == 0 else HORIZONTAL_ALIGNMENT_RIGHT
			cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL if j == 0 else Control.SIZE_SHRINK_END
			cells.add_child(cell)
		_list.add_child(line)
		if chosen:
			chosen_row = line
	if chosen_row != null and is_inside_tree():
		_scroll_to.call_deferred(chosen_row)


func _on_row_input(event: InputEvent, index: int) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		get_viewport().set_input_as_handled()
		_click_row.call_deferred(index)


## A click on row `index`: it becomes the cursor and is used (as E would).
func _click_row(index: int) -> void:
	if index != cursor:
		point_at(index)
	activate()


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


## The colour roles of a row's two cells (data/ui.json colour keys): the name is dim when it's done
## or locked; the state is amber for a cost you can afford or NEW, red for a cost you can't, dim for
## BUILT / OWNED / EQUIPPED / MAX / LOCKED.
func row_roles(row: Dictionary) -> PackedStringArray:
	var meta: Dictionary = GameState.meta
	var character: String = GameState.selected_character
	var id: String = row["id"]
	var done: bool = false
	match String(row["kind"]):
		KIND_ROOM:
			done = HubRules.owns_room(meta, id)
		KIND_PERK:
			done = HubRules.owns_perk(meta, character, id) or not HubRules.perk_reachable(meta, character, id)
		KIND_OUTFIT:
			done = ShopRules.owns_outfit(meta, character, id)
		KIND_SKIN:
			done = ShopRules.owns_skin(meta, ShopRules.weapon_of(character), id)
		KIND_BUFF:
			done = ShopRules.next_cost(meta, character, id) < 0
		KIND_LOG:
			var fresh: bool = HubRules.has_comms(meta) and not HubRules.is_log_read(meta, id)
			return ["text" if fresh else "text_dim", ROLE_NEW if fresh else "text_dim"]
	var spend: int = spend_of(row)
	if spend > 0:
		return ["text", ROLE_COST if spend <= int(meta["data_banked"]) else ROLE_CANT_AFFORD]
	return ["text_dim" if done else "text", "text_dim"]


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
