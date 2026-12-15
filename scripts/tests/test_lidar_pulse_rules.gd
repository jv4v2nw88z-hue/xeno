extends XenoTestScene
## Test: per-character pulse rules (docs/contracts.md). A PulseEmitter whose parent has
## pulse_rules() multiplies its range (range_mult), its point lifetime (lifetime_mult) and its
## jitter rays per hit (density_mult); a parent without the method changes nothing. With
## tag_after_pulses N, an enemy's first N-1 of this emitter's pulses call on_pulse_hit_untagged,
## from the Nth on on_pulse_hit; an enemy without the untagged hook always gets on_pulse_hit.
## Uses a stand-in parent, not the Player, so it does not depend on data/characters.json.
## Play (F6): the emitter pulses a near wall and a far wall just beyond the base range.

## Fixed seed, so the random ray angles repeat from run to run.
const RNG_SEED: int = 4417
const SETTLE_FRAMES: int = 3
const MAX_WAVE_FRAMES: int = 360
const WALL_LAYER: int = 1
## A near wall for density and lifetime, a far wall a little past the base range for range_mult.
const NEAR_WALL_X: float = 10.0
const NEAR_WALL_SIZE: Vector3 = Vector3(0.5, 3.0, 6.0)
const FAR_WALL_BEYOND_M: float = 4.0
const FAR_WALL_SIZE: Vector3 = Vector3(0.5, 3.0, 20.0)
## How far a point may sit from the wall's face and still count as on it.
const WALL_TOLERANCE_M: float = 0.5
const RANGE_MULT: float = 1.3
const DENSITY_MULT: float = 2.0
const LIFETIME_MULT: float = 1.5
## Twice the jitter rays must give clearly more points on the same wall.
const MIN_DENSITY_GAIN: float = 1.4
## Where the stand-in enemy stands (off the walls' lines) and its size.
const ENEMY_POSITION: Vector3 = Vector3(0.0, 1.0, 6.0)
const ENEMY_SIZE: Vector3 = Vector3(1.0, 2.0, 1.0)
const ENEMY_LAYER: int = 4
const TAG_AFTER: int = 2


## Records which pulse hook each hit called (Agent 2's Enemy adds the untagged one).
class HookEnemy extends StaticBody3D:
	var tagged_hits: int = 0
	var untagged_hits: int = 0

	func on_pulse_hit(_world_pos: Vector3, _origin: Vector3) -> void:
		tagged_hits += 1

	func on_pulse_hit_untagged(_world_pos: Vector3, _origin: Vector3) -> void:
		untagged_hits += 1


## An enemy from before the untagged hook: only on_pulse_hit.
class OldEnemy extends StaticBody3D:
	var tagged_hits: int = 0

	func on_pulse_hit(_world_pos: Vector3, _origin: Vector3) -> void:
		tagged_hits += 1


## Stands in for Player.pulse_rules() until Agent 3's lands.
class RulesParent extends Node3D:
	var rules: Dictionary = {}

	func pulse_rules() -> Dictionary:
		return rules


@onready var _cloud: PointCloud = $PointCloud

var _plain: PulseEmitter
var _ruled: PulseEmitter
var _rules_parent: RulesParent
var _far_wall_x: float = 0.0


func setup() -> void:
	seed(RNG_SEED)
	_far_wall_x = -(Data.num("pulse", "range_m") + FAR_WALL_BEYOND_M)
	_add_wall(Vector3(NEAR_WALL_X, NEAR_WALL_SIZE.y * 0.5, 0.0), NEAR_WALL_SIZE)
	_add_wall(Vector3(_far_wall_x, FAR_WALL_SIZE.y * 0.5, 0.0), FAR_WALL_SIZE)
	var plain_parent := Node3D.new()
	plain_parent.name = "PlainParent"
	add_child(plain_parent)
	_plain = _make_emitter(plain_parent)
	_rules_parent = RulesParent.new()
	_rules_parent.name = "RulesParent"
	add_child(_rules_parent)
	_ruled = _make_emitter(_rules_parent)


