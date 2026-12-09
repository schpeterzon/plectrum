#!/usr/bin/env python3
"""Builds everything under theme/: the Plasma style, the standard pointer, the notification sounds and the icon.
(Colours, window frames and the rest are made on your computer, from the skin: band/theme.py.)

Needs numpy, pillow and ffmpeg. You only need this to change the artwork; the results are included.
"""
import json
import math
import os
import re
import shutil
import subprocess
import sys
import wave

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "theme")
sys.path.insert(0, os.path.join(ROOT, "band"))
import synth  # noqa: E402
from theme import write_xcursor  # noqa: E402


def put(path, text):
    path = os.path.join(OUT, path)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w") as f:
        f.write(text)


# ------------------------------------------------------------------ svg helpers
def svg(w, h, body, defs=""):
    style = """<style type="text/css" id="current-color-scheme">.ColorScheme-Text{color:#ffffff;}.ColorScheme-Background{color:#24222a;}
.ColorScheme-Highlight{color:#ff66ab;}.ColorScheme-NeutralText{color:#ffcc22;}.ColorScheme-ViewBackground{color:#18171c;}</style>"""
    return (f'<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="{w}" height="{h}" viewBox="0 0 {w} {h}">'
            f"<defs>{style}{defs}</defs>\n{body}\n</svg>\n")


FALL = [(0, 1.0), (0.12, 0.80), (0.27, 0.55), (0.45, 0.30), (0.65, 0.12), (0.83, 0.03), (1, 0.0)]     # soft shadow edge


def frame(pre, ox, oy, r, mid, fill, line="", lw=1.0):
    """A rounded box cut into the nine pieces Plasma wants. fill/line are svg paint attributes."""
    s = 2 * r + mid
    cut = [(0, r), (r, mid), (r + mid, r)]
    names = [["topleft", "top", "topright"], ["left", "center", "right"], ["bottomleft", "bottom", "bottomright"]]
    out = []
    for j, (y, h) in enumerate(cut):
        for i, (x, w) in enumerate(cut):
            X, Y = ox + x, oy + y
            n = names[j][i]
            if n in ("topleft", "topright", "bottomleft", "bottomright"):
                cx, cy = X + (w if i == 0 else 0), Y + (h if j == 0 else 0)
                ex, ey = (X if i == 0 else X + w), (Y if j == 0 else Y + h)
                sweep = 1 if (i == 0) == (j == 0) else 0
                d = f"M{cx} {cy} L{ex} {cy} A{r} {r} 0 0 {sweep} {cx} {ey} Z"
                g = f'<path d="{d}" {fill}/>'
                if line:
                    q = r - lw / 2
                    sx, sy = (cx - q if i == 0 else cx + q), (cy - q if j == 0 else cy + q)
                    g += f'<path d="M{sx} {cy} A{q} {q} 0 0 {sweep} {cx} {sy}" fill="none" stroke-width="{lw}" {line}/>'
            else:
                g = f'<rect x="{X}" y="{Y}" width="{w}" height="{h}" {fill}/>'
                if line and n != "center":
                    lx, ly, w2, h2 = {"top": (X, Y, w, lw), "bottom": (X, Y + h - lw, w, lw), "left": (X, Y, lw, h), "right": (X + w - lw, Y, lw, h)}[n]
                    g += f'<rect x="{lx}" y="{ly}" width="{w2}" height="{h2}" {line.replace("stroke", "fill")}/>'
            # an invisible rect keeps every piece exactly its nominal size
            out.append(f'<g id="{pre}{n}"><rect x="{X}" y="{Y}" width="{w}" height="{h}" fill="#000" fill-opacity="0"/>{g}</g>')
    return "\n".join(out), s


