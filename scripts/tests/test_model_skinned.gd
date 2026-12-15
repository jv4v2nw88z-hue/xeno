extends XenoTestScene
## Test: WARDEN-7's skinned Meshy model (agent/meshy-warden; CharacterRig skinned mode, SkinnedPose,
## data/models.json characters.warden_7.skinned). The player, as WARDEN-7, wears the Meshy model:
## 2 m tall, feet on the floor, facing screen up (-Z) like the rigid model; its idle, walk and run
## clips loop and play from how fast the rig moves (backwards when it backs off); both hands hold
## the rifle's grips through the IK, through a shot and a reload; it draws on the seen and avatar
## layers with the cel look and ink outline; an outfit tints its one textured material; death
## freezes the clip and tips the body over. use_skinned false brings back the rigid model, and the
## model keeps to the character triangle budget with its textures limited on import.
## The rifle is the code-built grey M16 (weapons.assault_rifle, use_meshy false): a real rifle's
## length, barrel to -Z, its muzzle (tracer, flash and gunshot light) at the barrel, every surface a
## flat grey, cel-shaded on the same layers, and the default skin keeps it grey; use_meshy true
## still brings back the user's Meshy rifle.
## The hold (agent/warden-grip): the barrel points the way he faces, the right hand is turned onto
## the pistol grip and the left onto the handguard, and in idle, walk and run no part of his torso
## (the skinned mesh, posed on the CPU from the bones) is inside the rifle.
## Play (F6): WARDEN-7 stands in the light. WASD walks, left mouse fires, R reloads, Space pulses.

const PLAYER_SCENE: PackedScene = preload("res://scenes/player/player.tscn")
const MODELS: String = "models"
const ID: String = "warden_7"
const SETTLE_FRAMES: int = 6
const ANIM_FRAMES: int = 3
const STEP_S: float = 1.0 / 60.0
const STEP_FRAMES: int = 60
const SPARE_S: float = 0.25
## Ground speeds to drive the rig at (m/s): a walk and a run for WARDEN-7's clips.
const WALK_MPS: float = 1.2
const RUN_MPS: float = 4.5
## Bones of the Meshy model's Mixamo skeleton the shape checks measure.
const CROWN_BONE: String = "mixamorig_HeadTop_End"
const FACE_BONE: String = "headfront"
const TOE_BONES: PackedStringArray = ["mixamorig_LeftToeBase", "mixamorig_RightToeBase"]
const CROWN_MIN_FRAC: float = 0.9
const TOE_MAX_M: float = 0.1
## When in the reload the left hand is checked on the magazine (after it is back in).
const RELOAD_CHECK_FRAC: float = 0.9
const HAND_TOLERANCE_M: float = 0.03
const CHAR_TRI_BUDGET: int = 10000
const TEXTURE_LIMIT_PX: int = 1024
const WEAPON: String = "assault_rifle"
## The rifle's length (m) and how far the muzzle may sit from the barrel's tip.
## A real M16A2 is about 1.0 m; WARDEN-7 is 2 m tall, so his reads right up to about 1.15 m.
const RIFLE_MIN_M: float = 0.9
const RIFLE_MAX_M: float = 1.2
## How coloured a rifle surface may be and still count as grey (HSV saturation; the M16 greys are a
## little cool, up to about 0.16; the old orange was about 0.9).
const GREY_MAX_SATURATION: float = 0.2
const MUZZLE_TIP_TOLERANCE_M: float = 0.06
const SEEN_LAYER: int = 1
const AVATAR_LAYER: int = 4
## How far the barrel may point off his facing (degrees), and how much the rifle's box is shrunk
## before the torso is checked against it (the stock may rest against the chest plate).
const BARREL_TOLERANCE_DEG: float = 3.0
const RIFLE_CONTACT_M: float = 0.01
## Bones whose skin counts as the torso (the arms and hands may touch the rifle; that is the hold).
const TORSO_BONES: PackedStringArray = ["mixamorig_Spine", "mixamorig_Spine1", "mixamorig_Spine2", "mixamorig_Neck",
	"mixamorig_LeftShoulder", "mixamorig_RightShoulder", "mixamorig_Head"]
## Bones whose skin counts as the arms for the stock check (the hands hold the grips).
const ARM_BONES: PackedStringArray = ["mixamorig_LeftArm", "mixamorig_LeftForeArm", "mixamorig_RightArm",
	"mixamorig_RightForeArm"]
