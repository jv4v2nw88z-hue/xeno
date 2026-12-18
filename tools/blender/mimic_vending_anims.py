"""Rigs and animates the vending machine Mimic (docs/mimic-animation.md) in headless Blender.

Input: Brian's Meshy model (a snack vending machine on four jointed spider legs, rigged by Meshy's
SmartRig: a body bone, a spine up the cabinet and three bones per leg). This script:
  1. decimates it to the enemy budget (data/meshy.json categories.enemy.max_tris);
  2. renames the bones (body, spine_1..4, top, leg_<side><end>_1..3);
  3. adds two maw bones (maw_r, maw_l) hinged at the window's outer edges and weights the front of
     the split window to them, so the maw can gape like a pair of doors;
  4. drives each leg with an IK target (feet stay planted while the body moves, the way animators
     pin spider feet) and bakes every clip to plain bone keys, then removes the IK helpers;
  5. writes one GLB with every clip as an NLA track (Godot imports them as AnimationPlayer clips).

Run (Blender, or a Python with the bpy 5.3 package):
  blender --background --python tools/blender/mimic_vending_anims.py -- \
      --src vending_monster_meshy.glb --out assets/models/enemies/enemy_mimic_meshy.glb \
      [--preview DIR] [--clips move,attack]
The model faces Blender -Y like other Meshy models; its wrapper scene turns it round in Godot
(assets/models/enemies/enemy_mimic_meshy.tscn). Lengths in metres before that scene's scale.
"""

import argparse
import json
import math
import os
import sys

FPS = 24
REPO = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))

# Meshy SmartRig bone -> readable name. Sides are the machine's own: it faces -Y, so its right is -X.
BONE_NAMES = {
    "Bone_000": "body",
    "Bone_004": "spine_1",
    "Bone_003": "spine_2",
    "Bone_002": "spine_3",
    "Bone_001": "spine_4",
    "Bone_017": "top",
    "Bone_018": "top_tip",
    "Bone_007": "leg_rf_1", "Bone_006": "leg_rf_2", "Bone_005": "leg_rf_3",
    "Bone_010": "leg_rb_1", "Bone_009": "leg_rb_2", "Bone_008": "leg_rb_3",
    "Bone_016": "leg_lf_1", "Bone_015": "leg_lf_2", "Bone_014": "leg_lf_3",
    "Bone_013": "leg_lb_1", "Bone_012": "leg_lb_2", "Bone_011": "leg_lb_3",
}
LEGS = ("rf", "lb", "lf", "rb")  # the two diagonal pairs: (rf, lb) and (lf, rb)
DIAGONAL_A = ("rf", "lb")
FRONT_LEGS = ("rf", "lf")

# The split window on the front (measured on the Meshy mesh): x range, z range, how deep the
# front plate goes, and the split line. Verts in it follow maw_r (x < split) or maw_l.
MAW_X = (-0.31, 0.21)
MAW_Z = (0.74, 1.70)
MAW_SPLIT_X = -0.03
MAW_FRONT_Y = (-0.24, -0.16)  # full weight in front of the first, none behind the second
MAW_EDGE = 0.05  # soft border, metres

# The disguise fold: where the feet tuck (under the cabinet's corners) and how far the body sinks
# onto them. The cabinet spans x -0.35..0.43, y -0.38..0.15 at mid height.
FOLD_FOOT_X = 0.30
FOLD_FOOT_Y_FRONT = -0.30
FOLD_FOOT_Y_BACK = 0.08
FOLD_FOOT_UP = 0.24
FOLD_DROP = 0.10

# Poses ------------------------------------------------------------------------------------------


def smooth(t):
    t = min(max(t, 0.0), 1.0)
    return t * t * (3.0 - 2.0 * t)


def ramp(t, t0, t1):
    if t1 <= t0:
        return 1.0 if t >= t1 else 0.0
    return smooth((t - t0) / (t1 - t0))


def keys(*pairs):
    """A curve through (t, value) pairs, eased between keys."""
    def f(t):
        if t <= pairs[0][0]:
            return pairs[0][1]
        for (t0, v0), (t1, v1) in zip(pairs, pairs[1:]):
            if t <= t1:
                return v0 + (v1 - v0) * smooth((t - t0) / (t1 - t0))
        return pairs[-1][1]
    return f


def wave(t, cycles=1.0, phase=0.0):
    return math.sin((t * cycles + phase) * 2.0 * math.pi)


def jitter(t, freq, seed):
    """A cheap tremble in [-1, 1] (two detuned sines), for shudders and death twitches."""
    return 0.6 * math.sin(t * freq * 6.283 + seed) + 0.4 * math.sin(t * freq * 1.7 * 6.283 + seed * 2.3)


