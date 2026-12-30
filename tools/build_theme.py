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
                if line and r > lw:
                    # a filled ring and not a stroke: Qt adds the pen's width to a stroke's size, so the piece came out
                    # half a pixel too big, and popups had a gap in their corners on a screen scaled to 200%
                    q = r - lw
                    sx, sy = (cx - q if i == 0 else cx + q), (cy - q if j == 0 else cy + q)
                    g += f'<path d="M{ex} {cy} A{r} {r} 0 0 {sweep} {cx} {ey} L{cx} {sy} A{q} {q} 0 0 {1 - sweep} {sx} {cy} Z" {line.replace("stroke", "fill")}/>'
                elif line:      # a square box: only a dot, where the lines meet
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


def shadow(ox, oy, ext, alpha, r=0):
    """Plasma shadow pieces around a box with corners of radius r; returns (body, defs).
    The corner pieces are r bigger than the margin, so they reach in under the box and fill what its round corners leave open."""
    stops = "".join(f'<stop offset="{o}" stop-color="#000" stop-opacity="{a * alpha:.3f}"/>' for o, a in FALL)
    R = ext + r
    # the same edge, begun r further out; nothing under the box itself, which is a little see-through
    around = stops if not r else f'<stop offset="{(r - 1.5) / R:.4f}" stop-color="#000" stop-opacity="0"/>' + "".join(
        f'<stop offset="{(r - 1 if o == 0 else r + o * ext) / R:.4f}" stop-color="#000" stop-opacity="{a * alpha:.3f}"/>' for o, a in FALL)
    defs, body, k = "", "", 8
    at = {"topleft": (0, 0, R, R), "top": (R, 0, k, ext), "topright": (R + k, 0, R, R), "left": (0, R, ext, k), "center": (R, R, k, k),
          "right": (R + k + r, R, ext, k), "bottomleft": (0, R + k, R, R), "bottom": (R, R + k + r, k, ext), "bottomright": (R + k, R + k, R, R)}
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
            defs += f'<radialGradient id="{gid}" gradientUnits="userSpaceOnUse" cx="{cx}" cy="{cy}" r="{R}">{around}</radialGradient>'
            paint = f'fill="url(#{gid})"'
        body += f'<rect id="shadow-{n}" x="{x}" y="{y}" width="{w}" height="{h}" {paint}/>\n'
    for n, (x, y, w, h) in {"top": (0, 0, k, ext), "bottom": (12, 0, k, ext), "left": (24, 0, ext, k), "right": (24, 12, ext, k)}.items():
        body += f'<rect id="shadow-hint-{n}-margin" x="{ox + x}" y="{oy + 100 + 2 * r + y}" width="{w}" height="{h}" fill-opacity="0"/>\n'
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

    def box(path, r, op, margin, ext, alpha, extra="", sheen=False):
        a, size = frame("", 0, 0, r, 16, bg.format(op), edge)
        b, _ = frame("mask-", 100, 0, r, 16, 'fill="#000"')
        c, defs = shadow(0, 100, ext, alpha, r)
        if sheen:       # lighter at the top, like osu!'s toolbar; the middle piece stretches, and the light with it
            defs += ('<linearGradient id="sheen" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#ffffff" stop-opacity="0.07"/>'
                     '<stop offset="1" stop-color="#ffffff" stop-opacity="0"/></linearGradient>')
            a = re.sub(r'(<g id="center">.*?)</g>', r'\g<1><rect x="0" y="0" width="16" height="16" fill="url(#sheen)"/></g>', a)
        put(base + path, svg(400, 400, a + b + c + hints(200, 0, left=margin, right=margin, top=margin, bottom=margin) + extra, defs))

    for pre, op in (("", 0.97), ("solid/", 1), ("translucent/", 0.92)):
        box(pre + "widgets/panel-background.svg", 0, op, 4, 22, 0.42,
            hints(200, 20, "floating-", left=8, right=8, top=8, bottom=8) + hints(200, 40, "thick-", left=8, right=8, top=8, bottom=8), sheen=True)
        box(pre + "dialogs/background.svg", 14, max(op, 0.95), 6, 34, 0.50)
        box(pre + "widgets/tooltip.svg", 10, max(op, 0.96), 6, 18, 0.36)
    box("widgets/background.svg", 14, 0.90, 10, 26, 0.40)
    # task buttons, like the buttons on osu!'s toolbar: nothing until the pointer is on one, then it lights up.
    # A line under every running app, thicker and in the accent under the one in front.
    out, x = "", 0
    for state, plate, line, thick, col in (("normal", 0, 0.38, 2, "Text"), ("minimized", 0, 0.2, 2, "Text"), ("hover", 0.13, 0.6, 2, "Text"),
                                          ("focus", 0.08, 1, 3, "Highlight"), ("attention", 0.14, 1, 3, "NeutralText"), ("progress", 0.32, 0, 0, "Highlight")):
        paint = f'class="ColorScheme-{"Highlight" if state == "progress" else "NeutralText" if state == "attention" else "Text"}" fill="currentColor" fill-opacity="{plate}"'
        a, size = frame(state + "-", x, 0, 4, 12, paint)
        if line:    # inside the bottom row of pieces, so it keeps its thickness, and right across
            for piece, x0, x1 in (("bottomleft", x + 1.5, x + 4), ("bottom", x + 4, x + 16), ("bottomright", x + 16, x + 18.5)):
                a = re.sub(rf'(<g id="{state}-{piece}">.*?)</g>', rf'\g<1><rect x="{x0}" y="{20 - thick}" width="{x1 - x0}" height="{thick}" class="ColorScheme-{col}" fill="currentColor" fill-opacity="{line}"/></g>', a)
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
    """The pointer from osu!'s menus, more or less: a fat rounded arrow with a pink rim.
    It keeps far enough from the corner for its outline, or the left and the top of it are cut off flat."""
    pts = [np.array(p) * size + 4.5 for p in ((0, 0), (0.8, 19.5), (6.0, 14.2), (14.6, 14.6))]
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
    tip = (3.9, 3.9)

    def question(p):
        arrow(p, 0.8)
        pts = [(22 + 3.2 * math.cos(a), 18.3 + 3.2 * math.sin(a)) for a in np.linspace(-math.pi * 0.95, math.pi * 0.35, 16)] + [(22, 22.8)]
        p.line(pts, INK, 5); p.dot(22, 26.4, 2.5, INK); p.line(pts, PINK, 2.4); p.dot(22, 26.4, 1.3, PINK)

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
        "progress": (lambda p, t: (arrow(p, 0.75), spinner(p, 22.2, 22.2, 6.4, t)), tip, 18),
        "wait": (lambda p, t: spinner(p, 16, 16, 12, t), (16, 16), 18),
        "text": (lambda p, t: ibeam(p), (16, 16), 1),
        "crosshair": (lambda p, t: cross(p), (16, 16), 1),
        "not-allowed": (lambda p, t: no(p), (16, 16), 1),
        "help": (lambda p, t: question(p), tip, 1),
        "move": (lambda p, t: arrows(p, (0, 90, 180, 270), 12.4), (16, 16), 1),
        "grab": (lambda p, t: (arrows(p, (0, 90, 180, 270), 12.4, BLUE)), (16, 16), 1),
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



