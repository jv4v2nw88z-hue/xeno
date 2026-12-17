# Kill sounds and gun sounds (docs/08-art-audio.md, "Kill and gun sounds", Dec 17 2026).
# Usage (from the project root): python tools/gen_combat_sfx.py [--preview DIR]
# Needs numpy and scipy (ffmpeg too for --preview). Deterministic (fixed seeds), mono, 16-bit, 44.1 kHz.
#
# What it writes:
# - assets/audio/sfx/death/<enemy>_<n>.wav: three death sounds for every enemy type (the six
#   enemies and the four act bosses), each a different design, not one sound re-pitched. Each is
#   layered the way a horror sound designer builds a creature death: a voice (glottal source
#   through vowel formants, with growl, sub-octave and drive), the flesh (wet squelches, bubbles,
#   bone cracks), the impact (the body hitting the floor) and, for the big ones, debris.
# - assets/audio/sfx/weapons/<weapon>_<n>.wav: three shots for every starting weapon, built from
#   a crack (the transient), a body (the low thump), the mechanism (bolt, pneumatic driver, pump,
#   spring) and a short tail. The game's room reverb comes from the audio buses
#   (data/audio.json bus_effects), so no sound here carries a long baked tail.
# The game picks one of the three at random, never the same one twice in a row
# (AudioStreamRandomizer, data/audio.json death_cries, data/weapons.json sounds).
#
# Checks (fails loudly): every set has three files, every pair in a set differs (spectral and
# envelope distance over DISTINCT_MIN), loudness within a set stays within LOUDNESS_SPREAD_DB,
# and no file clips. --preview writes listening montages (Ogg) of every set, with the bus reverb
# roughly imitated, so the sounds can be judged by ear before playing.
# Everything here is original synthesis (no samples, no third-party material): CC0, our own work.

import argparse
import os
import subprocess
import sys
import wave
import zlib

import numpy as np
from scipy import signal

RATE = 44100
DEATH_DIR = os.path.join("assets", "audio", "sfx", "death")
WEAPON_DIR = os.path.join("assets", "audio", "sfx", "weapons")
VARIANTS = 3
PEAK = 0.89
DISTINCT_MIN = 0.08
# A gun's three shots are the same gun: they must differ (no copies) but stay close.
GUN_DISTINCT_MIN = 0.001
GUN_ALIKE_MAX = 0.08
LOUDNESS_SPREAD_DB = 4.0


# --- Building blocks ---------------------------------------------------------------------------

def rng_for(name):
    return np.random.default_rng(zlib.crc32(("combat:" + name).encode()))


def t_axis(seconds):
    return np.arange(int(seconds * RATE)) / RATE


def n_of(seconds):
    return int(seconds * RATE)


def _sos(kind, hz, order):
    return signal.butter(order, hz, kind, fs=RATE, output="sos")


def lp(x, hz, order=4):
    return signal.sosfilt(_sos("lowpass", min(hz, RATE * 0.45), order), x)


def hp(x, hz, order=2):
    return signal.sosfilt(_sos("highpass", hz, order), x)


def bp(x, lo, hi, order=2):
    return signal.sosfilt(_sos("bandpass", [lo, min(hi, RATE * 0.45)], order), x)


def resonator(x, hz, q):
    b, a = signal.iirpeak(min(hz, RATE * 0.45), q, fs=RATE)
    return signal.lfilter(b, a, x)


def curve(points, n):
    """Piecewise-linear curve over n samples. points: (fraction 0..1, value)."""
    xs = np.array([p[0] for p in points]) * (n - 1)
    ys = np.array([p[1] for p in points], dtype=float)
    return np.interp(np.arange(n), xs, ys)


def smooth_noise(n, hz, r):
    """Slow random wobble around 0 with unit-ish spread (for jitter and contours)."""
    x = lp(r.standard_normal(n), hz, 2)
    s = np.std(x)
    return x / s if s > 0 else x


def env_exp(n, attack_s, decay_s):
    t = np.arange(n) / RATE
    a = np.clip(t / max(attack_s, 1e-4), 0.0, 1.0)
    return a * np.exp(-t / max(decay_s, 1e-4))


def env_shape(points, n):
    return np.clip(curve(points, n), 0.0, None)


def place(buf, start_s, x, gain=1.0):
    i = int(start_s * RATE)
    if i >= len(buf):
        return buf
    end = min(len(buf), i + len(x))
    buf[i:end] += x[:end - i] * gain
    return buf


def drive(x, amount):
    """Soft saturation: amount 1 = gentle, 4+ = gritty."""
    return np.tanh(x * amount) / np.tanh(amount)


def norm(x, peak=1.0):
    m = np.max(np.abs(x))
    return x * (peak / m) if m > 0 else x


def pitch_shift(x, ratio):
    """Resample: ratio < 1 lowers pitch and lengthens."""
    if abs(ratio - 1.0) < 1e-6:
        return x
    n = int(len(x) / ratio)
    return signal.resample(x, n) if n < 200000 else np.interp(np.linspace(0, len(x) - 1, n), np.arange(len(x)), x)


# Sources.

def saw_blep(f0):
    """Band-limited sawtooth (PolyBLEP) following the frequency curve f0 (Hz per sample)."""
    dt = np.clip(f0 / RATE, 1e-6, 0.45)
    phase = np.cumsum(dt) % 1.0
    y = 2.0 * phase - 1.0
    lo = phase < dt
    x = phase[lo] / dt[lo]
    y[lo] -= x + x - x * x - 1.0
    hi = phase > 1.0 - dt
    x = (phase[hi] - 1.0) / dt[hi]
    y[hi] -= x * x + x + x + 1.0
    return y


def sine_sweep(f, amp=None):
    ph = 2 * np.pi * np.cumsum(f) / RATE
    y = np.sin(ph)
    return y * amp if amp is not None else y


# Formant voice. F1..F3 (Hz) for a human-sized throat; `throat` scales them (below 1: bigger).
VOWELS = {
    "a": (730, 1090, 2440), "o": (570, 840, 2410), "u": (300, 870, 2240),
    "e": (530, 1840, 2480), "i": (270, 2290, 3010), "ae": (660, 1720, 2410),
}
FORMANT_GAINS = (1.0, 0.55, 0.28)
FORMANT_Q = (5.0, 8.0, 10.0)


def formant(src, vowel, throat):
    out = np.zeros_like(src)
    for f, g, q in zip(VOWELS[vowel], FORMANT_GAINS, FORMANT_Q):
        out += resonator(src, f * throat, q) * g
    return out


