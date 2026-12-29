# Contact sheet of every Stretching God stretch, drawn from the same tables
# the watch uses (quantised angles, the same framing), the start pose as a
# ghost behind the stretch, the stretched muscle in the accent:
#   python3 -I designs/preview_stretch.py out.png [stretch_id ...]
# or, with --frames, a filmstrip a stretch: the move at nine points of its
# blend (of its whole round, for a move that goes round) in the watch's arithmetic, to look for a body moving as no body can
# (a range-of-motion check walks the same frames by number):
#   python3 -I designs/preview_stretch.py --frames out.png [stretch_id ...]
# Pillow lives in a scratchpad venv (see the watch-face-review skill).
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from PIL import Image, ImageDraw, ImageFont
import gen_stretch as G
import stretch_catalogue as C

FONT = os.path.expanduser("~/Library/Application Support/Garmin/ConnectIQ/Fonts/RobotoCondensed-Bold.ttf")
SS = 4
SIZE = 454
WHITE, FAR, GHOST, ACCENT, GRAY = (235, 235, 230), (122, 122, 122), (80, 80, 80), (255, 138, 76), (158, 158, 158)
LIMBS = [("ho", "kn", "th"), ("kn", "an", "sh"), ("an", "to", "foot"), ("so", "el", "ua"), ("el", "ha", "fa")]


def figure(d, st, t, near, far, accent, cx, ground, bw, bh, mirror=False):
    """StretchFigure.draw, in Python."""
    front = bool(st["flags"] & G.F_FRONT)
    ang, girdle = G.pose_at(st, t)
    j = G.placed(st, ang, girdle)
    lift, x0, x1, top = G.frame(st)
    s = min(bw / (x1 - x0), bh / top)
    mid = (x0 + x1) / 2
    dirn = -s if mirror else s
    xy = {k: (cx + (x - mid) * dirn, ground - (y - lift) * s) for k, (x, y) in j.items()}
    pen = max(3 * SS, 0.052 * s)
    ghost = accent is None
    if ghost:
        pen *= 0.6   # a thin guide, as StretchFigure draws it
    if front:
        far = near
    tg = set() if ghost else set(st["targets"])
    accent = accent or near

    def seg(a, b, c, w):
        w = int(round(w))
        d.line([xy[a], xy[b]], fill=c, width=w)
        for p in (xy[a], xy[b]):
            d.ellipse([p[0] - w / 2, p[1] - w / 2, p[0] + w / 2, p[1] + w / 2], fill=c)

    if st["flags"] & G.F_WALL and not ghost:
        wx = cx + ((x0 - 0.03 if G.wall_back(st) else x1 + 0.03) - mid) * dirn
        d.line([(wx, ground), (wx, ground - 0.95 * s)], fill=far, width=int(max(2 * SS, pen / 2)))
    if st["flags"] & G.F_CHAIR:
        for (ax, ay), (bx, by) in G.chair(j):
            d.line([(cx + (ax - mid) * dirn, ground - (ay - lift) * s), (cx + (bx - mid) * dirn, ground - (by - lift) * s)],
                   fill=GHOST if ghost else FAR, width=int(pen * 0.5))

    def limbs(side, col):
        for a, b, name in LIMBS:
            hit = side + name in tg
            seg(side + a, side + b, accent if hit else col, pen * (0.8 if name == "foot" else 1) * (1.25 if hit else 1))

    # hips going round: the dot, behind the figure on the half that passes behind
    orbit = st.get("orbit") and not ghost
    if orbit:
        across, down, ahead = G.orbit(t - G.LOOP if t >= G.LOOP else t / 2)
        ox = (xy["nan"][0] + xy["fan"][0]) / 2 + across * dirn
        oy = xy["hip"][1] + down * s
        if not ahead:
            r = max(3 * SS, pen * 0.6)
            d.ellipse([ox - r, oy - r, ox + r, oy + r], fill=FAR)
    limbs("f", far)
    if front:
        seg("nso", "fso", near, pen)
        seg("nho", "fho", near, pen)
    tc = accent if "torso" in tg else near
    seg("hip", "mid", tc, pen * (1.6 if "torso" in tg else 1.3))
    seg("mid", "sh", tc, pen * (1.6 if "torso" in tg else 1.3))
    seg("sh", "head", accent if "neck" in tg else near, pen * (1.0 if "neck" in tg else 0.8))
    hx, hy = xy["head"]
    r = G.R_HEAD * s
    d.ellipse([hx - r, hy - r, hx + r, hy + r], fill=near)
    if G.nose_shows(ang, front):
        nx, ny = xy["nose"]
        rn = r * G.R_NOSE
        d.ellipse([nx - rn, ny - rn, nx + rn, ny + rn], fill=near)
    limbs("n", near)
    if orbit and ahead:
        r = max(4 * SS, pen * 0.7)
        d.ellipse([ox - r, oy - r, ox + r, oy + r], fill=accent)
    return lift > 0, pen


