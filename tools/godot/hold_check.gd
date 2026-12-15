extends SceneTree
## Measures WARDEN-7's rifle hold (docs/weapon-hold.md): how many points of his body are inside the
## rifle, and of the rifle inside his body (HoldClearance; the hands left out, they hold the grips),
## in idle, walk, run and the title pose. Prints one line per pose, "none" when nothing touches.
## Needs a window, not --headless (headless, the test scene runs its own checks on the same player); on
## Linux run it under xvfb-run with --rendering-driver opengl3. --fixed-fps 60 lets the aim settle:
##   godot --fixed-fps 60 --path . -s res://tools/godot/hold_check.gd
##   godot --fixed-fps 60 --path . -s res://tools/godot/hold_check.gd -- 0.18,0.07,-0.12 0.19,0.06,-0.12,0.6,-1,0.3
## With arguments, each is a stock_from_shoulder_m to try (x,y,z, rig space) and optionally an elbow
## pole (three more numbers); each is measured in every pose (for tuning; set the winner in
## data/models.json characters.warden_7.skinned). Sampling starts as each pose starts, so the blend
## from one clip to the next counts too. Untyped where it touches CharacterRig (a script
## run with -s has no autoloads at parse time).

const SCENE: String = "res://scenes/tests/test_model_skinned.tscn"
const PARTS: PackedStringArray = ["mixamorig_Hips", "mixamorig_Spine", "mixamorig_Spine1", "mixamorig_Spine2",
	"mixamorig_Neck", "mixamorig_Head", "mixamorig_RightShoulder", "mixamorig_RightArm", "mixamorig_RightForeArm",
	"mixamorig_LeftShoulder", "mixamorig_LeftArm", "mixamorig_LeftForeArm", "mixamorig_RightUpLeg", "mixamorig_LeftUpLeg"]
const SETTLE_FRAMES: int = 90
const POSE_FRAMES: int = 42
const SAMPLE_EVERY: int = 7
const GAITS: Array = [["idle", 0.0], ["walk", 2.0], ["run", 5.0], ["Title_Idle", 0.0]]
const TITLE_CLIP: String = "Title_Idle"
const HC := preload("res://scripts/tests/hold_clearance.gd")


func _initialize() -> void:
	_run()


func _run() -> void:
	var scene: Node = (load(SCENE) as PackedScene).instantiate()
	root.add_child(scene)
	for i: int in SETTLE_FRAMES:
		await process_frame
	var player: Node3D = null
	for p: Node in scene.get_tree().get_nodes_in_group("player"):
		p.set_physics_process(false)
		p.set_process(false)
		player = p as Node3D
	var rig = scene.find_children("Avatar", "", true, false)[0].get("rig")
	rig.pose.keep_bones = true
	var tries: PackedStringArray = OS.get_cmdline_user_args()
	if tries.is_empty():
		tries.append("")
	for t: String in tries:
		if not t.is_empty():
			var v: PackedFloat64Array = []
			for n: String in t.split(","):
				v.append(float(n))
			rig.set("_stock_from_shoulder", Vector3(v[0], v[1], v[2]))
			if v.size() >= 6:
				rig.pose.pole = Vector3(v[3], v[4], v[5]).normalized()
			print("TRY ", t)
		for gait: Array in GAITS:
			rig.stand_clip = TITLE_CLIP if gait[0] == TITLE_CLIP else ""
			rig.anim_state = ""
			print("%s: %s" % [gait[0], await _measure(rig, player, float(gait[1]), POSE_FRAMES)])
	quit()


## Walks the player at `speed` for `frames` frames, measuring every SAMPLE_EVERY; the worst count per part.
func _measure(rig, player: Node3D, speed: float, frames: int) -> String:
	var shape: Dictionary = HC.rifle_shape(rig.weapon)
	var points: PackedVector3Array = HC.rifle_points(rig.weapon)
	var start: Vector3 = player.global_position
	var forward: Vector3 = -(rig.global_basis.z as Vector3).normalized()
	var worst: Dictionary = {}
	for i: int in frames:
		await process_frame
		player.global_position += forward * speed * rig.get_process_delta_time()
		if i % SAMPLE_EVERY != SAMPLE_EVERY - 1:
			continue
		var body: Dictionary = HC.posed_body(rig)
		var a: Dictionary = HC.body_in_rifle(rig, body, shape, PARTS)
		var b: Dictionary = HC.rifle_in_body(rig, body, points, PARTS)
		for k: String in PARTS:
			worst[k] = maxi(int(worst.get(k, 0)), int(a[k]) + int(b[k]))
	player.global_position = start
	var out: String = ""
	for k: String in PARTS:
		if int(worst[k]) > 0:
			out += "%s=%d " % [k.trim_prefix("mixamorig_"), worst[k]]
	return out if out != "" else "none"
