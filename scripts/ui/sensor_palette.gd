class_name SensorPalette
extends RefCounted
## Sensor-view colours, with colour-blind palettes (docs/08-art-audio.md, "Readability").
##
## data/view.json "palette" names the active palette. "default" uses the top-level colour keys
## (wall_color_near, enemy_color, ...), which other systems also read. Any other palette is an
## object under "palettes" that overrides some of those keys; a key it leaves out falls back to the
## top-level value. Colour is never the only cue: points also differ by shape and enemies blink
## (point_common.gdshaderinc, SensorHud).

const VIEW_FILE: String = "view"
const DEFAULT_PALETTE: String = "default"
const PALETTE_KEY: String = "palette"
const PALETTES_KEY: String = "palettes"


## The active palette's name.
static func active() -> String:
	return Data.text(VIEW_FILE, PALETTE_KEY)


## Names of every palette in data/view.json, "default" first.
static func names() -> PackedStringArray:
	var out := PackedStringArray([DEFAULT_PALETTE])
	for name: Variant in Data.section(VIEW_FILE, PALETTES_KEY).keys():
		# Keys starting with "_" are notes (_doc), not palettes.
		if str(name) != DEFAULT_PALETTE and not str(name).begins_with("_"):
			out.append(str(name))
	return out


## Colour `key` (a top-level data/view.json colour key) in the active palette.
static func color(key: String) -> Color:
	return color_in(active(), key)


## Colour `key` in palette `palette`.
static func color_in(palette: String, key: String) -> Color:
	if palette != DEFAULT_PALETTE:
		var path: String = "%s.%s.%s" % [PALETTES_KEY, palette, key]
		if Data.has_value(VIEW_FILE, path):
			return Data.color(VIEW_FILE, path)
	return Data.color(VIEW_FILE, key)
