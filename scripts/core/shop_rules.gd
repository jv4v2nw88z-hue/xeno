class_name ShopRules
extends RefCounted
## The hub's shop (docs/06-progression.md "Between runs") as plain functions on the meta dictionary
## (GameState.meta), so they test without scenes and move to another engine easily. Salvaged data
## (meta.data_banked) buys outfits (per character), weapon skins (per weapon) and small permanent
## percentage buffs unique to each character, with levels and a rising cost (data/shop.json).
## Owned and equipped outfits and skins are worn in character select (HubLookPreview) and in runs
## (apply_look); buff levels change the player when a run starts (apply_to_player) and the run's
## salvage_mult (merge_modifiers). Every name, price, colour and percentage is a placeholder.
##
## Meta keys this owns (GameState loads them through read_meta): outfits_owned (character id ->
## Array of outfit ids), outfit_equipped (character id -> outfit id), skins_owned (weapon id ->
## Array of skin ids), skin_equipped (weapon id -> skin id), buffs (character id -> {buff id: level}).
## The first outfit and skin of each list (cost 0) is always owned and is worn until another is
## equipped; it is never written to outfits_owned / skins_owned.

const SHOP_FILE: String = "shop"
const CHARACTERS_FILE: String = "characters"
const BANK_KEY: String = "data_banked"
const OUTFITS_KEY: String = "outfits"
const SKINS_KEY: String = "skins"
const BUFFS_KEY: String = "buffs"
const OUTFITS_OWNED: String = "outfits_owned"
const OUTFIT_EQUIPPED: String = "outfit_equipped"
const SKINS_OWNED: String = "skins_owned"
const SKIN_EQUIPPED: String = "skin_equipped"
const BUFF_LEVELS: String = "buffs"
const DICT_KEYS: PackedStringArray = [OUTFITS_OWNED, OUTFIT_EQUIPPED, SKINS_OWNED, SKIN_EQUIPPED, BUFF_LEVELS]

## Groups and fallback nodes that wear the look (docs/contracts.md "Cosmetics and buffs").
const OUTFIT_GROUP: StringName = &"cosmetic_outfit"
const WEAPON_GROUP: StringName = &"cosmetic_weapon"
const OUTFIT_FALLBACK: NodePath = ^"Pivot/Body"
const WEAPON_FALLBACK: NodePath = ^"Pivot/Gun"
## A mesh with this meta set to ACCENT_SLOT takes the look's accent colour instead of its primary.
const SLOT_META: StringName = &"cosmetic_slot"
const ACCENT_SLOT: String = "accent"
## A ShaderMaterial that declares this uniform gets the colour there (models with their own shaders).
const SHADER_TINT: StringName = &"cosmetic_tint"
## Meta on a dressed mesh: the look id it wears (tests and debugging).
const LOOK_META: StringName = &"cosmetic_look"
## Look fields in data/shop.json.
const FIELD_PRIMARY: String = "primary"
const FIELD_ACCENT: String = "accent"
const FIELD_METALLIC: String = "metallic"
const FIELD_ROUGHNESS: String = "roughness"
const FIELD_EMISSION: String = "emission"

## Buff stats: what each buff stat changes on a freshly spawned player. node is a property of the
## Player ("" = the player itself, "game" = GameState's run modifiers); "more" stats grow by the
## percentage, "less" stats shrink by it. A new stat goes here and in apply_to_player's comment.
enum Way { MORE, LESS }
const BUFF_STATS: Dictionary = {
	"max_health": {"node": "", "prop": "max_health", "way": Way.MORE},
	"move_speed": {"node": "", "prop": "move_speed", "way": Way.MORE},
	"dodge_cooldown": {"node": "", "prop": "dodge_cooldown_s", "way": Way.LESS},
	"damage": {"node": "gun", "prop": "damage", "way": Way.MORE},
	"reload_time": {"node": "gun", "prop": "reload_time", "way": Way.LESS},
	"fire_rate": {"node": "gun", "prop": "fire_interval", "way": Way.LESS},
	"reserve": {"node": "gun", "prop": "reserve_max", "way": Way.MORE},
	"heat_cooling": {"node": "heat", "prop": "cool_per_s", "way": Way.MORE},
	"heat_per_pulse": {"node": "heat", "prop": "heat_per_pulse", "way": Way.LESS},
	"overclock_window": {"node": "abilities", "prop": "overclock_window_s", "way": Way.MORE},
	"tracker_range": {"node": "tracker", "prop": "range_m", "way": Way.MORE},
	"tracker_cooldown": {"node": "tracker", "prop": "cooldown_s", "way": Way.LESS},
	"echo_interval": {"node": "echo", "prop": "min_interval_s", "way": Way.LESS},
	"salvage": {"node": "game", "prop": "salvage_mult", "way": Way.MORE},
}
const GAME_NODE: String = "game"
const PERCENT: float = 100.0
## A "less" stat never drops below this fraction of its base, whatever the data says.
const MIN_LESS_FACTOR: float = 0.05


