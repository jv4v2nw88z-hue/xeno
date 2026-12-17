extends XenoTestScene
## Test: the Act 1 boss fight (Boss, BossProjectile, BossHealthBar, BossFloor) on the boss floor
## (scenes/levels/pump_halls_boss.tscn, made by tools/gen_pump_halls_boss.py).
## - The floor follows Pump halls 3, is Act 1's last (Act 2 follows), holds one boss in group `boss` with a
##   `dead` property, and has a locked exit and stairs down; the objective is kill_boss.
## - The boss sleeps until the player walks into its arena (BossArena, test_boss_arena); the health
##   bar shows from then.
## - Its pattern: a slam (ring telegraph, hits in a radius, shakes the camera, makes a noise), a
##   charge (line telegraph, a rush that hits once) and a spit (a fan of globs).
## - Armour: hits do armour_damage_mult unless a pulse or the focus beam exposed it (gold bar);
##   an EMP does emp_damage. Phase 2 at phase2.health_frac adds globs and a name suffix.
## - Its death: defeated, Events.objective_completed(kill_boss); the locked exit opens and the floor ends
##   only when the player reaches the ExitZone by the stairs (no auto-complete, as on any floor with
##   stairs). The sound hooks (sound_cue) fire for the audio agent.
## Play (F6): the boss floor. WASD, mouse aims, LMB fires, Space pulses (exposes it), RMB focus beam.
## F1 shows the meshes. All boss numbers are placeholders (data/enemies.json boss_act1).

const ENEMY_FILE: String = "enemies"
const LEVELS_FILE: String = "levels"
const BOSS_KEY: String = "boss_act1."
const BOSS_FLOOR_ID: String = "pump_halls_boss"
const NAV_SNAP_M: float = 0.6
const SETTLE_FRAMES: int = 4
const SLACK_FRAMES: int = 20
const PHYSICS_FPS: float = 60.0
const ASLEEP_FRAMES: int = 60
const TEST_DAMAGE: float = 100.0
const TOLERANCE: float = 0.01
## Where the player stands for each attack, from the boss (metres on the ground).
const SLAM_OFFSET: Vector3 = Vector3(3.0, 0.0, 0.0)
const CHARGE_OFFSET: Vector3 = Vector3(0.0, 0.0, 7.0)
const SPIT_OFFSET: Vector3 = Vector3(0.0, 0.0, 6.0)
## A long hurt-invulnerability for the parts of the test that are not about hitting the player.
const SAFE_S: float = 1000.0

@onready var _floor: BossFloor = $Level
@onready var _player: Player = $Player

var _boss: Boss
var _cues: Array[StringName] = []
var _shakes: int = 0
var _boss_noises: int = 0
var _globs: int = 0
var _objectives: PackedStringArray = PackedStringArray()
var _completed: PackedStringArray = PackedStringArray()
var _killed: int = 0
var _phase_changes: int = 0
var _defeats: int = 0


func setup() -> void:
	_player.global_position = _floor.get_spawn("PlayerSpawn")
	if is_headless():
		# Pickups would heal the player mid-check; the fight is tested without them.
		for pickup: Node in get_tree().get_nodes_in_group(&"pickup"):
			pickup.queue_free()


func run_checks() -> void:
	await wait_physics_frames(SETTLE_FRAMES)
	check(await LevelRules.wait_for_navigation(_floor, _floor.get_spawn("PlayerSpawn"), NAV_SNAP_M), "the boss floor's navigation mesh is ready")
	_check_floor()
	if _boss == null:
		return
	_connect_signals()
	await _check_sleep_and_wake()
	await _check_slam()
	await _check_charge()
	await _check_spit()
	_check_armour_and_phase()
	await _check_death()


