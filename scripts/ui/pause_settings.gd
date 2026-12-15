class_name PauseSettings
extends RefCounted
## The player's settings, kept in user://settings.json: a volume (0..1, linear) per audio bus and
## the screen-shake strength (0..1) and the sensor colour palette (a SensorPalette name). The pause
## menu edits them; apply() sets the buses and the palette; Agent 1's camera reads
## "shake_strength" from the same file (docs/contracts.md).
## File shape: {"volumes": {"Master": 1.0, "Music": 0.8, ...}, "shake_strength": 1.0, "palette": "default"}
## Defaults: data/audio.json settings_default_volume, data/feedback.json default_shake_strength,
## data/view.json palette.

const DEFAULT_PATH: String = "user://settings.json"
const BUSES: PackedStringArray = ["Master", "Music", "SFX", "Enemies", "Ambience"]
const VOLUMES_KEY: String = "volumes"
const SHAKE_KEY: String = "shake_strength"
const PALETTE_KEY: String = "palette"
const AUDIO_FILE: String = "audio"
const FEEDBACK_FILE: String = "feedback"
## At or below this linear volume a bus is muted (linear_to_db would give -inf).
const MUTE_VOLUME: float = 0.001


static func defaults() -> Dictionary:
	var volumes: Dictionary = {}
	for bus: String in BUSES:
		volumes[bus] = Data.num(AUDIO_FILE, "settings_default_volume")
	return {VOLUMES_KEY: volumes, SHAKE_KEY: Data.num(FEEDBACK_FILE, "default_shake_strength"),
		PALETTE_KEY: SensorPalette.data_default()}


## The settings in `path`, with defaults for anything missing or malformed.
static func load_from(path: String = DEFAULT_PATH) -> Dictionary:
	var settings: Dictionary = defaults()
	if not FileAccess.file_exists(path):
		return settings
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary:
		push_warning("PauseSettings: %s is not a JSON object; using defaults" % path)
		return settings
	var data := parsed as Dictionary
	var saved: Variant = data.get(VOLUMES_KEY)
	if saved is Dictionary:
		for bus: String in BUSES:
			var value: Variant = (saved as Dictionary).get(bus)
			if value is float or value is int:
				settings[VOLUMES_KEY][bus] = clampf(float(value), 0.0, 1.0)
	var shake: Variant = data.get(SHAKE_KEY)
	if shake is float or shake is int:
		settings[SHAKE_KEY] = clampf(float(shake), 0.0, 1.0)
	var palette: Variant = data.get(PALETTE_KEY)
	if palette is String and SensorPalette.names().has(palette):
		settings[PALETTE_KEY] = palette
	return settings


## Writes `settings` to `path`. Returns false (and reports why) if it can't.
static func save_to(settings: Dictionary, path: String = DEFAULT_PATH) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("PauseSettings: can't write %s (%s)" % [path, error_string(FileAccess.get_open_error())])
		return false
	file.store_string(JSON.stringify(settings, "  "))
	return true


## Sets every bus's volume and the sensor palette from `settings`.
static func apply(settings: Dictionary) -> void:
	var volumes: Dictionary = settings.get(VOLUMES_KEY, {})
	for bus: String in BUSES:
		set_bus_volume(bus, float(volumes.get(bus, 1.0)))
	SensorPalette.set_active(str(settings.get(PALETTE_KEY, SensorPalette.data_default())))


static func set_bus_volume(bus: String, volume: float) -> void:
	var index: int = AudioServer.get_bus_index(bus)
	if index < 0:
		push_warning("PauseSettings: no audio bus named %s" % bus)
		return
	AudioServer.set_bus_mute(index, volume <= MUTE_VOLUME)
	AudioServer.set_bus_volume_db(index, linear_to_db(maxf(volume, MUTE_VOLUME)))


## Loads `path` and applies it: call once at startup (Agent 5's boot) so saved volumes hold
## everywhere, not only after a player spawns.
static func apply_saved(path: String = DEFAULT_PATH) -> void:
	apply(load_from(path))
