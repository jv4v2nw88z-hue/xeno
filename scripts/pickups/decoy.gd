class_name Decoy
extends Node3D
## A thrown decoy (PowerUps.throw_decoy). Every ping_interval_s it makes a noise like a pulse
## (Events.noise_made, noise_radius_m), draws a small amber ring where it lies and beeps in 3D, so
## enemies that hear it go to it instead of you. After lifetime_s it dies. Tuning: data/pickups.json
## "decoy".

const DATA_FILE: String = "pickups"
const KEY: String = "decoy."
const AUDIO_FILE: String = "audio"
const SOUND_PATH: String = "res://assets/audio/sfx/%s.wav"
const RING_HEIGHT_M: float = 0.1
const SFX_BUS: StringName = &"SFX"

var pings: int = 0
var noise_radius: float

var _lifetime_left: float
var _interval: float
var _next_ping: float = 0.0
var _ring_points: int
var _ring_radius: float
var _audio: AudioStreamPlayer3D


func _ready() -> void:
	_lifetime_left = Data.num(DATA_FILE, KEY + "lifetime_s")
	_interval = Data.num(DATA_FILE, KEY + "ping_interval_s")
	noise_radius = Data.num(DATA_FILE, KEY + "noise_radius_m")
	_ring_points = Data.integer(DATA_FILE, KEY + "ping_points")
	_ring_radius = Data.num(DATA_FILE, KEY + "ping_radius_m")
	_audio = AudioStreamPlayer3D.new()
	_audio.name = "PingSound"
	_audio.stream = load(SOUND_PATH % Data.text(DATA_FILE, KEY + "ping_sound")) as AudioStream
	_audio.volume_db = Data.num(AUDIO_FILE, "decoy_ping_volume_db")
	_audio.max_distance = Data.num(AUDIO_FILE, "decoy_ping_max_distance_m")
	_audio.bus = SFX_BUS
	add_child(_audio)


func _physics_process(delta: float) -> void:
	_lifetime_left -= delta
	if _lifetime_left <= 0.0:
		queue_free()
		return
	_next_ping -= delta
	if _next_ping <= 0.0:
		_next_ping = _interval
		_ping()


func _ping() -> void:
	pings += 1
	_audio.play()
	var cloud := get_tree().get_first_node_in_group(PointCloud.GROUP) as PointCloud
	if cloud != null:
		for i: int in _ring_points:
			var angle: float = TAU * float(i) / float(_ring_points)
			var offset := Vector3(cos(angle) * _ring_radius, RING_HEIGHT_M, sin(angle) * _ring_radius)
			cloud.add_point(global_position + offset, PointCloud.PointType.PICKUP, _interval)
	Events.noise_made.emit(global_position, noise_radius, self)
