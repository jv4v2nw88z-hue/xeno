class_name SettingsPanel
extends VBoxContainer
## The player's settings menu, shared by the pause menu (PauseMenu) and the title screen
## (TitleScreen). A row of tabs, the active tab's page and a RESET TAB button:
## - AUDIO: a volume slider per bus (Master, Music, SFX, Enemies, Ambience), MUTE UNFOCUSED.
## - DISPLAY: window mode, VSYNC, FPS CAP, RENDER SCALE, BRIGHTNESS, SHOW FPS.
## - GAME: CAMERA (adaptive / fixed), CAMERA ZOOM (100% = as built, higher = closer), SHAKE, DEATH CAM, PAUSE UNFOCUSED.
## - CONTROLS: STICK DEADZONE and a keyboard/mouse and a gamepad button per rebindable action
##   (InputBindings): press one, then the new key or pad input (Esc or Start cancels). An input
##   another action had swaps over to it.
## - ACCESS: COLOURS (the sensor palette, default or colour-blind), UI SCALE, CROSSHAIR (the run
##   crosshair's opacity), FILM GRAIN, SCREEN EFFECTS (chromatic split and glitch).
## Each row: a dim caption, the control, and for sliders a percentage readout. The caption of the
## focused row lights up in the accent colour. Focusing a tab (keyboard, gamepad or mouse) shows its
## page; down goes into it. Every change applies at once (Settings.apply); save() writes everything
## to settings_path (user://settings.json, PauseSettings) and the owner calls it when its menu closes.
## A / D (or LB / RB) step through the tabs. The look (UiSettingsLook, after Brian's mockup):
## icon tabs, green keyboard and amber gamepad boxes, leader lines, a segmented amber slider bar
## and RESET TAB between chevrons.
## Layout: data/menus.json "settings_panel" and data/settings.json "panel" and "look". Colours:
## data/ui.json colour keys, restyled on a palette change.

## Emitted after any row changed a setting (already applied, not yet saved).
signal setting_changed()

const MENUS_FILE: String = "menus"
const SETTINGS_FILE: String = "settings"
const TAB_AUDIO: String = "AUDIO"
const TAB_DISPLAY: String = "DISPLAY"
const TAB_GAME: String = "GAME"
const TAB_CONTROLS: String = "CONTROLS"
const TAB_ACCESS: String = "ACCESS"
const TABS: PackedStringArray = ["AUDIO", "DISPLAY", "GAME", "CONTROLS", "ACCESS"]
## The settings each tab's RESET TAB puts back. "volumes" and "bindings" are whole sections.
const TAB_KEYS: Dictionary = {
	"AUDIO": ["volumes", "mute_on_focus_loss"],
	"DISPLAY": ["window_mode", "vsync", "max_fps", "render_scale", "brightness", "show_fps"],
	"GAME": ["camera_mode", "camera_zoom", "shake_strength", "death_cam", "pause_on_focus_loss"],
	"CONTROLS": ["bindings", "stick_deadzone"],
	"ACCESS": ["palette", "ui_scale", "crosshair_opacity", "film_grain", "screen_effects"],
}
const SHAKE_CAPTION: String = "SHAKE"
const PALETTE_CAPTION: String = "COLOURS"
const RESET_TEXT: String = "RESET TAB"
const ON_TEXT: String = "ON"
const OFF_TEXT: String = "OFF"
const CAPTURE_TEXT: String = "PRESS..."
const NO_CAP_TEXT: String = "UNLIMITED"
const KEYBOARD_HEADER: String = "KEYBOARD"
const GAMEPAD_HEADER: String = "GAMEPAD"
const PERCENT: float = 100.0
## Slider rows that aren't volumes or shake: setting key -> caption.
const SLIDER_CAPTIONS: Dictionary[String, String] = {
	"render_scale": "RENDER SCALE", "brightness": "BRIGHTNESS", "ui_scale": "UI SCALE",
	"crosshair_opacity": "CROSSHAIR",
	"film_grain": "FILM GRAIN", "screen_effects": "SCREEN FX", "stick_deadzone": "DEADZONE",
	"camera_zoom": "CAMERA ZOOM",
}
const TOGGLE_CAPTIONS: Dictionary[String, String] = {
	"vsync": "VSYNC", "show_fps": "SHOW FPS", "death_cam": "DEATH CAM",
	"pause_on_focus_loss": "PAUSE UNFOCUSED", "mute_on_focus_loss": "MUTE UNFOCUSED",
}
const CHOICE_CAPTIONS: Dictionary[String, String] = {"window_mode": "WINDOW", "camera_mode": "CAMERA"}
const FPS_CAPTION: String = "FPS CAP"

