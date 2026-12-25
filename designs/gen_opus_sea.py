#!/usr/bin/env python3
"""Swash's sea, drawn by gen_opus.py: five pictures the watch lays over the sand.

It is clear water, so what is under it is seen through it: how dark the sand and
how bright the numerals are down there is the palette's (swash_pal's mode 2), and
these are what lies between them and the eye. White with their shape in their
alpha, so every colouring tints the same five (Wave.mc):

    foam0, foam1     a wave's edge and the foam behind it, churned and then opening,
                     with the shadow it throws on the sand under it
    foam2            the edge at rest
    shallows         the light in the thin water behind the edge, gone by the deep
    surface          the ripples, lit by the sky, and the Sun's glints on them

What makes it water more than any of them is that what is under it wavers: the
watch does that, with no picture (Wave.mc, waver; gen_opus.py's is the same). A net
of sunlight on the sand was here first, and read as cobwebs (2026-12-23).

The watch holds all five in its graphics pool, which is 2 MB on some, by their
pixels: together they are no more than the sheets of water before them were
(half as much again as the screen).

"""
import numpy as np
from PIL import Image
from scipy import ndimage as ndi
from scipy.spatial import cKDTree

SLOPE = 0.13                             # the water's edge comes from the lower right, as the sand's bands lie
EDGE = 0.075                             # the edge's middle, down from each picture's top, of the screen's width
FOAM = [0.285, 0.230, 0.185]             # each foam's height,
THIN = 0.30                              # the shallows',
DEEP = 0.50                              # and the surface's
WIDE = 1.15                              # the surface is wider than the screen: it goes to and fro
SHADOW = 0.62                            # the foam's on the sand
Q = 2                                    # drawn at twice the screen


