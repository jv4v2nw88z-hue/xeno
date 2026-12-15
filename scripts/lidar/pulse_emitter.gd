class_name PulseEmitter
extends Node3D
## The lidar pulse (docs/03-lidar-system.md): an expanding ring of raycasts at several heights.
##
## The ring is split into angle bins; each bin has one slot per ray height. Every physics frame,
## each open slot casts only the segment between the radius it last checked and the current wave
## front, so the wave stops at the first thing it meets. That hit closes the slot, stores a point,
## and queues a few jittered rays around it for density. Per-frame ray budgets cap the cost.
## Thin targets (pulse.json stratify_heights): the heights of a bin each cast in their own slice of
## the bin, at a fresh random angle per pulse, so the ring samples bins x heights directions, not
## one per bin, and a narrow body standing between two bins is still crossed. Slots are walked
## with the bins interleaved: when the slot budget is below the slot count, each frame advances
## every n-th bin all round the ring instead of one arc, so a lower budget spreads the cost of a
## wave over n frames without the ring lagging in one sector.
## Per-character pulse rules (docs/contracts.md): if this emitter's parent has pulse_rules(), each
## pulse multiplies range_m by range_mult, dot_lifetime (walls, doors, pickup dots) by
## lifetime_mult, and jitter_rays_per_hit by density_mult. Density changes jitter rays only (so the
## points each hit spreads around it); the per-frame ray budgets stay as they are, a denser pulse
## just takes a few frames longer to finish its fill-in. tag_after_pulses (N): the emitter counts,
## per enemy, how many of its pulses hit it (at most +1 a pulse, forgotten when the enemy leaves the
## tree, so per floor); while the count is below N an enemy with on_pulse_hit_untagged gets that
## instead of on_pulse_hit (it reacts, but no outline or Events.enemy_tagged). No method (tests,
## Floodlight, beacons): every multiplier is 1, N is 1, and the pulse is exactly as before.
## Shared budget (pulse.json shared_rays_per_frame): the player's own pulse (an emitter that uses
## battery) runs first each physics frame; helper emitters (Floodlight, survey beacon, stress
## tests) run after it and cast only what is left of the shared budget. A helper starved for a frame
## loses nothing: its slots cast from where they last checked to the current front next time.
##
## Hits on nodes in the "enemy" group go to the enemy's on_pulse_hit(world_pos, origin). Everything
## else becomes a PointCloud point: a pickup for nodes in the "pickup" group, otherwise a wall.
## Absorbers (group "pulse_absorber", the Sponge) soak up a loud pulse: the ray stops there and
## leaves no point (a hole in the wall dots behind it), and the body gets on_pulse_absorbed(world_pos,
## origin) instead. A silent scan is light (the Floodlight): it shows absorbers like any enemy.
## The pulse is loud: Events.pulse_emitted and Events.noise_made fire when it starts, with the noise
## radius.
##
## Echoes (docs/08-art-audio.md: "its echo returns later from far walls"): the ring is split into a
## few sectors. The first time a sector collects echo_min_hits wall hits, pulse_echo fires with the
## centre of those hits and a delay equal to the time the wave took to get there (times
## echo_delay_mult), so the echo arrives after the round trip. Near walls answer fast, far walls
## late, open directions not at all. PulseAudio plays them.
## Scanner power (WARDEN-7 heat, docs/contracts.md): an emitter that uses battery (the player's)
## defers to a node in group "scanner_power" that is a child of its own parent (scanner power is
## per player, never looked up tree-wide) if one exists: no pulse while can_scan() is false, no
## battery cost while uses_battery() is false, and on_pulse_fired() on every pulse. With no such
## node (other characters, tests) the battery rules stay as they are.
## Ricochet (the "ricochet" upgrade, data/mods.json; set by RunUpgrades through ricochet_bounces and
## ricochet_range_mult): when a ring slot (not a jitter ray) hits a wall, a bounce ray leaves the hit
## along the mirrored direction and travels on with the wave, out to ricochet_range_mult of the range
## the slot had left. Its hits draw points like any other (no sound echo); a wall it hits bounces it
## again while bounces are left. Bounce rays have their own budget (pulse.json ricochet_rays_per_frame).
## Heatmap (the "heatmap" upgrade; heatmap_radius_m > 0): wall dots within heatmap_radius_m of an
## enemy (positions taken when the pulse starts) are written as PointCloud HEAT points, warmer the
## closer the enemy, so a wall glows where something stands near it.
## Battery regeneration (pulse.json battery_regen_enabled, battery_regen_cap_pct): the prototype's
## slow refill, off to rely on battery pickups only; it never refills past the cap.
## Raised floors (pulse.json ground_*, docs/decisions.md): ray heights are measured from the ground
## under the emitter (found within ground_probe_m below it on the pulse's first physics frame), not
## from the emitter. A slot ray that meets ground rising under it (a world surface whose normal.y is
## at least ground_normal_min_y: a ramp, not a wall) paints a dot there and climbs: it carries on
## from that spot at its own height above the spot, so a ramp reads as dots up its slope and the
## walls on a ledge are still found. A ray climbs in steps of its own height, so the low ray ends a
## little under its height above a ledge and the high rays, which pass over a low ramp, keep theirs
## measured from the floor below (placeholder, good enough for a 0.5 m ledge). At most ground_max_climbs
## climbs a ray; ground hits queue no jitter. Jitter rays start where their slot's last climb or
## drop was, at that slot's height. A ray over raised ground (group GroundRay.RAISED_GROUP: a ramp,
## a ledge) looks down every ground_drop_step_m and drops to lower ground it finds (off a ledge,
## down a ramp); each look counts against the slot budget, and a slot that looks down finishes its
## segment on the next frame. The checks are GroundRay's, which the sweep and the beam share.
## Tuning: data/pulse.json.

