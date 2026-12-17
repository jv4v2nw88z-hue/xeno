extends XenoTestScene
## Test: Ines Varga's full kit (docs/04-characters.md: survey engineer, scout and map control).
## The hub can pick her; her pulse rules (densest, longest-lasting map, tags only from the second
## sweep) are data; she moves lighter and quicker than WARDEN-7, and her steps, dodge and nail gun are
## quiet. The Survey beacon: she carries beacon_carry, each pulses on its own and draws enemies to
## it, she can pick one back up, and used ones come back in the next new room (reset_recharge;
## this scene has no rooms, so the test calls it).
## Play (F6): you are Ines. Q drops a beacon (x2); stand on one and Q picks it back up.

## Slower than this she counts as stopped; wait at most MAX_STOP_FRAMES for it after the dodge.
const STOPPED_MPS: float = 0.05
const MAX_STOP_FRAMES: int = 180
const PLAYER_SCENE: PackedScene = preload("res://scenes/player/player.tscn")
const DRIFTER_SCENE: PackedScene = preload("res://scenes/enemies/drifter.tscn")
const INES: String = "ines_varga"
const WARDEN: String = "warden_7"
const CHARACTERS: String = "characters"
const SETTLE_FRAMES: int = 10
const WALK_FRAMES: int = 90
const SPARE_FRAMES: int = 3
const QUIET_FRAMES: int = 3
## The Drifter waits this far from the beacon: well inside its noise, outside the Drifter's senses.
const DRIFTER_OFFSET: Vector3 = Vector3(12.0, 0.0, 0.0)
## She steps this far from a beacon to be out of pick-up reach.
const STEP_AWAY: Vector3 = Vector3(0.0, 0.0, 4.0)
const DROP_TOLERANCE_M: float = 0.1

var _player: Player
var _noises: int = 0
var _beacon_pulses: Array[Dictionary] = []


func setup() -> void:
	if not is_headless():
		_player = _spawn(INES)


