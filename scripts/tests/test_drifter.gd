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
const DRIFTER_STEPS: String = "drifter"
## The second clue in the growl cooldown check, this far from the first.
const CLUE_STEP_M: float = 1.0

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
	await _check_label()

	# The player stays put; the Drifter walks to the pulse origin.
	await wait_physics_frames(WALK_FRAMES)
	var approach: float = near_start.distance_to(origin) - _near.global_position.distance_to(origin)
	check(approach > MIN_APPROACH_M, "the near Drifter walks towards the pulse origin (%.1f m closer)" % approach)
	check(_far.global_position.distance_to(far_start) < STILL_TOLERANCE_M, "the far Drifter stays put")
	var steps := _near.get_node_or_null("Footsteps") as Footsteps
	check(steps != null and steps.preset == DRIFTER_STEPS, "the Drifter carries Footsteps (preset %s)" % DRIFTER_STEPS)
	check(steps != null and steps.steps > 0 and steps.noises == 0,
		"its steps sound as it walks (%d), but make no noise for other enemies" % (steps.steps if steps else 0))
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

	# Growl cooldown: clues in quick succession (the player's footsteps) redirect it every time, but
	# only the first one growls.
	_near.growl_left = 0.0
	var growls: int = _near.alerts_played
	var silent: int = _near.alerts_silent
	var clue: Vector3 = second_origin + Vector3(0.0, 0.0, CLUE_STEP_M)
	check(_near.alert_to(second_origin) and _near.alert_to(clue), "two clues in a row both alert it")
	check(_near.alerts_played == growls + 1 and _near.alerts_silent == silent + 1,
		"it growls once, not for every clue, within growl_cooldown_s")
	check(_near.target_position.distance_to(clue) < STILL_TOLERANCE_M, "the silent alert still sends it to the newest clue")
	await wait_physics_frames(ceili(_near.growl_cooldown * Engine.physics_ticks_per_second) + 1)
	# By now it has seen the player and is chasing (busy); this is about the growl, so free it first.
	_near.state = Drifter.State.IDLE
	check(_near.alert_to(second_origin) and _near.alerts_played == growls + 2, "after the cooldown it growls again")


## The tag's world label: hidden while the sensor HUD (which this scene has, through its camera)
## marks the contact, shown in the palette's enemy colour without the HUD.
func _check_label() -> void:
	var hud := get_tree().get_first_node_in_group(SensorHud.GROUP)
	check(hud != null, "setup: the sensor HUD is up")
	await get_tree().process_frame
	check(not _near.tag.is_label_shown(), "the tag's world label stays hidden under the sensor HUD's marker")
	hud.remove_from_group(SensorHud.GROUP)
	await get_tree().process_frame
	var want: Color = SensorPalette.color(PulseTag.ENEMY_COLOR_KEY)
	var got: Color = _near.tag.label_color()
	check(_near.tag.is_label_shown() and Color(got, 1.0).is_equal_approx(Color(want, 1.0)),
		"without the HUD the label shows, in the active palette's enemy colour")
	hud.add_to_group(SensorHud.GROUP)


func _on_enemy_tagged(enemy: Node3D, _distance: float) -> void:
	_tagged.append(enemy)
