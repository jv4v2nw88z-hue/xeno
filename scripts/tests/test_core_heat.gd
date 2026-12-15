extends XenoTestScene
## Test: heat levels (HeatRules, data/heat.json, all placeholder). The level in play is
## GameState.heat_level, clamped to the levels in data and stepped by the hub's up / down. Heat 0
## changes nothing; higher levels fold their multipliers and bonuses into ActRules (enemy health and
## speed, director pressure and cap), scale PickupDrops' chances, and bank the run's salvaged data
## x (1 + data_bonus). The hub shows the level's name and modifiers. Uses its own save file.
## Play (F6): the hub itself; press W / S to change the heat level.

const HUB_SCENE: PackedScene = preload("res://scenes/hub/hub.tscn")
const TEST_META_PATTERN: String = "user://test_core_heat_meta_%d.json"
const HEAT_FILE: String = "heat"
const ACT_KEYS_MULT: Array[String] = ["enemy_health_mult", "enemy_speed_mult", "director_pressure_mult"]
const ACT_KEY_BONUS: String = "director_max_alive_bonus"
const DROP_KEY: String = "drop_chance_mult"
const DROP_TYPE: StringName = &"drifter"
const TEST_RUN_DATA: int = 100
const EPSILON: float = 0.0001
## A level far past the last one, to check the clamp.
const FAR_LEVEL: int = 99

var _meta_path: String = TEST_META_PATTERN % ProjectSettings.globalize_path("res://").hash()
var _hub: HubScreen
var _drops: PickupDrops


func setup() -> void:
	GameState.scene_changes_enabled = false
	GameState.meta_path = _meta_path
	if FileAccess.file_exists(_meta_path):
		DirAccess.remove_absolute(_meta_path)
	GameState.load_meta()
	HeatRules.set_level(HeatRules.NO_HEAT)
	_hub = HUB_SCENE.instantiate() as HubScreen
	add_child(_hub)
	_drops = PickupDrops.new()
	_drops.name = "PickupDrops"
	add_child(_drops)


func run_checks() -> void:
	await get_tree().process_frame
	var levels: Array[int] = HeatRules.levels()
	var top: int = HeatRules.max_level()
	check(levels.size() >= 2 and levels[0] == HeatRules.NO_HEAT, "data/heat.json lists heat 0 and at least one level above it")
	check(top == levels[levels.size() - 1], "max_level is the last level")
	check(GameState.heat_level == HeatRules.NO_HEAT, "a session starts at no heat")

	# Heat 0 changes nothing.
	var act: int = ActRules.FIRST_ACT
	var base: Dictionary = {}
	for key: String in ACT_KEYS_MULT:
		base[key] = Data.num(ActRules.DATA_FILE, ActRules.ACT_KEY % act + key)
	var base_bonus: int = Data.integer(ActRules.DATA_FILE, ActRules.ACT_KEY % act + ACT_KEY_BONUS)
	var base_drop: float = _drops.chance_for(DROP_TYPE)
	var neutral := true
	for key: String in ACT_KEYS_MULT:
		neutral = neutral and absf(ActRules.num(key, act) - float(base[key])) < EPSILON
	check(neutral and ActRules.integer(ACT_KEY_BONUS, act) == base_bonus, "at heat 0 the act's numbers are unchanged")
	check(absf(HeatRules.data_mult() - 1.0) < EPSILON and HeatRules.describe().is_empty(), "heat 0 gives no data bonus and lists no modifiers")

	# Clamping and stepping.
	check(HeatRules.set_level(FAR_LEVEL) == top, "a level past the last clamps to the last")
	check(HeatRules.set_level(-FAR_LEVEL) == HeatRules.NO_HEAT, "a level below 0 clamps to 0")
	check(HeatRules.step(1) == 1 and HeatRules.step(1) == 2 and HeatRules.step(-1) == 1, "step moves the level one at a time")
	HeatRules.set_level(HeatRules.NO_HEAT)

	# The top level folds its modifiers into the act's numbers and the drop chances.
	HeatRules.set_level(top)
	var folded := true
	for key: String in ACT_KEYS_MULT:
		var want: float = float(base[key]) * HeatRules.mult(key, top)
		folded = folded and absf(ActRules.num(key, act) - want) < EPSILON
	check(folded, "at heat %d ActRules multiplies enemy health, speed and director pressure by the level's modifiers" % top)
	check(ActRules.integer(ACT_KEY_BONUS, act) == base_bonus + HeatRules.bonus(ACT_KEY_BONUS, top),
		"at heat %d the director's cap gets the level's bonus" % top)
	check(HeatRules.mult(ACT_KEYS_MULT[0], top) > 1.0, "the top level makes enemies tougher")
	check(absf(_drops.chance_for(DROP_TYPE) - base_drop * HeatRules.mult(DROP_KEY, top)) < EPSILON,
		"at heat %d kill drops are scaled by drop_chance_mult" % top)
	check(HeatRules.describe().size() == Data.section(HEAT_FILE, HeatRules.MODIFIERS_KEY % top).size(),
		"describe lists one line per modifier of the level")
	check(HeatRules.data_mult() > 1.0, "a higher level pays more salvaged data")
	check(HeatRules.mult("not_a_modifier") == 1.0 and HeatRules.bonus("not_a_bonus") == 0, "missing modifiers are neutral")
	HeatRules.set_level(HeatRules.NO_HEAT)

	# The hub picks the level and shows it.
	var label := _hub.find_child("Heat", true, false) as Label
	check(label != null and label.text.contains(HeatRules.display_name()), "the hub shows the heat level")
	check(_hub.select_heat(1) == 1 and GameState.heat_level == 1, "the hub's up raises the heat level")
	check(label != null and label.text.contains(HeatRules.display_name(1)), "the hub's label follows the level")
	check(_hub.select_heat(-1) == HeatRules.NO_HEAT and _hub.select_heat(-1) == HeatRules.NO_HEAT, "the hub's down stops at no heat")

	# The run's data is banked x (1 + data_bonus).
	HeatRules.set_level(top)
	GameState.begin_run()
	GameState.run_data = TEST_RUN_DATA
	GameState.end_run(true)
	var summary: Dictionary = GameState.last_summary
	var bonus: int = roundi(TEST_RUN_DATA * (HeatRules.data_mult(top) - 1.0))
	check(int(summary["heat"]) == top and int(summary["heat_bonus"]) == bonus, "the summary records the heat level and its data bonus")
	check(int(summary["data"]) == TEST_RUN_DATA + bonus and int(GameState.meta["data_banked"]) == TEST_RUN_DATA + bonus,
		"the run's data is banked with the heat bonus")
	check(int(GameState.meta["best_heat"]) == top, "a cleared run records the best heat")
	check(RunSummary.heat_line(summary).contains(str(bonus)), "the run summary shows the heat bonus")

	HeatRules.set_level(HeatRules.NO_HEAT)
	GameState.run_state = GameState.RunState.NONE
	if FileAccess.file_exists(_meta_path):
		DirAccess.remove_absolute(_meta_path)
