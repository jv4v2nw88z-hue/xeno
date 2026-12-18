extends XenoTestScene
## Test: the character, weapon and scanner models (scripts/models/, assets/models/, data/models.json).
## Every playable character shows as its own model holding its starting weapon, with the stand-in
## capsule and gun box hidden. The weapon's muzzle sits on the gun line, so the tracer starts at the
## barrel; both hands reach their grips (two-bone IK). A shot kicks the weapon back and shows the
## muzzle flash, then both settle; a reload drops the magazine out and puts it back; a pulse spins the
## lidar; walking swings the legs; death lays the body down. The character select's close-up builds
## a model, and shows a locked one as a silhouette. Okafor's body lies beside his dog tags, dark to
## the camera (layer 2) but solid to the lidar (layer 1). Every model keeps to its triangle budget.
## WARDEN-7 wears the skinned Meshy model (its own checks: test_model_skinned); the same checks
## run on it, with its clips standing in for the legs' code walk.
## Play (F6): WARDEN-7 stands in the light. WASD walks, left mouse fires, R reloads, Space pulses.

## The animation states that count as walking for a skinned model.
const WALKING_STATES: Array[String] = [CharacterRig.ANIM_WALK, CharacterRig.ANIM_RUN, CharacterRig.ANIM_STRAFE_LEFT,
	CharacterRig.ANIM_STRAFE_RIGHT, CharacterRig.ANIM_WALK_BACK]
const PLAYER_SCENE: PackedScene = preload("res://scenes/player/player.tscn")
const CHARACTERS: String = "characters"
const MODELS: String = "models"
const SETTLE_FRAMES: int = 6
const ANIM_FRAMES: int = 3
const SPARE_S: float = 0.25
const WALK_FRAMES: int = 30
## How far a shouldered rifle's muzzle may sit off the gun line (it rides his shoulder, about a forearm
## above and beside it), and how far its barrel may point off the gun line (degrees).
const SHOULDERED_OFF_M: float = 0.45
const BARREL_TOLERANCE_DEG: float = 3.0
## How close is "on the gun line", and "the hand reached its grip".
const LINE_TOLERANCE_M: float = 0.01
const HAND_TOLERANCE_M: float = 0.03
## A weighted weapon: one frame steps its springs, and its recoil is gone after this long.
const WEIGHT_STEP_S: float = 1.0 / 60.0
const WEIGHT_SETTLE_S: float = 2.5
const SETTLED_M: float = 0.002
const WALK_STEP_M: float = 0.06
const STEP_S: float = 1.0 / 60.0
const HALF: float = 0.5
const CHAR_TRI_BUDGET: int = 10000
const GEAR_TRI_BUDGET: int = 2000
const MODEL_DIRS: Dictionary = {
	"res://assets/models/characters/": CHAR_TRI_BUDGET,
	"res://assets/models/weapons/": GEAR_TRI_BUDGET,
	"res://assets/models/devices/": GEAR_TRI_BUDGET,
}
const SEEN_LAYER: int = 1
const UNSEEN_LAYER: int = 2
## The player's own model also draws on render layer 3 (avatar), the only layer its lamp lights.
const AVATAR_LAYER: int = 4
const WORLD_LAYER_BIT: int = 1

var _player: Player


func setup() -> void:
	if not is_headless():
		_player = _spawn("warden_7")


func run_checks() -> void:
	_check_budgets()
	for id: String in Data.entries(CHARACTERS):
		await _check_character(id)
	await _check_preview()
	await _check_okafor_body()


