class_name EnemyCorpse
extends Node3D
## What is left of a killed enemy: a copy of its model playing "death", painted into the shared
## point cloud as red snapshots while it falls, so a kill in the dark shows the body going down.
## The enemy itself is freed at once (Enemy._die), so this lives beside it. Visuals only: no
## collision, nothing hears or hits it. The model stays on the unseen render layer.
## The first snapshot is painted on the spot (setup), the rest at data/enemy_models.json
## corpse.snapshot_at (fractions of the death animation). Then the body stays where it fell, in its
## last pose, until the floor changes (Events.floor_transition_started): each later pulse that
## reaches it in line of sight repaints it when the wave gets there. Its surface points are sampled
## once when it settles and reused for every repaint. At most corpse.max_bodies stay; the oldest goes first.
## A model can have another death clip that plays instead some of the time
## (corpse.death_variants: clip and chance, by model scene name).

const DATA_FILE: String = "enemy_models"
const DEATH: StringName = &"death"
const GROUP: StringName = &"enemy_corpse"
## Line-of-sight rays for repaints see only the world layer (1).
const WORLD_MASK: int = 1 << 0

var model: Node3D
var snapshots_painted: int = 0
## The death clip that plays (death, or the model's variant).
var clip: StringName = DEATH
## True once the death clip has played out and the body lies still.
var settled: bool = false
## Repaints by later pulses so far (tests and debug).
var rescans: int = 0

## Kill order across all corpses, so the cap removes the oldest.
static var _next_serial: int = 0
var serial: int = 0

var _shell: ModelShell
var _cloud: PointCloud
var _points: int
var _lifetime: float
var _length: float = 0.0
var _age: float = 0.0
var _times: PackedFloat32Array = PackedFloat32Array()
var _next: int = 0
var _linger: float
## The body's surface as it lies, in this node's space (sampled once when it settles).
var _rest_points: PackedVector3Array = PackedVector3Array()
## Repaints waiting for their pulse wave to arrive: [time due on _age, point lifetime].
var _pending: Array[Vector2] = []


## Copies `source` (an enemy's Model, at its place under the enemy) and paints the first snapshot. `points` and `lifetime` are the
## enemy's death_burst numbers; later snapshots use corpse.snapshot_points_mult of them.
func setup(source: Node3D, cloud: PointCloud, points: int, lifetime: float) -> void:
	name = "Corpse"
	serial = _next_serial
	_next_serial += 1
	add_to_group(GROUP)
	_enforce_cap()
	if not Events.scan_started.is_connected(_on_scan_started):
		Events.scan_started.connect(_on_scan_started)
	if not Events.floor_transition_started.is_connected(_on_floor_transition_started):
		Events.floor_transition_started.connect(_on_floor_transition_started)
	_cloud = cloud
	_points = points
	_lifetime = lifetime
	_linger = Data.num(DATA_FILE, "corpse.linger_s")
	# A fresh copy of the model's own scene: the live one may carry children added at run time
	# (a lit moment's LitCopy meshes), which can't be duplicated with it.
	if source.scene_file_path.is_empty():
		model = source.duplicate() as Node3D
	else:
		model = (load(source.scene_file_path) as PackedScene).instantiate() as Node3D
	model.transform = source.transform
	add_child(model)
	_shell = ModelShell.from_model(model)
	var player: AnimationPlayer = EnemyAnimator.find_player(model)
	clip = pick_death_clip(source.scene_file_path, randf())
	if player != null and not player.has_animation(clip):
		clip = DEATH
	if player != null and player.has_animation(clip):
		player.speed_scale = 1.0
		player.play(clip, 0.0)
		player.advance(0.0)
		_length = player.get_animation(clip).length
	_times = Data.floats(DATA_FILE, "corpse.snapshot_at")
	_paint(_points)


## The death clip for the model scene at `scene_path`, given a roll in [0, 1): its variant clip
## when the roll is under the variant's chance, else death.
static func pick_death_clip(scene_path: String, roll: float) -> StringName:
	var key: String = "corpse.death_variants." + scene_path.get_file().get_basename()
	if scene_path.is_empty() or not Data.has_value(DATA_FILE, key):
		return DEATH
	var variant: Dictionary = Data.section(DATA_FILE, key)
	if roll < float(variant["chance"]):
		return StringName(String(variant["clip"]))
	return DEATH


func _process(delta: float) -> void:
	_age += delta
	while _next < _times.size() and _age >= _times[_next] * _length:
		_next += 1
		_paint(roundi(_points * Data.num(DATA_FILE, "corpse.snapshot_points_mult")))
	if not settled and _age >= _length + _linger:
		_settle()
	for i: int in range(_pending.size() - 1, -1, -1):
		if _age >= _pending[i].x:
			_repaint(_pending[i].y)
			_pending.remove_at(i)


## The fall is over: keep the last pose and sample its surface once for later repaints.
func _settle() -> void:
	settled = true
	if _shell != null:
		_rest_points = _shell.points(roundi(_points * Data.num(DATA_FILE, "corpse.rescan_points_mult")), self)


## A scan started somewhere: if its wave reaches this body in line of sight, repaint the body when
## the wave gets here. Once per scan, not per frame.
func _on_scan_started(origin: Vector3, source: Node) -> void:
	if not settled or not (source is PulseEmitter) or _rest_points.is_empty():
		return
	var emitter := source as PulseEmitter
	var aim: Vector3 = global_position + Vector3.UP * Data.num(DATA_FILE, "corpse.rescan_aim_height_m")
	var dist: float = origin.distance_to(aim)
	if dist > emitter.pulse_range_m or emitter.wave_speed <= 0.0:
		return
	if not _clear_line(origin, aim):
		return
	_pending.append(Vector2(_age + dist / emitter.wave_speed, emitter.pulse_lifetime_s))


func _clear_line(from: Vector3, to: Vector3) -> bool:
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(from, to, WORLD_MASK)
	return space.intersect_ray(query).is_empty()


func _repaint(lifetime_s: float) -> void:
	if _cloud == null or not is_instance_valid(_cloud):
		return
	rescans += 1
	var xform: Transform3D = global_transform
	for local_pos: Vector3 in _rest_points:
		_cloud.add_point(xform * local_pos, PointCloud.PointType.ENEMY, lifetime_s)


func _on_floor_transition_started(_from_id: String, _to_id: String) -> void:
	queue_free()


## Frees the oldest bodies beyond corpse.max_bodies (this one counts).
func _enforce_cap() -> void:
	var max_bodies: int = Data.integer(DATA_FILE, "corpse.max_bodies")
	var bodies: Array[EnemyCorpse] = []
	for node: Node in get_tree().get_nodes_in_group(GROUP):
		var body := node as EnemyCorpse
		if body != null and not body.is_queued_for_deletion():
			bodies.append(body)
	if bodies.size() <= max_bodies:
		return
	bodies.sort_custom(func(a: EnemyCorpse, b: EnemyCorpse) -> bool: return a.serial < b.serial)
	for i: int in bodies.size() - max_bodies:
		bodies[i].remove_from_group(GROUP)
		bodies[i].queue_free()


func _paint(count: int) -> void:
	if _shell == null or _cloud == null or not is_instance_valid(_cloud):
		return
	snapshots_painted += 1
	var xform: Transform3D = global_transform
	for local_pos: Vector3 in _shell.points(count, self):
		_cloud.add_point(xform * local_pos, PointCloud.PointType.ENEMY, _lifetime)
