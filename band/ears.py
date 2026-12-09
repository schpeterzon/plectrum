"""Listens to what your speakers are playing and works out how to move.

For every 1/60 s block of audio: the energy of 48 bands (8 vibration modes for each
of the 6 strings), an onset "punch", a beat clock, and (slowly) the musical key.
Audio is analysed in memory and thrown away; nothing is recorded.
"""
import math
import threading
import time

import numpy as np

import pulse

SR = 48000
HOP = 800                   # 60 blocks per second
FPS = SR / HOP
FFT = 4096
NAP = 10                    # seconds of silence before letting the sound card sleep
LONG = 16384                # long window for pitch
LAG = 0.023                 # the analysis window hears a beat this late (measured)
STRINGS, MODES = 6, 8
NOTE_NAMES = ["C", "C#", "D", "Eb", "E", "F", "F#", "G", "Ab", "A", "Bb", "B"]
# Krumhansl-Kessler key profiles
_MAJ = np.array([6.35, 2.23, 3.48, 2.33, 4.38, 4.09, 2.52, 5.19, 2.39, 3.66, 2.29, 2.88])
_MIN = np.array([6.33, 2.68, 3.52, 5.38, 2.60, 3.53, 2.54, 4.75, 3.98, 2.69, 3.34, 3.17])


def _band_matrix():
    """48 log-spaced triangular bands, 32 Hz .. 14 kHz."""
    n = STRINGS * MODES
    edges = 32 * (14000 / 32) ** (np.arange(-1, n + 1) / (n - 1))
    f = np.fft.rfftfreq(FFT, 1 / SR)
    m = np.zeros((n, len(f)), dtype=np.float32)
    for i in range(n):
        lo, mid, hi = edges[i], edges[i + 1], edges[i + 2] if i + 2 < len(edges) else edges[i + 1] * 1.13
        w = np.minimum((f - lo) / (mid - lo), (hi - f) / (hi - mid)).clip(0)
        if w.sum() < 1:                         # narrower than one FFT bin: interpolate
            w = np.maximum(0, 1 - np.abs(f - mid) / f[1])
        m[i] = w / w.sum()
    return m


COAST = 0.97                # 2.5 times a second: a steady beat is remembered for about 10 s


class BeatClock:
    """Tempo from a comb-filtered autocorrelation of the onset curve, phase from folding it."""

    SPAN = int(FPS * 8)

    def __init__(self):
        self.reset()

    def reset(self):
        self.env = np.zeros(self.SPAN, dtype=np.float32)
        self.frames = 0
        self.period = 0.0       # frames per beat, 0 = unknown
        self.anchor = 0.0       # frame number of a recent beat
        self.conf = 0.0
        self.doubts = 0         # how many times in a row another tempo fitted better
        self.slips = 0          # the same for being on another part of the beat

    def push(self, onset):
        self.env[:-1] = self.env[1:]
        self.env[-1] = onset
        self.frames += 1
        if self.frames >= FPS * 3 and self.frames % 24 == 0:
            self._track()

    def _track(self):
        have = min(self.frames, self.SPAN)
        x = self.env[-have:] - self.env[-have:].mean()
        power = float(np.dot(x, x))
        if power < 1e-6:
            self.conf *= COAST
            return
        nfft = 1 << (2 * have - 1).bit_length()
        spec = np.fft.rfft(x, nfft)
        ac = np.fft.irfft(spec * spec.conj(), nfft)[:have] / power
        ac *= have / np.maximum(have - np.arange(have), have * 0.25)     # undo the shrinking overlap
        periods = np.arange(FPS * 60 / 190, FPS * 60 / 68, 0.05)
        score = np.zeros_like(periods)
        lags = np.arange(have)
        # eighth notes (0.5) tell a real beat from a 4:3 look-alike. Weights tuned on 40 recordings, checked on 40 others.
        for mult, w in ((0.5, 0.45), (1, 1.0), (2, 0.7), (3, 0.5), (4, 0.5)):
            score += w * np.interp(periods * mult, lags, ac, right=0)
        bpm = FPS * 60 / periods
        score *= np.exp(-0.5 * (np.log2(bpm / 128) / 0.75) ** 2)         # people like ~128
        if self.period:                                                  # and tempos rarely jump
            score *= 1 + 0.25 * np.exp(-0.5 * ((periods - self.period) / 0.4) ** 2)
        best = int(np.argmax(score))
        period = float(periods[best])
        sure = min(1.0, max(0.0, float(score[best]) / 2.0))
        if self.frames > self.SPAN and abs(period - self.period) >= 1.0:
            # keep counting through breaks and fills; only a tempo that lasts is a new one
            self.doubts += 1
            if self.doubts < 6 or sure < 0.2:
                self.conf *= COAST
                return
        self.doubts = 0
        self.conf = self.conf + (sure - self.conf) * 0.4 if sure > self.conf else max(sure, self.conf * COAST)
        # phase: which offset lines up with the most onsets?
        steps = np.arange(0, period, 0.25)
        beats = np.arange(int(have / period) - 1)
        pos = (have - 1) - steps[:, None] - beats[None, :] * period
        fold = (np.interp(pos, lags, np.maximum(x, 0)) * 0.93 ** beats[None, :]).sum(axis=1)
        anchor = self.frames - 1 - float(steps[int(np.argmax(fold))])
        if self.period and abs(period - self.period) < 1.0:
            self.period += (period - self.period) * 0.3
            err = (anchor - self.anchor) / self.period
            err -= round(err)
            # small errors are nudged away; big ones that last mean we were on the wrong beat
            self.slips = 0 if abs(err) < 0.2 else self.slips + 1
            if not self.slips:
                self.anchor += err * self.period * 0.4
            elif self.slips >= 4 or self.frames < self.SPAN:
                self.anchor, self.slips = anchor, 0
        else:
            self.period, self.anchor, self.slips = period, anchor, 0

    def phase(self, ahead=0.0):
        """Position inside the current beat, 0..1, optionally `ahead` seconds in the future."""
        if not self.period or self.conf < 0.18:
            return None
        return ((self.frames - 1 + (ahead + LAG) * FPS - self.anchor) / self.period) % 1.0

    @property
    def bpm(self):
        return FPS * 60 / self.period if self.period and self.conf >= 0.18 else 0


