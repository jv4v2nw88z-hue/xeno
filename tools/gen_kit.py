# Generates the modular level kit: one text scene per piece in scenes/levels/kit/, plus the
# objective scenes (locked exit, exit zone, interact point) in scenes/levels/objectives/.
# Usage (from the project root): python -B tools/gen_kit.py
# Edit the pieces here and regenerate; never hand-edit the .tscn files.
#
# Rules every piece follows (docs/agents/4-levels.md, "Kit rules"):
# - Grid: 2 m cells. Origin at the bottom centre of the piece, on a grid line or vertex.
# - Root is a StaticBody3D on physics layer 1 (world); every collider is a child shape of it.
# - Every mesh is black (sensor_black.tres) on render layer 2 ("unseen") only.
# - Long pieces (walls, pipes, railings) run along local X and sit centred on a grid line; +Z is
#   the room side. Rooms turn them with a yaw of 0, 90, 180 or 270 degrees.
# - The lidar draws whatever shape the colliders have, so each piece is built from a few simple
#   shapes whose outline reads as a dot cloud (steps, gaps, round vs square), not one big box.
# - metadata/footprint_cells is the piece's size in cells (x, z), for the future generator.
import json
import os
import random
import sys

from gen_common import (IDENTITY, Scene, black_box, black_cylinder, black_prism, black_rock_mesh, box_shape,
                        convex_shape, cylinder_shape, mesh_props, rock_mesh_xform, rock_points, rot_x, rot_y,
                        rot_z, v2i, v3, xform)

KIT_DIR = "scenes/levels/kit"
KIT_RES = "res://" + KIT_DIR
CELL_M = 2.0
WALL_T = 0.4       # wall thickness, centred on the grid line
WALL_H = 3.0
DOOR_CELLS = 2     # a doorway piece is 4 m long with a 2 m clear opening in the middle
DOOR_CLEAR_M = 2.0
DOOR_HEAD_M = 2.4  # underside of the lintel; pulse rays (at most 1.75 m) pass under it
JAMB_W = 0.2
JAMB_D = 0.6       # jambs stand 0.1 m proud of each wall face, so a doorway reads as a frame
# The pulse's slot rays (data/pulse.json ray_heights_m) always fire at these heights; jitter rays
# follow only after a slot ray hits. Thin parts that must show sit on one of these heights.
RAY_HEIGHTS_M = (0.3, 0.9, 1.5)
ALONG_X = rot_z(90)   # turns a Y-axis cylinder to lie along X
ALONG_Z = rot_x(90)   # turns a Y-axis cylinder to lie along Z
# Stairs between floors: two flights make one floor height (data/run.json
# floor_transition.floor_height_m, read here so the kit and the run scene agree). A floor's down
# flight drops half of it below the floor; the next floor's arrival flight climbs the other half
# above its own floor, and RunScene stacks the floors so the two meet. Change the height, then
# rerun this script and tools/gen_rooms.py.
RUN_DATA = os.path.join("data", "run.json")
FLOOR_HEIGHT_M = json.load(open(RUN_DATA))["floor_transition"]["floor_height_m"]
STAIRS_RISE_M = FLOOR_HEIGHT_M / 2
STAIRS_STEPS = 8
STAIRS_CELLS = (2, 2)  # 4 m wide, 4 m run: treads of 0.5 m
STAIRS_CHEEK_T = 0.2
SLAB_T = 0.2           # floor tile thickness; the stairs' bottom slab matches it


def box(center, size, basis=IDENTITY):
    return ("box", center, size, basis)


def cyl(center, radius, height, basis=IDENTITY):
    return ("cyl", center, (radius, height), basis)


def wall_parts():
    return [box((0, WALL_H / 2, 0), (CELL_M, WALL_H, WALL_T))]


def doorway_parts():
    length = CELL_M * DOOR_CELLS
    side = (length - DOOR_CLEAR_M) / 2 - JAMB_W
    half = length / 2
    parts = []
    for sign in (-1, 1):
        parts.append(box((sign * (half - side / 2), WALL_H / 2, 0), (side, WALL_H, WALL_T)))
        parts.append(box((sign * (DOOR_CLEAR_M / 2 + JAMB_W / 2), WALL_H / 2, 0), (JAMB_W, WALL_H, JAMB_D)))
    lintel_h = WALL_H - DOOR_HEAD_M
    parts.append(box((0, DOOR_HEAD_M + lintel_h / 2, 0), (DOOR_CLEAR_M, lintel_h, WALL_T)))
    return parts


