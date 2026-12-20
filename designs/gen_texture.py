#!/usr/bin/env python3
"""The Texture faces: Scales, Sequins, Weave, Guilloché, Pins and Nap.

Six faces from one source. Each is a texture that fills the screen, and the
time is never drawn on top of it: it is the texture's own elements in
another state (scales turned to the light, sequins flipped over, the weave
run the other way, the cut changed, pins pushed out, the pile brushed
against the grain). A press and hold flutters the texture from under the
finger and lands it in its next colouring.

How the watch draws it. A watch face cannot shade a pixel, so everything is
made here. A pixel of a picture is not a colour but a class: what kind of
thing it is (a category: which side of a sequin, which way a facet faces,
how far out a pin stands) and how much light it has (a level). A colouring
is a palette, one colour a class, and so is every moment of the flutter:
the watch draws one picture and hands it palettes (Contour's way,
designs/gen_contour.py). The pictures, a screen width each:

    the ground          the whole screen with no time on it
    a patch a digit     each digit in each of its places, cut to its box
                        (hours' tens and units, minutes' tens and units,
                        and an hour alone, 1 to 9, for a 12-hour watch)
    standby's patches   the same digits as their brightest points only,
                        under a tenth of the screen lit whatever the time

and the palettes, the same at every width: the pictures' own (canon), and
for each colouring the face at rest and the frames of its flutter (lift).

    tools/venv/bin/python -I designs/gen_texture.py            # every face
    tools/venv/bin/python -I designs/gen_texture.py weave nap  # some
    tools/venv/bin/python -I designs/gen_texture.py --source   # the Monkey C and settings only

designs/preview_texture.py draws what the watch will show from the same
classes and palettes. The Monkey C is designs/texture/mc/, installed into
each app: change it there, never in an app.
"""
import json
import re
import sys
import uuid
from multiprocessing import Pool
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy import ndimage as ndi

ROOT = Path(__file__).resolve().parent.parent
APPS = ROOT / "apps"
MC = ROOT / "designs" / "texture" / "mc"
FONT = ROOT / "designs" / "fonts" / "BebasNeue-Regular.ttf"
WIDTHS = [360, 390, 416, 454, 466]
SS = 3                                   # drawn at three times the screen, then brought down

# The time: hours over minutes, each digit in a cell of its own, as shares of the width
CAP = 0.345                              # a digit's height
STRETCH = 1.42                           # Bebas Neue, widened: a stroke must be a few elements across
GAP_X = 0.066                            # between a row's two cells
GAP_Y = 0.060                            # between the rows
OUT = 0.036                              # a patch's margin on its outer sides (its inner ones are half the gap)
POSITIONS = ["ht", "hu", "mt", "mu", "ha"]
DIGITS = dict(ht=range(0, 3), hu=range(0, 10), mt=range(0, 6), mu=range(0, 10), ha=range(1, 10))

STANDBY_LIT = 0.065                      # of the round screen, the most standby lights (the rule is a tenth)
STANDBY_LEVELS = 7
STANDBY_INK = (206, 218, 232)

_memo = {}


def memo(key, make):
    if key not in _memo:
        _memo[key] = make()
    return _memo[key]


# --- small tools ------------------------------------------------------------

def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def ramp(stops, t):
    t = np.clip(t, 0.0, 1.0)
    xs = [s[0] for s in stops]
    return np.stack([np.interp(t, xs, [s[1][k] / 255.0 for s in stops]) for k in range(3)], -1).astype(np.float32)


def rgb(c):
    return np.array(c, np.float32) / 255.0


def grid(w):
    a = (np.arange(w * SS, dtype=np.float32) + 0.5) / SS
    return np.meshgrid(a, a)


def noise(rng, w, sigma):
    """Smooth noise of unit deviation over the screen; sigma in the watch's pixels at 454."""
    n = w * SS
    a = rng.standard_normal((n, n)).astype(np.float32)
    if np.isscalar(sigma):
        sigma = (sigma, sigma)
    f = SS * w / 454.0
    a = ndi.gaussian_filter(a, (sigma[0] * f, sigma[1] * f), mode="wrap")
    return a / (a.std() + 1e-9)


def blur(a, w, sigma):
    return ndi.gaussian_filter(a, sigma * SS * w / 454.0)


def at(field, x, y):
    n = field.shape[0]
    xi = np.clip((np.asarray(x) * SS).astype(int), 0, n - 1)
    yi = np.clip((np.asarray(y) * SS).astype(int), 0, n - 1)
    return field[yi, xi]


def stamp(w, cx, cy, half):
    """The slice of the drawing round (cx, cy) and its pixels' places, or None."""
    n = w * SS
    x0, x1 = max(0, int((cx - half) * SS)), min(n, int((cx + half) * SS) + 1)
    y0, y1 = max(0, int((cy - half) * SS)), min(n, int((cy + half) * SS) + 1)
    if x1 <= x0 or y1 <= y0:
        return None
    px, py = np.meshgrid((np.arange(x0, x1, dtype=np.float32) + 0.5) / SS, (np.arange(y0, y1, dtype=np.float32) + 0.5) / SS)
    return (slice(y0, y1), slice(x0, x1)), px, py


