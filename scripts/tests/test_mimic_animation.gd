extends XenoTestScene
## Test: the vending machine Mimic's animations (docs/mimic-animation.md; model and clips from
## tools/blender/mimic_vending_anims.py) and how EnemyAnimator plays them. The Mimic wears the Meshy
## model with all 15 clips, the loops loop, and both models keep to the Meshy budgets. Disguised, it
## holds its disguise clip with the plain vending machine prop showing in place of the model; when it
## reveals itself the prop goes and reveal plays once, then idle; it searches, turns on the spot and
## recovers with their own clips; when it disguises again fold plays, then the prop comes back. Its
## strike picks attack or attack_slam, a hit sometimes buckles a leg (flinch_heavy), and its corpse
## sometimes topples (death_flip).
## Play (F6): the Mimic stands 4 m east of the camera with its AI off while the checks drive it; F1
## (debug reveal) shows the models.

const MIMIC_SCENE: String = "res://scenes/enemies/mimic.tscn"
const MODEL_SCENE: String = "res://assets/models/enemies/enemy_mimic_meshy.tscn"
const MESHY: String = "meshy"
const SPOT := Vector3(4.0, 0.0, 0.0)
const SETTLE_FRAMES: int = 6
const CLIPS: Array[StringName] = [&"disguise", &"idle", &"reveal", &"fold", &"move", &"search", &"turn_left",
	&"turn_right", &"attack", &"attack_slam", &"recover", &"flinch", &"flinch_heavy", &"death", &"death_flip"]
const LOOPS: Array[StringName] = [&"disguise", &"idle", &"move", &"search", &"turn_left", &"turn_right"]
## Radians added to the Mimic's yaw each physics frame to make it turn on the spot (well over
## animator.turn_threshold_deg_s at 60 frames a second), and for how many frames.
const TURN_STEP_RAD: float = 0.05
const TURN_FRAMES: int = 8
## Extra time waited past a one-shot clip's end.
const SPARE_S: float = 0.2
## Rolls for the weighted picks (clip_mix): low lands on the first clip, high on the second.
const LOW_ROLL: float = 0.1
const HIGH_ROLL: float = 0.95

var _mimic: Mimic
var _animator: EnemyAnimator
var _player: AnimationPlayer


func setup() -> void:
	_mimic = (load(MIMIC_SCENE) as PackedScene).instantiate() as Mimic
	add_child(_mimic)
	_mimic.global_position = SPOT
	# The animations are under test, not the AI: the checks set its state.
	_mimic.set_physics_process(false)
	_animator = _mimic.get_node("Animator") as EnemyAnimator


func run_checks() -> void:
	await wait_physics_frames(SETTLE_FRAMES)
	_check_model()
	_check_disguised()
	await _check_reveal()
	await _check_search_and_turns()
	await _check_attack_and_recover()
	await _check_fold()
	_check_mixes()


func _model() -> Node3D:
	return _mimic.get_node("Model") as Node3D


func _prop() -> Node3D:
	return _mimic.get_node_or_null(NodePath(Mimic.DISGUISE_PROP_NAME)) as Node3D


