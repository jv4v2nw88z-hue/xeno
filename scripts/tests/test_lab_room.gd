extends XenoTestScene
## Test: the shared derelict lab behind the hub and the title (LabRoom, scripts/ui/lab_room.gd,
## data/lab.json). Every piece and cable row is built, the shell has walls, the hexagonal pod has
## its glass, holo rings, lights and the anchor the character stands on, the CRTs and wall panels
## run code, and with collision every piece sits on the world layer (the title's lidar paints it)
## while without it nothing collides (the hub). A kind with a Meshy model swaps to it, fitted into
## the row's size box. The environment has fog, and the ink pass is a full-screen quad.
## Play (F6): the lab from the hub's view, inked.

const SETTLE_FRAMES: int = 3
## Any GLB in the project stands in for a Meshy prop Brian has made.
const STAND_IN_GLB: String = "res://assets/models/kenney_factory/box-large.glb"
## How close a fitted model's largest side must come to the row's (metres).
const FIT_TOLERANCE_M: float = 0.05

var _lab: LabRoom
var _bare: LabRoom
var _camera: Camera3D


func setup() -> void:
	_lab = LabRoom.new(true)
	add_child(_lab)
	add_child(LabRoom.make_environment())
	_camera = Camera3D.new()
	add_child(_camera)
	LabRoom.frame_camera(_camera, "hub")
	_camera.current = true
	if InkPost.available():
		_camera.add_child(InkPost.new())


func run_checks() -> void:
	for _i: int in SETTLE_FRAMES:
		await get_tree().process_frame
	var rows: Array = Data.list("lab", "pieces")
	var built: int = 0
	var screens_wanted: int = 0
	for entry: Variant in rows:
		var row: Dictionary = entry
		if _lab.piece(str(row["id"])) != null:
			built += 1
		if str(row["kind"]) in ["crt", "screen"]:
			screens_wanted += 1
	check(built == rows.size(), "every lab.json pieces row is built (%d of %d)" % [built, rows.size()])
	var cables: Array = Data.list("lab", "cables")
	var strung: int = 0
	for entry: Variant in cables:
		var node: Node3D = _lab.piece(str((entry as Dictionary)["id"]))
		if node != null and node.get_node_or_null("Strands") is MeshInstance3D:
			strung += 1
	check(strung == cables.size(), "every cable bundle is strung (%d of %d)" % [strung, cables.size()])
	check(_lab.screens.size() >= screens_wanted, "each CRT and wall panel runs code (%d screens)" % _lab.screens.size())
	var shell: Node = _lab.get_node_or_null("Shell")
	check(shell != null and shell.get_node_or_null("BackWall") != null and shell.get_node_or_null("Floor") != null,
		"the shell has a floor and walls")

	# The pod.
	check(_lab.pod != null and _lab.pod_glass != null and _lab.pod_glass.get_parent() == _lab.pod, "the pod has its glass")
	check(_lab.pod_glass.material_override is ShaderMaterial, "the glass wears the pod glass shader")
	var holos: int = 0
	var lights: int = 0
	for child: Node in _lab.pod.get_children():
		if child.name.begins_with("Holo"):
			holos += 1
		if child is OmniLight3D:
			lights += 1
	check(holos == Data.list("lab", "pod.holo_rings").size(), "one holo ring per pod.holo_rings row (%d)" % holos)
	check(lights >= 2, "the pod glows inside and on its floor")
	var foot: float = Data.num("lab", "pod.step_m") + Data.num("lab", "pod.base_height_m")
	check(is_equal_approx(_lab.pod_anchor.position.y, foot), "the character stands on the pod's plinth")
	var corners: int = 0
	for child: Node in _lab.pod.get_children():
		if child.name.begins_with("Post"):
			corners += 1
	check(_lab.uses_meshy(LabRoom.POD_ID) or corners == LabRoom.HEX_SIDES, "the pod is hexagonal, a post at each corner")

	# Collision: the title's lab is on the world layer, the hub's has none.
	var bodies: Array[StaticBody3D] = _bodies(_lab)
	var on_world: bool = not bodies.is_empty()
	for body: StaticBody3D in bodies:
		on_world = on_world and body.collision_layer == LabRoom.WORLD_LAYER_BIT
	check(on_world, "with collision every body is on the world layer (%d bodies)" % bodies.size())
	_bare = LabRoom.new()
	add_child(_bare)
	check(_bodies(_bare).is_empty(), "without collision nothing in the lab collides")
	_bare.queue_free()

	# A Meshy model swaps in, fitted to the row's size.
	var row: Dictionary = {"id": "meshy_crate", "kind": "crate", "pos": [0.0, 0.0, 0.0], "size": [1.2, 0.6, 0.8]}
	var swapped: Node3D = _lab.add_piece(row, STAND_IN_GLB)
	check(swapped != null and _lab.uses_meshy("meshy_crate"), "a row whose model exists shows the model")
	var model := swapped.get_node_or_null("Model") as Node3D
	var box: AABB = _bounds(model)
	check(absf(maxf(box.size.x, maxf(box.size.y, box.size.z)) - 1.2) < FIT_TOLERANCE_M,
		"the model is fitted to the row's largest side (%.2f m)" % maxf(box.size.x, maxf(box.size.y, box.size.z)))
	check(absf(box.position.y) < FIT_TOLERANCE_M, "the fitted model stands on the floor")
	check(LabRoom.model_path("crt").begins_with("res://assets/models/props/lab/"), "Meshy drop-in paths live in assets/models/props/lab/")
	var placeholder: bool = not ResourceLoader.exists(LabRoom.model_path("crt"))
	check(placeholder != _lab.uses_meshy("crt_desk_a"), "a CRT uses its stand-in until its Meshy model exists")
	var meshy_crt: Node3D = _lab.add_piece({"id": "meshy_crt", "kind": "crt", "pos": [0.0, 0.0, 0.0], "size": [0.6, 0.5, 0.5]}, STAND_IN_GLB)
	check(meshy_crt.get_node_or_null("Screen") is MeshInstance3D, "a Meshy CRT still gets the glowing code screen")

	# Environment and camera.
	var env := LabRoom.make_environment()
	check(env.environment.fog_enabled and env.environment.glow_enabled, "the lab has fog and glow")
	env.free()
	check(_camera.fov == Data.num("lab", "views.hub.fov_deg"), "the hub view's camera comes from lab.json")
	var ink := InkPost.new()
	check(ink.mesh is QuadMesh and ink.material_override is ShaderMaterial and ink.extra_cull_margin > 0.0,
		"the ink pass is a never-culled full-screen quad")
	ink.free()


func _bodies(node: Node) -> Array[StaticBody3D]:
	var out: Array[StaticBody3D] = []
	if node is StaticBody3D:
		out.append(node as StaticBody3D)
	for child: Node in node.get_children():
		out.append_array(_bodies(child))
	return out


## The bounds of every mesh under `root`, in the space of root's parent.
func _bounds(root: Node3D) -> AABB:
	var parent_inv: Transform3D = root.get_parent_node_3d().global_transform.affine_inverse()
	var out := AABB()
	var first: bool = true
	for mi: MeshInstance3D in _lab._meshes_under(root):
		if mi.mesh == null:
			continue
		var b: AABB = parent_inv * mi.global_transform * mi.get_aabb()
		out = b if first else out.merge(b)
		first = false
	return out
