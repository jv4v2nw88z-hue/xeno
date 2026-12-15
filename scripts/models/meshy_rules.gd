class_name MeshyRules
extends RefCounted
## Rules for models made with Meshy AI (docs/meshy-workflow.md), as plain functions on data so the
## Godot import hook (scripts/models/meshy_import.gd), the drop checker (tools/godot/meshy_check.gd)
## and the tests share them. The numbers are in data/meshy.json:
##   categories.<prefix>  budget, texture size and layer rule per file-name prefix (char_, wpn_, ...)
##   rig                  the shared 24-bone rig (WARDEN-7's) and the clips that loop
## config() reads data/meshy.json itself instead of through the Data autoload, and the layer rule
## is written out here rather than calling LevelRules, because the import hook runs inside the editor
## and the checker runs as a -s script, where the game's autoloads (which LevelRules' dependencies
## use) are not loaded. test_model_meshy_import checks the result against LevelRules.

const CONFIG_PATH: String = "res://data/meshy.json"
const CATEGORIES_KEY: String = "categories"
const RIG_KEY: String = "rig"
const PRIVATE_KEY_PREFIX: String = "_"
const PREFIX_SEPARATOR: String = "_"
const LAYERS_UNSEEN: String = "unseen"
const LAYERS_KEEP: String = "keep"
const TRIANGLE_CORNERS: int = 3
## Render layer 2 ("unseen") and physics layer 1 ("world") as bits (project.godot layer names;
## the same values as TopDownCamera.UNSEEN_LAYER_BIT and LevelRules.WORLD_LAYER_BIT).
const UNSEEN_LAYER_BIT: int = 1 << 1
const WORLD_LAYER_BIT: int = 1


## data/meshy.json as a Dictionary ({} and an error if it is missing or broken).
static func config() -> Dictionary:
	if not FileAccess.file_exists(CONFIG_PATH):
		push_error("MeshyRules: missing %s" % CONFIG_PATH)
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(CONFIG_PATH))
	if not parsed is Dictionary:
		push_error("MeshyRules: %s is not a JSON object" % CONFIG_PATH)
		return {}
	return parsed


## The category key for a model file ("char" for .../char_warden_7_meshy.glb), or "" when its
## prefix is not one of the categories (an unrenamed Meshy download such as Meshy_AI_*.glb).
static func category_of(path: String, categories: Dictionary) -> String:
	var base: String = path.get_file().get_basename()
	var prefix: String = base.get_slice(PREFIX_SEPARATOR, 0)
	if prefix.is_empty() or prefix.begins_with(PRIVATE_KEY_PREFIX) or not categories.has(prefix):
		return ""
	if base.length() <= prefix.length() + 1 or base != base.to_lower():
		return ""
	return prefix


