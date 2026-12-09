"""Music that other apps know about.

Folders: the collections of Elisa, Strawberry, Clementine, Rhythmbox and Lollypop, and osu!'s Songs folder.
Plectrum plays those files itself.

Elsewhere: what Spotify, browsers and other players have played (heard on the session bus), and the
playlists and albums in Spotify's own "recently played". Those go back to the app they came from.
"""
import configparser
import glob
import json
import os
import re
import sqlite3
import subprocess
import threading
import time
import urllib.error
import urllib.parse
import urllib.request

from places import osu_installs

HOME = os.path.expanduser("~")
CONF = os.environ.get("XDG_CONFIG_HOME") or f"{HOME}/.config"
DATA = os.environ.get("XDG_DATA_HOME") or f"{HOME}/.local/share"
STATE = os.path.join(os.environ.get("XDG_STATE_HOME") or f"{HOME}/.local/state", "plectrum")
CACHE = os.path.join(os.environ.get("XDG_CACHE_HOME") or f"{HOME}/.cache", "plectrum")
SPOTIFY = re.compile(rb"spotify:(?:user:[^:\s\x00]{1,64}:)?(playlist|album|artist|show|track|episode):([0-9A-Za-z]{22})")
KINDS = {"playlist": "playlist", "album": "album", "artist": "artist", "show": "podcast", "track": "song", "episode": "episode"}


# ------------------------------------------------------------------ folders other apps play from
def _uri_path(u):
    u = u.strip().strip("'\"")
    return urllib.parse.unquote(u[7:]) if u.startswith("file://") else u


def _sqlite_paths(db, query):
    if not os.path.exists(db):
        return []
    try:
        # read-only and immutable: never lock or change another app's database
        with sqlite3.connect(f"file:{urllib.parse.quote(db)}?mode=ro&immutable=1", uri=True, timeout=1) as c:
            return [r[0] for r in c.execute(query) if r and r[0]]
    except sqlite3.Error:
        return []


def _gsettings(schema, key):
    try:
        out = subprocess.run(["gsettings", "get", schema, key], capture_output=True, text=True, timeout=3).stdout
    except (OSError, subprocess.TimeoutExpired):
        return []
    return [_uri_path(u) for u in re.findall(r"'([^']+)'", out)]


def folders():
    """[(folder, label)] that other music apps (and osu!) play from."""
    found = []
    cp = configparser.ConfigParser(interpolation=None, strict=False)
    try:
        cp.read(f"{CONF}/elisarc")
        found += [(p, "Elisa") for p in cp.get("ElisaFileIndexer", "RootPath", fallback="").split(",")]
    except configparser.Error:
        pass
    found += [(p, "Strawberry") for p in _sqlite_paths(f"{DATA}/strawberry/strawberry/strawberry.db", "SELECT path FROM directories")]
    found += [(p, "Clementine") for p in _sqlite_paths(f"{CONF}/Clementine/clementine.db", "SELECT path FROM directories")]
    found += [(p, "Rhythmbox") for p in _gsettings("org.gnome.rhythmbox.rhythmdb", "locations")]
    found += [(p, "Lollypop") for p in _gsettings("org.gnome.Lollypop", "music-uris")]
    found += [(f"{d}/Songs", "osu!") for d in osu_installs()]
    out, seen = [], set()
    for p, label in found:
        p = os.path.expanduser(_uri_path(p)) if p else ""
        if p and os.path.isdir(p) and os.path.realpath(p) not in seen:
            seen.add(os.path.realpath(p))
            out.append((p, label))
    return out


# ------------------------------------------------------------------ what other players played
def spotify_uri(np):
    """spotify:track:… for something Spotify is playing (not for its adverts)."""
    for s in (np.get("url") or "", np.get("track") or ""):
        m = re.search(r"open\.spotify\.com/(track|episode)/([0-9A-Za-z]{22})", s) or re.search(r"spotify[:/](track|episode)[:/]([0-9A-Za-z]{22})", s)
        if m:
            return f"spotify:{m.group(1)}:{m.group(2)}"
    return ""