signal pulse_started(origin: Vector3)
signal pulse_finished(points: int)
## A wall `position` will echo back to the origin in `delay` seconds.
signal pulse_echo(position: Vector3, delay: float)

const GROUP: StringName = &"pulse_emitter"
const ENEMY_GROUP: StringName = &"enemy"
## Bodies that soak up a loud pulse (docs/contracts.md); see the class notes.
const ABSORBER_GROUP: StringName = &"pulse_absorber"
const ABSORBED_METHOD: StringName = &"on_pulse_absorbed"
## Per-character pulse rules: the parent's method and its keys (docs/contracts.md).
const PULSE_RULES_METHOD: StringName = &"pulse_rules"
const RULE_RANGE: String = "range_mult"
const RULE_DENSITY: String = "density_mult"
const RULE_LIFETIME: String = "lifetime_mult"
const RULE_TAG_AFTER: String = "tag_after_pulses"
## tag_after_pulses when the parent has no rules or leaves it out: tag from the first pulse.
const RULE_DEFAULT_TAG_AFTER: int = 1
const UNTAGGED_HIT_METHOD: StringName = &"on_pulse_hit_untagged"
## The multiplier when the parent has no rules or leaves a key out.
const RULE_DEFAULT_MULT: float = 1.0
## Physics priority of helper emitters: after the default 0, so after the player's pulse.
const HELPER_PHYSICS_PRIORITY: int = 1
const PICKUP_GROUP: StringName = &"pickup"
const HIT_METHOD: StringName = &"on_pulse_hit"
const SCANNER_POWER_GROUP: StringName = &"scanner_power"
const DATA_FILE: String = "pulse"
## Physics layers the pulse sees: 1 world, 3 enemies, 4 pickups. Not 2, the player.
const RAY_MASK: int = (1 << 0) | (1 << 2) | (1 << 3)
const CLOSED: float = -1.0
## Rays never start below this height, so jitter cannot graze the floor.
const MIN_RAY_HEIGHT_M: float = 0.05
## A bounce ray starts this far off the wall, so it doesn't hit the wall it left.
const BOUNCE_LIFT_M: float = 0.02
## Normals or bounce directions shorter than this on the floor plane (squared) don't bounce.
const BOUNCE_MIN_NORMAL_SQ: float = 0.0001
## Floats per queued jitter ray: angle, ray height (world y), floor y, start distance, reach.
const JITTER_STRIDE: int = 5

## Spend battery on each pulse. Off for stress tests and beacons.
@export var uses_battery: bool = true
## Fire even while cooling down. Stress tests, debug and the Floodlight.
@export var ignore_cooldown: bool = false
## A silent scan (the Floodlight): no pulse_emitted or noise_made, so nothing hears it.
@export var silent: bool = false

var range_m: float
var wave_speed: float
var cooldown_s: float
var noise_radius: float
var battery_cost: float
var battery_max: float
var battery_regen: float
var dot_lifetime: float

var battery_pct: float = 0.0
var cooldown_left: float = 0.0
var active: bool = false
## Radius of the active pulse's wave front, in metres.
var front_m: float = 0.0
## Stats for the HUD and the stress test.
var last_frame_rays: int = 0
var last_frame_usec: int = 0
var pulse_points: int = 0
## Rays an absorber (the Sponge) soaked up, since the emitter was made (tests, debug).
var absorbed_points: int = 0
## Overcharge (arcade pickup): pulses cost no battery and cool down in overcharge_cooldown_s.
var overcharged: bool = false
var overcharge_cooldown_s: float = 0.0
## The active (or last) pulse after the parent's pulse rules: its range, point lifetime and
## jitter rays per hit.
var pulse_range_m: float = 0.0
var pulse_lifetime_s: float = 0.0
var pulse_jitter_per_hit: int = 0
## The active (or last) pulse's tag_after_pulses.
var pulse_tag_after: int = RULE_DEFAULT_TAG_AFTER
## pulse.json stratify_heights (see the class notes); a test may switch it to compare.
var stratify_heights: bool = true
## pulse.json ground_follow (see the class notes); a test may switch it to compare.
var ground_follow: bool = true
## Dots the active (or last) pulse painted on rising ground (a ramp), one per climb. They are
## part of pulse_points (tests, debug).
var ground_points: int = 0
## Ground height the active (or last) pulse measured its ray heights from.
var pulse_ground_y: float = 0.0
## True if the active (or last) pulse started on raised ground (its rays look down).
var pulse_on_raised: bool = false
## Looks down (rays cast down from raised ground) and drops to lower ground, active (or last) pulse.
var ground_looks: int = 0
var ground_drops: int = 0

