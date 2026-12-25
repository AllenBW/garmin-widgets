#!/usr/bin/env python3
"""Still Up's rooms: what is in each window, drawn by gen_opus.py.

Seventy windows can be lit (seven across, ten floors, the floor between the
hours and the minutes shuttered), and no two have the same thing in them. A
room is a little drawing in a frame 143 wide by 100 high, light behind it;
those in MOVES have something in them that moves, `f` going from 0 to 1 and
round again. Five are never lit by the time: the night owls (OWLS).
"""
import math

import numpy as np
from PIL import Image, ImageDraw

WIDE, HIGH = 143, 100
FRAMES = 8                               # a moving room's pictures
VISIT = 20                               # and a night owl's (OWLS), which are gone through once
K, D, M, S = 0.13, 0.30, 0.48, 0.70      # ink: near black, dark, middling, soft
TAU = 2 * math.pi


class Room:
    """A drawing in the frame's units, its light 0 to 1."""

    def __init__(self, wide, high):
        self.w, self.h = wide * 6, high * 6
        self.kx, self.ky = self.w / WIDE, self.h / HIGH
        self.k = (self.kx + self.ky) / 2
        self.im = Image.new("L", (self.w, self.h), 235)
        self.d = ImageDraw.Draw(self.im)

    def pt(self, p):
        return [(x * self.kx, y * self.ky) for x, y in p]

    def glow(self, x, y, r=95, deep=0.42, top=1.0):
        """The room's own light, brightest at (x, y)."""
        Y, X = np.mgrid[0:self.h, 0:self.w]
        a = np.hypot(X / self.kx - x, Y / self.ky - y) / r
        self.im.paste(Image.fromarray(np.uint8(255 * np.clip(top - deep * np.clip(a, 0, 1.3) ** 1.3, 0, 1))))
        return self

    def rect(self, x0, y0, x1, y1, c=K, r=0):
        box = [x0 * self.kx, y0 * self.ky, x1 * self.kx, y1 * self.ky]
        self.d.rounded_rectangle(box, r * self.k, fill=int(c * 255)) if r else self.d.rectangle(box, fill=int(c * 255))

    def oval(self, x, y, rx, ry=None, c=K):
        ry = rx if ry is None else ry
        self.d.ellipse([(x - rx) * self.kx, (y - ry) * self.ky, (x + rx) * self.kx, (y + ry) * self.ky], fill=int(c * 255))

    def ring(self, x, y, r, t=3, c=K, ry=None):
        ry = r if ry is None else ry
        self.d.ellipse([(x - r) * self.kx, (y - ry) * self.ky, (x + r) * self.kx, (y + ry) * self.ky], outline=int(c * 255), width=max(1, int(t * self.k)))

    def poly(self, *p, c=K):
        self.d.polygon(self.pt(p), fill=int(c * 255))

    def line(self, *p, t=3, c=K):
        q, w = self.pt(p), max(1, int(t * self.k))
        self.d.line(q, fill=int(c * 255), width=w, joint="curve")
        for x, y in (q[0], q[-1]):
            self.d.ellipse([x - w / 2, y - w / 2, x + w / 2, y + w / 2], fill=int(c * 255))

    def curve(self, a, b, c_, t=3, c=K):
        """From a to c_ by way of b."""
        self.line(*[((1 - u) ** 2 * a[0] + 2 * u * (1 - u) * b[0] + u * u * c_[0], (1 - u) ** 2 * a[1] + 2 * u * (1 - u) * b[1] + u * u * c_[1]) for u in np.linspace(0, 1, 14)], t=t, c=c)

    def body(self, x, y, s=1.0, c=K, lean=0.0):
        """Somebody from the waist up, the top of the head at y."""
        self.oval(x + lean * 20 * s, y + 11 * s, 9.5 * s, 11 * s, c)
        self.poly((x - 5 * s + lean * 15 * s, y + 18 * s), (x + 5 * s + lean * 15 * s, y + 18 * s), (x + 7 * s, y + 27 * s), (x + 19 * s, y + 34 * s), (x + 22 * s, 101), (x - 22 * s, 101), (x - 19 * s, y + 34 * s), (x - 7 * s, y + 27 * s), c=c)


def sway(f, by=1.0, at=0.0):
    return by * math.sin(TAU * (f + at))


# --- the rooms: each a function of the drawing and of the moment -----------------

def cat(r, f):
    r.glow(100, 20)
    r.oval(62, 84, 21, 26)
    r.oval(76, 50, 15, 13)
    r.poly((63, 47), (64, 27), (75, 39))
    r.poly((89, 47), (89, 27), (78, 39))
    r.curve((45, 96), (12, 96), (20 + sway(f, 9), 56 - sway(f, 5)), t=7)


def waves_hello(r, f):
    r.glow(30, 20)
    r.body(82, 22, 1.15)
    a = -0.55 + sway(f, 0.42)
    r.line((62, 66), (42, 50), (42 + 26 * math.sin(a), 50 - 28 * math.cos(a)), t=9)
    r.oval(42 + 31 * math.sin(a), 50 - 33 * math.cos(a), 6)


def television(r, f):
    scene = [0.98, 0.72, 0.90, 0.58, 0.86, 1.0, 0.66, 0.80][int(f * FRAMES + 0.5) % FRAMES]
    r.glow(105, 45, 105, 0.72, scene)
    r.rect(78, 24, 136, 66, K)
    r.rect(82, 28, 132, 62, min(1, scene + 0.15))
    r.line((107, 66), (107, 78), t=4)
    r.rect(72, 78, 143, 101, D)
    r.oval(30, 62, 13, 15)
    r.rect(6, 76, 56, 101, K, 8)


def ceiling_fan(r, f):
    r.glow(72, 40)
    r.line((72, 0), (72, 26), t=4)
    for i in range(4):
        a = math.pi / 2 * (i + f)                                # a quarter turn a round: four blades alike
        x = math.cos(a)
        r.poly((72, 27), (72 + 56 * x - 3, 27 + 13 * math.sin(a) - 4), (72 + 56 * x + 3, 27 + 13 * math.sin(a) + 5), c=K if math.sin(a) > 0 else D)
    r.oval(72, 30, 9, 7)
    r.oval(72, 40, 7, 6, 1.0)
    r.rect(0, 84, 143, 101, M)


def fish_tank(r, f):
    r.glow(72, 40)
    r.rect(16, 22, 127, 82, D, 4)
    r.rect(21, 28, 122, 77, 0.86)
    for x, y, s, at in ((0, 42, 1.0, 0.0), (0, 62, 0.75, 0.55)):
        u = (f + at) % 1.0
        x = 72 + 38 * math.cos(TAU * u)
        way = -1 if math.sin(TAU * u) > 0 else 1
        r.oval(x, y, 11 * s, 6.5 * s)
        r.poly((x - way * 8 * s, y), (x - way * 19 * s, y - 7 * s), (x - way * 19 * s, y + 7 * s))
    for x, h in ((34, 20), (40, 28), (106, 24)):
        r.curve((x, 77), (x + sway(f, 7), 77 - h / 2), (x, 77 - h), t=3.5, c=D)
    r.rect(10, 82, 133, 88)


