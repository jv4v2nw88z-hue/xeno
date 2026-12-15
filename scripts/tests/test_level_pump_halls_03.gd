extends FloorTest
## Test: Pump halls floor 3 (scenes/levels/pump_halls_03.tscn, made by tools/gen_pump_halls_03.py).
## The shared floor checks (FloorTest: more rooms and loops than floors 1 and 2, spawns, Mimics and
## Listeners placed by hand, navigation spawn -> terminal -> exit, locked exit,
## Events.floor_completed), plus the "extract a log" objective: a terminal with an interact point
## in front of its screen; the prompt shows only inside; letting go resets; a full hold
## (objectives.extract_log.hold_s, longer than the default) extracts the log with a noise.
## Play (F6): the floor with a few Drifters. WASD, Space pulses, hold E at the terminal in the
## Archive hall (north). F1 shows the meshes.

const OBJECTIVE_KEY: String = "objectives.extract_log."

var _noise_radius: float = 0.0


func _init() -> void:
	floor_id = "pump_halls_03"
	start_room = "Intake"
	room_range = Vector2i(15, 20)
	min_loops = 3
	next_floor = "pump_halls_boss"
	placed_enemies = {&"mimic": 3, &"listener": 2}


func _objective_position() -> Vector3:
	return _interact().global_position


func _complete_objective() -> void:
	var interact: InteractPoint = _interact()
	var terminal := _floor.get_node("NavigationRegion3D/Machines/Terminal") as Node3D
	check(terminal != null and terminal.get_meta(&"kit_piece", "") == "terminal"
		and terminal.global_position.distance_to(interact.global_position) < Data.num(DATA_FILE, "interact.radius_m") * 2.0,
		"the interact point stands in front of a terminal")
	Events.noise_made.connect(func(_o: Vector3, radius: float, source: Node) -> void:
		if source is InteractPoint:
			_noise_radius = radius)
	check(not interact.is_player_inside() and not interact.get_node("Prompt").visible, "the prompt is hidden away from the terminal")
	_player.global_position = interact.global_position
	await wait_physics_frames(SETTLE_FRAMES)
	check(interact.is_player_inside() and interact.get_node("Prompt").visible, "standing at the terminal shows the prompt")

	var hold_s: float = Data.num(DATA_FILE, OBJECTIVE_KEY + "hold_s")
	check(hold_s > Data.num(DATA_FILE, "interact.hold_s"), "extracting a log takes longer than the default hold")
	var hold_frames: int = ceili(hold_s * PHYSICS_FPS)
	Input.action_press(&"interact")
	await wait_physics_frames(floori(hold_frames * HALF) + SLACK_FRAMES)
	Input.action_release(&"interact")
	await wait_physics_frames(1)
	check(not interact.done and is_zero_approx(interact.progress), "letting go past the default hold time starts over")

	Input.action_press(&"interact")
	await wait_physics_frames(hold_frames + SLACK_FRAMES)
	Input.action_release(&"interact")
	check(interact.done and interact.objective_id == "extract_log", "holding E extracts the log")
	check(is_equal_approx(_noise_radius, Data.num(DATA_FILE, OBJECTIVE_KEY + "noise_radius_m")),
		"the terminal's chatter is a %.0f m noise" % _noise_radius)


func _interact() -> InteractPoint:
	return _first(func(n: Node) -> bool: return n is InteractPoint) as InteractPoint
