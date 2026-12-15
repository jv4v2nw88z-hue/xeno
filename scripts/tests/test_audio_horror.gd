extends XenoTestScene
## Test: the horror sound pass (docs/08-art-audio.md). The buses carry the wet hall's reverb from
## data/audio.json bus_effects (and applying it again never stacks it); the scan ping is deep and
## can ring over itself; footsteps pick one of several wet steps; the room tone loops on the
## Ambience bus; drips land around the player; groans come from near a real enemy or from out in
## the dark, in 3D, and stop when the player dies.
## Play (F6) with headphones: stand still and listen to the room, drips and the odd far groan (G
## groans now, near the Drifter by chance). Pulse (Space) for the deep ping and walk (WASD) on
## the wet floor.

const SETTLE_FRAMES: int = 10
const WALK_FRAMES: int = 150
const GROAN_TRIES: int = 40
const QUIET_FRAMES: int = 3
const DISTANCE_SLACK_M: float = 0.05
const SANDBOX_GROAN_KEY: Key = KEY_G
## Deeper than the old 1,480 Hz ping: the new one's length says it carries the long echo tail.
const MIN_PING_LENGTH_S: float = 2.0

@onready var _player: Player = $Player
@onready var _drifter: Drifter = $Drifter


func setup() -> void:
	_player.sweep.enabled = false


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and key.physical_keycode == SANDBOX_GROAN_KEY:
		_player.music.dread.groan()


