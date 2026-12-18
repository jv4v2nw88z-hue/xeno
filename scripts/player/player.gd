class_name Player
extends CharacterBody3D
## Capsule stand-in for WARDEN-7. Twin-stick: move with WASD or the left stick on the XZ plane,
## aim with the mouse (a ray onto the ground plane) or the right stick. The Pivot child turns to
## face the aim; the body itself never rotates, so movement stays screen-relative.
## "pulse" fires the PulseEmitter child, holding "fire" shoots the Gun (Pivot/Weapon, the
## character's starting weapon), "toggle_sweep" turns the PassiveSweep child on and off.
## Health: take_damage() from enemies, a short invulnerability after each hit, a hurt sound and
## Events.player_damaged. At zero: Events.player_died, the lidar goes dark and controls stop. In a
## run, death ends the run (GameState, RunSummary); outside one, "restart" (R / Back) reloads the
## scene. No natural regeneration: health comes from pickups, instantly (heal()) or over time
## (start_regen(): a medkit's 30 hp at 2.25 hp/s).
## "reload" (R / X) reloads the gun; "decoy" (G / Y) throws a carried decoy (PowerUps);
## "throw_flare" (F / D-pad down) throws a carried hand flare (HandFlares);
## "ability" (Q / LB) uses the character's ability (Abilities: WARDEN-7's Overclock).
## "dodge" dashes dodge_speed_mps for dodge_s along the move input (or the aim when standing),
## untouchable if dodge_invulnerable, then waits dodge_cooldown_s. A loud character's dodge is a
## noise (dodge_noise_radius_m). Until the input map has "dodge", only try_dodge() starts one.
## Hits: HitFeedback (hit-stop, camera shake); the HUD shows where the hit came from.
## Scanner: a "heat" character (WARDEN-7) gets a ScannerHeat child (`heat`); pulses build heat and
## an overheat shuts the scanner off. A "battery" character uses the emitter's battery.
## Footsteps: a step every footstep_stride_m walked; a loud character's steps are a noise enemies
## hear within footstep_noise_radius_m (WARDEN-7: "slow and loud").
## Gait (tactical pace): move_speed_mps is a careful walk. Holding "sprint" (Shift / L3) while moving
## runs at sprint_speed_mult, and each step is heard within sprint_noise_radius_m and plays
## sprint_step_volume_boost_db louder. Holding "fire" or "focus_beam" slows you to aim_speed_mult
## (and stops a sprint). Upgrades still scale move_speed, so every gait scales with them.
## Other scanners (data/characters.json "<id>.scanner"): "motion_tracker" (Sgt. Okafor) gets a
## MotionTracker child (`tracker`): no lidar pulse, the pulse key pings the tracker instead.
## "echolocation" (Subject 9) gets an Echolocation child (`echo`): free pulses, gunshots pulse too.
## A character with "heartbeat_health_fraction" (Subject 9) gets a Heartbeat child (`heartbeat`).
## A CharacterUnlockTracker child records, during a run, what unlocks characters (CharacterUnlocks),
## and a BodyLogTracker child puts the rare story log on a crew body (data/story.json body_logs).
## Tuning: data/characters.json, keyed by character_id (GameState.selected_character by default).

