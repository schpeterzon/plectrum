#!/usr/bin/env python3
"""Turns an osu! skin (.osk file or folder) into a look for the whole desktop.

    skin.py list            every skin we can find, as JSON
    skin.py add FILE...     copy .osk files into the collection, print their ids
    skin.py use ID|FILE     build the look and make it the current one

Skins come from strangers on the internet. Pictures are decoded and saved again, sounds are decoded to
plain samples, nothing else leaves the archive, and no path inside it is ever used as a file name.
"""
import colorsys
import configparser
import glob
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

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter

DATA = os.environ.get("XDG_DATA_HOME") or os.path.expanduser("~/.local/share")
CONF = os.environ.get("XDG_CONFIG_HOME") or os.path.expanduser("~/.config")
CACHE = os.path.join(os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache"), "plectrum", "skins")
HOME = os.path.join(DATA, "plectrum")
SKINS = os.path.join(HOME, "skins")
LOOKS = os.path.join(HOME, "looks")
SR = 48000
Image.MAX_IMAGE_PIXELS = 48_000_000         # Pillow refuses anything above twice this
MAX_FILE, MAX_FILES = 64 << 20, 20000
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
    """Ten pictures of equal height, or None if this skin hides its numbers or draws whole circles with them."""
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
    out = []
    for im, b in zip(ims, boxes):
        g = Image.new("RGBA", (b[2] - b[0] + 2, end - top + 2))
        g.paste(im.crop((b[0], 0, b[2], im.height)), (1, (H - im.height) // 2 - top + 1))
        out.append(g)
    return out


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
    """(tinted circle, overlay) as squares of the same size in osu! pixels, or None if there is nothing to see."""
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
    return (c if whole else tint(c, combo), o, side) if both.mean() > 5 else None


def main_colour(im):
    """The colour of a picture that is both common and strong."""
    small = im.convert("RGB").resize((48, 27), Image.BOX)
    q = small.quantize(12, Image.Quantize.MEDIANCUT).convert("RGB")
    best = max(q.getcolors(4096), key=lambda nc: nc[0] ** 0.5 * (0.03 + (max(nc[1]) - min(nc[1])) / 255))
    return hexa(best[1])


def palette(hue, accent, combo, grey=False):
    """The way osu! does it: every surface is one hue at 10 % saturation, only the lightness changes."""
    s = 0.02 if grey else 0.10
    text = "#ffffff"
    return {"h": hue, "accent": accent, "combo": combo, "text": text, "dim": hsl(hue, 0.02 if grey else 0.25, 0.74),
            "b6": hsl(hue, s, 0.10), "b5": hsl(hue, s, 0.15), "b4": hsl(hue, s, 0.20), "b3": hsl(hue, s, 0.26), "b2": hsl(hue, s, 0.33),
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


def build(skin, out):
    """Write everything the widgets and the daemon need into `out`; return the look."""
    os.makedirs(out)
    ask = combos(skin) if skin else []
    look = {"name": skin.name if skin else "Triangles", "author": skin.author if skin else "", "custom": bool(skin), "images": {}}

    def keep(key, im, scale=1, cap=1600, jpg=False):
        if im.width > cap or im.height > cap:
            k = cap / max(im.size)
            im, scale = im.resize((max(1, round(im.width * k)), max(1, round(im.height * k))), Image.LANCZOS), scale * k
        f = os.path.join(out, key + (".jpg" if jpg else ".png"))
        (im.convert("RGB").save(f, quality=93) if jpg else im.save(f, compress_level=3))
        look["images"][key] = {"src": "file://" + f, "w": round(im.width / scale, 2), "h": round(im.height / scale, 2)}

    back = None
    if skin:
        back = skin.image("menu-background")
        if back and back[0].getchannel("A").getextrema()[0] > 200 and min(back[0].size) >= 300:
            keep("background", back[0], 1, 3840, jpg=True)
        else:
            back = None
    accent = next((c for c in ask if vivid(c) > 0.28), None) or (main_colour(back[0]) if back else None)
    grey = False
    if skin:
        if accent is None or vivid(accent) < 0.12:
            accent, grey = "#d8d8e0", not ask or all(vivid(c) < 0.12 for c in ask)
        h, s, l = to_hsl(accent)
        accent = hsl(h, s, min(max(l, 0.58), 0.86))
        base = main_colour(back[0]) if back else accent
        hue = to_hsl(base if vivid(base) > 0.10 else accent)[0]
    else:
        accent, hue = COMBO[0], 255 / 360
    combo = ask or COMBO
    look["colours"] = palette(hue, accent, combo, grey)
    look["menu"] = menu_colours(ask or [accent], accent) if skin else MENU
    if not skin:
        look["images"] = {}
        np.savez(os.path.join(out, "sounds.npz"))
        return look

    hc = hit_circle(skin, combo[0])
    if hc:
        look["circle"] = round(hc[2] / 118, 4)          # osu! draws a 118 px circle on a 128 px picture
        keep("circle", hc[0]), keep("overlay", hc[1])
        look["overlayAbove"] = skin.flag("general", "hitcircleoverlayabovenumber", True) and skin.flag("general", "hitcircleoverlayabovenumer", True)
    fonts = skin.ini.get("fonts", {})
    font = digits(skin, fonts.get("hitcircleprefix") or "default") or digits(skin, fonts.get("scoreprefix") or "score")
    if font:
        for i, im in enumerate(font):
            keep(f"digit{i}", im)
    ap = skin.image("approachcircle")
    if ap:
        keep("approach", tint(ap[0], combo[0]), ap[1])
    elif ap is False:
        look["noApproach"] = True
    for key, name, frames in (
            ("trail", "cursortrail", 0), ("hit300", "hit300", 1), ("hit100", "hit100", 1), ("hit50", "hit50", 1),
            ("panel", "menu-button-background", 0), ("back", "menu-back", 1),
            ("random", "selection-random", 0), ("randomOver", "selection-random-over", 0), ("mods", "selection-mods", 0), ("modsOver", "selection-mods-over", 0),
            ("options", "selection-options", 0), ("optionsOver", "selection-options-over", 0),
            ("pauseStay", "pause-continue", 0), ("pauseRetry", "pause-retry", 0), ("pauseQuit", "pause-back", 0), ("pauseOverlay", "pause-overlay", 0)):
        got = skin.image(name, frames)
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
    look["activeText"] = skin.colour("songselectactivetext") or "#000000"
    look["inactiveText"] = skin.colour("songselectinactivetext") or "#ffffff"
    if "panel" in look["images"]:
        look["activeText"] = readable(look["activeText"], panels[0])
        look["inactiveText"] = readable(look["inactiveText"], panels[1])

    sounds, done = {}, {}
    for event, names in SOUNDS.items():
        for n in names:
            if n not in done:
                done[n] = skin.sample(n)
            if done[n] is not None and not (event in AUDIBLE and not len(done[n])):
                sounds[event] = (done[n] * 32767).clip(-32768, 32767).astype(np.int16)
                break
    np.savez(os.path.join(out, "sounds.npz"), **sounds)
    look["sounds"] = len(sounds)
    cur, mid = skin.image("cursor"), skin.image("cursormiddle")
    if cur:
        centre = skin.flag("general", "cursorcentre", True)
        if mid:
            k = max(cur[1], mid[1])
            w, h = (max(int(a / cur[1] * k), int(b / mid[1] * k)) for a, b in zip(cur[0].size, mid[0].size))
            im = Image.new("RGBA", (w, h))
            for p, q in (cur, mid):
                p = p.resize((round(p.width / q * k), round(p.height / q * k)), Image.LANCZOS) if q != k else p
                im.alpha_composite(p, ((w - p.width) // 2, (h - p.height) // 2) if centre else (0, 0))
            cur = (im, k)
        look["_cursor"] = (cur[0], centre, skin.flag("general", "cursorrotate", True))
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
    from concurrent.futures import ThreadPoolExecutor
    os.makedirs(CACHE, exist_ok=True)

    def safe(kv):
        try:
            return card(*kv)
        except Exception as e:
            print(f"{kv[1]}: {e}", file=sys.stderr)
    with ThreadPoolExecutor(4) as pool:
        got = [c for c in pool.map(safe, collection().items()) if c]
    return [{"id": "default", "name": "Triangles", "author": "Plectrum", "combo": COMBO, "thumb": ""}] + sorted(got, key=lambda c: c["name"].lower())


def add(path):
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
    name = re.sub(r"\.osk$|\.zip$", "", os.path.basename(path), flags=re.I).lstrip(".") or "skin"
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


def use(what):
    import theme
    path = None
    if what == "random":
        import random
        now = (current() or {}).get("id")
        what = random.choice([i for i in ["default", *collection()] if i != now] or ["default"])
    if what != "default":
        have = collection()
        path = have.get(what) or next((p for p in have.values() if os.path.basename(p).lower().removesuffix(".osk") == what.lower()), None)
        if not path and os.path.exists(what):
            path = add(what)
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
        look = build(Skin(path) if path else None, out)
        look.update(id=sid, key=key, dir=out)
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
        else:
            sys.exit(__doc__)
    except ValueError as e:
        sys.exit(str(e))
