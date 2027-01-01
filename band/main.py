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
import errno
import json
import os
import queue
import re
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

import osd  # noqa: E402
import shapes  # noqa: E402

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
<method name="Windows"><arg type="s" direction="in"/><arg type="s" direction="out"/></method>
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
    "accent": "",               # rrggbb, without the # (band.conf reads # as a comment): your own accent colour instead of the skin's
    "cursor_size": "0",         # 24, 32, 48, 64 or 96; 0 leaves KDE's size
    "cursor_spin": "skin",      # skin, spin or still: whether the skin's pointer turns
    "cursor_middle": "yes",     # the skin's cursormiddle on top of its cursor
    "trail": "skin",            # on the desktop: skin, smoke, puffs (the skin's smoke), comet, combo or off
    "trail_length": "5",        # 1-10
    "clicks": "ring",           # where you click the desktop: ring, hit (the skin's 300), light or off
    "mods": "",                 # HD, FL, NC, DC, RX, HR, EZ, DT, AP, separated by commas
    "autopilot": "daily",       # with the Autopilot mod: a new skin every login, every day, or one for the day and one for the night
    "day_skin": "",
    "night_skin": "",
    "favourites_only": "no",    # autopilot picks only from your favourite skins
    "panel": "slim",            # slim, floating or toolbar
    "watch_downloads": "yes",   # offer to wear a skin that lands in Downloads (or osu!lazer's exports)
    "vis_circle": "yes",        # the main screen: bars round the circle while music plays
    "vis_colours": "combo",     # their colours: combo, accent or picture (the song's)
    "vis_strength": "normal",   # calm, normal or wild
    "update_check": "yes",      # ask GitHub at login whether there is a newer Plectrum
    "task_style": "circles",    # the taskbar: circles, slider, plates or icons
    "task_size": "normal",      # its icons: small, normal or large
    "task_titles": "auto",      # window titles: all, active (only the window in front) or off; auto = all with plates, off with the others
    "task_colours": "combo",    # combo, accent, or app (each app's own colour, from its icon)
    "task_align": "start",      # start, or centre: in the middle of the screen
    "task_preview": "pictures", # when you point at an app: pictures, names or off
    "task_middle": "new",       # middle click: new (another window), close or off
    "task_wheel": "yes",        # the wheel goes from window to window
    "task_peek": "yes",         # pointing at a preview shows where that window is
    "task_beat": "yes",         # move to the music
    "task_numbers": "no",       # show the numbers for Meta+1 to Meta+9
    "task_group": "yes",        # an app's windows under one icon
    "task_desktop": "yes",      # only the windows of the virtual desktop you are on
    "fly": "yes",               # a minimised window flies into its circle in the taskbar, and back out of it
    "glide": "yes",             # going to another virtual desktop: windows glide past one after another
    "grow": "yes",              # popups and menus grow out of what you clicked
    "snap_zone": "yes",         # dragging a window to an edge shows where it will land (from the next login on)
    "wave": "yes",              # a new skin spreads over the desktop in a ring
    "switcher": "yes",          # Alt+Tab is a song select with your windows
    "overview": "yes",          # Meta+W: every window as a beatmap card
    "osd": "yes",               # volume, brightness and keys: Plectrum's own popups instead of KDE's
    "toasts": "yes",            # notifications fly in from the right (the history and Do Not Disturb stay KDE's)
    "results": "yes",           # logging out shows the results of the day first
    "break_time": "no",         # after an hour without a pause: break time, as in a long map
    "break_after": "60",        # minutes at the computer until then
    "break_length": "5",        # and how many minutes it lasts
    "lock": "yes",              # the lock screen: every key you type is a hit circle
    "app_style": "no",          # KDE's apps in osu!lazer's shapes (needs KDE's Union style, Plasma 6.7 or newer)
}
MODS = ("HD", "FL", "NC", "DC", "RX", "HR", "EZ", "DT", "AP")
CHOICES = {"cursor_spin": ("skin", "spin", "still"), "trail": ("skin", "smoke", "puffs", "comet", "combo", "off"), "clicks": ("ring", "hit", "light", "off"),
           "autopilot": ("login", "daily", "daynight"), "panel": ("slim", "floating", "toolbar"),
           "break_after": ("30", "45", "60", "90", "120"), "break_length": ("1", "3", "5", "10"),
           "vis_colours": ("combo", "accent", "picture"), "vis_strength": ("calm", "normal", "wild"),
           "task_style": ("circles", "slider", "plates", "icons"), "task_size": ("small", "normal", "large"), "task_titles": ("auto", "off", "active", "all"),
           "task_colours": ("combo", "accent", "app"), "task_align": ("start", "centre"), "task_preview": ("pictures", "names", "off"), "task_middle": ("new", "close", "off")}
SWITCHES = ("skin_cursor", "window_sounds", "volume_scale", "welcome", "cursor_middle", "watch_downloads", "favourites_only", "vis_circle", "update_check",
            "task_wheel", "task_peek", "task_beat", "task_numbers", "task_group", "task_desktop",
            "fly", "glide", "grow", "snap_zone", "wave", "switcher", "overview", "osd", "toasts", "results", "break_time", "lock", "app_style")