const GROUP: StringName = &"player"
const DATA_FILE: String = "characters"
const MIN_AIM_DISTANCE_M: float = 0.1
const AUDIO_FILE: String = "audio"
const HURT_SOUND: AudioStream = preload("res://assets/audio/sfx/player_hurt.wav")
const SCANNER_HEAT: String = "heat"
const SCANNER_MOTION_TRACKER: String = "motion_tracker"
const SCANNER_ECHOLOCATION: String = "echolocation"
const HEARTBEAT_KEY: String = ".heartbeat_health_fraction"
const SFX_BUS: StringName = &"SFX"
const DODGE_ACTION: StringName = &"dodge"
const SPRINT_ACTION: StringName = &"sprint"
const FIRE_ACTION: StringName = &"fire"
const FOCUS_ACTION: StringName = &"focus_beam"
const DODGE_SOUND: AudioStream = preload("res://assets/audio/sfx/dodge.wav")
const SOUND_PATH: String = "res://assets/audio/sfx/%s.wav"
## Per-character pulse rules (docs/contracts.md, "Per-character pulse rules"): data/characters.json
## "<character>.pulse" holds any of these keys; a missing one means this shared default.
const PULSE_RULES_KEY: String = ".pulse."
## The walk down the stairs between floors (data/run.json floor_transition.walk_*).
const DESCENT_FILE: String = "run"
const DESCENT_KEY: String = "floor_transition."
const PULSE_RULE_DEFAULTS: Dictionary = {
	"range_mult": 1.0,
	"density_mult": 1.0,
	"lifetime_mult": 1.0,
	"tag_after_pulses": 1,
}

## Key into data/characters.json. Empty: the character picked in the hub (GameState).
@export var character_id: String = ""

var move_speed: float
var acceleration: float
var deceleration: float
var turn_speed_rad: float
var sprint_speed_mult: float
var aim_speed_mult: float
var walk_noise_radius: float
var sprint_noise_radius: float
var sprint_step_volume_boost_db: float
## The gait this physics frame: running (sprint held while moving, not aiming) or aiming (fire or
## focus beam held). Neither: the careful walk.
var sprinting: bool = false
var aiming: bool = false
var aim_height: float
var aim_stick_deadzone: float

var max_health: float
var hurt_invulnerable_s: float

## Unit vector on the XZ plane the character is aiming along.
var aim_direction: Vector3 = Vector3.FORWARD
var health: float = 0.0
var dead: bool = false
## Admin cheats (Admin, docs/admin-menu.md): god_mode ignores every hit; noclip floats through
## walls with no gravity (set_noclip).
var god_mode: bool = false
var noclip: bool = false
var _noclip_mask: int = 0
## True while RunScene walks the player down the stairs between floors (docs/contracts.md, Floor
## transition): no control and no damage; RunScene moves the body itself, and the body walks: it
## turns to the way it goes, bobs a step at a time and leans into the flight (data/run.json
## floor_transition.walk_*). Setting it false puts the pose back.
var descending: bool = false:
	set = set_descending
var _descent_last: Vector3 = Vector3.ZERO
var _descent_walked: float = 0.0
var _descent_lean: float = 0.0
## Seconds left in which further hits do nothing.
var invulnerable_left: float = 0.0
## Healing still to come from start_regen(), and how fast it arrives.
var regen_pending: float = 0.0
var regen_rate: float = 0.0

var dodge_speed: float
var dodge_s: float
var dodge_cooldown_s: float
var dodge_invulnerable: bool
var dodge_noise_radius: float
## Seconds left in the dodge under way, and until the next one is allowed.
var dodge_left: float = 0.0
var dodge_cooldown_left: float = 0.0
var dodges: int = 0
var _dodge_dir: Vector3 = Vector3.ZERO
var _dodge_audio: AudioStreamPlayer

var _using_stick: bool = false
var _gravity: float

## Whether "restart" reloads this scene after death (only outside a run).
var _restart_on_death: bool = false

@onready var _pivot: Node3D = $Pivot
@onready var emitter: PulseEmitter = $PulseEmitter
@onready var sweep: PassiveSweep = $PassiveSweep
@onready var gun: Gun = $Pivot/Weapon
@onready var power_ups: PowerUps = $PowerUps
@onready var abilities: Abilities = $Abilities
## Hand flares every character carries (made in _ready).
var hand_flares: HandFlares
@onready var footsteps: Footsteps = $Footsteps
@onready var hit_feedback: HitFeedback = $HitFeedback
@onready var music: MusicDirector = $Music
@onready var pause_menu: PauseMenu = $PauseMenu
## The scanner's heat, or null for a battery character.
var heat: ScannerHeat
## Sgt. Okafor's motion tracker, Subject 9's echolocation and heartbeat (null for the others).
var tracker: MotionTracker
var echo: Echolocation
var heartbeat: Heartbeat
## Multiplies the next pulse's range_mult (Subject 9's Scream sets it for one pulse).
var pulse_range_boost: float = 1.0
var ears: AudioListener3D
var _hurt_audio: AudioStreamPlayer


