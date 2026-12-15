class_name RunUpgrades
extends Node
## The run's build of scanner upgrades (docs/06-progression.md; rules in UpgradeRules, numbers in
## data/mods.json). One node in each run scene, beside the Player.
##   Picks: it counts cleared floors (Events.floor_completed). Every picks.interval_floors_min to
##     interval_floors_max floors (rolled again after each pick) a pick is due; it opens on the next
##     floor's Events.floor_entered (after the stairs), pausing the game: a new upgrade while fewer
##     than picks.max_held picked ones are held, or the next level of one you have.
##   Story upgrades: finishing a floor listed in story.grants gives its upgrade for free. It never
##     counts towards max_held. With story.kept_between_runs it is saved in the meta progress
##     (GameState.meta "story_upgrades") and every later run starts with it at level 1.
##     Pump halls floor 1 gives the auto scanner.
##   Effects: the stat keys of every held level multiply onto the player's own PulseEmitter
##     (range, wave speed, cooldown, wall dot lifetime) and PassiveSweep (radius); the auto
##     scanner, the echo and the ghost trail are child nodes (AutoScanner, PulseEcho, GhostTrail);
##     ricochet and heatmap are fields on the player's PulseEmitter. Weapon stats (damage, reload,
##     fire interval) go to the player's Gun (Gun.set_upgrade_mults, kept across weapon swaps); move
##     speed and max health to the Player, as ratios over what was applied before, so hub and
##     character modifiers stay. A max health raise heals what it adds. The HUD list of held upgrades
##     (UpgradeList) and the safe room rest (SafeRoom) are children too.
## Death loses the picked upgrades (a new run scene starts empty); story ones stay.

signal build_changed()
signal pick_opened(offers: Array[Dictionary])
signal story_granted(id: String)

const DATA_FILE: String = "mods"
const PLAYER_GROUP: StringName = &"player"
## The same key as GameState.META_STORY_UPGRADES (an autoload constant can't seed a const here).
const META_KEY: String = "story_upgrades"
const AUTO_SCANNER_ID: String = "auto_scanner"
const ECHO_ID: String = "echo"
const RICOCHET_ID: String = "ricochet"
const HEATMAP_ID: String = "heatmap"
const GHOST_TRAIL_ID: String = "ghost_trail"
const STAT_RANGE: String = "range_mult"
const STAT_WAVE: String = "wave_speed_mult"
const STAT_COOLDOWN: String = "cooldown_mult"
const STAT_LIFETIME: String = "dot_lifetime_mult"
const STAT_SWEEP: String = "sweep_radius_mult"
const STAT_DAMAGE: String = "damage_mult"
const STAT_RELOAD: String = "reload_mult"
const STAT_FIRE_INTERVAL: String = "fire_interval_mult"
const STAT_MOVE: String = "move_speed_mult"
const STAT_HEALTH: String = "max_health_mult"
const NO_PICK_INDEX: int = -1

## 0: a random seed each run. Anything else: the same picks every run (tests, playtests).
@export var rng_seed: int = 0
## Off: picks and banners are queued but never shown (choose_offer() still works).
@export var show_screens: bool = true

## Upgrade id -> level (1 = first level). Story upgrades are in here too.
var levels: Dictionary[String, int] = {}
## Ids the story gave (they don't count towards max_held).
var story: PackedStringArray = PackedStringArray()
var floors_cleared: int = 0
## floors_cleared at which the next pick is due.
var next_pick_at: int = 0
## A pick is due and waits for the next floor.
var pick_pending: bool = false
## The offers on screen now (empty when no pick is open).
var current_offers: Array[Dictionary] = []
var picks_taken: int = 0
var rng := RandomNumberGenerator.new()

var player: Player
var auto_scanner: AutoScanner
var echo: PulseEcho
var ghost_trail: GhostTrail
var hud_list: UpgradeListHud
var safe_room: SafeRoomRest
var screen: UpgradePickScreen

## Base stats of the player's emitter and sweep before any upgrade.
var _base: Dictionary = {}
## The move speed and max health multipliers last put on the player (apply() changes by the ratio).
var _applied_move: float = 1.0
var _applied_health: float = 1.0
## Story banners waiting for the next floor: [title, text].
var _banners: Array[PackedStringArray] = []


