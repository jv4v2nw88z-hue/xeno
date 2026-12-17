extends XenoTestScene
## Test: story logs on crew bodies (data/story.json body_logs, "body:<piece>" logs). The rule
## (HubRules.pick_body_log): a body carries a log only when its roll falls under the chance, fewer
## bodies than the per-run cap have carried one, and a "body:<its piece>" log is still unfound.
## Every body piece of data/levels.json dressing.bodies has logs. On a real floor, BodyLogTracker
## puts the log pickup beside one body at most (the cap), the pulse's lowest ray reads it, and
## taking it finds the log for good (GameState.record_body_log, Events.story_log_found), readable
## once comms is built. A floor unloaded with its log untaken finds nothing.
## Play (F6): nothing to see; it runs its checks headless.

const PLAYER_SCENE: PackedScene = preload("res://scenes/player/player.tscn")
const STORY: String = "story"
const PULSE: String = "pulse"
## A floor with two survey bodies (tools/gen_dressing.py).
const FLOOR_ID: String = "survey_labs_02"
const PIECE: String = "crew_body_survey"
const PLACEHOLDER_TAG: String = "[PLACEHOLDER]"
const SURE_ROLL: float = 0.0
const NEVER_ROLL: float = 0.999
const OFFSET_TOLERANCE_M: float = 0.05
const RAY_BACK_M: float = 3.0
const PICKUP_LAYER_BIT: int = 1 << 3
const SETTLE_FRAMES: int = 4

var _found_ids: PackedStringArray = PackedStringArray()


func run_checks() -> void:
	Events.story_log_found.connect(func(id: String) -> void: _found_ids.append(id))
	_check_data()
	_check_rule()
	await _check_floor()


func _check_data() -> void:
	var chance: float = Data.num(STORY, "body_logs.chance")
	var cap: int = Data.integer(STORY, "body_logs.per_run_cap")
	check(chance > 0.0 and chance < 1.0 and cap >= 1, "body logs: chance %.2f, at most %d a run" % [chance, cap])
	var pieces: PackedStringArray = BodyLogTracker.body_pieces()
	var missing := PackedStringArray()
	for piece: String in pieces:
		if _logs_of(piece).is_empty():
			missing.append(piece)
	check(pieces.size() >= 3 and missing.is_empty(),
		"every body piece (%s) has body logs (none: %s)" % [", ".join(pieces), ", ".join(missing)])
	var stray := PackedStringArray()
	var count: int = 0
	for entry: Dictionary in HubRules.logs():
		var how: String = entry["found"]
		if not how.begins_with(HubRules.FOUND_BODY_PREFIX):
			continue
		count += 1
		if not pieces.has(how.trim_prefix(HubRules.FOUND_BODY_PREFIX)) or not String(entry["text"]).begins_with(PLACEHOLDER_TAG):
			stray.append(entry["id"])
	check(count >= 6 and stray.is_empty(), "%d body logs, each on a body piece and marked placeholder (not: %s)" % [count, ", ".join(stray)])


func _check_rule() -> void:
	var meta: Dictionary = HubRules.empty_meta()
	var chance: float = Data.num(STORY, "body_logs.chance")
	var cap: int = Data.integer(STORY, "body_logs.per_run_cap")
	var first: String = _logs_of(PIECE)[0]
	check(HubRules.pick_body_log(meta, PIECE, chance, 0).is_empty(), "a roll at the chance or above carries nothing")
	check(HubRules.pick_body_log(meta, PIECE, SURE_ROLL, 0) == first, "a roll under the chance carries the piece's first log")
	check(HubRules.pick_body_log(meta, PIECE, SURE_ROLL, cap).is_empty(), "no body carries one once the run's cap is reached")
	check(HubRules.pick_body_log(meta, "crate", SURE_ROLL, 0).is_empty(), "a piece with no body logs carries nothing")
	var second: String = HubRules.pick_body_log(meta, PIECE, SURE_ROLL, 0, PackedStringArray([first]))
	check(not second.is_empty() and second != first, "a log already on a body this run is skipped (%s)" % second)
	check(HubRules.find_log(meta, first) and not HubRules.find_log(meta, first), "a log is found once")
	check(HubRules.pick_body_log(meta, PIECE, SURE_ROLL, 0) == second, "a found log is never carried again")
	var fresh: PackedStringArray = HubRules.find_logs(meta, PackedStringArray([HubRules.FOUND_BODY_PREFIX + PIECE]))
	check(not fresh.has(second), "the other triggers never find a body log (only taking one does)")


