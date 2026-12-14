extends XenoTestScene
## Test: health pickups (medkits). They lie in the dark: a pulse paints them in the pickup colour,
## the sweep never does. Walk over one to heal 30 hp over time (2.25 hp/s); at full health it stays
## for later, and standing on it when you get hurt takes it at once. Healing never goes past max
## health, and a dead player can't collect. The battery case vents WARDEN-7's scanner heat the same way.
## A pulse shows each case whole, with its name.
## Play (F6): three medkits lie around you in room A, invisible. Press Space to pulse and they show
## in amber. You're at full health, so walking over one (D, 2 m east) does nothing. Press K to lose
## 40 health (test-only key, works in this scene) and walk over it again: a chime, a green flash,
## and the hull bar climbs for about 13 s (the HUD shows the healing still to come as "+N").

const SETTLE_FRAMES: int = 10
const MAX_WAVE_FRAMES: int = 240
const MAX_WALK_FRAMES: int = 120
const ARRIVE_TOLERANCE_M: float = 0.2
const PICKUP_TOLERANCE_M: float = 0.6
const FIRST_HIT: float = 50.0
const SANDBOX_HIT: float = 40.0
const SANDBOX_HURT_KEY: Key = KEY_K
## How warm the scanner is before the battery case is taken.
const WARM_FRACTION: float = 0.6

var _collected: Array[Dictionary] = []
var _healed: Array[float] = []
var _regens: Array[float] = []

@onready var _player: Player = $Player
@onready var _cloud: PointCloud = $PointCloud
@onready var _near: Pickup = $MedkitNear
@onready var _next: Pickup = $MedkitNext
@onready var _spare: Pickup = $MedkitSpare


func setup() -> void:
	_cloud.record_history = true
	# The sweep never paints pickups anyway; off here so every point comes from the pulse.
	_player.sweep.enabled = false


## Sandbox only (F6): K hurts you, so there is something to heal.
func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and key.physical_keycode == SANDBOX_HURT_KEY:
		_player.take_damage(SANDBOX_HIT, _player.global_position)


