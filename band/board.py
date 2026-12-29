"""The leaderboard on a second screen: how long each app has been the one in front, today and this week.

KWin tells the band which app has the focus (only its id, the name of its .desktop file, never a window title).
The seconds per app and day are kept in ~/.local/state/plectrum/apps.json, on this computer only, for 60 days.
"""
import datetime
import json
import os
import threading
import time

from gi.repository import Gio, GLib

KEEP = 60                   # days
SKIP = {"", "org.kde.plasmashell", "plasmashell", "org.kde.krunner", "krunner", "org.kde.kwin", "kwin_wayland",
        "org.kde.polkit-kde-authentication-agent-1", "org.kde.ksmserver-logout-greeter", "org.kde.spectacle.overlay"}
# like osu!'s grades, earned by today's time in front: SS for three hours, D for a glance
GRADES = [(3 * 3600, "SS"), (90 * 60, "S"), (45 * 60, "A"), (20 * 60, "B"), (5 * 60, "C"), (0, "D")]


def today():
    return datetime.date.today().isoformat()


class Board:
    def __init__(self, path, on_change):
        self.path, self.on_change = path, on_change
        self.lock = threading.Lock()
        self.days = self._load()
        self.app, self.since, self.paused = None, time.monotonic(), False
        self.names = {}             # id -> (name, icon, launchable id) from its .desktop file
        self.last = {}              # id -> when it was last in front
        self.dirty = False

    def _load(self):
        try:
            with open(self.path) as f:
                d = json.load(f)
            return {k: v for k, v in d.items() if isinstance(v, dict)} if isinstance(d, dict) else {}
        except (OSError, ValueError):
            return {}

    def _bank(self):
        """Adds the time since the last look to the app in front."""
        now = time.monotonic()
        if self.app and not self.paused:
            spent = min(now - self.since, 120)      # a suspend in between counts for nothing
            if spent > 0:
                day = self.days.setdefault(today(), {})
                day[self.app] = round(day.get(self.app, 0) + spent, 1)
                self.dirty = True
        self.since = now

    def focus(self, app):
        app = (app or "").removesuffix(".desktop")
        with self.lock:
            self._bank()
            if self.app:
                self.last[self.app] = int(time.time())
            self.app = None if app in SKIP else app

    def pause(self, on):
        with self.lock:
            self._bank()
            self.paused = on

    def run(self):
        """Every 30 seconds: bank the time, keep it on disk, tell the screens."""
        while True:
            time.sleep(30)
            with self.lock:
                self._bank()
                if not self.dirty:
                    continue
                self.dirty = False
                cut = (datetime.date.today() - datetime.timedelta(days=KEEP)).isoformat()
                self.days = {k: v for k, v in self.days.items() if k >= cut}
                try:
                    os.makedirs(os.path.dirname(self.path), exist_ok=True)
                    with open(self.path + ".tmp", "w") as f:
                        json.dump(self.days, f)
                    os.replace(self.path + ".tmp", self.path)
                except OSError:
                    pass
            self.on_change()

    def _about(self, app):
        if app not in self.names:
            info = None
            for cand in (app, app.lower()):
                try:
                    info = Gio.DesktopAppInfo.new(cand + ".desktop")
                except (TypeError, GLib.Error):
                    info = None
                if info:
                    break
            if info:
                icon = info.get_icon()
                self.names[app] = (info.get_display_name() or app, icon.to_string() if icon else "", info.get_id()[:-8])
            else:
                self.names[app] = (app.rsplit(".", 1)[-1].replace("-", " ").title(), "application-x-executable", "")
        return self.names[app]

    def about(self, apps):
        """For the window switcher: id -> [name, seconds in front today, when it was last in front]."""
        with self.lock:
            self._bank()
            now = dict(self.days.get(today(), {}))
        return {app: [self._about(app)[0], int(now.get(app, 0)), self.last.get(app, 0)] for app in apps}

    def message(self, n=8):
        with self.lock:
            self._bank()
            d = datetime.date.today()
            week = [(d - datetime.timedelta(days=i)).isoformat() for i in range(7)]
            now = dict(self.days.get(week[0], {}))
            total = sum(now.values()) or 1
            apps = set(now) | {a for day in week for a in self.days.get(day, {})}
            rows = []
            for app in apps:
                streak, i = 0, 0 if now.get(app, 0) >= 60 else 1        # today still counts as on the streak
                while True:
                    day = (d - datetime.timedelta(days=i)).isoformat()
                    if self.days.get(day, {}).get(app, 0) < 60:
                        break
                    streak, i = streak + 1, i + 1
                spent = now.get(app, 0)
                rows.append({"app": app, "today": int(spent), "week": int(sum(self.days.get(w, {}).get(app, 0) for w in week)),
                             "streak": streak, "share": round(spent / total * 100, 2),
                             "grade": next(g for limit, g in GRADES if spent >= limit)})
            rows.sort(key=lambda r: (r["today"], r["week"]), reverse=True)
            rows = [r for r in rows if r["week"] >= 30][:n]
        for r in rows:
            r["name"], r["icon"], r["id"] = self._about(r["app"])
        return {"t": "board", "rows": rows, "total": int(sum(now.values()))}
