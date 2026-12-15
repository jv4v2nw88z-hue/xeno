class_name HeatRules
extends RefCounted
## Heat levels (docs/06-progression.md, like Hades' Pact of Punishment): optional modifiers for a
## harder run and a better reward, picked in the hub before a run. ALL PLACEHOLDER, in data/heat.json:
##   levels.<n>.modifiers: the full set of modifiers level n turns on. *_mult keys multiply
##     (missing = 1.0), *_bonus keys add (missing = 0).
##   levels.<n>.data_bonus: the run's salvaged data is banked x (1 + data_bonus) (GameState.end_run).
## Where the modifiers apply:
##   enemy_health_mult, enemy_speed_mult, director_pressure_mult, director_max_alive_bonus: folded
##     into ActRules.num / ActRules.integer, on top of the act's step, so Enemy and Director read them
##     where they already read the act's numbers.
##   drop_chance_mult: PickupDrops' spawn fill and kill-drop chances.
## The level in play is GameState.heat_level (0 = no heat; tests and the hub start there). The hub
## steps it with step(); it stays for the session, and a cleared run records best_heat in the meta save.
## Engine-light: static functions on data, no nodes.

const DATA_FILE: String = "heat"
const LEVELS_SECTION: String = "levels"
const LEVEL_KEY: String = "levels.%d."
const MODIFIERS_KEY: String = "levels.%d.modifiers"
const NAMES_SECTION: String = "modifier_names"
const BONUS_SUFFIX: String = "_bonus"
const NO_HEAT: int = 0
## Keys of a data section that start with this are notes, not entries.
const DOC_PREFIX: String = "_"


## The heat levels in data/heat.json, in order (0 first).
static func levels() -> Array[int]:
	var out: Array[int] = []
	for key: String in Data.section(DATA_FILE, LEVELS_SECTION):
		if not key.begins_with(DOC_PREFIX):
			out.append(key.to_int())
	out.sort()
	return out


static func max_level() -> int:
	var all: Array[int] = levels()
	return all[all.size() - 1] if not all.is_empty() else NO_HEAT


## The heat level in play (GameState.heat_level).
static func level() -> int:
	return GameState.heat_level


## Sets the heat level in play, clamped to the levels in data. Returns the level set.
static func set_level(value: int) -> int:
	GameState.heat_level = clampi(value, NO_HEAT, max_level())
	return GameState.heat_level


## Moves the heat level by `step` (the hub's up / down), clamped. Returns the new level.
static func step(by: int) -> int:
	return set_level(GameState.heat_level + by)


## A multiplier modifier at `at_level` (< 0 = the level in play): 1.0 when that level doesn't set it.
static func mult(key: String, at_level: int = -1) -> float:
	var path: String = _modifier_path(key, at_level)
	return Data.num(DATA_FILE, path) if Data.has_value(DATA_FILE, path) else 1.0


## An additive modifier at `at_level` (< 0 = the level in play): 0 when that level doesn't set it.
static func bonus(key: String, at_level: int = -1) -> int:
	var path: String = _modifier_path(key, at_level)
	return Data.integer(DATA_FILE, path) if Data.has_value(DATA_FILE, path) else 0


## Salvaged data multiplier for the level in play: 1 + levels.<n>.data_bonus.
static func data_mult(at_level: int = -1) -> float:
	return 1.0 + Data.num(DATA_FILE, LEVEL_KEY % _level(at_level) + "data_bonus")


static func display_name(at_level: int = -1) -> String:
	return Data.text(DATA_FILE, LEVEL_KEY % _level(at_level) + "display_name")


## One line per modifier the level turns on, from modifier_names (for the hub).
static func describe(at_level: int = -1) -> PackedStringArray:
	var out := PackedStringArray()
	var modifiers: Dictionary = Data.section(DATA_FILE, MODIFIERS_KEY % _level(at_level))
	for key: String in modifiers:
		var value: Variant = modifiers[key]
		var shown: String = str(value) if key.ends_with(BONUS_SUFFIX) else "%.2f" % float(value)
		var name_path: String = NAMES_SECTION + "." + key
		var line: String = Data.text(DATA_FILE, name_path) if Data.has_value(DATA_FILE, name_path) else key + " %s"
		out.append(line % shown)
	return out


static func _modifier_path(key: String, at_level: int) -> String:
	return MODIFIERS_KEY % _level(at_level) + "." + key


static func _level(at_level: int) -> int:
	return at_level if at_level >= NO_HEAT else GameState.heat_level