func run_checks() -> void:
	await wait_physics_frames(SETTLE_FRAMES)
	Events.pickup_collected.connect(_on_pickup_collected)
	Events.player_healed.connect(_on_player_healed)
	Events.player_regen_started.connect(_on_player_regen_started)
	var hud := _player.get_node("Hud") as PlayerHud
	var amount: float = Data.num("pickups", "medkit.amount")
	var max_health: float = _player.max_health
	check(_near.is_in_group(Pickup.GROUP) and _near.kind == Pickup.KIND_HEALTH and is_equal_approx(_near.amount, amount),
		"a medkit is a health pickup that heals medkit.amount (%.0f)" % amount)
	var body := _near.get_node("Body") as MeshInstance3D
	check(body.layers == TopDownCamera.UNSEEN_LAYER_BIT, "its black case is on the unseen layer: dark until scanned")

	# A pulse paints it in the pickup colour.
	_player.emitter.try_pulse()
	var frames: int = 0
	while _player.emitter.active and frames < MAX_WAVE_FRAMES:
		await get_tree().physics_frame
		frames += 1
	var on_medkit: int = 0
	var near_flat := Vector2(_near.global_position.x, _near.global_position.z)
	for i: int in _cloud.total_written:
		var p: Vector3 = _cloud.history_positions[i]
		if _cloud.history_types[i] == PointCloud.PointType.PICKUP and Vector2(p.x, p.z).distance_to(near_flat) < PICKUP_TOLERANCE_M:
			on_medkit += 1
	check(on_medkit >= Data.integer("pickups", "medkit.shell_points"),
		"a pulse paints the whole medkit in the pickup colour, not just one side (%d points)" % on_medkit)
	check(_near.shells_painted == 1, "once per pulse, however many rays hit it")
	check(_near.is_label_shown(), "and shows its name (MEDKIT) for a few seconds")

	# Full health: walking over it leaves it.
	check(is_equal_approx(_player.health, max_health), "setup: the player is at full health")
	await _walk_right_to(_near.global_position.x)
	check(is_instance_valid(_near) and not _near.collected and _collected.is_empty(),
		"at full health, walking over a medkit leaves it for later")

	# Hurt while standing on it: taken at once, and it heals over time.
	var rate: float = Data.num("pickups", "medkit.heal_rate_per_s")
	var hurt: float = max_health - FIRST_HIT
	_player.take_damage(FIRST_HIT, _player.global_position)
	await wait_physics_frames(2)
	check(_collected.size() == 1 and _collected[0]["id"] == "medkit" and is_equal_approx(_collected[0]["amount"], amount),
		"hurt while standing on it, the medkit is taken (Events.pickup_collected, %.0f hp)" % amount)
	check(_regens.size() == 1 and is_equal_approx(_regens[0], rate), "it starts healing at heal_rate_per_s (Events.player_regen_started)")
	check(_player.health < hurt + 1.0, "the health doesn't all arrive at once (%.2f)" % _player.health)
	check(not is_instance_valid(_near), "the used medkit is gone")
	check(hud.flash_kind() == "heal", "the screen flashes green")
	check(hud.health_text().ends_with("+%d" % ceili(_player.regen_pending)), "the HUD shows the healing still to come (%s)" % hud.health_text())
	check(find_child("PickupSound", false, false) != null, "it chimes")
	var before: float = _player.health
	await wait_physics_frames(Engine.physics_ticks_per_second)
	check(absf(_player.health - before - rate) < 0.05, "one second later it has healed heal_rate_per_s (%.2f hp)" % (_player.health - before))
	await wait_physics_frames(ceili(amount / rate * Engine.physics_ticks_per_second))
	check(is_equal_approx(_player.health, hurt + amount) and is_zero_approx(_player.regen_pending),
		"after amount / rate seconds it has healed exactly medkit.amount (%.0f -> %.2f)" % [hurt, _player.health])

	# Never past max: healing stops at max_health and the rest is lost.
	await _walk_right_to(_next.global_position.x)
	check(not is_instance_valid(_next), "the second medkit is taken (the player is still hurt)")
	await wait_physics_frames(ceili(amount / rate * Engine.physics_ticks_per_second))
	check(is_equal_approx(_player.health, max_health) and is_zero_approx(_player.regen_pending),
		"healing stops at max_health and the rest is dropped")

	# The battery case on WARDEN-7 (a heat scanner): vents heat, and only if the scanner is warm.
	# The battery path (a battery character) is checked in test_player_characters.
	var battery := get_node("GreyBox01/Pickups/Battery") as Pickup
	var heat: ScannerHeat = _player.heat
	var vent: float = Data.num("pickups", "battery.heat_vent")
	check(battery != null and battery.kind == Pickup.KIND_BATTERY, "the grey box's battery case is a battery pickup")
	check(heat != null, "WARDEN-7 has a heat scanner")
	heat.heat = 0.0
	check(not battery.try_collect(_player) and is_instance_valid(battery), "with a cold scanner it's left for later")
	heat.heat = heat.heat_max * WARM_FRACTION
	var warm: float = heat.heat
	check(battery.try_collect(_player) and is_equal_approx(heat.heat, maxf(warm - vent, 0.0)),
		"it vents battery.heat_vent heat (%.0f -> %.0f)" % [warm, heat.heat])
	check(is_equal_approx(_collected[_collected.size() - 1]["amount"], minf(vent, warm)), "Events.pickup_collected reports it")

	# Dead players collect nothing.
	_player.take_damage(max_health, _player.global_position)
	check(_player.dead, "setup: the player is dead")
	check(not _spare.try_collect(_player) and is_instance_valid(_spare), "a dead player can't use a medkit")
	check(is_zero_approx(_player.heal(amount)), "and can't be healed")


## Holds move_right until the player passes `x` (or gives up), then stops.
func _walk_right_to(x: float) -> void:
	Input.action_press(&"move_right")
	var frames: int = 0
	while _player.global_position.x < x - ARRIVE_TOLERANCE_M and frames < MAX_WALK_FRAMES:
		await get_tree().physics_frame
		frames += 1
	Input.action_release(&"move_right")
	await wait_physics_frames(SETTLE_FRAMES)


func _on_pickup_collected(pickup_id: String, amount: float, position: Vector3) -> void:
	_collected.append({"id": pickup_id, "amount": amount, "position": position})


func _on_player_healed(amount: float, _health: float) -> void:
	_healed.append(amount)


func _on_player_regen_started(_total: float, rate: float) -> void:
	_regens.append(rate)
