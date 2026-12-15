class_name CombatFx
extends Node
## Shot, hit and death effects (docs/08-art-audio.md). Listens, changes nothing in gameplay:
##   - every Gun's shot_fired: a muzzle flash sprite, a muzzle light (LitLayer.muzzle) and a spray
##     of sparks where the shot ended (amber on a wall, red on an enemy, none in open air).
##   - Events.enemy_killed: a spray of red sparks that fly and fall (the cloud's own death dots
##     can't move), a red shock ring on the floor, and a last-seen imprint of the body (ghost
##     points over its outline) that lingers. A boss gets all of it bigger and shakes the camera.
## Sparks are GPU particles from small pools. Tuning: data/fx.json "combat". Added by VisualFx.

const DATA_FILE: String = "fx"
const KEY: String = "combat."
const GRAVITY: Vector3 = Vector3(0.0, -9.8, 0.0)
const BOSS_GROUP: StringName = &"boss"
const SPARK_SPREAD_DEG: float = 55.0
const DEATH_SPREAD_DEG: float = 180.0
const SEEN_LAYER_BIT: int = 1
## A shot counts as hitting something when it stops this far short of its full range.
const RANGE_EPSILON_M: float = 0.05
const DEATH_RING_SPEED_MULT: float = 1.0
const FLASH_BRIGHTNESS: float = 5.0

## Counters for tests.
var shots_seen: int = 0
var sparks_fired: int = 0
var deaths_seen: int = 0
var imprints_written: int = 0

var lit_layer: LitLayer
var wave_fronts: WaveFronts

var _spark_pool: Array[GPUParticles3D] = []
var _death_pool: Array[GPUParticles3D] = []
var _spark_next: int = 0
var _death_next: int = 0
var _flashes: Dictionary = {}
var _flash_left: Dictionary = {}
var _flash_s: float
var _wall_color: Color
var _enemy_color: Color


func _ready() -> void:
	_flash_s = Data.num(DATA_FILE, KEY + "muzzle_flash_s")
	_wall_color = Data.color(DATA_FILE, KEY + "spark_wall_color")
	_enemy_color = Data.color(DATA_FILE, KEY + "spark_enemy_color")
	var pool: int = Data.integer(DATA_FILE, KEY + "spark_pool")
	for i: int in pool:
		_spark_pool.append(_make_particles("Sparks%d" % i, Data.integer(DATA_FILE, KEY + "spark_amount"),
			Data.num(DATA_FILE, KEY + "spark_lifetime_s"), Data.num(DATA_FILE, KEY + "spark_speed_mps"),
			Data.num(DATA_FILE, KEY + "spark_size_m"), SPARK_SPREAD_DEG))
	var boss_mult: float = Data.num(DATA_FILE, KEY + "boss_death_mult")
	# Two for ordinary deaths, one big one for bosses (last).
	for i: int in 3:
		var mult: float = boss_mult if i == 2 else 1.0
		_death_pool.append(_make_particles("Death%d" % i, int(Data.integer(DATA_FILE, KEY + "death_amount") * mult),
			Data.num(DATA_FILE, KEY + "death_lifetime_s"), Data.num(DATA_FILE, KEY + "death_speed_mps") * sqrt(mult),
			Data.num(DATA_FILE, KEY + "death_size_m"), DEATH_SPREAD_DEG))
	Events.enemy_killed.connect(_on_enemy_killed)
	get_tree().node_added.connect(_on_node_added)
	for gun: Node in get_tree().get_nodes_in_group(&"gun"):
		_watch(gun)


func _process(delta: float) -> void:
	for id: int in _flash_left.keys():
		var left: float = _flash_left[id] - delta
		_flash_left[id] = left
		var flash_v: Variant = _flashes.get(id)
		if not is_instance_valid(flash_v):
			_flash_left.erase(id)
			_flashes.erase(id)
			continue
		(flash_v as MeshInstance3D).visible = left > 0.0


func _on_node_added(node: Node) -> void:
	if node is Gun:
		_watch(node)


func _watch(node: Node) -> void:
	var gun := node as Gun
	if gun == null or gun.shot_fired.is_connected(_on_shot_fired):
		return
	gun.shot_fired.connect(_on_shot_fired.bind(gun))


func _on_shot_fired(from: Vector3, to: Vector3, hit_enemy: bool, gun: Gun) -> void:
	shots_seen += 1
	# The flash and its light start at the held model's barrel (the tracer's start) when there is one.
	var barrel: Vector3 = gun.tracer_origin.global_position if is_instance_valid(gun.tracer_origin) else from
	_muzzle_flash(gun, barrel, to)
	if lit_layer != null:
		lit_layer.muzzle(gun, barrel)
	var hit_something: bool = hit_enemy or from.distance_to(to) < gun.range_m - RANGE_EPSILON_M
	if hit_something:
		_spray(_next_spark(), to, (from - to).normalized(), _enemy_color if hit_enemy else _wall_color)


func _muzzle_flash(gun: Gun, from: Vector3, to: Vector3) -> void:
	var id: int = gun.get_instance_id()
	var flash_v: Variant = _flashes.get(id)
	var flash: MeshInstance3D
	if is_instance_valid(flash_v):
		flash = flash_v as MeshInstance3D
	else:
		flash = _make_flash()
		_flashes[id] = flash
	var dir: Vector3 = (to - from).normalized()
	flash.global_position = from + dir * Data.num(DATA_FILE, KEY + "muzzle_flash_size_m") * 0.5
	flash.visible = true
	_flash_left[id] = _flash_s


