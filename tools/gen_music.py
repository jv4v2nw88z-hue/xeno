# The music: one looping cue per scene (docs/08-art-audio.md, "Music").
# Usage (from the project root): python tools/gen_music.py [cue ...]
#        python tools/gen_music.py --check     (measures the .ogg files already written)
# Needs numpy, scipy and ffmpeg (with libvorbis) on PATH. Deterministic (fixed seeds).
#
# What it writes: assets/audio/music/<cue>_<stem>.ogg, stereo, 32 kHz, Ogg Vorbis.
# - Run cues (act_1..act_4, boss_1..boss_4) have three stems of the same length that the game starts
#   together and layers by threat (MusicDirector): bed (always up), tension, danger.
# - Scene cues (title, hub, loadout, ending, run_over) have one stem, bed.
# The cue sheet (mood, key, tempo, bars, what starts each cue) is CUES below and data/music.json.
#
# How the loops stay seamless: every stem is built on a circle. Tones are made in the frequency
# domain at whole numbers of cycles per loop, filters and reverb are FFT (circular) operations, and
# events near the end wrap their tails round to the start. So the last sample runs into the first
# with no click and no gap; --check decodes each .ogg and measures the jump at the wrap.
#
# Leaving room for the sound effects: every stem is cut by about 9 dB around the 185 Hz scan ping
# (PING_HZ) and rolled off under 28 Hz. The game also ducks the music under each pulse
# (data/music.json duck_*).
#
# Everything here is original synthesis (no samples, no third-party material): CC0, our own work.

import hashlib
import json
import os
import subprocess
import sys
import tempfile

import numpy as np
from scipy import signal
from scipy.io import wavfile

RATE = 32000
OUT_DIR = os.path.join("assets", "audio", "music")
PING_HZ = 185.0
PING_WIDTH_HZ = 40.0
PING_CUT = 0.35  # gain left at the ping frequency (about -9 dB)
LOW_CUT_HZ = 28.0
PEAK = 0.89  # about -1 dBFS
# Target RMS per stem role, dBFS. The game sets the final level per stem (data/music.json).
TARGET_RMS_DB = {"bed": -21.0, "tension": -23.0, "danger": -22.0}
# Vorbis quality: the first of these whose decoded loop passes the seam check (see seam_ratio).
# Lossy coding leaves a small error that jumps at the wrap; q0 clicked on the smooth drones.
VORBIS_QUALITIES = ("2", "3", "4", "5", "6")
SEAM_LIMIT = 3.0  # --check: the jump at the wrap, at most this many times the steps right around it
SEAM_WINDOW = 64  # samples on each side of the wrap that set the local step size

# Note frequencies (A4 = 440).
def note(name):
    names = {"C": -9, "C#": -8, "Db": -8, "D": -7, "D#": -6, "Eb": -6, "E": -5, "F": -4, "F#": -3,
             "Gb": -3, "G": -2, "G#": -1, "Ab": -1, "A": 0, "A#": 1, "Bb": 1, "B": 2, "Cb": 2}
    pitch, octave = name[:-1], int(name[-1])
    return 440.0 * 2.0 ** ((names[pitch] + 12 * (octave - 4)) / 12.0)


def cents(f, c):
    return f * 2.0 ** (c / 1200.0)


# --- The loop: a circle of n samples -------------------------------------------------------------

class Loop:
    def __init__(self, bpm, bars, seed):
        self.bpm = bpm
        self.beat = 60.0 / bpm
        self.bars = bars
        self.n = int(round(bars * 4 * self.beat * RATE))
        self.seconds = self.n / RATE
        self.t = np.arange(self.n) / RATE
        self.freqs = np.fft.rfftfreq(self.n, 1.0 / RATE)
        self.rng = np.random.default_rng(seed)

    def bins(self, f):
        """Whole cycles per loop nearest to f (at least 1)."""
        return max(1, int(round(f * self.seconds)))

    def snap(self, f):
        return self.bins(f) / self.seconds

    def zeros(self):
        return np.zeros((2, self.n))

    def lfo(self, hz, phase=0.0):
        """0..1, periodic in the loop."""
        return 0.5 + 0.5 * np.sin(2 * np.pi * self.snap(hz) * self.t + phase)

    def beat_s(self, bar, beat):
        return (bar * 4 + beat) * self.beat


# --- Circular (FFT) tools ------------------------------------------------------------------------

def fft_mask(x, mask):
    spec = np.fft.rfft(x, axis=-1)
    return np.fft.irfft(spec * mask, n=x.shape[-1], axis=-1)


def band_mask(freqs, lo=None, hi=None, order=2):
    f = np.maximum(freqs, 1e-3)
    m = np.ones_like(f)
    if lo:
        m *= 1.0 / np.sqrt(1.0 + (lo / f) ** (2 * order))
    if hi:
        m *= 1.0 / np.sqrt(1.0 + (f / hi) ** (2 * order))
    return m


def band(lp, x, lo=None, hi=None, order=2):
    return fft_mask(x, band_mask(lp.freqs, lo, hi, order))


