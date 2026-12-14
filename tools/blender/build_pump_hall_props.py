# Builds the Pump halls generator and water tank in Blender from the kit's own sizes
# (tools/gen_kit.py PIECES), so the lit-layer model and the grey-box collider always match.
#
# Usage (from the project root; Blender 4.x on PATH):
#   blender --background --python tools/blender/build_pump_hall_props.py -- \
#       --out assets/models/pump_halls/pump_hall_props.blend [--pieces generator water_tank]
# then export each collection:
#   blender --background assets/models/pump_halls/pump_hall_props.blend \
#       --python tools/blender/xeno_export.py -- --collection prop_generator \
#       --out assets/models/pump_halls/prop_generator.glb
#
# Each piece becomes a collection "prop_<piece>" holding:
#   prop_<piece>                 one joined visual mesh, origin at the bottom centre (Godot's origin)
#   prop_<piece>_hull<N>-convcolonly   one convex collider per kit part (Godot builds a StaticBody3D
#                                      with a ConvexPolygonShape3D from each on import)
# A plain material per piece stands in for lit-layer art (Pump halls: blue tanks, grey machines).
# This is a starting block-out to model over, not final art.
import argparse
import os
import sys

TOOLS_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, TOOLS_DIR)
from gen_kit import PIECES  # noqa: E402  (pure Python; works in Blender's interpreter)

DEFAULT_PIECES = ("generator", "water_tank")
CYLINDER_VERTICES = 24
COLOURS = {"generator": (0.32, 0.33, 0.35, 1.0), "water_tank": (0.10, 0.28, 0.55, 1.0)}
DEFAULT_COLOUR = (0.4, 0.4, 0.4, 1.0)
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
    return None


def parse_args(argv):
    args = argv[argv.index("--") + 1:] if "--" in argv else []
    p = argparse.ArgumentParser(prog="build_pump_hall_props.py")
    p.add_argument("--out", required=True, help="path of the .blend to save")
    p.add_argument("--pieces", nargs="*", default=list(DEFAULT_PIECES))
    return p.parse_args(args)


def build_piece(bpy, mathutils, name):
    _, parts = PIECES[name]
    collection = bpy.data.collections.new("prop_" + name)
    bpy.context.scene.collection.children.link(collection)
    material = bpy.data.materials.new("mat_" + name)
    material.diffuse_color = COLOURS.get(name, DEFAULT_COLOUR)
    visuals = []
    for i, part in enumerate(parts):
        dims = part_dimensions(part)
        if dims is None:
            print("build_pump_hall_props: skipping %s part %d (%s)" % (name, i, part[0]))
            continue
        if part[0] == "box":
            bpy.ops.mesh.primitive_cube_add(size=1.0)
        else:
            bpy.ops.mesh.primitive_cylinder_add(vertices=CYLINDER_VERTICES, radius=0.5, depth=1.0)
        obj = bpy.context.active_object
        for coll in obj.users_collection:
            coll.objects.unlink(obj)
        collection.objects.link(obj)
        rot = mathutils.Matrix(to_blender_basis(part[3])).to_4x4()
        obj.matrix_world = mathutils.Matrix.Translation(to_blender_vec(part[1])) @ rot @ mathutils.Matrix.Diagonal((*dims, 1.0))
        bpy.ops.object.select_all(action="DESELECT")
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
        # The collider keeps this object; the visual copy gets the material and is joined below.
        visual = obj.copy()
        visual.data = obj.data.copy()
        collection.objects.link(visual)
        visual.data.materials.append(material)
        visuals.append(visual)
        obj.name = "prop_%s_hull%d-convcolonly" % (name, i)
    bpy.ops.object.select_all(action="DESELECT")
    for v in visuals:
        v.select_set(True)
    bpy.context.view_layer.objects.active = visuals[0]
    bpy.ops.object.join()
    joined = bpy.context.active_object
    joined.name = "prop_" + name
    # Origin at the piece origin (bottom centre), like the kit piece in Godot.
    bpy.context.scene.cursor.location = (0.0, 0.0, 0.0)
    bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
    return collection


def main():
    import bpy
    import mathutils

    opts = parse_args(sys.argv)
    unknown = [p for p in opts.pieces if p not in PIECES]
    if unknown:
        print("build_pump_hall_props: unknown pieces %s (kit: %s)" % (unknown, ", ".join(PIECES)))
        return 1
    bpy.ops.wm.read_factory_settings(use_empty=True)
    units = bpy.context.scene.unit_settings
    units.system = "METRIC"
    units.scale_length = 1.0
    for name in opts.pieces:
        build_piece(bpy, mathutils, name)
        print("build_pump_hall_props: built prop_%s" % name)
    os.makedirs(os.path.dirname(os.path.abspath(opts.out)), exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(opts.out))
    print("build_pump_hall_props: saved %s" % opts.out)
    return 0


if __name__ == "__main__":
    sys.exit(main())
