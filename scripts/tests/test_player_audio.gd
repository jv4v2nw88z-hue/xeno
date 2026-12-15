extends XenoTestScene
## Test: audio buses, footsteps and the music layering (docs/08-art-audio.md). The run cue is a bed
## that layers in tension and danger stems as the director's threat rises (Events.threat_changed), all of it on a
## surge, and cuts out when a Stalker is close. The player's sounds are on the SFX bus, music on
## Music, Drifter steps on Enemies.
## Play (F6): drag the THREAT slider (top left) and listen: the bed, the tension stem from 0.35, the
## danger stem from 0.7. Press S to drop a stand-in Stalker next to you (the music cuts out) and
## S again to take it away. Press N to make a noise near the Drifter to the south and listen to it
## shuffle over.

const SETTLE_FRAMES: int = 10
const SPARE_FRAMES: int = 6
const LOW_THREAT: float = 0.1
const MID_THREAT: float = 0.5
const HIGH_THREAT: float = 0.9
const STALKER_NEAR_M: float = 3.0
const STALKER_FAR_M: float = 40.0
const DRIFTER_NOISE_OFFSET: Vector3 = Vector3(6.0, 0.0, 0.0)
const DRIFTER_NOISE_RADIUS_M: float = 10.0
const DRIFTER_WALK_FRAMES: int = 180
const SANDBOX_STALKER_KEY: Key = KEY_S
const SANDBOX_NOISE_KEY: Key = KEY_N
const SLIDER_STEP: float = 0.01
const QUIET_FRAMES: int = 3
const SLIDER_WIDTH_PX: float = 240.0
const SLIDER_MARGIN_PX: float = 16.0
## Placeholder voices made for Agent 2's enemies (tools/gen_sfx.py).
const ENEMY_SOUNDS: PackedStringArray = ["stalker_moan", "stalker_attack", "stalker_death", "mimic_moan", "mimic_reveal", "mimic_attack", "mimic_death", "listener_moan", "listener_attack", "listener_death", "swarm_moan", "swarm_attack", "swarm_death"]
const ENEMY_SOUND_DIR: String = "res://assets/audio/sfx/%s.wav"
const STALKER_SOURCE: String = "extends Node3D\nvar enemy_type: StringName = &\"stalker\"\n"

var _stalker: Node3D

@onready var _player: Player = $Player
@onready var _drifter: Drifter = $Drifter


func setup() -> void:
	_player.sweep.enabled = false
	# A sandbox slider standing in for the director's threat meter.
	var layer := CanvasLayer.new()
	var label := Label.new()
	label.text = "THREAT"
	label.position = Vector2(SLIDER_MARGIN_PX, SLIDER_MARGIN_PX)
	layer.add_child(label)
	var slider := HSlider.new()
	slider.name = "ThreatSlider"
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = SLIDER_STEP
	slider.position = Vector2(SLIDER_MARGIN_PX, SLIDER_MARGIN_PX * 3.0)
	slider.size = Vector2(SLIDER_WIDTH_PX, SLIDER_MARGIN_PX)
	slider.value_changed.connect(func(value: float) -> void: Events.threat_changed.emit(value))
	layer.add_child(slider)
	add_child(layer)
	# Drifters get footsteps from Agent 2's scene; until then the test adds them.
	if _drifter.get_node_or_null("Footsteps") == null:
		var steps := Footsteps.new()
		steps.name = "Footsteps"
		steps.preset = "drifter"
		_drifter.add_child(steps)


## Sandbox only (F6): S toggles a stand-in Stalker beside you, N makes a noise by the Drifter.
func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if key.physical_keycode == SANDBOX_STALKER_KEY:
		_set_stalker(_stalker == null)
	elif key.physical_keycode == SANDBOX_NOISE_KEY:
		Events.noise_made.emit(_drifter.global_position + DRIFTER_NOISE_OFFSET, DRIFTER_NOISE_RADIUS_M, self)


