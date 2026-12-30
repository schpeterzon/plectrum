"""Writes a look as KDE files: colour scheme, terminal colours (Konsole, kitty, zsh), window frame, pointer and lock-screen picture."""
import base64
import io
import math
import os
import random
import re
import shutil
import struct

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter

from skin import DATA, HOME, LOOKS, hexa, hsl, rgb, to_hsl

ICONS = os.path.expanduser("~/.icons")          # KDE does not look for pointers in ~/.local/share/icons everywhere
TERMINAL = os.path.join(HOME, "terminal")       # kitty.conf and colours.zsh for the current look; kitty and zsh read them from here
JUDGED = {"great": "#66ccff", "ok": "#b3ff66", "meh": "#ffcc22", "miss": "#ff4060"}     # osu!'s 300, 100, 50 and miss


def put(path, text):
    """Write a whole file at once: a shell or terminal reading it at that moment sees the old one or the new one."""
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path + ".new", "w") as f:
        f.write(text)
    os.replace(path + ".new", path)


def mix(a, b, t):
    return hexa([x + (y - x) * t for x, y in zip(rgb(a), rgb(b))])


def light(c, by):
    h, s, l = to_hsl(c)
    return hsl(h, s, l + by)


def cs(c):
    return ",".join(map(str, rgb(c)))


def on(c):
    """Black or white, whichever can be read on c."""
    r, g, b = ((v / 255) ** 2.2 for v in rgb(c))
    return "#15121c" if 0.2126 * r + 0.7152 * g + 0.0722 * b > 0.30 else "#ffffff"


def paths(key):
    return {"colours": f"{DATA}/color-schemes/Plectrum{key}.colors", "konsole": f"{DATA}/konsole/Plectrum{key}.colorscheme",
            "frame": f"{DATA}/aurorae/themes/plectrum-{key}", "cursor": f"{ICONS}/Plectrum-{key}", "look": os.path.join(LOOKS, key)}


def remove(key):
    if re.fullmatch(r"[0-9a-f]{1,8}", key):
        for p in paths(key).values():
            shutil.rmtree(p, ignore_errors=True) if os.path.isdir(p) else os.path.exists(p) and os.remove(p)


def write(look, cursor, out):
    key, c, p = look["key"], look["colours"], paths(look["key"])
    name = re.sub(r"[\x00-\x1f=\[\]]", "", look["name"])
    put(p["colours"], colour_scheme(key, name, c))
    put(p["konsole"], konsole(name, c))
    window_frame(p["frame"], key, name, c)
    look["cursor"] = "Plectrum"
    if cursor:
        skin_cursor(p["cursor"], name, *cursor)
        look["skinCursor"] = f"Plectrum-{key}"
    if "background" not in look["images"]:
        still(c).save(os.path.join(out, "lock.jpg"), quality=92)
    look["lock"] = look["images"].get("background", {}).get("src") or "file://" + os.path.join(out, "lock.jpg")
    put(os.path.join(TERMINAL, "kitty.conf"), kitty(name, c, look["menu"], look.get("hard", False)))
    if os.path.exists(old := os.path.join(out, "terminal.png")):     # kitty's picture until 2026-12: the desktop shows through now
        os.remove(old)
    put(os.path.join(TERMINAL, "colours.zsh"), zsh(name, c, look["menu"]))


