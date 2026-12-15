extends XenoTestScene
## Test: the shared UI theme (UiTheme, data/ui.json). The project theme gets our own font and every
## variation the screens use; colours follow the sensor palette (a colour-blind pick recolours the
## menus too); every palette keeps text readable on its panels (contrast ratio); the font covers
## every character the game prints. The scene is also a swatch of every widget in the theme.
## Play (F6): look at the swatch; press 1 / 2 / 3 for the default, red-green and blue-yellow palettes.

const SETTLE_FRAMES: int = 4
## WCAG contrast: body text 4.5:1, large or bold UI (accents, warnings) 3:1.
const TEXT_CONTRAST: float = 4.5
const ACCENT_CONTRAST: float = 3.0
const COLOR_TOLERANCE: float = 0.01
const LABEL_VARIATIONS: Array[StringName] = [UiTheme.HUD_LABEL, UiTheme.HUD_SMALL, UiTheme.HUD_VALUE,
	UiTheme.BODY_LABEL, UiTheme.DIM_LABEL, UiTheme.ACCENT_LABEL, UiTheme.DANGER_LABEL, UiTheme.OK_LABEL,
	UiTheme.HEADER_LABEL, UiTheme.TITLE_LABEL, UiTheme.DISPLAY_LABEL]
const PALETTE_KEYS: Array[Key] = [KEY_1, KEY_2, KEY_3]

var _hud_label: Label
var _button: Button
var _bar: UiBar
var _panel: PanelContainer


func setup() -> void:
	UiTheme.ensure()
	_build_swatch()


func run_checks() -> void:
	for _i: int in SETTLE_FRAMES:
		await get_tree().process_frame
	var theme: Theme = ThemeDB.get_project_theme()
	check(theme != null and theme.resource_path == UiTheme.THEME_PATH, "the project theme is %s" % UiTheme.THEME_PATH)
	var font: Font = _hud_label.get_theme_font(&"font")
	check(font is FontVariation and (font as FontVariation).base_font.resource_path == UiTheme.FONT_REGULAR_PATH,
		"HUD labels use the Xeno Sensor font")
	for variation: StringName in LABEL_VARIATIONS:
		check(theme.is_type_variation(variation, &"Label"), "%s is a Label variation" % variation)
	for variation: StringName in [UiTheme.HUD_PANEL, UiTheme.BANNER_PANEL, UiTheme.DANGER_PANEL]:
		check(theme.is_type_variation(variation, &"PanelContainer"), "%s is a PanelContainer variation" % variation)
	for variation: StringName in [UiTheme.CARD_BUTTON, UiTheme.ACCENT_BUTTON]:
		check(theme.is_type_variation(variation, &"Button"), "%s is a Button variation" % variation)
	check(_hud_label.get_theme_font_size(&"font_size") == UiTheme.font_size("hud"), "HUD text size comes from ui.json")
	check(_hud_label.get_theme_constant(&"outline_size") == Data.integer("ui", "font.hud_outline_px"), "HUD text is outlined")
	_check_glyphs(font)

	# Every palette reads: text and accents stand out from the panels they sit on.
	for palette: String in SensorPalette.names():
		SensorPalette.set_active(palette)
		await get_tree().process_frame
		_check_palette(palette)
	SensorPalette.clear_choice()
	await get_tree().process_frame
	check(_same(_hud_label.get_theme_color(&"font_color"), UiTheme.color("text")), "back on the default palette, text is ui.json's")

	_bar.value = 2.0
	check(is_equal_approx(_bar.value, 1.0), "a bar clamps its value to 0..1")
	check(_panel.get_child_count(true) == _panel.get_child_count() + 1 and _panel.get_child(-1, true) is UiBrackets,
		"a panel carries its corner brackets as an internal child")


func _check_palette(palette: String) -> void:
	var text: Color = UiTheme.color("text")
	check(_same(_hud_label.get_theme_color(&"font_color"), text), "%s: on-screen text recoloured" % palette)
	check(_same(_button.get_theme_color(&"font_focus_color"), UiTheme.color("accent")), "%s: buttons recoloured" % palette)
	var panel: Color = _over_black(UiTheme.color("panel"))
	for key: String in ["text", "text_bright"]:
		var ratio: float = _contrast(UiTheme.color(key), panel)
		check(ratio >= TEXT_CONTRAST, "%s: %s on a panel reads (contrast %.1f)" % [palette, key, ratio])
	for key: String in ["accent", "danger", "ok", "text_dim"]:
		var ratio: float = _contrast(UiTheme.color(key), panel)
		check(ratio >= ACCENT_CONTRAST, "%s: %s on a panel reads (contrast %.1f)" % [palette, key, ratio])
	check(not _same(UiTheme.color("accent"), UiTheme.color("danger")), "%s: warnings and danger differ" % palette)


