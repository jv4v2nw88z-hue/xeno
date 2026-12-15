class_name LoadoutScreen
extends CanvasLayer
## The inventory-style screen between acts (docs/contracts.md "Loadout and paused runs"). RunScene
## opens it when an act's boss floor ends (Events.floor_completed into another act), before the
## walk down into the next act. It pauses the game and shows, from a RunSave.capture() snapshot:
##   OPERATOR: a dotted portrait (LoadoutPortrait), name, role, health, ammo, battery or scanner
##     heat, decoys, salvaged data, the heat level, and whether an upgrade pick waits.
##   UNIQUE KIT: the character's scanner, ability and weakness (data/loadout.json characters).
##   PERMANENT UPGRADES: story upgrades held (kept between runs), the hub's built rooms and this
##     character's owned perks.
##   SCANNER UPGRADES: one slot per picks.max_held (data/mods.json); the run's picked upgrades fill
##     them with their level (pips) and effect, the rest read EMPTY SLOT.
## Two choices: CONTINUE TO ACT N (the stairs down, then the act card as before) or SAVE AND
## RETURN TO HUB (GameState.pause_run; the hub offers RESUME RUN). Keys: W / S or the arrows move,
## E / Enter / A confirms, 1 continues, 2 saves. Text, sizes and colours: data/loadout.json
## (PLACEHOLDER); a shared theme at ui.theme_path is used when it exists.
## Runs while the tree is paused (PROCESS_MODE_ALWAYS); if the pause menu unpauses the game while
## it is open, it pauses it again.

signal continue_chosen
signal pause_chosen

const DATA_FILE: String = "loadout"
const UI_KEY: String = "ui."
const TEXT_KEY: String = "text."
const CHAR_KEY: String = "characters.%s."
const MODS_FILE: String = "mods"
const CHARACTERS_FILE: String = "characters"
const WEAPONS_FILE: String = "weapons"
const SCANNER_HEAT: String = "heat"
const SCANNER_BATTERY: String = "battery"
const PERCENT: float = 100.0
const CHOICE_CONTINUE: int = 0
const CHOICE_PAUSE: int = 1

var snapshot: Dictionary = {}
var continue_button: Button
var pause_button: Button
var portrait: LoadoutPortrait

var _root: Control
var _title: Label
var _subtitle: Label
var _name: Label
var _role: Label
var _stats: Label
var _kit: VBoxContainer
var _permanent: VBoxContainer
var _slots_heading: Label
var _slots: GridContainer
var _slots_note: Label


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = Data.integer(DATA_FILE, UI_KEY + "canvas_layer")
	_build()
	_root.visible = false


func is_open() -> bool:
	return _root.visible


## Shows `save` (RunSave.capture) and pauses the game.
func open(save: Dictionary) -> void:
	snapshot = save
	_fill()
	_root.visible = true
	get_tree().paused = true
	continue_button.grab_focus()


func close() -> void:
	if not _root.visible:
		return
	_root.visible = false
	get_tree().paused = false


## CONTINUE: closes, unpauses, and RunScene walks the player down into the next act.
func choose_continue() -> void:
	if not is_open():
		return
	close()
	continue_chosen.emit()


## SAVE AND RETURN TO HUB: closes, unpauses, and RunScene saves the run.
func choose_pause() -> void:
	if not is_open():
		return
	close()
	pause_chosen.emit()


func choose(index: int) -> void:
	if index == CHOICE_CONTINUE:
		choose_continue()
	elif index == CHOICE_PAUSE:
		choose_pause()


# --- What it shows (also read by tests) ----------------------------------------------------------

func character_id() -> String:
	return str(snapshot.get(RunSave.KEY_CHARACTER, ""))


func character_text() -> String:
	return "\n".join([_name.text, _role.text, _stats.text])


func kit_text() -> String:
	return _labels_text(_kit)


func permanent_text() -> String:
	return _labels_text(_permanent)


func slot_count() -> int:
	return _slots.get_child_count()


## One line per slot: the upgrade's name and level, or EMPTY SLOT.
func slot_texts() -> PackedStringArray:
	var out := PackedStringArray()
	for slot: Node in _slots.get_children():
		out.append(str(slot.get_meta(&"summary", "")))
	return out


func empty_slot_count() -> int:
	return slot_texts().count(_text("empty_slot"))


func slots_heading() -> String:
	return _slots_heading.text


func continue_text() -> String:
	return continue_button.text


# --- Input ---------------------------------------------------------------------------------------

func _process(_delta: float) -> void:
	if is_open() and not get_tree().paused and not _pause_menu_open():
		get_tree().paused = true


