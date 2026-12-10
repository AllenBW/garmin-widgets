#!/usr/bin/env python3
"""Render the Ridge face (design #65) with sample readings, as RidgeView is
to draw it (round 5b, designs/terrain/REVIEW.md: this preview is ahead of
the watch until the port), from the generator's tables and numerals
(designs/gen_terrain.py), the same sky (the Python of Lib.SunPath and
Lib.MoonPath) and the same fractions of the width, in the order the watch
will draw them: on black, a few stars at night, the Sun's arc (broken round
its count), the Sun or the Moon, three flat layers of scenery in the
wearer's set (the far one palest; the hour only tints them: toward a muted
sun while the Sun is low, dimmer through dusk, a little moonlight at
night), the mountain your day's climb drew with a dot where you are now,
the time, the chevron, and the words: your height over the dot, the day's
high point on the mountain, the Sun's count beside its arc, and the
readings (Lib.Readings: a row of two, and a third as the line under it
when it is not the Sun).

    tools/venv/bin/python -I designs/preview_ridge.py out.png [w=454] [time=10:37] [date=2026-12-15]
            [place=39.1,-77.6,-5] [look=0] [set=0] [ink=0] [climb=climb|flat|none|up|down] [noloc] [standby] [sunclock] [h12] [x2]
            [left=heart] [right=temperature] [line=sun] [title=PINE]     the three readings, by name (READINGS), and a hold's title
    tools/venv/bin/python -I designs/preview_ridge.py --sheet out.png    every state, look and size
    tools/venv/bin/python -I designs/preview_ridge.py --check            standby's lit share at every size
    tools/venv/bin/python -I designs/preview_ridge.py --values           the numbers the unit tests hold the watch to

look is Lib.Look's number (0 your set, 1 4 5 high visibility in orange, blue
and green, 2 low light, 3 a new set each day); set is the colour set.

The numerals are the bitmap font's cells, at the two bits a pixel a font
keeps; lines have whole pens; words are sized by the em as Lib.Ink.font
sizes them and centred on their capitals' ink.
"""
import calendar
import math
import sys
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFont

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))                                   # run with -I
sys.path.insert(0, str(HERE / "terrain"))
import gen_terrain as gen                                       # noqa: E402
import gen_ridge_readings as more                               # noqa: E402
import preview_faces as faces                                   # noqa: E402
import sky                                                      # noqa: E402

FONTS = Path.home() / "Library/Application Support/Garmin/ConnectIQ/Fonts"
SS = 4

# RidgeView's and Scene's constants, the same names
HORIZON, SKY_TOP, HALF = 0.600, 0.385, 0.47   # the far ridge's crest is 0 degrees; the year's highest noon, under the time; the half width
TIME_Y = 0.213            # the numerals' ink centre (0.107 to 0.319 of the width)
EDGE = 0.0066             # the black edge round the numerals
SUN_R, MOON_R = 0.042, 0.056
ARC = 48                  # the day's arc: this many steps, a dash on the first half of each
ARC_PEN = 0.0044
CHEVRON, CHEVRON_GAP, CHEVRON_MIN = 0.022, 0.082, 0.040
RIDGE_PEN, NEAR_PEN = 0.0044, 0.0110
ROW_Y = 0.855             # the readings' row (preview_ridge_readings)
LABEL_Y, LABEL_EM = 0.922, 0.064
ICON, ICON_GAP, APART = 0.70, 0.25, 1.0   # the label's icons and spaces, in its em (the sun as tall as the digits)
DOT_R = 0.018             # the wearer's height now, on the near ridge's crest
# The land (round 5, designs/terrain/REVIEW.md: light_round5.png's level A, with stars):
# flat layers of scenery, the far one palest, and the day's climb as the mountain in
# front. The sky is black. By day the land is the wearer's set; at dawn, in the golden
# hour, at dusk and at night it takes the hour's own colours.
FAR_DAY, NEAR_DAY = 1.20, 0.34                    # the set's pale colour brightened, its deep colour darkened
DEPTHS = (0.0, 0.330, 0.574, 0.794)               # each layer's way from the far colour to the near one
MOUNTAIN = 0.75                                   # the mountain: the near colour at this share
# The hours: the far layer, the near end, the mountain's crest. Round 5's, but for the
# dawn, whose rose and plum read as a fantasy card (the owner): its red is now the colour
# dictionary's own, coral over ember (COAL 0xE8785A lightened; BEDSIDE 0x8C2A1C darkened)
HOURS = {
    "dawn": ((236, 140, 104), (44, 20, 14), (255, 190, 130)),
    "golden": ((246, 176, 96), (44, 20, 10), (255, 196, 120)),
    "dusk": ((104, 96, 160), (12, 12, 32), (170, 150, 230)),
    "night": ((54, 68, 110), (8, 10, 24), (176, 196, 244)),
}
SET_SHARE = 0.20                                  # how much of the wearer's set stays in an hour's colours
SET_DIM = {"dawn": 1.0, "golden": 1.0, "dusk": 0.70, "night": 0.45}   # that share's brightness
NO_MOON = 0.70                                    # the far layer on a night with no Moon up
WARM_FROM, WARM_FULL, WARM_TO, DUSK_FULL, NIGHT_FULL = 12.0, 6.0, -1.0, -4.0, -8.0   # the Sun's altitude at each turn
CREST_PEN = 0.0072                                # the mountain's line
READ_EM, READ_SMALL, PEAK_EM = 0.058, 0.050, 0.050   # the scene's words: the height now, the Sun's count; the day's high point
ROW_ALONE_Y = 0.895       # the readings' row when the line under it is empty
COUNT_X, COUNT_Y = 0.30, 0.540   # the Sun's count: this far from the middle, on the side of its next rising or setting
WORD = 0.66               # a reading's word, of its value's colour
PEAK_INK = 0.70           # the day's high point, of the crest's colour
SHIFT = 0.005             # standby's minute shift, a step
LEAST = 45.72             # metres (150 ft): less relief than this is drawn as this much
CONTROLS = 37             # the day's climb, as this many heights (gen.NEAR_FROM to NEAR_TO: two points a control)
AMBER, CHEVRON_INK, MOON, MOON_RIM = 0xFFB03C, 0xFFC46E, 0xD6DCE8, 0x4A505C
ARC_DONE, ARC_AHEAD, GLOW = 0x6E5026, 0xBE8430, 0xFF6028
GLOW_PEAK = 0.75
STANDBY_INK, STANDBY_LAND = 0.82, 0.63    # the set's time and near ridge, dimmed
# the looks (Lib.Look)
BLAZE, VOLT, ARC_BLUE, WHITE, CREAM, LOW_GLOW = 0xFF6A13, 0x5CFF2E, 0x2EA8FF, 0xFFFFFF, 0xF0D2A8, 0xFF9A3C
# the digits' ink in Roboto Condensed, thousandths of an em above the baseline (Lib.Ink)
INK_TOP, INK_BOTTOM = 721, -10

