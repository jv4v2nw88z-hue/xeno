extends XenoTestScene
## Test: the tactical gait (data/characters.json, Dec 17, 2026). move_speed_mps is a careful walk;
## holding "sprint" while moving runs at sprint_speed_mult, and each step is then heard within
## sprint_noise_radius_m and plays sprint_step_volume_boost_db louder; holding "focus_beam" (or
## "fire") slows you to aim_speed_mult and stops a sprint. Also checks the speed ratios that keep
## the slower pace fair: a Drifter is slower than every walk, and the slow enemies (Drifter,
## Listener, Sponge) are slower than every character's sprint. Since walk and sprint were halved
## (Dec 17, 2026) the Stalker, Mimic and Swarm outrun a sprint; whether they should is open
## (docs/open-questions.md).
## Play (F6): walk with WASD, hold Ctrl to run (louder steps), hold RMB to aim and slow down.

const SETTLE_FRAMES: int = 20
const MOVE_FRAMES: int = 90
const SPEED_TOLERANCE_MPS: float = 0.05
const QUIET_FRAMES: int = 3
const CHARACTERS: String = "characters"
const ENEMIES: String = "enemies"
## The roster's chasers (bosses and the director are not regular enemies; a Listener's charge is
## a lunge, like the Stalker's, and dodged rather than outrun).
const OUTRUN_ENEMIES: Array[String] = ["drifter", "listener", "sponge"]
const MOVE_ACTION: StringName = &"move_right"
const SPRINT_ACTION: StringName = &"sprint"
const AIM_ACTION: StringName = &"focus_beam"

@onready var _player: Player = $Player


func setup() -> void:
	_player.sweep.enabled = false


func run_checks() -> void:
	await wait_physics_frames(SETTLE_FRAMES)
	_check_data()
	check(InputMap.has_action(SPRINT_ACTION) and not InputMap.action_get_events(SPRINT_ACTION).is_empty(),
		"the sprint action is bound (keyboard and pad)")
	var walk: float = _player.move_speed
	var steps: Footsteps = _player.footsteps

	var speed: float = await _speed_with([MOVE_ACTION])
	check(absf(speed - walk) < SPEED_TOLERANCE_MPS and not _player.sprinting,
		"walking moves at move_speed_mps (%.2f m/s)" % speed)
	check(is_equal_approx(steps.noise_radius_m, _player.walk_noise_radius) and is_zero_approx(steps.volume_boost_db),
		"walking steps are heard within footstep_noise_radius_m (%.1f m)" % steps.noise_radius_m)

	speed = await _speed_with([MOVE_ACTION, SPRINT_ACTION], false)
	check(absf(speed - walk * _player.sprint_speed_mult) < SPEED_TOLERANCE_MPS and _player.sprinting,
		"holding sprint runs at sprint_speed_mult (%.2f m/s)" % speed)
	check(is_equal_approx(steps.noise_radius_m, _player.sprint_noise_radius)
		and is_equal_approx(steps.volume_boost_db, _player.sprint_step_volume_boost_db),
		"running steps are heard within sprint_noise_radius_m (%.1f m) and play louder" % steps.noise_radius_m)
	_release([MOVE_ACTION, SPRINT_ACTION])

	speed = await _speed_with([MOVE_ACTION, SPRINT_ACTION, AIM_ACTION], false)
	check(absf(speed - walk * _player.aim_speed_mult) < SPEED_TOLERANCE_MPS and _player.aiming and not _player.sprinting,
		"aiming slows you to aim_speed_mult and stops a sprint (%.2f m/s)" % speed)
	_release([MOVE_ACTION, SPRINT_ACTION, AIM_ACTION])

	Input.action_press(SPRINT_ACTION)
	await wait_physics_frames(SETTLE_FRAMES)
	check(not _player.sprinting and is_equal_approx(steps.noise_radius_m, _player.walk_noise_radius),
		"holding sprint while standing still is not a sprint")
	Input.action_release(SPRINT_ACTION)
	await _quiet_down()


## Holds the actions, lets the speed settle and returns the speed on the ground plane. With
## release false the actions stay held (the caller checks the gait first).
func _speed_with(actions: Array[StringName], release: bool = true) -> float:
	for action: StringName in actions:
		Input.action_press(action)
	await wait_physics_frames(MOVE_FRAMES)
	var speed: float = Vector2(_player.velocity.x, _player.velocity.z).length()
	if release:
		_release(actions)
	await get_tree().physics_frame
	return speed


func _release(actions: Array[StringName]) -> void:
	for action: StringName in actions:
		Input.action_release(action)


func _check_data() -> void:
	var tuned: bool = true
	var drifter_slower: bool = true
	var outrun: bool = true
	var slowest_sprint: float = INF
	var fastest_enemy: float = 0.0
	for id: String in Data.entries(CHARACTERS):
		if id.begins_with("_"):
			continue
		var walk: float = Data.num(CHARACTERS, id + ".move_speed_mps")
		var sprint: float = walk * Data.num(CHARACTERS, id + ".sprint_speed_mult")
		tuned = tuned and Data.num(CHARACTERS, id + ".sprint_speed_mult") > 1.0 \
			and Data.num(CHARACTERS, id + ".aim_speed_mult") > 0.0 and Data.num(CHARACTERS, id + ".aim_speed_mult") < 1.0 \
			and Data.num(CHARACTERS, id + ".sprint_noise_radius_m") >= Data.num(CHARACTERS, id + ".footstep_noise_radius_m")
		drifter_slower = drifter_slower and Data.num(ENEMIES, "drifter.move_speed_mps") < walk
		slowest_sprint = minf(slowest_sprint, sprint)
	for enemy: String in OUTRUN_ENEMIES:
		fastest_enemy = maxf(fastest_enemy, Data.num(ENEMIES, enemy + ".move_speed_mps"))
	outrun = fastest_enemy < slowest_sprint
	check(tuned, "every character runs faster than it walks, aims slower, and runs at least as loud")
	check(drifter_slower, "a Drifter is slower than every character's walk")
	check(outrun, "every slow enemy (%.1f m/s at most) is slower than every sprint (%.2f m/s at least)" % [fastest_enemy, slowest_sprint])


func _quiet_down() -> void:
	_player.footsteps.set_physics_process(false)
	_player.music.set_process(false)
	await wait_physics_frames(QUIET_FRAMES)