def formants(lp, x, peaks):
    """peaks: (hz, width_hz, gain)."""
    m = np.zeros_like(lp.freqs)
    for hz, width, gain in peaks:
        m += gain * np.exp(-0.5 * ((lp.freqs - hz) / width) ** 2)
    return fft_mask(x, m)


def spectral_tone(lp, f, max_hz=2500.0, tilt=1.0, odd_only=False, stereo=True):
    """A tone with harmonics h at amplitude 1/h**tilt, built on exact loop bins with random phases
    (a saw-like pad when tilt is 1, near a sine when tilt is large). Stereo: each side its own phases."""
    out = lp.zeros()
    nb = len(lp.freqs)
    k0 = lp.bins(f)
    for ch in range(2):
        spec = np.zeros(nb, dtype=complex)
        h = 1
        while k0 * h < nb and k0 * h / lp.seconds <= max_hz:
            if not odd_only or h % 2 == 1:
                spec[k0 * h] = (1.0 / h ** tilt) * np.exp(1j * lp.rng.uniform(0, 2 * np.pi))
            h += 1
        out[ch] = np.fft.irfft(spec, n=lp.n)
        if not stereo:
            out[1] = out[0]
            break
    return out / (np.max(np.abs(out)) + 1e-9)


def noise(lp):
    return lp.rng.standard_normal((2, lp.n))


def reverb(lp, x, decay_s=2.5, dark_hz=2500.0, wet=0.4, predelay_s=0.03):
    """A dark hall, convolved round the loop (tails wrap to the start)."""
    length = min(lp.n, int((predelay_s + decay_s * 5.0) * RATE))
    tt = np.arange(length) / RATE
    out = np.empty_like(x)
    for ch in range(2):
        ir = np.zeros(lp.n)
        tail = lp.rng.standard_normal(length) * np.exp(-tt / decay_s) * np.clip(tt / 0.02, 0, 1)
        tail = signal.sosfilt(signal.butter(2, dark_hz, "lowpass", fs=RATE, output="sos"), tail)
        start = int(predelay_s * RATE)
        ir[start:start + length] = tail[:lp.n - start]
        ir /= np.sqrt(np.sum(ir ** 2)) + 1e-9
        wet_sig = np.fft.irfft(np.fft.rfft(x[ch]) * np.fft.rfft(ir), n=lp.n)
        out[ch] = x[ch] + wet * wet_sig * (np.sqrt(np.mean(x[ch] ** 2)) / (np.sqrt(np.mean(wet_sig ** 2)) + 1e-12))
    return out


def place(lp, buf, sound, at_s, gain=1.0, pan=0.0):
    """Add a short mono sound at at_s (wrapping round the loop), panned -1..1."""
    start = int(round(at_s * RATE)) % lp.n
    idx = (start + np.arange(len(sound))) % lp.n
    left = np.cos((pan + 1) * np.pi / 4) * gain
    right = np.sin((pan + 1) * np.pi / 4) * gain
    np.add.at(buf[0], idx, sound * left)
    np.add.at(buf[1], idx, sound * right)


# --- Short sounds (mono) -------------------------------------------------------------------------

def _t(seconds):
    return np.arange(int(seconds * RATE)) / RATE


def _lp(x, hz, order=2):
    return signal.sosfilt(signal.butter(order, min(hz, RATE * 0.45), "lowpass", fs=RATE, output="sos"), x)


def _bp(x, lo, hi, order=2):
    return signal.sosfilt(signal.butter(order, [lo, min(hi, RATE * 0.45)], "bandpass", fs=RATE, output="sos"), x)


def _sweep(f_start, f_end, t, speed):
    f = f_end + (f_start - f_end) * np.exp(-t / speed)
    return 2 * np.pi * np.cumsum(f) / RATE


def kick(rng, f0=70.0, f1=38.0, dur=0.7, decay=0.28):
    t = _t(dur)
    body = np.sin(_sweep(f0, f1, t, 0.04)) * np.exp(-t / decay)
    click = _bp(rng.standard_normal(len(t)), 800, 3000) * np.exp(-t / 0.004) * 0.15
    return body + click


def heartbeat(rng, gap=0.24):
    first = kick(rng, 62.0, 40.0, 0.4, 0.12)
    second = kick(rng, 55.0, 38.0, 0.4, 0.1) * 0.7
    out = np.zeros(len(first) + int(gap * RATE))
    out[:len(first)] += first
    out[int(gap * RATE):] += second
    return out


def tom(rng, f=90.0, dur=0.6):
    t = _t(dur)
    body = np.sin(_sweep(f * 1.6, f, t, 0.025)) * np.exp(-t / 0.16)
    skin = _bp(rng.standard_normal(len(t)), f * 2, f * 8) * np.exp(-t / 0.03) * 0.35
    return body + skin


def tick(rng, bright=4000.0):
    t = _t(0.03)
    return _bp(rng.standard_normal(len(t)), bright * 0.6, bright * 1.8) * np.exp(-t / 0.005)


