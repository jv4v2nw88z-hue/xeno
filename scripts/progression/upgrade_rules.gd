class_name UpgradeRules
extends RefCounted
## The rules of the in-run build (docs/06-progression.md), as plain functions on data/mods.json, so
## they don't depend on scenes. A build is a Dictionary of upgrade id -> level (1 = first level)
## plus the ids the story gave (they never count towards picks.max_held).
##   offers(): what a pick shows: new upgrades while fewer than max_held picked ones are held, and
##     the next level of any held upgrade below its top level, at least one of each when both exist.
##   roll_interval(): how many cleared floors until the next pick (picks.interval_floors_min..max).
##   level_effect() / stat_mult(): what a level does.
##   rarity() / category(): how often an upgrade is offered (rarities.<r>.weight; a weighted shuffle
##     keeps seeded runs repeatable) and what its card shows (rarities, categories).
## RunUpgrades holds the build and applies it; UpgradePickScreen shows the offers.

const DATA_FILE: String = "mods"
const MODS: String = "mods"
## Keys of an offer.
const OFFER_ID: String = "id"
const OFFER_LEVEL: String = "level"
const OFFER_NEW: String = "is_new"
const LEVEL_TEXT: String = "text"
const NO_MULT: float = 1.0
const RARITIES: String = "rarities"
const CATEGORIES: String = "categories"
const DEFAULT_RARITY: String = "common"
const DEFAULT_CATEGORY: String = "scanner"
## Weights at or under this count as this (a zero weight would never sort).
const MIN_WEIGHT: float = 0.0001


static func ids() -> PackedStringArray:
	var out := PackedStringArray()
	for id: String in Data.section(DATA_FILE, MODS):
		out.append(id)
	return out


static func exists(id: String) -> bool:
	return Data.section(DATA_FILE, MODS).has(id)


## Built and offered at all (built: false upgrades are listed but not in the game yet).
static func is_built(id: String) -> bool:
	return exists(id) and bool(_mod(id).get("built", false))


static func is_story_only(id: String) -> bool:
	return bool(_mod(id).get("story_only", false))


static func display_name(id: String) -> String:
	return str(_mod(id).get("name", id))


static func description(id: String) -> String:
	return str(_mod(id).get("description", ""))


## The key of rarities this upgrade has (common when it names none or an unknown one).
static func rarity(id: String) -> String:
	var r: String = str(_mod(id).get("rarity", DEFAULT_RARITY))
	return r if Data.section(DATA_FILE, RARITIES).has(r) else DEFAULT_RARITY


## Rarity keys, commonest first in data order (the _doc key left out).
static func rarity_ids() -> PackedStringArray:
	var out := PackedStringArray()
	for key: String in Data.section(DATA_FILE, RARITIES):
		if not key.begins_with("_"):
			out.append(key)
	return out


static func rarity_weight(rarity_id: String) -> float:
	return maxf(Data.num(DATA_FILE, "%s.%s.weight" % [RARITIES, rarity_id]), MIN_WEIGHT)


static func rarity_label(rarity_id: String) -> String:
	return Data.text(DATA_FILE, "%s.%s.label" % [RARITIES, rarity_id])


static func rarity_color(rarity_id: String) -> Color:
	return Data.color(DATA_FILE, "%s.%s.color" % [RARITIES, rarity_id])


## The key of categories this upgrade belongs to (scanner when it names none or an unknown one).
static func category(id: String) -> String:
	var c: String = str(_mod(id).get("category", DEFAULT_CATEGORY))
	return c if Data.section(DATA_FILE, CATEGORIES).has(c) else DEFAULT_CATEGORY


static func category_label(category_id: String) -> String:
	return Data.text(DATA_FILE, "%s.%s.label" % [CATEGORIES, category_id])


static func category_icon(category_id: String) -> String:
	return Data.text(DATA_FILE, "%s.%s.icon" % [CATEGORIES, category_id])


static func max_level(id: String) -> int:
	return (_mod(id).get("levels", []) as Array).size()


## The effect object of `level` (1-based), or {} past the top level.
static func level_effect(id: String, level: int) -> Dictionary:
	var levels: Array = _mod(id).get("levels", [])
	if level < 1 or level > levels.size():
		return {}
	return levels[level - 1]


static func level_text(id: String, level: int) -> String:
	return str(level_effect(id, level).get(LEVEL_TEXT, ""))


