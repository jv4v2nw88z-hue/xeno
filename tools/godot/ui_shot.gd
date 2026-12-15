extends SceneTree
## Saves a screenshot of a UI scene, to compare a menu with its reference image
## (docs/references/). Needs a real renderer (not --headless): on Linux run it under xvfb-run:
##   xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . --rendering-driver opengl3 \
##     -s res://tools/godot/ui_shot.gd -- <scene> <out.png> [frames=N] [call=method] [size=WxH]
## Options: frames: frames to wait before the shot (default 90). call: a method to call on the scene's
## root after it is ready (for example "open_settings" on the title, or a test hook such as
## "next_tab"); several separated by commas, each "name" or "name:int_arg". size: window size.
## A -s script compiles before the autoloads exist, so it names no autoload or class_name.

const DEFAULT_FRAMES: int = 90
const START_FRAMES: int = 5
const DEFAULT_SIZE := Vector2i(1920, 1080)


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() < 2:
		push_error("usage: -- <scene> <out.png> [frames=N] [call=method[:arg],...] [size=WxH]")
		quit(2)
		return
	_run(args)


func _run(args: PackedStringArray) -> void:
	var options: Dictionary = {}
	for i: int in range(2, args.size()):
		var parts: PackedStringArray = args[i].split("=", true, 1)
		if parts.size() == 2:
			options[parts[0]] = parts[1]
	var window: Vector2i = DEFAULT_SIZE
	if options.has("size"):
		var wh: PackedStringArray = String(options["size"]).split("x")
		window = Vector2i(int(wh[0]), int(wh[1]))
	DisplayServer.window_set_size(window)
	root.size = window
	var packed: PackedScene = load(args[0]) as PackedScene
	var scene: Node = packed.instantiate()
	root.add_child(scene)
	for i: int in START_FRAMES:
		await process_frame
	if options.has("call"):
		for call: String in String(options["call"]).split(","):
			var bits: PackedStringArray = call.split(":")
			if bits.size() > 1:
				scene.call(bits[0], int(bits[1]))
			else:
				scene.call(bits[0])
			await process_frame
	for i: int in int(options.get("frames", str(DEFAULT_FRAMES))):
		await process_frame
	var image: Image = root.get_texture().get_image()
	image.save_png(args[1])
	print("saved ", args[1], " ", image.get_size())
	quit(0)
