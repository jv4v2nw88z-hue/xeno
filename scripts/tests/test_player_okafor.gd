extends XenoTestScene
## Test: Sgt. Okafor's kit (docs/04-characters.md: the hunter; PLACEHOLDER numbers).
## The hub can pick him. His pump shotgun fires a spread of pellets in one shot. His motion tracker
## replaces the lidar: the pulse key pings it, silently, and only enemies that move show (through
## walls); a still enemy shows nothing, and the lidar pulse and focus beam never fire for him. His
## Flare gun lands a flare along his aim that lights the area with silent scans, then burns out.
## Play (F6): you are Okafor. Space pings the tracker, left mouse fires the shotgun, Q fires a flare.

const PLAYER_SCENE: PackedScene = preload("res://scenes/player/player.tscn")
const DRIFTER_SCENE: PackedScene = preload("res://scenes/enemies/drifter.tscn")
const OKAFOR: String = "okafor"
const WARDEN: String = "warden_7"
const CHARACTERS: String = "characters"
const WEAPONS: String = "weapons"
const SETTLE_FRAMES: int = 10
const SPARE_FRAMES: int = 3
const QUIET_FRAMES: int = 3
const WALK_FRAMES: int = 30
## The shotgun's target stands this far along his aim.
const TARGET_DISTANCE_M: float = 2.5
## The tracker's targets: one walking, one standing, both off to his right behind a wall.
const MOVER_OFFSET: Vector3 = Vector3(12.0, 0.0, 4.0)
const STILL_OFFSET: Vector3 = Vector3(12.0, 0.0, -4.0)
const MOVER_GOAL_OFFSET: Vector3 = Vector3(24.0, 0.0, 4.0)
const WALL_OFFSET: Vector3 = Vector3(6.0, 1.5, 0.0)
const WALL_SIZE: Vector3 = Vector3(0.5, 3.0, 20.0)
const FAR_OFFSET: Vector3 = Vector3(-27.0, 0.0, 0.0)
const SHORT_LIFETIME_S: float = 1.0
const LAND_TOLERANCE_M: float = 0.5

var _player: Player
var _noises: Array[float] = []
var _pulses: int = 0
var _tagged: Array[Node3D] = []


func setup() -> void:
	if not is_headless():
		_player = _spawn(OKAFOR)


