extends XenoTestScene
## Test: rooms and "once per room" abilities (docs/04-characters.md). The player's RoomTracker
## knows which RoomModule they stand in and emits Events.room_entered, first_visit true the first
## time on a floor. Walking into a new room of a kind that recharges (data/levels.json
## rooms.recharge_on_entry) makes a used ability ready again; corridors, rooms already visited and
## time alone don't. A new floor (Events.floor_entered) forgets the rooms visited. Turned rooms
## and the floor below (a descent) are judged in the room's own space.
## Play (F6): you are WARDEN-7 in a small room, a corridor and a medium room. Q (Overclock), then
## walk through the corridor into the medium room: the ability read-out says READY again.

const SETTLE_FRAMES: int = 5
const UPDATE_FRAMES: int = 3
const WAIT_S: float = 1.0
const FLOOR_BELOW_M: float = 4.0

@onready var _player: Player = $Player
@onready var _small: RoomModule = $Rooms/Small
@onready var _corridor: RoomModule = $Rooms/Corridor
@onready var _medium: RoomModule = $Rooms/Medium
@onready var _turned: RoomModule = $Rooms/TurnedCorridor

var _events: Array[Dictionary] = []


func setup() -> void:
	# The player stays where the test puts them (no falling, no input).
	_player.set_physics_process(false)
	_player.sweep.enabled = false
	Events.room_entered.connect(_on_room_entered)


func run_checks() -> void:
	await wait_physics_frames(SETTLE_FRAMES)
	var abilities: Abilities = _player.abilities
	var tracker: RoomTracker = abilities.room_tracker
	check(tracker != null, "the player's abilities bring a room tracker")
	if tracker == null:
		return
	check(_small.is_in_group(RoomModule.ROOM_GROUP), "rooms join group \"room\"")

	# Rules per kind.
	check(RoomTracker.recharges(_small) and RoomTracker.recharges(_medium), "small and medium rooms recharge")
	check(not RoomTracker.recharges(_corridor), "a corridor doesn't")

	# Boxes in the room's own space.
	check(tracker.contains(_small, _small.global_position), "a room contains its centre")
	check(not tracker.contains(_small, _small.global_position + Vector3.DOWN * FLOOR_BELOW_M), "but not the floor below it")
	check(tracker.contains(_turned, _turned.global_position + Vector3(5.0, 0.0, 0.0)), "a turned corridor runs along its own length (world X)")
	check(not tracker.contains(_turned, _turned.global_position + Vector3(0.0, 0.0, 5.0)), "and not across it")

	# The player starts in the small room.
	await _move_to(_small)
	check(tracker.current_room == _small, "the tracker puts the player in the small room")
	check(_last_event_is(_small, true), "Events.room_entered(small, first visit)")

	# Use the ability: spent until a new room.
	check(abilities.try_use(), "Overclock starts")
	abilities._end_overclock()
	check(not abilities.is_ready(), "used: not ready")
	await wait_physics_frames(ceili(WAIT_S * Engine.physics_ticks_per_second))
	check(not abilities.is_ready(), "time alone doesn't recharge it")

	# A corridor is entered but doesn't recharge.
	await _move_to(_corridor)
	check(tracker.current_room == _corridor and _last_event_is(_corridor, true), "the corridor is entered (first visit)")
	check(not abilities.is_ready() and abilities.room_recharges == 1, "but a corridor doesn't recharge (recharges %d, the start room's only)" % abilities.room_recharges)

	# A new medium room does.
	await _move_to(_medium)
	check(_last_event_is(_medium, true), "the medium room is entered (first visit)")
	check(abilities.is_ready() and abilities.room_recharges == 2, "a new room makes the ability ready again")

	# Back in the small room: already visited, no recharge.
	check(abilities.try_use(), "Overclock again")
	abilities._end_overclock()
	await _move_to(_small)
	check(_last_event_is(_small, false), "back in the small room: not a first visit")
	check(not abilities.is_ready(), "a room already visited doesn't recharge")

	# Between rooms: no room.
	_player.global_position = Vector3(15.0, 0.0, 15.0)
	await wait_physics_frames(UPDATE_FRAMES)
	check(tracker.current_room == null, "outside every room the tracker has no room")

	# A new floor forgets the visits: the same room counts again.
	Events.floor_entered.emit("test_floor")
	await _move_to(_small)
	check(_last_event_is(_small, true), "after floor_entered the small room is a first visit again")
	check(abilities.is_ready(), "and it recharges")


func _move_to(room: RoomModule) -> void:
	_player.global_position = room.global_position
	await wait_physics_frames(UPDATE_FRAMES)


func _last_event_is(room: RoomModule, first: bool) -> bool:
	return not _events.is_empty() and _events[-1]["room"] == room and _events[-1]["first"] == first


func _on_room_entered(room: Node3D, first_visit: bool) -> void:
	_events.append({"room": room, "first": first_visit})
