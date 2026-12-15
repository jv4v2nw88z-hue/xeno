class_name ActRules
extends RefCounted
## The four acts of a run (docs/07-story-world.md: Pump halls, Crew quarters, Survey labs, the
## Cavern) and the simple difficulty step between them. PLACEHOLDER numbers, all in
## data/levels.json "acts" (key = the act number of floors.<id>.act):
##   enemy_health_mult, enemy_speed_mult: scale every enemy's max_health and move_speed when it
##     spawns (Enemy._ready).
##   director_pressure_mult: scales how fast the director's threat meter builds (Director).
##   director_max_alive_bonus: added to the director's cap of live enemies (Director).
##   boss: the act boss (id = the last floor's objective, kill_boss); stub true would mean a stand-in
##   objective instead of a real boss (none since Acts 2 to 4 got placeholder bosses).
## The act in play (current_act) follows the floor: RunScene calls enter_floor() when a floor is
## loaded, and at the start of a descent, so the next floor's placed enemies spawn with its act's
## numbers. Outside a run (test scenes) it stays at act 1, whose multipliers are 1 and bonus 0.
## Heat (HeatRules, data/heat.json): num() and integer() also apply the heat level in play to the
## keys in HEAT_KEYS (num multiplies, integer adds), so a heat level's harder enemies and director
## reach every reader of the act's step. At heat 0 (the default, and every test) nothing changes.
## Engine-light: static functions on data, no nodes.

const DATA_FILE: String = "levels"
const ACTS_SECTION: String = "acts"
const ACT_KEY: String = "acts.%d."
const FLOOR_KEY: String = "floors.%s."
const FLOORS_SECTION: String = "floors"
const FIRST_ACT: int = 1
## Keys of a data section that start with this are notes, not entries.
const DOC_PREFIX: String = "_"
## Act keys that the heat level scales too (HeatRules.mult / HeatRules.bonus of the same key).
const HEAT_KEYS: Array[String] = ["enemy_health_mult", "enemy_speed_mult", "director_pressure_mult",
	"director_max_alive_bonus"]

## The act of the floor the player is on (or walking down to).
static var current_act: int = FIRST_ACT


## Sets current_act from a floor id of data/levels.json. Unknown or empty ids keep the act.
static func enter_floor(floor_id: String) -> void:
	if not floor_id.is_empty() and Data.has_value(DATA_FILE, FLOOR_KEY % floor_id + "act"):
		current_act = act_of(floor_id)


## Back to act 1 (a new run).
static func reset() -> void:
	current_act = FIRST_ACT


## floors.<id>.act of data/levels.json.
static func act_of(floor_id: String) -> int:
	return Data.integer(DATA_FILE, FLOOR_KEY % floor_id + "act")


## A number of acts.<act> (act < 1 = the act in play), times the heat level's multiplier for HEAT_KEYS.
static func num(key: String, act: int = 0) -> float:
	var value: float = Data.num(DATA_FILE, ACT_KEY % _act(act) + key)
	return value * HeatRules.mult(key) if HEAT_KEYS.has(key) else value


## An integer of acts.<act>, plus the heat level's bonus for HEAT_KEYS.
static func integer(key: String, act: int = 0) -> int:
	var value: int = Data.integer(DATA_FILE, ACT_KEY % _act(act) + key)
	return value + HeatRules.bonus(key) if HEAT_KEYS.has(key) else value


static func display_name(act: int = 0) -> String:
	return Data.text(DATA_FILE, ACT_KEY % _act(act) + "display_name")


## True while the act's boss is only the placeholder stub objective.
static func boss_is_stub(act: int = 0) -> bool:
	return Data.flag(DATA_FILE, ACT_KEY % _act(act) + "boss.stub")


## The act numbers in data/levels.json, in order.
static func acts() -> Array[int]:
	var out: Array[int] = []
	for key: String in Data.section(DATA_FILE, ACTS_SECTION):
		if not key.begins_with(DOC_PREFIX):
			out.append(key.to_int())
	out.sort()
	return out


## The floor ids of `act`, in floor order (floors.<id>.floor).
static func floors_of(act: int) -> Array[String]:
	var out: Array[String] = []
	for id: String in Data.section(DATA_FILE, FLOORS_SECTION):
		if not id.begins_with(DOC_PREFIX) and act_of(id) == act:
			out.append(id)
	out.sort_custom(func(a: String, b: String) -> bool:
		return Data.integer(DATA_FILE, FLOOR_KEY % a + "floor") < Data.integer(DATA_FILE, FLOOR_KEY % b + "floor"))
	return out


## True if `floor_id` is the last floor of its act (the next floor is in another act, or none).
static func is_last_floor_of_act(floor_id: String) -> bool:
	var next_id: String = FloorLevel.next_floor_id(floor_id)
	return next_id.is_empty() or act_of(next_id) != act_of(floor_id)


static func _act(act: int) -> int:
	return act if act >= FIRST_ACT else current_act
