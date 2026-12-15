extends XenoTestScene
## Test: camera zones (data/view.json camera_zones; CameraZones, CameraZone). Stand-in rooms: a safe
## room, a corridor, a room with a boss, an open spot with no room, and a hand-placed CameraZone
## inside a corridor. Checks: which zone each spot picks (a hand-placed zone wins, a dead boss
## doesn't count), the smoothstep blend in and out over blend_in_s / blend_out_s, the corridor lead
## along the long side with its flip margin, that the adaptive camera takes the zone's zoom, pitch
## and aim lean, that the fixed camera ignores zones, and the off switch.
## Play (F6): the target hops between the spots every few seconds.

const SAFE_SPOT := Vector3(0.0, 0.0, 0.0)
const CORRIDOR_SPOT := Vector3(200.0, 0.0, 0.0)
const BOSS_SPOT := Vector3(400.0, 0.0, 0.0)
const OPEN_SPOT := Vector3(600.0, 0.0, 0.0)
const HAND_ZONE_SPOT := Vector3(800.0, 0.0, 0.0)
const DEAD_BOSS_SPOT := Vector3(1000.0, 0.0, 0.0)
const ROOM_CELLS := Vector2i(10, 10)
## A corridor 2 cells wide, 15 long, along world Z.
const CORRIDOR_CELLS := Vector2i(2, 15)
const HAND_ZONE_SIZE := Vector2(6.0, 6.0)
const SETTLE_FRAMES: int = 240
const SANDBOX_HOP_S: float = 4.0
const EPSILON: float = 0.01
const PITCH_EPSILON_DEG: float = 0.5
const ADAPTIVE_ZOOM: float = 1.1
const HALF: float = 0.5
const FLIP_SMALL_M: float = 0.2
const FLIP_BIG_M: float = 1.0


class FakeTarget extends Node3D:
	pass


class FakeBoss extends Node3D:
	var dead: bool = false


@onready var _camera: TopDownCamera = $Camera

var _target: FakeTarget
var _hop_left: float = SANDBOX_HOP_S
var _hop: int = 0


func setup() -> void:
	_target = FakeTarget.new()
	_target.name = "Target"
	_target.add_to_group(Player.GROUP)
	add_child(_target)
	_camera.target_path = _camera.get_path_to(_target)
	_add_room("SafeRoom", SAFE_SPOT, ROOM_CELLS, "safe")
	_add_room("Corridor", CORRIDOR_SPOT, CORRIDOR_CELLS, "corridor")
	_add_room("BossRoom", BOSS_SPOT, ROOM_CELLS, "large")
	_add_boss("Boss", BOSS_SPOT, false)
	_add_room("HandZoneCorridor", HAND_ZONE_SPOT, CORRIDOR_CELLS, "corridor")
	var zone := CameraZone.new()
	zone.name = "HandZone"
	zone.profile = "safe_room"
	zone.size_m = HAND_ZONE_SIZE
	zone.position = HAND_ZONE_SPOT
	add_child(zone)
	_add_room("DeadBossRoom", DEAD_BOSS_SPOT, ROOM_CELLS, "large")
	_add_boss("DeadBoss", DEAD_BOSS_SPOT, true)


func _process(delta: float) -> void:
	if is_headless():
		return
	_hop_left -= delta
	if _hop_left <= 0.0:
		_hop_left = SANDBOX_HOP_S
		var spots: Array[Vector3] = [SAFE_SPOT, CORRIDOR_SPOT, BOSS_SPOT, OPEN_SPOT, HAND_ZONE_SPOT]
		_hop = (_hop + 1) % spots.size()
		_target.global_position = spots[_hop]


