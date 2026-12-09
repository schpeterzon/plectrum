"""Polyphonic one-shot player. Opens the audio device only while something is sounding."""
import threading
import time

import numpy as np

import pulse

BLOCK = 256         # 5.3 ms
DAMP = np.linspace(1, 0, BLOCK, dtype=np.float32)[:, None]
LINGER = 6.0        # keep the stream warm this long so follow-up sounds are instant


class Mixer(threading.Thread):
    def __init__(self, volume=0.6):
        super().__init__(daemon=True, name="mixer")
        self.volume, self.muted = volume, False
        self.voices = []
        self.cond = threading.Condition()
        self.last = 0.0

    @property
    def busy(self):
        return bool(self.voices) or time.monotonic() - self.last < 0.3

    def play(self, buf, gain=1.0, pan=0.0, string=None):
        """Plucking a string that still rings stops its old note."""
        if buf is None or self.muted or self.volume <= 0:
            return
        with self.cond:
            if len(self.voices) >= 40:
                self.voices.pop(0)
            for v in self.voices:
                if string is not None and v[4] == string:
                    tail = v[0][v[1]:v[1] + BLOCK]
                    v[0], v[1], v[4] = tail * DAMP[:len(tail)], 0, None
            self.voices.append([buf, 0, gain * min(1, 1 - pan), gain * min(1, 1 + pan), string])
            self.last = time.monotonic()
            self.cond.notify()

    def _render(self, out):
        out.fill(0)
        with self.cond:
            alive = []
            for v in self.voices:
                buf, pos, left, right, _ = v
                part = buf[pos:pos + BLOCK]
                out[:len(part), 0] += part[:, 0] * left
                out[:len(part), 1] += part[:, 1] * right
                v[1] = pos + BLOCK
                if v[1] < len(buf):
                    alive.append(v)
            self.voices = alive
            if alive:
                self.last = time.monotonic()
        np.tanh(out * self.volume * 0.34, out=out)       # at 55 a hard strum is about as loud as the music

    def run(self):
        out = np.zeros((BLOCK, 2), dtype=np.float32)
        while True:
            with self.cond:
                while not self.voices:
                    self.cond.wait()
            try:
                stream = pulse.Stream(pulse.PLAYBACK, "Desktop sounds", 48000, 2, BLOCK, role="event")
            except pulse.PulseError:
                with self.cond:
                    self.voices.clear()
                time.sleep(2)
                continue
            try:
                while self.voices or time.monotonic() - self.last < LINGER:
                    self._render(out)
                    stream.write(out)
            except pulse.PulseError:
                pass
            finally:
                stream.close()
