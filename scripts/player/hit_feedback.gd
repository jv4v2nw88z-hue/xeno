class_name HitFeedback
extends Node
## What a hit feels like. When the player is hurt (Events.player_damaged): a short hit-stop (the
## game runs at hit_stop_time_scale for hit_stop_s of real time) and a camera shake whose strength
## grows with the damage. An EMP and an overheat shake the camera too. The shake itself is the
## camera's (Agent 1): this only emits Events.camera_shake_requested(strength 0..1, seconds), and
## the camera scales it by the player's shake setting (pause menu, user://settings.json).
## The damage-direction indicator is drawn by the PlayerHud.
## Tuning: data/feedback.json (hit_stop_*, hit_shake_*, emp_shake_*, overheat_shake_*).

const DATA_FILE: String = "feedback"
const NORMAL_TIME_SCALE: float = 1.0

var hit_stop_s: float
var hit_stop_time_scale: float
## Hit-stops started (tests).
var hit_stops: int = 0

## Real seconds left on the hit-stop under way.
var _stop_left: float = 0.0
var _player: Player


func _ready() -> void:
	_player = get_parent() as Player
	hit_stop_s = Data.num(DATA_FILE, "hit_stop_s")
	hit_stop_time_scale = Data.num(DATA_FILE, "hit_stop_time_scale")
	Events.player_damaged.connect(_on_player_damaged)
	Events.emp_fired.connect(_on_emp_fired)
	# Counts real time, so it ends on time while the game itself is slowed.
	process_mode = Node.PROCESS_MODE_ALWAYS


## Connects to the player's heat once the player has made it (Player._ready).
func watch_heat(heat: ScannerHeat) -> void:
	if heat != null:
		heat.overheated.connect(_on_overheated)


func is_stopping() -> bool:
	return _stop_left > 0.0


## Slows the game for hit_stop_s of real time. A second hit during one restarts it.
func hit_stop() -> void:
	if hit_stop_s <= 0.0:
		return
	hit_stops += 1
	_stop_left = hit_stop_s
	Engine.time_scale = hit_stop_time_scale


## Shake strength for a hit of `amount`: from hit_shake_min at no damage to hit_shake_max at
## hit_shake_full_damage and above.
func shake_for_damage(amount: float) -> float:
	var full: float = Data.num(DATA_FILE, "hit_shake_full_damage")
	var weight: float = clampf(amount / full, 0.0, 1.0) if full > 0.0 else 1.0
	return lerpf(Data.num(DATA_FILE, "hit_shake_min"), Data.num(DATA_FILE, "hit_shake_max"), weight)


func _process(delta: float) -> void:
	if _stop_left <= 0.0:
		return
	# delta is scaled by Engine.time_scale; undo that to count real time.
	_stop_left -= delta / maxf(Engine.time_scale, hit_stop_time_scale)
	if _stop_left <= 0.0:
		_stop_left = 0.0
		Engine.time_scale = NORMAL_TIME_SCALE


func _exit_tree() -> void:
	# Never leave the game slowed down after the player is gone.
	if _stop_left > 0.0:
		_stop_left = 0.0
		Engine.time_scale = NORMAL_TIME_SCALE


func _on_player_damaged(amount: float, _health: float, _source: Vector3) -> void:
	hit_stop()
	Events.camera_shake_requested.emit(shake_for_damage(amount), Data.num(DATA_FILE, "hit_shake_s"))


func _on_emp_fired(_origin: Vector3, _radius: float, _killed: int) -> void:
	Events.camera_shake_requested.emit(Data.num(DATA_FILE, "emp_shake_strength"), Data.num(DATA_FILE, "emp_shake_s"))


func _on_overheated() -> void:
	Events.camera_shake_requested.emit(Data.num(DATA_FILE, "overheat_shake_strength"), Data.num(DATA_FILE, "overheat_shake_s"))
