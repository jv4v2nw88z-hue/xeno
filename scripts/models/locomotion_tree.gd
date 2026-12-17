class_name LocomotionTree
extends AnimationTree
## The motion of a skinned character whose data gives a locomotion section (WARDEN-7's Mixamo clips,
## docs/mixamo-motion.md), built in code under its model (CharacterRig._build_skinned):
## - idle, or the rifle stance while on a stand (title, hub);
## - walk and run: an 8-way BlendSpace2D each (x: to the character's right, y: forward), synced so
##   every direction steps in time, played at the ground speed over the clip's own measured speed so
##   the planted foot stays put; the gait switches at run_above_mps;
## - one-shots over that: a start or a stop (only the push-off or the last steps: the game starts and
##   stops almost at once), a turn in place when the aim has turned too far from the legs, the dodge;
##   a hit on the upper body only;
## - an act layer that takes over for a death clip and holds its last frame.
## LowerBody (added before SkinnedPose) holds the legs while the aim turns and leans the spine into
## the acceleration and the turn. SkinnedPose then twists the torso into the rifle hold, keeps the
## head on the aim and reaches the arms to the grips, as before.
## Tuning: data/models.json characters.<id>.skinned.locomotion.

const DATA_FILE: String = "models"
const GAIT_IDLE: String = "idle"
const GAIT_WALK: String = "walk"
const GAIT_RUN: String = "run"
const ACT_LOCO: String = "loco"
const ACT_CLIP: String = "act"
## Blend space points, clockwise from forward: suffix -> (right, forward).
const DIRECTIONS: Dictionary = {
	"f": Vector2(0.0, 1.0), "fr": Vector2(0.70710678, 0.70710678), "r": Vector2(1.0, 0.0),
	"br": Vector2(0.70710678, -0.70710678), "b": Vector2(0.0, -1.0), "bl": Vector2(-0.70710678, -0.70710678),
	"l": Vector2(-1.0, 0.0), "fl": Vector2(-0.70710678, 0.70710678),
}
const P_GAIT: String = "parameters/gait/transition_request"
const P_GAIT_NOW: String = "parameters/gait/current_state"
const P_WALK: String = "parameters/walk/blend_position"
const P_RUN: String = "parameters/run/blend_position"
const P_WALK_RATE: String = "parameters/walk_rate/scale"
const P_RUN_RATE: String = "parameters/run_rate/scale"
const P_MOVE: String = "parameters/move/request"
const P_MOVE_ACTIVE: String = "parameters/move/active"
const P_MOVE_RATE: String = "parameters/move_rate/scale"
const P_HIT: String = "parameters/hit/request"
const P_HIT_ACTIVE: String = "parameters/hit/active"
const P_HIT_RATE: String = "parameters/hit_rate/scale"
const P_ACT: String = "parameters/act/transition_request"
const P_ACT_NOW: String = "parameters/act/current_state"
const P_ACT_RATE: String = "parameters/act_rate/scale"
const MOVE_START: String = "start"
const MOVE_STOP: String = "stop"
const MOVE_TURN: String = "turn"
const MOVE_DODGE: String = "dodge"

var rig: CharacterRig
var lower: LowerBody
var library_name: String = ""
## The gait asked for last (GAIT_*), what the move one-shot plays now (MOVE_*, empty when none) and
## the act clip (a death), all for tests.
var gait: String = GAIT_IDLE
var move_kind: String = ""
var act_clip: String = ""
## The clip each layer plays now (library/clip), for tests.
var idle_clip: String = ""
var move_clip: String = ""
var hit_clip: String = ""
## Seconds left of the act clip (a death).
var act_left: float = 0.0
## The full-body clip from outside the locomotion set (an emote, play_clip) playing now; "" for none.
var outside_clip: String = ""

var _key: String = ""
var _idle: AnimationNodeAnimation
var _move: AnimationNodeAnimation
var _hit: AnimationNodeAnimation
var _act: AnimationNodeAnimation
var _move_left: float = 0.0
var _turn_left: float = 0.0
var _turn_total: float = 0.0
var _last_yaw: float = 0.0
var _has_yaw: bool = false
var _last_forward: float = 0.0
var _last_side: float = 0.0
var _moving_dir: Vector2 = Vector2.ZERO
var _was_moving: bool = false
var _was_run: bool = false
var _yaw_rate: float = 0.0
var _move_shot: AnimationNodeOneShot
var _pitch: float = 0.0
var _roll: float = 0.0


