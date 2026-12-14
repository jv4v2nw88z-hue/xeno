extends XenoTestScene
## Test: the arcade power-ups (docs/06-progression.md). Overcharge: pulses free and fast for 10 s.
## Floodlight: a silent scan keeps the room lit for 8 s. Decoy: carried, thrown, pings like a
## pulse and draws Drifters. EMP: kills every enemy within 20 m. All placeholders in
## data/pickups.json.
## Play (F6): press Space to see the four cases around you (names show above them). Walk east (D)
## onto OVERCHARGE and pulse as fast as you like. FLOODLIGHT is south-west, DECOY north-west,
## EMP south-east. Take the decoy, aim, press G to throw it and listen to it ping. The test spawns
## no Drifters when played; use test_drifter for that.

const SETTLE_FRAMES: int = 10
const MAX_WALK_FRAMES: int = 120
const ARRIVE_TOLERANCE_M: float = 0.2
const SPARE_FRAMES: int = 3
const LANDING_TOLERANCE_M: float = 0.6
const DRIFTER_SCENE: PackedScene = preload("res://scenes/enemies/drifter.tscn")
## Inner face of room A's west wall.
const WEST_WALL_X: float = -11.8

var _started: Array[String] = []
var _ended: Array[String] = []
var _flood_scans: int = 0
var _flood_noises: int = 0
var _emps: Array[int] = []

@onready var _player: Player = $Player
@onready var _cloud: PointCloud = $PointCloud


func setup() -> void:
	_player.sweep.enabled = false