func run_checks() -> void:
	await wait_physics_frames(SETTLE_FRAMES)
	var base_range: float = Data.num("pulse", "range_m")
	var base_life: float = Data.num("pulse", "wall_dot_lifetime_s")
	var base_jitter: int = Data.integer("pulse", "jitter_rays_per_hit")

	# No rules: exactly today's pulse.
	check(_plain.pulse_rules().is_empty(), "a parent without pulse_rules() gives no rules")
	var plain: Dictionary = await _pulse(_plain)
	check(is_equal_approx(_plain.pulse_range_m, base_range) and is_equal_approx(_plain.pulse_lifetime_s, base_life)
		and _plain.pulse_jitter_per_hit == base_jitter, "no rules: range, lifetime and jitter are pulse.json's")
	check(plain["far"] == 0, "no rules: the far wall %.0f m out stays dark (%d points)" % [-_far_wall_x, plain["far"]])
	check(is_equal_approx(plain["life"], base_life), "no rules: points live wall_dot_lifetime_s (%.1f s)" % plain["life"])

	# Empty rules (every key left out) are the defaults too.
	_rules_parent.rules = {}
	await _pulse(_ruled)
	check(is_equal_approx(_ruled.pulse_range_m, base_range) and is_equal_approx(_ruled.pulse_lifetime_s, base_life)
		and _ruled.pulse_jitter_per_hit == base_jitter, "empty rules: every multiplier defaults to 1")

	# range_mult
	_rules_parent.rules = {"range_mult": RANGE_MULT}
	var ranged: Dictionary = await _pulse(_ruled)
	check(is_equal_approx(_ruled.pulse_range_m, base_range * RANGE_MULT), "range_mult %.1f: the pulse reaches %.0f m" % [RANGE_MULT, _ruled.pulse_range_m])
	check(ranged["far"] > 0, "range_mult: the far wall is painted (%d points)" % ranged["far"])
	check(_ruled.pulse_jitter_per_hit == base_jitter and is_equal_approx(_ruled.pulse_lifetime_s, base_life),
		"range_mult leaves density and lifetime alone")

	# density_mult
	_rules_parent.rules = {"density_mult": DENSITY_MULT}
	var dense: Dictionary = await _pulse(_ruled)
	check(_ruled.pulse_jitter_per_hit == roundi(base_jitter * DENSITY_MULT), "density_mult %.0f: %d jitter rays a hit" % [DENSITY_MULT, _ruled.pulse_jitter_per_hit])
	var gain: float = float(dense["near"]) / float(maxi(plain["near"], 1))
	check(gain >= MIN_DENSITY_GAIN, "density_mult: %.1fx the points on the near wall (%d vs %d)" % [gain, dense["near"], plain["near"]])
	var budget: int = Data.integer("pulse", "max_bin_rays_per_frame") + Data.integer("pulse", "max_jitter_rays_per_frame")
	check(dense["max_rays"] <= budget, "density_mult stays inside the ray budget (peak %d rays a frame, budget %d)" % [dense["max_rays"], budget])

	# lifetime_mult
	_rules_parent.rules = {"lifetime_mult": LIFETIME_MULT}
	var lasting: Dictionary = await _pulse(_ruled)
	check(is_equal_approx(lasting["life"], base_life * LIFETIME_MULT), "lifetime_mult %.1f: points live %.0f s" % [LIFETIME_MULT, lasting["life"]])
	check(is_equal_approx(_ruled.pulse_range_m, base_range), "lifetime_mult leaves range alone")

	await _check_tag_after()