## A fresh meta dictionary's shop keys (GameState.load_meta adds them).
static func empty_meta() -> Dictionary:
	return {OUTFITS_OWNED: {}, OUTFIT_EQUIPPED: {}, SKINS_OWNED: {}, SKIN_EQUIPPED: {}, BUFF_LEVELS: {}}


## Copies the shop keys from a parsed save into meta, keeping only well-formed entries.
static func read_meta(meta: Dictionary, parsed: Dictionary) -> void:
	for key: String in [OUTFITS_OWNED, SKINS_OWNED]:
		if parsed.get(key) is Dictionary:
			for holder: Variant in parsed[key]:
				var ids: Variant = parsed[key][holder]
				if holder is String and ids is Array:
					meta[key][holder] = (ids as Array).filter(func(id: Variant) -> bool: return id is String)
	for key: String in [OUTFIT_EQUIPPED, SKIN_EQUIPPED]:
		if parsed.get(key) is Dictionary:
			for holder: Variant in parsed[key]:
				if holder is String and parsed[key][holder] is String:
					meta[key][holder] = parsed[key][holder]
	if parsed.get(BUFF_LEVELS) is Dictionary:
		for character: Variant in parsed[BUFF_LEVELS]:
			var levels: Variant = parsed[BUFF_LEVELS][character]
			if not (character is String and levels is Dictionary):
				continue
			var clean: Dictionary = {}
			for id: Variant in levels:
				if id is String and (levels[id] is float or levels[id] is int):
					clean[id] = int(levels[id])
			meta[BUFF_LEVELS][character] = clean


# --- Outfits and skins ---------------------------------------------------------------------------

## The outfits of a character (data/shop.json outfits.<character>), default first; [] if none.
static func outfits(character: String) -> Array:
	return _list(OUTFITS_KEY, character)


## The skins of a weapon (data/shop.json skins.<weapon>), default first; [] if none.
static func skins(weapon: String) -> Array:
	return _list(SKINS_KEY, weapon)


static func outfit(character: String, id: String) -> Dictionary:
	return _find(outfits(character), id)


static func skin(weapon: String, id: String) -> Dictionary:
	return _find(skins(weapon), id)


## The weapon a character starts with (data/characters.json starting_weapon): whose skins it wears.
static func weapon_of(character: String) -> String:
	var key: String = character + ".starting_weapon"
	return Data.text(CHARACTERS_FILE, key) if Data.has_value(CHARACTERS_FILE, key) else ""


static func owns_outfit(meta: Dictionary, character: String, id: String) -> bool:
	return _owns(meta, OUTFITS_OWNED, outfits(character), character, id)


static func owns_skin(meta: Dictionary, weapon: String, id: String) -> bool:
	return _owns(meta, SKINS_OWNED, skins(weapon), weapon, id)


static func can_buy_outfit(meta: Dictionary, character: String, id: String) -> bool:
	var entry: Dictionary = outfit(character, id)
	return not entry.is_empty() and not owns_outfit(meta, character, id) and _affords(meta, int(entry["cost"]))


static func can_buy_skin(meta: Dictionary, weapon: String, id: String) -> bool:
	var entry: Dictionary = skin(weapon, id)
	return not entry.is_empty() and not owns_skin(meta, weapon, id) and _affords(meta, int(entry["cost"]))


## Spends the outfit's cost, owns it and equips it. False (nothing changes) if owned or too costly.
static func buy_outfit(meta: Dictionary, character: String, id: String) -> bool:
	if not can_buy_outfit(meta, character, id):
		return false
	_spend_and_own(meta, OUTFITS_OWNED, character, id, int(outfit(character, id)["cost"]))
	meta[OUTFIT_EQUIPPED][character] = id
	return true


