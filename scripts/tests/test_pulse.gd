extends XenoTestScene
## Test: the pulse. An expanding ring of raycasts paints the walls it reaches, is blocked by walls,
## costs battery, starts a cooldown and emits the noise event.
## Play (F6): press Space (or RB) to pulse. Move with WASD. F1 shows the grey box.

const SETTLE_FRAMES: int = 10
const MAX_WAVE_FRAMES: int = 240
const MIN_POINTS: int = 500
const TOLERANCE_M: float = 0.1
## Faces that bound what a pulse from room A can see (see scenes/levels/grey_box_01.tscn).
const ROOM_A_WEST_FACE_X: float = -11.8
const CORRIDOR_START_X: float = 0.3
const CORRIDOR_END_X: float = 9.7
const CORRIDOR_INNER_FACE_Z: float = 1.3

var _heard_origin: Vector3 = Vector3.INF
var _heard_radius: float = 0.0

@onready var _level: GreyBoxLevel = $GreyBox01
@onready var _player: Player = $Player
@onready var _cloud: PointCloud = $PointCloud


func setup() -> void:
	_player.global_position = _level.get_spawn("PlayerSpawn")
	_cloud.record_history = true
	# This scene checks the pulse alone: every point in the cloud must come from it.
	_player.sweep.enabled = false
	# It checks the battery rules, so a character's scanner heat (WARDEN-7) must not take over.
	for child: Node in _player.get_children():
		if child.is_in_group(PulseEmitter.SCANNER_POWER_GROUP):
			child.remove_from_group(PulseEmitter.SCANNER_POWER_GROUP)


func run_checks() -> void:
	await wait_physics_frames(SETTLE_FRAMES)
	var emitter: PulseEmitter = _player.emitter
	Events.pulse_emitted.connect(_on_pulse_emitted)
	var battery_before: float = emitter.battery_pct

	check(emitter.try_pulse(), "first pulse fires")
	check(not emitter.try_pulse(), "a second pulse during cooldown does not fire")
	check(is_equal_approx(emitter.cooldown_left, Data.num("pulse", "cooldown_s")), "cooldown starts at cooldown_s")
	check(is_equal_approx(battery_before - emitter.battery_pct, Data.num("pulse", "battery_per_pulse_pct")),
		"the pulse costs battery_per_pulse_pct")
	check(_heard_origin.distance_to(_player.global_position) < TOLERANCE_M, "Events.pulse_emitted fires at the player")
	check(is_equal_approx(_heard_radius, Data.num("pulse", "noise_radius_m")), "the noise radius comes from data")

	var frames: int = 0
	while emitter.active and frames < MAX_WAVE_FRAMES:
		await get_tree().physics_frame
		frames += 1
	# The player's character may stretch the range (pulse_rules(): WARDEN-7's range_mult).
	var reach: float = Data.num("pulse", "range_m") * float(_player.pulse_rules()["range_mult"])
	check(is_equal_approx(emitter.pulse_range_m, reach), "the pulse reaches range_m x the character's range_mult (%.1f m)" % reach)
	var expected_frames: int = ceili(reach / Data.num("pulse", "wave_speed_mps") * Engine.physics_ticks_per_second)
	check(not emitter.active, "the wave finishes (%d frames, about %d expected)" % [frames, expected_frames])
	# It ends early once every ray has hit a wall; room A's farthest wall is past the shared
	# range_m but nearer than WARDEN-7's stretched reach.
	var base_frames: int = ceili(Data.num("pulse", "range_m") / Data.num("pulse", "wave_speed_mps") * Engine.physics_ticks_per_second)
	check(frames >= base_frames - 2 and frames <= expected_frames + 2, "the wave expands at wave speed and stops by range / wave speed")
	check(emitter.pulse_points >= MIN_POINTS, "the pulse paints at least %d points (%d)" % [MIN_POINTS, emitter.pulse_points])
	# Pickups the pulse touched add their whole case on top (Pickup._paint_shell).
	var shell_points: int = 0
	for node: Node in get_tree().get_nodes_in_group(Pickup.GROUP):
		var pickup := node as Pickup
		if pickup != null:
			shell_points += pickup.shells_painted * Data.integer("pickups", pickup.pickup_id + ".shell_points")
	check(_cloud.total_written == emitter.pulse_points + shell_points,
		"every hit becomes a point, plus each touched pickup's case (%d + %d)" % [emitter.pulse_points, shell_points])

	# One-off pass over the recorded points, to check occlusion. Tests only; never do this per frame.
	var origin: Vector3 = _heard_origin
	var max_dist: float = reach + Data.num("pulse", "jitter_reach_m") + TOLERANCE_M
	var too_far: int = 0
	var behind_walls: int = 0
	var too_close: int = 0
	var pickups: int = 0
	for i: int in _cloud.total_written:
		var p: Vector3 = _cloud.history_positions[i]
		var flat: float = Vector2(p.x - origin.x, p.z - origin.z).length()
		if flat > max_dist:
			too_far += 1
		if flat < TOLERANCE_M * 5.0:
			too_close += 1
		if p.x < ROOM_A_WEST_FACE_X - TOLERANCE_M:
			behind_walls += 1
		if p.x > CORRIDOR_START_X and p.x < CORRIDOR_END_X and absf(p.z) > CORRIDOR_INNER_FACE_Z + TOLERANCE_M:
			behind_walls += 1
		if _cloud.history_types[i] == PointCloud.PointType.PICKUP:
			pickups += 1
	check(too_far == 0, "no point lies beyond the pulse range (%d did)" % too_far)
	check(behind_walls == 0, "walls block the wave: no points behind them (%d were)" % behind_walls)
	check(too_close == 0, "the pulse never hits the player's own body (%d points did)" % too_close)
	check(pickups > 0, "the battery pickup is painted as a pickup (%d points)" % pickups)


func _on_pulse_emitted(origin: Vector3, noise_radius: float, _source: Node) -> void:
	_heard_origin = origin
	_heard_radius = noise_radius
