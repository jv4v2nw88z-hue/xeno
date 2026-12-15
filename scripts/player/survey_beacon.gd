class_name SurveyBeacon
extends Node3D
## Ines Varga's Survey beacon (docs/04-characters.md: "drop a device that pulses on its own and
## draws enemies to it"). Dropped where she stands (Abilities), it fires a loud pulse of its own
## every pulse_interval_s for lifetime_s, so it maps the room around it and every enemy that hears
## a pulse goes to the beacon, not to her. Its emitter uses no battery and never asks the scanner
## power (uses_battery off). Then it dies, unless she picks it up first (Abilities).
## Its pings are a helper emitter: they cast from what is left of Agent 1's shared ray budget after
## the player's own pulse. Its pulse_rules() are hers for density and lifetime (her dense,
## long-lasting map) but it tags on its first hit: the beacon is how a scout spots enemies early.
## Tuning: data/characters.json "<character>.beacon_*". Sound: data/audio.json beacon_*.

## Live beacons join this group; the sensor HUD marks each one on screen (or on the screen edge).
const GROUP: StringName = &"survey_beacon"
const DATA_FILE: String = "characters"
const AUDIO_FILE: String = "audio"
const SOUND_PATH: String = "res://assets/audio/sfx/%s.wav"
const SFX_BUS: StringName = &"SFX"
## The beacon's pulse starts this high, like the player's chest-height scanner.
const EMITTER_HEIGHT_M: float = 1.0

var pulses: int = 0
var emitter: PulseEmitter
var character_id: String = ""
## Seconds until it dies.
var lifetime_left: float = 0.0

var _interval: float = 0.0
var _next_pulse: float = 0.0
var _audio: AudioStreamPlayer3D
var _range_m: float = 0.0
var _noise_radius_m: float = 0.0


## Reads the beacon numbers of character `id`. Call before adding it to the tree.
func setup(id: String) -> void:
	character_id = id
	var key: String = id + ".beacon_"
	lifetime_left = Data.num(DATA_FILE, key + "lifetime_s")
	_interval = Data.num(DATA_FILE, key + "pulse_interval_s")
	emitter = PulseEmitter.new()
	emitter.name = "BeaconEmitter"
	emitter.uses_battery = false
	emitter.ignore_cooldown = true
	emitter.position = Vector3(0.0, EMITTER_HEIGHT_M, 0.0)
	add_child(emitter)
	_range_m = Data.num(DATA_FILE, key + "range_m")
	_noise_radius_m = Data.num(DATA_FILE, key + "noise_radius_m")
	_audio = AudioStreamPlayer3D.new()
	_audio.name = "PingSound"
	_audio.stream = load(SOUND_PATH % Data.text(AUDIO_FILE, "beacon_ping_sound")) as AudioStream
	_audio.volume_db = Data.num(AUDIO_FILE, "beacon_ping_volume_db")
	_audio.max_distance = Data.num(AUDIO_FILE, "beacon_ping_max_distance_m")
	_audio.bus = SFX_BUS
	add_child(_audio)


func _ready() -> void:
	add_to_group(GROUP)
	# The emitter reads data/pulse.json in its own _ready (which runs first); the beacon's own
	# reach replaces that.
	emitter.range_m = _range_m
	emitter.noise_radius = _noise_radius_m


## The rules its emitter asks for (docs/contracts.md): her density and lifetime, the beacon's own
## range (beacon_range_m, so no range_mult) and tagging from the first hit.
func pulse_rules() -> Dictionary:
	var rules: Dictionary = Player.pulse_rules_for(character_id)
	rules["range_mult"] = Player.PULSE_RULE_DEFAULTS["range_mult"]
	rules["tag_after_pulses"] = Player.PULSE_RULE_DEFAULTS["tag_after_pulses"]
	return rules


func _physics_process(delta: float) -> void:
	lifetime_left -= delta
	if lifetime_left <= 0.0:
		queue_free()
		return
	_next_pulse -= delta
	if _next_pulse <= 0.0 and not emitter.active:
		_next_pulse = _interval
		if emitter.try_pulse():
			pulses += 1
			_audio.play()
