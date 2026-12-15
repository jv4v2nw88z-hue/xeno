class_name PulseAudio
extends Node
## Sound for a PulseEmitter (its parent): the sonar ping when a pulse starts, and an echo from each
## wall sector it reaches, played in 3D at that wall after the round-trip delay
## (docs/08-art-audio.md). The ping is the player's own device, so it is not positional. Both are
## deep and long (tools/gen_horror_sfx.py); the room around them is the SFX bus reverb.
## Tuning: data/audio.json (ping_*, echo_*); echo timing in data/pulse.json (echo_*).

const DATA_FILE: String = "audio"
const PING: AudioStream = preload("res://assets/audio/sfx/pulse_ping.wav")
const ECHO: AudioStream = preload("res://assets/audio/sfx/pulse_echo.wav")
const SFX_BUS: StringName = &"SFX"

## Counters for tests and debugging.
var pings_played: int = 0
var echoes_scheduled: int = 0
var echoes_played: int = 0

var _ping: AudioStreamPlayer
var _echo_pool: Array[AudioStreamPlayer3D] = []
var _next_voice: int = 0


func _ready() -> void:
	var emitter := get_parent() as PulseEmitter
	if emitter == null:
		push_error("PulseAudio must be a child of a PulseEmitter")
		return
	_ping = AudioStreamPlayer.new()
	_ping.name = "Ping"
	_ping.stream = PING
	_ping.volume_db = Data.num(DATA_FILE, "ping_volume_db")
	# The ping has a long echoing tail; a new pulse starts over it instead of cutting it off.
	_ping.max_polyphony = Data.integer(DATA_FILE, "ping_voices")
	_ping.bus = SFX_BUS
	add_child(_ping)
	var voices: int = Data.integer(DATA_FILE, "echo_voices")
	for i: int in voices:
		var voice := AudioStreamPlayer3D.new()
		voice.name = "Echo%d" % i
		voice.stream = ECHO
		voice.volume_db = Data.num(DATA_FILE, "echo_volume_db")
		voice.unit_size = Data.num(DATA_FILE, "echo_unit_size_m")
		voice.max_distance = Data.num(DATA_FILE, "echo_max_distance_m")
		voice.top_level = true
		voice.bus = SFX_BUS
		add_child(voice)
		_echo_pool.append(voice)
	emitter.pulse_started.connect(_on_pulse_started)
	emitter.pulse_echo.connect(_on_pulse_echo)


func _on_pulse_started(_origin: Vector3) -> void:
	_ping.play()
	pings_played += 1


func _on_pulse_echo(position: Vector3, delay: float) -> void:
	echoes_scheduled += 1
	# Physics-time timer, so headless tests with --fixed-fps see the same timing as play.
	get_tree().create_timer(delay, false, true).timeout.connect(_play_echo.bind(position))


func _play_echo(position: Vector3) -> void:
	if _echo_pool.is_empty():
		return
	var voice: AudioStreamPlayer3D = _echo_pool[_next_voice]
	_next_voice = (_next_voice + 1) % _echo_pool.size()
	voice.global_position = position
	voice.play()
	echoes_played += 1
