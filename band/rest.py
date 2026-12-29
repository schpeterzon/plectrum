"""Break time: how long you have been at the computer without a pause, and when it is time for one.

A pause is a while without touching anything, or with the screen locked, as long as a break is. Wayland tells us when nobody
touches anything (ext-idle-notify, spoken here directly: it is five messages), and on X11 the screen locker does."""
import os
import socket
import struct
import threading
import time

from gi.repository import Gio, GLib

QUIET = 60      # seconds without a key or the mouse until you count as away


class Idle:
    def __init__(self):
        self.since = None           # when the last touch was, if you are away
        self.wayland = False
        if os.environ.get("WAYLAND_DISPLAY"):
            threading.Thread(target=self.listen, daemon=True).start()

    def seconds(self):
        if self.wayland:
            return time.time() - self.since if self.since else 0
        if os.environ.get("WAYLAND_DISPLAY"):
            return 0
        try:
            bus = Gio.bus_get_sync(Gio.BusType.SESSION, None)
            ms = bus.call_sync("org.freedesktop.ScreenSaver", "/ScreenSaver", "org.freedesktop.ScreenSaver", "GetSessionIdleTime", None, None, 0, 2000, None).unpack()[0]
            away = ms / 1000
            return away if away >= QUIET else 0
        except GLib.Error:
            return 0

    def listen(self):
        while True:
            try:
                self.talk()
            except (OSError, struct.error):
                pass
            self.wayland, self.since = False, None
            time.sleep(20)          # KWin went away: it comes back

    def talk(self):
        name = os.environ["WAYLAND_DISPLAY"]
        path = name if name.startswith("/") else os.path.join(os.environ.get("XDG_RUNTIME_DIR", ""), name)
        with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as s:
            s.connect(path)

            def say(obj, op, *words):
                body = b"".join(struct.pack("=I", w) if isinstance(w, int) else struct.pack("=I", len(w) + 1) + w.ljust(len(w) // 4 * 4 + 4, b"\0") for w in words)
                s.sendall(struct.pack("=II", obj, (len(body) + 8) << 16 | op) + body)
            registry, done, seat, notifier, note = 2, 3, 4, 5, 6
            say(1, 1, registry)
            say(1, 0, done)
            found, buf = {}, b""
            while True:
                data = s.recv(65536)
                if not data:
                    return
                buf += data
                while len(buf) >= 8:
                    obj, head = struct.unpack_from("=II", buf)
                    size, op = head >> 16, head & 0xffff
                    if len(buf) < size:
                        break
                    body, buf = buf[8:size], buf[size:]
                    if obj == registry and op == 0:
                        number, n = struct.unpack_from("=II", body)
                        found.setdefault(body[8:8 + n - 1], (number, struct.unpack_from("=I", body, 8 + (n + 3) // 4 * 4)[0]))
                    elif obj == done and op == 0:
                        if b"wl_seat" not in found or b"ext_idle_notifier_v1" not in found:
                            return
                        version = min(2, found[b"ext_idle_notifier_v1"][1])
                        say(registry, 0, found[b"wl_seat"][0], b"wl_seat", 1, seat)
                        say(registry, 0, found[b"ext_idle_notifier_v1"][0], b"ext_idle_notifier_v1", version, notifier)
                        say(notifier, version, note, QUIET * 1000, seat)       # version 2 has one that a playing video does not hold up
                        self.wayland = True
                    elif obj == note:
                        self.since = time.time() - QUIET if op == 0 else None
                    elif obj == 1 and op == 0:      # we did something wrong: stop asking
                        return


class Rest:
    def __init__(self, cast, wanted):
        """`wanted()` gives (on, after how many minutes, for how many minutes)."""
        self.cast, self.wanted = cast, wanted
        self.idle = None
        self.stretch = 0            # minutes since the last pause
        self.wait = 0               # not now: how many minutes until we ask again
        self.locked = None          # when the screen was locked
        self.last = time.time()
        self.first = True           # no break yet since you logged in

    def lock(self, locked):
        if not locked and self.locked and time.time() - self.locked >= self.wanted()[2] * 60:
            self.over()
        self.locked = time.time() if locked else None

    def over(self):
        self.stretch = self.wait = 0
        self.first = False

    def step(self):
        """Once a minute."""
        now, before = time.time(), self.last
        self.last = now
        on, after, length = self.wanted()
        if not on:
            self.stretch = self.wait = 0
            return
        if not self.idle:
            self.idle = Idle()
        if now - before >= length * 60 + 60:        # the computer slept
            self.over()
        away = self.idle.seconds()
        if away >= length * 60:
            self.over()
        if self.locked or away:
            return
        self.stretch += 1
        self.wait = max(0, self.wait - 1)
        if self.stretch >= after and not self.wait:
            self.wait = 2                           # nobody answered: again soon
            self.go(length)

    def go(self, length, trying=False):
        self.cast({"t": "break", "secs": length * 60, "since": self.stretch or self.wanted()[1], "first": self.first, "trying": trying})

    def on_message(self, what):
        if what == "over":          # had one, or skipped it
            self.over()
        elif what == "later":       # a film, a game or Do Not Disturb: when that is over
            self.wait = 5
        elif what == "try":
            self.go(self.wanted()[2], True)
