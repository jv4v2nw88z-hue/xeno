extends XenoTestScene
## Test: the pulse on raised floors (PulseEmitter, pulse.json ground_*). A kit ramp rises 0.5 m
## towards +X onto a ledge with a wall at its far side. A pulse from the floor paints dots up the
## ramp's slope, and its low rays climb the ramp and reach the foot of the ledge's wall; with
## ground_follow off they stop at the ramp. A pulse from on top of the ledge measures its ray
## heights from the ledge, not the floor below, and its low rays drop back down past the ledge's edge
## to find a low block on the floor below (the ledge and the ramp are raised ground). Grazing a flat
## top is a plain hit, not a climb. The passive sweep and the focus beam follow the same ground
## (GroundRay): from the floor they paint the ramp's slope, from the ledge the low block.
## Play (F6): the emitter pulses from the floor, west of the ramp.

## Fixed seed, so the random ray angles repeat from run to run.
const RNG_SEED: int = 5113
const SETTLE_FRAMES: int = 3
const MAX_WAVE_FRAMES: int = 240
const WORLD_LAYER: int = 1
const RAMP_SCENE: PackedScene = preload("res://scenes/levels/kit/kit_ramp.tscn")
## The kit ramp is 2 m wide, 4 m long and rises 0.5 m towards its -Z; turned -90 degrees it rises
## towards +X, from RAMP_START_X to RAMP_END_X.
const RAMP_CENTRE: Vector3 = Vector3(4.0, 0.0, 0.0)
const RAMP_YAW_DEG: float = -90.0
const RAMP_START_X: float = 2.0
const RAMP_END_X: float = 6.0
const RAMP_HALF_WIDTH: float = 1.0
const LEDGE_HEIGHT: float = 0.5
const LEDGE_SIZE: Vector3 = Vector3(6.0, 0.5, 12.0)
const LEDGE_CENTRE: Vector3 = Vector3(9.0, 0.25, 0.0)
const WALL_SIZE: Vector3 = Vector3(0.5, 3.0, 12.0)
const WALL_CENTRE: Vector3 = Vector3(11.75, 2.0, 0.0)
const FLOOR_SIZE: Vector3 = Vector3(40.0, 0.2, 40.0)
const FLOOR_CENTRE: Vector3 = Vector3(0.0, -0.1, 0.0)
## A low block on the floor south-west of the ledge's edge, lower than any ray from the ledge.
const BLOCK_CENTRE: Vector3 = Vector3(4.0, 0.225, -3.0)
const BLOCK_SIZE: Vector3 = Vector3(1.6, 0.45, 1.6)
## Physics frames the sweep and the beam run for each look (a sweep turn is 2.5 s).
const SWEEP_FRAMES: int = 170
## From the ledge only the sweep's lowest heights pass under the block's top: three turns.
const SWEEP_LEDGE_FRAMES: int = 460
const BEAM_FRAMES: int = 30
## A crate whose flat top is exactly at the highest ray height, off to the west of the floor.
const CRATE_CENTRE_X: float = -6.0
const CRATE_SIZE_XZ: float = 1.0
## Where the emitter stands: on the floor west of the ramp, then on top of the ledge.
const FLOOR_SPOT: Vector3 = Vector3(0.0, 0.0, 0.0)
const LEDGE_SPOT: Vector3 = Vector3(8.0, 0.5, 0.0)
## How far a dot may sit off a surface and still count as on it.
const SURFACE_TOLERANCE_M: float = 0.12
## "The foot of the wall": dots on the wall face no higher than this above the ledge, where only a
## climbing low ray (or its jitter) reaches.
const WALL_FOOT_M: float = 0.45

@onready var _cloud: PointCloud = $PointCloud

var _parent: Node3D
var _emitter: PulseEmitter
var _sweep: PassiveSweep
var _ramp: Node3D
var _beam: FocusBeam
var _wall_face_x: float = 0.0


func setup() -> void:
	seed(RNG_SEED)
	_add_box(FLOOR_CENTRE, FLOOR_SIZE)
	_add_box(LEDGE_CENTRE, LEDGE_SIZE).add_to_group(GroundRay.RAISED_GROUP)
	_add_box(BLOCK_CENTRE, BLOCK_SIZE)
	_add_box(WALL_CENTRE, WALL_SIZE)
	_wall_face_x = WALL_CENTRE.x - WALL_SIZE.x * 0.5
	var top: float = Data.floats("pulse", "ray_heights_m")[Data.floats("pulse", "ray_heights_m").size() - 1]
	_add_box(Vector3(CRATE_CENTRE_X, top * 0.5, 0.0), Vector3(CRATE_SIZE_XZ, top, CRATE_SIZE_XZ))
	var ramp := RAMP_SCENE.instantiate() as Node3D
	ramp.name = "Ramp"
	add_child(ramp)
	ramp.global_position = RAMP_CENTRE
	ramp.rotation_degrees = Vector3(0.0, RAMP_YAW_DEG, 0.0)
	_ramp = ramp
	_parent = Node3D.new()
	_parent.name = "EmitterHolder"
	add_child(_parent)
	_parent.global_position = FLOOR_SPOT
	_emitter = PulseEmitter.new()
	_emitter.name = "Emitter"
	_emitter.uses_battery = false
	_emitter.ignore_cooldown = true
	_emitter.silent = true
	_parent.add_child(_emitter)
	_sweep = PassiveSweep.new()
	_sweep.name = "PassiveSweep"
	_sweep.enabled = false
	_parent.add_child(_sweep)
	_beam = FocusBeam.new()
	_beam.name = "FocusBeam"
	_beam.read_input = false
	_parent.add_child(_beam)


