# The horror sound pass: deep, dark and wet (docs/08-art-audio.md, "Horror sound pass").
# Usage (from the project root): python tools/gen_horror_sfx.py
# Needs numpy and scipy. Deterministic (fixed seeds), mono, 16-bit, 44.1 kHz.
#
# What it writes:
# - New designs: the scan ping and its wall echo (low sonar with a sub thump and a long echo
#   trail), wet footsteps for both characters and the Drifter (4 variations each), the enemies'
#   idle moans, distant monster groans (groan_*), water drips (drip_*), a looping room tone and a
#   deeper music drone.
# - Every other sound from tools/gen_sfx.py, regenerated there and then darkened here: pitched
#   down, high end rolled off, peak kept. The game's room reverb comes from the audio buses
#   (data/audio.json bus_effects), so only the ping, groans and drips carry a baked tail.
#
# It imports tools/gen_sfx.py and calls its sounds in that script's own order, so the shared noise
# generator gives the same raw sounds as before; running this twice gives the same files.
# Everything here is original synthesis (no samples, no third-party material): CC0, our own work.

import os
import sys
from fractions import Fraction

import numpy as np
from scipy import signal

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gen_sfx as base  # noqa: E402

RATE = base.RATE
SFX = base.OUT_DIR
MUSIC = base.MUSIC_DIR
AMBIENCE = os.path.join("assets", "audio", "ambience")
VARIANTS = 4


# --- Building blocks ---------------------------------------------------------------------------

def rng_for(name):
    return base.own_rng("horror:" + name)


def t_axis(seconds):
    return np.arange(int(seconds * RATE)) / RATE


def lp(x, hz, order=4):
    return signal.sosfilt(signal.butter(order, hz, "lowpass", fs=RATE, output="sos"), x)


def hp(x, hz, order=2):
    return signal.sosfilt(signal.butter(order, hz, "highpass", fs=RATE, output="sos"), x)


def bp(x, lo, hi, order=2):
    return signal.sosfilt(signal.butter(order, [lo, hi], "bandpass", fs=RATE, output="sos"), x)


def resonator(x, hz, q):
    b, a = signal.iirpeak(hz, q, fs=RATE)
    return signal.lfilter(b, a, x)


def pitch_shift(x, semitones):
    """Resample to shift pitch (and length): down by `semitones` if negative."""
    if semitones == 0:
        return x
    ratio = Fraction(2.0 ** (-semitones / 12.0)).limit_denominator(64)
    return signal.resample_poly(x, ratio.numerator, ratio.denominator)


def room_ir(seconds, decay_s, darkness_hz, r, predelay_s=0.0, taps=()):
    """A synthetic impulse response: early reflections (`taps`: (delay_s, gain)) and a dark,
    exponentially decaying diffuse tail, like a wet concrete hall."""
    t = t_axis(seconds)
    tail = r.standard_normal(len(t)) * np.exp(-t / decay_s)
    tail = lp(tail, darkness_hz, 2) * np.clip(t / 0.03, 0.0, 1.0)
    ir = np.zeros(len(t) + int(predelay_s * RATE))
    ir[int(predelay_s * RATE):] += tail * 0.12
    for delay, gain in taps:
        i = int(delay * RATE)
        if i < len(ir):
            ir[i] += gain
    return ir


def reverb(x, ir, wet):
    tail = signal.fftconvolve(x, ir)[: len(x) + len(ir)]
    out = np.zeros(len(tail))
    out[: len(x)] += x
    return out + tail * wet


def norm(x, peak):
    m = np.max(np.abs(x))
    return x if m == 0 else x * (peak / m)


def env(t, attack, decay):
    return np.clip(t / max(attack, 1e-6), 0.0, 1.0) * np.exp(-np.maximum(t - attack, 0.0) / decay)


def swell(t, length, power=1.5):
    return np.sin(np.pi * np.clip(t / length, 0.0, 1.0)) ** power


def glide(t, f0, f1, tau):
    freq = f1 + (f0 - f1) * np.exp(-t / tau)
    return np.sin(2.0 * np.pi * np.cumsum(freq) / RATE)


def write(name, x, out_dir=SFX, fade=True):
    base.write(name, x, out_dir, fade)


def centroid(x):
    """Spectral centroid in Hz: a rough number for how bright a sound is."""
    spec = np.abs(np.fft.rfft(x))
    freqs = np.fft.rfftfreq(len(x), 1.0 / RATE)
    return float(np.sum(spec * freqs) / max(np.sum(spec), 1e-9))


