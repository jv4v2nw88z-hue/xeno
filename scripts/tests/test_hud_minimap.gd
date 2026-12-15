extends XenoTestScene
## Test: the HUD minimap and the objective line above it (Minimap, ObjectiveTracker).
## - The map camera draws the seen render layer only, in its own world holding only the points.
## - The objective text and marker follow the states: objective, then stairs, a boss overrides,
##   on the boss floor the stairs once the boss is dead, and on the run's last floor (no next floor in
##   data/levels.json, Act 4's boss floor) the boss, then "reach the exit".
## - The marker sits on the map near the target and clamps to the edge (pointing at it) when far.
## - The floor is re-read on Events.floor_entered; a freed floor leaves no stale marker.
## - No guide line anywhere.
## Play (F6): Pump halls 1 with the minimap top right. WASD, Space pulses: scanned dots appear on
## the map; the amber marker shows the generator, then (hold E there) the stairs.

const HUD_FILE: String = "hud"
## The run's last floor (data/levels.json: no next floor).
const LAST_FLOOR: String = "cavern_03"
const LEVEL_NODE: String = "Level"
const SETTLE_FRAMES: int = 4
const ONE_SECOND_FRAMES: int = 60
const RATE_SLACK_LOW: float = 0.7
const RATE_SLACK_HIGH: float = 1.1
const TOLERANCE_PX: float = 0.5
const TOLERANCE_M: float = 0.01
## Probe offsets from the target (metres on the ground): near (on the map) and far (off it).
const NEAR_OFFSET: Vector3 = Vector3(3.0, 0.0, -2.0)
const FAR_EAST_OFFSET: Vector3 = Vector3(100.0, 0.0, 0.0)
const FAR_DIAGONAL_OFFSET: Vector3 = Vector3(40.0, 0.0, -80.0)
const BOSS_OFFSET: Vector3 = Vector3(5.0, 0.0, 5.0)
const DEAD_BOSS_SOURCE: String = "extends Node3D\nvar dead: bool = true\n"
## Node types that could draw a guide line or path (enemies' NavigationAgent3D is AI, not drawn).
const LINE_CLASSES: PackedStringArray = ["Line2D", "Path2D", "Path3D"]

@onready var _player: Player = $Player
@onready var _cloud: PointCloud = $PointCloud

var _hud: PlayerHud
var _map: Minimap
var _probe: Node3D


func setup() -> void:
	var level := get_node(LEVEL_NODE) as FloorLevel
	_player.global_position = level.get_spawn("PlayerSpawn")


func run_checks() -> void:
	await wait_physics_frames(SETTLE_FRAMES)
	_hud = _player.get_node("Hud") as PlayerHud
	_map = _hud.minimap() if _hud != null else null
	check(_map != null, "the player's HUD has a minimap")
	if _map == null:
		return
	_check_layers()
	_check_layout()
	await _check_rate()
	_probe = Node3D.new()
	_probe.name = "Probe"
	add_child(_probe)
	_map.follow = _probe
	_check_objective_state()
	_check_marker()
	_check_stairs_and_boss()
	await _check_floor_swaps()
	_check_dead_hides()
	_check_no_line()