class KeyFinder:
    def __init__(self):
        self.win = np.hanning(LONG).astype(np.float32)
        f = np.fft.rfftfreq(LONG, 1 / SR)
        self.lo, self.hi = np.searchsorted(f, (100, 2100))
        midi = 69 + 12 * np.log2(f[self.lo:self.hi] / 440)
        self.pc = np.round(midi).astype(int) % 12
        self.tune = np.exp(-0.5 * ((midi - np.round(midi)) / 0.22) ** 2)
        self.profiles = np.array([np.roll(p, t) for p in (_MAJ, _MIN) for t in range(12)])
        self.profiles = self.profiles - self.profiles.mean(axis=1, keepdims=True)
        self.profiles /= np.linalg.norm(self.profiles, axis=1, keepdims=True)
        self.reset()

    def reset(self):
        self.chroma = np.zeros(12)
        self.key = None
        self.heard = 0
        self.rival = (None, 0)

    def push(self, samples):
        mag = np.abs(np.fft.rfft(samples * self.win))[self.lo - 1:self.hi + 1]
        mid = mag[1:-1]
        peaks = (mid > mag[:-2]) & (mid >= mag[2:]) & (mid > mid.max() * 0.04)   # tones, not drums
        frame = np.bincount(self.pc, weights=np.sqrt(mid) * peaks * self.tune, minlength=12)
        total = frame.sum()
        if total <= 0:
            return None
        self.chroma = self.chroma * 0.98 + frame / total
        self.heard += 1
        if self.heard < 16:
            return None
        c = self.chroma - self.chroma.mean()
        score = self.profiles @ (c / (np.linalg.norm(c) or 1))
        best = int(np.argmax(score))
        if self.key is None:
            self.key = best
            return self.name()
        if best != self.key and score[best] > score[self.key] + 0.05:
            self.rival = (best, self.rival[1] + 1 if self.rival[0] == best else 1)
            if self.rival[1] >= 12:                                              # ~3 s of being sure
                self.key, self.rival = best, (None, 0)
                return self.name()
        else:
            self.rival = (None, 0)
        return None

    def name(self):
        return None if self.key is None else (self.key % 12, "major" if self.key < 12 else "minor")


