extends XenoTestScene
## Profile: ray cost with everything scanning at once (task 6 in docs/agents/1-lidar.md). Three
## Drifters, two Decoys pinging, the Floodlight running, the player pulsing every PULSE_INTERVAL_S,
## the passive sweep on and the focus beam held. Measures, per physics frame, the time spent in the
## lidar's own ray queries (pulse + Floodlight + sweep + focus beam) and all physics scripts
## (from the first _physics_process to the last, timed by two probe nodes: the lidar, the player,
## the Drifters' sight rays and navigation; not the Jolt step itself).
## Results: printed, and written to user://lidar_profile_result.md.
## Headless (the suite) it runs once and only checks that every scanner was measured: timing on a
## shared machine is too noisy to fail a build on. The budget verdict goes in the log by hand.
## Windowed bench:  godot --path . res://scenes/tests/test_lidar_profile.tscn -- --bench
##   also measures fps and GPU time with physics interpolation off and then on, and saves a
##   screenshot of the sensor view to user://lidar_profile_shot.png.
## Play (F6) without --bench: a sandbox with all of it running (Space, RMB, WASD).

const RESULT_PATH: String = "user://lidar_profile_result.md"
const SHOT_PATH: String = "user://lidar_profile_shot.png"
const BENCH_ARG: String = "--bench"
const BUDGET_MS: float = 2.0
const WARMUP_S: float = 1.0
const MEASURE_S: float = 6.0
const PULSE_INTERVAL_S: float = 1.3
const SHOT_DELAY_S: float = 0.9
const USEC_PER_MS: float = 1000.0
const PERCENTILE: float = 0.99
const DECOY_SPOTS: Array[Vector3] = [Vector3(-12.0, 0.0, -4.0), Vector3(15.0, 0.0, 4.0)]
const AIM_FRAMES: int = 20
const LOAD_PHASES: Array[String] = ["sweep_only", "everything"]
const BENCH_PHASES: Array[String] = ["everything_interp_off", "everything_interp_on"]
const WINDOW_SIZE: Vector2i = Vector2i(1920, 1080)
const INVULNERABLE_S: float = 1000.0
## Probe priorities: before and after every other _physics_process.
const FIRST_PRIORITY: int = -100000
const LAST_PRIORITY: int = 100000
## Echoes come back up to the wave's travel time after it ends.
const ECHO_WAIT_S: float = 2.0


## Records when the physics callbacks start (priority first) or end (priority last) each frame.
class PhysicsProbe extends Node:
	var stamp_usec: int = 0

	func _physics_process(_delta: float) -> void:
		stamp_usec = Time.get_ticks_usec()

var results: Array[Dictionary] = []

var _beam: FocusBeam
var _decoys: Array[Decoy] = []
var _viewport_rid: RID
var _first: PhysicsProbe
var _last: PhysicsProbe

@onready var _level: GreyBoxLevel = $GreyBox01
@onready var _player: Player = $Player
@onready var _cloud: PointCloud = $PointCloud


func setup() -> void:
	_player.global_position = _level.get_spawn("PlayerSpawn")
	_first = _add_probe("FirstProbe", FIRST_PRIORITY)
	_last = _add_probe("LastProbe", LAST_PRIORITY)
	_beam = _player.get_node_or_null(^"FocusBeam") as FocusBeam
	if _beam == null:
		_beam = FocusBeam.new()
		_beam.name = "FocusBeam"
		_player.add_child(_beam)
	if not is_headless() and OS.get_cmdline_user_args().has(BENCH_ARG):
		_beam.read_input = false
		_run_bench.call_deferred()


func run_checks() -> void:
	_beam.read_input = false
	await _aim_down_corridor()
	for phase: String in LOAD_PHASES:
		await _measure(phase, phase == "everything", false)
	var load: Dictionary = results[results.size() - 1]
	check(int(load["pulse_rays"]) > 0, "the pulse was measured (%d rays a frame)" % int(load["pulse_rays"]))
	check(int(load["flood_rays"]) > 0, "the Floodlight was measured (%d rays a frame)" % int(load["flood_rays"]))
	check(int(load["sweep_rays"]) > 0, "the sweep was measured (%d rays a frame)" % int(load["sweep_rays"]))
	check(int(load["beam_rays"]) > 0, "the focus beam was measured (%d rays a frame)" % int(load["beam_rays"]))
	check(int(load["decoy_pings"]) > 0, "the decoys pinged (%d)" % int(load["decoy_pings"]))
	# Pulse and helpers together never pass the player's pulse budget plus the shared helper budget.
	var pulse_cap: int = Data.integer("pulse", "max_bin_rays_per_frame") + Data.integer("pulse", "max_jitter_rays_per_frame")
	var emitter_cap: int = maxi(pulse_cap, Data.integer("pulse", "shared_rays_per_frame"))
	check(int(load["peak_emitter_rays"]) <= emitter_cap,
		"pulse + Floodlight peak at %d rays a frame (cap %d)" % [int(load["peak_emitter_rays"]), emitter_cap])
	_write_results()
	print(_report())
	# Let the last pulse's delayed echoes (PulseAudio) finish before the scene quits.
	await wait_physics_frames(ceili(ECHO_WAIT_S * Engine.physics_ticks_per_second))


