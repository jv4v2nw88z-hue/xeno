class_name TitleStage
extends SubViewportContainer
## The title screen's 3D backdrop (docs/title-scene.md): WARDEN-7 stands guard in a dark pump hall
## built from the level kit, lit by one flickering tube light behind him and a red warning beacon
## turning on the back wall. His lidar puck sweeps the room in green points, and every few seconds
## a pulse rings out from his head and paints the whole hall; a Drifter waiting in the far corner
## shows only as red points. The camera drifts slowly. Its own 3D world in a SubViewport, so it
## never touches a run's scene, groups or point cloud.
##
## Every piece is a row of data/title.json stage.pieces: a placeholder (a kit scene, or a box or
## cylinder) and, optionally, the Meshy model that replaces it (`meshy`). When that file exists it
## is used instead and gets collision from its own meshes, so swapping in a Meshy piece is dropping
## the GLB at the path the row names. Paint: placeholders take the row's flat paint colour
## (stage.paint) in the cel look (ToonStyle); a Meshy model keeps its own albedo, cel-shaded too.
## Rows marked `hidden` draw nothing and show only as lidar points (the Drifter); `points` "enemy"
## paints them red. `glow` lights a placeholder in one flat colour; a Meshy model ignores it and
## keeps its own painted colours (the stage's real lights do the glowing).
## Tuning: data/title.json "stage".

signal pulse_started()

const TITLE_FILE: String = "title"
const KEY: String = "stage."
const CHARACTERS_FILE: String = "characters"
## Physics layer bit the lidar rays hit (layer 1, world; every stage body is on it).
const WORLD_LAYER_BIT: int = 1
## Stage bodies whose lidar hits are enemy points.
const ENEMY_GROUP: StringName = &"title_enemy"
## Meta on each piece's root: its row id, and whether the Meshy model was used.
const PIECE_META: StringName = &"title_piece"
const MESHY_META: StringName = &"title_meshy"
const POINTS_ENEMY: String = "enemy"
## The camera's up, for look_at.
const UP: Vector3 = Vector3.UP
## The renderer that has no screen-space AA (the OpenGL screenshot tool runs on it).
const COMPATIBILITY_METHOD: String = "gl_compatibility"

var viewport: SubViewport
var world_root: Node3D
var camera: Camera3D
var rig: CharacterRig
var tube_light: OmniLight3D
var rim_light: OmniLight3D
var beacon_light: SpotLight3D
## The node the beacon's spot turns on (about its upright axis).
var beacon_spinner: Node3D
var lidar: TitleLidar
## Row id -> the piece's root node.
var pieces: Dictionary = {}
var pulse_count: int = 0
## Seconds since the stage started (camera drift, hum).
var time: float = 0.0
## True while the tube light is in a brownout (tests).
var brownout: bool = false

var _paints: Dictionary = {}
var _rng := RandomNumberGenerator.new()
var _camera_base: Vector3
var _look_base: Vector3
var _tube_energy: float
var _flicker_left: float = 0.0
var _brownout_left: float = 0.0
var _next_brownout: float = 0.0
var _next_pulse: float = 0.0
var _sweep_angle: float = 0.0
# The pulse in flight: rays cast so far, the front's age, and hits waiting for the front, filed in
# distance buckets so each frame writes only the buckets the front has just passed.
var _pulse_active: bool = false
var _pulse_cast: int = 0
var _pulse_age: float = 0.0
var _pulse_origin: Vector3
var _bucket_points: Array[PackedVector3Array] = []
var _bucket_types: Array[PackedByteArray] = []
var _next_bucket: int = 0


