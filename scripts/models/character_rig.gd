class_name CharacterRig
extends Node3D
## A playable character's model, holding its weapon (and Ines's handheld scanner), posed and
## animated in code as seen from the top-down camera. Models come from tools/build_models.sh
## (assets/models/): rigid parts (Hips > Torso > Head, ArmUpper > ArmLower with a Grip marker,
## LegUpper > LegLower), every limb hanging along -Y from its joint.
##
## The weapon sits on a mount at the gun line (the player's Gun node), so its Muzzle marker is
## exactly where shots start; the arms reach its grips with two-bone IK every frame, so they follow
## the recoil and the reload. Animations: idle breathing, a walk from how fast the rig moves (also on
## the stairs, when RunScene moves the player), fire (kick, muzzle flash, the shotgun's pump),
## reload (the weapon tips, the magazine drops out and a new one goes in, the left hand on it),
## equip (the weapon comes up), a pulse flourish (the lidar puck or the handheld scanner's head
## spins, the scanner is raised) and death (the body falls). Gameplay never reads the rig.
## Outfits and weapon skins (agent/cosmetics-buffs): set_material_variant() swaps materials by name.
## Cel look (data/fx.json toon): every material it draws with goes through ToonStyle.toonify().
##
## Skinned mode (agent/meshy-warden; characters.<id>.use_skinned with a characters.<id>.skinned
## section): the model is a rigged, skinned mesh (WARDEN-7's Meshy model) instead of rigid parts.
## Its AnimationPlayer plays the baked idle, walk and run clips (picked and sped up from how fast the
## rig moves, played backwards when it backs off); a SkinnedPose modifier on its skeleton then turns
## the torso into the rifle stance and reaches both arms to the weapon's grips with two-bone IK, so
## fire, reload and equip (the weapon's own moves on the Kick node) carry the hands as before. The
## model has no fire, reload, equip, pulse or death clips: those stay code-driven (the weapon moves,
## the arms follow; the body topples on death). use_skinned false brings back the rigid model.
## Extra clips (data/models.json skinned_extras; docs/meshy-prompts/): when the model has them, the
## rig strafes, walks backwards and takes the stairs with their own clips, plays a hit flinch and the
## ability clips once (play_action), and plays its death clip instead of the topple. A missing clip
## falls back to what played before, so WARDEN-7's three-clip model is unchanged.
## Tuning: data/models.json.

const DATA_FILE: String = "models"
const LEFT_WEAPON: String = "weapon"
const LEFT_SCANNER: String = "scanner"
const LEFT_FREE: String = "free"
## The name the model's own clip library gets on a locomotion tree (an ability one-shot plays from it).
const OWN_LIBRARY: String = "own"
const SIDES: PackedStringArray = ["L", "R"]
const PART_PATHS: Dictionary = {
	"Hips": "Hips",
	"Torso": "Hips/Torso",
	"Head": "Hips/Torso/Head",
	"ArmUpperL": "Hips/Torso/ArmUpperL",
	"ArmLowerL": "Hips/Torso/ArmUpperL/ArmLowerL",
	"GripL": "Hips/Torso/ArmUpperL/ArmLowerL/GripL",
	"ArmUpperR": "Hips/Torso/ArmUpperR",
	"ArmLowerR": "Hips/Torso/ArmUpperR/ArmLowerR",
	"GripR": "Hips/Torso/ArmUpperR/ArmLowerR/GripR",
	"LegUpperL": "Hips/LegUpperL",
	"LegLowerL": "Hips/LegUpperL/LegLowerL",
	"LegUpperR": "Hips/LegUpperR",
	"LegLowerR": "Hips/LegUpperR/LegLowerR",
}
## The IK never stretches an arm fully straight (a straight arm flips its elbow).
const MAX_REACH_FRAC: float = 0.995
const MIN_DISTANCE_M: float = 0.01
## Reload timeline, as fractions of the reload: the weapon tips over [TIP_IN, TIP_OUT]; the old
## magazine falls over [MAG_OUT_START, MAG_OUT_END], is gone until MAG_IN_START and slides home by MAG_IN_END.
const RELOAD_TIP_IN: float = 0.2
const RELOAD_TIP_OUT: float = 0.8
const RELOAD_MAG_OUT_START: float = 0.2
const RELOAD_MAG_OUT_END: float = 0.4
const RELOAD_MAG_IN_START: float = 0.55
const RELOAD_MAG_IN_END: float = 0.8
## Fields of a data/shop.json outfit or skin entry.
const LOOK_PRIMARY: String = "primary"
const LOOK_ACCENT: String = "accent"
const LOOK_METALLIC: String = "metallic"
const LOOK_ROUGHNESS: String = "roughness"
const LOOK_EMISSION: String = "emission"
const FLASH_SCALE_MIN: float = 0.8
const FLASH_SCALE_MAX: float = 1.25
## Skinned mode: the animation states, and the keys of skinned.anims naming their clips.
const ANIM_IDLE: String = "idle"
const ANIM_WALK: String = "walk"
const ANIM_RUN: String = "run"
const ANIM_DEAD: String = "dead"
const ANIM_HIT: String = "hit"
const ANIM_DEATH: String = "death"
const ANIM_STRAFE_LEFT: String = "strafe_left"
const ANIM_STRAFE_RIGHT: String = "strafe_right"
const ANIM_WALK_BACK: String = "walk_back"
const ANIM_STAIRS_DOWN: String = "stairs_down"
## The ability one-shots are "ability_" + Abilities.kind.
const ANIM_ABILITY_PREFIX: String = "ability_"
const EXTRAS_KEY: String = "skinned_extras."
const SKINNED_KEY: String = "skinned"
const BODY_NODE: String = "Body"
## Meshy weapons (weapons.<id>.use_meshy, weapons.<id>.meshy): marker node -> its data key, and the
## parts taken from the rigid model -> the marker they sit on.
const MESHY_KEY: String = "meshy"
## Butt (butt_m) is optional: where it is given, a skinned character shoulders the weapon there.
const MESHY_MARKERS: Dictionary = {"Muzzle": "muzzle_m", "GripR": "grip_r_m", "GripL": "grip_l_m", "MagAt": "mag_m", "Butt": "butt_m"}
const MESHY_BORROWED: Dictionary = {"Flash": "Muzzle", "Mag": "MagAt"}

var character_id: String = ""
var weapon_id: String = ""
var left_hand: String = LEFT_WEAPON
## The model, the weapon model and its markers, and the scanner device (null if none).
var model: Node3D
var weapon: Node3D
var muzzle: Node3D
var flash: Node3D
var mag: Node3D
var pump: Node3D
var scanner: Node3D
var spinner: Node3D
## Rig-space mount point: the gun line (the player's Gun position on its aim pivot).
var mount: Node3D
## How far above the gun line the weapon is held (a taller character holds it higher; the muzzle
## stays over the gun line, so from the camera the tracer still leaves the barrel).
var mount_raise: float = 0.0
## Whether the weapon rides his shoulder (shoulder_weapon) rather than sitting on the gun line.
var shouldered: bool = false
var _stock_from_shoulder: Vector3 = Vector3.ZERO
var _butt_at: Vector3 = Vector3.ZERO
## Between mount and weapon: every weapon animation moves this node.
var kick: Node3D
var dead: bool = false
## Silhouette mode (character select, locked): every mesh drawn in one flat colour.
var silhouette: bool = false
## On a display stand (the hub preview turns it about a point off its feet): moving never walks it.
var on_stand: bool = false
## Skinned mode: a clip the idle state plays instead of the idle clip, when the model has it (the
## title stage's Title_Idle; docs/title-scene.md). Empty or missing: the idle clip, as before.
var stand_clip: String = ""
## How much the rig is walking (0 still .. 1 full stride), smoothed; tests and the preview read it.
var walk_amount: float = 0.0

