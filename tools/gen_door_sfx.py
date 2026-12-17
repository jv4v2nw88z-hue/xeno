# The boss arena's door sounds (BossArena, scripts/levels/boss_arena.gd).
# Usage (from the project root): python tools/gen_door_sfx.py
# Needs numpy only. Deterministic (fixed seeds), mono, 16-bit, 44.1 kHz.
#
# What it writes (assets/audio/sfx/, plain git files, not LFS, see .gitattributes):
# - arena_door_slam.wav: the arena's steel shutters slamming up out of the floor behind the
#   player. A grinding rush, a deep metal impact with a sub thump, then a long ringing rattle.
# - arena_door_open.wav: the shutters grinding back down once the boss is dead.
# Original synthesis (no samples, no third-party material): CC0, our own work.

import os
import wave

import numpy as np

RATE = 44100
OUT_DIR = os.path.join("assets", "audio", "sfx")


def rng_for(name):
    return np.random.default_rng(sum(ord(c) * (i + 1) for i, c in enumerate(name)))


def t_axis(seconds):
    return np.arange(int(seconds * RATE)) / RATE


def band(x, lo, hi):
    """Band-pass by FFT mask (soft edges)."""
    spec = np.fft.rfft(x)
    freqs = np.fft.rfftfreq(len(x), 1.0 / RATE)
    mask = 1.0 / (1.0 + (lo / np.maximum(freqs, 1.0)) ** 4) / (1.0 + (freqs / hi) ** 4)
    return np.fft.irfft(spec * mask, len(x))


def ring(t, hz, tau, phase=0.0):
    return np.sin(2.0 * np.pi * hz * t + phase) * np.exp(-t / tau)


def write(name, x):
    x = x / max(np.max(np.abs(x)), 1e-9) * 0.9
    data = (np.clip(x, -1.0, 1.0) * 32767.0).astype(np.int16)
    path = os.path.join(OUT_DIR, name + ".wav")
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(data.tobytes())
    print("wrote", path)


def slam():
    rng = rng_for("arena_door_slam")
    rise_s = 0.32
    total = 2.6
    t = t_axis(total)
    out = np.zeros_like(t)
    # The grinding rush up out of the floor.
    n_rise = int(rise_s * RATE)
    grind = band(rng.standard_normal(n_rise), 90.0, 900.0)
    rise_t = t[:n_rise]
    grind *= (rise_t / rise_s) ** 2
    grind *= 1.0 + 0.6 * np.sin(2.0 * np.pi * 37.0 * rise_t)
    out[:n_rise] += 0.35 * grind / max(np.max(np.abs(grind)), 1e-9)
    # The impact: a sub thump, a body of low partials and a metal clang.
    it = t[n_rise:] - rise_s
    hit = np.zeros_like(it)
    hit += 1.0 * ring(it, 42.0, 0.35)
    hit += 0.6 * ring(it, 71.0, 0.5, 0.4)
    for hz, tau, amp in ((183.0, 0.9, 0.35), (267.5, 0.7, 0.28), (411.0, 0.55, 0.2), (622.0, 0.4, 0.14), (1013.0, 0.25, 0.08)):
        hit += amp * ring(it, hz * (1.0 + 0.004 * np.sin(2.0 * np.pi * 5.0 * it)), tau, rng.uniform(0, 6.28))
    crack = band(rng.standard_normal(len(it)), 300.0, 5000.0) * np.exp(-it / 0.03)
    hit += 0.9 * crack / max(np.max(np.abs(crack)), 1e-9)
    # The shutter rattling in its frame after the hit.
    rattle = band(rng.standard_normal(len(it)), 250.0, 1800.0)
    rattle *= np.exp(-it / 0.45) * (0.5 + 0.5 * np.sign(np.sin(2.0 * np.pi * 14.0 * it)))
    hit += 0.18 * rattle / max(np.max(np.abs(rattle)), 1e-9)
    out[n_rise:] += hit
    # A soft fade at the very end.
    out *= np.clip((total - t) / 0.2, 0.0, 1.0)
    return out


def open_grind():
    rng = rng_for("arena_door_open")
    total = 1.9
    t = t_axis(total)
    grind = band(rng.standard_normal(len(t)), 60.0, 700.0)
    grind *= 1.0 + 0.7 * np.sin(2.0 * np.pi * 23.0 * t) * np.sin(2.0 * np.pi * 0.9 * t)
    env = np.clip(t / 0.15, 0.0, 1.0) * np.clip((1.5 - t) / 0.3, 0.0, 1.0)
    out = 0.5 * grind / max(np.max(np.abs(grind)), 1e-9) * env
    out += 0.6 * ring(t, 48.0, 0.6) * np.clip(t / 0.05, 0.0, 1.0)
    # A dull thunk as the shutters bottom out.
    end_t = np.maximum(t - 1.45, 0.0)
    thunk = (t >= 1.45) * (ring(end_t, 55.0, 0.18) + 0.3 * ring(end_t, 140.0, 0.12))
    out += 0.8 * thunk
    out *= np.clip((total - t) / 0.15, 0.0, 1.0)
    return out


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    write("arena_door_slam", slam())
    write("arena_door_open", open_grind())


if __name__ == "__main__":
    main()
