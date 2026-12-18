extends XenoTestScene
## Test: the admin menu (F8, Brian 2026-12-18; data/admin.json, Admin, AdminMenu, AdminRules,
## AdminFreeCam, docs/admin-menu.md). Checks:
##  - the rules: every slider has a sane range and a game default from the data files; values clamp
##    to their step and range; a saved file keeps only savable ids of the right type, and survives
##    a write, read and erase;
##  - it runs in this (debug) build, F8 opens and shuts it, and while it is open the gun doesn't fire;
##  - every tab builds its rows, and a switch or slider in the panel changes the game;
##  - the cheats: god mode takes no hits, infinite ammo keeps the magazine full, no pulse cooldown,
##    one-hit kills (and the gun's damage comes back after), noclip drops collisions and comes back;
##  - spawning puts enemies in front of the player, KILL ALL kills them, FREEZE ENEMIES stops them;
##  - time scale and FREEZE TIME set Engine.time_scale, and stepping runs one frame;
##  - the lights reach the world environment and the screen shader;
##  - the camera override looks straight down at 90 degrees, and the fly camera takes over and gives back;
##  - SAVE AS DEFAULT puts health and ammo on the next player, and RESET TO GAME puts everything back.
## Play (F6): walk about with WARDEN-7 and press F8.

const PLAYER_SCENE: PackedScene = preload("res://scenes/player/player.tscn")
const ID: String = "warden_7"
const TEST_DEFAULTS_PATH: String = "user://test_admin_defaults.json"
const SETTLE_FRAMES: int = 6
const TAP_FRAMES: int = 2
const FIRE_FRAMES: int = 20
const SPAWN_COUNT: int = 3
const SAVED_HEALTH: float = 321.0
const SAVED_RESERVE: float = 77.0
const SLOW_TIME: float = 0.5
const GLOW: float = 2.5
const VIGNETTE: float = 1.3
const DOWN_PITCH: float = 89.0
const WIDE_FOV: float = 90.0
const DOWN_DOT: float = 0.99
const ODD_VALUE: float = 12.3456
const HIT: float = 5.0

var _player: Player
var _old_path: String


func setup() -> void:
	_player = _make_player()


func _make_player() -> Player:
	var p := PLAYER_SCENE.instantiate() as Player
	p.character_id = ID
	p.name = "Player"
	add_child(p)
	return p


func run_checks() -> void:
	_old_path = Admin.defaults_path
	Admin.defaults_path = TEST_DEFAULTS_PATH
	AdminRules.erase(TEST_DEFAULTS_PATH)
	await wait_physics_frames(SETTLE_FRAMES)
	_check_rules()
	check(Admin.enabled, "the admin menu runs in a debug build")
	check(Admin.player() == _player, "Admin found the run's player")
	await _check_open_close()
	await _check_tabs()
	await _check_cheats()
	await _check_spawn_kill()
	await _check_time()
	await _check_lights()
	await _check_camera()
	await _check_defaults()
	Admin.reset_defaults()
	Admin.ensure_menu().set_open(false)
	AdminRules.erase(TEST_DEFAULTS_PATH)
	Admin.defaults_path = _old_path
	Engine.time_scale = 1.0
	await wait_physics_frames(TAP_FRAMES)


