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
import copy
import json
import math
import os
import random
import sys
import zlib

from gen_common import (GRID_MATERIAL, Scene, black_box, box_shape, compose, f, mat_vec, mesh_props, rot_y, snap, v2, v2i, v3, xform,
                        yaw_xform)
from gen_kit import (RAISED_GROUP, CELL_M, DOOR_CELLS, STAIRS_RISE_M, WALL_T, add_rock, piece_path, rock, rock_against)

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

# --- Cavern rooms (Act 4) -------------------------------------------------------------------------
# Placeholder organic rooms: each cave_<kind> has the same size, sockets, spawns and objective
# spot as the station <kind>, so floors can swap one for the other, but the kit walls are lined
# with rough rocks (inline, seeded by the kind, so regenerating gives the same rooms), pillars and
# tanks become boulders and rock mounds, railings low rock ridges, pipes go, and crates and barrels
# stay (survey gear, and where the mimics hide). The kit walls stay behind the rocks, so a room is
# exactly as closed as before. cave_large also gets a raised ledge with a kit ramp up to it in
# place of its south-east tank (the pulse climbs ramps, scripts/lidar/pulse_emitter.gd).
# Every number in this section is a placeholder.
CAVE_FROM = {"cave_small": "small", "cave_medium": "medium", "cave_large": "large",
             "cave_corridor": "corridor", "cave_junction": "junction"}
CAVE_SEAL_PIECE = "rock_wall"
CAVE_DOOR_PIECE = "rock_doorway"
# The ledge top carries its own floor grid this far above it (the floor's grid stays at y 0).
LEDGE_GRID_LIFT_M = 0.01
# Spots the cavern floors (tools/gen_acts_2_4.py) put enemies at, room-local: rocks keep clear of
# them as of spawns. gen_acts_2_4.py checks that every enemy it places in a cave room is listed.
CAVE_KEEP = {"cave_small": [(1.5, 1.5)], "cave_medium": [(3.4, -4.5), (-4.0, -2.0)],
             "cave_large": [(7.4, -5.3), (0, -4)], "cave_corridor": [], "cave_junction": [(1.9, 3.0)]}
# Rocks stand at least this far from every spawn and keep spot (the 0.6 m spawn clearance and a margin).
CAVE_CLEAR_M = 0.75
# Wall rocks: up to two a cell, 0.12 to 0.45 m proud of the wall face, 1.8 to 3.0 m tall.
CAVE_WALL_PROTRUSION_M = (0.12, 0.45)
CAVE_MIN_PROTRUSION_M = 0.08
CAVE_PROTRUSION_STEP_M = 0.04
CAVE_WALL_HEIGHT_M = (1.8, 3.0)
CAVE_WALL_RADII_M = ((0.35, 0.55), (0.18, 0.26))
# Corner rocks: a bigger rock in each corner, at most this far into the room along each wall.
CAVE_CORNER_REACH_M = 1.1
CAVE_CORNER_MIN_REACH_M = 0.5
CAVE_CORNER_HEIGHT_M = 3.0
# A corner rock's centre sits this many radii in from both wall faces (under 1: it leans into the
# corner post).
CAVE_CORNER_INSET = 0.6
# A rock reaches at most this many of its radii from its centre (gen_kit.py ROCK_JITTER, rounded up).
CAVE_ROCK_REACH = 1.2
# The square inside each doorway that stays clear (test_level_rooms.gd checks 2 m wide, 2 m deep),
# with a margin: half its width and its depth from the wall line.
CAVE_DOOR_CLEAR_HALF_M = 1.15
CAVE_DOOR_CLEAR_DEPTH_M = 2.2
# What the station props become: (radii (x, z), height). A pillar's plinth is 1 m square, a
# tank's 3.6 m.
CAVE_BOULDER = ((0.55, 0.5), 2.6)
CAVE_MOUND = ((1.6, 1.5), 2.2)
CAVE_RIDGE = ((1.0, 0.25), 0.7)
CAVE_KEEP_PROPS = ("crate", "barrel")
# cave_large's ledge: a 0.5 m step (the kit ramp's rise) where the south-east tank stood, with the
# ramp up to it from the west. Box centre (x, z) and size (x, z) in m; ramp centre and yaw
# (-90: rises towards +X).
CAVE_LEDGE = dict(kind="cave_large", replaces=(6, 4), center=(6.0, 4.0), size=(3.6, 4.0), height=0.5,
                  ramp=((2.2, 4.0), -90))