var parts: Dictionary = {}
var _rest: Dictionary = {}
var _upper_len: Dictionary = {}
var _lower_len: Dictionary = {}
var _pole: Vector3 = Vector3(0.6, -1.0, 0.4)
var _twist: float = 0.0
var _scanner_hold: Vector3 = Vector3.ZERO
var _scanner_grip: Vector3 = Vector3.ZERO
var _mag_rest: Vector3 = Vector3.ZERO
var _mag_hidden_at_rest: bool = false
var _pump_rest: Vector3 = Vector3.ZERO
var _model_rest_y: float = 0.0

var _kick_left: float = 0.0
## The weapon's weight (WeaponWeight, from weapons.<id>.weight; null for a weightless one) and what it
## was last fed from.
var weight: WeaponWeight
var _weight_id: String = ""
var _weight_pos: Vector3 = Vector3.ZERO
var _weight_yaw: float = 0.0
var _weight_fed: bool = false
## Seconds left of the trigger squeeze a shot makes (skinned.fingers.trigger_s long).
var _trigger_left: float = 0.0
var _trigger_s: float = 0.0
var _pump_left: float = 0.0
var _flash_left: float = 0.0
var _reload_left: float = 0.0
var _reload_total: float = 0.0
var _equip_left: float = 0.0
var _pulse_left: float = 0.0
var _death_t: float = 0.0
var _walk_phase: float = 0.0
var _time: float = 0.0
var _last_position: Vector3 = Vector3.ZERO
var _has_last_position: bool = false
var _variant_materials: Dictionary = {}
var _silhouette_material: StandardMaterial3D

## Skinned mode (null / false otherwise): the skeleton, its clips and the upper-body modifier.
var skinned: bool = false
var skeleton: Skeleton3D
var anim: AnimationPlayer
var pose: SkinnedPose
## The animation state playing now (ANIM_*); empty for a rigid model.
var anim_state: String = ""
## Smoothed ground speed (m/s) and its part along the facing (negative: backing off).
var move_speed: float = 0.0
var _forward_speed: float = 0.0
## Smoothed sideways part of the ground speed (m/s; positive: to the rig's right).
var _side_speed: float = 0.0
## Set by PlayerAvatar while RunScene walks the player down the stairs (stairs_down clip).
var descending: bool = false
## The one-shot playing now (play_action) and how long it has left; empty when none.
var action_state: String = ""
var _action_left: float = 0.0
## True when the death clip plays instead of the code topple.
var death_clip: bool = false
## Skinned mode with a locomotion section (WARDEN-7's Mixamo clips): the tree that plays them; null
## otherwise (the AnimationPlayer plays the model's own clips).
var locomotion: LocomotionTree
## The ground speed this frame, unsmoothed (m/s).
var raw_speed: float = 0.0


## Builds the rig for `id` (a key of data/models.json characters) holding weapon `weapon`, with the
## gun line at `mount_position` (rig space). Safe to call again to rebuild.
func build(id: String, weapon: String, mount_position: Vector3) -> void:
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	# The old weapon went with the old mount.
	self.weapon = null
	character_id = id
	var key: String = "characters." + id + "."
	left_hand = Data.text(DATA_FILE, key + "left_hand")
	_twist = deg_to_rad(Data.num(DATA_FILE, key + "torso_twist_deg"))
	_pole = _vec(Data.floats(DATA_FILE, key + "elbow_pole")).normalized()
	parts.clear()
	_rest.clear()
	skinned = uses_skinned(id)
	# The skinned model's own elbow pole, where it gives one (its arms are longer and bulkier).
	if skinned and Data.has_value(DATA_FILE, _skin_key("elbow_pole")):
		_pole = _vec(Data.floats(DATA_FILE, _skin_key("elbow_pole"))).normalized()
	if skinned:
		_build_skinned()
	else:
		_build_rigid(key)
	mount = Node3D.new()
	mount.name = "Mount"
	# A skinned model holds its weapon in its own stance (its arms and shoulders differ).
	mount_raise = Data.num(DATA_FILE, _skin_key("mount_raise_m") if skinned and Data.has_value(DATA_FILE, _skin_key("mount_raise_m")) else key + "mount_raise_m")
	mount.position = mount_position + Vector3.UP * mount_raise
	add_child(mount)
	kick = Node3D.new()
	kick.name = "Kick"
	mount.add_child(kick)
	set_weapon(weapon)
	scanner = null
	if left_hand == LEFT_SCANNER:
		scanner = (load(Data.text(DATA_FILE, key + "scanner_model")) as PackedScene).instantiate() as Node3D
		scanner.name = "Scanner"
		add_child(scanner)
		_scanner_hold = _vec(Data.floats(DATA_FILE, key + "scanner_hold_m"))
		var grip := scanner.find_child("GripR", true, false) as Node3D
		_scanner_grip = grip.position if grip != null else Vector3.ZERO
		scanner.position = _scanner_hold - _scanner_grip
	var spinner_path: String = Data.text(DATA_FILE, look_key() + "spinner")
	spinner = get_node_or_null(spinner_path) as Node3D if not spinner_path.is_empty() else null
	_has_last_position = false
	dead = false
	_death_t = 0.0
	_variant_materials.clear()
	if silhouette:
		set_silhouette(true)
	ToonStyle.toonify_meshes(meshes())
	_update_pose(0.0)


## Whether character `id` is drawn with its skinned model: its use_skinned switch is on and the
## model file is there (else the rigid model, the fallback).
static func uses_skinned(id: String) -> bool:
	var key: String = "characters." + id + "."
	if not Data.has_value(DATA_FILE, key + "use_skinned") or not Data.flag(DATA_FILE, key + "use_skinned"):
		return false
	return ResourceLoader.exists(Data.text(DATA_FILE, key + SKINNED_KEY + ".model"))


## Where this character's look keys (spinner, outfit_primary, outfit_accent, outfit_tint_mix) are:
## the skinned section when the skinned model is in use, else the character itself.
func look_key() -> String:
	var key: String = "characters." + character_id + "."
	return key + SKINNED_KEY + "." if skinned else key


func _skin_key(name_: String) -> String:
	return "characters." + character_id + "." + SKINNED_KEY + "." + name_


func _build_rigid(key: String) -> void:
	model = (load(Data.text(DATA_FILE, key + "model")) as PackedScene).instantiate() as Node3D
	model.name = "Model"
	add_child(model)
	_model_rest_y = model.position.y
	for part: String in PART_PATHS:
		var node := model.get_node_or_null(PART_PATHS[part]) as Node3D
		if node == null:
			push_error("CharacterRig: %s has no %s" % [character_id, PART_PATHS[part]])
			continue
		parts[part] = node
		_rest[part] = node.transform
	for side: String in SIDES:
		_upper_len[side] = (parts["ArmLower" + side] as Node3D).position.length()
		_lower_len[side] = (parts["Grip" + side] as Node3D).position.length()