## How many arm vertices may touch the stock (his armoured wrist brushes its front, behind the grip;
## the old hold put about 80 through it).
const ARM_HITS_MAX: int = 10
## Where the stock starts: this far behind the pistol grip (weapon space, metres).
const STOCK_FROM_GRIP_M: float = 0.06
## How long each pose is watched for the torso check, and how often it is sampled.
const POSE_FRAMES: int = 60
const POSE_SAMPLE_EVERY: int = 6
## How many of the torso's vertices may sit inside the rifle's box (none).
const TORSO_HITS_MAX: int = 0

var _player: Player


func setup() -> void:
	if not is_headless():
		_player = _spawn()


func run_checks() -> void:
	_check_asset()
	_player = _spawn()
	await wait_physics_frames(SETTLE_FRAMES)
	var avatar := _player.get_node("Pivot/Avatar") as PlayerAvatar
	var rig: CharacterRig = avatar.rig
	check(CharacterRig.uses_skinned(ID) and rig != null and rig.skinned, "WARDEN-7 wears the skinned model")
	if rig == null or not rig.skinned:
		return
	check(rig.skeleton != null and rig.anim != null and rig.pose != null and rig.pose.get_parent() == rig.skeleton,
		"it has its skeleton, clips and the upper-body modifier")
	_check_shape(rig)
	_check_layers_and_look(rig)
	await _check_hands(rig)
	_check_clips(rig)
	await _check_rifle(rig)
	_check_barrel(rig)
	await _check_no_clipping(rig)
	await _check_outfit(rig)
	await _check_death(rig)
	_player.queue_free()
	await get_tree().process_frame
	await _check_fallback()


func _check_asset() -> void:
	var path: String = Data.text(MODELS, "characters.%s.skinned.model" % ID)
	var scene := (load(path) as PackedScene).instantiate() as Node3D
	var tris: int = 0
	var biggest: int = 0
	for node: Node in scene.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = (node as MeshInstance3D).mesh
		for s: int in mesh.get_surface_count():
			var index: PackedInt32Array = mesh.surface_get_arrays(s)[Mesh.ARRAY_INDEX]
			tris += index.size() / 3
			var mat := mesh.surface_get_material(s) as BaseMaterial3D
			for tex: Texture2D in [mat.albedo_texture, mat.normal_texture, mat.metallic_texture]:
				if tex != null:
					biggest = maxi(biggest, maxi(tex.get_width(), tex.get_height()))
	check(tris > 0 and tris <= CHAR_TRI_BUDGET, "the Meshy model keeps to the character budget (%d triangles)" % tris)
	check(biggest > 0 and biggest <= TEXTURE_LIMIT_PX, "its textures are limited to %d px on import (%d)" % [TEXTURE_LIMIT_PX, biggest])
	scene.free()


## 2 m tall, feet on the floor, facing -Z (screen up) like the rigid model. A skinned mesh is drawn
## through its skeleton, so this measures the bones: the crown is just under the top of the helmet.
func _check_shape(rig: CharacterRig) -> void:
	var to_rig: Transform3D = rig.global_transform.affine_inverse()
	var crown: float = (to_rig * rig.pose.bone_position(rig.skeleton.find_bone(CROWN_BONE))).y
	var height: float = Data.num(MODELS, "characters.%s.skinned.height_m" % ID)
	check(crown > height * CROWN_MIN_FRAC and crown <= height, "it stands %.2f m tall to the crown, like the rigid model (%.2f m)" % [crown, height])
	var lowest: float = INF
	for toe: String in TOE_BONES:
		lowest = minf(lowest, (to_rig * rig.pose.bone_position(rig.skeleton.find_bone(toe))).y)
	check(lowest >= 0.0 and lowest < TOE_MAX_M, "its feet are on the floor (toes %.3f m up)" % lowest)
	var face: int = rig.skeleton.find_bone(FACE_BONE)
	var head: Vector3 = to_rig * rig.pose.bone_position(rig.pose.head_bone)
	var front: Vector3 = to_rig * rig.pose.bone_position(face)
	check(face >= 0 and front.z < head.z, "it faces screen up, -Z (face %.2f m ahead of the head)" % (head.z - front.z))