def voice(seconds, r, f0_pts, vowels, throat=1.0, breath=0.15, jitter=0.02, growl=0.0, growl_hz=45.0,
          sub=0.0, vib_hz=0.0, vib_depth=0.0, drive_amt=1.5, amp_pts=None, tilt_hz=3000.0):
    """A creature's voice: a glottal saw (with jitter, vibrato, sub-octave and growl) and breath
    noise through vowel formants that morph from vowels[0] to vowels[-1]."""
    n = n_of(seconds)
    t = np.arange(n) / RATE
    f0 = curve(f0_pts, n) * (1.0 + jitter * smooth_noise(n, 25.0, r))
    if vib_hz > 0:
        f0 *= 1.0 + vib_depth * np.sin(2 * np.pi * vib_hz * t + r.uniform(0, 6.28))
    src = saw_blep(f0)
    if sub > 0:
        src += sub * saw_blep(f0 * 0.5)
    src = lp(src, tilt_hz, 1)
    src += breath * hp(r.standard_normal(n), 300) * (0.6 + 0.4 * np.abs(smooth_noise(n, 8.0, r)))
    if growl > 0:
        g_hz = growl_hz * (1.0 + 0.2 * smooth_noise(n, 3.0, r))
        src *= 1.0 + growl * np.sin(2 * np.pi * np.cumsum(g_hz) / RATE)
    if len(vowels) == 1:
        out = formant(src, vowels[0], throat)
    else:
        # Morph through the vowels in equal steps.
        parts = [formant(src, v, throat) for v in vowels]
        pos = np.linspace(0, len(vowels) - 1, n)
        out = np.zeros(n)
        for k, part in enumerate(parts):
            w = np.clip(1.0 - np.abs(pos - k), 0.0, 1.0)
            out += part * w
    out = drive(norm(out), drive_amt)
    amp = env_shape(amp_pts if amp_pts else [(0, 0), (0.05, 1), (0.7, 0.7), (1, 0)], n)
    return out * amp


def chorus_voices(count, r, detune, **kw):
    """Several voices a little out of tune with each other (a thing with more than one throat)."""
    out = None
    for k in range(count):
        f0_pts = [(p, v * (1.0 + detune * r.uniform(-1, 1))) for p, v in kw["f0_pts"]]
        args = dict(kw)
        args["f0_pts"] = f0_pts
        v = voice(r=r, **args)
        out = v if out is None else out + v
    return out / count


# Flesh, bone and impacts.

def squelch(seconds, r, blobs=6, lo=140.0, hi=900.0, q=5.0, blob_s=(0.03, 0.12)):
    """Wet flesh: short noise blobs, each rung through a resonance that drops as it dies."""
    n = n_of(seconds)
    out = np.zeros(n)
    for _ in range(blobs):
        length = r.uniform(*blob_s)
        m = n_of(length)
        f = r.uniform(lo, hi)
        noise = r.standard_normal(m) * env_exp(m, 0.003, length * 0.35)
        blob = resonator(noise, f, q) + 0.4 * resonator(noise, f * 0.55, q)
        blob = pitch_shift(blob, r.uniform(0.7, 1.0))
        place(out, r.uniform(0, max(seconds - length, 0.001)), blob, r.uniform(0.4, 1.0))
    return lp(out, 2500.0, 2)


def bubbles(seconds, r, count=12, lo=180.0, hi=700.0):
    """Gurgling: little rising chirps (a bubble's pitch rises as it collapses)."""
    n = n_of(seconds)
    out = np.zeros(n)
    for _ in range(count):
        length = r.uniform(0.015, 0.05)
        m = n_of(length)
        f0 = r.uniform(lo, hi)
        f = f0 * (1.0 + np.linspace(0, r.uniform(0.6, 1.6), m))
        place(out, r.uniform(0, max(seconds - length, 0.001)), sine_sweep(f) * env_exp(m, 0.002, length * 0.3),
              r.uniform(0.3, 1.0))
    return out


def cracks(seconds, r, count=5, lo=1500.0, hi=6000.0):
    """Bone or carapace breaking: clusters of sharp, bright clicks."""
    n = n_of(seconds)
    out = np.zeros(n)
    for _ in range(count):
        m = n_of(r.uniform(0.002, 0.008))
        click = r.standard_normal(m) * env_exp(m, 0.0002, m / RATE * 0.3)
        click = resonator(click, r.uniform(lo, hi), 3.0) + click * 0.3
        place(out, r.uniform(0, max(seconds - 0.01, 0.001)), click, r.uniform(0.5, 1.0))
    return hp(out, 800.0)


def thud(r, f_hi=90.0, f_lo=42.0, decay_s=0.14, seconds=0.4, slap=0.4):
    """A body hitting a concrete floor: a falling low sine and a short dull slap."""
    n = n_of(seconds)
    body = sine_sweep(curve([(0, f_hi), (0.3, f_lo), (1, f_lo * 0.9)], n)) * env_exp(n, 0.002, decay_s)
    noise = lp(r.standard_normal(n), 400.0, 2) * env_exp(n, 0.001, decay_s * 0.4)
    return drive(body + slap * norm(noise), 1.5)


def modal(seconds, r, base_hz, ratios=(1.0, 2.76, 5.40, 8.93, 13.34), decay_s=0.4, bright=0.5):
    """Struck metal: inharmonic partials, higher ones dying faster."""
    n = n_of(seconds)
    t = np.arange(n) / RATE
    out = np.zeros(n)
    for k, ratio in enumerate(ratios):
        f = base_hz * ratio * (1.0 + 0.004 * r.standard_normal())
        if f > RATE * 0.45:
            continue
        out += np.sin(2 * np.pi * f * t + r.uniform(0, 6.28)) * np.exp(-t / (decay_s / (1.0 + k * 0.8))) * bright ** k
    return out * np.clip(t / 0.0008, 0, 1)


def rumble(seconds, r, hz=90.0, amp_pts=None):
    n = n_of(seconds)
    x = lp(r.standard_normal(n), hz, 4)
    return norm(x) * env_shape(amp_pts or [(0, 0), (0.1, 1), (1, 0)], n)


def arc(seconds, r, hum_hz=110.0, amp_pts=None):
    """Electrical arcing: a buzzing hum and crackle that cut in and out."""
    n = n_of(seconds)
    t = np.arange(n) / RATE
    gate = (smooth_noise(n, 30.0, r) > r.uniform(-0.3, 0.4)).astype(float)
    gate = lp(gate, 400.0, 1)
    crackle = bp(r.standard_normal(n), 1800.0, 9000.0) * gate
    hum = np.sign(np.sin(2 * np.pi * hum_hz * t)) * 0.3
    hum = lp(hum, 2500.0, 2) * (0.5 + 0.5 * gate)
    return norm(crackle + hum) * env_shape(amp_pts or [(0, 1), (1, 0)], n)


