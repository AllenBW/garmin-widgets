#!/usr/bin/env python3
"""Render the Vessel face (design #16) with sample readings: what
VesselView draws, from the same layout fractions.

    python3 -I designs/preview_vessel.py out.png [day|night|aod|bedside] [454|416|390|360] [style=0-2 accent=0-7|0xRRGGBB data=0-4 slots=a,b,c hours=14 minutes=38 alarm=0/1]

Slots name a reading kind each (preview_faces.KINDS): the hours' glass,
the minutes' glass, the foot. Prints the share of the round screen lit
(always-on must stay under 10 %). Approximate to a pixel or two: check the
real face with scripts/sim.sh.

On a screen under 454 px the words awake are grown for the wrist as
VesselView grows them (at the default text size): a glass's reading, the
date and the foot each take the first of their sizes that keeps EDGE inside
the rim at the line's edge nearer it (grown, the fēnix 8's pixels, the
plain share it had before), and the plain share where none does, as it
was. Standby keeps the plain share.
"""
import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))   # run with -I
from preview_faces import (BEDSIDE, DATA, QUIET, SS, Face, LABELS, accent_color, band, data_color, bell, digit_font, draw_icon,
                           font, glyph_mask, options, outline_of, paint, place, reading, rgb, scale, spaced, sun, word)

L = dict(
    digits=0.285, aod_digits=0.270,   # each row's digit height
    row_gap=0.040,                    # between the hours' and the minutes' ink
    ink_right=0.639,                  # the time's ink right edge
    mid=0.485,                        # the stack's centre, a touch over the screen's
    axis=0.430,                       # the date's and the foot's centre: the glasses' axis
    mark_gap=0.026, mark_w=0.018, mark_h=0.022,   # the waterline mark: a triangle pointing at the glass
    value_x=0.036,                    # from the mark's tip to the reading
    value_em=0.070, aod_value_em=0.060, unit=0.70,   # a unit's size, of the value's
    icon=0.040,
    full=0.96,                        # a glass this full is full
    date_y=0.112, date_em=0.050, track=0.007,   # the date's and the foot's
    date=0.85, aod_date=0.55,         # their share of the data colour
    foot_y=0.870,
    foot_sun=0.95, foot_sun_gap=0.014,   # the foot's small sun, in the foot's em, and the gap from it to the time
    bell_gap=0.048,                   # from the date's end to the alarm bell's centre
    night=0.85,                       # the colours after sunset
)
STYLES = ["BionicBold", "RobotoCondensedBold", "BionicMedium"]   # Bionic, Condensed, Rajdhani
DEFAULTS = dict(style=0, accent=0, data=0, slots=("temp", "heart", "sun"), alarm=1)
SAMPLES = {"day": dict(hours="14", minutes="38", date="SATURDAY 31", night=False),
           "night": dict(hours="21", minutes="05", date="SATURDAY 31", night=True)}
# Words sized for the wrist, as VesselView sizes them
EM_HEIGHT = 1.173                     # Roboto Condensed's height per em: the watch sizes a font by it
VALUE_MOST, DATE_MOST = 0.100, 0.090  # the most a reading's and the date's em grow to
CAPS = 0.72                           # Roboto Condensed's capitals' and digits' ink, in its em
EDGE = 0.015                          # the least room between a line and the screen's edge


def ems(em, most, size):
    """A word's ems in the order VesselView tries them on a `size` px
    screen: grown for the wrist (Lib.Size.screenGrow) to no more than
    `most`, the fēnix 8's pixels, the plain share; each only where its
    pixel height is under the one before, so one on 454 px and over."""
    if size >= 454:
        return [em]
    g = min((454 / size) ** 2, 1.35)
    out, last = [], None
    for e in (min(em * g, most), em * max(size, 454) / size, em):
        px = int(size * e * EM_HEIGHT)
        if last is None or px < last:
            out.append(e)
            last = px
    return out


