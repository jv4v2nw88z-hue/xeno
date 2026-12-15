extends XenoTestScene
## Test: the on-screen marker for live Survey beacons (Ines Varga). The sensor HUD draws a diamond
## and "BEACON <s>" (seconds it has left) on each live beacon on screen, and an edge arrow with its
## distance for one off screen. A beacon picked up or burnt out loses its marker.
## Play (F6): you are Ines. Q drops a beacon; walk away and its diamond follows it, then an arrow
## on the screen edge once it is off screen.

const SETTLE_FRAMES: int = 10
const UPDATE_FRAMES: int = 3
## Far enough that a beacon at the spawn is off screen.
const FAR_OFFSET: Vector3 = Vector3(0.0, 0.0, 60.0)
const NEAR_OFFSET: Vector3 = Vector3(0.0, 0.0, 4.0)
const TOLERANCE_M: float = 0.5
const TOLERANCE_PX: float = 4.0
const CAMERA_SETTLE_FRAMES: int = 120

@onready var _level: GreyBoxLevel = $GreyBox01
@onready var _player: Player = $Player
@onready var _camera: TopDownCamera = $Camera


func setup() -> void:
	_player.global_position = _level.get_spawn("PlayerSpawn")
	_player.sweep.enabled = false


func run_checks() -> void:
	await wait_physics_frames(SETTLE_FRAMES)
	var hud: SensorHud = _camera.sensor_hud
	var abilities: Abilities = _player.abilities
	check(hud != null, "the camera adds the sensor HUD")
	if hud == null:
		return
	check(abilities.kind == Abilities.SURVEY_BEACON, "Ines has the Survey beacon")
	check(hud.beacon_markers.is_empty(), "no beacon markers before one is dropped")

	# Drop one: a marker on it, on screen.
	var drop_at: Vector3 = _player.global_position
	check(abilities.try_use(), "she drops a beacon")
	var beacon: SurveyBeacon = abilities.last_beacon
	check(beacon != null and beacon.is_in_group(SurveyBeacon.GROUP), "a live beacon joins group survey_beacon")
	_player.global_position = drop_at + NEAR_OFFSET
	# Let the camera settle on the player, so this frame's view is last frame's.
	await wait_physics_frames(CAMERA_SETTLE_FRAMES)
	await get_tree().process_frame
	check(hud.beacon_markers.size() == 1, "one marker for one beacon (%d)" % hud.beacon_markers.size())
	if hud.beacon_markers.size() == 1:
		var marker: Dictionary = hud.beacon_markers[0]
		check(marker["beacon"] == beacon and marker["on_screen"], "it is on the beacon, on screen")
		var expected: Vector2 = get_viewport().get_camera_3d().unproject_position(beacon.global_position + Vector3.UP * Data.num("view", "sensor_marker_height_m"))
		check(Vector2(marker["screen_pos"]).distance_to(expected) < TOLERANCE_PX, "drawn where the beacon is on screen (%.1f px off)" % Vector2(marker["screen_pos"]).distance_to(expected))
		check(str(marker["label"]) == "BEACON %d s" % ceili(beacon.lifetime_left), "it shows the seconds left (%s)" % str(marker["label"]))
		check(absf(float(marker["distance"]) - NEAR_OFFSET.length()) < TOLERANCE_M, "and knows the distance (%.1f m)" % float(marker["distance"]))

	# Walk far away: an edge arrow with the distance.
	_player.global_position = drop_at + FAR_OFFSET
	await wait_physics_frames(SETTLE_FRAMES * 3)
	if hud.beacon_markers.size() == 1:
		var far: Dictionary = hud.beacon_markers[0]
		check(not far["on_screen"], "far away the beacon is off screen")
		var inner: Rect2 = Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size).grow(-Data.num("view", "sensor_edge_margin_px"))
		check(inner.grow(1.0).has_point(far["screen_pos"]), "its arrow sits on the screen edge")
		check(absf(float(far["distance"]) - FAR_OFFSET.length()) < TOLERANCE_M, "with the distance (%.0f m)" % float(far["distance"]))
	else:
		check(false, "the far beacon still has its marker")

	# Picked up: the marker goes.
	_player.global_position = drop_at
	await wait_physics_frames(UPDATE_FRAMES)
	check(abilities.try_use() and abilities.beacons_picked_up == 1, "she picks it back up")
	await wait_physics_frames(UPDATE_FRAMES)
	check(hud.beacon_markers.is_empty(), "a picked-up beacon has no marker")

	# Burnt out: the marker goes.
	check(abilities.try_use(), "she drops one again")
	var second: SurveyBeacon = abilities.last_beacon
	_player.global_position = drop_at + NEAR_OFFSET * 2.0
	await wait_physics_frames(UPDATE_FRAMES)
	check(hud.beacon_markers.size() == 1, "it gets a marker")
	second.lifetime_left = 0.0
	await wait_physics_frames(UPDATE_FRAMES)
	check(hud.beacon_markers.is_empty() and not is_instance_valid(second), "a burnt-out beacon has no marker")
