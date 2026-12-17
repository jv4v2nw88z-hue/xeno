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
import math
import os
import random
import sys

from gen_common import (GRID_MATERIAL, IDENTITY, Scene, black_box, black_cylinder, black_prism, black_rock_mesh,
                        box_shape, convex_shape, cylinder_shape, mat_mul, mat_vec, mesh_props, rock_mesh_xform,
                        rock_points, rot_x, rot_y, rot_z, v2, v2i, v3, xform)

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
    slope = math.degrees(math.atan2(rise, run))
    grid = ("grid", (0, rise / 2 + RAMP_GRID_LIFT_M, 0), (width, math.hypot(run, rise)), rot_x(slope))
    return [("ramp", (0, rise / 2, 0), (run, rise, width), rot_y(-90), points), grid]


# The ramp's slope carries its own floor grid (the floor's grid stays at y 0), this far above the
# slope so it never fights the floor grid at the foot.
RAMP_GRID_LIFT_M = 0.02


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

# A cave doorway: the station doorway's walls (run up to the opening) and lintel, with rocks in
# place of its jambs, against
# the room side (+Z) only (the room on the far side dresses its own side). Rocks stay at least
# ROCK_DOOR_CLEAR_M from the doorway's middle, so the 2 m opening stays clear (gen_rooms.py checks).
ROCK_DOOR_CLEAR_M = 1.1
ROCK_DOOR_ROCKS = ((1.55, 0.3, 0.3, 2.7, 0.4), (1.72, 0.22, 0.22, 2.2, 0.25))  # x, rx, rz, height, protrusion


def rock_doorway_parts():
    rng = random.Random(11)
    half = CELL_M * DOOR_CELLS / 2
    side = half - DOOR_CLEAR_M / 2
    lintel_h = WALL_H - DOOR_HEAD_M
    parts = [box((0, DOOR_HEAD_M + lintel_h / 2, 0), (DOOR_CLEAR_M, lintel_h, WALL_T))]
    for sign in (-1, 1):
        parts.append(box((sign * (half - side / 2), WALL_H / 2, 0), (side, WALL_H, WALL_T)))
    for sign in (-1, 1):
        for x, rx, rz, h, out in ROCK_DOOR_ROCKS:
            part = rock_against(rng, sign * x, out, (rx, rz), h)
            assert min(abs(p[0] + part[1][0]) for p in part[6]) >= ROCK_DOOR_CLEAR_M, "rock in the doorway"
            parts.append(part)
    return parts


def rock_wall_parts():
    # A wall cell for the cavern: the plain wall (so a sealed cave doorway is as closed as any
    # other) with two rocks against its room side, ROCK_WALL_PROTRUSION_M proud of the wall face.
    rng = random.Random(7)
    parts = wall_parts()
    for x, rx, rz, h in ((-0.45, 0.5, 0.24, 2.8), (0.5, 0.4, 0.22, 2.3)):
        parts.append(rock_against(rng, x, ROCK_WALL_PROTRUSION_M, (rx, rz), h))
    return parts


def tank_parts():
    # Blue water tank (Pump halls) on four steel legs: the 0.3 m rays pass under the tank and paint
    # four leg posts, a drain pipe and the ladder rails; the higher ones paint the round tank, with
    # the outlet pipe and the ladder's rungs (on the 0.9 m and 1.5 m heights) standing off it.
    parts = [box((0, 0.075, 0), (3.6, 0.15, 3.6))]
    for x in (-1.0, 1.0):
        for z in (-1.0, 1.0):
            parts.append(box((x, 0.375, z), (0.25, 0.45, 0.25)))
    parts += [
        cyl((0, 1.8, 0), 1.5, 2.4),
        cyl((0, 2.3, 0), 1.56, 0.12),
        cyl((0, 3.1, 0), 0.4, 0.2),
        cyl((1.75, 0.9, 0), 0.15, 0.5, ALONG_X),
        cyl((1.85, 0.45, 0), 0.12, 0.6),
    ]
    for z in (-0.25, 0.25):
        parts.append(box((-1.62, 1.675, z), (0.08, 3.05, 0.08)))
    for y in (RAY_HEIGHTS_M[1], RAY_HEIGHTS_M[2], 2.1, 2.7):
        parts.append(box((-1.62, y, 0), (0.08, 0.05, 0.5)))
    return parts


