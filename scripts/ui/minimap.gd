class_name Minimap
extends Control
## The HUD minimap (top right) and the objective line right above it (docs/decisions.md,
## 2026-12-14: a marker, never a guide line on screen).
##
## Pillar 1, "you only see what you scan": the map draws ONLY the lidar points. Its SubViewport has
## its own World3D holding one MultiMeshInstance3D that shares the PointCloud's MultiMesh (the same
## GPU buffer, nothing copied), on the seen render layer, and an orthographic camera that draws
## that layer only. No wall, prop or enemy body is ever in that world, so the unscanned layout
## cannot show. The one exception is map memory: every room you have scanned on this floor, in this
## run or an earlier one, stays as a faint line (MapMemory's outline mesh, mirrored into the map's
## world), since it was scanned too.
## The map's dots are drawn bigger than the game's (hud.json minimap_point_size_*), or at map scale
## they would be smaller than a pixel.
##
## North up: screen up is world -Z, like the game camera. The map follows the node `follow` (the
## player) and refreshes at hud.json minimap_hz, not every frame: camera move, one render
## (UPDATE_ONCE) and the marks. Hidden while the player is dead (the sensors are off).
## Marks: a player arrow (aim direction) and one objective marker (ObjectiveTracker): a diamond on
## the map, or an arrow on its edge pointing at a target the map doesn't reach.
## Look: the shared UI theme (UiTheme, data/ui.json): a dark plate with a thin edge and corner
## brackets, the player arrow in bright text colour, the marker in the accent (pickup and door) amber;
## all follow the sensor palette. Sizes and text: data/hud.json.

const HUD_FILE: String = "hud"
const SEEN_RENDER_LAYER_BIT: int = 1
const POINT_CLOUD_GROUP: StringName = &"point_cloud"
const MAP_MEMORY_FILE: String = "map_memory"
const PLAYER_GROUP: StringName = &"player"
const NOW_PARAM: StringName = &"now"
const PLAYER_POS_PARAM: StringName = &"player_pos"
const QUAD_SIZE_PARAM: StringName = &"point_size"
const POINTS_SIZE_PARAM: StringName = &"point_size_px"
## Camera basis looking straight down with screen up = world -Z and screen right = world +X.
const TOP_DOWN_BASIS: Basis = Basis(Vector3.RIGHT, Vector3.FORWARD, Vector3.UP)
const CAMERA_NEAR_M: float = 0.05
## Room below the camera's far plane under the floor, so points at y = 0 are never cut.
const CAMERA_FAR_MARGIN_M: float = 10.0
## Label box height as a multiple of the font size (one line plus room for the outline).
const TEXT_LINE_FACTOR: float = 1.5
const HALF: float = 0.5

## The node the map is centred on (the player). Null: the first node in group "player".
var follow: Node3D
var tracker: ObjectiveTracker

## What the last refresh drew, for tests: the marker's centre in map pixels from the map centre,
## whether it is clamped to the edge (target off the map), and its direction from the centre.
var marker_visible: bool = false
var marker_offset: Vector2 = Vector2.ZERO
var marker_clamped: bool = false
var marker_direction: Vector2 = Vector2.ZERO
## Map refreshes so far (tests, stress bench).
var refreshes: int = 0

var _interval: float
var _timer: float = 0.0
var _size_px: float
var _radius_m: float
var _height_m: float
var _point_size_m: float
var _point_size_px: float
var _viewport: SubViewport
var _camera: Camera3D
var _points: MultiMeshInstance3D
var _material: ShaderMaterial
var _cloud: PointCloud
var _cloud_points_mode: bool = false
var _label: Label
var _marks: MinimapMarks
var _back: ColorRect
## Map memory (MapMemory, group "map_memory"): one mirror of each floor's outline mesh in the map's
## world, drawn as a faint solid line. Null material: data/map_memory.json show_on_minimap is off.
var _memory_material: ShaderMaterial
var _memory_mirrors: Array[MeshInstance3D] = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_interval = 1.0 / Data.num(HUD_FILE, "minimap_hz")
	_size_px = Data.num(HUD_FILE, "minimap_size_px")
	_radius_m = Data.num(HUD_FILE, "minimap_radius_m")
	_height_m = Data.num(HUD_FILE, "minimap_camera_height_m")
	_point_size_m = Data.num(HUD_FILE, "minimap_point_size_m")
	_point_size_px = Data.num(HUD_FILE, "minimap_point_size_px")
	_build()
	tracker = ObjectiveTracker.new()
	tracker.name = "ObjectiveTracker"
	add_child(tracker)
	Events.floor_entered.connect(_on_floor_entered)
	Events.objective_completed.connect(_on_objective_completed)