static func buy_skin(meta: Dictionary, weapon: String, id: String) -> bool:
	if not can_buy_skin(meta, weapon, id):
		return false
	_spend_and_own(meta, SKINS_OWNED, weapon, id, int(skin(weapon, id)["cost"]))
	meta[SKIN_EQUIPPED][weapon] = id
	return true


## Wears an owned outfit. False if it isn't owned (or doesn't exist).
static func equip_outfit(meta: Dictionary, character: String, id: String) -> bool:
	if not owns_outfit(meta, character, id):
		return false
	meta[OUTFIT_EQUIPPED][character] = id
	return true


static func equip_skin(meta: Dictionary, weapon: String, id: String) -> bool:
	if not owns_skin(meta, weapon, id):
		return false
	meta[SKIN_EQUIPPED][weapon] = id
	return true


## The outfit a character wears: the equipped one if it is still owned, else the default.
static func equipped_outfit(meta: Dictionary, character: String) -> String:
	return _equipped(meta, OUTFIT_EQUIPPED, OUTFITS_OWNED, outfits(character), character)


static func equipped_skin(meta: Dictionary, weapon: String) -> String:
	return _equipped(meta, SKIN_EQUIPPED, SKINS_OWNED, skins(weapon), weapon)


## The look entries a character wears now: {"outfit": entry, "skin": entry} ({} where none).
static func look(meta: Dictionary, character: String) -> Dictionary:
	var weapon: String = weapon_of(character)
	return {
		"outfit": outfit(character, equipped_outfit(meta, character)),
		"skin": skin(weapon, equipped_skin(meta, weapon)),
	}


# --- Buffs ---------------------------------------------------------------------------------------

## The buffs unique to a character (data/shop.json buffs.<character>); [] if none.
static func buffs(character: String) -> Array:
	return _list(BUFFS_KEY, character)


static func buff(character: String, id: String) -> Dictionary:
	return _find(buffs(character), id)


static func buff_level(meta: Dictionary, character: String, id: String) -> int:
	return int((meta.get(BUFF_LEVELS, {}) as Dictionary).get(character, {}).get(id, 0))


static func max_level(character: String, id: String) -> int:
	return int(buff(character, id).get("max_level", 0))


## Data for the next level of a buff (level 1 when none is owned); -1 when it is at max_level.
static func next_cost(meta: Dictionary, character: String, id: String) -> int:
	var entry: Dictionary = buff(character, id)
	var level: int = buff_level(meta, character, id)
	if entry.is_empty() or level >= int(entry["max_level"]):
		return -1
	return level_cost(entry, level + 1)


## Cost of level `level` (1-based): round(base_cost * cost_growth^(level - 1)).
static func level_cost(entry: Dictionary, level: int) -> int:
	return roundi(float(entry["base_cost"]) * pow(float(entry["cost_growth"]), level - 1))


static func can_buy_buff(meta: Dictionary, character: String, id: String) -> bool:
	var cost: int = next_cost(meta, character, id)
	return cost >= 0 and _affords(meta, cost)


## Raises a buff one level, spending its cost. False (nothing changes) at max level or too costly.
static func buy_buff(meta: Dictionary, character: String, id: String) -> bool:
	if not can_buy_buff(meta, character, id):
		return false
	meta[BANK_KEY] = int(meta[BANK_KEY]) - next_cost(meta, character, id)
	var all: Dictionary = meta[BUFF_LEVELS]
	if not all.has(character):
		all[character] = {}
	all[character][id] = buff_level(meta, character, id) + 1
	return true


## Total percentage a buff gives at a level (pct_per_level * level).
static func buff_percent(character: String, id: String, level: int) -> float:
	return float(buff(character, id).get("pct_per_level", 0.0)) * level


## The factor a buff stat gets from every owned buff of the character that targets it (1.0 = none).
## "more" stats: 1 + total% / 100; "less" stats: 1 - total% / 100 (never below MIN_LESS_FACTOR).
static func stat_factor(meta: Dictionary, character: String, stat: String) -> float:
	var total: float = 0.0
	for entry: Dictionary in buffs(character):
		if String(entry["stat"]) == stat:
			total += buff_percent(character, entry["id"], buff_level(meta, character, entry["id"]))
	if not BUFF_STATS.has(stat):
		return 1.0
	if int(BUFF_STATS[stat]["way"]) == Way.LESS:
		return maxf(1.0 - total / PERCENT, MIN_LESS_FACTOR)
	return 1.0 + total / PERCENT


