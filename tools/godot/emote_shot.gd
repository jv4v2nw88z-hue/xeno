extends SceneTree
## Contact sheet of emotes on a model: for each EmoteClip, a few frames side by side, retargeted with
## EmoteRetarget onto the model's skeleton, so a bad retarget (twisted arms, legs through the floor)
## shows at a glance. Needs a real renderer; on Linux:
##   xvfb-run -a -s "-screen 0 1600x900x24" godot --path . --rendering-driver opengl3 \
##     -s res://tools/godot/emote_shot.gd -- <model.glb> <out.png> <clip.tres> ...
## A -s script compiles before autoloads, so it names no autoload.

const FRAMES_PER_CLIP: int = 4
const SPACING_M: float = 2.4
const ROW_M: float = 3.0
const SIZE := Vector2i(1600, 900)
const WARMUP_FRAMES: int = 10


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	root.size = SIZE
	var world := Node3D.new()
	root.add_child(world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.25, 0.27, 0.3)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.6, 0.6, 0.6)
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	world.add_child(sun)
	var clips: PackedStringArray = args.slice(2)
	for row: int in clips.size():
		var clip := load(clips[row]) as EmoteClip
		for col: int in FRAMES_PER_CLIP:
			var body := (load(args[0]) as PackedScene).instantiate() as Node3D
			world.add_child(body)
			var skeleton := body.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
			var player := body.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
			var height: float = 0.0
			for mi: Node in body.find_children("*", "MeshInstance3D", true, false):
				height = maxf(height, (mi as MeshInstance3D).get_aabb().end.y)
			body.scale = Vector3.ONE * (2.0 / height if height > 0.0 else 1.0)
			body.position = Vector3((col - FRAMES_PER_CLIP / 2.0 + 0.5) * SPACING_M, 0.0, -row * ROW_M)
			var prefix: String = str(player.get_node(player.root_node).get_path_to(skeleton))
			var anim: Animation = EmoteRetarget.build(clip, skeleton, prefix, false)
			var lib := AnimationLibrary.new()
			lib.add_animation(&"emote", anim)
			player.add_animation_library(&"emotes", lib)
			player.play(&"emotes/emote")
			player.seek(anim.length * float(col) / float(FRAMES_PER_CLIP), true)
			player.speed_scale = 0.0
	var cam := Camera3D.new()
	world.add_child(cam)
	cam.look_at_from_position(Vector3(0.0, 2.0 + clips.size() * 0.9, 4.5 + clips.size() * 0.4),
		Vector3(0.0, 0.6, -(clips.size() - 1) * ROW_M * 0.5))
	for i: int in WARMUP_FRAMES:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(args[1])
	print("saved ", args[1])
	quit()
