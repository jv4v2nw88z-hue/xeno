class_name EnemyAnimator
extends Node
## Plays an enemy model's animations (idle, move, attack, death; assets/models/enemies/) from the
## enemy's state, so the lidar shell (PulseTag through ModelShell) catches it mid-stride, mid-swing
## or frozen. Add as a child of the Enemy, beside its Model. Visuals only: it never changes the
## enemy's movement, timing or hitbox.
##  - WINDUP, LUNGING, CHARGING: attack, restarted at the start of every attack;
##  - FROZEN (a Stalker in a pulse): the pose holds still;
##  - DISGUISED (a Mimic): disguise if the model has it, else idle (the old locker's idle is its
##    folded-up pose);
##  - otherwise move while it walks faster than animator.move_threshold_mps, at a speed that follows
##    its ground speed, else idle.
## Death is EnemyCorpse's (Enemy._burst), because the enemy itself is freed at once.
## Extra clips, played only when the model has them (Brian, Dec 15: make them now; prompts in
## docs/meshy-prompts/), otherwise it falls back to the four above:
##  - flinch: when its health drops and it is not attacking (at most once per flinch_cooldown_s);
##  - a boss's own clip per attack (Boss.attack_started: slam, charge, spit, lash, blink, summon,
##    beam, nova, burrow, erupt, pools) in place of attack, started by the boss's signal so a burrow
##    that ends in an erupt plays both;
##  - wake: when a boss wakes, before it walks.
##  - the vending machine Mimic's (docs/mimic-animation.md): reveal once when it leaves DISGUISED,
##    fold once when it goes back, recover once when RECOVERING starts, search while SEARCHING or
##    INVESTIGATING and standing, turn_left / turn_right while it stands and turns faster than
##    animator.turn_threshold_deg_s. With a disguise prop (data/enemy_models.json
##    models.<type>.disguise_prop, added by the enemy as DisguiseProp), the prop shows in place of
##    the model while it is disguised and no fold or reveal is playing.
## A flinch, wake, reveal, fold or recover plays once through, then idle or move take over again.
## A model can map a state to another of its clips (data/enemy_models.json animator.clip_choice,
## by the model scene's file name): the Meshy Drifter walks with move_original. It can also mix
## clips for a state by weight (animator.clip_mix), picked each time the state's clip starts: the
## Meshy Drifter strikes with attack or attack_original 50/50. `current` keeps the state's own
## name; `last_clip` is the model clip that started last.
## Tuning: data/enemy_models.json "animator".

const DATA_FILE: String = "enemy_models"
const IDLE: StringName = &"idle"
const MOVE: StringName = &"move"
const ATTACK: StringName = &"attack"
const DEATH: StringName = &"death"
const FLINCH: StringName = &"flinch"
const WAKE: StringName = &"wake"
const DISGUISE: StringName = &"disguise"
const REVEAL: StringName = &"reveal"
const FOLD: StringName = &"fold"
const RECOVER: StringName = &"recover"
const SEARCH: StringName = &"search"
const TURN_LEFT: StringName = &"turn_left"
const TURN_RIGHT: StringName = &"turn_right"
const SEARCH_STATES: Array[Enemy.State] = [Enemy.State.SEARCHING, Enemy.State.INVESTIGATING]
## _was_disguised before the first frame: the spawn pose is not a change, so no fold or reveal.
const UNKNOWN: int = -1
const ATTACK_STATES: Array[Enemy.State] = [Enemy.State.WINDUP, Enemy.State.LUNGING, Enemy.State.CHARGING]

@export var model_path: NodePath = ^"../Model"
## The enemy's disguise prop, if it has one (shown in place of the model while disguised).
@export var disguise_prop_path: NodePath = ^"../DisguiseProp"

## The animation playing now, and how many attacks it has started (tests and debug).
var current: StringName = &""
var attacks_played: int = 0
var flinches_played: int = 0
var last_clip: StringName = &""
var reveals_played: int = 0
var folds_played: int = 0
## True while the disguise prop shows in place of the model (tests and debug).
var showing_prop: bool = false

