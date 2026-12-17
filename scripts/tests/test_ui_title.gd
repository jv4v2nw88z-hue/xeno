extends XenoTestScene
## Test: the title screen and main menu (TitleScreen, scenes/ui/title_screen.tscn, data/title.json).
## The logo loads with its scan shader; START, SETTINGS and QUIT exist and START has the focus;
## up and down move between them; SETTINGS opens the shared SettingsPanel over the title and Back or
## ui_cancel closes it and saves (the same file and format as the pause menu); a palette picked there
## recolours the title (themed text and the logo shader); START asks for data/title.json's
## start_scene, which exists, and QUIT asks to quit. Nothing here really changes scene or quits.
## Play (F6): the title as the player sees it. Arrows or d-pad move, Enter or A picks, Esc backs out.

const SETTINGS_PATH: String = "user://test_ui_title_settings.json"
const SETTLE_FRAMES: int = 4
const INPUT_FLUSH_FRAMES: int = 3
const PICK: String = "red_green"
const MUSIC_VOLUME: float = 0.5
const DB_TOLERANCE: float = 0.01
const COLOR_TOLERANCE: float = 0.01

@onready var _title: TitleScreen = $Layer/TitleScreen


func setup() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS_PATH))
	_title.settings_path = SETTINGS_PATH
	_title.settings_panel.reload_settings()
	_title.scene_changes_enabled = false
	_title.quit_enabled = false


