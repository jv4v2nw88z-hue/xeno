class_name TitleScreen
extends Control
## The title screen and main menu (scenes/ui/title_screen.tscn). The XENO logo with an animated scan
## (shaders/ui_logo_scan.gdshader), a dark field of drifting lidar points that a pulse ring lights up
## now and then (shaders/ui_title_field.gdshader), the subtitle and version in dim text, and a
## menu: START (to data/title.json start_scene, the hub), SETTINGS (the SettingsPanel over the
## title in a bracketed panel; Back or ui_cancel closes it and saves to user://settings.json, the
## same file the pause menu writes) and QUIT. Keyboard and gamepad focus starts on START.
## Colours come from the theme, so a palette change (here or in the pause menu) recolours the screen.
## Tuning: data/title.json. Layout of the settings rows: data/menus.json.

signal settings_opened()
signal settings_closed()

const TITLE_FILE: String = "title"
const LOGO_PATH: String = "res://assets/ui/logo.svg"
const LOGO_SHADER_PATH: String = "res://shaders/ui_logo_scan.gdshader"
const FIELD_SHADER_PATH: String = "res://shaders/ui_title_field.gdshader"
const VERSION_SETTING: String = "application/config/version"
const CANCEL_ACTION: StringName = &"ui_cancel"
const START_TEXT: String = "START"
const SETTINGS_TEXT: String = "SETTINGS"
const QUIT_TEXT: String = "QUIT"
const BACK_TEXT: String = "BACK"
const MENU_HINT: String = "ENTER  SELECT"
const SETTINGS_HINT: String = "ESC  BACK"
const VERSION_FORMAT: String = "XENO  /  %s"
## data/title.json "field" keys that are [x, y] pairs; every other field and logo key is a number.
const VECTOR_KEYS: PackedStringArray = ["drift_px_s", "pulse_center"]
## Keys such as "_doc" are notes, not uniforms.
const PRIVATE_KEY_PREFIX: String = "_"

## Where settings are read and written. Tests use their own file.
@export var settings_path: String = PauseSettings.DEFAULT_PATH:
	set(value):
		settings_path = value
		if settings_panel != null:
			settings_panel.settings_path = value

## Off in tests: START and QUIT only record what they would do.
var scene_changes_enabled: bool = true
var quit_enabled: bool = true
## The scene START asked for last, and whether QUIT was pressed.
var last_scene_request: String = ""
var quit_requested: bool = false

var logo: TextureRect
var subtitle_label: Label
var version_label: Label
var start_button: Button
var settings_button: Button
var quit_button: Button
var settings_panel: SettingsPanel
var back_button: Button

var _menu_buttons: Array[Button] = []
var _menu: VBoxContainer
var _settings_layer: Control
var _field: ColorRect
var _logo_material: ShaderMaterial
var _field_material: ShaderMaterial


func _ready() -> void:
	UiTheme.ensure()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build()
	_settings_layer.visible = false
	_apply_colors()
	start_button.grab_focus()
	_fade_in()


## The scene START goes to (data/title.json start_scene).
func start_scene_path() -> String:
	return Data.text(TITLE_FILE, "start_scene")


## START: leaves for the start scene.
func start() -> void:
	last_scene_request = start_scene_path()
	if scene_changes_enabled:
		get_tree().change_scene_to_file(last_scene_request)


## QUIT: closes the game.
func quit() -> void:
	quit_requested = true
	if quit_enabled:
		get_tree().quit()


func is_settings_open() -> bool:
	return _settings_layer.visible


## SETTINGS: shows the settings panel over the title, focus on its first row.
func open_settings() -> void:
	if is_settings_open():
		return
	settings_panel.reload_settings()
	_settings_layer.visible = true
	_set_menu_focusable(false)
	settings_panel.first_control().grab_focus()
	settings_opened.emit()


## Back / ui_cancel: saves the settings and returns to the menu, focus on SETTINGS.
func close_settings() -> void:
	if not is_settings_open():
		return
	settings_panel.save()
	_settings_layer.visible = false
	_set_menu_focusable(true)
	settings_button.grab_focus()
	settings_closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if is_settings_open() and event.is_action_pressed(CANCEL_ACTION):
		get_viewport().set_input_as_handled()
		close_settings()


func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED and _logo_material != null:
		_apply_colors()