def debris(seconds, r, count=10, base_lo=300.0, base_hi=1200.0):
    """Bits of metal and rubble falling: small modal hits, sparser and quieter as they settle."""
    n = n_of(seconds)
    out = np.zeros(n)
    for k in range(count):
        start = seconds * (k / count) ** 0.7 * r.uniform(0.85, 1.0)
        hit = modal(0.25, r, r.uniform(base_lo, base_hi), decay_s=r.uniform(0.05, 0.15), bright=0.6)
        place(out, start, hit, r.uniform(0.3, 1.0) * (1.0 - 0.6 * k / count))
    return out


def tail(seconds, r, hz=1500.0, decay_s=0.15):
    n = n_of(seconds)
    return lp(r.standard_normal(n), hz, 2) * env_exp(n, 0.002, decay_s)


def mix(seconds, layers):
    """layers: (start_s, sound, gain). Returns the sum: at least `seconds` long, longer if a layer
    runs past it (never cut off mid-sound)."""
    length = max([n_of(seconds)] + [n_of(start) + len(x) for start, x, _ in layers])
    out = np.zeros(length)
    for start, x, gain in layers:
        place(out, start, x, gain)
    return out


# --- Death sounds ------------------------------------------------------------------------------
# Each enemy type: three designs. Comments say what each one should sound like.

def drifter(v, r):
    # Shambling infected crew. Human throats, gone wrong.
    if v == 1:
        # A choking gurgle that sinks into a wet collapse.
        vo = voice(1.3, r, [(0, 150), (0.3, 120), (1, 70)], ["a", "o", "u"], throat=0.85, growl=0.5, growl_hz=38,
                   sub=0.3, breath=0.3, drive_amt=2.5, amp_pts=[(0, 0), (0.04, 1), (0.5, 0.8), (1, 0)])
        return mix(1.6, [(0, vo, 1.0), (0.1, bubbles(1.0, r, 18), 0.35), (0.9, thud(r), 0.8),
                         (0.85, squelch(0.5, r, 4), 0.5)])
    if v == 2:
        # A long rattling death moan, falling and running out of air.
        vo = voice(1.9, r, [(0, 105), (0.6, 92), (1, 55)], ["o", "a", "u"], throat=0.8, growl=0.8, growl_hz=24,
                   sub=0.5, breath=0.35, jitter=0.04, drive_amt=2.0, amp_pts=[(0, 0), (0.1, 1), (0.75, 0.6), (1, 0)])
        return mix(2.1, [(0, vo, 1.0), (1.55, thud(r, decay_s=0.18), 0.7)])
    # A strangled shriek cut short, a crack and the drop.
    vo = voice(0.55, r, [(0, 420), (0.25, 520), (1, 260)], ["ae", "a"], throat=0.95, growl=0.35, growl_hz=60,
               breath=0.4, jitter=0.05, drive_amt=3.5, amp_pts=[(0, 0), (0.03, 1), (0.8, 0.9), (1, 0)])
    return mix(1.2, [(0, vo, 1.0), (0.5, cracks(0.12, r, 6), 0.6), (0.52, squelch(0.4, r, 5), 0.5),
                     (0.62, thud(r), 0.9)])


def sponge(v, r):
    # A pulse-drinking mass: no throat, all tissue and fluid.
    if v == 1:
        # It deflates: a long wet squelch and bubbling, the air leaving through slime.
        sq = squelch(1.4, r, 14, 90, 500, q=6, blob_s=(0.06, 0.2))
        breath = bp(r.standard_normal(n_of(1.4)), 200, 900) * env_shape([(0, 0), (0.1, 1), (1, 0)], n_of(1.4))
        return mix(1.5, [(0, sq, 1.0), (0, bubbles(1.4, r, 30, 90, 350), 0.6), (0, resonator(breath, 260, 4), 0.5)])
    if v == 2:
        # An implosion: everything sucked inward (reversed swell), then a deep wet slap.
        swell = squelch(0.8, r, 10, 80, 400, q=5)[::-1] * env_shape([(0, 0), (1, 1)], n_of(0.8))
        moan = voice(0.8, r, [(0, 50), (1, 75)], ["u", "o"], throat=0.55, growl=0.6, growl_hz=18, sub=0.6,
                     amp_pts=[(0, 0), (1, 1)], drive_amt=2.0)
        return mix(1.4, [(0, swell, 0.9), (0, moan, 0.5), (0.8, thud(r, 70, 30, 0.22), 1.0),
                         (0.8, squelch(0.5, r, 6, 100, 600), 0.7)])
    # It bursts: a tearing rupture, a spatter of wet bits and a hiss of gas.
    rupture = norm(squelch(0.25, r, 8, 200, 1400, q=3, blob_s=(0.01, 0.05)))
    spatter = squelch(0.9, r, 20, 300, 2000, q=4, blob_s=(0.01, 0.04)) * env_shape([(0, 1), (1, 0)], n_of(0.9))
    hiss = hp(r.standard_normal(n_of(1.0)), 2500) * env_shape([(0, 0), (0.05, 1), (1, 0)], n_of(1.0))
    return mix(1.3, [(0, rupture, 1.0), (0, thud(r, 110, 50, 0.1), 0.8), (0.08, spatter, 0.7), (0.1, hiss, 0.25)])


