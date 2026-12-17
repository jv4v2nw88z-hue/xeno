extends SceneTree
## Turns the prop_<piece>.glb files from tools/blender/build_pump_hall_props.py into text meshes
## (prop_<piece>.tres) that tools/gen_kit.py puts in the kit pieces, so the models live in git as
## text (no Git LFS) and need no import step. Only the drawn mesh (named prop_<piece>) is kept: the
## kit's own colliders stay, since their silhouette is tuned for the pulse.
## Usage: godot --headless --path . -s tools/glb_to_mesh.gd -- <glb dir> <out dir>
## e.g.   godot --headless --path . -s tools/glb_to_mesh.gd -- build/props assets/models/props
##
## Swap mode puts a downloaded model (a CC0 pack's .glb) in place of a kit piece's Blender model.
## Each entry of the swap list names the piece and the .glb (and, if the file holds several models,
## the node to take; else every mesh in it is merged). The model is turned by yaw_deg, then scaled
## (same on every axis) and moved to fit inside the piece's collider footprint and height, standing on the floor, and
## saved as that piece's prop_<piece>.tres without its materials (the kit draws it with the black
## sensor material). Then run tools/gen_kit.py. The colliders, what the pulse paints, never change.
## Usage: godot --headless --path . -s tools/glb_to_mesh.gd -- --swaps tools/model_swaps.json

const PREFIX: String = "prop_"
const GLB_EXT: String = ".glb"
const MESH_EXT: String = ".tres"
const EXIT_USAGE: int = 2
const SWAPS_FLAG: String = "--swaps"
const SWAPS_KEY: String = "swaps"
const KIT_SCENE: String = "res://scenes/levels/kit/kit_%s.tscn"
const PROPS_DIR: String = "res://assets/models/props"
## Kenney's and Quaternius' props are low-poly; warn above the pipeline's prop budget
## (docs/11-asset-pipeline.md).
const MAX_PROP_TRIS: int = 2000
const TRI_VERTS: int = 3


func _init() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() == 2 and args[0] == SWAPS_FLAG:
		quit(_swap_all(args[1]))
		return
	if args.size() != 2:
		printerr("usage: -s tools/glb_to_mesh.gd -- <glb dir> <out dir>  |  -- --swaps <swaps.json>")
		quit(EXIT_USAGE)
		return
	var src: String = args[0]
	var out: String = ProjectSettings.globalize_path("res://" + args[1]) if not args[1].is_absolute_path() else args[1]
	DirAccess.make_dir_recursive_absolute(out)
	var failed: int = 0
	for file: String in DirAccess.get_files_at(src):
		if file.begins_with(PREFIX) and file.ends_with(GLB_EXT):
			failed += 0 if _convert(src.path_join(file), out) else 1
	quit(failed)


func _convert(glb_path: String, out_dir: String) -> bool:
	var piece: String = glb_path.get_file().get_basename()
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(glb_path, state) != OK:
		printerr("glb_to_mesh: could not read %s" % glb_path)
		return false
	var root: Node = doc.generate_scene(state)
	var drawn := root.find_child(piece, true, false) as MeshInstance3D
	if drawn == null or drawn.mesh == null:
		printerr("glb_to_mesh: %s has no mesh named %s" % [glb_path, piece])
		root.free()
		return false
	var mesh: Mesh = drawn.mesh
	mesh.resource_name = piece
	var path: String = out_dir.path_join(piece + MESH_EXT)
	var err: Error = ResourceSaver.save(mesh, path)
	root.free()
	if err != OK:
		printerr("glb_to_mesh: could not save %s (%d)" % [path, err])
		return false
	print("glb_to_mesh: %s -> %s (%d surfaces)" % [glb_path, path, mesh.get_surface_count()])
	return true


## Swap mode: returns the number of entries that failed.
func _swap_all(list_path: String) -> int:
	var text: String = FileAccess.get_file_as_string(list_path)
	var parsed: Variant = JSON.parse_string(text)
	if not parsed is Dictionary or not (parsed as Dictionary).get(SWAPS_KEY) is Array:
		printerr("glb_to_mesh: %s has no \"%s\" list" % [list_path, SWAPS_KEY])
		return 1
	var failed: int = 0
	for entry: Variant in (parsed as Dictionary)[SWAPS_KEY]:
		failed += 0 if entry is Dictionary and _swap(entry as Dictionary) else 1
	print("glb_to_mesh: %d swaps, %d failed" % [((parsed as Dictionary)[SWAPS_KEY] as Array).size(), failed])
	return failed