## The shaders take the theme's colours (they are not themed controls, so they follow by hand).
func _apply_colors() -> void:
	_logo_material.set_shader_parameter(&"tint", UiTheme.color("text"))
	_logo_material.set_shader_parameter(&"band_color", UiTheme.color("text_bright"))
	_field_material.set_shader_parameter(&"dot_color", UiTheme.color("text"))
	_field_material.set_shader_parameter(&"danger_color", UiTheme.color("danger"))


func _fade_in() -> void:
	modulate.a = 0.0
	var tween: Tween = create_tween()
	tween.tween_property(self, ^"modulate:a", 1.0, Data.num(TITLE_FILE, "fade_in_s"))


func _build() -> void:
	var background := ColorRect.new()
	background.name = "Background"
	background.color = Data.color(TITLE_FILE, "background")
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)
	_build_field()
	var lines := UiScanlines.new()
	lines.name = "Scanlines"
	lines.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(lines)
	_build_column()
	_build_footer()
	_build_settings()


func _build_field() -> void:
	_field = ColorRect.new()
	_field.name = "PointField"
	_field.set_anchors_preset(Control.PRESET_FULL_RECT)
	_field.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_field_material = ShaderMaterial.new()
	_field_material.shader = load(FIELD_SHADER_PATH) as Shader
	_set_uniforms(_field_material, "field")
	_field.material = _field_material
	_field.resized.connect(func() -> void: _field_material.set_shader_parameter(&"rect_size", _field.size))
	add_child(_field)


func _build_column() -> void:
	var center := CenterContainer.new()
	center.name = "Center"
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var column := VBoxContainer.new()
	column.name = "Column"
	column.add_theme_constant_override(&"separation", 0)
	center.add_child(column)

	var texture := load(LOGO_PATH) as Texture2D
	logo = TextureRect.new()
	logo.name = "Logo"
	logo.texture = texture
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var logo_width: float = Data.num(TITLE_FILE, "layout.logo_width_px")
	var aspect: float = float(texture.get_height()) / float(texture.get_width()) if texture != null else 0.0
	logo.custom_minimum_size = Vector2(logo_width, logo_width * aspect)
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_logo_material = ShaderMaterial.new()
	_logo_material.shader = load(LOGO_SHADER_PATH) as Shader
	_set_uniforms(_logo_material, "logo")
	logo.material = _logo_material
	column.add_child(logo)

	column.add_child(_gap(Data.num(TITLE_FILE, "layout.subtitle_gap_px")))
	# The subtitle between two short rules: ---- LIDAR ROGUELIKE SHOOTER ----
	var subtitle_row := HBoxContainer.new()
	subtitle_row.name = "SubtitleRow"
	subtitle_row.alignment = BoxContainer.ALIGNMENT_CENTER
	subtitle_row.add_theme_constant_override(&"separation", Data.integer(TITLE_FILE, "layout.rule_gap_px"))
	column.add_child(subtitle_row)
	subtitle_row.add_child(_rule())
	subtitle_label = UiTheme.label(Data.text(TITLE_FILE, "subtitle"), UiTheme.DIM_LABEL)
	subtitle_label.name = "Subtitle"
	subtitle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle_row.add_child(subtitle_label)
	subtitle_row.add_child(_rule())
	column.add_child(_gap(Data.num(TITLE_FILE, "layout.menu_gap_px")))

	var menu := VBoxContainer.new()
	_menu = menu
	menu.name = "Menu"
	menu.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	menu.custom_minimum_size.x = Data.num(TITLE_FILE, "layout.menu_width_px")
	menu.add_theme_constant_override(&"separation", Data.integer(TITLE_FILE, "layout.button_gap_px"))
	column.add_child(menu)
	start_button = _menu_button(menu, "Start", START_TEXT, start, UiTheme.ACCENT_BUTTON)
	settings_button = _menu_button(menu, "Settings", SETTINGS_TEXT, open_settings)
	quit_button = _menu_button(menu, "Quit", QUIT_TEXT, quit)
	# Up and down wrap round the three.
	for i: int in _menu_buttons.size():
		var button: Button = _menu_buttons[i]
		var above: Button = _menu_buttons[posmod(i - 1, _menu_buttons.size())]
		var below: Button = _menu_buttons[posmod(i + 1, _menu_buttons.size())]
		button.focus_neighbor_top = button.get_path_to(above)
		button.focus_neighbor_bottom = button.get_path_to(below)


