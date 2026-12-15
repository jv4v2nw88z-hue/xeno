extends XenoTestScene
## Test: enemy scans show the body's real shape, not a pill (PulseTag, ModelShell), and the Drifter
## wears its Meshy model (data/enemy_models.json models.drifter) with its red points following the
## animation (a skinned mesh, sampled on the CPU per scan).
## Checks: every enemy type's ray hits snap from its collision capsule onto its model; a pulse's
## shell has more points for a bigger body; the Meshy Drifter's shell moves with its clips; the
## clip choice (move_original, attack) is used; use_meshy false brings back the Blender Drifter;
## a kill's imprint and a fake blip take a model's shape.
## Play (F6): a row of frozen enemies east of you. Pulse (Space) to see each one's shape in red.

const SETTLE_FRAMES: int = 5
const ROW_START := Vector3(30.0, 0.0, -30.0)
const ROW_STEP := Vector3(6.0, 0.0, 0.0)
const SCENES: Array[String] = [
	"res://scenes/enemies/drifter.tscn",
	"res://scenes/enemies/stalker.tscn",
	"res://scenes/enemies/mimic.tscn",
	"res://scenes/enemies/listener.tscn",
	"res://scenes/enemies/swarm.tscn",
	"res://scenes/enemies/sponge.tscn",
	"res://scenes/enemies/boss_act1.tscn",
	"res://scenes/enemies/boss_act2.tscn",
	"res://scenes/enemies/boss_act3.tscn",
	"res://scenes/enemies/boss_act4.tscn",
]
const MESHY_DRIFTER: String = "res://assets/models/enemies/enemy_drifter_meshy.tscn"
const BLENDER_DRIFTER: String = "res://assets/models/enemies/enemy_drifter.tscn"
## A snapped hit lies this close to the model's posed surface (the jitter plus a little).
const SNAP_TOLERANCE_M: float = 0.05
## Rays aimed at a body from this far, from several sides and heights.
const AIM_FROM_M: float = 4.0
const AIM_HEIGHTS: Array[float] = [0.3, 0.9, 1.5]
const AIM_BEARINGS: int = 8
## The Drifter's swing moves its shell by at least this (metres, change in the shell's box).
const POSE_SHELL_CHANGE_M: float = 0.15
const SHELL_SAMPLE: int = 300
## Ray mask for aiming at the enemies (physics layer 3).
const ENEMY_MASK: int = 1 << 2

var _enemies: Array[Enemy] = []


func setup() -> void:
	for i: int in SCENES.size():
		var enemy := (load(SCENES[i]) as PackedScene).instantiate() as Enemy
		add_child(enemy)
		enemy.global_position = ROW_START + ROW_STEP * i
		enemy.set_physics_process(false)
		_enemies.append(enemy)


func run_checks() -> void:
	await wait_physics_frames(SETTLE_FRAMES)
	for enemy: Enemy in _enemies:
		_check_snap(enemy)
	_check_density()
	await _check_meshy_drifter(_enemies[0])
	await _check_fallback()
	_check_imprint_and_blip(_enemies[0])


## Rays from all round land on the collision capsule; each hit shows on the model's surface instead.
func _check_snap(enemy: Enemy) -> void:
	var label: String = enemy.scene_file_path.get_file().get_basename()
	var tag: PulseTag = enemy.tag
	check(tag.has_model_shell(), "%s: has a model shell" % label)
	var space := get_world_3d().direct_space_state
	var hits: int = 0
	var worst: float = 0.0
	var capsule_like: int = 0
	for bearing: int in AIM_BEARINGS:
		var angle: float = TAU * float(bearing) / float(AIM_BEARINGS)
		for height: float in AIM_HEIGHTS:
			var target: Vector3 = enemy.global_position + Vector3(0.0, height, 0.0)
			var from: Vector3 = target + Vector3(cos(angle), 0.0, sin(angle)) * AIM_FROM_M
			var query := PhysicsRayQueryParameters3D.create(from, target, ENEMY_MASK)
			var hit: Dictionary = space.intersect_ray(query)
			if hit.is_empty():
				continue
			hits += 1
			var raw: Vector3 = tag.to_local(hit["position"])
			var shown: Vector3 = tag._hit_local(hit["position"], hits == 1)
			var nearest: float = INF
			for p: Vector3 in tag._surface:
				nearest = minf(nearest, p.distance_to(shown))
			worst = maxf(worst, nearest)
			if shown.distance_to(raw) < PulseTag.SHELL_JITTER_M:
				capsule_like += 1
	check(hits > 0, "%s: rays hit its body (%d)" % [label, hits])
	check(worst < SNAP_TOLERANCE_M, "%s: every hit shows on the model's surface (worst %.3f m off)" % [label, worst])
	check(capsule_like < hits, "%s: hits move off the capsule onto the body (%d of %d stayed)" % [label, capsule_like, hits])


