# Builds the low-poly models and animations of every enemy and boss, and exports one .glb each.
#
# Usage (from the project root). Blender 4.2 or later, or the official `bpy` module from PyPI:
#   blender --background --python tools/blender/build_enemy_models.py -- --out build/enemy_glb [--only drifter] [--preview build/enemy_previews]
#   python tools/blender/build_enemy_models.py -- --out build/enemy_glb           (with `pip install bpy`)
# Then turn the .glb files into text scenes Godot loads (no Git LFS needed):
#   godot --headless --path . --script res://tools/godot/import_enemy_models.gd -- build/enemy_glb
#
# Every model is made of rigid parts (one mesh object per body part, parented at its joint), so the
# animations are plain node transforms and the game can sample the current pose for the lidar
# shell cheaply (scripts/enemies/pulse_tag.gd). Each model has four animations, as NLA tracks that
# the glTF exporter turns into named animations: idle, move (both loop), attack and death.
# Blender is Z-up and the model faces +Y, which the exporter turns into Godot's -Z (forward).
# Sizes follow each enemy's collision shape in scenes/enemies/*.tscn; feet stand on Z = 0.
# All shapes are made here from primitives: no third-party geometry (CC0, our own work).
import argparse
import math
import os
import sys

FPS = 24
KEY_STEP = 2  # a key every this many frames; the exporter samples in between
ANIMS = ("idle", "move", "attack", "death")
MAX_TRIS = {"boss": 10000, "enemy": 6000}

# --- Materials: name -> (base colour, roughness, metallic, emission strength) ---
MATERIALS = {
    "flesh": ((0.36, 0.33, 0.30), 0.85, 0.0, 0.0),
    "flesh_dark": ((0.16, 0.12, 0.12), 0.8, 0.0, 0.0),
    "wet": ((0.22, 0.05, 0.06), 0.35, 0.0, 0.0),
    "bone": ((0.62, 0.58, 0.48), 0.7, 0.0, 0.0),
    "suit": ((0.45, 0.22, 0.07), 0.9, 0.0, 0.0),
    "suit_dark": ((0.12, 0.13, 0.14), 0.9, 0.0, 0.0),
    "metal": ((0.32, 0.33, 0.34), 0.45, 0.85, 0.0),
    "rust": ((0.30, 0.15, 0.07), 0.75, 0.5, 0.0),
    "paint": ((0.48, 0.42, 0.12), 0.6, 0.3, 0.0),
    "chitin": ((0.08, 0.07, 0.06), 0.4, 0.1, 0.0),
    "sponge": ((0.42, 0.36, 0.22), 0.95, 0.0, 0.0),
    "glow_red": ((1.0, 0.12, 0.08), 0.3, 0.0, 6.0),
    "glow_amber": ((1.0, 0.6, 0.15), 0.3, 0.0, 5.0),
}


def parse_args(argv):
    args = argv[argv.index("--") + 1:] if "--" in argv else []
    p = argparse.ArgumentParser(prog="build_enemy_models.py")
    p.add_argument("--out", required=True, help="folder for the .glb files")
    p.add_argument("--only", default="", help="comma-separated model names")
    p.add_argument("--preview", default="", help="folder for preview renders (Cycles, slow)")
    return p.parse_args(args)


# --- Small maths helpers (no mathutils at import time, so the file parses outside Blender) ---

def lerp(a, b, t):
    return a + (b - a) * t


def smooth(t):
    t = max(0.0, min(1.0, t))
    return t * t * (3.0 - 2.0 * t)


def ramp(t, t0, t1):
    """0 before t0, 1 after t1, smooth in between."""
    if t1 <= t0:
        return 1.0 if t >= t1 else 0.0
    return smooth((t - t0) / (t1 - t0))


def wave(t, cycles=1.0, phase=0.0):
    return math.sin(math.tau * (t * cycles + phase))


def keys(*pairs):
    """Piecewise smooth curve through (t, value) pairs, for one-shot animations."""
    def f(t):
        if t <= pairs[0][0]:
            return pairs[0][1]
        for (t0, v0), (t1, v1) in zip(pairs, pairs[1:]):
            if t <= t1:
                return lerp(v0, v1, smooth((t - t0) / (t1 - t0)))
        return pairs[-1][1]
    return f


class Model:
    """One enemy: rigid parts with pivots, and animations as functions of t in [0, 1]."""

    def __init__(self, name, kind="enemy"):
        import bpy
        self.bpy = bpy
        self.name = name
        self.kind = kind
        self.parts = {}  # name -> (object, pivot in model space, parent name)
        self.anims = {}  # name -> (seconds, loop, fn(t) -> {part: dict})
        self.root = bpy.data.objects.new(name, None)
        bpy.context.scene.collection.objects.link(self.root)

    # --- Geometry ---

    def part(self, name, parent, pivot, shapes):
        """A body part: `shapes` in model space (rest pose); its origin is the joint `pivot`."""
        import bmesh
        from mathutils import Matrix, Vector

        bpy = self.bpy
        bm = bmesh.new()
        mats = []
        for shape in shapes:
            mat_name = shape[-1]
            if mat_name not in mats:
                mats.append(mat_name)
            before = len(bm.faces)
            _add_shape(bm, shape, Vector(pivot))
            bm.faces.ensure_lookup_table()
            for f in bm.faces[before:]:
                f.material_index = mats.index(mat_name)
        mesh = bpy.data.meshes.new(name)
        bm.to_mesh(mesh)
        bm.free()
        for m in mats:
            mesh.materials.append(_material(m))
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        parent_obj = self.root if parent is None else self.parts[parent][0]
        parent_pivot = (0.0, 0.0, 0.0) if parent is None else self.parts[parent][1]
        obj.parent = parent_obj
        obj.matrix_parent_inverse = Matrix.Identity(4)
        obj.location = Vector(pivot) - Vector(parent_pivot)
        obj.rotation_mode = "XYZ"
        self.parts[name] = (obj, tuple(pivot), parent)
        return obj

    def mirror(self, name, parent, pivot, shapes):
        """The same part on the other side (x negated): name_l from name_r shapes, and so on."""
        self.part(name, parent, (-pivot[0], pivot[1], pivot[2]), [_mirror_shape(s) for s in shapes])

    # --- Animation ---

    def anim(self, name, seconds, loop, fn):
        self.anims[name] = (seconds, loop, fn)

    def bake(self):
        """Keys every part in every animation (rest values where a pose leaves it out) as NLA tracks."""
        from mathutils import Vector

        for anim_name in ANIMS:
            if anim_name not in self.anims:
                raise SystemExit("%s: missing animation %s" % (self.name, anim_name))
        for part_name, (obj, pivot, parent) in self.parts.items():
            rest_loc = obj.location.copy()
            obj.animation_data_create()
            for anim_name in ANIMS:
                seconds, loop, fn = self.anims[anim_name]
                frames = max(2, int(round(seconds * FPS)))
                action = self.bpy.data.actions.new("%s_%s" % (anim_name, part_name))
                obj.animation_data.action = action
                for frame in list(range(0, frames, KEY_STEP)) + [frames]:
                    t = frame / frames
                    if loop and frame == frames:
                        t = 0.0  # the loop closes on its first pose
                    pose = fn(t).get(part_name, {})
                    rot = pose.get("rot", (0.0, 0.0, 0.0))
                    off = pose.get("loc", (0.0, 0.0, 0.0))
                    scl = pose.get("scale", (1.0, 1.0, 1.0))
                    if isinstance(scl, (int, float)):
                        scl = (scl, scl, scl)
                    obj.rotation_euler = tuple(math.radians(a) for a in rot)
                    obj.location = rest_loc + Vector(off)
                    obj.scale = scl
                    for path in ("rotation_euler", "location", "scale"):
                        obj.keyframe_insert(data_path=path, frame=frame + 1)
                track = obj.animation_data.nla_tracks.new()
                track.name = anim_name
                strip = track.strips.new(anim_name, 1, action)
                if hasattr(action, "slots") and len(action.slots) > 0 and hasattr(strip, "action_slot"):
                    strip.action_slot = action.slots[0]
                obj.animation_data.action = None
            obj.location = rest_loc
            obj.rotation_euler = (0.0, 0.0, 0.0)
            obj.scale = (1.0, 1.0, 1.0)

    def triangles(self):
        tris = 0
        for obj, _p, _parent in self.parts.values():
            for poly in obj.data.polygons:
                tris += len(poly.vertices) - 2
        return tris


# --- Shapes: (kind, params..., material) in model space ---
# ("box", size, centre, rot_deg, mat)
# ("limb", p0, p1, r0, r1, segments, mat): a tapered cylinder from p0 to p1
# ("ball", radius, centre, scale, segments, mat): a low-poly ellipsoid
# ("cone", p0, p1, r0, segments, mat): a cone from a base at p0 to a tip at p1

