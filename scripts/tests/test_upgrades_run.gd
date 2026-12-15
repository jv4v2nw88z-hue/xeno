extends XenoTestScene
## Test: scanner upgrades in a real run (RunUpgrades in run_pump_halls_01.tscn).
## Finishing Pump halls floor 1 gives the auto scanner for free (a banner on floor 2, no pause, not
## counted towards the cap of 5) and saves it for later runs; it then scans a short ring on its
## own, quietly. A due pick opens on the next floor after the stairs, pauses the game, and a card
## press applies the upgrade to the player's pulse. Upgrades multiply the pulse and sweep stats; the
## echo sends a second wave. With 5 picked held only upgrades are offered. Ending the run closes an
## open pick. The next run starts with the auto scanner but none of the picked upgrades.
## Uses its own save file and doesn't change scene.
## Play (F6): a real run on floor 1 with the auto scanner on and a pick open at once: press 1, 2 or
## 3 (or click a card), or Skip. Watch the short ring the auto scanner sends every few seconds.

const TEST_META_PATTERN: String = "user://test_upgrades_run_meta_%d.json"
const RUN_SCENE_PATH: String = "res://scenes/run/run_pump_halls_01.tscn"
const SEED: int = 777
const SETTLE_FRAMES: int = 10
## Seconds past the descent (descent_s + old_floor_fade_s) before a floor change counts as stuck.
const DESCENT_SPARE_S: float = 2.0
const RUN_FILE: String = "run"
const TRANSITION_KEY: String = "floor_transition."
const FLOOR_2: String = "pump_halls_02"
const AUTO_SCANNER: String = "auto_scanner"
const EXTRA_FRAMES: int = 20
const NEVER: int = 999
const FLOOR_1: String = "pump_halls_01"

var _meta_path: String = TEST_META_PATTERN % ProjectSettings.globalize_path("res://").hash()
var _run: RunScene
var _noises: Array[float] = []
var _pulses_from_auto: int = 0
var _entered: Array[String] = []


func setup() -> void:
	GameState.scene_changes_enabled = false
	GameState.meta_path = _meta_path
	if FileAccess.file_exists(_meta_path):
		DirAccess.remove_absolute(_meta_path)
	GameState.load_meta()
	_run = _make_run()
	if not is_headless():
		_play_mode.call_deferred()


