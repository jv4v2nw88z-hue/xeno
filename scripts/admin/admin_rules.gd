class_name AdminRules
extends RefCounted
## The plain rules behind the admin menu (F8, docs/admin-menu.md): which sliders and switches
## exist, their ranges and game defaults (data/admin.json), and reading and writing the saved
## defaults file. No nodes, so the rules work (and are tested) without a scene.
##
## A slider id lives under data/admin.json "controls" (min, max, step, base); a switch id under
## "toggles". A base is a plain number or bool, or "file:key" pointing at the game's own data
## (Data.num / Data.flag), so the menu's "game default" follows the data files. Player values
## (health, ammo, battery) have no base here: the Admin autoload reads them off the character when
## a run starts.

const DATA_FILE: String = "admin"
const CONTROLS: String = "controls"
const TOGGLES: String = "toggles"
const SAVABLE_IDS: String = "savable.ids"
const BASE_SEPARATOR: String = ":"
const DOC_PREFIX: String = "_"
const KEY_VERSION: String = "version"
const KEY_VALUES: String = "values"
const RANGE_MIN: int = 0
const RANGE_MAX: int = 1
const RANGE_STEP: int = 2
## Two floats this close count as the same value (a slider snapped to its step).
const SAME_EPSILON: float = 0.0001


static func slider_ids() -> PackedStringArray:
	return _ids(CONTROLS)


static func toggle_ids() -> PackedStringArray:
	return _ids(TOGGLES)


static func is_slider(id: String) -> bool:
	return id in slider_ids()


static func is_toggle(id: String) -> bool:
	return id in toggle_ids()


static func savable_ids() -> PackedStringArray:
	return Data.texts(DATA_FILE, SAVABLE_IDS)


## [min, max, step] of a slider.
static func range_of(id: String) -> PackedFloat32Array:
	var key: String = "%s.%s." % [CONTROLS, id]
	return PackedFloat32Array([Data.num(DATA_FILE, key + "min"), Data.num(DATA_FILE, key + "max"),
		Data.num(DATA_FILE, key + "step")])


## True if the slider names its own game default (player values don't: they come off the character).
static func has_base(id: String) -> bool:
	if is_toggle(id):
		return true
	return Data.has_value(DATA_FILE, "%s.%s.base" % [CONTROLS, id])


## The game default of `id`: a float for a slider, a bool for a switch. NAN for a slider without one.
static func base_of(id: String) -> Variant:
	if is_toggle(id):
		var raw: Variant = Data.section(DATA_FILE, TOGGLES).get(id, false)
		if raw is String:
			var parts: PackedStringArray = (raw as String).split(BASE_SEPARATOR, true, 1)
			return Data.flag(parts[0], parts[1])
		return bool(raw)
	if not has_base(id):
		return NAN
	var base: Variant = (Data.section(DATA_FILE, CONTROLS).get(id, {}) as Dictionary).get("base")
	if base is String:
		var parts: PackedStringArray = (base as String).split(BASE_SEPARATOR, true, 1)
		return Data.num(parts[0], parts[1])
	return float(base)


## `value` held inside the slider's range and snapped to its step.
static func clamp_value(id: String, value: float) -> float:
	var r: PackedFloat32Array = range_of(id)
	var snapped_value: float = snappedf(value, r[RANGE_STEP]) if r[RANGE_STEP] > 0.0 else value
	return clampf(snapped_value, r[RANGE_MIN], r[RANGE_MAX])


static func same(a: Variant, b: Variant) -> bool:
	if a is bool or b is bool:
		return bool(a) == bool(b)
	if typeof(a) in [TYPE_FLOAT, TYPE_INT] and typeof(b) in [TYPE_FLOAT, TYPE_INT]:
		if is_nan(float(a)) or is_nan(float(b)):
			return is_nan(float(a)) and is_nan(float(b))
		return absf(float(a) - float(b)) < SAME_EPSILON
	return a == b


## Only the savable ids, each made valid: a slider value a clamped float, a switch a bool. Anything
## else (an unknown id, a wrong type, a hand-edited typo) is dropped, never applied.
static func sanitize(raw: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	var savable: PackedStringArray = savable_ids()
	for key: Variant in raw:
		var id: String = str(key)
		if not id in savable:
			continue
		var value: Variant = raw[key]
		if is_toggle(id) and value is bool:
			out[id] = value
		elif is_slider(id) and typeof(value) in [TYPE_FLOAT, TYPE_INT] and not is_nan(float(value)):
			out[id] = clamp_value(id, float(value))
	return out


## The values that differ from their bases (what SAVE AS DEFAULT writes).
static func changed(values: Dictionary, bases: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for id: String in savable_ids():
		if values.has(id) and not same(values[id], bases.get(id)):
			out[id] = values[id]
	return out


static func encode(values: Dictionary) -> String:
	return JSON.stringify({KEY_VERSION: Data.integer(DATA_FILE, "defaults_version"),
		KEY_VALUES: sanitize(values)}, "\t")


## The saved values in `text`, sanitised; empty for a broken or older file.
static func decode(text: String) -> Dictionary:
	# JSON.new().parse() reports a broken file quietly (parse_string prints an error).
	var json := JSON.new()
	if json.parse(text) != OK or not json.data is Dictionary:
		return {}
	var file: Dictionary = json.data
	if int(file.get(KEY_VERSION, -1)) != Data.integer(DATA_FILE, "defaults_version"):
		return {}
	var raw: Variant = file.get(KEY_VALUES, {})
	return sanitize(raw) if raw is Dictionary else {}


static func read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	return decode(FileAccess.get_file_as_string(path))


static func write(path: String, values: Dictionary) -> bool:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(encode(values))
	file.close()
	return true


static func erase(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)


static func _ids(section: String) -> PackedStringArray:
	var ids: PackedStringArray = PackedStringArray()
	for key: Variant in Data.section(DATA_FILE, section):
		if not str(key).begins_with(DOC_PREFIX):
			ids.append(str(key))
	return ids
