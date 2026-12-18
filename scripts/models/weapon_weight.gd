class_name WeaponWeight
extends RefCounted
## How heavy a held weapon feels (Ines's nail gun): the weapon rides on springs instead of snapping to
## the hand. Each channel is a damped spring (x'' = -k (x - target) - c x'), so the gun
## - droops: its nose sits a little low and the whole gun a little below the grip line (the target);
## - lags: speeding up pushes it back toward her, stopping surges it forward, and it swings past
##   (follow-through) before it settles; the arms reach the grips every frame, so they carry the lag;
## - trails the aim: turning pulls its nose behind the turn and rolls it, and it swings on past when the
##   turn stops;
## - kicks and settles slowly: a shot is an impulse on a soft spring, so the gun comes back over most
##   of a second instead of a tenth.
## Rig space: -Z is forward, +Y up. Offsets are the weapon's, added to the rig's own kick.
## Tuning: data/models.json weapons.<id>.weight (a weapon without it feels weightless, as before).

const CHANNELS: int = 2
const CH_MOVE: int = 0
const CH_RECOIL: int = 1

## Offset of the weapon from its rest place (m) and its turn (radians about X pitch, Y yaw, Z roll),
## per channel, with their speeds.
var pos: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var pos_v: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var rot: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var rot_v: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
## Smoothed rig-space velocity, acceleration and yaw rate the springs are driven by.
var accel: Vector3 = Vector3.ZERO
var yaw_rate: float = 0.0

var _c: Dictionary = {}
var _velocity: Vector3 = Vector3.ZERO
var _has_velocity: bool = false


## `cfg`: the weapon's weight section (see the data file's _doc for each key).
func _init(cfg: Dictionary) -> void:
	_c = cfg


## The weapon's offset from the grip line (rig space) and its turn (pitch, yaw, roll radians).
func offset() -> Vector3:
	return pos[CH_MOVE] + pos[CH_RECOIL]


func euler() -> Vector3:
	return rot[CH_MOVE] + rot[CH_RECOIL]


## A shot: an impulse back and a pitch up on the recoil spring, capped so a long burst stays inside
## recoil_max_m and recoil_max_deg.
func fire() -> void:
	pos_v[CH_RECOIL].z += float(_c["recoil_back_mps"])
	rot_v[CH_RECOIL].x += deg_to_rad(float(_c["recoil_pitch_deg_s"]))
	pos_v[CH_RECOIL].y += float(_c["recoil_lift_mps"])
	rot_v[CH_RECOIL].z += deg_to_rad(float(_c["recoil_roll_deg_s"])) * (1.0 if randf() < 0.5 else -1.0)


## Clears the motion (a new weapon, or the rig put back on a stand).
func reset() -> void:
	for ch: int in CHANNELS:
		pos[ch] = Vector3.ZERO
		pos_v[ch] = Vector3.ZERO
		rot[ch] = Vector3.ZERO
		rot_v[ch] = Vector3.ZERO
	accel = Vector3.ZERO
	yaw_rate = 0.0
	_has_velocity = false


## Advances the springs by `delta`. `velocity`: the rig's velocity in rig space (m/s); `yaw`: its aim's
## turn rate (rad/s, positive turning left, as Godot's Y).
func step(delta: float, velocity: Vector3, yaw: float) -> void:
	if delta <= 0.0:
		return
	if not _has_velocity:
		_velocity = velocity
		_has_velocity = true
	var raw: Vector3 = (velocity - _velocity) / delta
	_velocity = velocity
	var k_s: float = 1.0 - exp(-float(_c["input_smoothing"]) * delta)
	var cap: float = float(_c["accel_max_mps2"])
	accel = accel.lerp(raw.limit_length(cap), k_s)
	yaw_rate = lerpf(yaw_rate, yaw, k_s)
	var yaw_cap: float = deg_to_rad(float(_c["yaw_max_deg"]))
	# What each spring is pulled toward: the droop, plus the inertia of the move and of the turn.
	var move_target := Vector3(0.0, -float(_c["droop_m"]), 0.0) - accel * float(_c["accel_gain_m"])
	var move_rot := Vector3(-deg_to_rad(float(_c["droop_pitch_deg"])), 0.0, 0.0)
	move_rot.x += accel.z * deg_to_rad(float(_c["accel_pitch_deg"]))
	move_rot.y = clampf(-yaw_rate * float(_c["yaw_lag_s"]), -yaw_cap, yaw_cap)
	move_rot.z = clampf(yaw_rate * deg_to_rad(float(_c["turn_roll_deg_per_rad_s"])), -yaw_cap, yaw_cap)
	_spring(CH_MOVE, delta, move_target, move_rot, float(_c["move_hz"]), float(_c["move_zeta"]), float(_c["turn_hz"]), float(_c["turn_zeta"]))
	_spring(CH_RECOIL, delta, Vector3.ZERO, Vector3.ZERO, float(_c["recoil_hz"]), float(_c["recoil_zeta"]), float(_c["recoil_hz"]), float(_c["recoil_zeta"]))
	var max_m: float = float(_c["recoil_max_m"])
	var max_rad: float = deg_to_rad(float(_c["recoil_max_deg"]))
	pos[CH_RECOIL] = pos[CH_RECOIL].limit_length(max_m)
	rot[CH_RECOIL].x = clampf(rot[CH_RECOIL].x, -max_rad, max_rad)
	rot[CH_RECOIL].z = clampf(rot[CH_RECOIL].z, -max_rad, max_rad)


func _spring(ch: int, delta: float, p_target: Vector3, r_target: Vector3, p_hz: float, p_zeta: float, r_hz: float, r_zeta: float) -> void:
	var wp: float = TAU * p_hz
	var wr: float = TAU * r_hz
	# Semi-implicit Euler, in sub-steps so a long frame cannot blow the spring up.
	var steps: int = maxi(int(ceil(delta / float(_c["max_step_s"]))), 1)
	var h: float = delta / steps
	for _i: int in steps:
		pos_v[ch] += (-wp * wp * (pos[ch] - p_target) - 2.0 * p_zeta * wp * pos_v[ch]) * h
		pos[ch] += pos_v[ch] * h
		rot_v[ch] += (-wr * wr * (rot[ch] - r_target) - 2.0 * r_zeta * wr * rot_v[ch]) * h
		rot[ch] += rot_v[ch] * h
