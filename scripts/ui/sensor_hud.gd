class_name SensorHud
extends CanvasLayer
## The sensor HUD (docs/08-art-audio.md, reference screenshot 1), drawn in screen space over the
## 3D view: range rings in metres around the player, a heading marker ("0° FRONT", screen up)
## with ticks and the current aim bearing, and markers for tagged contacts. A contact on screen
## gets corner brackets; one off screen gets an arrow on the screen edge with its distance.
## Fake blips from the director (Events.fake_blip, via SensorContacts) draw exactly like real ones.
## A last-seen ghost on screen (LastSeenGhosts) gets a dim "NAME?" label that fades with it.
## While the focus beam (FocusBeam) is on an enemy, a readout beside it shows its name, type and
## distance. Each live Survey beacon (group "survey_beacon") gets a diamond and "BEACON" with the
## seconds it has left; one off screen gets an edge arrow with its distance, like a contact.
## Readability without colour: contact markers blink in a rhythm per enemy type
## (view.json blink_rhythms), so a Stalker's fast flicker reads apart from a Drifter's slow beat.
##
## The rings are world circles on the floor, projected, so they match the perspective of the
## points. The range rings and the heading ring are hidden by default (view.json
## sensor_range_rings_visible, sensor_heading_visible; off since Dec 15, 2026, for a darker screen);
## contact, ghost, beacon and focus markers always draw. Everything is a few hundred projected vertices a frame, never a loop over points.
## TopDownCamera adds this scene when data/view.json sensor_hud_enabled is on. When the player is
## dead the sensors are off and nothing is drawn.
## Look: data/view.json (sensor_*, hud_*, beacon_color). Colours come through SensorPalette and are
## read again when the player picks another palette (Events.palette_changed). Text uses the UI
## theme's font (UiTheme) with a dark outline (data/ui.json font.hud_outline_px, colours.outline) so
## it reads over bright points; beacon look: data/hud.json look.beacon_*.

const GROUP: StringName = &"sensor_hud"
const VIEW_FILE: String = "view"
const HEADING_TEXT: String = "0° FRONT"
const RING_LABEL: String = "%d m"
const DISTANCE_LABEL: String = "%d m"
const BEARING_LABEL: String = "%03d°"
const GHOST_LABEL: String = "%s?"
const BEACON_LABEL: String = "BEACON %d s"
const FOCUS_LABEL: String = "%s\nTYPE %s\n%.1f m"
const FULL_TURN_DEG: float = 360.0
## Contacts and arrows are drawn in this order of corners: top-left, top-right, bottom-right, bottom-left.
const CORNERS: Array[Vector2] = [Vector2(-1.0, -1.0), Vector2(1.0, -1.0), Vector2(1.0, 1.0), Vector2(-1.0, 1.0)]
const TEXT_GAP_PX: float = 4.0
const RHYTHMS_KEY: String = "blink_rhythms"
const DEFAULT_RHYTHM: String = "default"
const HUD_FILE: String = "hud"
const UI_FILE: String = "ui"
const HALF: float = 0.5

## What was drawn last frame, for tests: one entry per contact,
## {id, screen_pos, on_screen, distance, type, name, fake}.
var markers: Array[Dictionary] = []
## Last-seen ghosts on screen last frame, for tests: {id, screen_pos, name, life}.
var ghost_markers: Array[Dictionary] = []
## Survey beacons last frame, for tests: {beacon, screen_pos, on_screen, distance, label}.
var beacon_markers: Array[Dictionary] = []
## The focus readout drawn last frame ("" when none), for tests.
var focus_text: String = ""
## Screen radius (px, horizontal) of each range ring last frame, for tests.
var ring_screen_radii: PackedFloat32Array = PackedFloat32Array()
## Aim bearing last frame, in degrees clockwise from screen up (worked out even when the heading
## ring is hidden).
var aim_bearing_deg: float = 0.0
## Whether the range rings and the heading ring were drawn last frame, for tests
## (view.json sensor_range_rings_visible, sensor_heading_visible).
var rings_drawn: bool = false
var heading_drawn: bool = false

var _overlay: Control
var _font: Font
var _bold: Font
var _outline_px: int
var _outline_color: Color
var _beacon_fill_alpha: float
var _beacon_dot_px: float
var _beacon_line_px: float
var _font_size: int
var _ring_step: float
var _ring_count: int
var _ring_segments: int
var _ring_width: float
var _ring_label_bearing: float
var _rings_visible: bool
var _heading_visible: bool
var _heading_ring: int
var _tick_deg: float
var _tick_px: float
var _major_tick_px: float
var _caret_px: float
var _edge_margin: float
var _arrow_px: float
var _bracket_px: float
var _bracket_arm_px: float
var _marker_height: float
var _ring_color: Color
var _text_color: Color
var _enemy_color: Color
var _ghost_color: Color
var _beacon_color: Color
var _beacon_px: float
var _focus_offset: Vector2
var _blink_min_alpha: float
var _clock: float = 0.0


