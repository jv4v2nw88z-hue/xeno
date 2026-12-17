# Dresses a floor's rooms with the act's kit props (PLACEHOLDER set dressing), so floors stop
# reading as empty boxes in the playtest. Called by tools/gen_floor_common.py build_floor() and
# tools/gen_pump_halls_boss.py; it writes nothing on its own.
#
# The rooms (tools/gen_rooms.py) are shared by every act, so the dressing is chosen per floor: the
# act (from the floor id) picks a set of pieces, and each room gets a few of them, seeded by the
# floor and room names so regenerating gives the same floors. Two kinds of spot:
# - against a wall: the piece's back (its local -Z, as for every kit piece) flush with the wall,
#   or with the pipes on that wall, on a wall cell that is not a doorway;
# - free-standing: on a cell centre, turned to a quarter (station props) or any angle (rocks).
# Every spot is checked in room-local metres before it is used:
# - the piece's footprint (its parts' bounding box, turned) keeps PATH_CLEAR_M from every other
#   obstacle (room props, rocks, the cave ledge and ramp, objective machines, other dressing), so
#   two obstacles always leave a lane wider than an enemy (navigation agent radius 0.5 m);
#   free-standing pieces keep it from the walls too (cave rooms: from the rocks lining them);
# - it keeps SPAWN_CLEAR_M from every enemy, pickup and player spawn and every hand-placed enemy;
# - it stays out of the clear square inside every doorway (gen_rooms.py door_rects, with a margin).
# Stairwells and safe rooms are never dressed, nor the room a boss sleeps in.
# Cave rooms are hand-dressed instead: data/levels.json dressing.cave.templates lists, per cave room
# kind, a few variants of authored placements (rock clusters at walls and corners, stalagmites in
# loose groups, a body slot against a wall); each floor takes a kind's variants in turn. Every
# placement goes through the same checks, and one that fails stops the generator (fix the data).
# A cave wall's depth is measured cell by cell: lining rocks, a doorway's rocks, or bare (an alcove,
# dressing.cave.alcoves, where gen_rooms.py leaves the lining rocks out so a piece fits there).
# The dressing goes under the floor's NavigationRegion3D (Dressing), so the floor's bake routes
# round it; scenes/tests/test_level_dressing.tscn checks every spawn and doorway stays reachable.
# Every number here is a placeholder to tune by eye in the playtest.
import json
import math
import os
import random
import zlib

from gen_common import compose, mat_vec, yaw_xform
from gen_kit import CELL_M, DOOR_CELLS, PIECES, WALL_T, piece_path
from gen_rooms import (CAVE_CORNER_REACH_M, CAVE_ROCK_REACH, CAVE_WALL_PROTRUSION_M, CAVE_WALL_RADII_M,
                       NAV_REGION, ROOMS, STAIRS_KINDS, door_rects, protected_points, side_cells, side_point)

