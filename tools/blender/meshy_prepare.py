# Prepares a Meshy AI download for Xeno in Blender, headless (docs/meshy-workflow.md).
#
# Usage (from the project root; Blender is the Steam install, not on PATH):
#   "F:\SteamLibrary\steamapps\common\Blender\blender.exe" --background --factory-startup \
#       --python tools/blender/meshy_prepare.py -- --base <model.glb> --out <out.glb> [options]
#
# Characters (one armature, the shared 24-bone rig):
#   --anim <clip.glb>[=Name]  add the clips of another Meshy GLB made on the same rig (a Meshy
#                             animation download: mesh + armature + clip). Its bones must match the
#                             base's names; its mesh and armature are thrown away, only the clip is
#                             kept. =Name renames it (only for a file with one clip). Repeat it.
#   --rename Old=New          rename a clip (repeat it). Clip names are cleaned of Blender's
#                             "Armature|...|baselayer" wrapping and of characters other than A-Z,
#                             a-z, 0-9 and _ (Meshy's own rule for clip names).
#   --keep-clips a,b,c        export only these clips (after renaming)
# Any model:
#   --category char|wpn|enemy|prop|dev   budget and texture size from data/meshy.json (default:
#                             the prefix of --out's file name)
#   --max-tris N              decimate (collapse) every mesh so the total is at most N (default:
#                             the category's max_tris; 0 = never decimate)
#   --texture-px N            scale down every texture larger than N px (default: the category's
#                             texture_px; 0 = keep)
#   --yaw-deg D               turn the whole model D degrees about the up axis (characters must
#                             face Godot -Z = Blender +Y; set yaw in data/models.json instead if
#                             you can)
# Static models only (no armature: weapons, props, devices):
#   --length-m L / --height-m H   scale (same on every axis) so the longest side / the height is
#                             L / H metres, then apply the scale
#   --origin-bottom           move the model so its origin is at the bottom centre (props)
#   --force                   overwrite --out if it exists
#
# It never writes over an input file. Last line printed: MESHY_PREPARE {json summary}. Exit code 1
# and nothing written if a check fails (an --anim on another rig, a decimate below
# blender.decimate_min_ratio, a missing input).
import argparse
import json
import math
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
CONFIG = ROOT / "data" / "meshy.json"
CLIP_JUNK = ("", "armature", "baselayer")
CLIP_CHAR_RE = re.compile(r"[^A-Za-z0-9_]")
SUMMARY_TAG = "MESHY_PREPARE"
DECIMATE_NAME = "meshy_decimate"
TRIANGLES_PER_QUAD = 2


def parse_args(argv):
    args = argv[argv.index("--") + 1:] if "--" in argv else argv
    p = argparse.ArgumentParser(prog="meshy_prepare.py")
    p.add_argument("--base", required=True, help="the Meshy .glb to start from")
    p.add_argument("--out", required=True, help="the .glb to write")
    p.add_argument("--anim", action="append", default=[], help="clip.glb[=Name], on the same rig")
    p.add_argument("--rename", action="append", default=[], help="Old=New")
    p.add_argument("--keep-clips", default="", help="comma-separated clip names to export")
    p.add_argument("--category", help="char, wpn, enemy, prop, dev (data/meshy.json)")
    p.add_argument("--max-tris", type=int)
    p.add_argument("--texture-px", type=int)
    p.add_argument("--yaw-deg", type=float, default=0.0)
    p.add_argument("--length-m", type=float)
    p.add_argument("--height-m", type=float)
    p.add_argument("--origin-bottom", action="store_true")
    p.add_argument("--force", action="store_true")
    return p.parse_args(args)


def clean_clip_name(name):
    """'Armature|Walking|baselayer' -> 'Walking'; other characters become '_' like Meshy's keys."""
    parts = [s for s in name.split("|") if s.strip().lower() not in CLIP_JUNK]
    base = parts[-1] if parts else name
    base = CLIP_CHAR_RE.sub("_", base.strip())
    if base and base[0].isdigit():
        base = "_" + base
    return base