var _angle_bins: int
var _heights: PackedFloat32Array
var _height_jitter: float
var _jitter_per_hit: int
var _jitter_reach: float
var _max_slot_rays: int
var _max_jitter_rays: int
var _overlap: float
var _echo_sectors: int
var _echo_min_hits: int
var _echo_delay_mult: float
var _ground: GroundRay
## The pulse has started but its ground is not found yet (needs the physics step).
var _ground_pending: bool = false
var _sector_hits: PackedInt32Array = PackedInt32Array()
var _sector_sum: PackedVector3Array = PackedVector3Array()

var _origin: Vector3 = Vector3.ZERO
var _elapsed: float = 0.0
var _bin_rand: PackedFloat32Array = PackedFloat32Array()
var _slot_angles: PackedFloat32Array = PackedFloat32Array()
var _slot_dirs: PackedVector3Array = PackedVector3Array()
var _slot_bin: PackedInt32Array = PackedInt32Array()
## Index of the slot's height in ray_heights_m, which is also its slice of the bin.
var _slot_stratum: PackedInt32Array = PackedInt32Array()
var _slot_height: PackedFloat32Array = PackedFloat32Array()
var _slot_checked: PackedFloat32Array = PackedFloat32Array()
## Per slot, this pulse: world y of its ray, the ground y under it, where its current segment
## began (the last climb, 0 before any) and how many times it has climbed.
var _slot_ray_y: PackedFloat32Array = PackedFloat32Array()
var _slot_floor_y: PackedFloat32Array = PackedFloat32Array()
var _slot_start: PackedFloat32Array = PackedFloat32Array()
var _slot_climbs: PackedInt32Array = PackedInt32Array()
## Per slot, this pulse: 1 while the ground under its ray is raised ground (it looks down), and
## where it looks down next.
var _slot_raised: PackedByteArray = PackedByteArray()
var _slot_next_drop: PackedFloat32Array = PackedFloat32Array()
var _open_slots: int = 0
var _slot_cursor: int = 0
## Pending jitter rays, JITTER_STRIDE floats each (see the constant).
var _jitter_queue: PackedFloat32Array = PackedFloat32Array()
var _jitter_head: int = 0
var _query: PhysicsRayQueryParameters3D
var _point_cloud: PointCloud
var _shared_cap: int = 0
## Counts pulses; an enemy's count rises at most once per serial.
var _pulse_serial: int = 0
## Ricochet: bounces per slot hit (0 = off) and the share of the remaining range a bounce gets.
var ricochet_bounces: int = 0
var ricochet_range_mult: float = 0.0
## Bounce rays cast by the last pulse (tests and debug).
var bounce_rays: int = 0
## Heatmap: wall dots within this distance of an enemy are drawn warm (0 = off).
var heatmap_radius_m: float = 0.0
## Heat points written by the last pulse (tests and debug).
var heat_points: int = 0
var battery_regen_cap: float = 0.0
var _ricochet_budget: int = 0
## Open bounce rays, one entry per index: start, direction, wave distance when it left the wall,
## its length, how far it has been checked, bounces it may still make.
var _bounce_from: PackedVector3Array = PackedVector3Array()
var _bounce_dir: PackedVector3Array = PackedVector3Array()
var _bounce_start: PackedFloat32Array = PackedFloat32Array()
var _bounce_length: PackedFloat32Array = PackedFloat32Array()
var _bounce_checked: PackedFloat32Array = PackedFloat32Array()
var _bounce_left: PackedInt32Array = PackedInt32Array()
## Enemy positions when the pulse started (heatmap only).
var _heat_sources: PackedVector3Array = PackedVector3Array()
## Enemy instance id -> (serial of the last pulse that hit it, pulses that hit it).
var _enemy_hits: Dictionary[int, Vector2i] = {}

## Rays all helper emitters may still cast this physics frame (see the class notes).
static var _shared_frame: int = -1
static var _shared_used: int = 0


func _ready() -> void:
	add_to_group(GROUP)
	_load_tuning()
	battery_pct = battery_max
	_query = PhysicsRayQueryParameters3D.new()
	_query.collision_mask = RAY_MASK
	_query.collide_with_areas = false
	_query.collide_with_bodies = true
	_build_slots()
	# Helpers run after the player's pulse in the physics step, so the pulse has first call.
	if not is_primary():
		process_physics_priority = HELPER_PHYSICS_PRIORITY


