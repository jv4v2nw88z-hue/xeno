extends XenoTestScene
## Test: the adaptive camera (view.json camera_mode "adaptive"), and the switch back to "fixed".
## A stand-in target walks, aims and shoots; stand-in enemies and a boss stand near it; two walls
## make a corridor. Checks: the angled view, a critically damped follow, the lead towards where it
## walks, the nudge and zoom-out for tagged threats only, the boss zoom, the zoom-in in a corridor,
## the cap on the whole lean (the target stays near the middle of the screen), the hit-direction
## ring centred on the target, the kick on a shot and the shake on a kill, and that the fixed mode
## turns all of it off. Play (F6): the target glides east, then stops by a red stand-in.

## Spots far apart, so the corridor walls never reach the open spot's probe.
const OPEN_SPOT := Vector3(0.0, 0.0, 0.0)
const CORRIDOR_SPOT := Vector3(400.0, 0.0, 0.0)
const CORRIDOR_HALF_WIDTH_M: float = 2.0
const CORRIDOR_LENGTH_M: float = 60.0
const WALL_HEIGHT_M: float = 3.0
const WALL_THICKNESS_M: float = 0.5
const WALK_SPEED: float = 4.0
const SETTLE_FRAMES: int = 180
const LONG_FRAMES: int = 360
const ENEMY_DISTANCE_M: float = 8.0
const BOSS_DISTANCE_M: float = 20.0
const TOLERANCE_M: float = 0.2
const ZOOM_EPSILON: float = 0.02
const PITCH_EPSILON_DEG: float = 0.5
## The target must stay inside this fraction of the screen from each edge, at the fullest lean.
const SCREEN_MARGIN_FRAC: float = 0.15
const SHOT_LENGTH_M: float = 10.0
## A lean far past any cap, to check the screen limit cuts it back.
const HUGE_LEAN_M: float = 100.0
const FRAC_EPSILON: float = 0.01
## Where the aim-lean check puts the cursor, as a fraction of the screen size from the top left.
const CURSOR_FRAC := Vector2(0.85, 0.2)
## How far the aim-lean check moves the camera, to show the lean does not depend on where it is.
const CAMERA_NUDGE := Vector3(5.0, 0.0, -3.0)


class FakeGun extends Node:
	signal shot_fired(from: Vector3, to: Vector3, hit_enemy: bool)


## Walks at `speed` along +X in the physics step, like the player.
class FakeTarget extends Node3D:
	var speed: float = 0.0
	var gun: FakeGun

	func _physics_process(delta: float) -> void:
		position.x += speed * delta


class FakeTag extends RefCounted:
	var on: bool = false

	func is_tagged() -> bool:
		return on


class FakeEnemy extends Node3D:
	var tag: FakeTag = FakeTag.new()


@onready var _camera: TopDownCamera = $Camera

var _target: FakeTarget


func setup() -> void:
	_target = FakeTarget.new()
	_target.name = "Target"
	_target.gun = FakeGun.new()
	_target.add_child(_target.gun)
	_target.add_to_group(Player.GROUP)
	add_child(_target)
	_camera.target_path = _camera.get_path_to(_target)
	_build_corridor()


