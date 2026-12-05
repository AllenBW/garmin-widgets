"""Burp's one screen, the Sides look (design #62), with sample feeds.

Her two sides as an enormous L and R: the one she is on filled, the one
that is next outlined. The time of day at the top, the timer under it.
The letters are the touch targets, half the screen each, so a knuckle,
a chin or a nose will do; the top band and the gutter between them do the
picked thing (as the top button does); while feeding a double tap
anywhere is Burp, so a brush does nothing; the band at the foot is Bottle
between feeds.

Round the edge, the ring (BurpRing): a dim track and on it, clockwise from
twelve, whatever is going on. Something with an end drains or fills (a
side's set time, a burp, a pause's 15 minutes, the time to the next feed's
reminder); a count up has none, so it is a sweep going round once a
minute, its tail fading. The buttons' arcs sit in gaps cut in it.

Every fraction here is BurpView's (LAYOUT); change them together.

    tools/venv/bin/python -I designs/preview_burp.py <outdir> [night=1] [size=454]

Writes each state at the size (1x and 2x), touch.png (the touch zones
over the states), and sheet.png.
"""
import math, sys
from pathlib import Path
from PIL import Image, ImageDraw
sys.path.insert(0, str(Path(__file__).resolve().parent))
from preview_faces import SS, Face, font, glyph_mask, ink_box, options, outline_of, paint, rgb, sheet, spaced

OUT = Path(sys.argv[1]); OUT.mkdir(parents=True, exist_ok=True)
OPT = options(sys.argv[2:], dict(night=0, size=454, words=1))
W = int(OPT["size"])

# The colours: day, and night (a dim ember that keeps the room dark).
# Amber means a burp and nothing else.
DAY = dict(ink=0xF2ECE2, milk=0xF2D9A0, burp=0xFFB84D, quiet=0x8A8A8A, dim=0x5A5A5A, cue=0xB8B2A8, stroke=0.009)
NIGHT = dict(ink=0xD8573A, milk=0xC04A30, burp=0xC08A30, quiet=0x9A3A26, dim=0x642618, cue=0x9A3A26, stroke=0.014)
C = NIGHT if int(OPT["night"]) else DAY

# BurpView.LAYOUT: fractions of the screen. One axis (x) for the clock,
# label, timer and foot, left of centre: the buttons' words are on the right.
L = dict(
    x=0.5,                              # centred: the buttons' words show only for a moment (words=0 draws without them)
    clock_y=0.075, clock_em=0.050,      # the time of day: a status line, untracked
    label_y=0.18, label_em=0.050,       # small capitals and their digits, all tracked by TRACK
    hero_y=0.30, hero_em=0.22, unit_em=0.075,   # the timer; a unit beside a duration that is not running
    left_x=0.325, right_x=0.675, letters_base=0.81, letters_em=0.53,   # a mirror about the middle
    had_y=0.425, had_em=0.042,          # NEXT, or the minutes had, over a letter's left edge
    foot_y=0.943, foot_em=0.046,        # BOTTLE between feeds
    ring_w=0.024, ring_track=0.005,     # BurpRing: the ring round the edge, and its track
    split=0.5,                          # touch: left of this is Left, right of it is Right (the letters' gap)
    gutter=0.05,                        # touch: within this of the split, the picked thing
    top=0.40,                           # touch: above this, the picked thing (Undo just after a save)
    foot=0.865,                          # touch: below this, Bottle between feeds
)

