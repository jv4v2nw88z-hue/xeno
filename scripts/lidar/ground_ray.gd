class_name GroundRay
extends RefCounted
## Level rays over raised floors (docs/decisions.md, "Raised floors"), shared by the pulse, the
## passive sweep and the focus beam. A scan ray runs level at a set height above the ground under
## it, not above the scanner:
##   - Up: when it meets ground rising under it (a world surface whose normal.y is at least
##     ground_normal_min_y and not flat: a ramp, not a wall or a ledge top grazed edge-on), that hit
##     is a ground dot and the ray carries on from there at its height above the new ground, at most
##     ground_max_climbs times.
##   - Down: while the ground under the ray is raised ground (a collider in group RAISED_GROUP: the
##     kit ramp, a cave ledge), the ray looks down every ground_drop_step_m; ground more than
##     ground_drop_min_m lower (within ground_drop_probe_m) becomes its new ground. On ordinary floor
##     it never looks down, so flat floors cost no extra rays.
## trace() runs one whole ray (the sweep and the beam); the pulse, which casts its rays a segment a
## frame, uses the same settings and checks (is_rising, drop_to, probe_ground).
## Tuning: data/pulse.json (ground_*), all placeholders.

## Raised ground: colliders in this group are what a ray looks down from (level geometry joins it).
const RAISED_GROUP: StringName = &"raised_ground"
const DATA_FILE: String = "pulse"
## Physics layer 1, world: the only thing a ray climbs over or a probe stands on.
const WORLD_MASK: int = 1 << 0
## A probe for the ground under a scanner starts this far above it, so ground level with its feet
## is found.
const PROBE_LIFT_M: float = 0.1
## A level ray can meet a flat top only by grazing its edge (a crate exactly at a ray's height):
## that is a plain hit. Only a tilted surface (normal.y below this) is rising ground.
const FLAT_NORMAL_Y: float = 0.999
## Groups whose bodies are never ground (a ray stops on them as usual).
const NOT_GROUND_GROUPS: Array[StringName] = [&"enemy", &"pickup", &"pulse_absorber"]

var follow: bool
var min_normal_y: float
var max_climbs: int
var probe_m: float
var drop_step_m: float
var drop_min_m: float
var drop_probe_m: float
## Rays the last trace() or probe cast, the main ray's segments included.
var last_rays: int = 0

var _probe := PhysicsRayQueryParameters3D.new()


func _init() -> void:
	follow = Data.flag(DATA_FILE, "ground_follow")
	min_normal_y = Data.num(DATA_FILE, "ground_normal_min_y")
	max_climbs = Data.integer(DATA_FILE, "ground_max_climbs")
	probe_m = Data.num(DATA_FILE, "ground_probe_m")
	drop_step_m = Data.num(DATA_FILE, "ground_drop_step_m")
	drop_min_m = Data.num(DATA_FILE, "ground_drop_min_m")
	drop_probe_m = Data.num(DATA_FILE, "ground_drop_probe_m")
	_probe.collision_mask = WORLD_MASK


static func is_raised(collider: Object) -> bool:
	return collider is Node and (collider as Node).is_in_group(RAISED_GROUP)


## True if `hit` is ground rising under a level ray (a ramp), not a wall.
func is_rising(hit: Dictionary) -> bool:
	if not follow:
		return false
	var normal: Vector3 = hit["normal"]
	if normal.y < min_normal_y or normal.y > FLAT_NORMAL_Y:
		return false
	var collider: Object = hit["collider"]
	if collider is Node:
		for group: StringName in NOT_GROUND_GROUPS:
			if (collider as Node).is_in_group(group):
				return false
	return true


## The ground under `pos` (within probe_m below it): {"y": float, "raised": bool}, or {} if none
## (or ground following is off).
func probe_ground(space: PhysicsDirectSpaceState3D, pos: Vector3) -> Dictionary:
	if not follow:
		return {}
	last_rays = 1
	return _ground_hit(space, pos + Vector3.UP * PROBE_LIFT_M, pos + Vector3.DOWN * probe_m)


## Looks down from a level ray at `pos` (ground at `floor_y` under it): the lower ground it should
## drop to, {"y", "raised"}, or {} if the ground there is not lower by drop_min_m.
func drop_to(space: PhysicsDirectSpaceState3D, pos: Vector3, floor_y: float) -> Dictionary:
	var ground: Dictionary = _ground_hit(space, pos, Vector3(pos.x, floor_y - drop_probe_m, pos.z))
	if ground.is_empty() or (ground["y"] as float) > floor_y - drop_min_m:
		return {}
	return ground


## One whole level ray from `origin` (x and z; ground at `floor_y` under it, `raised` if that
## ground is raised ground) along `dir` (level, unit) for `length` metres, `height` above the
## ground. `query` carries the ray's mask and exclusions. Ground dots it climbed over are appended
## to `ground_hits`. Returns the hit that stopped it, or {}.
func trace(space: PhysicsDirectSpaceState3D, query: PhysicsRayQueryParameters3D, origin: Vector3,
		floor_y: float, raised: bool, dir: Vector3, height: float, length: float,
		ground_hits: Array[Dictionary]) -> Dictionary:
	last_rays = 0
	var ray_y: float = floor_y + height
	var start: float = 0.0
	var climbs: int = 0
	var next_drop: float = drop_step_m
	while true:
		var looks_down: bool = follow and raised
		var end: float = minf(length, next_drop) if looks_down else length
		var base := Vector3(origin.x, ray_y, origin.z)
		query.from = base + dir * start
		query.to = base + dir * end
		last_rays += 1
		var hit: Dictionary = space.intersect_ray(query)
		if not hit.is_empty():
			if climbs >= max_climbs or not is_rising(hit):
				return hit
			climbs += 1
			ground_hits.append(hit)
			var at: Vector3 = hit["position"]
			floor_y = at.y
			ray_y = floor_y + height
			raised = is_raised(hit["collider"])
			start = Vector2(at.x - origin.x, at.z - origin.z).length()
			next_drop = start + drop_step_m
			if start >= length:
				return {}
			continue
		if end >= length:
			return {}
		start = end
		next_drop = end + drop_step_m
		last_rays += 1
		var lower: Dictionary = drop_to(space, base + dir * end, floor_y)
		if not lower.is_empty():
			floor_y = lower["y"]
			ray_y = floor_y + height
			raised = lower["raised"]
	return {}


func _ground_hit(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> Dictionary:
	_probe.from = from
	_probe.to = to
	var hit: Dictionary = space.intersect_ray(_probe)
	if hit.is_empty() or (hit["normal"] as Vector3).y < min_normal_y:
		return {}
	return {"y": (hit["position"] as Vector3).y, "raised": is_raised(hit["collider"])}