## A number from the effect of `id` at `level`, or `fallback` if that level doesn't set it.
static func level_value(id: String, level: int, key: String, fallback: float) -> float:
	return float(level_effect(id, level).get(key, fallback))


## Upgrades the player picked (story ones don't count).
static func picked_count(levels: Dictionary, story: PackedStringArray) -> int:
	var count: int = 0
	for id: String in levels:
		if not story.has(id):
			count += 1
	return count


## The product of `key` over every held upgrade's current level (1.0 when none sets it).
static func stat_mult(levels: Dictionary, key: String) -> float:
	var mult: float = NO_MULT
	for id: String in levels:
		mult *= level_value(id, int(levels[id]), key, NO_MULT)
	return mult


## Floors to clear until the next pick.
static func roll_interval(rng: RandomNumberGenerator) -> int:
	var low: int = Data.integer(DATA_FILE, "picks.interval_floors_min")
	var high: int = maxi(Data.integer(DATA_FILE, "picks.interval_floors_max"), low)
	return rng.randi_range(low, high)


## Up to picks.choices offers for a build. Rarer upgrades come up less often (rarities.<r>.weight). Each offer is {id, level (the level it would give), is_new}.
## New upgrades are offered only while picked_count < picks.max_held; upgrades of held ones (story
## ones too) only below their top level. When both kinds exist, at least one of each is offered.
## `locked`: ids never offered as new (the hub's workshop not built yet, HubRules.locked_mods).
static func offers(levels: Dictionary, story: PackedStringArray, rng: RandomNumberGenerator,
		locked: PackedStringArray = PackedStringArray()) -> Array[Dictionary]:
	var choices: int = Data.integer(DATA_FILE, "picks.choices")
	var fresh: Array[Dictionary] = []
	var raises: Array[Dictionary] = []
	var room: bool = picked_count(levels, story) < Data.integer(DATA_FILE, "picks.max_held")
	for id: String in ids():
		if not is_built(id):
			continue
		if levels.has(id):
			var level: int = int(levels[id])
			if level < max_level(id):
				raises.append({OFFER_ID: id, OFFER_LEVEL: level + 1, OFFER_NEW: false})
		elif room and not is_story_only(id) and not locked.has(id):
			fresh.append({OFFER_ID: id, OFFER_LEVEL: 1, OFFER_NEW: true})
	_weighted_shuffle(fresh, rng)
	_weighted_shuffle(raises, rng)
	var out: Array[Dictionary] = []
	if choices <= 0:
		return out
	# One of each kind first, so "new or upgrade" is always a real choice when both exist.
	if not fresh.is_empty():
		out.append(fresh.pop_front())
	if not raises.is_empty() and out.size() < choices:
		out.append(raises.pop_front())
	var rest: Array[Dictionary] = fresh + raises
	_weighted_shuffle(rest, rng)
	while out.size() < choices and not rest.is_empty():
		out.append(rest.pop_front())
	return out


## The story upgrade finishing `floor_id` gives ("" if none).
static func story_grant(floor_id: String) -> String:
	var grants: Dictionary = Data.section(DATA_FILE, "story.grants")
	if not grants.has(floor_id):
		return ""
	return str((grants[floor_id] as Dictionary).get("mod", ""))


static func story_text(floor_id: String) -> String:
	var grants: Dictionary = Data.section(DATA_FILE, "story.grants")
	return str((grants.get(floor_id, {}) as Dictionary).get("text", ""))


static func story_title(floor_id: String) -> String:
	var grants: Dictionary = Data.section(DATA_FILE, "story.grants")
	return str((grants.get(floor_id, {}) as Dictionary).get("title", ""))


static func _mod(id: String) -> Dictionary:
	var mods: Dictionary = Data.section(DATA_FILE, MODS)
	return mods.get(id, {})


## Orders `list` (offers) at random, heavier rarities more likely first: each offer draws the key
## u^(1/weight) (u uniform in 0..1) and the list is sorted by it, highest first (Efraimidis-Spirakis).
## Taking the first n is then a weighted draw without repeats, and a seeded generator repeats it.
static func _weighted_shuffle(list: Array[Dictionary], rng: RandomNumberGenerator) -> void:
	var keyed: Array = []
	for offer: Dictionary in list:
		var weight: float = rarity_weight(rarity(offer[OFFER_ID]))
		keyed.append([pow(rng.randf(), 1.0 / weight), offer])
	keyed.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) > float(b[0]))
	for i: int in keyed.size():
		list[i] = keyed[i][1]