func _swap(entry: Dictionary) -> bool:
	var piece: String = str(entry.get("piece", ""))
	var glb: String = ProjectSettings.globalize_path(str(entry.get("glb", "")))
	var node_name: String = str(entry.get("node", ""))
	var yaw: float = deg_to_rad(float(entry.get("yaw_deg", 0.0)))
	if not ResourceLoader.exists(KIT_SCENE % piece):
		printerr("glb_to_mesh: no kit piece %s" % piece)
		return false
	var target: AABB = _footprint(KIT_SCENE % piece)
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(glb, state) != OK:
		printerr("glb_to_mesh: could not read %s" % glb)
		return false
	var root: Node = doc.generate_scene(state)
	var parts: Array[MeshInstance3D] = []
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		if (node_name.is_empty() or node.name == node_name) and (node as MeshInstance3D).mesh != null:
			parts.append(node as MeshInstance3D)
	if parts.is_empty():
		printerr("glb_to_mesh: %s has no mesh%s" % [glb, "" if node_name.is_empty() else " named " + node_name])
		root.free()
		return false
	# Each part in the file's own space, turned by yaw; then one fit for them all.
	var turn := Transform3D(Basis(Vector3.UP, yaw), Vector3.ZERO)
	var placed: Array[Transform3D] = []
	var source := AABB()
	for i: int in parts.size():
		var xf: Transform3D = turn * _in_file(parts[i], root)
		placed.append(xf)
		var box: AABB = xf * parts[i].mesh.get_aabb()
		source = box if i == 0 else source.merge(box)
	# Footprint and height, so the model never pokes out of the colliders.
	var fit_scale: float = minf(minf(target.size.x / source.size.x, target.size.z / source.size.z),
		target.size.y / source.size.y)
	var bottom := Vector3(source.get_center().x, source.position.y, source.get_center().z)
	var to_floor := Vector3(target.get_center().x, target.position.y, target.get_center().z)
	var fit := Transform3D(Basis.from_scale(Vector3.ONE * fit_scale), to_floor - bottom * fit_scale)
	var st := SurfaceTool.new()
	var mesh: ArrayMesh = null
	for i: int in parts.size():
		for surface: int in parts[i].mesh.get_surface_count():
			st.clear()
			st.append_from(parts[i].mesh, surface, fit * placed[i])
			mesh = st.commit(mesh)
	root.free()
	var tris: int = 0
	for surface: int in mesh.get_surface_count():
		tris += mesh.surface_get_array_len(surface) / TRI_VERTS if mesh.surface_get_array_index_len(surface) == 0 \
			else mesh.surface_get_array_index_len(surface) / TRI_VERTS
	if tris > MAX_PROP_TRIS:
		push_warning("glb_to_mesh: %s has %d triangles (budget %d)" % [glb, tris, MAX_PROP_TRIS])
	var prop_name: String = PREFIX + piece
	mesh.resource_name = prop_name
	var path: String = PROPS_DIR.path_join(prop_name + MESH_EXT)
	if ResourceSaver.save(mesh, path) != OK:
		printerr("glb_to_mesh: could not save %s" % path)
		return false
	print("glb_to_mesh: %s -> %s (%d triangles, scale %.3f)" % [glb, path, tris, fit_scale])
	return true


## A node's transform relative to the file's root (the nodes are not in the scene tree).
func _in_file(node: Node3D, root: Node) -> Transform3D:
	var xf: Transform3D = node.transform
	var parent: Node = node.get_parent()
	while parent != null and parent != root:
		if parent is Node3D:
			xf = (parent as Node3D).transform * xf
		parent = parent.get_parent()
	return xf


## The kit piece's collider bounds in its own space (its shapes are its direct children).
func _footprint(scene_path: String) -> AABB:
	var piece: Node = (load(scene_path) as PackedScene).instantiate()
	var bounds := AABB()
	var first: bool = true
	for shape_node: Node in piece.find_children("*", "CollisionShape3D", false, false):
		var cs := shape_node as CollisionShape3D
		var box: AABB = cs.transform * cs.shape.get_debug_mesh().get_aabb()
		bounds = box if first else bounds.merge(box)
		first = false
	piece.free()
	return bounds
