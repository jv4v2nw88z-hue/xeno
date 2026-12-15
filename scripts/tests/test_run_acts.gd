extends XenoTestScene
## Test: the run goes act to act, with a difficulty step per act (ActRules, data/levels.json
## "acts", PLACEHOLDER numbers). Checks the act data (four acts, Act 1 three floors and its boss
## floor, Acts 2 to 4 three floors each, chained floor to floor, act 1 neutral, every step at least
## as hard as the last, a boss stub on the last floor of Acts 2 to 4); then a run started on Survey labs 1 (run_survey_labs_01.tscn, Act 3): the act in
## play is 3, the director reads the act's pressure multiplier and live-enemy bonus (its cap grows
## by the bonus), and enemies spawn with the act's health and speed (placed and spawned).
## Uses its own save file and doesn't change scene.
## Play (F6): a run on Survey labs 1. Better: run_survey_labs_01.tscn itself.

const TEST_META_PATTERN: String = "user://test_run_acts_meta_%d.json"
const SETTLE_FRAMES: int = 10
const ACT_COUNT: int = 4
## Floors per act: Act 1 has its three floors and the boss floor; Acts 2 to 4 three floors each.
const FLOORS_PER_ACT: Array[int] = [4, 3, 3, 3]
const RUN_FIRST_FLOOR: String = "pump_halls_01"
const START_ACT: int = 3
const ENEMIES_FILE: String = "enemies"
const DRIFTER: StringName = &"drifter"
const BOSS_STUB: String = "boss_stub_act_%d"
const ACT_1_BOSS: String = "kill_boss"
## Spawns far from the player so nothing reaches it during the test.
const SPAWN_STEP_M: float = 0.5
const MULT_KEYS: Array[String] = ["enemy_health_mult", "enemy_speed_mult", "director_pressure_mult"]

var _meta_path: String = TEST_META_PATTERN % ProjectSettings.globalize_path("res://").hash()

@onready var _run: RunScene = $Run
@onready var _player: Player = $Run/Player
@onready var _director: Director = $Run/Director


func setup() -> void:
	GameState.scene_changes_enabled = false
	GameState.meta_path = _meta_path
	if FileAccess.file_exists(_meta_path):
		DirAccess.remove_absolute(_meta_path)
	GameState.load_meta()
	_player.sweep.enabled = false


func run_checks() -> void:
	_check_act_data()
	await wait_physics_frames(SETTLE_FRAMES)
	check(_run.current_floor_id() == "survey_labs_01" and ActRules.current_act == START_ACT,
		"a run started on survey_labs_01 is in Act %d (%d)" % [START_ACT, ActRules.current_act])
	check(is_equal_approx(_director._act_pressure_mult, ActRules.num("director_pressure_mult", START_ACT))
		and _director._act_max_alive_bonus == ActRules.integer("director_max_alive_bonus", START_ACT),
		"the director reads Act %d's pressure multiplier and live-enemy bonus" % START_ACT)

	var health_mult: float = ActRules.num("enemy_health_mult", START_ACT)
	var speed_mult: float = ActRules.num("enemy_speed_mult", START_ACT)
	var level := _run.get_node("Level") as FloorLevel
	var placed: Enemy = null
	for node: Node in level.find_children("*", "CharacterBody3D", true, false):
		if node is Enemy:
			placed = node
			break
	check(placed != null and is_equal_approx(placed.max_health, _base(placed.enemy_type, "max_health") * health_mult),
		"the floor's placed enemies spawn with Act %d's health (x%.2f)" % [START_ACT, health_mult])

	# Fill the director's cap: max_alive + the act's bonus, then no more.
	for enemy: Enemy in _director._all_enemies():
		enemy.process_mode = Node.PROCESS_MODE_DISABLED
	var markers: Array[Marker3D] = level.get_markers(RoomModule.ENEMY_SPAWN_GROUP)
	markers.sort_custom(func(a: Marker3D, b: Marker3D) -> bool:
		return a.global_position.distance_squared_to(_player.global_position) > b.global_position.distance_squared_to(_player.global_position))
	var cap: int = Data.integer(ENEMIES_FILE, "director.max_alive") + ActRules.integer("director_max_alive_bonus", START_ACT)
	var spawned: Array[Enemy] = []
	var first: Enemy = null
	for i: int in cap + 1:
		var enemy: Enemy = _director.spawn(DRIFTER, markers[0], Vector3(i * SPAWN_STEP_M, 0.0, 0.0))
		if enemy == null:
			break
		enemy.process_mode = Node.PROCESS_MODE_DISABLED
		spawned.append(enemy)
		if first == null:
			first = enemy
	check(first != null and is_equal_approx(first.max_health, _base(DRIFTER, "max_health") * health_mult)
		and is_equal_approx(first.health, first.max_health)
		and is_equal_approx(first.move_speed, _base(DRIFTER, "move_speed_mps") * speed_mult),
		"a spawned Drifter has Act %d's health and speed" % START_ACT)
	check(_director.alive_count() == cap, "the director's cap is max_alive + the act's bonus (%d alive, cap %d)" % [_director.alive_count(), cap])

	DirAccess.remove_absolute(_meta_path)
	GameState.meta_path = GameState.DEFAULT_META_PATH
	GameState.scene_changes_enabled = true