func _unhandled_input(event: InputEvent) -> void:
	if not is_open() or _pause_menu_open():
		return
	if event is InputEventKey and event.is_pressed() and not event.is_echo():
		var key: Key = (event as InputEventKey).keycode
		if key == KEY_1:
			_handled()
			choose_continue()
			return
		if key == KEY_2:
			_handled()
			choose_pause()
			return
	if event.is_action_pressed(&"move_up") or event.is_action_pressed(&"move_down") \
			or event.is_action_pressed(&"ui_up") or event.is_action_pressed(&"ui_down"):
		_handled()
		(pause_button if continue_button.has_focus() else continue_button).grab_focus()
	elif event.is_action_pressed(&"interact") or event.is_action_pressed(&"ui_accept"):
		_handled()
		choose_pause() if pause_button.has_focus() else choose_continue()


func _handled() -> void:
	get_viewport().set_input_as_handled()


func _pause_menu_open() -> bool:
	for node: Node in get_tree().root.find_children("*", "PauseMenu", true, false):
		if (node as PauseMenu).is_open():
			return true
	return false


# --- Filling it in -------------------------------------------------------------------------------

func _fill() -> void:
	var id: String = character_id()
	var cleared: int = int(snapshot.get(RunSave.KEY_CLEARED_ACT, 0))
	var next_act: int = int(snapshot.get(RunSave.KEY_ACT, cleared + 1))
	_title.text = _text("title") % cleared
	_subtitle.text = _text("subtitle") % [next_act, ActRules.display_name(next_act)]
	continue_button.text = _text("continue") % next_act
	pause_button.text = _text("pause")
	portrait.set_character(id)
	_name.text = _character_name(id)
	_role.text = _char_text(id, "role")
	_stats.text = "\n".join(_stat_lines(id))
	_clear(_kit)
	var kit_key: String = (CHAR_KEY % id) + "kit"
	for line: String in (Data.texts(DATA_FILE, kit_key) if Data.has_value(DATA_FILE, kit_key) else PackedStringArray()):
		_kit.add_child(_wrapped(line, _font("font_size"), "text_color"))
	_fill_permanent(id)
	_fill_slots()


func _stat_lines(id: String) -> PackedStringArray:
	var player: Dictionary = snapshot.get(RunSave.KEY_PLAYER, {})
	var stats: Dictionary = snapshot.get(RunSave.KEY_STATS, {})
	var lines := PackedStringArray()
	lines.append(_text("health") % [roundi(float(player.get("health", 0.0))), roundi(float(player.get("max_health", 0.0)))])
	if player.has("weapon"):
		var weapon: String = str(player["weapon"])
		var weapon_name: String = Data.text(WEAPONS_FILE, weapon + ".display_name") \
			if Data.has_value(WEAPONS_FILE, weapon + ".display_name") else weapon.to_upper()
		lines.append(_text("ammo") % [int(player.get("magazine", 0)), int(player.get("reserve", 0)), weapon_name])
	var scanner: String = Data.text(CHARACTERS_FILE, id + ".scanner") if Data.has_value(CHARACTERS_FILE, id + ".scanner") else ""
	if scanner == SCANNER_HEAT and player.has("heat"):
		var heat_max: float = maxf(float(player.get("heat_max", 1.0)), 1.0e-6)
		lines.append(_text("heat_scanner") % roundi(PERCENT * float(player["heat"]) / heat_max))
	elif scanner == SCANNER_BATTERY and player.has("battery_pct"):
		lines.append(_text("battery") % roundi(float(player["battery_pct"])))
	else:
		lines.append(_text("no_battery"))
	lines.append(_text("decoys") % int(player.get("decoys", 0)))
	lines.append(_text("data") % int(stats.get("data", 0)))
	lines.append(_text("run_heat") % HeatRules.display_name())
	var upgrades: Dictionary = snapshot.get(RunSave.KEY_UPGRADES, {})
	if bool(upgrades.get("pick_pending", false)):
		lines.append(_text("pick_waiting"))
	return lines


func _fill_permanent(id: String) -> void:
	_clear(_permanent)
	var upgrades: Dictionary = snapshot.get(RunSave.KEY_UPGRADES, {})
	var levels: Dictionary = upgrades.get("levels", {})
	var any: bool = false
	for mod: Variant in upgrades.get("story", []):
		var mod_id: String = str(mod)
		var level: int = int(levels.get(mod_id, 1))
		var line: String = "%s  [%s]  %s\n%s" % [UpgradeRules.display_name(mod_id), _text("story_tag"),
			_pips(level, UpgradeRules.max_level(mod_id)), UpgradeRules.level_text(mod_id, level)]
		_permanent.add_child(_wrapped(line, _font("font_size"), "story_color"))
		any = true
	var meta: Dictionary = GameState.meta
	for room_id: Variant in meta.get(HubRules.ROOMS_KEY, []):
		var room: Dictionary = HubRules.room(str(room_id))
		if not room.is_empty():
			_permanent.add_child(_wrapped(_text("base_bonus") % str(room.get("name", room_id)).to_upper(), _font("small_font_size"), "text_color"))
			any = true
	for perk_id: Variant in HubRules.owned_perks(meta, id):
		var perk: Dictionary = HubRules.perk(id, str(perk_id))
		if not perk.is_empty():
			_permanent.add_child(_wrapped(_text("perk_bonus") % str(perk.get("name", perk_id)).to_upper(), _font("small_font_size"), "text_color"))
			any = true
	if not any:
		_permanent.add_child(_wrapped(_text("no_permanent"), _font("small_font_size"), "dim_color"))


