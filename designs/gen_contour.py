#!/usr/bin/env python3
"""Contour (design #45): the contour map's layers, offline.

The time is high ground on a topographic map. The ground's height at a point
is its distance from the digits plus a fixed low-frequency terrain noise;
every STEP of it is a contour line, every fifth one an index contour in the
topo-brown accent, the rest grey, fading outward. A distance field is far
beyond a watch face's budget, so it is all done here.

The time sits in fixed slots, the colon on the centre line, so the left half
of the screen belongs to the hours and the right half to the minutes. Each
hour ("00" to "23", and "1" to "9" alone for a 12-hour clock without a
leading zero) and each minute ("00" to "59") gets its half of the map,
drawn with its digits' outline.

The halves must meet. The true ground is min(hours' field, minutes' field),
and the minutes are not known when the hours are drawn, so each half uses the
average of the other side's fields (over every hour, or every minute) in
their place, and over the last SEAM of the width before the centre line its
own field blends into the average of its own side's. On the centre line both
halves are then the same function of the average fields, whatever the time,
so the lines join without a step. `--seam` compares the halves with the true
field for every time (at 454: a median of 4.5 px at the worst point of a
time, 10.8 px at worst, at 17:4x, against 7.7 px between lines: the lines
bend a little early near the colon, and never break).

A half is not kept whole. Most of its ground belongs to the nearer digit
alone, whatever the other digit is, so left of a cut every half with the
same tens digit is the same picture, and right of it every half with the
same units digit. Each tens digit keeps one strip, each units digit one,
and a half only its patch: the box round the pixels the two strips get
wrong, a band round the line where the digits' grounds meet (`split`),
opaque (a clear pixel is drawn black into a paletted buffer on the watch).
The watch draws strip, strip, patch. It is the same picture to the pixel
(`write` puts every half back together from its files and compares), in
about 40 % of the bytes.

Writes, for every screen width (resources-round-<w>x<w>/drawables/):
  ht0.png .. ht2.png, mt0.png .. mt5.png the tens strips, left of the cut
  hu0.png .. hu9.png, mu0.png .. mu9.png the units strips, right of it
  h00.png .. h23.png, h1.png .. h9.png   the hours' patches (an hour alone
                                         has no tens strip: its patch is
                                         all its ground left of the cut)
  m00.png .. m59.png                     the minutes' patches
  sht0.png .. sm59.png                   the same, standby: the digits'
                                         outline and the first index contour
  drawables.xml                          their palettes (245 classes awake, below; 8 colours standby)
and apps/contour/source/Layers.mc (the resources by number, the cuts and
the patches' places).

Awake, a pixel is a class, not a colour: which way its ground faces and how
strong a line it is (ASPECTS, KINDS below), so that the watch can colour the
map in any set, or light it from where the Sun is (the Sunlit set; lit_palette
here is Light on the watch), by handing the bitmaps a palette.

The colours and the settings come from here too (SETS, LOOK_SETS, LOOKS):
resources/settings, resources/configs/watchface.xml, resources/strings,
source/Choices.mc (the menu on the watch) and source/Palettes.mc, so the
phone's list, the editor and the watch's menu offer the same sets.

    uv run -q --with pillow --with numpy --with scipy python -I designs/gen_contour.py [--width 454] [--seam]
    uv run -q --with pillow python -I designs/gen_contour.py --settings [--set 1] [--look 2]
"""
import argparse
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

try:
    import numpy as np
    from scipy.ndimage import distance_transform_edt
except ImportError:         # the colours and --settings need neither (preview_contour.py reads the colours here)
    np = None

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
APP = ROOT / "apps" / "contour"
FONTS = Path.home() / "Library/Application Support/Garmin/ConnectIQ/Fonts"
DIGITS_TTF = FONTS / "RobotoCondensed-Bold.ttf"
WIDTHS = (360, 390, 416, 454, 466)
SS = 4                      # the glyphs and their distance field at 4x

# The layout, in fractions of the width (preview_contour.py and ContourView
# use the same names)
DIGIT_EM = 0.36             # Roboto Condensed Bold, the mockup's size
DIGIT_MID = 0.45            # the mockup's anchor: the middle of ascent and descent
STEP = 0.017                # between contours
LEVELS = 14                 # contours drawn
INDEX = 5                   # every fifth an index contour
SEAM = 0.045                # where a half blends into its side's average
NOISE = ((3, 7, 0.012), (9, 22, 0.004))    # (seed, cells, amplitude): the mockup's terrain
NOISE_IN = 0.030            # the noise grows in over this distance from the ink

# Pens, in pixels at 454 (scaled with the width)
LINE = 1.0                  # a grey contour
INDEX_LINE = 1.25           # an index contour
STANDBY_LINE = 1.0
STANDBY_RING = 1.2

# Colours
GREY = (110, 108, 102)      # a contour at full strength, fading outward
ACCENT = (204, 128, 66)     # the index contours: topo brown
WHITE = (240, 230, 210)     # the time: cream
STANDBY_GREY = (150, 148, 140)
STANDBY_ACCENT = (122, 78, 40)
READING = (140, 140, 136)   # the spot height's number (ContourView's 0x8C8C88)

# The map's colours. The layers are made in Topo's and are paletted, so the
# watch can draw them in any other set by handing a buffer the same palette
# with other colours in the same places (ContourView.compose): the lines,
# the index contours and the triangle, the digits' outline, the reading,
# and standby's outline and index contour. The first four are the wearer's
# choice (the phone's Theme, the editor's style, the watch's menu): the
# colours a topographic map prints its contours in, brown on ground, blue on
# ice, black (here pale grey) on rock, and the green of its woods. The rest
# are Lib.Look's: high visibility in orange, blue and green (Look.BLAZE, ARC,
# VOLT on white) and low light (Look.GLOW on Look.CREAM). The numbers are
# stored on watches, so a new set goes after Rock and takes the next number.
#        name      lines            index contours   outline          reading          standby outline  standby index
SETS = [
    ("Topo", GREY, ACCENT, WHITE, READING, STANDBY_GREY, STANDBY_ACCENT),
    ("Glacier", (98, 108, 116), (86, 168, 224), (228, 236, 242), (134, 142, 148), (142, 150, 156), (50, 100, 134)),
    ("Forest", (102, 110, 98), (120, 184, 92), (232, 238, 226), (138, 144, 134), (146, 152, 140), (72, 110, 55)),
    ("Rock", (108, 108, 108), (196, 194, 188), (244, 244, 240), (140, 140, 140), (150, 150, 150), (112, 111, 108)),
    # Sunlit (the owner, 2026-12-01: "Build it"): the lines in Topo's grey, lit from where the
    # Sun really is (or the Moon), as a map's illuminated contours are. Its second colour is the
    # sunlight's own, for the editor's swatch and the reading's icon; what a line is in the
    # light is lit() below and Light on the watch. The default.
    ("Sunlit", GREY, (217, 150, 51), WHITE, READING, STANDBY_GREY, STANDBY_ACCENT),
]
LIT = 4                     # the set the light colours
DEFAULT_SET = LIT
LOOK_SETS = [
    ("Hi-vis orange", (150, 150, 150), (255, 106, 19), (255, 255, 255), (255, 255, 255), (176, 176, 176), (153, 64, 11)),
    ("Hi-vis blue", (150, 150, 150), (46, 168, 255), (255, 255, 255), (255, 255, 255), (176, 176, 176), (28, 101, 153)),
    ("Hi-vis green", (150, 150, 150), (92, 255, 46), (255, 255, 255), (255, 255, 255), (176, 176, 176), (55, 153, 28)),
    ("Low light", (100, 86, 68), (255, 154, 60), (240, 210, 168), (150, 131, 105), (150, 131, 105), (128, 77, 30)),
]
# The time's colour, apart from the map's set (the owner, 2026-11-26: "we
# need number changing as well"): the set's own first and by default, then
# these, the same as every Terrain face's (designs/gen_terrain.py
# TIME_COLOURS: keep the two the same). The time is the digits' outline, four
# palette entries awake (OUTLINE) and four in standby: a chosen colour takes
# their places at the same strengths, standby's at STANDBY_TIME of it (the
# sets' own standby outline is 0.62 to 0.64 of their awake one), so it costs
# nothing in the download. High visibility and low light keep their own.
TIME_COLOURS = [("Snow", 0xF6F8FC), ("Cream", 0xF2D6AC), ("Lemon", 0xF2E68A), ("Coral", 0xFF8E7A),
                ("Rose", 0xF4A6BC), ("Lilac", 0xC8B6F4), ("Sky", 0x8CCAF2), ("Seafoam", 0x9CE2C8)]
