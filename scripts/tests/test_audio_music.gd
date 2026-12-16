extends XenoTestScene
## Test: the Music autoload (scripts/audio/music.gd, data/music.json). One looping cue at a time,
## crossfaded, kept across scenes; the cue follows the scene, the floor (act or boss), a boss's
## death, the loadout and the run's end; driven cues take their stem gains from a driver
## (MusicDirector) and play their bed alone without one; each pulse ducks the music.
## Play (F6): keys 1-9 and 0, -, = play each cue in turn (title, hub, act_1..act_4, boss_1..boss_4,
## loadout, ending, run_over); T steps the stand-in threat (bed, +tension, +danger); P fires a
## pulse to hear the duck.

const SPARE_FRAMES: int = 6
const PULSE_RADIUS_M: float = 10.0
const FIRST_FLOOR: String = "pump_halls_01"
const BOSS_FLOOR: String = "pump_halls_boss"
const LAST_FLOOR: String = "cavern_03"
const ACT_2_FLOOR: String = "crew_quarters_01"
const TITLE_SCENE: String = "res://scenes/ui/title_screen.tscn"
const HUB_SCENE: String = "res://scenes/hub/hub.tscn"
const RUN_SCENE: String = "res://scenes/run/run_pump_halls_01.tscn"
const SANDBOX_CUES: PackedStringArray = ["title", "hub", "act_1", "act_2", "act_3", "act_4", "boss_1", "boss_2", "boss_3", "boss_4", "loadout", "ending", "run_over"]
const SANDBOX_KEYS: Array[Key] = [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9, KEY_0, KEY_MINUS, KEY_EQUAL, KEY_BACKSPACE]
const SANDBOX_THREAT_KEY: Key = KEY_T
const SANDBOX_PULSE_KEY: Key = KEY_P
## Stand-in threat steps for the sandbox: bed, bed + tension, all three.
const SANDBOX_LAYERS: Array = [[1.0, 0.0, 0.0], [1.0, 1.0, 0.0], [1.0, 1.0, 1.0]]

var _threat_step: int = 0


func setup() -> void:
	Music.play("act_1")
	Music.set_layers(PackedFloat32Array(SANDBOX_LAYERS[0]))


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	var index: int = SANDBOX_KEYS.find(key.physical_keycode)
	if index >= 0:
		Music.play(SANDBOX_CUES[index])
	elif key.physical_keycode == SANDBOX_THREAT_KEY:
		_threat_step = (_threat_step + 1) % SANDBOX_LAYERS.size()
		Music.set_layers(PackedFloat32Array(SANDBOX_LAYERS[_threat_step]))
	elif key.physical_keycode == SANDBOX_PULSE_KEY:
		Events.pulse_emitted.emit(Vector3.ZERO, PULSE_RADIUS_M, self)


## Music fades in _process (real time, also while paused), so the checks wait in process frames:
## `seconds` of real time, then a few frames more.
func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout
	for i: int in SPARE_FRAMES:
		await get_tree().process_frame


