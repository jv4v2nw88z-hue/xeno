extends XenoTestScene
## Test: Ines Varga's skinned Meshy model (agent/ines-model; data/models.json characters.ines_varga.skinned,
## made ready by tools/blender/ines_anims.py) and the Meshy nail gun (weapons.nail_gun.meshy).
## The player, as Ines, wears the model: inside the character triangle budget, on the shared rig,
## height_m tall, feet on the floor, facing screen up (-Z); every clip the other characters use is in
## the file (idle, walk, run, death and skinned_extras: hit, strafe, walk back, stairs, the beacon
## drop) and the moving ones loop; standing, walking and running pick their gaits (the Mixamo tree); the beacon drop
## plays her own clip with the arms left to it; her right hand holds the nail gun's pistol grip and
## her left the handheld scanner; the nail gun is a real nail gun's size with its nose to -Z.
## Play (F6): Ines stands in the light. WASD walks, left mouse fires, Q drops a beacon, Space pulses.

const PLAYER_SCENE: PackedScene = preload("res://scenes/player/player.tscn")
const MODELS: String = "models"
const MESHY: String = "meshy"
const ID: String = "ines_varga"
const WEAPON: String = "nail_gun"
const SETTLE_FRAMES: int = 30
const STEP_S: float = 1.0 / 60.0
const STEP_FRAMES: int = 60
const WALK_MPS: float = 1.2
const RUN_MPS: float = 2.8
const CROWN_BONE: String = "mixamorig_HeadTop_End"
const FACE_BONE: String = "headfront"
const TOE_BONES: PackedStringArray = ["mixamorig_LeftToeBase", "mixamorig_RightToeBase"]
## The crown bone ends above the hard hat's top: it may sit this much over height_m.
const CROWN_MIN_FRAC: float = 0.85
const CROWN_MAX_FRAC: float = 1.15
const TOE_MAX_M: float = 0.1
const HAND_TOLERANCE_M: float = 0.03
const CHAR_TRI_BUDGET: int = 10000
## The extra clip states the other characters use and Ines has.
const EXTRA_STATES: PackedStringArray = ["hit", "strafe_left", "strafe_right", "walk_back", "stairs_down", "ability_survey_beacon"]
const BEACON_STATE: String = "ability_survey_beacon"
## A framing nailer is about half a metre long.
const GUN_MIN_M: float = 0.4
const GUN_MAX_M: float = 0.7
const MUZZLE_TIP_TOLERANCE_M: float = 0.06
const BODY_PARTS: PackedStringArray = ["mixamorig_Hips", "mixamorig_Spine", "mixamorig_Spine1", "mixamorig_Spine2",
	"mixamorig_Neck", "mixamorig_Head", "mixamorig_RightShoulder", "mixamorig_RightArm", "mixamorig_RightForeArm",
	"mixamorig_LeftShoulder", "mixamorig_LeftArm", "mixamorig_LeftForeArm", "mixamorig_RightUpLeg", "mixamorig_LeftUpLeg"]
const POSE_FRAMES: int = 42
const POSE_SAMPLE_EVERY: int = 7
const FIRE_FRAME: int = 10
const EMOTE_ID: String = "flair"
## The forearm's wrist end rests on the pistol grip it holds: a few points of it count as inside.
const GRIP_TOUCH_MAX_POINTS: int = 8
const RELOAD_S: float = 0.8
const RELOAD_FRAMES: int = 60
const RELOAD_UP_MIN_DEG: float = 12.0
const RELOAD_MAG_MAX_M: float = 0.3
## A curled middle fingertip is under this fraction of the straight finger's wrist distance.
const CURL_MAX_FRAC: float = 0.85

var _player: Player


func setup() -> void:
	if not is_headless():
		_player = _spawn()


func run_checks() -> void:
	_check_asset()
	_player = _spawn()
	await wait_physics_frames(SETTLE_FRAMES)
	var rig: CharacterRig = (_player.get_node("Pivot/Avatar") as PlayerAvatar).rig
	check(CharacterRig.uses_skinned(ID) and rig != null and rig.skinned, "Ines wears the skinned model")
	if rig == null or not rig.skinned:
		return
	check(rig.skeleton != null and rig.anim != null and rig.pose != null, "it has its skeleton, clips and the upper-body modifier")
	_check_shape(rig)
	_check_hands(rig)
	_check_gun(rig)
	await _check_fingers(rig)
	_check_clips(rig)
	_check_beacon(rig)
	await _check_no_clipping(rig)
	await _check_reload(rig)
	await _check_emote(rig)
	await _check_dodge(rig)
	_player.queue_free()
	await get_tree().process_frame