func _init() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func _ready() -> void:
	_rng.randomize()
	viewport = SubViewport.new()
	viewport.name = "Viewport"
	viewport.own_world_3d = true
	viewport.gui_disable_input = true
	viewport.handle_input_locally = false
	if Data.flag(TITLE_FILE, KEY + "fxaa") and RenderingServer.get_current_rendering_method() != COMPATIBILITY_METHOD:
		viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	add_child(viewport)
	world_root = Node3D.new()
	world_root.name = "Stage"
	viewport.add_child(world_root)
	_build_environment()
	_build_paints()
	_build_room()
	for entry: Variant in Data.list(TITLE_FILE, KEY + "pieces"):
		add_piece(entry as Dictionary)
	_build_warden()
	_build_lights()
	_build_camera()
	_build_lidar()
	_next_pulse = Data.num(TITLE_FILE, KEY + "lidar.pulse_first_s")
	_next_brownout = _rand_between("tube_light.brownout_every_s")


## The piece built from row `id`, or null.
func piece(id: String) -> Node3D:
	return pieces.get(id, null) as Node3D


## Whether row `id` shows its Meshy model (true) or its placeholder (false).
func uses_meshy(id: String) -> bool:
	var node: Node3D = piece(id)
	return node != null and bool(node.get_meta(MESHY_META, false))


## Starts a lidar pulse from WARDEN-7's head now (also called on its own every pulse_period_s).
func start_pulse() -> void:
	_pulse_active = true
	_pulse_cast = 0
	_pulse_age = 0.0
	_pulse_origin = _lidar_origin()
	var buckets: int = ceili(_lidar("range_m") / _lidar("bucket_m")) + 1
	_bucket_points.clear()
	_bucket_types.clear()
	for i: int in buckets:
		_bucket_points.append(PackedVector3Array())
		_bucket_types.append(PackedByteArray())
	_next_bucket = 0
	pulse_count += 1
	if rig != null:
		rig.play_pulse()
	pulse_started.emit()


func is_pulsing() -> bool:
	return _pulse_active


func _process(delta: float) -> void:
	time += delta
	_drift_camera()
	_flicker(delta)
	if beacon_spinner != null:
		beacon_spinner.rotate_y(deg_to_rad(Data.num(TITLE_FILE, KEY + "beacon.spin_deg_s")) * delta)


func _physics_process(delta: float) -> void:
	if world_root == null or not world_root.is_inside_tree():
		return
	var space: PhysicsDirectSpaceState3D = world_root.get_world_3d().direct_space_state
	if space == null:
		return
	lidar.origin = _lidar_origin()
	_sweep(space, delta)
	if time >= _next_pulse:
		_next_pulse = time + _lidar("pulse_period_s")
		start_pulse()
	if _pulse_active:
		_advance_pulse(space, delta)


# --- building ---------------------------------------------------------------------------------

func _build_environment() -> void:
	var e: String = KEY + "environment."
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Data.color(TITLE_FILE, e + "background")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Data.color(TITLE_FILE, e + "ambient_color")
	env.ambient_light_energy = Data.num(TITLE_FILE, e + "ambient_energy")
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.fog_enabled = true
	env.fog_light_color = Data.color(TITLE_FILE, e + "fog_color")
	env.fog_density = Data.num(TITLE_FILE, e + "fog_density")
	env.glow_enabled = true
	env.glow_intensity = Data.num(TITLE_FILE, e + "glow_intensity")
	env.glow_bloom = Data.num(TITLE_FILE, e + "glow_bloom")
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var holder := WorldEnvironment.new()
	holder.name = "Environment"
	holder.environment = env
	world_root.add_child(holder)


## One cel-shaded flat material per paint name in stage.paint, shared by every placeholder.
func _build_paints() -> void:
	var section: Dictionary = Data.section(TITLE_FILE, KEY + "paint")
	for entry: Variant in section.keys():
		var key: String = str(entry)
		if key.begins_with("_"):
			continue
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Data.color(TITLE_FILE, KEY + "paint." + key)
		mat.roughness = Data.num(TITLE_FILE, KEY + "paint_roughness")
		ToonStyle.toonify(mat)
		_paints[key] = mat