def shadow(ox, oy, ext, alpha):
    """Plasma shadow pieces around nothing in particular; returns (body, defs)."""
    stops = "".join(f'<stop offset="{o}" stop-color="#000" stop-opacity="{a * alpha:.3f}"/>' for o, a in FALL)
    defs, body, k = "", "", 8
    at = {"topleft": (0, 0, ext, ext), "top": (ext, 0, k, ext), "topright": (ext + k, 0, ext, ext), "left": (0, ext, ext, k), "center": (ext, ext, k, k),
          "right": (ext + k, ext, ext, k), "bottomleft": (0, ext + k, ext, ext), "bottom": (ext, ext + k, k, ext), "bottomright": (ext + k, ext + k, ext, ext)}
    for n, (x, y, w, h) in at.items():
        x, y, gid = x + ox, y + oy, f"sh-{n}"
        if n == "center":
            paint = 'fill-opacity="0"'
        elif n in ("top", "bottom", "left", "right"):
            x1, y1, x2, y2 = {"top": (x, y + h, x, y), "bottom": (x, y, x, y + h), "left": (x + w, y, x, y), "right": (x, y, x + w, y)}[n]
            defs += f'<linearGradient id="{gid}" gradientUnits="userSpaceOnUse" x1="{x1}" y1="{y1}" x2="{x2}" y2="{y2}">{stops}</linearGradient>'
            paint = f'fill="url(#{gid})"'
        else:
            cx, cy = x + (w if "left" in n else 0), y + (h if "top" in n else 0)
            defs += f'<radialGradient id="{gid}" gradientUnits="userSpaceOnUse" cx="{cx}" cy="{cy}" r="{ext}">{stops}</radialGradient>'
            paint = f'fill="url(#{gid})"'
        body += f'<rect id="shadow-{n}" x="{x}" y="{y}" width="{w}" height="{h}" {paint}/>\n'
    for n, (x, y, w, h) in {"top": (0, 0, k, ext), "bottom": (12, 0, k, ext), "left": (24, 0, ext, k), "right": (24, 12, ext, k)}.items():
        body += f'<rect id="shadow-hint-{n}-margin" x="{ox + x}" y="{oy + 100 + y}" width="{w}" height="{h}" fill-opacity="0"/>\n'
    return body, defs


def hints(ox, oy, pre="", **m):
    return "".join(f'<rect id="{pre}hint-{n}-margin" x="{ox + 14 * i}" y="{oy}" width="{v if n in ("left", "right") else 4}" height="{v if n in ("top", "bottom") else 4}" fill-opacity="0"/>\n'
                   for i, (n, v) in enumerate(m.items()))


def plasma_style():
    base = "desktoptheme/plectrum/"
    put(base + "metadata.json", json.dumps({"KPlugin": {"Authors": [{"Name": "Plectrum"}], "Category": "", "Description": "Flat and dark. Follows the colour scheme, so it follows the skin.",
        "Id": "plectrum", "License": "MIT", "Name": "Plectrum", "Version": "3.0", "EnabledByDefault": True}, "X-Plasma-API": "5.0"}, indent=4))
    bg = 'class="ColorScheme-Background" fill="currentColor" fill-opacity="{}"'
    edge = 'class="ColorScheme-Text" stroke="currentColor" stroke-opacity="0.14"'

    def box(path, r, op, margin, ext, alpha, extra=""):
        a, size = frame("", 0, 0, r, 16, bg.format(op), edge)
        b, _ = frame("mask-", 100, 0, r, 16, 'fill="#000"')
        c, defs = shadow(0, 100, ext, alpha)
        put(base + path, svg(400, 400, a + b + c + hints(200, 0, left=margin, right=margin, top=margin, bottom=margin) + extra, defs))

    for pre, op in (("", 0.97), ("solid/", 1), ("translucent/", 0.92)):
        box(pre + "widgets/panel-background.svg", 0, op, 4, 22, 0.42,
            hints(200, 20, "floating-", left=8, right=8, top=8, bottom=8) + hints(200, 40, "thick-", left=8, right=8, top=8, bottom=8))
        box(pre + "dialogs/background.svg", 14, max(op, 0.95), 6, 34, 0.50)
        box(pre + "widgets/tooltip.svg", 10, max(op, 0.96), 6, 18, 0.36)
    box("widgets/background.svg", 14, 0.90, 10, 26, 0.40)
    # task buttons: a soft plate, and a bar on the edge for the one in front
    out, x = "", 0
    for state, plate, bar in (("normal", 0.06, 0.0), ("minimized", 0.0, 0.0), ("hover", 0.15, 0.0), ("focus", 0.17, 1.0), ("attention", 0.10, 1.0), ("progress", 0.30, 0.0)):
        col = "ColorScheme-Highlight" if state in ("focus", "progress") else "ColorScheme-NeutralText" if state == "attention" else "ColorScheme-Text"
        a, size = frame(state + "-", x, 0, 8, 12, f'class="{"ColorScheme-Text" if state != "progress" else col}" fill="currentColor" fill-opacity="{plate}"')
        if bar:     # inside the bottom row of pieces, so it keeps its thickness
            a = re.sub(rf'(<g id="{state}-bottom">.*?)</g>', rf'\1<rect x="{x + 8}" y="24.5" width="12" height="3" class="{col}" fill="currentColor"/></g>', a)
        out += a + hints(x, 60, state + "-", left=4, right=4, top=3, bottom=3)
        x += 60
    put(base + "widgets/tasks.svg", svg(400, 120, out))



