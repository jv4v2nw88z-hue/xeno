extends XenoTestScene
## Test: WARDEN-7's Overclock (docs/04-characters.md): "ability" (Q / LB) gives three pulses in a
## row at no heat cost, once per room: once used it waits for the next new room
## (Abilities.reset_recharge(), called by its RoomTracker; this scene has no rooms, so the test
## calls it). Unused charges lapse after overclock_window_s. It stacks with the Overcharge
## power-up without cancelling it.
## Play (F6): press Q, then Space three times quickly: three pulses, the HEAT bar doesn't move. The
## ability read-out (bottom left) counts the charges, then says NEXT ROOM.

const SETTLE_FRAMES: int = 10
const SPARE_FRAMES: int = 3
const MAX_PULSE_FRAMES: int = 120
## Long enough that a timer recharge, if one came back, would be seen.
const WAIT_S: float = 2.0

@onready var _player: Player = $Player


func setup() -> void:
	_player.sweep.enabled = false


func run_checks() -> void:
	await wait_physics_frames(SETTLE_FRAMES)
	var tick: int = Engine.physics_ticks_per_second
	var heat: ScannerHeat = _player.heat
	var emitter: PulseEmitter = _player.emitter
	var abilities: Abilities = _player.abilities
	var hud := _player.get_node("Hud") as PlayerHud
	var pulses: int = Data.integer("characters", "warden_7.overclock_pulses")
	var fast_cd: float = Data.num("characters", "warden_7.overclock_pulse_cooldown_s")
	check(abilities.kind == Abilities.OVERCLOCK, "WARDEN-7's ability is Overclock")
	check(abilities.is_ready() and abilities.status_text() == "OVERCLOCK READY [Q]", "it starts ready (%s)" % abilities.status_text())

	# The "ability" input starts it.
	Input.action_press(&"ability")
	await get_tree().physics_frame
	Input.action_release(&"ability")
	await get_tree().physics_frame
	check(abilities.overclock_active and heat.free_pulses == pulses, "the ability input starts Overclock with %d free pulses" % pulses)
	check(emitter.overcharged and is_equal_approx(emitter.overcharge_cooldown_s, fast_cd), "pulses cool down in overclock_pulse_cooldown_s (%.1f s)" % fast_cd)
	await get_tree().process_frame
	check(hud.get_node("AbilityLabel").get("text") == "OVERCLOCK x%d" % pulses, "the HUD counts the charges")
	check(not abilities.try_use(), "it can't be started again while running")

	# Three pulses in a row, no heat.
	var fired: int = 0
	var frames: int = 0
	emitter.cooldown_left = 0.0
	while fired < pulses and frames < MAX_PULSE_FRAMES:
		if _player.try_pulse():
			fired += 1
		await get_tree().physics_frame
		frames += 1
	check(fired == pulses, "%d pulses fire in a row (%d)" % [pulses, fired])
	check(frames <= ceili(fast_cd * tick * (pulses - 1)) + pulses + SPARE_FRAMES, "within about %.1f s (%d frames)" % [fast_cd * (pulses - 1), frames])
	check(is_zero_approx(heat.heat), "and add no heat (%.0f)" % heat.heat)
	await get_tree().physics_frame
	check(not abilities.overclock_active and not emitter.overcharged, "Overclock ends when the charges are spent")
	check(not abilities.is_ready() and abilities.spent and abilities.status_text() == "OVERCLOCK NEXT ROOM",
		"and it waits for the next room (%s)" % abilities.status_text())
	emitter.cooldown_left = 0.0
	check(_player.try_pulse() and is_equal_approx(heat.heat, heat.heat_per_pulse), "the next pulse heats again")

	# No timer: it stays spent until a new room, then unused charges lapse.
	await wait_physics_frames(ceili(WAIT_S * tick))
	check(not abilities.is_ready(), "time alone doesn't recharge it (%.0f s later)" % WAIT_S)
	abilities.reset_recharge()
	check(abilities.is_ready(), "a new room (reset_recharge) makes it ready again")
	check(abilities.try_use() and heat.free_pulses == pulses, "started again")
	await wait_physics_frames(ceili(abilities.overclock_window_s * tick) + SPARE_FRAMES)
	check(not abilities.overclock_active and heat.free_pulses == 0, "unused charges lapse after overclock_window_s (%.0f s)" % abilities.overclock_window_s)

	# With the Overcharge power-up running, Overclock ending keeps the power-up's fast pulsing.
	abilities.reset_recharge()
	check(abilities.is_ready(), "reset_recharge() (a new room) makes it ready at once")
	_player.power_ups.start_timed(PowerUps.KIND_OVERCHARGE)
	check(abilities.try_use(), "Overclock during Overcharge")
	abilities._end_overclock()
	check(emitter.overcharged and is_equal_approx(emitter.overcharge_cooldown_s, Data.num("pickups", "overcharge.cooldown_s")),
		"ending Overclock leaves the Overcharge power-up running")

	# No Overclock while overheated.
	heat.add_heat(heat.heat_max)
	abilities.reset_recharge()
	check(not abilities.try_use() and abilities.is_ready(), "an overheated scanner can't Overclock (and the charge isn't spent)")