## Where settings are read and written. Tests use their own file.
var settings_path: String = PauseSettings.DEFAULT_PATH
var settings: Dictionary = {}
## The sliders by bus name, and the shake slider.
var volume_sliders: Dictionary[String, HSlider] = {}
var shake_slider: HSlider
## The palette picker; item i is SensorPalette.names()[i].
var palette_option: OptionButton
## Every other row's control, by setting key: sliders, ON/OFF toggles and pickers.
var sliders: Dictionary[String, HSlider] = {}
var toggles: Dictionary[String, Button] = {}
var choice_options: Dictionary[String, OptionButton] = {}
var fps_option: OptionButton
## The CONTROLS tab's buttons: action -> {"kb": Button, "pad": Button}.
var binding_buttons: Dictionary[String, Dictionary] = {}
var tab_buttons: Dictionary[String, Button] = {}
var pages: Dictionary[String, ScrollContainer] = {}
var reset_button: Button
## The tab showing now.
var active_tab: String = TAB_AUDIO
## While waiting for a new input: the action and slot ("kb" / "pad"), else "".
var capture_action: String = ""
var capture_slot: String = ""

var _readouts: Dictionary[HSlider, Label] = {}
var _page_rows: Dictionary[String, VBoxContainer] = {}
var _outside_top: Control
var _outside_bottom: Control
var _capture_left: float = 0.0
## Buttons and their look: [Button, box kind, text colour key, lit colour key].
var _styled: Array[Array] = []
var _styling: bool = false


func _notification(what: int) -> void:
	# A palette change (UiTheme.refresh) re-colours every box; our own overrides land on children.
	if what == NOTIFICATION_THEME_CHANGED and not _styling and not _styled.is_empty():
		_restyle()


func _ready() -> void:
	UiTheme.ensure()
	settings = PauseSettings.load_from(settings_path)
	PauseSettings.apply(settings)
	_build()
	show_tab(TAB_AUDIO)


## Re-reads the settings file (after something else changed it), applies it and moves the rows.
func reload_settings() -> void:
	cancel_capture()
	settings = PauseSettings.load_from(settings_path)
	PauseSettings.apply(settings)
	_show_settings()


## Writes the settings to settings_path. False if the file can't be written.
func save() -> bool:
	cancel_capture()
	return PauseSettings.save_to(settings, settings_path)


## Picks palette `palette` (a SensorPalette name), as the COLOURS row does.
func choose_palette(palette: String) -> void:
	var index: int = SensorPalette.names().find(palette)
	if index < 0:
		push_warning("SettingsPanel: no palette named %s" % palette)
		return
	palette_option.select(index)
	_on_palette_selected(index)


## Sets one setting as its row would (tests and owners): applies it and moves the row.
func set_setting(key: String, value: Variant) -> void:
	settings[key] = value
	_changed()
	_show_settings()


## The active tab's button: where the owner puts focus first.
func first_control() -> Control:
	return tab_buttons[active_tab]


## RESET TAB, the panel's last control, for focus links to the owner's buttons below.
func last_control() -> Control:
	return reset_button


## Up from any tab goes to `top`, down from RESET TAB to `bottom` (the owner's buttons).
func link_outside(top: Control, bottom: Control) -> void:
	_outside_top = top
	_outside_bottom = bottom
	_link_focus()