func _check_layers_and_look(rig: CharacterRig) -> void:
	var layered: bool = rig.meshes().size() > 0
	var toon: bool = true
	for mi: MeshInstance3D in rig.meshes():
		layered = layered and mi.layers == SEEN_LAYER | AVATAR_LAYER
	var body := rig.model.get_node(CharacterRig.BODY_NODE) as Node3D
	for node: Node in body.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		for i: int in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(i) as BaseMaterial3D
			toon = toon and mat != null and ToonStyle.is_toon(mat) and mat.diffuse_mode == BaseMaterial3D.DIFFUSE_TOON \
				and mat.next_pass == ToonStyle.model_outline()
	check(layered, "the model draws on the seen and avatar layers, lit by the player's lamp")
	if ToonStyle.enabled():
		check(toon, "the model is cel-shaded with the ink outline")


func _check_hands(rig: CharacterRig) -> void:
	await get_tree().create_timer(Data.num(MODELS, "equip_s") * 2.0).timeout
	check(rig.pose.runs > 0, "the upper-body modifier runs after the clips")
	_check_grips(rig, "at rest")
	check(_player.gun.try_fire(), "WARDEN-7 fires")
	await get_tree().process_frame
	await get_tree().process_frame
	_check_grips(rig, "through the kick")
	_player.gun.magazine = 0
	check(_player.gun.reload(), "WARDEN-7 reloads")
	await get_tree().create_timer(_player.gun.reload_time * RELOAD_CHECK_FRAC).timeout
	var left: Variant = rig.left_hand_target()
	var off: float = rig.hand_position("L").distance_to(left as Vector3) if left != null else INF
	check(rig.is_reloading() and off < HAND_TOLERANCE_M, "the left hand follows the magazine in the reload (%.3f m)" % off)
	await get_tree().create_timer(_player.gun.reload_time * (1.0 - RELOAD_CHECK_FRAC) + SPARE_S).timeout


func _check_grips(rig: CharacterRig, when: String) -> void:
	var right: Vector3 = rig.right_hand_target()
	var left: Vector3 = rig.left_hand_target()
	check(rig.pose.hand_turned("R") and rig.pose.hand_turned("L"), "both hands are turned onto the grips %s" % when)
	check(rig.hand_position("R").distance_to(right) < HAND_TOLERANCE_M and rig.hand_position("L").distance_to(left) < HAND_TOLERANCE_M,
		"both hands hold the rifle %s (%.3f, %.3f m)" % [when, rig.hand_position("R").distance_to(right), rig.hand_position("L").distance_to(left)])


## Idle, walk and run map to the model's clips, loop, and follow the speed.
func _check_clips(rig: CharacterRig) -> void:
	var looped: bool = true
	for state: String in [CharacterRig.ANIM_IDLE, CharacterRig.ANIM_WALK, CharacterRig.ANIM_RUN]:
		var clip: String = Data.text(MODELS, "characters.%s.skinned.anims.%s" % [ID, state])
		looped = looped and rig.anim.has_animation(clip) and rig.anim.get_animation(clip).loop_mode == Animation.LOOP_LINEAR
	check(looped, "idle, walk and run map to the model's own clips, looping")
	check(rig.anim_state == CharacterRig.ANIM_IDLE and rig.anim.current_animation == _clip(CharacterRig.ANIM_IDLE),
		"standing still plays %s" % _clip(CharacterRig.ANIM_IDLE))
	var forward: Vector3 = -rig.global_basis.z.normalized()
	_drive(rig, forward * WALK_MPS)
	check(rig.anim_state == CharacterRig.ANIM_WALK and rig.anim.current_animation == _clip(CharacterRig.ANIM_WALK) and rig.anim.speed_scale > 0.0,
		"walking plays %s (%.2f m/s, rate %.2f)" % [_clip(CharacterRig.ANIM_WALK), rig.move_speed, rig.anim.speed_scale])
	_drive(rig, forward * RUN_MPS)
	check(rig.anim_state == CharacterRig.ANIM_RUN and rig.anim.current_animation == _clip(CharacterRig.ANIM_RUN),
		"running plays %s (%.2f m/s)" % [_clip(CharacterRig.ANIM_RUN), rig.move_speed])
	_drive(rig, -forward * WALK_MPS)
	check(rig.anim_state == CharacterRig.ANIM_WALK and rig.anim.speed_scale < 0.0, "backing off plays the walk backwards (rate %.2f)" % rig.anim.speed_scale)
	_drive(rig, Vector3.ZERO)
	check(rig.anim_state == CharacterRig.ANIM_IDLE, "stopping goes back to idle")


