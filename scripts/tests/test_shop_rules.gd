extends XenoTestScene
## Test: the hub shop's rules (ShopRules, data/shop.json). Every character has outfits and its own
## buffs, every starting weapon has skins, and every buff names a known stat. The default outfit and
## skin are owned and worn from the start; buying spends salvaged data, owns and wears the item, and
## fails without enough data; only owned items can be worn. Buffs rise a level at a time at a rising
## cost up to max_level, and their percentages turn into stat factors (more or less) and the run's
## salvage_mult. Everything is saved and loaded back. Uses its own save file (XenoTestScene).
## Play (F6): nothing to see; it drives the rules directly.

const CHARACTERS_FILE: String = "characters"
const CHARACTER: String = "warden_7"
const EPSILON: float = 0.0001


func run_checks() -> void:
	await get_tree().process_frame
	_check_data()
	_check_outfits_and_skins()
	_check_buffs()
	_check_saved()


func _check_data() -> void:
	var all_buff_ids: Dictionary = {}
	for character: String in Data.entries(CHARACTERS_FILE):
		var outfits: Array = ShopRules.outfits(character)
		check(outfits.size() >= 2 and int(outfits[0]["cost"]) == 0, "%s has outfits, the first free" % character)
		var weapon: String = ShopRules.weapon_of(character)
		var skins: Array = ShopRules.skins(weapon)
		check(skins.size() >= 2 and int(skins[0]["cost"]) == 0, "the %s has skins, the first free" % weapon)
		var buffs: Array = ShopRules.buffs(character)
		check(buffs.size() >= 2, "%s has its own buffs (%d)" % [character, buffs.size()])
		for entry: Dictionary in outfits + skins:
			check(Color.html_is_valid(String(entry["primary"])), "%s has a valid colour" % entry["id"])
		for entry: Dictionary in buffs:
			check(ShopRules.BUFF_STATS.has(String(entry["stat"])), "buff %s changes a known stat (%s)" % [entry["id"], entry["stat"]])
			check(not all_buff_ids.has(entry["id"]), "buff %s belongs to one character only" % entry["id"])
			all_buff_ids[entry["id"]] = true


func _check_outfits_and_skins() -> void:
	var meta: Dictionary = GameState.meta
	var weapon: String = ShopRules.weapon_of(CHARACTER)
	var outfits: Array = ShopRules.outfits(CHARACTER)
	var skins: Array = ShopRules.skins(weapon)
	var default_outfit: String = outfits[0]["id"]
	var second: String = outfits[1]["id"]
	var skin_id: String = skins[1]["id"]
	check(ShopRules.owns_outfit(meta, CHARACTER, default_outfit) and ShopRules.equipped_outfit(meta, CHARACTER) == default_outfit,
		"the default outfit is owned and worn from the start")
	check(ShopRules.equipped_skin(meta, weapon) == skins[0]["id"], "the default skin is worn from the start")
	check(not ShopRules.owns_outfit(meta, CHARACTER, second) and not ShopRules.equip_outfit(meta, CHARACTER, second),
		"an outfit you don't own can't be worn")
	meta["data_banked"] = int(outfits[1]["cost"]) - 1
	check(not GameState.buy_outfit(CHARACTER, second) and int(meta["data_banked"]) == int(outfits[1]["cost"]) - 1,
		"without enough data nothing is bought or spent")
	meta["data_banked"] = int(outfits[1]["cost"]) + int(skins[1]["cost"])
	check(GameState.buy_outfit(CHARACTER, second) and ShopRules.owns_outfit(meta, CHARACTER, second)
		and ShopRules.equipped_outfit(meta, CHARACTER) == second and int(meta["data_banked"]) == int(skins[1]["cost"]),
		"buying an outfit spends its cost and wears it")
	check(not GameState.buy_outfit(CHARACTER, second), "an outfit is bought once")
	check(GameState.buy_skin(weapon, skin_id) and ShopRules.equipped_skin(meta, weapon) == skin_id and int(meta["data_banked"]) == 0,
		"buying a skin spends its cost and wears it")
	check(GameState.equip_outfit(CHARACTER, default_outfit) and ShopRules.equipped_outfit(meta, CHARACTER) == default_outfit,
		"an owned outfit can be worn again")
	GameState.equip_outfit(CHARACTER, second)
	var other: String = "ines_varga"
	check(ShopRules.equipped_outfit(meta, other) == ShopRules.outfits(other)[0]["id"], "another character still wears its default")
	meta[ShopRules.OUTFIT_EQUIPPED][other] = ShopRules.outfits(other)[1]["id"]
	check(ShopRules.equipped_outfit(meta, other) == ShopRules.outfits(other)[0]["id"],
		"a save that names an unowned outfit falls back to the default")
	meta[ShopRules.OUTFIT_EQUIPPED].erase(other)
	var look: Dictionary = ShopRules.look(meta, CHARACTER)
	check(look["outfit"]["id"] == second and look["skin"]["id"] == skin_id, "look() gives the worn outfit and skin")