def metal(rng, f=110.0, dur=3.0, damp=1.0):
    """A struck pipe or plate: inharmonic partials, the high ones dying first."""
    t = _t(dur)
    out = np.zeros(len(t))
    for i, ratio in enumerate([1.0, 1.59, 2.14, 2.83, 3.75, 4.53, 5.92, 7.1]):
        fr = f * ratio * (1 + rng.uniform(-0.01, 0.01))
        if fr > RATE * 0.45:
            break
        out += np.sin(2 * np.pi * fr * t + rng.uniform(0, 6.28)) * np.exp(-t * (0.8 + i * 0.9) * damp) / (1 + i * 0.6)
    strike = _bp(rng.standard_normal(len(t)), f * 3, f * 12) * np.exp(-t / 0.01) * 0.3
    return out + strike


def bell(rng, f=440.0, dur=4.0, ratio=1.41, index=3.0):
    """FM bell: an inharmonic, glassy tone."""
    t = _t(dur)
    mod = index * np.exp(-t / (dur * 0.25)) * np.sin(2 * np.pi * f * ratio * t)
    return np.sin(2 * np.pi * f * t + mod) * np.exp(-t / (dur * 0.3)) * np.clip(t / 0.004, 0, 1)


def blip(rng, f=1800.0, dur=0.09):
    t = _t(dur)
    return np.sin(2 * np.pi * f * t) * np.exp(-t / (dur * 0.3)) * np.clip(t / 0.002, 0, 1)


def stab(rng, freqs, dur=0.6, bright=1400.0):
    """A brass-like stab: a saw chord with a fast attack and a closing filter."""
    t = _t(dur)
    out = np.zeros(len(t))
    for f in freqs:
        for c in (-7, 0, 7):
            fr = cents(f, c)
            phase = 2 * np.pi * fr * t + rng.uniform(0, 6.28)
            saw = 2.0 * ((phase / (2 * np.pi)) % 1.0) - 1.0
            out += saw
    env = np.clip(t / 0.012, 0, 1) * np.exp(-t / (dur * 0.35))
    return _lp(out * env, bright, 2) / len(freqs)


def scrape(rng, dur=1.5, lo=600.0, hi=3000.0):
    t = _t(dur)
    raw = rng.standard_normal(len(t))
    chunks = 8
    out = np.zeros(len(t))
    for i in range(chunks):
        a = int(i * len(t) / chunks)
        b = int((i + 1) * len(t) / chunks)
        centre = lo + (hi - lo) * i / (chunks - 1)
        piece = _bp(raw, centre * 0.8, centre * 1.25)[a:b]
        out[a:b] = piece
    env = np.sin(np.pi * t / dur) ** 2
    return _lp(out * env, hi * 1.5)


def soft_note(rng, f, dur=3.0):
    """A low FM 'piano' note for the slow cues."""
    t = _t(dur)
    mod = 1.2 * np.exp(-t / 0.4) * np.sin(2 * np.pi * f * 2.0 * t)
    return np.sin(2 * np.pi * f * t + mod) * np.exp(-t / (dur * 0.35)) * np.clip(t / 0.006, 0, 1)


# --- Long layers (circular, stereo) --------------------------------------------------------------

def drone(lp, f, voices=3, detune=7.0, cutoff=260.0, tilt=1.0, breathe=0.1):
    out = lp.zeros()
    for v in range(voices):
        c = (v - (voices - 1) / 2) * detune
        out += spectral_tone(lp, cents(f, c), max_hz=cutoff * 3, tilt=tilt)
    out = band(lp, out, hi=cutoff, order=2)
    out += 0.6 * spectral_tone(lp, f, max_hz=f * 1.5, tilt=4.0)  # the sub under it
    return out * (1 - breathe + breathe * lp.lfo(1.0 / lp.seconds * 2, lp.rng.uniform(0, 6.28)))


def pad(lp, freqs, cutoff=1400.0, swell_cycles=1, depth=0.6, detune=9.0):
    out = lp.zeros()
    for f in freqs:
        for c in (-detune, 0.0, detune):
            out += spectral_tone(lp, cents(f, c), max_hz=cutoff * 2, tilt=1.2)
    out = band(lp, out, lo=60.0, hi=cutoff)
    swell = 1 - depth + depth * lp.lfo(swell_cycles / lp.seconds, lp.rng.uniform(0, 6.28))
    return out * swell


def strings(lp, freqs, vib_hz=5.2, vib_depth=0.004, cutoff=1800.0, tremolo_hz=0.0, swell_cycles=1, depth=0.7):
    """Bowed cluster: saws with vibrato (all periodic in the loop), optional tremolo."""
    out = lp.zeros()
    t = lp.t
    for f in freqs:
        for ch in range(2):
            fr = lp.snap(cents(f, lp.rng.uniform(-6, 6)))
            vib = lp.snap(vib_hz * lp.rng.uniform(0.9, 1.1))
            base = 2 * np.pi * fr * t + (fr * vib_depth / vib) * np.sin(2 * np.pi * vib * t + lp.rng.uniform(0, 6.28))
            h = 1
            while fr * h < cutoff * 2.5:
                out[ch] += np.sin(h * base + lp.rng.uniform(0, 6.28)) / h
                h += 1
    out = band(lp, out, lo=80.0, hi=cutoff)
    if tremolo_hz > 0:
        out *= 0.35 + 0.65 * lp.lfo(tremolo_hz) ** 2
    return out * (1 - depth + depth * lp.lfo(swell_cycles / lp.seconds, lp.rng.uniform(0, 6.28)))


