class_name EndScreenKit
extends RefCounted
## Shared building blocks of the end-of-floor and end-of-run screens (UpgradePickScreen,
## ActClearedScreen, EndingScreen, RunSummary): a full-screen root with the UiTheme backdrop and a
## centred bracketed panel, theme-sized labels, and the fade-in. Layout and timings: data/screens.json.
## Everything takes its colours from theme variations, so the sensor palettes recolour it by itself.

const DATA_FILE: String = "screens"
const PANEL_META: StringName = &"end_screen_panel"
const COLUMN_META: StringName = &"end_screen_column"


## A Control that fills the screen: the dim backdrop with scan lines, and a bracketed panel in
## `variation` (`width_px` wide) centred over it. Returns the root; panel_of() / column_of() give
## the panel and its column (a VBoxContainer, `row_gap_px` between rows).

static func full_screen(root_name: String, variation: StringName, width_px: float, row_gap_px: int) -> Control:
	var root := Control.new()
	root.name = root_name
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(UiTheme.backdrop())
	var center := CenterContainer.new()
	center.name = "Center"
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(center)
	var panel: PanelContainer = UiTheme.panel(variation)
	panel.name = "Panel"
	panel.custom_minimum_size = Vector2(width_px, 0.0)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(panel)
	var column := column_box(row_gap_px)
	column.name = "Column"
	panel.add_child(column)
	root.set_meta(PANEL_META, panel)
	root.set_meta(COLUMN_META, column)
	return root


static func panel_of(root: Control) -> PanelContainer:
	return root.get_meta(PANEL_META) as PanelContainer


static func column_of(root: Control) -> VBoxContainer:
	return root.get_meta(COLUMN_META) as VBoxContainer


## A VBoxContainer that ignores the mouse, `gap_px` between rows.
static func column_box(gap_px: int) -> VBoxContainer:
	var out := VBoxContainer.new()
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	out.add_theme_constant_override(&"separation", gap_px)
	return out


## A centred, word-wrapping label in theme variation `variation`.
static func text_label(text: String, variation: StringName, wrap: bool = true) -> Label:
	var out: Label = UiTheme.label(text, variation)
	out.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if wrap:
		out.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return out


## Makes `label` (a colour variation such as DangerLabel or AccentLabel) as big as a title or a
## header: the size and font only, so its colour still follows the palette. `size_key`: a
## data/ui.json font_sizes key; `title_font`: the spaced title font, else the bold one.
static func enlarge(label: Label, size_key: String, title_font: bool) -> void:
	label.add_theme_font_size_override(&"font_size", UiTheme.font_size(size_key))
	label.add_theme_font_override(&"font", UiTheme.title_font() if title_font else UiTheme.font(true))


## An empty strip `height_px` tall (a blank line between groups of rows).
static func spacer(height_px: float) -> Control:
	var out := Control.new()
	out.custom_minimum_size = Vector2(0.0, height_px)
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return out


## Fades `item` in from transparent over data/screens.json fade_in_s (a tween bound to `item`, so it
## runs while the tree is paused if `item` does).
static func fade_in(item: CanvasItem) -> void:
	var seconds: float = Data.num(DATA_FILE, "fade_in_s")
	if seconds <= 0.0:
		item.modulate.a = 1.0
		return
	item.modulate.a = 0.0
	var tween: Tween = item.create_tween()
	tween.tween_property(item, ^"modulate:a", 1.0, seconds)


static func num(path: String) -> float:
	return Data.num(DATA_FILE, path)


static func integer(path: String) -> int:
	return Data.integer(DATA_FILE, path)


static func size2(path: String) -> Vector2:
	var pair: PackedFloat32Array = Data.floats(DATA_FILE, path)
	return Vector2(pair[0], pair[1])
