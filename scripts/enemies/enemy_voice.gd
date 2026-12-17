class_name EnemyVoice
extends RefCounted
## An enemy's voice (a component of Enemy, not a node): 3D players for its idle moan and alert
## growl ("Voice") and its attack snarl ("AttackVoice"), added as children of the body, plus a
## death cry that outlives the body. All on the Enemies bus.
## Tuning is read from `file` with every key behind `prefix`: the Drifter keeps its keys in
## data/audio.json ("drifter_moan_interval_min_s"), newer enemies in data/enemies.json
## ("stalker.voice.moan_interval_min_s"). Keys: moan_interval_min_s, moan_interval_max_s,
## alert_pitch, pitch_variation, voice_volume_db, attack_volume_db, death_volume_db, unit_size_m,
## max_distance_m.
## Death cries: where data/audio.json death_cries lists sounds for the enemy type (three each, Dec
## 17 2026), use_death_set() swaps the single cry for a SoundSet: one picked at random, never the
## same twice in a row, at their own pitch (base_pitch, which re-pitches a borrowed placeholder,
## doesn't apply to them).

const BUS: StringName = &"Enemies"
const AUDIO_FILE: String = "audio"
const DEATH_CRIES_KEY: String = "death_cries."
const DEATH_SET_PREFIX: String = "death:"
## Height of the voice above the enemy's feet.
const VOICE_HEIGHT_M: float = 1.5

## Multiplies every pitch, so one placeholder sound can serve several enemies.
var base_pitch: float = 1.0
## A muted voice never moans (a disguised Mimic); alerts, snarls and cries still play.
var muted: bool = false
var voice: AudioStreamPlayer3D
var attack_voice: AudioStreamPlayer3D

var _body: Node3D
var _file: String
var _prefix: String
var _death_stream: AudioStream
var _snarl_stream: AudioStream
var _cry_name: String
## Pitch the death cry plays at: base_pitch for the placeholder cry, 1.0 for a death set.
var _death_pitch: float = -1.0
var _moan_left: float = 0.0
var _moan_min: float
var _moan_max: float
var _alert_pitch: float
var _pitch_variation: float


func _init(body: Node3D, file: String, prefix: String, moan: AudioStream, snarl: AudioStream, death: AudioStream, cry_name: String) -> void:
	_body = body
	_file = file
	_prefix = prefix
	_death_stream = death
	_snarl_stream = snarl
	_cry_name = cry_name
	_moan_min = _num("moan_interval_min_s")
	_moan_max = _num("moan_interval_max_s")
	_alert_pitch = _num("alert_pitch")
	_pitch_variation = _num("pitch_variation")
	voice = _make_player(moan, _num("voice_volume_db"))
	voice.name = "Voice"
	voice.position = Vector3(0.0, VOICE_HEIGHT_M, 0.0)
	body.add_child(voice)
	attack_voice = _make_player(snarl, _num("attack_volume_db"))
	attack_voice.name = "AttackVoice"
	attack_voice.position = voice.position
	body.add_child(attack_voice)
	# Start each enemy at a different point in its cycle, so a group doesn't moan in unison.
	_moan_left = randf_range(0.0, _moan_max)


## Counts down to the next moan and plays it. Returns true if it moaned this frame.
func tick(delta: float) -> bool:
	_moan_left -= delta
	if _moan_left > 0.0:
		return false
	if muted:
		_moan_left = randf_range(_moan_min, _moan_max)
		return false
	say(1.0)
	return true


## The higher growl of an enemy that just noticed something.
func alert() -> void:
	say(_alert_pitch)


## Plays the voice (restarting it) at `pitch`, with a little random variation, and resets the moan timer.
func say(pitch: float) -> void:
	voice.pitch_scale = base_pitch * pitch * (1.0 + randf_range(-_pitch_variation, _pitch_variation))
	voice.play()
	_moan_left = randf_range(_moan_min, _moan_max)


## The rising snarl of a wind-up.
func snarl(pitch: float = 1.0) -> void:
	snarl_with(_snarl_stream, pitch)


## Plays `stream` on the attack voice instead of the snarl (the Mimic's reveal shriek). The next
## snarl() puts the snarl back.
func snarl_with(stream: AudioStream, pitch: float = 1.0) -> void:
	attack_voice.stream = stream
	attack_voice.pitch_scale = base_pitch * pitch * (1.0 + randf_range(-_pitch_variation, _pitch_variation))
	attack_voice.play()


func stop_snarl() -> void:
	attack_voice.stop()


## Uses the enemy type's death set (data/audio.json death_cries) if it has one. Returns whether it did.
func use_death_set(enemy_type: StringName) -> bool:
	var path: String = DEATH_CRIES_KEY + String(enemy_type)
	if not Data.has_value(AUDIO_FILE, path):
		return false
	_death_stream = SoundSet.get_set(DEATH_SET_PREFIX + String(enemy_type), Data.texts(AUDIO_FILE, path),
		Data.num(AUDIO_FILE, "death_cry_random_pitch"))
	_death_pitch = 1.0
	return true


## The stream the death cry plays (a SoundSet's randomizer, or the single placeholder cry).
func death_stream() -> AudioStream:
	return _death_stream


## The body is freed this frame, so the cry gets its own player in the level that frees itself.
func death_cry(pos: Vector3) -> void:
	var cry := _make_player(_death_stream, _num("death_volume_db"))
	cry.name = _cry_name
	cry.pitch_scale = _death_pitch if _death_pitch > 0.0 else base_pitch
	_body.get_parent().add_child(cry)
	cry.global_position = pos + Vector3(0.0, VOICE_HEIGHT_M, 0.0)
	cry.finished.connect(cry.queue_free)
	cry.play()


func _make_player(stream: AudioStream, volume_db: float) -> AudioStreamPlayer3D:
	var player := AudioStreamPlayer3D.new()
	player.stream = stream
	player.volume_db = volume_db
	player.bus = BUS
	player.unit_size = _num("unit_size_m")
	player.max_distance = _num("max_distance_m")
	return player


func _num(key: String) -> float:
	return Data.num(_file, _prefix + key)
