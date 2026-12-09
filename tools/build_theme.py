#!/usr/bin/env python3
"""Builds everything under theme/ from the palettes in plasma/shared/Look.qml.

Needs numpy, pillow and ffmpeg. You only need this to change the artwork; the results are included.
"""
import base64
import colorsys
import io
import json
import math
import os
import re
import shutil
import struct
import subprocess
import sys
import wave

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "theme")
sys.path.insert(0, os.path.join(ROOT, "band"))
import synth  # noqa: E402

PICK = "M50 2 C72 2 92 7 97 22 C102 38 78 86 62 107 C55 116 45 116 38 107 C22 86 -2 38 3 22 C8 7 28 2 50 2 Z"


def finishes():
    src = open(os.path.join(ROOT, "plasma/shared/Look.qml")).read()
    body = re.search(r"finishes: \((\{.*?\n    \})\)", src, re.S).group(1)
    return json.loads(re.sub(r"(\w+):", r'"\1":', body.replace('":', '"@')).replace('"@', '":'))


def put(path, text):
    path = os.path.join(OUT, path)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w") as f:
        f.write(text)


def rgb(c):
    return tuple(int(c[i:i + 2], 16) for i in (1, 3, 5))


def mix(a, b, t):
    return "#" + "".join(f"{round(x + (y - x) * t):02x}" for x, y in zip(rgb(a), rgb(b)))


def light(c, by):
    h, l, s = colorsys.rgb_to_hls(*(v / 255 for v in rgb(c)))
    return "#" + "".join(f"{round(v * 255):02x}" for v in colorsys.hls_to_rgb(h, max(0, min(1, l + by)), s))


def cs(c):
    return ",".join(map(str, rgb(c)))


# ------------------------------------------------------------------ colours
def colour_scheme(name, f):
    s = f["strings"]
    common = dict(ForegroundNormal=f["cream"], ForegroundInactive=f["dim"], ForegroundActive=s[2], ForegroundLink=s[4],
                  ForegroundVisited=mix(s[5], f["cream"], 0.35), ForegroundNegative=light(s[0], 0.10), ForegroundNeutral=s[2],
                  ForegroundPositive=s[4], DecorationFocus=s[1], DecorationHover=s[2])
    sets = {"Window": f["ink2"], "View": mix(f["ink"], f["ink2"], 0.45), "Button": f["ink3"], "Tooltip": f["ink3"],
            "Header": f["ink"], "Complementary": f["ink"]}
    out = [f"[General]\nColorScheme=Plectrum{name.title()}\nName=Plectrum {name.title()}\nshadeSortColumn=true\n",
           "[ColorEffects:Disabled]\nColor=" + cs(f["ink3"]) + "\nColorAmount=0\nColorEffect=0\nContrastAmount=0.6\nContrastEffect=1\nIntensityAmount=0.05\nIntensityEffect=2\n",
           "[ColorEffects:Inactive]\nChangeSelectionColor=true\nColor=" + cs(f["ink2"]) + "\nColorAmount=0.02\nColorEffect=2\nContrastAmount=0.08\nContrastEffect=2\nEnable=false\nIntensityAmount=0\nIntensityEffect=0\n"]
    for k, bg in sets.items():
        d = dict(BackgroundNormal=bg, BackgroundAlternate=mix(bg, f["cream"], 0.045), **common)
        out.append(f"[Colors:{k}]\n" + "".join(f"{a}={cs(v)}\n" for a, v in sorted(d.items())))
        if k == "Header":
            out.append("[Colors:Header][Inactive]\n" + "".join(f"{a}={cs(v)}\n" for a, v in sorted({**d, "BackgroundNormal": f["ink2"]}.items())))
    sel = dict(BackgroundNormal=s[1], BackgroundAlternate=s[2], ForegroundNormal=f["ink"], ForegroundInactive=mix(f["ink"], s[1], 0.25),
               ForegroundActive=f["ink"], ForegroundLink=f["ink"], ForegroundVisited=f["ink"], ForegroundNegative=f["ink"],
               ForegroundNeutral=f["ink"], ForegroundPositive=f["ink"], DecorationFocus=s[2], DecorationHover=s[2])
    out.append("[Colors:Selection]\n" + "".join(f"{a}={cs(v)}\n" for a, v in sorted(sel.items())))
    out.append("[KDE]\ncontrast=3\n")
    out.append(f"[WM]\nactiveBackground={cs(f['ink'])}\nactiveBlend={cs(f['cream'])}\nactiveForeground={cs(f['cream'])}\n"
               f"inactiveBackground={cs(f['ink2'])}\ninactiveBlend={cs(f['dim'])}\ninactiveForeground={cs(f['dim'])}\n")
    put(f"color-schemes/Plectrum{name.title()}.colors", "\n".join(out))


