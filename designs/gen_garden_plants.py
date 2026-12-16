#!/usr/bin/env python3
"""Garden (design #83): the plants, as drawings, and the stages they are
baked at. The free face's two regions are here, Cottage (eleven plants,
the owner's lavender and goldenrod among them) and Desert (seven); the
drawing moves every plant is made of are too.

Every plant is drawn as plant(d, x, y, s, g, f): rooted at (x, y), growing
up (towards smaller y), full grown about s tall. g is growth 0..1 (the
day's steps against the goal), f is flowering 0..1 (steps past the goal).

The watch draws none of this: each plant is a picture at each of nine
stages (STAGES), six of growth and three of flower and fruit, and the
day's steps pick the stage (stage()). Standby shows the outline of the
plant as grown (resting(): never past the sixth picture, so the flowers,
the fruit and the visitors, which would light too much, wait for a look). preview_garden.py draws the face
from the same pictures.
"""
import math
import random

from PIL import Image, ImageChops, ImageDraw, ImageFilter

G1 = (64, 150, 84)
G2 = (40, 112, 66)
G3 = (110, 176, 90)
SAGE = (120, 150, 120)
BLUEG = (96, 150, 140)
CACT = (70, 160, 112)
CACT_DK = (44, 116, 80)
BARK = (120, 86, 60)
BARK_DK = (88, 62, 44)
WHITE = (240, 236, 222)
YEL = (246, 200, 70)
GOLD = (236, 170, 40)
ORANGE = (240, 128, 50)
RED = (214, 58, 60)
PINK = (240, 120, 160)
BLOSSOM = (248, 186, 206)
PURPLE = (150, 100, 200)
LAV = (160, 130, 210)
BLUE = (90, 120, 220)
BUD = (140, 120, 180)
LAV2, LAV_TIP = (155, 127, 224), (201, 180, 255)
MOUND, MOUND_DK = (143, 169, 140), (112, 140, 112)
GOLD2, GOLD_LT, OLIVE = (244, 204, 50), (255, 224, 106), (176, 170, 70)
ALLIUM, ALLIUM_DK, ALLIUM_LT = (156, 104, 222), (98, 58, 164), (212, 180, 252)
HEART, HEART_LT = (236, 84, 140), (250, 160, 196)
DELPH, DELPH_DK, DELPH_LT = (96, 130, 244), (62, 88, 200), (150, 178, 252)
PEONY, PEONY_DK, PEONY_LT = (244, 150, 186), (220, 98, 148), (253, 210, 224)
POPPY, POPPY_DK, POPPY_LT = (250, 142, 32), (226, 92, 20), (255, 196, 70)


def rot(pts, x, y, a):
    ca, sa = math.cos(a), math.sin(a)
    return [(x + px * ca - py * sa, y + px * sa + py * ca) for px, py in pts]


def W(s, k):
    return max(1, int(s * k))


def leaf(d, x, y, a, l, w, fill, vein=None, sharp=0.8):
    pts = [(t / 20 * l, math.sin(math.pi * t / 20) ** sharp * w / 2) for t in range(21)]
    pts += [(t / 20 * l, -math.sin(math.pi * t / 20) ** sharp * w / 2) for t in range(20, -1, -1)]
    d.polygon(rot(pts, x, y, a), fill=fill)
    if vein:
        d.line([(x, y), (x + 0.85 * l * math.cos(a), y + 0.85 * l * math.sin(a))], fill=vein, width=max(1, int(w * 0.08)))


def spike(d, x, y, a, l, w, fill):
    """A narrow pointed leaf: agave, aloe, iris."""
    pts = [(0, -w / 2), (l, 0), (0, w / 2)]
    d.polygon(rot(pts, x, y, a), fill=fill)


def blossom(d, x, y, r, col, centre, n=5):
    for i in range(n):
        a = 2 * math.pi * i / n
        cx, cy = x + r * 0.6 * math.cos(a), y + r * 0.6 * math.sin(a)
        d.ellipse((cx - r * 0.5, cy - r * 0.5, cx + r * 0.5, cy + r * 0.5), fill=col)
    if centre:
        d.ellipse((x - r * 0.3, y - r * 0.3, x + r * 0.3, y + r * 0.3), fill=centre)


def dot(d, x, y, r, col):
    d.ellipse((x - r, y - r, x + r, y + r), fill=col)


def stem(d, pts, col, w):
    d.line(pts, fill=col, width=max(1, int(w)), joint="curve")


def bow(p0, p1, p2, n=14):
    """A stem that bows: the points of a curve from p0 to p2, pulled towards p1."""
    return [((1 - u) ** 2 * p0[0] + 2 * u * (1 - u) * p1[0] + u * u * p2[0],
             (1 - u) ** 2 * p0[1] + 2 * u * (1 - u) * p1[1] + u * u * p2[1]) for u in (i / n for i in range(n + 1))]


def cut(d, x, y, a, l, w, fill, parts=3, spread=0.55):
    """A leaf cut into leaflets (peony, delphinium, bleeding heart): a stalk and a hand of them at its end."""
    hx, hy = x + l * 0.42 * math.cos(a), y + l * 0.42 * math.sin(a)
    d.line([(x, y), (hx, hy)], fill=fill, width=max(1, int(w * 0.22)))
    for i in range(parts):
        turn = (i - (parts - 1) / 2) * spread
        leaf(d, hx, hy, a + turn, l * (0.62 if turn else 0.7), w, fill)


SPROUT = 0.42               # no plant starts shorter than this share of its full height


def H(s, g, lo=0.35):
    lo = max(lo, SPROUT)
    return s * (lo + (1 - lo) * g)


def grew(g):
    """The growth stage a g stands for: 0 (a sprout) to 5 (the goal)."""
    return max(0, min(5, int(g * 5 + 0.5)))


def past(f):
    """The stage past the goal an f stands for: 0 (not yet) to 3 (the finale)."""
    return max(0, min(3, int(f * 3 + 0.5)))


# ---------------------------------------------------------------- visitors
# What comes to a plant in its last stage. Each is big enough to be a patch
# of its own colour on the small far plants. A visitor is not part of its
# plant's picture: the plant is baked without it (sprite), where it would be
# is kept (visitors) and it is its own small picture (visitor_sprite), so
# the face sets it down upright however the plant is turned, and leaves it
# out at night.

_HELD = None                # while a plant is drawn without its visitors: where they would have been


def visitor(draw):
    """A visitor's drawing: drawn in place, or only noted while a plant's visitors are held."""
    def drawn(d, x, y, r, *a, **kw):
        if _HELD is not None:
            _HELD.append((draw.__name__, x, y, r, a, kw))
            return
        draw(d, x, y, r, *a, **kw)
    drawn.__name__, drawn.__doc__, drawn.plain = draw.__name__, draw.__doc__, draw
    return drawn


@visitor
def bee(d, x, y, r, face=1):
    """A bee in flight, about 2r long."""
    for dx in (0.0, -0.45):
        d.ellipse((x + face * r * dx - r * 0.45, y - r * 1.05, x + face * r * dx + r * 0.45, y - r * 0.25), fill=(226, 234, 240))
    d.ellipse((x - r, y - r * 0.55, x + r, y + r * 0.55), fill=YEL)
    d.rectangle((x - r * 0.3, y - r * 0.5, x + r * 0.1, y + r * 0.5), fill=(50, 40, 30))
    dot(d, x + face * r * 0.85, y, r * 0.36, (50, 40, 30))


@visitor
def butterfly(d, x, y, r, col, body=(30, 24, 24)):
    """A butterfly with its wings open, about 2r across."""
    for a, k in ((-0.75, 1.0), (math.pi + 0.75, 1.0), (0.55, 0.72), (math.pi - 0.55, 0.72)):
        leaf(d, x, y, a, r * k, r * k * 0.85, col)
    d.line([(x, y - r * 0.45), (x, y + r * 0.45)], fill=body, width=W(r, 0.18))


