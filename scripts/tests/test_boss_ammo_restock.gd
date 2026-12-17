extends XenoTestScene
## Test: ammo on a boss floor (BossAmmoRestock, data/drops.json boss_restock) on the Act 1 boss floor.
## - The BossFloor adds a restock that watches its boss.
## - Nothing drops while the boss sleeps, however low the player is.
## - Once the boss is awake and the player is low (rounds in all at or under below_fraction of
##   reserve_max), an ammo box drops distance_m from the player, on the floor, away from the boss,
##   after first_delay_s. Only one lies on the floor at a time.
## - Picking it up refills the reserve; with plenty of rounds nothing more drops; low again, the next
##   box comes interval_s later. When the boss is dead nothing more drops.
## Play (F6): the boss floor with the restock running; wake the boss and shoot your reserve away.

const DATA_FILE: String = "drops"
const KEY: String = "boss_restock."
const NAV_SNAP_M: float = 0.6
const SETTLE_FRAMES: int = 4
const SLACK_FRAMES: int = 20
const SAFE_S: float = 1000.0
## Short waits for the test, so it runs fast (the data values are checked first).
const TEST_DELAY_S: float = 0.3
const TEST_INTERVAL_S: float = 0.5
const TEST_MOVE_S: float = 0.4
## Where the player stands from the boss for the check (metres on the ground).
const PLAYER_OFFSET: Vector3 = Vector3(0.0, 0.0, 5.0)
const LOW_MAGAZINE: int = 3
const DISTANCE_SLACK_M: float = 0.5

@onready var _floor: BossFloor = $Level
@onready var _player: Player = $Player

var _boss: Boss
var _restock: BossAmmoRestock


func setup() -> void:
	_player.global_position = _floor.get_spawn("PlayerSpawn")
	for pickup: Node in get_tree().get_nodes_in_group(&"pickup"):
		pickup.queue_free()


func run_checks() -> void:
	await wait_physics_frames(SETTLE_FRAMES)
	check(await LevelRules.wait_for_navigation(_floor, _floor.get_spawn("PlayerSpawn"), NAV_SNAP_M), "the boss floor's navigation mesh is ready")
	_restock = _floor.restock
	var bosses: Array[Boss] = _floor.get_bosses()
	check(_restock != null and bosses.size() == 1 and _restock.bosses == bosses, "the boss floor adds an ammo restock that watches its boss")
	if _restock == null or bosses.is_empty():
		return
	_boss = bosses[0]
	check(_restock.enabled and is_equal_approx(_restock.interval_s, Data.num(DATA_FILE, KEY + "interval_s"))
		and _restock.pickup_id == Data.text(DATA_FILE, KEY + "pickup_id"), "it reads data/drops.json boss_restock")
	_restock.first_delay_s = TEST_DELAY_S
	_restock.interval_s = TEST_INTERVAL_S
	_player.invulnerable_left = SAFE_S
	_make_low()
	await wait_physics_frames(_frames(TEST_DELAY_S * 2.0))
	check(not _boss.awake and _restock.restocks == 0, "nothing drops while the boss sleeps")

	# Wake it here, not by walking into its arena (BossArena holds it asleep until then).
	_boss.held_asleep = false
	_boss.wake()
	# Hold the boss still so the distances stay put.
	_boss.set_physics_process(false)
	_player.global_position = _boss.global_position + PLAYER_OFFSET
	await wait_physics_frames(SETTLE_FRAMES)
	_make_low()
	check(_restock.player_is_low(_player), "%d rounds in all is low (limit %.0f)" % [_player.gun.total_rounds(), _player.gun.reserve_max * _restock.below_fraction])
	check(await _wait_until(func() -> bool: return _restock.restocks == 1, _frames(TEST_DELAY_S) + SLACK_FRAMES),
		"the boss awake and the player low, an ammo box drops")
	var box: Pickup = _restock.current_box()
	check(box != null and box.kind == Pickup.KIND_AMMO, "it is an ammo box")
	if box == null:
		return
	var flat: Vector3 = box.global_position - _player.global_position
	flat.y = 0.0
	check(absf(flat.length() - _restock.distance_m) < DISTANCE_SLACK_M or flat.length() < DISTANCE_SLACK_M,
		"%.1f m from the player" % flat.length())
	check(_flat(box.global_position, _boss.global_position) > _flat(_player.global_position, _boss.global_position),
		"on the side away from the boss")
	check(absf(box.global_position.y - _player.global_position.y) < 1.0, "on the floor")
	await wait_physics_frames(_frames(TEST_INTERVAL_S * 2.0))
	check(_restock.restocks == 1, "only one restock box lies on the floor at a time")
	check(is_equal_approx(_restock.move_after_s, Data.num(DATA_FILE, KEY + "move_after_s")), "it reads move_after_s")
	_restock.box_age_s = 0.0
	_restock.move_after_s = TEST_MOVE_S
	await wait_physics_frames(_frames(TEST_MOVE_S * 1.5))
	check(_restock.moves == 1 and _restock.restocks == 1 and _restock.current_box() != null and _restock.current_box() != box,
		"a box nobody takes is dropped again near the player, not counted as a new one (moves %d, restocks %d)" % [_restock.moves, _restock.restocks])
	box = _restock.current_box()
	if box == null:
		return
	check(absf(box.global_position.y - _player.global_position.y) < 1.0, "the moved box is on the player's floor too")
	_restock.move_after_s = SAFE_S

	var reserve_before: int = _player.gun.reserve
	check(box.try_collect(_player) and _player.gun.reserve == reserve_before + Data.integer("pickups", "ammo.amount"),
		"picking it up adds %d rounds" % Data.integer("pickups", "ammo.amount"))
	_player.gun.reserve = _player.gun.reserve_max
	await wait_physics_frames(_frames(TEST_INTERVAL_S * 2.0))
	check(_restock.restocks == 1, "with plenty of rounds nothing more drops")
	_make_low()
	check(await _wait_until(func() -> bool: return _restock.restocks == 2, _frames(TEST_INTERVAL_S) + SLACK_FRAMES),
		"low again, the next box comes interval_s later")

	_boss.exposed_left = _boss.exposed_s
	_boss.take_damage(_boss.health + 1.0, _boss.global_position, _player.global_position)
	var box2: Pickup = _restock.current_box()
	if box2 != null:
		box2.try_collect(_player)
	_make_low()
	await wait_physics_frames(_frames(TEST_INTERVAL_S * 2.0))
	check((not is_instance_valid(_boss) or _boss.dead) and _restock.restocks == 2, "with the boss dead nothing more drops")


func _make_low() -> void:
	_player.gun.reserve = 0
	_player.gun.magazine = LOW_MAGAZINE


func _frames(seconds: float) -> int:
	return ceili(seconds * Engine.physics_ticks_per_second)


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _wait_until(done: Callable, max_frames: int) -> bool:
	for _i: int in max_frames:
		if done.call():
			return true
		await get_tree().physics_frame
	return done.call()
