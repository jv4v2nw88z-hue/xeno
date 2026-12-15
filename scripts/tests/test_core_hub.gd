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


func _check_rooms_perks_logs() -> void:
	var meta: Dictionary = GameState.meta
	GameState.scene_changes_enabled = false
	GameState.selected_character = GameState.DEFAULT_CHARACTER
	_hub.refresh()
	check((_hub.find_child("Line", true, false) as Label).text == HubRules.hub_line(meta) and not HubRules.hub_line(meta).is_empty(),
		"the hub shows a line for this run count")

	# BASE: START RUN first, then every room, cheapest first.
	_hub.select_tab(HubScreen.Tab.BASE)
	var rows: Array[Dictionary] = _hub.items()
	var rooms: PackedStringArray = HubRules.room_ids()
	check(rows.size() == rooms.size() + 2 and rows[0]["kind"] == HubScreen.KIND_START and rows[1]["kind"] == HubScreen.KIND_HEAT,
		"BASE lists START RUN, HEAT and %d rooms" % rooms.size())
	var room_row: int = rows.size() - rooms.size()
	_hub.move_cursor(1)
	check(_hub.activate() and GameState.heat_level == 1 and _hub.row_text(_hub.selected()).contains(HeatRules.display_name().to_upper()),
		"E on HEAT raises the heat for the next run")
	for _i: int in HeatRules.max_level():
		_hub.activate()
	check(GameState.heat_level == HeatRules.NO_HEAT, "past the top level the heat goes back to none")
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
	check(_hub.row_text(_hub.selected()).contains("(NEW)"), "a log you haven't read is marked NEW")
	check(_hub.activate() and HubRules.is_log_read(meta, log_id), "E decodes and reads it")
	check(_hub.detail_text().contains(String(HubRules.story_log(log_id)["text"])) and _hub.detail_text().contains("HINT"),
		"the log's text and a hint show")

	# PERKS: tree order, then a purchase.
	_hub.select_tab(HubScreen.Tab.PERKS)
	var perks: Array = HubRules.perks(GameState.selected_character)
	check(perks.size() == _hub.items().size() and perks.size() >= 8, "PERKS lists the character's %d perks" % perks.size())
	var second: int = -1
	for i: int in perks.size():
		if not String(perks[i]["requires"]).is_empty():
			second = i
			break
	_hub.move_cursor(second)
	check(_hub.row_text(_hub.selected()).contains("LOCKED") and not _hub.activate() and _hub.last_message.begins_with("NEEDS"),
		"a perk whose requirement isn't owned is locked")
	_hub.select_tab(HubScreen.Tab.PERKS)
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