@visitor
def bird(d, x, y, r, col, belly=None, face=1):
    """A small bird perched with its feet at (x, y), about 2r long."""
    cy = y - r * 0.8
    d.line([(x, cy), (x, y)], fill=(150, 130, 100), width=W(r, 0.12))
    d.polygon([(x - face * r * 0.5, cy - r * 0.2), (x - face * r * 1.6, cy + r * 0.4), (x - face * r * 0.4, cy + r * 0.4)], fill=col)
    d.ellipse((x - r * 0.85, cy - r * 0.6, x + r * 0.85, cy + r * 0.6), fill=col)
    if belly:
        d.ellipse((x - r * 0.35 + face * r * 0.2, cy - r * 0.1, x + r * 0.35 + face * r * 0.2, cy + r * 0.55), fill=belly)
    hx, hy = x + face * r * 0.7, cy - r * 0.6
    d.polygon([(hx + face * r * 0.3, hy - r * 0.15), (hx + face * r * 0.9, hy + r * 0.05), (hx + face * r * 0.3, hy + r * 0.22)], fill=(236, 170, 60))
    dot(d, hx, hy, r * 0.46, col)
    dot(d, hx + face * r * 0.14, hy - r * 0.08, r * 0.12, (20, 20, 20))


@visitor
def hummingbird(d, x, y, r, face=1):
    """A hummingbird hovering, its beak towards `face`, about 2.5r long."""
    leaf(d, x - face * r * 0.2, y - r * 0.1, -1.57 - face * 0.55, r * 1.3, r * 0.6, (196, 226, 216))
    a = math.atan2(-0.5, face)
    leaf(d, x - face * r * 0.9, y + r * 0.5, a, r * 1.8, r * 0.7, (60, 170, 120))
    hx, hy = x + face * r * 0.6, y - r * 0.3
    d.line([(hx, hy), (hx + face * r * 1.1, hy - r * 0.05)], fill=(210, 210, 200), width=W(r, 0.1))
    dot(d, hx, hy, r * 0.34, (60, 170, 120))
    dot(d, hx - face * r * 0.05, hy + r * 0.3, r * 0.24, (220, 60, 100))


@visitor
def dragonfly(d, x, y, r, col):
    """A dragonfly, about 2r long."""
    wx, wy = x + r * 0.35, y - r * 0.1
    for a, k in ((-1.25, 0.95), (-1.9, 0.95), (1.3, 0.6), (1.85, 0.6)):
        leaf(d, wx, wy, a, r * k, r * 0.28, (200, 222, 232))
    d.line([(x - r, y + r * 0.25), (x + r * 0.8, y - r * 0.2)], fill=col, width=W(r, 0.2))
    dot(d, x + r * 0.85, y - r * 0.22, r * 0.2, col)


@visitor
def frog(d, x, y, r):
    """A tree frog sitting at (x, y), about 2r wide."""
    lime = (150, 216, 70)
    for side in (-1, 1):
        dot(d, x + side * r * 0.95, y + r * 0.4, r * 0.26, ORANGE)
        dot(d, x + side * r * 0.5, y - r * 0.6, r * 0.36, lime)
    d.ellipse((x - r, y - r * 0.6, x + r, y + r * 0.5), fill=lime)
    for side in (-1, 1):
        dot(d, x + side * r * 0.5, y - r * 0.68, r * 0.18, (220, 50, 40))


# ================================================================ cottage
# Each plant by its stages: 0 to 4 growing, 5 at the goal (in bud, its colour
# showing), then 6 the first flowers, 7 full flower, 8 the finale.

def tulip(d, x, y, s, g, f):
    """Three tulips, one stem at a time; closed in colour at the goal; two
    open wide, then all three; at the end they flare and drop petals."""
    n, p = grew(g), past(f)
    full = H(s, g, 0.3)
    for k, (dx, hh, col) in enumerate(((0.04, 1.0, YEL), (-0.11, 0.85, RED), (0.17, 0.75, PINK))):
        age = n - 2 * k
        if age < 0:
            break
        h = full * hh * (1.0 if k == 0 else min(1.0, 0.6 + 0.2 * age))     # the first stem is as tall as the plant from the start
        bx, fx = x + dx * s, x + dx * s * 0.3
        stem(d, [(fx, y), (bx, y - h)], G2, s * 0.018)
        leaf(d, fx, y, -1.57 + dx * 3 - 0.25, h * 0.5, s * 0.09, G1)
        if age >= 1:
            leaf(d, fx, y, -1.57 + dx * 3 + 0.3, h * 0.4, s * 0.08, G2)
        top = y - h
        if n < 5:
            r = s * (0.026 + 0.005 * min(age, 4))
            d.ellipse((bx - r, top - r * 2.2, bx + r, top + r * 0.4), fill=G3)
        elif p == 0 or (p == 1 and k > 1):
            r = s * 0.042
            d.ellipse((bx - r, top - r * 3.0, bx + r, top + r * 0.4), fill=col)
            d.chord((bx - r, top - r * 1.0, bx + r, top + r * 0.6), 0, 180, fill=G3)
        elif p < 3:
            r = s * (0.082 if p == 1 else 0.09)
            d.chord((bx - r, top - r * 1.3, bx + r, top + r * 0.9), 0, 180, fill=col)
            d.polygon([(bx - r, top), (bx - r * 0.6, top - r * 1.3), (bx, top - r * 0.4), (bx + r * 0.6, top - r * 1.3), (bx + r, top)], fill=col)
        else:
            r = s * 0.085
            for a in (-2.5, -0.64, -1.57):
                leaf(d, bx, top + r * 0.3, a, r * 2.0, r * 1.05, col)
            dot(d, bx, top - r * 0.15, r * 0.32, (60, 40, 30))
    if p == 3:
        for dx, col, a in ((-0.22, RED, 0.2), (0.3, PINK, 2.9), (0.12, YEL, 0.1), (-0.05, RED, 3.0)):
            leaf(d, x + dx * s, y + s * 0.012, a, s * 0.075, s * 0.04, col)


def lavender(d, x, y, s, g, f):
    """A mound of grey leaves that fills out, then stems that rise through
    it, each a little its own length and lean; tight grey-purple buds at
    the goal; beaded spikes on the middle stems, then on all of them,
    longer and paler at the tip; at the end the longest spikes and two
    bees."""
    n, p = grew(g), past(f)
    rnd = random.Random(7)             # the same bush at every size and stage
    lean = [rnd.uniform(-0.05, 0.05) for _ in range(9)]
    reach = [rnd.uniform(0.86, 1.12) for _ in range(9)]
    tilt = [rnd.uniform(-0.12, 0.12) for _ in range(12)]
    full = s * 0.86
    h = full * (0.50, 0.60, 0.70, 0.80, 0.90, 1.0)[n]
    order = (4, 2, 6, 3, 5, 1, 7, 0, 8)
    stems = order[:(1, 2, 3, 5, 7, 9)[n]]
    tips = {}
    for k in sorted(stems, key=lambda k: -abs(k - 4)):       # the outer ones first, the middle in front
        a = -1.57 + (k - 4) * 0.112 + lean[k]
        l = h * reach[k] * (1 - 0.018 * (k - 4) ** 2)
        bend = (k - 4) * 0.012
        mid = (x + 0.5 * l * math.cos(a - bend), y + 0.5 * l * math.sin(a - bend))
        top = (x + l * math.cos(a), y + l * math.sin(a))
        stem(d, [(x, y), mid, top], SAGE, s * 0.011)
        tips[k] = (mid, top, l)
    # the mound: narrow grey leaves fanned low, more of them each stage
    leaves = (4, 6, 8, 10, 12, 12)[n]
    size = s * (0.22, 0.24, 0.26, 0.28, 0.29, 0.30)[n]
    for j in range(leaves):
        a = -1.57 + (j - (leaves - 1) / 2) * (2.3 / max(1, leaves - 1)) + tilt[j]
        leaf(d, x, y, a, size * (1.0 if j % 2 else 0.82), s * 0.03, MOUND if j % 2 else MOUND_DK)
    if n < 4:
        return
    for k, (mid, top, l) in tips.items():
        ux, uy = top[0] - mid[0], top[1] - mid[1]
        norm = math.hypot(ux, uy) or 1
        ux, uy = ux / norm, uy / norm
        inner = abs(k - 4) <= 2
        if n == 4:                      # a green-grey bud tip
            dot(d, top[0], top[1], s * 0.013, MOUND)
            continue
        if p == 0 or (p == 1 and not inner):
            beads, r0, r1, span, col, tip = 3, 0.017, 0.011, 0.13, BUD, BUD
        elif p == 1:
            beads, r0, r1, span, col, tip = 5, 0.022, 0.012, 0.22, LAV2, LAV2
        elif p == 2:
            beads, r0, r1, span, col, tip = 6, 0.024, 0.012, 0.28, LAV2, LAV_TIP
        else:
            beads, r0, r1, span, col, tip = 7, 0.027, 0.013, 0.34, LAV2, LAV_TIP
        for j in range(beads):          # from the foot of the spike to its tip, past the stem's end
            t = j / (beads - 1)
            at = -span * 0.7 + span * t
            dot(d, top[0] + ux * s * at, top[1] + uy * s * at, s * (r0 + (r1 - r0) * t), tip if t > 0.7 else col)
    if p == 3:
        bee(d, x - full * 0.44, y - full * 1.1, s * 0.06)
        bee(d, x + full * 0.62, y - full * 0.84, s * 0.055, -1)


