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
## Sizes and colours: data/shop.json "preview".

const SHOP_FILE: String = "shop"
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
## Meta on the rig: the character it was built for.
const SHOWN_META: StringName = &"shown_character"

## The character shown and the meta it is dressed from (refresh() re-reads both).
var character: String = ""
var turn_deg_s: float = 0.0
var pivot: Node3D
var body: MeshInstance3D
var visor: MeshInstance3D
var gun: MeshInstance3D
## The character's model, rebuilt when the character changes (agent/weapon-models).
var rig: CharacterRig

var _viewport: SubViewport


func _ready() -> void:
	stretch = true
	var size_px: Array = Data.list(SHOP_FILE, KEY + "size_px")
	custom_minimum_size = Vector2(float(size_px[0]), float(size_px[1]))
	turn_deg_s = Data.num(SHOP_FILE, KEY + "turn_deg_s")
	_viewport = SubViewport.new()
	_viewport.name = "Viewport"
	_viewport.own_world_3d = true
	_viewport.transparent_bg = false
	_viewport.size = Vector2i(int(size_px[0]), int(size_px[1]))
	add_child(_viewport)
	var environment := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Data.color(SHOP_FILE, KEY + "background")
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
	var camera := Camera3D.new()
	var distance: float = Data.num(SHOP_FILE, KEY + "camera_distance_m")
	_viewport.add_child(camera)
	camera.position = Vector3(0.0, Data.num(SHOP_FILE, KEY + "camera_height_m"), -distance)
	camera.look_at(Vector3(0.0, height * LOOK_AT_FRACTION, 0.0))
	camera.fov = Data.num(SHOP_FILE, KEY + "camera_fov_deg")
	camera.current = true
	# A fill light by the camera, so metal finishes catch a highlight.
	var fill := OmniLight3D.new()
	fill.light_energy = Data.num(SHOP_FILE, KEY + "fill_light_energy")
	fill.omni_range = Data.num(SHOP_FILE, KEY + "fill_light_range_m")
	_viewport.add_child(fill)
	fill.position = camera.position
	refresh()


func _process(delta: float) -> void:
	if pivot != null:
		pivot.rotate_y(deg_to_rad(turn_deg_s) * delta)


## Shows `who` (default: GameState.selected_character) in their equipped outfit and skin.
func refresh(who: String = "") -> void:
	character = GameState.selected_character if who.is_empty() else who
	if pivot != null:
		ShopRules.apply_look(pivot, GameState.meta, character)
		_show_model()


func _show_model() -> void:
	if rig == null or rig.get_meta(SHOWN_META, "") != character:
		if rig != null:
			pivot.remove_child(rig)
			rig.queue_free()
		rig = CharacterRig.new()
		rig.name = "Rig"
		rig.set_meta(SHOWN_META, character)
		pivot.add_child(rig)
		var weapon: String = Data.text(CHARACTERS_FILE, character + ".starting_weapon")
		rig.build(PlayerAvatar._rig_id(character), weapon, CharacterRig._vec(Data.floats(CharacterRig.DATA_FILE, "default_mount_m")))
	rig.wear_look(ShopRules.look(GameState.meta, character))
	rig.set_silhouette(not CharacterUnlocks.is_unlocked(character))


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
