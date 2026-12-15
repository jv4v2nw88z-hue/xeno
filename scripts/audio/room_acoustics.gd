class_name RoomAcoustics
extends RefCounted
## The sound of the place: a wet, empty concrete hall with slight echoes (docs/08-art-audio.md,
## "Horror sound pass"). Puts the effects listed in data/audio.json "bus_effects" on the audio
## buses: for each bus name, a list of effects, each {"class": an AudioEffect class name, then any of
## that effect's properties}. Example: {"class": "AudioEffectReverb", "room_size": 0.8, "wet": 0.3}.
##
## apply() replaces every effect on the listed buses, so calling it again (every player that spawns
## does) never stacks them, and an edit to the data shows on the next run. Buses not listed keep
## theirs. MusicDirector calls it when the player is built.

const DATA_FILE: String = "audio"
const KEY: String = "bus_effects"
const CLASS_KEY: String = "class"
const EFFECT_BASE: StringName = &"AudioEffect"


## Puts the data's effects on each listed bus. Returns how many effects were added.
static func apply() -> int:
	var added: int = 0
	var buses: Dictionary = Data.section(DATA_FILE, KEY)
	for bus_name: Variant in buses:
		var index: int = AudioServer.get_bus_index(StringName(String(bus_name)))
		if index < 0:
			push_error("RoomAcoustics: no audio bus named %s" % bus_name)
			continue
		while AudioServer.get_bus_effect_count(index) > 0:
			AudioServer.remove_bus_effect(index, 0)
		for spec: Variant in buses[bus_name]:
			var effect: AudioEffect = _build(spec as Dictionary, String(bus_name))
			if effect != null:
				AudioServer.add_bus_effect(index, effect)
				added += 1
	return added


static func _build(spec: Dictionary, bus_name: String) -> AudioEffect:
	var cls: StringName = StringName(String(spec.get(CLASS_KEY, "")))
	if not ClassDB.class_exists(cls) or not ClassDB.is_parent_class(cls, EFFECT_BASE) or not ClassDB.can_instantiate(cls):
		push_error("RoomAcoustics: %s on bus %s is not an audio effect" % [cls, bus_name])
		return null
	var effect := ClassDB.instantiate(cls) as AudioEffect
	for key: Variant in spec:
		var property: String = String(key)
		if property == CLASS_KEY or property.begins_with("_"):
			continue
		if not property in effect:
			push_error("RoomAcoustics: %s has no property %s (bus %s)" % [cls, property, bus_name])
			continue
		var value: Variant = spec[key]
		# JSON numbers are floats; enum and int properties want ints.
		if typeof(effect.get(property)) == TYPE_INT:
			value = int(value)
		effect.set(property, value)
	return effect