## Builds the tree and the LowerBody modifier for `rig_` (its model `body` holds `skeleton`).
## Returns false if the clip library is missing.
func setup(rig_: CharacterRig, body: Node3D, skeleton: Skeleton3D) -> bool:
	rig = rig_
	_key = rig._skin_key("locomotion.")
	var library := load(_text("library")) as AnimationLibrary
	if library == null:
		push_error("LocomotionTree: %s has no clip library %s" % [rig.character_id, _text("library")])
		return false
	library_name = _text("library_name")
	add_animation_library(StringName(library_name), library)
	name = "Locomotion"
	body.add_child(self)
	root_node = NodePath("..")
	tree_root = _build_tree()
	lower = LowerBody.new()
	lower.name = "LowerBody"
	lower.setup(skeleton, _text("hips_bone"), _text("spine_bone"), _text("neck_bone"))
	skeleton.add_child(lower)
	set(P_WALK_RATE, 1.0)
	set(P_RUN_RATE, 1.0)
	set(P_MOVE_RATE, 1.0)
	set(P_HIT_RATE, 1.0)
	set(P_ACT_RATE, 1.0)
	# A transition has no current input until it is asked for one (it would play nothing).
	set(P_GAIT, GAIT_IDLE)
	set(P_ACT, ACT_LOCO)
	set_idle_clip()
	# CharacterRig advances the tree itself each frame (drive), so the pose is the frame's own.
	callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	active = true
	return true


## The full name (library/clip) of clip `clip` in the library.
func clip(clip_: String) -> String:
	return library_name + "/" + clip_


func _build_tree() -> AnimationNodeBlendTree:
	var bt := AnimationNodeBlendTree.new()
	_idle = AnimationNodeAnimation.new()
	bt.add_node(&"idle", _idle)
	for g: String in [GAIT_WALK, GAIT_RUN]:
		var space := AnimationNodeBlendSpace2D.new()
		space.sync = true
		for suffix: String in DIRECTIONS:
			var node := AnimationNodeAnimation.new()
			node.animation = StringName(clip(g + "_" + suffix))
			space.add_blend_point(node, DIRECTIONS[suffix], -1, StringName(suffix))
		bt.add_node(StringName(g), space)
		bt.add_node(StringName(g + "_rate"), AnimationNodeTimeScale.new())
		bt.connect_node(StringName(g + "_rate"), 0, StringName(g))
	var gait_node := AnimationNodeTransition.new()
	gait_node.xfade_time = _num("blend_s")
	for i: int in 3:
		gait_node.add_input([GAIT_IDLE, GAIT_WALK, GAIT_RUN][i])
		gait_node.set_input_reset(i, false)
	bt.add_node(&"gait", gait_node)
	bt.connect_node(&"gait", 0, &"idle")
	bt.connect_node(&"gait", 1, &"walk_rate")
	bt.connect_node(&"gait", 2, &"run_rate")
	# Start, stop, turn and dodge share one one-shot (only one plays at a time).
	_move_shot = AnimationNodeOneShot.new()
	_move_shot.fadeout_time = _num("move_fade_out_s")
	bt.add_node(&"move", _move_shot)
	_move = AnimationNodeAnimation.new()
	bt.add_node(&"move_clip", _move)
	bt.add_node(&"move_rate", AnimationNodeTimeScale.new())
	bt.connect_node(&"move_rate", 0, &"move_clip")
	bt.connect_node(&"move", 0, &"gait")
	bt.connect_node(&"move", 1, &"move_rate")
	# The hit plays on the upper body only.
	var hit_shot := AnimationNodeOneShot.new()
	hit_shot.fadein_time = _num("hit_fade_in_s")
	hit_shot.fadeout_time = _num("hit_fade_out_s")
	hit_shot.filter_enabled = true
	for path: NodePath in _upper_paths():
		hit_shot.set_filter_path(path, true)
	bt.add_node(&"hit", hit_shot)
	_hit = AnimationNodeAnimation.new()
	bt.add_node(&"hit_clip", _hit)
	bt.add_node(&"hit_rate", AnimationNodeTimeScale.new())
	bt.connect_node(&"hit_rate", 0, &"hit_clip")
	bt.connect_node(&"hit", 0, &"move")
	bt.connect_node(&"hit", 1, &"hit_rate")
	var act_node := AnimationNodeTransition.new()
	act_node.xfade_time = _num("act_blend_s")
	act_node.allow_transition_to_self = true
	act_node.add_input(ACT_LOCO)
	act_node.add_input(ACT_CLIP)
	act_node.set_input_reset(0, false)
	act_node.set_input_reset(1, true)
	bt.add_node(&"act", act_node)
	_act = AnimationNodeAnimation.new()
	bt.add_node(&"act_clip", _act)
	bt.add_node(&"act_rate", AnimationNodeTimeScale.new())
	bt.connect_node(&"act_rate", 0, &"act_clip")
	bt.connect_node(&"act", 0, &"hit")
	bt.connect_node(&"act", 1, &"act_rate")
	bt.connect_node(&"output", 0, &"act")
	return bt