## The floor: one slab under the whole hall, so the sweep paints a floor and the lights pool on it.
func _build_room() -> void:
	var size: Vector3 = _vec3(KEY + "room.floor_size_m")
	var floor_body: StaticBody3D = _primitive_body("Floor", _box(size), _box_shape(size), "floor")
	floor_body.position = _vec3(KEY + "room.floor_center")
	world_root.add_child(floor_body)


## Builds one stage.pieces row (format in this script's header) and returns its root, or null.
## Public so tests can try a row with a Meshy path that exists.
func add_piece(row: Dictionary) -> Node3D:
	var id: String = str(row.get("id", ""))
	var meshy: String = str(row.get("meshy", ""))
	var paint: String = str(row.get("paint", "wall"))
	var use_meshy: bool = not meshy.is_empty() and ResourceLoader.exists(meshy)
	var root: Node3D = null
	if use_meshy:
		root = (load(meshy) as PackedScene).instantiate() as Node3D
	elif row.has("scene"):
		root = (load(str(row["scene"])) as PackedScene).instantiate() as Node3D
	elif row.has("box"):
		var size: Vector3 = _row_vec3(row["box"])
		root = _primitive_body(id, _box(size), _box_shape(size), paint)
		root.get_child(0).position.y = size.y * 0.5
		root.get_child(1).position.y = size.y * 0.5
	elif row.has("cylinder"):
		var rh: Array = row["cylinder"]
		root = _primitive_body(id, _cylinder(float(rh[0]), float(rh[1])), _cylinder_shape(float(rh[0]), float(rh[1])), paint)
		root.get_child(0).position.y = float(rh[1]) * 0.5
		root.get_child(1).position.y = float(rh[1]) * 0.5
	if root == null:
		push_error("title stage piece '%s' has no meshy, scene, box or cylinder" % id)
		return null
	root.name = id
	root.set_meta(PIECE_META, id)
	root.set_meta(MESHY_META, use_meshy)
	root.position = _row_vec3(row.get("pos", [0.0, 0.0, 0.0]))
	root.rotation.y = deg_to_rad(float(row.get("yaw_deg", 0.0)))
	root.rotation.x = deg_to_rad(float(row.get("pitch_deg", 0.0)))
	root.scale = Vector3.ONE * float(row.get("scale", 1.0))
	world_root.add_child(root)
	pieces[id] = root
	var hidden: bool = bool(row.get("hidden", false))
	var glow: String = str(row.get("glow", ""))
	var meshes: Array[MeshInstance3D] = _meshes_under(root)
	# Collision from the meshes for a Meshy model or a scene that has none (a model scene).
	if _bodies_under(root).is_empty():
		for mi: MeshInstance3D in meshes:
			if mi.mesh != null:
				mi.create_trimesh_collision()
	for mi: MeshInstance3D in meshes:
		mi.layers = 1
		if hidden:
			mi.visible = false
		elif use_meshy:
			ToonStyle.toonify_meshes([mi])
		elif not glow.is_empty():
			mi.material_override = _glow_material(Color.html(glow))
		else:
			mi.material_override = _paints.get(paint, _paints.get("wall")) as Material
	if str(row.get("points", "")) == POINTS_ENEMY:
		for body: CollisionObject3D in _bodies_under(root):
			body.add_to_group(ENEMY_GROUP)
	return root


func _build_warden() -> void:
	var w: String = KEY + "warden."
	var character: String = Data.text(TITLE_FILE, w + "character")
	rig = CharacterRig.new()
	rig.name = "Warden"
	rig.on_stand = true
	rig.stand_clip = Data.text(TITLE_FILE, w + "stand_clip")
	world_root.add_child(rig)
	var weapon: String = Data.text(CHARACTERS_FILE, character + ".starting_weapon")
	rig.build(PlayerAvatar._rig_id(character), weapon, CharacterRig._vec(Data.floats(CharacterRig.DATA_FILE, "default_mount_m")))
	rig.wear_look(ShopRules.look(GameState.meta, character))
	rig.position = _vec3(w + "position")
	rig.rotation.y = deg_to_rad(Data.num(TITLE_FILE, w + "yaw_deg"))


