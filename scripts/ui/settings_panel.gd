class_name SettingsPanel
extends VBoxContainer
## The player's settings as a block of rows, shared by the pause menu (PauseMenu) and the title
## screen (TitleScreen): a volume slider per audio bus (Master, Music, SFX, Enemies, Ambience), the
## screen-shake strength and the sensor colour palette (default or a colour-blind one).
## Each row: a dim caption, the control, and for sliders a percentage readout. The caption of the
## focused row lights up in the accent colour, so keyboard and gamepad players see where they are.
## Volumes and the palette apply at once; save() writes everything to settings_path
## (user://settings.json, PauseSettings) and the owner calls it when its menu closes.
## Layout: data/menus.json "settings_panel". Colours and fonts: the theme (UiTheme).

## Emitted after any row changed a setting (already applied, not yet saved).
signal setting_changed()

const MENUS_FILE: String = "menus"
const SHAKE_CAPTION: String = "SHAKE"
const PALETTE_CAPTION: String = "COLOURS"
const PERCENT: float = 100.0
const PERCENT_FORMAT: String = "%d%%"

## Where settings are read and written. Tests use their own file.
var settings_path: String = PauseSettings.DEFAULT_PATH
var settings: Dictionary = {}
## The sliders by bus name, and the shake slider.
var volume_sliders: Dictionary[String, HSlider] = {}
var shake_slider: HSlider
## The palette picker; item i is SensorPalette.names()[i].
var palette_option: OptionButton

var _readouts: Dictionary[HSlider, Label] = {}


func _ready() -> void:
	UiTheme.ensure()
	settings = PauseSettings.load_from(settings_path)
	PauseSettings.apply(settings)
	_build()


## Re-reads the settings file (after something else changed it), applies it and moves the rows.
func reload_settings() -> void:
	settings = PauseSettings.load_from(settings_path)
	PauseSettings.apply(settings)
	for bus: String in volume_sliders:
		volume_sliders[bus].set_value_no_signal(settings[PauseSettings.VOLUMES_KEY][bus])
		_show_value(volume_sliders[bus])
	shake_slider.set_value_no_signal(settings[PauseSettings.SHAKE_KEY])
	_show_value(shake_slider)
	palette_option.select(SensorPalette.names().find(settings[PauseSettings.PALETTE_KEY]))


## Writes the settings to settings_path. False if the file can't be written.
func save() -> bool:
	return PauseSettings.save_to(settings, settings_path)


## Picks palette `palette` (a SensorPalette name), as the COLOURS row does.
func choose_palette(palette: String) -> void:
	var index: int = SensorPalette.names().find(palette)
	if index < 0:
		push_warning("SettingsPanel: no palette named %s" % palette)
		return
	palette_option.select(index)
	_on_palette_selected(index)


## The first row's control, for the owner to give focus to.
func first_control() -> Control:
	return volume_sliders[PauseSettings.BUSES[0]]


## The last row's control (the palette picker), for focus links to the owner's buttons below.
func last_control() -> Control:
	return palette_option


## "red_green" -> "RED-GREEN".
static func palette_label(palette: String) -> String:
	return palette.replace("_", "-").to_upper()


func _on_volume_changed(value: float, bus: String) -> void:
	settings[PauseSettings.VOLUMES_KEY][bus] = value
	PauseSettings.set_bus_volume(bus, value)
	_show_value(volume_sliders[bus])
	setting_changed.emit()


func _on_shake_changed(value: float) -> void:
	settings[PauseSettings.SHAKE_KEY] = value
	_show_value(shake_slider)
	setting_changed.emit()


func _on_palette_selected(index: int) -> void:
	var palette: String = SensorPalette.names()[index]
	settings[PauseSettings.PALETTE_KEY] = palette
	SensorPalette.set_active(palette)
	setting_changed.emit()


func _build() -> void:
	add_theme_constant_override(&"separation", Data.integer(MENUS_FILE, "settings_panel.row_gap_px"))
	for bus: String in PauseSettings.BUSES:
		var slider: HSlider = _slider_row(bus.to_upper(), settings[PauseSettings.VOLUMES_KEY][bus])
		slider.name = "Volume" + bus
		slider.value_changed.connect(_on_volume_changed.bind(bus))
		volume_sliders[bus] = slider
	shake_slider = _slider_row(SHAKE_CAPTION, settings[PauseSettings.SHAKE_KEY])
	shake_slider.name = "ShakeStrength"
	shake_slider.value_changed.connect(_on_shake_changed)
	palette_option = _palette_row()


func _row(caption_text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", Data.integer(MENUS_FILE, "settings_panel.column_gap_px"))
	var caption: Label = UiTheme.label(caption_text, UiTheme.DIM_LABEL)
	caption.name = "Caption"
	caption.custom_minimum_size.x = Data.num(MENUS_FILE, "settings_panel.caption_width_px")
	caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(caption)
	add_child(row)
	return row


func _slider_row(caption_text: String, value: float) -> HSlider:
	var row: HBoxContainer = _row(caption_text)
	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = Data.num(MENUS_FILE, "settings_panel.slider_step")
	slider.value = value
	slider.custom_minimum_size.x = Data.num(MENUS_FILE, "settings_panel.slider_width_px")
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(slider)
	var readout: Label = UiTheme.label("", UiTheme.BODY_LABEL)
	readout.name = "Value"
	readout.custom_minimum_size.x = Data.num(MENUS_FILE, "settings_panel.value_width_px")
	readout.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	readout.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(readout)
	_readouts[slider] = readout
	_show_value(slider)
	_light_caption_on_focus(slider, row.get_node(^"Caption") as Label)
	return slider


func _palette_row() -> OptionButton:
	var row: HBoxContainer = _row(PALETTE_CAPTION)
	var option := OptionButton.new()
	option.name = "Palette"
	option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for palette: String in SensorPalette.names():
		option.add_item(palette_label(palette))
	option.select(SensorPalette.names().find(settings[PauseSettings.PALETTE_KEY]))
	option.item_selected.connect(_on_palette_selected)
	row.add_child(option)
	_light_caption_on_focus(option, row.get_node(^"Caption") as Label)
	return option


func _show_value(slider: HSlider) -> void:
	_readouts[slider].text = PERCENT_FORMAT % roundi(slider.value * PERCENT)


func _light_caption_on_focus(control: Control, caption: Label) -> void:
	control.focus_entered.connect(func() -> void: caption.theme_type_variation = UiTheme.ACCENT_LABEL)
	control.focus_exited.connect(func() -> void: caption.theme_type_variation = UiTheme.DIM_LABEL)
