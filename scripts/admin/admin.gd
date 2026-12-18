extends Node
## Autoload "Admin": the developer and playtest cheats behind the admin menu (F8, AdminMenu,
## docs/admin-menu.md). It holds every switch and slider value, applies them to the game, and keeps
## the saved defaults (data/admin.json defaults_path, a user:// file) that change how a run starts:
## starting health and ammo, the lights, time, cheats on from the start.
##
## Off in exported release builds (data/admin.json release_builds); in the editor and debug exports
## F8 opens the menu. The menu itself (AdminMenu) is built the first time it opens, so a normal
## play session pays nothing for it. Headless test runs never read the saved defaults file, so a
## developer's saved cheats can't change what a test sees.
##
## How each value reaches the game:
## - cheats: god (Player.god_mode), noclip (Player.noclip), infinite ammo and battery, no pulse
##   cooldown, one-hit kills: kept true every physics frame while on.
## - player values (health, magazine, reserve, battery, move speed, pulse range): set on the player
##   when a run's player appears (from the saved defaults) and at once when a slider moves.
## - time: Engine.time_scale (0 while FREEZE TIME is on). FREEZE ENEMIES disables every enemy node.
## - lights: the world Environment (glow, fog), the PostFx shader and the PlayerLight, re-applied
##   after each floor change and settings change, only once something differs from the game.
## - camera: TopDownCamera.set_admin_view (pitch, distance, FOV), or the fly camera (AdminFreeCam).

signal value_changed(id: String, value: Variant)
signal notice(text: String)

const DATA_FILE: String = "admin"
const HEADLESS_DISPLAY: String = "headless"
const ENEMY_GROUPS: Array[StringName] = [&"enemy", &"disguised"]
const BOSS_GROUP: StringName = &"boss"
const DIRECTOR_GROUP: StringName = &"director"
const VISUAL_FX_GROUP: StringName = &"visual_fx"
const FX_FILE: String = "fx"
const ENEMIES_FILE: String = "enemies"
const PERCENT: float = 100.0
const DATA_SOURCE: String = "admin"
const DEBUG_OVERLAY_ACTION: StringName = &"debug_overlay"
## The player values: their base comes off the character when the run's player appears.
const PLAYER_IDS: PackedStringArray = ["max_health", "magazine_size", "reserve", "battery_pct",
	"move_speed_mult", "pulse_range_mult"]
const LIGHT_IDS: PackedStringArray = ["player_light", "player_light_energy", "glow_enabled",
	"glow_intensity", "glow_bloom", "fog_enabled", "fog_density", "volumetric_fog_enabled",
	"volumetric_fog_density", "vignette_strength", "grain_mult", "gamma", "saturation", "contrast"]
const CAMERA_IDS: PackedStringArray = ["cam_override", "cam_pitch_deg", "cam_distance_mult", "cam_fov_deg"]
const POST_DIRECT: PackedStringArray = ["vignette_strength", "gamma", "saturation", "contrast"]

## False in a release build, or with data/admin.json enabled off: nothing here runs.
var enabled: bool = false
## Every control's live value (id -> float or bool).
var values: Dictionary = {}
## Every control's game default (id -> float or bool); player ones filled in from the character.
var bases: Dictionary = {}
## What the saved defaults file held when it was last read or written.
var saved: Dictionary = {}
var defaults_path: String = ""
var menu: AdminMenu
var free_cam: AdminFreeCam
## Kills made by KILL ALL and enemies made by SPAWN, this session (tests read them).
var spawned: int = 0
var killed: int = 0

var _player: Player
var _player_base: Dictionary = {}
var _frozen: Array[Node] = []
var _damage_saved: float = NAN
var _game_cam: TopDownCamera
var _lights_dirty: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	enabled = Data.flag(DATA_FILE, "enabled") and (OS.is_debug_build() or Data.flag(DATA_FILE, "release_builds"))
	defaults_path = Data.text(DATA_FILE, "defaults_path")
	for id: String in AdminRules.slider_ids():
		bases[id] = AdminRules.base_of(id)
		values[id] = bases[id]
	for id: String in AdminRules.toggle_ids():
		bases[id] = AdminRules.base_of(id)
		values[id] = bases[id]
	if not enabled:
		set_process_input(false)
		set_physics_process(false)
		return
	if DisplayServer.get_name() != HEADLESS_DISPLAY:
		load_saved()
	Events.floor_entered.connect(_on_floor_entered)
	Events.settings_applied.connect(_mark_lights)
	Events.debug_reveal_changed.connect(_on_debug_reveal_changed)
	get_tree().node_added.connect(_on_node_added)


