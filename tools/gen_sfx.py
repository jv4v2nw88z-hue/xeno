# Generates the prototype's placeholder sound effects into assets/audio/sfx/.
# Usage (from the project root): python tools/gen_sfx.py [name ...]
#   No names: writes every sound. Names: writes only those (vertical-slice sounds only; the first
#   seventeen share one noise generator, so they are only written all together, in order).
# Needs numpy. Output is deterministic (fixed seeds), mono, 16-bit, 44.1 kHz.
# Music loops go to assets/audio/music/ and loop seamlessly (their length is a whole number of
# beats and every partial completes whole cycles).
#
# These are original, synthesized sounds made for this project (no samples, no third-party
# material), logged in docs/asset-licences.md. Replace them with real sound design in the
# vertical slice; keep the file names and the game picks the new ones up.
#
# The game's files are this script's sounds after tools/gen_horror_sfx.py has darkened them and
# replaced some: run that script after this one (it calls this one itself, so it alone is enough).

import os
import sys
import wave

import numpy as np

RATE = 44100
OUT_DIR = os.path.join("assets", "audio", "sfx")
MUSIC_DIR = os.path.join("assets", "audio", "music")
rng = np.random.default_rng(7)


def own_rng(name):
    """A noise generator of the sound's own, so it doesn't depend on what was written before it."""
    return np.random.default_rng(sum(ord(c) * (i + 1) for i, c in enumerate(name)))


def t_axis(seconds):
    return np.arange(int(seconds * RATE)) / RATE


def env_ad(t, attack, decay_tau):
    """Linear attack, exponential decay."""
    a = np.clip(t / max(attack, 1e-6), 0.0, 1.0)
    return a * np.exp(-np.maximum(t - attack, 0.0) / decay_tau)


def lowpass(x, cutoff_hz):
    """One-pole low-pass, run twice for a gentler 12 dB/oct slope."""
    alpha = 1.0 - np.exp(-2.0 * np.pi * cutoff_hz / RATE)
    for _ in range(2):
        y = np.empty_like(x)
        acc = 0.0
        for i, v in enumerate(x):
            acc += alpha * (v - acc)
            y[i] = acc
        x = y
    return x


def glide_sine(t, f0, f1, tau):
    """Sine whose frequency slides from f0 towards f1 with time constant tau."""
    freq = f1 + (f0 - f1) * np.exp(-t / tau)
    phase = 2.0 * np.pi * np.cumsum(freq) / RATE
    return np.sin(phase)


def normalize(x, peak=0.9):
    m = np.max(np.abs(x))
    return x if m == 0 else x * (peak / m)


def fade_out(x, seconds=0.02):
    n = min(len(x), int(seconds * RATE))
    x[-n:] *= np.linspace(1.0, 0.0, n)
    return x


def write(name, x, out_dir=OUT_DIR, fade=True):
    os.makedirs(out_dir, exist_ok=True)
    path = os.path.join(out_dir, name + ".wav")
    data = (np.clip(fade_out(x) if fade else x, -1.0, 1.0) * 32767.0).astype("<i2")
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(data.tobytes())
    print("wrote", path, "%.2f s" % (len(x) / RATE))


def pulse_ping():
    # A clean sonar ping: bright onset gliding down a little, a soft fifth above, long tail.
    t = t_axis(1.4)
    tone = glide_sine(t, 1480.0, 1180.0, 0.08) + 0.35 * glide_sine(t, 2220.0, 1770.0, 0.08)
    click = rng.standard_normal(len(t)) * np.exp(-t / 0.004) * 0.6
    return normalize(tone * env_ad(t, 0.003, 0.32) + click)


def pulse_echo():
    # The ping as it comes back off a wall: darker, softer onset, smeared by a few reflections.
    t = t_axis(1.6)
    dry = glide_sine(t, 1300.0, 1100.0, 0.1) * env_ad(t, 0.02, 0.28)
    wet = np.zeros_like(dry)
    for delay, gain in [(0.0, 1.0), (0.031, 0.55), (0.067, 0.35), (0.113, 0.22), (0.171, 0.12)]:
        n = int(delay * RATE)
        wet[n:] += dry[: len(dry) - n] * gain
    return normalize(lowpass(wet, 2600.0), 0.8)


def gunshot():
    # A short crack (filtered noise) over a low thump.
    t = t_axis(0.45)
    crack = lowpass(rng.standard_normal(len(t)), 5000.0) * env_ad(t, 0.001, 0.035)
    body = lowpass(rng.standard_normal(len(t)), 900.0) * env_ad(t, 0.002, 0.09) * 1.6
    thump = glide_sine(t, 140.0, 55.0, 0.05) * env_ad(t, 0.002, 0.08) * 0.9
    return normalize(crack + body + thump)


def drifter_moan():
    # A low, wavering groan with breath: buzz through a formant-ish low-pass, slow swell.
    t = t_axis(1.9)
    vibrato = 1.0 + 0.04 * np.sin(2.0 * np.pi * 4.3 * t) + 0.02 * np.sin(2.0 * np.pi * 0.7 * t)
    freq = (96.0 - 14.0 * t / t[-1]) * vibrato
    phase = 2.0 * np.pi * np.cumsum(freq) / RATE
    buzz = sum(np.sin(k * phase) / k for k in range(1, 14))
    breath = lowpass(rng.standard_normal(len(t)), 1400.0) * 0.35
    swell = np.sin(np.pi * np.clip(t / t[-1], 0.0, 1.0)) ** 1.5
    return normalize(lowpass(buzz + breath, 1100.0) * swell, 0.8)


