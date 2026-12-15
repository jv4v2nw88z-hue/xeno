extends Node
## Autoload "Data". Loads tuning values from res://data/*.json on first use.
##
## Read values with the typed getters. Nested keys use dots:
##   Data.num("pulse", "range_m")
##   Data.num("characters", "warden_7.move_speed_mps")
## A missing file or key is reported with push_error, never silently defaulted.

const DATA_DIR: String = "res://data/"
const PRIVATE_KEY_PREFIX: String = "_"

var _cache: Dictionary = {}


## Forget every loaded file so the next read picks up edits on disk.
func reload() -> void:
	_cache.clear()


## The top-level keys of data/<file>.json, without the "_doc"/"_placeholder" style keys that start
## with "_". For files with one section per entry, such as characters.
func entries(file: String) -> PackedStringArray:
	var out := PackedStringArray()
	for key: Variant in _load_file(file).keys():
		var name := String(key)
		if not name.begins_with(PRIVATE_KEY_PREFIX):
			out.append(name)
	return out


func has_value(file: String, path: String) -> bool:
	return _find(file, path, false) != null


func num(file: String, path: String) -> float:
	var value: Variant = _find(file, path, true)
	if value is float or value is int:
		return float(value)
	_type_error(file, path, "a number", value)
	return 0.0


func integer(file: String, path: String) -> int:
	return roundi(num(file, path))


func flag(file: String, path: String) -> bool:
	var value: Variant = _find(file, path, true)
	if value is bool:
		return value
	_type_error(file, path, "true or false", value)
	return false


func text(file: String, path: String) -> String:
	var value: Variant = _find(file, path, true)
	if value is String:
		return value
	_type_error(file, path, "a string", value)
	return ""


func color(file: String, path: String) -> Color:
	var html: String = text(file, path)
	if Color.html_is_valid(html):
		return Color.html(html)
	push_error("Data: data/%s.json '%s' is not a colour: '%s'" % [file, path, html])
	return Color.MAGENTA


func floats(file: String, path: String) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var value: Variant = _find(file, path, true)
	if value is Array:
		for item: Variant in value:
			out.append(float(item))
	else:
		_type_error(file, path, "an array of numbers", value)
	return out


## An array of strings, e.g. data/endings.json "order".
func texts(file: String, path: String) -> PackedStringArray:
	var out := PackedStringArray()
	var value: Variant = _find(file, path, true)
	if value is Array:
		for item: Variant in value:
			out.append(str(item))
	else:
		_type_error(file, path, "an array of strings", value)
	return out


## Any JSON array (strings, objects, mixed), as is.
func list(file: String, path: String) -> Array:
	var value: Variant = _find(file, path, true)
	if value is Array:
		return value
	_type_error(file, path, "an array", value)
	return []


func section(file: String, path: String) -> Dictionary:
	var value: Variant = _find(file, path, true)
	if value is Dictionary:
		return value
	_type_error(file, path, "an object", value)
	return {}


func _load_file(file: String) -> Dictionary:
	if _cache.has(file):
		return _cache[file]
	var full_path: String = DATA_DIR + file + ".json"
	var parsed: Dictionary = {}
	if not FileAccess.file_exists(full_path):
		push_error("Data: missing file %s" % full_path)
	else:
		var json := JSON.new()
		var err: Error = json.parse(FileAccess.get_file_as_string(full_path))
		if err != OK:
			push_error("Data: %s line %d: %s" % [full_path, json.get_error_line(), json.get_error_message()])
		elif not json.data is Dictionary:
			push_error("Data: %s must hold a JSON object at the top level" % full_path)
		else:
			parsed = json.data
	_cache[file] = parsed
	return parsed


func _find(file: String, path: String, required: bool) -> Variant:
	var node: Variant = _load_file(file)
	for part: String in path.split("."):
		if node is Dictionary and (node as Dictionary).has(part):
			node = (node as Dictionary)[part]
		else:
			if required:
				push_error("Data: no key '%s' in data/%s.json" % [path, file])
			return null
	return node


func _type_error(file: String, path: String, expected: String, got: Variant) -> void:
	if got != null:
		push_error("Data: data/%s.json '%s' should be %s, got %s" % [file, path, expected, type_string(typeof(got))])
