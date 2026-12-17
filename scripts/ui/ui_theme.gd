class_name UiTheme
extends RefCounted
## The shared look of every 2D screen: fonts, colours, panels, buttons, sliders, bars.
##
## The project theme (project.godot gui/theme/custom = assets/ui/xeno_theme.tres) holds only the
## default font, so the editor shows it. ensure() fills in the rest from data/ui.json the first time
## any screen asks; refresh() rebuilds it in the active sensor palette (SensorPalette.set_active calls
## it), so the colour-blind palettes recolour the HUD and menus too. Screens never hard-code a
## colour or a font size: they pick a theme type variation (below) and read colours with color().
##
## Label variations: HudLabel, HudSmall, HudValue (outlined, for the HUD over the point cloud),
## BodyLabel, DimLabel, AccentLabel, DangerLabel, OkLabel, HeaderLabel, TitleLabel, DisplayLabel.
## Panel variations (PanelContainer): the default panel, HudPanel (soft plate), BannerPanel
## (accent bar on the left), DangerPanel (red edge). Button variations: the default, CardButton
## (upgrade cards), AccentButton (new or important). Plus HSlider, OptionButton, PopupMenu,
## ProgressBar, HSeparator.
##
## The grungy menu look (docs/08-art-audio.md "Menu style", data/ui.json "grunge"): menu panels get a
## rusted, riveted frame with dripping slime (UiGrungeFrame) instead of plain brackets, plate()
## makes the slimmer plates (tab bars, hint strips), buttons are generated rusty plates with a
## coloured lip and AccentButton is the hazard-striped plate (UiGrungeArt), the backdrop behind a
## menu has falling code (UiCodeRain), and HUD plates get only a light rusty edge so the HUD stays
## readable over the point cloud.

const UI_FILE: String = "ui"
const THEME_PATH: String = "res://assets/ui/xeno_theme.tres"
const FONT_REGULAR_PATH: String = "res://assets/fonts/xeno_sensor_regular.ttf"
const FONT_BOLD_PATH: String = "res://assets/fonts/xeno_sensor_bold.ttf"
## The bold condensed face for titles, headers and buttons (tools/gen_font.py, Block).
const FONT_BLOCK_PATH: String = "res://assets/fonts/xeno_sensor_block.ttf"
## The clean sans for the hub (DejaVu Sans, docs/asset-licences.md), drawn a little narrower.
const FONT_CLEAN_PATH: String = "res://assets/fonts/dejavu_sans.ttf"
const FONT_CLEAN_BOLD_PATH: String = "res://assets/fonts/dejavu_sans_bold.ttf"
const PALETTES_KEY: String = "palettes"
const DEFAULT_PALETTE: String = "default"

const HUD_LABEL: StringName = &"HudLabel"
const HUD_SMALL: StringName = &"HudSmall"
const HUD_VALUE: StringName = &"HudValue"
const BODY_LABEL: StringName = &"BodyLabel"
const DIM_LABEL: StringName = &"DimLabel"
const ACCENT_LABEL: StringName = &"AccentLabel"
const DANGER_LABEL: StringName = &"DangerLabel"
const OK_LABEL: StringName = &"OkLabel"
const HEADER_LABEL: StringName = &"HeaderLabel"
const TITLE_LABEL: StringName = &"TitleLabel"
const DISPLAY_LABEL: StringName = &"DisplayLabel"
const HUD_PANEL: StringName = &"HudPanel"
const BANNER_PANEL: StringName = &"BannerPanel"
const DANGER_PANEL: StringName = &"DangerPanel"
## A slim plate (plate()): less padding than a panel.
const PLATE_PANEL: StringName = &"PlatePanel"
## Hazard-striped plates (UiGrungeArt.hazard_plate): HazardPanel dim (warning strips), HazardLitPanel
## glowing (the chosen START RUN row).
const HAZARD_PANEL: StringName = &"HazardPanel"
const HAZARD_LIT_PANEL: StringName = &"HazardLitPanel"
const CARD_BUTTON: StringName = &"CardButton"
const ACCENT_BUTTON: StringName = &"AccentButton"

## Size of the generated slider grabber and option arrow icons, in grabber_px units.
const ARROW_ICON_PX: int = 12

static var _built: bool = false
static var _built_palette: String = ""
static var _regular: FontVariation
static var _bold: FontVariation
static var _title: FontVariation
static var _header: FontVariation
static var _clean: FontVariation
static var _clean_bold: FontVariation


## Builds the theme into the project theme once (cheap after that). Every screen calls it in _ready.
static func ensure() -> void:
	if _built and _built_palette == SensorPalette.active():
		return
	_build()


