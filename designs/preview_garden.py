#!/usr/bin/env python3
"""Render the Garden face (design #83) with a sample day: the time, the
date and a garden of six plants from one region, which grow with the day's
steps, flower and fruit past the goal, and change by one plant each day.
No readings: the free face has none.

Three layouts, one a setting:
  landscape   the region's scenery on a horizon, four plants on it and two
              big ones in front, cropped by the bezel; the Sun (the Moon at
              night) goes round the bezel through the day, from the
              watch's own sunrise to its sunset (here a December day's,
              7:21 to 16:52, the sample builds'; six and six by the clock
              until the watch has them)
  terrarium   a glass cloche: the plants in a cross-section of soil, their
              roots deeper as the day's steps add up
  wreath      plants rooted round the bezel grow in towards the time: the
              line-up twice, in four beds

    tools/venv/bin/python -I designs/preview_garden.py out.png [w=454] [layout=landscape] [region=cottage]
            [time=10:08] [date="MON 14"] [steps=8420] [goal=10000] [day=0] [ink=0] [look=0]
            [rise=7:21] [set=16:52] [standby] [x2]
    tools/venv/bin/python -I designs/preview_garden.py --sheet out.png [region]   every layout through a day
    tools/venv/bin/python -I designs/preview_garden.py --sizes out.png            every layout at 454, 416, 390 and 360
    tools/venv/bin/python -I designs/preview_garden.py --looks out.png            every look and time colour
    tools/venv/bin/python -I designs/preview_garden.py --check                    standby's lit share, every layout, size and line-up

ink is the time's colour (preview_faces.DATA: Bone, Silver, Sand, Ice,
Blush); look is Lib.Look's number (0 your settings, 1 4 5 high visibility
in orange, blue and green, 2 low light, 3 a new time colour each day);
day is the day's number, which turns the line-up over by one plant.

The plants are pictures, as they will be on the watch
(gen_garden_plants.sprite: nine stages a plant, baked at BAKED's two sizes
and scaled down to the others, turned for the wreath), set down on whole
pixels; standby draws their outlines as grown, without the flowers
(gen_garden_plants.outline and resting), and a hollow time
(Lib.Aod.drawHollowText). Everything else is drawn four times
over size and scaled down.

Garden Pro (preview_gardenpro.py, private) is this with readings, four
more regions and a region that changes each day: it calls render() with
its own.
"""
import math
import random
import sys
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))                                   # run with -I
import gen_garden_plants as plants                              # noqa: E402
import preview_faces as pf                                      # noqa: E402
from preview_faces import SS, Face, digit_font, font, glyph_mask, paint, place, rgb, scale, spaced  # noqa: E402

SIZES = (454, 416, 390, 360)
LAYOUTS = ("landscape", "terrarium", "wreath")
BAKED = (0.27, 0.18)        # the plants' pictures: full grown about this share of the width tall
DEFAULTS = dict(w=454, layout="landscape", region="Cottage", time="10:08", date="MON 14", steps=8420, goal=10000,
                day=0, ink=0, look=0, rise="7:21", set="16:52", standby=False, x2=False)     # the Landscape's day: the sample builds' sunrise and sunset

# Lib.Look's colours
BLAZE, ARC, VOLT, CREAM = 0xFF6A13, 0x2EA8FF, 0x5CFF2E, 0xF0D2A8
DATE = 0.78                 # the date: the time's colour at this
OUTLINE = (84, 110, 84)     # standby: the plants' outlines
BED = (90, 70, 52)          # standby: the line of earth a plant stands on
HOLLOW = 0.95               # standby: the hollow time, the time's colour at this (it leads the outlines, with no more pixels)
ROOT = (150, 118, 84)
FIREFLY = (230, 240, 106)   # night: a light where a visitor was by day
STAR = (138, 143, 154)
CLEAR_OF = 0.04             # a star comes no nearer than this to the time, the date or a reading

