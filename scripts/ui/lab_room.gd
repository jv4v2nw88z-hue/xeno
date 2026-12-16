class_name LabRoom
extends Node3D
## The derelict lab behind the hub and the title (docs/references/hub-reference.jpg,
## docs/art-direction.md "Menu backdrop"): a rusty panelled room with ceiling beams and pipes,
## cable bundles sagging from the ceiling, old CRT monitors and wall panels running green code,
## server racks with blinking lights, terminal desks, crates and barrels, and the hexagonal glass
## pod the hub's character stands in. Built from data/lab.json at _ready (or build()).
##
## Every stand-in is a box or cylinder in a flat paint (cel-shaded, grimed by a triplanar noise).
## A kind listed in data/lab.json "models" swaps to its Meshy GLB when that file exists: the GLB is
## fitted into the row's size box and keeps its own painted colours (docs/meshy-prompts/lab-room.md).
## With `collide` every piece gets a static body on layer 1, so the title's lidar can paint it.
## The comic ink look comes from InkPost on the camera that films it.

const DATA_FILE: String = "lab"
## Physics layer bit of the world (layer 1).
const WORLD_LAYER_BIT: int = 1
const SCREEN_SHADER_PATH: String = "res://shaders/lab_screen.gdshader"
const GLASS_SHADER_PATH: String = "res://shaders/lab_pod_glass.gdshader"
const RING_SHADER_PATH: String = "res://shaders/ui_hazard_ring.gdshader"
## Meta on each piece's root: its row id, its kind, and whether its Meshy model was used.
const PIECE_META: StringName = &"lab_piece"
const KIND_META: StringName = &"lab_kind"
const MESHY_META: StringName = &"lab_meshy"
const POD_ID: String = "pod"
## A hexagon has six sides.
const HEX_SIDES: int = 6
## Segments of a cable tube along its length and around it (shape, not tuning).
const CABLE_SEGMENTS: int = 20
const CABLE_SIDES: int = 6
## Keys such as "_doc" are notes, not values.
const PRIVATE_KEY_PREFIX: String = "_"
## Shape constants of the stand-ins (framing, not tuning): the CRT's screen inset and tube depth,
## the rack's light rows, the desk's legs and keyboard.
const CRT_SCREEN_FRACTION: Vector2 = Vector2(0.78, 0.72)
const CRT_TUBE_FRACTION: float = 0.55
const RACK_LIGHT_ROWS: int = 9
const RACK_LIGHT_SIZE: float = 0.035
const DESK_TOP_M: float = 0.06
const DESK_LEG_M: float = 0.07
const KEYBOARD_SIZE: Vector3 = Vector3(0.48, 0.03, 0.17)
const SCREEN_FRAME_M: float = 0.06
## How far a screen or a light sits proud of its face, and the rack door's thickness.
const SCREEN_LIFT_M: float = 0.006
const RACK_DOOR_M: float = 0.03

## Whether every piece gets collision (the title's lidar needs it; the hub does not).
var collide: bool = false
## Row id -> piece root (pieces, screens, the pod).
var pieces: Dictionary = {}
## The pod's root, its glass, and where the character stands in it.
var pod: Node3D
var pod_glass: MeshInstance3D
var pod_anchor: Node3D
## Every code screen material (the theme recolours them).
var screens: Array[ShaderMaterial] = []

var _paints: Dictionary = {}
var _grime_texture: NoiseTexture2D
var _built: bool = false


func _init(with_collision: bool = false) -> void:
	name = "LabRoom"
	collide = with_collision


func _ready() -> void:
	build()


## Builds the room once (safe to call before it is in the tree).
func build() -> void:
	if _built:
		return
	_built = true
	_build_paints()
	_build_shell()
	for entry: Variant in Data.list(DATA_FILE, "pieces"):
		add_piece(entry as Dictionary)
	for entry: Variant in Data.list(DATA_FILE, "cables"):
		_build_cable(entry as Dictionary)
	_build_pod()
	for entry: Variant in Data.list(DATA_FILE, "lights"):
		_build_light(entry as Dictionary)


## The piece built from row `id`, or null.
func piece(id: String) -> Node3D:
	return pieces.get(id, null) as Node3D


## Whether row `id` shows its Meshy model.
func uses_meshy(id: String) -> bool:
	var node: Node3D = piece(id)
	return node != null and bool(node.get_meta(MESHY_META, false))


## The Meshy GLB path for a kind ("" when it has none).
static func model_path(kind: String) -> String:
	if not Data.has_value(DATA_FILE, "models." + kind):
		return ""
	return Data.text(DATA_FILE, "models." + kind)