def konsole(name, f):
    s = f["strings"]
    violet = mix(s[0], s[5], 0.55)
    ansi = [f["ink3"], light(s[0], 0.06), s[4], s[2], light(s[5], 0.04), light(violet, 0.14), mix(s[5], s[4], 0.6), f["dim"]]
    bright = [mix(f["ink3"], f["cream"], 0.35), light(s[0], 0.16), light(s[4], 0.10), s[3], light(s[5], 0.18), light(violet, 0.26), light(s[4], 0.16), f["cream"]]
    out = [f"[General]\nAnchor=0.5,0.5\nBlur=false\nColorRandomization=false\nDescription=Plectrum {name.title()}\nOpacity=1\nWallpaper=\n"]
    bg = mix(f["ink"], f["ink2"], 0.3)
    for k, n, b in (("Background", bg, f["ink2"]), ("Foreground", f["cream"], "#ffffff")):
        out += [f"[{k}]\nColor={cs(n)}\n", f"[{k}Intense]\nColor={cs(b)}\n", f"[{k}Faint]\nColor={cs(mix(n, bg, 0.35))}\n"]
    for i in range(8):
        out += [f"[Color{i}]\nColor={cs(ansi[i])}\n", f"[Color{i}Intense]\nColor={cs(bright[i])}\n", f"[Color{i}Faint]\nColor={cs(mix(ansi[i], bg, 0.35))}\n"]
    put(f"konsole/Plectrum{name.title()}.colorscheme", "\n".join(out))


