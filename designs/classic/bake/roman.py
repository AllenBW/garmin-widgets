"""The roman numerals a dial is painted with, as outlines: no numpy, so the generator can ask too.
Standing on the circle, feet to the centre, their serifs run together as enamellers ran them."""
import math

ROM = ['XII', 'I', 'II', 'III', 'IIII', 'V', 'VI', 'VII', 'VIII', 'IX', 'X', 'XI']


def outlines(k, ang, r0, r1, wt=.0118, th=.0036, join=True):
    """each stroke as [(x, y), ...] in fractions of the width from the centre, y down"""
    wide = {'I': .0175, 'V': .047, 'X': .047}
    adv = [wide[c] for c in k]
    gap = .0052
    tot = sum(adv) + gap * (len(k) - 1)
    a = math.radians(ang)
    u0 = -tot / 2
    quads = []

    def P(u, r):
        b = a + u / ((r0 + r1) / 2)
        return r * math.sin(b), -r * math.cos(b)

    def q(u1, ra, u2, rb, w, w2=None):
        w2 = w if w2 is None else w2
        quads.append([P(u1 - w / 2, ra), P(u1 + w / 2, ra), P(u2 + w2 / 2, rb), P(u2 - w2 / 2, rb)])
    ends = [[], []]
    for c, w in zip(k, adv):
        x = u0 + w / 2
        if c == 'I':
            q(x, r0, x, r1, wt)
            [e.append((x - wt * .5, x + wt * .5)) for e in ends]
        if c == 'V':
            q(x - w * .31, r1, x + .0006, r0 + .0002, wt, .0044)
            q(x + w * .33, r1, x + .0022, r0 + .0002, th, .0022)
            ends[1].append((x - w * .31 - wt * .5, x + w * .33 + th * .5))
        if c == 'X':
            q(x - w * .31, r1, x + w * .31, r0, wt)
            q(x + w * .31, r1, x - w * .31, r0, th)
            [e.append((x - w * .31 - wt * .4, x + w * .31 + wt * .4)) for e in ends]
        u0 += w + gap
    if join:
        for e, r in zip(ends, (r0 + .0012, r1 - .0012)):
            if e:
                l, h, n = min(x[0] for x in e) - .0042, max(x[1] for x in e) + .0042, 12
                quads.append([P(l + (h - l) * i / n, r - .0014) for i in range(n + 1)] + [P(l + (h - l) * i / n, r + .0014) for i in range(n, -1, -1)])
    return quads
