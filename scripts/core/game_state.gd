extends Node
## Autoload "GameState". State that outlives a single scene: the F1 debug reveal, the run under way,
## and what carries over between runs (meta progress, saved as JSON at meta_path).
##
## The run loop (docs/02-core-loop.md), prototype version: the hub (scenes/hub/hub.tscn) calls
## start_run(), which loads the run scene; RunScene calls begin_run(). Dying ends the run
## (Events.player_died -> end_run): salvaged data is banked and saved, the build is lost (the next
## run starts from scratch), and Events.run_ended carries the summary. return_to_hub() goes back.
## Test scenes are not runs (run_state NONE): there, R still restarts the scene.
## A cleared run (the run's last floor done and an ending picked, EndingScreen) calls
## end_run(true, ending_id): the ending's data_bonus is added, and the meta save records the win,
## the ending seen, the character it was cleared with and the highest heat cleared. The heat level
## (heat_level, HeatRules) scales the run's salvaged data by HeatRules.data_mult() at the end.
## Paused runs (the loadout screen between acts): pause_run(save) writes a RunSave snapshot to
## run_save_path and goes to the hub without ending the run; resume_run() takes it back (once) and
## loads the run scene, which restores it (take_resume, RunSave.restore).
##
## Salvaged data (docs/06-progression.md; amounts in data/run.json "salvage", all placeholders):
## kills (by enemy type), floor objectives, finished floors and a cleared act earn it, times the
## run's salvage_mult (perks). Dying keeps death_keep_fraction of it. The hub spends it on rooms and
## perks (HubRules, data/hub.json); owned rooms and perks become run modifiers (active_modifiers)
## that RunScene applies to the player. Story logs (data/story.json) found in a run are kept even
## on death (Events.story_log_found).

enum RunState { NONE, RUNNING, ENDED }

const RUN_FILE: String = "run"
const HUB_SCENE: String = "res://scenes/hub/hub.tscn"
const TITLE_SCENE: String = "res://scenes/ui/title_screen.tscn"
const RUN_SCENE: String = "res://scenes/run/run_pump_halls_01.tscn"
const DEFAULT_META_PATH: String = "user://meta.json"
## The one run paused between acts (RunSave, the loadout screen's SAVE AND RETURN TO HUB).
const DEFAULT_RUN_SAVE_PATH: String = "user://run_save.json"
const DEFAULT_CHARACTER: String = "warden_7"
const META_KEYS: PackedStringArray = ["runs", "data_banked", "best_time_s", "total_kills", "wins", "best_heat"]
## Story upgrades unlocked for good (RunUpgrades, data/mods.json story): a list of upgrade ids.
const META_STORY_UPGRADES: String = "story_upgrades"
## Ending ids reached at least once (data/endings.json), and the characters a run was cleared with.
const META_ENDINGS_SEEN: String = "endings_seen"
const META_CLEARED_WITH: String = "cleared_characters"
const META_LISTS: PackedStringArray = [META_STORY_UPGRADES, META_ENDINGS_SEEN, META_CLEARED_WITH]
const ENDINGS_FILE: String = "endings"
const SALVAGE_KEY: String = "salvage."
const LEVELS_FILE: String = "levels"
## Where a run's salvaged data came from (summary "data_sources").
const SOURCE_KILLS: String = "kills"
const SOURCE_OBJECTIVES: String = "objectives"
const SOURCE_FLOORS: String = "floors"
const SOURCE_ACT: String = "act"

var debug_reveal: bool = false

## The character chosen in the hub: a top-level key of data/characters.json. The player reads it
## when it spawns. The default is the first playable character.
var selected_character: String = DEFAULT_CHARACTER
## The heat level picked in the hub (HeatRules, data/heat.json); 0 = no heat. Kept for the session.
var heat_level: int = 0

