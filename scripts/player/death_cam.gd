class_name DeathCam
extends Node
## Slow-motion death camera (data/view.json death_cam; docs/references/defender-fab.md, after
## Defender's cinematic deaths). TopDownCamera adds one under itself. When the player dies the game
## runs at time_scale for duration_s of real time, while weight() rises from 0 to 1: the camera
## pushes in to `zoom` times its distance and slides focus_frac of the way towards whatever last
## hurt the player (Events.player_damaged's source, if within killer_max_m). At the end, or on any
## key, button or click, the game runs at full speed again, the framing holds, and it emits
## Events.death_cam_ended (the death screen's dim waits for it). death_cam_enabled off: nothing.
## Counts real time, like HitFeedback's hit-stop, and only ever slows the game further, so a
## hit-stop on the killing blow still plays first.

const DATA_FILE: String = "view"
const GROUP: StringName = &"death_cam"
const NORMAL_TIME_SCALE: float = 1.0
## Hits from closer than this count as "from the player" (no killer to look at).
const MIN_KILLER_DISTANCE_M: float = 0.1

var enabled: bool
var running: bool = false
## True once a death cam has played (or been skipped) for this death.
var finished: bool = false
## Real seconds since the death.
var elapsed: float = 0.0
## Where the player died, and where the killing blow came from (has_killer false: nobody to show).
var death_position: Vector3 = Vector3.ZERO
var killer_position: Vector3 = Vector3.ZERO
var has_killer: bool = false

var _time_scale: float
var _duration: float
var _zoom: float
var _focus_frac: float
var _killer_max: float
var _last_source: Vector3 = Vector3.ZERO
var _has_last_source: bool = false


func _ready() -> void:
	# view.json is the master switch; the player's DEATH CAM setting can turn it off.
	enabled = Data.flag(DATA_FILE, "death_cam_enabled") and Settings.flag(PauseSettings.DEATH_CAM_KEY)
	_time_scale = Data.num(DATA_FILE, "death_cam.time_scale")
	_duration = Data.num(DATA_FILE, "death_cam.duration_s")
	_zoom = Data.num(DATA_FILE, "death_cam.zoom")
	_focus_frac = Data.num(DATA_FILE, "death_cam.focus_frac")
	_killer_max = Data.num(DATA_FILE, "death_cam.killer_max_m")
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group(GROUP)
	Events.player_damaged.connect(_on_player_damaged)
	Events.player_died.connect(_on_player_died)


## Starts the death cam for a death at `at`. Tests call it directly.
func start(at: Vector3) -> void:
	if not enabled or running or finished:
		return
	death_position = at
	has_killer = false
	if _has_last_source:
		var flat := Vector2(_last_source.x - at.x, _last_source.z - at.z)
		if flat.length() > MIN_KILLER_DISTANCE_M and flat.length() <= _killer_max:
			has_killer = true
			killer_position = _last_source
	elapsed = 0.0
	running = true
	_slow()


## Ends the slow motion now, keeping the pushed-in framing.
func skip() -> void:
	if not running:
		return
	elapsed = _duration
	_finish()


## Clears the death cam (a new life or a new run).
func reset() -> void:
	if running:
		Engine.time_scale = NORMAL_TIME_SCALE
	running = false
	finished = false
	elapsed = 0.0
	has_killer = false
	_has_last_source = false


## 0 before a death, rising to 1 over duration_s of real time (smoothstep), then 1.
func weight() -> float:
	if not running and not finished:
		return 0.0
	if _duration <= 0.0:
		return 1.0
	return smoothstep(0.0, 1.0, clampf(elapsed / _duration, 0.0, 1.0))


## Distance multiplier (1 = normal, `zoom` at full weight).
func zoom_mult() -> float:
	return lerpf(1.0, _zoom, weight())


## Ground offset from the dead player towards the killer, at full weight.
func focus_offset() -> Vector3:
	if not has_killer:
		return Vector3.ZERO
	var off: Vector3 = (killer_position - death_position) * _focus_frac
	off.y = 0.0
	return off


func _process(delta: float) -> void:
	if not running:
		return
	# delta is scaled by Engine.time_scale; undo that to count real time.
	elapsed += delta / maxf(Engine.time_scale, minf(_time_scale, NORMAL_TIME_SCALE))
	if elapsed >= _duration:
		_finish()
		return
	_slow()


func _unhandled_input(event: InputEvent) -> void:
	if not running:
		return
	if (event is InputEventKey or event is InputEventJoypadButton or event is InputEventMouseButton) and event.is_pressed():
		skip()


func _exit_tree() -> void:
	# Never leave the game slowed down after the camera is gone.
	if running:
		running = false
		Engine.time_scale = NORMAL_TIME_SCALE


## Slows the game to time_scale, never speeding up a slower hit-stop already running.
func _slow() -> void:
	Engine.time_scale = minf(Engine.time_scale, _time_scale)


func _finish() -> void:
	running = false
	finished = true
	Engine.time_scale = NORMAL_TIME_SCALE
	Events.death_cam_ended.emit()


func _on_player_damaged(_amount: float, _health: float, source_position: Vector3) -> void:
	_last_source = source_position
	_has_last_source = true


func _on_player_died(at: Vector3) -> void:
	start(at)