func run_checks() -> void:
	Events.floor_entered.connect(_on_floor_entered)
	await wait_physics_frames(SETTLE_FRAMES)
	var upgrades := _run.get_node(^"Upgrades") as RunUpgrades
	var player := _run.get_node(^"Player") as Player
	check(upgrades != null and upgrades.player == player, "the run has a RunUpgrades node linked to its player")
	check(upgrades.levels.is_empty() and upgrades.picked_count() == 0, "a first run starts with no upgrades")
	var low: int = Data.integer(UpgradeRules.DATA_FILE, "picks.interval_floors_min")
	var high: int = Data.integer(UpgradeRules.DATA_FILE, "picks.interval_floors_max")
	check(upgrades.next_pick_at >= low and upgrades.next_pick_at <= high, "the first pick is due after %d floors (%d..%d)" % [upgrades.next_pick_at, low, high])
	var emitter: PulseEmitter = player.emitter
	var base_range: float = emitter.range_m
	var base_wave: float = emitter.wave_speed
	var base_cooldown: float = emitter.cooldown_s
	var base_life: float = emitter.dot_lifetime
	var base_sweep: float = player.sweep.radius_m

	# Floor 1 done: the story's auto scanner.
	upgrades.next_pick_at = NEVER
	Events.floor_completed.emit(_run.current_floor_id())
	check(upgrades.level_of(AUTO_SCANNER) == 1 and upgrades.story.has(AUTO_SCANNER), "finishing floor 1 gives the auto scanner (story)")
	check(upgrades.picked_count() == 0, "it doesn't count towards the 5")
	check((GameState.meta.get(GameState.META_STORY_UPGRADES, []) as Array).has(AUTO_SCANNER), "it is in the meta progress")
	var saved: Variant = JSON.parse_string(FileAccess.get_file_as_string(_meta_path))
	check(saved is Dictionary and ((saved as Dictionary).get(GameState.META_STORY_UPGRADES, []) as Array).has(AUTO_SCANNER),
		"and saved to the meta file at once")
	await _wait_for_floor(FLOOR_2)
	check(_run.current_floor_id() == FLOOR_2, "the run goes on to floor 2")
	check(upgrades.screen.is_banner_shown() and upgrades.screen.banner_label.text.contains(UpgradeRules.display_name(AUTO_SCANNER)),
		"floor 2 shows the story banner naming the auto scanner")
	check(not get_tree().paused and not upgrades.screen.is_picking(), "the banner doesn't pause the game")

	# The auto scanner scans on its own, quietly, not as a pulse.
	Events.noise_made.connect(_on_noise)
	Events.pulse_emitted.connect(_on_pulse.bind(upgrades.auto_scanner.emitter))
	var interval: float = upgrades.auto_scanner.interval_s
	var scans_before: int = upgrades.auto_scanner.scans
	await wait_physics_frames(roundi(interval * Engine.physics_ticks_per_second) + EXTRA_FRAMES)
	check(upgrades.auto_scanner.scans > scans_before, "the auto scanner scanned by itself within %.1f s" % interval)
	var auto_noise: float = UpgradeRules.level_value(AUTO_SCANNER, 1, "noise_radius_m", 0.0)
	check(_noises.has(auto_noise), "each auto scan is a %.0f m noise" % auto_noise)
	check(_pulses_from_auto == 0, "but not a pulse (no pulse_emitted)")
	check(is_equal_approx(upgrades.auto_scanner.emitter.range_m, UpgradeRules.level_value(AUTO_SCANNER, 1, "range_m", 0.0)),
		"its ring reaches %.0f m" % upgrades.auto_scanner.emitter.range_m)

	# A due pick opens on the next floor, after the stairs, and pauses.
	upgrades.next_pick_at = upgrades.floors_cleared + 1
	Events.floor_completed.emit(_run.current_floor_id())
	check(upgrades.pick_pending and not upgrades.screen.is_picking(), "a due pick waits for the next floor")
	await _wait_for_floor("pump_halls_03")
	check(_run.current_floor_id() == "pump_halls_03", "the run goes on to floor 3")
	check(upgrades.screen.is_picking() and get_tree().paused, "on floor 3 the pick is open and the game paused")
	check(upgrades.current_offers.size() == Data.integer(UpgradeRules.DATA_FILE, "picks.choices"),
		"it offers %d cards" % upgrades.current_offers.size())
	var next_after: int = upgrades.next_pick_at - upgrades.floors_cleared
	check(next_after >= low and next_after <= high, "the next pick is rolled %d floors on" % next_after)
	var chosen: Dictionary = upgrades.current_offers[0]
	upgrades.screen.card_buttons[0].pressed.emit()
	check(not upgrades.screen.is_picking() and not get_tree().paused, "pressing a card closes the pick and unpauses")
	check(upgrades.level_of(chosen[UpgradeRules.OFFER_ID]) == int(chosen[UpgradeRules.OFFER_LEVEL]) and upgrades.picks_taken == 1,
		"the build now holds %s at level %d" % [chosen[UpgradeRules.OFFER_ID], chosen[UpgradeRules.OFFER_LEVEL]])

	# Effects on the player's pulse and sweep.
	upgrades.levels = {AUTO_SCANNER: 1, "longer_range": 2, "faster_wave": 1, "quick_recharge": 3, "long_memory": 1, "wide_sweep": 2}
	upgrades.apply()
	check(is_equal_approx(emitter.range_m, base_range * UpgradeRules.level_value("longer_range", 2, "range_mult", 1.0)), "longer range 2 lengthens the pulse (%.1f m)" % emitter.range_m)
	check(is_equal_approx(emitter.wave_speed, base_wave * UpgradeRules.level_value("faster_wave", 1, "wave_speed_mult", 1.0)), "faster wave speeds it up (%.1f m/s)" % emitter.wave_speed)
	check(is_equal_approx(emitter.cooldown_s, base_cooldown * UpgradeRules.level_value("quick_recharge", 3, "cooldown_mult", 1.0)), "quick recharge 3 cuts the cooldown (%.2f s)" % emitter.cooldown_s)
	check(is_equal_approx(emitter.dot_lifetime, base_life * UpgradeRules.level_value("long_memory", 1, "dot_lifetime_mult", 1.0)), "long memory makes dots last (%.1f s)" % emitter.dot_lifetime)
	check(is_equal_approx(player.sweep.radius_m, base_sweep * UpgradeRules.level_value("wide_sweep", 2, "sweep_radius_mult", 1.0)), "wide sweep 2 reaches %.1f m" % player.sweep.radius_m)
	upgrades.levels = {AUTO_SCANNER: 1}
	upgrades.apply()
	check(is_equal_approx(emitter.range_m, base_range) and is_equal_approx(player.sweep.radius_m, base_sweep), "dropping them restores the base stats")

	# Echo: a second, silent wave from the pulse's origin.
	upgrades.levels = {AUTO_SCANNER: 1, "echo": 1}
	upgrades.apply()
	emitter.cooldown_left = 0.0
	var pulsed: bool = player.try_pulse()
	check(pulsed and upgrades.echo.pending_count() == 1, "a player pulse queues an echo")
	await wait_physics_frames(roundi(UpgradeRules.level_value("echo", 1, "echo_delay_s", 0.0) * Engine.physics_ticks_per_second) + EXTRA_FRAMES)
	check(upgrades.echo.echoes == 1, "the echo wave went out")
	check(is_equal_approx(upgrades.echo.emitter.range_m, emitter.pulse_range_m * UpgradeRules.level_value("echo", 1, "echo_range_mult", 0.0)),
		"at %.1f m, half the pulse's range" % upgrades.echo.emitter.range_m)

	# The cap: 5 picked held -> only upgrades.
	var full: Dictionary[String, int] = {AUTO_SCANNER: 1}
	for id: String in ["longer_range", "faster_wave", "quick_recharge", "long_memory", "wide_sweep"]:
		full[id] = 1
	upgrades.levels = full
	upgrades.apply()
	check(upgrades.picked_count() == 5, "5 picked upgrades held (plus the story one)")
	check(upgrades.open_pick() and upgrades.current_offers.all(func(o: Dictionary) -> bool: return not bool(o[UpgradeRules.OFFER_NEW])),
		"a pick with 5 held offers only upgrades")
	check(upgrades.screen.held_text().contains("5 / 5"), "the pick shows 5 / 5 held")
	upgrades.screen.skip_button.pressed.emit()
	check(not upgrades.screen.is_picking() and not get_tree().paused and upgrades.levels == full, "Skip closes it and changes nothing")

	# The run ends while a pick is open: it closes, nothing stays paused. Floor 3 leads to the act's
	# boss floor, and Acts 2 to 4 follow it, so finish the run's last floor.
	Events.floor_completed.emit(_run.current_floor_id())
	await _wait_for_floor("pump_halls_boss")
	check(_run.current_floor_id() == "pump_halls_boss" and GameState.run_state == GameState.RunState.RUNNING,
		"floor 3 leads on to the boss floor")
	upgrades.open_pick()
	var last_id: String = _run.current_floor_id()
	while not FloorLevel.next_floor_id(last_id).is_empty():
		last_id = FloorLevel.next_floor_id(last_id)
	Events.floor_completed.emit(last_id)
	# The last floor opens the ending choice (agent/endings-heat); picking one ends the run.
	await get_tree().process_frame
	await get_tree().process_frame
	check(_run.ending.is_open(), "finishing the run's last floor opens the ending choice")
	_run.ending.choose(_run.ending.available()[0])
	_run.ending.finish()
	check(GameState.run_state == GameState.RunState.ENDED, "picking an ending ends the run")
	check(not upgrades.screen.is_picking() and not get_tree().paused, "the open pick closed with the run")

	# The next run: the story upgrade stays, the picks don't.
	_run.queue_free()
	await wait_physics_frames(2)
	_run = _make_run()
	await wait_physics_frames(SETTLE_FRAMES)
	var next := _run.get_node(^"Upgrades") as RunUpgrades
	check(next.level_of(AUTO_SCANNER) == 1 and next.story.has(AUTO_SCANNER), "the next run starts with the auto scanner")
	check(next.picked_count() == 0, "and none of the picked upgrades")
	Events.floor_completed.emit(FLOOR_1)
	check(next.level_of(AUTO_SCANNER) == 1 and next.story.size() == 1, "finishing floor 1 again gives nothing twice")
	_entered.clear()
	await _wait_for_floor(FLOOR_2)
	check(not next.screen.is_banner_shown(), "and shows no story banner")

	_run.queue_free()
	await wait_physics_frames(2)
	DirAccess.remove_absolute(_meta_path)
	GameState.meta_path = GameState.DEFAULT_META_PATH
	GameState.load_meta()
	GameState.scene_changes_enabled = true