def soft(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def mist(rng, shape, sigma):
    n = ndi.gaussian_filter(rng.standard_normal(shape).astype(np.float32), sigma, mode="wrap")
    return n / n.std()


def holes(rng, X, Y, size, jitter=1.1):
    """How far a point is from the middle of the nearest bubble, in bubbles, the bubbles of many sizes."""
    nx, ny = int(X.max() / size) + 4, int(Y.max() / size) + 4
    at = np.stack(np.meshgrid(np.arange(-3, nx), np.arange(-3, ny)), -1).reshape(-1, 2).astype(np.float32)
    at = at[rng.random(len(at)) < 0.86]
    pts = (at + rng.uniform(-jitter / 2, jitter / 2, at.shape)) * size
    big = rng.uniform(0.62, 1.30, len(pts))
    d, i = cKDTree(pts).query(np.stack([X, Y], -1).reshape(-1, 2), k=3)
    return ((d / size) / big[i]).min(1).reshape(X.shape)


def lobes(wide):
    """How much further up the edge is than its middle, across the screen: a few broad tongues, smaller ones on them."""
    a = 0.07 + 0.86 * np.linspace(0, 1, wide)
    return 0.050 * np.abs(np.sin(np.pi * (a * 1.9 + 0.18))) ** 0.75 + 0.020 * np.abs(np.sin(np.pi * (a * 4.9 + 0.55))) + 0.004 * np.sin(2 * np.pi * (a * 11.3 + 0.2)) - 0.044


def low(z):
    return z.reshape(z.shape[0] // Q, Q, z.shape[1] // Q, Q).mean((1, 3))


def foams(w):
    """Each foam's own light and its shadow, 0 to 1."""
    hi, wi, k = round(FOAM[0] * w) * Q, w * Q, Q * w / 454.0
    Y, X = np.mgrid[0:hi, 0:wi].astype(np.float32) / (Q * w)
    x = X - 0.5
    rng = np.random.default_rng(31)
    out = Y - (EDGE - SLOPE * x - lobes(wi)[None, :]) + 0.0032 * mist(rng, (hi, wi), 14 * k) + 0.0014 * mist(rng, (hi, wi), 4 * k)
    wx, wy = 0.007 * mist(rng, (hi, wi), 12 * k), 0.007 * mist(rng, (hi, wi), 12 * k)
    along = Y + SLOPE * x
    drift, fine = mist(rng, (hi, wi), (11 * k, 30 * k)), mist(rng, (hi, wi), 1.6 * k)
    big, mid, small = (holes(rng, X * a + wx, along * b + wy, s) for a, b, s in ((0.60, 1.05, 0.046), (0.80, 1.20, 0.020), (1.0, 1.0, 0.0085)))
    made = []
    for stage, high in enumerate(FOAM[:2]):
        f = stage / 2.0
        far = np.clip(out / ((0.205 - 0.085 * f) * (1 + 0.22 * drift)), 0, 2)                    # how far back it goes
        wide = 0.05 + 0.42 * f + (0.72 - 0.22 * f) * far ** (0.85 - 0.25 * f)                    # its bubbles open with age, and further out
        lace = soft(wide - 0.13, wide + 0.15, big + 0.05 * fine) * soft(wide * 0.80 - 0.17, wide * 0.80 + 0.13, mid + 0.06 * fine) * soft(wide * 0.55 - 0.2, wide * 0.55 + 0.2, small)
        lace *= soft(1.1, 0.35, far) * np.clip(0.86 - 0.30 * f + 0.14 * drift + 0.08 * fine, 0.15, 1)
        lip = np.exp(-((out - 0.0042) / (0.0044 - 0.0012 * f)) ** 2) * (1 - 0.12 * f)
        foam = np.clip(ndi.gaussian_filter(np.maximum(lace * soft(-0.001, 0.003, out), lip), 0.45 * k), 0, 1)
        # its shadow: close under it at the edge, further from it and softer where the water is deeper
        near, deep = (ndi.gaussian_filter(ndi.shift(foam, (a * w * Q, b * w * Q), order=1), s * k) for a, b, s in ((0.011, 0.007, 1.1), (0.022, 0.014, 2.4)))
        t = soft(0.02, 0.16, out)
        shadow = (near * (1 - t) + deep * t) * SHADOW * (out > -0.02)
        rows = round(high * w)
        fade = soft(high, high - 0.03, np.arange(rows)[:, None] / w)
        made.append((low(foam)[:rows] * fade, low(shadow)[:rows] * fade))
    return made


def shallows(w):
    hi, k = round(THIN * w), w / 454.0
    Y, X = np.mgrid[0:hi, 0:w].astype(np.float32) / w
    out = Y - (EDGE - SLOPE * (X - 0.5) - lobes(w)[None, :])
    swell = mist(np.random.default_rng(5), (hi, w), (9 * k, 40 * k))
    return np.clip(soft(-0.002, 0.012, out) * (0.30 + 0.24 * soft(0, 0.035, out)) * soft(THIN - EDGE - 0.055, 0.035, out) * (1 + 0.16 * swell), 0, 1)


def surface(w):
    """The surface as the sky lights it: the near sides of its ripples bright, the far sides dark, and here and there a glint
    of the Sun itself. How bright and how dark."""
    hi, wi, k = round(DEEP * w) * Q, round(WIDE * w) * Q, Q * w / 454.0
    rng = np.random.default_rng(4)
    Y, X = np.mgrid[0:hi, 0:wi].astype(np.float32) / (Q * w)
    e = Y + SLOPE * (X - WIDE / 2)
    z = mist(rng, (hi, wi), (4.6 * k, 15 * k)) + 0.5 * mist(rng, (hi, wi), (2.6 * k, 8 * k)) + 1.1 * mist(rng, (hi, wi), (10 * k, 34 * k))
    for i in range(wi):                                          # they lie along the shore
        z[:, i] = np.roll(z[:, i], -int(SLOPE * (i - wi / 2)))
    s = np.gradient(z, axis=0)
    s /= s.std()
    # the Sun is on some of it and not on the rest, in long pieces and in points
    sun = mist(rng, (hi, wi), (20 * k, 44 * k))
    points = mist(rng, (hi, wi), (1.3 * k, 2.8 * k))
    thin = np.gradient(mist(rng, (hi, wi), (1.7 * k, 7.5 * k)) + 0.6 * z / z.std(), axis=0)
    thin /= thin.std()
    lit = np.maximum(soft(0.6, 2.4, s) * 0.24, soft(1.7, 3.2, thin + 0.45 * s + 0.35 * sun) * 0.66)
    lit = np.maximum(lit, soft(2.7, 3.6, points + 0.5 * thin + 0.6 * sun) * 0.85)
    fade = soft(0.012, 0.10, e - EDGE) * soft(DEEP - 0.03, DEEP - 0.135, e)      # in behind the edge, and out where the next one down begins
    return low(lit * fade), low(soft(-0.5, -2.2, s) * 0.24 * fade)


def resting(w):
    """The edge at rest: foam gathered in some places and hardly any in others, never a drawn line; what is left of an older
    one behind it; and the thin film's dark rim on the sand. Its light and its shadow."""
    hi, wi, k = round(FOAM[2] * w) * Q, w * Q, Q * w / 454.0
    Y, X = np.mgrid[0:hi, 0:wi].astype(np.float32) / (Q * w)
    x = X - 0.5
    rng = np.random.default_rng(31)
    out = Y - (EDGE - SLOPE * x - lobes(wi)[None, :]) + 0.0032 * mist(rng, (hi, wi), 14 * k) + 0.0016 * mist(rng, (hi, wi), 4 * k)
    wx, wy = 0.007 * mist(rng, (hi, wi), 12 * k), 0.007 * mist(rng, (hi, wi), 12 * k)
    along = Y + SLOPE * x
    much = ndi.gaussian_filter1d(rng.standard_normal(wi).astype(np.float32), 46 * k, mode="wrap")
    much = np.clip(0.60 + 0.42 * much / much.std(), 0.14, 1.2)[None, :]
    fine = mist(rng, (hi, wi), 1.4 * k)
    big, mid, small = (holes(rng, X * a + wx, along * b + wy, s) for a, b, s in ((0.75, 1.10, 0.030), (0.90, 1.15, 0.0135), (1.0, 1.0, 0.0065)))
    far = np.clip(out / (0.020 + 0.088 * much * (1 + 0.25 * mist(rng, (hi, wi), (8 * k, 22 * k)))), 0, 2)
    wide = 0.12 + 0.66 * far ** 0.75
    lace = soft(wide - 0.12, wide + 0.14, big + 0.05 * fine) * soft(wide * 0.8 - 0.16, wide * 0.8 + 0.12, mid + 0.06 * fine) * soft(wide * 0.6 - 0.2, wide * 0.6 + 0.2, small)
    lace *= soft(1.15, 0.5, far) * soft(-0.001, 0.003, out) * np.clip(0.35 + 0.75 * much, 0, 1)
    thick = 0.0014 + 0.0030 * much
    lip = np.exp(-np.clip((out - thick) / thick, -9, 9) ** 2) * np.clip(0.18 + 0.85 * much, 0, 1) * np.clip(0.85 + 0.25 * fine, 0.3, 1)
    back = out - 0.082 - 0.016 * mist(rng, (hi, wi), (12 * k, 26 * k))
    old = np.exp(-(back / 0.0070) ** 2) * soft(0.30, 0.62, mid) * soft(0.2, 0.5, small) * np.clip(0.95 - 0.6 * much, 0.12, 0.7)     # where the edge has least
    foam = np.clip(ndi.gaussian_filter(np.maximum(np.maximum(lace, lip), old), 0.45 * k), 0, 1)
    near, deep = (ndi.gaussian_filter(ndi.shift(foam, (a * w * Q, b * w * Q), order=1), s * k) for a, b, s in ((0.011, 0.007, 1.2), (0.024, 0.014, 2.6)))
    t = soft(0.02, 0.12, out)
    shadow = np.maximum((near * (1 - t) + deep * t) * 0.6 * (out > -0.02), 0.45 * np.exp(-np.clip(-out, 0, 1) / 0.006) * (out < 0.002))
    fade = soft(FOAM[2], FOAM[2] - 0.03, np.arange(hi // Q)[:, None] / w)
    return low(foam) * fade, low(shadow) * fade


def pictures(w, grained):
    """Every picture by its name, RGBA; `grained` is how an alpha is made ready for the sixteen steps a watch keeps of it."""
    out = {}
    both = [(f"foam{i}", *it) for i, it in enumerate(foams(w) + [resting(w)])] + [("surface", *surface(w))]
    for i, (name, light, dark) in enumerate(both):
        a = 1 - (1 - light) * (1 - dark)                         # the light lies over the dark; tinted, the dark stays black
        c = light / np.maximum(a, 1e-4) * 255
        out[name] = np.dstack([c, c, c, grained(a, 20 + i)])
    a = shallows(w)
    out["shallows"] = np.dstack([np.full(a.shape, 255)] * 3 + [grained(a, 8)])
    return {name: Image.fromarray(np.clip(im, 0, 255).round().astype(np.uint8), "RGBA") for name, im in out.items()}