# ------------------------------------------------------------------ colours
def colour_scheme(key, name, f):
    a = f["accent"]
    common = dict(ForegroundNormal=f["text"], ForegroundInactive=f["dim"], ForegroundActive=a, ForegroundLink=light(mix(a, "#66ccff", 0.55), 0.04),
                  ForegroundVisited=mix(a, f["dim"], 0.5), ForegroundNegative="#ff6680", ForegroundNeutral="#ffcc22", ForegroundPositive="#b3ff66", DecorationFocus=a, DecorationHover=a)
    sets = {"Window": f["b5"], "View": mix(f["b6"], f["b5"], 0.35), "Button": f["b4"], "Tooltip": f["b4"], "Header": f["b6"], "Complementary": f["b6"]}
    out = [f"[General]\nColorScheme=Plectrum{key}\nName=Plectrum: {name}\nshadeSortColumn=true\n",
           "[ColorEffects:Disabled]\nColor=" + cs(f["b4"]) + "\nColorAmount=0\nColorEffect=0\nContrastAmount=0.6\nContrastEffect=1\nIntensityAmount=0.05\nIntensityEffect=2\n",
           "[ColorEffects:Inactive]\nChangeSelectionColor=true\nColor=" + cs(f["b5"]) + "\nColorAmount=0.02\nColorEffect=2\nContrastAmount=0.08\nContrastEffect=2\nEnable=false\nIntensityAmount=0\nIntensityEffect=0\n"]

    def group(k, d):
        out.append(f"[Colors:{k}]\n" + "".join(f"{x}={cs(v)}\n" for x, v in sorted(d.items())))
    for k, bg in sets.items():
        d = dict(BackgroundNormal=bg, BackgroundAlternate=mix(bg, f["text"], 0.04), **common)
        group(k, d)
        if k == "Header":
            group("Header][Inactive", {**d, "BackgroundNormal": f["b5"]})
    ink = on(a)
    group("Selection", dict(BackgroundNormal=a, BackgroundAlternate=light(a, -0.06), ForegroundInactive=mix(ink, a, 0.25), DecorationFocus=a, DecorationHover=a,
                            **{"Foreground" + x: ink for x in ("Normal", "Active", "Link", "Visited", "Negative", "Neutral", "Positive")}))
    out.append("[KDE]\ncontrast=3\n")
    out.append(f"[WM]\nactiveBackground={cs(f['head'])}\nactiveBlend={cs(f['text'])}\nactiveForeground={cs(f['text'])}\n"
               f"inactiveBackground={cs(f['b5'])}\ninactiveBlend={cs(f['dim'])}\ninactiveForeground={cs(f['dim'])}\n")
    return "\n".join(out)


def ansi(f):
    """Background and the 16 terminal colours. Only black, magenta and white follow the skin, so programs stay readable."""
    normal = [f["b3"], "#ff6680", "#a5e05a", "#ffcc22", "#6aa8ff", f["accent"] if max(rgb(f["accent"])) - min(rgb(f["accent"])) > 40 else "#ff8ac4", "#66dcee", f["dim"]]
    bright = [mix(f["b3"], f["text"], 0.35)] + [light(c, 0.09) for c in normal[1:7]] + ["#ffffff"]
    return mix(f["b6"], f["b5"], 0.2), normal, bright


def konsole(name, f):
    bg, normal, bright = ansi(f)
    out = [f"[General]\nAnchor=0.5,0.5\nBlur=false\nColorRandomization=false\nDescription=Plectrum: {name}\nOpacity=1\nWallpaper=\n"]
    for k, n, b in (("Background", bg, f["b5"]), ("Foreground", "#f4f2fa", "#ffffff")):
        out += [f"[{k}]\nColor={cs(n)}\n", f"[{k}Intense]\nColor={cs(b)}\n", f"[{k}Faint]\nColor={cs(mix(n, bg, 0.35))}\n"]
    for i in range(8):
        out += [f"[Color{i}]\nColor={cs(normal[i])}\n", f"[Color{i}Intense]\nColor={cs(bright[i])}\n", f"[Color{i}Faint]\nColor={cs(mix(normal[i], bg, 0.35))}\n"]
    return "\n".join(out)


def svg(w, h, body):
    return (f'<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="{w}" height="{h}" viewBox="0 0 {w} {h}">'
            f"{body}\n</svg>\n")



def tri(d, x, y, w, fill):
    d.polygon([(x, y), (x + w / 2, y + w * 0.866), (x - w / 2, y + w * 0.866)], fill=fill)


def triangles(size, n, seed, lo, hi, dark=0.5, strength=1.0):
    """A transparent sheet of osu!-style triangles."""
    r, sheet = random.Random(seed), Image.new("RGBA", size)
    for w in sorted((lo + (hi - lo) * r.random() ** 2 for _ in range(n)), reverse=True):
        one = Image.new("RGBA", size)
        shade, a = ((0, 0, 0), 60) if r.random() < dark else ((255, 255, 255), 30)
        tri(ImageDraw.Draw(one), r.random() * size[0], r.random() * (size[1] + w) - w, w, (*shade, int(a * strength * (0.4 + 0.6 * r.random()))))
        sheet = Image.alpha_composite(sheet, one)
    return sheet


