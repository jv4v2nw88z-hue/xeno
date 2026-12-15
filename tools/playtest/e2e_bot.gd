extends Node
## End-to-end playtest bot (docs/playtest/report-2026-12-15.md). Plays the game the way a player
## would, through the real scenes and scene changes: title -> settings -> hub (tabs, characters,
## shop, heat) -> a run, floor by floor: it walks the navmesh to each objective, holds E, picks up
## keycards, rests in safe rooms, pulses, shoots what it can see, reloads, uses its ability, takes
## the upgrade-card picks with the number keys, fights every act's boss, saves at the first loadout
## screen and resumes from the hub, walks the stairs, picks an ending, reads the summary, and goes
## back to the hub. In "real" mode it can die (death camera, summary, back to the hub).
##
## Not part of the headless suite (tools/run_tests.sh only runs scenes/tests/test_*.tscn). Run:
##   godot --headless --path . --fixed-fps 60 res://tools/playtest/e2e_bot.tscn -- mode=god seed=1
## Screenshots need a renderer (Linux: xvfb-run ... --rendering-driver opengl3) and shots=<dir>.
## Options (key=value after --):
##   mode=god|real        god: the player can't be hurt (invulnerable_left kept topped up)
##   seed=N               random seed (upgrade picks, endings)
##   character=<id>       warden_7 | ines_varga | okafor | subject_9 (default warden_7)
##   shots=<dir>          save PNGs there (needs a renderer)
##   out=<file.json>      the report (default user://e2e_report_<tag>.json)
##   resume=1             save at the first loadout screen and resume from the hub (default 1 in god)
##   floor_limit_s=N      game seconds per floor before it counts as a softlock (default 900)
##   max_floors=N         stop after N floors (default: the whole run)
##   fast=1               with shots: render only around screenshots (much faster under llvmpipe)
##   start_floor=<id>     skip title and hub and start on that floor (RunScene.start_floor)
## The bot sees the scene tree (enemies through walls are known to it); it only shoots what it has
## a clear line to. Its numbers are its own, not game tuning.

const TITLE_SCENE: String = "res://scenes/ui/title_screen.tscn"
const HEADLESS: String = "headless"
const WORLD_MASK: int = 1
const ENEMY_GROUPS: Array[StringName] = [&"enemy", &"boss"]

## Bot behaviour (not game tuning).
const WAYPOINT_REACHED_M: float = 0.7
const REPATH_S: float = 0.5
const STUCK_WINDOW_S: float = 8.0
const STUCK_PROGRESS_M: float = 0.6
const ENGAGE_RANGE_M: float = 14.0
const BOSS_RANGE_M: float = 9.0
const BOSS_APPROACH_M: float = 7.0
const EYE_HEIGHT_M: float = 1.0
const PULSE_EVERY_S: float = 5.0
const BOSS_PULSE_EVERY_S: float = 2.5
const FOCUS_ON_S: float = 1.2
const ABILITY_EVERY_S: float = 25.0
const GOD_INVULNERABLE_S: float = 5.0
const INTERACT_TIMEOUT_S: float = 12.0
const MODAL_TIMEOUT_S: float = 20.0
const DESCENT_TIMEOUT_S: float = 30.0
const SCENE_TIMEOUT_S: float = 10.0
const DEFAULT_FLOOR_LIMIT_S: float = 900.0
const SHOT_SIZE := Vector2i(1280, 720)
const SHOT_SETTLE_FRAMES: int = 3
const GIVE_DATA: int = 2000
const STRAFE_PERIOD_S: float = 3.0
const SAFE_ROOM_DETOUR_MAX_M: float = 60.0

var opts: Dictionary = {}
var tag: String = ""
var god: bool = true
var report: Dictionary = {}
var shots_dir: String = ""
var fast: bool = false

var _logger: BotLogger
var _ctx: String = "boot"
var _t: float = 0.0
var _last_pulse: float = -100.0
var _last_ability: float = -100.0
var _focus_until: float = 0.0
var _resumed_once: bool = false
var _floor_entered: Array[String] = []
var _kills: int = 0
var _damage: float = 0.0
var _picks: int = 0
var _ending_seen: bool = false
var _run_ended: Dictionary = {}
var _died_at: String = ""
var _shot_index: int = 0
var _path: PackedVector3Array = PackedVector3Array()
var _path_goal: Vector3 = Vector3.INF
var _path_age: float = 0.0
var _floor_stats: Dictionary = {}


