extends SceneTree
## Saves a screenshot of enemy bodies left on a run floor (EnemyCorpse, docs/decisions.md
## 2026-12-16): kills one of each enemy in an arc in front of the player, waits until their death
## clips are over and the death points have faded, then fires one pulse so the frame shows the
## bodies as a later scan repaints them. Needs a real renderer (not --headless): on Linux run it
## under xvfb-run. Usage:
##   godot --path . -s res://tools/godot/corpse_shot.gd -- <out.png> [floor=<run scene>] [close=1] [stage=1]
## stage=1 moves the player onto a bare slab away from the level's walls, so every body is in sight.

const FLOOR_SCENE: String = "res://scenes/run/run_pump_halls_01.tscn"
const ENEMIES: PackedStringArray = ["drifter", "stalker", "listener", "mimic", "sponge", "swarm", "drifter"]
const ENEMY_DIR: String = "res://scenes/enemies/%s.tscn"
const WINDOW_SIZE := Vector2i(1600, 900)
const START_FRAMES: int = 20
## Long enough for the longest death clip, the linger and the death points' lifetime.
const SETTLE_FRAMES: int = 420
const PULSE_FRAMES: int = 60
const ENEMY_DISTANCE_M: float = 3.5
const ARC_DEG: float = 300.0
const PULSE_ACTION: StringName = &"pulse"
const MODE_ADAPTIVE_ENUM: int = 0
## EnemyCorpse.GROUP. Class names are not used here: a -s script compiles before the autoloads.
const CORPSE_GROUP: StringName = &"enemy_corpse"
const CLOSE_HEIGHT_M: float = 9.0
const CLOSE_BACK_M: float = 3.0
const CLOSE_FOV_DEG: float = 55.0
const STAGE_AT := Vector3(400.0, 0.0, 400.0)
const STAGE_SIZE := Vector3(40.0, 0.2, 40.0)
const WORLD_LAYER: int = 1


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.is_empty():
		push_error("usage: -- <out.png> [floor=<run scene>] [close=1]")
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
	var floor_scene: String = options.get("floor", FLOOR_SCENE)
	root.add_child((load(floor_scene) as PackedScene).instantiate())
	for i: int in START_FRAMES:
		await process_frame
	var player := get_first_node_in_group(&"player") as Node3D
	if player == null:
		push_error("no player on " + floor_scene)
		quit(3)
		return
	if options.get("stage", "0") == "1":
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
	# The floor's own enemies would wander in and attack; only the line-up is killed here.
	for node: Node in get_nodes_in_group(&"enemy"):
		node.queue_free()
	var director: Node = root.find_child("Director", true, false)
	if director != null:
		director.process_mode = Node.PROCESS_MODE_DISABLED
	await process_frame
	var killed: int = 0
	for i: int in ENEMIES.size():
		var t: float = float(i) / float(maxi(ENEMIES.size() - 1, 1))
		var bearing: float = deg_to_rad(-ARC_DEG * 0.5 + ARC_DEG * t)
		var enemy := (load(ENEMY_DIR % ENEMIES[i]) as PackedScene).instantiate() as Node3D
		root.get_child(0).add_child(enemy)
		enemy.global_position = player.global_position + Vector3(sin(bearing), 0.0, -cos(bearing)) * ENEMY_DISTANCE_M
		enemy.set_physics_process(false)
		await process_frame
		enemy.call("take_damage", float(enemy.get("health")) * 2.0 + 1.0, enemy.global_position, player.global_position)
		killed += 1
	var camera: Camera3D = root.get_camera_3d()
	if camera != null and camera.has_method("set_mode"):
		camera.call("set_mode", MODE_ADAPTIVE_ENUM)
	if options.get("close", "0") == "1":
		var close := Camera3D.new()
		close.fov = CLOSE_FOV_DEG
		close.cull_mask = camera.cull_mask
		root.add_child(close)
		close.global_position = player.global_position + Vector3(0.0, CLOSE_HEIGHT_M, CLOSE_BACK_M)
		close.look_at(player.global_position, Vector3.UP)
		close.make_current()
	for i: int in SETTLE_FRAMES:
		await process_frame
	var bodies: int = get_nodes_in_group(CORPSE_GROUP).size()
	Input.action_press(PULSE_ACTION)
	await process_frame
	await process_frame
	Input.action_release(PULSE_ACTION)
	for i: int in PULSE_FRAMES:
		await process_frame
	var rescans: int = 0
	for node: Node in get_nodes_in_group(CORPSE_GROUP):
		rescans += int(node.get("rescans"))
	var image: Image = root.get_texture().get_image()
	image.save_png(args[0])
	print("saved ", args[0], " ", image.get_size(), " killed ", killed, " bodies ", bodies, " repaints ", rescans)
	quit(0)
