#!/usr/bin/env python3
"""Make the Garden faces (design #83) from one source: each face's Monkey C
(designs/garden/mc/, installed into the app), its plants as pictures at the
sizes its layout sets them, for every screen width, the tables the watch
reads them by, and its settings. The drawings are gen_garden_plants.py's;
what a face looks like is preview_garden.py's, whose fractions these are.

    tools/venv/bin/python -I designs/gen_garden.py [app ...]    # every face in APPS, or the ones named
    tools/venv/bin/python -I designs/gen_garden.py --source      # the Monkey C and the settings only (quick)
    tools/venv/bin/python -I designs/gen_garden.py --weigh       # what each face's pictures weigh, nothing written

For each face, in apps/<app>/:

- source/Bed.mc (the garden every face has), Plot.mc (its layout:
  Terrarium.mc, Landscape.mc or Wreath.mc), GardenView.mc, GardenApp.mc,
  GardenDelegate.mc, Sample.mc, tests/GardenTests.mc and tests/PoolTests.mc, with the face's
  name and its layout's fractions set in; monkey.jungle and the sample
  jungles; the launcher icon; devices.class; and, once, manifest.xml (its
  id is the app's for good, so one that is there is left alone).
- resources-round-<w>x<w>/drawables/: for each plant of its regions, at
  each of its sizes, its nine stages without its visitors, each cropped to
  its ink, side by side in three pictures (SHEETS: stages 0 to 4, 5 and 6,
  7 and 8), p<plant>_<size>_<sheet>.png; standby's outlines of stages 0 to
  5 (a crisp line a pixel wide in its own colour: the watch can't trace
  one, and a scaled or turned one would blur) in two (LINES),
  o<plant>_<n>_<sheet>.png, n the size, or in the Wreath a pair of places
  across the ring from each other, each baked as it is turned there, the
  one place's row over the other's; v<region>.png, every visitor of the
  region's plants at their last stage, upright, a row a plant; and the
  layout's own (the Terrarium's ground: g<region>_<depth>.png, the earth
  and its roots at each of six depths, and pebbles.png under them all; the
  Landscape's scenery and ground by day and by night: s<region>_<night>.png).
  Several to a picture because a picture is dear by its name alone: each
  one a program has takes some 30 to 40 bytes of the face's 128 KB (its
  entry in Rez, and the code that names it), so a Pro's 2,000 were 80 KB
  and it could not load; and a program holds 2,047 at most. Not all nine
  in one: a picture is decoded whole, by its pixels. garden.xml lists
  them: the plants packed yuv, a third smaller than PNG in the program and
  as quick to load (the difference can't be seen at the watch's size); the
  ground and the scenery PNG, because yuv turns dark brown earth grey; the
  outlines PNG, whose one pixel lines must stay as baked; the visitors
  PNG, because the simulator drew a 17 px yuv one as noise.
- resources-round-<w>x<w>/jsonData/: ap<region>.json, each plant
  picture's cell (plant, size, stage): where its top left corner goes, in
  pixels from its plant's root, and its size, two numbers a cell (cell());
  ol<region>.json, the same for the outlines (plant, size or place,
  stage). A cell's place in its picture is what the cells before it in its
  row add up to (GAP between them). av<region>.json: plant, size, then for
  each visitor its corner and its middle from the root and its place and
  size in the region's picture. at<region>.json: "spots" (each place a
  plant stands in: x, y, size, degrees turned) and the layout's own places
  in pixels. Four records, not one: a table is held whole in the face's
  memory while it is read, and each of the first three is wanted only for
  a few of the frames the garden is made in (a region's were 7 KB at once).
- source/Plants.mc: the pictures' resource ids, by region, and SHEETS,
  LINES and GAP.
- resources/settings, resources/strings, resources/configs/watchface.xml
  and source/Choices.mc: the face's settings, from one description
  (describe()), so the phone app, the menu on the watch and the watch face
  editor offer the same choices.

Regenerate, never edit. Only the face's own regions and sizes are baked,
so each face carries what it draws and no more.
"""
import io
import json
import math
import random
import sys
import uuid
from pathlib import Path

from PIL import Image, ImageChops

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
MC = HERE / "garden" / "mc"                                     # the faces' Monkey C, installed into each app
sys.path.insert(0, str(HERE))                                   # run with -I
import gen_garden_plants as plants                              # noqa: E402
import preview_garden as preview                                # noqa: E402

WIDTHS = (360, 390, 416, 454, 466)
FREE = ("Cottage", "Desert")
APPS = {
    # the sizes are the layout's own, largest first (preview_garden.L)
    "gardenterrarium": dict(name="Terrarium", layout="terrarium", regions=FREE, sizes=(0.27, 0.21, 0.16)),
    "gardenlandscape": dict(name="Garden", layout="landscape", regions=FREE, sizes=(0.27, 0.18)),
    "gardenwreath": dict(name="Wreath", layout="wreath", regions=FREE, sizes=(0.21, 0.18)),
}
# What each layout is, for its app's first comment, and what it asks of the watch
WHAT = dict(
    terrarium="a glass with six plants of a region in a\n// cross-section of soil.",
    landscape="six plants of a region on its horizon, under a Sun\n// that crosses the screen from the watch's own sunrise to its sunset.",
    wreath="six plants of a region twice round the screen,\n// rooted in a ring of earth and grown in towards the time.",
)
THEN = (" They grow with the day's steps, flower and fruit\n// past the goal, and one new plant comes each day. The time, the date and\n"
        "// the garden: no readings (the Pro has those).")
PERMISSIONS = dict(
    terrarium=(),
    wreath=(),
    # its Sun rises and sets with the watch's own (the owner, 2026-12-15): the one thing a free face asks for
    landscape=(("ComplicationSubscriber", "the Sun rises and sets by the watch's own sunrise and sunset, which are complications"),),
)
WHY_PNG = ("The plants are pictures with soft edges set down over the earth and each other (several hundred a width). They are\n"
           "packed yuv, and standby's outlines PNG; the Forerunner 165, 165 Music and 70 take neither. Default packing, all\n"
           "they take, keeps one bit of alpha and no compression: the edges would be cut hard and the program several\n"
           "times the size.\n")
