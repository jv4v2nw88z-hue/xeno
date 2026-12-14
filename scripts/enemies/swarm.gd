class_name Swarm
extends Enemy
## Swarm (docs/05-enemies-director.md): small, many, fragile. The director pours them in when the
## threat meter peaks (a surge). Each one knows roughly where the player is: every retarget_s it
## heads for the player's current position, and in sense range it chases and nips (a short
## wind-up, little damage). The crowd-clearing moment, not a stealth test.
## Sound: the Drifter's placeholder sounds, pitched well up (voice.base_pitch).
## Tuning: data/enemies.json "swarm".

const MOAN: AudioStream = preload("res://assets/audio/sfx/drifter_moan.wav")
const DEATH_CRY: AudioStream = preload("res://assets/audio/sfx/drifter_death.wav")
const ATTACK_SNARL: AudioStream = preload("res://assets/audio/sfx/drifter_attack.wav")
const DEATH_CRY_NAME: String = "SwarmDeathCry"
const VOICE_PREFIX: String = "swarm.voice."

var retarget_s: float
var _retarget_left: float = 0.0


func _init() -> void:
	enemy_type = &"swarm"


func _ready() -> void:
	super()
	retarget_s = _num("retarget_s")


func _build_voice() -> EnemyVoice:
	var v := EnemyVoice.new(self, DATA_FILE, VOICE_PREFIX, MOAN, ATTACK_SNARL, DEATH_CRY, DEATH_CRY_NAME)
	v.base_pitch = Data.num(DATA_FILE, VOICE_PREFIX + "base_pitch")
	return v


func _think(delta: float) -> Vector3:
	if state == State.IDLE or state == State.INVESTIGATING:
		_retarget_left -= delta
		if _retarget_left <= 0.0:
			_retarget_left = retarget_s
			var player: Player = _get_player()
			if player != null and not player.dead:
				_go_to(player.global_position)
				state = State.INVESTIGATING
	return super(delta)
