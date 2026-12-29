"""Follows every media player on the desktop (Spotify, browsers, our own jukebox...)."""
import time

from gi.repository import Gio, GLib

PREFIX = "org.mpris.MediaPlayer2"
PATH = "/org/mpris/MediaPlayer2"
PROPS = "org.freedesktop.DBus.Properties"


OURS = PREFIX + ".plectrum"


def elsewhere(name):
    """A player on another device (KDE Connect mirrors your phone): it does not share our speakers."""
    return "kdeconnect" in name.lower()


class Players:
    def __init__(self, on_change, on_start=lambda name: None):
        self.on_change, self.on_start = on_change, on_start
        self.players = {}           # bus name -> {"name", "owner", "props", "id", "since"}
        self.pin = None             # (bus name, when): somebody picked this player by hand
        # a private connection, so our own jukebox looks like any other player
        self.bus = Gio.DBusConnection.new_for_address_sync(
            Gio.dbus_address_get_for_bus_sync(Gio.BusType.SESSION),
            Gio.DBusConnectionFlags.AUTHENTICATION_CLIENT | Gio.DBusConnectionFlags.MESSAGE_BUS_CONNECTION, None, None)
        self.bus.signal_subscribe("org.freedesktop.DBus", "org.freedesktop.DBus", "NameOwnerChanged", None, PREFIX,
                                  Gio.DBusSignalFlags.MATCH_ARG0_NAMESPACE, self._owner)
        self.bus.signal_subscribe(None, PROPS, "PropertiesChanged", PATH, None, 0, self._props)
        self.bus.signal_subscribe(None, PREFIX + ".Player", "Seeked", PATH, None, 0, lambda *_: self.on_change())
        names = self.bus.call_sync("org.freedesktop.DBus", "/", "org.freedesktop.DBus", "ListNames", None, None,
                                   0, 2000, None).unpack()[0]
        for n in names:
            if n.startswith(PREFIX + ".") and not n.endswith("playerctld"):
                self._add(n)

    def _owner(self, _c, _s, _p, _i, _m, args):
        name, _old, new = args.unpack()
        if name.endswith("playerctld"):         # a proxy that mirrors the others
            return
        self.players.pop(name, None)
        if new:
            self._add(name)
        self.on_change()

    def _add(self, name):
        p = self.players[name] = {"name": name, "owner": None, "props": {}, "id": name[len(PREFIX) + 1:].split(".")[0], "since": 0, "entry": ""}

        def got(_src, res, kind):
            try:
                r = self.bus.call_finish(res).unpack()[0]
            except GLib.Error:
                return
            if kind == "owner":
                p["owner"] = r
            elif kind == "id":
                p["id"] = r
            elif kind == "entry":
                p["entry"] = r
            else:
                p["props"].update(r)
                if r.get("PlaybackStatus") == "Playing":
                    p["since"] = time.monotonic()
                    self._started(name)
                self.on_change()
        for dest, path, iface, method, args, kind in (
                ("org.freedesktop.DBus", "/", "org.freedesktop.DBus", "GetNameOwner", ("(s)", (name,)), "owner"),
                (name, PATH, PROPS, "Get", ("(ss)", (PREFIX, "Identity")), "id"),
                (name, PATH, PROPS, "Get", ("(ss)", (PREFIX, "DesktopEntry")), "entry"),
                (name, PATH, PROPS, "GetAll", ("(s)", (PREFIX + ".Player",)), "props")):
            self.bus.call(dest, path, iface, method, GLib.Variant(*args), None, 0, 2000, None, got, kind)

    def _props(self, _c, sender, _p, _i, _m, args):
        iface, changed, _ = args.unpack()
        if iface != PREFIX + ".Player":
            return
        for p in self.players.values():
            if p["owner"] == sender:
                was = p["props"].get("PlaybackStatus")
                p["props"].update(changed)
                if changed.get("PlaybackStatus") == "Playing" and was != "Playing":
                    p["since"] = time.monotonic()
                    self._started(p["name"])
        self.on_change()

    def _started(self, name):
        if name != OURS and not elsewhere(name):
            self.on_start(name)

    def active(self):
        """(bus name, player): the one picked by hand until another starts playing; else whoever pressed play
        last, else whoever is paused with a song."""
        live = [(n, p) for n, p in self.players.items() if p["props"].get("Metadata")]
        if self.pin:
            name, when = self.pin
            p = self.players.get(name)
            if p and p["props"].get("Metadata") and not any(q["since"] > when for _, q in live if q is not p):
                return name, p
            self.pin = None
        return max(live, key=lambda np: (np[1]["props"].get("PlaybackStatus") == "Playing", np[1]["since"]),
                   default=(None, None))

    def use(self, name):
        if name in self.players:
            self.pin = (name, time.monotonic())
            self.on_change()

    def others(self, but):
        """The other players with something loaded, for the switcher."""
        out = []
        for n, p in sorted(self.players.items()):
            md = p["props"].get("Metadata") or {}
            if n != but and (md.get("xesam:title") or md.get("xesam:url")):
                out.append({"name": n, "id": p["id"], "title": md.get("xesam:title") or "",
                            "playing": p["props"].get("PlaybackStatus") == "Playing"})
        return out

    def now_playing(self):
        name, p = self.active()
        if not p:
            return None
        md = p["props"].get("Metadata") or {}
        artist = md.get("xesam:artist") or []
        pos = 0
        try:
            pos = self.bus.call_sync(name, PATH, PROPS, "Get", GLib.Variant("(ss)", (PREFIX + ".Player", "Position")),
                                     None, 0, 300, None).unpack()[0] / 1e6
        except GLib.Error:
            pass
        title = md.get("xesam:title") or (md.get("xesam:url") or "").rsplit("/", 1)[-1]
        if not title:
            return None
        return {"title": title, "artist": ", ".join(artist) if isinstance(artist, list) else str(artist),
                "album": md.get("xesam:album") or "", "art": md.get("mpris:artUrl") or "", "player": p["id"], "entry": p.get("entry") or "",
                "playing": p["props"].get("PlaybackStatus") == "Playing", "len": (md.get("mpris:length") or 0) / 1e6,
                "pos": pos, "seek": bool(p["props"].get("CanSeek", True)), "track": str(md.get("mpris:trackid") or ""), "url": str(md.get("xesam:url") or ""),
                "next": bool(p["props"].get("CanGoNext", True)), "vol": round(p["props"]["Volume"] * 100) if isinstance(p["props"].get("Volume"), float) else -1, "ours": name == OURS, "name": name,
                "others": self.others(name)}

    def app(self, name):
        """{"name", "icon", "entry"} of a player, for the song list."""
        p = self.players.get(name) or {}
        entry, icon = p.get("entry") or "", ""
        if entry:
            try:
                info = Gio.DesktopAppInfo.new(entry + ".desktop")
                icon = info.get_icon().to_string() if info and info.get_icon() else ""
            except (TypeError, GLib.Error):
                pass
        return {"name": p.get("id") or "", "icon": icon or entry, "entry": entry}

    def set_volume(self, name, level):
        self.bus.call(name, PATH, PROPS, "Set", GLib.Variant("(ssv)", (PREFIX + ".Player", "Volume", GLib.Variant("d", level))),
                      None, 0, 2000, None, None)

    def find(self, word):
        """Bus name of a running player whose name has this word in it."""
        return next((n for n in self.players if word in n.lower()), None)

    def open_uri(self, name, uri):
        self.bus.call(name, PATH, PREFIX + ".Player", "OpenUri", GLib.Variant("(s)", (uri,)), None, 0, 3000, None, None)

    def status(self, name):
        return (self.players.get(name) or {}).get("props", {}).get("PlaybackStatus")

    def control(self, what, pos=0):
        name, p = self.active()
        if not p:
            return False
        method = {"toggle": "PlayPause", "next": "Next", "prev": "Previous", "pause": "Pause", "play": "Play", "stop": "Stop"}.get(what)
        args = None
        if what == "seek":
            tid = (p["props"].get("Metadata") or {}).get("mpris:trackid") or "/"
            method, args = "SetPosition", GLib.Variant("(ox)", (str(tid), int(pos * 1e6)))
        if method:
            self.bus.call(name, PATH, PREFIX + ".Player", method, args, None, 0, 2000, None, None)
        return bool(method)