## Shows tab `tab` (one of TABS) and links focus into its page.
func show_tab(tab: String) -> void:
	if not pages.has(tab):
		push_warning("SettingsPanel: no tab named %s" % tab)
		return
	cancel_capture()
	active_tab = tab
	for name_: String in TABS:
		pages[name_].visible = name_ == tab
		tab_buttons[name_].set_pressed_no_signal(name_ == tab)
	_link_focus()


## RESET TAB: the active tab's settings back to their defaults.
func reset_tab(tab: String = active_tab) -> void:
	cancel_capture()
	var fresh: Dictionary = PauseSettings.defaults()
	for key: String in TAB_KEYS.get(tab, []):
		settings[key] = fresh[key]
	_changed()
	_show_settings()


## Waits for the next key or mouse button ("kb") or pad input ("pad") to become `action`'s.
func start_capture(action: String, slot: String) -> void:
	cancel_capture()
	capture_action = action
	capture_slot = slot
	_capture_left = Data.num(SETTINGS_FILE, "rebind.capture_timeout_s")
	(binding_buttons[action][slot] as Button).text = CAPTURE_TEXT
	set_process(true)


func is_capturing() -> bool:
	return not capture_action.is_empty()


func cancel_capture() -> void:
	if not is_capturing():
		return
	var action: String = capture_action
	capture_action = ""
	capture_slot = ""
	set_process(false)
	_show_binding(action)


## Hands `event` to a running capture, as _input does (tests). True if it was used up.
func feed_capture(event: InputEvent) -> bool:
	if not is_capturing():
		return false
	if _is_cancel(event):
		cancel_capture()
		return true
	var code: String = InputBindings.capture_code(event, capture_slot,
		Data.num(SETTINGS_FILE, "rebind.capture_axis_threshold"))
	if code.is_empty():
		return true
	var action: String = capture_action
	var slot: String = capture_slot
	capture_action = ""
	capture_slot = ""
	set_process(false)
	settings[PauseSettings.BINDINGS_KEY] = InputBindings.rebind(settings[PauseSettings.BINDINGS_KEY], action, slot, code)
	_changed()
	_show_settings()
	return true


## "red_green" -> "RED-GREEN".
static func palette_label(palette: String) -> String:
	return palette.replace("_", "-").to_upper()


## Shows the tab `step` along from the active one (wrapping) and focuses its button.
func step_tab(step: int) -> void:
	var index: int = wrapi(TABS.find(active_tab) + step, 0, TABS.size())
	show_tab(TABS[index])
	if tab_buttons[TABS[index]].is_inside_tree():
		tab_buttons[TABS[index]].grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if is_capturing() or not is_visible_in_tree():
		return
	var step: int = _tab_step(event)
	if step != 0:
		step_tab(step)
		get_viewport().set_input_as_handled()


## -1 for A or LB, +1 for D or RB (pressed, not echoes), else 0.
static func _tab_step(event: InputEvent) -> int:
	if event is InputEventKey:
		var key := event as InputEventKey
		if not key.pressed or key.echo:
			return 0
		if key.physical_keycode == KEY_A:
			return -1
		if key.physical_keycode == KEY_D:
			return 1
	if event is InputEventJoypadButton:
		var button := event as InputEventJoypadButton
		if not button.pressed:
			return 0
		if button.button_index == JOY_BUTTON_LEFT_SHOULDER:
			return -1
		if button.button_index == JOY_BUTTON_RIGHT_SHOULDER:
			return 1
	return 0


func _input(event: InputEvent) -> void:
	if not is_capturing() or not is_visible_in_tree():
		return
	if event is InputEventMouseMotion:
		return
	feed_capture(event)
	get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if not is_capturing():
		set_process(false)
		return
	_capture_left -= delta
	if _capture_left <= 0.0:
		cancel_capture()


func _is_cancel(event: InputEvent) -> bool:
	if event is InputEventKey:
		var key := event as InputEventKey
		return key.pressed and not key.echo and key.physical_keycode == KEY_ESCAPE
	if event is InputEventJoypadButton:
		var button := event as InputEventJoypadButton
		return button.pressed and button.button_index == JOY_BUTTON_START
	return false


func _changed() -> void:
	PauseSettings.apply(settings)
	setting_changed.emit()