def split_pair(text, what):
    if "=" not in text:
        raise SystemExit("%s must be Old=New (got %s)" % (what, text))
    a, b = text.split("=", 1)
    return a.strip(), b.strip()


def category_of(path, categories):
    base = Path(path).stem
    prefix = base.split("_", 1)[0]
    return prefix if prefix in categories and not prefix.startswith("_") else None


class Prepare:
    def __init__(self, opts, cfg):
        import bpy  # only inside Blender
        self.bpy = bpy
        self.opts = opts
        self.cfg = cfg
        self.problems = []
        self.notes = []

    # Import
    def import_glb(self, path):
        bpy = self.bpy
        before_objs = set(bpy.data.objects)
        before_acts = set(bpy.data.actions)
        bpy.ops.import_scene.gltf(filepath=str(path))
        objs = [o for o in bpy.data.objects if o not in before_objs]
        acts = [a for a in bpy.data.actions if a not in before_acts]
        shapes = self.drop_bone_shapes(objs)
        return [o for o in objs if o not in shapes], acts

    def drop_bone_shapes(self, objs):
        """The glTF importer makes an Icosphere to draw bones with; it is not part of the model."""
        shapes = []
        for o in objs:
            if o.type == "ARMATURE":
                for pb in o.pose.bones:
                    if pb.custom_shape is not None and pb.custom_shape not in shapes:
                        shapes.append(pb.custom_shape)
                        pb.custom_shape = None
        for s in shapes:
            self.bpy.data.objects.remove(s, do_unlink=True)
        return shapes

    @staticmethod
    def armatures(objs):
        return [o for o in objs if o.type == "ARMATURE"]

    def meshes(self):
        return [o for o in self.bpy.data.objects if o.type == "MESH"]

    def triangles(self, obj):
        mesh = obj.data
        mesh.calc_loop_triangles()
        return len(mesh.loop_triangles)

    def total_tris(self):
        return sum(self.triangles(o) for o in self.meshes())

    # Clips
    def gather_clips(self, arm, base_actions):
        clips = []
        for act in base_actions:
            clips.append([clean_clip_name(act.name), act])
        for spec in self.opts.anim:
            path, _, new_name = spec.partition("=")
            path = Path(path)
            if not path.exists():
                self.problems.append("--anim %s: no such file" % path)
                continue
            objs, acts = self.import_glb(path)
            other = self.armatures(objs)
            if len(other) != 1:
                self.problems.append("%s: %d armatures, need exactly 1" % (path.name, len(other)))
            elif not self.same_rig(arm, other[0], path.name):
                pass
            elif not acts:
                self.problems.append("%s: no clip in the file" % path.name)
            elif new_name and len(acts) != 1:
                self.problems.append("%s=%s: the file has %d clips; use --rename" % (path.name, new_name, len(acts)))
            else:
                for act in acts:
                    clips.append([new_name.strip() or clean_clip_name(act.name), act])
            for act in acts:
                act.use_fake_user = True
            for o in objs:
                self.bpy.data.objects.remove(o, do_unlink=True)
            # The clip file's own mesh, materials and textures are left with no users: drop them.
            self.bpy.data.orphans_purge(do_local_ids=True, do_linked_ids=True, do_recursive=True)
        renames = dict(split_pair(r, "--rename") for r in self.opts.rename)
        for clip in clips:
            clip[0] = renames.get(clip[0], clip[0])
        keep = [c.strip() for c in self.opts.keep_clips.split(",") if c.strip()]
        if keep:
            missing = [k for k in keep if k not in [c[0] for c in clips]]
            if missing:
                self.problems.append("--keep-clips: no clip named %s" % ", ".join(missing))
            clips = [c for c in clips if c[0] in keep]
        names = [c[0] for c in clips]
        dupes = sorted({n for n in names if names.count(n) > 1})
        if dupes:
            self.problems.append("two clips would be named %s; use --rename or --anim file=Name" % ", ".join(dupes))
        return clips

    def same_rig(self, base, other, label):
        a = {b.name for b in base.data.bones}
        b = {b.name for b in other.data.bones}
        if a != b:
            self.problems.append("%s is not on the base's rig: missing bones %s, extra bones %s"
                                 % (label, sorted(a - b), sorted(b - a)))
            return False
        size = max((bone.head_local.length for bone in base.data.bones), default=0.0)
        frac = self.cfg["blender"]["rest_tolerance_frac"]
        worst = max((base.data.bones[n].head_local - other.data.bones[n].head_local).length for n in a)
        if size > 0.0 and worst > frac * size:
            self.notes.append("%s: same bone names but its rest pose differs (by %.0f%% of the rig's size); "
                              "the clip may look wrong on the base" % (label, 100.0 * worst / size))
        return True

    def set_clips(self, arm, clips):
        """Every clip becomes one NLA track on the base armature, named like the clip; the glTF
        exporter writes one animation per track."""
        ad = arm.animation_data or arm.animation_data_create()
        ad.action = None
        for track in list(ad.nla_tracks):
            ad.nla_tracks.remove(track)
        for name, act in clips:
            act.name = name
            act.use_fake_user = True
            track = ad.nla_tracks.new()
            track.name = name
            strip = track.strips.new(name, int(act.frame_range[0]), act)
            if hasattr(strip, "action_slot") and strip.action_slot is None and len(getattr(act, "slots", [])) > 0:
                strip.action_slot = act.slots[0]

    # Mesh and texture budget
    def decimate(self, max_tris):
        bpy = self.bpy
        total = self.total_tris()
        if max_tris <= 0 or total <= max_tris:
            return total
        ratio = max_tris / total
        if ratio < self.cfg["blender"]["decimate_min_ratio"]:
            self.problems.append("%d triangles to %d is a %.1f%% decimate, below blender.decimate_min_ratio; "
                                 "Remesh it in Meshy first" % (total, max_tris, 100.0 * ratio))
            return total
        for obj in self.meshes():
            mod = obj.modifiers.new(DECIMATE_NAME, "DECIMATE")
            mod.decimate_type = "COLLAPSE"
            mod.ratio = ratio
            obj.modifiers.move(len(obj.modifiers) - 1, 0)
            with bpy.context.temp_override(object=obj, active_object=obj, selected_objects=[obj],
                                           selected_editable_objects=[obj]):
                bpy.ops.object.modifier_apply(modifier=mod.name)
        after = self.total_tris()
        self.notes.append("decimated %d -> %d triangles (ratio %.3f)" % (total, after, ratio))
        if after > max_tris:
            self.problems.append("decimated to %d triangles, still over %d" % (after, max_tris))
        return after

    def resize_textures(self, px):
        sizes = []
        for img in self.bpy.data.images:
            w, h = img.size[0], img.size[1]
            if px > 0 and max(w, h) > px:
                k = px / max(w, h)
                img.scale(max(1, round(w * k)), max(1, round(h * k)))
                self.notes.append("texture %s %dx%d -> %dx%d" % (img.name, w, h, img.size[0], img.size[1]))
            sizes.append(max(img.size[0], img.size[1]))
        return max(sizes, default=0)

    # Placement
    def roots(self):
        return [o for o in self.bpy.data.objects if o.parent is None]

    def turn(self, yaw_deg):
        if abs(yaw_deg) <= 0.0:
            return
        from mathutils import Matrix
        rz = Matrix.Rotation(math.radians(yaw_deg), 4, "Z")
        for o in self.roots():
            o.matrix_world = rz @ o.matrix_world

    def bounds(self):
        from mathutils import Vector
        self.bpy.context.view_layer.update()
        lo = Vector((math.inf,) * 3)
        hi = Vector((-math.inf,) * 3)
        for o in self.meshes():
            for corner in o.bound_box:
                p = o.matrix_world @ Vector(corner)
                lo = Vector(map(min, lo, p))
                hi = Vector(map(max, hi, p))
        return lo, hi

    def place_static(self):
        from mathutils import Matrix, Vector
        o = self.opts
        if not (o.length_m or o.height_m or o.origin_bottom or abs(o.yaw_deg) > 0.0):
            return
        lo, hi = self.bounds()
        size = hi - lo
        k = 1.0
        if o.length_m:
            k = o.length_m / max(size.x, size.y, size.z)
        elif o.height_m:
            k = o.height_m / size.z
        shift = Vector((0.0, 0.0, 0.0))
        if o.origin_bottom:
            shift = Vector((-(lo.x + hi.x) / 2.0, -(lo.y + hi.y) / 2.0, -lo.z))
        m = Matrix.Scale(k, 4) @ Matrix.Translation(shift)
        for obj in self.meshes():
            world = m @ obj.matrix_world
            obj.parent = None
            obj.data.transform(world)
            obj.matrix_world = Matrix.Identity(4)
        for obj in [x for x in self.bpy.data.objects if x.type == "EMPTY"]:
            self.bpy.data.objects.remove(obj, do_unlink=True)
        lo, hi = self.bounds()
        self.notes.append("static model now %.3f x %.3f x %.3f m (Blender X, Y, Z)" % tuple(hi - lo))

    # Run
    def run(self):
        bpy = self.bpy
        o = self.opts
        bpy.ops.wm.read_factory_settings(use_empty=True)
        cats = {k: v for k, v in self.cfg["categories"].items() if not k.startswith("_")}
        key = o.category or category_of(o.out, cats)
        cat = cats.get(key, {})
        if key and not cat:
            self.problems.append("no category %s in data/meshy.json" % key)
        max_tris = o.max_tris if o.max_tris is not None else int(cat.get("max_tris", 0))
        tex_px = o.texture_px if o.texture_px is not None else int(cat.get("texture_px", 0))
        base = Path(o.base)
        out = Path(o.out)
        inputs = [base.resolve()] + [Path(a.partition("=")[0]).resolve() for a in o.anim]
        if out.resolve() in inputs:
            self.problems.append("--out is one of the inputs; write somewhere else")
        if out.exists() and not o.force:
            self.problems.append("%s exists; pass --force to overwrite it" % out)
        if not base.exists():
            self.problems.append("--base %s: no such file" % base)
        if self.problems:
            return self.finish(key, None, [], 0, 0)
        objs, acts = self.import_glb(base)
        arms = self.armatures(objs)
        clips = []
        if len(arms) > 1:
            self.problems.append("%d armatures in the base; need 0 or 1" % len(arms))
        elif arms:
            if o.length_m or o.height_m or o.origin_bottom:
                self.problems.append("--length-m, --height-m and --origin-bottom are for static models; "
                                     "a character's height is set in data/models.json (height_m)")
            clips = self.gather_clips(arms[0], acts)
            if not self.problems:
                self.set_clips(arms[0], clips)
            self.turn(o.yaw_deg)
        else:
            if o.anim or o.rename or o.keep_clips:
                self.problems.append("--anim, --rename and --keep-clips need a rigged base")
            if not self.problems:
                self.turn(o.yaw_deg)
                self.place_static()
        tris = self.decimate(max_tris) if not self.problems else self.total_tris()
        biggest = self.resize_textures(tex_px) if not self.problems else 0
        if not self.problems:
            out.parent.mkdir(parents=True, exist_ok=True)
            bpy.ops.export_scene.gltf(
                filepath=str(out), export_format="GLB", export_yup=True, export_apply=False,
                export_animations=bool(clips), export_animation_mode="NLA_TRACKS",
                export_cameras=False, export_lights=False, use_selection=False)
        return self.finish(key, arms[0] if arms else None, clips, tris, biggest)

    def finish(self, key, arm, clips, tris, biggest):
        summary = {
            "ok": not self.problems,
            "out": self.opts.out if not self.problems else None,
            "category": key,
            "triangles": tris,
            "largest_texture_px": biggest,
            "bones": len(arm.data.bones) if arm else 0,
            "clips": [c[0] for c in clips],
            "notes": self.notes,
            "problems": self.problems,
        }
        for n in self.notes:
            print("note: " + n)
        for p in self.problems:
            print("PROBLEM: " + p)
        print("%s %s" % (SUMMARY_TAG, json.dumps(summary)))
        return 0 if not self.problems else 1


def main():
    opts = parse_args(sys.argv)
    cfg = json.loads(CONFIG.read_text(encoding="utf-8"))
    return Prepare(opts, cfg).run()


if __name__ == "__main__":
    sys.exit(main())
