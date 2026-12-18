extends XenoTestScene
## Ines's nail gun feels heavy (scripts/models/weapon_weight.gd, data/models.json weapons.nail_gun.weight):
## at rest it droops (nose low, hanging under the grip line); speeding up pushes it back toward her and
## stopping surges it forward, past where it settles (follow-through); a turn pulls its nose behind the
## aim and it swings on when the turn stops; a shot kicks it back and up and it settles slowly, over
## most of a second; her right hand stays on the grip through all of it; a weapon without a weight
## section (WARDEN-7's rifle) feels as before.
## Visual run (F6): Ines stands in the light and walks, turns and fires on a loop (no keys).

const MODELS: String = "models"
const ID: String = "ines_varga"
const WEAPON: String = "nail_gun"
const RIFLE_ID: String = "warden_7"
const RIFLE: String = "assault_rifle"
const STEP_S: float = 1.0 / 60.0
const SETTLE_S: float = 2.0
const WALK_MPS: float = 2.0
const TURN_RATE: float = 8.0
const TURN_S: float = 0.25
const HAND_TOLERANCE_M: float = 0.03
const HAND_FRAMES: int = 90
const HAND_MOVE_FRAMES: int = 30
const HAND_SKIP_FRAMES: int = 2
## Checks, in metres and degrees.
const DROOP_MIN_M: float = 0.01
const DROOP_PITCH_MIN_DEG: float = 2.0
const TRAIL_MIN_M: float = 0.005
const SURGE_MIN_M: float = 0.003
const YAW_LAG_MIN_DEG: float = 2.0
const SWING_ON_MIN_DEG: float = 0.3
const RECOIL_BACK_MIN_M: float = 0.02
const RECOIL_PITCH_MIN_DEG: float = 2.0
## The recoil has settled when it is under this fraction of its peak.
const SETTLED_FRAC: float = 0.15
const SETTLE_MIN_S: float = 0.35
const SETTLE_MAX_S: float = 1.5
const BACK_AT_REST_M: float = 0.01

var _rig: CharacterRig


func setup() -> void:
	_rig = _make(ID, WEAPON)
	if is_headless():
		return
	_demo()


func run_checks() -> void:
	await get_tree().process_frame
	check(_rig.weight != null, "the nail gun has a weight")
	if _rig.weight == null:
		return
	_rest()
	_check_droop()
	_check_accelerate_and_stop()
	_rest()
	_check_turn()
	_rest()
	_check_recoil()
	_rest()
	await _check_hand()
	_check_rifle()


func _make(id: String, weapon: String) -> CharacterRig:
	var rig := CharacterRig.new()
	rig.name = "Rig" + id
	add_child(rig)
	rig.build(id, weapon, CharacterRig._vec(Data.floats(MODELS, "default_mount_m")))
	rig.set_process(false)
	return rig


## Steps the rig `seconds`, moving it at `velocity` (rig space) and turning it `yaw` rad/s; `peak` is
## called each frame with the weapon's offset and euler.
func _run(rig: CharacterRig, seconds: float, velocity: Vector3, yaw: float, peak: Callable = Callable()) -> void:
	for _i: int in int(round(seconds / STEP_S)):
		rig.global_position += rig.global_basis * velocity * STEP_S
		rig.rotate_y(yaw * STEP_S)
		rig._update_pose(STEP_S)
		if peak.is_valid():
			peak.call(rig.weight.offset(), rig.weight.euler())


func _rest() -> void:
	_run(_rig, SETTLE_S, Vector3.ZERO, 0.0)


func _check_droop() -> void:
	var off: Vector3 = _rig.weight.offset()
	var pitch: float = rad_to_deg(_rig.weight.euler().x)
	check(off.y <= -DROOP_MIN_M and pitch <= -DROOP_PITCH_MIN_DEG,
		"at rest the gun droops (%.3f m low, nose %.1f deg down)" % [-off.y, -pitch])