## The tracks of the hit's upper body: the upper_root bone and everything under it.
func _upper_paths() -> Array[NodePath]:
	var paths: Array[NodePath] = []
	var sk: Skeleton3D = rig.skeleton
	var root_bone: int = sk.find_bone(_text("upper_root"))
	var prefix: String = String(get_node(root_node).get_path_to(sk)) + ":"
	for i: int in sk.get_bone_count():
		var b: int = i
		while b >= 0 and b != root_bone:
			b = sk.get_bone_parent(b)
		if b == root_bone and root_bone >= 0:
			paths.append(NodePath(prefix + sk.get_bone_name(i)))
	return paths


## The idle clip: the stand clip while on a stand (CharacterRig.stand_clip where the library has
## it, else the locomotion stance), the idle otherwise.
func set_idle_clip() -> void:
	var name_: String = clip(_text("idle"))
	if rig.on_stand:
		name_ = rig.stand_clip if has_animation(StringName(rig.stand_clip)) else clip(_text("stand"))
	idle_clip = name_
	_idle.animation = StringName(name_)
	# SkinnedPose's torso twist into the rifle hold: the stance turns the torso less than the rifle
	# pack's clips do, so it gets its own.
	rig.pose.twist = deg_to_rad(_num("stand_twist_deg" if rig.on_stand else "torso_twist_deg"))


## Each frame (CharacterRig._animate): picks the gait and the blend from the rig's smoothed ground
## speed, plays starts, stops and turns, holds the legs and leans.
func drive(delta: float) -> void:
	if delta <= 0.0:
		advance(0.0)
		return
	if rig.dead:
		act_left = maxf(act_left - delta, 0.0)
		lower.yaw = _decay(lower.yaw, _num("yaw_decay_moving"), delta)
		lower.lean_pitch = _decay(lower.lean_pitch, _num("lean_smoothing"), delta)
		lower.lean_roll = _decay(lower.lean_roll, _num("lean_smoothing"), delta)
		advance(delta)
		return
	if not outside_clip.is_empty():
		# A full-body clip from outside (an emote) owns the body: the legs and lean settle.
		lower.yaw = _decay(lower.yaw, _num("yaw_decay_moving"), delta)
		lower.lean_pitch = _decay(lower.lean_pitch, _num("lean_smoothing"), delta)
		lower.lean_roll = _decay(lower.lean_roll, _num("lean_smoothing"), delta)
		lower.head_lift = _decay(lower.head_lift, _num("lean_smoothing"), delta)
		advance(delta)
		return
	set_idle_clip()
	var speed: float = rig.move_speed
	var moving: bool = speed >= _num("walk_above_mps")
	var dir := Vector2(rig._side_speed, rig._forward_speed)
	dir = dir / speed if speed > 0.0 else Vector2.ZERO
	if dir.length() > 1.0:
		dir = dir.normalized()
	var run: bool = speed >= _num("run_above_mps")
	var want: String = GAIT_IDLE if not moving else (GAIT_RUN if run else GAIT_WALK)
	if want != gait:
		gait = want
		set(P_GAIT, gait)
	if moving:
		var unit: Vector2 = dir.normalized() if dir.length_squared() > 0.0 else Vector2(0.0, 1.0)
		set(P_WALK, unit)
		set(P_RUN, unit)
		set(P_WALK_RATE, _rate(speed, GAIT_WALK, unit))
		set(P_RUN_RATE, _rate(speed, GAIT_RUN, unit))
		_moving_dir = unit
	_move_left = maxf(_move_left - delta, 0.0)
	_turn_left = maxf(_turn_left - delta, 0.0)
	if _move_left <= 0.0:
		move_kind = ""
	# Starts and stops: only straight ahead or straight back (the clips go no other way).
	if moving and not _was_moving and not rig.on_stand:
		var start: String = _pick("start", _moving_dir, rig.raw_speed >= _num("run_above_mps"))
		if not start.is_empty():
			_fire(MOVE_START, start, _num("start_s"))
	elif not moving and _was_moving and not rig.on_stand:
		var stop: String = _pick("stop", _moving_dir, _was_run)
		if not stop.is_empty():
			_fire(MOVE_STOP, stop, _num("stop_s"))
	_was_moving = moving
	if moving:
		_was_run = run
	_hold_legs(delta, moving)
	_lean(delta, speed, moving)
	advance(delta)


