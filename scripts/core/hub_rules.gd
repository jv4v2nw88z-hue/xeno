class_name HubRules
extends RefCounted
## The rules of the hub (docs/06-progression.md "Between runs") as plain functions on the meta
## dictionary (GameState.meta), so they test without scenes and move to another engine easily.
## Salvaged data (meta.data_banked) buys base rooms and character perks (data/hub.json); both are
## kept for good. Owned rooms and perks become run modifiers that RunScene applies to the player
## when a run starts (apply_to_player). Story logs (data/story.json) are found by runs, objectives,
## floors and acts and kept in meta.logs_found; the comms room decodes them. A rare few are carried
## by crew bodies in the levels ("body:<piece>", pick_body_log; data/story.json body_logs).
## Every name, cost and effect size is a placeholder (data/hub.json, data/story.json).
##
## Meta keys this owns: rooms (Array of room ids), perks (Dictionary: character id -> Array of
## perk ids), logs_found and logs_read (Arrays of log ids). GameState loads and saves them.

const HUB_FILE: String = "hub"
const STORY_FILE: String = "story"
const RUN_FILE: String = "run"
const BANK_KEY: String = "data_banked"
const ROOMS_KEY: String = "rooms"
const PERKS_KEY: String = "perks"
const LOGS_FOUND_KEY: String = "logs_found"
const LOGS_READ_KEY: String = "logs_read"
const RUNS_KEY: String = "runs"
const EFFECT_KEY: String = "effect"
const LOGS_EFFECT: String = "logs"
const MODS_EFFECT: String = "mods_unlocked"
## Story log triggers (data/story.json "found").
const FOUND_START: String = "start"
const FOUND_RUNS_PREFIX: String = "runs:"
const FOUND_OBJECTIVE_PREFIX: String = "objective:"
const FOUND_FLOOR_PREFIX: String = "floor:"
const FOUND_ACT_PREFIX: String = "act:"
## "body:<kit piece>": carried by a crew body of that piece (data/levels.json dressing.bodies);
## BodyLogTracker puts it on a body (pick_body_log), and it is found when the player takes it.
const FOUND_BODY_PREFIX: String = "body:"
const BODY_LOGS_KEY: String = "body_logs."
## Run modifiers and their neutral values. Keys ending in _add add up; keys ending in _mult multiply.
const MODIFIER_DEFAULTS: Dictionary = {
	"max_health_add": 0.0,
	"move_speed_mult": 1.0,
	"dodge_cooldown_mult": 1.0,
	"ammo_reserve_add": 0.0,
	"salvage_mult": 1.0,
}
const ADD_SUFFIX: String = "_add"
## Room effects that are not run modifiers.
const NON_MODIFIER_EFFECTS: PackedStringArray = ["logs", "mods_unlocked"]


## A fresh meta dictionary's hub keys (GameState.load_meta adds them).
static func empty_meta() -> Dictionary:
	return {ROOMS_KEY: [], PERKS_KEY: {}, LOGS_FOUND_KEY: [], LOGS_READ_KEY: []}


# --- Rooms ---------------------------------------------------------------------------------------

## Every room id in data/hub.json, cheapest first.
static func room_ids() -> PackedStringArray:
	var rooms: Dictionary = Data.section(HUB_FILE, ROOMS_KEY)
	var ids: Array = rooms.keys()
	ids.sort_custom(func(a: Variant, b: Variant) -> bool:
		return int(rooms[a]["cost"]) < int(rooms[b]["cost"]))
	return PackedStringArray(ids)


static func room(id: String) -> Dictionary:
	return Data.section(HUB_FILE, ROOMS_KEY + "." + id)


static func owns_room(meta: Dictionary, id: String) -> bool:
	return (meta.get(ROOMS_KEY, []) as Array).has(id)


static func can_buy_room(meta: Dictionary, id: String) -> bool:
	return not owns_room(meta, id) and int(meta.get(BANK_KEY, 0)) >= int(room(id)["cost"])


## Spends the room's cost and adds it to meta.rooms. False (and nothing changes) if it is owned
## already or there isn't enough data.
static func buy_room(meta: Dictionary, id: String) -> bool:
	if not can_buy_room(meta, id):
		return false
	meta[BANK_KEY] = int(meta[BANK_KEY]) - int(room(id)["cost"])
	(meta[ROOMS_KEY] as Array).append(id)
	return true