func _check_layers() -> void:
	var camera: Camera3D = _map.map_camera()
	var viewport: SubViewport = _map.map_viewport()
	check(camera.cull_mask == 1, "the map camera draws render layer 1 (seen) only")
	check((camera.cull_mask & TopDownCamera.UNSEEN_LAYER_BIT) == 0, "the map camera never draws layer 2 (unseen)")
	check(camera.projection == Camera3D.PROJECTION_ORTHOGONAL, "the map camera is orthographic")
	check(viewport.own_world_3d and viewport.find_world_3d() != get_viewport().find_world_3d(),
			"the map renders its own world, so no wall or body of the level can be in it")
	var visuals: Array[Node] = viewport.find_children("*", "VisualInstance3D", true, false)
	var all_seen: bool = visuals.all(func(v: Node) -> bool: return (v as VisualInstance3D).layers == 1)
	check(visuals.size() == 1 and all_seen, "the map world holds one visual (the points), on layer 1")
	check(camera.transform.basis.y.is_equal_approx(Vector3.FORWARD) and camera.transform.basis.z.is_equal_approx(Vector3.UP),
			"the map looks straight down with screen up = world -Z")
	_map.refresh()
	var points := viewport.get_node("MapPoints") as MultiMeshInstance3D
	check(points.multimesh == _cloud.multimesh, "the map draws the point cloud's own buffer (shared, nothing copied)")
	var mat := points.material_override as ShaderMaterial
	check(mat != null and mat != _cloud.material_override and is_equal_approx(float(mat.get_shader_parameter(&"point_size")), Data.num(HUD_FILE, "minimap_point_size_m")),
			"its dots use the map's own (bigger) size, not the game's material")
	check(viewport.render_target_update_mode != SubViewport.UPDATE_ALWAYS, "the map does not render every frame")


func _check_layout() -> void:
	var rect: Rect2 = _map.get_global_rect()
	var screen: Vector2 = _hud.get_viewport().get_visible_rect().size
	var margin: float = Data.num(HUD_FILE, "minimap_margin_px")
	check(absf(rect.end.x - (screen.x - margin)) < TOLERANCE_PX and rect.position.y < screen.y * 0.5,
			"the minimap sits in the top-right corner")
	for other: String in ["PowerUpLabel", "AmmoLabel", "HealthLabel"]:
		var node := _hud.get_node(other) as Control
		check(not rect.intersects(node.get_global_rect()), "the minimap does not cover %s" % other)
	var label: Label = _map.objective_label()
	check(label.get_global_rect().end.y <= rect.position.y, "the objective line is right above the minimap")
	check(label.get_theme_font_size(&"font_size") == Data.integer(HUD_FILE, "objective_font_size")
			and label.get_theme_constant(&"outline_size") > 0, "the objective line is small, with a dark outline for contrast")


func _check_rate() -> void:
	var before: int = _map.refreshes
	for i: int in ONE_SECOND_FRAMES:
		await get_tree().process_frame
	var count: int = _map.refreshes - before
	var hz: float = Data.num(HUD_FILE, "minimap_hz")
	check(count >= hz * RATE_SLACK_LOW and count <= hz * RATE_SLACK_HIGH,
			"the map refreshes at minimap_hz, not every frame (%d in 60 frames)" % count)


func _check_objective_state() -> void:
	var level := get_node(LEVEL_NODE) as FloorLevel
	Events.floor_entered.emit(level.floor_id)
	_map.refresh()
	var target: Node3D = _map.tracker.target()
	check(_map.tracker.state() == ObjectiveTracker.State.OBJECTIVE, "on a new floor the state is the objective")
	check(_map.objective_text() == "RESTORE POWER", "the line reads RESTORE POWER on floor 1 (got '%s')" % _map.objective_text())
	check(target is InteractPoint and (target as InteractPoint).objective_id == "restore_power" and level.is_ancestor_of(target),
			"the marker targets this floor's generator")