OUTLINE = (1.0, 0.7, 0.45, 0.22)
STANDBY_TIME = 0.63

# Lib.Look's modes in its ORDER, with their numbers (new looks take new numbers)
LOOKS = [("Yours", "Your map colours below", 0), ("Bright", "High visibility, orange", 1),
         ("BrightBlue", "High visibility, blue", 4), ("BrightGreen", "High visibility, green", 5),
         ("Low", "Low light", 2), ("Daily", "A new map each day", 3)]


def fade(k):
    return min(1.0, max(0.25, 1.15 - k / 16))


class Layout:
    """The slots at one width: each glyph's pen x and the baseline, in 4x px."""

    def __init__(self, w):
        self.w = w
        self.W = w * SS
        self.font = ImageFont.truetype(str(DIGITS_TTF), round(self.W * DIGIT_EM))
        asc, desc = self.font.getmetrics()
        self.baseline = DIGIT_MID * self.W + (asc - desc) / 2
        digit = self.font.getlength("0")
        colon = self.font.getlength(":")
        left = self.W / 2 - colon / 2 - 2 * digit
        self.pen = [left, left + digit, left + 2 * digit, left + 2 * digit + colon, left + 3 * digit + colon]
        self._masks = {}

    def glyph(self, slot, ch):
        """The glyph's ink at 4x, a boolean array."""
        key = (slot, ch)
        if key not in self._masks:
            m = Image.new("L", (self.W, self.W), 0)
            ImageDraw.Draw(m).text((self.pen[slot], self.baseline), ch, font=self.font, fill=255, anchor="ls")
            self._masks[key] = np.array(m) > 127
        return self._masks[key]

    def hours(self, s):
        """The hours' ink with the colon: s is "10", or " 9" for 9 alone."""
        g = self.glyph(2, ":").copy()
        for slot, ch in enumerate(s):
            if ch != " ":
                g |= self.glyph(slot, ch)
        return g

    def minutes(self, s):
        g = self.glyph(2, ":").copy()
        for i, ch in enumerate(s):
            g |= self.glyph(3 + i, ch)
        return g


def down(a):
    """A 4x array to 1x by the mean of each 4x4 block."""
    n = a.shape[0] // SS
    return a.reshape(n, SS, n, SS).mean(axis=(1, 3))


def field(mask):
    """Distance from the ink, in 1x px, at 1x."""
    return down(distance_transform_edt(~mask)) / SS


def ring(mask, w, pen):
    """The ink's outline, pen px wide inside its edge, as 1x coverage."""
    inside = distance_transform_edt(mask) / SS            # 4x px from the edge, in 1x px
    on = (inside > 0) & (inside <= pen * w / 454)
    return down(on.astype(float))


def rings(lay, glyphs, pen):
    """The outline of several glyphs ((slot, char) pairs), each cut once;
    with pen None, their whole ink (the time awake: solid digits)."""
    key = ("ring", pen)
    cache = lay._masks.setdefault(key, {})
    out = np.zeros((lay.w, lay.w))
    for g in glyphs:
        if g not in cache:
            cache[g] = down(lay.glyph(*g).astype(float)) if pen is None else ring(lay.glyph(*g), lay.w, pen)
        out = np.maximum(out, cache[g])
    return out


def noise(w):
    out = np.zeros((w, w))
    for seed, cells, amp in NOISE:
        rnd = np.random.default_rng(seed)
        small = Image.fromarray((rnd.random((cells, cells)) * 255).astype(np.uint8))
        out += (np.array(small.resize((w, w), Image.BICUBIC), dtype=float) / 255 - 0.5) * 2 * amp
    return out * w


def disc(w):
    v = np.arange(w) + 0.5
    X, Y = np.meshgrid(v, v)
    return (X - w / 2) ** 2 + (Y - w / 2) ** 2 < (w / 2) ** 2


def smooth(t):
    t = np.clip(t, 0, 1)
    return t * t * (3 - 2 * t)


class Ground:
    """Every hour's and minute's field at one width, and their averages."""

    HOURS = [f"{h:02d}" for h in range(24)]
    SINGLE = [f" {h}" for h in range(1, 10)]
    MINUTES = [f"{m:02d}" for m in range(60)]

    def __init__(self, w, only=None):
        self.w = w
        self.lay = Layout(w)
        self.noise = noise(w)
        self.disc = disc(w)
        hours = self.HOURS + self.SINGLE
        minutes = self.MINUTES
        if only is not None:
            hours, minutes = [h for h in hours if h in only[0]], [m for m in minutes if m in only[1]]
        self.h = {s: field(self.lay.hours(s)) for s in self.HOURS + [h for h in self.SINGLE if h in hours]}
        self.m = {s: field(self.lay.minutes(s)) for s in self.MINUTES}
        self.mean_h = np.mean([self.h[s] for s in self.HOURS], axis=0)
        self.mean_m = np.mean([self.m[s] for s in self.MINUTES], axis=0)
        self.hours_out, self.minutes_out = hours, minutes
        x = np.arange(w) + 0.5
        seam = SEAM * w
        # 0 away from the centre line, 1 at it: the hours' (left) and the minutes' (right)
        self.blend_h = np.broadcast_to(smooth((x - (w / 2 - seam)) / (seam - 0.5)), (w, w))
        self.blend_m = np.broadcast_to(smooth(((w / 2 + seam) - x) / (seam - 0.5)), (w, w))

    def height(self, own, own_mean, blend, other_mean):
        """A half's ground: its own field, blended into its side's average
        at the centre line, with the other side's average beside it."""
        d = np.minimum((1 - blend) * own + blend * own_mean, other_mean)
        return d + self.noise * smooth(d / (NOISE_IN * self.w))

    def hour_ground(self, s):
        return self.height(self.h[s], self.mean_h, self.blend_h, self.mean_m)

    def minute_ground(self, s):
        return self.height(self.m[s], self.mean_m, self.blend_m, self.mean_h)

    def true_ground(self, hs, ms):
        d = np.minimum(self.h[hs], self.m[ms])
        return d + self.noise * smooth(d / (NOISE_IN * self.w))


