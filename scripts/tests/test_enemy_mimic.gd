extends XenoTestScene
## Test: the Mimic. Disguised, it is world to every scanner: the pulse and the sweep paint it in
## white wall points, it never turns red or blips, and noises don't move it. When the player comes
## close it moves: it reveals itself with a short shriek, rejoins the enemies and attacks. Lose it
## and, after standing idle for redisguise_s, it goes still and white again.
## Play (F6): pulse (Space). The block 5 m east of you looks like a crate. Walk up to it and it
## shrieks and comes for you; pulse again and it is red. Run to the far room and wait, then come
## back and pulse: it is a "crate" again. F1 shows the grey box.

const SETTLE_FRAMES: int = 10
const MAX_WAVE_FRAMES: int = 240
const MOVE_FRAMES: int = 30
const EXTRA_S: float = 6.0
const NEAR_BODY_M: float = 0.7
const MIMIC_OFFSET := Vector3(5.0, 0.0, 0.0)
const CLOSE_OFFSET := Vector3(-2.0, 0.0, 0.0)
## Far from the Mimic and out of its sight: Room B, past the corridor.
const ESCAPE_POSITION := Vector3(20.0, 0.0, 0.0)

var _tagged: Array[Node3D] = []

@onready var _level: GreyBoxLevel = $GreyBox01
@onready var _player: Player = $Player
@onready var _mimic: Mimic = $Mimic
@onready var _cloud: PointCloud = $PointCloud


func setup() -> void:
	_player.global_position = _level.get_spawn("PlayerSpawn")
	_mimic.global_position = _player.global_position + MIMIC_OFFSET
	_cloud.record_history = true


func run_checks() -> void:
	await wait_physics_frames(SETTLE_FRAMES)
	Events.enemy_tagged.connect(_on_enemy_tagged)
	var start: Vector3 = _mimic.global_position
	check(_mimic.enemy_type == &"mimic" and _mimic.display_name == Data.text("enemies", "mimic.display_name"),
		"it exposes enemy_type and display_name (contracts)")
	check((_mimic.get_node("Body") as MeshInstance3D).layers == TopDownCamera.UNSEEN_LAYER_BIT,
		"its black body is on the unseen render layer only")
	check(_mimic.is_disguised() and _mimic.is_in_group(Mimic.DISGUISED_GROUP) and not _mimic.is_in_group(Enemy.ENEMY_GROUP),
		"it starts disguised: in group disguised, not in enemy")

	# Disguised: the pulse paints it white and it never blips.
	check(_player.emitter.try_pulse(), "the player pulses")
	var frames: int = 0
	while _player.emitter.active and frames < MAX_WAVE_FRAMES:
		await get_tree().physics_frame
		frames += 1
	check(_count_near(PointCloud.PointType.WALL, start) > 0, "the pulse paints it as wall points (%d white)" % _count_near(PointCloud.PointType.WALL, start))
	check(_count_near(PointCloud.PointType.ENEMY, start) == 0, "no red point anywhere on it (pulse or sweep)")
	check(_mimic.tag.hit_count == 0 and not _mimic.tag.is_tagged() and not _tagged.has(_mimic),
		"no tag, no Events.enemy_tagged: it never blips")
	_mimic.on_focus_hit(start + Vector3.UP, _player.global_position)
	check(_mimic.tag.hit_count == 1 and not _mimic.tag.is_tagged() and not _tagged.has(_mimic) and _mimic.is_disguised(),
		"a direct scan hook (the focus beam) gets a white point only, and it stays disguised")
	Events.noise_made.emit(_player.global_position, Data.num("pulse", "noise_radius_m"), self)
	await wait_physics_frames(MOVE_FRAMES)
	check(_mimic.heard_count == 0 and _mimic.is_disguised() and _mimic.global_position.distance_to(start) < NEAR_BODY_M,
		"a noise doesn't move it: it waits")

	# The player comes close: it moves, and shows itself.
	_player.global_position = start + CLOSE_OFFSET
	await wait_physics_frames(2)
	check(_mimic.reveals == 1 and not _mimic.is_disguised(), "within reveal_radius_m it reveals itself")
	check(_mimic.is_in_group(Enemy.ENEMY_GROUP) and not _mimic.is_in_group(Mimic.DISGUISED_GROUP), "it rejoins the enemy group")
	check(_mimic.voice.attack_voice.playing and _mimic.voice.attack_voice.stream == Mimic.REVEAL_SHRIEK,
		"with a short shriek (mimic_reveal.wav)")
	var gap_before: float = _mimic.global_position.distance_to(_player.global_position)
	await wait_physics_frames(MOVE_FRAMES)
	check(_mimic.state == Enemy.State.WINDUP or _mimic.global_position.distance_to(_player.global_position) < gap_before,
		"it comes for the player (%s)" % _mimic.state_name())
	_player.emitter.cooldown_left = 0.0
	check(_player.emitter.try_pulse(), "the player pulses again")
	frames = 0
	while not _tagged.has(_mimic) and frames < MAX_WAVE_FRAMES:
		await get_tree().physics_frame
		frames += 1
	check(_tagged.has(_mimic) and _mimic.tag.is_tagged(), "revealed, the pulse tags it red like any enemy")

	# Lose it: it stands idle, then goes still and white again. (Left alone it would follow the
	# player's last position all the way to Room B, so the test drops its trail by hand.)
	_player.global_position = ESCAPE_POSITION
	await wait_physics_frames(2)
	_mimic.state = Enemy.State.IDLE
	var max_frames: int = ceili((Data.num("enemies", "mimic.redisguise_s") + EXTRA_S) * Engine.physics_ticks_per_second)
	frames = 0
	while not _mimic.is_disguised() and frames < max_frames:
		await get_tree().physics_frame
		frames += 1
	check(_mimic.is_disguised() and _mimic.disguises == 2 and _mimic.is_in_group(Mimic.DISGUISED_GROUP),
		"after redisguise_s idle it disguises again")
	check(not _mimic.tag.is_tagged(), "disguising drops its red tag")


func _count_near(type: PointCloud.PointType, pos: Vector3) -> int:
	var count: int = 0
	for i: int in _cloud.total_written:
		if _cloud.history_types[i] != type:
			continue
		var p: Vector3 = _cloud.history_positions[i]
		if Vector2(p.x - pos.x, p.z - pos.z).length() < NEAR_BODY_M:
			count += 1
	return count


func _on_enemy_tagged(enemy: Node3D, _distance: float) -> void:
	_tagged.append(enemy)
