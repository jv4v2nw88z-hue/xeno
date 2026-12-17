class_name RunSave
extends RefCounted
## A run paused between acts (the loadout screen's SAVE AND RETURN TO HUB, docs/contracts.md
## "Loadout and paused runs"). Engine-light: plain dictionaries, JSON on disk.
##   capture(run, next_floor): everything needed to pick the run up again at the first floor of the
##     next act: the character, the heat level, the player (health, weapon, magazine and reserve,
##     battery, scanner heat, decoys), the build (RunUpgrades: levels, story ids, pick
##     counters, its random generator's seed and state), the run's stats (time, kills, salvaged data
##     and its sources, pulses, pickups, damage, floors, logs) and the floors cleared. The same
##     dictionary is what the LoadoutScreen shows.
##   restore(run, save): puts it back onto a freshly loaded RunScene, after GameState.begin_run and
##     the hub's modifiers (so health and reserve are capped by this run's maximums).
##   write(path, save) / read(path) / is_valid(save): the file. One saved run at a time.
## Timed power-ups, survey beacons (they refill each room) and flares, and the story banner of a floor just finished are not
## kept: an act ends on a cleared boss floor, where they have run out or done their job.

const VERSION: int = 1
const KEY_VERSION: String = "version"
const KEY_FLOOR: String = "floor"
const KEY_ACT: String = "act"
const KEY_CLEARED_ACT: String = "cleared_act"
const KEY_CHARACTER: String = "character"
const KEY_HEAT_LEVEL: String = "heat_level"
const KEY_PLAYER: String = "player"
const KEY_UPGRADES: String = "upgrades"
const KEY_STATS: String = "stats"
const KEY_FLOORS_CLEARED: String = "floors_cleared"
const KEY_SAVED_AT: String = "saved_at"
const LEVELS_FILE: String = "levels"
const CHARACTERS_FILE: String = "characters"
const WEAPONS_FILE: String = "weapons"
const UPGRADES_NODE: String = "Upgrades"
const PLAYER_NODE: String = "Player"


## The state of `run` for a pick-up at `next_floor` (the next act's first floor).
static func capture(run: Node, next_floor: String) -> Dictionary:
	var player := run.get_node_or_null(PLAYER_NODE) as Player
	var cleared_act: int = ActRules.act_of(run.call(&"current_floor_id")) if run.has_method(&"current_floor_id") else ActRules.current_act
	var save: Dictionary = {
		KEY_VERSION: VERSION,
		KEY_FLOOR: next_floor,
		KEY_ACT: ActRules.act_of(next_floor),
		KEY_CLEARED_ACT: cleared_act,
		KEY_CHARACTER: player.character_id if player != null else GameState.selected_character,
		KEY_HEAT_LEVEL: GameState.heat_level,
		KEY_PLAYER: _capture_player(player),
		KEY_UPGRADES: _capture_upgrades(find_upgrades(run)),
		KEY_STATS: _capture_stats(),
		KEY_FLOORS_CLEARED: int(run.get(&"floors_cleared")) if "floors_cleared" in run else GameState.run_floors,
		KEY_SAVED_AT: Time.get_datetime_string_from_system(),
	}
	return save


## Puts a captured run back. Call once, after GameState.begin_run and HubRules.apply_to_player.
static func restore(run: Node, save: Dictionary) -> void:
	_restore_stats(save.get(KEY_STATS, {}))
	if "floors_cleared" in run:
		run.set(&"floors_cleared", int(save.get(KEY_FLOORS_CLEARED, 0)))
	_restore_player(run.get_node_or_null(PLAYER_NODE) as Player, save.get(KEY_PLAYER, {}))
	_restore_upgrades(find_upgrades(run), save.get(KEY_UPGRADES, {}))


## The run scene's RunUpgrades (its "Upgrades" child, or any RunUpgrades child), or null.
static func find_upgrades(run: Node) -> RunUpgrades:
	var named := run.get_node_or_null(UPGRADES_NODE)
	if named is RunUpgrades:
		return named as RunUpgrades
	for child: Node in run.get_children():
		if child is RunUpgrades:
			return child as RunUpgrades
	return null


## True if `save` is a run this build can pick up: the right version, a known floor and character.
static func is_valid(save: Dictionary) -> bool:
	if int(save.get(KEY_VERSION, 0)) != VERSION:
		return false
	var floor_id: String = str(save.get(KEY_FLOOR, ""))
	var character: String = str(save.get(KEY_CHARACTER, ""))
	if floor_id.is_empty() or not Data.has_value(LEVELS_FILE, "floors." + floor_id):
		return false
	return not character.is_empty() and Data.entries(CHARACTERS_FILE).has(character)


static func write(path: String, save: Dictionary) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("RunSave: can't write %s (%s)" % [path, error_string(FileAccess.get_open_error())])
		return false
	file.store_string(JSON.stringify(save, "  "))
	return true


## The saved run at `path`, or {} when there is none or it can't be picked up.
static func read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	# JSON.parse (not parse_string), so a broken file is quietly ignored, not reported as an error.
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK:
		return {}
	var parsed: Variant = json.data
	if parsed is Dictionary and is_valid(parsed):
		return parsed
	return {}


static func _capture_player(player: Player) -> Dictionary:
	if player == null:
		return {}
	var out: Dictionary = {
		"health": player.health,
		"max_health": player.max_health,
	}
	if player.gun != null:
		out["weapon"] = player.gun.weapon_id
		out["magazine"] = player.gun.magazine
		out["reserve"] = player.gun.reserve
		out["reserve_max"] = player.gun.reserve_max
		out["magazine_size"] = player.gun.magazine_size
	if player.emitter != null:
		out["battery_pct"] = player.emitter.battery_pct
		out["battery_max"] = player.emitter.battery_max
	if player.heat != null:
		out["heat"] = player.heat.heat
		out["heat_max"] = player.heat.heat_max
	if player.power_ups != null:
		out["decoys"] = player.power_ups.decoys
	if player.hand_flares != null:
		out["flares"] = player.hand_flares.carried
	if player.abilities != null:
		out["ability"] = player.abilities.kind
	return out


