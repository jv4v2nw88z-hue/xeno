extends XenoTestScene
## Test: the between-acts loadout screen on its own (LoadoutScreen, data/loadout.json, PLACEHOLDER
## text). For each of the four characters and each heat level it opens on a RunSave-shaped snapshot
## and shows: ACT N CLEARED and the next act; the dotted portrait; the name, role, health, ammo with
## the weapon's name, the character's own scanner line (heat for WARDEN-7, battery for Ines, none
## for the battery-free two), decoys, salvaged data and the heat level; the three kit lines; the
## story upgrade under PERMANENT UPGRADES (tagged STORY) with the hub's rooms and perks; the picked
## upgrades in mods.json picks.max_held slots with their levels, the rest EMPTY SLOT. It pauses the
## game while open; CONTINUE and SAVE emit their signals, close it and unpause; 1 / 2 and
## arrows + Enter work from the keyboard.
## Play (F6): the screen for WARDEN-7 (1 / 2 close it).

const CHARACTERS: Array[String] = ["warden_7", "ines_varga", "okafor", "subject_9"]
const WEAPONS: Dictionary[String, String] = {
	"warden_7": "assault_rifle", "ines_varga": "nail_gun", "okafor": "pump_shotgun", "subject_9": "bolt_pistol",
}
const PICKED: Dictionary[String, int] = {"longer_range": 2, "echo": 1}
const STORY_MOD: String = "auto_scanner"
const ROOM: String = "workshop"
const CLEARED_ACT: int = 1
const NEXT_FLOOR: String = "crew_quarters_01"
const DATA_HELD: int = 37
const SETTLE_FRAMES: int = 3

var _screen: LoadoutScreen
var _continued: int = 0
var _paused: int = 0


func setup() -> void:
	_screen = LoadoutScreen.new()
	add_child(_screen)
	_screen.continue_chosen.connect(func() -> void: _continued += 1)
	_screen.pause_chosen.connect(func() -> void: _paused += 1)
	if not is_headless():
		_screen.open.call_deferred(_snapshot("warden_7"))


func run_checks() -> void:
	await get_tree().process_frame
	check(not _screen.is_open() and _screen.layer == Data.integer("loadout", "ui.canvas_layer"),
		"the screen starts closed, on its canvas layer")
	GameState.meta[HubRules.ROOMS_KEY] = [ROOM]
	for id: String in CHARACTERS:
		await _check_character(id)
	await _check_heat_levels()
	await _check_choices()
	HeatRules.set_level(0)


func _snapshot(id: String) -> Dictionary:
	var levels: Dictionary = PICKED.duplicate()
	levels[STORY_MOD] = 1
	return {
		RunSave.KEY_VERSION: RunSave.VERSION,
		RunSave.KEY_FLOOR: NEXT_FLOOR,
		RunSave.KEY_ACT: ActRules.act_of(NEXT_FLOOR),
		RunSave.KEY_CLEARED_ACT: CLEARED_ACT,
		RunSave.KEY_CHARACTER: id,
		RunSave.KEY_HEAT_LEVEL: HeatRules.level(),
		RunSave.KEY_PLAYER: {
			"health": 42.0, "max_health": 100.0, "weapon": WEAPONS[id], "magazine": 7, "reserve": 21,
			"battery_pct": 63.0, "battery_max": 100.0, "heat": 25.0, "heat_max": 100.0, "decoys": 2,
		},
		RunSave.KEY_UPGRADES: {"levels": levels, "story": [STORY_MOD], "pick_pending": true},
		RunSave.KEY_STATS: {"data": DATA_HELD},
	}