func _ready() -> void:
	add_to_group(GROUP)
	if character_id.is_empty():
		character_id = GameState.selected_character
	move_speed = Data.num(DATA_FILE, character_id + ".move_speed_mps")
	acceleration = Data.num(DATA_FILE, character_id + ".acceleration_mps2")
	deceleration = Data.num(DATA_FILE, character_id + ".deceleration_mps2")
	turn_speed_rad = deg_to_rad(Data.num(DATA_FILE, character_id + ".turn_speed_deg_s"))
	sprint_speed_mult = Data.num(DATA_FILE, character_id + ".sprint_speed_mult")
	aim_speed_mult = Data.num(DATA_FILE, character_id + ".aim_speed_mult")
	walk_noise_radius = Data.num(DATA_FILE, character_id + ".footstep_noise_radius_m")
	sprint_noise_radius = Data.num(DATA_FILE, character_id + ".sprint_noise_radius_m")
	sprint_step_volume_boost_db = Data.num(DATA_FILE, character_id + ".sprint_step_volume_boost_db")
	aim_height = Data.num(DATA_FILE, character_id + ".aim_height_m")
	aim_stick_deadzone = Data.num(DATA_FILE, character_id + ".aim_stick_deadzone")
	max_health = Data.num(DATA_FILE, character_id + ".max_health")
	hurt_invulnerable_s = Data.num(DATA_FILE, character_id + ".hurt_invulnerable_s")
	dodge_speed = Data.num(DATA_FILE, character_id + ".dodge_speed_mps")
	dodge_s = Data.num(DATA_FILE, character_id + ".dodge_s")
	dodge_cooldown_s = Data.num(DATA_FILE, character_id + ".dodge_cooldown_s")
	dodge_invulnerable = Data.flag(DATA_FILE, character_id + ".dodge_invulnerable")
	dodge_noise_radius = Data.num(DATA_FILE, character_id + ".dodge_noise_radius_m")
	health = max_health
	gun.load_weapon(Data.text(DATA_FILE, character_id + ".starting_weapon"))
	if Data.text(DATA_FILE, character_id + ".scanner") == SCANNER_HEAT:
		heat = ScannerHeat.new()
		heat.name = "ScannerHeat"
		add_child(heat)
		heat.setup(character_id, emitter)
		hit_feedback.watch_heat(heat)
	_add_scanner_extras()
	abilities.setup(self)
	hand_flares = HandFlares.new()
	hand_flares.name = "HandFlares"
	add_child(hand_flares)
	hand_flares.setup(self)
	footsteps.configure(character_id, Data.num(DATA_FILE, character_id + ".footstep_stride_m"),
		Data.num(DATA_FILE, character_id + ".footstep_noise_radius_m"))
	_add_ears()
	_hurt_audio = AudioStreamPlayer.new()
	_hurt_audio.name = "HurtSound"
	_hurt_audio.stream = _own_sound("player_hurt", HURT_SOUND)
	_hurt_audio.volume_db = _own_volume("player_hurt")
	_hurt_audio.bus = SFX_BUS
	add_child(_hurt_audio)
	_dodge_audio = AudioStreamPlayer.new()
	_dodge_audio.name = "DodgeSound"
	_dodge_audio.stream = _own_sound("dodge", DODGE_SOUND)
	_dodge_audio.volume_db = _own_volume("dodge")
	_dodge_audio.bus = SFX_BUS
	add_child(_dodge_audio)
	_gravity = ProjectSettings.get_setting("physics/3d/default_gravity")


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_using_stick = false