# Alcoves: wall cells (side, cell-centre offset in m) that get no lining rocks, so the hand-placed
# cave dressing (data/levels.json dressing.cave, tools/gen_dressing.py) has a bare wall face to stand
# against and still leave a lane across the room.
CAVE_ALCOVES = {kind: {(side, float(offset)) for side, offset in cells} for kind, cells in
                json.load(open(os.path.join("data", "levels.json")))["dressing"]["cave"]["alcoves"].items()}


def cave_spec(kind):
    base = ROOMS[CAVE_FROM[kind]]
    spec = copy.deepcopy(base)
    spec["pipes"] = []
    spec["props"] = [p for p in base["props"] if p[0] in CAVE_KEEP_PROPS]
    rocks = []
    for piece, (x, _, z), yaw in base["props"]:
        if CAVE_LEDGE["kind"] == kind and piece == "water_tank" and (x, z) == CAVE_LEDGE["replaces"]:
            continue
        if piece == "pillar":
            rocks.append(("Boulder", (x, z)) + CAVE_BOULDER)
        elif piece == "water_tank":
            rocks.append(("Mound", (x, z)) + CAVE_MOUND)
        elif piece == "railing":
            rocks.append(("Ridge", (x, z)) + CAVE_RIDGE)
    spec["rocks"] = rocks
    spec["cave"] = True
    spec["keep"] = CAVE_KEEP[kind]
    spec["alcoves"] = CAVE_ALCOVES.get(kind, set())
    if CAVE_LEDGE["kind"] == kind:
        spec["ledge"] = CAVE_LEDGE
    return spec


for _kind in CAVE_FROM:
    ROOMS[_kind] = cave_spec(_kind)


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
    ] + ([("seal_wall_scene", s.ext("PackedScene", piece_path(CAVE_SEAL_PIECE)))] if spec.get("cave") else []))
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

    if spec.get("cave"):
        build_cave(s, kind, spec, size_m, door_span, put)

    s.node("Sockets", "Node3D", NAV_REGION)
    for name, (side, offset) in spec["sockets"].items():
        s.node(name, "Marker3D", "%s/Sockets" % NAV_REGION, [("transform", yaw_xform(side_point(size_m, side, offset), SIDE_YAW[side]))],
               groups=["door_socket"])
        s.node("Doorway", parent="%s/Sockets/%s" % (NAV_REGION, name),
               instance=s.ext("PackedScene", piece_path(CAVE_DOOR_PIECE if spec.get("cave") else "wall_doorway")))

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


def protected_points(spec):
    pts = [tuple(p) for p in spec["enemy"] + spec["pickup"] + spec.get("keep", [])]
    for x, z, _ in spec.get("objective", []):
        # A 4 x 2 m machine: its corners and middle.
        pts += [(x + dx, z + dz) for dx in (-2, 0, 2) for dz in (-1, 0, 1)]
    return pts


def door_rects(spec, size_m):
    # Room-local (x0, z0, x1, z1) of the clear square inside each socket.
    hx, hz = size_m[0] / 2, size_m[1] / 2
    w, d = CAVE_DOOR_CLEAR_HALF_M, CAVE_DOOR_CLEAR_DEPTH_M
    rects = []
    for side, offset in spec["sockets"].values():
        rects.append({"N": (offset - w, -hz, offset + w, -hz + d), "S": (offset - w, hz - d, offset + w, hz),
                      "E": (hx - d, offset - w, hx, offset + w), "W": (-hx, offset - w, -hx + d, offset + w)}[side])
    return rects