var run_state: RunState = RunState.NONE
var run_time_s: float = 0.0
var run_kills: int = 0
var run_data: int = 0
## Scans this run: lidar pulses (Events.pulse_emitted) and Okafor's tracker pings (Events.tracker_pinged).
var run_pulses: int = 0
var run_pickups: int = 0
var run_damage: float = 0.0
## Floors finished this run (RunScene counts them).
var run_floors: int = 0
## Salvaged data earned this run, by source (SOURCE_* keys).
var run_data_sources: Dictionary = {}
## Story logs found this run (ids of data/story.json logs).
var run_logs_found: PackedStringArray = PackedStringArray()
## Crew bodies that carried a story log this run (BodyLogTracker; HubRules.pick_body_log's cap).
var run_body_logs: int = 0
## The act of the last floor finished this run (data/levels.json floors.<id>.act), 0 if none.
var run_act: int = 0
## Run modifiers from the hub's rooms and perks (HubRules.MODIFIER_DEFAULTS keys), set by begin_run.
var active_modifiers: Dictionary = HubRules.MODIFIER_DEFAULTS.duplicate()
## The summary of the run that ended last (Events.run_ended).
var last_summary: Dictionary = {}

## Progress kept between runs: runs, data_banked, best_time_s, total_kills, story_upgrades, the
## hub's rooms, perks, logs_found and logs_read (HubRules), and the shop's outfits, skins and buff
## levels (ShopRules).
var meta: Dictionary = {}
var meta_path: String = DEFAULT_META_PATH
var run_save_path: String = DEFAULT_RUN_SAVE_PATH
## A saved run being picked up: set by resume_run(), taken by the next RunScene (take_resume()).
var _resume: Dictionary = {}
## Tests turn this off: start_run() / return_to_hub() then only record the scene they asked for.
var scene_changes_enabled: bool = true
var last_scene_request: String = ""


func _ready() -> void:
	Events.enemy_killed.connect(_on_enemy_killed)
	Events.player_died.connect(_on_player_died)
	Events.player_damaged.connect(_on_player_damaged)
	Events.pulse_emitted.connect(_on_pulse_emitted)
	Events.tracker_pinged.connect(_on_tracker_pinged)
	Events.pickup_collected.connect(_on_pickup_collected)
	Events.objective_completed.connect(_on_objective_completed)
	Events.floor_completed.connect(_on_floor_completed)
	load_meta()
	# The player's saved settings (user://settings.json) apply from the first frame: the Settings
	# autoload does it.


func _process(delta: float) -> void:
	if run_state == RunState.RUNNING:
		run_time_s += delta


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"debug_reveal"):
		set_debug_reveal(not debug_reveal)


func set_debug_reveal(enabled: bool) -> void:
	debug_reveal = enabled
	Events.debug_reveal_changed.emit(enabled)


func is_in_run() -> bool:
	return run_state != RunState.NONE


## From the hub: load the run scene (which calls begin_run).
func start_run() -> void:
	_change_scene(RUN_SCENE)


## A run starts with nothing: no data, no build. Called by the run scene when it loads. The hub's
## rooms and perks for `character` (default: selected_character) become active_modifiers.
func begin_run(character: String = "") -> void:
	run_state = RunState.RUNNING
	run_time_s = 0.0
	run_kills = 0
	run_data = 0
	run_pulses = 0
	run_pickups = 0
	run_damage = 0.0
	run_floors = 0
	run_data_sources = {SOURCE_KILLS: 0, SOURCE_OBJECTIVES: 0, SOURCE_FLOORS: 0, SOURCE_ACT: 0}
	run_logs_found = PackedStringArray()
	run_body_logs = 0
	run_act = 0
	var who: String = selected_character if character.is_empty() else character
	active_modifiers = HubRules.modifiers(meta, who)
	# The shop's salvage buffs multiply in (ShopRules.merge_modifiers).
	ShopRules.merge_modifiers(active_modifiers, meta, who)
	Events.run_started.emit()