SETS = gen.APPS["ridge"]["sets"] + more.SETS      # the four in Land, then the eight in MoreLooks
HOME = (39.1, -77.6, -5)
# the height you have been today, in feet: home, a morning on the hill, home (the sample build's)
CLIMB = [1180, 1182, 1180, 1185, 1183, 1190, 1240, 1330, 1420, 1396, 1310, 1262, 1240, 1236, 1241, 1239, 1240]
FLAT = [22, 23, 22, 22, 24, 23, 22, 23, 25, 24, 23, 22, 22, 23, 22, 22, 23]
FEET = 3.28084


def rgb(c):
    return (c >> 16) & 255, (c >> 8) & 255, c & 255


def scale(c, f):
    return tuple(min(255, int(v * f)) for v in rgb(c))


def pen(w, frac):
    return max(1, int(frac * w + 0.5))


# ---------------------------------------------------------------- the arithmetic the watch shares

def controls(times, values):
    """Climb.controls: the samples (oldest first) as CONTROLS heights evenly
    through their span, each read off the line between its neighbours"""
    if len(values) < 2 or times[-1] <= times[0]:
        return [values[0] if values else 0.0] * CONTROLS
    out, k = [], 0
    for j in range(CONTROLS):
        t = times[0] + (times[-1] - times[0]) * j / (CONTROLS - 1)
        while k < len(times) - 2 and times[k + 1] < t:
            k += 1
        f = (t - times[k]) / (times[k + 1] - times[k])
        out.append(values[k] + (values[k + 1] - values[k]) * min(1.0, max(0.0, f)))
    return out


def near(c):
    """Climb.near: the near ridge's heights (ten-thousandths of the width)
    from the day's controls: a smooth curve through them, as tall as the
    climb is against LEAST, over the fixed roll"""
    roll = gen.roll()
    lo, hi = min(c), max(c)
    span = max(hi - lo, LEAST)
    r = [(v - lo) / span for v in c]
    rise = []
    for i in range(CONTROLS - 2):
        rise.append((r[i] + r[i + 1]) / 2)
        rise.append(0.125 * r[i] + 0.75 * r[i + 1] + 0.125 * r[i + 2])
    rise.append((r[-2] + r[-1]) / 2)
    a = gen.NEAR_FROM
    at = lambda k: rise[min(max(k - a, 0), len(rise) - 1)]       # held level past either end
    return [roll[k] - int(gen.HERO_RISE * gen.UNIT * at(k) + 0.5) for k in range(gen.POINTS)]   # rounded as Climb.near rounds


def edges(line, slant, w, thick):
    """RidgeView.edges: a ridge's line as its upper and lower edges in pixel
    rows: `thick` px across the line, so thicker down the screen where it
    slopes (slant: that factor in hundredths; worked out where there is no table)"""
    n = len(line)
    step = 2.0 * gen.UNIT / (n - 1)
    tops, bots = [], []
    for k in range(n):
        if slant is not None:
            t = thick * slant[k] / 100.0
        else:
            slope = (line[min(k + 1, n - 1)] - line[max(k - 1, 0)]) / (step if 0 < k < n - 1 else step / 2.0)
            t = thick * math.sqrt(1.0 + slope * slope)
        top = int(line[k] * w / gen.UNIT - t / 2.0 + 0.5)
        tops.append(top)
        bots.append(top + max(1, int(t + 0.5)))
    return tops, bots


def place(x, y):
    """Scene.place: the sky's frame to the screen, as fractions of the width"""
    return 0.5 + x * HALF, HORIZON - y * (HORIZON - SKY_TOP)


def sun_colour(alt):
    """Amber by day, to orange under 12 degrees and red-orange on the horizon"""
    if alt > sky.LOW:
        return AMBER
    return (255 << 16) | (int(96 + 80 * max(alt, 0.0) / sky.LOW) << 8) | 40


def chevron_x(x, climbing):
    """Scene.chevronX: beside the Sun, behind it on its way, and inside the bezel"""
    side = x - CHEVRON_GAP if (x > 0.5) == climbing or x > 0.80 else x + CHEVRON_GAP
    return x + CHEVRON_GAP if side < 0.10 else side