func run_checks() -> void:
	await wait_physics_frames(2)
	var shake_setting: float = TopDownCamera.read_shake_setting()
	check(TopDownCamera.mode_from_setting(Data.text("view", "camera_mode")) == TopDownCamera.Mode.ADAPTIVE,
		"view.json camera_mode is adaptive")
	_camera.set_mode(TopDownCamera.Mode.ADAPTIVE)
	check(absf(_pitch_deg() - Data.num("view", "camera_adaptive_pitch_deg")) < PITCH_EPSILON_DEG,
		"the adaptive view is angled at camera_adaptive_pitch_deg (%.1f)" % _pitch_deg())
	check(_camera.basis.x.is_equal_approx(Vector3.RIGHT), "the camera never turns: screen right is world +X")
	check(absf(_camera.fov - Data.num("view", "camera_adaptive_fov_deg")) < PITCH_EPSILON_DEG,
		"the adaptive view uses the wide camera_adaptive_fov_deg lens (%.1f)" % _camera.fov)
	_check_aim_lean()

	# Open floor, nothing near.
	await wait_physics_frames(SETTLE_FRAMES)
	var probe_m: float = Data.num("view", "camera_space_probe_m")
	check(absf(_camera.space_m - probe_m) < TOLERANCE_M, "open floor: the space probe hits nothing (%.1f m)" % _camera.space_m)
	var open_zoom: float = clampf(Data.num("view", "camera_space_open_zoom"), Data.num("view", "camera_zoom_min"), Data.num("view", "camera_zoom_max"))
	check(absf(_camera.adaptive_zoom - open_zoom) < ZOOM_EPSILON, "open floor zooms to camera_space_open_zoom (%.2f)" % _camera.adaptive_zoom)
	check(_camera.global_position.distance_to(_camera.goal_position()) < TOLERANCE_M, "standing still, the camera settles on its goal")

	# Walking: lead towards where it walks.
	_target.speed = WALK_SPEED
	await wait_physics_frames(SETTLE_FRAMES)
	var lead: float = minf(WALK_SPEED * Data.num("view", "camera_move_lead_s"), Data.num("view", "camera_move_lead_max_m"))
	check(absf(_camera.move_lead.x - lead) < TOLERANCE_M, "walking east leads the view east (%.2f of %.2f m)" % [_camera.move_lead.x, lead])
	check(_camera.global_position.x > _target.global_position.x, "the camera runs ahead of the walk, not behind it")
	_target.speed = 0.0
	await wait_physics_frames(LONG_FRAMES)
	check(_camera.move_lead.length() < TOLERANCE_M, "stopping lets the lead return (%.2f m)" % _camera.move_lead.length())
	check(_camera.global_position.distance_to(_camera.goal_position()) < TOLERANCE_M, "and the camera settles again")
	_target.global_position = OPEN_SPOT
	await wait_physics_frames(SETTLE_FRAMES)

	# Threats: an untagged enemy changes nothing; tagged, it pulls the frame and the zoom.
	var enemy := FakeEnemy.new()
	enemy.add_to_group(TopDownCamera.ENEMY_GROUP)
	add_child(enemy)
	enemy.global_position = _target.global_position + Vector3.RIGHT * ENEMY_DISTANCE_M
	await wait_physics_frames(SETTLE_FRAMES)
	check(_camera.threats_near == 0, "an enemy you have not scanned does not move the camera")
	check(_camera.frame_offset.length() < TOLERANCE_M, "no framing nudge for it either")
	enemy.tag.on = true
	await wait_physics_frames(LONG_FRAMES)
	var frame: float = minf(ENEMY_DISTANCE_M * Data.num("view", "camera_threat_frame_weight"), Data.num("view", "camera_threat_frame_max_m"))
	check(_camera.threats_near == 1, "a tagged enemy near counts as a threat")
	check(absf(_camera.frame_offset.x - frame) < TOLERANCE_M, "the view nudges towards it (%.2f of %.2f m)" % [_camera.frame_offset.x, frame])
	var threat_zoom: float = minf(open_zoom + Data.num("view", "camera_threat_zoom_per_enemy"), Data.num("view", "camera_zoom_max"))
	check(absf(_camera.adaptive_zoom - threat_zoom) < ZOOM_EPSILON, "and pulls out a little (%.2f of %.2f)" % [_camera.adaptive_zoom, threat_zoom])

	# Boss.
	var boss := FakeEnemy.new()
	boss.add_to_group(TopDownCamera.ENEMY_GROUP)
	boss.add_to_group(TopDownCamera.BOSS_GROUP)
	add_child(boss)
	boss.global_position = _target.global_position + Vector3.LEFT * BOSS_DISTANCE_M
	await wait_physics_frames(LONG_FRAMES)
	check(_camera.boss_near, "a boss in camera_boss_radius_m is noticed")
	var boss_zoom: float = minf(threat_zoom + Data.num("view", "camera_threat_zoom_per_enemy") + Data.num("view", "camera_boss_zoom"), Data.num("view", "camera_zoom_max"))
	check(absf(_camera.adaptive_zoom - boss_zoom) < ZOOM_EPSILON, "a boss pulls the view further out (%.2f of %.2f)" % [_camera.adaptive_zoom, boss_zoom])
	check(_camera.zoom <= Data.num("view", "camera_zoom_total_max") + ZOOM_EPSILON, "the zoom never passes camera_zoom_total_max")

	# The fullest lean still keeps the target on screen.
	_camera.set_look_override(Vector2(1.0, 1.0))
	_target.speed = WALK_SPEED
	await wait_physics_frames(SETTLE_FRAMES)
	check(_camera.total_lean().length() <= Data.num("view", "camera_lean_max_m") + TOLERANCE_M,
		"the whole lean is capped at camera_lean_max_m (%.2f m)" % _camera.total_lean().length())
	var screen: Vector2 = _camera.unproject_position(_target.global_position)
	var size: Vector2 = get_viewport().get_visible_rect().size
	var inner := Rect2(size * SCREEN_MARGIN_FRAC, size * (1.0 - 2.0 * SCREEN_MARGIN_FRAC))
	check(inner.has_point(screen), "at the fullest lean the target stays well inside the screen (%s of %s)" % [screen, size])
	var max_frac: float = Data.num("view", "camera_player_screen_max_frac")
	var capped: Vector2 = _camera.target_screen_frac(_camera.cap_to_screen(Vector3(HUGE_LEAN_M, 0.0, HUGE_LEAN_M)))
	check(absf(capped.x) <= max_frac + FRAC_EPSILON and absf(capped.y) <= max_frac + FRAC_EPSILON,
		"a huge lean is cut back until the target is within camera_player_screen_max_frac (%s)" % capped)
	check(_camera.target_screen_frac(Vector3.ZERO).length() < FRAC_EPSILON, "with no lean the target is in the middle")
	var hud := CanvasLayer.new()
	add_child(hud)
	var arrows := PlayerHud.DamageArrows.new()
	arrows.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud.add_child(arrows)
	await get_tree().process_frame
	check(arrows.centre().distance_to(_camera.unproject_position(_target.global_position)) < 1.0,
		"the hit-direction ring sits on the target, not the screen centre, while the view leans")
	hud.queue_free()
	_camera.set_look_override(Vector2.ZERO, false)
	_target.speed = 0.0
	boss.queue_free()
	enemy.queue_free()
	await wait_physics_frames(LONG_FRAMES)

	# Shots kick the view back; kills nearby shake it.
	var from: Vector3 = _target.global_position
	_target.gun.shot_fired.emit(from, from + Vector3.RIGHT * SHOT_LENGTH_M, false)
	check((_camera.kick.x < 0.0) == (shake_setting > 0.0), "a shot east kicks the view west (%.3f m)" % _camera.kick.x)
	await wait_physics_frames(SETTLE_FRAMES)
	await get_tree().process_frame
	check(_camera.kick == Vector2.ZERO, "the kick settles back to zero")
	check(_camera.h_offset == 0.0 and _camera.v_offset == 0.0, "and the view is still again")
	var corpse := Node3D.new()
	add_child(corpse)
	Events.enemy_killed.emit(corpse, from + Vector3.FORWARD)
	check((_camera.shake_left > 0.0) == (shake_setting > 0.0), "a kill nearby shakes the view")
	corpse.queue_free()
	await wait_physics_frames(SETTLE_FRAMES)

	# Corridor: the view pushes in.
	_target.global_position = CORRIDOR_SPOT
	await wait_physics_frames(LONG_FRAMES)
	check(_camera.space_m < probe_m * 0.5, "in the corridor the probe finds walls close by (%.1f m)" % _camera.space_m)
	check(_camera.adaptive_zoom < open_zoom - ZOOM_EPSILON and _camera.adaptive_zoom < 1.0,
		"a corridor pushes the view in (%.2f)" % _camera.adaptive_zoom)
	check(_camera.adaptive_zoom >= Data.num("view", "camera_zoom_min") - ZOOM_EPSILON, "never past camera_zoom_min")

	# Fixed mode: the first camera, none of the above.
	_camera.set_mode(TopDownCamera.Mode.FIXED)
	check(absf(_pitch_deg() - Data.num("view", "camera_pitch_deg")) < PITCH_EPSILON_DEG,
		"fixed mode goes back to camera_pitch_deg (%.1f)" % _pitch_deg())
	check(absf(_camera.fov - Data.num("view", "camera_fov_deg")) < PITCH_EPSILON_DEG,
		"and to camera_fov_deg (%.1f)" % _camera.fov)
	_target.speed = WALK_SPEED
	await wait_physics_frames(SETTLE_FRAMES)
	check(_camera.move_lead == Vector3.ZERO and _camera.frame_offset == Vector3.ZERO, "fixed mode: no walk lead, no threat framing")
	check(_camera.adaptive_zoom == 1.0 and absf(_camera.zoom - 1.0) < ZOOM_EPSILON, "fixed mode: no adaptive zoom, even in the corridor")
	_target.gun.shot_fired.emit(_target.global_position, _target.global_position + Vector3.RIGHT, false)
	check(_camera.kick == Vector2.ZERO, "fixed mode: shots do not kick the view")
	_target.speed = 0.0
	_camera.set_mode(TopDownCamera.Mode.ADAPTIVE)