# --- A voice: glottal buzz through vowel formants ----------------------------------------------

def voice(t, f0_curve, formants, r, breath=0.3, fry=0.0, jitter=0.01):
    """A throat: a band-limited buzz at f0_curve (Hz per sample) with pitch jitter, an optional
    vocal-fry flutter at half the pitch, breath noise, all through (hz, q, gain) formants."""
    wobble = 1.0 + jitter * lp(r.standard_normal(len(t)), 8.0, 2) * 30.0
    f0 = f0_curve * wobble
    phase = 2.0 * np.pi * np.cumsum(f0) / RATE
    harmonics = max(2, int(3000.0 / max(float(np.min(f0)), 20.0)))
    buzz = sum(np.sin(k * phase) / k for k in range(1, min(harmonics, 40)))
    if fry > 0.0:
        buzz *= 1.0 - fry + fry * (0.5 + 0.5 * np.sin(phase * 0.5)) ** 3
    source = buzz + breath * lp(r.standard_normal(len(t)), 2500.0, 2) * 3.0
    out = np.zeros(len(t))
    for hz, q, gain in formants:
        out += resonator(source, hz, q) * gain
    return out


VOWEL_OO = [(300.0, 4.0, 1.0), (620.0, 5.0, 0.55), (2300.0, 8.0, 0.08)]
VOWEL_OH = [(420.0, 4.0, 1.0), (760.0, 5.0, 0.6), (2400.0, 8.0, 0.1)]
VOWEL_AH = [(650.0, 4.0, 1.0), (1050.0, 5.0, 0.5), (2500.0, 8.0, 0.1)]
VOWEL_UH = [(520.0, 4.0, 1.0), (920.0, 5.0, 0.45), (2350.0, 8.0, 0.08)]


# --- The scanner -------------------------------------------------------------------------------

def pulse_ping():
    # A deep sonar pulse: a sub thump, a low tone sliding down, then the same pulse coming back off
    # far walls again and again, each echo darker, over a long wet tail.
    r = rng_for("pulse_ping")
    t = t_axis(3.6)
    sub = glide(t, 70.0, 38.0, 0.12) * env(t, 0.004, 0.35) * 1.1
    tone = (glide(t, 250.0, 185.0, 0.18) + 0.4 * glide(t, 125.0, 92.0, 0.18)
            + 0.12 * glide(t, 500.0, 370.0, 0.18)) * env(t, 0.006, 0.42)
    knock = lp(r.standard_normal(len(t)), 900.0) * env(t, 0.001, 0.012) * 0.5
    dry = sub + tone + knock
    out = dry.copy()
    for i, (delay, gain, dark) in enumerate([(0.32, 0.55, 1400.0), (0.61, 0.38, 1000.0),
                                              (0.93, 0.25, 750.0), (1.31, 0.15, 550.0)]):
        n = int(delay * RATE)
        out[n:] += lp(dry, dark, 2)[: len(out) - n] * gain
    ir = room_ir(2.4, 0.7, 1100.0, r, predelay_s=0.03, taps=[(0.0, 0.0)])
    wet = reverb(out, ir, 0.5)[: len(t)]
    return norm(lp(wet, 2200.0), 0.9)


def pulse_echo():
    # The pulse coming back off one wall: a soft, smeared low tone, no attack, swallowed by the room.
    r = rng_for("pulse_echo")
    t = t_axis(2.2)
    tone = (glide(t, 210.0, 170.0, 0.2) + 0.35 * glide(t, 105.0, 85.0, 0.2)) * env(t, 0.05, 0.35)
    ir = room_ir(1.8, 0.55, 800.0, r, taps=[(0.0, 1.0), (0.043, 0.5), (0.097, 0.3)])
    return norm(lp(reverb(tone, ir, 0.6)[: len(t)], 1300.0), 0.8)


# --- Footsteps: boots on a wet concrete floor --------------------------------------------------

