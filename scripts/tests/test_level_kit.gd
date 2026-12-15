extends XenoTestScene
## Test: the modular level kit (scenes/levels/kit/, made by tools/gen_kit.py). Every piece is a
## StaticBody3D on physics layer 1 with black meshes on render layer 2 only, fits the grid
## footprint it declares, and one pulse from the middle paints every piece that stands up.
## The pulse casts one slot ray per angle bin at a random angle inside the bin (PulseEmitter), so
## each piece stands on a bin centre and must be wider than one bin at the ring radius: then the
## bin's slot ray hits it whatever angle it draws, and the paint check can't miss by chance.
## Play (F6): the pieces stand in a ring around the player. Space pulses; F1 shows the meshes.

const KIT_DIR: String = "res://scenes/levels/kit/"
const SCENE_EXT: String = ".tscn"
const RING_RADIUS_M: float = 11.0
const SETTLE_FRAMES: int = 10
const WAVE_FRAMES: int = 150
const CELL_M: float = 2.0
## Pieces on a grid line (footprint 0 across it) may be up to this thick.
const LINE_PIECE_MAX_M: float = 1.0
## Slack for jambs and pipes that stand a little proud of their cell.
const FOOTPRINT_SLACK_M: float = 0.05
const MIN_POINTS_PER_PIECE: int = 5
const POINT_MARGIN_M: float = 0.1
## The floor tile lies under the pulse's lowest ray, which is the point of a floor.
const NOT_PAINTED: PackedStringArray = ["floor_tile"]
const PULSE_FILE: String = "pulse"
const HALF: float = 0.5
## Any physics layer other than world, as an imported body might have.
const IMPORT_STRAY_LAYER: int = 1 << 3
const MODEL_DIR: String = "res://assets/models/props/"
const MODEL_PREFIX: String = "prop_"
const MODEL_EXT: String = ".tres"
## The generator and the water tank, at least.
const MIN_MODELS: int = 2

var _pieces: Array[StaticBody3D] = []

@onready var _player: Player = $Player
@onready var _cloud: PointCloud = $PointCloud


func setup() -> void:
	var files: PackedStringArray = DirAccess.get_files_at(KIT_DIR)
	var scenes: PackedStringArray = PackedStringArray()
	for file: String in files:
		if file.ends_with(SCENE_EXT):
			scenes.append(file)
	var bins: int = Data.integer(PULSE_FILE, "angle_bins")
	var center: Vector3 = _player.emitter.global_position
	center.y = 0.0
	for i: int in scenes.size():
		var piece := (load(KIT_DIR + scenes[i]) as PackedScene).instantiate() as StaticBody3D
		# The centre of the bin nearest an even spread, in the pulse's convention: the direction of
		# angle a is (cos a, 0, sin a).
		var bin: int = roundi(float(i * bins) / scenes.size())
		var angle: float = (bin + HALF) * TAU / bins
		piece.position = center + Vector3(cos(angle), 0.0, sin(angle)) * RING_RADIUS_M
		# Turn each piece so its +Z (the room side) faces the player in the middle.
		piece.rotation.y = atan2(-cos(angle), -sin(angle))
		add_child(piece)
		_pieces.append(piece)
	_cloud.record_history = true
	_player.sweep.enabled = false


