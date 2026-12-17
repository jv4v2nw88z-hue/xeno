extends XenoTestScene
## Test: the Stalker. It is tall and thin, fast, and sees you from further than a Drifter. Any scan
## that touches it (pulse, sweep, focus beam) freezes it for freeze_s; when the freeze ends it
## lunges if you are still close, or goes to where the scan came from if you got away. It can't be
## frozen again straight away (refreeze_cooldown_s). With nothing to go on it heads for roughly
## where you are now and then.
## Play (F6): a Stalker stands 6 m east of you in the dark and comes fast. Pulse (Space): it lights
## up red and stops dead. Stay close and it lunges when the freeze ends; run west or behind the
## pillar and it goes to where you pulsed instead. Tab turns the sweep off (the sweep freezes it
## too, up close). F1 shows the grey box.

const SETTLE_FRAMES: int = 10
const MAX_SCAN_FRAMES: int = 90
const EXTRA_FRAMES: int = 5
const STILL_TOLERANCE_M: float = 0.05
const TARGET_TOLERANCE_M: float = 0.5
const STALKER_OFFSET := Vector3(6.0, 0.0, 0.0)
## Far from the Stalker and out of its sight: Room B, past the corridor.
const ESCAPE_POSITION := Vector3(20.0, 0.0, 0.0)
## The twins for the untagged-hit checks: in Room B, out of the player's sight.
const UNTAGGED_SPOT := Vector3(20.0, 0.0, -5.0)
const TWIN_OFFSET := Vector3(2.0, 0.0, 0.0)
const HITS_PER_PULSE: int = 2
const HIT_HEIGHT_M: float = 1.0
const DRIFTER_SCENE: PackedScene = preload("res://scenes/enemies/drifter.tscn")

@onready var _level: GreyBoxLevel = $GreyBox01
@onready var _player: Player = $Player
@onready var _stalker: Stalker = $Stalker


func setup() -> void:
	_player.global_position = _level.get_spawn("PlayerSpawn")
	_stalker.global_position = _player.global_position + STALKER_OFFSET
	# Headless runs drive every scan by hand; the sweep would freeze it on its own schedule.
	if is_headless():
		_player.sweep.enabled = false


func run_checks() -> void:
	await wait_physics_frames(SETTLE_FRAMES)
	var fps: float = Engine.physics_ticks_per_second
	var freeze_frames: int = ceili(Data.num("enemies", "stalker.freeze_s") * fps)
	var lunge_frames: int = ceili(Data.num("enemies", "stalker.lunge_max_s") * fps)
	var cooldown_frames: int = ceili(Data.num("enemies", "stalker.refreeze_cooldown_s") * fps)
	var damage: float = Data.num("enemies", "stalker.attack_damage")

	check(_stalker.enemy_type == &"stalker" and _stalker.display_name == Data.text("enemies", "stalker.display_name"),
		"it exposes enemy_type and display_name (contracts)")
	check(_stalker.is_in_group(Enemy.ENEMY_GROUP), "it is in the enemy group")
	var body := _stalker.get_node("Body") as MeshInstance3D
	check(body.layers == TopDownCamera.UNSEEN_LAYER_BIT, "its black body is on the unseen render layer only")
	_check_silhouette()
	# Halved Dec 17, 2026 with the player's pace (Brian), so it is no longer twice a Drifter's speed.
	check(Data.num("enemies", "stalker.move_speed_mps") > Data.num("enemies", "drifter.move_speed_mps"),
		"it is faster than a Drifter")
	check(_stalker.state == Enemy.State.CHASING, "it sees the player 6 m away (further than a Drifter senses) and comes")

	# A pulse freezes it.
	check(_player.emitter.try_pulse(), "the player pulses")
	if not await _wait_until(func() -> bool: return _stalker.freezes == 1, MAX_SCAN_FRAMES):
		check(false, "the pulse freezes the Stalker")
		return
	check(_stalker.is_frozen() and _stalker.tag.is_tagged(), "the pulse tags it red and freezes it")
	var frozen_at: Vector3 = _stalker.global_position
	await wait_physics_frames(freeze_frames / 2)
	check(_stalker.global_position.distance_to(frozen_at) < STILL_TOLERANCE_M and _stalker.is_frozen(),
		"it stands still while frozen")

	# The player is still close: it lunges when the freeze ends, and the lunge lands.
	var health_before: float = _player.health
	if not await _wait_until(func() -> bool: return _stalker.state == Enemy.State.LUNGING, freeze_frames):
		check(false, "the freeze ends in a lunge")
		return
	check(_stalker.lunges == 1, "the player is still close, so it lunges")
	if not await _wait_until(func() -> bool: return _stalker.state != Enemy.State.LUNGING, lunge_frames + EXTRA_FRAMES):
		check(false, "the lunge ends")
		return
	check(_stalker.attacks_landed == 1 and is_equal_approx(_player.health, health_before - damage),
		"the lunge strikes the player for attack_damage (%.0f left)" % _player.health)

	# Straight after a freeze, a scan can't freeze it again.
	_stalker.on_sweep_hit(_player.global_position)
	check(_stalker.freezes == 1 and not _stalker.is_frozen(), "within refreeze_cooldown_s the sweep doesn't freeze it again")

	# Run away, then the focus beam freezes it: when the freeze ends it hunts the scan origin instead.
	await wait_physics_frames(cooldown_frames + EXTRA_FRAMES)
	_player.global_position = ESCAPE_POSITION
	await wait_physics_frames(2)
	var scan_origin: Vector3 = _player.global_position
	_stalker.on_focus_hit(_stalker.global_position + Vector3.UP, scan_origin)
	check(_stalker.freezes == 2 and _stalker.is_frozen(), "the focus beam freezes it too")
	if not await _wait_until(func() -> bool: return not _stalker.is_frozen(), freeze_frames + EXTRA_FRAMES):
		check(false, "the second freeze ends")
		return
	check(_stalker.lunges == 1 and _stalker.state == Enemy.State.INVESTIGATING,
		"the player got away: no lunge, it hunts instead")
	check(_flat(_stalker.target_position).distance_to(_flat(scan_origin)) < TARGET_TOLERANCE_M,
		"it heads for where the scan came from")
	await wait_physics_frames(SETTLE_FRAMES)
	var speed: float = _flat(_stalker.velocity).length()
	check(speed > Data.num("enemies", "drifter.move_speed_mps"), "it runs, faster than a Drifter walks (%.1f m/s)" % speed)

	# Nothing to go on: now and then it heads for roughly where the player is.
	_stalker.state = Enemy.State.IDLE
	_stalker.hunt_left = 0.0
	await wait_physics_frames(2)
	check(_stalker.hunts == 1 and _stalker.state == Enemy.State.INVESTIGATING, "idle, it goes hunting on its own")
	check(_flat(_stalker.target_position).distance_to(_flat(_player.global_position)) <= Data.num("enemies", "stalker.hunt_error_m") + TARGET_TOLERANCE_M,
		"it hunts within hunt_error_m of the player")
	await _check_untagged_hits()


