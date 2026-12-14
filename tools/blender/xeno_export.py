# Exports one Blender collection to a glTF binary (.glb) that Godot imports cleanly.
#
# Usage (from the project root; Blender 4.x on PATH):
#   blender --background path/to/file.blend --python tools/blender/xeno_export.py -- \
#       --collection prop_generator --out assets/models/pump_halls/prop_generator.glb \
#       [--max-tris 2000] [--no-collision]
#
# What it does, in order (the .blend file on disk is never changed; it works on the loaded copy):
#  1. Checks the scene is metric at unit scale 1.0, so 1 Blender unit = 1 m = 1 Godot unit.
#  2. Gathers every object in the collection and its child collections.
#  3. Checks names: snake_case, and only Godot import suffixes after a dash (docs/11-asset-pipeline.md):
#       -col (mesh + trimesh collider), -colonly (trimesh collider only), -convcol / -convcolonly
#       (convex), -navmesh, -noimp. Level art needs at least one collider unless --no-collision.
#  4. Applies rotation and scale to every mesh (location stays, so origins stay where they are).
#  5. Counts the triangles Godot will draw (colliders and -noimp excluded) against --max-tris
#     (props 2,000; characters 10,000).
#  6. Warns if the collection does not stand on Z = 0 or is far off centre (props: origin at the
#     bottom centre).
#  7. Exports only those objects as GLB with +Y up (glTF converts Blender's Z-up; Blender +Y becomes
#     Godot -Z, the forward direction), modifiers applied, no cameras or lights.
# Exit code 1 and a list of problems if any check fails; nothing is written then.
import argparse
import re
import sys

SUFFIXES = ("col", "colonly", "convcol", "convcolonly", "navmesh", "noimp")
COLLIDER_SUFFIXES = ("col", "colonly", "convcol", "convcolonly")
NOT_DRAWN_SUFFIXES = ("colonly", "convcolonly", "noimp")
NAME_RE = re.compile(r"^[a-z0-9_.]+(-(%s))?$" % "|".join(SUFFIXES))
UNIT_TOLERANCE = 1e-6
TRANSFORM_TOLERANCE = 1e-4
FLOOR_TOLERANCE_M = 0.01
CENTRE_TOLERANCE_M = 0.25
DEFAULT_MAX_TRIS = 2000


def parse_args(argv):
    args = argv[argv.index("--") + 1:] if "--" in argv else []
    p = argparse.ArgumentParser(prog="xeno_export.py")
    p.add_argument("--collection", required=True)
    p.add_argument("--out", required=True, help="path of the .glb to write")
    p.add_argument("--max-tris", type=int, default=DEFAULT_MAX_TRIS)
    p.add_argument("--no-collision", action="store_true", help="allow a collection with no collider")
    return p.parse_args(args)


def suffix_of(name):
    # Blender adds ".001" to duplicate names; Godot ignores it, so do we.
    base = re.sub(r"\.\d{3}$", "", name)
    return base.rsplit("-", 1)[1] if "-" in base else ""


def check_name(name):
    base = re.sub(r"\.\d{3}$", "", name)
    if not NAME_RE.match(base):
        return "%s: use snake_case and only the Godot suffixes -%s" % (name, ", -".join(SUFFIXES))
    return None


def gather(collection):
    objs = list(collection.objects)
    for child in collection.children:
        objs += gather(child)
    return objs


def main():
    import bpy  # only inside Blender

    opts = parse_args(sys.argv)
    problems, warnings = [], []
    units = bpy.context.scene.unit_settings
    if units.system != "METRIC" or abs(units.scale_length - 1.0) > UNIT_TOLERANCE:
        problems.append("scene units must be Metric with Unit Scale 1.0 (now %s, %s)" % (units.system, units.scale_length))

    collection = bpy.data.collections.get(opts.collection)
    if collection is None:
        print("xeno_export: no collection named %s" % opts.collection)
        return 1
    objs = gather(collection)
    if not objs:
        problems.append("collection %s is empty" % opts.collection)

    for obj in objs:
        bad = check_name(obj.name)
        if bad:
            problems.append(bad)
    if not opts.no_collision and not any(suffix_of(o.name) in COLLIDER_SUFFIXES for o in objs):
        problems.append("no collider: name a simple hull <name>-convcolonly (or pass --no-collision)")

    bpy.ops.object.select_all(action="DESELECT")
    meshes = [o for o in objs if o.type == "MESH"]
    for obj in meshes:
        rot_or_scale = any(abs(r) > TRANSFORM_TOLERANCE for r in obj.rotation_euler) or \
            any(abs(s - 1.0) > TRANSFORM_TOLERANCE for s in obj.scale)
        if rot_or_scale:
            obj.select_set(True)
    if any(o.select_get() for o in meshes):
        bpy.context.view_layer.objects.active = next(o for o in meshes if o.select_get())
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
        print("xeno_export: applied rotation and scale")

    depsgraph = bpy.context.evaluated_depsgraph_get()
    tris = 0
    lows, xs, ys = [], [], []
    for obj in meshes:
        evaluated = obj.evaluated_get(depsgraph)
        mesh = evaluated.to_mesh()
        mesh.calc_loop_triangles()
        if suffix_of(obj.name) not in NOT_DRAWN_SUFFIXES:
            tris += len(mesh.loop_triangles)
        world = [obj.matrix_world @ v.co for v in mesh.vertices]
        lows += [v.z for v in world]
        xs += [v.x for v in world]
        ys += [v.y for v in world]
        evaluated.to_mesh_clear()
    if tris > opts.max_tris:
        problems.append("%d triangles drawn, budget %d" % (tris, opts.max_tris))
    if lows and abs(min(lows)) > FLOOR_TOLERANCE_M:
        warnings.append("lowest point is at Z = %.3f m, not on the floor (Z = 0)" % min(lows))
    if xs and (abs((min(xs) + max(xs)) / 2) > CENTRE_TOLERANCE_M or abs((min(ys) + max(ys)) / 2) > CENTRE_TOLERANCE_M):
        warnings.append("bounds centre is off the origin; props should have their origin at the bottom centre")

    for w in warnings:
        print("xeno_export: warning: " + w)
    if problems:
        for p in problems:
            print("xeno_export: ERROR: " + p)
        return 1

    bpy.ops.object.select_all(action="DESELECT")
    for obj in objs:
        obj.select_set(True)
    bpy.ops.export_scene.gltf(
        filepath=opts.out,
        export_format="GLB",
        use_selection=True,
        export_yup=True,
        export_apply=True,
        export_cameras=False,
        export_lights=False,
        export_extras=True,
    )
    print("xeno_export: wrote %s (%d objects, %d triangles)" % (opts.out, len(objs), tris))
    return 0


if __name__ == "__main__":
    sys.exit(main())
