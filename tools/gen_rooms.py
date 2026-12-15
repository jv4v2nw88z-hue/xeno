# Generates the room scenes in scenes/levels/rooms/ from the kit (run tools/gen_kit.py first).
# Usage (from the project root): python -B tools/gen_rooms.py
# Edit the rooms here and regenerate; never hand-edit the .tscn files.
#
# Room rules (docs/agents/4-levels.md, "Room rules"; a generator relies on them):
# - Size is an even number of 2 m cells each way; the origin is the room's centre, a grid vertex.
# - The floor is kit floor tiles over every cell. Walls run on the room's edge lines, with corner
#   posts on the four corners. Stairwells are the exception: no tiles under their flight
#   (kit_stairs), and an arrival stairwell has no wall at the head of its flight (open_sides), where
#   the floor above's flight comes down.
# - Stairwells (stairs_down, stairs_up) hold Marker3D "StairsHead" and "StairsFoot" on the flight's
#   centre line: RunScene stacks two floors so the old floor's down flight foot meets the new
#   floor's arrival flight head, and walks the player down head -> foot. Both flights descend
#   towards the room's -Z, so a stairwell turned 0 degrees always goes down towards screen up.
# - A door socket is a Marker3D (group "door_socket") at the middle of a 4 m doorway on the edge,
#   local -Z pointing out of the room. Sockets sit at least one cell from a corner.
# - The 4 x 2 m strip just inside each socket stays clear of props and spawns, so any socket can
#   be a door. Spawns keep 0.6 m clear of every collider (more than the 0.5 m agent radius).
# - Enemy spawns (group "enemy_spawn"), pickup spawns (group "pickup_spawn") and the objective
#   spot (group "objective_spot", a 4 x 2 m machine) are Marker3D nodes on the floor.
# - Geometry sits under the room's NavigationRegion3D; spawns sit outside it.
import os
import sys

from gen_common import Scene, f, v2i, v3, xform, yaw_xform
from gen_kit import CELL_M, DOOR_CELLS, STAIRS_RISE_M, piece_path

ROOM_DIR = "scenes/levels/rooms"
ROOM_SCRIPT = "res://scripts/levels/room_module.gd"
NAV_REGION = "NavigationRegion3D"
# Facing of each side: the yaw that turns a kit piece's +Z (room side) inwards and a socket's -Z
# outwards.
SIDE_YAW = {"N": 0, "S": 180, "E": -90, "W": 90}
SAFE_ZONE_HEIGHT_M = 3.0
SAFE_ZONE_INSET_M = 0.4

# NavigationMesh settings shared by rooms and floors (the grey box uses the same).
NAV_MESH_PROPS = [
    ("geometry_parsed_geometry_type", "1"),  # static colliders
    ("geometry_collision_mask", "1"),        # physics layer 1, world
    ("agent_radius", "0.5"),
    ("agent_height", "2.0"),
    ("agent_max_climb", "0.25"),
]