class Pose:
    """One frame: the body's offset and rotation (degrees, armature space: x pitch, y roll, z yaw,
    about `pivot`), foot targets (offsets from each foot's rest point), and local bone rotations
    (degrees) for the spine, top and maw."""

    def __init__(self):
        self.body_loc = [0.0, 0.0, 0.0]
        self.body_rot = [0.0, 0.0, 0.0]
        self.pivot = None
        self.feet = {leg: [0.0, 0.0, 0.0] for leg in LEGS}
        self.bones = {}
        self.maw = 0.0  # 0 shut, 1 wide open

    def foot(self, leg, x=0.0, y=0.0, z=0.0):
        f = self.feet[leg]
        f[0] += x
        f[1] += y
        f[2] += z

    def bone(self, name, x=0.0, y=0.0, z=0.0):
        r = self.bones.setdefault(name, [0.0, 0.0, 0.0])
        r[0] += x
        r[1] += y
        r[2] += z


def side(leg):
    """+1 for the machine's left legs (+X), -1 for its right (-X)."""
    return 1.0 if leg[0] == "l" else -1.0


def end(leg):
    """+1 for the front legs (-Y), -1 for the back."""
    return 1.0 if leg[1] == "f" else -1.0


def fold(p, amount, stagger=None, t=0.0):
    """The disguise: legs curled in under the cabinet's corners and the body lowered onto them, so it
    stands like the prop vending machine on its little feet (assets/models/props/vending_machine).
    `stagger` delays legs one after another ((t0, t1) windows, 0..1)."""
    for i, leg in enumerate(LEGS):
        a = amount
        if stagger is not None:
            t0, t1 = stagger[i]
            a = amount * ramp(t, t0, t1)
        rest = REST_FEET[leg]
        tx = side(leg) * FOLD_FOOT_X - rest[0]
        ty = (FOLD_FOOT_Y_FRONT if end(leg) > 0 else FOLD_FOOT_Y_BACK) - rest[1]
        p.foot(leg, tx * a, ty * a, FOLD_FOOT_UP * a)
    p.body_loc[2] -= FOLD_DROP * (amount if stagger is None else ramp(t, stagger[0][0], stagger[-1][1]) * amount)


def stance(p, crouch=0.0, spread=0.0):
    """The awake stance: legs a little wider than rest, body a touch low (`crouch` metres)."""
    p.body_loc[2] -= crouch
    for leg in LEGS:
        rest = REST_FEET[leg]
        p.foot(leg, rest[0] * spread, rest[1] * spread * 0.5, 0.0)


def gait(p, t, stride, lift, duty=0.55, phase_b=0.5, cycles=1.0):
    """An in-place walk: diagonal pairs alternate (rf+lb, then lf+rb), like a spider's alternating
    leg sets. Each foot slides back across `stride` while planted (the game moves the body) and
    arcs forward `lift` high in the air. Returns how planted each pair is, for the body bob."""
    for leg in LEGS:
        ph = (t * cycles + (0.0 if leg in DIAGONAL_A else phase_b)) % 1.0
        if ph < duty:  # stance: front to back
            s = ph / duty
            y = (-0.5 + s) * stride  # forward is -Y, so a planted foot moves +Y
            z = 0.0
        else:  # swing: back to front, in an arc
            s = (ph - duty) / (1.0 - duty)
            e = smooth(s)
            y = (0.5 - e) * stride
            z = lift * math.sin(s * math.pi)
        p.foot(leg, side(leg) * 0.04 * math.sin(ph * 2 * math.pi), y, z)


def maw_flap(p, t, cycles, amount):
    p.maw += amount * (0.5 + 0.5 * wave(t, cycles))


# Clips: name -> (seconds, loop, fn(t) -> Pose) ----------------------------------------------------

CLIPS = {}


def clip(name, seconds, loop):
    def deco(fn):
        CLIPS[name] = (seconds, loop, fn)
        return fn
    return deco


@clip("disguise", 2.0, True)
def c_disguise(t):
    p = Pose()
    fold(p, 1.0)
    return p


@clip("idle", 3.0, True)
def c_idle(t):
    """Awake and waiting: slow breathing, weight shifting side to side, the right front leg lifts and
    taps the floor twice, the maw slowly parts and closes, the top twitches once."""
    p = Pose()
    stance(p, crouch=0.04, spread=0.05)
    p.body_loc[2] += 0.015 * wave(t, 1)
    p.body_rot[1] += 2.5 * wave(t, 1, 0.25)
    p.body_loc[0] += 0.02 * wave(t, 1, 0.25)
    p.bone("spine_2", x=1.2 * wave(t, 1, 0.1))
    p.bone("top", x=1.5 * wave(t, 1, 0.2), z=6.0 * keys((0, 0), (0.62, 0), (0.66, 1), (0.74, -0.6), (0.82, 0))(t))
    tap = keys((0, 0), (0.15, 0), (0.22, 1), (0.28, 0.1), (0.34, 1), (0.40, 0), (1, 0))(t)
    p.foot("rf", y=-0.10 * tap, z=0.16 * tap)
    p.maw += 0.18 * keys((0, 0), (0.45, 0), (0.6, 1), (0.75, 1), (0.85, 0), (1, 0))(t)
    return p