## Lines like "COOLANT LOOP  LV 2  +8% HEAT COOLING" for every owned buff of the character (the
## act-loadout screen and the hub can list them).
static func describe_buffs(meta: Dictionary, character: String) -> PackedStringArray:
	var out := PackedStringArray()
	for entry: Dictionary in buffs(character):
		var level: int = buff_level(meta, character, entry["id"])
		if level > 0:
			out.append(describe_buff(character, entry["id"], level))
	return out


static func describe_buff(character: String, id: String, level: int) -> String:
	var entry: Dictionary = buff(character, id)
	var stat: String = String(entry["stat"])
	var mark: String = "-" if BUFF_STATS.has(stat) and int(BUFF_STATS[stat]["way"]) == Way.LESS else "+"
	return "%s  LV %d  %s%s%% %s" % [String(entry["name"]).to_upper(), level, mark,
		pct_text(buff_percent(character, id, level)), stat.to_upper().replace("_", " ")]


## Multiplies the run's GameState modifiers by the character's "game" buffs (salvage). Called by
## GameState.begin_run after HubRules.modifiers.
static func merge_modifiers(mods: Dictionary, meta: Dictionary, character: String) -> void:
	for stat: String in BUFF_STATS:
		var target: Dictionary = BUFF_STATS[stat]
		if String(target["node"]) == GAME_NODE and mods.has(target["prop"]):
			mods[target["prop"]] = float(mods[target["prop"]]) * stat_factor(meta, character, stat)


## Applies the character's buffs to a freshly spawned player, once per run (RunScene, after
## HubRules.apply_to_player). Duck-typed: a stat whose node or property the player lacks (another
## character's scanner) is skipped. max_health also refills health; reserve grows reserve_max and
## the starting reserve alike. Returns the stats changed.
static func apply_to_player(player: Node, meta: Dictionary, character: String) -> PackedStringArray:
	var changed := PackedStringArray()
	for stat: String in BUFF_STATS:
		var target: Dictionary = BUFF_STATS[stat]
		var node_name: String = target["node"]
		if node_name == GAME_NODE:
			continue
		var factor: float = stat_factor(meta, character, stat)
		if is_equal_approx(factor, 1.0):
			continue
		var node: Variant = player if node_name.is_empty() else player.get(node_name)
		var prop: String = target["prop"]
		if not (node is Object) or not (prop in node):
			continue
		var value: Variant = (node as Object).get(prop)
		if value is int:
			(node as Object).set(prop, roundi(int(value) * factor))
		else:
			(node as Object).set(prop, float(value) * factor)
		changed.append(stat)
		if stat == "max_health" and "health" in player:
			player.set("health", player.get("max_health"))
		elif stat == "reserve" and "reserve" in node:
			(node as Object).set("reserve", roundi(int((node as Object).get("reserve")) * factor))
	return changed


# --- Wearing the look ----------------------------------------------------------------------------

## Dresses a player (or the hub's preview) in the character's equipped outfit and weapon skin:
## every mesh in group cosmetic_outfit under `root` (else root's Pivot/Body) takes the outfit, every
## mesh in group cosmetic_weapon (else Pivot/Gun) the skin. Returns the number of meshes dressed.
static func apply_look(root: Node, meta: Dictionary, character: String) -> int:
	return wear(root, look(meta, character))


## Puts a look ({"outfit": entry, "skin": entry}, as look() returns) on the outfit and weapon
## meshes under `root`. Returns the meshes dressed.
static func wear(root: Node, worn: Dictionary) -> int:
	var count: int = 0
	count += dress(_targets(root, OUTFIT_GROUP, OUTFIT_FALLBACK), worn["outfit"])
	count += dress(_targets(root, WEAPON_GROUP, WEAPON_FALLBACK), worn["skin"])
	return count


## Puts a look entry (data/shop.json outfit or skin) on every MeshInstance3D in or under `nodes`.
## Each surface gets a copy of its material with the look's colour and finish; a ShaderMaterial
## with a cosmetic_tint uniform gets the colour there. Returns the meshes dressed.
static func dress(nodes: Array[Node], entry: Dictionary) -> int:
	if entry.is_empty():
		return 0
	var count: int = 0
	for node: Node in nodes:
		var meshes: Array[Node] = node.find_children("*", "MeshInstance3D", true, false)
		if node is MeshInstance3D:
			meshes.push_front(node)
		for mesh: MeshInstance3D in meshes:
			var accent: bool = String(mesh.get_meta(SLOT_META, "")) == ACCENT_SLOT
			var key: String = FIELD_ACCENT if accent and entry.has(FIELD_ACCENT) else FIELD_PRIMARY
			_dress_mesh(mesh, entry, Color.html(String(entry[key])))
			mesh.set_meta(LOOK_META, String(entry["id"]))
			count += 1
	return count