func _check_asset() -> void:
	var path: String = Data.text(MODELS, "characters.%s.skinned.model" % ID)
	var scene := (load(path) as PackedScene).instantiate()
	var tris: int = 0
	for mi: Node in scene.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = (mi as MeshInstance3D).mesh
		for s: int in mesh.get_surface_count():
			tris += mesh.surface_get_array_index_len(s) / 3
	check(tris > 0 and tris <= CHAR_TRI_BUDGET, "her Meshy model keeps to the character budget (%d triangles)" % tris)
	var skeleton: Skeleton3D = null
	for node: Node in scene.find_children("*", "Skeleton3D", true, false):
		skeleton = node as Skeleton3D
	var missing: PackedStringArray = []
	for bone: String in Data.texts(MESHY, "rig.bone_names"):
		if skeleton == null or skeleton.find_bone(bone) < 0:
			missing.append(bone)
	check(missing.is_empty(), "its skeleton has every bone of the shared rig (missing: %s)" % ", ".join(missing))
	scene.free()


func _check_shape(rig: CharacterRig) -> void:
	var to_rig: Transform3D = rig.global_transform.affine_inverse()
	var crown: float = (to_rig * rig.pose.bone_position(rig.skeleton.find_bone(CROWN_BONE))).y
	var height: float = Data.num(MODELS, "characters.%s.skinned.height_m" % ID)
	check(crown > height * CROWN_MIN_FRAC and crown < height * CROWN_MAX_FRAC, "she stands about %.2f m tall (crown bone %.2f m)" % [height, crown])
	var lowest: float = INF
	for toe: String in TOE_BONES:
		lowest = minf(lowest, (to_rig * rig.pose.bone_position(rig.skeleton.find_bone(toe))).y)
	check(lowest >= 0.0 and lowest < TOE_MAX_M, "her feet are on the floor (toes %.3f m up)" % lowest)
	var face: int = rig.skeleton.find_bone(FACE_BONE)
	var head: Vector3 = to_rig * rig.pose.bone_position(rig.pose.head_bone)
	var front: Vector3 = to_rig * rig.pose.bone_position(face)
	check(face >= 0 and front.z < head.z, "she faces screen up, -Z (face %.2f m ahead of the head)" % (head.z - front.z))


func _check_hands(rig: CharacterRig) -> void:
	var right: Vector3 = rig.right_hand_target()
	var r_off: float = rig.hand_position("R").distance_to(right)
	check(rig.pose.hand_turned("R") and r_off < HAND_TOLERANCE_M, "her right hand holds the nail gun's grip (%.3f m)" % r_off)
	check(rig.scanner != null, "she carries the handheld scanner")
	var left: Variant = rig.left_hand_target()
	var l_off: float = rig.hand_position("L").distance_to(left as Vector3) if left != null else INF
	check(l_off < HAND_TOLERANCE_M, "her left hand holds the scanner (%.3f m)" % l_off)


## Her fingers curl round the grips (the baked clips carry none): a fingertip sits well inside its
## straight-finger distance from the wrist, and a shot squeezes the trigger finger further in.
func _check_fingers(rig: CharacterRig) -> void:
	var sk: Skeleton3D = rig.skeleton
	rig.pose.keep_bones = true
	await get_tree().process_frame
	await get_tree().process_frame
	var tips: Dictionary = {"R": "mixamorig_RightHandMiddle4", "L": "mixamorig_LeftHandMiddle4"}
	for side: String in tips:
		var hand: int = sk.find_bone("mixamorig_%sHand" % ("Right" if side == "R" else "Left"))
		var tip: int = sk.find_bone(tips[side])
		var rest: float = (sk.get_bone_global_rest(tip).origin - sk.get_bone_global_rest(hand).origin).length()
		var now: float = (rig.pose.posed_bones[tip].origin - rig.pose.posed_bones[hand].origin).length()
		check(hand >= 0 and tip >= 0 and now <= rest * CURL_MAX_FRAC, "her %s hand's fingers curl round the grip (%.0f%% of straight)" % [side, now / rest * 100.0])
	var index_tip: int = sk.find_bone("mixamorig_RightHandIndex4")
	var hand_r: int = sk.find_bone("mixamorig_RightHand")
	var before: float = (rig.pose.posed_bones[index_tip].origin - rig.pose.posed_bones[hand_r].origin).length()
	rig.play_fire()
	await get_tree().process_frame
	await get_tree().process_frame
	var squeezed: float = (rig.pose.posed_bones[index_tip].origin - rig.pose.posed_bones[hand_r].origin).length()
	check(squeezed < before, "a shot squeezes her trigger finger in (%.3f to %.3f)" % [before, squeezed])
	rig.pose.keep_bones = false


