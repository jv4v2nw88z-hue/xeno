extends XenoTestScene
## Test: the sensor HUD. Range rings with metre labels around the player, the heading marker and
## aim bearing, brackets on tagged contacts on screen, edge arrows with distance for those off
## screen, and fake blips (Events.fake_blip) that look exactly like real ones.
## Play (F6): Space pulses; the Drifter in the corridor gets brackets, and an edge arrow when you
## walk away from it. F2 (or the "debug_reveal" key, F1) is unrelated; the rings follow you.

const SETTLE_FRAMES: int = 10
const MAX_WAVE_FRAMES: int = 240
const UPDATE_FRAMES: int = 3
const TOLERANCE_M: float = 0.5
const TOLERANCE_PX: float = 1.0
const TOLERANCE_DEG: float = 1.0
const FAR_BLIP_OFFSET: Vector3 = Vector3(80.0, 0.0, 0.0)
const NEAR_BLIP_OFFSET: Vector3 = Vector3(3.0, 0.0, 2.0)
const RIGHT_DEG: float = 90.0
const KILL_DAMAGE: float = 100000.0

@onready var _level: GreyBoxLevel = $GreyBox01
@onready var _player: Player = $Player
@onready var _drifter: Drifter = $Drifter
@onready var _camera: TopDownCamera = $Camera
@onready var _cloud: PointCloud = $PointCloud


func setup() -> void:
	_player.global_position = _level.get_spawn("PlayerSpawn")
	_drifter.global_position = _level.get_spawn("DrifterSpawnCorridor")
	_player.sweep.enabled = false