func _build_lights() -> void:
	tube_light = _omni("TubeLight", "tube_light.")
	_tube_energy = tube_light.light_energy
	rim_light = _omni("RimLight", "rim_light.")
	var b: String = KEY + "beacon."
	var pivot := Node3D.new()
	pivot.name = "BeaconPivot"
	pivot.position = _vec3(b + "position")
	world_root.add_child(pivot)
	beacon_light = SpotLight3D.new()
	beacon_light.name = "Beacon"
	beacon_light.light_color = Data.color(TITLE_FILE, b + "color")
	beacon_light.light_energy = Data.num(TITLE_FILE, b + "energy")
	beacon_light.spot_range = Data.num(TITLE_FILE, b + "range_m")
	beacon_light.spot_angle = Data.num(TITLE_FILE, b + "angle_deg")
	beacon_light.shadow_enabled = Data.flag(TITLE_FILE, b + "shadows")
	beacon_light.rotation.x = deg_to_rad(Data.num(TITLE_FILE, b + "pitch_deg"))
	# The spot turns about the beacon's upright axis (the pivot), tilted down by its pitch.
	beacon_spinner = Node3D.new()
	beacon_spinner.name = "Spinner"
	pivot.add_child(beacon_spinner)
	beacon_spinner.add_child(beacon_light)


func _omni(node_name: String, key: String) -> OmniLight3D:
	var k: String = KEY + key
	var light := OmniLight3D.new()
	light.name = node_name
	light.position = _vec3(k + "position")
	light.light_color = Data.color(TITLE_FILE, k + "color")
	light.light_energy = Data.num(TITLE_FILE, k + "energy")
	light.omni_range = Data.num(TITLE_FILE, k + "range_m")
	light.shadow_enabled = Data.flag(TITLE_FILE, k + "shadows")
	world_root.add_child(light)
	return light


func _build_camera() -> void:
	var c: String = KEY + "camera."
	camera = Camera3D.new()
	camera.name = "Camera"
	camera.fov = Data.num(TITLE_FILE, c + "fov_deg")
	camera.near = Data.num(TITLE_FILE, c + "near_m")
	camera.far = Data.num(TITLE_FILE, c + "far_m")
	world_root.add_child(camera)
	_camera_base = _vec3(c + "position")
	_look_base = _vec3(c + "look_at")
	camera.current = true
	_drift_camera()


func _build_lidar() -> void:
	lidar = TitleLidar.new()
	lidar.name = "Lidar"
	world_root.add_child(lidar)
	lidar.setup(Data.integer(TITLE_FILE, KEY + "lidar.buffer"), _lidar("point_size_m"))


# --- every frame ------------------------------------------------------------------------------

## A slow figure-of-eight drift: each axis on its own long sine, the aim drifting less.
func _drift_camera() -> void:
	if camera == null:
		return
	var c: String = KEY + "camera."
	var amp: Vector3 = _vec3(c + "drift_m")
	var period: Vector3 = _vec3(c + "drift_period_s")
	var look_amp: Vector3 = _vec3(c + "look_drift_m")
	var wave := Vector3(sin(TAU * time / period.x), sin(TAU * time / period.y), sin(TAU * time / period.z))
	camera.position = _camera_base + amp * wave
	camera.look_at(_look_base + look_amp * wave, UP)


