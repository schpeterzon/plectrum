"""Messages between the daemon and the desktop widgets, over the session bus.

QML in Plasma 6.3 can call D-Bus methods but cannot listen for signals. So a widget calls
Next(), and the answer is held back until there is something to say. A widget that falls
behind gets only the newest animation frame, never a backlog.
"""
import json
import queue
import threading
import time
import traceback

from gi.repository import GLib

HOLD = 15       # seconds before an empty answer; D-Bus itself gives up after 25
GONE = 8        # a widget that stopped asking for this long has been closed


class Client:
    def __init__(self):
        self.frames = False         # wants the 60 Hz animation feed
        self.lock = threading.Lock()
        self.mail, self.frame, self.call = [], None, None
        self.since = time.monotonic()

    def post(self, text, frame=False):
        with self.lock:
            if frame:
                self.frame = text
            else:
                self.mail.append(text)
            self._answer()

    def send(self, obj):
        self.post(encode(obj))

    def wait(self, call):
        with self.lock:
            self._answer(True)      # should one still be open
            self.call, self.since = call, time.monotonic()
            self._answer()

    def idle(self):
        """Seconds since the widget last asked, or None while it is waiting."""
        with self.lock:
            age = time.monotonic() - self.since
            if not self.call:
                return age
            if age > HOLD:
                self._answer(True)

    def _answer(self, anyway=False):
        if self.call and (self.mail or self.frame or anyway):
            text = ",".join(self.mail + [self.frame] if self.frame else self.mail)
            call, self.call, self.mail, self.frame = self.call, None, [], None
            self.since = time.monotonic()
            call.return_value(GLib.Variant("(s)", (f"[{text}]",)))


def encode(obj):
    return json.dumps(obj, separators=(",", ":"), ensure_ascii=False)


class Wire:
    def __init__(self, on_message, on_count):
        self.on_message, self.on_count = on_message, on_count
        self.by_id = {}
        self.inbox = queue.SimpleQueue()

    @property
    def clients(self):
        return list(self.by_id.values())

    def start(self):
        threading.Thread(target=self._work, daemon=True, name="wire").start()
        GLib.timeout_add_seconds(2, self._sweep)

    # both run on the main loop
    def next(self, call, who, frames):
        new = who not in self.by_id
        c = self.by_id.setdefault(who, Client())
        if new or c.frames != frames:
            self.inbox.put((c, {"c": "hello", "frames": frames}))
        c.wait(call)

    def take(self, who, text):
        c = self.by_id.get(who)
        if c:
            self.inbox.put((c, json.loads(text)))

    def _sweep(self):
        for who, c in list(self.by_id.items()):
            if (c.idle() or 0) > GONE:
                del self.by_id[who]
                self.on_count()
        return True

    def _work(self):
        while True:
            c, m = self.inbox.get()
            try:
                self.on_message(c, m)
            except Exception:       # a bad message must not silence the desktop
                traceback.print_exc()

    def cast(self, obj, frames=False):
        text = encode(obj)
        for c in self.clients:
            if c.frames or not frames:
                c.post(text, frames)