VOWEL_OO = [(300, 60, 1.0), (870, 90, 0.4), (2240, 150, 0.15)]
VOWEL_AH = [(700, 90, 1.0), (1220, 110, 0.6), (2600, 160, 0.25)]


def choir(lp, freqs, vowel=VOWEL_OO, swell_cycles=1, depth=0.6):
    raw = lp.zeros()
    for f in freqs:
        for c in (-12, -4, 4, 12):
            raw += spectral_tone(lp, cents(f, c), max_hz=4000, tilt=0.8)
    out = formants(lp, raw, vowel)
    return out * (1 - depth + depth * lp.lfo(swell_cycles / lp.seconds, lp.rng.uniform(0, 6.28)))


def rumble(lp, cutoff=85.0, cycles=3):
    return band(lp, noise(lp), lo=25.0, hi=cutoff, order=3) * (0.6 + 0.4 * lp.lfo(cycles / lp.seconds))


def breath(lp, period_beats=4.0, lo=350.0, hi=1600.0):
    env = lp.lfo(1.0 / (period_beats * lp.beat)) ** 3
    return band(lp, noise(lp), lo=lo, hi=hi) * env


def pump(lp, period_beats=2.0):
    env = lp.lfo(1.0 / (period_beats * lp.beat)) ** 2
    return band(lp, noise(lp), lo=70.0, hi=420.0, order=2) * env


def hum(lp, f):
    return spectral_tone(lp, f, max_hz=f * 6, tilt=1.6)


# --- Patterns ------------------------------------------------------------------------------------

def every_beat(lp, buf, sound_fn, beats, gain=1.0, pan_spread=0.0, bars=None):
    for bar in range(lp.bars if bars is None else bars):
        for b in beats:
            place(lp, buf, sound_fn(), lp.beat_s(bar, b), gain, lp.rng.uniform(-pan_spread, pan_spread))


def scatter(lp, buf, sound_fn, count, gain=1.0, pan_spread=0.7):
    for _ in range(count):
        place(lp, buf, sound_fn(), lp.rng.uniform(0, lp.seconds), gain * lp.rng.uniform(0.6, 1.0),
              lp.rng.uniform(-pan_spread, pan_spread))


def ticks(lp, buf, per_beat=4, density=0.7, gain=0.25, bright=4500.0):
    r = lp.rng
    for i in range(lp.bars * 4 * per_beat):
        if r.uniform() < density:
            accent = 1.0 if i % per_beat == 0 else r.uniform(0.35, 0.8)
            place(lp, buf, tick(r, bright * r.uniform(0.8, 1.2)), i * lp.beat / per_beat, gain * accent, r.uniform(-0.5, 0.5))


def mix(*parts):
    out = None
    for gain, part in parts:
        out = part * gain if out is None else out + part * gain
    return out


def norm(x):
    return x / (np.sqrt(np.mean(x ** 2)) + 1e-12)


# --- The cues ------------------------------------------------------------------------------------
# Each cue: (bpm, bars, builder). Run cues build bed, tension, danger; scene cues build bed.

def act_1(lp):
    """Pump halls (E): pipes, pumps, a heartbeat, then toms."""
    r = lp.rng
    root = note("E1")
    hits = lp.zeros()
    scatter(lp, hits, lambda: metal(r, r.choice([note("E2"), note("G2"), note("Bb2"), note("E3")]), 3.5, 0.7), 5, 0.6)
    bed = mix((1.0, norm(drone(lp, root, cutoff=230))), (0.45, norm(drone(lp, note("B1"), voices=2, cutoff=300))),
              (0.35, norm(pump(lp, 2.0))), (0.5, norm(reverb(lp, hits, 3.5, 1800, 0.8))))
    beat = lp.zeros()
    every_beat(lp, beat, lambda: heartbeat(r), [0, 2])
    clank = lp.zeros()
    for bar in range(1, lp.bars, 2):
        place(lp, clank, metal(r, note("E3"), 0.8, 3.0), lp.beat_s(bar, 3.5), 0.5, r.uniform(-0.6, 0.6))
    tension = mix((1.0, norm(reverb(lp, beat, 1.6, 900, 0.35))), (0.5, norm(reverb(lp, clank, 2.5, 2000, 0.6))))
    toms = lp.zeros()
    for bar in range(lp.bars):
        for step, g in [(0, 1.0), (1.5, 0.7), (3, 0.85), (3.5, 0.6)]:
            place(lp, toms, tom(r, note("E2") * r.choice([1.0, 0.75]), 0.6), lp.beat_s(bar, step), g, r.uniform(-0.4, 0.4))
    tk = lp.zeros()
    ticks(lp, tk, 4, 0.7)
    danger = mix((1.0, norm(reverb(lp, toms, 1.8, 1200, 0.45))), (0.35, norm(tk)),
                 (0.6, norm(strings(lp, [note("E2"), note("F2"), note("Bb2")], cutoff=900, tremolo_hz=8.0))))
    return {"bed": bed, "tension": tension, "danger": danger}