## The tube light hums, drops out in short flickers at random, and now and then browns out for a
## moment (the lidar points carry the room then).
func _flicker(delta: float) -> void:
	if tube_light == null:
		return
	var k: String = KEY + "tube_light."
	var hum: float = 1.0 - Data.num(TITLE_FILE, k + "hum_depth") * (0.5 + 0.5 * sin(TAU * Data.num(TITLE_FILE, k + "hum_hz") * time))
	if _brownout_left > 0.0:
		_brownout_left -= delta
		brownout = _brownout_left > 0.0
	elif time >= _next_brownout:
		_brownout_left = Data.num(TITLE_FILE, k + "brownout_s")
		_next_brownout = time + _rand_between("tube_light.brownout_every_s")
		brownout = true
	if _flicker_left > 0.0:
		_flicker_left -= delta
	elif _rng.randf() < Data.num(TITLE_FILE, k + "flicker_per_s") * delta:
		_flicker_left = _rand_between("tube_light.flicker_s")
	var level: float = hum
	if brownout:
		level = Data.num(TITLE_FILE, k + "brownout_level")
	elif _flicker_left > 0.0:
		level *= Data.num(TITLE_FILE, k + "flicker_dip")
	tube_light.light_energy = _tube_energy * level
	var fixture: Node3D = piece(Data.text(TITLE_FILE, k + "fixture_piece"))
	# Only the glowing placeholder goes dark with the light; a Meshy fixture stays (it does not glow).
	if fixture != null and not bool(fixture.get_meta(MESHY_META, false)):
		fixture.visible = level > Data.num(TITLE_FILE, k + "fixture_off_below")


## The passive sweep: a fan of rays at the puck's turning angle, a few points a frame.
func _sweep(space: PhysicsDirectSpaceState3D, delta: float) -> void:
	_sweep_angle = fmod(_sweep_angle + deg_to_rad(_lidar("sweep_deg_s")) * delta, TAU)
	var pitch: PackedFloat32Array = Data.floats(TITLE_FILE, KEY + "lidar.sweep_pitch_deg")
	var spread: float = deg_to_rad(_lidar("sweep_spread_deg"))
	var rays: int = Data.integer(TITLE_FILE, KEY + "lidar.sweep_rays")
	var life: float = _lidar("sweep_life_s")
	for i: int in rays:
		var yaw: float = _sweep_angle + _rng.randf_range(-spread, spread)
		var elevation: float = deg_to_rad(lerpf(pitch[0], pitch[1], (float(i) + _rng.randf()) / float(rays)))
		var hit: Dictionary = _cast(space, lidar.origin, yaw, elevation)
		if not hit.is_empty():
			lidar.add_point(hit["position"], hit["type"], life)


func _advance_pulse(space: PhysicsDirectSpaceState3D, delta: float) -> void:
	var bins: int = Data.integer(TITLE_FILE, KEY + "lidar.pulse_bins")
	var rows: int = Data.integer(TITLE_FILE, KEY + "lidar.pulse_rows")
	var total: int = bins * rows
	var pitch: PackedFloat32Array = Data.floats(TITLE_FILE, KEY + "lidar.pulse_pitch_deg")
	var bucket_m: float = _lidar("bucket_m")
	var life: float = _lidar("pulse_life_s")
	var budget: int = mini(Data.integer(TITLE_FILE, KEY + "lidar.pulse_rays_per_frame"), total - _pulse_cast)
	for n: int in budget:
		var i: int = _pulse_cast + n
		var yaw: float = (float(i % bins) + _rng.randf()) * TAU / float(bins)
		var elevation: float = deg_to_rad(lerpf(pitch[0], pitch[1], (float(i / bins) + _rng.randf()) / float(rows)))
		var hit: Dictionary = _cast(space, _pulse_origin, yaw, elevation)
		if hit.is_empty():
			continue
		var bucket: int = mini(int(hit["distance"] / bucket_m), _bucket_points.size() - 1)
		if bucket < _next_bucket:
			# The front is already past it: write it now.
			lidar.add_point(hit["position"], hit["type"], life)
		else:
			_bucket_points[bucket].append(hit["position"])
			_bucket_types[bucket].append(int(hit["type"]))
	_pulse_cast += budget
	_pulse_age += delta
	var front: int = mini(int(_pulse_age * _lidar("pulse_speed_m_s") / bucket_m), _bucket_points.size() - 1)
	while _next_bucket <= front:
		var points: PackedVector3Array = _bucket_points[_next_bucket]
		var types: PackedByteArray = _bucket_types[_next_bucket]
		for j: int in points.size():
			lidar.add_point(points[j], types[j] as PointCloud.PointType, life)
		_bucket_points[_next_bucket] = PackedVector3Array()
		_bucket_types[_next_bucket] = PackedByteArray()
		_next_bucket += 1
	if _next_bucket >= _bucket_points.size() and _pulse_cast >= total:
		_pulse_active = false