func run_checks() -> void:
	for _i: int in SETTLE_FRAMES:
		await get_tree().process_frame
	var viewport: Viewport = get_viewport()

	# Logo.
	check(ResourceLoader.exists(TitleScreen.LOGO_PATH), "the logo file exists (%s)" % TitleScreen.LOGO_PATH)
	var texture: Texture2D = _title.logo.texture
	check(texture != null and texture.get_width() > 0 and texture.get_height() > 0, "the logo texture loads")
	var logo_mat := _title.logo.material as ShaderMaterial
	check(logo_mat != null and logo_mat.shader != null and logo_mat.shader.resource_path == TitleScreen.LOGO_SHADER_PATH,
		"the logo draws with the scan shader")
	var logo_frame := _title.find_child("LogoFrame", true, false)
	var logo_grunge: UiGrungeFrame = null
	if logo_frame != null:
		for child: Node in logo_frame.get_children(true):
			if child is UiGrungeFrame:
				logo_grunge = child
	check(logo_grunge != null and logo_grunge.style == UiGrungeFrame.STYLE_LOGO, "the logo keeps its own riveted frame")
	check(is_equal_approx(float(logo_mat.get_shader_parameter(&"period_s")), Data.num("title", "logo.period_s")),
		"the scan timing comes from data/title.json")
	check(_title.logo.custom_minimum_size.x == Data.num("title", "layout.logo_width_px") and _title.logo.size.y > 0.0,
		"the logo is laid out at data/title.json's width")

	# Menu and focus.
	var buttons: Array[Button] = [_title.start_button, _title.settings_button, _title.quit_button]
	check(buttons.all(func(b: Button) -> bool: return b != null and b.is_visible_in_tree()), "START, SETTINGS and QUIT exist and show")
	check(_title.start_button.text == "START" and _title.settings_button.text == "SETTINGS" and _title.quit_button.text == "QUIT",
		"the buttons read START / SETTINGS / QUIT")
	check(viewport.gui_get_focus_owner() == _title.start_button, "START has the focus")
	await _press(&"ui_down")
	check(viewport.gui_get_focus_owner() == _title.settings_button, "ui_down moves the focus to SETTINGS")
	await _press(&"ui_up")
	await _press(&"ui_up")
	check(viewport.gui_get_focus_owner() == _title.quit_button, "ui_up from START wraps round to QUIT")
	check(_title.subtitle_label.theme_type_variation == UiTheme.DIM_LABEL and _title.version_label.theme_type_variation == UiTheme.DIM_LABEL,
		"the subtitle and version lines are DimLabel")

	# Settings: open with SETTINGS, close with Back.
	check(not _title.is_settings_open(), "the settings start closed")
	_title.settings_button.pressed.emit()
	check(_title.is_settings_open() and _title.settings_panel.is_visible_in_tree(), "SETTINGS opens the settings panel")
	check(viewport.gui_get_focus_owner() == _title.settings_panel.first_control(), "focus goes to the first settings row")
	check(_title.start_button.focus_mode == Control.FOCUS_NONE, "the menu underneath can't take focus meanwhile")
	check(_title.settings_panel.volume_sliders.size() == PauseSettings.BUSES.size() and _title.settings_panel.shake_slider != null
		and _title.settings_panel.palette_option.item_count == SensorPalette.names().size(),
		"the panel has a slider per bus, the shake slider and every palette")
	_title.settings_panel.volume_sliders["Music"].value = MUSIC_VOLUME
	check(absf(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Music")) - linear_to_db(MUSIC_VOLUME)) < DB_TOLERANCE,
		"a volume slider sets its bus at once")
	_title.back_button.pressed.emit()
	check(not _title.is_settings_open(), "Back closes the settings")
	check(viewport.gui_get_focus_owner() == _title.settings_button, "focus returns to SETTINGS")
	var saved: Dictionary = PauseSettings.load_from(SETTINGS_PATH)
	check(FileAccess.file_exists(SETTINGS_PATH) and is_equal_approx(saved[PauseSettings.VOLUMES_KEY]["Music"], MUSIC_VOLUME),
		"closing saves the settings in the pause menu's format")
	var default_path: Variant = (_title.get_script() as Script).get_property_default_value(&"settings_path")
	check(default_path == PauseSettings.DEFAULT_PATH, "in the game it saves to the pause menu's file (%s)" % str(default_path))

	# ui_cancel closes it too.
	_title.open_settings()
	await _press(&"ui_cancel")
	check(not _title.is_settings_open() and _title.start_button.focus_mode == Control.FOCUS_ALL, "ui_cancel closes the settings")

	# A palette picked in the panel recolours the title.
	var dim_before: Color = _title.subtitle_label.get_theme_color(&"font_color")
	var tint_before: Color = logo_mat.get_shader_parameter(&"tint")
	_title.open_settings()
	_title.settings_panel.choose_palette(PICK)
	await get_tree().process_frame
	var dim_after: Color = _title.subtitle_label.get_theme_color(&"font_color")
	check(SensorPalette.active() == PICK, "the panel's COLOURS row sets the palette")
	check(not _same(dim_after, dim_before) and _same(dim_after, UiTheme.color("text_dim")),
		"the subtitle takes the palette's dim colour (%s -> %s)" % [dim_before.to_html(), dim_after.to_html()])
	var tint_after: Color = logo_mat.get_shader_parameter(&"tint")
	check(not _same(tint_after, tint_before) and _same(tint_after, UiTheme.color("text")), "the logo shader takes the palette's text colour")
	check(_same(_title.start_button.get_theme_color(&"font_focus_color"), UiTheme.color("accent")), "the buttons take the palette's accent")
	_title.close_settings()
	check(PauseSettings.load_from(SETTINGS_PATH)[PauseSettings.PALETTE_KEY] == PICK, "the palette is saved with the rest")
	SensorPalette.clear_choice()
	await get_tree().process_frame
	check(_same(_title.subtitle_label.get_theme_color(&"font_color"), dim_before), "back on the default palette the title is green again")

	# START and QUIT (recorded, not done).
	var target: String = Data.text("title", "start_scene")
	_title.start_button.pressed.emit()
	check(_title.last_scene_request == target, "START asks for data/title.json start_scene (%s)" % target)
	check(ResourceLoader.exists(target), "the start scene exists")
	_title.quit_button.pressed.emit()
	check(_title.quit_requested, "QUIT asks to quit")

	# Clean up: default volumes, no file left behind.
	PauseSettings.apply(PauseSettings.defaults())
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS_PATH))


func _press(action: StringName) -> void:
	var press := InputEventAction.new()
	press.action = action
	press.pressed = true
	Input.parse_input_event(press)
	var release := InputEventAction.new()
	release.action = action
	release.pressed = false
	Input.parse_input_event(release)
	for _i: int in INPUT_FLUSH_FRAMES:
		await get_tree().process_frame


func _same(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) < COLOR_TOLERANCE and absf(a.g - b.g) < COLOR_TOLERANCE \
		and absf(a.b - b.b) < COLOR_TOLERANCE and absf(a.a - b.a) < COLOR_TOLERANCE