func _check_marker() -> void:
	var target: Node3D = _map.tracker.target()
	var ppm: float = _map.pixels_per_metre()
	var limit: float = Data.num(HUD_FILE, "minimap_size_px") * 0.5 - Data.num(HUD_FILE, "minimap_marker_inset_px")
	_probe.global_position = target.global_position + NEAR_OFFSET
	_map.refresh()
	var expected := Vector2(-NEAR_OFFSET.x, -NEAR_OFFSET.z) * ppm
	check(_map.marker_visible and not _map.marker_clamped and _map.marker_offset.distance_to(expected) < TOLERANCE_PX,
			"a near target is marked on the map where it is (%s, want %s)" % [_map.marker_offset, expected])
	_probe.global_position = target.global_position + FAR_EAST_OFFSET
	_map.refresh()
	check(_map.marker_clamped and absf(_map.marker_offset.x + limit) < TOLERANCE_PX and absf(_map.marker_offset.y) < TOLERANCE_PX,
			"a far target west of the player clamps to the map's west edge (%s)" % _map.marker_offset)
	check(_map.marker_direction.is_equal_approx(Vector2.LEFT), "the edge marker points at the target")
	_probe.global_position = target.global_position + FAR_DIAGONAL_OFFSET
	_map.refresh()
	var off: Vector2 = _map.marker_offset
	check(_map.marker_clamped and absf(off.y - limit) < TOLERANCE_PX and absf(off.x + limit * 0.5) < TOLERANCE_PX,
			"a far diagonal target clamps to the edge along its bearing (%s)" % off)
	var placed: Dictionary = Minimap.place_marker(Vector2(0.0, -1000.0), ppm, limit)
	check(placed["clamped"] and (placed["offset"] as Vector2).is_equal_approx(Vector2(0.0, -limit)), "place_marker clamps a far target north to the top edge")


func _check_stairs_and_boss() -> void:
	var level := get_node(LEVEL_NODE) as FloorLevel
	Events.objective_completed.emit("some_other_objective")
	_map.refresh()
	check(_map.objective_text() == "RESTORE POWER", "another objective's completion changes nothing")
	Events.objective_completed.emit(level.objective_id)
	_map.refresh()
	var target: Node3D = _map.tracker.target()
	check(_map.tracker.state() == ObjectiveTracker.State.STAIRS and _map.objective_text() == "REACH THE STAIRS",
			"after the objective the line reads REACH THE STAIRS (got '%s')" % _map.objective_text())
	check(target is ExitZone and level.is_ancestor_of(target), "the marker moves to this floor's exit (the stairs)")

	var boss := Node3D.new()
	boss.name = "TestBoss"
	add_child(boss)
	boss.global_position = _probe.global_position + BOSS_OFFSET
	boss.add_to_group(&"boss")
	_map.refresh()
	check(_map.objective_text() == "KILL THE BOSS" and _map.tracker.target() == boss, "a live boss overrides: KILL THE BOSS, marker on the boss")
	var dead_boss := Node3D.new()
	var script := GDScript.new()
	script.source_code = DEAD_BOSS_SOURCE
	script.reload()
	dead_boss.set_script(script)
	add_child(dead_boss)
	dead_boss.add_to_group(&"boss")
	remove_child(boss)
	boss.free()
	_map.refresh()
	check(_map.objective_text() == "REACH THE STAIRS" and _map.tracker.target() is ExitZone, "a dead or freed boss no longer counts")
	dead_boss.free()