def drifter_death():
    # A strangled screech falling away into a rattle.
    t = t_axis(1.0)
    screech = glide_sine(t, 720.0, 160.0, 0.25)
    screech = np.sign(screech) * np.abs(screech) ** 0.4  # harsh, squared-off
    rattle = lowpass(rng.standard_normal(len(t)), 2200.0) * (0.5 + 0.5 * np.sign(np.sin(2.0 * np.pi * 23.0 * t)))
    mix = lowpass(screech * 0.8 + rattle * 0.5, 3200.0) * env_ad(t, 0.01, 0.28)
    return normalize(mix, 0.85)


def drifter_attack():
    # The wind-up: a snarl that rises and tightens, so you hear the swing coming.
    t = t_axis(0.75)
    freq = 150.0 + 260.0 * (t / t[-1]) ** 2
    phase = 2.0 * np.pi * np.cumsum(freq * (1.0 + 0.06 * np.sin(2.0 * np.pi * 31.0 * t))) / RATE
    buzz = sum(np.sin(k * phase) / k for k in range(1, 10))
    grit = lowpass(rng.standard_normal(len(t)), 3000.0) * 0.5
    swell = np.clip(t / 0.5, 0.0, 1.0) ** 1.5 * np.exp(-np.maximum(t - 0.62, 0.0) / 0.04)
    return normalize(lowpass(buzz + grit, 2400.0) * swell, 0.9)


def player_hurt():
    # A dull impact on the suit, then two short warning beeps.
    t = t_axis(0.6)
    thud = glide_sine(t, 110.0, 50.0, 0.04) * env_ad(t, 0.002, 0.07)
    crunch = lowpass(rng.standard_normal(len(t)), 1800.0) * env_ad(t, 0.001, 0.03) * 0.7
    beeps = np.zeros_like(t)
    for start in (0.18, 0.34):
        gate = ((t >= start) & (t < start + 0.09)).astype(float)
        beeps += np.sin(2.0 * np.pi * 1320.0 * t) * gate * 0.35
    return normalize(thud + crunch + lowpass(beeps, 5000.0))


def pickup_medkit():
    # The suit taking a medkit: a soft hiss of seals, then two rising tones.
    t = t_axis(0.7)
    hiss = lowpass(rng.standard_normal(len(t)), 6000.0) * env_ad(t, 0.005, 0.06) * 0.4
    tones = np.zeros_like(t)
    for start, freq in ((0.06, 660.0), (0.2, 990.0)):
        local = np.maximum(t - start, 0.0)
        tones += np.sin(2.0 * np.pi * freq * t) * (t >= start) * np.exp(-local / 0.18) * np.clip(local / 0.01, 0.0, 1.0)
    return normalize(hiss + tones * 0.6, 0.8)


def pickup_battery():
    # A cell clicking in and charging: a click, then a rising electrical whine.
    t = t_axis(0.65)
    click = lowpass(rng.standard_normal(len(t)), 7000.0) * env_ad(t, 0.0005, 0.008)
    freq = 300.0 + 900.0 * np.clip(t / 0.5, 0.0, 1.0) ** 1.5
    phase = 2.0 * np.pi * np.cumsum(freq) / RATE
    whine = (np.sin(phase) + 0.3 * np.sign(np.sin(3.0 * phase))) * np.clip((t - 0.03) / 0.05, 0.0, 1.0) * np.exp(-np.maximum(t - 0.5, 0.0) / 0.05)
    return normalize(click + lowpass(whine, 4000.0) * 0.5, 0.8)


def reload_sound():
    # Magazine out, magazine in, bolt: three metallic clacks over about a second.
    t = t_axis(1.1)
    out = np.zeros(len(t))
    for start, pitch, gain in ((0.05, 1800.0, 0.7), (0.62, 1400.0, 1.0), (0.92, 2400.0, 0.8)):
        local = np.maximum(t - start, 0.0)
        gate = (t >= start).astype(float)
        hit = lowpass(rng.standard_normal(len(t)), 6000.0) * np.exp(-local / 0.012)
        ring = np.sin(2.0 * np.pi * pitch * local) * np.exp(-local / 0.04)
        out += gate * gain * (hit + 0.5 * ring)
    return normalize(out, 0.75)


def dry_fire():
    # A light, hollow click.
    t = t_axis(0.12)
    click = lowpass(rng.standard_normal(len(t)), 5000.0) * np.exp(-t / 0.004)
    tick = np.sin(2.0 * np.pi * 2600.0 * t) * np.exp(-t / 0.015)
    return normalize(click + 0.4 * tick, 0.6)


def pickup_ammo():
    # Rounds rattling in a box.
    t = t_axis(0.5)
    out = np.zeros(len(t))
    for start in (0.0, 0.07, 0.11, 0.19, 0.26):
        local = np.maximum(t - start, 0.0)
        out += (t >= start) * np.sin(2.0 * np.pi * (3000.0 + 900.0 * rng.random()) * local) * np.exp(-local / 0.02)
    return normalize(lowpass(out, 7000.0), 0.7)