## The clip's rate: the ground speed over the clip's own speed (data walk_mps / run_mps, per
## direction, blended between the two nearest), within rate_min..rate_max.
func _rate(speed: float, g: String, unit: Vector2) -> float:
	var table: Dictionary = Data.section(DATA_FILE, _key + g + "_mps")
	var angle: float = fposmod(atan2(unit.x, unit.y), TAU)
	var step: float = TAU / 8.0
	var order: PackedStringArray = ["f", "fr", "r", "br", "b", "bl", "l", "fl"]
	var i: int = int(floor(angle / step)) % 8
	var t: float = (angle - i * step) / step
	var mps: float = lerpf(float(table[order[i]]), float(table[order[(i + 1) % 8]]), t)
	return clampf(speed / maxf(mps, 0.01), _num("rate_min"), _num("rate_max"))


## The start or stop clip for `dir` (forward or back within back_dot), the run one when `run`;
## empty when the move is sideways or the clip is missing.
func _pick(kind: String, dir: Vector2, run: bool) -> String:
	var forward: float = dir.y
	var which: String = ""
	if forward <= -_num("straight_dot"):
		which = "back"
	elif forward >= _num("straight_dot"):
		which = GAIT_RUN if run else GAIT_WALK
	if which.is_empty() or not Data.has_value(DATA_FILE, _key + kind + "." + which):
		return ""
	var name_: String = clip(Data.text(DATA_FILE, _key + kind + "." + which))
	return name_ if has_animation(StringName(name_)) else ""