def lines(d, w, standby=False):
    """The contours of ground d as an RGB float image."""
    img = np.zeros(d.shape + (3,))
    step = STEP * w
    scale = w / 454
    for k in range(1, LEVELS + 1):
        index = k % INDEX == 0
        if standby and k != INDEX:
            continue
        if standby:
            half, color = STANDBY_LINE * scale / 2, STANDBY_ACCENT
        elif index:
            half, color = INDEX_LINE * scale / 2, ACCENT
        else:
            half, color = LINE * scale / 2, tuple(c * fade(k) for c in GREY)
        cov = np.clip(half + 0.5 - np.abs(d - k * step), 0, 1)
        img = np.maximum(img, cov[..., None] * np.array(color, dtype=float))
    return img


def glyphs_of(part, s):
    """The (slot, char) pairs of the hours ("10", " 9") or the minutes, with the colon."""
    first = 0 if part == "h" else 3
    return [(first + i, ch) for i, ch in enumerate(s) if ch != " "] + [(2, ":")]


def picture(g, d, glyphs, standby=False):
    """Lines of ground d, the digits over them (solid awake, after the review
    of 2026-11-29: the outlined digits read as the muddiest time in the
    series; their outline in standby, for the lit share), clipped to the disc."""
    img = lines(d, g.w, standby)
    r = rings(g.lay, glyphs, STANDBY_RING if standby else None)
    color = np.array(STANDBY_GREY if standby else WHITE, dtype=float)
    img = img * (1 - r[..., None]) + r[..., None] * color
    img[~g.disc] = 0
    return img


def to_image(img):
    return Image.fromarray(np.clip(img + 0.5, 0, 255).astype(np.uint8))


def shades(color, levels):
    return [tuple(round(c * s) for c in color) for s in levels]


# The palettes, 16 colours (4 bits a pixel) awake and 8 in standby: black,
# then each ink at the strengths its anti-aliased edges and the fade need.
def awake_palette(colours):
    """A set's awake palette: the same strengths of its own three inks, in the same places."""
    return ([(0, 0, 0)] + shades(colours[1], (1.0, 0.78, 0.6, 0.45, 0.33, 0.23, 0.15)) +
            shades(colours[2], (1.0, 0.7, 0.45, 0.25)) + shades(colours[3], OUTLINE))


def standby_palette(colours):
    return [(0, 0, 0)] + shades(colours[5], OUTLINE) + shades(colours[6], (1.0, 0.6, 0.3))


def rgb(c):
    return ((c >> 16) & 0xFF, (c >> 8) & 0xFF, c & 0xFF)


def with_time(colours, time):
    """A set's colours with the time (its outline, awake and standby) in
    TIME_COLOURS[time - 1], as the watch makes them (Palettes.awakeTime)"""
    if time < 1:
        return colours
    c = rgb(TIME_COLOURS[time - 1][1])
    out = list(colours)
    out[3] = c
    out[5] = tuple(int(v * STANDBY_TIME) for v in c)
    return tuple(out)


AWAKE_PALETTE = awake_palette(SETS[0])
STANDBY_PALETTE = standby_palette(SETS[0])

# The awake layers hold more than those sixteen colours: a pixel of a line
# also says which way its ground faces, one of ASPECTS bearings of 22.5
# degrees (the way downhill, clockwise from north, north up), so the watch
# can light the map from where the Sun is by handing the bitmaps a palette
# and redrawing nothing (Tanaka's illuminated contours; Map's rule on
# Contour's own ground). A class is black; then for each aspect the lines'
# seven strengths (their cover and their fade outward) and, for an index
# contour, how far the pixel's centre is from the line's (BANDS bands of BAND
# px at 454), so a palette can draw it at any width, heavier where it faces
# the light; then the digits' four: COLOURS in all. A set that is not lit
# gives every aspect of a kind the same colour (spread).
ASPECTS = 16
LINE_SHADES = (1.0, 0.78, 0.6, 0.45, 0.33, 0.23, 0.15)
BANDS, BAND = 8, 0.25
KINDS = len(LINE_SHADES) + BANDS
DIGITS_AT = 1 + ASPECTS * KINDS
COLOURS = DIGITS_AT + len(OUTLINE)


def band_cover(half, scale):
    """How much of each band an index contour of this half width (px at 454)
    covers, on a screen `scale` of 454 px wide: its edge is a pixel soft"""
    return [min(1.0, max(0.0, (half - (q + 0.5) * BAND) * scale + 0.5)) for q in range(BANDS)]


def spread(palette, scale=1.0):
    """A set's sixteen colours in the classes' places: the lines' seven as
    they are, the index contours' ink at its own width in every band"""
    index = [tuple(int(c * v + 0.5) for c in palette[8]) for v in band_cover(INDEX_LINE / 2, scale)]
    return [palette[0]] + (list(palette[1:8]) + index) * ASPECTS + list(palette[12:])


def canon_palette():
    """The layers' own colours: Topo's, each class's moved to a colour of its
    own on a 16-bit screen (5, 6 and 5 bits), the nearest not yet taken, so
    that the pictures land class for class in a bitmap of these colours
    (ContourView's second way) and still read as Topo drawn as they are (its
    last)."""
    def wide(code):
        r, g, b = code
        return ((r << 3) | (r >> 2), (g << 2) | (g >> 4), (b << 3) | (b >> 2))
    taken, out = set(), []
    for c in spread(AWAKE_PALETTE):
        r0, g0, b0 = c[0] >> 3, c[1] >> 2, c[2] >> 3
        reach, near = 2, []
        while not near:
            reach += 1
            near = [(r, g, b) for r in range(max(r0 - reach, 0), min(r0 + reach + 1, 32))
                    for g in range(max(g0 - 2 * reach, 0), min(g0 + 2 * reach + 1, 64))
                    for b in range(max(b0 - reach, 0), min(b0 + reach + 1, 32)) if (r, g, b) not in taken]
        code = min(near, key=lambda k: sum((x - y) ** 2 for x, y in zip(wide(k), c)))
        taken.add(code)
        out.append(wide(code))
    assert len(set(out)) == COLOURS and out[0] == (0, 0, 0)
    return out


CANON = canon_palette()


def aspect(d):
    """Which way ground d faces at each pixel: 0 to ASPECTS - 1, the bearing
    downhill in steps of 22.5 degrees clockwise from north"""
    gy, gx = np.gradient(d)
    return (np.round(np.degrees(np.arctan2(gx, -gy)) / (360 / ASPECTS)).astype(int) % ASPECTS).astype(np.uint8)