func _check_act_data() -> void:
	var acts: Array[int] = ActRules.acts()
	check(acts == [1, 2, 3, 4], "data/levels.json has acts 1 to %d (%s)" % [ACT_COUNT, acts])
	var chain: Array[String] = []
	var id: String = RUN_FIRST_FLOOR
	var total: int = 0
	for n: int in FLOORS_PER_ACT:
		total += n
	while not id.is_empty() and chain.size() <= total:
		chain.append(id)
		id = FloorLevel.next_floor_id(id)
	check(chain.size() == total, "the run chains %d floors, act to act (%s)" % [chain.size(), ", ".join(chain)])
	var first: int = 0
	for act: int in acts:
		var floors: Array[String] = ActRules.floors_of(act)
		var count: int = FLOORS_PER_ACT[act - 1]
		check(floors.size() == count and chain.slice(first, first + count) == floors,
			"Act %d (%s) is %s, in run order" % [act, ActRules.display_name(act), floors])
		first += count
		check(ActRules.is_last_floor_of_act(floors[-1]) and not ActRules.is_last_floor_of_act(floors[0]),
			"Act %d ends on %s" % [act, floors[-1]])
		check(ResourceLoader.exists(FloorLevel.scene_path(floors[-1])), "Act %d's floor scenes exist" % act)
		if act == 1:
			check(Data.text("levels", "floors.%s.objective" % floors[-1]) == ACT_1_BOSS and not ActRules.boss_is_stub(act),
				"Act 1 ends on its boss floor (a real placeholder boss, not a stub)")
		else:
			check(Data.text("levels", "floors.%s.objective" % floors[-1]) == BOSS_STUB % act and ActRules.boss_is_stub(act),
				"Act %d's boss is a stub objective on its last floor" % act)
			for key: String in MULT_KEYS:
				check(ActRules.num(key, act) >= ActRules.num(key, act - 1), "Act %d's %s is no lower than Act %d's" % [act, key, act - 1])
			check(ActRules.integer("director_max_alive_bonus", act) >= ActRules.integer("director_max_alive_bonus", act - 1),
				"Act %d's live-enemy bonus is no lower than Act %d's" % [act, act - 1])
	for key: String in MULT_KEYS:
		check(is_equal_approx(ActRules.num(key, 1), 1.0), "Act 1's %s is 1 (the tuning in enemies.json as is)" % key)
	check(ActRules.integer("director_max_alive_bonus", 1) == 0, "Act 1 adds no live enemies")


func _base(type: StringName, key: String) -> float:
	return Data.num(ENEMIES_FILE, "%s.%s" % [type, key])