func run_checks() -> void:
	await wait_physics_frames(SETTLE_FRAMES)
	var music: MusicDirector = _player.music
	var tick: int = Engine.physics_ticks_per_second
	var fade_in: int = ceili(Data.num("audio", "music_fade_in_s") * tick) + SPARE_FRAMES
	var fade_out: int = ceili(Data.num("audio", "music_fade_out_s") * tick) + SPARE_FRAMES
	var cut: int = ceili((Data.num("audio", "music_cut_s") + Data.num("audio", "music_stalker_check_s")) * tick) + SPARE_FRAMES

	# Buses.
	for bus: String in ["Master", "Music", "SFX", "Enemies", "Ambience"]:
		check(AudioServer.get_bus_index(bus) >= 0, "the %s bus exists" % bus)
	var sfx: Array[AudioStreamPlayer] = [
		_player.get_node("HurtSound"), _player.get_node("DodgeSound"), _player.gun.get_node("ShotSound"),
		_player.gun.get_node("ReloadSound"), _player.emitter.get_node("PulseAudio/Ping"),
		_player.footsteps.get_node("StepSound"), _player.abilities.get_node("AbilitySound")]
	check(sfx.all(func(p: AudioStreamPlayer) -> bool: return p.bus == &"SFX"), "the player's own sounds are on the SFX bus")
	var echo := _player.emitter.get_node("PulseAudio/Echo0") as AudioStreamPlayer3D
	check(echo.bus == &"SFX", "and so are the pulse echoes")

	# Music: the run cue's stems (bed, tension, danger) on the Music bus, playing together in the
	# Music autoload; the player's MusicDirector only sets their gains.
	var deck := Music.current_deck()
	var stems: int = Data.texts("music", "stems").size()
	check(deck != null and Music.is_driven(Music.cue), "a driven run cue plays when the player spawns (%s)" % Music.cue)
	var all_ok: bool = deck != null and deck.players.size() == stems
	if deck != null:
		for p: AudioStreamPlayer in deck.players:
			var ogg := p.stream as AudioStreamOggVorbis
			all_ok = all_ok and p.bus == &"Music" and p.playing and ogg != null and ogg.loop
	check(all_ok, "its %d stems are looping streams on the Music bus, all started together" % stems)

	# Threat layers.
	await wait_physics_frames(fade_in)
	check(music.audible_layers() == 1 and is_equal_approx(music.gains[0], 1.0), "at no threat only the bed plays")
	check(Music.audible_stems() == 1, "and Music plays just that stem")
	Events.threat_changed.emit(MID_THREAT)
	await wait_physics_frames(fade_in)
	check(music.audible_layers() == 2 and is_equal_approx(music.gains[1], 1.0), "mid threat (%.1f) brings in the first percussion" % MID_THREAT)
	Events.threat_changed.emit(HIGH_THREAT)
	await wait_physics_frames(fade_in)
	check(music.audible_layers() == 3, "high threat (%.1f) brings in the second" % HIGH_THREAT)
	check(Music.audible_stems() == 3, "and Music plays all three stems")
	Events.threat_changed.emit(LOW_THREAT)
	await wait_physics_frames(fade_out)
	check(music.audible_layers() == 1, "when the threat falls the percussion fades out")
	Events.surge_started.emit()
	await wait_physics_frames(fade_in)
	check(music.audible_layers() == 3, "a surge brings every layer in")
	Events.surge_ended.emit()
	await wait_physics_frames(fade_out)
	check(music.audible_layers() == 1, "and they go when it ends")

	# A Stalker close by: silence, fast.
	_set_stalker(true)
	await wait_physics_frames(cut)
	check(music.stalker_near and music.audible_layers() == 0, "a Stalker within music_stalker_radius_m cuts the music out")
	_stalker.global_position = _player.global_position + Vector3(STALKER_FAR_M, 0.0, 0.0)
	await wait_physics_frames(fade_in + cut)
	check(not music.stalker_near and music.audible_layers() == 1, "it comes back when the Stalker is far")
	_set_stalker(false)
	music.drop_out(Data.num("audio", "music_fade_in_s"))
	await wait_physics_frames(cut)
	check(music.audible_layers() == 0, "drop_out() silences it for a scare")

	# Drifter footsteps: 3D, on the Enemies bus, and no noise.
	var steps := _drifter.get_node("Footsteps") as Footsteps
	var voice := steps.get_node("StepSound") as AudioStreamPlayer3D
	check(voice != null and voice.bus == &"Enemies", "a Drifter's steps are 3D sounds on the Enemies bus")
	Events.noise_made.emit(_drifter.global_position + DRIFTER_NOISE_OFFSET, DRIFTER_NOISE_RADIUS_M, self)
	await wait_physics_frames(DRIFTER_WALK_FRAMES)
	check(steps.steps > 0 and steps.noises == 0, "it takes steps when it walks (%d), and they are no noise to other enemies" % steps.steps)

	# Enemy voices exist and load.
	var loaded: int = 0
	for sound_name: String in ENEMY_SOUNDS:
		var stream := load(ENEMY_SOUND_DIR % sound_name) as AudioStreamWAV
		if stream != null and stream.get_length() > 0.0:
			loaded += 1
	check(loaded == ENEMY_SOUNDS.size(), "every enemy voice loads (%d of %d)" % [loaded, ENEMY_SOUNDS.size()])

	# Death fades everything out.
	_player.take_damage(_player.max_health, _player.global_position)
	await wait_physics_frames(fade_out)
	check(music.audible_layers() == 0, "the music fades out when the player dies")
	await _quiet_down()


func _set_stalker(present: bool) -> void:
	if present and _stalker == null:
		var script := GDScript.new()
		script.source_code = STALKER_SOURCE
		script.reload()
		_stalker = Node3D.new()
		_stalker.name = "StandInStalker"
		_stalker.set_script(script)
		add_child(_stalker)
		_stalker.add_to_group(&"enemy")
		_stalker.global_position = _player.global_position + Vector3(STALKER_NEAR_M, 0.0, 0.0)
	elif not present and _stalker != null:
		_stalker.queue_free()
		_stalker = null


## Nothing may start a sound once the checks are done: XenoTestScene stops every player before
## quitting, and a step or moan that starts after that leaks its playback (seen under load). Free
## the enemies and silence the footsteps first.
func _quiet_down() -> void:
	for enemy: Node in get_tree().get_nodes_in_group(&"enemy"):
		enemy.queue_free()
	_player.footsteps.set_physics_process(false)
	_player.music.set_process(false)
	await wait_physics_frames(QUIET_FRAMES)
