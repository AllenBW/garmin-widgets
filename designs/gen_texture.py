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
    tools/venv/bin/python -I designs/gen_texture.py --learn    # Pins' classes again, before its pictures (pins_learn)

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
from scipy.cluster.vq import kmeans2
from scipy.spatial import cKDTree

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


# --- the light the realistic faces share ------------------------------------
# Scales, Sequins and Weave (2026-12-22; the owner: "make them more realistic, hyper-realistic, without bloating the
# size too much", and of Sequins "maybe we can make it really shiny"), then Guilloché and Nap (2026-12-23). What
# the first builds kept as a class, a kind of thing and how much light it had, is here
#     zone     the ground's or the time's
#     phase    for Sequins and Guilloché the bearing a pixel's bit of mirror takes its light from, for Weave where
#              it lies across a fold of the cloth, for Scales how far down the fish, for Nap which flank of a fold
#              its pile is on: one of so many round a circle
#     level    how much of what comes from there it sends on (its shadow, its edge, how square on it is)
# so a class's colour is the surroundings' light at its phase, times its level, in the material's tint, through
# a camera's curve that burns a hot highlight out to white. The phases are the face's groups, and the palette
# with every group moved one on is the same picture with the light gone further round, or the folds further
# across: a wake's motion (wake_palette, Wake.mc) costs a palette and a copy a frame and no byte of picture.
# Guilloché and Nap have no such motion (FACES: no "wake"): their phases are for a hold's flutter and a minute's
# digits alone. The study it came from, with Pins drawn so too and left as it was: designs/texture/real/.

def lin(c):
    """A screen colour as light."""
    return (np.asarray(c, np.float32) / 255.0) ** 2.2


def expose(x):
    """Light to a screen's value: a camera's shoulder, so three times white is not three times white."""
    return (1 - np.exp(-np.maximum(x, 0))) ** (1 / 2.2)


def lobe(count, middle, width):
    """A light in the surroundings, centred on phase `middle` (0 to 1) and `width` of the circle wide."""
    t = (np.arange(count) + 0.5) / count
    d = np.abs((t - middle + 0.5) % 1.0 - 0.5)
    return np.exp(-(d / width) ** 2 * 2.0)


def seen(env, phi):
    """The surroundings' light seen from phase phi, run smoothly between the phases."""
    x = (phi % 1.0) * len(env) - 0.5
    i = np.floor(x).astype(np.int32)
    f = (x - i).astype(np.float32)
    env = np.asarray(env, np.float32)
    return env[i % len(env)] * (1 - f) + env[(i + 1) % len(env)] * f


