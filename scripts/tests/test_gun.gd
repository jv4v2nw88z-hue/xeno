extends XenoTestScene
## Test: the gun. A hitscan shot along the aim hurts and staggers the Drifter, splashes a few dots on
## walls, makes noise the Drifter hears, and enough hits kill it in a burst of red dots.
## Play (F6): a Drifter stands 4 m east of you in the dark. The sweep shows it as red blips; hold
## the left mouse button aimed at it. Each hit flashes red and slows it down; the shots also draw it
## towards you. Six hits kill it. Shoot a wall to see the impact dots.

const SETTLE_FRAMES: int = 10
const TURN_FRAMES: int = 20
const SPEED_CHECK_FRAMES: int = 5
const MAX_KILL_FRAMES: int = 180
const HOLD_FRAMES: int = 60
const TOLERANCE_M: float = 0.1
const SPEED_TOLERANCE_MPS: float = 0.05
## Room A's west wall face (see scenes/levels/grey_box_01.tscn).
const ROOM_A_WEST_FACE_X: float = -11.8

var _noises: Array[Dictionary] = []
var _killed: Array[Node3D] = []

@onready var _level: GreyBoxLevel = $GreyBox01
@onready var _player: Player = $Player
@onready var _drifter: Drifter = $Drifter
@onready var _cloud: PointCloud = $PointCloud


func setup() -> void:
	_player.global_position = _level.get_spawn("PlayerSpawn")
	_cloud.record_history = true


func run_checks() -> void:
	var gun: Gun = _player.gun
	var weapon: String = Data.text("characters", "warden_7.starting_weapon")
	var damage: float = Data.num("weapons", weapon + ".damage")
	var impact_points: int = Data.integer("weapons", weapon + ".impact_points")
	var spread: float = Data.num("weapons", weapon + ".impact_spread_m")
	var max_health: float = Data.num("enemies", "drifter.max_health")
	var drifter_speed: float = Data.num("enemies", "drifter.move_speed_mps")
	var stagger_mult: float = Data.num("enemies", "drifter.stagger_speed_mult")
	var stagger_s: float = Data.num("enemies", "drifter.stagger_s")
	var fire_interval: float = Data.num("weapons", weapon + ".fire_interval_s")

	Input.action_press(&"aim_right")
	await wait_physics_frames(SETTLE_FRAMES)
	Events.noise_made.connect(_on_noise_made)
	Events.enemy_killed.connect(_on_enemy_killed)
	check(gun.weapon_id == weapon, "the player carries the character's starting weapon (%s)" % weapon)
	check(gun.can_fire() and gun.shots_fired == 0, "the gun starts ready")

	# One shot into the Drifter.
	var before: int = _cloud.total_written
	check(gun.try_fire(), "a shot fires")
	check(not gun.try_fire(), "a second shot in the same frame does not (fire interval)")
	check(is_equal_approx(_drifter.health, max_health - damage), "the hit costs the Drifter `damage` health (%.0f left)" % _drifter.health)
	check(Vector2(gun.last_hit_position.x - _drifter.global_position.x, gun.last_hit_position.z - _drifter.global_position.z).length() < 1.0,
		"the shot stops at the Drifter")
	check(_count_type(before, PointCloud.PointType.ENEMY) > 0, "the hit flashes a red dot")
	check(_drifter.stagger_left > 0.0, "the hit staggers the Drifter")
	check(_noises.size() == 1 and is_equal_approx(_noises[0]["radius"], Data.num("weapons", weapon + ".noise_radius_m")),
		"the shot makes noise with the weapon's noise radius")
	var shooter_flat := Vector2(_player.global_position.x, _player.global_position.z)
	check(_drifter.heard_count == 1 and Vector2(_drifter.target_position.x, _drifter.target_position.z).distance_to(shooter_flat) < 0.5,
		"the Drifter hears the shot and heads for where it was fired")

	# Stagger slows it, then it walks normally.
	await wait_physics_frames(SPEED_CHECK_FRAMES)
	var staggered: float = Vector2(_drifter.velocity.x, _drifter.velocity.z).length()
	check(staggered <= drifter_speed * stagger_mult + SPEED_TOLERANCE_MPS,
		"while staggered it crawls (%.2f m/s, cap %.2f)" % [staggered, drifter_speed * stagger_mult])
	await wait_physics_frames(ceili(stagger_s * Engine.physics_ticks_per_second) + SETTLE_FRAMES)
	var walking: float = Vector2(_drifter.velocity.x, _drifter.velocity.z).length()
	check(walking > drifter_speed * stagger_mult * 2.0, "after the stagger it walks again (%.2f m/s)" % walking)

	# A wall hit splashes dots on the wall.
	Input.action_release(&"aim_right")
	Input.action_press(&"aim_left")
	await wait_physics_frames(TURN_FRAMES)
	before = _cloud.total_written
	check(gun.try_fire(), "a shot at the west wall fires")
	var splash: int = 0
	for i: int in range(before, _cloud.total_written):
		if _cloud.history_types[i] == PointCloud.PointType.WALL and absf(_cloud.history_positions[i].x - ROOM_A_WEST_FACE_X) < TOLERANCE_M:
			splash += 1
	check(splash == impact_points, "a wall hit splashes impact_points dots on the wall (%d)" % splash)
	var spread_ok: bool = true
	for i: int in range(before, _cloud.total_written):
		if _cloud.history_positions[i].distance_to(gun.last_hit_position) > spread * sqrt(2.0) + TOLERANCE_M:
			spread_ok = false
	check(spread_ok, "the splash stays within impact_spread_m of the hit")

	# Hold fire on the Drifter until it dies.
	Input.action_release(&"aim_left")
	Input.action_press(&"aim_right")
	await wait_physics_frames(TURN_FRAMES)
	var drifter: Drifter = _drifter
	var burst_from: int = _cloud.total_written
	Input.action_press(&"fire")
	var frames: int = 0
	while is_instance_valid(drifter) and not drifter.dead and frames < MAX_KILL_FRAMES:
		await get_tree().physics_frame
		frames += 1
	Input.action_release(&"fire")
	check(_killed.size() == 1 and _killed[0] == drifter, "holding fire kills the Drifter (Events.enemy_killed)")
	check(_count_type(burst_from, PointCloud.PointType.ENEMY) >= Data.integer("enemies", "drifter.death_burst_points"),
		"it bursts into red dots")
	await wait_physics_frames(1)
	check(not is_instance_valid(drifter), "the dead Drifter is freed")

	# Fire rate while held.
	await wait_physics_frames(SETTLE_FRAMES)
	var shots_before: int = gun.shots_fired
	Input.action_press(&"fire")
	await wait_physics_frames(HOLD_FRAMES)
	Input.action_release(&"fire")
	Input.action_release(&"aim_right")
	var shots: int = gun.shots_fired - shots_before
	var expected: int = ceili(float(HOLD_FRAMES) / Engine.physics_ticks_per_second / fire_interval)
	check(absi(shots - expected) <= 1, "holding fire shoots once per fire_interval_s (%d shots, %d expected)" % [shots, expected])


func _count_type(from_index: int, type: PointCloud.PointType) -> int:
	var count: int = 0
	for i: int in range(from_index, _cloud.total_written):
		if _cloud.history_types[i] == type:
			count += 1
	return count


func _on_noise_made(origin: Vector3, radius: float, source: Node) -> void:
	_noises.append({"origin": origin, "radius": radius, "source": source})


func _on_enemy_killed(enemy: Node3D, _position: Vector3) -> void:
	_killed.append(enemy)