def stalker(v, r):
    # A fast lone hunter: sharp, high, animal.
    if v == 1:
        # A piercing shriek that stops dead, then the snap of its neck.
        vo = voice(0.7, r, [(0, 900), (0.3, 1150), (1, 1000)], ["i", "ae"], throat=1.1, growl=0.25, growl_hz=70,
                   breath=0.3, vib_hz=11, vib_depth=0.03, drive_amt=4.0, amp_pts=[(0, 0), (0.02, 1), (0.97, 0.9), (1, 0)])
        return mix(1.1, [(0, vo, 1.0), (0.7, cracks(0.06, r, 5, 1000, 4000), 1.0), (0.72, thud(r, 120, 60, 0.08), 0.6)])
    if v == 2:
        # A snarling screech sliding down into a rasp.
        vo = voice(1.3, r, [(0, 780), (0.4, 520), (1, 140)], ["ae", "a", "o"], throat=1.0, growl=0.7, growl_hz=55,
                   breath=0.45, jitter=0.06, drive_amt=3.0, amp_pts=[(0, 0), (0.03, 1), (0.6, 0.7), (1, 0)])
        return mix(1.5, [(0, vo, 1.0), (1.1, thud(r), 0.6)])
    # Chittering clicks breaking up, a choked rattle and a wet drop.
    n = n_of(0.9)
    clicks = np.zeros(n)
    rate = curve([(0, 45), (1, 12)], n)
    ph = np.cumsum(rate) / RATE
    hits = np.flatnonzero(np.diff(np.floor(ph)) > 0)
    for i in hits:
        m = n_of(0.006)
        c = resonator(r.standard_normal(m) * env_exp(m, 0.0002, 0.0015), r.uniform(1800, 3200), 4)
        place(clicks, i / RATE, c, r.uniform(0.5, 1.0) * (1 - i / n))
    rattle = voice(0.7, r, [(0, 200), (1, 90)], ["a", "u"], throat=0.95, growl=0.9, growl_hz=30, breath=0.5,
                   drive_amt=3.0, amp_pts=[(0, 0), (0.1, 1), (1, 0)])
    return mix(1.6, [(0, clicks, 1.0), (0.5, rattle, 0.8), (1.1, squelch(0.4, r, 5), 0.6), (1.15, thud(r), 0.7)])


def mimic(v, r):
    # Wears the walls. Its death gives away that it was never a wall.
    if v == 1:
        # A stuttering scream from several mouths at once, out of tune.
        n = n_of(1.0)
        vo = chorus_voices(4, r, 0.08, seconds=1.0, f0_pts=[(0, 480), (0.5, 600), (1, 300)], vowels=["a", "i", "a"],
                           throat=1.0, growl=0.3, breath=0.3, drive_amt=3.0, amp_pts=[(0, 0), (0.03, 1), (0.8, 0.8), (1, 0)])
        stutter = 0.35 + 0.65 * (np.sin(2 * np.pi * curve([(0, 14), (1, 6)], n).cumsum() / RATE) > -0.2)
        return mix(1.3, [(0, vo * lp(stutter, 300, 1), 1.0), (0.95, thud(r, 100, 50), 0.6)])
    if v == 2:
        # Plaster and concrete crumble off it as it shrieks.
        vo = voice(0.9, r, [(0, 650), (0.2, 800), (1, 350)], ["ae", "o"], throat=0.9, growl=0.4, breath=0.4,
                   drive_amt=3.0, amp_pts=[(0, 0), (0.03, 1), (0.7, 0.6), (1, 0)])
        crumble = debris(1.3, r, 18, 900, 3000) + 0.5 * lp(r.standard_normal(n_of(1.3)), 1200, 2) * env_shape(
            [(0, 0), (0.05, 1), (1, 0)], n_of(1.3))
        return mix(1.5, [(0, vo, 0.9), (0.05, crumble, 0.6), (0.9, thud(r, 80, 40), 0.8)])
    # A scream that is sucked backwards into itself, then silence and a soft drop.
    vo = voice(0.9, r, [(0, 350), (0.6, 700), (1, 500)], ["o", "a", "i"], throat=1.0, growl=0.5, breath=0.4,
               drive_amt=3.0, amp_pts=[(0, 0), (0.1, 0.5), (0.85, 1), (1, 0)])
    rev = vo[::-1] * env_shape([(0, 0), (0.9, 1), (1, 0.6)], len(vo))
    return mix(1.4, [(0, rev, 1.0), (0.9, squelch(0.3, r, 4), 0.6), (1.0, thud(r, 90, 45), 0.6)])


def listener(v, r):
    # Blind, built to hear pulses. Wide, low, a resonant skull.
    if v == 1:
        # A hollow howl that rings in its own skull and collapses to a hum.
        vo = voice(1.6, r, [(0, 240), (0.3, 260), (1, 80)], ["u", "o", "u"], throat=0.75, growl=0.2, breath=0.2,
                   sub=0.3, vib_hz=5, vib_depth=0.02, drive_amt=1.8, amp_pts=[(0, 0), (0.05, 1), (0.6, 0.7), (1, 0)])
        ring = resonator(vo, 420, 30) * 0.8 + resonator(vo, 1260, 40) * 0.4
        return mix(1.8, [(0, vo + norm(ring) * 0.5, 1.0), (1.4, thud(r, 80, 40, 0.2), 0.7)])
    if v == 2:
        # A squeal like audio feedback that tears into a wet pop.
        n = n_of(0.9)
        fb = sine_sweep(curve([(0, 1800), (0.6, 2600), (1, 3100)], n)) * env_shape([(0, 0), (0.2, 0.6), (1, 1)], n)
        fb += 0.4 * sine_sweep(curve([(0, 1810), (1, 3080)], n))
        fb = drive(fb, 2.0)
        vo = voice(0.9, r, [(0, 300), (1, 520)], ["o", "i"], throat=0.9, growl=0.3, drive_amt=2.5,
                   amp_pts=[(0, 0), (0.1, 0.6), (1, 1)])
        return mix(1.4, [(0, fb, 0.35), (0, vo, 0.8), (0.9, squelch(0.3, r, 6, 200, 1200, q=3), 1.0),
                         (0.92, thud(r), 0.8)])
    # A low throat warble that pops and bubbles out.
    vo = voice(1.1, r, [(0, 130), (1, 70)], ["o", "u"], throat=0.7, growl=0.9, growl_hz=9, sub=0.4, breath=0.25,
               drive_amt=2.0, amp_pts=[(0, 0), (0.08, 1), (0.8, 0.8), (1, 0)])
    return mix(1.5, [(0, vo, 1.0), (0.5, bubbles(0.9, r, 25, 120, 400), 0.5), (1.0, thud(r, 70, 35, 0.16), 0.8)])