def splash(t, r, amount, start=0.004):
    """Water under a boot: a burst of tiny bubble pings and a short low slosh."""
    out = np.zeros(len(t))
    for _ in range(int(6 + 8 * amount)):
        at = start + abs(r.normal(0.0, 0.025))
        hz = r.uniform(550.0, 1500.0)
        bub_t = np.clip(t - at, 0.0, None)
        rising = 2.0 * np.pi * np.cumsum(hz * (1.0 + 0.6 * bub_t / 0.03)) / RATE
        out += np.sin(rising) * (t >= at) * np.exp(-bub_t / r.uniform(0.006, 0.018)) * r.uniform(0.1, 0.35)
    slosh = bp(r.standard_normal(len(t)), 180.0, 1100.0) * env(t - start, 0.01, 0.07) * (t >= start)
    return (out + slosh * 0.9) * amount


def footstep(r, heavy, wet, length):
    t = t_axis(length)
    heel = glide(t, 95.0 * (0.8 if heavy else 1.0), 48.0, 0.03) * env(t, 0.002, 0.05 + 0.04 * heavy) * (0.9 + 0.8 * heavy)
    grit = bp(r.standard_normal(len(t)), 250.0, 1800.0) * env(t, 0.001, 0.018) * (0.6 + 0.3 * heavy)
    roll = bp(r.standard_normal(len(t)), 120.0, 600.0) * env(t - 0.05, 0.008, 0.04) * (t >= 0.05) * 0.5
    out = heel + grit + roll + splash(t, r, wet)
    if heavy > 0.5:
        # WARDEN-7's armoured sole: a dull plate knock under the splash.
        out += (np.sin(2.0 * np.pi * 180.0 * t) + 0.5 * np.sin(2.0 * np.pi * 410.0 * t)) * env(t, 0.002, 0.06) * 0.25
    return norm(lp(out, 3000.0), 0.85)


def drifter_step(r):
    # A Drifter's shuffle through standing water: no heel, a long wet drag and a squelch.
    t = t_axis(0.7)
    drag = bp(r.standard_normal(len(t)), 90.0, 700.0) * swell(t, 0.55, 2.0)
    squelch = lp(r.standard_normal(len(t)), 350.0) * env(t - 0.2, 0.03, 0.08) * (t >= 0.2) * 1.6
    return norm(lp(drag + squelch + splash(t, r, 0.8, start=0.18), 1800.0), 0.75)


# --- Enemy voices ------------------------------------------------------------------------------

def drifter_moan():
    # A low, sick groan from deep in the chest: vowel "oh" sliding into "oo", wavering, with fry.
    r = rng_for("drifter_moan")
    t = t_axis(2.6)
    f0 = 74.0 - 16.0 * t / t[-1] + 3.0 * np.sin(2.0 * np.pi * 0.9 * t)
    a = voice(t, f0, VOWEL_OH, r, breath=0.35, fry=0.5)
    b = voice(t, f0, VOWEL_OO, r, breath=0.35, fry=0.5)
    morph = np.clip(t / t[-1], 0.0, 1.0)
    out = (a * (1.0 - morph) + b * morph) * swell(t, t[-1], 1.2)
    ir = room_ir(1.5, 0.45, 1200.0, r, predelay_s=0.02)
    return norm(lp(reverb(out, ir, 0.25)[: len(t)], 1500.0), 0.85)


def stalker_moan():
    # The Stalker barely makes a sound: a slow, wet breath in and out with a rattle in it.
    r = rng_for("stalker_moan")
    t = t_axis(3.2)
    breath = bp(r.standard_normal(len(t)), 150.0, 900.0)
    shape = swell(t, 1.4, 2.0) + 0.8 * swell(t - 1.6, 1.5, 2.0) * (t >= 1.6)
    rattle = 0.6 + 0.4 * np.sign(np.sin(2.0 * np.pi * 31.0 * t))
    growl = voice(t, 48.0 + 0.0 * t, VOWEL_UH, r, breath=0.1, fry=0.8) * 0.35
    out = (breath * rattle + growl) * shape
    return norm(lp(out, 1200.0), 0.75)


def listener_moan():
    # The Listener: a hollow hum through a long throat, with slow clicks like a tongue in the dark.
    r = rng_for("listener_moan")
    t = t_axis(2.8)
    hum = voice(t, 58.0 + 6.0 * np.sin(2.0 * np.pi * 0.35 * t), VOWEL_OO, r, breath=0.15, fry=0.3)
    clicks = np.zeros(len(t))
    for at in np.cumsum(r.uniform(0.18, 0.45, 12)):
        if at < t[-1]:
            ct = np.clip(t - at, 0.0, None)
            clicks += resonator(r.standard_normal(len(t)) * (t >= at) * np.exp(-ct / 0.004), 700.0, 6.0) * 1.5
    out = hum * swell(t, t[-1], 1.0) + clicks
    ir = room_ir(1.6, 0.5, 1000.0, r)
    return norm(lp(reverb(out, ir, 0.3)[: len(t)], 1600.0), 0.8)