## Ends the run under way: banks its data, saves, and sends the summary. cleared is true when the
## player finished the run's last floor, false when they died. ending_id: the ending picked at the
## core (data/endings.json), "" for none.
func end_run(cleared: bool = false, ending_id: String = "") -> void:
	if run_state != RunState.RUNNING:
		return
	run_state = RunState.ENDED
	var ending_bonus: int = 0
	if cleared:
		meta["wins"] = int(meta["wins"]) + 1
		meta["best_heat"] = maxi(int(meta["best_heat"]), heat_level)
		_add_to_list(META_CLEARED_WITH, selected_character)
		if not ending_id.is_empty():
			_add_to_list(META_ENDINGS_SEEN, ending_id)
			ending_bonus = Data.integer(ENDINGS_FILE, "endings.%s.data_bonus" % ending_id)
	var heat_bonus: int = roundi(run_data * (HeatRules.data_mult() - 1.0))
	run_data += heat_bonus + ending_bonus
	var kept: int = run_data if cleared else floori(run_data * Data.num(RUN_FILE, SALVAGE_KEY + "death_keep_fraction"))
	meta["runs"] = int(meta["runs"]) + 1
	meta["data_banked"] = int(meta["data_banked"]) + kept
	# "runs:N" logs: the hub changes after each run.
	_find_logs(PackedStringArray([]))
	meta["total_kills"] = int(meta["total_kills"]) + run_kills
	meta["best_time_s"] = maxf(float(meta["best_time_s"]), run_time_s)
	save_meta()
	last_summary = {
		"run": int(meta["runs"]),
		"time_s": run_time_s,
		"kills": run_kills,
		"data": run_data,
		"data_kept": kept,
		"data_banked": int(meta["data_banked"]),
		"data_sources": run_data_sources.duplicate(),
		"logs_found": Array(run_logs_found),
		"pulses": run_pulses,
		"pickups": run_pickups,
		"damage_taken": run_damage,
		"cleared": cleared,
		"floors": run_floors,
		"ending": ending_id,
		"ending_bonus": ending_bonus,
		"heat": heat_level,
		"heat_bonus": heat_bonus,
	}
	Events.run_ended.emit(last_summary)


## The run paused between acts, waiting in run_save_path ({} when there is none).
func saved_run() -> Dictionary:
	return RunSave.read(run_save_path)


func has_saved_run() -> bool:
	return not saved_run().is_empty()


## The loadout screen's SAVE AND RETURN TO HUB: writes `save` (RunSave.capture) and goes back to the
## hub. Nothing is banked and no summary is sent: the run (its data too) waits for resume_run().
## Returns false if no run is under way or the file can't be written.
func pause_run(save: Dictionary) -> bool:
	if run_state != RunState.RUNNING or not RunSave.write(run_save_path, save):
		return false
	run_state = RunState.NONE
	Events.run_paused.emit(str(save.get(RunSave.KEY_FLOOR, "")))
	_change_scene(HUB_SCENE)
	return true


## The hub's RESUME RUN: takes the saved run (the file is removed, so a run is picked up once),
## sets its character and heat level, and loads the run scene, which restores the rest
## (take_resume()). Returns false if there is no saved run.
func resume_run() -> bool:
	var save: Dictionary = saved_run()
	if save.is_empty():
		return false
	discard_saved_run()
	selected_character = str(save[RunSave.KEY_CHARACTER])
	HeatRules.set_level(int(save.get(RunSave.KEY_HEAT_LEVEL, 0)))
	_resume = save
	_change_scene(RUN_SCENE)
	return true


## RunScene: the saved run to restore, once ({} for a new run).
func take_resume() -> Dictionary:
	var save: Dictionary = _resume
	_resume = {}
	return save


## Drops the saved run (a new run started over it, or it was picked up).
func discard_saved_run() -> void:
	if FileAccess.file_exists(run_save_path):
		DirAccess.remove_absolute(run_save_path)


func return_to_hub() -> void:
	run_state = RunState.NONE
	_change_scene(HUB_SCENE)


## Back to the title screen (the hub's Esc).
func return_to_title() -> void:
	run_state = RunState.NONE
	_change_scene(TITLE_SCENE)