def pickup_overcharge():
    # A capacitor charging: a fast rising whine with a buzz on top.
    t = t_axis(0.9)
    freq = 200.0 + 1800.0 * (t / 0.9) ** 2
    phase = 2.0 * np.pi * np.cumsum(freq) / RATE
    tone = np.sin(phase) + 0.4 * np.sign(np.sin(phase * 0.5))
    return normalize(lowpass(tone, 5000.0) * np.clip(t / 0.05, 0.0, 1.0) * np.exp(-np.maximum(t - 0.75, 0.0) / 0.04), 0.75)


def pickup_floodlight():
    # A heavy switch, then a mains hum swelling in.
    t = t_axis(1.0)
    thunk = lowpass(rng.standard_normal(len(t)), 1500.0) * np.exp(-t / 0.02)
    hum = (np.sin(2.0 * np.pi * 100.0 * t) + 0.5 * np.sin(2.0 * np.pi * 200.0 * t) + 0.25 * np.sin(2.0 * np.pi * 300.0 * t))
    hum *= np.clip((t - 0.05) / 0.3, 0.0, 1.0) * np.exp(-np.maximum(t - 0.7, 0.0) / 0.1)
    return normalize(thunk + 0.5 * hum, 0.75)


def pickup_decoy():
    # Two quick rising chirps.
    t = t_axis(0.35)
    out = np.zeros(len(t))
    for start in (0.0, 0.15):
        local = np.maximum(t - start, 0.0)
        phase = 2.0 * np.pi * (900.0 * local + 3000.0 * local ** 2)
        out += (t >= start) * np.sin(phase) * np.exp(-local / 0.05)
    return normalize(out, 0.7)


def pickup_emp():
    # The blast: a crack, a falling electrical tear and a long low thump.
    t = t_axis(1.6)
    crack = rng.standard_normal(len(t)) * np.exp(-t / 0.015)
    freq = 1600.0 * np.exp(-t / 0.25) + 60.0
    phase = 2.0 * np.pi * np.cumsum(freq) / RATE
    tear = np.sign(np.sin(phase)) * (0.5 + 0.5 * rng.random(len(t))) * np.exp(-t / 0.35)
    thump = np.sin(2.0 * np.pi * 45.0 * t) * np.exp(-t / 0.5)
    return normalize(crack + lowpass(tear, 4000.0) * 0.6 + thump, 0.9)


def decoy_ping():
    # Like the sonar ping but thinner and higher, so it reads as a fake.
    t = t_axis(0.5)
    tone = np.sin(2.0 * np.pi * 1900.0 * t) * np.exp(-t / 0.09) + 0.3 * np.sin(2.0 * np.pi * 3800.0 * t) * np.exp(-t / 0.05)
    return normalize(tone * np.clip(t / 0.003, 0.0, 1.0), 0.7)


# --- Vertical slice (Agent 3). Each uses own_rng(name), so they can be written one at a time. ---


def overclock():
    # WARDEN-7 overclocking: a relay clack, then a fast rising whine that locks into a hard buzz.
    r = own_rng("overclock")
    t = t_axis(1.0)
    clack = lowpass(r.standard_normal(len(t)), 4000.0) * np.exp(-t / 0.01)
    freq = 180.0 + 1400.0 * np.clip(t / 0.45, 0.0, 1.0) ** 2
    phase = 2.0 * np.pi * np.cumsum(freq) / RATE
    whine = (np.sin(phase) + 0.5 * np.sign(np.sin(2.0 * phase))) * np.clip((t - 0.02) / 0.05, 0.0, 1.0)
    whine *= np.exp(-np.maximum(t - 0.7, 0.0) / 0.08)
    return normalize(clack + lowpass(whine, 6000.0) * 0.6, 0.8)


def footstep_warden():
    # WARDEN-7's foot: a heavy metal clank on deck plate, a servo whirr and a short ring.
    r = own_rng("footstep_warden")
    t = t_axis(0.45)
    impact = lowpass(r.standard_normal(len(t)), 2500.0) * env_ad(t, 0.001, 0.02)
    thud = glide_sine(t, 120.0, 60.0, 0.03) * env_ad(t, 0.002, 0.06) * 1.4
    ring = (np.sin(2.0 * np.pi * 610.0 * t) + 0.6 * np.sin(2.0 * np.pi * 1370.0 * t)) * env_ad(t, 0.002, 0.09) * 0.25
    servo = np.sin(2.0 * np.pi * (300.0 + 200.0 * t) * t) * np.clip(t / 0.03, 0.0, 1.0) * np.exp(-t / 0.08) * 0.15
    return normalize(impact + thud + ring + servo, 0.85)


def footstep_drifter():
    # A Drifter's shuffle: a soft, wet drag with no sharp onset.
    r = own_rng("footstep_drifter")
    t = t_axis(0.5)
    drag = lowpass(r.standard_normal(len(t)), 900.0) * np.sin(np.pi * np.clip(t / 0.4, 0.0, 1.0)) ** 2
    squelch = lowpass(r.standard_normal(len(t)), 400.0) * env_ad(t, 0.03, 0.06) * 1.5
    return normalize(drag + squelch, 0.7)


