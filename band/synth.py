"""The standard skin's sounds: short blips, clicks and hits, computed here. A skin replaces the ones it has.

The blips are played in whatever key the current song is in (see ears.py), so hovering a menu fits
the music instead of fighting it. The two voice lines (voice/*.wav) were made with Kokoro, an open text-to-speech model.
"""
import os
import threading
import wave

import numpy as np

SR = 48000
MAJOR = (0, 2, 4, 7, 9)    # pentatonic scales: no wrong notes
MINOR = (0, 3, 5, 7, 10)
_rng = np.random.default_rng(6)
VOICE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "voice")


def voice(name, gain):
    """A spoken line, as 48 kHz stereo; None if the file is missing."""
    try:
        with wave.open(os.path.join(VOICE, name + ".wav")) as w:
            if (w.getframerate(), w.getnchannels(), w.getsampwidth()) != (SR, 2, 2):
                return None
            raw = w.readframes(w.getnframes())
    except (OSError, EOFError, wave.Error):
        return None
    return (np.frombuffer(raw, dtype="<i2").reshape(-1, 2).astype(np.float32) / 32767 * gain).astype(np.float32)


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


def blip(midi, dur=0.16, tau=0.045, shine=0.35, bend=0.0):
    """A soft plastic note. shine: how much of the overtones; bend: semitones it slides while it fades."""
    t = np.arange(int(dur * SR)) / SR
    turns = 2 * np.pi * np.cumsum(hz(midi) * 2 ** (bend / 12 * np.clip(t / dur, 0, 1))) / SR
    x = np.sin(turns) * np.exp(-t / tau)
    for k, a, fast in ((2, 0.5, 2), (3, 0.35, 3.2), (5.4, 0.22, 7)):
        if hz(midi) * k < 12000:
            x += np.sin(turns * k) * np.exp(-t * fast / tau) * a * shine
    x *= np.clip(t / 0.0012, 0, 1)
    return _fade(np.repeat(x[:, None], 2, axis=1).astype(np.float32), 8)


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

    def set_key(self, tonic, mode):
        if (tonic, mode) != (self.tonic, self.mode):
            self.tonic, self.mode = tonic, mode
            with self._lock:
                self._cache.clear()
            threading.Thread(target=self.warm, daemon=True).start()

    def degree(self, i, octave=1):
        """Step i of the scale as a MIDI note. Octave 1 starts just above middle C."""
        scale = MAJOR if self.mode == "major" else MINOR
        i = int(i)
        return 52 + (self.tonic - 4) % 12 + 12 * octave + 12 * (i // 5) + scale[i % 5]

    def warm(self):
        """Render everything ahead of time, so that no sound comes late."""
        for name in [n[3:] for n in dir(self) if n.startswith("_s_")]:
            for i in range({"hover": 12, "rowhover": 12, "charge": 11, "menuhover": 6, "menuclick": 6, "tick": 4, "hit": 3, "tap": 5}.get(name, 1)):
                self.sound(name, i)

    def sound(self, name, arg=0):
        fn = getattr(self, "_s_" + name, None)
        if fn is None:
            return None
        key = (name, int(arg), self.tonic, self.mode)
        with self._lock:
            hit = self._cache.get(key)
        if hit is None:
            hit = fn(int(arg))
            with self._lock:
                self._cache[key] = hit
        return hit

    # ------------------------------------------------------------------ the sounds
    def _click(self, gain=1.0):
        return mix((noise_hit(0.022, 1800, 7500, 0.004), 0, 0.5 * gain), (thump(240, 0.05, 0.012), 0, 0.5 * gain))

    def _run(self, steps, gap, gain, octave=1, dur=0.22, tau=0.07):
        return mix(*((blip(self.degree(s, octave), dur, tau), i * gap, gain, (i / max(1, len(steps) - 1) - 0.5) * 0.5) for i, s in enumerate(steps)))

    def _s_hover(self, i):
        return mix((blip(self.degree(i, 1), 0.09, 0.022, 0.5), 0, 0.30), (noise_hit(0.012, 2500, 8000, 0.002), 0, 0.16))

    def _s_rowhover(self, i):
        """A row of a list sliding out under the pointer: a soft swish and a note that lifts a little."""
        return mix((noise_hit(0.07, 1400, 6500, 0.018, 0.8), 0, 0.20), (blip(self.degree(i, 1), 0.14, 0.03, 0.45, 0.6), 0.008, 0.34),
                   (blip(self.degree(i + 2, 2), 0.08, 0.016, 0.2), 0.022, 0.10))

    def _s_button(self, i):
        return self._s_hover(i)

    def _s_menuhover(self, i):
        return mix((blip(self.degree(i, 1), 0.14, 0.035, 0.6), 0, 0.42), (noise_hit(0.014, 2200, 8000, 0.003), 0, 0.24))

    def _s_menuclick(self, i):
        return mix((self._click(1.2), 0, 1), (blip(self.degree(i, 1), 0.3, 0.09, 0.5), 0, 0.42), (blip(self.degree(i + 2, 1), 0.3, 0.09, 0.5), 0.03, 0.38), (thump(80, 0.2, 0.06), 0, 0.5))

    def _s_select(self, i):
        return mix((self._click(), 0, 1), (blip(self.degree(i % 5 + 2, 1), 0.16, 0.045), 0.004, 0.36))

    def _s_open(self, _):
        return mix((self._click(0.7), 0, 1), (self._run((0, 2, 4), 0.032, 0.36), 0, 1))

    def _s_back(self, _):
        return mix((self._click(0.8), 0, 1), (self._run((3, 0), 0.05, 0.40, 1, 0.16, 0.04), 0, 1))

    def _s_launch(self, _):
        return mix((self._s_hit(2), 0, 0.8), (self._run((0, 2, 4, 5), 0.03, 0.36), 0, 1), (thump(75, 0.26, 0.08), 0, 0.6))

    def _s_error(self, _):
        return mix((thump(120, 0.22, 0.07), 0, 0.8), (blip(57, 0.24, 0.08, 1.0, -5), 0, 0.55), (blip(58, 0.24, 0.08, 1.0, -5), 0.002, 0.4))

    def _s_winopen(self, _):
        return self._run((2, 4), 0.045, 0.26, 1, 0.16, 0.04)

    def _s_winclose(self, _):
        return self._run((4, 1), 0.045, 0.26, 1, 0.16, 0.04)

    def _s_minimise(self, _):
        return blip(self.degree(3, 1), 0.16, 0.06, 0.2, -12) * 0.36

    def _s_restore(self, _):
        return blip(self.degree(0, 1), 0.16, 0.06, 0.2, 12) * 0.36

    def _s_maximise(self, _):
        return blip(self.degree(0, 1), 0.2, 0.08, 0.3, 7) * 0.38

    def _s_slide(self, _):
        n = int(0.2 * SR)
        x = _band(_rng.uniform(-1, 1, n), 700, 3800) * np.sin(np.pi * np.arange(n) / n) ** 2 * 0.5
        return np.repeat(x[:, None], 2, axis=1).astype(np.float32)

    def _s_notify(self, _):
        return self._run((2, 5, 4), 0.085, 0.45, 1, 0.5, 0.16)

    def _s_volume(self, i):
        return mix((blip(self.degree(i, 0), 0.09, 0.025, 0.5), 0, 0.5), (noise_hit(0.012, 2500, 8000, 0.002), 0, 0.2))

    def _s_charge(self, i):
        """Holding to confirm climbs the scale."""
        return blip(self.degree(i, 0), 0.12, 0.035, 0.6) * (0.34 + 0.02 * min(i, 10))

    def _s_release(self, _):
        return blip(self.degree(4, 0), 0.3, 0.1, 0.5, -14) * 0.42

    def _s_welcome(self, _):
        return mix((self._run((0, 2, 4, 5, 7), 0.10, 0.42, 1, 0.7, 0.22), 0, 1), (self._s_hit(2), 0.5, 0.7), (thump(70, 0.4, 0.12), 0.5, 0.7))

    def _s_goodbye(self, _):
        """See you next time!"""
        spoken = voice("seeya", 1.45)
        if spoken is not None:
            return spoken
        return mix((self._run((7, 5, 4, 2, 0), 0.11, 0.42, 1, 0.7, 0.22), 0, 1), (blip(self.degree(0, 0), 0.9, 0.3, 0.3, -12), 0.5, 0.4))

    def _s_hello(self, _):
        """Welcome back! (after the login chime)"""
        spoken = voice("hello", 1.75)
        return spoken if spoken is not None else np.zeros((1, 2), np.float32)

    def _s_snap(self, _):
        """You lost a long streak."""
        return mix((noise_hit(0.16, 600, 5000, 0.04), 0, 0.6), (blip(62, 0.4, 0.14, 1.0, -19), 0, 0.5), (thump(90, 0.2, 0.06), 0, 0.7))

    def _s_streak(self, _):
        return self._run((0, 2, 4, 5, 7, 9), 0.045, 0.40, 1, 0.4, 0.12)

    def _s_tick(self, i):
        return mix((noise_hit(0.018, 1700 + 250 * (i % 4), 6500, 0.0035), 0, 0.45), (thump(250 + 25 * (i % 4), 0.04, 0.010), 0, 0.4))

    def _s_erase(self, _):
        return noise_hit(0.04, 700, 2600, 0.010, 0.55)

    def _s_hit(self, grade):
        """The click on the circle: a drum, with a clap on top when you were right on the beat."""
        drum = mix((thump(165, 0.14, 0.035), 0, 0.9), (noise_hit(0.06, 1500, 9000, 0.012), 0, 0.5))
        return drum if grade < 2 else mix((drum, 0, 1), (noise_hit(0.11, 900, 5200, 0.024), 0.004, 0.55), (noise_hit(0.05, 900, 5200, 0.01), 0.014, 0.4))

    # keyboard taps: 0 key, 1 space, 2 enter, 3 delete, 4 mouse
    def _s_tap(self, kind):
        return {1: lambda: self._s_hit(2) * 0.7, 2: lambda: mix((self._s_hit(1), 0, 0.8), (noise_hit(0.3, 5000, 14000, 0.09), 0, 0.3)),
                3: lambda: self._s_erase(0), 4: lambda: self._click(0.9)}.get(kind, lambda: self._s_hit(1) * 0.6)()
