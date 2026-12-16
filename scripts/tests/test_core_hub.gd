extends XenoTestScene
## Test: the hub. Character select: left / right walks through every character in
## data/characters.json, wraps round, stores the choice in GameState.selected_character and shows
## its display name. Base rooms, perks and story logs (docs/06-progression.md): the BASE tab starts
## a run and builds rooms with salvaged data, PERKS buys the chosen character's perks in tree order,
## LOGS lists found logs (encrypted until comms is built, then readable); every purchase and read is
## saved. Uses its own save file (XenoTestScene). Play (F6): the hub itself.

const HUB_SCENE: PackedScene = preload("res://scenes/hub/hub.tscn")
const CHARACTERS_FILE: String = "characters"
## Picks rolled to check the workshop lock (enough that every upgrade shows up unlocked).
const OFFER_ROLLS: int = 200
const OFFER_SEED: int = 9

var _hub: HubScreen


func setup() -> void:
	_hub = HUB_SCENE.instantiate() as HubScreen
	add_child(_hub)


func run_checks() -> void:
	await get_tree().process_frame
	var before: String = GameState.selected_character
	var ids: PackedStringArray = Data.entries(CHARACTERS_FILE)
	check(not ids.is_empty(), "data/characters.json lists characters")
	check(ids.has(GameState.DEFAULT_CHARACTER), "the default character is in data/characters.json")
	var private_keys: int = 0
	for id: String in ids:
		if id.begins_with("_"):
			private_keys += 1
	check(private_keys == 0, "Data.entries skips _doc and other private keys")

	var seen: Dictionary = {}
	for i: int in ids.size():
		seen[_hub.select_character(1)] = true
	check(seen.size() == ids.size(), "stepping right visits every character once per lap")
	check(GameState.selected_character == before, "a full lap wraps back to the start")
	_hub.select_character(-1)
	_hub.select_character(1)
	check(GameState.selected_character == before, "left then right returns to the same character")

	var label := _hub.find_child("Character", true, false) as Label
	var name_path: String = GameState.selected_character + ".display_name"
	check(label != null and label.text.contains(Data.text(CHARACTERS_FILE, name_path)),
		"the hub shows the chosen character's display name")
	GameState.selected_character = before
	await _check_rooms_perks_logs()
	await _check_input_and_feedback()