KDE_SIDE = ("fly", "glide", "grow", "snap_zone", "switcher", "overview", "osd", "lock", "app_style")       # the switches apply.sh --prefs has to do something for
# what the settings may change on another screen (that screen's own plasmoid settings), and the values each may take
SCREEN_KEYS = {
    "role": lambda v: v in ("main", "songs", "board", "visualiser", "results", "clock", "playing", "calm"),
    "vis": lambda v: v in ("bars", "ring", "wave", "fountain", "mania", "judge"),
    "visCount": lambda v: isinstance(v, (int, float)) and 8 <= v <= 200,
    "visHeight": lambda v: isinstance(v, (int, float)) and 0.1 <= v <= 0.9,
    "visMirror": lambda v: isinstance(v, bool),
    "visColour": lambda v: v in ("combo", "accent", "picture"),
    "visStrength": lambda v: v in ("calm", "normal", "wild"),
    "visDim": lambda v: isinstance(v, (int, float)) and 0 <= v <= 0.95,
    "visBlur": lambda v: isinstance(v, (int, float)) and 0 <= v <= 1,
    "maniaKeys": lambda v: v in (4, 7),
    "screenSkin": lambda v: v == "" or v == "default" or (isinstance(v, str) and len(v) == 10 and all(ch in "0123456789abcdef" for ch in v)),
    "layout": lambda v: v == "{}",
}
# where to find skins, opened in the browser: the official skinning forum and the osu! wiki's page about skins
BROWSE = {"forum": "https://osu.ppy.sh/community/forums/15", "wiki": "https://osu.ppy.sh/wiki/en/Skinning"}
SKIN_PY = os.path.join(HOME, "band", "skin.py")