func run_checks() -> void:
	await wait_physics_frames(SETTLE_FRAMES)
	check(_emitter.ground_follow == Data.flag("pulse", "ground_follow"), "ground_follow comes from pulse.json")
	check(_ramp.is_in_group(GroundRay.RAISED_GROUP), "the kit ramp is raised ground")
	_check_ramp_grid()

	# From the floor, following the ground.
	var follow: Dictionary = await _pulse()
	check(follow["done"], "the pulse finishes (%d frames)" % follow["frames"])
	check(is_zero_approx(_emitter.pulse_ground_y), "on the floor the ray heights are measured from y 0")
	check(_emitter.ground_points > 0 and follow["slope"] > 0,
		"the ramp's slope gets dots (%d climbs, %d dots on the slope)" % [_emitter.ground_points, follow["slope"]])
	check(follow["foot"] > 0, "low rays climb the ramp and reach the foot of the ledge's wall (%d dots)" % follow["foot"])
	check(follow["crate_top"] == 0, "grazing the crate's flat top is a plain hit, not a climb")

	# The same pulse with ground_follow off: rays stop at the ramp, as before.
	_emitter.ground_follow = false
	var flat: Dictionary = await _pulse()
	check(flat["done"] and _emitter.ground_points == 0, "ground_follow off: no climbs")
	check(follow["foot"] > flat["foot"],
		"ground_follow off: fewer dots at the wall's foot behind the ramp (%d vs %d)" % [flat["foot"], follow["foot"]])
	_emitter.ground_follow = true

	# From on top of the ledge: heights from the ledge.
	_parent.global_position = LEDGE_SPOT
	await wait_physics_frames(SETTLE_FRAMES)
	var high: Dictionary = await _pulse()
	check(high["done"], "the pulse from the ledge finishes")
	check(absf(_emitter.pulse_ground_y - LEDGE_HEIGHT) < SURFACE_TOLERANCE_M,
		"standing on the ledge the ray heights are measured from it (ground at %.2f m)" % _emitter.pulse_ground_y)
	check(high["wall_min_y"] > LEDGE_HEIGHT and high["wall_min_y"] < LEDGE_HEIGHT + WALL_FOOT_M + SURFACE_TOLERANCE_M,
		"its low ray paints the wall just above the ledge (lowest dot %.2f m)" % high["wall_min_y"])
	check(_emitter.pulse_on_raised and _emitter.ground_drops > 0,
		"rays from the ledge look down and drop past its edge (%d looks, %d drops)" % [_emitter.ground_looks, _emitter.ground_drops])
	check(high["block"] > 0, "dropped rays find the low block on the floor below (%d dots)" % high["block"])
	_emitter.ground_follow = false
	var stay: Dictionary = await _pulse()
	check(stay["done"] and stay["block"] == 0, "ground_follow off: the low block stays unseen from the ledge")
	_emitter.ground_follow = true

	# The passive sweep and the focus beam: from the floor they climb the ramp, from the ledge
	# they drop down to the low block.
	_parent.global_position = FLOOR_SPOT
	_parent.rotation_degrees = Vector3(0.0, -90.0, 0.0)  # the beam's forward (-Z) turns to +X
	await wait_physics_frames(SETTLE_FRAMES)
	var sweep_floor: Dictionary = await _look(true, SWEEP_FRAMES)
	check(sweep_floor["slope"] > 0, "the passive sweep paints the ramp's slope (%d dots)" % sweep_floor["slope"])
	var beam_floor: Dictionary = await _look(false, BEAM_FRAMES)
	check(beam_floor["slope"] > 0 and beam_floor["foot"] > 0,
		"the focus beam climbs the ramp to the ledge wall's foot (%d slope, %d foot dots)" % [beam_floor["slope"], beam_floor["foot"]])
	_parent.global_position = LEDGE_SPOT
	# Towards the low block: forward (-Z) turned to point from the ledge spot at the block.
	var to_block: Vector3 = BLOCK_CENTRE - LEDGE_SPOT
	_parent.rotation = Vector3(0.0, atan2(-to_block.x, -to_block.z), 0.0)
	await wait_physics_frames(SETTLE_FRAMES)
	var sweep_high: Dictionary = await _look(true, SWEEP_LEDGE_FRAMES)
	check(sweep_high["block"] > 0, "the passive sweep from the ledge finds the low block (%d dots)" % sweep_high["block"])
	var beam_high: Dictionary = await _look(false, BEAM_FRAMES)
	check(beam_high["block"] > 0, "the focus beam from the ledge finds the low block (%d dots)" % beam_high["block"])