def generator_parts():
    # Diesel generator on a skid: a stepped engine block (the 1.5 m rays paint only the narrower
    # cover), a radiator with a round fan shroud on the +X end, an alternator drum on the -X end, an
    # exhaust stack, a fuel tank on the +Z side under the 0.3 m rays, and the control panel on the
    # -Z side, where the floor puts the "restore power" interact point.
    return [
        box((0, 0.1, 0), (3.6, 0.2, 1.8)),
        box((-0.4, 0.7, 0), (2.2, 1.0, 1.2)),
        box((-0.5, 1.425, 0), (1.6, 0.45, 0.8)),
        box((1.2, 1.1, 0), (0.4, 1.8, 1.6)),
        cyl((1.55, 1.1, 0), 0.6, 0.3, ALONG_X),
        cyl((-1.625, 0.75, 0), 0.45, 0.25, ALONG_X),
        cyl((-1.3, 1.4, 0.72), 0.15, 2.4),
        box((-0.2, 0.45, 0.72), (1.4, 0.5, 0.24)),
        box((-0.4, 0.8, -0.8), (0.8, 1.2, 0.2)),
    ]


# Props for Acts 2 to 4, in the same style: a few simple shapes whose outline at the pulse's ray
# heights says what the thing is. Placeholders to place in rooms and model over in Blender.
def lockers_parts():
    # Crew quarters: a bank of lockers on the -Z side and a bench in front; the 0.3 m rays paint
    # the bench legs, the 0.9 m and 1.5 m ones the locker fronts.
    parts = [box((x, 1.0, -0.55), (0.58, 2.0, 0.5)) for x in (-0.6, 0.0, 0.6)]
    parts.append(box((0, 0.45, 0.27), (1.6, 0.08, 0.35)))
    parts += [box((x, 0.205, 0.27), (0.08, 0.41, 0.25)) for x in (-0.7, 0.7)]
    return parts


def bunk_parts():
    # Crew quarters: a two-high bunk along X. Four posts, a lower and an upper bed; the 0.9 m rays
    # pass between the beds and paint only the posts, so it reads as a frame, not a block.
    parts = [box((x, 0.9, z), (0.08, 1.8, 0.08)) for x in (-0.95, 0.95) for z in (-0.42, 0.42)]
    parts.append(box((0, 0.45, 0), (1.9, 0.2, 0.85)))
    parts.append(box((0, RAY_HEIGHTS_M[2] - 0.05, 0), (1.9, 0.2, 0.85)))
    return parts


def lab_bench_parts():
    # Survey labs: a bench top on the 0.9 m ray height, a cabinet under one end, two legs under
    # the other, and an upright screen at the back on the 1.5 m height.
    return [
        box((0, RAY_HEIGHTS_M[1], 0), (1.9, 0.08, 0.8)),
        box((-0.55, 0.43, 0), (0.75, 0.86, 0.75)),
        box((0.85, 0.43, -0.32), (0.08, 0.86, 0.08)),
        box((0.85, 0.43, 0.32), (0.08, 0.86, 0.08)),
        box((0.3, 1.35, -0.3), (0.6, 0.5, 0.06)),
        cyl((-0.5, 1.09, 0.1), 0.08, 0.3),
    ]


def server_racks_parts():
    # Survey labs: two tall racks with a gap between them and a cable tray on top.
    return [
        box((-0.45, 1.0, -0.4), (0.8, 2.0, 1.0)),
        box((0.45, 1.0, -0.4), (0.8, 2.0, 1.0)),
        box((0, 2.15, -0.4), (1.8, 0.1, 0.3)),
    ]


def boulder_parts():
    # The cavern: a free-standing boulder of two rough rocks (the cave rooms' rock hulls), so its
    # outline is ragged at every ray height.
    rng = random.Random(11)
    return [rock(rng, (-0.15, 0, 0.1), (0.85, 0.7), 1.3, 0.55), rock(rng, (0.5, 0, -0.35), (0.45, 0.4), 0.8)]


def stalagmite_parts():
    # The cavern: a column that narrows as it rises, three stacked drums.
    return [cyl((0, 0.4, 0), 0.5, 0.8), cyl((0, 1.2, 0), 0.35, 0.8), cyl((0, 2.0, 0), 0.2, 0.8)]