# Each room: size in cells (x, z); sockets {name: (side, offset in m along the side from its
# middle)}; pipe runs [(side, cell centre offsets in m)]; props [(piece, (x, y, z), yaw)];
# enemy and pickup spawns [(x, z)]; objective spots [(x, z, yaw)].
ROOMS = {
    "small": dict(
        size=(4, 4),
        sockets={"SocketN": ("N", 0), "SocketE": ("E", 0)},
        pipes=[("W", (-3, -1, 1, 3))],
        props=[("crate", (-3, 0, 3), 0), ("crate", (-2, 0, 3), 0), ("crate", (-3, 1, 3), 0),
               ("barrel", (3, 0, 3), 0), ("barrel", (2.2, 0, 3.2), 0)],
        enemy=[(-1.5, 0.5)],
        pickup=[(-2.6, 1.5), (-0.4, 3.0)],
    ),
    "medium": dict(
        size=(6, 6),
        sockets={"SocketN": ("N", 0), "SocketS": ("S", 0), "SocketE": ("E", 0), "SocketW": ("W", 0)},
        pipes=[("N", (-5, -3)), ("S", (3, 5))],
        props=[("pillar", (-2, 0, -2), 0), ("pillar", (2, 0, -2), 0), ("pillar", (-2, 0, 2), 0),
               ("pillar", (2, 0, 2), 0), ("crate", (4.5, 0, -4.5), 0), ("crate", (4.5, 0, -3.4), 0),
               ("crate", (4.5, 1, -4.5), 0), ("barrel", (-4.6, 0, 4.6), 0), ("barrel", (-3.7, 0, 4.9), 0)],
        enemy=[(-3.5, 3.0), (3.0, -0.5)],
        pickup=[(4.6, 4.6), (-4.6, -4.0), (0, 0)],
    ),
    "large": dict(
        size=(10, 8),
        sockets={"SocketN1": ("N", -4), "SocketN2": ("N", 4), "SocketS": ("S", 0),
                 "SocketE": ("E", 0), "SocketW": ("W", 0)},
        pipes=[("N", (-9, -7, -1, 1, 7, 9)), ("S", (-9, -7, -5, -3, 3, 5, 7, 9))],
        props=[("water_tank", (-6, 0, 4), 0), ("water_tank", (6, 0, 4), 0),
               ("railing", (-7, 0, 1.4), 0), ("railing", (-5, 0, 1.4), 0),
               ("railing", (5, 0, 1.4), 0), ("railing", (7, 0, 1.4), 0),
               ("pillar", (-6, 0, -3), 0), ("pillar", (6, 0, -3), 0),
               ("crate", (8.5, 0, -6.5), 0), ("crate", (7.5, 0, -6.5), 0), ("crate", (8.5, 0, -5.5), 0),
               ("barrel", (-8.5, 0, -6.5), 0), ("barrel", (-7.6, 0, -6.8), 0)],
        enemy=[(-8.0, -4.5), (2.6, 6.0), (-2.6, 6.0)],
        pickup=[(-9.0, 4.0), (9.0, 4.0), (0, 0.6), (0, -6.4)],
        objective=[(0, -3, 0)],
    ),
    "corridor": dict(
        size=(2, 6),
        sockets={"SocketN": ("N", 0), "SocketS": ("S", 0), "SocketE": ("E", 0)},
        pipes=[("W", (-5, -3, -1, 1, 3, 5))],
        props=[("crate", (1.2, 0, 3.0), 0)],
        enemy=[(-0.4, 3.0)],
        pickup=[(1.1, -3.0)],
    ),
    "junction": dict(
        size=(4, 4),
        sockets={"SocketN": ("N", 0), "SocketS": ("S", 0), "SocketE": ("E", 0), "SocketW": ("W", 0)},
        pipes=[],
        props=[("pillar", (0, 0, 0), 0), ("crate", (3, 0, 3), 0), ("barrel", (-3, 0, 3), 0),
               ("barrel", (-2.2, 0, 3.1), 0)],
        enemy=[(-2.9, -2.9)],
        pickup=[(2.9, -2.9)],
    ),
    "safe": dict(
        size=(4, 4),
        # SocketN leads to the floor's down stairwell.
        sockets={"SocketS": ("S", 0), "SocketN": ("N", 0)},
        pipes=[("N", (-3, 3))],
        props=[("crate", (3, 0, -2.6), 0), ("crate", (3, 0, -1.5), 0), ("barrel", (-3, 0, -2.6), 0)],
        enemy=[],
        pickup=[(-2.6, -0.6), (2.8, 1.6)],
        safe=True,
    ),
    # The head of the floor's down stairs, through the safe room's SocketN: a landing (where the
    # floor puts its ExitZone), then a flight down into a pit to STAIRS_RISE_M below the floor.
    # No enemy spawns: it is behind the locked exit.
    "stairs_down": dict(
        size=(2, 4),
        sockets={"SocketS": ("S", 0)},
        pipes=[],
        props=[],
        enemy=[],
        pickup=[(0, 2)],
        exit_zone=(0, 2),
        stairs=dict(pos=(0, -STAIRS_RISE_M, -2), cells=[(0, 0), (1, 0), (0, 1), (1, 1)],
                    head=(0, 0, 0), foot=(0, -STAIRS_RISE_M, -4)),
    ),
    # The foot of the floor's arrival stairs, joined to the start room: a flight coming down from
    # STAIRS_RISE_M above the floor, open at its head, then a landing to the door.
    "stairs_up": dict(
        size=(2, 4),
        sockets={"SocketN": ("N", 0)},
        pipes=[],
        props=[],
        enemy=[],
        pickup=[(0, -2)],
        open_sides=["S"],
        stairs=dict(pos=(0, 0, 2), cells=[(0, 2), (1, 2), (0, 3), (1, 3)],
                    head=(0, STAIRS_RISE_M, 4), foot=(0, 0, 0)),
    ),
}
STAIRS_KINDS = ("stairs_down", "stairs_up")


def side_point(size_m, side, offset):
    hx, hz = size_m[0] / 2, size_m[1] / 2
    return {"N": (offset, 0, -hz), "S": (offset, 0, hz), "E": (hx, 0, offset), "W": (-hx, 0, offset)}[side]


def side_cells(size_m, side):
    # Offsets (m) of the cell centres along a side, measured from its middle.
    length = size_m[0] if side in ("N", "S") else size_m[1]
    count = int(round(length / CELL_M))
    return [-length / 2 + CELL_M / 2 + CELL_M * i for i in range(count)]