func _check_floor() -> void:
	check(FloorLevel.next_floor_id("pump_halls_03") == BOSS_FLOOR_ID, "data/levels.json: the boss floor follows Pump halls 3")
	check(ActRules.is_last_floor_of_act(BOSS_FLOOR_ID) and ActRules.act_of(FloorLevel.next_floor_id(BOSS_FLOOR_ID)) == 2,
		"the boss floor is Act 1's last, and Act 2 follows it")
	check(_floor.floor_id == BOSS_FLOOR_ID and _floor.objective_id == "kill_boss", "its objective is kill_boss")
	var exits: Array[Node] = _floor.find_children("*", "", true, false).filter(func(n: Node) -> bool: return n is ExitZone)
	var doors: Array[Node] = _locked_exits()
	check(exits.size() == 1 and doors.size() == 1, "it has one locked exit and one exit zone")
	if not doors.is_empty():
		check((doors[0] as LockedExit).required_objective == "kill_boss" and not (doors[0] as LockedExit).is_open, "the exit is shut until the boss dies")
	check(_floor.get_stairwell(FloorLevel.STAIRS_DOWN_KIND) != null and not _floor.ends_on_boss_death(), "it has stairs down, so the boss's death does not end the floor by itself")
	var bosses: Array[Node] = get_tree().get_nodes_in_group(&"boss")
	check(bosses.size() == 1 and bosses[0] is Boss and _floor.get_bosses().size() == 1, "one boss in group boss")
	if bosses.is_empty() or not bosses[0] is Boss:
		return
	_boss = bosses[0] as Boss
	check(_boss.is_in_group(&"enemy") and "dead" in _boss and not _boss.dead, "the boss is an enemy with a dead property, alive")
	var unseen: PackedStringArray = LevelRules.unseen_violations(_floor)
	check(unseen.is_empty(), "every black mesh, the boss's too, is on the unseen layer only %s" % unseen)
	check(_boss.max_health > Data.num(ENEMY_FILE, "drifter.max_health") * 10.0, "the boss has far more health than a Drifter")


func _connect_signals() -> void:
	_boss.sound_cue.connect(func(cue: StringName, _p: Vector3) -> void: _cues.append(cue))
	_boss.phase_changed.connect(func(_phase: int) -> void: _phase_changes += 1)
	_boss.defeated.connect(func(_b: Boss) -> void: _defeats += 1)
	Events.camera_shake_requested.connect(func(_s: float, _d: float) -> void: _shakes += 1)
	Events.noise_made.connect(func(_o: Vector3, _r: float, source: Node) -> void:
		if source == _boss:
			_boss_noises += 1)
	Events.objective_completed.connect(func(id: String) -> void: _objectives.append(id))
	Events.floor_completed.connect(func(id: String) -> void: _completed.append(id))
	Events.enemy_killed.connect(func(enemy: Node, _p: Vector3) -> void:
		if enemy is Boss:
			_killed += 1)
	get_tree().node_added.connect(func(node: Node) -> void:
		if node is BossProjectile:
			_globs += 1)


func _check_sleep_and_wake() -> void:
	var bar := _boss.get_node("HealthBar") as BossHealthBar
	await wait_physics_frames(ASLEEP_FRAMES)
	check(not _boss.awake and _boss.state_name() == "ASLEEP", "the boss sleeps while the player is far (%.0f m)" % _flat(_boss, _player))
	check(not bar.is_showing(), "its health bar is hidden while it sleeps")
	_put_player(_boss.global_position + SLAM_OFFSET)
	# Inside the arena (BossArena): the doors shut and it wakes boss_arena.wake_delay_s later.
	var wake_frames: int = _seconds(Data.num(LEVELS_FILE, "boss_arena.wake_delay_s"))
	check(await _wait_until(func() -> bool: return _boss.awake, wake_frames + SLACK_FRAMES), "the player walking into its arena wakes it")
	await get_tree().process_frame
	check(bar.is_showing() and absf(bar.fill_fraction() - 1.0) < TOLERANCE, "the health bar shows, full")
	check(bar.name_text() == Data.text(ENEMY_FILE, BOSS_KEY + "display_name"), "it reads the boss's name (%s)" % bar.name_text())
	check(_cues.has(&"wake"), "waking fires the wake sound hook")


func _check_slam() -> void:
	_heal()
	var limit: int = _seconds(Data.num(ENEMY_FILE, BOSS_KEY + "first_attack_delay_s") + Data.num(ENEMY_FILE, BOSS_KEY + "slam.windup_s"))
	check(await _wait_until(func() -> bool: return _boss.slam_hits > 0, limit + SLACK_FRAMES), "the first attack is a slam that hits the player close by")
	check(_boss.slams == 1 and _boss.charges == 0, "the slam came first in the pattern")
	check(is_equal_approx(_player.max_health - _player.health, Data.num(ENEMY_FILE, BOSS_KEY + "slam.damage")), "the slam does its damage")
	check(_shakes >= 1 and _boss_noises >= 1, "the slam shakes the camera and makes a noise")
	check(_cues.has(&"slam_windup") and _cues.has(&"slam"), "the slam fires its sound hooks")