func _check_floor_swaps() -> void:
	# A descent frees the old floor before the new one is entered: no stale marker, no error.
	var old := get_node(LEVEL_NODE)
	remove_child(old)
	old.queue_free()
	await get_tree().process_frame
	_map.refresh()
	check(not _map.marker_visible and _map.tracker.target() == null, "with the old floor freed there is no marker (no stale ref)")

	var second: FloorLevel = _add_floor("pump_halls_02")
	Events.floor_entered.emit("pump_halls_02")
	_map.refresh()
	var target: Node3D = _map.tracker.target()
	check(_map.objective_text() == "FIND THE KEYCARD", "floor_entered re-reads the floor: FIND THE KEYCARD (got '%s')" % _map.objective_text())
	check(target is Keycard and second.is_ancestor_of(target), "the marker targets the new floor's keycard")

	var swapped := get_node(LEVEL_NODE)
	remove_child(swapped)
	swapped.queue_free()
	var third: FloorLevel = _add_floor("pump_halls_03")
	Events.floor_entered.emit("pump_halls_03")
	_map.refresh()
	check(_map.objective_text() == "EXTRACT THE LOG" and _map.tracker.target() is InteractPoint and third.is_ancestor_of(_map.tracker.target()),
			"floor 3: EXTRACT THE LOG at its terminal")
	Events.objective_completed.emit("extract_log")
	_map.refresh()
	target = _map.tracker.target()
	check(_map.tracker.state() == ObjectiveTracker.State.STAIRS and _map.objective_text() == "REACH THE STAIRS",
			"floor 3 leads on to the boss floor: REACH THE STAIRS (got '%s')" % _map.objective_text())
	check(target is ExitZone and third.is_ancestor_of(target), "the marker is on floor 3's exit")
	Events.floor_entered.emit("")
	_map.refresh()
	check(_map.tracker.state() == ObjectiveTracker.State.STAIRS and _map.tracker.floor_id == "pump_halls_03",
			"floor_entered with no id re-reads whatever floor is loaded, keeping its objective done")

	# The act's last floor is the boss floor: the boss is the target, then its stairs down.
	var three := get_node(LEVEL_NODE)
	remove_child(three)
	three.queue_free()
	var boss_floor: FloorLevel = _add_floor("pump_halls_boss")
	Events.floor_entered.emit("pump_halls_boss")
	_map.refresh()
	var boss := boss_floor.get_tree().get_first_node_in_group(&"boss") as Boss
	check(boss != null and boss_floor.is_ancestor_of(boss), "the boss floor holds a boss")
	check(_map.objective_text() == "KILL THE BOSS" and _map.tracker.target() == boss,
			"on the boss floor the line reads KILL THE BOSS, marker on the boss (got '%s')" % _map.objective_text())
	boss.dead = true
	Events.objective_completed.emit("kill_boss")
	_map.refresh()
	check(_map.tracker.state() == ObjectiveTracker.State.STAIRS and _map.objective_text() == "REACH THE STAIRS"
			and _map.tracker.target() is ExitZone and boss_floor.is_ancestor_of(_map.tracker.target()),
			"with the boss dead the boss floor points to its stairs down (state %d)" % _map.tracker.state())

	# The run's last floor (Act 4's boss floor, a placeholder): the boss, then the exit.
	var current := get_node(LEVEL_NODE)
	remove_child(current)
	current.queue_free()
	var last: FloorLevel = _add_floor(LAST_FLOOR)
	Events.floor_entered.emit(LAST_FLOOR)
	_map.refresh()
	var last_boss: Boss = null
	for node: Node in get_tree().get_nodes_in_group(&"boss"):
		if last.is_ancestor_of(node):
			last_boss = node as Boss
	check(last_boss != null and _map.objective_text() == "KILL THE BOSS", "the run's last floor is Act 4's boss: KILL THE BOSS")
	if last_boss != null:
		last_boss.dead = true
	Events.objective_completed.emit(last.objective_id)
	_map.refresh()
	target = _map.tracker.target()
	check(_map.tracker.state() == ObjectiveTracker.State.EXIT and _map.objective_text() == "REACH THE EXIT",
			"on the run's last floor the line reads REACH THE EXIT (got '%s')" % _map.objective_text())
	check(target is ExitZone and last.is_ancestor_of(target), "the marker is on the last floor's exit")


func _check_dead_hides() -> void:
	_map.follow = _player
	_player.dead = true
	_map.refresh()
	check(not _map.visible, "the minimap hides while the player is dead (sensors off)")
	_player.dead = false
	_map.refresh()
	check(_map.visible, "and comes back")


func _check_no_line() -> void:
	var lines: Array[Node] = []
	for cls: String in LINE_CLASSES:
		lines.append_array(get_tree().root.find_children("*", cls, true, false))
	check(lines.is_empty(), "there is no guide line or path node anywhere (%d found)" % lines.size())
	check(_hud.find_children("*", "GeometryInstance3D", true, false).size() == 1,
			"the HUD's only 3D geometry is the map's points (no line mesh)")
	var marks := _map.get_node("Marks")
	check(marks.get_child_count() == 0, "the minimap marks are only the arrow and the marker, drawn as filled shapes")


func _add_floor(id: String) -> FloorLevel:
	var level := (load(FloorLevel.scene_path(id)) as PackedScene).instantiate() as FloorLevel
	level.name = LEVEL_NODE
	add_child(level)
	return level
