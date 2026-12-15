class_name BossAmmoRestock
extends Node3D
## Ammo on a boss floor (Brian, Dec 15, 2026: "Yes add boss ammo"; the end-to-end playtest found
## the bosses outlast what a player can carry). A BossFloor adds one of these as a child.
## While a boss on the floor is awake and alive, and the player is low (their rounds in all, magazine
## plus reserve, at or under below_fraction of their weapon's reserve_max), an ammo box
## (pickup_id, data/pickups.json) is dropped near the player every interval_s, first_delay_s after
## the boss wakes. Only one restock box lies on the floor at a time; the next one waits interval_s
## after the last was picked up. The box lands distance_m from the player, on the side away from the
## boss when it can (it tries the directions in try_angles_deg, each needing floor under it and no
## wall between it and the player, with its floor within max_floor_step_m of the player's floor, so it
## doesn't land on a rock or a ledge), and draws its case once so it reads in the dark. A box nobody
## takes for move_after_s is dropped again near the player (it may lie where they can't get to).
## It stops when every boss is dead. Tuning: data/drops.json boss_restock (placeholders).

## A restock box was dropped (tests, debug).
signal restocked(pickup: Pickup)

const DATA_FILE: String = "drops"
const KEY: String = "boss_restock."
const PICKUP_SCENE: String = "res://scenes/pickups/%s.tscn"
## Physics layer 1 (world): floors and walls.
const WORLD_MASK: int = 1
## Rays look for the floor from this far above the spot to this far below it.
const FLOOR_RAY_UP_M: float = 2.0
const FLOOR_RAY_DOWN_M: float = 4.0
## The line from the player to a spot is checked at this height (over low props, under walls).
const SIGHT_HEIGHT_M: float = 1.0

var enabled: bool
var interval_s: float
var first_delay_s: float
var below_fraction: float
var distance_m: float
var pickup_id: String
var try_angles_deg: PackedFloat32Array = PackedFloat32Array()
var max_floor_step_m: float
var move_after_s: float
## The bosses it watches (BossFloor sets them when it adds this).
var bosses: Array[Boss] = []

## Restock boxes dropped so far (tests).
var restocks: int = 0
## Seconds until the next box may drop.
var wait_left: float = 0.0
## Seconds the box on the floor has lain there untaken.
var box_age_s: float = 0.0
## Boxes dropped again because nobody took them (tests).
var moves: int = 0

var _box: Pickup
var _woke: bool = false
var _scene: PackedScene


func _ready() -> void:
	enabled = Data.flag(DATA_FILE, KEY + "enabled")
	interval_s = Data.num(DATA_FILE, KEY + "interval_s")
	first_delay_s = Data.num(DATA_FILE, KEY + "first_delay_s")
	below_fraction = Data.num(DATA_FILE, KEY + "below_fraction")
	distance_m = Data.num(DATA_FILE, KEY + "distance_m")
	pickup_id = Data.text(DATA_FILE, KEY + "pickup_id")
	try_angles_deg = Data.floats(DATA_FILE, KEY + "try_angles_deg")
	max_floor_step_m = Data.num(DATA_FILE, KEY + "max_floor_step_m")
	move_after_s = Data.num(DATA_FILE, KEY + "move_after_s")
	var path: String = PICKUP_SCENE % pickup_id
	if ResourceLoader.exists(path):
		_scene = load(path) as PackedScene
	else:
		push_error("BossAmmoRestock: no pickup scene for %s (%s)" % [pickup_id, path])


## The restock box lying on the floor now, or null.
func current_box() -> Pickup:
	if _box != null and (not is_instance_valid(_box) or _box.collected):
		_box = null
	return _box


## True while the player's rounds are low enough for a restock.
func player_is_low(player: Player) -> bool:
	if player == null or player.gun == null:
		return false
	var gun: Gun = player.gun
	return float(gun.total_rounds()) <= float(gun.reserve_max) * below_fraction


func _physics_process(delta: float) -> void:
	if not enabled or _scene == null:
		return
	var boss: Boss = _awake_boss()
	if boss == null:
		return
	if not _woke:
		_woke = true
		wait_left = first_delay_s
	if current_box() != null:
		wait_left = interval_s
		box_age_s += delta
		if box_age_s >= move_after_s:
			_move_box(boss)
		return
	wait_left = maxf(wait_left - delta, 0.0)
	if wait_left > 0.0:
		return
	var player := get_tree().get_first_node_in_group(Player.GROUP) as Player
	if player == null or player.dead or not player_is_low(player):
		return
	_drop(player, boss)


## Drops a box near `player` now (also for tests). Returns it, or null if there was no scene.
func drop_now() -> Pickup:
	var player := get_tree().get_first_node_in_group(Player.GROUP) as Player
	var boss: Boss = _awake_boss()
	if player == null:
		return null
	return _drop(player, boss)


func _drop(player: Player, boss: Boss) -> Pickup:
	if _scene == null:
		return null
	var pickup := _scene.instantiate() as Pickup
	add_child(pickup)
	var spot: Vector3 = _spot_near(player, boss)
	pickup.global_position = spot
	pickup.on_pulse_hit(spot, spot)
	_box = pickup
	box_age_s = 0.0
	restocks += 1
	wait_left = interval_s
	restocked.emit(pickup)
	return pickup


## A spot distance_m from the player with floor under it and nothing between them, turned away from
## the boss when it can; the player's own feet if no direction works.
func _spot_near(player: Player, boss: Boss) -> Vector3:
	var from: Vector3 = player.global_position
	var away: Vector3 = Vector3.FORWARD
	if boss != null:
		away = from - boss.global_position
		away.y = 0.0
		away = away.normalized() if away.length() > 0.0 else Vector3.FORWARD
	var space: PhysicsDirectSpaceState3D = player.get_world_3d().direct_space_state
	var own_floor: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(from + Vector3.UP * FLOOR_RAY_UP_M, from + Vector3.DOWN * FLOOR_RAY_DOWN_M, WORLD_MASK))
	var floor_y: float = (own_floor["position"] as Vector3).y if not own_floor.is_empty() else from.y
	for angle: float in try_angles_deg:
		var dir: Vector3 = away.rotated(Vector3.UP, deg_to_rad(angle))
		var spot: Vector3 = from + dir * distance_m
		var sight := PhysicsRayQueryParameters3D.create(from + Vector3.UP * SIGHT_HEIGHT_M, spot + Vector3.UP * SIGHT_HEIGHT_M, WORLD_MASK)
		if not space.intersect_ray(sight).is_empty():
			continue
		var down := PhysicsRayQueryParameters3D.create(spot + Vector3.UP * FLOOR_RAY_UP_M, spot + Vector3.DOWN * FLOOR_RAY_DOWN_M, WORLD_MASK)
		var hit: Dictionary = space.intersect_ray(down)
		if hit.is_empty() or absf((hit["position"] as Vector3).y - floor_y) > max_floor_step_m:
			continue
		return hit["position"]
	return from


## Drops the untaken box again near the player (it counts as a move, not a new restock).
func _move_box(boss: Boss) -> void:
	var player := get_tree().get_first_node_in_group(Player.GROUP) as Player
	if player == null or player.dead:
		box_age_s = 0.0
		return
	_box.queue_free()
	_box = null
	restocks -= 1
	moves += 1
	_drop(player, boss)


## The first boss it watches that is awake and alive, or null.
func _awake_boss() -> Boss:
	for boss: Variant in bosses:
		if is_instance_valid(boss) and (boss as Boss).awake and not (boss as Boss).dead:
			return boss as Boss
	return null