func _physics_process(delta: float) -> void:
	invulnerable_left = maxf(invulnerable_left - delta, 0.0)
	dodge_cooldown_left = maxf(dodge_cooldown_left - delta, 0.0)
	_tick_regen(delta)
	if descending:
		_animate_descent(delta)
		return
	if dead:
		_fall(delta)
		# In a run, death ends the run and RunSummary takes the restart key back to the hub.
		if Input.is_action_just_pressed(&"restart") and _restart_on_death:
			get_tree().reload_current_scene()
		return
	_move(delta)
	# The admin menu (AdminMenu) has the pointer and the buttons while it is open or flying.
	if AdminMenu.blocks_actions():
		return
	# The emote wheel (EmoteWheel) has the pointer and the fire button while it is open.
	if not EmoteWheel.is_open():
		_update_aim(delta)
	if Input.is_action_just_pressed(&"pulse"):
		try_pulse()
	if Input.is_action_pressed(&"fire") and not EmoteWheel.blocks_fire() and not AdminMenu.blocks_fire():
		gun.try_fire()
	if Input.is_action_just_pressed(&"reload"):
		gun.reload()
	if Input.is_action_just_pressed(&"decoy"):
		power_ups.throw_decoy()
	if Input.is_action_just_pressed(&"ability"):
		abilities.try_use()
	if InputMap.has_action(HandFlares.ACTION) and Input.is_action_just_pressed(HandFlares.ACTION):
		hand_flares.throw()
	if InputMap.has_action(DODGE_ACTION) and Input.is_action_just_pressed(DODGE_ACTION):
		try_dodge()
	if Input.is_action_just_pressed(&"toggle_sweep"):
		sweep.enabled = not sweep.enabled


## Admin noclip: no collisions with the world or enemies, and no gravity.
func set_noclip(on: bool) -> void:
	if on == noclip:
		return
	noclip = on
	if on:
		_noclip_mask = collision_mask
		collision_mask = 0
	else:
		collision_mask = _noclip_mask


func set_descending(value: bool) -> void:
	if value == descending:
		return
	descending = value
	_descent_last = global_position
	_descent_walked = 0.0
	_descent_lean = 0.0
	if _pivot != null:
		_pivot.position.y = 0.0
		_pivot.rotation.x = 0.0


## The walk down the stairs, from how far RunScene moved the body since the last frame.
func _animate_descent(delta: float) -> void:
	var step: Vector3 = global_position - _descent_last
	_descent_last = global_position
	var flat := Vector3(step.x, 0.0, step.z)
	var length: float = step.length()
	_descent_walked += length
	if flat.length() > MIN_AIM_DISTANCE_M * delta:
		aim_direction = flat.normalized()
		var target_yaw: float = atan2(-aim_direction.x, -aim_direction.z)
		_pivot.rotation.y = rotate_toward(_pivot.rotation.y, target_yaw, turn_speed_rad * delta)
	var stride: float = Data.num(DESCENT_FILE, DESCENT_KEY + "walk_stride_m")
	var bob: float = Data.num(DESCENT_FILE, DESCENT_KEY + "walk_bob_m")
	# Down a step each stride: the body dips as the foot lands and rises as it steps off.
	_pivot.position.y = -bob * absf(sin(PI * _descent_walked / stride)) if stride > 0.0 else 0.0
	# Lean forward (top towards the way it walks, local -Z) as steeply as the path drops.
	var slope: float = clampf(-step.y / length, 0.0, 1.0) if length > 0.0 else 0.0
	var lean_goal: float = -deg_to_rad(Data.num(DESCENT_FILE, DESCENT_KEY + "walk_lean_deg")) * slope
	var rate: float = Data.num(DESCENT_FILE, DESCENT_KEY + "walk_lean_rate")
	_descent_lean = lerpf(_descent_lean, lean_goal, 1.0 - exp(-rate * delta))
	_pivot.rotation.x = _descent_lean


