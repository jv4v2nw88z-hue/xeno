class_name GhostTrail
extends Node
## The ghost trail upgrade (data/mods.json "ghost_trail"): an enemy you tag leaves a path. For
## follow_s after each tag (Events.enemy_tagged) a dim ghost dot (PointCloud GHOST) is dropped at
## its feet every drop_interval_s, and each dot lasts trail_lifetime_s, so you see where it went
## after its outline fades. RunUpgrades adds it and calls set_level() when the build changes.
## Cost: one point per followed enemy per drop, never a loop over the cloud.

const MOD_ID: String = "ghost_trail"
const ENEMY_GROUP: StringName = &"enemy"
## Height of a trail dot above the enemy's origin (its feet).
const DOT_HEIGHT_M: float = 0.05

var level: int = 0
var trail_lifetime_s: float = 0.0
var follow_s: float = 0.0
var drop_interval_s: float = 0.0
## Trail dots written so far (tests and debug).
var dots_written: int = 0

var _cloud: PointCloud
## Followed enemies: instance id -> [node, seconds left to follow, seconds to the next drop].
var _followed: Dictionary[int, Array] = {}


func _ready() -> void:
	Events.enemy_tagged.connect(_on_enemy_tagged)


func set_level(new_level: int) -> void:
	level = new_level
	trail_lifetime_s = UpgradeRules.level_value(MOD_ID, level, "trail_lifetime_s", 0.0)
	follow_s = UpgradeRules.level_value(MOD_ID, level, "follow_s", 0.0)
	drop_interval_s = UpgradeRules.level_value(MOD_ID, level, "drop_interval_s", 0.0)
	if level <= 0:
		_followed.clear()


## Enemies leaving a trail right now.
func followed_count() -> int:
	return _followed.size()


func _on_enemy_tagged(enemy: Node3D, _distance: float) -> void:
	if level <= 0 or enemy == null or not is_instance_valid(enemy):
		return
	var id: int = enemy.get_instance_id()
	if _followed.has(id):
		_followed[id][1] = follow_s
		return
	_followed[id] = [enemy, follow_s, 0.0]


func _physics_process(delta: float) -> void:
	if _followed.is_empty():
		return
	if _cloud == null or not is_instance_valid(_cloud):
		_cloud = get_tree().get_first_node_in_group(PointCloud.GROUP) as PointCloud
	for id: int in _followed.keys():
		var entry: Array = _followed[id]
		# Check the raw entry before casting: "as" on a freed (killed) enemy is a script error.
		var raw: Variant = entry[0]
		if not is_instance_valid(raw):
			_followed.erase(id)
			continue
		var enemy := raw as Node3D
		if enemy == null or not enemy.is_inside_tree() or not enemy.is_in_group(ENEMY_GROUP):
			_followed.erase(id)
			continue
		entry[1] = float(entry[1]) - delta
		entry[2] = float(entry[2]) - delta
		if float(entry[2]) <= 0.0:
			entry[2] = drop_interval_s
			if _cloud != null:
				_cloud.add_point(enemy.global_position + Vector3.UP * DOT_HEIGHT_M, PointCloud.PointType.GHOST, trail_lifetime_s)
				dots_written += 1
		if float(entry[1]) <= 0.0:
			_followed.erase(id)
