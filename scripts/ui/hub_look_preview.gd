class_name HubLookPreview
extends SubViewportContainer
## The hub's character select preview: a slowly turning stand-in of the chosen character in their
## equipped outfit, holding their weapon in its equipped skin (ShopRules.apply_look). Its own small
## 3D world, so it never touches a run's point cloud or camera. What shows is the character's model
## holding its starting weapon (CharacterRig, data/models.json), wearing the look on its paint
## materials (CharacterRig.wear_look), and as a silhouette while the character is locked. The old
## body, visor and gun stand-ins stay in the pivot, hidden, and are still dressed the same way
## (groups cosmetic_outfit / cosmetic_weapon, meta cosmetic_slot = "accent"), so part_color() keeps
## telling what is worn.
## The character stands in a glass capsule (docs/references/hub-reference.png): a steel plinth and
## lid with hazard-striped bands, glowing green glass with code running down it, and a green light
## inside. The capsule stays still while the character turns; it follows the theme's colours.
## Sizes and colours: data/shop.json "preview".
## Room mode (HubLookPreview.new(true), used by the hub): the preview fills the screen and its world
## is the shared derelict lab (LabRoom, data/lab.json) seen from views.hub, with the ink pass
## (InkPost) on the camera; the character stands in the lab's hexagonal pod, which is then
## `capsule`. The ink outlines stay on the model there, since the viewport is opaque.

const SHOP_FILE: String = "shop"
## The lab view (data/lab.json views) the hub opens on.
const HUB_VIEW: String = "hub"
const KEY: String = "preview."
## The camera looks at this fraction of the body's height (framing, not tuning).
const LOOK_AT_FRACTION: float = 0.5
## The light's angle down onto the stand-in, in degrees (framing, not tuning).
const LIGHT_PITCH_DEG: float = -40.0
const LIGHT_YAW_DEG: float = 30.0
## Where the visor and the gun sit on the stand-in, as fractions of its height and radius and of the
## gun's length (framing, not tuning).
const VISOR_HEIGHT_FRACTION: float = 0.8
const GUN_SIDE_FRACTION: float = 0.7
const GUN_HEIGHT_FRACTION: float = 0.6
const GUN_FORWARD_FRACTION: float = 0.4
const CHARACTERS_FILE: String = "characters"
## The turn's centre lies this fraction of the way from the body to the muzzle (framing, not tuning).
const TURN_CENTRE_FRACTION: float = 0.5
## Meta on the rig: the character it was built for.
const SHOWN_META: StringName = &"shown_character"

## The character shown and the meta it is dressed from (refresh() re-reads both).
var character: String = ""
## A look to try on over the equipped one ({"outfit": entry} and/or {"skin": entry}); {} = none.
var trial: Dictionary = {}
var turn_deg_s: float = 0.0
var pivot: Node3D
var body: MeshInstance3D
var visor: MeshInstance3D
var gun: MeshInstance3D
## The character's model, rebuilt when the character changes (agent/weapon-models).
var rig: CharacterRig
## Whether the preview is the full-screen lab (see above), and the lab when it is.
var room_mode: bool = false
var room: LabRoom
var camera: Camera3D
## The slime puddles and drips in the lab (room mode only).
var slime: LabSlime
## The data/lab.json view the camera is at or moving to (room mode).
var view: String = ""
var _camera_tween: Tween
var _look_point: Vector3

var _viewport: SubViewport
## The capsule's glass and hazard bands (their colours follow the theme).
var capsule: Node3D
var _glass_material: ShaderMaterial
var _ring_material: ShaderMaterial
var _steel_material: StandardMaterial3D
var _glow: OmniLight3D

const CAPSULE_KEY: String = "preview.capsule."
const GLASS_SHADER_PATH: String = "res://shaders/ui_capsule_glass.gdshader"
const RING_SHADER_PATH: String = "res://shaders/ui_hazard_ring.gdshader"
## Keys such as "_doc" are notes, not uniforms.
const PRIVATE_KEY_PREFIX: String = "_"
## Capsule shape (framing, not tuning): the plinth flares out at its foot, the lid narrows to the
## glass, the bands sit just proud of the steel, and the floor light sits low inside.
const PLINTH_FLARE: float = 1.5
const LID_TOP: float = 0.6
const BAND_PROUD: float = 1.02
const LID_BAND: float = 0.92
const BASE_BAND_DROP: float = 0.3
const LID_BAND_RISE: float = 0.45
const FLOOR_LIGHT_HEIGHT: float = 0.2
const FLOOR_LIGHT_REACH: float = 2.0


