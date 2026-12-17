extends Node
## Screenshot of the emote wheel over the emote test scene, with one slot lit, to check its look
## against docs/references/emote-wheel-reference.jpg. Needs a real renderer; on Linux:
##   xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . --rendering-driver opengl3 \
##     res://tools/godot/emote_wheel_shot.tscn -- <out.png> [lit slot index]

const SCENE: String = "res://scenes/tests/test_emote_wheel.tscn"
const SETTLE_FRAMES: int = 30
const DRAW_FRAMES: int = 10
const OUT_DEFAULT: String = "user://emote_wheel.png"


func _ready() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else OUT_DEFAULT
	var lit: int = int(args[1]) if args.size() > 1 else 0
	var scene := (load(SCENE) as PackedScene).instantiate()
	scene.set_script(null)
	add_child(scene)
	var player := (load("res://scenes/player/player.tscn") as PackedScene).instantiate() as Player
	player.character_id = "warden_7"
	scene.add_child(player)
	for _i: int in SETTLE_FRAMES:
		await get_tree().process_frame
	var wheel := player.get_node("EmoteWheel") as EmoteWheel
	wheel.open()
	wheel.hovered = lit
	for _i: int in DRAW_FRAMES:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out)
	print("saved ", out)
	get_tree().quit()