func _fill_slots() -> void:
	_clear(_slots)
	var upgrades: Dictionary = snapshot.get(RunSave.KEY_UPGRADES, {})
	var levels: Dictionary = upgrades.get("levels", {})
	var story: Array = upgrades.get("story", [])
	var max_held: int = Data.integer(MODS_FILE, "picks.max_held")
	var picked: Array[String] = []
	for mod: Variant in levels:
		if not story.has(mod):
			picked.append(str(mod))
	picked.sort()
	_slots_heading.text = _text("slots_heading") % [picked.size(), max_held]
	for i: int in maxi(max_held, picked.size()):
		if i < picked.size():
			_slots.add_child(_slot(picked[i], int(levels[picked[i]])))
		else:
			_slots.add_child(_slot("", 0))


func _slot(mod_id: String, level: int) -> PanelContainer:
	var empty: bool = mod_id.is_empty()
	var panel := PanelContainer.new()
	var size_px: PackedFloat32Array = Data.floats(DATA_FILE, UI_KEY + "slot_size_px")
	panel.custom_minimum_size = Vector2(size_px[0], size_px[1])
	panel.add_theme_stylebox_override(&"panel", _box(_ui_color("slot_empty_color" if empty else "slot_color"),
		_ui_color("slot_empty_border_color" if empty else "slot_border_color")))
	var column := VBoxContainer.new()
	panel.add_child(column)
	if empty:
		panel.name = "EmptySlot"
		panel.set_meta(&"summary", _text("empty_slot"))
		var label := _label(_text("empty_slot"), _font("small_font_size"), "dim_color")
		label.size_flags_vertical = Control.SIZE_EXPAND_FILL
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		column.add_child(label)
		return panel
	var top: int = UpgradeRules.max_level(mod_id)
	panel.name = "Slot_" + mod_id
	panel.set_meta(&"summary", "%s %s" % [UpgradeRules.display_name(mod_id), _text("level") % [level, top]])
	column.add_child(_label(UpgradeRules.display_name(mod_id), _font("font_size"), "accent_color"))
	column.add_child(_label("%s  %s" % [_pips(level, top), _text("level") % [level, top]], _font("small_font_size"), "text_color"))
	var effect := _wrapped(UpgradeRules.level_text(mod_id, level), _font("small_font_size"), "dim_color")
	column.add_child(effect)
	return panel


func _pips(level: int, top: int) -> String:
	return _ui_text("pip_full").repeat(clampi(level, 0, top)) + _ui_text("pip_empty").repeat(maxi(top - level, 0))


func _character_name(id: String) -> String:
	return Data.text(CHARACTERS_FILE, id + ".display_name") if Data.has_value(CHARACTERS_FILE, id + ".display_name") else id.to_upper()


func _char_text(id: String, key: String) -> String:
	var path: String = (CHAR_KEY % id) + key
	return Data.text(DATA_FILE, path) if Data.has_value(DATA_FILE, path) else ""


# --- Building the layout -------------------------------------------------------------------------