def dodge():
    # A servo-driven lunge: a short air rush with a falling motor whine under it.
    r = own_rng("dodge")
    t = t_axis(0.4)
    rush = lowpass(r.standard_normal(len(t)), 2200.0) * np.sin(np.pi * np.clip(t / 0.3, 0.0, 1.0)) ** 1.5
    whine = glide_sine(t, 900.0, 380.0, 0.12) * env_ad(t, 0.01, 0.12) * 0.4
    return normalize(rush + whine, 0.7)


def nail_gun():
    # Ines' nail gun: a pneumatic puff and a sharp tack, much quieter in character than the rifle.
    r = own_rng("nail_gun")
    t = t_axis(0.25)
    puff = lowpass(r.standard_normal(len(t)), 3000.0) * env_ad(t, 0.002, 0.03)
    tack = np.sin(2.0 * np.pi * 2300.0 * t) * np.exp(-t / 0.01) * 0.5
    return normalize(puff + tack, 0.6)


def footstep_light():
    # A light boot on deck plate: a soft tap with a little grit.
    r = own_rng("footstep_light")
    t = t_axis(0.2)
    tap = lowpass(r.standard_normal(len(t)), 2000.0) * env_ad(t, 0.001, 0.015)
    knock = glide_sine(t, 220.0, 140.0, 0.02) * env_ad(t, 0.001, 0.03) * 0.6
    return normalize(tap + knock, 0.6)


def beacon_ping():
    # The survey beacon: a lower, double sonar ping, so it never sounds like your own scanner.
    t = t_axis(1.0)
    out = np.zeros(len(t))
    for start in (0.0, 0.16):
        local = np.maximum(t - start, 0.0)
        out += (t >= start) * np.sin(2.0 * np.pi * 880.0 * local) * np.exp(-local / 0.25) * np.clip(local / 0.004, 0.0, 1.0)
    return normalize(out, 0.75)


# --- Enemy voices (Agent 3, for Agent 2). Each enemy gets moan (idle), attack (wind-up snarl) and
# death (cry); the Mimic also gets reveal (the shriek when its disguise breaks). Built at pitch 1.0:
# set the enemy's voice.base_pitch to 1.0 when switching to these. ---


def clicks(t, r, rate_hz, jitter, tau, cutoff):
    """A train of short filtered-noise clicks at about rate_hz, each start jittered by +-jitter."""
    out = np.zeros(len(t))
    burst = lowpass(r.standard_normal(int(0.03 * RATE)), cutoff) * np.exp(-np.arange(int(0.03 * RATE)) / RATE / tau)
    start = 0.0
    while start < t[-1]:
        n = int(start * RATE)
        m = min(len(burst), len(t) - n)
        out[n : n + m] += burst[:m] * (0.6 + 0.4 * r.random())
        start += (1.0 / rate_hz) * (1.0 + jitter * (2.0 * r.random() - 1.0))
    return out


def stalker_moan():
    # The Stalker barely makes a sound: slow wet breathing with a dry click-train in it.
    r = own_rng("stalker_moan")
    t = t_axis(2.2)
    breath_env = np.sin(np.pi * np.clip(t / 1.0, 0.0, 1.0)) ** 2 + 0.7 * np.sin(np.pi * np.clip((t - 1.1) / 1.0, 0.0, 1.0)) ** 2
    breath = lowpass(r.standard_normal(len(t)), 1800.0) * breath_env * 0.6
    chatter = clicks(t, r, 14.0, 0.4, 0.003, 4500.0) * np.sin(np.pi * np.clip((t - 0.5) / 1.2, 0.0, 1.0)) * 0.8
    return normalize(breath + chatter, 0.6)


def stalker_attack():
    # The lunge: the clicks speed into a rattle, then a short tearing hiss.
    r = own_rng("stalker_attack")
    t = t_axis(0.7)
    rate = 20.0 + 140.0 * (t / t[-1]) ** 2
    phase = 2.0 * np.pi * np.cumsum(rate) / RATE
    rattle = lowpass(r.standard_normal(len(t)), 4000.0) * (0.5 + 0.5 * np.sign(np.sin(phase))) * np.clip(t / 0.45, 0.0, 1.0)
    hiss = lowpass(r.standard_normal(len(t)), 7000.0) * np.clip((t - 0.45) / 0.05, 0.0, 1.0) * np.exp(-np.maximum(t - 0.5, 0.0) / 0.06)
    return normalize(rattle * 0.8 + hiss, 0.85)


def stalker_death():
    # A hard, high clicking seizure that stutters out.
    r = own_rng("stalker_death")
    t = t_axis(1.1)
    seizure = clicks(t, r, 45.0, 0.6, 0.004, 5000.0) * env_ad(t, 0.005, 0.35)
    shriek = glide_sine(t, 1900.0, 700.0, 0.2) * env_ad(t, 0.005, 0.15) * 0.4
    return normalize(seizure + shriek, 0.85)