def pump_parts():
    # Pump halls: a centrifugal pump on a skid. The 0.3 m rays paint the motor drum and the round
    # pump casing (two curves of different sizes), the 0.9 m ones the casing and the flange box,
    # the 1.5 m ones only the riser pipe, so it reads as a short machine with a pipe going up.
    return [
        box((0, 0.1, 0), (1.7, 0.2, 1.0)),
        cyl((-0.35, 0.58, 0), 0.36, 0.9, ALONG_X),
        cyl((0.45, 0.6, 0), 0.48, 0.5, ALONG_Z),
        box((0.45, 1.05, 0), (0.36, 0.2, 0.36)),
        cyl((0.45, 1.5, 0), 0.13, 0.8),
        box((-0.85, 0.65, 0), (0.06, 0.5, 0.5)),
    ]


def table_parts():
    # Crew quarters: a mess table with a bench on each long side. The 0.3 m rays paint the two
    # bench seats either side of the table legs, the 0.9 m ones the table top.
    parts = [box((0, RAY_HEIGHTS_M[1], 0), (1.8, 0.08, 0.8))]
    parts += [box((x, 0.43, z), (0.08, 0.86, 0.08)) for x in (-0.8, 0.8) for z in (-0.32, 0.32)]
    for z in (-0.72, 0.72):
        parts.append(box((0, RAY_HEIGHTS_M[0], z), (1.7, 0.08, 0.3)))
        parts += [box((x, 0.13, z), (0.08, 0.26, 0.24)) for x in (-0.7, 0.7)]
    return parts


def crew_body_parts():
    # A fallen crew member, lying along X (head to +X). Every part is 0.34 m tall so the 0.3 m
    # rays paint the whole outline (torso, head, legs, one flung arm) and nothing higher sees it.
    h = 0.34
    return [
        box((0, h / 2, 0), (0.6, h, 0.42)),
        cyl((0.48, h / 2, 0.02), 0.13, h),
        box((-0.62, h / 2, -0.11), (0.72, h, 0.15)),
        box((-0.6, h / 2, 0.13), (0.7, h, 0.15), rot_y(-10)),
        box((0.2, h / 2, 0.38), (0.5, h, 0.12), rot_y(-35)),
        box((0.05, h / 2, -0.3), (0.42, h, 0.12), rot_y(20)),
    ]


def lidar_rig_parts():
    # Survey labs and the cavern: a survey scanner on a tripod, its case on the floor beside it.
    # The 0.3 m rays paint the case and three leg feet, the 0.9 m ones the mast, the 1.5 m ones
    # the scanner head.
    parts = [cyl((0, 0.75, 0), 0.06, 1.5), box((0, RAY_HEIGHTS_M[2], 0), (0.4, 0.26, 0.32)),
             cyl((0, RAY_HEIGHTS_M[2], -0.2), 0.1, 0.12, ALONG_Z), box((0.55, 0.18, 0.35), (0.55, 0.36, 0.36))]
    for yaw in (0, 120, 240):
        foot = mat_vec(rot_y(yaw), (0.42, 0, 0))
        parts.append(box((foot[0] / 2, 0.36, foot[2] / 2), (0.05, 0.75, 0.05), mat_mul(rot_y(yaw), rot_z(29))))
    return parts


def specimen_tank_parts():
    # Survey labs: a tall round specimen tank (glass, but the lidar sees glass as solid) on a square
    # plinth, a cap on top and two feed pipes up its side. The plinth fills the 0.3 m rays, the
    # tank the 0.9 m and 1.5 m ones, with the pipes standing off it.
    return [
        box((0, 0.15, 0), (1.5, 0.3, 1.5)),
        cyl((0, 1.3, 0), 0.6, 2.0),
        cyl((0, 2.4, 0), 0.68, 0.2),
        cyl((0.72, 1.2, 0.2), 0.06, 1.8),
        cyl((0.72, 1.2, -0.2), 0.06, 1.8),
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
    "rock_doorway": ((DOOR_CELLS, 0), rock_doorway_parts()),
    "crate": ((1, 1), [box((0, 0.5, 0), (1.0, 1.0, 1.0))]),
    "barrel": ((1, 1), [cyl((0, 0.5, 0), 0.4, 1.0)]),
    "water_tank": ((2, 2), tank_parts()),
    "generator": ((2, 1), generator_parts()),
    "terminal": ((1, 1), terminal_parts()),
    "stairs": (STAIRS_CELLS, stairs_parts()),
    "lockers": ((1, 1), lockers_parts()),
    "bunk": ((1, 1), bunk_parts()),
    "lab_bench": ((1, 1), lab_bench_parts()),
    "server_racks": ((1, 1), server_racks_parts()),
    "boulder": ((1, 1), boulder_parts()),
    "stalagmite": ((1, 1), stalagmite_parts()),
    "pump": ((1, 1), pump_parts()),
    "table": ((1, 1), table_parts()),
    "crew_body": ((1, 1), crew_body_parts()),
    # Act variants of the body (tools/gen_dressing.py picks one per act, data/levels.json
    # dressing.bodies): the same collider, a different Meshy model.
    "crew_body_quarters": ((1, 1), crew_body_parts()),
    "crew_body_survey": ((1, 1), crew_body_parts()),
    "lidar_rig": ((1, 1), lidar_rig_parts()),
    "specimen_tank": ((1, 1), specimen_tank_parts()),
}


