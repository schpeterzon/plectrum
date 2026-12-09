"""Every sound Plectrum makes is a plucked string, computed here.

A string is modelled as a sum of damped modes. The amplitude of mode k for a
string plucked at position p is proportional to sin(k*pi*p)/k, which is the same
formula the desktop uses to *draw* the strings.

Sounds are played in whatever key the current song is in (see ears.py), so
hovering a menu fits the music instead of fighting it.
"""
import threading

import numpy as np

SR = 48000
TAU = np.float32(2 * np.pi)
MAJOR = (0, 2, 4, 7, 9)    # pentatonic scales: no wrong notes
MINOR = (0, 3, 5, 7, 10)
_rng = np.random.default_rng(6)


def hz(midi):
    return 440.0 * 2 ** ((midi - 69) / 12)


def _fade(x, ms):
    n = min(len(x), int(SR * ms / 1000))
    if n:
        x[-n:] *= np.linspace(1, 0, n, dtype=np.float32)[:, None] if x.ndim == 2 else np.linspace(1, 0, n)
    return x


def _band(x, lo, hi):
    """Zero-phase band-pass with soft edges."""
    spec = np.fft.rfft(x)
    f = np.fft.rfftfreq(len(x), 1 / SR)
    spec *= 1 / (1 + (lo / np.maximum(f, 1)) ** 4) / (1 + (f / hi) ** 4)
    return np.fft.irfft(spec, len(x))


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


def noise_hit(dur, lo, hi, tau, gain=1.0):
    n = int(dur * SR)
    x = _band(_rng.uniform(-1, 1, n), lo, hi) * np.exp(-np.arange(n) / SR / tau)
    x = x / (np.max(np.abs(x)) or 1) * gain
    return _fade(np.repeat(x[:, None], 2, axis=1).astype(np.float32), 5)


def thump(f=92, dur=0.16, tau=0.045, gain=0.9):
    t = np.arange(int(dur * SR)) / SR
    ph = 2 * np.pi * np.cumsum(f * (1 + 0.9 * np.exp(-t / 0.012))) / SR
    x = np.sin(ph) * np.exp(-t / tau) * gain
    return _fade(np.repeat(x[:, None], 2, axis=1).astype(np.float32), 5)


def mix(*parts):
    """mix((buffer, start_seconds, gain[, pan]), ...)"""
    total = max(int(p[1] * SR) + len(p[0]) for p in parts)
    out = np.zeros((total, 2), dtype=np.float32)
    for p in parts:
        buf, at, gain = p[:3]
        pan = p[3] if len(p) > 3 else 0.0
        i = int(at * SR)
        out[i:i + len(buf), 0] += buf[:, 0] * gain * min(1, 1 - pan)
        out[i:i + len(buf), 1] += buf[:, 1] * gain * min(1, 1 + pan)
    return out