def swarm_moan():
    # The swarm: many small throats chittering low, a seething, shifting mass of sound.
    r = rng_for("swarm_moan")
    t = t_axis(2.4)
    out = np.zeros(len(t))
    for _ in range(7):
        f0 = r.uniform(95.0, 150.0) + 8.0 * np.sin(2.0 * np.pi * r.uniform(2.0, 6.0) * t + r.uniform(0, 6.0))
        chatter = 0.5 + 0.5 * np.sign(np.sin(2.0 * np.pi * r.uniform(9.0, 17.0) * t + r.uniform(0, 6.0)))
        out += voice(t, f0, VOWEL_AH, r, breath=0.4, fry=0.4) * lp(chatter, 40.0, 2) * r.uniform(0.4, 1.0)
    return norm(lp(out * swell(t, t[-1], 0.8), 1800.0), 0.75)


def mimic_moan():
    # The Mimic: almost a person. A tired human "ahh" that bends wrong halfway through.
    r = rng_for("mimic_moan")
    t = t_axis(2.4)
    f0 = 118.0 - 10.0 * t / t[-1]
    f0 = f0 * np.where(t > 1.2, 1.0 - 0.35 * np.clip((t - 1.2) / 0.5, 0.0, 1.0), 1.0)
    out = voice(t, f0, VOWEL_AH, r, breath=0.25, fry=0.2, jitter=0.02) * swell(t, t[-1], 1.0)
    ir = room_ir(1.5, 0.45, 1300.0, r)
    return norm(lp(reverb(out, ir, 0.25)[: len(t)], 2200.0), 0.8)


def groan(i):
    # Something far off in the dark: a long, very low groan, muffled by walls and a long room tail.
    r = rng_for("groan_%d" % i)
    length = 3.0 + 0.6 * i
    t = t_axis(length)
    low = r.uniform(42.0, 58.0)
    drop = r.uniform(6.0, 16.0)
    f0 = low + drop * np.exp(-t / r.uniform(0.6, 1.6)) + 2.5 * np.sin(2.0 * np.pi * r.uniform(0.3, 0.9) * t)
    vowels = [VOWEL_OO, VOWEL_OH, VOWEL_UH]
    out = voice(t, f0, vowels[i % 3], r, breath=r.uniform(0.2, 0.45), fry=r.uniform(0.4, 0.8))
    if i % 2 == 0:
        # Some end in a wet, rattling catch of breath.
        catch_at = length * 0.75
        out += bp(r.standard_normal(len(t)), 120.0, 700.0) * env(t - catch_at, 0.05, 0.25) * (t >= catch_at) * 1.2
    out *= swell(t, length * 0.85, 1.3)
    ir = room_ir(3.0, 1.1, 700.0, r, predelay_s=0.06, taps=[(0.0, 0.6), (0.11, 0.3), (0.23, 0.18)])
    return norm(lp(reverb(out, ir, 0.7), 900.0), 0.85)


# --- The room ----------------------------------------------------------------------------------

def drip(i):
    # One drop of water into a puddle somewhere: a plink that rises, ringing off concrete.
    r = rng_for("drip_%d" % i)
    t = t_axis(1.8)
    hz = r.uniform(900.0, 1600.0)
    dt = np.clip(t - 0.01, 0.0, None)
    plink = np.sin(2.0 * np.pi * np.cumsum(hz * (1.0 + 0.9 * np.clip(dt / 0.05, 0.0, 1.0))) / RATE)
    plink *= env(dt, 0.001, 0.02) * (t >= 0.01)
    plop = bp(r.standard_normal(len(t)), 300.0, 1200.0) * env(dt, 0.001, 0.008) * 0.3
    ir = room_ir(1.6, 0.5, 1800.0, r, predelay_s=0.02, taps=[(0.0, 0.5), (0.07, 0.25)])
    return norm(lp(reverb(plink + plop, ir, 0.8)[: len(t)], 2600.0), 0.7)


ROOM_LOOP_S = 16.0
ROOM_TAIL_S = 2.0


def seamless(x, loop_s):
    n = int(loop_s * RATE)
    out = x[:n].copy()
    tail = x[n:]
    fade = np.linspace(0.0, 1.0, len(tail))
    out[: len(tail)] = out[: len(tail)] * fade + tail * (1.0 - fade)
    return out