func run_checks() -> void:
	Music.release_layers()
	var crossfade: float = Data.num("music", "crossfade_s")
	var stems: PackedStringArray = Data.texts("music", "stems")

	# The autoload: on the root, beside the scenes, so a scene change keeps it; plays while paused.
	check(Music.get_parent() == get_tree().root, "Music is an autoload on the root, so it outlives scene changes")
	check(Music.process_mode == Node.PROCESS_MODE_ALWAYS, "it keeps fading while the game is paused (menus, loadout)")

	# Every cue's stems load as looping Ogg streams.
	var cues: Dictionary = Data.section("music", "cues")
	var missing: PackedStringArray = PackedStringArray()
	var dir: String = Data.text("music", "dir")
	for cue_id: String in cues:
		for stem: String in Data.texts("music", "cues.%s.stems" % cue_id):
			var stream := load(dir + "%s_%s.ogg" % [cue_id, stem]) as AudioStreamOggVorbis
			if stream == null or stream.get_length() <= 0.0 or not stems.has(stem) or not Data.has_value("music", "cues.%s.volume_db.%s" % [cue_id, stem]):
				missing.append("%s_%s" % [cue_id, stem])
	check(missing.is_empty(), "every cue's stems load and have a volume (%d cues; missing: %s)" % [cues.size(), ", ".join(missing)])
	check(cues.size() == SANDBOX_CUES.size(), "there are %d cues: title, hub, 4 acts, 4 bosses, loadout, ending, run over" % SANDBOX_CUES.size())

	# Which cue goes where.
	check(Music.cue_for_scene(TITLE_SCENE) == "title" and Music.cue_for_scene(HUB_SCENE) == "hub", "the title and hub scenes start their own cues")
	check(Music.cue_for_scene(RUN_SCENE) == "", "a run scene starts none (its floors pick)")
	check(Music.cue_for_floor(FIRST_FLOOR) == "act_1" and Music.cue_for_floor(ACT_2_FLOOR) == "act_2", "an act floor plays its act's cue")
	check(Music.cue_for_floor(BOSS_FLOOR) == "boss_1" and Music.cue_for_floor(LAST_FLOOR) == "boss_4", "a boss floor plays its act's boss cue")

	# A crossfade: hub to title, both decks for a moment, then one.
	Music.play("hub", 0.0)
	await _wait(0.0)
	check(Music.cue == "hub" and Music.deck_count() == 1, "a cue plays alone once its fade is done")
	var deck := Music.current_deck()
	var ok: bool = deck != null and deck.players.size() == 1
	if ok:
		var player: AudioStreamPlayer = deck.players[0]
		ok = player.bus == &"Music" and player.playing and (player.stream as AudioStreamOggVorbis).loop
	check(ok, "its stem plays as a loop on the Music bus")
	var started: int = Music.cues_started
	Music.play("hub")
	check(Music.cues_started == started, "playing the cue already on changes nothing")
	Music.play("title", crossfade)
	await get_tree().create_timer(crossfade * 0.5, true, false, true).timeout
	check(Music.deck_count() == 2, "during a crossfade both cues play")
	await _wait(crossfade * 0.5)
	check(Music.deck_count() == 1 and Music.cue == "title" and is_equal_approx(Music.current_deck().fade, 1.0), "after crossfade_s (%.1f s) only the new cue is left, at full" % crossfade)

	# A floor of the run: a driven cue. Without a driver it plays its bed alone.
	Events.floor_entered.emit(FIRST_FLOOR)
	await _wait(crossfade)
	check(Music.cue == "act_1" and Music.is_driven(Music.cue), "entering a floor plays its act cue")
	check(Music.audible_stems() == 1 and Music.stem_gain(0) > 0.99, "a driven cue with no driver plays its bed alone")
	Music.set_layers(PackedFloat32Array([1.0, 1.0, 1.0]))
	await _wait(0.0)
	check(Music.audible_stems() == stems.size(), "a driver can bring in every stem")
	Music.set_layers(PackedFloat32Array([1.0, 0.0, 0.0]))
	await _wait(0.0)
	check(Music.audible_stems() == 1, "and take them out")
	Music.play_if_idle("act_2")
	check(Music.cue == "act_1", "play_if_idle leaves a playing run cue alone")

	# The duck under a pulse.
	var duck_gain: float = db_to_linear(Data.num("music", "duck_db"))
	Events.pulse_emitted.emit(Vector3.ZERO, PULSE_RADIUS_M, self)
	await _wait(Data.num("music", "duck_attack_s"))
	check(is_equal_approx(Music.duck, duck_gain), "a pulse ducks the music by duck_db (%.1f dB)" % Data.num("music", "duck_db"))
	await _wait(Data.num("music", "duck_hold_s") + Data.num("music", "duck_release_s"))
	check(is_equal_approx(Music.duck, 1.0), "and it comes back after the hold and release")
	Events.tracker_pinged.emit(Vector3.ZERO, 0, self)
	await _wait(Data.num("music", "duck_attack_s"))
	check(Music.duck < 1.0, "a tracker ping ducks it too")

	# The boss floor, its death, the loadout and the end of the run.
	Events.floor_entered.emit(BOSS_FLOOR)
	check(Music.cue == "boss_1", "a boss floor switches to the boss cue")
	var boss := Node3D.new()
	boss.name = "StandInBoss"
	add_child(boss)
	boss.add_to_group(&"boss")
	var grunt := Node3D.new()
	add_child(grunt)
	Events.enemy_killed.emit(grunt, Vector3.ZERO)
	check(Music.cue == "boss_1", "an ordinary kill changes nothing")
	Events.enemy_killed.emit(boss, Vector3.ZERO)
	check(Music.cue == Data.text("music", "after_boss_cue"), "the boss's death plays after_boss_cue")
	Events.loadout_opened.emit(1, ACT_2_FLOOR)
	check(Music.cue == Data.text("music", "loadout_cue"), "the loadout screen plays loadout_cue")
	Events.floor_entered.emit(LAST_FLOOR)
	Events.enemy_killed.emit(boss, Vector3.ZERO)
	check(Music.cue == Data.text("music", "ending_cue"), "the last boss's death plays the ending")
	Events.floor_entered.emit(FIRST_FLOOR)
	Events.run_ended.emit({"cleared": false})
	check(Music.cue == Data.text("music", "run_over_cue"), "a run that ends in death plays run_over_cue")
	Events.run_ended.emit({"cleared": true})
	check(Music.cue == Data.text("music", "ending_cue"), "a cleared run plays the ending")

	# Stop.
	var stop_s: float = Data.num("music", "stop_fade_s")
	Music.stop()
	await _wait(stop_s)
	check(Music.cue == "" and Music.deck_count() == 0, "stop() fades everything out and frees it")
	boss.queue_free()
	grunt.queue_free()
