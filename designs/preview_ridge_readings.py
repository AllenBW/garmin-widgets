#!/usr/bin/env python3
"""Ridge's store images, and the readings by name. Ridge and its readings are
drawn by designs/preview_ridge.py (the whole face since round 5b: the row
of two, the third reading and the words in the scene); this keeps the
store's screens and cover, and the old command line.

    tools/venv/bin/python -I designs/preview_ridge_readings.py out.png [w=454] [time=10:37] [set=0] [look=0]
            [left=heart] [right=temperature] [line=sun] [standby]
    tools/venv/bin/python -I designs/preview_ridge_readings.py --sheet out.png    preview_ridge.py's sheet
    tools/venv/bin/python -I designs/preview_ridge_readings.py --check            standby's lit share at every size, every set
    tools/venv/bin/python -I designs/preview_ridge_readings.py --store <captures>  the store's screens and the cover, from
            the simulator's captures of the sample builds (<device>-<jungle>.png, fēnix 8 47 mm), into docs/store

Readings by name: preview_ridge.READINGS (heart, temperature, altitude,
steps, battery, body, pressure, calendar, the widest, none); for the line,
sun is the Sun's count beside its arc.
"""
import sys
from pathlib import Path

from PIL import Image, ImageDraw

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))                                   # run with -I
import preview_ridge as pr                                      # noqa: E402

READINGS = pr.READINGS
STORE = HERE.parent / "docs" / "store"
SCREENS = [("sample", "screen"), ("sample-glow", "golden"), ("sample-night", "night"), ("sample-chosen", "chosen")]


def face(st, left="heart", right="temperature", alt=False, line="sun"):
    st.left, st.right, st.line = left, right, line
    return pr.face(st)


def round_screen(img):
    """A capture as the store takes a screen: the display cut round, on black"""
    w = img.width
    m = Image.new("L", (w * 4, w * 4), 0)
    ImageDraw.Draw(m).ellipse((0, 0, w * 4 - 1, w * 4 - 1), fill=255)
    out = Image.new("RGB", (w, w), (0, 0, 0))
    out.paste(img.convert("RGB"), (0, 0), m.resize((w, w), Image.LANCZOS))
    return out


def cover(screen):
    """Ridge's cover: the 10:37 screen on a 500 px black square"""
    out = Image.new("RGB", (500, 500), (0, 0, 0))
    out.paste(screen, ((500 - screen.width) // 2, (500 - screen.height) // 2))
    return out


def store(captures):
    """docs/store/ridge-*.jpg from the sample builds' captures"""
    for jungle, name in SCREENS:
        img = round_screen(Image.open(captures / ("fenix847mm-%s.png" % jungle)))
        assert img.size == (454, 454)
        out = STORE / ("ridge-%s.jpg" % name)
        img.save(out, quality=90)
        print(out, out.stat().st_size)
    c = cover(round_screen(Image.open(captures / "fenix847mm-sample.png")))
    out = STORE / "ridge-cover.jpg"
    c.save(out, quality=92)
    print(out, out.stat().st_size)


def main(argv):
    if "--sheet" in argv:
        return pr.sheet(argv[argv.index("--sheet") + 1])
    if "--check" in argv:
        sys.exit(0 if pr.check() else 1)
    if "--store" in argv:
        return store(Path(argv[argv.index("--store") + 1]))
    return pr.main(argv)


if __name__ == "__main__":
    main(sys.argv[1:])