def swarm(v, r):
    # Small, many, fragile. Short, so a crowd dying doesn't turn to mush.
    if v == 1:
        # A squeak and a squish.
        vo = voice(0.16, r, [(0, 1300), (1, 1700)], ["i"], throat=1.3, growl=0.2, breath=0.3, drive_amt=3.0,
                   amp_pts=[(0, 0), (0.1, 1), (1, 0)])
        return mix(0.4, [(0, vo, 0.8), (0.12, squelch(0.2, r, 4, 300, 1500, q=3, blob_s=(0.02, 0.06)), 1.0)])
    if v == 2:
        # An insect buzz that splats.
        n = n_of(0.22)
        buzz = bp(saw_blep(curve([(0, 220), (1, 160)], n)), 400, 4000) * env_shape([(0, 0.3), (0.5, 1), (1, 0)], n)
        splat = norm(squelch(0.18, r, 5, 400, 2000, q=2.5, blob_s=(0.01, 0.04)))
        return mix(0.45, [(0, buzz, 0.6), (0.2, splat, 1.0), (0.2, cracks(0.05, r, 3, 2500, 7000), 0.5)])
    # Its sac pops with a dull wet bang and the gas whistles out of it, dying away.
    pop = thud(r, 260, 120, 0.03, 0.15, 0.8)
    n = n_of(0.45)
    whistle = bp(r.standard_normal(n), 600, 3000) * env_shape([(0, 0), (0.08, 1), (1, 0)], n)
    whistle = resonator(whistle, 1400, 12) + 0.3 * whistle
    return mix(0.55, [(0, pop, 1.0), (0, squelch(0.1, r, 3, 150, 500), 0.6), (0.03, norm(whistle), 0.45)])


def boss_act1(v, r):
    # THE FOREMAN: a huge thing grown out of a pump-hall worker, pipes and plating in its flesh.
    if v == 1:
        # A huge roar falling, pipes clanging off it, the floor shaking as it drops.
        vo = voice(2.6, r, [(0, 95), (0.2, 110), (1, 40)], ["a", "o", "u"], throat=0.55, growl=0.7, growl_hz=28,
                   sub=0.7, breath=0.3, drive_amt=2.5, amp_pts=[(0, 0), (0.05, 1), (0.6, 0.8), (1, 0)])
        return mix(3.2, [(0, vo, 1.0), (0.4, debris(2.0, r, 12, 200, 700), 0.5), (2.3, thud(r, 70, 28, 0.35, 0.9), 1.0),
                         (2.3, rumble(0.9, r, 70), 0.6)])
    if v == 2:
        # It screams through a broken respirator: a metallic, grinding voice and a long hiss.
        vo = voice(2.2, r, [(0, 160), (0.5, 140), (1, 60)], ["ae", "a", "o"], throat=0.6, growl=0.5, growl_hz=40,
                   sub=0.5, breath=0.5, drive_amt=3.0, amp_pts=[(0, 0), (0.04, 1), (0.7, 0.7), (1, 0)])
        metal = resonator(vo, 1400, 25) + resonator(vo, 2300, 30)
        hiss = hp(r.standard_normal(n_of(2.4)), 3000) * env_shape([(0, 0), (0.3, 0.4), (0.8, 1), (1, 0)], n_of(2.4))
        return mix(2.9, [(0, vo + norm(metal) * 0.4, 1.0), (0.4, hiss, 0.2), (2.0, thud(r, 80, 30, 0.3), 0.9),
                         (2.05, modal(0.8, r, 140, decay_s=0.6), 0.4)])
    # Its plating tears: a shriek of metal, a wet roar, chains and a heavy fall.
    n = n_of(0.8)
    tear = bp(r.standard_normal(n), 600, 4000) * env_shape([(0, 0), (0.1, 1), (1, 0)], n)
    tear = resonator(tear, curve([(0, 1800), (1, 700)], n).mean(), 6) + tear * 0.3
    vo = voice(2.0, r, [(0, 75), (0.3, 90), (1, 45)], ["o", "a", "u"], throat=0.5, growl=0.9, growl_hz=20, sub=0.8,
               breath=0.3, drive_amt=2.5, amp_pts=[(0, 0), (0.1, 1), (0.7, 0.7), (1, 0)])
    return mix(3.0, [(0, norm(tear), 0.7), (0.2, vo, 1.0), (0.3, squelch(1.0, r, 10, 80, 400), 0.5),
                     (1.7, debris(1.2, r, 14, 300, 900), 0.5), (2.0, thud(r, 65, 26, 0.4, 0.9), 1.0)])


def boss_act2(v, r):
    # THE HOST: thin and fast, wearing the crew it took. Many voices in one body.
    if v == 1:
        # A wailing choir of the crew it absorbed, falling apart one voice at a time.
        n = n_of(2.4)
        vo = chorus_voices(5, r, 0.12, seconds=2.4, f0_pts=[(0, 430), (0.3, 490), (1, 170)], vowels=["e", "i", "a"],
                           throat=1.05, growl=0.2, breath=0.3, vib_hz=5.5, vib_depth=0.04, drive_amt=2.0,
                           amp_pts=[(0, 0), (0.08, 1), (0.7, 0.6), (1, 0)])
        # Voices drop out one by one: the wail flickers thinner as it falls.
        flicker = lp((smooth_noise(n, 9.0, r) > curve([(0, -1.5), (1, 0.8)], n)).astype(float), 200, 1)
        return mix(2.8, [(0, vo * (0.3 + 0.7 * flicker), 1.0), (0.2, squelch(2.0, r, 16, 200, 900), 0.4),
                         (2.1, thud(r, 90, 40, 0.2), 0.8), (2.1, cracks(0.3, r, 8), 0.5)])
    if v == 2:
        # It tears open: wet ripping, a high scream that splits in two.
        hi_a = voice(1.4, r, [(0, 700), (1, 900)], ["ae", "i"], throat=1.0, growl=0.3, drive_amt=3.0, breath=0.4,
                     amp_pts=[(0, 0), (0.03, 1), (1, 0)])
        hi_b = voice(1.4, r, [(0, 700), (1, 420)], ["ae", "a"], throat=0.9, growl=0.4, drive_amt=3.0, breath=0.4,
                     amp_pts=[(0, 0), (0.2, 0.3), (0.4, 1), (1, 0)])
        rip = squelch(1.6, r, 22, 150, 1200, q=3, blob_s=(0.02, 0.08))
        return mix(2.4, [(0, hi_a + hi_b, 0.9), (0.1, rip, 0.7), (1.6, thud(r, 100, 45, 0.18), 0.8)])
    # A whisper of many mouths swells to a shriek and is cut, then the bones fold.
    whisper = chorus_voices(4, r, 0.15, seconds=1.4, f0_pts=[(0, 200), (1, 260)], vowels=["e", "a"], throat=1.1,
                            breath=1.5, growl=0.0, drive_amt=1.2, amp_pts=[(0, 0), (1, 1)])
    shriek = voice(0.6, r, [(0, 600), (1, 1100)], ["a", "i"], throat=1.0, growl=0.5, breath=0.5, drive_amt=4.0,
                   amp_pts=[(0, 0.3), (0.1, 1), (0.98, 1), (1, 0)])
    return mix(2.8, [(0, whisper, 0.6), (1.3, shriek, 1.0), (1.9, cracks(0.4, r, 14, 1200, 5000), 0.7),
                     (2.0, thud(r, 90, 40, 0.2), 0.8)])