func _on_volume_changed(value: float, bus: String) -> void:
	settings[PauseSettings.VOLUMES_KEY][bus] = value
	_show_value(volume_sliders[bus])
	_changed()


func _on_shake_changed(value: float) -> void:
	settings[PauseSettings.SHAKE_KEY] = value
	_show_value(shake_slider)
	_changed()


func _on_slider_changed(value: float, key: String) -> void:
	settings[key] = value
	_show_value(sliders[key])
	_changed()


func _on_toggled(on: bool, key: String) -> void:
	settings[key] = on
	toggles[key].text = ON_TEXT if on else OFF_TEXT
	_changed()


func _on_choice_selected(index: int, key: String) -> void:
	settings[key] = PauseSettings.choices(key)[index]
	_changed()


func _on_fps_selected(index: int) -> void:
	settings[PauseSettings.MAX_FPS_KEY] = PauseSettings.fps_caps()[index]
	_changed()


func _on_palette_selected(index: int) -> void:
	var palette: String = SensorPalette.names()[index]
	settings[PauseSettings.PALETTE_KEY] = palette
	SensorPalette.set_active(palette)
	_changed()


## Moves every row to `settings` without firing its signal.
func _show_settings() -> void:
	for bus: String in volume_sliders:
		volume_sliders[bus].set_value_no_signal(settings[PauseSettings.VOLUMES_KEY][bus])
		_show_value(volume_sliders[bus])
	shake_slider.set_value_no_signal(settings[PauseSettings.SHAKE_KEY])
	_show_value(shake_slider)
	for key: String in sliders:
		sliders[key].set_value_no_signal(settings[key])
		_show_value(sliders[key])
	for key: String in toggles:
		toggles[key].set_pressed_no_signal(settings[key])
		toggles[key].text = ON_TEXT if settings[key] else OFF_TEXT
	for key: String in choice_options:
		choice_options[key].select(PauseSettings.choices(key).find(settings[key]))
	fps_option.select(PauseSettings.fps_caps().find(settings[PauseSettings.MAX_FPS_KEY]))
	palette_option.select(SensorPalette.names().find(settings[PauseSettings.PALETTE_KEY]))
	for action: String in binding_buttons:
		_show_binding(action)


func _show_binding(action: String) -> void:
	for slot: String in InputBindings.SLOTS:
		var code: String = InputBindings.code_with(settings[PauseSettings.BINDINGS_KEY], action, slot)
		(binding_buttons[action][slot] as Button).text = InputBindings.label(code)