# Each layout's own fractions of the width
L = dict(
    landscape=dict(
        horizon=0.735,
        far=((0.29, 0.18), (0.43, 0.18), (0.57, 0.18), (0.71, 0.18)), far_y=0.742,     # (x, size) on the horizon
        front=((0.22, 0.27), (0.78, 0.27)), front_y=0.890,       # rooted inside the bezel, so it cuts no flower off
        time_y=0.375, digits=0.165, face="BionicBold", date_y=0.208, date_em=0.058,
        sky=0.44, sun=0.024, stars=14, stars_below=0.56,
    ),
    terrarium=dict(
        soil=0.780, charcoal=0.878, pebbles=0.900,
        # a mound: the tallest in the middle, where the glass is tallest
        spots=((0.14, 0.16), (0.27, 0.21), (0.42, 0.27), (0.58, 0.27), (0.73, 0.21), (0.86, 0.16)),
        time_y=0.290, digits=0.150, face="BionicMedium", date_y=0.135, date_em=0.058,
        roots=0.075, stars=10, stars_below=0.44,
    ),
    wreath=dict(
        ring=0.479,
        at=((15.0, 0.18), (45.0, 0.21), (75.0, 0.18)),    # three plants a quarter: degrees past each gap, and size; the line-up twice round
        beds=None,                                         # the ring of earth: whole (Pro breaks it into four beds)
        standby=(0, 2),                                    # the ones of each quarter that standby keeps: twelve outlines light too much
        time_y=0.490, digits=0.132, face="BionicBold", date_y=0.616, date_em=0.058,
    ),
)

# What makes a region a place in every layout: its scenery on Landscape's
# horizon (a function, below), the Terrarium's soil and the Wreath's ring
PLACES = {}


def clock(s):
    h, m = s.split(":")
    return int(h) + int(m) / 60


def is_night(st):
    """The Landscape's night is the Sun's; the others' is the clock's, 20:00 to 6:00 (Bed.mc's EVENING and MORNING)."""
    if st.get("layout", "landscape") != "landscape":
        return not 6 <= clock(st["time"]) < 20
    return not clock(st["rise"]) <= clock(st["time"]) < clock(st["set"])


def pen(face, px):
    """A pen `px` wide on a 454 px screen, in whole pixels of this one."""
    return max(1, round(px * face.size / 454)) * SS


def moonlit(c):
    """A scenery colour at night: darker, and towards blue."""
    r, g, b = c
    return (int(r * 0.45), int(g * 0.55), int(b * 0.70) + 6)


# ------------------------------------------------------------------ plants

_BAKED = {}


def picture(fn, size, frac, k):
    """A plant's picture as the watch has it, without its visitors: the
    baked size at or above `frac`, scaled down to it. Also the scale."""
    base = min((b for b in BAKED if b >= frac - 1e-6), default=BAKED[0])
    key = (fn.__name__, size, base, k)
    if key not in _BAKED:
        _BAKED[key] = (plants.sprite(fn, round(size * base), k, alone=True), plants.visitors(fn, round(size * base), k))
    im, who = _BAKED[key]
    if abs(base - frac) > 1e-6:
        n = max(2, round(im.width * frac / base))
        im = im.resize((n, n), Image.BILINEAR)
    return im, who, frac / base


def stamp(face, im, x, y):
    """A picture set down on whole pixels, its middle at (x, y) in pixels."""
    big = im.resize((im.width * SS, im.height * SS), Image.NEAREST)
    face.img.paste(big, (round(x - im.width / 2) * SS, round(y - im.height / 2) * SS), big)


def put(face, st, fn, x, y, frac, k, angle=0.0):
    """Set a plant down with its root at (x, y), fractions of the width, on
    whole pixels, turned by `angle` degrees about its root; then its
    visitors, upright wherever the turn has put them, or by night a firefly
    in each one's place. Standby: the outline alone."""
    im, who, scale_by = picture(fn, face.size, frac, k)
    cx, cy = x * face.size, y * face.size
    if st["standby"]:
        if angle:   # a turned outline is baked turned (a line a pixel wide does not survive the watch's turning it)
            im = im.rotate(angle, resample=Image.BICUBIC)
        edge = plants.outline(im)
        stamp(face, Image.merge("RGBA", (*Image.new("RGB", im.size, OUTLINE).split(), edge)), cx, cy)
        return
    stamp(face, im.rotate(angle, resample=Image.BILINEAR) if angle else im, cx, cy)
    ca, sa = math.cos(math.radians(angle)), math.sin(math.radians(angle))
    for name, dx, dy, r, a, kw in who:
        dx, dy, r = dx * scale_by, dy * scale_by, r * scale_by
        vx, vy = cx + dx * ca + dy * sa, cy - dx * sa + dy * ca
        if is_night(st):
            f = max(1.0, face.size / 300)
            face.d.ellipse(((vx - f) * SS, (vy - f) * SS, (vx + f) * SS, (vy + f) * SS), fill=FIREFLY)
        else:
            stamp(face, plants.visitor_sprite(name, r, a, kw), vx, vy)


