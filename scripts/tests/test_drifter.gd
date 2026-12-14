extends XenoTestScene
## Test: one Drifter walks to where the last pulse it heard started, and turns red-tagged when the
## pulse touches it. A second Drifter, outside the noise radius, never hears it.
## Play (F6): press Space to pulse. The Drifter in the corridor lights up red with a distance label,
## then shuffles towards where you pulsed. Move away after pulsing and watch it go to the old spot.
## F1 shows the grey box (the Drifters are black capsules).

const SETTLE_FRAMES: int = 10
const MAX_WAVE_FRAMES: int = 240
const WALK_FRAMES: int = 360
const MIN_APPROACH_M: float = 3.0
const STILL_TOLERANCE_M: float = 0.1
## Fixed seed for the pulse's random bin angles and jitter, so the hit count repeats run to run.
const PULSE_SEED: int = 1234

var _tagged: Array[Node3D] = []

@onready var _level: GreyBoxLevel = $GreyBox01
@onready var _player: Player = $Player
@onready var _near: Drifter = $DrifterCorridor
@onready var _far: Drifter = $DrifterFar


func setup() -> void:
	_player.global_position = _level.get_spawn("PlayerSpawn")
	_near.global_position = _level.get_spawn("DrifterSpawnCorridor")
	_far.global_position = _level.get_spawn("DrifterSpawnFar")
	_centre_on_bin(_near)


## The pulse casts one ray per angle bin at a random angle inside the bin, and bin edges sit at
## fixed multiples of TAU / angle_bins. Due east of the player the Drifter straddles the edge at
## angle 0 and is narrower than two bins, so about one pulse in fifty missed it with both
## neighbouring rays. Nudged sideways onto a bin centre (it still walks straight at the origin, so
## its bearing stays put), a whole bin always lies inside its silhouette: a hit is certain.
func _centre_on_bin(drifter: Drifter) -> void:
	var origin: Vector3 = _player.emitter.global_position
	var step: float = TAU / float(Data.integer("pulse", "angle_bins"))
	var offset: Vector3 = drifter.global_position - origin
	var bearing: float = atan2(offset.z, offset.x)
	var centre: float = (floorf(bearing / step) + 0.5) * step
	var flat: float = Vector2(offset.x, offset.z).length()
	drifter.global_position = Vector3(origin.x + cos(centre) * flat, drifter.global_position.y, origin.z + sin(centre) * flat)


func run_checks() -> void:
	await wait_physics_frames(SETTLE_FRAMES)
	Events.enemy_tagged.connect(_on_enemy_tagged)
	var noise: float = Data.num("pulse", "noise_radius_m")
	var origin: Vector3 = _player.global_position
	var near_start: Vector3 = _near.global_position
	var far_start: Vector3 = _far.global_position
	check(near_start.distance_to(origin) < noise, "setup: the corridor Drifter is inside the noise radius")
	check(far_start.distance_to(origin) > noise, "setup: the far Drifter is outside the noise radius")
	var body := _near.get_node("Body") as MeshInstance3D
	check(body.layers == TopDownCamera.UNSEEN_LAYER_BIT,
		"the Drifter's black body is on the unseen render layer (never drawn, so it can't blot out the grid)")

	var step: float = TAU / float(Data.integer("pulse", "angle_bins"))
	var to_near: Vector3 = near_start - _player.emitter.global_position
	var half_width: float = asin(_near.tag.outline_radius_m / Vector2(to_near.x, to_near.z).length())
	var off_centre: float = absf(fposmod(atan2(to_near.z, to_near.x), step) - step * 0.5)
	check(half_width - off_centre >= step * 0.5,
		"setup: the corridor Drifter sits on a pulse bin centre and is wider than a bin, so a ray must hit it")

	seed(PULSE_SEED)
	check(_player.emitter.try_pulse(), "the player pulses")
	check(_near.heard_count == 1 and _near.state == Drifter.State.INVESTIGATING, "the near Drifter hears the pulse")
	check(_near.target_position.distance_to(origin) < STILL_TOLERANCE_M, "it heads for the pulse origin")
	check(_far.heard_count == 0 and _far.state == Drifter.State.IDLE, "the far Drifter does not hear it")

	var frames: int = 0
	while _player.emitter.active and frames < MAX_WAVE_FRAMES:
		await get_tree().physics_frame
		frames += 1
	check(_near.tag.hit_count > 0, "the pulse hits the near Drifter (%d hits)" % _near.tag.hit_count)
	check(_near.tag.is_tagged(), "the near Drifter is red-tagged")
	check(_near.tag.pulse_shells == 1, "the pulse draws its whole body once, not just the side it hit")
	check(_tagged.has(_near), "Events.enemy_tagged fires for it")
	check(_far.tag.hit_count == 0, "the far Drifter, out of sight, is not tagged")

	# The player stays put; the Drifter walks to the pulse origin.
	await wait_physics_frames(WALK_FRAMES)
	var approach: float = near_start.distance_to(origin) - _near.global_position.distance_to(origin)
	check(approach > MIN_APPROACH_M, "the near Drifter walks towards the pulse origin (%.1f m closer)" % approach)
	check(_far.global_position.distance_to(far_start) < STILL_TOLERANCE_M, "the far Drifter stays put")
	check(not _near.tag.is_tagged(), "the tag fades after enemy_tag_lifetime_s")

	# Pulse, then move: a new pulse from somewhere else redirects it to the new origin, not the player.
	_player.emitter.cooldown_left = 0.0
	_player.global_position = _level.get_spawn("PlayerSpawn") + Vector3(0.0, 0.0, 3.0)
	await wait_physics_frames(2)
	var second_origin: Vector3 = _player.global_position
	check(_player.emitter.try_pulse(), "a second pulse fires after cooldown")
	_player.global_position = _level.get_spawn("PlayerSpawn") + Vector3(-3.0, 0.0, -3.0)
	await wait_physics_frames(2)
	check(_near.target_position.distance_to(second_origin) < STILL_TOLERANCE_M,
		"the Drifter targets where the pulse started, not where the player went")


func _on_enemy_tagged(enemy: Node3D, _distance: float) -> void:
	_tagged.append(enemy)