def awake_classes(g, d, glyphs):
    """A layer awake, as classes: the lines of ground d by their aspect, the
    digits solid over them, clipped to the disc"""
    w = g.w
    step, scale = STEP * w, w / 454
    k = np.clip(np.round(d / step), 1, LEVELS).astype(int)
    dist = np.abs(d - k * step)
    fades = np.array([fade(i) for i in range(LEVELS + 1)])
    strength = np.clip(LINE * scale / 2 + 0.5 - dist, 0, 1) * fades[k]
    shades = np.array(LINE_SHADES)
    kind = np.abs(strength[..., None] - shades).argmin(axis=2)
    band = np.floor(dist / scale / BAND).astype(int)
    index = k % INDEX == 0
    kind = np.where(index, len(LINE_SHADES) + band, kind)
    drawn = np.where(index, band < BANDS, strength >= shades[-1] / 2)
    out = np.where(drawn, 1 + aspect(d).astype(np.int16) * KINDS + kind, 0)
    r = rings(g.lay, glyphs, None)
    digit = np.abs(r[..., None] - np.array(OUTLINE)).argmin(axis=2)
    out = np.where(r >= OUTLINE[-1] / 2, DIGITS_AT + digit, out)
    out[~g.disc] = 0
    return out.astype(np.uint8)


# The light (Light on the watch, the same names and numbers): a slope facing
# it takes its colour and one facing away darkens; unlit, the land is the
# lines' ink at AMBIENT. The Sun lights it while it is above -6 degrees,
# amber by day and orange when low; then the Moon, blue-grey and as strong as
# it is lit; then nothing.
AMBIENT = 0.80
GAIN = 0.60
SHADE = -0.55
KICK, KICK_AT = 0.12, 0.6
DARKEN = 1.2                # how far a slope turned away darkens, of its shade
FLOOR = 0.25
BRIGHTEN = 1.4              # the light's colour on a slope facing it
FINE = 0.85                 # the lines, against the index contours
LIGHT = 0.85                # the land's light, of the Sun's own colour
MOONLIGHT = (0x96, 0xAC, 0xD6)
CAST = 0.5                  # under the Moon the ink is this much its colour, and all of it at full
CORE = 0.85                 # an index contour's half width unlit, px at 454
BOLD = 0.60                 # and its extra half width facing the light square


def light_of(sun_alt, sun_az, moon=None):
    """(bearing, strength, colour, cast) of what lights the land, or None;
    moon is (alt, az, lit share) when it is up"""
    if sun_alt is None:
        return None
    if sun_alt > -6.0:
        k = min(1.0, max(0.0, (sun_alt + 6.0) / 18.0))
        up = max(sun_alt, 0.0)
        sun = (255, 176, 60) if sun_alt > 12.0 else (255, int(96 + 80 * up / 12.0), 40)
        return sun_az, 0.25 + 0.75 * k, tuple(int(v * LIGHT) for v in sun), 0.0
    if moon is not None and moon[0] > 0.0:
        return moon[1], 0.15 + 0.45 * moon[2], tuple(int(v * LIGHT) for v in MOONLIGHT), CAST + (1.0 - CAST) * moon[2]
    return None


def lit_palette(colours, lit, scale=1.0):
    """The Sunlit set's classes in this light (`lit` from light_of), on a
    screen `scale` of 454 px wide"""
    import math
    ink = colours[1]
    bearing, s, col, cast = lit if lit is not None else (0.0, 0.0, (0, 0, 0), 0.0)
    if cast > 0.0:
        ink = tuple(int(a * (1 - cast) + b * cast) for a, b in zip(ink, MOONLIGHT))
    out = [(0, 0, 0)]
    for k in range(ASPECTS):
        fac = math.cos(math.radians(k * 360.0 / ASPECTS - bearing))
        d = s * (GAIN * max(fac, SHADE) + (KICK if fac > KICK_AT else 0.0))
        base = max(AMBIENT + DARKEN * min(d, 0.0), FLOOR)
        up = BRIGHTEN * max(d, 0.0)
        c = [min(i * base + l * up, 255.0) for i, l in zip(ink, col)]
        out += [tuple(int(v * FINE * sh) for v in c) for sh in LINE_SHADES]
        out += [tuple(int(v * sh) for v in c) for sh in band_cover(CORE + BOLD * s * max(fac, 0.0), scale)]
    return out + shades(colours[3], OUTLINE)


def quantize(img, palette):
    pal = Image.new("P", (1, 1))
    flat = [c for rgb in palette for c in rgb]
    pal.putpalette(flat + flat[:3] * (256 - len(palette)))
    return to_image(img).quantize(palette=pal, dither=Image.Dither.NONE)


def lit(p):
    """Lit pixels: any channel over 8, as preview_contour.py counts them."""
    return int((np.array(p.convert("RGB")).max(axis=2) > 8).sum())


def layers(w):
    """Every layer at width w: {name: (awake, standby)}, each a paletted half."""
    g = Ground(w)
    half = w // 2
    out = {}
    for s in g.HOURS + g.SINGLE:
        if s not in g.h:
            g.h[s] = field(g.lay.hours(s))
        d = g.hour_ground(s)
        gl = glyphs_of("h", s)
        out["h" + s.strip()] = (strip_image(awake_classes(g, d, gl)[:, :half], CANON),
                                quantize(picture(g, d, gl, True)[:, :half], STANDBY_PALETTE))
    for s in g.MINUTES:
        d = g.minute_ground(s)
        gl = glyphs_of("m", s)
        out["m" + s] = (strip_image(awake_classes(g, d, gl)[:, half:], CANON),
                        quantize(picture(g, d, gl, True)[:, half:], STANDBY_PALETTE))
    return out


def rows(images):
    """The first and last row anything is drawn on, over all the images."""
    top, bottom = None, None
    for p in images:
        used = np.nonzero(np.array(p).any(axis=1))[0]
        if used.size:
            top = used[0] if top is None else min(top, used[0])
            bottom = used[-1] if bottom is None else max(bottom, used[-1])
    return int(top), int(bottom) + 1


def common(stack):
    """What most of a stack of layers have at each pixel, as palette
    indices; black wherever any of them is black, so that a patch only ever
    adds ink and needs no black of its own."""
    counts = np.stack([(stack == c).sum(axis=0) for c in range(int(stack.max()) + 1)])
    m = counts.argmax(axis=0)
    m[(stack == 0).any(axis=0)] = 0
    return m.astype(np.uint8)


def join(tens, units, cut):
    """The two strips side by side: black left of the cut without a tens strip."""
    left = tens if tens is not None else np.zeros((units.shape[0], cut), dtype=np.uint8)
    return np.concatenate([left, units], axis=1)