# ------------------------------------------------------------------ pointer
INK, WHITE, PINK, BLUE, GREEN = "#1d1828", "#ffffff", "#ff66ab", "#66ccff", "#b3ff66"
SS = 8


class Pen:
    """Draws in a 32-unit box, supersampled, with a dark outline and soft shadow behind light shapes."""

    def __init__(self, px):
        self.k = px / 32 * SS
        self.px = px
        self.im = Image.new("RGBA", (px * SS, px * SS))
        self.d = ImageDraw.Draw(self.im)

    def poly(self, pts, c):
        self.d.polygon([(x * self.k, y * self.k) for x, y in pts], fill=c)

    def line(self, pts, c, w):
        pts = [(x * self.k, y * self.k) for x, y in pts]
        self.d.line(pts, fill=c, width=max(1, round(w * self.k)), joint="curve")
        r = w * self.k / 2
        for x, y in (pts[0], pts[-1]):
            self.d.ellipse((x - r, y - r, x + r, y + r), fill=c)

    def dot(self, x, y, r, c):
        k = self.k
        self.d.ellipse(((x - r) * k, (y - r) * k, (x + r) * k, (y + r) * k), fill=c)

    def ring(self, x, y, r, w, c):
        k = self.k
        o = r + w / 2
        self.d.ellipse(((x - o) * k, (y - o) * k, (x + o) * k, (y + o) * k), outline=c, width=max(1, round(w * k)))

    def done(self):
        a = self.im.split()[3]
        sh = Image.new("RGBA", self.im.size, (0, 0, 0, 0))
        sh.putalpha(a.filter(ImageFilter.GaussianBlur(1.1 * self.k)).point(lambda v: int(v * 0.45)))
        out = Image.new("RGBA", self.im.size)
        out.alpha_composite(sh, (int(0.5 * self.k), int(0.9 * self.k)))
        out.alpha_composite(self.im)
        return out.resize((self.px, self.px), Image.LANCZOS)


def arrow(pen, size=1.0, fill=WHITE, edge=PINK):
    """The pointer from osu!'s menus, more or less: a fat rounded arrow with a pink rim."""
    pts = [np.array(p) * size + 2.6 for p in ((0, 0), (0.8, 19.5), (6.0, 14.2), (14.6, 14.6))]
    for w, c in ((6.6, INK), (4.6, edge), (1.0, fill)):
        pen.poly(pts, c)
        pen.line(pts + [pts[0], pts[1]], c, w * (0.6 + 0.4 * size))
        for p in pts:
            pen.dot(*p, w * (0.6 + 0.4 * size) / 2, c)