func _check_buffs() -> void:
	var meta: Dictionary = GameState.meta
	var buff: Dictionary = ShopRules.buffs(CHARACTER)[0]
	var id: String = buff["id"]
	var top: int = int(buff["max_level"])
	var costs: Array[int] = []
	for level: int in range(1, top + 1):
		costs.append(ShopRules.level_cost(buff, level))
	var rising: bool = true
	for i: int in range(1, costs.size()):
		rising = rising and costs[i] > costs[i - 1]
	check(rising and costs[0] == int(buff["base_cost"]), "each level costs more than the last (%s)" % str(costs))
	check(ShopRules.next_cost(meta, CHARACTER, id) == costs[0] and not ShopRules.buy_buff(meta, CHARACTER, id),
		"a buff can't be bought without data")
	var total: int = 0
	for cost: int in costs:
		total += cost
	meta["data_banked"] = total
	for level: int in range(1, top + 1):
		check(GameState.buy_buff(CHARACTER, id) and ShopRules.buff_level(meta, CHARACTER, id) == level, "buy level %d" % level)
	check(int(meta["data_banked"]) == 0 and ShopRules.next_cost(meta, CHARACTER, id) < 0, "every level paid for; it is at max")
	meta["data_banked"] = 1000
	check(not GameState.buy_buff(CHARACTER, id) and int(meta["data_banked"]) == 1000, "nothing past max_level")
	meta["data_banked"] = 0
	var stat: String = buff["stat"]
	var pct: float = float(buff["pct_per_level"]) * top
	var more: bool = int(ShopRules.BUFF_STATS[stat]["way"]) == ShopRules.Way.MORE
	var expected: float = 1.0 + pct / 100.0 if more else 1.0 - pct / 100.0
	check(absf(ShopRules.stat_factor(meta, CHARACTER, stat) - expected) < EPSILON,
		"%s at level %d gives a %s factor of %.2f" % [id, top, stat, expected])
	check(is_equal_approx(ShopRules.stat_factor(meta, "ines_varga", stat), 1.0), "another character's buffs don't count")
	check(ShopRules.describe_buffs(meta, CHARACTER).size() == 1, "describe_buffs lists owned buffs only")
	# A "less" stat: halves at 50%, never below the floor.
	var probe: Dictionary = ShopRules.empty_meta()
	probe[ShopRules.BUFF_LEVELS] = {"subject_9": {"s_reflex": 1000}}
	check(is_equal_approx(ShopRules.stat_factor(probe, "subject_9", "dodge_cooldown"), ShopRules.MIN_LESS_FACTOR),
		"a 'less' stat never drops below %.2f of its base" % ShopRules.MIN_LESS_FACTOR)
	# Salvage buffs scale the run's salvage_mult.
	var ines_buffs: Dictionary = {}
	var salvage_pct: float = 0.0
	for entry: Dictionary in ShopRules.buffs("ines_varga"):
		if entry["stat"] == "salvage":
			ines_buffs[entry["id"]] = 2
			salvage_pct += float(entry["pct_per_level"]) * 2
	probe[ShopRules.BUFF_LEVELS] = {"ines_varga": ines_buffs}
	var mods: Dictionary = HubRules.MODIFIER_DEFAULTS.duplicate()
	ShopRules.merge_modifiers(mods, probe, "ines_varga")
	check(salvage_pct > 0.0 and absf(float(mods["salvage_mult"]) - (1.0 + salvage_pct / 100.0)) < EPSILON,
		"Ines's salvage buff raises salvage_mult to %.2f" % float(mods["salvage_mult"]))


func _check_saved() -> void:
	var meta: Dictionary = GameState.meta
	var outfit: String = ShopRules.equipped_outfit(meta, CHARACTER)
	var weapon: String = ShopRules.weapon_of(CHARACTER)
	var skin: String = ShopRules.equipped_skin(meta, weapon)
	var buff_id: String = ShopRules.buffs(CHARACTER)[0]["id"]
	var level: int = ShopRules.buff_level(meta, CHARACTER, buff_id)
	GameState.load_meta()
	var saved: Dictionary = GameState.meta
	check(ShopRules.equipped_outfit(saved, CHARACTER) == outfit and ShopRules.owns_outfit(saved, CHARACTER, outfit),
		"the bought and worn outfit is saved")
	check(ShopRules.equipped_skin(saved, weapon) == skin and ShopRules.owns_skin(saved, weapon, skin), "the bought and worn skin is saved")
	check(ShopRules.buff_level(saved, CHARACTER, buff_id) == level and level > 0, "buff levels are saved (%d)" % level)
	var junk: Dictionary = ShopRules.empty_meta()
	ShopRules.read_meta(junk, {"outfits_owned": {"warden_7": [1, "w_bone"]}, "buffs": {"warden_7": {"w_coolant": "x", "w_armour": 2}}, "skin_equipped": []})
	check((junk["outfits_owned"]["warden_7"] as Array) == ["w_bone"] and junk["buffs"]["warden_7"] == {"w_armour": 2},
		"a damaged save keeps only well-formed shop entries")