# ------------------------------------------------------------------ svg helpers
def svg(w, h, body, defs="", css=True):
    style = """<style type="text/css" id="current-color-scheme">.ColorScheme-Text{color:#ffefd2;}.ColorScheme-Background{color:#20101a;}
.ColorScheme-Highlight{color:#ff7633;}.ColorScheme-NeutralText{color:#ffb12f;}.ColorScheme-ViewBackground{color:#180b13;}</style>""" if css else ""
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
    put(base + "metadata.json", json.dumps({"KPlugin": {"Authors": [{"Name": "Plectrum"}], "Category": "", "Description": "Dark wood, cream binding. Follows the colour scheme.",
        "Id": "plectrum", "License": "MIT", "Name": "Plectrum", "Version": "2.0", "EnabledByDefault": True}, "X-Plasma-API": "5.0"}, indent=4))
    bg = 'class="ColorScheme-Background" fill="currentColor" fill-opacity="{}"'
    edge = 'class="ColorScheme-Text" stroke="currentColor" stroke-opacity="0.14"'

    def box(path, r, op, margin, ext, alpha, extra=""):
        a, size = frame("", 0, 0, r, 16, bg.format(op), edge)
        b, _ = frame("mask-", 100, 0, r, 16, 'fill="#000"')
        c, defs = shadow(0, 100, ext, alpha)
        put(base + path, svg(400, 400, a + b + c + hints(200, 0, left=margin, right=margin, top=margin, bottom=margin) + extra, defs))

    for pre, op in (("", 0.93), ("solid/", 1), ("translucent/", 0.86)):
        box(pre + "widgets/panel-background.svg", 14, op, 4, 22, 0.42,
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


# ------------------------------------------------------------------ window frames
def window_frames(name, f):
    """Every window sits on six strings: the bottom border is six one-pixel stripes."""
    base, s = f"aurorae/plectrum-{name}/", f["strings"]
    K, P, T, B = 4, 46, 34, 8               # pixels per unit, room for the shadow, title bar, bottom border
    win, side, low, mid = 320, 40, 36, 32   # sample window; how much of it the edge pieces keep; stretch part
    full = win + 2 * P

    def shape(inset):
        m = Image.new("L", (full * K,) * 2)
        d, lo, hi = ImageDraw.Draw(m), (P + inset) * K, (full - P - inset) * K - 1
        d.rounded_rectangle((lo, lo, hi, hi - 60 * K), (11 - inset) * K, fill=255)
        d.rounded_rectangle((lo, lo + 60 * K, hi, hi), (7 - inset) * K, fill=255)
        return m

    def deco(pre, ox, title, rim, stripes, alpha):
        outer, inner = shape(0), shape(1)
        blur = ImageChops.offset(outer, 0, 7 * K).filter(ImageFilter.GaussianBlur(12 * K)).point(lambda v: int(v * alpha))
        im = Image.new("RGBA", outer.size)
        im.putalpha(blur)
        paint = Image.new("RGBA", im.size, rim)
        paint.paste(Image.new("RGBA", im.size, title), (0, 0), inner)
        d = ImageDraw.Draw(paint)
        for k, c in enumerate(stripes):
            y = (full - P - B + 1 + k) * K           # one dark row above, the rim below
            d.rectangle((0, y, full * K, y + K - 1), fill=c)
        paint.putalpha(outer)
        im.alpha_composite(paint)
        cols = (("left", 0, P + side), ("", full // 2, mid), ("right", full - P - side, P + side))
        rows = (("top", 0, P + T), ("", full // 2, mid), ("bottom", full - P - B - low, P + B + low))
        out, Y = "", 0
        for rn, y, h in rows:
            X = ox
            for cn, x, w in cols:
                buf = io.BytesIO()
                im.crop((x * K, y * K, (x + w) * K, (y + h) * K)).save(buf, "PNG", optimize=True)
                out += f'<image id="{pre}{(rn + cn) or "center"}" x="{X}" y="{Y}" width="{w}" height="{h}" preserveAspectRatio="none" xlink:href="data:image/png;base64,{base64.b64encode(buf.getvalue()).decode()}"/>\n'
                X += w
            Y += h
        return out

    high = list(reversed(s))
    body = deco("decoration-", 0, f["ink"], mix(f["ink"], f["cream"], 0.22), high, 0.88)
    body += deco("decoration-inactive-", 220, f["ink2"], mix(f["ink2"], f["cream"], 0.10), [mix(c, f["ink2"], 0.74) for c in high], 0.55)
    body += f'<rect id="decoration-maximized-center" x="440" y="0" width="40" height="40" fill="{f["ink"]}"/><rect id="decoration-maximized-inactive-center" x="440" y="50" width="40" height="40" fill="{f["ink2"]}"/>'
    put(base + "decoration.svg", svg(480, 220, body, css=False))

    glyph = {"close": "M35 24 L65 54 M65 24 L35 54", "maximize": "M34 50 L50 28 L66 50", "restore": "M34 28 L50 50 L66 28", "minimize": "M32 42 H68",
             "alldesktops": "M50 27 V53 M37 40 H63", "keepabove": "M34 46 L50 30 L66 46 M36 24 H64", "keepbelow": "M34 32 L50 48 L66 32 M36 56 H64",
             "shade": "M34 30 H66 M40 44 L50 54 L60 44", "help": "M40 32 Q50 20 59 31 Q61 39 50 44 V48 M50 56 V57", "menu": "M34 28 H66 M34 40 H66 M38 52 H62"}
    colour = {"close": s[0], "maximize": s[2], "restore": s[2], "minimize": s[4]}
    for b_, path in glyph.items():
        c, body = colour.get(b_, mix(f["ink3"], f["cream"], 0.45)), ""
        states = {"active": (c, f["ink"], 0, 1), "hover": (light(c, 0.10), f["ink"], -10, 1.12), "pressed": (mix(c, f["ink"], 0.25), f["ink"], 8, 0.92),
                  "inactive": (mix(f["ink3"], f["cream"], 0.16), f["ink2"], 0, 1), "hover-inactive": (c, f["ink"], -10, 1.12), "deactivated": (f["ink3"], f["ink2"], 0, 1)}
        for i, (st, (bg, ink, rot, k)) in enumerate(states.items()):
            x = i * 130
            body += (f'<g id="{st}-center"><rect x="{x}" y="0" width="120" height="120" fill="#000" fill-opacity="0"/>'
                     f'<g transform="translate({x + 60} 60) rotate({rot}) scale({0.86 * k}) translate(-50 -52)"><path d="{PICK}" fill="{bg}"/>'
                     f'<path d="{path}" fill="none" stroke="{ink}" stroke-width="9" stroke-linecap="round" stroke-linejoin="round"/></g></g>\n')
        put(base + b_ + ".svg", svg(780, 120, body, css=False))
    put(base + f"plectrum-{name}rc", f"""[General]
ActiveTextColor={cs(f['cream'])},255
InactiveTextColor={cs(f['dim'])},255
UseTextShadow=false
TitleAlignment=Center
TitleVerticalAlignment=Center
Animation=140
DecorationPosition=0
Shadow=true

[Layout]
BorderLeft=1
BorderRight=1
BorderBottom={B}
TitleEdgeTop=6
TitleEdgeBottom=6
TitleEdgeLeft=10
TitleEdgeRight=10
TitleEdgeTopMaximized=6
TitleEdgeBottomMaximized=6
TitleEdgeLeftMaximized=10
TitleEdgeRightMaximized=10
TitleBorderLeft=10
TitleBorderRight=10
TitleHeight=22
ButtonWidth=22
ButtonHeight=22
ButtonSpacing=6
ButtonMarginTop=0
ExplicitButtonSpacer=8
PaddingTop={P}
PaddingBottom={P}
PaddingLeft={P}
PaddingRight={P}
""")
    put(base + "metadata.desktop", f"""[Desktop Entry]
Name=Plectrum {name.title()}
Comment=Every window sits on six strings
X-KDE-PluginInfo-Author=Plectrum
X-KDE-PluginInfo-Name=plectrum-{name}
X-KDE-PluginInfo-Version=2.0
X-KDE-PluginInfo-License=MIT
""")


# ------------------------------------------------------------------ cursors
def bezier(path, n=24):
    t = re.findall(r"[MCZ]|-?[\d.]+", path)
    pts, i, cur = [], 0, None
    while i < len(t):
        if t[i] == "M":
            cur = (float(t[i + 1]), float(t[i + 2])); pts.append(cur); i += 3
        elif t[i] == "C":
            a, b, c = [(float(t[i + k]), float(t[i + k + 1])) for k in (1, 3, 5)]
            for k in range(1, n + 1):
                u = k / n
                pts.append(tuple((1 - u) ** 3 * cur[d] + 3 * (1 - u) ** 2 * u * a[d] + 3 * (1 - u) * u * u * b[d] + u ** 3 * c[d] for d in (0, 1)))
            cur = c; i += 7
        else:
            i += 1
    return np.array(pts)


POINT = "M50 2 C70 2 86 7 90 20 C94 36 70 90 56 113 C53 118 47 118 44 113 C30 90 6 36 10 20 C14 7 30 2 50 2 Z"
INK, CREAM = "#12080e", "#ffefd2"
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


def pick_at(pen, tip, length, angle, fill, edge=1.5):
    """A pick whose point is at `tip`; angle 0 points down, 135 points to the upper left."""
    p = (bezier(POINT) - (50, 116)) * (length / 114)
    a = math.radians(angle)
    rot = np.array([[math.cos(a), math.sin(a)], [-math.sin(a), math.cos(a)]])
    c = np.array([0, -70 * length / 114])
    for grow, col in ((edge, INK), (0, fill)):
        q = p + (p - c) / np.linalg.norm(p - c, axis=1, keepdims=True) * grow
        pen.poly(q @ rot + tip, col)


def arrows(pen, dirs, reach=11.5, c=CREAM):
    for grow, col in ((1.5, INK), (0, c)):
        for deg in dirs:
            a = math.radians(deg)
            u, v = np.array([math.cos(a), math.sin(a)]), np.array([-math.sin(a), math.cos(a)])
            o = np.array([16, 16])
            head = [o + u * (reach + grow * 1.5), o + u * (reach - 5.5 - grow * 0.6) + v * (4.6 + grow * 1.5), o + u * (reach - 5.5 - grow * 0.6) - v * (4.6 + grow * 1.5)]
            pen.poly(head, col)
            pen.line([o, o + u * (reach - 5)], col, 2.4 + 2 * grow)


def record(pen, x, y, r, turn, strings):
    pen.dot(x, y, r + 1.3, CREAM)
    pen.dot(x, y, r, INK)
    for k, c in enumerate(strings[:3]):
        pen.dot(x, y, r * (0.74 - 0.16 * k), c)
    pen.dot(x, y, r * 0.22, CREAM)
    for half in (0, math.pi):
        a = turn + half
        pen.line([(x + r * 0.30 * math.cos(a), y + r * 0.30 * math.sin(a)), (x + r * 0.84 * math.cos(a), y + r * 0.84 * math.sin(a))], CREAM, r * 0.10)


def write_xcursor(path, sizes, hot):
    chunks = []
    for nominal, frames in sorted(sizes.items()):
        for fr in frames:
            w, h = fr.size
            px = np.asarray(fr, dtype=np.float32)
            a = px[..., 3:4] / 255
            c = np.round(px[..., :3] * a).astype(np.uint32)
            argb = (px[..., 3].astype(np.uint32) << 24) | (c[..., 0] << 16) | (c[..., 1] << 8) | c[..., 2]
            chunks.append((nominal, struct.pack("<9I", 36, 0xFFFD0002, nominal, 1, w, h, round(hot[0] / 32 * w), round(hot[1] / 32 * h), 42 if len(frames) > 1 else 0) + argb.astype("<u4").tobytes()))
    pos, toc = 16 + 12 * len(chunks), b""
    for nominal, data in chunks:
        toc += struct.pack("<III", 0xFFFD0002, nominal, pos)
        pos += len(data)
    with open(path, "wb") as f:
        f.write(struct.pack("<4sIII", b"Xcur", 16, 0x10000, len(chunks)) + toc + b"".join(d for _, d in chunks))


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


def cursors(strings):
    d = os.path.join(OUT, "cursors/Plectrum/cursors")
    os.makedirs(d)
    tip = (2.4, 2.4)

    def question(p):
        pick_at(p, tip, 21, 135, CREAM)
        pts = [(21 + 3.2 * math.cos(a), 20.5 + 3.2 * math.sin(a)) for a in np.linspace(-math.pi * 0.95, math.pi * 0.35, 16)] + [(21, 25)]
        p.line(pts, INK, 5); p.dot(21, 28.6, 2.5, INK); p.line(pts, strings[2], 2.4); p.dot(21, 28.6, 1.3, strings[2])

    def ibeam(p):
        for c, w in ((INK, 4.6), (CREAM, 1.9)):
            p.line([(16, 6), (16, 26)], c, w)
            for y in (5, 27):
                p.line([(12.4, y), (19.6, y)], c, w)

    def cross(p):
        for c, w, r in ((INK, 4.4, 4.6), (CREAM, 1.8, 4.6)):
            for a in range(4):
                u = (math.cos(a * math.pi / 2), math.sin(a * math.pi / 2))
                p.line([(16 + u[0] * 5.5, 16 + u[1] * 5.5), (16 + u[0] * 12, 16 + u[1] * 12)], c, w)
        p.dot(16, 16, 2.4, INK); p.dot(16, 16, 1.2, strings[0])

    def no(p):
        p.ring(16, 16, 9.5, 6.4, INK); p.line([(9.6, 9.6), (22.4, 22.4)], INK, 6); p.ring(16, 16, 9.5, 3.4, strings[0]); p.line([(9.6, 9.6), (22.4, 22.4)], strings[0], 3.2)

    draw = {
        "default": (lambda p, t: pick_at(p, tip, 25, 138, CREAM), tip, 1),
        "pointer": (lambda p, t: pick_at(p, tip, 27, 138, strings[2]), tip, 1),
        "progress": (lambda p, t: (pick_at(p, tip, 19, 135, CREAM), record(p, 23, 23, 7, t, strings)), tip, 18),
        "wait": (lambda p, t: record(p, 16, 16, 12.5, t, strings), (16, 16), 18),
        "text": (lambda p, t: ibeam(p), (16, 16), 1),
        "crosshair": (lambda p, t: cross(p), (16, 16), 1),
        "not-allowed": (lambda p, t: no(p), (16, 16), 1),
        "help": (lambda p, t: question(p), tip, 1),
        "move": (lambda p, t: arrows(p, (0, 90, 180, 270), 13.5), (16, 16), 1),
        "grab": (lambda p, t: (arrows(p, (0, 90, 180, 270), 13.5, strings[4])), (16, 16), 1),
        "grabbing": (lambda p, t: (arrows(p, (0, 90, 180, 270), 11, strings[1])), (16, 16), 1),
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
                fn(pen, math.pi * k / n)            # half a turn: the two grooves look the same
                frames.append(pen.done())
            sizes[nominal] = frames
        write_xcursor(os.path.join(d, name), sizes, hot)
        sheet.alpha_composite(sizes[64][0], (i * 112 + 13, 13))
        for a in ALIASES[name].split():
            os.symlink(name, os.path.join(d, a))
    put("cursors/Plectrum/index.theme", "[Icon Theme]\nName=Plectrum\nComment=The pointer is a plectrum\nInherits=breeze_cursors\n")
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
    # Plectrum answers the volume keys itself, with a scale
    subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-f", "lavfi", "-i", "anullsrc=r=48000:cl=mono", "-t", "0.02", "-c:a", "libvorbis", os.path.join(d, "audio-volume-change.oga")], check=True)
    put("sounds/plectrum/index.theme", "[Sound Theme]\nName=Plectrum\nComment=Plucked strings\nInherits=freedesktop\nDirectories=stereo\n\n[stereo]\nOutputProfile=stereo\n")


# ------------------------------------------------------------------ still picture of the stage (lock screen, previews)
def still(f, W, H):
    k = 2
    w, h, u = W * k, H * k, H / 1080 * k
    cx, cy, R0 = 0.70 * w, 0.43 * h, 198 * u
    y, x = np.mgrid[0:h, 0:w].astype(np.float32)
    d = np.hypot(x - cx, y - cy) / (1150 * u)
    core, mid, edge, dot = (np.array(rgb(c), np.float32) for c in (f["core"], f["mid"], f["ink"], f["dot"]))
    t = np.clip(d, 0, 1)[..., None]
    img = np.where(t < 0.5, core * 0.80 * (1 - t * 2) + mid * t * 2, mid * (2 - t * 2) + edge * (t * 2 - 1))
    c, s, cell = math.cos(0.42), math.sin(0.42), 15 * u
    a, b = (x * c + y * s) / cell, (-x * s + y * c) / cell
    tone = np.clip(1 - d * 1.15, 0, 1) ** 1.2 * 0.42
    ink = np.clip((tone - np.hypot(a - np.floor(a) - 0.5, b - np.floor(b) - 0.5)) * cell + 0.5, 0, 1) * np.clip(1.1 - d, 0, 1) * 0.34
    img = img * (1 - ink[..., None]) + dot * ink[..., None]
    pitch, F, drop, bend = 22 * u, 150 * u, 103 * u, (0.31 * w, 0.54 * w)
    xs = np.arange(w, dtype=np.float64)
    e = np.clip((xs - bend[0]) / (bend[1] - bend[0]), 0, 1)
    axis = drop * (1 - e * e * (3 - 2 * e))
    for row in range(6):
        off = abs(row - 2.5) * pitch
        R = max(off, R0 + ((2 - row if row < 3 else row - 3) + 0.8) * pitch)
        D = math.sqrt((R + F) ** 2 - (off + F) ** 2)
        dx, join = np.abs(xs - cx), D * R / (R + F)
        hgt = np.where(dx < join, np.sqrt(np.maximum(R * R - dx * dx, 0)), np.where(dx < D, off + F - np.sqrt(np.maximum(F * F - (D - dx) ** 2, 0)), off))
        line, half = cy + (-1 if row < 3 else 1) * hgt + axis, (5.5 + row * 1.3) * u / 2
        band = slice(int(line.min() - 3 * half), int(line.max() + 3 * half))
        away = np.abs(y[band] - line) / np.sqrt(1 + np.gradient(line) ** 2)         # distance to the string
        a = np.clip(half - away + 0.5, 0, 1)[..., None].astype(np.float32)
        img[band] = img[band] * (1 - a) + np.array(rgb(f["strings"][5 - row]), np.float32) * a
    img += np.random.default_rng(6).random((h, w, 1), np.float32) * 2 - 0.5         # dither, or the dark parts show bands
    img = Image.fromarray(img.clip(0, 255).astype(np.uint8)).convert("RGB")
    dr = ImageDraw.Draw(img)
    for r, c in ((1, f["ink"]), (0.955, mix(f["ink"], f["cream"], 0.05)), (0.91, f["ink"]), (0.80, f["cream"]), (0.786, mix(f["strings"][0], f["ink"], 0.12))):
        dr.ellipse((cx - R0 * r, cy - R0 * r, cx + R0 * r, cy + R0 * r), fill=c)
    p = (bezier(PICK) - (50, 52)) * (R0 * 0.0085)
    dr.polygon([(cx + q[0], cy + q[1]) for q in p], fill=f["cream"])
    return img.resize((W, H), Image.LANCZOS)


def icon(f):
    lines = "".join(f'<rect x="{50 - w / 2}" y="{y}" width="{w}" height="7" rx="3.5" fill="{f["ink"]}"/>' for y, w in ((27, 62), (43, 50), (59, 36)))
    put("icons/plectrum.svg", f'<svg xmlns="http://www.w3.org/2000/svg" width="128" height="128" viewBox="0 0 128 128"><g transform="translate(64 64) rotate(-12) scale(1.02) translate(-50 -58)"><path d="{PICK}" fill="{f["strings"][1]}"/>{lines}</g></svg>\n')


if __name__ == "__main__":
    shutil.rmtree(OUT, ignore_errors=True)
    fs = finishes()
    for name, f in fs.items():
        colour_scheme(name, f)
        konsole(name, f)
        window_frames(name, f)
        os.makedirs(os.path.join(OUT, "wallpapers"), exist_ok=True)
        still(f, 3840, 2160).save(os.path.join(OUT, f"wallpapers/plectrum-{name}.jpg"), quality=90)
    plasma_style()
    icon(fs["sunburst"])
    sheet = cursors(fs["sunburst"]["strings"])
    if len(sys.argv) > 1:
        sheet.convert("RGB").save(sys.argv[1])
    sounds()
