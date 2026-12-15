extends XenoTestScene
## Test: Subject 9's kit (docs/04-characters.md: the wild card; PLACEHOLDER numbers).
## The hub can pick her. Echolocation: her pulse (her shout) costs no battery, and every gunshot is
## a pulse too, at most one per echo_min_interval_s. Her pulse rules are her own (shorter, sparser,
## quicker to fade). Scream: one big pulse past her usual range, a loud noise, and every enemy close
## by is stunned (stands still, its wind-up cancelled), bosses aside. Her weakness: at low health
## her heartbeat is a noise enemies hear.
## Play (F6): you are Subject 9. Space shouts, left mouse fires (each shot echoes), Q screams.

const PLAYER_SCENE: PackedScene = preload("res://scenes/player/player.tscn")
const DRIFTER_SCENE: PackedScene = preload("res://scenes/enemies/drifter.tscn")
const SUBJECT_9: String = "subject_9"
const CHARACTERS: String = "characters"
const SETTLE_FRAMES: int = 10
const SPARE_FRAMES: int = 3
const QUIET_FRAMES: int = 3
## Drifters for the Scream: one close (inside the stun radius), one far (outside it).
const NEAR_OFFSET: Vector3 = Vector3(3.0, 0.0, 0.0)
const FAR_OFFSET: Vector3 = Vector3(-20.0, 0.0, 0.0)
const NEAR_GOAL_OFFSET: Vector3 = Vector3(6.0, 0.0, 6.0)
const WALK_FRAMES: int = 20
## Health she is left with to hear her heart, and healed back to.
const LOW_HEALTH_FRACTION: float = 0.2
const STILL_SPEED_MPS: float = 0.05

var _player: Player
var _noises: Array[float] = []
var _pulses: int = 0
var _heart: int = 0


func setup() -> void:
	if not is_headless():
		_player = _spawn(SUBJECT_9)


