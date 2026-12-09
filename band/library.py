"""Finds your music and its cover art."""
import hashlib
import json
import os
import re
import threading
import time

try:
    import mutagen
except ImportError:
    mutagen = None

AUDIO = {".mp3", ".flac", ".ogg", ".opus", ".m4a", ".aac", ".wav", ".wma", ".aiff", ".ape", ".wv"}
COVERS = ("cover", "folder", "front", "album", "artwork", "bg", "background")
CACHE = os.path.join(os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache"), "plectrum")


def _first(tags, *names):
    for n in names:
        v = tags.get(n)
        if v:
            return str(v[0] if isinstance(v, (list, tuple)) else v).strip()
    return ""


def describe(path):
    """Tags if there are any, otherwise an educated guess from the file name."""
    title = artist = album = ""
    length = 0
    if mutagen:
        try:
            f = mutagen.File(path, easy=True)
            if f is not None:
                tags = f.tags or {}
                title, artist, album = (_first(tags, k) for k in ("title", "artist", "album"))
                length = round(getattr(f.info, "length", 0) or 0)
        except Exception:       # damaged files must not stop the scan
            pass
    beatmap = re.match(r"^\d+\s+(.+?) - (.+)$", os.path.basename(os.path.dirname(path)))
    if beatmap and (not title or title.lower() in ("audio", "song", "track", "music")):    # an osu! Songs folder
        artist, title = artist or beatmap.group(1), re.sub(r"\s*\[no video\]$", "", beatmap.group(2), flags=re.I)
    if not title:
        stem = re.sub(r"^\d{1,3}[\s._-]+", "", os.path.splitext(os.path.basename(path))[0]).replace("_", " ")
        left, dash, right = stem.partition(" - ")
        title, artist = (right, artist or left) if dash else (stem, artist)
        if title.lower() in ("audio", "song", "track", "music"):
            title = os.path.basename(os.path.dirname(path))
    return {"path": path, "title": title.strip(), "artist": artist.strip(), "album": album, "len": length}


def _embedded(path):
    f = mutagen.File(path)
    if f is None:
        return None
    if getattr(f, "pictures", None):
        return f.pictures[0].data
    tags = f.tags or {}
    for k in tags.keys():
        if k.startswith("APIC"):
            return tags[k].data
    if tags.get("covr"):
        return bytes(tags["covr"][0])
    if tags.get("metadata_block_picture"):
        import base64
        from mutagen.flac import Picture
        return Picture(base64.b64decode(tags["metadata_block_picture"][0])).data
    return None


def beatmap_bg(folder):
    """The background an osu! beatmap names in its [Events], or None."""
    try:
        maps = sorted(n for n in os.listdir(folder) if n.lower().endswith(".osu"))
    except OSError:
        return None
    for n in maps[:4]:
        try:
            with open(os.path.join(folder, n), encoding="utf-8-sig", errors="replace") as f:
                events = False
                for line in f:
                    line = line.strip()
                    if line.startswith("["):
                        if events:
                            break
                        events = line == "[Events]"
                    elif events and (m := re.match(r'^0\s*,\s*[-\d.]+\s*,\s*"([^"]+)"|^0\s*,\s*[-\d.]+\s*,\s*([^,]+)', line)):
                        pic = os.path.join(folder, (m.group(1) or m.group(2)).strip().replace("\\", "/"))
                        if os.path.isfile(pic):
                            return pic
        except OSError:
            continue
    return None


MODES = ("osu!", "osu!taiko", "osu!catch", "osu!mania")


def _osu_sections(fp):
    """{section: [lines]} of an .osu file, comments and blank lines left out."""
    out, here = {}, None
    for line in fp:
        line = line.strip()
        if not line or line.startswith("//"):
            continue
        if line.startswith("[") and line.endswith("]"):
            here = out.setdefault(line[1:-1], [])
        elif here is not None:
            here.append(line)
    return out


def _pairs(lines):
    return {k.strip(): v.strip() for k, _, v in (ln.partition(":") for ln in lines)}


def chart(path):
    """What osu!'s beatmaps say about this song: who mapped it, its difficulties, where the preview starts and its timing:
    the beat (uninherited points: time, ms per beat, beats per bar) and the kiai sections, all in ms. None if it is no beatmap."""
    folder, audio = os.path.dirname(path), os.path.basename(path).lower()
    try:
        files = sorted(n for n in os.listdir(folder) if n.lower().endswith(".osu"))[:24]
    except OSError:
        return None
    maps, timing, kiai, preview = [], None, None, -1
    for n in files:
        try:
            with open(os.path.join(folder, n), encoding="utf-8-sig", errors="replace") as f:
                s = _osu_sections(f)
        except OSError:
            continue
        gen, meta, diff = _pairs(s.get("General", [])), _pairs(s.get("Metadata", [])), _pairs(s.get("Difficulty", []))
        if gen.get("AudioFilename", "").lower() != audio:
            continue

        def num(d, k, default=0.0):
            try:
                return float(d.get(k, default))
            except ValueError:
                return default
        objects = s.get("HitObjects", [])
        try:
            end = int(float(objects[-1].split(",")[2])) if objects else 0
        except (IndexError, ValueError):
            end = 0
        od = num(diff, "OverallDifficulty", 5)
        maps.append({"v": meta.get("Version", "") or os.path.splitext(n)[0], "by": meta.get("Creator", ""), "mode": int(num(gen, "Mode")),
                     "cs": num(diff, "CircleSize", 5), "hp": num(diff, "HPDrainRate", 5), "od": od, "ar": num(diff, "ApproachRate", od),
                     "n": len(objects), "end": end, "source": meta.get("Source", "")})
        if preview < 0:
            preview = int(num(gen, "PreviewTime", -1))
        if timing is None:          # every difficulty of a set shares the music's timing; the first one says it
            beats, kiai_at = [], []
            for ln in s.get("TimingPoints", []):
                p = ln.split(",")
                try:
                    t, length = float(p[0]), float(p[1])
                    meter = int(p[2]) if len(p) > 2 and p[2].strip() else 4
                    own = p[6].strip() == "1" if len(p) > 6 and p[6].strip() else length > 0
                    fx = int(p[7]) if len(p) > 7 and p[7].strip() else 0
                except ValueError:
                    continue
                if own and 1 < length < 60000:
                    beats.append([round(t), length, max(1, meter)])
                on = bool(fx & 1)
                if not kiai_at or kiai_at[-1][1] != on:
                    kiai_at.append([round(t), on])
            if beats:
                timing, kiai = sorted(beats), kiai_at
    if not maps:
        return None
    maps.sort(key=lambda m: (m["n"] * (1 + m["od"] / 10), m["v"]))      # roughly easiest first, as osu! lists them
    bpms = sorted(60000 / b[1] for b in timing or [])
    by = max(set(m["by"] for m in maps), key=[m["by"] for m in maps].count)
    return {"maps": maps, "by": by, "preview": preview, "timing": timing or [], "kiai": kiai or [],
            "bpm": [round(bpms[0]), round(bpms[-1])] if bpms else [], "source": next((m["source"] for m in maps if m["source"]), "")}


def art_for(path):
    """Path of an image for this track, or None. An osu! beatmap's own background comes first."""
    bg = beatmap_bg(os.path.dirname(path))
    if bg:
        return bg
    out = os.path.join(CACHE, "art", hashlib.sha1(path.encode("utf-8", "replace")).hexdigest())
    if os.path.exists(out):
        return out
    if mutagen:
        try:
            data = _embedded(path)
        except Exception:
            data = None
        if data:
            os.makedirs(os.path.dirname(out), exist_ok=True)
            with open(out + ".tmp", "wb") as f:
                f.write(data)
            os.replace(out + ".tmp", out)
            return out
    folder = os.path.dirname(path)
    try:
        pics = [n for n in sorted(os.listdir(folder)) if n.lower().endswith((".jpg", ".jpeg", ".png", ".webp"))]
    except OSError:
        return None
    for want in COVERS:
        for n in pics:
            if want in n.lower():
                return os.path.join(folder, n)
    return os.path.join(folder, pics[0]) if pics else None


class Library:
    def __init__(self, folders, on_update):
        """folders: [(path, label)], label says where a song came from ("Music", "osu!", "Elisa"...)"""
        self.folders, self.on_update = folders, on_update
        self.tracks = []
        self.scanning = threading.Lock()
        self.file = os.path.join(CACHE, "library.json")
        try:
            with open(self.file) as f:
                self.known = json.load(f)
        except (OSError, ValueError):
            self.known = {}

    def scan(self):
        if self.scanning.acquire(blocking=False):
            threading.Thread(target=self._scan_once, daemon=True, name="library").start()

    def _scan_once(self):
        try:
            self._scan()
        finally:
            self.scanning.release()

    def _scan(self):
        found, seen, told = [], {}, time.monotonic()
        for root, label in self.folders:
            for folder, dirs, files in os.walk(os.path.expanduser(root)):
                dirs[:] = sorted(d for d in dirs if not d.startswith("."))
                for n in sorted(files):
                    if os.path.splitext(n)[1].lower() not in AUDIO or len(found) >= 30000:
                        continue
                    path = os.path.join(folder, n)
                    try:
                        st = os.stat(path)
                    except OSError:
                        continue
                    if st.st_size < 120_000:        # sound effects, not songs
                        continue
                    if path in seen:            # two sources share a folder
                        continue
                    old = self.known.get(path)
                    info = old if old and old.get("mtime") == int(st.st_mtime) else \
                        dict(describe(path), mtime=int(st.st_mtime))
                    seen[path] = info
                    found.append(dict(info, src=label))
                    if time.monotonic() - told > 2 and len(found) > len(self.tracks):
                        told = time.monotonic()
                        self._publish(found)
        self._publish(found)
        self.known = seen
        os.makedirs(CACHE, exist_ok=True)
        with open(self.file + ".tmp", "w") as f:
            json.dump(seen, f)
        os.replace(self.file + ".tmp", self.file)

    def _publish(self, found):
        tracks = sorted(found, key=lambda t: (t["artist"].lower(), t["album"].lower(), t["path"]))
        if tracks != self.tracks:
            self.tracks = tracks
            self.on_update()