## True once a room with the "logs" effect (comms) is built.
static func has_comms(meta: Dictionary) -> bool:
	for id: String in meta.get(ROOMS_KEY, []):
		if bool((room(id).get(EFFECT_KEY, {}) as Dictionary).get(LOGS_EFFECT, false)):
			return true
	return false


## Scanner upgrades (ids of data/mods.json mods) kept out of a run's upgrade picks because the room
## that unlocks them (the workshop) isn't built yet. Agent 8's upgrade picks should skip these.
static func locked_mods(meta: Dictionary) -> PackedStringArray:
	var locked := PackedStringArray()
	for id: String in room_ids():
		if owns_room(meta, id):
			continue
		for mod: Variant in (room(id).get(EFFECT_KEY, {}) as Dictionary).get(MODS_EFFECT, []):
			if not locked.has(String(mod)):
				locked.append(String(mod))
	return locked


# --- Perks ---------------------------------------------------------------------------------------

## The perk list of a character (data/hub.json perks.<character>), empty if it has none.
static func perks(character: String) -> Array:
	if not Data.has_value(HUB_FILE, PERKS_KEY + "." + character):
		return []
	var section: Dictionary = Data.section(HUB_FILE, PERKS_KEY)
	return section[character]


static func perk(character: String, id: String) -> Dictionary:
	for entry: Dictionary in perks(character):
		if entry["id"] == id:
			return entry
	return {}


static func owned_perks(meta: Dictionary, character: String) -> Array:
	return (meta.get(PERKS_KEY, {}) as Dictionary).get(character, [])


static func owns_perk(meta: Dictionary, character: String, id: String) -> bool:
	return owned_perks(meta, character).has(id)


## The perk's requirement is owned (or it has none).
static func perk_reachable(meta: Dictionary, character: String, id: String) -> bool:
	var needs: String = String(perk(character, id).get("requires", ""))
	return needs.is_empty() or owns_perk(meta, character, needs)


static func can_buy_perk(meta: Dictionary, character: String, id: String) -> bool:
	var entry: Dictionary = perk(character, id)
	return not entry.is_empty() and not owns_perk(meta, character, id) \
		and perk_reachable(meta, character, id) and int(meta.get(BANK_KEY, 0)) >= int(entry["cost"])


static func buy_perk(meta: Dictionary, character: String, id: String) -> bool:
	if not can_buy_perk(meta, character, id):
		return false
	meta[BANK_KEY] = int(meta[BANK_KEY]) - int(perk(character, id)["cost"])
	var all: Dictionary = meta[PERKS_KEY]
	if not all.has(character):
		all[character] = []
	(all[character] as Array).append(id)
	return true


# --- Run modifiers -------------------------------------------------------------------------------

## Every run modifier (MODIFIER_DEFAULTS keys) from the owned rooms and the character's owned perks.
static func modifiers(meta: Dictionary, character: String) -> Dictionary:
	var out: Dictionary = MODIFIER_DEFAULTS.duplicate()
	var effects: Array[Dictionary] = []
	for id: String in meta.get(ROOMS_KEY, []):
		effects.append(room(id).get(EFFECT_KEY, {}))
	for id: String in owned_perks(meta, character):
		effects.append(perk(character, id).get(EFFECT_KEY, {}))
	for effect: Dictionary in effects:
		for key: String in effect:
			if NON_MODIFIER_EFFECTS.has(key):
				continue
			if not out.has(key):
				push_error("HubRules: unknown run modifier '%s' in data/hub.json" % key)
				continue
			if key.ends_with(ADD_SUFFIX):
				out[key] = float(out[key]) + float(effect[key])
			else:
				out[key] = float(out[key]) * float(effect[key])
	return out


## Applies run modifiers to a freshly spawned player (duck-typed: Player's max_health, health,
## move_speed, dodge_cooldown_s and its gun's reserve and reserve_max). Called once per run.
static func apply_to_player(player: Node, mods: Dictionary) -> void:
	if "max_health" in player and "health" in player:
		player.set("max_health", float(player.get("max_health")) + float(mods["max_health_add"]))
		player.set("health", player.get("max_health"))
	if "move_speed" in player:
		player.set("move_speed", float(player.get("move_speed")) * float(mods["move_speed_mult"]))
	if "dodge_cooldown_s" in player:
		player.set("dodge_cooldown_s", float(player.get("dodge_cooldown_s")) * float(mods["dodge_cooldown_mult"]))
	var gun: Variant = player.get("gun")
	var extra: int = roundi(float(mods["ammo_reserve_add"]))
	if gun is Object and "reserve" in gun and "reserve_max" in gun and extra != 0:
		gun.set("reserve_max", int(gun.get("reserve_max")) + extra)
		gun.set("reserve", int(gun.get("reserve")) + extra)


