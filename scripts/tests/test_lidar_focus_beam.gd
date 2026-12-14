extends XenoTestScene
## Test: the focus beam. Held, a narrow cone of rays paints dense points along the aim, drains
## battery per second, and identifies the enemy it touches (name, type, distance on the sensor
## HUD). With a "scanner_power" node (WARDEN-7 heat) both the beam and the pulse use it instead of
## battery, and stop while it is overheated.
## Play (F6): hold RMB (focus_beam) and aim at the corridor; the Drifter's name and type appear.
## This scene adds the FocusBeam to the player itself until player.tscn has one (Agent 3).

const SETTLE_FRAMES: int = 10
const HOLD_FRAMES: int = 30
const AIM_FRAMES: int = 30
const BATTERY_START: float = 50.0
const BATTERY_TOLERANCE: float = 0.5
const ANGLE_TOLERANCE_DEG: float = 0.5
const RANGE_TOLERANCE_M: float = 0.6
## Echoes come back up to the wave's travel time after it ends.
const ECHO_WAIT_S: float = 2.0


## Stands in for Agent 3's scanner heat node (docs/contracts.md, "Scanner power").
class FakeScannerPower extends Node:
	var battery: bool = false
	var scan_ok: bool = true
	var pulses: int = 0
	var focus_seconds: float = 0.0

	func uses_battery() -> bool:
		return battery

	func can_scan() -> bool:
		return scan_ok

	func on_pulse_fired() -> void:
		pulses += 1

	func on_focus_tick(delta: float) -> void:
		focus_seconds += delta


var _identified: Array[String] = []
var _beam: FocusBeam

@onready var _level: GreyBoxLevel = $GreyBox01
@onready var _player: Player = $Player
@onready var _drifter: Drifter = $Drifter
@onready var _camera: TopDownCamera = $Camera
@onready var _cloud: PointCloud = $PointCloud


func setup() -> void:
	_player.global_position = _level.get_spawn("PlayerSpawn")
	_drifter.global_position = _level.get_spawn("DrifterSpawnCorridor")
	_player.sweep.enabled = false
	_cloud.record_history = true
	# Battery rules first: a character's own scanner heat (WARDEN-7) must not take over. The
	# stand-in below goes under the player, where the beam and the pulse look for it.
	for child: Node in _player.get_children():
		if child.is_in_group(PulseEmitter.SCANNER_POWER_GROUP):
			child.remove_from_group(PulseEmitter.SCANNER_POWER_GROUP)
	if _player.get_node_or_null(^"FocusBeam") == null:
		_beam = FocusBeam.new()
		_beam.name = "FocusBeam"
		_player.add_child(_beam)
	else:
		_beam = _player.get_node(^"FocusBeam") as FocusBeam
	_beam.read_input = not is_headless()