def swinging_lamp(r, f):
    a = sway(f, 0.24)
    x, y = 72 + 52 * math.sin(a), 46 * math.cos(a)
    r.glow(x, y + 16, 88, 0.62)
    r.line((72, 0), (x, y), t=2.5)
    r.poly((x - 8, y - 4), (x + 8, y - 4), (x + 25, y + 16), (x - 25, y + 16))
    r.oval(x, y + 17, 9, 6, 1.0)
    r.rect(22, 88, 121, 101, D)


def dancer(r, f):
    r.glow(72, 20, 100, 0.35)
    s = sway(f)
    x = 72 + 9 * s
    r.oval(x + 5 * s, 24, 8.5, 9.5)
    r.poly((x - 9, 36), (x + 9, 36), (x + 7 - 4 * s, 62), (x - 7 - 4 * s, 62))
    r.poly((x - 8 - 4 * s, 58), (x + 8 - 4 * s, 58), (x + 22 - 10 * s, 86), (x - 22 - 10 * s, 86))
    r.line((x - 8, 39), (x - 27, 30 - 14 * s), (x - 36, 12 + 16 * -s), t=5.5)
    r.line((x + 8, 39), (x + 27, 30 + 14 * s), (x + 36, 12 + 16 * s), t=5.5)
    r.line((x - 8 - 6 * s, 84), (x - 12, 101), t=6)
    r.line((x + 8 - 6 * s, 84), (x + 14, 101), t=6)


def pianist(r, f):
    r.glow(30, 14)
    r.rect(88, 34, 135, 101, K, 2)
    r.rect(76, 62, 96, 70, K)
    r.rect(94, 40, 112, 54, S)
    r.oval(40 + sway(f, 3), 30, 10, 11)
    r.poly((28, 101), (26, 60), (34, 44), (50, 44), (58, 62), (58, 101))
    r.line((50, 50), (62, 64), (80, 57 + sway(f, 4)), t=7)
    r.line((48, 54), (60, 70), (84, 58 - sway(f, 4)), t=7)


def monstera(r, f):
    r.glow(30, 24)
    r.poly((82, 101), (86, 78), (116, 78), (120, 101))
    for a, n in ((-1.25, 56), (-0.65, 66), (-0.05, 58), (0.55, 56), (1.15, 46)):
        x, y = 101 + n * math.sin(a), 78 - n * math.cos(a)
        r.curve((101, 80), (101 + n * 0.35 * math.sin(a), 78 - n * 0.75), (x, y), t=3)
        r.oval(x, y, 15, 11)
        r.poly((x - 2, y), (x + 18, y - 4), (x + 18, y + 3), c=0.9)


def library(r, f):
    r.glow(72, 30, 100, 0.3)
    g = np.random.default_rng(4)
    for y in (32, 64, 98):
        r.rect(0, y, 143, y + 4)
        x = 3
        while x < 138:
            b = g.uniform(5, 10)
            if g.random() < 0.88:
                r.rect(x, y - g.uniform(18, 26), x + b, y, [K, D, M][int(g.integers(3))])
            x += b + 1.4


def shelf_and_vase(r, f):
    r.glow(40, 70)
    r.rect(20, 58, 125, 63)
    for x, h in ((26, 26), (35, 30), (43, 24)):
        r.rect(x, 58 - h, x + 7, 58, D)
    r.poly((52, 58), (62, 32), (68, 35), (60, 58), c=K)
    r.oval(98, 46, 9, 12)
    r.rect(94, 26, 102, 40)


def blowing_curtain(r, f):
    r.glow(80, 40)
    for i in range(5):
        x = 6 + i * 9
        r.curve((x, 0), (x + 8 + sway(f, 9, i * 0.09), 55), (x + 14 + sway(f, 16, i * 0.09 + 0.15), 101), t=9, c=[M, D][i % 2])
    r.rect(0, 0, 143, 5)
    r.curve((136, 0), (126, 55), (133, 101), t=11, c=D)


def venetian(r, f):
    r.glow(72, 90)
    for i in range(7):
        r.rect(0, 4 + i * 9, 143, 9 + i * 9, D)
    r.line((26, 0), (26, 64), t=1.6)
    r.line((117, 0), (117, 64), t=1.6)
    r.rect(0, 66, 143, 70)


def roller_blind(r, f):
    r.glow(72, 80)
    r.rect(0, 0, 143, 38, M)
    r.rect(0, 37, 143, 42, K)
    r.line((72, 42), (72, 56), t=1.8)
    r.ring(72, 60, 5, 2)


def gallery(r, f):
    r.glow(72, 60, 100, 0.34)
    r.rect(12, 20, 44, 66)
    r.rect(17, 25, 39, 61, 0.92)
    r.poly((17, 61), (28, 40), (39, 61), c=D)
    r.rect(56, 32, 86, 60)
    r.rect(60, 36, 82, 56, 0.92)
    r.oval(71, 46, 6, c=D)
    r.rect(98, 16, 130, 40)
    r.rect(102, 20, 126, 36, M)
    r.rect(104, 50, 124, 74)
    r.rect(108, 54, 120, 70, 0.92)


def round_mirror(r, f):
    r.glow(20, 30, 110, 0.5)
    r.ring(80, 40, 30, 5)
    r.poly((62, 50), (92, 20), (97, 25), (67, 55), c=1.0)
    r.rect(46, 82, 143, 87)
    r.rect(56, 66, 63, 82)
    r.oval(108, 74, 7, 9)


def wall_clock(r, f):
    r.glow(72, 45)
    r.oval(72, 47, 33)
    r.oval(72, 47, 27, c=0.98)
    for i in range(12):
        a = TAU * i / 12
        r.oval(72 + 22 * math.sin(a), 47 - 22 * math.cos(a), 1.9)
    r.line((72, 47), (72 + 14 * math.sin(3.6), 47 - 14 * math.cos(3.6)), t=4)
    a = TAU * (round(f * FRAMES) / FRAMES)
    r.line((72, 47), (72 + 22 * math.sin(a), 47 - 22 * math.cos(a)), t=2.4)


def grandfather_clock(r, f):
    r.glow(30, 30)
    r.rect(76, 14, 116, 101)
    r.poly((72, 16), (96, 3), (120, 16))
    r.oval(96, 30, 13, c=0.95)
    r.line((96, 30), (96, 21), t=2.5)
    r.line((96, 30), (103, 33), t=2.5)
    r.rect(83, 48, 109, 94, 0.85)
    a = sway(f, 0.30)
    r.line((96, 46), (96 + 34 * math.sin(a), 46 + 34 * math.cos(a)), t=2.4)
    r.oval(96 + 34 * math.sin(a), 46 + 34 * math.cos(a), 6.5)