func _check_accelerate_and_stop() -> void:
	var rest_z: float = _rig.weight.offset().z
	var most_back: Array[float] = [rest_z]
	var track_back := func(off: Vector3, _e: Vector3) -> void: most_back[0] = maxf(most_back[0], off.z)
	_run(_rig, 0.5, Vector3(0.0, 0.0, -WALK_MPS), 0.0, track_back)
	check(most_back[0] - rest_z >= TRAIL_MIN_M, "speeding up pushes the gun back toward her (%.3f m)" % (most_back[0] - rest_z))
	_run(_rig, 1.5, Vector3(0.0, 0.0, -WALK_MPS), 0.0)
	var steady_z: float = _rig.weight.offset().z
	var most_fwd: Array[float] = [steady_z]
	var track_fwd := func(off: Vector3, _e: Vector3) -> void: most_fwd[0] = minf(most_fwd[0], off.z)
	_run(_rig, 0.6, Vector3.ZERO, 0.0, track_fwd)
	check(steady_z - most_fwd[0] >= SURGE_MIN_M, "stopping surges it forward past where it hung (%.3f m: follow-through)" % (steady_z - most_fwd[0]))
	_run(_rig, SETTLE_S, Vector3.ZERO, 0.0)
	check(absf(_rig.weight.offset().z - rest_z) <= BACK_AT_REST_M, "and it settles back to its rest hang")


func _check_turn() -> void:
	var rest_yaw: float = _rig.weight.euler().y
	var worst: Array[float] = [0.0]
	var track := func(_o: Vector3, e: Vector3) -> void: worst[0] = minf(worst[0], e.y - rest_yaw)
	_run(_rig, TURN_S, Vector3.ZERO, TURN_RATE, track)
	check(rad_to_deg(-worst[0]) >= YAW_LAG_MIN_DEG, "turning left pulls the nose behind the aim (%.1f deg)" % rad_to_deg(-worst[0]))
	var over: Array[float] = [0.0]
	var track_on := func(_o: Vector3, e: Vector3) -> void: over[0] = maxf(over[0], e.y - rest_yaw)
	_run(_rig, 0.6, Vector3.ZERO, 0.0, track_on)
	check(rad_to_deg(over[0]) >= SWING_ON_MIN_DEG, "it swings on past the aim when the turn stops (%.1f deg)" % rad_to_deg(over[0]))


func _check_recoil() -> void:
	var rest: Vector3 = _rig.weight.offset()
	var rest_pitch: float = _rig.weight.euler().x
	var peak: Array[float] = [0.0, 0.0]
	var series: Array[float] = []
	var track := func(off: Vector3, e: Vector3) -> void:
		peak[0] = maxf(peak[0], off.z - rest.z)
		peak[1] = maxf(peak[1], e.x - rest_pitch)
		series.append(off.z - rest.z)
	_rig.play_fire()
	_run(_rig, 2.0, Vector3.ZERO, 0.0, track)
	check(peak[0] >= RECOIL_BACK_MIN_M and rad_to_deg(peak[1]) >= RECOIL_PITCH_MIN_DEG,
		"a shot kicks the gun back %.3f m and up %.1f deg" % [peak[0], rad_to_deg(peak[1])])
	var settled_at: float = 0.0
	for i: int in series.size():
		if absf(series[i]) > peak[0] * SETTLED_FRAC:
			settled_at = (i + 1) * STEP_S
	check(settled_at >= SETTLE_MIN_S and settled_at <= SETTLE_MAX_S,
		"the recoil settles slowly (%.2f s, between %.2f and %.2f)" % [settled_at, SETTLE_MIN_S, SETTLE_MAX_S])


func _check_hand() -> void:
	# The skeleton poses her arms after the rig's own frame, so this one runs on real frames.
	_rig.set_process(true)
	var worst: float = 0.0
	_rig.play_fire()
	for i: int in HAND_FRAMES:
		var moving: bool = i < HAND_MOVE_FRAMES
		_rig.global_position += _rig.global_basis * Vector3(0.0, 0.0, -WALK_MPS if moving else 0.0) * STEP_S
		_rig.rotate_y((TURN_RATE if moving else 0.0) * STEP_S)
		await get_tree().process_frame
		if i > HAND_SKIP_FRAMES:
			worst = maxf(worst, _rig.hand_position("R").distance_to(_rig.right_hand_target()))
	_rig.set_process(false)
	check(worst <= HAND_TOLERANCE_M, "her right hand stays on the grip through the lag and the kick (worst %.3f m)" % worst)


func _check_rifle() -> void:
	var rifle: CharacterRig = _make(RIFLE_ID, RIFLE)
	rifle._update_pose(STEP_S)
	check(rifle.weight == null, "a weapon without a weight section (WARDEN-7's rifle) stays weightless")
	rifle.play_fire()
	check(rifle._kick_left > 0.0, "and keeps its quick kick")


func _demo() -> void:
	var timer := Timer.new()
	timer.wait_time = 1.2
	timer.autostart = true
	add_child(timer)
	timer.timeout.connect(func() -> void: _rig.play_fire())
