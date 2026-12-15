extends XenoTestScene
## Test: the final look (VisualFx, data/fx.json). One VisualFx per scene sets glow and fog on the
## floor's environment, grades the screen (PostFx) and reacts to hits, rings every scan's wave front,
## lights the real room around a flare (LitLayer: lit copies of the unseen stand-ins, on the seen
## layer only, cut off at the light's reach), flashes and sparks on gunfire, and leaves a red burst
## and a ghost imprint where an enemy dies.
## Play (F6): grey box with a Drifter east of you. F: drop a flare at your feet (the room shows in
## warm light around it). Shoot the Drifter (left mouse, aim at it) for the muzzle flash, sparks and,
## when it dies, the burst and its ghost outline. Scan (right mouse or Space) for the wave front.

const SETTLE_FRAMES: int = 10
const FX_FRAMES: int = 20
const MAX_KILL_FRAMES: int = 240
const FLARE_KEY: Key = KEY_F
const FLARE_RANGE_M: float = 8.0
const LAYER_SEEN: int = 1 << 0
const LAYER_UNSEEN: int = 1 << 1

var _flare: PulseEmitter

@onready var _level: GreyBoxLevel = $GreyBox01
@onready var _player: Player = $Player
@onready var _drifter: Drifter = $Drifter
@onready var _cloud: PointCloud = $PointCloud


func setup() -> void:
	_player.global_position = _level.get_spawn("PlayerSpawn")
	_drifter.global_position = _player.global_position + Vector3(4.0, 0.0, 0.0)


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and key.keycode == FLARE_KEY:
		_drop_flare(_player.global_position)


func _drop_flare(pos: Vector3) -> PulseEmitter:
	if _flare == null or not is_instance_valid(_flare):
		_flare = PulseEmitter.new()
		_flare.name = "FlareLight"
		_flare.silent = true
		_flare.uses_battery = false
		_flare.ignore_cooldown = true
		add_child(_flare)
		_flare.range_m = FLARE_RANGE_M
	_flare.global_position = pos
	_flare.try_pulse()
	return _flare


func run_checks() -> void:
	await wait_physics_frames(SETTLE_FRAMES)
	var all_fx: Array[Node] = get_tree().get_nodes_in_group(VisualFx.GROUP)
	check(all_fx.size() == 1, "one VisualFx in the scene (%d)" % all_fx.size())
	if all_fx.is_empty():
		return
	var fx: VisualFx = all_fx[0]
	check(fx.post != null and fx.lit != null and fx.waves != null and fx.combat != null,
		"it carries the post grade, the lit layer, the wave fronts and the combat effects")

	# Environment: glow and fog on, the background still black.
	var env: Environment = get_viewport().find_world_3d().environment
	check(fx.environments_applied > 0 and env != null, "the floor's environment was set up")
	if env != null:
		check(env.glow_enabled == Data.flag("fx", "environment.glow_enabled"), "glow follows data/fx.json")
		check(env.background_color.v <= 0.0 or env.background_mode != Environment.BG_COLOR, "the background stays black")

	# Post: a hit flashes the screen and fades.
	var hits: int = fx.post.hits_seen
	Events.player_damaged.emit(1.0, _player.health, _player.global_position + Vector3.RIGHT)
	await get_tree().process_frame
	check(fx.post.hits_seen == hits + 1 and fx.post.hit > 0.0, "a hit flashes the screen (%.2f)" % fx.post.hit)
	await wait_physics_frames(ceili(Data.num("fx", "post.hit_s") * Engine.physics_ticks_per_second) + SETTLE_FRAMES)
	check(fx.post.hit <= 0.0, "the hit flash fades")

	# Wave front: a scan starts a ring.
	var rings: int = fx.waves.started
	var scanner: PulseEmitter = null
	for node: Node in _player.find_children("*", "PulseEmitter", true, false):
		var emitter := node as PulseEmitter
		if not emitter.silent:
			scanner = emitter
			break
	check(scanner != null and scanner.try_pulse(), "the player's scanner pulses")
	await get_tree().process_frame
	check(fx.waves.started == rings + 1 and fx.waves.live_rings() > 0, "the scan rings its wave front")

	# Lit moment: a flare lights the room around it.
	var moments: int = fx.lit.moments_started
	var flare: PulseEmitter = _drop_flare(_player.global_position + Vector3(-1.0, 0.3, 0.0))
	await wait_physics_frames(FX_FRAMES)
	var moment: LitMoment = fx.lit.moment_for(flare)
	check(fx.lit.moments_started == moments + 1 and moment != null, "the flare starts a lit moment")
	if moment != null:
		check(moment.light != null and moment.light.omni_range > FLARE_RANGE_M, "with a real light reaching past the flare's ring")
		check(moment.strength > 0.0, "fading in (%.2f)" % moment.strength)
		check(moment.copies.size() > 0, "the stand-ins in reach show as lit copies (%d)" % moment.copies.size())
		var only_seen: bool = true
		var never_black: bool = true
		for copy: MeshInstance3D in moment.copies:
			if copy.layers & LAYER_UNSEEN or not copy.layers & LAYER_SEEN:
				only_seen = false
			if LitLayer.is_stand_in_material(copy.material_override):
				never_black = false
		check(only_seen, "every lit copy is on the seen layer only")
		check(never_black, "no lit copy uses the black stand-in material")
		var builds: int = moment.builds
		_drop_flare(flare.global_position)
		await get_tree().process_frame
		check(fx.lit.moments_started == moments + 1 and moment.builds == builds,
			"a second pulse from the same flare refreshes the moment instead of making another")

	# Gunfire: muzzle flash light, sparks on the hit, and on the kill a burst and an imprint.
	var shots: int = fx.combat.shots_seen
	var sparks: int = fx.combat.sparks_fired
	Input.action_press(&"aim_right")
	await wait_physics_frames(SETTLE_FRAMES)
	var gun: Gun = _player.gun
	check(gun.try_fire(), "a shot fires at the Drifter")
	await get_tree().process_frame
	check(fx.combat.shots_seen == shots + 1, "the shot is seen by the combat effects")
	check(fx.combat.sparks_fired == sparks + 1, "the hit throws sparks")
	check(fx.lit.moment_for(gun) != null, "the muzzle flash lights the room for a moment")
	var deaths: int = fx.combat.deaths_seen
	var imprints: int = fx.combat.imprints_written
	var frames: int = 0
	while is_instance_valid(_drifter) and _drifter.health > 0.0 and frames < MAX_KILL_FRAMES:
		gun.try_fire()
		await get_tree().physics_frame
		frames += 1
	Input.action_release(&"aim_right")
	await get_tree().process_frame
	check(fx.combat.deaths_seen == deaths + 1, "the kill is seen by the combat effects")
	check(fx.combat.imprints_written > imprints, "the dead Drifter leaves a ghost imprint in the cloud")

	# The flare goes out: its light fades and frees.
	flare.queue_free()
	var hold: float = Data.num("fx", "lit.flare.fade_out_s") + Data.num("fx", "lit.flare.hold_s")
	await wait_physics_frames(ceili(hold * Engine.physics_ticks_per_second) + FX_FRAMES)
	check(fx.lit.live_moments().all(func(m: LitMoment) -> bool: return m.kind != "flare"), "no flare light is left")
