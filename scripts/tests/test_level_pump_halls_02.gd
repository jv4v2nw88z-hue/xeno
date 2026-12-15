extends FloorTest
## Test: Pump halls floor 2 (scenes/levels/pump_halls_02.tscn, made by tools/gen_pump_halls_02.py).
## The shared floor checks (FloorTest: rooms, one loop, spawns, a Mimic and a Listener placed by
## hand, navigation spawn -> keycard -> exit, locked exit, Events.floor_completed), plus the
## "find a keycard" objective: the reader is painted like a pickup and shows its name when a
## pulse touches it, and walking over it takes the card (no noise) and opens the exit.
## Play (F6): the floor with a few Drifters. WASD, Space pulses; the keycard is in the Archive,
## north-west through the Pump hall. F1 shows the meshes.

const PICKUP_LAYER_BIT: int = 1 << 3

var _keycard_noises: int = 0


func _init() -> void:
	floor_id = "pump_halls_02"
	start_room = "Dock"
	room_range = Vector2i(11, 14)
	min_loops = 1
	next_floor = "pump_halls_03"
	placed_enemies = {&"mimic": 1, &"listener": 1}


func _objective_position() -> Vector3:
	return _keycard().global_position


func _complete_objective() -> void:
	var keycard: Keycard = _keycard()
	check(keycard.is_in_group(&"pickup") and keycard.collision_layer == PICKUP_LAYER_BIT,
		"the keycard is painted like a pickup (group pickup, physics layer 4)")
	check(not keycard.is_label_shown(), "its name is hidden until a pulse touches it")
	keycard.on_pulse_hit(keycard.global_position, _player.global_position)
	check(keycard.is_label_shown(), "a pulse hit shows its name")
	await wait_physics_frames(ceili((Data.num("view", "pickup_label_lifetime_s") * PHYSICS_FPS)) + SLACK_FRAMES)
	check(not keycard.is_label_shown(), "and hides it again after view.json pickup_label_lifetime_s")
	Events.noise_made.connect(func(_o: Vector3, _r: float, source: Node) -> void:
		if source is Keycard:
			_keycard_noises += 1)
	_player.global_position = keycard.global_position
	await wait_physics_frames(SETTLE_FRAMES)
	check(not is_instance_valid(keycard) or keycard.taken, "walking over the keycard takes it")
	check(_keycard_noises == 0, "taking the keycard is quiet")


func _keycard() -> Keycard:
	return _first(func(n: Node) -> bool: return n is Keycard) as Keycard
