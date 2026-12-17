class_name BossArena
extends Node3D
## A boss's room that locks the player in (Brian, 2026-12-17: the foreman must not activate until
## you are in the room he spawns in; then you are locked inside until you defeat him).
## - While the player is outside the room, the boss is held asleep (Boss.held_asleep): distance,
##   shots, pulses and the focus beam don't wake it, and nothing hurts it, so it can't be fought or
##   cheesed through a doorway. Scans still paint it.
## - Once the player stands data/levels.json boss_arena.enter_margin_m inside the room's box (well
##   clear of the doorways, so a door never rises into them), the arena seals: an ArenaDoor rises in
##   every open doorway of the room over close_s, with a slam sound and a camera shake, and the boss
##   wakes wake_delay_s later. The room's sockets sealed by the floor layout (sealed_sockets) are
##   already wall and get no door.
## - When the boss is defeated the doors sink over open_s (with a grinding sound) and the way on is
##   open; BossFloor's own locked exit opens on the same death (kill_boss).
## A floor places one under its Objectives node (outside the NavigationRegion3D, so the doors never
## enter the navigation bake) with `room` and `boss` set. Pump halls boss (Act 1) has one
## (tools/gen_pump_halls_boss.py).

signal sealed
signal unsealed

const DATA_FILE: String = "levels"
const KEY: String = "boss_arena."
const DOOR_SCENE: PackedScene = preload("res://scenes/levels/objectives/arena_door.tscn")
const SOUND_PATH: String = "res://assets/audio/sfx/%s.wav"
const SFX_BUS: StringName = &"SFX"

## The RoomModule the boss spawns in.
@export var room: NodePath
## The Boss held asleep until the player is inside.
@export var boss: NodePath

## The room's open doorways get one each.
var doors: Array[ArenaDoor] = []
## True from the moment the player is inside until the boss dies.
var is_sealed: bool = false
## True once the boss is dead and the doors are sinking (or down).
var is_released: bool = false

var _room: RoomModule
var _boss: Boss
var _margin_m: float = 0.0
var _height_m: float = 0.0
var _wake_left: float = -1.0
var _slam: AudioStreamPlayer
var _open: AudioStreamPlayer


func _ready() -> void:
	_room = get_node_or_null(room) as RoomModule
	_boss = get_node_or_null(boss) as Boss
	if _room == null or _boss == null:
		push_error("BossArena %s: set room (a RoomModule) and boss (a Boss)" % name)
		set_physics_process(false)
		return
	_margin_m = Data.num(DATA_FILE, KEY + "enter_margin_m")
	_height_m = Data.num("run", "floor_transition.floor_height_m")
	_boss.held_asleep = true
	_boss.defeated.connect(_on_boss_defeated)
	_slam = _sound("SlamSound", "slam_sound", "slam_volume_db")
	_open = _sound("OpenSound", "open_sound", "open_volume_db")
	if not _room.is_node_ready():
		await _room.ready
	_build_doors()


## Whether world point `point` stands at least `margin_m` inside `room`'s box (and on its floor).
static func is_inside(room_module: RoomModule, point: Vector3, margin_m: float, height_m: float) -> bool:
	var local: Vector3 = room_module.to_local(point)
	var half: Vector2 = Vector2(room_module.size_cells) * RoomModule.CELL_M * 0.5 - Vector2(margin_m, margin_m)
	return absf(local.x) <= half.x and absf(local.z) <= half.y \
		and local.y >= -RoomTracker.FLOOR_SLACK_M and local.y < height_m - RoomTracker.FLOOR_SLACK_M


func get_room() -> RoomModule:
	return _room


func get_boss() -> Boss:
	return _boss


## Shuts the arena (once): the doors rise, and the boss wakes after wake_delay_s.
func seal() -> void:
	if is_sealed or is_released:
		return
	is_sealed = true
	for door: ArenaDoor in doors:
		door.close(Data.num(DATA_FILE, KEY + "close_s"))
	_slam.play()
	Events.camera_shake_requested.emit(Data.num(DATA_FILE, KEY + "shake_strength"), Data.num(DATA_FILE, KEY + "shake_s"))
	_wake_left = Data.num(DATA_FILE, KEY + "wake_delay_s")
	sealed.emit()


func _physics_process(delta: float) -> void:
	if _wake_left >= 0.0:
		_wake_left -= delta
		if _wake_left < 0.0 and is_instance_valid(_boss) and not _boss.dead:
			_boss.held_asleep = false
			_boss.wake()
	if is_sealed or is_released:
		return
	var player := get_tree().get_first_node_in_group(Player.GROUP) as Player
	if player != null and not player.dead and is_inside(_room, player.global_position, _margin_m, _height_m):
		seal()


func _build_doors() -> void:
	for socket: Marker3D in _room.get_open_sockets():
		var door := DOOR_SCENE.instantiate() as ArenaDoor
		door.name = "Door%s" % socket.name
		door.sink_m = Data.num(DATA_FILE, KEY + "door_sink_m")
		door.transform = global_transform.affine_inverse() * socket.global_transform
		add_child(door)
		doors.append(door)
	if doors.is_empty():
		push_error("BossArena %s: room %s has no open doorway" % [name, _room.name])


func _on_boss_defeated(_dead_boss: Boss) -> void:
	if is_released:
		return
	is_released = true
	is_sealed = false
	_wake_left = -1.0
	for door: ArenaDoor in doors:
		door.open(Data.num(DATA_FILE, KEY + "open_s"))
	_open.play()
	unsealed.emit()


func _sound(node_name: String, sound_key: String, volume_key: String) -> AudioStreamPlayer:
	var audio := AudioStreamPlayer.new()
	audio.name = node_name
	audio.stream = load(SOUND_PATH % Data.text(DATA_FILE, KEY + sound_key)) as AudioStream
	audio.volume_db = Data.num(DATA_FILE, KEY + volume_key)
	audio.bus = SFX_BUS
	add_child(audio)
	return audio
