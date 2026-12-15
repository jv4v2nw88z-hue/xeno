# Generates scenes/levels/pump_halls_01.tscn: Act 1 (Pump halls), floor 1, hand-arranged from the
# rooms in tools/gen_rooms.py. Run tools/gen_kit.py and tools/gen_rooms.py first.
# Usage (from the project root): python -B tools/gen_pump_halls_01.py
# The checks and the scene writing are shared with floors 2 and 3 (tools/gen_floor_common.py).
#
# Route: Intake (start) -> north corridor -> Junction; west to Pump hall west (loot), east to
# Storage (battery), north through a corridor to the Generator hall (objective: restore power),
# east to the Valve room, north up a corridor to the locked exit, the safe room behind it and the
# stairs down to floor 2 beyond (the stairs head towards screen up on every floor). Locker, west of
# the Intake, holds ammo. The first floor of the act has no arrival stairs: the run begins in the
# Intake.
import sys

from gen_floor_common import build_floor

# (node name, room kind, centre (x, z) in m, yaw in degrees). Screen up is -Z.
LAYOUT = [
    ("Intake", "medium", (0, 0), 0),
    ("CorridorNorth", "corridor", (0, -12), 0),
    ("Junction", "junction", (0, -22), 0),
    ("PumpHallWest", "large", (-14, -22), 0),
    ("Storage", "small", (8, -22), 180),
    ("CorridorGenerator", "corridor", (0, -32), 0),
    ("GeneratorHall", "large", (0, -46), 0),
    ("ValveRoom", "medium", (16, -46), 0),
    ("CorridorExit", "corridor", (16, -58), 0),
    ("SafeRoom", "safe", (16, -68), 0),
    ("StairsDown", "stairs_down", (16, -76), 0),
    ("Locker", "small", (-10, 0), 0),
]
START_ROOM = "Intake"
PLAYER_SPAWN = ("Intake", (0, 3))
# The objective machine stands on the room's objective spot; the interact point is in front of
# its control panel (generator-local position).
OBJECTIVE = dict(kind="interact", room="GeneratorHall", spot=(0, -3, 0), piece="generator", interact=(-0.4, 0, -1.6),
                 objective_id="restore_power")
# The locked exit fills the doorway between these two sockets; the safe room is behind it, and the
# exit zone on the landing of the stairs down beyond that.
LOCKED_EXIT = ("CorridorExit", "SocketN")
EXIT_ZONE_ROOM = "SafeRoom"
# (room, pickup spawn marker, pickup id from data/pickups.json).
PICKUPS = [
    ("PumpHallWest", "Pickup1", "ammo"),
    ("PumpHallWest", "Pickup3", "medkit"),
    ("PumpHallWest", "Pickup4", "overcharge"),
    ("Storage", "Pickup1", "battery"),
    ("Storage", "Pickup2", "ammo"),
    ("GeneratorHall", "Pickup1", "ammo"),
    ("ValveRoom", "Pickup1", "medkit"),
    ("ValveRoom", "Pickup2", "ammo"),
    ("Locker", "Pickup1", "ammo"),
    ("Locker", "Pickup2", "medkit"),
]


def main():
    build_floor(dict(
        out="scenes/levels/pump_halls_01.tscn", floor_id="pump_halls_01", root="PumpHalls01",
        layout=LAYOUT, start_room=START_ROOM, player_spawn=PLAYER_SPAWN, objective=OBJECTIVE,
        locked_exit=LOCKED_EXIT, exit_zone_room=EXIT_ZONE_ROOM, pickups=PICKUPS,
        rooms=(8, 12), loops=(0, 0)))


if __name__ == "__main__":
    sys.exit(main())