def arrows(pen, dirs, reach=11.5, c=WHITE):
    for grow, col in ((1.5, INK), (0, c)):
        for deg in dirs:
            a = math.radians(deg)
            u, v = np.array([math.cos(a), math.sin(a)]), np.array([-math.sin(a), math.cos(a)])
            o = np.array([16, 16])
            head = [o + u * (reach + grow * 1.5), o + u * (reach - 5.5 - grow * 0.6) + v * (4.6 + grow * 1.5), o + u * (reach - 5.5 - grow * 0.6) - v * (4.6 + grow * 1.5)]
            pen.poly(head, col)
            pen.line([o, o + u * (reach - 5)], col, 2.4 + 2 * grow)


def spinner(pen, x, y, r, turn):
    pen.dot(x, y, r + 1.2, INK)
    pen.dot(x, y, r, WHITE)
    pen.dot(x, y, r * 0.76, PINK)
    for k in range(3):
        a = turn + k * 2 * math.pi / 3
        pen.dot(x + r * 0.40 * math.cos(a), y + r * 0.40 * math.sin(a), r * 0.17, WHITE)


ALIASES = {
    "default": "left_ptr arrow top_left_arrow context-menu right_ptr center_ptr draft_large draft_small alias link copy dnd-link dnd-copy dnd-none dnd-ask color-picker pencil zoom-in zoom-out up-arrow down-arrow 3085a0e285430894940527032f8b26df 640fb0e74195791501fd1ed57b41487f 1081e37283d90000800003c07f3ef6bf 6407b0e94181790501fd1e167b474872",
    "pointer": "hand1 hand2 hand pointing_hand 9d800788f1b08800ae810202380a0822 e29285e634086352946a0e7090d73106",
    "text": "xterm ibeam vertical-text",
    "wait": "watch 0426c94ea35c87780ff01dc239897213",
    "progress": "left_ptr_watch half-busy 3ecb610c1bf2410f44200f48c40d3599 08e8e1c95fe2fc01f976f1e063a24ccd 00000000000000020006000e7e9ffc3f",
    "crosshair": "cross tcross cell plus target cross_reverse diamond_cross",
    "not-allowed": "forbidden no-drop crossed_circle dnd-no-drop circle pirate X_cursor 03b6e0fcb3499374a867c041f52298f0",
    "move": "fleur all-scroll size_all dnd-move all-resize 4498f0e0c1937ffe01fd06f973665830 9081237383d90e509aa00f00170e968f",
    "grab": "openhand",
    "grabbing": "closedhand dragging 208530c400c041818281048008011002",
    "ew-resize": "sb_h_double_arrow col-resize size_hor e-resize w-resize left_side right_side h_double_arrow split_h 14fef782d02440884392942c11205230 028006030e0e7ebffc7f7070c0600140",
    "ns-resize": "sb_v_double_arrow row-resize size_ver n-resize s-resize top_side bottom_side v_double_arrow split_v 2870a09082c103050810ffdffffe0204 00008160000006810000408080010102",
    "nwse-resize": "size_fdiag nw-resize se-resize top_left_corner bottom_right_corner c7088f0f3e6c8088236ef8e1e3e70000 38c5dff7c7b8962045400281044508d2",
    "nesw-resize": "size_bdiag ne-resize sw-resize top_right_corner bottom_left_corner fcf1c3c7cd4491d801f1e1c78f100000 50585d75b494802d0151028115016902",
    "help": "question_arrow whats_this left_ptr_help 5c6cd98b3f3ebcb1f9c7f1c204630408 d9ce0ab605698f320427677b458ad60b",
}


