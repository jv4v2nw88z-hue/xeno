class_name InputBindings
extends RefCounted
## Rebinding for the settings menu's CONTROLS tab. Each rebindable action (data/settings.json
## rebind.actions) has two slots: "kb" (a keyboard key or mouse button) and "pad" (a gamepad button,
## trigger or stick direction). The player's changes are kept as overrides,
## {action: {"kb": code, "pad": code}}, saved under "bindings" in user://settings.json; an action or
## slot left out keeps its project.godot input. apply() rebuilds each action from project.godot's
## events with the overrides swapped in, so a reset is apply({}).
## A code is a short string: "key:<physical keycode>", "mouse:<button>", "button:<pad button>" or
## "axis:<axis>:+" / "axis:<axis>:-".

const SETTINGS_FILE: String = "settings"
const SLOT_KB: String = "kb"
const SLOT_PAD: String = "pad"
const SLOTS: PackedStringArray = ["kb", "pad"]
const KEY_PREFIX: String = "key"
const MOUSE_PREFIX: String = "mouse"
const BUTTON_PREFIX: String = "button"
const AXIS_PREFIX: String = "axis"
const SEPARATOR: String = ":"
const POSITIVE: String = "+"
const NEGATIVE: String = "-"
const INPUT_SETTING_PREFIX: String = "input/"
const EVENTS_KEY: String = "events"
const UNBOUND_TEXT: String = "-"
const HEADLESS_DISPLAY: String = "headless"
## Mouse buttons that can't be bound (the wheel).
const MOUSE_WHEEL_BUTTONS: Array[MouseButton] = [
	MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT,
]
const MOUSE_NAMES: Dictionary[int, String] = {
	MOUSE_BUTTON_LEFT: "MOUSE LEFT", MOUSE_BUTTON_RIGHT: "MOUSE RIGHT", MOUSE_BUTTON_MIDDLE: "MOUSE MIDDLE",
	MOUSE_BUTTON_XBUTTON1: "MOUSE 4", MOUSE_BUTTON_XBUTTON2: "MOUSE 5",
}
const PAD_BUTTON_NAMES: Dictionary[int, String] = {
	JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y",
	JOY_BUTTON_BACK: "BACK", JOY_BUTTON_GUIDE: "GUIDE", JOY_BUTTON_START: "START",
	JOY_BUTTON_LEFT_STICK: "LS PRESS", JOY_BUTTON_RIGHT_STICK: "RS PRESS",
	JOY_BUTTON_LEFT_SHOULDER: "LB", JOY_BUTTON_RIGHT_SHOULDER: "RB",
	JOY_BUTTON_DPAD_UP: "D-PAD UP", JOY_BUTTON_DPAD_DOWN: "D-PAD DOWN",
	JOY_BUTTON_DPAD_LEFT: "D-PAD LEFT", JOY_BUTTON_DPAD_RIGHT: "D-PAD RIGHT",
}
## Axis -> [name of the negative end, name of the positive end].
const AXIS_NAMES: Dictionary = {
	JOY_AXIS_LEFT_X: ["LS LEFT", "LS RIGHT"], JOY_AXIS_LEFT_Y: ["LS UP", "LS DOWN"],
	JOY_AXIS_RIGHT_X: ["RS LEFT", "RS RIGHT"], JOY_AXIS_RIGHT_Y: ["RS UP", "RS DOWN"],
	JOY_AXIS_TRIGGER_LEFT: ["LT", "LT"], JOY_AXIS_TRIGGER_RIGHT: ["RT", "RT"],
}
const PAD_PREFIX_FORMAT: String = "PAD %d"
const AXIS_FORMAT: String = "AXIS %d %s"


## The actions the CONTROLS tab lists (data/settings.json rebind.actions), in row order.
static func actions() -> PackedStringArray:
	return Data.texts(SETTINGS_FILE, "rebind.actions")


## "kb", "pad", or "" for an event no slot takes.
static func slot_of(event: InputEvent) -> String:
	if event is InputEventKey or event is InputEventMouseButton:
		return SLOT_KB
	if event is InputEventJoypadButton or event is InputEventJoypadMotion:
		return SLOT_PAD
	return ""


