extends XenoTestScene
## Test: the run's endings (docs/07-story-world.md, data/endings.json, all placeholder). A run that
## finishes its last floor (Act 4's) opens the EndingScreen at the core instead of ending at once:
## the director sleeps, the player has no control and can't be hurt. The two open endings can be
## picked, the third stays locked until a run has been cleared with every character, the keys move
## the choice past locked rows, and reading the last line ends the run as cleared with that ending:
## the summary names it and its data bonus, and the meta save records the win, the ending and the
## character. With the meta save holding every other character, the third ending opens.
## Uses its own save file and doesn't change scene.
## Play (F6): starts on the cavern's first floor; F1 shows the floor. Finish it to see the ending choice
## (better: play run_cavern_01 and use the stub objective).

const TEST_META_PATTERN: String = "user://test_run_ending_meta_%d.json"
const RUN_SCENE_PATH: String = "res://scenes/run/run_cavern_01.tscn"
const SETTLE_FRAMES: int = 10
const DEFERRED_FRAMES: int = 5
const SUMMARY_SPARE_FRAMES: int = 3
const ENDINGS_FILE: String = "endings"
const CHARACTERS_FILE: String = "characters"
const OPEN_ENDINGS: Array[String] = ["seal", "pulse"]
const LOCKED_ENDING: String = "third"
const PICK: String = "pulse"
const TEST_KILLS_DATA: int = 20
const TEST_DAMAGE: float = 10.0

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
	var player := _run.get_node(^"Player") as Player
	var director := _run.get_node(^"Director")
	var screen: EndingScreen = _run.ending
	check(screen != null and not screen.is_open(), "the run scene has an ending screen, closed during play")
	check(GameState.run_state == GameState.RunState.RUNNING, "the run is under way")
	GameState.run_data = TEST_KILLS_DATA

	var last_id: String = _run.current_floor_id()
	while not FloorLevel.next_floor_id(last_id).is_empty():
		last_id = FloorLevel.next_floor_id(last_id)
	check(ActRules.act_of(last_id) == ActRules.acts()[ActRules.acts().size() - 1], "the run's last floor (%s) is in the last act" % last_id)
	Events.floor_completed.emit(last_id)
	await wait_physics_frames(DEFERRED_FRAMES)
	# The kills plus what the last floor and its act pay (data/run.json "salvage").
	var earned: int = GameState.run_data
	check(screen.is_open() and screen.step == EndingScreen.Step.CHOOSING, "finishing the last floor opens the ending choice")
	check(GameState.run_state == GameState.RunState.RUNNING, "the run doesn't end before an ending is picked")
	check(director.process_mode == Node.PROCESS_MODE_DISABLED, "the director sleeps during the choice")
	check(player.descending and not player.take_damage(TEST_DAMAGE, player.global_position),
		"the player has no control and can't be hurt during the choice")

	var order: PackedStringArray = Data.texts(ENDINGS_FILE, "order")
	for id: String in OPEN_ENDINGS:
		check(order.has(id) and screen.available().has(id), "the ending '%s' is offered and open" % id)
	var characters: PackedStringArray = Data.entries(CHARACTERS_FILE)
	if characters.size() > 1:
		check(order.has(LOCKED_ENDING) and not screen.available().has(LOCKED_ENDING),
			"the third ending is offered but locked (no runs cleared with the other characters)")
		check(not screen.choose(LOCKED_ENDING), "a locked ending can't be picked")
	check(screen.body_text().contains(Data.text(ENDINGS_FILE, "locked_text")) or characters.size() <= 1,
		"the locked ending shows as locked")

	# Keys: down walks the open endings and wraps past the locked one.
	var seen: Dictionary = {}
	for _i: int in order.size() + 1:
		seen[order[screen.selected]] = true
		_press(&"ui_down")
		await get_tree().process_frame
	check(seen.has(OPEN_ENDINGS[0]) and seen.has(OPEN_ENDINGS[1]), "down moves the choice through the open endings")
	check(characters.size() <= 1 or not seen.has(LOCKED_ENDING), "the choice skips the locked ending")

	var before_banked: int = int(GameState.meta["data_banked"])
	check(screen.choose(PICK) and screen.step == EndingScreen.Step.READING, "picking '%s' shows its lines" % PICK)
	var lines: PackedStringArray = Data.texts(ENDINGS_FILE, "endings.%s.lines" % PICK)
	check(screen.body_text() == lines[0], "the first line shows")
	for i: int in range(1, lines.size()):
		_press(&"ui_accept")
		await get_tree().process_frame
		check(screen.body_text() == lines[i] and GameState.run_state == GameState.RunState.RUNNING,
			"Enter shows line %d, the run still going" % (i + 1))
	_press(&"ui_accept")
	await get_tree().process_frame
	check(screen.step == EndingScreen.Step.DONE and GameState.run_state == GameState.RunState.ENDED,
		"Enter on the last line ends the run")

	check(_summaries.size() == 1, "the run ends once")
	if _summaries.is_empty():
		return
	var summary: Dictionary = _summaries[0]
	var bonus: int = Data.integer(ENDINGS_FILE, "endings.%s.data_bonus" % PICK)
	check(bool(summary["cleared"]) and summary["ending"] == PICK, "the summary: cleared, with ending '%s'" % PICK)
	check(int(summary["ending_bonus"]) == bonus and int(summary["data"]) == earned + bonus,
		"the ending's data bonus is added (+%d)" % bonus)
	check(int(GameState.meta["data_banked"]) == before_banked + earned + bonus, "the data is banked")
	check(int(GameState.meta["wins"]) == 1 and GameState.has_seen_ending(PICK)
		and (GameState.meta[GameState.META_CLEARED_WITH] as Array).has(GameState.selected_character),
		"the meta save records the win, the ending and the character")
	GameState.load_meta()
	check(int(GameState.meta["wins"]) == 1 and GameState.has_seen_ending(PICK), "the win and the ending survive a reload of the save")
	var run_summary := _run.get_node(^"RunSummary") as RunSummary
	await wait_physics_frames(roundi(Data.num("run", "summary_delay_s") * Engine.physics_ticks_per_second) + SUMMARY_SPARE_FRAMES)
	var shown: String = Data.text(ENDINGS_FILE, "endings.%s.display_name" % PICK)
	check(run_summary.shown and run_summary.body_text().contains(shown), "the run summary names the ending")

	# The third ending: open once every other character has a cleared run.
	var others: Array = []
	for id: String in characters:
		if id != GameState.selected_character:
			others.append(id)
	GameState.meta[GameState.META_CLEARED_WITH] = others
	check(EndingScreen.is_unlocked(LOCKED_ENDING), "the third ending opens once every character has cleared a run")
	if not others.is_empty():
		GameState.meta[GameState.META_CLEARED_WITH] = others.slice(1)
		check(not EndingScreen.is_unlocked(LOCKED_ENDING), "one character short, it stays locked")

	DirAccess.remove_absolute(_meta_path)
	GameState.meta_path = GameState.DEFAULT_META_PATH
	GameState.scene_changes_enabled = true


func _press(action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	get_viewport().push_input(event)
	var release := InputEventAction.new()
	release.action = action
	release.pressed = false
	get_viewport().push_input(release)
