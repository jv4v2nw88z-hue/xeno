extends Node
## Autoload "Settings": applies the player's settings (PauseSettings, user://settings.json) and
## keeps the ones that act all the time. At startup it loads the saved file and applies it, so the
## window, volumes, bindings and look hold from the first frame. Headless runs (the test suite)
## start from the defaults instead, so a test never depends on the player's own file.
##
## apply() sets: the audio buses, the sensor palette, the window mode, vsync, the frame cap, the 3D
## render scale, the UI scale, the input bindings (InputBindings) and the stick deadzone, the
## brightness pass (shaders/brightness.gdshader on a top canvas layer, drawn only when it isn't 1)
## and the FPS counter; then it emits Events.settings_applied for anything that reads `current`
## (PostFx film grain and screen effects, the camera mode, the death cam).
## When the window loses focus: with pause_on_focus_loss the pause menu opens (in a run), with
## mute_on_focus_loss the Master bus is muted until focus comes back.
## Tuning: data/settings.json.

const SETTINGS_FILE: String = "settings"
const HEADLESS_DISPLAY: String = "headless"
const BRIGHTNESS_SHADER: Shader = preload("res://shaders/brightness.gdshader")
const MASTER_BUS: String = "Master"
const FPS_FORMAT: String = "%d FPS"
const WINDOW_MODES: Dictionary[String, DisplayServer.WindowMode] = {
	"windowed": DisplayServer.WINDOW_MODE_WINDOWED,
	"fullscreen": DisplayServer.WINDOW_MODE_FULLSCREEN,
	"exclusive": DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN,
}

## The settings applied last (a copy; edit through apply()).
var current: Dictionary = {}
## True while focus loss has muted the Master bus.
var muted_for_focus: bool = false

var _brightness_layer: CanvasLayer
var _brightness_rect: ColorRect
var _brightness_material: ShaderMaterial
var _fps_layer: CanvasLayer
var _fps_label: Label
var _fps_left: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_overlays()
	if is_headless():
		apply(PauseSettings.defaults())
	else:
		apply(PauseSettings.load_from())


func is_headless() -> bool:
	return DisplayServer.get_name() == HEADLESS_DISPLAY


## Applies every setting in `settings` (a PauseSettings dictionary) and keeps a copy as `current`.
func apply(settings: Dictionary) -> void:
	current = PauseSettings.sanitize(settings)
	var volumes: Dictionary = current[PauseSettings.VOLUMES_KEY]
	for bus: String in PauseSettings.BUSES:
		PauseSettings.set_bus_volume(bus, float(volumes.get(bus, 1.0)))
	muted_for_focus = false
	SensorPalette.set_active(str(current[PauseSettings.PALETTE_KEY]))
	_apply_display()
	InputBindings.apply(current[PauseSettings.BINDINGS_KEY])
	for action: String in Data.texts(SETTINGS_FILE, "rebind.deadzone_actions"):
		if InputMap.has_action(action):
			InputMap.action_set_deadzone(action, num(PauseSettings.STICK_DEADZONE_KEY))
	_apply_overlays()
	Events.settings_applied.emit()


## A number setting from `current`.
func num(key: String) -> float:
	return float(current.get(key, PauseSettings.defaults()[key]))


func flag(key: String) -> bool:
	return bool(current.get(key, PauseSettings.defaults()[key]))


func text(key: String) -> String:
	return str(current.get(key, PauseSettings.defaults()[key]))


## Whether the brightness pass is drawn now.
func brightness_shown() -> bool:
	return _brightness_layer.visible


func fps_shown() -> bool:
	return _fps_layer.visible


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_FOCUS_OUT:
			on_focus_lost()
		NOTIFICATION_APPLICATION_FOCUS_IN:
			on_focus_gained()