## The code for `event`, or "" if it can't be stored.
static func encode(event: InputEvent) -> String:
	if event is InputEventKey:
		var key := event as InputEventKey
		var code: int = key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode
		return "%s%s%d" % [KEY_PREFIX, SEPARATOR, code] if code != KEY_NONE else ""
	if event is InputEventMouseButton:
		return "%s%s%d" % [MOUSE_PREFIX, SEPARATOR, (event as InputEventMouseButton).button_index]
	if event is InputEventJoypadButton:
		return "%s%s%d" % [BUTTON_PREFIX, SEPARATOR, (event as InputEventJoypadButton).button_index]
	if event is InputEventJoypadMotion:
		var motion := event as InputEventJoypadMotion
		return "%s%s%d%s%s" % [AXIS_PREFIX, SEPARATOR, motion.axis, SEPARATOR,
			POSITIVE if motion.axis_value >= 0.0 else NEGATIVE]
	return ""


## The event for `code`, or null if it isn't a valid code.
static func decode(code: String) -> InputEvent:
	var parts: PackedStringArray = code.split(SEPARATOR)
	if parts.size() < 2 or not parts[1].is_valid_int():
		return null
	var value: int = parts[1].to_int()
	match parts[0]:
		KEY_PREFIX:
			if value <= KEY_NONE:
				return null
			var key := InputEventKey.new()
			key.physical_keycode = value as Key
			return key
		MOUSE_PREFIX:
			if value <= MOUSE_BUTTON_NONE or MOUSE_WHEEL_BUTTONS.has(value as MouseButton):
				return null
			var mouse := InputEventMouseButton.new()
			mouse.button_index = value as MouseButton
			return mouse
		BUTTON_PREFIX:
			if value < 0 or value >= JOY_BUTTON_MAX:
				return null
			var button := InputEventJoypadButton.new()
			button.button_index = value as JoyButton
			return button
		AXIS_PREFIX:
			if parts.size() != 3 or value < 0 or value >= JOY_AXIS_MAX or not [POSITIVE, NEGATIVE].has(parts[2]):
				return null
			var motion := InputEventJoypadMotion.new()
			motion.axis = value as JoyAxis
			motion.axis_value = 1.0 if parts[2] == POSITIVE else -1.0
			return motion
	return null


## project.godot's events for `action`.
static func default_events(action: String) -> Array[InputEvent]:
	var events: Array[InputEvent] = []
	var setting: Variant = ProjectSettings.get_setting(INPUT_SETTING_PREFIX + action)
	if setting is Dictionary:
		for event: Variant in (setting as Dictionary).get(EVENTS_KEY, []):
			if event is InputEvent:
				events.append(event as InputEvent)
	return events


## project.godot's code for `action`'s `slot` ("" if it has none).
static func default_code(action: String, slot: String) -> String:
	for event: InputEvent in default_events(action):
		if slot_of(event) == slot:
			return encode(event)
	return ""


## The code `action`'s `slot` has in the InputMap now ("" if none).
static func current_code(action: String, slot: String) -> String:
	if not InputMap.has_action(action):
		return ""
	for event: InputEvent in InputMap.action_get_events(action):
		if slot_of(event) == slot:
			return encode(event)
	return ""


## The code `action`'s `slot` has with `overrides` (an override, else project.godot's).
static func code_with(overrides: Dictionary, action: String, slot: String) -> String:
	var entry: Variant = overrides.get(action)
	if entry is Dictionary and (entry as Dictionary).get(slot) is String:
		return String((entry as Dictionary)[slot])
	return default_code(action, slot)


## Rebuilds every rebindable action: project.godot's events, with each overridden slot's events
## replaced by the override. apply({}) brings back every default.
static func apply(overrides: Dictionary) -> void:
	for action: String in actions():
		if not InputMap.has_action(action):
			push_warning("InputBindings: no input action named %s" % action)
			continue
		var by_slot: Dictionary[String, Array] = {SLOT_KB: [], SLOT_PAD: []}
		for event: InputEvent in default_events(action):
			var slot: String = slot_of(event)
			if by_slot.has(slot):
				by_slot[slot].append(event)
		var entry: Variant = overrides.get(action)
		if entry is Dictionary:
			for slot: String in SLOTS:
				var code: Variant = (entry as Dictionary).get(slot)
				var event: InputEvent = decode(String(code)) if code is String else null
				if event != null and slot_of(event) == slot:
					by_slot[slot] = [event]
		InputMap.action_erase_events(action)
		for slot: String in SLOTS:
			for event: InputEvent in by_slot[slot]:
				InputMap.action_add_event(action, event)