func _input(event: InputEvent) -> void:
	var action: StringName = StringName(Data.text(DATA_FILE, "action"))
	if InputMap.has_action(action) and event.is_action_pressed(action) and not event.is_echo():
		toggle_menu()
		get_viewport().set_input_as_handled()


## Opens or shuts the menu (F8). Builds it the first time.
func toggle_menu() -> void:
	ensure_menu().set_open(not AdminMenu.is_open())


func ensure_menu() -> AdminMenu:
	if menu == null:
		menu = AdminMenu.new()
		menu.name = "AdminMenu"
		add_child(menu)
	return menu


func get_value(id: String) -> Variant:
	return values.get(id)


func get_base(id: String) -> Variant:
	return bases.get(id)


func is_on(id: String) -> bool:
	return bool(values.get(id, false))


## Sets a control and applies it to the game at once. Sliders are clamped to their range.
func set_value(id: String, value: Variant) -> void:
	if not values.has(id):
		push_warning("Admin: no control '%s'" % id)
		return
	if AdminRules.is_slider(id):
		value = AdminRules.clamp_value(id, float(value))
	else:
		value = bool(value)
	if AdminRules.same(values[id], value):
		return
	values[id] = value
	_apply(id)
	value_changed.emit(id, value)


## Puts one control back to the game default.
func reset_value(id: String) -> void:
	if bases.has(id) and not (bases[id] is float and is_nan(float(bases[id]))):
		set_value(id, bases[id])


## True if a control's live value isn't the game's.
func differs(id: String) -> bool:
	return not AdminRules.same(values.get(id), bases.get(id))


# --- Saved defaults ---------------------------------------------------------------------------

## Reads the saved defaults file and makes its values live (player ones wait for the player).
func load_saved() -> void:
	saved = AdminRules.read(defaults_path)
	for id: String in saved:
		if not id in PLAYER_IDS:
			set_value(id, saved[id])
	if _player != null and is_instance_valid(_player):
		_apply_saved_player()


## SAVE AS DEFAULT: writes every value that differs from the game. Returns false if it can't write.
func save_defaults() -> bool:
	var changed: Dictionary = AdminRules.changed(values, bases)
	if not AdminRules.write(defaults_path, changed):
		notice.emit("Couldn't write %s" % defaults_path)
		return false
	saved = AdminRules.sanitize(changed)
	notice.emit("Saved %d defaults" % saved.size())
	return true


## RESET TO GAME DEFAULTS: deletes the saved file and puts every value back to the game's.
func reset_defaults() -> void:
	AdminRules.erase(defaults_path)
	saved = {}
	for id: String in values:
		reset_value(id)
	notice.emit("Back to the game defaults")


# --- Actions ------------------------------------------------------------------------------------

func player() -> Player:
	if _player != null and is_instance_valid(_player) and _player.is_inside_tree():
		return _player
	return null


## Spawns `count` of `type` (an enemy or boss id) in front of the player, spread out. Returns how many.
func spawn(type: String, count: int = 1) -> int:
	var p: Player = player()
	if p == null:
		notice.emit("No player to spawn near")
		return 0
	var ahead: Vector3 = p.aim_direction
	ahead.y = 0.0
	if ahead.length_squared() <= 0.0:
		ahead = Vector3.FORWARD
	ahead = ahead.normalized()
	var side: Vector3 = ahead.cross(Vector3.UP)
	var centre: Vector3 = p.global_position + ahead * Data.num(DATA_FILE, "spawn.distance_m")
	var spread: float = Data.num(DATA_FILE, "spawn.spread_m")
	var made: int = 0
	for i: int in count:
		var offset: float = (float(i) - float(count - 1) * 0.5) * spread
		if spawn_at(type, centre + side * offset) != null:
			made += 1
	if made > 0:
		notice.emit("Spawned %d %s" % [made, display_name(type)])
	return made


## Spawns one `type` at `position` (on the player's level). Null if the scene doesn't load.
func spawn_at(type: String, position: Vector3) -> Node3D:
	var scene := load(Data.text(DATA_FILE, "spawn.scene_pattern") % type) as PackedScene
	var parent: Node = _spawn_parent()
	if scene == null or parent == null:
		return null
	var enemy := scene.instantiate() as Node3D
	if enemy == null:
		return null
	enemy.name = "Admin%s%d" % [type.to_pascal_case(), spawned + 1]
	parent.add_child(enemy)
	var p: Player = player()
	enemy.global_position = Vector3(position.x, p.global_position.y if p != null else position.y, position.z)
	spawned += 1
	if is_on("freeze_enemies"):
		_freeze(enemy)
	return enemy


