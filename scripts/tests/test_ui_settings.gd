extends XenoTestScene
## Test: the settings system (Settings autoload, PauseSettings, InputBindings, SettingsPanel;
## data/settings.json). Settings save and load back the same; a file full of junk loads as
## defaults, and so does no file; applying sets the FPS cap, render and UI scale, the brightness pass, the FPS readout,
## the stick deadzone, the camera mode and the screen effects (PostFx); rebinding swaps an input
## another action had and RESET TAB brings the defaults back; a capture takes the next key and Esc
## cancels it; losing focus mutes and opens the pause menu when those are on. The look (UiSettingsLook,
## Brian's mockup): A / D and LB / RB step through the tabs, the tabs carry icons, keyboard binds sit
## in green boxes and gamepad binds in amber ones, readouts read "[ 50% ]", and a palette change
## re-colours the boxes.
## Play (F6): the settings panel on its own. Tabs across the top, Esc cancels a rebind.

const SETTINGS_PATH: String = "user://test_ui_settings.json"
const SETTLE_FRAMES: int = 3
const TOLERANCE: float = 0.001
const PICK_FPS: int = 60
const PICK_RENDER: float = 0.75
const PICK_UI: float = 1.1
const PICK_CROSSHAIR: float = 0.5
const PICK_BRIGHTNESS: float = 1.25
const PICK_DEADZONE: float = 0.35
const PICK_GRAIN: float = 0.5
const PICK_EFFECTS: float = 0.0
const REBIND_ACTION: String = "pulse"
const OTHER_ACTION: String = "reload"
const CAPTURE_KEY: Key = KEY_F7
const DEADZONE_ACTION: String = "move_up"

var _panel: SettingsPanel
var _fake_menu: FakePauseMenu
var _applied: int = 0


## Stands in for the pause menu: counts open() calls.
class FakePauseMenu extends Node:
	var opened: int = 0

	func open() -> void:
		opened += 1


func setup() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS_PATH))
	var layer := CanvasLayer.new()
	add_child(layer)
	_panel = SettingsPanel.new()
	_panel.settings_path = SETTINGS_PATH
	layer.add_child(_panel)
	_panel.reload_settings()
	_fake_menu = FakePauseMenu.new()
	add_child(_fake_menu)
	_fake_menu.add_to_group(Data.text("settings", "pause_menu_group"))
	Events.settings_applied.connect(func() -> void: _applied += 1)


func run_checks() -> void:
	for _i: int in SETTLE_FRAMES:
		await get_tree().process_frame
	_check_defaults()
	_check_round_trip()
	_check_junk()
	_check_apply()
	_check_post_fx()
	await _check_camera()
	_check_rebind()
	_check_capture()
	_check_tabs()
	_check_tab_keys()
	_check_look()
	_check_focus_loss()
	# Leave everything as a fresh start finds it.
	Settings.apply(PauseSettings.defaults())
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS_PATH))


func _check_defaults() -> void:
	var fresh: Dictionary = PauseSettings.defaults()
	check(str(fresh[PauseSettings.WINDOW_MODE_KEY]) == Data.text("settings", "defaults.window_mode"),
		"defaults come from data/settings.json")
	check(str(fresh[PauseSettings.CAMERA_MODE_KEY]) == Data.text("view", "camera_mode"),
		"the camera default comes from data/view.json")
	check(PauseSettings.sanitize(Settings.current) == fresh, "a headless run starts from the defaults")
	check(_panel.tab_buttons.size() == SettingsPanel.TABS.size(), "the panel has a button per tab")


