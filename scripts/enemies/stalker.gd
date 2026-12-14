class_name Stalker
extends Enemy
## Stalker (docs/05-enemies-director.md): fast, hunts alone, tall and thin. It tests whether you
## pulse again or run.
## - Hunting: it hears noises like a Drifter but further (hearing_radius_mult), sees you further
##   (sense_radius_m), and when it has nothing to go on it heads for roughly where you are every
##   hunt_interval_s (within hunt_error_m), so standing still in the dark is never quite safe.
## - Freeze: any scan that touches it (pulse, passive sweep, focus beam) stops it dead for freeze_s.
##   It can't be frozen again for refreeze_cooldown_s after that, so a held focus beam can't pin it.
## - Lunge: when the freeze ends, if you are within lunge_trigger_m with a clear line, it dashes at
##   where you stood at lunge_speed_mps for up to lunge_max_s and strikes the moment you are in
##   reach (no wind-up: the freeze was the wind-up). Side-step to dodge. If you got away, it goes to
##   where the scan came from.
## Sound: its own placeholder voice (assets/audio/sfx/stalker_*.wav, tools/gen_sfx.py).
## Tuning: data/enemies.json "stalker".

const MOAN: AudioStream = preload("res://assets/audio/sfx/stalker_moan.wav")
const DEATH_CRY: AudioStream = preload("res://assets/audio/sfx/stalker_death.wav")
const ATTACK_SNARL: AudioStream = preload("res://assets/audio/sfx/stalker_attack.wav")
const DEATH_CRY_NAME: String = "StalkerDeathCry"
const VOICE_PREFIX: String = "stalker.voice."

var freeze_s: float
var refreeze_cooldown_s: float
var lunge_trigger: float
var lunge_speed: float
var lunge_max_s: float
var hunt_interval_s: float
var hunt_error: float

## Counters, for tests and debugging.
var freezes: int = 0
var lunges: int = 0
var hunts: int = 0
## Seconds before a scan can freeze it again.
var freeze_cooldown_left: float = 0.0

var _scan_origin: Vector3 = Vector3.ZERO
var _lunge_dir: Vector3 = Vector3.ZERO
## Seconds until it next heads for roughly where the player is (while idle).
var hunt_left: float = 0.0


func _init() -> void:
	enemy_type = &"stalker"


func _ready() -> void:
	super()
	freeze_s = _num("freeze_s")
	refreeze_cooldown_s = _num("refreeze_cooldown_s")
	lunge_trigger = _num("lunge_trigger_m")
	lunge_speed = _num("lunge_speed_mps")
	lunge_max_s = _num("lunge_max_s")
	hunt_interval_s = _num("hunt_interval_s")
	hunt_error = _num("hunt_error_m")
	hunt_left = hunt_interval_s


func is_frozen() -> bool:
	return state == State.FROZEN


func _build_voice() -> EnemyVoice:
	var v := EnemyVoice.new(self, DATA_FILE, VOICE_PREFIX, MOAN, ATTACK_SNARL, DEATH_CRY, DEATH_CRY_NAME)
	v.base_pitch = Data.num(DATA_FILE, VOICE_PREFIX + "base_pitch")
	return v


func _is_busy() -> bool:
	return super() or state == State.FROZEN or state == State.LUNGING


func _on_scanned(origin: Vector3) -> void:
	if dead or state == State.FROZEN or state == State.LUNGING or freeze_cooldown_left > 0.0:
		return
	if state == State.WINDUP:
		voice.stop_snarl()
	state = State.FROZEN
	_state_left = freeze_s
	_scan_origin = origin
	freezes += 1
	# Stop dead, not after the deceleration catches up.
	velocity.x = 0.0
	velocity.z = 0.0


func _think(delta: float) -> Vector3:
	freeze_cooldown_left = maxf(freeze_cooldown_left - delta, 0.0)
	match state:
		State.FROZEN:
			_state_left -= delta
			if _state_left <= 0.0:
				_end_freeze()
			return Vector3.ZERO
		State.LUNGING:
			return _lunge_velocity(delta)
		State.IDLE:
			_tick_hunt(delta)
	return super(delta)


func _end_freeze() -> void:
	freeze_cooldown_left = refreeze_cooldown_s
	var player: Player = _get_player()
	if player != null and not player.dead and _flat_distance_to(player.global_position) <= lunge_trigger and _clear_line_to(player):
		_start_lunge(player)
		return
	# You got away: it goes to where the scan came from.
	_go_to(_scan_origin)
	state = State.INVESTIGATING


func _start_lunge(player: Player) -> void:
	var to_player: Vector3 = player.global_position - global_position
	to_player.y = 0.0
	_lunge_dir = to_player.normalized()
	state = State.LUNGING
	_state_left = lunge_max_s
	lunges += 1
	attacks_started += 1
	voice.snarl()
	velocity.x = _lunge_dir.x * lunge_speed
	velocity.z = _lunge_dir.z * lunge_speed


## Dashes along the committed line; strikes the moment the player is in reach, or at the end.
func _lunge_velocity(delta: float) -> Vector3:
	_state_left -= delta
	var player: Player = _get_player()
	var in_reach: bool = player != null and not player.dead and _flat_distance_to(player.global_position) <= attack_reach
	if in_reach or _state_left <= 0.0:
		_strike()
		state = State.RECOVERING
		_state_left = attack_recover
		return Vector3.ZERO
	return _lunge_dir * lunge_speed


## With nothing to go on, it heads for roughly where you are now and then.
func _tick_hunt(delta: float) -> void:
	hunt_left -= delta
	if hunt_left > 0.0:
		return
	hunt_left = hunt_interval_s
	var player: Player = _get_player()
	if player == null or player.dead:
		return
	var angle: float = randf() * TAU
	var offset := Vector3(cos(angle), 0.0, sin(angle)) * hunt_error * sqrt(randf())
	_go_to(player.global_position + offset)
	state = State.INVESTIGATING
	hunts += 1


func _face_movement(delta: float) -> void:
	if state == State.FROZEN:
		return
	super(delta)