def ladder(r, f):
    r.glow(110, 40, 100, 0.3)
    r.line((36, 101), (62, 6), t=4.5)
    r.line((88, 101), (66, 6), t=4.5)
    for i in range(5):
        y = 22 + i * 17
        r.line((58 - i * 4.6, y), (70 + i * 3.9, y), t=3.4)
    r.rect(104, 78, 128, 101)
    r.curve((104, 78), (116, 60), (128, 78), t=2)
    r.rect(96, 8, 143, 46, S)


def desk(r, f):
    r.glow(38, 60, 90, 0.6)
    r.rect(8, 78, 143, 84)
    r.line((30, 78), (22, 52), (42, 34), t=3.4)
    r.poly((34, 28), (52, 40), (46, 52), (30, 38))
    r.poly((74, 76), (118, 76), (126, 44), (82, 44))
    r.rect(20, 84, 27, 101)
    r.rect(124, 84, 131, 101)


def easel(r, f):
    r.glow(30, 40)
    r.line((90, 10), (66, 101), t=4)
    r.line((94, 10), (122, 101), t=4)
    r.rect(62, 22, 124, 68)
    r.rect(67, 27, 119, 63, 0.93)
    r.poly((67, 63), (84, 42), (96, 54), (106, 40), (119, 63), c=M)
    r.oval(80, 36, 4.5, c=D)
    r.rect(56, 68, 130, 73)


def guitar(r, f):
    r.glow(110, 30)
    r.oval(60, 72, 21, 19)
    r.oval(66, 50, 15, 14)
    r.oval(61, 66, 7, c=0.85)
    r.line((66, 44), (80, 2), t=7)
    r.poly((102, 101), (106, 70), (136, 70), (140, 101), c=D)
    r.rect(108, 74, 134, 82, S)


def cellist(r, f):
    r.glow(110, 16)
    r.oval(56, 24, 9.5, 10.5)
    r.poly((36, 101), (40, 48), (50, 38), (64, 38), (72, 50), (76, 101))
    r.oval(82, 84, 17, 19, D)
    r.oval(79, 62, 12, 11, D)
    r.line((78, 58), (68, 14), t=5)
    b = sway(f, 13)
    r.line((60 + b, 70), (118 + b, 60), t=2.6)
    r.line((70, 50), (92, 54), (112 + b, 61), t=6.5)


def cot_mobile(r, f):
    r.glow(112, 24)
    r.line((60, 0), (60, 16), t=2)
    r.line((30, 18), (90, 14), t=2.4)
    for i, x in enumerate((-30, -10, 10, 30)):
        x = 60 + x * math.cos(TAU * (f / 2 + 0.02))              # it turns; half a turn is itself again
        y = 34 + (i % 2) * 9
        r.line((x, 16), (x, y), t=1.4)
        if i % 2:
            r.oval(x, y + 4, 6)
        else:
            r.poly((x, y - 4), (x + 8, y + 7), (x - 8, y + 7))
    r.rect(14, 60, 108, 65)
    for x in range(16, 108, 11):
        r.rect(x, 62, x + 3.4, 101)
    r.rect(14, 88, 108, 92)


def bunk_beds(r, f):
    r.glow(24, 40)
    for x in (52, 134):
        r.rect(x, 12, x + 5, 101)
    for y in (42, 86):
        r.rect(52, y, 139, y + 7)
        r.rect(58, y - 9, 80, y, S, 3)
        r.poly((82, y), (90, y - 13), (124, y - 11), (134, y), c=D)
    r.line((40, 101), (48, 38), t=3)


def hanging_pots(r, f):
    r.glow(72, 84)
    for x, y, n in ((26, 30, 5), (72, 44, 7), (118, 24, 6)):
        r.line((x, 0), (x, y), t=1.8)
        r.poly((x - 13, y), (x + 13, y), (x + 8, y + 14), (x - 8, y + 14))
        for i in range(n):
            u = -1 + 2 * i / (n - 1)
            r.curve((x + u * 9, y), (x + u * 22, y + 4), (x + u * 20, y + 20 + 14 * (i % 3)), t=2.6, c=D)


def cactuses(r, f):
    r.glow(72, 26)
    r.rect(8, 84, 135, 89)
    for x, h, w in ((30, 44, 8), (72, 30, 13), (112, 52, 7)):
        r.rect(x - 12, 68, x + 12, 85, D)
        r.rect(x - w, 68 - h, x + w, 70, K, w * 0.95)
    r.line((112, 44), (128, 44), (128, 30), t=7)
    r.line((30, 52), (15, 52), (15, 40), t=6.5)


def cooking(r, f):
    r.glow(30, 14)
    r.rect(0, 84, 143, 101, D)
    r.rect(66, 56, 118, 84, K, 4)
    r.rect(56, 60, 128, 65)
    r.rect(62, 50, 122, 56)
    r.oval(92, 47, 5)
    for i, x in enumerate((76, 92, 108)):
        u = (f + i / 3) % 1.0
        y = 40 - 34 * u
        r.curve((x, y + 10), (x + 8 * math.cos(TAU * u), y + 4), (x + sway(u, 5), y - 6), t=5.5 * (1 - u * 0.6), c=0.45 + 0.42 * u)
    r.line((14, 84), (14, 46), t=4)
    r.oval(14, 42, 6, 9)


def bar_shelf(r, f):
    r.glow(72, 90)
    r.rect(0, 10, 143, 15)
    for x in (22, 48, 74):
        r.poly((x - 11, 44), (x + 11, 44), (x + 8, 28), (x - 8, 28), c=D)
        r.line((x, 16), (x, 28), t=2.4)
        r.rect(x - 8, 14, x + 8, 18)
    r.rect(0, 88, 143, 93)
    for x, h in ((96, 40), (112, 46), (128, 36)):
        r.rect(x - 6, 88 - h * 0.62, x + 6, 88, K, 2)
        r.rect(x - 2.4, 88 - h, x + 2.4, 88 - h * 0.55)


def candles(r, f):
    r.glow(72, 40, 82, 0.66, 0.96 + 0.04 * sway(f))
    r.rect(10, 84, 133, 89)
    r.line((72, 84), (72, 50), t=5)
    r.curve((38, 48), (42, 72), (72, 70), t=4)
    r.curve((106, 48), (102, 72), (72, 70), t=4)
    for i, x in enumerate((38, 72, 106)):
        y = 34 if x != 72 else 30
        r.rect(x - 4, y, x + 4, y + 18)
        s = sway(f, 3.4, i * 0.31)
        r.poly((x - 4.5, y - 3), (x + s, y - 20 - sway(f, 3, i * 0.4)), (x + 4.5, y - 3), c=1.0)
        r.ring(x, y - 8, 12, 1.4, 0.80)