class BotLogger extends Logger:
	var lines: Array[Dictionary] = []
	var ctx: String = ""
	var _mutex := Mutex.new()

	func _log_error(function: String, file: String, line: int, code: String, rationale: String,
			_editor_notify: bool, error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		_mutex.lock()
		lines.append({"ctx": ctx, "type": "warning" if error_type == ERROR_TYPE_WARNING else "error",
			"text": "%s (%s:%d %s) %s" % [rationale if not rationale.is_empty() else code, file, line, function, code]})
		_mutex.unlock()

	func _log_message(_message: String, _error: bool) -> void:
		pass

	func take() -> Array[Dictionary]:
		_mutex.lock()
		var out: Array[Dictionary] = lines.duplicate()
		_mutex.unlock()
		return out


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for arg: String in OS.get_cmdline_user_args():
		var parts: PackedStringArray = arg.split("=", true, 1)
		if parts.size() == 2:
			opts[parts[0]] = parts[1]
	god = str(opts.get("mode", "god")) == "god"
	var character: String = str(opts.get("character", "warden_7"))
	tag = "%s_%s_s%s" % ["god" if god else "real", character, opts.get("seed", "1")]
	seed(int(opts.get("seed", "1")))
	shots_dir = str(opts.get("shots", ""))
	if DisplayServer.get_name() == HEADLESS:
		shots_dir = ""
	fast = str(opts.get("fast", "0")) == "1" and not shots_dir.is_empty()
	if not shots_dir.is_empty():
		DirAccess.make_dir_recursive_absolute(shots_dir)
		DisplayServer.window_set_size(SHOT_SIZE)
		get_tree().root.size = SHOT_SIZE
	report = {"tag": tag, "mode": "god" if god else "real", "character": character,
		"seed": int(opts.get("seed", "1")), "floors": [], "issues": [], "shots": [], "errors": [],
		"steps": [], "result": "", "commit": ""}
	# A save of its own, never the player's.
	GameState.meta_path = "user://e2e_meta_%s.json" % tag
	GameState.run_save_path = "user://e2e_run_save_%s.json" % tag
	CharacterUnlocks.save_path = "user://e2e_unlocks_%s.json" % tag
	for path: String in [GameState.meta_path, GameState.run_save_path, CharacterUnlocks.save_path]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	GameState.load_meta()
	_logger = BotLogger.new()
	OS.add_logger(_logger)
	Events.floor_entered.connect(func(id: String) -> void: _floor_entered.append(id))
	Events.enemy_killed.connect(func(_e: Node3D, _p: Vector3) -> void: _kills += 1)
	Events.player_damaged.connect(func(amount: float, _h: float, _s: Vector3) -> void: _damage += amount)
	Events.run_ended.connect(func(summary: Dictionary) -> void: _run_ended = summary)
	_main.call_deferred()


func _physics_process(delta: float) -> void:
	_t += delta
	_logger.ctx = _ctx


# --- the session -------------------------------------------------------------------------------

func _main() -> void:
	step("boot", "bot %s starts" % tag)
	var start_floor: String = str(opts.get("start_floor", ""))
	if start_floor.is_empty():
		get_tree().change_scene_to_file(TITLE_SCENE)
		await _title()
		await _hub(true)
	else:
		# Straight onto one floor (RunScene.start_floor), skipping title and hub.
		GameState.selected_character = str(report["character"])
		var run_root := (load(GameState.RUN_SCENE) as PackedScene).instantiate() as RunScene
		run_root.start_floor = start_floor
		step("boot", "straight to %s as %s" % [start_floor, GameState.selected_character])
		get_tree().change_scene_to_node(run_root)
	var floors_left: int = int(opts.get("max_floors", "999"))
	var result: String = await _play_run(floors_left)
	report["result"] = result
	if not get_tree().current_scene is HubScreen:
		await _wait_scene(HubScreen, SCENE_TIMEOUT_S)
	if get_tree().current_scene is HubScreen:
		await shot("hub_after_run")
		var hub := get_tree().current_scene as HubScreen
		step("hub", "after the run: %s" % hub.stats_text().replace("\n", " | "))
	_finish()


func _title() -> void:
	_ctx = "title"
	if not await _wait_scene(TitleScreen, SCENE_TIMEOUT_S):
		issue("high", "title", "the title screen never loaded")
		return
	await frames(60)
	await shot("title")
	var title := get_tree().current_scene as TitleScreen
	title.open_settings()
	await frames(20)
	check(title.is_settings_open(), "title", "SETTINGS opens the settings panel")
	await shot("title_settings")
	press_action(&"ui_cancel")
	await frames(10)
	check(not title.is_settings_open(), "title", "Esc closes the title's settings")
	if title.is_settings_open():
		title.close_settings()
	# Back from the settings, focus is on SETTINGS: Up, then Enter on START.
	check(title.settings_button.has_focus(), "title", "closing the settings puts focus back on SETTINGS")
	press_action(&"ui_up")
	await frames(5)
	check(title.start_button.has_focus(), "title", "Up moves focus to START")
	press_action(&"ui_accept")
	if not await _wait_scene(HubScreen, SCENE_TIMEOUT_S):
		issue("high", "title", "Enter on START did not open the hub; calling start()")
		title.start()
		await _wait_scene(HubScreen, SCENE_TIMEOUT_S)


func _hub(first: bool) -> void:
	_ctx = "hub"
	if not await _wait_scene(HubScreen, SCENE_TIMEOUT_S):
		issue("high", "hub", "the hub never loaded")
		return
	await frames(40)
	var hub := get_tree().current_scene as HubScreen
	if first:
		await shot("hub_base")
		# Give the bot data to spend, as if earlier runs had banked it.
		GameState.meta["data_banked"] = int(GameState.meta["data_banked"]) + GIVE_DATA
		GameState.save_meta()
		hub.refresh()
		var tabs_seen: PackedStringArray = PackedStringArray()
		for i: int in HubScreen.Tab.size():
			hub.select_tab(i as HubScreen.Tab)
			await frames(8)
			var name_of: String = HubScreen.Tab.keys()[i]
			tabs_seen.append(name_of)
			await shot("hub_tab_%s" % name_of.to_lower())
			# Buy the first thing that can be bought on the tab (cursor down until activate works).
			var rows: Array[Dictionary] = hub.items()
			var bought: bool = false
			for r: int in rows.size():
				if String(rows[r]["kind"]) in [HubScreen.KIND_START, HubScreen.KIND_RESUME, HubScreen.KIND_HEAT]:
					continue
				hub.cursor = r
				var before: int = int(GameState.meta["data_banked"])
				if hub.activate() and int(GameState.meta["data_banked"]) < before:
					bought = true
					step("hub", "bought on %s: %s (%d data)" % [name_of, hub.row_text(rows[r]), before - int(GameState.meta["data_banked"])])
					break
				if get_tree().current_scene != hub:
					issue("high", "hub", "activating a row on %s left the hub (row %d)" % [name_of, r])
					return
			if not bought:
				step("hub", "nothing bought on %s (%d rows)" % [name_of, rows.size()])
		step("hub", "tabs: %s" % ", ".join(tabs_seen))
		hub.select_tab(HubScreen.Tab.BASE)
		# Characters: step through every one with Right, a picture of each close-up.
		var seen: PackedStringArray = PackedStringArray()
		for i: int in 6:
			var id: String = hub.select_character(1)
			await frames(30)
			if seen.has(id):
				break
			seen.append(id)
			await shot("hub_character_%s" % id)
		step("hub", "characters in the hub: %s" % ", ".join(seen))
		check(seen.size() >= 4, "hub", "all four characters can be picked (unlock_all_for_playtest)")
		var want: String = str(report["character"])
		var guard: int = 0
		while GameState.selected_character != want and guard < 8:
			hub.select_character(1)
			guard += 1
		check(GameState.selected_character == want, "hub", "picked %s" % want)
		hub.select_heat(0)
		await frames(5)
	await frames(5)
	step("hub", "start a new run as %s" % GameState.selected_character)
	if not hub.start_new_run():
		hub.start_new_run()


## Plays the run until it ends. Returns "cleared", "died", "stopped" or "softlock".
func _play_run(floors_left: int) -> String:
	if not await _wait_scene(RunScene, SCENE_TIMEOUT_S):
		issue("high", "run", "the run scene never loaded")
		return "softlock"
	await frames(10)
	var run := get_tree().current_scene as RunScene
	var player := run.get_node("Player") as Player
	_check_player_numbers(player)
	await _try_pause_menu(run)
	var played: int = 0
	while true:
		run = get_tree().current_scene as RunScene
		if run == null:
			# Saved at the loadout screen: back in the hub. Resume.
			if get_tree().current_scene is HubScreen:
				if not await _resume_from_hub():
					return "softlock"
				continue
			return "stopped"
		player = run.get_node("Player") as Player
		var floor_id: String = run.current_floor_id()
		var result: String = await _play_floor(run, player, floor_id)
		played += 1
		if result != "next":
			return result
		if played >= floors_left:
			step("run", "stopping after %d floors (max_floors)" % played)
			return "stopped"
		var after: String = await _between_floors(floor_id)
		if after != "next":
			return after
	return "stopped"


func _play_floor(run: RunScene, player: Player, floor_id: String) -> String:
	_ctx = floor_id
	var started: float = _t
	_floor_stats = {"floor": floor_id, "kills_before": _kills, "damage_before": _damage,
		"stuck": 0, "teleports": 0, "pulses": 0, "objective_s": -1.0, "exit_s": -1.0,
		"safe_room": false, "boss_s": -1.0, "result": ""}
	var level := run.get_node("Level") as FloorLevel
	step(floor_id, "floor entered (objective: %s, act %d)" % [level.objective_id, ActRules.current_act])
	_last_pulse = _t - PULSE_EVERY_S
	await frames(20)
	await shot("%s_start" % floor_id)
	var limit: float = float(opts.get("floor_limit_s", str(DEFAULT_FLOOR_LIMIT_S)))
	# 1. The objective.
	var done: bool = await _do_objective(run, player, level, started + limit)
	if _player_gone(player):
		return await _on_death(run, floor_id, started)
	if not done:
		issue("high", floor_id, "the objective %s was not finished in %d s of play" % [level.objective_id, limit])
		_force_objective(level)
	_floor_stats["objective_s"] = snappedf(_t - started, 0.1)
	await shot("%s_objective_done" % floor_id)
	# 2. A safe room on the way, if there is one close enough.
	var zone := _nearest_safe_room(level, player)
	if zone != null:
		var rested: bool = await _walk_to(run, player, zone.global_position, 1.5, started + limit, "safe room")
		_floor_stats["safe_room"] = rested
		if rested:
			await frames(30)
			await _handle_modals(run)
			await shot("%s_safe_room" % floor_id)
	if _player_gone(player):
		return await _on_death(run, floor_id, started)
	# 3. The exit.
	var exit := _exit_zone(level)
	if exit == null:
		issue("high", floor_id, "no ExitZone on the floor")
		Events.floor_completed.emit(floor_id)
	else:
		var reached: bool = await _walk_to(run, player, exit.global_position, 0.4, started + limit, "exit",
			func() -> bool: return run.changing_floor or level.completed or GameState.run_state != GameState.RunState.RUNNING)
		if _player_gone(player):
			return await _on_death(run, floor_id, started)
		if not (run.changing_floor or level.completed):
			if not reached:
				issue("high", floor_id, "could not reach the exit in time; teleporting onto it")
			player.global_position = exit.global_position
			await physics(10)
			if not (run.changing_floor or level.completed):
				issue("high", floor_id, "standing on the ExitZone did not finish the floor (objective_done=%s)" % level.objective_done)
				Events.floor_completed.emit(floor_id)
	_release_all()
	_floor_stats["exit_s"] = snappedf(_t - started, 0.1)
	_floor_stats["kills"] = _kills - int(_floor_stats["kills_before"])
	_floor_stats["damage"] = snappedf(_damage - float(_floor_stats["damage_before"]), 0.1)
	_floor_stats["result"] = "cleared"
	(report["floors"] as Array).append(_floor_stats.duplicate())
	step(floor_id, "floor done in %.0f s, %d kills, %.0f damage, %d stuck" % [_t - started,
		_floor_stats["kills"], _floor_stats["damage"], _floor_stats["stuck"]])
	return "next"


## After the exit: descent, upgrade pick, loadout, ending. "next" when the next floor is in play.
func _between_floors(from_id: String) -> String:
	_ctx = "after_" + from_id
	var entered: int = _floor_entered.size()
	var waited: float = 0.0
	var shot_stairs: bool = false
	while true:
		var run := get_tree().current_scene as RunScene
		if run == null:
			return "next" if get_tree().current_scene is HubScreen else "stopped"
		if not shot_stairs and run.descending:
			shot_stairs = true
			await frames(30)
			await shot("%s_stairs" % from_id)
		var modal: String = await _handle_modals(run)
		if modal == "ended":
			return "cleared"
		if modal == "saved":
			return "next"
		if _floor_entered.size() > entered and not run.changing_floor:
			await frames(5)
			await _handle_modals(run)
			return "next"
		if GameState.run_state == GameState.RunState.ENDED:
			return "cleared" if bool(_run_ended.get("cleared", false)) else "died"
		await physics(1)
		waited += get_physics_process_delta_time()
		if waited > DESCENT_TIMEOUT_S + MODAL_TIMEOUT_S and modal.is_empty():
			issue("high", from_id, "stuck between floors for %.0f s (changing_floor=%s, descending=%s, paused=%s)"
				% [waited, run.changing_floor, run.descending, get_tree().paused])
			return "softlock"
	return "softlock"


## Upgrade picks, the loadout screen and the ending. Returns "" (none open), "picked", "loadout",
## "saved" (back to the hub), "ended" (the run ended at the core).
func _handle_modals(run: RunScene) -> String:
	if run == null or not is_instance_valid(run):
		return ""
	var upgrades := run.get_node_or_null("Upgrades") as RunUpgrades
	if upgrades != null and upgrades.screen != null and upgrades.screen.is_picking():
		await _take_pick(upgrades)
		return "picked"
	if run.loadout != null and run.loadout.is_open():
		return await _loadout(run)
	if run.ending != null and run.ending.is_open():
		await _ending(run)
		return "ended"
	return ""


func _take_pick(upgrades: RunUpgrades) -> void:
	var waited: float = 0.0
	while not upgrades.screen.is_accepting() and waited < MODAL_TIMEOUT_S:
		await frames(1)
		waited += 1.0 / 60.0
	if not upgrades.screen.is_accepting():
		issue("high", _ctx, "the upgrade pick never became pickable (%.0f s)" % waited)
		upgrades.choose_offer(0)
		return
	await shot("pick_%d" % _picks)
	var offers: int = upgrades.current_offers.size()
	var choice: int = randi() % maxi(offers, 1)
	var before: int = upgrades.picks_taken
	var names: PackedStringArray = PackedStringArray()
	for o: Dictionary in upgrades.current_offers:
		names.append(str(o.get("id", "?")))
	press_key(UpgradePickScreen.CARD_KEYS[choice])
	var w: float = 0.0
	while upgrades.screen.is_picking() and w < MODAL_TIMEOUT_S:
		await frames(1)
		w += 1.0 / 60.0
	check(upgrades.picks_taken == before + 1, _ctx, "key %d takes upgrade card %d of %d (%s)" % [choice + 1, choice + 1, offers, ", ".join(names)])
	if upgrades.screen.is_picking():
		issue("high", _ctx, "the pick screen stayed open after a number key")
		upgrades.screen.close_pick(choice)
	_picks += 1
	await frames(5)
	check(not get_tree().paused or _pause_menu_open(), _ctx, "the game is unpaused after the pick")


func _loadout(run: RunScene) -> String:
	await frames(30)
	await shot("loadout_act%d" % ActRules.current_act)
	var slots: int = run.loadout.slot_count()
	step(_ctx, "loadout: %s | %d slots, %d empty | %s" % [run.loadout.character_text(), slots,
		run.loadout.empty_slot_count(), run.loadout.continue_text()])
	var upgrades := run.get_node_or_null("Upgrades") as RunUpgrades
	check(upgrades == null or slots - run.loadout.empty_slot_count() == upgrades.picked_count(), _ctx,
		"the loadout's filled slots match the held upgrades (%d)" % (upgrades.picked_count() if upgrades != null else -1))
	var do_save: bool = str(opts.get("resume", "1" if god else "0")) == "1" and not _resumed_once
	if do_save:
		_resumed_once = true
		report["saved_upgrades"] = upgrades.picked_count() if upgrades != null else 0
		report["saved_health"] = (run.get_node("Player") as Player).health
		step(_ctx, "SAVE AND RETURN TO HUB (key 2)")
		press_key(KEY_2)
		if await _wait_scene(HubScreen, SCENE_TIMEOUT_S):
			return "saved"
		issue("high", _ctx, "key 2 on the loadout did not save and return to the hub")
		run.loadout.choose_pause()
		return "saved" if await _wait_scene(HubScreen, SCENE_TIMEOUT_S) else "loadout"
	press_key(KEY_1)
	await frames(10)
	if run.loadout.is_open():
		issue("high", _ctx, "key 1 (CONTINUE) did not close the loadout screen")
		run.loadout.choose_continue()
	return "loadout"


func _resume_from_hub() -> bool:
	_ctx = "hub_resume"
	await frames(30)
	var hub := get_tree().current_scene as HubScreen
	await shot("hub_resume")
	check(GameState.has_saved_run(), _ctx, "the hub has a saved run to resume")
	check(hub.stats_text().length() > 0, _ctx, "the hub shows its stats line")
	var rows: Array[Dictionary] = hub.items()
	var resume_row: int = -1
	for i: int in rows.size():
		if hub.row_text(rows[i]).to_upper().contains("RESUME"):
			resume_row = i
	check(resume_row >= 0, _ctx, "the hub lists RESUME RUN")
	if not hub.resume_run():
		issue("high", _ctx, "RESUME RUN failed")
		return false
	if not await _wait_scene(RunScene, SCENE_TIMEOUT_S):
		issue("high", _ctx, "the resumed run never loaded")
		return false
	await frames(15)
	var run := get_tree().current_scene as RunScene
	var upgrades := run.get_node_or_null("Upgrades") as RunUpgrades
	check(upgrades != null and upgrades.picked_count() == int(report.get("saved_upgrades", 0)), _ctx,
		"the resumed run keeps its upgrades (%d -> %d)" % [int(report.get("saved_upgrades", 0)), upgrades.picked_count() if upgrades != null else -1])
	var player := run.get_node("Player") as Player
	check(is_equal_approx(player.health, float(report.get("saved_health", player.health))), _ctx,
		"the resumed run keeps the player's health (%.0f -> %.0f)" % [float(report.get("saved_health", 0.0)), player.health])
	step(_ctx, "resumed on %s" % run.current_floor_id())
	return true


func _ending(run: RunScene) -> void:
	_ending_seen = true
	_ctx = "ending"
	await frames(30)
	await shot("ending_open")
	var offered: PackedStringArray = run.ending.available()
	step("ending", "endings offered: %s" % ", ".join(offered))
	var guard: int = 0
	var shots_taken: int = 0
	while GameState.run_state == GameState.RunState.RUNNING and guard < 80:
		if run.ending.step == EndingScreen.Step.CHOOSING and guard == 0:
			if randi() % 2 == 1:
				press_action(&"ui_down")
				await frames(5)
		press_action(&"ui_accept")
		await frames(20)
		guard += 1
		if shots_taken < 3 and guard % 3 == 0:
			await shot("ending_%d" % shots_taken)
			shots_taken += 1
	check(GameState.run_state == GameState.RunState.ENDED, "ending", "Enter steps through the ending to the end of the run (%d presses)" % guard)
	await _summary_and_back("cleared")


func _on_death(run: RunScene, floor_id: String, started: float) -> String:
	_release_all()
	_died_at = floor_id
	_floor_stats["result"] = "died"
	_floor_stats["exit_s"] = snappedf(_t - started, 0.1)
	_floor_stats["kills"] = _kills - int(_floor_stats["kills_before"])
	_floor_stats["damage"] = snappedf(_damage - float(_floor_stats["damage_before"]), 0.1)
	(report["floors"] as Array).append(_floor_stats.duplicate())
	step(floor_id, "the player died after %.0f s on the floor" % (_t - started))
	await frames(12)
	await shot("%s_death_cam_a" % floor_id)
	await frames(40)
	await shot("%s_death_cam_b" % floor_id)
	await _summary_and_back("died")
	return "died"


func _summary_and_back(kind: String) -> void:
	var run := get_tree().current_scene as RunScene
	if run == null:
		return
	var summary := run.get_node_or_null("RunSummary") as RunSummary
	var waited: float = 0.0
	while summary != null and not summary.shown and waited < MODAL_TIMEOUT_S:
		await frames(1)
		waited += 1.0 / 60.0
	check(summary != null and summary.shown, kind, "the run summary shows after the run %s (%.1f s)" % [kind, waited])
	await frames(30)
	await shot("summary_%s" % kind)
	if summary != null:
		step(kind, "summary: %s" % summary.body_text().replace("\n", " | "))
	report["summary"] = _run_ended
	press_action(&"restart")
	if not await _wait_scene(HubScreen, SCENE_TIMEOUT_S):
		issue("high", kind, "R (restart) on the summary did not go back to the hub")
		GameState.return_to_hub()


# --- objectives and walking --------------------------------------------------------------------

func _do_objective(run: RunScene, player: Player, level: FloorLevel, deadline: float) -> bool:
	while _t < deadline:
		if _player_gone(player):
			return false
		if level.objective_done:
			return true
		var target: Node3D = _objective_target(level)
		if target == null:
			if level is BossFloor:
				# Every boss is dead; the objective follows.
				await physics(5)
				if level.objective_done or (level as BossFloor).bosses_left <= 0:
					return true
			issue("high", _ctx, "no objective target found for %s" % level.objective_id)
			return false
		if target is Boss:
			await _fight_boss(run, player, level, target as Boss, deadline)
			continue
		if target is InteractPoint:
			var ip := target as InteractPoint
			await _walk_to(run, player, ip.global_position, 0.8, deadline, "objective",
				func() -> bool: return ip.is_player_inside())
			if _player_gone(player):
				return false
			if not ip.is_player_inside():
				issue("medium", _ctx, "reached the objective spot but not inside its interact area; teleporting")
				player.global_position = ip.global_position
				await physics(5)
			_release_moves()
			var held: float = 0.0
			Input.action_press(&"interact")
			while not ip.done and held < INTERACT_TIMEOUT_S and not _player_gone(player):
				await physics(1)
				held += get_physics_process_delta_time()
				_god_tick(player)
				await _handle_modals(run)
			Input.action_release(&"interact")
			check(ip.done, _ctx, "holding E completes %s (%.1f s)" % [ip.objective_id, held])
			if not ip.done:
				ip.complete()
			continue
		if target is Keycard:
			var card := target as Keycard
			await _walk_to(run, player, card.global_position, 0.3, deadline, "keycard",
				func() -> bool: return card.taken)
			if not card.taken and not _player_gone(player):
				issue("medium", _ctx, "walked to the keycard but did not pick it up; teleporting")
				player.global_position = card.global_position
				await physics(5)
				if not card.taken:
					card.take()
			continue
		await physics(1)
	return level.objective_done


func _objective_target(level: FloorLevel) -> Node3D:
	if level is BossFloor:
		for b: Boss in (level as BossFloor).get_bosses():
			if is_instance_valid(b) and not b.dead:
				return b
	for node: Node in level.find_children("*", "", true, false):
		if node is InteractPoint and not (node as InteractPoint).done and (node as InteractPoint).objective_id == level.objective_id:
			return node as Node3D
		if node is Keycard and not (node as Keycard).taken:
			return node as Node3D
	for node: Node in level.find_children("*", "", true, false):
		if node is InteractPoint and not (node as InteractPoint).done:
			return node as Node3D
	return null


func _force_objective(level: FloorLevel) -> void:
	for node: Node in level.find_children("*", "", true, false):
		if node is InteractPoint and not (node as InteractPoint).done:
			(node as InteractPoint).complete()
		elif node is Keycard and not (node as Keycard).taken:
			(node as Keycard).take()
	if not level.objective_done:
		Events.objective_completed.emit(level.objective_id)


func _exit_zone(level: FloorLevel) -> ExitZone:
	for node: Node in level.find_children("*", "Area3D", true, false):
		if node is ExitZone:
			return node as ExitZone
	return null


func _nearest_safe_room(level: FloorLevel, player: Player) -> Area3D:
	var best: Area3D = null
	var best_d: float = SAFE_ROOM_DETOUR_MAX_M
	for node: Node in get_tree().get_nodes_in_group(&"safe_room"):
		if node is Area3D and level.is_ancestor_of(node):
			var d: float = (node as Area3D).global_position.distance_to(player.global_position)
			if d < best_d:
				best_d = d
				best = node as Area3D
	return best


## Walks to `goal` along the navmesh, fighting on the way. Returns true when within `radius` or when
## `done_when` returns true; false at the deadline or on death. Unsticks itself by teleporting a
## little along the path (logged).
func _walk_to(run: RunScene, player: Player, goal: Vector3, radius: float, deadline: float, what: String,
		done_when: Callable = Callable()) -> bool:
	_path = PackedVector3Array()
	_path_age = REPATH_S
	var window_start: float = _t
	var window_best: float = INF
	var window_d0: float = INF
	while _t < deadline:
		await physics(1)
		if not is_instance_valid(run) or not is_instance_valid(player) or get_tree().current_scene != run:
			return false
		if _player_gone(player):
			_release_all()
			return false
		var modal: String = await _handle_modals(run)
		if not modal.is_empty():
			continue
		if done_when.is_valid() and bool(done_when.call()):
			_release_moves()
			return true
		var flat_d: float = Vector2(goal.x - player.global_position.x, goal.z - player.global_position.z).length()
		if flat_d <= radius:
			_release_moves()
			return true
		if player.descending or get_tree().paused:
			_release_moves()
			continue
		_god_tick(player)
		_steer(player, goal)
		_combat(player, null)
		# Stuck check: less than STUCK_PROGRESS_M closer over STUCK_WINDOW_S.
		window_best = minf(window_best, flat_d)
		if _t - window_start > STUCK_WINDOW_S:
			if window_d0 - window_best < STUCK_PROGRESS_M:
				_floor_stats["stuck"] = int(_floor_stats["stuck"]) + 1
				_floor_stats["teleports"] = int(_floor_stats["teleports"]) + 1
				var to: Vector3 = _unstick_point(player, goal)
				issue("low", _ctx, "bot stuck walking to %s at %s (%.1f m away); nudged to %s" % [what, _v(player.global_position), flat_d, _v(to)], false)
				player.global_position = to
				_path = PackedVector3Array()
			window_start = _t
			window_d0 = flat_d
			window_best = flat_d
	_release_moves()
	return false


func _unstick_point(player: Player, goal: Vector3) -> Vector3:
	# A few metres further along the path, or straight towards the goal on the navmesh.
	var along: float = 3.0
	var p: Vector3 = player.global_position
	for i: int in range(1, _path.size()):
		var seg: float = _path[i - 1].distance_to(_path[i])
		if along <= seg:
			return _path[i - 1].lerp(_path[i], along / maxf(seg, 0.001)) + Vector3.UP * 0.05
		along -= seg
	var map: RID = player.get_world_3d().navigation_map
	var towards: Vector3 = p + (goal - p).normalized() * 3.0
	return NavigationServer3D.map_get_closest_point(map, towards) + Vector3.UP * 0.05


func _steer(player: Player, goal: Vector3) -> void:
	_path_age += get_physics_process_delta_time()
	if _path.is_empty() or _path_age >= REPATH_S or not _path_goal.is_equal_approx(goal):
		var map: RID = player.get_world_3d().navigation_map
		_path = NavigationServer3D.map_get_path(map, player.global_position, goal, true)
		_path_goal = goal
		_path_age = 0.0
	var p: Vector3 = player.global_position
	var target: Vector3 = goal
	for wp: Vector3 in _path:
		if Vector2(wp.x - p.x, wp.z - p.z).length() > WAYPOINT_REACHED_M:
			target = wp
			break
	var dir := Vector2(target.x - p.x, target.z - p.z)
	if dir.length() < 0.01:
		_release_moves()
		return
	_move(dir.normalized())


func _move(dir: Vector2) -> void:
	_set_axis(&"move_left", &"move_right", dir.x)
	_set_axis(&"move_up", &"move_down", dir.y)


func _aim(dir: Vector2) -> void:
	_set_axis(&"aim_left", &"aim_right", dir.x)
	_set_axis(&"aim_up", &"aim_down", dir.y)


func _set_axis(neg: StringName, pos: StringName, value: float) -> void:
	if value > 0.0:
		Input.action_release(neg)
		Input.action_press(pos, clampf(value, 0.0, 1.0))
	elif value < 0.0:
		Input.action_release(pos)
		Input.action_press(neg, clampf(-value, 0.0, 1.0))
	else:
		Input.action_release(neg)
		Input.action_release(pos)


func _release_moves() -> void:
	for a: StringName in [&"move_left", &"move_right", &"move_up", &"move_down"]:
		Input.action_release(a)


func _release_all() -> void:
	_release_moves()
	for a: StringName in [&"aim_left", &"aim_right", &"aim_up", &"aim_down", &"fire", &"focus_beam", &"interact"]:
		Input.action_release(a)


# --- fighting ----------------------------------------------------------------------------------

func _combat(player: Player, boss: Boss) -> void:
	var target: Node3D = _visible_enemy(player)
	if boss != null and not boss.dead and _in_sight(player, boss, ENGAGE_RANGE_M):
		# The boss first; its summons when it is out of sight.
		target = boss
	var tap_pulse: bool = false
	var every: float = BOSS_PULSE_EVERY_S if boss != null else PULSE_EVERY_S
	if _t - _last_pulse >= every and player.emitter != null and player.emitter.cooldown_left <= 0.0:
		tap_pulse = true
		_last_pulse = _t
		_floor_stats["pulses"] = int(_floor_stats.get("pulses", 0)) + 1
	Input.action_release(&"pulse")
	if tap_pulse:
		Input.action_press(&"pulse")
	Input.action_release(&"reload")
	if player.gun != null and player.gun.magazine <= 0 and player.gun.reserve > 0 and not player.gun.is_reloading():
		Input.action_press(&"reload")
	Input.action_release(&"ability")
	if target == null:
		Input.action_release(&"fire")
		Input.action_release(&"focus_beam")
		_aim(Vector2.ZERO)
		return
	var to := Vector2(target.global_position.x - player.global_position.x, target.global_position.z - player.global_position.z)
	_aim(to.normalized())
	Input.action_press(&"fire")
	if boss != null:
		# The focus beam exposes some bosses; hold it in bursts.
		if _t >= _focus_until + FOCUS_ON_S:
			_focus_until = _t + FOCUS_ON_S
		if _t < _focus_until:
			Input.action_press(&"focus_beam")
		else:
			Input.action_release(&"focus_beam")
	if _t - _last_ability >= ABILITY_EVERY_S and to.length() < ENGAGE_RANGE_M:
		_last_ability = _t
		Input.action_press(&"ability")


func _nearest_pickup(player: Player) -> Node3D:
	var best: Node3D = null
	var best_d: float = INF
	for node: Node in get_tree().get_nodes_in_group(&"pickup"):
		var p := node as Node3D
		if p == null or not p.is_inside_tree() or ("collected" in p and bool(p.get("collected"))):
			continue
		var d: float = p.global_position.distance_to(player.global_position)
		if d < best_d:
			best = p
			best_d = d
	return best


## True when `e` is closer than max_d and no wall stands between it and the player.
func _in_sight(player: Player, e: Node3D, max_d: float) -> bool:
	if e.global_position.distance_to(player.global_position) >= max_d:
		return false
	var q := PhysicsRayQueryParameters3D.create(player.global_position + Vector3.UP * EYE_HEIGHT_M,
		e.global_position + Vector3.UP * EYE_HEIGHT_M, WORLD_MASK)
	return player.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _visible_enemy(player: Player) -> Node3D:
	var best: Node3D = null
	var best_d: float = ENGAGE_RANGE_M
	var space := player.get_world_3d().direct_space_state
	for group: StringName in ENEMY_GROUPS:
		for node: Node in get_tree().get_nodes_in_group(group):
			var e := node as Node3D
			if e == null or not e.is_inside_tree() or ("dead" in e and bool(e.get("dead"))):
				continue
			var d: float = e.global_position.distance_to(player.global_position)
			if d >= best_d:
				continue
			var q := PhysicsRayQueryParameters3D.create(player.global_position + Vector3.UP * EYE_HEIGHT_M,
				e.global_position + Vector3.UP * EYE_HEIGHT_M, WORLD_MASK)
			if not space.intersect_ray(q).is_empty():
				continue
			best = e
			best_d = d
	return best


const BOSS_LOG_EVERY_S: float = 10.0


func _fight_boss(run: RunScene, player: Player, level: FloorLevel, boss: Boss, deadline: float) -> bool:
	step(_ctx, "boss fight: %s (%s)" % [boss.name, boss.boss_type if "boss_type" in boss else "?"])
	var started: float = _t
	var shot_fight: bool = false
	var shot_phase2: bool = false
	var last_log: float = _t
	var ran_dry: bool = false
	while _t < deadline and is_instance_valid(boss) and not boss.dead:
		await physics(1)
		if _player_gone(player) or get_tree().current_scene != run:
			_floor_stats["boss_fight_s"] = snappedf(_t - started, 0.1)
			if is_instance_valid(boss):
				_floor_stats["boss_left_pct"] = snappedf(boss.health_fraction() * 100.0, 1.0)
			if level is BossFloor and is_instance_valid(level):
				_floor_stats["restocks"] = (level as BossFloor).restock.restocks
			return false
		var modal: String = await _handle_modals(run)
		if not modal.is_empty():
			continue
		_god_tick(player)
		if not is_instance_valid(boss):
			break
		var d: float = boss.global_position.distance_to(player.global_position)
		var pickup: Node3D = _nearest_pickup(player) if player.gun.magazine + player.gun.reserve == 0 else null
		# A boss-floor restock box: a person would grab it while low.
		var restock: BossAmmoRestock = (level as BossFloor).restock if level is BossFloor else null
		if restock != null and restock.current_box() != null and restock.player_is_low(player):
			pickup = restock.current_box()
		if pickup != null:
			# Out of ammo: go for the nearest drop.
			if not ran_dry and player.gun.total_rounds() == 0:
				ran_dry = true
				_floor_stats["ran_dry_s"] = snappedf(_t - started, 0.1)
				step(_ctx, "out of ammo at boss health %.0f%%" % (boss.health_fraction() * 100.0))
			_steer(player, pickup.global_position)
		elif d > BOSS_RANGE_M:
			_steer(player, boss.global_position)
		else:
			# Circle-strafe at about BOSS_APPROACH_M.
			var away := Vector2(player.global_position.x - boss.global_position.x, player.global_position.z - boss.global_position.z).normalized()
			var side := Vector2(-away.y, away.x) * (1.0 if int(_t / STRAFE_PERIOD_S) % 2 == 0 else -1.0)
			var radial: float = clampf((BOSS_APPROACH_M - d) / BOSS_APPROACH_M, -1.0, 1.0)
			_move((side + away * radial).normalized())
		_combat(player, boss)
		if _t - last_log >= BOSS_LOG_EVERY_S and is_instance_valid(boss):
			last_log = _t
			var box_note: String = ""
			if restock != null and restock.current_box() != null:
				box_note = ", restock box %.1f m away" % restock.current_box().global_position.distance_to(player.global_position)
			step(_ctx, "boss health %.0f%% (exposed %s, distance %.1f m, ammo %d/%d, state %s%s)" % [boss.health_fraction() * 100.0,
				boss.is_exposed(), d, player.gun.magazine, player.gun.reserve, boss.state, box_note])
		if not shot_fight and _t - started > 6.0:
			shot_fight = true
			await shot("%s_boss_fight" % level.floor_id)
		if not shot_phase2 and is_instance_valid(boss) and boss.health_fraction() < 0.45:
			shot_phase2 = true
			await shot("%s_boss_phase2" % level.floor_id)
	_release_all()
	var won: bool = not is_instance_valid(boss) or boss.dead
	if won:
		_floor_stats["boss_s"] = snappedf(_t - started, 0.1)
	_floor_stats["boss_fight_s"] = snappedf(_t - started, 0.1)
	_floor_stats["boss_left_pct"] = 0.0 if won else snappedf(boss.health_fraction() * 100.0, 1.0)
	_floor_stats["rounds_left"] = player.gun.total_rounds() if is_instance_valid(player) else -1
	_floor_stats["health_left"] = snappedf(player.health, 1.0) if is_instance_valid(player) else -1.0
	if level is BossFloor:
		_floor_stats["restocks"] = (level as BossFloor).restock.restocks
	step(_ctx, "boss %s after %.0f s" % ["down" if won else "still up", _t - started])
	if won:
		await frames(20)
		await shot("%s_boss_down" % level.floor_id)
	return won


func _god_tick(player: Player) -> void:
	if god and is_instance_valid(player):
		player.invulnerable_left = maxf(player.invulnerable_left, GOD_INVULNERABLE_S)


func _player_gone(player: Player) -> bool:
	return not is_instance_valid(player) or player.dead


# --- checks of numbers against data -----------------------------------------------------------

func _check_player_numbers(player: Player) -> void:
	var id: String = player.character_id
	step("run", "playing %s (health %.0f/%.0f, weapon %s %d/%d)" % [id, player.health, _max_health(player),
		player.gun.weapon_id, player.gun.magazine, player.gun.reserve])
	check(id == str(report["character"]), "run", "the run plays the character picked in the hub (%s)" % id)


func _max_health(player: Player) -> float:
	return player.max_health


func _try_pause_menu(run: RunScene) -> void:
	_ctx = "pause"
	var player := run.get_node("Player") as Player
	press_action(&"pause")
	await frames(10)
	var open: bool = player.pause_menu.is_open() and get_tree().paused
	check(open, "pause", "Esc opens the pause menu and pauses the game")
	await shot("pause_menu")
	press_action(&"pause")
	await frames(10)
	check(not player.pause_menu.is_open() and not get_tree().paused, "pause", "Esc again closes it and unpauses")
	if player.pause_menu.is_open():
		player.pause_menu.close()


func _pause_menu_open() -> bool:
	var run := get_tree().current_scene as RunScene
	if run == null:
		return false
	var player := run.get_node_or_null("Player") as Player
	return player != null and player.pause_menu.is_open()


# --- helpers -----------------------------------------------------------------------------------

func _wait_scene(kind: Variant, timeout_s: float) -> bool:
	var waited: float = 0.0
	while waited < timeout_s:
		var cur: Node = get_tree().current_scene
		if cur != null and is_instance_of(cur, kind) and cur.is_node_ready():
			return true
		await frames(1)
		waited += 1.0 / 60.0
	return false


func frames(count: int) -> void:
	for _i: int in count:
		await get_tree().process_frame


func physics(count: int) -> void:
	for _i: int in count:
		await get_tree().physics_frame


func press_action(action: StringName) -> void:
	var down := InputEventAction.new()
	down.action = action
	down.pressed = true
	Input.parse_input_event(down)
	var up := InputEventAction.new()
	up.action = action
	up.pressed = false
	Input.parse_input_event.call_deferred(up)


func press_key(key: Key) -> void:
	var down := InputEventKey.new()
	down.keycode = key
	down.physical_keycode = key
	down.pressed = true
	Input.parse_input_event(down)
	var up := InputEventKey.new()
	up.keycode = key
	up.physical_keycode = key
	up.pressed = false
	Input.parse_input_event.call_deferred(up)


func shot(name_of: String) -> void:
	if shots_dir.is_empty():
		return
	if fast:
		RenderingServer.render_loop_enabled = true
	for _i: int in SHOT_SETTLE_FRAMES:
		await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	if fast:
		RenderingServer.render_loop_enabled = false
	if img == null or img.is_empty():
		return
	_shot_index += 1
	var file: String = "%s/%02d_%s.png" % [shots_dir, _shot_index, name_of]
	img.save_png(file)
	(report["shots"] as Array).append(file.get_file())


func step(where: String, text: String) -> void:
	print("[bot %6.1f] %-18s %s" % [_t, where, text])
	(report["steps"] as Array).append("%.1f %s: %s" % [_t, where, text])


func check(ok: bool, where: String, text: String) -> void:
	print("[bot %6.1f] %-18s %s %s" % [_t, where, "PASS" if ok else "FAIL", text])
	if not ok:
		issue("medium", where, "check failed: " + text)


func issue(severity: String, where: String, text: String, echo: bool = true) -> void:
	if echo:
		printerr("[bot ISSUE %s] %s: %s" % [severity, where, text])
	(report["issues"] as Array).append({"severity": severity, "where": where, "text": text, "t": snappedf(_t, 0.1)})


func _v(p: Vector3) -> String:
	return "(%.1f, %.1f, %.1f)" % [p.x, p.y, p.z]


func _finish() -> void:
	_release_all()
	report["errors"] = _logger.take()
	report["kills"] = _kills
	report["damage"] = snappedf(_damage, 0.1)
	report["picks"] = _picks
	report["ending_seen"] = _ending_seen
	report["died_at"] = _died_at
	report["game_time_s"] = snappedf(_t, 0.1)
	var out: String = str(opts.get("out", "user://e2e_report_%s.json" % tag))
	var f := FileAccess.open(out, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(report, "  "))
		f.close()
	print("[bot] DONE %s: %s, %d floors, %d issues, %d engine errors/warnings, report %s" % [tag, report["result"],
		(report["floors"] as Array).size(), (report["issues"] as Array).size(), (report["errors"] as Array).size(),
		ProjectSettings.globalize_path(out)])
	for path: String in [GameState.meta_path, GameState.run_save_path, CharacterUnlocks.save_path]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	get_tree().quit(0)