def sunflower(d, x, y, s, g, f):
    """A stem that gains a leaf a stage; a green head, then yellow showing
    at the goal; the flower open, then bigger with a second on a side
    shoot; at the end a heavy head of seed with a bird on it."""
    n, p = grew(g), past(f)
    h = H(s, g, 0.25) * 0.9
    lean = s * 0.03
    stem(d, [(x, y), (x + lean, y - h * 0.5), (x, y - h)], G2, s * 0.025)
    kl = 0.6 + 0.4 * g
    for k, t in enumerate((0.2, 0.36, 0.5, 0.63, 0.75, 0.86)[:n + 1]):
        leaf(d, x + lean * math.sin(math.pi * t), y - h * t, -0.6 if k % 2 else -2.5, s * 0.17 * kl, s * 0.1 * kl, G1, vein=G2)
    hx, hy = x, y - h
    if n < 4:
        dot(d, hx, hy, s * (0.03 + 0.005 * n), G3)
        return
    if n == 4 or p == 0:
        for i in range(10):
            leaf(d, hx, hy, 2 * math.pi * i / 10, s * 0.085, s * 0.04, G1)
        if n == 5:
            for i in range(10):
                leaf(d, hx, hy, 2 * math.pi * (i + 0.5) / 10, s * 0.07, s * 0.035, YEL)
        dot(d, hx, hy, s * 0.042, G3 if n == 4 else (120, 130, 60))
        return
    def head(cx, cy, r_out, r_in):
        for i in range(14):
            a = 2 * math.pi * i / 14
            leaf(d, cx + s * r_in * 0.7 * math.cos(a), cy + s * r_in * 0.7 * math.sin(a), a, s * (r_out - r_in * 0.7), s * r_out * 0.3, YEL)
        dot(d, cx, cy, s * r_in, (96, 60, 32))

    if p >= 2:                          # a second flower on a side shoot
        sx, sy = x + s * 0.15, y - h * 0.66
        stem(d, [(x + lean * 0.8, y - h * 0.5), (sx, sy)], G2, s * 0.016)
        head(sx, sy, 0.09, 0.04)
    r_out, r_in = ((0.165, 0.075), (0.19, 0.085), (0.19, 0.115))[p - 1]
    head(hx, hy, r_out, r_in)
    if p == 3:
        dot(d, hx, hy, s * r_in * 0.6, (58, 36, 22))
        bird(d, hx - s * r_out * 0.55, hy - s * r_out * 0.78, s * 0.075, (96, 150, 220), (240, 236, 222), face=-1)


def foxglove(d, x, y, s, g, f):
    """A rosette, then a spire of green buds from the top down; pink buds at
    the goal; bells opening from the bottom up; at the end a second spire
    and a bee."""
    n, p = grew(g), past(f)
    kl = 0.7 + 0.3 * g
    for a in (-2.8, -0.35, -2.4, -0.75)[:(2, 3, 4, 4, 4, 4)[n]]:
        leaf(d, x, y, a, s * 0.22 * kl, s * 0.09 * kl, G1, vein=G2)
    if n == 0:
        for a, l in ((-1.85, 0.19), (-1.3, 0.22)):      # two young leaves held up
            leaf(d, x, y, a, s * l, s * 0.1, G3, vein=G1)
        top = y - H(s, g, 0.2) * 0.98                   # and the shoot that will be the spire, bare
        stem(d, [(x, y), (x, top)], G2, s * 0.018)
        d.ellipse((x - s * 0.018, top - s * 0.03, x + s * 0.018, top + s * 0.012), fill=G3)
        return

    def spire(bx, h, buds, bells, k_r):
        stem(d, [(bx, y), (bx, y - h)], G2, s * 0.018)
        for k in range(9 - buds, 9):
            t = 0.4 + 0.58 * k / 8
            yy = y - h * t
            side = 1 if k % 2 else -1
            r = s * k_r * (1 - 0.45 * (t - 0.4) / 0.58)
            if k < bells:
                d.ellipse((bx + side * r * 1.2 - r * 1.25, yy - r * 0.5, bx + side * r * 1.2 + r * 1.25, yy + r * 1.3), fill=(200, 110, 190))
                dot(d, bx + side * r * 1.95, yy + r * 0.75, r * 0.42, (240, 196, 232))
            else:
                r *= 0.55
                d.ellipse((bx + side * r * 0.6 - r, yy - r * 0.8, bx + side * r * 0.6 + r, yy + r * 1.2), fill=(226, 170, 210) if n == 5 else G3)

    if p == 3:
        spire(x - s * 0.17, H(s, g, 0.2) * 0.6, 9, 9, 0.036)
    spire(x, H(s, g, 0.2), (0, 1, 3, 5, 7, 9)[n], (0, 3, 6, 9)[p], 0.05)
    if p == 3:
        bee(d, x + s * 0.2, y - s * 0.62, s * 0.06, -1)


def rose(d, x, y, s, g, f):
    """A bush that gains canes; red-tipped buds at the goal; three roses
    wide open, then five; at the end full-blown ones and petals on the
    ground."""
    n, p = grew(g), past(f)
    h = H(s, g, 0.3) * 0.72
    kl = 0.7 + 0.3 * g
    tips = []
    for k in (2, 1, 3, 0, 4)[:(2, 3, 3, 4, 5, 5)[n]]:
        a = -1.57 + (k - 2) * 0.35
        ex, ey = x + h * math.cos(a), y + h * math.sin(a)
        stem(d, [(x, y), (ex, ey)], (70, 100, 60), s * 0.015)
        tips.append((k, ex, ey))
        for j in range((1, 1, 2, 2, 3, 3)[n]):
            t = 0.4 + 0.2 * j
            for turn in (0.8, -0.8):
                leaf(d, x + h * t * math.cos(a), y + h * t * math.sin(a), a + turn, s * 0.075 * kl, s * 0.045 * kl, (60, 120, 70))
    red, deep = (206, 44, 74), (140, 20, 50)
    for k, tx, ty in tips:
        if n < 5:
            dot(d, tx, ty, s * (0.016 + 0.003 * n), (90, 130, 70))
        elif p == 0 or (p == 1 and k not in (1, 2, 3)):
            r = s * 0.03
            d.ellipse((tx - r * 0.75, ty - r * 2.3, tx + r * 0.75, ty), fill=red)
            dot(d, tx, ty, r, (90, 130, 70))
        else:
            r = s * (0.074, 0.076, 0.086)[p - 1]
            dot(d, tx, ty, r, red)
            d.arc((tx - r * 0.6, ty - r * 0.6, tx + r * 0.6, ty + r * 0.6), 200, 520, fill=deep, width=W(r, 0.16))
            if p == 3:
                dot(d, tx, ty, r * 0.3, (240, 130, 150))
    if p == 3:
        for dx, a in ((-0.34, 0.2), (-0.14, 2.9), (0.16, 0.1), (0.36, 3.0)):
            leaf(d, x + dx * s, y + s * 0.012, a, s * 0.07, s * 0.04, red)