def rim(face, y, margin):
    """The half-width of the round screen at canvas height y, less `margin` of the width."""
    r = face.size * SS / 2
    d = abs(y - r)
    return (math.sqrt(r * r - d * d) if d < r else 0.0) - face.px(margin)


def outer(face, y, em):
    """The line's edge nearer the rim: its capitals' top above the middle, their foot below."""
    half = face.px(em * CAPS / 2)
    return y - half if y < face.px(0.5) else y + half


def line_em(face, ax, y, text, sun, size):
    """The date's or the foot's em at canvas height y: the first of its
    sizes whose spaced line (and the sun's icon) keeps EDGE inside the rim
    on the left, at its edge nearer the rim, else the plain share."""
    chain = ems(L["date_em"], DATE_MOST, size)
    track = face.px(L["track"])
    for e in chain[:-1]:
        f = font("RobotoCondensedBold", e, size)
        tw = sum(face.width(f, ch) for ch in text) + track * (len(text) - 1)
        extra = face.px(e * L["foot_sun"]) * 1.04 + face.px(L["foot_sun_gap"]) if sun else 0.0
        if (tw + extra) / 2 <= rim(face, outer(face, y, e), EDGE) - (face.px(0.5) - ax):
            return e
    return chain[-1]


def render(path, mode="day", size=454, st=None):
    st = dict(DEFAULTS, **(st or {}))
    L.update({k[2:]: v / 1000 for k, v in st.items() if k.startswith("L_")})   # a look's sizes, in thousandths
    sm = dict(SAMPLES["night" if mode in ("night", "bedside") else "day"])
    for k in ("hours", "minutes"):
        if k in st:
            sm[k] = str(st[k]) if k == "hours" else f"{st[k]:02d}"
    night = sm["night"]
    thin = mode in ("aod", "bedside")
    face = Face(size)
    dim = (L["night"] if night else 1.0) * st.get("bright", 100) / 100
    data = scale(data_color(st), dim)
    accent = scale(accent_color(st), dim)
    if mode == "bedside":
        data = accent = BEDSIDE
    dh = face.px(L["aod_digits"] if thin else L["digits"])
    f = digit_font(face, STYLES[st["style"]], dh)
    gap = face.px(L["row_gap"])
    cy = face.px(L["mid"])
    quiet = scale(data, st.get("quiet", QUIET * 100) / 100)
    right = face.px(L["ink_right"])
    line = (3 if size >= 440 and st["style"] != 2 else 2) * SS
    for row, (text, color) in enumerate(((sm["hours"], data), (sm["minutes"], accent))):
        mid = cy - dh / 2 - gap / 2 if row == 0 else cy + dh / 2 + gap / 2
        x, base, box = place(face, f, text, right, mid)
        m = glyph_mask(face, f, text, x, base)
        if mode == "bedside":
            paint(face, outline_of(m, SS * 1.5), BEDSIDE)
            continue
        kind = st["slots"][row]
        value, unit, frac = reading(kind, night)
        gauge = frac is not None            # a reading with no range fills its glass, unmarked
        level = box[3] - (box[3] - box[1]) * (1.0 if frac is None or frac >= L["full"] else frac)
        if thin:
            paint(face, outline_of(m, SS * 1.5), scale(color, 0.8))
            paint(face, band(m, level - SS, level + 2 * SS), scale(color, 0.8))     # the waterline
        else:
            paint(face, outline_of(m, line), color)
            paint(face, band(m, level, face.img.size[1]), color)
        # the reading on its waterline, kept inside its glass's band; with no range, at its middle
        room = face.px(0.024)
        at = min(max(level if gauge else mid, box[1] + room), box[3] - room)
        c = scale(color, 0.55) if thin else color
        tx = right + face.px(L["mark_gap"])
        if gauge:
            mw, mh = face.px(L["mark_w"]), face.px(L["mark_h"])
            face.d.polygon([(tx, at), (tx + mw, at - mh / 2), (tx + mw, at + mh / 2)], fill=rgb(scale(c, 0.7)))
        vx = tx + face.px(L["value_x"])
        vem = L["value_em"]
        if not thin:     # the first of its sizes whose line ends EDGE inside the rim at its edge nearer it
            chain = ems(L["value_em"], VALUE_MOST, size)
            vem = chain[-1]
            for e in chain[:-1]:
                vf = font("RobotoCondensedBold", e, size)
                uf = font("RobotoCondensedBold", e * L["unit"], size)
                end = (vx + face.width(vf, value) + (face.width(uf, unit) + SS if unit else 0) + face.px(0.012)
                       + (face.width(uf, LABELS[kind]) if kind in LABELS else face.px(L["icon"])))
                if end <= face.px(0.5) + rim(face, outer(face, at, e), EDGE):
                    vem = e
                    break
        vf = font("RobotoCondensedBold", L["aod_value_em"] if thin else vem, size)
        uf = font("RobotoCondensedBold", vem * L["unit"], size)
        b = face.d.textbbox((0, 0), "0", font=vf, anchor="ls")
        vbase = at - (b[1] + b[3]) / 2
        face.text(vx, vbase, vf, value, c, "ls")
        end = vx + face.width(vf, value)
        if unit:
            face.text(end + SS, vbase, uf, unit, c, "ls")
            end += face.width(uf, unit) + SS
        s = face.px(L["icon"]) * (0.85 if thin else 1.0)
        ic = scale(quiet, 0.7) if thin else quiet
        if kind in LABELS:
            face.text(end + face.px(0.012), at, uf, LABELS[kind], ic, "lm")
        else:
            draw_icon(face, kind, end + face.px(0.012) + s / 2, at, s, ic, night, True)
    ax = face.px(L["axis"])
    if mode == "bedside":
        if st["alarm"]:
            bell(face, ax, face.px(L["date_y"]), face.px(0.036), BEDSIDE)
        return face.done(path)
    # the date and the foot in the data colour, a little quieter: the accent is the minutes'
    dem = L["date_em"] if thin else line_em(face, ax, face.px(L["date_y"]), sm["date"], False, size)
    df = font("RobotoCondensedBold", dem, size)
    date_c = scale(data, L["aod_date"] if thin else L["date"])
    w = spaced(face, ax, face.px(L["date_y"]), df, sm["date"], date_c, face.px(L["track"]))
    if st["alarm"]:
        bell(face, ax + w / 2 + face.px(L["bell_gap"]), face.px(L["date_y"]), face.px(0.030), date_c)
    if not thin:
        kind = st["slots"][2]
        value, unit, _ = reading(kind, night)
        text = value + unit
        wd = LABELS.get(kind) or word(kind, night)
        if kind in ("app", "vo2"):
            text = (wd + " " + text) if wd else text
        elif wd:
            text = text + " " + wd
        fy, track = face.px(L["foot_y"]), face.px(L["track"])
        fem = line_em(face, ax, fy, text, kind == "sun", size)
        df = font("RobotoCondensedBold", fem, size)
        if kind == "sun":    # a small rising or setting sun before the time, never the word
            s = face.px(fem * L["foot_sun"])
            room = s * 1.04 + face.px(L["foot_sun_gap"])
            tw = sum(face.width(df, ch) for ch in text) + track * (len(text) - 1)
            left = ax - (room + tw) / 2
            sun(face, left + s * 0.52, fy, s, quiet, rise=night)
            spaced(face, left + room, fy, df, text, quiet, track, anchor="l")
        else:
            spaced(face, ax, fy, df, text, quiet, track)
    return face.done(path)


if __name__ == "__main__":
    out = sys.argv[1] if len(sys.argv) > 1 else "vessel.png"
    mode = sys.argv[2] if len(sys.argv) > 2 else "day"
    size = int(sys.argv[3]) if len(sys.argv) > 3 else 454
    lit = render(out, mode, size, options(sys.argv[4:], {}))
    print(f"{out}: {lit * 100:.1f} % of the screen lit")
