extends XenoTestScene
## Test: the enemy and boss models (assets/models/enemies/, tools/blender/build_enemy_models.py).
## Every enemy scene carries its model on the unseen render layer only, with idle, move, attack and
## death; scans take the model's shape and pose (PulseTag through ModelShell); EnemyAnimator plays
## the right animation for the enemy's state; a kill leaves an EnemyCorpse that paints the body
## falling, then frees itself.
## Play (F6): every enemy stands in a row east of you, frozen (their AI is off). Pulse (Space) to
## see each one's real outline in red; F1 (debug reveal, DebugHud) shows the models themselves.

const SETTLE_FRAMES: int = 5
const ANIM_FRAMES: int = 20
const LIT_FRAMES: int = 5
## Characters stay under this many triangles (docs/11-asset-pipeline.md "Polycount").
const MAX_TRIANGLES: int = 10000
const SHELL_SAMPLE: int = 400
## Jitter plus a little: a shell point may lie this far outside the posed model's box.
const SHELL_SLACK_M: float = 0.05
## The posed model's footprint is centred over its collision capsule within this.
const CENTRE_TOLERANCE_M: float = 0.25
## A shell point lies within the collision radius times this, horizontally.
const FOOTPRINT_SPREAD: float = 2.5
## A skinned model's surface lies within this of its bones' joints (flesh, hands, the top of the head).
const SKIN_SLACK_M: float = 0.35
## A moving pose differs from the idle pose by at least this (metres, summed over parts).
const POSE_CHANGE_M: float = 0.01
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
const ANIMATIONS: Array[StringName] = [&"idle", &"move", &"attack", &"death"]

var _enemies: Array[Enemy] = []
var _lit: LitLayer

@onready var _cloud: PointCloud = $PointCloud


func setup() -> void:
	_cloud.record_history = true
	_lit = LitLayer.new()
	add_child(_lit)
	for i: int in SCENES.size():
		var enemy := (load(SCENES[i]) as PackedScene).instantiate() as Enemy
		add_child(enemy)
		enemy.global_position = ROW_START + ROW_STEP * i
		# The models are under test, not the AI: hold every enemy still.
		enemy.set_physics_process(false)
		_enemies.append(enemy)


func run_checks() -> void:
	await wait_physics_frames(SETTLE_FRAMES)
	for enemy: Enemy in _enemies:
		_check_model(enemy)
	await _check_animator(_enemies[0])
	await _check_frozen(_enemies[1])
	await _check_kill(_enemies[0])


