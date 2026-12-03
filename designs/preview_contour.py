#!/usr/bin/env python3
"""Render the Contour face (design #45) with sample readings: what
ContourView draws, from the same layers (designs/gen_contour.py writes them
into apps/contour/resources-round-*/drawables) and the same fractions of the
width.

    tools/venv/bin/python -I designs/preview_contour.py out.png [w=454] [time=10:37] [date=2026-12-15] [place=39.1,-77.6,-5]
                              [noloc] [h24] [standby] [x2] [set=0..8 | set=topo|glacier|forest|rock|sunlit] [title=GLACIER]
                              [ink=0..8] [left=..] [right=..] [line=sun|steps|..|none]
    tools/venv/bin/python -I designs/preview_contour.py --sheet out.png    every state, and 466, 416, 390 and 360 px
    tools/venv/bin/python -I designs/preview_contour.py --sets out.png     every colour set and look, awake and standby
    tools/venv/bin/python -I designs/preview_contour.py --check            standby's lit share at every size, in every set

The time is high ground on a topographic map: contour lines round the
digits, the digits solid on the summit. Sunlit (the set it begins with)
lights the map from where the Sun is that minute at that place, or the Moon
by night (gen_contour.light_of and lit_palette, Light on the watch), with
the Sun or the Moon on the rim at its bearing; the other sets are every
fifth line an index contour in the set's accent. The Sun's count is a label
in the map's head, the lines broken round it; two readings stand under the
map, and a third other than the Sun is the line under them. Standby: the
digits' outline and the first index contour, shifted each minute.

The layers awake are classes of pixel (an aspect and a strength), and a set
or a light is the classes' colours, as the watch hands a palette to the
bitmaps. title= puts a look's name at the map's foot, as after a hold.

The words are sized by the em as Lib.Ink.font sizes it (pitfalls: vector
font sizes are heights) and centred on their capitals' ink.
"""
import math
import re
import sys
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFont

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))                                   # run with -I
sys.path.insert(0, str(HERE / "terrain"))
import gen_contour as gen                                       # noqa: E402
import preview_ridge as pr                                      # noqa: E402  (the words' helpers and the sample readings)
import sky                                                      # noqa: E402

APP = HERE.parent / "apps" / "contour"
FONTS = Path.home() / "Library/Application Support/Garmin/ConnectIQ/Fonts"
SS = 4

# ContourView's constants, the same names
READ_Y = 0.800          # the reading's digits' ink centre
READ_EM = 0.050         # Roboto Condensed Regular
READ_TRACK = 0.006
CLEAR_X = 0.016         # the lines broken round the label, beyond its ink
CLEAR_Y = 0.012
SHIFT = 0.005           # standby's minute shift, a step
RIM = 0.474             # Sunlit: the Sun's (or the Moon's) dot on the rim at its bearing
BODY_R, BODY_EDGE, BODY_CLEAR = 0.019, 0.0066, 0.012   # the last: how near a third reading's line the dot may come
COUNT_Y, COUNT_EM = 0.150, 0.058     # the Sun's count in the map's head
ROW_Y = 0.870           # the readings' row while the Sun's count is in the map's head (Extras.ROW_Y)
MOON = (0xD6, 0xDC, 0xE8)
HOME = (39.1, -77.6, -5)
DAY = (2026, 12, 15)
EVERY = gen.SETS + gen.LOOK_SETS      # Palettes' order: the sets to choose from, then the looks'
# The digits' ink in Roboto Condensed, thousandths of an em above the baseline (Lib.Ink)
INK_TOP, INK_BOTTOM = 721, -10
SAMPLE = "10:37"


def sky_at(hm, date=DAY, place=HOME):
    """The Sun now (sky.now), the moment, and what lights the map
    (gen_contour.light_of) with the body's own colour or None"""
    lat, lon, zone = place
    h, m = (int(v) for v in hm.split(":"))
    day = sky.unix(*date, 0, 0, zone)
    t = day + h * 3600 + m * 60
    s = sky.now(lat, lon, t, day)
    moon = None
    if s["alt"] <= -6.0:
        alt, az = sky.moon_alt_az(lat, lon, t)
        moon = (alt, az, (1 - math.cos(2 * math.pi * sky.moon_phase(t))) / 2)
    lit = gen.light_of(s["alt"], s["az"], moon)
    body = None
    if lit is not None:
        if moon is not None:
            body = MOON
        elif s["alt"] > sky.RISE_SET:
            body = (255, 176, 60) if s["alt"] > 12.0 else (255, int(96 + 80 * max(s["alt"], 0.0) / 12.0), 40)
    return s, t, lit, body