func _make_run() -> RunScene:
	var run := (load(RUN_SCENE_PATH) as PackedScene).instantiate() as RunScene
	run.name = "Run"
	(run.get_node(^"Upgrades") as RunUpgrades).rng_seed = SEED
	add_child(run)
	return run


func _on_noise(_origin: Vector3, radius: float, _source: Node) -> void:
	_noises.append(radius)


func _on_pulse(_origin: Vector3, _radius: float, source: Node, auto_emitter: PulseEmitter) -> void:
	if source == auto_emitter:
		_pulses_from_auto += 1


## F6: show the auto scanner and a pick straight away.
func _play_mode() -> void:
	await wait_physics_frames(SETTLE_FRAMES)
	var upgrades := _run.get_node(^"Upgrades") as RunUpgrades
	upgrades.grant_story(AUTO_SCANNER)
	upgrades.screen.show_banner(UpgradeRules.story_title(FLOOR_1),
		"%s: %s" % [UpgradeRules.display_name(AUTO_SCANNER), UpgradeRules.story_text(FLOOR_1)])
	upgrades.open_pick()


## Waits through the descent until floor_entered(floor_id) fires, or gives up after the descent's
## length plus a spare.
func _wait_for_floor(floor_id: String) -> void:
	var limit_s: float = Data.num(RUN_FILE, TRANSITION_KEY + "descent_s") + Data.num(RUN_FILE, TRANSITION_KEY + "old_floor_fade_s") + DESCENT_SPARE_S
	var limit: int = roundi(limit_s * Engine.physics_ticks_per_second)
	for _i: int in limit:
		if not _entered.is_empty() and _entered[-1] == floor_id:
			return
		await get_tree().physics_frame


func _on_floor_entered(floor_id: String) -> void:
	_entered.append(floor_id)