def down(w, cat, lum):
    """The drawing brought down to the screen: a pixel's category is its middle's, its light the mean."""
    return cat[SS // 2::SS, SS // 2::SS].astype(np.int32), lum.reshape(w, SS, w, SS).mean((1, 3))


# --- the time's layout ------------------------------------------------------

def layout(w):
    """Where the digits go at this width: their cells, their patches' boxes, and the glyphs."""
    def make():
        cap = round(CAP * w)
        f = ImageFont.truetype(str(FONT), 1000)
        b = f.getbbox("0")
        f = ImageFont.truetype(str(FONT), int(1000 * cap * SS / (b[3] - b[1])))
        glyphs = {}
        for d in range(10):
            b = f.getbbox(str(d))
            gw, gh = b[2] - b[0], b[3] - b[1]
            g = Image.new("L", (gw, gh), 0)
            ImageDraw.Draw(g).text((-b[0], -b[1]), str(d), font=f, fill=255)
            glyphs[d] = g.resize((int(gw * STRETCH), gh), Image.LANCZOS)
        cell = -(-max(g.width for g in glyphs.values()) // SS)
        gx, gy, out = round(GAP_X * w), round(GAP_Y * w), round(OUT * w)
        left = (w - (2 * cell + gx)) // 2
        top = (w - (2 * cap + gy)) // 2
        cells = dict(ht=(left, top), hu=(left + cell + gx, top), mt=(left, top + cap + gy), mu=(left + cell + gx, top + cap + gy),
                     ha=((w - cell) // 2, top))
        boxes = {}
        for p, (x, y) in cells.items():
            ml = out if p in ("ht", "mt", "ha") else gx - gx // 2
            mr = out if p in ("hu", "mu", "ha") else gx // 2
            mt = out if p in ("ht", "hu", "ha") else gy - gy // 2
            mb = out if p in ("mt", "mu") else gy // 2
            boxes[p] = (x - ml, y - mt, x + cell + mr, y + cap + mb)
        return dict(cap=cap, cell=cell, cells=cells, boxes=boxes, glyphs=glyphs)
    return memo(("layout", w), make)


def mask(w, digits):
    """The time as coverage, 0 to 1, at the drawing's size: {place: digit}."""
    lay = layout(w)
    m = Image.new("L", (w * SS, w * SS), 0)
    for p, d in digits.items():
        g = lay["glyphs"][d]
        x, y = lay["cells"][p]
        m.paste(g, (x * SS + (lay["cell"] * SS - g.width) // 2, (y + lay["cap"]) * SS - g.height), g)
    return np.asarray(m, dtype=np.float32) / 255.0


def places(hour, minute, twelve=False):
    """The digit in each place at this time, as the watch decides it."""
    if twelve:
        hour = (hour + 11) % 12 + 1
        if hour < 10:
            return dict(ha=hour, mt=minute // 10, mu=minute % 10)
    return dict(ht=hour // 10, hu=hour % 10, mt=minute // 10, mu=minute % 10)


# --- 1. Scales --------------------------------------------------------------

SCALES_T = 5


def scales_ch(w, m):
    k = w / 454.0
    R = 8.7 * k
    dx, dy = 2 * R * 0.90, R * 0.90

    def geometry():
        rng = np.random.default_rng(11)
        n = w * SS
        X, Y = grid(w)
        own = np.zeros((n, n), bool)
        CX = np.zeros((n, n), np.float32)
        CY = np.zeros((n, n), np.float32)
        top = np.ceil((Y - R) / dy)
        for i in range(4):                          # the row above lies over the row below
            r = top + i
            off = (r % 2) * 0.5
            cx = (np.round(X / dx - off) + off) * dx
            cy = r * dy
            hit = ~own & ((X - cx) ** 2 + (Y - cy) ** 2 <= R * R)
            CX[hit], CY[hit] = cx[hit], cy[hit]
            own |= hit
        u, v = (X - CX) / R, (Y - CY) / R
        d = np.hypot(u, v)
        jit = rng.random((64, 64)).astype(np.float32)
        j = jit[(np.round(CY / dy).astype(int)) % 64, (np.round(CX / dx * 2).astype(int)) % 64]
        lie = np.clip(0.5 + 0.30 * noise(rng, w, 55), 0, 1)
        tilt = at(lie, CX, CY) + (j - 0.5) * 0.30
        tuck = smooth(-0.15, 0.75, v)                               # dark where it comes from under its neighbours
        rings = (0.5 + 0.5 * np.cos(d * 2 * np.pi * 3.2)) * smooth(0.25, 0.8, d)
        fan = (0.5 + 0.5 * np.cos(np.arctan2(u, v + 1.4) * 46)) * smooth(0.5, 0.9, d)
        band = np.exp(-((v - (0.25 + 0.5 * tilt)) / 0.20) ** 2)     # the stripe of light across one scale
        rim = smooth(0.74, 0.90, d) * (1 - smooth(0.93, 1.0, d)) * np.clip(0.55 + 0.6 * (0.5 * u + 0.85 * v), 0, 1)
        edge = 1 - 0.72 * smooth(0.94, 1.0, d)
        body = np.exp(-((((X - w / 2) * 0.62 + (Y - w / 2) * 0.78) / k + 30) / 120.0) ** 2)
        lum_g = (0.22 + 0.78 * tuck) * (0.66 + 0.22 * rings + 0.12 * fan)
        lum_g = (lum_g * (0.58 + 0.36 * body) + 0.36 * band * (0.45 + 0.55 * body) + 0.34 * rim) * edge
        lum_f = ((0.42 + 0.58 * tuck) * (0.74 + 0.16 * rings + 0.10 * fan) + 0.34 * band + 0.22 * rim) * edge
        return dict(CX=CX, CY=CY, lum_g=lum_g, lum_f=lum_f, tb=np.clip((tilt * SCALES_T).astype(int), 0, SCALES_T - 1))

    g = memo(("scales", w), geometry)
    turned = at(blur(m, w, 1.2), g["CX"], g["CY"] + 0.55 * R) > 0.5
    return down(w, turned * SCALES_T + g["tb"], np.where(turned, g["lum_f"], g["lum_g"]))


def scales_pal(look, mode, v):
    out = np.zeros((2 * SCALES_T, len(v), 3), np.float32)
    for zone, stops in enumerate((look["ground"], look["figure"])):
        for tb in range(SCALES_T):
            t = (tb + 0.5) / SCALES_T
            lit = v
            if mode > 0:                                    # lifted: the stripe of light runs on, the colour with it
                t = t + 0.17 * mode
                t = 2 - t if t > 1 else t
                lit = v + (0.34 if zone == 0 else 0.12)
            out[zone * SCALES_T + tb] = ramp(stops, np.float32(t))[None, :] * lit[:, None]
    return out


# --- 2. Sequins -------------------------------------------------------------

SEQUINS_B = 6


def sequins_ch(w, m):
    k = w / 454.0
    p = 12.6 * k
    r = p * 0.62
    dy = p * 0.84
    n = w * SS

    def cast():
        rng = np.random.default_rng(5)
        items = []
        for jr in range(-1, int(w / dy) + 3):
            for ic in range(-1, int(w / p) + 2):
                sx, sy = (ic + 0.5 * (jr % 2)) * p, jr * dy
                if np.hypot(sx - w / 2, sy - w / 2) > w / 2 + p:
                    continue
                items.append((sx, sy, rng.random() * 2 * np.pi, rng.random(), int(rng.integers(SEQUINS_B))))
        return items

    soft = blur(m, w, 2.0)
    light = np.array([-0.55, -0.83])
    cat = np.full((n, n), 2 * SEQUINS_B, np.int32)          # the cloth
    lum = np.ones((n, n), np.float32)
    items = [(sx, sy, a, tip, b, bool(at(soft, sx, sy - 0.46 * r) > 0.5)) for sx, sy, a, tip, b in memo(("sequins", w), cast)]
    hang = sorted((i for i in items if not i[5]), key=lambda i: -i[1])      # hanging: the one above lies over the one below
    up = sorted((i for i in items if i[5]), key=lambda i: i[1])             # flipped up: the other way about
    for sx, sy, a, tip, b, flipped in hang + up:
        cy = sy + (-0.46 if flipped else 0.46) * r
        got = stamp(w, sx, cy + 1.0 * k, r + 3.5 * k)
        if got is None:
            continue
        sl, px, py = got
        ex, ey = px - sx, py - cy
        d = np.hypot(ex, ey) / r
        cover = np.clip((1 - d) * r * SS * 0.5, 0, 1)
        shade = np.clip((1.12 - np.hypot(px - sx - 0.6 * k, py - cy - 1.5 * k) / r) * 3.0, 0, 1)
        under = lum[sl] * (1 - 0.55 * shade * (1 - cover))
        across = (ex * np.cos(a) + ey * np.sin(a)) / r
        toward = max(0.0, np.cos(a) * light[0] + np.sin(a) * light[1])
        flash = toward ** 6 * tip * (0.95 if flipped else 0.55)
        cup = smooth(0.45, 0.92, d) * np.clip(-(ex * light[0] + ey * light[1]) / (r * np.maximum(d, 0.05)), -1, 1)
        v = 0.74 + 0.30 * across * tip + 0.22 * cup + flash
        v = v * (1 - 0.85 * smooth(0.20, 0.12, d)) * (1 - 0.35 * smooth(0.90, 1.0, d))      # the stitch hole, the rim
        lum[sl] = under * (1 - cover) + v * cover
        cat[sl] = np.where(cover > 0.5, (SEQUINS_B if flipped else 0) + b, cat[sl])
    return down(w, cat, lum)


def sequins_pal(look, mode, v):
    out = np.zeros((2 * SEQUINS_B + 1, len(v), 3), np.float32)

    def face(zone, b, lit):
        base = ramp(look["figure"] if zone else look["ground"], np.float32((b + 0.5) / SEQUINS_B))
        return base[None, :] * np.minimum(lit, 1.0)[:, None] + np.maximum(lit - 1.0, 0)[:, None]

    for zone in range(2):
        for b in range(SEQUINS_B):
            if mode == 0:
                c = face(zone, b, v)
            else:                                           # going over: each in its own moment
                s = (b + 2 * (mode - 1)) % SEQUINS_B
                if s == 0:
                    c = face(zone, b, v) * 0.3 + 0.7 * np.minimum(v * 1.15, 1.25)[:, None]      # edge on: it catches the light
                elif s == 1:
                    c = face(1 - zone, b, v)                                                    # its other side
                else:
                    c = face(zone, b, v * 1.08)
            out[zone * SEQUINS_B + b] = c
    out[2 * SEQUINS_B] = rgb(look["cloth"])[None, :] * v[:, None]
    return out


# --- 3. Weave ---------------------------------------------------------------

def weave_ch(w, m):
    k = w / 454.0
    p = 3.0 * k

    def geometry():
        rng = np.random.default_rng(3)
        X, Y = grid(w)
        i, j = np.floor(X / p), np.floor(Y / p)
        ii, jj = i.astype(int), j.astype(int)
        g = dict(cx=(i + 0.5) * p, cy=(j + 0.5) * p, ii=ii, jj=jj)
        fold = 0.5 + 0.5 * np.tanh(0.9 * noise(rng, w, 70) + 0.5 * np.sin((X * 0.013 + Y * 0.008) / k + 0.6))   # how the cloth lies
        drape = 0.80 + 0.20 * np.tanh(noise(rng, w, 90) * 1.2)                                                  # its own shadows
        g["warp"] = np.sqrt(np.clip(1 - (2 * (X / p - i) - 1) ** 2, 0, 1)) ** 0.6 * (0.62 + 0.38 * fold) * drape \
            * (1 + 0.10 * rng.standard_normal(4096).astype(np.float32)[ii % 4096])
        g["weft"] = np.sqrt(np.clip(1 - (2 * (Y / p - j) - 1) ** 2, 0, 1)) ** 0.6 * (0.24 + 0.10 * (1 - fold)) * drape \
            * (1 + 0.10 * rng.standard_normal(4096).astype(np.float32)[jj % 4096])
        return g

    g = memo(("weave", w), geometry)
    ii, jj = g["ii"], g["jj"]
    figure = at(m, g["cx"], g["cy"]) > 0.5
    # satin: the figure is all warp floats, the ground all weft; a binding point only dips the float
    bound = np.where(figure, (ii * 2 + jj) % 5 == 0, (ii + jj * 2) % 5 == 0)
    return down(w, figure.astype(np.int32), np.where(figure, g["warp"], g["weft"]) * (1 - 0.42 * bound))


# Weave's light: the time's threads and the ground's are each lifted, the time's the more. The first
# builds were the cloth's light as it fell, and on the owner's wrist "very dim" (2026-12-18): the time a
# dull tone on a ground near black.
WEAVE_LIFT = ((1.9, 0.85), (1.55, 0.72))     # the ground's and the time's: a gain, and a power under one that lifts the low


def weave_pal(look, mode, v):
    out = np.zeros((2, len(v), 3), np.float32)
    for zone, key in enumerate(("weft", "warp")):
        gain, power = WEAVE_LIFT[zone]
        lit = np.minimum(gain * v ** power, 1.12)
        if mode > 0:                                        # the cloth tilted: the other threads catch the light
            lit = lit * 0.36 if zone else np.minimum(lit * (2.2 + 0.25 * mode), 1.15)
        # the sheen: white over the dye only where a thread is lit past most of the way (it was past 0.78,
        # and once Weave was lifted that whitened the crimson to salmon)
        out[zone] = rgb(look[key])[None, :] * lit[:, None] + (np.clip(lit - 0.92, 0, 1) * 1.4)[:, None]
    return out


# --- 4. Guilloché -----------------------------------------------------------

GUILLOCHE_AZ = 16                        # which way a facet faces, 22.5 degrees apart
GUILLOCHE_SLOPES = [0.0, 0.28, 0.68, 1.25]
GUILLOCHE_LIGHT = (-0.52, -0.62, 0.59)


def guilloche_ch(w, m):
    k = w / 454.0

    def geometry():
        X, Y = grid(w)
        x, y = (X - w / 2) / k, (Y - w / 2) / k
        r = np.hypot(x, y)
        th = np.arctan2(y, x)

        def cut(phase):
            f = phase - np.floor(phase)
            return np.where(f < 0.5, f / 0.5, (1 - f) / 0.5)

        wave = 4.2 * np.sin(18 * th) * smooth(14, 110, r)
        ax, ay = (x + y) * 0.7071, (x - y) * 0.7071
        return dict(ground=(cut((r + wave) / 5.6) * 1.45).astype(np.float32),
                    lines=(np.minimum(cut(ax / 4.4), cut(ay / 4.4)) * 1.5).astype(np.float32))       # clous de Paris

    g = memo(("guilloche", w), geometry)
    figure = blur(m, w, 0.5) > 0.5
    h = blur(np.where(figure, g["lines"], g["ground"]), w, 0.42)
    gy, gx = np.gradient(h, 1.0 / (SS * k))                 # heights and lengths both in the watch's pixels at 454
    gx = gx.reshape(w, SS, w, SS).mean((1, 3))
    gy = gy.reshape(w, SS, w, SS).mean((1, 3))
    slope = np.hypot(gx, gy)
    az = np.round(np.arctan2(-gy, -gx) / (2 * np.pi / GUILLOCHE_AZ)).astype(int) % GUILLOCHE_AZ
    sl = np.searchsorted(np.array([0.12, 0.45, 0.95]), slope)
    zone = figure[SS // 2::SS, SS // 2::SS]
    return zone * (GUILLOCHE_AZ * 4) + az * 4 + sl, np.ones((w, w), np.float32)


def guilloche_pal(look, mode, v):
    out = np.zeros((2 * GUILLOCHE_AZ * 4, len(v), 3), np.float32)
    L = np.array(GUILLOCHE_LIGHT)
    L = L / np.linalg.norm(L)
    H = L + np.array([0, 0, 1.0])
    H = H / np.linalg.norm(H)
    for zone in range(2):
        for a in range(GUILLOCHE_AZ):
            for s, t in enumerate(GUILLOCHE_SLOPES):
                ang = a * 2 * np.pi / GUILLOCHE_AZ
                nrm = np.array([np.cos(ang) * t, np.sin(ang) * t, 1.0])
                nrm = nrm / np.linalg.norm(nrm)
                diff = max(0.0, float(nrm @ L))
                spec = max(0.0, float(nrm @ H)) ** 60
                lum = (0.30 + 0.62 * diff + 0.60 * spec) if zone else (0.03 + 0.40 * diff + 0.55 * spec)
                if mode > 0:
                    lum += 0.20 * (0.3 + spec)
                out[zone * GUILLOCHE_AZ * 4 + a * 4 + s] = ramp(look["metal"], np.float32(lum))[None, :]
    return out


# --- 5. Pins ----------------------------------------------------------------

PINS_H = 8


def pins_ch(w, m):
    k = w / 454.0
    p = 9.0 * k
    dy = p * 0.866
    n = w * SS

    def cast():
        rng = np.random.default_rng(8)
        items = []
        for jr in range(-1, int(w / dy) + 3):
            for ic in range(-1, int(w / p) + 2):
                sx, sy = (ic + 0.5 * (jr % 2)) * p, jr * dy
                if np.hypot(sx - w / 2, sy - w / 2) > w / 2 + p:
                    continue
                items.append((sx, sy, 0.035 * rng.standard_normal()))
        return items

    relief = blur(m, w, 2.6)
    cat = np.full((n, n), PINS_H, np.int32)                 # the bed
    lum = np.ones((n, n), np.float32)
    items = sorted((float(np.clip(smooth(0.18, 0.82, float(at(relief, sx, sy))) + own, 0, 1)), sx, sy)
                   for sx, sy, own in memo(("pins", w), cast))
    for h, sx, sy in items:
        r = p * (0.33 + 0.13 * h)
        cx, cy = sx - 1.1 * h * k, sy - 1.5 * h * k         # a raised pin stands nearer the eye
        if h > 0.06:                                        # and throws its shadow on the ones below
            got = stamp(w, cx + 3.2 * h * k, cy + 4.4 * h * k, r + 4 * k)
            if got is not None:
                sl, px, py = got
                d = np.hypot(px - cx - 3.2 * h * k, py - cy - 4.4 * h * k) / (r * 1.15)
                lum[sl] *= 1 - 0.80 * h * smooth(1.30, 0.50, d)
        got = stamp(w, cx, cy, r + 1.5 * k)
        if got is None:
            continue
        sl, px, py = got
        ex, ey = (px - cx) / r, (py - cy) / r
        d = np.hypot(ex, ey)
        cover = np.clip((1 - d) * r * SS, 0, 1)
        dome = np.sqrt(np.clip(1 - d * d, 0, 1))
        v = np.clip(0.50 + 0.55 * dome * (0.6 - 0.5 * ex - 0.6 * ey), 0, 1.15) \
            + np.exp(-((ex + 0.32) ** 2 + (ey + 0.38) ** 2) / 0.07) * (0.26 + 0.58 * h)
        lum[sl] = lum[sl] * (1 - cover) + v * cover
        cat[sl] = np.where(cover > 0.5, min(int(h * PINS_H), PINS_H - 1), cat[sl])
    return down(w, cat, lum)


def pins_pal(look, mode, v):
    out = np.zeros((PINS_H + 1, len(v), 3), np.float32)
    for hb in range(PINS_H):
        h = (hb + 0.5) / PINS_H
        if mode > 0:                                        # levelled: every pin near the middle, so the time is gone
            h = 0.5 + (h - 0.5) * 0.12 + 0.07 * (mode - 2)
        out[hb] = ramp(look["pin"], np.float32(h))[None, :] * np.minimum(v, 1.15)[:, None] + np.maximum(v - 1.15, 0)[:, None]
    out[PINS_H] = rgb(look["bed"])[None, :] * v[:, None]
    return out


# --- 6. Nap -----------------------------------------------------------------

NAP_TUFTS = 6
NAP_TONES = (0.17, 0.52)                 # the pile lying with the grain, and brushed against it


def nap_ch(w, m):
    k = w / 454.0
    n = w * SS

    def geometry():
        rng = np.random.default_rng(21)
        X, Y = grid(w)
        f = SS * k
        g = dict(wob_x=noise(rng, w, 11) * 0.9 * f, wob_y=noise(rng, w, 11) * 0.9 * f)
        with_grain = noise(rng, w, (6.0, 0.55))                                 # the pile lying down the cloth
        against = ndi.rotate(noise(rng, w, (5.0, 0.60)), -24, reshape=False, mode="wrap", order=1)   # and brushed back up it
        grain = noise(rng, w, 0.45)
        lie = noise(rng, w, 42)                                                 # where a hand has been before
        sheen = np.exp(-((((X - w / 2) * 0.5 - (Y - w / 2) * 0.86) / k - 20) / 150.0) ** 2)
        g["tone_g"] = NAP_TONES[0] * (1 + 0.22 * with_grain + 0.16 * grain) * (1 + 0.22 * lie) * (0.78 + 0.45 * sheen)
        g["tone_f"] = NAP_TONES[1] * (1 + 0.15 * against + 0.12 * grain) * (1 + 0.10 * lie) * (0.88 + 0.22 * sheen)
        tuft = noise(rng, w, 4.5)                                               # which way each tuft is thrown in a ruffle
        rank = np.argsort(np.argsort(tuft, axis=None)).reshape(tuft.shape)
        g["tuft"] = (rank * NAP_TUFTS // rank.size).astype(np.int32)
        return g

    g = memo(("nap", w), geometry)
    yy, xx = np.mgrid[0:n, 0:n].astype(np.float32)
    mm = ndi.map_coordinates(blur(m, w, 2.0), [yy + g["wob_y"], xx + g["wob_x"]], order=1, mode="nearest")   # a finger is not a ruler
    mm = smooth(0.22, 0.78, mm)
    tone = g["tone_g"] * (1 - mm) + g["tone_f"] * mm
    gy, gx = np.gradient(blur(mm, w, 1.3), 1.0 / (SS * k))
    tone = tone + 0.5 * (gx * 0.5 + gy * 0.86)              # the parting: a lit lip and its shadow
    return down(w, (mm > 0.5) * NAP_TUFTS + g["tuft"], tone)


def nap_pal(look, mode, v):
    out = np.zeros((2 * NAP_TUFTS, len(v), 3), np.float32)
    for zone in range(2):
        for b in range(NAP_TUFTS):
            tone = v
            if mode > 0:                                    # ruffled: each tuft thrown light or dark, turn about
                thrown = 0.20 + 0.42 * (0.5 + 0.5 * np.cos(2 * np.pi * (b / NAP_TUFTS + (mode - 1) / 3.0)))
                tone = thrown * np.clip(v / NAP_TONES[zone], 0.5, 1.6) ** 0.8
                if zone:
                    tone = 0.85 * tone + 0.15 * v           # the numeral ruffled out with it, all but
            out[zone * NAP_TUFTS + b] = ramp(look["pile"], tone)
    return out


# --- the six ----------------------------------------------------------------
# cats: a face's categories; levels and most: how finely, and how far, its light is kept; lifts: the flutter's
# palettes a colouring; flutter: (how fast the front runs, in screen widths a second; a ring's width, of the
# screen; the rings behind the front; how long it lasts, ms); spin: (groups, bearings, slopes) where the
# flutter also turns the light round the dial

FACES = dict(
    scales=dict(opens="Koi", groups=(5, 24), grouped="Scales: by how a scale is tilted.", name="Scales", design=84, ch=scales_ch, pal=scales_pal, cats=2 * SCALES_T, levels=24, most=1.6, lifts=3,
                says="Overlapping fish scales fill the screen, and the time is the scales turned to the light.",
                looks=[
                    ("Mackerel", dict(ground=[(0, (6, 26, 50)), (0.35, (8, 68, 86)), (0.65, (18, 108, 100)), (1, (24, 62, 112))],
                                      figure=[(0, (196, 216, 226)), (0.4, (168, 238, 226)), (0.75, (238, 240, 214)), (1, (250, 222, 206))])),
                    ("Koi", dict(ground=[(0, (70, 14, 6)), (0.4, (178, 44, 12)), (0.75, (224, 96, 18)), (1, (150, 30, 10))],
                                 figure=[(0, (252, 244, 232)), (0.5, (255, 232, 190)), (1, (250, 250, 246))])),
                    ("Arowana", dict(ground=[(0, (40, 24, 6)), (0.4, (112, 72, 14)), (0.75, (170, 122, 30)), (1, (92, 54, 10))],
                                     figure=[(0, (250, 220, 140)), (0.5, (255, 240, 190)), (1, (242, 202, 120))])),
                    ("Betta", dict(ground=[(0, (20, 8, 62)), (0.4, (62, 20, 132)), (0.7, (20, 72, 172)), (1, (92, 20, 112))],
                                   figure=[(0, (240, 200, 250)), (0.5, (190, 230, 255)), (1, (255, 210, 235))])),
                ]),
    sequins=dict(standby_edge=True, looks_lift=0.6, opens="Black and pearl", groups=(6, 18), grouped="Sequins: by a sequin's lot; the cloth is no group's.", name="Sequins", design=85, ch=sequins_ch, pal=sequins_pal, cats=2 * SEQUINS_B + 1, levels=18, most=2.0, lifts=3,
                 says="Two-sided sequins fill the screen, and the time is the sequins flipped to their other face.",
                 looks=[
                     ("Midnight and gold", dict(cloth=(4, 5, 12), ground=[(0, (10, 16, 44)), (0.5, (16, 26, 66)), (1, (26, 34, 88))],
                                                figure=[(0, (190, 142, 62)), (0.5, (232, 190, 96)), (1, (250, 224, 150))])),
                     ("Rose and silver", dict(cloth=(10, 3, 8), ground=[(0, (120, 14, 62)), (0.5, (160, 24, 84)), (1, (196, 44, 110))],
                                              figure=[(0, (176, 184, 198)), (0.5, (214, 220, 230)), (1, (240, 242, 248))])),
                     ("Emerald and champagne", dict(cloth=(2, 8, 5), ground=[(0, (6, 60, 40)), (0.5, (10, 92, 60)), (1, (20, 122, 82))],
                                                    figure=[(0, (200, 170, 120)), (0.5, (236, 210, 160)), (1, (250, 236, 200))])),
                     ("Black and pearl", dict(cloth=(3, 3, 4), ground=[(0, (18, 18, 22)), (0.5, (30, 30, 36)), (1, (46, 46, 54))],
                                              figure=[(0, (255, 176, 204)), (0.33, (172, 220, 255)), (0.66, (182, 255, 204)), (1, (255, 240, 172))])),
                 ]),
    weave=dict(groups=(8, 8), grouped="Weave: by a thread's sheen.", name="Weave", design=86, ch=weave_ch, pal=weave_pal, cats=2, levels=64, most=1.4, lifts=3,
               says="Damask in one dye fills the screen, and the time is where the weave runs the other way.",
               looks=[
                   ("Crimson", dict(warp=(232, 44, 62), weft=(168, 22, 44))),
                   ("Jade", dict(warp=(40, 190, 140), weft=(30, 160, 120))),
                   ("Indigo", dict(warp=(84, 122, 236), weft=(40, 62, 168))),
                   ("Gold", dict(warp=(236, 190, 80), weft=(170, 118, 34))),
               ]),
    guilloche=dict(groups=(8, 8), grouped="Guilloché: by which way a facet faces, two bearings a group.", name="Guilloché", design=87, ch=guilloche_ch, pal=guilloche_pal, cats=2 * GUILLOCHE_AZ * 4, levels=1, most=1.0, lifts=1,
                   says="An engine-turned dial fills the screen, and the time is where the cut changes.",
                   looks=[
                       ("Silver", dict(metal=[(0, (10, 12, 16)), (0.35, (70, 76, 88)), (0.7, (176, 182, 194)), (1, (250, 251, 253))])),
                       ("Blue enamel", dict(metal=[(0, (1, 4, 22)), (0.35, (6, 34, 108)), (0.7, (40, 120, 220)), (1, (214, 236, 255))])),
                       ("Salmon", dict(metal=[(0, (20, 8, 6)), (0.35, (122, 60, 48)), (0.7, (228, 152, 130)), (1, (255, 238, 228))])),
                       ("Anthracite", dict(metal=[(0, (2, 2, 3)), (0.35, (34, 36, 40)), (0.7, (112, 116, 124)), (1, (238, 240, 244))])),
                   ]),
    pins=dict(looks_lift=0.42, groups=(4, 26), grouped="Pins: by how far out a pin stands, the upper half the time's; the bed is no group's.", name="Pins", design=88, ch=pins_ch, pal=pins_pal, cats=PINS_H + 1, levels=26, most=2.0, lifts=3,
              says="A pinscreen fills the screen, and the time is the pins pushed out, shown by their height alone.",
              looks=[
                  ("Steel", dict(bed=(3, 3, 5), pin=[(0, (44, 48, 58)), (0.5, (120, 128, 142)), (1, (226, 232, 242))])),
                  ("Anodised", dict(bed=(4, 2, 8), pin=[(0, (58, 22, 96)), (0.45, (40, 70, 190)), (0.8, (40, 190, 220)), (1, (170, 250, 236))])),
                  ("Brass", dict(bed=(5, 3, 1), pin=[(0, (54, 38, 10)), (0.5, (152, 112, 40)), (1, (250, 222, 142))])),
                  ("Ember", dict(bed=(5, 2, 1), pin=[(0, (52, 16, 8)), (0.5, (172, 70, 30)), (1, (255, 192, 132))])),
              ]),
    nap=dict(groups=(6, 20), grouped="Nap: by a tuft's lot.", settle=3, name="Nap", design=89, ch=nap_ch, pal=nap_pal, cats=2 * NAP_TUFTS, levels=20, most=1.25, lifts=3,
             says="Velvet fills the screen, and the time is the pile brushed against the grain.",
             looks=[
                 ("Teal", dict(pile=[(0, (0, 6, 8)), (0.2, (0, 46, 52)), (0.5, (16, 118, 118)), (0.8, (116, 204, 194)), (1, (220, 248, 240))])),
                 ("Wine", dict(pile=[(0, (8, 0, 2)), (0.2, (60, 4, 18)), (0.5, (144, 22, 44)), (0.8, (218, 116, 126)), (1, (252, 226, 226))])),
                 ("Midnight", dict(pile=[(0, (1, 2, 10)), (0.2, (8, 16, 72)), (0.5, (42, 62, 162)), (0.8, (152, 172, 236)), (1, (228, 234, 255))])),
                 ("Moss", dict(pile=[(0, (3, 6, 0)), (0.2, (30, 46, 8)), (0.5, (92, 118, 30)), (0.8, (190, 206, 120)), (1, (240, 246, 214))])),
             ]),
)


# --- classes and palettes ---------------------------------------------------

def classes(key, w, digits):
    """The screen at this time as classes: 0 is black, then a face's categories, each at its levels of light."""
    face = FACES[key]
    cat, lum = face["ch"](w, mask(w, digits))
    X, Y = np.meshgrid(np.arange(w) + 0.5, np.arange(w) + 0.5)
    inside = np.clip(w / 2 - np.hypot(X - w / 2, Y - w / 2), 0, 1)
    lev = np.clip((lum * inside / face["most"] * face["levels"]).astype(int), 0, face["levels"] - 1)
    return np.where(inside > 0, 1 + cat * face["levels"] + lev, 0).astype(np.uint8)


# The looks that are not colourings (Lib.Look), after the colourings in a face's palettes: high visibility
# in Lib.Look's three fluorescent colours, and low light, the time in its warm cream. (name, the ground's
# colour, the time's, the ground's range of light, the time's, how far the time's brightest goes to white)
# High visibility is the time in the fluorescent colour itself, a white sheen on its brightest, over the
# texture in charcoal with a breath of the colour. First the colour was the ground, kept dark under a
# white time: kept dark, a fluorescent colour is not one (orange read as rust, blue as slate, green as
# forest); the owner, of Sequins and Pins on the wrist (2026-12-18, 2026-12-19): "The pins' high-vis
# colors don't really work too well", "hi viz colors are still wrong".
def _breath(c, share=0.22):
    """A ground's colour: white with `share` of the look's colour in it, so the charcoal leans its way."""
    return tuple(int(255 * (1 - share) + v * share + 0.5) for v in c)


BLAZE, ARC, VOLT = (0xFF, 0x6A, 0x13), (0x2E, 0xA8, 0xFF), (0x5C, 0xFF, 0x2E)     # Lib.Look's
SPECIAL = [("Hi-vis orange", _breath(BLAZE), BLAZE, (0.06, 0.32), (0.72, 1.0), 0.45),
           ("Hi-vis blue", _breath(ARC), ARC, (0.06, 0.32), (0.72, 1.0), 0.45),
           ("Hi-vis green", _breath(VOLT), VOLT, (0.06, 0.32), (0.72, 1.0), 0.45),
           ("Low light", (0xFF, 0x9A, 0x3C), (0xF0, 0xD2, 0xA8), (0.02, 0.15), (0.36, 0.78), 0.0)]


def palettes(key):
    """How many palettes a face has: its colourings, then the looks."""
    return len(FACES[key]["looks"]) + len(SPECIAL)


def special(key, which, mode):
    """A look's palette: the first colouring's light, class for class, in the look's two colours. The
    range of light is the first colouring's at rest, so a flutter's palettes lift here as they do there."""
    face = FACES[key]
    _, ground, ink, dark, bright, sheen = SPECIAL[which]
    weights = np.array([0.299, 0.587, 0.114]) / 255.0
    rest = np.array(core_palette(key, 0, 0)[1:], float) @ weights
    now = np.array(core_palette(key, 0, mode)[1:], float) @ weights
    figure = figure_of(key, face["levels"])(np.repeat(np.arange(face["cats"]), face["levels"]))
    out = [(0, 0, 0)]
    for i, v in enumerate(now):
        zone = rest[figure] if figure[i] else rest[~figure]
        lo, hi = np.percentile(zone, 3), np.percentile(zone, 97)
        t = float(np.clip((v - lo) / (hi - lo + 1e-9), 0, 1.25))
        if not figure[i]:
            # a ground that is mostly dark (a bed with pins barely out of it, cloth between sequins) came
            # out a murk of the look's colour: its low tones are lifted so the texture shows in it
            t = t ** face.get("looks_lift", 1.0)
        a, b = bright if figure[i] else dark
        k = min(a + (b - a) * t, 1.0)
        # the time's brightest catch the light white, as a fluorescent thing does; its body keeps the colour
        s = sheen * float(np.clip((t - 0.7) / 0.55, 0, 1)) if figure[i] else 0.0
        out.append(tuple(int(min(c * k * (1 - s) + 255 * s, 255) + 0.5) for c in (ink if figure[i] else ground)))
    return out


def palette(key, look, mode=0):
    """A colouring as the classes' colours: at rest (mode 0) or in the flutter's palettes (1 and up).
    The looks follow the colourings. A face with classes of its own after the texture's (its "extra")
    gives their colours from the texture's."""
    own = core_palette(key, look, mode)
    more = FACES[key].get("extra")
    return own + more(key, look, mode, own) if more else own


def classes_of(key):
    """How many classes a face's palettes have: black, the texture's, and any of the face's own after them."""
    face = FACES[key]
    return 1 + face["cats"] * face["levels"] + face.get("extras", 0)


def core_palette(key, look, mode=0):
    """The texture's own classes' colours (palette)."""
    face = FACES[key]
    if look >= len(face["looks"]):
        return special(key, look - len(face["looks"]), mode)
    v = (np.arange(face["levels"], dtype=np.float32) + 0.5) / face["levels"] * face["most"]
    if face["levels"] == 1:
        v = np.ones(1, np.float32)
    cols = np.clip(face["pal"](face["looks"][look][1], mode, v), 0, 1).reshape(-1, 3)
    lift = LIFTS.get((free_of(key), face["looks"][look][0]), 1.0)
    pale = 0.0
    if isinstance(lift, tuple):
        lift, pale = lift
    if lift != 1.0:
        # the time's classes lifted in value alone, hue and saturation kept: a colour's brightest channel v
        # becomes 1 - (1 - v) ** lift and the others go with it. (Lifted channel by channel, as first, the
        # colours went toward white: Nap's wine read rose and Weave's crimson salmon; a review, 2026-12-18.)
        figure = figure_of(free_of(key), face["levels"])(np.repeat(np.arange(face["cats"]), face["levels"]))
        c = cols[figure]
        v = c.max(1, keepdims=True)
        kept = np.clip(c * np.where(v > 0, (1 - (1 - v) ** lift) / np.maximum(v, 1e-9), 0), 0, 1)
        # a colour that is dark to the eye at full value (a saturated blue) may also pale a little: `pale`
        # of the way to the same lift channel by channel
        cols[figure] = kept * (1 - pale) + (1 - (1 - c) ** lift) * pale
    return [(0, 0, 0)] + [tuple(int(c * 255 + 0.5) for c in row) for row in cols]


# The colourings whose time was too dim as first drawn, and how far its classes are lifted (palette). The
# owner, of Weave on his wrist (2026-12-18): "It's also very dim". A lift is a number, or (a lift, how far
# toward white it may pale). Measured then as the eye weighs light
# (0 to 1): Weave's crimson time 0.07, Nap's wine and midnight 0.07, where Scales' are 0.45. Each is lifted
# in value with its hue kept, as far as its colour allows (a saturated red or blue is dark to the eye at
# full value); designs/gen_texturepro.py's legible() holds the Pros' readings to what follows.
LIFTS = {
    ("weave", "Crimson"): 2.0,            # its value lifted, its hue kept
    ("weave", "Indigo"): 1.8,
    ("guilloche", "Blue enamel"): 1.4,
    ("guilloche", "Anthracite"): 1.4,
    ("nap", "Teal"): 1.6,
    ("nap", "Wine"): 3.0,                 # 0.07 as first drawn: a deep red can be no brighter than red
    ("nap", "Midnight"): (3.2, 0.35),     # (the lift, how far it may pale): a saturated blue is dark to the eye
    ("nap", "Moss"): 1.4,
}


def canon(key):
    """The pictures' own colours: the first colouring's, each class's moved to a colour of its own on a
    16-bit screen, so the pictures land class for class in a buffer of these colours (and still read as the
    first colouring where a watch can only draw them as they are)."""
    def wide(code):
        r, g, b = code
        return ((r << 3) | (r >> 2), (g << 2) | (g >> 4), (b << 3) | (b >> 2))
    taken, out = set(), []
    for c in palette(key, 0):
        r0, g0, b0 = c[0] >> 3, c[1] >> 2, c[2] >> 3
        reach, near = 0, []
        while not near:
            reach += 1
            near = [(r, g, b) for r in range(max(r0 - reach, 0), min(r0 + reach + 1, 32))
                    for g in range(max(g0 - 2 * reach, 0), min(g0 + 2 * reach + 1, 64))
                    for b in range(max(b0 - reach, 0), min(b0 + reach + 1, 32)) if (r, g, b) not in taken]
        code = min(near, key=lambda q: sum((x - y) ** 2 for x, y in zip(wide(q), c)))
        taken.add(code)
        out.append(wide(code))
    assert len(set(out)) == len(out) and out[0] == (0, 0, 0)
    return out


def standby_palette():
    return [(0, 0, 0)] + [tuple(int(c * (0.24 + 0.50 * i / (STANDBY_LEVELS - 1)) + 0.5) for c in STANDBY_INK) for i in range(STANDBY_LEVELS)]


def shown(key, idx, look=0, mode=0):
    """A picture of classes in a colouring, as an image."""
    return Image.fromarray(np.array(palette(key, look, mode), np.uint8)[idx], "RGB")


# --- a width's pictures -----------------------------------------------------

def frames(key, w):
    """What is drawn to cut a width's pictures from: the ground, each digit in all four places at once,
    and each hour alone."""
    out = [("g", {})]
    for d in range(10):
        out.append((f"d{d}", {p: d for p in ("ht", "hu", "mt", "mu") if d in DIGITS[p]}))
    for d in DIGITS["ha"]:
        out.append((f"a{d}", {"ha": d}))
    return out


def draw_frame(job):
    key, w, digits = job
    return classes(key, w, digits)


def figure_of(key, levels):
    """Which categories are the time's, for standby: a class's category is the time's when it is one."""
    face = FACES[key]
    if key in ("scales", "sequins", "nap", "guilloche"):
        half = (face["cats"] - (1 if key == "sequins" else 0)) // 2
        return lambda cat: (cat >= half) & (cat < 2 * half)
    if key == "weave":
        return lambda cat: cat == 1
    return lambda cat: (cat >= PINS_H // 2) & (cat < PINS_H)   # pins: the upper half of the way out


def pictures(key, w, pool=None):
    """A width's pictures as classes: the ground, {place: {digit: patch}} awake and in standby, and how much
    of the screen standby lights at worst."""
    face = FACES[key]
    lay = layout(w)
    jobs = [(key, w, digits) for _, digits in frames(key, w)]
    made = dict(zip([n for n, _ in frames(key, w)], pool.map(draw_frame, jobs) if pool else map(draw_frame, jobs)))
    ground = made["g"]
    awake = {p: {} for p in POSITIONS}
    for p in POSITIONS:
        x0, y0, x1, y1 = lay["boxes"][p]
        for d in DIGITS[p]:
            awake[p][d] = made[f"a{d}" if p == "ha" else f"d{d}"][y0:y1, x0:x1]
    # standby: of a digit's own pixels, the brightest, few enough that the fullest time lights its share and no more
    lum_of = np.array([0.0] + [0.2126 * r + 0.7152 * g + 0.0722 * b for r, g, b in palette(key, 0)[1:]])
    is_figure = figure_of(key, face["levels"])
    own = {p: {d: np.where(a > 0, is_figure((a.astype(int) - 1) // face["levels"]), False) for d, a in awake[p].items()} for p in POSITIONS}
    most = max(sum(max(int(own[p][d].sum()) for d in DIGITS[p]) for p in ("ht", "hu", "mt", "mu")),
               sum(max(int(own[p][d].sum()) for d in DIGITS[p]) for p in ("ha", "mt", "mu")))
    keep = min(1.0, STANDBY_LIT * np.pi * (w / 2) ** 2 / most)
    standby = {p: {} for p in POSITIONS}
    for p in POSITIONS:
        x0, y0, x1, y1 = lay["boxes"][p]
        for d, a in awake[p].items():
            mine = own[p][d]
            near = ndi.gaussian_filter(lum_of[a] * mine, 5.0 * w / 454.0) / (ndi.gaussian_filter(mine.astype(float), 5.0 * w / 454.0) + 1e-6)
            light = lum_of[a] / (near + 0.02) + 1e-4 * np.random.default_rng(d).random(a.shape)    # for its neighbourhood; ties broken, the same each run
            if not mine.any():
                standby[p][d] = np.zeros(a.shape, np.uint8)
                continue
            # a face whose brightest points fall in clumps (Sequins: a sequin is lit or not) keeps the numeral's
            # outline too, a pixel wide and dim, out of the same share of the screen (a review, 2026-12-18:
            # its standby lost whole strokes of a 2 and a 3)
            edge = np.zeros(a.shape, bool)
            if face.get("standby_edge"):
                glyph = mask(w, {p: d}).reshape(w, SS, w, SS).mean((1, 3))[y0:y1, x0:x1] > 0.5
                edge = glyph & ~ndi.binary_erosion(glyph)
            cand = mine & ~edge
            share = max(0.05, (keep * mine.sum() - edge.sum()) / max(cand.sum(), 1))
            cut = np.quantile(light[cand], 1 - min(share, 1.0))
            lit = cand & (light >= cut)
            top = light[lit].max() if lit.any() else 1.0
            lev = np.clip(((light - cut) / max(top - cut, 1e-6) * STANDBY_LEVELS).astype(int), 0, STANDBY_LEVELS - 1)
            standby[p][d] = np.where(lit, 1 + lev, np.where(edge, 2, 0)).astype(np.uint8)
    worst = max(sum(max(int((s > 0).sum()) for s in standby[p].values()) for p in ("ht", "hu", "mt", "mu")),
                sum(max(int((s > 0).sum()) for s in standby[p].values()) for p in ("ha", "mt", "mu"))) / (np.pi * (w / 2) ** 2)
    assert worst < 0.08, f"{key} at {w}: standby lights {worst:.1%}"
    return ground, awake, standby, worst


def compose(w, ground, patches, digits):
    """The screen as the watch puts it together: the ground, and each digit's patch at its box."""
    out = ground.copy()
    lay = layout(w)
    for p, d in digits.items():
        x0, y0, x1, y1 = lay["boxes"][p]
        out[y0:y1, x0:x1] = patches[p][d]
    return out


def check(key, w, ground, awake):
    """The patches make the picture: a time put together from them is the time drawn whole, but for a level
    of light here and there where one digit's blur reaches another's box."""
    face = FACES[key]
    for hour, minute, twelve in ((12, 38, False), (20, 59, False), (9, 7, True)):
        digits = places(hour, minute, twelve)
        whole = classes(key, w, digits).astype(int)
        made = compose(w, ground, awake, digits).astype(int)
        differ = whole != made
        if not differ.any():
            continue
        cat_w, cat_m = (whole[differ] - 1) // face["levels"], (made[differ] - 1) // face["levels"]
        step = np.abs(whole[differ] - made[differ])
        same_kind = (cat_w == cat_m) if key != "guilloche" else np.ones(step.shape, bool)
        assert differ.mean() < 0.004, f"{key} at {w}, {hour}:{minute:02d}: {differ.mean():.2%} of the screen differs from its patches"
        assert key == "guilloche" or (same_kind.mean() > 0.9 and np.median(step) <= 1), f"{key} at {w}, {hour}:{minute:02d}: the patches do not join"


# --- the flutter, as the watch draws it --------------------------------------

PRESS = (0.70, 0.73)                     # where the previews' finger is (a hold anywhere does the same)


FLUTTER = 900                            # ms a flutter takes (TextureView.FLUTTER; 270 more each time over one that settle says)
SPREAD, EACH = 65, 35                    # the groups start over this much of it, in hundredths, and each takes this much
TURN = 720                               # ms a changed digit takes (TextureView.TURN)


def flutter_lasts(key):
    return FLUTTER + (FACES[key].get("settle", 1) - 1) * 270


def flutter_palette(key, old, new, t):
    """The palette `t` ms into a flutter from the colouring `old` to `new`, as the watch has it: each group
    as far over as it is by now, by way of the new colouring's first flutter palette, in the watch's own
    whole numbers (TextureView.drawFlutter and blend)."""
    g, n = groups(key)
    total = flutter_lasts(key)
    frm, rest, lit = palette(key, old), palette(key, new), palette(key, new, 1)
    if t >= total:
        return rest
    work = list(frm)
    each = total * EACH // 100
    half = each // 2

    def packed(c):
        return (c[0] << 16) | (c[1] << 8) | c[2]

    def blend(a, b, at, count, k):
        u = 128 - k
        for i in range(at, at + count):
            x, y = packed(a[i]), packed(b[i])
            v = ((((x & 0xFF00FF) * u + (y & 0xFF00FF) * k) >> 7) & 0xFF00FF) | ((((x & 0x00FF00) * u + (y & 0x00FF00) * k) >> 7) & 0x00FF00)
            work[i] = ((v >> 16) & 255, (v >> 8) & 255, v & 255)
    for grp in range(g + 1):
        start = total * SPREAD // 100 * grp // (g - 1) if grp < g else (total - each) // 2
        at = t - start
        if at <= 0:
            continue
        a, b, k = frm, lit, 128
        if at >= each:
            a = b = rest
        else:
            x = (at if at < half else at - half) * 128 // half
            k = x * x * (384 - 2 * x) // 16384
            if at >= half:
                a, b = lit, rest
        if grp < g:
            blend(a, b, 1 + grp * n, n, k)
            blend(a, b, 1 + g * n + grp * n, n, k)
        else:
            blend(a, b, 1 + 2 * g * n, len(work) - 1 - 2 * g * n, k)
    return work


def flutter(key, idx, w, old, new, t, press=PRESS):
    """The screen `t` ms into a flutter, as the watch draws it: the bitmap in the palette at work."""
    return Image.fromarray(np.array(flutter_palette(key, old, new, t), np.uint8)[idx], "RGB")


def turn_palette(key, look, t):
    """The palette a changed digit's box is drawn in `t` ms into its change, and whether the new patch is
    in the bitmap yet: the time's groups turned away one after another (lit on the way, then as the
    ground has them), and back the other way round."""
    g, n = groups(key)
    turn, rest, lit = list(palette(key, look)), palette(key, look), palette(key, look, 1)
    figure, ground = 1 + g * n, 1
    steps = 2 * (g + 1)
    swapped = False
    for k in range(min(t * steps // TURN + 1, steps)):
        if k <= g:
            if k < g:
                turn[figure + k * n:figure + (k + 1) * n] = lit[figure + k * n:figure + (k + 1) * n]
            if k > 0:
                turn[figure + (k - 1) * n:figure + k * n] = rest[ground + (k - 1) * n:ground + k * n]
            swapped = swapped or k == g
        else:
            j = k - g - 1
            grp = g - 1 - j
            if j < g:
                turn[figure + grp * n:figure + (grp + 1) * n] = lit[figure + grp * n:figure + (grp + 1) * n]
            if j > 0:
                turn[figure + (grp + 1) * n:figure + (grp + 2) * n] = rest[figure + (grp + 1) * n:figure + (grp + 2) * n]
    return turn, swapped


# --- the apps ---------------------------------------------------------------

NOTE = "Generated by designs/gen_texture.py; regenerate, don't edit."
INSTALLED = "// Installed by designs/gen_texture.py from designs/texture/mc/%s; change it there, never in an app.\n"
TEMPLATES = ["TextureApp.mc", "TextureDelegate.mc", "TextureView.mc", "Looks.mc", "Rings.mc", "Sample.mc"]
# Lib.Look's looks: (string, the phone list's name, Lib.Look's number), in the order a hold steps through them
LOOK_NAMES = [("Yours", "Your colouring below", 0), ("Bright", "High visibility, orange", 1), ("BrightBlue", "High visibility, blue", 4),
              ("BrightGreen", "High visibility, green", 5), ("Low", "Low light", 2), ("Daily", "A new colouring each day", 3)]
ANNOTATIONS = "aod;look;watchmenu;timing;motion"
SHOTS = [("sample", "restshot", "12:38 at rest, as set"),
         ("sample-standby", "standbyshot", "12:38 in standby"),
         ("sample-flutter", "fluttershot", "12:38, part way through a flutter from the colouring it opens in to the next"),
         ("sample-alone", "aloneshot", "9:07 on a 12-hour watch, the hour alone, in the third colouring"),
         ("sample-turn", "turnshot", "12:40 in the colouring it opens in, its minutes' digits part way through turning from 12:39's")]
PLACE_AT = {p: i for i, p in enumerate(POSITIONS)}


def code(n):
    return "".join(ch for ch in n.title() if ch.isalnum())


def free_of(key):
    return FACES[key].get("free", key)


def default_of(key):
    """The colouring a face opens in: its first, unless the face says another (the owner, 2026-12-18: "I
    want black and pearl to be the default for sequins and I want koi to be the default for scales")."""
    face = FACES[key]
    names = [n for n, _ in face["looks"]]
    return names.index(face["opens"]) if face.get("opens") else 0


def groups(key):
    """A face's classes in groups (how many, and how many classes each): the first half of its groups'
    classes are the ground's and the second the time's, a group's in the same order in both, so a group
    of the time's can be shown as the ground has it. Checked against which categories are the time's."""
    face = FACES[key]
    g, n = face["groups"]
    cats = np.repeat(np.arange(face["cats"]), face["levels"])
    figure = figure_of(free_of(key), face["levels"])(cats)
    assert 2 * g * n <= len(cats) and not figure[:g * n].any() and figure[g * n:2 * g * n].all(), key
    return g, n


def fill(text, key):
    face = FACES[key]
    out = (text.replace("@NAME@", face["name"]).replace("@DESIGN@", str(face["design"])).replace("@SAYS@", face["says"])
           .replace("@FLUTTER_AT@", str(int(0.55 * flutter_lasts(free_of(key)))))       # past halfway: a frame mid-change read as a glitch
           .replace("@VIEW@", face.get("view", "TextureView")).replace("@READS@", face.get("reads", ": no readings.")))
    assert not re.search(r"@[A-Z_]+@", out), "a place left unfilled"
    return out


def face_mc(key):
    face = FACES[key]
    size = classes_of(key)
    boxes = []
    for w in WIDTHS:
        lay = layout(w)
        boxes.append("            [" + ", ".join(f"{lay['boxes'][p][0]}, {lay['boxes'][p][1]}" for p in POSITIONS) + "] as Array<Number>")
    cases = []
    for standby in (False, True):
        for p in POSITIONS:
            for d in DIGITS[p]:
                cases.append(f"            case {(100 if standby else 0) + PLACE_AT[p] * 10 + d}: return Rez.Drawables.{'S' if standby else 'A'}{p.upper()}{d};")
    looks = range(palettes(key))
    return f"""// {NOTE}
import Toybox.Lang;
import Toybox.WatchUi;

// {face['name']}'s own numbers and pictures (TextureView draws them): the
// colourings, the palettes' size (black, then {face['cats']} categories at {face['levels']} level{'s' if face['levels'] > 1 else ''} of
// light each), the flutter, and where each place's patch goes at each width.
module Face {{

    const LOOKS = {len(face['looks'])};                // the colourings
    const OPENS = {default_of(key)};                // and the one the face opens in
    const PALETTES = {palettes(key)};             // and after them the looks: high visibility in orange, blue and green, low light (Looks)
    const CLASSES = {size};
    const LIFTS = {face['lifts']};               // a colouring's flutter palettes

    // The classes in groups, for whatever moves (TextureView): GROUPS groups of GROUP classes each, once
    // as the ground has them (from GROUND) and once as the time has them (from FIGURE), a group's classes
    // in the same order in both; what follows is no group's. {face['grouped']}
    const GROUPS = {groups(key)[0]};
    const GROUP = {groups(key)[1]};
    const GROUND = 1;
    const FIGURE = {1 + groups(key)[0] * groups(key)[1]};
    // How long the face's flutter is: each one over 1 makes it 270 ms longer (Nap's ruffle)
    const SETTLE = {face.get('settle', 1)};

    const WIDTHS = {WIDTHS} as Array<Number>;

    // Each place's patch at this width, x and y: the hours' tens and
    // units, the minutes' tens and units, an hour alone
    function boxes(w as Number) as Array<Number> {{
        var all = [
{(chr(10)).join(b + ("," if i < len(boxes) - 1 else "") for i, b in enumerate(boxes))}
        ] as Array<Array<Number> >;
        var i = WIDTHS.indexOf(w);
        return all[(i < 0) ? 0 : i];
    }}

    function ground() as ResourceId {{
        return Rez.Drawables.G;
    }}

    // A digit's patch in a place (0 to 4, as boxes), awake or standby's
    function patch(place as Number, digit as Number, standby as Boolean) as ResourceId {{
        switch ((standby ? 100 : 0) + place * 10 + digit) {{
{chr(10).join(cases)}
        }}
        return Rez.Drawables.AHU0;
    }}

    // The colourings' names
    function names() as Array<String> {{
        return [{", ".join(f"WatchUi.loadResource(Rez.Strings.Colour{i}) as String" for i in range(len(face['looks'])))}] as Array<String>;
    }}

    // The pictures' own colours
    function canon() as ResourceId {{
        return Rez.JsonData.Canon;
    }}

    // A colouring or a look at rest
    function rest(look as Number) as ResourceId {{
        switch (look) {{
{chr(10).join(f"            case {i}: return Rez.JsonData.R{i};" for i in looks)}
        }}
        return Rez.JsonData.R0;
    }}

    // Its flutter palettes
    function lifts(look as Number) as ResourceId {{
        switch (look) {{
{chr(10).join(f"            case {i}: return Rez.JsonData.L{i};" for i in looks)}
        }}
        return Rez.JsonData.L0;
    }}
}}
"""


def describe(key):
    """A face's settings: strings [(id, text)], props [(comment, id, default)], lists [(property, title,
    [(value, string)], prompt or None)] for the phone app, menu [(title, property or None for the look,
    [strings], [values])] for the watch, styles [strings] for the editor, and editor, more of the
    editor's own. A face with more settings adds them (its "more")."""
    face = FACES[key]
    looks = [n for n, _ in face["looks"]]
    d = dict(strings=[], props=[], lists=[], menu=[], styles=[f"Colour{i}" for i in range(len(looks))], editor="", editor_note="")
    d["strings"] += [("AppName", face["name"]), ("LookTitle", "Look"),
                     ("LookPrompt", "Or press and hold the face on the watch: the texture flutters into its next colouring, and after the colourings into each look.")]
    d["strings"] += [("Look" + k, n) for k, n, _ in LOOK_NAMES]
    d["strings"] += [("ColourTitle", "Colouring"), ("ColourPrompt", "The colouring of your own look. Choosing one shows it.")]
    d["strings"] += [(f"Colour{i}", n) for i, n in enumerate(looks)]
    d["props"] += [(f"Lib.Look: {', '.join(f'{i} {n}' for _, n, i in sorted(LOOK_NAMES, key=lambda look: look[2]))}", "Look", 0),
                   (f"The colouring: {', '.join(f'{i} {n}' for i, n in enumerate(looks))}. The phone app's list, the menu on the watch,\n"
                    "         the watch face editor and a press and hold all write it (Looks)", "Colour", default_of(key))]
    d["lists"] += [("Look", "LookTitle", [(i, "Look" + k) for k, _, i in LOOK_NAMES], "LookPrompt"),
                   ("Colour", "ColourTitle", [(i, f"Colour{i}") for i in range(len(looks))], "ColourPrompt")]
    d["menu"] += [("LookTitle", None, ["Look" + k for k, _, _ in LOOK_NAMES], [i for _, _, i in LOOK_NAMES]),
                  ("ColourTitle", "Colour", [f"Colour{i}" for i in range(len(looks))], list(range(len(looks))))]
    d["editor_note"] = (f"    <!-- The watch's own watch face editor (Watch Face > {esc(face['name'])} > Customize). The style is the\n"
                        "         colouring: the same choices as Colouring in the phone app's settings (resources/settings)\n"
                        "         and in the menu on the watch (source/Choices.mc). Whichever was changed last is what the\n"
                        "         face shows (Looks).@MORE@ -->\n")
    if face.get("more"):
        face["more"](d)
    d["editor_note"] = d["editor_note"].replace("@MORE@", "")
    return d


def choices_mc(key):
    face = FACES[key]
    rows = []
    for title, prop, strings, values in describe(key)["menu"]:
        ids = ", ".join(f"Rez.Strings.{sid}" for sid in strings)
        rows.append(f"            [load(Rez.Strings.{title}), {'null' if prop is None else chr(34) + prop + chr(34)}, "
                    f"strings([{ids}] as Array<ResourceId>), {values} as Array<Number>]")
    return f"""// {NOTE}
import Toybox.Lang;
import Toybox.WatchUi;

// {face['name']}'s settings on the watch (Lib.WatchMenu, from getSettingsView): the
// phone app's list, the same choices, writing the same properties
module Choices {{

    function entries() as Array<Lib.WatchMenu.Entry> {{
        return [
{("," + chr(10)).join(rows)}
        ] as Array<Lib.WatchMenu.Entry>;
    }}

    function load(id as ResourceId) as String {{
        return WatchUi.loadResource(id) as String;
    }}

    function strings(ids as Array<ResourceId>) as Array<String> {{
        var out = [] as Array<String>;
        for (var i = 0; i < ids.size(); i++) {{
            out.add(load(ids[i]));
        }}
        return out;
    }}
}}
"""


HEAD = ('<{0} xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" '
        'xsi:noNamespaceSchemaLocation="https://developer.garmin.com/downloads/connect-iq/resources.xsd">\n')


def esc(text):
    return text.replace("&", "&amp;").replace("<", "&lt;")


def resources(key):
    face = FACES[key]
    looks = [n for n, _ in face["looks"]]
    out = {}
    d = describe(key)
    out["resources/strings/strings.xml"] = (
        HEAD.format("strings") + f"    <!-- {NOTE} -->\n"
        + "".join(f'    <string id="{sid}">{esc(text)}</string>\n' for sid, text in d["strings"]) + "</strings>\n")
    out["resources/settings/properties.xml"] = (
        HEAD.format("properties") + f"    <!-- {NOTE} -->\n"
        + "".join(f'    <!-- {comment} -->\n    <property id="{pid}" type="number">{default}</property>\n' for comment, pid, default in d["props"])
        + "</properties>\n")
    rows = ""
    for prop, title, choices, prompt in d["lists"]:
        rows += (f'    <setting propertyKey="@Properties.{prop}" title="@Strings.{title}"' + (f' prompt="@Strings.{prompt}"' if prompt else "") + '>\n'
                 '        <settingConfig type="list">\n'
                 + "".join(f'            <listEntry value="{v}">@Strings.{sid}</listEntry>\n' for v, sid in choices)
                 + "        </settingConfig>\n    </setting>\n")
    out["resources/settings/settings.xml"] = HEAD.format("settings") + f"    <!-- {NOTE} -->\n" + rows + "</settings>\n"
    out["resources/configs/watchface.xml"] = (
        HEAD.format("resources") + f"    <!-- {NOTE} -->\n" + d["editor_note"]
        + "    <watchface-config>\n        <styles>\n"
        + "".join(f'            <style id="{i}" label="@Strings.{sid}"{" default=" + chr(34) + "true" + chr(34) if i == default_of(key) else ""}/>\n' for i, sid in enumerate(d["styles"]))
        + "        </styles>\n" + d["editor"] + "    </watchface-config>\n</resources>\n")
    out["resources/drawables/drawables.xml"] = (
        HEAD.format("drawables")
        + "    <!-- SVG so the compiler scales it to each device's launcher size (65 px on 454, 60 px on 416) -->\n"
        '    <bitmap id="LauncherIcon" filename="launcher_icon.svg" dithering="none"/>\n</drawables>\n')
    out["resources/drawables/launcher_icon.svg"] = launcher(key)

    def numbers(pal):
        return "[" + ",".join(str((r << 16) | (g << 8) | b) for r, g, b in pal) + "]"

    data = [f'    <jsonData id="Canon">{numbers(canon(key))}</jsonData>']
    for i in range(palettes(key)):
        data.append(f'    <jsonData id="R{i}">{numbers(palette(key, i))}</jsonData>')
        data.append(f'    <jsonData id="L{i}">[' + ",".join(numbers(palette(key, i, m)) for m in range(1, face["lifts"] + 1)) + "]</jsonData>")
    out["resources/jsondata/palettes.xml"] = (
        HEAD.format("resources") + f"    <!-- {NOTE} The classes' colours: the pictures' own (Canon), and for each\n"
        "         colouring, and after the colourings each look (high visibility in orange, blue and green, low light),\n"
        "         the face at rest (R) and the palettes its flutter runs through (L). -->\n" + "\n".join(data) + "\n</resources>\n")
    return out


def launcher(key):
    """A face's launcher icon: the two tones of the colouring it opens in, as a disc with a bar of the time's tone."""
    pal = np.array(core_palette(key, default_of(key))[1:], float).reshape(FACES[key]["cats"], FACES[key]["levels"], 3)
    tone = pal.mean(1)
    order = np.argsort(tone.sum(1))
    dark, light = tone[order[len(order) // 4]], tone[order[-1]]
    dark, light = np.clip(dark * 1.6 + 12, 0, 255), np.clip(light * 1.15, 0, 255)

    def hexed(c):
        return "#%02X%02X%02X" % tuple(int(v) for v in c)
    return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64">\n'
            f'  <!-- {FACES[key]["name"]}: the ground and the time, in its first colouring -->\n'
            f'  <circle cx="32" cy="32" r="30" fill="{hexed(dark)}"/>\n'
            f'  <rect x="17" y="18" width="12" height="28" rx="3" fill="{hexed(light)}"/>\n'
            f'  <rect x="35" y="18" width="12" height="28" rx="3" fill="{hexed(light)}"/>\n</svg>\n')


def jungles(key):
    out = {}
    shots = SHOTS + list(FACES[key].get("shots", []))
    tags = [t for _, t, _ in shots]
    lines = "\n".join(f"#   {n}.jungle: {says}" for n, _, says in shots)
    out["monkey.jungle"] = f"""project.manifest = manifest.xml

# Unit tests (tests/) are annotated (:test) and only compiled with --unit-test
base.sourcePath = source;tests

# Shared code: the Lib barrel at the repo root (lib/). Only the annotated
# sub-modules listed here are compiled into this app.
base.barrelPath = ../../lib/monkey.jungle
base.Lib.annotations = {FACES[key].get('annotations', ANNOTATIONS)}

# What a build leaves out: the sample pages, which stand in for the clock in
# the design captures and the store's pictures (Sample.mc):
{lines}
#     CIQ_JUNGLE="monkey.jungle;sample.jungle" scripts/build.sh {key} <device>
# Normal builds leave the samples out.
base.excludeAnnotations = sample;{';'.join(tags)}
"""
    for name, tag, says in shots:
        out[f"{name}.jungle"] = (f"# The sample build ({says}):\n"
                                 f'#   CIQ_JUNGLE="monkey.jungle;{name}.jungle" scripts/build.sh {key} <device>\n'
                                 f"base.excludeAnnotations = live;{';'.join(t for t in tags if t != tag)}\n")
    return out


def manifest(key):
    path = APPS / key / "manifest.xml"
    if path.exists():
        return None                                     # its id is its own, and scripts/devices.py keeps its list
    perms = "".join(f"            <!-- {why} -->\n            <iq:uses-permission id=\"{p}\"/>\n" for p, why in FACES[key].get("permissions", []))
    return f"""<?xml version="1.0"?>
<iq:manifest version="3" xmlns:iq="http://www.garmin.com/xml/connectiq">
    <iq:application id="{uuid.uuid4().hex}" type="watchface" name="@Strings.AppName" entry="TextureApp" launcherIcon="@Drawables.LauncherIcon" minApiLevel="5.1.0">
        <iq:products>
            <iq:product id="fenix8pro47mm"/>
        </iq:products>
        <iq:permissions>
{perms}        </iq:permissions>
        <iq:languages>
            <iq:language>eng</iq:language>
        </iq:languages>
        <iq:barrels>
            <iq:depends name="Lib" version="0.1.0"/>
        </iq:barrels>
    </iq:application>
</iq:manifest>
"""


def stale(key):
    """The widths at which a face's pictures were made in other colours than the pictures' own are now
    (canon is the first colouring's, so a change to that colouring asks for the pictures again): the watch
    lands a picture in its bitmap class for class by those colours, and draws nothing of one that differs."""
    own = [c for col in canon(free_of(key)) for c in col]
    out = []
    for w in WIDTHS:
        path = APPS / key / f"resources-round-{w}x{w}" / "drawables" / "g.png"
        if path.exists() and (Image.open(path).getpalette() or [])[:len(own)] != own:
            out.append(w)
    return out


def install_source(key):
    app = APPS / key
    out = {}
    for name in TEMPLATES:
        out["source/" + name] = (INSTALLED % name) + fill((MC / name).read_text(), key)
    out["tests/TextureTests.mc"] = (INSTALLED % "TextureTests.mc") + fill((MC / "TextureTests.mc").read_text(), key)
    out["source/Face.mc"] = face_mc(key)
    out["source/Choices.mc"] = choices_mc(key)
    if FACES[key].get("files"):
        out.update(FACES[key]["files"](key))            # its own, filled by it
    out.update(resources(key))
    out.update(jungles(key))
    m = manifest(key)
    if m:
        out["manifest.xml"] = m
    for rel, text in out.items():
        path = app / rel
        path.parent.mkdir(parents=True, exist_ok=True)
        if not path.exists() or path.read_text() != text:
            path.write_text(text)


# The pictures are kept in the program as they are, not compressed: a start's first frame is their
# unpacking. On the owner's fēnix 8, 2026-12-18, the same builds but for this: Sequins Pro and Nap Pro not
# compressed drew a start's first frame (the time's patches) in 141 to 186 ms, Scales Pro compressed in 573
# to 588, Guilloché Pro 514, Pins Pro 413. The program is some 2.4 MB at 454 px in place of 1.4.
PACKED = ''                              # ' compress="true"' packs them small and slow


def repack(key):
    """A face's pictures as PACKED says, in the lists already written (the pictures themselves are the same)."""
    for path in (APPS / key).glob("resources-round-*/drawables/drawables.xml"):
        text = path.read_text().replace(' compress="true"', "")
        text = text.replace(' dithering="none">', f' dithering="none"{PACKED}>').replace(", compressed in the PRG.", ", not compressed in the PRG (a start is their unpacking).")
        if text != path.read_text():
            path.write_text(text)


def hexes(pal):
    return "".join(("\n            " if i % 8 == 0 else "") + f"<color>{r:02X}{g:02X}{b:02X}</color>" for i, (r, g, b) in enumerate(pal))


def write_pictures(key, w, ground, awake, standby, worst):
    folder = APPS / key / f"resources-round-{w}x{w}" / "drawables"
    folder.mkdir(parents=True, exist_ok=True)
    for old in folder.glob("*.png"):
        old.unlink()
    own, still = canon(key), standby_palette()
    entries = []

    def add(name, idx, pal):
        im = Image.fromarray(np.ascontiguousarray(idx), "P")
        im.putpalette([c for col in pal for c in col])
        im.save(folder / f"{name}.png", optimize=True)
        entries.append(f'    <bitmap id="{name.upper()}" filename="{name}.png" dithering="none"{PACKED}>\n'
                       f'        <palette disableTransparency="true">{hexes(pal)}\n        </palette>\n    </bitmap>')

    add("g", ground, own)
    for p in POSITIONS:
        for d in DIGITS[p]:
            add(f"a{p}{d}", awake[p][d], own)
            add(f"s{p}{d}", standby[p][d], still)
    (folder / "drawables.xml").write_text(
        HEAD.format("drawables")
        + f"    <!-- {NOTE} {FACES[key]['name']} at {w} px: the ground (g), and each digit's patch in each of its\n"
        "         places, awake (a) and as standby draws it (s): the hours' tens (ht) and units (hu), the minutes' (mt, mu), and an\n"
        f"         hour alone (ha). The awake pictures' pixels are classes ({len(own)} of them: gen_texture.py), in the pictures' own\n"
        f"         colours; standby's are {len(still)} colours and light {worst:.1%} of the screen at the fullest time. All opaque (a clear pixel is\n"
        "         drawn black into a paletted bitmap on the watch), not compressed in the PRG (a start is their unpacking). -->\n" + "\n".join(entries) + "\n</drawables>\n")


def main(args=None):
    args = sys.argv[1:] if args is None else args
    keys = [a for a in args if a in FACES] or list(FACES)
    widths = [int(a[2:]) for a in args if a[:2] == "--" and a[2:].isdigit()] or WIDTHS
    for key in keys:
        install_source(key)
        repack(key)
        print(key, "source")
    if "--source" in args:
        old = {key: stale(key) for key in keys if stale(key)}
        assert not old, f"pictures made in other colours than the palettes now say, to be made again: {old}"
        return
    with Pool(8) as pool:
        for key in keys:
            for w in widths:
                ground, awake, standby, worst = pictures(key, w, pool)
                check(key, w, ground, awake)
                write_pictures(key, w, ground, awake, standby, worst)
                print(key, w, f"standby {worst:.1%}", flush=True)


if __name__ == "__main__":
    main()