# ------------------------------------------------------------------ panel icons
# An icon theme with only the panel's status icons in it (volume, network, battery...), drawn like osu!'s toolbar:
# white shapes with the level in the skin's accent. KDE paints the ColorScheme-* classes in the current colours.
# apply.sh writes its index.theme, so that every other icon comes from the theme you had.
ICON_STYLE = ('<style type="text/css" id="current-color-scheme">.ColorScheme-Text{color:#ffffff;}.ColorScheme-Background{color:#24222a;}'
              '.ColorScheme-Highlight{color:#ff66ab;}.ColorScheme-NeutralText{color:#ffcc22;}.ColorScheme-NegativeText{color:#ff6680;}</style>')
TEXT, ACCENT, WARN, BAD, BACK = "ColorScheme-Text", "ColorScheme-Highlight", "ColorScheme-NeutralText", "ColorScheme-NegativeText", "ColorScheme-Background"


def glyph(name, cx, cy, size, cls=TEXT, opacity=1.0, by="h"):
    """A Font Awesome shape, `size` px tall (or wide, by="w"), centred on cx, cy."""
    from glyphs import GLYPHS
    w, h, d = GLYPHS[name]
    k = size / (h if by == "h" else w)
    return (f'<path class="{cls}" fill="currentColor" fill-opacity="{opacity:g}" '
            f'transform="translate({cx - w * k / 2:.3f} {cy - h * k / 2:.3f}) scale({k:.5f})" d="{d}"/>')


