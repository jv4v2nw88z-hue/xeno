"""Ines Varga's Meshy model: fix the rig to Xeno's shared rig and add the clips the other playable
characters use, with the nail gun in her right hand.

Run headless from the project root (Blender from Steam, see docs/meshy-workflow.md):

    "<blender>" --background --factory-startup --python tools/blender/ines_anims.py -- \
        --base assets/source/ines/survey-engineer-animations-v2.glb \
        --gun assets/_incoming/wpn_nail_gun_meshy.glb \
        --out assets/_incoming/char_ines_varga_meshy.glb \
        --blend assets/source/ines/ines_nailgun_anims.blend [--preview DIR]

The base file (Meshy, 65 joints) has Idle, Walking, Running, Crouch and Death. This script:
  * adds the shared rig's `headfront` bone (a leaf on the head, no weights) and removes the two
    `Toe_End` leaf bones Meshy's file has and the shared rig does not (data/meshy.json rig);
  * bakes Walk_Back, Strafe_Left, Strafe_Right, Stairs_Down, Hit_Flinch and Beacon_Drop from the
    model's own clips plus bone offsets (data/models.json skinned_extras names them);
  * parents the nail gun to her right hand in the saved .blend (the authoring scene: every clip
    is posed and checked with it in hand); the exported .glb has no gun, because the game holds
    the weapon as its own model (CharacterRig, SkinnedPose).

Offsets are in armature space (Blender: X her left, -Y forward, Z up), applied parent first, about
each bone's current head. They are authoring numbers for this one model, not game tuning, so they
live in the CLIPS table below. Prints one `INES_ANIMS {...}` JSON line; exit 0 = written.
"""
import argparse
import json
import math
import sys

import bpy
from mathutils import Matrix, Vector

SUMMARY_TAG = "INES_ANIMS"
FPS = 24
PREFIX = "mixamorig:"
HAND_R = PREFIX + "RightHand"
HEAD = PREFIX + "Head"
DROP_BONES = (PREFIX + "LeftToe_End", PREFIX + "RightToe_End")
HEADFRONT = "headfront"
# headfront: from the head joint to the face, armature space (metres).
HEADFRONT_HEAD = Vector((0.0, -0.11, 0.10))
HEADFRONT_TAIL = Vector((0.0, -0.21, 0.10))
# The nail gun in her hand (prepared file: nose at -X, Z up; the pistol grip at GRIP_IN_GUN).
GRIP_IN_GUN = Vector((0.15, 0.0, -0.01))
GUN_YAW_DEG = 90.0  # nose -X turned to point forward (-Y)
PALM_FROM_HAND = 0.06  # metres along the hand bone from its head to the palm

X = Vector((1.0, 0.0, 0.0))
Y = Vector((0.0, 1.0, 0.0))
Z = Vector((0.0, 0.0, 1.0))


def smooth(t):
    t = min(max(t, 0.0), 1.0)
    return t * t * (3.0 - 2.0 * t)


def flinch_env(t):
    """Quick in (first quarter), slow ease out."""
    return t / 0.25 if t < 0.25 else (1.0 - (t - 0.25) / 0.75) ** 2


def squat_env(t):
    """Down (0 to 0.35), hold, back up (0.55 to 1)."""
    if t < 0.35:
        return smooth(t / 0.35)
    if t < 0.55:
        return 1.0
    return 1.0 - smooth((t - 0.55) / 0.45)


