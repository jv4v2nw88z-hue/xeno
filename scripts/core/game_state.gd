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

enum RunState { NONE, RUNNING, ENDED }

const RUN_FILE: String = "run"
const HUB_SCENE: String = "res://scenes/hub/hub.tscn"
const RUN_SCENE: String = "res://scenes/run/run_pump_halls_01.tscn"
const DEFAULT_META_PATH: String = "user://meta.json"
const DEFAULT_CHARACTER: String = "warden_7"
const META_KEYS: PackedStringArray = ["runs", "data_banked", "best_time_s", "total_kills", "wins", "best_heat"]
## Story upgrades unlocked for good (RunUpgrades, data/mods.json story): a list of upgrade ids.
const META_STORY_UPGRADES: String = "story_upgrades"
## Ending ids reached at least once (data/endings.json), and the characters a run was cleared with.
const META_ENDINGS_SEEN: String = "endings_seen"
const META_CLEARED_WITH: String = "cleared_characters"
const META_LISTS: PackedStringArray = [META_STORY_UPGRADES, META_ENDINGS_SEEN, META_CLEARED_WITH]
const ENDINGS_FILE: String = "endings"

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
var run_pulses: int = 0
var run_pickups: int = 0
var run_damage: float = 0.0
## Floors finished this run (RunScene counts them).
var run_floors: int = 0
## The summary of the run that ended last (Events.run_ended).
var last_summary: Dictionary = {}

## Progress kept between runs: runs, data_banked, best_time_s, total_kills, story_upgrades.
var meta: Dictionary = {}
var meta_path: String = DEFAULT_META_PATH
## Tests turn this off: start_run() / return_to_hub() then only record the scene they asked for.
var scene_changes_enabled: bool = true
var last_scene_request: String = ""


func _ready() -> void:
	Events.enemy_killed.connect(_on_enemy_killed)
	Events.player_died.connect(_on_player_died)
	Events.player_damaged.connect(_on_player_damaged)
	Events.pulse_emitted.connect(_on_pulse_emitted)
	Events.pickup_collected.connect(_on_pickup_collected)
	load_meta()
	# The player's saved volumes (user://settings.json, Agent 3's pause menu) apply from the first frame.
	PauseSettings.apply(PauseSettings.load_from())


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


## A run starts with nothing: no data, no build. Called by the run scene when it loads.
func begin_run() -> void:
	run_state = RunState.RUNNING
	run_time_s = 0.0
	run_kills = 0
	run_data = 0
	run_pulses = 0
	run_pickups = 0
	run_damage = 0.0
	run_floors = 0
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
	meta["runs"] = int(meta["runs"]) + 1
	meta["data_banked"] = int(meta["data_banked"]) + run_data
	meta["total_kills"] = int(meta["total_kills"]) + run_kills
	meta["best_time_s"] = maxf(float(meta["best_time_s"]), run_time_s)
	save_meta()
	last_summary = {
		"run": int(meta["runs"]),
		"time_s": run_time_s,
		"kills": run_kills,
		"data": run_data,
		"data_banked": int(meta["data_banked"]),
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


func return_to_hub() -> void:
	run_state = RunState.NONE
	_change_scene(HUB_SCENE)


func load_meta() -> void:
	meta = {"runs": 0, "data_banked": 0, "best_time_s": 0.0, "total_kills": 0, "wins": 0, "best_heat": 0,
		META_STORY_UPGRADES: [], META_ENDINGS_SEEN: [], META_CLEARED_WITH: []}
	if not FileAccess.file_exists(meta_path):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(meta_path))
	if not parsed is Dictionary:
		push_warning("GameState: %s is not a JSON object; starting fresh" % meta_path)
		return
	for key: String in META_KEYS:
		var value: Variant = (parsed as Dictionary).get(key)
		if value is float or value is int:
			meta[key] = value
	for list_key: String in META_LISTS:
		var list: Variant = (parsed as Dictionary).get(list_key)
		if list is Array:
			meta[list_key] = (list as Array).filter(func(id: Variant) -> bool: return id is String)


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


func _on_enemy_killed(_enemy: Node, _position: Vector3) -> void:
	if run_state == RunState.RUNNING:
		run_kills += 1
		run_data += Data.integer(RUN_FILE, "data_per_kill")


func _on_player_died(_position: Vector3) -> void:
	end_run()


func _on_player_damaged(amount: float, _health: float, _source: Vector3) -> void:
	if run_state == RunState.RUNNING:
		run_damage += amount


func _on_pulse_emitted(_origin: Vector3, _radius: float, _source: Node) -> void:
	if run_state == RunState.RUNNING:
		run_pulses += 1


func _on_pickup_collected(_id: String, _amount: float, _position: Vector3) -> void:
	if run_state == RunState.RUNNING:
		run_pickups += 1