func _check_round_trip() -> void:
	var picked: Dictionary = PauseSettings.defaults()
	picked[PauseSettings.MAX_FPS_KEY] = PICK_FPS
	picked[PauseSettings.RENDER_SCALE_KEY] = PICK_RENDER
	picked[PauseSettings.SHOW_FPS_KEY] = true
	picked[PauseSettings.WINDOW_MODE_KEY] = "fullscreen"
	picked[PauseSettings.CAMERA_MODE_KEY] = "fixed"
	picked[PauseSettings.BINDINGS_KEY] = InputBindings.rebind({}, REBIND_ACTION, InputBindings.SLOT_KB,
		InputBindings.encode(_key(CAPTURE_KEY)))
	check(PauseSettings.save_to(picked, SETTINGS_PATH), "settings save")
	var loaded: Dictionary = PauseSettings.load_from(SETTINGS_PATH)
	check(int(loaded[PauseSettings.MAX_FPS_KEY]) == PICK_FPS, "the FPS cap loads back")
	check(absf(float(loaded[PauseSettings.RENDER_SCALE_KEY]) - PICK_RENDER) < TOLERANCE, "render scale loads back")
	check(bool(loaded[PauseSettings.SHOW_FPS_KEY]), "a toggle loads back")
	check(str(loaded[PauseSettings.WINDOW_MODE_KEY]) == "fullscreen", "the window mode loads back")
	check(str(loaded[PauseSettings.CAMERA_MODE_KEY]) == "fixed", "the camera mode loads back")
	check(InputBindings.code_with(loaded[PauseSettings.BINDINGS_KEY], REBIND_ACTION, InputBindings.SLOT_KB)
		== InputBindings.encode(_key(CAPTURE_KEY)), "a rebound key loads back")


func _check_junk() -> void:
	var junk: Dictionary = {
		PauseSettings.MAX_FPS_KEY: 77,
		PauseSettings.RENDER_SCALE_KEY: 9.0,
		PauseSettings.WINDOW_MODE_KEY: "sideways",
		PauseSettings.VSYNC_KEY: "yes",
		PauseSettings.BINDINGS_KEY: {REBIND_ACTION: {"kb": "key:not_a_number", "pad": "key:65"}, "no_such_action": {"kb": "key:65"}},
	}
	var clean: Dictionary = PauseSettings.sanitize(junk)
	var fresh: Dictionary = PauseSettings.defaults()
	check(int(clean[PauseSettings.MAX_FPS_KEY]) == int(fresh[PauseSettings.MAX_FPS_KEY]), "an FPS cap not on the list is dropped")
	check(absf(float(clean[PauseSettings.RENDER_SCALE_KEY]) - PauseSettings.range_of(PauseSettings.RENDER_SCALE_KEY)[1]) < TOLERANCE,
		"a number past its range is clamped")
	check(str(clean[PauseSettings.WINDOW_MODE_KEY]) == str(fresh[PauseSettings.WINDOW_MODE_KEY]), "an unknown choice is dropped")
	check(bool(clean[PauseSettings.VSYNC_KEY]) == bool(fresh[PauseSettings.VSYNC_KEY]), "a toggle that isn't true or false is dropped")
	check((clean[PauseSettings.BINDINGS_KEY] as Dictionary).is_empty(), "bad and unknown bindings are dropped")
	check(PauseSettings.load_from("user://test_ui_settings_missing.json") == fresh, "no file loads as the defaults")


func _check_apply() -> void:
	var before: int = _applied
	_panel.set_setting(PauseSettings.MAX_FPS_KEY, PICK_FPS)
	_panel.set_setting(PauseSettings.RENDER_SCALE_KEY, PICK_RENDER)
	_panel.set_setting(PauseSettings.UI_SCALE_KEY, PICK_UI)
	_panel.set_setting(PauseSettings.CROSSHAIR_OPACITY_KEY, PICK_CROSSHAIR)
	_panel.set_setting(PauseSettings.BRIGHTNESS_KEY, PICK_BRIGHTNESS)
	_panel.set_setting(PauseSettings.SHOW_FPS_KEY, true)
	_panel.set_setting(PauseSettings.STICK_DEADZONE_KEY, PICK_DEADZONE)
	var root: Window = get_tree().root
	check(_applied > before, "every change tells the game (settings_applied)")
	check(Engine.max_fps == PICK_FPS, "FPS CAP sets the engine's frame cap")
	check(absf(root.scaling_3d_scale - PICK_RENDER) < TOLERANCE, "RENDER SCALE sets the 3D scale")
	check(absf(root.content_scale_factor - PICK_UI) < TOLERANCE, "UI SCALE scales the menus and HUD")
	check(_panel.sliders.has(PauseSettings.CROSSHAIR_OPACITY_KEY), "ACCESS has a CROSSHAIR opacity slider")
	check(absf(Settings.num(PauseSettings.CROSSHAIR_OPACITY_KEY) - PICK_CROSSHAIR) < TOLERANCE,
		"CROSSHAIR sets the crosshair opacity")
	check(Settings.brightness_shown(), "brightness other than 100% draws the brightness pass")
	check(Settings.fps_shown(), "SHOW FPS shows the readout")
	check(absf(InputMap.action_get_deadzone(DEADZONE_ACTION) - PICK_DEADZONE) < TOLERANCE, "STICK DEADZONE sets the move deadzone")
	check(_panel.save(), "the panel saves")
	check(PauseSettings.load_from(SETTINGS_PATH) == PauseSettings.sanitize(_panel.settings), "what the panel saved loads back the same")
	_panel.set_setting(PauseSettings.BRIGHTNESS_KEY, 1.0)
	_panel.set_setting(PauseSettings.SHOW_FPS_KEY, false)
	check(not Settings.brightness_shown(), "brightness 100% skips the brightness pass")
	check(not Settings.fps_shown(), "SHOW FPS off hides the readout")


