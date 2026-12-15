extends XenoTestScene
## Test: packs (PackTactics) and health by size. A crowd doesn't queue: each member rolls a role
## (straight, swing round a side, cut off where the player is heading), weaves, keeps its own pace
## and steps away from close mates. A lone enemy comes straight. Bigger enemies take more hits;
## a Swarm dies to one.
## Play (F6): six Swarm start in single file at the east end of room B and come for you; watch them
## fan out and come at you from the sides. F3 shows their states.

const SWARM_SCENE: PackedScene = preload("res://scenes/enemies/swarm.tscn")
const ENEMY_SCENES: Dictionary[StringName, PackedScene] = {
	&"swarm": preload("res://scenes/enemies/swarm.tscn"),
	&"stalker": preload("res://scenes/enemies/stalker.tscn"),
	&"drifter": preload("res://scenes/enemies/drifter.tscn"),
	&"listener": preload("res://scenes/enemies/listener.tscn"),
	&"mimic": preload("res://scenes/enemies/mimic.tscn"),
}
const WEAPONS: PackedStringArray = ["assault_rifle", "nail_gun"]
const PACK_SEED: int = 4242
const SETTLE_FRAMES: int = 10
const PACK_SIZE: int = 6
const PLAYER_SPOT := Vector3(16.0, 0.0, 0.0)
## The head of the file, and the gap between members (along +X, straight away from the player).
const FILE_HEAD := Vector3(23.0, 0.0, 0.0)
const FILE_GAP_M: float = 0.5
## How long they have to fan out (about 1.5 s: at 3.6 m/s they are most of the way to you).
const FAN_FRAMES: int = 90
## Across the line of approach, the pack should cover at least this much after FAN_FRAMES.
const MIN_FAN_M: float = 1.5
const LONE_SPOT := Vector3(-8.0, 0.0, 3.0)
const TOLERANCE: float = 0.01
const FLANK_DISTANCE_M: float = 20.0

var _pack: Array[Swarm] = []

@onready var _player: Player = $Player


func setup() -> void:
	_player.global_position = PLAYER_SPOT
	if is_headless():
		_player.sweep.enabled = false


func run_checks() -> void:
	await wait_physics_frames(SETTLE_FRAMES)
	_check_tactics()
	_check_health_by_size()
	await _check_lone()
	await _check_fan_out()


## The plain functions on their own.
func _check_tactics() -> void:
	var weights: Dictionary = {"direct": 1.0, "flank": 2.0, "intercept": 1.0}
	check(PackTactics.pick_role(weights, 0.1) == PackTactics.Role.DIRECT
		and PackTactics.pick_role(weights, 0.5) == PackTactics.Role.FLANK
		and PackTactics.pick_role(weights, 0.9) == PackTactics.Role.INTERCEPT,
		"roles are picked by weight")
	check(PackTactics.pick_role({}, 0.5) == PackTactics.Role.DIRECT, "no weights: straight at you")

	var tactics := PackTactics.new()
	tactics.enabled = true
	tactics.flank_offset = 4.0
	tactics.flank_fade = 10.0
	tactics.lead_max_s = 1.5
	var target := Vector3.ZERO
	var here := Vector3(FLANK_DISTANCE_M, 0.0, 0.0)
	tactics.role = PackTactics.Role.DIRECT
	check(tactics.goal(target, Vector3.ZERO, here, 3.0).is_equal_approx(target), "DIRECT heads for the target")
	tactics.role = PackTactics.Role.FLANK
	var left: Vector3 = tactics.goal(target, Vector3.ZERO, here, 3.0)
	tactics.side = -1.0
	var right: Vector3 = tactics.goal(target, Vector3.ZERO, here, 3.0)
	check(is_equal_approx(absf(left.z), 4.0) and is_equal_approx(left.z, -right.z) and absf(left.x) < TOLERANCE,
		"FLANK aims flank_offset_m to one side of the target, the other side for the other half")
	var close: Vector3 = tactics.goal(target, Vector3.ZERO, Vector3(1.0, 0.0, 0.0), 3.0)
	check(absf(close.z) < absf(left.z) * 0.2, "and closes the gap as it gets near (inside flank_fade_m)")
	tactics.role = PackTactics.Role.INTERCEPT
	var running := Vector3(0.0, 0.0, 3.0)
	var lead: Vector3 = tactics.goal(target, running, here, 3.0)
	check(is_equal_approx(lead.z, running.z * tactics.lead_max_s), "INTERCEPT aims where the target will be (lead capped at intercept_lead_max_s)")

	tactics.separation_radius = 1.0
	tactics.separation_weight = 1.0
	var push: Vector3 = tactics.separation(Vector3.ZERO, PackedVector3Array([Vector3(0.5, 0.0, 0.0), Vector3(5.0, 0.0, 0.0)]))
	check(push.x < 0.0 and absf(push.z) < TOLERANCE, "a close mate pushes it away; a far one doesn't")
	tactics.weave_strength = 0.5
	tactics.weave_fade = 1.0
	tactics.weave_rate = 1.0
	var sway: Vector3 = tactics.weave(Vector3(-1.0, 0.0, 0.0), 3.0, PI * 0.5, 10.0)
	check(is_equal_approx(sway.length(), 3.0) and absf(sway.z) > TOLERANCE, "the weave swings it sideways at full speed")
	check(absf(tactics.weave(Vector3(-1.0, 0.0, 0.0), 3.0, PI * 0.5, 0.0).z) < TOLERANCE, "and stops swinging at the goal")