def pipe_parts():
    # Three pipes centred on the pulse's three ray heights, so a pulse paints three stacked lines,
    # and two wall brackets that read as short vertical ticks.
    parts = []
    face = WALL_T / 2
    for y, r in zip(RAY_HEIGHTS_M, (0.1, 0.15, 0.1)):
        parts.append(cyl((0, y, face + 0.05 + r), r, CELL_M, ALONG_X))
    for x in (-0.8, 0.8):
        parts.append(box((x, 1.0, face + 0.175), (0.1, 1.4, 0.35)))
    return parts


def railing_parts():
    # See-through, so only rays at the exact slot heights are sure to hit it: the kick rail and
    # the top rail straddle the 0.3 m and 0.9 m rays, and three posts break the lines into bays.
    parts = [box((x, 0.5, 0), (0.1, 1.0, 0.1)) for x in (-0.95, 0, 0.95)]
    parts.append(box((0, RAY_HEIGHTS_M[0], 0), (CELL_M, 0.08, 0.06)))
    parts.append(box((0, 0.95, 0), (CELL_M, 0.12, 0.06)))
    return parts


def ramp_parts():
    # 2 m wide (X), 4 m long (Z), rising 0.5 m towards -Z. The mesh is a PrismMesh (apex on its
    # local -X) turned -90 degrees about Y; the collider is the same wedge as a convex hull.
    rise, run, width = 0.5, 4.0, 2.0
    hw, hr = width / 2, run / 2
    points = [(-hw, 0, hr), (hw, 0, hr), (-hw, 0, -hr), (hw, 0, -hr), (-hw, rise, -hr), (hw, rise, -hr)]
    return [("ramp", (0, rise / 2, 0), (run, rise, width), rot_y(-90), points)]


def stairs_parts():
    # One flight, origin at the bottom centre, rising STAIRS_RISE_M towards +Z in STAIRS_STEPS
    # solid steps (a pulse paints the risers as stacked lines, a downward scan the treads as bands),
    # between two cheek walls on the piece's edges. The foot (-Z edge) meets a floor at y 0, the top
    # tread (+Z edge) a floor at STAIRS_RISE_M. Walking down the flight is walking towards -Z.
    width, run = STAIRS_CELLS[0] * CELL_M, STAIRS_CELLS[1] * CELL_M
    rise, tread = STAIRS_RISE_M / STAIRS_STEPS, run / STAIRS_STEPS
    inner = width - 2 * STAIRS_CHEEK_T
    parts = []
    for i in range(STAIRS_STEPS):
        top = rise * (i + 1)
        height = top + SLAB_T
        parts.append(box((0, top - height / 2, -run / 2 + tread * (i + 0.5)), (inner, height, tread)))
    cheek_h = STAIRS_RISE_M + SLAB_T
    for sign in (-1, 1):
        parts.append(box((sign * (width - STAIRS_CHEEK_T) / 2, STAIRS_RISE_M - cheek_h / 2, 0), (STAIRS_CHEEK_T, cheek_h, run)))
    return parts


# Rough rock (cavern rooms, tools/gen_rooms.py): a tapered hull with ROCK_SEGMENTS sides whose
# points wobble by up to ROCK_JITTER of the radius. Its sides stay steep (normal.y well under the
# pulse's ground_normal_min_y), so the pulse paints rock as wall, never climbs it. Placeholder shapes.
ROCK_SEGMENTS = 6
ROCK_JITTER = 0.18
ROCK_TAPER = 0.6


def rock(rng, pos, radii, height, taper=ROCK_TAPER, yaw=None):
    yaw = rng.uniform(0, 360) if yaw is None else yaw
    points = rock_points(rng, radii, height, taper, yaw, ROCK_SEGMENTS, ROCK_JITTER)
    return ("rock", pos, radii, height, taper, yaw, points)


# Rocks against a wall turn at most this far from it, so they keep to their cell.
ROCK_WALL_YAW = 12
# A wall rock stops this far short of the wall's far face; one too deep shrinks by ROCK_SHRINK.
ROCK_WALL_BACK_M = 0.05
ROCK_SHRINK = 0.85


def rock_against(rng, x, protrusion, radii, height, taper=ROCK_TAPER):
    """A rock against the room side (+Z) of a wall on the local X axis at x: its hull reaches
    exactly `protrusion` past the wall face and never through the wall's far face (a rock too deep
    for that is made thinner until it fits)."""
    face = WALL_T / 2
    while True:
        part = rock(rng, (0, 0, 0), radii, height, taper, rng.uniform(-ROCK_WALL_YAW, ROCK_WALL_YAW))
        zs = [p[2] for p in part[6]]
        z = face + protrusion - max(zs)
        if z + min(zs) > -face + ROCK_WALL_BACK_M:
            return (part[0], (x, 0, z)) + part[2:]
        radii = (radii[0], radii[1] * ROCK_SHRINK)