func _ready() -> void:
	add_to_group(GROUP)
	_overlay = $Overlay
	_overlay.draw.connect(_draw_overlay)
	_font = UiTheme.font()
	_bold = UiTheme.font(true)
	_outline_px = Data.integer(UI_FILE, "font.hud_outline_px")
	_beacon_fill_alpha = Data.num(HUD_FILE, "look.beacon_fill_alpha")
	_beacon_dot_px = Data.num(HUD_FILE, "look.beacon_dot_px")
	_beacon_line_px = Data.num(HUD_FILE, "look.beacon_line_px")
	_font_size = Data.integer(VIEW_FILE, "sensor_font_size")
	_ring_step = Data.num(VIEW_FILE, "sensor_ring_step_m")
	_ring_count = Data.integer(VIEW_FILE, "sensor_ring_count")
	_ring_segments = Data.integer(VIEW_FILE, "sensor_ring_segments")
	_ring_width = Data.num(VIEW_FILE, "sensor_ring_width_px")
	_ring_label_bearing = Data.num(VIEW_FILE, "sensor_ring_label_bearing_deg")
	_rings_visible = Data.flag(VIEW_FILE, "sensor_range_rings_visible")
	_heading_visible = Data.flag(VIEW_FILE, "sensor_heading_visible")
	_heading_ring = Data.integer(VIEW_FILE, "sensor_heading_ring")
	_tick_deg = Data.num(VIEW_FILE, "sensor_heading_tick_deg")
	_tick_px = Data.num(VIEW_FILE, "sensor_heading_tick_px")
	_major_tick_px = Data.num(VIEW_FILE, "sensor_heading_major_tick_px")
	_caret_px = Data.num(VIEW_FILE, "sensor_aim_caret_px")
	_edge_margin = Data.num(VIEW_FILE, "sensor_edge_margin_px")
	_arrow_px = Data.num(VIEW_FILE, "sensor_arrow_px")
	_bracket_px = Data.num(VIEW_FILE, "sensor_bracket_px")
	_bracket_arm_px = Data.num(VIEW_FILE, "sensor_bracket_arm_px")
	_marker_height = Data.num(VIEW_FILE, "sensor_marker_height_m")
	_beacon_px = Data.num(VIEW_FILE, "sensor_beacon_px")
	_read_colors()
	Events.palette_changed.connect(_on_palette_changed)
	_blink_min_alpha = Data.num(VIEW_FILE, "blink_min_alpha")
	_focus_offset = Vector2(Data.num(VIEW_FILE, "sensor_focus_offset_px"), -Data.num(VIEW_FILE, "sensor_focus_offset_px"))


func _read_colors() -> void:
	_ring_color = SensorPalette.color("hud_ring_color")
	_text_color = SensorPalette.color("hud_text_color")
	_enemy_color = SensorPalette.color("enemy_color")
	_ghost_color = SensorPalette.color("ghost_color")
	_beacon_color = SensorPalette.color("beacon_color")
	_outline_color = UiTheme.color("outline")


func _on_palette_changed(_palette: String) -> void:
	_read_colors()


## The colour drawn for `key` ("enemy_color", "beacon_color", ...) right now, for tests.
func drawn_color(key: String) -> Color:
	match key:
		"hud_ring_color":
			return _ring_color
		"hud_text_color":
			return _text_color
		"enemy_color":
			return _enemy_color
		"ghost_color":
			return _ghost_color
		"beacon_color":
			return _beacon_color
	push_error("SensorHud: no drawn colour %s" % key)
	return Color.BLACK


func _process(delta: float) -> void:
	_clock += delta
	_update_markers()
	_overlay.queue_redraw()


## Whether a marker for an enemy of `type` is in the "on" part of its blink at time `t` (seconds).
## Each type blinks with its own period and duty (view.json blink_rhythms; unknown types: default).
static func blink_on(type: StringName, t: float) -> bool:
	var rhythm: String = "%s.%s" % [RHYTHMS_KEY, type]
	if not Data.has_value(VIEW_FILE, rhythm):
		rhythm = "%s.%s" % [RHYTHMS_KEY, DEFAULT_RHYTHM]
	var period: float = Data.num(VIEW_FILE, rhythm + ".period_s")
	if period <= 0.0:
		return true
	return fposmod(t, period) / period < Data.num(VIEW_FILE, rhythm + ".duty")


