class_name Gun
extends Node3D
## A hitscan gun (prototype weapon; WARDEN-7 starts with the assault rifle, docs/04-characters.md).
##
## Sits on the player's aim pivot and fires along its forward (-Z), level with the floor. A shot
## hits the first wall or enemy in range. Enemies get take_damage(amount, hit_pos, from); walls get
## a small splash of short-lived dots, so firing in the dark shows a little of what you hit. Every
## shot is loud: Events.noise_made, with the weapon's noise radius. A brief tracer shows the line.
## Tuning: data/weapons.json (one entry per weapon id); tracer look in data/view.json.

signal shot_fired(from: Vector3, to: Vector3, hit_enemy: bool)

const GROUP: StringName = &"gun"
const DATA_FILE: String = "weapons"
const VIEW_FILE: String = "view"
const ENEMY_GROUP: StringName = &"enemy"
const DAMAGE_METHOD: StringName = &"take_damage"
## Physics layers a bullet hits: 1 world, 3 enemies. Not 2 (the player) or 4 (pickups).
const RAY_MASK: int = (1 << 0) | (1 << 2)
## Shots are ready once the cooldown is under this, so a 0.1 s interval is exactly 6 frames at 60 Hz.
const COOLDOWN_EPSILON_S: float = 0.0001
const AUDIO_FILE: String = "audio"
const SHOT_SOUND: AudioStream = preload("res://assets/audio/sfx/gunshot.wav")

## Key into data/weapons.json.
@export var weapon_id: String = "assault_rifle"

var damage: float
var fire_interval: float
var range_m: float
var noise_radius: float
var cooldown_left: float = 0.0
## Stats for tests and the HUD.
var shots_fired: int = 0
var last_hit_position: Vector3 = Vector3.ZERO

var _impact_points: int
var _impact_spread: float
var _impact_lifetime: float
var _enemy_hit_lifetime: float
var _tracer_time: float
var _tracer_left: float = 0.0
var _tracer_width: float
var _tracer: MeshInstance3D
var _query: PhysicsRayQueryParameters3D
var _point_cloud: PointCloud
var _shot_audio: AudioStreamPlayer


func _ready() -> void:
	add_to_group(GROUP)
	load_weapon(weapon_id)
	_query = PhysicsRayQueryParameters3D.new()
	_query.collision_mask = RAY_MASK
	_query.collide_with_areas = false
	_query.collide_with_bodies = true
	_build_tracer()
	# The player's own gun: not positional, like the ping.
	_shot_audio = AudioStreamPlayer.new()
	_shot_audio.name = "ShotSound"
	_shot_audio.stream = SHOT_SOUND
	_shot_audio.volume_db = Data.num(AUDIO_FILE, "gunshot_volume_db")
	_shot_audio.max_polyphony = Data.integer(AUDIO_FILE, "gunshot_voices")
	add_child(_shot_audio)


func load_weapon(id: String) -> void:
	weapon_id = id
	var key: String = id + "."
	damage = Data.num(DATA_FILE, key + "damage")
	fire_interval = Data.num(DATA_FILE, key + "fire_interval_s")
	range_m = Data.num(DATA_FILE, key + "range_m")
	noise_radius = Data.num(DATA_FILE, key + "noise_radius_m")
	_impact_points = Data.integer(DATA_FILE, key + "impact_points")
	_impact_spread = Data.num(DATA_FILE, key + "impact_spread_m")
	_impact_lifetime = Data.num(DATA_FILE, key + "impact_dot_lifetime_s")
	_enemy_hit_lifetime = Data.num(DATA_FILE, key + "enemy_hit_dot_lifetime_s")
	_tracer_time = Data.num(DATA_FILE, key + "tracer_time_s")


func can_fire() -> bool:
	return cooldown_left <= COOLDOWN_EPSILON_S


## Fires one shot if the gun has cycled. Returns true if it fired.
func try_fire() -> bool:
	if not can_fire():
		return false
	_fire()
	return true


func _physics_process(delta: float) -> void:
	cooldown_left = maxf(cooldown_left - delta, 0.0)
	if _tracer_left > 0.0:
		_tracer_left -= delta
		if _tracer_left <= 0.0:
			_tracer.visible = false


func _fire() -> void:
	cooldown_left += fire_interval
	shots_fired += 1
	var from: Vector3 = global_position
	var forward: Vector3 = -global_basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var to: Vector3 = from + forward * range_m
	_query.from = from
	_query.to = to
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(_query)
	var hit_enemy: bool = false
	if not hit.is_empty():
		to = hit["position"]
		last_hit_position = to
		var collider: Object = hit["collider"]
		if collider is Node and (collider as Node).is_in_group(ENEMY_GROUP):
			hit_enemy = true
			_add_point(to, PointCloud.PointType.ENEMY, _enemy_hit_lifetime)
			if collider.has_method(DAMAGE_METHOD):
				collider.call(DAMAGE_METHOD, damage, to, from)
		else:
			_splash(to, hit["normal"])
	_show_tracer(from, to)
	_shot_audio.play()
	Events.noise_made.emit(from, noise_radius, self)
	shot_fired.emit(from, to, hit_enemy)


## A few dots scattered over the surface around a wall hit. Per shot, not per frame.
func _splash(pos: Vector3, normal: Vector3) -> void:
	var tangent: Vector3 = normal.cross(Vector3.UP)
	if tangent.length_squared() < 0.001:
		tangent = normal.cross(Vector3.RIGHT)
	tangent = tangent.normalized()
	var bitangent: Vector3 = normal.cross(tangent)
	for _n: int in _impact_points:
		var offset: Vector3 = (tangent * randf_range(-1.0, 1.0) + bitangent * randf_range(-1.0, 1.0)) * _impact_spread
		_add_point(pos + offset, PointCloud.PointType.WALL, _impact_lifetime)


func _add_point(pos: Vector3, type: PointCloud.PointType, lifetime: float) -> void:
	if _point_cloud == null:
		_point_cloud = get_tree().get_first_node_in_group(PointCloud.GROUP) as PointCloud
	if _point_cloud != null:
		_point_cloud.add_point(pos, type, lifetime)


func _show_tracer(from: Vector3, to: Vector3) -> void:
	var length: float = from.distance_to(to)
	if length < COOLDOWN_EPSILON_S:
		return
	var dir: Vector3 = (to - from) / length
	var basis := Basis.looking_at(dir, Vector3.UP).scaled_local(Vector3(_tracer_width, _tracer_width, length))
	_tracer.global_transform = Transform3D(basis, (from + to) * 0.5)
	_tracer.visible = true
	_tracer_left = _tracer_time


func _build_tracer() -> void:
	_tracer_width = Data.num(VIEW_FILE, "tracer_width_m")
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Data.color(VIEW_FILE, "tracer_color")
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	box.material = mat
	_tracer = MeshInstance3D.new()
	_tracer.name = "Tracer"
	_tracer.mesh = box
	_tracer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_tracer.top_level = true
	_tracer.visible = false
	add_child(_tracer)
