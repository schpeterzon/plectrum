"""Draws a small picture large with clean edges.

A skin's hit circle is 128 or 256 pixels wide and the desktop's clock shows it at up to a thousand. Stretching
gives soft, stepped outlines. Skins are nearly all flat shapes with smooth edges, so this finds the two colours
an edge lies between, evens the outline out along its own direction, and draws the step between them as narrow
as the large picture allows. Soft things (glows, shadows, shading) are left soft.
"""
import numpy as np
from PIL import Image, ImageFilter

ALONG = 3.0         # how far an outline is followed to even it out, in pixels of the small picture
NARROW = 1.35       # how steep an edge gets: about one pixel of the large picture
GREY = np.array([0.3, 0.45, 0.25, 0.6], np.float32)       # one number for a colour and how solid it is


def ramp(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def resized(a, w, h, how):
    if a.ndim == 2:
        return np.asarray(Image.fromarray(a).resize((w, h), how))
    return np.stack([np.asarray(Image.fromarray(a[..., c]).resize((w, h), how)) for c in range(a.shape[2])], -1)


def around(a, f):
    """The largest (np.maximum) or smallest (np.minimum) of each pixel and its eight neighbours."""
    p = np.pad(a, 1, "edge")
    m = f(f(p[:-2], p[1:-1]), p[2:])
    return f(f(m[:, :-2], m[:, 1:-1]), m[:, 2:])


def eased(a):
    p = np.pad(a, 1, "edge")
    m = (p[:-2] + 2 * p[1:-1] + p[2:]) / 4
    return (m[:, :-2] + 2 * m[:, 1:-1] + m[:, 2:]) / 4


def blurred(a, by):
    im = Image.fromarray((a.clip(0, 1) * 255 + 0.5).astype(np.uint8))
    return np.asarray(im.filter(ImageFilter.GaussianBlur(by)), dtype=np.float32) / 255


def at(a, x, y):
    """What a picture shows between its pixels."""
    h, w = a.shape[:2]
    x, y = np.clip(x, 0, w - 1.001), np.clip(y, 0, h - 1.001)
    i, j = x.astype(np.int32), y.astype(np.int32)
    u, v, k, flat = (x - i)[:, None], (y - j)[:, None], j * w + i, a.reshape(h * w, -1)
    return (flat[k] * (1 - u) + flat[k + 1] * u) * (1 - v) + (flat[k + w] * (1 - u) + flat[k + w + 1] * u) * v


def sharp(im, width):
    """`im` drawn `width` pixels wide. Pictures that are about that large already come back as they are."""
    k = width / im.width
    if k < 1.25 or min(im.size) < 4:
        return im
    sw, sh, height = im.width, im.height, round(im.height * k)
    a = np.array(im.convert("RGBA"), dtype=np.float32) / 255
    a[..., :3] *= a[..., 3:]
    g = a @ GREY

    # the colours on both sides of an edge: the mean of a pixel's darkest and of its brightest neighbours
    p, q = np.pad(a, ((1, 1), (1, 1), (0, 0)), "edge"), np.pad(g, 1, "edge")
    lo, hi = around(g, np.minimum), around(g, np.maximum)
    step = hi - lo
    dark, bright, n, m = (np.zeros(v.shape, np.float32) for v in (a, a, g, g))
    for y in range(3):
        for x in range(3):
            c, t = p[y:y + sh, x:x + sw], (q[y:y + sh, x:x + sw] - lo) / np.maximum(step, 1e-4)
            u, v = ramp(0.1, 0, t) + 1e-6, ramp(0.9, 1, t) + 1e-6
            dark, bright, n, m = dark + c * u[..., None], bright + c * v[..., None], n + u, m + v
    sides, w = np.concatenate([dark / n[..., None], bright / m[..., None]], -1), step ** 6 + 1e-9
    even = eased(w)                 # evened out from one edge pixel to the next
    sides = np.stack([eased(sides[..., i] * w) / even for i in range(8)], -1)
    sides[..., 4:] -= sides[..., :4]
    sides = np.pad(sides, ((1, 1), (1, 1), (0, 0)), "edge")
    # an edge changes within three pixels all it changes within five; a glow goes on changing
    wide = around(hi, np.maximum) - around(lo, np.minimum)
    edge = around(ramp(0.55, 0.85, step / np.maximum(wide, 1e-4)) * ramp(0.05, 0.16, step), np.maximum)

    def tight(v, k):
        h, w = v.shape[:2]
        v, e = v.copy(), resized(edge, w, h, Image.BILINEAR)
        s = v @ GREY                # only where the picture is changing right now, so shading next to an edge stays
        slope = np.hypot(np.gradient(s, axis=0), np.gradient(s, axis=1)) * k / np.maximum(resized(step, w, h, Image.BILINEAR), 0.02)
        e = e * ramp(0.05, 0.20, slope)
        iy, ix = np.nonzero(e > 0.004)
        if len(iy):
            two = at(sides, ((ix + 0.5) * sw / w + 0.5).astype(np.float32), ((iy + 0.5) * sh / h + 0.5).astype(np.float32))
            one, way, c = two[:, :4], two[:, 4:], v[iy, ix]
            t = ((c - one) * way).sum(-1) / np.maximum((way * way).sum(-1), 1e-5)
            t = np.clip((t - 0.5) * k * NARROW + 0.5, 0, 1)[:, None]
            v[iy, ix] = c + (one + way * t - c) * e[iy, ix][:, None]
        return v

    m = min(4, max(2, round(k)))
    w, h = sw * m, sh * m
    b = np.array(resized(a, w, h, Image.BICUBIC))
    iy, ix = np.nonzero(resized(edge, w, h, Image.BILINEAR) > 0.02)
    if len(iy):             # take the steps out of an outline by averaging along it
        gx = (q[1:-1, 2:] - q[1:-1, :-2]) * 2 + q[2:, 2:] - q[2:, :-2] + q[:-2, 2:] - q[:-2, :-2]
        gy = (q[2:, 1:-1] - q[:-2, 1:-1]) * 2 + q[2:, 2:] - q[:-2, 2:] + q[2:, :-2] - q[:-2, :-2]
        xx, yy, xy = (resized(eased(v), w, h, Image.BICUBIC) for v in (gx * gx, gy * gy, gx * gy))
        turn = np.arctan2(2 * xy, xx - yy) / 2 + np.pi / 2
        tx, ty = np.cos(turn), np.sin(turn)
        clear = ramp(0.5, 0.9, (((xx - yy) ** 2 + 4 * xy * xy) / np.maximum(xx + yy, 1e-6) ** 2)[iy, ix])[:, None]
        total, weight, hop = b[iy, ix], 1.0, ALONG * m / 4
        for sign in (1, -1):
            x, y, ux, uy = ix.astype(np.float32), iy.astype(np.float32), tx[iy, ix] * sign, ty[iy, ix] * sign
            for i in range(1, 5):
                x, y = x + ux * hop, y + uy * hop
                r = float(np.exp(-(i * 0.4) ** 2 / 2))
                total, weight = total + at(b, x, y) * r, weight + r
                jx, jy = np.clip(x + 0.5, 0, w - 1).astype(np.int32), np.clip(y + 0.5, 0, h - 1).astype(np.int32)
                vx, vy = tx[jy, jx], ty[jy, jx]
                s = np.where(vx * ux + vy * uy < 0, -1, 1).astype(np.float32)
                ux, uy = vx * s, vy * s
        b[iy, ix] += (total / weight - b[iy, ix]) * clear
        for _ in range(2):  # round off what is left of them, and put back what that took from the small picture
            c = tight(b, m)
            b = blurred(c, 0.5 * m) + resized(a - resized(c, sw, sh, Image.BOX), w, h, Image.BICUBIC)
    v = tight(resized(b, width, height, Image.BICUBIC), k).clip(0, 1)
    v[..., :3] = np.minimum(v[..., :3] / np.maximum(v[..., 3:], 1e-3), 1)
    return Image.fromarray((v * 255 + 0.5).astype(np.uint8))