def add_rock(s, parent, i, part, draw=True):
    # A ("rock", pos, radii, height, taper, yaw, points) part: hull collider and low-poly mesh (no
    # mesh with draw false, for a piece drawn by its Blender model).
    _, pos, radii, height, taper, yaw, points = part
    s.node("Shape%d" % i, "CollisionShape3D", parent, [("transform", xform(pos)), ("shape", convex_shape(s, points))])
    if not draw:
        return
    s.node("Mesh%d" % i, "MeshInstance3D", parent,
           mesh_props(black_rock_mesh(s, taper, ROCK_SEGMENTS), rock_mesh_xform(pos, radii, height, yaw)))


def piece_path(name):
    return "%s/kit_%s.tscn" % (KIT_RES, name)


def pascal(name):
    return "".join(w.capitalize() for w in name.split("_"))


# Modelled props (tools/blender/build_pump_hall_props.py, then tools/glb_to_mesh.gd): when a piece
# has a mesh here, one MeshInstance3D "Model" draws it (black, render layer 2, like every kit mesh)
# in place of the parts' boxes and drums. The colliders are always the parts: the pulse paints those.
MODEL_DIR = "assets/models/props"
SENSOR_BLACK = "res://assets/materials/sensor_black.tres"


def model_path(name):
    path = "%s/prop_%s.tres" % (MODEL_DIR, name)
    return path if os.path.exists(path) else None


# Pieces a scan ray stands on above the floor: they join GroundRay.RAISED_GROUP, so rays over them
# look down for lower ground (scripts/lidar/ground_ray.gd).
RAISED_GROUP = "raised_ground"
RAISED_PIECES = ("ramp",)


def build_piece(name, footprint, parts):
    s = Scene()
    model = model_path(name)
    root = "Kit" + pascal(name)
    s.node(root, "StaticBody3D", props=[
        ("collision_mask", "0"),
        ("metadata/kit_piece", '"%s"' % name),
        ("metadata/footprint_cells", v2i(footprint)),
    ], groups=[RAISED_GROUP] if name in RAISED_PIECES else None)
    for i, part in enumerate(parts):
        kind, center, size, basis = part[:4]
        if kind == "box":
            shape, mesh = box_shape(s, size), (black_box(s, size) if model is None else None)
        elif kind == "cyl":
            shape, mesh = cylinder_shape(s, *size), (black_cylinder(s, *size) if model is None else None)
        elif kind == "rock":
            add_rock(s, ".", i, part, draw=model is None)
            continue
        elif kind == "grid":  # a floor grid on a walkable slope (seen layer, no collider)
            mesh = s.sub("PlaneMesh", [("material", s.ext("ShaderMaterial", GRID_MATERIAL)), ("size", v2(size))])
            s.node("Grid%d" % i, "MeshInstance3D", ".", [("transform", xform(center, basis)), ("cast_shadow", "0"), ("mesh", mesh)])
            continue
        else:  # ramp: convex wedge collider in piece space, prism mesh turned into place
            s.node("Shape%d" % i, "CollisionShape3D", ".", [("shape", convex_shape(s, part[4]))])
            if model is None:
                s.node("Mesh%d" % i, "MeshInstance3D", ".", mesh_props(black_prism(s, size, 0), xform(center, basis)))
            continue
        s.node("Shape%d" % i, "CollisionShape3D", ".", [("transform", xform(center, basis)), ("shape", shape)])
        if model is None:
            s.node("Mesh%d" % i, "MeshInstance3D", ".", mesh_props(mesh, xform(center, basis)))
    if model is not None:
        props = mesh_props(s.ext("ArrayMesh", "res://" + model), xform((0, 0, 0)))
        props.append(("material_override", s.ext("StandardMaterial3D", SENSOR_BLACK)))
        s.node("Model", "MeshInstance3D", ".", props)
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