# The moment: 21:14, fed at 19:54 (12 on the left, 7 on the right)
CLOCK = "9:14"
# ring: ("sweep", seconds on the side) for a count up; ("arc", the fraction
# of the ring, its colour) for anything with an end
STATES = [
    dict(name="home", label="SINCE FED", hero=[("1", 1), ("H", 0), ("20", 1)], next="R", foot="BOTTLE", start="RIGHT"),
    dict(name="home-reminder", label="SINCE FED", hero=[("1", 1), ("H", 0), ("20", 1)], next="R", foot="BOTTLE", start="RIGHT",
         ring=("arc", 80 / 180, "milk")),                           # a feed reminder at 3 hours: filling towards it
    dict(name="feed-left", label="LEFT SIDE", hero="4:12", on="L", start="BURP", ring=("sweep", 32)),
    dict(name="countdown", label="LEFT · 10 MIN", hero="5:48", on="L", start="BURP", ring=("arc", 348 / 600, "milk")),
    dict(name="burp", label="BURP", hero="1:12", next="R", start="RIGHT", had={"L": 12}, burp=0.6, ring=("arc", 0.6, "burp")),
    dict(name="feed-right", label="19 MIN IN ALL", hero="6:40", on="R", start="BURP", had={"L": 12}, ring=("sweep", 40)),
    # a pause: her side's own number held where it stopped, the pause's length beside the word
    dict(name="paused", label="PAUSED · 0:48", hero="6:40", paused="R", next="R", start="RIGHT", had={"L": 12},
         ring=("arc", 1 - 48 / 900, "quiet")),
    dict(name="bottle", label="BOTTLE", hero="9:05", on="B", start="BURP", ring=("sweep", 5)),
    dict(name="saved", label="SAVED · UNDO", hero=[("19", 1), ("MIN", 0)], next="L", foot="BOTTLE", start="LEFT", undo=True),
]


def f(name, em):
    return font(name, em, W)


def px(frac):
    return frac * W * SS


def polar(r, bearing):
    a = math.radians(bearing)
    return (px(0.5 + r * math.sin(a)), px(0.5 - r * math.cos(a)))


TRACK = 0.005     # one tracking for every small capital and digit; only the clock is untracked


def caps(face, x, y, s, color, em, anchor="m"):
    return spaced(face, px(x), px(y), f("RobotoCondensedRegular", em), s, color, px(TRACK), anchor)


def ring_box():
    """The ring's outer edge: a pixel in from the screen's."""
    return (SS, SS, px(1) - SS, px(1) - SS)


def ring_pen():
    return int(px(L["ring_w"])) + SS


def mix(a, b, k):
    """`a` taken a fraction k of the way to `b`, channel by channel (BurpRing.mix)."""
    return tuple(int(x + (y - x) * k) for x, y in zip(rgb(a), rgb(b)))


def ring(face, spec):
    """BurpRing: the track, and on it an arc from twelve or a sweep."""
    pen = ring_pen()
    thin = int(px(L["ring_track"])) + SS
    inset = SS + (pen - thin) / 2
    face.d.ellipse((inset, inset, px(1) - inset, px(1) - inset), outline=rgb(C["dim"]), width=thin)
    if spec[0] == "sweep":
        head = (spec[1] % 60) * 6          # a second hand's place, as a bearing
        for i in range(10):
            face.d.arc(ring_box(), head - 6 * (i + 1) - 90, head - 6 * i - 90, fill=mix(C["milk"], C["dim"], i / 10), width=pen)
    else:
        degrees = int(360 * min(1.0, spec[1]))
        if degrees >= 1:
            face.d.arc(ring_box(), -90, degrees - 90, fill=rgb(C[spec[2]]), width=pen)


def cue(face, bearing, word, color, inset=0.0):
    """BurpRing.button and .word: the button's arc on the ring's own band, in a gap cut in it (3 degrees of
    black each side), and its word just inside on a black pill that hugs its capitals, as much room all round."""
    face.d.arc((-3 * SS, -3 * SS, px(1) + 3 * SS, px(1) + 3 * SS), bearing - 14 - 90, bearing + 14 - 90, fill=(0, 0, 0),
               width=ring_pen() + 5 * SS)
    face.d.arc(ring_box(), bearing - 11 - 90, bearing + 11 - 90, fill=rgb(color), width=ring_pen())
    if not int(OPT["words"]):
        return
    fnt = f("RobotoCondensedRegular", 0.046)
    x, y = polar(0.455 - inset, bearing)
    w = face.width(fnt, word)
    pad = px(0.011) + SS
    half = px(0.046 * 0.711) / 2 + pad
    face.d.rounded_rectangle((x - px(0.02) - w - pad, y - half, x - px(0.02) + pad, y + half), radius=half, fill=(0, 0, 0))
    face.text(x - px(0.02), y, fnt, word, C["cue"], "rm")