func _check_rules() -> void:
	var sliders: PackedStringArray = AdminRules.slider_ids()
	var toggles: PackedStringArray = AdminRules.toggle_ids()
	check(sliders.size() > 10 and toggles.size() > 10, "%d sliders and %d switches" % [sliders.size(), toggles.size()])
	var bad: PackedStringArray = []
	for id: String in sliders:
		var ends: PackedFloat32Array = AdminRules.range_of(id)
		if not (ends[AdminRules.RANGE_MIN] < ends[AdminRules.RANGE_MAX] and ends[AdminRules.RANGE_STEP] > 0.0):
			bad.append(id)
		if AdminRules.has_base(id):
			var base: float = float(AdminRules.base_of(id))
			if is_nan(base) or base < ends[AdminRules.RANGE_MIN] or base > ends[AdminRules.RANGE_MAX]:
				bad.append(id + " base")
	check(bad.is_empty(), "every slider has a range and a game default inside it %s" % str(bad))
	check(is_equal_approx(float(AdminRules.base_of("glow_intensity")), Data.num("fx", "environment.glow_intensity")),
		"the glow slider's default is data/fx.json's")
	check(AdminRules.base_of("player_light") == Data.flag("fx", "lit.player.enabled"), "the light switch's default is data/fx.json's")
	check(is_equal_approx(AdminRules.clamp_value("time_scale", ODD_VALUE), AdminRules.range_of("time_scale")[AdminRules.RANGE_MAX]),
		"a value past the end clamps to it")
	check(is_equal_approx(AdminRules.clamp_value("max_health", ODD_VALUE), 12.0), "a value snaps to its step")
	var raw: Dictionary = {"max_health": SAVED_HEALTH, "god": true, "not_a_control": 1.0, "free_cam": true, "fog_enabled": 1.0}
	var clean: Dictionary = AdminRules.sanitize(raw)
	check(clean.has("max_health") and clean.has("god") and not clean.has("not_a_control") and not clean.has("free_cam")
		and not clean.has("fog_enabled"), "a saved file keeps only savable ids of the right type")
	check(AdminRules.write(TEST_DEFAULTS_PATH, clean), "the defaults file writes")
	var back: Dictionary = AdminRules.read(TEST_DEFAULTS_PATH)
	check(back.size() == clean.size() and is_equal_approx(float(back["max_health"]), SAVED_HEALTH) and back["god"] == true,
		"and reads back the same")
	AdminRules.erase(TEST_DEFAULTS_PATH)
	check(not FileAccess.file_exists(TEST_DEFAULTS_PATH) and AdminRules.read(TEST_DEFAULTS_PATH).is_empty(),
		"and erases")
	check(AdminRules.decode("not json").is_empty(), "a broken file reads as no defaults")


func _press_admin() -> void:
	var event := InputEventAction.new()
	event.action = StringName(Data.text("admin", "action"))
	event.pressed = true
	Input.parse_input_event(event)
	await _frames(TAP_FRAMES)
	var release := InputEventAction.new()
	release.action = event.action
	release.pressed = false
	Input.parse_input_event(release)
	await _frames(TAP_FRAMES)


func _frames(count: int) -> void:
	for _i: int in count:
		await get_tree().process_frame


func _check_open_close() -> void:
	var f8: bool = false
	for event: InputEvent in InputMap.action_get_events(StringName(Data.text("admin", "action"))):
		if event is InputEventKey and (event as InputEventKey).physical_keycode == KEY_F8:
			f8 = true
	check(f8, "the menu is on F8")
	await _press_admin()
	check(AdminMenu.is_open() and Admin.menu != null and Admin.menu.root.visible, "F8 opens the menu")
	check(AdminMenu.blocks_actions() and not AdminMenu.blocks_move(), "while open the player walks but doesn't aim or fire")
	var mag: int = _player.gun.magazine
	Input.action_press(&"fire")
	await wait_physics_frames(FIRE_FRAMES)
	check(_player.gun.magazine == mag, "the gun doesn't fire while the menu is open")
	await _press_admin()
	check(not AdminMenu.is_open(), "F8 shuts it")
	check(AdminMenu.blocks_fire(), "the click still held after closing doesn't fire")
	Input.action_release(&"fire")
	await wait_physics_frames(TAP_FRAMES)
	await _frames(TAP_FRAMES)
	check(not AdminMenu.blocks_fire(), "until it's let go")


func _check_tabs() -> void:
	var menu: AdminMenu = Admin.ensure_menu()
	menu.set_open(true)
	var empty: PackedStringArray = []
	for i: int in AdminMenu.TABS.size():
		menu.show_tab(i)
		await _frames(TAP_FRAMES)
		if menu._page == null or menu._page.get_child_count() == 0:
			empty.append(AdminMenu.TABS[i])
	check(empty.is_empty(), "all %d tabs build their rows %s" % [AdminMenu.TABS.size(), str(empty)])
	menu.show_tab(AdminMenu.TABS.find("PLAYER"))
	await _frames(TAP_FRAMES)
	var toggle := (menu._rows["god"] as Dictionary)["control"] as AdminToggle
	toggle.toggled.emit(true)
	check(Admin.is_on("god") and _player.god_mode, "the panel's GOD MODE switch turns god mode on")
	var slider := (menu._rows["move_speed_mult"] as Dictionary)["control"] as HSlider
	var speed: float = _player.move_speed
	slider.value = 2.0
	check(is_equal_approx(_player.move_speed, speed * 2.0), "the panel's speed slider changes the player's speed")
	await _frames(TAP_FRAMES)
	check(toggle.on, "the switch shows on")
	Admin.set_value("god", false)
	Admin.reset_value("move_speed_mult")
	await _frames(TAP_FRAMES)
	check(not toggle.on and is_equal_approx(_player.move_speed, speed), "resetting puts the panel and the player back")
	menu.set_open(false)