def split(side):
    """One side's layers ({name: [awake, standby]} as palette indices) as
    strips and patches. Left of a cut a layer is mostly its tens digit's
    ground, whatever the units, and right of it its units digit's, so each
    tens digit keeps one strip left of the cut, each units digit one right of
    it, and a layer only the pixels the two strips get wrong: its patch
    (-1 where the strips are right). An hour alone ("9") has no tens strip.
    The cut is where the patches come out smallest, awake and standby
    together. Returns the cut, {digit: [awake, standby]} for the tens and
    for the units, and {name: [awake, standby]} for the patches."""
    by_tens, by_units = {}, {}
    for name in side:
        digits = name[1:]
        if len(digits) == 2:
            by_tens.setdefault(digits[0], []).append(name)
        by_units.setdefault(digits[-1], []).append(name)
    tens = {t: [common(np.stack([side[n][s] for n in ns])) for s in (0, 1)] for t, ns in by_tens.items()}
    units = {u: [common(np.stack([side[n][s] for n in ns])) for s in (0, 1)] for u, ns in by_units.items()}
    half = next(iter(side.values()))[0].shape[1]
    wrong_t, wrong_u = np.zeros(half), np.zeros(half)
    for name, pair in side.items():
        digits = name[1:]
        for s in (0, 1):
            left = tens[digits[0]][s] if len(digits) == 2 else np.zeros_like(pair[s])
            wrong_t += (pair[s] != left).sum(axis=0)
            wrong_u += (pair[s] != units[digits[-1]][s]).sum(axis=0)
    cut = int(np.argmin([wrong_t[:b].sum() + wrong_u[b:].sum() for b in range(half + 1)]))
    patches = {}
    for name, pair in side.items():
        digits = name[1:]
        patches[name] = []
        for s in (0, 1):
            under = join(tens[digits[0]][s][:, :cut] if len(digits) == 2 else None, units[digits[-1]][s][:, cut:], cut)
            patch = np.where(pair[s] != under, pair[s].astype(np.int16), -1)
            assert not (patch == 0).any()
            patches[name].append(patch)
    return (cut, {t: [a[:, :cut] for a in pair] for t, pair in tens.items()},
            {u: [a[:, cut:] for a in pair] for u, pair in units.items()}, patches)


def strip_image(idx, palette):
    p = Image.fromarray(np.ascontiguousarray(idx), "P")
    p.putpalette([c for rgb in palette for c in rgb])
    return p


def patch_at(offsets, name, standby):
    """Where a half's patch goes, from the half's corner: the offsets are x
    and y for the hours, an hour alone and the minutes, awake then standby."""
    at = (6 if standby else 0) + (4 if name[0] == "m" else 2 if len(name) == 2 else 0)
    return offsets[at], offsets[at + 1]


def compose(folder, prefix, name, cut, at):
    """A half as the watch draws it, from the files: the tens strip, the
    units strip, the patch over them at `at` (preview_contour.py does the same)."""
    part, digits = name[0], name[1:]
    units = Image.open(folder / f"{prefix}{part}u{digits[-1]}.png").convert("RGB")
    img = Image.new("RGB", (cut + units.width, units.height), (0, 0, 0))
    if len(digits) == 2:
        img.paste(Image.open(folder / f"{prefix}{part}t{digits[0]}.png").convert("RGB"), (0, 0))
    img.paste(units, (cut, 0))
    patch = Image.open(folder / f"{prefix}{name}.png").convert("RGBA")
    img.paste(patch, at, patch)
    return img


def hexes(palette):
    if len(palette) > 16:           # the classes: eight to a line
        return "".join(("\n            " if i % 8 == 0 else "") + f"<color>{r:02X}{g:02X}{b:02X}</color>" for i, (r, g, b) in enumerate(palette))
    return "".join(f"\n            <color>{r:02X}{g:02X}{b:02X}</color>" for r, g, b in palette)


def write(w, out):
    """Write a width's layers as strips and patches; returns the rows they
    cover, the hours' and the minutes' cut, and where the patches go (patch_at)."""
    folder = APP / f"resources-round-{w}x{w}" / "drawables"
    folder.mkdir(parents=True, exist_ok=True)
    for old in folder.glob("*.png"):
        old.unlink()
    top, bottom = rows([p for pair in out.values() for p in pair])
    palettes = (CANON, STANDBY_PALETTE)
    entries = []
    cuts = []
    offsets = [0] * 12

    def add(name, img, palette, clear):
        img.save(folder / f"{name}.png", optimize=True)
        attr = "" if clear else ' disableTransparency="true"'
        entries.append(f'    <bitmap id="{name.upper()}" filename="{name}.png" dithering="none" compress="true">\n'
                       f'        <palette{attr}>{hexes(palette[1:] if clear else palette)}\n'
                       f'        </palette>\n    </bitmap>')

    for part in "hm":
        side = {n: [np.array(p)[top:bottom] for p in pair] for n, pair in out.items() if n[0] == part}
        cut, tens, units, patches = split(side)
        cuts.append(cut)
        for s, prefix in enumerate(("", "s")):
            for t, pair in tens.items():
                add(f"{prefix}{part}t{t}", strip_image(pair[s], palettes[s]), palettes[s], False)
            for u, pair in units.items():
                add(f"{prefix}{part}u{u}", strip_image(pair[s], palettes[s]), palettes[s], False)
            # a kind's patches are cut to the one box that holds them all
            for alone in ((False, True) if part == "h" else (False,)):
                kind = {n: pair[s] for n, pair in patches.items() if (len(n) == 2) == alone}
                used = np.any([p >= 0 for p in kind.values()], axis=0)
                ys, xs = np.nonzero(used.any(axis=1))[0], np.nonzero(used.any(axis=0))[0]
                x0, y0, x1, y1 = (int(xs[0]), int(ys[0]), int(xs[-1]) + 1, int(ys[-1]) + 1) if ys.size else (0, 0, 1, 1)
                at = s * 6 + (2 if alone else 0 if part == "h" else 4)
                offsets[at:at + 2] = [x0, y0]
                # opaque: the half's own pixels across the whole box. A
                # clear pixel is palette index 0, and the fēnix 8 writes it
                # as black when the patch is drawn into a paletted buffer (a
                # set other than Topo: black bars across the map, 2026-11-30)
                # where the simulator skips it
                for name in kind:
                    add(prefix + name, strip_image(side[name][s][y0:y1, x0:x1], palettes[s]), palettes[s], False)
        # what the watch will draw, from the files, is the layer to the pixel
        for name, pair in side.items():
            for s, prefix in enumerate(("", "s")):
                want = np.array(palettes[s], dtype=np.uint8)[pair[s]]
                got = np.array(compose(folder, prefix, name, cut, patch_at(offsets, name, s == 1)))
                assert (want == got).all(), f"{w}: {prefix}{name} does not come back from its strips and patch"
    (folder / "drawables.xml").write_text(
        '<drawables xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" '
        'xsi:noNamespaceSchemaLocation="https://developer.garmin.com/downloads/connect-iq/resources.xsd">\n'
        f'    <!-- Generated by designs/gen_contour.py; regenerate, don\'t edit. The contour map\'s halves at {w} px,\n'
        f'         rows {top} to {bottom}: the hours\' (h) left of the centre line, the minutes\' (m) right of it,\n'
        f'         awake and in standby (s). A half is a strip for its tens digit (t) left of its cut (the hours\'\n'
        f'         cut at {cuts[0]}, the minutes\' cut at {cuts[1]}), a strip for its units digit (u) right of it, and\n'
        '         over them the half\'s own patch (h10, m37), opaque (a clear pixel is drawn black into a paletted\n'
        '         buffer on the watch), cut to the box that holds every pixel the strips get wrong for its kind (x and y from the half\'s corner, for the\n'
        f'         hours, an hour alone and the minutes, awake then standby: patches at {" ".join(str(v) for v in offsets)}).\n'
        f'         Palettes of {COLOURS} classes (an aspect and a strength each: gen_contour.py) and 8 colours; compressed in the PRG\n'
        '         (png packing is not on the Forerunner 165 or 70). -->\n' + "\n".join(entries) + "\n</drawables>\n")
    return top, bottom, cuts[0], cuts[1], offsets


