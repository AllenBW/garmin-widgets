#!/usr/bin/env python3
"""Render the Map face (design #64) with sample readings: what MapView
draws, from the same land picture (designs/gen_terrain.py map), relit by the
same palette arithmetic (Light.mc), the same numerals and the same sky (the
Python of Lib.SunPath and Lib.MoonPath), in the order the watch draws them:
the land's bitmap (a palette of 241 colours, one a class of pixel), the
time, the Sun's label printed in its contour, the Sun and its chevron (or
the Moon) in their band at the rim.

    tools/venv/bin/python -I designs/preview_map.py out.png [w=454] [time=10:37] [date=2026-12-15]
            [place=39.1,-77.6,-5] [look=0] [set=0] [ink=0] [noloc] [standby] [sunclock] [h12] [x2]
            [bearing=DEG] [strength=S] [moon] [breaks=FILE] [title=NAME]
    tools/venv/bin/python -I designs/preview_map.py --sheet out.png    every state, look, light and size
    tools/venv/bin/python -I designs/preview_map.py --check            standby's lit share at every size
    tools/venv/bin/python -I designs/preview_map.py --values           the numbers the unit tests hold the watch to

look is Lib.Look's number (0 your set, 1 4 5 high visibility in orange, blue
and green, 2 low light, 3 a new set each day); set is the colour set.
bearing (with strength, 1 by default) lights the land from there by day,
whatever the Sun is doing: the light turned round the land. breaks draws
the land with more breaks (gen_terrain.py map --breaks), made here.

The numerals are the bitmap font's cells at the two bits a pixel a font
keeps; the label is sized by the em as Lib.Ink.font sizes it, its
capitals centred on the contour at its angle.
"""
import calendar
import json
import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFont

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
sys.path.insert(0, str(HERE))                                   # run with -I
sys.path.insert(0, str(HERE / "terrain"))
import gen_terrain as gen                                       # noqa: E402
import sky                                                      # noqa: E402

FONTS = Path.home() / "Library/Application Support/Garmin/ConnectIQ/Fonts"
SS = 4

# Scene's constants, the same names
TIME_Y = gen.MAP_TIME_Y        # the numerals' ink centre, the middle of the clearing
RIM, BAND = gen.MAP_RIM, gen.MAP_BAND   # the Sun's band: on the bezel at the horizon, BAND in at the year's highest noon
SUN_R, SUN_EDGE = gen.MAP_SUN_R, gen.MAP_SUN_EDGE
MOON_R, MOON_EDGE = 0.019, 0.008
CHEVRON, CHEVRON_TURN = 0.014, 7.5    # half its width; degrees of bearing behind the Sun
CHEVRON_ENDS, CHEVRON_TIP = 0.009, 0.011
LABEL_EM = gen.MAP_LABEL_EM
SHIFT = 0.005                  # standby's minute shift, a step
AMBER, CHEVRON_INK, MOON, MOON_RIM, RING = 0xFFB03C, 0xFFC46E, 0xD6DCE8, 0x4A505C, 0xBE8430
STANDBY_INK, STANDBY_LINE = 0.82, 0.60   # standby: the set's time, and its ink for the one contour
# Light's constants: Tanaka's rule, the spike's numbers
AMBIENT, GAIN, SHADE, KICK, KICK_AT, FLOOR = 0.40, 0.60, -0.55, 0.12, 0.6, 0.10
FINE_DIM = 0.42
LIGHT = 0.85                   # the light's colour, of the Sun's own
MOONLIGHT = 0x96ACD6
CAST = 0.5                     # under the Moon the ink is this much its colour, and all of it at full
# the looks (Lib.Look)
BLAZE, VOLT, ARC_BLUE, WHITE, CREAM, LOW_GLOW = 0xFF6A13, 0x5CFF2E, 0x2EA8FF, 0xFFFFFF, 0xF0D2A8, 0xFF9A3C
# the capitals' ink in Roboto Condensed Bold, thousandths of an em above the baseline
CAP_TOP = 711

