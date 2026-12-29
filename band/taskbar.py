"""What the taskbar (org.plectrum.tasks) cannot find out by itself, because Plasma keeps it from other people's widgets.

Unread counts and progress: apps announce them with the Unity launcher signal, which KDE's own taskbar listens to as well.
What an app offers in its right-click menu ("New private window"): from its .desktop file.
The files you opened with it last: from KDE's own history, which System Settings can switch off or clear.
The pins, so that the launcher knows what is pinned and can pin more.
The keys Meta+1 to Meta+0: since Plasma 6.8 KDE's own taskbar listens for them itself, so here somebody else has to.
"""
import os
import re
import shlex
import sqlite3
import subprocess
import threading

from gi.repository import Gio, GLib

ENTRY = "com.canonical.Unity.LauncherEntry"
SAFE = re.compile(r"[\w.+@-]+")


def desktop_file(app):
    if not SAFE.fullmatch(app or ""):
        return None
    try:
        return Gio.DesktopAppInfo.new(app + ".desktop")
    except TypeError:           # no such app
        return None


def offers(app):
    """[{"id", "name", "icon"}] for the right-click menu."""
    info, out = desktop_file(app), []
    if info and (ids := info.list_actions()):
        keys = GLib.KeyFile()
        try:
            keys.load_from_file(info.get_filename(), GLib.KeyFileFlags.NONE)
        except GLib.Error:
            keys = None
        for i in ids[:10]:
            try:
                icon = keys.get_string(f"Desktop Action {i}", "Icon") if keys else ""
            except GLib.Error:
                icon = ""
            out.append({"id": i, "name": info.get_action_name(i), "icon": icon})
    return out


def recent(app, most=5):
    """[{"name", "url", "icon"}] of the files last opened with it, newest first."""
    base = os.environ.get("XDG_DATA_HOME") or os.path.expanduser("~/.local/share")
    out = []
    try:
        db = sqlite3.connect(f"file:{base}/kactivitymanagerd/resources/database?mode=ro", uri=True, timeout=0.3)
        try:
            rows = db.execute("SELECT targettedResource FROM ResourceScoreCache WHERE initiatingAgent = ? AND targettedResource LIKE '/%'"
                              " GROUP BY targettedResource ORDER BY MAX(lastUpdate) DESC LIMIT 15", (app,)).fetchall()
        finally:
            db.close()
    except sqlite3.Error:       # no history, or another shape of it
        return out
    for (path,) in rows:
        if len(out) < most and os.path.exists(path):
            kind = "inode/directory" if os.path.isdir(path) else Gio.content_type_guess(path, None)[0]
            icon = Gio.content_type_get_icon(kind)
            out.append({"name": os.path.basename(path.rstrip("/")) or path, "url": Gio.File.new_for_path(path).get_uri(),
                        "icon": icon.get_names()[0] if isinstance(icon, Gio.ThemedIcon) else "document-open-recent"})
    return out


def command(app, action):
    """The command line of one of them, without the places where files would go."""
    info = desktop_file(app)
    if not info or action not in info.list_actions():
        return None
    keys = GLib.KeyFile()
    try:
        keys.load_from_file(info.get_filename(), GLib.KeyFileFlags.NONE)
        line = keys.get_string(f"Desktop Action {action}", "Exec")
        return [w.replace("%%", "%") for w in shlex.split(line) if not re.fullmatch(r"%[a-zA-Z]", w)] or None
    except (GLib.Error, ValueError):
        return None


class Keys:
    """Meta+1 to Meta+0, under the very names Plasma gives them, so that the keys you chose in System Settings hold."""
    SHELL, NAME, META = "plasmashell", "activate task manager entry ", 0x10000000

    def __init__(self, bus, pressed):
        self.bus, self.pressed, self.on = bus, pressed, False
        bus.signal_subscribe("org.kde.kglobalaccel", "org.kde.kglobalaccel.Component", "globalShortcutPressed", "/component/" + self.SHELL, None, 0, self._key)

    def _key(self, _c, _s, _p, _i, _m, args):
        name = str(args.unpack()[1])
        if name.startswith(self.NAME) and name[len(self.NAME):].isdigit():
            self.pressed(int(name[len(self.NAME):]) - 1)

    def take(self):
        if self.on:
            return
        self.on = True
        for n in range(1, 11):
            who = [self.SHELL, f"{self.NAME}{n}", self.SHELL, f"Activate Task Manager Entry {n}"]
            key = [([self.META | (0x30 + n % 10), 0, 0, 0],)]
            self._ask("doRegister", "(as)", (who,))
            self._ask("setShortcutKeys", "(asa(ai)u)", (who, key, 8))      # this is the default,
            self._ask("setShortcutKeys", "(asa(ai)u)", (who, key, 2))      # and it is in use, unless you chose another

    def _ask(self, method, signature, args):
        self.bus.call("org.kde.kglobalaccel", "/kglobalaccel", "org.kde.KGlobalAccel", method, GLib.Variant(signature, args), None, Gio.DBusCallFlags.NONE, 3000, None, None)