def blend(size, a, b, down=False):
    g = Image.linear_gradient("L").resize(size) if down else Image.linear_gradient("L").rotate(90).resize(size)
    return Image.composite(Image.new("RGBA", size, b), Image.new("RGBA", size, a), g)


# ------------------------------------------------------------------ window frame
def window_frame(base, key, name, f):
    """A title bar like the headers on osu!'s pages: one hue, a few triangles at both ends."""
    K, P, T, B = 3, 46, 36, 4               # pixels per unit, room for the shadow, title bar, bottom border
    win, side, low, mid = 320, 120, 36, 32  # sample window; how much of it the edge pieces keep; stretch part
    full = win + 2 * P

    def shape(inset):
        m = Image.new("L", (full * K,) * 2)
        lo, hi = (P + inset) * K, (full - P - inset) * K - 1
        ImageDraw.Draw(m).rounded_rectangle((lo, lo, hi, hi), (10 - inset) * K, fill=255)
        return m
    outer, inner = shape(0), shape(1)
    deco = triangles((side * K, T * K), 12, 5, 14 * K, 52 * K, 0.3, 1.5)
    fade = Image.linear_gradient("L").rotate(90).resize(deco.size)      # strong at the corner, gone towards the title
    left, right = deco.copy(), deco.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
    left.putalpha(ImageChops.multiply(deco.getchannel("A"), ImageChops.invert(fade)))
    right.putalpha(ImageChops.multiply(right.getchannel("A"), fade))

    def pieces(pre, ox, title, body, rim, alpha, art):
        im = Image.new("RGBA", outer.size)
        im.putalpha(ImageChops.offset(outer, 0, 7 * K).filter(ImageFilter.GaussianBlur(12 * K)).point(lambda v: int(v * alpha)))
        paint = Image.new("RGBA", im.size, rim)
        face = Image.new("RGBA", im.size, body)
        face.paste(title, (0, 0, full * K, (P + T) * K))
        if art:
            face.alpha_composite(left, (P * K, P * K))
            face.alpha_composite(right, ((full - P - side) * K, P * K))
        paint.paste(face, (0, 0), inner)
        paint.putalpha(outer)
        im.alpha_composite(paint)
        cols = (("left", 0, P + side), ("", full // 2, mid), ("right", full - P - side, P + side))
        rows = (("top", 0, P + T), ("", full // 2, mid), ("bottom", full - P - B - low, P + B + low))
        out, Y = "", 0
        for rn, y, h in rows:
            X = ox
            for cn, x, w in cols:
                buf = io.BytesIO()
                im.crop((x * K, y * K, (x + w) * K, (y + h) * K)).save(buf, "PNG")
                out += f'<image id="{pre}{(rn + cn) or "center"}" x="{X}" y="{Y}" width="{w}" height="{h}" preserveAspectRatio="none" xlink:href="data:image/png;base64,{base64.b64encode(buf.getvalue()).decode()}"/>\n'
                X += w
            Y += h
        return out
    body = pieces("decoration-", 0, f["head"], f["b5"], mix(f["head"], f["text"], 0.16), 0.85, True)
    body += pieces("decoration-inactive-", 380, f["b5"], f["b5"], mix(f["b5"], f["text"], 0.08), 0.5, False)
    body += f'<rect id="decoration-maximized-center" x="760" y="0" width="40" height="40" fill="{f["head"]}"/><rect id="decoration-maximized-inactive-center" x="760" y="50" width="40" height="40" fill="{f["b5"]}"/>'
    put(f"{base}/decoration.svg", svg(800, 260, body))
    glyph = {"close": "M42 42 L78 78 M78 42 L42 78", "maximize": "M42 56 V42 H56 M64 42 H78 V56 M78 64 V78 H64 M56 78 H42 V64", "restore": "M42 56 H56 V42 M64 42 V56 H78 M78 64 H64 V78 M56 78 V64 H42", "minimize": "M42 62 H78",
             "alldesktops": "M60 42 V78 M42 60 H78", "keepabove": "M42 70 L60 52 L78 70 M42 42 H78", "keepbelow": "M42 50 L60 68 L78 50 M42 78 H78",
             "shade": "M42 46 H78 M46 62 L60 76 L74 62", "help": "M48 52 Q60 34 72 50 Q74 60 60 64 V68 M60 78 V79", "menu": "M42 46 H78 M42 60 H78 M42 74 H78"}
    for b, path in glyph.items():
        hot = "#ed1f6b" if b == "close" else "#ffffff"
        states = {"active": (None, 0, 0.92), "hover": (hot, 1 if b == "close" else 0.20, 1), "pressed": (hot, 0.8 if b == "close" else 0.34, 1), "inactive": (None, 0, 0.45),
                  "hover-inactive": (hot, 1 if b == "close" else 0.20, 1), "deactivated": (None, 0, 0.2)}
        body = ""
        for i, (st, (bg, op, ink)) in enumerate(states.items()):
            x = i * 130
            plate = f'<rect x="{x + 4}" y="4" width="112" height="112" rx="30" fill="{bg}" fill-opacity="{op}"/>' if bg else ""
            body += (f'<g id="{st}-center"><rect x="{x}" y="0" width="120" height="120" fill="#000" fill-opacity="0"/>{plate}'
                     f'<path transform="translate({x} 0)" d="{path}" fill="none" stroke="#fff" stroke-opacity="{ink}" stroke-width="9" stroke-linecap="round" stroke-linejoin="round"/></g>\n')
        put(f"{base}/{b}.svg", svg(780, 120, body))
    put(f"{base}/plectrum-{key}rc", f"""[General]
ActiveTextColor={cs(f['text'])},255
InactiveTextColor={cs(f['dim'])},255
UseTextShadow=false
TitleAlignment=Left
TitleVerticalAlignment=Center
Animation=120
DecorationPosition=0
Shadow=true

[Layout]
BorderLeft=1
BorderRight=1
BorderBottom={B}
TitleEdgeTop=5
TitleEdgeBottom=5
TitleEdgeLeft=10
TitleEdgeRight=8
TitleEdgeTopMaximized=5
TitleEdgeBottomMaximized=5
TitleEdgeLeftMaximized=10
TitleEdgeRightMaximized=8
TitleBorderLeft=10
TitleBorderRight=10
TitleHeight=26
ButtonWidth=26
ButtonHeight=26
ButtonSpacing=4
ButtonMarginTop=0
ExplicitButtonSpacer=8
PaddingTop={P}
PaddingBottom={P}
PaddingLeft={P}
PaddingRight={P}
""")
    put(f"{base}/metadata.desktop", f"[Desktop Entry]\nName=Plectrum: {name}\nX-KDE-PluginInfo-Author=Plectrum\nX-KDE-PluginInfo-Name=plectrum-{key}\nX-KDE-PluginInfo-Version=3.0\nX-KDE-PluginInfo-License=MIT\n")


# ------------------------------------------------------------------ lock screen
def kitty(name, f, menu, hard=False):
    bg, normal, bright = ansi(f)
    accent = f["accent"]
    tint = mix(bg, accent, 0.14)        # the skin's dark, leaning to its accent; the desktop shows through it. No blur: KWin's is so strong that the window looks solid
    lines = [f"# Plectrum: the colours of {name}. Rewritten when the skin changes; put your own settings in kitty.conf.",
             "foreground #f4f2fa", f"background {tint}", "background_opacity " + ("1" if hard else "0.7"), "background_blur 0", "dynamic_background_opacity yes",
             f"selection_background {mix(accent, bg, 0.45)}", "selection_foreground #ffffff",
             f"cursor {accent}", "cursor_text_color background", "cursor_shape beam", "cursor_blink_interval 0",
             "cursor_trail 3", "cursor_trail_decay 0.08 0.3", "cursor_trail_start_threshold 2",
             f"url_color {light(menu[3], 0.2)}", "url_style curly",
             f"active_border_color {accent}", f"inactive_border_color {f['b3']}", f"bell_border_color {menu[1]}",
             "visual_bell_duration 0.12", f"visual_bell_color {mix(accent, bg, 0.6)}", "enable_audio_bell no",
             "window_padding_width 6 10",
             "tab_bar_edge top", "tab_bar_style slant", "tab_bar_min_tabs 2", "tab_title_template \" {index}  {title} \"",
             f"tab_bar_background {f['b6']}", f"tab_bar_margin_color {f['b6']}",
             f"active_tab_background {accent}", f"active_tab_foreground {on(accent)}", "active_tab_font_style bold",
             f"inactive_tab_background {f['b4']}", f"inactive_tab_foreground {f['dim']}", "inactive_tab_font_style normal"]
    lines += [f"color{i} {c}" for i, c in enumerate(normal + bright)]
    return "\n".join(lines) + "\n"


def zsh(name, f, menu):
    """Colours for shell/plectrum.zsh. Plain assignments of #rrggbb values only: zsh sources this file."""
    ink = [hsl(h, min(s, 0.85), max(l, 0.72)) for h, s, l in map(to_hsl, menu)]
    arr = lambda xs: "(" + " ".join(f"'{x}'" for x in xs) + ")"
    bg = ansi(f)[0]
    every = [f["accent"], f["text"], f["dim"], bg, *menu, *ink, *(f["combo"] or [])]
    if not all(re.fullmatch(r"#[0-9a-fA-F]{6}", c) for c in every):
        raise ValueError("a colour is not #rrggbb")
    return "\n".join([
        "# Plectrum: the colours of " + re.sub(r"[\x00-\x1f]", "", name) + ". Rewritten when the skin changes.",
        f"_pl_accent='{f['accent']}' _pl_on_accent='{on(f['accent'])}' _pl_text='{f['text']}' _pl_dim='{f['dim']}'",
        f"_pl_faint='{mix(f['dim'], bg, 0.45)}' _pl_bg='{bg}'",
        f"_pl_menu={arr(menu)}", f"_pl_on={arr(on(c) for c in menu)}", f"_pl_ink={arr(ink)}", f"_pl_hits={arr(f['combo'] or [f['accent']])}",
        " ".join(f"_pl_{k}='{v}'" for k, v in JUDGED.items()), ""])


def still(f, W=2560, H=1440):
    im = blend((W, H), f["deep"], f["warm"], True)
    for seed, n, lo, hi in ((3, 26, 160, 900), (8, 40, 50, 300)):
        im = Image.alpha_composite(im, triangles((W, H), n, seed, lo, hi, 0.5, 0.9))
    noise = np.random.default_rng(6).random((H, W, 1), np.float32) * 2 - 1      # dither, or the dark parts show bands
    return Image.fromarray((np.asarray(im.convert("RGB"), np.float32) + noise).clip(0, 255).astype(np.uint8))


# ------------------------------------------------------------------ pointer
def write_xcursor(path, sizes, hot):
    """sizes: nominal size -> frames; hot: the active point as a fraction of the picture."""
    chunks = []
    for nominal, frames in sorted(sizes.items()):
        for fr in frames:
            w, h = fr.size
            px = np.asarray(fr, dtype=np.float32)
            a = px[..., 3:4] / 255
            c = np.round(px[..., :3] * a).astype(np.uint32)
            argb = (px[..., 3].astype(np.uint32) << 24) | (c[..., 0] << 16) | (c[..., 1] << 8) | c[..., 2]
            chunks.append((nominal, struct.pack("<9I", 36, 0xFFFD0002, nominal, 1, w, h, min(w - 1, int(hot[0] * w)), min(h - 1, int(hot[1] * h)), 42 if len(frames) > 1 else 0) + argb.astype("<u4").tobytes()))
    pos, toc = 16 + 12 * len(chunks), b""
    for nominal, data in chunks:
        toc += struct.pack("<III", 0xFFFD0002, nominal, pos)
        pos += len(data)
    with open(path, "wb") as f:
        f.write(struct.pack("<4sIII", b"Xcur", 16, 0x10000, len(chunks)) + toc + b"".join(d for _, d in chunks))



# the rest (text, resize arrows...) comes from the Plectrum pointer in theme/cursors
SKINNED = {
    "default": "left_ptr arrow top_left_arrow right_ptr center_ptr context-menu alias link copy dnd-link dnd-copy dnd-none dnd-ask",
    "pointer": "hand1 hand2 hand pointing_hand 9d800788f1b08800ae810202380a0822 e29285e634086352946a0e7090d73106",
    "progress": "left_ptr_watch half-busy 3ecb610c1bf2410f44200f48c40d3599 08e8e1c95fe2fc01f976f1e063a24ccd 00000000000000020006000e7e9ffc3f",
    "wait": "watch 0426c94ea35c87780ff01dc239897213",
}


def fade(im, cx, cy, xs, ys):
    """The faint glow around a cursor runs out in a circle not far from what you see well (xs, ys), or the pointer's square picture cuts it off."""
    r = np.hypot(xs + 0.5 - cx, ys + 0.5 - cy).max() + 0.5
    d = np.hypot((np.arange(im.width) + 0.5 - cx)[None, :], (np.arange(im.height) + 0.5 - cy)[:, None])
    px = np.array(im)
    px[..., 3] = (px[..., 3] * np.clip((r * 1.3 - d) / (r * 0.3), 0, 1)).astype(np.uint8)
    return Image.fromarray(px)


def skin_cursor(base, name, im, centre, rotate):
    """The skin's cursor as a system pointer. It marks its spot with its middle, or with the top left corner if the skin says so."""
    a = np.asarray(im.getchannel("A"))
    ys, xs = np.nonzero(a > 60 if (a > 60).sum() > 20 else a > 12)
    if centre:      # a square around the middle that holds everything you can see
        cx, cy = im.width / 2, im.height / 2
        r = max(cx - xs.min(), xs.max() + 1 - cx, cy - ys.min(), ys.max() + 1 - cy)
        im = fade(im, cx, cy, xs, ys)
        x0, y0, x1, y1 = im.getchannel("A").getbbox()
        r = max(r * 1.06, cx - x0, x1 - cx, cy - y0, y1 - cy)       # room for its glow, if it has one
        box, hot = (cx - r, cy - r, cx + r, cy + r), (0.5, 0.5)
    else:
        r = max(xs.max(), ys.max()) + 1
        im = fade(im, 0, 0, xs, ys)
        r = max(r, *im.getchannel("A").getbbox()[2:])
        box, hot = (0, 0, r, r), (0.0, 0.0)
    im = im.crop(tuple(round(v) for v in box))
    k = np.asarray(im.convert("RGBa").resize((512, 512), Image.LANCZOS).convert("RGBA"))        # premultiplied, or the edges go dark
    im = Image.fromarray(k)
    d = os.path.join(base, "cursors")
    os.makedirs(d)
    turn = centre and rotate
    for cur, (scale, frames) in {"default": (1.45, 1), "pointer": (1.75, 1), "progress": (1.45, 24), "wait": (1.75, 24)}.items():
        sizes = {}
        for nominal in (24, 32, 48, 64) if frames > 1 else (24, 32, 48, 64, 96):
            px = round(nominal * scale)

            def one(i):
                if turn:
                    g = im.rotate(-360 * i / frames, Image.BICUBIC)
                else:       # it must not turn, so it breathes
                    g, s = im, round(512 * (0.80 + 0.2 * math.cos(2 * math.pi * i / frames)))
                    if frames > 1:
                        g = Image.new("RGBA", im.size)
                        g.paste(im.resize((s, s), Image.BILINEAR), ((512 - s) // 2,) * 2 if centre else (0, 0))
                return g.resize((px, px), Image.LANCZOS)
            sizes[nominal] = [one(i) for i in range(frames)]
        write_xcursor(os.path.join(d, cur), sizes, hot)
        for n in SKINNED[cur].split():
            os.symlink(cur, os.path.join(d, n))
    put(f"{base}/index.theme", f"[Icon Theme]\nName=Plectrum: {name}\nInherits=Plectrum,breeze_cursors\n")