def ids(names):
    return ", ".join(f"Rez.Drawables.{n.upper()}" for n in names)


def pick(var, names, first=0, indent="        "):
    """A switch on `var` (first, first + 1, ...) returning the picture of that
    name: one resource looked up, where an array of them all was made and
    every name in it looked up (a module's member each, some 80 us on the
    watch: the minutes' patches were 60 a minute, 2026-12-10)"""
    lines = [f"{indent}switch ({var}) {{"]
    for i, n in enumerate(names):
        lines.append(f"{indent}    case {first + i}: return Rez.Drawables.{n.upper()};")
    lines.append(f"{indent}}}")
    lines.append(f"{indent}return Rez.Drawables.{names[0].upper()};")
    return "\n".join(lines)


def picks(var, awake, standby, first=0):
    """pick() for standby's pictures, then the awake ones'"""
    return (f"        if (standby) {{\n{pick(var, standby, first, '            ')}\n        }}\n"
            f"{pick(var, awake, first)}")


def write_layers(crops):
    hours = [f"h{h:02d}" for h in range(24)]
    single = [f"h{h}" for h in range(1, 10)]
    minutes = [f"m{m:02d}" for m in range(60)]
    widths = sorted(crops)
    offsets_rows = ",\n".join("            [" + ", ".join(str(v) for v in crops[w][4]) + "] as Array<Number>" for w in widths)
    src = f"""import Toybox.Lang;
import Toybox.WatchUi;

// Generated by designs/gen_contour.py; regenerate, don't edit.
// The contour map's layers: each hour's half (left of the centre line) and
// each minute's (right of it), awake and in standby, cropped to the rows
// anything is drawn on. A half is three bitmaps: a strip for its tens digit
// left of its cut, a strip for its units digit right of it, and over them
// the half's own patch, the half's pixels across the box that holds every
// pixel the strips get wrong for its kind.
module Layers {{

    // The widths; the row each one's layers start on; and where the hours'
    // and the minutes' halves are cut, from the half's left edge
    const WIDTHS = [{", ".join(str(w) for w in widths)}] as Array<Number>;
    const TOPS = [{", ".join(str(crops[w][0]) for w in widths)}] as Array<Number>;
    const HOUR_CUTS = [{", ".join(str(crops[w][2]) for w in widths)}] as Array<Number>;
    const MINUTE_CUTS = [{", ".join(str(crops[w][3]) for w in widths)}] as Array<Number>;

    // Where a width's patches go, x and y from their half's corner: the
    // hours', an hour alone's and the minutes', awake and then standby
    function offsets(w as Number) as Array<Number> {{
        var all = [
{offsets_rows}
        ] as Array<Array<Number>>;
        return all[at(w)];
    }}

    function top(w as Number) as Number {{
        return TOPS[at(w)];
    }}

    function hourCut(w as Number) as Number {{
        return HOUR_CUTS[at(w)];
    }}

    function minuteCut(w as Number) as Number {{
        return MINUTE_CUTS[at(w)];
    }}

    // The width's place in the tables (the first for a width not made)
    function at(w as Number) as Number {{
        var i = WIDTHS.indexOf(w);
        return (i < 0) ? 0 : i;
    }}

    // The hours' tens strip, 0 to 2
    function hourTens(t as Number, standby as Boolean) as ResourceId {{
{picks("t", [f"ht{t}" for t in range(3)], [f"sht{t}" for t in range(3)])}
    }}

    // The hours' units strip, 0 to 9
    function hourUnits(u as Number, standby as Boolean) as ResourceId {{
{picks("u", [f"hu{u}" for u in range(10)], [f"shu{u}" for u in range(10)])}
    }}

    // The hours' patch: 0 to 23 with a leading zero, or 1 to 9 alone
    function hourPatch(h as Number, alone as Boolean, standby as Boolean) as ResourceId {{
        if (alone) {{
    {picks("h", single, ["s" + n for n in single], 1).replace(chr(10), chr(10) + "    ")}
        }}
{picks("h", hours, ["s" + n for n in hours])}
    }}

    // The minutes' tens strip, 0 to 5
    function minuteTens(t as Number, standby as Boolean) as ResourceId {{
{picks("t", [f"mt{t}" for t in range(6)], [f"smt{t}" for t in range(6)])}
    }}

    // The minutes' units strip, 0 to 9
    function minuteUnits(u as Number, standby as Boolean) as ResourceId {{
{picks("u", [f"mu{u}" for u in range(10)], [f"smu{u}" for u in range(10)])}
    }}

    // The minutes' patch, 0 to 59
    function minutePatch(m as Number, standby as Boolean) as ResourceId {{
{picks("m", minutes, ["s" + n for n in minutes])}
    }}
}}
"""
    (APP / "source").mkdir(parents=True, exist_ok=True)
    (APP / "source" / "Layers.mc").write_text(src)


HEAD = ('<{0} xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" '
        'xsi:noNamespaceSchemaLocation="https://developer.garmin.com/downloads/connect-iq/resources.xsd">\n')
NOTE = "    <!-- Generated by designs/gen_contour.py; regenerate, don't edit. -->\n"


def key(s):
    return "".join(w.capitalize() for w in s.replace("-", " ").split())


def hx(rgb):
    return "0x{:02X}{:02X}{:02X}".format(*rgb)