def chandelier(r, f):
    r.glow(72, 40, 90, 0.5)
    r.line((72, 0), (72, 24), t=2.4)
    r.oval(72, 28, 7)
    for s in (-1, 1):
        for n, y in ((26, 44), (48, 40)):
            r.curve((72, 30), (72 + s * n * 0.7, 62), (72 + s * n, y), t=3)
            r.rect(72 + s * n - 3, y - 14, 72 + s * n + 3, y, S)
            r.oval(72 + s * n, y - 17, 3, 5, 1.0)
    r.poly((66, 34), (78, 34), (72, 60))
    r.rect(20, 92, 123, 101, D)


def dog(r, f):
    r.glow(112, 24)
    t = sway(f, 3.5)
    r.poly((28, 101), (34, 70), (50, 58), (76, 62), (86, 101))
    r.oval(66 + t, 46, 18, 16)
    r.oval(84 + t, 52 + t * 0.4, 11, 8)
    r.poly((50 + t, 36), (42 + t * 1.6, 66), (58 + t, 58), c=D)
    r.oval(93 + t, 49 + t * 0.4, 3.4, 3, 0.02)


def bird_cage(r, f):
    r.glow(40, 80)
    r.line((92, 0), (92, 10), t=2)
    r.ring(92, 46, 32, 2.6, ry=36)
    for x in (-20, -7, 7, 20):
        r.line((92 + x, 16), (92 + x, 78), t=1.5, c=D)
    r.rect(58, 76, 126, 83)
    hop = abs(math.sin(TAU * f)) * 11
    x = 92 + sway(f, 10, 0.25)
    r.line((66, 66), (118, 66), t=2.4)
    r.oval(x, 58 - hop, 8, 6.5)
    r.oval(x + 7, 51 - hop, 4.6)
    r.poly((x - 5, 57 - hop), (x - 17, 63 - hop), (x - 6, 62 - hop))


def telescope(r, f):
    r.glow(30, 70)
    r.poly((40, 58), (46, 68), (118, 28), (108, 12))
    r.poly((36, 60), (42, 72), (50, 67), (44, 55), c=D)
    r.line((78, 48), (54, 101), t=4)
    r.line((78, 48), (82, 101), t=4)
    r.line((78, 48), (108, 101), t=4)


def dress_form(r, f):
    r.glow(24, 34)
    r.oval(72, 16, 5)
    r.poly((56, 26), (88, 26), (92, 40), (82, 54), (94, 78), (50, 78), (62, 54), (52, 40))
    r.line((72, 78), (72, 101), t=4)
    r.poly((106, 101), (112, 84), (134, 84), (138, 101), c=D)
    r.line((52, 34), (92, 70), t=2.4, c=S)


def coat_rack(r, f):
    r.glow(120, 40)
    r.line((52, 8), (52, 101), t=4.5)
    r.line((36, 14), (52, 24), (68, 14), t=3.4)
    r.poly((30, 22), (44, 20), (47, 82), (18, 82), c=D)
    r.poly((58, 26), (70, 22), (82, 66), (60, 68))
    r.oval(68, 13, 15, 4)
    r.oval(68, 8, 9, 7)


def bicycle(r, f):
    r.glow(72, 20, 100, 0.34)
    r.ring(38, 62, 22, 3)
    r.ring(106, 62, 22, 3)
    r.line((38, 62), (60, 34), (94, 34), (70, 64), (38, 62), t=3.4)
    r.line((60, 34), (70, 64), t=3.4)
    r.line((106, 62), (92, 26), (102, 22), t=3.4)
    r.line((58, 28), (62, 38), t=3.4)
    r.rect(50, 24, 68, 29)


def gramophone(r, f):
    r.glow(26, 26)
    r.rect(54, 72, 116, 98)
    r.rect(48, 68, 122, 73)
    r.oval(82, 66, 24, 3.4, D)
    r.curve((106, 66), (124, 56), (112, 40), t=5)
    r.poly((114, 44), (86, 8), (134, 14), (120, 46))
    r.oval(110, 11, 25, 6, D)


def little_tree(r, f):
    r.glow(72, 40, 100, 0.4)
    for y, s in ((8, 17), (28, 26), (50, 36)):
        r.poly((72, y - 6), (72 + s, y + 30), (72 - s, y + 30))
    r.rect(66, 80, 78, 92)
    r.rect(56, 90, 88, 101, D)
    for i, (x, y) in enumerate(((66, 26), (80, 34), (58, 46), (76, 54), (92, 62), (52, 72), (68, 70), (84, 76), (100, 76))):
        on = math.sin(TAU * (f + i * 0.37)) > -0.1
        r.oval(x, y, 3.8 if on else 2.6, c=1.0 if on else M)


def balloons(r, f):
    r.glow(72, 60, 105, 0.34)
    for i, (x, y, s) in enumerate(((44, 34, 1.0), (72, 24, 1.15), (101, 38, 0.95))):
        x, y = x + sway(f, 3, i * 0.3), y + sway(f, 5, i * 0.37 + 0.2)
        r.oval(x, y, 14 * s, 17 * s, [K, D, K][i])
        r.oval(x - 5, y - 7, 3, 4.5, S)
        r.curve((x, y + 17 * s), (x + sway(f, 6, i * 0.2), 74), (72, 101), t=1.6)


def reader(r, f):
    r.glow(116, 14)
    r.rect(20, 34, 48, 101, D, 9)
    r.rect(20, 74, 96, 101, D, 7)
    r.oval(58, 34, 9.5, 10.5)
    r.poly((46, 76), (46, 50), (58, 45), (70, 52), (72, 76))
    r.poly((46, 72), (92, 70), (96, 101), (86, 101), (82, 82), (50, 86))
    r.line((66, 56), (78, 62), t=6)
    r.poly((74, 48), (92, 44), (94, 62), (77, 66))
    r.line((116, 101), (116, 30), t=2.6)
    r.poly((106, 12), (126, 12), (134, 32), (98, 32))


def couple(r, f):
    r.glow(72, 12, 100, 0.36)
    r.body(48, 24, 1.05, lean=0.35)
    r.body(98, 28, 1.0, lean=-0.35)


def yoga(r, f):
    r.glow(110, 26, 100, 0.34)
    r.oval(62, 26, 8, 9)
    r.poly((55, 36), (69, 36), (68, 62), (57, 62))
    r.line((56, 39), (46, 22), (62, 5), t=4.6)
    r.line((68, 39), (78, 22), (62, 5), t=4.6)
    r.line((64, 60), (64, 101), t=7)
    r.line((60, 62), (36, 72), (62, 80), t=6.5)


def bed_jumper(r, f):
    r.glow(26, 20)
    up = abs(math.sin(math.pi * f)) * 24
    y = 34 - up + 12
    r.oval(80, y, 8.5, 9.5)
    r.poly((72, y + 9), (88, y + 9), (86, y + 32), (74, y + 32))
    r.line((73, y + 12), (56, y + 4 - up * 0.5), t=5)
    r.line((87, y + 12), (104, y + 4 - up * 0.5), t=5)
    r.line((77, y + 30), (72, min(y + 46, 84)), t=5.5)
    r.line((83, y + 30), (89, min(y + 46, 84)), t=5.5)
    r.rect(30, 82, 136, 101, K, 3)
    r.rect(126, 56, 134, 101)
    r.rect(34, 77, 56, 84, S, 3)


