class_name Gun
extends Node3D
## A hitscan gun (prototype weapon; WARDEN-7 starts with the assault rifle, docs/04-characters.md).
##
## Sits on the player's aim pivot and fires along its forward (-Z), level with the floor. A shot
## hits the first wall or enemy in range. Enemies get take_damage(amount, hit_pos, from); walls get
## a small splash of short-lived dots, so firing in the dark shows a little of what you hit. Every
## shot is loud: Events.noise_made, with the weapon's noise radius. A brief tracer shows the line.
## Ammo: a magazine and a reserve (scarce, weapon-specific: docs/06-progression.md). Each shot
## takes one round from the magazine. reload() moves rounds from the reserve into the magazine after
## reload_s; firing on an empty magazine starts a reload on its own, or clicks dry if the reserve is
## empty too. add_ammo() (ammo boxes) refills the reserve up to reserve_max.
## The tracer starts at tracer_origin when set (the held model's muzzle, PlayerAvatar); the shot
## itself always starts here. weapon_changed fires from load_weapon() so the model can follow.
## Tuning: data/weapons.json (one entry per weapon id); tracer look in data/view.json.
## Run upgrades (RunUpgrades, data/mods.json) multiply damage, reload time and the fire interval
## through set_upgrade_mults(); the multipliers stay when another weapon is loaded.
## Low ammo: with low_ammo.magazines magazines or fewer left in all (magazine plus reserve, more than
## none), is_low_on_ammo() is true; crossing into it fires ammo_ran_low once and plays a low, slow
## click (the dry-fire sound at low_ammo_pitch_scale, data/audio.json). Refilling past it re-arms it.

signal shot_fired(from: Vector3, to: Vector3, hit_enemy: bool)
signal weapon_changed(id: String)
signal reload_started(seconds: float)
signal reload_finished(magazine: int, reserve: int)
signal dry_fired()
signal ammo_ran_low()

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
const RELOAD_SOUND: AudioStream = preload("res://assets/audio/sfx/reload.wav")
const DRY_FIRE_SOUND: AudioStream = preload("res://assets/audio/sfx/dry_fire.wav")
const SFX_BUS: StringName = &"SFX"
const SOUND_PATH: String = "res://assets/audio/sfx/%s.wav"
const SHOT_SET_PREFIX: String = "shot:"

## Key into data/weapons.json.
@export var weapon_id: String = "assault_rifle"
## Where the tracer is drawn from (visual only); null: the gun's own position.
var tracer_origin: Node3D