func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED and _marks != null:
		_apply_colors()


func _process(delta: float) -> void:
	_timer -= delta
	if _timer > 0.0:
		return
	# Keep the cadence (minimap_hz on average), but never catch up after a hitch.
	_timer = maxf(_timer + _interval, 0.0)
	refresh()


## One map update: follow, points, camera, render once, marks and text. Called at minimap_hz.
func refresh() -> void:
	refreshes += 1
	if follow == null or not is_instance_valid(follow):
		follow = get_tree().get_first_node_in_group(PLAYER_GROUP) as Node3D
	var player := follow as Player
	visible = follow != null and not (player != null and player.dead)
	if not visible:
		return
	var centre: Vector3 = follow.global_position
	_sync_points(centre)
	_sync_memory()
	_camera.transform = Transform3D(TOP_DOWN_BASIS, Vector3(centre.x, centre.y + _height_m, centre.z))
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	var aim: Vector3 = player.aim_direction if player != null else Vector3.FORWARD
	_marks.player_direction = Vector2(aim.x, aim.z).normalized() if Vector2(aim.x, aim.z) != Vector2.ZERO else Vector2.UP
	_update_marker(centre)
	_label.text = tracker.text()
	_label.visible = not _label.text.is_empty()


func map_camera() -> Camera3D:
	return _camera


func map_viewport() -> SubViewport:
	return _viewport


func objective_text() -> String:
	return _label.text if _label.visible else ""


func objective_label() -> Label:
	return _label


## Map pixels per metre.
func pixels_per_metre() -> float:
	return _size_px * HALF / _radius_m


## Where a world offset from the map centre (metres on the ground) lands on the map, in pixels
## from the map centre, and whether it had to be clamped to the edge. Plain maths, for the marker.
static func place_marker(offset_m: Vector2, px_per_m: float, limit_px: float) -> Dictionary:
	var px: Vector2 = offset_m * px_per_m
	var reach: float = maxf(absf(px.x), absf(px.y))
	var clamped: bool = reach > limit_px
	if clamped:
		px *= limit_px / reach
	return {"offset": px, "clamped": clamped}


func _update_marker(centre: Vector3) -> void:
	var target: Node3D = tracker.target()
	marker_visible = target != null
	if not marker_visible:
		_marks.marker_visible = false
		_marks.queue_redraw()
		return
	var offset_m := Vector2(target.global_position.x - centre.x, target.global_position.z - centre.z)
	var limit: float = _size_px * HALF - Data.num(HUD_FILE, "minimap_marker_inset_px")
	var placed: Dictionary = place_marker(offset_m, pixels_per_metre(), limit)
	marker_offset = placed["offset"]
	marker_clamped = placed["clamped"]
	marker_direction = offset_m.normalized() if offset_m != Vector2.ZERO else Vector2.UP
	_marks.marker_visible = true
	_marks.marker_offset = marker_offset
	_marks.marker_clamped = marker_clamped
	_marks.marker_direction = marker_direction
	_marks.queue_redraw()