class Material:
    """A face's light: the surroundings' by zone and phase, and its levels' gains."""

    def __init__(self, env, gain):
        self.env, self.gain = np.asarray(env, np.float32), np.asarray(gain, np.float32)
        self.P, self.L = self.env.shape[1], len(self.gain)

    def settle(self, w, zone, phi, light):
        """The drawing as the screen's classes: (category, level). A pixel's zone is most of its own; its
        phase the mean of its zone's, weighted by their light; its level the one whose light is nearest
        the drawing's mean there, so the face at rest is the drawing, and only a light that has moved is
        the classes' word."""
        def mean(a):
            return a.reshape(w, SS, w, SS).mean((1, 3))
        z = mean(zone.astype(np.float32)) > 0.5
        weight = (zone.astype(bool) == np.repeat(np.repeat(z, SS, 0), SS, 1)) * (light + 0.02)
        a = phi * 2 * np.pi
        ph = np.arctan2(mean(np.sin(a) * weight), mean(np.cos(a) * weight)) / (2 * np.pi) % 1.0
        p = np.minimum((ph * self.P).astype(np.int32), self.P - 1)
        want = expose(mean(light))
        zi = z.astype(int)
        have = expose(self.env[zi, p][..., None] * self.gain)
        lev = np.abs(have - want[..., None]).argmin(-1)
        # a bright edge on a part turned from the light is past what its phase can give: the nearest phase
        # that can (it is a lip turned another way, and it catches the light in its own time)
        short = want - np.take_along_axis(have, lev[..., None], -1)[..., 0] > 0.08
        if short.any():
            pp, zz, ww = p[short], zi[short], want[short]
            step = np.arange(self.P)
            far = np.abs((step[None] - pp[:, None] + self.P // 2) % self.P - self.P // 2) / self.P
            cost = np.abs(expose(self.env[zz][:, :, None] * self.gain) - ww[:, None, None]) + 0.40 * far[..., None]
            best = cost.reshape(len(pp), -1).argmin(-1)
            p[short], lev[short] = best // self.L, best % self.L
        return z.astype(np.int32) * self.P + p, lev.astype(np.int32)

    def colours(self, tints, on=0, lift=1.0, sheen=(0.0, 0.0)):
        """The classes' colours, (2P, L, 3). `tints`: each zone's colour as light, by phase or one for all.
        `on`: whole phases the light has moved. `sheen`: the gloss over the tint where it is brightest."""
        out = []
        for z in range(2):
            x = self.env[z][:, None] * self.gain[None, :] * lift
            c = np.asarray(tints[z], np.float32).reshape(-1, 1, 3) * x[..., None]
            hot = np.maximum(x - 0.9, 0)[..., None] * (0.10 + sheen[z])
            out.append(np.roll(expose(c + hot), on, 0))
        return np.concatenate(out).astype(np.float32)


# --- 1. Scales --------------------------------------------------------------
# A wet fish. A scale is a thin curved plate, lit as a gloss that lies across its bulge, over growth rings and a
# few grooves, with a dark edge and the shadow of the scale above it. The silver under a fish's skin is stacks of
# crystal, mirrors whose colour goes with the angle; the time is the scales turned so that it shows. A pixel's
# phase is mostly how far down the flank its scale lies, then how that scale sits and where on its bulge the
# pixel is: so a band of light that moves through the phases runs down the fish, over each scale as it gets there
# (the owner, 2026-12-22, of motion for the faces without: "I think not, but maybe scales").

SCALES_P, SCALES_L, SCALES_KEY = 15, 8, 0.30
SCALES = Material([0.17 + 2.7 * lobe(SCALES_P, SCALES_KEY, 0.085) + 0.24 * lobe(SCALES_P, 0.66, 0.16),
                   0.50 + 4.2 * lobe(SCALES_P, SCALES_KEY, 0.115) + 0.60 * lobe(SCALES_P, 0.66, 0.16)],
                  np.concatenate([[0.0], np.geomspace(0.05, 1.3, SCALES_L - 1)]))


def scales_ch(w, m):
    k = w / 454.0
    R = 8.7 * k
    dx, dy = 2 * R * 0.90, R * 0.90

    def surface():
        n = w * SS
        X, Y = grid(w)
        own = np.zeros((n, n), bool)
        CX, CY = np.zeros((n, n), np.float32), np.zeros((n, n), np.float32)
        above = np.full((n, n), 9.0, np.float32)            # how near the edge of the scale lying over this one
        top = np.ceil((Y - R) / dy)
        for i in range(4):                                  # the row above lies over the row below
            r = top + i
            off = (r % 2) * 0.5
            cx = (np.round(X / dx - off) + off) * dx
            cy = r * dy
            hit = ~own & (np.hypot(X - cx, Y - cy) / R <= 1)
            CX[hit], CY[hit] = cx[hit], cy[hit]
            own |= hit
        for back in (1, 2):                                 # the edges of the rows above throw their shadow down on it
            r = np.round(CY / dy) - back
            off = (r % 2) * 0.5
            for side in (-0.5, 0.5):
                cx = (np.floor(X / dx - off) + off + 0.5 + side) * dx
                above = np.minimum(above, np.hypot(X - cx, Y - r * dy) / R - 1)
        u, v = (X - CX) / R, (Y - CY) / R
        d = np.hypot(u, v)
        jit = np.random.default_rng(11).random((97, 89, 4)).astype(np.float32)
        lot = jit[np.round(CY / dy).astype(int) % 97, np.round(CX / dy).astype(int) % 89]
        # the body under them: a flank that turns away above and below, with the muscle's bulges
        lie = at(noise(np.random.default_rng(23), w, 46), CX, CY)
        body = 0.62 * ((CY - w / 2) / w + 0.10 + 0.20 * (CX - w / 2) / w) + 0.055 * lie
        rings = np.sin(d * 2 * np.pi * 3.6 + 0.8 * lot[..., 2] * 6.28) * smooth(0.30, 0.62, d) * (1 - smooth(0.90, 0.97, d))
        ribs = np.cos(np.arctan2(u, v + 1.5) * 34) * smooth(0.45, 0.85, d)
        ph = SCALES_KEY + body + (lot[..., 0] - 0.5) * 0.17 + 0.26 * (v - 0.42) + 0.12 * u * (0.6 + lot[..., 1]) + 0.012 * rings
        shadow = 1 - 0.80 * np.exp(-np.maximum(above, 0) / 0.20) - 0.15 * np.exp(-np.maximum(above, 0) / 0.6)
        level = (0.80 + 0.14 * rings + 0.10 * ribs) * (0.90 + 0.22 * lot[..., 3]) * shadow
        lip = smooth(0.84, 0.92, d) * (1 - smooth(0.95, 0.99, d)) * np.clip(0.55 * v + 0.35 - 0.5 * u, 0, 1)
        edge = 1 - 0.86 * smooth(0.95, 1.0, d)
        away = np.hypot((X / w - 0.5) * 0.8, Y / w - 0.42)
        # turned to the light: the silver, its own bearing nearly the same scale to scale
        turned = SCALES_KEY + 0.02 + (ph - SCALES_KEY - body) * 1.15 + 0.22 * body
        ground = (seen(SCALES.env[0], ph) * level * 0.95 + lip * 0.42 * shadow) * edge * (1.12 - 1.05 * smooth(0.12, 0.62, away))
        figure = (seen(SCALES.env[1], turned) * level * 0.92 + lip * 0.55) * edge
        # each scale's lit lip alone, the same scale to scale wherever on the fish it lies: for standby (scales_still)
        still = smooth(0.55, 0.86, d) * (1 - smooth(0.90, 1.0, d)) * np.clip(v - 0.10, 0, 1) * (1 + 0.06 * rings) * (0.96 + 0.08 * lot[..., 3])
        return dict(CX=CX, CY=CY, ph=ph, turned=turned, ground=ground, figure=figure, still=still)

    s = memo(("scales", w), surface)
    zone = at(blur(m, w, 1.2), s["CX"], s["CY"] + 0.55 * R) > 0.5
    # the turned scales stand off the rest and shade them
    drop = blur(np.roll(zone.astype(np.float32), (int(3 * k * SS), int(1.5 * k * SS)), (0, 1)), w, 2.0)
    cat, lev = SCALES.settle(w, zone.astype(np.float32), np.where(zone, s["turned"], s["ph"]), np.where(zone, s["figure"], s["ground"] * (1 - 0.62 * drop)))
    return cat, (lev + 0.5) / SCALES_L


def scales_still(w):
    """The light standby keeps the brightest points of: every scale's lip, so a dim numeral is still made of scales. By the
    gloss at rest it was broken dashes, thick here and thin there as the fish's flank is lit."""
    scales_ch(w, mask(w, {}))
    return down(w, np.zeros((w * SS, w * SS), int), memo(("scales", w), dict)["still"])[1]


def scales_pal(look, mode, v):
    x = np.float32(0.5 + 0.5 * np.sin(2 * np.pi * ((np.arange(SCALES_P) + 0.5) / SCALES_P - SCALES_KEY)))
    tints = [ramp(look[z], x) ** 2.2 * look["gain"][i] for i, z in enumerate(("ground", "figure"))]
    if mode:                                                # the flutter's: the light half way round, and stronger
        return SCALES.colours(tints, SCALES_P // 2, 1.6, (0.1, 0.1))
    return SCALES.colours(tints, sheen=(look["sheen"],) * 2)


# --- 2. Sequins -------------------------------------------------------------
# Metallised film under a clear colour. A sequin is a mirror: turned to the light it is almost white, turned
# from it far darker than its colour, and as it is a little dished the light lies on it as a streak with a
# hard edge, not a wash.

SEQUINS_P, SEQUINS_L = 12, 10
SEQUINS = Material([0.10 + 4.6 * lobe(SEQUINS_P, 0.30, 0.066) + 0.50 * lobe(SEQUINS_P, 0.60, 0.15) + 0.22 * lobe(SEQUINS_P, 0.93, 0.10),
                    0.30 + 5.0 * lobe(SEQUINS_P, 0.30, 0.105) + 0.80 * lobe(SEQUINS_P, 0.60, 0.13) + 0.34 * lobe(SEQUINS_P, 0.90, 0.10)],
                   np.concatenate([[0.0], np.geomspace(0.035, 1.2, SEQUINS_L - 1)]))


def sequins_ch(w, m):
    k = w / 454.0
    p = 12.6 * k
    r = p * 0.62
    dy = p * 0.84
    n = w * SS

    def cast():
        rng = np.random.default_rng(5)
        lie = noise(np.random.default_rng(17), w, 38)
        items = []
        for jr in range(-1, int(w / dy) + 3):
            for ic in range(-1, int(w / p) + 2):
                sx, sy = (ic + 0.5 * (jr % 2)) * p, jr * dy
                if np.hypot(sx - w / 2, sy - w / 2) > w / 2 + p:
                    continue
                own = rng.standard_normal(4)
                drape = float(at(lie, sx, sy))
                flat = rng.random() < 0.42
                # how it hangs: the phase it starts from; its tilt across the light's way; how much it is dished
                # (a flat one is one tone, a flash or nothing; a dished one has the light on it as a wedge from
                # the hole); which way its dish leans; how it is turned on its thread
                items.append((sx, sy, rng.random(), 0.26 * own[0] + 0.10 * drape, rng.uniform(0.02, 0.07) if flat else rng.uniform(0.11, 0.24),
                              0.62 * own[1], rng.random() * 2 * np.pi))
        return items

    soft = blur(m, w, 2.0)
    ax, ay = -0.55, -0.835                                  # the light's way, up and to the left
    zone = np.zeros((n, n), np.float32)
    phi = np.zeros((n, n), np.float32)
    lum = np.full((n, n), 0.004, np.float32)                # the cloth, all but black
    items = [i + (bool(at(soft, i[0], i[1] - 0.46 * r) > 0.5),) for i in memo(("sequins", w), cast)]
    hang = sorted((i for i in items if not i[-1]), key=lambda i: -i[1])     # hanging: the one above lies over the one below
    up = sorted((i for i in items if i[-1]), key=lambda i: i[1])            # flipped up: the other way about
    for sx, sy, start, across, cup, lean, spin, flipped in hang + up:
        cy = sy + (-0.46 if flipped else 0.46) * r
        got = stamp(w, sx + 0.5 * k, cy + 1.4 * k, r + 4.0 * k)
        if got is None:
            continue
        sl, px, py = got
        ex, ey = (px - sx) / r, (py - cy) / r
        d = np.hypot(ex, ey)
        cover = np.clip((1 - d) * r * SS * 0.8, 0, 1)
        # its shadow on what is under it: tight at the edge, soft further out
        ds = np.hypot(px - sx - 0.7 * k, py - cy - 1.7 * k) / r
        shade = 0.62 * np.clip((1.07 - ds) * 5, 0, 1) + 0.30 * np.clip((1.28 - ds) * 2.6, 0, 1)
        under = lum[sl] * (1 - shade * (1 - cover))
        along = ex * ax + ey * ay
        side = -ex * ay + ey * ax
        # the mirror: the bearing the light comes from to each bit of it, a shallow dish pressed round the hole
        bx, by = ax * np.cos(lean) - ay * np.sin(lean), ax * np.sin(lean) + ay * np.cos(lean)
        dish = (ex * bx + ey * by) / (0.30 + 0.70 * d)
        ph = start + cup * (1.0 if flipped else 0.62) * dish + 0.018 * np.sin(2 * np.arctan2(ey, ex) + spin) * d
        square = np.exp(-((across + 0.42 * side) / (0.62 if flipped else 0.36)) ** 2)
        base = seen(SEQUINS.env[int(flipped)], ph)
        v = base * ((0.30 if flipped else 0.14 + 0.30 * (base < 0.8)) + 0.80 * square)
        # the pressed rim: a bright line where it turns up to the light, dark where it turns away
        turn_up = np.clip(along / np.maximum(d, 0.1), -1, 1)
        rim = smooth(0.78, 0.89, d) * (1 - smooth(0.95, 1.0, d))
        v = v * (1 - 0.40 * rim) + rim * (np.clip(turn_up, 0, 1) ** 1.5 * (0.95 if flipped else 0.42) + np.clip(-turn_up, 0, 1) ** 2 * (0.30 if flipped else 0.20))
        v = v * (1 - 0.75 * smooth(0.94, 1.0, d))
        # the hole and the thread through it, and the dimple round it
        hole = smooth(0.17, 0.12, d)
        ring = np.exp(-((d - 0.21) / 0.05) ** 2)
        v = v * (1 - 0.96 * hole) + ring * np.clip(-along / np.maximum(d, 0.05), 0, 1) * (0.7 if flipped else 0.16)
        lum[sl] = under * (1 - cover) + v * cover
        mine = cover > 0.5
        phi[sl] = np.where(mine, ph % 1.0, phi[sl])
        zone[sl] = np.where(mine, float(flipped), zone[sl])
    lum = lum + 0.06 * blur(np.maximum(lum - 1.4, 0), w, 1.4)               # a camera's bloom
    X, Y = grid(w)
    lum = lum * (1.06 - 0.22 * smooth(0.0, 1.2, np.hypot(X / w - 0.36, Y / w - 0.30)))      # a room's light falls off across a wrist
    cat, lev = SEQUINS.settle(w, zone, phi, lum)
    return cat, (lev + 0.5) / SEQUINS_L


def sequins_pal(look, mode, v):
    t = (np.arange(SEQUINS_P) + 0.5) / SEQUINS_P
    turn = np.float32(0.5 + 0.42 * np.cos(2 * np.pi * (t - 0.30)))
    gain = look.get("gain", (1.0, 1.0))
    tints = [ramp(look[z], turn) ** 2.2 * gain[i] for i, z in enumerate(("ground", "figure"))]
    if look.get("pearl"):
        # a pearl film: its colour goes round with the bearing, and the light on it is near white and evenly
        # lit, so a sequin keeps its own colour and only its flash is white
        ring = np.array([(255, 158, 204), (255, 206, 160), (244, 244, 150), (150, 250, 190), (140, 214, 255), (196, 164, 255)], np.float32)
        x = (t + 0.52) % 1.0 * 6
        i = x.astype(int)
        f = (x - i)[:, None]
        tints[1] = lin(ring[i % 6] * (1 - f) + ring[(i + 1) % 6] * f) * np.maximum((1.05 / SEQUINS.env[1]) ** 0.62, 0.8)[:, None] * gain[1]
    if mode:                                                # the flutter's: the light half way round, and stronger
        return SEQUINS.colours(tints, SEQUINS_P // 2, 1.6, (0.1, 0.1))
    return SEQUINS.colours(tints, sheen=look.get("sheen", (0.1, 0.1)))


# --- 3. Weave ---------------------------------------------------------------
# Silk damask: long floats of thread with hardly a crossing showing, the ground's running across and the
# time's down, over a cloth in folds. A pixel's phase is where it lies across a fold (crest, flank, hollow), so
# the palette moved on is the folds gone that much further across the cloth, the time's threads with them. And
# the numerals' edges sway: a pixel near an edge is inside the numeral or not according to how far the cloth
# there has been carried, a matter of where it lies across a fold and of how near the edge is; both are fixed,
# so both are its class (EDGE classes), and the palette says which side of the edge it is on. (The owner, of
# folds that ran behind numerals that stood still, 2026-12-22: "the number don't follow the rustle enough,
# also it goes too fast"; and of two slower speeds, "5.6 seconds".)

WEAVE_P, WEAVE_L = 12, 5
EDGE_P = 15                                                 # the edges' phases, finer than the threads'
EDGE_REACH = (-3, -1, 1, 3)                                 # quarters of the sway: how far the cloth must be carried to bring the edge past
EDGES = 2 * len(EDGE_REACH) * EDGE_P
WEAVE_SWAY = 4.5                                            # px at 454 an edge is carried each way at the most
WEAVE_WAY = (0.88, 0.47)                                    # across the folds
# A fold's light across it, crest to crest: a lit flank rising to a sharp crest, a quick fall into the hollow, a
# little light thrown back up the far side. The time's is the ground's own, a fixed step brighter.
WEAVE_FOLD = 0.62 * np.array([0.30, 0.40, 0.55, 0.34, 0.16, 0.075, 0.050, 0.060, 0.115, 0.140, 0.170, 0.225], np.float32)
WEAVE = Material([WEAVE_FOLD, 0.09 + 7.6 * WEAVE_FOLD], np.geomspace(0.34, 1.40, WEAVE_L))


def weave_ch(w, m):
    k = w / 454.0
    n = w * SS

    def geometry():
        X, Y = grid(w)
        x, y = (X - w / 2) / k, (Y - w / 2) / k
        # the folds lean across the cloth, nearer together where it is held and wider where it is loose
        s = x * 0.86 + y * 0.46 + 21 * noise(np.random.default_rng(41), w, 85) + 9 * np.sin(y / 47.0 + 0.6) + 5 * noise(np.random.default_rng(43), w, 30)
        fold = (s / 118.0 + 0.10 * np.sin(s / 71.0 + 1.1) + 0.5).astype(np.float32)
        # a slower drape under the folds, which stays
        still = 1 + 0.24 * np.tanh(0.9 * noise(np.random.default_rng(45), w, 48)) + 0.10 * np.sin((y * 0.9 - x * 0.35) / 38.0)
        p = max(2, int(round(2.0 * k)))                     # a thread, in whole pixels, so threads and pixels never beat
        i, j = np.floor(X / p), np.floor(Y / p)
        own = np.random.default_rng(3).standard_normal((2, 4096)).astype(np.float32)
        lit = []
        # a satin's floats are seven long, each starting three threads on from its neighbour's: the ground's over, the time's down
        for zone, (on, side, count) in enumerate(((((X / p + 3 * (j % 7)) % 7) / 7, Y / p - j, j), (((Y / p + 3 * (i % 7)) % 7) / 7, X / p - i, i))):
            along, across, each = on * 2 - 1, side * 2 - 1, own[zone][count.astype(int) % 4096]
            ph = fold + 0.028 * along + 0.020 * each        # a float is bowed: it meets the fold a little before its middle does, or after
            v = seen(WEAVE.env[zone], ph) * (0.35 + 0.65 * np.sqrt(np.clip(1 - (0.90 * across) ** 2, 0, 1))) * (0.42 + 0.58 * smooth(1.0, 0.70, np.abs(along)))
            lit.append((ph.astype(np.float32), (v * (1 + 0.07 * each) * still * 1.25).astype(np.float32)))
        # an edge goes by the fold, with a third of the light's thread by thread difference: with all of it the edge
        # looked torn, and with none it came off in slivers where one phase meets the next
        edge = ((fold * 2 + lit[0][0])[SS // 2::SS, SS // 2::SS] / 3 % 1.0 * EDGE_P).astype(int) % EDGE_P
        return lit, edge

    ((pg, vg), (pf, vf)), edge = memo(("weave", w), geometry)
    figure = m > 0.5
    cat, lev = WEAVE.settle(w, figure.astype(np.float32), np.where(figure, pf, pg), np.where(figure, vf, vg))
    out = cat * WEAVE_L + lev
    # the edges: is a pixel in the numeral with the cloth carried by each of five amounts
    inside = []
    for d in (-1, -0.5, 0, 0.5, 1):
        sx, sy = int(round(d * WEAVE_SWAY * k * WEAVE_WAY[0] * SS)), int(round(d * WEAVE_SWAY * k * WEAVE_WAY[1] * SS))
        inside.append(np.roll(m, (sy, sx), (0, 1)).reshape(w, SS, w, SS).mean((1, 3)) > 0.5)
    inside = np.array(inside)
    count = inside.sum(0)
    comes = inside[4] & ~inside[0]                          # in when carried forward; the other side goes out
    goes = inside[0] & ~inside[4]
    # an edge's class: outside the numeral at rest, then inside; of each, the side that comes and the side that
    # goes; of each, two reaches; of each, its phase (edge_of, and Wake.mc's edges)
    reach = np.clip(np.where(comes, 4 - count, count - 1), 0, 3)
    at_rest = np.where(goes, reach >= 2, reach < 2)
    half = np.where(goes == at_rest, reach - 2, reach)
    e = ((at_rest * 2 + goes) * 2 + half) * EDGE_P + edge
    out = np.where((count > 0) & (count < 5) & (comes | goes), 2 * WEAVE_P * WEAVE_L + e, out)
    return out // WEAVE_L, (out % WEAVE_L + 0.5) / WEAVE_L


def weave_still(w):
    """What standby lights the numerals by: their threads alone, alike everywhere, bound every fifth. By the
    face's own light the folds took whole strokes of an 8 with them."""
    p = 3.0 * w / 454.0
    X, Y = grid(w)
    i, j = np.floor(X / p), np.floor(Y / p)
    each = np.random.default_rng(3).standard_normal(4096).astype(np.float32)[i.astype(int) % 4096]
    v = np.sqrt(np.clip(1 - (2 * (X / p - i) - 1) ** 2, 0, 1)) ** 0.6 * (1 + 0.04 * each) * (1 - 0.42 * ((i * 2 + j) % 5 == 0))
    return v.reshape(w, SS, w, SS).mean((1, 3))


def weave_pal(look, mode, v):
    gain = look.get("gain", (1.0, 1.0))
    sheen = look.get("sheen", 0.0)
    own = WEAVE.colours([lin(look["weft"]) * gain[0], lin(look["warp"]) * gain[1]], WEAVE_P // 2 if mode else 0, sheen=(sheen, sheen))
    return np.concatenate([own, np.zeros((EDGES // WEAVE_L, WEAVE_L, 3), np.float32)])      # the edges' follow from these (edges)


# --- 4. Guilloché -----------------------------------------------------------
# An engine-turned dial. A cut is a V with two polished faces, and between cuts a hair of the plate is left; a
# face is a mirror in one bearing, so the light stands on the dial as a pair of opposite fans. Hand-turned cuts
# differ a little one from the next. The time is clous de Paris, small pyramids, and the two patterns meet at
# a raised, polished line (a filet), as they do on a real dial. A pixel's phase is the bearing its bit of metal
# takes its light from. (First it was a facet's bearing and slope with no levels of light, one flat tone where
# a cut has two polished faces; the study, designs/texture/real/guilloche.py, drew this, and it was built on the
# owner's word, 2026-12-23. No motion at a wake: of that for this face and Nap, 2026-12-22, "I think not".)

GUILLOCHE_P, GUILLOCHE_L = 16, 7
GUILLOCHE_KEY = float(np.arctan2(-0.64, -0.54) / (2 * np.pi)) % 1.0      # the light's bearing, up and to the left
GUILLOCHE = Material([0.050 + 1.05 * lobe(GUILLOCHE_P, GUILLOCHE_KEY, 0.080) + 0.34 * lobe(GUILLOCHE_P, (GUILLOCHE_KEY + 0.5) % 1, 0.095)
                      + 0.10 * lobe(GUILLOCHE_P, GUILLOCHE_KEY, 0.30),
                      0.50 + 3.4 * lobe(GUILLOCHE_P, GUILLOCHE_KEY, 0.14) + 0.75 * lobe(GUILLOCHE_P, (GUILLOCHE_KEY + 0.5) % 1, 0.10)],
                     np.concatenate([[0.0], np.geomspace(0.10, 1.25, GUILLOCHE_L - 1)]))


def guilloche_ch(w, m):
    k = w / 454.0

    def geometry():
        X, Y = grid(w)
        x, y = (X - w / 2) / k, (Y - w / 2) / k
        r, th = np.hypot(x, y), np.arctan2(y, x)
        own = np.random.default_rng(9).standard_normal((3, 997)).astype(np.float32)     # each cut's own, and each pyramid's
        # the ground: a wave rosette. A cut's section is the land between cuts, then one face down and the other up
        f = (r + 4.4 * np.sin(18 * th) * smooth(14, 110, r)) / 5.4
        gy, gx = np.gradient(f, 1.0 / SS)
        fr = f - np.floor(f)
        cut = np.floor(f).astype(int) % 997
        land = 0.13
        side = np.where(fr < land, 0, np.where(fr < land + (1 - land) / 2, 1, -1))
        ph_g = np.where(side == 0, GUILLOCHE_KEY + 0.17, np.arctan2(-gy * side, -gx * side) / (2 * np.pi) + 0.012 * own[0][cut])
        lv_g = np.where(side == 0, 1.3, 0.94 + 0.10 * own[1][cut])
        # down in the cut it is darker: the other face stands in its light
        deep = 1 - np.abs((fr - land) / (1 - land) * 2 - 1)
        lv_g = lv_g * np.where(side == 0, 1, 1.12 - 0.42 * deep)
        # the time: clous de Paris, each pyramid's four faces
        pit = 5.0
        ax, ay = (x + y) * 0.7071 / pit, (x - y) * 0.7071 / pit
        fx, fy = ax - np.floor(ax) - 0.5, ay - np.floor(ay) - 0.5
        which = np.abs(fx) > np.abs(fy)                     # the pyramid's face: which way it slopes
        nx = np.where(which, np.sign(fx) * 0.7071, np.sign(fy) * 0.7071)
        ny = np.where(which, np.sign(fx) * 0.7071, -np.sign(fy) * 0.7071)
        c = (np.floor(ax).astype(int) * 7 + np.floor(ay).astype(int) * 13) % 997
        ph_f = np.arctan2(ny, nx) / (2 * np.pi) + 0.014 * own[2][c]
        far = np.maximum(np.abs(fx), np.abs(fy))
        lv_f = (1.10 - 0.95 * smooth(0.42, 0.50, far)) * (1 + 0.05 * own[1][c]) + 0.5 * smooth(0.10, 0.02, far)
        glow = 1.10 - 0.75 * smooth(60, 235, np.hypot(x + 50, y + 60))      # the lamp is nearer one side
        return dict(ph_g=ph_g.astype(np.float32), lv_g=(lv_g * glow).astype(np.float32), ph_f=ph_f.astype(np.float32),
                    lv_f=(lv_f * (0.55 + 0.45 * glow)).astype(np.float32))

    g = memo(("guilloche", w), geometry)
    soft = blur(m, w, 1.1)
    figure = soft > 0.5
    ph = np.where(figure, g["ph_f"], g["ph_g"])
    lum = np.where(figure, seen(GUILLOCHE.env[1], g["ph_f"]) * g["lv_f"], seen(GUILLOCHE.env[0], g["ph_g"]) * g["lv_g"])
    # the filet: a half round of polished metal along the border, and the numerals' shadow on the cuts outside
    gy, gx = np.gradient(soft)
    band = np.exp(-((soft - 0.42) / 0.20) ** 2) * (soft > 0.06)
    out = np.arctan2(-gy, -gx) / (2 * np.pi)
    crest = np.where(soft > 0.46, out + 0.5, out)
    filet = band > 0.45
    zone = figure | filet
    lum = np.where(filet, seen(GUILLOCHE.env[1], crest), lum)
    ph = np.where(filet, crest, ph)
    drop = blur(np.roll(m, (int(2.6 * k * SS), int(2.0 * k * SS)), (0, 1)), w, 2.6)
    lum = lum * np.where(zone, 1, 1 - 0.80 * drop)
    cat, lev = GUILLOCHE.settle(w, zone.astype(np.float32), ph, lum)
    return cat, (lev + 0.5) / GUILLOCHE_L


def guilloche_pal(look, mode, v):
    # the metal's colour goes with the bearing: its own toward the light, a cooler one turned from it
    t = (np.arange(GUILLOCHE_P) + 0.5) / GUILLOCHE_P
    toward = (0.5 + 0.5 * np.cos(2 * np.pi * (t - GUILLOCHE_KEY)))[:, None]
    metal = lin(look["cool"])[None] * (1 - toward) + lin(look["metal"])[None] * toward
    tints = [metal * look["gain"][0], metal * look["gain"][1]]
    if mode:                                                # the flutter's: the light half way round, and stronger
        return GUILLOCHE.colours(tints, GUILLOCHE_P // 2, 1.6, (0.1, 0.1))
    return GUILLOCHE.colours(tints, sheen=(look["sheen"],) * 2)


# --- 5. Pins ----------------------------------------------------------------
# A pin art toy's pins, and they go in and come out: on a new minute, and on a press and hold, the time's pins
# sink home all together and the new ones rise (the owner, 2026-12-21: "I'm wondering, for the pins one during
# transition, if the pins should retract, and that's how the transition is handled"; then, of all together
# and a ripple across each digit, "All together").
#
# Still one bitmap and a palette a frame. A pixel's class is what it does as its pin goes home: the run of colours
# it has over PINS_DEPTHS steps from out to home, drawn pin by pin, each smaller, leaning less toward the eye, its
# highlight and its shadow going with it. Pixels that do alike share a class, and the palette at any moment is
# every class's run read at that depth (sink_palette, Sink.mc). The classes were learnt once from the drawing of
# digits at three widths (--learn, into PINS_RUNS, which is kept with the source): learn them again after
# a change to the drawing or to a colouring, and make the pictures again.

PINS_DEPTHS = 8                          # steps from out to home; a colouring's palette at each but the first is one of its "lifts"
PINS_STILL, PINS_MOVING = 30, 210        # classes that hold still, and that go with a pin
PINS_RUNS = ROOT / "designs" / "texture" / "pins_runs.npz"


def pins_draw(w, m, down, looks):
    """The face with every pin of the time `down` of the way home (0 out, 1 home): a colour a pixel in each of
    `looks`, and how far out the pin there stands (-1: the bed)."""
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
    high = np.full((n, n), -1.0, np.float32)                # the bed
    lum = np.ones((n, n), np.float32)
    items = sorted((float(np.clip(smooth(0.18, 0.82, float(at(relief, sx, sy))) * (1 - down) + own, 0, 1)), sx, sy)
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
        high[sl] = np.where(cover > 0.5, h, high[sl])
    v = lum.reshape(w, SS, w, SS).mean((1, 3))
    h = high[SS // 2::SS, SS // 2::SS]
    # a pin going home shrinks and leans less from the start, and keeps its light until it is nearly there: dimmed
    # evenly it read as a lamp turned down, not as a thing going away
    tone = np.maximum(h, 0)
    if 0 < down < 1:
        tone = np.where(h > 0.10, np.clip(tone / (1 - down), 0, 1) * (1 - down ** 2.2), tone)
    out = []
    for look in looks:
        pin = ramp(look["pin"], tone) * np.minimum(v, 1.15)[..., None] + np.maximum(v - 1.15, 0)[..., None]
        out.append(np.clip(np.where((h >= 0)[..., None], pin, rgb(look["bed"]) * v[..., None]), 0, 1).astype(np.float32))
    return np.array(out), h


def pins_run(job):
    """Every pixel's run at a width with a digit in each place (or none): (w * w, steps, looks, 3), and how far
    out its pin stands."""
    w, digits = job
    m = mask(w, digits) if isinstance(digits, dict) else digits
    looks = [look for _, look in FACES["pins"]["looks"]]
    made = [pins_draw(w, m, s / PINS_DEPTHS, looks) for s in range(PINS_DEPTHS + 1)]
    return np.stack([c for c, _ in made], 1).transpose(2, 3, 1, 0, 4).reshape(w * w, PINS_DEPTHS + 1, len(looks), 3), made[0][1].reshape(-1)


def pins_near(runs, b):
    """The class whose run is nearest each pixel's."""
    f = (runs.reshape(len(runs), -1) * b["heavy"] - b["mean"]) @ b["axes"].T
    return cKDTree(b["points"]).query(f)[1].astype(np.int32)


def pins_book():
    return memo("pins_runs", lambda: dict(np.load(PINS_RUNS)))


def pins_learn():
    """PINS_RUNS: the classes' runs (`colours`, 0 to 255: class, step, colouring, channel), how a pixel's is matched
    to them, and which are the time's: `time` of them from `first`, after as many of the ground's or all of
    those, and before the rest of the ground's (groups)."""
    jobs = [(w, {q: d for q in ("ht", "hu", "mt", "mu") if d in DIGITS[q]}) for w in (360, 454) for d in (2, 3, 5, 8, 9)]
    with Pool(4) as pool:
        made = pool.map(pins_run, jobs, 1)
    rng = np.random.default_rng(1)
    rows, high = [], []
    for (w, _), (runs, h) in zip(jobs, made):
        y, x = np.mgrid[0:w, 0:w] + 0.5
        inside = np.flatnonzero(np.hypot(x - w / 2, y - w / 2).reshape(-1) < w / 2 - 1)
        goes = np.abs(runs[inside] - runs[inside][:, -1:]).max((1, 2, 3)) > 0.05
        rows.append((runs[inside][goes], h[inside][goes], runs[inside][~goes][::6], h[inside][~goes][::6]))
    heavy = np.repeat([2.0] + [1.0] * PINS_DEPTHS, rows[0][0].shape[2] * 3).astype(np.float32)       # the face at rest is looked at longest
    goes, goes_h = np.concatenate([r[0] for r in rows]), np.concatenate([r[1] for r in rows])
    holds, holds_h = np.concatenate([r[2] for r in rows]), np.concatenate([r[3] for r in rows])
    flat = lambda a: a.reshape(len(a), -1) * heavy
    some = flat(goes[rng.choice(len(goes), 20000, replace=False)])
    mean = some.mean(0)
    axes = np.linalg.svd(some - mean, full_matrices=False)[2][:14]
    points = []
    for a, count in ((holds, PINS_STILL), (goes, PINS_MOVING)):
        pick = (flat(a[rng.choice(len(a), min(24000, len(a)), replace=False)]) - mean) @ axes.T
        points.append(kmeans2(pick, count, iter=30, minit="++", seed=2)[0])
    points = np.concatenate(points).astype(np.float32)
    every, every_h = np.concatenate([holds, goes]), np.concatenate([holds_h, goes_h])
    near = cKDTree(points).query((flat(every) - mean) @ axes.T)[1]
    n = len(points)
    many = np.bincount(near, minlength=n).clip(1)
    colours = np.stack([np.bincount(near, c, n) / many for c in every.reshape(len(every), -1).T], 1).reshape((n,) + every.shape[1:])
    time = np.bincount(near, every_h > 0.5, n) / many > 0.5
    time_, ground = np.flatnonzero(time), np.flatnonzero(~time)
    if min(len(time_), len(ground)) % 2:                    # an even number, for two groups of them: the least of the time's goes with the ground
        least = time_[np.argmin(colours[time_, 0].sum((1, 2)))]
        time_, ground = time_[time_ != least], np.append(ground, least)
    first = min(len(time_), len(ground))
    assert first % 2 == 0
    order = np.concatenate([ground[:first], time_, ground[first:]])
    np.savez_compressed(PINS_RUNS, heavy=heavy, mean=mean.astype(np.float32), axes=axes.astype(np.float32), points=points[order],
                        colours=np.floor(colours[order] * 255 + 0.5).astype(np.uint8), first=first, time=len(time_))
    print("pins: learnt", n, "classes,", len(time_), "the time's, from", first)


def pins_ch(w, m):
    near = pins_near(pins_run((w, m))[0], pins_book())
    return near.reshape(w, w), np.full((w, w), 0.5, np.float32)


def pins_pal(look, mode, v):
    return pins_book()["colours"][:, mode, look["which"]].astype(np.float32)[:, None, :] / 255.0


# --- 6. Nap -----------------------------------------------------------------
# Velvet. The pile is short upright fibre: looked down into it is dark, and it lights where it leans away and
# shows its sides, so velvet is dark in the flat and bright along every bend and wherever a hand has pushed it.
# The cloth under the pile lies in a few long soft folds, one flank of each to the light and the other to the
# room behind; the grain is fine and even, and what is large in it is the bruises where it has been leant on.
# (First the pile was long streaks, which read as fur or as grained wood, on a cloth with no folds; the study,
# designs/texture/real/nap.py, drew this.) Few phases and many levels: velvet has no mirror in it, only a long
# soft slope of light. So its light does not go round at a wake (moved on a phase it breaks into patches), and a
# hold's new colouring goes over it in four broad bands.

NAP_P, NAP_L, NAP_KEY = 4, 28, 0.30
NAP = Material([0.030 + 0.50 * lobe(NAP_P, NAP_KEY, 0.13) + 0.24 * lobe(NAP_P, (NAP_KEY + 0.5) % 1, 0.12),
                0.55 + 1.25 * lobe(NAP_P, NAP_KEY, 0.20) + 0.25 * lobe(NAP_P, (NAP_KEY + 0.5) % 1, 0.14)],
               np.concatenate([[0.0], np.geomspace(0.03, 2.2, NAP_L - 1)]))


def nap_ch(w, m):
    k = w / 454.0
    n = w * SS

    def geometry():
        X, Y = grid(w)
        f = SS * k
        x, y = (X - w / 2) / k, (Y - w / 2) / k

        def value(seed, cell):
            return noise(np.random.default_rng(seed), w, cell)
        # the cloth under the pile: a few long soft folds
        a = value(47, 95) * 14
        s = x * 0.86 + y * 0.36 + a
        fold = 25 * np.sin(s / 31.0 + 0.9) + 8 * np.sin((y * 0.9 - x * 0.3 + 0.8 * a) / 60.0) + 2.6 * value(62, 24)
        gy, gx = np.gradient(blur(fold.astype(np.float32), w, 4), 1.0 / f)
        # how the pile has been left: a hand's bruises, then tufts
        lie = 0.7 * value(64, (7, 11)) + 0.7 * value(65, 2.6)
        return dict(slope=gx * -0.80 + gy * -0.60, lie=lie, grain=0.70 * value(66, 0.50) + 0.55 * value(67, (1.2, 0.7)),
                    wob_x=value(68, 10) * 0.8 * f, wob_y=value(69, 10) * 0.8 * f,
                    stroke=ndi.rotate(value(70, (7, 1.3)), 28, reshape=False, mode="wrap", order=1))

    g = memo(("nap", w), geometry)
    yy, xx = np.mgrid[0:n, 0:n].astype(np.float32)
    mm = ndi.map_coordinates(blur(m, w, 1.4), [yy + g["wob_y"], xx + g["wob_x"]], order=1, mode="nearest")   # a finger is not a ruler
    figure = mm > 0.5
    wide = blur(smooth(0.25, 0.75, mm), w, 1.7)
    gy, gx = np.gradient(wide, 1.0 / (SS * k))
    part = -(gx * -0.55 + gy * -0.83)                       # the parting: the pile leans off the stroke on every side
    # one flank of a fold faces the light, the other the room behind; the crown and the hollow between are
    # looked straight down into, and are dark
    lean = 1.05 * g["slope"] + 0.045 * g["lie"]
    pg = np.where(lean > 0, NAP_KEY, NAP_KEY + 0.5) + 0.03 * g["lie"]
    glow = 0.020 + 0.25 * smooth(0.05, 1.05, lean) + 0.11 * smooth(0.10, 1.10, -lean)
    pf = NAP_KEY + 0.06 - 0.26 * g["slope"] + 0.012 * g["lie"] + 0.016 * g["stroke"]
    vg = glow * np.clip(1 + 0.26 * g["grain"] + 0.05 * g["lie"], 0.2, 2.4)
    vf = (0.62 + 1.30 * np.exp(-((pf - NAP_KEY) / 0.17) ** 2)) * np.clip(1 + 0.17 * g["grain"] + 0.06 * g["stroke"], 0.4, 1.8)
    vg = vg * (1 - 0.85 * np.clip(wide * 1.7, 0, 1)) + np.clip(-part, 0, 1) * 0.35
    vf = vf * np.clip(1 + 2.6 * part, 0.42, 1.8)
    cat, lev = NAP.settle(w, figure.astype(np.float32), np.where(figure, NAP_KEY, pg), np.where(figure, vf, vg))
    return cat, (lev + 0.5) / NAP_L


def nap_pal(look, mode, v):
    tints = [lin(look["pile"][1]) * look["gain"][0], lin(look["pile"][0]) * look["gain"][1]]      # the pile lying, and brushed up
    if mode:                                                # the flutter's: the light half way round, and stronger
        return NAP.colours(tints, NAP_P // 2, 1.6, (0.1, 0.1))
    return NAP.colours(tints, sheen=(look["sheen"],) * 2)


# --- the six ----------------------------------------------------------------
# cats: a face's categories; levels and most: how finely, and how far, its light is kept; lifts: the flutter's
# palettes a colouring; flutter: (how fast the front runs, in screen widths a second; a ring's width, of the
# screen; the rings behind the front; how long it lasts, ms); spin: (groups, bearings, slopes) where the
# flutter also turns the light round the dial

FACES = dict(
    scales=dict(opens="Koi", groups=(SCALES_P, SCALES_L), wake=3400, band=int(SCALES_KEY * SCALES_P), standby=scales_still, looks_lift=0.7, flutter_at=0.30,
                motion=("Motion on a wrist raise", "Each time you raise your wrist, a soft band of light runs down the scales. Off, they stay still."),
                grouped="Scales: by how far down the fish a scale lies.",
                name="Scales", design=84, ch=scales_ch, pal=scales_pal, cats=2 * SCALES_P, levels=SCALES_L, most=1.0, lifts=1,
                says="Overlapping fish scales fill the screen, and the time is the scales turned to the light.",
                looks=[
                    ("Mackerel", dict(sheen=0.14, gain=(1.25, 0.95), ground=[(0, (6, 60, 120)), (0.35, (8, 104, 134)), (0.65, (16, 146, 132)), (1, (44, 92, 150))],
                                      figure=[(0, (186, 208, 236)), (0.4, (190, 236, 232)), (0.7, (244, 240, 220)), (1, (250, 214, 214))])),
                    ("Koi", dict(sheen=0.16, gain=(1.35, 0.95), ground=[(0, (206, 34, 4)), (0.4, (232, 66, 8)), (0.75, (250, 118, 18)), (1, (214, 46, 8))],
                                 figure=[(0, (250, 236, 222)), (0.5, (255, 240, 214)), (1, (242, 244, 250))])),
                    ("Arowana", dict(sheen=0.16, gain=(1.1, 0.95), ground=[(0, (124, 72, 8)), (0.4, (170, 108, 18)), (0.75, (208, 150, 40)), (1, (142, 84, 14))],
                                     figure=[(0, (250, 208, 116)), (0.5, (255, 232, 170)), (1, (250, 206, 124))])),
                    ("Betta", dict(sheen=0.12, gain=(1.35, 0.95), ground=[(0, (52, 16, 142)), (0.4, (92, 26, 186)), (0.7, (24, 88, 216)), (1, (140, 28, 160))],
                                   figure=[(0, (236, 196, 250)), (0.5, (196, 226, 255)), (1, (255, 206, 234))])),
                ]),
    sequins=dict(standby_edge=True, looks_lift=0.6, opens="Black and pearl", groups=(SEQUINS_P, SEQUINS_L), wake=5600, steady=True, flutter_at=0.36,
                 motion=("Motion on a wrist raise", "Each time you raise your wrist, the light goes slowly once round the sequins and each flashes as it comes. Off, they stay still."),
                 grouped="Sequins: by the bearing a sequin takes its light from.",
                 name="Sequins", design=85, ch=sequins_ch, pal=sequins_pal, cats=2 * SEQUINS_P, levels=SEQUINS_L, most=1.0, lifts=1,
                 says="Two-sided sequins fill the screen, and the time is the sequins flipped to their other face.",
                 looks=[
                     ("Midnight and gold", dict(gain=(0.62, 1.35), ground=[(0, (18, 26, 92)), (0.5, (24, 44, 140)), (1, (44, 78, 190))],
                                                figure=[(0, (214, 132, 34)), (0.5, (246, 180, 66)), (1, (255, 214, 120))])),
                     ("Rose and silver", dict(gain=(0.72, 1.1), ground=[(0, (150, 6, 66)), (0.5, (196, 16, 92)), (1, (232, 50, 124))],
                                              figure=[(0, (186, 196, 214)), (0.5, (220, 226, 236)), (1, (246, 248, 252))])),
                     ("Emerald and champagne", dict(gain=(0.62, 1.25), ground=[(0, (0, 88, 52)), (0.5, (0, 126, 76)), (1, (20, 166, 104))],
                                                    figure=[(0, (216, 170, 108)), (0.5, (244, 208, 150)), (1, (255, 234, 196))])),
                     # the ground's flashes silver, not white: white, the time stood out 6.2 to 1 where the first build's did 8.4
                     ("Black and pearl", dict(gain=(0.42, 1.4), sheen=(0.02, 0.22), pearl=True, ground=[(0, (50, 50, 60)), (0.5, (70, 70, 82)), (1, (112, 114, 128))],
                                              figure=[(0, (255, 176, 204)), (0.33, (172, 220, 255)), (0.66, (182, 255, 204)), (1, (255, 240, 172))])),
                 ]),
    weave=dict(groups=(WEAVE_P, WEAVE_L), edges=EDGES, wake=5600, swell=0.050, standby=weave_still,
               motion=("Motion on a wrist raise", "Each time you raise your wrist, a slow breeze moves the folds and the time with them. Off, the cloth stays still."),
               grouped="Weave: by where a thread lies across a fold; the numerals' edges follow them (EDGES).",
               name="Weave", design=86, ch=weave_ch, pal=weave_pal, cats=2 * WEAVE_P + EDGES // WEAVE_L, levels=WEAVE_L, most=1.0, lifts=1,
               says="Damask in one dye fills the screen, and the time is where the weave runs the other way.",
               looks=[
                   ("Crimson", dict(sheen=0.02, gain=(1.05, 1.85), warp=(255, 24, 42), weft=(214, 10, 38))),
                   ("Jade", dict(gain=(1.3, 1.15), warp=(40, 214, 146), weft=(16, 160, 112))),
                   ("Indigo", dict(sheen=0.02, gain=(1.5, 1.7), warp=(92, 130, 255), weft=(40, 62, 206))),
                   ("Gold", dict(sheen=0.02, gain=(1.2, 1.15), warp=(255, 192, 66), weft=(196, 128, 30))),
               ]),
    guilloche=dict(groups=(GUILLOCHE_P, GUILLOCHE_L), grouped="Guilloché: by the bearing a cut's face, or a pyramid's, takes its light from.",
                   name="Guilloché", design=87, ch=guilloche_ch, pal=guilloche_pal, cats=2 * GUILLOCHE_P, levels=GUILLOCHE_L, most=1.0, lifts=1,
                   says="An engine-turned dial fills the screen, and the time is where the cut changes.",
                   looks=[
                       ("Silver", dict(sheen=0.15, gain=(0.85, 1.1), metal=(248, 246, 240), cool=(176, 194, 226))),
                       ("Blue enamel", dict(sheen=0.22, gain=(1.7, 2.6), metal=(62, 134, 255), cool=(18, 52, 214))),
                       ("Salmon", dict(sheen=0.15, gain=(0.85, 1.3), metal=(255, 178, 150), cool=(214, 110, 100))),
                       ("Anthracite", dict(sheen=0.12, gain=(0.42, 0.95), metal=(206, 208, 214), cool=(150, 160, 184))),
                   ]),
    pins=dict(looks_lift=0.42, depths=PINS_DEPTHS, grouped="Pins: as many of the ground's as the time's; its pins go in and out by depth, not by group.",
              name="Pins", design=88, ch=pins_ch, pal=pins_pal, cats=PINS_STILL + PINS_MOVING, levels=1, most=1.0, lifts=PINS_DEPTHS, flutter_at=0.72, turn_at=780,
              motion=("Pins sink and rise", "When the minute changes, and when you press and hold for the next colouring, the pins sink into the bed and the new ones rise. Off, the change is there at once."),
              says="A pinscreen fills the screen, and the time is the pins pushed out, shown by their height alone.",
              looks=[
                  ("Steel", dict(which=0, bed=(3, 3, 5), pin=[(0, (44, 48, 58)), (0.5, (120, 128, 142)), (1, (226, 232, 242))])),
                  ("Anodised", dict(which=1, bed=(4, 2, 8), pin=[(0, (58, 22, 96)), (0.45, (40, 70, 190)), (0.8, (40, 190, 220)), (1, (170, 250, 236))])),
                  ("Brass", dict(which=2, bed=(5, 3, 1), pin=[(0, (54, 38, 10)), (0.5, (152, 112, 40)), (1, (250, 222, 142))])),
                  ("Ember", dict(which=3, bed=(5, 2, 1), pin=[(0, (52, 16, 8)), (0.5, (172, 70, 30)), (1, (255, 192, 132))])),
              ]),
    # settle: its flutter is 540 ms longer than the others', as it was when the pile ruffled: four bands going over, not a flick
    nap=dict(groups=(NAP_P, NAP_L), grouped="Nap: by which flank of a fold the pile is on, and how it was left.", settle=3,
             name="Nap", design=89, ch=nap_ch, pal=nap_pal, cats=2 * NAP_P, levels=NAP_L, most=1.0, lifts=1,
             says="Velvet fills the screen, and the time is the pile brushed against the grain.",
             looks=[        # pile: brushed up (the time's), and lying (the ground's)
                 ("Teal", dict(sheen=0.0, gain=(1.0, 0.95), pile=((24, 188, 182), (0, 158, 164)))),
                 ("Wine", dict(sheen=0.0, gain=(1.05, 1.9), pile=((236, 8, 44), (206, 3, 48)))),
                 ("Midnight", dict(sheen=0.02, gain=(1.4, 1.7), pile=((84, 112, 255), (40, 62, 236)))),
                 ("Moss", dict(sheen=0.0, gain=(1.0, 0.95), pile=((150, 186, 32), (122, 158, 20)))),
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
    if face.get("depths") and mode:
        # a pin going home goes from the time's colour to the ground's, as its light goes: home, nothing says where the time was
        home = (mode / face["depths"]) ** 2.2
        def one(v, of, colour, span, lift):
            lo, hi = np.percentile(of, 3), np.percentile(of, 97)
            t = float(np.clip((v - lo) / (hi - lo + 1e-9), 0, 1.25)) ** lift
            return np.array(colour, float) * min(span[0] + (span[1] - span[0]) * t, 1.0)
        out = [(0, 0, 0)]
        for i, v in enumerate(now):
            c = one(v, rest[~figure], ground, dark, face.get("looks_lift", 1.0))
            if figure[i]:
                c = c * home + one(v, rest[figure], ink, bright, 1.0) * (1 - home)
            out.append(tuple(int(min(q, 255) + 0.5) for q in c))
        return out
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


def mixed(a, b, k):
    """Two colours, `k` of 128 of the way from a to b, in the watch's own whole numbers (Wake.mix)."""
    return tuple((x * (128 - k) + y * k) >> 7 for x, y in zip(a, b))


EDGE_LEVEL = (2, 3, 96)                  # an edge is lit as between these two levels, so many 128ths of the way


def edged(key, pal, carried=None):
    """A palette with its edges' colours (a face's EDGES classes after its groups) made from its groups': an
    edge outside the numeral has the ground's colour for its phase and one inside the time's, or with
    `carried` (each edge phase's sway, in 256ths) as much of each as it has been carried over. In the watch's
    own whole numbers (Wake.edges)."""
    if not FACES[key].get("edges"):
        return pal
    g, n = FACES[key]["groups"]
    pal = list(pal)
    lo, hi, k = EDGE_LEVEL
    mid = [[mixed(pal[1 + (z * g + p) * n + lo], pal[1 + (z * g + p) * n + hi], k) for p in range(g)] for z in (0, 1)]
    fine = [[], []]
    for q in range(EDGE_P):
        x = (2 * q + 1) * 64 * g // EDGE_P - 64 + g * 128
        for z in (0, 1):
            fine[z].append(mixed(mid[z][(x >> 7) % g], mid[z][((x >> 7) + 1) % g], x & 127))
    for e in range(EDGES):
        lot, q = divmod(e, EDGE_P)
        inside, goes, half = lot >> 2, (lot >> 1) & 1, lot & 1
        reach = EDGE_REACH[half + (2 if goes == inside else 0)] * 64
        d = 0 if carried is None else carried[q]
        cover = min(max(64 + (reach - d if goes else d - reach), 0), 128)
        pal[1 + 2 * g * n + e] = mixed(fine[0][q], fine[1][q], cover)
    return pal


def classes_of(key):
    """How many classes a face's palettes have: black, the texture's, and any of the face's own after them."""
    face = FACES[key]
    return 1 + face["cats"] * face["levels"] + face.get("extras", 0)


def core_palette(key, look, mode=0):
    """The texture's own classes' colours (palette)."""
    face = FACES[key]
    if look >= len(face["looks"]):
        return edged(key, special(key, look - len(face["looks"]), mode))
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
    return edged(key, [(0, 0, 0)] + [tuple(int(c * 255 + 0.5) for c in row) for row in cols])


# The colourings whose time is too dim as drawn, and how far its classes are lifted (palette): none now. The
# owner, of Weave on his wrist (2026-12-18): "It's also very dim". A lift is a number, or (a lift, how far
# toward white it may pale). Measured then as the eye weighs light (0 to 1): Weave's crimson time 0.07, Nap's
# wine and midnight 0.07, where Scales' are 0.45, and each was lifted in value with its hue kept, as far as its
# colour allowed (a saturated red or blue is dark to the eye at full value): Nap's four by 1.4 to 3.2, Guilloché's
# blue enamel and anthracite by 1.4. Every face is lit another way since (Weave 2026-12-22, Guilloché and Nap
# 2026-12-23: a colouring's "gain" is its time's light) and needs none.
LIFTS = {}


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
        half = face["cats"] // 2
        return lambda cat: (cat >= half) & (cat < 2 * half)
    if key == "weave":                                       # and the edges inside the numerals at rest, the second half of them
        half = 2 * WEAVE_P + EDGES // WEAVE_L // 2
        return lambda cat: ((cat >= WEAVE_P) & (cat < 2 * WEAVE_P)) | (cat >= half)
    first, time = int(pins_book()["first"]), int(pins_book()["time"])       # pins: those mostly of a pin more than half way out
    return lambda cat: (cat >= first) & (cat < first + time)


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
            if face.get("standby"):
                light = memo(("standby", key, w), lambda: face["standby"](w))[y0:y1, x0:x1] + 1e-4 * np.random.default_rng(d).random(a.shape)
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
        if differ.mean() < 1e-4:                            # a dozen pixels where a digit's shadow falls in the next one's box
            continue
        if face.get("depths"):
            rest = np.array(palette(key, 0), int)
            off = np.abs(rest[whole[differ]] - rest[made[differ]]).max(1)
            assert differ.mean() < 0.004 and np.percentile(off, 90) < 40, f"{key} at {w}, {hour}:{minute:02d}: the patches do not join"
            continue
        cat_w, cat_m = (whole[differ] - 1) // face["levels"], (made[differ] - 1) // face["levels"]
        step = np.abs(whole[differ] - made[differ])
        same_kind = cat_w == cat_m
        assert differ.mean() < 0.004, f"{key} at {w}, {hour}:{minute:02d}: {differ.mean():.2%} of the screen differs from its patches"
        assert same_kind.mean() > 0.9 and np.median(step) <= 1, f"{key} at {w}, {hour}:{minute:02d}: the patches do not join"


# --- the flutter, as the watch draws it --------------------------------------

PRESS = (0.70, 0.73)                     # where the previews' finger is (a hold anywhere does the same)


FLUTTER = 900                            # ms a flutter takes (TextureView.FLUTTER; 270 more each time over one that settle says)
SPREAD, EACH = 65, 35                    # the groups start over this much of it, in hundredths, and each takes this much
TURN = 720                               # ms a changed digit takes (TextureView.TURN)


SINK_DOWN, SINK_HOME, SINK_UP = 450, 100, 600          # ms: the pins sink, are home, and rise (Sink.mc)


def sink_depth(t):
    """How far home the pins are `t` ms into a change, in 1024ths (Sink.depth): let go, home, and pushed out quick and settling."""
    if t <= 0 or t >= SINK_DOWN + SINK_HOME + SINK_UP:
        return 0
    if t < SINK_DOWN:
        x = t / SINK_DOWN
        return int(1024 * x * x * (3 - 2 * x) + 0.5)
    if t < SINK_DOWN + SINK_HOME:
        return 1024
    x = (t - SINK_DOWN - SINK_HOME) / SINK_UP
    return int(1024 * (1 - x) * (1 - x) * (1 + 2 * x) + 0.5)


def sink_palette(key, old, new, t):
    """The palette `t` ms into the pins' going home in the colouring `old` and coming out in `new`, as the watch has
    it: every class's run read at the depth, and the one colouring blended into the other while they are home."""
    depths = FACES[key]["depths"]
    if SINK_DOWN <= t < SINK_DOWN + SINK_HOME:
        a, b, k = palette(key, old, depths), palette(key, new, depths), (t - SINK_DOWN) * 128 // SINK_HOME
    else:
        x = sink_depth(t) * depths // 8                     # 128ths of a step
        i = min(x >> 7, depths - 1)
        look = old if t < SINK_DOWN else new
        a, b, k = palette(key, look, i), palette(key, look, i + 1), x - (i << 7)
    return [mixed(p, q, k) for p, q in zip(a, b)]


def flutter_lasts(key):
    if FACES[key].get("depths"):
        return SINK_DOWN + SINK_HOME + SINK_UP
    return FLUTTER + (FACES[key].get("settle", 1) - 1) * 270


def flutter_palette(key, old, new, t):
    """The palette `t` ms into a flutter from the colouring `old` to `new`, as the watch has it: each group
    as far over as it is by now, by way of the new colouring's first flutter palette, in the watch's own
    whole numbers (TextureView.drawFlutter and blend)."""
    if FACES[key].get("depths"):
        return sink_palette(key, old, new, t)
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
            first = 1 + 2 * g * n + FACES[key].get("edges", 0)
            blend(a, b, first, len(work) - first, k)
    return edged(key, work)


def flutter(key, idx, w, old, new, t, press=PRESS):
    """The screen `t` ms into a flutter, as the watch draws it: the bitmap in the palette at work."""
    return Image.fromarray(np.array(flutter_palette(key, old, new, t), np.uint8)[idx], "RGB")


def turn_palette(key, look, t):
    """The palette a changed digit's box is drawn in `t` ms into its change, and whether the new patch is
    in the bitmap yet: the time's groups turned away one after another (lit on the way, then as the
    ground has them), and back the other way round."""
    if FACES[key].get("depths"):
        return sink_palette(key, look, look, t), t >= SINK_DOWN + SINK_HOME // 2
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
    return edged(key, turn), swapped


BAND_FROM, BAND_WAY, BAND_WIDE = 0.76, 1.18, 0.08         # the phase the band comes in at, how far it goes, its half width: past the top edge to past the foot
BAND_STRONG = (92, 109)                                   # and how far the ground, and the time, go to the brightest group's colours, of 128 (Wake.mc's)


STEADY_UP, STEADY_DOWN = 0.18, 0.26                       # the parts of Sequins' round that gather speed, and lose it


def steady(x):
    """How far round a light is that gathers its speed, goes at one speed and loses it, `x` of the way through
    (Wake.steady). The owner, 2026-12-22, wanted Sequins on the watch as smooth as in the video, where the light
    goes round without a stop, once in five seconds: this one's speed between its ends is that, within a tenth or so."""
    v = 1.0 / (1.0 - (STEADY_UP + STEADY_DOWN) / 2)
    if x < STEADY_UP:
        u = x / STEADY_UP
        return v * STEADY_UP * u * u * u * (1.0 - u / 2)
    if x > 1.0 - STEADY_DOWN:
        u = (1.0 - x) / STEADY_DOWN
        return 1.0 - v * STEADY_DOWN * u * u * u * (1.0 - u / 2)
    return v * (x - STEADY_UP / 2)


def wake_palette(key, look, t):
    """The palette `t` ms into a wake's motion, as the watch has it (Wake.frame): every group in the colours
    of the group so far before it, once round over the whole of it, so it ends as it began. Sequins: the light
    goes round, and each sequin flashes as it passes. Weave: the folds go one fold across the cloth, drawn up
    a little on the way (swell), and the numerals' edges sway with them. Scales: the light at rest stays, and
    a band of it goes down the fish."""
    face = FACES[key]
    rest = palette(key, look)
    lasts = face["wake"]
    if t >= lasts:
        return rest
    g, n = groups(key)
    x = t / lasts
    if "band" in face:                                      # Scales: the face as it rests, and a band of light over it (Wake.band)
        def eased(a, b):
            u = min(max((x - a) / (b - a), 0.0), 1.0)
            return u * u * (3.0 - 2.0 * u)
        on = BAND_FROM + BAND_WAY * (0.65 * x + 0.35 * x * x * (3.0 - 2.0 * x))
        strong = eased(0.0, 0.16) * (1.0 - eased(0.80, 1.0))
        work = list(rest)
        for p in range(g):
            d = (p + 0.5) / g - on
            d = (d - np.floor(d + 0.5)) / BAND_WIDE
            k = strong * np.exp(-d * d)
            for z in (0, 1):
                for c in range(n):
                    work[1 + (z * g + p) * n + c] = mixed(rest[1 + (z * g + p) * n + c], rest[1 + (z * g + face["band"]) * n + c], int(k * BAND_STRONG[z] + 0.5))
        return work
    far = steady(x) if face.get("steady") else 0.55 * (x - np.sin(2 * np.pi * x) / (2 * np.pi)) + 0.45 * x * x * (3 - 2 * x)      # no start or stop to be seen in it
    swell = float(smooth(0.0, 0.30, x) * (1 - smooth(0.66, 1.0, x)))
    up = face.get("swell", 0.0) * swell
    work = list(rest)
    for p in range(g):
        at = p / g - far
        at = int(np.floor((at + up * np.sin(2 * np.pi * at)) * g * 128 + 0.5)) + 2 * g * 128
        i, k = (at >> 7) % g, at & 127
        for z in (0, 1):
            for c in range(n):
                work[1 + (z * g + p) * n + c] = mixed(rest[1 + (z * g + i) * n + c], rest[1 + (z * g + (i + 1) % g) * n + c], k)
    carried = []
    for q in range(EDGE_P if face.get("edges") else 0):
        at = (q + 0.5) / EDGE_P - far
        at = at + up * np.sin(2 * np.pi * (at - 0.5 / g))
        carried.append(int(np.floor(256 * swell * np.sin(2 * np.pi * at + 0.3) + 0.5)))
    return edged(key, work, carried)


# --- the apps ---------------------------------------------------------------

NOTE = "Generated by designs/gen_texture.py; regenerate, don't edit."
INSTALLED = "// Installed by designs/gen_texture.py from designs/texture/mc/%s; change it there, never in an app.\n"
TEMPLATES = ["TextureApp.mc", "TextureDelegate.mc", "TextureView.mc", "Wake.mc", "Sink.mc", "Looks.mc", "Rings.mc", "Sample.mc"]
# Lib.Look's looks: (string, the phone list's name, Lib.Look's number), in the order a hold steps through them
LOOK_NAMES = [("Yours", "Your colouring below", 0), ("Bright", "High visibility, orange", 1), ("BrightBlue", "High visibility, blue", 4),
              ("BrightGreen", "High visibility, green", 5), ("Low", "Low light", 2), ("Daily", "A new colouring each day", 3)]
# fmt and size: the look's name after a hold, a word sized for the wrist (TextureView.nameFonts);
# editor: whether the watch's own face editor has the face, where a frame is the face whole (TextureView.edited)
ANNOTATIONS = "aod;look;watchmenu;timing;motion;fmt;size;editor"
SHOTS = [("sample", "restshot", "12:38 at rest, as set"),
         ("sample-standby", "standbyshot", "12:38 in standby"),
         ("sample-flutter", "fluttershot", "12:38, part way through a flutter from the colouring it opens in to the next"),
         ("sample-alone", "aloneshot", "9:07 on a 12-hour watch, the hour alone, in the third colouring"),
         ("sample-turn", "turnshot", "12:40 in the colouring it opens in, its minutes' digits part way through turning from 12:39's")]
# A face with a motion at a wake has these too: three moments of it held still, and the motion over and over,
# for its frames and its log
WAKE_AT = (0.30, 0.50, 0.70)
WAKE_SHOTS = [(f"sample-wake{i + 1}", f"wakeshot{i + 1}", f"12:38, {round(x * 100)} hundredths into the motion at a wake") for i, x in enumerate(WAKE_AT)] + [
              ("sample-motion", "motionshot", "12:38 with the motion at a wake over and over")]
SINK_SHOTS = [("sample-motion", "motionshot", "a minute that changes every two seconds, 12:38 and 12:39 turn about")]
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
    g, n = face.get("groups") or (2, int(pins_book()["first"]) // 2)
    cats = np.repeat(np.arange(face["cats"]), face["levels"])
    figure = figure_of(free_of(key), face["levels"])(cats)
    assert 2 * g * n <= len(cats) and not figure[:g * n].any() and figure[g * n:2 * g * n].all(), key
    return g, n


def shots_of(key):
    face = FACES[key]
    return SHOTS + (WAKE_SHOTS if face.get("wake") else SINK_SHOTS if face.get("depths") else []) + list(face.get("shots", []))


def wake_pages(key):
    """Sample.mc's pages of a face's motion at a wake; none for a face that has none."""
    if FACES[key].get("depths"):
        return ("// and an eighth: -3, a minute that changes every two seconds, this one and the next turn about\n(:sample, :motionshot)\nmodule Sample {\n"
                "    const PAGE = [12, 38, false, false, -1, -1, -1, -3] as Array<Number or Boolean>;\n}\n")
    lasts = FACES[key].get("wake", 0)
    if not lasts:
        return ""
    rows = [(f"wakeshot{i + 1}", round(x * lasts)) for i, x in enumerate(WAKE_AT)] + [("motionshot", -2)]
    return "// and an eighth: ms into the motion at a wake (-2: over and over, as a wake has it)\n" + "".join(
        f"(:sample, :{tag})\nmodule Sample {{\n    const PAGE = [12, 38, false, false, -1, -1, -1, {at}] as Array<Number or Boolean>;\n}}\n" for tag, at in rows)


def fill(text, key):
    face = FACES[key]
    out = (text.replace("@NAME@", face["name"]).replace("@DESIGN@", str(face["design"])).replace("@SAYS@", face["says"])
           .replace("@FLUTTER_AT@", str(int(face.get("flutter_at", 0.55) * flutter_lasts(free_of(key)))))       # past halfway: a frame mid-change read as a glitch
           .replace("@TURN_AT@", str(face.get("turn_at", 560)))
           .replace("@VIEW@", face.get("view", "TextureView")).replace("@READS@", face.get("reads", ": no readings."))
           .replace("@WAKE_PAGES@\n", wake_pages(key)))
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
    // The motion at a wake (Wake.mc): how long it takes, ms (0: none); how far a fold is drawn up on its way, in
    // thousandths of a fold; and the classes after the groups' that are a numeral's edges, which sway (0: none)
    const WAKE = {face.get('wake', 0)};
    const SWELL = {round(1000 * face.get('swell', 0))};
    const EDGES = {face.get('edges', 0)};
    // 1 where the light goes round at one speed between a slow start and a slow stop (Wake.steady)
    const STEADY = {1 if face.get('steady') else 0};
    // The group the light is brightest at, on a face whose motion is a band of that light going over it (Wake.band); -1 on one whose light turns
    const BAND = {face.get('band', -1)};
    // The steps from a pin out to a pin home (Sink.mc), each a colouring's palette in lifts; 0 on a face whose changes go by the groups
    const DEPTHS = {face.get('depths', 0)};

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

    // Its flutter palettes{"; half of them, and the other half at look + PALETTES" if face.get("depths") else ""}
    function lifts(look as Number) as ResourceId {{
        switch (look) {{
{chr(10).join(f"            case {i + n * len(looks)}: return Rez.JsonData.{r}{i};" for n, r in enumerate("LM" if face.get("depths") else "L") for i in looks)}
        }}
        return Rez.JsonData.L0;
    }}
}}
"""


def describe(key):
    """A face's settings: strings [(id, text)], props [(comment, id, default)] (a number, or True or False
    for a switch), lists [(property, title, [(value, string)] or "boolean" for a switch, prompt or None)]
    for the phone app, menu [(title, property or None for the look, [strings], [values])] for the watch,
    styles [strings] for the editor, editor, more of the editor's own, and choices, more of the watch
    menu's module (Choices.mc). A face with more settings adds them (its "more")."""
    face = FACES[key]
    looks = [n for n, _ in face["looks"]]
    d = dict(strings=[], props=[], lists=[], menu=[], styles=[f"Colour{i}" for i in range(len(looks))], editor="", editor_note="",
             choices="")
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
    if face.get("motion"):
        # the owner, 2026-12-21, of the motion at a wake: "i think we'd want sequins to be optional, the animation,
        # probably the same for weave"
        d["strings"] += [("MotionTitle", face["motion"][0]), ("MotionPrompt", face["motion"][1]), ("MotionOn", "On"), ("MotionOff", "Off")]
        d["props"] += [("The pins going in and out for a change (Sink.mc): 1 on, 0 off" if face.get("depths") else "The motion as you raise your wrist (Wake.mc): 1 on, 0 off", "Motion", 1)]
        d["lists"] += [("Motion", "MotionTitle", [(1, "MotionOn"), (0, "MotionOff")], "MotionPrompt")]
        d["menu"] += [("MotionTitle", "Motion", ["MotionOn", "MotionOff"], [1, 0])]
    if face.get("more"):
        face["more"](d)
    d["editor_note"] = d["editor_note"].replace("@MORE@", "")
    return d


def choices_mc(key):
    face = FACES[key]
    rows = []
    d = describe(key)
    for title, prop, strings, values in d["menu"]:
        ids = ", ".join(f"Rez.Strings.{sid}" for sid in strings)
        switch = all(isinstance(v, bool) for v in values)        # a switch: the values are true and false
        shown = "[" + ", ".join(str(v).lower() for v in values) + "] as Array<Boolean>" if switch else f"{values} as Array<Number>"
        rows.append(f"            [load(Rez.Strings.{title}), {'null' if prop is None else chr(34) + prop + chr(34)}, "
                    f"strings([{ids}] as Array<ResourceId>), {shown}]")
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

{d["choices"]}    function load(id as ResourceId) as String {{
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
    def prop(comment, pid, default):
        kind, text = ("boolean", str(default).lower()) if isinstance(default, bool) else ("number", default)
        return f'    <!-- {comment} -->\n    <property id="{pid}" type="{kind}">{text}</property>\n'
    out["resources/settings/properties.xml"] = (
        HEAD.format("properties") + f"    <!-- {NOTE} -->\n" + "".join(prop(*p) for p in d["props"]) + "</properties>\n")
    rows = ""
    for prop, title, choices, prompt in d["lists"]:
        rows += f'    <setting propertyKey="@Properties.{prop}" title="@Strings.{title}"' + (f' prompt="@Strings.{prompt}"' if prompt else "") + '>\n'
        if choices == "boolean":                        # a switch: the phone app's settings have no button
            rows += '        <settingConfig type="boolean"/>\n    </setting>\n'
            continue
        rows += ('        <settingConfig type="list">\n'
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
        # Pins' eight in two halves: a record takes twice its room while it is loaded, and one of all eight was 21 KB of a
        # face's memory in the middle of a hold (the compiler says so too: "The serialized form ... is large")
        half = face["lifts"] // 2 if face.get("depths") else face["lifts"]
        for r, at in (("L", range(1, half + 1)), ("M", range(half + 1, face["lifts"] + 1))):
            if at:
                data.append(f'    <jsonData id="{r}{i}">[' + ",".join(numbers(palette(key, i, m)) for m in at) + "]</jsonData>")
    out["resources/jsondata/palettes.xml"] = (
        HEAD.format("resources") + f"    <!-- {NOTE} The classes' colours: the pictures' own (Canon), and for each\n"
        "         colouring, and after the colourings each look (high visibility in orange, blue and green, low light),\n"
        f"         the face at rest (R) and the palettes its flutter runs through (L{', and the second half of them, M' if face.get('depths') else ''}). -->\n" + "\n".join(data) + "\n</resources>\n")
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
    shots = shots_of(key)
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
    for name in ("TextureTests.mc", "PoolTests.mc"):
        out["tests/" + name] = (INSTALLED % name) + fill((MC / name).read_text(), key)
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
    if "--learn" in args:                                   # Pins' classes, after a change to its drawing or a colouring
        pins_learn()
        return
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