def strafe(side):
    """A side-step cycle: the lead leg opens and lifts, the trail leg closes; hips sway.
    side +1 = to her left (+X), -1 = to her right."""
    lead, trail = ("Left", "Right") if side > 0 else ("Right", "Left")

    def offsets(t):
        s = math.sin(2.0 * math.pi * t)
        open_ = 0.5 - 0.5 * math.cos(2.0 * math.pi * t)
        lead_abd = -side * 22.0 * open_
        trail_abd = side * 10.0 * (1.0 - open_)
        return [
            ("move", PREFIX + "Hips", Vector((side * 0.03 * s, 0.0, -0.025 * abs(s)))),
            ("rot", PREFIX + lead + "UpLeg", Y, lead_abd),
            ("rot", PREFIX + lead + "UpLeg", X, -18.0 * max(0.0, s)),
            ("rot", PREFIX + lead + "Leg", X, 30.0 * max(0.0, s)),
            ("rot", PREFIX + trail + "UpLeg", Y, trail_abd),
            ("rot", PREFIX + trail + "UpLeg", X, -14.0 * max(0.0, -s)),
            ("rot", PREFIX + trail + "Leg", X, 24.0 * max(0.0, -s)),
            ("rot", PREFIX + "Spine1", Y, side * 3.0 * s),
        ]
    return offsets


def stairs_down(t):
    s = math.sin(2.0 * math.pi * t)
    return [
        ("move", PREFIX + "Hips", Vector((0.0, 0.0, -0.06 - 0.03 * abs(s)))),
        ("rot", PREFIX + "Spine", X, 8.0),
        ("rot", PREFIX + "Head", X, 12.0),
        ("rot", PREFIX + "LeftUpLeg", X, -10.0),
        ("rot", PREFIX + "RightUpLeg", X, -10.0),
        ("rot", PREFIX + "LeftLeg", X, 18.0 + 10.0 * max(0.0, s)),
        ("rot", PREFIX + "RightLeg", X, 18.0 + 10.0 * max(0.0, -s)),
    ]


def hit_flinch(t):
    e = flinch_env(t)
    return [
        ("move", PREFIX + "Hips", Vector((0.0, 0.04 * e, -0.03 * e))),
        ("rot", PREFIX + "Spine1", X, -7.0 * e),
        ("rot", PREFIX + "Spine2", X, -10.0 * e),
        ("rot", PREFIX + "Spine2", Z, 8.0 * e),
        ("rot", PREFIX + "Head", X, -16.0 * e),
        ("rot", PREFIX + "Head", Z, 12.0 * e),
        ("rot", PREFIX + "LeftLeg", X, 8.0 * e),
        ("rot", PREFIX + "RightLeg", X, 8.0 * e),
    ]


def beacon_drop(t):
    """Squat, set the beacon on the floor with the left hand (the scanner hand), stand."""
    e = squat_env(t)
    th = 54.0 * e  # thigh forward; knee twice that, foot back so it stays flat
    return [
        ("move", PREFIX + "Hips", Vector((0.0, 0.05 * e, -0.30 * e))),
        ("rot", PREFIX + "Spine", X, 16.0 * e),
        ("rot", PREFIX + "Spine1", X, 14.0 * e),
        ("rot", PREFIX + "Head", X, 18.0 * e),
        ("rot", PREFIX + "LeftUpLeg", X, -th),
        ("rot", PREFIX + "RightUpLeg", X, -th),
        ("rot", PREFIX + "LeftLeg", X, 2.0 * th),
        ("rot", PREFIX + "RightLeg", X, 2.0 * th),
        ("rot", PREFIX + "LeftFoot", X, -th),
        ("rot", PREFIX + "RightFoot", X, -th),
        ("rot", PREFIX + "LeftArm", X, -45.0 * e),
        ("rot", PREFIX + "LeftForeArm", X, -25.0 * e),
        ("rot", PREFIX + "RightArm", X, -20.0 * e),
        ("rot", PREFIX + "RightForeArm", X, -30.0 * e),
    ]


# name: (source clip, how it is read, length in frames, offsets(t) for t in 0..1)
#   loop: the source played forward, wrapped; reverse: backwards; hold: its first frame.
CLIPS = {
    "Walk_Back": ("Walking", "reverse", None, None),
    "Strafe_Left": ("Idle", "loop", 30, strafe(+1)),
    "Strafe_Right": ("Idle", "loop", 30, strafe(-1)),
    "Stairs_Down": ("Walking", "loop", None, stairs_down),
    "Hit_Flinch": ("Idle", "hold", 14, hit_flinch),
    "Beacon_Drop": ("Idle", "hold", 40, beacon_drop),
}
LOOPING = ("Walk_Back", "Strafe_Left", "Strafe_Right", "Stairs_Down")


