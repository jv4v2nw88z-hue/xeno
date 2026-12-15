class_name Swarm
extends Enemy
## Swarm (docs/05-enemies-director.md): small, many, fragile. The director pours them in when the
## threat meter peaks (a surge). Each one knows roughly where the player is: every retarget_s it
## heads for the player's current position, off by retarget_error_per_m x the distance (at most
## retarget_error_max_m), and in sense range it chases and nips (a short wind-up, little damage).
## As a pack (PackTactics, "swarm.pack") some come straight, some swing round the sides and some
## run for where the player is heading, so a crowd surrounds you instead of queueing.
## The crowd-clearing moment, not a stealth test.
## Sound: its own placeholder voice (assets/audio/sfx/swarm_*.wav, tools/gen_sfx.py).
## Tuning: data/enemies.json "swarm".

const MOAN: AudioStream = preload("res://assets/audio/sfx/swarm_moan.wav")
const DEATH_CRY: AudioStream = preload("res://assets/audio/sfx/swarm_death.wav")
const ATTACK_SNARL: AudioStream = preload("res://assets/audio/sfx/swarm_attack.wav")
const DEATH_CRY_NAME: String = "SwarmDeathCry"
const VOICE_PREFIX: String = "swarm.voice."

var retarget_s: float
var retarget_error_per_m: float
var retarget_error_max: float
var _retarget_left: float = 0.0


func _init() -> void:
	enemy_type = &"swarm"


func _ready() -> void:
	super()
	retarget_s = _num("retarget_s")
	retarget_error_per_m = _num("retarget_error_per_m")
	retarget_error_max = _num("retarget_error_max_m")


func _build_voice() -> EnemyVoice:
	var v := EnemyVoice.new(self, DATA_FILE, VOICE_PREFIX, MOAN, ATTACK_SNARL, DEATH_CRY, DEATH_CRY_NAME)
	v.base_pitch = Data.num(DATA_FILE, VOICE_PREFIX + "base_pitch")
	return v


func _think(delta: float) -> Vector3:
	if state == State.IDLE or state == State.INVESTIGATING or state == State.SEARCHING:
		_retarget_left -= delta
		if _retarget_left <= 0.0:
			_retarget_left = retarget_s
			var player: Player = _get_player()
			if player != null and not player.dead:
				_go_to(_on_navmesh(rough_goal(player)))
				state = State.INVESTIGATING
	return super(delta)


## Where it heads for: its pack goal around the player, off by an error that grows with distance.
func rough_goal(player: Player) -> Vector3:
	var goal: Vector3 = pack.goal(player.global_position, player.velocity, global_position, _speed())
	var error: float = minf(_flat_distance_to(player.global_position) * retarget_error_per_m, retarget_error_max)
	var angle: float = randf() * TAU
	return goal + Vector3(cos(angle), 0.0, sin(angle)) * error * sqrt(randf())