## Fires the pulse if cooldown and scanner allow it. The emitter asks the scanner_power node
## (`heat`) itself (docs/contracts.md). Okafor has no pulse: the key pings his motion tracker.
## Returns true if it fired.
func try_pulse() -> bool:
	if tracker != null:
		return tracker.ping()
	return emitter.try_pulse()


## The motion tracker, echolocation and heartbeat of the characters that have them, and the unlock
## tracker in a run.
func _add_scanner_extras() -> void:
	var scanner: String = Data.text(DATA_FILE, character_id + ".scanner")
	if scanner == SCANNER_MOTION_TRACKER:
		tracker = MotionTracker.new()
		tracker.name = "MotionTracker"
		add_child(tracker)
		tracker.setup(self)
	elif scanner == SCANNER_ECHOLOCATION:
		echo = Echolocation.new()
		echo.name = "Echolocation"
		add_child(echo)
		echo.setup(self)
	if Data.has_value(DATA_FILE, character_id + HEARTBEAT_KEY):
		heartbeat = Heartbeat.new()
		heartbeat.name = "Heartbeat"
		add_child(heartbeat)
		heartbeat.setup(self)
	# Always added: it checks for a run when something happens (the run starts after this).
	var unlocks := CharacterUnlockTracker.new()
	unlocks.name = "CharacterUnlocks"
	add_child(unlocks)
	# The same for the rare crew body that carries a story log (data/story.json body_logs).
	var body_logs := BodyLogTracker.new()
	body_logs.name = "BodyLogs"
	add_child(body_logs)


## Takes the heat scanner away, so the pulse and the focus beam go back to battery rules. For tests
## written against a battery player; a battery character never has one.
func remove_heat() -> void:
	if heat == null:
		return
	heat.remove_from_group(ScannerHeat.GROUP)
	heat.queue_free()
	heat = null


## This character's pulse rules (docs/contracts.md): range_mult, density_mult, lifetime_mult and
## tag_after_pulses, with the shared defaults filled in. PulseEmitter asks its parent for these.
func pulse_rules() -> Dictionary:
	var rules: Dictionary = Player.pulse_rules_for(character_id)
	rules["range_mult"] = float(rules["range_mult"]) * pulse_range_boost
	return rules


## The pulse rules of `id` in data/characters.json ("<id>.pulse"), defaults filled in.
static func pulse_rules_for(id: String) -> Dictionary:
	var rules: Dictionary = PULSE_RULE_DEFAULTS.duplicate()
	for key: String in PULSE_RULE_DEFAULTS:
		var path: String = id + PULSE_RULES_KEY + key
		if id.is_empty() or not Data.has_value(DATA_FILE, path):
			continue
		if PULSE_RULE_DEFAULTS[key] is int:
			rules[key] = Data.integer(DATA_FILE, path)
		else:
			rules[key] = Data.num(DATA_FILE, path)
	return rules


## The character's own version of a player sound (data/audio.json "<sound>_<character>_sound"),
## or `fallback`.
func _own_sound(sound: String, fallback: AudioStream) -> AudioStream:
	var key: String = "%s_%s_sound" % [sound, character_id]
	if Data.has_value(AUDIO_FILE, key):
		return load(SOUND_PATH % Data.text(AUDIO_FILE, key)) as AudioStream
	return fallback


## Its volume: "<sound>_<character>_volume_db" if the character has one, else "<sound>_volume_db".
func _own_volume(sound: String) -> float:
	var key: String = "%s_%s_volume_db" % [sound, character_id]
	if Data.has_value(AUDIO_FILE, key):
		return Data.num(AUDIO_FILE, key)
	return Data.num(AUDIO_FILE, sound + "_volume_db")