DRESSING = NAV_REGION + "/Dressing"
# Each act's set (floor ids start with the act's name): pieces against walls and free-standing,
# taken in turn (a piece listed twice comes up twice as often), and props per room cell.
ACTS = {
    "pump_halls": dict(wall=("pump", "crate", "barrel", "pump", "lockers"), free=("barrel", "crew_body"),
                       density=0.16),
    "crew_quarters": dict(wall=("lockers", "bunk", "bunk", "crate", "lockers"), free=("table", "crew_body", "table"),
                          density=0.18),
    "survey_labs": dict(wall=("lab_bench", "server_racks", "lab_bench", "crate"),
                        free=("specimen_tank", "lidar_rig", "crew_body", "specimen_tank"), density=0.18),
    "cavern": dict(wall=("stalagmite", "boulder", "crate", "stalagmite"), free=("stalagmite", "boulder", "lidar_rig", "stalagmite", "crew_body", "crate"),
                   density=0.22),
}
# Bodies are story beats (docs/07-story-world.md, crew bodies): at most max_bodies_per_floor a
# floor. BODY in an act's free list is a body slot: the act's body pieces fill it in turn, starting
# at a floor-seeded one (data/levels.json dressing.bodies; every body piece has the same collider).
DRESSING_DATA = json.load(open(os.path.join("data", "levels.json")))["dressing"]
MAX_BODIES = DRESSING_DATA["max_bodies_per_floor"]
BODY = "crew_body"
# Lane between any two obstacles (an enemy is 1 m across, and the navigation bake rounds to 0.25 m cells) and room round every spawn (gen_rooms.py
# keeps 0.6 m round spawns from colliders; this adds a margin).
PATH_CLEAR_M = 1.8
SPAWN_CLEAR_M = 1.0
DOOR_MARGIN_M = 0.3
# Closer than this counts as touching.
TOUCH_M = 0.1
# A wall piece's back sits this far off the wall face (no z-fighting, no touching colliders).
WALL_GAP_M = 0.05
# Depth of the pipes on a piped wall (gen_kit.py pipe_parts: biggest pipe 0.15 m, 0.05 m off the face).
PIPE_DEPTH_M = 0.35
# Cave rooms: rocks line every wall (gen_rooms.py build_cave), so the walls are this deep, and the
# corners take the corner rocks' reach.
CAVE_WALL_DEPTH_M = WALL_T / 2 + CAVE_WALL_PROTRUSION_M[1] + CAVE_WALL_RADII_M[1][1] * CAVE_ROCK_REACH
CAVE_CORNER_M = WALL_T / 2 + CAVE_CORNER_REACH_M
# Objective spots are a 4 x 2 m machine (gen_rooms.py rules).
OBJECTIVE_SIZE_M = (4.0, 2.0)
# Free-standing station props turn by quarters; rocks by this step.
STATION_YAWS = (0, 90, 180, 270)
ROCK_YAW_STEP = 15
NATURAL = ("stalagmite", "boulder")
# A wall piece may slide this far either way along its wall cell to fit.
SLIDES_M = tuple(i * 0.25 for i in range(-4, 5))
# Free-standing spots: a grid this fine.
FREE_STEP_M = 1.0
# Tries per room before giving up on its target count.
TRIES = 200


CAVE_DATA = DRESSING_DATA["cave"]
# A template entry with this piece is a body slot (its "else" piece, if any, once the floor has its bodies).
BODY_SLOT = "body"


def act_of(floor_id):
    for act in ACTS:
        if floor_id.startswith(act):
            return act
    return None


def body_piece(floor_id, placed):
    """The kit piece for this floor's next body (placed: bodies already on the floor)."""
    pieces = DRESSING_DATA["bodies"][act_of(floor_id)]
    return pieces[(zlib.crc32(floor_id.encode()) + placed) % len(pieces)]


def piece_box(name):
    """Local (x0, z0, x1, z1) of a kit piece: the bounding box of its parts' colliders."""
    xs, zs = [], []
    for part in PIECES[name][1]:
        kind, center, size, basis = part[:4]
        if kind == "rock":
            points = [(center[0] + p[0], 0, center[2] + p[2]) for p in part[6]]
        elif kind == "ramp":
            points = [(center[0] + p[0], 0, center[2] + p[2]) for p in part[4]]
        else:
            hx, hy, hz = (size[0] / 2, size[1] / 2, size[2] / 2) if kind == "box" else (size[0], size[1] / 2, size[0])
            points = [tuple(center[k] + mat_vec(basis, (sx * hx, sy * hy, sz * hz))[k] for k in range(3))
                      for sx in (-1, 1) for sy in (-1, 1) for sz in (-1, 1)]
        xs += [p[0] for p in points]
        zs += [p[2] for p in points]
    return (min(xs), min(zs), max(xs), max(zs))


def placed_box(local_box, pos, yaw):
    x0, z0, x1, z1 = local_box
    corners = [compose(pos, yaw, (x, 0, z)) for x in (x0, x1) for z in (z0, z1)]
    return (min(c[0] for c in corners), min(c[2] for c in corners), max(c[0] for c in corners), max(c[2] for c in corners))


