class_name Echolocation
extends Node
## Subject 9's echolocation (docs/04-characters.md: "every gunshot and shout is a free pulse").
## PLACEHOLDER design: numbers in data/characters.json "<id>.echo_*" and "<id>.pulse".
##
## It is the player's scanner_power node (docs/contracts.md): uses_battery() is false, so her
## pulses (her shout, on the pulse key) cost no battery. With echo_on_gunshot, every shot of her
## gun is a pulse too, from where she stands: the cooldown is skipped, but two echoes are at least
## echo_min_interval_s apart. Her pulse rules (shorter range, sparser, quicker to fade) are in
## "<id>.pulse". The focus beam is not part of her kit's design; with no battery cost it is free
## for now (an open question).
## Her shout still plays the usual ping for now; a shout of her own is a sound for the audio side.

signal echoed()

const GROUP: StringName = &"scanner_power"
const DATA_FILE: String = "characters"

var on_gunshot: bool = false
var min_interval_s: float = 0.0
## Gunshots that became pulses, and pulses fired in all (tests).
var gunshot_echoes: int = 0
var pulses: int = 0

var _player: Player
var _since_echo: float = INF


func setup(player: Player) -> void:
	_player = player
	add_to_group(GROUP)
	var key: String = player.character_id + ".echo_"
	on_gunshot = Data.flag(DATA_FILE, key + "on_gunshot")
	min_interval_s = Data.num(DATA_FILE, key + "min_interval_s")
	player.gun.shot_fired.connect(_on_shot_fired)


# --- scanner_power (docs/contracts.md) ---

func uses_battery() -> bool:
	return false


func can_scan() -> bool:
	return true


func on_pulse_fired() -> void:
	pulses += 1
	_since_echo = 0.0


func on_focus_tick(_delta: float) -> void:
	pass


func _physics_process(delta: float) -> void:
	_since_echo += delta


func _on_shot_fired(_from: Vector3, _to: Vector3, _hit_enemy: bool) -> void:
	if not on_gunshot or _player == null or _player.dead or _since_echo < min_interval_s:
		return
	var emitter: PulseEmitter = _player.emitter
	var skip: bool = emitter.ignore_cooldown
	emitter.ignore_cooldown = true
	var fired: bool = emitter.try_pulse()
	emitter.ignore_cooldown = skip
	if fired:
		gunshot_echoes += 1
		echoed.emit()