func can_pulse() -> bool:
	if not ignore_cooldown and cooldown_left > 0.0:
		return false
	var power: Node = scanner_power()
	if power != null:
		if power.has_method(&"can_scan") and not power.call(&"can_scan"):
			return false
		if not _power_uses_battery(power):
			return true
	return not uses_battery or overcharged or battery_pct >= battery_cost


## The scanner heat node (WARDEN-7) this emitter defers to, or null: a "scanner_power" child of
## this emitter's parent (the player). Only an emitter that uses battery (the player's) has one;
## the Floodlight, decoys and stress tests never do.
func scanner_power() -> Node:
	if not uses_battery:
		return null
	return find_scanner_power(get_parent())


## The first child of `owner_node` in group "scanner_power", or null.
static func find_scanner_power(owner_node: Node) -> Node:
	if owner_node == null:
		return null
	for child: Node in owner_node.get_children():
		if child.is_in_group(SCANNER_POWER_GROUP):
			return child
	return null


static func _power_uses_battery(power: Node) -> bool:
	return not power.has_method(&"uses_battery") or power.call(&"uses_battery")


## Starts or ends Overcharge. Starting it cuts any cooldown under way down to `cooldown`.
func set_overcharge(enabled: bool, cooldown: float = 0.0) -> void:
	overcharged = enabled
	overcharge_cooldown_s = cooldown
	if enabled:
		cooldown_left = minf(cooldown_left, cooldown)


## Adds `pct` battery, never past battery_max. Returns how much it actually added (0 if full).
func add_battery(pct: float) -> float:
	if pct <= 0.0:
		return 0.0
	var before: float = battery_pct
	battery_pct = minf(battery_pct + pct, battery_max)
	return battery_pct - before


## Starts a pulse from this node's position if cooldown and battery allow. Returns true if it fired.
func try_pulse() -> bool:
	if not can_pulse():
		return false
	_start_pulse()
	return true


func _physics_process(delta: float) -> void:
	cooldown_left = maxf(cooldown_left - delta, 0.0)
	if uses_battery and battery_regen > 0.0 and battery_pct < battery_regen_cap:
		battery_pct = minf(battery_pct + battery_regen * delta, battery_regen_cap)
	if not active:
		last_frame_rays = 0
		last_frame_usec = 0
		return
	var start_usec: int = Time.get_ticks_usec()
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	if _ground_pending:
		_settle_ground(space)
	_elapsed += delta
	front_m = minf(wave_speed * _elapsed, pulse_range_m)
	var allowance: int = shared_allowance()
	var slot_rays: int = _advance_slots(space, mini(_max_slot_rays, allowance))
	last_frame_rays = slot_rays + _cast_jitter(space, mini(_max_jitter_rays, allowance - slot_rays))
	if not _bounce_from.is_empty():
		last_frame_rays += _advance_bounces(space, mini(_ricochet_budget, maxi(allowance - last_frame_rays, 0)))
	_shared_used += last_frame_rays
	if _open_slots == 0 and _jitter_head >= _jitter_queue.size() and _bounce_from.is_empty():
		active = false
		pulse_finished.emit(pulse_points)
	last_frame_usec = Time.get_ticks_usec() - start_usec


func _load_tuning() -> void:
	range_m = Data.num(DATA_FILE, "range_m")
	wave_speed = Data.num(DATA_FILE, "wave_speed_mps")
	cooldown_s = Data.num(DATA_FILE, "cooldown_s")
	noise_radius = Data.num(DATA_FILE, "noise_radius_m")
	battery_cost = Data.num(DATA_FILE, "battery_per_pulse_pct")
	battery_max = Data.num(DATA_FILE, "battery_max_pct")
	battery_regen = Data.num(DATA_FILE, "prototype_battery_regen_pct_per_s") if Data.flag(DATA_FILE, "battery_regen_enabled") else 0.0
	battery_regen_cap = minf(Data.num(DATA_FILE, "battery_regen_cap_pct"), battery_max)
	_ricochet_budget = Data.integer(DATA_FILE, "ricochet_rays_per_frame")
	dot_lifetime = Data.num(DATA_FILE, "wall_dot_lifetime_s")
	_angle_bins = Data.integer(DATA_FILE, "angle_bins")
	_heights = Data.floats(DATA_FILE, "ray_heights_m")
	_height_jitter = Data.num(DATA_FILE, "height_jitter_m")
	_jitter_per_hit = Data.integer(DATA_FILE, "jitter_rays_per_hit")
	_jitter_reach = Data.num(DATA_FILE, "jitter_reach_m")
	_max_slot_rays = Data.integer(DATA_FILE, "max_bin_rays_per_frame")
	_max_jitter_rays = Data.integer(DATA_FILE, "max_jitter_rays_per_frame")
	stratify_heights = Data.flag(DATA_FILE, "stratify_heights")
	_shared_cap = Data.integer(DATA_FILE, "shared_rays_per_frame")
	_overlap = Data.num(DATA_FILE, "segment_overlap_m")
	_echo_sectors = Data.integer(DATA_FILE, "echo_sectors")
	_echo_min_hits = Data.integer(DATA_FILE, "echo_min_hits")
	_echo_delay_mult = Data.num(DATA_FILE, "echo_delay_mult")
	_ground = GroundRay.new()
	ground_follow = _ground.follow