def room_tone():
    # The flooded halls themselves: a deep rumble of pumps far away, a 50 Hz mains hum with a slow
    # beat, a breath of air, and now and then a pipe groaning under strain. Loops in ROOM_LOOP_S.
    r = rng_for("room_tone")
    t = t_axis(ROOM_LOOP_S + ROOM_TAIL_S)
    rumble = lp(np.cumsum(r.standard_normal(len(t))) * 0.02, 90.0, 2)
    rumble = hp(rumble, 22.0)
    rumble = rumble / max(np.max(np.abs(rumble)), 1e-9)
    hum = (np.sin(2.0 * np.pi * 50.0 * t) + 0.35 * np.sin(2.0 * np.pi * 100.0 * t)) * (0.8 + 0.2 * np.sin(2.0 * np.pi * 0.125 * t))
    air = bp(r.standard_normal(len(t)), 200.0, 900.0) * (0.6 + 0.4 * np.sin(2.0 * np.pi * 0.0625 * t))
    creak = np.zeros(len(t))
    for at, hz in [(3.5, 140.0), (11.0, 105.0)]:
        ct = np.clip(t - at, 0.0, None)
        tone = np.sin(2.0 * np.pi * np.cumsum(hz + 25.0 * np.sin(2.0 * np.pi * 1.7 * ct)) / RATE)
        creak += lp(np.sign(tone) * np.abs(tone) ** 0.5, 800.0, 2) * swell(ct, 1.8, 2.0) * (t >= at)
    mix = rumble * 1.0 + hum * 0.12 + air * 0.12 + creak * 0.18
    ir = room_ir(2.5, 0.9, 700.0, r, predelay_s=0.04)
    mix = reverb(mix, ir, 0.4)[: len(t)]
    return norm(seamless(lp(mix, 1200.0), ROOM_LOOP_S), 0.7)


def music_drone():
    # Deeper than before: E1 with a slow-beating twin and a fifth, under dark air. Every partial is a
    # multiple of 1/8 Hz, so it loops in gen_sfx's 8 s and stays in step with the percussion.
    r = rng_for("music_drone")
    t = t_axis(base.LOOP_S + base.TAIL_S)
    breathe = 0.7 + 0.3 * np.sin(2.0 * np.pi * 0.125 * t)
    tone = (np.sin(2.0 * np.pi * 41.25 * t) + 0.8 * np.sin(2.0 * np.pi * 41.375 * t)
            + 0.5 * np.sin(2.0 * np.pi * 61.875 * t) + 0.3 * np.sin(2.0 * np.pi * 82.5 * t)
            + 0.1 * np.sin(2.0 * np.pi * 123.75 * t))
    air = lp(r.standard_normal(len(t)), 180.0) * 2.0
    return norm(base.seamless((tone + air) * breathe), 0.7)


# --- Darkening the rest ------------------------------------------------------------------------

# name: (semitones, low-pass Hz). Peaks are kept, so loudness stays close to what was tuned.
DARKEN = {
    "gunshot": (-3, 3200.0),
    "drifter_death": (-5, 2400.0),
    "drifter_attack": (-5, 2400.0),
    "player_hurt": (-3, 2800.0),
    "pickup_medkit": (-5, 2600.0),
    "pickup_battery": (-5, 2600.0),
    "reload": (-3, 3200.0),
    "dry_fire": (-3, 3000.0),
    "pickup_ammo": (-5, 2600.0),
    "pickup_overcharge": (-5, 2600.0),
    "pickup_floodlight": (-5, 2600.0),
    "pickup_decoy": (-5, 2600.0),
    "pickup_emp": (-4, 2600.0),
    "decoy_ping": (-7, 2000.0),
    "nail_gun": (-3, 3200.0),
    "beacon_ping": (-12, 1600.0),
    "dodge": (-4, 2400.0),
    "overclock": (-5, 2400.0),
    "stalker_attack": (-5, 2200.0),
    "stalker_death": (-5, 2200.0),
    "mimic_reveal": (-4, 2600.0),
    "mimic_attack": (-5, 2400.0),
    "mimic_death": (-5, 2400.0),
    "listener_attack": (-5, 2200.0),
    "listener_death": (-5, 2200.0),
    "swarm_attack": (-5, 2400.0),
    "swarm_death": (-5, 2400.0),
    "dodge_light": (-3, 2600.0),
    "player_hurt_light": (-3, 2800.0),
    "beacon_drop": (-5, 2400.0),
    "beacon_pickup": (-5, 2400.0),
}
# Music percussion keeps its length (it must stay in step), so it is only low-passed.
MUSIC_DARKEN = {"music_perc_1": 500.0, "music_perc_2": 2200.0}


