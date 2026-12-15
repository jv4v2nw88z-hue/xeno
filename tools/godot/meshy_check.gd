extends SceneTree
## Checks Meshy GLBs before they come into the project (docs/meshy-workflow.md): loads each file with
## GLTFDocument (so it can sit outside res://, e.g. in assets/_incoming/ or a scratch folder) and
## prints its triangles, largest texture, bones and clips, and every problem MeshyRules.check finds
## for its category (data/meshy.json). Textures are measured as in the file, before Godot's import
## size limit. The exit code is the number of files with problems.
## Run: godot --headless --path . -s res://tools/godot/meshy_check.gd -- <file.glb> [more.glb ...]
##      [--category char] to check a file that is not renamed yet as that category.

const CATEGORY_FLAG: String = "--category"


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var forced: String = ""
	var files := PackedStringArray()
	var i: int = 0
	while i < args.size():
		if args[i] == CATEGORY_FLAG and i + 1 < args.size():
			forced = args[i + 1]
			i += 2
			continue
		files.append(args[i])
		i += 1
	if files.is_empty():
		printerr("usage: -- <file.glb> [more.glb ...] [--category char|wpn|enemy|prop|dev]")
		quit(1)
		return
	var cfg: Dictionary = MeshyRules.config()
	var categories: Dictionary = cfg.get(MeshyRules.CATEGORIES_KEY, {})
	var rig: Dictionary = cfg.get(MeshyRules.RIG_KEY, {})
	var failed: int = 0
	for file: String in files:
		if not _check(file, forced, categories, rig):
			failed += 1
	quit(failed)


func _check(file: String, forced: String, categories: Dictionary, rig: Dictionary) -> bool:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(file, state) != OK:
		printerr("%s: could not read it as glTF" % file)
		return false
	var scene: Node = doc.generate_scene(state)
	if scene == null:
		printerr("%s: no scene in the file" % file)
		return false
	var key: String = forced if not forced.is_empty() else MeshyRules.category_of(file, categories)
	print("%s" % file)
	print("  category   %s" % (key if not key.is_empty() else "(none: rename it char_/wpn_/enemy_/prop_/dev_ + snake_case)"))
	var size: Vector3 = MeshyRules.bounds(scene).size
	print("  size       %.3f x %.3f x %.3f m (X, Y up, Z; facing -Z is forward)" % [size.x, size.y, size.z])
	print("  triangles  %d" % MeshyRules.triangle_count(scene))
	print("  texture    %d px (largest, before the import limit)" % MeshyRules.largest_texture_px(scene))
	print("  bones      %d (%d finger bones)" % [MeshyRules.bone_names(scene).size(), MeshyRules.finger_count(scene, rig)])
	print("  clips      %s" % ", ".join(MeshyRules.clip_names(scene)))
	var ok: bool = not key.is_empty() and categories.has(key)
	if ok:
		for problem: String in MeshyRules.check(scene, categories[key], rig, false):
			print("  PROBLEM    %s" % problem)
			ok = false
	print("  %s" % ("OK" if ok else "NOT READY"))
	scene.free()
	return ok