func _build() -> void:
	_root = Control.new()
	_root.name = "Loadout"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	var theme_path: String = _ui_text("theme_path")
	if not theme_path.is_empty() and ResourceLoader.exists(theme_path):
		_root.theme = load(theme_path) as Theme
	add_child(_root)
	var backdrop := ColorRect.new()
	backdrop.color = _ui_color("backdrop_color")
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(backdrop)
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	var m: int = Data.integer(DATA_FILE, UI_KEY + "margin_px")
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, m)
	_root.add_child(margin)
	var gap: int = Data.integer(DATA_FILE, UI_KEY + "gap_px")
	var page := VBoxContainer.new()
	page.add_theme_constant_override(&"separation", gap)
	margin.add_child(page)
	_title = _label("", _font("title_size"), "text_color")
	_title.name = "Title"
	page.add_child(_title)
	_subtitle = _label("", _font("heading_size"), "dim_color")
	_subtitle.name = "Subtitle"
	page.add_child(_subtitle)

	var columns := HBoxContainer.new()
	columns.alignment = BoxContainer.ALIGNMENT_CENTER
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override(&"separation", gap)
	page.add_child(columns)

	var operator := _panel(columns, _text("character_heading"))
	portrait = LoadoutPortrait.new()
	portrait.name = "Portrait"
	portrait.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	operator.add_child(portrait)
	_name = _label("", _font("heading_size"), "accent_color")
	_name.name = "CharacterName"
	operator.add_child(_name)
	_role = _label("", _font("small_font_size"), "dim_color")
	operator.add_child(_role)
	_stats = _label("", _font("font_size"), "text_color")
	_stats.name = "Stats"
	_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	operator.add_child(_stats)

	var kit := _panel(columns, _text("abilities_heading"))
	_kit = VBoxContainer.new()
	_kit.name = "Kit"
	_kit.add_theme_constant_override(&"separation", gap)
	kit.add_child(_kit)
	kit.add_child(_heading(_text("permanent_heading")))
	_permanent = VBoxContainer.new()
	_permanent.name = "Permanent"
	kit.add_child(_permanent)

	var build := _panel(columns, "")
	_slots_heading = _heading("")
	build.add_child(_slots_heading)
	_slots = GridContainer.new()
	_slots.name = "Slots"
	_slots.columns = 2
	_slots.add_theme_constant_override(&"h_separation", gap)
	_slots.add_theme_constant_override(&"v_separation", gap)
	build.add_child(_slots)
	_slots_note = _label(_text("slots_note"), _font("small_font_size"), "dim_color")
	build.add_child(_slots_note)

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override(&"separation", gap * 2)
	page.add_child(buttons)
	continue_button = _button("ContinueButton", "accent_color")
	continue_button.pressed.connect(choose_continue)
	buttons.add_child(continue_button)
	pause_button = _button("PauseButton", "text_color")
	pause_button.pressed.connect(choose_pause)
	buttons.add_child(pause_button)
	continue_button.focus_neighbor_right = continue_button.get_path_to(pause_button)
	pause_button.focus_neighbor_left = pause_button.get_path_to(continue_button)
	page.add_child(_label(_text("keys"), _font("small_font_size"), "dim_color"))


## A bordered column with a heading; returns the column to fill.
func _panel(parent: Control, heading: String) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = Data.num(DATA_FILE, UI_KEY + "column_width_px")
	panel.add_theme_stylebox_override(&"panel", _box(_ui_color("panel_color"), _ui_color("panel_border_color")))
	parent.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", Data.integer(DATA_FILE, UI_KEY + "gap_px"))
	panel.add_child(column)
	if not heading.is_empty():
		column.add_child(_heading(heading))
	return column


func _box(fill: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(Data.integer(DATA_FILE, UI_KEY + "panel_border_px"))
	style.set_content_margin_all(Data.num(DATA_FILE, UI_KEY + "gap_px"))
	return style


func _heading(text: String) -> Label:
	var label := _label(text, _font("heading_size"), "text_color")
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	return label


func _button(node_name: String, color_key: String) -> Button:
	var button := Button.new()
	button.name = node_name
	button.focus_mode = Control.FOCUS_ALL
	button.add_theme_font_size_override(&"font_size", _font("heading_size"))
	button.add_theme_color_override(&"font_color", _ui_color(color_key))
	button.add_theme_color_override(&"font_focus_color", _ui_color("accent_color"))
	button.add_theme_stylebox_override(&"normal", _box(_ui_color("slot_empty_color"), _ui_color("slot_empty_border_color")))
	button.add_theme_stylebox_override(&"focus", _box(_ui_color("slot_color"), _ui_color("accent_color")))
	button.add_theme_stylebox_override(&"hover", _box(_ui_color("slot_color"), _ui_color("slot_border_color")))
	button.add_theme_stylebox_override(&"pressed", _box(_ui_color("slot_color"), _ui_color("accent_color")))
	return button


func _label(text: String, font_size: int, color_key: String) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override(&"font_size", font_size)
	label.add_theme_color_override(&"font_color", _ui_color(color_key))
	return label


func _wrapped(text: String, font_size: int, color_key: String) -> Label:
	var label := _label(text, font_size, color_key)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = 1.0
	return label


func _clear(box: Container) -> void:
	for child: Node in box.get_children():
		box.remove_child(child)
		child.queue_free()


func _labels_text(box: Container) -> String:
	var lines := PackedStringArray()
	for child: Node in box.get_children():
		if child is Label:
			lines.append((child as Label).text)
	return "\n".join(lines)


func _text(key: String) -> String:
	return Data.text(DATA_FILE, TEXT_KEY + key)


func _ui_text(key: String) -> String:
	return Data.text(DATA_FILE, UI_KEY + key)


func _ui_color(key: String) -> Color:
	return Data.color(DATA_FILE, UI_KEY + key)


func _font(key: String) -> int:
	return Data.integer(DATA_FILE, UI_KEY + key)
