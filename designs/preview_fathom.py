#!/usr/bin/env python3
"""Render the Fathom face (design #67) with sample readings: what FathomView
draws, from the same tables and numerals (designs/gen_terrain.py fathom), the
same sky as Ridge (the Python of Lib.SunPath and Lib.MoonPath) and the same
fractions of the width, in the order and the way the watch draws them: the
eleven shafts (each BANDS quads of falling light, slanted to the angle the
water bends the light to and as deep as it reaches), the glint on the
surface over them (five ellipses), the surface, the sea floor's three lines
(each the floor in its colour with black floor a line lower), the time with
its black edge, the chevron above the glint, the Sun's count over the
surface and the readings.

    tools/venv/bin/python -I designs/preview_fathom.py out.png [w=454] [time=10:37] [date=2026-12-15]
            [place=39.1,-77.6,-5] [look=0] [set=0] [ink=0] [noloc] [standby] [sunclock] [h12] [chev=above] [x2]
    tools/venv/bin/python -I designs/preview_fathom.py --sheet out.png    every state, look and size
    tools/venv/bin/python -I designs/preview_fathom.py --day out.png      the light through a day in six frames,
                                                                          and the ways to say rising or setting
    tools/venv/bin/python -I designs/preview_fathom.py --check            standby's lit share at every size
    tools/venv/bin/python -I designs/preview_fathom.py --values           the numbers the unit tests hold the watch to

look is Lib.Look's number (0 your set, 1 4 5 high visibility in orange, blue
and green, 2 low light, 3 a new set each day); set is the colour set. chev is
how rising or setting is shown: above (the chevron over the glint: the
face's), beside (trailing the glint along the surface), disc (a small Sun
over the surface where its light comes in, the chevron beside it), none (the
sketch: only the glint's slow walk along the surface).
"""
import calendar
import math

import numpy as np
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))                                   # run with -I
sys.path.insert(0, str(HERE / "terrain"))
import gen_terrain as gen                                       # noqa: E402
import preview_ridge as pr                                      # noqa: E402
import sky                                                      # noqa: E402
from preview_ridge import (AMBER, CHEVRON, CHEVRON_INK, EDGE, FONTS, GLOW, INK_BOTTOM, INK_TOP, LABEL_EM,  # noqa: E402
                           MOON, MOON_RIM, SHIFT, SS, STANDBY_INK, STANDBY_LAND, caption, clock, hollow, lit_share,
                           moon_points, pen, rgb, round_off, scale, spread, sun_colour)

# FathomView's and Scene's own, the same names
UNIT = gen.UNIT
SURFACE = gen.FATHOM_SURFACE      # the surface's mean line
TIME_Y = 0.455                    # the numerals' ink centre: in the middle of the water
SURFACE_PEN = 0.0044
PENS = (0.0044, 0.0053, 0.0080)   # the floor's far, middle and near lines
ENTRY = 0.30                      # where the light comes in: 0.5 + this much of the sky's x
WATER = 1.333                     # the refractive index of water
LIGHT = 0.55                      # the shafts' light, of the light's strength
REACH_LEAST, REACH_MORE = 0.10, 0.55   # how deep the light reaches: the least, and more by the sine of its height
FLOOR_STEP = 2                    # FathomView's: the floor kept at every second point, awake
BANDS = 8                         # a shaft in this many bands of falling light
BAND = 0.45                       # each this many reaches deep
GLINT_LEVELS = (0.12, 0.30, 0.50, 0.70, 0.90)   # the glint: ellipses at these levels of the light
GLINT_GLOW = 0.75                 # the afterglow's glint at its brightest, of the glow's colour (Ridge's GLOW_PEAK)
CHEVRON_Y = 0.170                 # the chevron's centre: above the surface, over the glint
COUNT_Y, COUNT_X, COUNT_CLEAR = 0.170, 0.190, 0.030   # the Sun's count: on the chevron's line, this far from the middle, this clear of it
CHEVRON_GAP = 0.090               # the alternatives: beside the glint, or beside the small Sun
DISC_R, DISC_Y = 0.020, 0.160     # the alternative's small Sun
STANDBY_SURFACE = 0.45            # standby: the set's surface, dimmed
MOONLIGHT = 0x96ACD6
SETS = gen.APPS["fathom"]["sets"]
HOME = (39.1, -77.6, -5)