## The ramp's own floor grid lies on its slope: its low end at the foot, its high end at the top.
func _check_ramp_grid() -> void:
	var grid: MeshInstance3D = null
	for node: Node in _ramp.find_children("Grid*", "MeshInstance3D", false, false):
		grid = node as MeshInstance3D
	if grid == null or not grid.mesh is PlaneMesh:
		check(false, "the kit ramp has a floor grid on its slope")
		return
	var half: float = (grid.mesh as PlaneMesh).size.y * 0.5
	var a: Vector3 = grid.to_global(Vector3(0.0, 0.0, -half))
	var b: Vector3 = grid.to_global(Vector3(0.0, 0.0, half))
	var low: Vector3 = a if a.y < b.y else b
	var high: Vector3 = b if a.y < b.y else a
	check(absf(low.x - RAMP_START_X) < SURFACE_TOLERANCE_M and low.y < SURFACE_TOLERANCE_M * 0.5
		and absf(high.x - RAMP_END_X) < SURFACE_TOLERANCE_M and absf(high.y - LEDGE_HEIGHT) < SURFACE_TOLERANCE_M * 0.5
		and grid.layers == 1,
		"the kit ramp has a floor grid on its slope (%.2f m at x %.1f to %.2f m at x %.1f)" % [low.y, low.x, high.y, high.x])


## Runs the sweep (or holds the beam) for `frames` physics frames and counts its dots.
func _look(sweep: bool, frames: int) -> Dictionary:
	var first: int = _cloud.history_positions.size()
	if sweep:
		_sweep.set_enabled(true)
	else:
		_beam.set_held(true)
	await wait_physics_frames(frames)
	_sweep.set_enabled(false)
	_beam.set_held(false)
	return _count(first)


## One pulse to the end. Counts dots on the ramp's slope, at the foot of the ledge wall behind the
## ramp, on the crate's top, and the lowest dot on the wall.
func _pulse() -> Dictionary:
	var first: int = _cloud.history_positions.size()
	var result: Dictionary = {"done": false, "frames": 0, "slope": 0, "foot": 0, "crate_top": 0, "wall_min_y": INF}
	if not _emitter.try_pulse():
		return result
	var frames: int = 0
	while _emitter.active and frames < MAX_WAVE_FRAMES:
		await get_tree().physics_frame
		frames += 1
	result.merge(_count(first), true)
	result["done"] = not _emitter.active
	result["frames"] = frames
	return result


## Counts the dots written since `first`.
func _count(first: int) -> Dictionary:
	var result: Dictionary = {"slope": 0, "foot": 0, "crate_top": 0, "wall_min_y": INF, "block": 0}
	var top: float = Data.floats("pulse", "ray_heights_m")[Data.floats("pulse", "ray_heights_m").size() - 1]
	for i: int in range(first, _cloud.history_positions.size()):
		var p: Vector3 = _cloud.history_positions[i]
		if p.x > RAMP_START_X and p.x < RAMP_END_X and absf(p.z) < RAMP_HALF_WIDTH:
			var slope_y: float = (p.x - RAMP_START_X) / (RAMP_END_X - RAMP_START_X) * LEDGE_HEIGHT
			if absf(p.y - slope_y) < SURFACE_TOLERANCE_M:
				result["slope"] += 1
		if absf(p.x - _wall_face_x) < SURFACE_TOLERANCE_M:
			result["wall_min_y"] = minf(result["wall_min_y"], p.y)
			if absf(p.z) < RAMP_HALF_WIDTH and p.y < LEDGE_HEIGHT + WALL_FOOT_M:
				result["foot"] += 1
		if absf(p.x - BLOCK_CENTRE.x) < BLOCK_SIZE.x * 0.5 + SURFACE_TOLERANCE_M \
				and absf(p.z - BLOCK_CENTRE.z) < BLOCK_SIZE.z * 0.5 + SURFACE_TOLERANCE_M and p.y < BLOCK_SIZE.y:
			result["block"] += 1
		if absf(p.x - CRATE_CENTRE_X) < CRATE_SIZE_XZ * 0.5 and absf(p.y - top) < SURFACE_TOLERANCE_M * 0.1:
			result["crate_top"] += 1
	return result


func _add_box(at: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = WORLD_LAYER
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	add_child(body)
	body.global_position = at
	return body