class Instrument:
    """Turns event names into audio, tuned to the current key."""

    def __init__(self):
        self.tonic, self.mode = 9, "minor"      # A minor until we hear something
        self._cache = {}
        self._lock = threading.Lock()

    # -- tuning -----------------------------------------------------------
    def set_key(self, tonic, mode):
        if (tonic, mode) != (self.tonic, self.mode):
            self.tonic, self.mode = tonic, mode
            with self._lock:
                self._cache.clear()
            threading.Thread(target=self.warm, daemon=True).start()

    @property
    def root(self):
        """Tonic as a low MIDI note, E2..D#3 like the bottom string of a guitar."""
        return 40 + (self.tonic - 4) % 12

    def degree(self, i, octave=1):
        scale = MAJOR if self.mode == "major" else MINOR
        i = int(i)
        return self.root + 12 * octave + 12 * (i // 5) + scale[i % 5]

    def open_strings(self):
        """The six desktop strings, low to high: a big open chord in the current key."""
        third = 4 if self.mode == "major" else 3
        return [self.root + n for n in (0, 7, 12, 12 + third, 19, 24)]

    # -- voices -----------------------------------------------------------
    def _get(self, key, make):
        with self._lock:
            hit = self._cache.get(key)
        if hit is None:
            hit = make()
            with self._lock:
                self._cache[key] = hit
        return hit

    def ring(self, midi, bright=0.6):
        return self._get(("ring", midi, bright), lambda: string(midi, 1.5, 0.85, bright))

    def mute(self, midi, bright=0.5):
        return self._get(("mute", midi, bright), lambda: string(midi, 0.2, 0.06, bright, 0.2, pick=0.5))

    def bell(self, midi):
        return self._get(("bell", midi), lambda: string(midi - 12, 1.8, 1.3, 0.5, 0.17, 1.1, node=2, pick=0.15))

    def _strum(self, notes, gap, gain, bright=0.6, up=False, muted=False):
        order = list(reversed(notes)) if up else list(notes)
        voice = self.mute if muted else self.ring
        return mix(*((voice(n, bright), i * gap, gain * (0.95 ** i), (notes.index(n) - 2.5) / 7)
                     for i, n in enumerate(order)))

    def warm(self):
        """Pre-render everything, likeliest first, so that no sound comes late."""
        for s in self.open_strings():
            self.ring(s)
        for i in range(12):
            self.mute(self.degree(i))
        names = [n[3:] for n in dir(self) if n.startswith("_s_")]
        for name in ["open", "back", "select", "launch", "winopen", "winclose", "goodbye"] + names:
            self.sound(name)
        for i in range(11):
            self.sound("charge", i)

    def sound(self, name, arg=0):
        fn = getattr(self, "_s_" + name, None)
        if fn is None:
            return None
        return self._get(("s", name, int(arg), self.tonic, self.mode), lambda: fn(int(arg)))

    # -- the sound effects --------------------------------------------------
    def _s_hover(self, i):
        return self.mute(self.degree(i, 2)) * 0.5

    def _s_tick(self, i):
        return self.mute(self.degree(i, 1), 0.8) * 0.45

    def _s_select(self, i):
        return mix((self.ring(self.degree(i, 1)), 0, 0.4), (self.ring(self.degree(i + 2, 1)), 0.012, 0.36),
                   (noise_hit(0.03, 1800, 7000, 0.006), 0, 0.25))

    def _s_open(self, _):
        return self._strum(self.open_strings(), 0.028, 0.34, 0.65)

    def _s_back(self, _):
        return mix((self._strum(self.open_strings(), 0.009, 0.4, 0.4, up=True, muted=True), 0, 1),
                   (noise_hit(0.07, 900, 4200, 0.018), 0, 0.22))

    def _s_launch(self, _):
        o = self.open_strings()
        return mix((self._strum(o, 0.014, 0.36, 0.95), 0, 1), (thump(), 0, 0.5), (self.bell(o[5] + 12), 0.07, 0.35))

    def _s_error(self, _):
        r = self.root + 12
        return mix((self.mute(r, 0.9), 0, 0.7), (self.mute(r + 1, 0.9), 0.004, 0.7),
                   (self.mute(r, 0.9), 0.11, 0.6), (self.mute(r + 1, 0.9), 0.114, 0.6), (thump(70), 0, 0.4))

    def _s_winopen(self, _):
        return mix((self.ring(self.degree(0, 2), 0.4), 0, 0.2), (self.ring(self.degree(2, 2), 0.4), 0.055, 0.22))

    def _s_winclose(self, _):
        return mix((self.mute(self.degree(3, 2), 0.4), 0, 0.38), (self.mute(self.degree(0, 2), 0.4), 0.06, 0.38))

    def _s_minimise(self, _):
        return string(self.degree(3, 2), 0.3, 0.16, 0.4, bend=-9, bend_time=0.2, pick=0.2) * 0.43

    def _s_restore(self, _):
        return string(self.degree(0, 2), 0.3, 0.16, 0.4, bend=7, bend_time=0.14, pick=0.2) * 0.43

    def _s_maximise(self, _):
        return mix((self.ring(self.root + 12, 0.7), 0, 0.26), (self.ring(self.root + 19, 0.7), 0.008, 0.26),
                   (self.ring(self.root + 24, 0.7), 0.016, 0.26))

    def _s_slide(self, _):
        n = int(0.17 * SR)
        t = np.arange(n) / SR
        zip_ = np.sin(2 * np.pi * np.cumsum(700 + 2300 * t / 0.17) / SR) * np.sin(np.pi * t / 0.17) ** 2 * 0.1
        zip_ += _band(_rng.uniform(-1, 1, n), 1500, 5200) * np.sin(np.pi * t / 0.17) ** 2 * 0.5
        return np.repeat(zip_[:, None], 2, axis=1).astype(np.float32)

    def _s_notify(self, _):
        return mix((self.bell(self.degree(2, 2)), 0, 0.5), (self.bell(self.degree(4, 2)), 0.09, 0.5))

    def _s_volume(self, i):
        return self.mute(self.degree(i, 1), 0.6) * 0.7

    def _s_charge(self, i):
        """Hold-to-confirm: tremolo picking that climbs as you hold."""
        return self.mute(self.degree(i, 1), 0.8) * (0.4 + 0.025 * min(i, 10))

    def _s_release(self, _):
        return string(self.degree(4, 1), 0.5, 0.2, 0.7, bend=-12, bend_time=0.3) * 0.42

    def _s_welcome(self, _):
        o = self.open_strings()
        return mix((self._strum(o, 0.11, 0.36, 0.55), 0, 1),
                   *((self.bell(self.degree(i, 2)), 0.75 + j * 0.11, 0.4, (j - 1.5) / 3)
                     for j, i in enumerate((2, 4, 5, 7))))

    def _s_goodbye(self, _):
        """Somebody leaned on the record: the whole chord winds down."""
        return mix(*((string(n, 1.5, 1.4, 0.6, bend=-26, bend_time=1.35), i * 0.01, 0.3)
                     for i, n in enumerate(self.open_strings())))

    def _s_snap(self, _):
        """A string breaks (you lost a long streak)."""
        return mix((noise_hit(0.05, 1200, 9000, 0.008), 0, 0.8),
                   (string(self.root + 24, 0.7, 0.3, 1.0, bend=-19, bend_time=0.4), 0.004, 0.5),
                   (string(self.root + 31, 0.5, 0.15, 1.0, bend=-27, bend_time=0.25), 0.01, 0.3), (thump(80), 0, 0.5))

    def _s_streak(self, _):
        return mix(*((self.bell(self.degree(i, 2)), i * 0.055, 0.4, (i - 2) / 4) for i in range(5)))

    # keyboard taps: 0 key, 1 space, 2 enter, 3 delete, 4 mouse
    def _s_tap(self, kind):
        body = {0: lambda: mix((noise_hit(0.03, 1500, 6000, 0.004), 0, 0.7), (thump(210, 0.05, 0.014), 0, 0.7)),
                1: lambda: mix((thump(110, 0.1, 0.03), 0, 0.8), (noise_hit(0.02, 900, 3000, 0.004), 0, 0.4)),
                2: lambda: mix((self._strum(self.open_strings()[2:], 0.006, 0.3, 0.7, muted=True), 0, 1),
                               (noise_hit(0.08, 1200, 6500, 0.022), 0, 0.3)),
                3: lambda: noise_hit(0.045, 700, 2600, 0.012, 0.85),
                4: lambda: mix((noise_hit(0.02, 2500, 9000, 0.003), 0, 0.65), (thump(260, 0.04, 0.01), 0, 0.65))}
        return body.get(kind, body[0])()