## `overrides` with `action`'s `slot` set to `code`. Another rebindable action that had `code` in
## the same slot takes `action`'s old code (a swap), so no two actions share an input. Overrides
## equal to project.godot's input are dropped. Returns the new overrides (`overrides` is unchanged).
static func rebind(overrides: Dictionary, action: String, slot: String, code: String) -> Dictionary:
	var result: Dictionary = overrides.duplicate(true)
	var old_code: String = code_with(overrides, action, slot)
	if old_code == code:
		return result
	for other: String in actions():
		if other != action and code_with(overrides, other, slot) == code:
			_set_override(result, other, slot, old_code)
	_set_override(result, action, slot, code)
	return result


## The overrides kept from `raw` (a parsed file): known actions and slots with codes that decode
## into the right slot. Anything else is dropped.
static func sanitize(raw: Variant) -> Dictionary:
	var clean: Dictionary = {}
	if not raw is Dictionary:
		return clean
	for action: String in actions():
		var entry: Variant = (raw as Dictionary).get(action)
		if not entry is Dictionary:
			continue
		for slot: String in SLOTS:
			var code: Variant = (entry as Dictionary).get(slot)
			if code is String:
				var event: InputEvent = decode(String(code))
				if event != null and slot_of(event) == slot:
					_set_override(clean, action, slot, String(code))
	return clean


## The code for `event` if it may become `slot`'s new input: a fresh press of a key or mouse button
## ("kb"), or of a pad button or a trigger or stick pushed past `axis_threshold` ("pad"). "" for
## anything else, the reserved keys (data/settings.json rebind.reserved_keys) and the mouse wheel.
static func capture_code(event: InputEvent, slot: String, axis_threshold: float) -> String:
	if slot_of(event) != slot:
		return ""
	if event is InputEventKey:
		var key := event as InputEventKey
		if not key.pressed or key.echo:
			return ""
		var code: int = key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode
		for reserved: Variant in Data.list(SETTINGS_FILE, "rebind.reserved_keys"):
			if code == int(reserved):
				return ""
		return encode(event)
	if event is InputEventMouseButton:
		var mouse := event as InputEventMouseButton
		if not mouse.pressed or MOUSE_WHEEL_BUTTONS.has(mouse.button_index):
			return ""
		return encode(event)
	if event is InputEventJoypadButton:
		return encode(event) if (event as InputEventJoypadButton).pressed else ""
	if event is InputEventJoypadMotion:
		return encode(event) if absf((event as InputEventJoypadMotion).axis_value) >= axis_threshold else ""
	return ""


## What a code reads as on the CONTROLS tab: "W", "SPACE", "MOUSE LEFT", "RB", "RT", "LS UP".
static func label(code: String) -> String:
	var event: InputEvent = decode(code)
	if event == null:
		return UNBOUND_TEXT
	if event is InputEventKey:
		var physical: Key = (event as InputEventKey).physical_keycode
		# The key the player's layout puts there (headless has no layout).
		var shown: Key = KEY_NONE
		if DisplayServer.get_name() != HEADLESS_DISPLAY:
			shown = DisplayServer.keyboard_get_keycode_from_physical(physical)
		var text: String = OS.get_keycode_string(shown if shown != KEY_NONE else physical)
		return (text if not text.is_empty() else OS.get_keycode_string(physical)).to_upper()
	if event is InputEventMouseButton:
		var button: int = (event as InputEventMouseButton).button_index
		return MOUSE_NAMES.get(button, "MOUSE %d" % button)
	if event is InputEventJoypadButton:
		var index: int = (event as InputEventJoypadButton).button_index
		return PAD_BUTTON_NAMES.get(index, PAD_PREFIX_FORMAT % index)
	var motion := event as InputEventJoypadMotion
	var end: int = 1 if motion.axis_value >= 0.0 else 0
	if AXIS_NAMES.has(motion.axis):
		return str((AXIS_NAMES[motion.axis] as Array)[end])
	return AXIS_FORMAT % [motion.axis, POSITIVE if end == 1 else NEGATIVE]


## "focus_beam" -> "FOCUS BEAM".
static func action_label(action: String) -> String:
	return action.replace("_", " ").to_upper()


static func _set_override(overrides: Dictionary, action: String, slot: String, code: String) -> void:
	var entry: Dictionary = overrides.get(action, {})
	if code == default_code(action, slot):
		entry.erase(slot)
	else:
		entry[slot] = code
	if entry.is_empty():
		overrides.erase(action)
	else:
		overrides[action] = entry
