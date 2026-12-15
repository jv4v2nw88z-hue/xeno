extends XenoTestScene
## Test: the safe room between floors (SafeRoomRest, data/safe_room.json) and the HUD list of held
## upgrades (UpgradeListHud, mods.json hud_list), in a real run (run_pump_halls_01.tscn).
## Walking into the floor's safe room lights it with a free silent pulse, heals up to
## heal_to_fraction, adds a magazine of reserve, tops the battery up to battery_refill_to_pct, and
## opens a pick that falls due on this floor right there (not again after the stairs). It happens
## once per floor. The HUD list shows each held upgrade with its level, story ones first and marked.
## Uses its own save file and doesn't change scene.
## Play (F6): a real run with the player standing just outside floor 1's safe room, hurt and low on
## battery. Walk in.

const TEST_META_PATTERN: String = "user://test_upgrades_safe_room_meta_%d.json"
const RUN_SCENE_PATH: String = "res://scenes/run/run_pump_halls_01.tscn"
const SEED: int = 913
const SETTLE_FRAMES: int = 10
const STEP_FRAMES: int = 4
const DATA_FILE: String = "safe_room"
const AUTO_SCANNER: String = "auto_scanner"
const LOW_HEALTH_FRACTION: float = 0.2
const LOW_BATTERY_PCT: float = 5.0
## How far outside the zone the player waits before walking in (m, along +X).
const OUTSIDE_M: float = 12.0
const NEVER: int = 999
const FLOOR_2: String = "pump_halls_02"
const RUN_FILE: String = "run"
const TRANSITION_KEY: String = "floor_transition."
## Seconds past the descent (descent_s + old_floor_fade_s) before a floor change counts as stuck.
const DESCENT_SPARE_S: float = 2.0

var _meta_path: String = TEST_META_PATTERN % ProjectSettings.globalize_path("res://").hash()
var _run: RunScene
var _upgrades: RunUpgrades
var _player: Player
var _zone: Area3D
var _entered: Array[String] = []


func setup() -> void:
	GameState.scene_changes_enabled = false
	GameState.meta_path = _meta_path
	if FileAccess.file_exists(_meta_path):
		DirAccess.remove_absolute(_meta_path)
	GameState.load_meta()
	_run = (load(RUN_SCENE_PATH) as PackedScene).instantiate() as RunScene
	_run.name = "Run"
	(_run.get_node(^"Upgrades") as RunUpgrades).rng_seed = SEED
	add_child(_run)
	if not is_headless():
		_play_mode.call_deferred()