def arc(cx, cy, r, a0, a1, cls, opacity=1.0, w=1.9):
    p = [(cx + r * math.cos(math.radians(a)), cy - r * math.sin(math.radians(a))) for a in (a0, a1)]
    return (f'<path class="{cls}" fill="none" stroke="currentColor" stroke-opacity="{opacity:g}" stroke-width="{w}" stroke-linecap="round" '
            f'd="M{p[0][0]:.2f} {p[0][1]:.2f} A{r} {r} 0 0 0 {p[1][0]:.2f} {p[1][1]:.2f}"/>')


def slash(cls=BAD):
    return f'<path class="{cls}" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" d="M4 18L18 4"/>'


def corner(kind):
    """A small mark at the bottom right: a lock, or a ! for a limited connection."""
    if kind == "locked":
        return glyph("lock", 17.5, 17.5, 7)
    if kind == "limited":
        return glyph("circle-exclamation", 17.5, 17.5, 7, WARN)
    return ""


def speaker(level):
    """audio-volume-*: the speaker, and up to three waves in the accent."""
    body = glyph("volume-off", 6.2, 11, 13)
    if level == "muted":
        return body + f'<path class="{BAD}" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" d="M13.5 8.5l5 5M18.5 8.5l-5 5"/>'
    lit, cls = {"low": (1, ACCENT), "medium": (2, ACCENT), "high": (3, ACCENT), "high-warning": (3, WARN), "high-danger": (3, BAD)}[level]
    return body + "".join(arc(9.5, 11, r, -52, 52, cls if i < lit else TEXT, 1 if i < lit else 0.25) for i, r in enumerate((3.4, 6.6, 9.8)))


def wifi(bars, mark="", off=False):
    """network-wireless-*: three arcs over a dot, as many lit (in the accent) as the signal is strong."""
    out = f'<circle class="{TEXT}" fill="currentColor" fill-opacity="{0.35 if off else 1}" cx="11" cy="17.2" r="1.9"/>'
    out += "".join(arc(11, 17.2, r, 45, 135, ACCENT if i < bars and not off else TEXT, 1 if i < bars and not off else 0.25, 2.0) for i, r in enumerate((4.6, 8.6, 12.6)))
    return out + (slash() if off else "") + corner(mark)


def battery(level, charging):
    """battery-*: a battery on its side, filled in the accent (yellow under 20%, red under 10%)."""
    fill = WARN if level < 20 else ACCENT
    fill = BAD if level < 10 else fill
    w = 13.2 * level / 100
    out = (f'<rect class="{TEXT}" fill="none" stroke="currentColor" stroke-width="1.6" x="2.3" y="6.3" width="15.4" height="9.4" rx="2"/>'
           f'<rect class="{TEXT}" fill="currentColor" x="18.4" y="9" width="1.8" height="4" rx=".7"/>')
    if level > 0:
        out += f'<rect class="{fill}" fill="currentColor" x="3.4" y="7.4" width="{max(w, 1.2):.2f}" height="7.2" rx="1.1"/>'
    if charging:        # a bolt, with a rim in the panel's colour so it stands apart from the fill
        out += glyph("bolt", 10, 11, 11.5, BACK).replace('fill="currentColor"', 'fill="currentColor" stroke="currentColor" stroke-width="70" stroke-linejoin="round"', 1)
        out += glyph("bolt", 10, 11, 11.5, TEXT)
    return out