func load_meta() -> void:
	meta = {"runs": 0, "data_banked": 0, "best_time_s": 0.0, "total_kills": 0, "wins": 0, "best_heat": 0,
		META_STORY_UPGRADES: [], META_ENDINGS_SEEN: [], META_CLEARED_WITH: []}
	meta.merge(HubRules.empty_meta())
	meta.merge(ShopRules.empty_meta())
	meta.merge(MapMemoryRules.empty_meta())
	if FileAccess.file_exists(meta_path):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(meta_path))
		if parsed is Dictionary:
			_read_meta(parsed)
		else:
			push_warning("GameState: %s is not a JSON object; starting fresh" % meta_path)
	# "start" logs are known from the first boot.
	HubRules.find_logs(meta)


func _read_meta(parsed: Dictionary) -> void:
	for key: String in META_KEYS:
		var value: Variant = parsed.get(key)
		if value is float or value is int:
			meta[key] = value
	for list_key: String in META_LISTS:
		var list: Variant = (parsed as Dictionary).get(list_key)
		if list is Array:
			meta[list_key] = (list as Array).filter(func(id: Variant) -> bool: return id is String)
	for key: String in [HubRules.ROOMS_KEY, HubRules.LOGS_FOUND_KEY, HubRules.LOGS_READ_KEY]:
		if parsed.get(key) is Array:
			for item: Variant in parsed[key]:
				if item is String and not (meta[key] as Array).has(item):
					(meta[key] as Array).append(item)
	if parsed.get(HubRules.PERKS_KEY) is Dictionary:
		for character: Variant in parsed[HubRules.PERKS_KEY]:
			var owned: Variant = parsed[HubRules.PERKS_KEY][character]
			if character is String and owned is Array:
				var ids: Array = []
				for item: Variant in owned:
					if item is String:
						ids.append(item)
				meta[HubRules.PERKS_KEY][character] = ids
	# The shop's outfits, skins and buff levels (ShopRules).
	ShopRules.read_meta(meta, parsed)
	# Rooms scanned in earlier runs (MapMemoryRules).
	MapMemoryRules.read_meta(meta, parsed)


## Hub: builds a base room with salvaged data and saves. False if owned already or too costly.
func buy_room(id: String) -> bool:
	if not HubRules.buy_room(meta, id):
		return false
	save_meta()
	return true


## Hub: buys a character perk with salvaged data and saves. False if it can't be bought.
func buy_perk(character: String, id: String) -> bool:
	if not HubRules.buy_perk(meta, character, id):
		return false
	save_meta()
	return true


## Hub shop (ShopRules): buys an outfit / skin (and wears it) or a buff level, and saves.
func buy_outfit(character: String, id: String) -> bool:
	return _saved(ShopRules.buy_outfit(meta, character, id))


func buy_skin(weapon: String, id: String) -> bool:
	return _saved(ShopRules.buy_skin(meta, weapon, id))


func buy_buff(character: String, id: String) -> bool:
	return _saved(ShopRules.buy_buff(meta, character, id))


## Hub shop: wears an owned outfit / skin and saves.
func equip_outfit(character: String, id: String) -> bool:
	return _saved(ShopRules.equip_outfit(meta, character, id))


func equip_skin(weapon: String, id: String) -> bool:
	return _saved(ShopRules.equip_skin(meta, weapon, id))


func _saved(changed: bool) -> bool:
	if changed:
		save_meta()
	return changed


## Hub: marks a found story log read (needs comms) and saves.
func read_log(id: String) -> bool:
	var was_read: bool = HubRules.is_log_read(meta, id)
	if not HubRules.read_log(meta, id):
		return false
	if not was_read:
		save_meta()
	return true


## Adds salvaged data to the run under way, times the run's salvage_mult, rounded. Returns the gain.
func add_data(amount: int, source: String) -> int:
	if run_state != RunState.RUNNING or amount <= 0:
		return 0
	var gain: int = roundi(amount * float(active_modifiers["salvage_mult"]))
	run_data += gain
	run_data_sources[source] = int(run_data_sources.get(source, 0)) + gain
	Events.data_salvaged.emit(gain, source)
	return gain


