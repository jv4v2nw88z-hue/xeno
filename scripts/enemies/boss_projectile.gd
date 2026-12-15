class_name BossProjectile
extends Node3D
## A slow glob the act boss spits (Boss, "spit" attack). It flies straight along the ground plane at
## `speed`, leaves a short trail of red enemy points (it has no body, so the trail is how you see it
## in the dark), stops at the first wall (physics layer 1) and hurts the player once if it passes
## within `hit_radius` of them. Made in code by Boss; tuning comes from data/enemies.json
## boss_act1.spit (PLACEHOLDER numbers).

## Only the world blocks it.
const WORLD_MASK: int = 1 << 0
const GROUP: StringName = &"boss_projectile"

## It hit a wall or the player (`hit_player`), or ran out of range (false), and is gone.
signal ended(hit_player: bool)

var direction: Vector3 = Vector3.FORWARD
var speed: float = 0.0
var range_m: float = 0.0
var hit_radius: float = 0.0
var damage: float = 0.0
var trail_interval: float = 0.0
var trail_lifetime: float = 0.0
var hit_player: bool = false

var _travelled: float = 0.0
var _trail_left: float = 0.0
var _query: PhysicsRayQueryParameters3D
var _cloud: PointCloud


func _ready() -> void:
	add_to_group(GROUP)
	_query = PhysicsRayQueryParameters3D.new()
	_query.collision_mask = WORLD_MASK
	_cloud = get_tree().get_first_node_in_group(PointCloud.GROUP) as PointCloud


func _physics_process(delta: float) -> void:
	var step: Vector3 = direction * speed * delta
	var from: Vector3 = global_position
	_query.from = from
	_query.to = from + step
	var wall: Dictionary = get_world_3d().direct_space_state.intersect_ray(_query)
	if not wall.is_empty():
		_splash(wall["position"], false)
		return
	global_position = from + step
	_travelled += step.length()
	_trail_left -= delta
	if _trail_left <= 0.0 and _cloud != null:
		_trail_left = trail_interval
		_cloud.add_point(global_position, PointCloud.PointType.ENEMY, trail_lifetime)
	var player := get_tree().get_first_node_in_group(Player.GROUP) as Player
	if player != null and not player.dead:
		var flat: Vector3 = player.global_position - global_position
		flat.y = 0.0
		if flat.length() <= hit_radius:
			hit_player = player.take_damage(damage, global_position)
			_splash(global_position, hit_player)
			return
	if _travelled >= range_m:
		ended.emit(false)
		queue_free()


func _splash(pos: Vector3, hit: bool) -> void:
	if _cloud != null:
		_cloud.add_point(pos, PointCloud.PointType.ENEMY, trail_lifetime)
	ended.emit(hit)
	queue_free()