def boss_act3(v, r):
    # THE ARRAY: a slow machine-thing grown round the old scanner. Half meat, half hardware.
    if v == 1:
        # It powers down: a whine falling, electrical arcing and a dying scan ping.
        n = n_of(2.6)
        whine = sine_sweep(curve([(0, 1400), (1, 90)], n)) * env_shape([(0, 1), (0.8, 0.6), (1, 0)], n)
        whine = drive(whine + 0.3 * sine_sweep(curve([(0, 2810), (1, 182)], n)), 1.5)
        pings = np.zeros(n)
        for k, start in enumerate([0.2, 0.7, 1.3, 2.0]):
            pm = n_of(0.3)
            place(pings, start, sine_sweep(np.full(pm, 1200 - k * 220)) * env_exp(pm, 0.002, 0.08), 1.0 - k * 0.2)
        return mix(2.9, [(0, whine, 0.5), (0, arc(1.8, r, 120, [(0, 1), (0.6, 0.6), (1, 0)]), 0.4), (0, pings, 0.5),
                         (0.1, voice(1.6, r, [(0, 140), (1, 60)], ["o", "u"], throat=0.6, growl=0.6, sub=0.4,
                                     drive_amt=2.0), 0.5), (2.3, thud(r, 80, 30, 0.3), 0.8)])
    if v == 2:
        # An electric screech through flesh: a voice fed through a blown speaker.
        vo = voice(1.8, r, [(0, 420), (0.3, 520), (1, 110)], ["ae", "a", "o"], throat=0.8, growl=0.6, growl_hz=60,
                   breath=0.3, drive_amt=6.0, amp_pts=[(0, 0), (0.03, 1), (0.7, 0.7), (1, 0)])
        crushed = np.round(vo * 8) / 8  # a bit-crushed speaker
        return mix(2.6, [(0, crushed, 0.9), (0, arc(2.0, r, 100), 0.35), (1.6, modal(1.0, r, 90, decay_s=0.8), 0.5),
                         (1.7, thud(r, 70, 30, 0.3), 0.8)])
    # Grinding gears seize, the meat tears off the frame, the scanner rings once and stops.
    n = n_of(1.5)
    grind = bp(saw_blep(curve([(0, 60), (0.7, 45), (1, 20)], n) * (1 + 0.3 * smooth_noise(n, 6, r))), 100, 3000)
    grind *= env_shape([(0, 0.2), (0.2, 1), (1, 0)], n)
    return mix(2.8, [(0, drive(grind, 2.0), 0.6), (0.4, squelch(1.0, r, 12, 100, 600), 0.6),
                     (0.5, voice(1.2, r, [(0, 200), (1, 70)], ["a", "u"], throat=0.65, growl=0.8, drive_amt=2.5), 0.6),
                     (1.6, modal(1.2, r, 220, decay_s=1.0, bright=0.7), 0.7), (1.7, thud(r, 75, 30, 0.3), 0.8)])


def boss_act4(v, r):
    # THE DEEP: the huge thing in the cavern that answers the pulses. Everything low and vast.
    if v == 1:
        # A sub-bass roar that shakes the cave, and rock coming down.
        vo = voice(3.2, r, [(0, 55), (0.2, 62), (1, 28)], ["o", "a", "u"], throat=0.4, growl=0.8, growl_hz=14,
                   sub=0.9, breath=0.3, drive_amt=2.5, tilt_hz=1500, amp_pts=[(0, 0), (0.08, 1), (0.6, 0.8), (1, 0)])
        return mix(4.0, [(0, vo, 1.0), (0, rumble(3.8, r, 60, [(0, 0), (0.3, 1), (1, 0)]), 0.6),
                         (1.2, debris(2.4, r, 16, 150, 500), 0.4), (3.0, thud(r, 55, 22, 0.5, 1.0), 1.0)])
    if v == 2:
        # It answers one last pulse: a deep sonar-like call that bends and breaks into a groan.
        n = n_of(1.6)
        call = sine_sweep(curve([(0, 180), (0.5, 220), (1, 70)], n)) * env_shape([(0, 0), (0.05, 1), (1, 0)], n)
        call = drive(call + 0.4 * sine_sweep(curve([(0, 362), (1, 138)], n)), 2.0)
        groan = voice(2.4, r, [(0, 70), (1, 32)], ["a", "o", "u"], throat=0.42, growl=0.9, growl_hz=11, sub=0.8,
                      breath=0.2, drive_amt=2.0, tilt_hz=1400, amp_pts=[(0, 0), (0.15, 1), (1, 0)])
        return mix(4.0, [(0, call, 0.7), (1.2, groan, 1.0), (1.3, rumble(2.5, r, 50), 0.5),
                         (3.3, thud(r, 50, 20, 0.5), 0.9)])
    # A gargantuan wet exhale, bubbling slime, then the body settles like a landslide.
    n = n_of(2.4)
    exhale = lp(r.standard_normal(n), 700, 2) * env_shape([(0, 0), (0.15, 1), (1, 0)], n)
    exhale = resonator(exhale, 160, 3) + resonator(exhale, 330, 4) * 0.5
    vo = voice(2.4, r, [(0, 45), (1, 30)], ["u", "o"], throat=0.4, growl=0.6, growl_hz=8, sub=0.9, breath=0.6,
               drive_amt=2.0, tilt_hz=1200)
    return mix(4.0, [(0, norm(exhale), 0.7), (0, vo, 0.7), (0.4, bubbles(2.0, r, 40, 70, 260), 0.6),
                     (2.2, rumble(1.8, r, 55, [(0, 1), (1, 0)]), 0.8), (2.2, debris(1.6, r, 12, 120, 400), 0.4),
                     (2.3, thud(r, 50, 20, 0.6, 1.0), 1.0)])


DEATHS = {
    "drifter": drifter, "sponge": sponge, "stalker": stalker, "mimic": mimic, "listener": listener,
    "swarm": swarm, "boss_act1": boss_act1, "boss_act2": boss_act2, "boss_act3": boss_act3, "boss_act4": boss_act4,
}


# --- Gun sounds --------------------------------------------------------------------------------

def crack(r, seconds=0.03, lo=1200.0, decay_s=0.006):
    n = n_of(seconds)
    x = hp(r.standard_normal(n), lo) * env_exp(n, 0.0002, decay_s)
    return x