def build_room(kind, spec):
    s = Scene()
    size_m = (spec["size"][0] * CELL_M, spec["size"][1] * CELL_M)
    root = "Room" + "".join(w.capitalize() for w in kind.split("_"))
    s.node(root, "Node3D", props=[
        ("script", s.ext("Script", ROOM_SCRIPT)),
        ("size_cells", v2i(spec["size"])),
        ("room_kind", '"%s"' % kind),
        ("is_safe_room", "true" if spec.get("safe") else "false"),
    ])
    nav = s.sub("NavigationMesh", NAV_MESH_PROPS)
    s.node(NAV_REGION, "NavigationRegion3D", ".", [("navigation_mesh", nav)])

    def put(group, name, piece, pos, yaw):
        s.node(name, parent="%s/%s" % (NAV_REGION, group), instance=s.ext("PackedScene", piece_path(piece)),
               props=[("transform", yaw_xform(pos, yaw))])

    stairs = spec.get("stairs")
    stair_cells = set(stairs["cells"]) if stairs else set()
    s.node("Floor", "Node3D", NAV_REGION)
    for ix in range(spec["size"][0]):
        for iz in range(spec["size"][1]):
            if (ix, iz) in stair_cells:
                continue
            pos = (-size_m[0] / 2 + CELL_M / 2 + CELL_M * ix, 0, -size_m[1] / 2 + CELL_M / 2 + CELL_M * iz)
            put("Floor", "Tile_%d_%d" % (ix, iz), "floor_tile", pos, 0)
    if stairs:
        s.node("Stairs", "Node3D", NAV_REGION)
        put("Stairs", "Flight", "stairs", stairs["pos"], 0)

    door_span = {side: [] for side in SIDE_YAW}
    for side, offset in spec["sockets"].values():
        door_span[side].append(offset)
    s.node("Walls", "Node3D", NAV_REGION)
    for side, yaw in SIDE_YAW.items():
        if side in spec.get("open_sides", ()):
            continue
        for i, c in enumerate(side_cells(size_m, side)):
            if any(abs(c - d) < CELL_M * DOOR_CELLS / 2 for d in door_span[side]):
                continue
            put("Walls", "Wall%s%d" % (side, i), "wall", side_point(size_m, side, c), yaw)
    for name, (x, z) in {"CornerNW": (-1, -1), "CornerNE": (1, -1), "CornerSW": (-1, 1), "CornerSE": (1, 1)}.items():
        put("Walls", name, "corner", (x * size_m[0] / 2, 0, z * size_m[1] / 2), 0)

    s.node("Pipes", "Node3D", NAV_REGION)
    for side, offsets in spec["pipes"]:
        for i, c in enumerate(offsets):
            put("Pipes", "Pipe%s%d" % (side, i), "pipe_run", side_point(size_m, side, c), SIDE_YAW[side])

    s.node("Props", "Node3D", NAV_REGION)
    counts = {}
    for piece, pos, yaw in spec["props"]:
        counts[piece] = counts.get(piece, 0) + 1
        put("Props", "%s%d" % ("".join(w.capitalize() for w in piece.split("_")), counts[piece]), piece, pos, yaw)

    s.node("Sockets", "Node3D", NAV_REGION)
    for name, (side, offset) in spec["sockets"].items():
        s.node(name, "Marker3D", "%s/Sockets" % NAV_REGION, [("transform", yaw_xform(side_point(size_m, side, offset), SIDE_YAW[side]))],
               groups=["door_socket"])
        s.node("Doorway", parent="%s/Sockets/%s" % (NAV_REGION, name),
               instance=s.ext("PackedScene", piece_path("wall_doorway")))

    for node, key, group in (("EnemySpawns", "enemy", "enemy_spawn"), ("PickupSpawns", "pickup", "pickup_spawn")):
        s.node(node, "Node3D", ".")
        for i, (x, z) in enumerate(spec[key]):
            s.node("%s%d" % (key.capitalize(), i + 1), "Marker3D", node, [("transform", xform((x, 0, z)))], groups=[group])
    if stairs:
        for name in ("head", "foot"):
            s.node("Stairs" + name.capitalize(), "Marker3D", ".", [("transform", xform(stairs[name]))])
    for i, (x, z, yaw) in enumerate(spec.get("objective", [])):
        s.node("ObjectiveSpot%d" % (i + 1), "Marker3D", ".", [("transform", yaw_xform((x, 0, z), yaw))],
               groups=["objective_spot"])

    if spec.get("safe"):
        zone = (size_m[0] - 2 * SAFE_ZONE_INSET_M, SAFE_ZONE_HEIGHT_M, size_m[1] - 2 * SAFE_ZONE_INSET_M)
        s.node("SafeZone", "Area3D", ".", [("collision_layer", "0"), ("collision_mask", "2"), ("monitorable", "false")],
               groups=["safe_room"])
        s.node("CollisionShape3D", "CollisionShape3D", "SafeZone",
               [("transform", xform((0, SAFE_ZONE_HEIGHT_M / 2, 0))), ("shape", s.sub("BoxShape3D", [("size", v3(zone))]))])
    return s


def room_path(kind):
    return "res://%s/room_%s.tscn" % (ROOM_DIR, kind)


def main():
    for kind, spec in ROOMS.items():
        build_room(kind, spec).write(os.path.join(ROOM_DIR, "room_%s.tscn" % kind))
    print("rooms", len(ROOMS))


if __name__ == "__main__":
    sys.exit(main())