func display_name(type: String) -> String:
	var key: String = type + ".display_name"
	return Data.text(ENEMIES_FILE, key) if Data.has_value(ENEMIES_FILE, key) else type.capitalize()


## KILL ALL: every enemy dies at once (an EMP for the normal ones, a huge hit for bosses). Returns
## how many.
func kill_all() -> int:
	var count: int = 0
	for enemy: Enemy in _enemies():
		if enemy.dead:
			continue
		if enemy.is_in_group(BOSS_GROUP):
			enemy.take_damage(INF, enemy.global_position, enemy.global_position)
		else:
			enemy.on_emp(enemy.global_position)
		if enemy.dead:
			count += 1
	killed += count
	notice.emit("Killed %d" % count)
	return count


## Every enemy still in the scene (alive or dying), bosses included.
func _enemies() -> Array[Enemy]:
	var out: Array[Enemy] = []
	for group: StringName in ENEMY_GROUPS:
		for node: Node in get_tree().get_nodes_in_group(group):
			if node is Enemy and not out.has(node):
				out.append(node as Enemy)
	return out


func alive_enemies() -> int:
	var count: int = 0
	for enemy: Enemy in _enemies():
		if not enemy.dead:
			count += 1
	return count


func heal_full() -> void:
	var p: Player = player()
	if p != null:
		p.heal(p.max_health)


func refill() -> void:
	var p: Player = player()
	if p == null:
		return
	p.gun.magazine = p.gun.magazine_size
	p.gun.reserve = maxi(p.gun.reserve, p.gun.reserve_max)
	p.emitter.battery_pct = p.emitter.battery_max
	if p.heat != null:
		p.heat.heat = 0.0
		p.heat.shutdown_left = 0.0
	notice.emit("Ammo and battery full")


func give_power_up(kind: String) -> void:
	var p: Player = player()
	if p != null:
		p.power_ups.start_timed(kind)
		notice.emit("Power-up: %s" % kind)


func give_decoys() -> void:
	var p: Player = player()
	if p != null:
		p.power_ups.add_decoys(Data.integer(DATA_FILE, "cheats.give_decoys"))


func fire_emp() -> void:
	var p: Player = player()
	if p != null:
		p.power_ups.fire_emp()


func give_data() -> void:
	var amount: int = GameState.add_data(Data.integer(DATA_FILE, "cheats.give_data"), DATA_SOURCE)
	notice.emit("+%d data" % amount)


## Ends the floor as if its exit were reached (the run goes down the stairs).
func next_floor() -> bool:
	var run := get_tree().current_scene as RunScene
	if run == null or run.changing_floor:
		notice.emit("Not on a run floor")
		return false
	Events.floor_completed.emit(run.current_floor_id())
	return true


func restart_run() -> void:
	if GameState.is_in_run():
		GameState.start_run()
	else:
		get_tree().reload_current_scene()


func go_to_hub() -> void:
	GameState.return_to_hub()


## While FREEZE TIME is on: lets exactly one physics frame run.
func step_frame() -> void:
	if not is_on("freeze_time"):
		return
	Engine.time_scale = float(values["time_scale"])
	await get_tree().physics_frame
	if is_on("freeze_time"):
		Engine.time_scale = 0.0


## Presses F3: the debug HUD and the director overlay show or hide together.
func toggle_debug_overlay() -> void:
	var press := InputEventAction.new()
	press.action = DEBUG_OVERLAY_ACTION
	press.pressed = true
	Input.parse_input_event(press)
	var release := InputEventAction.new()
	release.action = DEBUG_OVERLAY_ACTION
	release.pressed = false
	Input.parse_input_event.call_deferred(release)


# --- Applying values ----------------------------------------------------------------------------

func _apply(id: String) -> void:
	if id in PLAYER_IDS:
		_apply_player_value(id)
	elif id in LIGHT_IDS:
		_lights_dirty = true
		_apply_lights()
	elif id in CAMERA_IDS:
		_apply_camera()
	match id:
		"time_scale", "freeze_time":
			Engine.time_scale = 0.0 if is_on("freeze_time") else float(values["time_scale"])
		"freeze_enemies":
			if is_on(id):
				for enemy: Enemy in _enemies():
					_freeze(enemy)
			else:
				_thaw_all()
		"director_spawning":
			for node: Node in get_tree().get_nodes_in_group(DIRECTOR_GROUP):
				if node is Director:
					(node as Director).spawning = is_on(id)
		"reveal_all":
			if GameState.debug_reveal != is_on(id):
				GameState.set_debug_reveal(is_on(id))
		"one_hit_kills":
			_apply_one_hit()
		"god", "noclip":
			_apply_player_flags()
		"free_cam":
			_apply_free_cam()
		"free_cam_speed":
			if free_cam != null and is_instance_valid(free_cam):
				free_cam.speed_mps = float(values[id])
		"free_cam_fov":
			if free_cam != null and is_instance_valid(free_cam):
				free_cam.fov = float(values[id])
		"stats":
			ensure_menu()
	AdminMenu.set_flying(is_on("free_cam") and free_cam != null)