def pill(face, x, y, s, em, color):
    """An outlined pill round a word that can be touched."""
    fnt = f("RobotoCondensedRegular", em)
    w = sum(face.width(fnt, ch) for ch in s) + px(TRACK) * (len(s) - 1)
    face.d.rounded_rectangle((px(x) - w / 2 - px(0.035), px(y) - px(0.03), px(x) + w / 2 + px(0.035), px(y) + px(0.03)),
                             radius=px(0.03), outline=rgb(color), width=int(px(0.004)))


def letter(face, ch, x, color, filled):
    fnt = f("BionicBold", L["letters_em"])
    m = glyph_mask(face, fnt, ch, px(x) - face.width(fnt, ch) / 2, px(L["letters_base"]))
    paint(face, m if filled else outline_of(m, px(C["stroke"])), color)
    return m.getbbox()


def hero(face, parts, color):
    """A duration with its unit: big digits, small capitals between, on one baseline."""
    if isinstance(parts, str):
        face.text(px(L["x"]), px(L["hero_y"]), f("BionicBold", L["hero_em"]), parts, color)
        return
    big, small = f("BionicBold", L["hero_em"]), f("RobotoCondensedBold", L["unit_em"])
    gap = px(0.022)                     # between the inks, not the advances: "1 H 20", never "1 H20"
    inks = [ink_box(big if b else small, s) for s, b in parts]
    total = sum(i[2] - i[0] for i in inks) + gap * (len(parts) - 1)
    x = px(L["x"]) - total / 2
    base = px(L["hero_y"]) + face.d.textbbox((0, 0), "0", font=big, anchor="mm")[3]
    for (s, b), i in zip(parts, inks):
        face.d.text((x - i[0], base), s, font=big if b else small, fill=rgb(color if b else C["quiet"]), anchor="ls")
        x += i[2] - i[0] + gap


def draw(st):
    face = Face(W)
    on = st.get("on")
    face.text(px(L["x"]), px(L["clock_y"]), f("RobotoCondensedBold", L["clock_em"]), CLOCK, C["quiet"])
    label_c = C["burp"] if st.get("burp") else (C["ink"] if st.get("undo") else C["quiet"])
    if st.get("undo"):
        pill(face, L["x"], L["label_y"], st["label"], L["label_em"], C["dim"])      # touchable, as BOTTLE is
    caps(face, L["x"], L["label_y"], st["label"], label_c, L["label_em"])
    hero_c = C["burp"] if st.get("burp") else (C["quiet"] if st.get("paused") else C["ink"])
    hero(face, st["hero"], hero_c)
    for ch, x in (("L", L["left_x"]), ("R", L["right_x"])):
        feeding = on == ch
        nxt = st.get("next") == ch
        paused = st.get("paused") == ch
        box = letter(face, ch, x, C["dim"] if paused else (C["milk"] if (feeding or nxt) else C["dim"]), feeding or paused)
        if paused:
            letter(face, ch, x, C["milk"], False)     # and the cream outline: it is what the top button resumes
        over = "NEXT" if nxt else (f"{st['had'][ch]} MIN" if st.get("had", {}).get(ch) and not feeding else "")
        if over:
            left = box[0] / SS / W
            caps(face, left, L["had_y"], over, C["milk"] if nxt else C["quiet"], L["had_em"], anchor="l")
    if on == "B":
        # filled, as the letter she is on is: a bar across the foot
        y0 = L["foot"] + 0.01
        half = px(math.sqrt(0.25 - (y0 - 0.5) ** 2) - 0.03)
        face.d.rounded_rectangle((px(0.5) - half, px(y0), px(0.5) + half, px(1.1)), radius=px(0.04), fill=rgb(C["milk"]))
        mask = Image.new("L", face.img.size, 0)
        ImageDraw.Draw(mask).ellipse((0, 0, face.img.size[0] - 1, face.img.size[1] - 1), fill=255)
        face.img = Image.composite(face.img, Image.new("RGB", face.img.size, (0, 0, 0)), mask)
        face.d = ImageDraw.Draw(face.img)
        caps(face, 0.5, L["foot_y"] - 0.02, "BOTTLE", 0x000000, L["foot_em"])     # clear of the band below
        # the bar ends short of the ring: a black band over its place and a little inside it (BurpRing.clear)
        band = ring_pen() + int(px(0.014)) + 2 * SS
        face.d.ellipse((0, 0, px(1), px(1)), outline=(0, 0, 0), width=band)
    elif st.get("foot"):
        pill(face, L["x"], L["foot_y"] - 0.008, st["foot"], L["foot_em"], C["dim"])
        caps(face, L["x"], L["foot_y"] - 0.008, st["foot"], C["quiet"], L["foot_em"])
    if st.get("ring"):
        ring(face, st["ring"])
    cue(face, 58, st["start"], C["ink"])
    if st["name"] not in ("home", "saved"):
        cue(face, 123, "MENU", C["quiet"])
    return face


