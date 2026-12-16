extends XenoTestScene
## Test: hand flares (HandFlares, HandFlare; docs/03 "Light is rare", docs/05 Sponge). Every
## character starts a run with start_carried flares, picks more up (kind "flare", up to max_carried)
## and throws one along the aim with throw_flare (F / D-pad down). It flies a low arc, lands throw_m
## away or just short of a wall with a small noise, then burns: silent light rings that tag enemies
## (a Sponge too) and a sputtering sodium lit moment, until it burns out. The HUD shows the count.
## Play (F6): you stand in grey box room A with one flare. Aim with the mouse and press F (or D-pad
## down) to throw it; walk onto more flares from the pickups to carry up to three.

const SETTLE_FRAMES: int = 10
const SPARE_FRAMES: int = 3
const FILE: String = "pickups"
const KEY: String = "flare."
const DIRECTIONS: int = 16
const DISTANCE_TOLERANCE_M: float = 0.15
## The Sponge waits this far from the landing spot, inside the light.
const SPONGE_FROM_LANDING_M: float = 3.0
const SHORT_LIFETIME_S: float = 0.1
const KEY_F: int = 70
const DPAD_DOWN: int = 12

var _noises: Array[Array] = []
var _landed: Array[Vector3] = []
var _thrown: int = 0
var _tagged: Array[Node] = []

@onready var _level: GreyBoxLevel = $GreyBox01
@onready var _player: Player = $Player
@onready var _sponge: Sponge = $Sponge


func setup() -> void:
	_player.sweep.enabled = false
	_player.global_position = _level.get_spawn("PlayerSpawn")


func run_checks() -> void:
	await wait_physics_frames(SETTLE_FRAMES)
	var flares: HandFlares = _player.hand_flares
	var hud := _player.get_node("Hud") as PlayerHud
	var tick: int = Engine.physics_ticks_per_second
	Events.noise_made.connect(func(o: Vector3, r: float, source: Node) -> void: _noises.append([o, r, source]))
	Events.flare_landed.connect(func(p: Vector3) -> void: _landed.append(p))
	Events.flare_thrown.connect(func(_f: Vector3, _t: Vector3) -> void: _thrown += 1)
	Events.enemy_tagged.connect(func(enemy: Node3D, _d: float) -> void: _tagged.append(enemy))

	# --- Carrying.
	var start: int = Data.integer(FILE, KEY + "start_carried")
	var cap: int = Data.integer(FILE, KEY + "max_carried")
	check(flares != null and flares.carried == start, "every character starts with start_carried flares (%d)" % start)
	check(hud.flare_text() == "FLARE x%d  [F]" % start, "the HUD shows the count (%s)" % hud.flare_text())
	check(InputMap.has_action(HandFlares.ACTION) and _has_key(KEY_F) and _has_button(DPAD_DOWN),
		"throw_flare is on F and the D-pad down")
	var pickup := $FlarePickup as Pickup
	check(pickup.try_collect(_player) and flares.carried == start + 1, "a flare pickup adds one")
	flares.add(cap)
	check(flares.carried == cap, "never more than max_carried (%d)" % cap)
	check(RunSave._capture_player(_player).get("flares", -1) == cap, "the count is saved between floors")

	# --- A throw into the open: an arc to throw_m, a small noise on landing, then light.
	var space: PhysicsDirectSpaceState3D = _player.get_world_3d().direct_space_state
	var open_dir: Vector3 = _direction(space, false)
	var wall_dir: Vector3 = _direction(space, true)
	check(open_dir != Vector3.ZERO and wall_dir != Vector3.ZERO, "the room has an open direction and a wall in reach")
	var throw_m: float = Data.num(FILE, KEY + "throw_m")
	var noises_before: int = _noises.size()
	var flare: HandFlare = flares.throw(open_dir)
	check(flare != null and flares.carried == cap - 1 and _thrown == 1, "F throws one")
	check(_noises.size() == noises_before, "throwing makes no noise")
	check(flares.throw(open_dir) == null, "one throw per throw_cooldown_s")
	var flight_frames: int = ceili(flare.flight_s * tick)
	await wait_physics_frames(maxi(flight_frames / 2, 1))
	check(not flare.landed and flare.global_position.y > _player.global_position.y + Data.num(FILE, KEY + "throw_height_m"),
		"it flies in an arc above hand height (%.2f m up)" % (flare.global_position.y - _player.global_position.y))
	check(flare.scans == 0, "it lights nothing in flight")
	await wait_physics_frames(flight_frames - flight_frames / 2 + SPARE_FRAMES)
	var flat := Vector2(flare.global_position.x - _player.global_position.x, flare.global_position.z - _player.global_position.z)
	check(flare.landed and absf(flat.length() - throw_m) < DISTANCE_TOLERANCE_M,
		"it lands throw_m (%.0f m) along the aim with nothing in the way (%.2f m)" % [throw_m, flat.length()])
	check(_landed.size() == 1 and _noises.size() == noises_before + 1 and _noises[-1][2] == flare
		and is_equal_approx(_noises[-1][1], Data.num(FILE, KEY + "land_noise_radius_m")),
		"the landing is one noise of land_noise_radius_m")
	check(flare.emitter.silent and flare.scans >= 1 and is_equal_approx(flare.emitter.range_m, Data.num(FILE, KEY + "radius_m")),
		"then it lights radius_m around it with a silent scan")
	var lit: LitLayer = get_tree().get_first_node_in_group(LitLayer.GROUP) as LitLayer
	var moment: LitMoment = lit.moment_for(flare.emitter) if lit != null else null
	check(moment != null and moment.kind == "hand_flare", "and a sputtering sodium lit moment (fx.json lit.hand_flare)")
	check((flare.get_node("BurnSound") as AudioStreamPlayer3D).playing, "it hisses while it burns")

	# --- The Sponge: soaks up pulses, but the flare's light shows it.
	# On the clear line back towards the player, so no wall stands between it and the flare.
	_sponge.global_position = flare.target - open_dir * SPONGE_FROM_LANDING_M
	_tagged.clear()
	var scans: int = flare.scans
	await wait_physics_frames(ceili(Data.num(FILE, KEY + "interval_s") * tick) * 3 + SPARE_FRAMES)
	check(flare.scans > scans, "it keeps lighting while it burns (%d scans)" % flare.scans)
	check(_tagged.has(_sponge), "its light shows a Sponge (tagged red)")

	# --- Into a wall: it stops just short.
	await wait_physics_frames(ceili(Data.num(FILE, KEY + "throw_cooldown_s") * tick) + SPARE_FRAMES)
	var expected: Vector3 = flares.landing_point(wall_dir)
	var short_flare: HandFlare = flares.throw(wall_dir)
	await wait_physics_frames(ceili(short_flare.flight_s * tick) + SPARE_FRAMES)
	var hand: Vector3 = _player.global_position + Vector3(0.0, Data.num(FILE, KEY + "throw_height_m"), 0.0)
	var hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(hand, hand + wall_dir * throw_m, HandFlares.WORLD_MASK))
	var wall_dist: float = hand.distance_to(hit["position"]) if not hit.is_empty() else 0.0
	var short_dist: float = Vector2(short_flare.global_position.x - _player.global_position.x, short_flare.global_position.z - _player.global_position.z).length()
	check(short_flare.landed and short_flare.global_position.distance_to(expected) < DISTANCE_TOLERANCE_M
		and absf(wall_dist - short_dist - Data.num(FILE, KEY + "wall_margin_m")) < DISTANCE_TOLERANCE_M,
		"thrown at a wall it lands wall_margin_m short of it (%.2f m, wall at %.2f m)" % [short_dist, wall_dist])

	# --- Burning out, and an empty hand.
	flare.lifetime_left = SHORT_LIFETIME_S
	short_flare.lifetime_left = SHORT_LIFETIME_S
	await wait_physics_frames(ceili(SHORT_LIFETIME_S * tick) + SPARE_FRAMES)
	check(not is_instance_valid(flare) and not is_instance_valid(short_flare), "they burn out after lifetime_s")
	flares.set_carried(0)
	await wait_physics_frames(ceili(Data.num(FILE, KEY + "throw_cooldown_s") * tick) + SPARE_FRAMES)
	check(flares.throw(open_dir) == null and hud.flare_text().is_empty(), "with none left nothing is thrown and the HUD hides the count")
	_player.dead = true
	flares.set_carried(1)
	check(flares.throw(open_dir) == null, "the dead throw nothing")
	_player.dead = false