var damage: float
## Rays per shot and the fan they cover (1 and 0 for every weapon but the shotgun).
var pellets: int = 1
var spread_deg: float = 0.0
var spread_jitter_deg: float = 0.0
## Pellets that hit an enemy on the last shot (tests, HUD).
var last_pellet_hits: int = 0
var fire_interval: float
var range_m: float
var noise_radius: float
var cooldown_left: float = 0.0
## Stats for tests and the HUD.
var shots_fired: int = 0
var last_hit_position: Vector3 = Vector3.ZERO
var magazine_size: int
var reserve_max: int
var reload_time: float
## Rounds in the magazine and carried for this weapon.
var magazine: int = 0
var reserve: int = 0
## Seconds left on the reload now under way (0 if none).
var reload_left: float = 0.0
var dry_fires: int = 0
## Multipliers the run's upgrades put on every weapon (1.0 = none; set_upgrade_mults()).
var damage_mult: float = 1.0
var reload_mult: float = 1.0
var fire_interval_mult: float = 1.0
## Rounds in all (magazine plus reserve) at or under which the gun counts as low (low_ammo.magazines).
var low_ammo_rounds: int = 0
## Times it crossed into low ammo (tests).
var low_ammo_cues: int = 0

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
var _shot_volume_db: float
var _reload_audio: AudioStreamPlayer
var _dry_audio: AudioStreamPlayer
var _shot_stream: AudioStream = SHOT_SOUND
var _last_ray_hit_enemy: bool = false
var _low_audio: AudioStreamPlayer
var _was_low: bool = false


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
	_shot_audio.stream = _shot_stream
	_shot_audio.volume_db = _shot_volume_db
	_shot_audio.max_polyphony = Data.integer(AUDIO_FILE, "gunshot_voices")
	_shot_audio.bus = SFX_BUS
	add_child(_shot_audio)
	_reload_audio = _make_player("ReloadSound", RELOAD_SOUND, "reload_volume_db")
	_dry_audio = _make_player("DryFireSound", DRY_FIRE_SOUND, "dry_fire_volume_db")
	_low_audio = _make_player("LowAmmoSound", DRY_FIRE_SOUND, "low_ammo_volume_db")
	_low_audio.pitch_scale = Data.num(AUDIO_FILE, "low_ammo_pitch_scale")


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
	magazine_size = Data.integer(DATA_FILE, key + "magazine_size")
	reserve_max = Data.integer(DATA_FILE, key + "reserve_max")
	reload_time = Data.num(DATA_FILE, key + "reload_s")
	pellets = Data.integer(DATA_FILE, key + "pellets") if Data.has_value(DATA_FILE, key + "pellets") else 1
	spread_deg = Data.num(DATA_FILE, key + "spread_deg") if Data.has_value(DATA_FILE, key + "spread_deg") else 0.0
	spread_jitter_deg = Data.num(DATA_FILE, key + "spread_jitter_deg") if Data.has_value(DATA_FILE, key + "spread_jitter_deg") else 0.0
	# A weapon names its own shots: "sounds" (a SoundSet, one at random, never the same twice in a
	# row) or one "sound" (assets/audio/sfx/<sound>.wav); else the placeholder rifle shot.
	# "sound_volume_db" sets its loudness; else data/audio.json gunshot_volume_db.
	_shot_stream = SHOT_SOUND
	if Data.has_value(DATA_FILE, key + "sounds"):
		_shot_stream = SoundSet.get_set(SHOT_SET_PREFIX + id, Data.texts(DATA_FILE, key + "sounds"),
			Data.num(AUDIO_FILE, "gunshot_random_pitch"))
	elif Data.has_value(DATA_FILE, key + "sound"):
		_shot_stream = load(SOUND_PATH % Data.text(DATA_FILE, key + "sound")) as AudioStream
	_shot_volume_db = Data.num(DATA_FILE, key + "sound_volume_db") if Data.has_value(DATA_FILE, key + "sound_volume_db") \
		else Data.num(AUDIO_FILE, "gunshot_volume_db")
	if _shot_audio != null:
		_shot_audio.stream = _shot_stream
		_shot_audio.volume_db = _shot_volume_db
	damage *= damage_mult
	reload_time *= reload_mult
	fire_interval *= fire_interval_mult
	# A fresh weapon comes loaded, with its starting reserve.
	magazine = magazine_size
	reserve = mini(Data.integer(DATA_FILE, key + "reserve_start"), reserve_max)
	reload_left = 0.0
	low_ammo_rounds = ceili(float(magazine_size) * Data.num(DATA_FILE, "low_ammo.magazines"))
	_was_low = is_low_on_ammo()
	weapon_changed.emit(id)


## Sets the run upgrades' multipliers. Each stat is divided by the old multiplier and times the new
## one, so other changes to it (a perk, a buff) stay.
func set_upgrade_mults(new_damage: float, new_reload: float, new_fire_interval: float) -> void:
	damage = damage / damage_mult * new_damage
	reload_time = reload_time / reload_mult * new_reload
	fire_interval = fire_interval / fire_interval_mult * new_fire_interval
	damage_mult = new_damage
	reload_mult = new_reload
	fire_interval_mult = new_fire_interval


func is_reloading() -> bool:
	return reload_left > 0.0


## Rounds left in all: the magazine plus the reserve.
func total_rounds() -> int:
	return magazine + reserve


## Some rounds left, but low_ammo.magazines magazines or fewer.
func is_low_on_ammo() -> bool:
	var total: int = total_rounds()
	return total > 0 and total <= low_ammo_rounds


func can_fire() -> bool:
	return cooldown_left <= COOLDOWN_EPSILON_S and magazine > 0 and not is_reloading()


## Fires one shot if the gun has cycled and has a round. On an empty magazine it starts a reload
## instead, or clicks dry when there is nothing to reload. Returns true if it fired.
func try_fire() -> bool:
	if is_reloading() or cooldown_left > COOLDOWN_EPSILON_S:
		return false
	if magazine <= 0:
		if not reload():
			_dry_fire()
		return false
	_fire()
	return true


