extends XenoTestScene
## Test: the hub's shop tabs (HubScreen, ShopRules). OUTFITS lists the chosen character's outfits,
## SKINS the skins of their weapon, BUFFS their own buffs. E buys and wears an outfit or skin, wears
## one already owned, says when data is short; E raises a buff a level at its rising cost. The
## character line shows what is worn and bought, and the turning preview (HubLookPreview) wears the
## equipped outfit (primary and accent) and skin, and changes with the character.
## Uses its own save file (XenoTestScene). Play (F6): the hub itself; Tab to the shop tabs.

const HUB_SCENE: PackedScene = preload("res://scenes/hub/hub.tscn")
const CHARACTER: String = "warden_7"
const OTHER: String = "ines_varga"

var _hub: HubScreen


func setup() -> void:
	_hub = HUB_SCENE.instantiate() as HubScreen
	add_child(_hub)


func run_checks() -> void:
	await get_tree().process_frame
	GameState.scene_changes_enabled = false
	GameState.selected_character = CHARACTER
	var meta: Dictionary = GameState.meta
	_hub.refresh()
	check(HubScreen.TAB_NAMES.has("LOCKER") and HubScreen.TAB_NAMES.has("UPGRADES"),
		"the hub has a LOCKER tab (outfits, skins) and an UPGRADES tab (perks, buffs)")
	var preview := _hub.preview
	check(preview != null and preview.is_inside_tree() and preview.body.is_in_group(ShopRules.OUTFIT_GROUP),
		"character select has a look preview")
	var outfits: Array = ShopRules.outfits(CHARACTER)
	check(_same(HubLookPreview.part_color(preview.body), outfits[0]["primary"]) and _same(HubLookPreview.part_color(preview.visor), outfits[0]["accent"]),
		"the preview wears the default outfit (primary body, accent visor)")

	# OUTFITS
	_hub.select_section(HubScreen.KIND_OUTFIT)
	check(_hub.section_items(HubScreen.KIND_OUTFIT).size() == outfits.size() and _hub.row_text(_hub.selected()).contains("EQUIPPED"),
		"OUTFITS lists %d outfits, the default EQUIPPED" % outfits.size())
	_hub.move_cursor(1)
	check(not _hub.activate() and _hub.last_message.begins_with("NEED"), "an outfit you can't afford isn't bought (%s)" % _hub.last_message)
	var weapon: String = ShopRules.weapon_of(CHARACTER)
	var skins: Array = ShopRules.skins(weapon)
	var buff: Dictionary = ShopRules.buffs(CHARACTER)[0]
	meta["data_banked"] = int(outfits[1]["cost"]) + int(skins[1]["cost"]) + ShopRules.level_cost(buff, 1) + ShopRules.level_cost(buff, 2)
	check(_hub.activate() and ShopRules.equipped_outfit(meta, CHARACTER) == outfits[1]["id"] and _hub.row_text(_hub.selected()).contains("EQUIPPED"),
		"E buys and wears it (%s)" % _hub.last_message)
	check(_same(HubLookPreview.part_color(preview.body), outfits[1]["primary"]), "the preview wears the new outfit at once")
	check((_hub.find_child("Look", true, false) as Label).text.contains(String(outfits[1]["name"]).to_upper()),
		"the character line names the worn outfit")
	_hub.move_cursor(-1)
	check(_hub.row_text(_hub.selected()).contains("OWNED") or _hub.row_text(_hub.selected()).contains("EQUIPPED"),
		"the default stays owned")
	check(_hub.activate() and ShopRules.equipped_outfit(meta, CHARACTER) == outfits[0]["id"], "E wears an owned outfit again")
	_hub.move_cursor(1)
	_hub.activate()

	# SKINS
	_hub.select_section(HubScreen.KIND_SKIN)
	check(_hub.section_items(HubScreen.KIND_SKIN).size() == skins.size(), "SKINS lists the %d skins of the %s" % [skins.size(), weapon])
	_hub.move_cursor(1)
	check(_hub.activate() and ShopRules.equipped_skin(meta, weapon) == skins[1]["id"], "E buys and wears a skin (%s)" % _hub.last_message)
	check(_same(HubLookPreview.part_color(preview.gun), skins[1]["primary"]), "the preview's gun wears the skin")

	# BUFFS
	_hub.select_section(HubScreen.KIND_BUFF)
	check(_hub.section_items(HubScreen.KIND_BUFF).size() == ShopRules.buffs(CHARACTER).size() and _hub.row_text(_hub.selected()).contains("LV 0/"),
		"BUFFS lists the character's own buffs at level 0")
	check(_hub.activate() and _hub.activate() and ShopRules.buff_level(meta, CHARACTER, buff["id"]) == 2 and int(meta["data_banked"]) == 0,
		"E raises a buff twice, paying each level's cost")
	check(not _hub.activate() and _hub.last_message.begins_with("NEED"), "the third level needs more data")
	check(_hub.row_text(_hub.selected()).contains("LV 2/") and _hub.detail_text().contains("NOW"), "the row shows its level")
	check((_hub.find_child("Look", true, false) as Label).text.contains(String(buff["name"]).to_upper()),
		"the character line lists bought buffs")

	# Another character: its own lists, and the preview changes.
	_hub.select_character(1)
	while GameState.selected_character != OTHER:
		_hub.select_character(1)
	var other_buffs: Array[Dictionary] = _hub.section_items(HubScreen.KIND_BUFF)
	check(other_buffs.size() == ShopRules.buffs(OTHER).size() and other_buffs[0]["id"] == ShopRules.buffs(OTHER)[0]["id"] and _hub.cursor == 0,
		"changing character shows that character's buffs, the cursor back at the top")
	check(_same(HubLookPreview.part_color(preview.body), ShopRules.outfits(OTHER)[0]["primary"]),
		"the preview shows the other character's outfit")
	GameState.selected_character = CHARACTER
	GameState.scene_changes_enabled = true


func _same(color: Color, hex: Variant) -> bool:
	return color.is_equal_approx(Color.html(String(hex)))