def act_2(lp):
    """Crew quarters (C#): a detuned music box over a low hum; strings when it gets bad."""
    r = lp.rng
    box = lp.zeros()
    tune = [note("C#5"), note("E5"), note("G#5"), note("D5"), note("C5"), note("G#4")]
    t0 = 0.0
    while t0 < lp.seconds - 0.5:
        place(lp, box, bell(r, cents(r.choice(tune), -35), 2.5, 3.5, 1.2), t0, 0.5, r.uniform(-0.5, 0.5))
        t0 += lp.beat * r.choice([1.5, 2, 3, 4])
    bed = mix((1.0, norm(drone(lp, note("C#1"), cutoff=200))), (0.4, norm(pad(lp, [note("C#3"), note("D3"), note("G#3")], 900))),
              (0.45, norm(reverb(lp, box, 3.0, 3000, 0.9))))
    beat = lp.zeros()
    every_beat(lp, beat, lambda: heartbeat(r), [0, 2])
    pulse = lp.zeros()
    every_beat(lp, pulse, lambda: kick(r, 48, 34, 0.5, 0.15), [1, 3], 0.4)
    tension = mix((1.0, norm(reverb(lp, beat, 1.5, 900, 0.3))), (0.5, norm(pulse)))
    toms = lp.zeros()
    every_beat(lp, toms, lambda: tom(r, note("C#2"), 0.5), [0, 0.75, 2, 2.5, 3.25], 0.8, 0.4)
    danger = mix((1.0, norm(strings(lp, [note("C#4"), note("D4"), note("G4"), note("G#4")], cutoff=2200, tremolo_hz=10.0, swell_cycles=2))),
                 (0.8, norm(reverb(lp, toms, 1.5, 1200, 0.4))))
    tk = lp.zeros()
    ticks(lp, tk, 4, 0.5, 0.2, 3500)
    danger = danger + 0.3 * norm(tk)
    return {"bed": bed, "tension": tension, "danger": danger}


def act_3(lp):
    """Survey labs (F): instrument hum and data blips; an arpeggio, then glitches."""
    r = lp.rng
    blips = lp.zeros()
    scatter(lp, blips, lambda: blip(r, r.choice([1200, 1600, 2100, 2800]) * r.uniform(0.98, 1.02)), 18, 0.35, 0.9)
    bed = mix((1.0, norm(drone(lp, note("F1"), cutoff=220))), (0.35, norm(hum(lp, note("F2")) + 0.5 * hum(lp, note("C3")))),
              (0.4, norm(pad(lp, [note("F3"), note("Ab3"), note("Db4")], 1200, 2))), (0.3, norm(reverb(lp, blips, 2.0, 4000, 0.9))))
    arp = lp.zeros()
    seq = [note("F1"), note("F1"), note("Ab1"), note("C2"), note("F1"), note("Db2"), note("C2"), note("Ab1")]
    for bar in range(lp.bars):
        for i, f in enumerate(seq):
            place(lp, arp, stab(r, [f, f * 2], 0.35, 700), lp.beat_s(bar, i * 0.5), 0.9 if i % 4 == 0 else 0.6)
    soft = lp.zeros()
    every_beat(lp, soft, lambda: kick(r, 60, 36, 0.5, 0.18), [0, 2], 0.6)
    tension = mix((1.0, norm(reverb(lp, arp, 1.2, 1500, 0.3))), (0.6, norm(soft)))
    glitch = lp.zeros()
    for i in range(lp.bars * 16):
        if r.uniform() < 0.55:
            n = r.choice([1, 1, 2, 3])
            for j in range(n):
                place(lp, glitch, tick(r, r.choice([3000, 5000, 7000])), i * lp.beat / 4 + j * 0.018, r.uniform(0.3, 1.0), r.uniform(-0.8, 0.8))
    subs = lp.zeros()
    every_beat(lp, subs, lambda: kick(r, 55, 28, 1.2, 0.5), [0], 1.0)
    danger = mix((0.5, norm(glitch)), (0.9, norm(subs)), (0.7, norm(strings(lp, [note("F3"), note("Gb3"), note("B3"), note("C4")], cutoff=2000, tremolo_hz=6.0))))
    return {"bed": bed, "tension": tension, "danger": danger}