def tomato(d, x, y, s, g, f):
    """A seedling that gains a leaf a stage and a cane once it needs one;
    yellow blossom at the goal; a truss of full-size tomatoes, the first
    turning; then most of them orange; then all ripe and red."""
    n, p = grew(g), past(f)
    h = H(s, g, 0.25)
    if n >= 2:
        stem(d, [(x + s * 0.08, y), (x + s * 0.08, y - h - s * 0.08)], (150, 120, 84), s * 0.014)
    stem(d, [(x, y), (x + s * 0.04, y - h * 0.5), (x, y - h)], G2, s * 0.02)
    kl = 0.6 + 0.4 * g
    for a in (-2.2, -0.95):
        leaf(d, x, y - h, a, s * 0.12 * max(kl, 0.85), s * 0.075 * max(kl, 0.85), G3)
    for k, t in enumerate((0.2, 0.36, 0.5, 0.63, 0.76)[:n]):
        leaf(d, x + s * 0.04 * math.sin(math.pi * t), y - h * t, -0.5 if k % 2 else -2.6, s * 0.14 * kl, s * 0.085 * kl, G1)
    sites = [(x + side * s * 0.085, y - h * t) for side, t in ((-1, 0.3), (1, 0.43), (-1, 0.57), (1, 0.7), (-1, 0.83))]
    if n == 4:
        for px, py in sites[:3]:
            dot(d, px, py, s * 0.02, G3)
    elif n == 5 and p == 0:
        for px, py in sites[:4]:
            blossom(d, px, py, s * 0.036, YEL, GOLD)
    elif p >= 1:
        count, r = ((4, 0.058), (5, 0.062), (5, 0.068))[p - 1]
        for i, (px, py) in enumerate(sites):
            if i >= count:
                blossom(d, px, py, s * 0.034, YEL, GOLD)
                continue
            if p == 1:
                col = (240, 150, 60) if i == 0 else (150, 204, 90)
            elif p == 2:
                col = RED if i == 0 else ((240, 150, 60) if i < 4 else (150, 204, 90))
            else:
                col = RED
            dot(d, px, py + s * r * 0.5, s * r, col)
            if p == 3:
                for a in (-2.4, -1.57, -0.74):
                    leaf(d, px, py + s * r * -0.35, a, s * r * 0.7, s * r * 0.3, G2)


