extends XenoTestScene
## Test: the title screen's 3D stage (TitleStage, scripts/ui/title_stage.gd, data/title.json
## "stage"; docs/title-scene.md). It builds in its own 3D world: WARDEN-7's rig on the stand, every
## stage.pieces row, the lights and the camera. The Meshy rows show their placeholder while the GLB
## is missing and the GLB once it exists. A pulse rings out from WARDEN-7's head and paints the hall
## in lidar points, and the hidden Drifter shows as red enemy points. The camera drifts and the
## tube light flickers within its range. WARDEN-7 plays his Title_Idle clip when his model has it.
## Play (F6): the stage alone, full screen.

const SETTLE_FRAMES: int = 4
const PULSE_FRAMES: int = 150
const DRIFT_FRAMES: int = 60
## Any GLB in the project stands in for a Meshy piece Brian has made.
const STAND_IN_GLB: String = "res://assets/models/kenney_factory/box-large.glb"
const TITLE_IDLE: String = "Title_Idle"

var _stage: TitleStage


func setup() -> void:
	_stage = TitleStage.new()
	_stage.name = "Stage"
	$Layer.add_child(_stage)


func run_checks() -> void:
	for _i: int in SETTLE_FRAMES:
		await get_tree().process_frame
	check(_stage.viewport != null and _stage.viewport.own_world_3d, "the stage renders its own 3D world")
	check(_stage.size.x > 0.0 and _stage.size.y > 0.0, "the stage fills the screen")
	check(_stage.camera != null and _stage.camera.current, "the stage camera is current")

	# WARDEN-7.
	var rig: CharacterRig = _stage.rig
	check(rig != null and rig.character_id != "" and rig.on_stand, "WARDEN-7's rig stands on the stage")
	check(rig.skinned and rig.anim != null, "he is the skinned Meshy model with its clips")
	check(rig.stand_clip == Data.text("title", "stage.warden.stand_clip"), "his stand clip comes from data/title.json")
	if rig.anim != null and rig.anim.current_animation != "":
		var playing: String = rig.anim.current_animation
		check(playing == rig.clip_for(CharacterRig.ANIM_IDLE) or rig.anim.has_animation(TITLE_IDLE),
			"without Title_Idle he plays his idle clip (%s)" % playing)
		# Give the model a Title_Idle (a copy of the idle) and he stands in it.
		var library: AnimationLibrary = rig.anim.get_animation_library(&"")
		if library != null and not rig.anim.has_animation(TITLE_IDLE):
			library.add_animation(TITLE_IDLE, rig.anim.get_animation(playing).duplicate())
		rig._play(CharacterRig.ANIM_IDLE, 0.0)
		check(rig.anim.current_animation == TITLE_IDLE, "with Title_Idle in the model he plays it while standing")

	# Pieces.
	var rows: Array = Data.list("title", "stage.pieces")
	var built: int = 0
	for entry: Variant in rows:
		var row: Dictionary = entry
		if _stage.piece(str(row["id"])) != null:
			built += 1
	check(built == rows.size(), "every stage.pieces row is built (%d of %d)" % [built, rows.size()])
	var meshy_rows: int = 0
	for entry: Variant in rows:
		var row: Dictionary = entry
		var path: String = str(row.get("meshy", ""))
		if path.is_empty():
			continue
		meshy_rows += 1
		check(_stage.uses_meshy(str(row["id"])) == ResourceLoader.exists(path),
			"%s shows its Meshy model only when %s exists" % [row["id"], path])
	check(meshy_rows >= 3, "the turbine, tube light and beacon rows name their Meshy files")
	var swapped: Node3D = _stage.add_piece({"id": "test_swap", "box": [1.0, 1.0, 1.0], "meshy": STAND_IN_GLB, "pos": [6.0, 0.0, 6.0]})
	check(swapped != null and _stage.uses_meshy("test_swap"), "a row whose Meshy GLB exists shows the GLB")
	check(swapped != null and not swapped.find_children("*", "CollisionObject3D", true, false).is_empty(),
		"a Meshy piece gets collision from its meshes, so the lidar paints it")
	var drifter: Node3D = _stage.piece("drifter")
	var drawn: bool = false
	for mi: Node in drifter.find_children("*", "MeshInstance3D", true, false):
		drawn = drawn or (mi as MeshInstance3D).is_visible_in_tree()
	check(not drawn, "the Drifter is never drawn")

	# Lidar.
	var before: int = _stage.lidar.total_written
	_stage.start_pulse()
	check(_stage.is_pulsing(), "a pulse starts")
	await wait_physics_frames(PULSE_FRAMES)
	check(_stage.pulse_count >= 1 and _stage.lidar.total_written - before > 1000, "the pulse paints the hall (%d points)" % (_stage.lidar.total_written - before))
	check(_stage.lidar.enemy_written > 0, "the hidden Drifter shows as red enemy points (%d)" % _stage.lidar.enemy_written)
	check(_stage.lidar.capacity == Data.integer("title", "stage.lidar.buffer") and _stage.lidar.multimesh.instance_count == _stage.lidar.capacity,
		"the points live in a fixed-size buffer (stage.lidar.buffer)")

	# Camera and lights.
	var from: Vector3 = _stage.camera.position
	for _i: int in DRIFT_FRAMES:
		await get_tree().process_frame
	check(not _stage.camera.position.is_equal_approx(from), "the camera drifts")
	var full: float = Data.num("title", "stage.tube_light.energy")
	check(_stage.tube_light.light_energy >= 0.0 and _stage.tube_light.light_energy <= full + 0.001,
		"the tube light stays within its energy (%.2f of %.2f)" % [_stage.tube_light.light_energy, full])
	check(_stage.beacon_spinner != null and _stage.beacon_light.light_color == Data.color("title", "stage.beacon.color"), "the red beacon turns on the back wall")
