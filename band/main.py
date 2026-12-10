#!/usr/bin/env python3
"""plectrum: the band behind the desktop.

Run without arguments it is the daemon (started by plectrum-band.service). Otherwise:

    plectrum play | pause | next | prev      control whatever is playing
    plectrum mute | unmute                   desktop sounds off / on
    plectrum volume 0-100                    loudness of desktop sounds
    plectrum skins                           the osu! skins it can find
    plectrum skin NAME | FILE.osk | random   change the skin ("plectrum skin default" goes back)
    plectrum status
"""
import configparser
import json
import os
import queue
import shutil
import signal
import subprocess
import sys
import threading
import time
import traceback

import gi

gi.require_version("Gio", "2.0")
from gi.repository import Gio, GLib  # noqa: E402

HOME = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
if os.path.isdir(os.path.join(HOME, "env", "bin")):      # NixOS: mpv, pactl and the rest come from what install.sh built with Nix
    os.environ["PATH"] = os.path.join(HOME, "env", "bin") + os.pathsep + os.environ.get("PATH", "")
CONF = os.path.join(os.environ.get("XDG_CONFIG_HOME") or os.path.expanduser("~/.config"), "plectrum")
RUNTIME = os.path.join(os.environ.get("XDG_RUNTIME_DIR") or f"/run/user/{os.getuid()}", "plectrum")
STATE = os.path.join(os.environ.get("XDG_STATE_HOME") or os.path.expanduser("~/.local/state"), "plectrum")
OSD_NOTE = os.path.join(STATE, "volume-osd")
STATS = os.path.join(STATE, "stats.json")
SCREENS = os.path.join(STATE, "screens.json")     # the screens that got a slim panel, so one you removed stays removed
TAPS = "/run/plectrum-taps/sock"
BUS = "org.plectrum.Band"
XML = f"""<node><interface name="{BUS}">
<method name="Sound"><arg type="s" direction="in"/><arg type="i" direction="in"/></method>
<method name="Control"><arg type="s" direction="in"/></method>
<method name="Mute"><arg type="b" direction="in"/></method>
<method name="Volume"><arg type="i" direction="in"/></method>
<method name="Skin"/>
<method name="Status"><arg type="s" direction="out"/></method>
<method name="Next"><arg type="s" direction="in"/><arg type="b" direction="in"/><arg type="s" direction="out"/></method>
<method name="Send"><arg type="s" direction="in"/><arg type="s" direction="in"/></method>
<method name="Focus"><arg type="s" direction="in"/></method>
<method name="Pointer"><arg type="s" direction="in"/></method>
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
    "skins": "",                # extra folders with osu! skins, separated by ;
    "skin_cursor": "yes",       # let the skin change the pointer too
    "shell_sounds": "yes",      # zsh: combo-break and combo sounds (read by shell/plectrum.zsh)
    "other_apps": "yes",        # the song list also shows osu!'s songs, other music apps' folders, Spotify and what other players played
}

SKIN_GAIN = 1.5
ENGLISH = dict(os.environ, LC_ALL="C")


def kconfig(how, key, value=""):
    """[General] of plasmaparc, the settings of KDE's sound applet and its popups."""
    args = {"read": ["kreadconfig6"], "write": ["kwriteconfig6", "--notify"], "delete": ["kwriteconfig6", "--notify", "--delete"]}[how]
    args += ["--file", "plasmaparc", "--group", "General", "--key", key] + ([value] if how == "write" else [])
    try:
        return subprocess.run(args, capture_output=True, text=True, timeout=3).stdout
    except (OSError, subprocess.TimeoutExpired):
        return ""


def pactl(*args):
    try:
        return subprocess.run(["pactl", *args], capture_output=True, text=True, timeout=3, env=ENGLISH).stdout
    except (OSError, subprocess.TimeoutExpired):
        return ""