class Heard:
    """Remembers what other players played, so it can be found in the song list later. Stays on this computer."""
    MOST = 400

    def __init__(self):
        self.file = os.path.join(STATE, "heard.json")
        self.lock = threading.Lock()
        try:
            with open(self.file) as f:
                self.items = json.load(f)
        except (OSError, ValueError):
            self.items = []

    def add(self, np, app):
        """np: now playing (players.py); app: {"name", "icon", "entry"} of the player."""
        uri = spotify_uri(np) if "spotify" in (np.get("name") or "").lower() else ""
        url = np.get("url") or ""
        if "spotify" in (np.get("name") or "").lower() and not uri:
            return                                  # an advert
        if not uri and not url.startswith(("http://", "https://", "file://")):
            return                                  # nothing we could play again
        if url.startswith("file://") and not os.path.exists(_uri_path(url)):
            return
        item = {"title": np.get("title") or "", "artist": np.get("artist") or "", "album": np.get("album") or "",
                "art": np.get("art") or "", "uri": uri, "url": "" if uri else url, "app": app.get("name") or np.get("player") or "",
                "icon": app.get("icon") or "", "entry": app.get("entry") or "", "player": np.get("name") or "", "when": int(time.time())}
        key = item["uri"] or item["url"] or item["title"] + "\n" + item["artist"]
        with self.lock:
            self.items = [item] + [i for i in self.items if (i["uri"] or i["url"] or i["title"] + "\n" + i["artist"]) != key][:self.MOST - 1]
            self._save()

    def _save(self):
        try:
            os.makedirs(STATE, exist_ok=True)
            with open(self.file + ".tmp", "w") as f:
                json.dump(self.items, f)
            os.replace(self.file + ".tmp", self.file)
        except OSError:
            pass


# ------------------------------------------------------------------ Spotify's own "recently played"
def spotify_users():
    roots = [f"{CONF}/spotify", f"{HOME}/.var/app/com.spotify.Client/config/spotify", f"{HOME}/snap/spotify/current/.config/spotify"]
    return [d for r in roots for d in glob.glob(f"{r}/Users/*")]


class SpotifyRecent:
    """Reads the playlists, albums and artists Spotify lists under "recently played" and asks Spotify's public
    oEmbed endpoint for their names. Nothing is sent but the ids, and names are kept for a week."""

    def __init__(self, on_change):
        self.on_change = on_change
        self.file = os.path.join(CACHE, "spotify-names.json")
        try:
            with open(self.file) as f:
                self.names = json.load(f)
        except (OSError, ValueError):
            self.names = {}
        self.items, self.stamp, self.busy = [], None, threading.Lock()

    def refresh(self):
        if self.busy.acquire(blocking=False):
            threading.Thread(target=self._refresh, daemon=True, name="spotify").start()

    def _refresh(self):
        try:
            files = [f for d in spotify_users() for f in glob.glob(f"{d}/recently_played.bnk")]
            stamp = tuple((f, os.path.getmtime(f)) for f in files)
            if stamp == self.stamp:
                return
            self.stamp = stamp
            uris = []
            for f in files:
                try:
                    with open(f, "rb") as fh:
                        data = fh.read(4_000_000)
                except OSError:
                    continue
                for m in SPOTIFY.finditer(data):
                    uri = f"spotify:{m.group(1).decode()}:{m.group(2).decode()}"
                    if uri not in uris:
                        uris.append(uri)
            items, told = [], time.monotonic()
            for uri in uris[:60]:
                name = self._name(uri)
                if name:
                    kind = uri.split(":")[1]
                    items.append({"title": name["title"], "artist": "Spotify " + KINDS.get(kind, kind), "art": name.get("art", ""),
                                  "uri": uri, "url": "", "app": "Spotify", "icon": "spotify", "entry": "", "player": "", "when": 0})
                if time.monotonic() - told > 1.5:      # the first time, names trickle in: show them as they come
                    told, self.items = time.monotonic(), list(items)
                    self.on_change()
            self.items = items
            self.on_change()
        finally:
            self.busy.release()

    def _name(self, uri):
        hit = self.names.get(uri)
        if hit and time.time() - hit.get("at", 0) < 7 * 86400:
            return hit if hit.get("title") else None
        kind, sid = uri.split(":")[1:3]
        page = f"https://open.spotify.com/{kind}/{sid}"
        try:
            req = urllib.request.Request("https://open.spotify.com/oembed?url=" + urllib.parse.quote(page, safe=""),
                                         headers={"User-Agent": "Plectrum desktop"})
            with urllib.request.urlopen(req, timeout=6) as r:
                info = json.loads(r.read(200_000))
            hit = {"title": str(info.get("title") or "")[:200], "art": str(info.get("thumbnail_url") or ""), "at": time.time()}
        except urllib.error.HTTPError:
            hit = {"title": "", "at": time.time()}  # private or gone: do not ask again this week
        except (OSError, ValueError):
            return None                             # offline: try again next time
        self.names[uri] = hit
        try:
            os.makedirs(CACHE, exist_ok=True)
            with open(self.file + ".tmp", "w") as f:
                json.dump(self.names, f)
            os.replace(self.file + ".tmp", self.file)
        except OSError:
            pass
        return hit if hit["title"] else None
