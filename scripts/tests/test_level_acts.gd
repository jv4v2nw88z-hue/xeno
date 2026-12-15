extends FloorTest
## Test: one PLACEHOLDER floor of Acts 2 to 4 (scenes/levels/<test_floor>.tscn, made by
## tools/gen_acts_2_4.py). One script for all nine floors; each test scene
## (scenes/tests/test_level_<floor id>.tscn) sets test_floor and holds that floor.
## The shared floor checks (FloorTest: rooms, loops, spawns at the foot of the arrival stairs,
## hand-placed Mimics and Listeners, pickups on markers, navigation spawn -> objective -> exit,
## locked exit, Events.floor_completed, floor order), plus the objective, whichever kind it is:
## a keycard (walk over it, quietly), an interact point (hold E for its hold time; a noise), or, on
## each act's last floor, the act's boss (objective kill_boss: a BossFloor holding Boss boss_act<N>;
## killing it opens the locked exit to the stairs down).
## Play (F6): the floor with a few Drifters. WASD, Space pulses, E at the objective. F1 shows meshes.

## Per floor: [min rooms, max rooms, min loops, mimics, listeners] (tools/gen_acts_2_4.py).
const EXPECTED: Dictionary[String, Array] = {
	"crew_quarters_01": [14, 18, 1, 2, 2],
	"crew_quarters_02": [17, 22, 1, 3, 2],
	"crew_quarters_03": [15, 20, 1, 2, 1],
	"survey_labs_01": [17, 22, 1, 3, 3],
	"survey_labs_02": [15, 20, 1, 3, 3],
	"survey_labs_03": [15, 20, 1, 3, 2],
	"cavern_01": [18, 24, 2, 4, 3],
	"cavern_02": [18, 24, 2, 4, 3],
	"cavern_03": [15, 20, 1, 5, 1],
}
const START_ROOM: String = "Start"
const BOSS_OBJECTIVE: String = "kill_boss"
const BOSS_TYPE: String = "boss_act%d"
const OBJECTIVES_KEY: String = "objectives.%s."

## A key of data/levels.json "floors" (one of EXPECTED).
@export var test_floor: String = ""

var _quiet_noises: int = 0
var _noise_radius: float = -1.0


func setup() -> void:
	floor_id = test_floor
	start_room = START_ROOM
	var e: Array = EXPECTED[test_floor]
	room_range = Vector2i(e[0], e[1])
	min_loops = e[2]
	placed_enemies = {&"mimic": e[3], &"listener": e[4]}
	if ActRules.is_last_floor_of_act(test_floor):
		placed_enemies[StringName(BOSS_TYPE % ActRules.act_of(test_floor))] = 1
	next_floor = FloorLevel.next_floor_id(test_floor)
	super.setup()


func run_checks() -> void:
	check(EXPECTED.has(test_floor) and _floor.floor_id == test_floor, "the scene holds floor %s" % test_floor)
	check(Data.flag(DATA_FILE, "floors.%s.placeholder" % test_floor), "data/levels.json marks %s as a placeholder" % test_floor)
	var act: int = ActRules.act_of(test_floor)
	check(act >= 2 and act <= 4, "%s is in Act %d" % [test_floor, act])
	var last_of_act: bool = ActRules.is_last_floor_of_act(test_floor)
	check(last_of_act == (_floor.objective_id == BOSS_OBJECTIVE),
		"the boss is the objective on the act's last floor only (%s)" % _floor.objective_id)
	if last_of_act:
		var boss: Boss = _boss()
		check(_floor is BossFloor and boss != null and boss.enemy_type == StringName(BOSS_TYPE % act) and not ActRules.boss_is_stub(act),
			"the act's boss is a real placeholder boss, %s" % (BOSS_TYPE % act))
	await super.run_checks()


func _objective_position() -> Vector3:
	var boss: Boss = _boss()
	if boss != null:
		return boss.global_position
	var keycard: Keycard = _keycard()
	return keycard.global_position if keycard != null else _interact().global_position


func _complete_objective() -> void:
	Events.noise_made.connect(func(_o: Vector3, radius: float, source: Node) -> void:
		if source is Keycard:
			_quiet_noises += 1
		elif source is InteractPoint:
			_noise_radius = radius)
	var boss: Boss = _boss()
	if boss != null:
		boss.exposed_left = boss.exposed_s
		boss.take_damage(boss.health + boss.max_health, boss.global_position, _player.global_position)
		check(boss.dead, "killing the boss completes the objective")
		return
	var keycard: Keycard = _keycard()
	if keycard != null:
		_player.global_position = keycard.global_position
		await wait_physics_frames(SETTLE_FRAMES)
		check(not is_instance_valid(keycard) or keycard.taken, "walking over the keycard takes it")
		check(_quiet_noises == 0, "taking the keycard is quiet")
		return
	var interact: InteractPoint = _interact()
	check(interact != null and interact.objective_id == _floor.objective_id, "an interact point stands for '%s'" % _floor.objective_id)
	_player.global_position = interact.global_position
	await wait_physics_frames(SETTLE_FRAMES)
	check(interact.is_player_inside() and interact.get_node("Prompt").visible, "standing at it shows the prompt")
	var key: String = OBJECTIVES_KEY % interact.objective_id
	var hold_s: float = Data.num(DATA_FILE, key + "hold_s") if Data.has_value(DATA_FILE, key + "hold_s") else Data.num(DATA_FILE, "interact.hold_s")
	Input.action_press(&"interact")
	await wait_physics_frames(ceili(hold_s * PHYSICS_FPS) + SLACK_FRAMES)
	Input.action_release(&"interact")
	check(interact.done, "holding E for %.1f s completes it" % hold_s)
	check(is_equal_approx(_noise_radius, Data.num(DATA_FILE, key + "noise_radius_m")),
		"it makes a %.0f m noise" % _noise_radius)


func _boss() -> Boss:
	return _first(func(n: Node) -> bool: return n is Boss) as Boss


func _keycard() -> Keycard:
	return _first(func(n: Node) -> bool: return n is Keycard) as Keycard


func _interact() -> InteractPoint:
	return _first(func(n: Node) -> bool: return n is InteractPoint) as InteractPoint
