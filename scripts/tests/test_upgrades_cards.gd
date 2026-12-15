extends XenoTestScene
## Test: the animated 3-card upgrade pick (UpgradePickScreen, UpgradeCard) and the stat-boost
## upgrades (data/mods.json: weapon damage, reload, fire rate, focused lens, move speed, max health).
##   Rarity: common upgrades are offered more often than rare ones, rare more than prototype.
##   Stats: damage, reload time and fire interval multiply onto the Gun and stay when the weapon
##     changes; move speed and max health go onto the Player as ratios (other buffs stay), and a
##     max health raise heals what it adds.
##   Cards: a pick deals UpgradeCards face down from below, flips them face up, and only then takes
##     input (a key press during the deal does nothing). The first card is focused and lifts; the
##     arrows move the focus. Pressing 2 picks the second card: the game resumes at once, the card
##     flies to the HUD upgrade list (up and right) and the others fall; then the table clears.
##     Skip drops every card. A raise card says "LV 1 > LV 2"; rare cards shine, prototype ones
##     shed points.
## Play (F6): the grey box with a pick of one card of each rarity open at once. Hover the cards,
## move with the arrows or the d-pad, pick with a click, 1 / 2 / 3 or Enter. A new pick is dealt a
## moment after each one closes, so you can watch the animation again and again.

const SETTLE_FRAMES: int = 10
const OFFER_ROUNDS: int = 600
const SEED: int = 9090
const SPARE_FRAMES: int = 6
const PLAY_REDEAL_S: float = 1.2
const DAMAGE_ID: String = "hollow_points"
const RELOAD_ID: String = "quick_hands"
const FIRE_ID: String = "hair_trigger"
const LENS_ID: String = "focused_lens"
const MOVE_ID: String = "light_feet"
const HEALTH_ID: String = "plated_suit"
const PROTOTYPE_ID: String = "dead_eye"
const RARE_ID: String = "echo"
const COMMON_ID: String = "longer_range"
const OTHER_WEAPON: String = "nail_gun"
## A stand-in for some other buff (a perk) on the gun, which the upgrades must not wipe.
const OTHER_BUFF: float = 1.2
const HALF: float = 0.5
const STAT_IDS: PackedStringArray = ["hollow_points", "quick_hands", "hair_trigger", "focused_lens", "light_feet", "plated_suit", "dead_eye"]

@onready var _level: GreyBoxLevel = $GreyBox01
@onready var _player: Player = $Player
@onready var _upgrades: RunUpgrades = $Upgrades

var _picked: Array[int] = []


func setup() -> void:
	_player.global_position = _level.get_spawn("PlayerSpawn")
	if not is_headless():
		_play_mode.call_deferred()


func run_checks() -> void:
	await wait_physics_frames(SETTLE_FRAMES)
	_check_data()
	_check_rarity_odds()
	_check_gun_and_body()
	await _check_pick_flow()
	await _check_skip_and_raise()


func _check_data() -> void:
	var ok: bool = true
	for id: String in STAT_IDS:
		ok = ok and UpgradeRules.is_built(id) and not UpgradeRules.is_story_only(id) and UpgradeRules.max_level(id) == 3
	check(ok, "the 7 stat upgrades are built, pickable and have 3 levels each")
	var tags_ok: bool = true
	for id: String in UpgradeRules.ids():
		var mod: Dictionary = Data.section(UpgradeRules.DATA_FILE, "mods." + id)
		tags_ok = tags_ok and UpgradeRules.rarity_ids().has(str(mod.get("rarity", ""))) \
			and Data.section(UpgradeRules.DATA_FILE, UpgradeRules.CATEGORIES).has(str(mod.get("category", "")))
	check(tags_ok, "every upgrade names a known rarity and category")
	check(is_equal_approx(UpgradeRules.level_value(DAMAGE_ID, 1, RunUpgrades.STAT_DAMAGE, 1.0), 1.15),
		"hollow points 1 is +15% damage, as asked")
	check(is_equal_approx(UpgradeRules.level_value(LENS_ID, 1, RunUpgrades.STAT_RANGE, 1.0), 1.1),
		"focused lens 1 is +10% scanner range, as asked")
	check(UpgradeRules.level_value(RELOAD_ID, 1, RunUpgrades.STAT_RELOAD, 1.0) < 1.0, "quick hands shortens the reload")
	var weights: Array[float] = []
	for r: String in UpgradeRules.rarity_ids():
		weights.append(UpgradeRules.rarity_weight(r))
	check(weights.size() == 3 and weights[0] > weights[1] and weights[1] > weights[2],
		"three rarities, each rarer than the last (%s)" % str(weights))


