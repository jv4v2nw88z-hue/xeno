# Builds the kit props in Blender from the kit's own sizes (tools/gen_kit.py PIECES), so the
# lit-layer model and the collider the pulse paints always match, then (with --export-dir) exports
# one checked .glb per prop through tools/blender/xeno_export.py.
# Started as the Pump halls generator and water tank; now also the Acts 2 to 4 props.
#
# Usage (from the project root). Either Blender 4.x/5.x on PATH:
#   blender --background --python tools/blender/build_pump_hall_props.py -- \
#       --out build/props/props.blend [--pieces generator water_tank] [--export-dir build/props]
# or the bpy module from PyPI (pip install bpy, Python 3.13 for bpy 5.3) with no Blender install:
#   python tools/blender/build_pump_hall_props.py -- --out build/props/props.blend --export-dir build/props
# then turn the .glb files into text meshes for the kit (no Git LFS needed):
#   godot --headless --path . -s tools/glb_to_mesh.gd -- build/props assets/models/props
#   python -B tools/gen_kit.py
#
# Each piece becomes a collection "prop_<piece>" holding:
#   prop_<piece>                 one joined visual mesh, origin at the bottom centre (Godot's origin):
#                                the kit parts with bevelled edges, plus visual-only details
#                                (DETAILS below) that the pulse never sees
#   prop_<piece>_hull<N>-convcolonly   one convex collider per kit part (Godot builds a StaticBody3D
#                                      with a ConvexPolygonShape3D from each on import)
# A plain material per piece stands in for lit-layer art (Pump halls: blue tanks, grey machines).
# Placeholder models to replace with real art; every one is our own (no licence to log).
import argparse
import os
import sys

TOOLS_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, TOOLS_DIR)
sys.path.insert(0, os.path.join(TOOLS_DIR, "blender"))
from gen_kit import ALONG_X, ALONG_Z, PIECES, RAY_HEIGHTS_M  # noqa: E402  (pure Python; works in Blender's interpreter)

DEFAULT_PIECES = ("generator", "water_tank")
ALL_PROPS = ("generator", "water_tank", "lockers", "bunk", "lab_bench", "server_racks", "boulder", "stalagmite",
             "pump", "table", "crew_body", "lidar_rig", "specimen_tank")
CYLINDER_VERTICES = 24
SMALL_CYLINDER_VERTICES = 12
SMALL_RADIUS_M = 0.2
BEVEL_M = 0.025
BEVEL_SEGMENTS = 1
COLOURS = {
    "generator": (0.32, 0.33, 0.35, 1.0), "water_tank": (0.10, 0.28, 0.55, 1.0),
    "lockers": (0.30, 0.38, 0.30, 1.0), "bunk": (0.35, 0.33, 0.30, 1.0),
    "lab_bench": (0.75, 0.76, 0.78, 1.0), "server_racks": (0.12, 0.12, 0.14, 1.0),
    "boulder": (0.22, 0.20, 0.18, 1.0), "stalagmite": (0.30, 0.27, 0.23, 1.0),
    "pump": (0.55, 0.20, 0.12, 1.0), "table": (0.45, 0.45, 0.42, 1.0),
    "crew_body": (0.62, 0.38, 0.12, 1.0), "lidar_rig": (0.85, 0.70, 0.10, 1.0),
    "specimen_tank": (0.20, 0.45, 0.40, 1.0),
}
DEFAULT_COLOUR = (0.4, 0.4, 0.4, 1.0)
# Rounder edges for natural shapes.
BEVELS = {"boulder": (0.04, 1), "stalagmite": (0.0, 0)}
IDENTITY = ((1, 0, 0), (0, 1, 0), (0, 0, 1))


def box(center, size, basis=IDENTITY):
    return ("box", center, size, basis)


def cyl(center, radius, height, basis=IDENTITY):
    return ("cyl", center, (radius, height), basis)


def cone(center, bottom_radius, top_radius, height):
    return ("cone", center, (bottom_radius, top_radius, height), IDENTITY)