## Nothing of her touches the nail gun (hands and their fingers left out, they hold it) while she
## stands, walks, runs and fires, with the gun drooping and lagging on its springs.
func _check_no_clipping(rig: CharacterRig) -> void:
	rig.pose.keep_bones = true
	var start: Vector3 = _player.global_position
	var forward: Vector3 = -rig.global_basis.z.normalized()
	var shape: Dictionary = HoldClearance.rifle_shape(rig.weapon)
	var points: PackedVector3Array = HoldClearance.rifle_points(rig.weapon)
	for gait: Array in [["idle", 0.0], ["walk", WALK_MPS], ["run", RUN_MPS]]:
		var worst: int = 0
		for i: int in POSE_FRAMES:
			await get_tree().process_frame
			_player.global_position += forward * float(gait[1]) * get_process_delta_time()
			if i == FIRE_FRAME:
				rig.play_fire()
			if i % POSE_SAMPLE_EVERY == POSE_SAMPLE_EVERY - 1:
				var body: Dictionary = HoldClearance.posed_body(rig)
				var a: Dictionary = HoldClearance.body_in_rifle(rig, body, shape, BODY_PARTS)
				var b: Dictionary = HoldClearance.rifle_in_body(rig, body, points, BODY_PARTS)
				if HoldClearance.total(a, b) > worst:
					print("  touching: body in gun ", a, " gun in body ", b)
				worst = maxi(worst, HoldClearance.total(a, b))
		check(worst <= GRIP_TOUCH_MAX_POINTS, "%s: nothing of hers touches the nail gun but the wrist at the grip (%d points inside, up to %d)" % [gait[0], worst, GRIP_TOUCH_MAX_POINTS])
	rig.pose.keep_bones = false
	_player.global_position = start
	await get_tree().process_frame


## The reload is hers, one-handed: the nail gun tips muzzle up, its short magazine drops a hand's
## length (not a rifle magazine's 45 cm) and her right hand stays on the grip throughout.
func _check_reload(rig: CharacterRig) -> void:
	rig.play_reload(RELOAD_S)
	var up: float = 0.0
	var mag_low: float = 0.0
	var hand_off: float = 0.0
	for _i: int in RELOAD_FRAMES:
		await get_tree().process_frame
		up = maxf(up, rad_to_deg(rig.kick.rotation.x))
		if rig.mag != null:
			mag_low = maxf(mag_low, rig._mag_rest.y - rig.mag.position.y)
		hand_off = maxf(hand_off, rig.hand_position("R").distance_to(rig.right_hand_target()))
	check(up >= RELOAD_UP_MIN_DEG, "the reload tips the nail gun muzzle up (%.0f deg)" % up)
	check(mag_low <= RELOAD_MAG_MAX_M, "its short magazine drops a hand's length (%.2f m)" % mag_low)
	check(hand_off <= HAND_TOLERANCE_M, "her right hand stays on the grip through the reload (%.3f m)" % hand_off)


## The emote wheel's dances play on her, retargeted onto her bones (fingers and all), over the tree.
func _check_emote(rig: CharacterRig) -> void:
	var emotes: EmotePlayer = (_player.get_node("Pivot/Avatar") as PlayerAvatar).emotes
	check(emotes != null and emotes.play(EMOTE_ID) and rig.locomotion.outside_clip.ends_with(EMOTE_ID) and rig.arms_free(),
		"the %s emote plays on her, her arms left to it" % EMOTE_ID)
	await get_tree().process_frame
	if emotes != null:
		emotes.stop()
	await get_tree().process_frame