func _check_post_fx() -> void:
	var post := PostFx.new()
	add_child(post)
	_panel.set_setting(PauseSettings.FILM_GRAIN_KEY, PICK_GRAIN)
	_panel.set_setting(PauseSettings.SCREEN_EFFECTS_KEY, PICK_EFFECTS)
	var grain: float = float(post.material.get_shader_parameter(&"grain_amount"))
	var chroma: float = float(post.material.get_shader_parameter(&"chroma_base_px"))
	check(absf(grain - Data.num("fx", "post.grain_amount") * PICK_GRAIN) < TOLERANCE, "FILM GRAIN scales the grain")
	check(absf(chroma) < TOLERANCE, "SCREEN EFFECTS 0 turns off the colour split")
	_panel.reset_tab(SettingsPanel.TAB_ACCESS)
	grain = float(post.material.get_shader_parameter(&"grain_amount"))
	check(absf(grain - Data.num("fx", "post.grain_amount")) < TOLERANCE, "RESET TAB brings the grain back")
	post.queue_free()


func _check_camera() -> void:
	var camera := TopDownCamera.new()
	add_child(camera)
	await get_tree().process_frame
	var start: TopDownCamera.Mode = camera.mode
	var other: String = "adaptive" if start == TopDownCamera.Mode.FIXED else "fixed"
	_panel.set_setting(PauseSettings.CAMERA_MODE_KEY, other)
	check(camera.mode == TopDownCamera.mode_from_setting(other), "CAMERA switches the camera at once")
	_panel.reset_tab(SettingsPanel.TAB_GAME)
	check(camera.mode == start, "RESET TAB brings the camera mode back")
	camera.queue_free()
	await get_tree().process_frame


func _check_rebind() -> void:
	var kb: String = InputBindings.SLOT_KB
	var pulse_key: String = InputBindings.default_code(REBIND_ACTION, kb)
	var reload_key: String = InputBindings.default_code(OTHER_ACTION, kb)
	check(not pulse_key.is_empty() and not reload_key.is_empty(), "both actions have a default key")
	var overrides: Dictionary = InputBindings.rebind({}, REBIND_ACTION, kb, reload_key)
	check(InputBindings.code_with(overrides, REBIND_ACTION, kb) == reload_key, "a rebind takes the new key")
	check(InputBindings.code_with(overrides, OTHER_ACTION, kb) == pulse_key, "the action that had that key gets the old one (swap)")
	_panel.set_setting(PauseSettings.BINDINGS_KEY, overrides)
	check(InputBindings.current_code(REBIND_ACTION, kb) == reload_key, "the input map uses the rebound key")
	check(Input.is_action_pressed(REBIND_ACTION) == false, "rebinding leaves no action held")
	var back: Dictionary = InputBindings.rebind(overrides, REBIND_ACTION, kb, pulse_key)
	check(back.is_empty(), "binding back to the defaults leaves no overrides")
	_panel.reset_tab(SettingsPanel.TAB_CONTROLS)
	check(InputBindings.current_code(REBIND_ACTION, kb) == pulse_key and InputBindings.current_code(OTHER_ACTION, kb) == reload_key,
		"RESET TAB brings the default keys back")
	check(InputBindings.label(InputBindings.encode(_key(CAPTURE_KEY))) == "F7", "a key's name shows on its button")
	var pad_code: String = InputBindings.default_code(REBIND_ACTION, InputBindings.SLOT_PAD)
	check(pad_code.is_empty() or not InputBindings.label(pad_code).is_empty(), "a pad input has a name")
	var stick_up := InputEventJoypadMotion.new()
	stick_up.axis = JOY_AXIS_LEFT_Y
	stick_up.axis_value = -1.0
	check(InputBindings.label(InputBindings.encode(stick_up)) == "LS UP", "a stick direction has its name")