SETS = gen.APPS["map"]["sets"]
HOME = (39.1, -77.6, -5)


def rgb(c):
    return (c >> 16) & 255, (c >> 8) & 255, c & 255


def scale(c, f):
    r, g, b = (min(255, int(v * f)) for v in rgb(c))
    return (r << 16) | (g << 8) | b


def pen(w, frac):
    return max(1, int(frac * w + 0.5))


# ---------------------------------------------------------------- the arithmetic the watch shares

def sun_colour(alt):
    """Amber by day, to orange under 12 degrees and red-orange on the horizon"""
    if alt > sky.LOW:
        return AMBER
    return (255 << 16) | (int(96 + 80 * max(alt, 0.0) / sky.LOW) << 8) | 40


def light(lat, lon, t, s):
    """Light.of: what lights the land (bearing, strength, colour, cast), or
    None: the Sun above -6 degrees, then the Moon by how much of it is lit"""
    if s["alt"] > sky.TWILIGHT:
        k = min(1.0, max(0.0, (s["alt"] - sky.TWILIGHT) / (sky.LOW - sky.TWILIGHT)))
        return s["az"], 0.25 + 0.75 * k, scale(sun_colour(s["alt"]), LIGHT), 0.0
    alt, az = sky.moon_alt_az(lat, lon, t)
    if alt > 0:
        return az, 0.15 + 0.45 * sky.moon_lit(t), scale(MOONLIGHT, LIGHT), CAST + (1 - CAST) * sky.moon_lit(t)
    return None


def palette(lit, ink, standby=False):
    """Light.palette: each class's colour, 0xRRGGBB. lit is (bearing,
    strength, colour) or None for the land unlit"""
    out = [0] * gen.MAP_COLOURS
    if standby:
        line = scale(ink, STANDBY_LINE)
        for k in range(gen.MAP_ASPECTS):
            out[gen.MAP_STANDBY + k] = line
        return out
    bearing, s, col, cast = lit if lit is not None else (0.0, 0.0, 0, 0.0)
    if cast > 0:
        ink = mix(ink, MOONLIGHT, cast)
    ir, ig, ib = rgb(ink)
    lr, lg, lb = rgb(col)
    for k in range(gen.MAP_ASPECTS):
        fac = math.cos(math.radians(k * 22.5 - bearing))
        d = s * (GAIN * min(1.0, max(SHADE, fac)) + (KICK if fac > KICK_AT else 0.0))
        base = max(AMBIENT + min(d, 0.0), FLOOR)
        up = max(d, 0.0)
        r, g, b = min(255.0, ir * base + lr * up), min(255.0, ig * base + lg * up), min(255.0, ib * base + lb * up)
        half = gen.MAP_CORE + gen.MAP_BOLD * s * min(1.0, max(0.0, fac))
        j = 1 + k * gen.MAP_PER
        vs = [FINE_DIM * lv / gen.MAP_LEVELS for lv in range(1, gen.MAP_LEVELS + 1)]
        vs += [1.0] + [min(1.0, max(0.0, half - (0.3 + 0.2 * q) + 0.5)) for q in range(1, gen.MAP_BANDS)]
        for i, v in enumerate(vs):
            out[j + i] = (int(r * v) << 16) | (int(g * v) << 8) | int(b * v)
        out[gen.MAP_STANDBY + k] = out[j + gen.MAP_LEVELS]
    return out


def mix(a, b, f):
    """Light.mix: from a to b by f"""
    return (int(rgb(a)[0] * (1 - f) + rgb(b)[0] * f) << 16) | (int(rgb(a)[1] * (1 - f) + rgb(b)[1] * f) << 8) | int(rgb(a)[2] * (1 - f) + rgb(b)[2] * f)


def band_r(alt, lat):
    """Scene.bandR: how far out the Sun stands, a fraction of the width from the middle"""
    return RIM - min(1.0, max(0.0, alt / sky.top(lat))) * BAND


def on_map(r, az):
    """Scene.onMap: north up, a bearing at r from the middle"""
    return 0.5 + r * math.sin(math.radians(az)), 0.5 - r * math.cos(math.radians(az))