def rgb(c):
    return (c >> 16) & 255, (c >> 8) & 255, c & 255


def folder(w):
    return APP / f"resources-round-{w}x{w}" / "drawables"


def layout(w):
    """What gen_contour.py says of this width's layers in drawables.xml: the
    row they start on, the hours' and the minutes' cut, and the patches' places."""
    xml = (folder(w) / "drawables.xml").read_text()
    top = int(re.search(r"rows (\d+) to", xml).group(1))
    cuts = (int(re.search(r"cut at (\d+), the minutes", xml).group(1)), int(re.search(r"minutes' cut at (\d+)", xml).group(1)))
    offsets = [int(v) for v in re.search(r"patches at ([\d ]+)\)", xml).group(1).split()]
    return top, cuts, offsets


def top_row(w):
    return layout(w)[0]


def layer(w, name, colours=0, ink=0, lit=None):
    """A half as the watch draws it: its tens strip, its units strip and its
    patch over them (gen_contour.compose), in the palette of set `colours`
    (Sunlit: in the light `lit`). name is "h10", "m37", "h9", or with an s
    before it for standby."""
    standby = name.startswith("s")
    plain = name[1:] if standby else name
    _, cuts, offsets = layout(w)
    img = gen.compose(folder(w), "s" if standby else "", plain, cuts[0 if plain[0] == "h" else 1],
                      gen.patch_at(offsets, plain, standby))
    return recolour(img, standby, colours, ink, lit, w / 454)


def recolour(img, standby, colours, ink=0, lit=None, scale=1.0):
    """The picture in a set: each of the layers' own colours (a class each
    awake, Topo's in standby) to the colour in its place there; ink (1 on),
    the time's colour in the digits' places over the sets to choose from, as
    Palettes.awakeTime and standbyTime make it"""
    import numpy as np
    chosen = gen.with_time(EVERY[colours], ink) if colours < len(gen.SETS) else EVERY[colours]
    if standby:
        src, dst = gen.standby_palette(EVERY[0]), gen.standby_palette(chosen)
    elif colours == gen.LIT:
        src, dst = gen.CANON, gen.lit_palette(chosen, lit, scale)
    else:
        src, dst = gen.CANON, gen.spread(gen.awake_palette(chosen), scale)
    a = np.array(img).astype(np.int32)
    packed = (a[..., 0] << 16) | (a[..., 1] << 8) | a[..., 2]
    table = {(r << 16) | (g << 8) | b: d for (r, g, b), d in zip(src, dst)}
    codes, inverse = np.unique(packed, return_inverse=True)
    assert all(int(c) in table for c in codes), "a colour that is not one of the layers' own"
    out = np.array([table[int(c)] for c in codes], dtype=np.uint8)[inverse.reshape(packed.shape)]
    return Image.fromarray(out)


def set_number(s):
    names = [e[0].lower() for e in EVERY]
    return int(s) if s.isdigit() else names.index(s.lower())


def names(hm, h24):
    """The hours' and the minutes' layer names, as ContourView picks them."""
    h, m = (int(v) for v in hm.split(":"))
    if h24:
        return f"h{h:02d}", f"m{m:02d}"
    h = h % 12 or 12
    return (f"h{h:02d}" if h >= 10 else f"h{h}"), f"m{m:02d}"