SHUDDER = keys((0, 0), (0.02, 1), (0.13, 1), (0.16, 0))


@clip("reveal", 1.2, False)
def c_reveal(t):
    """The ambush: a shudder, the legs snap out of the fold, the body heaves up, then a threat display
    (rears back, front legs high and wide, maw gaping) before it drops into its stance."""
    p = Pose()
    out = ramp(t, 0.14, 0.34)
    fold(p, 1.0 - out)
    shake = SHUDDER(t)
    p.body_loc[0] += 0.015 * shake * jitter(t, 22, 1.0)
    p.body_rot[2] += 2.0 * shake * jitter(t, 19, 2.0)
    threat = keys((0, 0), (0.3, 0), (0.48, 1), (0.8, 1), (1, 0))(t)
    p.body_loc[2] += 0.12 * threat - 0.04 * (1 - threat) * out
    p.body_loc[1] += 0.10 * threat
    p.body_rot[0] += -14.0 * threat  # front up (pitch back)
    p.pivot = "back"
    for leg in FRONT_LEGS:
        p.foot(leg, x=side(leg) * 0.25 * threat, y=-0.15 * threat, z=0.55 * threat)
    for leg in LEGS:
        if leg not in FRONT_LEGS:
            p.foot(leg, x=side(leg) * 0.12 * out, y=0.08 * threat)
    p.maw += keys((0, 0), (0.32, 0), (0.45, 1.0), (0.78, 0.85), (1, 0.15))(t)
    p.bone("top", x=-6.0 * threat)
    p.bone("spine_3", x=-3.0 * threat)
    return p


@clip("fold", 1.0, False)
def c_fold(t):
    """Going back into disguise: it lowers itself, the legs fold in one after another, and the maw
    snaps shut last."""
    p = Pose()
    stagger = [(0.05, 0.35), (0.2, 0.5), (0.3, 0.6), (0.45, 0.75)]
    fold(p, 1.0, stagger, t)
    p.body_loc[2] -= 0.04 * (1.0 - ramp(t, 0.6, 0.9))
    p.maw += keys((0, 0.2), (0.7, 0.3), (0.85, 0.0), (1, 0))(t)
    settle = keys((0, 0), (0.86, 0), (0.9, 1), (1, 0))(t)
    p.body_loc[2] -= 0.01 * settle
    return p


def move_stride():
    """The stride that keeps planted feet still at the Mimic's hunting speed (data/enemies.json)."""
    with open(os.path.join(REPO, "data", "enemies.json")) as f:
        speed = float(json.load(f)["mimic"]["move_speed_mps"])
    return speed * round(CLIPS["move"][0] * FPS) / FPS


@clip("move", 0.625, True)
def c_move(t):
    """The skitter: diagonal pairs, body low and level, a quick bob on every plant, a roll toward the
    planted side, the top lagging behind (overlap), the maw flapping."""
    p = Pose()
    stance(p, crouch=0.06, spread=0.08)
    gait(p, t, STRIDE, 0.17)
    p.body_loc[2] += 0.03 * abs(wave(t, 2, 0.1)) - 0.015
    p.body_rot[1] += 3.0 * wave(t, 1)
    p.body_rot[0] += 2.0  # leans into the run
    p.bone("top", x=2.5 * wave(t, 2, -0.15), z=2.0 * wave(t, 1, -0.1))
    p.bone("spine_2", y=1.5 * wave(t, 1, -0.05))
    maw_flap(p, t, 2, 0.12)
    return p


@clip("search", 2.4, True)
def c_search(t):
    """Lost you: body low, swaying left and right, the front legs reach out and tap the floor in turn
    as if feeling for you, the maw pulses open (tasting the air)."""
    p = Pose()
    stance(p, crouch=0.09, spread=0.1)
    p.body_rot[2] += 9.0 * wave(t, 1)
    p.body_loc[1] -= 0.03
    tap_r = keys((0, 0), (0.1, 1), (0.18, 0.3), (0.24, 1), (0.34, 0), (1, 0))(t)
    tap_l = keys((0, 0), (0.5, 0), (0.6, 1), (0.68, 0.3), (0.74, 1), (0.84, 0), (1, 0))(t)
    p.foot("rf", x=-0.08 * tap_r, y=-0.22 * tap_r, z=0.14 * tap_r)
    p.foot("lf", x=0.08 * tap_l, y=-0.22 * tap_l, z=0.14 * tap_l)
    p.maw += 0.15 + 0.12 * max(0.0, wave(t, 3))
    p.bone("top", z=5.0 * wave(t, 1, -0.08))
    return p