## One lidar ray: {} on a miss, else position (jittered a little), distance and point type.
func _cast(space: PhysicsDirectSpaceState3D, from: Vector3, yaw: float, elevation: float) -> Dictionary:
	var dir := Vector3(cos(elevation) * cos(yaw), sin(elevation), cos(elevation) * sin(yaw))
	var query := PhysicsRayQueryParameters3D.create(from, from + dir * _lidar("range_m"), WORLD_LAYER_BIT)
	var hit: Dictionary = space.intersect_ray(query)
	if hit.is_empty():
		return {}
	var collider: Object = hit.get("collider")
	var type: PointCloud.PointType = PointCloud.PointType.WALL
	if collider is Node and (collider as Node).is_in_group(ENEMY_GROUP):
		type = PointCloud.PointType.ENEMY
	# Points right under the lens draw huge (dots are sized in metres): leave them out.
	if camera != null and camera.global_position.distance_to(hit["position"]) < _lidar("min_camera_distance_m"):
		return {}
	var jitter: float = _lidar("jitter_m")
	var pos: Vector3 = hit["position"] + Vector3(_rng.randf_range(-jitter, jitter), _rng.randf_range(-jitter, jitter), _rng.randf_range(-jitter, jitter))
	return {"position": pos, "distance": from.distance_to(hit["position"]), "type": type}


func _lidar_origin() -> Vector3:
	var up: float = _lidar("origin_above_head_m")
	if rig != null and rig.is_inside_tree():
		return rig.head_position() + Vector3.UP * up
	return Vector3.UP * up


# --- helpers ----------------------------------------------------------------------------------

func _lidar(key: String) -> float:
	return Data.num(TITLE_FILE, KEY + "lidar." + key)


func _rand_between(key: String) -> float:
	var pair: PackedFloat32Array = Data.floats(TITLE_FILE, KEY + key)
	return _rng.randf_range(pair[0], pair[1])


func _vec3(path: String) -> Vector3:
	var v: PackedFloat32Array = Data.floats(TITLE_FILE, path)
	return Vector3(v[0], v[1], v[2])


func _row_vec3(value: Variant) -> Vector3:
	var a: Array = value as Array
	return Vector3(float(a[0]), float(a[1]), float(a[2]))


func _primitive_body(node_name: String, mesh: Mesh, shape: Shape3D, paint: String) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = node_name
	var mi := MeshInstance3D.new()
	mi.name = "Mesh"
	mi.mesh = mesh
	mi.material_override = _paints.get(paint, _paints.get("wall")) as Material
	body.add_child(mi)
	var col := CollisionShape3D.new()
	col.name = "Shape"
	col.shape = shape
	body.add_child(col)
	return body


func _box(size: Vector3) -> BoxMesh:
	var box := BoxMesh.new()
	box.size = size
	return box


func _box_shape(size: Vector3) -> BoxShape3D:
	var shape := BoxShape3D.new()
	shape.size = size
	return shape


func _cylinder(radius: float, height: float) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	return mesh


func _cylinder_shape(radius: float, height: float) -> CylinderShape3D:
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = height
	return shape


func _glow_material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	return mat


func _meshes_under(root: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	if root is MeshInstance3D:
		out.append(root as MeshInstance3D)
	for child: Node in root.find_children("*", "MeshInstance3D", true, false):
		out.append(child as MeshInstance3D)
	return out


func _bodies_under(root: Node) -> Array[CollisionObject3D]:
	var out: Array[CollisionObject3D] = []
	if root is CollisionObject3D:
		out.append(root as CollisionObject3D)
	for child: Node in root.find_children("*", "CollisionObject3D", true, false):
		out.append(child as CollisionObject3D)
	return out