## A WorldEnvironment for a lab view: dark background, green-grey fog, glow on the screens.
static func make_environment() -> WorldEnvironment:
	var e: String = "environment."
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Data.color(DATA_FILE, e + "background")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Data.color(DATA_FILE, e + "ambient_color")
	env.ambient_light_energy = Data.num(DATA_FILE, e + "ambient_energy")
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.fog_enabled = true
	env.fog_light_color = Data.color(DATA_FILE, e + "fog_color")
	env.fog_density = Data.num(DATA_FILE, e + "fog_density")
	env.fog_height = Data.num(DATA_FILE, e + "fog_height_m")
	env.fog_height_density = Data.num(DATA_FILE, e + "fog_height_density")
	env.glow_enabled = true
	env.glow_intensity = Data.num(DATA_FILE, e + "glow_intensity")
	env.glow_bloom = Data.num(DATA_FILE, e + "glow_bloom")
	env.glow_hdr_threshold = Data.num(DATA_FILE, e + "glow_threshold")
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.adjustment_enabled = true
	env.adjustment_saturation = Data.num(DATA_FILE, e + "adjust_saturation")
	env.adjustment_contrast = Data.num(DATA_FILE, e + "adjust_contrast")
	env.adjustment_brightness = Data.num(DATA_FILE, e + "adjust_brightness")
	var holder := WorldEnvironment.new()
	holder.name = "Environment"
	holder.environment = env
	return holder


## Places `camera` at view `view` ("hub" or "title") of data/lab.json views.
static func frame_camera(camera: Camera3D, view: String) -> void:
	var shot: Dictionary = view_shot(view)
	camera.fov = shot["fov_deg"]
	camera.position = shot["position"]
	if camera.is_inside_tree():
		camera.look_at(shot["look_at"], Vector3.UP)
	else:
		camera.basis = Basis.looking_at(shot["look_at"] - camera.position, Vector3.UP)


## View `view` of data/lab.json views: {position: Vector3, look_at: Vector3, fov_deg: float}.
static func view_shot(view: String) -> Dictionary:
	var k: String = "views." + view + "."
	return {
		"position": _vec(Data.floats(DATA_FILE, k + "position")),
		"look_at": _vec(Data.floats(DATA_FILE, k + "look_at")),
		"fov_deg": Data.num(DATA_FILE, k + "fov_deg"),
	}


## Recolours the code screens and the pod glass with the theme (sensor palettes).
func apply_colors(code: Color, slime: Color) -> void:
	for mat: ShaderMaterial in screens:
		mat.set_shader_parameter(&"code_color", code)
	if pod_glass != null:
		var glass := pod_glass.material_override as ShaderMaterial
		glass.set_shader_parameter(&"glass_color", slime)
		glass.set_shader_parameter(&"code_color", code)


# --- materials --------------------------------------------------------------------------------

func _build_paints() -> void:
	var g: String = "grime."
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.fractal_octaves = 5
	noise.frequency = 0.012
	var ramp := Gradient.new()
	var amount: float = Data.num(DATA_FILE, g + "amount")
	var light: Color = Data.color(DATA_FILE, g + "light_color")
	ramp.set_color(0, Data.color(DATA_FILE, g + "dark_color").lerp(light, 1.0 - amount))
	ramp.set_color(1, light)
	ramp.add_point(0.62, light)
	ramp.add_point(0.74, Data.color(DATA_FILE, g + "rust_color").lerp(light, 1.0 - amount))
	ramp.add_point(0.8, light)
	_grime_texture = NoiseTexture2D.new()
	_grime_texture.width = Data.integer(DATA_FILE, g + "size_px")
	_grime_texture.height = _grime_texture.width
	_grime_texture.seamless = true
	_grime_texture.noise = noise
	_grime_texture.color_ramp = ramp
	var section: Dictionary = Data.section(DATA_FILE, "paint")
	for entry: Variant in section.keys():
		var key: String = str(entry)
		if not key.begins_with(PRIVATE_KEY_PREFIX):
			_paints[key] = _paint_material(Data.color(DATA_FILE, "paint." + key))


