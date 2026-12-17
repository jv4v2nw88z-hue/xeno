extends XenoTestScene
## Test: characters are data (docs/04-characters.md, data/characters.json). The player takes the
## character picked in the hub (GameState.selected_character) or its own character_id. WARDEN-7
## runs on heat with an assault rifle and Overclock; Ines Varga (a stub) runs on battery with a quiet
## nail gun, quiet steps, the lowest health and the Survey beacon, which pulses on its own and draws
## enemies to it.
## Play (F6): you are Ines. Q drops a beacon; walk away and watch it map the room every 3 s.

const PLAYER_SCENE: PackedScene = preload("res://scenes/player/player.tscn")
const BATTERY_SCENE: PackedScene = preload("res://scenes/pickups/battery.tscn")
const INES: String = "ines_varga"
const WARDEN: String = "warden_7"
const SETTLE_FRAMES: int = 10
const WALK_FRAMES: int = 90
const LOW_BATTERY: float = 20.0
const WALK_AWAY_M: float = 6.0

var _player: Player
var _noises: int = 0


func setup() -> void:
	# Played by hand: you are Ines (headless, the checks spawn their own players).
	if not is_headless():
		_player = _spawn(INES)


func run_checks() -> void:
	Events.noise_made.connect(func(_o: Vector3, _r: float, source: Node) -> void:
		if source == _player:
			_noises += 1)

	# Every character in the data file is a section with what the player needs.
	var roster: Array[String] = []
	for key: String in _character_keys():
		roster.append(key)
	check(roster.has(WARDEN) and roster.has(INES), "data/characters.json lists WARDEN-7 and Ines Varga (%s)" % ", ".join(roster))

	# The hub's choice picks the character.
	var chosen: String = GameState.selected_character
	GameState.selected_character = INES
	_player = _spawn("")
	await wait_physics_frames(SETTLE_FRAMES)
	GameState.selected_character = chosen
	check(_player.character_id == INES, "a player with no character_id takes GameState.selected_character")

	# Ines: battery, not heat.
	var emitter: PulseEmitter = _player.emitter
	check(_player.heat == null and get_tree().get_nodes_in_group(ScannerHeat.GROUP).is_empty(), "Ines has no heat scanner")
	var battery: float = emitter.battery_pct
	check(_player.try_pulse() and is_equal_approx(battery - emitter.battery_pct, emitter.battery_cost), "her pulse costs battery_per_pulse_pct")
	check(is_equal_approx(_player.max_health, Data.num("characters", INES + ".max_health"))
		and _player.max_health < Data.num("characters", WARDEN + ".max_health"), "she has the lowest health (%.0f)" % _player.max_health)
	check(_player.gun.weapon_id == "nail_gun", "she starts with the nail gun")
	check(_player.gun.noise_radius < Data.num("weapons", "assault_rifle.noise_radius_m"), "which is quieter than the rifle (%.0f m)" % _player.gun.noise_radius)
	var shot := _player.gun.get_node("ShotSound") as AudioStreamPlayer
	var rand := shot.stream as AudioStreamRandomizer
	check(rand != null and rand.streams_count == 3 and rand.get_stream(0).resource_path.ends_with("nail_gun_1.wav"),
		"and has its own sounds")

	# A battery case fills her battery (WARDEN-7's vents heat: test_pickups).
	var case := BATTERY_SCENE.instantiate() as Pickup
	add_child(case)
	case.global_position = _player.global_position + Vector3(WALK_AWAY_M * 2.0, 0.0, 0.0)
	emitter.battery_pct = LOW_BATTERY
	check(case.try_collect(_player) and is_equal_approx(emitter.battery_pct, LOW_BATTERY + Data.num("pickups", "battery.amount")),
		"a battery case adds battery.amount to her battery")

	# Quiet steps.
	Input.action_press(&"move_right")
	await wait_physics_frames(WALK_FRAMES)
	Input.action_release(&"move_right")
	check(_player.footsteps.steps > 0 and _noises == 0, "her steps make no noise (%d steps)" % _player.footsteps.steps)

	# Her ability (the whole kit: test_player_ines).
	check(_player.abilities.kind == Abilities.SURVEY_BEACON, "her ability is the Survey beacon")

	# WARDEN-7 from the same scene, by character_id.
	_player.queue_free()
	await get_tree().process_frame
	_player = _spawn(WARDEN)
	await wait_physics_frames(SETTLE_FRAMES)
	check(_player.heat != null and _player.gun.weapon_id == "assault_rifle" and _player.abilities.kind == Abilities.OVERCLOCK,
		"character_id = warden_7 gives heat, the rifle and Overclock")
	_player.footsteps.set_physics_process(false)


func _spawn(character_id: String) -> Player:
	var player := PLAYER_SCENE.instantiate() as Player
	player.character_id = character_id
	player.name = "Player"
	add_child(player)
	return player


## The playable characters: every top-level key of data/characters.json not starting with "_".
func _character_keys() -> Array[String]:
	var keys: Array[String] = []
	var file := FileAccess.open("res://data/characters.json", FileAccess.READ)
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if parsed is Dictionary:
		for key: String in (parsed as Dictionary).keys():
			if not key.begins_with("_"):
				keys.append(key)
	return keys