func _build() -> void:
	set_process(false)
	add_theme_constant_override(&"separation", Data.integer(MENUS_FILE, "settings_panel.row_gap_px"))
	var bar := HBoxContainer.new()
	bar.name = "Tabs"
	bar.add_theme_constant_override(&"separation", Data.integer(SETTINGS_FILE, "panel.tab_gap_px"))
	add_child(bar)
	var group := ButtonGroup.new()
	group.allow_unpress = false
	for tab: String in TABS:
		var button := Button.new()
		button.name = "Tab" + tab.capitalize()
		button.text = tab
		button.icon = UiSettingsLook.icon(Data.text(SETTINGS_FILE, "look.tab_icons." + tab))
		button.add_theme_constant_override(&"icon_max_width", Data.integer(SETTINGS_FILE, "look.tab_icon_px"))
		button.add_theme_constant_override(&"h_separation", Data.integer(SETTINGS_FILE, "look.icon_gap_px"))
		_style(button, "tab", "text", "accent")
		button.toggle_mode = true
		button.button_group = group
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.focus_entered.connect(show_tab.bind(tab))
		button.pressed.connect(show_tab.bind(tab))
		bar.add_child(button)
		tab_buttons[tab] = button
		var page := ScrollContainer.new()
		page.name = "Page" + tab.capitalize()
		page.custom_minimum_size.y = Data.num(SETTINGS_FILE, "panel.page_height_px")
		page.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		page.follow_focus = true
		add_child(page)
		var rows := VBoxContainer.new()
		rows.name = "Rows"
		rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rows.add_theme_constant_override(&"separation", Data.integer(MENUS_FILE, "settings_panel.row_gap_px"))
		page.add_child(rows)
		pages[tab] = page
		_page_rows[tab] = rows

	for bus: String in PauseSettings.BUSES:
		var slider: HSlider = _slider_row(TAB_AUDIO, bus.to_upper(), settings[PauseSettings.VOLUMES_KEY][bus],
			[0.0, 1.0, Data.num(MENUS_FILE, "settings_panel.slider_step")])
		slider.name = "Volume" + bus
		slider.value_changed.connect(_on_volume_changed.bind(bus))
		volume_sliders[bus] = slider
	_toggle_row(TAB_AUDIO, PauseSettings.MUTE_ON_FOCUS_LOSS_KEY)

	_choice_row(TAB_DISPLAY, PauseSettings.WINDOW_MODE_KEY)
	_toggle_row(TAB_DISPLAY, PauseSettings.VSYNC_KEY)
	fps_option = _fps_row()
	_range_row(TAB_DISPLAY, PauseSettings.RENDER_SCALE_KEY)
	_range_row(TAB_DISPLAY, PauseSettings.BRIGHTNESS_KEY)
	_toggle_row(TAB_DISPLAY, PauseSettings.SHOW_FPS_KEY)

	_choice_row(TAB_GAME, PauseSettings.CAMERA_MODE_KEY)
	_range_row(TAB_GAME, PauseSettings.CAMERA_ZOOM_KEY)
	shake_slider = _slider_row(TAB_GAME, SHAKE_CAPTION, settings[PauseSettings.SHAKE_KEY],
		[0.0, 1.0, Data.num(MENUS_FILE, "settings_panel.slider_step")])
	shake_slider.name = "ShakeStrength"
	shake_slider.value_changed.connect(_on_shake_changed)
	_toggle_row(TAB_GAME, PauseSettings.DEATH_CAM_KEY)
	_toggle_row(TAB_GAME, PauseSettings.PAUSE_ON_FOCUS_LOSS_KEY)

	_range_row(TAB_CONTROLS, PauseSettings.STICK_DEADZONE_KEY)
	_binding_header()
	for action: String in InputBindings.actions():
		_binding_row(action)

	palette_option = _palette_row()
	_range_row(TAB_ACCESS, PauseSettings.UI_SCALE_KEY)
	_range_row(TAB_ACCESS, PauseSettings.CROSSHAIR_OPACITY_KEY)
	_range_row(TAB_ACCESS, PauseSettings.FILM_GRAIN_KEY)
	_range_row(TAB_ACCESS, PauseSettings.SCREEN_EFFECTS_KEY)

	reset_button = Button.new()
	reset_button.name = "ResetTab"
	reset_button.text = RESET_TEXT
	reset_button.icon = UiSettingsLook.icon(Data.text(SETTINGS_FILE, "look.reset_icon"))
	reset_button.add_theme_constant_override(&"icon_max_width", Data.integer(SETTINGS_FILE, "look.tab_icon_px"))
	reset_button.add_theme_constant_override(&"h_separation", Data.integer(SETTINGS_FILE, "look.icon_gap_px"))
	_style(reset_button, "reset", "text", "text_bright")
	reset_button.add_child(UiSettingsLook.ChevronEnds.new())
	reset_button.pressed.connect(func() -> void: reset_tab())
	add_child(reset_button)
	_show_settings()


## Tabs -> the page's first row; the page's last row -> RESET TAB; and out to the owner's buttons.
func _link_focus() -> void:
	if reset_button == null:
		return
	var controls: Array[Control] = _page_controls(active_tab)
	var first: Control = controls[0] if not controls.is_empty() else reset_button
	var last: Control = controls[-1] if not controls.is_empty() else tab_buttons[active_tab]
	for tab: String in TABS:
		var button: Button = tab_buttons[tab]
		button.focus_neighbor_bottom = button.get_path_to(first)
		if _outside_top != null:
			button.focus_neighbor_top = button.get_path_to(_outside_top)
	for control: Control in controls:
		if _row_of(control) == _row_of(first):
			control.focus_neighbor_top = control.get_path_to(tab_buttons[active_tab])
		if _row_of(control) == _row_of(last):
			control.focus_neighbor_bottom = control.get_path_to(reset_button)
	reset_button.focus_neighbor_top = reset_button.get_path_to(last)
	if _outside_bottom != null:
		reset_button.focus_neighbor_bottom = reset_button.get_path_to(_outside_bottom)