var _enemy: Enemy
var _player: AnimationPlayer
var _was_attacking: bool = false
var _move_threshold: float
var _move_speed_min: float
var _move_speed_max: float
var _blend: float
var _flinch_cooldown: float
## A boss starts its attack clips from its own signal, not from the state.
var _boss: Boss
## Seconds left of a flinch or wake playing through, and of the wait before the next flinch.
var _oneshot_left: float = 0.0
var _flinch_wait: float = 0.0
var _last_health: float = 0.0
## True from a boss's attack_started until it stops attacking.
var _signalled: bool = false
## State clip -> the model's clip that plays for it (animator.clip_choice).
var _choice: Dictionary = {}
## State clip -> {model clip: weight} (animator.clip_mix).
var _mix: Dictionary = {}
var _turn_threshold: float
var _was_disguised: int = UNKNOWN
var _was_recovering: bool = false
var _last_yaw: float = 0.0


func _ready() -> void:
	_enemy = get_parent() as Enemy
	_player = find_player(get_node_or_null(model_path) as Node3D)
	_move_threshold = Data.num(DATA_FILE, "animator.move_threshold_mps")
	_move_speed_min = Data.num(DATA_FILE, "animator.move_speed_scale_min")
	_move_speed_max = Data.num(DATA_FILE, "animator.move_speed_scale_max")
	_blend = Data.num(DATA_FILE, "animator.blend_s")
	_flinch_cooldown = Data.num(DATA_FILE, "animator.flinch_cooldown_s")
	_turn_threshold = deg_to_rad(Data.num(DATA_FILE, "animator.turn_threshold_deg_s"))
	_boss = _enemy as Boss
	if _enemy != null:
		_last_health = _enemy.health
		_last_yaw = _enemy.rotation.y
	if _boss != null:
		_boss.attack_started.connect(_on_attack_started)
		_boss.woke.connect(_on_woke)
	bind_model()


## Finds the model's AnimationPlayer again (after the enemy swapped its model) and starts idle.
func bind_model() -> void:
	var model := get_node_or_null(model_path) as Node3D
	_player = find_player(model)
	_choice = {}
	_mix = {}
	current = &""
	_was_disguised = UNKNOWN
	if model != null and not model.scene_file_path.is_empty():
		var model_name: String = model.scene_file_path.get_file().get_basename()
		if Data.has_value(DATA_FILE, "animator.clip_choice." + model_name):
			_choice = Data.section(DATA_FILE, "animator.clip_choice." + model_name)
		if Data.has_value(DATA_FILE, "animator.clip_mix." + model_name):
			_mix = Data.section(DATA_FILE, "animator.clip_mix." + model_name)
	if _player != null:
		_play(IDLE)


## The model's clip for state clip `anim`: its clip_choice when the model has that clip, else `anim`.
func clip_for(anim: StringName) -> StringName:
	if _choice.has(String(anim)):
		var chosen := StringName(String(_choice[String(anim)]))
		if _player != null and _player.has_animation(chosen):
			return chosen
	return anim


## The clip that starts for state clip `anim` given a roll in [0, 1): a weighted pick from its
## clip_mix (only clips the model has), else clip_for.
func start_clip_for(anim: StringName, roll: float) -> StringName:
	if _mix.has(String(anim)) and _player != null:
		var weights: Dictionary = _mix[String(anim)]
		var total: float = 0.0
		for clip: String in weights:
			if _player.has_animation(clip):
				total += float(weights[clip])
		var left: float = roll * total
		for clip: String in weights:
			if not _player.has_animation(clip):
				continue
			left -= float(weights[clip])
			if left < 0.0:
				return StringName(clip)
	return clip_for(anim)


## The AnimationPlayer inside a model scene (null without one).
static func find_player(model: Node3D) -> AnimationPlayer:
	if model == null:
		return null
	return model.find_child("AnimationPlayer", true, false) as AnimationPlayer