func _check_tag_after() -> void:
	# N = 1 (no rules): tagged from the first pulse, as today.
	var first := _add_enemy(HookEnemy.new()) as HookEnemy
	await _pulse(_plain)
	check(_plain.pulse_tag_after == 1, "no rules: tag_after_pulses is 1")
	check(first.tagged_hits > 0 and first.untagged_hits == 0, "N=1: the first pulse tags (%d tagged, %d untagged hits)" % [first.tagged_hits, first.untagged_hits])
	check(first.tagged_hits > 1 and _plain.enemy_pulse_count(first) == 1, "a pulse counts once per enemy however many rays hit it (%d hits, count %d)" % [first.tagged_hits, _plain.enemy_pulse_count(first)])
	first.free()

	# N = 2: the first pulse that hits is untagged, the second tags.
	_rules_parent.rules = {"tag_after_pulses": TAG_AFTER}
	var enemy := _add_enemy(HookEnemy.new()) as HookEnemy
	await _pulse(_ruled)
	check(_ruled.pulse_tag_after == TAG_AFTER, "tag_after_pulses %d comes from the rules" % TAG_AFTER)
	check(enemy.untagged_hits > 0 and enemy.tagged_hits == 0, "N=2: the first pulse only calls on_pulse_hit_untagged (%d untagged, %d tagged)" % [enemy.untagged_hits, enemy.tagged_hits])
	var untagged_before: int = enemy.untagged_hits
	await _pulse(_ruled)
	check(enemy.tagged_hits > 0 and enemy.untagged_hits == untagged_before, "N=2: the second pulse tags (%d tagged, no new untagged)" % enemy.tagged_hits)
	check(_ruled.enemy_pulse_count(enemy) == TAG_AFTER, "the count is %d after two pulses" % _ruled.enemy_pulse_count(enemy))
	enemy.free()

	# N = 2, but the enemy has no untagged hook: on_pulse_hit as today.
	var old := _add_enemy(OldEnemy.new()) as OldEnemy
	await _pulse(_ruled)
	check(old.tagged_hits > 0, "N=2: an enemy without on_pulse_hit_untagged gets on_pulse_hit (%d hits)" % old.tagged_hits)
	var tracked: int = _ruled.tracked_enemy_count()
	old.free()
	check(tracked == 1 and _ruled.tracked_enemy_count() == 0, "an enemy that leaves the floor is forgotten (%d -> %d tracked)" % [tracked, _ruled.tracked_enemy_count()])


func _add_enemy(body: StaticBody3D) -> StaticBody3D:
	body.collision_layer = ENEMY_LAYER
	body.collision_mask = 0
	body.add_to_group(PulseEmitter.ENEMY_GROUP)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = ENEMY_SIZE
	shape.shape = box
	body.add_child(shape)
	add_child(body)
	body.global_position = ENEMY_POSITION
	return body


## One pulse to the end. Returns points on the near and far walls, the first point's lifetime and
## the peak rays in a frame.
func _pulse(emitter: PulseEmitter) -> Dictionary:
	var first: int = _cloud.history_types.size()
	var result: Dictionary = {"near": 0, "far": 0, "life": 0.0, "max_rays": 0}
	if not emitter.try_pulse():
		return result
	var frames: int = 0
	while emitter.active and frames < MAX_WAVE_FRAMES:
		await get_tree().physics_frame
		result["max_rays"] = maxi(result["max_rays"], emitter.last_frame_rays)
		frames += 1
	for i: int in range(first, _cloud.history_positions.size()):
		var x: float = _cloud.history_positions[i].x
		if absf(x - (NEAR_WALL_X - NEAR_WALL_SIZE.x * 0.5)) < WALL_TOLERANCE_M:
			result["near"] += 1
		elif absf(x - (_far_wall_x + FAR_WALL_SIZE.x * 0.5)) < WALL_TOLERANCE_M:
			result["far"] += 1
	if _cloud.history_lifetimes.size() > first:
		result["life"] = _cloud.history_lifetimes[first]
	return result


func _make_emitter(parent: Node3D) -> PulseEmitter:
	var emitter := PulseEmitter.new()
	emitter.name = "Emitter"
	emitter.uses_battery = false
	emitter.ignore_cooldown = true
	emitter.silent = true
	parent.add_child(emitter)
	return emitter


func _add_wall(at: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = WALL_LAYER
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	add_child(body)
	body.global_position = at