func _build_slots() -> void:
	var slot_count: int = _angle_bins * _heights.size()
	_bin_rand.resize(_angle_bins)
	_slot_angles.resize(slot_count)
	_slot_dirs.resize(slot_count)
	_slot_bin.resize(slot_count)
	_slot_stratum.resize(slot_count)
	_slot_height.resize(slot_count)
	_slot_checked.resize(slot_count)
	_slot_checked.fill(CLOSED)
	_slot_ray_y.resize(slot_count)
	_slot_floor_y.resize(slot_count)
	_slot_start.resize(slot_count)
	_slot_climbs.resize(slot_count)
	_slot_raised.resize(slot_count)
	_slot_next_drop.resize(slot_count)
	# Interleave: with a budget of a third of the slots, the walk visits bins 0, 3, 6, ... first.
	var stride: int = maxi(ceili(float(slot_count) / float(maxi(_max_slot_rays, 1))), 1)
	var slot: int = 0
	for phase: int in stride:
		for bin: int in range(phase, _angle_bins, stride):
			for stratum: int in _heights.size():
				_slot_bin[slot] = bin
				_slot_stratum[slot] = stratum
				_slot_height[slot] = _heights[stratum]
				slot += 1


func _start_pulse() -> void:
	_origin = global_position
	_apply_pulse_rules()
	_elapsed = 0.0
	front_m = 0.0
	# Per-pulse setup over the slots (a few hundred), not over points. Every slot gets a fresh
	# random angle, so repeated pulses fill in different spots; stratified, each height has its
	# own slice of the bin, otherwise all heights of a bin share one angle.
	var step: float = TAU / float(_angle_bins)
	var strata: float = float(_heights.size()) if stratify_heights else 1.0
	for bin: int in _angle_bins:
		_bin_rand[bin] = randf()
	for slot: int in _slot_angles.size():
		var bin: int = _slot_bin[slot]
		var within: float = (float(_slot_stratum[slot]) + randf()) / strata if stratify_heights else _bin_rand[bin]
		var angle: float = (float(bin) + within) * step
		_slot_angles[slot] = angle
		_slot_dirs[slot] = Vector3(cos(angle), 0.0, sin(angle))
	_slot_checked.fill(0.0)
	_slot_start.fill(0.0)
	_slot_climbs.fill(0)
	_ground.follow = ground_follow
	_set_ground(_origin.y, false)
	_ground_pending = ground_follow
	ground_points = 0
	ground_looks = 0
	ground_drops = 0
	_open_slots = _slot_checked.size()
	_slot_cursor = 0
	_jitter_queue.clear()
	_jitter_head = 0
	pulse_points = 0
	bounce_rays = 0
	heat_points = 0
	_clear_bounces()
	_collect_heat_sources()
	_sector_hits.resize(_echo_sectors)
	_sector_hits.fill(0)
	_sector_sum.resize(_echo_sectors)
	_sector_sum.fill(Vector3.ZERO)
	active = true
	cooldown_left = overcharge_cooldown_s if overcharged else cooldown_s
	var power: Node = scanner_power()
	if power != null and power.has_method(&"on_pulse_fired"):
		power.call(&"on_pulse_fired")
	if uses_battery and not overcharged and (power == null or _power_uses_battery(power)):
		battery_pct = maxf(battery_pct - battery_cost, 0.0)
	if _point_cloud == null:
		_point_cloud = get_tree().get_first_node_in_group(PointCloud.GROUP) as PointCloud
	pulse_started.emit(_origin)
	Events.scan_started.emit(_origin, self)
	if not silent:
		Events.pulse_emitted.emit(_origin, noise_radius, self)
		Events.noise_made.emit(_origin, noise_radius, self)


## Sets this pulse's range, lifetime and density from the base values and the parent's rules.
func _apply_pulse_rules() -> void:
	var rules: Dictionary = pulse_rules()
	pulse_range_m = range_m * float(rules.get(RULE_RANGE, RULE_DEFAULT_MULT))
	pulse_lifetime_s = dot_lifetime * float(rules.get(RULE_LIFETIME, RULE_DEFAULT_MULT))
	pulse_jitter_per_hit = roundi(float(_jitter_per_hit) * float(rules.get(RULE_DENSITY, RULE_DEFAULT_MULT)))
	pulse_tag_after = int(rules.get(RULE_TAG_AFTER, RULE_DEFAULT_TAG_AFTER))
	_pulse_serial += 1


## How many of this emitter's pulses have hit `enemy` on this floor.
func enemy_pulse_count(enemy: Node) -> int:
	return _enemy_hits.get(enemy.get_instance_id(), Vector2i.ZERO).y


