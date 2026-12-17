extends XenoTestScene
## Test: the boss arena lock (BossArena, ArenaDoor, Boss.held_asleep) on Act 1's boss floor
## (scenes/levels/pump_halls_boss.tscn, made by tools/gen_pump_halls_boss.py). Brian, 2026-12-17:
## the foreman must not activate until you are in his room; then you are locked in until he dies.
## - The floor's BossArena holds the foreman asleep and has one door per open doorway of the arena
##   room (the doorways the layout sealed get none); every door starts down, clear, not colliding.
## - Outside the room, even within wake_radius_m, the boss sleeps; shots, pulses, the focus beam
##   and an EMP neither wake nor hurt it. Standing in the doorway (inside the room's box but less
##   than enter_margin_m in) doesn't seal it either.
## - Walking in seals it: the doors rise over close_s (a ray through each doorway then hits a door
##   in group "door"), the slam plays and the camera shakes; the boss wakes wake_delay_s later and
##   its health bar shows.
## - Its death opens the doors (and the locked exit): after open_s they are down and clear again.
## Play (F6): the boss floor. WASD to walk into the arena; watch the doorways behind you shut.
## All numbers are placeholders (data/levels.json boss_arena).

const LEVELS_FILE: String = "levels"
const ENEMY_FILE: String = "enemies"
const KEY: String = "boss_arena."
const NAV_SNAP_M: float = 0.6
const SETTLE_FRAMES: int = 4
const SLACK_FRAMES: int = 20
const OUTSIDE_FRAMES: int = 90
const PHYSICS_FPS: float = 60.0
const TEST_DAMAGE: float = 100.0
const SAFE_S: float = 1000.0
## Ray height through a doorway (the door is 2.4 m tall) and how far either side of it to cast.
const RAY_HEIGHT_M: float = 1.2
const RAY_REACH_M: float = 2.5
## Rays cast this far right of a doorway's centre, clear of the corridor's dressing.
const RAY_SIDE_M: float = 0.5
const WORLD_MASK: int = 1

@onready var _floor: BossFloor = $Level
@onready var _player: Player = $Player

var _arena: BossArena
var _boss: Boss
var _shakes: int = 0
var _sealed: int = 0
var _unsealed: int = 0


func setup() -> void:
	_player.global_position = _floor.get_spawn("PlayerSpawn")
	if is_headless():
		for pickup: Node in get_tree().get_nodes_in_group(&"pickup"):
			pickup.queue_free()


func run_checks() -> void:
	await wait_physics_frames(SETTLE_FRAMES)
	check(await LevelRules.wait_for_navigation(_floor, _floor.get_spawn("PlayerSpawn"), NAV_SNAP_M), "the boss floor's navigation mesh is ready")
	_check_arena()
	if _arena == null or _boss == null:
		return
	_player.invulnerable_left = SAFE_S
	Events.camera_shake_requested.connect(func(_s: float, _d: float) -> void: _shakes += 1)
	_arena.sealed.connect(func() -> void: _sealed += 1)
	_arena.unsealed.connect(func() -> void: _unsealed += 1)
	await _check_held_outside()
	await _check_doorway_edge()
	await _check_seal_and_wake()
	await _check_release()


func _check_arena() -> void:
	var arenas: Array[Node] = _floor.find_children("*", "Node3D", true, false).filter(func(n: Node) -> bool: return n is BossArena)
	check(arenas.size() == 1, "the boss floor has one boss arena")
	if arenas.is_empty():
		return
	_arena = arenas[0] as BossArena
	_boss = _arena.get_boss()
	check(_boss != null and _boss.enemy_type == &"boss_act1" and _floor.get_bosses().has(_boss), "it holds the floor's boss, the foreman (boss_act1)")
	check(_arena.get_room() != null and _arena.get_room().name == "Arena"
		and BossArena.is_inside(_arena.get_room(), _boss.global_position, 0.0, Data.num("run", "floor_transition.floor_height_m")),
		"its room is the Arena, the room the boss spawns in")
	if _boss == null or _arena.get_room() == null:
		return
	var open_sockets: int = _arena.get_room().get_open_sockets().size()
	check(_arena.doors.size() == open_sockets and open_sockets == 2, "one door per open doorway of the arena (%d doors, %d doorways)" % [_arena.doors.size(), open_sockets])
	check(_arena.doors.all(func(d: ArenaDoor) -> bool: return d.is_clear and not d.is_closed and d.is_in_group(ArenaDoor.GROUP)),
		"every door starts down and clear, in group door")
	check(_boss.held_asleep and not _boss.awake, "the boss is held asleep")
	var unseen: PackedStringArray = LevelRules.unseen_violations(_floor)
	check(unseen.is_empty(), "the doors' black meshes are on the unseen layer only %s" % unseen)
	for door: ArenaDoor in _arena.doors:
		check(_ray_hits(door) == null, "doorway %s is open before the seal" % door.name)