func _ready() -> void:
	if rng_seed != 0:
		rng.seed = rng_seed
	else:
		rng.randomize()
	player = _find_player()
	auto_scanner = AutoScanner.new()
	auto_scanner.name = "AutoScanner"
	add_child(auto_scanner)
	auto_scanner.set_player(player)
	echo = PulseEcho.new()
	echo.name = "PulseEcho"
	add_child(echo)
	echo.set_player(player)
	ghost_trail = GhostTrail.new()
	ghost_trail.name = "GhostTrail"
	add_child(ghost_trail)
	hud_list = UpgradeListHud.new()
	hud_list.name = "UpgradeList"
	hud_list.visible = false
	add_child(hud_list)
	safe_room = SafeRoomRest.new()
	safe_room.name = "SafeRoom"
	safe_room.setup(self)
	add_child(safe_room)
	screen = UpgradePickScreen.new()
	screen.name = "UpgradePickScreen"
	add_child(screen)
	screen.picked.connect(_on_screen_picked)
	next_pick_at = UpgradeRules.roll_interval(rng)
	if Data.flag(DATA_FILE, "story.kept_between_runs"):
		for id: String in saved_story_upgrades():
			if UpgradeRules.is_built(id) and not levels.has(id):
				levels[id] = 1
				story.append(id)
	Events.floor_completed.connect(_on_floor_completed)
	Events.floor_entered.connect(_on_floor_entered)
	Events.run_ended.connect(_on_run_ended)
	apply()


## Story upgrades unlocked in earlier runs (GameState.meta).
static func saved_story_upgrades() -> PackedStringArray:
	var out := PackedStringArray()
	for id: Variant in GameState.meta.get(META_KEY, []):
		out.append(str(id))
	return out


func level_of(id: String) -> int:
	return levels.get(id, 0)


func picked_count() -> int:
	return UpgradeRules.picked_count(levels, story)


## Gives `id` for free from the story (level 1, or nothing if already held). Saves it for later
## runs when story.kept_between_runs. Returns true if it was new.
func grant_story(id: String) -> bool:
	if not UpgradeRules.is_built(id) or levels.has(id):
		return false
	levels[id] = 1
	story.append(id)
	if Data.flag(DATA_FILE, "story.kept_between_runs"):
		var saved: Array = GameState.meta.get(META_KEY, [])
		if not saved.has(id):
			saved.append(id)
			GameState.meta[META_KEY] = saved
			GameState.save_meta()
	apply()
	story_granted.emit(id)
	return true


## The safe room claims the pick that would fall due on the floor just cleared, so it opens there
## instead of after the stairs. Returns true if a pick opened.
func claim_pick_now() -> bool:
	if not current_offers.is_empty() or floors_cleared + 1 < next_pick_at:
		return false
	next_pick_at = floors_cleared + 1 + UpgradeRules.roll_interval(rng)
	return open_pick()


## Opens a pick now (the offers for the current build). Returns false if nothing can be offered.
func open_pick() -> bool:
	# Upgrades the hub's workshop unlocks stay out until it is built (HubRules.locked_mods).
	current_offers = UpgradeRules.offers(levels, story, rng, HubRules.locked_mods(GameState.meta))
	pick_pending = false
	if current_offers.is_empty():
		return false
	pick_opened.emit(current_offers)
	if show_screens:
		screen.show_pick(current_offers, picked_count(), Data.integer(DATA_FILE, "picks.max_held"),
			Data.flag(DATA_FILE, "picks.allow_skip"))
	return true


## Takes offer `index` of the open pick (NO_PICK_INDEX skips). Returns false if there is no such offer.
func choose_offer(index: int) -> bool:
	if current_offers.is_empty():
		return false
	if index == NO_PICK_INDEX:
		_finish_pick(NO_PICK_INDEX)
		return true
	if index < 0 or index >= current_offers.size():
		return false
	var offer: Dictionary = current_offers[index]
	levels[offer[UpgradeRules.OFFER_ID]] = int(offer[UpgradeRules.OFFER_LEVEL])
	picks_taken += 1
	_finish_pick(index)
	apply()
	return true