func _check_glyphs(font: Font) -> void:
	var base: Font = (font as FontVariation).base_font
	var missing := PackedStringArray()
	for code: int in range(32, 127):
		if not base.has_char(code):
			missing.append(char(code))
	for ch: String in ["°", "×", "→", "▲", "◆"]:
		if not base.has_char(ch.unicode_at(0)):
			missing.append(ch)
	check(missing.is_empty(), "the font has every character the game prints (missing: %s)" % "".join(missing))


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.is_pressed():
		var index: int = PALETTE_KEYS.find((event as InputEventKey).keycode)
		if index >= 0 and index < SensorPalette.names().size():
			SensorPalette.set_active(SensorPalette.names()[index])


func _build_swatch() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	layer.add_child(UiTheme.backdrop())
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(center)
	var panel: PanelContainer = UiTheme.panel()
	_panel = panel
	center.add_child(panel)
	var rows := VBoxContainer.new()
	panel.add_child(rows)
	rows.add_child(UiTheme.label("XENO", UiTheme.DISPLAY_LABEL))
	rows.add_child(UiTheme.label("SIGNAL LOST", UiTheme.TITLE_LABEL))
	rows.add_child(UiTheme.label("SETTINGS", UiTheme.HEADER_LABEL))
	rows.add_child(UiTheme.label("Body text: the scanner paints what it touches.", UiTheme.BODY_LABEL))
	rows.add_child(UiTheme.label("Dim hint: Esc to go back", UiTheme.DIM_LABEL))
	var tags := HBoxContainer.new()
	for v: StringName in [UiTheme.ACCENT_LABEL, UiTheme.DANGER_LABEL, UiTheme.OK_LABEL]:
		tags.add_child(UiTheme.label(String(v).replace("Label", "").to_upper(), v))
	rows.add_child(tags)
	_hud_label = UiTheme.label("HULL 87 / 100", UiTheme.HUD_LABEL)
	rows.add_child(_hud_label)
	rows.add_child(UiTheme.label("30 / 120", UiTheme.HUD_VALUE))
	_bar = UiBar.new()
	_bar.custom_minimum_size = Vector2(260.0, 14.0)
	_bar.value = 0.7
	_bar.fill_color = UiTheme.color("ok")
	rows.add_child(_bar)
	_button = Button.new()
	_button.text = "RESUME"
	rows.add_child(_button)
	var accent := Button.new()
	accent.text = "NEW UPGRADE"
	accent.theme_type_variation = UiTheme.ACCENT_BUTTON
	rows.add_child(accent)
	var slider := HSlider.new()
	slider.max_value = 1.0
	slider.step = 0.05
	slider.value = 0.6
	rows.add_child(slider)
	var option := OptionButton.new()
	for item: String in ["DEFAULT", "RED-GREEN", "BLUE-YELLOW"]:
		option.add_item(item)
	rows.add_child(option)
	var banner: PanelContainer = UiTheme.panel(UiTheme.BANNER_PANEL, false)
	banner.add_child(UiTheme.label("STORY UPGRADE: AUTO SCANNER", UiTheme.ACCENT_LABEL))
	rows.add_child(banner)
	_button.grab_focus()


func _same(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) < COLOR_TOLERANCE and absf(a.g - b.g) < COLOR_TOLERANCE and absf(a.b - b.b) < COLOR_TOLERANCE


func _over_black(c: Color) -> Color:
	return Color(c.r * c.a, c.g * c.a, c.b * c.a, 1.0)


static func _luminance(c: Color) -> float:
	var channels: Array[float] = []
	for v: float in [c.r, c.g, c.b]:
		channels.append(v / 12.92 if v <= 0.03928 else pow((v + 0.055) / 1.055, 2.4))
	return 0.2126 * channels[0] + 0.7152 * channels[1] + 0.0722 * channels[2]


static func _contrast(a: Color, b: Color) -> float:
	var la: float = _luminance(a)
	var lb: float = _luminance(b)
	return (maxf(la, lb) + 0.05) / (minf(la, lb) + 0.05)