func _init(in_room: bool = false) -> void:
	room_mode = in_room


func _ready() -> void:
	stretch = true
	var size_px: Array = Data.list(SHOP_FILE, KEY + "size_px")
	if not room_mode:
		custom_minimum_size = Vector2(float(size_px[0]), float(size_px[1]))
	turn_deg_s = Data.num(SHOP_FILE, KEY + ("room_turn_deg_s" if room_mode else "turn_deg_s"))
	_viewport = SubViewport.new()
	_viewport.name = "Viewport"
	_viewport.own_world_3d = true
	# Transparent, so the derelict room shows through the capsule's glass (opaque in the lab).
	_viewport.transparent_bg = not room_mode
	_viewport.size = Vector2i(int(size_px[0]), int(size_px[1]))
	add_child(_viewport)
	if room_mode:
		_build_room()
		refresh()
		return
	var environment := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	# Ambient light, so metal and dark finishes still read.
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Data.color(SHOP_FILE, KEY + "ambient_color")
	env.ambient_light_energy = Data.num(SHOP_FILE, KEY + "ambient_energy")
	env.reflected_light_source = Environment.REFLECTION_SOURCE_BG
	environment.environment = env
	_viewport.add_child(environment)
	var light := DirectionalLight3D.new()
	light.light_energy = Data.num(SHOP_FILE, KEY + "light_energy")
	light.rotation_degrees = Vector3(LIGHT_PITCH_DEG, LIGHT_YAW_DEG, 0.0)
	_viewport.add_child(light)
	var height: float = Data.num(SHOP_FILE, KEY + "body_height_m")
	var radius: float = Data.num(SHOP_FILE, KEY + "body_radius_m")
	pivot = Node3D.new()
	pivot.name = "Pivot"
	_viewport.add_child(pivot)
	var capsule := CapsuleMesh.new()
	capsule.radius = radius
	capsule.height = height
	body = _part("Body", capsule, Vector3(0.0, height * LOOK_AT_FRACTION, 0.0))
	body.add_to_group(ShopRules.OUTFIT_GROUP)
	var visor_size: Array = Data.list(SHOP_FILE, KEY + "visor_size_m")
	var visor_box := BoxMesh.new()
	visor_box.size = Vector3(float(visor_size[0]), float(visor_size[1]), float(visor_size[2]))
	# The visor sits on the body's face (-Z), near the top.
	visor = _part("Visor", visor_box, Vector3(0.0, height * VISOR_HEIGHT_FRACTION, -radius))
	visor.set_meta(ShopRules.SLOT_META, ShopRules.ACCENT_SLOT)
	visor.add_to_group(ShopRules.OUTFIT_GROUP)
	var gun_size: Array = Data.list(SHOP_FILE, KEY + "gun_size_m")
	var gun_box := BoxMesh.new()
	gun_box.size = Vector3(float(gun_size[0]), float(gun_size[1]), float(gun_size[2]))
	# Held at the right hip, pointing forward, like the run's player (Pivot/Gun).
	gun = _part("Gun", gun_box, Vector3(radius * GUN_SIDE_FRACTION, height * GUN_HEIGHT_FRACTION, -radius - float(gun_size[2]) * GUN_FORWARD_FRACTION))
	gun.add_to_group(ShopRules.WEAPON_GROUP)
	for part: MeshInstance3D in [body, visor, gun]:
		part.visible = false
	camera = Camera3D.new()
	var distance: float = Data.num(SHOP_FILE, KEY + "camera_distance_m")
	_viewport.add_child(camera)
	camera.position = Vector3(0.0, Data.num(SHOP_FILE, KEY + "camera_height_m"), -distance)
	camera.look_at(Vector3(0.0, Data.num(SHOP_FILE, KEY + "look_at_height_m"), 0.0))
	camera.fov = Data.num(SHOP_FILE, KEY + "camera_fov_deg")
	camera.current = true
	# A fill light by the camera, so metal finishes catch a highlight.
	var fill := OmniLight3D.new()
	fill.light_energy = Data.num(SHOP_FILE, KEY + "fill_light_energy")
	fill.omni_range = Data.num(SHOP_FILE, KEY + "fill_light_range_m")
	_viewport.add_child(fill)
	fill.position = camera.position
	_build_capsule()
	refresh()