func run_checks() -> void:
	await wait_physics_frames(SETTLE_FRAMES)
	var ups: PowerUps = _player.power_ups
	var emitter: PulseEmitter = _player.emitter
	var hud := _player.get_node("Hud") as PlayerHud
	var tick: int = Engine.physics_ticks_per_second
	Events.power_up_started.connect(func(kind: String, _s: float) -> void: _started.append(kind))
	Events.power_up_ended.connect(func(kind: String) -> void: _ended.append(kind))
	Events.scan_started.connect(func(_o: Vector3, source: Node) -> void:
		if source == ups.floodlight:
			_flood_scans += 1)
	Events.noise_made.connect(func(_o: Vector3, _r: float, source: Node) -> void:
		if source == ups.floodlight:
			_flood_noises += 1)
	Events.emp_fired.connect(func(_o: Vector3, _r: float, killed: int) -> void: _emps.append(killed))

	# --- Overcharge: walk onto it.
	var over_s: float = Data.num("pickups", "overcharge.duration_s")
	var over_cd: float = Data.num("pickups", "overcharge.cooldown_s")
	await _walk_right_to(($Overcharge as Node3D).global_position.x)
	check(ups.is_active("overcharge") and _started == ["overcharge"], "walking onto OVERCHARGE starts it")
	check(hud.power_text().begins_with("OVERCHARGE"), "the HUD shows it with its time left (%s)" % hud.power_text())
	var battery: float = emitter.battery_pct
	var heat: float = _player.heat.heat
	check(emitter.try_pulse() and emitter.battery_pct >= battery, "an overcharged pulse costs no battery")
	check(_player.heat.heat <= heat, "and no heat")
	await wait_physics_frames(ceili(over_cd * tick) + SPARE_FRAMES)
	check(emitter.try_pulse(), "and the next one is ready after overcharge.cooldown_s (%.1f s, not %.1f)" % [over_cd, emitter.cooldown_s])
	await wait_physics_frames(ceili(over_s * tick) + SPARE_FRAMES)
	check(not ups.is_active("overcharge") and not emitter.overcharged and _ended.has("overcharge"),
		"it ends after duration_s (%.0f s)" % over_s)
	await wait_physics_frames(ceili(emitter.cooldown_s * tick) + SPARE_FRAMES)
	battery = emitter.battery_pct
	heat = _player.heat.heat
	emitter.try_pulse()
	# WARDEN-7 pays in heat; until PulseEmitter honours scanner_power it pays battery as well.
	check(emitter.battery_pct < battery - emitter.battery_cost * 0.5 or _player.heat.heat > heat,
		"afterwards pulses cost again (heat %.0f -> %.0f)" % [heat, _player.heat.heat])

	# --- Floodlight: silent repeated scans.
	var flood_s: float = Data.num("pickups", "floodlight.duration_s")
	var flood_interval: float = Data.num("pickups", "floodlight.interval_s")
	var written: int = _cloud.total_written
	check(($Floodlight as Pickup).try_collect(_player) and ups.is_active("floodlight"), "taking FLOODLIGHT starts it")
	await wait_physics_frames(ceili(flood_s * tick) + SPARE_FRAMES)
	var expected: int = floori(flood_s / flood_interval) - 1
	check(_flood_scans >= expected, "it scans the room every interval_s while it lasts (%d scans, at least %d)" % [_flood_scans, expected])
	check(_cloud.total_written > written, "and paints what it reaches")
	check(_flood_noises == 0, "silently: nothing hears the Floodlight")
	check(not ups.is_active("floodlight"), "it ends after duration_s (%.0f s)" % flood_s)
	var scans_after: int = _flood_scans
	await wait_physics_frames(ceili(flood_interval * tick) * 2)
	check(_flood_scans == scans_after, "and stops scanning")

	# --- Decoy: carried, thrown, draws a Drifter.
	check(($Decoy as Pickup).try_collect(_player) and ups.decoys == 1, "taking DECOY gives one to carry")
	check(hud.ammo_text().begins_with("DECOY x1"), "the HUD shows it")
	var max_carried: int = Data.integer("pickups", "decoy.max_carried")
	check(ups.add_decoys(10) == max_carried - 1 and ups.decoys == max_carried, "you carry at most decoy.max_carried (%d)" % max_carried)
	var drifter := DRIFTER_SCENE.instantiate() as Drifter
	drifter.name = "DrifterCorridor"
	add_child(drifter)
	drifter.global_position = Vector3(6.0, 0.0, 0.0)
	var far := DRIFTER_SCENE.instantiate() as Drifter
	far.name = "DrifterFar"
	add_child(far)
	far.global_position = Vector3(24.0, 0.0, 6.0)
	await wait_physics_frames(SETTLE_FRAMES)
	var throw_m: float = Data.num("pickups", "decoy.throw_m")
	var from: Vector3 = _player.global_position
	var decoy: Decoy = ups.throw_decoy(Vector3.RIGHT)
	check(decoy != null and absf(decoy.global_position.x - (from.x + throw_m)) < LANDING_TOLERANCE_M,
		"a thrown decoy lands decoy.throw_m away along the aim (%.1f m)" % (decoy.global_position.x - from.x if decoy else -1.0))
	await wait_physics_frames(2)
	check(decoy.pings >= 1, "it pings as soon as it lands")
	check(drifter.state == Drifter.State.INVESTIGATING and drifter.target_position.distance_to(decoy.global_position) < LANDING_TOLERANCE_M,
		"a Drifter that hears it goes to the decoy, not to you")
	check(far.state == Drifter.State.IDLE, "one out of earshot doesn't")
	var west: Decoy = ups.throw_decoy(Vector3.LEFT)
	check(west != null and west.global_position.x > WEST_WALL_X and west.global_position.x < from.x - 1.0,
		"thrown at a wall, it lands just short of it (x %.1f)" % (west.global_position.x if west else 0.0))
	check(ups.decoys == 0 and ups.throw_decoy() == null, "with none left, nothing is thrown")
	var pings: int = decoy.pings
	var interval_frames: int = ceili(Data.num("pickups", "decoy.ping_interval_s") * tick)
	await wait_physics_frames(interval_frames + SPARE_FRAMES)
	check(decoy.pings == pings + 1, "it pings again every ping_interval_s")
	await wait_physics_frames(ceili(Data.num("pickups", "decoy.lifetime_s") * tick))
	check(not is_instance_valid(decoy), "and dies after lifetime_s")

	# --- EMP: everything in range dies.
	var emp_radius: float = Data.num("pickups", "emp.radius_m")
	check(_player.global_position.distance_to(drifter.global_position) < emp_radius
		and _player.global_position.distance_to(far.global_position) > emp_radius, "setup: one Drifter in EMP range, one out")
	check(($Emp as Pickup).try_collect(_player), "taking EMP sets it off")
	check(_emps == [1], "it kills every enemy within emp.radius_m (1)")
	await wait_physics_frames(2)
	check(not is_instance_valid(drifter) and is_instance_valid(far) and not far.dead, "the far Drifter survives")
	check(hud.flash_left > 0.0, "the screen flashes")


func _walk_right_to(x: float) -> void:
	Input.action_press(&"move_right")
	var frames: int = 0
	while _player.global_position.x < x - ARRIVE_TOLERANCE_M and frames < MAX_WALK_FRAMES:
		await get_tree().physics_frame
		frames += 1
	Input.action_release(&"move_right")
	await wait_physics_frames(2)
