class_name PauseSettings
extends RefCounted
## The player's settings, kept in user://settings.json, and what each may hold. The settings menu
## (SettingsPanel, on the title screen and in the pause menu) edits them; apply() hands them to the
## Settings autoload, which applies them (audio buses, palette, display, input bindings, look).
## The camera reads "shake_strength" and "camera_mode" from the same file (docs/contracts.md).
##
## Keys (a missing or malformed one loads as its default):
## - volumes: {bus: 0..1 linear} for BUSES. Default data/audio.json settings_default_volume.
## - shake_strength: 0..1. Default data/feedback.json default_shake_strength.
## - palette: a SensorPalette name. Default data/view.json palette.
## - camera_mode: "adaptive" or "fixed". Default data/view.json camera_mode.
## - camera_zoom: the CAMERA ZOOM slider, 1 = as built, above 1 = closer (TopDownCamera divides its
##   distance by it). Default and safe ends: data/settings.json defaults and ranges.
## - death_cam: bool. Default data/view.json death_cam_enabled.
## - window_mode ("windowed", "fullscreen", "exclusive"), vsync, max_fps (one of
##   data/settings.json fps_caps, 0 = no cap), render_scale, brightness, ui_scale, crosshair_opacity,
##   show_fps, film_grain, screen_effects, pause_on_focus_loss, mute_on_focus_loss, stick_deadzone.
##   Defaults and slider ranges: data/settings.json defaults and ranges.
## - bindings: rebinding overrides (InputBindings), {action: {"kb": code, "pad": code}}.

const DEFAULT_PATH: String = "user://settings.json"
const BUSES: PackedStringArray = ["Master", "Music", "SFX", "Enemies", "Ambience"]
const VOLUMES_KEY: String = "volumes"
const SHAKE_KEY: String = "shake_strength"
const PALETTE_KEY: String = "palette"
const CAMERA_MODE_KEY: String = "camera_mode"
const DEATH_CAM_KEY: String = "death_cam"
const CAMERA_ZOOM_KEY: String = "camera_zoom"
const WINDOW_MODE_KEY: String = "window_mode"
const VSYNC_KEY: String = "vsync"
const MAX_FPS_KEY: String = "max_fps"
const RENDER_SCALE_KEY: String = "render_scale"
const BRIGHTNESS_KEY: String = "brightness"
const UI_SCALE_KEY: String = "ui_scale"
const CROSSHAIR_OPACITY_KEY: String = "crosshair_opacity"
const SHOW_FPS_KEY: String = "show_fps"
const FILM_GRAIN_KEY: String = "film_grain"
const SCREEN_EFFECTS_KEY: String = "screen_effects"
const PAUSE_ON_FOCUS_LOSS_KEY: String = "pause_on_focus_loss"
const MUTE_ON_FOCUS_LOSS_KEY: String = "mute_on_focus_loss"
const STICK_DEADZONE_KEY: String = "stick_deadzone"
const BINDINGS_KEY: String = "bindings"
## Slider settings with their ends in data/settings.json ranges.
const RANGED_KEYS: PackedStringArray = ["render_scale", "brightness", "ui_scale", "crosshair_opacity",
	"film_grain", "screen_effects", "stick_deadzone", "camera_zoom"]
const BOOL_KEYS: PackedStringArray = ["death_cam", "vsync", "show_fps", "pause_on_focus_loss",
	"mute_on_focus_loss"]
## Settings whose value is one of a data/settings.json list.
const CHOICE_LISTS: Dictionary[String, String] = {"window_mode": "window_modes", "camera_mode": "camera_modes"}
const AUDIO_FILE: String = "audio"
const FEEDBACK_FILE: String = "feedback"
const VIEW_FILE: String = "view"
const SETTINGS_FILE: String = "settings"
## At or below this linear volume a bus is muted (linear_to_db would give -inf).
const MUTE_VOLUME: float = 0.001
const RANGE_MIN: int = 0
const RANGE_MAX: int = 1
const RANGE_STEP: int = 2