def turn(t, direction):
    """Turning on the spot: the feet walk round the centre in diagonal pairs while the body swings."""
    p = Pose()
    stance(p, crouch=0.06, spread=0.06)
    for leg in LEGS:
        ph = (t + (0.0 if leg in DIAGONAL_A else 0.5)) % 1.0
        rest = REST_FEET[leg]
        if ph < 0.5:
            s = ph / 0.5
            ang = math.radians(14.0) * (0.5 - s) * direction
            z = 0.0
        else:
            s = (ph - 0.5) / 0.5
            ang = math.radians(14.0) * (smooth(s) - 0.5) * direction
            z = 0.14 * math.sin(s * math.pi)
        c, sn = math.cos(ang), math.sin(ang)
        x = rest[0] * c - rest[1] * sn - rest[0]
        y = rest[0] * sn + rest[1] * c - rest[1]
        p.foot(leg, -x, -y, z)
    p.body_rot[2] += 4.0 * direction * wave(t, 2)
    p.body_loc[2] += 0.02 * abs(wave(t, 2))
    p.bone("top", z=-3.0 * direction)
    return p


@clip("turn_left", 0.8, True)
def c_turn_left(t):
    return turn(t, 1.0)


@clip("turn_right", 0.8, True)
def c_turn_right(t):
    return turn(t, -1.0)


# The attack's wind-up matches data/enemies.json mimic.attack_windup_s (0.5 s): the strike lands
# at t = WINDUP / length.
ATTACK_S = 0.75
WINDUP_T = 0.5 / ATTACK_S


@clip("attack", ATTACK_S, False)
def c_attack(t):
    """Rear and bite: it rocks back on its back legs (front legs up and wide, maw gaping, a tremble
    just before), then lunges forward, front legs stabbing down, and the maw slams shut."""
    p = Pose()
    stance(p, crouch=0.04, spread=0.06)
    w = WINDUP_T
    rear = keys((0, 0), (w * 0.8, 1), (w, 1.05), (w + 0.12, 0), (1, 0))(t)
    lunge = keys((0, 0), (w, 0), (w + 0.12, 1), (1, 0.9))(t)
    tremble = keys((0, 0), (w * 0.65, 0), (w * 0.75, 1), (w, 1), (w + 0.02, 0))(t)
    p.pivot = "back"
    p.body_rot[0] += -18.0 * rear + 10.0 * lunge
    p.body_loc[1] += 0.12 * rear - 0.32 * lunge
    p.body_loc[2] += 0.08 * rear - 0.05 * lunge
    p.body_rot[2] += 1.5 * tremble * jitter(t, 24, 0.5)
    for leg in FRONT_LEGS:
        p.foot(leg, x=side(leg) * 0.22 * rear, y=-0.10 * rear - 0.45 * lunge, z=0.6 * rear)
    for leg in LEGS:
        if leg not in FRONT_LEGS:
            p.foot(leg, y=0.05 * rear - 0.08 * lunge)
    p.maw += keys((0, 0), (w * 0.7, 1.0), (w, 1.0), (w + 0.07, 0.0), (1, 0.0))(t)
    p.bone("top", x=-5.0 * rear + 6.0 * lunge)
    return p


@clip("attack_slam", ATTACK_S, False)
def c_attack_slam(t):
    """Hammer: it crouches and lifts both front legs high over the cabinet, then drives them down
    in front of it like spikes as the body drops forward and the maw bursts open."""
    p = Pose()
    stance(p, crouch=0.04, spread=0.06)
    w = WINDUP_T
    lift = keys((0, 0), (w * 0.85, 1), (w, 1), (w + 0.08, 0), (1, 0))(t)
    slam = keys((0, 0), (w, 0), (w + 0.08, 1), (1, 1))(t)
    crouch = keys((0, 0), (w * 0.7, 1), (w, 0.6), (w + 0.08, 1.2), (1, 1))(t)
    p.body_loc[2] -= 0.08 * crouch
    p.body_loc[1] -= 0.12 * slam
    p.body_rot[0] += 8.0 * slam - 4.0 * lift
    for leg in FRONT_LEGS:
        p.foot(leg, x=-side(leg) * 0.18 * lift - side(leg) * 0.1 * slam, y=0.15 * lift - 0.5 * slam, z=0.95 * lift)
    p.maw += keys((0, 0.1), (w, 0.0), (w + 0.06, 1.0), (1, 0.7))(t)
    p.body_loc[0] += 0.01 * slam * jitter(t, 30, 3.0) * (1 - ramp(t, w + 0.1, 1))
    return p