def act_4(lp):
    """Cavern (B): rock rumble, breathing, a buried choir; slow drums, then pounding."""
    r = lp.rng
    bed = mix((1.0, norm(rumble(lp))), (0.6, norm(drone(lp, note("B0"), voices=2, cutoff=160))),
              (0.35, norm(breath(lp, 6.0))), (0.4, norm(reverb(lp, choir(lp, [note("B2"), note("D3"), note("F3")]), 3.5, 2000, 0.6))))
    drums = lp.zeros()
    every_beat(lp, drums, lambda: tom(r, 52, 1.0), [0, 2.5], 1.0, 0.2)
    tension = norm(reverb(lp, drums, 3.0, 900, 0.6))
    pound = lp.zeros()
    every_beat(lp, pound, lambda: tom(r, 70 * r.choice([1.0, 1.0, 0.75]), 0.6), [0, 0.5, 1, 1.5, 2, 2.5, 3, 3.5], 0.7, 0.3)
    scr = lp.zeros()
    scatter(lp, scr, lambda: scrape(r, r.uniform(1.0, 2.0)), 3, 0.6, 0.9)
    danger = mix((1.0, norm(reverb(lp, choir(lp, [note("B3"), note("C4"), note("F4")], VOWEL_AH, 2), 2.5, 2600, 0.5))),
                 (0.9, norm(reverb(lp, pound, 1.8, 1000, 0.4))), (0.3, norm(reverb(lp, scr, 2.0, 3000, 0.6))))
    return {"bed": bed, "tension": tension, "danger": danger}


BOSS_ROOTS = {1: "E", 2: "C#", 3: "F", 4: "B"}


def boss(lp, act):
    """A boss fight in its act's key: a driven drone and ostinato, drums, then stabs and screech."""
    r = lp.rng
    root = note(BOSS_ROOTS[act] + "1")
    drv = drone(lp, root, voices=4, detune=12, cutoff=420)
    drv = np.tanh(norm(drv) * 1.8)
    ost = lp.zeros()
    for bar in range(lp.bars):
        for i in range(8):
            accent = 1.0 if i in (0, 3, 6) else 0.5
            place(lp, ost, stab(r, [root * 2], 0.3, 600), lp.beat_s(bar, i * 0.5), accent)
    colour = lp.zeros()
    if act == 1:
        scatter(lp, colour, lambda: metal(r, root * r.choice([2, 3, 4]), 2.0, 1.0), 6, 0.6)
    elif act == 2:
        scatter(lp, colour, lambda: bell(r, cents(root * r.choice([16, 24, 19]), -35), 2.0, 3.5, 1.2), 8, 0.6)
    elif act == 3:
        scatter(lp, colour, lambda: blip(r, r.choice([1500, 2200, 3100])), 24, 0.5, 0.9)
    else:
        colour += choir(lp, [root * 4, root * 4 * 2 ** (6 / 12)], VOWEL_AH) * 0.05
    bed = mix((1.0, norm(drv)), (0.6, norm(reverb(lp, ost, 1.0, 1200, 0.25))), (0.3, norm(reverb(lp, colour, 2.5, 3000, 0.7))))
    kit = lp.zeros()
    every_beat(lp, kit, lambda: kick(r, 80, 42, 0.5, 0.16), [0, 1, 2, 3], 1.0)
    for bar in range(3, lp.bars, 4):
        for step in (2.0, 2.5, 3.0, 3.25, 3.5, 3.75):
            place(lp, kit, tom(r, root * 2 * r.choice([1.0, 1.5, 1.33]), 0.5), lp.beat_s(bar, step), 0.7, r.uniform(-0.5, 0.5))
    tk = lp.zeros()
    ticks(lp, tk, 2, 0.9, 0.3)
    tension = mix((1.0, norm(reverb(lp, kit, 1.2, 1200, 0.3))), (0.35, norm(tk)))
    stabs = lp.zeros()
    chord = [root * 4, root * 4 * 2 ** (1 / 12), root * 4 * 2 ** (7 / 12)]
    for bar in range(lp.bars):
        for step in (0.5, 1.75, 3.0):
            place(lp, stabs, stab(r, chord, 0.5, 1800), lp.beat_s(bar, step), 0.8 if step == 0.5 else 0.6, r.uniform(-0.3, 0.3))
    tk2 = lp.zeros()
    ticks(lp, tk2, 4, 0.8, 0.25, 6000)
    danger = mix((1.0, norm(reverb(lp, stabs, 1.5, 2200, 0.35))), (0.55, norm(strings(lp, [root * 16, root * 16 * 2 ** (1 / 12)], cutoff=4000, tremolo_hz=12.0, swell_cycles=2))),
                 (0.35, norm(tk2)))
    return {"bed": bed, "tension": tension, "danger": danger}