def parse_args(argv):
    args = argv[argv.index("--") + 1:] if "--" in argv else []
    p = argparse.ArgumentParser(prog="ines_anims.py")
    p.add_argument("--base", required=True)
    p.add_argument("--gun", required=True)
    p.add_argument("--out", required=True)
    p.add_argument("--blend", default="")
    p.add_argument("--preview", default="")
    return p.parse_args(args)


def import_glb(path):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    objs = [o for o in bpy.data.objects if o not in before]
    # The importer's bone-shape Icosphere is not part of the model.
    for o in objs:
        if o.type == "ARMATURE":
            for pb in o.pose.bones:
                if pb.custom_shape is not None:
                    shape = pb.custom_shape
                    pb.custom_shape = None
                    if shape.name in bpy.data.objects:
                        bpy.data.objects.remove(shape, do_unlink=True)
    return [o for o in bpy.data.objects if o not in before]


def set_action(arm, act):
    ad = arm.animation_data or arm.animation_data_create()
    ad.action = act
    if act is not None and hasattr(ad, "action_slot") and ad.action_slot is None and len(act.slots) > 0:
        ad.action_slot = act.slots[0]


def fix_rig(arm):
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm.data.edit_bones
    for name in DROP_BONES:
        if name in eb:
            eb.remove(eb[name])
    if HEADFRONT not in eb:
        head = eb[HEAD]
        b = eb.new(HEADFRONT)
        b.head = head.head + HEADFRONT_HEAD
        b.tail = head.head + HEADFRONT_TAIL
        b.parent = head
        b.use_deform = False
    bpy.ops.object.mode_set(mode="OBJECT")


def apply_offset(arm, off):
    pb = arm.pose.bones[off[1]]
    m = pb.matrix.copy()
    if off[0] == "move":
        pb.matrix = Matrix.Translation(off[2]) @ m
    else:
        h = m.to_translation()
        r = Matrix.Rotation(math.radians(off[3]), 4, off[2])
        pb.matrix = Matrix.Translation(h) @ r @ Matrix.Translation(-h) @ m
    bpy.context.view_layer.update()


def bake(arm, name, spec, sources):
    src_name, mode, length, offsets = spec
    src = sources[src_name]
    lo, hi = int(src.frame_range[0]), int(round(src.frame_range[1]))
    span = max(1, hi - lo)
    n = length or span
    order = [pb for pb in arm.pose.bones]  # pose.bones is parent first
    frames = []
    for f in range(n + 1):
        t = f / n
        if mode == "reverse":
            sf = hi - (f % (span + 1))
        elif mode == "loop":
            sf = lo + (f % span)
        else:
            sf = lo
        set_action(arm, src)
        bpy.context.scene.frame_set(sf)
        for off in (offsets(t) if offsets else []):
            apply_offset(arm, off)
        frames.append({pb.name: (pb.location.copy(), pb.rotation_quaternion.copy()) for pb in order})
    act = bpy.data.actions.new(name)
    act.use_fake_user = True
    set_action(arm, act)
    for f, pose in enumerate(frames):
        for pb in order:
            loc, rot = pose[pb.name]
            pb.location = loc
            pb.rotation_quaternion = rot
            pb.keyframe_insert("location", frame=f, group=pb.name)
            pb.keyframe_insert("rotation_quaternion", frame=f, group=pb.name)
    return act


def set_clips(arm, acts):
    ad = arm.animation_data or arm.animation_data_create()
    ad.action = None
    for track in list(ad.nla_tracks):
        ad.nla_tracks.remove(track)
    for act in acts:
        act.use_fake_user = True
        track = ad.nla_tracks.new()
        track.name = act.name
        strip = track.strips.new(act.name, int(act.frame_range[0]), act)
        if hasattr(strip, "action_slot") and strip.action_slot is None and len(act.slots) > 0:
            strip.action_slot = act.slots[0]