def write_settings(first_set=DEFAULT_SET, first_look=0, first_time=0):
    """The settings, from the one description above (SETS, LOOKS): the phone
    app's list (resources/settings), the fēnix 8's watch face editor
    (resources/configs/watchface.xml), the menu on the watch
    (source/Choices.mc, read by Lib.WatchMenu), their strings, and the
    palettes the face draws them in (source/Palettes.mc). The defaults are
    Sunlit in the wearer's own look; another set or look as the default is
    for a capture only (--set, --look)."""
    res = APP / "resources"
    names = [s[0] for s in SETS]

    cfg = HEAD.format("resources") + NOTE
    cfg += """    <!-- The fēnix 8's own watch face editor (Watch Face > Contour > Customize), which previews
         each change live. The style is the map's colours: the same choice as Theme in the phone
         app's settings (resources/settings) and in the menu on the watch (Choices). The map is
         bitmaps in fixed palettes, so the editor offers the sets and no free colours. Theme.chosen
         takes whichever was changed last. -->
    <watchface-config>
        <styles>
"""
    for i, n in enumerate(names):
        cfg += f'            <style id="{i}" label="@Strings.Theme{key(n)}"{" default=\"true\"" if i == first_set else ""}/>\n'
    cfg += "        </styles>\n"
    cfg += ("        <!-- The accent colour is the time's colour: the set's own (this swatch is Topo's\n"
            "             outline), or one of TIME_COLOURS; the same as Time colour in the phone app and\n"
            "             the menu on the watch. Each choice wins where it was changed last, apart from\n"
            "             the set's (Theme). -->\n        <accentColors>\n")
    cfg += f'            <color label="@Strings.TimeOwn" default="true">{hx(SETS[0][3])}</color>\n'
    cfg += "".join(f'            <color label="@Strings.Time{n}">0x{c:06X}</color>\n' for n, c in TIME_COLOURS)
    cfg += "        </accentColors>\n    </watchface-config>\n</resources>\n"
    (res / "configs").mkdir(parents=True, exist_ok=True)
    (res / "configs/watchface.xml").write_text(cfg)

    p = HEAD.format("properties") + NOTE
    p += f"    <!-- Lib.Look: {', '.join(f'{i} {n}' for _, n, i in sorted(LOOKS, key=lambda look: look[2]))} -->\n"
    p += f'    <property id="Look" type="number">{first_look}</property>\n'
    p += f"    <!-- The map's colours (Palettes): {', '.join(f'{i} {n}' for i, n in enumerate(names))} -->\n"
    p += f'    <property id="Theme" type="number">{first_set}</property>\n'
    p += f"    <!-- The time's colour: 0 the set's own, {', '.join(f'{i + 1} {n}' for i, (n, _) in enumerate(TIME_COLOURS))} -->\n"
    p += f'    <property id="TimeColour" type="number">{first_time}</property>\n</properties>\n'
    (res / "settings").mkdir(parents=True, exist_ok=True)
    (res / "settings/properties.xml").write_text(p)

    s = HEAD.format("settings") + NOTE
    s += '    <setting propertyKey="@Properties.Look" title="@Strings.LookTitle" prompt="@Strings.LookPrompt">\n'
    s += '        <settingConfig type="list">\n'
    s += "".join(f'            <listEntry value="{i}">@Strings.Look{k}</listEntry>\n' for k, _, i in LOOKS)
    s += "        </settingConfig>\n    </setting>\n"
    s += '    <setting propertyKey="@Properties.Theme" title="@Strings.ThemeTitle">\n        <settingConfig type="list">\n'
    s += "".join(f'            <listEntry value="{i}">@Strings.Theme{key(n)}</listEntry>\n' for i, n in enumerate(names))
    s += "        </settingConfig>\n    </setting>\n"
    s += '    <setting propertyKey="@Properties.TimeColour" title="@Strings.TimeColourTitle" prompt="@Strings.TimeColourPrompt">\n'
    s += '        <settingConfig type="list">\n            <listEntry value="0">@Strings.TimeOwn</listEntry>\n'
    s += "".join(f'            <listEntry value="{i + 1}">@Strings.Time{n}</listEntry>\n' for i, (n, _) in enumerate(TIME_COLOURS))
    s += "        </settingConfig>\n    </setting>\n</settings>\n"
    (res / "settings/settings.xml").write_text(s)

    st = HEAD.format("strings") + NOTE
    st += '    <string id="AppName">Contour</string>\n'
    st += '    <string id="LookTitle">Look</string>\n'
    st += ('    <string id="LookPrompt">Or press and hold the face on the watch to step through the looks. The map '
           'colours below can also be chosen in the watch face editor on the watch.</string>\n')
    st += "".join(f'    <string id="Look{k}">{n}</string>\n' for k, n, _ in LOOKS)
    st += '    <string id="ThemeTitle">Map colours</string>\n'
    st += "".join(f'    <string id="Theme{key(n)}">{n}</string>\n' for n in names)
    st += '    <string id="TimeColourTitle">Time colour</string>\n'
    st += ('    <string id="TimeColourPrompt">The colour of the time, whichever map colours are chosen. It can also be '
           'chosen in the watch face editor on the watch.</string>\n')
    st += '    <string id="TimeOwn">The set\'s own</string>\n'
    st += "".join(f'    <string id="Time{n}">{n}</string>\n' for n, _ in TIME_COLOURS)
    st += "</strings>\n"
    (res / "strings").mkdir(parents=True, exist_ok=True)
    (res / "strings/strings.xml").write_text(st)

    ids = lambda ks: ", ".join(f"Rez.Strings.{k}" for k in ks)                      # noqa: E731
    (APP / "source" / "Choices.mc").write_text(f"""// Generated by designs/gen_contour.py; regenerate, don't edit.
import Toybox.Lang;
import Toybox.WatchUi;

// Contour's settings on the watch (Lib.WatchMenu, from getSettingsView):
// the phone app's list, the same choices, writing the same properties
module Choices {{

    function entries() as Array<Lib.WatchMenu.Entry> {{
        return [
            [load(Rez.Strings.LookTitle), null, strings([{ids("Look" + k for k, _, _ in LOOKS)}] as Array<ResourceId>),
             [{", ".join(str(i) for _, _, i in LOOKS)}] as Array<Number>],
            [load(Rez.Strings.ThemeTitle), "Theme", strings([{ids("Theme" + key(n) for n in names)}] as Array<ResourceId>),
             [{", ".join(str(i) for i in range(len(names)))}] as Array<Number>],
            [load(Rez.Strings.TimeColourTitle), "TimeColour", strings([{ids(["TimeOwn"] + ["Time" + n for n, _ in TIME_COLOURS])}] as Array<ResourceId>),
             [{", ".join(str(i) for i in range(len(TIME_COLOURS) + 1))}] as Array<Number>]
        ] as Array<Lib.WatchMenu.Entry>;
    }}

    function load(id as ResourceId) as String {{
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
""")

    every = SETS + LOOK_SETS
    row = lambda pal: "[" + ", ".join(hx(c) for c in pal) + "] as Array<Number>"   # noqa: E731
    table = lambda make: ",\n".join(f"            {row(make(s))}" for s in every)   # noqa: E731
    (APP / "source" / "Palettes.mc").write_text(f"""// Generated by designs/gen_contour.py; regenerate, don't edit.
import Toybox.Lang;

// The map's colours. A set is sixteen colours: black, seven strengths of
// the lines' ink, four of the index contours' (the first is its ink), four
// of the digits'; in standby black, four of the outline and three of the
// index contour. The layers awake are bitmaps of COLOURS classes of pixel
// (designs/gen_contour.py: an aspect and a strength each), and spread()
// puts a set's colours in the classes' places; LIT is the set the light
// colours instead (Light). 0 to {len(SETS) - 1} are the sets to choose
// from ({", ".join(names)}); {len(SETS)} to {len(every) - 1} are Lib.Look's ({", ".join(s[0] for s in LOOK_SETS)}).
module Palettes {{

    const SETS = {len(SETS)};
    const LIT = {LIT};

    // The classes: black, then for each of ASPECTS bearings (22.5 degrees
    // apart, the way the ground faces) the lines' LINES strengths and an
    // index contour's BANDS bands (each BAND px at 454 further from the
    // line's centre), then the digits' four
    const ASPECTS = {ASPECTS};
    const LINES = {len(LINE_SHADES)};
    const BANDS = {BANDS};
    const BAND = {BAND};
    const KINDS = {KINDS};
    const DIGITS_AT = {DIGITS_AT};
    const COLOURS = {COLOURS};
    const STANDBY_COLOURS = {len(STANDBY_PALETTE)};
    const INDEX_HALF = {INDEX_LINE / 2};      // an index contour's half width, px at 454

    // How much of band q an index contour of this half width (px at 454)
    // covers on a screen `scale` of 454 px wide: its edge is a pixel soft
    function cover(half as Float, q as Number, scale as Float) as Float {{
        var v = (half - (q + 0.5) * BAND) * scale + 0.5;
        return (v < 0.0) ? 0.0 : ((v > 1.0) ? 1.0 : v);
    }}

    // A set's sixteen colours in the classes' places
    function spread(palette as Array<Number>, scale as Float) as Array<Number> {{
        var out = new Array<Number>[COLOURS];
        out[0] = palette[0];
        var ink = palette[1 + LINES];
        var bands = new Array<Number>[BANDS];
        for (var q = 0; q < BANDS; q++) {{
            var v = cover(INDEX_HALF, q, scale);
            bands[q] = ((((ink >> 16) & 0xFF) * v + 0.5).toNumber() << 16) | ((((ink >> 8) & 0xFF) * v + 0.5).toNumber() << 8)
                       | ((ink & 0xFF) * v + 0.5).toNumber();
        }}
        var j = 1;
        for (var a = 0; a < ASPECTS; a++) {{
            for (var i = 0; i < LINES; i++) {{
                out[j] = palette[1 + i];
                j++;
            }}
            for (var q = 0; q < BANDS; q++) {{
                out[j] = bands[q];
                j++;
            }}
        }}
        for (var i = 0; i < OUTLINE.size(); i++) {{
            out[j + i] = palette[AWAKE_AT + i];
        }}
        return out;
    }}

    // The layers' own colours, a class each: Topo's, each moved to a colour
    // of its own on a 16-bit screen, so the pictures land class for class
    // in a bitmap of these
    function canon() as Array<Number> {{
        return [{", ".join(hx(c) for c in CANON)}] as Array<Number>;
    }}
    const NAMES = [{", ".join(f'"{n.upper()}"' for n in names)}] as Array<String>;

    // The spot height's number, and its triangle (the index contours' ink)
    const READING = [{", ".join(hx(s[4]) for s in every)}] as Array<Number>;
    const ACCENT = [{", ".join(hx(s[2]) for s in every)}] as Array<Number>;

    function awake(set as Number) as Array<Number> {{
        var all = [
{table(awake_palette)}
        ] as Array<Array<Number>>;
        return all[set];
    }}

    function standby(set as Number) as Array<Number> {{
        var all = [
{table(standby_palette)}
        ] as Array<Array<Number>>;
        return all[set];
    }}

    // The time's colour, apart from the set: the set's own (0), or one of
    // these (1 on); the editor offers the set's own as TIME_OWN (Topo's
    // outline), which no colour here is. It takes the outline's four places,
    // awake at OUTLINE's strengths and in standby at STANDBY_TIME of them.
    const TIME_OWN = {hx(SETS[0][3])};
    const TIME_COLOURS = [{", ".join(f"0x{c:06X}" for _, c in TIME_COLOURS)}] as Array<Number>;
    const TIME_NAMES = [{", ".join(f'"{n.upper()}"' for n, _ in TIME_COLOURS)}] as Array<String>;
    const OUTLINE = [{", ".join(str(v) for v in OUTLINE)}] as Array<Float>;
    const STANDBY_TIME = {STANDBY_TIME};
    const AWAKE_AT = {1 + 7 + 4};     // the outline's first place awake
    const STANDBY_AT = 1;     // and in standby

    // A set's palette with the time in TIME_COLOURS[time - 1] (time 0: the set's own)
    function awakeTime(set as Number, time as Number) as Array<Number> {{
        return timed(awake(set), AWAKE_AT, time, 1.0);
    }}

    function standbyTime(set as Number, time as Number) as Array<Number> {{
        return timed(standby(set), STANDBY_AT, time, STANDBY_TIME);
    }}

    function timed(palette as Array<Number>, at as Number, time as Number, f as Float) as Array<Number> {{
        if (time < 1 || time > TIME_COLOURS.size()) {{
            return palette;
        }}
        var c = TIME_COLOURS[time - 1];
        var r = (((c >> 16) & 0xFF) * f).toNumber();
        var g = (((c >> 8) & 0xFF) * f).toNumber();
        var b = ((c & 0xFF) * f).toNumber();
        for (var i = 0; i < OUTLINE.size(); i++) {{
            var k = OUTLINE[i];
            palette[at + i] = ((r * k + 0.5).toNumber() << 16) | ((g * k + 0.5).toNumber() << 8) | (b * k + 0.5).toNumber();
        }}
        return palette;
    }}
}}
""")
    print(f"settings: {len(SETS)} sets ({', '.join(names)}), {len(LOOKS)} looks")


