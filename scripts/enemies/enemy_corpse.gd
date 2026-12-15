class_name EnemyCorpse
extends Node3D
## What is left of a killed enemy for a moment: a copy of its model playing "death", painted into
## the shared point cloud as red snapshots while it falls, so a kill in the dark shows the body
## going down. The enemy itself is freed at once (Enemy._die), so this lives beside it. Visuals only:
## no collision, no group, nothing hears or hits it. The model stays on the unseen render layer.
## The first snapshot is painted on the spot (setup), the rest at data/enemy_models.json
## corpse.snapshot_at (fractions of the death animation), then it frees itself.
## A model can have another death clip that plays instead some of the time
## (corpse.death_variants: clip and chance, by model scene name).

const DATA_FILE: String = "enemy_models"
const DEATH: StringName = &"death"

var model: Node3D
var snapshots_painted: int = 0
## The death clip that plays (death, or the model's variant).
var clip: StringName = DEATH

var _shell: ModelShell
var _cloud: PointCloud
var _points: int
var _lifetime: float
var _length: float = 0.0
var _age: float = 0.0
var _times: PackedFloat32Array = PackedFloat32Array()
var _next: int = 0
var _linger: float


## Copies `source` (an enemy's Model, at its place under the enemy) and paints the first snapshot. `points` and `lifetime` are the
## enemy's death_burst numbers; later snapshots use corpse.snapshot_points_mult of them.
func setup(source: Node3D, cloud: PointCloud, points: int, lifetime: float) -> void:
	name = "Corpse"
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
	if _age >= _length + _linger:
		queue_free()


func _paint(count: int) -> void:
	if _shell == null or _cloud == null or not is_instance_valid(_cloud):
		return
	snapshots_painted += 1
	var xform: Transform3D = global_transform
	for local_pos: Vector3 in _shell.points(count, self):
		_cloud.add_point(xform * local_pos, PointCloud.PointType.ENEMY, _lifetime)