func _physics_process(delta: float) -> void:
	if _player == null or _enemy == null or _enemy.dead:
		return
	_oneshot_left = maxf(_oneshot_left - delta, 0.0)
	_flinch_wait = maxf(_flinch_wait - delta, 0.0)
	var state: Enemy.State = _enemy.state
	var attacking: bool = state in ATTACK_STATES
	# A boss's signal starts its clip (Boss sets WINDUP just before it); a wind-up without one,
	# or any other enemy's, starts the plain attack clip.
	if attacking and not _was_attacking and not _signalled:
		attacks_played += 1
		_play(ATTACK, true)
	_was_attacking = attacking
	if not attacking:
		_signalled = false
	var hurt: bool = _enemy.health < _last_health
	_last_health = _enemy.health
	var yaw_rate: float = absf(angle_difference(_last_yaw, _enemy.rotation.y)) / maxf(delta, 1e-6)
	var turn_sign: float = signf(angle_difference(_last_yaw, _enemy.rotation.y))
	_last_yaw = _enemy.rotation.y
	var disguised: bool = state == Enemy.State.DISGUISED
	if _was_disguised != UNKNOWN and disguised != bool(_was_disguised):
		if disguised and _player.has_animation(FOLD):
			folds_played += 1
			_play_once(FOLD)
		elif not disguised and _player.has_animation(REVEAL):
			reveals_played += 1
			_play_once(REVEAL)
	_was_disguised = int(disguised)
	var recovering: bool = state == Enemy.State.RECOVERING
	if recovering and not _was_recovering and _player.has_animation(RECOVER):
		_play_once(RECOVER)
	_was_recovering = recovering
	_show_disguise(disguised and _oneshot_left <= 0.0)
	if attacking:
		_oneshot_left = 0.0
		_player.speed_scale = 1.0
		return
	if state == Enemy.State.FROZEN:
		_player.speed_scale = 0.0
		return
	if hurt and _flinch_wait <= 0.0 and _player.has_animation(FLINCH):
		flinches_played += 1
		_flinch_wait = _flinch_cooldown
		_play_once(FLINCH)
	if _oneshot_left > 0.0:
		_player.speed_scale = 1.0
		return
	var speed: float = Vector2(_enemy.velocity.x, _enemy.velocity.z).length()
	_player.speed_scale = 1.0
	if disguised:
		_play(DISGUISE if _player.has_animation(DISGUISE) else IDLE)
	elif speed > _move_threshold:
		_play(MOVE)
		var full: float = maxf(_enemy.move_speed, _move_threshold)
		_player.speed_scale = clampf(speed / full, _move_speed_min, _move_speed_max)
	elif yaw_rate > _turn_threshold and _player.has_animation(TURN_LEFT) and _player.has_animation(TURN_RIGHT):
		# Godot's yaw grows to the left (counter-clockwise seen from above).
		_play(TURN_LEFT if turn_sign > 0.0 else TURN_RIGHT)
	elif state in SEARCH_STATES and _player.has_animation(SEARCH):
		_play(SEARCH)
	else:
		_play(IDLE)


## Shows the disguise prop in place of the model (`on`), or the model again. No prop: nothing to do.
func _show_disguise(on: bool) -> void:
	var prop := get_node_or_null(disguise_prop_path) as Node3D
	if prop == null:
		showing_prop = false
		return
	var model := get_node_or_null(model_path) as Node3D
	prop.visible = on
	if model != null:
		model.visible = not on
	showing_prop = on


## The clip a boss plays for attack `attack_name`: its own if the model has one, else attack.
func attack_clip(attack_name: StringName) -> StringName:
	return attack_name if _player != null and _player.has_animation(attack_name) else ATTACK


func _on_attack_started(attack_name: StringName) -> void:
	if _player == null or _enemy.dead:
		return
	attacks_played += 1
	_signalled = true
	_oneshot_left = 0.0
	_player.speed_scale = 1.0
	_play(attack_clip(attack_name), true)


func _on_woke() -> void:
	if _player != null and _player.has_animation(WAKE):
		_play_once(WAKE)


## Plays `anim` once through from the start; idle or move take over when it ends.
func _play_once(anim: StringName) -> void:
	_player.speed_scale = 1.0
	_play(anim, true)
	_oneshot_left = _player.get_animation(last_clip).length


func _play(anim: StringName, restart: bool = false) -> void:
	if anim == current and not restart:
		return
	current = anim
	if restart:
		_player.stop()
	last_clip = start_clip_for(anim, randf())
	_player.play(last_clip, _blend)