## Health climbs with body size, and the Swarm dies to one hit of either gun.
func _check_health_by_size() -> void:
	var sizes: Array[Dictionary] = []
	for type: StringName in ENEMY_SCENES:
		var enemy := ENEMY_SCENES[type].instantiate() as Enemy
		var tag := enemy.get_node("PulseTag") as PulseTag
		var volume: float = PI * tag.outline_radius_m * tag.outline_radius_m * tag.outline_height_m
		sizes.append({"type": type, "volume": volume, "health": Data.num("enemies", String(type) + ".max_health")})
		enemy.free()
	sizes.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["volume"] < b["volume"])
	var climbs: bool = true
	var order: PackedStringArray = []
	for i: int in sizes.size():
		order.append("%s %.0f" % [sizes[i]["type"], sizes[i]["health"]])
		if i > 0 and sizes[i]["health"] <= sizes[i - 1]["health"]:
			climbs = false
	check(climbs, "the bigger the body, the more health (%s)" % ", ".join(order))
	for weapon: String in WEAPONS:
		check(Data.num("weapons", weapon + ".damage") >= Data.num("enemies", "swarm.max_health"),
			"a Swarm dies to one %s hit" % weapon)


## On its own a pack enemy comes straight at you, at its plain speed.
func _check_lone() -> void:
	var lone := SWARM_SCENE.instantiate() as Swarm
	lone.name = "LoneSwarm"
	add_child(lone)
	lone.global_position = LONE_SPOT
	await wait_physics_frames(2)
	check(lone.pack.enabled and not lone.in_pack(), "a lone Swarm has pack tactics but no pack")
	check(is_equal_approx(lone._speed(), lone.move_speed), "alone it moves at move_speed_mps, not its pack pace")
	lone.queue_free()
	await wait_physics_frames(2)


## Six start in single file straight behind each other; they fan out across the line of approach.
func _check_fan_out() -> void:
	seed(PACK_SEED)
	for i: int in PACK_SIZE:
		var one := SWARM_SCENE.instantiate() as Swarm
		one.name = "PackSwarm%d" % (i + 1)
		add_child(one)
		one.global_position = FILE_HEAD + Vector3(FILE_GAP_M * i, 0.0, 0.0)
		_pack.append(one)
	await wait_physics_frames(2)
	var roles: Dictionary = {}
	var paces: Dictionary = {}
	var in_pack: bool = true
	for one: Swarm in _pack:
		roles[one.pack.role] = true
		paces[snappedf(one.pack.speed_factor, 0.001)] = true
		in_pack = in_pack and one.in_pack()
	check(in_pack, "together, each one is in a pack")
	check(roles.size() >= 2, "the pack has more than one role (%d)" % roles.size())
	check(paces.size() >= PACK_SIZE - 1, "each walks at its own pace")
	await wait_physics_frames(FAN_FRAMES)
	var low: float = INF
	var high: float = -INF
	var closest: float = INF
	for a: int in _pack.size():
		var pos: Vector3 = _pack[a].global_position
		low = minf(low, pos.z)
		high = maxf(high, pos.z)
		for b: int in range(a + 1, _pack.size()):
			var flat: Vector3 = _pack[b].global_position - pos
			flat.y = 0.0
			closest = minf(closest, flat.length())
	check(high - low >= MIN_FAN_M, "out of single file they fan out across the approach (%.1f m wide)" % (high - low))
	check(low < PLAYER_SPOT.z and high > PLAYER_SPOT.z, "some come round each side of the player")
	check(closest > Data.num("enemies", "swarm.pack.separation_m") * 0.25, "they keep apart (closest pair %.2f m)" % closest)