@clip("recover", 0.9, False)
def c_recover(t):
    """After a strike: it pulls back from the lunge, gives a whole-body shake like a dog shedding
    water, and the maw grinds shut."""
    p = Pose()
    stance(p, crouch=0.04, spread=0.06)
    back = 1.0 - ramp(t, 0.0, 0.45)
    p.body_loc[1] -= 0.28 * back
    p.body_rot[0] += 9.0 * back
    p.pivot = "back"
    for leg in FRONT_LEGS:
        p.foot(leg, y=-0.40 * back)
    shake = keys((0, 0), (0.4, 0), (0.45, 1), (0.8, 0.4), (1, 0))(t)
    p.body_rot[1] += 5.0 * shake * math.sin(t * 9 * 6.283)
    p.maw += 0.5 * back + 0.1 * shake * abs(math.sin(t * 9 * 6.283))
    return p


@clip("flinch", 0.35, False)
def c_flinch(t):
    """A hit: it jolts back fast (start fast, end slow), legs splaying, maw snapping shut."""
    p = Pose()
    stance(p, crouch=0.04, spread=0.05)
    hit = keys((0, 0), (0.12, 1), (0.4, 0.7), (1, 0))(t)
    p.body_loc[1] += 0.09 * hit
    p.body_loc[2] -= 0.04 * hit
    p.body_rot[0] += -8.0 * hit
    p.body_rot[1] += 3.0 * hit
    p.bone("top", x=6.0 * hit)
    for leg in LEGS:
        p.foot(leg, x=side(leg) * 0.06 * hit)
    return p


@clip("flinch_heavy", 0.6, False)
def c_flinch_heavy(t):
    """A heavy hit: knocked sideways, the front right leg buckles and skids out, the corner drops,
    then it hauls itself level."""
    p = Pose()
    stance(p, crouch=0.04, spread=0.05)
    hit = keys((0, 0), (0.08, 1), (0.45, 0.8), (1, 0))(t)
    buckle = keys((0, 0), (0.1, 0), (0.25, 1), (0.6, 0.9), (1, 0))(t)
    p.body_loc[0] += 0.10 * hit
    p.body_loc[1] += 0.06 * hit
    p.body_loc[2] -= 0.10 * buckle
    p.body_rot[1] += -10.0 * hit - 6.0 * buckle
    p.body_rot[0] += 5.0 * buckle
    p.foot("rf", x=-0.2 * buckle, y=-0.1 * buckle)
    p.foot("lb", x=0.05 * hit)
    p.maw += 0.4 * keys((0, 0), (0.15, 1), (0.5, 0.3), (1, 0))(t)
    p.bone("top", y=-7.0 * hit)
    return p


def death_curl(p, amount, t, twitch_seed):
    """Spider legs are pushed straight by fluid pressure; when it fails they curl in under the body.
    Here every foot draws in and up under the cabinet."""
    for i, leg in enumerate(LEGS):
        rest = REST_FEET[leg]
        a = amount
        tw = 0.0
        if twitch_seed is not None and i in (0, 3):
            tw = keys((0, 0), (0.70, 0), (0.74, 1), (0.8, 0), (0.86, 0.7), (0.9, 0), (1, 0))(t)
        p.foot(leg, -rest[0] * 0.62 * a, -rest[1] * 0.45 * a, 0.42 * a + 0.12 * tw)


@clip("death", 1.6, False)
def c_death(t):
    """Its legs buckle and curl in like a dead spider's, the cabinet drops onto its little feet with a
    bounce, the maw sags open, two legs twitch."""
    p = Pose()
    drop = keys((0, 0), (0.12, 0.2), (0.32, 1.0), (0.38, 0.92), (0.45, 1.0), (1, 1))(t)
    curl = keys((0, 0), (0.1, 0), (0.5, 1.0), (1, 1))(t)
    p.body_loc[2] -= 0.22 * drop
    p.body_rot[1] += 4.0 * drop
    p.body_rot[0] += 3.0 * drop
    death_curl(p, curl, t, 1)
    p.maw += keys((0, 0), (0.3, 0.9), (0.5, 0.5), (1, 0.45))(t)
    p.bone("top", x=4.0 * drop)
    p.bone("spine_3", x=2.0 * drop)
    return p


@clip("death_flip", 1.8, False)
def c_death_flip(t):
    """It topples over onto its left side, legs curling up into the air and twitching, the maw open."""
    p = Pose()
    tip = keys((0, 0), (0.15, 0.05), (0.5, 1.0), (0.56, 0.95), (0.62, 1.0), (1, 1))(t)
    curl = keys((0, 0), (0.25, 0.3), (0.7, 1.0), (1, 1))(t)
    p.pivot = "left_edge"
    p.body_rot[1] += 84.0 * tip
    p.body_loc[2] -= 0.16 * tip
    death_curl(p, curl, t, 2)
    p.maw += keys((0, 0), (0.4, 1.0), (1, 0.6))(t)
    return p