func _physics_process(_delta: float) -> void:
	var p := get_tree().get_first_node_in_group(Player.GROUP) as Player
	if p != _player:
		_on_new_player(p)
	if free_cam != null and not is_instance_valid(free_cam):
		free_cam = null
		set_value("free_cam", false)
	_track_camera()
	if p == null or p.dead:
		return
	if is_on("infinite_ammo"):
		p.gun.magazine = p.gun.magazine_size
		p.gun.reserve = maxi(p.gun.reserve, p.gun.reserve_max)
	if is_on("infinite_battery"):
		p.emitter.battery_pct = p.emitter.battery_max
		if p.heat != null:
			p.heat.heat = 0.0
			p.heat.shutdown_left = 0.0
	if is_on("no_pulse_cooldown"):
		p.emitter.cooldown_left = 0.0
	if is_on("one_hit_kills"):
		p.gun.damage = Data.num(DATA_FILE, "cheats.one_hit_damage")
	if _lights_dirty:
		_apply_player_light_energy()


func _on_new_player(p: Player) -> void:
	_player = p
	_damage_saved = NAN
	_player_base.clear()
	if p == null:
		return
	_player_base = {
		"max_health": p.max_health,
		"magazine_size": float(p.gun.magazine_size),
		"reserve": float(p.gun.reserve),
		"battery_pct": p.emitter.battery_pct / maxf(p.emitter.battery_max, 0.001) * PERCENT,
		"move_speed": p.move_speed,
		"range_m": p.emitter.range_m,
	}
	for id: String in ["max_health", "magazine_size", "reserve", "battery_pct"]:
		bases[id] = AdminRules.clamp_value(id, float(_player_base[id]))
		values[id] = bases[id]
	_apply_saved_player()
	_apply_player_flags()
	_apply_one_hit()
	for id: String in PLAYER_IDS:
		value_changed.emit(id, values[id])


## The saved player values on a run's new player.
func _apply_saved_player() -> void:
	for id: String in PLAYER_IDS:
		if saved.has(id):
			values[id] = saved[id]
			_apply_player_value(id)
			value_changed.emit(id, values[id])


func _apply_player_value(id: String) -> void:
	var p: Player = player()
	if p == null or _player_base.is_empty():
		return
	var v: float = float(values[id])
	match id:
		"max_health":
			p.max_health = v
			p.health = v
		"magazine_size":
			p.gun.magazine_size = int(v)
			p.gun.magazine = int(v)
		"reserve":
			p.gun.reserve_max = maxi(p.gun.reserve_max, int(v))
			p.gun.reserve = int(v)
		"battery_pct":
			p.emitter.battery_pct = p.emitter.battery_max * v / PERCENT
		"move_speed_mult":
			p.move_speed = float(_player_base["move_speed"]) * v
		"pulse_range_mult":
			p.emitter.range_m = float(_player_base["range_m"]) * v


func _apply_player_flags() -> void:
	var p: Player = player()
	if p == null:
		return
	p.god_mode = is_on("god")
	p.set_noclip(is_on("noclip"))


func _apply_one_hit() -> void:
	var p: Player = player()
	if p == null:
		return
	if is_on("one_hit_kills"):
		if is_nan(_damage_saved):
			_damage_saved = p.gun.damage
	elif not is_nan(_damage_saved):
		p.gun.damage = _damage_saved
		_damage_saved = NAN


func _freeze(node: Node) -> void:
	if node.process_mode != Node.PROCESS_MODE_DISABLED:
		node.process_mode = Node.PROCESS_MODE_DISABLED
		_frozen.append(node)


func _thaw_all() -> void:
	for node: Node in _frozen:
		if is_instance_valid(node):
			node.process_mode = Node.PROCESS_MODE_INHERIT
	_frozen.clear()