class Band:
    def __init__(self):
        from ears import Ears
        from jukebox import Jukebox
        from library import Library
        from mixer import Mixer
        from players import Players
        from synth import Instrument
        from wire import Wire

        os.makedirs(RUNTIME, mode=0o700, exist_ok=True)
        self.cfgfile = os.path.join(CONF, "band.conf")
        self.cfg = self.read_config()

        self.inst = Instrument()
        self.mixer = Mixer(self.cfg.getfloat("volume") / 100)
        self.mixer.muted = self.cfg.getboolean("mute")
        self.started = time.monotonic()
        self.last_sound = {}
        self.key = None
        self.streak = 0
        self.look, self.samples = None, {}
        self.skin_lock = threading.Lock()
        self.load_look()
        self.locked = False
        self.np = None
        self.np_dirty = threading.Event()
        self.master = None              # the speakers' volume, see read_master
        self.vol_lock = threading.Lock()
        self.wide = (None, False)        # (path, is_beatmap)
        self.osd_lock, self.osd_timer = threading.Lock(), None
        self.art_wants = queue.LifoQueue()
        self.charts = {}                # path -> what its osu! beatmaps say (library.chart), or None
        self.chart = None               # that, for the song our player is playing
        self.offset = None              # the song's position is monotonic() + offset while it plays
        self.stats = self.read_stats()
        self.since = self.session_start()

        house = os.path.join(HOME, "music", "Open Tuning.opus")
        self.house = {"path": house, "title": "Open Tuning", "artist": "Plectrum",
                      "album": "Plectrum", "len": 107, "key": (9, "minor")} if os.path.exists(house) else None
        music = GLib.get_user_special_dir(GLib.UserDirectory.DIRECTORY_MUSIC) or os.path.expanduser("~/Music")
        folders = [f for f in dict.fromkeys([music] + self.cfg["music"].split(";")) if f.strip()]
        if os.path.realpath(music) == os.path.realpath(os.path.expanduser("~")):    # unset xdg dir means $HOME
            folders = folders[1:]
        folders = [(f.strip(), "Music") for f in folders]
        self.others = self.cfg.getboolean("other_apps")
        if self.others:
            from sources import folders as other_folders
            folders += other_folders()
        self.lib = Library(folders, self.send_library)
        from sources import Heard, SpotifyRecent
        self.heard, self.last_heard = Heard(), None
        self.spotify = SpotifyRecent(self.send_library)
        self.listed = ([], [])                  # what the song list was last sent: (ours, elsewhere)
        self.juke = Jukebox(self.lib, self.house, self.cfg.getfloat("music_volume"), RUNTIME)
        self.players = Players(self.np_dirty.set, self.on_other_player)
        self.watching = False           # pactl tells us when an app starts or stops playing
        self.ears = Ears(self.on_frame, self.on_key, lambda: self.mixer.busy,
                         lambda: not self.watching or "Corked: no" in pactl("list", "sink-inputs"))
        self.wire = Wire(self.on_message, self.on_clients)
        from board import Board
        self.board = Board(os.path.join(STATE, "apps.json"), lambda: self.wire.cast(self.board.message()))
        self.pointer = ""               # the screen the pointer is on, as KWin names it
        self.panel_lock = threading.Lock()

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
        self.unhush_osd()           # left hushed by a Plectrum that stopped in between
        for t in (self.mixer, self.ears, self.wire):
            t.start()
        for fn in (self.inst.warm, self.np_loop, self.follow_audio, self.follow_taps, self.art_worker, self.follow_chart, self.count_time, self.board.run):
            threading.Thread(target=fn, daemon=True, name=fn.__name__).start()
        self.lib.scan()
        self.greet()
        loop = GLib.MainLoop()
        for s in (signal.SIGTERM, signal.SIGINT):
            signal.signal(s, lambda *_: loop.quit())
        loop.run()
        self.unhush_osd()
        self.farewell()
        self.juke.quit()

    def farewell(self):
        """The session is ending, however it was left (our leave screen, KDE's menus, a restart): see you next time!
        Only Plectrum restarting, or the leave screen having said it already, keeps it quiet. The line is played by a
        separate little unit, so that the session can end (and the next one start) without waiting for us."""
        if self.mixer.muted or time.monotonic() - self.last_sound.get("goodbye", -99) < 30:
            return
        try:       # we are stopped before the session target, so look at what systemd is about to do
            jobs = subprocess.run(["systemctl", "--user", "list-jobs", "--no-legend", "--plain"],
                                  capture_output=True, text=True, timeout=2, env=ENGLISH).stdout
        except (OSError, subprocess.TimeoutExpired):
            return
        state = next((ln.split()[1] for ln in jobs.splitlines() if len(ln.split()) > 2 and ln.split()[2] == "stop"
                      and ln.split()[1] in ("graphical-session.target", "plasma-workspace.target", "exit.target", "shutdown.target")), None)
        if not state:
            return
        import numpy as np
        import wave
        line = self.samples.get("goodbye")
        if line is None:
            line, gain = self.inst.sound("goodbye"), 1.0
        else:
            gain = SKIN_GAIN
        if line is None or not len(line):
            return
        path = os.path.join(RUNTIME, "goodbye.wav")
        try:
            with wave.open(path, "wb") as w:
                w.setnchannels(2); w.setsampwidth(2); w.setframerate(48000)
                w.writeframes((np.clip(line * gain * self.mixer.volume * 0.34, -1, 1) * 32767).astype("<i2").tobytes())
            # systemd-run looks programs up in systemd's own PATH, which on NixOS lacks paplay: give it the whole path
            subprocess.Popen(["systemd-run", "--user", "--collect", "--quiet", "--", shutil.which("paplay") or "paplay", "--property=media.role=event", path],
                             stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            print(f"Session ending ({state}): see you next time", file=sys.stderr, flush=True)
        except (OSError, ValueError) as e:
            print(f"No goodbye: {e}", file=sys.stderr)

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
                if "welcome" not in self.samples:       # a skin's own welcome is usually spoken already
                    time.sleep(0.55)
                    self.sound("hello")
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
        own = self.samples.get(f"{name}{arg}", self.samples.get(name))
        if own is None:
            self.mixer.play(self.inst.sound(name, arg))
        elif len(own):                          # an empty file in a skin means silence
            self.mixer.play(own, SKIN_GAIN)

    # ------------------------------------------------------------ skins
    def load_look(self):
        """Pick up what skin.py built. Widgets get the same file."""
        import numpy as np
        try:
            with open(os.path.join(HOME, "look.json")) as f:
                look = json.load(f)
            with np.load(os.path.join(look["dir"], "sounds.npz")) as z:
                self.samples = {k: z[k].astype(np.float32) / 32767 for k in z.files}
            self.look = look
        except (OSError, ValueError, KeyError) as e:
            print(f"No skin: {e}", file=sys.stderr)

    def skins(self):
        """The picker's list. Reading a few hundred skins takes a moment, so it happens elsewhere."""
        r = subprocess.run([sys.executable, os.path.join(HOME, "band", "skin.py"), "list"], capture_output=True, text=True)
        try:
            self.wire.cast({"t": "skins", "list": json.loads(r.stdout)})
        except ValueError:
            print(r.stderr, file=sys.stderr)

    def use_skin(self, what):
        """what: an id from the list, "random", or the path of an .osk that was dropped on the desktop"""
        if not self.skin_lock.acquire(blocking=False):
            return
        try:
            self.wire.cast({"t": "skinning", "on": True})
            r = subprocess.run(["bash", os.path.join(HOME, "apply.sh"), "--skin", what], capture_output=True, text=True, stdin=subprocess.DEVNULL)
            if r.returncode:
                self.sound("error")
                self.wire.cast({"t": "skinning", "on": False, "error": (r.stderr.strip().splitlines() or ["That did not work"])[-1][-200:]})
            else:
                self.wire.cast({"t": "skinning", "on": False})
                self.skins()
        finally:
            self.skin_lock.release()

    # ------------------------------------------------------------ listening
    def on_clients(self):
        watched = not self.locked and any(c.frames for c in self.wire.clients)
        (self.ears.wanted.set if watched else self.ears.wanted.clear)()

    def on_lock(self, locked):
        self.locked, self.streak = locked, 0
        self.board.pause(locked)
        self.on_clients()

    def on_frame(self, f):
        if f is None:
            self.wire.cast({"t": "f", "q": 1}, frames=True)
            return
        out = {"t": "f", "m": None if f["m"] is None else (f["m"] * 255).astype(int).tolist(), "p": int(f["p"] * 100),
               "e": min(100, int(f["e"] * 100)), "b": -1 if f["b"] is None else int(f["b"] * 1000), "s": round(self.ears.an.clock.bpm, 1)}
        chart, offset = self.chart, self.offset
        if chart and offset is not None and chart["timing"]:
            out.update(self.beat_at((time.monotonic() + offset + 0.03) * 1000, chart))     # 30 ms early, as ears does: drawing takes time
        self.wire.cast(out, frames=True)

    @staticmethod
    def beat_at(ms, chart):
        """Where an osu! song is in its beat at `ms`: phase (b, in thousandths), beat in the bar (n of a), tempo and kiai (k)."""
        from bisect import bisect_right
        timing = chart["timing"]
        at = max(0, bisect_right(timing, [ms, float("inf")]) - 1)
        start, length, meter = timing[at]
        beats = (ms - start) / length
        k = bisect_right(chart["kiai"], [ms, True]) - 1
        return {"b": int(beats % 1 * 1000), "n": int(beats // 1) % meter, "a": meter, "s": round(60000 / length, 1),
                "k": 1 if k >= 0 and chart["kiai"][k][1] else 0, "l": round(length)}

    def chart_of(self, path):
        from library import chart
        if path not in self.charts:
            if len(self.charts) > 300:
                self.charts.clear()
            try:
                self.charts[path] = chart(path)
            except Exception:       # a broken .osu file is no reason to stop
                self.charts[path] = None
        return self.charts[path]

    def follow_chart(self):
        """While our player plays an osu! song, keep a clock of where it is, so the desktop beats exactly on the map's beat."""
        while True:
            try:
                time.sleep(self.chart_step())
            except Exception:       # whatever goes wrong, the beat falls back to listening
                traceback.print_exc()
                self.chart = self.offset = None
                time.sleep(5)

    def chart_step(self):
        track = self.juke.track if self.juke.status == "Playing" else None
        chart = self.chart_of(track["path"]) if track and "key" not in track else None
        if not (chart and chart["timing"]):
            self.chart = self.offset = None
            return 1
        pos, now = self.juke.position(), time.monotonic()
        if pos:
            off = pos - now
            # mpv's answer wobbles by a few ms: smooth it, but follow a seek or a new song at once
            self.offset = off if self.chart is not chart or self.offset is None or abs(off - self.offset) > 0.08 \
                else self.offset + (off - self.offset) * 0.25
            self.chart = chart
        return 0.4

    def on_key(self, key):
        ours = self.juke.track if (self.np or {}).get("ours") else None
        self.key = key = (ours or {}).get("key") or key
        self.inst.set_key(*key)
        self.np_dirty.set()

    def read_master(self):
        """The speakers' volume in percent and whether they are muted, as the desktop's volume meter shows them."""
        out, mute = pactl("get-sink-volume", "@DEFAULT_SINK@"), pactl("get-sink-mute", "@DEFAULT_SINK@")
        if "%" not in out:
            return None
        return {"t": "vol", "master": int(out.split("%")[0].split()[-1]), "off": "yes" in mute.lower()}

    def set_master(self, percent):
        self.hush_osd()
        pactl("set-sink-volume", "@DEFAULT_SINK@", f"{percent}%")
        if percent > 0:
            pactl("set-sink-mute", "@DEFAULT_SINK@", "0")

    def hush_osd(self):
        """KDE shows its own volume popup for every change, ours too (and one for muting). While the desktop's meters are up it would show
        the same number twice, so its setting is off until the scrolling stops, then back as it was. A note in
        ~/.local/state remembers the old value, should we stop in between."""
        with self.osd_lock:
            if self.osd_timer:
                self.osd_timer.cancel()
            elif not os.path.exists(OSD_NOTE):
                was = {k: kconfig("read", k).strip() for k in ("VolumeOsd", "MuteOsd")}
                os.makedirs(os.path.dirname(OSD_NOTE), exist_ok=True)
                with open(OSD_NOTE, "w") as f:
                    json.dump(was, f)
                for k in was:
                    kconfig("write", k, "false")
            self.osd_timer = threading.Timer(1.5, self.unhush_osd)
            self.osd_timer.daemon = True
            self.osd_timer.start()

    def unhush_osd(self):
        with self.osd_lock:
            self.osd_timer = None
            try:
                with open(OSD_NOTE) as f:
                    was = json.load(f)
            except (OSError, ValueError):
                return
            for k, v in was.items():
                kconfig("write", k, v) if v else kconfig("delete", k)
            os.remove(OSD_NOTE)

    def set_music(self, percent):
        """The music: the player that is playing, ours or another app's."""
        name, _p = self.players.active()
        if name:
            self.players.set_volume(name, percent / 100)
        if not name or name.endswith(".plectrum"):
            self.juke.set_volume(percent)
            self.save("music_volume", str(percent))
        self.sound("volume", percent // 7, gap=0.05)

    def follow_audio(self):
        """Re-attach when the default output changes; play a scale when its volume does."""
        sink, level = pactl("get-default-sink").strip(), None
        self.master = self.read_master()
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
                        self.master = self.read_master()
                        if self.master:
                            self.wire.cast(self.master)
                elif "'change' on sink #" in line:
                    now = self.read_master()
                    if now and now != self.master:
                        self.master = now
                        self.wire.cast(now)
                        if level is not None and now["master"] != level and self.cfg.getboolean("volume_scale"):
                            self.sound("volume", now["master"] // 7, gap=0.05)
                    level = now["master"] if now else level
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
                if np["playing"] and np["title"]:
                    self.stats["plays"] = self.stats.get("plays", 0) + 1
                    self.save_stats()
            if np and np["playing"] and not np["ours"] and self.others and (np["name"], np["title"], np["artist"]) != self.last_heard:
                self.last_heard = (np["name"], np["title"], np["artist"])
                self.heard.add(np, self.players.app(np["name"]))
            if np:
                np["key"] = key_label(self.key)
                np["house"] = np["ours"] and self.juke.track is not None and "key" in self.juke.track
                np["wide"] = np["ours"] and self.is_beatmap(self.juke.track)
                if changed and np["playing"]:   # not every poll: the player may be a phone
                    self.ears.wake()
            ours = (np or {}).get("ours"), (np or {}).get("title")
            self.np = np
            if changed or np:
                self.wire.cast({"t": "np", "np": np})
            if changed and ours != getattr(self, "np_was", None):
                self.np_was = ours
                self.wire.cast(self.next_message())

    def is_beatmap(self, track):
        """Is this a song from an osu! beatmap with a background? That picture fills the screen, a cover would not."""
        from library import beatmap_bg
        path = (track or {}).get("path")
        if path and self.wide[0] != path:
            self.wide = (path, bool(beatmap_bg(os.path.dirname(path))))
        return bool(path) and self.wide[1]

    def on_other_player(self, name):
        """Spotify, a browser tab...: our own music makes way."""
        if self.juke.status == "Playing":
            threading.Thread(target=self.juke.step_aside, daemon=True, name="step-aside").start()

    # ------------------------------------------------------------ the player card on the desktop
    @staticmethod
    def read_stats():
        try:
            with open(STATS) as f:
                s = json.load(f)
            return s if isinstance(s, dict) else {}
        except (OSError, ValueError):
            return {}

    def save_stats(self):
        os.makedirs(STATE, exist_ok=True)
        with open(STATS + ".tmp", "w") as f:
            json.dump(self.stats, f)
        os.replace(STATS + ".tmp", STATS)
        self.wire.cast(self.stats_message())

    def stats_message(self):
        return {"t": "stats", "minutes": int(self.stats.get("minutes", 0)), "plays": int(self.stats.get("plays", 0)),
                "songs": len(self.lib.tracks), "since": self.since}

    @staticmethod
    def session_start():
        """When this login began, in seconds since 1970: when KDE's session manager (or KWin) started. Else when we did."""
        try:
            with open("/proc/uptime") as f:
                up = float(f.read().split()[0])
            for name in ("ksmserver", "kwin_wayland", "kwin_x11", "plasmashell"):
                pids = subprocess.run(["pgrep", "-o", "-u", str(os.getuid()), "-x", name], capture_output=True, text=True, timeout=3).stdout.split()
                if pids:
                    with open(f"/proc/{pids[0]}/stat") as f:
                        ticks = int(f.read().rsplit(")", 1)[1].split()[19])      # field 22: start, in ticks after boot
                    return int(time.time() - (up - ticks / os.sysconf("SC_CLK_TCK")))
        except (OSError, ValueError, IndexError, subprocess.TimeoutExpired):
            pass
        return int(time.time())

    def count_time(self):
        """Minutes spent at this desktop (not on the lock screen), for the level on the player card."""
        while True:
            time.sleep(60)
            if not self.locked:
                self.stats["minutes"] = self.stats.get("minutes", 0) + 1
                self.save_stats()

    def send_library(self, client=None):
        ours = self.juke.queue()[:5000]
        away = (self.heard.items + self.spotify.items) if self.others else []
        self.listed = (ours, away)
        msg = {"t": "lib", "mpv": self.juke.available, "shuffle": self.juke.shuffle,
               "tracks": [[t["title"], t["artist"], t["len"], t.get("src") or "Music"] for t in ours],
               "away": [[a["title"], a["artist"], a["app"], a["art"], a["icon"], a["when"]] for a in away]}
        client.send(msg) if client else (self.wire.cast(msg), self.wire.cast(self.stats_message()), self.wire.cast(self.next_message()))

    def next_message(self):
        """Up next in Plectrum's own player, for the song select on a second screen."""
        return {"t": "next", "list": [[t["title"], t["artist"], t["len"], t.get("src") or "Music"] for t in self.juke.upcoming()]}

    def side_panel(self, screen, name):
        """A slim panel (that screen's windows and the clock) on a screen other than the main one, once per screen:
        a panel you remove stays removed. --keep-panel leaves panels alone altogether."""
        if screen < 1 or os.path.exists(os.path.join(HOME, "keep-panel")):
            return
        name = name or str(screen)
        with self.panel_lock:
            try:
                with open(SCREENS) as f:
                    made = json.load(f)
                made = made if isinstance(made, list) else []
            except (OSError, ValueError):
                made = []
            if name in made:
                return
            js = ("var s = %d; if (!panels().some(function (p) { return p.screen == s; })) {"
                  " var p = new Panel; p.screen = s; p.location = 'top'; p.height = 2 * Math.floor(gridUnit * 1.8 / 2); p.floating = false;"
                  " var t = p.addWidget('org.kde.plasma.icontasks'); t.currentConfigGroup = ['General'];"
                  " t.writeConfig('showOnlyCurrentScreen', true); t.writeConfig('launchers', []);"
                  " p.addWidget('org.kde.plasma.panelspacer'); p.addWidget('org.plectrum.clock'); }" % screen)
            try:
                Gio.bus_get_sync(Gio.BusType.SESSION).call_sync("org.kde.plasmashell", "/PlasmaShell", "org.kde.PlasmaShell", "evaluateScript",
                                                                GLib.Variant("(s)", (js,)), None, 0, 10000, None)
            except GLib.Error as e:
                print(f"Could not add a panel to screen {screen}: {e.message}", file=sys.stderr)
                return
            os.makedirs(STATE, exist_ok=True)
            with open(SCREENS, "w") as f:
                json.dump(made + [name], f)

    def art_worker(self):
        """Pictures for the song list, one at a time and the newest wish first, so the rows on screen come before those scrolled past."""
        from library import art_for, beatmap_bg
        from urllib.parse import quote
        while True:
            client, i, track = self.art_wants.get()
            try:
                bg = beatmap_bg(os.path.dirname(track["path"]))
                art = bg or art_for(track["path"])
                ch = self.chart_of(track["path"]) if bg else None
            except Exception:       # one odd file must not end the pictures for good
                bg = art = ch = None
            msg = {"t": "art", "i": i, "art": "file://" + quote(art) if art else "", "wide": bool(bg)}
            if ch:
                msg["map"] = {"by": ch["by"], "bpm": ch["bpm"], "source": ch["source"],
                              "maps": [[m["v"], m["mode"], m["cs"], m["hp"], m["od"], m["ar"], m["n"]] for m in ch["maps"][:16]]}
            client.send(msg)

    def set_volume(self, which, v):
        with self.vol_lock:          # in the order they were asked for
            {"master": self.set_master, "music": self.set_music, "effects": lambda v: self.setting("volume", min(100, v)),
             "mute": lambda _v: (self.hush_osd(), pactl("set-sink-mute", "@DEFAULT_SINK@", "toggle"))}[which](v)

    def play_elsewhere(self, item):
        """Back to the app it came from: Spotify by its link, a web page in the browser, a file right here."""
        from library import describe
        from sources import _uri_path
        uri, url = item.get("uri") or "", item.get("url") or ""
        if url.startswith("file://") and os.path.exists(_uri_path(url)):
            self.juke.play(describe(_uri_path(url)))
        elif uri.startswith("spotify:"):
            name = self.players.find("spotify")
            if not name:
                subprocess.Popen(["xdg-open", uri], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
                for _ in range(60):             # Spotify takes its time to start
                    time.sleep(0.5)
                    name = self.players.find("spotify")
                    if name:
                        time.sleep(2)
                        break
            if not name:
                self.sound("error")
                return
            for _ in range(3):                  # a Spotify that just woke up may not listen the first time
                self.players.open_uri(name, uri)
                time.sleep(2)
                if self.players.status(name) == "Playing":
                    break
            self.players.use(name)
        elif url.startswith(("http://", "https://")):
            subprocess.Popen(["xdg-open", url], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        else:
            self.sound("error")

    # ------------------------------------------------------------ messages from the desktop
    def on_message(self, client, m):
        c = m.get("c")
        if c == "snd":
            self.sound(str(m.get("n")), int(m.get("i", 0)), gap=0.02)
        elif c == "skins":
            threading.Thread(target=self.skins, daemon=True).start()
        elif c == "skin":
            threading.Thread(target=self.use_skin, args=(str(m.get("id")),), daemon=True).start()
        elif c == "skinfolder":
            folder = os.path.join(HOME, "skins")
            os.makedirs(folder, exist_ok=True)
            subprocess.Popen(["xdg-open", folder], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        elif c == "set":
            self.setting(str(m.get("k")), m.get("v"))
        elif c == "hello":
            client.frames = bool(m.get("frames"))
            self.on_clients()
            client.send({"t": "np", "np": self.np})
            client.send({"t": "look", "look": self.look})
            client.send(self.config_message())
            client.send(self.stats_message())
            client.send(self.next_message())
            if self.pointer:
                client.send({"t": "pointer", "screen": self.pointer})
            if self.master:
                client.send(self.master)
        elif c == "player":
            self.control(str(m.get("do")), float(m.get("pos", 0)))
        elif c == "use":
            self.players.use(str(m.get("name")))
        elif c == "lib":
            self.send_library(client)
            if m.get("rescan"):
                self.lib.scan()
                if self.others:
                    self.spotify.refresh()
        elif c == "away":
            j, away = int(m.get("j", -1)), self.listed[1]
            if 0 <= j < len(away):
                threading.Thread(target=self.play_elsewhere, args=(away[j],), daemon=True).start()
        elif c == "track":
            i, ours = int(m.get("i", -1)), self.listed[0]
            track = ours[i] if 0 <= i < len(ours) else self.house
            self.players.control("pause") if not (self.np or {}).get("ours", True) else None
            threading.Thread(target=self.play_from_list, args=(track,), daemon=True).start()
        elif c == "run":
            threading.Thread(target=self.launch, args=(str(m.get("what")),), daemon=True).start()
        elif c == "shuffle":
            self.juke.shuffle = bool(m.get("on"))
            self.juke.lined = []
            self.wire.cast(self.next_message())
        elif c == "mute":
            self.set_mute(bool(m.get("on")))
        elif c == "vol":            # the volume meters on the desktop
            which, v = str(m.get("k")), max(0, min(150, int(m.get("v", 0))))
            if which in ("master", "music", "effects", "mute"):
                threading.Thread(target=self.set_volume, args=(which, v), daemon=True).start()
        elif c == "art":            # the picture of a song in the list, when it is picked
            i, ours = int(m.get("i", -1)), self.listed[0]
            if 0 <= i < len(ours):
                self.art_wants.put((client, i, ours[i]))
        elif c == "board":          # the leaderboard on a second screen asks for its rows
            client.send(self.board.message())
        elif c == "open":           # a row of that leaderboard: start the app again
            app = str(m.get("app", ""))
            if app and all(ch.isalnum() or ch in "._-" for ch in app):
                subprocess.Popen(["kstart", "--application", app], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
                self.sound("launch")
        elif c == "dim":            # a menu or the leave screen is up on one screen: the others dim
            self.wire.cast({"t": "dim", "on": bool(m.get("on")), "screen": str(m.get("screen", ""))})
        elif c == "clock":          # the main screen's triangle clock, so the triangles on every screen move as one
            self.wire.cast({"t": "clock", "v": float(m.get("v", 0)), "from": str(m.get("screen", ""))})
        elif c == "panel":          # a stage on another screen: give it a slim panel
            threading.Thread(target=self.side_panel, args=(int(m.get("screen", 0)), str(m.get("name", ""))), daemon=True).start()
        elif c == "song":           # the song was dragged onto another screen: that one shows it
            self.wire.cast({"t": "song", "screen": str(m.get("screen", ""))})
        elif c == "winddown":
            threading.Thread(target=self.juke.wind_down, daemon=True).start()
            self.sound("goodbye")

    def play_from_list(self, track):
        """As in osu!'s song select, a song from a beatmap starts where its mapper set the preview."""
        chart = self.chart_of(track["path"]) if track and "key" not in track else None
        self.offset = None
        self.juke.play(track, start=chart["preview"] / 1000 if chart and chart["preview"] > 0 else 0)

    def launch(self, what):
        """Main-menu entries. kstart puts the app in its own systemd scope, not in ours."""
        try:
            if what == "apps":
                Gio.bus_get_sync(Gio.BusType.SESSION).call_sync(
                    "org.kde.plasmashell", "/PlasmaShell", "org.kde.PlasmaShell", "activateLauncherMenu",
                    None, None, 0, 3000, None)
                return
            if what == "users":         # the player card: your picture and name live here
                subprocess.Popen(["kstart", "--", "systemsettings", "kcm_users"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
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
        if not self.players.control(what, pos) and what in ("toggle", "next", "play"):
            threading.Thread(target=self.juke.next, daemon=True).start()

    def set_mute(self, on):
        self.mixer.muted = on
        self.save("mute", "yes" if on else "no")
        self.wire.cast(self.config_message())

    def config_message(self):
        return {"t": "cfg", "mute": self.mixer.muted, "volume": round(self.mixer.volume * 100), "skin_cursor": self.cfg.getboolean("skin_cursor"),
                "window_sounds": self.cfg.getboolean("window_sounds"), "volume_scale": self.cfg.getboolean("volume_scale"), "welcome": self.cfg.getboolean("welcome")}

    def setting(self, key, value):
        """From the settings panel on the desktop."""
        if key == "volume":
            self.mixer.volume = max(0, min(100, int(value))) / 100
            self.save("volume", str(int(value)))
            self.sound("volume", int(value) // 8, gap=0.06)
        elif key in ("skin_cursor", "window_sounds", "volume_scale", "welcome"):
            self.save(key, "yes" if value else "no")
            if key == "skin_cursor":
                subprocess.run(["bash", os.path.join(HOME, "apply.sh"), "--cursor-only"], stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        self.wire.cast(self.config_message())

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
        os.makedirs(CONF, exist_ok=True)
        with open(self.cfgfile, "w") as f:
            own.write(f)

    # ------------------------------------------------------------ D-Bus (widgets, KWin script and CLI)
    def on_call(self, _c, _s, _p, _i, method, args, inv):
        a = args.unpack()
        out = None
        if method == "Next":
            return self.wire.next(inv, *a)      # answered later
        if method == "Sound":
            # windows restoring at login should not all shout at once; the shell's combo sounds (shell/plectrum.zsh) have their own setting
            if a[0] in ("snap", "streak") or self.cfg.getboolean("window_sounds") and time.monotonic() - self.started > 8:
                threading.Thread(target=self.sound, args=(a[0], a[1], 0.07), daemon=True).start()
        elif method == "Control":
            self.control({"play": "toggle"}.get(a[0], a[0]))
        elif method == "Mute":
            self.set_mute(a[0])
        elif method == "Volume":
            self.mixer.volume = max(0, min(100, a[0])) / 100
            self.save("volume", str(int(self.mixer.volume * 100)))
            self.sound("select")
        elif method == "Skin":
            self.load_look()
            self.wire.cast({"t": "look", "look": self.look})
        elif method == "Send":
            self.wire.take(*a)
        elif method == "Focus":         # from the KWin script: the id of the app now in front
            self.board.focus(a[0])
        elif method == "Pointer":       # from the KWin script: the pointer went to another screen
            self.pointer = a[0]
            self.wire.cast({"t": "pointer", "screen": a[0]})
        elif method == "Status":
            clock = self.ears.an.clock
            out = GLib.Variant("(s)", (json.dumps({
                "now_playing": self.np, "bpm": round(clock.bpm, 1), "key": (self.np or {}).get("key", ""),
                "songs": len(self.lib.tracks), "muted": self.mixer.muted, "clients": len(self.wire.clients), "skin": (self.look or {}).get("name"),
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
