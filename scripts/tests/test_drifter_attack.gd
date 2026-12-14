extends XenoTestScene
## Test: the Drifter's attack and the player's health. Up close the Drifter senses you without a
## sound, shuffles over, winds up with a snarl and strikes. Standing still costs health; stepping
## back during the wind-up dodges it; a shot during the wind-up cancels it. At zero health the run
## ends: controls stop, the lidar goes dark and the HUD says how to restart.
## Play (F6): a Drifter stands 3 m east of you in the dark. Wait: you hear it snarl, its body
## flashes red as it swings, the screen flashes red and the hull bar drops. Back off (A) when you
## hear the snarl to dodge, or shoot it (hold the left mouse button). Let it kill you, then press R.

const SETTLE_FRAMES: int = 10
const MAX_APPROACH_FRAMES: int = 240
const MAX_DEATH_FRAMES: int = 1800
const AFTERLIFE_FRAMES: int = 120
const INPUT_FRAMES: int = 10
const SOURCE_TOLERANCE_M: float = 0.5

var _damage_events: Array[Dictionary] = []
var _deaths: int = 0

@onready var _level: GreyBoxLevel = $GreyBox01
@onready var _player: Player = $Player
@onready var _drifter: Drifter = $Drifter
@onready var _cloud: PointCloud = $PointCloud


func setup() -> void:
	_player.global_position = _level.get_spawn("PlayerSpawn")
	_cloud.record_history = true


func run_checks() -> void:
	await wait_physics_frames(SETTLE_FRAMES)
	Events.player_damaged.connect(_on_player_damaged)
	Events.player_died.connect(_on_player_died)
	var hud := _player.get_node("Hud") as PlayerHud
	var damage: float = Data.num("enemies", "drifter.attack_damage")
	var max_health: float = Data.num("characters", "warden_7.max_health")
	var windup_frames: int = ceili(Data.num("enemies", "drifter.attack_windup_s") * Engine.physics_ticks_per_second)
	check(is_equal_approx(_player.health, max_health), "the player starts at max_health (%.0f)" % _player.health)
	check(hud.health_text() == "HULL %d / %d" % [max_health, max_health], "the HUD shows full health")

	# It senses you without a sound, and comes.
	check(_drifter.heard_count == 0, "setup: nothing has made a noise")
	check(_drifter.state == Drifter.State.CHASING, "the Drifter senses the player 3 m away and gives chase")
	var start_gap: float = _flat_gap()
	if not await _wait_for_state(Drifter.State.WINDUP, MAX_APPROACH_FRAMES):
		check(false, "the Drifter reaches the player and winds up")
		return
	check(_flat_gap() < start_gap and _flat_gap() <= Data.num("enemies", "drifter.attack_range_m") + 0.05,
		"it closes to attack_range_m and winds up (%.2f m)" % _flat_gap())
	check(_drifter.attacks_started == 1, "the wind-up starts one attack (it snarls)")

	# Standing still: the blow lands.
	var shell_from: int = _cloud.total_written
	await wait_physics_frames(windup_frames + 1)
	check(_drifter.attacks_landed == 1, "after attack_windup_s the strike lands")
	check(is_equal_approx(_player.health, max_health - damage), "it costs attack_damage health (%.0f left)" % _player.health)
	check(_damage_events.size() == 1 and (_damage_events[0]["source"] as Vector3).distance_to(_drifter.global_position) < SOURCE_TOLERANCE_M,
		"Events.player_damaged reports the blow and where it came from")
	check(_count_enemy_points(shell_from) >= Data.integer("enemies", "drifter.strike_shell_points"),
		"the strike flashes the Drifter's whole body in red")
	check(hud.flash_left > 0.0, "the screen flashes red")
	check(hud.health_text() == "HULL %d / %d" % [max_health - damage, max_health], "the HUD shows the new health")
	check(not _player.take_damage(damage, _drifter.global_position), "a second hit right after does nothing (hurt_invulnerable_s)")

	# Dodge: step away during the next wind-up.
	if not await _wait_for_state(Drifter.State.WINDUP, MAX_APPROACH_FRAMES):
		check(false, "it attacks again")
		return
	var health_before: float = _player.health
	Input.action_press(&"move_left")
	await wait_physics_frames(windup_frames + 1)
	Input.action_release(&"move_left")
	check(_drifter.attacks_missed == 1 and is_equal_approx(_player.health, health_before),
		"backing off during the wind-up dodges the strike (%.2f m away)" % _flat_gap())

	# Interrupt: a hit during the wind-up cancels the strike.
	if not await _wait_for_state(Drifter.State.WINDUP, MAX_APPROACH_FRAMES):
		check(false, "it attacks a third time")
		return
	health_before = _player.health
	_drifter.take_damage(Data.num("weapons", "assault_rifle.damage"), _drifter.global_position, _player.global_position)
	await wait_physics_frames(windup_frames + 1)
	check(_drifter.attacks_interrupted == 1 and is_equal_approx(_player.health, health_before),
		"a shot during the wind-up staggers it and cancels the strike")

	# Let it kill the player.
	var frames: int = 0
	while not _player.dead and frames < MAX_DEATH_FRAMES:
		await get_tree().physics_frame
		frames += 1
	check(_player.dead and is_zero_approx(_player.health), "enough strikes kill the player")
	check(_deaths == 1, "Events.player_died fires once")
	check(not _player.sweep.enabled, "the lidar goes dark: the sweep stops")
	check(hud.is_death_shown(), "the HUD shows the death message with the restart key")

	# Dead: no control, and the Drifter stops attacking.
	var pos: Vector3 = _player.global_position
	var shots: int = _player.gun.shots_fired
	var pulse_ready: bool = _player.emitter.can_pulse()
	Input.action_press(&"move_right")
	Input.action_press(&"fire")
	Input.action_press(&"pulse")
	await wait_physics_frames(INPUT_FRAMES)
	Input.action_release(&"move_right")
	Input.action_release(&"fire")
	Input.action_release(&"pulse")
	check(_player.global_position.distance_to(pos) < SOURCE_TOLERANCE_M and _player.gun.shots_fired == shots
		and _player.emitter.can_pulse() == pulse_ready and not _player.emitter.active,
		"a dead player can't move, shoot or pulse")
	var attacks: int = _drifter.attacks_started
	await wait_physics_frames(AFTERLIFE_FRAMES)
	check(_drifter.attacks_started == attacks and _drifter.state != Drifter.State.CHASING,
		"the Drifter stops attacking a dead player")
	check(not _player.take_damage(damage, _drifter.global_position), "a dead player takes no more damage")


func _flat_gap() -> float:
	var d: Vector3 = _player.global_position - _drifter.global_position
	return Vector2(d.x, d.z).length()


func _wait_for_state(state: Drifter.State, max_frames: int) -> bool:
	var frames: int = 0
	while _drifter.state != state and frames < max_frames:
		await get_tree().physics_frame
		frames += 1
	return _drifter.state == state


func _count_enemy_points(from_index: int) -> int:
	var count: int = 0
	for i: int in range(from_index, _cloud.total_written):
		if _cloud.history_types[i] == PointCloud.PointType.ENEMY:
			count += 1
	return count


func _on_player_damaged(amount: float, health: float, source_position: Vector3) -> void:
	_damage_events.append({"amount": amount, "health": health, "source": source_position})


func _on_player_died(_position: Vector3) -> void:
	_deaths += 1