# Rig ----------------------------------------------------------------------------------------------

REST_FEET = {}  # leg -> rest foot point (tail of leg_*_3), armature space
STRIDE = 0.84


def parse_args(argv):
    argv = argv[argv.index("--") + 1:] if "--" in argv else argv[1:]
    ap = argparse.ArgumentParser()
    ap.add_argument("--src", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--preview", default="")
    ap.add_argument("--clips", default="")
    ap.add_argument("--preview-step", type=int, default=2)
    ap.add_argument("--prop-src", default="", help="the disguise prop (the plain vending machine)")
    ap.add_argument("--prop-out", default="")
    return ap.parse_args(argv)


def budget(category="enemy"):
    with open(os.path.join(REPO, "data", "meshy.json")) as f:
        return int(json.load(f)["categories"][category]["max_tris"])


def build_prop(src, out):
    """The disguise prop: Brian's plain vending machine, decimated to the prop budget. Its wrapper
    (assets/models/enemies/enemy_mimic_disguise.tscn) turns, scales and stands it on the floor."""
    import bpy
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=src)
    mesh = next(o for o in bpy.data.objects if o.type == "MESH")
    tris = decimate(mesh, budget("prop"))
    shrink_textures("prop")
    bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_yup=True, export_cameras=False,
                              export_lights=False, export_animations=False)
    print("mimic_vending_anims: wrote %s (%d triangles)" % (out, tris))


def load(src):
    import bpy
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.fps = FPS
    bpy.ops.import_scene.gltf(filepath=src)
    for obj in list(bpy.data.objects):
        if obj.type == "MESH" and obj.data.users and not obj.vertex_groups:
            bpy.data.objects.remove(obj)  # Meshy's bone-shape icosphere
    for coll in list(bpy.data.collections):
        if coll.name.startswith("glTF_not_exported"):
            bpy.data.collections.remove(coll)
    arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    mesh = next(o for o in bpy.data.objects if o.type == "MESH")
    return arm, mesh


def shrink_textures(category):
    """Textures down to the category's texture_px (data/meshy.json), so the GLB carries no more
    than Godot imports anyway and the file stays small."""
    import bpy
    with open(os.path.join(REPO, "data", "meshy.json")) as f:
        px = int(json.load(f)["categories"][category]["texture_px"])
    for img in bpy.data.images:
        if img.size[0] > px or img.size[1] > px:
            img.scale(px, px)
            img.pack()


def decimate(mesh, max_tris):
    import bpy
    mesh.data.calc_loop_triangles()
    tris = len(mesh.data.loop_triangles)
    target = int(max_tris * 0.95)
    if tris <= target:
        return tris
    mod = mesh.modifiers.new("decimate", "DECIMATE")
    mod.ratio = target / tris
    mod.use_collapse_triangulate = True
    bpy.context.view_layer.objects.active = mesh
    bpy.ops.object.modifier_move_to_index(modifier="decimate", index=0)
    bpy.ops.object.modifier_apply(modifier="decimate")
    mesh.data.calc_loop_triangles()
    return len(mesh.data.loop_triangles)


def rename_bones(arm):
    for old, new in BONE_NAMES.items():
        arm.data.bones[old].name = new  # Blender renames the mesh's vertex groups with it


def add_bones(arm):
    """Maw hinges and, per leg, an IK target at the foot (non-deforming, removed after the bake)."""
    import bpy
    from mathutils import Vector
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm.data.edit_bones
    zc = (MAW_Z[0] + MAW_Z[1]) * 0.5
    for name, x in (("maw_r", MAW_X[0]), ("maw_l", MAW_X[1])):
        b = eb.new(name)
        b.head = Vector((x, MAW_FRONT_Y[0], zc))
        b.tail = Vector((x, MAW_FRONT_Y[0], zc + 0.3))
        b.parent = eb["spine_2"]
        b.use_deform = True
    for leg in LEGS:
        foot = eb["leg_%s_3" % leg]
        REST_FEET[leg] = tuple(foot.tail)
        b = eb.new("ik_" + leg)
        b.head = foot.tail.copy()
        b.tail = foot.tail + Vector((0, 0, 0.15))
        b.use_deform = False
    bpy.ops.object.mode_set(mode="OBJECT")
    for leg in LEGS:
        pb = arm.pose.bones["leg_%s_3" % leg]
        c = pb.constraints.new("IK")
        c.target = arm
        c.subtarget = "ik_" + leg
        c.chain_count = 3
        c.use_stretch = False
    for pb in arm.pose.bones:
        pb.rotation_mode = "QUATERNION"