func _check_charge() -> void:
	await _wait_until(func() -> bool: return _boss.state == Enemy.State.RECOVERING, SLACK_FRAMES)
	_heal()
	_put_player(_boss.global_position + CHARGE_OFFSET)
	var limit: int = _seconds(Data.num(ENEMY_FILE, BOSS_KEY + "slam.recover_s") + Data.num(ENEMY_FILE, BOSS_KEY + "charge.windup_s") + Data.num(ENEMY_FILE, BOSS_KEY + "charge.max_s"))
	check(await _wait_until(func() -> bool: return _boss.charges > 0, limit + SLACK_FRAMES), "the second attack is a charge")
	var start: Vector3 = _boss.global_position
	check(await _wait_until(func() -> bool: return _boss.charge_hits > 0, limit + SLACK_FRAMES), "the charge rushes into the player and hits")
	check(_flat_points(start, _boss.global_position) > Data.num(ENEMY_FILE, BOSS_KEY + "charge.hit_radius_m"), "the charge covered ground")
	check(is_equal_approx(_player.max_health - _player.health, Data.num(ENEMY_FILE, BOSS_KEY + "charge.damage")), "the charge does its damage, once")
	check(_cues.has(&"charge_windup") and _cues.has(&"charge"), "the charge fires its sound hooks")


func _check_spit() -> void:
	await _wait_until(func() -> bool: return _boss.state == Enemy.State.RECOVERING, SLACK_FRAMES)
	_heal()
	_put_player(_boss.global_position + SPIT_OFFSET)
	var limit: int = _seconds(Data.num(ENEMY_FILE, BOSS_KEY + "charge.recover_s") + Data.num(ENEMY_FILE, BOSS_KEY + "spit.windup_s"))
	check(await _wait_until(func() -> bool: return _boss.spits > 0 and _globs > 0, limit + SLACK_FRAMES), "the third attack is a spit")
	check(_globs == Data.integer(ENEMY_FILE, BOSS_KEY + "spit.count"), "the spit fires a fan of %d globs (%d)" % [Data.integer(ENEMY_FILE, BOSS_KEY + "spit.count"), _globs])
	var travel: int = _seconds(SPIT_OFFSET.length() / Data.num(ENEMY_FILE, BOSS_KEY + "spit.speed_mps"))
	check(await _wait_until(func() -> bool: return _boss.spit_hits > 0, travel + SLACK_FRAMES), "a glob hits the player")
	check(is_equal_approx(_player.max_health - _player.health, Data.num(ENEMY_FILE, BOSS_KEY + "spit.damage")), "a glob does its damage")
	var range_frames: int = _seconds(Data.num(ENEMY_FILE, BOSS_KEY + "spit.range_m") / Data.num(ENEMY_FILE, BOSS_KEY + "spit.speed_mps"))
	await wait_physics_frames(range_frames + SLACK_FRAMES)
	check(get_tree().get_nodes_in_group(BossProjectile.GROUP).is_empty() and _find_globs() == 0, "every glob is gone after its range")