func _clip(state: String) -> String:
	return Data.text(MODELS, "characters.%s.skinned.anims.%s" % [ID, state])


## Moves the player at `velocity` for a second at a steady 60 frames a second.
func _drive(rig: CharacterRig, velocity: Vector3) -> void:
	rig.set_process(false)
	for _i: int in STEP_FRAMES:
		_player.global_position += velocity * STEP_S
		rig._update_pose(STEP_S)
	rig.set_process(true)


## The outfit's colour is mixed over the one textured material; the weapon skin still paints the gun.
func _check_outfit(rig: CharacterRig) -> void:
	var outfit: Dictionary = ShopRules.outfits(ID)[0] as Dictionary
	rig.wear_look({"outfit": outfit})
	await get_tree().process_frame
	var names: PackedStringArray = Data.texts(MODELS, "characters.%s.skinned.outfit_primary" % ID)
	var mix: float = Data.num(MODELS, "characters.%s.skinned.outfit_tint_mix" % ID)
	var tinted: int = 0
	for mi: MeshInstance3D in rig.meshes():
		for i: int in mi.mesh.get_surface_count():
			var own: Material = mi.mesh.surface_get_material(i)
			var shown := mi.get_surface_override_material(i) as BaseMaterial3D
			if own != null and own.resource_name in names and shown != null:
				var want: Color = (own as BaseMaterial3D).albedo_color.lerp(Color.html(String(outfit["primary"])), mix)
				if shown.albedo_color.is_equal_approx(want) and shown.albedo_texture == (own as BaseMaterial3D).albedo_texture:
					tinted += 1
	check(tinted > 0, "an outfit tints the textured body (%d surface, mix %.2f)" % [tinted, mix])
	rig.wear_look({})


func _check_death(rig: CharacterRig) -> void:
	var standing: float = rig.head_position().y
	Events.player_died.emit(_player.global_position)
	await get_tree().create_timer(Data.num(MODELS, "death_s") + SPARE_S).timeout
	var lying: float = rig.head_position().y
	check(rig.anim_state == CharacterRig.ANIM_DEAD and not rig.anim.is_playing(), "death freezes the clip")
	check(lying < standing * 0.5, "the body falls when killed (head %.2f -> %.2f m)" % [standing, lying])


## The rifle (Brian, Dec 15: one fixed M16, cel-shaded, grey): the code-built rigid model, not the
## Meshy one; a real rifle's length, barrel to -Z, its muzzle at the barrel's tip; every surface a
## flat grey with no texture, cel-shaded on the seen and avatar layers; the default skin keeps it grey.
func _check_rifle(rig: CharacterRig) -> void:
	var body := rig.weapon.get_node_or_null(CharacterRig.BODY_NODE) as MeshInstance3D
	check(not CharacterRig.uses_meshy_weapon(WEAPON) and body != null, "WARDEN-7 holds the code-built M16")
	if body == null:
		return
	var box: AABB = _rifle_box(rig, rig.weapon.global_transform.affine_inverse())
	check(box.size.z > RIFLE_MIN_M and box.size.z < RIFLE_MAX_M and box.size.x < box.size.z,
		"the rifle is %.2f m long, along Z" % box.size.z)
	var muzzle: Vector3 = _in_weapon(rig, rig.muzzle)
	check(absf(muzzle.z - box.position.z) < MUZZLE_TIP_TOLERANCE_M and muzzle.y > box.position.y and muzzle.y < box.end.y,
		"the muzzle is at the barrel's tip, which points -Z (%.2f vs %.2f m)" % [muzzle.z, box.position.z])
	check(rig.flash != null and _in_weapon(rig, rig.flash).is_equal_approx(muzzle) and _player.gun.tracer_origin == rig.muzzle,
		"the flash and the tracer start at the barrel")
	var toon_ok: bool = body.layers == SEEN_LAYER | AVATAR_LAYER
	var grey_ok: bool = true
	for mi: MeshInstance3D in _rifle_meshes(rig):
		for i: int in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(i) as BaseMaterial3D
			if ToonStyle.enabled() and not (ToonStyle.is_toon(mat) and mat.next_pass == ToonStyle.model_outline()):
				toon_ok = false
			if mat.albedo_texture != null or mat.albedo_color.s > GREY_MAX_SATURATION:
				grey_ok = false
	check(toon_ok, "the rifle is cel-shaded with the outline on the seen and avatar layers")
	check(grey_ok, "every rifle surface is a flat grey with no texture")
	var skin: Dictionary = ShopRules.skins(ShopRules.weapon_of(ID))[0] as Dictionary
	rig.wear_look({"skin": skin})
	await get_tree().process_frame
	var shown := body.get_active_material(0) as BaseMaterial3D
	check(Color.html(String(skin["primary"])).s <= GREY_MAX_SATURATION and shown != null and shown.albedo_color.s <= GREY_MAX_SATURATION,
		"the default skin (%s) keeps it grey" % skin["primary"])
	rig.wear_look({})


