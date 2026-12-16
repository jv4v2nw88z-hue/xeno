extends SceneTree
## Saves a screenshot of a run floor with map memory on its minimap (docs/06-progression.md): the rooms named
## are put in a throwaway meta save first, so they show as remembered. Never touches the player's
## save. Needs a real renderer: on Linux run it under xvfb-run. Usage:
##   godot --path . -s res://tools/godot/map_memory_shot.gd -- <run scene> <floor id> <out.png> [rooms=A,B] [pulse=1]
## rooms: room node names of the floor to remember (default: none, for a "before" shot).

const SETTLE_FRAMES: int = 150
const START_FRAMES: int = 5
const PULSE_FRAMES: int = 45
const WINDOW_SIZE := Vector2i(1280, 720)
const PULSE_ACTION: StringName = &"pulse"
const META_PATH: String = "user://map_memory_shot_meta.json"
const MEMORY_KEY: String = "map_memory"


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() < 3:
		push_error("usage: -- <run scene> <floor id> <out.png> [rooms=A,B] [pulse=1]")
		quit(2)
		return
	_run(args)


func _run(args: PackedStringArray) -> void:
	var options: Dictionary = {}
	for i: int in range(3, args.size()):
		var parts: PackedStringArray = args[i].split("=", true, 1)
		if parts.size() == 2:
			options[parts[0]] = parts[1]
	await process_frame
	var state: Node = root.get_node("GameState")
	state.set("meta_path", META_PATH)
	state.call("load_meta")
	var rooms: Array = []
	if options.has("rooms"):
		rooms = Array(String(options["rooms"]).split(","))
	(state.get("meta") as Dictionary)[MEMORY_KEY] = {args[1]: rooms}
	DisplayServer.window_set_size(WINDOW_SIZE)
	root.size = WINDOW_SIZE
	root.add_child((load(args[0]) as PackedScene).instantiate())
	for i: int in START_FRAMES + SETTLE_FRAMES:
		await process_frame
	if options.get("pulse", "0") == "1":
		Input.action_press(PULSE_ACTION)
		await process_frame
		await process_frame
		Input.action_release(PULSE_ACTION)
		for i: int in PULSE_FRAMES:
			await process_frame
	var image: Image = root.get_texture().get_image()
	image.save_png(args[2])
	print("saved ", args[2], " ", image.get_size())
	if FileAccess.file_exists(META_PATH):
		DirAccess.remove_absolute(META_PATH)
	quit(0)