func _on_node_added(node: Node) -> void:
	if node is VisualFx and _lights_dirty:
		# VisualFx sets the environment deferred in its own _ready; go after it.
		_reapply_lights_later.call_deferred()
	elif node is Director and not is_on("director_spawning"):
		(node as Director).spawning = false
	elif node is Enemy and is_on("freeze_enemies"):
		_freeze.call_deferred(node)


func _on_floor_entered(_floor_id: String) -> void:
	_reapply_lights_later.call_deferred()


func _mark_lights() -> void:
	_reapply_lights_later.call_deferred()


func _reapply_lights_later() -> void:
	await get_tree().process_frame
	_apply_lights()


func _on_debug_reveal_changed(on: bool) -> void:
	if values.get("reveal_all") != on:
		values["reveal_all"] = on
		value_changed.emit("reveal_all", on)


## The lights, once anything about them differs from the game (before that the game's own stay).
func _apply_lights() -> void:
	if not _lights_dirty:
		for id: String in LIGHT_IDS:
			if differs(id):
				_lights_dirty = true
				break
	if not _lights_dirty:
		return
	var vfx := get_tree().get_first_node_in_group(VISUAL_FX_GROUP) as VisualFx
	var world: World3D = get_viewport().find_world_3d()
	var env: Environment = world.environment if world != null else null
	if env != null:
		env.glow_enabled = is_on("glow_enabled")
		env.glow_intensity = float(values["glow_intensity"])
		env.glow_bloom = float(values["glow_bloom"])
		env.fog_enabled = is_on("fog_enabled")
		env.fog_density = float(values["fog_density"])
		env.volumetric_fog_enabled = is_on("volumetric_fog_enabled")
		env.volumetric_fog_density = float(values["volumetric_fog_density"])
	if vfx == null:
		return
	if vfx.post != null and vfx.post.material != null:
		var mat: ShaderMaterial = vfx.post.material
		for key: String in POST_DIRECT:
			mat.set_shader_parameter(StringName(key), float(values[key]))
		var grain: float = Settings.num(PauseSettings.FILM_GRAIN_KEY) * float(values["grain_mult"])
		for key: String in PostFx.GRAIN_UNIFORMS:
			mat.set_shader_parameter(StringName(key), Data.num(FX_FILE, "post." + key) * grain)
	if vfx.player_light != null:
		vfx.player_light.enabled = is_on("player_light")
	_apply_player_light_energy()


func _apply_player_light_energy() -> void:
	var vfx := get_tree().get_first_node_in_group(VISUAL_FX_GROUP) as VisualFx
	if vfx != null and vfx.player_light != null and vfx.player_light.moment != null \
			and is_instance_valid(vfx.player_light.moment):
		vfx.player_light.moment.energy_mult = float(values["player_light_energy"])


## The game camera (a TopDownCamera); a new one (a new scene) gets the override again.
func _track_camera() -> void:
	if is_on("free_cam") and free_cam != null:
		return
	var cam := get_viewport().get_camera_3d() as TopDownCamera
	if cam != null and cam != _game_cam:
		_game_cam = cam
		_apply_camera()


func game_camera() -> TopDownCamera:
	return _game_cam if _game_cam != null and is_instance_valid(_game_cam) else null


func _apply_camera() -> void:
	var cam: TopDownCamera = game_camera()
	if cam == null:
		return
	if is_on("cam_override"):
		cam.set_admin_view(float(values["cam_pitch_deg"]), float(values["cam_distance_mult"]),
			float(values["cam_fov_deg"]))
	else:
		cam.set_admin_view(NAN, 1.0, NAN)


func _apply_free_cam() -> void:
	if is_on("free_cam"):
		if free_cam != null and is_instance_valid(free_cam):
			return
		var from: Camera3D = get_viewport().get_camera_3d()
		var scene: Node = get_tree().current_scene
		if from == null or scene == null:
			values["free_cam"] = false
			notice.emit("No camera to fly from")
			return
		free_cam = AdminFreeCam.new()
		free_cam.name = "AdminFreeCam"
		scene.add_child(free_cam)
		free_cam.start_from(from)
		free_cam.speed_mps = float(values["free_cam_speed"])
		free_cam.fov = float(values["free_cam_fov"])
		notice.emit("Fly camera: hold right mouse to look, WASD Q E to move")
	else:
		if free_cam != null and is_instance_valid(free_cam):
			free_cam.stop()
		free_cam = null
		var cam: TopDownCamera = game_camera()
		if cam != null:
			cam.make_current()


func _spawn_parent() -> Node:
	var p: Player = player()
	if p != null and p.get_parent() != null:
		return p.get_parent()
	return get_tree().current_scene