# Visual-only details in Godot piece space (Y up, -Z is the panel side), same tuples as the kit.
# They sit inside the kit's footprint and never become colliders, so the pulse doesn't see them.
DETAILS = {
    "generator": (
        [box((x, 1.665, 0), (0.06, 0.03, 0.7)) for x in (-1.1, -0.8, -0.5, -0.2, 0.1)]
        + [cyl((x, 1.15, -0.91), 0.07, 0.03, ALONG_Z) for x in (-0.65, -0.4, -0.15)]
        + [box((-0.4, 0.7, -0.91), (0.12, 0.12, 0.03)), cyl((-1.3, 2.65, 0.72), 0.18, 0.1)]
        + [box((x, 0.25, z), (0.1, 0.1, 0.06)) for x in (-1.6, 1.6) for z in (-0.88, 0.88)]
    ),
    "water_tank": [
        cyl((0, 1.2, 0), 1.52, 0.03), cyl((0, 2.9, 0), 1.52, 0.03),
        cyl((1.97, 0.9, 0), 0.2, 0.04, ALONG_X), box((0.25, 3.22, 0), (0.3, 0.04, 0.04)),
    ],
    "lockers": [box((x, y, -0.295), (0.3, 0.02, 0.01)) for x in (-0.6, 0.0, 0.6) for y in (1.7, 1.75, 1.8)]
    + [box((x + 0.2, 1.0, -0.295), (0.03, 0.15, 0.02)) for x in (-0.6, 0.0, 0.6)],
    "bunk": [box((-0.7, 0.6, 0), (0.4, 0.1, 0.6)), box((-0.7, 1.55, 0), (0.4, 0.1, 0.6))],
    "lab_bench": [box((0.3, 0.95, 0.1), (0.45, 0.02, 0.15)), cyl((0.75, 1.0, 0.2), 0.04, 0.12),
                  cyl((0.65, 1.0, 0.25), 0.04, 0.12), box((0.3, 1.13, -0.3), (0.06, 0.06, 0.04))],
    "server_racks": [box((x, y, 0.105), (0.6, 0.02, 0.01)) for x in (-0.45, 0.45)
                     for y in (0.4, 0.7, 1.0, 1.3, 1.6)],
    "boulder": [],
    "pump": [cyl((-0.35, 0.58, 0), 0.38, 0.06, ALONG_X), cyl((0.45, 0.6, 0.27), 0.12, 0.08, ALONG_Z),
             box((-0.8, 0.95, 0), (0.1, 0.1, 0.3))],
    "table": [box((x, 0.95, z), (0.25, 0.02, 0.18)) for x in (-0.5, 0.4) for z in (-0.2, 0.15)],
    "crew_body": [box((0, 0.345, 0), (0.3, 0.01, 0.2))],
    "lidar_rig": [cyl((0, RAY_HEIGHTS_M[2] + 0.16, 0), 0.05, 0.06), box((0.55, 0.37, 0.35), (0.2, 0.02, 0.05))],
    "specimen_tank": [cyl((0, 0.7, 0), 0.62, 0.04), cyl((0, 1.9, 0), 0.62, 0.04)],
    "stalagmite": [],
}
# Pieces whose drawn shape replaces some kit parts: stalagmite drums become one tapering cone.
VISUAL_REPLACE = {
    "stalagmite": [cone((0, 1.2, 0), 0.55, 0.05, 2.4)],
}
# Godot is Y-up, Blender Z-up: a Godot point (x, y, z) is Blender (x, -z, y). glTF export with
# +Y up turns it back.
GODOT_TO_BLENDER = ((1, 0, 0), (0, 0, -1), (0, 1, 0))


def to_blender_vec(v):
    return tuple(sum(GODOT_TO_BLENDER[i][k] * v[k] for k in range(3)) for i in range(3))


def to_blender_basis(basis):
    # B = C * G * C^T, with C the axis swap above (orthonormal, so C^T is its inverse).
    c = GODOT_TO_BLENDER
    ct = tuple(tuple(c[j][i] for j in range(3)) for i in range(3))
    cg = tuple(tuple(sum(c[i][k] * basis[k][j] for k in range(3)) for j in range(3)) for i in range(3))
    return tuple(tuple(sum(cg[i][k] * ct[k][j] for k in range(3)) for j in range(3)) for i in range(3))


def part_dimensions(part):
    # Blender-local size of a kit part: Godot local X stays X, Godot Y (up) becomes Blender Z, Godot
    # Z becomes Blender -Y.
    kind, _, size = part[0], part[1], part[2]
    if kind == "box":
        return (size[0], size[2], size[1])
    if kind == "cyl":
        radius, height = size
        return (radius * 2, radius * 2, height)
    if kind in ("cone", "rock"):
        return (1.0, 1.0, 1.0)
    return None


def parse_args(argv):
    args = argv[argv.index("--") + 1:] if "--" in argv else []
    p = argparse.ArgumentParser(prog="build_pump_hall_props.py")
    p.add_argument("--out", required=True, help="path of the .blend to save")
    p.add_argument("--pieces", nargs="*", default=list(DEFAULT_PIECES))
    p.add_argument("--all", action="store_true", help="build every prop in ALL_PROPS")
    p.add_argument("--export-dir", default="", help="also export prop_<piece>.glb files here")
    return p.parse_args(args)


def add_part(bpy, mathutils, collection, part):
    """Adds one part as a mesh object with its transform applied; None for unknown kinds."""
    dims = part_dimensions(part)
    if dims is None:
        return None
    kind = part[0]
    if kind == "rock":
        return add_rock(bpy, collection, part)
    if kind == "box":
        bpy.ops.mesh.primitive_cube_add(size=1.0)
    elif kind == "cyl":
        verts = CYLINDER_VERTICES if part[2][0] > SMALL_RADIUS_M else SMALL_CYLINDER_VERTICES
        bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=0.5, depth=1.0)
    else:
        bottom, top, height = part[2]
        bpy.ops.mesh.primitive_cone_add(vertices=CYLINDER_VERTICES, radius1=bottom, radius2=top, depth=height)
    obj = bpy.context.active_object
    for coll in obj.users_collection:
        coll.objects.unlink(obj)
    collection.objects.link(obj)
    rot = mathutils.Matrix(to_blender_basis(part[3])).to_4x4()
    obj.matrix_world = mathutils.Matrix.Translation(to_blender_vec(part[1])) @ rot @ mathutils.Matrix.Diagonal((*dims, 1.0))
    select_only(bpy, obj)
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    return obj


