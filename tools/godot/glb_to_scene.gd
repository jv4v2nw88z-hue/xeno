extends SceneTree
## Turns the GLBs that tools/blender/build_character_models.py writes into text scenes (.tscn) with
## the meshes and materials embedded, so the models need no Git LFS and diff as text.
## Run: godot --headless --path . --script res://tools/godot/glb_to_scene.gd -- <glb dir>
## (tools/build_models.sh does both steps). Output: assets/models/<kind>/<name>.tscn, where the
## kind comes from the file prefix (char_ -> characters, wpn_ -> weapons, dev_ -> devices, prop_ -> props).
## Materials named emit_* become unshaded (lenses, screens, the muzzle flash); no mesh casts a shadow.

const OUT_DIRS: Dictionary = {
	"char_": "res://assets/models/characters/",
	"wpn_": "res://assets/models/weapons/",
	"dev_": "res://assets/models/devices/",
	"prop_": "res://assets/models/props/",
}
const EMIT_PREFIX: String = "emit_"
## Emissive colours are brightened this much so they read as lights on the dark sensor view.
const EMIT_BOOST: float = 1.4


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.is_empty():
		printerr("usage: -- <directory with .glb files>")
		quit(1)
		return
	var dir: String = args[0]
	var failed: int = 0
	for file: String in DirAccess.get_files_at(dir):
		if not file.ends_with(".glb"):
			continue
		if not _convert(dir.path_join(file)):
			failed += 1
	quit(failed)


func _convert(path: String) -> bool:
	var model: String = path.get_file().get_basename()
	var out_dir: String = ""
	for prefix: String in OUT_DIRS:
		if model.begins_with(prefix):
			out_dir = OUT_DIRS[prefix]
	if out_dir.is_empty():
		printerr("no output folder for ", model)
		return false
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(path, state) != OK:
		printerr("could not read ", path)
		return false
	var root: Node = doc.generate_scene(state)
	var scene_root := Node3D.new()
	scene_root.name = model.to_pascal_case()
	for child: Node in root.get_children():
		root.remove_child(child)
		scene_root.add_child(child)
	root.free()
	_fix(scene_root)
	_own(scene_root, scene_root)
	var packed := PackedScene.new()
	packed.pack(scene_root)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir))
	var out: String = out_dir + model + ".tscn"
	var err: Error = ResourceSaver.save(packed, out)
	scene_root.free()
	if err != OK:
		printerr("could not save ", out)
		return false
	print("wrote ", out)
	return true


func _fix(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mesh := mi.mesh
		if mesh != null:
			mesh.resource_name = String(mi.name).to_snake_case()
			for i: int in mesh.get_surface_count():
				var material := mesh.surface_get_material(i) as StandardMaterial3D
				if material != null and material.resource_name.begins_with(EMIT_PREFIX):
					material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
					material.albedo_color = (material.emission * EMIT_BOOST).clamp()
					material.emission_enabled = false
	for child: Node in node.get_children():
		_fix(child)


func _own(node: Node, owner_node: Node) -> void:
	for child: Node in node.get_children():
		child.owner = owner_node
		_own(child, owner_node)