def mimic_moan():
    # Disguised it is silent; awake it hums like a machine that isn't quite right: a detuned mains
    # buzz that keeps slipping pitch.
    r = own_rng("mimic_moan")
    t = t_axis(2.0)
    slip = 1.0 + 0.06 * np.sin(2.0 * np.pi * 0.9 * t) * np.sin(2.0 * np.pi * 3.7 * t)
    phase_a = 2.0 * np.pi * np.cumsum(120.0 * slip) / RATE
    phase_b = 2.0 * np.pi * np.cumsum(123.5 * slip) / RATE
    buzz = sum((np.sin(k * phase_a) + np.sin(k * phase_b)) / k for k in range(1, 10))
    grain = lowpass(r.standard_normal(len(t)), 2500.0) * 0.3
    swell = np.sin(np.pi * np.clip(t / t[-1], 0.0, 1.0)) ** 1.2
    return normalize(lowpass(buzz + grain, 1800.0) * swell, 0.75)


def mimic_reveal():
    # The disguise breaks: a sheet-metal crack, then a shriek that tears upward.
    r = own_rng("mimic_reveal")
    t = t_axis(0.9)
    crack = lowpass(r.standard_normal(len(t)), 6000.0) * env_ad(t, 0.001, 0.025) * 1.5
    freq = 300.0 + 1500.0 * (1.0 - np.exp(-t / 0.15))
    phase = 2.0 * np.pi * np.cumsum(freq * (1.0 + 0.03 * np.sin(2.0 * np.pi * 37.0 * t))) / RATE
    shriek = np.sign(np.sin(phase)) * np.abs(np.sin(phase)) ** 0.5
    shriek = lowpass(shriek, 5000.0) * np.clip((t - 0.03) / 0.04, 0.0, 1.0) * np.exp(-np.maximum(t - 0.35, 0.0) / 0.15)
    return normalize(crack + shriek * 0.8, 0.9)


def mimic_attack():
    # The wind-up: the machine hum rising and grinding.
    r = own_rng("mimic_attack")
    t = t_axis(0.75)
    freq = 120.0 + 280.0 * (t / t[-1]) ** 2
    phase = 2.0 * np.pi * np.cumsum(freq) / RATE
    buzz = sum(np.sin(k * phase) / k for k in range(1, 12))
    grind = lowpass(r.standard_normal(len(t)), 3500.0) * (0.5 + 0.5 * np.sin(2.0 * np.pi * 27.0 * t)) * 0.6
    swell = np.clip(t / 0.5, 0.0, 1.0) ** 1.5 * np.exp(-np.maximum(t - 0.62, 0.0) / 0.04)
    return normalize(lowpass(buzz + grind, 3000.0) * swell, 0.9)


def mimic_death():
    # The hum winds down like a dying motor under a burst of static.
    r = own_rng("mimic_death")
    t = t_axis(1.2)
    freq = 40.0 + 200.0 * np.exp(-t / 0.3)
    phase = 2.0 * np.pi * np.cumsum(freq) / RATE
    buzz = sum(np.sin(k * phase) / k for k in range(1, 10)) * env_ad(t, 0.005, 0.45)
    static = lowpass(r.standard_normal(len(t)), 5000.0) * env_ad(t, 0.002, 0.12)
    return normalize(lowpass(buzz, 2000.0) + static * 0.7, 0.85)


def listener_moan():
    # Very low and wide: a slow resonant drone that swells like something drawing breath.
    r = own_rng("listener_moan")
    t = t_axis(2.6)
    freq = 48.0 * (1.0 + 0.02 * np.sin(2.0 * np.pi * 0.5 * t))
    phase = 2.0 * np.pi * np.cumsum(freq) / RATE
    drone = sum(np.sin(k * phase) / k ** 1.3 for k in range(1, 9))
    air = lowpass(r.standard_normal(len(t)), 500.0) * 0.6
    swell = np.sin(np.pi * np.clip(t / t[-1], 0.0, 1.0)) ** 2
    return normalize(lowpass(drone + air, 700.0) * swell, 0.8)


def listener_attack():
    # The charge: a deep roar that builds fast, with a rumble you feel more than hear.
    r = own_rng("listener_attack")
    t = t_axis(0.8)
    freq = 55.0 + 90.0 * (t / t[-1]) ** 1.5
    phase = 2.0 * np.pi * np.cumsum(freq * (1.0 + 0.05 * np.sin(2.0 * np.pi * 19.0 * t))) / RATE
    roar = sum(np.sin(k * phase) / k for k in range(1, 14))
    rumble = lowpass(r.standard_normal(len(t)), 300.0) * 1.2
    swell = np.clip(t / 0.4, 0.0, 1.0) ** 1.2 * np.exp(-np.maximum(t - 0.68, 0.0) / 0.05)
    return normalize(lowpass(roar + rumble, 1500.0) * swell, 0.9)


def listener_death():
    # A long, low groan sliding down into nothing.
    r = own_rng("listener_death")
    t = t_axis(1.6)
    freq = 30.0 + 90.0 * np.exp(-t / 0.5)
    phase = 2.0 * np.pi * np.cumsum(freq) / RATE
    groan = sum(np.sin(k * phase) / k for k in range(1, 12))
    rattle = lowpass(r.standard_normal(len(t)), 900.0) * (0.5 + 0.5 * np.sign(np.sin(2.0 * np.pi * 11.0 * t))) * 0.5
    return normalize(lowpass(groan + rattle, 1200.0) * env_ad(t, 0.02, 0.5), 0.85)