## Triangles drawn by every MeshInstance3D under root (root included).
static func triangle_count(root: Node) -> int:
	var tris: int = 0
	for mi: MeshInstance3D in _meshes(root):
		if mi.mesh == null:
			continue
		for s: int in mi.mesh.get_surface_count():
			var arrays: Array = mi.mesh.surface_get_arrays(s)
			var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			if index.is_empty():
				tris += (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / TRIANGLE_CORNERS
			else:
				tris += index.size() / TRIANGLE_CORNERS
	return tris


## The box around every mesh under root, in root's space. A skinned mesh is drawn through its
## skeleton, not its node transform, so its own box is taken as it is (as CharacterRig measures).
static func bounds(root: Node) -> AABB:
	var box := AABB()
	var first: bool = true
	var root_3d := root as Node3D
	for mi: MeshInstance3D in _meshes(root):
		if mi.mesh == null:
			continue
		var to_root: Transform3D = Transform3D.IDENTITY if mi.skin != null else _to_root(root_3d, mi)
		var part: AABB = to_root * mi.mesh.get_aabb()
		box = part if first else box.merge(part)
		first = false
	return box


static func _to_root(root: Node3D, node: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var n: Node = node
	while n != null and n != root:
		if n is Node3D:
			t = (n as Node3D).transform * t
		n = n.get_parent()
	return t


## The largest width or height of any texture the model's materials use.
static func largest_texture_px(root: Node) -> int:
	var biggest: int = 0
	for mi: MeshInstance3D in _meshes(root):
		if mi.mesh == null:
			continue
		for s: int in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(s) as BaseMaterial3D
			if mat == null:
				continue
			for param: int in BaseMaterial3D.TEXTURE_MAX:
				var tex: Texture2D = mat.get_texture(param)
				if tex != null:
					biggest = maxi(biggest, maxi(tex.get_width(), tex.get_height()))
	return biggest


## Bone names of the first Skeleton3D under root (empty if there is none).
static func bone_names(root: Node) -> PackedStringArray:
	var out := PackedStringArray()
	var skeleton := _first(root, "Skeleton3D") as Skeleton3D
	if skeleton != null:
		for i: int in skeleton.get_bone_count():
			out.append(skeleton.get_bone_name(i))
	return out


## Whether `bone` is a finger bone (its name starts with one of rig.finger_bone_prefixes), which a
## category with fingers true may carry on top of the shared rig.
static func is_finger_bone(bone: String, rig: Dictionary) -> bool:
	for prefix: String in rig.get("finger_bone_prefixes", []):
		if bone.begins_with(prefix):
			return true
	return false


## How many finger bones the first Skeleton3D under root has.
static func finger_count(root: Node, rig: Dictionary) -> int:
	var count: int = 0
	for bone: String in bone_names(root):
		if is_finger_bone(bone, rig):
			count += 1
	return count


## Clip names of the first AnimationPlayer under root.
static func clip_names(root: Node) -> PackedStringArray:
	var out := PackedStringArray()
	var player := _first(root, "AnimationPlayer") as AnimationPlayer
	if player != null:
		for clip: StringName in player.get_animation_list():
			out.append(str(clip))
	return out


## What is wrong with a model for its category (empty = fine): over the triangle budget, textures
## bigger than the import limit, and for skinned categories no skeleton or clips, or bones that
## differ from the shared rig (finger bones are allowed where the category has fingers true).
## check_textures false skips the texture size (a file read straight
## from disk has its full-size textures; the limit only applies once Godot imports it).
static func check(root: Node, category: Dictionary, rig: Dictionary, check_textures: bool = true) -> PackedStringArray:
	var problems := PackedStringArray()
	var tris: int = triangle_count(root)
	var max_tris: int = int(category.get("max_tris", 0))
	if tris == 0:
		problems.append("no triangles: the file holds no mesh")
	elif tris > max_tris:
		problems.append("%d triangles, over the budget of %d (decimate it: tools/blender/meshy_prepare.py --max-tris, or Remesh in Meshy)" % [tris, max_tris])
	var px: int = largest_texture_px(root)
	var max_px: int = int(category.get("texture_px", 0))
	if check_textures and px > max_px:
		problems.append("a %d px texture, over the %d px limit (tools/meshy/apply_import_settings.py sets the import limit)" % [px, max_px])
	if bool(category.get("skinned", false)):
		var bones: PackedStringArray = bone_names(root)
		if bones.is_empty():
			problems.append("no Skeleton3D: rig it in Meshy on the shared rig first")
		else:
			var missing := PackedStringArray()
			for bone: String in rig.get("bone_names", []):
				if not bones.has(bone):
					missing.append(bone)
			var extra := PackedStringArray()
			var fingers_ok: bool = bool(category.get("fingers", false))
			for bone: String in bones:
				if not (rig.get("bone_names", []) as Array).has(bone) and not (fingers_ok and is_finger_bone(bone, rig)):
					extra.append(bone)
			if not missing.is_empty() or not extra.is_empty():
				problems.append("not the shared rig: missing bones %s, extra bones %s" % [", ".join(missing), ", ".join(extra)])
		if clip_names(root).is_empty():
			problems.append("no AnimationPlayer clips: animate it in Meshy and merge the clips (tools/blender/meshy_prepare.py)")
	return problems


## Applies the category's import rules to a model and returns how many things it changed: the
## 'unseen' layer rule (as LevelRules.apply_layer_rules: every mesh on render layer 2 only, every
## collider on physics layer 1 with no mask) and a linear loop on every clip named in rig.loop_clips.
static func apply(root: Node, category: Dictionary, rig: Dictionary) -> int:
	var changed: int = 0
	if str(category.get("layers", LAYERS_KEEP)) == LAYERS_UNSEEN:
		for mi: MeshInstance3D in _meshes(root):
			if mi.layers != UNSEEN_LAYER_BIT:
				mi.layers = UNSEEN_LAYER_BIT
				changed += 1
		var bodies: Array[Node] = root.find_children("*", "CollisionObject3D", true, false)
		for node: Node in bodies:
			var body := node as CollisionObject3D
			if body.collision_layer != WORLD_LAYER_BIT or body.collision_mask != 0:
				body.collision_layer = WORLD_LAYER_BIT
				body.collision_mask = 0
				changed += 1
	var player := _first(root, "AnimationPlayer") as AnimationPlayer
	if player != null:
		for clip: String in rig.get("loop_clips", []):
			if player.has_animation(clip):
				var animation: Animation = player.get_animation(clip)
				if animation.loop_mode != Animation.LOOP_LINEAR:
					animation.loop_mode = Animation.LOOP_LINEAR
					changed += 1
	return changed


static func _meshes(root: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	if root is MeshInstance3D:
		out.append(root as MeshInstance3D)
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		out.append(node as MeshInstance3D)
	return out


static func _first(root: Node, type: String) -> Node:
	if root.is_class(type):
		return root
	var found: Array[Node] = root.find_children("*", type, true, false)
	return found[0] if not found.is_empty() else null