def stars(face, st, g, quiet):
    """A few stars at night, drawn last: on black only, above the layout's
    line for them, and clear of the time, the date and every reading
    (`quiet`: their boxes, fractions of the width), so none reads as a
    full stop."""
    if not is_night(st) or st["standby"] or not g.get("stars"):
        return
    rnd = random.Random(21)
    n = tries = 0
    px = face.img.load()
    while n < g["stars"] and tries < 4000:
        tries += 1
        a, r = rnd.uniform(0, 2 * math.pi), 0.47 * math.sqrt(rnd.uniform(0, 1))
        x, y = 0.5 + r * math.cos(a), 0.5 + r * math.sin(a)
        if y > g["stars_below"] or any(b[0] - CLEAR_OF < x < b[2] + CLEAR_OF and b[1] - CLEAR_OF < y < b[3] + CLEAR_OF for b in quiet):
            continue
        sx, sy = round(x * face.size) * SS, round(y * face.size) * SS
        if any(px[sx + dx * SS, sy + dy * SS] != (0, 0, 0) for dx in (-2, 0, 2) for dy in (-2, 0, 2)):
            continue
        face.d.rectangle((sx, sy, sx + SS - 1, sy + SS - 1), fill=STAR)
        n += 1


# ------------------------------------------------------------------ the time

def ink_of(st):
    """The time's colour in the look that is on."""
    look = st["look"]
    if look in (1, 4, 5):
        return 0xFFFFFF
    if look == 2:
        return CREAM
    if look == 3:
        return pf.DATA[st["day"] % len(pf.DATA)][1]
    return pf.DATA[st["ink"]][1]


def date_color(st):
    look = st["look"]
    if look in (1, 4, 5):
        return {1: BLAZE, 4: ARC, 5: VOLT}[look]
    return scale(ink_of(st), DATE)


def time_font(face, g):
    return digit_font(face, g["face"], face.px(g["digits"]))


def time_box(face, st, g):
    """The time's ink, in fractions of the width."""
    _, _, box = place(face, time_font(face, g), st["time"], face.px(0.5), face.px(g["time_y"]), align="m")
    return tuple(v / face.px(1) for v in box)


def time_and_date(face, st, g):
    """Draws them; returns their boxes in supersampled pixels, the time's first."""
    ink = ink_of(st)
    f = time_font(face, g)
    x, base, box = place(face, f, st["time"], face.px(0.5), face.px(g["time_y"]), align="m")
    if st["standby"]:
        m = glyph_mask(face, f, st["time"], x, base)
        fat = m.filter(ImageFilter.MaxFilter(2 * SS + 1))        # Lib.Aod.drawHollowText: a pixel round the glyphs
        paint(face, ImageChops.subtract(fat, m).point(lambda p: 255 if p > 96 else 0), scale(ink, HOLLOW))
        return [box]
    face.text(x, base, f, st["time"], ink, "ls")
    df = font("RobotoCondensedBold", g["date_em"] * (1.15 if st["look"] in (1, 4, 5) else 1.0), face.size)
    w = spaced(face, face.px(0.5), face.px(g["date_y"]), df, st["date"], date_color(st), face.px(0.004))
    half = face.px(g["date_em"] * 0.4)
    return [box, (face.px(0.5) - w / 2, face.px(g["date_y"]) - half, face.px(0.5) + w / 2, face.px(g["date_y"]) + half)]


# ------------------------------------------------------------------ landscape