func run_checks() -> void:
	Events.noise_made.connect(_on_noise_made)
	Events.pulse_emitted.connect(func(_o: Vector3, _r: float, _s: Node) -> void: _pulses += 1)
	Events.enemy_tagged.connect(func(enemy: Node3D, _d: float) -> void: _tagged.append(enemy))

	# The hub's character select reaches him.
	var chosen: String = GameState.selected_character
	var hub := HubScreen.new()
	var picked: bool = false
	for i: int in Data.entries(CHARACTERS).size():
		if hub.select_character(1) == OKAFOR:
			picked = true
			break
	check(picked and hub.character_text().contains(Data.text(CHARACTERS, OKAFOR + ".display_name")),
		"the hub's character select can pick him (%s)" % hub.character_text().strip_edges())
	hub.free()
	if not picked:
		GameState.selected_character = OKAFOR
	_player = _spawn("")
	await wait_physics_frames(SETTLE_FRAMES)
	GameState.selected_character = chosen
	check(_player.character_id == OKAFOR, "and the player that spawns is Okafor")
	check(_player.max_health > Data.num(CHARACTERS, WARDEN + ".max_health") * 0.5, "he has a soldier's health (%.0f)" % _player.max_health)

	# The pump shotgun: one shot, a spread of pellets.
	var gun: Gun = _player.gun
	var pellets: int = Data.integer(WEAPONS, "pump_shotgun.pellets")
	check(gun.pellets == pellets and pellets > 1, "he carries the pump shotgun: %d pellets a shot" % gun.pellets)
	var forward: Vector3 = -gun.global_basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var target := DRIFTER_SCENE.instantiate() as Enemy
	add_child(target)
	target.global_position = _player.global_position + forward * TARGET_DISTANCE_M
	await wait_physics_frames(SPARE_FRAMES)
	var health: float = target.health
	_noises.clear()
	check(gun.try_fire(), "he fires")
	check(gun.last_pellet_hits > 1, "several pellets of one shot hit a Drifter %.1f m away (%d of %d)" % [TARGET_DISTANCE_M, gun.last_pellet_hits, pellets])
	check(target.dead or is_equal_approx(health - target.health, gun.damage * gun.last_pellet_hits),
		"each pellet hurts it (%.0f damage)" % (health - target.health))
	check(_noises.size() == 1, "one shot is one noise, however many pellets")
	await wait_physics_frames(SPARE_FRAMES)
	if is_instance_valid(target):
		target.queue_free()

	# The motion tracker replaces the lidar.
	var tracker: MotionTracker = _player.tracker
	check(tracker != null and PulseEmitter.find_scanner_power(_player) == tracker, "his scanner is the motion tracker")
	check(not _player.emitter.can_pulse() and not _player.emitter.try_pulse(), "the lidar pulse never fires for him")
	var beam := _player.get_node_or_null("FocusBeam") as FocusBeam
	check(beam != null and not beam.can_fire(), "nor does the focus beam")
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = WALL_SIZE
	shape.shape = box
	wall.add_child(shape)
	add_child(wall)
	wall.global_position = _player.global_position + WALL_OFFSET
	var mover := DRIFTER_SCENE.instantiate() as Enemy
	var still := DRIFTER_SCENE.instantiate() as Enemy
	add_child(mover)
	add_child(still)
	mover.global_position = _player.global_position + MOVER_OFFSET
	still.global_position = _player.global_position + STILL_OFFSET
	# It stays put whatever it hears: an ambusher holding still.
	still.set_physics_process(false)
	await wait_physics_frames(SPARE_FRAMES)
	mover.alert_to(_player.global_position + MOVER_GOAL_OFFSET)
	await wait_physics_frames(WALK_FRAMES)
	check(tracker.is_moving(mover) and not tracker.is_moving(still), "one Drifter walks, one stands still")
	_noises.clear()
	_pulses = 0
	_tagged.clear()
	var run_state: GameState.RunState = GameState.run_state
	GameState.run_state = GameState.RunState.RUNNING
	var scans_before: int = GameState.run_pulses
	check(_player.try_pulse() and tracker.pings == 1, "the pulse key pings the tracker")
	check(GameState.run_pulses == scans_before + 1, "the run counts the ping as a scan (SCANS on the summary)")
	GameState.run_pulses = scans_before
	GameState.run_state = run_state
	check(tracker.last_found.has(mover) and _tagged.has(mover), "the walking Drifter shows (tagged), behind a wall")
	check(not tracker.last_found.has(still) and not _tagged.has(still), "the still one shows nothing")
	check(_noises.is_empty() and _pulses == 0, "the ping is silent: no noise, no pulse")
	check(not _player.try_pulse() and tracker.status_text().begins_with("TRACKER "), "then it cools down (%s)" % tracker.status_text())
	await wait_physics_frames(ceili(tracker.cooldown_s * Engine.physics_ticks_per_second) + SPARE_FRAMES)
	check(tracker.is_ready(), "and is ready again after tracker_cooldown_s")
	mover.queue_free()
	still.queue_free()
	wall.queue_free()

	# The Flare gun: a flare along his aim that lights the area silently, then burns out.
	_player.global_position += FAR_OFFSET
	await wait_physics_frames(SPARE_FRAMES)
	var abilities: Abilities = _player.abilities
	check(abilities.kind == Abilities.FLARE_GUN and abilities.status_text() == "FLARE GUN READY [Q]", "his ability is the flare gun (%s)" % abilities.status_text())
	var from: Vector3 = _player.global_position
	_noises.clear()
	_pulses = 0
	check(abilities.try_use() and is_instance_valid(abilities.last_flare), "Q fires a flare")
	var flare: Flare = abilities.last_flare
	var landed: Vector3 = flare.global_position - from
	landed.y = 0.0
	var flight: float = Data.num(CHARACTERS, OKAFOR + ".flare_range_m")
	check(absf(landed.length() - flight) < LAND_TOLERANCE_M and landed.normalized().dot(_player.aim_direction) > 0.99,
		"it flies flare_range_m (%.0f m) along his aim with nothing in the way (%.1f m)" % [flight, landed.length()])
	check(_noises.size() == 1 and is_equal_approx(_noises[0], Data.num(CHARACTERS, OKAFOR + ".flare_noise_radius_m")),
		"the shot is a noise of flare_noise_radius_m")
	check(not abilities.is_ready(), "then the flare gun recharges")
	await wait_physics_frames(SPARE_FRAMES)
	check(flare.scans >= 1 and is_equal_approx(flare.emitter.range_m, Data.num(CHARACTERS, OKAFOR + ".flare_radius_m")),
		"the flare lights flare_radius_m around it with a scan")
	check(_pulses == 0 and _noises.size() == 1, "and nothing hears its light")
	var scans: int = flare.scans
	await wait_physics_frames(ceili(Data.num(CHARACTERS, OKAFOR + ".flare_interval_s") * Engine.physics_ticks_per_second) * 2 + SPARE_FRAMES)
	check(flare.scans > scans, "it keeps lighting while it burns (%d scans)" % flare.scans)
	flare.lifetime_left = SHORT_LIFETIME_S
	await wait_physics_frames(ceili(SHORT_LIFETIME_S * Engine.physics_ticks_per_second) + SPARE_FRAMES)
	check(not is_instance_valid(flare), "and it burns out after its lifetime")
	await _quiet_down()


func _on_noise_made(_origin: Vector3, radius: float, source: Node) -> void:
	if source == _player or (source != null and source.get_parent() == _player) \
			or (source != null and _player != null and _player.is_ancestor_of(source)):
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
	await wait_physics_frames(QUIET_FRAMES)