def hold_gun(arm, gun_path):
    """Parent the nail gun to her right hand, grip in the palm, nose forward (rest pose)."""
    objs = import_glb(gun_path)
    meshes = [o for o in objs if o.type == "MESH"]
    arm.data.pose_position = "REST"
    bpy.context.view_layer.update()
    bone = arm.data.bones[HAND_R]
    palm = arm.matrix_world @ (bone.head_local + (bone.tail_local - bone.head_local).normalized() * PALM_FROM_HAND)
    turn = Matrix.Rotation(math.radians(GUN_YAW_DEG), 4, "Z")
    place = Matrix.Translation(palm) @ turn @ Matrix.Translation(-GRIP_IN_GUN)
    for o in meshes:
        world = place @ o.matrix_world
        o.parent = arm
        o.parent_type = "BONE"
        o.parent_bone = HAND_R
        o.matrix_world = world
    arm.data.pose_position = "POSE"
    bpy.context.view_layer.update()
    return meshes


def preview(arm, acts, folder):
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_WORKBENCH"
    sc.display.shading.color_type = "TEXTURE"
    sc.render.resolution_x = 360
    sc.render.resolution_y = 480
    cam = bpy.data.objects.new("PreviewCam", bpy.data.cameras.new("PreviewCam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = 2.3
    cam.location = Vector((2.6, -2.6, 1.0))
    cam.rotation_euler = (Vector((0.0, 0.0, 0.9)) - cam.location).to_track_quat("-Z", "Y").to_euler()
    out = []
    for act in acts:
        set_action(arm, act)
        lo, hi = act.frame_range
        for k, t in enumerate((0.25, 0.5)):
            sc.frame_set(int(lo + (hi - lo) * t))
            sc.render.filepath = "%s/%s_%d.png" % (folder, act.name, k)
            bpy.ops.render.render(write_still=True)
            out.append(sc.render.filepath)
    set_action(arm, None)
    return out


def main():
    o = parse_args(sys.argv)
    problems, notes = [], []
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.render.fps = FPS
    objs = import_glb(o.base)
    arms = [x for x in objs if x.type == "ARMATURE"]
    if len(arms) != 1:
        problems.append("%d armatures in the base; need 1" % len(arms))
    else:
        arm = arms[0]
        sources = {a.name: a for a in bpy.data.actions}
        for spec in CLIPS.values():
            if spec[0] not in sources:
                problems.append("the base has no clip %s" % spec[0])
    if not problems:
        ad = arm.animation_data or arm.animation_data_create()
        for track in list(ad.nla_tracks):
            ad.nla_tracks.remove(track)
        fix_rig(arm)
        for a in sources.values():
            a.use_fake_user = True
        made = [bake(arm, name, spec, sources) for name, spec in CLIPS.items()]
        clips = list(sources.values()) + made
        set_clips(arm, clips)
        bpy.ops.export_scene.gltf(
            filepath=o.out, export_format="GLB", export_yup=True, export_apply=False,
            export_animations=True, export_animation_mode="NLA_TRACKS",
            export_cameras=False, export_lights=False, use_selection=False)
        notes.append("bones %d" % len(arm.data.bones))
        if o.blend or o.preview:
            gun = hold_gun(arm, o.gun)
            notes.append("nail gun in her right hand (%d meshes)" % len(gun))
            ad.action = None
            if o.preview:
                notes.append("previews %d" % len(preview(arm, made, o.preview)))
            if o.blend:
                bpy.ops.wm.save_as_mainfile(filepath=o.blend, compress=True)
    summary = {"ok": not problems, "out": o.out if not problems else None,
               "clips": [a.name for a in clips] if not problems else [], "looping_added": list(LOOPING),
               "notes": notes, "problems": problems}
    for p in problems:
        print("PROBLEM: " + p)
    print("%s %s" % (SUMMARY_TAG, json.dumps(summary)))
    return 0 if not problems else 1


if __name__ == "__main__":
    sys.exit(main())