def cottage(face, hz, tone):
    d, P = face.d, face.px
    dark = (30, 42, 26)
    far = tuple(int(c * 0.6) for c in dark)
    d.chord((P(-0.2), hz - P(0.08), P(0.7), hz + P(0.2)), 180, 360, fill=tone(far))
    d.chord((P(0.3), hz - P(0.06), P(1.2), hz + P(0.2)), 180, 360, fill=tone(dark))
    wood = tone((70, 66, 58))
    for k in range(24):
        x = P(0.1 + k * 0.035)
        d.rectangle((x, hz - P(0.035), x + P(0.012), hz), fill=wood)
        d.polygon([(x, hz - P(0.035)), (x + P(0.012), hz - P(0.035)), (x + P(0.006), hz - P(0.045))], fill=wood)
    d.line([(P(0.1), hz - P(0.022)), (P(0.94), hz - P(0.022))], fill=wood, width=pen(face, 1.5))
    return (26, 32, 20)


def desert(face, hz, tone):
    d, P = face.d, face.px
    dark = tone((62, 34, 26))
    d.polygon([(P(0.04), hz), (P(0.1), hz - P(0.07)), (P(0.3), hz - P(0.07)), (P(0.34), hz)], fill=dark)
    d.polygon([(P(0.6), hz), (P(0.66), hz - P(0.11)), (P(0.74), hz - P(0.11)), (P(0.76), hz - P(0.05)),
               (P(0.86), hz - P(0.05)), (P(0.92), hz)], fill=dark)
    return (40, 28, 20)


# scenery draws itself on the horizon and gives the ground's colour; soil is
# the Terrarium's earth, ring the Wreath's
PLACES.update(
    Cottage=dict(scenery=cottage, soil=(46, 32, 24), ring=(70, 50, 36)),
    Desert=dict(scenery=desert, soil=(58, 44, 26), ring=(138, 106, 68)),
)


def sky(face, st, g):
    """The Sun on its arc round the bezel: it comes up out of the horizon at
    the left at sunrise, is at the top at noon and goes into the horizon at
    the right at sunset; the Moon takes the night the same way."""
    d, P = face.d, face.px
    t, rise, sets = clock(st["time"]), clock(st["rise"]), clock(st["set"])
    night = is_night(st)
    part = ((t - sets) % 24) / (24 - (sets - rise)) if night else (t - rise) / (sets - rise)
    R, r = g["sky"], P(g["sun"])
    under = math.asin(min(1.0, (g["horizon"] - 0.5) / R))        # the arc's ends, this far below the middle: on the horizon
    a = (math.pi + under) - part * (math.pi + 2 * under)
    x, y = P(0.5 + R * math.cos(a)), P(0.5 - R * math.sin(a))
    if st["standby"]:
        d.ellipse((x - r, y - r, x + r, y + r), outline=(150, 140, 120), width=pen(face, 1))
        return
    d.arc((P(0.5 - R), P(0.5 - R), P(0.5 + R), P(0.5 + R)), 180 - math.degrees(under), 360 + math.degrees(under),
          fill=(40, 38, 36), width=pen(face, 1))
    if night:
        d.ellipse((x - r, y - r, x + r, y + r), fill=(226, 222, 200))
        d.ellipse((x - r * 0.4, y - r * 1.1, x + r * 1.4, y + r * 0.7), fill=(0, 0, 0))
    else:
        d.ellipse((x - r * 1.7, y - r * 1.7, x + r * 1.7, y + r * 1.7), fill=(60, 40, 14))
        d.ellipse((x - r, y - r, x + r, y + r), fill=(250, 196, 80))


