extends SceneTree
## Saves pictures of WARDEN-7 holding his rifle from several sides, to check the hold by eye (hands
## on the grips, nothing through his body or arms). Needs a real renderer (not --headless): on
## Linux run it under xvfb-run with --rendering-driver opengl3. Usage:
##   godot --path . -s res://tools/godot/rifle_shots.gd -- <out_dir> [fire=1] [clip=Title_Idle]
## Writes <out_dir>/rifle_<view>.png for front, side, left, three_quarter, back and top (the steep
## game camera), plus the same set with _fire after one shot when fire=1. clip= plays that clip as
## his idle (CharacterRig.stand_clip), as the title stage does. neutral=1 turns off the scene's own
## lights (the warm player light) so the colours read true under one white light.

const SCENE: String = "res://scenes/tests/test_model_skinned.tscn"
const WINDOW_SIZE := Vector2i(960, 960)
const SETTLE_FRAMES: int = 90
const SHOT_FRAMES: int = 8
const FIRE_FRAMES: int = 2
## Seen (1) and avatar (3) render layers: what the game camera draws of the player.
const CULL_MASK: int = 1 | 4
const LIGHT_ENERGY: float = 1.2
const FOV_DEG: float = 30.0
## Where each camera sits, relative to the rig (rig space: -Z is where he faces), and what it looks at.
const LOOK_AT := Vector3(0.0, 1.25, -0.2)
const VIEWS: Dictionary = {
	"front": Vector3(0.0, 1.4, -4.2),
	"side": Vector3(4.2, 1.4, -0.2),
	"left": Vector3(-4.2, 1.4, -0.2),
	"three_quarter": Vector3(2.9, 2.0, -2.9),
	"back": Vector3(0.6, 1.8, 4.2),
	"top": Vector3(0.0, 9.0, 3.2),
	"above": Vector3(0.3, 3.6, 0.9),
}


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.is_empty():
		push_error("usage: -- <out_dir> [fire=1] [clip=<name>] [neutral=1]")
		quit(2)
		return
	var clip: String = ""
	for arg: String in args:
		if arg.begins_with("clip="):
			clip = arg.trim_prefix("clip=")
	_run(args[0], args.has("fire=1"), clip, args.has("neutral=1"))


func _run(out_dir: String, fire: bool, clip: String, neutral: bool = false) -> void:
	DisplayServer.window_set_size(WINDOW_SIZE)
	root.size = WINDOW_SIZE
	DirAccess.make_dir_recursive_absolute(out_dir)
	var scene: Node = (load(SCENE) as PackedScene).instantiate()
	root.add_child(scene)
	for i: int in SETTLE_FRAMES:
		await process_frame
	var avatar: Node = null
	for node: Node in scene.find_children("Avatar", "", true, false):
		avatar = node
	if avatar == null:
		push_error("rifle_shots: no player avatar in " + SCENE)
		quit(1)
		return
	var rig := avatar.get("rig") as Node3D
	# The player turns to the mouse through the current camera: stop its own steering so he keeps
	# facing one way while the cameras go round him (his rig and clips still play).
	for player: Node in scene.get_tree().get_nodes_in_group("player"):
		player.set_physics_process(false)
		player.set_process(false)
		player.set_process_input(false)
		player.set_process_unhandled_input(false)
	for layer: Node in scene.find_children("*", "CanvasLayer", true, false):
		(layer as CanvasLayer).visible = false
	if not clip.is_empty():
		rig.set("stand_clip", clip)
		rig.call("_play", "idle", 0.0)
		for i: int in SETTLE_FRAMES:
			await process_frame
	if neutral:
		for node: Node in scene.find_children("*", "Light3D", true, false):
			(node as Light3D).visible = false
	var light := DirectionalLight3D.new()
	light.light_energy = LIGHT_ENERGY
	light.light_cull_mask = CULL_MASK
	scene.add_child(light)
	light.look_at_from_position(rig.global_position + Vector3(2.0, 4.0, -3.0), rig.global_position)
	var camera := Camera3D.new()
	camera.cull_mask = CULL_MASK
	camera.fov = FOV_DEG
	# The game turns physics interpolation on; this camera jumps between views, so it is off here.
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	scene.add_child(camera)
	await _shoot_all(rig, camera, out_dir, "")
	if fire:
		rig.call("play_fire")
		for i: int in FIRE_FRAMES:
			await process_frame
		await _shoot_all(rig, camera, out_dir, "_fire")
	quit(0)


func _shoot_all(rig: Node3D, camera: Camera3D, out_dir: String, suffix: String) -> void:
	# The way he faces: the barrel's direction on the floor (the aim pivot may turn him).
	var muzzle := rig.get("muzzle") as Node3D
	var grip := (rig.get("weapon") as Node3D).find_child("GripR", true, false) as Node3D
	var forward: Vector3 = muzzle.global_position - grip.global_position
	forward.y = 0.0
	forward = forward.normalized()
	var frame := Transform3D(Basis.looking_at(forward, Vector3.UP), rig.global_position)
	for view: String in VIEWS:
		var at: Vector3 = frame * (VIEWS[view] as Vector3)
		camera.look_at_from_position(at, frame * LOOK_AT)
		camera.make_current()
		for i: int in SHOT_FRAMES:
			await process_frame
		await RenderingServer.frame_post_draw
		var path: String = out_dir.path_join("rifle_%s%s.png" % [view, suffix])
		root.get_texture().get_image().save_png(path)
		print("saved ", path)