func run_checks() -> void:
	await wait_physics_frames(SETTLE_FRAMES)

	# The room: effects on each listed bus, as many as the data lists, and not stacked by a re-apply.
	var buses: Dictionary = Data.section("audio", "bus_effects")
	var listed: int = 0
	var placed: bool = true
	for bus_name: Variant in buses:
		var index: int = AudioServer.get_bus_index(StringName(String(bus_name)))
		var specs: Array = buses[bus_name]
		listed += specs.size()
		placed = placed and index >= 0 and AudioServer.get_bus_effect_count(index) == specs.size()
		for i: int in specs.size():
			var effect: AudioEffect = AudioServer.get_bus_effect(index, i)
			placed = placed and effect != null and effect.get_class() == String(specs[i]["class"])
	check(placed and listed > 0, "every bus in bus_effects carries its effects, in order (%d)" % listed)
	check(RoomAcoustics.apply() == listed, "applying the room again replaces the effects")
	var sfx: int = AudioServer.get_bus_index(&"SFX")
	var reverb := AudioServer.get_bus_effect(sfx, 0) as AudioEffectReverb
	check(reverb != null and is_equal_approx(reverb.wet, float(buses["SFX"][0]["wet"])) and AudioServer.get_bus_effect_count(sfx) == buses["SFX"].size(),
		"and doesn't stack them; the SFX reverb's wet level comes from the data")

	# The ping: long and deep, and a new pulse can ring over the last one.
	var ping := _player.emitter.get_node("PulseAudio/Ping") as AudioStreamPlayer
	check(ping.max_polyphony == Data.integer("audio", "ping_voices") and ping.stream.get_length() >= MIN_PING_LENGTH_S,
		"the scan ping rings out (%.1f s) and plays over itself (%d voices)" % [ping.stream.get_length(), ping.max_polyphony])

	# Footsteps: one of several wet steps, never the same twice running.
	var preset: String = _player.footsteps.preset
	var variants: int = Data.integer("audio", "footstep_%s_variants" % preset)
	var voices: Array[Node] = _player.footsteps.get_children().filter(func(n: Node) -> bool: return n is AudioStreamPlayer)
	var streams: Dictionary = {}
	for voice: Node in voices:
		streams[(voice as AudioStreamPlayer).stream] = true
	check(voices.size() == variants and streams.size() == variants and _player.footsteps.get_node_or_null("StepSound") != null,
		"the player's steps have %d different variations" % variants)
	var played: Array[Node] = []
	var last: Node = null
	var repeats: int = 0
	Input.action_press(&"move_right")
	for i: int in WALK_FRAMES:
		var before: int = _player.footsteps.steps
		await get_tree().physics_frame
		if _player.footsteps.steps > before:
			var now: Node = _player.footsteps.get(&"_audio")
			repeats += 1 if now == last else 0
			last = now
			if not played.has(now):
				played.append(now)
	Input.action_release(&"move_right")
	check(_player.footsteps.steps > 1 and played.size() > 1 and repeats == 0,
		"walking plays them (%d steps, %d variations, none twice running)" % [_player.footsteps.steps, played.size()])

	# Room tone.
	var dread: AmbientDread = _player.music.dread
	check(dread != null and dread.is_in_group(AmbientDread.GROUP), "the player carries the room's sounds")
	var tone_wav := dread.room_tone.stream as AudioStreamWAV
	check(dread.room_tone.playing and dread.room_tone.bus == &"Ambience" and tone_wav != null and tone_wav.loop_mode == AudioStreamWAV.LOOP_FORWARD,
		"the room tone loops on the Ambience bus")

	# Drips around the player.
	var at: Vector3 = dread.drip()
	var flat: float = Vector2(at.x - _player.global_position.x, at.z - _player.global_position.z).length()
	check(flat >= Data.num("audio", "drip_distance_min_m") - DISTANCE_SLACK_M and flat <= Data.num("audio", "drip_distance_max_m") + DISTANCE_SLACK_M,
		"a drip lands drip_distance_min..max_m away (%.1f m)" % flat)
	var drip_voice := dread.get_node("Drip0") as AudioStreamPlayer3D
	check(drip_voice.playing and drip_voice.bus == &"Ambience", "and plays in 3D on the Ambience bus")
	check(dread.drip_left >= Data.num("audio", "drip_interval_min_s") and dread.drip_left <= Data.num("audio", "drip_interval_max_s"),
		"the next drip waits drip_interval_min..max_s")

	# Groans: some near the Drifter (not on it), some out in the dark.
	var near: int = 0
	var far: int = 0
	var near_ok: bool = true
	var far_ok: bool = true
	var reach: float = Data.num("audio", "groan_offset_m") + DISTANCE_SLACK_M
	for i: int in GROAN_TRIES:
		var before: int = dread.groans_near_enemy
		var pos: Vector3 = dread.groan()
		if dread.groans_near_enemy > before:
			near += 1
			near_ok = near_ok and Vector2(pos.x - _drifter.global_position.x, pos.z - _drifter.global_position.z).length() <= reach
		else:
			far += 1
			var d: float = Vector2(pos.x - _player.global_position.x, pos.z - _player.global_position.z).length()
			far_ok = far_ok and d >= Data.num("audio", "groan_distance_min_m") - DISTANCE_SLACK_M and d <= Data.num("audio", "groan_distance_max_m") + DISTANCE_SLACK_M
	check(near > 0 and far > 0, "groans come both from near the Drifter (%d) and from out in the dark (%d)" % [near, far])
	check(near_ok, "a groan near an enemy is within groan_offset_m of it")
	check(far_ok, "a groan in the dark is groan_distance_min..max_m away")
	var groan_voice := dread.get_node("Groan0") as AudioStreamPlayer3D
	check(groan_voice.bus == &"Enemies" and is_equal_approx(groan_voice.max_distance, Data.num("audio", "groan_max_distance_m")),
		"groans are 3D sounds on the Enemies bus")
	Events.threat_changed.emit(1.0)
	dread.groan()
	check(dread.groan_left <= Data.num("audio", "groan_interval_max_s") * Data.num("audio", "groan_threat_interval_scale"),
		"at full threat they come closer together")

	# Death: the halls go quiet around a dead player (the room tone stays).
	_player.take_damage(_player.max_health, _player.global_position)
	var drips: int = dread.drips_played
	var groans: int = dread.groans_played
	dread.drip_left = 0.0
	dread.groan_left = 0.0
	await wait_physics_frames(QUIET_FRAMES)
	check(dread.dead and dread.drips_played == drips and dread.groans_played == groans, "no drips or groans after the player dies")
	for enemy: Node in get_tree().get_nodes_in_group(&"enemy"):
		enemy.queue_free()
	_player.footsteps.set_physics_process(false)
	_player.music.set_process(false)
	await wait_physics_frames(QUIET_FRAMES)