def cursors():
    d = os.path.join(OUT, "cursors/Plectrum/cursors")
    os.makedirs(d)
    tip = (2.0, 2.0)

    def question(p):
        arrow(p, 0.8)
        pts = [(21 + 3.2 * math.cos(a), 20.5 + 3.2 * math.sin(a)) for a in np.linspace(-math.pi * 0.95, math.pi * 0.35, 16)] + [(21, 25)]
        p.line(pts, INK, 5); p.dot(21, 28.6, 2.5, INK); p.line(pts, PINK, 2.4); p.dot(21, 28.6, 1.3, PINK)

    def ibeam(p):
        for c, w in ((INK, 4.6), (WHITE, 1.9)):
            p.line([(16, 6), (16, 26)], c, w)
            for y in (5, 27):
                p.line([(12.4, y), (19.6, y)], c, w)

    def cross(p):
        for c, w, r in ((INK, 4.4, 4.6), (WHITE, 1.8, 4.6)):
            for a in range(4):
                u = (math.cos(a * math.pi / 2), math.sin(a * math.pi / 2))
                p.line([(16 + u[0] * 5.5, 16 + u[1] * 5.5), (16 + u[0] * 12, 16 + u[1] * 12)], c, w)
        p.dot(16, 16, 2.4, INK); p.dot(16, 16, 1.2, PINK)

    def no(p):
        p.ring(16, 16, 9.5, 6.4, INK); p.line([(9.6, 9.6), (22.4, 22.4)], INK, 6); p.ring(16, 16, 9.5, 3.4, PINK); p.line([(9.6, 9.6), (22.4, 22.4)], PINK, 3.2)

    draw = {
        "default": (lambda p, t: arrow(p), tip, 1),
        "pointer": (lambda p, t: arrow(p, 1.08, PINK, WHITE), tip, 1),
        "progress": (lambda p, t: (arrow(p, 0.75), spinner(p, 23, 23, 7, t)), tip, 18),
        "wait": (lambda p, t: spinner(p, 16, 16, 12.5, t), (16, 16), 18),
        "text": (lambda p, t: ibeam(p), (16, 16), 1),
        "crosshair": (lambda p, t: cross(p), (16, 16), 1),
        "not-allowed": (lambda p, t: no(p), (16, 16), 1),
        "help": (lambda p, t: question(p), tip, 1),
        "move": (lambda p, t: arrows(p, (0, 90, 180, 270), 13.5), (16, 16), 1),
        "grab": (lambda p, t: (arrows(p, (0, 90, 180, 270), 13.5, BLUE)), (16, 16), 1),
        "grabbing": (lambda p, t: (arrows(p, (0, 90, 180, 270), 11, GREEN)), (16, 16), 1),
        "ew-resize": (lambda p, t: arrows(p, (0, 180)), (16, 16), 1),
        "ns-resize": (lambda p, t: arrows(p, (90, 270)), (16, 16), 1),
        "nwse-resize": (lambda p, t: arrows(p, (45, 225)), (16, 16), 1),
        "nesw-resize": (lambda p, t: arrows(p, (135, 315)), (16, 16), 1),
    }
    sheet = Image.new("RGBA", (112 * len(draw), 112), (90, 70, 80, 255))
    for i, (name, (fn, hot, n)) in enumerate(draw.items()):
        sizes = {}
        for nominal in (24, 32, 48, 64, 96):
            px, frames = round(nominal * 4 / 3), []
            for k in range(n):
                pen = Pen(px)
                fn(pen, 2 * math.pi / 3 * k / n)      # a third of a turn: the dots look the same
                frames.append(pen.done())
            sizes[nominal] = frames
        write_xcursor(os.path.join(d, name), sizes, (hot[0] / 32, hot[1] / 32))
        sheet.alpha_composite(sizes[64][0], (i * 112 + 13, 13))
        for a in ALIASES[name].split():
            os.symlink(name, os.path.join(d, a))
    put("cursors/Plectrum/index.theme", "[Icon Theme]\nName=Plectrum\nComment=A round-cornered arrow with a pink rim\nInherits=breeze_cursors\n")
    return sheet