ZONES = dict(home=[("PICKED", "t"), ("PICKED", "g"), ("LEFT", "l"), ("RIGHT", "r"), ("BOTTLE", "f")],
             burp=[("PICKED", "t"), ("PICKED", "g"), ("LEFT", "l"), ("RIGHT", "r")],
             saved=[("UNDO", "t"), ("PICKED", "g"), ("LEFT", "l"), ("RIGHT", "r"), ("BOTTLE", "f")])
ZONES["paused"] = ZONES["burp"]
TINT = dict(l=(90, 200, 200), r=(255, 138, 112), f=(242, 217, 160), t=(255, 184, 77), g=(255, 184, 77), all=(255, 184, 77))


def touch(path, st):
    """The touch zones over a state, as BurpView.tap reads them."""
    base = Image.open(path).convert("RGB")
    s = base.width
    over = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    d = ImageDraw.Draw(over)
    lab = font("RobotoCondensedBold", 0.055, s // SS)
    zones = ZONES.get(st["name"], [("TAP TAP: BURP", "all")])
    lo, hi = L["split"] - L["gutter"], L["split"] + L["gutter"]
    bottom = L["foot"] if any(z == "f" for _, z in zones) else 1.0
    boxes = dict(all=(0, 0, s, s), l=(0, s * L["top"], s * lo, s * bottom), r=(s * hi, s * L["top"], s, s * bottom),
                 g=(s * lo, s * L["top"], s * hi, s * bottom), f=(0, s * L["foot"], s, s), t=(0, 0, s, s * L["top"]))
    for word, z in zones:
        box = boxes[z]
        d.rectangle(box, fill=TINT[z] + (70,), outline=TINT[z] + (220,), width=3)
        if word and z != "g":
            d.text(((box[0] + box[2]) / 2, (box[1] + box[3]) / 2 + (s * 0.1 if z == "all" else 0)), word,
                   font=lab, fill=TINT[z] + (255,), anchor="mm", stroke_width=3, stroke_fill=(0, 0, 0, 255))
    mask = Image.new("L", (s, s), 0)
    ImageDraw.Draw(mask).ellipse((0, 0, s - 1, s - 1), fill=255)
    out = base.copy()
    out.paste(Image.alpha_composite(base.convert("RGBA"), over).convert("RGB"), (0, 0), mask)
    out.save(str(path).replace(".png", "-touch.png"))


items, zones = [], []
for st in STATES:
    path = OUT / f"{st['name']}.png"
    lit = draw(st).done(path)
    items.append((path, f"{st['name']} · {lit:.0%} lit"))
    if st["name"] in ("home", "feed-right", "burp", "saved"):
        touch(path, st)
        zones.append((Path(str(path).replace(".png", "-touch.png")), st["name"] + ": touch"))
sheet(OUT / "sheet.png", items, cols=4)
sheet(OUT / "touch.png", zones, cols=4)
print(OUT / "sheet.png")