## World direction on the floor for a bearing in degrees clockwise from screen up (world -Z).
static func bearing_dir(bearing_deg: float) -> Vector3:
	var b: float = deg_to_rad(bearing_deg)
	return Vector3(sin(b), 0.0, -cos(b))


## Bearing in degrees (0..360, clockwise from screen up) of a direction on the floor.
static func bearing_of(dir: Vector3) -> float:
	return fposmod(rad_to_deg(atan2(dir.x, -dir.z)), FULL_TURN_DEG)


## Where a point off screen is shown: on the inner rectangle `rect`, along the line from its
## centre towards `screen_pos`.
static func edge_point(rect: Rect2, screen_pos: Vector2) -> Vector2:
	var centre: Vector2 = rect.get_center()
	var d: Vector2 = screen_pos - centre
	if d.is_zero_approx():
		return centre
	var half: Vector2 = rect.size * 0.5
	var t: float = INF
	if not is_zero_approx(d.x):
		t = minf(t, half.x / absf(d.x))
	if not is_zero_approx(d.y):
		t = minf(t, half.y / absf(d.y))
	return centre + d * t


func _player() -> Node3D:
	return get_tree().get_first_node_in_group(Player.GROUP) as Node3D


func _sensors_on(player: Node3D) -> bool:
	return player != null and not ("dead" in player and player.get("dead"))


func _inner_rect() -> Rect2:
	return _overlay.get_rect().grow(-_edge_margin)


func _update_markers() -> void:
	markers.clear()
	ghost_markers.clear()
	beacon_markers.clear()
	var camera: Camera3D = get_viewport().get_camera_3d()
	var player: Node3D = _player()
	if camera == null or not _sensors_on(player):
		return
	var inner: Rect2 = _inner_rect()
	_update_beacons(camera, player, inner)
	var ghosts := get_tree().get_first_node_in_group(LastSeenGhosts.GROUP) as LastSeenGhosts
	if ghosts != null:
		for ghost: Dictionary in ghosts.ghosts():
			var spot: Vector3 = Vector3(ghost["position"]) + Vector3.UP * _marker_height
			var px: Vector2 = camera.unproject_position(spot)
			if not camera.is_position_behind(spot) and inner.has_point(px):
				ghost_markers.append({"id": ghost["id"], "screen_pos": px, "name": ghost["name"], "life": ghosts.life_fraction(ghost)})
	var tracker := get_tree().get_first_node_in_group(SensorContacts.GROUP) as SensorContacts
	if tracker == null:
		return
	var from: Vector3 = player.global_position
	for contact: Dictionary in tracker.contacts():
		var pos: Vector3 = contact["position"]
		var world: Vector3 = pos + Vector3.UP * _marker_height
		var screen: Vector2 = camera.unproject_position(world)
		var on_screen: bool = not camera.is_position_behind(world) and inner.has_point(screen)
		markers.append({"id": contact["id"], "screen_pos": screen if on_screen else edge_point(inner, screen),
			"on_screen": on_screen, "distance": Vector2(pos.x - from.x, pos.z - from.z).length(),
			"type": contact["type"], "name": contact["name"], "fake": contact["fake"],
			"life": tracker.life_fraction(contact), "toward": screen})


func _update_beacons(camera: Camera3D, player: Node3D, inner: Rect2) -> void:
	var from: Vector3 = player.global_position
	for node: Node in get_tree().get_nodes_in_group(SurveyBeacon.GROUP):
		var beacon := node as SurveyBeacon
		if beacon == null or beacon.is_queued_for_deletion():
			continue
		var pos: Vector3 = beacon.global_position
		var world: Vector3 = pos + Vector3.UP * _marker_height
		var screen: Vector2 = camera.unproject_position(world)
		var on_screen: bool = not camera.is_position_behind(world) and inner.has_point(screen)
		beacon_markers.append({"beacon": beacon, "screen_pos": screen if on_screen else edge_point(inner, screen),
			"on_screen": on_screen, "distance": Vector2(pos.x - from.x, pos.z - from.z).length(),
			"label": BEACON_LABEL % ceili(maxf(beacon.lifetime_left, 0.0)), "toward": screen})