## The model is there, unseen, complete and within budget, and the scan draws its shape.
func _check_model(enemy: Enemy) -> void:
	var label: String = enemy.scene_file_path.get_file().get_basename()
	var model := enemy.get_node_or_null("Model") as Node3D
	check(model != null, "%s: has a Model" % label)
	if model == null:
		return
	var body := enemy.get_node("Body") as MeshInstance3D
	check(not body.visible and body.layers == TopDownCamera.UNSEEN_LAYER_BIT,
		"%s: the old stand-in body is hidden and still unseen" % label)
	var unseen: bool = true
	var triangles: int = 0
	for node: Node in model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		unseen = unseen and mi.layers == TopDownCamera.UNSEEN_LAYER_BIT
		for surface: int in mi.mesh.get_surface_count():
			triangles += (mi.mesh.surface_get_arrays(surface)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	check(unseen, "%s: every model mesh is on the unseen render layer only" % label)
	check(triangles > 0 and triangles <= MAX_TRIANGLES, "%s: %d triangles, within budget" % [label, triangles])
	var player: AnimationPlayer = EnemyAnimator.find_player(model)
	var has_all: bool = player != null
	for anim_name: StringName in ANIMATIONS:
		has_all = has_all and player.has_animation(anim_name)
	check(has_all, "%s: has idle, move, attack and death" % label)
	if has_all:
		check(player.get_animation(&"idle").loop_mode == Animation.LOOP_LINEAR
			and player.get_animation(&"death").loop_mode == Animation.LOOP_NONE,
			"%s: idle loops, death plays once" % label)
	check(enemy.get_node_or_null("Animator") is EnemyAnimator, "%s: has an EnemyAnimator" % label)

	# The scan shell follows the model, not the capsule.
	var tag: PulseTag = enemy.tag
	check(tag.has_model_shell(), "%s: its scan shell comes from the model" % label)
	var shape := (enemy.get_node("CollisionShape3D") as CollisionShape3D).shape
	var radius: float = tag.outline_radius_m
	if shape is CapsuleShape3D:
		radius = (shape as CapsuleShape3D).radius
	var box: AABB = _posed_bounds(model, enemy).grow(SHELL_SLACK_M)
	var outside: int = 0
	var stray: int = 0
	var centre := Vector2.ZERO
	var points: PackedVector3Array = tag.body_points(SHELL_SAMPLE)
	for p: Vector3 in points:
		if not box.has_point(p):
			outside += 1
		if Vector2(p.x, p.z).length() > radius * FOOTPRINT_SPREAD:
			stray += 1
	check(outside == 0, "%s: every shell point lies on the model as posed (%d outside)" % [label, outside])
	check(stray == 0, "%s: the shell stays over its hitbox (%d strays)" % [label, stray])
	var footprint: AABB = _posed_bounds(model, enemy)
	centre = Vector2(footprint.get_center().x, footprint.get_center().z)
	check(centre.length() < CENTRE_TOLERANCE_M,
		"%s: the model stands centred over its collision capsule (%.2f m off)" % [label, centre.length()])


## Idle at rest, move while it walks, attack on a wind-up, and the pose really changes.
func _check_animator(enemy: Enemy) -> void:
	var animator := enemy.get_node("Animator") as EnemyAnimator
	var model := enemy.get_node("Model") as Node3D
	check(animator.current == EnemyAnimator.IDLE, "a standing enemy plays idle")
	var rest: Array[Transform3D] = _pose(model)
	enemy.velocity = Vector3(enemy.move_speed, 0.0, 0.0)
	await wait_physics_frames(ANIM_FRAMES)
	check(animator.current == EnemyAnimator.MOVE, "a walking enemy plays move")
	check(_pose_change(rest, _pose(model)) > POSE_CHANGE_M, "walking moves its parts")
	enemy.velocity = Vector3.ZERO
	enemy.state = Enemy.State.WINDUP
	await wait_physics_frames(2)
	check(animator.current == EnemyAnimator.ATTACK and animator.attacks_played == 1,
		"a wind-up starts the attack animation")
	enemy.state = Enemy.State.RECOVERING
	await wait_physics_frames(2)
	enemy.state = Enemy.State.WINDUP
	await wait_physics_frames(2)
	check(animator.attacks_played == 2, "the next wind-up starts it again")
	enemy.state = Enemy.State.IDLE
	await wait_physics_frames(2)
	check(animator.current == EnemyAnimator.IDLE, "back to idle once the attack is over")


## A Stalker frozen in a pulse holds its pose.
func _check_frozen(enemy: Enemy) -> void:
	var model := enemy.get_node("Model") as Node3D
	enemy.velocity = Vector3(enemy.move_speed, 0.0, 0.0)
	await wait_physics_frames(ANIM_FRAMES)
	enemy.state = Enemy.State.FROZEN
	await wait_physics_frames(2)
	var held: Array[Transform3D] = _pose(model)
	await wait_physics_frames(ANIM_FRAMES)
	check(_pose_change(held, _pose(model)) < POSE_CHANGE_M, "a frozen enemy holds its pose")
	enemy.state = Enemy.State.IDLE
	enemy.velocity = Vector3.ZERO


## A kill leaves a corpse that paints the body as it falls, then stays until the floor changes.
func _check_kill(enemy: Enemy) -> void:
	var points_before: int = _enemy_points()
	var burst: int = enemy.death_burst_points
	# Lit by gunfire first: the light hangs lit copies under the model's parts (scripts/fx/).
	_lit.muzzle(self, enemy.global_position)
	await wait_physics_frames(LIT_FRAMES)
	var lit_copies: int = enemy.get_node("Model").find_children("LitCopy", "MeshInstance3D", true, false).size()
	check(lit_copies > 0, "gunfire light shows the model itself (%d lit parts)" % lit_copies)
	enemy.take_damage(enemy.health * 2.0 + 1.0, enemy.global_position, enemy.global_position)
	var corpse: EnemyCorpse = null
	for child: Node in get_children():
		if child is EnemyCorpse:
			corpse = child as EnemyCorpse
	check(corpse != null, "a kill leaves a corpse beside it (even while it is lit)")
	if corpse == null:
		return
	check(_enemy_points() - points_before >= burst, "the corpse paints the body at once (%d points)"
		% (_enemy_points() - points_before))
	var player: AnimationPlayer = EnemyAnimator.find_player(corpse.model)
	# death, or the model's death variant some of the time (corpse.death_variants; test_anim_extras).
	check(player != null and player.current_animation == corpse.clip and corpse.clip in [&"death", &"death_blast"],
		"the corpse plays its death clip (%s)" % corpse.clip)
	var length: float = player.get_animation(&"death").length if player != null else 0.0
	var frames: int = ceili((length + Data.num("enemy_models", "corpse.linger_s")) * Engine.physics_ticks_per_second) + ANIM_FRAMES
	var snapshots: int = Data.floats("enemy_models", "corpse.snapshot_at").size() + 1
	await wait_physics_frames(frames)
	check(is_instance_valid(corpse) and corpse.settled, "the corpse stays where it fell once it has fallen")
	check(_enemy_points() - points_before > burst, "it painted more snapshots while falling (%d snapshots planned)" % snapshots)
	if is_instance_valid(corpse):
		Events.floor_transition_started.emit("test_floor_a", "test_floor_b")
		await wait_physics_frames(2)
	check(not is_instance_valid(corpse), "the corpse goes when the floor changes")


func _enemy_points() -> int:
	var count: int = 0
	for i: int in _cloud.total_written:
		if _cloud.history_types[i] == PointCloud.PointType.ENEMY:
			count += 1
	return count


## The box around a model's meshes as posed now, in `space`'s local coordinates. A skinned mesh
## (a Meshy model) is boxed by its skeleton's joints as posed, grown by SKIN_SLACK_M, which
## checks the shell against the bones on its own (not against ModelShell's skinning).
func _posed_bounds(model: Node3D, space: Node3D) -> AABB:
	var to_space: Transform3D = space.global_transform.affine_inverse()
	var box := AABB()
	var first: bool = true
	for node: Node in model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		var part_box: AABB = (to_space * mi.global_transform) * mi.get_aabb()
		var skeleton := mi.get_node_or_null(mi.skeleton) as Skeleton3D if mi.skin != null else null
		if skeleton != null:
			var to_bones: Transform3D = to_space * skeleton.global_transform
			part_box = AABB(to_bones * skeleton.get_bone_global_pose(0).origin, Vector3.ZERO)
			for bone: int in skeleton.get_bone_count():
				part_box = part_box.expand(to_bones * skeleton.get_bone_global_pose(bone).origin)
			part_box = part_box.grow(SKIN_SLACK_M)
		box = part_box if first else box.merge(part_box)
		first = false
	return box


## Every part's transform, and every bone's pose for a skinned model.
func _pose(model: Node3D) -> Array[Transform3D]:
	var pose: Array[Transform3D] = []
	for node: Node in model.find_children("*", "MeshInstance3D", true, false):
		pose.append((node as Node3D).transform)
	for node: Node in model.find_children("*", "Skeleton3D", true, false):
		var skeleton := node as Skeleton3D
		for bone: int in skeleton.get_bone_count():
			# Bone poses are in the skeleton's units; scale to metres for the change threshold.
			var global := skeleton.global_transform * skeleton.get_bone_global_pose(bone)
			pose.append(Transform3D(global.basis.orthonormalized(), global.origin))
	return pose


func _pose_change(a: Array[Transform3D], b: Array[Transform3D]) -> float:
	var total: float = 0.0
	for i: int in mini(a.size(), b.size()):
		total += a[i].origin.distance_to(b[i].origin) + (a[i].basis.x - b[i].basis.x).length()
	return total