func _check_cheats() -> void:
	Admin.set_value("god", true)
	check(not _player.take_damage(HIT, _player.global_position) and is_equal_approx(_player.health, _player.max_health),
		"god mode takes no damage")
	Admin.set_value("god", false)
	Admin.set_value("infinite_ammo", true)
	var shots: int = _player.gun.shots_fired
	Input.action_press(&"fire")
	await wait_physics_frames(FIRE_FRAMES)
	Input.action_release(&"fire")
	await wait_physics_frames(TAP_FRAMES)
	check(_player.gun.shots_fired > shots, "the gun fired")
	check(_player.gun.magazine == _player.gun.magazine_size and not _player.gun.is_reloading(),
		"infinite ammo keeps the magazine full while firing (no reload)")
	Admin.set_value("infinite_ammo", false)
	Admin.set_value("no_pulse_cooldown", true)
	_player.emitter.cooldown_left = 1.0
	await wait_physics_frames(TAP_FRAMES)
	check(_player.emitter.cooldown_left <= 0.0, "no pulse cooldown clears the cooldown")
	Admin.set_value("no_pulse_cooldown", false)
	var damage: float = _player.gun.damage
	Admin.set_value("one_hit_kills", true)
	await wait_physics_frames(TAP_FRAMES)
	check(_player.gun.damage >= Data.num("admin", "cheats.one_hit_damage"), "one-hit kills makes every shot lethal")
	Admin.set_value("one_hit_kills", false)
	check(is_equal_approx(_player.gun.damage, damage), "and the gun's damage comes back after")
	var mask: int = _player.collision_mask
	Admin.set_value("noclip", true)
	check(_player.noclip and _player.collision_mask == 0, "noclip drops every collision")
	Admin.set_value("noclip", false)
	check(not _player.noclip and _player.collision_mask == mask, "and they come back")


func _check_spawn_kill() -> void:
	var before: int = Admin.alive_enemies()
	check(Admin.spawn("drifter", SPAWN_COUNT) == SPAWN_COUNT, "SPAWN makes %d Drifters" % SPAWN_COUNT)
	await wait_physics_frames(TAP_FRAMES)
	check(Admin.alive_enemies() == before + SPAWN_COUNT, "they are alive in the scene")
	var ahead: bool = true
	for enemy: Enemy in Admin._enemies():
		var to: Vector3 = enemy.global_position - _player.global_position
		if to.dot(_player.aim_direction) <= 0.0:
			ahead = false
	check(ahead, "in front of the player")
	Admin.set_value("freeze_enemies", true)
	var frozen: bool = true
	for enemy: Enemy in Admin._enemies():
		frozen = frozen and enemy.process_mode == Node.PROCESS_MODE_DISABLED
	check(frozen, "FREEZE ENEMIES stops them all")
	Admin.set_value("freeze_enemies", false)
	var thawed: bool = true
	for enemy: Enemy in Admin._enemies():
		thawed = thawed and enemy.process_mode == Node.PROCESS_MODE_INHERIT
	check(thawed, "and lets them go")
	check(Admin.spawn("boss_act1", 1) == 1, "a boss spawns too")
	await wait_physics_frames(TAP_FRAMES)
	var alive: int = Admin.alive_enemies()
	check(Admin.kill_all() == alive and Admin.alive_enemies() == 0, "KILL ALL kills all %d (the boss too)" % alive)


func _check_time() -> void:
	Admin.set_value("time_scale", SLOW_TIME)
	check(is_equal_approx(Engine.time_scale, SLOW_TIME), "the time slider sets the game speed")
	Admin.set_value("freeze_time", true)
	check(Engine.time_scale == 0.0, "FREEZE TIME stops it")
	await Admin.step_frame()
	check(Engine.time_scale == 0.0, "a single step runs and stops again")
	Admin.set_value("freeze_time", false)
	check(is_equal_approx(Engine.time_scale, SLOW_TIME), "unfreezing goes back to the slider's speed")
	Admin.reset_value("time_scale")
	check(is_equal_approx(Engine.time_scale, 1.0), "and resetting to normal speed")