func _check_rooms_perks_logs() -> void:
	var meta: Dictionary = GameState.meta
	GameState.scene_changes_enabled = false
	GameState.selected_character = GameState.DEFAULT_CHARACTER
	_hub.refresh()
	check((_hub.find_child("Line", true, false) as Label).text == HubRules.hub_line(meta) and not HubRules.hub_line(meta).is_empty(),
		"the hub shows a line for this run count")

	# Four tabs; BASE lists every room, cheapest first. START RUN and HEAT live in the dock.
	check(HubScreen.TAB_NAMES == PackedStringArray(["BASE", "UPGRADES", "LOCKER", "LOGS"]), "the hub has 4 tabs")
	_hub.select_tab(HubScreen.Tab.BASE)
	var rows: Array[Dictionary] = _hub.items()
	var rooms: PackedStringArray = HubRules.room_ids()
	check(rows.size() == rooms.size() and rows[0]["kind"] == HubScreen.KIND_ROOM, "BASE lists the %d rooms" % rooms.size())
	var room_row: int = 0
	var start := _hub.find_child("Start", true, false) as Control
	check(start != null and start.is_visible_in_tree(), "START RUN is on screen on BASE")
	for tab: int in HubScreen.TAB_NAMES.size():
		_hub.select_tab(tab as HubScreen.Tab)
		start = _hub.find_child("Start", true, false) as Control
		check(start != null and start.is_visible_in_tree() and _hub.find_child("Heat", true, false).is_visible_in_tree(),
			"START RUN and HEAT stay on screen on %s" % HubScreen.TAB_NAMES[tab])
	check(_hub.select_heat(1) == 1 and GameState.heat_level == 1 and (_hub.find_child("Heat", true, false) as Label).text.contains(HeatRules.display_name()),
		"the dock raises the heat for the next run")
	check(_hub.select_heat(-1) == HeatRules.NO_HEAT, "and lowers it again")
	var frames: Array[Node] = _all_children(_hub).filter(func(n: Node) -> bool: return n is UiTerminalPanel or n is UiGrungeFrame)
	# Brian's reference (2026-12-15): one terminal panel holds the tabs, list, heat and START RUN.
	check(frames.size() == 1 and frames.all(func(n: Node) -> bool: return n is UiTerminalPanel),
		"the hub has one framed panel, the terminal (%d)" % frames.size())
	_hub.select_tab(HubScreen.Tab.BASE)
	check(rooms.has("workshop") and rooms.has("med_bay") and rooms.has("comms"), "the rooms are the workshop, med bay and comms")
	var locked: PackedStringArray = HubRules.locked_mods(meta)
	var workshop_mods: Array = HubRules.room("workshop")["effect"]["mods_unlocked"]
	check(not workshop_mods.is_empty() and locked.size() == workshop_mods.size(), "until the workshop is built its upgrades are locked (%s)" % ", ".join(locked))
	for mod: Variant in workshop_mods:
		check(UpgradeRules.exists(String(mod)), "the workshop's %s is an upgrade in data/mods.json" % mod)
	var probe: Dictionary = {"data_banked": 0, "rooms": ["workshop"]}
	check(HubRules.locked_mods(probe).is_empty(), "with the workshop built nothing is locked")
	# The run's upgrade picks leave the locked ones out until the workshop is built.
	var rng := RandomNumberGenerator.new()
	rng.seed = OFFER_SEED
	var offered_locked: bool = false
	var offered_unlocked: bool = false
	for _i: int in OFFER_ROLLS:
		for offer: Dictionary in UpgradeRules.offers({}, PackedStringArray(), rng, locked):
			offered_locked = offered_locked or locked.has(String(offer[UpgradeRules.OFFER_ID]))
		for offer: Dictionary in UpgradeRules.offers({}, PackedStringArray(), rng, HubRules.locked_mods(probe)):
			offered_unlocked = offered_unlocked or locked.has(String(offer[UpgradeRules.OFFER_ID]))
	check(not offered_locked, "a pick never offers a locked upgrade (%d rolls)" % OFFER_ROLLS)
	check(offered_unlocked, "with the workshop built its upgrades are offered")
	_hub.move_cursor(rooms.find("comms") + room_row)
	check(not _hub.activate() and _hub.last_message.begins_with("NEED") and not HubRules.owns_room(meta, "comms"),
		"a room you can't afford isn't built (%s)" % _hub.last_message)

	# LOGS before comms: found but encrypted.
	_hub.select_tab(HubScreen.Tab.LOGS)
	var found: int = (meta["logs_found"] as Array).size()
	check(found > 0 and _hub.items().size() == found, "LOGS lists the %d logs found so far" % found)
	check(_hub.row_text(_hub.selected()) == "ENCRYPTED LOG" and not _hub.activate(), "without comms they are encrypted")

	# Build comms with enough data.
	var cost: int = int(HubRules.room("comms")["cost"])
	var perk_cost: int = int(HubRules.perks(GameState.selected_character)[0]["cost"])
	meta["data_banked"] = cost + perk_cost
	_hub.select_tab(HubScreen.Tab.BASE)
	_hub.move_cursor(rooms.find("comms") + room_row)
	check(_hub.activate() and HubRules.owns_room(meta, "comms") and int(meta["data_banked"]) == perk_cost,
		"with enough data, E builds comms (%s)" % _hub.last_message)
	check(_hub.row_text(_hub.selected()).contains("BUILT"), "and the row says BUILT")
	check(not _hub.activate() and not GameState.buy_room("comms"), "a room is built once")

	# LOGS after comms: readable, marked read, hint shown.
	_hub.select_tab(HubScreen.Tab.LOGS)
	var log_id: String = _hub.selected()["id"]
	check(_hub.row_text(_hub.selected()).ends_with("NEW"), "a log you haven't read is marked NEW")
	check(_hub.activate() and HubRules.is_log_read(meta, log_id), "E decodes and reads it")
	check(_hub.detail_text().contains(String(HubRules.story_log(log_id)["text"])) and _hub.detail_text().contains("HINT"),
		"the log's text and a hint show")

	# UPGRADES: the perks in tree order, then the buffs; then a purchase.
	_hub.select_tab(HubScreen.Tab.UPGRADES)
	var perks: Array = HubRules.perks(GameState.selected_character)
	check(perks.size() == _hub.section_items(HubScreen.KIND_PERK).size() and perks.size() >= 8,
		"UPGRADES lists the character's %d perks" % perks.size())
	check(_hub.items().size() == perks.size() + ShopRules.buffs(GameState.selected_character).size() and _hub.items()[0]["kind"] == HubScreen.KIND_PERK,
		"then the character's buffs")
	var second: int = -1
	for i: int in perks.size():
		if not String(perks[i]["requires"]).is_empty():
			second = i
			break
	_hub.move_cursor(second)
	check(_hub.row_text(_hub.selected()).contains("LOCKED") and not _hub.activate() and _hub.last_message.begins_with("NEEDS"),
		"a perk whose requirement isn't owned is locked")
	_hub.select_tab(HubScreen.Tab.UPGRADES)
	var first_id: String = _hub.selected()["id"]
	check(_hub.activate() and HubRules.owns_perk(meta, GameState.selected_character, first_id) and int(meta["data_banked"]) == 0,
		"E buys the first perk with the data left (%s)" % _hub.last_message)

	# Everything is saved.
	GameState.load_meta()
	var saved: Dictionary = GameState.meta
	check(HubRules.owns_room(saved, "comms") and HubRules.owns_perk(saved, GameState.selected_character, first_id)
		and HubRules.is_log_read(saved, log_id) and int(saved["data_banked"]) == 0, "rooms, perks and read logs are saved")
	_hub.refresh()
	GameState.scene_changes_enabled = true


