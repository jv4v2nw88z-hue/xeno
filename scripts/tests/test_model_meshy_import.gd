extends XenoTestScene
## Test: the Meshy import rules (MeshyRules, data/meshy.json; docs/meshy-workflow.md) on the two Meshy
## models already in the repo. The import hook and the drop checker read data/meshy.json themselves,
## and get the same values as Data; a file's prefix picks its category; WARDEN-7's model passes the
## character rules (budget, textures, the shared 24-bone rig, clips) and its shared-rig clips loop
## without its layers changing; a bone renamed off the rig is caught; the Meshy rifle is reported over
## the gear budget (a known open question); the 'unseen' rule puts every mesh on render layer 2 only
## and colliders on physics layer 1, the same bits LevelRules and the camera use.
## Play (F6): nothing to see; the checks print in the Output panel when run headless.

const DATA_FILE: String = "meshy"
const MODELS: String = "models"
const CHAR_GLB: String = "res://assets/models/characters/char_warden_7_meshy.glb"
const RIFLE_GLB: String = "res://assets/models/weapons/wpn_assault_rifle_meshy.glb"
const IMPORT_HOOK: String = "res://scripts/models/meshy_import.gd"
const CHECKER: String = "res://tools/godot/meshy_check.gd"
const RIG_BONE_COUNT: int = 24
const TRIANGLES_WORD: String = "triangles"
const RIG_WORD: String = "shared rig"
const RENAMED_BONE: String = "not_on_the_rig"
const SKINNED_ANIMS: PackedStringArray = ["idle", "walk", "run"]
## Meshy's include_fingers adds Mixamo finger bones under each hand (Brian, Dec 15: fingers for the
## main characters); a bone for hair or clothing is still off the rig.
const FINGER_BONES: PackedStringArray = ["mixamorig_LeftHandIndex1", "mixamorig_LeftHandIndex2", "mixamorig_RightHandThumb1"]
const HAND_BONES: PackedStringArray = ["mixamorig_LeftHand", "mixamorig_LeftHandIndex1", "mixamorig_RightHand"]
const HAIR_BONE: String = "hair_01"
## The Meshy Drifter (docs/meshy-prompts/drifter.md): imported, not yet swapped into drifter.tscn.
const DRIFTER_GLB: String = "res://assets/models/enemies/enemy_drifter_meshy.glb"
## The EnemyAnimator clips it must carry, and the ones of those that loop.
const DRIFTER_CLIPS: PackedStringArray = ["idle", "move", "attack", "death", "flinch"]
const DRIFTER_LOOPS: PackedStringArray = ["idle", "move"]


func run_checks() -> void:
	_check_config()
	_check_categories()
	_check_character()
	_check_fingers()
	_check_rifle()
	_check_drifter()
	await get_tree().process_frame


func _check_config() -> void:
	var cfg: Dictionary = MeshyRules.config()
	check(cfg.get(MeshyRules.CATEGORIES_KEY, {}) == Data.section(DATA_FILE, MeshyRules.CATEGORIES_KEY),
		"the import hook reads the same categories from data/meshy.json as Data")
	check(Data.texts(DATA_FILE, "rig.bone_names").size() == RIG_BONE_COUNT, "the shared rig has %d bones" % RIG_BONE_COUNT)
	check(MeshyRules.UNSEEN_LAYER_BIT == TopDownCamera.UNSEEN_LAYER_BIT and MeshyRules.WORLD_LAYER_BIT == LevelRules.WORLD_LAYER_BIT,
		"its layer bits are the camera's unseen layer and the level world layer")
	check(FileAccess.file_exists(IMPORT_HOOK) and FileAccess.file_exists(CHECKER), "the import hook and the drop checker are in place")
	var folders_ok: bool = true
	for key: String in _category_keys():
		folders_ok = folders_ok and DirAccess.dir_exists_absolute(Data.text(DATA_FILE, "categories.%s.folder" % key))
	check(folders_ok, "every category's folder exists")


func _category_keys() -> PackedStringArray:
	var out := PackedStringArray()
	for key: String in Data.section(DATA_FILE, MeshyRules.CATEGORIES_KEY):
		if not key.begins_with(MeshyRules.PRIVATE_KEY_PREFIX):
			out.append(key)
	return out


