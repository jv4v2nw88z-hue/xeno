extends XenoTestScene
## Test: the PLACEHOLDER bosses of Acts 2 to 4 (Boss with boss_type boss_act2/3/4, data/enemies.json)
## on their boss floors (crew_quarters_03, survey_labs_03, cavern_03, made by tools/gen_acts_2_4.py).
## One script for all three; each test scene (scenes/tests/test_boss_act<N>.tscn) sets act and holds
## that floor.
## - The floor is a BossFloor whose objective is kill_boss, holding one boss of the act's type, with
##   a locked exit and stairs down.
## - The boss sleeps, wakes when the player comes close; its health bar shows its own name.
## - Its first attack is the first of its pattern; then every attack it has is forced once and
##   checked: lash (a cone close by), blink (it lands beside the player), summon (adds, capped),
##   nova (a ring of globs), beam (a sweep that hits once), burrow (it goes under: no damage, no
##   collision, then erupts by the player) and pools (hazards that hurt over time).
## - Exposure follows exposed_by: The Host only by the focus beam, The Array only by a pulse (and it
##   answers a pulse between attacks with its pulse_answer), The Deep by both.
## - Phase 2 at phase2.health_frac: the phase 2 pattern (if any) and the name suffix.
## - Its death: its adds die with it, Events.objective_completed(kill_boss), the locked exit opens;
##   on the run's last floor (cavern_03) the floor completes after boss_floor.clear_delay_s.
## Play (F6): the act's boss floor with the boss. WASD, mouse aims, LMB fires, Space pulses, RMB focus.

const ENEMY_FILE: String = "enemies"
const LEVELS_FILE: String = "levels"
const BOSS_OBJECTIVE: String = "kill_boss"
const FLOORS: Dictionary[int, String] = {2: "crew_quarters_03", 3: "survey_labs_03", 4: "cavern_03"}
const NAV_SNAP_M: float = 0.6
const SETTLE_FRAMES: int = 4
const SLACK_FRAMES: int = 30
const PHYSICS_FPS: float = 60.0
const ASLEEP_FRAMES: int = 30
const TEST_DAMAGE: float = 100.0
## Where the player stands from the boss for each attack (metres, on the ground, along +Z).
const NEAR_M: float = 2.5
const MID_M: float = 6.0
## How close a blink or an eruption must land to the player (on top of its own offset).
const LAND_SLACK_M: float = 1.0
const SAFE_S: float = 1000.0

## The act (2, 3 or 4) of the boss under test.
@export var act: int = 2

@onready var _floor: BossFloor = $Level
@onready var _player: Player = $Player

var _boss: Boss
## Where the boss sleeps; each forced attack starts from here, so the player stays in the arena.
var _home: Vector3 = Vector3.ZERO
var _key: String = ""
var _cues: Array[StringName] = []
var _globs: int = 0
var _objectives: PackedStringArray = PackedStringArray()
var _completed: PackedStringArray = PackedStringArray()


func setup() -> void:
	_player.global_position = _floor.get_spawn("PlayerSpawn")
	if is_headless():
		for pickup: Node in get_tree().get_nodes_in_group(&"pickup"):
			pickup.queue_free()
		# The floor's hand-placed enemies are not part of the boss test.
		for node: Node in _floor.find_children("*", "CharacterBody3D", true, false):
			if node is Enemy and not node is Boss:
				node.process_mode = Node.PROCESS_MODE_DISABLED


func run_checks() -> void:
	await wait_physics_frames(SETTLE_FRAMES)
	check(await LevelRules.wait_for_navigation(_floor, _floor.get_spawn("PlayerSpawn"), NAV_SNAP_M), "the boss floor's navigation mesh is ready")
	_check_floor()
	if _boss == null:
		return
	_connect_signals()
	await _check_wake()
	await _check_first_attack()
	for attack_name: StringName in _attacks():
		await _force(attack_name)
	await _check_exposure()
	_check_phase_two()
	await _check_death()