func run_checks() -> void:
	await wait_physics_frames(2)
	var zones: CameraZones = CameraZones.new()
	var tree: SceneTree = get_tree()
	check(zones.enabled, "camera zones are on (view.json camera_zones_enabled)")
	check(zones.pick(tree, SAFE_SPOT)["profile"] == "safe_room", "a safe room picks safe_room")
	var corridor: Dictionary = zones.pick(tree, CORRIDOR_SPOT)
	check(corridor["profile"] == "corridor" and (corridor["axis"] as Vector3).is_equal_approx(Vector3(0.0, 0.0, 1.0)),
		"a corridor picks corridor, its long side along Z")
	check(zones.pick(tree, BOSS_SPOT)["profile"] == "boss_arena", "a room with a live boss picks boss_arena")
	check(zones.pick(tree, DEAD_BOSS_SPOT)["profile"] == CameraZones.NONE, "a dead boss doesn't count")
	check(zones.pick(tree, OPEN_SPOT)["profile"] == CameraZones.NONE, "outside every room: no zone")
	check(zones.pick(tree, HAND_ZONE_SPOT)["profile"] == "safe_room", "a hand-placed CameraZone wins over the room")

	# The blend: smoothstep from the values in use to the zone's, and back.
	var blend_in: float = Data.num("view", "camera_zones.blend_in_s")
	var blend_out: float = Data.num("view", "camera_zones.blend_out_s")
	var safe_zoom: float = Data.num("view", "camera_zones.profiles.safe_room.zoom")
	zones.zoom_for(ADAPTIVE_ZOOM)
	zones.set_zone({"profile": "safe_room", "axis": Vector3.ZERO})
	check(absf(zones.zoom_for(ADAPTIVE_ZOOM) - ADAPTIVE_ZOOM) < EPSILON, "entering, the blend starts at the zoom in use")
	zones.update(blend_in * HALF)
	var mid: float = lerpf(ADAPTIVE_ZOOM, safe_zoom, HALF)
	check(absf(zones.zoom_for(ADAPTIVE_ZOOM) - mid) < EPSILON, "half way through blend_in_s it is half way (%.3f)" % zones.zoom_for(ADAPTIVE_ZOOM))
	zones.update(blend_in)
	check(absf(zones.zoom_for(ADAPTIVE_ZOOM) - safe_zoom) < EPSILON and absf(zones.lean_mult()) < EPSILON,
		"after blend_in_s: the safe room's zoom and no aim lean")
	zones.set_zone({"profile": CameraZones.NONE, "axis": Vector3.ZERO})
	zones.update(blend_out * HALF)
	check(absf(zones.zoom_for(ADAPTIVE_ZOOM) - mid) < EPSILON, "leaving, half way through blend_out_s it is half way back")
	zones.update(blend_out)
	check(absf(zones.zoom_for(ADAPTIVE_ZOOM) - ADAPTIVE_ZOOM) < EPSILON and not zones.active(), "after blend_out_s: back to normal")

	# The corridor lead points along the long side, towards where you aim, with a flip margin.
	var lead_m: float = Data.num("view", "camera_zones.profiles.corridor.corridor_lead_m")
	zones.set_zone({"profile": "corridor", "axis": Vector3(0.0, 0.0, 1.0)})
	zones.update(blend_in)
	check(zones.lead(Vector3(0.0, 0.0, 1.0)).is_equal_approx(Vector3(0.0, 0.0, lead_m)), "aiming along the corridor leads %.0f m that way" % lead_m)
	check(zones.lead(Vector3(0.0, 0.0, -FLIP_SMALL_M)).z > 0.0, "a small turn the other way doesn't flip it")
	check(zones.lead(Vector3(0.0, 0.0, -FLIP_BIG_M)).is_equal_approx(Vector3(0.0, 0.0, -lead_m)), "a real turn flips it")

	# The adaptive camera takes the zone's framing.
	_target.global_position = SAFE_SPOT
	_camera.set_mode(TopDownCamera.Mode.ADAPTIVE)
	_camera.set_look_override(Vector2(1.0, 0.0))
	await wait_physics_frames(SETTLE_FRAMES)
	var pitch_deg: float = rad_to_deg(_camera.global_basis.z.angle_to(Vector3(0.0, 0.0, 1.0)))
	var safe_pitch: float = Data.num("view", "camera_zones.profiles.safe_room.pitch_deg")
	check(_camera.zones.profile == "safe_room" and absf(_camera.zoom - safe_zoom * _camera.pulse_zoom) < EPSILON,
		"in the safe room the camera uses its zoom (%.3f)" % _camera.zoom)
	check(absf(pitch_deg - safe_pitch) < PITCH_EPSILON_DEG, "and its pitch (%.1f degrees)" % pitch_deg)
	check(_camera.total_lean().length() < EPSILON, "and no aim lean, though the stick is pushed")

	_target.global_position = OPEN_SPOT
	await wait_physics_frames(SETTLE_FRAMES)
	var base_pitch: float = Data.num("view", "camera_adaptive_pitch_deg")
	pitch_deg = rad_to_deg(_camera.global_basis.z.angle_to(Vector3(0.0, 0.0, 1.0)))
	check(_camera.zones.profile == CameraZones.NONE and absf(pitch_deg - base_pitch) < PITCH_EPSILON_DEG
		and _camera.total_lean().length() > 1.0, "out in the open: the normal pitch and aim lean again")

	_target.global_position = BOSS_SPOT
	await wait_physics_frames(SETTLE_FRAMES)
	var boss_zoom: float = Data.num("view", "camera_zones.profiles.boss_arena.zoom")
	check(absf(_camera.zoom - boss_zoom * _camera.pulse_zoom) < EPSILON, "in the boss's room: the boss arena zoom (%.3f)" % _camera.zoom)

	_camera.set_mode(TopDownCamera.Mode.FIXED)
	_target.global_position = SAFE_SPOT
	await wait_physics_frames(SETTLE_FRAMES)
	check(absf(_camera.zoom - _camera.pulse_zoom) < EPSILON, "the fixed camera ignores zones")
	_camera.set_look_override(Vector2.ZERO, false)
	_camera.set_mode(TopDownCamera.Mode.ADAPTIVE)

	zones.enabled = false
	check(zones.pick(tree, SAFE_SPOT)["profile"] == CameraZones.NONE, "camera_zones_enabled off: no zones")


func _add_room(room_name: String, at: Vector3, cells: Vector2i, kind: String) -> void:
	var room := RoomModule.new()
	room.name = room_name
	room.size_cells = cells
	room.room_kind = kind
	room.position = at
	add_child(room)


func _add_boss(boss_name: String, at: Vector3, dead: bool) -> void:
	var boss := FakeBoss.new()
	boss.name = boss_name
	boss.dead = dead
	boss.position = at
	boss.add_to_group(&"boss")
	add_child(boss)
