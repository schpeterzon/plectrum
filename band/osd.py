"""The popups for the volume, brightness and other keys, in Plectrum's own look over every window.

Whatever changes such a value asks plasmashell for a popup by calling org.kde.osdService. KDE's popup cannot be themed, so
apply.sh switches it off (plasmarc, [OSD] Enabled), and this listens in on the same calls and tells the desktop what to show.
KDE's comes back by itself when nothing of ours is there to show one, and when Plectrum is stopped while the session goes on (Rice
Studio does that when you pick another look).
"""
import json
import os
import subprocess
import sys
import threading
import time

from gi.repository import Gio, GLib

SERVICE = "org.kde.osdService"
LOOKS = 20          # seconds without a desktop of ours before KDE's popup comes back
RINGS = {"volumeChanged": ("volume", "volume"), "brightnessChanged": ("brightness", "brightness"), "screenBrightnessChanged": ("brightness", "brightness"),
         "keyboardBrightnessChanged": ("keyboard", "backlight")}
SWITCHED = {"touchpadEnabledChanged": "Touchpad", "wifiEnabledChanged": "Wi-Fi", "bluetoothEnabledChanged": "Bluetooth", "wwanEnabledChanged": "Mobile internet",
            "virtualKeyboardEnabledChanged": "On-screen keyboard", "powerManagementInhibitedChanged": "Stay awake"}
PROFILES = {"power-saver": "Power saver", "balanced": "Balanced", "performance": "Performance"}
OFF = ("false", "0", "off", "no")
ENDS = ("graphical-session.target", "plasma-workspace.target", "exit.target", "shutdown.target")      # with one of these in systemd's queue the session ends


def read(key, group="OSD"):
    try:
        return subprocess.run(["kreadconfig6", "--file", "plasmarc", "--group", group, "--key", key], capture_output=True, text=True, timeout=3).stdout.strip()
    except (OSError, subprocess.TimeoutExpired):
        return ""