## Rebuilds the theme in the active palette and tells every Control on screen to re-read it.
static func refresh() -> void:
	_build()
	var loop := Engine.get_main_loop() as SceneTree
	if loop != null and loop.root != null:
		loop.root.propagate_notification(Control.NOTIFICATION_THEME_CHANGED)


## Colour `key` of data/ui.json "colors" in the active sensor palette.
static func color(key: String) -> Color:
	var palette: String = SensorPalette.active()
	if palette != DEFAULT_PALETTE:
		var path: String = "%s.%s.%s" % [PALETTES_KEY, palette, key]
		if Data.has_value(UI_FILE, path):
			return Data.color(UI_FILE, path)
	return Data.color(UI_FILE, "colors." + key)


## Font size `key` of data/ui.json "font_sizes".
static func font_size(key: String) -> int:
	return Data.integer(UI_FILE, "font_sizes." + key)


static func num(path: String) -> float:
	return Data.num(UI_FILE, path)


## The regular font (bold = false) or the bold one, with the engine font as fallback for any
## character our font lacks.
static func font(bold: bool = false) -> Font:
	ensure()
	return _bold if bold else _regular


## The bold condensed Block font with title letter spacing (logos, screen titles).
static func title_font() -> Font:
	ensure()
	return _title


## The clean sans (bold or not) for the hub: DejaVu Sans squeezed to data/ui.json
## font.clean_condense of its width, with font.clean_letter_spacing_px between letters.
static func clean_font(bold: bool = false) -> Font:
	if _clean == null:
		_clean = _make_clean(FONT_CLEAN_PATH)
		_clean_bold = _make_clean(FONT_CLEAN_BOLD_PATH)
	return _clean_bold if bold else _clean


static func _make_clean(path: String) -> FontVariation:
	var out := FontVariation.new()
	out.base_font = load(path) as FontFile
	out.fallbacks = [ThemeDB.fallback_font] as Array[Font]
	out.variation_transform = Transform2D(Vector2(num("font.clean_condense"), 0.0), Vector2(0.0, 1.0), Vector2.ZERO)
	out.spacing_glyph = Data.integer(UI_FILE, "font.clean_letter_spacing_px")
	return out


## A Label with `text` in theme variation `variation` (one of the constants above).
static func label(text: String, variation: StringName = &"") -> Label:
	ensure()
	var out := Label.new()
	out.text = text
	out.theme_type_variation = variation
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return out


## A PanelContainer in `variation` with the rusted grunge frame over it (UiGrungeFrame: rivets,
## slime drips). brackets = false: no frame (HUD plates, banners).
static func panel(variation: StringName = &"", brackets: bool = true) -> PanelContainer:
	ensure()
	var out := PanelContainer.new()
	out.theme_type_variation = variation
	if brackets:
		add_frame(out, UiGrungeFrame.STYLE_FRAME, "danger" if variation == DANGER_PANEL else "border_bright")
	return out


## A slim rusted plate (UiGrungeFrame "plate" style, no drips): tab bars, hint strips, small labels.
static func plate(variation: StringName = &"") -> PanelContainer:
	ensure()
	var out := PanelContainer.new()
	out.theme_type_variation = PLATE_PANEL if variation == &"" else variation
	add_frame(out, UiGrungeFrame.STYLE_PLATE)
	return out


## The grunge frame over `target` (an internal UiGrungeFrame child that fills it). `style`: a
## data/ui.json "grunge" section; `lip_key`: the colour of its inner lip.
static func add_frame(target: Control, style: String = UiGrungeFrame.STYLE_FRAME,
		lip_key: String = "border_bright") -> UiGrungeFrame:
	var out := UiGrungeFrame.new()
	out.name = "Brackets"
	out.style = style
	out.lip_key = lip_key
	target.add_child(out, false, Node.INTERNAL_MODE_BACK)
	return out


## Corner brackets drawn over `target` (a UiBrackets child that fills it). `color_key`: a
## data/ui.json colour key.
static func add_brackets(target: Control, color_key: String = "border_bright") -> UiBrackets:
	var out := UiBrackets.new()
	out.name = "Brackets"
	out.color_key = color_key
	target.add_child(out, false, Node.INTERNAL_MODE_BACK)
	return out


