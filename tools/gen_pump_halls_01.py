# Generates scenes/levels/pump_halls_01.tscn: Act 1 (Pump halls), floor 1, hand-arranged from the
# rooms in tools/gen_rooms.py. Run tools/gen_kit.py and tools/gen_rooms.py first.
# Usage (from the project root): python -B tools/gen_pump_halls_01.py
#
# The layout is checked before anything is written, the way a room-stitching generator would
# check its own output: rooms on the 2 m grid and not overlapping, every socket either meeting
# another room's socket face to face (a doorway) or sealed, every room reachable from the start.
#
# Route: Intake (start) -> north corridor -> Junction; west to Pump hall west (loot), east to
# Storage (battery), north through a corridor to the Generator hall (objective: restore power),
# east to the Valve room, south down a corridor to the locked exit and the safe room behind it.
# Locker, west of the Intake, holds ammo.
import math
import os
import sys

from gen_common import GRID_MATERIAL, Scene, compose, f, v2, v3, xform, yaw_xform
from gen_kit import CELL_M, objective_path, piece_path
from gen_rooms import NAV_MESH_PROPS, NAV_REGION, ROOMS, SIDE_YAW, room_path, side_point

OUT = "scenes/levels/pump_halls_01.tscn"
FLOOR_ID = "pump_halls_01"
LEVEL_SCRIPT = "res://scripts/levels/floor_level.gd"
ENVIRONMENT = "res://assets/environments/sensor_dark.tres"
PICKUP_SCENE = "res://scenes/pickups/%s.tscn"
ROOMS_PATH = NAV_REGION + "/Rooms"
GRID_MARGIN_M = 10.0
# The grid sits a hair above the floor tiles so the F1 reveal (grey tiles) never z-fights with it.
GRID_LIFT_M = 0.01
EPS = 1e-3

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
    ("CorridorExit", "corridor", (16, -34), 0),
    ("SafeRoom", "safe", (16, -24), 180),
    ("Locker", "small", (-10, 0), 0),
]
START_ROOM = "Intake"
PLAYER_SPAWN = ("Intake", (0, 3))
# The objective machine stands on the room's objective spot; the interact point is in front of
# its control panel (generator-local position).
OBJECTIVE = dict(room="GeneratorHall", spot=(0, -3, 0), piece="generator", interact=(-0.4, 0, -1.6),
                 objective_id="restore_power")
# The locked exit fills the doorway between these two sockets; the exit zone is the safe room.
LOCKED_EXIT = ("CorridorExit", "SocketS")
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


def room_rect(kind, center, yaw):
    w, d = (c * CELL_M for c in ROOMS[kind]["size"])
    if yaw % 180:
        w, d = d, w
    return (center[0] - w / 2, center[1] - d / 2, center[0] + w / 2, center[1] + d / 2)


def world_sockets(name, kind, center, yaw):
    size_m = tuple(c * CELL_M for c in ROOMS[kind]["size"])
    out = {}
    for sname, (side, offset) in ROOMS[kind]["sockets"].items():
        pos = compose((center[0], 0, center[1]), yaw, side_point(size_m, side, offset))
        out[(name, sname)] = (pos, (SIDE_YAW[side] + yaw) % 360)
    return out


def check_layout():
    rects = {}
    for name, kind, center, yaw in LAYOUT:
        assert yaw % 90 == 0, name
        assert all(abs(c / CELL_M - round(c / CELL_M)) < EPS for c in center), "%s is off the grid" % name
        rects[name] = room_rect(kind, center, yaw)
    names = list(rects)
    for i, a in enumerate(names):
        for b in names[i + 1:]:
            ra, rb = rects[a], rects[b]
            overlap = min(ra[2], rb[2]) - max(ra[0], rb[0]) > EPS and min(ra[3], rb[3]) - max(ra[1], rb[1]) > EPS
            assert not overlap, "rooms %s and %s overlap" % (a, b)
    sockets = {}
    for name, kind, center, yaw in LAYOUT:
        sockets.update(world_sockets(name, kind, center, yaw))
    links, sealed = [], {name: [] for name in names}
    for key, (pos, facing) in sockets.items():
        partner = [k for k, (p, fa) in sockets.items()
                   if k[0] != key[0] and math.dist(p, pos) < EPS and (fa - facing) % 360 == 180]
        if partner:
            if key < partner[0]:
                links.append((key, partner[0]))
        else:
            sealed[key[0]].append(key[1])
    # Every room reachable from the start through linked doorways.
    reached, frontier = {START_ROOM}, [START_ROOM]
    while frontier:
        room = frontier.pop()
        for a, b in links:
            for x, y in ((a, b), (b, a)):
                if x[0] == room and y[0] not in reached:
                    reached.add(y[0])
                    frontier.append(y[0])
    assert reached == set(names), "unreachable rooms: %s" % sorted(set(names) - reached)
    assert any(LOCKED_EXIT in link for link in links), "the locked exit is not on a doorway"
    assert len(LAYOUT) in range(8, 13), "floor 1 has 8 to 12 rooms"
    return rects, sockets, links, sealed