def goldenrod(d, x, y, s, g, f):
    """One stem, then two, then three, in leaf; olive bud sprays at the
    goal; then a panicle a stem: a few short gold sprays, long arching
    ones, and at the end the fullest plumes with seed drifting off."""
    n, p = grew(g), past(f)
    full = H(s, g, 0.3)
    fluff = (250, 232, 150)            # seed, pale gold: never the time's own colour beside the time
    for i, k in enumerate((1, 0, 2)):
        age = n - (0, 1, 3)[i]
        if age < 0:
            break
        dx = (k - 1) * 0.09
        h = full * (0.98 if k == 1 else 0.84) * (1.0 if i == 0 else min(1.0, 0.7 + 0.15 * age))
        top = (x + dx * s, y - h)
        stem(d, [(x, y), (x + dx * s * 0.5, y - h * 0.5), top], G2, s * 0.014)
        for j in range(min(5, 2 + age)):
            leaf(d, x + dx * s * (0.25 + 0.12 * j), y - h * (0.16 + 0.11 * j), -1.57 + (0.9 if j % 2 else -0.9), s * 0.1, s * 0.024, G1)
        if n < 5:
            continue
        # the panicle: sprays leave the top of the stem to either side and arch over
        sprays, reach, r0, col = ((2, 0.07, 0.02, OLIVE), (3, 0.12, 0.026, GOLD2), (4, 0.19, 0.03, GOLD2), (5, 0.22, 0.032, GOLD2))[p]
        if k != 1:
            reach *= 0.85
        for j in range(sprays):
            side = (1 if j % 2 else -1) * (1 if k != 0 else -1)
            down = h * 0.085 * j                     # each spray leaves a little lower than the last
            ox, oy = top[0] - dx * s * 0.5 * (down / h), top[1] + down
            far = reach * (1.0, 0.7)[(j // 2) % 2]    # long and short by turns: a plume with a point, not stripes, when it is turned
            beads = 3 + int(far * 22)
            for b in range(beads):
                t = (b + 1) / beads
                px = ox + side * s * far * t
                py = oy - s * far * 0.42 * math.sin(math.pi * 0.85 * t) + s * far * 0.30 * t * t
                dot(d, px, py, s * r0 * (1 - 0.45 * t), GOLD_LT if (col == GOLD2 and b % 3 == 1) else col)
        dot(d, top[0], top[1] - s * r0 * 0.6, s * r0 * 0.9, col)
    if p == 3:
        for ddx, ddy, r in ((0.34, 1.0, 0.02), (0.44, 1.1, 0.017), (0.27, 1.16, 0.015), (0.5, 0.96, 0.013)):
            dot(d, x + ddx * s, y - full * ddy, s * r, fluff)


def allium(d, x, y, s, g, f):
    """Strap leaves and one bare stem that climbs, a pointed sheath at its
    tip; a second stem, then a third; the sheaths split purple at the goal;
    a globe of stars on the tall stem, then on two, bigger; at the end
    three globes and an orange butterfly."""
    n, p = grew(g), past(f)
    full = H(s, g, 0.3) * 0.88
    for j, a in enumerate((-2.62, -0.52, -2.2, -0.95, -2.9, -0.24)[:(2, 3, 4, 5, 6, 6)[n]]):
        l = s * (0.27 + 0.014 * n) * (1.0 if j < 2 else 0.84)
        if j in (2, 3) and n >= 3:      # two held higher, as the straps of a grown clump are
            a, l = (-1.98, -1.16)[j - 2], s * 0.3
        leaf(d, x, y, a, l, s * 0.05, G1 if j % 2 else G2, sharp=0.6)

    def globe(cx, cy, r):
        dot(d, cx, cy, r * 0.84, ALLIUM_DK)
        m = 52
        for i in range(m):              # florets on a sunflower's spiral, the outer ones breaking the edge
            u = math.sqrt((i + 0.5) / m)
            a = i * 2.39996
            px, py = cx + r * 0.93 * u * math.cos(a), cy + r * 0.93 * u * math.sin(a)
            lit = -(px - cx) * 0.5 - (py - cy) * 0.85 > r * 0.22
            dot(d, px, py, r * 0.105, ALLIUM_LT if (lit and i % 2) else ALLIUM)

    for k, (dx, hh, first) in enumerate(((0.03, 1.0, 0), (-0.19, 0.74, 2), (0.21, 0.58, 4))):
        age = n - first
        if age < 0:
            break
        h = full * hh * (1.0 if k == 0 else min(1.0, 0.62 + 0.19 * age))
        bx, top = x + dx * s, y - h
        stem(d, bow((x + dx * s * 0.15, y), (x + dx * s * 1.05, y - h * 0.45), (bx, top), 12), G2, s * 0.02)
        if p > k:                       # a globe: the tall stem first, then the next
            globe(bx, top, s * ((0.118, 0.148, 0.158), (0, 0.112, 0.124), (0, 0, 0.1))[k][p - 1])
        elif n == 5:                    # the sheath split, purple showing
            r = s * 0.044
            dot(d, bx, top, r, ALLIUM)
            d.chord((bx - r * 1.1, top - r * 1.1, bx + r * 1.1, top + r * 1.1), 20, 160, fill=G3)
            d.polygon([(bx - r * 0.5, top - r * 0.7), (bx, top - r * 2.3), (bx + r * 0.5, top - r * 0.7)], fill=G3)
        else:                           # the sheath, pointed, fatter each stage
            r = s * (0.022 + 0.005 * min(age, 4))
            d.ellipse((bx - r, top - r * 1.2, bx + r, top + r * 1.2), fill=G3)
            d.polygon([(bx - r * 0.8, top - r * 0.6), (bx, top - r * 3.2), (bx + r * 0.8, top - r * 0.6)], fill=G3)
    if p == 3:
        butterfly(d, x + s * 0.27, y - full * 1.02, s * 0.085, (246, 150, 50))


def bleedingheart(d, x, y, s, g, f):
    """A mound of cut leaves and a red stem that bows out over it, further
    each stage, then a second the other way; green beads under the bows,
    pink at the goal; the hearts open from the near end, then the whole
    string; at the end both strings and a hummingbird."""
    n, p = grew(g), past(f)
    kl = 0.78 + 0.22 * g
    for j, a in enumerate((-2.7, -0.5, -2.2, -1.0, -1.62)[:(3, 4, 5, 5, 5, 5)[n]]):
        cut(d, x, y, a, s * 0.3 * kl, s * 0.075 * kl, G1 if j % 2 else G2)
    cane = (176, 86, 88)

    def heart(hx, hy, k):
        for side in (-1, 1):
            dot(d, hx + side * k * 0.5, hy + k * 0.5, k * 0.58, HEART)
        d.polygon([(hx - k * 1.04, hy + k * 0.7), (hx + k * 1.04, hy + k * 0.7), (hx, hy + k * 1.95)], fill=HEART)
        dot(d, hx - k * 0.48, hy + k * 0.38, k * 0.22, HEART_LT)
        d.ellipse((hx - k * 0.24, hy + k * 1.7, hx + k * 0.24, hy + k * 2.55), fill=WHITE)      # the drop

    def string(side, reach, rise, count, opened, k0, col):
        pts = bow((x, y), (x + side * reach * 0.05, y - rise * 1.62), (x + side * reach, y - rise * 0.62), 48)
        stem(d, pts, cane, s * 0.017)
        run = [0.0]
        for q0, q1 in zip(pts, pts[1:]):
            run.append(run[-1] + math.hypot(q1[0] - q0[0], q1[1] - q0[1]))
        first = run[22]                  # the hearts hang from just before the top of the bow to its tip
        for i in range(count):
            want = first + (run[-1] - first) * (i + 0.35) / (count - 0.3)
            j = min(range(len(run)), key=lambda j: abs(run[j] - want))
            hx, hy = pts[j]
            k = k0 * (1 - 0.09 * i)
            hang = s * (0.022 if i % 2 else 0.075)      # short and long by turns: the hearts hang apart, not as one shape
            d.line([(hx, hy), (hx, hy + hang)], fill=cane, width=W(s, 0.009))
            if i < opened:
                heart(hx, hy + hang, k)
            else:
                d.ellipse((hx - k * 0.42, hy + hang - k * 0.1, hx + k * 0.42, hy + hang + k * 1.35), fill=col)

    rise = H(s, g, 0.3) * 0.94
    bud = HEART if n == 5 else G3
    if n >= 3:
        string(-1, s * (0.2, 0.28, 0.36)[n - 3], rise * 0.68, (0, 2, 4)[n - 3], (0, 0, 1, 4)[p], s * 0.052, bud)
    string(1, s * (0.17, 0.26, 0.35, 0.42, 0.45, 0.46)[n], rise, (0, 0, 2, 3, 5, 5)[n], (0, 3, 5, 5)[p], s * 0.064, bud)
    if p == 3:
        hummingbird(d, x - s * 0.3, y - rise * 1.0, s * 0.085, face=1)


def delphinium(d, x, y, s, g, f):
    """Cut leaves and a spire that climbs in green bud from its tip down;
    the low buds blue at the goal; the florets open up the spire, a third,
    two thirds, then all of it, with a second spire and a yellow
    butterfly."""
    n, p = grew(g), past(f)
    kl = 0.72 + 0.28 * g
    for j, a in enumerate((-2.78, -0.36, -2.36, -0.8)[:(2, 3, 4, 4, 4, 4)[n]]):
        cut(d, x, y, a, s * 0.27 * kl, s * 0.065 * kl, G1 if j % 2 else G2, parts=3, spread=0.8)      # three pointed fingers, spread: five light too much of standby
    ROWS = 11

    def spire(bx, h, buds, opened, blue, k_r):
        stem(d, [(bx, y), (bx, y - h)], G2, s * 0.02)
        for k in range(ROWS - buds, ROWS):
            t = 0.34 + 0.63 * k / (ROWS - 1)
            yy = y - h * t
            r = s * k_r * (1 - 0.62 * (t - 0.34) / 0.63)
            if k >= opened:             # a bud on the stem between the two: a spire in bud, not two strings of beads
                d.ellipse((bx - r * 0.42, yy - r * 1.0, bx + r * 0.42, yy + r * 0.2), fill=DELPH_DK if k < blue else G3)
            for side in ((-1, 1) if k % 2 else (1, -1)):
                ox, oy = bx + side * r * 0.85, yy + side * r * 0.35
                if k < opened:
                    blossom(d, ox, oy, r, DELPH if (k + side) % 3 else DELPH_LT, WHITE)
                elif k < blue:
                    d.ellipse((ox - r * 0.5, oy - r * 0.75, ox + r * 0.5, oy + r * 0.6), fill=DELPH_DK)
                else:
                    d.ellipse((ox - r * 0.42, oy - r * 0.65, ox + r * 0.42, oy + r * 0.5), fill=G3)
        if buds:
            d.ellipse((bx - s * 0.014, y - h - s * 0.03, bx + s * 0.014, y - h + s * 0.01), fill=G3)

    h = H(s, g, 0.25)
    if n <= 1:                          # two young leaves held up, and the shoot bare
        for a, l in ((-1.9, 0.2), (-1.25, 0.23)):
            cut(d, x, y, a, s * l, s * 0.06, G3, parts=3, spread=0.4)
    else:                               # leaves up the foot of the stem
        for t, l, a in ((0.14, 0.17, -0.5), (0.25, 0.13, -2.64)):
            cut(d, x, y - h * t, a, s * l * kl, s * 0.05 * kl, G1, parts=3, spread=0.7)
    if p == 3:
        spire(x - s * 0.07, h * 0.78, ROWS, ROWS - 1, ROWS, 0.046)     # close behind the first: further out it covers a neighbour's flower
    spire(x, h, (0, 2, 4, 6, 9, 11)[n], (0, 4, 8, 10)[p], ROWS if p else (5 if n == 5 else 0), 0.062)
    if p == 3:
        butterfly(d, x + s * 0.25, y - h * 0.8, s * 0.09, (252, 216, 84), body=(70, 60, 40))


def peony(d, x, y, s, g, f):
    """Red shoots, furled, that open into a bush of deep cut leaves; round
    buds like marbles, pink showing at the goal; one ruffled bloom and two
    fat buds; three blooms full; at the end blown wide with gold at their
    hearts and petals let go."""
    n, p = grew(g), past(f)
    h = H(s, g, 0.3) * 0.82
    kl = 0.72 + 0.28 * g
    shoot, bronze = (196, 72, 88), (168, 92, 84)
    deep, mid = (44, 108, 68), (62, 132, 78)
    tips = {}
    for k in (2, 1, 3, 0, 4)[:(3, 3, 4, 5, 5, 5)[n]]:
        a = -1.57 + (k - 2) * (0.16, 0.22, 0.27, 0.3, 0.3, 0.3)[n] + (0.05, -0.05, 0.03, 0.07, -0.04)[k]   # the shoots stand, then the bush opens, no two canes alike
        l = h * (0.76, 0.93, 1.0, 0.85, 0.72)[k]
        ex, ey = x + l * math.cos(a), y + l * math.sin(a)
        stem(d, [(x, y), (ex, ey)], shoot if n < 2 else (58, 104, 62), s * (0.022 if n < 2 else 0.016))
        tips[k] = (ex, ey)
        for j in range((0, 1, 1, 2, 2, 2)[n] - (1 if k in (0, 4) else 0)):       # few leaves and broad: a mass, not a lace
            t = (0.5 if n < 3 else 0.4) + 0.3 * j
            for turn in (0.9, -0.9):
                col = (112, 128, 76) if n == 1 else (mid if (j + k) % 2 else deep)
                cut(d, x + l * t * math.cos(a), y + l * t * math.sin(a), a + turn, s * 0.2 * kl, s * 0.078 * kl, col, spread=0.62)
        if n < 3:                       # a furled tip
            leaf(d, ex, ey, a, s * (0.1, 0.09, 0.07)[n], s * (0.05, 0.045, 0.035)[n], bronze if n == 0 else ((132, 120, 78) if n == 1 else mid))

    if n >= 3:                          # the foot of the bush: a body of leaf over the canes (no holes for standby to draw), cut at its edge
        d.ellipse((x - s * 0.2 * kl, y - h * 0.62, x + s * 0.2 * kl, y - h * 0.1), fill=deep)
        for a, col, l in ((-2.72, deep, 0.26), (-0.46, mid, 0.25), (-2.2, mid, 0.27), (-0.86, deep, 0.24), (-1.42, mid, 0.22), (-1.8, deep, 0.2)):
            cut(d, x, y - h * 0.06, a, s * l * kl, s * 0.085 * kl, col, spread=0.6)      # no two alike: a symmetrical foot reads as a face
        for dx, dy, a in ((-0.08, 0.44, -2.05), (0.07, 0.36, -0.95)):          # and leaves across the body, so it is a bush and not a ball
            cut(d, x + dx * s * kl, y - h * dy, a, s * 0.15 * kl, s * 0.06 * kl, mid, spread=0.6)

    def bloom(cx, cy, r, blown):
        blossom(d, cx, cy, r, PEONY_DK, None, n=9)
        blossom(d, cx, cy - r * 0.05, r * 0.74, PEONY, None, n=7)
        blossom(d, cx, cy - r * 0.1, r * 0.48, PEONY_LT, None, n=5)
        dot(d, cx, cy - r * 0.1, r * (0.32 if blown else 0.13), GOLD if blown else PEONY)
        if blown:
            dot(d, cx, cy - r * 0.1, r * 0.14, YEL)

    def marble(cx, cy, r, pink):
        dot(d, cx, cy, r, G3)
        if pink:
            d.chord((cx - r, cy - r, cx + r, cy + r), 200, 340, fill=PEONY_DK)
            dot(d, cx, cy - r * 0.2, r * pink, PEONY)

    for k in (1, 3, 2):
        if k not in tips or n < 3:
            continue
        tx, ty = tips[k]
        main = k == 2
        if n == 3:
            if main:
                marble(tx, ty, s * 0.026, 0)
        elif n == 4:
            marble(tx, ty, s * (0.04 if main else 0.032), 0)
        elif p == 0:
            marble(tx, ty, s * (0.048 if main else 0.04), 0.45)
        elif p == 1 and not main:
            marble(tx, ty, s * 0.052, 0.8)
        else:
            bloom(tx, ty, s * ((0.104, 0.128, 0.165) if main else (0, 0.104, 0.135))[p - 1], p == 3)
    if p == 3:
        for dx, a, col in ((-0.4, 0.25, PEONY), (-0.2, 2.9, PEONY_LT), (0.22, 0.1, PEONY), (0.42, 3.0, PEONY_LT)):
            leaf(d, x + dx * s, y + s * 0.012, a, s * 0.08, s * 0.045, col)


# ================================================================ desert

def saguaro(d, x, y, s, g, f):
    """A column that puts out one arm, then the other; pale buds on its
    crowns at the goal; a crown of flowers on the column, then on every
    arm too; at the end red fruit and a wren."""
    n, p = grew(g), past(f)
    h = H(s, g, 0.22)
    w = s * 0.16 * (0.8 + 0.2 * g)
    d.rounded_rectangle((x - w / 2, y - h, x + w / 2, y), radius=w / 2, fill=CACT)
    tops = [(x, y - h)]
    for side, at, reach, up, k in ((1, 0.45, 1.3, 0.32, (0, 0, 0.3, 0.65, 1, 1)[n]), (-1, 0.6, 1.1, 0.25, (0, 0, 0, 0.35, 0.75, 1)[n])):
        if k <= 0:
            continue
        ax = x + side * w * reach
        ay = y - h * at
        d.rounded_rectangle((min(x, ax) - w * 0.3, ay - w * 0.3, max(x, ax) + w * 0.3, ay + w * 0.3), radius=w * 0.3, fill=CACT)
        d.rounded_rectangle((ax - w * 0.32, ay - h * up * k - w * 0.3, ax + w * 0.32, ay + w * 0.3), radius=w * 0.32, fill=CACT)
        tops.append((ax, ay - h * up * k - w * 0.3))
    for k in (-0.2, 0.2):
        d.line([(x + w * k, y - h + w * 0.5), (x + w * k, y - w * 0.3)], fill=CACT_DK, width=W(w, 0.08))
    red = (214, 58, 60)

    def fruit(fx, fy):
        d.ellipse((fx - w * 0.26, fy - w * 0.5, fx + w * 0.26, fy + w * 0.3), fill=red)
        d.line([(fx, fy - w * 0.42), (fx, fy)], fill=(120, 20, 30), width=W(w, 0.08))

    for i, (tx, ty) in enumerate(tops):
        if n < 5:
            break
        if p == 0 or (p == 1 and i > 0):
            for dx in (-0.3, 0.0, 0.3) if i == 0 else (0.0,):
                dot(d, tx + w * dx, ty + w * 0.1 * abs(dx) / 0.3, w * 0.2, (214, 226, 190))
        elif p == 1 or (p == 2 and i == 0):
            for dx in (-0.55, 0.55):
                blossom(d, tx + w * dx, ty + w * 0.15, w * 0.44, WHITE, YEL)
            blossom(d, tx, ty - w * 0.12, w * 0.56, WHITE, YEL)
        elif p == 2:
            blossom(d, tx - w * 0.2, ty + w * 0.1, w * 0.36, WHITE, YEL)
            blossom(d, tx + w * 0.12, ty - w * 0.1, w * 0.5, WHITE, YEL)
        elif i == 0:
            for dx in (-0.55, 0.55):
                fruit(tx + w * dx, ty + w * 0.1)
            blossom(d, tx, ty - w * 0.1, w * 0.45, WHITE, YEL)
        elif i == 1:
            bird(d, tx, ty, s * 0.08, (176, 130, 90), (232, 216, 190), face=1)
        else:
            for dx in (-0.22, 0.24):
                fruit(tx + w * dx, ty)


def barrel(d, x, y, s, g, f):
    """A ball that swells and gains ribs, then a woolly crown; orange buds
    at the goal; three flowers, then a ring; at the end yellow fruit."""
    n, p = grew(g), past(f)
    r = s * 0.3 * (0.46 + 0.54 * g)
    cy = y - r * 0.95
    d.ellipse((x - r, cy - r, x + r, cy + r * 1.0), fill=(76, 150, 96))
    for k in (0.0, 0.5, 0.85)[:(1, 1, 2, 2, 3, 3)[n]]:
        d.arc((x - r * k - r * 0.15, cy - r, x + r * k + r * 0.15, cy + r), 90, 270, fill=(46, 110, 70), width=W(r, 0.06))
        d.arc((x - r * k - r * 0.15, cy - r, x + r * k + r * 0.15, cy + r), -90, 90, fill=(46, 110, 70), width=W(r, 0.06))
    if n >= 4:
        d.ellipse((x - r * 0.34, cy - r * 1.03, x + r * 0.34, cy - r * 0.78), fill=(210, 200, 156))
    if n < 5:
        return
    count = (5, 3, 7, 7)[p]
    for i in range(count):
        a = math.pi * (1.15 + 0.7 * i / (count - 1))
        px, py = x + r * 0.7 * math.cos(a), cy + r * 0.85 * math.sin(a)
        if p == 0:
            dot(d, px, py, r * 0.1, (236, 110, 50))
        elif p < 3 or i in (1, 5):
            blossom(d, px, py, r * (0.26 if p == 1 else 0.3), (240, 128, 50), YEL)
        else:
            d.ellipse((px - r * 0.15, py - r * 0.42, px + r * 0.15, py + r * 0.1), fill=(248, 220, 96))
            dot(d, px, py - r * 0.42, r * 0.07, (130, 100, 60))


def prickly(d, x, y, s, g, f):
    """A pad a stage; yellow buds at the goal; flowers on three pads, then
    on five; at the end magenta tunas."""
    n, p = grew(g), past(f)
    pads = [(0, 0, 0.0), (-0.16, 0.32, -0.35), (0.18, 0.3, 0.4), (0.02, 0.58, 0.1), (-0.25, 0.6, -0.6), (0.26, 0.6, 0.6)]
    pw, ph = s * 0.15, s * 0.21
    for i, (dx, dy, a) in enumerate(pads[:n + 1]):
        k = 1.0 if i == 0 else min(1.0, 0.7 + 0.3 * (n - i))
        cx, cy = x + dx * s, y - ph - dy * s
        pts = [(pw * k * math.cos(t / 20 * 2 * math.pi), ph * k * math.sin(t / 20 * 2 * math.pi)) for t in range(20)]
        d.polygon(rot(pts, cx, cy, a), fill=(90, 160, 100) if i % 2 else (74, 146, 88))
        for j in range(4):
            px, py = rot([(pw * k * 0.4 * math.cos(j * 1.7), ph * k * 0.5 * math.sin(j * 2.3))], cx, cy, a)[0]
            dot(d, px, py, s * 0.008, (210, 220, 170))
    if n == 0:      # the nub of the next pad
        nub = [(pw * 0.32 * math.cos(t / 20 * 2 * math.pi), ph * 0.32 * math.sin(t / 20 * 2 * math.pi)) for t in range(20)]
        d.polygon(rot(nub, x - s * 0.09, y - ph * 1.95, -0.35), fill=(90, 160, 100))
    if n < 5:
        return
    sites = []
    for i, ox, oy in ((3, 0, -1), (4, 0, -1), (5, 0, -1), (4, -0.8, -0.5), (5, 0.8, -0.5)):
        dx, dy, a = pads[i]
        sites.append(rot([(pw * ox, ph * oy)], x + dx * s, y - ph - dy * s, a)[0])
    for tx, ty in sites[:(3, 3, 5, 5)[p]]:
        if p == 0:
            d.ellipse((tx - pw * 0.16, ty - pw * 0.5, tx + pw * 0.16, ty + pw * 0.08), fill=(220, 206, 96))
        elif p == 3:
            d.ellipse((tx - pw * 0.32, ty - pw * 0.72, tx + pw * 0.32, ty + pw * 0.16), fill=(206, 50, 116))
            dot(d, tx, ty - pw * 0.7, pw * 0.1, (130, 30, 70))
        else:
            blossom(d, tx, ty - pw * 0.1, pw * 0.56, (246, 210, 70), (200, 140, 40))


def agave(d, x, y, s, g, f):
    """A rosette that gains blades; a spear in its heart at the goal; a
    stalk whose top branches flower gold, then more of them down a taller
    stalk, then the whole golden candelabra."""
    n, p = grew(g), past(f)
    l = s * 0.48 * (0.6 + 0.4 * g)
    blades = ((-2.9, 0.75), (-0.25, 0.75), (-2.5, 0.95), (-0.65, 0.95), (-2.05, 1.0), (-1.1, 1.0), (-1.57, 0.8))
    for a, k in blades[7 - (3, 4, 5, 6, 7, 7)[n]:]:
        spike(d, x, y, a, l * k, s * 0.09 * (0.7 + 0.3 * g), BLUEG if a < -1.57 else (80, 134, 126))
    if n < 5:
        return
    base = y - l * 0.5
    tan = (166, 160, 104)
    if p == 0:
        d.polygon([(x - s * 0.032, base), (x + s * 0.032, base), (x, base - s * 0.2)], fill=tan)
        return
    top = base - s * (0.46, 0.58, 0.66)[p - 1]
    stem(d, [(x, base), (x, top + s * 0.06)], tan, s * 0.03)
    d.polygon([(x - s * 0.03, top + s * 0.08), (x + s * 0.03, top + s * 0.08), (x, top)], fill=tan)
    rows, gold = ((3, 2), (4, 4), (5, 5))[p - 1]         # branch pairs, and how many of them (from the top) are in flower
    for k in range(rows):
        yy = top + s * 0.07 + k * s * 0.085
        reach = s * (0.08 + 0.016 * k)
        for side in (-1, 1):
            stem(d, [(x, yy + s * 0.03), (x + side * reach, yy)], tan, s * 0.012)
            if k >= gold:
                dot(d, x + side * reach, yy - s * 0.01, s * 0.026, (190, 184, 90))
                continue
            big = 1.0 if p < 3 else 1.2
            d.ellipse((x + side * reach - s * 0.055 * big, yy - s * 0.045 * big, x + side * reach + s * 0.055 * big, yy + s * 0.015 * big), fill=GOLD)
            if p == 3:
                dot(d, x + side * reach, yy - s * 0.03, s * 0.022, (250, 214, 90))


def ocotillo(d, x, y, s, g, f):
    """A cane a stage; red bud tips at the goal; flames on three canes,
    then on all; at the end a hummingbird."""
    n, p = grew(g), past(f)
    h = H(s, g, 0.35)
    angles = (-1.95, -1.78, -1.62, -1.5, -1.36, -1.2)
    tips = []
    for i in (2, 3, 1, 4, 0, 5)[:(2, 3, 4, 5, 6, 6)[n]]:
        a = angles[i]
        tx, ty = x + h * math.cos(a), y + h * math.sin(a) * (0.9 + 0.1 * (i % 2))
        stem(d, [(x, y), ((x + tx) / 2 + s * 0.02 * (i % 2 - 0.5), (y + ty) / 2), (tx, ty)], (116, 100, 76), s * 0.018)
        for k in range(1, 6):
            t = k / 6
            leaf(d, x + (tx - x) * t, y + (ty - y) * t, a + (0.9 if k % 2 else -0.9), s * 0.05, s * 0.025, G3)
        tips.append((i, tx, ty))
    if n < 5:
        return
    for i, tx, ty in tips:
        if p == 0 or (p == 1 and i not in (1, 2, 4)):
            dot(d, tx, ty, s * 0.026, (220, 90, 60))
            continue
        ln = s * (0.16 if p < 3 else 0.2)
        ux, uy = (tx - x) / h, (ty - y) / h
        d.polygon([(tx - uy * s * 0.034, ty + ux * s * 0.034), (tx + uy * s * 0.034, ty - ux * s * 0.034), (tx + ux * ln, ty + uy * ln)], fill=(236, 66, 48))
        if p == 3:
            dot(d, tx + ux * ln * 0.92, ty + uy * ln * 0.92, s * 0.016, (250, 190, 60))
    if p == 3:
        hummingbird(d, x + s * 0.66, y - s * 0.9, s * 0.09, face=-1)


def aloe(d, x, y, s, g, f):
    """A rosette that gains blades; a stalk in bud at the goal; an orange
    spike, then a tall red-tipped one; at the end a second spike, yellow
    at the foot, and a bee."""
    n, p = grew(g), past(f)
    l = s * 0.44 * (0.6 + 0.4 * g)
    angles = (-2.7, -0.45, -2.3, -0.85, -1.9, -1.25, -1.57)
    for a in angles[7 - (3, 4, 5, 6, 7, 7)[n]:]:
        spike(d, x, y, a, l * (0.8 + 0.2 * abs(math.sin(a * 3))), s * 0.08 * (0.7 + 0.3 * g), (104, 164, 110))
        dot(d, x + l * 0.5 * math.cos(a), y + l * 0.5 * math.sin(a), s * 0.008, (190, 220, 180))
    if n < 5:
        return

    def raceme(bx, rise, ln, w):
        top = y - l - s * rise
        stem(d, [(bx - s * 0.01, y - l * 0.4), (bx, top + s * ln)], (130, 120, 80), s * 0.016)
        leaf(d, bx, top + s * ln, -1.57, s * ln, s * w, ORANGE)
        if p >= 2:
            leaf(d, bx, top + s * ln * 0.5, -1.57, s * ln * 0.5, s * w * 0.75, RED)
        if p == 3:
            leaf(d, bx, top + s * ln, -1.57, s * ln * 0.4, s * w * 0.9, YEL)

    if p == 0:
        top = y - l - s * 0.1
        stem(d, [(x + s * 0.01, y - l * 0.4), (x + s * 0.02, top)], (130, 120, 80), s * 0.016)
        d.ellipse((x + s * 0.02 - s * 0.024, top - s * 0.07, x + s * 0.02 + s * 0.024, top + s * 0.01), fill=(200, 156, 84))
        return
    if p == 3:
        raceme(x - s * 0.11, 0.24, 0.18, 0.055)
        bee(d, x + s * 0.2, y - l - s * 0.3, s * 0.06, -1)
    raceme(x + s * 0.03, (0.34, 0.42, 0.42)[p - 1], (0.22, 0.26, 0.26)[p - 1], (0.06, 0.066, 0.066)[p - 1])


def calipoppy(d, x, y, s, g, f):
    """A tuft of blue-green lace that thickens, and leafy stems with
    pointed caps, one more a stage; orange pushing the caps off at the
    goal; two cups furled open, then four spread to the sun, deeper at
    the heart; at the end five, a seed pod and a bee."""
    n, p = grew(g), past(f)
    full = H(s, g, 0.3) * 0.86
    rnd = random.Random(11)             # the same tuft at every size and stage
    tilt = [rnd.uniform(-0.1, 0.1) for _ in range(15)]
    long = [rnd.uniform(0.72, 1.0) for _ in range(15)]

    def lace(lx, ly, a, l, col):        # a leaf of it: a rib that forks
        leaf(d, lx, ly, a, l, s * 0.02, col)
        mx, my = lx + l * 0.5 * math.cos(a), ly + l * 0.5 * math.sin(a)
        for turn in (-0.6, 0.6):
            leaf(d, mx, my, a + turn, l * 0.42, s * 0.017, col)

    count = (7, 9, 11, 13, 15, 15)[n]
    for j in range(count):
        a = -1.57 + (j - (count - 1) / 2) * (2.6 / (count - 1)) + tilt[j]
        lace(x, y, a, s * (0.26 + 0.024 * n) * long[j], BLUEG if j % 2 else SAGE)

    def cup(bx, top, r):                # half open: one petal furled across the other
        leaf(d, bx, top + r * 0.6, -1.57 - 0.4, r * 1.8, r * 1.25, POPPY, sharp=0.5)
        d.chord((bx - r * 0.86, top - r * 0.9, bx + r * 0.86, top + r * 0.8), 0, 180, fill=POPPY)
        leaf(d, bx - r * 0.15, top + r * 0.6, -1.57 + 0.3, r * 1.7, r * 1.3, POPPY_LT, sharp=0.5)

    def wide(bx, top, r):               # open to the sun: the far petals deeper, a stain and a gold eye at the heart
        for a, col in ((-1.96, POPPY), (-1.18, POPPY), (-2.75, POPPY_LT), (-0.39, POPPY_LT)):
            leaf(d, bx, top + r * 0.35, a, r * 1.5, r * 1.15, col, sharp=0.5)
        d.chord((bx - r * 1.0, top - r * 0.55, bx + r * 1.0, top + r * 0.75), 0, 180, fill=(255, 170, 48))
        d.ellipse((bx - r * 0.5, top - r * 0.28, bx + r * 0.5, top + r * 0.32), fill=POPPY_DK)
        dot(d, bx, top + r * 0.02, r * 0.13, YEL)

    for k, (dx, hh, first) in enumerate(((0.03, 1.0, 0), (-0.18, 0.8, 1), (0.22, 0.7, 2), (-0.33, 0.56, 3), (0.36, 0.5, 4))):
        age = n - first
        if age < 0:
            break
        h = full * hh * (1.0 if k == 0 else min(1.0, 0.7 + 0.15 * age))
        bx, top = x + dx * s, y - h
        pts = bow((x, y), (x + dx * s * 0.3, y - h * 0.6), (bx, top), 10)
        stem(d, pts, BLUEG, s * 0.013)
        for at, turn in ((3, -1), (5, 1))[:min(2, age + 1)]:       # leaves up the stem, at 0.3 and 0.5 of it
            lx, ly = pts[at]
            lace(lx, ly, -1.57 + turn * (0.85 if dx * turn >= 0 else 0.6), s * 0.13, SAGE if k % 2 else BLUEG)
        if p == 0 or (p == 1 and k > 1) or (p == 2 and k > 3):
            r = s * (0.016 + 0.003 * min(age, 4))
            if n == 5:                  # the cap pushed up, orange under it
                r = s * 0.03
                d.ellipse((bx - r * 0.8, top - r * 2.2, bx + r * 0.8, top + r * 0.6), fill=POPPY)
                d.polygon([(bx - r * 0.85, top - r * 1.5), (bx, top - r * 4.0), (bx + r * 0.85, top - r * 1.5)], fill=G3)
            else:
                d.polygon([(bx - r, top + r * 0.6), (bx, top - r * 4.6), (bx + r, top + r * 0.6)], fill=G3)
                dot(d, bx, top + r * 0.5, r, G3)
        elif p == 1:
            cup(bx, top, s * 0.085)
        else:
            wide(bx, top, s * ((0.098, 0.092, 0.09, 0.084, 0.084) if p == 3 else (0.092, 0.086, 0.084, 0.08, 0.08))[k])
    if p == 3:
        px, py = x + s * 0.1, y - full * 0.52       # a pod on a stem of its own, long, thin and upright
        stem(d, bow((x, y), (x + s * 0.06, y - full * 0.3), (px, py), 6), BLUEG, s * 0.012)
        spike(d, px, py + s * 0.01, -1.5, s * 0.22, s * 0.036, (204, 176, 108))
        bee(d, x + s * 0.23, y - full * 1.12, s * 0.06, -1)


# ================================================================ stages
# Nine pictures a plant (the owner, 2026-12-14: nine, six of growth and
# three of flowering). Growth is a stage each fifth of the goal, the sixth
# at the goal itself; past it a stage each sixth of a goal more, so a plant
# is in full flower and fruit at one and a half goals.
GROWTH, FLOWER = 6, 3
STAGES = GROWTH + FLOWER
PAST = 0.5                  # of a goal past the goal: fully in flower and fruit


def stage(steps, goal):
    """The picture for the day's steps: 0..5 on the way to the goal, 6..8 past it."""
    if goal <= 0:
        return 0
    if steps < goal:
        return int(steps * (GROWTH - 1) / goal)
    return GROWTH - 1 + min(FLOWER, int((steps - goal) * FLOWER / (goal * PAST)))


def resting(k):
    """The stage standby outlines: how far the plant has grown, without its flowers."""
    return min(k, GROWTH - 1)


def grown(k):
    """(g, f) a stage is drawn at."""
    if k < GROWTH:
        return k / (GROWTH - 1), 0.0
    return 1.0, (k - GROWTH + 1) / FLOWER


def sprite(fn, s, k, ss=4, alone=False):
    """A plant's picture at stage k, full grown about s px tall, at one
    device pixel a pixel: RGBA on clear, the root at the middle of the
    square (so a turn about the middle turns it about its root). With
    `alone`, without its visitors: the picture the watch has."""
    global _HELD
    g, f = grown(k)
    c = int(2.5 * s) * ss
    im = Image.new("RGBA", (c, c), (0, 0, 0, 0))
    _HELD = [] if alone else None
    try:
        fn(ImageDraw.Draw(im), c / 2, c / 2, s * ss, g, f)
    finally:
        _HELD = None
    return im.resize((c // ss, c // ss), Image.LANCZOS)


def visitors(fn, s, k):
    """Who visits a plant at stage k and where: (name, dx, dy, r, args, kw),
    dx and dy from the root and r the visitor's size, in device pixels for a
    plant s tall."""
    global _HELD
    g, f = grown(k)
    _HELD = []
    try:
        fn(ImageDraw.Draw(Image.new("RGBA", (4, 4))), 0.0, 0.0, float(s), g, f)
        return [(name, x, y, r, a, kw) for name, x, y, r, a, kw in _HELD]
    finally:
        _HELD = None


def visitor_sprite(name, r, args=(), kw=None, ss=4):
    """A visitor's own picture, r device pixels in size, its place at the
    middle of the square."""
    c = int(6 * r + 4) * ss
    im = Image.new("RGBA", (c, c), (0, 0, 0, 0))
    globals()[name].plain(ImageDraw.Draw(im), c / 2, c / 2, r * ss, *args, **(kw or {}))
    return im.resize((c // ss, c // ss), Image.LANCZOS)


def outline(im, pen=1.0, ss=4):
    """Standby's picture of a plant: the inner edge of its silhouette,
    `pen` device pixels wide, as an L mask the size of the picture. Each
    pixel is lit or not: a soft edge would light two pixels where one will
    do, and standby is counted in pixels."""
    alpha = im.getchannel("A")
    # The line goes round the plant, not round the gaps inside it (between a bush's leaves, a monstera's holes):
    # those light pixels that say nothing in a line drawing, and three in a row read as a face. What the
    # outside can't reach through clear pixels is the plant's.
    solid = Image.new("L", (im.width + 2, im.height + 2), 0)
    solid.paste(alpha.point(lambda p: 255 if p > 96 else 0), (1, 1))
    ImageDraw.floodfill(solid, (0, 0), 128)
    alpha = ImageChops.lighter(alpha, solid.crop((1, 1, im.width + 1, im.height + 1)).point(lambda p: 255 if p == 0 else 0))
    big = alpha.resize((im.width * ss, im.height * ss), Image.LANCZOS).point(lambda p: 255 if p > 96 else 0)
    k = int(2 * pen * ss) | 1
    edge = ImageChops.subtract(big, big.filter(ImageFilter.MinFilter(k)))
    return edge.resize(im.size, Image.LANCZOS).point(lambda p: 255 if p >= 128 else 0)


SHOWN = 6                   # plants in the garden at once


def lineup(region, day, regions=None):
    """The six of the region's plants that are out today: the list turned
    over by one each day, so a region with more than six rests one a day."""
    plants = (regions or REGIONS)[region]
    k = day % len(plants)
    return (plants[k:] + plants[:k])[:SHOWN]


REGIONS = {
    # more than six, and six are out on any day: lavender and goldenrod are the owner's (2026-12-14), and the
    # five he asked for the same day (allium, delphinium, bleeding heart, peony; the Desert's California poppy)
    # (the order is measured: of the orders whose six in a row have the least outline between them, the one that
    # lights the least of standby in all three layouts; the first order tried lit a point and a half more.
    # The bleeding heart's long bow goes to its right, so the narrow tomato is there, not the lavender)
    "Cottage": [tulip, sunflower, rose, delphinium, peony, foxglove, allium, goldenrod, lavender, bleedingheart, tomato],
    "Desert": [saguaro, barrel, calipoppy, prickly, agave, ocotillo, aloe],
}