def weight_maw(mesh):
    """Front plate of the split window -> maw_r / maw_l, blended over the old weights."""
    groups = {g.name: g for g in mesh.vertex_groups}
    for name in ("maw_r", "maw_l"):
        if name not in groups:
            groups[name] = mesh.vertex_groups.new(name=name)
    count = 0
    for v in mesh.data.vertices:
        co = v.co
        fx = min(ramp(co.x, MAW_X[0], MAW_X[0] + MAW_EDGE), 1.0 - ramp(co.x, MAW_X[1] - MAW_EDGE, MAW_X[1]))
        fz = min(ramp(co.z, MAW_Z[0], MAW_Z[0] + MAW_EDGE), 1.0 - ramp(co.z, MAW_Z[1] - MAW_EDGE, MAW_Z[1]))
        fy = 1.0 - ramp(co.y, MAW_FRONT_Y[0], MAW_FRONT_Y[1])
        w = fx * fz * fy
        if w <= 0.001:
            continue
        for g in v.groups:
            g.weight *= (1.0 - w)
        target = groups["maw_r" if co.x < MAW_SPLIT_X else "maw_l"]
        target.add([v.index], w, "REPLACE")
        count += 1
    return count


def limit_weights(mesh):
    """At most four bones per vertex, normalised (what glTF and Godot skin with)."""
    import bpy
    bpy.context.view_layer.objects.active = mesh
    mesh.select_set(True)
    bpy.ops.object.vertex_group_limit_total(group_select_mode="ALL", limit=4)
    bpy.ops.object.vertex_group_normalize_all(group_select_mode="ALL", lock_active=False)


# Bake ---------------------------------------------------------------------------------------------

DEFORM = None


def apply_pose(arm, pose):
    """Puts the control pose on the armature: body matrix, IK targets, local bone rotations."""
    from mathutils import Euler, Matrix, Vector
    bones = arm.data.bones
    pbs = arm.pose.bones
    for pb in pbs:
        pb.matrix_basis = Matrix.Identity(4)
    # Body: rotate about a pivot (its own head, the back feet line, or the left bottom edge).
    body = bones["body"]
    head = body.matrix_local.to_translation()
    if pose.pivot == "back":
        piv = Vector((0.0, 0.25, 0.0))
    elif pose.pivot == "left_edge":
        piv = Vector((0.45, -0.1, 0.2))
    else:
        piv = head
    rot = Euler([math.radians(a) for a in pose.body_rot], "XYZ").to_matrix().to_4x4()
    m = Matrix.Translation(Vector(pose.body_loc)) @ Matrix.Translation(piv) @ rot @ Matrix.Translation(-piv) @ body.matrix_local
    pbs["body"].matrix = m
    for leg in LEGS:
        rest = Vector(REST_FEET[leg])
        target = rest + Vector(pose.feet[leg])
        target.z = max(target.z, rest.z - 0.02)  # never through the floor
        b = bones["ik_" + leg]
        pbs["ik_" + leg].matrix = Matrix.Translation(target - b.matrix_local.to_translation()) @ b.matrix_local
    for name, r in pose.bones.items():
        pbs[name].rotation_quaternion = Euler([math.radians(a) for a in r], "XYZ").to_quaternion()
    open_deg = 32.0 * max(0.0, min(pose.maw, 1.2))
    pbs["maw_r"].rotation_quaternion = Euler((0, math.radians(open_deg), 0), "XYZ").to_quaternion()
    pbs["maw_l"].rotation_quaternion = Euler((0, math.radians(-open_deg), 0), "XYZ").to_quaternion()


def record(arm, names):
    """Each deforming bone's basis that reproduces the evaluated (IK-solved) pose."""
    import bpy
    bpy.context.view_layer.update()
    ev = arm.evaluated_get(bpy.context.evaluated_depsgraph_get())
    out = {}
    for n in names:
        b = arm.data.bones[n]
        pm = ev.pose.bones[n].matrix
        if b.parent is None:
            base = b.matrix_local
        else:
            pp = ev.pose.bones[b.parent.name].matrix
            base = pp @ b.parent.matrix_local.inverted() @ b.matrix_local
        out[n] = (base.inverted() @ pm)
    return out