## A boss's shell has more points than a Swarm's; every shell fits the tag's ring buffer.
func _check_density() -> void:
	var swarm: PulseTag = _enemies[4].tag
	var boss: PulseTag = _enemies[6].tag
	check(boss.outline_points() > swarm.outline_points(),
		"a bigger body gets a denser shell (boss %d, swarm %d points)" % [boss.outline_points(), swarm.outline_points()])
	var fits: bool = true
	for enemy: Enemy in _enemies:
		var n: int = enemy.tag.outline_points()
		fits = fits and n >= Data.integer("pulse", "tag_outline_points_min") and n <= Data.integer("pulse", "tag_max_points")
	check(fits, "every shell size is between tag_outline_points_min and tag_max_points")


## The Drifter wears its Meshy model; its shell is skinned and follows the clip that plays.
func _check_meshy_drifter(enemy: Enemy) -> void:
	var model := enemy.get_node("Model") as Node3D
	check(model.scene_file_path == MESHY_DRIFTER, "the Drifter wears its Meshy model")
	var shell := ModelShell.from_model(model)
	check(shell != null and shell.is_skinned(), "its shell is sampled from a skinned mesh")
	var animator := enemy.get_node("Animator") as EnemyAnimator
	check(animator.clip_for(EnemyAnimator.MOVE) == &"move_original" and animator.clip_for(EnemyAnimator.ATTACK) == &"attack",
		"it walks with move_original and strikes with attack (clip_choice)")
	var player: AnimationPlayer = EnemyAnimator.find_player(model)
	player.play(&"idle")
	player.seek(0.0, true)
	var idle_box: AABB = _box(enemy.tag.body_points(SHELL_SAMPLE))
	player.play(&"attack")
	player.seek(player.get_animation(&"attack").length * 0.35, true)
	var swing_box: AABB = _box(enemy.tag.body_points(SHELL_SAMPLE))
	var change: float = (swing_box.position - idle_box.position).length() + (swing_box.end - idle_box.end).length()
	check(change > POSE_SHELL_CHANGE_M, "its red points follow the animation (shell box moved %.2f m)" % change)
	check(idle_box.size.y > 1.5 and idle_box.size.y < 2.1, "it stands about as tall as its capsule (%.2f m)" % idle_box.size.y)
	# Back to the animator's control.
	animator.bind_model()
	await wait_physics_frames(1)


## use_meshy false: a new Drifter wears the Blender model again, and still scans by its shape.
func _check_fallback() -> void:
	var entry: Dictionary = Data.section("enemy_models", "models.drifter")
	entry["use_meshy"] = false
	var enemy := (load(SCENES[0]) as PackedScene).instantiate() as Enemy
	add_child(enemy)
	enemy.set_physics_process(false)
	entry["use_meshy"] = true
	await wait_physics_frames(1)
	var model := enemy.get_node("Model") as Node3D
	check(model.scene_file_path == BLENDER_DRIFTER, "use_meshy false brings back the Blender Drifter")
	check(enemy.tag.has_model_shell() and not ModelShell.from_model(model).is_skinned(),
		"the fallback scans by its own (rigid) model")
	check((enemy.get_node("Animator") as EnemyAnimator).current == EnemyAnimator.IDLE, "and its animator plays idle")
	enemy.queue_free()


## A kill's imprint and a fake blip use the body's model shape, not a capsule.
func _check_imprint_and_blip(enemy: Enemy) -> void:
	var points: PackedVector3Array = enemy.tag.body_points_world(SHELL_SAMPLE)
	var box: AABB = _box(points)
	var flat_width: float = maxf(box.size.x, box.size.z)
	var capsule_width: float = enemy.tag.outline_radius_m * 2.0
	check(not is_equal_approx(flat_width, capsule_width), "world body points take the model's width (%.2f m, capsule %.2f m)" % [flat_width, capsule_width])
	check(box.get_center().distance_to(enemy.global_position + Vector3.UP * box.size.y * 0.5) < 0.5,
		"world body points stand where the enemy stands")


func _box(points: PackedVector3Array) -> AABB:
	var box := AABB(points[0], Vector3.ZERO)
	for p: Vector3 in points:
		box = box.expand(p)
	return box