func _check_held_outside() -> void:
	# In the corridor south of the arena: within wake_radius_m of the boss, outside its room.
	var outside: Vector3 = _arena.get_room().to_global(Vector3(0.0, 0.0, _half_z() + 1.0))
	_put_player(outside)
	await wait_physics_frames(OUTSIDE_FRAMES)
	check(_flat(_boss.global_position, _player.global_position) < _boss.wake_radius, "the player stands within wake radius (%.1f m)" % _flat(_boss.global_position, _player.global_position))
	check(not _boss.awake and not _arena.is_sealed, "outside the room the boss sleeps and the arena stays open")
	var health: float = _boss.health
	_boss.take_damage(TEST_DAMAGE, _boss.global_position, _player.global_position)
	_boss.on_pulse_hit(_boss.global_position, _player.global_position)
	_boss.on_focus_hit(_boss.global_position, _player.global_position)
	_boss.on_emp(_player.global_position)
	check(not _boss.awake and is_equal_approx(_boss.health, health) and not _boss.is_exposed(),
		"shots, a pulse, the focus beam and an EMP from outside neither wake nor hurt it")


func _check_doorway_edge() -> void:
	var margin: float = Data.num(LEVELS_FILE, KEY + "enter_margin_m")
	var edge: Vector3 = _arena.get_room().to_global(Vector3(RAY_SIDE_M, 0.0, _half_z() - margin * 0.5))
	_put_player(edge)
	await wait_physics_frames(SLACK_FRAMES)
	check(not _arena.is_sealed and not _boss.awake, "standing in the doorway (less than %.1f m in) doesn't seal it" % margin)


func _check_seal_and_wake() -> void:
	var margin: float = Data.num(LEVELS_FILE, KEY + "enter_margin_m")
	var inside: Vector3 = _arena.get_room().to_global(Vector3(0.0, 0.0, _half_z() - margin - 1.0))
	_put_player(inside)
	check(await _wait_until(func() -> bool: return _arena.is_sealed, SLACK_FRAMES), "walking in seals the arena")
	check(_sealed == 1 and _shakes >= 1, "the seal fires once, with a camera shake")
	check((_arena.get_node("SlamSound") as AudioStreamPlayer).stream != null, "and a slam sound")
	check(_arena.doors.all(func(d: ArenaDoor) -> bool: return d.is_closed), "every door is closing")
	check(not _boss.awake, "the boss doesn't wake the moment the doors move")
	await wait_physics_frames(_seconds(Data.num(LEVELS_FILE, KEY + "close_s")) + SETTLE_FRAMES)
	for door: ArenaDoor in _arena.doors:
		var hit: Object = _ray_hits(door)
		check(hit == door, "doorway %s is shut: a ray through it hits the door" % door.name)
	var bar := _boss.get_node("HealthBar") as BossHealthBar
	var wake_frames: int = _seconds(Data.num(LEVELS_FILE, KEY + "wake_delay_s"))
	check(await _wait_until(func() -> bool: return _boss.awake, wake_frames + SLACK_FRAMES), "the boss wakes after %.1f s" % Data.num(LEVELS_FILE, KEY + "wake_delay_s"))
	check(not _boss.held_asleep, "and is no longer held")
	await get_tree().process_frame
	check(bar.is_showing(), "its health bar shows")
	var health: float = _boss.health
	_boss.take_damage(TEST_DAMAGE, _boss.global_position, _player.global_position)
	check(_boss.health < health, "now shots hurt it")


func _check_release() -> void:
	_boss.exposed_left = _boss.exposed_s
	_boss.take_damage(_boss.health + TEST_DAMAGE, _boss.global_position, _player.global_position)
	check(_boss.dead and _arena.is_released and _unsealed == 1, "its death unseals the arena, once")
	check((_arena.get_node("OpenSound") as AudioStreamPlayer).playing, "with the doors' grinding sound")
	await wait_physics_frames(_seconds(Data.num(LEVELS_FILE, KEY + "open_s")) + SETTLE_FRAMES)
	check(_arena.doors.all(func(d: ArenaDoor) -> bool: return d.is_clear and not d.is_closed), "after open_s every door is down and clear")
	for door: ArenaDoor in _arena.doors:
		check(_ray_hits(door) == null, "doorway %s is open again" % door.name)
	var exit := get_tree().get_nodes_in_group(LockedExit.GROUP).filter(func(n: Node) -> bool: return n is LockedExit)[0] as LockedExit
	check(exit.is_open, "the floor's locked exit opens on the same death")
	check(not _player.dead, "the player lived through the test")


# --- Helpers ---

## The arena's half depth (m), along its local z.
func _half_z() -> float:
	return float(_arena.get_room().size_cells.y) * RoomModule.CELL_M * 0.5


## What a world ray straight through `door`'s doorway hits (null for nothing), at RAY_HEIGHT_M over
## the arena's floor.
func _ray_hits(door: ArenaDoor) -> Object:
	var basis: Basis = door.global_transform.basis
	var centre: Vector3 = door.global_position + basis.x.normalized() * RAY_SIDE_M
	centre.y = _arena.get_room().global_position.y + RAY_HEIGHT_M
	var through: Vector3 = basis.z.normalized() * RAY_REACH_M
	var query := PhysicsRayQueryParameters3D.create(centre + through, centre - through, WORLD_MASK)
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	return hit.get("collider") as Object


func _put_player(pos: Vector3) -> void:
	_player.global_position = Vector3(pos.x, _player.global_position.y, pos.z)
	_player.velocity = Vector3.ZERO


func _wait_until(condition: Callable, max_frames: int) -> bool:
	for _i: int in max_frames:
		if condition.call():
			return true
		await get_tree().physics_frame
	return condition.call()


func _seconds(s: float) -> int:
	return ceili(s * PHYSICS_FPS)


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