def body(r, f_hi, f_lo, decay_s, seconds=0.35, noise_hz=2000.0):
    n = n_of(seconds)
    s = sine_sweep(curve([(0, f_hi), (0.15, f_lo), (1, f_lo * 0.8)], n)) * env_exp(n, 0.0005, decay_s)
    noise = lp(r.standard_normal(n), noise_hz, 2) * env_exp(n, 0.0005, decay_s * 0.6)
    return s + norm(noise) * 0.7


def mech_clicks(r, times, lo=2500.0, hi=6000.0, ring_hz=None):
    """Small metal parts moving: clicks at `times` (s), each with a little ring."""
    out = np.zeros(n_of(max(times) + 0.1))
    for t0 in times:
        m = n_of(0.004)
        c = r.standard_normal(m) * env_exp(m, 0.0001, 0.0008)
        c = resonator(c, r.uniform(lo, hi), 4.0) + c * 0.5
        place(out, t0, c, r.uniform(0.6, 1.0))
        if ring_hz:
            place(out, t0, modal(0.08, r, ring_hz * r.uniform(0.95, 1.05), decay_s=0.03, bright=0.5), 0.3)
    return out


def assault_rifle(v, r):
    # WARDEN-7's M16-style rifle: a hard, supersonic 5.56 crack, a tight punchy body and the bolt
    # carrier slamming home. Short, because it fires ten times a second.
    pitch = (1.0, 0.94, 1.06)[v - 1]
    shot = mix(0.42, [
        (0, crack(r, 0.03, 1800, 0.005), 1.0),
        (0.0005, body(r, 210 * pitch, 95 * pitch, 0.045, 0.3, 3500), 0.9),
        (0.003, mech_clicks(r, [0.0, 0.035 + 0.004 * v], 2800, 6000, 1900 * pitch), 0.35),
        (0.01, tail(0.4, r, 2200, 0.07), 0.25),
    ])
    return drive(norm(shot), 2.5)


def nail_gun(v, r):
    # Ines's pneumatic nail gun (quiet): a sharp puff of compressed air, the driver striking with a
    # metallic thwack, the nail ringing, and the compressor hissing back.
    n = n_of(0.08)
    puff = bp(r.standard_normal(n), 1500, 7000) * env_exp(n, 0.001, 0.015)
    driver = body(r, 330 * (1 + 0.05 * (v - 2)), 180, 0.025, 0.2, 2500)
    ring = modal(0.35, r, (2600, 2900, 3300)[v - 1], ratios=(1.0, 1.51, 2.42, 3.1), decay_s=0.12, bright=0.6)
    hiss_n = n_of(0.35)
    hiss = hp(r.standard_normal(hiss_n), 4000) * env_shape([(0, 0), (0.15, 1), (1, 0)], hiss_n)
    shot = mix(0.45, [(0, puff, 0.7), (0.004, driver, 1.0), (0.006, ring, 0.35), (0.06, hiss, 0.06),
                      (0.004, mech_clicks(r, [0.0, 0.05], 3000, 6000), 0.4)])
    return drive(norm(shot), 1.8)


def pump_shotgun(v, r):
    # Sgt. Okafor's 12-gauge pump: a deep, heavy boom with a long low tail, then the pump racked
    # back (chk) and forward (chunk) in the gap before the next shot (fire_interval_s 0.85).
    boom = body(r, 140 * (1 + 0.04 * (v - 2)), 52, 0.12, 0.6, 1600)
    rack_back = 0.40 + 0.02 * v
    rack_fwd = rack_back + 0.13
    slide_n = n_of(0.05)
    slide = bp(r.standard_normal(slide_n), 1000, 5000) * env_shape([(0, 0), (0.2, 1), (1, 0)], slide_n)
    shot = mix(0.8, [
        (0, crack(r, 0.05, 900, 0.009), 1.0),
        (0.001, drive(boom, 3.0), 1.0),
        (0.01, tail(0.5, r, 900, 0.16), 0.35),
        (rack_back, slide, 0.25),
        (rack_back + 0.04, mech_clicks(r, [0.0, 0.006], 1800, 4000, 700), 0.45),
        (rack_fwd, mech_clicks(r, [0.0, 0.004, 0.012], 1400, 3500, 520), 0.6),
        (rack_fwd, thud(r, 180, 120, 0.02, 0.1, 0.2), 0.2),
    ])
    return drive(norm(shot), 1.5)


def bolt_pistol(v, r):
    # Subject 9's improvised bolt pistol: a spring-loaded bolt let go with a twang, a crude, sharp
    # crack, and loose scrap metal rattling in the frame. Less bass than a real gun.
    n = n_of(0.25)
    twang = sine_sweep(curve([(0, 340 + 30 * v), (1, 260)], n)) * env_exp(n, 0.001, 0.06)
    twang += 0.5 * sine_sweep(curve([(0, 1020 + 90 * v), (1, 780)], n)) * env_exp(n, 0.001, 0.04)
    rattle = mech_clicks(r, list(np.sort(r.uniform(0.0, 0.09, 7))), 2000, 7000, 1500)
    shot = mix(0.45, [
        (0, crack(r, 0.035, 1500, 0.007), 1.0),
        (0.001, body(r, 260, 140, 0.04, 0.25, 3000), 0.6),
        (0.002, twang, 0.4),
        (0.01, rattle, 0.4),
        (0.01, tail(0.35, r, 1800, 0.06), 0.2),
    ])
    return drive(norm(shot), 2.0)


WEAPONS = {
    "assault_rifle": assault_rifle, "nail_gun": nail_gun, "pump_shotgun": pump_shotgun, "bolt_pistol": bolt_pistol,
}


# --- Finishing, checks, output -----------------------------------------------------------------

def finish(x):
    x = x - np.mean(x)
    x = hp(x, 25.0, 2)
    x = drive(norm(x), 1.2)
    # Trim the silent end (below -60 dB of the peak), leaving 50 ms, then fade out.
    loud = np.flatnonzero(np.abs(x) > 0.001)
    if len(loud):
        x = x[: min(len(x), loud[-1] + n_of(0.05))]
    fade = n_of(0.03)
    x[-fade:] *= np.linspace(1, 0, fade)
    return norm(x, PEAK)


def loudness_db(x):
    """Loudness of the loudest 300 ms (RMS in dBFS): what the ear notices most."""
    w = n_of(0.3)
    if len(x) <= w:
        return 20 * np.log10(np.sqrt(np.mean(x ** 2)) + 1e-9)
    sq = np.convolve(x ** 2, np.ones(w) / w, mode="valid")
    return 10 * np.log10(np.max(sq) + 1e-12)


