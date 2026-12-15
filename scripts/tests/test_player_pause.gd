extends XenoTestScene
## Test: the pause menu ("pause": Esc / Start). It pauses the game; a slider per audio bus sets
## its volume at once; a shake slider sets the screen-shake strength; Resume saves the settings
## (user://settings.json in the game, a file of this test's own here) and unpauses; Back to hub
## saves and leaves. Saved settings are applied when the menu loads.
## Play (F6): press Esc, drag MUSIC to hear the drone change, Esc again to resume.

const SETTINGS_PATH: String = "user://test_player_pause_settings.json"
const SETTLE_FRAMES: int = 10
const MUSIC_VOLUME: float = 0.5
const SFX_VOLUME: float = 0.0
const SHAKE: float = 0.25
const DB_TOLERANCE: float = 0.01
const INPUT_FLUSH_FRAMES: int = 3

@onready var _player: Player = $Player


func setup() -> void:
	_player.sweep.enabled = false
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS_PATH))
	_player.pause_menu.settings_path = SETTINGS_PATH
	_player.pause_menu.reload_settings()


## Opens the pause menu on settings tab number `index`: a hook for ui_shot screenshots.
func open_pause_tab(index: int) -> void:
	_player.pause_menu.open()
	_player.pause_menu.settings_panel_node().show_tab(SettingsPanel.TABS[clampi(index, 0, SettingsPanel.TABS.size() - 1)])


func run_checks() -> void:
	await wait_physics_frames(SETTLE_FRAMES)
	var menu: PauseMenu = _player.pause_menu
	var music_bus: int = AudioServer.get_bus_index("Music")
	var sfx_bus: int = AudioServer.get_bus_index("SFX")
	check(not menu.is_open() and not get_tree().paused, "the game starts unpaused, menu closed")
	check(menu.volume_sliders.size() == PauseSettings.BUSES.size(), "one volume slider per bus (%d)" % menu.volume_sliders.size())
	check(is_equal_approx(menu.shake_slider.value, Data.num("feedback", "default_shake_strength")), "the shake slider starts at default_shake_strength")

	# The pause input opens it and pauses the game.
	await _press_pause()
	check(menu.is_open() and get_tree().paused, "the pause input opens the menu and pauses the game")
	var before: Vector3 = _player.global_position
	Input.action_press(&"move_right")
	await wait_physics_frames(SETTLE_FRAMES)
	Input.action_release(&"move_right")
	check(_player.global_position.is_equal_approx(before), "the player can't move while paused")

	# Sliders.
	menu.volume_sliders["Music"].value = MUSIC_VOLUME
	menu.volume_sliders["SFX"].value = SFX_VOLUME
	menu.shake_slider.value = SHAKE
	check(absf(AudioServer.get_bus_volume_db(music_bus) - linear_to_db(MUSIC_VOLUME)) < DB_TOLERANCE,
		"the Music slider sets the Music bus at once (%.1f dB)" % AudioServer.get_bus_volume_db(music_bus))
	check(AudioServer.is_bus_mute(sfx_bus), "an SFX slider at zero mutes the SFX bus")

	# Resume: saved and unpaused.
	await _press_pause()
	check(not menu.is_open() and not get_tree().paused, "the pause input again resumes")
	var saved: Dictionary = PauseSettings.load_from(SETTINGS_PATH)
	check(FileAccess.file_exists(SETTINGS_PATH), "closing saves the settings file")
	check(is_equal_approx(saved[PauseSettings.VOLUMES_KEY]["Music"], MUSIC_VOLUME) and is_equal_approx(saved[PauseSettings.SHAKE_KEY], SHAKE),
		"with the Music volume and shake strength (%s)" % str(saved))
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(SETTINGS_PATH))
	check(raw is Dictionary and (raw as Dictionary).has("shake_strength"), "shake_strength is a top-level key (the camera reads it)")

	# Saved settings are applied on load.
	PauseSettings.apply(PauseSettings.defaults())
	check(not AudioServer.is_bus_mute(sfx_bus), "setup: defaults applied")
	menu.reload_settings()
	check(AudioServer.is_bus_mute(sfx_bus) and is_equal_approx(menu.volume_sliders["Music"].value, MUSIC_VOLUME),
		"loading the file applies it again and moves the sliders")

	# Back to hub.
	GameState.scene_changes_enabled = false
	menu.open()
	menu.hub_button.pressed.emit()
	check(not get_tree().paused and GameState.last_scene_request == GameState.HUB_SCENE, "Back to hub unpauses and asks for the hub")
	GameState.scene_changes_enabled = true

	# Clean up: default volumes, no file left behind.
	PauseSettings.apply(PauseSettings.defaults())
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS_PATH))


func _press_pause() -> void:
	var event := InputEventAction.new()
	event.action = &"pause"
	event.pressed = true
	Input.parse_input_event(event)
	var release := InputEventAction.new()
	release.action = &"pause"
	release.pressed = false
	Input.parse_input_event(release)
	# Parsed events are flushed into the scene tree on a later frame.
	for _i: int in INPUT_FLUSH_FRAMES:
		await get_tree().process_frame