## The skinned model: a Model node in rig space (facing -Z, feet at its origin; it tips over on
## death) holding the imported scene, turned and scaled to stand height_m tall facing screen up.
func _build_skinned() -> void:
	locomotion = null
	model = Node3D.new()
	model.name = "Model"
	add_child(model)
	_model_rest_y = 0.0
	var body := (load(Data.text(DATA_FILE, _skin_key("model"))) as PackedScene).instantiate() as Node3D
	body.name = BODY_NODE
	model.add_child(body)
	for node: Node in body.find_children("*", "Skeleton3D", true, false):
		skeleton = node as Skeleton3D
		break
	for node: Node in body.find_children("*", "AnimationPlayer", true, false):
		anim = node as AnimationPlayer
		break
	var height: float = 0.0
	for node: Node in body.find_children("*", "MeshInstance3D", true, false):
		height = maxf(height, (node as MeshInstance3D).get_aabb().end.y)
	var scale_: float = Data.num(DATA_FILE, _skin_key("height_m")) / height if height > 0.0 else 1.0
	body.basis = Basis(Vector3.UP, deg_to_rad(Data.num(DATA_FILE, _skin_key("yaw_deg")))).scaled(Vector3.ONE * scale_)
	var own: Dictionary = own_materials()
	for name_: String in Data.texts(DATA_FILE, _skin_key("outfit_primary")):
		var mat := own.get(name_, null) as BaseMaterial3D
		if mat != null:
			mat.metallic = Data.num(DATA_FILE, _skin_key("metallic"))
			mat.roughness = Data.num(DATA_FILE, _skin_key("roughness"))
	if skeleton == null or anim == null:
		push_error("CharacterRig: %s's skinned model needs a Skeleton3D and an AnimationPlayer" % character_id)
		return
	for state: String in [ANIM_IDLE, ANIM_WALK, ANIM_RUN]:
		var clip: String = Data.text(DATA_FILE, _skin_key("anims." + state))
		if not anim.has_animation(clip):
			push_error("CharacterRig: %s's skinned model has no clip %s for %s" % [character_id, clip, state])
			continue
		anim.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	var loops: PackedStringArray = Data.texts(DATA_FILE, EXTRAS_KEY + "loop")
	for state: String in Data.section(DATA_FILE, EXTRAS_KEY + "clips").keys():
		if has_clip(state):
			anim.get_animation(clip_for(state)).loop_mode = Animation.LOOP_LINEAR if state in loops else Animation.LOOP_NONE
	pose = SkinnedPose.new()
	pose.name = "UpperBody"
	pose.twist = deg_to_rad(Data.num(DATA_FILE, _skin_key("torso_twist_deg")))
	pose.pole = _pole
	if Data.has_value(DATA_FILE, _skin_key("elbow_pole_l")):
		pose.pole_l = _vec(Data.floats(DATA_FILE, _skin_key("elbow_pole_l"))).normalized()
	pose.palm_m = Data.num(DATA_FILE, _skin_key("palm_m"))
	pose.shoulder_reach_m = Data.num(DATA_FILE, _skin_key("shoulder_reach_m"))
	pose.grip_radius_m = Data.num(DATA_FILE, _skin_key("grip_radius_m"))
	pose.palm_roll_deg = Data.num(DATA_FILE, _skin_key("palm_roll_deg"))
	pose.setup(self, skeleton, Data.section(DATA_FILE, _skin_key("bones")))
	if Data.has_value(DATA_FILE, _skin_key("fingers")):
		pose.trigger_deg = Array(Data.floats(DATA_FILE, _skin_key("fingers.trigger_deg")))
		_trigger_s = Data.num(DATA_FILE, _skin_key("fingers.trigger_s"))
		var curls: Dictionary = {}
		for side: String in SIDES:
			curls[side] = Data.section(DATA_FILE, _skin_key("fingers." + side))
		pose.setup_fingers(skeleton, curls)
	skeleton.add_child(pose)
	if Data.has_value(DATA_FILE, _skin_key("locomotion")):
		var tree := LocomotionTree.new()
		if tree.setup(self, body, skeleton):
			locomotion = tree
			# The model's own clips (an ability one-shot such as Ines's beacon drop) stay playable on the tree.
			if anim.has_animation_library(&""):
				tree.add_animation_library(OWN_LIBRARY, anim.get_animation_library(&""))
			# Its LowerBody runs before SkinnedPose, and the model's own player stays out of the way.
			skeleton.move_child(tree.lower, pose.get_index())
			anim.stop()
			anim.active = false
		else:
			tree.queue_free()
	anim_state = ""
	move_speed = 0.0
	_forward_speed = 0.0
	_side_speed = 0.0
	action_state = ""
	_action_left = 0.0
	death_clip = false
	_play(ANIM_IDLE, 0.0)


## Skinned mode: the clip name for `state`: the character's own skinned.anims.<state>, else the
## shared skinned_extras.clips.<state>; empty when neither names one.
func clip_for(state: String) -> String:
	if Data.has_value(DATA_FILE, _skin_key("anims." + state)):
		return Data.text(DATA_FILE, _skin_key("anims." + state))
	if Data.has_value(DATA_FILE, EXTRAS_KEY + "clips." + state):
		return Data.text(DATA_FILE, EXTRAS_KEY + "clips." + state)
	return ""


## Skinned mode: whether the model has a clip for `state`.
func has_clip(state: String) -> bool:
	var clip: String = clip_for(state)
	return anim != null and not clip.is_empty() and anim.has_animation(clip)


## Skinned mode: plays the one-shot clip for `state` (hit, ability_<kind>) once, over the walk; the
## walk comes back when it ends. False (and nothing plays) when the model has no such clip, the rig
## is dead or an ability clip is playing and this is a hit.
func play_action(state: String) -> bool:
	if locomotion != null:
		if state == ANIM_HIT:
			return not dead and locomotion.play_hit()
		return _play_own_action(state)
	if not skinned or dead or not has_clip(state):
		return false
	if state == ANIM_HIT and not action_state.is_empty() and action_state != ANIM_HIT:
		return false
	var blend: float = Data.num(DATA_FILE, EXTRAS_KEY + ("hit_blend_s" if state == ANIM_HIT else "action_blend_s"))
	anim.speed_scale = 1.0
	anim.play(clip_for(state), blend)
	anim.seek(0.0, true)
	anim_state = state
	action_state = state
	_action_left = anim.get_animation(clip_for(state)).length
	return true


## Skinned mode with a locomotion tree: plays the model's own clip for an ability `state` once over the
## tree (the clip is on the tree as OWN_LIBRARY/<clip>). False when there is none or the rig is dead.
func _play_own_action(state: String) -> bool:
	if dead or not has_clip(state):
		return false
	if not action_state.is_empty() and action_state != ANIM_HIT and action_state != state:
		return false
	var clip: String = clip_for(state)
	if not locomotion.play_clip(StringName(OWN_LIBRARY + "/" + clip)):
		return false
	action_state = state
	_action_left = anim.get_animation(clip).length
	return true


## Skinned mode: true while a one-shot plays that moves the arms itself (skinned_extras.arms_free):
## SkinnedPose then leaves the torso and arms to the clip.
func arms_free() -> bool:
	return not action_state.is_empty() and action_state in Data.texts(DATA_FILE, EXTRAS_KEY + "arms_free")