SKIN_GAIN = 1.5
# what the sound settings list: event -> (its name there, the sounds it stands for)
EVENTS = {
    "hover": ("Pointing at things", ["hover"]), "rowhover": ("Scrolling through lists", ["rowhover"]), "select": ("Choosing", ["select", "button"]),
    "back": ("Going back", ["back"]), "open": ("Opening a menu", ["open"]), "launch": ("Starting an app", ["launch"]), "error": ("Something went wrong", ["error"]),
    "winopen": ("A window opens", ["winopen"]), "winclose": ("A window closes", ["winclose"]), "minimise": ("Minimising", ["minimise"]),
    "restore": ("Bringing a window back", ["restore", "maximise"]), "slide": ("Changing desktop", ["slide"]), "volume": ("Changing the volume", ["volume"]),
    "snap": ("A combo breaks", ["snap"]), "streak": ("A big combo", ["streak"]), "welcome": ("Logging in", ["welcome"]), "goodbye": ("Leaving", ["goodbye"]),
    "menuclick": ("The main menu's buttons", [f"menuclick{i}" for i in range(6)] + [f"menuhover{i}" for i in range(6)]),
}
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
        self.cfg_lock = threading.RLock()       # settings are saved from more than one thread
        self.folders_lock = threading.Lock()
        self.cfg = self.read_config()

        self.inst = Instrument()
        self.mixer = Mixer(self.cfg.getfloat("volume") / 100)
        self.mixer.muted = self.cfg.getboolean("mute")
        self.mods = [m for m in (x.strip().upper() for x in self.cfg["mods"].split(",")) if m in MODS]
        self.trying = None              # (the skin to go back to, its timer) while a skin is tried on
        self.exported = set()           # .osk files we wrote into Downloads: the watcher leaves them alone
        self.prefs_lock = threading.Lock()
        self.pals = {}                  # cover picture -> its colours, for the visualiser
        self.screens = {}               # screen number -> (the widget there, what it shows and how), for the settings
        self.started = time.monotonic()
        self.last_sound = {}
        self.key = None
        self.streak = 0
        self.look, self.samples = None, {}
        self.skin_lock = threading.Lock()
        from worn import Worn
        self.worn = Worn()              # for the loading and the lock screen
        self.clocks = {"h12": False, "own": False}      # how the desktop shows the time, and whether it leaves the wallpaper to KDE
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
        if os.path.realpath(music) == os.path.realpath(os.path.expanduser("~")):    # unset xdg dir means $HOME
            music = ""
        self.music, self.their_folders = music, []
        self.others = self.cfg.getboolean("other_apps")
        if self.others:
            from sources import folders as other_folders
            self.their_folders = other_folders()
        self.lib = Library(self.song_folders(), self.send_library, self.tell_folders)
        from sources import Heard, SpotifyRecent
        self.heard, self.last_heard = Heard(), None
        self.spotify = SpotifyRecent(self.send_library)
        self.listed = ([], [])                  # what the song list was last sent: (ours, elsewhere)
        self.juke = Jukebox(self.lib, self.house, self.cfg.getfloat("music_volume"), RUNTIME)
        self.juke.rate = self.mod_rate()
        self.players = Players(self.np_dirty.set, self.on_other_player)
        self.watching = False           # pactl tells us when an app starts or stops playing
        self.ears = Ears(self.on_frame, self.on_key, lambda: self.mixer.busy,
                         lambda: not self.watching or "Corked: no" in pactl("list", "sink-inputs"))
        self.bar = False               # is a taskbar of ours running?
        self.wire = Wire(self.on_message, self.on_clients)
        from board import Board
        self.board = Board(os.path.join(STATE, "apps.json"), lambda: self.wire.cast(self.board.message()))
        from update import Updates
        self.updates = Updates(HOME, lambda: self.cfg.getboolean("update_check"), self.wire.cast)
        from rest import Rest
        self.rest = Rest(self.wire.cast, lambda: (self.cfg.getboolean("break_time"), *(int(self.cfg[k] if self.cfg[k] in CHOICES[k] else DEFAULTS[k]) for k in ("break_after", "break_length"))))
        self.popups = osd.Popups(STATE, os.path.join(HOME, "undo.tsv"), self.wire.cast, lambda: self.cfg.getboolean("osd"), lambda: self.cfg.getboolean("glide"))
        self.pointer = ""               # the screen the pointer is on, as KWin names it
        self.panel_lock = threading.Lock()

        bus = Gio.bus_get_sync(Gio.BusType.SESSION)
        bus.register_object("/org/plectrum/Band", Gio.DBusNodeInfo.new_for_xml(XML).interfaces[0], self.on_call)
        from leave import Prompt
        self.prompt = Prompt(bus, self.wire.cast, lambda: self.cfg.getboolean("results"))
        from taskbar import Taskbar
        self.taskbar = Taskbar(bus, self.wire.cast)
        bus.signal_subscribe(None, "org.freedesktop.ScreenSaver", "ActiveChanged", None, None, 0,
                             lambda *a: self.on_lock(a[5].unpack()[0]))
        Gio.bus_own_name_on_connection(bus, BUS, Gio.BusNameOwnerFlags.NONE, None, None)

    def read_config(self):
        """A typo in band.conf must not silence the desktop."""
        cp = configparser.ConfigParser(interpolation=None, inline_comment_prefixes=("#",))     # a % is a %: folders may have one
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
        for fn in (self.inst.warm, self.np_loop, self.follow_audio, self.follow_taps, self.art_worker, self.follow_chart, self.count_time, self.board.run,
                   self.watch_skins, self.follow_shell, self.updates.at_login, self.popups.run):
            threading.Thread(target=fn, daemon=True, name=fn.__name__).start()
        self.lib.scan()
        if self.cfg.getboolean("app_style") and shapes.stale():
            self.apply_prefs()
        self.greet()
        loop = GLib.MainLoop()
        for s in (signal.SIGTERM, signal.SIGINT):
            signal.signal(s, lambda *_: loop.quit())
        loop.run()
        self.unhush_osd()
        jobs = self.jobs()
        self.popups.leave(jobs)
        self.farewell(jobs)
        self.juke.quit()

    @staticmethod
    def jobs():
        """What systemd is about to do, as (unit, what). We are stopped before the session target, so its end shows here."""
        try:
            out = subprocess.run(["systemctl", "--user", "list-jobs", "--no-legend", "--plain"],
                                 capture_output=True, text=True, timeout=2, env=ENGLISH).stdout
        except (OSError, subprocess.TimeoutExpired):
            return []
        return [(ln.split()[1], ln.split()[2]) for ln in out.splitlines() if len(ln.split()) > 2]

    def farewell(self, jobs):
        """The session is ending, however it was left (our leave screen, KDE's menus, a restart): see you next time!
        Only Plectrum restarting, or the leave screen having said it already, keeps it quiet. The line is played by a
        separate little unit, so that the session can end (and the next one start) without waiting for us."""
        if self.mixer.muted or time.monotonic() - self.last_sound.get("goodbye", -99) < 30:
            return
        state = next((unit for unit, what in jobs if what == "stop" and unit in osd.ENDS), None)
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
            time.sleep(1.5)
            self.autopilot(login=True)
            if play:
                time.sleep(0.7)
                name, p = self.players.active()
                if not (p and p["props"].get("PlaybackStatus") == "Playing"):
                    self.juke.play(self.house) if not os.path.exists(first) else self.juke.next()
                open(first, "w").close()
        threading.Thread(target=later, daemon=True).start()

    # ------------------------------------------------------------ sounds
    def sound(self, name, arg=0, gap=0.0, force=False):
        if "RX" in self.mods and not force:         # the Relax mod: a quiet desktop
            return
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
        self.wear()

    def wear(self):
        self.worn.tell(look=self.look, set={"lock": self.cfg.getboolean("lock"), "relax": "RX" in self.mods, **self.clocks})

    def skins(self):
        """The picker's list. Reading a few hundred skins takes a moment, so it happens elsewhere."""
        r = subprocess.run([sys.executable, os.path.join(HOME, "band", "skin.py"), "list"], capture_output=True, text=True)
        try:
            self.wire.cast({"t": "skins", "list": json.loads(r.stdout)})
        except ValueError:
            print(r.stderr, file=sys.stderr)
        self.wire.cast(self.mix_message())

    def use_skin(self, what, text="Changing skin…"):
        """what: an id from the list, "random", or the path of an .osk that was dropped on the desktop. True if it worked."""
        if not self.skin_lock.acquire(timeout=60):
            return False
        try:
            self.wire.cast({"t": "skinning", "on": True, "text": text})
            r = subprocess.run(["bash", os.path.join(HOME, "apply.sh"), "--skin", what], capture_output=True, text=True, stdin=subprocess.DEVNULL)
            if r.returncode:
                self.sound("error")
                self.wire.cast({"t": "skinning", "on": False, "error": (r.stderr.strip().splitlines() or ["That did not work"])[-1][-200:]})
                return False
            self.wire.cast({"t": "skinning", "on": False})
            self.skins()
            return True
        finally:
            self.skin_lock.release()

    def rebuild(self):
        """The same skin again, after a change to the mix, the accent, the pointer or Hard Rock."""
        threading.Thread(target=self.use_skin, args=((self.look or {}).get("id") or "default", "Updating the look…"), daemon=True).start()

    def apply_prefs(self):
        """KDE's side of the settings: pointer size, panel, and the mods that change KDE (HD, FL, EZ, DT)."""
        def go():
            subprocess.run(["bash", os.path.join(HOME, "apply.sh"), "--prefs"], stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            self.popups.due.set()
        threading.Thread(target=go, daemon=True).start()

    def has_bar(self):
        return any(getattr(c, "bar", False) for c in self.wire.clients)

    def tell_bar(self):
        """A taskbar came or went, which changes what the settings show."""
        on = self.has_bar()
        if on != self.bar:
            self.bar = on
            self.wire.cast({"t": "bar", "on": on})

    def take_bar(self, client):
        """Plectrum's taskbar in the place of KDE's. Plasma restarts for it, so there is only something to say if it did not work."""
        r = subprocess.run(["bash", os.path.join(HOME, "apply.sh"), "--taskbar"], capture_output=True, text=True, stdin=subprocess.DEVNULL)
        if r.returncode:
            client.send({"t": "bar", "on": False, "error": (r.stderr.strip().splitlines() or ["That did not work"])[-1]})

    # ------------------------------------------------------------ trying a skin on, and new ones arriving
    def try_on(self, sid, secs=30):
        """Wear a skin for half a minute; it goes back unless you keep it."""
        back = self.trying[0] if self.trying else (self.look or {}).get("id") or "default"
        if self.trying:
            self.trying[1].cancel()
            self.trying = None
        if not self.use_skin(sid, "Trying it on…"):
            return
        t = threading.Timer(secs, self.untry)
        t.daemon = True
        self.trying = (back, t)
        t.start()
        self.wire.cast({"t": "tryon", "on": True, "secs": secs, "name": (self.look or {}).get("name", "")})

    def untry(self, keep=False):
        tried, self.trying = self.trying, None
        if not tried:
            return
        tried[1].cancel()
        self.wire.cast({"t": "tryon", "on": False, "kept": keep})
        if not keep:
            self.use_skin(tried[0], "Back to your skin…")

    def notify(self, title, body, actions=()):
        """A desktop notification (over D-Bus, no notify-send needed); with actions, waits and returns the one picked (or "")."""
        try:
            bus = Gio.bus_get_sync(Gio.BusType.SESSION)
        except GLib.Error:
            return ""
        seen, done = [], threading.Event()

        def heard(conn, sender, path, iface, signal, params, *_):
            seen.append((signal, params.unpack()))
            done.set()
        subs = [bus.signal_subscribe(None, "org.freedesktop.Notifications", sig, "/org/freedesktop/Notifications", None, Gio.DBusSignalFlags.NONE, heard)
                for sig in ("ActionInvoked", "NotificationClosed")] if actions else []
        try:
            r = bus.call_sync("org.freedesktop.Notifications", "/org/freedesktop/Notifications", "org.freedesktop.Notifications", "Notify",
                              GLib.Variant("(susssasa{sv}i)", ("Plectrum", 0, "plectrum", title, body, [x for k, label in actions for x in (k, label)], {}, 25000)),
                              GLib.VariantType("(u)"), Gio.DBusCallFlags.NONE, 5000, None)
            nid = r.unpack()[0]
            end = time.monotonic() + 180
            while actions and time.monotonic() < end:
                for signal, p in seen:
                    if p[0] == nid:
                        return p[1] if signal == "ActionInvoked" else ""
                done.clear()
                done.wait(5)
            return ""
        except GLib.Error as e:
            print(f"No notification: {e.message}", file=sys.stderr)
            return ""
        finally:
            for sub in subs:
                bus.signal_unsubscribe(sub)

    def watch_skins(self):
        """An .osk that lands in Downloads (or in osu!lazer's exports): offer to wear it."""
        dl = GLib.get_user_special_dir(GLib.UserDirectory.DIRECTORY_DOWNLOAD) or os.path.expanduser("~/Downloads")
        data = os.environ.get("XDG_DATA_HOME") or os.path.expanduser("~/.local/share")
        folders = [dl, os.path.join(data, "osu", "exports"), os.path.expanduser("~/.var/app/sh.ppy.osu/data/osu/exports")]
        seen, waiting = None, {}
        while True:
            now = {}
            for d in folders:
                try:
                    for e in os.scandir(d):
                        if e.name.lower().endswith(".osk") and not e.name.startswith(".") and e.is_file():
                            st = e.stat()
                            now[e.path] = (st.st_size, st.st_mtime)
                except OSError:
                    pass
            if seen is None:                # what was there before is not new
                seen = now
            for path, v in now.items():
                if seen.get(path) == v:
                    continue
                if waiting.get(path) == v:  # the same size twice in a row: the download has finished
                    seen[path] = v
                    del waiting[path]
                    if self.cfg.getboolean("watch_downloads") and path not in self.exported:
                        threading.Thread(target=self.new_skin, args=(path,), daemon=True).start()
                else:
                    waiting[path] = v
            time.sleep(3)

    def new_skin(self, path):
        r = subprocess.run([sys.executable, SKIN_PY, "add", path], capture_output=True, text=True, stdin=subprocess.DEVNULL, timeout=120)
        if r.returncode or not r.stdout.split():
            return
        sid = r.stdout.split()[-1]
        try:
            from skin import Skin
            name = Skin(path).name
        except Exception:
            name = os.path.basename(path)
        self.skins()
        self.wire.cast({"t": "newskin", "id": sid, "name": name})
        pick = self.notify(f"New skin: {name}", "It is in your skin list now. Wear it?", (("wear", "Wear it"), ("try", "Try it on")))
        if pick == "wear":
            self.use_skin(sid)
        elif pick == "try":
            self.try_on(sid)

    def fetch(self, client, url):
        self.wire.cast({"t": "fetching", "on": True})
        try:
            r = subprocess.run([sys.executable, SKIN_PY, "fetch", url], capture_output=True, text=True, stdin=subprocess.DEVNULL, timeout=300)
            card = json.loads(r.stdout) if r.returncode == 0 else None
        except (subprocess.TimeoutExpired, ValueError):
            card, r = None, None
        if not card:
            self.sound("error")
            err = (r.stderr.strip().splitlines() or ["That did not work"])[-1][-200:] if r else "The download took too long"
            self.wire.cast({"t": "fetching", "on": False, "error": err})
            return
        self.wire.cast({"t": "fetching", "on": False, "card": card})
        self.skins()

    # ------------------------------------------------------------ the mixer, loadouts and favourites (skins.json, see skin.py)
    def mix_message(self):
        import skin
        p = skin.prefs()
        return {"t": "mix", "parts": p.get("parts") or {}, "sounds": p.get("sounds") or {}, "names": skin.PARTS,
                "loadouts": sorted((p.get("loadouts") or {}).keys(), key=str.lower), "favourites": p.get("favourites") or [],
                "events": EVENTS}

    def edit_prefs(self, change):
        import skin
        with self.prefs_lock:
            p = skin.prefs()
            change(p)
            skin.save_prefs(p)
        self.wire.cast(self.mix_message())

    def loadout(self, do, name):
        import skin
        name = " ".join(str(name).split())[:60]
        if not name:
            return
        if do == "save":
            look = self.look or {}
            self.edit_prefs(lambda p: p.setdefault("loadouts", {}).__setitem__(name, {"base": look.get("id") or "default", "parts": p.get("parts") or {}, "sounds": p.get("sounds") or {}}))
        elif do == "delete":
            self.edit_prefs(lambda p: (p.get("loadouts") or {}).pop(name, None))
        elif do == "use":
            lo = (skin.prefs().get("loadouts") or {}).get(name)
            if lo:
                self.edit_prefs(lambda p: p.update(parts=lo.get("parts") or {}, sounds=lo.get("sounds") or {}))
                self.use_skin(lo.get("base") or "default", "Putting on " + name + "…")
        elif do == "export":
            self.export(name)

    def export(self, name):
        dl = GLib.get_user_special_dir(GLib.UserDirectory.DIRECTORY_DOWNLOAD) or os.path.expanduser("~/Downloads")
        r = subprocess.run([sys.executable, SKIN_PY, "export", name, dl], capture_output=True, text=True, stdin=subprocess.DEVNULL, timeout=180)
        if r.returncode:
            self.sound("error")
            self.wire.cast({"t": "exported", "error": (r.stderr.strip().splitlines() or ["That did not work"])[-1][-200:]})
            return
        path = r.stdout.strip()
        self.exported.add(path)
        self.wire.cast({"t": "exported", "file": os.path.basename(path)})
        self.sound("select")
        threading.Thread(target=self.notify, args=("Skin saved", f"{os.path.basename(path)} is in your Downloads. Open it in osu! to use it there too."), daemon=True).start()

    def preview(self, what):
        """Play a sound for the sound settings: one of the skin's files, Plectrum's own, or what an event plays now."""
        if what.startswith("s:"):
            import skin
            s = skin.sound_skin()
            x = s.sample(what[2:]) if s else None
            if x is not None and len(x):
                self.mixer.play(x, SKIN_GAIN)
        elif what.startswith("plectrum:"):
            self.mixer.play(self.inst.sound(what[9:], 0))
        else:
            self.sound(what, force=True)

    # ------------------------------------------------------------ mods
    def mod_rate(self):
        return 1.5 if "NC" in self.mods else 0.75 if "DC" in self.mods else 1.0

    def set_mods(self, wanted):
        new = []
        for m in wanted if isinstance(wanted, list) else []:
            m = str(m).upper()
            if m in MODS and m not in new:
                for a, b in (("NC", "DC"), ("EZ", "HR")):      # as in osu!, these two pairs cannot go together
                    for x, y in ((a, b), (b, a)):
                        if m == x and y in new:
                            new.remove(y)
                new.append(m)
        changed = set(self.mods) ^ set(new)
        self.mods = new
        self.save("mods", ",".join(new))
        if changed & {"NC", "DC"}:
            self.juke.set_rate(self.mod_rate())
        if changed & {"HD", "FL", "EZ", "DT"}:
            self.apply_prefs()
        if "HR" in changed:
            self.rebuild()
        if "AP" in changed and "AP" in new:
            threading.Thread(target=self.autopilot, kwargs={"now": True}, daemon=True).start()
        self.wear()         # the lock screen reads whether Relax is on
        self.wire.cast(self.config_message())

    def autopilot(self, login=False, now=False):
        """The Autopilot mod: a new skin every login, every day, or one for the day and one for the night."""
        if "AP" not in self.mods:
            return
        path = os.path.join(STATE, "autopilot.json")
        try:
            with open(path) as f:
                st = json.load(f)
            st = st if isinstance(st, dict) else {}
        except (OSError, ValueError):
            st = {}
        mode, today, current = self.cfg["autopilot"], time.strftime("%Y-%m-%d"), (self.look or {}).get("id")
        want = None
        if mode == "daynight":
            period = "day" if 7 <= time.localtime().tm_hour < 19 else "night"
            if period != st.get("period") or now:
                st["period"] = period
                want = self.cfg[period + "_skin"] or None
        elif (mode == "login" and (login or now)) or (mode == "daily" and (st.get("day") != today or now)):
            import random
            import skin
            st["day"] = today
            pool = ["default", *skin.collection()]
            favs = skin.prefs().get("favourites") or []
            if self.cfg.getboolean("favourites_only") and favs:
                pool = [i for i in pool if i in favs]
            want = random.choice([i for i in pool if i != current] or pool)
        os.makedirs(STATE, exist_ok=True)
        with open(path, "w") as f:
            json.dump(st, f)
        if want and want != current:
            self.use_skin(want, "Autopilot is changing your skin…")

    # ------------------------------------------------------------ listening
    def on_clients(self):
        if any(c not in self.wire.clients for c, _ in list(self.screens.values())):
            self.screens = {n: v for n, v in self.screens.items() if v[0] in self.wire.clients}
            self.wire.cast(self.screens_message())
        homes = frozenset(id(c) for c in self.wire.clients if getattr(c, "over", False))
        self.popups.there(homes)
        self.prompt.there(bool(homes))
        watched = any(c.frames and (not self.locked or getattr(c, "greeter", False)) for c in self.wire.clients)
        (self.ears.wanted.set if watched else self.ears.wanted.clear)()
        self.tell_bar()

    def on_lock(self, locked):
        self.locked, self.streak = locked, 0
        self.rest.lock(locked)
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
            out.update(self.beat_at(((time.monotonic() + 0.03) * self.juke.rate + offset) * 1000, chart))     # 30 ms early, as ears does: drawing takes time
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
            off = pos - now * self.juke.rate       # the song's clock runs faster or slower with Nightcore or Daycore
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
                    self.today()["plays"] += 1
                    self.save_stats()
            if np and np["playing"] and not np["ours"] and self.others and (np["name"], np["title"], np["artist"]) != self.last_heard:
                self.last_heard = (np["name"], np["title"], np["artist"])
                self.heard.add(np, self.players.app(np["name"]))
            if np:
                np["key"] = key_label(self.key)
                np["pal"] = self.palette_of(np.get("art") or "")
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
        t = dict(self.today())
        n = t["hits"] + t["misses"]
        return {"t": "stats", "minutes": int(self.stats.get("minutes", 0)), "plays": int(self.stats.get("plays", 0)),
                "songs": len(self.lib.tracks), "since": self.since, "today": t, "accuracy": round(100 * t["hits"] / n, 2) if n else None,
                "grade": self.grade(t["hits"], n)}

    @staticmethod
    def grade(hits, n):
        """The day's grade, as osu! would give it, from the terminal's hits and misses."""
        if not n:
            return ""
        a = hits / n
        return "SS" if a == 1 else "S" if a >= 0.95 else "A" if a >= 0.9 else "B" if a >= 0.8 else "C" if a >= 0.7 else "D"

    def today(self):
        day = time.strftime("%Y-%m-%d")
        days = self.stats.setdefault("days", {})
        if day not in days:
            for old in sorted(days)[:-13]:
                del days[old]
            days[day] = {}
        t = days[day]
        for k in ("minutes", "plays", "hits", "misses", "best"):
            t.setdefault(k, 0)
        return t

    def follow_shell(self):
        """The zsh prompt writes a line per command (shell/plectrum.zsh): hits, misses and the day's best combo, for the results screen."""
        path = os.path.join(RUNTIME, "shell")
        try:
            at = os.path.getsize(path)
        except OSError:
            at = 0
        while True:
            time.sleep(2)
            try:
                size = os.path.getsize(path)
            except OSError:
                at = 0
                continue
            if size < at:
                at = 0
            if size == at:
                continue
            with open(path, "rb") as f:
                f.seek(at)
                data = f.read(min(size - at, 1 << 20))
            at += len(data)
            t = self.today()
            for line in data.decode("ascii", "replace").splitlines():
                w = line.split()
                if w[:1] == ["h"]:
                    t["hits"] += 1
                    if len(w) > 1 and w[1].isdigit():
                        t["best"] = max(t["best"], min(int(w[1]), 10 ** 6))
                elif w[:1] == ["m"]:
                    t["misses"] += 1
            self.save_stats()
            if size > 1 << 20:
                open(path, "w").close()
                at = 0

    def palette_of(self, url):
        """A few strong colours of a cover picture (a file), for the visualiser's "colours of the picture"."""
        if not url.startswith("file://"):
            return []
        if url not in self.pals:
            import colorsys
            from urllib.parse import unquote
            out = []
            try:
                from PIL import Image
                with Image.open(unquote(url[7:])) as im:
                    im.draft("RGB", (160, 160))
                    q = im.convert("RGB").resize((64, 64)).quantize(10).convert("RGB").getcolors(256) or []
                for _, c in sorted(q, key=lambda nc: -nc[0] ** 0.5 * (0.08 + (max(nc[1]) - min(nc[1])) / 255)):
                    h, l, s_ = colorsys.rgb_to_hls(*(v / 255 for v in c))
                    r = colorsys.hls_to_rgb(h, min(max(l, 0.55), 0.8), max(s_, 0.45))
                    hexa = "#%02x%02x%02x" % tuple(round(v * 255) for v in r)
                    if hexa not in out:
                        out.append(hexa)
                    if len(out) == 4:
                        break
            except Exception:       # an odd picture: the skin's colours then
                out = []
            if len(self.pals) > 60:
                self.pals.clear()
            self.pals[url] = out
        return self.pals[url]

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
                self.today()["minutes"] += 1
                self.save_stats()
            for step in (self.autopilot, self.rest.step):
                try:
                    step()
                except Exception:
                    traceback.print_exc()

    def send_library(self, client=None):
        ours = self.juke.queue()
        away = (self.heard.items + self.spotify.items) if self.others else []
        self.listed = (ours, away)
        msg = {"t": "lib", "mpv": self.juke.available, "shuffle": self.juke.shuffle,
               "tracks": [[t["title"], t["artist"], t["len"], t.get("src") or "Music"] for t in ours],
               "away": [[a["title"], a["artist"], a["app"], a["art"], a["icon"], a["when"]] for a in away]}
        client.send(msg) if client else (self.wire.cast(msg), self.wire.cast(self.stats_message()), self.wire.cast(self.next_message()))

    def own_folders(self):
        """The folders with songs that were added to your Music folder, in the settings or in band.conf."""
        return [f for f in dict.fromkeys(f.strip() for f in self.cfg["music"].split(";")) if f]

    def song_folders(self):
        """[(folder, label)] for the library: your Music folder, the ones you added, and those of your other apps."""
        return [(f, "Music") for f in dict.fromkeys([self.music] + self.own_folders()) if f] + self.their_folders

    def tell_folders(self, client=None):
        """Where the songs come from and how many there are, for the settings."""
        with self.folders_lock:         # one at a time, or an older count could arrive last
            client.send(self.folders_message()) if client else self.wire.cast(self.folders_message())

    def folders_message(self):
        own, new = self.own_folders(), {"songs": 0, "there": True, "looking": True}
        return {"t": "folders", "list": [dict(self.lib.state.get(f, new), path=f, src=label, own=label == "Music" and f in own)
                                         for f, label in self.lib.folders]}

    def music_folder(self, client, do, path):
        """Adds a folder with songs, or takes it off the list again. In its own thread: a network drive may take its time to answer."""
        def no(why):
            self.sound("error")
            client.send({"t": "folder", "path": path, "error": why})

        new, spot = path, None
        if do == "add":
            from library import folder_id
            from sources import _uri_path
            new = os.path.expanduser(_uri_path(path))
            new = new.rstrip("/") or new[:1]
            if not os.path.isabs(new):
                return no("Write the whole path, like /mnt/music")
            if re.search(r";|\s#|[\x00-\x1f]", new):       # band.conf would read something else back
                return no("Folders with ; or # in their name do not work")
            try:
                spot = folder_id(new)
            except OSError as e:
                return no({errno.ENOENT: f"There is no folder {new}", errno.ENOTDIR: f"{new} is not a folder",
                           errno.EACCES: f"You may not look in {new}"}.get(e.errno, f"{new}: {e.strerror}"))
        with self.cfg_lock:
            before, own = self.cfg["music"], self.own_folders()
            if do == "add" and any(f and (f == new or self.lib.ids.get(f) == spot) for f in [self.music] + own):
                return no("That folder is in the list already")
            own = own + [new] if do == "add" else [f for f in own if f != new]
            try:
                self.save("music", ";".join(own))
            except OSError as e:
                self.cfg["music"] = before
                return no(f"Cannot save band.conf: {e.strerror}")
            self.lib.look_in(self.song_folders())
        self.tell_folders()
        if do == "add":
            client.send({"t": "folder", "path": path})      # found it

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
                  " var t = p.addWidget('org.plectrum.tasks'); t.currentConfigGroup = ['General'];"
                  " t.writeConfig('onlyScreen', true); t.writeConfig('launchers', []);"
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
        if self.taskbar.on_message(client, m):
            return
        if c == "snd":
            self.sound(str(m.get("n")), int(m.get("i", 0)), gap=0.02)
        elif c == "skins":
            threading.Thread(target=self.skins, daemon=True).start()
        elif c == "skin":
            if self.trying:                     # picking another one while trying one on: that is the one you want
                self.trying[1].cancel()
                self.trying = None
                self.wire.cast({"t": "tryon", "on": False, "kept": True})
            threading.Thread(target=self.use_skin, args=(str(m.get("id")),), daemon=True).start()
        elif c == "tryon":
            threading.Thread(target=self.try_on, args=(str(m.get("id")),), daemon=True).start()
        elif c in ("keep", "untry"):
            threading.Thread(target=self.untry, args=(c == "keep",), daemon=True).start()
        elif c == "fetch":
            threading.Thread(target=self.fetch, args=(client, str(m.get("url", ""))[:2000]), daemon=True).start()
        elif c == "browse":
            url = BROWSE.get(str(m.get("where")))
            if url:
                subprocess.Popen(["xdg-open", url], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        elif c == "break":
            self.rest.on_message(m.get("do"))
        elif c == "bye":                # the results are up, instead of KDE's logout screen
            GLib.idle_add(self.prompt.shown)
        elif c == "over":               # the layer above the windows (Over.qml)
            client.over = True
            self.on_clients()
        elif c == "mix":
            client.send(self.mix_message())
        elif c == "part":
            import skin
            part, sid = str(m.get("part")), str(m.get("id", ""))
            if part in skin.PARTS and (sid in ("", "default") or (len(sid) == 10 and all(ch in "0123456789abcdef" for ch in sid))):
                self.edit_prefs(lambda p: p.setdefault("parts", {}).__setitem__(part, sid) if sid else (p.get("parts") or {}).pop(part, None))
                self.rebuild()
        elif c == "mixreset":
            self.edit_prefs(lambda p: p.update(parts={}, sounds={}))
            self.rebuild()
        elif c == "loadout":
            threading.Thread(target=self.loadout, args=(str(m.get("do")), m.get("name", "")), daemon=True).start()
        elif c == "export":
            threading.Thread(target=self.export, args=(str(m.get("name") or (self.look or {}).get("name") or "Plectrum mix")[:60],), daemon=True).start()
        elif c == "samples":
            def samples(client=client):
                r = subprocess.run([sys.executable, SKIN_PY, "samples"], capture_output=True, text=True, stdin=subprocess.DEVNULL, timeout=60)
                try:
                    client.send({"t": "samples", "list": json.loads(r.stdout)})
                except ValueError:
                    client.send({"t": "samples", "list": []})
            threading.Thread(target=samples, daemon=True).start()
        elif c == "eventsound":
            ev, pick = str(m.get("event")), str(m.get("pick", ""))
            ok = pick in ("", "plectrum", "silent") or (pick.startswith("s:") and 2 < len(pick) < 80 and all(ch.isalnum() or ch in "_-" for ch in pick[2:]))
            if ev in EVENTS and ok:
                def change(p):
                    picks = p.setdefault("sounds", {})
                    for e in EVENTS[ev][1]:
                        picks.pop(e, None) if not pick else picks.__setitem__(e, pick)
                self.edit_prefs(change)
                self.rebuild()
        elif c == "preview":
            threading.Thread(target=self.preview, args=(str(m.get("what", ""))[:80],), daemon=True).start()
        elif c == "fav":
            sid, on = str(m.get("id", "")), bool(m.get("on"))
            if sid == "default" or (len(sid) == 10 and all(ch in "0123456789abcdef" for ch in sid)):
                self.edit_prefs(lambda p: p.__setitem__("favourites", [f for f in (p.get("favourites") or []) if f != sid] + ([sid] if on else [])))
        elif c == "mods":
            self.set_mods(m.get("on"))
        elif c == "screenlook":     # a screen that wears another skin than the desktop
            def screen(client=client, sid=str(m.get("id", ""))):
                r = subprocess.run([sys.executable, SKIN_PY, "screen", sid], capture_output=True, text=True, stdin=subprocess.DEVNULL, timeout=120)
                try:
                    client.send({"t": "screenlook", "id": sid, "look": json.loads(r.stdout)})
                except ValueError:
                    client.send({"t": "screenlook", "id": sid, "look": None})
            if sid := str(m.get("id", "")):
                threading.Thread(target=screen, daemon=True).start()
        elif c == "skinfolder":
            folder = os.path.join(HOME, "skins")
            os.makedirs(folder, exist_ok=True)
            subprocess.Popen(["xdg-open", folder], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        elif c == "set":
            self.setting(str(m.get("k")), m.get("v"))
        elif c == "hello":
            client.frames = bool(m.get("frames"))
            self.on_clients()
            client.send({"t": "hello"})
            client.send({"t": "np", "np": self.np})
            client.send({"t": "look", "look": self.look})
            client.send(self.config_message())
            client.send(self.mix_message())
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
        elif c == "folders":        # the settings show where the songs come from
            self.tell_folders(client)
            if m.get("rescan"):
                self.lib.scan()
        elif c == "folder" and m.get("do") in ("add", "remove"):
            threading.Thread(target=self.music_folder, args=(client, m["do"], str(m.get("path", ""))[:4096]), daemon=True).start()
        elif c == "update":         # the settings: is there a newer Plectrum? (do: look now, or get it)
            if m.get("do") == "get":
                threading.Thread(target=lambda: client.send({"t": "updating", "ok": self.updates.start()}), daemon=True).start()
            else:
                client.send(self.updates.message())
                self.updates.look(now=m.get("do") == "look")
        elif c == "bar":            # do: here (from a taskbar of ours), ask (the settings: is there one?), take (put it in the place of KDE's)
            if m.get("do") == "take":
                threading.Thread(target=self.take_bar, args=(client,), daemon=True).start()
                return
            if m.get("do") == "here":
                client.bar = True
                self.tell_bar()
            else:
                client.send({"t": "bar", "on": self.has_bar()})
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
        elif c == "screen":         # a screen says what it shows and how
            try:
                no = int(m.get("no", -1))
            except (TypeError, ValueError):
                no = -1
            if 0 <= no < 64:
                conf = m.get("conf") if isinstance(m.get("conf"), dict) else {}
                self.screens[no] = (client, {"no": no, "name": str(m.get("name", ""))[:80], "role": str(m.get("role", ""))[:20],
                                             "conf": {k: v for k, v in conf.items() if k in SCREEN_KEYS}})
                self.wire.cast(self.screens_message())
        elif c == "greeter":        # the lock screen: the only one that may still move to the music while it is locked
            client.greeter = True
            self.on_clients()
        elif c == "place":          # where the circle stands on a screen at rest: the lock screen starts and ends there
            self.clocks = {"h12": bool(m.get("h12")), "own": bool(m.get("own"))}
            at = m.get("at")
            if isinstance(at, list) and len(at) == 3 and m.get("name"):
                self.worn.stand(m["name"], *at)
            self.wear()
        elif c == "screens":
            client.send(self.screens_message())
        elif c == "screenset":      # the settings change another screen; that screen applies it to itself
            k, v = str(m.get("k", "")), m.get("v")
            if k in SCREEN_KEYS and SCREEN_KEYS[k](v) and isinstance(m.get("no"), int):
                self.wire.cast({"t": "screenset", "no": m["no"], "k": k, "v": v})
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

    def screens_message(self):
        live = self.wire.clients
        return {"t": "screens", "list": [info for n, (c, info) in sorted(self.screens.items()) if c in live]}

    def config_message(self):
        c = self.cfg
        out = {"t": "cfg", "mute": self.mixer.muted, "volume": round(self.mixer.volume * 100), "mods": self.mods, "trying": bool(self.trying),
               "accent": "#" + c["accent"].lstrip("#").lower() if c["accent"].strip("# ") else "", "cursor_size": int(c.getfloat("cursor_size")), "trail_length": int(c.getfloat("trail_length"))}
        out.update({k: c.getboolean(k) for k in SWITCHES})
        out["union"] = shapes.there()       # the settings say so if KDE has nothing to draw app_style with
        out.update({k: c[k] if c[k] in CHOICES[k] else DEFAULTS[k] for k in CHOICES})
        out.update({k: c[k] for k in ("day_skin", "night_skin")})
        return out

    def setting(self, key, value):
        """From the settings panel on the desktop."""
        if key == "volume":
            self.mixer.volume = max(0, min(100, int(value))) / 100
            self.save("volume", str(int(value)))
            self.sound("volume", int(value) // 8, gap=0.06)
        elif key in SWITCHES:
            self.save(key, "yes" if value else "no")
            if key == "skin_cursor":
                subprocess.run(["bash", os.path.join(HOME, "apply.sh"), "--cursor-only"], stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            elif key == "cursor_middle":
                self.rebuild()
            elif key == "results":
                GLib.idle_add(self.prompt.check)
            elif key in KDE_SIDE:
                self.apply_prefs()
        elif key in CHOICES and value in CHOICES[key]:
            self.save(key, value)
            if key == "cursor_spin":
                self.rebuild()
            elif key == "panel":
                self.apply_prefs()
        elif key == "cursor_size" and str(value) in ("0", "24", "32", "48", "64", "96"):
            self.save(key, str(value))
            self.apply_prefs()
        elif key == "trail_length":
            self.save(key, str(max(1, min(10, int(value)))))
        elif key == "accent" and (value == "" or (isinstance(value, str) and len(value) == 7 and value[0] == "#" and all(ch in "0123456789abcdefABCDEF" for ch in value[1:]))):
            self.save(key, value.lower().lstrip("#"))
            self.rebuild()
        elif key in ("day_skin", "night_skin") and (value in ("", "default") or (isinstance(value, str) and len(value) == 10 and value.isalnum())):
            self.save(key, value)
        self.wire.cast(self.config_message())
        self.wear()

    def save(self, key, value):
        with self.cfg_lock:
            self.cfg[key] = value
            own = configparser.ConfigParser(interpolation=None, inline_comment_prefixes=("#",))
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
        elif method == "Windows":       # from the window switcher and the overview: the skin, and the apps behind these ids
            try:
                apps = [str(a) for a in json.loads(a[0])][:200]
            except (ValueError, TypeError):
                apps = []
            out = GLib.Variant("(s)", (json.dumps({"look": self.look, "apps": self.board.about(apps)}),))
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
