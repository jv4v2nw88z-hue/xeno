class_name AmbientDread
extends Node
## The sounds of the halls around the player (docs/08-art-audio.md, "Horror sound pass"):
## - Room tone: a deep, looping rumble and hum of a flooded, empty place (flat, Ambience bus).
## - Drips: water dripping into puddles at random spots drip_distance_min..max_m away, in 3D.
## - Groans: now and then a long, low monster groan in 3D. With groan_near_enemy_chance it comes
##   from roughly where a real enemy is (within groan_enemy_search_m), pushed up to groan_offset_m
##   to one side, so you know something is out there but not exactly where. Otherwise it comes from
##   a random direction groan_distance_min..max_m away, where nothing may be. Higher threat
##   (Events.threat_changed) brings them closer together, down to groan_threat_interval_scale.
## None of it is a noise enemies hear. Everything stops when the player dies.
##
## Added by MusicDirector as a child, so it follows the player (`body`). Tuning: data/audio.json
## room_tone_*, drip_*, groan_*. Sounds: tools/gen_horror_sfx.py.

const DATA_FILE: String = "audio"
const GROUP: StringName = &"ambient_audio"
const ENEMY_GROUP: StringName = &"enemy"
const SFX_PATH: String = "res://assets/audio/sfx/%s_%d.wav"
const AMBIENCE_PATH: String = "res://assets/audio/ambience/%s.wav"

## The body the sounds are placed around (the player).
var body: Node3D
var threat: float = 0.0
var dead: bool = false
## Counters and the last spots, for tests and debugging.
var drips_played: int = 0
var groans_played: int = 0
var groans_near_enemy: int = 0
var last_drip_position: Vector3 = Vector3.ZERO
var last_groan_position: Vector3 = Vector3.ZERO
## Seconds until the next drip and groan.
var drip_left: float = 0.0
var groan_left: float = 0.0

var room_tone: AudioStreamPlayer
var _drip_voices: Array[AudioStreamPlayer3D] = []
var _groan_voices: Array[AudioStreamPlayer3D] = []
var _next_drip: int = 0
var _next_groan: int = 0
var _drips: Array[AudioStream] = []
var _groans: Array[AudioStream] = []
## Its own dice, so drips and groans never shift the global random sequence a test has seeded.
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	add_to_group(GROUP)
	if body == null:
		body = get_parent() as Node3D
	room_tone = AudioStreamPlayer.new()
	room_tone.name = "RoomTone"
	room_tone.stream = load(AMBIENCE_PATH % _text("room_tone_sound")) as AudioStream
	room_tone.volume_db = _num("room_tone_volume_db")
	room_tone.bus = StringName(_text("room_tone_bus"))
	add_child(room_tone)
	room_tone.play()
	_drips = _load_variants("drip")
	_groans = _load_variants("groan")
	_drip_voices = _make_voices("drip", "Drip")
	_groan_voices = _make_voices("groan", "Groan")
	drip_left = _rng.randf_range(_num("drip_interval_min_s"), _num("drip_interval_max_s"))
	groan_left = _rng.randf_range(_num("groan_first_min_s"), _num("groan_first_max_s"))
	Events.threat_changed.connect(_on_threat_changed)
	Events.player_died.connect(_on_player_died)


func _process(delta: float) -> void:
	if dead or body == null:
		return
	drip_left -= delta
	if drip_left <= 0.0:
		drip()
	groan_left -= delta
	if groan_left <= 0.0:
		groan()


## Plays a drip somewhere around the body now. Returns where.
func drip() -> Vector3:
	drip_left = _rng.randf_range(_num("drip_interval_min_s"), _num("drip_interval_max_s"))
	var pos: Vector3 = _around(_num("drip_distance_min_m"), _num("drip_distance_max_m"), _num("drip_height_m"))
	_play(_drip_voices, _next_drip, _drips, pos, _num("drip_pitch_variation"))
	_next_drip = (_next_drip + 1) % _drip_voices.size()
	drips_played += 1
	last_drip_position = pos
	return pos


