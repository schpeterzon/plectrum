#!/usr/bin/env python3
"""Turns an osu! skin (.osk file or folder) into a look for the whole desktop.

    skin.py list            every skin we can find, as JSON
    skin.py add FILE...     copy .osk files into the collection, print their ids
    skin.py use ID|FILE     build the look and make it the current one (with the parts you mixed in from other skins)
    skin.py fetch URL       download an .osk into the collection, print its card as JSON
    skin.py export NAME DIR write the current mix as an .osk that osu! can use too, print its path
    skin.py screen ID       a look for one screen only (pictures and colours), as JSON
    skin.py samples         the sounds in the skin the desktop's sounds come from, as JSON

Skins come from strangers on the internet. Pictures are decoded and saved again, sounds are decoded to
plain samples, nothing else leaves the archive, and no path inside it is ever used as a file name.
"""
import colorsys
import configparser
import contextlib
import fcntl
import hashlib
import io
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time
import wave
import zipfile
from concurrent.futures import ThreadPoolExecutor

import numpy as np
from PIL import Image, ImageChops

from sharp import sharp

DATA = os.environ.get("XDG_DATA_HOME") or os.path.expanduser("~/.local/share")
CONF = os.environ.get("XDG_CONFIG_HOME") or os.path.expanduser("~/.config")
CACHE = os.path.join(os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache"), "plectrum", "skins")
HOME = os.path.join(DATA, "plectrum")
SKINS = os.path.join(HOME, "skins")
LOOKS = os.path.join(HOME, "looks")
SR = 48000
Image.MAX_IMAGE_PIXELS = 48_000_000         # Pillow refuses anything above twice this
MAX_FILE, MAX_FILES = 64 << 20, 20000
BIG = 1280          # how wide the clock's circle is drawn: a little more than it takes up on a 4K screen
FORMATS = ("PNG", "JPEG", "BMP", "GIF", "WEBP")

# osu!'s own menu colours: apps, files, web, music, leave
MENU = ["#6644cc", "#eeaa00", "#a5cc00", "#0086c9", "#ee3399"]
COMBO = ["#ff66ab", "#66ccff", "#b3ff66", "#ffcc22"]

# what the desktop plays <- the skin's samples, best match first
AUDIBLE = {"rowhover"}      # many skins silence these samples; the list should still answer the pointer, so ours play then
SOUNDS = {
    "hover": ["menuclick", "click-short"], "rowhover": ["click-short", "menuclick"], "select": ["menuhit", "click-short-confirm"], "button": ["click-short"],
    "back": ["menuback", "back-button-click", "click-close"], "open": ["select-expand", "menuhit"],
    "launch": ["menuhit", "menu-play-click"], "error": ["combobreak"], "snap": ["combobreak"],
    "winopen": ["click-short-confirm"], "winclose": ["click-close"], "minimise": ["check-off"], "restore": ["check-on"],
    "maximise": ["check-on"], "slide": ["select-difficulty"], "volume": ["sliderbar"], "streak": ["spinnerbonus", "sectionpass"],
    "welcome": ["welcome"], "goodbye": ["seeya"], "erase": ["key-delete"],
    "tick0": ["key-press-1"], "tick1": ["key-press-2"], "tick2": ["key-press-3"], "tick3": ["key-press-4"],
    "hit0": ["soft-hitnormal", "normal-hitnormal"], "hit1": ["normal-hitnormal", "soft-hitnormal"], "hit2": ["normal-hitclap", "normal-hitnormal"],
    "tap0": ["normal-hitnormal", "soft-hitnormal"], "tap1": ["normal-hitclap", "soft-hitclap"], "tap2": ["normal-hitfinish", "soft-hitfinish"],
    "tap3": ["normal-hitwhistle", "soft-hitwhistle"], "tap4": ["soft-hitnormal", "normal-hitnormal"],
    **{f"menuhover{i}": [f"menu-{n}-hover", "menuclick"] for i, n in enumerate(("freeplay", "edit", "direct", "multiplayer", "exit", "options"))},
    **{f"menuclick{i}": [f"menu-{n}-click", "menuhit"] for i, n in enumerate(("play", "edit", "direct", "multiplayer", "exit", "options"))},
}


def rgb(c):
    return tuple(int(c[i:i + 2], 16) for i in (1, 3, 5))


def hexa(c):
    return "#%02x%02x%02x" % tuple(max(0, min(255, round(v))) for v in c[:3])


def hsl(h, s, l):
    return hexa([v * 255 for v in colorsys.hls_to_rgb(h % 1, max(0, min(1, l)), max(0, min(1, s)))])


def to_hsl(c):
    h, l, s = colorsys.rgb_to_hls(*(v / 255 for v in rgb(c)))
    return h, s, l


def vivid(c):
    r = rgb(c)
    return (max(r) - min(r)) / 255


# ------------------------------------------------------------------ reading
class Skin:
    """A skin's files by lower-case name, whether it is a folder or an .osk (a zip)."""

    def __init__(self, path):
        self.path, self.zip, self.files = path, None, {}
        if os.path.isdir(path):
            base = path.rstrip("/")
            for root, dirs, names in os.walk(base):
                dirs[:] = [d for d in dirs if not d.startswith(".")] if root.count("/") - base.count("/") < 3 else []
                for n in names:
                    full = os.path.join(root, n)
                    self.files[os.path.relpath(full, base).lower()] = full
                if len(self.files) > MAX_FILES:
                    break
        else:
            self.zip = zipfile.ZipFile(path)
            for i in self.zip.infolist()[:MAX_FILES]:
                if not i.is_dir():
                    self.files[i.filename.replace("\\", "/").lower()] = i
            # some archives wrap everything in one folder
            at = min((k for k in self.files if k.split("/")[-1] == "skin.ini"), key=lambda k: k.count("/"), default=None)
            if at is None:
                at = min((k for k in self.files if re.search(r"(^|/)(hitcircle|cursor)(@2x)?\.png$", k)), key=lambda k: k.count("/"), default="")
            pre = at.rsplit("/", 1)[0] + "/" if "/" in at else ""
            self.files = {k[len(pre):]: v for k, v in self.files.items() if k.startswith(pre)}
        self.ini = self._ini()
        g = self.ini.get("general", {})
        self.name = re.sub(r"\s+", " ", g.get("name", "")).strip()[:80] or re.sub(r"\.osk$", "", os.path.basename(path.rstrip("/")), flags=re.I)
        self.author = re.sub(r"\s+", " ", g.get("author", "")).strip()[:60]

    def read(self, name):
        f = self.files.get(name.lower())
        if f is None:
            return None
        try:
            if self.zip:
                if f.file_size > MAX_FILE:
                    return None
                with self.zip.open(f) as s:
                    return s.read(MAX_FILE)
            if os.path.getsize(f) > MAX_FILE:
                return None
            with open(f, "rb") as s:
                return s.read()
        except (OSError, zipfile.BadZipFile, RuntimeError, NotImplementedError, EOFError, ValueError, __import__("zlib").error):
            return None         # one damaged or encrypted file must not spoil the rest

    def _ini(self):
        """osu!'s dialect: 'Key: value', // comments, sections that repeat."""
        raw = self.read("skin.ini") or b""
        text = raw.decode("utf-16", "replace") if raw[:2] in (b"\xff\xfe", b"\xfe\xff") else raw.decode("utf-8-sig", "replace")
        out, sec = {}, "general"
        for line in text.splitlines():
            line = line.strip()
            if line.startswith("[") and "]" in line:
                sec = line[1:line.index("]")].strip().lower()
            elif ":" in line and not line.startswith("//"):
                k, v = line.split(":", 1)
                out.setdefault(sec, {}).setdefault(k.strip().lower(), v.split("//")[0].strip())
        return out

    def flag(self, sec, key, default):
        v = self.ini.get(sec, {}).get(key, "")
        return v != "0" if v in ("0", "1") else default

    def colour(self, key):
        m = re.findall(r"\d+", self.ini.get("colours", {}).get(key, "") or self.ini.get("colors", {}).get(key, ""))
        return hexa([int(v[:4]) for v in m[:3]]) if len(m) >= 3 else None

    def image(self, name, frames=False):
        """(picture, pixels per osu! pixel). None: not in the skin. False: there, but deliberately empty."""
        name = name.replace("\\", "/").lower()
        for stem in (name, name + "-0", name + "0") if frames else (name,):
            for big, ext in ((2, "@2x.png"), (2, "@2x.jpg"), (1, ".png"), (1, ".jpg"), (1, ".jpeg")):
                raw = self.read(stem + ext)
                if raw is None:
                    continue
                try:
                    im = Image.open(io.BytesIO(raw), formats=FORMATS)
                    if im.width * im.height > Image.MAX_IMAGE_PIXELS:
                        continue
                    im = im.convert("RGBA")
                except Exception:           # Pillow raises all sorts for broken files
                    if not raw:
                        return False
                    continue
                a = im.getchannel("A")
                return (im, big) if min(im.size) > 2 and a.getextrema()[1] > 12 else False
        return None

    def sample(self, name):
        """Stereo float samples at 48 kHz. Empty: the skin wants silence. None: not in the skin."""
        for ext in ("wav", "ogg", "mp3"):
            raw = self.read(f"{name}.{ext}")
            if raw is not None:
                return decode(raw)
        return None


SILENCE = np.zeros((0, 2), dtype=np.float32)


def decode(raw):
    if len(raw) < 100:
        return SILENCE
    if raw[:4] == b"RIFF":
        try:
            with wave.open(io.BytesIO(raw)) as w:
                n, ch, sr = w.getsampwidth(), w.getnchannels(), w.getframerate()
                d = w.readframes(sr * 8)
            d = d[:len(d) // (n * ch) * n * ch]
            if n == 1:
                x = (np.frombuffer(d, np.uint8).astype(np.float32) - 128) / 128
            elif n == 2:
                x = np.frombuffer(d, "<i2").astype(np.float32) / 32768
            elif n == 3:
                b = np.frombuffer(d, np.uint8).reshape(-1, 3)
                x = ((b[:, 0].astype(np.int32) << 8 | b[:, 1].astype(np.int32) << 16 | b[:, 2].astype(np.int32) << 24) / 2 ** 31).astype(np.float32)
            else:
                x = (np.frombuffer(d, "<i4") / 2 ** 31).astype(np.float32)
            return tidy(x.reshape(-1, ch), sr)
        except (wave.Error, EOFError, ValueError, ZeroDivisionError):
            pass
    # Anything else goes through mpv. It is told which format to expect, so a playlist dressed up as a sound cannot open links.
    kind = "wav" if raw[:4] == b"RIFF" else "ogg" if raw[:4] == b"OggS" else "mp3" if raw[:3] == b"ID3" or (raw[0] == 0xFF and raw[1] & 0xE0 == 0xE0) else None
    if not kind or not shutil.which("mpv"):
        return None
    with tempfile.TemporaryDirectory() as t:
        src, out = os.path.join(t, "in"), os.path.join(t, "out.wav")
        with open(src, "wb") as f:
            f.write(raw)
        try:
            subprocess.run(["mpv", "--no-config", "--load-scripts=no", "--ytdl=no", "--no-video", "--really-quiet", "--demuxer=lavf", f"--demuxer-lavf-format={kind}", "--length=8",
                            "--audio-samplerate=48000", "--audio-channels=stereo", "--audio-format=s16", "--ao=pcm", f"--ao-pcm-file={out}", src],
                           timeout=15, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            with open(out, "rb") as f:
                d = f.read()[44:]
        except (OSError, subprocess.TimeoutExpired):
            return None
    return tidy(np.frombuffer(d[:len(d) // 4 * 4], "<i2").astype(np.float32).reshape(-1, 2) / 32768, SR)


def tidy(x, sr):
    """48 kHz stereo, no silence at the end, nothing that makes you jump."""
    x = np.repeat(x, 2, axis=1) if x.shape[1] == 1 else x[:, :2]
    if sr != SR and len(x):
        at = np.arange(int(len(x) * SR / sr)) * (sr / SR)
        x = np.stack([np.interp(at, np.arange(len(x)), x[:, c]) for c in (0, 1)], 1).astype(np.float32)
    loud = np.flatnonzero(np.abs(x).max(axis=1) > 0.004) if len(x) else []
    if not len(loud):
        return SILENCE
    x = np.array(x[:loud[-1] + 480], dtype=np.float32)
    m = len(x) // 2400 * 2400
    rms = float(np.sqrt((x[:m].reshape(-1, 2400, 2) ** 2).mean(axis=(1, 2))).max()) if m else float(np.sqrt((x ** 2).mean()))
    return x * min(1.0, 0.22 / max(rms, 1e-6))


# ------------------------------------------------------------------ what the desktop needs from it
def tint(im, colour):
    r, g, b, a = im.split()
    return Image.merge("RGBA", [c.point(lambda v, k=k: v * k // 255) for c, k in zip((r, g, b), rgb(colour))] + [a])


def luminance(c):
    return sum(w * ((v / 255) / 12.92 if v <= 10 else ((v / 255 + 0.055) / 1.055) ** 2.4) for w, v in zip((0.2126, 0.7152, 0.0722), c))


def readable(text, im, under=(26, 24, 32)):
    """The skin's text colour, unless it would vanish on this panel (laid over the dark backdrop): then white or black."""
    a = np.asarray(im.convert("RGBA"), dtype=np.float32)
    seen = a[..., 3] > 8
    if not seen.any():
        return text
    alpha = a[..., 3][seen].mean() / 255
    bg = a[..., :3][seen].mean(0) * alpha + np.array(under) * (1 - alpha)
    lb = luminance(bg)
    ratio = lambda c: (max(luminance(c), lb) + 0.05) / (min(luminance(c), lb) + 0.05)
    if ratio(rgb(text)) >= 3:
        return text
    return "#ffffff" if ratio((255, 255, 255)) >= ratio((0, 0, 0)) else "#000000"


def combos(skin):
    return [c for c in (skin.colour(f"combo{i}") for i in range(1, 9)) if c]


def digits(skin, prefix):
    """Ten pictures of equal height, each also with room for its shadow, and how much room that is; or None if this
    skin hides its numbers or draws whole circles with them."""
    got = [skin.image(f"{prefix}-{i}") for i in range(10)]
    if not all(got):
        return None
    k = max(b for _, b in got)
    ims = [im if b == k else im.resize((im.width * 2, im.height * 2), Image.LANCZOS) for im, b in got]
    H = max(i.height for i in ims)
    boxes = [i.getchannel("A").point(lambda v: 255 if v > 24 else 0).getbbox() for i in ims]
    if not all(boxes):
        return None
    tops, ends = [(H - i.height) // 2 + b[1] for i, b in zip(ims, boxes)], [(H - i.height) // 2 + b[3] for i, b in zip(ims, boxes)]
    top, end = min(tops), max(ends)
    if not 12 * k <= end - top <= 92 * k or max(b[2] - b[0] for b in boxes) > 92 * k:
        return None
    if len({hashlib.md5(i.crop(b).tobytes()).digest() for i, b in zip(ims, boxes)}) < 8:       # dots
        return None
    out, room = [], max(2, round((end - top) * 0.10))
    for im, b in zip(ims, boxes):
        w, h, y = b[2] - b[0] + 2, end - top + 2, (H - im.height) // 2 - top + 1
        g, large = Image.new("RGBA", (w, h)), Image.new("RGBA", (w + 2 * room, h + 2 * room))
        g.paste(im.crop((b[0], 0, b[2], im.height)), (1, y))
        large.paste(im.crop((b[0] - room, 0, b[2] + room, im.height)), (1, y + room))
        # a glow or a shadow runs out in that room instead of stopping at a straight line
        fx, fy = (np.clip(np.minimum(np.arange(n) + 1, n - np.arange(n)) / (room + 1), 0, 1) for n in large.size)
        large.putalpha(ImageChops.multiply(large.getchannel("A"), Image.fromarray((np.outer(fy, fx) * 255).astype(np.uint8))))
        out.append((g, large))
    return out, room / (end - top + 2)


def instafade(skin):
    """Some skins draw the whole circle with the number font. The digits are the bright part that differs, so keep the darkest of the ten."""
    got = [skin.image(f"{skin.ini.get('fonts', {}).get('hitcircleprefix') or 'default'}-{i}") for i in range(10)]
    if not all(got) or len({im.size for im, _ in got}) > 1 or min(got[0][0].size) / got[0][1] < 90 or max(got[0][0].size) > 1024:
        return None
    px = np.stack([np.asarray(im) for im, _ in got]).astype(np.int32)
    weight = (px[..., :3].sum(axis=-1) + 60) * px[..., 3]
    best = np.take_along_axis(px, weight.argmin(axis=0)[None, ..., None], axis=0)[0]
    return Image.fromarray(best.astype(np.uint8)), got[0][1]


def hit_circle(skin, combo):
    """(tinted circle, overlay, their size in osu! pixels, the circle without its colour or None), all square, or None if there is nothing to see."""
    c, o = skin.image("hitcircle"), skin.image("hitcircleoverlay", frames=True)
    whole = None
    if not c and not o:
        c = whole = instafade(skin)
        if not c:
            return None
    side = max(max(im.size) / k for im, k in filter(None, (c, o)))
    k = max(k for _, k in filter(None, (c, o)))
    px = min(1024, round(side * k))

    def square(g):
        s = Image.new("RGBA", (px, px))
        if g:
            im, q = g
            w, h = (max(1, round(v / q / side * px)) for v in im.size)
            s.paste(im.resize((w, h), Image.LANCZOS), ((px - w) // 2, (px - h) // 2))
        return s
    c, o = square(c), square(o)
    # nothing round reaches past the inscribed circle: fade out shadows that a skin cut off at the image's edge
    r = np.hypot(*np.meshgrid(*(np.arange(px) - (px - 1) / 2,) * 2)) / px
    edge = Image.fromarray((np.clip((0.5 - r) / 0.03, 0, 1) * 255).astype(np.uint8))
    for im in (c, o):
        im.putalpha(ImageChops.multiply(im.getchannel("A"), edge))
    both = np.asarray(ImageChops.lighter(c.getchannel("A"), o.getchannel("A")), dtype=np.float32)
    return (c if whole else tint(c, combo), o, side, None if whole else c) if both.mean() > 5 else None


def main_colour(im):
    """The colour of a picture that is both common and strong."""
    small = im.convert("RGB").resize((48, 27), Image.BOX)
    q = small.quantize(12, Image.Quantize.MEDIANCUT).convert("RGB")
    best = max(q.getcolors(4096), key=lambda nc: nc[0] ** 0.5 * (0.03 + (max(nc[1]) - min(nc[1])) / 255))
    return hexa(best[1])


def palette(hue, accent, combo, grey=False, hard=False):
    """The way osu! does it: every surface is one hue at 10 % saturation, only the lightness changes.
    hard (the Hard Rock mod): darker surfaces, brighter quiet text and a stronger accent, for more contrast."""
    s = 0.02 if grey else 0.10
    text = "#ffffff"
    L = (0.05, 0.08, 0.12, 0.18, 0.26) if hard else (0.10, 0.15, 0.20, 0.26, 0.33)
    if hard and not grey:
        h, sa, la = to_hsl(accent)
        accent = hsl(h, max(sa, 0.85), max(la, 0.62))
    return {"h": hue, "accent": accent, "combo": combo, "text": text, "dim": hsl(hue, 0.02 if grey else 0.25, 0.88 if hard else 0.74),
            "b6": hsl(hue, s, L[0]), "b5": hsl(hue, s, L[1]), "b4": hsl(hue, s, L[2]), "b3": hsl(hue, s, L[3]), "b2": hsl(hue, s, L[4]),
            "deep": hsl(hue, 0.05 if grey else 0.50, 0.17), "mid": hsl(hue + (0 if grey else 0.03), 0.06 if grey else 0.48, 0.32), "warm": hsl(hue + (0 if grey else 0.10), 0.08 if grey else 0.46, 0.40),
            "head": hsl(hue, 0.04 if grey else 0.32, 0.23), "head2": hsl(hue + (0 if grey else 0.06), 0.05 if grey else 0.36, 0.30)}


def panel_tints(accent, combo, grey):
    """osu! paints a skin's song panels pink and its difficulty panels blue. Here they take the skin's colours:
    songs the accent, difficulties the combo colour furthest from it (or a deeper accent if there is none)."""
    if grey:
        return "#a4a4b0", "#6e6e7c"
    h, s, _ = to_hsl(accent)
    s = max(s, 0.62)
    gap = lambda c: min(abs(to_hsl(c)[0] - h), 1 - abs(to_hsl(c)[0] - h)) if vivid(c) > 0.25 else -1
    far = max(combo, key=gap, default=None)
    if far and gap(far) > 0.11:
        h2, s2, _ = to_hsl(far)
        return hsl(h, s, 0.60), hsl(h2, max(s2, 0.62), 0.48)
    return hsl(h, s, 0.60), hsl(h, s, 0.40)


def menu_colours(combo, accent):
    """Five buttons in the skin's own colours. White text has to stay readable on them, and they must be easy to tell apart."""
    strong = [c for c in dict.fromkeys(combo) if vivid(c) > 0.25 and to_hsl(c)[2] > 0.12]
    hues = []
    for c in strong:
        if all(min(abs(to_hsl(c)[0] - to_hsl(o)[0]), 1 - abs(to_hsl(c)[0] - to_hsl(o)[0])) > 0.05 for o in hues):
            hues.append(c)
    if len(hues) < 3:           # one colour: fan out around it
        h, s, _ = to_hsl(hues[0] if hues else accent)
        s = min(s, 0.62) if vivid(hues[0] if hues else accent) > 0.12 else 0.03
        return [hsl(h + d, s, l) for d, l in ((0, 0.46), (0.06, 0.41), (0.12, 0.36), (-0.06, 0.42), (-0.12, 0.36))]
    out = []
    for i in range(5):
        h, s, l = to_hsl(hues[i % len(hues)])
        l = min(max(l, 0.36), 0.40 if 0.10 < h < 0.50 else 0.54) - 0.10 * (i // len(hues))     # yellow and green look lighter than they are
        out.append(hsl(h, min(s, 0.80), l))
    return out


# The parts of the desktop a skin dresses. The mixer can take each one from a different skin.
PARTS = {
    "colours": "Menu colours", "background": "Background", "circle": "Clock circle", "numbers": "Clock numbers",
    "pointer": "Pointer", "trail": "Pointer trail and smoke", "hits": "Hit bursts and grades", "songlist": "Song list",
    "leave": "Leave screen", "sounds": "Sounds", "mods": "Mod icons",
}
# pictures the widgets use, by the part they belong to: (key, the skin's name, may it have frames)
PICTURES = {
    "trail": [("trail", "cursortrail", 0), ("smoke", "cursor-smoke", 0)],
    "hits": [("hit300", "hit300", 1), ("hit100", "hit100", 1), ("hit50", "hit50", 1), ("hit0", "hit0", 1), ("lighting", "lighting", 0), ("star", "star2", 0),
             *((f"rank{g}", f"ranking-{n}", 0) for g, n in (("SS", "x"), ("SSH", "xh"), ("S", "s"), ("SH", "sh"), ("A", "a"), ("B", "b"), ("C", "c"), ("D", "d")))],
    "songlist": [("panel", "menu-button-background", 0), ("back", "menu-back", 1), ("random", "selection-random", 0), ("randomOver", "selection-random-over", 0),
                 ("mods", "selection-mods", 0), ("modsOver", "selection-mods-over", 0), ("options", "selection-options", 0), ("optionsOver", "selection-options-over", 0)],
    "leave": [("pauseStay", "pause-continue", 0), ("pauseRetry", "pause-retry", 0), ("pauseQuit", "pause-back", 0), ("pauseOverlay", "pause-overlay", 0)],
    # the desktop's mods, by osu!'s names for them
    "mods": [(f"mod{k}", f"selection-mod-{n}", 0) for k, n in (("HD", "hidden"), ("FL", "flashlight"), ("NC", "nightcore"), ("DC", "halftime"), ("RX", "relax"),
                                                             ("HR", "hardrock"), ("EZ", "easy"), ("DT", "doubletime"), ("AP", "relax2"))],
}


def build(skin, out, parts=None, opts=None, light=False):
    """Write everything the widgets and the daemon need into `out`; return the look.
    parts: part -> the Skin it comes from instead (None: Plectrum's own). opts: accent, sounds, spin, middle, hard.
    light: pictures and colours only (a skin for one screen), no sounds and no pointer."""
    os.makedirs(out)
    parts, opts = parts or {}, opts or {}

    def sk(part):
        return parts[part] if part in parts else skin
    col, bgs = sk("colours"), sk("background")
    ask = combos(col) if col else []
    look = {"name": skin.name if skin else "Triangles", "author": skin.author if skin else "", "images": {},
            "custom": any(s is not None for s in [skin, *parts.values()]),
            "mix": {k: (s.name if s else "Plectrum") for k, s in parts.items()}}

    def keep(key, im, scale=1, cap=1600, jpg=False):
        if im.width > cap or im.height > cap:
            k = cap / max(im.size)
            im, scale = im.resize((max(1, round(im.width * k)), max(1, round(im.height * k))), Image.LANCZOS), scale * k
        f = os.path.join(out, key + (".jpg" if jpg else ".png"))
        (im.convert("RGB").save(f, quality=93) if jpg else im.save(f, compress_level=3))
        look["images"][key] = {"src": "file://" + f, "w": round(im.width / scale, 2), "h": round(im.height / scale, 2)}

    def draw_large(job):
        key, im, size, width = job
        im = sharp(im, width)
        keep(key + "Big", im, im.width / size)

    back = None
    if bgs:
        back = bgs.image("menu-background")
        if back and back[0].getchannel("A").getextrema()[0] > 200 and min(back[0].size) >= 300:
            keep("background", back[0], 1, 3840, jpg=True)
        else:
            back = None
    accent = next((c for c in ask if vivid(c) > 0.28), None) or (main_colour(back[0]) if back else None)
    grey = False
    if col or back:
        if accent is None or vivid(accent) < 0.12:
            accent, grey = "#d8d8e0", not ask or all(vivid(c) < 0.12 for c in ask)
        h, s, l = to_hsl(accent)
        accent = hsl(h, s, min(max(l, 0.58), 0.86))
        base = main_colour(back[0]) if back else accent
        hue = to_hsl(base if vivid(base) > 0.10 else accent)[0]
    else:
        accent, hue = COMBO[0], 255 / 360
    own = opts.get("accent")
    if own and re.fullmatch(r"#[0-9a-fA-F]{6}", own):        # the colour you picked, over the skin's
        accent, grey = own.lower(), False
        if not back:
            hue = to_hsl(own)[0]
    combo = ask or ([own.lower()] + [c for c in COMBO[1:] if c != own.lower()] if own and re.fullmatch(r"#[0-9a-fA-F]{6}", own) else COMBO)
    look["colours"] = palette(hue, accent, combo, grey, opts.get("hard", False))
    look["menu"] = menu_colours(ask or [accent], accent) if col or own else MENU
    look["hard"] = bool(opts.get("hard"))
    large = []          # what the desktop's clock shows: (key, picture, its size in osu! pixels, how wide to draw it)

    cs = sk("circle")
    hc = hit_circle(cs, combo[0]) if cs else None
    if hc:
        look["circle"] = round(hc[2] / 118, 4)          # osu! draws a 118 px circle on a 128 px picture
        keep("circle", hc[0]), keep("overlay", hc[1])
        large += [(k, im, hc[2], BIG) for k, im in (("circle", hc[0]), ("overlay", hc[1])) if im.getchannel("A").getextrema()[1] > 2]
        if hc[3]:                                       # for circles in every combo colour: the taskbar's
            keep("plain", hc[3], cap=256)
        look["overlayAbove"] = cs.flag("general", "hitcircleoverlayabovenumber", True) and cs.flag("general", "hitcircleoverlayabovenumer", True)
    if cs:
        ap = cs.image("approachcircle")
        if ap:
            ring = tint(ap[0], combo[0])
            keep("approach", ring, ap[1])
            large.append(("approach", ring, ap[0].width / ap[1], BIG))
            keep("approachplain", ap[0], ap[1], cap=256)
        elif ap is False:
            look["noApproach"] = True
    ns = sk("numbers")
    if ns:
        fonts = ns.ini.get("fonts", {})
        font, room = digits(ns, fonts.get("hitcircleprefix") or "default") or digits(ns, fonts.get("scoreprefix") or "score") or ([], 0)
        for i, (im, wide) in enumerate(font):
            keep(f"digit{i}", im)
            large.append((f"digit{i}", wide, wide.width, round(wide.width / wide.height * BIG * 0.36)))
    with ThreadPoolExecutor(4) as pool:
        list(pool.map(draw_large, large))
    for i in range(10 if ns and font else 0):           # that room lies outside the digit
        d = look["images"][f"digit{i}Big"]
        d.update(w=look["images"][f"digit{i}"]["w"], h=look["images"][f"digit{i}"]["h"], room=round(room, 4))
    panels = None
    for part, pics in PICTURES.items():
        ps = sk(part)
        if not ps or (light and part == "mods"):
            continue
        for key, name, frames in pics:
            got = ps.image(name, frames)
            if got and key == "panel":     # the text goes where the art starts, so drop empty columns at the sides
                cols = np.nonzero(np.asarray(got[0].getchannel("A")).max(0) > 8)[0]
                got = (got[0].crop((cols[0], 0, cols[-1] + 1, got[0].height)), got[1]) if cols.size else None
            if got:
                keep(key, *got, cap=2560 if key == "pauseOverlay" else 1600)
                if key == "panel":          # songs and difficulties in the skin's colours; the chosen one keeps the picture's own
                    first, second = panel_tints(accent, combo, grey)
                    songs, diffs = tint(got[0], first), tint(got[0], second)
                    keep("panelSet", songs, got[1])
                    keep("panelSub", diffs, got[1])
                    panels = got[0], songs
    ls = sk("songlist")
    look["activeText"] = (ls.colour("songselectactivetext") if ls else None) or "#000000"
    look["inactiveText"] = (ls.colour("songselectinactivetext") if ls else None) or "#ffffff"
    if panels:
        look["activeText"] = readable(look["activeText"], panels[0])
        look["inactiveText"] = readable(look["inactiveText"], panels[1])
    if light:
        return look

    ss, picks = sk("sounds"), opts.get("sounds") or {}
    sounds, done = {}, {}
    for event, names in SOUNDS.items():
        pick = picks.get(event, "")
        if pick == "plectrum":
            continue
        if pick == "silent":
            sounds[event] = np.zeros((0, 2), np.int16)
            continue
        if not ss:
            continue
        for n in ([pick[2:]] if pick.startswith("s:") else names):
            if n not in done:
                done[n] = ss.sample(n)
            if done[n] is not None and not (event in AUDIBLE and not len(done[n]) and not pick):
                sounds[event] = (done[n] * 32767).clip(-32768, 32767).astype(np.int16)
                break
    np.savez(os.path.join(out, "sounds.npz"), **sounds)
    look["sounds"] = len(sounds)
    ps = sk("pointer")
    cur = ps.image("cursor") if ps else None
    alone = ps and not cur      # some skins leave the cursor empty and draw it all in cursormiddle
    if alone:
        cur = ps.image("cursormiddle")
    if cur:
        mid = ps.image("cursormiddle") if opts.get("middle", True) and not alone else None
        centre = ps.flag("general", "cursorcentre", True)
        if mid:
            k = max(cur[1], mid[1])
            w, h = (max(int(a / cur[1] * k), int(b / mid[1] * k)) for a, b in zip(cur[0].size, mid[0].size))
            im = Image.new("RGBA", (w, h))
            for p, q in (cur, mid):
                p = p.resize((round(p.width / q * k), round(p.height / q * k)), Image.LANCZOS) if q != k else p
                im.alpha_composite(p, ((w - p.width) // 2, (h - p.height) // 2) if centre else (0, 0))
            cur = (im, k)
        spin = {"spin": True, "still": False}.get(opts.get("spin"), ps.flag("general", "cursorrotate", True))
        look["_cursor"] = (cur[0], centre, spin)
    return look


# ------------------------------------------------------------------ the collection
def osu_folders():
    """Where osu! keeps its skins on Linux (wine, osu-winello, Lutris), plus `skins =` in band.conf."""
    from places import osu_installs
    spots = osu_installs()
    cp = configparser.ConfigParser(inline_comment_prefixes=("#",))
    try:
        cp.read(os.path.join(CONF, "plectrum", "band.conf"))
        extra = [os.path.expanduser(p.strip()) for p in cp.get("band", "skins", fallback="").split(";") if p.strip()]
    except configparser.Error:
        extra = []
    return list(dict.fromkeys(os.path.realpath(d) for d in [f"{s}/Skins" for s in spots if s] + extra if os.path.isdir(d)))


def collection():
    """id -> path. Ids are hashes, so whatever a skin is called it is safe to pass around."""
    found = []
    for folder in [SKINS] + osu_folders():
        try:
            for e in sorted(os.scandir(folder), key=lambda e: e.name.lower()):
                if e.name.lower().endswith(".osk") or (e.is_dir() and any(os.path.exists(os.path.join(e.path, n)) for n in ("skin.ini", "Skin.ini", "cursor.png", "hitcircle.png"))):
                    found.append(e.path)
        except OSError:
            pass
    return {hashlib.sha1(p.encode("utf-8", "surrogateescape")).hexdigest()[:10]: p for p in found[:1500]}


def card(sid, path):
    """Name, colours and a small hit circle for the skin picker, remembered until the skin changes."""
    stamp = f"{sid}-{int(os.path.getmtime(path))}"
    info = os.path.join(CACHE, stamp + ".json")
    try:
        with open(info) as f:
            return json.load(f)
    except (OSError, ValueError):
        pass
    s = Skin(path)
    c = combos(s) or COMBO
    d = {"id": sid, "name": s.name, "author": s.author, "combo": c[:5], "thumb": ""}
    hc = hit_circle(s, c[0])
    if hc:
        im = hc[0]
        one = s.image((s.ini.get("fonts", {}).get("hitcircleprefix") or "default") + "-1")
        if one and max(one[0].size) / one[1] < 90:
            k = im.width / hc[2] / one[1]
            n = one[0].resize((max(1, round(one[0].width * k)), max(1, round(one[0].height * k))), Image.LANCZOS)
            full = Image.new("RGBA", im.size)
            full.paste(n, ((im.width - n.width) // 2, (im.height - n.height) // 2))
            im = Image.alpha_composite(im, full)
        im = Image.alpha_composite(im, hc[1]).resize((128, 128), Image.LANCZOS)
        d["thumb"] = "file://" + os.path.join(CACHE, stamp + ".png")
        im.save(os.path.join(CACHE, stamp + ".png"))
    with open(info, "w") as f:
        json.dump(d, f)
    return d


def listing():
    os.makedirs(CACHE, exist_ok=True)

    def safe(kv):
        try:
            return card(*kv)
        except Exception as e:
            print(f"{kv[1]}: {e}", file=sys.stderr)
    with ThreadPoolExecutor(4) as pool:
        got = [c for c in pool.map(safe, collection().items()) if c]
    return [{"id": "default", "name": "Triangles", "author": "Plectrum", "combo": COMBO, "thumb": ""}] + sorted(got, key=lambda c: c["name"].lower())


def add(path, name=None):
    """Copy an .osk into the collection. Raises ValueError with something a person can read."""
    try:
        s = Skin(path)
    except (OSError, zipfile.BadZipFile) as e:
        raise ValueError(f"{os.path.basename(path)} is not an osu! skin") from e
    if not any(re.match(r"(skin\.ini|cursor(@2x)?\.png|hitcircle(@2x)?\.png|menu-.*|.*hitnormal\.\w+)$", f) for f in s.files):
        raise ValueError(f"{os.path.basename(path)} is not an osu! skin")
    if os.path.isdir(path):
        return os.path.realpath(path)
    os.makedirs(SKINS, exist_ok=True)
    name = re.sub(r"[\x00-\x1f/\\]", "", re.sub(r"\.osk$|\.zip$", "", name or os.path.basename(path), flags=re.I)).strip().lstrip(".")[:120] or "skin"
    to = os.path.join(SKINS, name + ".osk")
    if os.path.realpath(path) != os.path.realpath(to):
        shutil.copyfile(path, to)
    return to


def current():
    try:
        with open(os.path.join(HOME, "look.json")) as f:
            return json.load(f)
    except (OSError, ValueError):
        return None


PREFS = os.path.join(CONF, "plectrum", "skins.json")       # the mix, the sound for each event, loadouts and favourites
SCREENS = os.path.join(os.path.dirname(CACHE), "screens")   # looks for a single screen


def prefs():
    try:
        with open(PREFS) as f:
            p = json.load(f)
        return p if isinstance(p, dict) else {}
    except (OSError, ValueError):
        return {}


def save_prefs(p):
    os.makedirs(os.path.dirname(PREFS), exist_ok=True)
    with open(PREFS + ".new", "w") as f:
        json.dump(p, f, indent=1, ensure_ascii=False)
    os.replace(PREFS + ".new", PREFS)


def options():
    """What band.conf and the mix say about building a look."""
    cp = configparser.ConfigParser(inline_comment_prefixes=("#",))
    try:
        cp.read(os.path.join(CONF, "plectrum", "band.conf"))
    except configparser.Error:
        pass

    def get(k, d=""):
        try:
            return cp.get("band", k, fallback=d).strip()
        except configparser.Error:
            return d
    mods = {m.strip().upper() for m in get("mods").split(",") if m.strip()}
    picks = prefs().get("sounds")
    accent = get("accent").lstrip("#")         # kept without its #, which band.conf would take for a comment
    return {"accent": "#" + accent if re.fullmatch(r"[0-9a-fA-F]{6}", accent) else "", "spin": get("cursor_spin", "skin"), "middle": get("cursor_middle", "yes").lower() not in ("no", "off", "false", "0"),
            "hard": "HR" in mods, "sounds": {str(k): str(v) for k, v in picks.items()} if isinstance(picks, dict) else {}}


def mixed(have):
    """part -> path of the skin it comes from (None: Plectrum's own), for the parts you took from other skins."""
    ids = prefs().get("parts")
    out = {}
    for part, sid in (ids.items() if isinstance(ids, dict) else []):
        if part in PARTS and (sid == "default" or sid in have):
            out[part] = None if sid == "default" else have[sid]
    return out


class Opener:
    """Each skin read once, however many parts it gives."""
    def __init__(self):
        self.done = {}

    def __call__(self, path):
        if path and path not in self.done:
            self.done[path] = Skin(path)
        return self.done.get(path)


@contextlib.contextmanager
def alone():
    """One skin at a time, whoever asks: the daemon, the installer or a terminal. Each of them clears away what the others made."""
    os.makedirs(HOME, exist_ok=True)
    with open(os.path.join(HOME, "skin.lock"), "w") as f:
        fcntl.flock(f, fcntl.LOCK_EX)
        yield


def use(what):
    with alone():
        return dress(what)


def dress(what):
    import theme
    path = None
    if what == "random":
        import random
        now = (current() or {}).get("id")
        what = random.choice([i for i in ["default", *collection()] if i != now] or ["default"])
    have = collection()
    if what != "default":
        path = have.get(what) or next((p for p in have.values() if os.path.basename(p).lower().removesuffix(".osk") == what.lower()), None)
        if not path and os.path.exists(what):
            path = add(what)
            have = collection()
        if not path:
            named = [c["id"] for c in listing() if c["name"].lower() == what.lower()]
            if not named:
                raise ValueError(f"There is no skin called {what}")
            if named[0] == "default":
                what = "default"
            else:
                path = have.get(named[0]) or collection()[named[0]]
    sid = hashlib.sha1(path.encode("utf-8", "surrogateescape")).hexdigest()[:10] if path else "default"
    key = f"{time.time_ns() // 1000000:x}"[-8:]         # a new name every time, because KDE and Qt remember old files by name
    os.makedirs(LOOKS, exist_ok=True)
    out = os.path.join(LOOKS, key)
    try:
        opened, mix = Opener(), mixed(have)
        look = build(opened(path), out, {k: opened(v) for k, v in mix.items()}, options())
        look.update(id=sid, key=key, dir=out, parts={k: (hashlib.sha1(v.encode("utf-8", "surrogateescape")).hexdigest()[:10] if v else "default") for k, v in mix.items()})
        theme.write(look, look.pop("_cursor", None), out)
    except Exception:
        theme.remove(key)
        raise
    tmp = os.path.join(HOME, "look.json.new")
    with open(tmp, "w") as f:
        json.dump(look, f)
    old = (current() or {}).get("key")
    os.replace(tmp, os.path.join(HOME, "look.json"))
    for k in os.listdir(LOOKS):                         # open windows may still show the previous one
        if k not in (key, old):
            theme.remove(k)
    return look


def screen_look(sid):
    """The pictures and colours of one skin, for a screen that wears a different skin from the rest of the desktop."""
    path = collection().get(sid)
    if not path:
        raise ValueError("That skin is gone")
    stamp = f"{sid}-{int(os.path.getmtime(path))}-2"        # 2: with the clock's large pictures
    out = os.path.join(SCREENS, stamp)
    try:
        with open(out + ".json") as f:
            return json.load(f)
    except (OSError, ValueError):
        pass
    os.makedirs(SCREENS, exist_ok=True)
    old = sorted((e for e in os.scandir(SCREENS) if e.name.endswith(".json")), key=lambda e: e.stat().st_mtime)
    for e in old[:-24]:                                 # keep the last couple of dozen
        shutil.rmtree(e.path[:-5], ignore_errors=True)
        os.remove(e.path)
    shutil.rmtree(out, ignore_errors=True)
    look = build(Skin(path), out, light=True)
    look.update(id=sid, key="screen-" + stamp, dir=out)
    with open(out + ".json", "w") as f:
        json.dump(look, f)
    return look


def fetch(url):
    """Download an .osk from a link into the collection; return its card."""
    import urllib.request
    from urllib.parse import unquote, urlparse
    url = url.strip()
    u = urlparse(url)
    if u.scheme not in ("http", "https") or not u.netloc:
        raise ValueError("That is not a web link")
    os.makedirs(SKINS, exist_ok=True)
    fd, tmp = tempfile.mkstemp(suffix=".part", prefix=".", dir=SKINS)
    try:
        req = urllib.request.Request(url, headers={"User-Agent": "Plectrum/1 (skin installer)", "Accept": "*/*"})
        with urllib.request.urlopen(req, timeout=30) as r, os.fdopen(fd, "wb") as f:
            m = re.search(r"filename\*?=(?:UTF-8'')?\"?([^\";]+)", r.headers.get("Content-Disposition", ""), re.I)
            name = unquote(m.group(1)) if m else unquote(os.path.basename(urlparse(r.geturl()).path))
            got = 0
            while chunk := r.read(1 << 16):
                got += len(chunk)
                if got > 200 << 20:
                    raise ValueError("That file is too big to be a skin")
                f.write(chunk)
        with open(tmp, "rb") as f:
            if f.read(2) != b"PK":
                raise ValueError("That link does not give an osu! skin (.osk). Try the link of the download button itself.")
        dest = add(tmp, name if re.search(r"\.(osk|zip)$", name, re.I) else (name or "skin") + ".osk")
    except OSError as e:
        raise ValueError(f"The download did not work: {getattr(e, 'reason', None) or e}") from e
    finally:
        if os.path.exists(tmp):
            os.remove(tmp)
    sid = hashlib.sha1(dest.encode("utf-8", "surrogateescape")).hexdigest()[:10]
    return card(sid, dest)


def sound_skin():
    """The skin the desktop's sounds come from: the one mixed in for sounds, else the one you wear."""
    have = collection()
    mix = mixed(have)
    if "sounds" in mix:
        return Skin(mix["sounds"]) if mix["sounds"] else None
    sid = (current() or {}).get("id")
    return Skin(have[sid]) if sid in have else None


def samples():
    s = sound_skin()
    if not s:
        return []
    return sorted({k.rsplit(".", 1)[0] for k in s.files if "/" not in k and re.fullmatch(r"[a-z0-9_\-]+\.(wav|ogg|mp3)", k)})[:400]


# what an export copies for each part, by file name without @2x and extension
EXPORT = {
    "background": r"menu-background", "circle": r"hitcircle|hitcircleoverlay(-\d+)?|approachcircle", "pointer": r"cursor|cursormiddle",
    "trail": r"cursortrail|cursor-smoke", "hits": r"hit(300|100|50|0)(-\d+)?|lighting|star2|ranking-(x|xh|s|sh|a|b|c|d)",
    "songlist": r"menu-button-background|menu-back(-\d+)?|selection-(random|mods|options)(-over)?", "leave": r"pause-(continue|retry|back|overlay)",
    "mods": r"selection-mod-[a-z0-9]+",
}


def export(name, folder):
    """The skin you wear, with the parts mixed in, as one .osk file that osu! and osu!lazer can use too."""
    have, cur = collection(), current() or {}
    opened = Opener()
    base = opened(have.get(cur.get("id")))
    parts = {k: opened(v) for k, v in mixed(have).items()}

    def sk(part):
        return parts[part] if part in parts else base
    files = {}
    for part, pat in EXPORT.items():
        sp = sk(part)
        if sp:
            rx = re.compile(f"(?:{pat})(@2x)?\\.(png|jpg|jpeg)")
            for k in sp.files:
                if "/" not in k and rx.fullmatch(k) and (data := sp.read(k)) is not None:
                    files[k] = data
    ns, overlap = sk("numbers"), None
    if ns:
        fonts = ns.ini.get("fonts", {})
        for prefix in (fonts.get("hitcircleprefix") or "default", fonts.get("scoreprefix") or "score"):
            prefix = prefix.replace("\\", "/").lower()
            got = {}
            for d in range(10):
                for ext in ("@2x.png", ".png"):
                    if (data := ns.read(f"{prefix}-{d}{ext}")) is not None:
                        got[f"default-{d}{ext}"] = data
            if len({n.split("-")[1][0] for n in got}) == 10:
                files.update(got)
                overlap = fonts.get("hitcircleoverlap")
                break
    ss = sk("sounds")
    if ss:
        for k in ss.files:
            if "/" not in k and re.fullmatch(r"[a-z0-9_\-]+\.(wav|ogg|mp3)", k) and (data := ss.read(k)) is not None:
                files[k] = data
    if sum(map(len, files.values())) > 300 << 20:
        raise ValueError("That mix is too big to export")
    title = re.sub(r"[^\w .,()&+'!-]", "", name).strip()[:60] or "Plectrum mix"
    ini = ["[General]", f"Name: {title}", "Author: Plectrum mix", "Version: latest"]
    if (ps := sk("pointer")):
        ini += [f"CursorCentre: {int(ps.flag('general', 'cursorcentre', True))}", f"CursorRotate: {int(ps.flag('general', 'cursorrotate', True))}"]
    if (cs := sk("circle")):
        ini.append(f"HitCircleOverlayAboveNumber: {int(cs.flag('general', 'hitcircleoverlayabovenumber', True))}")
    ini += ["", "[Colours]"]
    col = sk("colours")
    for i, c in enumerate(combos(col) if col else COMBO, 1):
        ini.append(f"Combo{i}: " + ",".join(map(str, rgb(c))))
    ls = sk("songlist")
    for key, label in (("songselectactivetext", "SongSelectActiveText"), ("songselectinactivetext", "SongSelectInactiveText")):
        if ls and (c := ls.colour(key)):
            ini.append(f"{label}: " + ",".join(map(str, rgb(c))))
    ini += ["", "[Fonts]", "HitCirclePrefix: default"] + ([f"HitCircleOverlap: {int(overlap)}"] if overlap and overlap.lstrip("-").isdigit() else [])
    os.makedirs(folder, exist_ok=True)
    to = os.path.join(folder, title + ".osk")
    n = 2
    while os.path.exists(to):
        to, n = os.path.join(folder, f"{title} ({n}).osk"), n + 1
    with zipfile.ZipFile(to + ".part", "w", zipfile.ZIP_DEFLATED) as z:
        z.writestr("skin.ini", "\n".join(ini) + "\n")
        for k, data in sorted(files.items()):
            z.writestr(k, data, compress_type=zipfile.ZIP_STORED if k.endswith((".png", ".jpg", ".jpeg", ".ogg", ".mp3")) else zipfile.ZIP_DEFLATED)
    os.replace(to + ".part", to)
    return to


if __name__ == "__main__":
    do, args = (sys.argv[1] if len(sys.argv) > 1 else ""), sys.argv[2:]
    try:
        if do == "list":
            print(json.dumps(listing(), ensure_ascii=False))
        elif do == "add" and args:
            for a in args:
                print(hashlib.sha1(add(a).encode("utf-8", "surrogateescape")).hexdigest()[:10])
        elif do == "use" and args:
            print(use(args[0])["key"])
        elif do == "fetch" and args:
            print(json.dumps(fetch(args[0]), ensure_ascii=False))
        elif do == "export" and len(args) == 2:
            print(export(*args))
        elif do == "screen" and args:
            print(json.dumps(screen_look(args[0]), ensure_ascii=False))
        elif do == "samples":
            print(json.dumps(samples()))
        else:
            sys.exit(__doc__)
    except ValueError as e:
        sys.exit(str(e))