def washing_line(r, f):
    r.glow(72, 70, 105, 0.34)
    r.curve((0, 14), (72, 26), (143, 14), t=1.8)
    s = sway(f, 7)
    r.poly((18, 18), (46, 21), (48 + s, 62), (17 + s, 60))
    r.poly((60, 22), (84, 22), (84 + s, 36), (78 + s, 36), (80 + s, 72), (64 + s, 72), (66 + s, 36), (58 + s, 36), c=D)
    r.poly((98, 20), (126, 17), (124 + s, 82), (113 + s, 82), (112 + s * 0.5, 44), (108 + s, 82), (97 + s, 82))


def washing_machine(r, f):
    r.glow(26, 26)
    r.rect(48, 18, 122, 101, D, 4)
    r.rect(54, 23, 90, 32, S)
    r.oval(108, 28, 4.4, c=0.95)
    r.oval(85, 66, 27)
    r.oval(85, 66, 21, c=0.82)
    for i in range(3):
        a = TAU * (i / 3 + f / 3)
        r.oval(85 + 10 * math.cos(a), 66 + 10 * math.sin(a), 8.5, 6.5, [K, D, M][0])


def fridge_raider(r, f):
    r.glow(98, 50, 105, 0.55)
    r.rect(94, 6, 140, 101, D)
    r.rect(94, 10, 116, 98, 1.0)
    for y in (32, 54, 76):
        r.rect(94, y, 116, y + 3, M)
    r.rect(98, 22, 104, 32)
    r.rect(106, 44, 113, 54, D)
    r.oval(56, 28, 10, 11)
    r.poly((36, 101), (40, 52), (50, 42), (66, 42), (74, 56), (74, 101))
    r.line((68, 52), (92, 60), t=7)


def stairs(r, f):
    r.glow(34, 18)
    for i in range(7):
        r.rect(20 + i * 18, 92 - i * 13, 143, 106 - i * 13)
    n = f * 1.0
    x, y = 24 + 18 * 4 * n, 90 - 13 * 4 * n - abs(math.sin(TAU * 2 * n)) * 3
    r.oval(x, y - 42, 7, 8)
    r.rect(x - 7, y - 34, x + 7, y - 14, K, 4)
    r.line((x - 2, y - 16), (x - 6 + sway(2 * n, 6), y), t=5)
    r.line((x + 2, y - 16), (x + 6 - sway(2 * n, 6), y - 1), t=5)


def spiral_stair(r, f):
    r.glow(24, 40)
    r.rect(80, 0, 86, 101)
    for i in range(9):
        a = i * 0.72
        r.poly((83, 96 - i * 12), (83 + 44 * math.cos(a), 92 - i * 12), (83 + 44 * math.cos(a + 0.5), 98 - i * 12), c=K if math.sin(a) > -0.2 else D)


def umbrella(r, f):
    r.glow(24, 24)
    r.poly((30, 62), (44, 34), (72, 22), (100, 34), (114, 62), (100, 56), (86, 62), (72, 56), (58, 62), (44, 56))
    r.line((72, 14), (72, 88), t=3)
    r.curve((72, 88), (72, 98), (82, 92), t=3.4)
    r.rect(0, 97, 143, 101, D)


def paper_lanterns(r, f):
    r.glow(72, 40, 105, 0.42)
    for x, y, s in ((28, 34, 16), (74, 22, 19), (116, 46, 15)):
        r.line((x, 0), (x, y - s), t=1.8)
        r.oval(x, y, s, s * 0.92, D)
        for j in (-0.5, 0, 0.5):
            r.rect(x - s * math.sqrt(1 - j * j) + 1, y + j * s, x + s * math.sqrt(1 - j * j) - 1, y + j * s + 1.8, S)
        r.rect(x - 5, y + s * 0.9, x + 5, y + s * 0.9 + 3)


def fairy_lights(r, f):
    r.glow(72, 90, 110, 0.5)
    r.curve((0, 8), (38, 46), (72, 14), t=1.6)
    r.curve((72, 14), (106, 48), (143, 8), t=1.6)
    for i in range(10):
        u = (i % 5 + 0.5) / 5
        x0 = 0 if i < 5 else 72
        y = (1 - u) ** 2 * (8 if i < 5 else 14) + 2 * u * (1 - u) * 47 + u * u * (14 if i < 5 else 8)
        on = (i + int(f * FRAMES + 0.5)) % 4 < 2
        r.oval(x0 + 71 * u, y + 6, 4.4, 5.6, 1.0 if on else D)
        r.oval(x0 + 71 * u, y + 1, 2)
    r.rect(26, 80, 118, 101, K, 5)
    r.rect(34, 70, 60, 82, D, 4)


def globe(r, f):
    r.glow(28, 30)
    r.oval(84, 44, 26)
    x = 84
    r.poly((x - 14, 28), (x - 2, 24), (x + 2, 36), (x - 6, 46), (x - 18, 42), c=S)
    r.poly((x + 6, 44), (x + 18, 40), (x + 18, 54), (x + 8, 62), c=S)
    r.curve((64, 16), (128, 30), (92, 78), t=3)
    r.rect(80, 74, 88, 88)
    r.rect(62, 88, 106, 94)
    r.rect(0, 94, 143, 101, D)


def chess(r, f):
    r.glow(72, 12)
    r.rect(20, 76, 123, 82)
    for x, h, c in ((36, 30, K), (54, 20, D), (90, 20, K), (108, 32, D)):
        r.poly((x - 8, 76), (x + 8, 76), (x + 4, 76 - h * 0.7), (x - 4, 76 - h * 0.7), c=c)
        r.oval(x, 76 - h * 0.8, 6, c=c)
    r.rect(33, 38, 39, 50)
    r.line((108, 40), (108, 52), t=2.6, c=D)
    r.rect(66, 82, 77, 101)


def drum_kit(r, f):
    r.glow(20, 20, 110, 0.36)
    r.oval(76, 74, 25, 25)
    r.oval(76, 74, 19, 19, S)
    r.rect(44, 38, 70, 56, K, 3)
    r.rect(80, 38, 106, 56, K, 3)
    r.line((24, 101), (24, 34), t=2.4)
    r.poly((6, 38), (42, 28), (42, 31), (8, 41))
    r.line((126, 101), (124, 30), t=2.4)
    r.poly((106, 26), (143, 34), (143, 37), (106, 29))


def rocking_chair(r, f):
    r.glow(112, 24)
    a = sway(f, 0.17)
    ca, sa = math.cos(a), math.sin(a)

    def at(x, y):
        x, y = x - 62, y - 96
        return 62 + x * ca - y * sa, 96 + x * sa + y * ca
    r.line(at(36, 60), at(28, 16), t=4)
    r.line(at(36, 60), at(80, 62), t=4)
    r.line(*[at(62 + 40 * math.sin(u), 60 + 36 * math.cos(u)) for u in np.linspace(-0.95, 0.95, 9)], t=4)
    r.line(at(40, 60), at(40, 88), t=3.4)
    r.line(at(78, 62), at(82, 88), t=3.4)
    r.oval(*at(48, 24), 9, 10)
    r.poly(at(36, 36), at(56, 34), at(64, 62), at(38, 62))
    r.line(at(60, 58), at(84, 62), at(88, 90), t=7)


