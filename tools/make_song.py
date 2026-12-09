#!/usr/bin/env python3
"""Renders "Open Tuning", the track Plectrum plays on first login.

Nu-disco at 120 BPM, written for this desktop and synthesised from nothing:
    python3 tools/make_song.py out.wav
"""
import os
import sys
import wave

import numpy as np

sys.path.insert(0, os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "band"))
from synth import SR, _band, hz  # noqa: E402

TAU = np.float32(2 * np.pi)
_rng = np.random.default_rng(6)


def string(midi, dur=1.6, tau=0.9, bright=0.6, pos=0.14, drive=1.5, node=0, bend=0.0, bend_time=0.2, pick=0.35):
    """Render one plucked note as a stereo float32 array.

    tau    ring time of the fundamental     node  touch a harmonic node (2, 3, 4...) for a bell tone
    bright 0 = thumb, 1 = hard pick         bend  slide this many semitones over bend_time
    """
    n = int(dur * SR)
    t = np.arange(n, dtype=np.float32) / SR
    f0 = hz(midi)
    # plucking hard stretches the string, so notes start a hair sharp
    glide = 1 + 0.0045 * bright * np.exp(-t / 0.025)
    if bend:
        glide = glide * 2 ** (bend / 12 * np.clip(t / bend_time, 0, 1) ** 1.5)
    turns = np.cumsum(glide, dtype=np.float64) * (f0 / SR)
    out = np.zeros((n, 2), dtype=np.float32)
    top = int(min(30, 8500 // f0)) or 1
    for k in range(1, top + 1):
        if node and k % node:
            continue
        amp = np.sin(k * np.pi * pos) / k ** (1.25 - 0.45 * bright)
        amp /= 1 + (k * f0 / (2600 + 3800 * bright)) ** 2
        if abs(amp) < 1e-3:
            continue
        rate = (1 + 0.010 * k * k + (k * f0 / 3000) ** 1.5 * 0.5) / tau
        m = min(n, int(SR * np.log(abs(amp) / 2e-4) / rate))        # until it is inaudible
        env = np.float32(amp) * np.exp(-t[:m] * np.float32(rate))
        stretch = k * np.sqrt(1 + 0.00011 * k * k)
        for ch, detune in ((0, 0.9993), (1, 1.0007)):
            x = turns[:m] * (stretch * detune)
            out[:m, ch] += env * np.sin((x - np.floor(x)).astype(np.float32) * TAU)
    if pick:
        m = int(0.012 * SR)
        click = _band(_rng.uniform(-1, 1, m), 1400, 5200 + 3500 * bright) * np.exp(-np.arange(m) / SR / 0.0025)
        out[:m] += (click * pick * (0.4 + bright)).astype(np.float32)[:, None]
    out = np.tanh(out * drive) / np.float32(np.tanh(drive))
    m = int(n * 0.4)
    out[-m:] *= np.cos(np.linspace(0, np.pi / 2, m, dtype=np.float32))[:, None] ** 2
    return out

BPM = 120
STEP = int(SR * 60 / BPM / 4)           # one sixteenth
BAR = STEP * 16
rng = np.random.default_rng(1973)

SECTIONS = [("intro", 8), ("groove", 8), ("hook", 8), ("break", 8), ("drop", 16), ("outro", 4)]
BARS = sum(n for _, n in SECTIONS)
TAIL = 3 * SR
LEN = BARS * BAR + TAIL

# bass root, pad voicing, guitar triad
CHORDS = {
    "F": (29, (57, 60, 64, 67), (69, 72, 76)),
    "G": (31, (59, 62, 64, 67), (67, 71, 74)),
    "Em": (28, (55, 59, 62, 67), (67, 71, 76)),
    "E7": (28, (56, 59, 62, 64), (68, 71, 74)),
    "Am": (33, (55, 60, 64, 71), (69, 72, 76)),
}
LOOP = ["F", "G", "Em", "Am", "F", "G", "E7", "Am"]

# (step, length, midi) per bar; a 3-3-2 push against the straight kick
HOOK = [
    [(0, 3, 76), (3, 3, 72), (6, 2, 69), (8, 2, 72), (10, 2, 76), (12, 4, 79)],
    [(0, 2, 76), (2, 5, 74), (8, 2, 71), (10, 2, 74), (12, 4, 79)],
    [(0, 3, 79), (3, 3, 76), (6, 2, 74), (8, 2, 76), (10, 2, 71), (12, 4, 74)],
    [(0, 6, 72), (8, 2, 69), (10, 2, 72), (12, 2, 74), (14, 2, 76)],
    [(0, 3, 76), (3, 3, 72), (6, 2, 69), (8, 2, 72), (10, 2, 76), (12, 4, 81)],
    [(0, 3, 79), (3, 3, 76), (6, 2, 74), (8, 4, 71), (12, 2, 74), (14, 2, 76)],
    [(0, 3, 80), (3, 3, 76), (6, 2, 74), (8, 3, 71), (11, 3, 74), (14, 2, 68)],
    [(0, 8, 69), (10, 2, 64), (12, 2, 67), (14, 2, 69)],
]


def empty():
    return np.zeros((LEN, 2), dtype=np.float32)


def put(dst, x, at, gain=1.0, pan=0.0):
    if x.ndim == 1:
        x = np.repeat(x[:, None], 2, axis=1)
    end = min(LEN, at + len(x))
    if at >= end:
        return
    dst[at:end, 0] += x[:end - at, 0] * gain * min(1, 1 - pan)
    dst[at:end, 1] += x[:end - at, 1] * gain * min(1, 1 + pan)


def eq(x, lo=0.0, hi=1e9, order=4):
    """Smooth zero-phase high/low cut on (n, 2) or (n,)."""
    n = 1 << (len(x) - 1).bit_length()
    f = np.fft.rfftfreq(n, 1 / SR)
    g = np.ones_like(f)
    if lo:
        g /= 1 + (lo / np.maximum(f, 0.1)) ** order
    g /= 1 + (f / hi) ** order
    s = np.fft.rfft(x, n, axis=0)
    return np.fft.irfft(s * (g[:, None] if x.ndim == 2 else g), n, axis=0)[:len(x)].astype(np.float32)


def env(n, tau):
    return np.exp(-np.arange(n) / SR / tau)


# ---------------------------------------------------------------- instruments
def kick():
    n = int(0.34 * SR)
    t = np.arange(n) / SR
    f = 47 + 120 * np.exp(-t / 0.022) + 260 * np.exp(-t / 0.004)
    x = np.sin(2 * np.pi * np.cumsum(f) / SR) * env(n, 0.12)
    x[-400:] *= np.linspace(1, 0, 400)
    return np.tanh(x * 1.8) * 0.9


def clap():
    n = int(0.3 * SR)
    x = np.zeros(n)
    for at, tau, g in ((0, 0.004, .8), (0.011, 0.004, .8), (0.021, 0.005, .9), (0.031, 0.075, 1)):
        i = int(at * SR)
        x[i:] += rng.uniform(-1, 1, n - i) * env(n - i, tau) * g
    return eq(x, 750, 7200, 4) * 0.9


def hat(tau, n):
    x = rng.uniform(-1, 1, n) * env(n, tau)
    x[-200:] *= np.linspace(1, 0, 200)
    return eq(x, 7200, 15000, 6)


_bass = {}


def bass(midi, steps):
    if (midi, steps) not in _bass:
        n = int(steps * STEP * 0.92)
        t = np.arange(n) / SR
        f = hz(midi)
        x = 0.9 * np.sin(2 * np.pi * f * t)
        for k in range(1, 14):                                  # a saw whose filter closes as it rings
            x += np.sin(2 * np.pi * f * k * t) / k * np.exp(-t * (k * 2.6)) * 0.75
        x *= np.minimum(t / 0.003, 1) * np.exp(-t / 0.34) * np.clip((n - np.arange(n)) / 500, 0, 1)
        _bass[(midi, steps)] = np.tanh(x * 1.3) * 0.7
    return _bass[(midi, steps)]


_pluck = {}


def pluck(midi, **kw):
    key = (midi, tuple(sorted(kw.items())))
    if key not in _pluck:
        _pluck[key] = string(midi, **kw)
    return _pluck[key]


def pad(notes, n):
    t = np.arange(n) / SR
    out = np.zeros((n, 2))
    for m in notes:
        f = hz(m)
        for v in range(5):
            det = 1 + (v - 2) * 0.0035
            ph, ch = rng.uniform(0, 1), v % 2
            saw = 2 * ((t * f * det + ph) % 1) - 1
            out[:, ch] += saw * 0.5
            out[:, 1 - ch] += saw * 0.28
    a = np.minimum(t / 0.06, 1) * np.clip((n - np.arange(n)) / (0.08 * SR), 0, 1)
    return eq(out * a[:, None], 220, 2600, 2) * 0.12


def lead(midi, steps, octave=False):
    dur = steps * STEP / SR
    x = pluck(midi, dur=dur + 0.35, tau=0.55, bright=0.75, pos=0.21, drive=2.0).copy()
    n = len(x)
    t = np.arange(n) / SR
    vib = np.cumsum(hz(midi) * (1 + 0.004 * np.sin(2 * np.pi * 5.4 * t) * np.clip((t - 0.15) / 0.2, 0, 1))) / SR
    body = (np.sin(2 * np.pi * vib) + 0.33 * np.sin(6 * np.pi * vib) + 0.12 * np.sin(10 * np.pi * vib))
    body *= np.minimum(t / 0.006, 1) * np.exp(-t / 0.5) * np.clip((dur + 0.03 - t) / 0.03, 0, 1)
    x += (body * 0.42)[:, None].astype(np.float32)
    if octave:
        x += pluck(midi + 12, dur=dur + 0.35, tau=0.3, bright=0.9, pos=0.3) * 0.35
    return x


# ---------------------------------------------------------------- arrangement
def main(path):
    drums, low, guitar, pads, leads, arps, fx = (empty() for _ in range(7))
    K, C, OH = kick(), clap(), hat(0.11, int(0.2 * SR))
    CH = [hat(tau, int(0.07 * SR)) for tau in (0.012, 0.02, 0.015)]
    duck = np.ones(LEN, dtype=np.float32)
    beat = STEP * 4
    dip = 1 - 0.72 * np.exp(-np.arange(beat) / SR / 0.085)

    bar = 0
    for name, count in SECTIONS:
        for b in range(count):
            at = bar * BAR
            root, voicing, triad = CHORDS[LOOP[b % 8]]
            nxt = CHORDS[LOOP[(b + 1) % 8]][0]
            last = b == count - 1
            full = name in ("groove", "hook", "drop")
            building = name in ("intro", "break") and b >= count - 2

            # drums
            if full or (name == "intro" and b >= 4) or name == "outro":
                for q in range(4):
                    if not (last and full and q == 3):              # breathe before every new section
                        put(drums, K, at + q * beat, 0.95)
                        duck[at + q * beat:at + (q + 1) * beat] = dip
            if full:
                put(drums, C, at + beat, 0.46), put(drums, C, at + 3 * beat, 0.46)
                for q in range(4):
                    put(drums, OH, at + q * beat + 2 * STEP, 0.30 if name == "drop" else 0.22, 0.15)
            if full or (name == "intro" and b >= 2):
                for s in range(16):
                    g = (0.16, 0.07, 0.0, 0.10)[s % 4] * rng.uniform(0.85, 1.1)
                    put(drums, CH[s % 3], at + s * STEP, g, -0.2 if s % 2 else 0.2)
            if building and name == "break":
                for s in range(0, 16, 4 if b == count - 2 else 2):
                    put(drums, C, at + s * STEP, 0.16 + 0.012 * s + (0.1 if last else 0))

            # bass: octave bounce with a walk into the next chord
            if full:
                for s in range(0, 16, 2):
                    note = root + (12 if s % 4 else 0)
                    if s == 14:
                        note = nxt + (12 if nxt < root else 0) - (2 if nxt != 28 else 1) + 0
                    put(low, bass(note, 2), at + s * STEP, 0.62 if s % 4 else 0.74)
                if name == "drop" and b % 2:
                    put(low, bass(root + 12, 1), at + 11 * STEP, 0.5)

            # scratchy rhythm guitar, double tracked
            if name != "break":
                for s in range(16):
                    hit = s in (3, 6, 10, 13) or (b % 2 and s == 15)
                    if not hit and s % 2 == 0 and s % 4 == 0:
                        continue
                    for side in (-1, 1):
                        slop = int(rng.uniform(0, 0.005) * SR)
                        for j, m in enumerate(triad):
                            kw = dict(dur=0.22, tau=0.09, bright=0.85, pos=0.12) if hit else \
                                dict(dur=0.06, tau=0.012, bright=0.6, pos=0.1)
                            put(guitar, pluck(m, **kw), at + s * STEP + slop + j * 110,
                                (0.34 if hit else 0.15) * rng.uniform(0.85, 1.1), side * 0.65)

            # strings section
            if name in ("groove", "hook", "break", "drop"):
                put(pads, pad(voicing, BAR), at, 2.0 if name == "break" else 1.7)

            # the tune
            if name in ("hook", "drop") or (name == "break" and b >= 4):
                for s, ln, m in HOOK[b % 8]:
                    soft = name == "break"
                    put(leads, lead(m - (12 if soft else 0), ln, name == "drop"), at + s * STEP, 0.17 if soft else 0.17)
            if name in ("drop", "break"):
                tones = sorted(set(voicing) | {v + 12 for v in voicing})
                for s in range(16):
                    m = tones[(0, 2, 4, 6, 7, 5, 3, 1)[s % 8] % len(tones)] + 12
                    put(arps, pluck(m, dur=0.3, tau=0.12, bright=0.7, pos=0.3), at + s * STEP,
                        0.15 if s % 4 else 0.2, 0.5 if s % 2 else -0.5)
            bar += 1
        # riser into what's next, splash on arrival
        if name in ("intro", "break"):
            n = 2 * BAR
            t = np.linspace(0, 1, n)
            sweep = eq(rng.uniform(-1, 1, (n, 2)), 900, 9000, 2) * (t ** 2.5)[:, None]
            put(fx, sweep, bar * BAR - n, 0.22)
        if name != "outro":
            n = int(1.8 * SR)
            put(fx, eq(rng.uniform(-1, 1, (n, 2)), 3800, 14000, 4) * env(n, 0.42)[:, None], bar * BAR, 0.2)
    for j, m in enumerate((33, 45, 57, 60, 64, 71, 76)):            # last chord rings out
        put(leads, string(m, 3.2, 1.8, 0.5), BARS * BAR + j * 900, 0.2, (j - 3) / 6)

    # ------------------------------------------------------------ mix
    intro = 8 * BAR                                                 # the guitar opens up over the intro
    dark = eq(guitar[:intro + SR], 180, 900, 2)
    k = np.clip(np.arange(intro + SR) / intro, 0, 1)[:, None] ** 2
    guitar[:intro + SR] = guitar[:intro + SR] * k + dark * (1 - k) * 1.5
    guitar = eq(guitar, 320, 6500, 2)
    for src, steps, gain in ((leads, 6, 0.32), (leads, 3, 0.16), (arps, 3, 0.4)):     # ping-pong echo
        d = steps * STEP
        src[d:] += eq(src[:-d, ::-1], 400, 4500, 2) * gain
    d = duck[:, None]
    dry = drums + low * (0.25 + 0.75 * d) + guitar * (0.5 + 0.5 * d) + pads * d + leads * (0.7 + 0.3 * d) + arps * d + fx
    send = guitar * 0.25 + pads * 0.35 * d + leads * 0.55 + arps * 0.6 + fx * 0.3 + eq(drums, 900) * 0.12
    n = int(1.9 * SR)
    ir = eq(rng.normal(0, 1, (n, 2)) * env(n, 0.42)[:, None], 260, 6000, 2)
    ir /= np.sqrt((ir ** 2).sum(axis=0))
    size = 1 << (LEN + n).bit_length()
    wet = np.fft.irfft(np.fft.rfft(send, size, axis=0) * np.fft.rfft(ir, size, axis=0), size, axis=0)[:LEN]
    out = eq(dry + wet.astype(np.float32) * 0.42, 27, 17500, 4)
    out = np.tanh(out / np.percentile(np.abs(out), 99.8) * 0.85)
    out = out / np.max(np.abs(out)) * 0.89
    out[-SR:] *= np.linspace(1, 0, SR, dtype=np.float32)[:, None]
    with wave.open(path, "wb") as w:
        w.setnchannels(2), w.setsampwidth(2), w.setframerate(SR)
        w.writeframes((out * 32767).astype("<i2").tobytes())
    for label, t in (("drums", drums), ("bass", low), ("guitar", guitar), ("pads", pads), ("lead", leads), ("arp", arps)):
        seg = t[26 * BAR * 0 + 32 * BAR:40 * BAR]
        print(f"  {label:7s} {20 * np.log10(np.sqrt((seg ** 2).mean()) + 1e-9):6.1f} dB in the drop")
    print(f"{path}: {LEN / SR:.1f} s")


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "open-tuning.wav")
