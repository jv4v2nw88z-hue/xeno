@tool
extends EditorScenePostImport
## Import script for models made with Meshy AI (docs/meshy-workflow.md). Set it on a Meshy .glb in
## the Import dock (Import Script) and reimport, or let tools/meshy/apply_import_settings.py set it.
## The file-name prefix picks the rules in data/meshy.json categories (char_, wpn_, enemy_, prop_,
## dev_): props and enemies go on render layer 2 only like level art; characters and weapons keep
## their layers (CharacterRig sets them); the shared rig's walk, run and idle clips loop. Anything
## over the category's budget, or a character not on the shared rig, is reported as a warning.


func _post_import(scene: Node) -> Object:
	var cfg: Dictionary = MeshyRules.config()
	var categories: Dictionary = cfg.get(MeshyRules.CATEGORIES_KEY, {})
	var rig: Dictionary = cfg.get(MeshyRules.RIG_KEY, {})
	var path: String = get_source_file()
	var key: String = MeshyRules.category_of(path, categories)
	if key.is_empty():
		push_warning("Meshy import %s: rename it with a category prefix (%s) and snake_case" % [path, ", ".join(categories.keys())])
		return scene
	var category: Dictionary = categories[key]
	MeshyRules.apply(scene, category, rig)
	for problem: String in MeshyRules.check(scene, category, rig):
		push_warning("Meshy import %s: %s" % [path, problem])
	return scene