## How many enemies this emitter is counting pulses for (those still on the floor).
func tracked_enemy_count() -> int:
	return _enemy_hits.size()


## Counts this pulse against `enemy` (once a pulse) and returns its count.
func _count_enemy_hit(enemy: Node) -> int:
	var id: int = enemy.get_instance_id()
	if not _enemy_hits.has(id):
		enemy.tree_exiting.connect(_forget_enemy.bind(id), CONNECT_ONE_SHOT)
	var entry: Vector2i = _enemy_hits.get(id, Vector2i.ZERO)
	if entry.x != _pulse_serial:
		entry = Vector2i(_pulse_serial, entry.y + 1)
		_enemy_hits[id] = entry
	return entry.y


func _forget_enemy(id: int) -> void:
	_enemy_hits.erase(id)


## The parent's pulse_rules() (a character's pulse), or {} when the parent has none.
func pulse_rules() -> Dictionary:
	var parent: Node = get_parent()
	if parent == null or not parent.has_method(PULSE_RULES_METHOD):
		return {}
	var rules: Variant = parent.call(PULSE_RULES_METHOD)
	return rules if rules is Dictionary else {}


## True for the player's own pulse, which has first call on the shared ray budget.
func is_primary() -> bool:
	return uses_battery


## Rays this emitter may cast this physics frame: unlimited (its own budgets) for the player's
## pulse, what is left of shared_rays_per_frame for a helper.
func shared_allowance() -> int:
	var frame: int = Engine.get_physics_frames()
	if frame != _shared_frame:
		_shared_frame = frame
		_shared_used = 0
	if is_primary():
		return _max_slot_rays + _max_jitter_rays
	return maxi(_shared_cap - _shared_used, 0)


## Casts the next segment of every open slot, round-robin, up to `budget` rays.
func _advance_slots(space: PhysicsDirectSpaceState3D, budget: int) -> int:
	var total: int = _slot_checked.size()
	var cast: int = 0
	var visited: int = 0
	while visited < total and cast < budget:
		var slot: int = _slot_cursor
		_slot_cursor = (_slot_cursor + 1) % total
		visited += 1
		var checked: float = _slot_checked[slot]
		# Once the wave is at full range every open slot gets its last cast, even if its stored
		# distance (32-bit) rounded up to the front; otherwise the wave could never finish.
		if checked < 0.0 or (checked >= front_m and front_m < pulse_range_m):
			continue
		cast += 1
		var dir: Vector3 = _slot_dirs[slot]
		var base := Vector3(_origin.x, _slot_ray_y[slot], _origin.z)
		# Over raised ground the segment stops where the ray next looks down.
		var looks_down: bool = _slot_raised[slot] != 0 and _slot_next_drop[slot] < front_m
		var end: float = _slot_next_drop[slot] if looks_down else front_m
		var hit: Dictionary = _cast(space, base + dir * maxf(checked - _overlap, 0.0), base + dir * end)
		if hit.is_empty():
			if looks_down:
				cast += 1
				_look_down(space, slot, base + dir * end, end)
			elif front_m >= pulse_range_m:
				_close_slot(slot)
			else:
				_slot_checked[slot] = front_m
			continue
		var hit_pos: Vector3 = hit["position"]
		var along: float = Vector2(hit_pos.x - _origin.x, hit_pos.z - _origin.z).length()
		if _slot_climbs[slot] < _ground.max_climbs and _ground.is_rising(hit):
			_climb(slot, hit, along)
			continue
		_close_slot(slot)
		_record_hit(hit)
		_queue_jitter(slot, along)
		if ricochet_bounces > 0:
			_queue_bounce(hit, dir, along, (pulse_range_m - along) * ricochet_range_mult, ricochet_bounces)
	return cast


## Starts a bounce ray off `hit` (a wall) for a ray that came along `dir`, if it has length left.
func _queue_bounce(hit: Dictionary, dir: Vector3, wave_at: float, length: float, bounces: int) -> void:
	if length <= _overlap or not _is_wall(hit["collider"]):
		return
	var normal: Vector3 = hit["normal"]
	normal.y = 0.0
	if normal.length_squared() < BOUNCE_MIN_NORMAL_SQ:
		return
	var out: Vector3 = dir.bounce(normal.normalized())
	out.y = 0.0
	if out.length_squared() < BOUNCE_MIN_NORMAL_SQ:
		return
	_bounce_from.append((hit["position"] as Vector3) + normal.normalized() * BOUNCE_LIFT_M)
	_bounce_dir.append(out.normalized())
	_bounce_start.append(wave_at)
	_bounce_length.append(length)
	_bounce_checked.append(0.0)
	_bounce_left.append(bounces)