def landscape(face, st, line, k, places, g):
    d, P = face.d, face.px
    hz = P(g["horizon"])
    tone = moonlit if is_night(st) else (lambda c: c)
    if st["standby"]:      # the horizon between the front plants, and a line of earth under each of those
        d.line((P(0.30), hz, P(0.70), hz), fill=BED, width=pen(face, 1))
        for x, _ in g["front"]:
            d.line((P(x - 0.04), P(g["front_y"]), P(x + 0.04), P(g["front_y"])), fill=BED, width=pen(face, 1))
    else:
        sky(face, st, g)
        ground = tone(places[st["region"]]["scenery"](face, hz, tone))
        g["ground"] = ground
        d.rectangle((0, hz, face.img.size[0], face.img.size[1]), fill=ground)
        rnd = random.Random(7)
        for _ in range(60):
            x, y = rnd.uniform(0, P(1)), rnd.uniform(hz + P(0.01), P(1))
            d.ellipse((x - P(0.002), y - P(0.002), x + P(0.002), y + P(0.002)), fill=tuple(c + 20 for c in ground))
    if st["standby"]:
        sky(face, st, g)
    for (x, s), fn in zip(g["far"], line[:4]):
        put(face, st, fn, x, g["far_y"], s, k)
    for (x, s), fn in zip(g["front"], line[4:]):
        put(face, st, fn, x, g["front_y"], s, k)


# ------------------------------------------------------------------ terrarium

def terrarium_ground(face, earth, k, g):
    """The cross-section under the plants: the region's earth, charcoal,
    pebbles, and the roots, deeper as the day's steps add up (k). Baked
    for the watch as one picture a region and depth (gen_garden.py)."""
    d, P = face.d, face.px
    soil = P(g["soil"])
    full = face.img.size[0]
    rnd = random.Random(1)
    d.rectangle((0, soil, full, P(g["charcoal"])), fill=earth)
    d.rectangle((0, P(g["charcoal"]), full, P(g["pebbles"])), fill=(24, 22, 22))
    for _ in range(140):
        x, y = rnd.uniform(0, full), rnd.uniform(P(g["pebbles"] + 0.005), full)
        r = rnd.uniform(P(0.008), P(0.018))
        d.ellipse((x - r, y - r * 0.75, x + r, y + r * 0.75), fill=rnd.choice([(70, 66, 60), (84, 78, 70), (58, 56, 52)]))
    for _ in range(80):
        x, y = rnd.uniform(0, full), rnd.uniform(soil + P(0.01), P(g["charcoal"] - 0.01))
        d.ellipse((x - P(0.002), y - P(0.002), x + P(0.002), y + P(0.002)), fill=tuple(min(255, c + 32) for c in earth))
    deep = 0.3 + 0.7 * min(1.0, k / (plants.GROWTH - 1))
    for x, _ in g["spots"]:
        rr = random.Random(int(x * 100))
        for j in range(5):
            pts = [(P(x), soil)]
            for i in range(1, 6):
                t = i / 5
                pts.append((P(x) + rr.uniform(-1, 1) * P(0.03) * t + (j - 2) * P(0.012) * t,
                            soil + t * P(g["roots"]) * deep * rr.uniform(0.6, 1)))
            d.line(pts, fill=ROOT, width=pen(face, 1))


GLASS = ((0.02, 0, 360, (56, 76, 78), 1), (0.06, 200, 245, (120, 150, 150), 2), (0.08, 206, 228, (80, 104, 104), 1))   # inset, from, to, colour, pen


def terrarium(face, st, line, k, places, g):
    d, P = face.d, face.px
    soil = P(g["soil"])
    if st["standby"]:
        d.line((P(0.1), soil, P(0.9), soil), fill=BED, width=pen(face, 1))
        d.arc((P(0.02), P(0.02), P(0.98), P(0.98)), 200, 245, fill=(56, 76, 78), width=pen(face, 1))
    else:
        terrarium_ground(face, places[st["region"]]["soil"], k, g)
        # the glass: a hairline inside the bezel, a highlight top left
        for inset, a0, a1, colour, wide in GLASS:
            d.arc((P(inset), P(inset), P(1 - inset), P(1 - inset)), a0, a1, fill=colour, width=pen(face, wide))
    for (x, s), fn in zip(g["spots"], line):
        put(face, st, fn, x, g["soil"] + 0.004, s, k)


# ------------------------------------------------------------------ wreath