## The mixer that plays this rig's clips: the locomotion tree when the model has one, else the
## model's own AnimationPlayer (null in rigid mode). EmotePlayer adds its clips here.
func clip_mixer() -> AnimationMixer:
	if locomotion != null:
		return locomotion
	return anim


## Skinned mode: plays `clip` (any clip on clip_mixer(), e.g. an emote EmotePlayer added) as the
## one-shot `state` for `seconds` (INF: until stop_action()), blending in over `blend` seconds. False
## (and nothing plays) when the rig is dead or the model has no such clip.
func play_clip(state: String, clip: StringName, seconds: float, blend: float) -> bool:
	if locomotion != null:
		if dead or not locomotion.play_clip(clip):
			return false
		action_state = state
		_action_left = seconds
		return true
	if not skinned or dead or anim == null or not anim.has_animation(clip):
		return false
	anim.speed_scale = 1.0
	anim.play(clip, blend)
	anim.seek(0.0, true)
	anim_state = state
	action_state = state
	_action_left = seconds
	return true


## Skinned mode: ends the one-shot playing now; the walk comes back on the next frame.
func stop_action() -> void:
	if locomotion != null:
		locomotion.stop_clip()
	action_state = ""
	_action_left = 0.0
	anim_state = ""


## Skinned mode: plays the clip for `state` (ANIM_*), blending over `blend` seconds.
func _play(state: String, blend: float) -> void:
	anim_state = state
	if anim == null or locomotion != null:
		return
	var clip: String = clip_for(state)
	if state == ANIM_IDLE and not stand_clip.is_empty() and anim.has_animation(stand_clip):
		clip = stand_clip
	if anim.has_animation(clip):
		anim.play(clip, blend)


## Skinned mode: idle, walk or run from the smoothed speed, the walk and run sped up to the ground
## speed (backwards when backing off); the strafe, walk-back and stairs clips where the model has
## them; a one-shot (play_action) until it ends. On death: the death clip once, or frozen where it is.
func _animate(delta: float) -> void:
	if locomotion != null:
		if dead and anim_state != ANIM_DEAD:
			anim_state = ANIM_DEAD
			locomotion.play_death()
		if not action_state.is_empty() and not dead:
			_action_left -= delta
			if _action_left <= 0.0:
				stop_action()
		locomotion.drive(delta)
		if not dead:
			anim_state = action_state if not action_state.is_empty() else locomotion.gait
		return
	if anim == null:
		return
	if dead:
		if anim_state != ANIM_DEAD:
			anim_state = ANIM_DEAD
			action_state = ""
			if death_clip:
				anim.speed_scale = 1.0
				anim.play(clip_for(ANIM_DEATH), Data.num(DATA_FILE, EXTRAS_KEY + "action_blend_s"))
				anim.seek(0.0, true)
			else:
				anim.pause()
		return
	if not action_state.is_empty():
		_action_left -= delta
		if _action_left > 0.0:
			return
		action_state = ""
		anim_state = ""
	var state: String = _locomotion_state()
	if state != anim_state:
		_play(state, Data.num(DATA_FILE, _skin_key("blend_s")))
	var rate: float = 1.0
	if state == ANIM_RUN or state == ANIM_WALK:
		rate = clampf(move_speed / Data.num(DATA_FILE, _skin_key(state + "_clip_mps")),
			Data.num(DATA_FILE, _skin_key("anim_rate_min")), Data.num(DATA_FILE, _skin_key("anim_rate_max")))
		if _forward_speed < -Data.num(DATA_FILE, _skin_key("walk_above_mps")):
			rate = -rate
	elif state != ANIM_IDLE:
		rate = clampf(move_speed / Data.num(DATA_FILE, _skin_key("walk_clip_mps")),
			Data.num(DATA_FILE, _skin_key("anim_rate_min")), Data.num(DATA_FILE, _skin_key("anim_rate_max")))
	anim.speed_scale = rate


## Skinned mode: which locomotion clip fits how the rig moves now (ANIM_*), falling back to idle,
## walk or run where the model lacks the stairs, walk-back or strafe clip.
func _locomotion_state() -> String:
	if descending and has_clip(ANIM_STAIRS_DOWN):
		return ANIM_STAIRS_DOWN
	if move_speed < Data.num(DATA_FILE, _skin_key("walk_above_mps")):
		return ANIM_IDLE
	if _forward_speed < -Data.num(DATA_FILE, EXTRAS_KEY + "back_ratio") * move_speed and has_clip(ANIM_WALK_BACK):
		return ANIM_WALK_BACK
	if absf(_side_speed) > Data.num(DATA_FILE, EXTRAS_KEY + "side_ratio") * move_speed:
		var side: String = ANIM_STRAFE_RIGHT if _side_speed > 0.0 else ANIM_STRAFE_LEFT
		if has_clip(side):
			return side
	if move_speed >= Data.num(DATA_FILE, _skin_key("run_above_mps")):
		return ANIM_RUN
	return ANIM_WALK


## Skinned mode: the body tips over backwards about its feet, lifted so its back lies on the floor.
## With a death clip the clip does the fall and only the weapon drops.
func _pose_death_skinned(delta: float) -> void:
	_death_t = minf(_death_t + delta / Data.num(DATA_FILE, "death_s"), 1.0)
	var t: float = _death_t * _death_t
	if not death_clip:
		model.rotation.x = deg_to_rad(Data.num(DATA_FILE, _skin_key("death_fall_deg"))) * t
		model.position.y = Data.num(DATA_FILE, _skin_key("death_lift_m")) * t
	var d: String = "death_pose."
	var drop: Vector3 = _vec(Data.floats(DATA_FILE, d + "weapon_drop_m"))
	kick.position = Vector3(drop.x, drop.y - mount.position.y, drop.z) * t
	var turn: Vector3 = _vec(Data.floats(DATA_FILE, d + "weapon_turn_deg"))
	kick.rotation = Vector3(deg_to_rad(turn.x), deg_to_rad(turn.y), deg_to_rad(turn.z)) * t


## Where the head is now (global): the Head part, or the skinned model's head bone.
func head_position() -> Vector3:
	if skinned:
		return pose.head_position() if pose != null else global_position
	return (parts["Head"] as Node3D).global_position