## The dodge plays the dodge clip over her gait, and the walk comes back.
func _check_dodge(rig: CharacterRig) -> void:
	rig.play_dodge(Data.num("characters", ID + ".dodge_s"))
	await get_tree().process_frame
	check(rig.locomotion.move_kind == LocomotionTree.MOVE_DODGE and rig.locomotion.move_clip.ends_with(Data.text(MODELS, "characters.%s.skinned.locomotion.dodge" % ID)),
		"the dodge plays her dodge clip (%s)" % rig.locomotion.move_clip)
	await wait_physics_frames(SETTLE_FRAMES * 2)


func _check_gun(rig: CharacterRig) -> void:
	check(CharacterRig.uses_meshy_weapon(WEAPON), "she holds the Meshy nail gun")
	var to_gun: Transform3D = rig.weapon.global_transform.affine_inverse()
	var box := AABB()
	var first: bool = true
	for mi: MeshInstance3D in HoldClearance.weapon_meshes(rig.weapon):
		var b: AABB = (to_gun * mi.global_transform) * mi.get_aabb()
		box = b if first else box.merge(b)
		first = false
	check(box.size.z > GUN_MIN_M and box.size.z < GUN_MAX_M and box.size.x < box.size.z,
		"it is a nail gun's length, along -Z (%.2f x %.2f x %.2f m)" % [box.size.x, box.size.y, box.size.z])
	var muzzle: Vector3 = to_gun * rig.muzzle.global_position
	check(absf(muzzle.z - box.position.z) < MUZZLE_TIP_TOLERANCE_M and muzzle.y > box.position.y and muzzle.y < box.end.y,
		"its muzzle is at the nose (%.2f m from the tip)" % absf(muzzle.z - box.position.z))


func _check_clips(rig: CharacterRig) -> void:
	var missing: PackedStringArray = []
	for state: String in [CharacterRig.ANIM_IDLE, CharacterRig.ANIM_WALK, CharacterRig.ANIM_RUN, CharacterRig.ANIM_DEATH]:
		if not rig.has_clip(state):
			missing.append(state)
	for state: String in EXTRA_STATES:
		if not rig.has_clip(state):
			missing.append(state)
	check(missing.is_empty(), "every clip the other characters use is in her file (missing: %s)" % ", ".join(missing))
	var not_looping: PackedStringArray = []
	var loop_states: Array = [CharacterRig.ANIM_IDLE, CharacterRig.ANIM_WALK, CharacterRig.ANIM_RUN]
	loop_states.append_array(Data.texts(MODELS, "skinned_extras.loop"))
	for state: String in loop_states:
		var clip: String = rig.clip_for(state)
		if not rig.anim.has_animation(clip) or rig.anim.get_animation(clip).loop_mode != Animation.LOOP_LINEAR:
			not_looping.append(clip)
	check(not_looping.is_empty(), "the moving clips loop (not looping: %s)" % ", ".join(not_looping))
	var loco: LocomotionTree = rig.locomotion
	check(loco != null and rig.anim_state == CharacterRig.ANIM_IDLE and loco.gait == LocomotionTree.GAIT_IDLE,
		"standing still plays her baked Mixamo idle")
	var forward: Vector3 = -rig.global_basis.z.normalized()
	_drive(rig, forward * WALK_MPS)
	check(loco.gait == LocomotionTree.GAIT_WALK, "walking plays the walk clips")
	_drive(rig, forward * RUN_MPS)
	check(loco.gait == LocomotionTree.GAIT_RUN, "running plays the run clips")
	_drive(rig, Vector3.ZERO)


func _check_beacon(rig: CharacterRig) -> void:
	check(rig.play_action(BEACON_STATE) and rig.locomotion.outside_clip.ends_with(rig.clip_for(BEACON_STATE)) and rig.arms_free(),
		"the beacon drop plays %s over the tree, arms left to the clip" % rig.clip_for(BEACON_STATE))


func _drive(rig: CharacterRig, velocity: Vector3) -> void:
	rig.set_process(false)
	for _i: int in STEP_FRAMES:
		_player.global_position += velocity * STEP_S
		rig._update_pose(STEP_S)
	rig.set_process(true)


func _spawn() -> Player:
	var player := PLAYER_SCENE.instantiate() as Player
	player.character_id = ID
	player.name = "Player"
	add_child(player)
	return player
