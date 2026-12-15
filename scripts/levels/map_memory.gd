class_name MapMemory
extends Node3D
## Map memory (docs/06-progression.md, "Between runs"): rooms you scanned in earlier runs show as
## faint outlines on later visits. FloorLevel adds one under itself. Tuning: data/map_memory.json;
## the save: MapMemoryRules (GameState.meta["map_memory"]).
##
## Records: during a run, a scan wave (Events.scan_started: a pulse, the auto scanner, a Floodlight)
## that starts inside a room's box (RoomTracker.box_contains) remembers that room, by floor id and
## room node name, in GameState.meta at once. GameState saves it with the run's end; a run paused
## at the loadout screen saves it too.
## Shows: what the save held when the floor loaded (so only earlier runs, never this one), as flat
## strips on the floor along each wall piece of each remembered room (data wall_pieces; props are
## left out, so nothing inside a room is given away). One ArrayMesh, built once at load, on the seen
## render layer: dots along the strips in the palette's memory_color (data/view.json), shrinking
## to nothing away from the player (shaders/map_memory.gdshader). The minimap draws the same mesh as
## a faint solid line (Minimap, group "map_memory"). Each frame only the player position uniform is
## set; nothing loops over rooms or points.

const DATA_FILE: String = "map_memory"
const RUN_FILE: String = "run"
const GROUP: StringName = &"map_memory"
const PLAYER_GROUP: StringName = &"player"
const SHADER: Shader = preload("res://shaders/map_memory.gdshader")
const OUTLINE_NODE: String = "Outline"
const KIT_PIECE_META: StringName = &"kit_piece"
const SEEN_RENDER_LAYER_BIT: int = 1
const PLAYER_POS_PARAM: StringName = &"player_pos"
## Shader colour uniform -> data/view.json colour key (SensorPalette).
const PALETTE_UNIFORMS: Dictionary = {"memory_color": "memory_color"}
const HALF: float = 0.5
## A flattened axis shorter than this is treated as no axis (a shape seen end-on).
const MIN_AXIS_M: float = 0.001

## The floor this memory belongs to (data/levels.json floors key).
var floor_id: String = ""
## Room node names remembered when the floor loaded (the save, from earlier runs).
var shown_rooms: PackedStringArray = PackedStringArray()
## Room node names remembered during this visit (new to the save).
var recorded_rooms: PackedStringArray = PackedStringArray()
## The outline mesh (null when no room is remembered). Shared with the minimap.
var mesh: ArrayMesh
## Strips in the mesh (one per wall shape), for tests.
var strip_count: int = 0

var _floor: FloorLevel
var _outline: MeshInstance3D
var _material: ShaderMaterial
var _player: Node3D
var _height_m: float = 0.0


## The material of the outline: dotted with a distance fade (the game view) or solid (the minimap,
## at data minimap_strength). Its colour follows the sensor palette.
static func make_material(dotted: bool) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = SHADER
	material.set_shader_parameter(&"dotted", dotted)
	material.set_shader_parameter(&"strength", Data.num(DATA_FILE, "strength" if dotted else "minimap_strength"))
	for key: String in ["dot_spacing_m", "dot_radius_m", "fade_start_m", "fade_end_m"]:
		material.set_shader_parameter(StringName(key), Data.num(DATA_FILE, key))
	SensorPalette.follow(material, PALETTE_UNIFORMS)
	return material


func setup(level: FloorLevel) -> void:
	_floor = level
	floor_id = level.floor_id


func _ready() -> void:
	add_to_group(GROUP)
	_height_m = Data.num(RUN_FILE, "floor_transition.floor_height_m")
	if _floor == null:
		_floor = get_parent() as FloorLevel
		if _floor != null:
			floor_id = _floor.floor_id
	if _floor == null or not MapMemoryRules.enabled():
		return
	shown_rooms = MapMemoryRules.rooms(GameState.meta, floor_id)
	if Data.flag(DATA_FILE, "show_in_world") or Data.flag(DATA_FILE, "show_on_minimap"):
		_build_outline()
	Events.scan_started.connect(_on_scan_started)
	Events.run_paused.connect(_on_run_paused)


func _process(_delta: float) -> void:
	if _material == null:
		return
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group(PLAYER_GROUP) as Node3D
	if _player != null:
		_material.set_shader_parameter(PLAYER_POS_PARAM, _player.global_position)


## The game-view outline node (null when nothing is remembered or show_in_world is off).
func outline() -> MeshInstance3D:
	return _outline


## Remembers the room that holds world point `origin`, if any. Returns the room's name or "".
func record_at(origin: Vector3) -> String:
	for room: RoomModule in _floor.get_rooms():
		if room.is_queued_for_deletion() or not RoomTracker.box_contains(room, origin, _height_m):
			continue
		if MapMemoryRules.remember(GameState.meta, floor_id, room.name):
			recorded_rooms.append(room.name)
		return room.name
	return ""