# --- Salvaged data -------------------------------------------------------------------------------

## Salvaged data for killing an enemy of this type (data/run.json salvage.per_kill, else default).
static func salvage_for_kill(enemy_type: String) -> int:
	var key: String = "salvage.per_kill." + enemy_type
	if Data.has_value(RUN_FILE, key):
		return Data.integer(RUN_FILE, key)
	return Data.integer(RUN_FILE, "salvage.per_kill.default")


# --- Story logs ----------------------------------------------------------------------------------

static func logs() -> Array:
	return Data.list(STORY_FILE, "logs")


static func story_log(id: String) -> Dictionary:
	for entry: Dictionary in logs():
		if entry["id"] == id:
			return entry
	return {}


## Marks as found every log whose trigger is met: "start", "runs:N" (meta.runs >= N), or one of
## triggers ("objective:<id>", "floor:<id>", "act:<n>"); never a "body:" log. Returns the ids found
## just now.
static func find_logs(meta: Dictionary, triggers: PackedStringArray = PackedStringArray()) -> PackedStringArray:
	var found: Array = meta[LOGS_FOUND_KEY]
	var fresh := PackedStringArray()
	for entry: Dictionary in logs():
		var id: String = entry["id"]
		if found.has(id):
			continue
		var how: String = entry["found"]
		# Body logs are found only by taking them off a body (find_log).
		if how.begins_with(FOUND_BODY_PREFIX):
			continue
		var met: bool = how == FOUND_START or triggers.has(how)
		if how.begins_with(FOUND_RUNS_PREFIX):
			met = int(meta.get(RUNS_KEY, 0)) >= how.trim_prefix(FOUND_RUNS_PREFIX).to_int()
		if met:
			found.append(id)
			fresh.append(id)
	return fresh


## The log a crew body of kit piece `piece` carries, or "" (most carry none): roll (0..1, the
## caller's random draw) must fall under data/story.json body_logs.chance, fewer than
## body_logs.per_run_cap bodies may carry one so far this run (carried), and the log is the first
## "body:<piece>" log not yet found and not in exclude (logs already on a body this run).
static func pick_body_log(meta: Dictionary, piece: String, roll: float, carried: int,
		exclude: PackedStringArray = PackedStringArray()) -> String:
	if carried >= Data.integer(STORY_FILE, BODY_LOGS_KEY + "per_run_cap") \
			or roll >= Data.num(STORY_FILE, BODY_LOGS_KEY + "chance"):
		return ""
	var found: Array = meta[LOGS_FOUND_KEY]
	for entry: Dictionary in logs():
		var id: String = entry["id"]
		if entry["found"] == FOUND_BODY_PREFIX + piece and not found.has(id) and not exclude.has(id):
			return id
	return ""


## Marks one log found (a log taken from a body). Returns false if it was found already or is not
## a log of data/story.json.
static func find_log(meta: Dictionary, id: String) -> bool:
	var found: Array = meta[LOGS_FOUND_KEY]
	if found.has(id) or story_log(id).is_empty():
		return false
	found.append(id)
	return true


static func is_log_read(meta: Dictionary, id: String) -> bool:
	return (meta.get(LOGS_READ_KEY, []) as Array).has(id)


## Marks a found log read. Needs comms. Returns false if it can't be read yet.
static func read_log(meta: Dictionary, id: String) -> bool:
	if not has_comms(meta) or not (meta[LOGS_FOUND_KEY] as Array).has(id):
		return false
	if not is_log_read(meta, id):
		(meta[LOGS_READ_KEY] as Array).append(id)
	return true


## The hint the comms room shows on this run count (data/story.json hints, cycling).
static func hint(meta: Dictionary) -> String:
	var hints: Array = Data.list(STORY_FILE, "hints")
	return "" if hints.is_empty() else String(hints[posmod(int(meta.get(RUNS_KEY, 0)), hints.size())])


## What the hub says when you come back (data/story.json hub_lines by run count; the last repeats).
static func hub_line(meta: Dictionary) -> String:
	var lines: Array = Data.list(STORY_FILE, "hub_lines")
	return "" if lines.is_empty() else String(lines[mini(int(meta.get(RUNS_KEY, 0)), lines.size() - 1)])