## Casts the next segment of every open bounce ray, up to `budget` rays. A bounce travels with the
## wave: it reaches as far as the wave has gone past the wall it left.
func _advance_bounces(space: PhysicsDirectSpaceState3D, budget: int) -> int:
	var wave: float = wave_speed * _elapsed
	var cast: int = 0
	var i: int = 0
	while i < _bounce_from.size() and cast < budget:
		var length: float = _bounce_length[i]
		var reach: float = minf(wave - _bounce_start[i], length)
		var checked: float = _bounce_checked[i]
		if reach <= checked:
			i += 1
			continue
		cast += 1
		bounce_rays += 1
		var from: Vector3 = _bounce_from[i]
		var dir: Vector3 = _bounce_dir[i]
		var hit: Dictionary = _cast(space, from + dir * maxf(checked - _overlap, 0.0), from + dir * reach)
		if hit.is_empty():
			if reach >= length:
				_remove_bounce(i)
				continue
			_bounce_checked[i] = reach
			i += 1
			continue
		_record_hit(hit, false)
		var left: int = _bounce_left[i] - 1
		var travelled: float = from.distance_to(hit["position"])
		var start: float = _bounce_start[i]
		_remove_bounce(i)
		if left > 0:
			_queue_bounce(hit, dir, start + travelled, length - travelled, left)
	return cast


func _remove_bounce(i: int) -> void:
	_bounce_from.remove_at(i)
	_bounce_dir.remove_at(i)
	_bounce_start.remove_at(i)
	_bounce_length.remove_at(i)
	_bounce_checked.remove_at(i)
	_bounce_left.remove_at(i)


func _clear_bounces() -> void:
	_bounce_from.clear()
	_bounce_dir.clear()
	_bounce_start.clear()
	_bounce_length.clear()
	_bounce_checked.clear()
	_bounce_left.clear()


## Open bounce rays of the pulse under way (tests and debug).
func open_bounce_count() -> int:
	return _bounce_from.size()


## True for a collider a bounce leaves from: anything that isn't an enemy, absorber or pickup.
static func _is_wall(collider: Object) -> bool:
	if not collider is Node:
		return true
	var node := collider as Node
	return not (node.is_in_group(ENEMY_GROUP) or node.is_in_group(ABSORBER_GROUP) or node.is_in_group(PICKUP_GROUP))


## Heatmap: where the enemies are as this pulse starts (a handful of nodes, once per pulse).
func _collect_heat_sources() -> void:
	_heat_sources.clear()
	if heatmap_radius_m <= 0.0 or not is_inside_tree():
		return
	for node: Node in get_tree().get_nodes_in_group(ENEMY_GROUP):
		if node is Node3D and (node as Node3D).is_inside_tree():
			_heat_sources.append((node as Node3D).global_position)


## 0..1: how close the nearest enemy (at pulse start) is to `pos`, 0 beyond heatmap_radius_m.
func heat_at(pos: Vector3) -> float:
	var best: float = INF
	for source: Vector3 in _heat_sources:
		best = minf(best, Vector2(pos.x - source.x, pos.z - source.z).length())
	if best >= heatmap_radius_m:
		return 0.0
	return 1.0 - best / heatmap_radius_m


## The slot's ray met rising ground (`hit`, `along` metres out): a dot there, and the ray
## carries on from that spot at its own height above the new ground.
func _climb(slot: int, hit: Dictionary, along: float) -> void:
	var hit_pos: Vector3 = hit["position"]
	pulse_points += 1
	ground_points += 1
	_add_point(hit_pos, PointCloud.surface_type(hit["collider"]))
	_slot_climbs[slot] += 1
	_slot_floor_y[slot] = hit_pos.y
	_slot_ray_y[slot] = hit_pos.y + _slot_height[slot]
	_slot_raised[slot] = 1 if GroundRay.is_raised(hit["collider"]) else 0
	_slot_next_drop[slot] = along + _ground.drop_step_m
	_slot_start[slot] = along
	_slot_checked[slot] = along
	if along >= pulse_range_m:
		_close_slot(slot)


## The slot's ray, over raised ground, reached `at` (`along` metres out) without a hit: it looks
## down and drops to lower ground if there is some. Its jitter then starts here.
func _look_down(space: PhysicsDirectSpaceState3D, slot: int, at: Vector3, along: float) -> void:
	_slot_checked[slot] = along
	_slot_next_drop[slot] = along + _ground.drop_step_m
	ground_looks += 1
	var lower: Dictionary = _ground.drop_to(space, at, _slot_floor_y[slot])
	if lower.is_empty():
		return
	ground_drops += 1
	var y: float = lower["y"]
	_slot_floor_y[slot] = y
	_slot_ray_y[slot] = y + _slot_height[slot]
	_slot_raised[slot] = 1 if lower["raised"] else 0
	_slot_start[slot] = along


## Ray heights for every slot from ground at `ground_y` (`raised`: raised ground, so they look down).
func _set_ground(ground_y: float, raised: bool) -> void:
	pulse_ground_y = ground_y
	pulse_on_raised = raised
	_slot_raised.fill(1 if raised else 0)
	_slot_next_drop.fill(_ground.drop_step_m)
	for slot: int in _slot_ray_y.size():
		_slot_floor_y[slot] = ground_y
		_slot_ray_y[slot] = ground_y + _slot_height[slot]