def colours(look, chosen, day, ink=0):
    """Sets.colours: [surface, far, middle, near, time] for a look"""
    if look in (1, 4, 5):
        c = {1: pr.BLAZE, 4: pr.ARC_BLUE, 5: pr.VOLT}[look]
        return [scale(c, 0.30), scale(c, 0.48), scale(c, 0.72), rgb(pr.WHITE), rgb(pr.WHITE)]
    if look == 2:
        return [scale(pr.LOW_GLOW, 0.22), scale(pr.LOW_GLOW, 0.36), scale(pr.LOW_GLOW, 0.55), scale(pr.CREAM, 0.90), rgb(pr.CREAM)]
    s = SETS[day % len(SETS)] if look == 3 else SETS[chosen]
    out = [rgb(v) for v in s[1:]]
    if 1 <= ink <= len(gen.TIME_COLOURS):                         # the time's own colour (Sets.colours), over your set and the daily one
        out[4] = rgb(gen.TIME_COLOURS[ink - 1][1])
    return out


def rgb_int(c):
    return (c[0] << 16) | (c[1] << 8) | c[2]


# ---------------------------------------------------------------- the arithmetic the watch shares (Water.mc)

def light(lat, lon, t, s):
    """Water.light: what lights the water, or None: the Sun while it is up
    (amber, orange under 12 degrees, its strength 0.25 at -6 degrees to 1 at
    12, as the sketch's light()); after it sets nothing but the afterglow's
    glint; at night the Moon while it is up, blue-grey, as strong as it is
    lit. (colour, strength, altitude, x across the sky, the bearing from the
    way the picture faces, is the Moon)"""
    if s["alt"] > sky.TWILIGHT:
        if s["alt"] <= sky.RISE_SET:
            return None
        k = min(1.0, max(0.0, (s["alt"] - sky.TWILIGHT) / (sky.LOW - sky.TWILIGHT)))
        return sun_colour(s["alt"]), 0.25 + 0.75 * k, s["alt"], s["x"], s["x"] * sky.span(lat), False
    alt, az = sky.moon_alt_az(lat, lon, t)
    if alt <= 0:
        return None
    x = sky.across(az, lat, s["north"])
    return MOONLIGHT, 0.15 + 0.45 * sky.moon_lit(t), alt, x, x * sky.span(lat), True


def bend(alt):
    """Water.bend: the light's angle from straight down under the surface,
    degrees: sin(it) = cos(altitude) / 1.333, so never more than 48.6"""
    return math.degrees(math.asin(math.cos(math.radians(max(alt, 0.0))) / WATER))


def lean(alt, rel):
    """Water.lean: how far across the screen a shaft goes for each of its
    depth, away from the side the light is on (rel: its bearing from the way
    the picture faces, degrees)"""
    return -math.tan(math.radians(bend(alt))) * math.sin(math.radians(rel))


def reach(alt):
    """Water.reach: the depth the light falls to 1/e in, as a fraction of the
    width: the higher the light, the deeper"""
    return REACH_LEAST + REACH_MORE * math.sin(math.radians(max(alt, 0.0)))


def entry(x):
    """Water.entry: where the light comes in, across the screen"""
    return 0.5 + max(-1.0, min(1.0, x)) * ENTRY


def steps(alt, rel, x, w):
    """What the scene is painted from, in the steps the watch keeps (it
    paints again only when one moves): the entry in whole px, the slant in
    whole degrees, the reach in hundredths"""
    deg = int(round(math.degrees(math.atan(lean(alt, rel)))))
    return int(round(entry(x) * w)), deg, int(round(reach(alt) * 100))


# ---------------------------------------------------------------- drawing

class State:
    def __init__(self, **kw):
        self.w, self.time, self.date, self.place = 454, (10, 37), (2026, 12, 15), HOME
        self.look, self.set, self.located, self.standby, self.h12, self.chev, self.ink = 0, 0, True, False, False, "above", 0
        self.__dict__.update(kw)


def time_mask(w, text, cx, cy):
    height, glyphs = gen.cells("fathom", w)
    total = sum(glyphs[ch].width for ch in text)
    m = Image.new("L", (w, w), 0)
    x = int(cx - total / 2)
    for ch in text:
        m.paste(glyphs[ch], (x, int(cy - height / 2)))
        x += glyphs[ch].width
    return m.point(lambda v: int(round(v / 85.0)) * 85)


