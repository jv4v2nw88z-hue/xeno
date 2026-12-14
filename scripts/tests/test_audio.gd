extends XenoTestScene
## Test: audio. The player hears from where they stand; a pulse pings and its echoes come back from
## each wall sector after the round trip (near walls first); the gun has a shot; the Drifter moans
## now and then, growls when it hears a noise and cries out when it dies, all placed in 3D.
## Play (F6), ideally with headphones: pulse in room A and listen for the echoes, quick from the
## west wall, late from the corridor. Walk around: a Drifter moans from the corridor, off to your
## right. Shoot it (aim through the doorway, hold the left mouse button).

const SETTLE_FRAMES: int = 10
const MAX_WAVE_FRAMES: int = 240
const TURN_FRAMES: int = 20
const MAX_KILL_FRAMES: int = 240
const MIN_ECHOES: int = 3
const DELAY_TOLERANCE_S: float = 0.3
const POSITION_TOLERANCE_M: float = 0.1
const ECHO_TAIL_S: float = 0.5
## Two echoes closer in distance than this may arrive in either order (a sector's hits are averaged).
const ORDER_SLACK_M: float = 1.0

var _echoes: Array[Dictionary] = []

@onready var _level: GreyBoxLevel = $GreyBox01
@onready var _player: Player = $Player
@onready var _drifter: Drifter = $Drifter


func setup() -> void:
	_player.global_position = _level.get_spawn("PlayerSpawn")


func run_checks() -> void:
	await wait_physics_frames(SETTLE_FRAMES)
	var emitter: PulseEmitter = _player.emitter
	var pulse_audio := emitter.get_node("PulseAudio") as PulseAudio
	emitter.pulse_echo.connect(_on_pulse_echo)

	# Ears.
	check(_player.ears != null and _player.ears.is_current(), "the player carries the current audio listener")
	var ears_offset: Vector3 = _player.ears.global_position - _player.global_position
	check(ears_offset.distance_to(Vector3(0.0, Data.num("audio", "listener_height_m"), 0.0)) < POSITION_TOLERANCE_M,
		"the listener sits at listener_height_m above the player, not at the camera")

	# Ping and echoes.
	var alerts_before: int = _drifter.alerts_played
	check(emitter.try_pulse(), "the player pulses")
	check(pulse_audio.pings_played == 1, "the pulse pings")
	check(_drifter.alerts_played == alerts_before + 1, "the Drifter in the corridor hears it and growls")
	var frames: int = 0
	while emitter.active and frames < MAX_WAVE_FRAMES:
		await get_tree().physics_frame
		frames += 1
	var sectors: int = Data.integer("pulse", "echo_sectors")
	check(_echoes.size() >= MIN_ECHOES and _echoes.size() <= sectors,
		"walls in several directions echo, at most one per sector (%d of %d)" % [_echoes.size(), sectors])
	check(pulse_audio.echoes_scheduled == _echoes.size(), "PulseAudio schedules every echo")
	var origin: Vector3 = _player.global_position
	var wave_speed: float = Data.num("pulse", "wave_speed_mps")
	var mult: float = Data.num("pulse", "echo_delay_mult")
	var timing_ok: bool = true
	var max_delay: float = 0.0
	var distances: PackedFloat32Array = PackedFloat32Array()
	for echo: Dictionary in _echoes:
		var pos: Vector3 = echo["position"]
		var delay: float = echo["delay"]
		var flat: float = Vector2(pos.x - origin.x, pos.z - origin.z).length()
		distances.append(flat)
		if absf(delay - flat / wave_speed * mult) > DELAY_TOLERANCE_S:
			timing_ok = false
		max_delay = maxf(max_delay, delay)
	check(timing_ok, "each echo's delay matches its wall's distance / wave speed")
	# Room A is small, so every sector's first walls are 4-6 m away; check the order, not the spread.
	var ordered: bool = true
	for a: int in _echoes.size():
		for b: int in _echoes.size():
			if distances[a] + ORDER_SLACK_M < distances[b] and float(_echoes[a]["delay"]) > float(_echoes[b]["delay"]):
				ordered = false
	check(ordered, "nearer walls echo first")

	await get_tree().create_timer(max_delay + ECHO_TAIL_S, false, true).timeout
	check(pulse_audio.echoes_played == _echoes.size(), "every echo plays after its delay (%d)" % pulse_audio.echoes_played)
	var voice := pulse_audio.get_node("Echo%d" % ((pulse_audio.echoes_played - 1) % Data.integer("audio", "echo_voices"))) as AudioStreamPlayer3D
	var placed: bool = false
	for echo: Dictionary in _echoes:
		if voice.global_position.distance_to(echo["position"]) < POSITION_TOLERANCE_M:
			placed = true
	check(placed, "an echo plays in 3D at its wall")

	# The Drifter moans on its own.
	var moans_before: int = _drifter.moans_played
	await get_tree().create_timer(Data.num("audio", "drifter_moan_interval_max_s") + ECHO_TAIL_S, false, true).timeout
	check(_drifter.moans_played > moans_before, "the Drifter moans within drifter_moan_interval_max_s")
	var drifter_voice := _drifter.get_node("Voice") as AudioStreamPlayer3D
	check(is_equal_approx(drifter_voice.max_distance, Data.num("audio", "drifter_max_distance_m")), "its voice is a 3D sound with the data's range")

	# Gunshot, and a death cry that outlives the body.
	var shot_sound := _player.gun.get_node("ShotSound") as AudioStreamPlayer
	check(shot_sound != null and shot_sound.stream != null, "the gun has a shot sound")
	Input.action_press(&"aim_right")
	await wait_physics_frames(TURN_FRAMES)
	var drifter: Drifter = _drifter
	Input.action_press(&"fire")
	frames = 0
	while is_instance_valid(drifter) and not drifter.dead and frames < MAX_KILL_FRAMES:
		await get_tree().physics_frame
		frames += 1
	Input.action_release(&"fire")
	Input.action_release(&"aim_right")
	check(_player.gun.shots_fired > 0 and shot_sound.playing, "firing plays the shot sound")
	var cry: AudioStreamPlayer3D = null
	for child: Node in get_children():
		if child is AudioStreamPlayer3D and str(child.name).begins_with("DrifterDeathCry"):
			cry = child
	check(cry != null and cry.playing, "the Drifter's death cry plays from where it died")


func _on_pulse_echo(position: Vector3, delay: float) -> void:
	_echoes.append({"position": position, "delay": delay})
