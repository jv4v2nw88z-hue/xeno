# Fixes a Meshy model's pose before tools/blender/meshy_prepare.py (docs/meshy-workflow.md), headless.
# Meshy's text to 3D makes people upright and sometimes one object where a pair was asked for:
#   pair        place a copy of the model beside it (+X, 8 % gap): one server rack -> the pair
#   rotx90      tip it forward onto its face (an upright figure -> lying face-down)
#   rotxm90     tip it back (an upright figure -> lying on its back)
#   roty90      roll it onto its side (a crouched figure -> curled on its side)
#   flat=R      scale the height alone so height = R x the longest side (bodies under the low
#               crew_body collider, 0.34 / 1.59 = 0.214; the top-down camera never sees the height)
# Usage: blender --background --factory-startup --python tools/blender/meshy_pose_fix.py -- \
#            <in.glb> <out.glb> <mode>[,<mode>...]
import bpy, sys, math
from mathutils import Matrix, Vector
a = sys.argv[sys.argv.index("--") + 1:]
src, out, modes = a[0], a[1], a[2].split(",")
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
def bbox():
    pts = [o.matrix_world @ Vector(c) for o in meshes for c in o.bound_box]
    return [min(p[i] for p in pts) for i in range(3)], [max(p[i] for p in pts) for i in range(3)]
def apply(m):
    for o in meshes:
        o.matrix_world = m @ o.matrix_world
for mode in modes:
    if mode == "pair":
        lo, hi = bbox(); w = hi[0] - lo[0]
        for o in list(meshes):
            d = o.copy(); d.data = o.data.copy(); bpy.context.collection.objects.link(d)
            d.matrix_world = Matrix.Translation((w * 1.08, 0, 0)) @ o.matrix_world
            meshes.append(d)
    elif mode.startswith("rot"):
        ang = {"rotx90": ("X", 90), "rotxm90": ("X", -90), "roty90": ("Y", 90)}[mode]
        bpy.context.view_layer.update(); apply(Matrix.Rotation(math.radians(ang[1]), 4, ang[0]))
    elif mode.startswith("flat="):
        bpy.context.view_layer.update(); lo, hi = bbox()
        length = max(hi[0] - lo[0], hi[1] - lo[1]); height = hi[2] - lo[2]
        s = min(1.0, float(mode[5:]) * length / height)
        apply(Matrix.Diagonal((1.0, 1.0, s, 1.0)))
        print("PREFIX flatten", round(s, 3))
bpy.context.view_layer.update()
for o in meshes:  # bake transforms so the non-uniform scale is in the vertices
    o.select_set(True)
bpy.context.view_layer.objects.active = meshes[0]
bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
print("PREFIX bbox", [round(v, 3) for v in bbox()[1]], [round(v, 3) for v in bbox()[0]])
bpy.ops.export_scene.gltf(filepath=out, export_format="GLB")
print("PREFIX done", modes, out)
