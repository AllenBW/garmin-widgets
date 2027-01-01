#!/usr/bin/env python3
"""Make three faces whose time is made of light, water and lit rooms:

    leaflight  sunlight on a wall, past a branch that lives the year
    swash      the time drawn with a finger in black sand; a wave takes it
    stillup    a building at night; the rooms with a light on are the time

They are built as the Texture faces are (gen_texture.py, which this drives):
a picture's pixels are classes, the watch keeps one bitmap of them, and a
colouring or a motion is a palette handed to it. What each adds is a view of
its own (designs/opus/mc/: Leaf.mc, Wave.mc, Rooms.mc), and all three have a
colouring that goes with the day (Hours.mc): the low sun's, the high sun's
or the night's, by the watch's own sunrise and sunset.

    python -I designs/gen_opus.py                 # every face
    python -I designs/gen_opus.py swash --454     # one, at a width
    python -I designs/gen_opus.py --source        # the Monkey C and settings only
    python -I designs/gen_opus.py --preview DIR   # what the watch will show, from the same classes

The Monkey C is installed into each app: change it in designs/opus/mc/ (or
designs/texture/mc/), never in an app.
"""
import math
import re
import sys
from multiprocessing import get_context
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy import ndimage as ndi
from scipy.spatial import cKDTree

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))                                   # run with -I
import gen_opus_rooms as rooms                                  # noqa: E402
import gen_opus_sea as water                                    # noqa: E402
import gen_texture as base                                      # noqa: E402
from gen_texture import SS, POSITIONS, DIGITS, blur, down, grid, memo, noise, ramp, smooth   # noqa: E402

OWN = HERE / "opus" / "mc"
ANTONIO = HERE / "fonts" / "Antonio[wght].ttf"
KEYS = ["leaflight", "swash", "stillup"]