func run_checks() -> void:
	Events.floor_entered.connect(_on_floor_entered)
	await wait_physics_frames(SETTLE_FRAMES)
	_upgrades = _run.get_node(^"Upgrades") as RunUpgrades
	_player = _upgrades.player
	var rest: SafeRoomRest = _upgrades.safe_room
	_zone = _find_zone()
	check(rest != null and _zone != null, "the run has a safe room rest and floor 1 has a safe zone")
	if rest == null or _zone == null:
		return
	var list: UpgradeListHud = _upgrades.hud_list
	check(list != null and list.lines.is_empty() and not list.visible, "the HUD list is hidden while nothing is held")

	# Hurt, low on battery, a pick due when this floor is done.
	_player.health = _player.max_health * LOW_HEALTH_FRACTION
	_player.emitter.battery_pct = LOW_BATTERY_PCT
	var reserve_before: int = _player.gun.reserve
	_upgrades.next_pick_at = _upgrades.floors_cleared + 1
	var cloud := get_tree().get_first_node_in_group(PointCloud.GROUP) as PointCloud
	var written_before: int = cloud.total_written

	await _walk_in()
	check(rest.rests == 1, "walking into the safe room rests once")
	var heal_to: float = _player.max_health * Data.num(DATA_FILE, "heal_to_fraction")
	check(_player.health >= heal_to - 0.01, "health goes up to %d%% (%.0f of %.0f)" % [roundi(Data.num(DATA_FILE, "heal_to_fraction") * 100.0), _player.health, _player.max_health])
	var mag_rounds: int = _player.gun.magazine_size * Data.integer(DATA_FILE, "ammo_magazines")
	check(_player.gun.reserve == mini(reserve_before + mag_rounds, _player.gun.reserve_max), "the reserve gets %d more rounds (%d)" % [mag_rounds, _player.gun.reserve])
	check(_player.emitter.battery_pct >= Data.num(DATA_FILE, "battery_refill_to_pct") - 0.01, "the battery is topped up (%.0f%%)" % _player.emitter.battery_pct)
	check(rest.light.active and rest.light.silent and cloud.total_written > written_before, "a silent pulse lights the room")
	await get_tree().process_frame
	check(not _upgrades.current_offers.is_empty(), "the pick due on this floor opens in the safe room")
	check(get_tree().paused, "and pauses the game like any pick")
	check(_upgrades.next_pick_at > _upgrades.floors_cleared + 1, "the next pick is rolled again from here (%d)" % _upgrades.next_pick_at)
	var picked: String = _upgrades.current_offers[0][UpgradeRules.OFFER_ID]
	_upgrades.choose_offer(0)
	check(not get_tree().paused, "taking a card unpauses")
	check(list.visible and list.lines.size() == 1 and list.lines[0].contains(UpgradeRules.display_name(picked)) and list.lines[0].contains(Data.text(UpgradeRules.DATA_FILE, "hud_list.level_text") % 1),
		"the HUD list shows the pick with its level (%s)" % str(list.lines))

	# Once per floor: walking out and in again does nothing.
	await _walk_out()
	await _walk_in()
	check(rest.rests == 1, "a second visit on the same floor doesn't rest again")

	# Finishing the floor: no second pick after the stairs, and the story upgrade lands on top.
	Events.floor_completed.emit(_run.current_floor_id())
	check(not _upgrades.pick_pending, "the claimed pick doesn't open again after the stairs")
	check(list.lines.size() == 2 and list.lines[0].contains(Data.text(UpgradeRules.DATA_FILE, "hud_list.story_tag")) and list.lines[0].contains(UpgradeRules.display_name(AUTO_SCANNER)),
		"the story upgrade is listed first and marked (%s)" % str(list.lines))

	# The next floor's safe room rests again; with no pick due, none opens.
	_upgrades.next_pick_at = NEVER
	await _wait_for_floor(FLOOR_2)
	check(_run.current_floor_id() == FLOOR_2, "the run goes on to floor 2")
	await wait_physics_frames(SETTLE_FRAMES)
	_zone = _find_zone()
	check(_zone != null, "floor 2 has its own safe zone")
	if _zone == null:
		return
	await _walk_in()
	await get_tree().process_frame
	check(rest.rests == 2 and _upgrades.current_offers.is_empty(), "a new floor's safe room rests again, with no pick when none is due")


func _find_zone() -> Area3D:
	for node: Node in get_tree().get_nodes_in_group(SafeRoomRest.ZONE_GROUP):
		if node is Area3D and _run.is_ancestor_of(node):
			return node as Area3D
	return null


## Waits through the descent until floor_entered(floor_id) fires, or gives up after the descent's
## own length plus DESCENT_SPARE_S.
func _wait_for_floor(floor_id: String) -> void:
	var limit_s: float = Data.num(RUN_FILE, TRANSITION_KEY + "descent_s") + Data.num(RUN_FILE, TRANSITION_KEY + "old_floor_fade_s") + DESCENT_SPARE_S
	var frames: int = ceili(limit_s * Engine.physics_ticks_per_second)
	for i: int in frames:
		if not _entered.is_empty() and _entered[-1] == floor_id:
			return
		await get_tree().physics_frame


func _on_floor_entered(floor_id: String) -> void:
	_entered.append(floor_id)


func _walk_in() -> void:
	_player.global_position = _zone.global_position
	await wait_physics_frames(STEP_FRAMES)


func _walk_out() -> void:
	_player.global_position = _zone.global_position + Vector3(OUTSIDE_M, 0.0, 0.0)
	await wait_physics_frames(STEP_FRAMES)


func _play_mode() -> void:
	await wait_physics_frames(SETTLE_FRAMES)
	var upgrades := _run.get_node(^"Upgrades") as RunUpgrades
	var zone: Area3D = null
	for node: Node in get_tree().get_nodes_in_group(SafeRoomRest.ZONE_GROUP):
		if node is Area3D and _run.is_ancestor_of(node):
			zone = node as Area3D
	if zone == null or upgrades.player == null:
		return
	upgrades.player.health = upgrades.player.max_health * LOW_HEALTH_FRACTION
	upgrades.player.emitter.battery_pct = LOW_BATTERY_PCT
	upgrades.next_pick_at = upgrades.floors_cleared + 1
	upgrades.player.global_position = zone.global_position + Vector3(0.0, 0.0, OUTSIDE_M * 0.5)