## Starts a reload if the magazine isn't full and there is reserve ammo. Returns true if it started.
func reload() -> bool:
	if is_reloading() or magazine >= magazine_size or reserve <= 0:
		return false
	reload_left = reload_time
	_reload_audio.play()
	reload_started.emit(reload_time)
	return true


## Adds `rounds` to the reserve, never past reserve_max. Returns how many it actually took.
func add_ammo(rounds: int) -> int:
	var taken: int = clampi(reserve_max - reserve, 0, maxi(rounds, 0))
	reserve += taken
	return taken


func _physics_process(delta: float) -> void:
	cooldown_left = maxf(cooldown_left - delta, 0.0)
	_check_low_ammo()
	if reload_left > 0.0:
		reload_left = maxf(reload_left - delta, 0.0)
		if reload_left <= 0.0:
			_finish_reload()
	if _tracer_left > 0.0:
		_tracer_left -= delta
		if _tracer_left <= 0.0:
			_tracer.visible = false


## Fires ammo_ran_low (and its click) once each time the rounds drop into the low band.
func _check_low_ammo() -> void:
	var low: bool = is_low_on_ammo()
	if low and not _was_low:
		low_ammo_cues += 1
		if _low_audio != null:
			_low_audio.play()
		ammo_ran_low.emit()
	_was_low = low or total_rounds() == 0


func _finish_reload() -> void:
	var moved: int = mini(magazine_size - magazine, reserve)
	magazine += moved
	reserve -= moved
	reload_finished.emit(magazine, reserve)


## The trigger on an empty gun with nothing to load: a click, once per trigger cycle.
func _dry_fire() -> void:
	cooldown_left += fire_interval
	dry_fires += 1
	if not _dry_audio.playing:
		_dry_audio.play()
	dry_fired.emit()


func _make_player(node_name: String, stream: AudioStream, volume_key: String) -> AudioStreamPlayer:
	var audio := AudioStreamPlayer.new()
	audio.name = node_name
	audio.stream = stream
	audio.volume_db = Data.num(AUDIO_FILE, volume_key)
	audio.bus = SFX_BUS
	add_child(audio)
	return audio


func _fire() -> void:
	cooldown_left += fire_interval
	magazine -= 1
	shots_fired += 1
	var from: Vector3 = global_position
	var forward: Vector3 = -global_basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var count: int = maxi(pellets, 1)
	var hit_enemy: bool = false
	var centre_to: Vector3 = from + forward * range_m
	last_pellet_hits = 0
	for i: int in count:
		var angle: float = 0.0
		if count > 1:
			angle = deg_to_rad(spread_deg) * (float(i) / float(count - 1) - 0.5)
			angle += deg_to_rad(randf_range(-spread_jitter_deg, spread_jitter_deg))
		var to: Vector3 = _fire_ray(from, forward.rotated(Vector3.UP, angle))
		if _last_ray_hit_enemy:
			hit_enemy = true
			last_pellet_hits += 1
		# The tracer follows the middle pellet.
		if i == count / 2:
			centre_to = to
	_show_tracer(tracer_origin.global_position if is_instance_valid(tracer_origin) else from, centre_to)
	_shot_audio.play()
	Events.noise_made.emit(from, noise_radius, self)
	shot_fired.emit(from, centre_to, hit_enemy)


## One ray of a shot along `dir`: damages the enemy or splashes the wall it meets. Returns where it
## ended; _last_ray_hit_enemy says whether that was an enemy.
func _fire_ray(from: Vector3, dir: Vector3) -> Vector3:
	var to: Vector3 = from + dir * range_m
	_last_ray_hit_enemy = false
	_query.from = from
	_query.to = to
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(_query)
	if hit.is_empty():
		return to
	to = hit["position"]
	last_hit_position = to
	var collider: Object = hit["collider"]
	if collider is Node and (collider as Node).is_in_group(ENEMY_GROUP):
		_last_ray_hit_enemy = true
		_add_point(to, PointCloud.PointType.ENEMY, _enemy_hit_lifetime)
		if collider.has_method(DAMAGE_METHOD):
			collider.call(DAMAGE_METHOD, damage, to, from)
	else:
		_splash(to, hit["normal"])
	return to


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