## Plays `clip_` on the move one-shot over `seconds` (sped up or slowed to fit), blending in over
## move_fade_in_s (a turn cuts straight in: its first frame has the legs where they stood).
func _fire(kind: String, clip_: String, seconds: float) -> void:
	var length: float = get_animation(StringName(clip_)).length
	_move_shot.fadein_time = 0.0 if kind == MOVE_TURN else _num("move_fade_in_s")
	_move.animation = StringName(clip_)
	set(P_MOVE_RATE, length / maxf(seconds, 0.01))
	set(P_MOVE, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
	move_kind = kind
	move_clip = clip_
	_move_left = seconds


## The legs stay put while the aim turns on the spot; past turn_above_deg a turn clip steps them
## round (the clip starts with the legs a quarter turn off and ends facing the aim). Moving: the
## legs catch up with the aim fast.
func _hold_legs(delta: float, moving: bool) -> void:
	var yaw: float = rig.global_rotation.y
	var turned: float = wrapf(yaw - _last_yaw, -PI, PI) if _has_yaw else 0.0
	_last_yaw = yaw
	_has_yaw = true
	_yaw_rate = turned / delta
	if moving or rig.on_stand or move_kind == MOVE_DODGE:
		lower.yaw = _decay(lower.yaw, _num("yaw_decay_moving"), delta)
		return
	lower.yaw = clampf(lower.yaw - turned, -deg_to_rad(_num("yaw_max_deg")), deg_to_rad(_num("yaw_max_deg")))
	if move_kind == MOVE_TURN:
		# The clip turns the legs; what is left of the gap closes as it plays.
		lower.yaw = _decay(lower.yaw, 1.0 / maxf(_turn_total, 0.01) * _num("turn_settle"), delta)
		return
	var limit: float = deg_to_rad(_num("turn_above_deg"))
	if absf(lower.yaw) < limit:
		lower.yaw = _decay(lower.yaw, _num("yaw_decay_idle"), delta)
		return
	# yaw < 0: the aim went left of the legs, so the legs turn left (the turn_l clip starts with them
	# a quarter turn to the right).
	var left: bool = lower.yaw < 0.0
	var name_: String = clip(_text("turn_l" if left else "turn_r"))
	if not has_animation(StringName(name_)):
		return
	var clip_turn: float = deg_to_rad(_num("turn_deg"))
	lower.yaw += clip_turn if left else -clip_turn
	_turn_total = _num("turn_s")
	_fire(MOVE_TURN, name_, _turn_total)


## The spine tips into the acceleration (forward and to the side) and into the turn while moving.
func _lean(delta: float, speed: float, moving: bool) -> void:
	var forward: float = rig._forward_speed
	var side: float = rig._side_speed
	var accel_f: float = (forward - _last_forward) / delta
	var accel_s: float = (side - _last_side) / delta
	_last_forward = forward
	_last_side = side
	var turn_rate: float = 0.0
	if moving:
		turn_rate = rad_to_deg(-_yaw_rate) * clampf(speed / _num("lean_turn_full_mps"), 0.0, 1.0)
	var max_: float = deg_to_rad(_num("lean_max_deg"))
	var pitch: float = clampf(deg_to_rad(accel_f * _num("lean_forward_deg_per_mps2")), -max_, max_)
	var roll: float = clampf(deg_to_rad(accel_s * _num("lean_side_deg_per_mps2") + turn_rate * _num("lean_turn_deg_per_deg_s")), -max_, max_)
	var k: float = 1.0 - exp(-_num("lean_smoothing") * delta)
	_pitch = lerpf(_pitch, pitch, k)
	_roll = lerpf(_roll, roll, k)
	lower.lean_pitch = _pitch
	lower.lean_roll = _roll
	# The head lift for the gait (the run clips drop the head onto the stock).
	var lift: float = deg_to_rad(float(Data.section(DATA_FILE, _key + "head_lift_deg").get(gait, 0.0)))
	lower.head_lift = lerpf(lower.head_lift, lift, k)


## Plays the dodge clip over dodge_s plus dodge_recover_s.
func play_dodge(dodge_s: float) -> void:
	var name_: String = clip(_text("dodge"))
	if rig.dead or not has_animation(StringName(name_)):
		return
	_fire(MOVE_DODGE, name_, dodge_s + _num("dodge_recover_s"))


## A full-body clip from outside the locomotion set (an emote EmotePlayer added to one of this
## tree's libraries): plays `clip_` in the act slot, blending in over act_blend_s, until
## stop_clip(). It loops if the clip does. False (and nothing plays) when dead or there is no such clip.
func play_clip(clip_: StringName) -> bool:
	if rig.dead or not has_animation(clip_):
		return false
	_act.animation = clip_
	set(P_MOVE, AnimationNodeOneShot.ONE_SHOT_REQUEST_ABORT)
	set(P_HIT, AnimationNodeOneShot.ONE_SHOT_REQUEST_ABORT)
	set(P_ACT_RATE, 1.0)
	set(P_ACT, ACT_CLIP)
	outside_clip = String(clip_)
	return true


## Ends the clip play_clip() started; the locomotion blends back in over act_blend_s.
func stop_clip() -> void:
	if outside_clip.is_empty():
		return
	outside_clip = ""
	if not rig.dead:
		set(P_ACT, ACT_LOCO)


## A hit on the upper body: the hit clip for the gait, at most hit_max_s long. False when dead.
func play_hit() -> bool:
	if rig.dead:
		return false
	var name_: String = clip(Data.text(DATA_FILE, _key + "hit." + gait))
	if not has_animation(StringName(name_)):
		return false
	var length: float = get_animation(StringName(name_)).length
	_hit.animation = StringName(name_)
	set(P_HIT_RATE, maxf(1.0, length / maxf(_num("hit_max_s"), 0.01)))
	set(P_HIT, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
	hit_clip = name_
	return true


## A death: the moving death while walking or running, else one of the deaths at random. The clip
## plays once and holds its last frame.
func play_death() -> void:
	var name_: String = ""
	if rig.move_speed >= _num("walk_above_mps"):
		name_ = clip(_text("death_moving"))
	else:
		var deaths: PackedStringArray = Data.texts(DATA_FILE, _key + "deaths")
		name_ = clip(deaths[randi() % deaths.size()])
	if not has_animation(StringName(name_)):
		return
	outside_clip = ""
	_act.animation = StringName(name_)
	set(P_MOVE, AnimationNodeOneShot.ONE_SHOT_REQUEST_ABORT)
	set(P_HIT, AnimationNodeOneShot.ONE_SHOT_REQUEST_ABORT)
	set(P_ACT, ACT_CLIP)
	act_clip = name_
	act_left = get_animation(StringName(name_)).length


func _decay(value: float, rate: float, delta: float) -> float:
	return value * exp(-rate * delta)


func _num(path: String) -> float:
	return Data.num(DATA_FILE, _key + path)


func _text(path: String) -> String:
	return Data.text(DATA_FILE, _key + path)
