class_name PackTactics
extends RefCounted
## How one member of a pack closes in on its target, so a crowd doesn't trail after the player in
## single file (a component of Enemy, not a node; plain functions on data, no engine state).
## Each enemy rolls its own role and quirks once, when it is made:
## - DIRECT goes straight for the target.
## - FLANK swings wide to one side (side = -1 or +1) by flank_offset_m, and closes the gap as it
##   gets near (the offset fades out inside flank_fade_m), so it arrives from the side.
## - INTERCEPT aims where the target is heading: target + target velocity x the time it needs to
##   get there (at most intercept_lead_max_s), so it cuts the player off instead of following.
## On top of the role every member weaves a little from side to side (weave_strength, a fraction of
## its speed, at its own rate and phase), walks at its own speed (move_speed x 1 +- speed_variation)
## and steps away from pack mates closer than separation_m. All of it only while another enemy is
## within pack_radius_m (Enemy.in_pack()): a lone enemy comes straight at you.
## Tuning: data/enemies.json "<type>.pack" (enabled false or no section: plain straight chase).

enum Role { DIRECT, FLANK, INTERCEPT }

const ROLE_KEYS: Dictionary[String, Role] = {
	"direct": Role.DIRECT,
	"flank": Role.FLANK,
	"intercept": Role.INTERCEPT,
}
## Below this length a direction is treated as "none".
const MIN_LENGTH_M: float = 0.01

var enabled: bool = false
## It acts as a pack only while another enemy is this close.
var pack_radius: float = 0.0
var role: Role = Role.DIRECT
## -1 swings to the target's left (seen from the enemy), +1 to its right.
var side: float = 1.0
var flank_offset: float = 0.0
var flank_fade: float = 0.0
var lead_max_s: float = 0.0
var weave_strength: float = 0.0
var weave_fade: float = 0.0
## Radians per second, and where in the swing it starts.
var weave_rate: float = 0.0
var weave_phase: float = 0.0
## This member's speed factor (1 +- speed_variation).
var speed_factor: float = 1.0
var separation_radius: float = 0.0
var separation_weight: float = 0.0


## Reads "<prefix>pack.*" from `file`, rolling this member's role and quirks with randf().
static func from_data(file: String, prefix: String) -> PackTactics:
	var pack := PackTactics.new()
	var key: String = prefix + "pack."
	if not Data.has_value(file, key + "enabled") or not Data.flag(file, key + "enabled"):
		return pack
	pack.enabled = true
	pack.pack_radius = Data.num(file, key + "pack_radius_m")
	pack.role = pick_role(Data.section(file, key + "role_weights"), randf())
	pack.side = -1.0 if randf() < 0.5 else 1.0
	pack.flank_offset = Data.num(file, key + "flank_offset_m")
	pack.flank_fade = Data.num(file, key + "flank_fade_m")
	pack.lead_max_s = Data.num(file, key + "intercept_lead_max_s")
	pack.weave_strength = Data.num(file, key + "weave_strength")
	pack.weave_fade = Data.num(file, key + "weave_fade_m")
	pack.weave_rate = TAU * randf_range(Data.num(file, key + "weave_hz_min"), Data.num(file, key + "weave_hz_max"))
	pack.weave_phase = randf() * TAU
	var variation: float = Data.num(file, key + "speed_variation")
	pack.speed_factor = 1.0 + randf_range(-variation, variation)
	pack.separation_radius = Data.num(file, key + "separation_m")
	pack.separation_weight = Data.num(file, key + "separation_weight")
	return pack


## The role whose share of the total weight `roll` (0..1) lands in. Unknown names are skipped.
static func pick_role(weights: Dictionary, roll: float) -> Role:
	var total: float = 0.0
	for name: Variant in weights:
		if ROLE_KEYS.has(String(name)):
			total += float(weights[name])
	if total <= 0.0:
		return Role.DIRECT
	var pick: float = roll * total
	for name: Variant in weights:
		if not ROLE_KEYS.has(String(name)):
			continue
		pick -= float(weights[name])
		if pick < 0.0:
			return ROLE_KEYS[String(name)]
	return ROLE_KEYS[String(weights.keys().back())] if ROLE_KEYS.has(String(weights.keys().back())) else Role.DIRECT


static func role_name(r: Role) -> String:
	return Role.keys()[r]


## Where to head for, on the ground plane, to close in on `target` (moving at `target_velocity`)
## from `here` at `speed`, by this member's role.
func goal(target: Vector3, target_velocity: Vector3, here: Vector3, speed: float) -> Vector3:
	if not enabled:
		return target
	var away: Vector3 = here - target
	away.y = 0.0
	var distance: float = away.length()
	match role:
		Role.INTERCEPT:
			var flat_velocity := Vector3(target_velocity.x, 0.0, target_velocity.z)
			var lead: float = minf(distance / maxf(speed, MIN_LENGTH_M), lead_max_s)
			return target + flat_velocity * lead
		Role.FLANK:
			if distance < MIN_LENGTH_M:
				return target
			var dir: Vector3 = away / distance
			var fade: float = clampf(distance / maxf(flank_fade, MIN_LENGTH_M), 0.0, 1.0)
			return target + perpendicular(dir) * side * flank_offset * fade
	return target


## A ground velocity of length `speed` along `forward`, swung from side to side by the weave
## (faded out within weave_fade_m of the goal) at `time` seconds.
func weave(forward: Vector3, speed: float, time: float, distance_to_goal: float) -> Vector3:
	var flat := Vector3(forward.x, 0.0, forward.z)
	if flat.length() < MIN_LENGTH_M:
		return Vector3.ZERO
	flat = flat.normalized()
	if not enabled or weave_strength <= 0.0:
		return flat * speed
	var fade: float = clampf(distance_to_goal / maxf(weave_fade, MIN_LENGTH_M), 0.0, 1.0)
	var sway: float = sin(time * weave_rate + weave_phase) * weave_strength * fade
	return (flat + perpendicular(flat) * sway).normalized() * speed


## A push away from pack mates closer than separation_m: each mate pushes harder the closer it is.
## Scaled by separation_weight, as a fraction of a unit direction (add it to the steering direction).
func separation(here: Vector3, mates: PackedVector3Array) -> Vector3:
	if not enabled or separation_radius <= 0.0:
		return Vector3.ZERO
	var push := Vector3.ZERO
	for mate: Vector3 in mates:
		var away: Vector3 = here - mate
		away.y = 0.0
		var distance: float = away.length()
		if distance < MIN_LENGTH_M or distance >= separation_radius:
			continue
		push += away / distance * (1.0 - distance / separation_radius)
	return push * separation_weight


## The ground-plane direction a quarter turn from `dir` (to the right of it, seen from above with
## screen up = world -Z).
static func perpendicular(dir: Vector3) -> Vector3:
	return Vector3(-dir.z, 0.0, dir.x)
