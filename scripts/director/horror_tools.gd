class_name HorrorTools
extends Node3D
## Horror tools the Director triggers (docs/05-enemies-director.md "Horror tools"). A child of the
## Director, which calls tick() each physics frame with the threat and whether tricks are allowed
## (only while the threat builds: not in a surge, not in the quiet stretch).
## - Fake blip: at threat >= fake_blip_min_threat, every fake_blip_interval_min..max_s, a blip that
##   isn't there: Events.fake_blip(position) at fake_blip_min..max_m from the player, snapped to the
##   navigation mesh so it lands where something could stand. The sensor HUD (Agent 1) shows it.
## - Distant sound: at threat >= distant_sound_min_threat, every distant_sound_interval_min..max_s,
##   one of distant_sounds (sound name -> relative weight) plays at a random spot behind the player (against their aim, within
##   distant_sound_spread_deg), distant_sound_min..max_m away, on the Enemies bus. Nothing is there.
## Both can also be fired by hand (fake_blip(), distant_sound()). Tuning: data/enemies.json
## "director" (fake_blip_*, distant_sound_*).

const DATA_FILE: String = "enemies"
const KEY: String = "director."
const BUS: StringName = &"Enemies"
const SOUND_PATH: String = "res://assets/audio/sfx/%s.wav"
const SOUND_HEIGHT_M: float = 1.5

var fake_blips: int = 0
var sounds_played: int = 0
var last_blip_position: Vector3 = Vector3.ZERO
## Seconds until each tool may fire again.
var blip_left: float = 0.0
var sound_left: float = 0.0

var _blip_min_threat: float
var _blip_interval_min: float
var _blip_interval_max: float
var _blip_min_m: float
var _blip_max_m: float
var _sound_min_threat: float
var _sound_interval_min: float
var _sound_interval_max: float
var _sound_min_m: float
var _sound_max_m: float
var _sound_spread_rad: float
var _sound_volume_db: float
var _sound_pitch_min: float
var _sound_pitch_max: float
var _sound_max_distance: float
var _sounds: Array[AudioStream] = []
var _weights: PackedFloat32Array = PackedFloat32Array()


func _ready() -> void:
	_blip_min_threat = _num("fake_blip_min_threat")
	_blip_interval_min = _num("fake_blip_interval_min_s")
	_blip_interval_max = _num("fake_blip_interval_max_s")
	_blip_min_m = _num("fake_blip_min_m")
	_blip_max_m = _num("fake_blip_max_m")
	_sound_min_threat = _num("distant_sound_min_threat")
	_sound_interval_min = _num("distant_sound_interval_min_s")
	_sound_interval_max = _num("distant_sound_interval_max_s")
	_sound_min_m = _num("distant_sound_min_m")
	_sound_max_m = _num("distant_sound_max_m")
	_sound_spread_rad = deg_to_rad(_num("distant_sound_spread_deg"))
	_sound_volume_db = _num("distant_sound_volume_db")
	_sound_pitch_min = _num("distant_sound_pitch_min")
	_sound_pitch_max = _num("distant_sound_pitch_max")
	_sound_max_distance = _num("distant_sound_max_distance_m")
	var weights: Dictionary = Data.section(DATA_FILE, KEY + "distant_sounds")
	for sound_name: Variant in weights:
		_sounds.append(load(SOUND_PATH % String(sound_name)) as AudioStream)
		_weights.append(float(weights[sound_name]))
	blip_left = randf_range(_blip_interval_min, _blip_interval_max)
	sound_left = randf_range(_sound_interval_min, _sound_interval_max)


func tick(delta: float, threat: float, allowed: bool) -> void:
	blip_left = maxf(blip_left - delta, 0.0)
	sound_left = maxf(sound_left - delta, 0.0)
	if not allowed:
		return
	if threat >= _blip_min_threat and blip_left <= 0.0:
		fake_blip()
	if threat >= _sound_min_threat and sound_left <= 0.0:
		distant_sound()


## Shows a blip where nothing is (Events.fake_blip). Returns where.
func fake_blip() -> Vector3:
	blip_left = randf_range(_blip_interval_min, _blip_interval_max)
	var player: Player = _get_player()
	if player == null:
		return Vector3.ZERO
	var angle: float = randf() * TAU
	var pos: Vector3 = player.global_position + Vector3(cos(angle), 0.0, sin(angle)) * randf_range(_blip_min_m, _blip_max_m)
	var map: RID = get_world_3d().navigation_map
	if NavigationServer3D.map_get_iteration_id(map) > 0:
		var snapped: Vector3 = NavigationServer3D.map_get_closest_point(map, pos)
		pos = Vector3(snapped.x, player.global_position.y, snapped.z)
	last_blip_position = pos
	fake_blips += 1
	Events.fake_blip.emit(pos)
	return pos


## Plays a sound somewhere behind the player where nothing is. Returns the player (freed when done).
func distant_sound() -> AudioStreamPlayer3D:
	sound_left = randf_range(_sound_interval_min, _sound_interval_max)
	var player: Player = _get_player()
	if player == null or _sounds.is_empty():
		return null
	var behind: Vector3 = -player.aim_direction
	behind.y = 0.0
	behind = behind.normalized().rotated(Vector3.UP, randf_range(-_sound_spread_rad, _sound_spread_rad))
	var sound := AudioStreamPlayer3D.new()
	sound.name = "DistantSound%d" % (sounds_played + 1)
	sound.stream = _pick_sound()
	sound.bus = BUS
	sound.volume_db = _sound_volume_db
	sound.pitch_scale = randf_range(_sound_pitch_min, _sound_pitch_max)
	sound.max_distance = _sound_max_distance
	add_child(sound)
	sound.global_position = player.global_position + behind * randf_range(_sound_min_m, _sound_max_m) + Vector3.UP * SOUND_HEIGHT_M
	sound.finished.connect(sound.queue_free)
	sound.play()
	sounds_played += 1
	return sound


## One of distant_sounds, by weight.
func _pick_sound() -> AudioStream:
	var total: float = 0.0
	for weight: float in _weights:
		total += weight
	var roll: float = randf() * total
	for i: int in _sounds.size():
		roll -= _weights[i]
		if roll <= 0.0:
			return _sounds[i]
	return _sounds.back()


func _get_player() -> Player:
	return get_tree().get_first_node_in_group(Player.GROUP) as Player


func _num(key: String) -> float:
	return Data.num(DATA_FILE, KEY + key)