## The rifle's drawn meshes (body and magazine; the muzzle flash is off at rest).
func _rifle_meshes(rig: CharacterRig) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for node: Node in [rig.weapon.get_node(CharacterRig.BODY_NODE)] + rig.weapon.get_node(CharacterRig.BODY_NODE).find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi != null and mi.visible and mi != rig.flash:
			out.append(mi)
	return out


## The rifle's box in the space `to_space` maps the world into.
func _rifle_box(rig: CharacterRig, to_space: Transform3D) -> AABB:
	var box := AABB()
	var first: bool = true
	for mi: MeshInstance3D in _rifle_meshes(rig):
		var part: AABB = (to_space * mi.global_transform) * mi.get_aabb()
		box = part if first else box.merge(part)
		first = false
	return box


func _in_weapon(rig: CharacterRig, node: Node3D) -> Vector3:
	return rig.weapon.global_transform.affine_inverse() * node.global_position


## The barrel points the way he faces (the rifle at rest, settled after the shot and the reload).
func _check_barrel(rig: CharacterRig) -> void:
	var barrel: Vector3 = (rig.muzzle.global_position - (rig.weapon.find_child("GripR", true, false) as Node3D).global_position)
	barrel.y = 0.0
	var facing: Vector3 = -rig.global_basis.z
	facing.y = 0.0
	var off: float = rad_to_deg(barrel.angle_to(facing))
	var along: float = rad_to_deg((-rig.weapon.global_basis.z).angle_to(-rig.global_basis.z))
	check(off < BARREL_TOLERANCE_DEG and along < BARREL_TOLERANCE_DEG,
		"the barrel points the way he faces (%.1f deg off, rifle axis %.1f deg)" % [off, along])


## Idle, walk and run: no torso vertex (skinned on the CPU from the posed bones) inside the rifle.
func _check_no_clipping(rig: CharacterRig) -> void:
	rig.pose.keep_bones = true
	var start: Vector3 = _player.global_position
	var forward: Vector3 = -rig.global_basis.z.normalized()
	for gait: Array in [["idle", 0.0], ["walk", WALK_MPS], ["run", RUN_MPS]]:
		var worst: int = 0
		var worst_arms: int = 0
		for i: int in POSE_FRAMES:
			await get_tree().process_frame
			_player.global_position += forward * float(gait[1]) * get_process_delta_time()
			if i % POSE_SAMPLE_EVERY == POSE_SAMPLE_EVERY - 1:
				worst = maxi(worst, _torso_in_rifle(rig))
				worst_arms = maxi(worst_arms, _arms_in_stock(rig))
		check(worst <= TORSO_HITS_MAX, "%s: the rifle stays clear of his torso (%d vertices inside, %s)" % [gait[0], worst, rig.anim_state])
		check(worst_arms >= 0 and worst_arms <= ARM_HITS_MAX, "%s: the stock stays clear of his arms (%d vertices inside)" % [gait[0], worst_arms])
	rig.pose.keep_bones = false
	_player.global_position = start
	await get_tree().process_frame


## How many torso vertices are inside the rifle's box now (rig space).
func _torso_in_rifle(rig: CharacterRig) -> int:
	var to_rig: Transform3D = rig.global_transform.affine_inverse()
	return _skin_in_box(rig, TORSO_BONES, _rifle_box(rig, to_rig).grow(-RIFLE_CONTACT_M))


