class_name Heartbeat
extends Node
## Subject 9's weakness (docs/04-characters.md: "Enemies can hear her heartbeat when her health is
## low"). PLACEHOLDER design: numbers in data/characters.json "<id>.heartbeat_*".
## At or below heartbeat_health_fraction of her health, every heartbeat_interval_s her heart is a
## noise of heartbeat_noise_radius_m where she stands (Events.noise_made, source: this node), and
## it beats faster the lower she gets (down to half the interval near zero). Healed above the line,
## it goes quiet. The Player adds it for any character with "heartbeat_health_fraction".
## Sound hook: data/audio.json "heartbeat_sound" / "heartbeat_volume_db", if the audio side adds it.

signal beat(position: Vector3)

const DATA_FILE: String = "characters"
const AUDIO_FILE: String = "audio"
const SOUND_PATH: String = "res://assets/audio/sfx/%s.wav"
const SOUND_KEY: String = "heartbeat"
const SFX_BUS: StringName = &"SFX"
## At zero health the interval is this fraction of heartbeat_interval_s.
const FASTEST_FRACTION: float = 0.5

var health_fraction: float = 0.0
var interval_s: float = 0.0
var noise_radius_m: float = 0.0
var beats: int = 0

var _player: Player
var _next_beat: float = 0.0
var _audio: AudioStreamPlayer


func setup(player: Player) -> void:
	_player = player
	var key: String = player.character_id + ".heartbeat_"
	health_fraction = Data.num(DATA_FILE, key + "health_fraction")
	interval_s = Data.num(DATA_FILE, key + "interval_s")
	noise_radius_m = Data.num(DATA_FILE, key + "noise_radius_m")
	_audio = AudioStreamPlayer.new()
	_audio.name = "HeartbeatSound"
	_audio.bus = SFX_BUS
	if Data.has_value(AUDIO_FILE, SOUND_KEY + "_sound"):
		_audio.stream = load(SOUND_PATH % Data.text(AUDIO_FILE, SOUND_KEY + "_sound")) as AudioStream
		_audio.volume_db = Data.num(AUDIO_FILE, SOUND_KEY + "_volume_db")
	add_child(_audio)


## Whether her heart can be heard now.
func is_audible() -> bool:
	return _player != null and not _player.dead and not _player.descending \
		and _player.health_fraction() <= health_fraction


## Seconds between beats at her health now.
func current_interval() -> float:
	var low: float = clampf(_player.health_fraction() / health_fraction, 0.0, 1.0) if health_fraction > 0.0 else 1.0
	return interval_s * lerpf(FASTEST_FRACTION, 1.0, low)


func _physics_process(delta: float) -> void:
	if not is_audible():
		_next_beat = 0.0
		return
	_next_beat -= delta
	if _next_beat > 0.0:
		return
	_next_beat = current_interval()
	beats += 1
	var pos: Vector3 = _player.global_position
	if _audio.stream != null:
		_audio.play()
	Events.noise_made.emit(pos, noise_radius_m, self)
	beat.emit(pos)