def add_rock(bpy, collection, part):
    # A kit ("rock", pos, radii, height, taper, yaw, points) part: the convex hull of its points,
    # the same hull the kit's collider uses.
    import bmesh
    pos, points = part[1], part[6]
    mesh = bpy.data.meshes.new("rock")
    bm = bmesh.new()
    for p in points:
        bm.verts.new(to_blender_vec(tuple(p[k] + pos[k] for k in range(3))))
    bmesh.ops.convex_hull(bm, input=bm.verts)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new("rock", mesh)
    collection.objects.link(obj)
    select_only(bpy, obj)
    return obj


def select_only(bpy, obj):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj


def bevel(bpy, obj, width, segments):
    if width <= 0.0:
        return
    mod = obj.modifiers.new("bevel", "BEVEL")
    mod.width = width
    mod.segments = segments
    mod.limit_method = "ANGLE"
    select_only(bpy, obj)
    bpy.ops.object.modifier_apply(modifier=mod.name)


def build_piece(bpy, mathutils, name):
    _, parts = PIECES[name]
    collection = bpy.data.collections.new("prop_" + name)
    bpy.context.scene.collection.children.link(collection)
    material = bpy.data.materials.new("mat_" + name)
    colour = COLOURS.get(name, DEFAULT_COLOUR)
    material.diffuse_color = colour
    # glTF exports the Principled BSDF's base colour, not the viewport colour.
    if material.node_tree is None:
        material.use_nodes = True
    bsdf = material.node_tree.nodes.get("Principled BSDF")
    if bsdf is not None:
        bsdf.inputs["Base Color"].default_value = colour
    bevel_m, segments = BEVELS.get(name, (BEVEL_M, BEVEL_SEGMENTS))
    visuals = []
    for i, part in enumerate(parts):
        obj = add_part(bpy, mathutils, collection, part)
        if obj is None:
            print("build_pump_hall_props: skipping %s part %d (%s)" % (name, i, part[0]))
            continue
        if name not in VISUAL_REPLACE:
            # The collider keeps this object; the visual copy gets the material and is joined below.
            visual = obj.copy()
            visual.data = obj.data.copy()
            collection.objects.link(visual)
            if part[0] == "box":
                bevel(bpy, visual, min(bevel_m, min(part[2]) / 3), segments)
            visuals.append(visual)
        obj.name = "prop_%s_hull%d-convcolonly" % (name, i)
    for part in VISUAL_REPLACE.get(name, []) + list(DETAILS.get(name, [])):
        obj = add_part(bpy, mathutils, collection, part)
        if obj is not None:
            visuals.append(obj)
    for v in visuals:
        v.data.materials.clear()
        v.data.materials.append(material)
    bpy.ops.object.select_all(action="DESELECT")
    for v in visuals:
        v.select_set(True)
    bpy.context.view_layer.objects.active = visuals[0]
    if len(visuals) > 1:
        bpy.ops.object.join()
    joined = bpy.context.active_object
    joined.name = "prop_" + name
    joined.data.name = "prop_" + name
    # Origin at the piece origin (bottom centre), like the kit piece in Godot.
    bpy.context.scene.cursor.location = (0.0, 0.0, 0.0)
    bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
    return collection


def export_piece(name, out_dir):
    import xeno_export  # tools/blender/xeno_export.py, same checks as running it by hand

    out = os.path.join(os.path.abspath(out_dir), "prop_%s.glb" % name)
    saved = sys.argv
    sys.argv = ["xeno_export.py", "--", "--collection", "prop_" + name, "--out", out]
    try:
        return xeno_export.main()
    finally:
        sys.argv = saved


def main():
    import bpy
    import mathutils

    opts = parse_args(sys.argv)
    pieces = list(ALL_PROPS) if opts.all else opts.pieces
    unknown = [p for p in pieces if p not in PIECES]
    if unknown:
        print("build_pump_hall_props: unknown pieces %s (kit: %s)" % (unknown, ", ".join(PIECES)))
        return 1
    bpy.ops.wm.read_factory_settings(use_empty=True)
    units = bpy.context.scene.unit_settings
    units.system = "METRIC"
    units.scale_length = 1.0
    for name in pieces:
        build_piece(bpy, mathutils, name)
        print("build_pump_hall_props: built prop_%s" % name)
    os.makedirs(os.path.dirname(os.path.abspath(opts.out)), exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(opts.out))
    print("build_pump_hall_props: saved %s" % opts.out)
    failed = 0
    if opts.export_dir:
        os.makedirs(opts.export_dir, exist_ok=True)
        for name in pieces:
            failed += 1 if export_piece(name, opts.export_dir) else 0
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
