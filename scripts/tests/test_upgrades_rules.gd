extends XenoTestScene
## Test: the upgrade rules on their own (UpgradeRules, data/mods.json), no scene needed.
## Picks come every interval_floors_min..max floors; a pick offers new upgrades only while fewer
## than max_held picked ones are held, and always the next level of held ones below their top level;
## story upgrades never count towards the cap and are never offered new; unbuilt ones never show.
## Play (F6): nothing to see; the checks print in the Output panel.

const ROLLS: int = 400
const OFFER_ROUNDS: int = 60
const SEED: int = 4242
const STORY_FLOOR: String = "pump_halls_01"
const AUTO_SCANNER: String = "auto_scanner"
const RANGE_ID: String = "longer_range"
const RANGE_KEY: String = "range_mult"
## The story grants after floor 1 (placeholder beats in data/mods.json story.grants).
const LATER_GRANTS: Dictionary[String, String] = {
	"pump_halls_boss": "ghost_trail", "crew_quarters_03": "heatmap", "survey_labs_03": "ricochet",
}
const NEW_MODS: PackedStringArray = ["ricochet", "heatmap", "ghost_trail"]

var _rng := RandomNumberGenerator.new()


func run_checks() -> void:
	await get_tree().process_frame
	_rng.seed = SEED
	var ids: PackedStringArray = UpgradeRules.ids()
	var built: PackedStringArray = PackedStringArray()
	var pickable: PackedStringArray = PackedStringArray()
	for id: String in ids:
		if UpgradeRules.is_built(id):
			built.append(id)
			if not UpgradeRules.is_story_only(id):
				pickable.append(id)
	var max_held: int = Data.integer(UpgradeRules.DATA_FILE, "picks.max_held")
	var choices: int = Data.integer(UpgradeRules.DATA_FILE, "picks.choices")
	check(max_held == 5, "a build holds at most 5 picked upgrades (%d)" % max_held)
	check(pickable.size() > max_held, "there are more pickable upgrades (%d) than the cap, so picks are choices" % pickable.size())
	var levels_ok: bool = true
	for id: String in built:
		if UpgradeRules.max_level(id) < 1:
			levels_ok = false
		for level: int in range(1, UpgradeRules.max_level(id) + 1):
			if UpgradeRules.level_text(id, level).is_empty():
				levels_ok = false
	check(levels_ok, "every built upgrade has at least one level, each with its card text")

	# The interval: 2 to 5 floors, both ends reachable.
	var low: int = Data.integer(UpgradeRules.DATA_FILE, "picks.interval_floors_min")
	var high: int = Data.integer(UpgradeRules.DATA_FILE, "picks.interval_floors_max")
	check(low == 2 and high == 5, "picks come every %d to %d cleared floors" % [low, high])
	var seen: Dictionary = {}
	var in_range: bool = true
	for i: int in ROLLS:
		var roll: int = UpgradeRules.roll_interval(_rng)
		seen[roll] = true
		in_range = in_range and roll >= low and roll <= high
	check(in_range and seen.size() == high - low + 1, "rolled intervals stay in %d..%d and hit every value (%s)" % [low, high, str(seen.keys())])

	# The story upgrade of floor 1.
	check(UpgradeRules.story_grant(STORY_FLOOR) == AUTO_SCANNER, "finishing Pump halls floor 1 gives the auto scanner")
	check(UpgradeRules.is_built(AUTO_SCANNER) and UpgradeRules.is_story_only(AUTO_SCANNER), "the auto scanner is built and story-only")
	check(UpgradeRules.story_grant("pump_halls_02").is_empty(), "floor 2 gives no story upgrade (yet)")
	var later_ok: bool = true
	for floor_id: String in LATER_GRANTS:
		var grant: String = UpgradeRules.story_grant(floor_id)
		later_ok = later_ok and grant == LATER_GRANTS[floor_id] and UpgradeRules.is_built(grant)
	check(later_ok, "later floors give built story upgrades (%s)" % str(LATER_GRANTS))
	var all_built: bool = true
	for id: String in NEW_MODS:
		all_built = all_built and UpgradeRules.is_built(id) and not UpgradeRules.is_story_only(id) \
			and UpgradeRules.max_level(id) >= 1
	check(all_built, "ricochet, heatmap and ghost trail are built, pickable and have levels")

	# An empty build: only new upgrades, never the story-only or unbuilt ones.
	var story_never: bool = true
	var unbuilt_never: bool = true
	var empty_ok: bool = true
	for round_i: int in OFFER_ROUNDS:
		var offers: Array[Dictionary] = UpgradeRules.offers({}, PackedStringArray(), _rng)
		empty_ok = empty_ok and offers.size() == mini(choices, pickable.size()) and _unique(offers)
		for offer: Dictionary in offers:
			var id: String = offer[UpgradeRules.OFFER_ID]
			empty_ok = empty_ok and bool(offer[UpgradeRules.OFFER_NEW]) and int(offer[UpgradeRules.OFFER_LEVEL]) == 1
			story_never = story_never and id != AUTO_SCANNER
			unbuilt_never = unbuilt_never and UpgradeRules.is_built(id)
	check(empty_ok, "an empty build is offered %d different new upgrades at level 1" % choices)
	check(story_never, "the auto scanner is never offered as a new pick")
	check(unbuilt_never, "unbuilt upgrades are never offered")

	# One held: both kinds on every pick.
	var both_ok: bool = true
	for round_i: int in OFFER_ROUNDS:
		var offers: Array[Dictionary] = UpgradeRules.offers({RANGE_ID: 1}, PackedStringArray(), _rng)
		both_ok = both_ok and _has_new(offers) and _has_raise(offers, RANGE_ID, 2)
	check(both_ok, "with one upgrade held, every pick offers a new one and its next level")

	# The story upgrade doesn't count: 4 picked + auto scanner still leaves room for a new one.
	var four: Dictionary = {}
	for i: int in max_held - 1:
		four[pickable[i]] = 1
	var four_story: Dictionary = four.duplicate()
	four_story[AUTO_SCANNER] = 1
	var story_ids := PackedStringArray([AUTO_SCANNER])
	check(UpgradeRules.picked_count(four_story, story_ids) == max_held - 1, "the story upgrade isn't counted as a pick")
	var room_ok: bool = true
	var story_raise: bool = false
	for round_i: int in OFFER_ROUNDS:
		var offers: Array[Dictionary] = UpgradeRules.offers(four_story, story_ids, _rng)
		room_ok = room_ok and _has_new(offers)
		story_raise = story_raise or _has_raise(offers, AUTO_SCANNER, 2)
	check(room_ok, "4 picked + a story upgrade: new upgrades are still offered")
	check(story_raise, "a story upgrade's next level can be picked")
	# Without the story mark the same 5 would be full.
	check(UpgradeRules.picked_count(four_story, PackedStringArray()) == max_held, "(the same build counted without the story mark is full)")

	# Full: 5 picked, only upgrades.
	var full: Dictionary = {}
	for i: int in max_held:
		full[pickable[i]] = 1
	var full_ok: bool = true
	for round_i: int in OFFER_ROUNDS:
		var offers: Array[Dictionary] = UpgradeRules.offers(full, PackedStringArray(), _rng)
		full_ok = full_ok and not offers.is_empty() and offers.size() <= choices and not _has_new(offers)
		for offer: Dictionary in offers:
			full_ok = full_ok and full.has(offer[UpgradeRules.OFFER_ID])
	check(full_ok, "with 5 picked upgrades held, a pick offers only upgrades of those")

	# Everything at its top level and the cap full: nothing to offer.
	var maxed: Dictionary = {}
	for i: int in max_held:
		maxed[pickable[i]] = UpgradeRules.max_level(pickable[i])
	check(UpgradeRules.offers(maxed, PackedStringArray(), _rng).is_empty(), "a full build at top levels gets no offers")
	var top: Dictionary = {RANGE_ID: UpgradeRules.max_level(RANGE_ID)}
	var top_ok: bool = true
	for round_i: int in OFFER_ROUNDS:
		for offer: Dictionary in UpgradeRules.offers(top, PackedStringArray(), _rng):
			top_ok = top_ok and offer[UpgradeRules.OFFER_ID] != RANGE_ID
	check(top_ok, "an upgrade at its top level is not offered again")

	# Effects.
	var mult_1: float = UpgradeRules.level_value(RANGE_ID, 1, RANGE_KEY, 1.0)
	var mult_2: float = UpgradeRules.level_value(RANGE_ID, 2, RANGE_KEY, 1.0)
	check(mult_1 > 1.0 and mult_2 > mult_1, "longer range grows with its level (x%.2f, x%.2f)" % [mult_1, mult_2])
	check(is_equal_approx(UpgradeRules.stat_mult({RANGE_ID: 2}, RANGE_KEY), mult_2), "stat_mult reads the held level")
	check(is_equal_approx(UpgradeRules.stat_mult({}, RANGE_KEY), 1.0), "no upgrade, no change")

	# Same seed, same offers.
	var a := RandomNumberGenerator.new()
	var b := RandomNumberGenerator.new()
	a.seed = SEED
	b.seed = SEED
	check(str(UpgradeRules.offers({}, PackedStringArray(), a)) == str(UpgradeRules.offers({}, PackedStringArray(), b)),
		"a seeded run offers the same picks")


func _unique(offers: Array[Dictionary]) -> bool:
	var seen: Dictionary = {}
	for offer: Dictionary in offers:
		seen[offer[UpgradeRules.OFFER_ID]] = true
	return seen.size() == offers.size()


func _has_new(offers: Array[Dictionary]) -> bool:
	return offers.any(func(o: Dictionary) -> bool: return bool(o[UpgradeRules.OFFER_NEW]))


func _has_raise(offers: Array[Dictionary], id: String, level: int) -> bool:
	return offers.any(func(o: Dictionary) -> bool:
		return not bool(o[UpgradeRules.OFFER_NEW]) and o[UpgradeRules.OFFER_ID] == id and int(o[UpgradeRules.OFFER_LEVEL]) == level)