def title(lp):
    """Title (D): a cold cluster swelling once per loop, two distant bells, a sub boom."""
    r = lp.rng
    hits = lp.zeros()
    place(lp, hits, bell(r, note("D5"), 6.0, 1.41, 2.5), lp.beat_s(0, 0), 0.6, -0.4)
    place(lp, hits, bell(r, note("G#4"), 6.0, 1.41, 2.5), lp.beat_s(4, 0), 0.5, 0.4)
    place(lp, hits, kick(r, 45, 24, 3.0, 1.2), lp.beat_s(0, 0), 1.0)
    place(lp, hits, kick(r, 45, 24, 3.0, 1.2), lp.beat_s(4, 0), 0.7)
    bed = mix((1.0, norm(drone(lp, note("D1"), cutoff=200))), (0.55, norm(pad(lp, [note("D3"), note("F3"), note("G#3"), note("C4")], 1100))),
              (0.6, norm(reverb(lp, hits, 5.0, 2500, 1.2))))
    return {"bed": reverb(lp, bed, 2.5, 2000, 0.25)}


def hub(lp):
    """Hub (A minor): the lab at rest. A soft hum, a slow pad, glass notes now and then."""
    r = lp.rng
    glass = lp.zeros()
    scale = [note("A4"), note("C5"), note("E5"), note("D5"), note("G4"), note("A5")]
    t0 = r.uniform(0.5, 1.5)
    while t0 < lp.seconds - 0.5:
        place(lp, glass, bell(r, r.choice(scale), 4.0, 2.0, 1.2), t0, 0.5, r.uniform(-0.6, 0.6))
        t0 += r.uniform(2.0, 4.5)
    bed = mix((0.5, norm(hum(lp, note("A1")))), (1.0, norm(pad(lp, [note("A2"), note("E3"), note("C4")], 1000, 1, 0.5))),
              (0.55, norm(reverb(lp, glass, 4.0, 3500, 1.0))))
    return {"bed": bed}


def loadout(lp):
    """Between acts (G minor): a breather. Pad, hum, one bell."""
    r = lp.rng
    hit = lp.zeros()
    place(lp, hit, bell(r, note("D5"), 6.0, 2.0, 1.0), lp.beat_s(0, 0), 0.6)
    bed = mix((0.5, norm(hum(lp, note("G1")))), (1.0, norm(pad(lp, [note("G2"), note("D3"), note("Bb3")], 900, 1, 0.4))),
              (0.45, norm(reverb(lp, hit, 5.0, 3000, 1.0))))
    return {"bed": bed}


def ending(lp):
    """The ending (Eb minor and Cb): two chords, half the loop each, bells and a far choir."""
    r = lp.rng
    half = lp.n // 2
    fade = np.clip(np.minimum(np.arange(lp.n), lp.n - np.arange(lp.n)) / (lp.n * 0.06), 0, 1)
    first = pad(lp, [note("Eb3"), note("Gb3"), note("Bb3")], 1300, 1, 0.3)
    second = pad(lp, [note("B2"), note("Eb3"), note("Gb3")], 1300, 1, 0.3)
    w = np.zeros(lp.n)
    w[:half] = 1.0
    w = fft_mask(w[np.newaxis, :].repeat(2, 0), band_mask(lp.freqs, hi=0.6))[0]  # a soft, circular switch
    w = np.clip(w, 0, 1)
    chords = first * w + second * (1 - w)
    bells = lp.zeros()
    for bar, f in [(0, note("Bb4")), (2, note("Gb4")), (4, note("Eb5")), (6, note("B4"))]:
        place(lp, bells, bell(r, f, 5.0, 2.0, 1.4), lp.beat_s(bar, 0), 0.5, r.uniform(-0.5, 0.5))
    del fade
    bed = mix((1.0, norm(chords)), (0.4, norm(drone(lp, note("Eb1"), voices=2, cutoff=180))),
              (0.5, norm(reverb(lp, bells, 4.5, 3000, 1.0))), (0.3, norm(reverb(lp, choir(lp, [note("Eb4"), note("Bb4")]), 4.0, 2500, 0.8))))
    return {"bed": bed}


def run_over(lp):
    """Run over (A minor): a low drone and four slow falling notes, one a bar and a half."""
    r = lp.rng
    notes = lp.zeros()
    for i, f in enumerate([note("A3"), note("G3"), note("F3"), note("E3")]):
        place(lp, notes, soft_note(r, f, 5.0), lp.beat_s(0, i * 6), 0.8, (-0.3, 0.2, -0.1, 0.3)[i])
    place(lp, notes, heartbeat(r, 0.3), lp.beat_s(0, 0.0), 0.4)
    bed = mix((1.0, norm(drone(lp, note("A1"), voices=2, cutoff=170, breathe=0.3))), (0.8, norm(reverb(lp, notes, 4.0, 2000, 1.0))))
    return {"bed": bed}


# (bpm, bars, builder) per cue. Seeds come from the cue's name.
CUES = {
    "title": (72, 8, title),
    "hub": (60, 8, hub),
    "act_1": (80, 8, act_1),
    "act_2": (76, 8, act_2),
    "act_3": (84, 8, act_3),
    "act_4": (66, 6, act_4),
    "boss_1": (110, 8, lambda lp: boss(lp, 1)),
    "boss_2": (104, 8, lambda lp: boss(lp, 2)),
    "boss_3": (116, 8, lambda lp: boss(lp, 3)),
    "boss_4": (96, 8, lambda lp: boss(lp, 4)),
    "loadout": (64, 6, loadout),
    "ending": (56, 8, ending),
    "run_over": (60, 6, run_over),
}