def chevron_az(az, later):
    """Scene.chevronAz: CHEVRON_TURN degrees of bearing behind the Sun on its way round"""
    turn = (later - az + 540.0) % 360.0 - 180.0
    return az - math.copysign(CHEVRON_TURN, turn)


def moon_points(r, phase, tilt, n=12):
    """Scene.moon: the lit part as a polygon round (0, 0): the limb, then the
    terminator back, turned so the limb points `tilt` degrees clockwise of up"""
    c = math.cos(2 * math.pi * phase)
    pts = [(r * math.cos(a), r * math.sin(a)) for a in (-math.pi / 2 + math.pi * i / n for i in range(n + 1))]
    for i in range(n + 1):
        dy = r - 2.0 * r * i / n
        pts.append((c * math.sqrt(max(r * r - dy * dy, 0)), dy))
    t = math.radians(tilt - 90)
    return [(u * math.cos(t) - v * math.sin(t), u * math.sin(t) + v * math.cos(t)) for u, v in pts]


def colours(look, chosen, day, ink=0):
    """Sets.colours: [ink, time, label] for a look"""
    if look in (1, 4, 5):
        return [{1: BLAZE, 4: ARC_BLUE, 5: VOLT}[look], WHITE, WHITE]
    if look == 2:
        return [scale(LOW_GLOW, 0.80), CREAM, scale(CREAM, 0.85)]
    s = SETS[day % len(SETS)] if look == 3 else SETS[chosen]
    out = list(s[1:])
    if 1 <= ink <= len(gen.TIME_COLOURS):      # the time's own colour (Sets.withTime), over your set and the daily one
        out[1] = gen.TIME_COLOURS[ink - 1][1]
    return out


def clock(t, zone, h12=False):
    t += zone * 3600
    h, m = t % 86400 // 3600, t % 3600 // 60
    return "%d:%02d" % (h % 12 or 12, m) if h12 else "%02d:%02d" % (h, m)


# ---------------------------------------------------------------- the land

_LAND = {}


def land(w, breaks=None):
    """The picture's classes at w px: read back from the committed picture,
    or made here with more breaks"""
    key = (w, breaks)
    if key not in _LAND:
        if breaks:
            lx, ly, la, box = gen.map_place(gen.MAP_LABEL, [])
            boxes = [box]
            for want in json.loads(Path(breaks).read_text()):
                boxes.append(gen.map_place(want, boxes)[3])
            _LAND[key] = gen.map_classes(w, boxes)[0]
        else:
            a = np.asarray(Image.open(ROOT / "apps/map" / ("resources-round-%dx%d" % (w, w)) / "drawables/land.png").convert("RGB")).astype(int)
            table = np.zeros(1 << 24, dtype=np.int32)
            for i in range(gen.MAP_COLOURS):
                r, g, b = gen.map_canon(i)
                table[(r << 16) | (g << 8) | b] = i
            _LAND[key] = table[(a[..., 0] << 16) | (a[..., 1] << 8) | a[..., 2]]
    return _LAND[key]


def label_xy():
    """Land.LABEL_X, LABEL_Y, LABEL_ANGLE, as generated"""
    text = (ROOT / "apps/map/source/Land.mc").read_text()
    get = lambda name: float(text.split("const %s = " % name)[1].split(";")[0])
    return get("LABEL_X"), get("LABEL_Y"), get("LABEL_ANGLE")


# ---------------------------------------------------------------- drawing

def time_mask(w, text, cx, cy):
    """The time as the watch sets it: the font's cells side by side, centred
    on (cx, cy) px, each pixel at one of the four levels a font keeps"""
    height, glyphs = gen.cells("map", w)
    total = sum(glyphs[ch].width for ch in text)
    m = Image.new("L", (w, w), 0)
    x = int(cx - total / 2)
    for ch in text:
        m.paste(glyphs[ch], (x, int(cy - height / 2)))
        x += glyphs[ch].width
    return m.point(lambda v: int(round(v / 85.0)) * 85)


