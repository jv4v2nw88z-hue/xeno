class_name PauseMenu
extends CanvasLayer
## The pause menu ("pause": Esc / Start). Pauses the game and offers: Resume, the settings
## (SettingsPanel: tabs for audio, display, game, controls and accessibility; they apply at once,
## the floor grid included) and Back to hub. The Settings autoload opens it when the window loses
## focus (PAUSE UNFOCUSED).
## Everything is saved to settings_path (user://settings.json) when the menu closes or goes back to
## the hub. On load it applies the saved volumes. Runs while the tree is paused
## (PROCESS_MODE_ALWAYS). Lives in the player scene (scenes/ui/pause_menu.tscn).
## Look: the theme's dim backdrop, a centred bracketed panel, PAUSED in TitleLabel, focus on Resume
## when it opens (keyboard and gamepad). Layout: data/menus.json "pause_menu".
## Settings and file: PauseSettings.

signal opened()
signal closed()

const PAUSE_ACTION: StringName = &"pause"
const MENU_LAYER: int = 50
const MENUS_FILE: String = "menus"
const SETTINGS_FILE: String = "settings"
const TITLE_TEXT: String = "PAUSED"
const SETTINGS_TEXT: String = "SETTINGS"
const RESUME_TEXT: String = "RESUME"
const HUB_TEXT: String = "BACK TO HUB"
const HINT_TEXT: String = "ESC / START  RESUME"

## Where settings are read and written. Tests use their own file.
@export var settings_path: String = PauseSettings.DEFAULT_PATH:
	set(value):
		settings_path = value
		if _settings_panel != null:
			_settings_panel.settings_path = value

## The settings being edited (the settings panel's).
var settings: Dictionary:
	get:
		return _settings_panel.settings if _settings_panel != null else {}
## The sliders by bus name, and the shake slider (tests drive them). The settings panel's own.
var volume_sliders: Dictionary[String, HSlider] = {}
var shake_slider: HSlider
## The palette picker; item i is SensorPalette.names()[i].
var palette_option: OptionButton
var resume_button: Button
var hub_button: Button

var _root: Control
var _settings_panel: SettingsPanel


func _ready() -> void:
	layer = MENU_LAYER
	# The Settings autoload opens it when the window loses focus (PAUSE UNFOCUSED).
	add_to_group(Data.text(SETTINGS_FILE, "pause_menu_group"))
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	_root.visible = false


func is_open() -> bool:
	return _root.visible


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(PAUSE_ACTION):
		get_viewport().set_input_as_handled()
		if is_open():
			close()
		else:
			open()


## The settings panel inside the menu (tests and screenshots).
func settings_panel_node() -> SettingsPanel:
	return _settings_panel


func open() -> void:
	if is_open():
		return
	_root.visible = true
	get_tree().paused = true
	resume_button.grab_focus()
	opened.emit()


## Saves and unpauses.
func close() -> void:
	if not is_open():
		return
	_settings_panel.save()
	_root.visible = false
	get_tree().paused = false
	closed.emit()


## Saves, unpauses and leaves for the hub (GameState ends the run's scene).
func back_to_hub() -> void:
	close()
	GameState.return_to_hub()


## Re-reads the settings file (after something else changed it) and applies it.
func reload_settings() -> void:
	_settings_panel.reload_settings()


## Picks palette `palette` (a SensorPalette name), as the COLOURS row does.
func choose_palette(palette: String) -> void:
	_settings_panel.choose_palette(palette)


## "red_green" -> "RED-GREEN".
static func palette_label(palette: String) -> String:
	return SettingsPanel.palette_label(palette)


func _build() -> void:
	UiTheme.ensure()
	_root = Control.new()
	_root.name = "Root"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	_root.add_child(UiTheme.backdrop())
	var center := CenterContainer.new()
	center.name = "Center"
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(center)

	var panel: PanelContainer = UiSettingsLook.frame()
	panel.name = "Panel"
	panel.custom_minimum_size.x = Data.num(MENUS_FILE, "pause_menu.panel_width_px")
	center.add_child(panel)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override(&"separation", Data.integer(MENUS_FILE, "pause_menu.section_gap_px"))
	panel.add_child(rows)

	var title: Label = UiTheme.label(TITLE_TEXT, UiTheme.TITLE_LABEL)
	title.name = "Title"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rows.add_child(title)
	resume_button = _button(RESUME_TEXT, close, UiTheme.ACCENT_BUTTON)
	resume_button.name = "Resume"
	rows.add_child(resume_button)

	rows.add_child(HSeparator.new())
	rows.add_child(UiTheme.label(SETTINGS_TEXT, UiTheme.HEADER_LABEL))
	_settings_panel = SettingsPanel.new()
	_settings_panel.name = "Settings"
	_settings_panel.settings_path = settings_path
	rows.add_child(_settings_panel)
	volume_sliders = _settings_panel.volume_sliders
	shake_slider = _settings_panel.shake_slider
	palette_option = _settings_panel.palette_option
	rows.add_child(HSeparator.new())

	hub_button = _button(HUB_TEXT, back_to_hub)
	hub_button.name = "BackToHub"
	rows.add_child(hub_button)
	var hint: Label = UiTheme.label(HINT_TEXT, UiTheme.DIM_LABEL)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rows.add_child(hint)
	_link_focus()


## Up and down walk Resume -> settings tabs -> the tab's rows -> RESET TAB -> Back to hub and wrap.
func _link_focus() -> void:
	var first: Control = _settings_panel.first_control()
	var last: Control = _settings_panel.last_control()
	_settings_panel.link_outside(resume_button, hub_button)
	resume_button.focus_neighbor_bottom = resume_button.get_path_to(first)
	resume_button.focus_neighbor_top = resume_button.get_path_to(hub_button)
	hub_button.focus_neighbor_top = hub_button.get_path_to(last)
	hub_button.focus_neighbor_bottom = hub_button.get_path_to(resume_button)


func _button(text: String, action: Callable, variation: StringName = &"") -> Button:
	var button := Button.new()
	button.text = text
	button.theme_type_variation = variation
	button.pressed.connect(action)
	return button