## Swaps the held weapon's model (a key of data/models.json weapons) and plays the equip.
func set_weapon(id: String) -> void:
	weapon_id = id
	if weapon != null:
		kick.remove_child(weapon)
		weapon.queue_free()
	var key: String = "weapons." + id + "."
	weapon = _build_meshy_weapon(id) if uses_meshy_weapon(id) else (load(Data.text(DATA_FILE, key + "model")) as PackedScene).instantiate() as Node3D
	weapon.name = "Weapon"
	kick.add_child(weapon)
	muzzle = weapon.find_child("Muzzle", true, false) as Node3D
	flash = weapon.find_child("Flash", true, false) as Node3D
	mag = weapon.find_child("Mag", true, false) as Node3D
	pump = weapon.find_child("Pump", true, false) as Node3D
	var grip := weapon.find_child("GripR", true, false) as Node3D
	var butt := weapon.find_child("Butt", true, false) as Node3D
	_butt_at = _in_weapon_space(butt)
	shouldered = skinned and butt != null and Data.has_value(DATA_FILE, _skin_key("stock_from_shoulder_m"))
	if shouldered:
		_stock_from_shoulder = _vec(Data.floats(DATA_FILE, _skin_key("stock_from_shoulder_m")))
		shoulder_weapon(pose.shoulder_position() if pose != null else mount.position)
	else:
		# Muzzle on the gun line; the right-hand grip grip_forward_m in front of the mount.
		var muzzle_at: Vector3 = _in_weapon_space(muzzle)
		var grip_at: Vector3 = _in_weapon_space(grip)
		weapon.position = Vector3(-muzzle_at.x, -muzzle_at.y, -grip_forward() - grip_at.z)
	key = weapon_look_key()
	_mag_hidden_at_rest = Data.flag(DATA_FILE, key + "mag_hidden_at_rest") if Data.has_value(DATA_FILE, key + "mag_hidden_at_rest") else false
	if mag != null:
		_mag_rest = mag.position
		mag.visible = not _mag_hidden_at_rest
	if pump != null:
		_pump_rest = pump.position
	if flash != null:
		flash.visible = false
	_kick_left = 0.0
	_pump_left = 0.0
	_reload_left = 0.0
	if silhouette:
		set_silhouette(true)
	ToonStyle.toonify_meshes(meshes())
	play_equip()


## Shouldered weapon (skinned, the weapon has a Butt marker and the model gives
## stock_from_shoulder_m; docs/weapon-hold.md): puts the butt that far from his right shoulder joint
## (`shoulder`, rig space, as the clip and the torso twist left it this frame), the barrel straight
## ahead. SkinnedPose calls it every frame before it reaches the arms, so the rifle rides his shoulder
## through idle, walk, run and the title pose. The muzzle sits off the gun line by that much.
func shoulder_weapon(shoulder: Vector3) -> void:
	if not shouldered or weapon == null or mount == null:
		return
	weapon.position = shoulder + _stock_from_shoulder - mount.position - _butt_at


## How far in front of the mount the right hand's grip is held: the skinned model's own stance
## (skinned.grip_forward_m) if it has one, else the weapon's grip_forward_m.
func grip_forward() -> float:
	if skinned and Data.has_value(DATA_FILE, _skin_key("grip_forward_m")):
		return Data.num(DATA_FILE, _skin_key("grip_forward_m"))
	return Data.num(DATA_FILE, weapon_key("grip_forward_m"))


## Whether weapon `id` is drawn with its Meshy model: its use_meshy switch is on and the model file
## is there (else its own rigid model, the fallback).
static func uses_meshy_weapon(id: String) -> bool:
	var key: String = "weapons." + id + "."
	if not Data.has_value(DATA_FILE, key + "use_meshy") or not Data.flag(DATA_FILE, key + "use_meshy"):
		return false
	return ResourceLoader.exists(Data.text(DATA_FILE, key + MESHY_KEY + ".model"))


## Where the held weapon's look keys (skin_primary, skin_tint_mix, mag_hidden_at_rest) are: its
## meshy section when the Meshy model is in use, else the weapon itself.
func weapon_look_key() -> String:
	var key: String = "weapons." + weapon_id + "."
	return key + MESHY_KEY + "." if uses_meshy_weapon(weapon_id) else key


## The Meshy weapon: the imported mesh (Body), turned so its barrel points -Z and scaled to
## length_m, with Muzzle, GripR, GripL and Mag markers placed from data (weapon space, metres). The
## muzzle flash and the spare magazine the reload slides in come from the weapon's rigid model.
func _build_meshy_weapon(id: String) -> Node3D:
	var key: String = "weapons." + id + "." + MESHY_KEY + "."
	var root := Node3D.new()
	var body := (load(Data.text(DATA_FILE, key + "model")) as PackedScene).instantiate() as Node3D
	body.name = BODY_NODE
	root.add_child(body)
	var length: float = 0.0
	for node: Node in body.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		length = maxf(length, mi.get_aabb().size.x)
		# Its own copy of each material, renamed "<id>_<name>": a Meshy file's materials are all called
		# Material_0 like the character's, so a shop outfit (matched by name) would paint the gun too.
		var mesh := mi.mesh.duplicate() as Mesh
		for i: int in mesh.get_surface_count():
			var source := mesh.surface_get_material(i) as BaseMaterial3D
			if source == null:
				continue
			var mat := source.duplicate() as BaseMaterial3D
			mat.resource_name = id + "_" + source.resource_name
			mat.metallic = Data.num(DATA_FILE, key + "metallic")
			mat.roughness = Data.num(DATA_FILE, key + "roughness")
			mesh.surface_set_material(i, mat)
		mi.mesh = mesh
	var scale_: float = Data.num(DATA_FILE, key + "length_m") / length if length > 0.0 else 1.0
	body.basis = Basis(Vector3.UP, deg_to_rad(Data.num(DATA_FILE, key + "yaw_deg"))).scaled(Vector3.ONE * scale_)
	for marker: String in MESHY_MARKERS:
		if not Data.has_value(DATA_FILE, key + String(MESHY_MARKERS[marker])):
			continue
		var node := Node3D.new()
		node.name = marker
		node.position = _vec(Data.floats(DATA_FILE, key + String(MESHY_MARKERS[marker])))
		root.add_child(node)
	var rigid := (load(Data.text(DATA_FILE, "weapons." + id + ".model")) as PackedScene).instantiate() as Node3D
	for part: String in MESHY_BORROWED:
		var from := rigid.find_child(part, true, false) as Node3D
		if from == null:
			continue
		from.get_parent().remove_child(from)
		from.owner = null
		var at := root.get_node_or_null(String(MESHY_BORROWED[part])) as Node3D
		from.transform = at.transform if at != null else Transform3D.IDENTITY
		root.add_child(from)
	rigid.free()
	return root


## Where the muzzle is at rest (rig space): no kick, reload or equip.
func rest_muzzle_position() -> Vector3:
	if mount == null or weapon == null or muzzle == null:
		return Vector3.ZERO
	return mount.position + weapon.position + _in_weapon_space(muzzle)


## A marker's position in the weapon model's own space.
func _in_weapon_space(node: Node3D) -> Vector3:
	if node == null:
		return Vector3.ZERO
	var at: Vector3 = Vector3.ZERO
	var n: Node3D = node
	var t := Transform3D.IDENTITY
	while n != null and n != weapon:
		t = n.transform * t
		n = n.get_parent() as Node3D
	at = t.origin
	return at


func weapon_key(name_: String) -> String:
	return "weapons." + weapon_id + "." + name_


## A shot: the kick, the muzzle flash, and the shotgun's pump.
func play_fire() -> void:
	if dead:
		return
	_trigger_left = _trigger_s
	if weight != null:
		weight.fire()
	else:
		_kick_left = Data.num(DATA_FILE, weapon_key("kick_recover_s"))
	_flash_left = Data.num(DATA_FILE, weapon_key("flash_s"))
	if flash != null:
		flash.visible = not silhouette
		flash.rotation.z = randf() * TAU
		flash.scale = Vector3.ONE * randf_range(FLASH_SCALE_MIN, FLASH_SCALE_MAX)
	if pump != null and Data.has_value(DATA_FILE, weapon_key("pump_s")):
		_pump_left = Data.num(DATA_FILE, weapon_key("pump_s"))