static func _restore_player(player: Player, saved: Dictionary) -> void:
	if player == null or saved.is_empty():
		return
	if player.gun != null and saved.has("weapon"):
		var weapon: String = str(saved["weapon"])
		if weapon != player.gun.weapon_id:
			# A weapon found in the run: load it with the hub's reserve bonus kept.
			var extra: int = player.gun.reserve_max - Data.integer(WEAPONS_FILE, player.gun.weapon_id + ".reserve_max")
			player.gun.load_weapon(weapon)
			player.gun.reserve_max += extra
		player.gun.magazine = clampi(int(saved.get("magazine", player.gun.magazine)), 0, player.gun.magazine_size)
		player.gun.reserve = clampi(int(saved.get("reserve", player.gun.reserve)), 0, player.gun.reserve_max)
	player.health = clampf(float(saved.get("health", player.health)), 1.0, player.max_health)
	if player.emitter != null and saved.has("battery_pct"):
		player.emitter.battery_pct = clampf(float(saved["battery_pct"]), 0.0, player.emitter.battery_max)
	if player.heat != null and saved.has("heat"):
		# Set, not added: restoring never starts an overheat.
		player.heat.heat = clampf(float(saved["heat"]), 0.0, player.heat.heat_max)
	if player.power_ups != null and saved.has("decoys"):
		player.power_ups.decoys = 0
		player.power_ups.add_decoys(int(saved["decoys"]))
	if player.hand_flares != null and saved.has("flares"):
		player.hand_flares.set_carried(int(saved["flares"]))


static func _capture_upgrades(upgrades: RunUpgrades) -> Dictionary:
	if upgrades == null:
		return {}
	var levels: Dictionary = {}
	for id: String in upgrades.levels:
		levels[id] = upgrades.levels[id]
	return {
		"levels": levels,
		"story": Array(upgrades.story),
		"floors_cleared": upgrades.floors_cleared,
		"next_pick_at": upgrades.next_pick_at,
		"pick_pending": upgrades.pick_pending,
		"picks_taken": upgrades.picks_taken,
		# 64-bit: kept as text, a JSON number would lose digits.
		"rng_seed": str(upgrades.rng.seed),
		"rng_state": str(upgrades.rng.state),
	}


static func _restore_upgrades(upgrades: RunUpgrades, saved: Dictionary) -> void:
	if upgrades == null or saved.is_empty():
		return
	upgrades.levels.clear()
	var levels: Variant = saved.get("levels", {})
	if levels is Dictionary:
		for id: Variant in levels:
			if UpgradeRules.exists(str(id)):
				upgrades.levels[str(id)] = clampi(int(levels[id]), 1, UpgradeRules.max_level(str(id)))
	upgrades.story = PackedStringArray()
	for id: Variant in saved.get("story", []):
		if upgrades.levels.has(str(id)):
			upgrades.story.append(str(id))
	# Story upgrades kept between runs that were earned after this run was saved (none today) stay too.
	for id: String in RunUpgrades.saved_story_upgrades():
		if Data.flag(RunUpgrades.DATA_FILE, "story.kept_between_runs") and UpgradeRules.is_built(id) and not upgrades.levels.has(id):
			upgrades.levels[id] = 1
			upgrades.story.append(id)
	upgrades.floors_cleared = int(saved.get("floors_cleared", upgrades.floors_cleared))
	upgrades.next_pick_at = int(saved.get("next_pick_at", upgrades.next_pick_at))
	upgrades.pick_pending = bool(saved.get("pick_pending", false))
	upgrades.picks_taken = int(saved.get("picks_taken", 0))
	if saved.has("rng_seed"):
		upgrades.rng.seed = str(saved["rng_seed"]).to_int()
	if saved.has("rng_state"):
		upgrades.rng.state = str(saved["rng_state"]).to_int()
	upgrades.apply()


static func _capture_stats() -> Dictionary:
	return {
		"time_s": GameState.run_time_s,
		"kills": GameState.run_kills,
		"data": GameState.run_data,
		"pulses": GameState.run_pulses,
		"pickups": GameState.run_pickups,
		"damage": GameState.run_damage,
		"floors": GameState.run_floors,
		"data_sources": GameState.run_data_sources.duplicate(),
		"logs_found": Array(GameState.run_logs_found),
		"body_logs": GameState.run_body_logs,
		"run_act": GameState.run_act,
	}


static func _restore_stats(saved: Dictionary) -> void:
	if saved.is_empty():
		return
	GameState.run_time_s = float(saved.get("time_s", 0.0))
	GameState.run_kills = int(saved.get("kills", 0))
	GameState.run_data = int(saved.get("data", 0))
	GameState.run_pulses = int(saved.get("pulses", 0))
	GameState.run_pickups = int(saved.get("pickups", 0))
	GameState.run_damage = float(saved.get("damage", 0.0))
	GameState.run_floors = int(saved.get("floors", 0))
	var sources: Variant = saved.get("data_sources", {})
	if sources is Dictionary:
		for key: Variant in sources:
			GameState.run_data_sources[str(key)] = int(sources[key])
	GameState.run_logs_found = PackedStringArray()
	for id: Variant in saved.get("logs_found", []):
		GameState.run_logs_found.append(str(id))
	GameState.run_body_logs = int(saved.get("body_logs", 0))
	GameState.run_act = int(saved.get("run_act", 0))
