class_name Drifter
extends Enemy
## Drifter (docs/05-enemies-director.md): slow and shambling, comes in groups. Pulse, then move:
## a noise in earshot (a pulse, a gunshot, a decoy) sends it to where the noise started, not to
## where the player is now. The passive sweep gives you away to a Drifter it paints (only within
## the sweep's reach, with nothing in between): it growls and walks to where you stood. Turn the
## sweep off to sneak. Up close it senses you without a sound and shuffles straight at you, winds
## up with a rising snarl and strikes; step back during the wind-up to dodge, or shoot it to cancel
## the strike. Everything above is the shared Enemy behaviour; the Drifter adds only its numbers
## and its voice.
## Sound (placeholder, 3D, heard from the player): a moan every few seconds, a higher growl when it
## hears a noise, a death cry that outlives the body. Often heard before it is seen.
## Tuning: data/enemies.json "drifter"; sound in data/audio.json (drifter_*).

const AUDIO_FILE: String = "audio"
const AUDIO_PREFIX: String = "drifter_"
const MOAN: AudioStream = preload("res://assets/audio/sfx/drifter_moan.wav")
const DEATH_CRY: AudioStream = preload("res://assets/audio/sfx/drifter_death.wav")
const ATTACK_SNARL: AudioStream = preload("res://assets/audio/sfx/drifter_attack.wav")
const DEATH_CRY_NAME: String = "DrifterDeathCry"


func _init() -> void:
	enemy_type = &"drifter"


func _build_voice() -> EnemyVoice:
	return EnemyVoice.new(self, AUDIO_FILE, AUDIO_PREFIX, MOAN, ATTACK_SNARL, DEATH_CRY, DEATH_CRY_NAME)