# ------------------------------------------------------------------ sounds
def sounds():
    band = synth.Instrument()
    d = os.path.join(OUT, "sounds/plectrum/stereo")
    os.makedirs(d)
    cue = {"notify": "message-new-instant message-highlight message-attention dialog-information window-attention bell bell-window-system message-sent-instant message-contact-in",
           "error": "dialog-error dialog-error-serious dialog-error-critical outcome-failure suspend-error battery-caution battery-low message-sent-error network-connectivity-lost",
           "back": "dialog-warning dialog-warning-auth message-contact-out", "open": "dialog-question complete-media-burn",
           "streak": "complete outcome-success completion-success game-over-winner battery-full theme-demo", "winopen": "device-added power-plug service-login network-connectivity-established media-insert-request",
           "winclose": "device-removed power-unplug service-logout", "snap": "trash-empty game-over-loser", "select": "button-pressed screen-capture camera-shutter completion-partial",
           "welcome": "desktop-login", "goodbye": "desktop-logout", "launch": "alarm-clock-elapsed phone-incoming-call"}
    for name, files in cue.items():
        x = np.asarray(band.sound(name, 0), dtype=np.float64)
        x = x if x.ndim == 2 else np.stack([x, x], 1)
        x = x / np.abs(x).max() * {"notify": 0.48, "select": 0.2, "winopen": 0.5}.get(name, 0.7)      # as loud as KDE's own
        first, *rest = files.split()
        tmp = os.path.join(d, "tmp.wav")
        with wave.open(tmp, "wb") as w:
            w.setnchannels(2); w.setsampwidth(2); w.setframerate(synth.SR)
            w.writeframes((np.clip(x, -1, 1) * 32767).astype("<i2").tobytes())
        subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-i", tmp, "-c:a", "libvorbis", "-q:a", "5", os.path.join(d, first + ".oga")], check=True)
        os.remove(tmp)
        for r in rest:
            os.symlink(first + ".oga", os.path.join(d, r + ".oga"))
    # Plectrum answers the volume keys itself
    subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-f", "lavfi", "-i", "anullsrc=r=48000:cl=mono", "-t", "0.02", "-c:a", "libvorbis", os.path.join(d, "audio-volume-change.oga")], check=True)
    put("sounds/plectrum/index.theme", "[Sound Theme]\nName=Plectrum\nComment=Short and soft\nInherits=freedesktop\nDirectories=stereo\n\n[stereo]\nOutputProfile=stereo\n")



def skin_files():
    put("plectrum-osk.xml", '<?xml version="1.0" encoding="UTF-8"?>\n<mime-info xmlns="http://www.freedesktop.org/standards/shared-mime-info">\n  <mime-type type="application/x-osu-skin-archive">\n'
        '    <comment>osu! skin</comment>\n    <sub-class-of type="application/zip"/>\n    <icon name="plectrum"/>\n    <glob pattern="*.osk"/>\n  </mime-type>\n</mime-info>\n')
    put("plectrum-skin.desktop", "[Desktop Entry]\nType=Application\nName=Use as desktop skin\nComment=Dress the desktop in this osu! skin\nIcon=plectrum\n"
        "Exec=@HOME@/.local/bin/plectrum skin %f\nMimeType=application/x-osu-skin-archive;\nNoDisplay=true\nInitialPreference=1\n")


def icon():
    put("icons/plectrum.svg", '<svg xmlns="http://www.w3.org/2000/svg" width="128" height="128" viewBox="0 0 128 128"><circle cx="64" cy="64" r="60" fill="#fff"/><clipPath id="c"><circle cx="64" cy="64" r="51"/></clipPath>'
        '<g clip-path="url(#c)"><rect width="128" height="128" fill="#ff66ab"/><path d="M30 66l26 45H4zM86 8l17 29H69z" fill="#fff" fill-opacity=".22"/><path d="M96 58l34 59H62z" fill="#c0307a" fill-opacity=".4"/></g></svg>\n')


if __name__ == "__main__":
    shutil.rmtree(OUT, ignore_errors=True)
    plasma_style()
    icon()
    skin_files()
    sheet = cursors()
    if len(sys.argv) > 1:
        sheet.convert("RGB").save(sys.argv[1])
    sounds()