func _on_scan_started(origin: Vector3, _source: Node) -> void:
	if GameState.is_in_run() and _floor != null and is_instance_valid(_floor):
		record_at(origin)


func _on_run_paused(_next_floor_id: String) -> void:
	if not recorded_rooms.is_empty():
		GameState.save_meta()


func _build_outline() -> void:
	var to_floor: Transform3D = _floor.global_transform.affine_inverse()
	var pieces: PackedStringArray = Data.texts(DATA_FILE, "wall_pieces")
	var width: float = Data.num(DATA_FILE, "line_width_m")
	var lift: float = Data.num(DATA_FILE, "lift_m")
	var max_bottom: float = Data.num(DATA_FILE, "max_bottom_m")
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for room: RoomModule in _floor.get_rooms():
		if not shown_rooms.has(room.name):
			continue
		var room_y: float = (to_floor * room.global_transform).origin.y
		for node: Node in room.find_children("*", "StaticBody3D", true, false):
			if not pieces.has(str(node.get_meta(KIT_PIECE_META, ""))) or node.is_queued_for_deletion():
				continue
			for child: Node in node.get_children():
				var shape_node := child as CollisionShape3D
				if shape_node == null or shape_node.disabled or shape_node.shape == null:
					continue
				var box: AABB = footprint(shape_node.shape)
				if box.size == Vector3.ZERO:
					continue
				var xform: Transform3D = to_floor * shape_node.global_transform
				# A shape that starts above the floor (a doorway's lintel) is not a wall you walk along.
				if minf((xform * box.position).y, (xform * box.end).y) - room_y > max_bottom:
					continue
				_add_strip(xform, box, room_y + lift, width, verts, uvs, indices)
	if indices.is_empty():
		return
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	mesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	if not Data.flag(DATA_FILE, "show_in_world"):
		return
	_material = make_material(true)
	_outline = MeshInstance3D.new()
	_outline.name = OUTLINE_NODE
	_outline.mesh = mesh
	_outline.material_override = _material
	_outline.layers = SEEN_RENDER_LAYER_BIT
	_outline.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_outline.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_outline)


## The local box a collision shape fills (zero size for a shape with no footprint).
static func footprint(shape: Shape3D) -> AABB:
	if shape is BoxShape3D:
		var size: Vector3 = (shape as BoxShape3D).size
		return AABB(-size * HALF, size)
	if shape is ConvexPolygonShape3D:
		var points: PackedVector3Array = (shape as ConvexPolygonShape3D).points
		if points.is_empty():
			return AABB()
		var box := AABB(points[0], Vector3.ZERO)
		for point: Vector3 in points:
			box = box.expand(point)
		return box
	var radius: float = 0.0
	if shape is CylinderShape3D:
		radius = (shape as CylinderShape3D).radius
	elif shape is CapsuleShape3D:
		radius = (shape as CapsuleShape3D).radius
	elif shape is SphereShape3D:
		radius = (shape as SphereShape3D).radius
	if radius <= 0.0:
		return AABB()
	return AABB(Vector3(-radius, 0.0, -radius), Vector3(radius * 2.0, 0.0, radius * 2.0))


## One flat strip at height `y` along the longer side of `box` (shape space, placed by `xform` in
## floor space), `width` wide. UV: x in metres along the strip, y in metres from its centre line.
func _add_strip(xform: Transform3D, box: AABB, y: float, width: float, verts: PackedVector3Array,
		uvs: PackedVector2Array, indices: PackedInt32Array) -> void:
	var centre: Vector3 = xform * box.get_center()
	var ax: Vector3 = xform.basis.x * box.size.x * HALF
	var az: Vector3 = xform.basis.z * box.size.z * HALF
	ax.y = 0.0
	az.y = 0.0
	var long_half: Vector3 = ax if ax.length() >= az.length() else az
	if long_half.length() < MIN_AXIS_M:
		return
	var along: Vector3 = long_half.normalized()
	var across: Vector3 = Vector3(-along.z, 0.0, along.x) * width * HALF
	var length: float = long_half.length() * 2.0
	var mid := Vector3(centre.x, y, centre.z)
	var base: int = verts.size()
	verts.append_array(PackedVector3Array([mid - long_half - across, mid + long_half - across,
		mid + long_half + across, mid - long_half + across]))
	uvs.append_array(PackedVector2Array([Vector2(0.0, -width * HALF), Vector2(length, -width * HALF),
		Vector2(length, width * HALF), Vector2(0.0, width * HALF)]))
	indices.append_array(PackedInt32Array([base, base + 1, base + 2, base, base + 2, base + 3]))
	strip_count += 1
