# Shared helpers for the level generators (gen_kit.py, gen_rooms.py, gen_pump_halls_01.py).
# Writes Godot 4 text scenes (.tscn, format 3). Not run on its own.
#
# Transform3D text is row-major: Transform3D(r0c0, r0c1, r0c2, r1c0, ..., origin.x, origin.y, origin.z),
# and a basis column is an axis, so rot_y(90) turns local +X into world -Z (Godot's Basis(UP, angle)).
import math
import os

# Physics layer 1 is "world"; render layer 2 is "unseen" (docs/decisions.md).
WORLD_LAYER = 1
UNSEEN_RENDER_LAYERS = 2
BLACK_MATERIAL = "res://assets/materials/sensor_black.tres"
GRID_MATERIAL = "res://assets/materials/sensor_grid.tres"
IDENTITY = ((1, 0, 0), (0, 1, 0), (0, 0, 1))


def f(v):
    s = ("%.4f" % v).rstrip("0").rstrip(".")
    return "0" if s in ("-0", "") else s


def v3(t):
    return "Vector3(%s, %s, %s)" % tuple(f(x) for x in t)


def v2(t):
    return "Vector2(%s, %s)" % tuple(f(x) for x in t)


def v2i(t):
    return "Vector2i(%d, %d)" % tuple(t)


def rot_x(deg):
    c, s = math.cos(math.radians(deg)), math.sin(math.radians(deg))
    return ((1, 0, 0), (0, c, -s), (0, s, c))


def rot_y(deg):
    c, s = math.cos(math.radians(deg)), math.sin(math.radians(deg))
    return ((c, 0, s), (0, 1, 0), (-s, 0, c))


def rot_z(deg):
    c, s = math.cos(math.radians(deg)), math.sin(math.radians(deg))
    return ((c, -s, 0), (s, c, 0), (0, 0, 1))


def mat_mul(a, b):
    return tuple(tuple(sum(a[i][k] * b[k][j] for k in range(3)) for j in range(3)) for i in range(3))


def mat_vec(m, v):
    return tuple(sum(m[i][k] * v[k] for k in range(3)) for i in range(3))


def snap(v):
    # Removes float noise (cos 90 = 6e-17) so rotated grids stay exact in the text.
    r = round(v, 4)
    return 0.0 if r == 0 else r


def xform(pos, basis=IDENTITY):
    rows = [snap(basis[i][j]) for i in range(3) for j in range(3)]
    return "Transform3D(%s)" % ", ".join(f(x) for x in rows + [snap(p) for p in pos])


def yaw_xform(pos, yaw_deg):
    return xform(pos, rot_y(yaw_deg))


def compose(parent_pos, parent_yaw, local_pos):
    # World position of local_pos inside a node at parent_pos turned parent_yaw degrees about Y.
    p = mat_vec(rot_y(parent_yaw), local_pos)
    return tuple(snap(parent_pos[i] + p[i]) for i in range(3))


class Scene:
    """Collects ext_resources, sub_resources (deduplicated) and nodes, then writes a .tscn."""

    def __init__(self):
        self._ext = []        # (type, path, id)
        self._ext_ids = {}
        self._subs = []       # text blocks
        self._sub_ids = {}
        self._nodes = []

    def ext(self, rtype, path):
        if path not in self._ext_ids:
            stem = os.path.splitext(os.path.basename(path))[0]
            rid = "%d_%s" % (len(self._ext) + 1, stem)
            self._ext_ids[path] = rid
            self._ext.append((rtype, path, rid))
        return 'ExtResource("%s")' % self._ext_ids[path]

    def sub(self, rtype, props):
        """props: list of (key, text value). Same type and props share one resource."""
        key = (rtype, tuple(props))
        if key not in self._sub_ids:
            rid = "%s_%d" % (rtype, len(self._subs) + 1)
            self._sub_ids[key] = rid
            body = "".join("%s = %s\n" % kv for kv in props)
            self._subs.append('[sub_resource type="%s" id="%s"]\n%s' % (rtype, rid, body))
        return 'SubResource("%s")' % self._sub_ids[key]

    def node(self, name, ntype=None, parent=None, props=(), instance=None, groups=()):
        head = '[node name="%s"' % name
        if ntype:
            head += ' type="%s"' % ntype
        if parent is not None:
            head += ' parent="%s"' % parent
        if instance:
            head += " instance=%s" % instance
        if groups:
            head += " groups=[%s]" % ", ".join('"%s"' % g for g in groups)
        head += "]\n"
        self._nodes.append(head + "".join("%s = %s\n" % kv for kv in props))

    def text(self):
        out = ["[gd_scene format=3]\n"]
        out += ['[ext_resource type="%s" path="%s" id="%s"]' % e for e in self._ext]
        out.append("")
        out += self._subs
        out += self._nodes
        return "\n".join(out)

    def write(self, path):
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "w", newline="\n") as fh:
            fh.write(self.text())