ROCK_WALL_PROTRUSION_M = 0.3


def rock_wall_parts():
    # A wall cell for the cavern: the plain wall (so a sealed cave doorway is as closed as any
    # other) with two rocks against its room side, ROCK_WALL_PROTRUSION_M proud of the wall face.
    rng = random.Random(7)
    parts = wall_parts()
    for x, rx, rz, h in ((-0.45, 0.5, 0.24, 2.8), (0.5, 0.4, 0.22, 2.3)):
        parts.append(rock_against(rng, x, ROCK_WALL_PROTRUSION_M, (rx, rz), h))
    return parts


def tank_parts():
    # Blue water tank (Pump halls): a square plinth under a round tank, so the low rays paint a
    # square and the higher ones a circle, plus an outlet pipe.
    return [
        box((0, 0.15, 0), (3.6, 0.3, 3.6)),
        cyl((0, 1.65, 0), 1.5, 2.7),
        cyl((1.75, 0.9, 0), 0.15, 0.5, ALONG_X),
    ]


def generator_parts():
    # Diesel generator: skid, engine block, tall radiator, exhaust stack and a control panel on
    # the -Z side, where the floor puts the "restore power" interact point.
    return [
        box((0, 0.1, 0), (3.6, 0.2, 1.8)),
        box((-0.4, 0.85, 0), (2.4, 1.3, 1.4)),
        box((1.3, 1.1, 0), (0.6, 1.8, 1.6)),
        cyl((-1.3, 1.4, 0.4), 0.15, 2.4),
        box((-0.4, 0.8, -0.8), (0.8, 1.2, 0.2)),
    ]


def terminal_parts():
    # Data terminal: a cabinet, a desk ledge on the 0.9 m ray height and an upright screen on the
    # 1.5 m one, all facing -Z, where a floor puts the "extract a log" interact point.
    return [
        box((0, 0.55, 0.1), (1.2, 1.1, 0.6)),
        box((0, 0.9, -0.35), (1.2, 0.1, 0.3)),
        box((0, 1.5, 0.25), (1.0, 0.7, 0.1)),
    ]


# name: (footprint cells (x, z), parts). Footprint is the cells the piece fills on the grid; long
# pieces on a grid line have a z footprint of 0.
PIECES = {
    "floor_tile": ((1, 1), [box((0, -0.1, 0), (CELL_M, 0.2, CELL_M))]),
    "wall": ((1, 0), wall_parts()),
    "wall_doorway": ((DOOR_CELLS, 0), doorway_parts()),
    "corner": ((0, 0), [box((0, WALL_H / 2, 0), (0.6, WALL_H, 0.6))]),
    "pillar": ((0, 0), [box((0, 0.2, 0), (1.0, 0.4, 1.0)), box((0, 1.7, 0), (0.7, 2.6, 0.7))]),
    "pipe_run": ((1, 0), pipe_parts()),
    "railing": ((1, 0), railing_parts()),
    "ramp": ((1, 2), ramp_parts()),
    "rock_wall": ((1, 0), rock_wall_parts()),
    "crate": ((1, 1), [box((0, 0.5, 0), (1.0, 1.0, 1.0))]),
    "barrel": ((1, 1), [cyl((0, 0.5, 0), 0.4, 1.0)]),
    "water_tank": ((2, 2), tank_parts()),
    "generator": ((2, 1), generator_parts()),
    "terminal": ((1, 1), terminal_parts()),
    "stairs": (STAIRS_CELLS, stairs_parts()),
}


def add_rock(s, parent, i, part):
    # A ("rock", pos, radii, height, taper, yaw, points) part: hull collider and low-poly mesh.
    _, pos, radii, height, taper, yaw, points = part
    s.node("Shape%d" % i, "CollisionShape3D", parent, [("transform", xform(pos)), ("shape", convex_shape(s, points))])
    s.node("Mesh%d" % i, "MeshInstance3D", parent,
           mesh_props(black_rock_mesh(s, taper, ROCK_SEGMENTS), rock_mesh_xform(pos, radii, height, yaw)))


def piece_path(name):
    return "%s/kit_%s.tscn" % (KIT_RES, name)


def pascal(name):
    return "".join(w.capitalize() for w in name.split("_"))