def build_cave(s, kind, spec, size_m, door_span, put):
    rng = random.Random(zlib.crc32(kind.encode()))
    keep = protected_points(spec)
    hx, hz = size_m[0] / 2, size_m[1] / 2
    face = WALL_T / 2

    def body(name, groups=()):
        s.node(name, "StaticBody3D", NAV_REGION, [("collision_mask", "0")], groups=groups)
        return "%s/%s" % (NAV_REGION, name)

    def clear_of_keep(pos, reach):
        return all(math.hypot(pos[0] - px, pos[1] - pz) >= reach + CAVE_CLEAR_M for px, pz in keep)

    # Rocks along the walls: each wall cell (not a doorway, not a stairwell's open side) gets one
    # or two, as far proud of the wall as the spawns near it allow.
    walls = body("RockWalls")
    n = 0
    for side, yaw in SIDE_YAW.items():
        if side in spec.get("open_sides", ()):
            continue
        for c in side_cells(size_m, side):
            if any(abs(c - d) < CELL_M * DOOR_CELLS / 2 for d in door_span[side]):
                continue
            for x in ((-0.45, 0.5) if rng.random() < 0.6 else (rng.uniform(-0.3, 0.3),)):
                radii = (rng.uniform(*CAVE_WALL_RADII_M[0]), rng.uniform(*CAVE_WALL_RADII_M[1]))
                height = rng.uniform(*CAVE_WALL_HEIGHT_M)
                protrusion = rng.uniform(*CAVE_WALL_PROTRUSION_M)
                # Shrink it until every spawn near it keeps clear of its reach into the room
                # (room-local points on its front, across its width).
                wall_at = side_point(size_m, side, c)
                while protrusion > CAVE_MIN_PROTRUSION_M:
                    front = [compose(wall_at, yaw, (x + dx, 0, face + protrusion)) for dx in (-radii[0], 0, radii[0])]
                    if all(clear_of_keep((p[0], p[2]), 0.0) for p in front):
                        break
                    protrusion -= CAVE_PROTRUSION_STEP_M
                if protrusion <= CAVE_MIN_PROTRUSION_M:
                    continue
                part = rock_against(rng, x, protrusion, radii, height)
                if (side, float(c)) in spec["alcoves"]:
                    continue  # drawn from the stream all the same, so the other rocks stay put
                _, local, radii, height, taper, rock_yaw, points = part
                add_rock(s, walls, n, ("rock", compose(wall_at, yaw, local), radii, height, taper,
                                       rock_yaw + yaw, turn_points(points, yaw)))
                n += 1

    # A bigger rock in each corner, smaller where a spawn or a doorway's clear square is near, none
    # where even the smallest would be in the way.
    doors = door_rects(spec, size_m)

    def corner_fits(center, r):
        reach = r * CAVE_ROCK_REACH
        return clear_of_keep(center, reach) and not any(
            x0 - reach < center[0] < x1 + reach and z0 - reach < center[1] < z1 + reach for x0, z0, x1, z1 in doors)

    corners = body("RockCorners")
    n = 0
    for sx, sz in ((-1, -1), (1, -1), (-1, 1), (1, 1)):
        reach = CAVE_CORNER_REACH_M
        while reach >= CAVE_CORNER_MIN_REACH_M:
            r = reach / 2
            center = (sx * (hx - face - r * CAVE_CORNER_INSET), sz * (hz - face - r * CAVE_CORNER_INSET))
            if corner_fits(center, r):
                add_rock(s, corners, n, rock(rng, (center[0], 0, center[1]), (r, r), CAVE_CORNER_HEIGHT_M))
                n += 1
                break
            reach -= CAVE_PROTRUSION_STEP_M

    # Boulders, mounds and ridges where the station had pillars, tanks and railings.
    if spec["rocks"]:
        interior = body("Boulders")
        for i, (name, (x, z), radii, height) in enumerate(spec["rocks"]):
            yaw = 0 if name == "Ridge" else None
            add_rock(s, interior, i, rock(rng, (x, 0, z), radii, height, yaw=yaw))

    ledge = spec.get("ledge")
    if ledge:
        (cx, cz), (sx, sz), h = ledge["center"], ledge["size"], ledge["height"]
        path = body("Ledge", [RAISED_GROUP])
        size = (sx, h, sz)
        at = xform((cx, h / 2, cz))
        s.node("Shape0", "CollisionShape3D", path, [("transform", at), ("shape", box_shape(s, size))])
        s.node("Mesh0", "MeshInstance3D", path, mesh_props(black_box(s, size), at))
        grid = s.sub("PlaneMesh", [("material", s.ext("ShaderMaterial", GRID_MATERIAL)), ("size", v2((sx, sz)))])
        s.node("LedgeGrid", "MeshInstance3D", NAV_REGION, [("transform", xform((cx, h + LEDGE_GRID_LIFT_M, cz))),
                                                         ("cast_shadow", "0"), ("mesh", grid)])
        s.node("Ramps", "Node3D", NAV_REGION)
        (rx, rz), ryaw = ledge["ramp"]
        put("Ramps", "Ramp1", "ramp", (rx, 0, rz), ryaw)


def turn_points(points, yaw):
    # A wall rock's hull points from the wall piece's space into the room, turned with the wall.
    return [tuple(snap(c) for c in mat_vec(rot_y(yaw), p)) for p in points]


def room_path(kind):
    return "res://%s/room_%s.tscn" % (ROOM_DIR, kind)


def main():
    for kind, spec in ROOMS.items():
        build_room(kind, spec).write(os.path.join(ROOM_DIR, "room_%s.tscn" % kind))
    print("rooms", len(ROOMS))


if __name__ == "__main__":
    sys.exit(main())
