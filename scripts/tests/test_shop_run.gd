extends XenoTestScene
## Test: the shop in a run (RunScene, ShopRules). For every character, with each of its buffs at
## level 2 and its second outfit and skin bought and worn, the run scene's player starts with each
## buffed stat changed by that buff's percentage (health, speed, dodge, gun damage, reload, fire
## rate, reserve, heat cooling, overclock, tracker range, echo interval; salvage through the run's
## salvage_mult), and its body and gun wear the outfit and skin. A character's buffs never change
## another's stats. Uses its own save file (XenoTestScene) and doesn't change scene.
## Play (F6): nothing to see; it builds runs headless.

const RUN_SCENE: PackedScene = preload("res://scenes/run/run_grey_box.tscn")
const SETTLE_FRAMES: int = 10
const BUFF_LEVEL: int = 2
const RELATIVE_TOLERANCE: float = 0.001
## Where each buff stat's base value lives in data (file, key; "%c" = character, "%w" = weapon) and
## how to read the live value off the player.
const BASES: Dictionary = {
	"max_health": ["characters", "%c.max_health", "", "max_health"],
	"move_speed": ["characters", "%c.move_speed_mps", "", "move_speed"],
	"dodge_cooldown": ["characters", "%c.dodge_cooldown_s", "", "dodge_cooldown_s"],
	"damage": ["weapons", "%w.damage", "gun", "damage"],
	"reload_time": ["weapons", "%w.reload_s", "gun", "reload_time"],
	"fire_rate": ["weapons", "%w.fire_interval_s", "gun", "fire_interval"],
	"reserve": ["weapons", "%w.reserve_max", "gun", "reserve_max"],
	"heat_cooling": ["characters", "%c.heat_cool_per_s", "heat", "cool_per_s"],
	"heat_per_pulse": ["characters", "%c.heat_per_pulse", "heat", "heat_per_pulse"],
	"overclock_window": ["characters", "%c.overclock_window_s", "abilities", "overclock_window_s"],
	"tracker_range": ["characters", "%c.tracker_range_m", "tracker", "range_m"],
	"tracker_cooldown": ["characters", "%c.tracker_cooldown_s", "tracker", "cooldown_s"],
	"echo_interval": ["characters", "%c.echo_min_interval_s", "echo", "min_interval_s"],
}


func setup() -> void:
	GameState.scene_changes_enabled = false


func run_checks() -> void:
	await get_tree().process_frame
	for stat: String in ShopRules.BUFF_STATS:
		check(stat == "salvage" or BASES.has(stat), "this test knows where %s's base value is" % stat)
	for character: String in Data.entries("characters"):
		await _check_character(character)
	GameState.scene_changes_enabled = true


func _check_character(character: String) -> void:
	GameState.load_meta()
	var meta: Dictionary = GameState.meta
	var weapon: String = ShopRules.weapon_of(character)
	var outfit: Dictionary = ShopRules.outfits(character)[1]
	var skin: Dictionary = ShopRules.skins(weapon)[1]
	meta["data_banked"] = int(outfit["cost"]) + int(skin["cost"])
	check(GameState.buy_outfit(character, outfit["id"]) and GameState.buy_skin(weapon, skin["id"]), "%s: outfit and skin bought" % character)
	var levels: Dictionary = {}
	for entry: Dictionary in ShopRules.buffs(character):
		levels[entry["id"]] = BUFF_LEVEL
	meta[ShopRules.BUFF_LEVELS] = {character: levels}
	GameState.selected_character = character
	var run := RUN_SCENE.instantiate() as RunScene
	var player := run.get_node("Player") as Player
	player.character_id = character
	add_child(run)
	player.sweep.enabled = false
	await wait_physics_frames(SETTLE_FRAMES)
	for entry: Dictionary in ShopRules.buffs(character):
		var stat: String = entry["stat"]
		var factor: float = ShopRules.stat_factor(meta, character, stat)
		check(not is_equal_approx(factor, 1.0), "%s: %s at level %d changes %s (x%.3f)" % [character, entry["id"], BUFF_LEVEL, stat, factor])
		if stat == "salvage":
			check(absf(float(GameState.active_modifiers["salvage_mult"]) - factor) < RELATIVE_TOLERANCE,
				"%s: the run's salvage_mult is x%.3f" % [character, factor])
			continue
		var spec: Array = BASES[stat]
		var key: String = String(spec[1]).replace("%c", character).replace("%w", weapon)
		var base: float = Data.num(spec[0], key)
		var node: Object = player if String(spec[2]).is_empty() else player.get(spec[2])
		var live: float = float(node.get(spec[3])) if node != null else NAN
		var want: float = base * factor
		check(absf(live - want) <= maxf(absf(want) * RELATIVE_TOLERANCE, 0.5 if node is Gun and stat == "reserve" else 0.0),
			"%s: %s is %.3f (base %.3f x %.3f)" % [character, stat, live, base, factor])
	if levels.size() > 0 and ShopRules.stat_factor(meta, character, "max_health") != 1.0:
		check(is_equal_approx(player.health, player.max_health), "%s: buffed health starts full" % character)
	# Stats no buff of this character touches stay as data has them.
	var untouched: Array[String] = []
	for stat: String in ["damage", "move_speed"]:
		if is_equal_approx(ShopRules.stat_factor(meta, character, stat), 1.0):
			untouched.append(stat)
	for stat: String in untouched:
		var spec: Array = BASES[stat]
		var key: String = String(spec[1]).replace("%c", character).replace("%w", weapon)
		var node: Object = player if String(spec[2]).is_empty() else player.get(spec[2])
		check(is_equal_approx(float(node.get(spec[3])), Data.num(spec[0], key)), "%s: %s isn't buffed (not its buff)" % [character, stat])
	var body := player.get_node("Pivot/Body") as MeshInstance3D
	var gun := player.get_node("Pivot/Gun") as MeshInstance3D
	check(_wears(body, outfit) and String(body.get_meta(ShopRules.LOOK_META, "")) == outfit["id"],
		"%s: the body wears %s" % [character, outfit["name"]])
	check(_wears(gun, skin), "%s: the %s wears %s" % [character, weapon, skin["name"]])
	if character == "okafor":
		var dark: Dictionary = ShopRules.outfit(character, "o_blackout")
		ShopRules.dress([body], dark)
		var shown: Color = HubLookPreview.part_color(body)
		check(shown.v >= Data.num("shop", "readability.min_value") - RELATIVE_TOLERANCE,
			"a black outfit is still bright enough to see in the run (value %.2f)" % shown.v)
	run.queue_free()
	await get_tree().process_frame
	GameState.end_run()


## The flat-shaded run body wears the look's colour, raised to readability.min_value if darker.
func _wears(mesh: MeshInstance3D, entry: Dictionary) -> bool:
	var mat := mesh.get_active_material(0) as BaseMaterial3D
	var want := Color.html(String(entry["primary"]))
	if mat != null and mat.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
		want.v = maxf(want.v, Data.num("shop", "readability.min_value"))
	return mat != null and mat.albedo_color.is_equal_approx(want)