def swarm_moan():
    # Small and many: a quick, high chitter.
    r = own_rng("swarm_moan")
    t = t_axis(0.8)
    chitter = clicks(t, r, 30.0, 0.5, 0.002, 6000.0)
    squeak = glide_sine(t, 2600.0, 2100.0, 0.1) * (0.5 + 0.5 * np.sign(np.sin(2.0 * np.pi * 9.0 * t))) * 0.15
    swell = np.sin(np.pi * np.clip(t / t[-1], 0.0, 1.0))
    return normalize((chitter + squeak) * swell, 0.6)


def swarm_attack():
    # A rising skitter that ends in a squeal.
    r = own_rng("swarm_attack")
    t = t_axis(0.45)
    rate = 30.0 + 90.0 * t / t[-1]
    phase = 2.0 * np.pi * np.cumsum(rate) / RATE
    skitter = lowpass(r.standard_normal(len(t)), 6000.0) * (0.5 + 0.5 * np.sign(np.sin(phase)))
    squeal = glide_sine(t, 1800.0, 3200.0, 0.15) * np.clip((t - 0.25) / 0.05, 0.0, 1.0) * 0.5
    swell = np.clip(t / 0.3, 0.0, 1.0) * np.exp(-np.maximum(t - 0.38, 0.0) / 0.03)
    return normalize((skitter * 0.7 + squeal) * swell, 0.8)


def swarm_death():
    # A short pop and squeak.
    r = own_rng("swarm_death")
    t = t_axis(0.35)
    pop = lowpass(r.standard_normal(len(t)), 3000.0) * env_ad(t, 0.001, 0.015) * 1.5
    squeak = glide_sine(t, 3000.0, 1200.0, 0.06) * env_ad(t, 0.003, 0.07) * 0.5
    return normalize(pop + squeak, 0.75)



# --- Ines Varga's kit (Agent 3): lighter, human sounds next to WARDEN-7's machine ones. ---


def dodge_light():
    # Ines' dodge: a quick cloth swish and a soft boot scuff, no motor.
    r = own_rng("dodge_light")
    t = t_axis(0.3)
    swish = lowpass(r.standard_normal(len(t)), 3500.0) * np.sin(np.pi * np.clip(t / 0.18, 0.0, 1.0)) ** 2
    scuff = lowpass(r.standard_normal(len(t)), 1200.0) * env_ad(np.maximum(t - 0.17, 0.0), 0.005, 0.03) * (t >= 0.17)
    return normalize(swish * 0.7 + scuff, 0.55)


def player_hurt_light():
    # Ines hurt: a dull hit on cloth and a short, breathy grunt (a voiced buzz through a low-pass).
    r = own_rng("player_hurt_light")
    t = t_axis(0.5)
    hit = lowpass(r.standard_normal(len(t)), 1500.0) * env_ad(t, 0.001, 0.025) * 1.2
    local = np.maximum(t - 0.03, 0.0)
    freq = 210.0 - 60.0 * np.clip(local / 0.3, 0.0, 1.0)
    phase = 2.0 * np.pi * np.cumsum(freq) / RATE
    voice = sum(np.sin(k * phase) / k for k in range(1, 8))
    breath = lowpass(r.standard_normal(len(t)), 2500.0) * 0.4
    grunt = lowpass(voice + breath, 1600.0) * env_ad(local, 0.02, 0.1) * (t >= 0.03)
    return normalize(hit + grunt * 0.8, 0.8)


def beacon_drop():
    # The beacon set down: a plastic clack, then a two-note start-up chirp.
    r = own_rng("beacon_drop")
    t = t_axis(0.6)
    clack = lowpass(r.standard_normal(len(t)), 5000.0) * env_ad(t, 0.001, 0.012)
    chirp = np.zeros(len(t))
    for start, f in ((0.12, 660.0), (0.24, 990.0)):
        local = np.maximum(t - start, 0.0)
        chirp += (t >= start) * np.sin(2.0 * np.pi * f * local) * np.exp(-local / 0.06) * np.clip(local / 0.003, 0.0, 1.0)
    return normalize(clack + chirp * 0.5, 0.7)


def beacon_pickup():
    # Picked back up: the chirp falling (power-down) and a latch click.
    r = own_rng("beacon_pickup")
    t = t_axis(0.5)
    out = np.zeros(len(t))
    for start, f in ((0.0, 990.0), (0.1, 660.0)):
        local = np.maximum(t - start, 0.0)
        out += (t >= start) * np.sin(2.0 * np.pi * f * local) * np.exp(-local / 0.05) * np.clip(local / 0.003, 0.0, 1.0)
    latch = lowpass(r.standard_normal(len(t)), 4000.0) * env_ad(np.maximum(t - 0.22, 0.0), 0.001, 0.01) * (t >= 0.22)
    return normalize(out * 0.5 + latch, 0.65)

# --- Music loops: LOOP_S long, a whole number of beats at MUSIC_BPM, so the layers stay in step. ---
MUSIC_BPM = 90.0
LOOP_S = 8.0  # 12 beats at 90 bpm
TAIL_S = 1.0  # extra audio rendered past the loop and cross-faded into its start


