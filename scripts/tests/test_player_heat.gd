extends XenoTestScene
## Test: WARDEN-7's scanner heat (docs/04-characters.md). Pulses build heat instead of costing
## battery; heat cools after a short delay; reaching the limit overheats the scanner and shuts it
## off for 5 s, then it comes back cold. The heat node joins group "scanner_power" for the pulse
## emitter (docs/contracts.md). Numbers: data/characters.json warden_7.heat_* (placeholders).
## Play (F6): press Space to pulse and watch the HEAT bar above the hull read-out (bottom left).
## Pulse four times quickly to overheat: "OVERHEAT 5" counts down and Space does nothing.

const SETTLE_FRAMES: int = 10
const SPARE_FRAMES: int = 3
const NEAR_FULL: float = 1.0
const TOLERANCE: float = 0.01
const COOL_WAIT_S: float = 1.0

var _reports: Array[float] = []

@onready var _player: Player = $Player


func setup() -> void:
	_player.sweep.enabled = false


func run_checks() -> void:
	await wait_physics_frames(SETTLE_FRAMES)
	Events.heat_changed.connect(func(value: float) -> void: _reports.append(value))
	var tick: int = Engine.physics_ticks_per_second
	var heat: ScannerHeat = _player.heat
	var emitter: PulseEmitter = _player.emitter
	var hud := _player.get_node("Hud") as PlayerHud
	check(_player.character_id == GameState.selected_character, "the player is the character picked in the hub (%s)" % _player.character_id)
	check(heat != null, "WARDEN-7 has a heat scanner")
	check(get_tree().get_nodes_in_group(ScannerHeat.GROUP) == [heat], "it is the one node in group scanner_power")
	check(not heat.uses_battery() and heat.can_scan(), "it uses no battery and starts able to scan")
	check(is_zero_approx(heat.heat), "it starts cold")

	# A pulse adds heat_per_pulse, once, however it is reported.
	check(_player.try_pulse(), "the player pulses")
	heat.on_pulse_fired()
	check(is_equal_approx(heat.heat, heat.heat_per_pulse), "one pulse adds heat_per_pulse (%.0f), counted once" % heat.heat)
	check(not _reports.is_empty() and is_equal_approx(_reports[-1], heat.fraction()), "Events.heat_changed carries the heat as 0..1 (%.2f)" % heat.fraction())
	check(hud.heat_text() == "HEAT %d%%" % roundi(heat.fraction() * 100.0), "the HUD shows it (%s)" % hud.heat_text())

	# Cooling: nothing during the delay, then cool_per_s.
	var hot: float = heat.heat
	await wait_physics_frames(floori(heat.cool_delay_s * tick) - SPARE_FRAMES)
	check(is_equal_approx(heat.heat, hot), "no cooling during heat_cool_delay_s")
	await wait_physics_frames(SPARE_FRAMES + roundi(COOL_WAIT_S * tick))
	var cooled: float = hot - heat.heat
	check(absf(cooled - heat.cool_per_s * COOL_WAIT_S) < heat.cool_per_s * TOLERANCE * 10.0,
		"then it cools at heat_cool_per_s (%.1f in %.0f s)" % [cooled, COOL_WAIT_S])

	# The focus beam heats by the second.
	var before_focus: float = heat.heat
	heat.on_focus_tick(1.0)
	check(is_equal_approx(heat.heat, before_focus + heat.heat_per_focus_s), "a second of focus beam adds heat_per_focus_s")

	# The Overcharge power-up: overcharged pulses are free.
	emitter.cooldown_left = 0.0
	emitter.set_overcharge(true, 0.0)
	var before_over: float = heat.heat
	await get_tree().physics_frame
	check(_player.try_pulse() and is_equal_approx(heat.heat, before_over), "an overcharged pulse adds no heat")
	emitter.set_overcharge(false)

	# Overheat: the scanner shuts off for overheat_shutdown_s.
	var overheated: Array[bool] = [false]
	var recovered: Array[bool] = [false]
	heat.overheated.connect(func() -> void: overheated[0] = true)
	heat.recovered.connect(func() -> void: recovered[0] = true)
	heat.heat = heat.heat_max - NEAR_FULL
	emitter.cooldown_left = 0.0
	await get_tree().physics_frame
	check(_player.try_pulse(), "a pulse near the limit still fires")
	check(overheated[0] and heat.is_overheated() and not heat.can_scan(), "and overheats the scanner")
	check(is_equal_approx(heat.shutdown_left, heat.overheat_shutdown_s), "for overheat_shutdown_s (%.0f s)" % heat.overheat_shutdown_s)
	emitter.cooldown_left = 0.0
	check(not _player.try_pulse(), "an overheated scanner won't pulse")
	await get_tree().process_frame
	check(hud.heat_text().begins_with("OVERHEAT"), "the HUD says so (%s)" % hud.heat_text())
	var mid: int = roundi(heat.overheat_shutdown_s * 0.5 * tick)
	await wait_physics_frames(mid)
	check(heat.is_overheated() and heat.heat < heat.heat_max and heat.heat > 0.0, "the heat bleeds away during the shutdown (%.0f)" % heat.heat)
	await wait_physics_frames(roundi(heat.overheat_shutdown_s * tick) - mid + SPARE_FRAMES)
	check(recovered[0] and heat.can_scan() and is_zero_approx(heat.heat), "after the shutdown the scanner is back, cold")
	check(_player.try_pulse(), "and pulses again")

	# Venting (a battery case on a heat scanner).
	var warm: float = heat.heat
	check(is_equal_approx(heat.vent(warm * 2.0), warm) and is_zero_approx(heat.heat), "vent() takes heat away, never below zero")
	check(is_zero_approx(heat.vent(1.0)), "and does nothing when cold")