## Hub redesign phase 3: hints follow the device, rows carry colour roles, tabs carry NEW dots,
## big spends ask once, the mouse picks and uses rows and tabs, LOCKER tries looks on the pod.
func _check_input_and_feedback() -> void:
	var meta: Dictionary = GameState.meta
	var character: String = GameState.selected_character
	GameState.scene_changes_enabled = false
	_hub.select_tab(HubScreen.Tab.BASE)

	# Hints: keys, then pad buttons after a pad press; the activate word follows the tab.
	check(_hub.find_child("Hints", true, false) is HBoxContainer, "the hint strip is on screen")
	_hub.set_pad_glyphs(false)
	check(_hub.hints_text().contains(Data.text("hub", "ui.hints.keys.tabs")) and _hub.hints_text().contains("build"),
		"the hints show keys and BASE's verb (%s)" % _hub.hints_text())
	var pad_press := InputEventJoypadButton.new()
	pad_press.button_index = JOY_BUTTON_A
	pad_press.pressed = true
	_hub._input(pad_press)
	check(_hub.pad_glyphs and _hub.hints_text().contains(Data.text("hub", "ui.hints.pad.tabs")), "after a pad press they show pad buttons (%s)" % _hub.hints_text())
	_hub.select_tab(HubScreen.Tab.LOGS)
	check(_hub.hints_text().contains("read"), "LOGS's verb is read")
	var key_press := InputEventKey.new()
	key_press.keycode = KEY_W
	key_press.pressed = true
	_hub._input(key_press)
	check(not _hub.pad_glyphs and _hub.hints_text().contains(Data.text("hub", "ui.hints.keys.tabs")), "a key press brings the keys back")

	# Colour roles: a cost you can afford is amber, one you can't is red, owned is dim.
	_hub.select_tab(HubScreen.Tab.UPGRADES)
	var perk_row: Dictionary = {}
	for row: Dictionary in _hub.section_items(HubScreen.KIND_PERK):
		if _hub.spend_of(row) > 0:
			perk_row = row
			break
	check(not perk_row.is_empty(), "there is a perk to buy")
	var spend: int = _hub.spend_of(perk_row)
	meta["data_banked"] = spend - 1
	check(_hub.row_roles(perk_row)[1] == HubScreen.ROLE_CANT_AFFORD, "a cost you can't afford is red")
	meta["data_banked"] = spend
	check(_hub.row_roles(perk_row)[1] == HubScreen.ROLE_COST and _hub.tab_has_new(HubScreen.Tab.UPGRADES),
		"one you can afford is amber and UPGRADES gets a NEW dot")
	_hub.refresh()
	var dot := _hub.find_child("UPGRADES", true, false).get_node("Head/Dot") as ColorRect
	check(dot.color.a > 0.0, "the dot shows on the tab")
	var owned: Dictionary = {"kind": HubScreen.KIND_PERK, "id": _hub.items()[0]["id"]}
	check(HubRules.owns_perk(meta, character, owned["id"]) and _hub.row_roles(owned)[1] == "text_dim", "an owned perk is dim")

	# A big spend asks once: the first E only warns, the second buys.
	_hub.confirm_spend_data = spend
	_hub.move_cursor(_hub.items().find(perk_row) - _hub.cursor)
	check(not _hub.activate() and _hub.last_message.contains("AGAIN") and not HubRules.owns_perk(meta, character, perk_row["id"]),
		"a purchase of %d data asks first (%s)" % [spend, _hub.last_message])
	check(_hub.activate() and HubRules.owns_perk(meta, character, perk_row["id"]), "pressed again, it buys")
	_hub.confirm_spend_data = 0

	# The mouse: hover picks a row, a click on a tab opens it, a click on a row uses it.
	_hub.select_tab(HubScreen.Tab.LOCKER)
	_hub.point_at(1)
	check(_hub.cursor == 1, "hovering row 1 puts the cursor on it")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	(_hub.find_child("LOGS", true, false) as Control).gui_input.emit(click)
	await get_tree().process_frame
	check(_hub.current_tab == HubScreen.Tab.LOGS, "a click on LOGS opens it")
	(_hub.find_child("NextHeat", true, false) as Control).gui_input.emit(click)
	await get_tree().process_frame
	check(GameState.heat_level == 1, "a click on the heat arrow raises the heat")
	_hub.select_heat(-1)

	# LOCKER: the outfit under the cursor is tried on the pod before it's bought.
	_hub.select_section(HubScreen.KIND_OUTFIT)
	var outfits: Array = ShopRules.outfits(character)
	_hub.move_cursor(outfits.size() - 1)
	var tried: String = _hub.selected()["id"]
	check(not ShopRules.owns_outfit(meta, character, tried) and _hub.preview != null
		and String((_hub.preview.worn()["outfit"] as Dictionary).get("id", "")) == tried,
		"the pod shows the outfit under the cursor (%s)" % tried)
	meta["data_banked"] = 0
	(_hub.find_child("Row%d" % _hub.cursor, true, false) as Control).gui_input.emit(click)
	await get_tree().process_frame
	check(not ShopRules.owns_outfit(meta, character, tried) and _hub.last_message.begins_with("NEED"), "a click on the row tries to buy it")
	_hub.select_tab(HubScreen.Tab.BASE)
	check(_hub.preview.worn()["outfit"]["id"] == ShopRules.equipped_outfit(meta, character), "off LOCKER the pod shows what's worn")

	# Phase 4: the camera moves toward the pod on LOCKER and back elsewhere; slime lives in the lab.
	if _hub.preview.room_mode:
		_hub.select_tab(HubScreen.Tab.LOCKER)
		check(_hub.preview.view == Data.text("hub", "ui.tab_views.LOCKER"), "LOCKER moves the lab camera to its view")
		_hub.select_tab(HubScreen.Tab.BASE)
		check(_hub.preview.view == HubLookPreview.HUB_VIEW, "BASE moves it back to the hub view")
		var slime := _hub.preview.slime
		check(slime != null and slime.puddle_count == Data.list("lab", "slime.puddles").size()
			and slime.drip_count == Data.list("lab", "slime.drips").size(), "the slime puddles and drips are in the lab")
	GameState.scene_changes_enabled = true


## Every node under `node`, internal children too (the frames are internal).
func _all_children(node: Node) -> Array[Node]:
	var out: Array[Node] = []
	for child: Node in node.get_children(true):
		out.append(child)
		out.append_array(_all_children(child))
	return out
