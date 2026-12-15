extends XenoTestScene
## Test: the act-cleared screen (ActClearedScreen, data/levels.json act_screen, PLACEHOLDER text).
## - A Boss dying (Events.enemy_killed) shows the banner: ACT N CLEARED, <BOSS> IS DOWN, THE WAY DOWN
##   IS OPEN (the last-act line on the run's last floor); it fades after banner_s + banner_fade_s.
##   Any other kill shows nothing.
## - A descent between two acts (Events.floor_transition_started) shows the card: ACT N CLEARED,
##   NEXT: ACT N+1 <NAME>. It stays until Events.floor_entered, then holds card_hold_s and fades.
##   A descent inside one act shows nothing.
## - It hides while the game is paused, and when the run ends.
## Play (F6): nothing to play; the checks run headless. (In a run, RunScene adds one.)

const DATA_FILE: String = "levels"
const KEY: String = "act_screen."
const ENEMIES_FILE: String = "enemies"
const BOSS_SCENE: String = "res://scenes/enemies/boss_act2.tscn"
const DRIFTER_SCENE: String = "res://scenes/enemies/drifter.tscn"
const PHYSICS_FPS: float = 60.0
const SLACK_FRAMES: int = 10
const WAIT_FRAMES: int = 240

var _screen: ActClearedScreen
var _cues: Array[StringName] = []


func setup() -> void:
	_screen = ActClearedScreen.new()
	add_child(_screen)
	_screen.sound_cue.connect(func(cue: StringName) -> void: _cues.append(cue))


func run_checks() -> void:
	await get_tree().process_frame
	check(not _screen.banner_showing() and not _screen.card_showing(), "nothing shows at the start")
	check(_screen.layer == Data.integer(DATA_FILE, KEY + "canvas_layer"), "it draws on its canvas layer (below the upgrade pick)")
	await _check_banner()
	await _check_card()
	await _check_pause_and_end()


func _check_banner() -> void:
	ActRules.enter_floor("crew_quarters_03")
	var drifter := (load(DRIFTER_SCENE) as PackedScene).instantiate() as Enemy
	drifter.process_mode = Node.PROCESS_MODE_DISABLED
	add_child(drifter)
	Events.enemy_killed.emit(drifter, Vector3.ZERO)
	check(not _screen.banner_showing(), "a Drifter's death shows no banner")
	var boss := (load(BOSS_SCENE) as PackedScene).instantiate() as Boss
	boss.process_mode = Node.PROCESS_MODE_DISABLED
	add_child(boss)
	Events.enemy_killed.emit(boss, boss.global_position)
	var name_text: String = Data.text(ENEMIES_FILE, "boss_act2.display_name")
	var want: String = "\n".join([_text("title") % 2, _text("boss_down") % name_text, _text("way_down")])
	check(_screen.banner_showing() and _screen.banner_text() == want, "a boss's death shows the banner (%s)" % _screen.banner_text().replace("\n", " / "))
	check(_cues.has(ActClearedScreen.CUE_BANNER), "the banner fires its sound hook")
	var frames: int = _seconds(Data.num(DATA_FILE, KEY + "banner_s"))
	await wait_physics_frames(frames)
	check(_screen.banner_showing(), "it stays %.1f s" % Data.num(DATA_FILE, KEY + "banner_s"))
	await wait_physics_frames(_seconds(Data.num(DATA_FILE, KEY + "banner_fade_s")) + SLACK_FRAMES)
	check(not _screen.banner_showing(), "then it fades out")
	_screen.show_banner(4, name_text, true)
	check(_screen.banner_text().ends_with(_text("last_act")), "on the run's last floor it reads the last-act line")
	boss.queue_free()
	drifter.queue_free()


func _check_card() -> void:
	Events.floor_transition_started.emit("pump_halls_03", "pump_halls_boss")
	check(not _screen.card_showing(), "a descent inside one act shows no card")
	Events.floor_transition_started.emit("crew_quarters_03", "survey_labs_01")
	var want: String = "\n".join([_text("title") % 2, _text("next") % [3, ActRules.display_name(3)]])
	check(_screen.card_showing() and _screen.card_text() == want, "a descent into the next act shows the card (%s)" % _screen.card_text().replace("\n", " / "))
	check(not _screen.banner_showing(), "the card replaces the banner")
	check(_cues.has(ActClearedScreen.CUE_CARD), "the card fires its sound hook")
	await wait_physics_frames(WAIT_FRAMES)
	check(_screen.card_showing(), "the card stays for the whole walk down")
	Events.floor_entered.emit("survey_labs_01")
	await wait_physics_frames(_seconds(Data.num(DATA_FILE, KEY + "card_hold_s")) - SLACK_FRAMES)
	check(_screen.card_showing(), "it holds %.1f s on the new floor" % Data.num(DATA_FILE, KEY + "card_hold_s"))
	await wait_physics_frames(_seconds(Data.num(DATA_FILE, KEY + "card_fade_s")) + SLACK_FRAMES * 2)
	check(not _screen.card_showing(), "then it fades out")


func _check_pause_and_end() -> void:
	Events.floor_transition_started.emit("survey_labs_03", "cavern_01")
	get_tree().paused = true
	# process_frame fires before the nodes' _process, so give the screen one frame to react.
	await get_tree().process_frame
	await get_tree().process_frame
	check(not _screen.visible, "it hides while the game is paused")
	get_tree().paused = false
	await get_tree().process_frame
	await get_tree().process_frame
	check(_screen.visible and _screen.card_showing(), "and comes back")
	Events.run_ended.emit({"cleared": false})
	check(not _screen.card_showing() and not _screen.banner_showing(), "the run ending hides it")


func _text(key: String) -> String:
	return Data.text(DATA_FILE, KEY + key)


func _seconds(s: float) -> int:
	return ceili(s * PHYSICS_FPS)
