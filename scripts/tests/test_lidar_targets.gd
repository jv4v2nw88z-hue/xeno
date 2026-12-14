extends XenoTestScene
## Test: what the pulse paints. Thin enemies at range are crossed by the ring (pulse.json
## stratify_heights: each ray height samples its own slice of a bin, so a 2° bin no longer lets a
## Stalker-thin body slip between rays), at no extra ray cost. Bodies in group "door" (LockedExit)
## become amber DOOR points, not wall.
## Play (F6): the emitter pulses a ring of Stalker-thin posts at 20 m, then a locked exit.

const STALKER_SCENE: PackedScene = preload("res://scenes/enemies/stalker.tscn")
const DOOR_SCENE: PackedScene = preload("res://scenes/levels/objectives/locked_exit.tscn")
## Fixed seed, so the random ray angles and the post layout repeat from run to run.
const RNG_SEED: int = 7031
const TARGET_COUNT: int = 24
const TARGET_RANGE_M: float = 20.0
const PULSES_PER_MODE: int = 4
const MAX_WAVE_FRAMES: int = 240
const SETTLE_FRAMES: int = 3
## Stratified, a Stalker-thin post at 20 m must be crossed on almost every pulse.
const MIN_DETECT_RATE: float = 0.95
## Stratifying must not cost rays: rays per pulse within this factor of the old layout.
const RAY_COST_TOLERANCE: float = 1.1
## Where the locked exit stands, facing the emitter, and how far its points may stray from it.
const DOOR_POSITION: Vector3 = Vector3(0.0, 0.0, 8.0)
const DOOR_HALF_WIDTH_M: float = 1.0
const DOOR_DEPTH_TOLERANCE_M: float = 0.3


## A Stalker's body without its AI: counts the pulse hits it takes.
class ThinPost extends StaticBody3D:
	var hits: int = 0

	func on_pulse_hit(_world_pos: Vector3, _origin: Vector3) -> void:
		hits += 1


@onready var _emitter: PulseEmitter = $Emitter
@onready var _cloud: PointCloud = $PointCloud

var _posts: Array[ThinPost] = []


func setup() -> void:
	seed(RNG_SEED)
	_build_posts()


func run_checks() -> void:
	await wait_physics_frames(SETTLE_FRAMES)
	check(_posts.size() == TARGET_COUNT, "%d Stalker-thin posts stand %.0f m out" % [_posts.size(), TARGET_RANGE_M])

	_emitter.stratify_heights = false
	var before: Vector2 = await _pulse_posts()
	_emitter.stratify_heights = true
	var after: Vector2 = await _pulse_posts()
	print("  thin posts crossed: one angle per bin %.0f %%, stratified %.0f %%; rays a pulse %.0f vs %.0f"
		% [before.x * 100.0, after.x * 100.0, before.y, after.y])
	check(Data.flag("pulse", "stratify_heights"), "pulse.json turns stratified heights on")
	check(after.x >= MIN_DETECT_RATE, "stratified, the pulse crosses a thin post at %.0f m on %.0f %% of pulses (at least %.0f %%)"
		% [TARGET_RANGE_M, after.x * 100.0, MIN_DETECT_RATE * 100.0])
	check(after.x > before.x, "stratified heights cross thin posts more often than one angle per bin (%.0f %% vs %.0f %%)"
		% [after.x * 100.0, before.x * 100.0])
	check(after.y <= before.y * RAY_COST_TOLERANCE, "stratifying costs no extra rays (%.0f vs %.0f a pulse)" % [after.y, before.y])

	await _check_door()


## Fires PULSES_PER_MODE pulses at the posts. Returns (share of post-pulses with a hit, rays a pulse).
func _pulse_posts() -> Vector2:
	var crossed: int = 0
	var rays: int = 0
	for _p: int in PULSES_PER_MODE:
		for post: ThinPost in _posts:
			post.hits = 0
		rays += await _run_pulse()
		for post: ThinPost in _posts:
			if post.hits > 0:
				crossed += 1
	return Vector2(float(crossed) / float(TARGET_COUNT * PULSES_PER_MODE), float(rays) / float(PULSES_PER_MODE))


## One pulse to the end of its wave. Returns the rays it cast.
func _run_pulse() -> int:
	if not _emitter.try_pulse():
		return 0
	var rays: int = 0
	var frames: int = 0
	while _emitter.active and frames < MAX_WAVE_FRAMES:
		await get_tree().physics_frame
		rays += _emitter.last_frame_rays
		frames += 1
	return rays


func _check_door() -> void:
	for post: ThinPost in _posts:
		post.queue_free()
	_posts.clear()
	var door := DOOR_SCENE.instantiate() as Node3D
	add_child(door)
	door.global_position = DOOR_POSITION
	await wait_physics_frames(SETTLE_FRAMES)
	check(door.is_in_group(PointCloud.DOOR_GROUP), "the locked exit is in group \"door\"")
	check(PointCloud.surface_type(door) == PointCloud.PointType.DOOR and PointCloud.surface_type(self) == PointCloud.PointType.WALL,
		"surface_type: a door body is DOOR, anything else WALL")
	var first: int = _cloud.history_types.size()
	await _run_pulse()
	var door_points: int = 0
	var wall_points: int = 0
	for i: int in range(first, _cloud.history_types.size()):
		var p: Vector3 = _cloud.history_positions[i]
		if absf(p.x - DOOR_POSITION.x) > DOOR_HALF_WIDTH_M or absf(p.z - DOOR_POSITION.z) > DOOR_DEPTH_TOLERANCE_M:
			continue
		if _cloud.history_types[i] == PointCloud.PointType.DOOR:
			door_points += 1
		elif _cloud.history_types[i] == PointCloud.PointType.WALL:
			wall_points += 1
	check(door_points > 0 and wall_points == 0, "the pulse paints the locked exit as door points (%d door, %d wall)" % [door_points, wall_points])
	var mat: ShaderMaterial = PointCloud.make_material(false)
	check(Color(mat.get_shader_parameter(&"door_color")).is_equal_approx(SensorPalette.color("door_color")),
		"point materials take the palette's door colour")


## TARGET_COUNT posts on a ring, each in its own sector at a random angle, shaped like a Stalker's
## body (shape and physics layer read from stalker.tscn, so the test follows Agent 2's tuning).
func _build_posts() -> void:
	var stalker := STALKER_SCENE.instantiate() as CollisionObject3D
	var body_shape: Shape3D = null
	var shape_offset: Transform3D = Transform3D.IDENTITY
	for node: Node in stalker.find_children("*", "CollisionShape3D", true, false):
		var cs := node as CollisionShape3D
		if cs.get_parent() == stalker and cs.shape != null:
			body_shape = cs.shape.duplicate()
			shape_offset = cs.transform
			break
	var layer: int = stalker.collision_layer
	stalker.free()
	if body_shape == null:
		return
	var sector: float = TAU / float(TARGET_COUNT)
	for i: int in TARGET_COUNT:
		var post := ThinPost.new()
		post.name = "Post%d" % i
		post.collision_layer = layer
		post.collision_mask = 0
		post.add_to_group(PulseEmitter.ENEMY_GROUP)
		var shape := CollisionShape3D.new()
		shape.shape = body_shape
		shape.transform = shape_offset
		post.add_child(shape)
		add_child(post)
		var angle: float = (float(i) + randf()) * sector
		post.global_position = _emitter.global_position + Vector3(cos(angle), 0.0, sin(angle)) * TARGET_RANGE_M
		_posts.append(post)
