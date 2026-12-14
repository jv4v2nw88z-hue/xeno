class_name Abilities
extends Node
## The character's ability on the "ability" input (Q / LB), picked by data/characters.json
## "<character>.ability" (docs/04-characters.md):
##   overclock (WARDEN-7): the next overclock_pulses pulses cost no heat and cool down in only
##     overclock_pulse_cooldown_s. They must be used within overclock_window_s.
##   survey_beacon (Ines Varga): drops a SurveyBeacon where she stands; it pulses on its own and
##     draws enemies to it.
## The design says "once per room"; until rooms exist it recharges in ability_recharge_s
## (reset_recharge() is the hook for room changes).
## Child of the Player; the player calls setup() once its character is known.

signal ability_used(kind: String)
signal ability_ended(kind: String)

const DATA_FILE: String = "characters"
const OVERCLOCK: String = "overclock"
const SURVEY_BEACON: String = "survey_beacon"
const SOUND_PATH: String = "res://assets/audio/sfx/%s.wav"
const AUDIO_FILE: String = "audio"
const SFX_BUS: StringName = &"SFX"

## Which ability this character has ("" for none).
var kind: String = ""
var recharge_s: float = 0.0
## Seconds until the ability can be used again.
var recharge_left: float = 0.0
var uses: int = 0

## Overclock state.
var overclock_active: bool = false
var overclock_pulses: int = 0
var overclock_cooldown_s: float = 0.0
var overclock_window_s: float = 0.0
var _window_left: float = 0.0

## Survey beacons dropped so far, and the latest one (null once it is gone).
var beacons_dropped: int = 0
var last_beacon: SurveyBeacon

var _player: Player
var _audio: AudioStreamPlayer


func setup(player: Player) -> void:
	_player = player
	var key: String = player.character_id + "."
	kind = Data.text(DATA_FILE, key + "ability")
	recharge_s = Data.num(DATA_FILE, key + "ability_recharge_s")
	if kind == OVERCLOCK:
		overclock_pulses = Data.integer(DATA_FILE, key + "overclock_pulses")
		overclock_cooldown_s = Data.num(DATA_FILE, key + "overclock_pulse_cooldown_s")
		overclock_window_s = Data.num(DATA_FILE, key + "overclock_window_s")
	_audio = AudioStreamPlayer.new()
	_audio.name = "AbilitySound"
	_audio.bus = SFX_BUS
	if Data.has_value(AUDIO_FILE, "ability_%s_sound" % kind):
		_audio.stream = load(SOUND_PATH % Data.text(AUDIO_FILE, "ability_%s_sound" % kind)) as AudioStream
		_audio.volume_db = Data.num(AUDIO_FILE, "ability_%s_volume_db" % kind)
	add_child(_audio)


func is_ready() -> bool:
	return not kind.is_empty() and recharge_left <= 0.0 and not is_active()


func is_active() -> bool:
	return overclock_active


## Uses the ability if it is ready. Returns true if it did something.
func try_use() -> bool:
	if _player == null or _player.dead or not is_ready():
		return false
	var used: bool = false
	match kind:
		OVERCLOCK:
			used = _start_overclock()
		SURVEY_BEACON:
			used = _drop_beacon()
	if not used:
		return false
	uses += 1
	recharge_left = recharge_s
	if _audio.stream != null:
		_audio.play()
	ability_used.emit(kind)
	return true


## A new room: the ability is ready again ("once per room").
func reset_recharge() -> void:
	recharge_left = 0.0


## "OVERCLOCK READY [Q]", "OVERCLOCK x3" while running, "OVERCLOCK 42" while recharging.
func status_text() -> String:
	if kind.is_empty():
		return ""
	var label: String = kind.replace("_", " ").to_upper()
	if overclock_active:
		return "%s x%d" % [label, _player.heat.free_pulses if _player.heat != null else 0]
	if recharge_left > 0.0:
		return "%s %d" % [label, ceili(recharge_left)]
	return "%s READY [Q]" % label


func _physics_process(delta: float) -> void:
	if overclock_active:
		_window_left -= delta
		var heat: ScannerHeat = _player.heat
		if _window_left <= 0.0 or heat == null or heat.free_pulses <= 0:
			_end_overclock()
	elif recharge_left > 0.0:
		recharge_left = maxf(recharge_left - delta, 0.0)


func _start_overclock() -> bool:
	var heat: ScannerHeat = _player.heat
	# Overclock needs a heat scanner that is running.
	if heat == null or not heat.can_scan():
		return false
	heat.start_free_pulses(overclock_pulses)
	overclock_active = true
	_window_left = overclock_window_s
	_player.refresh_overcharge()
	return true


func _drop_beacon() -> bool:
	var beacon := SurveyBeacon.new()
	beacons_dropped += 1
	beacon.name = "SurveyBeacon%d" % beacons_dropped
	beacon.setup(_player.character_id)
	get_tree().current_scene.add_child(beacon)
	beacon.global_position = _player.global_position
	last_beacon = beacon
	return true


func _end_overclock() -> void:
	overclock_active = false
	if _player.heat != null:
		_player.heat.end_free_pulses()
	_player.refresh_overcharge()
	ability_ended.emit(OVERCLOCK)
