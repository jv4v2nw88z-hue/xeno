extends XenoTestScene
## Test: enemy bodies stay until the next floor (Brian, Dec 15: "When a enemy dies, have there body
## stay there till you move onto the next floor"). EnemyCorpse, data/enemy_models.json corpse.
##  - Every enemy type leaves a body when killed; each plays its death clip and then stays, settled.
##  - A later pulse repaints a body in its line of sight when the wave reaches it, not at once.
##  - A body behind a wall, or out of the pulse's range, is not repainted.
##  - Changing floor (Events.floor_transition_started) clears every body.
##  - At most corpse.max_bodies stay; the oldest goes first.
## Play (F6): the enemies drop dead in a row, a pulse repaints them, then the floor change clears them.

const ENEMIES: PackedStringArray = ["drifter", "stalker", "listener", "mimic", "sponge", "swarm"]
const ENEMY_DIR: String = "res://scenes/enemies/%s.tscn"
const DATA_FILE: String = "enemy_models"
const WALL_LAYER: int = 1
## The row of enemies in front of the emitter, and the one tucked behind a wall.
const ROW_Z_M: float = -6.0
const ROW_SPACING_M: float = 2.5
const HIDDEN_SPOT := Vector3(0.0, 0.0, 8.0)
const WALL_AT := Vector3(0.0, 1.5, 4.0)
const WALL_SIZE := Vector3(6.0, 3.0, 0.4)
const FAR_SPOT := Vector3(200.0, 0.0, 0.0)
const EMITTER_HEIGHT_M: float = 1.2
## Margin waited past the longest death clip, and past the wave's arrival.
const SPARE_FRAMES: int = 30
const ARRIVE_SPARE_S: float = 0.2

var _cloud: PointCloud
var _emitter: PulseEmitter


func run_checks() -> void:
	_cloud = get_tree().get_first_node_in_group(PointCloud.GROUP) as PointCloud
	_cloud.record_history = true
	_add_wall(WALL_AT, WALL_SIZE)
	var holder := Node3D.new()
	holder.position = Vector3(0.0, EMITTER_HEIGHT_M, 0.0)
	add_child(holder)
	_emitter = PulseEmitter.new()
	_emitter.name = "Emitter"
	_emitter.uses_battery = false
	_emitter.ignore_cooldown = true
	_emitter.silent = true
	holder.add_child(_emitter)
	await wait_physics_frames(2)

	var row: Array[EnemyCorpse] = []
	var longest: float = 0.0
	for i: int in ENEMIES.size():
		var x: float = (float(i) - float(ENEMIES.size() - 1) * 0.5) * ROW_SPACING_M
		var corpse: EnemyCorpse = await _kill(ENEMIES[i], Vector3(x, 0.0, ROW_Z_M))
		check(corpse != null, "a killed %s leaves a body" % ENEMIES[i])
		if corpse != null:
			row.append(corpse)
			longest = maxf(longest, _clip_length(corpse))
	var hidden: EnemyCorpse = await _kill("drifter", HIDDEN_SPOT)
	var far: EnemyCorpse = await _kill("drifter", FAR_SPOT)
	check(hidden != null and far != null, "the hidden and far bodies were made")
	if row.size() != ENEMIES.size() or hidden == null or far == null:
		return
	var settle_frames: int = ceili((longest + Data.num(DATA_FILE, "corpse.linger_s")) * Engine.physics_ticks_per_second) + SPARE_FRAMES
	await wait_physics_frames(settle_frames)
	var all_settled: bool = true
	for corpse: EnemyCorpse in row:
		all_settled = all_settled and is_instance_valid(corpse) and corpse.settled
	check(all_settled, "every body is still there and lies still after its death clip")
	check(is_instance_valid(hidden) and is_instance_valid(far), "bodies stay even unseen")

	# A pulse: bodies in sight are repainted when the wave gets there.
	var before: int = _enemy_points()
	check(_emitter.try_pulse(), "the test pulse fires")
	await wait_physics_frames(1)
	var instant_rescans: int = 0
	for corpse: EnemyCorpse in row:
		instant_rescans += corpse.rescans
	check(instant_rescans == 0, "bodies wait for the wave to reach them")
	var travel_s: float = absf(ROW_Z_M) * 2.0 / _emitter.wave_speed + ARRIVE_SPARE_S
	await wait_physics_frames(ceili(travel_s * Engine.physics_ticks_per_second))
	var repainted: int = 0
	for corpse: EnemyCorpse in row:
		if corpse.rescans == 1:
			repainted += 1
	check(repainted == row.size(), "the pulse repaints every body in sight (%d of %d)" % [repainted, row.size()])
	check(_enemy_points() > before, "the repaint adds red body points (%d)" % (_enemy_points() - before))
	check(hidden.rescans == 0, "a body behind a wall is not repainted")
	check(far.rescans == 0, "a body out of range is not repainted")

	# The floor changes: every body goes.
	Events.floor_transition_started.emit("test_floor_a", "test_floor_b")
	await wait_physics_frames(2)
	check(get_tree().get_nodes_in_group(EnemyCorpse.GROUP).is_empty(), "changing floor clears every body")

	await _check_cap()


## More bodies than corpse.max_bodies: the oldest go first.
func _check_cap() -> void:
	var max_bodies: int = Data.integer(DATA_FILE, "corpse.max_bodies")
	var made: Array[EnemyCorpse] = []
	for i: int in max_bodies + 2:
		var stand_in := Node3D.new()
		add_child(stand_in)
		var corpse := EnemyCorpse.new()
		add_child(corpse)
		corpse.setup(stand_in, null, 0, 0.0)
		stand_in.queue_free()
		made.append(corpse)
	await wait_physics_frames(2)
	var kept: int = get_tree().get_nodes_in_group(EnemyCorpse.GROUP).size()
	check(kept == max_bodies, "at most %d bodies stay (%d)" % [max_bodies, kept])
	check(not is_instance_valid(made[0]) and not is_instance_valid(made[1]), "the two oldest went first")
	check(is_instance_valid(made[made.size() - 1]), "the newest stays")
	Events.floor_transition_started.emit("test_floor_a", "test_floor_b")
	await wait_physics_frames(2)


func _kill(kind: String, spot: Vector3) -> EnemyCorpse:
	var enemy := (load(ENEMY_DIR % kind) as PackedScene).instantiate() as Enemy
	add_child(enemy)
	enemy.global_position = spot
	enemy.set_physics_process(false)
	await wait_physics_frames(2)
	var existing: Array[Node] = get_tree().get_nodes_in_group(EnemyCorpse.GROUP)
	enemy.take_damage(enemy.health * 2.0 + 1.0, enemy.global_position, enemy.global_position)
	for node: Node in get_tree().get_nodes_in_group(EnemyCorpse.GROUP):
		if not existing.has(node):
			return node as EnemyCorpse
	return null


func _clip_length(corpse: EnemyCorpse) -> float:
	var player: AnimationPlayer = EnemyAnimator.find_player(corpse.model)
	if player == null or not player.has_animation(corpse.clip):
		return 0.0
	return player.get_animation(corpse.clip).length


func _add_wall(at: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = WALL_LAYER
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.position = at
	add_child(body)


func _enemy_points() -> int:
	var count: int = 0
	for i: int in _cloud.total_written:
		if _cloud.history_types[i] == PointCloud.PointType.ENEMY:
			count += 1
	return count
