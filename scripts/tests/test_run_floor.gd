extends XenoTestScene
## Test: the vertical-slice run. The hub's run scene loads Pump halls floor 1 with the player, the
## AI director, the camera, the point cloud and the run summary. A run starts on PlayerSpawn,
## survives 30 s with the director's threat meter rising, and finishing the floor
## (Events.floor_completed) ends the run as cleared, banks the data and shows FLOOR CLEARED.
## Uses its own save file and doesn't change scene.
## Play (F6): this is the real run. Better: play the project (F5), which starts at the hub.

## Each checkout shares user://, and test runs can overlap, so the name carries a folder hash.
const TEST_META_PATTERN: String = "user://test_run_floor_meta_%d.json"
const RUN_SCENE_PATH: String = "res://scenes/run/run_pump_halls_01.tscn"
const SETTLE_FRAMES: int = 10
const SURVIVE_S: float = 30.0
const SUMMARY_SPARE_FRAMES: int = 3
const SPAWN_TOLERANCE_M: float = 0.1

var _meta_path: String = TEST_META_PATTERN % ProjectSettings.globalize_path("res://").hash()
var _summaries: Array[Dictionary] = []
var _run: RunScene


func setup() -> void:
	GameState.scene_changes_enabled = false
	GameState.meta_path = _meta_path
	if FileAccess.file_exists(_meta_path):
		DirAccess.remove_absolute(_meta_path)
	GameState.load_meta()
	_run = (load(RUN_SCENE_PATH) as PackedScene).instantiate() as RunScene
	_run.name = "Run"
	add_child(_run)


func run_checks() -> void:
	await wait_physics_frames(SETTLE_FRAMES)
	Events.run_ended.connect(func(summary: Dictionary) -> void: _summaries.append(summary))
	check(GameState.RUN_SCENE == RUN_SCENE_PATH, "the hub starts runs on Pump halls floor 1")
	var level := _run.get_node(^"Level") as FloorLevel
	var player := _run.get_node(^"Player") as Player
	var director := _run.get_node_or_null(^"Director") as Director
	check(level != null, "the run's level is a FloorLevel (Pump halls floor 1)")
	check(director != null, "the run has an AI director")
	check(player != null and player.global_position.distance_to(level.get_spawn("PlayerSpawn")) < SPAWN_TOLERANCE_M,
		"the player starts on PlayerSpawn")
	check(GameState.run_state == GameState.RunState.RUNNING, "loading the run scene starts a run")
	check(not level.get_markers(&"enemy_spawn").is_empty(), "the floor has enemy spawn markers for the director")

	await wait_physics_frames(roundi(SURVIVE_S * Engine.physics_ticks_per_second))
	check(GameState.run_state == GameState.RunState.RUNNING and player.health_fraction() > 0.0,
		"the player survives %d s standing still on the floor" % roundi(SURVIVE_S))
	check(director.threat > 0.0, "the director's threat meter rises with time on the floor (%.3f)" % director.threat)

	Events.floor_completed.emit(level.floor_id)
	check(GameState.run_state == GameState.RunState.ENDED, "finishing the floor ends the run")
	check(_summaries.size() == 1 and bool(_summaries[0].get("cleared", false)), "the summary says the floor was cleared")
	check(int(GameState.meta["runs"]) == 1, "the cleared run is saved in the meta progress")
	var summary := _run.get_node(^"RunSummary") as RunSummary
	await wait_physics_frames(roundi(Data.num("run", "summary_delay_s") * Engine.physics_ticks_per_second) + SUMMARY_SPARE_FRAMES)
	check(summary.shown and summary.find_child("*", true, false) != null, "the run summary shows")
	var title_found: bool = false
	for label: Node in summary.find_children("*", "Label", true, false):
		if (label as Label).text == RunSummary.TITLE_CLEARED:
			title_found = true
	check(title_found, "its title reads %s" % RunSummary.TITLE_CLEARED)

	DirAccess.remove_absolute(_meta_path)
	GameState.meta_path = GameState.DEFAULT_META_PATH
	GameState.scene_changes_enabled = true