func _paint_material(albedo: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = albedo
	mat.albedo_texture = _grime_texture
	mat.uv1_triplanar = true
	var scale: float = Data.num(DATA_FILE, "grime.scale")
	mat.uv1_scale = Vector3(scale, scale, scale)
	mat.roughness = Data.num(DATA_FILE, "paint_roughness")
	mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	mat.specular_mode = BaseMaterial3D.SPECULAR_TOON
	if not InkPost.available():
		mat.next_pass = ToonStyle.model_outline()
	return mat


func _paint(key: String) -> Material:
	return _paints.get(key, _paints.get("wall")) as Material


func _glow_material(color: Color, energy: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = energy
	return mat


func _screen_material(seed: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = load(SCREEN_SHADER_PATH) as Shader
	var s: String = "screen."
	for key: String in ["columns", "rows", "speed", "energy", "scanlines", "flicker"]:
		mat.set_shader_parameter(StringName(key), Data.num(DATA_FILE, s + key))
	mat.set_shader_parameter(&"code_color", Data.color(DATA_FILE, s + "color"))
	mat.set_shader_parameter(&"back_color", Data.color(DATA_FILE, s + "back_color"))
	mat.set_shader_parameter(&"seed", seed)
	screens.append(mat)
	return mat


# --- the room's shell -------------------------------------------------------------------------

## Floor, ceiling, three walls of rusty panels, ceiling beams and wall ribs.
func _build_shell() -> void:
	var s: String = "shell."
	var c: Vector3 = _vec(Data.floats(DATA_FILE, s + "center"))
	var w: float = Data.num(DATA_FILE, s + "width_m")
	var d: float = Data.num(DATA_FILE, s + "depth_m")
	var h: float = Data.num(DATA_FILE, s + "height_m")
	var t: float = Data.num(DATA_FILE, s + "wall_thick_m")
	var shell := Node3D.new()
	shell.name = "Shell"
	add_child(shell)
	_add_box(shell, "Floor", Vector3(w, t, d), c + Vector3(0.0, -t * 0.5, 0.0), "floor")
	_add_box(shell, "Ceiling", Vector3(w, t, d), c + Vector3(0.0, h + t * 0.5, 0.0), "ceiling")
	var back_z: float = c.z + d * 0.5
	var left_x: float = c.x + w * 0.5
	var right_x: float = c.x - w * 0.5
	_add_box(shell, "BackWall", Vector3(w, h, t), Vector3(c.x, h * 0.5, back_z + t * 0.5), "wall")
	_add_box(shell, "LeftWall", Vector3(t, h, d), Vector3(left_x + t * 0.5, h * 0.5, c.z), "wall")
	_add_box(shell, "RightWall", Vector3(t, h, d), Vector3(right_x - t * 0.5, h * 0.5, c.z), "wall")
	# Panels proud of each wall: a grid of plates with gaps between, every Nth one rusty.
	var panel: float = Data.num(DATA_FILE, s + "panel_m")
	var gap: float = Data.num(DATA_FILE, s + "panel_gap_m")
	var proud: float = Data.num(DATA_FILE, s + "panel_proud_m")
	var rust_every: int = Data.integer(DATA_FILE, s + "panel_rust_every")
	var rows: int = maxi(1, int(h / panel))
	var cols_back: int = maxi(1, int(w / panel))
	var cols_side: int = maxi(1, int(d / panel))
	var ph: float = h / float(rows)
	var index: int = 0
	for r: int in rows:
		var y: float = ph * (float(r) + 0.5)
		var pw: float = w / float(cols_back)
		for i: int in cols_back:
			var x: float = right_x + pw * (float(i) + 0.5)
			_add_box(shell, "BackPanel%d_%d" % [r, i], Vector3(pw - gap, ph - gap, proud), Vector3(x, y, back_z - proud * 0.5), _panel_paint(index, rust_every))
			index += 1
		var pd: float = d / float(cols_side)
		for i: int in cols_side:
			var z: float = c.z - d * 0.5 + pd * (float(i) + 0.5)
			_add_box(shell, "LeftPanel%d_%d" % [r, i], Vector3(proud, ph - gap, pd - gap), Vector3(left_x - proud * 0.5, y, z), _panel_paint(index, rust_every))
			index += 1
			_add_box(shell, "RightPanel%d_%d" % [r, i], Vector3(proud, ph - gap, pd - gap), Vector3(right_x + proud * 0.5, y, z), _panel_paint(index + 1, rust_every))
			index += 1
	# Ceiling beams across the room, and ribs up the walls.
	var beam: PackedFloat32Array = Data.floats(DATA_FILE, s + "beam_size_m")
	var every: float = Data.num(DATA_FILE, s + "beam_every_m")
	var z0: float = c.z - d * 0.5
	var n: int = int(d / every)
	for i: int in n + 1:
		_add_box(shell, "Beam%d" % i, Vector3(w, beam[1], beam[0]), Vector3(c.x, h - beam[1] * 0.5, z0 + every * float(i)), "beam")
	var rib: PackedFloat32Array = Data.floats(DATA_FILE, s + "rib_size_m")
	var rib_every: float = Data.num(DATA_FILE, s + "rib_every_m")
	for i: int in int(w / rib_every) + 1:
		_add_box(shell, "BackRib%d" % i, Vector3(rib[0], h, rib[1]), Vector3(right_x + rib_every * float(i), h * 0.5, back_z - rib[1] * 0.5), "beam")
	for i: int in int(d / rib_every) + 1:
		var z: float = z0 + rib_every * float(i)
		_add_box(shell, "LeftRib%d" % i, Vector3(rib[1], h, rib[0]), Vector3(left_x - rib[1] * 0.5, h * 0.5, z), "beam")
		_add_box(shell, "RightRib%d" % i, Vector3(rib[1], h, rib[0]), Vector3(right_x + rib[1] * 0.5, h * 0.5, z), "beam")


func _panel_paint(index: int, rust_every: int) -> String:
	return "rust" if index % rust_every == 0 else "wall_panel"


# --- pieces -----------------------------------------------------------------------------------

## Builds one data/lab.json pieces row (format in its _doc) and returns its root, or null. Public
## so tests can try a row whose Meshy model exists.
func add_piece(row: Dictionary, model_override: String = "") -> Node3D:
	var id: String = str(row.get("id", ""))
	var kind: String = str(row.get("kind", "box"))
	var paint: String = str(row.get("paint", "steel"))
	var root := Node3D.new()
	root.name = id
	root.set_meta(PIECE_META, id)
	root.set_meta(KIND_META, kind)
	add_child(root)
	pieces[id] = root
	if kind == "pipe":
		_build_pipe(root, row, paint)
		return root
	root.position = _vec(row.get("pos", [0.0, 0.0, 0.0]) as Array)
	root.rotation.y = deg_to_rad(float(row.get("yaw_deg", 0.0)))
	var size: Vector3 = _row_size(row)
	var model: String = model_override if not model_override.is_empty() else model_path(kind)
	var use_meshy: bool = not model.is_empty() and ResourceLoader.exists(model)
	root.set_meta(MESHY_META, use_meshy)
	if use_meshy:
		_fit_model(root, model, size)
		if kind == "crt":
			_add_crt_screen(root, size)
		return root
	match kind:
		"crt":
			_build_crt(root, size)
		"rack":
			_build_rack(root, size)
		"desk":
			_build_desk(root, size, paint)
		"screen":
			_build_screen(root, size)
		"barrel":
			_build_barrel(root, row, paint)
		_:
			_add_box(root, "Body", size, Vector3(0.0, size.y * 0.5, 0.0), paint)
	return root


func _row_size(row: Dictionary) -> Vector3:
	if row.has("size"):
		return _vec(row["size"] as Array)
	if row.has("cylinder"):
		var rh: Array = row["cylinder"] as Array
		return Vector3(float(rh[0]) * 2.0, float(rh[1]), float(rh[0]) * 2.0)
	return Vector3.ONE


## A Meshy GLB scaled so its largest side matches the row's, standing on the floor at the root.
func _fit_model(root: Node3D, path: String, size: Vector3) -> void:
	var model := (load(path) as PackedScene).instantiate() as Node3D
	model.name = "Model"
	root.add_child(model)
	var meshes: Array[MeshInstance3D] = _meshes_under(model)
	var box := AABB()
	var first: bool = true
	for mi: MeshInstance3D in meshes:
		if mi.mesh == null:
			continue
		var b: AABB = model.global_transform.affine_inverse() * mi.global_transform * mi.get_aabb() if mi.is_inside_tree() else mi.transform * mi.get_aabb()
		box = b if first else box.merge(b)
		first = false
	var longest: float = maxf(box.size.x, maxf(box.size.y, box.size.z))
	var want: float = maxf(size.x, maxf(size.y, size.z))
	var k: float = want / longest if longest > 0.0 else 1.0
	model.scale = Vector3.ONE * k
	model.position = Vector3(-box.get_center().x * k, -box.position.y * k, -box.get_center().z * k)
	ToonStyle.toonify_meshes(meshes)
	if collide:
		for mi: MeshInstance3D in meshes:
			if mi.mesh != null:
				mi.create_trimesh_collision()


## An old CRT: a chunky bezel box, a deeper tube behind, and a glowing code screen on its face.
## A piece's front is its +Z: yaw 180 turns it to face the camera, which looks down +Z.
func _build_crt(root: Node3D, size: Vector3) -> void:
	_add_box(root, "Bezel", Vector3(size.x, size.y, size.z * (1.0 - CRT_TUBE_FRACTION)), Vector3(0.0, size.y * 0.5, size.z * CRT_TUBE_FRACTION * 0.5), "bezel")
	_add_box(root, "Tube", Vector3(size.x * 0.75, size.y * 0.8, size.z * CRT_TUBE_FRACTION), Vector3(0.0, size.y * 0.45, -size.z * (1.0 - CRT_TUBE_FRACTION) * 0.5), "steel_dark")
	_add_crt_screen(root, size)


## The glowing code screen on a monitor's front face (the stand-in's, or a Meshy CRT's dark glass).
func _add_crt_screen(root: Node3D, size: Vector3) -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(size.x * CRT_SCREEN_FRACTION.x, size.y * CRT_SCREEN_FRACTION.y)
	var screen := MeshInstance3D.new()
	screen.name = "Screen"
	screen.mesh = quad
	screen.material_override = _screen_material(float(pieces.size()))
	screen.position = Vector3(0.0, size.y * 0.52, size.z * 0.5 + SCREEN_LIFT_M)
	root.add_child(screen)


## A flat code panel on a wall in a thin steel frame.
func _build_screen(root: Node3D, size: Vector3) -> void:
	_add_box(root, "Frame", Vector3(size.x + SCREEN_FRAME_M * 2.0, size.y + SCREEN_FRAME_M * 2.0, size.z), Vector3(0.0, 0.0, 0.0), "steel_dark")
	var quad := QuadMesh.new()
	quad.size = Vector2(size.x, size.y)
	var screen := MeshInstance3D.new()
	screen.name = "Screen"
	screen.mesh = quad
	screen.material_override = _screen_material(float(pieces.size()) * 3.1)
	screen.position = Vector3(0.0, 0.0, size.z * 0.5 + SCREEN_LIFT_M)
	root.add_child(screen)


## A server rack: a dark cabinet with rows of small blinking lights on its face.
func _build_rack(root: Node3D, size: Vector3) -> void:
	_add_box(root, "Cabinet", size, Vector3(0.0, size.y * 0.5, 0.0), "rack")
	_add_box(root, "Door", Vector3(size.x * 0.86, size.y * 0.9, RACK_DOOR_M), Vector3(0.0, size.y * 0.5, size.z * 0.5 + RACK_DOOR_M * 0.5), "steel_dark")
	var lights := MultiMeshInstance3D.new()
	lights.name = "Lights"
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var dot := BoxMesh.new()
	dot.size = Vector3(RACK_LIGHT_SIZE, RACK_LIGHT_SIZE, 0.01)
	mm.mesh = dot
	var per_row: int = 4
	mm.instance_count = RACK_LIGHT_ROWS * per_row
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(root.name)
	var green: Color = Data.color(DATA_FILE, "screen.color")
	var amber: Color = Data.color(DATA_FILE, "paint.hazard")
	for r: int in RACK_LIGHT_ROWS:
		for i: int in per_row:
			var k: int = r * per_row + i
			var x: float = (float(i) - 1.5) * size.x * 0.12 + size.x * 0.18
			var y: float = size.y * (0.15 + 0.75 * float(r) / float(RACK_LIGHT_ROWS))
			mm.set_instance_transform(k, Transform3D(Basis(), Vector3(x, y, size.z * 0.5 + RACK_DOOR_M + SCREEN_LIFT_M)))
			var on: bool = rng.randf() < 0.6
			var col: Color = amber if rng.randf() < 0.15 else green
			mm.set_instance_color(k, col if on else col.darkened(0.85))
	lights.multimesh = mm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.emission_enabled = true
	mat.emission_energy_multiplier = Data.num(DATA_FILE, "screen.energy")
	lights.material_override = mat
	root.add_child(lights)


## A terminal desk: a top on four legs, with a keyboard.
func _build_desk(root: Node3D, size: Vector3, paint: String) -> void:
	_add_box(root, "Top", Vector3(size.x, DESK_TOP_M, size.z), Vector3(0.0, size.y - DESK_TOP_M * 0.5, 0.0), paint)
	for i: int in 4:
		var sx: float = 1.0 if i % 2 == 0 else -1.0
		var sz: float = 1.0 if i < 2 else -1.0
		_add_box(root, "Leg%d" % i, Vector3(DESK_LEG_M, size.y - DESK_TOP_M, DESK_LEG_M),
			Vector3(sx * (size.x * 0.5 - DESK_LEG_M), (size.y - DESK_TOP_M) * 0.5, sz * (size.z * 0.5 - DESK_LEG_M)), "steel_dark")
	_add_box(root, "Modesty", Vector3(size.x * 0.95, size.y * 0.55, 0.03), Vector3(0.0, size.y * 0.55, -size.z * 0.45), paint)
	_add_box(root, "Keyboard", KEYBOARD_SIZE, Vector3(0.0, size.y + KEYBOARD_SIZE.y * 0.5, size.z * 0.25), "bezel")


func _build_barrel(root: Node3D, row: Dictionary, paint: String) -> void:
	var rh: Array = row["cylinder"] as Array
	var r: float = float(rh[0])
	var h: float = float(rh[1])
	_add_cylinder(root, "Body", r, h, Vector3(0.0, h * 0.5, 0.0), paint, 12)
	for f: float in [0.2, 0.8]:
		_add_cylinder(root, "Hoop%d" % int(f * 10.0), r * 1.04, h * 0.05, Vector3(0.0, h * f, 0.0), "steel_dark", 12)


## A pipe: a cylinder from row "from" to row "to", with collars at both ends.
func _build_pipe(root: Node3D, row: Dictionary, paint: String) -> void:
	var a: Vector3 = _vec(row["from"] as Array)
	var b: Vector3 = _vec(row["to"] as Array)
	var r: float = float(row.get("radius_m", 0.1))
	root.position = (a + b) * 0.5
	var body: Node3D = _add_cylinder(root, "Body", r, a.distance_to(b), Vector3.ZERO, paint, 10)
	var dir: Vector3 = (b - a).normalized()
	body.basis = _basis_along(dir)
	root.set_meta(MESHY_META, false)


## Turns +Y (a cylinder's axis) to `dir`.
static func _basis_along(dir: Vector3) -> Basis:
	var up: Vector3 = Vector3.UP
	if absf(dir.dot(up)) > 0.999:
		return Basis() if dir.y > 0.0 else Basis(Vector3.RIGHT, PI)
	var axis: Vector3 = up.cross(dir).normalized()
	return Basis(axis, up.angle_to(dir))


# --- cables -----------------------------------------------------------------------------------

## A hanging bundle: `strands` tubes along a sagging curve (a parabola sag_m deep at the middle),
## spread sideways; on the floor (sag 0, wiggle_m) a snaking line instead.
func _build_cable(row: Dictionary) -> void:
	var id: String = str(row.get("id", ""))
	var a: Vector3 = _vec(row["from"] as Array)
	var b: Vector3 = _vec(row["to"] as Array)
	var sag: float = float(row.get("sag_m", 0.0))
	var wiggle: float = float(row.get("wiggle_m", 0.0))
	var radius: float = float(row.get("radius_m", 0.03))
	var strands: int = int(row.get("strands", 1))
	var spread: float = float(row.get("spread_m", 0.08))
	var side: Vector3 = (b - a).cross(Vector3.UP).normalized()
	if side.length_squared() < 0.5:
		side = Vector3.RIGHT
	var root := Node3D.new()
	root.name = id
	root.set_meta(PIECE_META, id)
	root.set_meta(KIND_META, "cable")
	add_child(root)
	pieces[id] = root
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(id)
	for s: int in strands:
		var offset: float = (float(s) - float(strands - 1) * 0.5) * spread
		var extra_sag: float = rng.randf_range(-0.15, 0.25) * absf(sag)
		var phase: float = rng.randf() * TAU
		var path := PackedVector3Array()
		for i: int in CABLE_SEGMENTS + 1:
			var t: float = float(i) / float(CABLE_SEGMENTS)
			var p: Vector3 = a.lerp(b, t) + side * offset
			p.y -= (sag + extra_sag) * 4.0 * t * (1.0 - t)
			if wiggle > 0.0:
				p += side * sin(t * TAU * 1.5 + phase) * wiggle * sin(t * PI)
			path.append(p)
		_tube(st, path, radius * rng.randf_range(0.8, 1.2))
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = "Strands"
	mi.mesh = st.commit()
	mi.material_override = _paint("cable")
	root.add_child(mi)
	if collide:
		mi.create_trimesh_collision()


## Appends a tube of CABLE_SIDES sides along `path` to `st`.
func _tube(st: SurfaceTool, path: PackedVector3Array, radius: float) -> void:
	var rings: Array[PackedVector3Array] = []
	for i: int in path.size():
		var fwd: Vector3 = (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
		var right: Vector3 = fwd.cross(Vector3.UP)
		if right.length_squared() < 0.01:
			right = fwd.cross(Vector3.FORWARD)
		right = right.normalized()
		var up: Vector3 = right.cross(fwd).normalized()
		var ring := PackedVector3Array()
		for k: int in CABLE_SIDES:
			var ang: float = TAU * float(k) / float(CABLE_SIDES)
			ring.append(path[i] + (right * cos(ang) + up * sin(ang)) * radius)
		rings.append(ring)
	for i: int in rings.size() - 1:
		for k: int in CABLE_SIDES:
			var k2: int = (k + 1) % CABLE_SIDES
			st.add_vertex(rings[i][k])
			st.add_vertex(rings[i + 1][k])
			st.add_vertex(rings[i][k2])
			st.add_vertex(rings[i][k2])
			st.add_vertex(rings[i + 1][k])
			st.add_vertex(rings[i + 1][k2])


# --- the pod ----------------------------------------------------------------------------------

## The hexagonal glass chamber (pod.*): bolted plinth and lid with hazard bands, corner posts,
## a step, holo rings and green lights. pod_anchor is where the character stands.
func _build_pod() -> void:
	var p: String = "pod."
	pod = Node3D.new()
	pod.name = "Pod"
	pod.set_meta(PIECE_META, POD_ID)
	pod.set_meta(KIND_META, POD_ID)
	pod.position = _vec(Data.floats(DATA_FILE, p + "pos"))
	pod.rotation.y = deg_to_rad(Data.num(DATA_FILE, p + "yaw_deg"))
	add_child(pod)
	pieces[POD_ID] = pod
	var r: float = Data.num(DATA_FILE, p + "radius_m")
	var gh: float = Data.num(DATA_FILE, p + "glass_height_m")
	var bh: float = Data.num(DATA_FILE, p + "base_height_m")
	var ch: float = Data.num(DATA_FILE, p + "cap_height_m")
	var rim: float = Data.num(DATA_FILE, p + "rim_m")
	var post: float = Data.num(DATA_FILE, p + "post_m")
	var band: float = Data.num(DATA_FILE, p + "band_height_m")
	var step: float = Data.num(DATA_FILE, p + "step_m")
	var model: String = model_path(POD_ID)
	var use_meshy: bool = not model.is_empty() and ResourceLoader.exists(model)
	pod.set_meta(MESHY_META, use_meshy)
	var ring_mat := ShaderMaterial.new()
	ring_mat.shader = load(RING_SHADER_PATH) as Shader
	ring_mat.set_shader_parameter(&"stripe_color", Data.color(DATA_FILE, "paint.hazard"))
	ring_mat.set_shader_parameter(&"dark_color", Data.color(DATA_FILE, "paint.cable"))
	if use_meshy:
		_fit_model(pod, model, Vector3((r + rim) * 2.0, bh + gh + ch, (r + rim) * 2.0))
	else:
		# Step, plinth, hazard band, lid, its band, and six posts at the hexagon's corners.
		_add_cylinder(pod, "Step", r + rim * 2.0, step, Vector3(0.0, step * 0.5, 0.0), "steel_dark", HEX_SIDES)
		_add_cylinder(pod, "Base", r + rim, bh, Vector3(0.0, step + bh * 0.5, 0.0), "steel", HEX_SIDES)
		var base_band: MeshInstance3D = _add_cylinder(pod, "BaseBand", r + rim * 1.03, band, Vector3(0.0, step + bh * 0.55, 0.0), "steel", HEX_SIDES)
		base_band.material_override = ring_mat
		var top: float = step + bh + gh
		_add_cylinder(pod, "Cap", r + rim, ch, Vector3(0.0, top + ch * 0.5, 0.0), "steel", HEX_SIDES)
		var cap_band: MeshInstance3D = _add_cylinder(pod, "CapBand", r + rim * 1.03, band, Vector3(0.0, top + ch * 0.5, 0.0), "steel", HEX_SIDES)
		cap_band.material_override = ring_mat
		_add_cylinder(pod, "CapTop", (r + rim) * 0.7, ch * 0.35, Vector3(0.0, top + ch * 1.15, 0.0), "steel_dark", HEX_SIDES)
		for i: int in HEX_SIDES:
			var ang: float = TAU * float(i) / float(HEX_SIDES)
			var at := Vector3(sin(ang) * (r + post * 0.3), step + bh + gh * 0.5, cos(ang) * (r + post * 0.3))
			_add_box(pod, "Post%d" % i, Vector3(post, gh, post), at, "steel_dark")
		# Bolts round the plinth's top edge.
		for i: int in HEX_SIDES * 2:
			var ang: float = TAU * (float(i) + 0.5) / float(HEX_SIDES * 2)
			var at := Vector3(sin(ang) * (r + rim * 0.92), step + bh * 0.85, cos(ang) * (r + rim * 0.92))
			_add_cylinder(pod, "Bolt%d" % i, post * 0.3, post * 0.3, at, "steel_dark", HEX_SIDES)
	# The glass, always ours (it carries the code and the glow), a hexagonal tube.
	var glass_mesh := CylinderMesh.new()
	glass_mesh.top_radius = r
	glass_mesh.bottom_radius = r
	glass_mesh.height = gh
	glass_mesh.radial_segments = HEX_SIDES
	glass_mesh.rings = 1
	glass_mesh.cap_top = false
	glass_mesh.cap_bottom = false
	pod_glass = MeshInstance3D.new()
	pod_glass.name = "Glass"
	pod_glass.mesh = glass_mesh
	pod_glass.position.y = step + bh + gh * 0.5
	pod_glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var glass_mat := ShaderMaterial.new()
	glass_mat.shader = load(GLASS_SHADER_PATH) as Shader
	for entry: Variant in Data.section(DATA_FILE, p + "glass").keys():
		var key: String = str(entry)
		if not key.begins_with(PRIVATE_KEY_PREFIX):
			glass_mat.set_shader_parameter(StringName(key), Data.num(DATA_FILE, p + "glass." + key))
	glass_mat.set_shader_parameter(&"glass_color", Data.color(DATA_FILE, "screen.color"))
	glass_mat.set_shader_parameter(&"code_color", Data.color(DATA_FILE, "screen.color"))
	pod_glass.material_override = glass_mat
	pod.add_child(pod_glass)
	# Holo rings: thin glowing hoops inside the glass.
	var green: Color = Data.color(DATA_FILE, "screen.color")
	for entry: Variant in Data.list(DATA_FILE, p + "holo_rings"):
		var hr: Array = entry as Array
		var torus := TorusMesh.new()
		var ring_r: float = r * float(hr[1])
		var width: float = Data.num(DATA_FILE, p + "holo_width_m")
		torus.inner_radius = ring_r - width
		torus.outer_radius = ring_r + width
		torus.rings = 32
		torus.ring_segments = 6
		var holo := MeshInstance3D.new()
		holo.name = "Holo%d" % pod.get_child_count()
		holo.mesh = torus
		holo.material_override = _glow_material(green, Data.num(DATA_FILE, p + "holo_energy"))
		holo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holo.position.y = step + bh + float(hr[0])
		pod.add_child(holo)
	# A glowing lamp under the lid and lights in the glass.
	var lamp_mesh := CylinderMesh.new()
	lamp_mesh.top_radius = r * 0.85
	lamp_mesh.bottom_radius = r * 0.85
	lamp_mesh.height = 0.03
	lamp_mesh.radial_segments = HEX_SIDES
	var lamp := MeshInstance3D.new()
	lamp.name = "Lamp"
	lamp.mesh = lamp_mesh
	lamp.material_override = _glow_material(green, Data.num(DATA_FILE, p + "lamp_energy"))
	lamp.position.y = step + bh + gh - 0.02
	pod.add_child(lamp)
	var floor_lamp := MeshInstance3D.new()
	floor_lamp.name = "FloorLamp"
	floor_lamp.mesh = lamp_mesh
	floor_lamp.material_override = lamp.material_override
	floor_lamp.position.y = step + bh + 0.016
	pod.add_child(floor_lamp)
	var glow := OmniLight3D.new()
	glow.name = "Glow"
	glow.light_color = green
	glow.light_energy = Data.num(DATA_FILE, p + "glow_energy")
	glow.omni_range = Data.num(DATA_FILE, p + "glow_range_m")
	glow.position.y = step + bh + gh * 0.75
	pod.add_child(glow)
	var floor_glow := OmniLight3D.new()
	floor_glow.name = "FloorGlow"
	floor_glow.light_color = green
	floor_glow.light_energy = Data.num(DATA_FILE, p + "floor_glow_energy")
	floor_glow.omni_range = r * 2.5
	floor_glow.position.y = step + bh + 0.25
	pod.add_child(floor_glow)
	pod_anchor = Node3D.new()
	pod_anchor.name = "Anchor"
	pod_anchor.position.y = step + bh
	pod.add_child(pod_anchor)


func _build_light(row: Dictionary) -> void:
	var light := OmniLight3D.new()
	light.name = str(row.get("id", "Light"))
	light.position = _vec(row["pos"] as Array)
	light.light_color = Color.html(str(row.get("color", "#ffffff")))
	light.light_energy = float(row.get("energy", 1.0))
	light.omni_range = float(row.get("range_m", 4.0))
	light.shadow_enabled = bool(row.get("shadows", false))
	add_child(light)


# --- helpers ----------------------------------------------------------------------------------

func _add_box(parent: Node3D, node_name: String, size: Vector3, at: Vector3, paint: String) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var mi: MeshInstance3D = _add_mesh(parent, node_name, mesh, at, paint)
	if collide:
		var shape := BoxShape3D.new()
		shape.size = size
		_add_body(mi, shape)
	return mi


func _add_cylinder(parent: Node3D, node_name: String, radius: float, height: float, at: Vector3, paint: String, sides: int) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = sides
	mesh.rings = 1
	var mi: MeshInstance3D = _add_mesh(parent, node_name, mesh, at, paint)
	if collide:
		var shape := CylinderShape3D.new()
		shape.radius = radius
		shape.height = height
		_add_body(mi, shape)
	return mi


func _add_mesh(parent: Node3D, node_name: String, mesh: Mesh, at: Vector3, paint: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.position = at
	mi.material_override = _paint(paint)
	parent.add_child(mi)
	return mi


func _add_body(mi: MeshInstance3D, shape: Shape3D) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = WORLD_LAYER_BIT
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	mi.add_child(body)


func _meshes_under(node: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	if node is MeshInstance3D:
		out.append(node as MeshInstance3D)
	for child: Node in node.get_children():
		out.append_array(_meshes_under(child))
	return out


static func _vec(v: Variant) -> Vector3:
	if v is PackedFloat32Array:
		var p: PackedFloat32Array = v
		return Vector3(p[0], p[1], p[2])
	var a: Array = v as Array
	return Vector3(float(a[0]), float(a[1]), float(a[2]))
