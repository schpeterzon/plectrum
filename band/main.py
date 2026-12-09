#!/usr/bin/env python3
"""plectrum: the band behind the desktop.

Run without arguments it is the daemon (started by plectrum-band.service). Otherwise:

    plectrum play | pause | next | prev      control whatever is playing
    plectrum mute | unmute                   desktop sounds off / on
    plectrum volume 0-100                    loudness of desktop sounds
    plectrum status
"""
import configparser
import json
import os
import signal
import subprocess
import sys
import threading
import time

import gi

gi.require_version("Gio", "2.0")
from gi.repository import Gio, GLib  # noqa: E402

HOME = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CONF = os.path.join(os.environ.get("XDG_CONFIG_HOME") or os.path.expanduser("~/.config"), "plectrum")
RUNTIME = os.path.join(os.environ.get("XDG_RUNTIME_DIR") or f"/run/user/{os.getuid()}", "plectrum")
TAPS = "/run/plectrum-taps/sock"
BUS = "org.plectrum.Band"
XML = f"""<node><interface name="{BUS}">
<method name="Sound"><arg type="s" direction="in"/><arg type="i" direction="in"/></method>
<method name="Control"><arg type="s" direction="in"/></method>
<method name="Mute"><arg type="b" direction="in"/></method>
<method name="Volume"><arg type="i" direction="in"/></method>
<method name="Status"><arg type="s" direction="out"/></method>
<method name="Next"><arg type="s" direction="in"/><arg type="b" direction="in"/><arg type="s" direction="out"/></method>
<method name="Send"><arg type="s" direction="in"/><arg type="s" direction="in"/></method>
</interface></node>"""
DEFAULTS = {
    "volume": "55",             # desktop sounds, 0-100
    "mute": "no",
    "window_sounds": "yes",     # opening, closing, minimising...
    "volume_scale": "yes",      # changing the volume climbs a scale
    "welcome": "yes",           # strum on login
    "autoplay": "first",        # first = only the very first login, always, never
    "music": "",                # extra folders, separated by ;  (your Music folder is always included)
    "music_volume": "80",
    "tap_sounds": "yes",        # only matters if you installed with --taps
}

ENGLISH = dict(os.environ, LC_ALL="C")


def pactl(*args):
    try:
        return subprocess.run(["pactl", *args], capture_output=True, text=True, timeout=3, env=ENGLISH).stdout
    except (OSError, subprocess.TimeoutExpired):
        return ""