def darken(name, x):
    semis, hz = DARKEN[name]
    peak = float(np.max(np.abs(x)))
    y = lp(pitch_shift(np.asarray(x, dtype=float), semis), hz)
    if name == "gunshot":
        # A heavier boom under the crack, so a shot fills the hall.
        t = t_axis(len(y) / RATE)
        y = y + glide(t, 80.0, 34.0, 0.06) * env(t, 0.002, 0.14) * peak * 0.8
    return norm(y, peak)


def raw_sounds():
    """Every sound tools/gen_sfx.py makes, in its own order, as {name: (array, out_dir, fade)}."""
    out = {}
    for name, fn in [("pulse_ping", base.pulse_ping), ("pulse_echo", base.pulse_echo),
                     ("gunshot", base.gunshot), ("drifter_moan", base.drifter_moan),
                     ("drifter_death", base.drifter_death), ("drifter_attack", base.drifter_attack),
                     ("player_hurt", base.player_hurt), ("pickup_medkit", base.pickup_medkit),
                     ("pickup_battery", base.pickup_battery), ("reload", base.reload_sound),
                     ("dry_fire", base.dry_fire), ("pickup_ammo", base.pickup_ammo),
                     ("pickup_overcharge", base.pickup_overcharge), ("pickup_floodlight", base.pickup_floodlight),
                     ("pickup_decoy", base.pickup_decoy), ("pickup_emp", base.pickup_emp),
                     ("decoy_ping", base.decoy_ping)]:
        out[name] = (fn(), SFX, True)
    for name, (fn, out_dir, fade) in base.NEW_SOUNDS.items():
        if name in DARKEN or name in MUSIC_DARKEN:
            out[name] = (fn(), out_dir, fade)
    return out


def main():
    if not os.path.isfile("project.godot"):
        sys.exit("Run from the project root (where project.godot is).")
    report = []
    raw = raw_sounds()
    for name, (x, out_dir, fade) in raw.items():
        if name in DARKEN:
            y = darken(name, x)
            write(name, y, out_dir, fade)
            report.append((name, centroid(x), centroid(y)))
        elif name in MUSIC_DARKEN:
            y = norm(lp(np.asarray(x, dtype=float), MUSIC_DARKEN[name]), float(np.max(np.abs(x))))
            write(name, y, out_dir, False)
            report.append((name, centroid(x), centroid(y)))
    old_ping = raw["pulse_ping"][0]
    ping = pulse_ping()
    write("pulse_ping", ping)
    report.append(("pulse_ping", centroid(old_ping), centroid(ping)))
    write("pulse_echo", pulse_echo())
    for preset, heavy, wet, length in [("warden", 1.0, 0.8, 0.55), ("light", 0.0, 0.6, 0.4)]:
        r = rng_for("footstep_" + preset)
        steps = [footstep(r, heavy, wet, length) for _ in range(VARIANTS)]
        write("footstep_" + preset, steps[0])
        for i, step in enumerate(steps):
            write("footstep_%s_%d" % (preset, i + 1), step)
    r = rng_for("footstep_drifter")
    steps = [drifter_step(r) for _ in range(VARIANTS)]
    write("footstep_drifter", steps[0])
    for i, step in enumerate(steps):
        write("footstep_drifter_%d" % (i + 1), step)
    for name, fn in [("drifter_moan", drifter_moan), ("stalker_moan", stalker_moan),
                     ("listener_moan", listener_moan), ("swarm_moan", swarm_moan),
                     ("mimic_moan", mimic_moan)]:
        write(name, fn())
    for i in range(1, 7):
        write("groan_%d" % i, groan(i))
    for i in range(1, 5):
        write("drip_%d" % i, drip(i))
    write("room_tone", room_tone(), AMBIENCE, False)
    write("music_drone", music_drone(), MUSIC, False)
    print("\nBrightness (spectral centroid, Hz), before -> after:")
    for name, before, after in report:
        print("  %-18s %6.0f -> %6.0f" % (name, before, after))


if __name__ == "__main__":
    main()