## Points the map's MultiMeshInstance3D at the PointCloud's buffer, and copies the cloud's clock
## and player position (so dots fade and colour exactly like the game's). Nothing per point.
func _sync_points(centre: Vector3) -> void:
	if _cloud == null or not is_instance_valid(_cloud) or not _cloud.is_inside_tree():
		_cloud = get_tree().get_first_node_in_group(POINT_CLOUD_GROUP) as PointCloud
		_material = null
	if _cloud == null:
		_points.multimesh = null
		return
	if _material == null or _cloud_points_mode != _cloud.points_mode:
		_cloud_points_mode = _cloud.points_mode
		_material = PointCloud.make_material(_cloud_points_mode)
		if _cloud_points_mode:
			_material.set_shader_parameter(POINTS_SIZE_PARAM, _point_size_px)
		else:
			_material.set_shader_parameter(QUAD_SIZE_PARAM, _point_size_m)
		_points.material_override = _material
	if _points.multimesh != _cloud.multimesh:
		_points.multimesh = _cloud.multimesh
		_points.custom_aabb = _cloud.custom_aabb
	var cloud_material := _cloud.material_override as ShaderMaterial
	if cloud_material != null:
		_material.set_shader_parameter(NOW_PARAM, cloud_material.get_shader_parameter(NOW_PARAM))
	# A floor change fades the old floor's dots in the game view; fade them on the map the same way.
	_cloud.apply_fade(_material)
	_material.set_shader_parameter(PLAYER_POS_PARAM, centre)


## Mirrors each MapMemory outline mesh (shared, nothing copied) into the map's world, placed like its
## floor. A few nodes a refresh, nothing per room or point.
func _sync_memory() -> void:
	if _memory_material == null:
		return
	var shown: int = 0
	for node: Node in get_tree().get_nodes_in_group(MapMemory.GROUP):
		var memory := node as MapMemory
		if memory == null or memory.mesh == null or not memory.is_inside_tree():
			continue
		if shown == _memory_mirrors.size():
			var mirror := MeshInstance3D.new()
			mirror.name = "MapMemory%d" % shown
			mirror.layers = SEEN_RENDER_LAYER_BIT
			mirror.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mirror.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
			mirror.material_override = _memory_material
			_viewport.add_child(mirror)
			_memory_mirrors.append(mirror)
		var shown_mirror: MeshInstance3D = _memory_mirrors[shown]
		shown_mirror.mesh = memory.mesh
		shown_mirror.transform = memory.global_transform
		shown_mirror.visible = true
		shown += 1
	for i: int in range(shown, _memory_mirrors.size()):
		_memory_mirrors[i].visible = false
		_memory_mirrors[i].mesh = null


## Map memory mirrors showing now (tests).
func memory_mirror_count() -> int:
	var count: int = 0
	for mirror: MeshInstance3D in _memory_mirrors:
		if mirror.visible and mirror.mesh != null:
			count += 1
	return count


func _on_floor_entered(_floor_id: String) -> void:
	# The tracker re-reads the floor on the same signal; refresh after it, this frame.
	_timer = 0.0


func _on_objective_completed(_id: String) -> void:
	_timer = 0.0


