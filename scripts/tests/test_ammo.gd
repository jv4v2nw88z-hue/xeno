extends XenoTestScene
## Test: ammo and reloads. The rifle holds a magazine and a carried reserve (data/weapons.json).
## Each shot spends a round; R / X reloads from the reserve after reload_s; pulling the trigger on an
## empty magazine reloads by itself, and clicks dry when there is nothing left. Ammo boxes refill
## the reserve up to its cap, and are left alone when it is full.
## Play (F6): hold fire (left mouse / RT) and watch the count bottom-right: "30 / 60". Empty the
## magazine and it reloads (about 2 s, a clack-clack). Press R to reload early. Keep firing until
## both run out: "EMPTY", and the trigger just clicks. Walk east (D) over the ammo box 2 m away to
## refill the reserve; press Space to see it first.

const SETTLE_FRAMES: int = 10
const MAX_WALK_FRAMES: int = 120
const ARRIVE_TOLERANCE_M: float = 0.2
const SPARE_FRAMES: int = 3

var _reloads_started: int = 0
var _reloads_finished: int = 0
var _collected: Array[Dictionary] = []

@onready var _player: Player = $Player
@onready var _box: Pickup = $AmmoNear


func setup() -> void:
	_player.sweep.enabled = false
	# Face a wall (west) so shots land somewhere and no Drifter matters.
	_player.global_rotation = Vector3.ZERO


func run_checks() -> void:
	await wait_physics_frames(SETTLE_FRAMES)
	var gun: Gun = _player.gun
	var hud := _player.get_node("Hud") as PlayerHud
	gun.reload_started.connect(func(_s: float) -> void: _reloads_started += 1)
	gun.reload_finished.connect(func(_m: int, _r: int) -> void: _reloads_finished += 1)
	Events.pickup_collected.connect(func(id: String, amount: float, _p: Vector3) -> void:
		_collected.append({"id": id, "amount": amount}))
	var mag_size: int = Data.integer("weapons", "assault_rifle.magazine_size")
	var reserve_start: int = Data.integer("weapons", "assault_rifle.reserve_start")
	var reserve_max: int = Data.integer("weapons", "assault_rifle.reserve_max")
	var reload_frames: int = ceili(Data.num("weapons", "assault_rifle.reload_s") * Engine.physics_ticks_per_second)
	var interval_frames: int = ceili(gun.fire_interval * Engine.physics_ticks_per_second)

	check(gun.magazine == mag_size and gun.reserve == reserve_start,
		"the rifle starts loaded: %d in the magazine, %d carried" % [gun.magazine, gun.reserve])
	check(hud.ammo_text() == "%d / %d" % [mag_size, reserve_start], "the HUD shows magazine / reserve (%s)" % hud.ammo_text())
	check(not gun.reload(), "a full magazine doesn't reload")

	# Each shot spends one round.
	check(gun.try_fire() and gun.magazine == mag_size - 1, "a shot spends one round")

	# Reload early with the reload action: only the missing rounds come from the reserve.
	await wait_physics_frames(interval_frames)
	await _tap(&"reload")
	check(gun.is_reloading() and _reloads_started == 1, "the reload action starts a reload")
	check(hud.ammo_text().begins_with("RELOADING"), "the HUD says RELOADING")
	check(not gun.try_fire(), "no shots while reloading")
	await wait_physics_frames(reload_frames + SPARE_FRAMES)
	check(not gun.is_reloading() and gun.magazine == mag_size and gun.reserve == reserve_start - 1,
		"after reload_s the magazine is full and the reserve paid for it (%d / %d)" % [gun.magazine, gun.reserve])
	check(gun.get_node("ReloadSound") != null, "reloading has a sound")

	# Empty the magazine by holding fire: it reloads by itself.
	Input.action_press(&"fire")
	var frames: int = 0
	while gun.magazine > 0 and frames < mag_size * interval_frames * 2:
		await get_tree().physics_frame
		frames += 1
	await wait_physics_frames(interval_frames + SPARE_FRAMES)
	Input.action_release(&"fire")
	check(gun.magazine == 0 and gun.is_reloading(), "holding fire on an empty magazine starts a reload")
	await wait_physics_frames(reload_frames + SPARE_FRAMES)
	check(gun.magazine == mag_size, "and the magazine is full again")

	# Low ammo: one magazine (low_ammo.magazines) or less left in all warns once.
	var low_signals: Array[int] = [0]
	gun.ammo_ran_low.connect(func() -> void: low_signals[0] += 1)
	var cues_before: int = gun.low_ammo_cues
	check(not gun.is_low_on_ammo() and not hud.ammo_text().begins_with("LOW AMMO"), "with plenty left there is no low-ammo warning")
	gun.reserve = 0
	await wait_physics_frames(2)
	check(gun.low_ammo_rounds == ceili(mag_size * Data.num("weapons", "low_ammo.magazines")),
		"low ammo starts at %d rounds in all" % gun.low_ammo_rounds)
	check(gun.is_low_on_ammo() and hud.ammo_text().begins_with("LOW AMMO"), "the HUD says LOW AMMO (%s)" % hud.ammo_text())
	check(gun.low_ammo_cues == cues_before + 1 and low_signals[0] == 1, "crossing into low ammo warns once")
	check(gun.get_node("LowAmmoSound") != null and is_equal_approx((gun.get_node("LowAmmoSound") as AudioStreamPlayer).pitch_scale,
		Data.num("audio", "low_ammo_pitch_scale")), "with its own low click")
	await wait_physics_frames(2)
	check(low_signals[0] == 1, "and not again while it stays low")

	# Run everything dry: the trigger clicks.
	gun.reserve = 0
	gun.magazine = 0
	var dry_before: int = gun.dry_fires
	check(not gun.try_fire() and gun.dry_fires == dry_before + 1 and not gun.is_reloading(),
		"with nothing left the trigger clicks dry")
	check(hud.ammo_text().begins_with("EMPTY"), "the HUD says EMPTY")
	check(not gun.reload(), "and there is nothing to reload")

	# Ammo box: refills the reserve.
	var box_amount: int = Data.integer("pickups", "ammo.amount")
	check(_box.kind == Pickup.KIND_AMMO, "the ammo box is an ammo pickup")
	await _walk_right_to(_box.global_position.x)
	check(not is_instance_valid(_box) and gun.reserve == box_amount,
		"walking over it adds ammo.amount rounds to the reserve (%d)" % gun.reserve)
	check(_collected.size() == 1 and _collected[0]["id"] == "ammo", "Events.pickup_collected reports it")
	await wait_physics_frames(2)
	check(not gun.is_low_on_ammo() or box_amount <= gun.low_ammo_rounds, "a box takes it out of low ammo (%d rounds)" % gun.total_rounds())
	check(gun.add_ammo(reserve_max * 2) == reserve_max - box_amount and gun.reserve == reserve_max,
		"the reserve never goes past reserve_max")
	var level_box := get_node("GreyBox01/Pickups/AmmoBox") as Pickup
	check(level_box != null and not level_box.try_collect(_player) and is_instance_valid(level_box),
		"with a full reserve an ammo box is left for later")


func _tap(action: StringName) -> void:
	Input.action_press(action)
	await wait_physics_frames(2)
	Input.action_release(action)


func _walk_right_to(x: float) -> void:
	Input.action_press(&"move_right")
	var frames: int = 0
	while _player.global_position.x < x - ARRIVE_TOLERANCE_M and frames < MAX_WALK_FRAMES:
		await get_tree().physics_frame
		frames += 1
	Input.action_release(&"move_right")
	await wait_physics_frames(2)
