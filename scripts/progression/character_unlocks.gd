class_name CharacterUnlocks
extends RefCounted
## Which characters the hub may pick (docs/04-characters.md "Unlocks"). PLACEHOLDER rules, from
## data/characters.json "<id>.unlock":
##   {"rule": "start"}: from the start (WARDEN-7).
##   {"rule": "bosses_defeated", "count": n}: once n act bosses have died over all runs (Ines
##     Varga: the first act boss; Subject 9: the second, standing in for "the story's midpoint").
##   {"rule": "item_found", "item": pickup id, "floor_id": floor}: once that pickup has been
##     collected in a run (Sgt. Okafor: his dog tags, placed on floor_id until found).
## A character with no "unlock" is unlocked. While data/characters.json "_unlock_all_for_playtest"
## is true every character is unlocked (the playtest default); ignore_playtest_flag turns that off
## for tests.
## Progress is kept for good in save_path (its own file beside GameState's meta, so the hub's save
## stays as it is): {"bosses_defeated": int, "items_found": [pickup ids]}. CharacterUnlockTracker
## records it during a run. Test scenes point save_path at a test file (XenoTestScene).

const DATA_FILE: String = "characters"
const UNLOCK_ALL_KEY: String = "_unlock_all_for_playtest"
const UNLOCK_KEY: String = ".unlock"
const RULE_START: String = "start"
const RULE_BOSSES: String = "bosses_defeated"
const RULE_ITEM: String = "item_found"
const KEY_BOSSES: String = "bosses_defeated"
const KEY_ITEMS: String = "items_found"
const DEFAULT_SAVE_PATH: String = "user://character_unlocks.json"
const TEST_SAVE_PATTERN: String = "user://test_character_unlocks_%s.json"

static var save_path: String = DEFAULT_SAVE_PATH
static var ignore_playtest_flag: bool = false
static var _progress: Dictionary = {}
static var _loaded_from: String = ""


## The saved progress (loaded on first use, and again when save_path changes).
static func progress() -> Dictionary:
	if _loaded_from != save_path:
		load_progress()
	return _progress


static func load_progress() -> void:
	_loaded_from = save_path
	_progress = {KEY_BOSSES: 0, KEY_ITEMS: []}
	if not FileAccess.file_exists(save_path):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(save_path))
	if not parsed is Dictionary:
		push_warning("CharacterUnlocks: %s is not a JSON object; starting fresh" % save_path)
		return
	var bosses: Variant = (parsed as Dictionary).get(KEY_BOSSES)
	if bosses is float or bosses is int:
		_progress[KEY_BOSSES] = int(bosses)
	var items: Variant = (parsed as Dictionary).get(KEY_ITEMS)
	if items is Array:
		_progress[KEY_ITEMS] = (items as Array).filter(func(id: Variant) -> bool: return id is String)


static func save_progress() -> void:
	var file := FileAccess.open(save_path, FileAccess.WRITE)
	if file == null:
		push_error("CharacterUnlocks: can't write %s (%s)" % [save_path, error_string(FileAccess.get_open_error())])
		return
	file.store_string(JSON.stringify(progress(), "  "))


## Forgets all progress and deletes the save (tests).
static func reset() -> void:
	if FileAccess.file_exists(save_path):
		DirAccess.remove_absolute(save_path)
	load_progress()


static func playtest_unlock_all() -> bool:
	return not ignore_playtest_flag and Data.has_value(DATA_FILE, UNLOCK_ALL_KEY) and Data.flag(DATA_FILE, UNLOCK_ALL_KEY)


static func is_unlocked(id: String) -> bool:
	return playtest_unlock_all() or rule_met(id)


## Whether `id`'s own unlock rule is met, whatever the playtest flag says.
static func rule_met(id: String) -> bool:
	if not Data.has_value(DATA_FILE, id + UNLOCK_KEY):
		return true
	var rule: Dictionary = Data.section(DATA_FILE, id + UNLOCK_KEY)
	match String(rule.get("rule", RULE_START)):
		RULE_START:
			return true
		RULE_BOSSES:
			return int(progress()[KEY_BOSSES]) >= int(rule.get("count", 1))
		RULE_ITEM:
			return (progress()[KEY_ITEMS] as Array).has(String(rule.get("item", "")))
	push_error("CharacterUnlocks: %s has an unknown unlock rule %s" % [id, rule])
	return false


## What it takes to unlock `id`, for the hub: "DEFEAT 1 ACT BOSS" (PLACEHOLDER wording).
static func requirement_text(id: String) -> String:
	if not Data.has_value(DATA_FILE, id + UNLOCK_KEY):
		return ""
	var rule: Dictionary = Data.section(DATA_FILE, id + UNLOCK_KEY)
	match String(rule.get("rule", RULE_START)):
		RULE_BOSSES:
			var count: int = int(rule.get("count", 1))
			return "DEFEAT %d ACT BOSS%s" % [count, "" if count == 1 else "ES"]
		RULE_ITEM:
			return "FIND HIS DOG TAGS IN A RUN"
	return ""


static func record_boss_defeated() -> void:
	progress()[KEY_BOSSES] = int(progress()[KEY_BOSSES]) + 1
	save_progress()


## Records that `item` was found. Returns false if it was found before.
static func record_item_found(item: String) -> bool:
	var items: Array = progress()[KEY_ITEMS]
	if items.has(item):
		return false
	items.append(item)
	save_progress()
	return true


## The unlock items of characters not yet found, keyed by the floor each lies on.
static func items_for_floor(floor_id: String) -> PackedStringArray:
	var out := PackedStringArray()
	for id: String in Data.entries(DATA_FILE):
		if not Data.has_value(DATA_FILE, id + UNLOCK_KEY):
			continue
		var rule: Dictionary = Data.section(DATA_FILE, id + UNLOCK_KEY)
		if String(rule.get("rule", "")) != RULE_ITEM or String(rule.get("floor_id", "")) != floor_id:
			continue
		var item: String = String(rule.get("item", ""))
		if not item.is_empty() and not (progress()[KEY_ITEMS] as Array).has(item):
			out.append(item)
	return out


## Whether `pickup_id` is some character's unlock item.
static func is_unlock_item(pickup_id: String) -> bool:
	for id: String in Data.entries(DATA_FILE):
		if not Data.has_value(DATA_FILE, id + UNLOCK_KEY):
			continue
		var rule: Dictionary = Data.section(DATA_FILE, id + UNLOCK_KEY)
		if String(rule.get("rule", "")) == RULE_ITEM and String(rule.get("item", "")) == pickup_id:
			return true
	return false
