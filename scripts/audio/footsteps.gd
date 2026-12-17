class_name Footsteps
extends Node
## Footsteps for its parent body (any Node3D that walks: the player, a Drifter). Every stride_m the
## body travels on the ground plane it takes a step: a step sound and, if noise_radius_m > 0, a
## noise enemies can hear (Events.noise_made, docs/04-characters.md: WARDEN-7 "every footstep makes
## noise"). Faster walking means quicker steps; standing still is silent. A jump of a stride or more
## in one physics frame is a teleport (spawning, tests), not a step.
##
## Sound: data/audio.json footstep_<preset>_* (sound, volume_db, bus, positional, pitch_variation,
## and for 3D sounds unit_size_m and max_distance_m). With footstep_<preset>_variants N (optional),
## each step plays one of <sound>_1.wav .. <sound>_N.wav at random, never the same twice running. Set `preset` in the scene to read stride_m
## (and noise_radius_m if the preset has one) from there too, or call configure() (the player does,
## from data/characters.json).

signal stepped(position: Vector3)

const AUDIO_FILE: String = "audio"
const SOUND_PATH: String = "res://assets/audio/sfx/%s.wav"
const KEY: String = "footstep_%s_%s"
const VARIANT: String = "%s_%d"
## A 3D step sound plays this high above the body's origin: at the feet.
const FEET_HEIGHT_M: float = 0.1

## Key into data/audio.json footstep_<preset>_*. Set it in a scene (Drifter: "drifter"), or leave
## it empty and call configure().
@export var preset: String = ""

var stride_m: float = 0.0
var noise_radius_m: float = 0.0
## Added to every step sound's volume (the player's sprint makes it louder). 0 = as tuned.
var volume_boost_db: float = 0.0
var steps: int = 0
var noises: int = 0

var _body: Node3D
var _travel: float = 0.0
var _last: Vector3 = Vector3.ZERO
var _has_last: bool = false
var _pitch_variation: float = 0.0
var _base_volume_db: float = 0.0
## The step sound's player last used (or the first one).
var _audio: Node
var _voices: Array[Node] = []
var _last_voice: int = -1
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_body = get_parent() as Node3D
	if _body == null:
		push_error("Footsteps must be a child of a Node3D")
		return
	if not preset.is_empty():
		var noise: float = 0.0
		if Data.has_value(AUDIO_FILE, KEY % [preset, "noise_radius_m"]):
			noise = Data.num(AUDIO_FILE, KEY % [preset, "noise_radius_m"])
		configure(preset, Data.num(AUDIO_FILE, KEY % [preset, "stride_m"]), noise)


## Sets the step length, how far each step is heard (0: enemies hear nothing) and the sound preset.
func configure(sound_preset: String, stride: float, noise_radius: float) -> void:
	preset = sound_preset
	stride_m = stride
	noise_radius_m = noise_radius
	_pitch_variation = Data.num(AUDIO_FILE, KEY % [preset, "pitch_variation"])
	_base_volume_db = Data.num(AUDIO_FILE, KEY % [preset, "volume_db"])
	for old: Node in _voices:
		old.queue_free()
	_voices.clear()
	_last_voice = -1
	var sound: String = Data.text(AUDIO_FILE, KEY % [preset, "sound"])
	var variants_key: String = KEY % [preset, "variants"]
	var variants: int = Data.integer(AUDIO_FILE, variants_key) if Data.has_value(AUDIO_FILE, variants_key) else 0
	if variants <= 0:
		_add_voice(load(SOUND_PATH % sound) as AudioStream)
	else:
		# One player per variation, so a step's wet tail isn't cut off by the next step.
		for i: int in variants:
			_add_voice(load(SOUND_PATH % (VARIANT % [sound, i + 1])) as AudioStream)
	_audio = _voices[0]


## The player for the step sound: the first is "StepSound", the others "StepSound2", "StepSound3"...
func _add_voice(stream: AudioStream) -> void:
	var player: Node
	if Data.flag(AUDIO_FILE, KEY % [preset, "positional"]):
		var voice := AudioStreamPlayer3D.new()
		voice.unit_size = Data.num(AUDIO_FILE, KEY % [preset, "unit_size_m"])
		voice.max_distance = Data.num(AUDIO_FILE, KEY % [preset, "max_distance_m"])
		voice.position = Vector3(0.0, FEET_HEIGHT_M, 0.0)
		voice.stream = stream
		voice.volume_db = Data.num(AUDIO_FILE, KEY % [preset, "volume_db"])
		voice.bus = StringName(Data.text(AUDIO_FILE, KEY % [preset, "bus"]))
		player = voice
	else:
		var flat := AudioStreamPlayer.new()
		flat.stream = stream
		flat.volume_db = Data.num(AUDIO_FILE, KEY % [preset, "volume_db"])
		flat.bus = StringName(Data.text(AUDIO_FILE, KEY % [preset, "bus"]))
		player = flat
	player.name = "StepSound" if _voices.is_empty() else "StepSound%d" % (_voices.size() + 1)
	# The sound player hangs off the body, so a 3D step sounds where the feet are.
	add_child(player)
	_voices.append(player)


## The next step's player: a random variation, never the same twice running. Its own dice, so
## steps never shift the global random sequence a test has seeded.
func _next_voice() -> Node:
	if _voices.size() == 1:
		return _voices[0]
	var pick: int = _rng.randi_range(0, _voices.size() - 2)
	if pick >= _last_voice and _last_voice >= 0:
		pick += 1
	_last_voice = pick
	return _voices[pick]


func _physics_process(_delta: float) -> void:
	if _body == null or stride_m <= 0.0:
		return
	var pos: Vector3 = _body.global_position
	pos.y = 0.0
	if not _has_last:
		_last = pos
		_has_last = true
		return
	var moved: float = pos.distance_to(_last)
	_last = pos
	if moved >= stride_m or _is_dead() or not _on_floor():
		# A teleport, or no feet on the ground: no step, and the stride starts over.
		_travel = 0.0
		return
	_travel += moved
	if _travel >= stride_m:
		_travel -= stride_m
		_step()


func _step() -> void:
	steps += 1
	var at: Vector3 = _body.global_position
	if not _voices.is_empty():
		_audio = _next_voice()
		_audio.set(&"pitch_scale", 1.0 + randf_range(-_pitch_variation, _pitch_variation))
		_audio.set(&"volume_db", _base_volume_db + volume_boost_db)
		_audio.call(&"play")
	if noise_radius_m > 0.0:
		noises += 1
		Events.noise_made.emit(at, noise_radius_m, _body)
	stepped.emit(at)


func _is_dead() -> bool:
	return "dead" in _body and bool(_body.get(&"dead"))


func _on_floor() -> bool:
	var character := _body as CharacterBody3D
	return character == null or character.is_on_floor()
