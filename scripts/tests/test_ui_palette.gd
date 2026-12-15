extends XenoTestScene
## Test: the colour palette as a player setting (docs/08-art-audio.md, "Readability"). The pause
## menu's COLOURS row lists every palette in data/view.json. Picking one applies at once: the point
## cloud, the sweep wedge, the focus beam, the sensor HUD and the floor grid
## (assets/materials/sensor_grid.tres) take its colours, and Events.palette_changed fires once.
## Closing the menu saves it with the other settings; loading the file applies it again.
## Play (F6): Esc, then COLOURS: pick RED-GREEN and watch the floor grid turn blue.

const SETTINGS_PATH: String = "user://test_ui_palette_settings.json"
const SETTLE_FRAMES: int = 10
const PICK: String = "red_green"
const COLOR_TOLERANCE: float = 0.01

@onready var _player: Player = $Player
@onready var _cloud: PointCloud = $PointCloud
@onready var _camera: TopDownCamera = $Camera
@onready var _grid: MeshInstance3D = $Grid

var _changes: PackedStringArray = PackedStringArray()


func setup() -> void:
	_player.sweep.enabled = false
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS_PATH))
	_player.pause_menu.settings_path = SETTINGS_PATH
	_player.pause_menu.reload_settings()
	Events.palette_changed.connect(_on_palette_changed)


func run_checks() -> void:
	await wait_physics_frames(SETTLE_FRAMES)
	var menu: PauseMenu = _player.pause_menu
	var default_palette: String = SensorPalette.data_default()
	check(SensorPalette.active() == default_palette, "with no saved choice the palette is view.json's (%s)" % default_palette)
	check(menu.palette_option != null and menu.palette_option.item_count == SensorPalette.names().size(),
		"the menu lists every palette (%d)" % SensorPalette.names().size())
	check(menu.palette_option.get_item_text(SensorPalette.names().find(PICK)) == "RED-GREEN", "palette names read RED-GREEN, BLUE-YELLOW")
	var grid_mat := _grid.mesh.surface_get_material(0) as ShaderMaterial
	check(grid_mat == SensorPalette.grid_material(), "the floor grid uses the shared grid material")
	_check_colors(default_palette, "before the pick")
	check(PauseSettings.defaults()[PauseSettings.PALETTE_KEY] == default_palette, "the default setting is view.json's palette")

	# Pick red-green in the menu.
	menu.open()
	menu.choose_palette(PICK)
	check(SensorPalette.active() == PICK, "picking RED-GREEN makes it active")
	check(_changes == PackedStringArray([PICK]), "Events.palette_changed fires once (%s)" % ", ".join(_changes))
	await get_tree().process_frame
	_check_colors(PICK, "at once")
	check(not _same(grid_mat.get_shader_parameter(&"line_color"), SensorPalette.color_in(default_palette, "grid_line_color")),
		"the grid colour really changed")

	# A material made after the pick starts in it.
	var fresh: ShaderMaterial = PointCloud.make_material(false)
	check(_same(fresh.get_shader_parameter(&"enemy_color"), SensorPalette.color_in(PICK, "enemy_color")), "a new point material starts in the picked palette")

	# Saved on close, applied on load.
	menu.close()
	var saved: Dictionary = PauseSettings.load_from(SETTINGS_PATH)
	check(saved[PauseSettings.PALETTE_KEY] == PICK, "closing saves the palette (%s)" % str(saved[PauseSettings.PALETTE_KEY]))
	SensorPalette.set_active(default_palette)
	menu.reload_settings()
	check(SensorPalette.active() == PICK and menu.palette_option.selected == SensorPalette.names().find(PICK),
		"loading the file applies the palette and selects it in the menu")

	# A saved name that is no palette (an old or hand-edited file) falls back to the default.
	var file := FileAccess.open(SETTINGS_PATH, FileAccess.WRITE)
	file.store_string(JSON.stringify({PauseSettings.PALETTE_KEY: "no_such_palette"}))
	file.close()
	check(PauseSettings.load_from(SETTINGS_PATH)[PauseSettings.PALETTE_KEY] == default_palette, "an unknown saved palette loads as the default")

	# Clean up: back to the data default, no file left behind.
	SensorPalette.clear_choice()
	check(SensorPalette.active() == default_palette, "clear_choice() goes back to view.json's palette")
	_check_colors(default_palette, "after clean-up")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS_PATH))


## Everything that shows a palette colour shows `palette`'s.
func _check_colors(palette: String, when: String) -> void:
	var cloud_mat := _cloud.material_override as ShaderMaterial
	check(cloud_mat != null and _same(cloud_mat.get_shader_parameter(&"enemy_color"), SensorPalette.color_in(palette, "enemy_color"))
		and _same(cloud_mat.get_shader_parameter(&"wall_color_far"), SensorPalette.color_in(palette, "wall_color_far")),
		"%s: the point cloud is in %s" % [when, palette])
	var wedge := _player.sweep.find_child("SweepWedge", true, false) as MeshInstance3D
	check(wedge != null and _same((wedge.material_override as ShaderMaterial).get_shader_parameter(&"sweep_color"), SensorPalette.color_in(palette, "sweep_color")),
		"%s: the sweep wedge is in %s" % [when, palette])
	var cone := _player.get_node("FocusBeam").find_child("BeamCone", true, false) as MeshInstance3D
	check(cone != null and _same((cone.material_override as ShaderMaterial).get_shader_parameter(&"beam_color"), SensorPalette.color_in(palette, "focus_beam_color")),
		"%s: the focus beam is in %s" % [when, palette])
	var hud: SensorHud = _camera.sensor_hud
	check(hud != null and _same(hud.drawn_color("enemy_color"), SensorPalette.color_in(palette, "enemy_color"))
		and _same(hud.drawn_color("beacon_color"), SensorPalette.color_in(palette, "beacon_color")),
		"%s: the sensor HUD is in %s" % [when, palette])
	var grid := SensorPalette.grid_material()
	check(_same(grid.get_shader_parameter(&"line_color"), SensorPalette.color_in(palette, "grid_line_color"))
		and _same(grid.get_shader_parameter(&"major_line_color"), SensorPalette.color_in(palette, "grid_major_line_color")),
		"%s: the floor grid is in %s" % [when, palette])


func _same(value: Variant, expected: Color) -> bool:
	if not value is Color:
		return false
	var c: Color = value
	return absf(c.r - expected.r) < COLOR_TOLERANCE and absf(c.g - expected.g) < COLOR_TOLERANCE \
		and absf(c.b - expected.b) < COLOR_TOLERANCE and absf(c.a - expected.a) < COLOR_TOLERANCE


func _on_palette_changed(palette: String) -> void:
	_changes.append(palette)