func _check_character(id: String) -> void:
	var save: Dictionary = _snapshot(id)
	_screen.open(save)
	await get_tree().process_frame
	check(_screen.is_open() and get_tree().paused, "%s: the screen opens and pauses the game" % id)
	var next_act: int = int(save[RunSave.KEY_ACT])
	check((_screen.get_node("Loadout") as Control).find_child("Title", true, false).get("text") == Data.text("loadout", "text.title") % CLEARED_ACT
		and _screen.continue_text() == Data.text("loadout", "text.continue") % next_act,
		"%s: ACT %d CLEARED, and CONTINUE TO ACT %d" % [id, CLEARED_ACT, next_act])
	check(_screen.portrait.dot_count() > 0, "%s: a dotted portrait (%d dots)" % [id, _screen.portrait.dot_count()])
	var text: String = _screen.character_text()
	var name: String = Data.text("characters", id + ".display_name")
	var weapon: String = Data.text("weapons", WEAPONS[id] + ".display_name")
	check(text.contains(name) and text.contains(Data.text("loadout", "characters.%s.role" % id)),
		"%s: name and role (%s)" % [id, name])
	check(text.contains(Data.text("loadout", "text.health") % [42, 100]) and text.contains(Data.text("loadout", "text.ammo") % [7, 21, weapon]),
		"%s: health and ammo with the %s" % [id, weapon])
	var scanner: String = Data.text("characters", id + ".scanner")
	var scanner_line: String = Data.text("loadout", "text.heat_scanner") % 25 if scanner == "heat" \
		else (Data.text("loadout", "text.battery") % 63 if scanner == "battery" else Data.text("loadout", "text.no_battery"))
	check(text.contains(scanner_line), "%s: its own scanner line (%s)" % [id, scanner_line])
	check(text.contains(Data.text("loadout", "text.decoys") % 2) and text.contains(Data.text("loadout", "text.data") % DATA_HELD)
		and text.contains(Data.text("loadout", "text.pick_waiting")), "%s: decoys, salvaged data and the waiting pick" % id)
	var kit: String = _screen.kit_text()
	var all_kit: bool = true
	for line: String in Data.texts("loadout", "characters.%s.kit" % id):
		all_kit = all_kit and kit.contains(line)
	check(all_kit and Data.texts("loadout", "characters.%s.kit" % id).size() == 3, "%s: its three kit lines" % id)
	var permanent: String = _screen.permanent_text()
	check(permanent.contains(UpgradeRules.display_name(STORY_MOD)) and permanent.contains(Data.text("loadout", "text.story_tag"))
		and permanent.contains(String(HubRules.room(ROOM)["name"]).to_upper()),
		"%s: the story upgrade (tagged) and the built room are permanent" % id)
	var max_held: int = Data.integer("mods", "picks.max_held")
	check(_screen.slot_count() == max_held and _screen.empty_slot_count() == max_held - PICKED.size(),
		"%s: %d slots, %d empty" % [id, _screen.slot_count(), _screen.empty_slot_count()])
	check(_screen.slots_heading() == Data.text("loadout", "text.slots_heading") % [PICKED.size(), max_held],
		"%s: the heading counts %d / %d" % [id, PICKED.size(), max_held])
	var slots: String = " | ".join(_screen.slot_texts())
	var levels_shown: bool = true
	for mod: String in PICKED:
		levels_shown = levels_shown and slots.contains(UpgradeRules.display_name(mod)) \
			and slots.contains(Data.text("loadout", "text.level") % [PICKED[mod], UpgradeRules.max_level(mod)])
	check(levels_shown and not slots.contains(UpgradeRules.display_name(STORY_MOD)),
		"%s: picked upgrades with their levels fill slots, the story one doesn't (%s)" % [id, slots])
	_screen.close()
	check(not _screen.is_open() and not get_tree().paused, "%s: closing unpauses" % id)


func _check_heat_levels() -> void:
	var ok: bool = true
	for level: int in HeatRules.levels():
		HeatRules.set_level(level)
		_screen.open(_snapshot("okafor"))
		ok = ok and _screen.character_text().contains(Data.text("loadout", "text.run_heat") % HeatRules.display_name())
		_screen.close()
	check(ok, "every heat level shows its name (%d levels)" % HeatRules.levels().size())


func _check_choices() -> void:
	_screen.open(_snapshot("warden_7"))
	_screen.choose_continue()
	check(_continued == 1 and not _screen.is_open() and not get_tree().paused, "CONTINUE closes, unpauses and is sent once")
	_screen.choose_continue()
	check(_continued == 1, "a closed screen sends nothing")
	_screen.open(_snapshot("warden_7"))
	_screen.choose_pause()
	check(_paused == 1 and not _screen.is_open() and not get_tree().paused, "SAVE AND RETURN closes, unpauses and is sent once")
	_screen.open(_snapshot("ines_varga"))
	await get_tree().process_frame
	_press(KEY_2)
	await wait_frames(SETTLE_FRAMES)
	check(_paused == 2 and not _screen.is_open(), "key 2 saves")
	_screen.open(_snapshot("ines_varga"))
	await get_tree().process_frame
	_press(KEY_1)
	await wait_frames(SETTLE_FRAMES)
	check(_continued == 2 and not _screen.is_open(), "key 1 continues")
	_screen.open(_snapshot("subject_9"))
	await get_tree().process_frame
	_press(KEY_DOWN)
	await get_tree().process_frame
	check(_screen.pause_button.has_focus(), "down moves to SAVE AND RETURN TO HUB")
	_press(KEY_ENTER)
	await wait_frames(SETTLE_FRAMES)
	check(_paused == 3 and not _screen.is_open(), "Enter on it saves")


func _press(key: Key) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.pressed = pressed
		Input.parse_input_event(event)
	Input.flush_buffered_events()


func wait_frames(count: int) -> void:
	for _i: int in count:
		await get_tree().process_frame