def build_piece(name, footprint, parts):
    s = Scene()
    root = "Kit" + pascal(name)
    s.node(root, "StaticBody3D", props=[
        ("collision_mask", "0"),
        ("metadata/kit_piece", '"%s"' % name),
        ("metadata/footprint_cells", v2i(footprint)),
    ])
    for i, part in enumerate(parts):
        kind, center, size, basis = part[:4]
        if kind == "box":
            shape, mesh = box_shape(s, size), black_box(s, size)
        elif kind == "cyl":
            shape, mesh = cylinder_shape(s, *size), black_cylinder(s, *size)
        elif kind == "rock":
            add_rock(s, ".", i, part)
            continue
        else:  # ramp: convex wedge collider in piece space, prism mesh turned into place
            s.node("Shape%d" % i, "CollisionShape3D", ".", [("shape", convex_shape(s, part[4]))])
            s.node("Mesh%d" % i, "MeshInstance3D", ".", mesh_props(black_prism(s, size, 0), xform(center, basis)))
            continue
        s.node("Shape%d" % i, "CollisionShape3D", ".", [("transform", xform(center, basis)), ("shape", shape)])
        s.node("Mesh%d" % i, "MeshInstance3D", ".", mesh_props(mesh, xform(center, basis)))
    return s


OBJECTIVE_DIR = "scenes/levels/objectives"
OBJECTIVE_RES = "res://" + OBJECTIVE_DIR
DOOR_SLAB_T = 0.2
EXIT_ZONE_SIZE = (4.0, 3.0, 4.0)
KEYCARD_CASE = (0.5, 0.5, 0.3)
PICKUP_LAYER_BIT = 1 << 3  # physics layer 4, pickups


def build_locked_exit():
    # Fills a doorway's clear opening up to the lintel. Sits on the socket, like the doorway.
    s = Scene()
    size = (DOOR_CLEAR_M, DOOR_HEAD_M, DOOR_SLAB_T)
    s.node("LockedExit", "AnimatableBody3D", props=[
        ("collision_mask", "0"),
        ("script", s.ext("Script", "res://scripts/levels/locked_exit.gd")),
    ])
    center = xform((0, DOOR_HEAD_M / 2, 0))
    s.node("Shape0", "CollisionShape3D", ".", [("transform", center), ("shape", box_shape(s, size))])
    s.node("Mesh0", "MeshInstance3D", ".", mesh_props(black_box(s, size), center))
    return s


def build_exit_zone():
    s = Scene()
    s.node("ExitZone", "Area3D", props=[("script", s.ext("Script", "res://scripts/levels/exit_zone.gd"))])
    s.node("CollisionShape3D", "CollisionShape3D", ".", [
        ("transform", xform((0, EXIT_ZONE_SIZE[1] / 2, 0))),
        ("shape", s.sub("BoxShape3D", [("size", v3(EXIT_ZONE_SIZE))]))])
    return s


def build_interact_point():
    # Shape and prompt are built by the script from data/levels.json.
    s = Scene()
    s.node("InteractPoint", "Area3D", props=[("script", s.ext("Script", "res://scripts/levels/interact_point.gd"))])
    return s


def build_keycard():
    # A card reader on a short post: physics layer 4 and group "pickup" like Agent 3's pickups, so
    # the pulse paints it in the pickup colour; the case reaches the 0.3 m ray height.
    s = Scene()
    s.node("Keycard", "StaticBody3D", props=[
        ("collision_layer", str(PICKUP_LAYER_BIT)),
        ("collision_mask", "0"),
        ("script", s.ext("Script", "res://scripts/levels/keycard.gd")),
    ], groups=("pickup",))
    center = xform((0, KEYCARD_CASE[1] / 2, 0))
    s.node("CollisionShape3D", "CollisionShape3D", ".", [("transform", center), ("shape", box_shape(s, KEYCARD_CASE))])
    s.node("Body", "MeshInstance3D", ".", mesh_props(black_box(s, KEYCARD_CASE), center))
    return s


OBJECTIVES = {"locked_exit": build_locked_exit, "exit_zone": build_exit_zone, "interact_point": build_interact_point,
              "keycard": build_keycard}


def objective_path(name):
    return "%s/%s.tscn" % (OBJECTIVE_RES, name)


def main():
    for name, (footprint, parts) in PIECES.items():
        build_piece(name, footprint, parts).write(os.path.join(KIT_DIR, "kit_%s.tscn" % name))
    for name, build in OBJECTIVES.items():
        build().write(os.path.join(OBJECTIVE_DIR, "%s.tscn" % name))
    print("kit pieces", len(PIECES), "objective scenes", len(OBJECTIVES))


if __name__ == "__main__":
    sys.exit(main())