## A full-screen dim with faint drifting scan lines (menus over the game).
static func backdrop() -> ColorRect:
	ensure()
	var out := ColorRect.new()
	out.name = "Backdrop"
	out.color = color("backdrop")
	out.set_anchors_preset(Control.PRESET_FULL_RECT)
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	out.add_child(UiCodeRain.new(Data.num(UI_FILE, "grunge.code_rain.backdrop_rain_alpha")), false, Node.INTERNAL_MODE_BACK)
	var lines := UiScanlines.new()
	lines.set_anchors_preset(Control.PRESET_FULL_RECT)
	out.add_child(lines, false, Node.INTERNAL_MODE_BACK)
	return out


static func _build() -> void:
	var project: Theme = ThemeDB.get_project_theme()
	if project == null:
		push_error("UiTheme: no project theme; set gui/theme/custom to %s" % THEME_PATH)
		return
	_make_fonts()
	var t := Theme.new()
	t.default_font = _regular
	t.default_font_size = font_size("default")
	_labels(t)
	_panels(t)
	_buttons(t)
	_controls(t)
	# Mark it built before merging: merging tells every Control the theme changed, and a screen that
	# rebuilds its panels then must not start a second build (endless recursion).
	_built = true
	_built_palette = SensorPalette.active()
	project.merge_with(t)


static func _make_fonts() -> void:
	if _regular != null:
		return
	var regular := load(FONT_REGULAR_PATH) as FontFile
	var bold := load(FONT_BOLD_PATH) as FontFile
	var block := load(FONT_BLOCK_PATH) as FontFile
	var fallbacks: Array[Font] = [ThemeDB.fallback_font]
	_regular = FontVariation.new()
	_regular.base_font = regular
	_regular.fallbacks = fallbacks
	_bold = FontVariation.new()
	_bold.base_font = bold
	_bold.fallbacks = fallbacks
	_title = FontVariation.new()
	_title.base_font = block
	_title.fallbacks = fallbacks
	_title.spacing_glyph = Data.integer(UI_FILE, "font.title_letter_spacing_px")
	_header = FontVariation.new()
	_header.base_font = block
	_header.fallbacks = fallbacks
	_header.spacing_glyph = Data.integer(UI_FILE, "font.header_letter_spacing_px")


static func _label_variation(t: Theme, name: StringName, color_key: String, size_key: String,
		label_font: Font, outline: bool) -> void:
	t.set_type_variation(name, &"Label")
	t.set_color(&"font_color", name, color(color_key))
	t.set_font_size(&"font_size", name, font_size(size_key))
	t.set_font(&"font", name, label_font)
	if outline:
		t.set_color(&"font_outline_color", name, color("outline"))
		t.set_constant(&"outline_size", name, Data.integer(UI_FILE, "font.hud_outline_px"))


static func _labels(t: Theme) -> void:
	t.set_color(&"font_color", &"Label", color("text"))
	t.set_color(&"font_outline_color", &"Label", color("outline"))
	_label_variation(t, HUD_LABEL, "text", "hud", _regular, true)
	_label_variation(t, HUD_SMALL, "text_dim", "hud_small", _regular, true)
	_label_variation(t, HUD_VALUE, "text_bright", "hud_value", _bold, true)
	_label_variation(t, BODY_LABEL, "text", "default", _regular, false)
	_label_variation(t, DIM_LABEL, "text_dim", "small", _regular, false)
	_label_variation(t, ACCENT_LABEL, "accent", "default", _bold, false)
	_label_variation(t, DANGER_LABEL, "danger", "default", _bold, false)
	_label_variation(t, OK_LABEL, "ok", "default", _bold, false)
	_label_variation(t, HEADER_LABEL, "text_bright", "header", _header, false)
	_label_variation(t, TITLE_LABEL, "text_bright", "title", _title, false)
	_label_variation(t, DISPLAY_LABEL, "text_bright", "display", _title, false)


static func _box(fill: Color, border: Color, border_px: int, padding: Vector2) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.set_border_width_all(border_px)
	box.content_margin_left = padding.x
	box.content_margin_right = padding.x
	box.content_margin_top = padding.y
	box.content_margin_bottom = padding.y
	box.anti_aliasing = false
	return box