## The mouse aim lean: none with the cursor in the middle, towards the cursor (right and up the
## screen is +X and -Z) by camera_aim_lean_frac of its ground offset, and the same wherever the
## camera stands (so it cannot feed back on itself).
func _check_aim_lean() -> void:
	var size: Vector2 = get_viewport().get_visible_rect().size
	check(_camera.aim_lean_at(size * 0.5).length() < TOLERANCE_M, "a cursor in the middle of the screen leans nowhere")
	var cursor: Vector2 = size * CURSOR_FRAC
	var lean: Vector3 = _camera.aim_lean_at(cursor)
	check(lean.x > 0.0 and lean.z < 0.0, "a cursor up and right leans the view up and right (%s)" % lean)
	var height: float = _target.global_position.y
	var ground: Vector3 = (_camera.ground_point(cursor, height) as Vector3) - (_camera.ground_point(size * 0.5, height) as Vector3)
	check(lean.distance_to(ground * Data.num("view", "camera_aim_lean_frac")) < TOLERANCE_M,
		"by camera_aim_lean_frac of the cursor's ground offset from the screen centre")
	var start: Vector3 = _camera.global_position
	_camera.global_position = start + CAMERA_NUDGE
	var moved: Vector3 = _camera.aim_lean_at(cursor)
	_camera.global_position = start
	check(moved.distance_to(lean) < TOLERANCE_M, "and the same wherever the camera stands (%s vs %s)" % [moved, lean])


## Camera pitch below the horizon, in degrees.
func _pitch_deg() -> float:
	var forward: Vector3 = -_camera.global_basis.z
	return rad_to_deg(asin(-forward.y))


func _build_corridor() -> void:
	for side: float in [-1.0, 1.0]:
		var wall := StaticBody3D.new()
		wall.collision_layer = TopDownCamera.WORLD_LAYER_BIT
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(CORRIDOR_LENGTH_M, WALL_HEIGHT_M, WALL_THICKNESS_M)
		shape.shape = box
		wall.add_child(shape)
		add_child(wall)
		wall.global_position = CORRIDOR_SPOT + Vector3(0.0, WALL_HEIGHT_M * 0.5, side * (CORRIDOR_HALF_WIDTH_M + WALL_THICKNESS_M * 0.5))
