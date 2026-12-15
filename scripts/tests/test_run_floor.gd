extends XenoTestScene
## Test: the vertical-slice run. The hub's run scene loads Pump halls floor 1 with the player, the
## AI director, the camera, the point cloud and the run summary. A run starts on PlayerSpawn,
## survives 30 s with the director's threat meter rising. Finishing a floor (Events.floor_completed)
## plays the descent (docs/contracts.md "Floor transition"): the next floor loads one floor height
## below, its arrival stairs meeting the old floor's down stairs; the same player walks down (no
## control, no damage, bobbing and leaning), the stairwells are painted, the old floor's points fade
## once the player is off its flight, the old floor is freed, then Events.floor_entered fires and
## the player stands on the new PlayerSpawn (floor 2, 3, the boss floor, then Act 2's first floor: the
## boss floor has stairs down like any floor), where the act in play becomes 2;
## finishing the run's last floor (Act 4's: the test skips there) opens the ending choice at the
## core; picking an ending ends the run as cleared, banks the data and shows RUN CLEARED
## (test_run_ending covers the endings themselves).
## Uses its own save file and doesn't change scene.
## Play (F6): this is the real run. Better: play the project (F5), which starts at the hub.

## Each checkout shares user://, and test runs can overlap, so the name carries a folder hash.
const TEST_META_PATTERN: String = "user://test_run_floor_meta_%d.json"
const RUN_SCENE_PATH: String = "res://scenes/run/run_pump_halls_01.tscn"
const SETTLE_FRAMES: int = 10
const SURVIVE_S: float = 30.0
const SUMMARY_SPARE_FRAMES: int = 3
const SPAWN_TOLERANCE_M: float = 0.1
## The boss floor has stairs down too, so the run walks down into Act 2's first floor.
const NEW_ACT_FLOOR: String = "crew_quarters_01"
const NEXT_FLOORS: Array[String] = ["pump_halls_02", "pump_halls_03", "pump_halls_boss", NEW_ACT_FLOOR]
const NEW_ACT: int = 2
## No upgrade pick in this test: an open pick pauses the game, which would stop the next descent
## (test_upgrades_run covers the picks).
const NO_PICK_FLOORS: int = 999
## Physics frames for the deferred start of the descent and the stairs painting.
const FLOOR_SWAP_FRAMES: int = 5
## Seconds past descent_s + old_floor_fade_s before a descent counts as stuck.
const DESCENT_SPARE_S: float = 2.0
const STAIRS_MEET_M: float = 0.05
const RUN_FILE: String = "run"
const TRANSITION_KEY: String = "floor_transition."
const TEST_DAMAGE: float = 10.0
## A fresh floor's threat: the director's reset puts it near zero.
const THREAT_AFTER_SWAP: float = 0.05

