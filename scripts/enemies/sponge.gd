class_name Sponge
extends Enemy
## Sponge (docs/05-enemies-director.md): absorbs pulses and stays hidden; only light or the focus
## beam shows it. It tests whether you use flares and fire instead of the pulse.
## - Absorbs: it is in group "pulse_absorber" (docs/contracts.md). A loud pulse's rays stop on it and
##   leave no point (PulseEmitter), and so do the passive sweep's (PassiveSweep): no red tag, no
##   blip, no Events.enemy_tagged. All you see is a hole in the wall dots where it stands.
## - Light shows it: a silent scan (the Floodlight) tags it red like any enemy (on_pulse_hit), and so
##   does the focus beam (on_focus_hit).
## - Fire shows it: a bullet that hits it lights its whole body for a moment (reveal_on_hit_points
##   over reveal_on_hit_lifetime_s), so you can see what you are shooting at.
## - It feeds on pulses: a pulse that reaches it (absorbed) sends it to where the pulse started,
##   through walls, once per pulse. Otherwise it hunts like a slow Drifter (hears noise, sees you up
##   close, winds up and strikes; its strike flash shows its body).
## Shape: a wide, low lump. Health by size (decisions.md): the biggest body, the most health.
## Sound: placeholder, the Drifter's sounds pitched down (sponge.voice.base_pitch); swap in its own
## files (assets/audio/sfx/sponge_*.wav) when the audio pass makes them.
## Tuning: data/enemies.json "sponge".

const MOAN: AudioStream = preload("res://assets/audio/sfx/drifter_moan.wav")
const DEATH_CRY: AudioStream = preload("res://assets/audio/sfx/drifter_death.wav")
const ATTACK_SNARL: AudioStream = preload("res://assets/audio/sfx/drifter_attack.wav")
const DEATH_CRY_NAME: String = "SpongeDeathCry"
const VOICE_PREFIX: String = "sponge.voice."

var reveal_on_hit_points: int
var reveal_on_hit_lifetime: float

## Counters, for tests and debugging: rays soaked up, pulses that reached it, bullet reveals.
var absorbed_hits: int = 0
var pulses_absorbed: int = 0
var hit_reveals: int = 0

## Set by the first absorbed ray of a pulse; cleared when the next scan starts.
var _fed_this_pulse: bool = false


func _init() -> void:
	enemy_type = &"sponge"


func _ready() -> void:
	super()
	add_to_group(PulseEmitter.ABSORBER_GROUP)
	reveal_on_hit_points = _int("reveal_on_hit_points")
	reveal_on_hit_lifetime = _num("reveal_on_hit_lifetime_s")
	Events.scan_started.connect(_on_scan_started)


## Called by PulseEmitter for every loud-pulse ray it soaks up (no point is drawn).
func on_pulse_absorbed(_world_pos: Vector3, origin: Vector3) -> void:
	absorbed_hits += 1
	if _fed_this_pulse:
		return
	_fed_this_pulse = true
	pulses_absorbed += 1
	_scanned_by(origin)
	_alert(origin)


## A bullet lights it: the whole body flashes, then it takes the hit as usual.
func take_damage(amount: float, hit_pos: Vector3, from: Vector3) -> void:
	if not dead:
		var cloud := get_tree().get_first_node_in_group(PointCloud.GROUP) as PointCloud
		if tag.paint_shell_world(cloud, reveal_on_hit_points, reveal_on_hit_lifetime, 0.0) > 0:
			hit_reveals += 1
	super(amount, hit_pos, from)


func _build_voice() -> EnemyVoice:
	var v := EnemyVoice.new(self, DATA_FILE, VOICE_PREFIX, MOAN, ATTACK_SNARL, DEATH_CRY, DEATH_CRY_NAME)
	v.base_pitch = Data.num(DATA_FILE, VOICE_PREFIX + "base_pitch")
	return v


func _on_scan_started(_origin: Vector3, _source: Node) -> void:
	_fed_this_pulse = false