func _check_floor() -> void:
	check(FLOORS.has(act) and _floor.floor_id == FLOORS[act], "the scene holds Act %d's boss floor (%s)" % [act, _floor.floor_id])
	check(ActRules.is_last_floor_of_act(_floor.floor_id) and _floor.objective_id == BOSS_OBJECTIVE and not ActRules.boss_is_stub(act),
		"it is the act's last floor and its objective is kill_boss, not a stub")
	var bosses: Array[Boss] = _floor.get_bosses()
	check(bosses.size() == 1 and get_tree().get_nodes_in_group(Boss.BOSS_GROUP).size() == 1, "one boss in group boss")
	if bosses.is_empty():
		return
	_boss = bosses[0]
	_home = _boss.global_position
	_key = String(_boss.enemy_type) + "."
	check(_boss.enemy_type == StringName("boss_act%d" % act), "the boss is boss_act%d (%s)" % [act, _boss.display_name])
	check(Data.has_value(ENEMY_FILE, _key + "_placeholder"), "data/enemies.json marks it a placeholder")
	check(_boss.max_health > Data.num(ENEMY_FILE, "drifter.max_health") * 10.0, "it has far more health than a Drifter")
	var doors: Array[Node] = get_tree().get_nodes_in_group(LockedExit.GROUP)
	check(doors.size() == 1 and (doors[0] as LockedExit).required_objective == BOSS_OBJECTIVE and not (doors[0] as LockedExit).is_open,
		"a locked exit waits for the boss")
	check(_exit() != null and _floor.get_stairwell(FloorLevel.STAIRS_DOWN_KIND) != null, "stairs down lie past the exit")
	var unseen: PackedStringArray = LevelRules.unseen_violations(_floor)
	check(unseen.is_empty(), "every black mesh, the boss's too, is on the unseen layer only %s" % unseen)


func _connect_signals() -> void:
	_boss.sound_cue.connect(func(cue: StringName, _p: Vector3) -> void: _cues.append(cue))
	Events.objective_completed.connect(func(id: String) -> void: _objectives.append(id))
	Events.floor_completed.connect(func(id: String) -> void: _completed.append(id))
	get_tree().node_added.connect(func(node: Node) -> void:
		if node is BossProjectile:
			_globs += 1)


func _check_wake() -> void:
	var bar := _boss.get_node("HealthBar") as BossHealthBar
	await wait_physics_frames(ASLEEP_FRAMES)
	check(not _boss.awake, "the boss sleeps while the player is far (%.0f m)" % _flat(_boss.global_position, _player.global_position))
	_put_player(_boss.global_position + Vector3(0.0, 0.0, MID_M))
	check(await _wait_until(func() -> bool: return _boss.awake, SLACK_FRAMES), "the player coming close wakes it")
	await get_tree().process_frame
	check(bar.is_showing() and bar.name_text() == Data.text(ENEMY_FILE, _key + "display_name"),
		"its health bar shows its own name (%s)" % bar.name_text())
	check(_cues.has(&"wake"), "waking fires the wake sound hook")


func _check_first_attack() -> void:
	var first := StringName(String(Data.section(ENEMY_FILE, _key.trim_suffix("."))["pattern"][0]))
	var limit: int = _seconds(Data.num(ENEMY_FILE, _key + "first_attack_delay_s")) + SLACK_FRAMES
	check(await _wait_until(func() -> bool: return _boss.attacks_started > 0, limit), "it attacks within its first-attack delay")
	check(_boss.attack_counts.get(first, 0) == 1, "its first attack is the first of its pattern (%s: %s)" % [first, _boss.attack_counts])


## Every attack the boss uses, in the order of its patterns, once each.
func _attacks() -> Array[StringName]:
	var out: Array[StringName] = []
	for attack_name: StringName in _boss.pattern + _boss.phase2_pattern:
		if not out.has(attack_name):
			out.append(attack_name)
	return out


