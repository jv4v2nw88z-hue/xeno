extends XenoTestScene
## Test: what an enemy hears and how it loses you. A noise carries noise radius x
## hearing_radius_mult in the open, but only x hearing_occluded_mult through a wall. When a clue
## leads nowhere (a noise, or the spot where it last saw you) it searches around it for search_s,
## then gives up: break the line of sight, keep quiet and it forgets you.
## Play (F6): a Drifter waits in the corridor and two in room B. Pulse (Space): the corridor one comes,
## the room B ones behind the wall don't. Let the corridor one see you, then run into room B and
## stand still in a corner: it walks to where it lost you, wanders around there and gives up.
## F3 shows each enemy's state (SEARCHING).

const DRIFTER_SCENE: PackedScene = preload("res://scenes/enemies/drifter.tscn")
const SETTLE_FRAMES: int = 10
const TARGET_TOLERANCE_M: float = 0.5
## A noise big enough to reach room B in the open, but not through the walls in between.
const NOISE_RADIUS_M: float = 25.0
## A spot in the corridor near room B's west wall, behind the wall from the room B Drifter.
const NEAR_NOISE := Vector3(8.0, 0.0, -1.0)
## Where the player hides: room B's far corner, out of sight of room A and the corridor.
const HIDING_SPOT := Vector3(24.0, 0.0, 6.5)
## Where the seeker stands in room A, and where the player stands in its sight.
const SEEKER_START := Vector3(-8.0, 0.0, -3.0)
const SEEN_SPOT := Vector3(-8.0, 0.0, -0.5)
const MAX_SEE_FRAMES: int = 60
## Room to spare beyond walking to the last seen spot and the whole search.
const EXTRA_SEARCH_FRAMES: int = 600

@onready var _level: GreyBoxLevel = $GreyBox01
@onready var _player: Player = $Player
## In the corridor, in plain view of room A through the doorway.
@onready var _open: Drifter = $OpenDrifter
## In room B behind its west wall.
@onready var _muffled: Drifter = $MuffledDrifter
## In room B's far corner, out of range.
@onready var _far: Drifter = $FarDrifter
## Made later in room A; it sees the player, then loses them.
var _seeker: Drifter


func setup() -> void:
	_player.global_position = _level.get_spawn("PlayerSpawn")
	if is_headless():
		# The sweep would give the player away to every Drifter it paints.
		_player.sweep.enabled = false


func run_checks() -> void:
	await wait_physics_frames(SETTLE_FRAMES)
	var mult: float = Data.num("enemies", "drifter.hearing_radius_mult")
	var occluded: float = Data.num("enemies", "drifter.hearing_occluded_mult")
	var origin: Vector3 = _player.global_position
	check(occluded > 0.0 and occluded < 1.0, "walls muffle a Drifter's hearing (hearing_occluded_mult %.2f)" % occluded)
	check(_open.global_position.distance_to(origin) < NOISE_RADIUS_M * mult * occluded,
		"setup: the corridor Drifter is near enough to hear even a muffled noise")
	var muffled_distance: float = _muffled.global_position.distance_to(origin)
	check(muffled_distance < NOISE_RADIUS_M * mult and muffled_distance > NOISE_RADIUS_M * mult * occluded,
		"setup: the room B Drifter is within the noise's open reach, beyond its muffled reach")
	check(_far.global_position.distance_to(origin) > NOISE_RADIUS_M * mult, "setup: the far Drifter is out of reach")

	# One noise at the player in room A.
	Events.noise_made.emit(origin, NOISE_RADIUS_M, self)
	check(_open.heard_count == 1 and _open.state == Enemy.State.INVESTIGATING
		and _open.target_position.distance_to(origin) < TARGET_TOLERANCE_M,
		"the Drifter with a clear line hears it and heads for the noise")
	check(_muffled.heard_count == 0 and _muffled.noises_muffled == 1 and _muffled.state == Enemy.State.IDLE,
		"the one behind walls doesn't: they cut its hearing to hearing_occluded_mult")
	check(_far.heard_count == 0 and _far.noises_muffled == 0, "the far one is out of reach anyway")

	# Through a wall it still hears what is close enough.
	Events.noise_made.emit(NEAR_NOISE, NOISE_RADIUS_M, self)
	check(_muffled.heard_count == 1 and _muffled.target_position.distance_to(NEAR_NOISE) < TARGET_TOLERANCE_M,
		"a noise just behind the wall (%.1f m) still reaches it" % _muffled.global_position.distance_to(NEAR_NOISE))
	_open.queue_free()
	_muffled.queue_free()
	_far.queue_free()

	await _check_hiding()


## The seeker sees the player and chases; the player runs off and hides. It goes to where it last saw
## them, searches there for search_s and gives up, never finding the player.
func _check_hiding() -> void:
	_seeker = DRIFTER_SCENE.instantiate() as Drifter
	_seeker.name = "SeekerDrifter"
	add_child(_seeker)
	_seeker.global_position = SEEKER_START
	_player.global_position = SEEN_SPOT
	var frames: int = 0
	while _seeker.state != Enemy.State.CHASING and frames < MAX_SEE_FRAMES:
		await get_tree().physics_frame
		frames += 1
	check(_seeker.state == Enemy.State.CHASING, "the seeker sees the player within sense_radius_m and chases")

	var last_seen: Vector3 = _player.global_position
	_player.global_position = HIDING_SPOT
	await wait_physics_frames(2)
	check(_seeker.state == Enemy.State.INVESTIGATING and _seeker.target_position.distance_to(last_seen) < TARGET_TOLERANCE_M,
		"out of sight, it heads for where it last saw the player, not where they went")

	var search_s: float = Data.num("enemies", "drifter.search_s")
	var radius: float = Data.num("enemies", "drifter.search_radius_m")
	var limit: int = ceili(search_s * Engine.physics_ticks_per_second) + EXTRA_SEARCH_FRAMES
	var searched: bool = false
	var strayed: float = 0.0
	var found: bool = false
	frames = 0
	while _seeker.searches_given_up == 0 and frames < limit:
		await get_tree().physics_frame
		frames += 1
		if _seeker.state == Enemy.State.SEARCHING:
			searched = true
			strayed = maxf(strayed, _flat(_seeker.target_position).distance_to(_flat(_seeker.search_centre)))
		if _seeker.state == Enemy.State.CHASING:
			found = true
	check(searched and _seeker.searches_started == 1, "at the spot it searches around (SEARCHING)")
	check(_flat(_seeker.search_centre).distance_to(_flat(last_seen)) < Data.num("enemies", "drifter.arrive_distance_m") + TARGET_TOLERANCE_M,
		"the search is centred where it lost the player")
	check(strayed <= radius + TARGET_TOLERANCE_M, "it checks spots within search_radius_m (%.1f of %.1f m)" % [strayed, radius])
	check(_seeker.searches_given_up == 1 and _seeker.state == Enemy.State.IDLE,
		"after search_s (%.0f s) it gives up and stands idle" % search_s)
	check(not found and _seeker.global_position.distance_to(_player.global_position) > Data.num("enemies", "drifter.sense_radius_m"),
		"it never found the hidden player")


func _flat(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)
