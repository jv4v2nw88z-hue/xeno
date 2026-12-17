extends SceneTree
## Screenshots of the boss arena lock (BossArena) on Act 1's boss floor, from the game camera, for
## the report: <prefix>_open.png (the player in the corridor south of the arena, the doorway open,
## the foreman asleep), <prefix>_sealed.png (the player inside, the doors shut behind them, the
## foreman awake) and <prefix>_released.png (the foreman dead, the doors down again). Each after a
## pulse, so the lidar paints the room. Needs a real renderer (not --headless): on Linux run it
## under xvfb-run. Usage:
##   godot --path . -s res://tools/godot/arena_shot.gd -- <out_prefix>

const RUN_SCENE: String = "res://scenes/run/run_pump_halls_boss.tscn"
const WINDOW_SIZE := Vector2i(1280, 720)
const START_FRAMES: int = 90
const SEAL_FRAMES: int = 150
const PULSE_FRAMES: int = 40
const PULSE_ACTION: StringName = &"pulse"
const SAFE_S: float = 1000.0
## Where the player stands for each shot (world x, z).
const OUTSIDE := Vector2(0.0, -16.0)
const INSIDE := Vector2(0.0, -22.5)
## Once sealed, back by the south doorway so the shut door is in view.
const BY_DOOR := Vector2(0.0, -20.0)


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.is_empty():
		push_error("usage: -- <out_prefix>")
		quit(2)
		return
	_run(args[0])


func _run(prefix: String) -> void:
	DisplayServer.window_set_size(WINDOW_SIZE)
	root.size = WINDOW_SIZE
	root.add_child((load(RUN_SCENE) as PackedScene).instantiate())
	await _frames(START_FRAMES)
	var player: Node3D = get_first_node_in_group(&"player") as Node3D
	player.set("invulnerable_left", SAFE_S)
	_put(player, OUTSIDE)
	await _frames(START_FRAMES)
	await _pulse()
	_save(prefix + "_open.png")
	_put(player, INSIDE)
	await _frames(SEAL_FRAMES)
	player.set("invulnerable_left", SAFE_S)
	_put(player, BY_DOOR)
	await _frames(PULSE_FRAMES)
	await _pulse()
	_save(prefix + "_sealed.png")
	var boss: Node = get_first_node_in_group(&"boss")
	if boss != null:
		boss.set("exposed_left", 10.0)
		boss.call("take_damage", 100000.0, Vector3.ZERO, Vector3.ZERO)
	await _frames(SEAL_FRAMES)
	await _pulse()
	_save(prefix + "_released.png")
	quit(0)


func _put(player: Node3D, xz: Vector2) -> void:
	player.global_position = Vector3(xz.x, player.global_position.y, xz.y)
	player.set("velocity", Vector3.ZERO)


func _pulse() -> void:
	Input.action_press(PULSE_ACTION)
	await process_frame
	await process_frame
	Input.action_release(PULSE_ACTION)
	await _frames(PULSE_FRAMES)


func _frames(count: int) -> void:
	for i: int in count:
		await process_frame


func _save(path: String) -> void:
	var image: Image = root.get_texture().get_image()
	image.save_png(path)
	print("saved ", path, " ", image.get_size())