class Analyser:
    """Pure signal processing: feed() blocks of HOP mono samples, get a frame dict or None for silence."""

    def __init__(self):
        self.bands = _band_matrix()
        self.win = np.hanning(FFT).astype(np.float32)
        self.ring = np.zeros(LONG, dtype=np.float32)
        self.clock, self.keys = BeatClock(), KeyFinder()
        self.ref = np.full(STRINGS, 1e-4)
        self.level = np.zeros(STRINGS * MODES)
        self.prev = np.zeros(STRINGS * MODES)
        self.flux_ref = 1e-3
        self.punch = 0.0
        self.energy = 0.0
        self.quiet = 999
        self.n = 0

    def track_changed(self):
        self.keys.reset()
        self.clock.reset()

    def feed(self, block, hear_key=True):
        self.ring[:-HOP] = self.ring[HOP:]
        self.ring[-HOP:] = block
        self.n += 1
        self.quiet = 0 if float(np.max(np.abs(block))) > 2e-4 else self.quiet + 1
        if self.quiet > FPS * 0.75:
            if self.quiet == int(FPS * 0.75) + 1:
                self.clock.conf = 0.0
            return None
        mag = self.bands @ np.abs(np.fft.rfft(self.ring[-FFT:] * self.win)).astype(np.float32) / (FFT / 4)
        # onsets: how much louder did each band just get?
        log = np.log1p(mag * 400)
        rise = np.maximum(log - self.prev, 0)
        self.prev = log
        flux = float(rise[:14].sum() * 1.6 + rise[14:].sum() * 0.6)
        self.flux_ref = max(self.flux_ref * 0.997, flux, 1e-3)
        onset = flux / self.flux_ref
        self.clock.push(onset)
        self.punch = max(self.punch * 0.86, onset if onset > 0.35 else 0)
        # per-string automatic gain, so quiet and loud songs both fill the screen
        m = mag.reshape(STRINGS, MODES)
        self.ref = np.maximum(self.ref * 0.9985, np.maximum(m.max(axis=1), 3e-5))
        target = ((m / self.ref[:, None]) ** 0.75).ravel()
        self.level = np.where(target > self.level, self.level + (target - self.level) * 0.75, self.level * 0.84)
        self.energy += (float(target.mean()) - self.energy) * 0.1
        key = None
        if hear_key and self.n % 15 == 0:
            key = self.keys.push(self.ring)
        return {"m": self.level, "p": self.punch, "e": self.energy, "b": self.clock.phase(0.03), "key": key}


class Ears(threading.Thread):
    """Captures the monitor of the default output and publishes frames.

    Listening keeps the sound card powered, so after a while of silence it stops until wake().
    """

    def __init__(self, on_frame, on_key, ui_busy, card_in_use):
        super().__init__(daemon=True, name="ears")
        self.on_frame, self.on_key, self.ui_busy, self.card_in_use = on_frame, on_key, ui_busy, card_in_use
        self.an = Analyser()
        self.stamp = time.monotonic()
        self.wanted = threading.Event()         # only listen while somebody is watching
        self._awake = threading.Event()
        self._awake.set()
        self._reopen = False

    def reopen(self):
        self._reopen = True
        self.wake()

    def wake(self):
        self._awake.set()

    def track_changed(self):
        self.an.track_changed()

    def beat_error(self, division=2):
        """Seconds between now and the nearest 1/division beat (None without a steady beat)."""
        c = self.an.clock
        ph = c.phase(time.monotonic() - self.stamp)
        if ph is None:
            return None
        pos = ph * division
        return (pos - round(pos)) / division * c.period / FPS

    def run(self):
        block = np.zeros(HOP, dtype=np.float32)
        while True:
            self.wanted.wait()
            self._awake.wait()
            self._reopen = False
            try:
                s = pulse.Stream(pulse.RECORD, "Visualiser", SR, 1, HOP, "@DEFAULT_MONITOR@")
            except pulse.PulseError:
                time.sleep(3)
                continue
            silent = False
            try:
                while self.wanted.is_set() and not self._reopen:
                    s.read_into(block)
                    self.stamp = time.monotonic()
                    f = self.an.feed(block, not self.ui_busy())
                    if f is None:
                        if not silent:
                            self.on_frame(None)
                        silent = True
                        if self.an.quiet % (FPS * NAP) == 0:
                            self._awake.clear()         # before asking, so a wake() in between is not lost
                            if not self.card_in_use():
                                break
                            self._awake.set()
                        continue
                    silent = False
                    if f["key"]:
                        self.on_key(f["key"])
                    self.on_frame(f)
            except pulse.PulseError:
                time.sleep(1)
            finally:
                s.close()


def key_label(key):
    return f"{NOTE_NAMES[key[0]]} {key[1]}" if key else ""


def bpm_label(clock):
    return int(math.floor(clock.bpm + 0.5))