func _check_budgets() -> void:
	for dir: String in MODEL_DIRS:
		for file: String in DirAccess.get_files_at(dir):
			if not file.ends_with(".tscn"):
				continue
			var scene := (load(dir + file) as PackedScene).instantiate() as Node3D
			var tris: int = 0
			for mi: Node in scene.find_children("*", "MeshInstance3D", true, false):
				var mesh: Mesh = (mi as MeshInstance3D).mesh
				for s: int in mesh.get_surface_count():
					var arrays: Array = mesh.surface_get_arrays(s)
					var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
					tris += index.size() / 3 if index.size() > 0 else (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
			check(tris > 0 and tris <= MODEL_DIRS[dir], "%s keeps to its budget (%d triangles)" % [file, tris])
			scene.free()


func _check_character(id: String) -> void:
	_player = _spawn(id)
	await wait_physics_frames(SETTLE_FRAMES)
	var avatar := _player.get_node("Pivot/Avatar") as PlayerAvatar
	var rig: CharacterRig = avatar.rig
	check(rig != null and rig.model != null and rig.meshes().size() > 0, "%s shows as a model" % id)
	if rig == null:
		_player.queue_free()
		return
	check(not (_player.get_node("Pivot/Body") as Node3D).visible and not (_player.get_node("Pivot/Gun") as Node3D).visible,
		"%s: the stand-in capsule and gun box are hidden" % id)
	check(rig.weapon_id == _player.gun.weapon_id, "%s holds the %s" % [id, rig.weapon_id])
	for mi: MeshInstance3D in rig.meshes():
		if mi.layers != SEEN_LAYER | AVATAR_LAYER:
			check(false, "%s: %s draws on the seen and avatar layers only" % [id, mi.name])
			break
	check(avatar.lamp != null and avatar.lamp.light_cull_mask == AVATAR_LAYER, "%s: the lamp lights only the avatar" % id)
	# Equip settles; then the muzzle is on the gun line, ahead of the gun node, and the tracer starts
	# there; both hands reach their grips.
	await _seconds(Data.num(MODELS, "equip_s") * 2.0)
	check(_kick_off(rig).length() < SETTLED_M and not rig.is_equipping(), "%s: the weapon came up and settled" % id)
	var gun_space: Vector3 = _player.gun.global_transform.affine_inverse() * rig.muzzle.global_position
	if rig.shouldered:
		# A shouldered rifle (docs/weapon-hold.md) rides his shoulder, so its muzzle is off the gun line
		# but ahead of the gun node, and the barrel runs along it.
		var along: float = rad_to_deg((-rig.weapon.global_basis.z).angle_to(-_player.gun.global_basis.z))
		check(Vector2(gun_space.x, gun_space.y - rig.mount_raise - _droop_y(rig) - _droop_tilt_y(rig, -gun_space.z)).length() < SHOULDERED_OFF_M and gun_space.z < 0.0 and along < BARREL_TOLERANCE_DEG,
			"%s: the shouldered muzzle is %.2f m ahead, %.2f m off the gun line, barrel along it (%.1f deg)" % [id, -gun_space.z,
			Vector2(gun_space.x, gun_space.y - rig.mount_raise - _droop_y(rig) - _droop_tilt_y(rig, -gun_space.z)).length(), along])
	else:
		check(absf(gun_space.x) < LINE_TOLERANCE_M and absf(gun_space.y - rig.mount_raise - _droop_y(rig) - _droop_tilt_y(rig, -gun_space.z)) < LINE_TOLERANCE_M and gun_space.z < 0.0,
			"%s: the muzzle sits over the gun line, %.2f m ahead (off by %.3f, %.3f)" % [id, -gun_space.z, gun_space.x, gun_space.y - rig.mount_raise - _droop_y(rig) - _droop_tilt_y(rig, -gun_space.z)])
	check(_player.gun.tracer_origin == rig.muzzle, "%s: the tracer starts at the muzzle" % id)
	var right: Vector3 = rig.right_hand_target()
	check(rig.hand_position("R").distance_to(right) < HAND_TOLERANCE_M,
		"%s: the right hand holds the grip (%.3f m)" % [id, rig.hand_position("R").distance_to(right)])
	var left: Variant = rig.left_hand_target()
	if left != null:
		check(rig.hand_position("L").distance_to(left as Vector3) < HAND_TOLERANCE_M,
			"%s: the left hand holds the %s (%.3f m)" % [id, rig.left_hand, rig.hand_position("L").distance_to(left as Vector3)])
	# A shot kicks and flashes, and both settle again.
	check(_player.gun.try_fire(), "%s fires" % id)
	# Checked at once: a slow frame (a busy test machine) can outlast the whole kick.
	check(rig.flash != null and rig.flash.visible, "%s: the muzzle flash shows" % id)
	rig._update_pose(WEIGHT_STEP_S if rig.weight != null else 0.0)
	check(_kick_off(rig).z > SETTLED_M, "%s: the shot kicks the weapon back (%.3f m)" % [id, _kick_off(rig).z])
	if rig.pump != null:
		rig.set_process(false)
		rig._update_pose(Data.num(MODELS, rig.weapon_key("pump_s")) * HALF)
		rig.set_process(true)
		check(rig.pump.position.distance_to(rig._pump_rest) > SETTLED_M, "%s: the pump works" % id)
	await _seconds((WEIGHT_SETTLE_S if rig.weight != null else Data.num(MODELS, rig.weapon_key("kick_recover_s"))) + Data.num(MODELS, rig.weapon_key("flash_s"))
		+ (Data.num(MODELS, rig.weapon_key("pump_s")) if rig.pump != null else 0.0))
	check(_kick_off(rig).length() < SETTLED_M and not rig.flash.visible, "%s: the kick and flash settle" % id)
	# A reload: the magazine drops away, then is back where it was.
	_player.gun.magazine = 0
	var reloading: bool = _player.gun.reload()
	var dropped: bool = false
	var timer: SceneTreeTimer = get_tree().create_timer(_player.gun.reload_time + SPARE_S)
	while timer.time_left > 0.0:
		await get_tree().process_frame
		if rig.mag != null and (not rig.mag.visible or rig.mag.position.distance_to(rig._mag_rest) > SETTLED_M):
			dropped = true
	check(reloading and rig.mag != null and dropped, "%s: the reload takes the magazine out" % id)
	check(not rig.is_reloading() and rig.mag.position.distance_to(rig._mag_rest) < SETTLED_M
		and rig.mag.visible == not rig._mag_hidden_at_rest, "%s: the magazine is back in" % id)
	# A pulse spins the lidar (where the character has one) and raises Ines's scanner.
	if rig.spinner != null:
		var before: float = rig.spinner.rotation.y
		Events.pulse_emitted.emit(_player.global_position, 1.0, _player.emitter)
		await _frames(ANIM_FRAMES)
		check(not is_equal_approx(before, rig.spinner.rotation.y) and rig._pulse_left > 0.0, "%s: a pulse spins the lidar" % id)
	# Walking swings the legs.
	# Driven at a steady 60 frames a second, so a busy machine's slow frames don't change the speed.
	rig.set_process(false)
	for _i: int in WALK_FRAMES:
		_player.global_position.x += WALK_STEP_M
		rig._update_pose(STEP_S)
	rig.set_process(true)
	if rig.skinned:
		# The skinned model (test_model_skinned) plays its baked walk or run clip instead.
		# Moving sideways or back plays a strafe or walk-back clip where the model has them (Ines).
		check(rig.walk_amount > 0.5 and rig.anim_state in WALKING_STATES, "%s walks (%.2f, %s)" % [id, rig.walk_amount, rig.anim_state])
	else:
		check(rig.walk_amount > 0.5 and absf((rig.parts["LegUpperL"] as Node3D).rotation.x) > 0.0, "%s walks (%.2f)" % [id, rig.walk_amount])
	# Death lays the body down.
	var standing: float = rig.head_position().y
	Events.player_died.emit(_player.global_position)
	# A model with its own death clip (Ines) falls as long as the clip lasts.
	var fall_s: float = Data.num(MODELS, "death_s")
	if rig.skinned and rig.has_clip(CharacterRig.ANIM_DEATH):
		fall_s = maxf(fall_s, rig.anim.get_animation(rig.clip_for(CharacterRig.ANIM_DEATH)).length)
	await _seconds(fall_s + SPARE_S)
	if rig.locomotion != null and rig.locomotion.act_left > 0.0:
		# WARDEN-7's Mixamo death clip runs longer than the code topple.
		await _seconds(rig.locomotion.act_left + SPARE_S)
	var lying: float = rig.head_position().y
	check(rig.dead and lying < standing * 0.5, "%s falls when killed (head %.2f -> %.2f m)" % [id, standing, lying])
	_player.queue_free()
	await get_tree().process_frame


func _check_preview() -> void:
	var was: String = GameState.selected_character
	var preview := HubLookPreview.new()
	GameState.selected_character = "ines_varga"
	add_child(preview)
	await _frames(ANIM_FRAMES)
	check(preview.rig != null and preview.rig.character_id == "ines_varga" and preview.rig.scanner != null,
		"the character select shows Ines with her scanner")
	check(not preview.body.visible and not preview.gun.visible, "the old stand-ins are hidden in the close-up")
	# The equipped outfit goes on the model's paint, and nothing else changes.
	var outfit: Dictionary = ShopRules.look(GameState.meta, "ines_varga")["outfit"]
	var painted: Array[String] = []
	var kept_face: bool = true
	# A skinned model (Ines's Meshy one) mixes the outfit over its texture (outfit_tint_mix).
	var look: String = preview.rig.look_key()
	var mix: float = Data.num(MODELS, look + "outfit_tint_mix") if preview.rig.skinned else 1.0
	for mi: MeshInstance3D in preview.rig.meshes():
		for i: int in mi.mesh.get_surface_count():
			var own: Material = mi.mesh.surface_get_material(i)
			var shown := mi.get_surface_override_material(i) as BaseMaterial3D
			if own.resource_name in Data.texts(MODELS, look + "outfit_primary") and shown != null \
				and shown.albedo_color.is_equal_approx((own as BaseMaterial3D).albedo_color.lerp(Color.html(String(outfit["primary"])), mix)):
				painted.append(own.resource_name)
			if own.resource_name == "skin_b" and shown != null:
				kept_face = false
	check(not painted.is_empty() and kept_face, "the close-up wears the outfit on its paint only (%s)" % [painted])
	var ignored: bool = CharacterUnlocks.ignore_playtest_flag
	CharacterUnlocks.ignore_playtest_flag = true
	var locked: String = _locked_character()
	if not locked.is_empty():
		preview.refresh(locked)
		await _frames(ANIM_FRAMES)
		check(preview.rig.silhouette and preview.rig.meshes()[0].material_override != null,
			"a locked character shows as a silhouette")
	CharacterUnlocks.ignore_playtest_flag = ignored
	preview.refresh("warden_7")
	await _frames(ANIM_FRAMES)
	check(preview.rig.silhouette != CharacterUnlocks.is_unlocked("warden_7"), "an unlocked character shows in colour")
	var turned: float = preview.pivot.rotation.y
	await _frames(ANIM_FRAMES)
	check(not is_equal_approx(turned, preview.pivot.rotation.y), "the close-up turns")
	preview.queue_free()
	GameState.selected_character = was


func _locked_character() -> String:
	for id: String in ["subject_9", "okafor", "ines_varga", "warden_7"]:
		if not CharacterUnlocks.is_unlocked(id):
			return id
	return ""


func _check_okafor_body() -> void:
	var body := OkaforBody.new()
	add_child(body)
	body.global_position = Vector3(3.0, 0.0, 3.0)
	await get_tree().process_frame
	var meshes: Array[Node] = body.find_children("*", "MeshInstance3D", true, false)
	var dark: bool = meshes.size() > 0
	for mi: Node in meshes:
		dark = dark and (mi as MeshInstance3D).layers == UNSEEN_LAYER
	check(dark, "Okafor's body draws on layer 2 only (dark to the camera)")
	check(body.collision_layer == WORLD_LAYER_BIT and body.find_children("*", "CollisionShape3D", true, false).size() > 0,
		"Okafor's body is solid to the lidar (layer 1)")
	await wait_physics_frames(2)
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(Vector3(3.0, 5.0, 3.0), Vector3(3.0, -1.0, 3.0), WORLD_LAYER_BIT)
	var hit: Dictionary = space.intersect_ray(query)
	check(not hit.is_empty() and hit["collider"] == body, "a scan ray straight down hits the body")
	body.queue_free()
	# Placed beside the dog tags: on the first offset with room (a wall blocks the first here).
	var marker := Node3D.new()
	add_child(marker)
	marker.global_position = Vector3(-6.0, 0.0, -6.0)
	var tags := Node3D.new()
	marker.add_child(tags)
	var offsets: Array = Data.section(MODELS, "okafor_body").get("body_offsets_m", []) as Array
	var first: Array = offsets[0] as Array
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3.ONE * 0.5
	shape.shape = box
	wall.add_child(shape)
	add_child(wall)
	wall.global_position = tags.global_position + Vector3(float(first[0]), 0.5, float(first[2]))
	await wait_physics_frames(2)
	var placed: OkaforBody = OkaforBody.place_beside(tags)
	var reach: float = 0.0
	for o: Variant in offsets:
		reach = maxf(reach, Vector3(float((o as Array)[0]), 0.0, float((o as Array)[2])).length())
	check(placed != null and placed.global_position.distance_to(tags.global_position) <= reach + LINE_TOLERANCE_M
		and placed.global_position.distance_to(wall.global_position) > 0.5,
		"Okafor's body lies beside his dog tags, clear of the wall")
	marker.queue_free()
	wall.queue_free()


## Waits `seconds` of game time (the frames' own deltas, so a fixed or a busy frame rate both work).
func _seconds(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _frames(count: int) -> void:
	for _i: int in count:
		await get_tree().process_frame


func _spawn(character_id: String) -> Player:
	var player := PLAYER_SCENE.instantiate() as Player
	player.character_id = character_id
	player.name = "Player"
	add_child(player)
	return player


## A weighted weapon (Ines's nail gun) hangs this far under the grip line at rest (its droop).
func _droop_y(rig: CharacterRig) -> float:
	return -Data.num(MODELS, rig.weapon_key("weight.droop_m")) if rig.weight != null else 0.0


## The kick node's offset from where the weapon rests (a weighted weapon rests drooped).
func _kick_off(rig: CharacterRig) -> Vector3:
	return rig.kick.position - Vector3(0.0, _droop_y(rig), 0.0)


## How far a drooped nose sits under the gun line `ahead` metres out (its pitch down).
func _droop_tilt_y(rig: CharacterRig, ahead: float) -> float:
	if rig.weight == null:
		return 0.0
	return -ahead * sin(deg_to_rad(Data.num(MODELS, rig.weapon_key("weight.droop_pitch_deg"))))