def seamless(x):
    """Folds the tail past LOOP_S back over the start, so the end runs into the start unbroken."""
    n = int(LOOP_S * RATE)
    tail = x[n:]
    out = x[:n].copy()
    fade = np.linspace(0.0, 1.0, len(tail))
    out[: len(tail)] = out[: len(tail)] * fade + tail * (1.0 - fade)
    return out


def beats():
    """Start times (s) of every beat in the loop."""
    beat = 60.0 / MUSIC_BPM
    return [i * beat for i in range(int(round(LOOP_S / beat)))]


def place(t, start, sound):
    """`sound` (an array) laid into an array the length of `t` at `start` seconds, wrapping round."""
    out = np.zeros(len(t))
    i = int(start * RATE) % len(t)
    n = min(len(sound), len(t))
    end = i + n
    if end <= len(t):
        out[i:end] += sound[:n]
    else:
        first = len(t) - i
        out[i:] += sound[:first]
        out[: n - first] += sound[first:n]
    return out


def music_drone():
    # The bed: low A with a slow-beating detuned twin, a fifth, and dark air. Every partial completes
    # whole cycles in LOOP_S (multiples of 1/8 Hz), and the noise is cross-faded, so it loops.
    r = own_rng("music_drone")
    t = t_axis(LOOP_S + TAIL_S)
    swell = 0.75 + 0.25 * np.sin(2.0 * np.pi * 0.25 * t)
    tone = (np.sin(2.0 * np.pi * 55.0 * t) + 0.8 * np.sin(2.0 * np.pi * 55.25 * t)
            + 0.45 * np.sin(2.0 * np.pi * 82.5 * t) + 0.25 * np.sin(2.0 * np.pi * 110.0 * t)
            + 0.12 * np.sin(2.0 * np.pi * 220.125 * t))
    air = lowpass(r.standard_normal(len(t)), 300.0) * 2.5
    return normalize(seamless((tone + air) * swell), 0.7)


def music_perc_1():
    # Threat layer 1: a slow heartbeat thump (lub-dub) every other beat.
    t = t_axis(LOOP_S)
    hit_t = t_axis(0.5)
    thump = glide_sine(hit_t, 90.0, 42.0, 0.05) * env_ad(hit_t, 0.003, 0.12)
    out = np.zeros(len(t))
    beat = 60.0 / MUSIC_BPM
    for i, start in enumerate(beats()):
        if i % 2 == 0:
            out += place(t, start, thump)
            out += place(t, start + beat * 0.33, thump * 0.6)
    return normalize(lowpass(out, 700.0), 0.8)


def music_perc_2():
    # Threat layer 2: urgent metallic ticks on every eighth and a deep tom on the off-beats.
    r = own_rng("music_perc_2")
    t = t_axis(LOOP_S)
    tick_t = t_axis(0.12)
    tick = lowpass(r.standard_normal(len(tick_t)), 7000.0) * np.exp(-tick_t / 0.012)
    tick += np.sin(2.0 * np.pi * 3100.0 * tick_t) * np.exp(-tick_t / 0.02) * 0.3
    tom_t = t_axis(0.6)
    tom = glide_sine(tom_t, 150.0, 70.0, 0.08) * env_ad(tom_t, 0.002, 0.18)
    out = np.zeros(len(t))
    beat = 60.0 / MUSIC_BPM
    for i, start in enumerate(beats()):
        out += place(t, start, tick * (0.9 if i % 2 == 0 else 0.6))
        out += place(t, start + beat * 0.5, tick * 0.45)
        if i % 2 == 1:
            out += place(t, start, tom * 1.6)
    return normalize(out, 0.8)



# --- Hand flares (HandFlares, HandFlare). Own noise generators, so they can be written alone. ---


def pickup_flare():
    # A cardboard tube picked up: a dry rattle and a soft paper tap.
    r = own_rng("pickup_flare")
    t = t_axis(0.3)
    tap = lowpass(r.standard_normal(len(t)), 1800.0) * env_ad(t, 0.001, 0.015)
    rattle = lowpass(r.standard_normal(len(t)), 5000.0) * env_ad(t, 0.004, 0.04) * (0.6 + 0.4 * np.sin(2.0 * np.pi * 45.0 * t))
    return normalize(tap + 0.5 * rattle, 0.7)


def flare_throw():
    # Striking the cap: a scratch, then the hot rush of ignition that whooshes away.
    r = own_rng("flare_throw")
    t = t_axis(0.6)
    scratch = lowpass(r.standard_normal(len(t)), 6000.0) * env_ad(t, 0.002, 0.03)
    rush = lowpass(r.standard_normal(len(t)), 3500.0) * np.clip((t - 0.03) / 0.04, 0.0, 1.0) * np.exp(-np.maximum(t - 0.08, 0.0) / 0.18)
    return normalize(scratch + 0.8 * rush, 0.7)