func save_meta() -> void:
	var file := FileAccess.open(meta_path, FileAccess.WRITE)
	if file == null:
		push_error("GameState: can't write %s (%s)" % [meta_path, error_string(FileAccess.get_open_error())])
		return
	file.store_string(JSON.stringify(meta, "  "))


## True once a cleared run's ending `id` has been reached (meta endings_seen).
func has_seen_ending(id: String) -> bool:
	return (meta[META_ENDINGS_SEEN] as Array).has(id)


func _add_to_list(key: String, id: String) -> void:
	var list: Array = meta[key]
	if not list.has(id):
		list.append(id)


## "02:41"
static func format_time(seconds: float) -> String:
	var whole: int = floori(seconds)
	return "%02d:%02d" % [whole / 60, whole % 60]


func _change_scene(path: String) -> void:
	last_scene_request = path
	if scene_changes_enabled:
		get_tree().change_scene_to_file.call_deferred(path)


func _on_enemy_killed(enemy: Node, _position: Vector3) -> void:
	if run_state == RunState.RUNNING:
		run_kills += 1
		var kind: String = String(enemy.get("enemy_type")) if enemy != null and "enemy_type" in enemy else ""
		add_data(HubRules.salvage_for_kill(kind), SOURCE_KILLS)


func _on_objective_completed(id: String) -> void:
	if run_state == RunState.RUNNING:
		add_data(Data.integer(RUN_FILE, SALVAGE_KEY + "per_objective"), SOURCE_OBJECTIVES)
		_find_logs(PackedStringArray([HubRules.FOUND_OBJECTIVE_PREFIX + id]))


func _on_floor_completed(floor_id: String) -> void:
	if run_state != RunState.RUNNING:
		return
	add_data(Data.integer(RUN_FILE, SALVAGE_KEY + "per_floor"), SOURCE_FLOORS)
	var triggers := PackedStringArray([HubRules.FOUND_FLOOR_PREFIX + floor_id])
	var act_key: String = "floors." + floor_id + ".act"
	if Data.has_value(LEVELS_FILE, act_key):
		run_act = Data.integer(LEVELS_FILE, act_key)
		# The act is cleared when the next floor is in another act, or there is none.
		var next_key: String = "floors." + floor_id + ".next"
		var next_id: String = Data.text(LEVELS_FILE, next_key) if Data.has_value(LEVELS_FILE, next_key) else ""
		var next_act_key: String = "floors." + next_id + ".act"
		if next_id.is_empty() or not Data.has_value(LEVELS_FILE, next_act_key) \
				or Data.integer(LEVELS_FILE, next_act_key) != run_act:
			add_data(Data.integer(RUN_FILE, SALVAGE_KEY + "act_clear"), SOURCE_ACT)
			triggers.append(HubRules.FOUND_ACT_PREFIX + str(run_act))
	_find_logs(triggers)


## A story log the player took from a crew body (BodyLogTracker): found for good, like the others.
## Returns false if it was found already.
func record_body_log(id: String) -> bool:
	if not HubRules.find_log(meta, id):
		return false
	run_logs_found.append(id)
	Events.story_log_found.emit(id)
	return true


func _find_logs(triggers: PackedStringArray) -> void:
	for id: String in HubRules.find_logs(meta, triggers):
		run_logs_found.append(id)
		Events.story_log_found.emit(id)


func _on_player_died(_position: Vector3) -> void:
	end_run()


func _on_player_damaged(amount: float, _health: float, _source: Vector3) -> void:
	if run_state == RunState.RUNNING:
		run_damage += amount


func _on_pulse_emitted(_origin: Vector3, _radius: float, _source: Node) -> void:
	if run_state == RunState.RUNNING:
		run_pulses += 1


## Okafor's tracker pings count as his scans (his pulse key pings instead of pulsing).
func _on_tracker_pinged(_origin: Vector3, _found: int, _source: Node) -> void:
	if run_state == RunState.RUNNING:
		run_pulses += 1


func _on_pickup_collected(_id: String, _amount: float, _position: Vector3) -> void:
	if run_state == RunState.RUNNING:
		run_pickups += 1
