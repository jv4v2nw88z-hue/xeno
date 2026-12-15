extends SceneTree
## Turns the prop_<piece>.glb files from tools/blender/build_pump_hall_props.py into text meshes
## (prop_<piece>.tres) that tools/gen_kit.py puts in the kit pieces, so the models live in git as
## text (no Git LFS) and need no import step. Only the drawn mesh (named prop_<piece>) is kept: the
## kit's own colliders stay, since their silhouette is tuned for the pulse.
## Usage: godot --headless --path . -s tools/glb_to_mesh.gd -- <glb dir> <out dir>
## e.g.   godot --headless --path . -s tools/glb_to_mesh.gd -- build/props assets/models/props

const PREFIX: String = "prop_"
const GLB_EXT: String = ".glb"
const MESH_EXT: String = ".tres"
const EXIT_USAGE: int = 2


func _init() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() != 2:
		printerr("usage: -s tools/glb_to_mesh.gd -- <glb dir> <out dir>")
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
