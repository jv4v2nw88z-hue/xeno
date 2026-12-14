extends XenoTestScene
## Test: hit feedback and the dodge. A hit shows a red wedge pointing where it came from, stops the
## game for a moment (hit-stop) and asks the camera to shake, harder for bigger hits; an EMP and an
## overheat shake it too. The dodge dashes, can't be hit while dashing, makes a noise (WARDEN-7)
## and has a cooldown. Numbers: data/feedback.json, data/characters.json warden_7.dodge_*.
## Play (F6): press H to be hit from a random side and watch the wedge. Press J (test-only key) to
## dodge along your move input; the "dodge" input does the same once it is in the input map.

const SETTLE_FRAMES: int = 10
const SPARE_FRAMES: int = 3
const SMALL_HIT: float = 5.0
const BIG_HIT: float = 40.0
const SOURCE_DISTANCE_M: float = 3.0
const DIRECTION_TOLERANCE: float = 0.01
const DISTANCE_TOLERANCE_M: float = 0.3
const SANDBOX_HIT: float = 10.0
const SANDBOX_HIT_KEY: Key = KEY_H
const SANDBOX_DODGE_KEY: Key = KEY_J

var _shakes: Array[Vector2] = []
var _noises: Array[float] = []

@onready var _player: Player = $Player


func setup() -> void:
	_player.sweep.enabled = false


## Sandbox only (F6): H hurts you from a random side, J dodges.
func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if key.physical_keycode == SANDBOX_HIT_KEY:
		var angle: float = randf() * TAU
		_player.take_damage(SANDBOX_HIT, _player.global_position + Vector3(cos(angle), 0.0, sin(angle)) * SOURCE_DISTANCE_M)
	elif key.physical_keycode == SANDBOX_DODGE_KEY:
		_player.try_dodge()


func run_checks() -> void:
	await wait_physics_frames(SETTLE_FRAMES)
	Events.camera_shake_requested.connect(func(strength: float, seconds: float) -> void: _shakes.append(Vector2(strength, seconds)))
	Events.noise_made.connect(func(_o: Vector3, radius: float, source: Node) -> void:
		if source == _player:
			_noises.append(radius))
	var hud := _player.get_node("Hud") as PlayerHud
	var feedback: HitFeedback = _player.hit_feedback
	var tick: int = Engine.physics_ticks_per_second
	var at: Vector3 = _player.global_position

	# A hit from the east: a wedge to the right, a hit-stop, a shake.
	check(_player.take_damage(SMALL_HIT, at + Vector3.RIGHT * SOURCE_DISTANCE_M), "setup: a hit from the east lands")
	var dirs: Array[Vector2] = hud.damage_directions()
	check(dirs.size() == 1 and dirs[0].distance_to(Vector2.RIGHT) < DIRECTION_TOLERANCE, "the wedge points right, at the source (%s)" % str(dirs))
	check(feedback.is_stopping() and is_equal_approx(Engine.time_scale, feedback.hit_stop_time_scale),
		"the game slows to hit_stop_time_scale (%.2f)" % Engine.time_scale)
	check(_shakes.size() == 1 and is_equal_approx(_shakes[0].y, Data.num("feedback", "hit_shake_s")), "and asks the camera to shake for hit_shake_s")
	var small_shake: float = _shakes[0].x if not _shakes.is_empty() else 0.0
	for _i: int in ceili(feedback.hit_stop_s * tick) + SPARE_FRAMES:
		await get_tree().process_frame
	check(not feedback.is_stopping() and is_equal_approx(Engine.time_scale, 1.0), "after hit_stop_s of real time the game runs at full speed")

	# A bigger hit from the north (screen up): another wedge, a harder shake.
	await wait_physics_frames(ceili(_player.hurt_invulnerable_s * tick) + SPARE_FRAMES)
	check(_player.take_damage(BIG_HIT, at + Vector3.FORWARD * SOURCE_DISTANCE_M), "setup: a hit from the north lands")
	dirs = hud.damage_directions()
	check(dirs.size() >= 1 and dirs[-1].distance_to(Vector2.UP) < DIRECTION_TOLERANCE, "its wedge points up the screen (%s)" % str(dirs))
	check(_shakes.size() == 2 and _shakes[1].x > small_shake, "a bigger hit shakes harder (%.2f > %.2f)" % [_shakes[-1].x, small_shake])
	check(_shakes[-1].x <= Data.num("feedback", "hit_shake_max") + DIRECTION_TOLERANCE and small_shake >= Data.num("feedback", "hit_shake_min") - DIRECTION_TOLERANCE, "within hit_shake_min..max")
	await wait_physics_frames(ceili(Data.num("feedback", "damage_indicator_s") * tick) + SPARE_FRAMES * 4)
	check(hud.damage_directions().is_empty(), "the wedges fade after damage_indicator_s")

	# EMP and overheat shakes.
	Events.emp_fired.emit(at, 1.0, 0)
	check(_shakes.size() == 3 and is_equal_approx(_shakes[-1].x, Data.num("feedback", "emp_shake_strength")), "an EMP shakes the camera")
	_player.heat.add_heat(_player.heat.heat_max)
	check(_shakes.size() == 4 and is_equal_approx(_shakes[-1].x, Data.num("feedback", "overheat_shake_strength")), "so does an overheat")
	check(TopDownCamera.SETTINGS_PATH == PauseSettings.DEFAULT_PATH and TopDownCamera.SHAKE_SETTING_KEY == PauseSettings.SHAKE_KEY, "the camera scales shakes by the setting the pause menu saves (same file and key)")

	# Dodge.
	var start: Vector3 = _player.global_position
	var noises_before: int = _noises.size()
	check(_player.try_dodge(Vector3.RIGHT), "the player dodges east")
	check(_noises.size() == noises_before + 1 and is_equal_approx(_noises[-1], _player.dodge_noise_radius),
		"WARDEN-7's dodge is a noise (%.0f m)" % _player.dodge_noise_radius)
	await get_tree().physics_frame
	check(_player.is_dodging() and not _player.take_damage(SMALL_HIT, at), "nothing hits a dodging player")
	check(not _player.try_dodge(Vector3.LEFT), "no second dodge during one")
	await wait_physics_frames(ceili(_player.dodge_s * tick) + SPARE_FRAMES)
	var dashed: float = _player.global_position.x - start.x
	var expected: float = _player.dodge_speed * _player.dodge_s
	check(not _player.is_dodging() and absf(dashed - expected) < DISTANCE_TOLERANCE_M + _player.move_speed * SPARE_FRAMES / float(tick),
		"it dashes about dodge_speed_mps x dodge_s (%.2f m, expected %.2f)" % [dashed, expected])
	check(not _player.try_dodge(Vector3.RIGHT), "then it cools down")
	await wait_physics_frames(ceili(_player.dodge_cooldown_s * tick) + SPARE_FRAMES)
	check(_player.try_dodge(Vector3.LEFT), "and dodges again after dodge_cooldown_s (%.1f s)" % _player.dodge_cooldown_s)
	# Come to rest, so no footstep starts while the test shuts its sounds down.
	await wait_physics_frames(ceili(_player.dodge_s * tick) + SETTLE_FRAMES * 3)
	_player.footsteps.set_physics_process(false)