def gap(a, b):
    # Distance between two rectangles (0 when they touch or overlap).
    dx = max(a[0] - b[2], b[0] - a[2], 0.0)
    dz = max(a[1] - b[3], b[1] - a[3], 0.0)
    return math.hypot(dx, dz)


def overlaps(a, b):
    # True when two rectangles overlap by more than a touch on both axes.
    return min(a[2], b[2]) - max(a[0], b[0]) > TOUCH_M and min(a[3], b[3]) - max(a[1], b[1]) > TOUCH_M


def in_front(o, box, wall, side):
    # True when o stands between box and the room, seen from wall: they overlap along the wall's
    # line (x for the N and S walls, z for E and W) and o is farther out. It would hide box from
    # the pulse on its open side.
    i = 0 if side in ("N", "S") else 1
    overlap = min(o[i + 2], box[i + 2]) - max(o[i], box[i])
    return overlap > TOUCH_M and gap(o, wall) > gap(box, wall) + TOUCH_M


def point_gap(r, p):
    return gap(r, (p[0], p[1], p[0], p[1]))


def grow(r, m):
    return (r[0] - m, r[1] - m, r[2] + m, r[3] + m)


def room_obstacles(kind, spec):
    """Room-local rectangles of what is already in the room, the ones of them that are rock, and
    of its walls (by side)."""
    obstacles, rocks = [], []
    for piece, pos, yaw in spec["props"]:
        obstacles.append(placed_box(piece_box(piece), pos, yaw))
    for _, (x, z), radii, _ in spec.get("rocks", []):
        r = max(radii) * CAVE_ROCK_REACH
        rocks.append((x - r, z - r, x + r, z + r))
    ledge = spec.get("ledge")
    if ledge:
        (cx, cz), (sx, sz) = ledge["center"], ledge["size"]
        obstacles.append((cx - sx / 2, cz - sz / 2, cx + sx / 2, cz + sz / 2))
        (rx, rz), ryaw = ledge["ramp"]
        obstacles.append(placed_box(piece_box("ramp"), (rx, 0, rz), ryaw))
    for x, z, yaw in spec.get("objective", []):
        w, d = OBJECTIVE_SIZE_M
        obstacles.append(placed_box((-w / 2, -d / 2, w / 2, d / 2), (x, 0, z), yaw))
    hx, hz = spec["size"][0] * CELL_M / 2, spec["size"][1] * CELL_M / 2
    piped = {side for side, _ in spec["pipes"]}
    depth = {}
    for side in ("N", "S", "E", "W"):
        depth[side] = CAVE_WALL_DEPTH_M if spec.get("cave") else WALL_T / 2 + (PIPE_DEPTH_M if side in piped else 0)
    walls = {"N": (-hx, -hz, hx, -hz + depth["N"]), "S": (-hx, hz - depth["S"], hx, hz),
             "W": (-hx, -hz, -hx + depth["W"], hz), "E": (hx - depth["E"], -hz, hx, hz)}
    segments = [(side, w) for side, w in walls.items()]
    if spec.get("cave"):
        c = CAVE_CORNER_M
        rocks += [(-hx, -hz, -hx + c, -hz + c), (hx - c, -hz, hx, -hz + c),
                      (-hx, hz - c, -hx + c, hz), (hx - c, hz - c, hx, hz)]
        segments = cave_segments(spec, (hx * 2, hz * 2))
    return obstacles, rocks, walls, depth, segments


def cave_door_depth():
    # How far a cave doorway's rocks (or a sealed socket's rock wall) reach into the room.
    return max(piece_box("rock_doorway")[3], piece_box("rock_wall")[3])


def cave_cell_depth(spec, side, offset):
    if (side, float(offset)) in spec.get("alcoves", ()):
        return WALL_T / 2
    if any(abs(offset - d) < CELL_M * DOOR_CELLS / 2 for s, d in spec["sockets"].values() if s == side):
        return cave_door_depth()
    return CAVE_WALL_DEPTH_M


