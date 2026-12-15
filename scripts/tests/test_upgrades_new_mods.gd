extends XenoTestScene
## Test: the ricochet, heatmap and ghost trail upgrades (data/mods.json, RunUpgrades.apply()), and the
## battery regen cap and toggle (data/pulse.json).
##   Ricochet: wall hits send a reflected ray on with the wave, adding dots past the corner.
##   Heatmap: wall dots near an enemy (at the pulse's start) are written as HEAT points, warmer
##     closer to it; far walls stay plain.
##   Ghost trail: a tagged enemy drops dim GHOST dots at its feet for follow_s.
##   Battery: regen stops at battery_regen_cap; with no regen the battery doesn't refill.
## Play (F6): the grey box with all three upgrades at their top level. Space pulses: bounced dots
## fill the corners, the walls near the Drifter glow orange, and the Drifter leaves a dim trail.

const SETTLE_FRAMES: int = 10
const MAX_WAVE_FRAMES: int = 360
const TRAIL_SPARE_FRAMES: int = 10
const REGEN_FRAMES: int = 120
const RICOCHET_ID: String = "ricochet"
const HEATMAP_ID: String = "heatmap"
const GHOST_TRAIL_ID: String = "ghost_trail"
const FAR_M: float = 1000.0
const LOW_BATTERY_PCT: float = 40.0
const CAP_PCT: float = 45.0
## Slack on the heat radius check (the enemy's own size, rounding of the ray steps).
const HEAT_TOLERANCE_M: float = 0.5

@onready var _level: GreyBoxLevel = $GreyBox01
@onready var _player: Player = $Player
@onready var _drifter: Drifter = $Drifter
@onready var _cloud: PointCloud = $PointCloud
@onready var _upgrades: RunUpgrades = $Upgrades


func setup() -> void:
	_player.global_position = _level.get_spawn("PlayerSpawn")
	_drifter.global_position = _level.get_spawn("DrifterSpawnCorridor")
	_player.sweep.enabled = false
	if not is_headless():
		_play_mode.call_deferred()