def aod_offset(minute, step):
    """Lib.Aod.offset"""
    dx = ((minute % 5) - 2) * step
    dy = (((2 * minute + minute // 5 + 1) % 5) - 2) * step
    return dx, dy


def over(img, big, hole=None):
    """A 4x drawing put on the face: `hole` (a 4x mask) cleared first, as the
    lines are broken round a label"""
    w = img.width
    if hole is not None:
        img.paste((0, 0, 0), (0, 0), hole.resize((w, w), Image.LANCZOS).point(lambda v: 255 if v > 127 else 0))
    small = big.resize((w, w), Image.LANCZOS)
    alpha = small.convert("L").point(lambda v: min(255, v * 4))
    img.paste(small, (0, 0), ImageChops.lighter(alpha, small.convert("L")))


def draw_title(img, w, text, colours):
    """A hold's look name at the map's foot, the lines broken round it"""
    W = w * SS
    big, mask = Image.new("RGB", (W, W), (0, 0, 0)), Image.new("L", (W, W), 0)
    d = ImageDraw.Draw(big)
    f = ImageFont.truetype(str(FONTS / "RobotoCondensed-Regular.ttf"), round(READ_EM * w) * SS)
    em = READ_EM * w
    widths = [round(d.textlength(c, font=f) / SS) for c in text]          # as the watch measures them
    track = READ_TRACK * w
    total = sum(widths) + track * (len(text) - 1)
    x0, mid = w / 2 - total / 2, READ_Y * w
    half = (INK_TOP - INK_BOTTOM) / 2000 * em
    ImageDraw.Draw(mask).rounded_rectangle((SS * (x0 - CLEAR_X * w), SS * (mid - half - CLEAR_Y * w), SS * (x0 + total + CLEAR_X * w),
                                            SS * (mid + half + CLEAR_Y * w)), radius=SS * 0.008 * w, fill=255)
    x = x0
    for c, cw in zip(text, widths):
        d.text((SS * x, SS * (mid + (INK_TOP + INK_BOTTOM) / 2000 * em)), c, font=f, fill=EVERY[colours][4], anchor="ls")
        x += cw + track
    over(img, big, mask)


def draw_count(img, w, s, t, colours):
    """The Sun's count in the map's head: a small rising or setting sun and
    how long until it, in the set's accent, the lines broken round it"""
    if s is None or s["next"] is None:
        return
    secs = s["next"][1] - t
    text = "NOW" if secs < 60 else pr.span(secs)
    W = w * SS
    big, mask = Image.new("RGB", (W, W), (0, 0, 0)), Image.new("L", (W, W), 0)
    d = ImageDraw.Draw(big)
    icon, gap = COUNT_EM * pr.ICON * w, COUNT_EM * pr.ICON_GAP * w
    total = icon + gap + pr.width(w, COUNT_EM, text)
    x0, mid = w / 2 - total / 2, COUNT_Y * w
    half = max(pr.cap_h(w, COUNT_EM), icon) / 2
    ImageDraw.Draw(mask).rounded_rectangle((SS * (x0 - CLEAR_X * w), SS * (mid - half - CLEAR_Y * w), SS * (x0 + total + CLEAR_X * w),
                                            SS * (mid + half + CLEAR_Y * w)), radius=SS * 0.008 * w, fill=255)
    accent = EVERY[colours][2]
    pr.faces.sun(pr._Icons(d, w), (x0 + icon / 2) * SS, mid * SS, icon * SS, (accent[0] << 16) | (accent[1] << 8) | accent[2], s["next"][0])
    pr.write(d, w, x0 + icon + gap, mid, COUNT_EM, text, accent)
    over(img, big, mask)


def draw_readings(img, w, left, right, line, ink):
    """Lib.Readings (preview_ridge.readings_row): the row at ROW_Y while the
    third reading is the Sun (its count is in the map's head) or none;
    returns the line's (left, right) when a third other than the Sun is the
    line under the row"""
    W = w * SS
    big = Image.new("RGB", (W, W), (0, 0, 0))
    line_box = pr.readings_row(ImageDraw.Draw(big), w, left, right, line, ink, ROW_Y)
    over(img, big)
    return line_box


def draw_body(img, w, lit, body, line_box):
    """Sunlit: what lights the map, on the rim at its bearing, north up; not
    where a third reading's line stands (ContourView.bodyHits)"""
    W = w * SS
    big, mask = Image.new("RGB", (W, W), (0, 0, 0)), Image.new("L", (W, W), 0)
    a = math.radians(lit[0])
    if line_box is not None:
        x, y = w / 2 + math.sin(a) * RIM * w, w / 2 - math.cos(a) * RIM * w
        r, half = (BODY_R + BODY_EDGE + BODY_CLEAR) * w, pr.LABEL_EM * w / 2
        if x + r > line_box[0] and x - r < line_box[1] and y + r > pr.LABEL_Y * w - half and y - r < pr.LABEL_Y * w + half:
            return
    cx, cy = (w / 2 + math.sin(a) * RIM * w) * SS, (w / 2 - math.cos(a) * RIM * w) * SS
    r, edge = BODY_R * w * SS, (BODY_R + BODY_EDGE) * w * SS
    ImageDraw.Draw(mask).ellipse((cx - edge, cy - edge, cx + edge, cy + edge), fill=255)
    ImageDraw.Draw(big).ellipse((cx - r, cy - r, cx + r, cy + r), fill=body)
    over(img, big, mask)


def draw_face(w, hm, h24=False, standby=False, colours=gen.DEFAULT_SET, title=None, ink=0, located=True, date=DAY, place=HOME,
              left="altitude", right="heart", line="sun"):
    img = Image.new("RGB", (w, w), (0, 0, 0))
    hn, mn = names(hm, h24)
    top = top_row(w)
    s, t, lit, body = sky_at(hm, date, place) if located else (None, 0, None, None)
    dx = dy = 0
    if standby:
        dx, dy = aod_offset(int(hm.split(":")[1]), max(1, int(SHIFT * w + 0.5)))
        hn, mn = "s" + hn, "s" + mn
    img.paste(layer(w, hn, colours, ink, lit), (dx, top + dy))
    img.paste(layer(w, mn, colours, ink, lit), (w // 2 + dx, top + dy))
    if standby:
        return img
    chosen = gen.with_time(EVERY[colours], ink) if colours < len(gen.SETS) else EVERY[colours]
    if line == "sun":
        draw_count(img, w, s, t, colours)
    line_box = draw_readings(img, w, left, right, line, chosen[3])
    if title:
        draw_title(img, w, title, colours)
    if colours == gen.LIT and lit is not None and body is not None:
        draw_body(img, w, lit, body, line_box)
    return img


def disc(w):
    m = Image.new("L", (w, w), 0)
    ImageDraw.Draw(m).ellipse((0, 0, w - 1, w - 1), fill=255)
    return m


def lit_mask(img):
    """Pixels with any channel over 8."""
    r, g, b = img.convert("RGB").split()
    return ImageChops.lighter(ImageChops.lighter(r, g), b).point(lambda v: 255 if v > 8 else 0)


def lit_share(img):
    m = disc(img.width)
    return ImageChops.multiply(lit_mask(img), m).histogram()[255] / m.histogram()[255]


def framed(img):
    w = img.width
    out = Image.new("RGB", (w, w), (24, 24, 24))
    out.paste(img, (0, 0), disc(w))
    return out


def check():
    """Standby's lit share at every width: the sample, and the worst hour
    beside the worst minute (the halves never overlap). Every set lights the
    same pixels as Topo unless one of its colours is too dark to count, so
    each set's standby colours are checked to be lit ones."""
    ok = True
    for w in (466, 454, 416, 390, 360):
        hs = [f"h{h:02d}" for h in range(24)] + [f"h{h}" for h in range(1, 10)]
        ms = [f"m{m:02d}" for m in range(60)]
        disc_px = disc(w).histogram()[255]

        def count(n):
            return lit_mask(layer(w, "s" + n)).histogram()[255]
        bh = max(hs, key=count)
        bm = max(ms, key=count)
        share = (count(bh) + count(bm)) / disc_px
        sample = lit_share(draw_face(w, "10:37", standby=True, colours=0))
        others = [lit_share(draw_face(w, "10:37", standby=True, colours=c)) for c in range(1, len(EVERY))]
        print(f"{w} px standby: 10:37 {sample:.1%} (the other sets {min(others):.1%} to {max(others):.1%}), "
              f"worst {bh[1:]}:{bm[1:]} {share:.1%}")
        ok &= share < 0.08 and max(others) < 0.08
    for e in EVERY:
        dark = [c for c in gen.standby_palette(e)[1:] if max(c) <= 8]
        if dark:
            print(f"{e[0]}: standby colours too dark to light a pixel: {dark}")
            ok = False
    return ok


def sets(out):
    """Every colour set and look at 454 px: awake, and in standby."""
    cell = 480
    canvas = Image.new("RGB", (len(EVERY) * cell, 2 * (cell + 30)), (12, 12, 12))
    d = ImageDraw.Draw(canvas)
    f = ImageFont.truetype(str(FONTS / "RobotoCondensed-Regular.ttf"), 20)
    for i, e in enumerate(EVERY):
        for row, sb in enumerate((False, True)):
            im = draw_face(454, "10:37", standby=sb, colours=i)
            x, y = i * cell, row * (cell + 30)
            canvas.paste(framed(im), (x + (cell - 454) // 2, y + 30 + (cell - 454) // 2))
            d.text((x + 10, y + 6), f"{i} {e[0]}" + (f", standby, {lit_share(im):.1%} lit" if sb else ""), font=f, fill=(200, 200, 196))
    canvas.save(out)


def sheet(out):
    """Every state: (caption, width, time, draw_face's other arguments)"""
    states = [
        ("10:37: the Sun in the south-south-east", 454, "10:37", {}),
        ("12:05, solar noon: lit from the south", 454, "12:05", {}),
        ("16:10: low in the south-west, orange", 454, "16:10", {}),
        ("17:05: the afterglow lights it, no Sun", 454, "17:05", {}),
        ("21:05: the Moon, a third lit", 454, "21:05", {}),
        ("03:00: the Moon down, unlit", 454, "03:00", {}),
        ("full Moon, 23 Dec 23:30", 454, "23:30", dict(date=(2026, 12, 23))),
        ("no location yet: unlit, no count", 454, "10:37", dict(located=False)),
        ("midsummer 06:10: the Sun in the north-east", 454, "06:10", dict(date=(2026, 6, 21))),
        ("Cape Town 12:40: lit from the north", 454, "12:40", dict(place=(-33.9, 18.4, 2))),
        ("12-hour clock 4:10", 454, "16:10", dict(h24=False)),
        ("9:05 alone, 12-hour", 454, "09:05", dict(h24=False)),
        ("a hold: the look's name", 454, "10:37", dict(title="SUNLIT")),
        ("a third reading: the line under the row", 454, "10:37", dict(line="steps")),
        ("all three changed", 454, "10:37", dict(left="steps", right="body", line="calendar")),
        ("one reading", 454, "10:37", dict(right="none", line="none")),
        ("no readings", 454, "10:37", dict(left="none", right="none", line="none")),
        ("widest: 11,873 STEPS, 148 BPM", 454, "12:05", dict(left="widest-steps", right="widest-heart")),
        ("standby", 454, "10:37", dict(standby=True)),
        ("standby 20:08 at 360", 360, "20:08", dict(standby=True)),
        ("466 px", 466, "10:37", {}), ("416 px", 416, "10:37", {}), ("390 px", 390, "10:37", {}), ("360 px", 360, "10:37", {}),
        ("360 px, 12:05", 360, "12:05", {}),
    ]
    states += [(f"{e[0]} (set {i})", 454, "10:37", dict(colours=i)) for i, e in enumerate(EVERY) if i != gen.LIT]
    states += [(f"time colour {i + 1} {name}, on Sunlit", 454, "16:10", dict(ink=i + 1)) for i, (name, _) in enumerate(gen.TIME_COLOURS)]
    states.append(("time colour 4 Coral, standby", 454, "10:37", dict(ink=4, standby=True)))
    cell = 480
    cols = 6
    rows = (len(states) + cols - 1) // cols
    canvas = Image.new("RGB", (cols * cell, rows * (cell + 30)), (12, 12, 12))
    d = ImageDraw.Draw(canvas)
    f = ImageFont.truetype(str(FONTS / "RobotoCondensed-Regular.ttf"), 20)
    for i, (caption, w, hm, kw) in enumerate(states):
        kw = dict(dict(h24=True), **kw)
        face = draw_face(w, hm, **kw)
        x, y = (i % cols) * cell, (i // cols) * (cell + 30)
        canvas.paste(framed(face), (x + (cell - w) // 2, y + 30 + (cell - w) // 2))
        share = f", {lit_share(face):.1%} lit" if kw.get("standby") else ""
        d.text((x + 10, y + 6), caption + share, font=f, fill=(200, 200, 196))
    canvas.save(out)


def main():
    args = sys.argv[1:]
    if args and args[0] == "--check":
        sys.exit(0 if check() else 1)
    if args and args[0] == "--sheet":
        sheet(args[1])
        return
    if args and args[0] == "--sets":
        sets(args[1])
        return
    out, w, hm, x2 = args[0], 454, SAMPLE, False
    kw = {}
    for a in args[1:]:
        k, _, v = a.partition("=")
        if k == "w":
            w = int(v)
        elif k == "time":
            hm = v
        elif k == "date":
            kw["date"] = tuple(int(n) for n in v.split("-"))
        elif k == "place":
            p = v.split(",")
            kw["place"] = (float(p[0]), float(p[1]), int(p[2]))
        elif k == "noloc":
            kw["located"] = False
        elif k in ("h24", "standby"):
            kw[k] = True
        elif k == "x2":
            x2 = True
        elif k == "set":
            kw["colours"] = set_number(v)
        elif k in ("title", "left", "right", "line"):
            kw[k] = v
        elif k == "ink":
            kw["ink"] = int(v)
    im = draw_face(w, hm, **kw)
    print(f"{w} px {'standby' if kw.get('standby') else 'awake'} {hm}: {lit_share(im) * 100:.1f}% lit")
    im = framed(im)
    if x2:
        im = im.resize((w * 2, w * 2), Image.NEAREST)
    im.save(out)


if __name__ == "__main__":
    main()
