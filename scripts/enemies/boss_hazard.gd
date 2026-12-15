class_name BossHazard
extends Node3D
## A hazard pool an act boss leaves on the floor (Boss, "pools" attack; Act 4's THE DEEP). It has
## no body: it is a ring of red enemy points, repainted every `paint_interval`, so it shows in the
## dark. Anyone standing inside `radius` (on the ground plane) takes `damage` every `tick_s`
## (the player's own hurt invulnerability still applies). It is gone after `lifetime`.
## Made in code by Boss; tuning comes from data/enemies.json <boss>.pools (PLACEHOLDER numbers).

const GROUP: StringName = &"boss_hazard"
## Height of the ring above the floor.
const RING_HEIGHT_M: float = 0.12
## The ring's points outlive a repaint by this factor, so it never blinks.
const PAINT_OVERLAP: float = 1.5

## The pool hurt the player.
signal hurt

var radius: float = 1.0
var lifetime: float = 1.0
var damage: float = 0.0
var tick_s: float = 0.5
var ring_points: int = 0
var paint_interval: float = 0.3
## Hits it landed (tests and tuning).
var hits: int = 0

var _left: float = 0.0
var _tick_left: float = 0.0
var _paint_left: float = 0.0
var _cloud: PointCloud


func _ready() -> void:
	add_to_group(GROUP)
	_left = lifetime
	_cloud = get_tree().get_first_node_in_group(PointCloud.GROUP) as PointCloud


func _physics_process(delta: float) -> void:
	_left -= delta
	if _left <= 0.0:
		queue_free()
		return
	_paint_left -= delta
	if _paint_left <= 0.0:
		_paint_left = paint_interval
		_paint()
	_tick_left -= delta
	if _tick_left > 0.0:
		return
	_tick_left = tick_s
	var player := get_tree().get_first_node_in_group(Player.GROUP) as Player
	if player == null or player.dead:
		return
	var flat: Vector3 = player.global_position - global_position
	flat.y = 0.0
	if flat.length() <= radius and player.take_damage(damage, global_position):
		hits += 1
		hurt.emit()


func _paint() -> void:
	if _cloud == null or ring_points <= 0:
		return
	var life: float = minf(paint_interval * PAINT_OVERLAP, _left)
	for i: int in ring_points:
		var angle: float = TAU * float(i) / float(ring_points)
		_cloud.add_point(global_position + Vector3(cos(angle) * radius, RING_HEIGHT_M, sin(angle) * radius), PointCloud.PointType.ENEMY, life)