def moon_points(r, phase, tilt, n=24):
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
    """Sets.colours: [far, fore, near, time] for a look"""
    if look in (1, 4, 5):
        c = {1: BLAZE, 4: ARC_BLUE, 5: VOLT}[look]
        return [scale(c, 0.34), scale(c, 0.72), rgb(WHITE), rgb(WHITE)]
    if look == 2:
        return [scale(LOW_GLOW, 0.24), scale(LOW_GLOW, 0.50), scale(CREAM, 0.90), rgb(CREAM)]
    s = SETS[day % len(SETS)] if look == 3 else SETS[chosen]
    out = [rgb(v) for v in s[1:]]
    if 1 <= ink <= len(gen.TIME_COLOURS):      # the time's own colour (Sets.withTime), over your set and the daily one
        out[3] = rgb(gen.TIME_COLOURS[ink - 1][1])
    return out


def warmth(alt):
    """How far the far ridges turn to the low Sun's colour: all of it from
    2 degrees under the horizon to 4 over, none at 12 over or 6 under, in
    quarters (so the land is painted again a few times a dawn, not each minute)"""
    if alt is None or alt <= sky.TWILIGHT or alt >= sky.LOW:
        return 0.0
    k = (alt - sky.TWILIGHT) / (-2.0 - sky.TWILIGHT) if alt < -2.0 else (1.0 if alt <= 4.0 else (sky.LOW - alt) / (sky.LOW - 4.0))
    return math.floor(k * 4 + 0.5) / 4.0


def blend(c, to, k):
    t = rgb(to)
    return tuple(int(a + (b - a) * k + 0.5) for a, b in zip(c, t))


def mix(a, b, k):
    """A colour k of the way to another (Scene.blend), as RGB"""
    a = rgb(a) if isinstance(a, int) else a
    b = rgb(b) if isinstance(b, int) else b
    return tuple(int(x + (y - x) * k + 0.5) for x, y in zip(a, b))


def quarters(v):
    return math.floor(max(0.0, min(1.0, v)) * 4 + 0.5) / 4.0


def hour(alt, climbing):
    """Which hours' colours the land is in, the Sun at alt: (from, to, how
    far), in quarters so the land is painted again only a few times a dawn.
    Day above 12 degrees; warm (dawn climbing, golden sinking) from 6 down
    to 1 under the horizon; dusk at 4 under; night from 8 under."""
    warm = "dawn" if climbing else "golden"
    if alt is None or alt >= WARM_FROM:
        return "day", "day", 0.0
    if alt >= WARM_FULL:
        return "day", warm, quarters((WARM_FROM - alt) / (WARM_FROM - WARM_FULL))
    if alt >= WARM_TO:
        return warm, warm, 0.0
    if alt >= DUSK_FULL:
        return warm, "dusk", quarters((WARM_TO - alt) / (WARM_TO - DUSK_FULL))
    if alt > NIGHT_FULL:
        return "dusk", "night", quarters((DUSK_FULL - alt) / (DUSK_FULL - NIGHT_FULL))
    return "night", "night", 0.0


def land_colours(deep, pale, crest, alt, climbing, moon_up, hourly=True):
    """What the hour makes of a set: ([the layers far to near], the
    mountain, its crest's line). By day the set (its pale colour
    brightened for the far layer, its deep one darkened for the near end);
    at dawn, in the golden hour, at dusk and at night the hour's own
    colours with a share of the set in them. hourly False (high visibility,
    low light) or alt None (no place known): the day's colours."""
    as_int = lambda c: (c[0] << 16) | (c[1] << 8) | c[2]
    day = (scale(as_int(pale), FAR_DAY), scale(as_int(deep), NEAR_DAY), tuple(crest))

    def colours_of(name):
        if name == "day":
            return day
        return tuple(mix(h, scale(as_int(d), SET_DIM[name]), SET_SHARE) for h, d in zip(HOURS[name], day))

    a, b, k = hour(alt if hourly else None, climbing)
    far, nearc, line = (mix(x, y, k) for x, y in zip(colours_of(a), colours_of(b)))
    if alt is not None and hourly and alt <= NIGHT_FULL and not moon_up:
        far = tuple(int(v * NO_MOON) for v in far)
    return [mix(far, nearc, t) for t in DEPTHS], tuple(int(v * MOUNTAIN) for v in nearc), line


def clock(t, zone, h12=False):
    t += zone * 3600
    h, m = t % 86400 // 3600, t % 3600 // 60
    return "%d:%02d" % (h % 12 or 12, m) if h12 else "%02d:%02d" % (h, m)


# ---------------------------------------------------------------- drawing

def time_mask(w, text, cx, cy):
    """The time as the watch sets it: the font's cells side by side, centred
    on (cx, cy) px, each pixel at one of the four levels a font keeps"""
    height, glyphs = gen.cells("ridge", w)
    total = sum(glyphs[ch].width for ch in text)
    m = Image.new("L", (w, w), 0)
    x = int(cx - total / 2)
    for ch in text:
        m.paste(glyphs[ch], (x, int(cy - height / 2)))
        x += glyphs[ch].width
    return m.point(lambda v: int(round(v / 85.0)) * 85)