## Over many picks from an empty build, how often each id comes up, averaged per rarity.
func _check_rarity_odds() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var seen: Dictionary[String, int] = {}
	for round_i: int in OFFER_ROUNDS:
		for offer: Dictionary in UpgradeRules.offers({}, PackedStringArray(), rng):
			var id: String = offer[UpgradeRules.OFFER_ID]
			seen[id] = seen.get(id, 0) + 1
	var per_rarity: Dictionary[String, float] = {}
	var count: Dictionary[String, int] = {}
	for id: String in UpgradeRules.ids():
		if not UpgradeRules.is_built(id) or UpgradeRules.is_story_only(id):
			continue
		var r: String = UpgradeRules.rarity(id)
		per_rarity[r] = per_rarity.get(r, 0.0) + float(seen.get(id, 0))
		count[r] = count.get(r, 0) + 1
	for r: String in per_rarity:
		per_rarity[r] /= float(count[r])
	check(per_rarity["common"] > per_rarity["rare"] and per_rarity["rare"] > per_rarity["prototype"],
		"commons come up most, prototypes least (per upgrade, of %d picks: %s)" % [OFFER_ROUNDS, str(per_rarity)])
	check(seen.get(PROTOTYPE_ID, 0) > 0, "but a prototype still turns up (%d times)" % seen.get(PROTOTYPE_ID, 0))


func _check_gun_and_body() -> void:
	var gun: Gun = _player.gun
	var base_damage: float = gun.damage
	var base_reload: float = gun.reload_time
	var base_interval: float = gun.fire_interval
	var base_speed: float = _player.move_speed
	var base_max: float = _player.max_health
	var base_range: float = _player.emitter.range_m
	var base_sweep: float = _player.sweep.radius_m
	# Some other buff already on the gun (a perk): it must survive the upgrades.
	gun.damage *= OTHER_BUFF
	_upgrades.levels = {DAMAGE_ID: 2, RELOAD_ID: 1, FIRE_ID: 3, LENS_ID: 1, MOVE_ID: 1}
	_upgrades.apply()
	var dmg: float = UpgradeRules.level_value(DAMAGE_ID, 2, RunUpgrades.STAT_DAMAGE, 1.0)
	check(is_equal_approx(gun.damage, base_damage * OTHER_BUFF * dmg), "hollow points 2 multiplies damage (%.1f), the other buff stays" % gun.damage)
	check(is_equal_approx(gun.reload_time, base_reload * UpgradeRules.level_value(RELOAD_ID, 1, RunUpgrades.STAT_RELOAD, 1.0)),
		"quick hands shortens the reload (%.2f s)" % gun.reload_time)
	check(is_equal_approx(gun.fire_interval, base_interval * UpgradeRules.level_value(FIRE_ID, 3, RunUpgrades.STAT_FIRE_INTERVAL, 1.0)),
		"hair trigger 3 fires faster (%.3f s between shots)" % gun.fire_interval)
	var lens: float = UpgradeRules.level_value(LENS_ID, 1, RunUpgrades.STAT_RANGE, 1.0)
	check(is_equal_approx(_player.emitter.range_m, base_range * lens) and is_equal_approx(_player.sweep.radius_m, base_sweep * lens),
		"focused lens lengthens the pulse and the sweep by 10%")
	check(is_equal_approx(_player.move_speed, base_speed * UpgradeRules.level_value(MOVE_ID, 1, RunUpgrades.STAT_MOVE, 1.0)),
		"light feet speeds you up (%.2f m/s)" % _player.move_speed)
	# A new weapon keeps the upgrades.
	gun.load_weapon(OTHER_WEAPON)
	check(is_equal_approx(gun.damage, Data.num("weapons", OTHER_WEAPON + ".damage") * dmg), "a new weapon keeps the damage upgrade")
	gun.load_weapon(Data.text("characters", _player.character_id + ".starting_weapon"))
	# Max health: a raise heals what it adds.
	_player.health = base_max * HALF
	_upgrades.levels = {HEALTH_ID: 1}
	_upgrades.apply()
	var new_max: float = base_max * UpgradeRules.level_value(HEALTH_ID, 1, RunUpgrades.STAT_HEALTH, 1.0)
	check(is_equal_approx(_player.max_health, new_max), "plated suit raises max health (%.0f)" % _player.max_health)
	check(is_equal_approx(_player.health, base_max * HALF + new_max - base_max), "and heals what it adds (%.0f)" % _player.health)
	_upgrades.levels = {}
	_upgrades.apply()
	check(is_equal_approx(gun.damage, Data.num("weapons", gun.weapon_id + ".damage")) and is_equal_approx(_player.move_speed, base_speed)
		and is_equal_approx(_player.max_health, base_max) and _player.health <= _player.max_health,
		"dropping them all restores damage, speed and max health")