func run_checks() -> void:
	Events.noise_made.connect(_on_noise_made)
	Events.pulse_emitted.connect(func(_o: Vector3, _r: float, source: Node) -> void:
		if source == _player.emitter:
			_pulses += 1)

	# The hub's character select reaches her.
	var chosen: String = GameState.selected_character
	var hub := HubScreen.new()
	var picked: bool = false
	for i: int in Data.entries(CHARACTERS).size():
		if hub.select_character(1) == SUBJECT_9:
			picked = true
			break
	check(picked and hub.character_text().contains(Data.text(CHARACTERS, SUBJECT_9 + ".display_name")),
		"the hub's character select can pick her (%s)" % hub.character_text().strip_edges())
	hub.free()
	if not picked:
		GameState.selected_character = SUBJECT_9
	_player = _spawn("")
	await wait_physics_frames(SETTLE_FRAMES)
	GameState.selected_character = chosen
	check(_player.character_id == SUBJECT_9, "and the player that spawns is Subject 9")
	check(_player.gun.weapon_id == "bolt_pistol", "she carries the bolt pistol")

	# Pulse rules.
	var rules: Dictionary = _player.pulse_rules()
	check(rules["range_mult"] < 1.0 and rules["density_mult"] < 1.0 and rules["lifetime_mult"] < 1.0,
		"her echoes reach less far (x%.2f), sparser (x%.2f) and fade sooner (x%.2f)" % [rules["range_mult"], rules["density_mult"], rules["lifetime_mult"]])

	# Echolocation: a free pulse.
	var echo: Echolocation = _player.echo
	check(echo != null and PulseEmitter.find_scanner_power(_player) == echo, "her scanner is echolocation")
	var battery: float = _player.emitter.battery_pct
	check(_player.try_pulse() and _pulses == 1, "the pulse key shouts: a pulse")
	check(is_equal_approx(_player.emitter.battery_pct, battery), "that costs no battery")
	var normal_range: float = _player.emitter.pulse_range_m
	await wait_physics_frames(ceili(echo.min_interval_s * Engine.physics_ticks_per_second) + SPARE_FRAMES)

	# Every gunshot is a pulse, skipping the cooldown but not too often.
	_pulses = 0
	var gun: Gun = _player.gun
	_player.emitter.cooldown_left = _player.emitter.cooldown_s
	check(gun.try_fire() and _pulses == 1 and echo.gunshot_echoes == 1, "a gunshot is a pulse too, even in the pulse cooldown")
	await wait_physics_frames(ceili(gun.fire_interval * Engine.physics_ticks_per_second) + 1)
	if gun.fire_interval < echo.min_interval_s:
		check(gun.try_fire() and _pulses == 1, "a second shot within echo_min_interval_s makes no echo")
	await wait_physics_frames(ceili(echo.min_interval_s * Engine.physics_ticks_per_second) + SPARE_FRAMES)
	check(gun.try_fire() and _pulses == 2 and echo.gunshot_echoes == 2, "after echo_min_interval_s the next shot echoes again")
	check(is_equal_approx(_player.emitter.battery_pct, battery), "and none of them cost battery")

	# Scream.
	var near := DRIFTER_SCENE.instantiate() as Enemy
	var far := DRIFTER_SCENE.instantiate() as Enemy
	add_child(near)
	add_child(far)
	near.global_position = _player.global_position + NEAR_OFFSET
	far.global_position = _player.global_position + FAR_OFFSET
	await wait_physics_frames(SPARE_FRAMES)
	near.alert_to(_player.global_position + NEAR_GOAL_OFFSET)
	await wait_physics_frames(WALK_FRAMES)
	var abilities: Abilities = _player.abilities
	check(abilities.kind == Abilities.SCREAM and abilities.status_text() == "SCREAM READY [Q]", "her ability is the Scream (%s)" % abilities.status_text())
	_noises.clear()
	_pulses = 0
	_player.emitter.cooldown_left = _player.emitter.cooldown_s
	check(abilities.try_use() and _pulses == 1, "Q screams: a pulse, even in the pulse cooldown")
	check(_player.emitter.pulse_range_m > normal_range * 1.5,
		"that reaches far past her shout (%.0f m against %.0f m)" % [_player.emitter.pulse_range_m, normal_range])
	check(_noises.has(Data.num(CHARACTERS, SUBJECT_9 + ".scream_noise_radius_m")), "and is a loud noise (scream_noise_radius_m)")
	check(abilities.last_stunned == 1 and near.stun_left > 0.0 and far.stun_left == 0.0,
		"the Drifter inside scream_stun_radius_m is stunned, the far one is not")
	await wait_physics_frames(SPARE_FRAMES * 3)
	var flat: Vector3 = near.velocity
	flat.y = 0.0
	check(flat.length() < STILL_SPEED_MPS, "the stunned one stands still (%.2f m/s)" % flat.length())
	check(_player.pulse_range_boost == 1.0, "her next pulse is back to its usual range")
	check(not abilities.is_ready(), "then the Scream recharges")
	var boss_like := DRIFTER_SCENE.instantiate() as Enemy
	add_child(boss_like)
	boss_like.add_to_group(&"boss")
	check(not boss_like.on_stun(1.0), "a boss shrugs a stun off")
	boss_like.queue_free()
	near.stun_left = 0.0
	near.queue_free()
	far.queue_free()

	# Heartbeat.
	var heart: Heartbeat = _player.heartbeat
	check(heart != null and not heart.is_audible(), "at full health her heart is quiet")
	_heart = 0
	await wait_physics_frames(ceili(heart.interval_s * Engine.physics_ticks_per_second) + SPARE_FRAMES)
	check(_heart == 0, "no heartbeat noise")
	_player.health = _player.max_health * LOW_HEALTH_FRACTION
	await wait_physics_frames(SPARE_FRAMES)
	check(heart.is_audible() and _heart == 1, "at %.0f%% health her heart is a noise enemies can hear" % (LOW_HEALTH_FRACTION * 100.0))
	check(heart.current_interval() < heart.interval_s, "and beats faster the lower she gets (%.2f s)" % heart.current_interval())
	await wait_physics_frames(ceili(heart.current_interval() * Engine.physics_ticks_per_second) + SPARE_FRAMES)
	check(_heart == 2, "beat after beat")
	_player.health = _player.max_health
	await wait_physics_frames(ceili(heart.interval_s * Engine.physics_ticks_per_second) + SPARE_FRAMES)
	check(_heart == 2 and not heart.is_audible(), "healed, it goes quiet")
	await _quiet_down()


func _on_noise_made(_origin: Vector3, radius: float, source: Node) -> void:
	if source is Heartbeat:
		_heart += 1
		return
	if source == _player or (source != null and _player != null and _player.is_ancestor_of(source)):
		_noises.append(radius)


func _spawn(character_id: String) -> Player:
	var player := PLAYER_SCENE.instantiate() as Player
	player.character_id = character_id
	player.name = "Player"
	add_child(player)
	return player


## No sound may start after the scene stops its players (XenoTestScene).
func _quiet_down() -> void:
	for enemy: Node in get_tree().get_nodes_in_group(&"enemy"):
		enemy.queue_free()
	_player.footsteps.set_physics_process(false)
	_player.music.set_process(false)
	_player.heartbeat.set_physics_process(false)
	await wait_physics_frames(QUIET_FRAMES)
