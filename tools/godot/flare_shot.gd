extends SceneTree
## Saves a screenshot of a hand flare burning on a run floor (HandFlares; data/pickups.json flare).
## Throws one flare towards the nearest wall the throw can almost reach, so the sodium light shows
## on the walls, and saves the frame while it burns. Needs a real renderer (not --headless): on Linux
## run it under xvfb-run, with Vulkan (lavapipe) for the Forward+ look. Usage:
##   godot --path . -s res://tools/godot/flare_shot.gd -- <out.png> [scene=res://...] [frames=N]
## A -s script compiles before the autoloads exist, so it names no autoload or class_name.

const DEFAULT_SCENE: String = "res://scenes/run/run_grey_box.tscn"
const WINDOW_SIZE := Vector2i(1600, 900)
const START_FRAMES: int = 10
const SETTLE_FRAMES: int = 60
## Physics frames between the landing and the shot (physics frames, so a slow software renderer
## doesn't let the flare burn out first).
const DEFAULT_BURN_FRAMES: int = 45
const DIRECTIONS: int = 16
const WORLD_MASK: int = 1
const HAND_HEIGHT_M: float = 1.1
## Walls this far away light up well: inside the flare's light, but not at the player's feet.
const WALL_MIN_M: float = 4.0
const WALL_MAX_M: float = 11.0


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.is_empty():
		push_error("usage: -- <out.png> [scene=res://...] [frames=N]")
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
	var scene: Node = (load(String(options.get("scene", DEFAULT_SCENE))) as PackedScene).instantiate()
	root.add_child(scene)
	current_scene = scene
	for i: int in START_FRAMES:
		await process_frame
	var player := get_first_node_in_group(&"player") as Node3D
	if player == null:
		push_error("no player in the scene")
		quit(3)
		return
	# The floor's enemies would wander in and attack; the shot is about the light.
	for node: Node in get_nodes_in_group(&"enemy"):
		node.queue_free()
	for i: int in SETTLE_FRAMES:
		await process_frame
	var flares: Object = player.get("hand_flares")
	var flare: Object = flares.call("throw", _wall_direction(player))
	if flare == null:
		push_error("the throw failed")
		quit(4)
		return
	while is_instance_valid(flare) and not flare.get("landed"):
		await physics_frame
	var at: Variant = flare.get("global_position") if is_instance_valid(flare) else null
	for i: int in int(options.get("frames", str(DEFAULT_BURN_FRAMES))):
		await physics_frame
	await process_frame
	var image: Image = root.get_texture().get_image()
	image.save_png(args[0])
	print("saved ", args[0], " ", image.get_size(), " flare landed at ", at)
	quit(0)


## The first direction whose ray meets a wall WALL_MIN_M..WALL_MAX_M away, else screen up.
func _wall_direction(player: Node3D) -> Vector3:
	var space: PhysicsDirectSpaceState3D = player.get_world_3d().direct_space_state
	var hand: Vector3 = player.global_position + Vector3.UP * HAND_HEIGHT_M
	for i: int in DIRECTIONS:
		var dir := Vector3.FORWARD.rotated(Vector3.UP, TAU * float(i) / float(DIRECTIONS))
		var query := PhysicsRayQueryParameters3D.create(hand, hand + dir * WALL_MAX_M, WORLD_MASK)
		var hit: Dictionary = space.intersect_ray(query)
		if not hit.is_empty() and hand.distance_to(hit["position"]) >= WALL_MIN_M:
			return dir
	return Vector3.FORWARD