func run_checks() -> void:
	await wait_physics_frames(SETTLE_FRAMES)
	var hud: SensorHud = _camera.sensor_hud
	var tracker := get_tree().get_first_node_in_group(SensorContacts.GROUP) as SensorContacts
	check(hud != null and hud.is_in_group(SensorHud.GROUP), "the camera adds the sensor HUD")
	check(tracker != null, "the point cloud brings a contact tracker")
	if hud == null or tracker == null:
		return

	# Pure helpers.
	check(is_equal_approx(SensorHud.bearing_of(Vector3.FORWARD), 0.0), "screen up (world -Z) is bearing 0, FRONT")
	check(absf(SensorHud.bearing_of(Vector3.RIGHT) - RIGHT_DEG) < TOLERANCE_DEG, "world +X is bearing 90")
	var rect := Rect2(Vector2.ZERO, Vector2(100.0, 100.0))
	check(SensorHud.edge_point(rect, Vector2(300.0, 50.0)).distance_to(Vector2(100.0, 50.0)) < TOLERANCE_PX,
		"an off-screen point maps onto the screen edge towards it")

	# Rings.
	var radii: PackedFloat32Array = hud.ring_screen_radii
	check(radii.size() == Data.integer("view", "sensor_ring_count"), "one ring per sensor_ring_count (%d)" % radii.size())
	var growing: bool = radii.size() > 0 and radii[0] > 0.0
	for i: int in range(1, radii.size()):
		growing = growing and radii[i] > radii[i - 1]
	check(growing, "ring radii are worked out and grow outwards (%s px)" % str(radii))
	check(hud.rings_drawn == Data.flag("view", "sensor_range_rings_visible"),
		"range rings draw only when sensor_range_rings_visible is on (drawn: %s)" % hud.rings_drawn)
	check(hud.heading_drawn == Data.flag("view", "sensor_heading_visible"),
		"the heading ring draws only when sensor_heading_visible is on (drawn: %s)" % hud.heading_drawn)
	check(hud.markers.is_empty(), "no contact markers before anything is tagged")

	# Aim bearing.
	Input.action_press(&"aim_right", 1.0)
	await wait_physics_frames(SETTLE_FRAMES * 3)
	Input.action_release(&"aim_right")
	await wait_physics_frames(UPDATE_FRAMES)
	check(absf(hud.aim_bearing_deg - RIGHT_DEG) < TOLERANCE_DEG * 5.0, "aiming right shows bearing 090 (%.1f)" % hud.aim_bearing_deg)

	# A real tag.
	check(_player.emitter.try_pulse(), "the player pulses")
	var frames: int = 0
	while _player.emitter.active and frames < MAX_WAVE_FRAMES:
		await get_tree().physics_frame
		frames += 1
	await wait_physics_frames(UPDATE_FRAMES)
	check(tracker.is_tagged(_drifter), "the tracker knows the tagged Drifter")
	var marker: Dictionary = _marker_for(hud, _drifter.get_instance_id())
	check(not marker.is_empty(), "the HUD marks the tagged Drifter")
	if not marker.is_empty():
		var flat: float = Vector2(_drifter.global_position.x - _player.global_position.x, _drifter.global_position.z - _player.global_position.z).length()
		check(absf(float(marker["distance"]) - flat) < TOLERANCE_M, "its marker carries the distance (%.1f m)" % float(marker["distance"]))
		check(StringName(marker["type"]) == &"drifter", "its type is drifter (%s)" % str(marker["type"]))
		check(not marker["fake"], "it is not a fake")

	# Fake blips look like real ones: one off screen gets an edge arrow, one on screen brackets.
	var written: int = _cloud.total_written
	Events.fake_blip.emit(_player.global_position + FAR_BLIP_OFFSET)
	Events.fake_blip.emit(_player.global_position + NEAR_BLIP_OFFSET)
	check(_cloud.total_written - written == 2 * Data.integer("pulse", "fake_blip_shell_points"),
		"a fake blip paints a red body shell like a real tag")
	await wait_physics_frames(UPDATE_FRAMES)
	var far: Dictionary = {}
	var near: Dictionary = {}
	for m: Dictionary in hud.markers:
		if m["fake"]:
			if m["on_screen"]:
				near = m
			else:
				far = m
	check(not far.is_empty(), "a fake blip far off screen gets an edge arrow")
	if not far.is_empty():
		var inner: Rect2 = hud.get_node("Overlay").get_rect().grow(-Data.num("view", "sensor_edge_margin_px"))
		var at: Vector2 = far["screen_pos"]
		check(absf(at.x - inner.end.x) < TOLERANCE_PX, "the arrow sits on the right edge, towards the blip (x %.0f)" % at.x)
		check(absf(float(far["distance"]) - FAR_BLIP_OFFSET.length()) < TOLERANCE_M, "the arrow carries the distance")
	check(not near.is_empty(), "a fake blip on screen gets brackets like a real contact")

	# The director's own horror tool (Agent 2) reaches the HUD through Events.fake_blip.
	var tools := HorrorTools.new()
	tools.name = "HorrorTools"
	add_child(tools)
	var spot: Vector3 = tools.fake_blip()
	await wait_physics_frames(UPDATE_FRAMES)
	var shown: bool = false
	for m: Dictionary in hud.markers:
		if m["fake"] and tracker.contacts().any(func(c: Dictionary) -> bool: return c["id"] == m["id"] and Vector3(c["position"]).distance_to(spot) < TOLERANCE_M):
			shown = true
	check(tools.fake_blips == 1 and shown, "the director's fake blip (HorrorTools.fake_blip) shows on the sensor HUD")

	# Everything fades with the tag lifetime.
	await wait_physics_frames(ceili(Data.num("pulse", "enemy_tag_lifetime_s") * Engine.physics_ticks_per_second) + UPDATE_FRAMES)
	check(tracker.contact_count() == 0, "contacts fade after enemy_tag_lifetime_s")
	check(hud.markers.is_empty(), "and their markers go")

	# A kill drops the contact at once.
	Events.enemy_tagged.emit(_drifter, 1.0)
	await wait_physics_frames(UPDATE_FRAMES)
	check(tracker.is_tagged(_drifter), "a new tag is tracked")
	Events.enemy_killed.emit(_drifter, _drifter.global_position)
	check(not tracker.is_tagged(_drifter), "a killed enemy's contact goes at once")

	# Dead: sensors off.
	Events.fake_blip.emit(_player.global_position + NEAR_BLIP_OFFSET)
	_player.take_damage(KILL_DAMAGE, _player.global_position)
	await wait_physics_frames(UPDATE_FRAMES)
	check(_player.dead and hud.markers.is_empty(), "when the player dies the sensor HUD goes dark")


func _marker_for(hud: SensorHud, id: int) -> Dictionary:
	for m: Dictionary in hud.markers:
		if int(m["id"]) == id:
			return m
	return {}