## The focusable controls on `tab`'s page, top to bottom.
func _page_controls(tab: String) -> Array[Control]:
	var out: Array[Control] = []
	for row: Node in _page_rows[tab].get_children():
		for child: Node in row.get_children():
			if child is Control and (child as Control).focus_mode == Control.FOCUS_ALL:
				out.append(child as Control)
	return out


func _row_of(control: Control) -> Node:
	return control.get_parent()


func _row(tab: String, caption_text: String, leader: bool = true) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", Data.integer(MENUS_FILE, "settings_panel.column_gap_px"))
	var caption: Label = UiTheme.label(caption_text, UiTheme.DIM_LABEL)
	caption.name = "Caption"
	caption.custom_minimum_size.x = Data.num(MENUS_FILE, "settings_panel.caption_width_px")
	caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if leader:
		caption.add_child(UiSettingsLook.Leader.new())
	row.add_child(caption)
	_page_rows[tab].add_child(row)
	return row


func _slider_row(tab: String, caption_text: String, value: float, ends: Array) -> HSlider:
	var row: HBoxContainer = _row(tab, caption_text, false)
	var readout: Label = UiTheme.label("", UiTheme.BODY_LABEL)
	readout.name = "Value"
	readout.custom_minimum_size.x = Data.num(MENUS_FILE, "settings_panel.value_width_px")
	readout.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	readout.add_theme_color_override(&"font_color", UiTheme.color("accent"))
	row.add_child(readout)
	var slider := HSlider.new()
	slider.min_value = ends[0]
	slider.max_value = ends[1]
	slider.step = ends[2]
	slider.value = value
	slider.custom_minimum_size.x = Data.num(MENUS_FILE, "settings_panel.slider_width_px")
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for style: StringName in [&"slider", &"grabber_area", &"grabber_area_highlight"]:
		slider.add_theme_stylebox_override(style, StyleBoxEmpty.new())
	slider.add_child(UiSettingsLook.SegmentTrack.new())
	row.add_child(slider)
	_readouts[slider] = readout
	_show_value(slider)
	_light_caption_on_focus(slider, row.get_node(^"Caption") as Label)
	return slider


## A slider for a data/settings.json ranges setting.
func _range_row(tab: String, key: String) -> void:
	var ends: PackedFloat32Array = PauseSettings.range_of(key)
	var slider: HSlider = _slider_row(tab, SLIDER_CAPTIONS[key], settings[key], [ends[0], ends[1], ends[2]])
	slider.name = key.to_pascal_case()
	slider.value_changed.connect(_on_slider_changed.bind(key))
	sliders[key] = slider


func _toggle_row(tab: String, key: String) -> void:
	var row: HBoxContainer = _row(tab, TOGGLE_CAPTIONS[key])
	var toggle := Button.new()
	toggle.name = key.to_pascal_case()
	toggle.toggle_mode = true
	toggle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style(toggle, "field", "text", "text_bright")
	toggle.toggled.connect(_on_toggled.bind(key))
	row.add_child(toggle)
	_light_caption_on_focus(toggle, row.get_node(^"Caption") as Label)
	toggles[key] = toggle


func _choice_row(tab: String, key: String) -> void:
	var row: HBoxContainer = _row(tab, CHOICE_CAPTIONS[key])
	var option := OptionButton.new()
	option.name = key.to_pascal_case()
	option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style(option, "field", "text", "text_bright")
	for choice: String in PauseSettings.choices(key):
		option.add_item(choice.to_upper())
	option.item_selected.connect(_on_choice_selected.bind(key))
	row.add_child(option)
	_light_caption_on_focus(option, row.get_node(^"Caption") as Label)
	choice_options[key] = option