func run_checks() -> void:
	Events.noise_made.connect(_on_noise_made)
	Events.pulse_emitted.connect(func(origin: Vector3, radius: float, source: Node) -> void:
		if source != null and source.get_parent() is SurveyBeacon:
			_beacon_pulses.append({"origin": origin, "radius": radius}))

	# The hub's character select reaches her (read only: the hub is Agent 5's).
	var chosen: String = GameState.selected_character
	var hub := HubScreen.new()
	var picked: bool = false
	for i: int in Data.entries(CHARACTERS).size():
		if hub.select_character(1) == INES:
			picked = true
			break
	check(picked and hub.character_text().contains(Data.text(CHARACTERS, INES + ".display_name")),
		"the hub's character select can pick her (%s)" % hub.character_text().strip_edges())
	hub.free()
	if not picked:
		GameState.selected_character = INES
	_player = _spawn("")
	await wait_physics_frames(SETTLE_FRAMES)
	GameState.selected_character = chosen
	check(_player.character_id == INES, "and the player that spawns is Ines")

	# Pulse rules (docs/contracts.md "Per-character pulse rules").
	var rules: Dictionary = _player.pulse_rules()
	check(rules.size() == Player.PULSE_RULE_DEFAULTS.size(), "pulse_rules() has all four keys (%s)" % ", ".join(rules.keys()))
	check(rules["density_mult"] > 1.0 and rules["lifetime_mult"] > 1.0,
		"her map is denser (x%.2f) and lasts longer (x%.2f)" % [rules["density_mult"], rules["lifetime_mult"]])
	check(rules["tag_after_pulses"] == 2 and rules["tag_after_pulses"] is int, "her pulse tags enemies only from the second sweep")
	check(is_equal_approx(rules["range_mult"], 1.0), "and keeps the shared range (default filled in)")
	var warden: Dictionary = Player.pulse_rules_for(WARDEN)
	check(warden["range_mult"] > 1.0 and is_equal_approx(warden["density_mult"], 1.0) and warden["tag_after_pulses"] == 1,
		"WARDEN-7 has the longest range (x%.2f), the rest default" % warden["range_mult"])
	check(Player.pulse_rules_for("") == Player.PULSE_RULE_DEFAULTS, "no character: every rule is the shared default")

	# Lighter and quicker than WARDEN-7.
	check(_player.move_speed > Data.num(CHARACTERS, WARDEN + ".move_speed_mps")
		and _player.acceleration > Data.num(CHARACTERS, WARDEN + ".acceleration_mps2"), "she moves faster and turns on a dime")
	check(_player.dodge_cooldown_s < Data.num(CHARACTERS, WARDEN + ".dodge_cooldown_s"), "and dodges again sooner")
	check(_player.max_health < Data.num(CHARACTERS, WARDEN + ".max_health"), "with the lowest health (%.0f)" % _player.max_health)

	# Silence: steps, dodge, and a nail gun quieter than her own pulse.
	Input.action_press(&"move_right")
	await wait_physics_frames(WALK_FRAMES)
	Input.action_release(&"move_right")
	check(_player.footsteps.steps > 0 and _noises == 0, "her steps make no noise (%d steps)" % _player.footsteps.steps)
	check(_player.try_dodge(Vector3.LEFT) and _noises == 0, "nor does her dodge")
	check(_sound_of(_player, "DodgeSound").ends_with("dodge_light.wav") and _sound_of(_player, "HurtSound").ends_with("player_hurt_light.wav"),
		"her dodge and hurt sounds are her own")
	check(_player.gun.noise_radius < _player.emitter.noise_radius
		and _player.gun.noise_radius < Data.num("weapons", "assault_rifle.noise_radius_m"),
		"the nail gun (%.0f m) is quieter than her pulse and the rifle" % _player.gun.noise_radius)
	await wait_physics_frames(ceili(_player.dodge_s * Engine.physics_ticks_per_second) + SPARE_FRAMES)
	# Let her slow to a stop after the dash (the tactical gait has weight).
	var stop_frames: int = 0
	var was_at: Vector3 = _player.global_position + Vector3.ONE
	while _player.global_position.distance_to(was_at) > STOPPED_MPS / Engine.physics_ticks_per_second and stop_frames < MAX_STOP_FRAMES:
		was_at = _player.global_position
		await get_tree().physics_frame
		stop_frames += 1
	await wait_physics_frames(SPARE_FRAMES)

	# The Survey beacon draws enemies to it.
	var abilities: Abilities = _player.abilities
	var carry: int = Data.integer(CHARACTERS, INES + ".beacon_carry")
	check(abilities.beacons_left == carry and abilities.status_text() == "SURVEY BEACON [Q] x%d" % carry,
		"she carries %d beacons (%s)" % [carry, abilities.status_text()])
	var drop_at: Vector3 = _player.global_position
	var drifter := DRIFTER_SCENE.instantiate() as Enemy
	# Placed before it enters the tree, so it never spawns at the origin on top of her and shoves her.
	drifter.position = drop_at + DRIFTER_OFFSET
	add_child(drifter)
	await wait_physics_frames(SETTLE_FRAMES)
	var battery: float = _player.emitter.battery_pct
	check(abilities.try_use() and is_instance_valid(abilities.last_beacon), "Q drops a beacon")
	var first: SurveyBeacon = abilities.last_beacon
	check(first.global_position.distance_to(drop_at) < DROP_TOLERANCE_M, "where she stands")
	check(abilities.beacons_left == carry - 1 and abilities.status_text() == "PICK UP BEACON [Q]",
		"one fewer left, and standing on it offers the pick-up (%s)" % abilities.status_text())
	await wait_physics_frames(SPARE_FRAMES)
	check(_beacon_pulses.size() == 1 and is_equal_approx(_beacon_pulses[0]["radius"], Data.num(CHARACTERS, INES + ".beacon_noise_radius_m"))
		and _beacon_pulses[0]["radius"] > _player.emitter.noise_radius, "it pings at once, louder than her own pulse")
	var heading: Vector3 = drifter.target_position - drop_at
	heading.y = 0.0
	check(drifter.state == Enemy.State.INVESTIGATING and heading.length() < DROP_TOLERANCE_M,
		"a Drifter %.0f m away heads for the beacon, not for her" % DRIFTER_OFFSET.length())
	check(_player.emitter.battery_pct >= battery, "it costs her no battery")
	var rules_b: Dictionary = first.pulse_rules()
	check(is_equal_approx(rules_b["density_mult"], rules["density_mult"]) and rules_b["tag_after_pulses"] == 1,
		"its map is as dense as hers, but it tags on the first ping")
	drifter.queue_free()

	# A second beacon a few metres on; then none left.
	_player.global_position = drop_at + STEP_AWAY
	await wait_physics_frames(SPARE_FRAMES)
	check(abilities.try_use() and abilities.beacons_left == 0, "she drops her second beacon")
	var second: SurveyBeacon = abilities.last_beacon
	_player.global_position = drop_at + STEP_AWAY * 2.0
	await wait_physics_frames(SPARE_FRAMES)
	check(not abilities.is_ready() and abilities.status_text() == "SURVEY BEACON x0 NEXT ROOM",
		"with none left and none in reach the ability waits (%s)" % abilities.status_text())

	# Picking one back up.
	_player.global_position = drop_at
	await wait_physics_frames(SPARE_FRAMES)
	check(abilities.try_use() and abilities.beacons_left == 1 and abilities.beacons_picked_up == 1, "Q beside a beacon picks it back up")
	await wait_physics_frames(SPARE_FRAMES)
	check(not is_instance_valid(first) and is_instance_valid(second), "that beacon is gone; the other keeps pinging")

	# It pings every interval, then dies.
	var interval: float = Data.num(CHARACTERS, INES + ".beacon_pulse_interval_s")
	var pings: int = second.pulses
	await wait_physics_frames(ceili(interval * Engine.physics_ticks_per_second) + SPARE_FRAMES)
	check(second.pulses == pings + 1, "it pings every beacon_pulse_interval_s (%.0f s)" % interval)
	await wait_physics_frames(ceili(second.lifetime_left * Engine.physics_ticks_per_second) + SPARE_FRAMES)
	check(not is_instance_valid(second), "and dies after beacon_lifetime_s (%.0f s)" % Data.num(CHARACTERS, INES + ".beacon_lifetime_s"))

	# Used beacons come back in the next new room, not on a timer.
	check(abilities.beacons_left == 1, "time alone brings no beacon back (%d)" % abilities.beacons_left)
	abilities.reset_recharge()
	check(abilities.beacons_left == carry, "a new room (reset_recharge) refills her beacons (%d of %d)" % [abilities.beacons_left, carry])
	await _quiet_down()


func _on_noise_made(_origin: Vector3, _radius: float, source: Node) -> void:
	if source == _player or (source != null and source.get_parent() == _player):
		_noises += 1


func _spawn(character_id: String) -> Player:
	var player := PLAYER_SCENE.instantiate() as Player
	player.character_id = character_id
	player.name = "Player"
	add_child(player)
	return player


func _sound_of(player: Player, node_name: String) -> String:
	var audio := player.get_node_or_null(node_name) as AudioStreamPlayer
	return audio.stream.resource_path if audio != null and audio.stream != null else ""


## No sound may start after the scene stops its players (XenoTestScene).
func _quiet_down() -> void:
	for enemy: Node in get_tree().get_nodes_in_group(&"enemy"):
		enemy.queue_free()
	_player.footsteps.set_physics_process(false)
	_player.music.set_process(false)
	await wait_physics_frames(QUIET_FRAMES)
