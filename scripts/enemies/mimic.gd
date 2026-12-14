class_name Mimic
extends Enemy
## Mimic (docs/05-enemies-director.md): shows up as wall dots until it moves. It tests whether you
## trust the map.
## - Disguised (it starts this way): it leaves the "enemy" group and joins "disguised"
##   (docs/contracts.md), so the pulse, the sweep and the gun treat it as world: white points, no
##   red tag, no blip, no damage, no EMP. Its PulseTag is in disguised mode too, for any scanner
##   that calls its hooks directly (the focus beam). It doesn't moan and ignores noises: it waits.
## - Reveal: when the player comes within reveal_radius_m with a clear line (or something hurts
##   it), it moves: back into "enemy", a short shriek (mimic_reveal.wav), and it hunts like
##   a Drifter, faster.
## - Disguise again: after redisguise_s standing idle (it lost you), it goes still and white again.
## Shape: a squat block, so its white points read as a crate or a pillar stub.
## Sound: its own placeholder voice (assets/audio/sfx/mimic_*.wav, tools/gen_sfx.py).
## Tuning: data/enemies.json "mimic".

const DISGUISED_GROUP: StringName = &"disguised"
const MOAN: AudioStream = preload("res://assets/audio/sfx/mimic_moan.wav")
const DEATH_CRY: AudioStream = preload("res://assets/audio/sfx/mimic_death.wav")
const ATTACK_SNARL: AudioStream = preload("res://assets/audio/sfx/mimic_attack.wav")
const DEATH_CRY_NAME: String = "MimicDeathCry"
const REVEAL_SHRIEK: AudioStream = preload("res://assets/audio/sfx/mimic_reveal.wav")
const VOICE_PREFIX: String = "mimic.voice."

var reveal_radius: float
var reveal_pitch: float
var redisguise_s: float

## Counters, for tests and debugging.
var reveals: int = 0
var disguises: int = 0

var _idle_left: float = 0.0


func _init() -> void:
	enemy_type = &"mimic"


func _ready() -> void:
	super()
	reveal_radius = _num("reveal_radius_m")
	reveal_pitch = _num("reveal_pitch")
	redisguise_s = _num("redisguise_s")
	disguise()


func is_disguised() -> bool:
	return state == State.DISGUISED


## Goes still and shows as wall: out of "enemy", into "disguised".
func disguise() -> void:
	if dead:
		return
	state = State.DISGUISED
	remove_from_group(ENEMY_GROUP)
	add_to_group(DISGUISED_GROUP)
	tag.set_disguised(true)
	voice.muted = true
	disguises += 1
	velocity.x = 0.0
	velocity.z = 0.0


## It moves, so it shows itself: back into "enemy", with a short shriek.
func reveal() -> void:
	if dead or state != State.DISGUISED:
		return
	remove_from_group(DISGUISED_GROUP)
	add_to_group(ENEMY_GROUP)
	tag.set_disguised(false)
	voice.muted = false
	voice.snarl_with(REVEAL_SHRIEK, reveal_pitch)
	reveals += 1
	state = State.IDLE
	_idle_left = redisguise_s


func take_damage(amount: float, hit_pos: Vector3, from: Vector3) -> void:
	reveal()
	super(amount, hit_pos, from)


func _build_voice() -> EnemyVoice:
	var v := EnemyVoice.new(self, DATA_FILE, VOICE_PREFIX, MOAN, ATTACK_SNARL, DEATH_CRY, DEATH_CRY_NAME)
	v.base_pitch = Data.num(DATA_FILE, VOICE_PREFIX + "base_pitch")
	return v


## Disguised, it waits for you: noises don't move it.
func _alert(origin: Vector3) -> bool:
	if state == State.DISGUISED:
		return false
	return super(origin)


func _think(delta: float) -> Vector3:
	if state == State.DISGUISED:
		var player: Player = _get_player()
		if player != null and not player.dead and _flat_distance_to(player.global_position) <= reveal_radius and _clear_line_to(player):
			reveal()
		return Vector3.ZERO
	var desired: Vector3 = super(delta)
	if state == State.IDLE:
		_idle_left -= delta
		if _idle_left <= 0.0:
			disguise()
			return Vector3.ZERO
	else:
		_idle_left = redisguise_s
	return desired


func _face_movement(delta: float) -> void:
	if state == State.DISGUISED:
		return
	super(delta)