def preferred(pin):
    """The app behind a pin like preferred://browser, written as pins of apps are; "" for any other pin."""
    kind = {"preferred://filemanager": "inode/directory", "preferred://browser": "x-scheme-handler/https", "preferred://mailer": "x-scheme-handler/mailto"}.get(pin)
    app = Gio.AppInfo.get_default_for_type(kind, False) if kind else None
    return "applications:" + app.get_id() if app and app.get_id() else ""


class Taskbar:
    def __init__(self, bus, cast):
        self.cast = cast
        self.pins = None
        self.keys = Keys(bus, lambda n: cast({"t": "tasknumber", "at": n}))
        self.lock = threading.Lock()
        self.entries = {}           # app -> {"n": unread, "p": progress or -1, "u": urgent, "by": who on the bus said so}
        bus.signal_subscribe(None, ENTRY, "Update", None, None, 0, self._update)
        bus.signal_subscribe("org.freedesktop.DBus", "org.freedesktop.DBus", "NameOwnerChanged", None, None, 0, self._owner)
        # some apps only send their counts when this name is taken; KDE's own taskbar, if you use it too, has it already
        Gio.bus_own_name_on_connection(bus, "com.canonical.Unity", Gio.BusNameOwnerFlags.NONE, None, None)

    def _update(self, _c, sender, _p, _i, _m, args):
        try:
            uri, props = args.unpack()
        except (TypeError, ValueError):
            return
        app = re.sub(r"\.desktop$", "", str(uri).removeprefix("application://"))
        if not SAFE.fullmatch(app):
            return
        with self.lock:
            e = self.entries.setdefault(app, {"count": 0, "count-visible": False, "progress": 0.0, "progress-visible": False, "urgent": False})
            e.update({k: v for k, v in props.items() if k in e and isinstance(v, (bool, int, float))}, by=sender)
            if len(self.entries) > 200:
                self.entries.pop(next(iter(self.entries)))
        self.cast(self.message())

    def _owner(self, _c, _s, _p, _i, _m, args):
        name, _old, new = args.unpack()
        if new or not name.startswith(":"):
            return
        with self.lock:
            left = [a for a, e in self.entries.items() if e["by"] == name]
            for a in left:
                del self.entries[a]
        if left:
            self.cast(self.message())

    def message(self):
        with self.lock:
            return {"t": "badges", "list": {a: {"n": int(e["count"]) if e["count-visible"] else 0, "p": round(float(e["progress"]), 3) if e["progress-visible"] else -1, "u": bool(e["urgent"])}
                                            for a, e in self.entries.items() if e["count-visible"] and e["count"] > 0 or e["progress-visible"] or e["urgent"]}}

    def pins_message(self):
        return {"t": "pins", "list": self.pins or [], "apps": {p: a for p in self.pins or [] if (a := preferred(p))}}

    def on_message(self, client, m):
        """True if it was for the taskbar."""
        c = m.get("c")
        if c == "hello":
            if self.pins is not None:
                client.send(self.pins_message())
            client.send(self.message())
            return False
        if c == "pins":             # from the taskbar: what is pinned now
            self.keys.take()
            pins = [str(p) for p in m.get("list") or []][:200]
            if pins != self.pins:
                self.pins = pins
                self.cast(self.pins_message())
        elif c == "pin":            # from the launcher
            url = str(m.get("url", ""))
            if re.fullmatch(r"applications:[\w.+@-]+\.desktop|preferred://\w+", url):
                self.cast({"t": "pin", "url": url, "on": bool(m.get("on"))})
        elif c == "offers":
            app = str(m.get("app", ""))
            client.send({"t": "offers", "app": app, "list": offers(app), "files": recent(app)})
        elif c == "offer":
            if line := command(str(m.get("app", "")), str(m.get("id", ""))):
                # kstart gives it a scope of its own, so that it does not end when the daemon does
                subprocess.Popen(["kstart", "--", *line], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        elif c == "goto":           # to the settings on the desktop, which may be under windows
            try:
                Gio.bus_get_sync(Gio.BusType.SESSION).call_sync("org.kde.KWin", "/KWin", "org.kde.KWin", "showDesktop", GLib.Variant("(b)", (True,)), None, 0, 2000, None)
            except GLib.Error:
                pass
            self.cast({"t": "goto", "at": str(m.get("at", "")), "screen": str(m.get("screen", ""))})
        else:
            return False
        return True