# The water (round 6, the owner's A2): FathomView.water's colours from the
# set's surface colour, Scene's numbers
WATER_LIGHT, WATER_SHARE, WATER_DEEP = (0x14, 0x78, 0x96), 0.35, (0x00, 0x06, 0x0E)
STEP_FLOOR, LIGHT_IN_WATER, CREST_W, CREST_H = 0.72, 0.8, 0.030, 0.004
STEP_BANDS = (2, 2, 1, 1)      # Scene.STEP_BANDS: the light's bands in each step of water


def mixc(a, b, k):
    return tuple(int(x + (y - x) * k + 0.5) for x, y in zip(a, b))


def water(surface):
    """[the four steps' colours], skin, underside, crest: FathomView.water"""
    shallow = mixc(surface, WATER_LIGHT, WATER_SHARE)
    steps = [mixc(shallow, WATER_DEEP, (i / 3.4) ** 0.9) for i in range(4)]
    skin = mixc(surface, (255, 255, 255), 0.25)
    return steps, skin, mixc(surface, (0, 0, 0), 0.45), mixc(skin, (255, 255, 255), 0.4)


def added(a, b, k):
    """FathomView.add: a colour with another added, each channel at most white"""
    return tuple(min(255, x + int(y * k)) for x, y in zip(a, b))


def shafts(img, st, tint_of, ent, deg, rch, colour, strength, steps_ink=None):
    """The eleven shafts into img (w px, 1x), as FathomView.drawShafts: each
    in BANDS bands of falling light, each a thick line down its middle as
    wide as the band is at its middle depth"""
    w = st.w
    ys = int(round(SURFACE * w))
    ln = math.tan(math.radians(deg))
    depth = rch / 100.0
    d = ImageDraw.Draw(img)
    # FathomView.drawShafts: each step's parts drawn clipped to that step's depth
    imgs = [Image.new("RGBA", img.size, (0, 0, 0, 0)) for _ in range(len(steps_ink or []))]
    layers = [ImageDraw.Draw(i) for i in imgs]
    for at, wide, ink in gen.fathom_shafts():
        x0 = ent + at * w / UNIT
        if steps_ink is None:
            for j in range(BANDS):
                a, b = j * BAND * depth * w, (j + 1) * BAND * depth * w             # px
                level = round(math.exp(-(j + 0.5) * BAND), 4)                     # Scene.BAND_LEVELS
                pen_w = max(1, int(wide / UNIT * w * (1 + gen.FATHOM_SHAFT_SPREAD / 0.75 * (a + b) / 2 / w) + 0.5))
                light_c = scale(rgb_int(colour), strength * LIGHT * ink / 255.0 * level)
                d.line((int(x0 + ln * a + 0.5), int(ys + a + 0.5), int(x0 + ln * b + 0.5), int(ys + b + 0.5)),
                       fill=light_c, width=pen_w)
            continue
        # FathomView.shafts: bands that end where the steps of water do (STEP_BANDS a step) and
        # one under the last step's floor, each as bright as the light at its middle, added to its step
        reach = depth * w
        n, top = len(steps_ink), ys + 0.5
        each = (STEP_FLOOR - SURFACE) * w / n
        step_top = SURFACE * w
        deepest = BAND * BANDS * reach
        lit = strength * LIGHT / 255.0 * LIGHT_IN_WATER * ink
        c0 = tuple(colour)
        order = [(k, j) for k in range(n) for j in range(STEP_BANDS[k] + (1 if k == n - 1 else 0))]
        for k, j in order:
            part = each / STEP_BANDS[k]
            a = step_top + k * each + j * part - top
            b = deepest if (k == n - 1 and j == STEP_BANDS[k]) else a + part
            a, b = max(a, 0.0), min(b, deepest)
            if b - a < 1.0:
                if a >= deepest:
                    break
                continue
            mid = (a + b) / 2.0
            lv = math.exp(-mid / reach)
            lc = tuple(int(c * lit * lv) for c in c0)
            if max(lc) < 3:
                break
            col = tuple(min(255, u + c) for u, c in zip(steps_ink[k], lc))
            pen_w = max(1, int(wide / UNIT * w * (1 + gen.FATHOM_SHAFT_SPREAD / 0.75 * mid / w) + 0.5))
            layers[k].line((int(x0 + ln * a), int(top + a), int(x0 + ln * b), int(top + b)), fill=col, width=pen_w)

    if steps_ink:
        each = (STEP_FLOOR - SURFACE) * w / len(steps_ink)
        for k, layer in enumerate(imgs):
            y0 = 0 if k == 0 else int(SURFACE * w + k * each + 0.5)
            y1 = w if k == len(imgs) - 1 else int(SURFACE * w + (k + 1) * each + 0.5)
            clip = Image.new("L", img.size, 0)
            ImageDraw.Draw(clip).rectangle((0, y0, w, y1 - 1), fill=255)
            alpha = Image.fromarray(np.minimum(np.asarray(layer.split()[3]), np.asarray(clip)))
            img.paste(layer.convert("RGB"), (0, 0), alpha)


