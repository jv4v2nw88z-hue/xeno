class_name SoundSet
extends RefCounted
## A set of sounds played one at a time, picked at random but never the same one twice in a row:
## a Godot AudioStreamRandomizer (PLAYBACK_RANDOM_NO_REPEATS) over assets/audio/sfx/<name>.wav.
## One shared randomizer per key, so every Drifter (or every rifle) draws from the same set and the
## no-repeat rule holds from one death (or shot) to the next, whichever body plays it.
## Used by EnemyVoice (data/audio.json death_cries) and Gun (data/weapons.json sounds).

const SOUND_PATH: String = "res://assets/audio/sfx/%s.wav"

static var _cache: Dictionary = {}


## The randomizer for `key` over the sound `names`, with `random_pitch` (1.0: none, 1.05: up to
## about 5% either way). Built once per key and reused.
static func get_set(key: String, names: PackedStringArray, random_pitch: float) -> AudioStreamRandomizer:
	if _cache.has(key):
		return _cache[key] as AudioStreamRandomizer
	var rand := AudioStreamRandomizer.new()
	rand.playback_mode = AudioStreamRandomizer.PLAYBACK_RANDOM_NO_REPEATS
	rand.random_pitch = random_pitch
	for i: int in names.size():
		var stream := load(SOUND_PATH % names[i]) as AudioStream
		if stream == null:
			push_error("SoundSet %s: no sound '%s'" % [key, names[i]])
			continue
		rand.add_stream(-1, stream)
	_cache[key] = rand
	return rand