def wreath(face, st, line, k, places, g):
    d, P = face.d, face.px
    R = g["ring"]
    box = (P(0.5 - R), P(0.5 - R), P(0.5 + R), P(0.5 + R))
    if not st["standby"]:      # the earth the plants root in: a ring, or four beds
        earth = places[st["region"]]["ring"]
        if g["beds"] is None:
            d.ellipse(box, outline=earth, width=pen(face, 4))
        else:
            for a0 in (-90, 0, 90, 180):
                d.arc(box, a0 + g["beds"][0], a0 + g["beds"][1], fill=earth, width=pen(face, 5))
    n = len(g["at"])
    order = sorted(range(n), key=lambda j: g["at"][j][1])      # the small ones first, the big one in front
    for q, a0 in enumerate((-90, 0, 90, 180)):
        for j in order:
            past, size = g["at"][j]
            if st["standby"] and j not in g["standby"]:
                continue
            th = a0 + past
            t = math.radians(th)
            if st["standby"]:      # a short line of earth under each: an outline on nothing reads as debris
                span = math.degrees(0.04 / R)
                d.arc(box, th - span, th + span, fill=BED, width=pen(face, 1))
            put(face, st, line[(q * n + j) % len(line)], 0.5 + R * math.cos(t), 0.5 + R * math.sin(t), size, k, angle=90 - th)


DRAW = dict(landscape=landscape, terrarium=terrarium, wreath=wreath)


# ------------------------------------------------------------------ the face

def render(st=None, regions=None, places=None, readings=None, room=None):
    """The face as a preview_faces.Face. Garden Pro passes its regions, its
    places, the fractions it changes to make room (`room`, by layout) and
    `readings(face, st, g, quiet)`, drawn over the garden when the watch is
    awake, which adds each reading's box to `quiet` (the time's and the
    date's are there)."""
    st = dict(DEFAULTS, **(st or {}))
    st["region"] = st["region"].capitalize()
    face = Face(st["w"])
    line = plants.lineup(st["region"], st["day"], regions or plants.REGIONS)
    k = plants.stage(st["steps"], st["goal"])
    if st["standby"]:
        k = plants.resting(k)
    g = dict(L[st["layout"]], **((room or {}).get(st["layout"], {})))
    DRAW[st["layout"]](face, st, line, k, places or PLACES, g)
    quiet = [tuple(v / face.px(1) for v in b) for b in time_and_date(face, st, g)]
    if readings and not st["standby"]:
        readings(face, st, g, quiet)
    stars(face, st, g, quiet)
    return face


def finish(face, path=None, x2=False):
    """The round screen at one pixel a pixel (and twice over), and the share of it lit."""
    n = face.size
    small = face.img.resize((n, n), Image.LANCZOS)
    mask = Image.new("L", (n, n), 0)
    ImageDraw.Draw(mask).ellipse((0, 0, n - 1, n - 1), fill=255)
    out = Image.new("RGB", (n, n), (0, 0, 0))
    out.paste(small, (0, 0), mask)
    lit = sum(1 for p in out.convert("L").point(lambda v: 255 if v > 8 else 0).get_flattened_data() if p)
    share = lit / sum(1 for m in mask.get_flattened_data() if m)
    if path:
        (out.resize((2 * n, 2 * n), Image.LANCZOS) if x2 else out).save(path)
    return out, share


def options(argv, defaults=DEFAULTS):
    st = {}
    for a in argv:
        if "=" not in a:
            st[a] = True
            continue
        k, v = a.split("=", 1)
        st[k] = type(defaults[k])(v) if k in defaults and not isinstance(defaults[k], bool) else v
    return st