func _check_capture() -> void:
	var kb: String = InputBindings.SLOT_KB
	_panel.show_tab(SettingsPanel.TAB_CONTROLS)
	_panel.start_capture(REBIND_ACTION, kb)
	check(_panel.is_capturing(), "pressing a binding button waits for a key")
	var release := _key(CAPTURE_KEY)
	release.pressed = false
	_panel.feed_capture(release)
	check(_panel.is_capturing(), "a key release doesn't count")
	_panel.feed_capture(_key(KEY_ESCAPE))
	check(not _panel.is_capturing(), "Esc cancels the capture")
	check(InputBindings.current_code(REBIND_ACTION, kb) == InputBindings.default_code(REBIND_ACTION, kb), "a cancelled capture changes nothing")
	_panel.start_capture(REBIND_ACTION, kb)
	_panel.feed_capture(_key(CAPTURE_KEY))
	check(not _panel.is_capturing(), "a key press ends the capture")
	check(InputBindings.current_code(REBIND_ACTION, kb) == InputBindings.encode(_key(CAPTURE_KEY)), "the captured key is bound")
	check(InputMap.action_has_event(REBIND_ACTION, _key(CAPTURE_KEY)), "the captured key fires the action")
	_panel.reset_tab(SettingsPanel.TAB_CONTROLS)


func _check_tabs() -> void:
	for tab: String in SettingsPanel.TABS:
		_panel.show_tab(tab)
		var only_this: bool = true
		for other: String in SettingsPanel.TABS:
			if _panel.pages[other].visible != (other == tab):
				only_this = false
		check(only_this, "tab %s shows its page alone" % tab)
	_panel.show_tab(SettingsPanel.TAB_AUDIO)
	check(_panel.first_control() == _panel.tab_buttons[SettingsPanel.TAB_AUDIO], "focus starts on the active tab")


func _check_tab_keys() -> void:
	_panel.show_tab(SettingsPanel.TAB_AUDIO)
	_panel._unhandled_input(_key(KEY_D))
	check(_panel.active_tab == SettingsPanel.TAB_DISPLAY, "D steps to the next tab")
	_panel._unhandled_input(_key(KEY_A))
	_panel._unhandled_input(_key(KEY_A))
	check(_panel.active_tab == SettingsPanel.TABS[-1], "A steps back and wraps to the last tab")
	var rb := InputEventJoypadButton.new()
	rb.button_index = JOY_BUTTON_RIGHT_SHOULDER
	rb.pressed = true
	_panel._unhandled_input(rb)
	check(_panel.active_tab == SettingsPanel.TABS[0], "RB steps on and wraps to the first tab")
	_panel.start_capture(InputBindings.actions()[0], InputBindings.SLOTS[0])
	_panel._unhandled_input(_key(KEY_D))
	check(_panel.active_tab == SettingsPanel.TABS[0], "D doesn't switch tabs while a rebind waits")
	_panel.cancel_capture()