func _on_enemy_killed(enemy: Node3D, position: Vector3) -> void:
	deaths_seen += 1
	var boss: bool = enemy != null and is_instance_valid(enemy) and enemy.is_in_group(BOSS_GROUP)
	var particles: GPUParticles3D = _death_pool[2] if boss else _death_pool[_death_next]
	if not boss:
		_death_next = (_death_next + 1) % 2
	_spray(particles, position + Vector3.UP * 0.9, Vector3.UP, Data.color(DATA_FILE, KEY + "death_color"))
	var mult: float = Data.num(DATA_FILE, KEY + "boss_death_mult") if boss else 1.0
	if wave_fronts != null:
		var radius: float = Data.num(DATA_FILE, KEY + "death_ring_radius_m") * mult
		var seconds: float = Data.num(DATA_FILE, KEY + "death_ring_s")
		wave_fronts.ring(position, radius, radius / maxf(seconds, 0.01) * DEATH_RING_SPEED_MULT, Data.color(DATA_FILE, KEY + "death_color"))
	_imprint(enemy, position, mult)
	if boss:
		Events.camera_shake_requested.emit(Data.num(DATA_FILE, KEY + "boss_death_shake"), Data.num(DATA_FILE, KEY + "boss_death_shake_s"))


## Last-seen ghost points over the dead body's outline, in the shared cloud. Once per death.
## Where the enemy is out of the tree already (freed with its parent), the outline stands upright at
## the kill position.
func _imprint(enemy: Node3D, position: Vector3, mult: float) -> void:
	if enemy == null or not is_instance_valid(enemy):
		return
	var cloud := get_tree().get_first_node_in_group(PointCloud.GROUP) as PointCloud
	var tag: PulseTag = null
	for child: Node in enemy.get_children():
		if child is PulseTag:
			tag = child
			break
	if cloud == null or tag == null or tag.disguised:
		return
	var count: int = int(Data.integer(DATA_FILE, KEY + "death_imprint_points") * mult)
	var lifetime: float = Data.num(DATA_FILE, KEY + "death_imprint_lifetime_s")
	var xf: Transform3D = enemy.global_transform if enemy.is_inside_tree() else Transform3D(Basis.IDENTITY, position)
	# The body's own shape as it stood (its model when it has one, else the capsule).
	for p: Vector3 in tag.body_points(count):
		cloud.add_point(xf * p, PointCloud.PointType.GHOST, lifetime)
	imprints_written += 1


func _next_spark() -> GPUParticles3D:
	var p: GPUParticles3D = _spark_pool[_spark_next]
	_spark_next = (_spark_next + 1) % _spark_pool.size()
	return p


func _spray(particles: GPUParticles3D, pos: Vector3, dir: Vector3, color: Color) -> void:
	particles.global_position = pos
	var mat := particles.process_material as ParticleProcessMaterial
	mat.direction = dir if dir.length_squared() > 0.0 else Vector3.UP
	mat.color = color * FLASH_BRIGHTNESS * 0.5
	particles.restart()
	particles.emitting = true
	sparks_fired += 1


func _make_particles(node_name: String, amount: int, lifetime: float, speed: float, size: float, spread: float) -> GPUParticles3D:
	var mat := ParticleProcessMaterial.new()
	mat.direction = Vector3.UP
	mat.spread = spread
	mat.initial_velocity_min = speed * 0.4
	mat.initial_velocity_max = speed
	mat.gravity = GRAVITY
	mat.damping_min = 1.0
	mat.damping_max = 3.0
	mat.scale_min = 0.5
	mat.scale_max = 1.2
	var fade := Curve.new()
	fade.add_point(Vector2(0.0, 1.0))
	fade.add_point(Vector2(1.0, 0.0))
	var fade_tex := CurveTexture.new()
	fade_tex.curve = fade
	mat.scale_curve = fade_tex
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	var draw := StandardMaterial3D.new()
	draw.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	draw.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	draw.vertex_color_use_as_albedo = true
	draw.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	draw.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	draw.disable_fog = true
	quad.material = draw
	var p := GPUParticles3D.new()
	p.name = node_name
	p.amount = maxi(amount, 1)
	p.lifetime = lifetime
	p.one_shot = true
	p.explosiveness = 1.0
	p.emitting = false
	p.local_coords = false
	p.process_material = mat
	p.draw_pass_1 = quad
	p.layers = SEEN_LAYER_BIT
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-8, -8, -8), Vector3(16, 16, 16))
	add_child(p)
	return p


func _make_flash() -> MeshInstance3D:
	var size: float = Data.num(DATA_FILE, KEY + "muzzle_flash_size_m")
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = Data.color(DATA_FILE, KEY + "muzzle_color") * FLASH_BRIGHTNESS
	mat.disable_fog = true
	quad.material = mat
	var flash := MeshInstance3D.new()
	flash.name = "MuzzleFlash"
	flash.mesh = quad
	flash.layers = SEEN_LAYER_BIT
	flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flash.visible = false
	add_child(flash)
	return flash