def cave_segments(spec, size_m):
    """[(side, rect)] of a cave room's walls, one a wall cell, each as deep as what stands on it."""
    hx, hz = size_m[0] / 2, size_m[1] / 2
    out = []
    for side in ("N", "S", "E", "W"):
        for c in side_cells(size_m, side):
            d = cave_cell_depth(spec, side, c)
            a0, a1 = c - CELL_M / 2, c + CELL_M / 2
            out.append((side, {"N": (a0, -hz, a1, -hz + d), "S": (a0, hz - d, a1, hz),
                               "W": (-hx, a0, -hx + d, a1), "E": (hx - d, a0, hx, a1)}[side]))
    return out


def wall_spots(spec, depth):
    # (side, offset along the side, inward yaw) of every wall cell that isn't a doorway.
    yaws = {"N": 0, "S": 180, "E": -90, "W": 90}
    size_m = (spec["size"][0] * CELL_M, spec["size"][1] * CELL_M)
    doors = {side: [] for side in yaws}
    for side, offset in spec["sockets"].values():
        doors[side].append(offset)
    spots = []
    for side, yaw in yaws.items():
        if side in spec.get("open_sides", ()):
            continue
        for c in side_cells(size_m, side):
            if any(abs(c - d) < CELL_M * DOOR_CELLS / 2 for d in doors[side]):
                continue
            spots.append((side, c, yaw))
    return spots


def free_spots(spec):
    # Every point of a FREE_STEP_M grid inside the room (cell centres and vertices).
    nx, nz = (int(round(c * CELL_M / FREE_STEP_M)) for c in spec["size"])
    hx, hz = spec["size"][0] * CELL_M / 2, spec["size"][1] * CELL_M / 2
    return [(-hx + FREE_STEP_M * i, -hz + FREE_STEP_M * j) for i in range(1, nx) for j in range(1, nz)]


class RoomFit:
    """What is in one room, and the checks a new piece must pass (room-local metres)."""

    def __init__(self, kind, keep):
        self.spec = spec = ROOMS[kind]
        self.obstacles, self.rocks, self.walls, self.depth, self.segments = room_obstacles(kind, spec)
        self.size_m = (spec["size"][0] * CELL_M, spec["size"][1] * CELL_M)
        self.doors = [grow(r, DOOR_MARGIN_M) for r in door_rects(spec, self.size_m)]
        self.protect = [tuple(p) for p in protected_points(spec)] + list(keep)
        self.boxes = []
        # Hand-placed rock pieces (cave templates): a later rock piece may touch them as it may a
        # room rock. A rock piece joins what it touches into one cluster (one obstacle), so it may
        # touch several things only when they are one cluster already (never closing a lane).
        self.natural = []
        self.cluster = {}
        self.touched = []

    def why_not(self, box, against=None, natural=False):
        """"" when box fits, else why not.
        Touching an obstacle makes one bigger obstacle (no lane between them), so a piece may
        touch some, as long as that never closes a lane: a wall piece may touch its own wall and
        whatever stands against that wall (nearer it than a lane); a rock piece may touch one
        rock (or one cluster of them), or (in caves) one rock-lined wall, and nothing else.
        Anything a piece doesn't touch stays a lane away."""
        walls, rocks, boxes = self.walls, self.rocks, self.boxes
        touched = []
        for o in self.obstacles + boxes + rocks:
            g = gap(box, o)
            if g >= PATH_CLEAR_M:
                continue
            if g >= TOUCH_M:
                return "no lane to %s" % (o,)
            if against is not None and gap(o, walls[against]) < PATH_CLEAR_M:
                # Side by side along the wall only: never inside one another, and never one
                # between the other and the room (it would hide it from the pulse).
                w = walls[against]
                # (A rock's box is loose round its hull, so it doesn't count; the lidar test checks.)
                if o not in rocks and (overlaps(box, o) or in_front(o, box, w, against)) \
                        or (o in boxes and in_front(box, o, w, against)):
                    return "inside or hiding %s" % (o,)
                continue
            if natural and (o in rocks or o in self.natural):
                touched.append(self.cluster.get(o, o))
                continue
            return "touches %s" % (o,)
        for side, w in self.segments:
            if side == against or gap(box, w) >= PATH_CLEAR_M:
                continue
            g = gap(box, w)
            if g < TOUCH_M and against is not None:
                continue  # the end of a wall piece against a side wall: a corner
            if g < TOUCH_M and natural and self.spec.get("cave"):
                touched.append(self.cluster.get(side, side))
                continue
            return "no lane to the %s wall %s" % (side, w)
        self.touched = sorted(set(touched), key=str)
        if len(self.touched) > 1:
            return "touches %d rocks or walls" % len(self.touched)
        for p in self.protect:
            if point_gap(box, p) < SPAWN_CLEAR_M:
                return "too near spawn %s" % (p,)
        if any(gap(box, d) == 0.0 for d in self.doors):
            return "in a doorway"
        return ""

    def fits(self, box, against=None, natural=False):
        return not self.why_not(box, against, natural)

    def wall_place(self, piece, side, offset):
        """(pos, yaw, box) of a piece with its back on a cave wall at offset along side, as close
        as the deepest wall cell behind it allows."""
        yaw = {"N": 0, "S": 180, "E": -90, "W": 90}[side]
        local = piece_box(piece)
        half = max(abs(local[0]), abs(local[2]))
        d = max(cave_cell_depth(self.spec, side, c) for c in side_cells(self.size_m, side)
                if min(c + CELL_M / 2, offset + half) - max(c - CELL_M / 2, offset - half) > TOUCH_M)
        pos = compose(side_point(self.size_m, side, offset), yaw, (0, 0, d + WALL_GAP_M - local[1]))
        return pos, yaw, placed_box(local, pos, yaw)