func _add_probe(probe_name: String, priority: int) -> PhysicsProbe:
	var probe := PhysicsProbe.new()
	probe.name = probe_name
	probe.process_physics_priority = priority
	add_child(probe)
	return probe


func _run_bench() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_WINDOWED:
		DisplayServer.window_set_size(WINDOW_SIZE)
	_viewport_rid = get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(_viewport_rid, true)
	await _aim_down_corridor()
	await _screenshot()
	for phase: String in BENCH_PHASES:
		await _measure(phase, true, true)
	_write_results()
	print(_report())
	get_tree().quit(0)


func _aim_down_corridor() -> void:
	Input.action_press(&"aim_right", 1.0)
	await wait_physics_frames(AIM_FRAMES)
	Input.action_release(&"aim_right")


func _screenshot() -> void:
	_start_load(true)
	_player.emitter.cooldown_left = 0.0
	_player.emitter.try_pulse()
	var left: float = SHOT_DELAY_S
	while left > 0.0:
		await get_tree().process_frame
		left -= get_process_delta_time()
		_keep_alive()
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(SHOT_PATH)
	_stop_load()


## Runs one phase: WARMUP_S, then MEASURE_S of samples, one per frame.
func _measure(phase: String, full_load: bool, bench: bool) -> void:
	if bench:
		get_tree().physics_interpolation = phase.ends_with("_on")
	_start_load(full_load)
	var lidar_ms := PackedFloat32Array()
	var physics_ms := PackedFloat32Array()
	var gpu_ms_sum: float = 0.0
	var rays: Dictionary[String, int] = {"pulse_rays": 0, "flood_rays": 0, "sweep_rays": 0, "beam_rays": 0}
	var peaks: Dictionary[String, float] = {"pulse_peak_ms": 0.0, "flood_peak_ms": 0.0, "sweep_peak_ms": 0.0, "beam_peak_ms": 0.0}
	var peak_rays: int = 0
	var peak_emitter_rays: int = 0
	var pings_before: int = _decoy_pings()
	var elapsed: float = 0.0
	var pulse_timer: float = 0.0
	while elapsed < WARMUP_S + MEASURE_S:
		await get_tree().physics_frame
		var delta: float = get_physics_process_delta_time()
		elapsed += delta
		_keep_alive()
		if full_load:
			pulse_timer -= delta
			if pulse_timer <= 0.0:
				pulse_timer = PULSE_INTERVAL_S
				_player.emitter.cooldown_left = 0.0
				_player.emitter.try_pulse()
		if elapsed < WARMUP_S:
			continue
		var flood: PulseEmitter = _player.power_ups.floodlight
		var usec: int = _player.emitter.last_frame_usec + flood.last_frame_usec + _player.sweep.last_frame_usec + _beam.last_frame_usec
		lidar_ms.append(usec / USEC_PER_MS)
		peaks["pulse_peak_ms"] = maxf(peaks["pulse_peak_ms"], _player.emitter.last_frame_usec / USEC_PER_MS)
		peaks["flood_peak_ms"] = maxf(peaks["flood_peak_ms"], flood.last_frame_usec / USEC_PER_MS)
		peaks["sweep_peak_ms"] = maxf(peaks["sweep_peak_ms"], _player.sweep.last_frame_usec / USEC_PER_MS)
		peaks["beam_peak_ms"] = maxf(peaks["beam_peak_ms"], _beam.last_frame_usec / USEC_PER_MS)
		peak_rays = maxi(peak_rays, _player.emitter.last_frame_rays + flood.last_frame_rays + _player.sweep.last_frame_rays + _beam.last_frame_rays)
		peak_emitter_rays = maxi(peak_emitter_rays, _player.emitter.last_frame_rays + flood.last_frame_rays)
		physics_ms.append((_last.stamp_usec - _first.stamp_usec) / USEC_PER_MS)
		rays["pulse_rays"] += _player.emitter.last_frame_rays
		rays["flood_rays"] += flood.last_frame_rays
		rays["sweep_rays"] += _player.sweep.last_frame_rays
		rays["beam_rays"] += _beam.last_frame_rays
		if bench:
			gpu_ms_sum += RenderingServer.viewport_get_measured_render_time_gpu(_viewport_rid)
	var pings: int = _decoy_pings() - pings_before
	_stop_load()
	var n: int = maxi(lidar_ms.size(), 1)
	var row: Dictionary = {"phase": phase, "frames": lidar_ms.size(),
		"lidar_avg_ms": _avg(lidar_ms), "lidar_p99_ms": _pct(lidar_ms), "lidar_max_ms": _pct(lidar_ms, 1.0),
		"physics_avg_ms": _avg(physics_ms), "physics_p99_ms": _pct(physics_ms), "physics_max_ms": _pct(physics_ms, 1.0),
		"decoy_pings": pings, "interp": get_tree().physics_interpolation}
	for key: String in rays:
		row[key] = rays[key] / n
	row.merge(peaks)
	row["peak_rays"] = peak_rays
	row["peak_emitter_rays"] = peak_emitter_rays
	if bench:
		row["fps"] = Engine.get_frames_per_second()
		row["gpu_avg_ms"] = gpu_ms_sum / n
	results.append(row)