def panel(st):
    W = SIZE * SS
    im = Image.new("RGB", (W, W), (0, 0, 0))
    d = ImageDraw.Draw(im)
    ground = int(0.66 * W)
    args = (W // 2, ground, int(0.56 * W), int(0.42 * W))
    figure(d, st, 0.0, GHOST, GHOST, None, *args)
    closeup, pen = figure(d, st, 1.0, WHITE, FAR, ACCENT, *args)
    if closeup:
        d.rectangle([0, ground + pen, W, W], fill=(0, 0, 0))
    elif not st["top"]:
        d.line([(0.2 * W, ground + 2 * SS), (0.8 * W, ground + 2 * SS)], fill=GHOST, width=2 * SS)
    f = ImageFont.truetype(FONT, int(0.06 * W))
    small = ImageFont.truetype(FONT.replace("Bold", "Regular"), int(0.042 * W))
    d.text((W / 2, 0.15 * W), st["name"].upper(), font=f, fill=WHITE, anchor="mm")
    kind = f"{st['dose']} reps" if st["kind"] == G.KIND_REPS else f"hold {st['dose']} s"
    sided = " · each side" if st["flags"] & G.F_SIDED else ""
    d.text((W / 2, 0.21 * W), st["id"] + " · " + kind + sided, font=small, fill=GRAY, anchor="mm")
    for k, c in enumerate(st["cues"]):
        d.text((W / 2, (0.75 + 0.055 * k) * W), c, font=small, fill=WHITE if k else GRAY, anchor="mm")
    im = im.resize((SIZE, SIZE), Image.LANCZOS)
    m = Image.new("L", (SIZE, SIZE), 0)
    ImageDraw.Draw(m).ellipse([0, 0, SIZE - 1, SIZE - 1], fill=255)
    out = Image.new("RGB", (SIZE, SIZE), (30, 30, 30))
    out.paste(im, (0, 0), m)
    return out


STEPS = 9


def strip(st, cell=240):
    """One stretch at STEPS points of its blend, the start pose ghosted behind each."""
    W = cell * SS
    im = Image.new("RGB", (W * STEPS, W + 30 * SS), (0, 0, 0))
    d = ImageDraw.Draw(im)
    ground = int(0.82 * W) + 30 * SS
    f = ImageFont.truetype(FONT, 20 * SS)
    d.text((8 * SS, 4 * SS), st["id"], font=f, fill=WHITE)
    for k in range(STEPS):
        # a move that goes round is shown all the way round, back to its start
        t = G.LOOP + k / (STEPS - 1) if st.get("loop") else k / (STEPS - 1)
        args = (k * W + W // 2, ground, int(0.84 * W), int(0.74 * W))
        if k:
            figure(d, st, 0.0, GHOST, GHOST, None, *args)
        closeup, pen = figure(d, st, t, WHITE, FAR, ACCENT, *args)
        if not st["top"] and not closeup:
            d.line([(k * W + 0.05 * W, ground + 2 * SS), (k * W + 0.95 * W, ground + 2 * SS)], fill=GHOST, width=2 * SS)
        small = ImageFont.truetype(FONT.replace("Bold", "Regular"), 16 * SS)
        d.text((k * W + W // 2, 4 * SS), f"round {t - G.LOOP:.2f}" if st.get("loop") else f"t={t:.2f}",
               font=small, fill=GRAY, anchor="ma")
        if k:
            d.line([(k * W, 30 * SS), (k * W, im.height)], fill=(40, 40, 40), width=SS)
    return im.resize((im.width // SS, im.height // SS), Image.LANCZOS)


def frames(out, sts):
    rows = [strip(st) for st in sts]
    sheet = Image.new("RGB", (rows[0].width, sum(r.height + 6 for r in rows)), (30, 30, 30))
    y = 0
    for r in rows:
        sheet.paste(r, (0, y))
        y += r.height + 6
    sheet.save(out)
    print(out, len(sts), "stretches,", STEPS, "frames each")


def main():
    if sys.argv[1] == "--frames":
        want = sys.argv[3:]
        frames(sys.argv[2], [s for s in C.STRETCHES if not want or s["id"] in want])
        return
    out = sys.argv[1]
    want = sys.argv[2:]
    sts = [s for s in C.STRETCHES if not want or s["id"] in want]
    cols = min(5, len(sts))
    rows = (len(sts) + cols - 1) // cols
    sheet = Image.new("RGB", (cols * (SIZE + 8), rows * (SIZE + 8)), (30, 30, 30))
    for i, st in enumerate(sts):
        sheet.paste(panel(st), ((i % cols) * (SIZE + 8) + 4, (i // cols) * (SIZE + 8) + 4))
    sheet.save(out)
    print(out, len(sts), "stretches")


if __name__ == "__main__":
    main()