def black_box(scene, size):
    return scene.sub("BoxMesh", [("material", scene.ext("StandardMaterial3D", BLACK_MATERIAL)), ("size", v3(size))])


def black_cylinder(scene, radius, height, segments=16):
    return scene.sub("CylinderMesh", [
        ("material", scene.ext("StandardMaterial3D", BLACK_MATERIAL)),
        ("top_radius", f(radius)), ("bottom_radius", f(radius)), ("height", f(height)),
        ("radial_segments", str(segments))])


def black_prism(scene, size, left_to_right):
    return scene.sub("PrismMesh", [
        ("material", scene.ext("StandardMaterial3D", BLACK_MATERIAL)),
        ("left_to_right", f(left_to_right)), ("size", v3(size))])


def black_rock_mesh(scene, taper, segments):
    # A unit rock: a low-poly tapered cylinder, 1 m tall and 1 m in radius at its foot; the node's
    # transform scales it to the rock (see rock_points). Only the F1 debug view draws it.
    return scene.sub("CylinderMesh", [
        ("material", scene.ext("StandardMaterial3D", BLACK_MATERIAL)),
        ("top_radius", f(taper)), ("bottom_radius", "1"), ("height", "1"),
        ("radial_segments", str(segments)), ("rings", "0")])


def rock_points(rng, radii, height, taper, yaw_deg, segments, jitter):
    """Points of a rough rock's convex hull, origin at its foot: a ring of `segments` points at
    y 0 (radius radii (x, z)) and a smaller one (taper of it) at `height`, each point pushed in or
    out by up to `jitter` of its radius and turned yaw_deg about Y. rng: a seeded random.Random."""
    basis = rot_y(yaw_deg)
    points = []
    for y, scale in ((0.0, 1.0), (height, taper)):
        for i in range(segments):
            a = 2 * math.pi * (i + rng.uniform(-0.2, 0.2)) / segments
            k = scale * (1.0 + rng.uniform(-jitter, jitter))
            local = (math.cos(a) * radii[0] * k, y, math.sin(a) * radii[1] * k)
            points.append(tuple(snap(c) for c in mat_vec(basis, local)))
    return points


def rock_mesh_xform(pos, radii, height, yaw_deg):
    # Places black_rock_mesh (centred on its middle) over a rock from rock_points at pos.
    scale = ((radii[0], 0, 0), (0, height, 0), (0, 0, radii[1]))
    return xform((pos[0], pos[1] + height / 2, pos[2]), mat_mul(rot_y(yaw_deg), scale))


def box_shape(scene, size):
    return scene.sub("BoxShape3D", [("size", v3(size))])


def cylinder_shape(scene, radius, height):
    return scene.sub("CylinderShape3D", [("height", f(height)), ("radius", f(radius))])


def convex_shape(scene, points):
    flat = ", ".join(f(c) for p in points for c in p)
    return scene.sub("ConvexPolygonShape3D", [("points", "PackedVector3Array(%s)" % flat)])


def mesh_props(mesh, transform):
    return [("transform", transform), ("layers", str(UNSEEN_RENDER_LAYERS)), ("cast_shadow", "0"), ("mesh", mesh)]