def seed_for(name):
    return int.from_bytes(hashlib.sha256(("music:" + name).encode()).digest()[:8], "little")


def master(lp, x, role):
    x = band(lp, x, lo=LOW_CUT_HZ, order=2)
    notch = 1.0 - (1.0 - PING_CUT) * np.exp(-0.5 * ((lp.freqs - PING_HZ) / PING_WIDTH_HZ) ** 2)
    x = fft_mask(x, notch)
    x = x / (np.sqrt(np.mean(x ** 2)) + 1e-12) * 10 ** (TARGET_RMS_DB[role] / 20)
    # Soft limit only the peaks.
    over = np.abs(x) > PEAK * 0.7
    if np.any(over):
        knee = PEAK * 0.7
        x = np.where(over, np.sign(x) * (knee + (PEAK - knee) * np.tanh((np.abs(x) - knee) / (PEAK - knee))), x)
    return x


def write_ogg(path, x):
    """Encodes at the lowest quality whose decoded loop has no click at the wrap. Returns it."""
    with tempfile.TemporaryDirectory() as tmp:
        wav = os.path.join(tmp, "stem.wav")
        wavfile.write(wav, RATE, (np.clip(x.T, -1, 1) * 32767).astype(np.int16))
        best = None
        for quality in VORBIS_QUALITIES:
            subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", wav, "-c:a", "libvorbis", "-q:a", quality,
                            "-map_metadata", "-1", "-fflags", "+bitexact", "-flags:a", "+bitexact", path], check=True)
            ratio = seam_ratio(decode(path))
            if best is None or ratio < best[1]:
                best = (quality, ratio)
            if ratio <= SEAM_LIMIT:
                return quality, ratio
        # None passed: keep the quietest seam.
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", wav, "-c:a", "libvorbis", "-q:a", best[0],
                        "-map_metadata", "-1", "-fflags", "+bitexact", "-flags:a", "+bitexact", path], check=True)
        return best


def seam_ratio(x):
    """The jump from the last sample to the first, over the mean step right around the wrap."""
    around = np.concatenate([x[:, -SEAM_WINDOW:], x[:, :SEAM_WINDOW]], axis=1)
    steps = np.abs(np.diff(around, axis=1)).mean()
    return float(np.abs(x[:, 0] - x[:, -1]).max() / (steps + 1e-12))


def build(name):
    bpm, bars, fn = CUES[name]
    lp = Loop(bpm, bars, seed_for(name))
    stems = fn(lp)
    for stem, x in stems.items():
        path = os.path.join(OUT_DIR, "%s_%s.ogg" % (name, stem))
        quality, ratio = write_ogg(path, master(lp, x, stem))
        print("wrote %s (%.2f s, q%s, seam %.2f, %d KB)" % (path, lp.seconds, quality, ratio, os.path.getsize(path) // 1024))


# --- Check: decode what was written and measure it ------------------------------------------------

def decode(path):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-f", "f32le", "-ac", "2", "-ar", str(RATE), "-"],
                         check=True, capture_output=True).stdout
    return np.frombuffer(raw, dtype=np.float32).reshape(-1, 2).T


def loudness(path):
    out = subprocess.run(["ffmpeg", "-v", "info", "-nostats", "-i", path, "-af", "ebur128", "-f", "null", "-"],
                         capture_output=True, text=True).stderr
    for line in reversed(out.splitlines()):
        line = line.strip()
        if line.startswith("I:"):
            return float(line.split()[1])
    return float("nan")


def check():
    failures = 0
    report = {}
    for name, (bpm, bars, _fn) in CUES.items():
        expected = int(round(bars * 4 * 60.0 / bpm * RATE))
        for path in sorted(p for p in os.listdir(OUT_DIR) if p.startswith(name + "_") and p.endswith(".ogg")):
            full = os.path.join(OUT_DIR, path)
            x = decode(full)
            ratio = seam_ratio(x)
            lufs = loudness(full)
            ok = x.shape[1] == expected and ratio <= SEAM_LIMIT
            failures += 0 if ok else 1
            report[path] = {"samples": int(x.shape[1]), "expected": expected, "seam_ratio": round(float(ratio), 2),
                            "lufs": round(lufs, 1), "kb": os.path.getsize(full) // 1024}
            print("%s %-22s %8d/%8d samples  seam %.2fx local step  %6.1f LUFS  %4d KB" % (
                "ok  " if ok else "FAIL", path, x.shape[1], expected, ratio, lufs, os.path.getsize(full) // 1024))
    print(json.dumps({"failures": failures}))
    return failures


if __name__ == "__main__":
    if "--check" in sys.argv:
        sys.exit(check())
    names = [a for a in sys.argv[1:] if not a.startswith("-")] or list(CUES)
    os.makedirs(OUT_DIR, exist_ok=True)
    for cue in names:
        build(cue)