def hollow(mask):
    """Lib.Aod.drawHollowText: the mask at four offsets of a pixel, the mask
    itself taken out"""
    out = Image.new("L", mask.size, 0)
    for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
        out = ImageChops.lighter(out, ImageChops.offset(mask, dx, dy))
    return ImageChops.multiply(out, ImageChops.invert(mask))


def words_mask(w, text, x, y, angle):
    """drawAngledText as the view calls it: the capitals' middle on (x, y)
    (fractions), the baseline `angle` degrees anticlockwise from 3 o'clock"""
    em = LABEL_EM * w * SS
    f = ImageFont.truetype(str(FONTS / "RobotoCondensed-Bold.ttf"), int(round(em)))
    tile = Image.new("L", (int(em * 8), int(em * 3)), 0)
    ImageDraw.Draw(tile).text((tile.width / 2, tile.height / 2 + CAP_TOP * em / 2000.0), text, font=f, fill=255, anchor="ms")
    tile = tile.rotate(angle, resample=Image.BICUBIC, expand=True)
    m = Image.new("L", (w * SS, w * SS), 0)
    m.paste(tile, (int(x * w * SS - tile.width / 2), int(y * w * SS - tile.height / 2)))
    return m.resize((w, w), Image.LANCZOS)


class State:
    def __init__(self, **kw):
        self.w, self.time, self.date, self.place = 454, (10, 37), (2026, 12, 15), HOME
        self.look, self.set, self.located, self.standby, self.h12 = 0, 0, True, False, False
        self.bearing, self.strength, self.breaks, self.title = None, 1.0, None, None
        self.__dict__.update(kw)