def spread(mask, e):
    """A mask drawn at eight offsets e px away, as the watch cuts an edge"""
    d = int(round(e * 0.7071))
    out = mask
    for dx, dy in ((e, 0), (-e, 0), (0, e), (0, -e), (d, d), (d, -d), (-d, d), (-d, -d)):
        out = ImageChops.lighter(out, ImageChops.offset(mask, dx, dy))
    return out


def hollow(mask):
    """Lib.Aod.drawHollowText: the mask at four offsets of a pixel, the mask
    itself taken out"""
    out = Image.new("L", mask.size, 0)
    for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
        out = ImageChops.lighter(out, ImageChops.offset(mask, dx, dy))
    return ImageChops.multiply(out, ImageChops.invert(mask))


class State:
    def __init__(self, **kw):
        self.w, self.time, self.date, self.place = 454, (10, 37), (2026, 12, 15), HOME
        self.look, self.set, self.climb, self.located, self.standby, self.glow, self.h12 = 0, 0, CLIMB, True, False, "tinted", False
        self.left, self.right, self.line, self.temp = "heart", "temperature", "sun", "46°"   # the three readings (Lib.Readings)
        self.__dict__.update(kw)


# The sample build's readings, and the widest: (value, word, whether the value comes first)
READINGS = {
    "altitude": ("1,240", "FT", True), "heart": ("72", "BPM", True), "steps": ("8,412", "STEPS", True),
    "battery": ("81", "%", True), "body": ("64", "BODY", True), "temperature": ("46°", "", True),
    "pressure": ("30.04", "INHG", True), "calendar": ("NEXT", "14:30", False),
    "widest-altitude": ("29,032", "FT", True), "widest-heart": ("148", "BPM", True), "widest-steps": ("11,873", "STEPS", True),
    "none": None,
}
ROOM, ROOM_ONE, ROOM_LINE, GAP = 0.295, 0.56, 0.42, 0.25   # Lib.Readings'
PAIR = 0.085              # between the row's two readings, side by side


def bold(w, em):
    return ImageFont.truetype(str(FONTS / "RobotoCondensed-Bold.ttf"), max(1, int(round(em * w * SS))))


def write(d, w, x, y_mid, em, text, colour, anchor="l"):
    """Text at x px (its left, middle or right by `anchor`) with its capitals' ink centred on y_mid px"""
    base = y_mid * SS + (INK_TOP + INK_BOTTOM) * em * w * SS / 2000.0
    d.text((x * SS, base), text, font=bold(w, em), fill=tuple(colour), anchor=anchor + "s")


def width(w, em, text):
    return bold(w, em).getlength(text) / SS


def cap_h(w, em):
    """The capitals' ink height at an em, px"""
    return (INK_TOP - INK_BOTTOM) * em * w / 1000.0


def hits(box, other, pad=0.0):
    return box[0] - pad < other[2] and other[0] - pad < box[2] and box[1] - pad < other[3] and other[1] - pad < box[3]


def height_label(st, xs, tops, hx, hy):
    """Your height now, at the dot: (text, its right edge, its ink centre,
    its box), px, or None with no elevation. Over the dot, right-aligned
    with it and clear of the line, while that keeps it under the horizon
    (the sky is the Sun's, its arc's and its count's); where the dot stands
    too high for that, on the mountain's flank under the line, left of the
    dot."""
    if not st.climb:
        return None
    w = st.w
    text = "{:,} FT".format(int(round(st.climb[-1])))
    tw, ch = width(w, READ_EM, text), cap_h(w, READ_EM)
    right = hx + DOT_R * w
    over = [y for x, y in zip(xs, tops) if right - tw - 4 <= x <= right]
    y = min(min(over) if over else hy, hy - DOT_R * w) - 0.014 * w - ch / 2
    if y - ch / 2 < (HORIZON + 0.012) * w:
        right = hx - (DOT_R + 0.022) * w
        under = [y2 for x, y2 in zip(xs, tops) if right - tw - 4 <= x <= right + 4]
        y = max(under) + pen(w, CREST_PEN) + 0.016 * w + ch / 2
    return text, right, y, (right - tw, y - ch / 2, right, y + ch / 2)


def sun_count(st, s, t, zone, body, here):
    """The Sun's count beside its arc: (text, whether it rises, its left
    edge, its box), px, or None. On the side of its next rising or setting
    (it sets on the right, facing south); on the other side where the Sun,
    the Moon or your height stands there."""
    if st.line != "sun" or s is None or s["next"] is None or getattr(st, "title", None):
        return None
    w = st.w
    secs = s["next"][1] - t
    text = clock(s["next"][1], zone, st.h12) if getattr(st, "sunclock", False) else ("NOW" if secs < 60 else span(secs))
    icon, gap = READ_EM * ICON * w, READ_EM * ICON_GAP * w
    total, ch = icon + gap + width(w, READ_EM, text), cap_h(w, READ_EM)
    rises = s["next"][0]
    side = (-1 if rises else 1) * (-1 if s["north"] else 1)
    stands = []
    if body is not None:
        r = (body[2] + 0.030) * w                                     # and the chevron beside it
        stands.append((body[0] * w - r - 0.06 * w, body[1] * w - r, body[0] * w + r + 0.06 * w, body[1] * w + r))
    if here is not None:
        stands.append(here[3])
    for attempt in range(2):
        x0 = (0.5 + side * COUNT_X) * w - total / 2
        box = (x0, COUNT_Y * w - max(ch, icon) / 2, x0 + total, COUNT_Y * w + max(ch, icon) / 2)
        if not any(hits(box, other, 0.012 * w) for other in stands):
            break
        side = -side
    return text, rises, x0, box


