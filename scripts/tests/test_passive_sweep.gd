extends XenoTestScene
## Test: the passive sweep. A slow rotating line paints nearby walls with short-lived dots, for free,
## and never shows enemies or pickups or makes noise.
## Play (F6): just stand still and watch room A's walls fill in around you, then walk around.
## A Drifter stands 3 m away: the sweep never shows it (press Space to pulse and it lights up red).
## The battery pickup in the corner stays dark too. F1 shows the grey box.

const SETTLE_FRAMES: int = 2
const EXTRA_FRAMES: int = 2
const DISABLED_FRAMES: int = 30
const TOLERANCE_M: float = 0.1
const ANGLE_TOLERANCE: float = 0.05
## Room A's west wall face and the corridor's inner wall faces (see scenes/levels/grey_box_01.tscn).
const ROOM_A_WEST_FACE_X: float = -11.8
const CORRIDOR_INNER_FACE_Z: float = 1.3
const CORRIDOR_SPOT: Vector3 = Vector3(5.0, 0.0, 0.0)
## A Drifter's body radius plus a little: no sweep point may land on it.
const DRIFTER_CLEARANCE_M: float = 0.5

var _pulses_heard: int = 0

@onready var _level: GreyBoxLevel = $GreyBox01
@onready var _player: Player = $Player
@onready var _drifter: Drifter = $Drifter
@onready var _cloud: PointCloud = $PointCloud


func setup() -> void:
	_player.global_position = _level.get_spawn("PlayerSpawn")
	_cloud.record_history = true


func run_checks() -> void:
	await wait_physics_frames(SETTLE_FRAMES)
	Events.pulse_emitted.connect(_on_pulse_emitted)
	var sweep: PassiveSweep = _player.sweep
	var origin: Vector3 = _player.global_position
	var battery_before: float = _player.emitter.battery_pct
	var radius: float = Data.num("pulse", "passive_sweep_radius_m")
	var period: float = Data.num("pulse", "passive_sweep_period_s")
	var per_rev: int = Data.integer("pulse", "passive_sweep_rays_per_rev")
	var lifetime: float = Data.num("pulse", "passive_sweep_dot_lifetime_s")
	var rev_frames: int = ceili(period * Engine.physics_ticks_per_second)
	check(sweep.enabled, "the sweep is on by default")
	check(origin.distance_to(_drifter.global_position) < radius, "setup: the Drifter stands inside the sweep radius")

	# One full turn.
	var rays_before: int = sweep.rays_cast
	await wait_physics_frames(rev_frames)
	var rays: int = sweep.rays_cast - rays_before
	check(absi(rays - per_rev) <= 2, "one turn takes passive_sweep_period_s and casts rays_per_rev rays (%d)" % rays)
	check(sweep.last_frame_rays <= Data.integer("pulse", "passive_sweep_max_rays_per_frame"), "rays per frame stay under the cap")
	check(_cloud.total_written == sweep.points_written, "every sweep hit becomes a point (the only writer here)")
	check(sweep.points_written >= per_rev / 3, "the sweep paints room A's nearby walls (%d points)" % sweep.points_written)

	# One-off pass over the recorded points. Tests only; never do this per frame.
	var too_far: int = 0
	var not_walls: int = 0
	var on_drifter: int = 0
	var on_west_wall: int = 0
	var drifter_flat := Vector2(_drifter.global_position.x, _drifter.global_position.z)
	for i: int in _cloud.total_written:
		var p: Vector3 = _cloud.history_positions[i]
		if Vector2(p.x - origin.x, p.z - origin.z).length() > radius + TOLERANCE_M:
			too_far += 1
		if _cloud.history_types[i] != PointCloud.PointType.WALL:
			not_walls += 1
		if Vector2(p.x, p.z).distance_to(drifter_flat) < DRIFTER_CLEARANCE_M:
			on_drifter += 1
		if p.x < ROOM_A_WEST_FACE_X + TOLERANCE_M:
			on_west_wall += 1
	check(too_far == 0, "no sweep point lies beyond passive_sweep_radius_m (%d did)" % too_far)
	check(on_west_wall > 0, "room A's west wall, 3.8 m away, gets dots (%d)" % on_west_wall)
	check(not_walls == 0, "the sweep never paints pickups: walls only (%d were not walls)" % not_walls)
	check(on_drifter == 0 and _drifter.tag.hit_count == 0, "the sweep never reveals the Drifter")
	check(_pulses_heard == 0 and _drifter.heard_count == 0, "the sweep is silent: no noise event")
	check(is_equal_approx(_player.emitter.battery_pct, battery_before), "the sweep costs no battery")

	# The wedge follows the line and the player.
	var wedge: Node3D = sweep.get_node("SweepWedge")
	var lead: Vector3 = wedge.global_transform.basis * Vector3.RIGHT
	check(lead.distance_to(Vector3(cos(sweep.angle), 0.0, sin(sweep.angle))) < ANGLE_TOLERANCE, "the radar wedge points along the sweep line")
	check(Vector2(wedge.global_position.x - origin.x, wedge.global_position.z - origin.z).length() < TOLERANCE_M,
		"the radar wedge is centred on the player")

	# Low density: dots expire, so the live count stays near one turn's worth.
	await wait_physics_frames(ceili(lifetime * Engine.physics_ticks_per_second) + EXTRA_FRAMES)
	var max_live: int = ceili(per_rev * lifetime / period)
	check(_cloud.live_count() <= max_live, "sweep dots expire: at most %d live (%d)" % [max_live, _cloud.live_count()])

	# It scans from wherever the player is now.
	_player.global_position = CORRIDOR_SPOT
	var first_new: int = _cloud.total_written
	await wait_physics_frames(rev_frames)
	var corridor_points: int = 0
	var off_origin: int = 0
	for i: int in range(first_new, _cloud.total_written):
		var p: Vector3 = _cloud.history_positions[i]
		if Vector2(p.x - CORRIDOR_SPOT.x, p.z - CORRIDOR_SPOT.z).length() > radius + TOLERANCE_M:
			off_origin += 1
		if absf(absf(p.z) - CORRIDOR_INNER_FACE_Z) < TOLERANCE_M:
			corridor_points += 1
	check(off_origin == 0, "after moving, every new dot is within range of the new spot (%d were not)" % off_origin)
	check(corridor_points > 0, "the sweep paints the corridor walls around the new spot (%d)" % corridor_points)

	# Off means off.
	sweep.enabled = false
	var written_before: int = _cloud.total_written
	await wait_physics_frames(DISABLED_FRAMES)
	check(_cloud.total_written == written_before, "a disabled sweep writes nothing")
	check(not wedge.visible, "a disabled sweep hides its wedge")


func _on_pulse_emitted(_origin: Vector3, _noise_radius: float, _source: Node) -> void:
	_pulses_heard += 1