class Popups:
    def __init__(self, state, undo, cast, wanted, glides):
        self.note = os.path.join(state, "osd.json")     # what plasmarc said since when
        self.undo = undo                # the settings from before Plectrum
        self.cast, self.wanted, self.glides = cast, wanted, glides
        self.homes = frozenset()        # the desktops of ours that can show them
        self.due = threading.Event()
        self.mic = None                 # the last volume of the microphone
        self.quiet = False              # KDE's popup is off, so ours is the only one
        self.live = False               # plasmashell notices changes of the setting while it runs (Plasma 6.8)
        self.bus = None

    def run(self):
        """A thread of the daemon."""
        try:
            version = subprocess.run(["plasmashell", "--version"], capture_output=True, text=True, timeout=10).stdout.split()[-1]
            self.live = tuple(int(x) for x in version.split(".")[:2]) >= (6, 8)
        except (OSError, subprocess.TimeoutExpired, ValueError, IndexError):
            pass
        try:
            self.listen()
        except GLib.Error as e:
            print(f"Cannot follow KDE's popups: {e.message}", file=sys.stderr)
            self.write(True)
            return
        self.check(self.due.wait(LOOKS))
        while True:
            self.due.clear()
            # gone? It may only be plasmashell starting again
            self.check(self.due.wait(None if self.homes or not self.wanted() else LOOKS))

    # ------------------------------------------------------------ whose turn it is
    def check(self, early=False):
        theirs = read("Enabled").lower() not in OFF
        if self.wanted() and theirs == bool(self.homes) and (self.homes or not early):
            theirs = not self.homes
            self.write(theirs)
        self.quiet = not self.effective(theirs)

    def write(self, theirs):
        subprocess.run(["kwriteconfig6", "--notify", "--file", "plasmarc", "--group", "OSD", "--key", "Enabled", "true" if theirs else "false"],
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=5)

    def leave(self, jobs):
        """Plectrum stops. When the session goes on without it, nobody would show a popup any more, so KDE's comes back. Not when Plectrum only
        starts again, nor when the session ends: before 6.8 plasmashell reads the setting at the next login, and ours is back by then."""
        stopped = ("plectrum-band.service", "stop") in jobs and not any(unit in ENDS for unit, _ in jobs)
        if stopped and self.wanted() and read("Enabled").lower() in OFF and not self.never():
            try:
                self.write(True)
                self.effective(True)
            except (OSError, subprocess.TimeoutExpired) as e:
                print(f"KDE's popup stays off: {e}", file=sys.stderr)

    def never(self):
        """KDE's popup was off before Plectrum came (apply.sh noted it)."""
        try:
            with open(self.undo) as f:
                return any(ln.startswith("plasmarc\t[OSD]\tEnabled\t=") and ln.rstrip("\n").split("=", 1)[1].lower() in OFF for ln in f)
        except OSError:
            return False

    def effective(self, theirs):
        """What plasmashell goes by: before 6.8 it reads the setting once, when it starts."""
        if self.live:
            return theirs
        try:
            with open(self.note) as f:
                log = json.load(f)
            log = [log] if isinstance(log, dict) else log       # older notes hold only the last change
            log = [{"theirs": bool(n["theirs"]), "since": float(n["since"])} for n in log]
        except (OSError, ValueError, KeyError, TypeError):
            log = []
        if not log or log[-1]["theirs"] != theirs:
            log = [*log[-9:], {"theirs": theirs, "since": time.time()}]
            with open(self.note, "w") as f:
                json.dump(log, f)
        started = self.shell_started()
        if started is None:
            return theirs
        return next((n["theirs"] for n in reversed(log) if n["since"] <= started), not log[0]["theirs"])

    @staticmethod
    def shell_started():
        try:
            bus = Gio.bus_get_sync(Gio.BusType.SESSION)
            pid = bus.call_sync("org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus", "GetConnectionUnixProcessID",
                                GLib.Variant("(s)", ("org.kde.plasmashell",)), None, 0, 2000, None).unpack()[0]
            with open(f"/proc/{pid}/stat") as f:
                ticks = int(f.read().rsplit(")", 1)[1].split()[19])
            with open("/proc/uptime") as f:
                up = float(f.read().split()[0])
            return time.time() - up + ticks / os.sysconf("SC_CLK_TCK")
        except (GLib.Error, OSError, ValueError, IndexError):
            return None

    def there(self, homes):
        """The desktops that can show popups."""
        if homes != self.homes:
            self.homes = homes
            self.due.set()

    # ------------------------------------------------------------ listening
    def listen(self):
        address = Gio.dbus_address_get_for_bus_sync(Gio.BusType.SESSION, None)
        flags = Gio.DBusConnectionFlags.AUTHENTICATION_CLIENT | Gio.DBusConnectionFlags.MESSAGE_BUS_CONNECTION
        bus = Gio.DBusConnection.new_for_address_sync(address, flags, None, None)
        bus.set_exit_on_close(False)
        bus.add_filter(self.heard)
        bus.call_sync("org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus.Monitoring", "BecomeMonitor",
                      GLib.Variant("(asu)", ([f"type='method_call',interface='{SERVICE}'"], 0)), None, 0, 3000, None)
        self.bus = bus

    def heard(self, _bus, message, incoming, *_):
        """On GDBus's own thread. A monitor must not answer, so a call it hears stops here."""
        if not incoming or message.get_interface() != SERVICE:
            return message
        body = message.get_body()
        GLib.idle_add(self.on_call, message.get_member(), body.unpack() if body else ())
        return None

    def on_call(self, what, args):
        if self.quiet and self.wanted():
            m = self.popup(what, args)
            if m:
                self.cast({"t": "osd", **m})
        return False

    def popup(self, what, a):
        if what in RINGS:
            kind, name = RINGS[what]
            top = a[1] if what == "volumeChanged" and len(a) > 1 else 100
            return {"k": kind, "name": name, "v": max(0, a[0]), "max": max(100, top)}
        if what == "microphoneVolumeChanged":
            v, before = max(0, a[0]), self.mic
            self.mic = v
            if v and before:
                return {"k": "microphone", "name": "microphone", "v": v, "max": 100}
            return {"k": "switch", "name": "Microphone", "text": "on" if v else "muted", "on": v > 0}
        if what == "mediaPlayerVolumeChanged":
            return {"k": "player", "name": str(a[1])[:40], "v": max(0, a[0]), "max": 100}
        if what in SWITCHED:
            return {"k": "switch", "name": SWITCHED[what], "text": "on" if a[0] else "off", "on": bool(a[0])}
        if what == "kbdLayoutChanged":
            return {"k": "text", "name": "Keyboard", "text": a[0]} if read("kbdLayoutChangedEnabled") != "false" else None
        if what == "virtualDesktopChanged":
            return None if self.glides() else {"k": "text", "name": "Desktop", "text": a[0]}
        if what == "powerProfileChanged":
            return {"k": "text", "name": "Power profile", "text": PROFILES.get(a[0], a[0])}
        if what == "showText":
            return {"k": "text", "name": "", "text": a[1], "icon": a[0]}
        if what == "hide":
            return {"k": "hide"}
        return None
