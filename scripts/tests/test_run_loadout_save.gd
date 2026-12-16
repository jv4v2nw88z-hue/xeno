extends XenoTestScene
## Test: between acts in a real run, then save, quit to the hub and resume (RunScene, LoadoutScreen,
## RunSave, GameState.pause_run / resume_run, HubScreen's RESUME RUN). Starts as SGT. OKAFOR at
## heat level 2 on the Act 1 boss floor (run_pump_halls_boss.tscn), with damage taken, a used
## magazine, a decoy, salvaged data and a picked upgrade. Finishing the floor opens the loadout
## screen (game paused, no stairs yet, Events.loadout_opened) showing that run, the floor's story
## upgrade among the permanent ones. SAVE AND RETURN TO HUB writes the save (next act's first floor,
## Act 2), ends nothing (no summary, nothing banked), sends Events.run_paused and asks for the hub.
## The hub then lists RESUME RUN first; START RUN over it warns once. Resuming (after the hub's
## character and heat were changed) takes the save's character and heat, removes the file, and the
## run scene starts on crew_quarters_01 in Act 2 with the same health, ammo, decoys, upgrades,
## story upgrade, pick counters and stats (the floor's and act's salvage included), running (Events.run_resumed). A broken save is ignored.
## Doesn't change scene. Play (F6): the boss floor run; finish it with the debug keys.

const BOSS_RUN: PackedScene = preload("res://scenes/run/run_pump_halls_boss.tscn")
const HUB_SCENE: PackedScene = preload("res://scenes/hub/hub.tscn")
const CHARACTER: String = "okafor"
const OTHER_CHARACTER: String = "warden_7"
const HEAT: int = 2
const BOSS_FLOOR: String = "pump_halls_boss"
const NEXT_FLOOR: String = "crew_quarters_01"
const PICKED: String = "longer_range"
const DAMAGE: float = 23.0
const SHOTS: int = 2
const DATA_HELD: int = 41
const KILLS: int = 9
const SETTLE_FRAMES: int = 10
const OPEN_FRAMES: int = 4
## Health that may come back (regeneration) in the few frames before the screen opens.
const HEALTH_SLACK: float = 5.0
const CHARACTERS_FILE_KEY: String = "characters"

var _run: RunScene
var _opened: Array[String] = []
var _paused: Array[String] = []
var _resumed: Array[String] = []
var _ended: int = 0


func setup() -> void:
	GameState.scene_changes_enabled = false
	GameState.selected_character = CHARACTER
	HeatRules.set_level(HEAT)
	Events.loadout_opened.connect(func(_act: int, next_id: String) -> void: _opened.append(next_id))
	Events.run_paused.connect(func(floor_id: String) -> void: _paused.append(floor_id))
	Events.run_resumed.connect(func(floor_id: String) -> void: _resumed.append(floor_id))
	Events.run_ended.connect(func(_summary: Dictionary) -> void: _ended += 1)
	_run = _add_run(BOSS_RUN)


func _add_run(scene: PackedScene) -> RunScene:
	var run := scene.instantiate() as RunScene
	run.name = "Run"
	add_child(run)
	var player := run.get_node("Player") as Player
	player.sweep.enabled = false
	return run