QUARTERS = (-90, 0, 90, 180)     # the Wreath's four, as preview_garden.wreath has them
RESTING = plants.GROWTH          # standby's outlines: stages 0 to 5
# A plant's stages, and standby's outlines of them, several to a picture
# (the reason is above). The young are small, so five of them are one
# picture; no picture is over two and a half times its largest stage.
SHEETS = ((0, 1, 2, 3, 4), (5, 6), (7, 8))
LINES = ((0, 1, 2, 3), (4, 5))
GAP = 2                          # clear pixels between the cells of a picture (the Wreath turns them, with a filter)
HEAD = ('<resources xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" '
        'xsi:noNamespaceSchemaLocation="https://developer.garmin.com/downloads/connect-iq/resources.xsd">\n'
        "    <!-- Generated by designs/gen_garden.py; regenerate, don't edit. -->\n")


def spec_of(app):
    return dict(APPS[app], app=app)


def geometry(spec):
    """The layout's fractions, with whatever the face changes of them."""
    return dict(preview.L[spec["layout"]], **spec.get("room", {}))


def png(im):
    b = io.BytesIO()
    im.save(b, "PNG", optimize=True)
    return b.getvalue()


def cut(im):
    """A picture cropped to its ink, and where its corner is from the middle of the whole."""
    box = im.getchannel("A").point(lambda p: 255 if p > 0 else 0).getbbox() or (im.width // 2, im.height // 2, im.width // 2 + 1, im.height // 2 + 1)
    return im.crop(box), box[0] - im.width // 2, box[1] - im.height // 2


def sheet(rows):
    """Pictures set side by side in rows, GAP apart: the sheet, and each
    one's place in it, [[(x, y), ...], ...]."""
    width = max(sum(im.width + GAP for im in row) - GAP for row in rows)
    tall = [max(im.height for im in row) for row in rows]
    out = Image.new("RGBA", (max(1, width), max(1, sum(tall) + GAP * (len(rows) - 1))), (0, 0, 0, 0))
    where, y = [], 0
    for row, h in zip(rows, tall):
        x, line = 0, []
        for im in row:
            out.paste(im, (x, y))
            line.append((x, y))
            x += im.width + GAP
        where.append(line)
        y += h + GAP
    return out, where


def cell(dx, dy, im):
    """A cell as the watch reads it (Bed.cell): its corner from the root, and its size."""
    assert -1024 < dx < 1024 and -1024 < dy < 1024 and im.width < 2048 and im.height < 2048, "a cell past what its two numbers hold"
    return [(dx + 1024) * 2048 + (dy + 1024), im.width * 2048 + im.height]


_DRAWN = {}


def drawn(kind, fn, s, k, angle=0.0):
    """A plant's picture ("p") or standby's outline of it ("o", turned by
    `angle` degrees as preview_garden.put turns it), cropped, as (PNG, dx,
    dy, the picture). Kept: the faces share most of their sizes, and a
    drawing is slow."""
    key = (kind, fn.__name__, s, k, angle)
    if key not in _DRAWN:
        whole = plants.sprite(fn, s, k, alone=True)
        if kind == "o":
            if angle:
                whole = whole.rotate(angle, resample=Image.BICUBIC)
            edge = plants.outline(whole)
            whole = Image.merge("RGBA", (*Image.new("RGB", whole.size, preview.OUTLINE).split(), edge))
        im, dx, dy = cut(whole)
        _DRAWN[key] = (png(im), dx, dy, im)
    return _DRAWN[key]


def names(spec):
    """The plants of the face's regions, each once, in order."""
    return list(dict.fromkeys(fn for r in spec["regions"] for fn in plants.REGIONS[r]))


def spots(spec, w):
    """Each place a plant stands in, as the watch has it: (x, y, its size's
    place in the face's sizes, degrees it is turned, clockwise). The
    line-up fills them in order, again past its six."""
    g, sizes = geometry(spec), spec["sizes"]
    if spec["layout"] == "terrarium":
        return [(round(x * w), round((g["soil"] + 0.004) * w), sizes.index(s), 0) for x, s in g["spots"]]
    if spec["layout"] == "landscape":
        return ([(round(x * w), round(g["far_y"] * w), sizes.index(s), 0) for x, s in g["far"]]
                + [(round(x * w), round(g["front_y"] * w), sizes.index(s), 0) for x, s in g["front"]])
    out = []
    for a0 in QUARTERS:
        for past, s in g["at"]:
            th = a0 + past
            t = math.radians(th)
            out.append((round((0.5 + g["ring"] * math.cos(t)) * w), round((0.5 + g["ring"] * math.sin(t)) * w), sizes.index(s), round(th - 90) % 360))
    return out


def kept(spec):
    """The Wreath's places whose outlines standby keeps."""
    g = geometry(spec)
    return [q * len(g["at"]) + j for q in range(len(QUARTERS)) for j in g["standby"]]


def lines(spec):
    """How many sets of outline pictures a plant has: one a size, or in
    the Wreath one a pair of the places standby keeps."""
    return len(kept(spec)) // 2 if spec["layout"] == "wreath" else len(spec["sizes"])


def plants_out():
    """Plants out at once: the line-up fills the places in order, again past these."""
    return 6


def bake(spec, w):
    """{path under the app: bytes} for one screen width, and the tables."""
    res = Path(f"resources-round-{w}x{w}")
    out, xml = {}, HEAD
    every = names(spec)
    g = geometry(spec)
    here = spots(spec, w)
    tables = {}
    for r, region in enumerate(spec["regions"]):
        at = dict(p=[], o=[], v=[])
        guests = []          # the region's visitors, a row a plant: (the picture, its record in "v")
        for fn in plants.REGIONS[region]:
            who, row = [], []
            for z, frac in enumerate(spec["sizes"]):
                s = round(w * frac)
                grown = [drawn("p", fn, s, k) for k in range(plants.STAGES)]
                for n, stages in enumerate(SHEETS):
                    out[res / "drawables" / f"p{fn.__name__}_{z}_{n}.png"] = png(sheet([[grown[k][3] for k in stages]])[0])
                for _, dx, dy, im in grown:
                    at["p"] += cell(dx, dy, im)
                if spec["layout"] != "wreath":
                    resting = [drawn("o", fn, s, k) for k in range(RESTING)]
                    for n, stages in enumerate(LINES):
                        out[res / "drawables" / f"o{fn.__name__}_{z}_{n}.png"] = png(sheet([[resting[k][3] for k in stages]])[0])
                    for _, dx, dy, im in resting:
                        at["o"] += cell(dx, dy, im)
                mine = []
                for name, vx, vy, vr, a, kw in plants.visitors(fn, s, plants.STAGES - 1):
                    im, dx, dy = cut(plants.visitor_sprite(name, vr, a, kw))
                    one = [round(vx) + dx, round(vy) + dy, round(vx), round(vy), 0, 0, im.width, im.height]   # its corner, its middle (a firefly's place), its cell
                    row.append((im, one))
                    mine.append(one)
                who.append(mine)
            if row:
                guests.append(row)
            if spec["layout"] == "wreath":
                # Standby keeps some of the places, and each holds the same plant as the one across the
                # ring: the two places' outlines are one picture, a row each. "o" is every place's cells.
                keep = kept(spec)
                half = len(keep) // 2
                cells = {}
                for n, spot in enumerate(keep):
                    _, _, z, deg = here[spot]
                    for k in range(RESTING):
                        _, dx, dy, im = drawn("o", fn, round(w * spec["sizes"][z]), k, -float(deg if deg <= 180 else deg - 360))
                        cells[n, k] = im
                        at["o"] += cell(dx, dy, im)
                for n in range(half):
                    assert keep[n] % plants_out() == keep[n + half] % plants_out(), "a pair is one plant"
                    for m, stages in enumerate(LINES):
                        out[res / "drawables" / f"o{fn.__name__}_{n}_{m}.png"] = png(sheet([[cells[n, k] for k in stages], [cells[n + half, k] for k in stages]])[0])
            at["v"].append(who)
        whole, where = sheet([[im for im, _ in row] for row in guests]) if guests else (Image.new("RGBA", (1, 1), (0, 0, 0, 0)), [])
        for row, line in zip(guests, where):
            for (_, one), (x, y) in zip(row, line):
                one[4], one[5] = x, y
        at["v"] = [[[v for one in size for v in one] for size in plant] for plant in at["v"]]
        out[res / "drawables" / f"v{r}.png"] = png(whole)
        at["spots"] = [v for spot in here for v in spot]
        at.update(LAYOUT[spec["layout"]](spec, g, w, r, region, out, res))
        tables[region] = dict(at)
        # the cells in records of their own, each read only for the frames that want it
        for name, key in (("ap", "p"), ("ol", "o"), ("av", "v")):
            out[res / "jsonData" / f"{name}{r}.json"] = (json.dumps(at.pop(key), separators=(",", ":")) + "\n").encode()
        out[res / "jsonData" / f"at{r}.json"] = (json.dumps(at, separators=(",", ":")) + "\n").encode()
    for fn in every:
        for z in range(len(spec["sizes"])):
            for n in range(len(SHEETS)):
                xml += f'    <bitmap id="P{fn.__name__}_{z}_{n}" filename="p{fn.__name__}_{z}_{n}.png" packingFormat="yuv" automaticPalette="false"/>\n'
        for z in range(lines(spec)):
            for n in range(len(LINES)):
                xml += f'    <bitmap id="O{fn.__name__}_{z}_{n}" filename="o{fn.__name__}_{z}_{n}.png" packingFormat="png" automaticPalette="false"/>\n'
    for r in range(len(spec["regions"])):
        xml += f'    <bitmap id="V{r}" filename="v{r}.png" packingFormat="png" automaticPalette="false"/>\n'
    if spec["layout"] == "terrarium":
        for r in range(len(spec["regions"])):
            for k in range(plants.GROWTH):
                xml += f'    <bitmap id="G{r}_{k}" filename="g{r}_{k}.png" packingFormat="png"/>\n'
        xml += '    <bitmap id="Pebbles" filename="pebbles.png" packingFormat="png"/>\n'
    if spec["layout"] == "landscape":
        for r in range(len(spec["regions"])):
            for night in (0, 1):
                xml += f'    <bitmap id="S{r}_{night}" filename="s{r}_{night}.png" packingFormat="png" automaticPalette="false"/>\n'
    out[res / "drawables" / "garden.xml"] = (xml + "</resources>\n").encode()
    js = HEAD + "".join(f'    <jsonData id="{name.capitalize()}{r}" filename="{name}{r}.json"/>\n'
                        for name in ("at", "ap", "ol", "av") for r in range(len(spec["regions"])))
    js += "</resources>\n"
    out[res / "jsonData" / "at.xml"] = js.encode()
    return out, tables


def places_of(spec):
    """What makes each of the face's regions a place (preview_garden.PLACES, or the face's own)."""
    return spec.get("places") or preview.PLACES


def terrarium(spec, g, w, r, region, out, res):
    """The Terrarium's ground, a picture a depth of root, and its places:
    "soil" the ground's top, the plants' roots and the pebbles' top (y),
    "earth" its colour, "stars" the evening's (x, y)."""
    top, stones = round(g["soil"] * w), round(g["pebbles"] * w)
    for k in range(plants.GROWTH):
        face = preview.Face(w)
        preview.terrarium_ground(face, places_of(spec)[region]["soil"], k, g)
        whole = face.img.resize((w, w), Image.LANCZOS)
        out[res / "drawables" / f"g{r}_{k}.png"] = png(whole.crop((0, top, w, stones)))      # the earth and its roots
        out[res / "drawables" / "pebbles.png"] = png(whole.crop((0, stones, w, w)))          # the same under every earth
    earth = places_of(spec)[region]["soil"]
    return dict(soil=[top, round((g["soil"] + 0.004) * w), stones], earth=[(earth[0] << 16) | (earth[1] << 8) | earth[2]],
                stars=[round(v * w) for xy in stars(g, 0.27, 0.095, 0.14, spec.get("quiet", ())) for v in xy])


def scenery(spec, g, w, region, night):
    """The Landscape's scenery and ground as one picture, clear where the
    sky is (the Sun rises behind it): drawn on black and on magenta, and
    the two taken apart. Also its top row and the ground's colour."""
    def on(ground_under):
        face = preview.Face(w)
        d, P = face.d, face.px
        d.rectangle((0, 0, *face.img.size), fill=ground_under)
        tone = preview.moonlit if night else (lambda c: c)
        hz = P(g["horizon"])
        ground = tone(places_of(spec)[region]["scenery"](face, hz, tone))
        d.rectangle((0, hz, face.img.size[0], face.img.size[1]), fill=ground)
        rnd = random.Random(7)
        for _ in range(60):
            x, y = rnd.uniform(0, P(1)), rnd.uniform(hz + P(0.01), P(1))
            d.ellipse((x - P(0.002), y - P(0.002), x + P(0.002), y + P(0.002)), fill=tuple(c + 20 for c in ground))
        return face.img.convert("RGB").resize((w, w), Image.LANCZOS), ground
    black, ground = on((0, 0, 0))
    pink, _ = on((255, 0, 255))
    clear = ImageChops.difference(pink, black).getchannel("R")            # 255 where nothing was drawn
    alpha = clear.point(lambda v: 255 - v)
    lift = [c.copy() for c in black.split()]
    # the colour under a soft edge, not its blend with black
    a = alpha.load()
    px = [c.load() for c in lift]
    for y in range(w):
        for x in range(w):
            if 0 < a[x, y] < 255:
                for c in px:
                    c[x, y] = min(255, round(c[x, y] * 255 / a[x, y]))
    whole = Image.merge("RGBA", (*lift, alpha))
    top = whole.getchannel("A").getbbox()[1]
    return whole.crop((0, top, w, w)), top, ground


def landscape(spec, g, w, r, region, out, res):
    """The Landscape's scenery by day and by night, and its places: "hz"
    the horizon (y), the scenery picture's top, standby's line of horizon
    (x from, to) and half its line under a front plant; "sky" the Sun's
    path (its radius, the Sun's, and how far under the middle its ends
    are, hundredths of a degree); "ground" its colour by day and by night;
    "stars" the night's."""
    grounds, tops = [], []
    for night in (0, 1):
        im, top, ground = scenery(spec, g, w, region, night)
        out[res / "drawables" / f"s{r}_{night}.png"] = png(im)
        grounds.append((ground[0] << 16) | (ground[1] << 8) | ground[2])
        tops.append(top)
    assert tops[0] == tops[1], "the scenery is the same shape by day and by night"
    under = math.degrees(math.asin(min(1.0, (g["horizon"] - 0.5) / g["sky"])))
    half, tall = widest(g)
    return dict(hz=[round(g["horizon"] * w), tops[0], round(0.30 * w), round(0.70 * w), round(0.04 * w)],
                sky=[round(g["sky"] * w), round(g["sun"] * w), round(under * 100)], ground=grounds,
                stars=[round(v * w) for xy in stars(g, half, tall, 0.14, spec.get("quiet", ())) for v in xy])


def wreath(spec, g, w, r, region, out, res):
    """The Wreath's places: "ring" the earth (its line's radius and width,
    its colour, and the radius standby's short lines are on), "beds" the
    arcs of it where it is not whole (from, to, degrees as the watch counts
    them, drawn clockwise), "keep" the places whose outlines standby keeps
    and "rest" the short line of earth under each (from, to)."""
    wide = max(1, round((4 if g["beds"] is None else 5) * w / 454))
    earth = places_of(spec)[region]["ring"]
    beds = [] if g["beds"] is None else [v % 360 for a0 in QUARTERS for v in (-(a0 + g["beds"][0]), -(a0 + g["beds"][1]))]
    span = math.degrees(0.04 / g["ring"])
    rest = []
    for spot in kept(spec):
        th = QUARTERS[spot // len(g["at"])] + g["at"][spot % len(g["at"])][0]
        rest += [round(-(th - span)) % 360, round(-(th + span)) % 360]
    return dict(ring=[round(g["ring"] * w - wide / 2), wide, (earth[0] << 16) | (earth[1] << 8) | earth[2], round(g["ring"] * w)],
                beds=beds, keep=kept(spec), rest=rest)


LAYOUT = dict(terrarium=terrarium, landscape=landscape, wreath=wreath)


def widest(g):
    """The half width and half height of the widest time a layout sets, as fractions of the width."""
    face = preview.Face(454)
    half = tall = 0.0
    for t in ("23:58", "20:08", "12:34", "00:00"):
        b = preview.time_box(face, dict(time=t), g)
        half, tall = max(half, (b[2] - b[0]) / 2), max(tall, (b[3] - b[1]) / 2)
    return half + 0.01, tall + 0.01


def stars(g, time_half, time_tall, date_half, more=()):
    """The evening's stars, as fractions of the width: a few, above the
    layout's line for them and no nearer than preview_garden.CLEAR_OF to the
    widest time or the date (their half widths and the time's half height
    given) or to any of `more` (boxes), the same on every watch."""
    rnd = random.Random(21)
    quiet = ((0.5 - time_half, g["time_y"] - time_tall, 0.5 + time_half, g["time_y"] + time_tall),
             (0.5 - date_half, g["date_y"] - 0.035, 0.5 + date_half, g["date_y"] + 0.035), *more)
    out, clear = [], preview.CLEAR_OF
    while len(out) < g["stars"]:
        a, r = rnd.uniform(0, 2 * math.pi), 0.46 * math.sqrt(rnd.uniform(0, 1))
        x, y = 0.5 + r * math.cos(a), 0.5 + r * math.sin(a)
        if y <= g["stars_below"] and not any(b[0] - clear < x < b[2] + clear and b[1] - clear < y < b[3] + clear for b in quiet):
            out.append((x, y))
    return out


def plants_mc(spec):
    z = len(spec["sizes"])

    def ids(prefix, fn, n, sheets):
        return ", ".join(f"d.{prefix}{fn.__name__}_{i}_{k}" for i in range(n) for k in range(sheets))

    s = "// Generated by designs/gen_garden.py; regenerate, don't edit.\nimport Toybox.Lang;\nimport Toybox.WatchUi;\n\n"
    s += f"// {spec['name']}'s plants as pictures: each region's plants in their order\n"
    s += "// (designs/gen_garden_plants.py, REGIONS), each at its sizes, largest first,\n"
    s += "// its stages several to a picture. Where each goes, and its cell in its\n"
    s += "// picture, is the width's own (Rez.JsonData.At<region>, Bed.cell).\n"
    s += "// (Rez.Drawables is taken into a local in each list: named whole for\n"
    s += "// every picture, a list was nearly twice the code.)\n"
    s += "module Plants {\n\n"
    s += f"    const SIZES = {z};\n"
    s += f"    const REGIONS = {len(spec['regions'])};\n"
    s += f"    const COUNT = [{', '.join(str(len(plants.REGIONS[r])) for r in spec['regions'])}] as Array<Number>;   // plants a region\n"
    s += f"    const SHEETS = [{', '.join(str(g[0]) for g in SHEETS)}] as Array<Number>;      // the first stage in each of a plant's pictures\n"
    s += f"    const LINES = [{', '.join(str(g[0]) for g in LINES)}] as Array<Number>;          // and in each of its outlines'\n"
    s += f"    const GAP = {GAP};                                  // clear pixels between a picture's cells\n\n"
    for what, name, rid in (("places", "at", "At"), ("plants' cells: plant, size, stage", "cells", "Ap"),
                            ("outlines' cells: plant, " + ("place" if spec["layout"] == "wreath" else "size") + ", stage", "lines", "Ol"),
                            ("visitors: plant, size, then each one's places", "company", "Av")):
        s += f"    // A region's {what}\n    function {name}(region as Number) as ResourceId {{\n"
        s += "        return [" + ", ".join(f"Rez.JsonData.{rid}{r}" for r in range(len(spec["regions"]))) + "][region];\n    }\n\n"
    said = "standby outlines: pair of places, sheet" if spec["layout"] == "wreath" else "standby outlines: size, sheet"
    for title, prefix, n, sheets, name in (("pictures: size, sheet", "P", z, len(SHEETS), "pictures"),
                                           (said, "O", lines(spec), len(LINES), "outlines")):
        s += f"    // One plant's {title}\n    function {name}(region as Number, plant as Number) as Array<ResourceId> {{\n        var d = Rez.Drawables;\n"
        for r, region in enumerate(spec["regions"]):
            for i, fn in enumerate(plants.REGIONS[region]):
                s += f"        if (region == {r} && plant == {i}) {{\n            return [{ids(prefix, fn, n, sheets)}] as Array<ResourceId>;\n        }}\n"
        s += "        return [] as Array<ResourceId>;\n    }\n\n"
    s += "    // A region's visitors, all in one picture\n    function visitors(region as Number) as ResourceId {\n"
    s += "        return [" + ", ".join(f"Rez.Drawables.V{r}" for r in range(len(spec["regions"]))) + "][region];\n    }\n"
    if spec["layout"] == "terrarium":
        s += "\n    // The ground: region, depth of root (stages 0 to 5)\n    function ground(region as Number, depth as Number) as ResourceId {\n        var d = Rez.Drawables;\n        return ["
        s += ", ".join("[" + ", ".join(f"d.G{r}_{k}" for k in range(plants.GROWTH)) + "] as Array<ResourceId>" for r in range(len(spec["regions"])))
        s += "][region][depth];\n    }\n\n    // The pebbles under every ground\n    function pebbles() as ResourceId {\n        return Rez.Drawables.Pebbles;\n    }\n"
    if spec["layout"] == "landscape":
        s += "\n    // The scenery and the ground: region, by day (0) or by night (1)\n    function scenery(region as Number, night as Number) as ResourceId {\n        return ["
        s += ", ".join(f"[Rez.Drawables.S{r}_0, Rez.Drawables.S{r}_1] as Array<ResourceId>" for r in range(len(spec["regions"])))
        s += "][region][night];\n    }\n"
    return s + "}\n"


# Lib.Look's modes in the order a hold steps through them, with their numbers
LOOKS = [("Yours", "Your settings below", 0), ("Bright", "High visibility, orange", 1), ("BrightBlue", "High visibility, blue", 4),
         ("BrightGreen", "High visibility, green", 5), ("Low", "Low light", 2), ("Daily", "A new time colour each day", 3)]
# Lib.Garden's sources (STEPS, FLOORS, MINUTES, HOURS): what the garden grows with
GROWS = [("Steps", "Steps"), ("Floors", "Floors climbed"), ("Minutes", "Active minutes"), ("Hours", "The hours of the day")]
# The steps' goal: 0 the watch's own
TARGETS = [(0, "Watch", "The watch's own goal"), (5000, "5000", "5,000"), (7500, "7500", "7,500"), (10000, "10000", "10,000"),
           (12500, "12500", "12,500"), (15000, "15000", "15,000"), (20000, "20000", "20,000")]
# Lib.Garden.TIME: the time's colours
TIME = [("Bone", "0xF2ECE2"), ("Silver", "0xB4BAC2"), ("Sand", "0xE6CFA0"), ("Ice", "0xCFE6FF"), ("Blush", "0xF8D2D8")]


def describe(spec):
    """The face's settings as one description, which settings() writes out
    four ways. A face may add to it (spec["more"], given the description):
    strings [(id, text)], props [(comment, id, default)], lists [(property,
    title, [(value, string)], prompt or None)] for the phone app, menu
    [(title, storage key or None, [strings], [values])] for the watch,
    styles [strings] and accents [(name, colour)] for the editor, and
    editor, more of the editor's own."""
    regions = spec["regions"]
    d = dict(strings=[], props=[], lists=[], menu=[], styles=["Region" + r for r in regions], accents=TIME, editor="", editor_note="", choices="")
    d["strings"] += [("AppName", spec["name"]), ("LookTitle", "Look"),
                     ("LookPrompt", "Or press and hold the face on the watch to step through the looks.")]
    d["strings"] += [("Look" + k, n) for k, n, _ in LOOKS]
    d["strings"] += [("RegionTitle", "Region"), ("RegionPrompt", "Where the garden grows: its plants and its earth.")]
    d["strings"] += [("Region" + r, r) for r in regions]
    d["strings"] += [("ColourTitle", "Time colour")] + [("Colour" + n, n) for n, _ in TIME]
    d["strings"] += [("GrowsTitle", "Grows with"), ("GrowsPrompt", "What makes the garden grow. It is full grown at the goal and flowers past it.")]
    d["strings"] += [("Grows" + k, n) for k, n in GROWS]
    d["strings"] += [("TargetTitle", "Step goal"), ("TargetPrompt", "For a garden that grows with steps.")]
    d["strings"] += [("Target" + k, n) for _, k, n in TARGETS]
    d["props"] += [(f"Lib.Look: {', '.join(f'{i} {n}' for _, n, i in sorted(LOOKS, key=lambda look: look[2]))}", "Look", 0),
                   (f"The region: {', '.join(f'{i} {r}' for i, r in enumerate(regions))}", "Region", 0),
                   (f"The time's colour (Lib.Garden.TIME): {', '.join(f'{i} {n}' for i, (n, _) in enumerate(TIME))}", "Colour", 0),
                   (f"What the garden grows with (Lib.Garden): {', '.join(f'{i} {n}' for i, (_, n) in enumerate(GROWS))}", "Grows", 0),
                   ("The steps' goal, for a garden that grows with steps: 0 the watch's own, else the steps", "Target", 0)]
    d["lists"] += [("Look", "LookTitle", [(i, "Look" + k) for k, _, i in LOOKS], "LookPrompt"),
                   ("Region", "RegionTitle", [(i, "Region" + r) for i, r in enumerate(regions)], "RegionPrompt"),
                   ("Colour", "ColourTitle", [(i, "Colour" + n) for i, (n, _) in enumerate(TIME)], None),
                   ("Grows", "GrowsTitle", [(i, "Grows" + k) for i, (k, _) in enumerate(GROWS)], "GrowsPrompt"),
                   ("Target", "TargetTitle", [(v, "Target" + k) for v, k, _ in TARGETS], "TargetPrompt")]
    d["menu"] += [("LookTitle", None, ["Look" + k for k, _, _ in LOOKS], [i for _, _, i in LOOKS]),
                  ("RegionTitle", "Region", ["Region" + r for r in regions], list(range(len(regions)))),
                  ("ColourTitle", "Colour", ["Colour" + n for n, _ in TIME], list(range(len(TIME)))),
                  ("GrowsTitle", "Grows", ["Grows" + k for k, _ in GROWS], list(range(len(GROWS)))),
                  ("TargetTitle", "Target", ["Target" + k for _, k, _ in TARGETS], [v for v, _, _ in TARGETS])]
    d["editor_note"] = f"""    <!-- The watch's own watch face editor (Watch Face > {spec['name']} > Customize), which
         previews each change live. The style is the region and the accent colour the
         time's colour: the same choices as Region and Time colour in the phone app's
         settings (resources/settings) and in the menu on the watch (source/Choices.mc).
         Whichever was changed last wins, each on its own (Lib.Garden.chosen). Only these
         five colours (no allowAny): they are the face's own. -->
"""
    if spec.get("more"):
        spec["more"](d)
    return d


def settings(spec):
    """The face's settings written out, so the phone app's list
    (resources/settings), the menu on the watch (source/Choices.mc) and the
    watch face editor (resources/configs/watchface.xml) offer the same
    choices: the look, the region (the editor's style) and the time's
    colour (the editor's accent colour), of which Lib.Garden takes
    whichever was changed last; then what the garden grows with and the
    steps' goal, which the editor has no place for (the phone app and the
    menu on the watch). {path under the app: text}."""
    d = describe(spec)
    note = HEAD.replace("<resources ", "<{0} ")
    out = {}
    out["resources/strings/strings.xml"] = note.format("strings") + "".join(f'    <string id="{i}">{t}</string>\n' for i, t in d["strings"]) + "</strings>\n"
    def prop(c, i, v):
        kind, text = ("boolean", str(v).lower()) if isinstance(v, bool) else ("number", v)
        return f'    <!-- {c} -->\n    <property id="{i}" type="{kind}">{text}</property>\n'

    out["resources/settings/properties.xml"] = note.format("properties") + "".join(prop(*p) for p in d["props"]) + "</properties>\n"

    def lst(prop, title, entries, prompt=None):
        """A list in the phone app; entries "boolean" for a switch."""
        x = f'    <setting propertyKey="@Properties.{prop}" title="@Strings.{title}"' + (f' prompt="@Strings.{prompt}"' if prompt else "") + '>\n'
        if entries == "boolean":
            return x + '        <settingConfig type="boolean"/>\n    </setting>\n'
        x += '        <settingConfig type="list">\n'
        x += "".join(f'            <listEntry value="{v}">@Strings.{sid}</listEntry>\n' for v, sid in entries)
        return x + "        </settingConfig>\n    </setting>\n"

    out["resources/settings/settings.xml"] = note.format("settings") + "".join(lst(*one) for one in d["lists"]) + "</settings>\n"

    s = HEAD + d["editor_note"] + "    <watchface-config>\n        <styles>\n"
    s += "".join(f'            <style id="{i}" label="@Strings.{sid}"{" default=\"true\"" if i == 0 else ""}/>\n' for i, sid in enumerate(d["styles"]))
    s += "        </styles>\n        <accentColors>\n"
    s += "".join(f'            <color label="@Strings.Colour{n}"{" default=\"true\"" if i == 0 else ""}>{c}</color>\n' for i, (n, c) in enumerate(d["accents"]))
    s += "        </accentColors>\n" + d["editor"] + "    </watchface-config>\n</resources>\n"
    out["resources/configs/watchface.xml"] = s

    def ids(names):
        return "strings([" + ", ".join(f"Rez.Strings.{n}" for n in names) + "] as Array<ResourceId>)"

    def nums(values):
        if all(isinstance(v, bool) for v in values):
            return "[" + ", ".join(str(v).lower() for v in values) + "] as Array<Boolean>"
        return "[" + ", ".join(str(v) for v in values) + "] as Array<Number>"

    c = "// Generated by designs/gen_garden.py; regenerate, don't edit.\nimport Toybox.Lang;\nimport Toybox.WatchUi;\n\n"
    c += f"// {spec['name']}'s settings on the watch (Lib.WatchMenu, from getSettingsView): the\n"
    c += "// phone app's list, the same choices, writing the same properties\nmodule Choices {\n\n"
    c += "    function entries() as Array<Lib.WatchMenu.Entry> {\n        return [\n"
    c += ",\n".join(f"            [load(Rez.Strings.{title}), {'null' if key is None else chr(34) + key + chr(34)}, {ids(names)}, {nums(values)}]"
                    for title, key, names, values in d["menu"]) + "\n"
    c += "        ] as Array<Lib.WatchMenu.Entry>;\n    }\n\n"
    c += "    // The time's colours' names, for the daily look's title after a hold\n    const DAILY = ["
    c += ", ".join(f'"{n.upper()}"' for n, _ in TIME) + "] as Array<String>;\n\n" + d["choices"]
    c += "    function load(id as ResourceId) as String {\n        return WatchUi.loadResource(id) as String;\n    }\n\n"
    c += "    function strings(ids as Array<ResourceId>) as Array<String> {\n        var out = [] as Array<String>;\n"
    c += "        for (var i = 0; i < ids.size(); i++) {\n            out.add(load(ids[i]));\n        }\n        return out;\n    }\n}\n"
    out["source/Choices.mc"] = c
    return out


# The sample builds: (jungle, the page it keeps, what it shows)
SHOTS = (("sample", "flowershot", "16:20, 15,600 of 10,000 steps: the last stage, with its visitors"),
         ("sample-morning", "morningshot", "7:40, 900 steps: seedlings"),
         ("sample-midday", "middayshot", "12:10, 5,200 steps: young plants"),
         ("sample-goal", "goalshot", "15:05, 10,000 steps, the goal itself: in bud"),
         ("sample-night", "nightshot", "21:05, 15,600 steps: the last stage by night, fireflies"),
         ("sample-standby", "standbyshot", "16:21, 15,600 steps, held in standby: the flower's minute after"),
         ("sample-second", "secondshot", "15:30, 13,400 steps, in the face's second region: full flower"))
LAYOUT_MC = dict(terrarium="Terrarium.mc", landscape="Landscape.mc", wreath="Wreath.mc")
# size: the date and the readings sized for the wrist (Lib.Size); editor: whether the watch's own face editor has the face,
# where a frame is the face whole (Lib.Editor)
ANNOTATIONS = "garden;aod;look;watchmenu;ink;timing;size;editor"
LAYOUT_LIB = dict(terrarium="", landscape=";sun", wreath="")        # what a layout links besides: the Landscape's Sun


def fill(text, spec, g, d):
    """A template with the face's own set in."""
    menu = d["menu"]
    said = "the look, the region, the time's colour, what it grows with and the steps' goal" + (
        "" if len(menu) == 5 else f", and {len(menu) - 5} of its own")
    for key, value in (("@NAME@", spec["name"]), ("@BED@", spec.get("bed", "Plot")),
                       ("@WHAT@", spec.get("what") or WHAT[spec["layout"]] + THEN),
                       ("@TIME_Y@", f"{g['time_y']:.3f}"), ("@DIGITS@", f"{g['digits']:.3f}"),
                       ("@DATE_Y@", f"{g['date_y']:.3f}"), ("@DATE_EM@", f"{g['date_em']:.3f}"), ("@FLOWER_DAY@", "4"),
                       ("@ENTRIES@", str(len(menu))), ("@ENTRIES_SAID@", said),
                       ("@GROWS_AT@", str([m[1] for m in menu].index("Grows")))):
        text = text.replace(key, value)
    assert "@" not in text.replace("@Strings", "").replace("@Properties", "").replace("@Drawables", ""), "a place left unfilled"
    return text


def source(spec):
    """The face's Monkey C, jungles, launcher icon, device list and settings: {path under the app: text}."""
    g, d = geometry(spec), describe(spec)
    app = spec["app"]
    out = dict(settings(spec))
    for name in ("Bed.mc", "GardenView.mc", "GardenApp.mc", "GardenDelegate.mc", "Sample.mc"):
        out["source/" + name] = fill((MC / name).read_text(), spec, g, d)
    out["source/Plot.mc"] = fill((MC / LAYOUT_MC[spec["layout"]]).read_text(), spec, g, d)
    for name in ("GardenTests.mc", "PoolTests.mc"):
        out["tests/" + name] = fill((MC / name).read_text(), spec, g, d)
    if spec["layout"] == "landscape":                             # its Sun's day, which only it has
        out["tests/SunTests.mc"] = fill((MC / "SunTests.mc").read_text(), spec, g, d)
    for path, text in (spec.get("files") or {}).items():          # a face's own, over these
        out[path] = fill(text, spec, g, d)
    out["source/Plants.mc"] = plants_mc(spec)
    says = spec.get("says") or {}                         # what a day shows where a face flowers at another step count
    every = tuple((name, shot, says.get(name, what)) for name, shot, what in SHOTS)
    every += tuple(spec.get("shots", ()))                 # a face may add sample days of its own (and their pages)
    shots = [s for _, s, _ in every]
    j = "project.manifest = manifest.xml\n\n# Unit tests (tests/) are annotated (:test) and only compiled with --unit-test\nbase.sourcePath = source;tests\n\n"
    j += "# Shared code: the Lib barrel at the repo root (lib/). Only the annotated\n# sub-modules listed here are compiled into this app.\n"
    j += f"base.barrelPath = ../../lib/monkey.jungle\nbase.Lib.annotations = {spec.get('annotations', ANNOTATIONS + LAYOUT_LIB[spec['layout']])}\n\n"
    j += "# What a build leaves out: the sample days, which stand in for the clock and\n# the steps in the design captures and the store's pictures (Sample.mc):\n"
    j += "".join(f"#   {name}.jungle: {what}\n" for name, _, what in every)
    j += f'#     CIQ_JUNGLE="monkey.jungle;sample.jungle" scripts/build.sh {app} <device>\n# Normal builds leave the samples out.\n'
    j += "base.excludeAnnotations = sample;" + ";".join(shots) + "\n"
    out["monkey.jungle"] = j
    for name, keep, what in every:
        out[name + ".jungle"] = (f"# The sample build ({what}):\n#   CIQ_JUNGLE=\"monkey.jungle;{name}.jungle\" scripts/build.sh {app} <device>\n"
                                 "base.excludeAnnotations = live;" + ";".join(s for s in shots if s != keep) + "\n")
    out["devices.class"] = "PNG_ONLY\n" + WHY_PNG
    out["resources/drawables/launcher_icon.svg"] = (MC / f"launcher_{spec['layout']}.svg").read_text()
    out["resources/drawables/drawables.xml"] = (
        '<drawables xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" xsi:noNamespaceSchemaLocation="https://developer.garmin.com/downloads/connect-iq/resources.xsd">\n'
        "    <!-- SVG so the compiler scales it to each device's launcher size (65 px on 454, 60 px on 416) -->\n"
        '    <bitmap id="LauncherIcon" filename="launcher_icon.svg" dithering="none"/>\n</drawables>\n')
    return out


def manifest(spec):
    """A new face's manifest: its own id, its permissions; scripts/devices.py writes the watches."""
    perms = "".join(f"            <!-- {why} -->\n            <iq:uses-permission id=\"{p}\"/>\n"
                    for p, why in spec.get("permissions", PERMISSIONS[spec["layout"]]))
    return f"""<?xml version="1.0"?>
<iq:manifest version="3" xmlns:iq="http://www.garmin.com/xml/connectiq">
    <iq:application id="{uuid.uuid4().hex}" type="watchface" name="@Strings.AppName" entry="GardenApp" launcherIcon="@Drawables.LauncherIcon" minApiLevel="5.1.0">
        <iq:products>
        </iq:products>
        <iq:permissions>
{perms}        </iq:permissions>
        <iq:languages>
            <iq:language>eng</iq:language>
        </iq:languages>
        <iq:barrels>
            <iq:depends name="Lib" version="0.1.0"/>
        </iq:barrels>
    </iq:application>
</iq:manifest>
"""


def install(spec):
    """The face's source and settings into its app."""
    base = ROOT / "apps" / spec["app"]
    for rel, text in source(spec).items():
        (base / rel).parent.mkdir(parents=True, exist_ok=True)
        (base / rel).write_text(text)
    if not (base / "manifest.xml").exists():
        (base / "manifest.xml").write_text(manifest(spec))
        print(f"{spec['app']}: a new manifest; run scripts/devices.py for its watches")
    print(f"{spec['app']}: source, jungles and settings")


def write(spec):
    base = ROOT / "apps" / spec["app"]
    install(spec)
    total = 0
    for w in WIDTHS:
        files, _ = bake(spec, w)
        folder = base / f"resources-round-{w}x{w}"
        for kind in ("drawables", "jsonData"):          # nothing stale: these folders are this generator's alone
            if (folder / kind).exists():
                for old in (folder / kind).iterdir():
                    old.unlink()
        for rel, data in files.items():
            (base / rel).parent.mkdir(parents=True, exist_ok=True)
            (base / rel).write_bytes(data)
            total += len(data)
        print(f"{spec['app']} {w} px: {len(files)} files, {sum(len(d) for d in files.values()) // 1024} KB", flush=True)
    print(f"{spec['app']}: {total // 1024} KB of pictures in all")


def main(apps, argv):
    """The faces named, or all of `apps` ({app: spec})."""
    named = [a for a in argv if not a.startswith("--")]
    for app in named or apps:
        spec = dict(apps[app], app=app)
        if "--weigh" in argv:
            for w in (454, 360):
                files, _ = bake(spec, w)
                print(f"{app} {w} px: {len(files)} files, {sum(len(d) for d in files.values()) // 1024} KB")
        elif "--source" in argv:
            install(spec)
        else:
            write(spec)


if __name__ == "__main__":
    main(APPS, sys.argv[1:])