def lava_lamp(r, f):
    r.glow(72, 50, 88, 0.55)
    r.poly((56, 14), (88, 14), (98, 74), (46, 74), c=0.90)
    for i, (x, s) in enumerate(((66, 9), (78, 7), (72, 11))):
        u = (f + i / 3) % 1.0
        r.oval(x, 72 - 54 * u, s * (0.75 + 0.35 * math.sin(math.pi * u)), s * (0.7 + 0.6 * math.sin(math.pi * u)))
    r.poly((46, 72), (98, 72), (90, 92), (96, 101), (48, 101), (54, 92))
    r.poly((56, 16), (88, 16), (82, 4), (62, 4))


def on_the_phone(r, f):
    r.glow(72, 14, 105, 0.36)
    x = 72 + 40 * math.cos(TAU * f)
    way = -1 if math.sin(TAU * f) > 0 else 1
    r.oval(x, 26, 9, 10)
    r.poly((x - 14, 101), (x - 13, 48), (x - 6, 38), (x + 6, 38), (x + 13, 48), (x + 14, 101))
    r.line((x + way * 11, 48), (x + way * 20, 42), (x + way * 10, 28), t=5.5)
    r.rect(x + way * 10 - 2.6, 18, x + way * 10 + 2.6, 34)


def vacuuming(r, f):
    r.glow(112, 14)
    s = sway(f, 13)
    r.oval(40, 24, 9, 10)
    r.poly((28, 74), (28, 44), (36, 36), (48, 38), (54, 50), (50, 74))
    r.line((34, 72), (30, 101), t=7)
    r.line((44, 72), (50, 101), t=7)
    r.line((48, 46), (66 + s * 0.5, 56), t=6)
    r.line((62 + s * 0.4, 48), (98 + s, 94), t=3.4)
    r.poly((88 + s, 92), (114 + s, 92), (118 + s, 101), (84 + s, 101))


def ironing(r, f):
    r.glow(26, 16)
    r.poly((22, 64), (112, 64), (126, 60), (112, 57), (22, 57))
    r.line((48, 64), (88, 101), t=3)
    r.line((88, 64), (48, 101), t=3)
    r.poly((64, 57), (92, 57), (86, 46), (70, 46))
    r.curve((72, 46), (78, 34), (86, 46), t=3)
    r.poly((110, 6), (128, 6), (136, 44), (102, 44), c=D)


def two_screens(r, f):
    r.glow(72, 46, 90, 0.6)
    for x in (16, 78):
        r.rect(x, 22, x + 52, 62)
        r.rect(x + 4, 26, x + 48, 58, 0.98)
    for i, w in enumerate((30, 20, 34, 14)):
        r.rect(24, 31 + i * 7, 24 + w, 34 + i * 7, M)
    r.poly((82, 58), (94, 42), (104, 50), (122, 32), (122, 58), c=M)
    r.rect(38, 62, 46, 76)
    r.rect(100, 62, 108, 76)
    r.rect(0, 76, 143, 82)
    r.rect(44, 71, 98, 76)


def bonsai(r, f):
    r.glow(108, 26)
    r.rect(36, 80, 104, 92)
    r.rect(28, 92, 112, 96)
    r.curve((66, 80), (92, 62), (62, 46), t=7)
    r.curve((66, 54), (84, 46), (98, 44), t=4)
    r.oval(54, 36, 25, 11)
    r.oval(70, 23, 19, 9)
    r.oval(103, 42, 18, 8)


def bouquet(r, f):
    r.glow(30, 40)
    r.poly((74, 62), (106, 62), (100, 101), (80, 101))
    for x, y, s in ((64, 38, 9), (82, 22, 10), (102, 26, 9), (118, 44, 8), (92, 44, 9)):
        r.line((90, 64), (x, y), t=2.4)
        for i in range(5):
            r.oval(x + s * 0.75 * math.cos(TAU * i / 5), y + s * 0.75 * math.sin(TAU * i / 5), s * 0.55, c=K)
        r.oval(x, y, s * 0.42, c=S)


def teddy(r, f):
    r.glow(112, 26)
    r.oval(62, 80, 21, 23)
    r.oval(62, 45, 18, 16)
    r.oval(47, 31, 7)
    r.oval(77, 31, 7)
    r.oval(62, 50, 8, 6, S)
    r.oval(62, 47, 3, 2.4)
    r.oval(40, 74, 7, 12)
    r.oval(84, 74, 7, 12)
    r.oval(47, 97, 11, 8, D)
    r.oval(77, 97, 11, 8, D)


def model_ship(r, f):
    r.glow(72, 26, 100, 0.36)
    r.poly((26, 66), (118, 66), (106, 84), (40, 84))
    r.line((60, 66), (60, 10), t=2.6)
    r.line((88, 66), (88, 18), t=2.6)
    r.poly((58, 14), (34, 58), (58, 58), c=D)
    r.poly((62, 14), (84, 56), (62, 58))
    r.poly((90, 22), (114, 58), (90, 58), c=D)
    r.rect(48, 84, 56, 94)
    r.rect(90, 84, 98, 94)
    r.rect(20, 94, 124, 99)


def goldfish_bowl(r, f):
    r.glow(30, 26)
    r.oval(82, 56, 31, 29, D)
    r.oval(82, 56, 27, 25, 0.92)
    r.rect(62, 22, 102, 32, 0.92)
    r.rect(60, 25, 104, 29)
    a = TAU * f
    x, y, way = 82 + 14 * math.cos(a), 56 + 5 * math.sin(2 * a), -1 if math.sin(a) > 0 else 1
    r.oval(x, y, 8.5, 5.5)
    r.poly((x - way * 6, y), (x - way * 15, y - 7), (x - way * 15, y + 7))
    r.rect(40, 86, 124, 91)


def two_cats(r, f):
    r.glow(72, 14)
    for x, s, c in ((44, 1.0, K), (100, 0.82, D)):
        r.oval(x, 100 - 22 * s, 17 * s, 25 * s, c)
        y = 100 - 54 * s
        r.oval(x, y, 13 * s, 11.5 * s, c)
        r.poly((x - 12 * s, y), (x - 11 * s, y - 20 * s), (x - 1, y - 8 * s), c=c)
        r.poly((x + 12 * s, y), (x + 11 * s, y - 20 * s), (x + 1, y - 8 * s), c=c)
    r.curve((57, 96), (74, 96), (72, 72), t=5)