func _build() -> void:
	var margin: float = Data.num(HUD_FILE, "minimap_margin_px")
	var font_size: int = Data.integer(HUD_FILE, "objective_font_size")
	var gap: float = Data.num(HUD_FILE, "objective_gap_px")
	# Top-right corner, below one line of objective text.
	set_anchors_preset(Control.PRESET_TOP_RIGHT)
	offset_right = -margin
	offset_left = -margin - _size_px
	offset_top = margin + font_size * TEXT_LINE_FACTOR + gap
	offset_bottom = offset_top + _size_px

	UiTheme.ensure()
	_back = ColorRect.new()
	_back.name = "Back"
	_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_back.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_back)

	_viewport = SubViewport.new()
	_viewport.name = "MapViewport"
	_viewport.size = Vector2i(roundi(_size_px), roundi(_size_px))
	_viewport.own_world_3d = true
	_viewport.transparent_bg = true
	_viewport.msaa_3d = Viewport.MSAA_DISABLED
	_viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	_viewport.positional_shadow_atlas_size = 0
	_viewport.use_occlusion_culling = false
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_viewport)

	_camera = Camera3D.new()
	_camera.name = "MapCamera"
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.size = _radius_m * 2.0
	_camera.near = CAMERA_NEAR_M
	_camera.far = _height_m + CAMERA_FAR_MARGIN_M
	_camera.cull_mask = SEEN_RENDER_LAYER_BIT
	_camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	_camera.environment = env
	_viewport.add_child(_camera)
	_camera.current = true

	_points = MultiMeshInstance3D.new()
	_points.name = "MapPoints"
	_points.layers = SEEN_RENDER_LAYER_BIT
	_points.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_points.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_viewport.add_child(_points)
	if MapMemoryRules.enabled() and Data.flag(MAP_MEMORY_FILE, "show_on_minimap"):
		_memory_material = MapMemory.make_material()

	var map := TextureRect.new()
	map.name = "Map"
	map.texture = _viewport.get_texture()
	map.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map.set_anchors_preset(Control.PRESET_FULL_RECT)
	map.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	add_child(map)

	_marks = MinimapMarks.new()
	_marks.name = "Marks"
	_marks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_marks.set_anchors_preset(Control.PRESET_FULL_RECT)
	_marks.frame_width = Data.num(HUD_FILE, "minimap_frame_width_px")
	_marks.player_arrow_px = Data.num(HUD_FILE, "minimap_player_arrow_px")
	_marks.marker_px = Data.num(HUD_FILE, "minimap_marker_px")
	_marks.marker_arrow_px = Data.num(HUD_FILE, "minimap_marker_arrow_px")
	add_child(_marks)

	# The objective line: right above the map, right-aligned to its edge (it may be wider).
	_label = UiTheme.label("", UiTheme.HUD_LABEL)
	_label.name = "ObjectiveLabel"
	_label.add_theme_font_size_override(&"font_size", font_size)
	# A long objective grows to the left, never off the screen's right edge.
	_label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_label.anchor_left = 0.0
	_label.anchor_right = 1.0
	_label.anchor_top = 0.0
	_label.anchor_bottom = 0.0
	_label.offset_left = -_size_px
	_label.offset_right = 0.0
	_label.offset_bottom = -gap
	_label.offset_top = -gap - font_size * TEXT_LINE_FACTOR
	_label.visible = false
	add_child(_label)
	UiTheme.add_brackets(self)
	_apply_colors()


## Theme colours on the plate, the marks and the objective line (again on a palette change).
func _apply_colors() -> void:
	_back.color = UiTheme.color("panel")
	_marks.frame_color = UiTheme.color("border")
	_marks.player_color = UiTheme.color("text_bright")
	_marks.marker_color = UiTheme.color("accent")
	_marks.queue_redraw()
	_label.add_theme_color_override(&"font_color", UiTheme.color("text_bright"))


## The marks over the map: the frame, the player arrow at the centre and the objective marker.
## Filled shapes only; nothing joins the player to the target.
class MinimapMarks:
	extends Control

	const HALF: float = 0.5
	## The arrow's base is this fraction of its length.
	const ARROW_WIDTH_FRAC: float = 0.7

	var frame_color: Color
	var frame_width: float
	var player_color: Color
	var player_arrow_px: float
	var player_direction: Vector2 = Vector2.UP
	var marker_color: Color
	var marker_px: float
	var marker_arrow_px: float
	var marker_visible: bool = false
	var marker_offset: Vector2 = Vector2.ZERO
	var marker_clamped: bool = false
	var marker_direction: Vector2 = Vector2.UP

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), frame_color, false, frame_width)
		var centre: Vector2 = size * HALF
		_draw_arrow(centre, player_direction, player_arrow_px, player_color)
		if not marker_visible:
			return
		var at: Vector2 = centre + marker_offset
		if marker_clamped:
			_draw_arrow(at, marker_direction, marker_arrow_px, marker_color)
		else:
			draw_colored_polygon(PackedVector2Array([
				at + Vector2(0.0, -marker_px), at + Vector2(marker_px, 0.0),
				at + Vector2(0.0, marker_px), at + Vector2(-marker_px, 0.0)]), marker_color)

	## A filled triangle centred on `at`, its tip `length` along `dir`.
	func _draw_arrow(at: Vector2, dir: Vector2, length: float, color: Color) -> void:
		var side := Vector2(-dir.y, dir.x) * length * ARROW_WIDTH_FRAC * HALF
		var tip: Vector2 = at + dir * length * HALF
		var back: Vector2 = at - dir * length * HALF
		draw_colored_polygon(PackedVector2Array([tip, back + side, back - side]), color)