## Finds the ground under the emitter (within ground_probe_m below it) on the pulse's first physics
## frame and measures the ray heights from it. No ground there: from the emitter, as before.
func _settle_ground(space: PhysicsDirectSpaceState3D) -> void:
	_ground_pending = false
	var ground: Dictionary = _ground.probe_ground(space, _origin)
	if not ground.is_empty():
		_set_ground(ground["y"], ground["raised"])


func _close_slot(slot: int) -> void:
	_slot_checked[slot] = CLOSED
	_open_slots -= 1


func _queue_jitter(slot: int, distance: float) -> void:
	for _n: int in pulse_jitter_per_hit:
		_jitter_queue.append(_slot_angles[slot])
		_jitter_queue.append(_slot_ray_y[slot])
		_jitter_queue.append(_slot_floor_y[slot])
		_jitter_queue.append(_slot_start[slot])
		_jitter_queue.append(distance)


## Casts queued jitter rays from the pulse origin (or from where their slot last climbed), each at
## a random angle inside its bin and a random height near its slot, reaching a little past the hit
## that spawned it.
func _cast_jitter(space: PhysicsDirectSpaceState3D, budget: int) -> int:
	var half_bin: float = PI / float(_angle_bins)
	var cast: int = 0
	while _jitter_head < _jitter_queue.size() and cast < budget:
		var angle: float = _jitter_queue[_jitter_head] + randf_range(-half_bin, half_bin)
		var floor_y: float = _jitter_queue[_jitter_head + 2]
		var height: float = maxf(_jitter_queue[_jitter_head + 1] + randf_range(-_height_jitter, _height_jitter), floor_y + MIN_RAY_HEIGHT_M)
		var start: float = _jitter_queue[_jitter_head + 3]
		var reach: float = _jitter_queue[_jitter_head + 4] + _jitter_reach
		_jitter_head += JITTER_STRIDE
		cast += 1
		var dir := Vector3(cos(angle), 0.0, sin(angle))
		var base := Vector3(_origin.x, height, _origin.z)
		var hit: Dictionary = _cast(space, base + dir * start, base + dir * reach)
		if not hit.is_empty():
			_record_hit(hit)
	if _jitter_head >= _jitter_queue.size():
		_jitter_queue.clear()
		_jitter_head = 0
	return cast


func _cast(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> Dictionary:
	_query.from = from
	_query.to = to
	return space.intersect_ray(_query)


func _record_hit(hit: Dictionary, echo: bool = true) -> void:
	pulse_points += 1
	var pos: Vector3 = hit["position"]
	var collider: Object = hit["collider"]
	if collider is Node:
		var node := collider as Node
		if not silent and node.is_in_group(ABSORBER_GROUP):
			absorbed_points += 1
			if node.has_method(ABSORBED_METHOD):
				node.call(ABSORBED_METHOD, pos, _origin)
			return
		if node.is_in_group(ENEMY_GROUP):
			var count: int = _count_enemy_hit(node)
			if count < pulse_tag_after and node.has_method(UNTAGGED_HIT_METHOD):
				node.call(UNTAGGED_HIT_METHOD, pos, _origin)
			elif node.has_method(HIT_METHOD):
				node.call(HIT_METHOD, pos, _origin)
			return
		if node.is_in_group(PICKUP_GROUP):
			_add_point(pos, PointCloud.PointType.PICKUP)
			# Pickups may draw their whole shape too (Pickup.on_pulse_hit).
			if node.has_method(HIT_METHOD):
				node.call(HIT_METHOD, pos, _origin)
			return
	var type: PointCloud.PointType = PointCloud.surface_type(collider)
	if type == PointCloud.PointType.WALL and not _heat_sources.is_empty():
		var heat: float = heat_at(pos)
		if heat > 0.0 and _point_cloud != null:
			heat_points += 1
			_point_cloud.add_heat_point(pos, heat, pulse_lifetime_s)
		else:
			_add_point(pos, type)
	else:
		_add_point(pos, type)
	if echo:
		_collect_echo(pos)


## Counts a wall hit towards its sector's echo; fires pulse_echo once per sector per pulse.
func _collect_echo(pos: Vector3) -> void:
	if _echo_sectors <= 0:
		return
	var angle: float = fposmod(atan2(pos.z - _origin.z, pos.x - _origin.x), TAU)
	var sector: int = mini(int(angle / TAU * _echo_sectors), _echo_sectors - 1)
	var hits: int = _sector_hits[sector]
	if hits >= _echo_min_hits:
		return
	hits += 1
	_sector_hits[sector] = hits
	_sector_sum[sector] += pos
	if hits == _echo_min_hits:
		pulse_echo.emit(_sector_sum[sector] / float(hits), _elapsed * _echo_delay_mult)


func _add_point(pos: Vector3, type: PointCloud.PointType) -> void:
	if _point_cloud != null:
		_point_cloud.add_point(pos, type, pulse_lifetime_s)
