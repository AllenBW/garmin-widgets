#!/usr/bin/env python3
"""What the watch will show of a Texture face, from the very classes and
palettes designs/gen_texture.py makes for it: every colouring at rest, the
looks (high visibility in three colours, low light), the flutter from one
colouring to the next as the watch draws it (group after group of the
texture's classes blended over to the new colouring), and standby with the
share of the screen it lights.

    tools/venv/bin/python -I designs/preview_texture.py [face ...] [--width 454] [--out DIR]

writes <face>-<width>.png (default: texture-preview in the temporary folder).
"""
import sys
import tempfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import numpy as np                              # noqa: E402
from PIL import Image, ImageDraw, ImageFont     # noqa: E402

import gen_texture as G                         # noqa: E402

TIME = (12, 38)


def sheet(key, w):
    face = G.FACES[key]
    digits = G.places(*TIME)
    ground, awake, standby, worst = G.pictures(key, w)
    G.check(key, w, ground, awake)
    idx = G.compose(w, ground, awake, digits)
    looks = len(face["looks"])
    moments = [int(G.flutter_lasts(key) * f) for f in (0.20, 0.40, 0.60, 0.80)]
    pad, foot = 14, 30
    out = Image.new("RGB", (pad + 4 * (w + pad), pad + 4 * (w + foot + pad)), (9, 9, 11))
    d = ImageDraw.Draw(out)
    font = ImageFont.truetype(str(G.ROOT / "designs" / "fonts" / "Antonio[wght].ttf"), 20)

    def put(col, row, im, says):
        x, y = pad + col * (w + pad), pad + row * (w + foot + pad)
        out.paste(im, (x, y))
        d.text((x + w / 2, y + w + 4), says, font=font, fill=(200, 200, 208), anchor="ma")

    for i in range(min(looks, 4)):
        put(i, 0, G.shown(key, idx, i), "%s: %s" % (face["name"], face["looks"][i][0]))
    for i, t in enumerate(moments):
        put(i, 1, G.flutter(key, idx, w, 0, 1, t), "the flutter at %d ms, to %s" % (t, face["looks"][1][0]))
    still = np.zeros((w, w), np.uint8)
    lay = G.layout(w)
    for p, dgt in digits.items():
        x0, y0, x1, y1 = lay["boxes"][p]
        still[y0:y1, x0:x1] = standby[p][dgt]
    lit = (still > 0).sum() / (np.pi * (w / 2) ** 2)
    put(0, 2, Image.fromarray(np.array(G.standby_palette(), np.uint8)[still], "RGB"),
        "standby: %.1f %% lit now, %.1f %% at the fullest time" % (lit * 100, worst * 100))
    alone = G.compose(w, ground, awake, G.places(9, 7, True))
    put(1, 2, G.shown(key, alone, min(2, looks - 1)), "an hour alone: %s" % face["looks"][min(2, looks - 1)][0])
    put(2, 2, G.shown(key, G.compose(w, ground, awake, G.places(20, 59)), min(3, looks - 1)), "20:59: %s" % face["looks"][min(3, looks - 1)][0])
    put(3, 2, G.shown(key, idx, 0, 1), "one of the flutter's palettes, whole")
    for i, (name, *_) in enumerate(G.SPECIAL):
        put(i, 3, G.shown(key, idx, looks + i), "the look: %s" % name.lower())
    return out


def main():
    args = sys.argv[1:]
    w = int(args[args.index("--width") + 1]) if "--width" in args else 454
    where = Path(args[args.index("--out") + 1]) if "--out" in args else Path(tempfile.gettempdir()) / "texture-preview"
    keys = [a for a in args if a in G.FACES] or list(G.FACES)
    where.mkdir(parents=True, exist_ok=True)
    for key in keys:
        sheet(key, w).save(where / ("%s-%d.png" % (key, w)))
        print(key, w, where / ("%s-%d.png" % (key, w)))


if __name__ == "__main__":
    main()