def flare_land():
    # A light tube hitting deck plate: a hollow tock and two small bounces.
    r = own_rng("flare_land")
    t = t_axis(0.5)
    out = np.zeros(len(t))
    for start, gain in ((0.0, 1.0), (0.12, 0.45), (0.2, 0.2)):
        local = np.maximum(t - start, 0.0)
        hit = (t >= start) * (np.sin(2.0 * np.pi * 520.0 * local) + 0.5 * np.sin(2.0 * np.pi * 1310.0 * local)) * np.exp(-local / 0.025)
        click = (t >= start) * lowpass(r.standard_normal(len(t)), 4000.0) * np.exp(-local / 0.006)
        out += gain * (hit + click)
    return normalize(out, 0.75)


def flare_burn():
    # The sputtering burn, written as a seamless loop: a hiss with crackle and slow uneven surges.
    r = own_rng("flare_burn")
    seconds = 2.0
    t = t_axis(seconds)
    n = len(t)
    hiss = lowpass(r.standard_normal(n), 7000.0)
    surge = 0.75 + 0.25 * np.sin(2.0 * np.pi * t / seconds * 3.0) * np.sin(2.0 * np.pi * t / seconds * 5.0 + 1.3)
    crackle = np.zeros(n)
    for pos in r.integers(0, n - 400, 70):
        local = np.arange(400) / RATE
        crackle[pos:pos + 400] += r.uniform(0.4, 1.0) * r.standard_normal(400) * np.exp(-local / 0.002)
    x = hiss * surge + 1.2 * crackle
    # Crossfade the tail into the head so the loop has no seam.
    fade = int(0.05 * RATE)
    ramp = np.linspace(0.0, 1.0, fade)
    x[:fade] = x[:fade] * ramp + x[-fade:] * (1.0 - ramp)
    x = x[:-fade]
    return normalize(x, 0.6)

NEW_SOUNDS = {
    "pickup_flare": (pickup_flare, OUT_DIR, True),
    "flare_throw": (flare_throw, OUT_DIR, True),
    "flare_land": (flare_land, OUT_DIR, True),
    "flare_burn": (flare_burn, OUT_DIR, False),
    "nail_gun": (nail_gun, OUT_DIR, True),
    "footstep_light": (footstep_light, OUT_DIR, True),
    "beacon_ping": (beacon_ping, OUT_DIR, True),
    "music_drone": (music_drone, MUSIC_DIR, False),
    "music_perc_1": (music_perc_1, MUSIC_DIR, False),
    "music_perc_2": (music_perc_2, MUSIC_DIR, False),
    "dodge": (dodge, OUT_DIR, True),
    "footstep_warden": (footstep_warden, OUT_DIR, True),
    "footstep_drifter": (footstep_drifter, OUT_DIR, True),
    "overclock": (overclock, OUT_DIR, True),
    "stalker_moan": (stalker_moan, OUT_DIR, True),
    "stalker_attack": (stalker_attack, OUT_DIR, True),
    "stalker_death": (stalker_death, OUT_DIR, True),
    "mimic_moan": (mimic_moan, OUT_DIR, True),
    "mimic_reveal": (mimic_reveal, OUT_DIR, True),
    "mimic_attack": (mimic_attack, OUT_DIR, True),
    "mimic_death": (mimic_death, OUT_DIR, True),
    "listener_moan": (listener_moan, OUT_DIR, True),
    "listener_attack": (listener_attack, OUT_DIR, True),
    "listener_death": (listener_death, OUT_DIR, True),
    "swarm_moan": (swarm_moan, OUT_DIR, True),
    "swarm_attack": (swarm_attack, OUT_DIR, True),
    "swarm_death": (swarm_death, OUT_DIR, True),
    "dodge_light": (dodge_light, OUT_DIR, True),
    "player_hurt_light": (player_hurt_light, OUT_DIR, True),
    "beacon_drop": (beacon_drop, OUT_DIR, True),
    "beacon_pickup": (beacon_pickup, OUT_DIR, True),
}


def main():
    if not os.path.isfile("project.godot"):
        sys.exit("Run from the project root (where project.godot is).")
    names = sys.argv[1:]
    if names:
        unknown = [n for n in names if n not in NEW_SOUNDS]
        if unknown:
            sys.exit("Unknown or legacy sound(s): %s. Run with no names to write everything." % ", ".join(unknown))
        for name in names:
            fn, out_dir, fade = NEW_SOUNDS[name]
            write(name, fn(), out_dir, fade)
        return
    write("pulse_ping", pulse_ping())
    write("pulse_echo", pulse_echo())
    write("gunshot", gunshot())
    write("drifter_moan", drifter_moan())
    write("drifter_death", drifter_death())
    # New sounds go at the end: the noise generator is shared, so this keeps the ones above unchanged.
    write("drifter_attack", drifter_attack())
    write("player_hurt", player_hurt())
    write("pickup_medkit", pickup_medkit())
    write("pickup_battery", pickup_battery())
    write("reload", reload_sound())
    write("dry_fire", dry_fire())
    write("pickup_ammo", pickup_ammo())
    write("pickup_overcharge", pickup_overcharge())
    write("pickup_floodlight", pickup_floodlight())
    write("pickup_decoy", pickup_decoy())
    write("pickup_emp", pickup_emp())
    write("decoy_ping", decoy_ping())
    for name, (fn, out_dir, fade) in NEW_SOUNDS.items():
        write(name, fn(), out_dir, fade)


if __name__ == "__main__":
    main()