func _draw_overlay() -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	var player: Node3D = _player()
	rings_drawn = false
	heading_drawn = false
	if camera == null or not _sensors_on(player):
		return
	var centre: Vector3 = player.get_global_transform_interpolated().origin
	_draw_rings(camera, centre)
	_draw_heading(camera, centre, player)
	_draw_beacons()
	_draw_markers()
	_draw_focus(camera)


func _ground_screen(camera: Camera3D, centre: Vector3, bearing_deg: float, radius: float) -> Vector2:
	return camera.unproject_position(centre + bearing_dir(bearing_deg) * radius)


## The range rings in metres. Their screen radii are always worked out (tests); they are drawn only
## when view.json sensor_range_rings_visible is on.
func _draw_rings(camera: Camera3D, centre: Vector3) -> void:
	rings_drawn = _rings_visible and _ring_count > 0
	ring_screen_radii.resize(_ring_count)
	var centre_px: Vector2 = camera.unproject_position(centre)
	var step: float = FULL_TURN_DEG / float(_ring_segments)
	for ring: int in _ring_count:
		var radius: float = _ring_step * float(ring + 1)
		ring_screen_radii[ring] = absf(_ground_screen(camera, centre, FULL_TURN_DEG * 0.25, radius).x - centre_px.x)
		if not _rings_visible:
			continue
		var line := PackedVector2Array()
		line.resize(_ring_segments + 1)
		for i: int in _ring_segments + 1:
			line[i] = _ground_screen(camera, centre, step * float(i), radius)
		_overlay.draw_polyline(line, _ring_color, _ring_width, true)
		var label_at: Vector2 = _ground_screen(camera, centre, _ring_label_bearing, radius)
		_draw_text(_font, label_at + Vector2(TEXT_GAP_PX, -TEXT_GAP_PX), RING_LABEL % roundi(radius), _text_color)


## The heading ring ("0° FRONT", ticks, the aim caret and bearing). Drawn only when view.json
## sensor_heading_visible is on; the aim bearing is worked out either way.
func _draw_heading(camera: Camera3D, centre: Vector3, player: Node3D) -> void:
	if "aim_direction" in player:
		aim_bearing_deg = bearing_of(player.get("aim_direction"))
	if not _heading_visible:
		return
	heading_drawn = true
	var radius: float = _ring_step * float(clampi(_heading_ring, 1, maxi(_ring_count, 1)))
	var centre_px: Vector2 = camera.unproject_position(centre)
	var ticks: int = maxi(roundi(FULL_TURN_DEG / _tick_deg), 1)
	for i: int in ticks:
		var bearing: float = _tick_deg * float(i)
		var at: Vector2 = _ground_screen(camera, centre, bearing, radius)
		var out: Vector2 = (at - centre_px).normalized()
		var length: float = _major_tick_px if i == 0 else _tick_px
		_overlay.draw_line(at, at + out * length, _text_color if i == 0 else _ring_color, _ring_width, true)
	var front: Vector2 = _ground_screen(camera, centre, 0.0, radius) + Vector2(0.0, -_major_tick_px - TEXT_GAP_PX)
	_draw_centred(HEADING_TEXT, front, _text_color)
	if not "aim_direction" in player:
		return
	var tip: Vector2 = _ground_screen(camera, centre, aim_bearing_deg, radius)
	var dir: Vector2 = (tip - centre_px).normalized()
	_draw_arrow(tip, dir, _caret_px, _text_color)
	_draw_text(_font, tip + dir * (_caret_px + TEXT_GAP_PX), BEARING_LABEL % roundi(aim_bearing_deg), _text_color)


func _draw_markers() -> void:
	for ghost: Dictionary in ghost_markers:
		var dim: Color = _ghost_color
		dim.a = float(ghost["life"])
		_draw_centred(GHOST_LABEL % str(ghost["name"]), Vector2(ghost["screen_pos"]) - Vector2(0.0, _bracket_px), dim)
	var centre: Vector2 = _inner_rect().get_center()
	for marker: Dictionary in markers:
		var at: Vector2 = marker["screen_pos"]
		var color: Color = _enemy_color
		var beat: float = 1.0 if blink_on(StringName(marker["type"]), _clock) else _blink_min_alpha
		color.a = float(marker["life"]) * beat
		marker["alpha"] = color.a
		if marker["on_screen"]:
			_draw_brackets(at, color)
		else:
			var dir: Vector2 = (Vector2(marker["toward"]) - centre).normalized()
			_draw_arrow(at, dir, _arrow_px, color)
			var label_at: Vector2 = at - dir * (_arrow_px + _font_size)
			_draw_centred(DISTANCE_LABEL % roundi(float(marker["distance"])), label_at, color)