def bake_all(arm, which):
    import bpy
    names = [b.name for b in arm.data.bones if b.use_deform]
    baked = {}
    for name, (seconds, loop, fn) in CLIPS.items():
        if which and name not in which:
            continue
        frames = max(2, int(round(seconds * FPS)))
        seq = []
        # A loop leaves out its closing frame (the same pose as its first): Godot's import counts
        # one frame past the last key, so the loop comes out exactly `seconds` long with no hitch.
        for f in range(frames if loop else frames + 1):
            t = f / frames
            apply_pose(arm, fn(t))
            seq.append(record(arm, names))
        baked[name] = (frames, seq)
    # Drop the helpers: constraints, IK bones.
    for pb in arm.pose.bones:
        for c in list(pb.constraints):
            pb.constraints.remove(c)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    for leg in LEGS:
        arm.data.edit_bones.remove(arm.data.edit_bones["ik_" + leg])
    bpy.ops.object.mode_set(mode="OBJECT")
    arm.animation_data_create()
    for name, (frames, seq) in baked.items():
        action = bpy.data.actions.new(name)
        arm.animation_data.action = action
        for f, mats in enumerate(seq):
            for n, mb in mats.items():
                pb = arm.pose.bones[n]
                pb.matrix_basis = mb
                pb.keyframe_insert("location", frame=f + 1, group=n)
                pb.keyframe_insert("rotation_quaternion", frame=f + 1, group=n)
                pb.keyframe_insert("scale", frame=f + 1, group=n)
        track = arm.animation_data.nla_tracks.new()
        track.name = name
        strip = track.strips.new(name, 1, action)
        if hasattr(action, "slots") and len(action.slots) > 0 and hasattr(strip, "action_slot"):
            strip.action_slot = action.slots[0]
        arm.animation_data.action = None
    for pb in arm.pose.bones:
        pb.matrix_basis.identity()
    return baked


def export(path):
    import bpy
    os.makedirs(os.path.dirname(os.path.abspath(path)), exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=path,
        export_format="GLB",
        export_yup=True,
        export_cameras=False,
        export_lights=False,
        export_animations=True,
        export_animation_mode="NLA_TRACKS",
        export_force_sampling=True,
        export_frame_step=1,
        export_optimize_animation_size=False,
        export_skins=True,
        export_def_bones=True,
    )


# Preview ------------------------------------------------------------------------------------------

def preview(arm, folder, which, step):
    """PNG frames per clip from two cameras (three-quarter and the game's steep top-down view);
    tools/blender/mimic_previews.sh turns them into GIFs."""
    import bpy
    from mathutils import Vector
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 10
    scene.cycles.device = "CPU"
    scene.cycles.use_denoising = True
    scene.render.resolution_x = 360
    scene.render.resolution_y = 360
    world = bpy.data.worlds.new("w")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.05, 0.05, 0.06, 1)
    world.node_tree.nodes["Background"].inputs[1].default_value = 1.5
    scene.world = world
    light = bpy.data.objects.new("key", bpy.data.lights.new("key", "SUN"))
    light.data.energy = 3.5
    light.rotation_euler = (0.7, 0.25, 0.9)
    scene.collection.objects.link(light)
    bpy.ops.mesh.primitive_plane_add(size=8, location=(0, 0, 0))
    floor = bpy.context.active_object
    mat = bpy.data.materials.new("floor")
    mat.use_nodes = True
    mat.node_tree.nodes["Principled BSDF"].inputs[0].default_value = (0.18, 0.18, 0.2, 1)
    floor.data.materials.append(mat)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    scene.collection.objects.link(cam)
    scene.camera = cam
    views = (("side", Vector((1.3, -1.6, 0.75)), 4.6), ("top", Vector((0.0, -0.42, 1.0)), 5.5))
    aim = Vector((0.1, -0.1, 0.8))
    for track in arm.animation_data.nla_tracks:
        if which and track.name not in which:
            continue
        for t in arm.animation_data.nla_tracks:
            t.mute = t != track
        strip = track.strips[0]
        last = int(strip.frame_end)
        for label, offset, dist in views:
            cam.location = aim + offset.normalized() * dist
            cam.rotation_euler = (aim - cam.location).to_track_quat("-Z", "Y").to_euler()
            sub = os.path.join(folder, "%s_%s" % (track.name, label))
            os.makedirs(sub, exist_ok=True)
            for f in range(1, last + 1, step):
                scene.frame_set(f)
                scene.render.filepath = os.path.join(sub, "f%03d.png" % f)
                bpy.ops.render.render(write_still=True)
    for t in arm.animation_data.nla_tracks:
        t.mute = False


def main():
    global STRIDE
    opts = parse_args(sys.argv)
    if opts.prop_src:
        build_prop(opts.prop_src, opts.prop_out)
    which = [c for c in opts.clips.split(",") if c]
    arm, mesh = load(opts.src)
    tris = decimate(mesh, budget())
    shrink_textures("enemy")
    rename_bones(arm)
    add_bones(arm)
    maw = weight_maw(mesh)
    limit_weights(mesh)
    STRIDE = move_stride()
    bake_all(arm, which)
    export(opts.out)
    print("mimic_vending_anims: wrote %s (%d triangles, %d maw verts, clips: %s)" % (
        opts.out, tris, maw, ", ".join(t.name for t in arm.animation_data.nla_tracks)))
    if opts.preview:
        preview(arm, opts.preview, which, opts.preview_step)
    return 0


if __name__ == "__main__":
    sys.exit(main())