func play_reload(seconds: float) -> void:
	if dead or seconds <= 0.0:
		return
	_reload_total = seconds
	_reload_left = seconds


func play_equip() -> void:
	_equip_left = Data.num(DATA_FILE, "equip_s")


## A pulse: the lidar spins up and the handheld scanner comes up.
func play_pulse() -> void:
	_pulse_left = Data.num(DATA_FILE, "spinner_pulse_s")


func play_death() -> void:
	if dead:
		return
	dead = true
	_death_t = 0.0
	_reload_left = 0.0
	death_clip = skinned and (locomotion != null or has_clip(ANIM_DEATH))
	if flash != null:
		flash.visible = false


## The dodge (skinned mode with a locomotion tree): its clip, over the dodge's `seconds` and a recovery.
func play_dodge(seconds: float) -> void:
	if locomotion != null:
		locomotion.play_dodge(seconds)


func is_reloading() -> bool:
	return _reload_left > 0.0


func is_equipping() -> bool:
	return _equip_left > 0.0


## Draws every mesh in one flat colour (a locked character in the character select), or not.
func set_silhouette(on: bool) -> void:
	silhouette = on
	if _silhouette_material == null:
		_silhouette_material = StandardMaterial3D.new()
		_silhouette_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_silhouette_material.albedo_color = Data.color(DATA_FILE, "silhouette_color")
	for mi: MeshInstance3D in meshes():
		mi.material_override = _silhouette_material if on else null
	if flash != null and on:
		flash.visible = false


## For outfits and weapon skins: every surface whose material's resource_name is a key of
## `materials` (e.g. "hazard_yellow") is drawn with that material instead. Empty: back to the model's own.
func set_material_variant(materials: Dictionary) -> void:
	_variant_materials = materials
	for mi: MeshInstance3D in meshes():
		if mi.mesh == null:
			continue
		for i: int in mi.mesh.get_surface_count():
			var own: Material = mi.mesh.surface_get_material(i)
			var name_: String = own.resource_name if own != null else ""
			mi.set_surface_override_material(i, materials.get(name_, null) as Material)
	ToonStyle.toonify_meshes(meshes())


## Wears a shop look (ShopRules.look(): {"outfit": entry, "skin": entry}, data/shop.json): the
## outfit's primary and accent colours go on the character's paint materials (data/models.json
## characters.<id>.outfit_primary / outfit_accent), the skin's primary on the weapon's
## (weapons.<id>.skin_primary); metallic, roughness and emission come along where the entry has them.
## Every other material (faces, lights, steel) stays the model's own. An empty entry changes nothing.
func wear_look(look: Dictionary) -> void:
	var outfit: Dictionary = look.get("outfit", {}) as Dictionary
	var skin: Dictionary = look.get("skin", {}) as Dictionary
	var variant: Dictionary = {}
	var key: String = "characters." + character_id + "."
	key = look_key()
	# A textured model (the skinned WARDEN-7) has one material for everything: the colour is mixed
	# over its texture by outfit_tint_mix instead of replacing it.
	var mix: float = Data.num(DATA_FILE, key + "outfit_tint_mix") if Data.has_value(DATA_FILE, key + "outfit_tint_mix") else 1.0
	if not outfit.is_empty():
		_tint(variant, Data.texts(DATA_FILE, key + "outfit_primary"), outfit, LOOK_PRIMARY, mix)
		_tint(variant, Data.texts(DATA_FILE, key + "outfit_accent"), outfit, LOOK_ACCENT if outfit.has(LOOK_ACCENT) else LOOK_PRIMARY, mix)
	if not skin.is_empty():
		var wkey: String = weapon_look_key()
		var wmix: float = Data.num(DATA_FILE, wkey + "skin_tint_mix") if Data.has_value(DATA_FILE, wkey + "skin_tint_mix") else 1.0
		_tint(variant, Data.texts(DATA_FILE, wkey + "skin_primary"), skin, LOOK_PRIMARY, wmix)
	set_material_variant(variant)


func _tint(variant: Dictionary, names: PackedStringArray, entry: Dictionary, field: String, mix: float) -> void:
	var own: Dictionary = own_materials()
	for name_: String in names:
		var source := own.get(name_, null) as BaseMaterial3D
		if source == null:
			continue
		var mat := source.duplicate() as BaseMaterial3D
		mat.albedo_color = source.albedo_color.lerp(Color.html(String(entry[field])), mix)
		if entry.has(LOOK_METALLIC):
			mat.metallic = float(entry[LOOK_METALLIC])
		if entry.has(LOOK_ROUGHNESS):
			mat.roughness = float(entry[LOOK_ROUGHNESS])
		var glow: String = String(entry.get(LOOK_EMISSION, ""))
		if not glow.is_empty():
			mat.emission_enabled = true
			mat.emission = Color.html(glow)
		variant[name_] = mat


## The model's own materials (as built), by name.
func own_materials() -> Dictionary:
	var out: Dictionary = {}
	for mi: MeshInstance3D in meshes():
		if mi.mesh == null:
			continue
		for i: int in mi.mesh.get_surface_count():
			var mat: Material = mi.mesh.surface_get_material(i)
			if mat != null and not out.has(mat.resource_name):
				out[mat.resource_name] = mat
	return out


## Every mesh of the rig (model, weapon, scanner).
func meshes() -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for node: Node in find_children("*", "MeshInstance3D", true, false):
		out.append(node as MeshInstance3D)
	return out


## Where the Grip marker (skinned: the palm) of hand `side` ("L" / "R") is now (tests: the IK
## reached its target).
func hand_position(side: String) -> Vector3:
	if skinned:
		return pose.palm_position(side) if pose != null else global_position
	return (parts["Grip" + side] as Node3D).global_position


func left_hand_target() -> Variant:
	if dead:
		return null
	if is_reloading() and mag != null and left_hand != LEFT_SCANNER:
		return mag.global_position
	match left_hand:
		LEFT_WEAPON:
			var grip := weapon.find_child("GripL", true, false) as Node3D if weapon != null else null
			return grip.global_position if grip != null else null
		LEFT_SCANNER:
			var sgrip := scanner.find_child("GripR", true, false) as Node3D if scanner != null else null
			return sgrip.global_position if sgrip != null else null
	return null


## How hand `side` holds the weapon, for a skinned model (SkinnedPose turns the hand to it): the way
## its knuckles point and its palm faces (global), from the held model's grip_<side>_knuckles and
## grip_<side>_palm (weapon space; data/models.json). Empty when the weapon doesn't say, or the hand
## isn't on the weapon (dead, the scanner, a free hand).
func hand_dirs(side: String) -> PackedVector3Array:
	var out := PackedVector3Array()
	if dead or weapon == null or (side == "L" and left_hand != LEFT_WEAPON):
		return out
	var key: String = weapon_look_key() + "grip_" + side.to_lower() + "_"
	if not Data.has_value(DATA_FILE, key + "knuckles") or not Data.has_value(DATA_FILE, key + "palm"):
		return out
	var basis_: Basis = weapon.global_basis.orthonormalized()
	out.append(basis_ * _vec(Data.floats(DATA_FILE, key + "knuckles")).normalized())
	out.append(basis_ * _vec(Data.floats(DATA_FILE, key + "palm")).normalized())
	return out