def face(st):
    """The face at st.w px, as RidgeView.onUpdate is to draw it"""
    w = st.w
    lat, lon, zone = st.place
    day = sky.unix(*st.date, 0, 0, zone)
    t = day + st.time[0] * 3600 + st.time[1] * 60
    s = sky.now(lat, lon, t, day) if st.located else None
    deep, pale, crest, ink = colours(st.look, st.set, calendar.timegm(st.date + (0, 0, 0)) // 86400, getattr(st, "ink", 0))
    feet = st.climb
    c = controls(list(range(len(feet))), [f / FEET for f in feet]) if feet else [0.0] * CONTROLS
    mountain = near(c)
    xs = [k * (w - 1) // (gen.POINTS - 1) for k in range(gen.POINTS)]
    tops, bots = edges(mountain, None, w, pen(w, CREST_PEN))
    S = SS
    img = Image.new("RGB", (w * S, w * S), (0, 0, 0))
    d = ImageDraw.Draw(img)
    P = lambda frac: frac * w * S
    dx = dy = 0
    if st.standby:
        step = pen(w, SHIFT)
        m = st.time[1]
        dx, dy = ((m % 5) - 2) * step, (((2 * m + m // 5 + 1) % 5) - 2) * step        # Lib.Aod.offset
    text = clock(t, zone, st.h12)

    def ground(edge, colour, ex=0, ey=0):
        """RidgeView.ground: everything under an edge, in a colour"""
        pts = [((x + ex) * S, (y + ey) * S) for x, y in zip(xs, edge)]
        d.polygon(pts + [((xs[-1] + ex + 1) * S, w * S), ((xs[0] + ex) * S, w * S)], fill=tuple(colour))

    def disc(x, y, r, **kw):
        d.ellipse((P(x) - P(r) + dx * S, P(y) - P(r) + dy * S, P(x) + P(r) + dx * S, P(y) + P(r) + dy * S), **kw)

    up = s is not None and s["alt"] > sky.RISE_SET
    if st.standby:                                                    # the time's outline, the mountain's line, a ring for the Sun
        if up:
            x, y = place(s["x"], s["y"])
            disc(x, y, SUN_R, outline=rgb(ARC_AHEAD), width=S)
        ground(tops, tuple(int(v * STANDBY_LAND) for v in crest), dx, dy)     # a line a pixel thick
        ground(tops, (0, 0, 0), dx, dy + 1)
        img = img.resize((w, w), Image.LANCZOS)
        mask = time_mask(w, text, w / 2 + dx, TIME_Y * w + dy)
        img.paste((0, 0, 0), (0, 0), spread(mask, 2))
        img.paste(tuple(int(v * STANDBY_INK) for v in ink), (0, 0), hollow(mask))
        return img

    night = s is not None and s["alt"] <= sky.TWILIGHT
    body = None                                                       # the Sun or the Moon: x, y, r in the width
    moon = None
    if up:
        body = place(s["x"], s["y"]) + (SUN_R,)
    elif night:
        alt, az = sky.moon_alt_az(lat, lon, t)
        if alt > 0:
            most = 1.0 - (MOON_R - SUN_R) / (HORIZON - SKY_TOP)       # Scene.moonTop: its larger disc under the time
            body = place(max(-1.0, min(1.0, sky.across(az, lat, s["north"]))), min(alt / sky.top(lat), most)) + (MOON_R,)
            moon = (sky.moon_phase(t), sky.moon_tilt(lat, lon, t))
    if night:                                                         # a few stars, fixed, none under the Moon
        for x, y, b, size in gen.stars():
            if body is None or (x - body[0]) ** 2 + (y - body[1]) ** 2 > (body[2] + 0.01) ** 2:
                r = max(1, int(size * w / 454.0 + 0.5))
                d.rectangle((int(x * w) * S, int(y * w) * S, (int(x * w) + r) * S - 1, (int(y * w) + r) * S - 1), fill=(b, b, b))
    k = gen.NEAR_TO
    hx, hy = xs[k], (tops[k] + bots[k]) / 2.0                         # you are here: the line's end
    here = height_label(st, xs, tops, hx, hy)
    count = sun_count(st, s, t, zone, body, here)
    if s is not None:
        rise, sets = sky.crossings(lat, lon, day)
        a, b = (day, day + 86400) if rise is None else (rise, sets)   # the midnight Sun's arc is the whole day
        if s["phase"] != sky.NIGHT and (rise is not None or up):      # the night is the Moon's
            path = sky.path(lat, lon, a, b, ARC, s["north"])
            for (t0, x0, y0), (t1, x1, y1) in zip(path, path[1:]):
                if y0 > -0.02 and y1 > -0.02 and abs(x1 - x0) < 0.5:
                    p, q = place(x0, y0), place((x0 + x1) / 2, (y0 + y1) / 2)
                    mid = ((p[0] + q[0]) / 2 * w, (p[1] + q[1]) / 2 * w)
                    if count is not None and hits(count[3], (mid[0], mid[1], mid[0], mid[1]), 0.016 * w):
                        continue                                      # the arc breaks round the count, as a map's line round its label
                    d.line((P(p[0]), P(p[1]), P(q[0]), P(q[1])), fill=rgb(ARC_DONE if (t0 + t1) / 2 <= t else ARC_AHEAD), width=pen(w, ARC_PEN) * S)
    if up:
        disc(body[0], body[1], SUN_R, fill=rgb(sun_colour(s["alt"])))
    elif moon is not None:
        if math.cos(2 * math.pi * moon[0]) < 0.98:
            d.polygon([(P(body[0]) + u * w * S, P(body[1]) + v * w * S) for u, v in moon_points(MOON_R, moon[0], -moon[1] if s["north"] else moon[1])], fill=rgb(MOON))
        disc(body[0], body[1], MOON_R, outline=rgb(MOON_RIM), width=S)
    # the land: three flat layers, the far one palest, then the mountain your day drew
    cols, dark, line = land_colours(deep, pale, crest, s["alt"] if s is not None else None, s is not None and s["climbing"],
                                    moon is not None, st.look in (0, 3))
    lx = [k * (w - 1) // (gen.LAYER_POINTS - 1) for k in range(gen.LAYER_POINTS)]
    for lay, col in zip(gen.layers(), cols):                          # one polygon a layer: its crest, then the screen's foot
        d.polygon([(x * S, int(v * w / gen.UNIT + 0.5) * S) for x, v in zip(lx, lay)] + [(w * S, w * S), (0, w * S)], fill=tuple(col))
    ground(tops, line)
    ground(bots, dark)
    r, ring = DOT_R * w, pen(w, 0.0066)                               # you are here: a dot on the line's end
    d.ellipse(((hx - r - ring) * S, (hy - r - ring) * S, (hx + r + ring) * S, (hy + r + ring) * S), fill=(0, 0, 0))
    d.ellipse(((hx - r) * S, (hy - r) * S, (hx + r) * S, (hy + r) * S), fill=tuple(line))
    if up:                                                            # the chevron: black under it, so it reads over anything
        x, y = body[0], body[1]
        cx, cy = chevron_x(x, s["climbing"]), min(y, HORIZON - CHEVRON_MIN)
        kk = -1 if s["climbing"] else 1
        chev = [(P(cx - CHEVRON), P(cy - kk * 0.009)), (P(cx), P(cy + kk * 0.011)), (P(cx + CHEVRON), P(cy - kk * 0.009))]
    img = img.resize((w, w), Image.LANCZOS)
    mask = time_mask(w, text, w / 2, TIME_Y * w)
    img.paste(ink, (0, 0), mask)
    big = img.resize((w * S, w * S), Image.NEAREST)
    d = ImageDraw.Draw(big)
    if up:
        d.line(chev, fill=(0, 0, 0), width=pen(w, 0.0154) * S, joint="curve")
        d.line(chev, fill=rgb(CHEVRON_INK), width=pen(w, 0.0066) * S, joint="curve")
    words(d, st, ink, line, xs, tops, here, count)
    return big.resize((w, w), Image.LANCZOS)


def words(d, st, ink, line, xs, tops, here, count):
    """The scene's words and the readings: your height at the dot, the
    day's high point on the mountain under its summit, the Sun's count
    beside its arc (the third reading while it is the Sun), and the row of
    two readings; a third reading other than the Sun is the line under the
    row. For a moment after a hold, the look's name in the row's place."""
    w = st.w
    title = getattr(st, "title", None)
    feet = st.climb
    if here is not None:
        write(d, w, here[1], here[2], READ_EM, here[0], ink, "r")
        # the day's high point, on the mountain under its summit: under the line all the way
        # across it and a point's width more, if that is above the readings; not when you
        # stand on it (RidgeView.placeWords has the same arithmetic)
        pk = min(range(len(tops)), key=lambda i: tops[i])
        if max(feet) - min(feet) >= LEAST * FEET and max(feet) - feet[-1] >= LEAST * FEET / 3 and gen.NEAR_FROM < pk < gen.NEAR_TO - 4:
            high = "{:,}".format(int(round(max(feet))))
            pw, ph = width(w, PEAK_EM, high), cap_h(w, PEAK_EM)
            thick = pen(w, CREST_PEN)
            left, right = xs[pk] - pw / 2 - 0.012 * w, xs[pk] + pw / 2 + 0.012 * w
            step = w / (len(xs) - 1)
            y = max([tops[pk] + thick + 0.012 * w]
                    + [top + thick + 0.008 * w for x, top in zip(xs, tops) if left - step <= x <= right + step])
            box = (xs[pk] - pw / 2, y, xs[pk] + pw / 2, y + ph)
            if y + ph < (ROW_Y - 0.045) * w and not hits(box, here[3], 0.01 * w):
                write(d, w, xs[pk], y + ph / 2, PEAK_EM, high, tuple(int(v * PEAK_INK) for v in line), "m")
    if title:
        write(d, w, w / 2, ROW_ALONE_Y * w, LABEL_EM, title, ink, "m")
        return
    if count is not None:
        text, rises, x0, box = count
        icon, gap = READ_EM * ICON * w, READ_EM * ICON_GAP * w
        faces.sun(_Icons(d, w), (x0 + icon / 2) * SS, COUNT_Y * w * SS, icon * SS, AMBER, rises)
        write(d, w, x0 + icon + gap, COUNT_Y * w, READ_EM, text, rgb(AMBER))
    readings_row(d, w, st.left, st.right, st.line, ink)


def readings_row(d, w, left, right, line, ink, alone_y=None):
    """Lib.Readings on a 4x drawing: the row of two side by side, PAIR apart
    and centred as a pair, and the line under it when the third reading is
    not the Sun (nor none); the row at alone_y (ROW_ALONE_Y, or a face's
    own) while there is no line. Returns the line's (left, right), px, or
    None."""
    third = READINGS.get(line) if line not in ("sun", "none") else None
    row_y = (ROW_Y if third is not None else (ROW_ALONE_Y if alone_y is None else alone_y)) * w
    dim = tuple(int(v * WORD) for v in ink)
    shown = [p for p in (READINGS[left], READINGS[right]) if p is not None]

    def measure(parts, room, first_em):
        a, b, first = parts
        for em in (first_em, READ_SMALL):
            total = width(w, em, a) + ((int(GAP * em * w) + width(w, em, b)) if b else 0)
            if total <= room:
                return total
        return width(w, READ_SMALL, a if first else b)

    def reading(parts, centre, y, room, first_em):
        a, b, first = parts
        for em in (first_em, READ_SMALL):
            total = width(w, em, a) + ((int(GAP * em * w) + width(w, em, b)) if b else 0)
            if total <= room:
                break
        else:
            a, b = (a if first else b), ""
            total = width(w, em, a)
        x = int(centre * w - total / 2)
        write(d, w, x, y, em, a, ink if first else dim)
        if b:
            write(d, w, x + width(w, em, a) + int(GAP * em * w), y, em, b, dim if first else ink)
        return x, x + total

    if len(shown) == 2:                                               # side by side, PAIR apart, the pair centred
        sizes = [measure(p, ROOM * w, READ_EM) for p in shown]
        x = w / 2 - (sizes[0] + PAIR * w + sizes[1]) / 2
        reading(shown[0], (x + sizes[0] / 2) / w, row_y, ROOM * w, READ_EM)
        reading(shown[1], (x + sizes[0] + PAIR * w + sizes[1] / 2) / w, row_y, ROOM * w, READ_EM)
    elif shown:
        reading(shown[0], 0.5, row_y, ROOM_ONE * w, READ_EM)
    return reading(third, 0.5, LABEL_Y * w, ROOM_LINE * w, LABEL_EM) if third is not None else None


class _Icons:
    """What preview_faces' icon shapes draw on"""
    def __init__(self, d, w):
        self.size, self.d = w, d


def span(secs):
    """Scene.span: 6H 11M, or 42M"""
    m = secs // 60
    return "%dH %dM" % (m // 60, m % 60) if m >= 60 else "%dM" % m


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
UP = [1180 + 45 * i for i in range(17)]                    # a day's climb that ends on its high point
DOWN = UP[::-1]
STATES = [
    ("day, 10:37: the sample", {}),
    ("dawn 07:40: the far ridges warm", dict(time=(7, 40))),
    ("solar noon 12:05", dict(time=(12, 5))),
    ("low Sun 16:10: the count moves aside", dict(time=(16, 10))),
    ("sunset 16:44", dict(time=(16, 44))),
    ("dusk 17:05: the land dims", dict(time=(17, 5))),
    ("night, the Moon up 21:05", dict(time=(21, 5))),
    ("night, the Moon down 03:00", dict(time=(3, 0))),
    ("full Moon, 23 Dec 23:30", dict(time=(23, 30), date=(2026, 12, 23))),
    ("no location yet", dict(located=False)),
    ("polar day: Tromsø 21 June, no count", dict(place=TROMSO, date=(2026, 6, 21), time=(23, 10))),
    ("polar night's dusk: Tromsø noon", dict(place=TROMSO, time=(11, 40))),
    ("midsummer 13:15: the arc breaks round the count", dict(date=(2026, 6, 21), time=(13, 15))),
    ("Singapore 12:55: the Sun high, under the time", dict(place=SINGAPORE, time=(12, 55))),
    ("Cape Town 09:40: facing north, it sets on the left", dict(place=CAPE_TOWN, time=(9, 40))),
    ("climbing to now: no high point named", dict(climb=UP)),
    ("climbing to now at a low Sun", dict(climb=UP, time=(16, 10))),
    ("descending to now", dict(climb=DOWN)),
    ("flat ground: 22 to 25 ft", dict(climb=FLAT)),
    ("no elevation history", dict(climb=None)),
    ("12-hour clock 4:05", dict(time=(16, 5), h12=True)),
    ("the Sun's time on the clock", dict(sunclock=True)),
    ("a hold: the look's name", dict(title="PINE", set=1)),
    ("a third reading: the line under the row", dict(line="steps")),
    ("all three changed (sample-chosen)", dict(left="steps", right="body", line="calendar")),
    ("one reading (sample-fewer)", dict(right="none", line="none")),
    ("no readings", dict(left="none", right="none", line="none")),
    ("widest: 11,873 STEPS, 148 BPM, 29,032 FT", dict(left="widest-steps", right="widest-heart", line="widest-altitude")),
    ("standby, day", dict(standby=True)),
    ("standby, night", dict(standby=True, time=(21, 5))),
]
LOOKS = [("%s (set %d)" % (name[0], i), dict(set=i)) for i, name in enumerate(SETS)] + [
    ("high visibility, orange", dict(look=1)), ("high visibility, blue", dict(look=4)), ("high visibility, green", dict(look=5)),
    ("low light", dict(look=2))]


def caption(text, width):
    im = Image.new("RGB", (width, 30), (12, 12, 12))
    ImageDraw.Draw(im).text((6, 5), text, font=ImageFont.truetype(str(FONTS / "RobotoCondensed-Regular.ttf"), 17), fill=(214, 214, 208))
    return im


def sheet(path):
    tiles = [(name, State(**kw)) for name, kw in STATES]
    for i, (name, _) in enumerate(gen.TIME_COLOURS):     # the time's colours on the first set
        tiles.append(("time colour %d %s, on %s" % (i + 1, name, SETS[0][0]), State(ink=i + 1)))
    for name, kw in LOOKS:
        tiles.append((name + ", day", State(**kw)))
    for name, kw in LOOKS:
        tiles.append((name + ", night", State(time=(21, 5), **kw)))
    for name, kw in LOOKS:
        tiles.append((name + ", dawn", State(time=(7, 40), **kw)))
    for name, kw in LOOKS[::4]:
        tiles.append((name + ", standby", State(standby=True, **kw)))
    for w in (466, 416, 390, 360):
        tiles += [("%d px" % w, State(w=w)), ("%d px, night" % w, State(w=w, time=(21, 5))),
                  ("%d px, dawn" % w, State(w=w, time=(7, 40))), ("%d px, climbing to now" % w, State(w=w, climb=UP)),
                  ("%d px, widest" % w, State(w=w, left="widest-steps", right="widest-heart", line="widest-altitude")),
                  ("%d px, standby" % w, State(w=w, standby=True))]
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
        shares += [lit_share(face(State(w=w, time=(8, 8), set=i, standby=True))) for i in range(len(SETS))]
        print("%d px: standby %.1f %% lit at 10:37, %.1f %% at the worst of %d" % (w, 100 * shares[0], 100 * max(shares), len(shares)))
        worst = max(worst, max(shares))
    print("worst %.1f %% (limit 10 %%)" % (100 * worst))
    return worst < 0.08


def values():
    """What the unit tests hold the watch's arithmetic to"""
    # the Sun's count (the tests' moments on the sample day)
    d0 = sky.unix(2026, 12, 15, 0, 0, -5)
    said = []
    for hm in ((10, 37), (15, 48), (15, 49), (16, 47), (16, 48), (16, 49), (23, 59), (7, 20), (7, 21)):
        t0 = d0 + hm[0] * 3600 + hm[1] * 60
        nx = sky.now(39.1, -77.6, t0, d0)["next"]
        said.append("%02d:%02d %s %s" % (hm + ("rises" if nx[0] else "sets", "NOW" if nx[1] - t0 < 60 else span(nx[1] - t0))))
    print("the Sun's count: " + "; ".join(said))
    c = controls(list(range(len(CLIMB))), [f / FEET for f in CLIMB])
    n = near(c)
    print("controls of CLIMB (m): first %.2f, [12] %.2f, [24] %.2f, last %.2f" % (c[0], c[12], c[24], c[-1]))
    print("near of CLIMB: [0] %d, [24] %d, [48] %d, [72] %d, [96] %d, least %d at %d" % (n[0], n[24], n[48], n[72], n[96], min(n), n.index(min(n))))
    f = near(controls(list(range(len(FLAT))), [v / FEET for v in FLAT]))
    roll = gen.roll()
    print("near of FLAT less the roll: least %d, most %d" % (min(a - b for a, b in zip(f, roll)), max(a - b for a, b in zip(f, roll))))
    print("near of nothing is the roll: [0] %d, [48] %d, [96] %d" % (roll[0], roll[48], roll[96]))
    print("the far layer: least %d (the horizon), most %d" % (min(gen.layers()[0]), max(gen.layers()[0])))
    for name, (lat, lon, zone), date, tm in (("day", HOME, (2026, 12, 15), (10, 37)), ("night", HOME, (2026, 12, 15), (21, 5)),
                                             ("glow", HOME, (2026, 12, 15), (17, 5))):
        day = sky.unix(*date, 0, 0, zone)
        t = day + tm[0] * 3600 + tm[1] * 60
        s = sky.now(lat, lon, t, day)
        x, y = place(s["x"], s["y"])
        print("%s %d day %d: sun at %.4f, %.4f of the width; colour 0x%06X; chevron x %.4f; next %s" % (
            name, t, day, x, y, sun_colour(s["alt"]), chevron_x(x, s["climbing"]), s["next"]))
        alt, az = sky.moon_alt_az(lat, lon, t)
        mx, my = place(max(-1.0, min(1.0, sky.across(az, lat, s["north"]))), min(alt / sky.top(lat), 1.0 - (MOON_R - SUN_R) / (HORIZON - SKY_TOP)))
        print("   moon alt %.2f at %.4f, %.4f; phase %.4f tilt %.1f" % (alt, mx, my, sky.moon_phase(t), sky.moon_tilt(lat, lon, t)))
    pts = moon_points(100.0, 0.25, 0.0)
    print("moon polygon, r 100, first quarter, limb up: %d points, [12] %.1f,%.1f  [37] %.1f,%.1f" % (len(pts), *pts[12], *pts[37]))
    pts = moon_points(100.0, 0.10, 90.0)
    print("moon polygon, r 100, phase 0.10, limb right: [12] %.1f,%.1f  [37] %.1f,%.1f" % (*pts[12], *pts[37]))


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
        elif k == "climb":
            kw["climb"] = {"climb": CLIMB, "flat": FLAT, "none": None, "up": UP, "down": DOWN}[v]
        elif k == "glow":
            kw["glow"] = v
        elif k == "noloc":
            kw["located"] = False
        elif k in ("standby", "h12", "sunclock"):
            kw[k] = True
        elif k in ("left", "right", "line", "title"):
            kw[k] = v
    img = face(State(**kw))
    if "x2" in argv:
        img = img.resize((img.width * 2, img.height * 2), Image.LANCZOS)
    img.save(argv[0])
    print(argv[0], "%.1f %% lit" % (100 * lit_share(img)))


if __name__ == "__main__":
    main(sys.argv[1:])