func run_checks() -> void:
	await wait_physics_frames(SETTLE_FRAMES)
	check(_pieces.size() >= 12, "the kit has at least the 12 listed pieces (%d)" % _pieces.size())

	var layer_bad := PackedStringArray()
	var footprint_bad := PackedStringArray()
	for piece: StaticBody3D in _pieces:
		var piece_name: String = piece.get_meta(&"kit_piece", "")
		if piece_name.is_empty() or not piece.has_meta(&"footprint_cells"):
			footprint_bad.append("%s (no metadata)" % piece.name)
			continue
		if not LevelRules.collider_violations(piece).is_empty() or LevelRules.black_meshes(piece).is_empty() \
				or not LevelRules.unseen_violations(piece).is_empty():
			layer_bad.append(piece_name)
		if not _fits_footprint(piece, piece.get_meta(&"footprint_cells") as Vector2i):
			footprint_bad.append(piece_name)
	check(layer_bad.is_empty(), "every piece: colliders on physics layer 1, black meshes on render layer 2 only (not: %s)" % ", ".join(layer_bad))
	check(footprint_bad.is_empty(), "every piece fits the grid footprint it declares (not: %s)" % ", ".join(footprint_bad))
	var bin_width_m: float = 2.0 * RING_RADIUS_M * tan(PI / Data.integer(PULSE_FILE, "angle_bins"))
	var too_thin := PackedStringArray()
	for piece: StaticBody3D in _pieces:
		var piece_name: String = piece.get_meta(&"kit_piece", "")
		if not NOT_PAINTED.has(piece_name) and LevelRules.collider_bounds(piece, true).size.x < bin_width_m:
			too_thin.append(piece_name)
	check(too_thin.is_empty(), "every standing piece is wider than one pulse bin (%.2f m) at %.0f m, so a hit is certain (not: %s)"
		% [bin_width_m, RING_RADIUS_M, ", ".join(too_thin)])

	_check_import_rules()
	_check_models()

	check(_player.emitter.try_pulse(), "a pulse fires from the middle of the ring")
	await wait_physics_frames(WAVE_FRAMES)
	var unpainted := PackedStringArray()
	var counts := PackedStringArray()
	for piece: StaticBody3D in _pieces:
		var piece_name: String = piece.get_meta(&"kit_piece", "")
		if NOT_PAINTED.has(piece_name):
			continue
		var hits: int = _points_on(piece)
		counts.append("%s %d" % [piece_name, hits])
		if hits < MIN_POINTS_PER_PIECE:
			unpainted.append(piece_name)
	print("  points per piece: ", ", ".join(counts))
	check(unpainted.is_empty(), "the pulse paints every standing piece (not: %s)" % ", ".join(unpainted))


## The piece's colliders, measured in its own frame, stay inside its footprint (cells x, z).
func _fits_footprint(piece: StaticBody3D, cells: Vector2i) -> bool:
	var local: AABB = LevelRules.collider_bounds(piece, true)
	var limit := Vector2(
		cells.x * CELL_M if cells.x > 0 else LINE_PIECE_MAX_M,
		cells.y * CELL_M if cells.y > 0 else LINE_PIECE_MAX_M)
	return local.size.x <= limit.x + FOOTPRINT_SLACK_M and local.size.z <= limit.y + FOOTPRINT_SLACK_M


func _points_on(piece: StaticBody3D) -> int:
	var bounds: AABB = LevelRules.collider_bounds(piece).grow(POINT_MARGIN_M)
	var hits: int = 0
	for p: Vector3 in _cloud.history_positions:
		if bounds.has_point(p):
			hits += 1
	return hits


## Every Blender prop mesh in MODEL_DIR is drawn by its kit piece (a "Model" node, black and on the
## unseen layer like every kit mesh), and a modelled piece draws nothing else.
func _check_models() -> void:
	var models: PackedStringArray = PackedStringArray()
	for file: String in DirAccess.get_files_at(MODEL_DIR):
		if file.begins_with(MODEL_PREFIX) and file.ends_with(MODEL_EXT):
			models.append(file.trim_prefix(MODEL_PREFIX).trim_suffix(MODEL_EXT))
	var missing := PackedStringArray()
	for piece_name: String in models:
		var found: bool = false
		for piece: StaticBody3D in _pieces:
			if piece.get_meta(&"kit_piece", "") != piece_name:
				continue
			var model := piece.get_node_or_null(^"Model") as MeshInstance3D
			found = model != null and model.mesh != null and LevelRules.black_meshes(piece).size() == 1 \
				and model.mesh.resource_path == MODEL_DIR + MODEL_PREFIX + piece_name + MODEL_EXT
		if not found:
			missing.append(piece_name)
	check(models.size() >= MIN_MODELS and missing.is_empty(),
		"all %d Blender prop meshes are drawn by their kit pieces (not: %s)" % [models.size(), ", ".join(missing)])


## The rule the Blender import script applies (LevelRules.apply_layer_rules), on a tree shaped like
## an imported glTF: a drawn mesh on the default layer and a -colonly static body on a stray layer.
func _check_import_rules() -> void:
	var root := Node3D.new()
	var mesh := MeshInstance3D.new()
	mesh.mesh = BoxMesh.new()
	root.add_child(mesh)
	var body := StaticBody3D.new()
	body.collision_layer = IMPORT_STRAY_LAYER
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	body.add_child(shape)
	root.add_child(body)
	var changed: int = LevelRules.apply_layer_rules(root)
	check(changed == 2 and mesh.layers == TopDownCamera.UNSEEN_LAYER_BIT and LevelRules.collider_violations(root).is_empty(),
		"the import rule moves imported meshes to the unseen layer and colliders to layer 1")
	root.free()