func _check_pick_flow() -> void:
	var screen: UpgradePickScreen = _upgrades.screen
	screen.picked.connect(func(i: int) -> void: _picked.append(i))
	check(_upgrades.open_pick(), "a pick opens")
	var choices: int = Data.integer(UpgradeRules.DATA_FILE, "picks.choices")
	check(screen.card_buttons.size() == choices and screen.card_buttons.all(func(b: Button) -> bool: return b is UpgradeCard),
		"it deals %d UpgradeCards" % choices)
	check(get_tree().paused and screen.is_picking(), "the game pauses")
	var first := screen.card(0)
	check(not first.face_up and first.travel.y > 0.0, "the cards start face down, below their place")
	check(not screen.is_accepting(), "and take no input yet")
	await wait_physics_frames(2)
	_press_key(KEY_1)
	await wait_physics_frames(1)
	check(screen.is_picking() and _picked.is_empty(), "pressing 1 during the deal picks nothing")
	var mid_travel: float = first.travel.y
	await wait_physics_frames(4)
	check(first.travel.y < mid_travel, "the cards fly up into place")
	await screen.dealt
	check(screen.is_accepting(), "once every card is face up the pick takes input")
	check(screen.card_buttons.all(func(b: Button) -> bool: return (b as UpgradeCard).face_up and (b as UpgradeCard).travel == Vector2.ZERO),
		"every card is face up, in its place")
	var offer: Dictionary = _upgrades.current_offers[0]
	check(first.name_label.text == UpgradeRules.display_name(offer[UpgradeRules.OFFER_ID])
		and first.effect_label.text == UpgradeRules.level_text(offer[UpgradeRules.OFFER_ID], 1)
		and first.level_label.text == UpgradeCard.NEW_TAG,
		"card 1 shows its upgrade's name, NEW and its effect (%s)" % first.card_text())
	check(first.has_focus(), "the first card has the focus")
	await _wait_s(Data.num(UpgradeRules.DATA_FILE, "cards.hover_s"))
	check(is_equal_approx(first.lift, 1.0), "the focused card lifts and glows")
	_press_action(&"ui_right")
	await _wait_s(Data.num(UpgradeRules.DATA_FILE, "cards.hover_s"))
	var second := screen.card(1)
	check(second.has_focus() and is_equal_approx(second.lift, 1.0) and is_equal_approx(first.lift, 0.0),
		"right moves the focus to card 2; it lifts, card 1 settles")

	var chosen: Dictionary = _upgrades.current_offers[1]
	_press_key(KEY_2)
	await wait_physics_frames(1)
	check(_picked == [1] and _upgrades.level_of(chosen[UpgradeRules.OFFER_ID]) == 1, "pressing 2 picks card 2 (%s)" % chosen[UpgradeRules.OFFER_ID])
	check(not get_tree().paused and not screen.is_picking(), "the game resumes at once")
	check(screen.is_animating() and screen.card_buttons.size() == choices, "while the cards leave")
	var start: Vector2 = second.travel
	await _wait_s(Data.num(UpgradeRules.DATA_FILE, "cards.pick_punch_s") + Data.num(UpgradeRules.DATA_FILE, "cards.pick_fly_s") * 0.5)
	check(second.travel.x > start.x and second.travel.y < start.y, "the chosen card flies up and right, to the HUD list")
	check(screen.card(0).travel.y > 0.0 and screen.card(0).modulate.a < 1.0, "the others fall and fade")
	await _wait_s(Data.num(UpgradeRules.DATA_FILE, "cards.pick_fly_s"))
	check(screen.card_buttons.is_empty() and not screen.is_animating(), "then the table clears")


