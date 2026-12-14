extends XenoTestScene
## Test: WARDEN-7's loud footsteps (docs/04-characters.md: "slow and loud: every footstep makes
## noise"). A step every warden_7.footstep_stride_m walked, each a noise enemies hear within
## footstep_noise_radius_m. Standing still is silent. A Drifter within earshot hears you walk; one
## farther away doesn't.
## Play (F6): walk with WASD and listen to the clank of each step. A Drifter stands 5 m north-east;
## walk east past it and it turns towards your steps (F1 shows it).

const SETTLE_FRAMES: int = 20
const WALK_FRAMES: int = 120
const SPARE_STEPS: int = 1
const TELEPORT_M: float = 10.0
const QUIET_FRAMES: int = 3

var _noises: Array[Dictionary] = []

@onready var _player: Player = $Player
@onready var _near: Drifter = $NearDrifter
@onready var _far: Drifter = $FarDrifter


func setup() -> void:
	_player.sweep.enabled = false


func run_checks() -> void:
	await wait_physics_frames(SETTLE_FRAMES)
	var steps: Footsteps = _player.footsteps
	var stride: float = Data.num("characters", "warden_7.footstep_stride_m")
	var radius: float = Data.num("characters", "warden_7.footstep_noise_radius_m")
	Events.noise_made.connect(func(origin: Vector3, r: float, source: Node) -> void:
		if source == _player:
			_noises.append({"origin": origin, "radius": r}))
	check(is_equal_approx(steps.stride_m, stride) and is_equal_approx(steps.noise_radius_m, radius),
		"the player's steps use warden_7.footstep_stride_m (%.1f m) and footstep_noise_radius_m (%.0f m)" % [stride, radius])

	# Standing still: silent.
	await wait_physics_frames(WALK_FRAMES)
	check(steps.steps == 0 and _noises.is_empty(), "standing still makes no steps")

	# Walking: a step per stride, each one a noise at the player.
	var start: Vector3 = _player.global_position
	Input.action_press(&"move_right")
	await wait_physics_frames(WALK_FRAMES)
	Input.action_release(&"move_right")
	var walked: float = Vector2(_player.global_position.x - start.x, _player.global_position.z - start.z).length()
	var expected: int = floori(walked / stride)
	check(absi(steps.steps - expected) <= SPARE_STEPS, "walking %.1f m takes about one step per stride (%d steps, expected %d)" % [walked, steps.steps, expected])
	check(_noises.size() == steps.steps, "every step is a noise (%d)" % _noises.size())
	if not _noises.is_empty():
		var last: Dictionary = _noises[-1]
		check(is_equal_approx(last["radius"], radius), "heard within footstep_noise_radius_m")
		check((last["origin"] as Vector3).distance_to(_player.global_position) < stride, "at the player's feet")
	var stream_player := steps.get_node("StepSound") as AudioStreamPlayer
	check(stream_player != null and stream_player.stream != null and stream_player.bus == &"SFX", "each step plays the step sound on the SFX bus")

	# Who heard it.
	check(_near.heard_count > 0, "a Drifter within earshot heard the steps (%d)" % _near.heard_count)
	check(_far.heard_count == 0, "one %.0f m away didn't" % _far.global_position.distance_to(_player.global_position))

	# A teleport is not a step.
	await wait_physics_frames(SETTLE_FRAMES)
	var before: int = steps.steps
	_player.global_position += Vector3(0.0, 0.0, TELEPORT_M)
	await wait_physics_frames(SETTLE_FRAMES)
	check(steps.steps == before, "a teleport makes no step")

	# The dead make no noise.
	_player.take_damage(_player.max_health, _player.global_position)
	before = steps.steps
	_player.global_position += Vector3(stride * 0.5, 0.0, 0.0)
	await get_tree().physics_frame
	_player.global_position += Vector3(stride * 0.75, 0.0, 0.0)
	await wait_physics_frames(SETTLE_FRAMES)
	check(steps.steps == before, "a dead player takes no steps")
	await _quiet_down()


## Nothing may start a sound once the checks are done: XenoTestScene stops every player before
## quitting, and a step or moan that starts after that leaks its playback (seen under load). Free
## the enemies and silence the footsteps first.
func _quiet_down() -> void:
	for enemy: Node in get_tree().get_nodes_in_group(&"enemy"):
		enemy.queue_free()
	_player.footsteps.set_physics_process(false)
	_player.music.set_process(false)
	await wait_physics_frames(QUIET_FRAMES)
