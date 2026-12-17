extends XenoTestScene
## Test: last-seen ghosts. When a tag fades, a dim ring and outline stay where the enemy was last
## seen and fade over ghost_lifetime_s. A new tag or a kill clears the ghost; fake blips leave
## ghosts too.
## Play (F6): Space pulses the Drifter in the corridor; when its red tag fades a dim ghost and a
## "DRIFTER?" label stay where it was, while the real Drifter walks on in the dark.

const SETTLE_FRAMES: int = 10
const MAX_WAVE_FRAMES: int = 240
const UPDATE_FRAMES: int = 3
const TOLERANCE_M: float = 0.3
const BLIP_OFFSET: Vector3 = Vector3(4.0, 0.0, 3.0)
## Where the Drifter starts, from the player along the corridor: close enough that its ghost stays
## on screen with the close camera (the HUD labels only ghosts on screen).
const DRIFTER_OFFSET: Vector3 = Vector3(5.0, 0.0, 0.0)

@onready var _level: GreyBoxLevel = $GreyBox01
@onready var _player: Player = $Player
@onready var _drifter: Drifter = $Drifter
@onready var _camera: TopDownCamera = $Camera


func setup() -> void:
	_player.global_position = _level.get_spawn("PlayerSpawn")
	_drifter.global_position = _player.global_position + DRIFTER_OFFSET
	_player.sweep.enabled = false
	# The Drifter may reach and kill the player during the long waits; the slow-motion death camera
	# would then stretch the ghost's fade past the frames counted here. Deaths aren't tested here.
	_camera.death_cam.enabled = false


func run_checks() -> void:
	await wait_physics_frames(SETTLE_FRAMES)
	var ghosts := get_tree().get_first_node_in_group(LastSeenGhosts.GROUP) as LastSeenGhosts
	check(ghosts != null, "the point cloud brings a ghost layer")
	if ghosts == null:
		return
	check(ghosts.layers & TopDownCamera.UNSEEN_LAYER_BIT == 0, "ghosts are drawn on a seen layer")
	var tag_frames: int = ceili(Data.num("pulse", "enemy_tag_lifetime_s") * Engine.physics_ticks_per_second)
	var ghost_frames: int = ceili(Data.num("pulse", "ghost_lifetime_s") * Engine.physics_ticks_per_second)
	var per_ghost: int = Data.integer("pulse", "ghost_ring_points") + Data.integer("pulse", "ghost_shell_points")
	var id: int = _drifter.get_instance_id()

	check(_player.emitter.try_pulse(), "the player pulses")
	var frames: int = 0
	while _player.emitter.active and frames < MAX_WAVE_FRAMES:
		await get_tree().physics_frame
		frames += 1
	check(_drifter.tag.is_tagged(), "the Drifter is tagged")
	check(ghosts.ghost_count() == 0, "no ghost while the tag is live")

	# Wait for the tag to fade; note where the Drifter was at that moment.
	var tracker := get_tree().get_first_node_in_group(SensorContacts.GROUP) as SensorContacts
	var last_seen: Vector3 = _drifter.global_position
	frames = 0
	while tracker.is_tagged(_drifter) and frames < tag_frames * 2:
		last_seen = _drifter.global_position
		await get_tree().process_frame
		frames += 1
	await get_tree().process_frame
	var ghost: Dictionary = ghosts.ghost_for(id)
	check(not ghost.is_empty(), "when the tag fades a ghost appears")
	if not ghost.is_empty():
		check(Vector3(ghost["position"]).distance_to(last_seen) < TOLERANCE_M, "it stands where the Drifter was last seen")
		check(StringName(ghost["type"]) == &"drifter", "it knows what it was (%s)" % str(ghost["type"]))
	check(ghosts.points_written == per_ghost, "one ghost writes ring + outline points once (%d)" % ghosts.points_written)
	await wait_physics_frames(UPDATE_FRAMES)
	var hud: SensorHud = _camera.sensor_hud
	var labelled: bool = false
	for m: Dictionary in hud.ghost_markers:
		labelled = labelled or int(m["id"]) == id
	check(labelled, "the sensor HUD labels the ghost on screen")

	# A new tag clears it.
	Events.enemy_tagged.emit(_drifter, 1.0)
	check(ghosts.ghost_count() == 0, "a new tag clears the enemy's ghost at once")

	# It fades on its own after ghost_lifetime_s.
	await wait_physics_frames(tag_frames + UPDATE_FRAMES)
	check(ghosts.ghost_count() == 1, "the new tag fades into a fresh ghost")
	await wait_physics_frames(ghost_frames + UPDATE_FRAMES)
	check(ghosts.ghost_count() == 0, "the ghost fades after ghost_lifetime_s")

	# A kill while tagged leaves no ghost; a kill clears an existing ghost.
	Events.enemy_tagged.emit(_drifter, 1.0)
	await wait_physics_frames(UPDATE_FRAMES)
	Events.enemy_killed.emit(_drifter, _drifter.global_position)
	await wait_physics_frames(tag_frames + UPDATE_FRAMES)
	check(ghosts.ghost_count() == 0, "a killed enemy leaves no ghost")

	# Fake blips fade into ghosts like real contacts.
	Events.fake_blip.emit(_player.global_position + BLIP_OFFSET)
	await wait_physics_frames(tag_frames + UPDATE_FRAMES)
	check(ghosts.ghost_count() == 1, "a fake blip leaves a ghost too, like a real contact")

	# The slot pool never grows: more ghosts than slots reuse the oldest.
	for i: int in ghosts.max_ghosts + 2:
		ghosts.add_ghost(-1000 - i, _player.global_position, &"unknown", "CONTACT")
	check(ghosts.ghost_count() == ghosts.max_ghosts, "at most max_ghosts ghosts at once (%d)" % ghosts.ghost_count())