func right_hand_target() -> Variant:
	if dead or weapon == null:
		return null
	var grip := weapon.find_child("GripR", true, false) as Node3D
	return grip.global_position if grip != null else null


func _process(delta: float) -> void:
	if model == null:
		return
	_update_pose(delta)


func _update_pose(delta: float) -> void:
	_time += delta
	_kick_left = maxf(_kick_left - delta, 0.0)
	_trigger_left = maxf(_trigger_left - delta, 0.0)
	_pump_left = maxf(_pump_left - delta, 0.0)
	_equip_left = maxf(_equip_left - delta, 0.0)
	_pulse_left = maxf(_pulse_left - delta, 0.0)
	if _flash_left > 0.0:
		_flash_left = maxf(_flash_left - delta, 0.0)
		if _flash_left <= 0.0 and flash != null:
			flash.visible = false
	if _reload_left > 0.0:
		_reload_left = maxf(_reload_left - delta, 0.0)
	_update_walk(delta)
	_feed_weight(delta)
	if skinned:
		# The clips pose the body; SkinnedPose reaches the arms after them, each frame.
		_animate(delta)
		_pose_weapon()
		_pose_scanner()
		_spin(delta)
		if dead:
			_pose_death_skinned(delta)
		return
	_pose_body()
	_pose_weapon()
	_pose_scanner()
	_spin(delta)
	if dead:
		_pose_death(delta)
		return
	_solve_arms()


## A tuning number the held weapon sets itself (weapons.<id>.<name>: the nail gun's one-handed reload),
## else the shared one.
func _weapon_or_global(name_: String) -> float:
	if Data.has_value(DATA_FILE, weapon_key(name_)):
		return Data.num(DATA_FILE, weapon_key(name_))
	return Data.num(DATA_FILE, name_)


## 0 .. 1: how far the trigger finger is squeezed (1 at a shot, back to 0 over trigger_s).
func trigger_squeeze() -> float:
	return clampf(_trigger_left / _trigger_s, 0.0, 1.0) if _trigger_s > 0.0 else 0.0


## Feeds the weapon's weight springs the rig's velocity and aim turn this frame (rig space).
func _feed_weight(delta: float) -> void:
	if _weight_id != weapon_id:
		_weight_id = weapon_id
		weight = null
		if Data.has_value(DATA_FILE, weapon_key("weight")):
			weight = WeaponWeight.new(Data.section(DATA_FILE, weapon_key("weight")))
	if weight == null:
		return
	if dead:
		weight.reset()
		_weight_fed = false
		return
	var pos: Vector3 = global_position
	var yaw: float = global_rotation.y
	if _weight_fed and delta > 0.0:
		var velocity: Vector3 = global_basis.inverse() * ((pos - _weight_pos) / delta)
		velocity.y = 0.0
		weight.step(delta, velocity, angle_difference(_weight_yaw, yaw) / delta)
	_weight_pos = pos
	_weight_yaw = yaw
	_weight_fed = true


func _update_walk(delta: float) -> void:
	var pos: Vector3 = global_position
	var speed: float = 0.0
	var forward: float = 0.0
	var side: float = 0.0
	if _has_last_position and delta > 0.0:
		var step := pos - _last_position
		step.y = 0.0
		speed = step.length() / delta
		forward = step.dot(-global_basis.z.normalized()) / delta
		side = step.dot(global_basis.x.normalized()) / delta
		_walk_phase += step.length() / Data.num(DATA_FILE, "walk_stride_m") * TAU
	_last_position = pos
	_has_last_position = true
	raw_speed = speed
	var target: float = clampf(speed / Data.num(DATA_FILE, "walk_full_speed_mps"), 0.0, 1.0)
	if dead or on_stand:
		target = 0.0
		speed = 0.0
		forward = 0.0
		side = 0.0
	var k: float = 1.0 - exp(-Data.num(DATA_FILE, "walk_smoothing") * delta) if delta > 0.0 else 1.0
	walk_amount = lerpf(walk_amount, target, k)
	move_speed = lerpf(move_speed, speed, k)
	_forward_speed = lerpf(_forward_speed, forward, k)
	_side_speed = lerpf(_side_speed, side, k)


func _pose_body() -> void:
	for part: String in _rest:
		(parts[part] as Node3D).transform = _rest[part]
	var swing: float = sin(_walk_phase) * walk_amount
	var leg: float = deg_to_rad(Data.num(DATA_FILE, "walk_leg_swing_deg")) * swing
	var knee: float = deg_to_rad(Data.num(DATA_FILE, "walk_knee_bend_deg")) * walk_amount
	(parts["LegUpperL"] as Node3D).rotation.x = leg
	(parts["LegUpperR"] as Node3D).rotation.x = -leg
	(parts["LegLowerL"] as Node3D).rotation.x = -knee * maxf(0.0, -sin(_walk_phase + PI * 0.5))
	(parts["LegLowerR"] as Node3D).rotation.x = -knee * maxf(0.0, sin(_walk_phase + PI * 0.5))
	var breath: float = deg_to_rad(Data.num(DATA_FILE, "idle_breath_deg")) * sin(TAU * Data.num(DATA_FILE, "idle_breath_hz") * _time)
	var torso := parts["Torso"] as Node3D
	torso.rotation = Vector3(breath, -_twist, 0.0)
	(parts["Head"] as Node3D).rotation.y = _twist
	model.position.y = _model_rest_y - Data.num(DATA_FILE, "walk_bob_m") * absf(sin(_walk_phase)) * walk_amount
	if left_hand == LEFT_FREE:
		var arm: float = deg_to_rad(Data.num(DATA_FILE, "walk_arm_swing_deg")) * swing
		(parts["ArmUpperL"] as Node3D).rotation.x = -arm


func _pose_weapon() -> void:
	if kick == null:
		return
	var pos := Vector3.ZERO
	var rot := Vector3.ZERO
	if _kick_left > 0.0 and weight == null:
		var k: float = _kick_left / Data.num(DATA_FILE, weapon_key("kick_recover_s"))
		k *= k
		pos.z += Data.num(DATA_FILE, weapon_key("kick_back_m")) * k
		rot.x += deg_to_rad(Data.num(DATA_FILE, weapon_key("kick_pitch_deg"))) * k
	if _equip_left > 0.0:
		var e: float = _equip_left / Data.num(DATA_FILE, "equip_s")
		e *= e
		pos.y -= Data.num(DATA_FILE, "equip_drop_m") * e
		rot.x += deg_to_rad(Data.num(DATA_FILE, "equip_pitch_deg")) * e
	var r: float = reload_progress()
	if _reload_left > 0.0:
		var w: float = smoothstep(0.0, RELOAD_TIP_IN, r) * (1.0 - smoothstep(RELOAD_TIP_OUT, 1.0, r))
		pos.y -= _weapon_or_global("reload_drop_m") * w
		rot.x += deg_to_rad(_weapon_or_global("reload_pitch_deg")) * w
		rot.z += deg_to_rad(_weapon_or_global("reload_roll_deg")) * w
	if weight != null:
		pos += weight.offset()
		rot += weight.euler()
	kick.position = pos
	kick.rotation = rot
	if mag != null:
		var drop: float = _weapon_or_global("reload_mag_drop_m")
		if _reload_left <= 0.0:
			mag.position = _mag_rest
			mag.visible = not _mag_hidden_at_rest and not dead
		elif r < RELOAD_MAG_OUT_END:
			var t: float = clampf((r - RELOAD_MAG_OUT_START) / (RELOAD_MAG_OUT_END - RELOAD_MAG_OUT_START), 0.0, 1.0)
			mag.position = _mag_rest + Vector3.DOWN * drop * t * t
			mag.visible = not _mag_hidden_at_rest
		elif r < RELOAD_MAG_IN_START:
			mag.visible = false
		else:
			var t: float = clampf((r - RELOAD_MAG_IN_START) / (RELOAD_MAG_IN_END - RELOAD_MAG_IN_START), 0.0, 1.0)
			mag.position = _mag_rest + Vector3.DOWN * drop * (1.0 - t)
			mag.visible = true
	if pump != null:
		var travel: float = Data.num(DATA_FILE, weapon_key("pump_travel_m")) if Data.has_value(DATA_FILE, weapon_key("pump_travel_m")) else 0.0
		var p: float = 0.0
		if _pump_left > 0.0:
			p = sin(PI * (1.0 - _pump_left / Data.num(DATA_FILE, weapon_key("pump_s"))))
		pump.position = _pump_rest + Vector3.BACK * travel * p