func _check_lights() -> void:
	Admin.set_value("glow_intensity", GLOW)
	Admin.set_value("vignette_strength", VIGNETTE)
	Admin.set_value("fog_enabled", true)
	await wait_physics_frames(TAP_FRAMES)
	var env: Environment = get_viewport().find_world_3d().environment
	check(env != null and is_equal_approx(env.glow_intensity, GLOW) and env.fog_enabled, "glow and fog reach the world environment")
	var vfx := get_tree().get_first_node_in_group(VisualFx.GROUP) as VisualFx
	var mat: ShaderMaterial = vfx.post.material if vfx != null and vfx.post != null else null
	check(mat != null and is_equal_approx(float(mat.get_shader_parameter(&"vignette_strength")), VIGNETTE),
		"the vignette reaches the screen shader")
	Admin.set_value("player_light_energy", 2.0)
	await wait_physics_frames(TAP_FRAMES)
	var moment: LitMoment = vfx.player_light.moment if vfx != null and vfx.player_light != null else null
	check(moment == null or is_equal_approx(moment.energy_mult, 2.0), "the light energy reaches the player's light")
	for id: String in ["glow_intensity", "vignette_strength", "fog_enabled", "player_light_energy"]:
		Admin.reset_value(id)
	await wait_physics_frames(TAP_FRAMES)
	check(is_equal_approx(env.glow_intensity, Data.num("fx", "environment.glow_intensity")), "resetting puts the game's glow back")


func _check_camera() -> void:
	var cam := get_viewport().get_camera_3d() as TopDownCamera
	check(cam != null and Admin.game_camera() == cam, "Admin found the game camera")
	if cam == null:
		return
	Admin.set_value("cam_pitch_deg", DOWN_PITCH)
	Admin.set_value("cam_override", true)
	await wait_physics_frames(TAP_FRAMES)
	check(cam.basis.z.dot(Vector3.UP) > DOWN_DOT, "the override at 89 degrees looks straight down")
	Admin.set_value("cam_fov_deg", WIDE_FOV)
	check(is_equal_approx(cam.fov, WIDE_FOV), "and sets the field of view")
	Admin.set_value("cam_override", false)
	Admin.reset_value("cam_pitch_deg")
	Admin.reset_value("cam_fov_deg")
	await wait_physics_frames(TAP_FRAMES)
	check(cam.basis.z.dot(Vector3.UP) < DOWN_DOT and is_nan(cam.admin_pitch_deg), "off, the game's own camera is back")
	Admin.set_value("free_cam", true)
	await wait_physics_frames(TAP_FRAMES)
	check(get_viewport().get_camera_3d() is AdminFreeCam and AdminMenu.blocks_move(), "the fly camera takes over and the player stays put")
	Admin.set_value("free_cam", false)
	await wait_physics_frames(TAP_FRAMES)
	check(get_viewport().get_camera_3d() == cam and not AdminMenu.blocks_move(), "and gives the game camera back")


func _check_defaults() -> void:
	Admin.set_value("max_health", SAVED_HEALTH)
	Admin.set_value("reserve", SAVED_RESERVE)
	Admin.set_value("infinite_battery", true)
	check(is_equal_approx(_player.max_health, SAVED_HEALTH) and _player.gun.reserve == int(SAVED_RESERVE),
		"the health and reserve sliders change the player at once")
	check(Admin.save_defaults() and FileAccess.file_exists(TEST_DEFAULTS_PATH), "SAVE AS DEFAULT writes the file")
	Admin.reset_value("infinite_battery")
	_player.queue_free()
	await wait_physics_frames(TAP_FRAMES)
	Admin.load_saved()
	_player = _make_player()
	await wait_physics_frames(SETTLE_FRAMES)
	check(is_equal_approx(_player.max_health, SAVED_HEALTH) and is_equal_approx(_player.health, SAVED_HEALTH)
		and _player.gun.reserve == int(SAVED_RESERVE), "the next player starts with the saved health and ammo")
	check(Admin.is_on("infinite_battery"), "and the saved cheats are on again")
	Admin.reset_defaults()
	await wait_physics_frames(TAP_FRAMES)
	check(not FileAccess.file_exists(TEST_DEFAULTS_PATH), "RESET TO GAME deletes the file")
	check(AdminRules.changed(Admin.values, Admin.bases).is_empty() and not Admin.is_on("infinite_battery")
		and _player.max_health < SAVED_HEALTH, "and puts every value back to the game's")