static func _panels(t: Theme) -> void:
	var border_px: int = Data.integer(UI_FILE, "panel.border_px")
	var pad: float = num("panel.padding_px")
	var hud_pad: float = num("panel.hud_padding_px")
	var bar_px: int = Data.integer(UI_FILE, "panel.accent_bar_px")
	t.set_stylebox(&"panel", &"PanelContainer", _box(color("panel"), color("border"), border_px, Vector2(pad, pad)))
	t.set_stylebox(&"panel", &"Panel", _box(color("panel"), color("border"), border_px, Vector2(pad, pad)))
	t.set_type_variation(HUD_PANEL, &"PanelContainer")
	# The light touch over the point cloud: a soft plate with a faint rusty edge and corner rivets.
	t.set_stylebox(&"panel", HUD_PANEL, UiGrungeArt.plate(color("panel_soft"), Color(color("border"), color("border").a * 0.5),
		Vector2(hud_pad, hud_pad), num("grunge.hud.rust_amount"), num("grunge.hud.edge_alpha"), num("grunge.hud.rivet_alpha")))
	t.set_type_variation(PLATE_PANEL, &"PanelContainer")
	var plate_pad: float = num("grunge.plate.frame_px") + hud_pad
	t.set_stylebox(&"panel", PLATE_PANEL, _box(color("panel"), Color(0, 0, 0, 0), 0, Vector2(plate_pad * 1.5, plate_pad)))
	t.set_type_variation(HAZARD_PANEL, &"PanelContainer")
	t.set_stylebox(&"panel", HAZARD_PANEL, UiGrungeArt.hazard_plate(color("panel"), color("border"), Vector2(pad, hud_pad)))
	t.set_type_variation(HAZARD_LIT_PANEL, &"PanelContainer")
	t.set_stylebox(&"panel", HAZARD_LIT_PANEL, UiGrungeArt.hazard_plate(color("slime_dark"), color("slime"), Vector2(pad, hud_pad * 1.5)))
	t.set_type_variation(BANNER_PANEL, &"PanelContainer")
	var banner := _box(color("panel"), color("border"), border_px, Vector2(pad, hud_pad * 1.5))
	banner.border_width_left = bar_px
	banner.border_color = color("accent")
	banner.content_margin_left = pad + bar_px
	t.set_stylebox(&"panel", BANNER_PANEL, banner)
	t.set_type_variation(DANGER_PANEL, &"PanelContainer")
	t.set_stylebox(&"panel", DANGER_PANEL, _box(color("panel"), color("danger"), border_px, Vector2(pad, pad)))
	t.set_stylebox(&"panel", &"TooltipPanel", _box(color("panel"), color("border"), border_px, Vector2(hud_pad, hud_pad)))
	t.set_color(&"font_color", &"TooltipLabel", color("text"))
	var sep := StyleBoxLine.new()
	sep.color = color("border")
	sep.thickness = border_px
	t.set_stylebox(&"separator", &"HSeparator", sep)


static func _button_styles(t: Theme, type: StringName, padding: Vector2, idle_border: Color,
		text_color: Color) -> void:
	var focus_px: int = Data.integer(UI_FILE, "panel.focus_border_px")
	var rust: float = num("grunge.buttons.rust_amount")
	# Rusty generated plates (UiGrungeArt); the accent button is the hazard-striped plate.
	var hazard: bool = type == ACCENT_BUTTON
	t.set_stylebox(&"normal", type, _plate(hazard, color("panel_hover") if hazard else color("panel"), idle_border, padding, rust))
	t.set_stylebox(&"hover", type, _plate(hazard, color("panel_pressed") if hazard else color("panel_hover"), color("border_bright"), padding, rust))
	t.set_stylebox(&"pressed", type, _plate(hazard, color("panel_pressed"), color("accent"), padding, rust))
	t.set_stylebox(&"hover_pressed", type, _plate(hazard, color("panel_pressed"), color("accent"), padding, rust))
	t.set_stylebox(&"disabled", type, UiGrungeArt.plate(color("panel_soft"), Color(idle_border, idle_border.a * 0.4), padding, rust, 0.5, 0.5))
	var focus := _box(Color(0, 0, 0, 0), color("accent"), focus_px, padding)
	focus.draw_center = false
	t.set_stylebox(&"focus", type, focus)
	t.set_color(&"font_color", type, text_color)
	t.set_color(&"font_hover_color", type, color("text_bright"))
	t.set_color(&"font_focus_color", type, color("accent"))
	t.set_color(&"font_pressed_color", type, color("accent"))
	t.set_color(&"font_hover_pressed_color", type, color("accent"))
	t.set_color(&"font_disabled_color", type, color("text_dim"))
	t.set_color(&"font_outline_color", type, color("outline"))


static func _plate(hazard: bool, face: Color, lip: Color, padding: Vector2, rust: float) -> StyleBox:
	return UiGrungeArt.hazard_plate(face, lip, padding) if hazard else UiGrungeArt.plate(face, lip, padding, rust)


