"""Plays your music folder through mpv, and shows up as a normal media player (media keys,
lock screen and Plasma's own media controls all work)."""
import json
import os
import random
import shutil
import socket
import subprocess
import threading
import time
from urllib.parse import quote

from gi.repository import Gio, GLib

from library import art_for

NAME = "org.mpris.MediaPlayer2.plectrum"
XML = """<node><interface name="org.mpris.MediaPlayer2">
<method name="Raise"/><method name="Quit"/>
<property name="CanQuit" type="b" access="read"/><property name="CanRaise" type="b" access="read"/>
<property name="HasTrackList" type="b" access="read"/><property name="Identity" type="s" access="read"/>
<property name="DesktopEntry" type="s" access="read"/>
<property name="SupportedUriSchemes" type="as" access="read"/><property name="SupportedMimeTypes" type="as" access="read"/>
</interface><interface name="org.mpris.MediaPlayer2.Player">
<method name="Next"/><method name="Previous"/><method name="Pause"/><method name="PlayPause"/><method name="Stop"/><method name="Play"/>
<method name="Seek"><arg type="x" direction="in"/></method>
<method name="SetPosition"><arg type="o" direction="in"/><arg type="x" direction="in"/></method>
<method name="OpenUri"><arg type="s" direction="in"/></method>
<signal name="Seeked"><arg type="x"/></signal>
<property name="PlaybackStatus" type="s" access="read"/><property name="LoopStatus" type="s" access="readwrite"/>
<property name="Rate" type="d" access="readwrite"/><property name="Shuffle" type="b" access="readwrite"/>
<property name="Metadata" type="a{sv}" access="read"/><property name="Volume" type="d" access="readwrite"/>
<property name="Position" type="x" access="read"/><property name="MinimumRate" type="d" access="read"/>
<property name="MaximumRate" type="d" access="read"/><property name="CanGoNext" type="b" access="read"/>
<property name="CanGoPrevious" type="b" access="read"/><property name="CanPlay" type="b" access="read"/>
<property name="CanPause" type="b" access="read"/><property name="CanSeek" type="b" access="read"/>
<property name="CanControl" type="b" access="read"/></interface></node>"""
PLAYER = "org.mpris.MediaPlayer2.Player"