## Puts the player where the attack can reach, starts it, and checks what it did.
func _force(attack_name: StringName) -> void:
	await _wait_idle()
	_clear_arena()
	_heal()
	_boss.global_position = _home
	_boss.velocity = Vector3.ZERO
	var offset: float = NEAR_M if attack_name == &"lash" else MID_M
	if attack_name == &"beam":
		offset = Data.num(ENEMY_FILE, _key + "beam.length_m") * 0.5
	_put_player(_home + Vector3.BACK * offset)
	await get_tree().physics_frame
	if attack_name == &"nova":
		# The ring starts unturned, so its glob at index count / 2 flies due south (into the arena);
		# the player stands on that glob's line, set just before the attack so nothing moves it first.
		_boss.set(&"_nova_turns", 0)
		var count: int = _boss.call(&"_count", &"nova")
		var dir: Vector3 = Vector3.FORWARD.rotated(Vector3.UP, TAU * float(count / 2) / float(count))
		_boss.global_position = _home
		_put_player(_home + dir * offset)
	var hits_before: int = _boss.attack_hits.get(attack_name, 0)
	var counts_before: int = _boss.attack_counts.get(attack_name, 0)
	var globs_before: int = _globs
	var adds_before: int = _alive_adds()
	_boss.call(&"_begin", attack_name, _player)
	check(_boss.attack_counts.get(attack_name, 0) == counts_before + 1 and _cues.has(StringName(String(attack_name) + "_windup")),
		"%s: it winds up (sound hook %s_windup)" % [attack_name, attack_name])
	var windup: int = _seconds(Data.num(ENEMY_FILE, _key + String(attack_name) + ".windup_s"))
	match attack_name:
		&"lash", &"blink":
			check(await _wait_until(func() -> bool: return _boss.attack_hits.get(attack_name, 0) > hits_before, windup + SLACK_FRAMES),
				"%s: it hits the player" % attack_name)
			check(is_equal_approx(_player.max_health - _player.health, Data.num(ENEMY_FILE, _key + String(attack_name) + ".damage")),
				"%s: it does its damage" % attack_name)
			if attack_name == &"blink":
				check(_flat(_boss.global_position, _player.global_position) <= Data.num(ENEMY_FILE, _key + "blink.offset_m") + LAND_SLACK_M,
					"blink: it lands beside the player")
		&"summon":
			await wait_physics_frames(windup + SETTLE_FRAMES)
			var want: int = mini(Data.integer(ENEMY_FILE, _key + "summon.count"), Data.integer(ENEMY_FILE, _key + "summon.max_alive") - adds_before)
			check(_alive_adds() - adds_before == want, "summon: %d adds join the fight (%d)" % [want, _alive_adds() - adds_before])
			var ids: Array = Data.section(ENEMY_FILE, _key + "summon")["enemies"]
			check(_boss.summoned.all(func(e: Enemy) -> bool: return ids.has(String(e.enemy_type))), "summon: the adds are its summon.enemies %s" % [ids])
			# An add that is freed drops out of the list (no error from the freed node).
			var alive: int = _boss.alive_summons()
			if alive > 0:
				_boss.summoned[0].free()
				check(_boss.alive_summons() == alive - 1, "summon: a freed add drops out of its adds")
			# The adds wait (still alive) so the rest of the test is about the boss.
			for add: Enemy in _boss.summoned:
				add.process_mode = Node.PROCESS_MODE_DISABLED
		&"nova":
			await wait_physics_frames(windup + SETTLE_FRAMES)
			var count: int = _boss.call(&"_count", &"nova")
			check(_globs - globs_before == count, "nova: a ring of %d globs (%d)" % [count, _globs - globs_before])
			var travel: int = _seconds(MID_M / Data.num(ENEMY_FILE, _key + "nova.speed_mps"))
			check(await _wait_until(func() -> bool: return _boss.attack_hits.get(&"nova", 0) > hits_before, travel + SLACK_FRAMES),
				"nova: a glob of the ring hits the player")
		&"beam":
			var sweep: int = _seconds(Data.num(ENEMY_FILE, _key + "beam.sweep_s"))
			check(await _wait_until(func() -> bool: return _boss.state == Enemy.State.LUNGING, windup + SLACK_FRAMES), "beam: it sweeps")
			check(await _wait_until(func() -> bool: return _boss.state == Enemy.State.RECOVERING, sweep + SLACK_FRAMES), "beam: the sweep ends")
			check(_boss.attack_hits.get(&"beam", 0) == hits_before + 1, "beam: it crosses the player and hits once")
			check(is_equal_approx(_player.max_health - _player.health, Data.num(ENEMY_FILE, _key + "beam.damage")), "beam: it does its damage")
		&"burrow":
			check(await _wait_until(func() -> bool: return _boss.burrowed, windup + SLACK_FRAMES), "burrow: it goes under")
			var before: float = _boss.health
			_boss.exposed_left = _boss.exposed_s
			_boss.take_damage(TEST_DAMAGE, _boss.global_position, _player.global_position)
			_boss.on_emp(_player.global_position)
			check(is_equal_approx(_boss.health, before) and _boss.collision_layer == 0, "burrow: under the floor nothing hurts it and it has no collision")
			var limit: int = _seconds(Data.num(ENEMY_FILE, _key + "burrow.max_s") + Data.num(ENEMY_FILE, _key + "burrow.erupt_windup_s"))
			check(await _wait_until(func() -> bool: return not _boss.burrowed, limit + SLACK_FRAMES), "burrow: it erupts")
			check(_flat(_boss.global_position, _player.global_position) <= Data.num(ENEMY_FILE, _key + "burrow.erupt_radius_m")
				and _boss.attack_hits.get(&"burrow", 0) > hits_before and _cues.has(Boss.ERUPT),
				"burrow: it comes up by the player and the eruption hits")
			check(_boss.collision_layer != 0, "burrow: back up, it collides again")
		&"pools":
			await wait_physics_frames(windup + SETTLE_FRAMES)
			var pools: Array[Node] = get_tree().get_nodes_in_group(BossHazard.GROUP)
			var count: int = _boss.call(&"_count", &"pools")
			check(pools.size() >= count, "pools: %d pools on the floor (%d)" % [count, pools.size()])
			var tick: int = _seconds(Data.num(ENEMY_FILE, _key + "pools.tick_s"))
			check(await _wait_until(func() -> bool: return _boss.attack_hits.get(&"pools", 0) > hits_before, tick + SLACK_FRAMES),
				"pools: the one under the player hurts it")
			var life: int = _seconds(Data.num(ENEMY_FILE, _key + "pools.lifetime_s"))
			_player.invulnerable_left = SAFE_S
			check(await _wait_until(func() -> bool: return get_tree().get_nodes_in_group(BossHazard.GROUP).is_empty(), life + SLACK_FRAMES),
				"pools: they dry up after their lifetime")
	check(_cues.has(attack_name if attack_name != &"burrow" else Boss.BURROW), "%s: it fires its sound hook" % attack_name)