func _process(delta: float) -> void:
	if pivot != null:
		pivot.rotate_y(deg_to_rad(turn_deg_s) * delta)


## Shows `who` (default: GameState.selected_character) in their equipped outfit and skin.
func refresh(who: String = "") -> void:
	character = GameState.selected_character if who.is_empty() else who
	if pivot != null:
		ShopRules.wear(pivot, worn())
		_show_model()


## Moves the lab camera to view `to` (data/lab.json views) over `seconds` (0: at once). Room mode only.
func move_to_view(to: String, seconds: float) -> void:
	if not room_mode or camera == null or to == view:
		return
	var from: Dictionary = {"position": camera.position, "look_at": _look_point, "fov_deg": camera.fov}
	view = to
	if _camera_tween != null:
		_camera_tween.kill()
	var target: Dictionary = LabRoom.view_shot(to)
	if seconds <= 0.0 or not is_inside_tree():
		_blend_view(1.0, from, target)
		return
	_camera_tween = create_tween()
	_camera_tween.tween_method(_blend_view.bind(from, target), 0.0, 1.0, seconds) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _blend_view(t: float, from: Dictionary, target: Dictionary) -> void:
	camera.position = (from["position"] as Vector3).lerp(target["position"], t)
	camera.fov = lerpf(from["fov_deg"], target["fov_deg"], t)
	_look_point = (from["look_at"] as Vector3).lerp(target["look_at"], t)
	if camera.is_inside_tree():
		camera.look_at(_look_point, Vector3.UP)
	else:
		camera.basis = Basis.looking_at(_look_point - camera.position, Vector3.UP)


## The look shown: the equipped outfit and skin, with `trial` on top (try before you buy).
func worn() -> Dictionary:
	var look: Dictionary = ShopRules.look(GameState.meta, character)
	look.merge(trial, true)
	return look


func _show_model() -> void:
	if rig == null or rig.get_meta(SHOWN_META, "") != character:
		if rig != null:
			pivot.remove_child(rig)
			rig.queue_free()
		rig = CharacterRig.new()
		rig.name = "Rig"
		rig.set_meta(SHOWN_META, character)
		rig.on_stand = true
		pivot.add_child(rig)
		var weapon: String = Data.text(CHARACTERS_FILE, character + ".starting_weapon")
		rig.build(PlayerAvatar._rig_id(character), weapon, CharacterRig._vec(Data.floats(CharacterRig.DATA_FILE, "default_mount_m")))
		# Turn about the middle of body and weapon together, so a long barrel held out in front
		# stays inside the glass (halfway between the muzzle and the back of the body).
		var muzzle_z: float = rig.rest_muzzle_position().z
		rig.position.z = -(muzzle_z + Data.num(SHOP_FILE, KEY + "body_radius_m")) * TURN_CENTRE_FRACTION if muzzle_z < 0.0 else 0.0
	rig.wear_look(worn())
	rig.set_silhouette(not CharacterUnlocks.is_unlocked(character))
	if not room_mode:
		_drop_ink_outlines()


