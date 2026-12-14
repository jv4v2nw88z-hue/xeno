extends XenoTestScene
## Test: the Listener. Blind, deaf to gunshots and silent scans; a pulse sends it charging to where
## the pulse started. It hits only what it runs into, then waits for the next pulse. A decoy's ping
## draws it too.
## Play (F6): a Listener crouches 6 m east of you. Stand in plain view: nothing. Shoot (LMB):
## nothing. Pulse (Space) and step aside: it charges the spot where you pulsed, fast. Pulse and
## stand still: it hits you. Throw a decoy (G, if you carry one) to send it elsewhere.

const SETTLE_FRAMES: int = 10
const WATCH_FRAMES: int = 60
const CHARGE_FRAMES: int = 240
const SPEED_SAMPLE_FRAMES: int = 15
const STILL_TOLERANCE_M: float = 0.1
const TARGET_TOLERANCE_M: float = 0.5
const LISTENER_OFFSET := Vector3(6.0, 0.0, 0.0)
## Where the player steps after pulsing, out of the charge's path.
const SIDESTEP := Vector3(0.0, 0.0, -4.0)
const DECOY_DIRECTION := Vector3(0.0, 0.0, 1.0)

var _scans: int = 0

@onready var _level: GreyBoxLevel = $GreyBox01
@onready var _player: Player = $Player
@onready var _listener: Listener = $Listener


func setup() -> void:
	_player.global_position = _level.get_spawn("PlayerSpawn")
	_listener.global_position = _player.global_position + LISTENER_OFFSET


func run_checks() -> void:
	await wait_physics_frames(SETTLE_FRAMES)
	Events.scan_started.connect(_on_scan_started)
	var start: Vector3 = _listener.global_position
	check(_listener.enemy_type == &"listener" and _listener.display_name == Data.text("enemies", "listener.display_name"),
		"it exposes enemy_type and display_name (contracts)")
	check((_listener.get_node("Body") as MeshInstance3D).layers == TopDownCamera.UNSEEN_LAYER_BIT,
		"its black body is on the unseen render layer only")

	# Blind and deaf to everything but pulses.
	await wait_physics_frames(WATCH_FRAMES)
	check(_listener.state == Enemy.State.IDLE and _listener.global_position.distance_to(start) < STILL_TOLERANCE_M,
		"the player in plain view 6 m away: it doesn't see them")
	check(_player.gun.try_fire(), "the player fires")
	await wait_physics_frames(2)
	check(_listener.heard_count == 0 and _listener.state == Enemy.State.IDLE, "a gunshot doesn't wake it")
	check(_player.power_ups.floodlight.try_pulse(), "a silent scan (the Floodlight) goes off")
	await wait_physics_frames(WATCH_FRAMES)
	check(_scans == 1 and _listener.heard_count == 0 and _listener.state == Enemy.State.IDLE,
		"a silent scan (scan_started without pulse_emitted) doesn't wake it")

	# A pulse: it charges where the pulse started, fast.
	var origin: Vector3 = _player.global_position
	check(_player.emitter.try_pulse(), "the player pulses")
	check(_listener.heard_count == 1 and _listener.state == Enemy.State.CHARGING, "the pulse wakes it: it charges")
	check(_flat(_listener.target_position).distance_to(_flat(origin)) < TARGET_TOLERANCE_M, "at where the pulse started")
	_player.global_position = origin + SIDESTEP
	await wait_physics_frames(SPEED_SAMPLE_FRAMES)
	var speed: float = _flat(_listener.velocity).length()
	check(speed > Data.num("enemies", "drifter.move_speed_mps") * 2.0, "it charges fast (%.1f m/s)" % speed)
	await _wait_until(func() -> bool: return _listener.state != Enemy.State.CHARGING, CHARGE_FRAMES)
	check(_listener.state == Enemy.State.IDLE and _flat(_listener.global_position).distance_to(_flat(origin)) < Data.num("enemies", "listener.arrive_distance_m") + TARGET_TOLERANCE_M,
		"the player stepped aside: it stops at the origin and waits")
	check(_listener.attacks_started == 0, "it doesn't attack what it can't hear")

	# A decoy pings like a pulse: it goes there.
	_player.power_ups.add_decoys(1)
	var decoy: Decoy = _player.power_ups.throw_decoy(DECOY_DIRECTION)
	check(decoy != null, "the player throws a decoy")
	await wait_physics_frames(2)
	check(_listener.state == Enemy.State.CHARGING and _flat(_listener.target_position).distance_to(_flat(decoy.global_position)) < TARGET_TOLERANCE_M,
		"the decoy's ping draws it")
	await _wait_until(func() -> bool: return _listener.state != Enemy.State.CHARGING, CHARGE_FRAMES)
	decoy.queue_free()

	# Pulse and stand still: it runs into the player and strikes.
	_player.emitter.cooldown_left = 0.0
	var health_before: float = _player.health
	check(_player.emitter.try_pulse(), "the player pulses again and stands still")
	await _wait_until(func() -> bool: return _listener.attacks_landed + _listener.attacks_missed > 0, CHARGE_FRAMES)
	check(_listener.attacks_landed == 1 and is_equal_approx(_player.health, health_before - Data.num("enemies", "listener.attack_damage")),
		"it charges into the player and strikes (%.0f left)" % _player.health)


func _wait_until(condition: Callable, max_frames: int) -> bool:
	var frames: int = 0
	while not condition.call() and frames < max_frames:
		await get_tree().physics_frame
		frames += 1
	return condition.call()


func _flat(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)


func _on_scan_started(_origin: Vector3, _source: Node) -> void:
	_scans += 1