## 0 .. 1 through the reload under way (0 when none).
func reload_progress() -> float:
	if _reload_left <= 0.0 or _reload_total <= 0.0:
		return 0.0
	return 1.0 - _reload_left / _reload_total


func _pose_scanner() -> void:
	if scanner == null:
		return
	var raise: float = 0.0
	if _pulse_left > 0.0:
		raise = sin(PI * _pulse_left / Data.num(DATA_FILE, "spinner_pulse_s")) * Data.num(DATA_FILE, "scanner_raise_m")
	scanner.position = _scanner_hold - _scanner_grip + Vector3.UP * raise


func _spin(delta: float) -> void:
	if spinner == null:
		return
	var speed: float = Data.num(DATA_FILE, "spinner_pulse_deg_s") if _pulse_left > 0.0 else Data.num(DATA_FILE, "spinner_idle_deg_s")
	spinner.rotation.y = wrapf(spinner.rotation.y + deg_to_rad(speed) * delta, -PI, PI)


func _pose_death(delta: float) -> void:
	_death_t = minf(_death_t + delta / Data.num(DATA_FILE, "death_s"), 1.0)
	var t: float = _death_t * _death_t
	# Falls onto its back, feet where they stood, arms out, the weapon dropped beside.
	var d: String = "death_pose."
	var hips := parts["Hips"] as Node3D
	var rest: Vector3 = (_rest["Hips"] as Transform3D).origin
	var lying := Vector3(rest.x, rest.y * Data.num(DATA_FILE, d + "hips_height_frac"),
		rest.z + rest.y * Data.num(DATA_FILE, d + "hips_back_frac"))
	hips.position = rest.lerp(lying, t)
	hips.rotation.x = deg_to_rad(Data.num(DATA_FILE, d + "hips_pitch_deg")) * t
	var arm_raise: float = deg_to_rad(Data.num(DATA_FILE, d + "arm_raise_deg"))
	var arm_spread: float = deg_to_rad(Data.num(DATA_FILE, d + "arm_spread_deg"))
	var leg_spread: float = deg_to_rad(Data.num(DATA_FILE, d + "leg_spread_deg"))
	for side: String in SIDES:
		var sx: float = -1.0 if side == "L" else 1.0
		(parts["ArmUpper" + side] as Node3D).rotation = Vector3(arm_raise * t, 0.0, sx * arm_spread * t)
		(parts["LegUpper" + side] as Node3D).rotation.z = sx * leg_spread * t
	(parts["Head"] as Node3D).rotation = Vector3(0.0, deg_to_rad(Data.num(DATA_FILE, d + "head_turn_deg")) * t, 0.0)
	var drop: Vector3 = _vec(Data.floats(DATA_FILE, d + "weapon_drop_m"))
	kick.position = Vector3(drop.x, drop.y - mount.position.y, drop.z) * t
	var turn: Vector3 = _vec(Data.floats(DATA_FILE, d + "weapon_turn_deg"))
	kick.rotation = Vector3(deg_to_rad(turn.x), deg_to_rad(turn.y), deg_to_rad(turn.z)) * t
	if scanner != null:
		scanner.position = (_scanner_hold - _scanner_grip).lerp(_vec(Data.floats(DATA_FILE, d + "scanner_drop_m")), t)


func _solve_arms() -> void:
	var right: Variant = right_hand_target()
	if right != null:
		_solve_arm("R", right as Vector3)
	var left: Variant = left_hand_target()
	if left != null:
		_solve_arm("L", left as Vector3)


## Two-bone IK: turns ArmUpper<side> and ArmLower<side> so the hand's Grip marker lands on `target`
## (global), the elbow bent towards the side's pole (out, down and back).
func _solve_arm(side: String, target: Vector3) -> void:
	var upper := parts["ArmUpper" + side] as Node3D
	var lower := parts["ArmLower" + side] as Node3D
	var l1: float = _upper_len[side]
	var l2: float = _lower_len[side]
	var reach: float = (l1 + l2) * MAX_REACH_FRAC
	var shoulder: Vector3 = upper.global_position
	var to: Vector3 = target - shoulder
	var dist: float = to.length()
	if dist > reach:
		# Reach a little with the shoulder, as people do.
		var shift: float = minf(dist - reach, Data.num(DATA_FILE, "shoulder_reach_m"))
		upper.global_position = shoulder + to / dist * shift
		shoulder = upper.global_position
		to = target - shoulder
		dist = to.length()
	dist = clampf(dist, MIN_DISTANCE_M, reach)
	var n: Vector3 = to.normalized()
	var pole_local: Vector3 = _pole
	if side == "L":
		pole_local.x = -pole_local.x
	var pole: Vector3 = (global_basis * pole_local).normalized()
	var b: Vector3 = pole - n * pole.dot(n)
	if b.length_squared() < 1e-6:
		b = global_basis.x
	b = b.normalized()
	var cos_a: float = clampf((l1 * l1 + dist * dist - l2 * l2) / (2.0 * l1 * dist), -1.0, 1.0)
	var a: float = acos(cos_a)
	var elbow: Vector3 = shoulder + n * (l1 * cos(a)) + b * (l1 * sin(a))
	_aim(upper, elbow, b)
	_aim(lower, shoulder + n * dist, b)


## Turns `node` so its -Y axis points at `tip`, its Z axis towards `hint`.
func _aim(node: Node3D, tip: Vector3, hint: Vector3) -> void:
	var y: Vector3 = node.global_position - tip
	if y.length_squared() < 1e-8:
		return
	y = y.normalized()
	var z: Vector3 = hint - y * hint.dot(y)
	if z.length_squared() < 1e-6:
		z = y.cross(Vector3.RIGHT)
	z = z.normalized()
	var x: Vector3 = y.cross(z)
	var origin: Vector3 = node.global_position
	node.global_transform = Transform3D(Basis(x, y, z), origin)


static func _vec(v: PackedFloat32Array) -> Vector3:
	return Vector3(v[0], v[1], v[2]) if v.size() >= 3 else Vector3.ZERO