def _add_shape(bm, shape, pivot):
    import bmesh
    from mathutils import Euler, Matrix, Vector

    kind = shape[0]
    if kind == "box":
        _k, size, centre, rot, _m = shape
        m = Matrix.Translation(Vector(centre) - pivot) @ Euler([math.radians(a) for a in rot]).to_matrix().to_4x4()
        m = m @ Matrix.Diagonal((size[0], size[1], size[2], 1.0))
        bmesh.ops.create_cube(bm, size=1.0, matrix=m)
    elif kind in ("limb", "cone"):
        if kind == "limb":
            _k, p0, p1, r0, r1, segs, _m = shape
        else:
            _k, p0, p1, r0, segs, _m = shape
            r1 = 0.0
        a, b = Vector(p0), Vector(p1)
        axis = b - a
        length = axis.length
        rot = Vector((0.0, 0.0, 1.0)).rotation_difference(axis.normalized()).to_matrix().to_4x4()
        m = Matrix.Translation((a + b) * 0.5 - pivot) @ rot
        bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=segs, radius1=r0, radius2=r1, depth=length, matrix=m)
    elif kind == "ball":
        _k, radius, centre, scale, segs, _m = shape
        m = Matrix.Translation(Vector(centre) - pivot) @ Matrix.Diagonal((scale[0], scale[1], scale[2], 1.0))
        bmesh.ops.create_uvsphere(bm, u_segments=segs, v_segments=max(4, segs // 2 + 1), radius=radius, matrix=m)
    else:
        raise SystemExit("unknown shape %s" % kind)


def _mirror_shape(shape):
    def mx(p):
        return (-p[0], p[1], p[2])
    kind = shape[0]
    if kind == "box":
        _k, size, centre, rot, m = shape
        return ("box", size, mx(centre), (rot[0], -rot[1], -rot[2]), m)
    if kind == "limb":
        _k, p0, p1, r0, r1, segs, m = shape
        return ("limb", mx(p0), mx(p1), r0, r1, segs, m)
    if kind == "cone":
        _k, p0, p1, r0, segs, m = shape
        return ("cone", mx(p0), mx(p1), r0, segs, m)
    if kind == "ball":
        _k, radius, centre, scale, segs, m = shape
        return ("ball", radius, mx(centre), scale, segs, m)
    raise SystemExit("unknown shape %s" % kind)


def _material(name):
    import bpy
    mat = bpy.data.materials.get(name)
    if mat is not None:
        return mat
    colour, rough, metal, emit = MATERIALS[name]
    mat = bpy.data.materials.new(name)
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (colour[0], colour[1], colour[2], 1.0)
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    if emit > 0.0:
        bsdf.inputs["Emission Color"].default_value = (colour[0], colour[1], colour[2], 1.0)
        bsdf.inputs["Emission Strength"].default_value = emit
    return mat


def mirrored(fn_r):
    """Pose helper: a dict for the right side gives the left side with y and z rotation negated."""
    def flip(pose):
        out = dict(pose)
        if "rot" in pose:
            r = pose["rot"]
            out["rot"] = (r[0], -r[1], -r[2])
        if "loc" in pose:
            l = pose["loc"]
            out["loc"] = (-l[0], l[1], l[2])
        return out
    return flip


FLIP = mirrored(None)


# =============================================================================================
# The enemies. Blender axes: x right, y forward, z up. Rot is (pitch x, roll y, yaw z) in degrees:
# +x pitches a part's top backward and a hanging limb forward; lean forward is -x.
# =============================================================================================

def build_drifter():
    """A shambling crew worker, hunched and limping, long arms hanging (r 0.4, h 1.8)."""
    m = Model("enemy_drifter")
    m.part("pelvis", None, (0, 0, 0.95), [
        ("box", (0.36, 0.22, 0.2), (0, 0, 0.97), (0, 0, 0), "suit"),
    ])
    m.part("torso", "pelvis", (0, 0, 1.02), [
        ("box", (0.34, 0.22, 0.24), (0, 0.02, 1.15), (-8, 0, 0), "suit"),
        ("box", (0.46, 0.28, 0.32), (0, 0.08, 1.38), (-18, 0, 4), "suit"),
        ("ball", 0.11, (0.17, 0.06, 1.5), (1.2, 1, 0.9), 8, "wet"),  # a growth on the right shoulder
        ("box", (0.3, 0.06, 0.18), (0, -0.07, 1.3), (-15, 0, 0), "suit_dark"),  # a torn tool pack
    ])
    m.part("head", "torso", (0, 0.14, 1.53), [
        ("limb", (0, 0.1, 1.5), (0, 0.17, 1.6), 0.06, 0.05, 6, "flesh"),
        ("ball", 0.12, (0, 0.22, 1.63), (0.95, 1.1, 1.15), 8, "flesh"),
        ("box", (0.14, 0.1, 0.06), (0, 0.29, 1.54), (25, 0, 0), "flesh_dark"),  # hanging jaw
        ("ball", 0.025, (0.045, 0.32, 1.66), (1, 1, 1), 6, "glow_red"),
        ("ball", 0.025, (-0.045, 0.32, 1.66), (1, 1, 1), 6, "glow_red"),
    ])
    arm = [
        ("limb", (0.27, 0.06, 1.46), (0.3, 0.1, 1.15), 0.065, 0.055, 6, "suit"),
        ("limb", (0.3, 0.1, 1.15), (0.3, 0.16, 0.86), 0.05, 0.04, 6, "flesh"),
        ("box", (0.08, 0.1, 0.12), (0.3, 0.17, 0.79), (10, 0, 0), "flesh"),
        ("cone", (0.3, 0.19, 0.74), (0.3, 0.22, 0.62), 0.03, 4, "bone"),
    ]
    m.part("arm_r", "torso", (0.27, 0.06, 1.46), arm)
    m.mirror("arm_l", "torso", (0.27, 0.06, 1.46), arm)
    leg = [
        ("limb", (0.11, 0, 0.93), (0.12, 0.02, 0.5), 0.085, 0.07, 6, "suit"),
        ("limb", (0.12, 0.02, 0.5), (0.12, -0.01, 0.08), 0.065, 0.055, 6, "suit"),
        ("box", (0.11, 0.24, 0.08), (0.12, 0.05, 0.04), (0, 0, 0), "suit_dark"),
    ]
    m.part("leg_r", "pelvis", (0.11, 0, 0.93), leg)
    m.mirror("leg_l", "pelvis", (0.11, 0, 0.93), leg)

    m.anim("idle", 2.6, True, lambda t: {
        "pelvis": {"loc": (0, 0, 0.01 * wave(t, 2))},
        "torso": {"rot": (-3 + 3 * wave(t), 4 * wave(t, 1, 0.25), 3 * wave(t))},
        "head": {"rot": (10 + 6 * wave(t, 1, 0.1), 12 * wave(t, 1, 0.3), 6 * wave(t, 1, 0.6))},
        "arm_r": {"rot": (4 * wave(t), 0, 3 * wave(t, 1, 0.5))},
        "arm_l": {"rot": (4 * wave(t, 1, 0.5), 0, -3 * wave(t))},
    })
    # A limping shamble: the left leg drags, the body rolls over the right one.
    m.anim("move", 1.3, True, lambda t: {
        "pelvis": {"loc": (0.03 * wave(t), 0, -0.03 + 0.03 * abs(wave(t))), "rot": (0, 5 * wave(t), 5 * wave(t))},
        "torso": {"rot": (-6, -8 * wave(t), -6 * wave(t))},
        "head": {"rot": (14, 10 * wave(t, 1, 0.2), 8 * wave(t))},
        "leg_r": {"rot": (28 * wave(t), 0, 0)},
        "leg_l": {"rot": (-14 * wave(t) - 6, 0, 0)},
        "arm_r": {"rot": (-14 * wave(t, 1, 0.1), 0, 4)},
        "arm_l": {"rot": (10 * wave(t, 1, 0.1), 0, -4)},
    })
    reach = keys((0, 0), (0.4, 115), (0.62, 40), (1, 0))
    lean = keys((0, 0), (0.4, 12), (0.62, -22), (1, 0))
    m.anim("attack", 0.9, False, lambda t: {
        "torso": {"rot": (lean(t), 0, 0)},
        "head": {"rot": (-lean(t) * 0.8, 0, 0)},
        "arm_r": {"rot": (reach(t), 0, -10 * ramp(t, 0, 0.4))},
        "arm_l": {"rot": (reach(t), 0, 10 * ramp(t, 0, 0.4))},
    })
    fall = keys((0, 0), (0.35, 0.2), (1, 1))
    m.anim("death", 1.5, False, lambda t: {
        "pelvis": {"loc": (0, 0.3 * fall(t), -0.78 * fall(t)), "rot": (-82 * fall(t), 0, 8 * fall(t))},
        "torso": {"rot": (-15 * ramp(t, 0, 0.3), 0, 0)},
        "head": {"rot": (-25 * fall(t), 30 * ramp(t, 0.6, 1), 0)},
        "arm_r": {"rot": (60 * keys((0, 0), (0.5, 1), (1, 0.4))(t), 0, -30 * fall(t))},
        "arm_l": {"rot": (40 * fall(t), 0, 50 * fall(t))},
        "leg_r": {"rot": (70 * fall(t), 0, 0)},
        "leg_l": {"rot": (85 * fall(t), 0, 6 * fall(t))},
    })
    return m


def build_stalker():
    """A gaunt, very tall hunter on bent-back legs, with a long blade of a skull (r 0.25, h 2.4)."""
    m = Model("enemy_stalker")
    m.part("pelvis", None, (0, 0, 1.25), [
        ("box", (0.22, 0.14, 0.14), (0, 0, 1.25), (0, 0, 0), "chitin"),
    ])
    m.part("torso", "pelvis", (0, 0, 1.3), [
        ("limb", (0, -0.02, 1.3), (0, 0.02, 1.85), 0.06, 0.05, 6, "chitin"),
        ("box", (0.26, 0.14, 0.36), (0, 0.03, 1.65), (-6, 0, 0), "flesh_dark"),
        ("box", (0.3, 0.12, 0.08), (0, 0.02, 1.84), (0, 0, 0), "chitin"),
        ("cone", (0, -0.06, 1.55), (0, -0.2, 1.75), 0.04, 4, "bone"),  # spine spurs
        ("cone", (0, -0.06, 1.7), (0, -0.18, 1.92), 0.035, 4, "bone"),
    ])
    m.part("head", "torso", (0, 0.03, 1.9), [
        ("limb", (0, 0.03, 1.88), (0, 0.06, 2.0), 0.035, 0.03, 5, "chitin"),
        ("cone", (0, 0.0, 2.08), (0, 0.42, 2.18), 0.09, 6, "bone"),
        ("cone", (0, 0.02, 2.08), (0, -0.24, 2.32), 0.07, 5, "bone"),
        ("ball", 0.02, (0.05, 0.12, 2.12), (1, 1, 1), 6, "glow_red"),
        ("ball", 0.02, (-0.05, 0.12, 2.12), (1, 1, 1), 6, "glow_red"),
    ])
    arm = [
        ("limb", (0.16, 0.02, 1.83), (0.22, 0.06, 1.35), 0.04, 0.03, 5, "chitin"),
        ("limb", (0.22, 0.06, 1.35), (0.22, 0.14, 0.86), 0.03, 0.025, 5, "flesh_dark"),
        ("cone", (0.22, 0.14, 0.86), (0.2, 0.22, 0.5), 0.03, 4, "bone"),
        ("cone", (0.24, 0.14, 0.86), (0.28, 0.2, 0.55), 0.02, 4, "bone"),
    ]
    m.part("arm_r", "torso", (0.16, 0.02, 1.83), arm)
    m.mirror("arm_l", "torso", (0.16, 0.02, 1.83), arm)
    thigh = [("limb", (0.08, 0, 1.22), (0.09, 0.16, 0.76), 0.05, 0.04, 5, "chitin")]
    shin = [
        ("limb", (0.09, 0.16, 0.76), (0.09, -0.1, 0.24), 0.035, 0.03, 5, "flesh_dark"),
        ("limb", (0.09, -0.1, 0.24), (0.09, 0.02, 0.02), 0.03, 0.02, 4, "chitin"),
        ("cone", (0.09, 0.0, 0.03), (0.09, 0.18, 0.0), 0.03, 4, "bone"),
    ]
    m.part("thigh_r", "pelvis", (0.08, 0, 1.22), thigh)
    m.mirror("thigh_l", "pelvis", (0.08, 0, 1.22), thigh)
    m.part("shin_r", "thigh_r", (0.09, 0.16, 0.76), shin)
    m.mirror("shin_l", "thigh_l", (0.09, 0.16, 0.76), shin)

    # Idle: near-still, with sudden small twitches of the head (it is listening).
    twitch = keys((0, 0), (0.42, 0), (0.46, 18), (0.6, 18), (0.64, -6), (1, 0))
    m.anim("idle", 3.0, True, lambda t: {
        "pelvis": {"loc": (0, 0, 0.006 * wave(t, 2))},
        "torso": {"rot": (-4 + 1.5 * wave(t), 0, 0)},
        "head": {"rot": (6, 0, twitch(t))},
        "arm_r": {"rot": (6 + 2 * wave(t), 0, 3)},
        "arm_l": {"rot": (6 + 2 * wave(t, 1, 0.5), 0, -3)},
    })
    # A fast, low, loping run.
    m.anim("move", 0.62, True, lambda t: {
        "pelvis": {"loc": (0, 0, -0.08 + 0.05 * abs(wave(t))), "rot": (0, 0, 6 * wave(t))},
        "torso": {"rot": (-28, 0, -8 * wave(t))},
        "head": {"rot": (20, 0, 4 * wave(t))},
        "thigh_r": {"rot": (34 * wave(t), 0, 0)},
        "thigh_l": {"rot": (-34 * wave(t), 0, 0)},
        "shin_r": {"rot": (-22 + 22 * wave(t, 1, 0.25), 0, 0)},
        "shin_l": {"rot": (-22 - 22 * wave(t, 1, 0.25), 0, 0)},
        "arm_r": {"rot": (20 - 30 * wave(t), 0, 8)},
        "arm_l": {"rot": (20 + 30 * wave(t), 0, -8)},
    })
    lunge = keys((0, 0), (0.3, -0.3), (0.55, 1), (1, 0))
    m.anim("attack", 0.8, False, lambda t: {
        "pelvis": {"loc": (0, 0.35 * max(lunge(t), 0), -0.15 * abs(lunge(t)))},
        "torso": {"rot": (-50 * max(lunge(t), 0) + 12 * min(lunge(t), 0) * -1, 0, 0)},
        "head": {"rot": (35 * max(lunge(t), 0), 0, 0)},
        "arm_r": {"rot": (130 * max(lunge(t), 0) - 20 * min(lunge(t), 0), 0, 25 * ramp(t, 0, 0.3))},
        "arm_l": {"rot": (130 * max(lunge(t), 0) - 20 * min(lunge(t), 0), 0, -25 * ramp(t, 0, 0.3))},
        "thigh_r": {"rot": (30 * max(lunge(t), 0), 0, 0)},
        "thigh_l": {"rot": (-25 * max(lunge(t), 0), 0, 0)},
    })
    buckle = keys((0, 0), (0.3, 0.5), (1, 1))
    m.anim("death", 1.6, False, lambda t: {
        "pelvis": {"loc": (0, -0.4 * buckle(t), -1.1 * buckle(t)), "rot": (75 * ramp(t, 0.3, 1), 0, -10 * buckle(t))},
        "thigh_r": {"rot": (80 * buckle(t), 0, 10 * buckle(t))},
        "thigh_l": {"rot": (70 * buckle(t), 0, -15 * buckle(t))},
        "shin_r": {"rot": (-100 * buckle(t), 0, 0)},
        "shin_l": {"rot": (-90 * buckle(t), 0, 0)},
        "torso": {"rot": (-20 * ramp(t, 0, 0.3), 25 * ramp(t, 0.4, 1), 0)},
        "head": {"rot": (40 * ramp(t, 0.5, 1), 0, 30 * buckle(t))},
        "arm_r": {"rot": (-30 * buckle(t), 0, 60 * buckle(t))},
        "arm_l": {"rot": (-50 * buckle(t), 0, -40 * buckle(t))},
    })
    return m


def build_mimic():
    """A steel locker that grows spider legs and a maw behind its door (box 0.9 x 1.6 x 0.9)."""
    m = Model("enemy_mimic")
    m.part("body", None, (0, 0, 0.2), [
        ("box", (0.78, 0.66, 1.42), (0, 0, 0.92), (0, 0, 0), "paint"),
        ("box", (0.8, 0.68, 0.06), (0, 0, 1.64), (0, 0, 0), "metal"),
        ("box", (0.8, 0.68, 0.06), (0, 0, 0.2), (0, 0, 0), "metal"),
        ("box", (0.5, 0.02, 0.05), (0, -0.34, 1.4), (0, 0, 0), "metal"),  # vents on the back
        ("box", (0.5, 0.02, 0.05), (0, -0.34, 1.3), (0, 0, 0), "metal"),
        # Inside the door: ribs of teeth
        ("cone", (0.3, 0.26, 1.2), (0.05, 0.3, 1.12), 0.05, 4, "bone"),
        ("cone", (-0.3, 0.26, 1.0), (-0.05, 0.3, 1.05), 0.05, 4, "bone"),
        ("cone", (0.3, 0.26, 0.85), (0.05, 0.3, 0.92), 0.05, 4, "bone"),
        ("cone", (-0.3, 0.26, 0.7), (-0.05, 0.3, 0.72), 0.05, 4, "bone"),
        ("box", (0.6, 0.04, 1.1), (0, 0.24, 0.92), (0, 0, 0), "wet"),
    ])
    m.part("door", "body", (-0.38, 0.34, 0.92), [
        ("box", (0.74, 0.04, 1.32), (0, 0.35, 0.92), (0, 0, 0), "paint"),
        ("box", (0.05, 0.03, 0.18), (0.28, 0.38, 0.95), (0, 0, 0), "metal"),  # handle
        ("box", (0.4, 0.02, 0.04), (0, 0.375, 1.45), (0, 0, 0), "metal"),
        ("box", (0.4, 0.02, 0.04), (0, 0.375, 1.38), (0, 0, 0), "metal"),
    ])
    corners = [(0.36, 0.3), (0.36, -0.3)]
    for i, (x, y) in enumerate(corners):
        sy = 1 if y > 0 else -1
        upper = [("limb", (x, y, 0.35), (x + 0.32, y + 0.18 * sy, 0.6), 0.035, 0.03, 5, "chitin")]
        lower = [
            ("limb", (x + 0.32, y + 0.18 * sy, 0.6), (x + 0.42, y + 0.3 * sy, 0.02), 0.03, 0.015, 5, "chitin"),
        ]
        side = "f" if y > 0 else "b"
        m.part("hip_r" + side, "body", (x, y, 0.35), upper)
        m.mirror("hip_l" + side, "body", (x, y, 0.35), upper)
        m.part("foot_r" + side, "hip_r" + side, (x + 0.32, y + 0.18 * sy, 0.6), lower)
        m.mirror("foot_l" + side, "hip_l" + side, (x + 0.32, y + 0.18 * sy, 0.6), lower)
    legs = ("rf", "rb", "lf", "lb")

    def tucked(amount):
        """Legs folded flat against the body, the locker sitting on the floor (disguised)."""
        out = {"body": {"loc": (0, 0, -0.19 * amount)}}
        for leg in legs:
            sign = 1 if leg[0] == "r" else -1
            out["hip_" + leg] = {"rot": (0, -sign * 55 * amount, 0)}
            out["foot_" + leg] = {"rot": (0, sign * 120 * amount, 0)}
        return out

    m.anim("idle", 4.0, True, lambda t: tucked(1.0))
    def walk(t):
        out = {"body": {"loc": (0, 0, 0.02 * abs(wave(t, 2))), "rot": (0, 3 * wave(t), 0)}}
        for i, leg in enumerate(legs):
            phase = 0.0 if leg in ("rf", "lb") else 0.5
            sign = 1 if leg[0] == "r" else -1
            out["hip_" + leg] = {"rot": (0, sign * 15 * max(0.0, wave(t, 1, phase)), 25 * wave(t, 1, phase + 0.25))}
        return out
    m.anim("move", 0.7, True, walk)
    open_door = keys((0, 0), (0.25, 110), (0.7, 110), (1, 0))
    lunge = keys((0, 0), (0.25, 0), (0.45, 0.25), (0.7, 0.25), (1, 0))
    m.anim("attack", 1.0, False, lambda t: {
        "door": {"rot": (0, 0, -open_door(t))},
        "body": {"loc": (0, lunge(t), 0), "rot": (-12 * lunge(t) * 4, 0, 0)},
    })
    tip = keys((0, 0), (0.3, 0.15), (1, 1))
    def die(t):
        out = tucked(ramp(t, 0, 0.4))
        out["body"] = {"loc": (0.45 * tip(t), 0, -0.19 - 0.02 * tip(t)), "rot": (0, 88 * tip(t), 0)}
        out["door"] = {"rot": (0, 0, -40 * keys((0, 0), (0.6, 1), (1, 0.7))(t))}
        return out
    m.anim("death", 1.4, False, die)
    return m


def build_listener():
    """A blind crawler, low on four limbs, its head a great split fan of ear membranes (r 0.55, h 1.2)."""
    m = Model("enemy_listener")
    m.part("body", None, (0, 0, 0.55), [
        ("ball", 0.3, (0, -0.05, 0.58), (0.85, 1.5, 0.7), 8, "flesh_dark"),
        ("ball", 0.12, (0, -0.42, 0.5), (1, 1.3, 0.8), 6, "flesh_dark"),
        ("cone", (0, -0.1, 0.74), (0, -0.16, 0.9), 0.05, 4, "bone"),
        ("cone", (0, -0.28, 0.7), (0, -0.36, 0.85), 0.04, 4, "bone"),
    ])
    m.part("head", "body", (0, 0.32, 0.6), [
        ("limb", (0, 0.3, 0.6), (0, 0.42, 0.66), 0.1, 0.09, 6, "flesh_dark"),
        ("ball", 0.12, (0, 0.5, 0.62), (1.1, 1.0, 0.8), 8, "flesh"),
        ("box", (0.18, 0.08, 0.06), (0, 0.6, 0.55), (15, 0, 0), "wet"),  # the mouth slit
        ("cone", (0.05, 0.6, 0.56), (0.04, 0.64, 0.51), 0.015, 4, "bone"),
        ("cone", (-0.05, 0.6, 0.56), (-0.04, 0.64, 0.51), 0.015, 4, "bone"),
    ])
    fan = [
        ("box", (0.04, 0.3, 0.5), (0.24, 0.48, 0.92), (0, -25, -15), "wet"),
        ("limb", (0.1, 0.48, 0.66), (0.38, 0.5, 1.15), 0.015, 0.01, 4, "bone"),
        ("limb", (0.1, 0.42, 0.66), (0.3, 0.36, 1.12), 0.015, 0.01, 4, "bone"),
    ]
    m.part("ear_r", "head", (0.08, 0.48, 0.68), fan)
    m.mirror("ear_l", "head", (0.08, 0.48, 0.68), fan)
    front = [
        ("limb", (0.2, 0.2, 0.58), (0.4, 0.34, 0.4), 0.05, 0.04, 5, "flesh_dark"),
        ("limb", (0.4, 0.34, 0.4), (0.36, 0.42, 0.0), 0.04, 0.025, 5, "flesh"),
        ("cone", (0.36, 0.42, 0.03), (0.36, 0.52, 0.0), 0.03, 4, "bone"),
    ]
    back = [
        ("limb", (0.18, -0.3, 0.55), (0.38, -0.32, 0.42), 0.05, 0.04, 5, "flesh_dark"),
        ("limb", (0.38, -0.32, 0.42), (0.32, -0.44, 0.0), 0.04, 0.025, 5, "flesh"),
    ]
    m.part("arm_r", "body", (0.2, 0.2, 0.58), front)
    m.mirror("arm_l", "body", (0.2, 0.2, 0.58), front)
    m.part("leg_r", "body", (0.18, -0.3, 0.55), back)
    m.mirror("leg_l", "body", (0.18, -0.3, 0.55), back)

    m.anim("idle", 3.2, True, lambda t: {
        "body": {"loc": (0, 0, 0.012 * wave(t, 2)), "scale": (1, 1, 1 + 0.03 * wave(t, 2))},
        "head": {"rot": (4 * wave(t), 0, 14 * wave(t, 1, 0.2))},
        "ear_r": {"rot": (0, 10 * wave(t, 3), 8 * wave(t, 2, 0.1))},
        "ear_l": {"rot": (0, -10 * wave(t, 3, 0.3), -8 * wave(t, 2, 0.4))},
    })
    # A slow creep: one limb at a time.
    def creep(t):
        out = {"body": {"loc": (0, 0, -0.03), "rot": (0, 4 * wave(t), 3 * wave(t))},
               "head": {"rot": (-6, 0, 10 * wave(t, 1, 0.3))},
               "ear_r": {"rot": (0, 12, 0)}, "ear_l": {"rot": (0, -12, 0)}}
        for limb, phase in (("arm_r", 0.0), ("leg_l", 0.25), ("arm_l", 0.5), ("leg_r", 0.75)):
            out[limb] = {"rot": (20 * wave(t, 1, phase), 0, 0), "loc": (0, 0, 0.03 * max(0.0, wave(t, 1, phase + 0.25)))}
        return out
    m.anim("move", 1.4, True, creep)
    # The charge: ears flatten back, the head drops, the body surges forward.
    charge = keys((0, 0), (0.3, 1), (0.8, 1), (1, 0))
    m.anim("attack", 0.9, False, lambda t: {
        "body": {"loc": (0, 0.25 * charge(t), -0.12 * charge(t)), "rot": (-10 * charge(t), 0, 0)},
        "head": {"rot": (-18 * charge(t), 0, 0)},
        "ear_r": {"rot": (-60 * charge(t), 30 * charge(t), 0)},
        "ear_l": {"rot": (-60 * charge(t), -30 * charge(t), 0)},
        "arm_r": {"rot": (45 * wave(t, 3), 0, 0)},
        "arm_l": {"rot": (-45 * wave(t, 3), 0, 0)},
        "leg_r": {"rot": (-40 * wave(t, 3), 0, 0)},
        "leg_l": {"rot": (40 * wave(t, 3), 0, 0)},
    })
    flop = keys((0, 0), (0.4, 1), (1, 1))
    m.anim("death", 1.3, False, lambda t: {
        "body": {"loc": (0, 0, -0.42 * flop(t)), "rot": (0, 18 * flop(t), 0), "scale": (1, 1, 1 - 0.25 * ramp(t, 0.4, 1))},
        "head": {"rot": (-20 * flop(t), 0, 25 * flop(t))},
        "ear_r": {"rot": (-30 * flop(t), 50 * flop(t), 0)},
        "ear_l": {"rot": (-10 * flop(t), -70 * flop(t), 0)},
        "arm_r": {"rot": (-20 * flop(t), 0, -60 * flop(t))},
        "arm_l": {"rot": (-20 * flop(t), 0, 60 * flop(t))},
        "leg_r": {"rot": (20 * flop(t), 0, -60 * flop(t))},
        "leg_l": {"rot": (20 * flop(t), 0, 60 * flop(t))},
    })
    return m


def build_swarm():
    """A dog-sized tick: armoured body, swollen abdomen, six legs and hooked mandibles (r 0.2, h 0.6)."""
    m = Model("enemy_swarm")
    m.part("body", None, (0, 0, 0.24), [
        ("ball", 0.12, (0, 0.05, 0.26), (1.1, 1.0, 0.7), 8, "chitin"),
        ("ball", 0.15, (0, -0.16, 0.3), (1.0, 1.2, 0.95), 8, "wet"),
        ("cone", (0.04, 0.15, 0.25), (0.08, 0.3, 0.2), 0.025, 4, "bone"),
        ("cone", (-0.04, 0.15, 0.25), (-0.08, 0.3, 0.2), 0.025, 4, "bone"),
        ("ball", 0.018, (0.04, 0.15, 0.31), (1, 1, 1), 6, "glow_red"),
        ("ball", 0.018, (-0.04, 0.15, 0.31), (1, 1, 1), 6, "glow_red"),
    ])
    legs = {"f": 0.1, "m": 0.02, "b": -0.06}
    for key, y in legs.items():
        spread = {"f": 0.1, "m": 0.0, "b": -0.1}[key]
        leg = [
            ("limb", (0.09, y, 0.25), (0.2, y + spread, 0.32), 0.018, 0.014, 4, "chitin"),
            ("limb", (0.2, y + spread, 0.32), (0.25, y + spread * 1.6, 0.0), 0.014, 0.006, 4, "chitin"),
        ]
        m.part("leg_r" + key, "body", (0.09, y, 0.25), leg)
        m.mirror("leg_l" + key, "body", (0.09, y, 0.25), leg)
    names = ["leg_rf", "leg_rm", "leg_rb", "leg_lf", "leg_lm", "leg_lb"]
    # Alternating tripods: rf, lm, rb move together, then lf, rm, lb.
    phases = {"leg_rf": 0.0, "leg_lm": 0.0, "leg_rb": 0.0, "leg_lf": 0.5, "leg_rm": 0.5, "leg_lb": 0.5}

    m.anim("idle", 1.6, True, lambda t: dict(
        {n: {"rot": (0, 0, 6 * wave(t, 2, phases[n] + 0.13 * i))} for i, n in enumerate(names)},
        body={"loc": (0, 0, 0.006 * wave(t, 3)), "scale": (1, 1, 1 + 0.04 * wave(t, 2))}))
    def scuttle(t):
        out = {"body": {"loc": (0, 0, 0.015 * abs(wave(t, 2)))}}
        for n in names:
            sign = 1 if "_r" in n else -1
            out[n] = {"rot": (0, -sign * 18 * max(0.0, wave(t, 1, phases[n] + 0.25)), sign * 25 * wave(t, 1, phases[n]))}
        return out
    m.anim("move", 0.32, True, scuttle)
    rear = keys((0, 0), (0.35, 1), (0.55, -0.6), (1, 0))
    m.anim("attack", 0.6, False, lambda t: dict(
        {n: {"rot": (0, 0, 0)} for n in names},
        body={"rot": (35 * max(rear(t), 0) - 25 * min(rear(t), 0) * -1, 0, 0), "loc": (0, 0.12 * max(-rear(t), 0), 0.05 * max(rear(t), 0))},
        leg_rf={"rot": (60 * max(rear(t), 0), 0, -20 * max(rear(t), 0))},
        leg_lf={"rot": (60 * max(rear(t), 0), 0, 20 * max(rear(t), 0))}))
    flip = keys((0, 0), (0.5, 1), (1, 1))
    m.anim("death", 1.0, False, lambda t: dict(
        {n: {"rot": (0, (-1 if "_r" in n else 1) * 70 * ramp(t, 0.3, 1) + 10 * wave(t, 4) * (1 - t), 0)} for n in names},
        body={"rot": (0, 175 * flip(t), 0), "loc": (0, 0, 0.1 * math.sin(math.pi * min(t * 2, 1)) + 0.04 * flip(t))}))
    return m


def build_sponge():
    """A porous, breathing mound of pale growth that drinks the scan (r 0.7, h 1.5)."""
    m = Model("enemy_sponge")
    m.part("core", None, (0, 0, 0.0), [
        ("ball", 0.62, (0, 0, 0.5), (1.0, 0.95, 0.85), 10, "sponge"),
        ("ball", 0.12, (0.25, 0.5, 0.6), (1, 0.6, 1), 6, "wet"),  # pores
        ("ball", 0.1, (-0.35, 0.42, 0.45), (1, 0.6, 1), 6, "wet"),
        ("ball", 0.11, (0.48, -0.2, 0.65), (0.6, 1, 1), 6, "wet"),
        ("ball", 0.09, (-0.5, -0.25, 0.4), (0.6, 1, 1), 6, "wet"),
        ("ball", 0.1, (0.0, -0.55, 0.55), (1, 0.6, 1), 6, "wet"),
    ])
    lobes = {
        "lobe_top": ((0, 0, 0.95), 0.38, (0.05, 0.05, 1.2), (1, 1, 0.9)),
        "lobe_front": ((0.1, 0.35, 0.85), 0.3, (0.15, 0.4, 1.0), (1, 1, 1)),
        "lobe_back": ((-0.15, -0.35, 0.8), 0.32, (-0.18, -0.38, 0.95), (1, 1, 1.1)),
        "lobe_side": ((0.4, 0.0, 0.7), 0.26, (0.45, 0.05, 0.85), (1, 1, 1)),
    }
    for name, (pivot, r, centre, scale) in lobes.items():
        m.part(name, "core", pivot, [
            ("ball", r, centre, scale, 8, "sponge"),
            ("ball", r * 0.3, (centre[0] + r * 0.6, centre[1] + r * 0.5, centre[2] + r * 0.3), (1, 1, 0.6), 6, "wet"),
        ])
    for i, angle in enumerate((30, 150, 260)):
        a = math.radians(angle)
        c, s = math.cos(a), math.sin(a)
        m.part("tendril_%d" % i, "core", (0.55 * c, 0.55 * s, 0.15), [
            ("limb", (0.55 * c, 0.55 * s, 0.15), (0.85 * c, 0.85 * s, 0.03), 0.06, 0.04, 5, "flesh_dark"),
            ("limb", (0.85 * c, 0.85 * s, 0.03), (1.05 * c, 1.0 * s, 0.01), 0.04, 0.01, 4, "flesh_dark"),
        ])
    lobe_names = list(lobes)

    m.anim("idle", 3.6, True, lambda t: dict(
        {n: {"scale": 1 + 0.07 * wave(t, 1, i * 0.21)} for i, n in enumerate(lobe_names)},
        core={"scale": (1 + 0.03 * wave(t), 1 + 0.03 * wave(t), 1 - 0.03 * wave(t))},
        **{"tendril_%d" % i: {"rot": (0, 0, 8 * wave(t, 1, i * 0.33))} for i in range(3)}))
    m.anim("move", 1.8, True, lambda t: dict(
        {n: {"scale": 1 + 0.1 * wave(t, 1, i * 0.25), "loc": (0, 0.04 * wave(t, 1, i * 0.25), 0)} for i, n in enumerate(lobe_names)},
        core={"rot": (6 * wave(t), 0, 0), "scale": (1 - 0.05 * wave(t, 2), 1 + 0.08 * wave(t, 2), 1 - 0.05 * wave(t, 2))},
        **{"tendril_%d" % i: {"rot": (12 * wave(t, 1, i * 0.33), 0, 15 * wave(t, 1, i * 0.33 + 0.25))} for i in range(3)}))
    clench = keys((0, 0), (0.35, -1), (0.55, 1), (1, 0))
    m.anim("attack", 1.0, False, lambda t: dict(
        {n: {"scale": 1 + 0.25 * clench(t)} for n in lobe_names},
        core={"scale": (1 + 0.15 * clench(t), 1 + 0.15 * clench(t), 1 - 0.1 * clench(t))},
        **{"tendril_%d" % i: {"rot": (-40 * max(clench(t), 0), 0, 20 * clench(t))} for i in range(3)}))
    sag = keys((0, 0), (0.3, 0.2), (1, 1))
    m.anim("death", 1.8, False, lambda t: dict(
        {n: {"scale": (1 + 0.2 * sag(t), 1 + 0.2 * sag(t), 1 - 0.6 * sag(t)), "loc": (0, 0, -0.35 * sag(t))} for n in lobe_names},
        core={"scale": (1 + 0.25 * sag(t), 1 + 0.25 * sag(t), 1 - 0.65 * sag(t))},
        **{"tendril_%d" % i: {"rot": (0, 0, 0)} for i in range(3)}))
    return m


def build_foreman():
    """THE FOREMAN: a hulking pump-hall worker fused with his machine, a hydraulic hammer for a
    right arm, a claw for a left, tanks and hoses on his back (r 1.1, h 3.0)."""
    m = Model("boss_foreman", "boss")
    m.part("pelvis", None, (0, 0, 1.35), [
        ("box", (0.9, 0.6, 0.4), (0, 0, 1.35), (0, 0, 0), "suit"),
        ("box", (1.0, 0.66, 0.1), (0, 0, 1.55), (0, 0, 0), "metal"),
    ])
    m.part("torso", "pelvis", (0, 0, 1.55), [
        ("box", (1.3, 0.85, 0.8), (0, 0.1, 2.1), (-10, 0, 0), "suit"),
        ("box", (1.55, 0.7, 0.35), (0, 0.05, 2.45), (-10, 0, 0), "metal"),  # shoulder yoke
        ("limb", (-0.3, -0.42, 1.7), (-0.3, -0.42, 2.6), 0.2, 0.2, 8, "rust"),  # back tanks
        ("limb", (0.3, -0.42, 1.7), (0.3, -0.42, 2.6), 0.2, 0.2, 8, "rust"),
        ("limb", (-0.3, -0.42, 2.6), (0.55, 0.05, 2.62), 0.05, 0.05, 6, "suit_dark"),  # hoses
        ("limb", (0.3, -0.42, 2.6), (-0.6, 0.05, 2.6), 0.05, 0.05, 6, "suit_dark"),
        ("ball", 0.25, (-0.3, 0.45, 2.0), (1, 0.6, 1), 8, "wet"),  # flesh bursting from the suit
        ("box", (0.5, 0.06, 0.4), (0.25, 0.5, 1.95), (-10, 0, 8), "metal"),
    ])
    m.part("head", "torso", (0, 0.2, 2.6), [
        ("ball", 0.24, (0, 0.28, 2.72), (1, 1, 1.05), 8, "flesh"),
        ("limb", (0, 0.24, 2.84), (0, 0.24, 2.92), 0.32, 0.26, 10, "paint"),  # hard hat
        ("limb", (0, 0.44, 2.86), (0, 0.54, 2.86), 0.07, 0.07, 8, "glow_amber"),  # helmet lamp
        ("box", (0.36, 0.08, 0.14), (0, 0.5, 2.62), (0, 0, 0), "metal"),  # rebreather
    ])
    hammer = [
        ("limb", (0.85, 0.05, 2.45), (1.0, 0.25, 1.85), 0.2, 0.17, 8, "suit"),
        ("limb", (1.0, 0.25, 1.85), (1.02, 0.55, 1.35), 0.14, 0.14, 8, "metal"),  # piston
        ("limb", (1.02, 0.4, 1.6), (1.02, 0.6, 1.3), 0.08, 0.08, 6, "rust"),
        ("box", (0.55, 0.55, 0.6), (1.02, 0.65, 1.05), (20, 0, 0), "rust"),  # the hammer head
        ("box", (0.6, 0.6, 0.1), (1.02, 0.72, 0.78), (20, 0, 0), "metal"),
    ]
    m.part("arm_r", "torso", (0.85, 0.05, 2.45), hammer)
    m.part("arm_l", "torso", (-0.85, 0.05, 2.45), [
        ("limb", (-0.85, 0.05, 2.45), (-0.98, 0.2, 1.85), 0.17, 0.14, 8, "suit"),
        ("limb", (-0.98, 0.2, 1.85), (-0.95, 0.45, 1.35), 0.12, 0.1, 8, "flesh"),
        ("cone", (-0.9, 0.48, 1.32), (-0.82, 0.7, 1.0), 0.06, 5, "bone"),
        ("cone", (-1.02, 0.48, 1.32), (-1.08, 0.72, 1.02), 0.06, 5, "bone"),
        ("cone", (-0.95, 0.42, 1.32), (-0.95, 0.5, 0.95), 0.05, 5, "bone"),
    ])
    leg = [
        ("limb", (0.32, 0, 1.3), (0.38, 0.05, 0.7), 0.22, 0.19, 8, "suit"),
        ("limb", (0.38, 0.05, 0.7), (0.38, 0.0, 0.12), 0.18, 0.2, 8, "suit_dark"),
        ("box", (0.42, 0.6, 0.18), (0.38, 0.1, 0.09), (0, 0, 0), "metal"),  # work boot
    ]
    m.part("leg_r", "pelvis", (0.32, 0, 1.3), leg)
    m.mirror("leg_l", "pelvis", (0.32, 0, 1.3), leg)

    m.anim("idle", 3.0, True, lambda t: {
        "pelvis": {"loc": (0, 0, 0.02 * wave(t))},
        "torso": {"rot": (-2 + 3 * wave(t), 0, 2 * wave(t, 1, 0.25)), "scale": (1 + 0.02 * wave(t), 1 + 0.02 * wave(t), 1)},
        "head": {"rot": (6 * wave(t, 1, 0.1), 0, 10 * wave(t, 0.5))},
        "arm_r": {"rot": (4 * wave(t), 0, 2)},
        "arm_l": {"rot": (6 * wave(t, 1, 0.4), 0, -6 * wave(t, 2))},
    })
    m.anim("move", 1.5, True, lambda t: {
        "pelvis": {"loc": (0, 0, -0.06 + 0.06 * abs(wave(t))), "rot": (0, 4 * wave(t), 6 * wave(t))},
        "torso": {"rot": (-6, -5 * wave(t), -8 * wave(t))},
        "head": {"rot": (4, 0, 6 * wave(t))},
        "leg_r": {"rot": (24 * wave(t), 0, 0)},
        "leg_l": {"rot": (-24 * wave(t), 0, 0)},
        "arm_r": {"rot": (-12 * wave(t), 0, 4)},
        "arm_l": {"rot": (14 * wave(t), 0, -4)},
    })
    # The slam: the hammer rises over his head, then both arms come down on the floor.
    lift = keys((0, 0), (0.45, 1), (0.6, -0.6), (0.8, -0.6), (1, 0))
    m.anim("attack", 1.4, False, lambda t: {
        "torso": {"rot": (14 * max(lift(t), 0) - 30 * max(-lift(t), 0), 0, 0)},
        "pelvis": {"loc": (0, 0, -0.25 * max(-lift(t), 0))},
        "arm_r": {"rot": (165 * max(lift(t), 0) + 40 * max(-lift(t), 0), 0, 0)},
        "arm_l": {"rot": (120 * max(lift(t), 0) + 30 * max(-lift(t), 0), 0, 10 * max(lift(t), 0))},
        "head": {"rot": (-15 * max(lift(t), 0) + 20 * max(-lift(t), 0), 0, 0)},
    })
    knees = keys((0, 0), (0.4, 1), (0.6, 1), (1, 1))
    topple = keys((0, 0), (0.5, 0), (1, 1))
    m.anim("death", 2.4, False, lambda t: {
        "pelvis": {"loc": (0, 0.5 * topple(t), -0.65 * knees(t) - 0.4 * topple(t)), "rot": (-70 * topple(t), 0, 0)},
        "leg_r": {"rot": (85 * knees(t) - 60 * topple(t), 0, 0)},
        "leg_l": {"rot": (80 * knees(t) - 50 * topple(t), 0, -5 * knees(t))},
        "torso": {"rot": (-10 * knees(t), 8 * knees(t), 0)},
        "head": {"rot": (-20 * knees(t), 0, 20 * topple(t))},
        "arm_r": {"rot": (-10 * knees(t) + 60 * topple(t), 0, 15 * knees(t))},
        "arm_l": {"rot": (20 * knees(t) + 40 * topple(t), 0, -25 * knees(t))},
    })
    return m


def build_host():
    """THE HOST: a tall figure in a crew coat wearing a pale face like a mask, with extra arms
    folded on its back that unfold to strike (r 0.7, h 2.8)."""
    m = Model("boss_host", "boss")
    m.part("pelvis", None, (0, 0, 1.3), [
        ("box", (0.42, 0.26, 0.24), (0, 0, 1.3), (0, 0, 0), "suit_dark"),
        ("limb", (0, 0, 1.32), (0, 0, 0.55), 0.3, 0.46, 8, "suit_dark"),  # long coat skirt
    ])
    m.part("torso", "pelvis", (0, 0, 1.4), [
        ("box", (0.5, 0.3, 0.72), (0, 0.02, 1.78), (0, 0, 0), "suit_dark"),
        ("box", (0.62, 0.32, 0.12), (0, 0.02, 2.14), (0, 0, 0), "suit_dark"),
        ("limb", (0, -0.12, 1.6), (0, -0.2, 2.2), 0.08, 0.06, 6, "flesh_dark"),  # spine ridge
    ])
    m.part("head", "torso", (0, 0.02, 2.22), [
        ("limb", (0, 0.02, 2.2), (0, 0.04, 2.34), 0.06, 0.06, 6, "flesh_dark"),
        ("ball", 0.17, (0, 0.04, 2.48), (0.95, 1.0, 1.25), 8, "flesh_dark"),
        ("ball", 0.16, (0, 0.13, 2.48), (0.95, 0.35, 1.25), 8, "bone"),  # the mask
        ("box", (0.08, 0.02, 0.03), (0.06, 0.19, 2.52), (0, 0, 0), "chitin"),
        ("box", (0.08, 0.02, 0.03), (-0.06, 0.19, 2.52), (0, 0, 0), "chitin"),
        ("box", (0.1, 0.02, 0.02), (0, 0.19, 2.38), (0, 0, 0), "chitin"),
        ("cone", (0.05, -0.05, 2.62), (0.1, -0.15, 2.82), 0.04, 4, "bone"),
        ("cone", (-0.05, -0.05, 2.62), (-0.12, -0.12, 2.8), 0.04, 4, "bone"),
    ])
    arm = [
        ("limb", (0.3, 0.02, 2.1), (0.34, 0.05, 1.62), 0.06, 0.05, 6, "suit_dark"),
        ("limb", (0.34, 0.05, 1.62), (0.34, 0.12, 1.15), 0.045, 0.035, 6, "flesh"),
        ("cone", (0.34, 0.12, 1.15), (0.34, 0.18, 0.92), 0.04, 4, "flesh"),
    ]
    m.part("arm_r", "torso", (0.3, 0.02, 2.1), arm)
    m.mirror("arm_l", "torso", (0.3, 0.02, 2.1), arm)
    back_arm = [
        ("limb", (0.12, -0.16, 2.0), (0.45, -0.35, 2.4), 0.05, 0.04, 6, "flesh_dark"),
        ("limb", (0.45, -0.35, 2.4), (0.62, -0.25, 1.75), 0.04, 0.025, 6, "flesh_dark"),
        ("cone", (0.62, -0.25, 1.75), (0.64, -0.12, 1.45), 0.035, 4, "bone"),
    ]
    m.part("back_r", "torso", (0.12, -0.16, 2.0), back_arm)
    m.mirror("back_l", "torso", (0.12, -0.16, 2.0), back_arm)
    back_low = [
        ("limb", (0.1, -0.16, 1.7), (0.4, -0.38, 1.85), 0.045, 0.035, 6, "flesh_dark"),
        ("limb", (0.4, -0.38, 1.85), (0.55, -0.3, 1.3), 0.035, 0.02, 6, "flesh_dark"),
    ]
    m.part("back2_r", "torso", (0.1, -0.16, 1.7), back_low)
    m.mirror("back2_l", "torso", (0.1, -0.16, 1.7), back_low)
    leg = [("limb", (0.12, 0, 1.2), (0.13, 0.04, 0.08), 0.07, 0.05, 6, "suit_dark"),
           ("box", (0.12, 0.26, 0.08), (0.13, 0.08, 0.04), (0, 0, 0), "chitin")]
    m.part("leg_r", "pelvis", (0.12, 0, 1.2), leg)
    m.mirror("leg_l", "pelvis", (0.12, 0, 1.2), leg)
    backs = ("back_r", "back_l", "back2_r", "back2_l")

    m.anim("idle", 3.4, True, lambda t: dict(
        {b: {"rot": (8 * wave(t, 1, i * 0.27), 0, (1 if b.endswith("_r") else -1) * 10 * wave(t, 2, i * 0.13))} for i, b in enumerate(backs)},
        torso={"rot": (0, 3 * wave(t), 0)},
        head={"rot": (0, 14 * wave(t, 0.5), 8 * wave(t, 1, 0.3))},
        arm_r={"rot": (3 * wave(t), 0, 2)}, arm_l={"rot": (3 * wave(t, 1, 0.5), 0, -2)}))
    # It glides: the coat hides the steps, the body barely bobs.
    m.anim("move", 1.2, True, lambda t: dict(
        {b: {"rot": (14 * wave(t, 1, i * 0.25), 0, 0)} for i, b in enumerate(backs)},
        pelvis={"loc": (0, 0, 0.015 * wave(t, 2)), "scale": (1 + 0.04 * wave(t), 1, 1)},
        torso={"rot": (-8, 0, -4 * wave(t))},
        head={"rot": (6, 0, 4 * wave(t))},
        leg_r={"rot": (20 * wave(t), 0, 0)}, leg_l={"rot": (-20 * wave(t), 0, 0)},
        arm_r={"rot": (-8 * wave(t), 0, 4)}, arm_l={"rot": (8 * wave(t), 0, -4)}))
    # The lash: every arm unfolds and sweeps forward in a fan.
    fan = keys((0, 0), (0.4, -0.4), (0.6, 1), (0.8, 1), (1, 0))
    m.anim("attack", 1.1, False, lambda t: dict(
        {b: {"rot": (150 * max(fan(t), 0) - 25 * max(-fan(t), 0), 0, (1 if b.endswith("_r") else -1) * -40 * max(fan(t), 0))} for b in backs},
        torso={"rot": (-18 * max(fan(t), 0) + 10 * max(-fan(t), 0), 0, 0)},
        arm_r={"rot": (90 * max(fan(t), 0), 0, -20 * max(fan(t), 0))},
        arm_l={"rot": (90 * max(fan(t), 0), 0, 20 * max(fan(t), 0))},
        head={"rot": (12 * max(fan(t), 0), 0, 0)}))
    limp = keys((0, 0), (0.3, 1), (1, 1))
    fold = keys((0, 0), (0.4, 0), (1, 1))
    m.anim("death", 2.2, False, lambda t: dict(
        {b: {"rot": (-60 * limp(t), 0, (1 if b.endswith("_r") else -1) * 30 * limp(t))} for b in backs},
        pelvis={"loc": (0, -0.3 * fold(t), -1.0 * fold(t)), "rot": (60 * fold(t), 0, 0)},
        torso={"rot": (25 * fold(t), -15 * limp(t), 0)},
        head={"rot": (-30 * limp(t), 0, 40 * fold(t))},
        leg_r={"rot": (-60 * fold(t), 0, 0)}, leg_l={"rot": (-50 * fold(t), 0, 0)},
        arm_r={"rot": (-40 * fold(t), 0, 50 * limp(t))}, arm_l={"rot": (-30 * fold(t), 0, -50 * limp(t))}))
    return m


def build_array():
    """THE ARRAY: the survey lab's lidar rig grown into a walking thing: three legs, a mast, and a
    spinning crown of emitter dishes around one red lens (r 1.25, h 2.6)."""
    m = Model("boss_array", "boss")
    m.part("hub", None, (0, 0, 1.2), [
        ("limb", (0, 0, 0.95), (0, 0, 1.45), 0.42, 0.36, 8, "metal"),
        ("box", (0.6, 0.6, 0.12), (0, 0, 1.2), (0, 0, 45), "rust"),
        ("limb", (0.2, 0.3, 1.1), (0.2, 0.3, 1.5), 0.08, 0.08, 6, "suit_dark"),  # cable bundles
        ("limb", (-0.3, -0.1, 1.1), (-0.3, -0.1, 1.5), 0.08, 0.08, 6, "suit_dark"),
        ("ball", 0.22, (0, -0.3, 1.0), (1.2, 1, 0.8), 8, "wet"),
    ])
    m.part("mast", "hub", (0, 0, 1.45), [
        ("limb", (0, 0, 1.45), (0, 0, 2.15), 0.12, 0.1, 8, "metal"),
        ("limb", (0.06, 0.12, 1.5), (0.0, 0.1, 2.1), 0.03, 0.03, 4, "suit_dark"),
    ])
    crown = [
        ("limb", (0, 0, 2.1), (0, 0, 2.3), 0.62, 0.62, 12, "rust"),
        ("ball", 0.24, (0, 0.18, 2.3), (1, 1, 1), 10, "glow_red"),  # the lens
        ("limb", (0, 0.0, 2.3), (0, 0.12, 2.3), 0.3, 0.3, 10, "metal"),
    ]
    for i in range(6):
        a = math.tau * i / 6.0
        c, s = math.cos(a), math.sin(a)
        crown.append(("cone", (0.72 * c, 0.72 * s, 2.2), (0.48 * c, 0.48 * s, 2.36), 0.2, 6, "metal"))
        crown.append(("ball", 0.05, (0.68 * c, 0.68 * s, 2.24), (1, 1, 1), 6, "glow_red"))
    m.part("crown", "mast", (0, 0, 2.15), crown)
    for i in range(3):
        a = math.tau * i / 3.0 + math.pi / 2.0
        c, s = math.cos(a), math.sin(a)
        m.part("leg_%d" % i, "hub", (0.35 * c, 0.35 * s, 1.1), [
            ("limb", (0.35 * c, 0.35 * s, 1.1), (0.95 * c, 0.95 * s, 1.35), 0.09, 0.08, 6, "metal"),
            ("ball", 0.12, (0.95 * c, 0.95 * s, 1.35), (1, 1, 1), 6, "rust"),
        ])
        m.part("foot_%d" % i, "leg_%d" % i, (0.95 * c, 0.95 * s, 1.35), [
            ("limb", (0.95 * c, 0.95 * s, 1.35), (1.15 * c, 1.15 * s, 0.05), 0.07, 0.05, 6, "metal"),
            ("cone", (1.15 * c, 1.15 * s, 0.08), (1.2 * c, 1.2 * s, 0.0), 0.12, 6, "rust"),
        ])

    def legs_pose(t, amount, cycles):
        out = {}
        for i in range(3):
            lift = max(0.0, wave(t, cycles, i / 3.0)) * amount
            a = math.tau * i / 3.0 + math.pi / 2.0
            out["leg_%d" % i] = {"rot": (-14 * lift * math.sin(a), 14 * lift * math.cos(a), 0)}
            out["foot_%d" % i] = {"rot": (8 * lift * math.sin(a), -8 * lift * math.cos(a), 0)}
        return out

    m.anim("idle", 4.0, True, lambda t: dict(legs_pose(t, 0.0, 1),
        crown={"rot": (0, 0, 90 * t)}, mast={"rot": (2 * wave(t), 2 * wave(t, 1, 0.25), 0)},
        hub={"loc": (0, 0, 0.01 * wave(t, 2))}))
    m.anim("move", 1.6, True, lambda t: dict(legs_pose(t, 1.0, 1),
        crown={"rot": (0, 0, 60 * t)}, hub={"loc": (0, 0, 0.04 * wave(t, 3)), "rot": (3 * wave(t), 3 * wave(t, 1, 0.25), 0)}))
    aim = keys((0, 0), (0.25, 1), (0.85, 1), (1, 0))
    m.anim("attack", 1.6, False, lambda t: dict(legs_pose(t, 0.0, 1),
        crown={"rot": (-25 * aim(t), 0, 720 * t)}, mast={"rot": (-12 * aim(t), 0, 0)},
        hub={"loc": (0, 0, -0.12 * aim(t))}))
    collapse = keys((0, 0), (0.6, 1), (1, 1))
    m.anim("death", 2.2, False, lambda t: {
        "hub": {"loc": (0.2 * collapse(t), 0, -0.7 * collapse(t)), "rot": (0, 25 * collapse(t), 0)},
        "mast": {"rot": (0, 35 * ramp(t, 0.3, 1), 0)},
        "crown": {"rot": (-30 * ramp(t, 0.4, 1), 20 * ramp(t, 0.4, 1), 360 * (1 - (1 - t) ** 2) * 0.5)},
        "leg_0": {"rot": (-40 * collapse(t), 0, 0)},
        "leg_1": {"rot": (30 * collapse(t), 20 * collapse(t), 0)},
        "leg_2": {"rot": (20 * collapse(t), -35 * collapse(t), 0)},
        "foot_0": {"rot": (50 * collapse(t), 0, 0)},
        "foot_1": {"rot": (-30 * collapse(t), 0, 0)},
        "foot_2": {"rot": (0, 40 * collapse(t), 0)},
    })
    return m


def build_deep():
    """THE DEEP: the thing under the cavern: a trunk of wet flesh rising out of the floor, roots
    spread around it, crowned with a ring of tentacles around a round maw (r 1.3, h 3.4)."""
    m = Model("boss_deep", "boss")
    base = [("limb", (0, 0, 0.0), (0, 0, 0.7), 1.2, 0.8, 12, "flesh_dark")]
    for i in range(6):
        a = math.tau * i / 6.0 + 0.3
        c, s = math.cos(a), math.sin(a)
        base.append(("limb", (0.7 * c, 0.7 * s, 0.25), (1.55 * c, 1.55 * s, 0.02), 0.2, 0.06, 6, "flesh_dark"))
    m.part("base", None, (0, 0, 0.0), base)
    m.part("trunk_0", "base", (0, 0, 0.7), [
        ("limb", (0, 0, 0.7), (0, 0.05, 1.6), 0.8, 0.7, 12, "wet"),
        ("ball", 0.2, (0.6, 0.3, 1.2), (1, 1, 1.3), 6, "flesh"),
        ("ball", 0.16, (-0.55, -0.35, 1.0), (1, 1, 1.3), 6, "flesh"),
    ])
    m.part("trunk_1", "trunk_0", (0, 0.05, 1.6), [
        ("limb", (0, 0.05, 1.6), (0, 0.15, 2.45), 0.7, 0.6, 12, "wet"),
        ("ball", 0.15, (-0.5, 0.3, 2.0), (1, 1, 1.4), 6, "flesh"),
    ])
    m.part("crown", "trunk_1", (0, 0.15, 2.45), [
        ("limb", (0, 0.15, 2.45), (0, 0.2, 2.85), 0.6, 0.72, 12, "flesh_dark"),
        ("limb", (0, 0.2, 2.85), (0, 0.2, 2.6), 0.42, 0.1, 10, "wet"),  # the maw, dipping inward
        ("ball", 0.08, (0.3, 0.2, 2.7), (1, 1, 1), 6, "glow_red"),
        ("ball", 0.08, (-0.3, 0.2, 2.7), (1, 1, 1), 6, "glow_red"),
        ("ball", 0.08, (0.0, 0.5, 2.7), (1, 1, 1), 6, "glow_red"),
    ])
    for i in range(6):
        a = math.tau * i / 6.0
        c, s = math.cos(a), math.sin(a)
        p0 = (0.62 * c, 0.2 + 0.62 * s, 2.82)
        p1 = (1.0 * c, 0.2 + 1.0 * s, 3.3)
        p2 = (1.4 * c, 0.2 + 1.4 * s, 3.1)
        m.part("tent_%d" % i, "crown", p0, [("limb", p0, p1, 0.16, 0.11, 6, "wet")])
        m.part("tip_%d" % i, "tent_%d" % i, p1, [
            ("limb", p1, p2, 0.11, 0.04, 6, "wet"),
            ("cone", p2, (1.55 * c, 0.2 + 1.55 * s, 2.8), 0.05, 4, "bone"),
        ])

    def tentacles(t, amp, speed, curl=0.0):
        out = {}
        for i in range(6):
            a = math.tau * i / 6.0
            c, s = math.cos(a), math.sin(a)
            w = wave(t, speed, i / 6.0)
            # Bend about the axis across the tentacle (tangent of the ring): out/in and up/down.
            bend = amp * w + curl
            out["tent_%d" % i] = {"rot": (-bend * s, bend * c, 0)}
            out["tip_%d" % i] = {"rot": (-(bend * 1.4) * s, (bend * 1.4) * c, 0)}
        return out

    m.anim("idle", 4.0, True, lambda t: dict(tentacles(t, 12, 1),
        trunk_0={"rot": (3 * wave(t), 3 * wave(t, 1, 0.25), 0)},
        trunk_1={"rot": (4 * wave(t, 1, 0.1), 4 * wave(t, 1, 0.35), 0)},
        crown={"scale": (1 + 0.04 * wave(t, 2), 1 + 0.04 * wave(t, 2), 1)}))
    m.anim("move", 2.0, True, lambda t: dict(tentacles(t, 18, 1),
        base={"scale": (1 + 0.06 * wave(t, 2), 1 + 0.06 * wave(t, 2), 1 - 0.05 * wave(t, 2))},
        trunk_0={"rot": (8 * wave(t), 6 * wave(t, 1, 0.25), 0)},
        trunk_1={"rot": (10 * wave(t, 1, 0.15), 8 * wave(t, 1, 0.4), 0)}))
    strike = keys((0, 0), (0.4, -1), (0.6, 1), (0.85, 1), (1, 0))
    m.anim("attack", 1.5, False, lambda t: dict(tentacles(t, 10 * (1 - abs(strike(t))), 2, curl=-45 * strike(t)),
        trunk_0={"rot": (-10 * max(strike(t), 0) + 8 * max(-strike(t), 0), 0, 0)},
        trunk_1={"rot": (-18 * max(strike(t), 0) + 10 * max(-strike(t), 0), 0, 0)},
        crown={"rot": (-25 * max(strike(t), 0), 0, 0), "scale": 1 + 0.15 * max(-strike(t), 0)}))
    sink = keys((0, 0), (0.3, 0.1), (1, 1))
    m.anim("death", 2.8, False, lambda t: dict(tentacles(t, 25 * (1 - t), 3, curl=40 * ramp(t, 0, 0.6)),
        base={"loc": (0, 0, -2.4 * sink(t)), "scale": (1 + 0.3 * sink(t), 1 + 0.3 * sink(t), 1)},
        trunk_0={"rot": (12 * ramp(t, 0, 0.5), 0, 0)},
        trunk_1={"rot": (20 * ramp(t, 0, 0.5), 10 * ramp(t, 0.3, 1), 0)}))
    return m


BUILDERS = {
    "enemy_drifter": build_drifter,
    "enemy_stalker": build_stalker,
    "enemy_mimic": build_mimic,
    "enemy_listener": build_listener,
    "enemy_swarm": build_swarm,
    "enemy_sponge": build_sponge,
    "boss_foreman": build_foreman,
    "boss_host": build_host,
    "boss_array": build_array,
    "boss_deep": build_deep,
}


def _reset_scene():
    import bpy
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.unit_settings.system = "METRIC"
    scene.unit_settings.scale_length = 1.0
    scene.render.fps = FPS


def _export(path):
    import bpy
    bpy.ops.export_scene.gltf(
        filepath=path,
        export_format="GLB",
        export_yup=True,
        export_apply=True,
        export_cameras=False,
        export_lights=False,
        export_animations=True,
        export_animation_mode="NLA_TRACKS",
        export_force_sampling=True,
        export_frame_step=1,
        export_optimize_animation_size=False,
        export_optimize_animation_keep_anim_object=True,
    )


def _preview(model, folder):
    """Two Cycles renders (a three-quarter view and the game's steep top-down view) for checking."""
    import bpy
    from mathutils import Vector

    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 16
    scene.cycles.device = "CPU"
    scene.render.resolution_x = 480
    scene.render.resolution_y = 480
    world = bpy.data.worlds.new("w")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.02, 0.02, 0.025, 1)
    scene.world = world
    height = max(obj.matrix_world.translation.z for obj, _p, _x in model.parts.values()) + 0.5
    light = bpy.data.objects.new("key", bpy.data.lights.new("key", "SUN"))
    light.data.energy = 4.0
    light.rotation_euler = (0.8, 0.2, 0.6)
    scene.collection.objects.link(light)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    scene.collection.objects.link(cam)
    scene.camera = cam
    for label, offset in (("side", Vector((1.0, 1.4, 0.55))), ("top", Vector((0.0, 0.45, 1.0)))):
        dist = height * 2.2
        cam.location = Vector((0, 0, height * 0.45)) + offset.normalized() * dist
        direction = Vector((0, 0, height * 0.4)) - cam.location
        cam.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = os.path.join(folder, "%s_%s.png" % (model.name, label))
        bpy.ops.render.render(write_still=True)


def main():
    opts = parse_args(sys.argv)
    names = [n for n in opts.only.split(",") if n] or list(BUILDERS)
    os.makedirs(opts.out, exist_ok=True)
    if opts.preview:
        os.makedirs(opts.preview, exist_ok=True)
    failed = 0
    for name in names:
        _reset_scene()
        model = BUILDERS[name]()
        model.bake()
        tris = model.triangles()
        budget = MAX_TRIS[model.kind]
        if tris > budget:
            print("build_enemy_models: %s has %d triangles, over the %d budget" % (name, tris, budget))
            failed += 1
            continue
        path = os.path.join(opts.out, name + ".glb")
        _export(path)
        print("build_enemy_models: wrote %s (%d parts, %d triangles)" % (path, len(model.parts), tris))
        if opts.preview:
            _preview(model, opts.preview)
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
