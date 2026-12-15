extends SceneTree
## Turns the enemy and boss .glb files made by tools/blender/build_enemy_models.py into text scenes
## (assets/models/enemies/<name>.tscn) with the meshes, materials and animations built in, so the
## repo needs no Git LFS for them and Godot needs no import step.
##   godot --headless --path . --script res://tools/godot/import_enemy_models.gd -- build/enemy_glb
## What it does to each model:
##  - every MeshInstance3D goes on render layer 2 (unseen) only, without shadows: the game camera
##    never draws it (docs/contracts.md "Physics and render layers"); the scan samples its shape;
##  - every animation keys every part (rest values where a part does not move), so switching
##    animations never leaves a part in the last one's pose; idle and move loop;
##  - the AnimationPlayer is named "AnimationPlayer" and the root keeps the model's name;
##  - the model sits under a "Rig" node shifted so its rest-pose footprint is centred on the root,
##    over the enemy's collision capsule: where its points show is where it can be hit.

const OUT_DIR: String = "res://assets/models/enemies/"
const UNSEEN_LAYER_BIT: int = 1 << 1
const LOOPING: Array[StringName] = [&"idle", &"move"]
const NEEDED: Array[StringName] = [&"idle", &"move", &"attack", &"death"]


func _init() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.is_empty():
		push_error("import_enemy_models: give the folder of .glb files")
		quit(1)
		return
	var folder: String = args[0]
	var failed: int = 0
	var files: PackedStringArray = DirAccess.get_files_at(folder)
	for file: String in files:
		if file.get_extension() != "glb":
			continue
		if not _convert(folder.path_join(file)):
			failed += 1
	quit(failed)


func _convert(path: String) -> bool:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(path, state) != OK:
		push_error("import_enemy_models: can't read %s" % path)
		return false
	var root: Node = doc.generate_scene(state)
	root.name = path.get_file().get_basename()
	var meshes: int = 0
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		mi.layers = UNSEEN_LAYER_BIT
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		meshes += 1
	var player := root.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if player == null:
		push_error("import_enemy_models: %s has no animations" % path)
		return false
	for anim_name: StringName in NEEDED:
		if not player.has_animation(anim_name):
			push_error("import_enemy_models: %s has no %s animation" % [path, anim_name])
			return false
	_fill_tracks(root, player)
	var rig := root as Node3D
	root = Node3D.new()
	root.name = rig.name
	rig.name = "Rig"
	var box: AABB = rest_bounds(rig)
	rig.position = Vector3(-box.get_center().x, 0.0, -box.get_center().z)
	root.add_child(rig)
	for node: Node in root.find_children("*", "", true, false):
		node.owner = root
	var packed := PackedScene.new()
	if packed.pack(root) != OK:
		push_error("import_enemy_models: can't pack %s" % path)
		return false
	var out: String = OUT_DIR + String(root.name) + ".tscn"
	if ResourceSaver.save(packed, out) != OK:
		push_error("import_enemy_models: can't write %s" % out)
		return false
	print("import_enemy_models: wrote %s (%d meshes, %d animations)" % [out, meshes, player.get_animation_list().size()])
	root.free()
	return true


## The bounding box of a model's meshes in its rest pose, in `top`'s own space.
static func rest_bounds(top: Node3D) -> AABB:
	var box := AABB()
	var first: bool = true
	for node: Node in top.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		var to_top := Transform3D.IDENTITY
		var walk: Node = mi
		while walk != top and walk is Node3D:
			to_top = (walk as Node3D).transform * to_top
			walk = walk.get_parent()
		var part_box: AABB = to_top * mi.get_aabb()
		box = part_box if first else box.merge(part_box)
		first = false
	return box


## Every animation gets a position, rotation and scale track for every mesh part.
func _fill_tracks(root: Node, player: AnimationPlayer) -> void:
	var base: Node = player.get_node(player.root_node)
	for anim_name: StringName in player.get_animation_list():
		var anim: Animation = player.get_animation(anim_name)
		anim.loop_mode = Animation.LOOP_LINEAR if anim_name in LOOPING else Animation.LOOP_NONE
		for node: Node in root.find_children("*", "MeshInstance3D", true, false):
			var part := node as Node3D
			var node_path: NodePath = base.get_path_to(part)
			_ensure(anim, node_path, Animation.TYPE_POSITION_3D, part.position)
			_ensure(anim, node_path, Animation.TYPE_ROTATION_3D, part.quaternion)
			_ensure(anim, node_path, Animation.TYPE_SCALE_3D, part.scale)


func _ensure(anim: Animation, node_path: NodePath, type: Animation.TrackType, rest: Variant) -> void:
	if anim.find_track(node_path, type) >= 0:
		return
	var track: int = anim.add_track(type)
	anim.track_set_path(track, node_path)
	match type:
		Animation.TYPE_POSITION_3D:
			anim.position_track_insert_key(track, 0.0, rest)
		Animation.TYPE_ROTATION_3D:
			anim.rotation_track_insert_key(track, 0.0, rest)
		Animation.TYPE_SCALE_3D:
			anim.scale_track_insert_key(track, 0.0, rest)
