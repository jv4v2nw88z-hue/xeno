extends SceneTree
## Saves a close screenshot of how the lidar draws each enemy type: puts one of each in an arc in
## front of the player on a run floor, freezes their AI (their models keep their idle pose), fires
## one pulse and saves the frame. Needs a real renderer (not --headless): on Linux run it under
## xvfb-run. Usage:
##   godot --path . --rendering-driver opengl3 -s res://tools/godot/enemy_scan_shot.gd -- <out.png> [bosses=1] [sweep=1]
## bosses=1 puts the four act bosses out instead of the enemies. sweep=1 skips the pulse and waits
## for the passive sweep to paint them. close=1 swaps the game camera for a closer one over the
## line-up, so the shape of each scan is easy to judge.

const FLOOR_SCENE: String = "res://scenes/run/run_grey_box.tscn"
const ENEMIES: PackedStringArray = ["drifter", "stalker", "listener", "mimic", "sponge", "swarm"]
const BOSSES: PackedStringArray = ["boss_act1", "boss_act2", "boss_act3", "boss_act4"]
const ENEMY_DIR: String = "res://scenes/enemies/%s.tscn"
const WINDOW_SIZE := Vector2i(1600, 900)
const START_FRAMES: int = 10
const SETTLE_FRAMES: int = 60
const PULSE_FRAMES: int = 70
const SWEEP_FRAMES: int = 200
## Arc of enemies in front of the player (screen up is world -Z).
const ENEMY_DISTANCE_M: float = 3.0
const BOSS_DISTANCE_M: float = 5.0
const ARC_DEG: float = 140.0
const PULSE_ACTION: StringName = &"pulse"
## The line-up stands on a bare floor slab out here, away from the level's walls.
const STAGE_AT := Vector3(400.0, 0.0, 400.0)
const STAGE_SIZE := Vector3(40.0, 0.2, 40.0)
const WORLD_LAYER: int = 1
const MODE_ADAPTIVE_ENUM: int = 0
## Close camera: above and behind the player, looking at the middle of the arc.
const CLOSE_OFFSET := Vector3(0.0, 5.5, 1.2)
const CLOSE_TARGET_FRAC: float = 0.75
const CLOSE_FOV_DEG: float = 50.0


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.is_empty():
		push_error("usage: -- <out.png> [bosses=1] [sweep=1]")
		quit(2)
		return
	_run(args)


func _run(args: PackedStringArray) -> void:
	var options: Dictionary = {}
	for i: int in range(1, args.size()):
		var parts: PackedStringArray = args[i].split("=", true, 1)
		if parts.size() == 2:
			options[parts[0]] = parts[1]
	DisplayServer.window_set_size(WINDOW_SIZE)
	root.size = WINDOW_SIZE
	root.add_child((load(FLOOR_SCENE) as PackedScene).instantiate())
	for i: int in START_FRAMES:
		await process_frame
	var player := get_first_node_in_group(&"player") as Node3D
	if player == null:
		push_error("no player on " + FLOOR_SCENE)
		quit(3)
		return
	var slab := StaticBody3D.new()
	slab.collision_layer = WORLD_LAYER
	var box := CollisionShape3D.new()
	box.shape = BoxShape3D.new()
	(box.shape as BoxShape3D).size = STAGE_SIZE
	slab.add_child(box)
	root.add_child(slab)
	slab.global_position = STAGE_AT - Vector3(0.0, STAGE_SIZE.y * 0.5, 0.0)
	player.global_position = STAGE_AT + Vector3.UP * 0.05
	for i: int in START_FRAMES:
		await process_frame
	# The floor's own enemies would wander in and attack; only the line-up stays.
	for node: Node in get_nodes_in_group(&"enemy"):
		node.queue_free()
	var bosses: bool = options.get("bosses", "0") == "1"
	var names: PackedStringArray = BOSSES if bosses else ENEMIES
	var distance: float = BOSS_DISTANCE_M if bosses else ENEMY_DISTANCE_M
	for i: int in names.size():
		var t: float = float(i) / float(maxi(names.size() - 1, 1))
		var bearing: float = deg_to_rad(-ARC_DEG * 0.5 + ARC_DEG * t)
		var enemy := (load(ENEMY_DIR % names[i]) as PackedScene).instantiate() as Node3D
		root.add_child(enemy)
		enemy.global_position = player.global_position + Vector3(sin(bearing), 0.0, -cos(bearing)) * distance
		# Face the player, then freeze the AI; the animator keeps the model posed.
		enemy.look_at(Vector3(player.global_position.x, enemy.global_position.y, player.global_position.z), Vector3.UP, true)
		enemy.process_mode = Node.PROCESS_MODE_DISABLED
		# Keep its collision in the world while disabled, so scan rays still hit it.
		if enemy is CollisionObject3D:
			(enemy as CollisionObject3D).disable_mode = CollisionObject3D.DISABLE_MODE_KEEP_ACTIVE
		for child: Node in enemy.get_children():
			if child.name == &"PulseTag" or child.name == &"Model" or child.name == &"Animator":
				child.process_mode = Node.PROCESS_MODE_ALWAYS
	var camera: Camera3D = root.get_camera_3d()
	if camera != null and camera.has_method("set_mode"):
		camera.call("set_mode", MODE_ADAPTIVE_ENUM)
	if options.get("close", "0") == "1":
		var close := Camera3D.new()
		close.fov = CLOSE_FOV_DEG
		close.cull_mask = camera.cull_mask
		root.add_child(close)
		var target: Vector3 = player.global_position + Vector3(0.0, 0.6, -distance * CLOSE_TARGET_FRAC)
		close.global_position = player.global_position + CLOSE_OFFSET * (distance / ENEMY_DISTANCE_M)
		close.look_at(target, Vector3.UP)
		close.make_current()
	for i: int in SETTLE_FRAMES:
		await process_frame
	if options.get("sweep", "0") == "1":
		for i: int in SWEEP_FRAMES:
			await process_frame
	else:
		Input.action_press(PULSE_ACTION)
		await process_frame
		await process_frame
		Input.action_release(PULSE_ACTION)
		for i: int in PULSE_FRAMES:
			await process_frame
	var image: Image = root.get_texture().get_image()
	image.save_png(args[0])
	print("saved ", args[0], " ", image.get_size())
	quit(0)