def face(st):
    """The face at st.w px, as MapView.onUpdate draws it"""
    w = st.w
    lat, lon, zone = st.place
    day = sky.unix(*st.date, 0, 0, zone)
    t = day + st.time[0] * 3600 + st.time[1] * 60
    s = sky.now(lat, lon, t, day) if st.located else None
    ink, ink_time, ink_label = colours(st.look, st.set, calendar.timegm(st.date + (0, 0, 0)) // 86400, getattr(st, "ink", 0))
    classes = land(w, st.breaks)
    text = clock(t, zone, st.h12)
    dx = dy = 0
    if st.standby:
        step = pen(w, SHIFT)
        m = st.time[1]
        dx, dy = ((m % 5) - 2) * step, (((2 * m + m // 5 + 1) % 5) - 2) * step        # Lib.Aod.offset
        lut = np.array([rgb(c) for c in palette(None, ink, standby=True)], dtype=np.uint8)
        img = Image.fromarray(lut[np.roll(np.roll(classes, dy, axis=0), dx, axis=1)], "RGB")
        big = img.resize((w * SS, w * SS), Image.NEAREST)
        d = ImageDraw.Draw(big)
        P = lambda frac: frac * w * SS
        if s is not None and s["alt"] > sky.RISE_SET:                 # a hairline ring where the Sun is
            x, y = on_map(band_r(s["alt"], lat), s["az"])
            d.ellipse((P(x - SUN_R) + dx * SS, P(y - SUN_R) + dy * SS, P(x + SUN_R) + dx * SS, P(y + SUN_R) + dy * SS),
                      outline=rgb(RING), width=SS)
        img = big.resize((w, w), Image.LANCZOS)
        mask = time_mask(w, text, w / 2 + dx, TIME_Y * w + dy)
        img.paste(rgb(scale(ink_time, STANDBY_INK)), (0, 0), hollow(mask))
        return img

    lit = None
    if st.bearing is not None:
        lit = (st.bearing, st.strength, scale(AMBER, LIGHT), 0.0)
    elif s is not None:
        lit = light(lat, lon, t, s)
    lut = np.array([rgb(c) for c in palette(lit, ink)], dtype=np.uint8)
    img = Image.fromarray(lut[classes], "RGB")
    mask = time_mask(w, text, w / 2, TIME_Y * w)
    img.paste(rgb(ink_time), (0, 0), mask)
    words = st.title
    if words is None and s is not None and s["next"] is not None:
        words = (("RISES " if s["next"][0] else "SETS ") + clock(s["next"][1], zone, st.h12) if getattr(st, "sunclock", False)
                 else gen.countdown(s["next"][0], s["next"][1] - t))
    if words:
        lx, ly, la = label_xy()
        img.paste(rgb(ink_time if st.title else ink_label), (0, 0), words_mask(w, words, lx, ly, la))
    big = img.resize((w * SS, w * SS), Image.NEAREST)
    d = ImageDraw.Draw(big)
    P = lambda frac: frac * w * SS

    def disc(x, y, r, **kw):
        d.ellipse((P(x - r), P(y - r), P(x + r), P(y + r)), **kw)

    if s is not None and s["alt"] > sky.RISE_SET:                     # the Sun, over everything, with a black edge
        r = band_r(s["alt"], lat)
        x, y = on_map(r, s["az"])
        disc(x, y, SUN_R + SUN_EDGE, fill=(0, 0, 0))
        disc(x, y, SUN_R, fill=rgb(sun_colour(s["alt"])))
        cx, cy = on_map(r, chevron_az(s["az"], sky.alt_az(lat, lon, t + 120)[1]))
        k = -1 if s["climbing"] else 1
        pts = [(P(cx - CHEVRON), P(cy - k * CHEVRON_ENDS)), (P(cx), P(cy + k * CHEVRON_TIP)), (P(cx + CHEVRON), P(cy - k * CHEVRON_ENDS))]
        d.line(pts, fill=(0, 0, 0), width=pen(w, 0.0154) * SS, joint="curve")
        d.line(pts, fill=rgb(CHEVRON_INK), width=pen(w, 0.0066) * SS, joint="curve")
    elif s is not None and s["phase"] == sky.NIGHT:                   # the Moon the same way, in its phase and lean
        alt, az = sky.moon_alt_az(lat, lon, t)
        if alt > 0:
            x, y = on_map(band_r(alt, lat), az)
            disc(x, y, MOON_R + MOON_EDGE, fill=(0, 0, 0))
            phase = sky.moon_phase(t)
            if math.cos(2 * math.pi * phase) < 0.98:
                d.polygon([(P(x + u), P(y + v)) for u, v in moon_points(MOON_R, phase, sky.moon_tilt(lat, lon, t))], fill=rgb(MOON))
            disc(x, y, MOON_R, outline=rgb(MOON_RIM), width=SS)
    return big.resize((w, w), Image.LANCZOS)


def lit_share(img):
    """The share of the round screen lit (over 8 of 255)"""
    w = img.width
    m = Image.new("L", (w, w), 0)
    ImageDraw.Draw(m).ellipse((0, 0, w - 1, w - 1), fill=255)
    on = img.convert("L").point(lambda v: 255 if v > 8 else 0)
    return ImageChops.multiply(on, m).histogram()[255] / m.histogram()[255]


def round_off(img):
    w = img.width
    m = Image.new("L", (w * 2, w * 2), 0)
    ImageDraw.Draw(m).ellipse((0, 0, w * 2 - 1, w * 2 - 1), fill=255)
    out = Image.new("RGB", (w, w), (24, 24, 26))
    out.paste(img, (0, 0), m.resize((w, w), Image.LANCZOS))
    return out


# ---------------------------------------------------------------- the sheets

TROMSO, SINGAPORE, CAPE_TOWN = (69.6, 19.0, 1), (1.3, 103.8, 8), (-33.9, 18.4, 2)
STATES = [
    ("day, 10:37: the sample", {}),
    ("sunrise 07:27", dict(time=(7, 27))),
    ("solar noon 12:05", dict(time=(12, 5))),
    ("low Sun 15:40", dict(time=(15, 40))),
    ("sunset 16:44", dict(time=(16, 44))),
    ("the afterglow 17:05", dict(time=(17, 5))),
    ("night, the Moon up 21:05", dict(time=(21, 5))),
    ("night, the Moon down 03:00", dict(time=(3, 0))),
    ("full Moon, 23 Dec 23:30", dict(time=(23, 30), date=(2026, 12, 23))),
    ("no location yet", dict(located=False)),
    ("polar day: Tromsø 21 June, no label", dict(place=TROMSO, date=(2026, 6, 21), time=(23, 10))),
    ("midsummer 10:37", dict(date=(2026, 6, 21))),
    ("midsummer evening 18:30", dict(date=(2026, 6, 21), time=(18, 30))),
    ("Singapore 12:30 in June: the Sun north", dict(place=SINGAPORE, date=(2026, 6, 21), time=(12, 30))),
    ("Cape Town 09:40", dict(place=CAPE_TOWN, time=(9, 40))),
    ("12-hour clock 4:05", dict(time=(16, 5), h12=True)),
    ("20:08: the widest time", dict(time=(20, 8))),
    ("a hold: the look's name", dict(title="GLACIER", set=1)),
    ("standby, day", dict(standby=True)),
    ("standby, night", dict(standby=True, time=(21, 5))),
]
LOOKS = [("Topo (set 0)", dict(set=0)), ("Glacier (set 1)", dict(set=1)), ("Forest (set 2)", dict(set=2)), ("Granite (set 3)", dict(set=3)),
         ("high visibility, orange", dict(look=1)), ("high visibility, blue", dict(look=4)), ("high visibility, green", dict(look=5)),
         ("low light", dict(look=2))]
BEARINGS = [("N", 0), ("NE", 45), ("E", 90), ("SE", 135), ("S", 180), ("SW", 225), ("W", 270), ("NW", 315)]


def caption(text, width):
    im = Image.new("RGB", (width, 30), (12, 12, 12))
    ImageDraw.Draw(im).text((6, 5), text, font=ImageFont.truetype(str(FONTS / "RobotoCondensed-Regular.ttf"), 17), fill=(214, 214, 208))
    return im


def sheet(path):
    tiles = [(name, State(**kw)) for name, kw in STATES]
    for i, (name, _) in enumerate(gen.TIME_COLOURS):     # the time's colours on the first set
        tiles.append(("time colour %d %s, on %s" % (i + 1, name, SETS[0][0]), State(ink=i + 1)))
    for name, b in BEARINGS:
        tiles.append(("the light from the %s, full strength" % name, State(bearing=b)))
    for name, kw in LOOKS:
        tiles.append((name + ", day", State(**kw)))
    for name, kw in LOOKS:
        tiles.append((name + ", night", State(time=(21, 5), **kw)))
    for name, kw in LOOKS:
        tiles.append((name + ", no location", State(located=False, **kw)))
    for name, kw in LOOKS:
        tiles.append((name + ", standby", State(standby=True, **kw)))
    for w in (466, 416, 390, 360):
        tiles += [("%d px" % w, State(w=w)), ("%d px, night" % w, State(w=w, time=(21, 5))),
                  ("%d px, the afterglow" % w, State(w=w, time=(17, 5))), ("%d px, standby" % w, State(w=w, standby=True))]
    cols, n = 6, 466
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


def check():
    """Standby's lit share at every size: the worst of every minute's digits
    is near enough 08:08 and 20:08; the limit is 10 %"""
    worst = 0
    for w in gen.WIDTHS:
        shares = []
        for tm in ((10, 37), (8, 8), (20, 8), (0, 0), (21, 5)):
            for look in (0, 1, 2):
                shares.append(lit_share(face(State(w=w, time=tm, look=look, standby=True))))
        print("%d px: standby %.1f %% lit at 10:37, %.1f %% at the worst of %d" % (w, 100 * shares[0], 100 * max(shares), len(shares)))
        worst = max(worst, max(shares))
    print("worst %.1f %% (limit 10 %%)" % (100 * worst))
    return worst < 0.08


def values():
    """What the unit tests hold the watch's arithmetic to"""
    # the Sun's label, counting (the tests' moments on the sample day, and the clock time)
    d0 = sky.unix(2026, 12, 15, 0, 0, -5)
    said = []
    for hm in ((10, 37), (15, 48), (15, 49), (16, 47), (16, 48), (16, 49), (23, 59), (7, 20), (7, 21)):
        t0 = d0 + hm[0] * 3600 + hm[1] * 60
        nx = sky.now(39.1, -77.6, t0, d0)["next"]
        said.append("%02d:%02d %s" % (hm + (gen.countdown(nx[0], nx[1] - t0),)))
    print("the label: " + "; ".join(said))
    ink = SETS[0][1]
    for name, lit in (("south, full", (180.0, 1.0, scale(AMBER, LIGHT), 0.0)), ("east, full", (90.0, 1.0, scale(AMBER, LIGHT), 0.0)),
                      ("the 21:05 Moon", None), ("unlit", None)):
        if name == "the 21:05 Moon":
            day = sky.unix(2026, 12, 15, 0, 0, -5)
            t = day + 21 * 3600 + 5 * 60
            lit = light(39.1, -77.6, t, sky.now(39.1, -77.6, t, day))
            print("moon light: bearing %.2f strength %.4f colour 0x%06X cast %.4f; Topo's ink cast 0x%06X" % (lit + (mix(ink, MOONLIGHT, lit[3]),)))
        p = palette(lit, ink)
        picks = [0, 1, 5, 6, 7, 13, 1 + 8 * 14 + 5, 1 + 8 * 14 + 9, 1 + 8 * 14 + 13, 1 + 4 * 14 + 4, 1 + 4 * 14 + 8, 225, 233]
        print("%s, Topo: %s" % (name, "  ".join("[%d] 0x%06X" % (i, p[i]) for i in picks)))
    p = palette(None, ink, standby=True)
    print("standby, Topo: [0] 0x%06X [6] 0x%06X [225] 0x%06X [240] 0x%06X" % (p[0], p[6], p[225], p[240]))
    for name, (lat, lon, zone), date, tm in (("day", HOME, (2026, 12, 15), (10, 37)), ("night", HOME, (2026, 12, 15), (21, 5)),
                                             ("glow", HOME, (2026, 12, 15), (17, 5)), ("June noon", HOME, (2026, 6, 21), (13, 10))):
        day = sky.unix(*date, 0, 0, zone)
        t = day + tm[0] * 3600 + tm[1] * 60
        s = sky.now(lat, lon, t, day)
        r = band_r(s["alt"], lat)
        x, y = on_map(r, s["az"])
        later = sky.alt_az(lat, lon, t + 120)[1]
        cx, cy = on_map(r, chevron_az(s["az"], later))
        print("%s %d day %d: sun alt %.2f az %.2f, r %.4f at %.4f, %.4f; chevron %.4f, %.4f; light %s; next %s" % (
            name, t, day, s["alt"], s["az"], r, x, y, cx, cy, light(lat, lon, t, s), s["next"]))
        alt, az = sky.moon_alt_az(lat, lon, t)
        mx, my = on_map(band_r(alt, lat), az)
        print("   moon alt %.2f az %.2f at %.4f, %.4f; phase %.4f lit %.4f tilt %.1f" % (alt, az, mx, my, sky.moon_phase(t), sky.moon_lit(t), sky.moon_tilt(lat, lon, t)))
    print("label at %.4f, %.4f, %.1f degrees" % label_xy())
    a = land(454)
    print("land 454: classes at the label %d, at the centre %d; standby pixels %d; black %.3f" % (
        a[int(label_xy()[1] * 454), int(label_xy()[0] * 454)], a[int(TIME_Y * 454), 227], int((a >= 225).sum()), (a == 0).mean()))
    for lat in (39.1, 69.6, 0.0):
        print("band at %.1f: top %.2f, r of 0 %.4f, of 20 degrees %.4f, of the top %.4f" % (lat, sky.top(lat), band_r(0, lat), band_r(20, lat), band_r(90, lat)))


def main(argv):
    if "--sheet" in argv:
        return sheet(argv[argv.index("--sheet") + 1])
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
        elif k in ("bearing", "strength"):
            kw[k] = float(v)
        elif k in ("breaks", "title"):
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
