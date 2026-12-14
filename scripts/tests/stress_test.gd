extends Node3D
## Week-one stress test (docs/09-tech.md): can Godot draw 200,000 live lidar points at 1080p and
## 60 fps or better? Needs a real GPU and a window, so it is not part of the headless suite.
## Run: tools/run_stress_test.ps1, or open scenes/tests/test_stress.tscn and press F6.
##
## Vsync is off and the frame rate uncapped. The buffer is filled to capacity (data/pulse.json
## point_buffer_size) with points that never expire, then each phase warms up and is measured:
##   static_quad    every point live, billboard quads (the default look)
##   static_points  the same points as hardware points (PointMesh)
##   writes_quad    full buffer plus WRITES_PER_FRAME new points written every frame
##   pulses_quad    full buffer plus real pulses in the grey box every PULSE_INTERVAL_S
## Results are printed and written to user://stress_test_result.md. Exit code 0 means the quad
## phases met the target on average.

const RESULT_PATH: String = "user://stress_test_result.md"
const TARGET_FPS: float = 60.0
const WARMUP_S: float = 2.0
const MEASURE_S: float = 6.0
const WRITES_PER_FRAME: int = 2000
const PULSE_INTERVAL_S: float = 1.3
const FILL_MIN: Vector3 = Vector3(-12.0, 0.1, -8.0)
const FILL_MAX: Vector3 = Vector3(26.0, 2.6, 8.0)
const NEVER_EXPIRE_S: float = 1.0e6
const WINDOW_SIZE: Vector2i = Vector2i(1920, 1080)
const CAMERA_TARGET: Vector3 = Vector3(7.0, 0.0, 0.0)
const LOW_PERCENTILE: float = 0.99
const PHASES: Array[String] = ["static_quad", "static_points", "writes_quad", "pulses_quad"]
const GATING_PHASES: Array[String] = ["static_quad", "pulses_quad"]
const EXIT_PASS: int = 0
const EXIT_FAIL: int = 1
const EXIT_NO_GPU: int = 2

var _phase_index: int = -1
var _phase_time: float = 0.0
var _pulse_timer: float = 0.0
var _frame_times: PackedFloat32Array = PackedFloat32Array()
var _gpu_ms_sum: float = 0.0
var _cpu_ms_sum: float = 0.0
var _script_ms_sum: float = 0.0
var _rays_sum: int = 0
var _results: Array[Dictionary] = []
var _viewport_rid: RID

@onready var _cloud: PointCloud = $PointCloud
@onready var _emitter: PulseEmitter = $PulseEmitter
@onready var _camera: Camera3D = $Camera


func _ready() -> void:
	if DisplayServer.get_name() == XenoTestScene.HEADLESS_DISPLAY:
		printerr("Stress test needs a GPU and a window; it cannot run headless.")
		get_tree().quit(EXIT_NO_GPU)
		return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_WINDOWED:
		DisplayServer.window_set_size(WINDOW_SIZE)
	_viewport_rid = get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(_viewport_rid, true)
	_place_camera()
	_fill_buffer()
	_next_phase()


func _process(delta: float) -> void:
	if _phase_index < 0 or _phase_index >= PHASES.size():
		return
	_phase_time += delta
	var script_ms: float = _drive_phase(PHASES[_phase_index], delta)
	if _phase_time > WARMUP_S:
		_frame_times.append(delta)
		_gpu_ms_sum += RenderingServer.viewport_get_measured_render_time_gpu(_viewport_rid)
		_cpu_ms_sum += RenderingServer.viewport_get_measured_render_time_cpu(_viewport_rid) + RenderingServer.get_frame_setup_time_cpu()
		_script_ms_sum += script_ms
		_rays_sum += _emitter.last_frame_rays
	if _phase_time >= WARMUP_S + MEASURE_S:
		_finish_phase()
		_next_phase()


func _place_camera() -> void:
	var pitch: float = deg_to_rad(Data.num("view", "camera_pitch_deg"))
	var distance: float = Data.num("view", "camera_distance_m")
	_camera.fov = Data.num("view", "camera_fov_deg")
	_camera.far = Data.num("view", "camera_far_m")
	_camera.position = CAMERA_TARGET + Vector3(0.0, sin(pitch) * distance, cos(pitch) * distance)
	_camera.look_at(CAMERA_TARGET)
	_camera.current = true


func _fill_buffer() -> void:
	# One-off setup: build every position, then hand the whole buffer over in one call.
	var positions := PackedVector3Array()
	positions.resize(_cloud.capacity)
	for i: int in _cloud.capacity:
		positions[i] = Vector3(
			randf_range(FILL_MIN.x, FILL_MAX.x),
			randf_range(FILL_MIN.y, FILL_MAX.y),
			randf_range(FILL_MIN.z, FILL_MAX.z))
	_cloud.fill_bulk(positions, PointCloud.PointType.WALL, NEVER_EXPIRE_S)