func _start_load(full_load: bool) -> void:
	_player.sweep.enabled = true
	if not full_load:
		return
	_player.power_ups.start_timed(PowerUps.KIND_FLOODLIGHT)
	for spot: Vector3 in DECOY_SPOTS:
		var decoy := Decoy.new()
		decoy.name = "ProfileDecoy%d" % _decoys.size()
		add_child(decoy)
		decoy.global_position = spot
		_decoys.append(decoy)
	_beam.set_held(true)


func _stop_load() -> void:
	_beam.set_held(false)
	for decoy: Decoy in _decoys:
		if is_instance_valid(decoy):
			decoy.queue_free()
	_decoys.clear()


## Keeps the player alive and the battery full, so nothing stops scanning mid-measure.
func _keep_alive() -> void:
	_player.invulnerable_left = INVULNERABLE_S
	_player.emitter.battery_pct = _player.emitter.battery_max


func _decoy_pings() -> int:
	var pings: int = 0
	for decoy: Decoy in _decoys:
		if is_instance_valid(decoy):
			pings += decoy.pings
	return pings


static func _avg(values: PackedFloat32Array) -> float:
	var total: float = 0.0
	for v: float in values:
		total += v
	return total / maxf(values.size(), 1.0)


static func _pct(values: PackedFloat32Array, fraction: float = PERCENTILE) -> float:
	if values.is_empty():
		return 0.0
	var sorted: PackedFloat32Array = values.duplicate()
	sorted.sort()
	return sorted[clampi(ceili(sorted.size() * fraction) - 1, 0, sorted.size() - 1)]


func _report() -> String:
	var lines := PackedStringArray()
	lines.append("# Lidar ray-cost profile (test_lidar_profile)")
	lines.append("")
	lines.append("%s, Godot %s, %s. Budget: %.1f ms of physics queries a frame." % [Time.get_datetime_string_from_system(), Engine.get_version_info()["string"], "headless" if is_headless() else "windowed", BUDGET_MS])
	lines.append("")
	lines.append("| Phase | Frames | Lidar avg / p99 / max ms | Physics scripts avg / p99 / max ms | Avg rays a frame (pulse, flood, sweep, beam) | Peak ms (pulse, flood, sweep, beam) | Peak rays | Decoy pings | Interp | fps | GPU ms |")
	lines.append("| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |")
	for r: Dictionary in results:
		lines.append("| %s | %d | %.2f / %.2f / %.2f | %.2f / %.2f / %.2f | %d, %d, %d, %d | %.2f, %.2f, %.2f, %.2f | %d | %d | %s | %s | %s |" % [
			r["phase"], r["frames"], r["lidar_avg_ms"], r["lidar_p99_ms"], r["lidar_max_ms"],
			r["physics_avg_ms"], r["physics_p99_ms"], r["physics_max_ms"],
			r["pulse_rays"], r["flood_rays"], r["sweep_rays"], r["beam_rays"],
			r["pulse_peak_ms"], r["flood_peak_ms"], r["sweep_peak_ms"], r["beam_peak_ms"], r["peak_rays"], r["decoy_pings"],
			"on" if r["interp"] else "off", str(roundi(float(r.get("fps", 0.0)))) if r.has("fps") else "-",
			"%.2f" % float(r["gpu_avg_ms"]) if r.has("gpu_avg_ms") else "-"])
	return "\n".join(lines)


func _write_results() -> void:
	var file := FileAccess.open(RESULT_PATH, FileAccess.WRITE)
	if file != null:
		file.store_string(_report() + "\n")