def tray_icons():
    d = os.path.join(OUT, "icontheme/status")
    os.makedirs(d, exist_ok=True)
    made = {}

    def icon(names, body, small_only=False):
        first = None
        for n in names:
            for name in ((n + "-symbolic",) if small_only else (n, n + "-symbolic")):
                if name in made:
                    continue
                path = os.path.join(d, name + ".svg")
                if first is None:
                    with open(path, "w") as f:
                        f.write(f'<svg xmlns="http://www.w3.org/2000/svg" width="22" height="22" viewBox="0 0 22 22"><defs>{ICON_STYLE}</defs>{body}</svg>\n')
                    first = name + ".svg"
                else:
                    os.symlink(first, path)
                made[name] = first

    for level in ("muted", "low", "medium", "high", "high-warning", "high-danger"):
        icon([f"audio-volume-{level}"], speaker(level))
    for pct, bars in ((0, 0), (20, 1), (40, 1), (60, 2), (80, 2), (100, 3)):
        for mark in ("", "locked", "limited"):
            names = [f"network-wireless-{pct}" + (f"-{mark}" if mark else "")]
            if not mark:
                names.append(f"network-wireless-connected-{pct:02d}" if pct == 0 else f"network-wireless-connected-{pct}")
            icon(names, wifi(bars, mark))
    icon(["network-wireless", "network-wireless-on", "network-wireless-available", "network-wireless-acquiring"], wifi(3))
    icon(["network-wireless-disconnected", "network-wireless-off"], wifi(0, off=True))
    wired = lambda op, cls=TEXT: glyph("network-wired", 11, 11, 17, cls, op, by="w")
    icon(["network-wired", "network-wired-activated", "network-wired-available"], wired(1))
    icon(["network-wired-activated-limited"], wired(1) + corner("limited"))
    icon(["network-wired-activated-locked", "network-vpn"], wired(1) + corner("locked"))
    icon(["network-wired-disconnected", "network-unavailable", "network-disconnect", "network-offline"], wired(0.35) + slash())
    icon(["network-flightmode-on", "airplane-mode"], glyph("plane", 11, 11, 16, ACCENT, by="w"))
    icon(["network-flightmode-off", "airplane-mode-disabled"], glyph("plane", 11, 11, 16, TEXT, 0.6, by="w"))
    bt = lambda cls, op=1.0: glyph("bluetooth-b", 11, 11, 16, cls, op)
    icon(["network-bluetooth-activated", "preferences-system-bluetooth-activated", "bluetooth-active"], bt(ACCENT))
    icon(["network-bluetooth", "preferences-system-bluetooth", "bluetooth"], bt(TEXT))
    icon(["network-bluetooth-inactive", "preferences-system-bluetooth-inactive", "bluetooth-disabled"], bt(TEXT, 0.4))
    bell = glyph("bell", 11, 11.5, 16)
    icon(["notification-inactive", "notifications", "notification-empty"], bell)
    icon(["notification-active", "notification-new"], bell + f'<circle class="{BACK}" fill="currentColor" cx="16.4" cy="5.4" r="4.6"/><circle class="{ACCENT}" fill="currentColor" cx="16.4" cy="5.4" r="3.4"/>')
    icon(["notifications-disabled", "notification-disabled"], glyph("bell-slash", 11, 11.5, 16, TEXT, 0.7, by="h"))
    icon(["klipper"], glyph("clipboard", 11, 11, 16))
    icon(["device-notifier"], glyph("hard-drive", 11, 11, 15))
    # the device notifier shows the last disk plugged in; only the panel's (symbolic) versions, so file managers keep theirs
    icon(["drive-harddisk", "drive-removable-media", "drive-removable-media-usb", "drive-removable-media-usb-pendrive", "media-removable", "media-flash",
          "media-floppy", "drive-harddisk-usb", "drive-harddisk-solidstate"], glyph("hard-drive", 11, 11, 15), small_only=True)
    icon(["drive-optical", "media-optical", "media-optical-cd", "media-optical-dvd"], glyph("eject", 11, 11, 15), small_only=True)
    icon(["media-playback-playing"], glyph("play", 11.6, 11, 13))
    icon(["media-playback-paused"], glyph("pause", 11, 11, 13))
    icon(["media-playback-stopped"], glyph("stop", 11, 11, 11))
    icon(["brightness-high", "video-display-brightness", "brightness", "redshift-status-day"], glyph("sun", 11, 11, 17))
    icon(["redshift-status-on"], glyph("moon", 11, 11, 15, ACCENT))
    icon(["redshift-status-off"], glyph("sun", 11, 11, 17, TEXT, 0.5))
    icon(["speedometer", "battery-profile-balanced"], glyph("gauge-high", 11, 11, 17, by="w"))
    icon(["battery-profile-performance"], glyph("gauge-high", 11, 11, 17, ACCENT, by="w"))
    icon(["battery-profile-powersave"], glyph("leaf", 11, 11, 16, by="w"))
    for level in range(0, 101, 10):
        for charging in (False, True):
            base = f"battery-{level:03d}" + ("-charging" if charging else "")
            names = [base] + [f"{base}-profile-{p}" for p in ("performance", "powersave", "balanced")]
            if level == 100:
                names += ["battery-full-charging", "battery-full-charged"] if charging else ["battery-full", "battery-good"]
            if level == 0 and not charging:
                names += ["battery-empty", "battery-caution"]
            if level == 10 and not charging:
                names += ["battery-low"]
            icon(names, battery(level, charging))
    icon(["battery-missing"], battery(0, False).replace(f'class="{TEXT}" fill="none"', f'class="{TEXT}" fill="none" stroke-opacity=".5"', 1) + slash())
    return len(made)