## Puts the build onto the player: stat multipliers, auto scanner, echo.
func apply() -> void:
	if player == null or not is_instance_valid(player):
		_refresh_hud_list()
		build_changed.emit()
		return
	var emitter: PulseEmitter = player.emitter
	var sweep: PassiveSweep = player.sweep
	if _base.is_empty():
		_base = {
			"range_m": emitter.range_m, "wave_speed": emitter.wave_speed,
			"cooldown_s": emitter.cooldown_s, "dot_lifetime": emitter.dot_lifetime,
			"sweep_radius_m": sweep.radius_m if sweep != null else 0.0,
		}
	emitter.range_m = float(_base["range_m"]) * UpgradeRules.stat_mult(levels, STAT_RANGE)
	emitter.wave_speed = float(_base["wave_speed"]) * UpgradeRules.stat_mult(levels, STAT_WAVE)
	emitter.cooldown_s = float(_base["cooldown_s"]) * UpgradeRules.stat_mult(levels, STAT_COOLDOWN)
	emitter.dot_lifetime = float(_base["dot_lifetime"]) * UpgradeRules.stat_mult(levels, STAT_LIFETIME)
	if sweep != null:
		sweep.radius_m = float(_base["sweep_radius_m"]) * UpgradeRules.stat_mult(levels, STAT_SWEEP)
	if player.gun != null:
		player.gun.set_upgrade_mults(UpgradeRules.stat_mult(levels, STAT_DAMAGE),
			UpgradeRules.stat_mult(levels, STAT_RELOAD), UpgradeRules.stat_mult(levels, STAT_FIRE_INTERVAL))
	_apply_body()
	auto_scanner.set_level(level_of(AUTO_SCANNER_ID))
	echo.set_level(level_of(ECHO_ID))
	ghost_trail.set_level(level_of(GHOST_TRAIL_ID))
	var ricochet: int = level_of(RICOCHET_ID)
	emitter.ricochet_bounces = int(UpgradeRules.level_value(RICOCHET_ID, ricochet, "bounces", 0.0))
	emitter.ricochet_range_mult = UpgradeRules.level_value(RICOCHET_ID, ricochet, "bounce_range_mult", 0.0)
	emitter.heatmap_radius_m = UpgradeRules.level_value(HEATMAP_ID, level_of(HEATMAP_ID), "heat_radius_m", 0.0)
	_refresh_hud_list()
	build_changed.emit()


## Move speed and max health: by the ratio to what was applied before. Raising max health heals the
## health it adds; lowering it (an upgrade dropped) keeps health under the new max.
func _apply_body() -> void:
	var move: float = UpgradeRules.stat_mult(levels, STAT_MOVE)
	player.move_speed = player.move_speed / _applied_move * move
	_applied_move = move
	var health_mult: float = UpgradeRules.stat_mult(levels, STAT_HEALTH)
	var old_max: float = player.max_health
	player.max_health = old_max / _applied_health * health_mult
	_applied_health = health_mult
	if player.max_health > old_max and not player.dead:
		player.health += player.max_health - old_max
	player.health = minf(player.health, player.max_health)


func _refresh_hud_list() -> void:
	if hud_list != null:
		hud_list.show_build(levels, story)
		if not show_screens:
			hud_list.visible = false


## `chosen`: the offer taken (its card flies to the HUD list), or NO_PICK_INDEX.
func _finish_pick(chosen: int) -> void:
	current_offers = []
	screen.close_pick(chosen)


func _on_screen_picked(index: int) -> void:
	choose_offer(index)


func _on_floor_completed(floor_id: String) -> void:
	if GameState.run_state != GameState.RunState.RUNNING:
		return
	floors_cleared += 1
	var grant: String = UpgradeRules.story_grant(floor_id)
	if not grant.is_empty() and grant_story(grant):
		_banners.append(PackedStringArray([UpgradeRules.story_title(floor_id),
			"%s: %s" % [UpgradeRules.display_name(grant), UpgradeRules.story_text(floor_id)]]))
	if floors_cleared >= next_pick_at:
		pick_pending = true
		next_pick_at = floors_cleared + UpgradeRules.roll_interval(rng)


## A new floor (after the stairs): show what waits, story banner first, then the pick.
func _on_floor_entered(_floor_id: String) -> void:
	if GameState.run_state != GameState.RunState.RUNNING:
		return
	while not _banners.is_empty():
		var banner: PackedStringArray = _banners.pop_front()
		if show_screens:
			screen.show_banner(banner[0], banner[1])
	if pick_pending:
		open_pick()


## The run is over (death or the act cleared): nothing stays open or paused.
func _on_run_ended(_summary: Dictionary) -> void:
	pick_pending = false
	_banners.clear()
	if not current_offers.is_empty():
		_finish_pick(NO_PICK_INDEX)


func _find_player() -> Player:
	var scope: Node = get_parent() if get_parent() != null else self
	for node: Node in get_tree().get_nodes_in_group(PLAYER_GROUP):
		if node is Player and scope.is_ancestor_of(node):
			return node as Player
	return null
