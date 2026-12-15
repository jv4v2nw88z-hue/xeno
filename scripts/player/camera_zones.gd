class_name CameraZones
extends RefCounted
## Camera zones for TopDownCamera's adaptive mode (data/view.json camera_zones;
## docs/references/defender-fab.md). pick() finds the zone the target stands in: a CameraZone node
## first, then a room (RoomModule) holding a live boss (boss_profile), then a room whose room_kind
## is in room_kinds. update() blends from whatever the camera was doing to the new zone's profile
## over blend_in_s (or back to normal over blend_out_s) with a smoothstep. The camera reads the
## blended values: zoom_for(), lean_mult(), pitch_for(), lead().
## Plain maths on data, no nodes of its own, so a test can drive it directly.

const DATA_FILE: String = "view"
const RUN_FILE: String = "run"
const NONE: String = ""
const BOSS_GROUP: StringName = &"boss"
## Profile keys. A key left out of a profile means "the normal adaptive value".
const KEY_ZOOM: String = "zoom"
const KEY_LEAN: String = "aim_lean_mult"
const KEY_PITCH: String = "pitch_deg"
const KEY_LEAD: String = "corridor_lead_m"
const KEY_BLEND_IN: String = "blend_in_s"
const KEY_BLEND_OUT: String = "blend_out_s"

var enabled: bool
## The zone the camera is blending to (NONE: back to normal) and the long axis of its box.
var profile: String = NONE
var axis: Vector3 = Vector3.ZERO
## 0..1 through the current blend.
var progress: float = 1.0

var _profiles: Dictionary = {}
var _room_kinds: Dictionary = {}
var _boss_profile: String
var _blend_in: float
var _blend_out: float
var _lead_flip: float
var _floor_height: float
var _duration: float = 0.0
## Values at the start of the current blend.
var _from_zoom: float = 1.0
var _from_lean: float = 1.0
var _from_pitch: float = 0.0
var _from_lead: Vector3 = Vector3.ZERO
var _from_pitch_set: bool = false
## Which way along the axis the corridor lead points (+1 / -1).
var _lead_sign: float = 1.0
## Last blended values handed to the camera (the next blend starts from them).
var _zoom_now: float = 1.0
var _lean_now: float = 1.0
var _pitch_now: float = 0.0
var _lead_now: Vector3 = Vector3.ZERO


func _init() -> void:
	enabled = Data.flag(DATA_FILE, "camera_zones_enabled")
	_profiles = Data.section(DATA_FILE, "camera_zones.profiles")
	_room_kinds = Data.section(DATA_FILE, "camera_zones.room_kinds")
	_boss_profile = Data.text(DATA_FILE, "camera_zones.boss_profile")
	_blend_in = Data.num(DATA_FILE, "camera_zones.blend_in_s")
	_blend_out = Data.num(DATA_FILE, "camera_zones.blend_out_s")
	_lead_flip = Data.num(DATA_FILE, "camera_zones.lead_flip_m")
	_floor_height = Data.num(RUN_FILE, "floor_transition.floor_height_m")


## The zone at `point`: {"profile": name or NONE, "axis": long side on the ground (ZERO if none)}.
func pick(tree: SceneTree, point: Vector3) -> Dictionary:
	if not enabled or tree == null:
		return {"profile": NONE, "axis": Vector3.ZERO}
	for node: Node in tree.get_nodes_in_group(CameraZone.GROUP):
		var zone := node as CameraZone
		if zone != null and not zone.is_queued_for_deletion() and _profiles.has(zone.profile) and zone.contains(point):
			return {"profile": zone.profile, "axis": zone.long_axis()}
	for node: Node in tree.get_nodes_in_group(RoomModule.ROOM_GROUP):
		var room := node as RoomModule
		if room == null or room.is_queued_for_deletion() or not RoomTracker.box_contains(room, point, _floor_height):
			continue
		var found: String = NONE
		if _profiles.has(_boss_profile) and _room_has_live_boss(tree, room):
			found = _boss_profile
		elif _room_kinds.has(room.room_kind) and _profiles.has(String(_room_kinds[room.room_kind])):
			found = String(_room_kinds[room.room_kind])
		return {"profile": found, "axis": room_axis(room)}
	return {"profile": NONE, "axis": Vector3.ZERO}