class Mpv:
    """A tiny JSON-IPC client for one mpv process."""

    def __init__(self, sock_path, volume, on_event):
        self.path, self.on_event = sock_path, on_event
        self.sock, self.lock = None, threading.Lock()
        self.replies, self.serial = {}, 0
        try:
            os.unlink(sock_path)
        except OSError:
            pass
        self.proc = subprocess.Popen(
            ["mpv", "--idle=yes", "--no-config", "--no-video", "--audio-display=no", "--no-terminal", "--ytdl=no",
             "--load-scripts=no", "--audio-client-name=Plectrum jukebox", "--audio-pitch-correction=no",
             f"--volume={volume}", f"--input-ipc-server={sock_path}"],
            stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        for _ in range(100):
            try:
                s = socket.socket(socket.AF_UNIX)
                s.connect(sock_path)
                self.sock = s
                break
            except OSError:
                s.close()
                time.sleep(0.05)
        if not self.sock:
            self.proc.kill()
            raise OSError("mpv did not start")
        threading.Thread(target=self._read, daemon=True, name="mpv").start()

    def _read(self):
        try:
            for line in self.sock.makefile("rb"):
                try:
                    msg = json.loads(line)
                except ValueError:
                    continue
                if "event" in msg:
                    self.on_event(msg)
                elif msg.get("request_id") in self.replies:
                    ev, box = self.replies.pop(msg["request_id"])
                    box.append(msg.get("data"))
                    ev.set()
        except OSError:
            pass
        self.on_event({"event": "gone"})

    def cmd(self, *args):
        with self.lock:
            self.sock.sendall(json.dumps({"command": list(args)}).encode() + b"\n")

    def get(self, prop):
        with self.lock:
            self.serial += 1
            rid, ev, box = self.serial, threading.Event(), []
            self.replies[rid] = (ev, box)
            self.sock.sendall(json.dumps({"command": ["get_property", prop], "request_id": rid}).encode() + b"\n")
        ev.wait(0.5)
        return box[0] if box else None


class Jukebox:
    def __init__(self, library, house_track, volume, runtime):
        self.lib, self.house, self.volume = library, house_track, volume
        self.sockpath = os.path.join(runtime, "mpv.sock")
        self.mpv = None
        self.status, self.track, self.shuffle = "Stopped", None, True
        self.history, self.future, self.broken = [], [], 0
        self.lined = []                 # shuffle's next picks, made early so a second screen can show what comes next
        self.rate = 1.0                 # the Nightcore (1.5) and Daycore (0.75) mods: faster and higher, or slower and lower
        self.lock = threading.RLock()
        self.available = shutil.which("mpv") is not None
        self.bus = Gio.bus_get_sync(Gio.BusType.SESSION)
        for iface in Gio.DBusNodeInfo.new_for_xml(XML).interfaces:
            self.bus.register_object("/org/mpris/MediaPlayer2", iface, self._call, self._get, self._set)
        Gio.bus_own_name_on_connection(self.bus, NAME, Gio.BusNameOwnerFlags.NONE, None, None)

    # ------------------------------------------------------------ playback
    def queue(self):
        return self.lib.tracks or ([self.house] if self.house else [])

    def play(self, track, start=0):
        """start: seconds into the song (an osu! beatmap's preview point)"""
        with self.lock:
            if not self.available or not track:
                return False
            try:
                if not self.mpv or self.mpv.proc.poll() is not None:
                    self.mpv = Mpv(self.sockpath, self.volume, self._event)
                self.mpv.cmd("set_property", "speed", self.rate)
                self.mpv.cmd("set", "start", f"{start:.3f}" if start > 0 else "none")
                self.mpv.cmd("loadfile", track["path"])
                self.mpv.cmd("set_property", "pause", False)
            except OSError:
                return False
            self.track, self.status = track, "Playing"
        self._changed("Metadata", "PlaybackStatus")
        return True

    def toggle(self):
        if self.status == "Stopped" or not self.mpv:
            return self.play(self.track) if self.track else self.next()
        self._pause(self.status == "Playing")

    def _pause(self, on):
        if self.mpv and self.status != "Stopped":
            self.mpv.cmd("set_property", "pause", on)
            self.status = "Paused" if on else "Playing"
            self._changed("PlaybackStatus")

    def next(self):
        q = self.queue()
        if not q:
            return False
        if self.track:
            self.history = (self.history + [self.track])[-200:]
        if self.future:
            return self.play(self.future.pop())
        paths = {t["path"] for t in q}
        while self.lined:
            t = self.lined.pop(0)
            if t["path"] in paths:
                return self.play(t)
        if self.shuffle and len(q) > 2:
            recent = {t["path"] for t in self.history[-min(len(q) // 2, 60):]}
            return self.play(random.choice([t for t in q if t["path"] not in recent] or q))
        at = next((i for i, t in enumerate(q) if self.track and t["path"] == self.track["path"]), -1)
        return self.play(q[(at + 1) % len(q)])

    def upcoming(self, n=4):
        """The next few songs, as next() will play them. With shuffle on they are picked now and kept."""
        with self.lock:
            q = self.queue()
            if not q:
                return []
            paths = {t["path"] for t in q}
            self.lined = [t for t in self.lined if t["path"] in paths]
            out = list(reversed(self.future))
            if self.shuffle and len(q) > 2:
                seen = {t["path"] for t in self.history[-min(len(q) // 2, 60):]} | ({self.track["path"]} if self.track else set())
                while len(out) + len(self.lined) < n:
                    taken = seen | {t["path"] for t in out + self.lined}
                    pool = [t for t in q if t["path"] not in taken]
                    if not pool:
                        break
                    self.lined.append(random.choice(pool))
                return (out + self.lined)[:n]
            self.lined = []
            at = next((i for i, t in enumerate(q) if self.track and t["path"] == self.track["path"]), -1)
            out += [q[(at + k) % len(q)] for k in range(1, min(n, len(q)) + 1)]
            return out[:n]

    def prev(self):
        if self.mpv and (self.position() > 4 or not self.history):
            self.seek(0)
        elif self.history:
            self.future.append(self.track)
            self.play(self.history.pop())

    def position(self):
        return float(self.mpv.get("time-pos") or 0) if self.mpv and self.status != "Stopped" else 0.0

    def seek(self, seconds):
        if self.mpv and self.status != "Stopped":
            self.mpv.cmd("seek", max(0, seconds), "absolute")
            self.bus.emit_signal(None, "/org/mpris/MediaPlayer2", PLAYER, "Seeked",
                                 GLib.Variant("(x)", (int(seconds * 1e6),)))

    def wind_down(self, seconds=1.3):
        """Hand on the record: slow to a stop."""
        if self.mpv and self.status == "Playing":
            for i in range(1, 27):
                self.mpv.cmd("set_property", "speed", max(0.05, self.rate * (1 - (i / 26) ** 0.8)))
                self.mpv.cmd("set_property", "volume", self.volume * min(1, 2.2 * (1 - i / 26)))
                time.sleep(seconds / 26)
            self._pause(True)
            self.mpv.cmd("set_property", "speed", self.rate)
            self.mpv.cmd("set_property", "volume", self.volume)

    def set_rate(self, rate):
        self.rate = rate
        if self.mpv and self.status != "Stopped":
            self.mpv.cmd("set_property", "speed", rate)
        self._changed("Rate")

    def step_aside(self, seconds=0.45):
        """Another app started playing: fade out and pause, like any polite player."""
        with self.lock:
            if not (self.mpv and self.status == "Playing"):
                return
            for i in range(1, 10):
                self.mpv.cmd("set_property", "volume", self.volume * (1 - i / 9) ** 2)
                time.sleep(seconds / 9)
            self._pause(True)
            self.mpv.cmd("set_property", "volume", self.volume)

    def quit(self):
        if self.mpv:
            self.mpv.proc.terminate()

    def _event(self, msg):
        if msg["event"] == "end-file" and msg.get("reason") in ("eof", "error"):
            self.broken = self.broken + 1 if msg["reason"] == "error" else 0
            if self.broken > 5:                 # a folder full of unplayable files
                self.broken, self.status = 0, "Stopped"
                return self._changed("PlaybackStatus")
            threading.Thread(target=lambda: (time.sleep(1 if self.broken else 0), self.next()), daemon=True).start()
        elif msg["event"] == "file-loaded":
            self.broken = 0
            threading.Thread(target=self._learn_length, daemon=True).start()
        elif msg["event"] == "gone":
            self.mpv = None
            if self.status != "Stopped":
                self.status = "Stopped"
                self._changed("PlaybackStatus")

    def _learn_length(self):
        n = self.mpv and self.mpv.get("duration")
        if n and self.track and abs((self.track.get("len") or 0) - n) > 1:
            self.track = dict(self.track, len=round(n))
            self._changed("Metadata")

    # ------------------------------------------------------------ MPRIS
    def _metadata(self):
        t = self.track
        if not t:
            return {}
        md = {"mpris:trackid": GLib.Variant("o", "/org/plectrum/track/%d" % (abs(hash(t["path"])) % 10 ** 9)),
              "mpris:length": GLib.Variant("x", int((t.get("len") or 0) * 1e6)),
              "xesam:title": GLib.Variant("s", t["title"]), "xesam:album": GLib.Variant("s", t.get("album") or ""),
              "xesam:artist": GLib.Variant("as", [t["artist"]] if t["artist"] else []),
              "xesam:url": GLib.Variant("s", "file://" + quote(t["path"]))}
        art = art_for(t["path"])
        if art:
            md["mpris:artUrl"] = GLib.Variant("s", "file://" + quote(art))
        return md

    def _prop(self, name):
        v = GLib.Variant
        some = bool(self.queue()) and self.available
        table = {"Identity": lambda: v("s", "Plectrum jukebox"), "DesktopEntry": lambda: v("s", "plectrum"),
                 "CanQuit": lambda: v("b", False), "CanRaise": lambda: v("b", False),
                 "HasTrackList": lambda: v("b", False), "SupportedUriSchemes": lambda: v("as", ["file"]),
                 "SupportedMimeTypes": lambda: v("as", ["audio/mpeg", "audio/flac", "audio/ogg"]),
                 "PlaybackStatus": lambda: v("s", self.status), "LoopStatus": lambda: v("s", "Playlist"),
                 "Rate": lambda: v("d", self.rate), "MinimumRate": lambda: v("d", self.rate), "MaximumRate": lambda: v("d", self.rate),
                 "Shuffle": lambda: v("b", self.shuffle), "Metadata": lambda: v("a{sv}", self._metadata()),
                 "Volume": lambda: v("d", self.volume / 100), "Position": lambda: v("x", int(self.position() * 1e6)),
                 "CanControl": lambda: v("b", True)}
        return table[name]() if name in table else v("b", some)

    def _get(self, _c, _s, _p, _i, name):
        return self._prop(name)

    def _set(self, _c, _s, _p, _i, name, value):
        if name == "Shuffle":
            self.shuffle = value.unpack()
        elif name == "Volume":
            self.set_volume(value.unpack() * 100)
        self._changed(name)
        return True

    def set_volume(self, percent):
        self.volume = max(0, min(100, percent))
        if self.mpv:
            self.mpv.cmd("set_property", "volume", self.volume)

    def _changed(self, *names):
        def emit():
            body = {n: self._prop(n) for n in names + ("CanPlay", "CanGoNext")}
            self.bus.emit_signal(None, "/org/mpris/MediaPlayer2", "org.freedesktop.DBus.Properties",
                                 "PropertiesChanged", GLib.Variant("(sa{sv}as)", (PLAYER, body, [])))
        GLib.idle_add(emit)

    def _call(self, _c, _s, _p, _i, method, args, inv):
        a = args.unpack()
        do = {"Next": self.next, "Previous": self.prev, "Pause": lambda: self._pause(True),
              "Play": lambda: self.status != "Playing" and self.toggle(), "PlayPause": self.toggle,
              "Stop": lambda: self._pause(True), "Seek": lambda: self.seek(self.position() + a[0] / 1e6),
              "SetPosition": lambda: self.seek(a[1] / 1e6)}.get(method)
        if do:
            threading.Thread(target=do, daemon=True).start()
        inv.return_value(None)