## Plays a groan now: near a real enemy (by chance) or from somewhere out in the dark. Returns where.
func groan() -> Vector3:
	var scale: float = lerpf(1.0, _num("groan_threat_interval_scale"), threat)
	groan_left = _rng.randf_range(_num("groan_interval_min_s"), _num("groan_interval_max_s")) * scale
	var pos: Vector3
	var enemy: Node3D = _pick_enemy() if _rng.randf() < _num("groan_near_enemy_chance") else null
	if enemy != null:
		var side: float = _rng.randf() * TAU
		pos = enemy.global_position + Vector3(cos(side), 0.0, sin(side)) * _rng.randf_range(0.0, _num("groan_offset_m"))
		pos.y = body.global_position.y + _num("groan_height_m")
		groans_near_enemy += 1
	else:
		pos = _around(_num("groan_distance_min_m"), _num("groan_distance_max_m"), _num("groan_height_m"))
	_play(_groan_voices, _next_groan, _groans, pos, _num("groan_pitch_variation"))
	_next_groan = (_next_groan + 1) % _groan_voices.size()
	groans_played += 1
	last_groan_position = pos
	return pos


func _play(voices: Array[AudioStreamPlayer3D], index: int, streams: Array[AudioStream], pos: Vector3, pitch_variation: float) -> void:
	var voice: AudioStreamPlayer3D = voices[index]
	voice.stream = streams[_rng.randi() % streams.size()]
	voice.pitch_scale = 1.0 + _rng.randf_range(-pitch_variation, pitch_variation)
	voice.global_position = pos
	voice.play()


## A living enemy within groan_enemy_search_m of the body, at random; null if none.
func _pick_enemy() -> Node3D:
	var reach: float = _num("groan_enemy_search_m")
	var near: Array[Node3D] = []
	for node: Node in get_tree().get_nodes_in_group(ENEMY_GROUP):
		var enemy := node as Node3D
		if enemy == null or ("dead" in enemy and bool(enemy.get(&"dead"))):
			continue
		if enemy.global_position.distance_to(body.global_position) <= reach:
			near.append(enemy)
	return null if near.is_empty() else near[_rng.randi() % near.size()]


## A spot at a random bearing, min..max metres from the body, height above its feet.
func _around(min_m: float, max_m: float, height: float) -> Vector3:
	var angle: float = _rng.randf() * TAU
	var at: Vector3 = body.global_position + Vector3(cos(angle), 0.0, sin(angle)) * _rng.randf_range(min_m, max_m)
	at.y = body.global_position.y + height
	return at


func _load_variants(prefix: String) -> Array[AudioStream]:
	var out: Array[AudioStream] = []
	for i: int in Data.integer(DATA_FILE, prefix + "_variants"):
		out.append(load(SFX_PATH % [prefix, i + 1]) as AudioStream)
	return out


func _make_voices(prefix: String, label: String) -> Array[AudioStreamPlayer3D]:
	var out: Array[AudioStreamPlayer3D] = []
	for i: int in Data.integer(DATA_FILE, prefix + "_voices"):
		var voice := AudioStreamPlayer3D.new()
		voice.name = "%s%d" % [label, i]
		voice.top_level = true
		voice.bus = StringName(_text(prefix + "_bus"))
		voice.volume_db = _num(prefix + "_volume_db")
		voice.unit_size = _num(prefix + "_unit_size_m")
		voice.max_distance = _num(prefix + "_max_distance_m")
		voice.attenuation_filter_cutoff_hz = _num(prefix + "_filter_cutoff_hz")
		add_child(voice)
		out.append(voice)
	return out


func _on_threat_changed(level: float) -> void:
	threat = clampf(level, 0.0, 1.0)


func _on_player_died(_position: Vector3) -> void:
	dead = true


func _num(key: String) -> float:
	return Data.num(DATA_FILE, key)


func _text(key: String) -> String:
	return Data.text(DATA_FILE, key)