static func defaults() -> Dictionary:
	var volumes: Dictionary = {}
	for bus: String in BUSES:
		volumes[bus] = Data.num(AUDIO_FILE, "settings_default_volume")
	var settings: Dictionary = {VOLUMES_KEY: volumes, SHAKE_KEY: Data.num(FEEDBACK_FILE, "default_shake_strength"),
		PALETTE_KEY: SensorPalette.data_default(),
		CAMERA_MODE_KEY: Data.text(VIEW_FILE, "camera_mode"),
		DEATH_CAM_KEY: Data.flag(VIEW_FILE, "death_cam_enabled"),
		WINDOW_MODE_KEY: Data.text(SETTINGS_FILE, "defaults.window_mode"),
		MAX_FPS_KEY: Data.integer(SETTINGS_FILE, "defaults.max_fps"),
		BINDINGS_KEY: {}}
	for key: String in RANGED_KEYS:
		settings[key] = Data.num(SETTINGS_FILE, "defaults." + key)
	for key: String in BOOL_KEYS:
		if not settings.has(key):
			settings[key] = Data.flag(SETTINGS_FILE, "defaults." + key)
	return settings


## [min, max, step] of a slider setting (data/settings.json ranges).
static func range_of(key: String) -> PackedFloat32Array:
	return Data.floats(SETTINGS_FILE, "ranges." + key)


## The allowed values of a choice setting ("window_mode", "camera_mode").
static func choices(key: String) -> PackedStringArray:
	return Data.texts(SETTINGS_FILE, CHOICE_LISTS[key])


## The allowed frame caps (0 = no cap).
static func fps_caps() -> PackedInt32Array:
	var caps := PackedInt32Array()
	for cap: Variant in Data.list(SETTINGS_FILE, "fps_caps"):
		caps.append(int(cap))
	return caps


## The settings in `path`, with defaults for anything missing or malformed.
static func load_from(path: String = DEFAULT_PATH) -> Dictionary:
	if not FileAccess.file_exists(path):
		return defaults()
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary:
		push_warning("PauseSettings: %s is not a JSON object; using defaults" % path)
		return defaults()
	return sanitize(parsed as Dictionary)


## `data` (a parsed file) with every bad or missing value replaced by its default.
static func sanitize(data: Dictionary) -> Dictionary:
	var settings: Dictionary = defaults()
	var saved: Variant = data.get(VOLUMES_KEY)
	if saved is Dictionary:
		for bus: String in BUSES:
			var value: Variant = (saved as Dictionary).get(bus)
			if _is_number(value):
				settings[VOLUMES_KEY][bus] = clampf(float(value), 0.0, 1.0)
	var shake: Variant = data.get(SHAKE_KEY)
	if _is_number(shake):
		settings[SHAKE_KEY] = clampf(float(shake), 0.0, 1.0)
	var palette: Variant = data.get(PALETTE_KEY)
	if palette is String and SensorPalette.names().has(palette):
		settings[PALETTE_KEY] = palette
	for key: String in CHOICE_LISTS:
		var choice: Variant = data.get(key)
		if choice is String and choices(key).has(choice):
			settings[key] = choice
	for key: String in BOOL_KEYS:
		if data.get(key) is bool:
			settings[key] = data[key]
	for key: String in RANGED_KEYS:
		var number: Variant = data.get(key)
		if _is_number(number):
			var ends: PackedFloat32Array = range_of(key)
			settings[key] = clampf(float(number), ends[RANGE_MIN], ends[RANGE_MAX])
	var fps: Variant = data.get(MAX_FPS_KEY)
	if _is_number(fps) and fps_caps().has(int(fps)):
		settings[MAX_FPS_KEY] = int(fps)
	settings[BINDINGS_KEY] = InputBindings.sanitize(data.get(BINDINGS_KEY))
	return settings


## Writes `settings` to `path`. Returns false (and reports why) if it can't.
static func save_to(settings: Dictionary, path: String = DEFAULT_PATH) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("PauseSettings: can't write %s (%s)" % [path, error_string(FileAccess.get_open_error())])
		return false
	file.store_string(JSON.stringify(settings, "  "))
	return true


## Applies every setting (the Settings autoload does the work).
static func apply(settings: Dictionary) -> void:
	Settings.apply(settings)


static func set_bus_volume(bus: String, volume: float) -> void:
	var index: int = AudioServer.get_bus_index(bus)
	if index < 0:
		push_warning("PauseSettings: no audio bus named %s" % bus)
		return
	AudioServer.set_bus_mute(index, volume <= MUTE_VOLUME)
	AudioServer.set_bus_volume_db(index, linear_to_db(maxf(volume, MUTE_VOLUME)))


## Loads `path` and applies it.
static func apply_saved(path: String = DEFAULT_PATH) -> void:
	apply(load_from(path))


static func _is_number(value: Variant) -> bool:
	return value is float or value is int