func _check_categories() -> void:
	var cats: Dictionary = Data.section(DATA_FILE, MeshyRules.CATEGORIES_KEY)
	check(MeshyRules.category_of(CHAR_GLB, cats) == "char" and MeshyRules.category_of(RIFLE_GLB, cats) == "wpn",
		"char_ and wpn_ files get the character and weapon rules")
	check(MeshyRules.category_of("res://x/Meshy_AI_Warden_7_Rigged.glb", cats).is_empty()
		and MeshyRules.category_of("res://x/_doc.glb", cats).is_empty()
		and MeshyRules.category_of("res://x/char_.glb", cats).is_empty(),
		"an unrenamed Meshy download, a note key or a bare prefix gets no category")


func _check_character() -> void:
	var cats: Dictionary = Data.section(DATA_FILE, MeshyRules.CATEGORIES_KEY)
	var rig: Dictionary = Data.section(DATA_FILE, MeshyRules.RIG_KEY)
	var scene := (load(CHAR_GLB) as PackedScene).instantiate() as Node3D
	var problems: PackedStringArray = MeshyRules.check(scene, cats["char"], rig)
	check(problems.is_empty(), "WARDEN-7's Meshy model passes the character rules (%s)" % "; ".join(problems))
	var bones: PackedStringArray = MeshyRules.bone_names(scene)
	var same: bool = bones.size() == RIG_BONE_COUNT
	for bone: String in Data.texts(DATA_FILE, "rig.bone_names"):
		same = same and bones.has(bone)
	check(same, "its skeleton is the shared rig in data/meshy.json")
	var clips: PackedStringArray = MeshyRules.clip_names(scene)
	var has_anims: bool = true
	var loops: PackedStringArray = Data.texts(DATA_FILE, "rig.loop_clips")
	for state: String in SKINNED_ANIMS:
		var clip: String = Data.text(MODELS, "characters.warden_7.skinned.anims." + state)
		has_anims = has_anims and clips.has(clip) and loops.has(clip)
	check(has_anims, "its idle, walk and run clips (models.json) are in the file and on the loop list")
	var layers_before: Array[int] = _layers(scene)
	MeshyRules.apply(scene, cats["char"], rig)
	var player := scene.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	var looped: bool = true
	for clip: String in clips:
		if loops.has(clip):
			looped = looped and player.get_animation(clip).loop_mode == Animation.LOOP_LINEAR
	check(looped, "the import rules loop its shared-rig clips")
	check(_layers(scene) == layers_before, "characters keep their layers (CharacterRig sets them)")
	check(MeshyRules.apply(scene, cats["char"], rig) == 0, "a second pass changes nothing")
	var skeleton := scene.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	skeleton.set_bone_name(skeleton.find_bone(rig["bone_names"][0]), RENAMED_BONE)
	var off_rig: PackedStringArray = MeshyRules.check(scene, cats["char"], rig)
	check(off_rig.size() == 1 and off_rig[0].contains(RIG_WORD) and off_rig[0].contains(RENAMED_BONE),
		"a model with a bone off the shared rig is caught")
	scene.free()


## Finger bones on top of the shared rig pass for characters (fingers true), not for a category
## without them; any other extra bone is still caught.
func _check_fingers() -> void:
	var cats: Dictionary = Data.section(DATA_FILE, MeshyRules.CATEGORIES_KEY)
	var rig: Dictionary = Data.section(DATA_FILE, MeshyRules.RIG_KEY)
	check(bool(cats["char"].get("fingers", false)), "characters may have finger bones")
	var scene := (load(CHAR_GLB) as PackedScene).instantiate() as Node3D
	var skeleton := scene.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	for i: int in FINGER_BONES.size():
		var bone: int = skeleton.get_bone_count()
		skeleton.add_bone(FINGER_BONES[i])
		skeleton.set_bone_parent(bone, skeleton.find_bone(HAND_BONES[i]))
	check(MeshyRules.finger_count(scene, rig) == FINGER_BONES.size(), "the finger bones are counted")
	var problems: PackedStringArray = MeshyRules.check(scene, cats["char"], rig)
	check(problems.is_empty(), "a character with finger bones passes (%s)" % "; ".join(problems))
	var no_fingers: Dictionary = (cats["char"] as Dictionary).duplicate()
	no_fingers["fingers"] = false
	var refused: PackedStringArray = MeshyRules.check(scene, no_fingers, rig)
	check(refused.size() == 1 and refused[0].contains(RIG_WORD), "without fingers in the category they are off the rig")
	skeleton.add_bone(HAIR_BONE)
	var hair: PackedStringArray = MeshyRules.check(scene, cats["char"], rig)
	check(hair.size() == 1 and hair[0].contains(HAIR_BONE) and not hair[0].contains(FINGER_BONES[0]),
		"another extra bone is still caught, and the fingers are not")
	scene.free()