func _build_footer() -> void:
	var margin: int = Data.integer(TITLE_FILE, "layout.footer_margin_px")
	var frame := MarginContainer.new()
	frame.name = "Footer"
	frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side: StringName in [&"margin_left", &"margin_right", &"margin_top", &"margin_bottom"]:
		frame.add_theme_constant_override(side, margin)
	add_child(frame)
	var row := HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_SHRINK_END
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(row)
	var version: String = str(ProjectSettings.get_setting(VERSION_SETTING, ""))
	if version.is_empty():
		version = Data.text(TITLE_FILE, "version_fallback")
	version_label = UiTheme.label(VERSION_FORMAT % version.to_upper(), UiTheme.DIM_LABEL)
	version_label.name = "Version"
	version_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(version_label)
	var hint: Label = UiTheme.label(MENU_HINT, UiTheme.DIM_LABEL)
	hint.name = "Hint"
	row.add_child(hint)


func _build_settings() -> void:
	_settings_layer = Control.new()
	_settings_layer.name = "SettingsLayer"
	_settings_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	# Blocks clicks from reaching the menu underneath.
	_settings_layer.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_settings_layer)
	_settings_layer.add_child(UiTheme.backdrop())
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_settings_layer.add_child(center)
	var panel: PanelContainer = UiTheme.panel()
	panel.name = "SettingsFrame"
	panel.custom_minimum_size.x = Data.num(TITLE_FILE, "layout.settings_width_px")
	center.add_child(panel)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override(&"separation", Data.integer(TITLE_FILE, "layout.button_gap_px"))
	panel.add_child(rows)
	var header: Label = UiTheme.label(SETTINGS_TEXT, UiTheme.TITLE_LABEL)
	header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rows.add_child(header)
	rows.add_child(HSeparator.new())
	settings_panel = SettingsPanel.new()
	settings_panel.name = "Settings"
	settings_panel.settings_path = settings_path
	rows.add_child(settings_panel)
	rows.add_child(HSeparator.new())
	back_button = Button.new()
	back_button.name = "Back"
	back_button.text = BACK_TEXT
	back_button.pressed.connect(close_settings)
	rows.add_child(back_button)
	var hint: Label = UiTheme.label(SETTINGS_HINT, UiTheme.DIM_LABEL)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rows.add_child(hint)
	# Up and down walk the rows and Back, and wrap round.
	var first: Control = settings_panel.first_control()
	var last: Control = settings_panel.last_control()
	first.focus_neighbor_top = first.get_path_to(back_button)
	last.focus_neighbor_bottom = last.get_path_to(back_button)
	back_button.focus_neighbor_top = back_button.get_path_to(last)
	back_button.focus_neighbor_bottom = back_button.get_path_to(first)


func _menu_button(menu: VBoxContainer, node_name: String, text: String, action: Callable,
		variation: StringName = &"") -> Button:
	var button := Button.new()
	button.name = node_name
	button.text = text
	button.theme_type_variation = variation
	button.pressed.connect(action)
	# The mouse moves the focus too, so only one button ever looks selected.
	button.mouse_entered.connect(func() -> void:
		if button.focus_mode != Control.FOCUS_NONE:
			button.grab_focus())
	menu.add_child(button)
	_menu_buttons.append(button)
	return button


## While the settings are open the menu underneath is hidden (kept in the layout so nothing moves)
## and can't take focus.
func _set_menu_focusable(focusable: bool) -> void:
	_menu.modulate.a = 1.0 if focusable else 0.0
	for button: Button in _menu_buttons:
		button.focus_mode = Control.FOCUS_ALL if focusable else Control.FOCUS_NONE


## A short themed rule beside the subtitle.
func _rule() -> HSeparator:
	var rule := HSeparator.new()
	rule.custom_minimum_size.x = Data.num(TITLE_FILE, "layout.rule_px")
	rule.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rule


func _gap(height: float) -> Control:
	var gap := Control.new()
	gap.custom_minimum_size.y = height
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return gap


## Sets every data/title.json `section` value as the shader uniform of the same name.
func _set_uniforms(material: ShaderMaterial, section: String) -> void:
	for entry: Variant in Data.section(TITLE_FILE, section).keys():
		var key: String = str(entry)
		if key.begins_with(PRIVATE_KEY_PREFIX):
			continue
		var path: String = "%s.%s" % [section, key]
		if VECTOR_KEYS.has(key):
			var pair: PackedFloat32Array = Data.floats(TITLE_FILE, path)
			material.set_shader_parameter(StringName(key), Vector2(pair[0], pair[1]))
		else:
			material.set_shader_parameter(StringName(key), Data.num(TITLE_FILE, path))
