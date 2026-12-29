"""KDE's "do you really want to log out?", answered by Plectrum's results of the day (Farewell.qml).

The shortcut, the app menu and the power button all ask the D-Bus service org.kde.LogoutPrompt, which KDE starts when it is needed.
While a desktop of ours is there we own that name, so they ask us. Without one, with the setting off, when the desktop does not
answer in time or updates wait to be installed on the way out, KDE's own screen comes as always.
"""
import os
import sys

from gi.repository import Gio, GLib

NAME, PATH = "org.kde.LogoutPrompt", "/LogoutPrompt"
XML = f"""<node><interface name="{NAME}"><method name="promptLogout"/><method name="promptShutDown"/><method name="promptReboot"/><method name="promptAll"/></interface></node>"""
ASKED = {"promptLogout": "logout", "promptReboot": "reboot", "promptShutDown": "shutdown", "promptAll": "all"}
UPDATES = ("/var/lib/PackageKit/prepared-update", "/var/lib/PackageKit/prepared-upgrade")      # KDE's screen offers to install them
ANSWER = 1500       # ms for the desktop to say that it is showing


def others():
    """How many other people are logged in at this computer."""
    try:
        bus = Gio.bus_get_sync(Gio.BusType.SYSTEM)
        found = set()
        for _id, uid, _user, _seat, path in bus.call_sync("org.freedesktop.login1", "/org/freedesktop/login1", "org.freedesktop.login1.Manager", "ListSessions",
                                                          None, None, 0, 1000, None).unpack()[0]:
            if uid in found or uid == os.getuid():
                continue
            kind = bus.call_sync("org.freedesktop.login1", path, "org.freedesktop.DBus.Properties", "Get",
                                 GLib.Variant("(ss)", ("org.freedesktop.login1.Session", "Class")), None, 0, 1000, None).unpack()[0]
            if str(kind).startswith("user"):
                found.add(uid)
        return len(found)
    except GLib.Error:
        return 0


class Prompt:
    """All of it runs in the main loop."""
    def __init__(self, bus, cast, wanted):
        self.bus, self.cast, self.wanted = bus, cast, wanted
        self.home = False           # a desktop of ours can show it
        self.own = 0
        self.waiting = None         # (what KDE was asked for, the timer until its own screen comes instead)
        bus.register_object(PATH, Gio.DBusNodeInfo.new_for_xml(XML).interfaces[0], self.on_call)

    def there(self, home):
        self.home = home
        GLib.idle_add(self.check)

    def check(self):
        want = self.home and self.wanted()
        if want and not self.own:
            # while KDE's own screen is up it has the name, and we are next in line
            self.own = Gio.bus_own_name_on_connection(self.bus, NAME, Gio.BusNameOwnerFlags.NONE, None, None)
        elif not want and self.own:
            Gio.bus_unown_name(self.own)
            self.own = 0
        return False

    def on_call(self, _bus, _sender, _path, _iface, method, _args, call):
        call.return_value(None)
        if self.waiting:
            return
        if not (self.home and self.wanted()) or any(os.path.lexists(p) for p in UPDATES):
            self.pass_on(method)
            return
        self.waiting = (method, GLib.timeout_add(ANSWER, self.too_late))
        self.cast({"t": "bye", "what": ASKED[method], "others": others()})

    def shown(self):
        if self.waiting:
            GLib.source_remove(self.waiting[1])
            self.waiting = None

    def too_late(self):
        method = self.waiting[0]
        self.waiting = None
        self.cast({"t": "bye", "what": ""})     # not both of them after all
        self.pass_on(method)
        return False

    def pass_on(self, method):
        """KDE's own screen: let go of the name, and the same call starts it."""
        if self.own:
            Gio.bus_unown_name(self.own)
            self.own = 0

        def done(bus, result):
            try:
                bus.call_finish(result)
            except GLib.Error as e:
                print(f"KDE's logout screen did not come: {e.message}", file=sys.stderr)
            self.check()
        self.bus.call(NAME, PATH, NAME, method, None, None, 0, 15000, None, done)