var _meta_path: String = TEST_META_PATTERN % ProjectSettings.globalize_path("res://").hash()
var _summaries: Array[Dictionary] = []
var _run: RunScene
var _transitions: Array[PackedStringArray] = []
var _entered: Array[String] = []
## At each floor_entered: the Level's floor id, whether LevelNext is gone, whether the old floor is out of the tree.
var _entered_state: Array[Dictionary] = []
var _old_level: Node = null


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

	# Floor to floor: 01 -> 02 -> 03 -> boss -> Act 2 (data/levels.json), the same Player node throughout.
	var upgrades := _run.get_node_or_null(^"Upgrades") as RunUpgrades
	if upgrades != null:
		upgrades.next_pick_at = NO_PICK_FLOORS
	Events.floor_transition_started.connect(func(from_id: String, to_id: String) -> void:
		_transitions.append(PackedStringArray([from_id, to_id])))
	Events.floor_entered.connect(_on_floor_entered)
	var cloud := _run.get_node(^"PointCloud") as PointCloud
	var floor_height: float = Data.num(RUN_FILE, TRANSITION_KEY + "floor_height_m")
	var descent_frames: int = roundi((Data.num(RUN_FILE, TRANSITION_KEY + "descent_s") + Data.num(RUN_FILE, TRANSITION_KEY + "old_floor_fade_s")
		+ DESCENT_SPARE_S) * Engine.physics_ticks_per_second)
	var pivot := player.get_node(^"Pivot") as Node3D
	var health_before: float = player.health_fraction()
	for next_id: String in NEXT_FLOORS:
		var old_enemies: Array[WeakRef] = []
		for enemy: Node in get_tree().get_nodes_in_group(&"enemy"):
			old_enemies.append(weakref(enemy))
		var old := _run.get_node(^"Level") as FloorLevel
		var from_id: String = old.floor_id
		_old_level = old
		var grid := old.get_node(^"Grid") as GeometryInstance3D
		var hole: Variant = grid.get_instance_shader_parameter(FloorLevel.GRID_HOLE_PARAM)
		check(hole is Vector4 and (hole as Vector4).x < (hole as Vector4).z,
			"%s's floor grid has a hole over its down stairs (%s)" % [from_id, hole])
		var down_foot: Vector3 = old.get_stairs_marker(FloorLevel.STAIRS_DOWN_KIND, FloorLevel.STAIRS_FOOT).global_position
		var written_before: int = cloud.total_written
		var entered_before: int = _entered.size()
		Events.floor_completed.emit(from_id)
		if ActRules.act_of(from_id) != ActRules.act_of(next_id):
			# Between acts the loadout screen comes first (test_run_loadout_save covers it).
			await wait_physics_frames(FLOOR_SWAP_FRAMES)
			check(_run.loadout.is_open() and get_tree().paused and _run.get_node_or_null(^"LevelNext") == null,
				"between acts the loadout screen opens before the stairs")
			_run.loadout.choose_continue()
		await wait_physics_frames(FLOOR_SWAP_FRAMES)
		check(_transitions.size() > 0 and _transitions[-1] == PackedStringArray([from_id, next_id]),
			"floor_transition_started(%s, %s) fires" % [from_id, next_id])
		var next_level := _run.get_node_or_null(^"LevelNext") as FloorLevel
		check(next_level != null and next_level.floor_id == next_id and _run.get_node(^"Level") == old,
			"%s loads beside %s while the player goes down" % [next_id, from_id])
		if next_level == null:
			return
		var up_head: Vector3 = next_level.get_stairs_marker(FloorLevel.STAIRS_UP_KIND, FloorLevel.STAIRS_HEAD).global_position
		check(up_head.distance_to(down_foot) < STAIRS_MEET_M and is_equal_approx(next_level.global_position.y, old.global_position.y - floor_height),
			"%s sits %.1f m lower, its arrival stairs meeting the stairs down" % [next_id, floor_height])
		check(_run.descending and player.descending, "the player is walking down the stairs")
		var act_screen := _run.get_node_or_null(^"ActClearedScreen") as ActClearedScreen
		var new_act: bool = ActRules.act_of(from_id) != ActRules.act_of(next_id)
		check(act_screen != null and act_screen.card_showing() == new_act,
			"the act-cleared card shows on the stairs only between acts (%s)" % ("shown" if new_act else "not shown"))
		check(not player.take_damage(TEST_DAMAGE, player.global_position) and is_equal_approx(player.health_fraction(), health_before),
			"the player can't be hurt on the stairs")
		var director_asleep: bool = director.process_mode == Node.PROCESS_MODE_DISABLED
		check(director_asleep, "the director sleeps through the descent")
		check(cloud.total_written > written_before, "both stairwells are painted with points (%d)" % (cloud.total_written - written_before))
		var lowest_bob: float = 0.0
		var strongest_lean: float = 0.0
		var lowest_y: float = player.global_position.y
		var fade_seen_with_old: bool = false
		var both_seen: bool = false
		for _i: int in descent_frames:
			if _entered.size() > entered_before:
				break
			lowest_bob = minf(lowest_bob, pivot.position.y)
			strongest_lean = minf(strongest_lean, pivot.rotation.x)
			lowest_y = minf(lowest_y, player.global_position.y)
			if is_instance_valid(old) and old.is_inside_tree():
				both_seen = both_seen or _run.has_node(^"LevelNext")
				fade_seen_with_old = fade_seen_with_old or cloud.fade_factor(0.0) < 1.0
			await get_tree().physics_frame
		check(lowest_bob < 0.0 and strongest_lean < 0.0, "the body steps and leans down the stairs (bob %.2f m, lean %.1f deg)" % [lowest_bob, rad_to_deg(strongest_lean)])
		check(lowest_y < old.global_position.y - floor_height * 0.5 if is_instance_valid(old) else lowest_y < next_level.global_position.y + floor_height * 0.5,
			"the player goes down to the new floor (lowest %.2f m)" % lowest_y)
		check(both_seen and fade_seen_with_old, "the old floor's points fade while it is still there, then it goes")
		check(_entered.size() == entered_before + 1 and _entered[-1] == next_id, "floor_entered(%s) fires once when the descent ends" % next_id)
		var state: Dictionary = _entered_state[-1] if not _entered_state.is_empty() else {}
		check(state.get("level", "") == next_id and state.get("no_next", false) and state.get("old_out", false),
			"at floor_entered %s is the Level and the old floor is gone" % next_id)
		check(not is_instance_valid(old) or not old.is_inside_tree(), "the old floor is freed")
		next_level = _run.get_node(^"Level") as FloorLevel
		check(next_level != null and next_level.floor_id == next_id, "finishing a floor loads %s" % next_id)
		check(GameState.run_state == GameState.RunState.RUNNING, "the run goes on on %s" % next_id)
		check(_run.get_node(^"Player") == player and player.global_position.distance_to(next_level.get_spawn("PlayerSpawn")) < SPAWN_TOLERANCE_M,
			"the same player stands on %s's PlayerSpawn (%s vs %s)" % [next_id, player.global_position, next_level.get_spawn("PlayerSpawn")])
		check(not player.descending and is_zero_approx(pivot.position.y) and is_zero_approx(pivot.rotation.x),
			"the player has control again, standing straight")
		check(is_equal_approx(player.health_fraction(), health_before), "the player keeps its health on %s" % next_id)
		check(director.process_mode != Node.PROCESS_MODE_DISABLED and director.threat < THREAT_AFTER_SWAP,
			"the director wakes and starts %s from a low threat (%.3f)" % [next_id, director.threat])
		check(old_enemies.all(func(w: WeakRef) -> bool: return w.get_ref() == null),
			"no enemy of the old floor is left (%d were there)" % old_enemies.size())
	check(ActRules.current_act == NEW_ACT, "entering %s puts the run in Act %d" % [NEW_ACT_FLOOR, NEW_ACT])
	# Skip to the run's last floor: finishing it opens the ending choice; an ending ends the run.
	var last_id: String = _run.current_floor_id()
	while not FloorLevel.next_floor_id(last_id).is_empty():
		last_id = FloorLevel.next_floor_id(last_id)
	Events.floor_completed.emit(last_id)
	await wait_physics_frames(FLOOR_SWAP_FRAMES)
	check(_run.ending.is_open() and GameState.run_state == GameState.RunState.RUNNING,
		"finishing the run's last floor (%s) opens the ending choice" % last_id)
	var first_ending: String = _run.ending.available()[0]
	check(_run.ending.choose(first_ending), "an ending can be picked (%s)" % first_ending)
	_run.ending.finish()
	check(GameState.run_state == GameState.RunState.ENDED, "picking an ending ends the run")
	check(_summaries.size() == 1 and bool(_summaries[0].get("cleared", false)), "the summary says the run was cleared")
	check(int(_summaries[0].get("floors", 0)) == NEXT_FLOORS.size() + 1, "the summary counts %d floors" % (NEXT_FLOORS.size() + 1))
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


func _on_floor_entered(floor_id: String) -> void:
	_entered.append(floor_id)
	var level := _run.get_node_or_null(^"Level") as FloorLevel
	_entered_state.append({
		"level": level.floor_id if level != null else "",
		"no_next": not _run.has_node(^"LevelNext"),
		"old_out": _old_level == null or not is_instance_valid(_old_level) or not _old_level.is_inside_tree(),
	})