func _draw_beacons() -> void:
	var centre: Vector2 = _inner_rect().get_center()
	for marker: Dictionary in beacon_markers:
		var at: Vector2 = marker["screen_pos"]
		if marker["on_screen"]:
			_draw_diamond(at, _beacon_px, _beacon_color)
			_draw_centred(str(marker["label"]), at + Vector2(0.0, _beacon_px + _font_size), _beacon_color, _bold)
		else:
			var dir: Vector2 = (Vector2(marker["toward"]) - centre).normalized()
			_draw_arrow(at, dir, _arrow_px, _beacon_color)
			var label_at: Vector2 = at - dir * (_arrow_px + _font_size)
			_draw_centred(DISTANCE_LABEL % roundi(float(marker["distance"])), label_at, _beacon_color)


## A diamond outline (a square on its corner) of half-size `half` around `at`: beacons, which
## read apart from the square contact brackets by shape as well as colour.
func _draw_diamond(at: Vector2, half: float, color: Color) -> void:
	var corners := PackedVector2Array([at + Vector2(0.0, -half), at + Vector2(half, 0.0),
		at + Vector2(0.0, half), at + Vector2(-half, 0.0)])
	_overlay.draw_colored_polygon(corners, Color(color, color.a * _beacon_fill_alpha))
	var outline := corners.duplicate()
	outline.append(corners[0])
	# A dark edge under the coloured one, so the diamond reads over bright points.
	_overlay.draw_polyline(outline, _outline_color, _beacon_line_px + _outline_px * HALF, true)
	_overlay.draw_polyline(outline, color, _beacon_line_px, true)
	_overlay.draw_circle(at, _beacon_dot_px, color)


func _draw_focus(camera: Camera3D) -> void:
	focus_text = ""
	var beam := get_tree().get_first_node_in_group(FocusBeam.GROUP) as FocusBeam
	if beam == null:
		return
	var reading: Dictionary = beam.readout()
	if reading.is_empty():
		return
	var enemy: Node3D = reading["enemy"]
	var spot: Vector3 = enemy.get_global_transform_interpolated().origin + Vector3.UP * _marker_height
	if camera.is_position_behind(spot):
		return
	var at: Vector2 = camera.unproject_position(spot)
	var color: Color = _enemy_color
	color.a = float(reading["life"])
	focus_text = FOCUS_LABEL % [str(reading["name"]), str(reading["type"]), float(reading["distance"])]
	_draw_brackets(at, color)
	var outline := Color(_outline_color, _outline_color.a * color.a)
	_overlay.draw_multiline_string_outline(_bold, at + _focus_offset, focus_text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, _font_size, -1, _outline_px, outline)
	_overlay.draw_multiline_string(_bold, at + _focus_offset, focus_text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, _font_size, -1, color)


func _draw_brackets(at: Vector2, color: Color) -> void:
	for corner: Vector2 in CORNERS:
		var c: Vector2 = at + corner * _bracket_px
		_overlay.draw_line(c, c - Vector2(corner.x, 0.0) * _bracket_arm_px, color, _ring_width, true)
		_overlay.draw_line(c, c - Vector2(0.0, corner.y) * _bracket_arm_px, color, _ring_width, true)


## A filled triangle with its tip at `tip`, pointing along `dir`.
func _draw_arrow(tip: Vector2, dir: Vector2, size: float, color: Color) -> void:
	# No direction, or a tip far off the screen (a ground point projected near the horizon, as when
	# the camera is still catching up after a floor swap): Godot can't fill that triangle.
	if not dir.is_finite() or dir.is_zero_approx() or not Rect2(Vector2.ZERO, _overlay.size).grow(size).has_point(tip):
		return
	var side: Vector2 = Vector2(-dir.y, dir.x) * size * 0.5
	var back: Vector2 = tip - dir * size
	_overlay.draw_colored_polygon(PackedVector2Array([tip, back + side, back - side]), color)


func _draw_centred(text: String, at: Vector2, color: Color, font: Font = null) -> void:
	var f: Font = _font if font == null else font
	var size: Vector2 = f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, _font_size)
	_draw_text(f, at - Vector2(size.x * 0.5, 0.0), text, color)


## Text with a dark outline under it (as faint as the text, so fading labels fade whole).
func _draw_text(font: Font, at: Vector2, text: String, color: Color) -> void:
	var outline := Color(_outline_color, _outline_color.a * color.a)
	_overlay.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, _font_size, _outline_px, outline)
	_overlay.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, _font_size, color)