static func _triangles(root: Node3D) -> int:
	var total: int = 0
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = (node as MeshInstance3D).mesh
		for surface: int in mesh.get_surface_count():
			total += (mesh.surface_get_arrays(surface)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	return total


func _check_model() -> void:
	var model: Node3D = _model()
	check(model.scene_file_path == MODEL_SCENE, "it wears the Meshy vending machine (%s)" % model.scene_file_path)
	_player = EnemyAnimator.find_player(model)
	var missing: PackedStringArray = []
	for clip: StringName in CLIPS:
		if _player == null or not _player.has_animation(clip):
			missing.append(clip)
	check(missing.is_empty(), "it has all %d clips (missing: %s)" % [CLIPS.size(), ", ".join(missing)])
	if not missing.is_empty():
		return
	var loops_ok: bool = true
	for clip: StringName in CLIPS:
		var loops: bool = _player.get_animation(clip).loop_mode == Animation.LOOP_LINEAR
		loops_ok = loops_ok and loops == LOOPS.has(clip)
	check(loops_ok, "disguise, idle, move, search and the turns loop; the rest play once")
	check(_player.get_animation(&"attack").length > Data.num("enemies", "mimic.attack_windup_s")
		and _player.get_animation(&"attack_slam").length > Data.num("enemies", "mimic.attack_windup_s"),
		"both strikes run past the wind-up, so they land as it ends")
	var tris: int = _triangles(model)
	check(tris > 0 and tris <= Data.integer(MESHY, "categories.enemy.max_tris"), "the model has %d triangles, within the enemy budget" % tris)
	var prop: Node3D = _prop()
	check(prop != null, "it has its disguise prop (models.mimic.disguise_prop)")
	if prop != null:
		var prop_tris: int = _triangles(prop)
		check(prop_tris > 0 and prop_tris <= Data.integer(MESHY, "categories.prop.max_tris"), "the prop has %d triangles, within the prop budget" % prop_tris)
		var unseen: bool = true
		for node: Node in prop.find_children("*", "MeshInstance3D", true, false):
			unseen = unseen and (node as MeshInstance3D).layers == TopDownCamera.UNSEEN_LAYER_BIT
		check(unseen, "the prop is on the unseen render layer only, like the model")


func _check_disguised() -> void:
	check(_mimic.is_disguised() and _animator.current == EnemyAnimator.DISGUISE,
		"disguised, it holds its disguise clip (%s)" % _animator.current)
	check(_animator.folds_played == 0 and _animator.reveals_played == 0, "spawning disguised plays no fold or reveal")
	var prop: Node3D = _prop()
	check(_animator.showing_prop and prop != null and prop.visible and not _model().visible,
		"the vending machine prop shows in place of the model")


func _check_reveal() -> void:
	_mimic.reveal()
	await wait_physics_frames(2)
	check(_animator.last_clip == EnemyAnimator.REVEAL and _animator.reveals_played == 1,
		"waking plays reveal once (%s)" % _animator.last_clip)
	check(not _animator.showing_prop and not _prop().visible and _model().visible, "the prop goes and the model shows")
	await _wait_for_clip(EnemyAnimator.REVEAL)
	check(_animator.current == EnemyAnimator.IDLE, "after reveal it stands in idle (%s)" % _animator.current)


func _check_search_and_turns() -> void:
	_mimic.state = Enemy.State.SEARCHING
	await wait_physics_frames(2)
	check(_animator.current == EnemyAnimator.SEARCH, "searching on the spot plays search (%s)" % _animator.current)
	_mimic.state = Enemy.State.IDLE
	var left: StringName = await _turn(TURN_STEP_RAD)
	check(left == EnemyAnimator.TURN_LEFT, "turning left on the spot plays turn_left (%s)" % left)
	var right: StringName = await _turn(-TURN_STEP_RAD)
	check(right == EnemyAnimator.TURN_RIGHT, "turning right plays turn_right (%s)" % right)
	await wait_physics_frames(2)
	check(_animator.current == EnemyAnimator.IDLE, "it stops turning and stands in idle again (%s)" % _animator.current)


func _turn(step: float) -> StringName:
	for i: int in TURN_FRAMES:
		_mimic.rotation.y += step
		await get_tree().physics_frame
	return _animator.current


func _check_attack_and_recover() -> void:
	_mimic.state = Enemy.State.WINDUP
	await wait_physics_frames(2)
	check(_animator.last_clip in [EnemyAnimator.ATTACK, &"attack_slam"], "a wind-up strikes with attack or attack_slam (%s)" % _animator.last_clip)
	_mimic.state = Enemy.State.RECOVERING
	await wait_physics_frames(2)
	check(_animator.last_clip == EnemyAnimator.RECOVER, "the recovery plays recover (%s)" % _animator.last_clip)
	await _wait_for_clip(EnemyAnimator.RECOVER)
	_mimic.state = Enemy.State.IDLE
	await wait_physics_frames(2)
	check(_animator.current == EnemyAnimator.IDLE, "then idle (%s)" % _animator.current)


func _check_fold() -> void:
	_mimic.disguise()
	await wait_physics_frames(2)
	check(_animator.last_clip == EnemyAnimator.FOLD and _animator.folds_played == 1,
		"disguising again plays fold once (%s)" % _animator.last_clip)
	check(not _animator.showing_prop and _model().visible, "the model stays in view while it folds")
	await _wait_for_clip(EnemyAnimator.FOLD)
	check(_animator.current == EnemyAnimator.DISGUISE and _animator.showing_prop and _prop().visible and not _model().visible,
		"once folded it holds disguise and the prop is back")


func _check_mixes() -> void:
	check(_animator.start_clip_for(EnemyAnimator.ATTACK, LOW_ROLL) == EnemyAnimator.ATTACK
		and _animator.start_clip_for(EnemyAnimator.ATTACK, HIGH_ROLL) == &"attack_slam",
		"animator.clip_mix splits its strikes between attack and attack_slam")
	check(_animator.start_clip_for(EnemyAnimator.FLINCH, LOW_ROLL) == EnemyAnimator.FLINCH
		and _animator.start_clip_for(EnemyAnimator.FLINCH, HIGH_ROLL) == &"flinch_heavy",
		"and its hits between flinch and flinch_heavy")
	var variant: String = "corpse.death_variants.enemy_mimic_meshy."
	check(Data.text("enemy_models", variant + "clip") == "death_flip" and Data.num("enemy_models", variant + "chance") > 0.0
		and _player != null and _player.has_animation(&"death_flip"), "some of its corpses topple over (death_flip)")


func _wait_for_clip(clip: StringName) -> void:
	var length: float = _player.get_animation(clip).length if _player != null and _player.has_animation(clip) else 0.0
	await wait_physics_frames(ceili((length + SPARE_S) * Engine.physics_ticks_per_second))