def weight_lifter(r, f):
    r.glow(72, 40, 105, 0.36)
    up = 13 * (0.5 - 0.5 * math.cos(TAU * f))
    y = 26 - up
    r.oval(72, 38, 9, 10)
    r.poly((56, 50), (88, 50), (83, 80), (61, 80))
    r.line((64, 78), (56, 101), t=8)
    r.line((80, 78), (88, 101), t=8)
    r.line((58, 53), (44, 44 - up * 0.3), (46, y), t=6)
    r.line((86, 53), (100, 44 - up * 0.3), (98, y), t=6)
    r.line((16, y), (128, y), t=3)
    for x in (18, 126):
        r.rect(x - 5, y - 15, x + 5, y + 15, K, 2)


def juggler(r, f):
    r.glow(116, 30, 105, 0.36)
    r.body(72, 40, 0.92)
    r.line((58, 74), (40, 74), (42, 58 + sway(f, 4)), t=6)
    r.line((86, 74), (104, 74), (102, 58 - sway(f, 4)), t=6)
    for i in range(3):
        u = (f + i / 3) % 1.0
        r.oval(43 + 58 * u, 54 - 196 * u * (1 - u), 5.8)


def rocket(r, f):
    r.glow(30, 30)
    r.poly((84, 4), (100, 32), (100, 74), (68, 74), (68, 32))
    r.oval(84, 38, 8, c=0.95)
    r.poly((68, 54), (52, 84), (68, 76), c=D)
    r.poly((100, 54), (116, 84), (100, 76), c=D)
    r.rect(76, 74, 92, 82)
    r.rect(36, 92, 132, 97)
    r.line((84, 82), (84, 92), t=4)


def owl(r, f):
    r.glow(26, 24)
    r.oval(84, 58, 24, 32)
    r.poly((62, 40), (62, 16), (80, 28))
    r.poly((106, 40), (106, 16), (88, 28))
    shut = 0.22 < f < 0.4                                        # it blinks
    for x in (74, 94):
        r.oval(x, 42, 8.5, 1.8 if shut else 8.5, c=0.98)
        if not shut:
            r.oval(x, 42, 3.8)
    r.poly((84, 46), (88, 54), (80, 54), c=S)
    r.rect(46, 88, 122, 93)


def wardrobe(r, f):
    r.glow(120, 80)
    r.rect(0, 10, 143, 14)
    for x, h, c in ((20, 60, K), (42, 70, D), (62, 54, K), (84, 66, M), (106, 58, K)):
        r.curve((x, 14), (x + 6, 18), (x, 24), t=1.8)
        r.poly((x, 22), (x + 12, 30), (x + 10, 22 + h), (x - 10, 22 + h), (x - 12, 30), c=c)


def surfboard(r, f):
    r.glow(26, 30)
    r.oval(96, 50, 13, 52)
    r.line((96, 2), (96, 98), t=1.8, c=S)
    r.oval(56, 66, 17, 10, D)
    r.oval(56, 66, 12, 6, 0.95)
    r.line((74, 62), (74, 36), t=3.4)


def trophies(r, f):
    r.glow(72, 30, 100, 0.36)
    r.rect(8, 78, 135, 83)
    for x, s in ((34, 0.8), (72, 1.15), (110, 0.7)):
        y = 78
        r.rect(x - 11 * s, y - 9 * s, x + 11 * s, y)
        r.rect(x - 2.6 * s, y - 24 * s, x + 2.6 * s, y - 8 * s)
        r.poly((x - 14 * s, y - 54 * s), (x + 14 * s, y - 54 * s), (x + 8 * s, y - 26 * s), (x - 8 * s, y - 26 * s))
        r.ring(x - 14 * s, y - 43 * s, 7 * s, 2.4)
        r.ring(x + 14 * s, y - 43 * s, 7 * s, 2.4)


def bathtub(r, f):
    r.glow(112, 24)
    r.rect(20, 62, 124, 88, K, 10)
    r.rect(14, 58, 130, 64)
    r.oval(44, 46, 9, 10)
    for x, y, s in ((62, 55, 7), (74, 52, 9), (88, 55, 8), (100, 56, 5)):
        r.oval(x, y, s, c=S)
    r.oval(32, 92, 5)
    r.oval(112, 92, 5)
    r.line((118, 58), (118, 34), (106, 34), t=3)


def hammock(r, f):
    r.glow(72, 12, 100, 0.36)
    r.line((8, 101), (18, 20), t=4)
    r.line((135, 101), (125, 20), t=4)
    r.curve((18, 28), (72, 104), (125, 28), t=5)
    r.oval(40, 48, 9)
    r.poly((44, 52), (70, 58), (104, 48), (100, 60), (72, 72), (48, 64), c=D)


def arcade(r, f):
    r.glow(104, 38, 90, 0.6)
    r.poly((82, 10), (124, 10), (124, 101), (82, 101), (82, 66), (72, 60), (82, 52))
    r.rect(88, 22, 118, 48, 1.0)
    for x, y in ((92, 28), (100, 28), (108, 28), (96, 34), (104, 34)):
        r.rect(x, y, x + 5, y + 3.4, D)
    r.oval(44, 34, 9.5, 10.5)
    r.poly((28, 101), (30, 58), (38, 47), (50, 47), (58, 58), (58, 101))
    r.line((54, 56), (74, 60), t=6)


def kitchen_rail(r, f):
    r.glow(72, 84)
    r.rect(6, 12, 137, 16)
    r.line((26, 16), (26, 36), t=2.6)
    r.oval(26, 48, 13)
    r.line((54, 16), (54, 46), t=2.6)
    r.oval(54, 53, 6, 9)
    r.line((80, 16), (80, 30), t=2.6)
    r.poly((71, 30), (89, 30), (92, 58), (68, 58), c=D)
    r.line((112, 16), (112, 34), t=2.6)
    for i in (-7, -2.4, 2.4, 7):
        r.curve((112, 34), (112 + i * 1.7, 48), (112 + i * 0.4, 62), t=1.8)


def fireplace(r, f):
    r.glow(72, 74, 110, 0.36)
    r.rect(22, 34, 121, 42)
    r.rect(28, 42, 46, 101, D)
    r.rect(97, 42, 115, 101, D)
    r.rect(46, 42, 97, 52, D)
    r.rect(46, 52, 97, 101, K)
    for i, (x, h) in enumerate(((56, 26), (66, 36), (77, 32), (87, 24))):
        n = h + sway(f, 6, i * 0.29)
        r.poly((x - 8, 97), (x - 5, 97 - n * 0.55), (x + sway(f, 4, i * 0.4), 97 - n), (x + 6, 97 - n * 0.5), (x + 8, 97), c=1.0)
    r.rect(50, 94, 93, 99, D)
    r.oval(40, 27, 5, 7)
    r.rect(92, 20, 106, 34)


