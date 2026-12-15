# Generates scenes/levels/pump_halls_02.tscn: Act 1 (Pump halls), floor 2, hand-arranged from the
# rooms in tools/gen_rooms.py. Run tools/gen_kit.py and tools/gen_rooms.py first.
# Usage (from the project root): python -B tools/gen_pump_halls_02.py
# Checks and scene writing: tools/gen_floor_common.py.
#
# Objective: find a keycard. Route: Dock (start) -> north corridor -> Junction; west through the
# Pump hall to the Archive at its far corner (the keycard); back east through the Workshop and
# north up a corridor to the locked exit, the safe room and the stairs down. The player arrives
# down the stairs south of the Dock. One loop: Dock -> Valve -> east
# corridor -> Workshop, so the way back need not retrace the way in. Side rooms: Locker (west of
# the Dock), Storage (east of the Workshop, a Listener). A Mimic waits among the Workshop crates.
import sys

from gen_floor_common import build_floor

# (node name, room kind, centre (x, z) in m, yaw in degrees). Screen up is -Z.
LAYOUT = [
    ("Dock", "medium", (0, 0), 0),
    ("Locker", "small", (-10, 0), 0),
    ("CorridorNorth", "corridor", (0, -12), 0),
    ("Junction", "junction", (0, -22), 0),
    ("PumpHall", "large", (-14, -22), 0),
    ("Archive", "small", (-18, -34), 180),
    ("Workshop", "medium", (10, -22), 0),
    ("Storage", "small", (20, -22), 180),
    ("Valve", "junction", (10, 0), 0),
    ("CorridorEast", "corridor", (10, -10), 0),
    ("CorridorExit", "corridor", (10, -34), 0),
    ("SafeRoom", "safe", (10, -44), 0),
    ("StairsDown", "stairs_down", (10, -52), 0),
    ("StairsUp", "stairs_up", (0, 10), 0),
]
START_ROOM = "Dock"
# At the foot of the arrival stairs, just inside the Dock's south door.
PLAYER_SPAWN = ("StairsUp", (0, -1))  # on the landing at the foot of the arrival stairs (docs/contracts.md), clear of the first step
# The card reader stands on a pickup spawn of the Archive, the room furthest from the exit.
OBJECTIVE = dict(kind="keycard", room="Archive", marker="Pickup1", objective_id="find_keycard")
LOCKED_EXIT = ("CorridorExit", "SocketN")
EXIT_ZONE_ROOM = "SafeRoom"
# (room, pickup spawn marker, pickup id from data/pickups.json).
PICKUPS = [
    ("Locker", "Pickup1", "ammo"),
    ("Locker", "Pickup2", "medkit"),
    ("PumpHall", "Pickup1", "ammo"),
    ("PumpHall", "Pickup2", "battery"),
    ("PumpHall", "Pickup4", "decoy"),
    ("Archive", "Pickup2", "ammo"),
    ("Workshop", "Pickup1", "medkit"),
    ("Workshop", "Pickup2", "ammo"),
    ("Storage", "Pickup1", "battery"),
    ("Storage", "Pickup2", "floodlight"),
    ("Valve", "Pickup1", "ammo"),
]
# (room, enemy, room-local (x, z)): a Mimic beside the Workshop's crate stack, a Listener in the
# quiet Storage room.
ENEMIES = [
    ("Workshop", "mimic", (3.4, -4.5)),
    ("Storage", "listener", (1.5, 1.5)),
]


def main():
    build_floor(dict(
        out="scenes/levels/pump_halls_02.tscn", floor_id="pump_halls_02", root="PumpHalls02",
        layout=LAYOUT, start_room=START_ROOM, player_spawn=PLAYER_SPAWN, objective=OBJECTIVE,
        locked_exit=LOCKED_EXIT, exit_zone_room=EXIT_ZONE_ROOM, pickups=PICKUPS, enemies=ENEMIES,
        rooms=(11, 14), loops=(1, 2)))


if __name__ == "__main__":
    sys.exit(main())
