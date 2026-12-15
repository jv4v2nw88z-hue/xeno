class_name Listener
extends Enemy
## Listener (docs/05-enemies-director.md): blind and deaf to everything but pulses; it charges the
## source. It tests whether you choose silence over sight.
## - It hears only Events.pulse_emitted (within the pulse's noise radius x hearing_radius_mult, cut
##   to x hearing_occluded_mult through a wall, Enemy.can_hear),
##   and a Decoy's ping (hears_decoys), which pings like a pulse. Gunshots and other noises
##   (hears_noise off) and silent scans (the Floodlight: scan_started with no pulse_emitted) don't
##   reach it. The passive sweep doesn't wake it either (reacts_to_sweep off).
## - It never sees: no chase on sight. A pulse sends it charging at charge_speed_mps to where the
##   pulse started; a newer pulse re-aims the charge.
## - It attacks only what it runs into: if the player is within attack_range_m during the charge or
##   where it stops, it winds up and strikes. Otherwise it stops at the origin and waits.
## Shape: low and wide. Sound: its own placeholder voice (assets/audio/sfx/listener_*.wav).
## Tuning: data/enemies.json "listener".

const MOAN: AudioStream = preload("res://assets/audio/sfx/listener_moan.wav")
const DEATH_CRY: AudioStream = preload("res://assets/audio/sfx/listener_death.wav")
const ATTACK_SNARL: AudioStream = preload("res://assets/audio/sfx/listener_attack.wav")
const DEATH_CRY_NAME: String = "ListenerDeathCry"
const VOICE_PREFIX: String = "listener.voice."

var charge_speed: float
## Charges started, for tests and debugging.
var charges: int = 0


func _init() -> void:
	enemy_type = &"listener"


func _ready() -> void:
	super()
	charge_speed = _num("charge_speed_mps")
	Events.pulse_emitted.connect(_on_pulse_emitted)


## Blind: it never senses the player by sight.
func can_sense(_target: Player) -> bool:
	return false


func _build_voice() -> EnemyVoice:
	var v := EnemyVoice.new(self, DATA_FILE, VOICE_PREFIX, MOAN, ATTACK_SNARL, DEATH_CRY, DEATH_CRY_NAME)
	v.base_pitch = Data.num(DATA_FILE, VOICE_PREFIX + "base_pitch")
	return v


func _on_pulse_emitted(origin: Vector3, noise_radius: float, _source: Node) -> void:
	if dead or not can_hear(origin, noise_radius):
		return
	if _alert(origin):
		heard_count += 1


## Only a swing in progress keeps it from charging the newest pulse.
func _is_busy() -> bool:
	return state == State.WINDUP or state == State.RECOVERING


func _alert(origin: Vector3) -> bool:
	if dead or _is_busy():
		return false
	_growl()
	_go_to(origin)
	state = State.CHARGING
	charges += 1
	return true


func _speed() -> float:
	return charge_speed if state == State.CHARGING else move_speed


func _think(delta: float) -> Vector3:
	match state:
		State.CHARGING:
			if _player_in_range():
				_start_windup()
				return Vector3.ZERO
			return _investigate_velocity()
		State.WINDUP, State.RECOVERING:
			_tick_attack(delta)
	return Vector3.ZERO


## At the origin: swing if the player is right there, else wait.
func _arrived() -> void:
	if _player_in_range():
		_start_windup()
	else:
		state = State.IDLE


## Blind: after a swing it waits for the next pulse instead of following you.
func _after_attack() -> void:
	state = State.IDLE


func _player_in_range() -> bool:
	var player: Player = _get_player()
	return player != null and not player.dead and _flat_distance_to(player.global_position) <= attack_range


func _face_movement(delta: float) -> void:
	var facing: Vector3 = velocity
	if Vector2(facing.x, facing.z).length() < MIN_STEER_M:
		return
	rotation.y = rotate_toward(rotation.y, atan2(-facing.x, -facing.z), turn_speed_rad * delta)