func _check_exposure() -> void:
	await _wait_idle()
	_player.invulnerable_left = SAFE_S
	var by: Array = Data.section(ENEMY_FILE, _key.trim_suffix(".")).get("exposed_by", [Boss.EXPOSE_PULSE, Boss.EXPOSE_FOCUS, Boss.EXPOSE_TRACKER])
	_boss.exposed_left = 0.0
	_boss.on_focus_hit(_boss.global_position, _player.global_position)
	check(_boss.is_exposed() == by.has(Boss.EXPOSE_FOCUS), "the focus beam %s it" % ("exposes" if by.has(Boss.EXPOSE_FOCUS) else "does not expose"))
	_boss.exposed_left = 0.0
	_boss.on_tracker_hit(_boss.global_position, _player.global_position)
	check(_boss.is_exposed() == by.has(Boss.EXPOSE_TRACKER) and by.has(Boss.EXPOSE_TRACKER),
		"Okafor's tracker ping exposes it (he has no pulse or focus beam)")
	var bar := _boss.get_node("HealthBar") as BossHealthBar
	_boss.exposed_left = 0.0
	bar._process(0.0)
	var hint_key: String = "hint_both" if by.has(Boss.EXPOSE_PULSE) and by.has(Boss.EXPOSE_FOCUS) else ("hint_pulse" if by.has(Boss.EXPOSE_PULSE) else "hint_focus")
	check(bar.hint_text() == Data.text("hud", "boss_bar." + hint_key), "its bar's hint fits it: %s" % bar.hint_text())
	_boss.exposed_left = 0.0
	var started: int = _boss.attacks_started
	var answer: String = Data.text(ENEMY_FILE, _key + "pulse_answer") if Data.has_value(ENEMY_FILE, _key + "pulse_answer") else ""
	await _wait_idle()
	_boss.on_pulse_hit(_boss.global_position, _player.global_position)
	check(_boss.is_exposed() == by.has(Boss.EXPOSE_PULSE), "a pulse %s it" % ("exposes" if by.has(Boss.EXPOSE_PULSE) else "does not expose"))
	if not answer.is_empty():
		check(_boss.attacks_started == started + 1 and _boss.attack == Boss.ATTACK_NAMES[StringName(answer)],
			"between attacks it answers a pulse with a %s" % answer)
		var counted: int = _boss.attacks_started
		_boss.on_pulse_hit(_boss.global_position, _player.global_position)
		check(_boss.attacks_started == counted, "it does not answer again within its cooldown")
	var before: float = _boss.health
	_boss.exposed_left = 0.0
	_boss.take_damage(TEST_DAMAGE, _boss.global_position, _player.global_position)
	check(is_equal_approx(before - _boss.health, TEST_DAMAGE * Data.num(ENEMY_FILE, _key + "armour_damage_mult")), "unexposed, its armour cuts a hit")