func run_checks() -> void:
	await wait_physics_frames(SETTLE_FRAMES)
	var emitter: PulseEmitter = _player.emitter
	emitter.uses_battery = false
	emitter.ignore_cooldown = true
	check(_upgrades.player == _player and _upgrades.ghost_trail != null, "RunUpgrades links the player and keeps a GhostTrail")
	check(emitter.ricochet_bounces == 0 and emitter.heatmap_radius_m == 0.0, "no ricochet or heatmap without the upgrades")

	# A plain pulse for the baseline.
	var plain: int = await _pulse_points(emitter)
	check(emitter.bounce_rays == 0 and emitter.heat_points == 0, "a plain pulse bounces nothing and heats nothing")

	# Ricochet.
	_set_level(RICOCHET_ID, UpgradeRules.max_level(RICOCHET_ID))
	var want_bounces: int = int(UpgradeRules.level_value(RICOCHET_ID, _upgrades.level_of(RICOCHET_ID), "bounces", 0.0))
	check(emitter.ricochet_bounces == want_bounces and want_bounces > 0, "ricochet sets the pulse's bounces (%d)" % emitter.ricochet_bounces)
	var bounced: int = await _pulse_points(emitter)
	check(emitter.bounce_rays > 0, "wall hits send bounce rays (%d)" % emitter.bounce_rays)
	check(bounced > plain, "a ricochet pulse writes more dots (%d vs %d)" % [bounced, plain])
	check(emitter.open_bounce_count() == 0, "every bounce ray is done when the pulse ends")
	_set_level(RICOCHET_ID, 0)
	check(emitter.ricochet_bounces == 0, "dropping ricochet turns bounces off")

	# Heatmap.
	_set_level(HEATMAP_ID, UpgradeRules.max_level(HEATMAP_ID))
	var radius: float = emitter.heatmap_radius_m
	check(radius > 0.0, "heatmap sets the heat radius (%.1f m)" % radius)
	var start: int = _cloud.history_types.size()
	var source: Vector3 = _drifter.global_position
	await _pulse_points(emitter)
	check(emitter.heat_points > 0, "walls near the Drifter are written warm (%d heat dots)" % emitter.heat_points)
	var near_ok: bool = true
	var heat_seen: int = 0
	for i: int in range(start, _cloud.history_types.size()):
		if _cloud.history_types[i] == PointCloud.PointType.HEAT:
			heat_seen += 1
			var pos: Vector3 = _cloud.history_positions[i]
			var flat := Vector2(pos.x - source.x, pos.z - source.z)
			near_ok = near_ok and flat.length() <= radius + HEAT_TOLERANCE_M
	check(heat_seen == emitter.heat_points and near_ok, "every heat dot lies within reach of the Drifter")
	var here: float = emitter.heat_at(source)
	var far: float = emitter.heat_at(source + Vector3(FAR_M, 0.0, 0.0))
	check(here > 0.9 and far == 0.0, "heat is warm at the Drifter (%.2f) and cold far away (%.2f)" % [here, far])
	_set_level(HEATMAP_ID, 0)

	# Ghost trail.
	_set_level(GHOST_TRAIL_ID, 1)
	var trail: GhostTrail = _upgrades.ghost_trail
	check(trail.follow_s > 0.0 and trail.drop_interval_s > 0.0, "ghost trail level 1 has a follow time and a drop interval")
	var before: int = trail.dots_written
	Events.enemy_tagged.emit(_drifter, 1.0)
	check(trail.followed_count() == 1, "a tagged enemy is followed")
	var follow_frames: int = ceili(trail.follow_s * Engine.physics_ticks_per_second)
	await wait_physics_frames(follow_frames + TRAIL_SPARE_FRAMES)
	var dropped: int = trail.dots_written - before
	var expected: int = ceili(trail.follow_s / trail.drop_interval_s)
	check(dropped >= expected - 1 and dropped <= expected + 1, "it drops about one dot per interval (%d, want ~%d)" % [dropped, expected])
	check(trail.followed_count() == 0, "the trail stops after follow_s")
	var ghost_type: bool = _cloud.history_types.size() > 0 and _cloud.history_types[_cloud.history_types.size() - 1] == PointCloud.PointType.GHOST
	check(ghost_type, "trail dots are dim ghost dots")
	# A followed enemy that dies (is freed) mid-trail is dropped quietly (playtest 2026-12-15: it
	# was cast after being freed, a script error every frame).
	var doomed := Node3D.new()
	doomed.add_to_group(&"enemy")
	add_child(doomed)
	Events.enemy_tagged.emit(doomed, 1.0)
	check(trail.followed_count() == 1, "a second tagged enemy is followed")
	doomed.free()
	await wait_physics_frames(2)
	check(trail.followed_count() == 0, "a freed enemy is dropped from the trail")
	_set_level(GHOST_TRAIL_ID, 0)
	Events.enemy_tagged.emit(_drifter, 1.0)
	check(trail.followed_count() == 0, "without the upgrade nothing is followed")

	# Battery regen cap and toggle.
	emitter.uses_battery = true
	emitter.battery_pct = LOW_BATTERY_PCT
	var regen: float = emitter.battery_regen
	var cap: float = emitter.battery_regen_cap
	emitter.battery_regen_cap = CAP_PCT
	await wait_physics_frames(REGEN_FRAMES)
	if regen > 0.0:
		check(emitter.battery_pct > LOW_BATTERY_PCT and emitter.battery_pct <= CAP_PCT + 0.001,
			"regen refills but stops at the cap (%.1f%%)" % emitter.battery_pct)
	emitter.battery_regen = 0.0
	emitter.battery_pct = LOW_BATTERY_PCT
	await wait_physics_frames(REGEN_FRAMES)
	check(is_equal_approx(emitter.battery_pct, LOW_BATTERY_PCT), "with regen off the battery stays put (%.1f%%)" % emitter.battery_pct)
	emitter.battery_regen = regen
	emitter.battery_regen_cap = cap


func _set_level(id: String, lvl: int) -> void:
	if lvl <= 0:
		_upgrades.levels.erase(id)
	else:
		_upgrades.levels[id] = lvl
	_upgrades.apply()


## Fires one pulse and waits for it to finish; returns the dots it wrote.
func _pulse_points(emitter: PulseEmitter) -> int:
	var before: int = _cloud.total_written
	emitter.try_pulse()
	await get_tree().physics_frame
	var frames: int = 0
	while emitter.active and frames < MAX_WAVE_FRAMES:
		await get_tree().physics_frame
		frames += 1
	return _cloud.total_written - before


func _play_mode() -> void:
	for id: String in [RICOCHET_ID, HEATMAP_ID, GHOST_TRAIL_ID]:
		_upgrades.levels[id] = UpgradeRules.max_level(id)
	_upgrades.apply()