def cave_template(floor_id, kind, turn):
    """The authored placements for this floor's turn-th room of a cave kind, or None."""
    variants = CAVE_DATA["templates"].get(kind)
    if not variants:
        return None
    return (zlib.crc32(floor_id.encode()) + turn) % len(variants), variants


def dress_cave(floor_id, room, kind, keep, bodies, turn):
    """[(piece, room-local pos, yaw)] for a hand-dressed cave room (dressing.cave.templates)."""
    index, variants = cave_template(floor_id, kind, turn)
    fit = RoomFit(kind, keep)
    placed = []
    for n, entry in enumerate(variants[index]):
        is_body = entry["piece"] == BODY_SLOT and bodies[0] < MAX_BODIES
        if entry["piece"] == BODY_SLOT and not is_body:
            # The floor has its bodies: the slot's "else" placement, if any.
            entry = entry.get("else")
            if entry is None:
                continue
        piece = body_piece(floor_id, bodies[0]) if is_body else entry["piece"]
        if "wall" in entry:
            pos, yaw, box = fit.wall_place(piece, entry["wall"], entry["along"])
            why = fit.why_not(box, entry["wall"], piece in NATURAL)
        else:
            yaw = entry.get("yaw", 0)
            pos = (entry["at"][0], 0, entry["at"][1])
            box = placed_box(piece_box(piece), pos, yaw)
            why = fit.why_not(box, natural=piece in NATURAL)
        if why:
            raise SystemExit("data/levels.json dressing.cave.templates.%s[%d][%d] (%s in %s/%s): %s"
                             % (kind, index, n, piece, floor_id, room, why))
        placed.append((piece, pos, yaw))
        fit.boxes.append(box)
        if piece in NATURAL:
            fit.natural.append(box)
            # Joins the cluster it touched (or starts one).
            fit.cluster[box] = fit.touched[0] if fit.touched else box
        if is_body:
            bodies[0] += 1
    return placed


