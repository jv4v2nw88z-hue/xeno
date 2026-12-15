class_name PauseMenu
extends CanvasLayer
## The pause menu ("pause": Esc / Start). Pauses the game and offers: Resume, a volume slider per
## audio bus (Master, Music, SFX, Enemies, Ambience), the screen-shake strength, the sensor
## colour palette (default or a colour-blind one; applies at once, the floor grid included), and
## Back to hub.
## Volumes apply at once; everything is saved to settings_path (user://settings.json) when the menu
## closes or goes back to the hub. On load it applies the saved volumes. Runs while the tree is
## paused (PROCESS_MODE_ALWAYS). Lives in the player scene (scenes/ui/pause_menu.tscn).
## Settings and file: PauseSettings.

signal opened()
signal closed()

const PAUSE_ACTION: StringName = &"pause"
const MENU_LAYER: int = 50
const PANEL_SIZE: Vector2 = Vector2(420.0, 510.0)
const ROW_GAP_PX: int = 8
const LABEL_WIDTH_PX: float = 130.0
const SLIDER_STEP: float = 0.05
const FONT_SIZE: int = 18
const TITLE_FONT_SIZE: int = 32
const TEXT_COLOR: Color = Color(0.55, 1.0, 0.65, 1.0)
const DIM_COLOR: Color = Color(0.0, 0.0, 0.0, 0.7)
const SHAKE_LABEL: String = "SHAKE"
const PALETTE_LABEL: String = "COLOURS"

## Where settings are read and written. Tests use their own file.
@export var settings_path: String = PauseSettings.DEFAULT_PATH

var settings: Dictionary = {}
## The sliders by bus name, and the shake slider (tests drive them).
var volume_sliders: Dictionary[String, HSlider] = {}
var shake_slider: HSlider
## The palette picker; item i is SensorPalette.names()[i].
var palette_option: OptionButton
var resume_button: Button
var hub_button: Button

var _root: Control


func _ready() -> void:
	layer = MENU_LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS
	settings = PauseSettings.load_from(settings_path)
	PauseSettings.apply(settings)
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
	PauseSettings.save_to(settings, settings_path)
	_root.visible = false
	get_tree().paused = false
	closed.emit()


## Saves, unpauses and leaves for the hub (GameState ends the run's scene).
func back_to_hub() -> void:
	close()
	GameState.return_to_hub()


## Re-reads the settings file (after something else changed it) and applies it.
func reload_settings() -> void:
	settings = PauseSettings.load_from(settings_path)
	PauseSettings.apply(settings)
	for bus: String in volume_sliders:
		volume_sliders[bus].set_value_no_signal(settings[PauseSettings.VOLUMES_KEY][bus])
	shake_slider.set_value_no_signal(settings[PauseSettings.SHAKE_KEY])
	palette_option.select(SensorPalette.names().find(settings[PauseSettings.PALETTE_KEY]))


## Picks palette `palette` (a SensorPalette name), as the COLOURS row does.
func choose_palette(palette: String) -> void:
	var index: int = SensorPalette.names().find(palette)
	if index < 0:
		push_warning("PauseMenu: no palette named %s" % palette)
		return
	palette_option.select(index)
	_on_palette_selected(index)


## "red_green" -> "RED-GREEN".
static func palette_label(palette: String) -> String:
	return palette.replace("_", "-").to_upper()


func _on_volume_changed(value: float, bus: String) -> void:
	settings[PauseSettings.VOLUMES_KEY][bus] = value
	PauseSettings.set_bus_volume(bus, value)


func _on_shake_changed(value: float) -> void:
	settings[PauseSettings.SHAKE_KEY] = value


func _on_palette_selected(index: int) -> void:
	var palette: String = SensorPalette.names()[index]
	settings[PauseSettings.PALETTE_KEY] = palette
	SensorPalette.set_active(palette)


func _build() -> void:
	_root = Control.new()
	_root.name = "Root"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = DIM_COLOR
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(dim)

	var panel := PanelContainer.new()
	panel.name = "Panel"
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -PANEL_SIZE.x * 0.5
	panel.offset_right = PANEL_SIZE.x * 0.5
	panel.offset_top = -PANEL_SIZE.y * 0.5
	panel.offset_bottom = PANEL_SIZE.y * 0.5
	_root.add_child(panel)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override(&"separation", ROW_GAP_PX)
	panel.add_child(rows)

	var title := _label("PAUSED", TITLE_FONT_SIZE)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rows.add_child(title)
	resume_button = _button("RESUME", close)
	rows.add_child(resume_button)
	for bus: String in PauseSettings.BUSES:
		var slider: HSlider = _slider_row(rows, bus.to_upper(), settings[PauseSettings.VOLUMES_KEY][bus])
		slider.name = "Volume" + bus
		slider.value_changed.connect(_on_volume_changed.bind(bus))
		volume_sliders[bus] = slider
	shake_slider = _slider_row(rows, SHAKE_LABEL, settings[PauseSettings.SHAKE_KEY])
	shake_slider.name = "ShakeStrength"
	shake_slider.value_changed.connect(_on_shake_changed)
	palette_option = _palette_row(rows)
	hub_button = _button("BACK TO HUB", back_to_hub)
	rows.add_child(hub_button)


func _slider_row(rows: VBoxContainer, text: String, value: float) -> HSlider:
	var row := HBoxContainer.new()
	var label := _label(text, FONT_SIZE)
	label.custom_minimum_size.x = LABEL_WIDTH_PX
	row.add_child(label)
	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = SLIDER_STEP
	slider.value = value
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(slider)
	rows.add_child(row)
	return slider


func _palette_row(rows: VBoxContainer) -> OptionButton:
	var row := HBoxContainer.new()
	var label := _label(PALETTE_LABEL, FONT_SIZE)
	label.custom_minimum_size.x = LABEL_WIDTH_PX
	row.add_child(label)
	var option := OptionButton.new()
	option.name = "Palette"
	option.add_theme_font_size_override(&"font_size", FONT_SIZE)
	option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for palette: String in SensorPalette.names():
		option.add_item(palette_label(palette))
	option.select(SensorPalette.names().find(settings[PauseSettings.PALETTE_KEY]))
	option.item_selected.connect(_on_palette_selected)
	row.add_child(option)
	rows.add_child(row)
	return option


func _button(text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.add_theme_font_size_override(&"font_size", FONT_SIZE)
	button.pressed.connect(action)
	return button


func _label(text: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_color_override(&"font_color", TEXT_COLOR)
	label.add_theme_font_size_override(&"font_size", font_size)
	return label
