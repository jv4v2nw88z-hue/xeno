extends XenoTestScene
## Test: pickup drops (data/drops.json). Asleep until the run enters the floor; then empty pickup
## spawns may get a pickup (placed ones stay), and kills may drop one where the enemy died: a
## chance per enemy type, the medkit likelier when you're hurt, a sure drop after pity_kills dry
## kills, at most max_alive on the floor, and only for kills on this floor.
## Play (F6): the drops are live from the start. Shoot the Drifter east of you (LMB): it may leave
## a case behind (amber outline). Pulse (Space) to find the filled spawns.

const SETTLE_FRAMES: int = 10
const DROP_FRAMES: int = 3
const SEED: int = 7
const POS_TOLERANCE_M: float = 0.1
const KILL_SPOT := Vector3(-4.0, 0.0, 2.0)
const LOW_HEALTH: float = 0.1
const DRIFTER_SCENE: PackedScene = preload("res://scenes/enemies/drifter.tscn")

var _dropped: Array[Pickup] = []

@onready var _level: GreyBoxLevel = $GreyBox01
@onready var _player: Player = $Player
@onready var _drops: PickupDrops = $PickupDrops
@onready var _drifter: Drifter = $Drifter


func setup() -> void:
	_player.global_position = _level.get_spawn("PlayerSpawn")
	_drops.rng.seed = SEED
	if not is_headless():
		_drops.go_live.call_deferred()


func run_checks() -> void:
	await wait_physics_frames(SETTLE_FRAMES)
	_drops.pickup_dropped.connect(func(p: Pickup, _t: StringName) -> void: _dropped.append(p))
	var stand_in := DRIFTER_SCENE.instantiate() as Drifter

	# Asleep before the run enters the floor.
	Events.enemy_killed.emit(stand_in, KILL_SPOT)
	await wait_physics_frames(DROP_FRAMES)
	check(not _drops.live and _drops.kills_seen == 0 and _dropped.is_empty(), "before the floor is entered, kills drop nothing")

	# Spawn fill: every empty marker (chance 1 here), the placed medkit stays alone.
	var empty: Array[Marker3D] = []
	for node: Node in find_children("*", "Marker3D", true, false):
		if node.is_in_group(PickupDrops.PICKUP_SPAWN_GROUP) and not PickupDrops._holds_pickup(node):
			empty.append(node as Marker3D)
	_drops.fill_chance = 1.0
	Events.floor_entered.emit(_drops.floor_id)
	check(_drops.live, "Events.floor_entered for its floor wakes it")
	var filled_ok: bool = _drops.spawns_filled == empty.size() and empty.size() > 0
	for marker: Marker3D in empty:
		var pickup: Pickup = _pickup_in(marker)
		filled_ok = filled_ok and pickup != null and _drops.fill_weights.has(pickup.pickup_id)
	check(filled_ok, "it fills each empty pickup spawn with a pickup from spawn_fill.weights (%d)" % _drops.spawns_filled)
	var placed: int = 0
	for child: Node in $Spawns/Placed.get_children():
		if child is Pickup:
			placed += 1
	check(placed == 1, "a marker that already holds a pickup keeps just that one")
	_drops.go_live()
	check(_drops.spawns_filled == empty.size(), "it fills once per floor")

	# A real kill with a sure chance: a case where it died, drawn once.
	_drops.kill_chances = {"default": 1.0}
	var death_spot: Vector3 = _drifter.global_position
	_drifter.on_emp(death_spot)
	await wait_physics_frames(DROP_FRAMES)
	check(_dropped.size() == 1 and _dropped[0].global_position.distance_to(death_spot) < POS_TOLERANCE_M,
		"a kill drops a pickup where the enemy died")
	check(_drops.kill_weights.has(_dropped[0].pickup_id) and _dropped[0].shells_painted == 1,
		"from kill_drops.weights (%s), and its case is drawn once so it reads in the dark" % _dropped[0].pickup_id)

	# Chance by type, with the default for types not listed.
	_drops.kill_chances = Data.section("drops", "kill_drops.chance")
	check(is_equal_approx(_drops.chance_for(&"swarm"), Data.num("drops", "kill_drops.chance.swarm"))
		and is_equal_approx(_drops.chance_for(&"nobody"), Data.num("drops", "kill_drops.chance.default")),
		"each enemy type has its own chance, others the default")

	# Pity: with no chance at all, pity_kills dry kills, then a sure drop.
	_drops.kill_chances = {"default": 0.0}
	_drops.dry_kills = 0
	var before: int = _dropped.size()
	for i: int in _drops.pity_kills:
		Events.enemy_killed.emit(stand_in, KILL_SPOT)
	await wait_physics_frames(DROP_FRAMES)
	check(_dropped.size() == before and _drops.dry_kills == _drops.pity_kills, "pity_kills (%d) dry kills drop nothing" % _drops.pity_kills)
	Events.enemy_killed.emit(stand_in, KILL_SPOT)
	await wait_physics_frames(DROP_FRAMES)
	check(_dropped.size() == before + 1 and _drops.dry_kills == 0, "the next kill always drops")

	# Only kills on this floor: one a floor below during the descent doesn't count.
	_drops.kill_chances = {"default": 1.0}
	before = _dropped.size()
	Events.enemy_killed.emit(stand_in, KILL_SPOT + Vector3.DOWN * Data.num("run", "floor_transition.floor_height_m"))
	await wait_physics_frames(DROP_FRAMES)
	check(_dropped.size() == before, "a kill on the floor below drops nothing here")

	# A drop that was picked up is freed; counting the live drops must skip it (playtest
	# 2026-12-15: the typed filter failed on it with a script error on every later kill).
	var alive_before: int = _drops.alive_drops()
	var taken: Pickup = _dropped[_dropped.size() - 1]
	taken.free()
	check(_drops.alive_drops() == alive_before - 1, "a freed drop no longer counts as live (%d -> %d)" % [alive_before, _drops.alive_drops()])

	# The cap: at most max_alive drops lie on the floor.
	_drops.max_alive = _drops.alive_drops()
	Events.enemy_killed.emit(stand_in, KILL_SPOT)
	await wait_physics_frames(DROP_FRAMES)
	check(_dropped.size() == before, "at max_alive drops on the floor, no more")
	_drops.max_alive = Data.integer("drops", "kill_drops.max_alive")

	# Hurt: the medkit is likelier.
	var base: float = float(_drops.kill_weights["medkit"])
	check(is_equal_approx(float(_drops.weights_for(_player)["medkit"]), base), "at full health the medkit weight is as in data")
	_player.health = _player.max_health * LOW_HEALTH
	check(is_equal_approx(float(_drops.weights_for(_player)["medkit"]), base * _drops.low_health_medkit_mult),
		"below low_health_fraction it is x low_health_medkit_mult")
	_player.health = _player.max_health

	# Another floor entered: this one goes quiet.
	Events.floor_entered.emit("another_floor")
	Events.enemy_killed.emit(stand_in, KILL_SPOT)
	await wait_physics_frames(DROP_FRAMES)
	check(not _drops.live and _dropped.size() == before, "once the run enters another floor it drops nothing")
	stand_in.free()


func _pickup_in(marker: Node) -> Pickup:
	for child: Node in marker.get_children():
		if child is Pickup:
			return child as Pickup
	return null