func _check_floor() -> void:
	GameState.meta[HubRules.LOGS_FOUND_KEY] = []
	GameState.run_body_logs = 0
	var level := (load(FloorLevel.scene_path(FLOOR_ID)) as PackedScene).instantiate() as FloorLevel
	add_child(level)
	var tracker := BodyLogTracker.new()
	add_child(tracker)
	await wait_physics_frames(SETTLE_FRAMES)
	var bodies: Array[Node3D] = BodyLogTracker.bodies_in(level)
	check(bodies.size() >= 2, "%s has %d crew bodies" % [FLOOR_ID, bodies.size()])

	tracker.roll_source = func() -> float: return NEVER_ROLL
	check(tracker.place_logs(level).is_empty() and GameState.run_body_logs == 0, "bodies that roll high carry nothing")
	tracker.roll_source = func() -> float: return SURE_ROLL
	var placed: Array[Pickup] = tracker.place_logs(level)
	var cap: int = Data.integer(STORY, "body_logs.per_run_cap")
	check(placed.size() == cap and GameState.run_body_logs == cap,
		"every body rolls a log, but only %d of %d carry one (the cap)" % [placed.size(), bodies.size()])
	if placed.is_empty():
		return
	var pickup: Pickup = placed[0]
	var id: String = str(pickup.get_meta(BodyLogTracker.LOG_META))
	check(_logs_of(PIECE).has(id), "the survey body carries a survey log (%s)" % id)
	var offset: PackedFloat32Array = Data.floats(STORY, "body_logs.pickup_offset_m")
	var body := pickup.get_parent() as Node3D
	check(body != null and pickup.position.distance_to(Vector3(offset[0], offset[1], offset[2])) < OFFSET_TOLERANCE_M,
		"the log lies beside its body (%s)" % (body.name if body != null else "none"))
	await wait_physics_frames(SETTLE_FRAMES)
	check(_ray_reads(pickup), "the pulse's lowest ray reads the log pickup")

	var player := PLAYER_SCENE.instantiate() as Player
	add_child(player)
	await wait_physics_frames(SETTLE_FRAMES)
	check(pickup.try_collect(player), "walking over the log takes it")
	await get_tree().process_frame
	check((GameState.meta[HubRules.LOGS_FOUND_KEY] as Array).has(id) and GameState.run_logs_found.has(id)
		and _found_ids.has(id), "taking it finds the log for good, this run too, and says so (Events.story_log_found)")
	check(not HubRules.read_log(GameState.meta, id), "it stays encrypted until comms is built")
	(GameState.meta[HubRules.ROOMS_KEY] as Array).append(_comms_room())
	check(HubRules.read_log(GameState.meta, id), "with comms the hub reads it like any log")

	# A floor left with its log untaken finds nothing.
	GameState.run_body_logs = 0
	var left: Array[Pickup] = tracker.place_logs(level)
	var left_id: String = str(left[0].get_meta(BodyLogTracker.LOG_META)) if not left.is_empty() else ""
	check(not left_id.is_empty() and left_id != id, "the next log on a body is another one (%s)" % left_id)
	level.queue_free()
	player.queue_free()
	await wait_physics_frames(SETTLE_FRAMES)
	check(not (GameState.meta[HubRules.LOGS_FOUND_KEY] as Array).has(left_id), "a log left on an unloaded floor is not found")
	GameState.run_body_logs = 0
	tracker.queue_free()


func _logs_of(piece: String) -> PackedStringArray:
	var ids := PackedStringArray()
	for entry: Dictionary in HubRules.logs():
		if entry["found"] == HubRules.FOUND_BODY_PREFIX + piece:
			ids.append(entry["id"])
	return ids


func _comms_room() -> String:
	for id: String in HubRules.room_ids():
		if bool((HubRules.room(id).get(HubRules.EFFECT_KEY, {}) as Dictionary).get(HubRules.LOGS_EFFECT, false)):
			return id
	return ""


## True when a ray at the pulse's lowest slot height, from outside, hits the pickup's case.
func _ray_reads(pickup: Pickup) -> bool:
	var y: float = Data.floats(PULSE, "ray_heights_m")[0]
	var at := Vector3(pickup.global_position.x, y, pickup.global_position.z)
	var space: PhysicsDirectSpaceState3D = pickup.get_world_3d().direct_space_state
	for direction: Vector3 in [Vector3.FORWARD, Vector3.BACK, Vector3.LEFT, Vector3.RIGHT]:
		var query := PhysicsRayQueryParameters3D.create(at - direction * RAY_BACK_M, at, PICKUP_LAYER_BIT)
		var hit: Dictionary = space.intersect_ray(query)
		if not hit.is_empty() and hit["collider"] == pickup:
			return true
	return false