## Dashes along `direction` (default: the move input, or the aim when standing still). Returns
## false if dead, already dodging or still cooling down.
func try_dodge(direction: Vector3 = Vector3.ZERO) -> bool:
	if dead or dodge_left > 0.0 or dodge_cooldown_left > 0.0:
		return false
	if direction == Vector3.ZERO:
		var input: Vector2 = Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down")
		direction = Vector3(input.x, 0.0, input.y) if input != Vector2.ZERO else aim_direction
	direction.y = 0.0
	if direction.length_squared() <= 0.0:
		return false
	_dodge_dir = direction.normalized()
	dodge_left = dodge_s
	dodge_cooldown_left = dodge_s + dodge_cooldown_s
	dodges += 1
	if dodge_invulnerable:
		invulnerable_left = maxf(invulnerable_left, dodge_s)
	_dodge_audio.play()
	if dodge_noise_radius > 0.0:
		Events.noise_made.emit(global_position, dodge_noise_radius, self)
	return true


func is_dodging() -> bool:
	return dodge_left > 0.0


## Sets the emitter's fast, free pulsing from what is running now: Overclock (Abilities) and the
## Overcharge power-up (PowerUps). The shorter cooldown wins; with neither, pulses are normal.
func refresh_overcharge() -> void:
	var cooldown: float = INF
	if abilities.overclock_active:
		cooldown = abilities.overclock_cooldown_s
	if power_ups.is_active(PowerUps.KIND_OVERCHARGE):
		cooldown = minf(cooldown, Data.num(PowerUps.DATA_FILE, "overcharge.cooldown_s"))
	if is_inf(cooldown):
		emitter.set_overcharge(false)
	else:
		emitter.set_overcharge(true, cooldown)


## Takes a hit from something at `source_position`. Returns false if it did nothing (dead, or
## still invulnerable from the last hit).
func take_damage(amount: float, source_position: Vector3) -> bool:
	if dead or descending or god_mode or invulnerable_left > 0.0:
		return false
	# Report the health actually lost, not overkill.
	var lost: float = minf(amount, health)
	health -= lost
	invulnerable_left = hurt_invulnerable_s
	_hurt_audio.play()
	Events.player_damaged.emit(lost, health, source_position)
	if health <= 0.0:
		_die()
	return true


## Restores up to `amount` health, never past max_health. Returns how much it actually restored
## (0 if dead or already full), so a pickup can tell whether it was used.
func heal(amount: float) -> float:
	if dead or amount <= 0.0:
		return 0.0
	var before: float = health
	health = minf(health + amount, max_health)
	var healed: float = health - before
	if healed > 0.0:
		Events.player_healed.emit(healed, health)
	return healed


## Heals `total` over time at `rate` per second, on top of any healing still to come. Stops at
## max health (what's left is lost); hits don't interrupt it. Returns the amount accepted: 0 if dead
## or already at full health, so a medkit can tell whether it was used.
func start_regen(total: float, rate: float) -> float:
	if dead or total <= 0.0 or rate <= 0.0 or health >= max_health:
		return 0.0
	regen_pending += total
	regen_rate = rate
	Events.player_regen_started.emit(total, rate)
	return total


func _tick_regen(delta: float) -> void:
	if regen_pending <= 0.0:
		return
	if dead or health >= max_health:
		regen_pending = 0.0
		return
	var step: float = minf(minf(regen_rate * delta, regen_pending), max_health - health)
	health += step
	regen_pending -= step
	if health >= max_health:
		regen_pending = 0.0


func health_fraction() -> float:
	return health / max_health if max_health > 0.0 else 0.0


func _die() -> void:
	dead = true
	# Decided now: in a run the summary owns the restart key, even after it hands back to the hub.
	_restart_on_death = not GameState.is_in_run()
	velocity = Vector3.ZERO
	# The suit's sensors die with you: the sweep stops and the world stays dark.
	sweep.enabled = false
	Events.player_died.emit(global_position)