def skin_files():
    put("plectrum-osk.xml", '<?xml version="1.0" encoding="UTF-8"?>\n<mime-info xmlns="http://www.freedesktop.org/standards/shared-mime-info">\n  <mime-type type="application/x-osu-skin-archive">\n'
        '    <comment>osu! skin</comment>\n    <sub-class-of type="application/zip"/>\n    <icon name="plectrum"/>\n    <glob pattern="*.osk"/>\n  </mime-type>\n</mime-info>\n')
    put("plectrum-skin.desktop", "[Desktop Entry]\nType=Application\nName=Use as desktop skin\nComment=Dress the desktop in this osu! skin\nIcon=plectrum\n"
        "Exec=@HOME@/.local/bin/plectrum skin %f\nMimeType=application/x-osu-skin-archive;\nNoDisplay=true\nInitialPreference=1\n")


def icon():
    put("icons/plectrum.svg", '<svg xmlns="http://www.w3.org/2000/svg" width="128" height="128" viewBox="0 0 128 128"><circle cx="64" cy="64" r="60" fill="#fff"/><clipPath id="c"><circle cx="64" cy="64" r="51"/></clipPath>'
        '<g clip-path="url(#c)"><rect width="128" height="128" fill="#ff66ab"/><path d="M30 66l26 45H4zM86 8l17 29H69z" fill="#fff" fill-opacity=".22"/><path d="M96 58l34 59H62z" fill="#c0307a" fill-opacity=".4"/></g></svg>\n')


if __name__ == "__main__":
    if sys.argv[1:2] == ["--panel"]:        # only the Plasma style and the panel icons, without remaking the pointer and sounds
        for sub in ("desktoptheme", "icontheme"):
            shutil.rmtree(os.path.join(OUT, sub), ignore_errors=True)
        plasma_style()
        print(tray_icons(), "panel icons")
        sys.exit()
    if sys.argv[1:2] == ["--pointer"]:      # only the pointer; a second argument saves a sheet to look at
        shutil.rmtree(os.path.join(OUT, "cursors"), ignore_errors=True)
        sheet = cursors()
        if len(sys.argv) > 2:
            sheet.convert("RGB").save(sys.argv[2])
        sys.exit()
    shutil.rmtree(OUT, ignore_errors=True)
    plasma_style()
    tray_icons()
    icon()
    skin_files()
    sheet = cursors()
    if len(sys.argv) > 1:
        sheet.convert("RGB").save(sys.argv[1])
    sounds()