func run_checks() -> void:
	await wait_physics_frames(SETTLE_FRAMES)
	var player := _run.get_node("Player") as Player
	check(player.character_id == CHARACTER and _run.current_floor_id() == BOSS_FLOOR, "the run starts as %s on %s" % [CHARACTER, BOSS_FLOOR])
	# Some run to keep.
	player.take_damage(DAMAGE, player.global_position + Vector3.FORWARD)
	player.gun.magazine = maxi(player.gun.magazine - SHOTS, 0)
	player.power_ups.add_decoys(1)
	GameState.run_data = DATA_HELD
	GameState.run_kills = KILLS
	var upgrades := RunSave.find_upgrades(_run)
	upgrades.levels[PICKED] = 1
	upgrades.apply()
	var health: float = player.health
	var magazine: int = player.gun.magazine
	var reserve: int = player.gun.reserve
	var decoys: int = player.power_ups.decoys
	var meta_data: int = int(GameState.meta["data_banked"])

	Events.floor_completed.emit(BOSS_FLOOR)
	await wait_physics_frames(OPEN_FRAMES)
	var screen: LoadoutScreen = _run.loadout
	check(screen.is_open() and get_tree().paused and _run.get_node_or_null(^"LevelNext") == null,
		"finishing the act's boss floor opens the loadout screen, paused, before the stairs")
	check(_opened == [NEXT_FLOOR], "Events.loadout_opened names the next act's first floor")
	check(screen.character_id() == CHARACTER and screen.character_text().contains(Data.text("loadout", "text.health") % [roundi(health), roundi(player.max_health)]),
		"the screen shows this run's character and health")
	var story: PackedStringArray = upgrades.story
	check(not story.is_empty() and screen.permanent_text().contains(UpgradeRules.display_name(story[0])),
		"the boss floor's story upgrade is listed as permanent (%s)" % ", ".join(story))
	check(" ".join(screen.slot_texts()).contains(UpgradeRules.display_name(PICKED)), "the picked upgrade fills a slot")
	var story_ids: PackedStringArray = story.duplicate()
	var next_pick_at: int = upgrades.next_pick_at
	var cleared: int = upgrades.floors_cleared

	screen.choose_pause()
	await get_tree().process_frame
	var save: Dictionary = GameState.saved_run()
	check(not get_tree().paused and GameState.run_state == GameState.RunState.NONE and _ended == 0,
		"SAVE AND RETURN unpauses and stops the run without ending it")
	check(GameState.last_scene_request == GameState.HUB_SCENE and _paused == [NEXT_FLOOR], "it goes to the hub (Events.run_paused)")
	check(int(GameState.meta["data_banked"]) == meta_data, "nothing is banked")
	check(not save.is_empty() and save[RunSave.KEY_FLOOR] == NEXT_FLOOR and int(save[RunSave.KEY_ACT]) == 2
		and save[RunSave.KEY_CHARACTER] == CHARACTER and int(save[RunSave.KEY_HEAT_LEVEL]) == HEAT,
		"the save holds the next floor, Act 2, the character and the heat level")

	_run.queue_free()
	await get_tree().process_frame
	await _check_hub()

	GameState.selected_character = OTHER_CHARACTER
	HeatRules.set_level(0)
	check(GameState.resume_run(), "resume_run picks the saved run up")
	check(not GameState.has_saved_run() and GameState.selected_character == CHARACTER and GameState.heat_level == HEAT
		and GameState.last_scene_request == GameState.RUN_SCENE,
		"the save is used up, its character and heat are back, and the run scene is asked for")
	# Checked as soon as the run scene is ready, before a physics frame lets the player pick
	# anything up on the new floor.
	_run = _add_run(load(GameState.RUN_SCENE) as PackedScene)
	player = _run.get_node("Player") as Player
	upgrades = RunSave.find_upgrades(_run)
	check(_run.current_floor_id() == NEXT_FLOOR and ActRules.current_act == 2 and _resumed == [NEXT_FLOOR],
		"the resumed run starts on %s in Act 2 (Events.run_resumed)" % NEXT_FLOOR)
	check(GameState.run_state == GameState.RunState.RUNNING and player.character_id == CHARACTER, "it runs, as %s" % CHARACTER)
	# Against the save itself: health can tick up between the snapshot above and the save.
	var kept: Dictionary = save[RunSave.KEY_PLAYER]
	check(is_equal_approx(player.health, float(kept["health"])) and absf(player.health - health) < HEALTH_SLACK
		and player.gun.magazine == magazine and player.gun.reserve == reserve and player.power_ups.decoys == decoys,
		"health %.0f, ammo %d + %d and %d decoys are kept (saved %.0f, %d + %d, %d)" % [player.health, player.gun.magazine, player.gun.reserve, player.power_ups.decoys, health, magazine, reserve, decoys])
	check(upgrades.levels.get(PICKED, 0) == 1 and Array(upgrades.story) == Array(story_ids)
		and upgrades.next_pick_at == next_pick_at and upgrades.floors_cleared == cleared,
		"the picked upgrade, the story upgrade and the pick counters are kept")
	var stats: Dictionary = save[RunSave.KEY_STATS]
	check(int(stats["data"]) > DATA_HELD and GameState.run_data == int(stats["data"]) and GameState.run_kills == KILLS
		and _run.floors_cleared == int(save[RunSave.KEY_FLOORS_CLEARED]) and _run.floors_cleared > 0,
		"salvaged data (%d, with the floor and act bonus), kills and floors cleared are kept" % GameState.run_data)
	await wait_physics_frames(SETTLE_FRAMES)
	check(not _run.loadout.is_open() and not get_tree().paused and GameState.run_state == GameState.RunState.RUNNING,
		"no loadout screen on the way in, and the run goes on")

	check(not RunSave.is_valid({RunSave.KEY_VERSION: RunSave.VERSION, RunSave.KEY_FLOOR: "no_such_floor", RunSave.KEY_CHARACTER: CHARACTER})
		and not RunSave.is_valid({RunSave.KEY_VERSION: 0, RunSave.KEY_FLOOR: NEXT_FLOOR, RunSave.KEY_CHARACTER: CHARACTER}),
		"a save with an unknown floor or an old version is refused")
	var file := FileAccess.open(GameState.run_save_path, FileAccess.WRITE)
	file.store_string("{ not json")
	file.close()
	check(not GameState.has_saved_run() and not GameState.resume_run(), "a broken save file is ignored")
	GameState.discard_saved_run()
	HeatRules.set_level(0)


func _check_hub() -> void:
	var hub := HUB_SCENE.instantiate() as HubScreen
	add_child(hub)
	await get_tree().process_frame
	var resume := hub.find_child("Resume", true, false) as Control
	check(resume != null and resume.is_visible_in_tree() and hub.resume_text().contains(Data.text(CHARACTERS_FILE_KEY, CHARACTER + ".display_name").to_upper()),
		"the hub's dock shows RESUME RUN, with the character (%s)" % hub.resume_text())
	check(not hub.start_new_run() and GameState.has_saved_run() and hub.last_message == Data.text("loadout", "hub.abandon_warning"),
		"START RUN over a saved run warns first and keeps the save")
	hub.move_cursor(0)
	check(not hub.confirm_new_run, "moving off it clears the warning")
	hub.queue_free()
	await get_tree().process_frame