## The ink outline pass (ToonStyle) blanks the model out of this see-through viewport (the room
## shows where the model should be), so the preview wears the cel shading without the outline: each
## mesh gets its own copy with outline-free copies of its materials, and each override (outfit,
## skin) its own copy too, so which surfaces are painted is unchanged. In game the outline stays.
func _drop_ink_outlines() -> void:
	var ink: Material = ToonStyle.model_outline()
	for mi: MeshInstance3D in rig.meshes():
		if mi.mesh == null:
			continue
		var copied: Mesh = null
		for i: int in mi.mesh.get_surface_count():
			var own: Material = mi.mesh.surface_get_material(i)
			if own != null and own.next_pass == ink:
				if copied == null:
					copied = mi.mesh.duplicate() as Mesh
				copied.surface_set_material(i, _without_outline(own))
			var shown: Material = mi.get_surface_override_material(i)
			if shown != null and shown.next_pass == ink:
				mi.set_surface_override_material(i, _without_outline(shown))
		if copied != null:
			mi.mesh = copied


func _without_outline(mat: Material) -> Material:
	var out: Material = mat.duplicate()
	out.next_pass = null
	return out


## The full-screen lab: the room, its environment, the camera at views.hub with the ink pass, a
## key light on the pod, and the stand-ins and the rig in a pivot standing in the pod.
func _build_room() -> void:
	room = LabRoom.new()
	_viewport.add_child(room)
	_viewport.add_child(LabRoom.make_environment())
	capsule = room.pod
	pivot = Node3D.new()
	pivot.name = "Pivot"
	room.pod_anchor.add_child(pivot)
	var height: float = Data.num(SHOP_FILE, KEY + "body_height_m")
	var radius: float = Data.num(SHOP_FILE, KEY + "body_radius_m")
	var capsule_mesh := CapsuleMesh.new()
	capsule_mesh.radius = radius
	capsule_mesh.height = height
	body = _part("Body", capsule_mesh, Vector3(0.0, height * LOOK_AT_FRACTION, 0.0))
	body.add_to_group(ShopRules.OUTFIT_GROUP)
	var visor_size: Array = Data.list(SHOP_FILE, KEY + "visor_size_m")
	var visor_box := BoxMesh.new()
	visor_box.size = Vector3(float(visor_size[0]), float(visor_size[1]), float(visor_size[2]))
	visor = _part("Visor", visor_box, Vector3(0.0, height * VISOR_HEIGHT_FRACTION, -radius))
	visor.set_meta(ShopRules.SLOT_META, ShopRules.ACCENT_SLOT)
	visor.add_to_group(ShopRules.OUTFIT_GROUP)
	var gun_size: Array = Data.list(SHOP_FILE, KEY + "gun_size_m")
	var gun_box := BoxMesh.new()
	gun_box.size = Vector3(float(gun_size[0]), float(gun_size[1]), float(gun_size[2]))
	gun = _part("Gun", gun_box, Vector3(radius * GUN_SIDE_FRACTION, height * GUN_HEIGHT_FRACTION, -radius - float(gun_size[2]) * GUN_FORWARD_FRACTION))
	gun.add_to_group(ShopRules.WEAPON_GROUP)
	for part: MeshInstance3D in [body, visor, gun]:
		part.visible = false
	camera = Camera3D.new()
	camera.name = "Camera"
	_viewport.add_child(camera)
	LabRoom.frame_camera(camera, HUB_VIEW)
	view = HUB_VIEW
	_look_point = LabRoom.view_shot(HUB_VIEW)["look_at"]
	camera.current = true
	slime = LabSlime.new()
	room.add_child(slime)
	if InkPost.available():
		camera.add_child(InkPost.new())
	var key := OmniLight3D.new()
	key.name = "PodKey"
	key.light_energy = Data.num(SHOP_FILE, KEY + "room_key_energy")
	key.omni_range = Data.num(SHOP_FILE, KEY + "room_key_range_m")
	key.position = room.pod.position + CharacterRig._vec(Data.floats(SHOP_FILE, KEY + "room_key_offset_m"))
	_viewport.add_child(key)
	_apply_colors()