## Per-frame work for the phase. Returns the script time it took, in ms.
func _drive_phase(phase: String, delta: float) -> float:
	match phase:
		"writes_quad":
			var start: int = Time.get_ticks_usec()
			for _i: int in WRITES_PER_FRAME:
				_cloud.add_point(Vector3(
					randf_range(FILL_MIN.x, FILL_MAX.x),
					randf_range(FILL_MIN.y, FILL_MAX.y),
					randf_range(FILL_MIN.z, FILL_MAX.z)), PointCloud.PointType.WALL, NEVER_EXPIRE_S)
			return (Time.get_ticks_usec() - start) / 1000.0
		"pulses_quad":
			_pulse_timer -= delta
			if _pulse_timer <= 0.0:
				_pulse_timer = PULSE_INTERVAL_S
				_emitter.try_pulse()
			return _emitter.last_frame_usec / 1000.0
	return 0.0


func _next_phase() -> void:
	_phase_index += 1
	_phase_time = 0.0
	_pulse_timer = 0.0
	_frame_times.clear()
	_gpu_ms_sum = 0.0
	_cpu_ms_sum = 0.0
	_script_ms_sum = 0.0
	_rays_sum = 0
	if _phase_index >= PHASES.size():
		_report()
		return
	_cloud.set_points_mode(PHASES[_phase_index] == "static_points")
	print("Stress test phase: ", PHASES[_phase_index])


func _finish_phase() -> void:
	var frames: int = _frame_times.size()
	var total_s: float = 0.0
	for dt: float in _frame_times:
		total_s += dt
	var sorted: PackedFloat32Array = _frame_times.duplicate()
	sorted.sort()
	var low_index: int = clampi(floori(frames * LOW_PERCENTILE), 0, maxi(frames - 1, 0))
	var low_frame_s: float = sorted[low_index] if frames > 0 else 0.0
	var worst_s: float = sorted[frames - 1] if frames > 0 else 0.0
	var n: float = maxf(frames, 1)
	_results.append({
		"phase": PHASES[_phase_index],
		"frames": frames,
		"avg_fps": frames / maxf(total_s, 0.0001),
		"low1_fps": 1.0 / maxf(low_frame_s, 0.0001),
		"worst_ms": worst_s * 1000.0,
		"gpu_ms": _gpu_ms_sum / n,
		"cpu_ms": _cpu_ms_sum / n,
		"script_ms": _script_ms_sum / n,
		"rays": float(_rays_sum) / n,
		"live": _cloud.live_count(),
	})


func _report() -> void:
	var passed: bool = true
	for result: Dictionary in _results:
		if GATING_PHASES.has(result["phase"]) and (result["avg_fps"] as float) < TARGET_FPS:
			passed = false
	var viewport_size: Vector2 = get_viewport().get_visible_rect().size
	var lines := PackedStringArray()
	lines.append("# Stress test result")
	lines.append("")
	lines.append("- **Verdict:** %s (target: %d fps average at 1080p with %s live points, quad phases)" % [
		"PASS" if passed else "FAIL", roundi(TARGET_FPS), DebugHud.group_digits(_cloud.capacity)])
	lines.append("- **Date:** %s" % Time.get_datetime_string_from_system())
	lines.append("- **Godot:** %s" % Engine.get_version_info()["string"])
	lines.append("- **GPU:** %s (%s)" % [RenderingServer.get_video_adapter_name(), RenderingServer.get_video_adapter_vendor()])
	lines.append("- **Renderer:** %s" % ProjectSettings.get_setting("rendering/renderer/rendering_method"))
	lines.append("- **Viewport:** %d x %d, vsync off" % [roundi(viewport_size.x), roundi(viewport_size.y)])
	lines.append("- **Window:** warm-up %.0f s, measured %.0f s per phase" % [WARMUP_S, MEASURE_S])
	lines.append("")
	lines.append("| Phase | Live points | Avg fps | 1% low fps | Worst frame ms | GPU ms | Render CPU ms | Script ms | Rays/frame |")
	lines.append("| --- | --- | --- | --- | --- | --- | --- | --- | --- |")
	for r: Dictionary in _results:
		lines.append("| %s | %s | %.0f | %.0f | %.1f | %.2f | %.2f | %.2f | %.0f |" % [
			r["phase"], DebugHud.group_digits(r["live"]), r["avg_fps"], r["low1_fps"], r["worst_ms"],
			r["gpu_ms"], r["cpu_ms"], r["script_ms"], r["rays"]])
	var text: String = "\n".join(lines) + "\n"
	print(text)
	var file := FileAccess.open(RESULT_PATH, FileAccess.WRITE)
	if file != null:
		file.store_string(text)
		file.close()
		print("Written to ", ProjectSettings.globalize_path(RESULT_PATH))
	else:
		printerr("Could not write ", RESULT_PATH)
	get_tree().quit(EXIT_PASS if passed else EXIT_FAIL)