func _check_armour_and_phase() -> void:
	_player.invulnerable_left = SAFE_S
	var bar := _boss.get_node("HealthBar") as BossHealthBar
	_boss.exposed_left = 0.0
	bar._process(0.0)
	check(bar.caption_text() == Data.text("hud", "boss_bar.caption_armoured") and bar.timer_fraction() == 0.0,
		"unexposed, the bar says %s" % bar.caption_text())
	check(bar.hint_text() == Data.text("hud", "boss_bar.hint_both"), "and a hint says how to break the armour (%s)" % bar.hint_text())
	var before: float = _boss.health
	_boss.take_damage(TEST_DAMAGE, _boss.global_position, _player.global_position)
	var armour: float = Data.num(ENEMY_FILE, BOSS_KEY + "armour_damage_mult")
	check(is_equal_approx(before - _boss.health, TEST_DAMAGE * armour), "unexposed, its armour cuts a hit to x%.2f" % armour)
	_boss.on_pulse_hit(_boss.global_position, _player.global_position)
	check(_boss.is_exposed(), "a pulse hit exposes it")
	bar._process(0.0)
	check(bar.caption_text() == Data.text("hud", "boss_bar.caption_exposed") and bar.timer_fraction() > 0.9 and bar.exposes == 1,
		"the bar says %s and its strip starts counting the exposure down" % bar.caption_text())
	check(bar.get_node("ExposedSound") != null, "with a sound as it opens")
	before = _boss.health
	_boss.take_damage(TEST_DAMAGE, _boss.global_position, _player.global_position)
	check(is_equal_approx(before - _boss.health, TEST_DAMAGE), "exposed, it takes full damage")
	bar._process(0.0)
	check(absf(bar.fill_fraction() - _boss.health_fraction()) < TOLERANCE and bar._fill.color == Data.color(ENEMY_FILE, BOSS_KEY + "health_bar.exposed_fill_color"),
		"the bar follows its health and turns gold while it is exposed")
	before = _boss.health
	_boss.on_emp(_player.global_position)
	check(is_equal_approx(before - _boss.health, Data.num(ENEMY_FILE, BOSS_KEY + "emp_damage")) and not _boss.dead, "an EMP hurts it but does not kill it")
	check(_boss.phase == Boss.PHASE_ONE and _phase_changes == 0, "still in phase 1")
	var to_phase_two: float = _boss.health - _boss.max_health * Data.num(ENEMY_FILE, BOSS_KEY + "phase2.health_frac")
	_boss.exposed_left = _boss.exposed_s
	_boss.take_damage(to_phase_two, _boss.global_position, _player.global_position)
	bar._process(0.0)
	check(_boss.phase == Boss.PHASE_TWO and _phase_changes == 1 and _cues.has(&"phase2"), "half its health gone, it enters phase 2")
	check(bar.name_text().ends_with(Data.text(ENEMY_FILE, BOSS_KEY + "health_bar.phase2_suffix")), "the bar's name shows phase 2 (%s)" % bar.name_text())


func _check_death() -> void:
	_boss.exposed_left = _boss.exposed_s
	_boss.take_damage(_boss.health + TEST_DAMAGE, _boss.global_position, _player.global_position)
	check(_boss.dead and _defeats == 1 and _killed == 1, "enough damage kills it: defeated and Events.enemy_killed, once")
	check(_cues.has(&"defeat"), "its death fires the defeat sound hook")
	check(_objectives == PackedStringArray(["kill_boss"]) and _floor.objective_done, "its death completes the kill_boss objective")
	await get_tree().process_frame
	check(get_tree().get_nodes_in_group(&"boss").is_empty(), "the dead boss leaves the boss group (freed)")
	var door := _locked_exits()[0] as LockedExit
	check(door.is_open, "its death opens the locked exit")
	var delay: int = _seconds(Data.num(LEVELS_FILE, BossFloor.CLEAR_DELAY_KEY))
	await wait_physics_frames(delay + SLACK_FRAMES)
	check(_completed.is_empty() and not _floor.completed, "the floor does not end by itself: the player walks to the stairs")
	var exit := _floor.find_children("*", "", true, false).filter(func(n: Node) -> bool: return n is ExitZone)[0] as ExitZone
	_put_player(exit.global_position)
	check(await _wait_until(func() -> bool: return not _completed.is_empty(), SLACK_FRAMES * 3), "reaching the exit zone completes the floor")
	check(_completed == PackedStringArray([BOSS_FLOOR_ID]) and _floor.completed, "Events.floor_completed(pump_halls_boss), once")
	check(not _player.dead, "the player lived through the test")


# --- Helpers ---

func _put_player(pos: Vector3) -> void:
	_player.global_position = Vector3(pos.x, _player.global_position.y, pos.z)
	_player.velocity = Vector3.ZERO


func _heal() -> void:
	_player.health = _player.max_health
	_player.invulnerable_left = 0.0


func _wait_until(condition: Callable, max_frames: int) -> bool:
	for _i: int in max_frames:
		if condition.call():
			return true
		await get_tree().physics_frame
	return condition.call()


func _seconds(s: float) -> int:
	return ceili(s * PHYSICS_FPS)


func _flat(a: Node3D, b: Node3D) -> float:
	return _flat_points(a.global_position, b.global_position)


func _flat_points(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _find_globs() -> int:
	return _floor.find_children("BossGlob*", "", true, false).size()


## The floor's LockedExit (the arena's doors share group "door" with it).
func _locked_exits() -> Array[Node]:
	return get_tree().get_nodes_in_group(LockedExit.GROUP).filter(func(n: Node) -> bool: return n is LockedExit)