## The window lost focus (tests call it directly).
func on_focus_lost() -> void:
	if current.is_empty():
		return
	if flag(PauseSettings.MUTE_ON_FOCUS_LOSS_KEY):
		var index: int = AudioServer.get_bus_index(MASTER_BUS)
		if index >= 0:
			AudioServer.set_bus_mute(index, true)
			muted_for_focus = true
	# Something else (an upgrade pick, a cutscene) already paused the game: leave it be.
	if flag(PauseSettings.PAUSE_ON_FOCUS_LOSS_KEY) and not get_tree().paused:
		var menu: Node = get_tree().get_first_node_in_group(Data.text(SETTINGS_FILE, "pause_menu_group"))
		if menu != null and menu.has_method(&"open"):
			menu.call(&"open")


func on_focus_gained() -> void:
	if muted_for_focus:
		muted_for_focus = false
		var volumes: Dictionary = current[PauseSettings.VOLUMES_KEY]
		PauseSettings.set_bus_volume(MASTER_BUS, float(volumes.get(MASTER_BUS, 1.0)))


func _process(delta: float) -> void:
	if not _fps_layer.visible:
		return
	_fps_left -= delta
	if _fps_left <= 0.0:
		_fps_left = Data.num(SETTINGS_FILE, "fps_label.refresh_s")
		_fps_label.text = FPS_FORMAT % roundi(Engine.get_frames_per_second())


func _apply_display() -> void:
	var root: Window = get_tree().root
	root.scaling_3d_scale = num(PauseSettings.RENDER_SCALE_KEY)
	root.content_scale_factor = num(PauseSettings.UI_SCALE_KEY)
	Engine.max_fps = int(current[PauseSettings.MAX_FPS_KEY])
	if is_headless():
		return
	var mode: DisplayServer.WindowMode = WINDOW_MODES.get(text(PauseSettings.WINDOW_MODE_KEY), DisplayServer.WINDOW_MODE_WINDOWED)
	if DisplayServer.window_get_mode() != mode:
		DisplayServer.window_set_mode(mode)
	var vsync: DisplayServer.VSyncMode = DisplayServer.VSYNC_ENABLED if flag(PauseSettings.VSYNC_KEY) else DisplayServer.VSYNC_DISABLED
	if DisplayServer.window_get_vsync_mode() != vsync:
		DisplayServer.window_set_vsync_mode(vsync)


func _apply_overlays() -> void:
	var brightness: float = num(PauseSettings.BRIGHTNESS_KEY)
	_brightness_material.set_shader_parameter(&"brightness", brightness)
	_brightness_layer.visible = not is_equal_approx(brightness, 1.0)
	_fps_layer.visible = flag(PauseSettings.SHOW_FPS_KEY)
	_fps_left = 0.0


func _build_overlays() -> void:
	_brightness_layer = CanvasLayer.new()
	_brightness_layer.name = "Brightness"
	_brightness_layer.layer = Data.integer(SETTINGS_FILE, "brightness_layer")
	add_child(_brightness_layer)
	_brightness_material = ShaderMaterial.new()
	_brightness_material.shader = BRIGHTNESS_SHADER
	_brightness_rect = ColorRect.new()
	_brightness_rect.name = "Pass"
	_brightness_rect.material = _brightness_material
	_brightness_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_brightness_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_brightness_layer.add_child(_brightness_rect)
	_brightness_layer.visible = false

	_fps_layer = CanvasLayer.new()
	_fps_layer.name = "Fps"
	_fps_layer.layer = Data.integer(SETTINGS_FILE, "fps_label.layer")
	add_child(_fps_layer)
	var margin: float = Data.num(SETTINGS_FILE, "fps_label.margin_px")
	_fps_label = Label.new()
	_fps_label.name = "Label"
	_fps_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fps_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_fps_label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_fps_label.offset_right = -margin
	_fps_label.offset_top = margin
	_fps_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_fps_label.theme_type_variation = UiTheme.DIM_LABEL
	_fps_label.text = FPS_FORMAT % 0
	_fps_layer.add_child(_fps_label)
	_fps_layer.visible = false