def dress_room(floor_id, room, kind, keep, bodies):
    """[(piece, room-local pos, yaw)] for one room; keep: extra room-local points to keep clear."""
    act = ACTS[act_of(floor_id)]
    spec = ROOMS[kind]
    rng = random.Random(zlib.crc32(("%s/%s" % (floor_id, room)).encode()))
    fit = RoomFit(kind, keep)
    depth, size_m, boxes, fits = fit.depth, fit.size_m, fit.boxes, fit.fits
    target = max(1, round(spec["size"][0] * spec["size"][1] * act["density"]))
    walls_left = wall_spots(spec, depth) if act["wall"] else []
    frees_left = free_spots(spec)
    rng.shuffle(walls_left)
    rng.shuffle(frees_left)
    placed = []
    wall_turn, free_turn = rng.randrange(max(1, len(act["wall"]))), rng.randrange(len(act["free"]))

    tries = 0
    while len(placed) < target and tries < TRIES and (walls_left or frees_left):
        tries += 1
        use_wall = walls_left and (not frees_left or rng.random() < 0.65)
        if use_wall:
            piece = act["wall"][wall_turn % len(act["wall"])]
            side, offset, yaw = walls_left.pop()
            local = piece_box(piece)
            # Back (local -Z) on the wall: the piece's origin goes back_m in from the wall line.
            # Slide it along the wall until it fits, nearest the cell centre first.
            back_m = depth[side] + WALL_GAP_M - local[1]
            for slide in sorted(SLIDES_M, key=abs):
                pos = compose(side_point(size_m, side, offset + slide), yaw, (0, 0, back_m))
                box = placed_box(local, pos, yaw)
                if fits(box, side, piece in NATURAL):
                    placed.append((piece, pos, yaw))
                    boxes.append(box)
                    wall_turn += 1
                    break
        else:
            piece = act["free"][free_turn % len(act["free"])]
            body_slot = piece == BODY
            if body_slot and bodies[0] >= MAX_BODIES:
                free_turn += 1
                continue
            if body_slot:
                piece = body_piece(floor_id, bodies[0])
            x, z = frees_left.pop()
            yaw = rng.randrange(0, 360, ROCK_YAW_STEP) if piece in NATURAL else rng.choice(STATION_YAWS)
            pos = (x, 0, z)
            box = placed_box(piece_box(piece), pos, yaw)
            if fits(box, natural=piece in NATURAL):
                placed.append((piece, pos, yaw))
                boxes.append(box)
                free_turn += 1
                if body_slot:
                    bodies[0] += 1
    return placed


def add_dressing(s, floor_id, layout, centers, keep=None, skip=()):
    """Writes the act's props for every room of a floor under Dressing (inside the floor's
    navigation region). layout: [(room, kind, centre, yaw)]; centers: {room: (centre, yaw)};
    keep: {room: [room-local (x, z)]} extra points to keep clear (player spawn, placed enemies);
    skip: rooms to leave bare (the boss's room). Returns the number of props placed."""
    if act_of(floor_id) is None:
        return 0
    keep = keep or {}
    s.node("Dressing", "Node3D", NAV_REGION)
    bodies = [0]
    total = 0
    turns = {}
    for room, kind, _, _ in layout:
        spec = ROOMS[kind]
        if kind in STAIRS_KINDS or spec.get("safe") or room in skip:
            continue
        center, room_yaw = centers[room]
        counts = {}
        if cave_template(floor_id, kind, 0):
            turns[kind] = turns.get(kind, -1) + 1
            props = dress_cave(floor_id, room, kind, keep.get(room, []), bodies, turns[kind])
        else:
            props = dress_room(floor_id, room, kind, keep.get(room, []), bodies)
        for piece, local, yaw in props:
            counts[piece] = counts.get(piece, 0) + 1
            name = "%s%s%d" % (room, "".join(w.capitalize() for w in piece.split("_")), counts[piece])
            pos = compose((center[0], 0, center[1]), room_yaw, local)
            s.node(name, parent=DRESSING, instance=s.ext("PackedScene", piece_path(piece)),
                   props=[("transform", yaw_xform(pos, room_yaw + yaw))],
                   groups=["dressing"])
            total += 1
    return total