def seam(w=454):
    """How far the two halves' ground is from the true ground, every time."""
    g = Ground(w)
    half = w // 2
    lim = LEVELS * STEP * w
    worst = []
    for hs in g.HOURS:
        left = g.hour_ground(hs)[:, :half]
        for ms in g.MINUTES:
            true = g.true_ground(hs, ms)
            err = np.abs(np.concatenate([left, g.minute_ground(ms)[:, half:]], axis=1) - true)
            worst.append((float(err[g.disc & (true < lim)].max()), f"{hs}:{ms}"))
    worst.sort()
    print(f"{w} px, the worst point of each time against the true ground: median {np.median([e for e, _ in worst]):.1f} px, "
          f"worst {worst[-1][0]:.1f} px at {worst[-1][1]}; the lines are {STEP * w:.1f} px apart")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--width", type=int, action="append", help="only this width (repeatable); Layers.mc is left alone")
    ap.add_argument("--seam", action="store_true", help="compare the halves with the true ground, and write nothing")
    ap.add_argument("--settings", action="store_true",
                    help="only the settings, the menu and the palettes (no numpy or scipy needed)")
    ap.add_argument("--set", type=int, default=DEFAULT_SET, help="with --settings, for a capture: this set (0 to 4) as the default; "
                    "regenerate without it afterwards")
    ap.add_argument("--look", type=int, default=0, help="likewise this look (Lib.Look's number) as the default")
    ap.add_argument("--time", type=int, default=0, help="likewise this time colour (1 on, TIME_COLOURS) as the default")
    args = ap.parse_args()
    if args.seam:
        seam()
        return
    if not args.width:
        write_settings(args.set, args.look, args.time)
    if args.settings:
        return
    widths = args.width or WIDTHS
    crops = {}
    for w in widths:
        out = layers(w)
        crops[w] = write(w, out)
        disc_px = disc(w).sum()
        worst_h = max(lit(out[n][1]) for n in out if n.startswith("h"))
        worst_m = max(lit(out[n][1]) for n in out if n.startswith("m"))
        sample = lit(out["h10"][1]) + lit(out["m37"][1])
        size = sum(p.stat().st_size for p in (APP / f"resources-round-{w}x{w}" / "drawables").glob("*.png"))
        print(f"{w}: rows {crops[w][0]}-{crops[w][1]}; standby lit {sample / disc_px:.1%} at 10:37, "
              f"at most {(worst_h + worst_m) / disc_px:.1%}; PNGs {size / 1024:.0f} KB")
    if not args.width:
        write_layers(crops)


if __name__ == "__main__":
    sys.exit(main())