def fingerprint(x):
    """24 log-spaced band energies (the timbre) and a 16-step envelope (the shape)."""
    f, _, s = signal.stft(x, fs=RATE, nperseg=2048)
    p = np.abs(s) ** 2
    edges = np.geomspace(40, 16000, 25)
    bands = np.array([p[(f >= lo) & (f < hi)].sum() for lo, hi in zip(edges[:-1], edges[1:])])
    bands = np.log10(bands + 1e-9)
    env = np.abs(signal.hilbert(x))
    steps = np.array([c.mean() for c in np.array_split(env, 16)])
    return np.concatenate([(bands - bands.mean()) / (bands.std() + 1e-9), (steps - steps.mean()) / (steps.std() + 1e-9)])


def distance(a, b):
    return 1.0 - float(np.corrcoef(fingerprint(a), fingerprint(b))[0, 1])


def write_wav(path, x):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    data = (np.clip(x, -1, 1) * 32767).astype("<i2")
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(data.tobytes())


def adjust_loudness(sounds):
    """Pull every variant of a set to the quietest one's loudness (peaks stay under PEAK)."""
    target = min(loudness_db(x) for x in sounds)
    return [x * 10 ** ((target - loudness_db(x)) / 20) for x in sounds]


def build_set(name, maker):
    sounds = []
    for v in range(1, VARIANTS + 1):
        sounds.append(finish(maker(v, rng_for("%s_%d" % (name, v)))))
    return adjust_loudness(sounds)


def check_set(name, sounds, problems, lo=DISTINCT_MIN, hi=2.0):
    louds = [loudness_db(x) for x in sounds]
    if max(louds) - min(louds) > LOUDNESS_SPREAD_DB:
        problems.append("%s: loudness spread %.1f dB" % (name, max(louds) - min(louds)))
    worst = 2.0
    for i in range(len(sounds)):
        for j in range(i + 1, len(sounds)):
            d = distance(sounds[i], sounds[j])
            worst = min(worst, d)
            if d < lo:
                problems.append("%s: variants %d and %d too alike (%.3f)" % (name, i + 1, j + 1, d))
            if d > hi:
                problems.append("%s: variants %d and %d sound like different guns (%.3f)" % (name, i + 1, j + 1, d))
    for k, x in enumerate(sounds):
        if np.max(np.abs(x)) > 0.999:
            problems.append("%s_%d clips" % (name, k + 1))
    lengths = ", ".join("%.2f s" % (len(x) / RATE) for x in sounds)
    print("  %-14s %s | loudest 300 ms %s dBFS | least distinct pair %.3f" % (
        name, lengths, "/".join("%.1f" % l for l in louds), worst))


def room(x, wet=0.3, seconds=1.6):
    """A rough stand-in for the game's bus reverb, for the preview only."""
    r = np.random.default_rng(7)
    n = n_of(seconds)
    t = np.arange(n) / RATE
    ir = lp(r.standard_normal(n), 3500, 2) * np.exp(-t / 0.45) * 0.08
    ir[0] = 1.0
    wet_x = signal.fftconvolve(x, ir)[: len(x) + n]
    out = np.zeros(len(wet_x))
    out[: len(x)] += x * (1 - wet)
    return out + wet_x * wet


def write_preview(path, pieces, gap_s):
    """Concatenates pieces with gaps, adds the rough room, writes an Ogg (via ffmpeg)."""
    parts = []
    for p in pieces:
        parts.append(p)
        parts.append(np.zeros(n_of(gap_s)))
    x = norm(room(np.concatenate(parts)), PEAK)
    tmp = path + ".tmp.wav"
    write_wav(tmp, x)
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", tmp, "-c:a", "libvorbis", "-q:a", "5", path], check=True)
    os.remove(tmp)


def burst(sounds, interval_s, count, r):
    """count shots interval_s apart, picking a variant at random but never the same twice."""
    length = interval_s * (count - 1) + max(len(s) for s in sounds) / RATE
    out = np.zeros(n_of(length))
    last = -1
    for k in range(count):
        pick = int(r.choice([i for i in range(len(sounds)) if i != last]))
        last = pick
        place(out, k * interval_s, sounds[pick], 1.0)
    return out


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--preview", help="also write listening montages (Ogg) into this folder")
    args = parser.parse_args()
    problems = []
    deaths = {}
    print("Death sounds (%s):" % DEATH_DIR)
    for name, maker in DEATHS.items():
        sounds = build_set(name, maker)
        check_set(name, sounds, problems)
        for k, x in enumerate(sounds):
            write_wav(os.path.join(DEATH_DIR, "%s_%d.wav" % (name, k + 1)), x)
        deaths[name] = sounds
    guns = {}
    print("Gun sounds (%s):" % WEAPON_DIR)
    for name, maker in WEAPONS.items():
        sounds = build_set(name, maker)
        check_set(name, sounds, problems, GUN_DISTINCT_MIN, GUN_ALIKE_MAX)
        for k, x in enumerate(sounds):
            write_wav(os.path.join(WEAPON_DIR, "%s_%d.wav" % (name, k + 1)), x)
        guns[name] = sounds
    # Sets must not sound alike across enemy types either.
    names = list(deaths)
    for i in range(len(names)):
        for j in range(i + 1, len(names)):
            d = min(distance(a, b) for a in deaths[names[i]] for b in deaths[names[j]])
            if d < DISTINCT_MIN * 0.5:
                problems.append("%s and %s have a near-identical pair (%.3f)" % (names[i], names[j], d))
    if args.preview:
        os.makedirs(args.preview, exist_ok=True)
        r = np.random.default_rng(3)
        write_preview(os.path.join(args.preview, "death_sounds.ogg"),
                      [x for name in names for x in deaths[name] + [np.zeros(n_of(0.8))]], 0.5)
        intervals = {"assault_rifle": 0.1, "nail_gun": 0.25, "pump_shotgun": 0.85, "bolt_pistol": 0.55}
        counts = {"assault_rifle": 12, "nail_gun": 6, "pump_shotgun": 3, "bolt_pistol": 4}
        pieces = []
        for name, sounds in guns.items():
            pieces += sounds + [np.zeros(n_of(0.3)), burst(sounds, intervals[name], counts[name], r), np.zeros(n_of(1.0))]
        write_preview(os.path.join(args.preview, "gun_sounds.ogg"), pieces, 0.35)
        print("Previews written to %s" % args.preview)
    if problems:
        print("PROBLEMS:\n  " + "\n  ".join(problems))
        sys.exit(1)
    print("All checks passed.")


if __name__ == "__main__":
    main()