def sheet(cells, path, cols, title=None, cell=None):
    """(image, label) pairs in rows on a dark page."""
    w = cell or max(im.width for im, _ in cells)
    pad, lab, top = 24, 46, 70 if title else 24
    rows = (len(cells) + cols - 1) // cols
    page = Image.new("RGB", (cols * (w + pad) + pad, top + rows * (w + lab + pad)), (18, 18, 18))
    d = ImageDraw.Draw(page)
    f = lambda px: ImageFont.truetype(str(pf.FONTS / "Roboto-Regular.ttf"), px)   # noqa: E731
    if title:
        d.text((pad, 22), title, font=f(30), fill=(230, 226, 214))
    for i, (im, label) in enumerate(cells):
        x, y = pad + (i % cols) * (w + pad), top + (i // cols) * (w + lab + pad)
        page.paste(im, (x + (w - im.width) // 2, y + (w - im.height) // 2))
        d.text((x + w / 2, y + w + lab / 2), label, font=f(20), fill=(190, 186, 176), anchor="mm")
    page.save(path)


# A day, as the sheets show it: (label, time, steps, standby)
DAY = (("7:40, 900 steps", "7:40", 900, False), ("10:08, 4,300", "10:08", 4300, False), ("13:15, 8,420", "13:15", 8420, False),
       ("15:30, the goal", "15:30", 10050, False), ("16:20, 12,400", "16:20", 12400, False), ("21:05, 15,600", "21:05", 15600, False),
       ("standby, 8,420", "13:15", 8420, True), ("standby, 15,600", "21:05", 15600, True))


def day_sheet(path, region, w=454, **kw):
    cells = []
    for layout in LAYOUTS:
        for label, t, steps, standby in DAY:
            im, share = finish(render(dict(w=w, layout=layout, region=region, time=t, steps=steps, standby=standby), **kw))
            cells.append((im, f"{layout} · {label}" + (f" · {share * 100:.1f} % lit" if standby else "")))
    sheet(cells, path, len(DAY), f"Garden · {region} · a day in each layout ({w} px)")


def sizes_sheet(path, region="Cottage", **kw):
    cells = []
    for layout in LAYOUTS:
        for w in SIZES:
            im, _ = finish(render(dict(w=w, layout=layout, region=region, time="16:20", steps=12400), **kw))
            cells.append((im, f"{layout} · {w} px"))
    sheet(cells, path, len(SIZES), f"Garden · {region} · every size, one pixel a pixel", cell=SIZES[0])


def looks_sheet(path, region="Cottage", **kw):
    cells = []
    names = {0: "your settings", 1: "high visibility, orange", 4: "blue", 5: "green", 2: "low light", 3: "a new colour each day"}
    for layout in LAYOUTS:
        for look in (0, 1, 4, 5, 2, 3):
            im, _ = finish(render(dict(layout=layout, region=region, look=look, day=3, steps=10050, time="15:30"), **kw))
            cells.append((im, f"{layout} · {names[look]}"))
    for i, (name, _) in enumerate(pf.DATA):
        im, _ = finish(render(dict(layout="landscape", region=region, ink=i, steps=10050, time="15:30"), **kw))
        cells.append((im, f"time colour: {name}"))
    sheet(cells, path, 6, f"Garden · {region} · the looks and the time's colours")


HEAVIEST = ("05:55", "08:55")   # the times whose hollow numerals light the most pixels, of all 1,440 minutes (the skeptic, round 4)


def check(regions=None, limit=0.08, **kw):
    """Standby's lit share for every layout, size, region and line-up, at
    the most the plants show there (full grown) and the times whose outline
    lights the most (HEAVIEST: 0.7 of a point more than 13:15, which this
    measured at until round 4): all under `limit` (10 % is the rule; the
    margin is ours)."""
    regions = regions or plants.REGIONS
    worst, bad = {}, 0
    for layout in LAYOUTS:
        for w in SIZES:
            top = (0, None)
            for region in regions:
                for day in range(len(regions[region])):
                    for steps in (15000,):
                        for time in HEAVIEST:
                            _, share = finish(render(dict(w=w, layout=layout, region=region, day=day, steps=steps, time=time,
                                                          standby=True), regions=regions, **kw))
                            top = max(top, (share, f"{region}, day {day}, {steps} steps, {time}"))
            worst[(layout, w)] = top
            bad += top[0] > limit
            print(f"{layout:10s} {w} px: at most {top[0] * 100:.1f} % lit ({top[1]})" + ("   OVER" if top[0] > limit else ""))
    return bad


if __name__ == "__main__":
    args = sys.argv[1:]
    if args and args[0] == "--check":
        sys.exit(1 if check() else 0)
    if args and args[0] == "--sheet":
        day_sheet(args[1], args[2].capitalize() if len(args) > 2 else "Cottage")
    elif args and args[0] == "--sizes":
        sizes_sheet(args[1])
    elif args and args[0] == "--looks":
        looks_sheet(args[1])
    else:
        st = options(args[1:])
        _, share = finish(render(st), args[0], st.get("x2", False))
        print(f"{args[0]}: {share * 100:.1f} % of the screen lit")
