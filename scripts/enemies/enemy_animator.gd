class_name EnemyAnimator
extends Node
## Plays an enemy model's animations (idle, move, attack, death; assets/models/enemies/) from the
## enemy's state, so the lidar shell (PulseTag through ModelShell) catches it mid-stride, mid-swing
## or frozen. Add as a child of the Enemy, beside its Model. Visuals only: it never changes the
## enemy's movement, timing or hitbox.
##  - WINDUP, LUNGING, CHARGING: attack, restarted at the start of every attack;
##  - FROZEN (a Stalker in a pulse): the pose holds still;
##  - DISGUISED (a Mimic): idle (its idle is the folded-up locker);
##  - otherwise move while it walks faster than animator.move_threshold_mps, at a speed that follows
##    its ground speed, else idle.
## Death is EnemyCorpse's (Enemy._burst), because the enemy itself is freed at once.
## Tuning: data/enemy_models.json "animator".

const DATA_FILE: String = "enemy_models"
const IDLE: StringName = &"idle"
const MOVE: StringName = &"move"
const ATTACK: StringName = &"attack"
const DEATH: StringName = &"death"
const ATTACK_STATES: Array[Enemy.State] = [Enemy.State.WINDUP, Enemy.State.LUNGING, Enemy.State.CHARGING]

@export var model_path: NodePath = ^"../Model"

## The animation playing now, and how many attacks it has started (tests and debug).
var current: StringName = &""
var attacks_played: int = 0

var _enemy: Enemy
var _player: AnimationPlayer
var _was_attacking: bool = false
var _move_threshold: float
var _move_speed_min: float
var _move_speed_max: float
var _blend: float


func _ready() -> void:
	_enemy = get_parent() as Enemy
	_player = find_player(get_node_or_null(model_path) as Node3D)
	_move_threshold = Data.num(DATA_FILE, "animator.move_threshold_mps")
	_move_speed_min = Data.num(DATA_FILE, "animator.move_speed_scale_min")
	_move_speed_max = Data.num(DATA_FILE, "animator.move_speed_scale_max")
	_blend = Data.num(DATA_FILE, "animator.blend_s")
	if _player != null:
		_play(IDLE)


## The AnimationPlayer inside a model scene (null without one).
static func find_player(model: Node3D) -> AnimationPlayer:
	if model == null:
		return null
	return model.find_child("AnimationPlayer", true, false) as AnimationPlayer


func _physics_process(_delta: float) -> void:
	if _player == null or _enemy == null or _enemy.dead:
		return
	var state: Enemy.State = _enemy.state
	var attacking: bool = state in ATTACK_STATES
	if attacking and not _was_attacking:
		attacks_played += 1
		_play(ATTACK, true)
	_was_attacking = attacking
	if attacking:
		_player.speed_scale = 1.0
		return
	if state == Enemy.State.FROZEN:
		_player.speed_scale = 0.0
		return
	var speed: float = Vector2(_enemy.velocity.x, _enemy.velocity.z).length()
	if state != Enemy.State.DISGUISED and speed > _move_threshold:
		_play(MOVE)
		var full: float = maxf(_enemy.move_speed, _move_threshold)
		_player.speed_scale = clampf(speed / full, _move_speed_min, _move_speed_max)
	else:
		_play(IDLE)
		_player.speed_scale = 1.0


func _play(anim: StringName, restart: bool = false) -> void:
	if anim == current and not restart:
		return
	current = anim
	if restart:
		_player.stop()
	_player.play(anim, _blend)