static func _buttons(t: Theme) -> void:
	var pad := Data.floats(UI_FILE, "panel.button_padding_px")
	var padding := Vector2(pad[0], pad[1])
	_button_styles(t, &"Button", padding, color("border"), color("text"))
	t.set_font(&"font", &"Button", _header)
	t.set_font_size(&"font_size", &"Button", font_size("button"))
	t.set_type_variation(CARD_BUTTON, &"Button")
	var card_pad := Vector2(num("panel.padding_px") * 0.75, num("panel.padding_px") * 0.75)
	_button_styles(t, CARD_BUTTON, card_pad, color("border"), color("text"))
	t.set_font(&"font", CARD_BUTTON, _regular)
	t.set_font_size(&"font_size", CARD_BUTTON, font_size("card"))
	t.set_type_variation(ACCENT_BUTTON, &"Button")
	_button_styles(t, ACCENT_BUTTON, padding, color("accent"), color("accent"))
	t.set_font(&"font", ACCENT_BUTTON, _header)
	t.set_font_size(&"font_size", ACCENT_BUTTON, font_size("button"))
	# OptionButton and its pop-up list.
	_button_styles(t, &"OptionButton", padding, color("border"), color("text"))
	t.set_font_size(&"font_size", &"OptionButton", font_size("default"))
	t.set_icon(&"arrow", &"OptionButton", _arrow_icon(color("text")))
	t.set_stylebox(&"panel", &"PopupMenu", _box(color("panel"), color("border_bright"), Data.integer(UI_FILE, "panel.border_px"), Vector2(padding.y, padding.y)))
	t.set_stylebox(&"hover", &"PopupMenu", _box(color("panel_hover"), color("accent"), Data.integer(UI_FILE, "panel.border_px"), Vector2.ZERO))
	t.set_color(&"font_color", &"PopupMenu", color("text"))
	t.set_color(&"font_hover_color", &"PopupMenu", color("accent"))
	t.set_font_size(&"font_size", &"PopupMenu", font_size("default"))


static func _controls(t: Theme) -> void:
	var track_px: int = Data.integer(UI_FILE, "slider.track_px")
	var track := _box(Color(color("border"), color("border").a), Color(0, 0, 0, 0), 0, Vector2(0, track_px * 0.5))
	t.set_stylebox(&"slider", &"HSlider", track)
	var fill := _box(color("text"), Color(0, 0, 0, 0), 0, Vector2(0, track_px * 0.5))
	t.set_stylebox(&"grabber_area", &"HSlider", fill)
	var fill_hot := _box(color("accent"), Color(0, 0, 0, 0), 0, Vector2(0, track_px * 0.5))
	t.set_stylebox(&"grabber_area_highlight", &"HSlider", fill_hot)
	var grab: int = Data.integer(UI_FILE, "slider.grabber_px")
	t.set_icon(&"grabber", &"HSlider", _square_icon(grab, color("text_bright")))
	t.set_icon(&"grabber_highlight", &"HSlider", _square_icon(grab, color("accent")))
	var focus := _box(Color(0, 0, 0, 0), color("accent"), Data.integer(UI_FILE, "panel.border_px"), Vector2.ZERO)
	focus.draw_center = false
	t.set_stylebox(&"focus", &"HSlider", focus)
	# ProgressBar: dark track, text-colour fill, no number.
	t.set_stylebox(&"background", &"ProgressBar", _box(Color(color("panel_soft")), color("border"), Data.integer(UI_FILE, "panel.border_px"), Vector2.ZERO))
	t.set_stylebox(&"fill", &"ProgressBar", _box(color("text"), Color(0, 0, 0, 0), 0, Vector2.ZERO))
	t.set_color(&"font_color", &"ProgressBar", color("text_bright"))


static func _square_icon(px: int, fill: Color) -> ImageTexture:
	var image := Image.create_empty(px, px, false, Image.FORMAT_RGBA8)
	image.fill(fill)
	return ImageTexture.create_from_image(image)


## A small down-pointing triangle (the OptionButton arrow). Built once per theme build, not per frame.
static func _arrow_icon(fill: Color) -> ImageTexture:
	var image := Image.create_empty(ARROW_ICON_PX, ARROW_ICON_PX, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	var half: float = ARROW_ICON_PX * 0.5
	var rows: int = ARROW_ICON_PX >> 1
	for y: int in rows:
		var row: int = y + (ARROW_ICON_PX >> 2)
		var reach: float = half * (1.0 - float(y) / (ARROW_ICON_PX * 0.5))
		for x: int in ARROW_ICON_PX:
			if absf(x + 0.5 - half) <= reach:
				image.set_pixel(x, row, fill)
	return ImageTexture.create_from_image(image)