class Band:
    def __init__(self):
        from ears import STRINGS, Ears
        from jukebox import Jukebox
        from library import Library
        from mixer import Mixer
        from players import Players
        from synth import Instrument
        from wire import Wire

        os.makedirs(RUNTIME, mode=0o700, exist_ok=True)
        self.cfgfile = os.path.join(CONF, "band.conf")
        self.cfg = self.read_config()

        self.strings = STRINGS
        self.inst = Instrument()
        self.mixer = Mixer(self.cfg.getfloat("volume") / 100)
        self.mixer.muted = self.cfg.getboolean("mute")
        self.started = time.monotonic()
        self.last_sound = {}
        self.key = None
        self.streak = 0
        self.groove = 0
        self.locked = False
        self.np = None
        self.np_dirty = threading.Event()

        house = os.path.join(HOME, "music", "Open Tuning.opus")
        self.house = {"path": house, "title": "Open Tuning", "artist": "Plectrum house band",
                      "album": "Plectrum", "len": 107, "key": (9, "minor")} if os.path.exists(house) else None
        music = GLib.get_user_special_dir(GLib.UserDirectory.DIRECTORY_MUSIC) or os.path.expanduser("~/Music")
        folders = [f for f in dict.fromkeys([music] + self.cfg["music"].split(";")) if f.strip()]
        if os.path.realpath(music) == os.path.realpath(os.path.expanduser("~")):    # unset xdg dir means $HOME
            folders = folders[1:]
        self.lib = Library(folders, self.send_library)
        self.juke = Jukebox(self.lib, self.house, self.cfg.getfloat("music_volume"), RUNTIME)
        self.players = Players(self.np_dirty.set)
        self.watching = False           # pactl tells us when an app starts or stops playing
        self.ears = Ears(self.on_frame, self.on_key, lambda: self.mixer.busy,
                         lambda: not self.watching or "Corked: no" in pactl("list", "sink-inputs"))
        self.wire = Wire(self.on_message, self.on_clients)

        bus = Gio.bus_get_sync(Gio.BusType.SESSION)
        bus.register_object("/org/plectrum/Band", Gio.DBusNodeInfo.new_for_xml(XML).interfaces[0], self.on_call)
        bus.signal_subscribe(None, "org.freedesktop.ScreenSaver", "ActiveChanged", None, None, 0,
                             lambda *a: self.on_lock(a[5].unpack()[0]))
        Gio.bus_own_name_on_connection(bus, BUS, Gio.BusNameOwnerFlags.NONE, None, None)

    def read_config(self):
        """A typo in band.conf must not silence the desktop."""
        cp = configparser.ConfigParser(inline_comment_prefixes=("#",))
        cp.read_dict({"band": DEFAULTS})
        try:
            cp.read(self.cfgfile)
        except configparser.Error as e:
            print(f"Ignoring the rest of band.conf: {e}", file=sys.stderr)
        cfg = cp["band"]
        for key, default in DEFAULTS.items():
            try:
                (cfg.getboolean if default in ("yes", "no") else cfg.getfloat if default.isdigit() else cfg.get)(key)
            except ValueError:
                print(f"band.conf: cannot use {key} = {cfg[key]}, so it stays {default}", file=sys.stderr)
                cfg[key] = default
        return cfg

    def run(self):
        for t in (self.mixer, self.ears, self.wire):
            t.start()
        for fn in (self.inst.warm, self.np_loop, self.follow_audio, self.follow_taps):
            threading.Thread(target=fn, daemon=True, name=fn.__name__).start()
        self.lib.scan()
        self.greet()
        loop = GLib.MainLoop()
        for s in (signal.SIGTERM, signal.SIGINT):
            signal.signal(s, lambda *_: loop.quit())
        loop.run()
        self.juke.quit()

    def greet(self):
        """Once per login, not once per daemon restart."""
        flag, login = os.path.join(RUNTIME, "greeted"), os.environ.get("XDG_SESSION_ID", "")
        if os.path.exists(flag):
            with open(flag) as f:
                if f.read() == login:
                    return
        with open(flag, "w") as f:
            f.write(login)
        first = os.path.join(CONF, "first-login-done")
        auto = self.cfg["autoplay"]
        play = auto == "always" or (auto == "first" and not os.path.exists(first))

        def later():
            time.sleep(2.5)
            if self.cfg.getboolean("welcome"):
                self.sound("welcome")
            if play:
                time.sleep(2.2)
                name, p = self.players.active()
                if not (p and p["props"].get("PlaybackStatus") == "Playing"):
                    self.juke.play(self.house) if not os.path.exists(first) else self.juke.next()
                open(first, "w").close()
        threading.Thread(target=later, daemon=True).start()

    # ------------------------------------------------------------ sounds
    def sound(self, name, arg=0, gap=0.0):
        now = time.monotonic()
        if gap and now - self.last_sound.get(name, 0) < gap:
            return
        self.last_sound[name] = now
        self.mixer.play(self.inst.sound(name, arg))

    def pluck(self, s, vel, loud):
        s = max(0, min(self.strings - 1, int(s)))
        vel = max(0.05, min(1.0, float(vel)))
        note = self.inst.open_strings()[s]
        self.mixer.play(self.inst.ring(note, 0.6), (0.24 + 0.34 * vel) if loud else (0.16 + 0.12 * vel), (s - 2.5) / 8, s)
        if not loud:
            return
        # deliberate strums are graded against the beat of whatever is playing
        err = self.ears.beat_error()
        if err is None:
            return
        now = time.monotonic()
        if now - self.last_sound.get("grade", 0) < 0.09:
            return                              # the other strings of the same strum
        self.last_sound["grade"] = now
        ms = err * 1000
        grade = 2 if abs(ms) < 38 else 1 if abs(ms) < 75 else 0
        self.groove = self.groove + 1 if grade else 0
        if self.groove and self.groove % 16 == 0:
            self.sound("streak")
        self.wire.cast({"t": "hit", "g": grade, "ms": round(ms), "n": self.groove})

    # ------------------------------------------------------------ listening
    def on_clients(self):
        watched = not self.locked and any(c.frames for c in self.wire.clients)
        (self.ears.wanted.set if watched else self.ears.wanted.clear)()

    def on_lock(self, locked):
        self.locked, self.streak = locked, 0
        self.on_clients()

    def on_frame(self, f):
        if f is None:
            self.wire.cast({"t": "f", "q": 1}, frames=True)
            return
        self.wire.cast({"t": "f", "m": (f["m"] * 100).astype(int).tolist(), "p": int(f["p"] * 100),
                        "e": int(f["e"] * 100), "b": -1 if f["b"] is None else int(f["b"] * 1000),
                        "s": round(self.ears.an.clock.bpm, 1)}, frames=True)

    def on_key(self, key):
        ours = self.juke.track if (self.np or {}).get("ours") else None
        self.key = key = (ours or {}).get("key") or key
        self.inst.set_key(*key)
        self.np_dirty.set()

    def follow_audio(self):
        """Re-attach when the default output changes; play a scale when its volume does."""
        sink, level = pactl("get-default-sink").strip(), None
        while True:
            try:
                p = subprocess.Popen(["pactl", "subscribe"], stdout=subprocess.PIPE, text=True, env=ENGLISH)
            except OSError:
                return
            self.watching = True
            for line in p.stdout:
                if "on sink-input #" in line:
                    if "'remove'" not in line:
                        self.ears.wake()
                elif "'change' on server" in line:
                    new = pactl("get-default-sink").strip()
                    if new != sink:
                        sink, level = new, None
                        self.ears.reopen()
                elif "'change' on sink #" in line and self.cfg.getboolean("volume_scale"):
                    out = pactl("get-sink-volume", "@DEFAULT_SINK@")
                    if "%" in out:
                        new = int(out.split("%")[0].split()[-1])
                        if level is not None and new != level:
                            self.sound("volume", new // 7, gap=0.05)
                        level = new
            self.watching = False
            self.ears.wake()
            time.sleep(3)

    # ------------------------------------------------------------ keyboard taps (opt-in, see tapd.py)
    def follow_taps(self):
        import socket
        while os.path.exists(os.path.dirname(TAPS)):
            try:
                with socket.socket(socket.AF_UNIX) as s:
                    s.connect(TAPS)
                    while (data := s.recv(64)):
                        for kind in data:
                            self.on_tap(kind)
            except OSError:
                pass
            time.sleep(5)

    def on_tap(self, kind):
        if self.locked:             # do not play along with a password
            return
        now = time.monotonic()
        if now - self.last_sound.get("tap", 0) > 6:
            self.streak = 0
        if kind == 3:
            if self.streak >= 40:
                self.sound("snap")
                self.wire.cast({"t": "tap", "n": 0, "snap": self.streak})
            else:
                self.wire.cast({"t": "tap", "n": 0})
            self.streak = 0
        else:
            self.streak += 1
            self.wire.cast({"t": "tap", "n": self.streak})
            if self.streak % 100 == 0:
                self.sound("streak")
        if self.cfg.getboolean("tap_sounds"):
            self.sound("tap", kind)
        self.last_sound["tap"] = now

    # ------------------------------------------------------------ now playing
    def np_loop(self):
        from ears import key_label
        while True:
            self.np_dirty.wait(1.0 if self.np and self.np["playing"] else 30)
            changed = self.np_dirty.is_set()
            if changed:
                time.sleep(0.06)                # players send several updates per track change
                self.np_dirty.clear()
            np = self.players.now_playing()
            old = self.np or {}
            if np and (np["title"], np["artist"]) != (old.get("title"), old.get("artist")):
                self.ears.track_changed()
                self.key = None
            if np:
                np["key"] = key_label(self.key)
                np["house"] = np["ours"] and self.juke.track is not None and "key" in self.juke.track
                if changed and np["playing"]:   # not every poll: the player may be a phone
                    self.ears.wake()
            self.np = np
            if changed or np:
                self.wire.cast({"t": "np", "np": np})

    def send_library(self, client=None):
        msg = {"t": "lib", "mpv": self.juke.available, "shuffle": self.juke.shuffle,
               "tracks": [[t["title"], t["artist"], t["len"]] for t in self.juke.queue()[:5000]]}
        client.send(msg) if client else self.wire.cast(msg)

    # ------------------------------------------------------------ messages from the desktop
    def on_message(self, client, m):
        c = m.get("c")
        if c == "snd":
            self.sound(str(m.get("n")), int(m.get("i", 0)), gap=0.02)
        elif c == "pluck":
            self.pluck(m.get("s", 0), m.get("v", 0.5), bool(m.get("loud")))
        elif c == "hello":
            client.frames = bool(m.get("frames"))
            self.on_clients()
            client.send({"t": "np", "np": self.np})
            client.send({"t": "cfg", "mute": self.mixer.muted})
        elif c == "player":
            self.control(str(m.get("do")), float(m.get("pos", 0)))
        elif c == "lib":
            self.send_library(client)
            if m.get("rescan"):
                self.lib.scan()
        elif c == "track":
            i = int(m.get("i", -1))
            track = self.lib.tracks[i] if 0 <= i < len(self.lib.tracks) else self.house
            self.players.control("pause") if not (self.np or {}).get("ours", True) else None
            threading.Thread(target=self.juke.play, args=(track,), daemon=True).start()
        elif c == "run":
            threading.Thread(target=self.launch, args=(str(m.get("what")),), daemon=True).start()
        elif c == "shuffle":
            self.juke.shuffle = bool(m.get("on"))
        elif c == "mute":
            self.set_mute(bool(m.get("on")))
        elif c == "winddown":
            threading.Thread(target=self.juke.wind_down, daemon=True).start()
            self.sound("goodbye")

    def launch(self, what):
        """Main-menu entries. kstart puts the app in its own systemd scope, not in ours."""
        try:
            if what == "apps":
                Gio.bus_get_sync(Gio.BusType.SESSION).call_sync(
                    "org.kde.plasmashell", "/PlasmaShell", "org.kde.PlasmaShell", "activateLauncherMenu",
                    None, None, 0, 3000, None)
                return
            app = {"files": lambda: Gio.AppInfo.get_default_for_type("inode/directory", False),
                   "web": lambda: Gio.AppInfo.get_default_for_uri_scheme("https")
                   or Gio.AppInfo.get_default_for_type("text/html", False)}.get(what)
            app = app() if app else None
            desktop = app.get_id() if app else {"settings": "systemsettings.desktop",
                                                "files": "org.kde.dolphin.desktop"}.get(what)
            if not desktop or subprocess.run(["kstart", "--application", desktop[:-8]], timeout=10,
                                             stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL).returncode:
                self.sound("error")
        except (GLib.Error, OSError, subprocess.TimeoutExpired):
            self.sound("error")

    def control(self, what, pos=0.0):
        if not self.players.control(what, pos) and what in ("toggle", "next"):
            threading.Thread(target=self.juke.next, daemon=True).start()

    def set_mute(self, on):
        self.mixer.muted = on
        self.save("mute", "yes" if on else "no")
        self.wire.cast({"t": "cfg", "mute": on})

    def save(self, key, value):
        self.cfg[key] = value
        own = configparser.ConfigParser(inline_comment_prefixes=("#",))
        try:
            own.read(self.cfgfile)
        except configparser.Error:
            return                      # leave a file we cannot read alone
        if not own.has_section("band"):
            own.add_section("band")
        own["band"][key] = value
        with open(self.cfgfile, "w") as f:
            own.write(f)

    # ------------------------------------------------------------ D-Bus (widgets, KWin script and CLI)
    def on_call(self, _c, _s, _p, _i, method, args, inv):
        a = args.unpack()
        out = None
        if method == "Next":
            return self.wire.next(inv, *a)      # answered later
        if method == "Sound":
            # windows restoring at login should not all shout at once
            if self.cfg.getboolean("window_sounds") and time.monotonic() - self.started > 8:
                threading.Thread(target=self.sound, args=(a[0], a[1], 0.07), daemon=True).start()
        elif method == "Control":
            self.control({"play": "toggle"}.get(a[0], a[0]))
        elif method == "Mute":
            self.set_mute(a[0])
        elif method == "Volume":
            self.mixer.volume = max(0, min(100, a[0])) / 100
            self.save("volume", str(int(self.mixer.volume * 100)))
            self.sound("select")
        elif method == "Send":
            self.wire.take(*a)
        elif method == "Status":
            clock = self.ears.an.clock
            out = GLib.Variant("(s)", (json.dumps({
                "now_playing": self.np, "bpm": round(clock.bpm, 1), "key": (self.np or {}).get("key", ""),
                "songs": len(self.lib.tracks), "muted": self.mixer.muted, "clients": len(self.wire.clients),
                "taps": os.path.exists(TAPS)}, ensure_ascii=False, indent=2),))
        inv.return_value(out)


def ctl(argv):
    what = argv[0]
    call = {"mute": ("Mute", GLib.Variant("(b)", (True,))), "unmute": ("Mute", GLib.Variant("(b)", (False,))),
            "status": ("Status", None)}.get(what)
    if what == "volume" and len(argv) > 1 and argv[1].isdigit():
        call = ("Volume", GLib.Variant("(i)", (int(argv[1]),)))
    elif what in ("play", "pause", "next", "prev"):
        call = ("Control", GLib.Variant("(s)", (what,)))
    if not call:
        sys.exit(__doc__.split("Otherwise:")[1].rstrip())
    try:
        r = Gio.bus_get_sync(Gio.BusType.SESSION).call_sync(BUS, "/org/plectrum/Band", BUS, *call, None, 0, 3000, None)
        if what == "status":
            print(r.unpack()[0])
    except GLib.Error as e:
        sys.exit(f"plectrum is not running ({e.message.split(': ')[-1]}). Try: systemctl --user start plectrum-band")


if __name__ == "__main__":
    if len(sys.argv) > 1:
        ctl(sys.argv[1:])
    else:
        Band().run()