## A room's long side on the ground, as a unit world direction.
static func room_axis(room: RoomModule) -> Vector3:
	var a: Vector3 = room.global_basis.x if room.size_cells.x >= room.size_cells.y else room.global_basis.z
	a.y = 0.0
	return a.normalized()


func _room_has_live_boss(tree: SceneTree, room: RoomModule) -> bool:
	for node: Node in tree.get_nodes_in_group(BOSS_GROUP):
		var boss := node as Node3D
		if boss == null or not is_instance_valid(boss) or bool(boss.get("dead")):
			continue
		if RoomTracker.box_contains(room, boss.global_position, _floor_height):
			return true
	return false


## Moves to zone `zone` (from pick()). A new zone starts a blend from the values in use now.
func set_zone(zone: Dictionary) -> void:
	var next: String = String(zone.get("profile", NONE))
	if next != profile:
		_from_zoom = _zoom_now
		_from_lean = _lean_now
		_from_pitch = _pitch_now
		_from_pitch_set = true
		_from_lead = _lead_now
		var blend_from: String = profile
		profile = next
		progress = 0.0
		if profile != NONE:
			_duration = _value(profile, KEY_BLEND_IN, _blend_in)
		else:
			_duration = _value(blend_from, KEY_BLEND_OUT, _blend_out)
		if _duration <= 0.0:
			progress = 1.0
	axis = zone.get("axis", Vector3.ZERO)


## Advances the blend by `delta` seconds.
func update(delta: float) -> void:
	if progress < 1.0:
		progress = minf(progress + delta / _duration, 1.0) if _duration > 0.0 else 1.0


## Smoothstep weight of the current blend (0 = start values, 1 = the zone's).
func weight() -> float:
	return smoothstep(0.0, 1.0, progress)


func active() -> bool:
	return profile != NONE or progress < 1.0


## The zoom to use, given the adaptive camera's own zoom now.
func zoom_for(adaptive_zoom: float) -> float:
	var goal: float = _value(profile, KEY_ZOOM, adaptive_zoom)
	_zoom_now = lerpf(_from_zoom if progress < 1.0 else goal, goal, weight())
	return _zoom_now


## Multiplier on the aim lean (1 = normal).
func lean_mult() -> float:
	var goal: float = _value(profile, KEY_LEAN, 1.0)
	_lean_now = lerpf(_from_lean if progress < 1.0 else goal, goal, weight())
	return _lean_now


## The pitch to use, given the camera's normal pitch in degrees.
func pitch_for(base_deg: float) -> float:
	var goal: float = _value(profile, KEY_PITCH, base_deg)
	var start: float = _from_pitch if _from_pitch_set and progress < 1.0 else goal
	_pitch_now = lerpf(start, goal, weight())
	return _pitch_now


## The corridor lead on the ground. `toward` is where the player aims or walks (the other leans):
## the lead points along the zone's long side on that side, and only flips once `toward` is
## lead_flip_m the other way, so it does not jitter as you turn.
func lead(toward: Vector3) -> Vector3:
	var length: float = _value(profile, KEY_LEAD, 0.0)
	var goal := Vector3.ZERO
	if length > 0.0 and axis != Vector3.ZERO:
		var along: float = toward.dot(axis)
		if along * _lead_sign < -_lead_flip:
			_lead_sign = -_lead_sign
		goal = axis * _lead_sign * length
	_lead_now = _from_lead.lerp(goal, weight()) if progress < 1.0 else goal
	return _lead_now


## Profile `name`'s value for `key`, or `fallback` when there is no such zone or key.
func _value(zone_name: String, key: String, fallback: float) -> float:
	if zone_name == NONE or not _profiles.has(zone_name):
		return fallback
	var p: Variant = _profiles[zone_name]
	if not p is Dictionary:
		return fallback
	var v: Variant = (p as Dictionary).get(key)
	if v is float or v is int:
		return float(v)
	return fallback