func _check_rifle() -> void:
	var cats: Dictionary = Data.section(DATA_FILE, MeshyRules.CATEGORIES_KEY)
	var rig: Dictionary = Data.section(DATA_FILE, MeshyRules.RIG_KEY)
	var scene := (load(RIFLE_GLB) as PackedScene).instantiate() as Node3D
	var problems: PackedStringArray = MeshyRules.check(scene, cats["wpn"], rig)
	var tris: int = MeshyRules.triangle_count(scene)
	check(problems.size() == 1 and problems[0].contains(TRIANGLES_WORD) and tris > int(cats["wpn"]["max_tris"]),
		"the Meshy rifle is reported over the gear budget (%d triangles; open question)" % tris)
	check(MeshyRules.largest_texture_px(scene) <= int(cats["wpn"]["texture_px"]), "its imported textures are within the gear limit")
	var body := StaticBody3D.new()
	body.collision_layer = 0b1111
	body.collision_mask = 0b1111
	scene.add_child(body)
	var changed: int = MeshyRules.apply(scene, cats["prop"], rig)
	var unseen: bool = changed > 0
	for layer: int in _layers(scene):
		unseen = unseen and layer == TopDownCamera.UNSEEN_LAYER_BIT
	check(unseen, "the prop rule puts every mesh on render layer 2 only")
	check(body.collision_layer == LevelRules.WORLD_LAYER_BIT and body.collision_mask == 0, "and colliders on physics layer 1 with no mask")
	scene.free()


## The Meshy Drifter as imported (the hook has run): it passes the enemy rules, carries every clip
## EnemyAnimator plays, idle and move loop, and every mesh is on render layer 2 only.
func _check_drifter() -> void:
	var cats: Dictionary = Data.section(DATA_FILE, MeshyRules.CATEGORIES_KEY)
	var rig: Dictionary = Data.section(DATA_FILE, MeshyRules.RIG_KEY)
	check(MeshyRules.category_of(DRIFTER_GLB, cats) == "enemy", "enemy_ files get the enemy rules")
	var scene := (load(DRIFTER_GLB) as PackedScene).instantiate() as Node3D
	var problems: PackedStringArray = MeshyRules.check(scene, cats["enemy"], rig)
	check(problems.is_empty(), "the Meshy Drifter passes the enemy rules (%s)" % "; ".join(problems))
	var player: AnimationPlayer = EnemyAnimator.find_player(scene)
	check(player != null, "EnemyAnimator finds its AnimationPlayer")
	if player == null:
		scene.free()
		return
	var has_clips: bool = true
	for clip: String in DRIFTER_CLIPS:
		has_clips = has_clips and player.has_animation(clip)
	check(has_clips, "it has every EnemyAnimator clip (%s)" % ", ".join(DRIFTER_CLIPS))
	var looped: bool = true
	for clip: String in DRIFTER_LOOPS:
		looped = looped and player.get_animation(clip).loop_mode == Animation.LOOP_LINEAR
	check(looped, "its idle and move loop (rig.loop_clips)")
	var unseen: bool = not _layers(scene).is_empty()
	for layer: int in _layers(scene):
		unseen = unseen and layer == TopDownCamera.UNSEEN_LAYER_BIT
	check(unseen, "its meshes are on render layer 2 only")
	scene.free()


func _layers(root: Node) -> Array[int]:
	var out: Array[int] = []
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		out.append((node as MeshInstance3D).layers)
	return out