func _build_capsule() -> void:
	capsule = Node3D.new()
	capsule.name = "Capsule"
	_viewport.add_child(capsule)
	var radius: float = _cap("radius_m")
	var height: float = _cap("height_m")
	var base_h: float = _cap("base_height_m")
	var cap_h: float = _cap("cap_height_m")
	var ring_h: float = _cap("ring_height_m")
	var rim: float = _cap("rim_m")
	_glass_material = ShaderMaterial.new()
	_glass_material.shader = load(GLASS_SHADER_PATH) as Shader
	for entry: Variant in Data.section(SHOP_FILE, CAPSULE_KEY + "glass").keys():
		var key: String = str(entry)
		if not key.begins_with(PRIVATE_KEY_PREFIX):
			_glass_material.set_shader_parameter(StringName(key), Data.num(SHOP_FILE, CAPSULE_KEY + "glass." + key))
	_ring_material = ShaderMaterial.new()
	_ring_material.shader = load(RING_SHADER_PATH) as Shader
	_steel_material = StandardMaterial3D.new()
	_steel_material.metallic = _cap("steel_metallic")
	_steel_material.roughness = _cap("steel_roughness")
	var glass := CylinderMesh.new()
	glass.top_radius = radius
	glass.bottom_radius = radius
	glass.height = height
	glass.cap_top = false
	glass.cap_bottom = false
	_capsule_part("Glass", glass, height * 0.5, _glass_material)
	# The plinth under the glass and the lid over it, each with a hazard band.
	_capsule_part("Base", _disc(radius + rim, radius + rim * PLINTH_FLARE, base_h), -base_h * 0.5, _steel_material)
	_capsule_part("BaseRing", _disc(radius + rim * BAND_PROUD, radius + rim * BAND_PROUD, ring_h), -ring_h * 0.5 - base_h * BASE_BAND_DROP, _ring_material)
	_capsule_part("Cap", _disc(radius + rim * LID_TOP, radius + rim, cap_h), height + cap_h * 0.5, _steel_material)
	_capsule_part("CapRing", _disc(radius + rim * LID_BAND, radius + rim * LID_BAND, ring_h), height + cap_h * LID_BAND_RISE, _ring_material)
	_glow = OmniLight3D.new()
	_glow.name = "Glow"
	_glow.light_energy = _cap("glow_energy")
	_glow.omni_range = _cap("glow_range_m")
	_glow.position = Vector3(0.0, _cap("glow_height_m"), 0.0)
	capsule.add_child(_glow)
	var floor_glow := OmniLight3D.new()
	floor_glow.name = "FloorGlow"
	floor_glow.light_energy = _cap("floor_glow_energy")
	floor_glow.omni_range = radius * FLOOR_LIGHT_REACH
	floor_glow.position = Vector3(0.0, radius * FLOOR_LIGHT_HEIGHT, 0.0)
	capsule.add_child(floor_glow)
	_apply_colors()


func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED and capsule != null:
		_apply_colors()


func _apply_colors() -> void:
	if room_mode:
		room.apply_colors(UiTheme.color("code"), UiTheme.color("slime"))
		if slime != null:
			slime.apply_color(UiTheme.color(Data.text(LabSlime.DATA_FILE, LabSlime.KEY + "color_key")))
		return
	_glass_material.set_shader_parameter(&"glass_color", UiTheme.color("slime"))
	_glass_material.set_shader_parameter(&"code_color", UiTheme.color("code"))
	_ring_material.set_shader_parameter(&"stripe_color", UiTheme.color("hazard"))
	_ring_material.set_shader_parameter(&"dark_color", UiTheme.color("hazard_dark"))
	_steel_material.albedo_color = UiTheme.color("steel")
	for light: Node in capsule.get_children():
		if light is OmniLight3D:
			(light as OmniLight3D).light_color = UiTheme.color("slime")


func _cap(key: String) -> float:
	return Data.num(SHOP_FILE, CAPSULE_KEY + key)


func _disc(top: float, bottom: float, height: float) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	return mesh


func _capsule_part(part_name: String, mesh: Mesh, y: float, mat: Material) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.name = part_name
	part.mesh = mesh
	part.material_override = mat
	part.position.y = y
	capsule.add_child(part)
	return part


## The colour a part wears now (tests): its first surface's albedo.
static func part_color(part: MeshInstance3D) -> Color:
	var mat := part.get_active_material(0) as BaseMaterial3D
	return mat.albedo_color if mat != null else Color.BLACK


func _part(part_name: String, mesh: Mesh, at: Vector3) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.name = part_name
	part.mesh = mesh
	part.position = at
	pivot.add_child(part)
	return part
