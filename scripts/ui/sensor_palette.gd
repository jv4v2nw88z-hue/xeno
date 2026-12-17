class_name SensorPalette
extends RefCounted
## Sensor-view colours, with colour-blind palettes (docs/08-art-audio.md, "Readability").
##
## data/view.json "palette" names the active palette. "default" uses the top-level colour keys
## (wall_color_near, enemy_color, ...), which other systems also read. Any other palette is an
## object under "palettes" that overrides some of those keys; a key it leaves out falls back to the
## top-level value. Colour is never the only cue: points also differ by shape and enemies blink
## (point_common.gdshaderinc, SensorHud).
##
## The player can pick a palette in the pause menu (PauseSettings "palette"); set_active() then
## overrides view.json "palette" for the session and recolours what is already on screen: every
## material registered with follow() (point clouds, the sweep wedge, the focus beam cone) and the
## floor grid (assets/materials/sensor_grid.tres, view.json grid_*_color), then emits
## Events.palette_changed so anything that caches a colour (SensorHud) reads it again.

const VIEW_FILE: String = "view"
const DEFAULT_PALETTE: String = "default"
const PALETTE_KEY: String = "palette"
const PALETTES_KEY: String = "palettes"
const GRID_MATERIAL_PATH: String = "res://assets/materials/sensor_grid.tres"
## sensor_grid.gdshader uniform -> data/view.json colour key.
const GRID_UNIFORMS: Dictionary[String, String] = {"line_color": "grid_line_color", "major_line_color": "grid_major_line_color"}
## sensor_grid.gdshader switch for its lines; data/view.json floor_grid_visible.
const GRID_LINES_UNIFORM: StringName = &"lines_visible"
const GRID_VISIBLE_KEY: String = "floor_grid_visible"

## The player's pick (pause menu). Empty: data/view.json "palette".
static var _chosen: String = ""
## Materials that follow the active palette: {"material": WeakRef, "uniforms": {uniform: key}}.
static var _followers: Array[Dictionary] = []
## Held so the shared grid material stays loaded (and coloured) between scenes.
static var _grid: ShaderMaterial


## The active palette's name: the player's pick, else data/view.json "palette".
static func active() -> String:
	if not _chosen.is_empty():
		return _chosen
	return Data.text(VIEW_FILE, PALETTE_KEY)


## The palette data/view.json names, whatever the player picked.
static func data_default() -> String:
	return Data.text(VIEW_FILE, PALETTE_KEY)


## Makes `palette` the active one and recolours everything that follows it (see the top of this
## file). An unknown name is reported and ignored. Returns false if it was ignored.
static func set_active(palette: String) -> bool:
	if not names().has(palette):
		push_warning("SensorPalette: no palette named %s" % palette)
		return false
	var changed: bool = palette != active()
	_chosen = palette
	apply_grid()
	_refresh_followers()
	if changed:
		# The menus and HUD take the palette's hues too (data/ui.json palettes).
		UiTheme.refresh()
		Events.palette_changed.emit(palette)
	return true


## Back to data/view.json "palette" (tests).
static func clear_choice() -> void:
	set_active(data_default())
	_chosen = ""


## `material` takes its colours from the active palette now and whenever it changes. `uniforms`
## maps each shader colour uniform to its data/view.json colour key. Held weakly: a freed material
## just drops out.
static func follow(material: ShaderMaterial, uniforms: Dictionary) -> void:
	_followers.append({"material": weakref(material), "uniforms": uniforms})
	_color_material(material, uniforms)


## Colours the shared floor grid material in the active palette, and turns its lines on or off
## (data/view.json floor_grid_visible).
static func apply_grid() -> void:
	if _grid == null:
		_grid = load(GRID_MATERIAL_PATH) as ShaderMaterial
		if _grid == null:
			push_error("SensorPalette: can't load %s" % GRID_MATERIAL_PATH)
			return
	_color_material(_grid, GRID_UNIFORMS)
	_grid.set_shader_parameter(GRID_LINES_UNIFORM, Data.flag(VIEW_FILE, GRID_VISIBLE_KEY))


## The shared floor grid material, coloured in the active palette.
static func grid_material() -> ShaderMaterial:
	apply_grid()
	return _grid


static func _refresh_followers() -> void:
	for i: int in range(_followers.size() - 1, -1, -1):
		var mat := (_followers[i]["material"] as WeakRef).get_ref() as ShaderMaterial
		if mat == null:
			_followers.remove_at(i)
		else:
			_color_material(mat, _followers[i]["uniforms"])


static func _color_material(material: ShaderMaterial, uniforms: Dictionary) -> void:
	for uniform: Variant in uniforms:
		material.set_shader_parameter(StringName(uniform), color(str(uniforms[uniform])))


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