func _check_look() -> void:
	var icons_ok: bool = true
	for tab: String in SettingsPanel.TABS:
		var texture: Texture2D = _panel.tab_buttons[tab].icon
		if texture == null or texture.get_image().get_used_rect().size == Vector2i.ZERO:
			icons_ok = false
	check(icons_ok, "every tab has a drawn icon")
	var action: String = InputBindings.actions()[0]
	check(_border(_panel.binding_buttons[action]["kb"]).is_equal_approx(_line_color("bind_kb"))
		and _border(_panel.binding_buttons[action]["pad"]).is_equal_approx(_line_color("bind_pad")),
		"keyboard binds sit in green boxes and gamepad binds in amber ones")
	_panel.set_setting(PauseSettings.SHAKE_KEY, 0.5)
	var readout := _panel.shake_slider.get_parent().get_node(^"Value") as Label
	check(readout.text == "[ 50% ]", "a slider's readout reads [ 50%% ] (got %s)" % readout.text)
	var other: String = SensorPalette.names()[1]
	_panel.choose_palette(other)
	check(_border(_panel.binding_buttons[action]["kb"]).is_equal_approx(_line_color("bind_kb")),
		"a palette change re-colours the bind boxes")
	_panel.choose_palette(SensorPalette.names()[0])
	_check_corners()


## The header's corner blocks (Brian's second pass on the mockup): a biohazard sign on the left,
## two filled warning signs on the right, and the warning signs' glyphs cut out of them.
func _check_corners() -> void:
	var header: HBoxContainer = UiSettingsLook.header("SETTINGS")
	add_child(header)
	var left := header.get_node_or_null(^"CornerLeft") as Control
	var signs := header.get_node_or_null(^"CornerRight/Signs") as Control
	check(left != null and left.find_child("IconBiohazard", true, false) != null,
		"the header's top-left corner shows the biohazard sign")
	check(signs != null and signs.get_child_count() == Data.texts("settings", "look.corner_right.icons").size(),
		"the header's top-right corner shows a sign for each look.corner_right icon")
	check(left != null and is_equal_approx(left.custom_minimum_size.x, signs.get_parent().custom_minimum_size.x),
		"both corner blocks are the same width, so SETTINGS stays centred")
	var image: Image = UiSettingsLook.icon(UiSettingsLook.ICON_WARNING_FILLED).get_image()
	var side: int = image.get_width()
	var body: float = image.get_pixel(side / 2, int(float(side) * 0.85)).a
	var glyph: float = image.get_pixel(side / 2, int(float(side) * 0.5)).a
	check(body > 0.9 and glyph < 0.1, "a filled warning sign is solid with its ! cut out (body %.2f, glyph %.2f)" % [body, glyph])
	header.queue_free()


func _border(button: Button) -> Color:
	return (button.get_theme_stylebox(&"normal") as StyleBoxFlat).border_color


func _line_color(kind: String) -> Color:
	var tint: Color = UiTheme.color(Data.text("settings", "look.boxes.%s.line_key" % kind))
	tint.a = Data.num("settings", "look.boxes.%s.line_alpha" % kind)
	return tint


func _check_focus_loss() -> void:
	var master: int = AudioServer.get_bus_index("Master")
	_panel.set_setting(PauseSettings.MUTE_ON_FOCUS_LOSS_KEY, true)
	_panel.set_setting(PauseSettings.PAUSE_ON_FOCUS_LOSS_KEY, true)
	var opened: int = _fake_menu.opened
	Settings.on_focus_lost()
	check(AudioServer.is_bus_mute(master), "MUTE UNFOCUSED mutes when the window loses focus")
	check(_fake_menu.opened == opened + 1, "PAUSE UNFOCUSED opens the pause menu")
	Settings.on_focus_gained()
	check(not AudioServer.is_bus_mute(master), "the sound comes back with focus")
	_panel.set_setting(PauseSettings.MUTE_ON_FOCUS_LOSS_KEY, false)
	_panel.set_setting(PauseSettings.PAUSE_ON_FOCUS_LOSS_KEY, false)
	Settings.on_focus_lost()
	check(not AudioServer.is_bus_mute(master), "with MUTE UNFOCUSED off, losing focus keeps the sound")
	check(_fake_menu.opened == opened + 1, "with PAUSE UNFOCUSED off, losing focus doesn't pause")
	Settings.on_focus_gained()


static func _key(code: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = true
	return event