## Screenshot hook (tools/godot/ui_shot.gd call=throw_for_shot, or throw_for_shot:1 towards a wall):
## throws a flare; into the open the Sponge waits by the landing spot.
func throw_for_shot(at_wall: int = 0) -> void:
	if get_tree().current_scene == null:
		get_tree().current_scene = self # ui_shot.gd adds the scene without making it current.
	var dir: Vector3 = _direction(_player.get_world_3d().direct_space_state, at_wall != 0)
	var flares: HandFlares = _player.hand_flares
	if at_wall == 0:
		_sponge.global_position = flares.landing_point(dir) - dir * SPONGE_FROM_LANDING_M
	flares.throw(dir)


## A level direction from the player whose throw is clear (false) or meets a wall (true) within
## throw_m, else ZERO.
func _direction(space: PhysicsDirectSpaceState3D, want_wall: bool) -> Vector3:
	var reach: float = Data.num(FILE, KEY + "throw_m")
	var hand: Vector3 = _player.global_position + Vector3(0.0, Data.num(FILE, KEY + "throw_height_m"), 0.0)
	for i: int in DIRECTIONS:
		var dir := Vector3.FORWARD.rotated(Vector3.UP, TAU * float(i) / float(DIRECTIONS))
		var hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(hand, hand + dir * (reach + 1.0), HandFlares.WORLD_MASK))
		if hit.is_empty() != want_wall:
			if want_wall and hand.distance_to(hit["position"]) < Data.num(FILE, KEY + "wall_margin_m") * 2.0:
				continue
			return dir
	return Vector3.ZERO


func _has_key(code: int) -> bool:
	for e: InputEvent in InputMap.action_get_events(HandFlares.ACTION):
		if e is InputEventKey and (e as InputEventKey).physical_keycode == code:
			return true
	return false


func _has_button(index: int) -> bool:
	for e: InputEvent in InputMap.action_get_events(HandFlares.ACTION):
		if e is InputEventJoypadButton and (e as InputEventJoypadButton).button_index == index:
			return true
	return false