## tag_after_pulses (docs/contracts.md): every enemy type reacts to on_pulse_hit_untagged exactly
## as to on_pulse_hit, but turns no red, shows no outline and fires no Events.enemy_tagged. One twin
## of each type gets the untagged hits, the other the tagged ones, side by side far from the player.
func _check_untagged_hits() -> void:
	var tagged: Array[Node3D] = []
	var on_tagged := func(enemy: Node3D, _distance: float) -> void: tagged.append(enemy)
	Events.enemy_tagged.connect(on_tagged)
	var origin: Vector3 = _level.get_spawn("PlayerSpawn")
	for type: StringName in Director.ENEMY_SCENES:
		var plain := Director.ENEMY_SCENES[type].instantiate() as Enemy
		var red := Director.ENEMY_SCENES[type].instantiate() as Enemy
		add_child(plain)
		add_child(red)
		plain.global_position = UNTAGGED_SPOT
		red.global_position = UNTAGGED_SPOT + TWIN_OFFSET
		var plain_shells: int = plain.tag.pulse_shells
		var red_shells: int = red.tag.pulse_shells
		# One pulse: two rays hit each twin.
		for i: int in HITS_PER_PULSE:
			plain.on_pulse_hit_untagged(plain.global_position + Vector3.UP * HIT_HEIGHT_M, origin)
			red.on_pulse_hit(red.global_position + Vector3.UP * HIT_HEIGHT_M, origin)
		var disguised: bool = type == &"mimic"
		check(plain.state == red.state and plain.scans_seen == red.scans_seen and plain.scans_seen == (0 if disguised else 1),
			"%s: an untagged pulse hit gets the same reaction as a tagged one (%s, %d scan)" % [type, plain.state_name(), plain.scans_seen])
		check(not plain.tag.is_tagged() and plain.tag.pulse_shells == plain_shells and not tagged.has(plain)
			and plain.tag.untagged_hit_count == HITS_PER_PULSE,
			"%s: but no tag, no outline and no enemy_tagged; the hits are plain points" % type)
		check(red.tag.is_tagged() != disguised and (red.tag.pulse_shells == red_shells + 1) != disguised
			and tagged.has(red) != disguised,
			"%s: its twin's tagged hit does tag it%s" % [type, " (not while disguised)" if disguised else ""])
		if type == &"stalker":
			check(plain.state == Enemy.State.FROZEN, "stalker: an untagged pulse hit still freezes it")
		if disguised:
			check((plain as Mimic).is_disguised(), "mimic: disguised, an untagged hit leaves it disguised")
		plain.queue_free()
		red.queue_free()
	Events.enemy_tagged.disconnect(on_tagged)
	await get_tree().physics_frame


## Tall and thin next to a Drifter.
func _check_silhouette() -> void:
	var drifter := DRIFTER_SCENE.instantiate()
	var drifter_shape := (drifter.get_node("CollisionShape3D") as CollisionShape3D).shape as CapsuleShape3D
	var shape := (_stalker.get_node("CollisionShape3D") as CollisionShape3D).shape as CapsuleShape3D
	check(shape.height > drifter_shape.height and shape.radius < drifter_shape.radius,
		"its silhouette is tall and thin (%.2f x %.2f m against the Drifter's %.2f x %.2f m)" % [shape.radius, shape.height, drifter_shape.radius, drifter_shape.height])
	check(is_equal_approx(_stalker.tag.outline_height_m, shape.height), "its scan outline matches its body")
	drifter.free()


func _wait_until(condition: Callable, max_frames: int) -> bool:
	var frames: int = 0
	while not condition.call() and frames < max_frames:
		await get_tree().physics_frame
		frames += 1
	return condition.call()


func _flat(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)
