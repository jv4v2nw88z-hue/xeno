extends Node3D
## Bench (not a test: run_tests.ps1 skips it): the real run, Pump halls floor 1, measured in a
## window for 2 minutes. The director's surge is forced after a warm-up so the Swarm pours in, and
## the player pulses on the pulse cooldown and is kept alive (healed every frame) so the run doesn't end.
## Writes user://bench_floor_surge.md: fps (average, 1% low, worst frame), physics ms, draw calls,
## live points and enemies alive, for the whole window and for the surge only.
## Run: godot --path . --resolution 1920x1080 res://scenes/tests/bench_floor_surge.tscn

const RUN_SCENE_PATH: String = "res://scenes/run/run_pump_halls_01.tscn"
const RESULT_PATH: String = "user://bench_floor_surge.md"
const WARMUP_S: float = 10.0
const MEASURE_S: float = 120.0
const PULSE_EVERY_S: float = 1.0
const LOW_PERCENTILE: float = 0.01
const MS_PER_S: float = 1000.0
const SURGE_METHOD: StringName = &"_start_surge"

var _run: RunScene
var _player: Player
var _director: Director
var _cloud: PointCloud
var _clock: float = 0.0
var _pulse_in: float = 0.0
var _all: Dictionary = {}
var _surge: Dictionary = {}
## Frame times live in member arrays: a PackedFloat32Array taken out of a Dictionary is a copy.
var _all_frames := PackedFloat32Array()
var _surge_frames := PackedFloat32Array()
var _surges_seen: int = 0


func _ready() -> void:
	# Vsync off, as in the stress test, so fps shows headroom rather than the monitor's refresh.
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	GameState.scene_changes_enabled = false
	_run = (load(RUN_SCENE_PATH) as PackedScene).instantiate() as RunScene
	add_child(_run)
	_player = _run.get_node(^"Player") as Player
	_director = _run.get_node(^"Director") as Director
	_cloud = _run.get_node(^"PointCloud") as PointCloud
	_all = _new_stats()
	_surge = _new_stats()
	Events.surge_started.connect(func() -> void: _surges_seen += 1)


func _process(delta: float) -> void:
	_clock += delta
	_player.heal(_player.max_health)
	_pulse_in -= delta
	if _pulse_in <= 0.0:
		_pulse_in = PULSE_EVERY_S
		_player.try_pulse()
	if _clock < WARMUP_S:
		return
	if _director.phase != Director.Phase.SURGE and _surges_seen == 0:
		_director.call(SURGE_METHOD)
	_sample(_all, delta)
	_all_frames.append(delta * MS_PER_S)
	if _director.phase == Director.Phase.SURGE:
		_sample(_surge, delta)
		_surge_frames.append(delta * MS_PER_S)
	if _clock >= WARMUP_S + MEASURE_S:
		_report()
		get_tree().quit(0)


func _new_stats() -> Dictionary:
	return {"physics": 0.0, "draws": 0, "draws_max": 0, "points_max": 0, "enemies_max": 0}


func _sample(stats: Dictionary, _delta: float) -> void:
	stats["physics"] = float(stats["physics"]) + Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * MS_PER_S
	var draws: int = int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	stats["draws"] = int(stats["draws"]) + draws
	stats["draws_max"] = maxi(int(stats["draws_max"]), draws)
	stats["points_max"] = maxi(int(stats["points_max"]), _cloud.live_count())
	stats["enemies_max"] = maxi(int(stats["enemies_max"]), _director.alive_count())


func _row(label: String, stats: Dictionary, frames: PackedFloat32Array) -> String:
	if frames.is_empty():
		return "| %s | 0 | - | - | - | - | - | - | - | - |" % label
	var total: float = 0.0
	for ms: float in frames:
		total += ms
	var sorted := frames.duplicate()
	sorted.sort()
	var n: int = sorted.size()
	var low_ms: float = sorted[clampi(n - 1 - int(n * LOW_PERCENTILE), 0, n - 1)]
	return "| %s | %d | %.0f | %.0f | %.1f | %.2f | %d | %d | %d | %d |" % [
		label, n, MS_PER_S * n / total, MS_PER_S / low_ms, sorted[n - 1],
		float(stats["physics"]) / n, int(stats["draws"]) / n, int(stats["draws_max"]),
		int(stats["points_max"]), int(stats["enemies_max"])]


func _report() -> void:
	var lines: PackedStringArray = [
		"# Floor 1 surge bench",
		"",
		"- **GPU:** %s" % RenderingServer.get_video_adapter_name(),
		"- **Viewport:** %s, vsync off" % get_viewport().get_visible_rect().size,
		"- **Window:** warm-up %d s, measured %d s; surge forced at the start; pulse every %.1f s; player healed" % [WARMUP_S, MEASURE_S, PULSE_EVERY_S],
		"- **Surges started:** %d (the first forced, the rest by the director)" % _surges_seen,
		"",
		"| Window | Frames | Avg fps | 1% low fps | Worst frame ms | Physics ms | Draw calls avg | Draw calls max | Live points max | Enemies max |",
		"| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |",
		_row("whole run", _all, _all_frames),
		_row("surge only", _surge, _surge_frames),
	]
	var text := "\n".join(lines) + "\n"
	print(text)
	var file := FileAccess.open(RESULT_PATH, FileAccess.WRITE)
	if file != null:
		file.store_string(text)
