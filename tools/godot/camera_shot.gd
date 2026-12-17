extends SceneTree
## Saves a screenshot of a run floor from the game camera, to compare the framing with a reference
## (docs/agents/camera-fab.md). Needs a real renderer (not --headless): on Linux run it under
## xvfb-run. Usage:
##   godot --path . -s res://tools/godot/camera_shot.gd -- <scene> <out.png> [key=value ...]
## Options: mode=adaptive|fixed (default adaptive), aim=X,Y (look input -1..1, x = screen right,
## y = screen down), reveal=1 (draw the grey box, like F1), pulse=1 (fire one pulse and shoot while
## its wave travels), stick=X,Y (hold the right stick, -1..1, so the player aims with it and the
## crosshair moves onto the aim; x = screen right, y = screen down), zoom=Z (the CAMERA ZOOM setting:
## 1 = as built, above 1 = closer; clamped to data/settings.json ranges.camera_zoom), player=X,Z (stand
## the player there first, world metres, to frame a room).

const SETTLE_FRAMES: int = 150
const START_FRAMES: int = 5
const PULSE_FRAMES: int = 45
const WINDOW_SIZE := Vector2i(1280, 720)
const MODE_FIXED: String = "fixed"
## TopDownCamera.Mode values. Untyped calls: a -s script compiles before the autoloads exist, so it
## can't name TopDownCamera or GameState.
const MODE_ADAPTIVE_ENUM: int = 0
const MODE_FIXED_ENUM: int = 1
const PULSE_ACTION: StringName = &"pulse"
const PLAYER_GROUP: StringName = &"player"


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() < 2:
		push_error("usage: -- <scene> <out.png> [mode=adaptive|fixed] [aim=X,Y] [reveal=1] [pulse=1]")
		quit(2)
		return
	_run(args)


func _run(args: PackedStringArray) -> void:
	var options: Dictionary = {}
	for i: int in range(2, args.size()):
		var parts: PackedStringArray = args[i].split("=", true, 1)
		if parts.size() == 2:
			options[parts[0]] = parts[1]
	DisplayServer.window_set_size(WINDOW_SIZE)
	root.size = WINDOW_SIZE
	var packed: PackedScene = load(args[0]) as PackedScene
	root.add_child(packed.instantiate())
	for i: int in START_FRAMES:
		await process_frame
	if options.has("player"):
		var at: PackedStringArray = String(options["player"]).split(",")
		var player := root.get_tree().get_first_node_in_group(PLAYER_GROUP) as Node3D
		if player != null:
			player.global_position = Vector3(float(at[0]), player.global_position.y, float(at[1]))
	if options.get("reveal", "0") == "1":
		root.get_node("GameState").call("set_debug_reveal", true)
	var camera: Camera3D = root.get_camera_3d()
	if camera != null and camera.has_method("set_mode"):
		var fixed: bool = options.get("mode", "") == MODE_FIXED
		camera.call("set_mode", MODE_FIXED_ENUM if fixed else MODE_ADAPTIVE_ENUM)
		if options.has("zoom"):
			camera.call("set_player_zoom", float(options["zoom"]))
		if options.has("aim"):
			var aim: PackedStringArray = String(options["aim"]).split(",")
			camera.call("set_look_override", Vector2(float(aim[0]), float(aim[1])))
	if options.has("stick"):
		var stick: PackedStringArray = String(options["stick"]).split(",")
		_hold(&"aim_right", &"aim_left", float(stick[0]))
		_hold(&"aim_down", &"aim_up", float(stick[1]))
	for i: int in SETTLE_FRAMES:
		await process_frame
	if options.get("pulse", "0") == "1":
		Input.action_press(PULSE_ACTION)
		await process_frame
		await process_frame
		Input.action_release(PULSE_ACTION)
		for i: int in PULSE_FRAMES:
			await process_frame
	var image: Image = root.get_texture().get_image()
	image.save_png(args[1])
	print("saved ", args[1], " ", image.get_size())
	quit(0)


## Presses `positive` (or `negative` for a negative value) at strength |value|.
func _hold(positive: StringName, negative: StringName, value: float) -> void:
	if value > 0.0:
		Input.action_press(positive, value)
	elif value < 0.0:
		Input.action_press(negative, -value)
