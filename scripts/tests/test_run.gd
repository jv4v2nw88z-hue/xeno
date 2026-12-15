extends XenoTestScene
## Test: death ends the run (docs/02-core-loop.md). The run scene puts everyone on their spawns and
## starts a run; kills earn salvaged data; dying ends the run, banks the data in the save file,
## shows the summary and R returns to the hub, where the totals show and a new run can start.
## Uses its own save file (user://test_run_meta_<folder hash>.json), never the real one, and doesn't change scene.
## Play (F6): this is the run scene. Better: play the project (F5), which starts at the hub.

## Each checkout (main and every agent worktree) shares user://, and their test runs can overlap,
## so the file name carries a hash of the project folder.
const TEST_META_PATTERN: String = "user://test_run_meta_%d.json"

var _meta_path: String = TEST_META_PATTERN % ProjectSettings.globalize_path("res://").hash()
const SETTLE_FRAMES: int = 10
const SPARE_FRAMES: int = 3
const SPAWN_TOLERANCE_M: float = 0.1
const HUB_SCENE: PackedScene = preload("res://scenes/hub/hub.tscn")

var _summaries: Array[Dictionary] = []

@onready var _run: RunScene = $Run
@onready var _player: Player = $Run/Player


func setup() -> void:
	GameState.scene_changes_enabled = false
	GameState.meta_path = _meta_path
	if FileAccess.file_exists(_meta_path):
		DirAccess.remove_absolute(_meta_path)
	GameState.load_meta()
	_player.sweep.enabled = false


func run_checks() -> void:
	await wait_physics_frames(SETTLE_FRAMES)
	Events.run_ended.connect(func(summary: Dictionary) -> void: _summaries.append(summary))
	var level := _run.get_node("Level") as GreyBoxLevel
	var tick: int = Engine.physics_ticks_per_second
	var per_kill: int = HubRules.salvage_for_kill("drifter")
	check(GameState.run_state == GameState.RunState.RUNNING, "loading the run scene starts a run")
	check(_player.global_position.distance_to(level.get_spawn("PlayerSpawn")) < SPAWN_TOLERANCE_M, "the player starts on PlayerSpawn")
	var drifter := _run.get_node("DrifterCorridor") as Drifter
	check(drifter.global_position.distance_to(level.get_spawn("DrifterSpawnCorridor")) < SPAWN_TOLERANCE_M,
		"Drifters start on their spawns")

	var started: float = GameState.run_time_s
	await wait_physics_frames(tick)
	check(absf(GameState.run_time_s - started - 1.0) < 0.05, "the run clock runs (%.2f s a second)" % (GameState.run_time_s - started))
	drifter.take_damage(drifter.health, drifter.global_position, _player.global_position)
	check(GameState.run_kills == 1 and GameState.run_data == per_kill, "a kill earns salvaged data (+%d)" % GameState.run_data)
	_player.emitter.try_pulse()
	check(GameState.run_pulses == 1, "pulses are counted")

	# Die: the run ends.
	_player.take_damage(_player.max_health, _player.global_position)
	check(_player.dead and GameState.run_state == GameState.RunState.ENDED, "dying ends the run")
	check(_summaries.size() == 1 and _summaries[0]["kills"] == 1 and _summaries[0]["data"] == per_kill,
		"Events.run_ended carries the summary")
	var hud := _player.get_node("Hud") as PlayerHud
	check(hud.is_death_shown() and not hud.get_node("DeathMessage").text.contains("restart"),
		"the HUD says SIGNAL LOST, without the scene-restart hint")
	check(GameState.meta["runs"] == 1 and GameState.meta["data_banked"] == per_kill, "the data is banked")
	var saved: Variant = JSON.parse_string(FileAccess.get_file_as_string(_meta_path))
	check(saved is Dictionary and int(saved["data_banked"]) == per_kill and int(saved["runs"]) == 1,
		"and saved to disk")
	var clock: float = GameState.run_time_s
	await wait_physics_frames(SPARE_FRAMES)
	check(is_equal_approx(GameState.run_time_s, clock), "the run clock stops")

	# The summary shows after summary_delay_s.
	var summary := _run.get_node("RunSummary") as RunSummary
	check(not summary.shown, "the summary waits a moment (the body falls)")
	await wait_physics_frames(ceili(Data.num("run", "summary_delay_s") * tick) + SPARE_FRAMES)
	check(summary.shown and summary.body_text().contains("DATA SALVAGED +%d" % per_kill) and summary.body_text().contains("BUILD LOST"),
		"then the summary shows what was kept and what was lost")

	# R: back to the hub (not a scene reload).
	_press(&"restart")
	await wait_physics_frames(2)
	check(GameState.last_scene_request == GameState.HUB_SCENE and GameState.run_state == GameState.RunState.NONE,
		"R / Back returns to the hub")
	check(is_instance_valid(_player), "and doesn't just reload the run")

	# The hub shows what was kept and starts a new run.
	var hub := HUB_SCENE.instantiate() as HubScreen
	add_child(hub)
	await wait_physics_frames(2)
	check(hub.stats_text().contains("RUNS 1") and hub.stats_text().contains("SALVAGED DATA: %d" % per_kill),
		"the hub shows the runs and the banked data")
	_press(&"interact")
	await wait_physics_frames(2)
	check(GameState.last_scene_request == GameState.RUN_SCENE, "E / A at the hub starts a new run")
	hub.queue_free()

	# Leave nothing behind.
	DirAccess.remove_absolute(_meta_path)
	GameState.meta_path = GameState.DEFAULT_META_PATH
	GameState.scene_changes_enabled = true


## A real input event (Input.action_press alone never reaches _unhandled_input).
func _press(action: StringName) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = pressed
		Input.parse_input_event(event)