func _fps_row() -> OptionButton:
	var row: HBoxContainer = _row(TAB_DISPLAY, FPS_CAPTION)
	var option := OptionButton.new()
	option.name = "MaxFps"
	option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style(option, "field", "text", "text_bright")
	for cap: int in PauseSettings.fps_caps():
		option.add_item(NO_CAP_TEXT if cap == 0 else str(cap))
	option.item_selected.connect(_on_fps_selected)
	row.add_child(option)
	_light_caption_on_focus(option, row.get_node(^"Caption") as Label)
	return option


func _palette_row() -> OptionButton:
	var row: HBoxContainer = _row(TAB_ACCESS, PALETTE_CAPTION)
	var option := OptionButton.new()
	option.name = "Palette"
	option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style(option, "field", "text", "text_bright")
	for palette: String in SensorPalette.names():
		option.add_item(palette_label(palette))
	option.item_selected.connect(_on_palette_selected)
	row.add_child(option)
	_light_caption_on_focus(option, row.get_node(^"Caption") as Label)
	return option


## KEYBOARD and GAMEPAD over the bind columns, between hazard hatching.
func _binding_header() -> void:
	var row: HBoxContainer = _row(TAB_CONTROLS, "", false)
	row.name = "BindHeader"
	(row.get_node(^"Caption") as Label).add_child(_full_hatch())
	for text: String in [KEYBOARD_HEADER, GAMEPAD_HEADER]:
		var column := HBoxContainer.new()
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		column.add_child(UiSettingsLook.Hatch.new())
		var header: Label = UiTheme.label(text, UiTheme.DIM_LABEL)
		header.name = "Header" + text.capitalize()
		column.add_child(header)
		column.add_child(UiSettingsLook.Hatch.new())
		row.add_child(column)


func _full_hatch() -> UiSettingsLook.Hatch:
	var hatch := UiSettingsLook.Hatch.new()
	hatch.set_anchors_preset(Control.PRESET_HCENTER_WIDE)
	hatch.offset_top = -hatch.custom_minimum_size.y * 0.5
	hatch.offset_bottom = hatch.custom_minimum_size.y * 0.5
	return hatch


func _binding_row(action: String) -> void:
	var row: HBoxContainer = _row(TAB_CONTROLS, InputBindings.action_label(action))
	row.name = "Bind" + action.to_pascal_case()
	var buttons: Dictionary = {}
	for slot: String in InputBindings.SLOTS:
		var button := Button.new()
		button.name = slot.to_pascal_case()
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.clip_text = true
		if slot == InputBindings.SLOTS[0]:
			_style(button, "bind_kb", "border_bright", "text_bright")
		else:
			_style(button, "bind_pad", "accent", "text_bright")
		button.pressed.connect(start_capture.bind(action, slot))
		row.add_child(button)
		_light_caption_on_focus(button, row.get_node(^"Caption") as Label)
		buttons[slot] = button
	binding_buttons[action] = buttons


func _show_value(slider: HSlider) -> void:
	_readouts[slider].text = Data.text(SETTINGS_FILE, "look.readout_format") % roundi(slider.value * PERCENT)


## Styles `button` as UiSettingsLook box `kind` and remembers it for palette changes.
func _style(button: Button, kind: String, text_key: String, lit_key: String) -> void:
	_styled.append([button, kind, text_key, lit_key])
	_styling = true
	UiSettingsLook.style_button(button, kind, text_key, lit_key)
	_styling = false


func _restyle() -> void:
	_styling = true
	for entry: Array in _styled:
		UiSettingsLook.style_button(entry[0] as Button, entry[1], entry[2], entry[3])
	for slider: HSlider in _readouts:
		_readouts[slider].add_theme_color_override(&"font_color", UiTheme.color("accent"))
	_styling = false


func _light_caption_on_focus(control: Control, caption: Label) -> void:
	control.focus_entered.connect(func() -> void: caption.theme_type_variation = UiTheme.ACCENT_LABEL)
	control.focus_exited.connect(func() -> void: caption.theme_type_variation = UiTheme.DIM_LABEL)
