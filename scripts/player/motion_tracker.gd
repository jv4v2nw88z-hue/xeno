class_name MotionTracker
extends Node
## Sgt. Okafor's motion tracker (docs/04-characters.md: "Motion tracker in place of lidar: silent,
## shows only things that move"; weakness: "blind to still enemies and to walls beyond passive
## sweep range"). PLACEHOLDER design: every number is in data/characters.json "<id>.tracker_*".
##
## It is the player's scanner_power node (docs/contracts.md): can_scan() is always false, so the
## lidar pulse and the focus beam never fire for him; the passive sweep still runs. The "pulse" key
## calls ping() instead (Player.try_pulse): every enemy within tracker_range_m that moves at
## tracker_min_speed_mps or faster gets on_pulse_hit (its red tag and sensor contact, as for a
## pulse), through walls when tracker_through_walls is on. A still enemy shows nothing. The ping is
## silent: no Events.noise_made and no Events.pulse_emitted, so nothing hears it, and it is not a
## pulse (Listeners ignore it). Each ping fires Events.tracker_pinged, which the run's scan count
## (GameState.run_pulses, "SCANS" on the run summary) counts. One ping every tracker_cooldown_s.
## A boss that has on_tracker_hit gets that instead of on_pulse_hit (Boss: exposed_by "tracker").
## Sound hook: data/audio.json "motion_tracker_ping_sound" / "_volume_db" if the audio side adds
## them; until then the survey beacon's ping stands in.

signal pinged(found: int)

const GROUP: StringName = &"scanner_power"
const DATA_FILE: String = "characters"
const AUDIO_FILE: String = "audio"
const ENEMY_GROUP: StringName = &"enemy"
const HIT_METHOD: StringName = &"on_pulse_hit"
const TRACKER_HIT_METHOD: StringName = &"on_tracker_hit"
const SOUND_PATH: String = "res://assets/audio/sfx/%s.wav"
const SOUND_KEY: String = "motion_tracker_ping"
const FALLBACK_SOUND_KEY: String = "beacon_ping"
const SFX_BUS: StringName = &"SFX"
## Physics layer 1 (world): walls between the tracker and a contact, when it can't see through them.
const WORLD_MASK: int = 1
## The tracker reads at chest height, like the pulse.
const SENSOR_HEIGHT_M: float = 1.0

var range_m: float = 0.0
var cooldown_s: float = 0.0
var min_speed_mps: float = 0.0
var through_walls: bool = true
var cooldown_left: float = 0.0
## Pings so far, and the enemies the last one found (tests and HUD).
var pings: int = 0
var last_found: Array[Node3D] = []

var _player: Player
var _audio: AudioStreamPlayer


func setup(player: Player) -> void:
	_player = player
	add_to_group(GROUP)
	var key: String = player.character_id + ".tracker_"
	range_m = Data.num(DATA_FILE, key + "range_m")
	cooldown_s = Data.num(DATA_FILE, key + "cooldown_s")
	min_speed_mps = Data.num(DATA_FILE, key + "min_speed_mps")
	through_walls = Data.flag(DATA_FILE, key + "through_walls")
	_audio = AudioStreamPlayer.new()
	_audio.name = "TrackerSound"
	_audio.bus = SFX_BUS
	var sound_key: String = SOUND_KEY if Data.has_value(AUDIO_FILE, SOUND_KEY + "_sound") else FALLBACK_SOUND_KEY
	if Data.has_value(AUDIO_FILE, sound_key + "_sound"):
		_audio.stream = load(SOUND_PATH % Data.text(AUDIO_FILE, sound_key + "_sound")) as AudioStream
		_audio.volume_db = Data.num(AUDIO_FILE, sound_key + "_volume_db")
	add_child(_audio)


# --- scanner_power (docs/contracts.md): the lidar is not there at all ---

func uses_battery() -> bool:
	return false


func can_scan() -> bool:
	return false


func on_pulse_fired() -> void:
	pass


func on_focus_tick(_delta: float) -> void:
	pass


# --- The tracker ---

func is_ready() -> bool:
	return cooldown_left <= 0.0 and _player != null and not _player.dead


## Pings once if ready. Returns true if it pinged (even when nothing was moving).
func ping() -> bool:
	if not is_ready():
		return false
	cooldown_left = cooldown_s
	pings += 1
	last_found.clear()
	var origin: Vector3 = _player.global_position
	for node: Node in get_tree().get_nodes_in_group(ENEMY_GROUP):
		var enemy := node as Node3D
		if enemy == null or not is_moving(enemy) or not _in_range(enemy, origin):
			continue
		if enemy.has_method(TRACKER_HIT_METHOD):
			enemy.call(TRACKER_HIT_METHOD, enemy.global_position, origin)
		elif enemy.has_method(HIT_METHOD):
			enemy.call(HIT_METHOD, enemy.global_position, origin)
		last_found.append(enemy)
	if _audio.stream != null:
		_audio.play()
	pinged.emit(last_found.size())
	Events.tracker_pinged.emit(origin, last_found.size(), self)
	return true


## Whether `enemy` moves fast enough to show (its ground speed).
func is_moving(enemy: Node3D) -> bool:
	if not enemy is CharacterBody3D or bool(enemy.get(&"dead")):
		return false
	var v: Vector3 = (enemy as CharacterBody3D).velocity
	return Vector2(v.x, v.z).length() >= min_speed_mps


## "TRACKER [SPACE]", or "TRACKER 1" while it cools down.
func status_text() -> String:
	if cooldown_left > 0.0:
		return "TRACKER %d" % ceili(cooldown_left)
	return "TRACKER [SPACE]"


func _physics_process(delta: float) -> void:
	cooldown_left = maxf(cooldown_left - delta, 0.0)


func _in_range(enemy: Node3D, origin: Vector3) -> bool:
	var flat: Vector3 = enemy.global_position - origin
	flat.y = 0.0
	if flat.length() > range_m:
		return false
	if through_walls:
		return true
	var query := PhysicsRayQueryParameters3D.create(origin + Vector3.UP * SENSOR_HEIGHT_M,
		enemy.global_position + Vector3.UP * SENSOR_HEIGHT_M, WORLD_MASK)
	return _player.get_world_3d().direct_space_state.intersect_ray(query).is_empty()