## Dead: no control, but the body still rests on the floor.
func _fall(delta: float) -> void:
	velocity.x = 0.0
	velocity.z = 0.0
	velocity.y = 0.0 if is_on_floor() else velocity.y - _gravity * delta
	move_and_slide()


func _move(delta: float) -> void:
	if dodge_left > 0.0:
		dodge_left = maxf(dodge_left - delta, 0.0)
		velocity.x = _dodge_dir.x * dodge_speed
		velocity.z = _dodge_dir.z * dodge_speed
		if dodge_left <= 0.0:
			# Out of the dash at walking speed, not at dash speed.
			velocity.x = _dodge_dir.x * move_speed
			velocity.z = _dodge_dir.z * move_speed
		velocity.y = 0.0 if is_on_floor() else velocity.y - _gravity * delta
		move_and_slide()
		return
	var input: Vector2 = Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down")
	if AdminMenu.blocks_move():
		input = Vector2.ZERO
	_update_gait(input)
	var desired := Vector3(input.x, 0.0, input.y) * move_speed * gait_speed_mult()
	var rate: float = acceleration if input != Vector2.ZERO else deceleration
	velocity.x = move_toward(velocity.x, desired.x, rate * delta)
	velocity.z = move_toward(velocity.z, desired.z, rate * delta)
	if is_on_floor() or noclip:
		velocity.y = 0.0
	else:
		velocity.y -= _gravity * delta
	move_and_slide()


## Reads sprint and aim from the input map and sets how loud the steps are.
func _update_gait(input: Vector2) -> void:
	aiming = _held(FIRE_ACTION) or _held(FOCUS_ACTION)
	sprinting = _held(SPRINT_ACTION) and input != Vector2.ZERO and not aiming
	footsteps.noise_radius_m = sprint_noise_radius if sprinting else walk_noise_radius
	footsteps.volume_boost_db = sprint_step_volume_boost_db if sprinting else 0.0


func _held(action: StringName) -> bool:
	return InputMap.has_action(action) and Input.is_action_pressed(action)


## What the walk speed is multiplied by in the gait under way.
func gait_speed_mult() -> float:
	if aiming:
		return aim_speed_mult
	if sprinting:
		return sprint_speed_mult
	return 1.0


func _update_aim(delta: float) -> void:
	var stick: Vector2 = Input.get_vector(&"aim_left", &"aim_right", &"aim_up", &"aim_down")
	if stick.length() > aim_stick_deadzone:
		_using_stick = true
		aim_direction = Vector3(stick.x, 0.0, stick.y).normalized()
	elif not _using_stick:
		var point: Variant = _mouse_ground_point()
		if point is Vector3:
			var flat: Vector3 = (point as Vector3) - global_position
			flat.y = 0.0
			if flat.length() > MIN_AIM_DISTANCE_M:
				aim_direction = flat.normalized()
	var target_yaw: float = atan2(-aim_direction.x, -aim_direction.z)
	_pivot.rotation.y = rotate_toward(_pivot.rotation.y, target_yaw, turn_speed_rad * delta)


## True while the right stick drives the aim (until the mouse moves again). Crosshair reads it.
func using_stick() -> bool:
	return _using_stick


## Where the mouse ray meets the horizontal plane at aim height, or null.
func _mouse_ground_point() -> Variant:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return null
	var mouse: Vector2 = get_viewport().get_mouse_position()
	var plane := Plane(Vector3.UP, global_position.y + aim_height)
	return plane.intersects_ray(camera.project_ray_origin(mouse), camera.project_ray_normal(mouse))


## 3D sound is heard from the player, not from the camera 30 m above. The listener never turns
## (the body doesn't), so left and right on screen are left and right in the ears.
func _add_ears() -> void:
	ears = AudioListener3D.new()
	ears.name = "Ears"
	ears.position = Vector3(0.0, Data.num(AUDIO_FILE, "listener_height_m"), 0.0)
	add_child(ears)
	ears.make_current()