## How many arm vertices (upper arms and forearms; the hands hold the grips) are inside the stock's
## box now (rig space): the part of the rifle more than STOCK_FROM_GRIP_M behind the pistol grip.
func _arms_in_stock(rig: CharacterRig, bones: PackedStringArray = ARM_BONES) -> int:
	var to_rig: Transform3D = rig.global_transform.affine_inverse()
	var body := rig.weapon.get_node(CharacterRig.BODY_NODE) as MeshInstance3D
	var to_weapon: Transform3D = rig.weapon.global_transform.affine_inverse() * body.global_transform
	var grip_z: float = _in_weapon(rig, rig.weapon.find_child("GripR", true, false) as Node3D).z
	var box := AABB()
	var first: bool = true
	for surface: int in body.mesh.get_surface_count():
		for v: Vector3 in body.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX] as PackedVector3Array:
			if (to_weapon * v).z < grip_z + STOCK_FROM_GRIP_M:
				continue
			var at: Vector3 = to_rig * body.global_transform * v
			box = AABB(at, Vector3.ZERO) if first else box.expand(at)
			first = false
	return _skin_in_box(rig, bones, box.grow(-RIFLE_CONTACT_M))


## How many vertices skinned mostly to `bone_names` are inside `box` (rig space) now, with the mesh
## posed on the CPU from the posed bones; -1 if the pose isn't kept.
func _skin_in_box(rig: CharacterRig, bone_names: PackedStringArray, box: AABB) -> int:
	var sk: Skeleton3D = rig.skeleton
	if rig.pose.posed_bones.size() != sk.get_bone_count():
		return -1
	var to_rig: Transform3D = rig.global_transform.affine_inverse()
	var wanted: Dictionary = {}
	for name_: String in bone_names:
		wanted[sk.find_bone(name_)] = true
	var hits: int = 0
	var skel_to_rig: Transform3D = to_rig * sk.global_transform
	for node: Node in rig.model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.skin == null:
			continue
		var binds: Array[Transform3D] = []
		var bind_bone: PackedInt32Array = []
		for b: int in mi.skin.get_bind_count():
			var bone: int = mi.skin.get_bind_bone(b)
			if bone < 0:
				bone = sk.find_bone(mi.skin.get_bind_name(b))
			bind_bone.append(bone)
			binds.append(rig.pose.posed_bones[bone] * mi.skin.get_bind_pose(b))
		for surface: int in mi.mesh.get_surface_count():
			var arrays: Array = mi.mesh.surface_get_arrays(surface)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
			var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
			var per: int = bones.size() / verts.size()
			for v: int in verts.size():
				var top: int = 0
				for k: int in per:
					if weights[v * per + k] > weights[v * per + top]:
						top = k
				if not wanted.has(bind_bone[bones[v * per + top]]):
					continue
				var at := Vector3.ZERO
				for k: int in per:
					var w: float = weights[v * per + k]
					if w > 0.0:
						at += (binds[bones[v * per + k]] * verts[v]) * w
				if box.has_point(skel_to_rig * at):
					hits += 1
	return hits


## use_skinned false: the rigid, code-animated model is back.
func _check_fallback() -> void:
	var entry: Dictionary = Data.section(MODELS, "characters." + ID)
	var was: bool = bool(entry["use_skinned"])
	entry["use_skinned"] = false
	_player = _spawn()
	await wait_physics_frames(SETTLE_FRAMES)
	var rig: CharacterRig = (_player.get_node("Pivot/Avatar") as PlayerAvatar).rig
	check(rig != null and not rig.skinned and rig.skeleton == null and rig.parts.has("Head") and rig.spinner != null,
		"use_skinned false brings back the rigid model, lidar puck and all")
	_player.queue_free()
	await get_tree().process_frame
	entry["use_skinned"] = was
	var gun_entry: Dictionary = Data.section(MODELS, "weapons." + WEAPON)
	var gun_was: bool = bool(gun_entry["use_meshy"])
	gun_entry["use_meshy"] = true
	_player = _spawn()
	await wait_physics_frames(SETTLE_FRAMES)
	rig = (_player.get_node("Pivot/Avatar") as PlayerAvatar).rig
	check(rig != null and CharacterRig.uses_meshy_weapon(WEAPON) and not rig.weapon.get_node(CharacterRig.BODY_NODE) is MeshInstance3D and rig.muzzle != null,
		"use_meshy true still brings back the Meshy rifle")
	_player.queue_free()
	await get_tree().process_frame
	gun_entry["use_meshy"] = gun_was


func _spawn() -> Player:
	var player := PLAYER_SCENE.instantiate() as Player
	player.character_id = ID
	player.name = "Player"
	add_child(player)
	return player