func _check_phase_two() -> void:
	var bar := _boss.get_node("HealthBar") as BossHealthBar
	var to_phase_two: float = _boss.health - _boss.max_health * Data.num(ENEMY_FILE, _key + "phase2.health_frac")
	_boss.exposed_left = _boss.exposed_s
	_boss.take_damage(to_phase_two, _boss.global_position, _player.global_position)
	bar._process(0.0)
	check(_boss.phase == Boss.PHASE_TWO and _cues.has(&"phase2"), "it enters phase 2")
	check(bar.name_text().ends_with(Data.text(ENEMY_FILE, _key + "health_bar.phase2_suffix")), "the bar's name shows phase 2 (%s)" % bar.name_text())
	if not _boss.phase2_pattern.is_empty():
		var index: int = _boss.pattern_index
		_boss.attack = Boss.Attack.NONE
		_boss.state = Enemy.State.CHASING
		_boss.call(&"_start_attack", _player)
		check(_boss.attack == Boss.ATTACK_NAMES[_boss.phase2_pattern[index % _boss.phase2_pattern.size()]], "in phase 2 it follows its phase 2 pattern")


func _check_death() -> void:
	var adds: Array[Enemy] = _boss.summoned.duplicate()
	if _boss.burrowed:
		_boss.call(&"_come_up")
	_boss.exposed_left = _boss.exposed_s
	_boss.take_damage(_boss.health + TEST_DAMAGE, _boss.global_position, _player.global_position)
	check(_boss.dead and _cues.has(&"defeat"), "enough damage kills it (defeat sound hook)")
	check(not adds.is_empty() and adds.all(func(e: Enemy) -> bool: return not is_instance_valid(e) or e.dead), "its adds die with it (%d)" % adds.size())
	check(_objectives == PackedStringArray([BOSS_OBJECTIVE]) and _floor.objective_done, "its death completes kill_boss")
	var door := get_tree().get_nodes_in_group(LockedExit.GROUP)[0] as LockedExit
	check(door.is_open, "its death opens the locked exit")
	var delay: int = _seconds(Data.num(LEVELS_FILE, BossFloor.CLEAR_DELAY_KEY))
	await wait_physics_frames(delay + SLACK_FRAMES)
	if FloorLevel.next_floor_id(_floor.floor_id).is_empty():
		check(_completed == PackedStringArray([_floor.floor_id]), "the run's last floor completes after the delay (RUN CLEARED)")
	else:
		check(_completed.is_empty(), "the floor waits for the player to walk down the stairs")
		_player.global_position = _exit().global_position
		_player.velocity = Vector3.ZERO
		check(await _wait_until(func() -> bool: return not _completed.is_empty(), SLACK_FRAMES), "reaching the exit completes the floor")
	check(not _player.dead, "the player lived through the test")


# --- Helpers ---

func _wait_idle() -> void:
	await _wait_until(func() -> bool: return _boss.attack == Boss.Attack.NONE and _boss.state == Enemy.State.CHASING, _seconds(SAFE_S / 100.0))


## Takes away what the boss's own attacks between forced ones left behind (pools, globs in flight)
## and stills its adds (kept alive, so the death check can see them die with it), so each forced
## attack is checked alone and nothing else hurts the player first.
func _clear_arena() -> void:
	for group: StringName in [BossHazard.GROUP, BossProjectile.GROUP]:
		for node: Node in get_tree().get_nodes_in_group(group):
			node.queue_free()
	_boss.alive_summons()
	for add: Enemy in _boss.summoned:
		add.process_mode = Node.PROCESS_MODE_DISABLED


func _alive_adds() -> int:
	return _boss.alive_summons()


func _exit() -> ExitZone:
	for node: Node in _floor.find_children("*", "", true, false):
		if node is ExitZone:
			return node as ExitZone
	return null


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


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