static func _dress_mesh(mesh: MeshInstance3D, entry: Dictionary, color: Color) -> void:
	if mesh.mesh == null:
		return
	for surface: int in mesh.mesh.get_surface_count():
		var source: Material = mesh.get_active_material(surface)
		if source is ShaderMaterial:
			var shader_mat := (source as ShaderMaterial).duplicate() as ShaderMaterial
			if _has_uniform(shader_mat, SHADER_TINT):
				shader_mat.set_shader_parameter(SHADER_TINT, color)
			mesh.set_surface_override_material(surface, shader_mat)
			continue
		var mat: BaseMaterial3D
		if source is BaseMaterial3D:
			mat = (source as BaseMaterial3D).duplicate() as BaseMaterial3D
		else:
			mat = StandardMaterial3D.new()
		mat.albedo_color = _readable(color) if mat.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED else color
		if entry.has(FIELD_METALLIC):
			mat.metallic = float(entry[FIELD_METALLIC])
		if entry.has(FIELD_ROUGHNESS):
			mat.roughness = float(entry[FIELD_ROUGHNESS])
		var glow: String = String(entry.get(FIELD_EMISSION, ""))
		mat.emission_enabled = not glow.is_empty()
		if not glow.is_empty():
			mat.emission = Color.html(glow)
		mesh.set_surface_override_material(surface, mat)


## A flat (unshaded) colour on black is raised to at least readability.min_value (HSV value), so a
## dark outfit never hides the player.
static func _readable(color: Color) -> Color:
	var floor_value: float = Data.num(SHOP_FILE, "readability.min_value")
	if color.v >= floor_value:
		return color
	var out := color
	out.v = floor_value
	return out


static func _has_uniform(mat: ShaderMaterial, uniform: StringName) -> bool:
	if mat.shader == null:
		return false
	for info: Dictionary in mat.shader.get_shader_uniform_list():
		if StringName(info["name"]) == uniform:
			return true
	return false


static func _targets(root: Node, group: StringName, fallback: NodePath) -> Array[Node]:
	var out: Array[Node] = []
	if root.is_inside_tree():
		for node: Node in root.get_tree().get_nodes_in_group(group):
			if node == root or root.is_ancestor_of(node):
				out.append(node)
	else:
		for node: Node in root.find_children("*", "", true, false):
			if node.is_in_group(group):
				out.append(node)
	if out.is_empty() and root.has_node(fallback):
		out.append(root.get_node(fallback))
	return out


# --- Helpers -------------------------------------------------------------------------------------

static func _list(section: String, holder: String) -> Array:
	if holder.is_empty() or not Data.has_value(SHOP_FILE, section + "." + holder):
		return []
	return Data.section(SHOP_FILE, section)[holder]


static func _find(entries: Array, id: String) -> Dictionary:
	for entry: Dictionary in entries:
		if entry["id"] == id:
			return entry
	return {}


static func _owns(meta: Dictionary, key: String, entries: Array, holder: String, id: String) -> bool:
	var entry: Dictionary = _find(entries, id)
	if entry.is_empty():
		return false
	if entries[0]["id"] == id or int(entry["cost"]) <= 0:
		return true
	return ((meta.get(key, {}) as Dictionary).get(holder, []) as Array).has(id)


static func _equipped(meta: Dictionary, key: String, owned_key: String, entries: Array, holder: String) -> String:
	if entries.is_empty():
		return ""
	var id: String = String((meta.get(key, {}) as Dictionary).get(holder, ""))
	if _owns(meta, owned_key, entries, holder, id):
		return id
	return String(entries[0]["id"])


static func _affords(meta: Dictionary, cost: int) -> bool:
	return int(meta.get(BANK_KEY, 0)) >= cost


static func _spend_and_own(meta: Dictionary, key: String, holder: String, id: String, cost: int) -> void:
	meta[BANK_KEY] = int(meta[BANK_KEY]) - cost
	var all: Dictionary = meta[key]
	if not all.has(holder):
		all[holder] = []
	(all[holder] as Array).append(id)


static func pct_text(pct: float) -> String:
	return str(roundi(pct)) if is_equal_approx(pct, roundf(pct)) else "%.1f" % pct
