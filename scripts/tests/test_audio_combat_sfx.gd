extends XenoTestScene
## Test: kill and gun sounds (tools/gen_combat_sfx.py, SoundSet). Every enemy type has three death
## cries of its own and every character's gun three shots of its own; each plays one at random,
## never the same twice in a row; no two sounds in the game are the same file or the same audio.
## Play (F6): every enemy stands in a row east of you, frozen. Shoot them (left mouse) and listen:
## each kind dies with its own cry. Press 1-4 to switch to each character's gun and fire.

const SETTLE_FRAMES: int = 5
const VARIANTS: int = 3
const CRY_PITCH: float = 1.0
const ROW_START := Vector3(30.0, 0.0, -30.0)
const ROW_STEP := Vector3(6.0, 0.0, 0.0)
const SCENES: Array[String] = [
	"res://scenes/enemies/drifter.tscn",
	"res://scenes/enemies/stalker.tscn",
	"res://scenes/enemies/mimic.tscn",
	"res://scenes/enemies/listener.tscn",
	"res://scenes/enemies/swarm.tscn",
	"res://scenes/enemies/sponge.tscn",
	"res://scenes/enemies/boss_act1.tscn",
	"res://scenes/enemies/boss_act2.tscn",
	"res://scenes/enemies/boss_act3.tscn",
	"res://scenes/enemies/boss_act4.tscn",
]
const CHARACTERS: Array[String] = ["warden_7", "ines_varga", "okafor", "subject_9"]
const SWITCH_KEYS: Array[Key] = [KEY_1, KEY_2, KEY_3, KEY_4]

var _enemies: Array[Enemy] = []
## Every sound path seen so far, and a hash of each one's audio, to catch copies.
var _paths: Dictionary = {}
var _audio: Dictionary = {}

@onready var _player: Player = $Player


func setup() -> void:
	for i: int in SCENES.size():
		var enemy := (load(SCENES[i]) as PackedScene).instantiate() as Enemy
		add_child(enemy)
		enemy.global_position = ROW_START + ROW_STEP * i
		enemy.set_physics_process(false)
		_enemies.append(enemy)


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed:
		return
	var i: int = SWITCH_KEYS.find(key.keycode)
	if i >= 0:
		_player.gun.load_weapon(Data.text("characters", CHARACTERS[i] + ".starting_weapon"))


func run_checks() -> void:
	await wait_physics_frames(SETTLE_FRAMES)

	# Death cries.
	var types: Array = Data.section("audio", "death_cries").keys()
	for enemy: Enemy in _enemies:
		var type: String = String(enemy.enemy_type)
		types.erase(type)
		var rand := enemy.voice.death_stream() as AudioStreamRandomizer
		check(rand != null and rand.streams_count == VARIANTS, "%s dies with one of %d cries" % [type, VARIANTS])
		if rand == null:
			continue
		check(rand.playback_mode == AudioStreamRandomizer.PLAYBACK_RANDOM_NO_REPEATS, "%s never repeats a cry twice in a row" % type)
		_check_own_sounds(rand, "death/" + type, type)
	check(types.is_empty(), "every death_cries entry belongs to an enemy in the game (left over: %s)" % str(types))
	var drifter: Enemy = _enemies[0]
	var boss: Enemy = _enemies[SCENES.size() - 1]
	var twin := (load(SCENES[0]) as PackedScene).instantiate() as Enemy
	add_child(twin)
	twin.global_position = ROW_START - ROW_STEP
	twin.set_physics_process(false)
	check(twin.voice.death_stream() == drifter.voice.death_stream(), "two Drifters share one set, so neither repeats the other's last cry")
	twin.queue_free()
	await get_tree().process_frame
	var before: int = get_child_count()
	boss.voice.death_cry(boss.global_position)
	var cry := get_child(get_child_count() - 1) as AudioStreamPlayer3D
	check(get_child_count() == before + 1 and cry != null and cry.stream == boss.voice.death_stream(), "a boss's cry plays its set")
	check(cry != null and is_equal_approx(cry.pitch_scale, CRY_PITCH), "at its own pitch, not the boss's base_pitch")
	if cry != null:
		cry.queue_free()

	# Gun sounds.
	var shot := _player.gun.get_node("ShotSound") as AudioStreamPlayer
	for character: String in CHARACTERS:
		var weapon: String = Data.text("characters", character + ".starting_weapon")
		_player.gun.load_weapon(weapon)
		var rand := shot.stream as AudioStreamRandomizer
		check(rand != null and rand.streams_count == VARIANTS, "%s's %s fires one of %d shots" % [character, weapon, VARIANTS])
		if rand == null:
			continue
		check(rand.playback_mode == AudioStreamRandomizer.PLAYBACK_RANDOM_NO_REPEATS, "%s never repeats a shot twice in a row" % weapon)
		check(is_equal_approx(shot.volume_db, Data.num("weapons", weapon + ".sound_volume_db")), "%s plays at its sound_volume_db" % weapon)
		_check_own_sounds(rand, "weapons/" + weapon, weapon)
	_player.gun.load_weapon(Data.text("characters", CHARACTERS[0] + ".starting_weapon"))


## The set's streams are this owner's files (prefix_1..3), loaded, and no copy of any other sound.
func _check_own_sounds(rand: AudioStreamRandomizer, prefix: String, owner: String) -> void:
	var own: bool = true
	var unique: bool = true
	for i: int in rand.streams_count:
		var stream := rand.get_stream(i) as AudioStreamWAV
		if stream == null or not stream.resource_path.ends_with("%s_%d.wav" % [prefix, i + 1]):
			own = false
			continue
		var key: int = hash(stream.data)
		if _paths.has(stream.resource_path) or _audio.has(key):
			unique = false
		_paths[stream.resource_path] = owner
		_audio[key] = owner
	check(own, "%s's sounds are its own files (%s_1..%d)" % [owner, prefix, VARIANTS])
	check(unique, "%s's sounds are unlike every other sound" % owner)