def swing_seat(r, f):
    r.glow(26, 16)
    a = sway(f, 0.26)
    x, y = 84 + 74 * math.sin(a), 74 * math.cos(a) - 2
    r.line((70, 0), (x - 13, y), t=1.8)
    r.line((98, 0), (x + 13, y), t=1.8)
    r.rect(x - 16, y, x + 16, y + 5)
    r.oval(x, y - 42, 8, 9)
    r.poly((x - 9, y), (x - 9, y - 30), (x + 9, y - 30), (x + 9, y))
    r.line((x + 4, y), (x + 14 + 12 * a, y + 6), (x + 14 + 34 * a, y + 24), t=6)


# --- the night owls: each a function of the drawing and of how much of the visit is gone, 0 to 1 ---

def waves_at_you(r, t):
    waves_hello(r, t * 3)


def encore(r, t):
    cellist(r, t * 3)


def lift_off(r, t):
    """It has stood there all this time. A light under it, and it is gone through the ceiling."""
    r.glow(30, 30)
    burn = max(0.0, (t - 0.18) / 0.82)
    up = 175 * max(0.0, burn - 0.14) ** 1.7
    shake = 1.2 * math.sin(t * 60) if 0 < burn < 0.5 else 0.0
    puff = min(1.0, burn * 2.6) * (1 - 0.75 * max(0.0, burn - 0.6) / 0.4)
    if burn > 0:
        for x, y, q in ((62, 88, 13), (84, 91, 16), (106, 88, 13), (46, 93, 9), (122, 93, 9)):
            r.oval(84 + (x - 84) * (0.5 + 0.8 * burn), y - 5 * burn, q * puff, q * 0.8 * puff, S)
        tail = 16 + 7 * math.sin(t * 47)
        r.poly((75 + shake, 82 - up), (93 + shake, 82 - up), (84 + shake, 84 + tail - up), c=1.0)
    x, y = shake, -up
    r.poly((84 + x, 4 + y), (100 + x, 32 + y), (100 + x, 74 + y), (68 + x, 74 + y), (68 + x, 32 + y))
    r.oval(84 + x, 38 + y, 8, c=0.95)
    r.poly((68 + x, 54 + y), (52 + x, 84 + y), (68 + x, 76 + y), c=D)
    r.poly((100 + x, 54 + y), (116 + x, 84 + y), (100 + x, 76 + y), c=D)
    r.rect(76 + x, 74 + y, 92 + x, 82 + y)
    r.rect(36, 92, 132, 97)
    if burn == 0:
        r.line((84, 82), (84, 92), t=4)


def records(r, t):
    """Notes come out of the horn and drift up."""
    gramophone(r, 0)
    for i in range(4):
        a = t * 1.9 - i * 0.36
        if 0 < a < 1:
            x, y = 84 - 66 * a, 24 + 10 * math.sin(a * 7 + i) - 8 * a
            r.oval(x, y + 8, 6.5, 5)
            r.line((x + 5, y + 8), (x + 5, y - 12), t=3.4)
            r.line((x + 5, y - 12), (x + 13, y - 7), t=3.8)


def tree_pose(r, t):
    """Very still, then not quite, then a foot down."""
    lost = max(0.0, (t - 0.35) / 0.65)
    down = min(1.0, max(0.0, (t - 0.80) / 0.12))
    a = 0.30 * lost * (1 - down) * math.sin(t * 34)
    out = min(1.0, 1.7 * lost)

    def at(x, y):
        dx, dy = x - 64, y - 101
        return 64 + dx * math.cos(a) - dy * math.sin(a), 101 + dx * math.sin(a) + dy * math.cos(a)

    def to(p, q):
        return at(*(m + (n - m) * out for m, n in zip(p, q)))
    r.glow(110, 26, 100, 0.34)
    r.oval(*at(62, 26), 8, 9)
    r.poly(at(55, 36), at(69, 36), at(68, 62), at(57, 62))
    r.line(at(56, 39), to((46, 22), (38, 34)), to((62, 5), (18, 26)), t=4.6)
    r.line(at(68, 39), to((78, 22), (86, 34)), to((62, 5), (106, 26)), t=4.6)
    r.line(at(64, 60), at(64, 101), t=7)
    r.line(at(60, 62), at(36 + 8 * down, 72 + 8 * down), at(62 - 18 * down, 80 + 21 * down), t=6.5)


# Window by window (0 to 6 across), floor by floor (the hours' five, then the minutes'); each room is somewhere once.
# Those that move are spread so that a numeral always has some.
PLAN = [
    [cat, library, swinging_lamp, bicycle, television, monstera, wall_clock],
    [roller_blind, owl, telescope, umbrella, gallery, coat_rack, goldfish_bowl],
    [dancer, reader, candles, trophies, easel, washing_machine, desk],
    [round_mirror, guitar, cooking, model_ship, bed_jumper, bunk_beds, weight_lifter],
    [fairy_lights, paper_lanterns, on_the_phone, globe, kitchen_rail, dog, chandelier],
    [pianist, shelf_and_vase, ceiling_fan, waves_hello, arcade, fish_tank, teddy],
    [ladder, bathtub, balloons, cellist, blowing_curtain, bonsai, bird_cage],
    [vacuuming, two_screens, grandfather_clock, rocket, couple, rocking_chair, bouquet],
    [bar_shelf, wardrobe, lava_lamp, gramophone, stairs, cot_mobile, little_tree],
    [juggler, fridge_raider, fireplace, yoga, two_cats, washing_line, cactuses],
]
SPARE = [dress_form, hanging_pots, chess, hammock, ironing, drum_kit, surfboard, venetian, spiral_stair, swing_seat]
MOVES = {cat, waves_hello, television, ceiling_fan, fish_tank, swinging_lamp, dancer, pianist, blowing_curtain, wall_clock, grandfather_clock, cellist, cot_mobile, cooking,
         candles, dog, bird_cage, little_tree, balloons, bed_jumper, washing_line, washing_machine, stairs, fairy_lights, rocking_chair, lava_lamp, on_the_phone, vacuuming,
         goldfish_bowl, weight_lifter, juggler, owl, fireplace, swing_seat}


# The minutes' digits leave the column between them dark, whatever the time. Whoever lives there is a night owl: once in a
# while one of them has a lamp on for a moment, long after the time is read, and puts it out again.
OWLS = {(3, 6): waves_at_you, (3, 7): encore, (3, 8): lift_off, (3, 9): records, (3, 10): tree_pose}


def scene(c, r):
    """The room in column c of floor r (0 to 10, floor 5 the shutters'), or None where nobody's light is ever on."""
    if 0 <= c < 7 and 0 <= r < 11 and r != 5:
        return PLAN[r - (r > 5)][c]
    return None


def moving():
    """The windows with something in them that moves: (column, floor)."""
    return [(c, r) for r in range(11) for c in range(7) if scene(c, r) in MOVES]


def drawn(kind, wide, high, f=0.0):
    """A room behind its window, its light 0 to 1, `wide` by `high`."""
    r = Room(wide, high)
    kind(r, f)
    return np.asarray(r.im.resize((wide, high), Image.BOX), np.float32) / 255


_flat = [k for row in PLAN for k in row]
assert len(set(_flat)) == 70, "a room twice"