def glint(img, st, ent, tint, base=(0, 0, 0)):
    w = st.w
    ys = int(round(SURFACE * w))
    d = ImageDraw.Draw(img)
    for level in GLINT_LEVELS:
        k = math.sqrt(-math.log(level))
        rx, ry = gen.FATHOM_GLINT[0] * k * w, gen.FATHOM_GLINT[1] * k * w
        d.ellipse((ent - rx, ys - ry, ent + rx, ys + ry), fill=added(base, rgb(tint), level))


def chevron_pts(cx, cy, climbing):
    k = -1 if climbing else 1
    return [(cx - CHEVRON, cy - k * 0.009), (cx, cy + k * 0.011), (cx + CHEVRON, cy - k * 0.009)]


def face(st):
    """The face at st.w px, as FathomView.onUpdate draws it"""
    w = st.w
    lat, lon, zone = st.place
    day = sky.unix(*st.date, 0, 0, zone)
    t = day + st.time[0] * 3600 + st.time[1] * 60
    s = sky.now(lat, lon, t, day) if st.located else None
    palette = colours(st.look, st.set, calendar.timegm(st.date + (0, 0, 0)) // 86400, st.ink)
    ink = palette[4]
    floor = gen.fathom_floor()
    slants = [gen.slant(line) for line in floor]
    bands = [pr.edges(line, sl, w, pen(w, p)) for line, sl, p in zip(floor, slants, PENS)]
    xs = [k * (w - 1) // (gen.POINTS - 1) for k in range(gen.POINTS)]
    surface = gen.fathom_surface()
    sxs = [k * (w - 1) / (gen.FATHOM_SURFACE_POINTS - 1) for k in range(gen.FATHOM_SURFACE_POINTS)]
    S = SS
    dx = dy = 0
    if st.standby:
        step = pen(w, SHIFT)
        m = st.time[1]
        dx, dy = ((m % 5) - 2) * step, (((2 * m + m // 5 + 1) % 5) - 2) * step        # Lib.Aod.offset
    text = clock(t, zone, st.h12)

    # the water, then the light, at 1x as the watch draws them
    base = Image.new("RGB", (w, w), (0, 0, 0))
    shapes = gen.fathom_shapes(w)
    steps_ink, skin, underside, crest = water(palette[0])
    if not st.standby:
        bd = ImageDraw.Draw(base)
        bd.polygon([tuple(p_) for p_ in shapes["steps"][0]], fill=steps_ink[0])
        each = (STEP_FLOOR - SURFACE) * w / len(steps_ink)
        for i in range(1, len(steps_ink)):           # the flat steps, as FathomView fills them
            bd.rectangle([0, int(SURFACE * w + i * each + 0.5), w, w], fill=steps_ink[i])
    lit = light(lat, lon, t, s) if s is not None and not st.standby else None
    ent = None
    if lit is not None:
        colour, strength, alt, x, rel, _ = lit
        ent, deg, rch = steps(alt, rel, x, w)
        shafts(base, st, None, ent, deg, rch, rgb(colour), strength, steps_ink)
        glint(base, st, ent, rgb_int(scale(colour, strength)), steps_ink[0])
    elif s is not None and not st.standby and s["phase"] == sky.GLOW:        # the afterglow: a glint where it went down
        ent = int(round(entry(s["x"]) * w))
        g = 1 - (s["alt"] - sky.RISE_SET) / (sky.TWILIGHT - sky.RISE_SET)
        glint(base, st, ent, rgb_int(scale(GLOW, GLINT_GLOW * max(0.0, min(1.0, g)))), steps_ink[0])
    img = base.resize((w * S, w * S), Image.NEAREST)
    d = ImageDraw.Draw(img)
    P = lambda frac: frac * w * S

    def ground(edge, colour, ex=0, ey=0, step=1):
        """FathomView.under: everything under an edge at every step-th of its
        points, in a colour (two halves); awake the watch keeps it at every
        FLOOR_STEP-th"""
        e, x_ = edge[::step], xs[::step]
        n = len(e)
        for lo, hi in ((0, n // 2), (n // 2 - 1, n - 1)):
            pts = [((x_[k] + ex) * S, (e[k] + ey) * S) for k in range(lo, hi + 1)]
            d.polygon(pts + [((x_[hi] + ex + 1) * S, w * S), ((x_[lo] + ex) * S, w * S)], fill=colour)

    def surface_line(colour, thick):
        """FathomView.surface: a line `thick` px under its heights, a segment between each two"""
        tops = [(sxs[k], int(surface[k] * w / UNIT + 0.5)) for k in range(len(surface))]
        for (xa, ya), (xb, yb) in zip(tops, tops[1:]):
            d.line(((xa * S, (ya + thick / 2) * S), (xb * S, (yb + thick / 2) * S)), fill=colour, width=thick * S)

    def strip(colour, thick, ex=0, ey=0):
        """FathomView.drawSurface: the surface as two strip polygons, thick px"""
        n = len(surface)
        tops = [(sxs[k] + ex, int(surface[k] * w / UNIT + 0.5) + ey) for k in range(n)]
        for lo, hi in ((0, n // 2), (n // 2, n - 1)):
            part = tops[lo:hi + 1]
            poly = part + [(x_, y_ + thick) for x_, y_ in reversed(part)]
            d.polygon([(x_ * S, y_ * S) for x_, y_ in poly], fill=colour)

    if st.standby:
        strip(tuple(int(v * STANDBY_SURFACE) for v in palette[0]), 1, dx, dy)
        ground(bands[2][0], tuple(int(v * STANDBY_LAND) for v in palette[3]), dx, dy)
        ground(bands[2][0], (0, 0, 0), dx, dy + 1)
        img = img.resize((w, w), Image.LANCZOS)
        mask = time_mask(w, text, w / 2 + dx, TIME_Y * w + dy)
        img.paste((0, 0, 0), (0, 0), spread(mask, 2))
        img.paste(tuple(int(v * STANDBY_INK) for v in ink), (0, 0), hollow(mask))
        return img

    # the surface and the floor as FathomView fills them: the shapes the generator made for this width
    # (gen_terrain.fathom_shapes): the surface's two strips, black under the far line, each line's strips
    for poly in shapes["under"]:                     # the surface from below: its underside, its skin, the crests lit
        d.polygon([(x_ * S, y_ * S) for x_, y_ in poly], fill=underside)
    for poly in shapes["surface"]:
        d.polygon([(x_ * S, y_ * S) for x_, y_ in poly], fill=skin)
    for cx, cy in shapes["crests"]:
        d.ellipse(((cx - CREST_W * w) * S, (cy - CREST_H * w) * S, (cx + CREST_W * w) * S, (cy + CREST_H * w) * S), fill=crest)
    for poly in shapes["black"]:
        d.polygon([(x_ * S, y_ * S) for x_, y_ in poly], fill=(0, 0, 0))
    for strips, colour in zip(shapes["lines"], palette[1:4]):
        for poly in strips:
            d.polygon([(x_ * S, y_ * S) for x_, y_ in poly], fill=colour)
    img = img.resize((w, w), Image.LANCZOS)
    mask = time_mask(w, text, w / 2, TIME_Y * w)
    img.paste((0, 0, 0), (0, 0), spread(mask, pen(w, EDGE)))
    img.paste(ink, (0, 0), mask)
    big = img.resize((w * S, w * S), Image.NEAREST)
    d = ImageDraw.Draw(big)
    up = s is not None and s["alt"] > sky.RISE_SET
    if up and st.chev != "none":
        cx = entry(s["x"])
        if st.chev == "above":
            pts = chevron_pts(cx, CHEVRON_Y, s["climbing"])
        else:
            if st.chev == "disc":
                d.ellipse((P(cx - DISC_R - 0.006), P(DISC_Y - DISC_R - 0.006), P(cx + DISC_R + 0.006), P(DISC_Y + DISC_R + 0.006)), fill=(0, 0, 0))
                d.ellipse((P(cx - DISC_R), P(DISC_Y - DISC_R), P(cx + DISC_R), P(DISC_Y + DISC_R)), fill=rgb(sun_colour(s["alt"])))
            gx = pr.chevron_x(cx, s["climbing"]) if st.chev == "disc" else cx + (CHEVRON_GAP if (cx > 0.5) != s["climbing"] else -CHEVRON_GAP)
            pts = chevron_pts(gx, DISC_Y if st.chev == "disc" else CHEVRON_Y + 0.012, s["climbing"])
        pts = [(P(a), P(b)) for a, b in pts]
        d.line(pts, fill=(0, 0, 0), width=pen(w, 0.0154) * S, joint="curve")
        d.line(pts, fill=rgb(CHEVRON_INK), width=pen(w, 0.0066) * S, joint="curve")
    elif st.chev == "disc" and lit is not None and lit[5]:                # the alternative's Moon
        cx = entry(lit[3])
        tilt = sky.moon_tilt(lat, lon, t)
        phase = sky.moon_phase(t)
        r = DISC_R
        if math.cos(2 * math.pi * phase) < 0.98:
            d.polygon([(P(cx) + u * w * S, P(DISC_Y) + v * w * S) for u, v in moon_points(r, phase, -tilt if s["north"] else tilt)], fill=rgb(MOON))
        d.ellipse((P(cx - r), P(DISC_Y - r), P(cx + r), P(DISC_Y + r)), outline=rgb(MOON_RIM), width=S)
    words(d, st, s, t, zone, ink, entry(s["x"]) if up and st.chev != "none" else None)
    return big.resize((w, w), Image.LANCZOS)


def count_left(w, total, rises, north, chevron):
    """FathomView.countLeft: the Sun's count's left edge, px. On the side of
    its next rising or setting, COUNT_X from the middle; on the other side
    where the chevron (its centre, a fraction of the width, or None) stands
    there."""
    side = (-1 if rises else 1) * (-1 if north else 1)
    x0 = (0.5 + side * COUNT_X) * w - total / 2
    clear = (CHEVRON + COUNT_CLEAR) * w
    if chevron is not None and chevron * w + clear > x0 and chevron * w - clear < x0 + total:
        x0 = (0.5 - side * COUNT_X) * w - total / 2
    return x0


def words(d, st, s, t, zone, ink, chevron):
    """FathomView.drawWords: the Sun's count over the surface beside the
    chevron while the third reading is the Sun, the readings' row under the
    floor (and a third other than the Sun as the line under it); or a
    hold's look name alone where the row stands"""
    w = st.w
    title = getattr(st, "title", None)
    if title:
        pr.write(d, w, w / 2, pr.ROW_ALONE_Y * w, pr.LABEL_EM, title, ink, "m")
        return
    line = getattr(st, "line", "sun")
    if line == "sun" and s is not None and s["next"] is not None:
        secs = s["next"][1] - t
        text = pr.clock(s["next"][1], zone, st.h12) if getattr(st, "sunclock", False) else ("NOW" if secs < 60 else pr.span(secs))
        icon, gap = pr.READ_EM * pr.ICON * w, pr.READ_EM * pr.ICON_GAP * w
        total = icon + gap + pr.width(w, pr.READ_EM, text)
        x0 = count_left(w, total, s["next"][0], s["north"], chevron)
        pr.faces.sun(pr._Icons(d, w), (x0 + icon / 2) * pr.SS, COUNT_Y * w * pr.SS, icon * pr.SS, pr.AMBER, s["next"][0])
        pr.write(d, w, x0 + icon + gap, COUNT_Y * w, pr.READ_EM, text, pr.rgb(pr.AMBER))
    pr.readings_row(d, w, getattr(st, "left", "heart"), getattr(st, "right", "temperature"), line, ink)


# ---------------------------------------------------------------- the sheets

TROMSO, SINGAPORE, CAPE_TOWN = (69.6, 19.0, 1), (1.3, 103.8, 8), (-33.9, 18.4, 2)
STATES = [
    ("day, 10:37: the sample", {}),
    ("sunrise 07:40", dict(time=(7, 40))),
    ("solar noon 12:05", dict(time=(12, 5))),
    ("low Sun 15:40", dict(time=(15, 40))),
    ("sunset 16:44", dict(time=(16, 44))),
    ("the afterglow 17:05", dict(time=(17, 5))),
    ("night, the Moon up 21:05", dict(time=(21, 5))),
    ("night, the Moon down 03:00", dict(time=(3, 0))),
    ("full Moon, 23 Dec 23:30", dict(time=(23, 30), date=(2026, 12, 23))),
    ("no location yet", dict(located=False)),
    ("polar day: Tromsø 21 June, no count", dict(place=TROMSO, date=(2026, 6, 21), time=(23, 10))),
    ("midsummer noon 13:10", dict(date=(2026, 6, 21), time=(13, 10))),
    ("Singapore 12:40: straight down", dict(place=SINGAPORE, time=(12, 40))),
    ("Cape Town 09:40: facing north", dict(place=CAPE_TOWN, time=(9, 40))),
    ("Cape Town 16:40", dict(place=CAPE_TOWN, time=(16, 40))),
    ("12-hour clock 4:05", dict(time=(16, 5), h12=True)),
    ("a hold: the look's name", dict(title="KELP", set=1)),
    ("afternoon 14:40: the chevron where the count was", dict(time=(14, 40))),
    ("the Sun's time on the clock", dict(sunclock=True)),
    ("a third reading: the line under the row", dict(line="steps")),
    ("all three changed", dict(left="steps", right="body", line="calendar")),
    ("no readings", dict(left="none", right="none", line="none")),
    ("standby, day", dict(standby=True)),
    ("standby, night", dict(standby=True, time=(21, 5))),
    ("standby, no location", dict(standby=True, located=False)),
]
LOOKS = [("Shoal (set 0)", dict(set=0)), ("Kelp (set 1)", dict(set=1)), ("Abyss (set 2)", dict(set=2)), ("Coral (set 3)", dict(set=3)),
         ("high visibility, orange", dict(look=1)), ("high visibility, blue", dict(look=4)), ("high visibility, green", dict(look=5)),
         ("low light", dict(look=2))]


def tiles_sheet(path, tiles, cols=6):
    n = max(st.w for _, st in tiles)
    out = Image.new("RGB", (cols * (n + 10) - 10, math.ceil(len(tiles) / cols) * (n + 42) - 12), (12, 12, 12))
    for i, (name, st) in enumerate(tiles):
        img = face(st)
        if st.standby:
            name += ": %.1f %% lit" % (100 * lit_share(img))
        x, y = i % cols * (n + 10), i // cols * (n + 42)
        out.paste(caption(name, n), (x, y))
        out.paste(round_off(img), (x + (n - st.w) // 2, y + 30 + (n - st.w) // 2))
    out.save(path)
    print(path)


def sheet(path):
    tiles = [(name, State(**kw)) for name, kw in STATES]
    for i, (name, _) in enumerate(gen.TIME_COLOURS):
        tiles.append(("time colour %d %s, on %s" % (i + 1, name, SETS[i % 4][0]), State(ink=i + 1, set=i % 4)))
    for name, kw in LOOKS:
        tiles.append((name + ", day", State(**kw)))
    for name, kw in LOOKS:
        tiles.append((name + ", night", State(time=(21, 5), **kw)))
    for name, kw in LOOKS:
        tiles.append((name + ", standby", State(standby=True, **kw)))
    for w in (466, 416, 390, 360):
        tiles += [("%d px" % w, State(w=w)), ("%d px, night" % w, State(w=w, time=(21, 5))),
                  ("%d px, the afterglow" % w, State(w=w, time=(17, 5))), ("%d px, standby" % w, State(w=w, standby=True))]
    tiles_sheet(path, [t for t in tiles if t[0]])


def day(path):
    """The light through a day in six frames, then the ways to say whether
    the Sun climbs or sinks, morning and afternoon"""
    tiles = [("%02d:%02d" % tm, State(time=tm)) for tm in ((7, 50), (9, 15), (10, 37), (12, 5), (14, 30), (16, 20))]
    for tm in ((9, 15), (14, 30)):
        for chev, name in (("above", "the chevron over the glint (built)"), ("beside", "the chevron beside the glint"),
                           ("disc", "a small Sun over the surface"), ("none", "the sketch: the glint alone")):
            tiles.append(("%02d:%02d %s" % (tm + (name,)), State(time=tm, chev=chev)))
    tiles.append(("21:05 the Moon, small disc alternative", State(time=(21, 5), chev="disc")))
    tiles.append(("midsummer 09:00, the chevron", State(date=(2026, 6, 21), time=(9, 0))))
    tiles.append(("midsummer 13:10", State(date=(2026, 6, 21), time=(13, 10))))
    tiles.append(("midsummer 18:30", State(date=(2026, 6, 21), time=(18, 30))))
    tiles_sheet(path, tiles, cols=6)


def check():
    """Standby's lit share at every size; the limit is 10 %"""
    worst = 0
    for w in gen.WIDTHS:
        shares = []
        for tm in ((10, 37), (8, 8), (20, 8), (0, 0), (21, 5), (10, 15)):
            for look in (0, 1, 2):
                shares.append(lit_share(face(State(w=w, time=tm, look=look, standby=True))))
        print("%d px: standby %.1f %% lit at 10:37, %.1f %% at the worst of %d" % (w, 100 * shares[0], 100 * max(shares), len(shares)))
        worst = max(worst, max(shares))
    print("worst %.1f %% (limit 10 %%)" % (100 * worst))
    return worst < 0.08


def values():
    """What the unit tests hold the watch to"""
    # the Sun's label, counting (the tests' moments on the sample day, and the clock time)
    d0 = sky.unix(2026, 12, 15, 0, 0, -5)
    said = []
    for hm in ((10, 37), (15, 48), (15, 49), (16, 47), (16, 48), (16, 49), (23, 59), (7, 20), (7, 21)):
        t0 = d0 + hm[0] * 3600 + hm[1] * 60
        nx = sky.now(39.1, -77.6, t0, d0)["next"]
        secs = nx[1] - t0
        said.append("%02d:%02d %s" % (hm + ("NOW" if secs < 60 else pr.span(secs),)))
    print("the Sun's count: " + "; ".join(said))
    for alt in (0.0, 10.0, 24.3, 45.0, 70.0, 90.0, -3.0):
        print("altitude %5.1f: bend %.3f degrees, reach %.4f; side-on lean %.4f" % (alt, bend(alt), reach(alt), lean(alt, -90.0)))
    for name, (lat, lon, zone), tm in (("day", HOME, (10, 37)), ("afternoon", HOME, (14, 30)), ("Cape Town day", CAPE_TOWN, (10, 37)),
                                       ("night", HOME, (21, 5)), ("glow", HOME, (17, 5)), ("03:00", HOME, (3, 0))):
        d0 = sky.unix(2026, 12, 15, 0, 0, zone)
        t = d0 + tm[0] * 3600 + tm[1] * 60
        s = sky.now(lat, lon, t, d0)
        lit = light(lat, lon, t, s)
        if lit is None:
            print("%s %d: no light (phase %d, sun x %.4f, entry %.4f)" % (name, t, s["phase"], s["x"], entry(s["x"])))
            continue
        colour, strength, alt, x, rel, moon = lit
        print("%s %d: %s 0x%06X strength %.4f alt %.2f x %+.4f rel %+.2f entry %.4f bend %.3f lean %+.4f reach %.4f; at 454 the steps %s; glint 0x%06X" % (
            name, t, "Moon" if moon else "Sun", colour, strength, alt, x, rel, entry(x), bend(alt), lean(alt, rel), reach(alt),
            steps(alt, rel, x, 454), rgb_int(scale(colour, strength))))
    print("shafts:", gen.fathom_shafts())
    for w in gen.WIDTHS:
        (m, half, top), (g, gh, gu) = pictures(w)
        print("%d: shaft picture %dx%d (axis %d, surface %d), glint %dx%d" % (w, m.width, m.height, half, top, g.width, g.height))


def main(argv):
    if "--sheet" in argv:
        return sheet(argv[argv.index("--sheet") + 1])
    if "--day" in argv:
        return day(argv[argv.index("--day") + 1])
    if "--check" in argv:
        sys.exit(0 if check() else 1)
    if "--values" in argv:
        return values()
    kw = {}
    for a in argv[1:]:
        k, _, v = a.partition("=")
        if k == "w":
            kw["w"] = int(v)
        elif k == "time":
            kw["time"] = tuple(int(n) for n in v.split(":"))
        elif k == "date":
            kw["date"] = tuple(int(n) for n in v.split("-"))
        elif k == "place":
            p = v.split(",")
            kw["place"] = (float(p[0]), float(p[1]), int(p[2]))
        elif k in ("look", "set", "ink"):
            kw[k] = int(v)
        elif k == "chev":
            kw[k] = v
        elif k == "noloc":
            kw["located"] = False
        elif k in ("standby", "h12", "sunclock"):
            kw[k] = True
    img = face(State(**kw))
    if "x2" in argv:
        img = img.resize((img.width * 2, img.height * 2), Image.LANCZOS)
    img.save(argv[0])
    print(argv[0], "%.1f %% lit" % (100 * lit_share(img)))


if __name__ == "__main__":
    main(sys.argv[1:])
