class_name XenoTestScene
extends Node3D
## Base for every scene in scenes/tests/.
## Played normally (F6) it does nothing special: the scene is a sandbox for the system.
## Started headless (tools/run_tests.ps1) it awaits run_checks(), prints a PASS/FAIL line per check
## and quits with the number of failed checks as the exit code.
##
## Subclasses override run_checks() (it may await frames) and setup() instead of _ready().

const HEADLESS_DISPLAY: String = "headless"
## Rounds of (real-time wait, frame) that let the audio server release stopped playbacks.
const AUDIO_DRAIN_ROUNDS: int = 3
const AUDIO_DRAIN_MS: int = 40

var _checks: int = 0
var _failures: PackedStringArray = PackedStringArray()


## Headless test runs never touch the player's real save (user://meta.json): each scene gets its own
## fresh meta file (named by project folder hash and scene), deleted when it finishes.
const SCENE_META_PATTERN: String = "user://test_meta_%d_%s.json"
## The same for the paused-run save (user://run_save.json).
const SCENE_RUN_SAVE_PATTERN: String = "user://test_run_save_%d_%s.json"


## The save files switch here, not in _ready(): children are ready before their parent, so a child
## that reads GameState.meta in its own _ready() (RunUpgrades and the saved story upgrades) would
## otherwise see the player's real save, and a test would depend on what that save holds.
func _enter_tree() -> void:
	# Character unlock progress goes to a file of this scene's own, never the player's save.
	CharacterUnlocks.save_path = CharacterUnlocks.TEST_SAVE_PATTERN % scene_file_path.get_file().get_basename()
	if is_headless():
		_use_test_meta()


func _ready() -> void:
	setup()
	if is_headless():
		_run_headless.call_deferred()


func _use_test_meta() -> void:
	GameState.meta_path = SCENE_META_PATTERN % [ProjectSettings.globalize_path("res://").hash(), scene_file_path.get_file().get_basename()]
	if FileAccess.file_exists(GameState.meta_path):
		DirAccess.remove_absolute(GameState.meta_path)
	GameState.load_meta()
	GameState.run_save_path = SCENE_RUN_SAVE_PATTERN % [ProjectSettings.globalize_path("res://").hash(), scene_file_path.get_file().get_basename()]
	GameState.discard_saved_run()


func is_headless() -> bool:
	return DisplayServer.get_name() == HEADLESS_DISPLAY


## Override for scene setup that must happen in both modes.
func setup() -> void:
	pass


## Override with the checks for this system. May await frames.
func run_checks() -> void:
	await get_tree().process_frame


func check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		print("  PASS  ", message)
	else:
		_failures.append(message)
		printerr("  FAIL  ", message)


func wait_physics_frames(count: int) -> void:
	for _i: int in count:
		await get_tree().physics_frame


func _run_headless() -> void:
	print("TEST ", scene_file_path)
	await run_checks()
	print("RESULT %s: %d checks, %d failed" % [scene_file_path, _checks, _failures.size()])
	if GameState.meta_path != GameState.DEFAULT_META_PATH and FileAccess.file_exists(GameState.meta_path):
		DirAccess.remove_absolute(GameState.meta_path)
	if GameState.run_save_path != GameState.DEFAULT_RUN_SAVE_PATH:
		GameState.discard_saved_run()
	await _stop_audio()
	get_tree().quit(_failures.size())


## Quitting while a sound plays leaks its playback (Godot 4.8 prints it as an error at exit). With
## --fixed-fps the game runs faster than real time but the audio thread mixes in real time, so a
## sound can still be "playing" long after its game-time length. First stop the game, so no enemy
## voice or timer can start a new sound while we drain (a Drifter's moan restarting during the
## drain was the old 1-in-N flake). Then, every round, stop every player and give the audio thread
## real time (and the main loop a frame) to hand the playbacks back.
func _stop_audio() -> void:
	for node: Node in get_tree().root.get_children():
		node.process_mode = Node.PROCESS_MODE_DISABLED
	for i: int in AUDIO_DRAIN_ROUNDS:
		for player: Node in _audio_players():
			player.call(&"stop")
		OS.delay_msec(AUDIO_DRAIN_MS)
		await get_tree().process_frame


func _audio_players() -> Array[Node]:
	var players: Array[Node] = get_tree().root.find_children("*", "AudioStreamPlayer", true, false)
	players.append_array(get_tree().root.find_children("*", "AudioStreamPlayer3D", true, false))
	return players
