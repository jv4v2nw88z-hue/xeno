extends XenoTestScene
## Test: the Sponge. It soaks up loud pulses and the passive sweep (no dots, no red tag, no blip),
## but light (the Floodlight's silent scan), the focus beam and a bullet show it. A pulse that
## reaches it sends it to where the pulse started. Health by size: more than any other enemy.
## Play (F6): a Sponge waits 5 m east of you. Pulse (Space): a dark gap in the wall dots behind
## it, and it starts towards you. Hold RMB (focus beam) on the gap: red. Shoot it (LMB): its body
## flashes. Take the Floodlight in grey box room B to light it up.

const SETTLE_FRAMES: int = 10
const AIM_FRAMES: int = 10
const BEAM_FRAMES: int = 20
const SCAN_FRAMES: int = 90
const TARGET_TOLERANCE_M: float = 0.5
const SPONGE_OFFSET := Vector3(5.0, 0.0, 0.0)
## A full turn of the passive sweep, plus a little.
const SWEEP_EXTRA_FRAMES: int = 10

var _tagged: Array[Node] = []
var _killed: Array[Node] = []
var _pulse_done: bool = false
var _beam: FocusBeam

@onready var _level: GreyBoxLevel = $GreyBox01
@onready var _player: Player = $Player
@onready var _sponge: Sponge = $Sponge


func setup() -> void:
	_player.global_position = _level.get_spawn("PlayerSpawn")
	_sponge.global_position = _player.global_position + SPONGE_OFFSET
	_beam = _player.get_node_or_null(^"FocusBeam") as FocusBeam
	if _beam == null:
		_beam = FocusBeam.new()
		_beam.name = "FocusBeam"
		_player.add_child(_beam)
	_beam.read_input = not is_headless()


func run_checks() -> void:
	await wait_physics_frames(SETTLE_FRAMES)
	Events.enemy_tagged.connect(func(enemy: Node3D, _d: float) -> void: _tagged.append(enemy))
	Events.enemy_killed.connect(func(enemy: Node3D, _p: Vector3) -> void: _killed.append(enemy))
	_player.emitter.pulse_finished.connect(func(_points: int) -> void: _pulse_done = true)
	check(_sponge.enemy_type == &"sponge" and _sponge.display_name == Data.text("enemies", "sponge.display_name"),
		"it exposes enemy_type and display_name (contracts)")
	check(_sponge.is_in_group(Enemy.ENEMY_GROUP) and _sponge.is_in_group(PulseEmitter.ABSORBER_GROUP),
		"it is an enemy and a pulse absorber")
	check((_sponge.get_node("Body") as MeshInstance3D).layers == TopDownCamera.UNSEEN_LAYER_BIT,
		"its black body is on the unseen render layer only")
	var biggest_other: float = 0.0
	for type: String in ["drifter", "stalker", "mimic", "listener", "swarm"]:
		biggest_other = maxf(biggest_other, Data.num("enemies", type + ".max_health"))
	check(_sponge.max_health > biggest_other and is_equal_approx(_sponge.health, _sponge.max_health),
		"health by size: the biggest body has the most health (%.0f, next %.0f)" % [_sponge.max_health, biggest_other])

	# The passive sweep paints the walls but not the Sponge.
	var sweep_frames: int = ceili(Data.num("pulse", "passive_sweep_period_s") * Engine.physics_ticks_per_second) + SWEEP_EXTRA_FRAMES
	await wait_physics_frames(sweep_frames)
	check(_player.sweep.absorbed_points > 0 and _player.sweep.points_written > 0,
		"the sweep runs, and the Sponge soaks up the rays that reach it (%d)" % _player.sweep.absorbed_points)
	check(_sponge.tag.world_shells == 0 and _sponge.scans_seen == 0 and _sponge.sweep_alerts == 0,
		"the sweep draws no body, no blip and gives nothing away")
	_player.sweep.enabled = false

	# A loud pulse: soaked up, no tag, and it comes for where the pulse started.
	var origin: Vector3 = _player.global_position
	check(_player.emitter.try_pulse(), "the player pulses")
	await _wait_until(func() -> bool: return _pulse_done, SCAN_FRAMES)
	check(_pulse_done, "the pulse finishes")
	check(_player.emitter.absorbed_points > 0 and _player.emitter.absorbed_points == _sponge.absorbed_hits,
		"the pulse's rays stop on it and leave no point (%d absorbed)" % _sponge.absorbed_hits)
	check(_sponge.tag.hit_count == 0 and not _tagged.has(_sponge), "no red tag, no Events.enemy_tagged")
	check(_sponge.pulses_absorbed == 1, "it counts one pulse, not one per ray")
	check(_sponge.state == Enemy.State.INVESTIGATING and _flat(_sponge.target_position).distance_to(_flat(origin)) < TARGET_TOLERANCE_M,
		"the pulse it soaked up sends it to where the pulse started")
	# Hold it in place for the rest.
	_sponge.move_speed = 0.0
	_sponge.global_position = origin + SPONGE_OFFSET

	# Light: the Floodlight's silent scan shows it red.
	var absorbed: int = _sponge.absorbed_hits
	check(_player.power_ups.floodlight.try_pulse(), "a silent scan (the Floodlight) goes off")
	await wait_physics_frames(SCAN_FRAMES)
	check(_tagged.has(_sponge) and _sponge.tag.hit_count > 0 and _sponge.absorbed_hits == absorbed,
		"light shows it: red tag and Events.enemy_tagged, nothing absorbed")

	# The focus beam shows it too.
	Input.action_press(&"aim_right", 1.0)
	await wait_physics_frames(AIM_FRAMES)
	Input.action_release(&"aim_right")
	_tagged.clear()
	_beam.set_held(true)
	await wait_physics_frames(BEAM_FRAMES)
	_beam.set_held(false)
	check(_beam.target == _sponge and _tagged.has(_sponge), "the focus beam picks it out by name")

	# Fire: a bullet lights its whole body, and it takes the hit.
	var shells: int = _sponge.tag.world_shells
	check(_player.gun.try_fire(), "the player shoots it")
	await wait_physics_frames(2)
	check(_sponge.hit_reveals == 1 and _sponge.tag.world_shells == shells + 1, "the bullet lights its body")
	check(is_equal_approx(_sponge.health, _sponge.max_health - _player.gun.damage), "it takes the gun's damage (%.0f left)" % _sponge.health)
	var shots: int = 1
	while not _sponge.dead and shots < 100:
		_sponge.take_damage(_player.gun.damage, _sponge.global_position, origin)
		shots += 1
	var expected: int = ceili(Data.num("enemies", "sponge.max_health") / _player.gun.damage)
	check(_killed.has(_sponge) and shots == expected, "it dies after %d hits of the held gun (expected %d)" % [shots, expected])


func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


func _wait_until(condition: Callable, max_frames: int) -> bool:
	var frames: int = 0
	while not condition.call() and frames < max_frames:
		await get_tree().physics_frame
		frames += 1
	return condition.call()