def main():
    rects, sockets, links, sealed = check_layout()
    s = Scene()
    s.node("PumpHalls01", "Node3D", props=[
        ("script", s.ext("Script", LEVEL_SCRIPT)),
        ("floor_id", '"%s"' % FLOOR_ID),
    ])
    s.node("WorldEnvironment", "WorldEnvironment", ".", [("environment", s.ext("Environment", ENVIRONMENT))])

    xs = [r[0] for r in rects.values()] + [r[2] for r in rects.values()]
    zs = [r[1] for r in rects.values()] + [r[3] for r in rects.values()]
    grid_center = ((min(xs) + max(xs)) / 2, GRID_LIFT_M, (min(zs) + max(zs)) / 2)
    grid_size = (max(xs) - min(xs) + 2 * GRID_MARGIN_M, max(zs) - min(zs) + 2 * GRID_MARGIN_M)
    grid_mesh = s.sub("PlaneMesh", [("material", s.ext("ShaderMaterial", GRID_MATERIAL)), ("size", v2(grid_size))])
    s.node("Grid", "MeshInstance3D", ".", [("transform", xform(grid_center)), ("cast_shadow", "0"), ("mesh", grid_mesh)])

    s.node(NAV_REGION, "NavigationRegion3D", ".", [("navigation_mesh", s.sub("NavigationMesh", NAV_MESH_PROPS))])
    s.node("Rooms", "Node3D", NAV_REGION)
    centers = {}
    for name, kind, center, yaw in LAYOUT:
        centers[name] = (center, yaw)
        props = [("transform", yaw_xform((center[0], 0, center[1]), yaw))]
        if sealed[name]:
            props.append(("sealed_sockets", "PackedStringArray(%s)" % ", ".join('"%s"' % n for n in sorted(sealed[name]))))
        s.node(name, parent=ROOMS_PATH, instance=s.ext("PackedScene", room_path(kind)), props=props)

    # The objective machine is level geometry (navigation goes round it); the interact point and
    # the locked exit are not baked (see FloorLevel and LockedExit).
    o = OBJECTIVE
    room_center, room_yaw = centers[o["room"]]
    spot = compose((room_center[0], 0, room_center[1]), room_yaw, (o["spot"][0], 0, o["spot"][1]))
    spot_yaw = room_yaw + o["spot"][2]
    s.node("Machines", "Node3D", NAV_REGION)
    s.node("Generator", parent=NAV_REGION + "/Machines", instance=s.ext("PackedScene", piece_path(o["piece"])),
           props=[("transform", yaw_xform(spot, spot_yaw))])

    s.node("Objectives", "Node3D", ".")
    s.node("RestorePower", parent="Objectives", instance=s.ext("PackedScene", objective_path("interact_point")),
           props=[("transform", yaw_xform(compose(spot, spot_yaw, o["interact"]), spot_yaw)),
                  ("objective_id", '"%s"' % o["objective_id"])])
    exit_pos, exit_yaw = sockets[LOCKED_EXIT]
    s.node("LockedExit", parent="Objectives", instance=s.ext("PackedScene", objective_path("locked_exit")),
           props=[("transform", yaw_xform(exit_pos, exit_yaw)), ("required_objective", '"%s"' % o["objective_id"])])
    zone_center, _ = centers[EXIT_ZONE_ROOM]
    s.node("ExitZone", parent="Objectives", instance=s.ext("PackedScene", objective_path("exit_zone")),
           props=[("transform", xform((zone_center[0], 0, zone_center[1])))])

    # Pickups go straight under their room's pickup spawn markers.
    used = set()
    for room, marker, pickup_id in PICKUPS:
        assert (room, marker) not in used, "two pickups on %s/%s" % (room, marker)
        used.add((room, marker))
        kind = dict((n, k) for n, k, _, _ in LAYOUT)[room]
        assert int(marker.replace("Pickup", "")) <= len(ROOMS[kind]["pickup"]), "%s has no %s" % (room, marker)
        name = "".join(w.capitalize() for w in pickup_id.split("_"))
        s.node(name, parent="%s/%s/PickupSpawns/%s" % (ROOMS_PATH, room, marker),
               instance=s.ext("PackedScene", PICKUP_SCENE % pickup_id))

    s.node("Spawns", "Node3D", ".")
    room_center, room_yaw = centers[PLAYER_SPAWN[0]]
    spawn = compose((room_center[0], 0, room_center[1]), room_yaw, (PLAYER_SPAWN[1][0], 0, PLAYER_SPAWN[1][1]))
    s.node("PlayerSpawn", "Marker3D", "Spawns", [("transform", xform(spawn))])

    s.write(OUT)
    print("rooms", len(LAYOUT), "doorways", len(links), "sealed", sum(len(v) for v in sealed.values()),
          "pickups", len(PICKUPS))


if __name__ == "__main__":
    sys.exit(main())
