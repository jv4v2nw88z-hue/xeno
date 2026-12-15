# Generates scenes/levels/pump_halls_03.tscn: Act 1 (Pump halls), floor 3, the last and biggest
# floor of the act, hand-arranged from the rooms in tools/gen_rooms.py. Run tools/gen_kit.py and
# tools/gen_rooms.py first.
# Usage (from the project root): python -B tools/gen_pump_halls_03.py
# Checks and scene writing: tools/gen_floor_common.py.
#
# Objective: extract a log from the terminal in the Archive hall. Route: Intake (start) -> the
# Junction by any of three ways (straight north, or round the west through the Locker and Pump
# room, or round the east through the Valve and Workshop) -> north corridor -> Archive hall
# (terminal; Records east and Storage west, each with a Listener) -> either of two corridors north
# -> the Cistern -> corridor to the locked exit, the safe room and the stairs down (to the act's
# end). The player arrives down the stairs south of the Intake. Three loops in all.
# Mimics: in the Junction, the Archive hall and the Cistern, each beside crates.
import sys

from gen_floor_common import build_floor

# (node name, room kind, centre (x, z) in m, yaw in degrees). Screen up is -Z.
LAYOUT = [
    ("Intake", "medium", (0, 0), 0),
    ("Locker", "small", (-10, 0), 0),
    ("CorridorWest", "corridor", (-10, -10), 0),
    ("PumpRoom", "medium", (-10, -22), 0),
    ("CorridorNorth", "corridor", (0, -12), 0),
    ("Junction", "junction", (0, -22), 0),
    ("Valve", "junction", (10, 0), 0),
    ("CorridorEast", "corridor", (10, -10), 0),
    ("Workshop", "medium", (10, -22), 0),
    ("CorridorArchive", "corridor", (0, -32), 0),
    ("ArchiveHall", "large", (0, -46), 0),
    ("Records", "medium", (16, -46), 0),
    ("Storage", "small", (-14, -46), 0),
    ("CorridorNW", "corridor", (-4, -60), 0),
    ("CorridorNE", "corridor", (4, -60), 0),
    ("Cistern", "large", (0, -74), 180),
    ("CorridorExit", "corridor", (0, -88), 0),
    ("SafeRoom", "safe", (0, -98), 0),
    ("StairsDown", "stairs_down", (0, -106), 0),
    ("StairsUp", "stairs_up", (0, 10), 0),
]
START_ROOM = "Intake"
# At the foot of the arrival stairs, just inside the Intake's south door.
PLAYER_SPAWN = ("StairsUp", (0, -1))  # on the landing at the foot of the arrival stairs (docs/contracts.md), clear of the first step
# The terminal stands on the Archive hall's objective spot; the interact point is in front of its
# screen (terminal-local position).
OBJECTIVE = dict(kind="interact", room="ArchiveHall", spot=(0, -3, 0), piece="terminal", interact=(0, 0, -1.2),
                 objective_id="extract_log")
LOCKED_EXIT = ("CorridorExit", "SocketN")
EXIT_ZONE_ROOM = "SafeRoom"
# (room, pickup spawn marker, pickup id from data/pickups.json).
PICKUPS = [
    ("Locker", "Pickup1", "ammo"),
    ("Locker", "Pickup2", "medkit"),
    ("PumpRoom", "Pickup1", "ammo"),
    ("PumpRoom", "Pickup2", "battery"),
    ("PumpRoom", "Pickup3", "decoy"),
    ("Valve", "Pickup1", "ammo"),
    ("Workshop", "Pickup1", "medkit"),
    ("Workshop", "Pickup2", "ammo"),
    ("ArchiveHall", "Pickup1", "ammo"),
    ("ArchiveHall", "Pickup2", "battery"),
    ("Records", "Pickup1", "overcharge"),
    ("Records", "Pickup2", "medkit"),
    ("Records", "Pickup3", "ammo"),
    ("Storage", "Pickup1", "battery"),
    ("Storage", "Pickup2", "ammo"),
    ("CorridorNW", "Pickup1", "ammo"),
    ("Cistern", "Pickup1", "emp"),
    ("Cistern", "Pickup3", "medkit"),
    ("Cistern", "Pickup4", "ammo"),
]
# (room, enemy, room-local (x, z)): Mimics beside crate stacks, Listeners in the quiet side rooms
# off the Archive hall, where the terminal's noise and the player's pulses carry.
ENEMIES = [
    ("Junction", "mimic", (1.9, 3.0)),
    ("ArchiveHall", "mimic", (7.4, -5.3)),
    ("Cistern", "mimic", (7.4, -5.3)),
    ("Records", "listener", (-4.0, -2.0)),
    ("Storage", "listener", (1.5, 1.5)),
]


def main():
    build_floor(dict(
        out="scenes/levels/pump_halls_03.tscn", floor_id="pump_halls_03", root="PumpHalls03",
        layout=LAYOUT, start_room=START_ROOM, player_spawn=PLAYER_SPAWN, objective=OBJECTIVE,
        locked_exit=LOCKED_EXIT, exit_zone_room=EXIT_ZONE_ROOM, pickups=PICKUPS, enemies=ENEMIES,
        rooms=(15, 20), loops=(3, 4)))


if __name__ == "__main__":
    sys.exit(main())