func _check_skip_and_raise() -> void:
	var screen: UpgradePickScreen = _upgrades.screen
	_picked.clear()
	_upgrades.levels = {COMMON_ID: 1}
	_upgrades.apply()
	var offers: Array[Dictionary] = [
		{UpgradeRules.OFFER_ID: COMMON_ID, UpgradeRules.OFFER_LEVEL: 2, UpgradeRules.OFFER_NEW: false},
		{UpgradeRules.OFFER_ID: RARE_ID, UpgradeRules.OFFER_LEVEL: 1, UpgradeRules.OFFER_NEW: true},
		{UpgradeRules.OFFER_ID: PROTOTYPE_ID, UpgradeRules.OFFER_LEVEL: 1, UpgradeRules.OFFER_NEW: true},
	]
	_upgrades.current_offers = offers
	screen.show_pick(offers, 1, Data.integer(UpgradeRules.DATA_FILE, "picks.max_held"), true)
	await screen.dealt
	check(screen.card(0).level_label.text == UpgradeCard.LEVEL_UP_TAG % [1, 2], "a raise card says LV 1 > LV 2")
	check(screen.card(0).rarity_id == "common" and screen.card(1).rarity_id == "rare" and screen.card(2).rarity_id == "prototype",
		"each card knows its rarity")
	check(screen.card(2).rarity_color == UpgradeRules.rarity_color("prototype"), "and wears its colour")
	await _wait_s(UpgradeCard.SPARK_LIFE_S)
	check(screen.card(2).spark_count() > 0 and screen.card(0).spark_count() == 0, "the prototype card sheds points; the common one doesn't")
	screen.skip_button.pressed.emit()
	await wait_physics_frames(1)
	check(_picked == [-1] and _upgrades.level_of(COMMON_ID) == 1 and not get_tree().paused, "Skip changes nothing and resumes")
	await _wait_s(Data.num(UpgradeRules.DATA_FILE, "cards.dismiss_s"))
	check(screen.card_buttons.is_empty(), "every card fell away")


func _press_key(key: Key) -> void:
	var down := InputEventKey.new()
	down.keycode = key
	down.physical_keycode = key
	down.pressed = true
	get_viewport().push_input(down)
	var up := down.duplicate() as InputEventKey
	up.pressed = false
	get_viewport().push_input(up)


func _press_action(action: StringName) -> void:
	var down := InputEventAction.new()
	down.action = action
	down.pressed = true
	get_viewport().push_input(down)
	var up := InputEventAction.new()
	up.action = action
	up.pressed = false
	get_viewport().push_input(up)


func _wait_s(seconds: float) -> void:
	await wait_physics_frames(ceili(seconds * Engine.physics_ticks_per_second) + SPARE_FRAMES)


## F6: one card of each rarity at once, then a fresh pick of the real offers after each choice.
func _play_mode() -> void:
	var screen: UpgradePickScreen = _upgrades.screen
	var offers: Array[Dictionary] = [
		{UpgradeRules.OFFER_ID: DAMAGE_ID, UpgradeRules.OFFER_LEVEL: 1, UpgradeRules.OFFER_NEW: true},
		{UpgradeRules.OFFER_ID: LENS_ID, UpgradeRules.OFFER_LEVEL: 1, UpgradeRules.OFFER_NEW: true},
		{UpgradeRules.OFFER_ID: PROTOTYPE_ID, UpgradeRules.OFFER_LEVEL: 1, UpgradeRules.OFFER_NEW: true},
	]
	_upgrades.current_offers = offers
	screen.show_pick(offers, 0, Data.integer(UpgradeRules.DATA_FILE, "picks.max_held"), true)
	screen.picked.connect(func(_i: int) -> void: _redeal.call_deferred())


func _redeal() -> void:
	await get_tree().create_timer(PLAY_REDEAL_S).timeout
	if not _upgrades.open_pick():
		_upgrades.levels = {}
		_upgrades.apply()
		_upgrades.open_pick()