func run_checks() -> void:
	await wait_physics_frames(SETTLE_FRAMES)
	_beam.target_identified.connect(_on_identified)
	var emitter: PulseEmitter = _player.emitter
	emitter.battery_regen = 0.0
	emitter.battery_pct = BATTERY_START
	# Aim along +X, down the corridor at the Drifter (the stick keeps the aim after release).
	Input.action_press(&"aim_right", 1.0)
	await wait_physics_frames(AIM_FRAMES)
	Input.action_release(&"aim_right")
	check(_beam.aim().x > 0.99, "the beam aims along the player's aim")

	await wait_physics_frames(SETTLE_FRAMES)
	check(not _beam.firing and _beam.rays_cast == 0, "released, the beam casts nothing")

	var history_start: int = _cloud.total_written
	_beam.set_held(true)
	await wait_physics_frames(HOLD_FRAMES)
	var rays: int = _beam.rays_cast
	check(rays == HOLD_FRAMES * Data.integer("pulse", "focus_beam.rays_per_frame"),
		"held, it casts rays_per_frame rays each physics frame (%d)" % rays)
	check(_beam.points_written > rays / 2, "it paints dense points (%d from %d rays)" % [_beam.points_written, rays])
	var drained: float = BATTERY_START - emitter.battery_pct
	var expected: float = Data.num("pulse", "focus_beam.battery_per_s_pct") * HOLD_FRAMES / Engine.physics_ticks_per_second
	check(absf(drained - expected) < BATTERY_TOLERANCE, "it drains battery_per_s_pct (%.2f of %.2f)" % [drained, expected])
	check(_identified.has("DRIFTER|drifter"), "it identifies the Drifter by name and type (%s)" % str(_identified))
	check(_beam.enemy_ticks <= HOLD_FRAMES, "each enemy gets one hit call per tick, not one per ray (%d)" % _beam.enemy_ticks)
	check(_drifter.tag.is_tagged(), "the Drifter shows red while the beam is on it")
	var reading: Dictionary = _beam.readout()
	check(not reading.is_empty() and absf(float(reading["distance"]) - 14.0) < 1.0, "the readout carries the distance")
	await get_tree().process_frame
	check(_camera.sensor_hud.focus_text.begins_with("DRIFTER"), "the sensor HUD shows the readout (%s)" % _camera.sensor_hud.focus_text.replace("\n", " / "))

	# Every point lies inside the cone and the range.
	var origin: Vector3 = _player.global_position
	var half_cone: float = Data.num("pulse", "focus_beam.cone_deg") * 0.5 + ANGLE_TOLERANCE_DEG
	var max_range: float = Data.num("pulse", "focus_beam.range_m") + RANGE_TOLERANCE_M
	var outside: int = 0
	for i: int in range(history_start, _cloud.total_written):
		var flat := Vector2(_cloud.history_positions[i].x - origin.x, _cloud.history_positions[i].z - origin.z)
		if absf(rad_to_deg(flat.angle())) > half_cone or flat.length() > max_range:
			outside += 1
	check(outside == 0, "every point lies inside the cone and range (%d outside)" % outside)

	_beam.set_held(false)
	var after_release: float = emitter.battery_pct
	await wait_physics_frames(HOLD_FRAMES)
	check(not _beam.firing and is_equal_approx(emitter.battery_pct, after_release), "released, it stops and drains nothing")

	emitter.battery_pct = 0.0
	_beam.set_held(true)
	await wait_physics_frames(SETTLE_FRAMES)
	check(not _beam.firing, "with an empty battery the beam does not fire")
	_beam.set_held(false)

	# WARDEN-7: scanner power instead of battery.
	var power := FakeScannerPower.new()
	power.name = "FakeScannerPower"
	power.add_to_group(PulseEmitter.SCANNER_POWER_GROUP)
	_player.add_child(power)
	emitter.battery_pct = BATTERY_START
	_beam.set_held(true)
	await wait_physics_frames(HOLD_FRAMES)
	_beam.set_held(false)
	check(is_equal_approx(emitter.battery_pct, BATTERY_START), "with scanner power that uses no battery, the beam costs none")
	check(absf(power.focus_seconds - float(HOLD_FRAMES) / Engine.physics_ticks_per_second) < 0.01,
		"it calls on_focus_tick(delta) instead (%.2f s)" % power.focus_seconds)
	emitter.cooldown_left = 0.0
	check(emitter.try_pulse(), "the pulse fires on scanner power")
	check(is_equal_approx(emitter.battery_pct, BATTERY_START) and power.pulses == 1, "it costs no battery and calls on_pulse_fired()")
	check(_player.power_ups.floodlight.scanner_power() == null, "the Floodlight never uses scanner power")
	var stray := FakeScannerPower.new()
	stray.name = "StrayScannerPower"
	stray.add_to_group(PulseEmitter.SCANNER_POWER_GROUP)
	add_child(stray)
	check(emitter.scanner_power() == power and _beam.scanner_power() == power,
		"scanner power is per player: a scanner_power node elsewhere in the scene is ignored")
	stray.queue_free()
	power.scan_ok = false
	emitter.cooldown_left = 0.0
	check(not emitter.can_pulse(), "overheated (can_scan false), the pulse will not fire")
	_beam.set_held(true)
	await wait_physics_frames(SETTLE_FRAMES)
	check(not _beam.firing, "overheated, the beam will not fire")
	_beam.set_held(false)
	power.queue_free()
	await wait_physics_frames(SETTLE_FRAMES)
	emitter.cooldown_left = 0.0
	emitter.try_pulse()
	check(is_equal_approx(BATTERY_START - emitter.battery_pct, Data.num("pulse", "battery_per_pulse_pct")),
		"without scanner power the battery rules are back")
	# Let the last pulse and its delayed echoes (PulseAudio) finish before the scene quits.
	while emitter.active:
		await get_tree().physics_frame
	await wait_physics_frames(ceili(ECHO_WAIT_S * Engine.physics_ticks_per_second))


func _on_identified(_enemy: Node3D, display_name: String, enemy_type: StringName, _distance: float) -> void:
	_identified.append("%s|%s" % [display_name, enemy_type])