def bands(field, count):
    """A field cut into `count` bands with as many pixels in each."""
    rank = np.argsort(np.argsort(field, axis=None, kind="stable"), kind="stable").reshape(field.shape)
    return (rank * count // rank.size).astype(np.int32)


def boxes_of(w, cells, wide, high, gx, gy, out):
    """Each place's patch: its cell, half of each gap, and a margin on the outer sides."""
    b = {}
    for p, (x, y) in cells.items():
        ml = out if p in ("ht", "mt", "ha") else gx - gx // 2
        mr = out if p in ("hu", "mu", "ha") else gx // 2
        mt = out if p in ("ht", "hu", "ha") else gy - gy // 2
        mb = out if p in ("mt", "mu") else gy // 2
        b[p] = (x - ml, y - mt, x + wide + mr, y + high + mb)
    return b


# --- 1. Leaflight ------------------------------------------------------------
# The numerals are sunlight on a wall: a plain shape with a soft edge (the sun is a disc, so no shadow is hard),
# leaning as the light falls. The shade is lit by the sky, so it is blue, not brown. The branch is no part of this:
# it is a shadow the watch draws over the picture and turns in the breeze (branch).

LEAF_G, LEAF_L = 7, 16                   # the sweep's bands, and the levels of light in each
LEAN = 0.115                             # how far a numeral leans over its height


def leaf_layout(w):
    def make():
        cap = round(0.345 * w)
        lean = LEAN * cap
        f = ImageFont.truetype(str(ANTONIO), 1000)
        f.set_variation_by_axes([700])
        thin = ImageFont.truetype(str(ANTONIO), 1000)
        thin.set_variation_by_axes([100])

        def cut(font, d, stretch):
            b = font.getbbox(str(d))
            g = Image.new("L", (b[2] - b[0], b[3] - b[1]), 0)
            ImageDraw.Draw(g).text((-b[0], -b[1]), str(d), font=font, fill=255)
            zero = font.getbbox("0")
            k = cap * SS / (zero[3] - zero[1])
            g = g.resize((max(1, int(g.width * k * stretch)), max(1, int(g.height * k))), Image.LANCZOS)
            wide = Image.new("L", (int(g.width + lean * SS) + 2, g.height), 0)
            wide.paste(g, (0, 0))
            s = lean * SS / g.height                             # the top goes right: afternoon light
            return wide.transform(wide.size, Image.AFFINE, (1, s, -lean * SS, 0, 1, 0), Image.BICUBIC)
        glyphs = {d: cut(f, d, 1.21) for d in range(10)}
        rest = {d: cut(thin, d, 1.06) for d in range(10)}
        cell = -(-max(g.width for g in glyphs.values()) // SS)
        gx, gy, out = round(0.034 * w), round(0.052 * w), round(0.036 * w)
        left, top = (w - (2 * cell + gx)) // 2, (w - (2 * cap + gy)) // 2
        step = round(lean * (cap + gy) / cap / 2)                # the row under stands as far to the left as the light leans
        cells = dict(ht=(left + step, top), hu=(left + cell + gx + step, top), mt=(left - step, top + cap + gy),
                     mu=(left + cell + gx - step, top + cap + gy), ha=((w - cell) // 2 + step, top))
        return dict(cap=cap, cell=cell, cells=cells, boxes=boxes_of(w, cells, cell, cap, gx, gy, out), glyphs=glyphs, rest=rest)
    return memo(("layout", "leaflight", w), make)


def pasted(w, digits, which):
    lay = base.layout(w)
    m = Image.new("L", (w * SS, w * SS), 0)
    for p, d in digits.items():
        g = lay[which][d]
        x, y = lay["cells"][p]
        m.paste(g, (x * SS + (lay["cell"] * SS - g.width) // 2, (y + lay["cap"]) * SS - g.height), g)
    return np.asarray(m, dtype=np.float32) / 255.0


def leaf_mask(w, digits):
    return pasted(w, digits, "glyphs")


def leaf_ch(w, m):
    k = w / 454.0

    def geometry():
        rng = np.random.default_rng(31)
        X, Y = grid(w)
        x, y = X / w, Y / w
        trowel = noise(rng, w, (9, 26))                                         # how the plaster was laid on
        grain = noise(rng, w, 0.7)
        fall = np.exp(-(((x - 0.44) / 0.46) ** 2 + ((y - 0.46) / 0.50) ** 2))   # the light in the room is round the time
        wall = 0.20 + 0.40 * fall + 0.045 * trowel + 0.022 * grain
        shade = noise(rng, w, 13) * 0.035 + noise(rng, w, 5) * 0.012            # the sweep's front is dappled, not a line
        return dict(wall=wall, beam=0.90 + 0.05 * fall + 0.020 * trowel + 0.008 * grain, band=bands(0.86 * x + 0.36 * y + shade, LEAF_G))

    g = memo(("leaflight", w), geometry)
    cover = blur(m, w, 0.85)
    glow = blur(m, w, 4.2) * (1 - m)
    figure = cover > 0.10
    lum = np.where(figure, g["beam"] * smooth(0.02, 0.92, cover), g["wall"] + 0.36 * glow)
    return down(w, figure * LEAF_G + g["band"], np.clip(lum, 0, 0.999))


def leaf_pal(look, mode, v):
    out = np.zeros((2 * LEAF_G, len(v), 3), np.float32)
    wall, beam = ramp(look["wall"], v), ramp([(0, look["wall"][2][1])] + look["beam"], v)
    if mode:                                                    # half in shade: a leaf is passing
        beam = beam * 0.45 + ramp(look["wall"], v * 0.6) * 0.55
    out[:LEAF_G], out[LEAF_G:] = wall, beam
    return out


def leaf_rest(w, digits):
    """The blind closed to a crack: the thinnest cut of the numerals, thinned again."""
    deep = ndi.distance_transform_edt(pasted(w, digits, "rest") > 0.5) / (SS * w / 454.0)
    return smooth(2.95, 3.60, deep)


# The branch, by month in the north: how many leaves, how large, and what else is on it
YEAR = {1: (0, 0, ""), 2: (0, 0, "bud"), 3: (0, 0, "blossom"), 4: (6, 0.42, "blossom"), 5: (7, 0.74, ""), 6: (8, 0.98, ""),
        7: (8, 1.04, "berry"), 8: (3, 1.10, "fruit"), 9: (3, 1.04, "ripe"), 10: (5, 0.98, "fall"), 11: (3, 0.95, "fall"), 12: (1, 0.92, "")}
TWIG = [(1.12, 0.02), (1.015, 0.170), (0.942, 0.300), (0.892, 0.440), (0.866, 0.585), (0.872, 0.730)]
# a leaf: where on the twig, which way it points (radians, clockwise from the right), how long, whether it hangs far from the wall
SPRIG = [(0.98, 1.95, 0.24, 0), (0.60, 2.62, 0.255, 0), (0.80, 2.30, 0.24, 0), (0.42, 2.95, 0.225, 1), (0.72, 0.95, 0.20, 1), (0.52, 0.72, 0.19, 1),
         (0.30, 2.72, 0.19, 0), (0.90, 1.20, 0.18, 1)]
SHOOTS = [(0.36, 2.80, 0.17), (0.55, 0.85, 0.12), (0.66, 2.55, 0.15), (0.80, 1.05, 0.10), (0.90, 2.30, 0.12)]
SHADE = (0, 0, 0)                        # what light it leaves is the wall's own colour (a blue black came out blotchy, packed yuv: the simulator, 2026-12-22)
SPAN = (0.53, 0.08, 1.09, 1.0)           # the picture's box, of the screen (the watch turns it about HANG)
HANG = (1.045, 0.170)


def curve(p, k=18):
    p = np.array(p, float)
    closed = np.allclose(p[0], p[-1])
    q = np.vstack([p[-2], p, p[1]]) if closed else np.vstack([2 * p[0] - p[1], p, 2 * p[-1] - p[-2]])
    out = []
    for i in range(len(p) - 1):
        a, b, c, d = q[i:i + 4]
        for t in np.linspace(0, 1, k, endpoint=False):
            out.append(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
    return np.array(out + [p[-1]])


def leaf(d, N, x, y, th, length, fat=0.27, bend=0.18):
    """One leaf from its stalk: a midrib that bends, widest a third of the way, drawn to a point."""
    q = np.linspace(0, 1, 40)
    wide = fat * np.sin(np.pi * q ** 0.72) ** 0.92 * (1 - 0.12 * q)
    k = np.hypot(1, 2 * bend * q)
    nx, ny = -2 * bend * q / k, 1 / k
    u = np.r_[q + nx * wide, (q - nx * wide)[::-1]]
    v = np.r_[bend * q * q + ny * wide, (bend * q * q - ny * wide)[::-1]]
    c, s = math.cos(th), math.sin(th)
    x1, y1 = x + 0.12 * length * c, y + 0.12 * length * s
    d.line([(x * N, y * N), (x1 * N, y1 * N)], fill=255, width=max(1, int(0.005 * N)))
    d.polygon([((x1 + length * (i * c - j * s)) * N, (y1 + length * (i * s + j * c)) * N) for i, j in zip(u, v)], fill=255)


def branch(w, month):
    """The branch's shadow in a month, as how much light it stops (0 to 1) over SPAN."""
    N = w * SS
    pad = N // 4                                                 # drawn past the screen's edge, so a turn uncovers nothing cut
    near, far = Image.new("L", (N + pad, N + pad)), Image.new("L", (N + pad, N + pad))
    dn, df = ImageDraw.Draw(near), ImageDraw.Draw(far)
    count, size, also = YEAR[month]
    c = curve(TWIG)

    def on(t):
        return c[min(len(c) - 1, int((0.18 + 0.82 * t) * (len(c) - 1)))]

    def dot(d, x, y, rx, ry=None):
        ry = ry or rx
        d.ellipse([(x - rx) * N, (y - ry) * N, (x + rx) * N, (y + ry) * N], fill=255)
    for i in range(len(c) - 1):
        dn.line([tuple(c[i] * N), tuple(c[i + 1] * N)], fill=255, width=max(1, int((0.0145 - 0.0095 * i / len(c)) * N)))
    for n, (t, th, length) in enumerate(SHOOTS):
        x, y = on(t)
        q = [(x + length * u * math.cos(th + 0.4 * u), y + length * u * math.sin(th + 0.4 * u)) for u in np.linspace(0, 1, 9)]
        if count < 7 and also not in ("fruit", "ripe"):                                            # the shoots show once there is room between the leaves
            dn.line([(a * N, b * N) for a, b in q], fill=255, width=max(1, int(0.0050 * N)))
            if also == "blossom":
                for j in (4, 8):
                    for a in range(5):                           # five petals
                        dot(dn, q[j][0] + 0.0115 * math.cos(a * 1.257 + n), q[j][1] + 0.0115 * math.sin(a * 1.257 + n), 0.0088)
            elif not also or also in ("bud", "fall"):
                r = 0.0082 if also == "bud" else 0.0048
                for j in (4, 8):
                    dot(dn, q[j][0], q[j][1], r, r * 1.5)
    for i in range(count):
        t, th, length, soft = SPRIG[i]
        x, y = on(t)
        droop = {9: 0.05, 10: 0.10, 11: 0.16, 12: 0.18}.get(month, 0.0)
        leaf(df if soft else dn, N, x, y, th + (droop if th < 1.57 else -droop), length * size, 0.27 if month < 10 else 0.225, 0.18 if i % 2 else -0.16)
    if also == "berry":
        for t, dx in ((0.46, -0.035), (0.50, -0.012), (0.86, 0.030), (0.90, 0.055)):
            x, y = on(t)
            dn.line([(x * N, y * N), ((x + dx) * N, (y + 0.062) * N)], fill=255, width=max(1, int(0.0036 * N)))
            dot(dn, x + dx, y + 0.070, 0.0125)
    if also in ("fruit", "ripe"):                                # plums, small in August and full in September, with the leaves thinner round them
        for t, dx, r in ((0.34, 0.012, 0.030), (0.60, 0.040, 0.034), (0.50, -0.050, 0.028)):
            r *= 1.0 if month == 8 else 1.32
            x, y = on(t)
            dn.line([(x * N, y * N), ((x + dx) * N, (y + 0.05) * N)], fill=255, width=max(1, int(0.0050 * N)))
            dot(dn, x + dx, y + 0.05 + r, r, r * 1.10)
    if also == "fall":                                           # one on its way down
        x, y, th = (0.70, 0.90, 0.5) if month == 10 else (0.60, 0.80, 1.0)
        leaf(df, N, x, y, th, 0.13, 0.23, 0.28)
    a = ndi.gaussian_filter(np.asarray(near, np.float32) / 255, 0.0026 * N) * 0.42
    b = ndi.gaussian_filter(np.asarray(far, np.float32) / 255, 0.0105 * N) * 0.32
    stop = 1 - (1 - a) * (1 - b)
    m = stop.shape[0] // SS
    stop = stop[:m * SS, :m * SS].reshape(m, SS, m, SS).mean((1, 3))
    x0, y0, x1, y1 = (round(v * w) for v in SPAN)
    return stop[y0:y1, x0:x1]


def grained(a, seed):
    """An alpha 0 to 1 as the watch keeps it, in sixteen steps, each pixel to one of the two nearest: as plain steps a soft
    edge was rings (seen in the simulator, 2026-12-23)."""
    return np.clip(np.floor(a * 15 + np.random.default_rng(seed).random(a.shape)), 0, 15) * 17


def branch_picture(w, month):
    a = branch(w, month)
    im = np.zeros(a.shape + (4,), np.uint8)
    im[..., :3] = SHADE
    im[..., 3] = np.where(a > 0.012, grained(a, month), 0)
    return Image.fromarray(im, "RGBA")


# --- 2. Swash ----------------------------------------------------------------
# Black sand, and the numerals a finger drew in it, which hold water and so the sky's colour. A pixel's band is when
# the wave reaches it, so the wave is the palette run along the bands; the foam's lace is in the bands' edges.

WAVE_G, WAVE_L = 10, 12
SHORE = 0.050                            # the sea at rest, of the screen

STROKES = {
    "0": [[(.50, 0), (.17, .15), (.04, .50), (.17, .85), (.50, 1), (.83, .85), (.96, .50), (.83, .15), (.50, 0)]],
    "1": [[(.20, .22), (.40, .11), (.56, 0)], [(.56, 0), (.56, .5), (.56, 1)]],
    "2": [[(.08, .24), (.24, .05), (.54, -.01), (.86, .14), (.82, .40), (.46, .72), (.05, .99)], [(.05, .99), (.5, .975), (.97, .985)]],
    "3": [[(.10, .10), (.45, -.01), (.84, .13), (.76, .37), (.38, .46)], [(.38, .46), (.80, .53), (.94, .77), (.64, 1), (.28, 1), (.03, .86)]],
    "4": [[(.62, 0), (.32, .36), (.03, .68)], [(.03, .68), (.5, .675), (.98, .67)], [(.74, .34), (.73, .7), (.72, 1)]],
    "5": [[(.90, .0), (.5, .005), (.20, .01)], [(.20, .01), (.16, .24), (.12, .45)], [(.12, .45), (.45, .36), (.82, .46), (.95, .70), (.72, .95), (.36, 1), (.03, .88)]],
    "6": [[(.80, .02), (.40, .2), (.10, .55), (.13, .85), (.46, 1), (.82, .9), (.90, .68), (.66, .48), (.34, .52), (.13, .72)]],
    "7": [[(.04, .015), (.5, .01), (.95, .01)], [(.95, .01), (.62, .45), (.40, 1)]],
    "8": [[(.5, .46), (.16, .28), (.24, .06), (.5, 0), (.77, .06), (.83, .27), (.5, .46), (.10, .70), (.14, .93), (.5, 1), (.87, .92), (.90, .70), (.5, .46)]],
    "9": [[(.86, .3), (.65, .5), (.32, .5), (.10, .3), (.2, .07), (.5, 0), (.8, .08), (.89, .32), (.82, .65), (.55, 1)]],
}
FINGER = 0.0265                          # half a stroke, of the width


def swash_layout(w):
    def make():
        cap, cell = round(0.292 * w), round(0.212 * w)           # the stroke's middle line
        gx, gy, out = round(0.096 * w), round(0.098 * w), round(0.058 * w)
        left, top = (w - (2 * cell + gx)) // 2, (w - (2 * cap + gy)) // 2 - round(0.012 * w)
        cells = dict(ht=(left, top), hu=(left + cell + gx, top), mt=(left, top + cap + gy), mu=(left + cell + gx, top + cap + gy),
                     ha=((w - cell) // 2, top))
        return dict(cap=cap, cell=cell, cells=cells, boxes=boxes_of(w, cells, cell, cap, gx, gy, out))
    return memo(("layout", "swash", w), make)


def swash_mask(w, digits):
    """How far from the finger's path each point is, in half strokes: under 1 is in the groove."""
    lay = base.layout(w)
    n = w * SS
    im = Image.new("L", (n, n), 255)
    d = ImageDraw.Draw(im)
    for p, q in digits.items():
        x, y = lay["cells"][p]
        for st in STROKES[str(q)]:
            c = curve(st)
            px, py = (x + c[:, 0] * lay["cell"]) * SS, (y + c[:, 1] * lay["cap"] - (c[:, 0] - 0.5) * 0.045 * lay["cap"]) * SS
            d.line(list(zip(px, py)), fill=0, width=SS)
    if not digits:
        return np.full((n, n), 99.0, np.float32)
    return (ndi.distance_transform_edt(np.asarray(im) > 128) / (FINGER * n)).astype(np.float32)


def swash_ch(w, dist):
    k = w / 454.0
    if dist.min() == 1 and dist.max() == 1:                      # the whole screen in the time's own state (the readings')
        dist = np.zeros_like(dist)

    def geometry():
        rng = np.random.default_rng(41)
        X, Y = grid(w)
        x, y = X / w, Y / w
        # the wave comes up from the lower right in lobes, as a spent wave does
        reach = y + 0.13 * (x - 0.5) + 0.013 * noise(rng, w, 34) + 0.006 * noise(rng, w, 11) + 0.0016 * noise(rng, w, 2)
        edge = np.sort(reach[np.hypot(x - 0.5, y - 0.5) < 0.5])
        line = edge[int(len(edge) * (1 - SHORE))]                # the water's edge at rest
        cuts = np.linspace(0, float((line - edge).max()), WAVE_G + 1)[1:-1]
        # a band goes over into the next by grains, so neither the wet nor the sky's colour in a numeral has an edge
        band = np.searchsorted(cuts, line - reach + (cuts[1] - cuts[0]) * np.clip(0.30 * noise(rng, w, 0.45), -0.75, 0.75)).astype(np.int32)
        base.memo(("swash cuts", w), lambda: [float(c) for c in cuts])
        return dict(wob=0.030 * noise(rng, w, 7), grain=noise(rng, w, 0.8), damp=noise(rng, w, 16),
                    ripple=np.sin((y + 0.22 * x + 0.010 * noise(rng, w, 40)) * 2 * np.pi / 0.043), band=band)

    g = memo(("swash", w), geometry)
    d = dist + g["wob"]
    # the light comes from the upper left: the groove's near wall is in shade, the ridge the finger pushed up is lit on that side
    height = -smooth(1.18, 0.35, d) + 0.42 * np.exp(-((d - 1.38) / 0.24) ** 2)
    gy, gx = np.gradient(blur(height, w, 0.9), 1.0 / (SS * k))
    slope = -(gx * 0.62 + gy * 0.78)
    figure = d < 0.98
    sand = 0.34 + 0.055 * g["grain"] + 0.045 * g["damp"] + 0.050 * g["ripple"] - 2.3 * slope + np.where(g["grain"] > 3.0, 0.5, 0)
    shaded = blur(height, w, 0.4)
    water = 0.86 - 0.46 * smooth(-0.55, 0.0, ndi.shift(shaded, (3.4 * SS * k, 3.0 * SS * k), order=1, mode="nearest")) + 0.05 * g["damp"] + 0.012 * g["grain"]
    return down(w, figure * WAVE_G + g["band"], np.clip(np.where(figure, water, sand), 0, 0.999))


def swash_pal(look, mode, v):
    """At rest; wet, as the water leaves it (1): the sand dark with the sky in it, and the numerals brimming; and under
    clear water (2): the sand darker, with the deep's own colour, and the numerals lighter, so they are as plain there."""
    out = np.zeros((2 * WAVE_G, len(v), 3), np.float32)
    for b in range(WAVE_G):
        up = b / (WAVE_G - 1.0)                                  # 0 at the sea, 1 at the top
        sand, sky = ramp(look["sand"], v), ramp([(0, look["low"][0]), (1, look["low"][1])], np.full(len(v), up))
        water = sky * (0.42 + 0.62 * v[:, None])
        if mode == 2:
            deep, body, foam = (np.array(c, np.float32) / 255 for c in look["sea"])
            out[b] = sand * 0.16 + (deep * 0.66 + body * 0.24) * (0.42 + 0.95 * v[:, None])
            out[WAVE_G + b] = np.clip(water * 0.86 + foam * (0.10 + 0.42 * v[:, None]), 0, 1)
            continue
        out[b] = sand if mode == 0 else sand * 0.46 + np.array(look["sea"][1], np.float32) / 255 * (0.10 + 0.16 * v[:, None])
        out[WAVE_G + b] = water if mode == 0 else np.clip(water * 1.12, 0, 1)
    return out


def swash_rest(w, digits):
    """The line the finger drew."""
    return smooth(0.28, 0.08, swash_mask(w, digits)) if digits else np.zeros((w * SS, w * SS), np.float32)


# --- 3. Still Up ---------------------------------------------------------------
# Seven windows across and eleven floors, the time's; more of the building round them. Three by five windows make a
# numeral, and nothing else is lit. A room's lot is the colour of its light, and when it goes on and off.

ROOM_G, ROOM_L, WALL = 6, 16, 2
CELL = (0.0935, 0.0680)

WINDOW = (0.0838, 0.0585)
BITS = {0: "111101101101111", 1: "010110010010010", 2: "111001111100111", 3: "111001111001111", 4: "101101111001001",
        5: "111100111001111", 6: "111100111101111", 7: "111001001001001", 8: "111101111101111", 9: "111101111001111"}


def rooms_at(w):
    """The windows' cells at a width, whole pixels: column c from X[c], floor r from Y[r] (0 to 7 and 0 to 11 are the time's)."""
    cw, ch = CELL[0] * w, CELL[1] * w
    xs = {c: math.floor(w / 2 + (c - 3.5) * cw + 0.5) for c in range(-3, 12)}
    ys = {r: math.floor(w / 2 + (r - 5.5) * ch + 0.5) for r in range(-4, 17)}
    return xs, ys


def stillup_layout(w):
    def make():
        xs, ys = rooms_at(w)
        cols = dict(ht=(0, 0), hu=(4, 0), mt=(0, 6), mu=(4, 6), ha=(2, 0))
        cells = {p: (xs[c], ys[r]) for p, (c, r) in cols.items()}
        boxes = {p: (xs[c], ys[r], xs[c + 3], ys[r + 5]) for p, (c, r) in cols.items()}
        return dict(cells=cells, boxes=boxes, cols=cols, cap=ys[5] - ys[0], cell=xs[3] - xs[0])
    return memo(("layout", "stillup", w), make)


def stillup_mask(w, digits):
    """1 over the cells whose rooms are lit."""
    xs, ys = rooms_at(w)
    m = np.zeros((w * SS, w * SS), np.float32)
    for p, d in digits.items():
        c0, r0 = base.layout(w)["cols"][p]
        for i, bit in enumerate(BITS[d]):
            if bit == "1":
                c, r = c0 + i % 3, r0 + i // 3
                m[ys[r] * SS:ys[r + 1] * SS, xs[c] * SS:xs[c + 1] * SS] = 1
    return m


def lot_of(c, r):
    return (c * 5 + r * 7 + (c * r) % 3 + (c // 2)) % ROOM_G


def pane(w, c, r):
    """A window's glass on the screen, whole pixels: its left and top, and how wide and high (Rooms.mc has the same sums)."""
    xs, ys = rooms_at(w)
    ww, wh = round(WINDOW[0] * w), round((WINDOW[1] if r != 5 else 0.030) * w)
    return xs[c] + (xs[c + 1] - xs[c] - ww) // 2, ys[r] + (ys[r + 1] - ys[r] - wh) // 2, ww, wh


def bars(view, c, r, k):
    """The window's own bars, over whatever is in the room: one down, one across, both or none."""
    high, wide = view.shape
    b = max(1, round(k * SS))
    kind = (c * 3 + r * 5 + c * r) % 4
    if kind in (0, 2):
        view[:, wide // 2 - b // 2:wide // 2 - b // 2 + b] *= 0.45
    if kind in (1, 2):
        at = round(0.30 * high)
        view[at:at + b] *= 0.45
    return view


def lived_in(w, c, r, f=0.0, kind=None):
    """A lit room behind its window as drawn, its light 0 to 1 (or what is going on in it, `kind`)."""
    _, _, ww, wh = pane(w, c, r)
    lit = rooms.drawn(kind or rooms.scene(c, r), ww * SS, wh * SS, f)
    lit = np.where(lit > 0.5, 1 - (1 - lit) * 0.72, lit)         # the room's light kept up, what is in it dark
    grain = np.random.default_rng(c * 31 + r).normal(0, 0.9 / ROOM_L, lit.shape)                    # its few levels run into each other
    return bars(np.clip(lit * 1.03 + grain, 0, 1), c, r, w / 454.0)


def glass_of(w, c, r):
    """A window with nobody in: the sky in the glass, a blind or a curtain in some, and in the dark behind it, just, the
    room as it is."""
    _, _, ww, wh = pane(w, c, r)
    g = np.random.default_rng(900 + r * 37 + c * 101)
    yy, xx = np.mgrid[0:wh * SS, 0:ww * SS] / (wh * SS)
    glass = 0.30 + g.uniform(0.0, 0.36) * smooth(0.5, 0.0, np.abs(xx + yy * g.uniform(0.4, 0.9) - g.uniform(0.2, 1.7))) - g.uniform(0.02, 0.16) * yy
    if rooms.scene(c, r):
        glass += 0.17 * (rooms.drawn(rooms.scene(c, r), ww * SS, wh * SS) - 0.75)
    kind = g.integers(5)
    if kind == 0:                                                # a blind, down as far as it is
        glass[:int(g.uniform(0.2, 0.85) * wh * SS)] += g.uniform(0.08, 0.17)
    elif kind == 1:                                              # curtains, open by so much
        glass += 0.12 * (np.abs(xx / xx.max() - 0.5) > g.uniform(0.18, 0.40)) * (1 + 0.5 * np.sin(xx * 34))
    elif kind == 2:                                              # slats
        glass += 0.09 * (np.sin(yy * 2 * np.pi * 6) > 0) * (yy < g.uniform(0.4, 1.1))
    return bars(np.clip(glass, 0.02, 0.98), c, r, w / 454.0)


def stillup_ch(w, m):
    k = w / 454.0

    def geometry():
        rng = np.random.default_rng(51)
        n = w * SS
        X, Y = grid(w)
        xs, ys = rooms_at(w)
        wall = 0.44 + 0.05 * noise(rng, w, 0.9) + 0.06 * noise(rng, w, 24) + 0.20 * (0.5 - Y / w) + 0.12 * (0.5 - X / w)
        lit, dark = np.zeros((n, n), np.float32), np.zeros((n, n), np.float32)
        panes, lot = np.zeros((n, n), bool), np.zeros((n, n), np.int32)
        for r in range(-3, 14):
            sill = ys[r] * SS
            wall[sill:sill + round(1.3 * SS * k)] += 0.07          # a course at each floor
            for c in range(-3, 10):
                x0, x1, y0, y1 = xs[c] * SS, xs[c + 1] * SS, ys[r] * SS, ys[r + 1] * SS
                lot[max(y0, 0):max(y1, 0), max(x0, 0):max(x1, 0)] = lot_of(c, r)
                px, py, ww, wh = (v * SS for v in pane(w, c, r))
                if px + ww <= 0 or py + wh <= 0 or px >= n or py >= n:
                    continue
                f = round(1.5 * SS * k)
                wall[max(py - f, 0):py + wh + f, max(px - f, 0):px + ww + f] = 0.10     # the frame
                wall[py + wh + f:py + wh + 2 * f + SS, max(px - 2 * f, 0):px + ww + 2 * f] = 0.62      # and the sill, which catches the light
                seen = (slice(max(py, 0), min(py + wh, n)), slice(max(px, 0), min(px + ww, n)))
                part = (slice(max(-py, 0), min(wh, n - py)), slice(max(-px, 0), min(ww, n - px)))
                if rooms.scene(c, r):
                    lit[seen] = lived_in(w, c, r)[part]
                dark[seen] = glass_of(w, c, r)[part]
                panes[seen] = True
        return dict(wall=wall, lit=lit, dark=dark, pane=panes, lot=lot)

    g = memo(("stillup", w), geometry)
    on = (m > 0.5) & g["pane"]
    if m.min() == 1:                                             # the whole screen in the time's own state (the readings'): one even light
        return down(w, np.full(m.shape, ROOM_G, np.int32), np.clip(0.86 + 0.05 * noise(np.random.default_rng(5), w, 1.2), 0, 0.99))
    glow = blur((m > 0.5) * g["lit"], w, 3.0) * (m > 0.5)       # on the lit rooms' own frames alone: nothing of it reaches the next patch
    cat = np.where(on, ROOM_G + g["lot"], np.where(g["pane"], g["lot"], 2 * ROOM_G + (glow > 0.16)))
    lum = np.where(on, g["lit"], np.where(g["pane"], g["dark"], np.where(glow > 0.16, 0.15 + 1.1 * glow, g["wall"])))
    return down(w, cat, np.clip(lum, 0, 0.999))


def lively(w):
    """Each window that moves: (column, floor, its pictures one under another, as classes)."""
    out = []
    for c, r in rooms.moving():
        x, y, ww, wh = pane(w, c, r)
        for a, b in ((x, y), (x + ww, y), (x, y + wh), (x + ww, y + wh)):
            assert math.hypot(a - w / 2, b - w / 2) < w / 2 - 1, f"at {w} the room at {c}, {r} is cut by the screen's edge"
        rows = []
        for i in range(rooms.FRAMES):
            lum = np.clip(lived_in(w, c, r, i / rooms.FRAMES), 0, 0.999).reshape(wh, SS, ww, SS).mean((1, 3))
            rows.append(1 + (ROOM_G + lot_of(c, r)) * ROOM_L + np.clip((lum * ROOM_L).astype(int), 0, ROOM_L - 1))
        out.append((c, r, np.concatenate(rows).astype(np.uint8)))
    return out


LAMP = 0.50                              # a night owl's lamp, of a lit room's light: a window that is not the time's


def owls(w, ground):
    """Each night owl's window: (column, floor, its visit's pictures one under another, and the window dark again)."""
    out = []
    for (c, r), kind in rooms.OWLS.items():
        x, y, ww, wh = pane(w, c, r)
        rows = []
        for i in range(rooms.VISIT):
            up = 0.6 if i in (0, rooms.VISIT - 1) else 1.0       # the lamp comes up and goes down
            lum = np.clip(lived_in(w, c, r, i / (rooms.VISIT - 1), kind), 0, 0.999).reshape(wh, SS, ww, SS).mean((1, 3))
            rows.append(1 + (ROOM_G + lot_of(c, r)) * ROOM_L + np.clip((lum * LAMP * up * ROOM_L).astype(int), 0, ROOM_L - 1))
        rows.append(ground[y:y + wh, x:x + ww])
        out.append((c, r, np.concatenate(rows).astype(np.uint8)))
    return out


def stillup_pal(look, mode, v):
    out = np.zeros((2 * ROOM_G + WALL, len(v), 3), np.float32)
    for i in range(ROOM_G):
        out[i] = ramp(look["glass"], v)
        light = look["lights"][i]
        dim = tuple(int(q * 0.16) for q in light)
        out[ROOM_G + i] = ramp([(0, dim), (0.45, tuple(int(q * 0.52) for q in light)), (0.92, light), (1, tuple(int(q + (255 - q) * 0.35) for q in light))], v)
        if mode:                                                 # its light off
            out[ROOM_G + i] = ramp(look["glass"], v * 0.5)
    out[2 * ROOM_G] = ramp(look["wall"], v)
    mean = np.mean(look["lights"], 0)
    warm = ramp([(0, look["wall"][0][1]), (1, tuple(int(q) for q in 0.62 * mean + 0.2 * np.array(look["wall"][-1][1])))], v)
    out[2 * ROOM_G + 1] = warm if not mode else ramp(look["wall"], v * 0.5)
    return out


JOIN = 0.0072                            # how thick the line between two is, of the screen


def stillup_rest(w, digits):
    """The curtains are drawn: a small light in the middle of each window, and a line of it to the next that is lit, so
    that a digit is its strokes and not its dots."""
    xs, ys = rooms_at(w)
    m = np.zeros((w * SS, w * SS), np.float32)
    for p, d in digits.items():
        c0, r0 = base.layout(w)["cols"][p]
        mid = {i: ((xs[c0 + i % 3] + xs[c0 + i % 3 + 1]) / 2, (ys[r0 + i // 3] + ys[r0 + i // 3 + 1]) / 2) for i, bit in enumerate(BITS[d]) if bit == "1"}
        t = JOIN * w / 2
        for i, (x, y) in mid.items():
            for j in ([i + 1] if i % 3 < 2 else []) + [i + 3]:
                if j in mid:
                    m[int((y - t) * SS):int((mid[j][1] + t) * SS), int((x - t) * SS):int((mid[j][0] + t) * SS)] = 1
        for i, bit in enumerate(BITS[d]):
            if bit == "1":
                c, r = c0 + i % 3, r0 + i // 3
                x, y = (xs[c] + xs[c + 1]) / 2, (ys[r] + ys[r + 1]) / 2
                a, b = 0.0122 * w, 0.0092 * w
                m[int((y - b) * SS):int((y + b) * SS), int((x - a) * SS):int((x + a) * SS)] = 1
    return m


# --- a new minute's digit in a wake's first frame ----------------------------------
# Its picture takes the watch some 300 ms to fetch after a sleep, so the first frame draws it as standby would show it, as
# lines: the middle of standby's strokes, of a table (Face.BONES).

def thinned(m):
    """A shape worn down to the line along its middle (Zhang and Suen)."""
    a = np.pad(m.astype(np.uint8), 1)
    while True:
        gone = 0
        for odd in (0, 1):
            n = [np.roll(a, s, (0, 1)) for s in ((1, 0), (1, -1), (0, -1), (-1, -1), (-1, 0), (-1, 1), (0, 1), (1, 1))]
            around = sum(x.astype(int) for x in n)
            turns = sum(((n[i] == 0) & (n[(i + 1) % 8] == 1)).astype(int) for i in range(8))
            a1, b1 = (n[0] * n[2] * n[4], n[2] * n[4] * n[6]) if not odd else (n[0] * n[2] * n[6], n[0] * n[4] * n[6])
            off = (a == 1) & (around >= 2) & (around <= 6) & (turns == 1) & (a1 == 0) & (b1 == 0)
            gone += int(off.sum())
            a[off] = 0
        if not gone:
            return a[1:-1, 1:-1]


def simpler(p, by):
    """A line of points with those left out that are within `by` of the line without them."""
    a, b = p[0], p[-1]
    if len(p) < 3:
        return [a, b]
    d = b - a
    n = np.hypot(*d)
    off = np.abs(d[0] * (p[:, 1] - a[1]) - d[1] * (p[:, 0] - a[0])) / n if n > 1e-9 else np.hypot(*(p - a).T)
    i = int(off.argmax())
    return [a, b] if off[i] <= by else simpler(p[:i + 1], by)[:-1] + simpler(p[i:], by)


def walks(line):
    """The lines of a one pixel drawing, each from an end or a fork to the next, and rings."""
    left = {(x, y) for y, x in zip(*np.nonzero(line))}
    near = lambda q: [(q[0] + i, q[1] + j) for i, j in ((1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (1, -1), (-1, 1), (-1, -1)) if (q[0] + i, q[1] + j) in left]
    ends = {q: len(near(q)) for q in left}
    out = []
    while left:
        start = min(left, key=lambda q: (len(near(q)) != 1, ends[q] <= 2, q))
        path = [start]
        left.discard(start)
        while near(path[-1]):
            q = min(near(path[-1]), key=lambda n: abs(n[0] - path[-1][0]) + abs(n[1] - path[-1][1]))
            path.append(q)
            left.discard(q)
        out.append(path)
    return out


def bones(key):
    """Each digit's lines, in thousandths of the screen's width from its cell's corner, and how thick they are."""
    wear(key)
    lay, w = base.layout(454), 454
    out = []
    for d in range(10):
        if key == "swash":
            some = []
            for st in STROKES[str(d)]:
                c = curve(st)
                some.append(np.stack([c[:, 0] * lay["cell"], c[:, 1] * lay["cap"] - (c[:, 0] - 0.5) * 0.045 * lay["cap"]], 1) / w * 1000)
        elif key == "stillup":
            on, some = [b == "1" for b in BITS[d]], []
            mid = lambda i: np.array([(i % 3 + 0.5) * CELL[0], (i // 3 + 0.5) * CELL[1]]) * 1000
            for run in [[r * 3 + c for c in range(3)] for r in range(5)] + [[r * 3 + c for r in range(5)] for c in range(3)]:
                part = []
                for i in run + [None]:
                    if i is not None and on[i]:
                        part.append(i)
                    else:
                        if len(part) > 1:
                            some.append(np.array([mid(part[0]), mid(part[-1])]))
                        part = []
            some += [np.array([mid(i)]) for i in range(15) if on[i]]
        else:
            x, y = lay["cells"]["mu"]
            m = base.FACES[key]["rest"](w, {"mu": d})[y * SS:(y + lay["cap"]) * SS, x * SS:(x + lay["cell"]) * SS] > 0.5
            some = []
            for path in walks(thinned(m)):
                p = np.array(path, float)
                if len(p) >= 6 * SS:
                    if np.hypot(*(p[0] - p[-1])) < 3 * SS:
                        p = np.vstack([p, p[:1]])
                    some.append((p + 0.5) / SS / w * 1000)
        out.append([[(int(round(a)), int(round(b))) for a, b in (simpler(s, 1.6) if len(s) > 1 else s)] for s in some])
    return out


def usual(key):
    """The level of light the ground has as a rule where the time stands, group by group: what an old digit's pixels go to."""
    wear(key)
    n, m = FACES[key]["groups"]
    lay, ground = base.layout(454), base.classes(key, 454, {})
    near = np.zeros(ground.shape, bool)
    for d in ((1, 2, 3, 8), (2, 0, 4, 9)):
        near |= base.classes(key, 454, dict(zip(("ht", "hu", "mt", "mu"), d))) != ground
    out = []
    for g in range(n):
        some = ground[(ground >= 1 + g * m) & (ground < 1 + (g + 1) * m) & near]
        out.append(int(np.median(some)) - 1 - g * m if len(some) else 0)
    return out


def besides(key):
    """What is no group's and only a digit has (a lit window's frame): the classes, and the wall's usual one there."""
    wear(key)
    first, count = 1 + 2 * FACES[key]["groups"][0] * FACES[key]["groups"][1], base.classes_of(key)
    if first == count:
        return 0, 0, 0
    has, digits, under = set(), set(), []
    for w in base.WIDTHS:
        ground = base.classes(key, w, {})
        has |= set(np.unique(ground).tolist())
        for hour, minute in ((12, 38), (20, 46), (9, 57)):
            now = base.classes(key, w, base.places(hour, minute))
            digits |= set(np.unique(now).tolist())
            under.append(ground[(now != ground) & (ground >= first)])
    new = sorted(c for c in digits - has if c >= first)
    assert new and new[-1] - new[0] == len(new) - 1, new
    assert not set(range(new[0], count)) & has                   # so every one from there on may go
    return new[0], count - new[0], int(np.median(np.concatenate(under)))


THIN = dict(leaflight=0.0088, swash=0.0088, stillup=JOIN)         # how thick a line is, of the width
INK = dict(leaflight=0, swash=WAVE_G - 1, stillup=0)             # whose brightest it is in: a group's


def late(key):
    """The lines, as Face.mc has them."""
    key = base.free_of(key)
    lines = []
    for d in bones(key):
        out = []
        for line in d:                                           # a line's first point is below nought: a point is (x + 100) * 1000 + y + 100
            out += [(-1 if i == 0 else 1) * ((x + 100) * 1000 + y + 100) for i, (x, y) in enumerate(line)]
        lines.append("        " + str(out) + " as Array<Number>")
    rows = []
    for w in base.WIDTHS:
        lay = base.layout(w)
        rows.append("            " + str([int(v) for p in POSITIONS for v in (*lay["cells"][p], lay["boxes"][p][2] - lay["boxes"][p][0], lay["boxes"][p][3] - lay["boxes"][p][1])])
                    + " as Array<Number>")
    level = FACES[key]["groups"][1]
    left, lefts, wall = besides(key)
    pale = standby_palette()[-1]
    return f"""    // A new minute's digit in a wake's first frame (TextureView.lined): the middle of standby's strokes, digit by digit. A
    // point is (x + 100) * 1000 + y + 100, in thousandths of the screen's width from its cell's corner; a line's first
    // is below nought, and one by itself is a small light.
    const BONES = [
{("," + chr(10)).join(lines)}
    ] as Array<Array<Number> >;
    const THIN = {THIN[key]};               // how thick they are, of the width,
    const INK = {1 + (FACES[key]["groups"][0] + INK[key]) * level + level - 1};                 // and the class whose colour they have
    // What the old digit's pixels go to under it, group by group: the light the ground has as a rule where the time stands
    const USUAL = {usual(key)} as Array<Number>;
    // The classes besides those that a digit has and the ground never: from which on, how many, and the ground's one they go to
    const LEFT = {left};
    const LEFTS = {lefts};
    const WALL = {wall};
    const PALE = 0x{pale[0]:02X}{pale[1]:02X}{pale[2]:02X};           // standby's colour at its brightest

    // Each place's cell at this width, its corner, and how wide and high its patch is
    function cells(w as Number) as Array<Number> {{
        var all = [
{("," + chr(10)).join(rows)}
        ] as Array<Array<Number> >;
        var i = WIDTHS.indexOf(w);
        return all[(i < 0) ? 0 : i];
    }}

"""


# --- the three ----------------------------------------------------------------

DAY = "With the day"
WAVES = ("The waves", "A wave comes in on a new minute and on a press and hold, and the water moves as you raise your wrist. Off, the sea lies still; the tide still comes in through the hour.")
FACES = dict(
    leaflight=dict(
        name="Leaflight", design=91, ch=leaf_ch, pal=leaf_pal, mask=leaf_mask, layout=leaf_layout, rest=leaf_rest, ink=(206, 222, 255),
        cats=2 * LEAF_G, levels=LEAF_L, most=1.0, lifts=1, groups=(LEAF_G, LEAF_L), settle=2, view="LeafView", source=["Leaf.mc"], tests=["LeafTests.mc"],
        grouped="Leaflight: by where a shadow that crosses the wall reaches a pixel.",
        motion=("The breeze", "The branch stirs as you raise your wrist, and settles. Off, it hangs still."),
        says="Sunlight falls on a wall, past a branch, and the time is the light.",
        looks=[
            (DAY, None),
            ("Low sun", dict(wall=[(0, (24, 16, 60)), (0.45, (66, 38, 110)), (1, (166, 78, 124))], beam=[(0.60, (255, 146, 92)), (0.85, (255, 214, 150)), (1, (255, 238, 198))])),
            ("High sun", dict(wall=[(0, (4, 26, 74)), (0.45, (14, 66, 136)), (1, (60, 132, 196))], beam=[(0.60, (246, 226, 164)), (0.85, (255, 250, 226)), (1, (255, 255, 250))])),
            ("Moonlight", dict(wall=[(0, (10, 14, 34)), (0.45, (38, 48, 84)), (1, (100, 116, 164))], beam=[(0.60, (134, 170, 236)), (0.85, (208, 226, 255)), (1, (238, 246, 255))])),
            ("Green shade", dict(wall=[(0, (0, 26, 26)), (0.45, (0, 74, 62)), (1, (40, 146, 98))], beam=[(0.60, (188, 224, 96)), (0.85, (240, 255, 176)), (1, (252, 255, 224))])),
            ("Rose wall", dict(wall=[(0, (52, 4, 40)), (0.45, (130, 14, 76)), (1, (204, 66, 118))], beam=[(0.60, (255, 184, 168)), (0.85, (255, 236, 218)), (1, (255, 250, 242))])),
        ], hours=(1, 2, 3)),
    swash=dict(
        name="Swash", design=92, flutter_at=0.70, turn_at=520, ch=swash_ch, pal=swash_pal, mask=swash_mask, layout=swash_layout, rest=swash_rest, ink=(190, 226, 255),
        cats=2 * WAVE_G, levels=WAVE_L, most=1.0, lifts=2, groups=(WAVE_G, WAVE_L), view="WaveView", source=["Wave.mc"], tests=["WaveTests.mc"],
        grouped="Swash: by when the wave reaches a pixel, from the sea up.",
        motion=WAVES,
        says="The time is drawn with a finger in black sand, and the tide comes in over it through the hour.",
        looks=[
            (DAY, None),
            ("Sunset", dict(sand=[(0, (8, 5, 20)), (0.4, (32, 23, 54)), (1, (112, 82, 142))], low=((255, 118, 96), (255, 214, 150)),
                            sea=((34, 12, 74), (150, 52, 146), (255, 214, 226)))),
            ("Noon", dict(sand=[(0, (4, 10, 18)), (0.4, (20, 34, 50)), (1, (92, 122, 142))], low=((44, 208, 224), (222, 252, 255)),
                          sea=((0, 66, 112), (0, 166, 184), (236, 255, 252)))),
            ("Moonlit", dict(sand=[(0, (3, 5, 16)), (0.4, (14, 21, 48)), (1, (70, 90, 142))], low=((112, 146, 255), (214, 228, 255)),
                             sea=((8, 18, 72), (44, 82, 176), (214, 228, 255)))),
            ("Glowing tide", dict(sand=[(0, (2, 5, 10)), (0.4, (7, 18, 30)), (1, (28, 74, 88))], low=((0, 204, 124), (176, 255, 152)),
                                  sea=((0, 22, 58), (0, 98, 168), (130, 255, 238)))),
        ], hours=(1, 2, 3)),
    stillup=dict(
        name="Still Up", design=93, ch=stillup_ch, pal=stillup_pal, mask=stillup_mask, layout=stillup_layout, rest=stillup_rest, ink=(255, 186, 58),
        cats=2 * ROOM_G + WALL, levels=ROOM_L, most=1.0, lifts=1, groups=(ROOM_G, ROOM_L), settle=2, view="RoomsView", source=["Rooms.mc"], tests=["RoomsTests.mc"],
        grouped="Still Up: by a room's lot, which is the colour of its light and when it goes on and off.",
        motion=("Lights that move", "People, pets and televisions move behind the windows while you look, and on a new minute the lights go on and off room by room. Off, the building is still."),
        says="A building at night, and the rooms with a light on are the time.",
        looks=[
            (DAY, None),
            ("Blue hour", dict(wall=[(0, (8, 12, 38)), (0.45, (32, 44, 100)), (1, (88, 100, 168))], glass=[(0, (6, 10, 32)), (0.4, (18, 30, 76)), (1, (78, 104, 176))],
                               lights=[(255, 222, 132), (255, 200, 104), (255, 236, 178), (255, 194, 152), (255, 212, 112), (196, 230, 255)])),
            ("Daylight", dict(wall=[(0, (2, 36, 52)), (0.45, (0, 74, 94)), (1, (52, 132, 144))], glass=[(0, (2, 26, 44)), (0.4, (4, 46, 70)), (1, (24, 92, 118))],
                              lights=[(255, 250, 226), (222, 246, 255), (255, 240, 196), (240, 252, 255), (255, 228, 208), (206, 240, 255)])),
            ("Midnight", dict(wall=[(0, (4, 5, 16)), (0.45, (16, 20, 48)), (1, (58, 66, 118))], glass=[(0, (3, 4, 12)), (0.4, (7, 10, 28)), (1, (30, 38, 74))],
                              lights=[(255, 214, 116), (255, 190, 88), (255, 236, 178), (255, 178, 138), (255, 204, 100), (170, 218, 255)])),
            ("Party", dict(wall=[(0, (16, 3, 36)), (0.45, (50, 12, 88)), (1, (112, 50, 156))], glass=[(0, (14, 2, 32)), (0.4, (32, 8, 64)), (1, (88, 40, 130))],
                           lights=[(255, 150, 208), (92, 236, 255), (255, 226, 92), (150, 255, 150), (255, 184, 116), (214, 194, 255)])),
        ], hours=(1, 2, 3)),
)
# The light through a day, for the store's pictures: the low sun and the night, beside the high sun of sample.jungle's
# 12:38 (a sample page's day is Hours' own, half past six to half past six). [the hour, the minute] of each
DAY_PAGES = {"lowshot": (17, 52), "nightshot": (21, 5)}
DAY_SHOTS = [("sample-low", "lowshot", "17:52 at rest, the sun low"), ("sample-night", "nightshot", "21:05 at rest, the night's")]
for _f in FACES.values():                                        # the day's own palette is the low sun's until the watch says the hour
    _f["looks"][0] = (DAY, _f["looks"][1][1])
    _f["shots"] = DAY_SHOTS
# and what only a face does, for a picture of its own: Leaflight's branch in five more months, Swash's tide at five more
# minutes of the hour. (the build file, its annotation, what it says, the hour, the minute, the branch's month)
JULY = 7                                                         # every other page's month: Leaf.mc's
OWN_PAGES = {
    "leaflight": [(f"sample-{name.lower()}", f"{name.lower()}shot", f"12:38 at rest, the branch in {name}", 12, 38, month)
                  for name, month in (("January", 1), ("March", 3), ("August", 8), ("October", 10), ("December", 12))],
    "swash": [(f"sample-tide{m:02d}", f"tide{m:02d}shot", f"12:{m:02d} at rest, the tide at that minute", 12, m, JULY) for m in (0, 14, 26, 48, 59)],
}
for _k, _pages in OWN_PAGES.items():
    FACES[_k]["shots"] = DAY_SHOTS + [_page[:3] for _page in _pages]
base.FACES.update(FACES)

_figure_of = base.figure_of


def figure_of(key, levels):
    if key in FACES:
        g = FACES[key]["groups"][0]
        return lambda cat: (cat >= g) & (cat < 2 * g)
    return _figure_of(key, levels)


base.figure_of = figure_of


def wear(key):
    """gen_texture's drawing with this face's own numerals and places."""
    face = FACES[base.free_of(key)]
    base.layout, base.mask, base.STANDBY_INK = face["layout"], face["mask"], face["ink"]


def standby_palette():
    """Standby's one colour in its few levels. Amber dimmed is brown, so Still Up's lights keep more of theirs; they are as few."""
    low, high = (0.30, 0.94) if base.STANDBY_INK == FACES["stillup"]["ink"] else (0.24, 0.74)
    n = base.STANDBY_LEVELS
    return [(0, 0, 0)] + [tuple(int(c * (low + (high - low) * i / (n - 1)) + 0.5) for c in base.STANDBY_INK) for i in range(n)]


base.standby_palette = standby_palette


# --- a width's pictures ----------------------------------------------------------

def standby(key, w, digits):
    """What standby shows of a time, as its few levels of light."""
    a = FACES[key]["rest"](w, digits).reshape(w, SS, w, SS).mean((1, 3))
    n = base.STANDBY_LEVELS
    return np.where(a > 0.16, 1 + np.clip((a * n).astype(int), 0, n - 1), 0).astype(np.uint8)


def pictures(key, w):
    """The ground, {place: {digit: patch}} awake and in standby, and how much of the screen standby lights at worst."""
    lay = base.layout(w)
    ground = base.classes(key, w, {})
    awake, still = {p: {} for p in POSITIONS}, {p: {} for p in POSITIONS}
    for name, digits in base.frames(key, w):
        if name == "g":
            continue
        a, s = base.classes(key, w, digits), standby(key, w, digits)
        for p, d in digits.items():
            x0, y0, x1, y1 = lay["boxes"][p]
            awake[p][d], still[p][d] = a[y0:y1, x0:x1], s[y0:y1, x0:x1]
    disc = np.pi * (w / 2) ** 2

    def most(places):
        return sum(max(int((s > 0).sum()) for s in still[p].values()) for p in places) / disc
    worst = max(most(("ht", "hu", "mt", "mu")), most(("ha", "mt", "mu")))
    assert worst <= 0.07, f"{key} at {w}: standby lights {worst:.1%}"
    return ground, awake, still, worst


def joins(key, w, ground, awake):
    """A time put together from its patches is the time drawn whole, but for a level here and there."""
    for hour, minute, twelve in ((12, 38, False), (20, 59, False), (9, 7, True)):
        digits = base.places(hour, minute, twelve)
        whole, made = base.classes(key, w, digits).astype(int), base.compose(w, ground, awake, digits).astype(int)
        n = FACES[key]["levels"]
        far = (np.abs(whole - made) > 2) & (whole != made)
        assert far.mean() < 0.002, f"{key} at {w}, {hour}:{minute:02d}: {far.mean():.2%} of the screen is not as drawn whole"


def job(what):
    """A face's pictures at a width; what is wrong with them, rather than an end to the others'."""
    try:
        return made(*what)
    except AssertionError as e:
        return f"FAILED {e}"


def made(key, w):
    wear(key)
    ground, awake, still, worst = pictures(key, w)
    joins(key, w, ground, awake)
    base.write_pictures(key, w, ground, awake, still, worst)
    if key == "leaflight":
        folder = base.APPS / key / f"resources-round-{w}x{w}" / "drawables"
        entries = "    <!-- The branch's shadow in each month of the northern year: its darkness is in its alpha -->\n"
        for month in range(1, 13):
            branch_picture(w, month).save(folder / f"m{month}.png", optimize=True)
            entries += f'    <bitmap id="M{month}" filename="m{month}.png" packingFormat="yuv" automaticPalette="false" dithering="none"/>\n'
        xml = (folder / "drawables.xml").read_text()
        (folder / "drawables.xml").write_text(xml.replace("</drawables>", entries + "</drawables>"))
    if key == "stillup":
        folder = base.APPS / key / f"resources-round-{w}x{w}" / "drawables"
        entries, own = "    <!-- The rooms that move (v), and the night owls (n): each one's moments, one under another, as classes (gen_opus_rooms.py) -->\n", base.canon(key)
        for name, strip in [(f"v{i}", s[2]) for i, s in enumerate(lively(w))] + [(f"n{i}", s[2]) for i, s in enumerate(owls(w, ground))]:
            im = Image.fromarray(np.ascontiguousarray(strip), "P")
            im.putpalette([c for col in own for c in col])
            im.save(folder / f"{name}.png", optimize=True)
            used = sorted(set(strip.ravel().tolist()))
            entries += f'    <bitmap id="{name.upper()}" filename="{name}.png" dithering="none">\n        <palette disableTransparency="true">{base.hexes([own[u] for u in used])}\n        </palette>\n    </bitmap>\n'
        xml = (folder / "drawables.xml").read_text()
        (folder / "drawables.xml").write_text(xml.replace("</drawables>", entries + "</drawables>"))
    if key == "swash":
        folder = base.APPS / key / f"resources-round-{w}x{w}" / "drawables"
        entries = "    <!-- The water: white, its shape in its alpha, tinted as the colouring has it (gen_opus_sea.py) -->\n"
        if w == 454:
            clear(w)
        for name, im in water.pictures(w, grained).items():
            im.save(folder / f"{name}.png", optimize=True)
            entries += f'    <bitmap id="{name.capitalize()}" filename="{name}.png" packingFormat="yuv" automaticPalette="false" dithering="none"/>\n'
        xml = (folder / "drawables.xml").read_text()
        (folder / "drawables.xml").write_text(xml.replace("</drawables>", entries + "</drawables>"))
    credit(base.APPS / key / f"resources-round-{w}x{w}")
    return f"{key} {w} standby {worst:.1%}"


# --- what the watch will show ---------------------------------------------------------

def tidal(key, look, high):
    """A colouring's palette with the water's edge at `high`: what is under it as it is seen there (Wave.mc's paint)."""
    dry, wet, under = (np.array(base.palette(key, look, m), np.float32) for m in range(3))
    at = [0.0] + cuts()
    for b in range(WAVE_G):
        far = at[b + 1] if b + 1 < len(at) else at[b] + 0.1
        k = int(np.clip((high - (at[b] + far) / 2 - 0.01) / 0.10, 0, 1) * 8) / 8
        for g in (1 + b * WAVE_L, 1 + (WAVE_G + b) * WAVE_L):
            if k:
                dry[g:g + WAVE_L] = wet[g:g + WAVE_L] * (1 - k) + under[g:g + WAVE_L] * k
    return dry.astype(np.uint8)


def flooded(im, w, look, high, stage=2, drift=0.0):
    """Swash's water laid over the sand as the watch lays it, its edge at `high`."""
    lay = base.memo(("sea", w), lambda: water.pictures(w, grained))
    im = wavered(im.convert("RGB"), w, high, drift)

    def put(name, tint, x, y):
        a = np.asarray(lay[name]).astype(np.uint16)
        tinted = np.dstack([a[..., c] * tint[c] // 255 for c in range(3)] + [a[..., 3]]).astype(np.uint8)
        im.paste(Image.fromarray(tinted, "RGBA"), (int(np.floor(x * w + 0.5)), int(np.floor(y * w + 0.5))), Image.fromarray(tinted[..., 3]))
    thin, light, foam = tints(look)
    top, k = 1 - high - water.EDGE, 0
    put("shallows", thin, 0, top)
    while top + k * NEXT < 1 and k < ROWS:
        for x, y in ripples(drift, k):
            put("surface", light, x, top + k * NEXT + y)
        k += 1
    put(f"foam{stage}", foam, 0, top)
    return Image.fromarray((np.asarray(im) * (base.classes("swash", w, {}) > 0)[..., None]).astype(np.uint8))


ROWS = 2                                 # of the surface: further out it has none
NEXT = 0.275                             # from one down to the next, which begins as it ends


def ripples(t, k):
    """Where the surface lies, `t` seconds into its drift (Wave.mc's light)."""
    x = 0.030 * np.sin(0.7 * t + 2 * k)
    return [(x - (water.WIDE - 1) / 2, -water.SLOPE * x + 0.010 * np.sin(0.9 * t))]


WAVER = 0.0070                           # how far aside what is under water is seen, at the most, of the width
ROW = 3                                  # px: a row of it


def wavered(im, w, high, t):
    """The picture with what is under the water seen through its surface: in rows, each a little aside (Wave.mc's waver)."""
    a = np.asarray(im)
    out, top, c, end = a.copy(), (1 - high - 0.065) * w, w / 2, int(0.88 * w)
    for y in range(max(int(0.12 * w), int(top)), end, ROW):
        v, below = y / w, min(y + ROW, end)
        by = int(np.floor(WAVER * w * min(1.0, (y - top) / (0.10 * w)) * (np.sin(v * 50 + 2.1 * t) + 0.5 * np.sin(v * 87 - 3.0 * t + 1)) / 1.4 + 0.5))
        half = np.sqrt(c * c - max(c - y, below - c) ** 2) - abs(by) - 1
        x0, x1 = int(max(c - half, c + (1.054 - high - v) / water.SLOPE * w)), int(c + half)
        if by and x1 > x0:
            out[y:below, x0:x1] = a[y:below, x0 - by:x1 - by]
    return Image.fromarray(out)


def clear(w):
    """In every colouring the numerals stand out under the water nearly as they do on the sand."""
    cls = base.classes("swash", w, base.places(8, 38))
    figure = cls > WAVE_G * WAVE_L
    row = np.zeros_like(figure)
    row[int(0.52 * w):int(0.87 * w), int(0.22 * w):int(0.78 * w)] = True
    near = ndi.binary_dilation(figure, iterations=9) & ~ndi.binary_dilation(figure, iterations=2)
    for look in range(1, base.palettes("swash")):
        found = []
        for high in (-0.1, HIGH):
            light = (np.asarray(shown("swash", w, base.places(8, 38), look, high=high), np.float32) / 255) ** 2.2 @ np.array([0.2126, 0.7152, 0.0722])
            found.append((np.median(light[figure & row]) + 0.05) / (np.median(light[near & row]) + 0.05))
        assert found[1] >= min(7.0, 0.95 * found[0]), f"swash, palette {look}: {found[1]:.1f} to 1 under the water, {found[0]:.1f} on the sand"


def lum(c):
    return float((np.array(c, float) / 255) ** 2.2 @ np.array([0.2126, 0.7152, 0.0722]))


def tints(look):
    """A colouring's three tints for the water: the shallows, never so light that a numeral in them is lost; the light on
    its ripples; and the foam, white where the colouring's own is (a look's is the look's)."""
    deep, body, foam = (np.array(c, float) for c in sea_of(look or 1))
    k = 1.0
    while k > 0 and lum(deep * (1 - k) + body * k) > (0.14 if look < len(FACES["swash"]["looks"]) else 0.05):
        k -= 0.02
    if look < len(FACES["swash"]["looks"]):
        foam = foam * 0.55 + 255 * 0.45
    ripple = (body * 0.35 + foam * 0.65) * 0.6 + 100 if look < len(FACES["swash"]["looks"]) else foam
    return [tuple(int(v) for v in np.clip(c, 0, 255)) for c in (deep * (1 - k) + body * k, ripple, foam)]


def tide(minute):
    """How high the sea lies, by the minute: it comes in through the hour."""
    return LOW + (HIGH - LOW) * minute / 60


def shown(key, w, digits, look, month=None, high=None):
    wear(key)
    if key == "swash":
        high = tide(digits.get("mt", 0) * 10 + digits.get("mu", 0)) if high is None else high
        im = flooded(Image.fromarray(tidal(key, look, high)[base.classes(key, w, digits)], "RGB"), w, look, high)
    else:
        im = Image.fromarray(np.array(base.palette(key, look), np.uint8)[base.classes(key, w, digits)], "RGB")
    if month and key == "leaflight" and look < len(FACES[key]["looks"]):
        b = branch_picture(w, month)
        im.paste(b, (round(SPAN[0] * w), round(SPAN[1] * w)), b)
        a = np.asarray(im) * (base.classes(key, w, {}) > 0)[..., None]
        im = Image.fromarray(a.astype(np.uint8))
    return im


def tile(what):
    key, w, look, hour, minute, month = what
    if look == "standby":
        wear(key)
        return Image.fromarray(np.array(base.standby_palette(), np.uint8)[standby(key, w, base.places(hour, minute))], "RGB")
    return shown(key, w, base.places(hour, minute), look, month)


def sheet(tiles, across, w):
    rows = -(-len(tiles) // across)
    im = Image.new("RGB", (across * (w + 14) + 14, rows * (w + 14) + 14), (30, 30, 33))
    for i, t in enumerate(tiles):
        im.paste(t, (14 + i % across * (w + 14), 14 + i // across * (w + 14)))
    return im


def preview(folder, keys, w, ex):
    folder.mkdir(parents=True, exist_ok=True)
    times = [(15, 52, 12), (15, 52, 12), (10, 37, 7), (21, 5, 12), (12, 48, 4), (20, 36, 10)]
    for key in keys:
        n = len(FACES[key]["looks"])
        jobs = [(key, w, i, *times[i]) for i in range(1, n)] + [(key, w, n, 12, 38, 6), (key, w, n + 3, 12, 38, 6), (key, w, "standby", 15, 52, 0)]
        sheet(ex.map(tile, jobs), 4, w).save(folder / f"{key}-{w}.png")
    if "leaflight" in keys:
        sheet(ex.map(tile, [("leaflight", w, 3 if q in (12, 1, 2) else 2, 12, 10, q) for q in range(1, 13)]), 6, w).resize((6 * 254, 2 * 254)).save(folder / f"year-{w}.png")


# --- the apps ------------------------------------------------------------------------

NOTE = "// Installed by designs/gen_opus.py from designs/%s; change it there, never in an app.\n"


def once(text, old, new):
    assert text.count(old) == 1, f"{text.count(old)} of: {old[:70]}"
    return text.replace(old, new)


LATE = """    // A start's or a wake's first frame, or one of a wake's that found a new minute (_late). Never in the watch's own
    // face editor, where a frame is all of it: the day's light is asked for in it too
    protected function early() as Boolean {
        return (_first || _woke || _late) && !Lib.Editor.on;
    }

    // A wake that finds a new minute. The new digit's picture takes the watch some 300 ms to fetch after a sleep (the fēnix
    // 8's own log, 24 December), and the face stood dark until it had. So the first frame is what the bitmap has, the old
    // digit's pixels in the ground's colours, and the new one as standby would show it, drawn as lines (Face.BONES); its
    // picture is fetched in the frame after, one digit a frame. True while the bitmap is behind the time. (Not in the
    // watch's own face editor, where no frame after comes: the digits are fetched in the one there is.)
    protected var _late as Boolean = false;

    protected function tardy() as Boolean {
        if (_plain || _map == null || _ref == null || _owing || _flutter >= 0 || _wipe >= 0 || page() != null || Lib.Editor.on) {
            return false;
        }
        var some = false;
        for (var p = 0; p < PLACES; p++) {
            if (_drawn[p] == -2) {
                return false;
            }
            some = some || _want[p] != _drawn[p];
        }
        return some;
    }

    // The bitmap in such a frame: as it is in the first (`waking`), then with one digit more; a place that fills or empties
    // has the ground drawn again, and with it all of them
    protected function behind(waking as Boolean) as Graphics.BufferedBitmap? {
        var map = _map;
        if (waking || map == null) {
            return map;
        }
        var next = -1;
        for (var p = 0; p < PLACES; p++) {
            if (_want[p] != _drawn[p]) {
                if (_want[p] < 0 || _drawn[p] < 0) {
                    _late = false;
                    return scene(false);
                }
                next = p;                    // the minutes' last digit first: it is the one that is looked for
            }
        }
        if (next >= 0) {
            try {
                map.setPalette(canon());
                map.getDc().drawBitmap(_boxes[next * 2], _boxes[next * 2 + 1], needed(picture(Face.patch(next, _want[next], false))));
                _drawn[next] = _want[next];
            } catch (e) {                    // no room for it: asked for again as any other, which gives up softly
                _late = false;
                return scene(false);
            }
        }
        _late = tardy();
        return map;
    }

    // Each old digit's box over the face, its pixels in the ground's colours
    protected function without(dc as Dc, map as Graphics.BufferedBitmap) as Void {
        var rest = rest();
        var hid = rest.slice(0, null);
        var n = Face.GROUP;
        for (var g = 0; g < Face.GROUPS; g++) {
            var c = rest[Face.GROUND + g * n + Face.USUAL[g]];
            for (var i = Face.FIGURE + g * n; i < Face.FIGURE + g * n + n; i++) {
                hid[i] = c;
            }
        }
        for (var i = Face.LEFT; i < Face.LEFT + Face.LEFTS; i++) {
            hid[i] = rest[Face.WALL];        // and what a digit has besides that the ground never has
        }
        map.setPalette(hid);
        var cells = Face.cells(_w);
        for (var p = 0; p < PLACES; p++) {
            if (_drawn[p] >= 0 && _want[p] != _drawn[p]) {
                dc.setClip(_boxes[p * 2], _boxes[p * 2 + 1], cells[p * 4 + 2], cells[p * 4 + 3]);
                dc.drawBitmap(0, 0, map);
            }
        }
        dc.clearClip();
        map.setPalette(rest);
    }

    // Each new digit that is not in the bitmap yet, as lines
    protected function lined(dc as Dc) as Void {
        if (!_late) {
            return;
        }
        dc.setColor(rest()[Face.INK], Graphics.COLOR_TRANSPARENT);
        for (var p = 0; p < PLACES; p++) {
            if (_want[p] >= 0 && _want[p] != _drawn[p]) {
                strokes(dc, p, 0, 0);
            }
        }
    }

    // The digit a place wants, as lines, so far aside
    protected function strokes(dc as Dc, p as Number, dx as Number, dy as Number) as Void {
        var cells = Face.cells(_w);
        var k = _w / 1000.0;
        var left = cells[p * 4] + dx;
        var top = cells[p * 4 + 1] + dy;
        var bones = Face.BONES[_want[p]];
        var x = 0.0;
        var y = 0.0;
        dc.setPenWidth(Face.THIN * _w);
        dc.setAntiAlias(true);
        for (var i = 0; i < bones.size(); i++) {
            var at = bones[i].abs();
            var x1 = left + (at / 1000 - 100) * k;
            var y1 = top + (at % 1000 - 100) * k;
            if (bones[i] > 0) {
                dc.drawLine(x, y, x1, y1);
            } else if (i + 1 == bones.size() || bones[i + 1] < 0) {
                dc.fillRectangle(x1 - 0.0122 * _w, y1 - 0.0092 * _w, 0.0244 * _w, 0.0184 * _w);
            }
            x = x1;
            y = y1;
        }
        dc.setAntiAlias(false);
        dc.setPenWidth(1);
    }

    // The watch may ask for a standby frame with its screen lit already, on the way to a wake: a new minute's digit is lines
    // there too, for its picture would hold the wake up. Not in a sleep's own first frame, which nobody waits for.
    protected var _dozed as Boolean = false;

    protected function hurried() as Boolean {
        return _dozed && page() == null && (System has :getDisplayMode) && System.getDisplayMode() == System.DISPLAY_MODE_HIGH_POWER;
    }

    // For the tests: whether it is behind, and what digit a place has in the bitmap
    function behindTime() as Boolean {
        return _late;
    }

    function holds(p as Number) as Number {
        return _drawn[p];
    }

"""


def view_mc(text):
    """TextureView.mc as these faces have it: what was its own is its subclasses' too, and each awake frame ends with
    the face's own (also): the branch, the sea, the rooms' next moments; and a Pro's readings over that (atop)."""
    text = re.sub(r"^(\s*)private (var|const|function)", r"\1protected \2", text, flags=re.M)
    text = once(text, "        if (named(dc)) {\n            busy = true;", "        timed(\"changed\");\n        if (also(dc, map, step, lighting)) {\n            busy = true;\n        }\n        if (late) {\n            busy = true;\n            lined(dc);\n        }\n        timed(\"its own\");\n        if (atop(dc, (_flutter >= 0 && work != null) ? work : rest(), lighting)) {\n            busy = true;\n        }\n        if (named(dc)) {\n            busy = true;")
    # The watch's settings are asked for when nothing moves: every five seconds in the middle of a motion was a frame of some
    # 200 ms (his fēnix 8's log of 23 December, five to six seconds into a start or a wake, in both the faces he wore)
    asks = text[text.index("            if (!lighting) {\n                // The watch's settings asked afresh"):text.index("                Lib.Device.settings();\n            }\n") + len("                Lib.Device.settings();\n            }\n")]
    text = once(text, asks, "")
    text = once(text, "        timed(\"over\");\n        _pacer.want(busy);\n", """        timed("over");
        // The watch's settings asked afresh (12 or 24 hours may have changed) once nothing moves; in the middle of a motion
        // only if it is long since, for they hold a frame up. A start's first frame has asked. A wake's first second is
        // answered with those held (Lib.Device.woke), which is not to have asked.
        if (_heard == 0) {
            _heard = started;
        }
        if (_awake && !lighting && _flutter < 0 && _wipe < 0 && (!busy || started - _heard > ASK || started < _heard)) {
            var asked = Lib.Device.asked;
            Lib.Device.settings();
            if (Lib.Device.asked != asked) {
                _heard = started;
            }
            timed("settings");
        }
        _pacer.want(busy);
""")
    text = once(text, "    // Standby's own, shifted as the time is\n", "    // When the settings were last asked for (System.getTimer), and for how many ms that does in a motion\n    protected const ASK = 600000;\n    protected var _heard as Number = 0;\n\n    // Standby's own, shifted as the time is\n")
    # its midnight (newDay) is asked where the day is followed (followDay): once a minute, and not in a frame that lights the face
    text = once(text, "        var page = page();\n        newDay();\n", "        var page = page();\n")
    text = once(text, "(Face.DEPTHS > 0 && !moves())", "calm()")
    text = once(text, "(Face.DEPTHS == 0 || moves())", "!calm()")
    text = once(text, "        readTime();\n        if ((!_awake", "        readTime();\n        _late = _awake && !_first && (_late || _woke) && tardy();\n        followDay();\n        if ((!_awake")
    text = once(text, "        var starting = _first;\n", "        var starting = _first;\n        var waking = _woke;\n        var late = _late;                    // a wake that found a new minute: nothing but the time till it is all there\n")
    text = once(text, "        var map = scene(", "        var map = late ? behind(waking) : scene(")
    text = once(text, "        timed(\"scene\");\n", "        timed(\"scene\");\n        lighting = lighting || late;\n")
    text = once(text, "            dc.drawBitmap(0, 0, map);\n            timed(\"copy\");\n", "            dc.drawBitmap(0, 0, map);\n            if (_late) {\n                without(dc, map);\n            }\n            timed(\"copy\");\n")
    text = once(text, "                if (kept == null || _asleepAt[p] != _want[p]) {\n", "                if (kept == null || _asleepAt[p] != _want[p]) {\n                    if (hurried()) {\n                        dc.setColor(Face.PALE, Graphics.COLOR_TRANSPARENT);\n                        strokes(dc, p, off[0], off[1]);\n                        continue;\n                    }\n")
    text = once(text, "        asleep(dc, off[0], off[1]);\n", "        _dozed = true;\n        asleep(dc, off[0], off[1]);\n")
    text = once(text, "        _awake = false;\n        _pacer.onEnterSleep();\n", "        _awake = false;\n        _dozed = false;\n        _pacer.onEnterSleep();\n")
    # a start's second frame draws the ground and the time over it again: with the digits its first frame decoded
    text = once(text, "                        bdc.drawBitmap(0, 0, needed(ground()));\n", "                        bdc.drawBitmap(0, 0, needed(ground()));\n                        _laid = true;\n")
    # a place that fills or empties (9:59 to 10:00 on a 12-hour watch) is drawn at once, but where a face's own change can take the ground with it
    text = once(text, "            if (whole || !moving) {", "            if ((whole && !sweeps()) || !moving) {")
    text = once(text, "                    _parts[p] = (_want[p] != _drawn[p]) ? needed(picture(", "                    _parts[p] = (_want[p] >= 0 && (whole || _want[p] != _drawn[p])) ? needed(picture(")
    text = once(text, "                if (Face.DEPTHS == 0) {\n                    _lit =", "                if (Face.DEPTHS == 0 && !sweeps()) {\n                    _lit =")
    # a minute that changes in a hold's change is there at once under it, not kept waiting for a change of its own
    text = once(text, "(_forced || turning || (!lighting &&", "(_forced || turning || (_flutter < 0 && !lighting &&")
    # a new digit the pool had no room for: the ground and the time are drawn again in the next frame, not left as they were
    text = once(text, "                        bdc.drawBitmap(_boxes[p * 2], _boxes[p * 2 + 1], part);\n                    }\n                }\n            } catch (e) {\n", "                        bdc.drawBitmap(_boxes[p * 2], _boxes[p * 2 + 1], part);\n                    }\n                }\n            } catch (e) {\n                _owing = true;\n")
    text = once(text, "                _turn = rest().slice(0, null);\n", "                _whole = whole;\n                _turn = rest().slice(0, null);\n")
    text = once(text, """                        bdc.drawBitmap(_boxes[p * 2], _boxes[p * 2 + 1], needed(picture(Face.patch(p, _want[p], false))));
                    }
                    _drawn[p] = _want[p];
""", """                        var kept = _started[p];
                        if (kept == null || _startedAt[p] != _want[p]) {
                            kept = needed(picture(Face.patch(p, _want[p], false)));
                        }
                        bdc.drawBitmap(_boxes[p * 2], _boxes[p * 2 + 1], kept);
                        _started[p] = _bare ? kept : null;
                        _startedAt[p] = _want[p];
                    }
                    _drawn[p] = _want[p];
""")
    return once(text, "    // Standby's own, shifted as the time is\n",
                "    // A start's first frame has decoded the digits, and its second, which has the ground, draws them again: they\n"
                "    // are held between the two, not decoded twice\n"
                "    protected var _started as Array<BitmapResource?> = [null, null, null, null, null] as Array<BitmapResource?>;\n"
                "    protected var _startedAt as Array<Number> = [-1, -1, -1, -1, -1] as Array<Number>;\n"
                "    // The ground was drawn in this frame, which is enough for one: whatever else is to be loaded waits\n"
                "    protected var _laid as Boolean = false;\n\n"
                "    // The day, looked at each minute. The first colouring goes with its light (Hours), and the look that is a new\n"
                "    // colouring each day has the new one at midnight. The watch's own sunrise and sunset are asked for in a frame that is\n"
                "    // not lighting the face.\n"
                "    protected var _light as Number = -1;\n"
                "    protected var _lightAt as Number = -1;\n"
                "\n"
                "    protected function followDay() as Void {\n"
                "        if (!_awake || _flutter >= 0 || _wipe >= 0 || (early() && _look != 0) || (_woke && _late)) {\n"
                "            return;\n"
                "        }\n"
                "        if (!early() && Hours.due()) {\n"
                "            Hours.ask();\n"
                "            _lightAt = -1;\n"
                "        }\n"
                "        if (_lightAt == _minute) {\n"
                "            return;\n"
                "        }\n"
                "        if (!early()) {\n"
                "            newDay();\n"
                "        }\n"
                "        _lightAt = early() ? -1 : _minute;\n"
                "        var light = Hours.colouring();\n"
                "        if (light != _light) {\n"
                "            _light = light;\n"
                "            if (_look == 0) {\n"
                "                _rest = null;\n"
                "            }\n"
                "        }\n"
                "    }\n"
                "\n"
                + LATE +
                "    // A picture with its place in the pool taken, or null where the pool has none: get() is what asks for it, and what\n"
                "    // throws, not the loading\n"
                "    protected function pictured(id as ResourceId) as BitmapResource? {\n"
                "        try {\n"
                "            var one = WatchUi.loadResource(id);\n"
                "            var it = (one instanceof Graphics.BitmapReference) ? one.get() : one;\n"
                "            return (it instanceof WatchUi.BitmapResource) ? it : null;\n"
                "        } catch (e) {\n"
                "            say(\"@NAME@: no room for a picture\");\n"
                "        }\n"
                "        return null;\n"
                "    }\n\n"
                "    // Whether a minute's change that fills or empties a place, and so needs the ground drawn again, is this face's\n"
                "    // to make over its frames; and whether the one running is such a one\n"
                "    protected var _whole as Boolean = false;\n\n"
                "    protected function sweeps() as Boolean {\n        return false;\n    }\n\n"
                "    // Whether a new minute and a hold are to be there at once: a face whose setting stills them\n"
                "    protected function calm() as Boolean {\n        return false;\n    }\n\n"
                "    // An awake frame's last: what this face draws over the picture, `step` ms after the frame before it. True while\n"
                "    // it moves. Not in a start's or a wake's first frame (`lighting`) if it costs anything.\n"
                "    protected function also(dc as Dc, map as Graphics.BufferedBitmap, step as Number, lighting as Boolean) as Boolean {\n"
                "        return false;\n    }\n\n    // And over all of it, in the frame's palette: a face's readings. True while something of theirs is owed.\n"
                "    protected function atop(dc as Dc, palette as Array<Number>, lighting as Boolean) as Boolean {\n"
                "        return false;\n    }\n\n    // Standby's own, shifted as the time is\n")


REST = 0.068                             # where the sand's first band begins, up from the screen's foot
LOW, HIGH = 0.075, 0.505                 # the tide on the hour, and as the next one comes: between the hours' row and the minutes'


def cuts():
    """How high each of the sand's bands ends, up from the sea at rest's edge as the sheet's is: Wave.mc's CUTS."""
    wear("swash")
    base.classes("swash", 454, {})
    return [round(c + REST, 3) for c in base._memo[("swash cuts", 454)]]


def half_way():
    """How high a minute's wave comes: over every numeral of the minutes' row, at every width."""
    most = 0.0
    for w in (360, 454):
        x0, y0, x1, _ = base.layout(w)["boxes"]["mt"]
        most = max(most, 1 - y0 / w)
    return round(most + 0.09, 3)                                 # the edge is higher on the right than the left, and uneven


def sea_of(look):
    """A colouring's water (deep, its body, its foam); a look's is made of the look's own two colours."""
    looks = FACES["swash"]["looks"]
    if look < len(looks):
        return looks[look][1]["sea"]
    pal = np.array(base.core_palette("swash", look), float)[1:]
    ground, ink = pal[:WAVE_G * WAVE_L], pal[WAVE_G * WAVE_L:].reshape(WAVE_G, WAVE_L, 3)[:, WAVE_L * 3 // 4].mean(0)
    return tuple(tuple(int(v) for v in np.minimum(c, 255)) for c in (ground.max(0) * 0.35 + ink * 0.05, ground.max(0) * 0.5 + ink * 0.17, ink * 0.80))


def tables(key):
    """What a face's own Monkey C is given of its drawing."""
    if key == "leaflight":
        return {"@SPAN_X@": str(SPAN[0]), "@SPAN_Y@": str(SPAN[1]), "@HANG_X@": str(HANG[0]), "@HANG_Y@": str(HANG[1])}
    if key == "swash":
        return {"@LOW@": str(LOW), "@HIGH@": str(HIGH), "@HALF@": str(half_way()), "@EDGE@": str(water.EDGE), "@SLOPE@": str(water.SLOPE), "@NEXT@": str(NEXT), "@WAVER@": str(WAVER), "@SIDE@": str(round((water.WIDE - 1) / 2, 3)),
                "@CUTS@": ", ".join(str(c) for c in cuts())}
    return {"@CELL_X@": str(CELL[0]), "@CELL_Y@": str(CELL[1]), "@MOMENTS@": str(rooms.FRAMES), "@VISIT@": str(rooms.VISIT), "@BITS@": ", ".join(f'"{BITS[d]}"' for d in range(10))}


LEAF_SAMPLE = "%s\nmodule LeafSample {\n    const MONTH = %d;\n}\n"       # the end of Leaf.mc


def files(key):
    """The face's own source, and its share of the Texture faces'."""
    face = FACES[base.free_of(key)]
    out = {"source/TextureView.mc": NOTE % "texture/mc/TextureView.mc, with more open to its subclasses" + base.fill(view_mc((base.MC / "TextureView.mc").read_text()), key)}
    page = "(:sample, :%s)\nmodule Sample {\n    const PAGE = [%d, %d, false, false, -1, -1] as Array<Number or Boolean>;\n}\n"
    own = OWN_PAGES.get(key, [])                                 # a Pro has none: its pictures are of its readings
    out["source/Sample.mc"] = (NOTE % "texture/mc/Sample.mc, with the day's pages") + base.fill((base.MC / "Sample.mc").read_text(), key) + "// and the light at two more hours of the day\n" + "".join(
        page % (tag, h, m) for tag, (h, m) in DAY_PAGES.items()) + ("// and what only this face does, at five more moments of it\n" if own else "") + "".join(page % (tag, h, m) for _, tag, _, h, m, _ in own)
    day = ", ".join(str(i) for i in face["hours"])
    for name in ["Hours.mc"] + face["source"]:
        text = (OWN / name).read_text().replace("@DAY@", day)
        for token, value in tables(base.free_of(key)).items():
            text = text.replace(token, value)
        if name == "Leaf.mc" and own:                            # each page has its own month
            months = {tag: month for _, tag, _, _, _, month in own}
            text = once(text, LEAF_SAMPLE % ("(:sample)", JULY), "".join(LEAF_SAMPLE % (f"(:sample, :{tag})", months.get(tag, JULY)) for _, tag, _ in base.shots_of(key)))
        out["source/" + name] = NOTE % f"opus/mc/{name}" + base.fill(text, key)
    for name in ["OpusTests.mc", "LateTests.mc"] + face["tests"]:
        out["tests/" + name] = NOTE % f"opus/mc/{name}" + base.fill((OWN / name).read_text(), key)
    mc = base.face_mc(key).replace("Generated by designs/gen_texture.py", "Generated by designs/gen_opus.py")
    # the first colouring goes with the day: its palette is the hour's
    mc = once(mc, "case 0: return Rez.JsonData.R0;", "case 0: return rest(Hours.colouring());")
    mc = once(mc, "case 0: return Rez.JsonData.L0;", "case 0: return lifts(Hours.colouring());")
    mc = once(mc, "    // The colourings' names\n", late(key) + "    // The colourings' names\n")
    wear(key)
    if base.free_of(key) == "swash":
        rows = ",\n        ".join("[" + ", ".join("0x%02X%02X%02X" % c for c in tints(max(i, 1))) + "]" for i in range(base.palettes(key)))
        mc = once(mc, "    // Its flutter palettes\n", "    // Which colouring that is: the first is the hour's\n    function worn(look as Number) as Number {\n        return (look == 0) ? Hours.colouring() : look;\n    }\n\n"
                  "    // Its water's tints: the shallows, the light on its ripples, the foam\n    const WATER = [\n        " + rows + "\n    ] as Array<Array<Number> >;\n\n    // Its flutter palettes\n")
    if base.free_of(key) == "stillup":
        where = rooms.moving()
        cases = "".join(f"            case {i}: return Rez.Drawables.V{i};\n" for i in range(len(where)))
        mc = once(mc, "    // Its flutter palettes\n", "    // The rooms with something in them that moves: each one's floor (0 to 10) sixteen times, and its column\n"
                  f"    const MOVING = {[r * 16 + c for c, r in where]} as Array<Number>;\n\n"
                  "    // and its strip, its moments one under another\n    function moments(n as Number) as ResourceId {\n        switch (n) {\n" + cases
                  + "        }\n        return Rez.Drawables.V0;\n    }\n\n    // The night owls: windows the time never lights, and each one's visit\n"
                  f"    const OWLS = {[r * 16 + c for c, r in rooms.OWLS]} as Array<Number>;\n\n"
                  "    function visit(n as Number) as ResourceId {\n        switch (n) {\n"
                  + "".join(f"            case {i}: return Rez.Drawables.N{i};\n" for i in range(1, len(rooms.OWLS)))
                  + "        }\n        return Rez.Drawables.N0;\n    }\n\n    // Its flutter palettes\n")
    out["source/Face.mc"] = mc
    return out


SEASONS = ("SeasonsTitle", "SeasonsPrompt", "SeasonsNorth", "SeasonsSouth")


def seasons(d):
    """Leaflight's own setting: which half of the world the branch lives in."""
    d["strings"] += [("SeasonsTitle", "Seasons"), ("SeasonsPrompt", "Which half of the world the branch lives in: its leaves come in spring and fall in autumn."),
                     ("SeasonsNorth", "Northern"), ("SeasonsSouth", "Southern")]
    d["props"] += [("Which half of the world the branch lives in: 0 northern, 1 southern", "Seasons", 0)]
    d["lists"] += [("Seasons", "SeasonsTitle", [(0, "SeasonsNorth"), (1, "SeasonsSouth")], "SeasonsPrompt")]
    d["menu"] += [("SeasonsTitle", "Seasons", ["SeasonsNorth", "SeasonsSouth"], [0, 1])]


HOLD = "Or press and hold the face on the watch: it goes over to its next colouring, and after the colourings to each look."


def note(d):
    d["strings"] = [(k, HOLD if k == "LookPrompt" else v) for k, v in d["strings"]]
    d["editor_note"] = d["editor_note"].replace("(Looks).", "(Looks). The first goes with the day (Hours).", 1)


def more(key):
    def add(d):
        if key == "leaflight":
            seasons(d)
        note(d)
    return add


SUN = ("ComplicationSubscriber", "the light goes with the day by the watch's own sunrise and sunset, which are complications")
for _k, _f in FACES.items():
    _f.update(files=files, more=more(_k), permissions=(SUN,), annotations=base.ANNOTATIONS + ";sun", reads=": no readings.")


NO_PNG = """PNG_ONLY
%s It is packed yuv, which
the Forerunner 165, 165 Music and 70 do not take: what they take keeps one bit of alpha, and %s would be cut hard.
"""
SOFT = dict(leaflight=("The branch's shadow is a picture with a soft edge laid over the wall and turned in the breeze.", "the shadow"),
            swash=("The sea is a picture with a soft edge laid over the sand, moved up and down it.", "the foam"))


def credit(folder, by="gen_opus.py"):
    """The first lines of what the Texture faces' generator wrote here say which to run again: this one."""
    for path in [p for kind in ("*.mc", "*.xml") for p in sorted(folder.rglob(kind)) if "bin" not in p.parts]:
        was = path.read_text()
        now = re.sub(r"((?:Generated|Installed) by designs/)gen_(?:texture|opus)(?:pro)?\.py", r"\g<1>" + by, was, count=1)
        if now != was:
            path.write_text(now)


def install(key):
    wear(key)
    base.install_source(key)
    app = base.APPS / key
    credit(app)
    if base.free_of(key) in SOFT:
        (app / "devices.class").write_text(NO_PNG % SOFT[base.free_of(key)])


def main(args):
    if "--preview" in args:
        rest = [a for a in args if a[:2] != "--" and a not in FACES]
        with get_context("spawn").Pool(6) as ex:
            for w in [int(a[2:]) for a in args if a[2:].isdigit()] or [454]:
                preview(Path(rest[0]), [a for a in args if a in FACES] or KEYS, w, ex)
        return
    keys = [a for a in args if a in FACES] or KEYS
    widths = [int(a[2:]) for a in args if a[2:].isdigit()] or base.WIDTHS
    for key in keys:
        install(key)
        print(key, "source")
    if "--source" in args:
        return
    failed = 0
    with get_context("spawn").Pool(6) as ex:
        for said in ex.imap_unordered(job, [(key, w) for w in widths[::-1] for key in keys], 1):
            print(said, flush=True)
            failed += said.startswith("FAILED")
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main(sys.argv[1:])
