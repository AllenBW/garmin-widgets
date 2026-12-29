# The stretches and routines of Stretching God (design #20), from the
# stretching research behind it. Read by designs/gen_stretch.py (the
# watch's tables) and designs/preview_stretch.py (the contact sheet).
# Poses are joint angles, with two-bone IK where a hand or foot must land
# on something. Facing right, y up; near is the side the watch names.
# SIDE_WORDS says what LEFT and RIGHT mean for each stretch.
# Seen from the side the figure faces left for LEFT, so the near limb is
# the left one; seen from the front the figure's left is on the screen's
# right.
import math

from gen_stretch import (Pose, pt, KIND_HOLD, KIND_REPS, KIND_BREATH, F_FRONT, F_CLOSEUP,
                         F_SIDED, F_WALL, F_PNF, F_CHAIR, RF_PRE, RF_PNF, SEAT_BACK, HIP_W, R_HEAD,
                         LOOP_KEYS, grounded)

# Phase lengths in seconds; StretchSession.mc uses the same numbers
# A setup shows the stretch on a loop (in, hold, out) until its last 3 s,
# long enough to see the whole movement at least once
SETUP_FIRST, SETUP_FIRST_DOWN = 14, 16         # the first stretch, standing or on the floor
SETUP_SAME, SETUP_STEP = 10, 12                # the next stretch: same position, or another
SETUP_GET_DOWN, SETUP_GET_UP = 15, 12          # down to the floor, back up
SETUP_SIDE, SETUP_ROUND = 6, 4
EASE, RELEASE = 4, 3                           # the ease-in counts toward the hold
PNF_HOLD, PNF_PUSH, PNF_RELAX, PNF_DEEPEN = 10, 5, 3, 20
LEVELS = (75, 100, 150)   # gentle, standard, deep: percent of each hold

STRETCHES = []


# Every pose and the move between them stay inside what a body can do: each
# move is checked frame by frame against the human range of motion. fold=True
# marks a trunk that folds down between or inside the knees, which the side
# view draws as a hip bent past its range; bent="n" (or "f", "nf") a knee
# meant to be bent in a front view, where a straight one is one line.
def stretch(id, name, a, b, targets, dose, cues, pos, kind=KIND_HOLD, tempo=0, flags=0,
            anchor="hip", top=False, fold=False, bent=""):
    STRETCHES.append(dict(id=id, name=name, a=a, b=b, targets=targets, dose=dose, cues=cues,
                          pos=pos, kind=kind, tempo=tempo, flags=flags, anchor=anchor, top=top,
                          fold=fold, bent=bent))


def reps(id, name, a, b, targets, dose, tempo, cues, pos, flags=0, anchor="hip", fold=False, bent=""):
    stretch(id, name, a, b, targets, dose, cues, pos, kind=KIND_REPS, tempo=tempo, flags=flags,
            anchor=anchor, fold=fold, bent=bent)


# A move that goes round. Two poses can only go out and come back the same
# way, which draws a circle as a swing: a round is LOOP_KEYS poses an equal
# part of the way round apart, made by pose(k / LOOP_KEYS), and the figure
# goes from each to the next and from the last back to the first. The first
# is the start and the middle one the stretch. turn=True: the round goes the
# other way for the second half of the reps (the cue says so). orbit=True: a
# dot goes round the hips, in front on one half and behind on the other, for
# a round the view cannot show (hips seen from the front only go from side
# to side). arms_round=True: the arms go all the way round the shoulder, as
# they do in an arm circle, where the arm comes down behind out to the side:
# seen from the side that is an arm behind the trunk, past what a shoulder
# bends straight back.
def circle(id, name, pose, targets, dose, tempo, cues, pos, flags=0, anchor="hip", turn=False,
           orbit=False, arms_round=False):
    keys = [pose(k / LOOP_KEYS) for k in range(LOOP_KEYS)]
    reps(id, name, keys[0], keys[LOOP_KEYS // 2], targets, dose, tempo, cues, pos, flags=flags, anchor=anchor)
    STRETCHES[-1].update(loop=keys, turn=turn, orbit=orbit, arms_round=arms_round)


# ---- Starting shapes

def stand(**k):
    return Pose(**k)


def wide(**k):
    """Standing, seen from the front, feet apart, each leg one straight line
    (a shin left behind its thigh reads as a knee bent sideways)."""
    d = dict(nth=-82, fth=-98)
    d.update(k)
    d.setdefault("nsh", d["nth"])
    d.setdefault("fsh", d["fth"])
    return Pose(front=True, **d)


def wall_point(p, at, reach=0.29, angle=-8):
    """Where a wall is for pose p: `reach` from its shoulder at `angle`, as
    (dx, dy) from joint `at`"""
    j = p.joints()
    x, y = pt(j["sh"], angle, reach)
    return x - j[at][0], y - j[at][1]


def on_wall(p, at, spot, sides="nf"):
    """Hands flat on a wall: each hand put at `spot` (dx, dy) from joint `at`,
    the joint the app holds still (the anchor), so the hands stay on the wall
    between the poses as well as at them."""
    j = p.joints()
    for k, side in enumerate(sides):
        p.reach(side, "arm", (j[at][0] + spot[0], j[at][1] + spot[1] - 0.012 * k), -1)
    return p


def front(**k):
    return Pose(front=True, **k)


def seated(**k):
    """On a chair, hands on the thighs."""
    d = dict(nth=0, fth=-2, nsh=-90, fsh=-92)
    d.update(k)
    p = Pose(**d)
    if "nua" not in k:
        p.reach("n", "arm", (0.17, 0.035), -1)
    if "fua" not in k:
        p.reach("f", "arm", (0.15, 0.035), -1)
    return p


def hands_on_seat(p):
    """Both hands behind, holding the chair's back posts at the seat"""
    p.reach("n", "arm", (-SEAT_BACK, 0.0), -1)
    p.reach("f", "arm", (-SEAT_BACK + 0.008, -0.005), -1)
    return p


def supine(**k):
    """On the back, head to the left, knees bent, feet flat."""
    d = dict(torso=180, nth=55, nsh=-55, fth=50, fsh=-60, nfoot=0, ffoot=0,
             nua=0, nfa=0, fua=-2, ffa=-2)
    d.update(k)
    return Pose(**d)


def prone(**k):
    """Face down, head to the right."""
    d = dict(torso=0, head=-10, nth=180, nsh=180, fth=181, fsh=181, nfoot=205, ffoot=205)
    d.update(k)
    return Pose(**d)


def all4(**k):
    # the arms are longer than the thighs: the back slopes up to the shoulders
    d = dict(torso=14, nth=-90, nsh=180, fth=-91, fsh=181, nfoot=180, ffoot=180,
             nua=-90, nfa=-90, fua=-89, ffa=-89)
    d.update(k)
    return Pose(**d)


def kneel_lunge(**k):
    """Half kneeling: near (back) knee down, far foot forward."""
    d = dict(torso=92, nth=-112, nsh=180, nfoot=182, fth=-5, fsh=-90)
    d.update(k)
    p = Pose(**d)
    # hands on the hips, elbows back
    p.reach("n", "arm", (0.03, 0.05), -1)
    p.reach("f", "arm", (0.03, 0.045), -1)
    return p


# ---- Neck

stretch("neck_side_tilt", "Neck tilt", front(), front(head=-30, fua=-98, ffa=-96),
        ["neck"], 20,
        ["Sit tall, shoulders down", "Ear toward shoulder", "Keep other shoulder low",
         "Chin stays level"], "chair", flags=F_FRONT | F_CLOSEUP | F_SIDED)

stretch("neck_rotation", "Neck turn", front(), front(yaw=72), ["neck"], 5,
        ["Sit tall, look ahead", "Turn head as far as easy", "Shoulders stay still",
         "Return slowly to centre"], "chair", flags=F_FRONT | F_CLOSEUP | F_SIDED)

reps("chin_tuck", "Chin tuck", seated(head=-14), seated(head=8), ["neck"], 8, 40,
     ["Sit tall, eyes level", "Slide chin straight back", "Eyes stay level",
      "Grow tall through the crown"], "chair", flags=F_CLOSEUP | F_CHAIR)

# ---- Shoulders and chest

# seen from the front: the arm out level to a wall at the side, the palm on
# it, then the chest and face turning away (from the side the arm would
# read as a shoulder bent backwards past its range)
stretch("wall_pec", "Wall chest", front(nua=-6, nfa=-2),
        front(torso=93, bend=2, head=-4, yaw=-45, nua=-8, nfa=-4), ["nua"], 30,
        ["Side to a wall, palm on it", "Hand just below shoulder", "Turn chest away slowly",
         "Shoulder stays down", "Gently press palm into wall"], "wall",
        flags=F_SIDED | F_WALL | F_PNF | F_CLOSEUP | F_FRONT)

# the arm already across the chest, the other hand at its elbow; the pull
# takes it further across
def cross(ang, reach):
    p = front()
    p.reach("n", "arm", pt(p.joints()["fso"], ang, reach), +1)
    p.reach("f", "arm", p.joints()["nel"], -1)
    return p


# the elbow as near shoulder height as the other arm can reach it
stretch("cross_arm", "Cross arm", cross(222, 0.08), cross(202, 0.14), ["nua"], 30,
        ["Stand tall, arm across chest", "Pull elbow across chest", "Shoulder stays down",
         "Torso faces forward"], "stand", flags=F_FRONT | F_CLOSEUP | F_SIDED)

stretch("chest_opener", "Chest opener", seated(),
        hands_on_seat(seated(bend=-10, head=6)),
        ["nua"], 20,
        ["Sit forward, hands behind", "Push chest forward and up", "Squeeze shoulder blades",
         "Neck stays long"], "chair", flags=F_CHAIR)

# all the way round: up in front, over the top, down behind
def arms_at(u):
    a = -84 + 360 * u
    return stand(nua=a, nfa=a + 2, fua=a + 4, ffa=a + 6)


circle("arm_circles", "Arm circles", arms_at, ["nua", "fua"], 12, 20,
       ["Stand tall, arms loose", "Start small, grow bigger", "Big slow circles",
        "Keep ribs down"], "stand", arms_round=True)


# the arms hang: the roll is the shoulders', going round (up in front, back
# over the top, down behind) with the chest opening as they pass behind,
# not an arm swing. The upper arm is in the accent with the neck: it hangs
# in front of the trunk, and in the trunk's colour its going round is lost
def shoulders_at(u, r=0.025):
    w = 2 * math.pi * u
    return stand(head=-2, nua=-90, nfa=-88, bend=-6 * max(0.0, -math.sin(w)),
                 girdle=(r * math.sin(w), r - r * math.cos(w)))


circle("shoulder_rolls", "Shoulder roll", shoulders_at, ["neck", "nua"], 10, 30,
       ["Arms loose at your sides", "Lift, roll back, drop", "Slow full circles",
        "Finish back and down"], "stand", flags=F_CLOSEUP)

# ---- Upper back

reps("cat_cow", "Cat-cow", all4(bend=-14, head=28), all4(bend=22, head=-42), ["torso"], 6, 80,
     ["Hands under shoulders", "Breathe out, round your back", "Breathe in, lift your chest",
      "Move through the middle"], "all4")

# the lower back upright against the backrest, the upper back arching over
# its top, the hands at the back of the neck (the head shows above them)
p = seated()
p.reach("n", "arm", pt(p.joints()["head"], 170, 0.07), -1)
p.reach("f", "arm", pt(p.joints()["head"], 165, 0.07), -1)
q = seated(torso=108, bend=-14, head=10)
q.reach("n", "arm", pt(q.joints()["head"], 230, 0.07), -1)
q.reach("f", "arm", pt(q.joints()["head"], 225, 0.07), -1)
reps("chair_extension", "Chair arch", p, q, ["torso"], 6, 60,
     ["Sit back, hands behind head", "Arch over the chair back", "Lead with your breastbone",
      "Ribs stay down"], "chair", flags=F_CHAIR)

stretch("side_bend", "Side bend", front(nua=92, nfa=114),
        front(torso=102, bend=-12, head=6, nua=118, nfa=152, fua=-112, ffa=-108),
        ["torso"], 15,
        ["Feet hip-width, arm overhead", "Reach up and over", "Hips stay level",
         "Don't lean forward"], "stand", flags=F_FRONT | F_CLOSEUP | F_SIDED)

reps("torso_rotation", "Torso twist", wide(nua=-140, nfa=-150, fua=-140, ffa=-128, yaw=-60),
     wide(nua=-40, nfa=-52, fua=-40, ffa=-30, yaw=60), ["torso"], 10, 30,
     ["Feet wide, arms loose", "Turn from the ribs", "Hips face forward",
      "Let your arms swing"], "stand", flags=F_FRONT)

p = seated()
q = seated(yaw=120)
q.reach("n", "arm", (-0.05, -0.02), -1)       # on the seat behind the hip, the arm straight down
q.reach("f", "arm", (0.16, 0.04), -1)          # on the near thigh
stretch("seated_twist", "Seated twist", p, q, ["torso"], 15,
        ["Sit tall, hand on seat behind", "Lengthen, then turn", "Turn from your mid back",
         "Hips stay square"], "chair", flags=F_SIDED | F_CHAIR)

# ---- Lower back

p = supine(bend=6, nth=124, nsh=-12, fth=121, fsh=-16, nfoot=70, ffoot=70)
p.reach("n", "arm", pt(p.joints()["nkn"], -60, 0.06), -1)
p.reach("f", "arm", pt(p.joints()["fkn"], -60, 0.06), -1)
stretch("knees_to_chest", "Knees to chest", supine(), p, ["torso"], 30,
        ["Lie on your back, knees bent", "Hug knees to chest", "Low back softens down",
         "Breathe into your belly"], "floor")

# seen from above: arms out, knees fall to the near side, the face turns away.
# The start is knees bent, feet on the floor: straight from above that is a
# short straight leg, which a figure of fixed lengths cannot draw, so the
# knees are shown as from a little to the near side, bent and standing
TWIST_START = dict(nth=30, nsh=-30, fth=22, fsh=-38)
stretch("supine_twist", "Lying twist",
        Pose(front=True, torso=180, nua=90, nfa=90, fua=-90, ffa=-90, nfoot=0, ffoot=0, **TWIST_START),
        Pose(front=True, torso=180, nua=90, nfa=90, fua=-90, ffa=-90, nth=78, fth=70, nsh=-5,
             fsh=-12, nfoot=0, ffoot=0, yaw=-70),
        ["torso"], 30,
        ["Lie on your back, knees bent", "Knees fall to one side", "Both shoulders stay down",
         "Breathe and let go"], "floor", flags=F_FRONT | F_SIDED, top=True)

stretch("sphinx", "Sphinx", prone(nua=4, nfa=2, fua=6, ffa=4),
        prone(torso=30, bend=-10, head=-28, nua=-90, nfa=2, fua=-92, ffa=0), ["torso"], 30,
        ["Lie face down on forearms", "Elbows under shoulders", "Hips stay on the floor",
         "Relax your low back"], "floor")

def child():
    """Hips back on the heels, the chest down between the knees (knees apart),
    the forehead and the arms flat on the floor ahead"""
    p = Pose(torso=-4, bend=18, head=-3, nth=-22, nsh=178, nfoot=180, fth=-22, fsh=178, ffoot=180)
    j = p.joints()
    lo = min(min(j[k][1] for k in ("nkn", "nan", "nto", "fkn", "fan", "fto")) - 0.03, j["head"][1] - R_HEAD)
    p.reach("n", "arm", (p.joints()["head"][0] + 0.235, lo + 0.03), -1)
    p.reach("f", "arm", (p.joints()["head"][0] + 0.235, lo + 0.03), -1)
    return p


stretch("child_pose", "Child's pose",
        Pose(torso=60, nth=-22, nsh=180, nfoot=180, fth=-22, fsh=180, ffoot=180,
             nua=-80, nfa=-80, fua=-80, ffa=-80),
        child(),
        ["torso"], 45,
        ["Kneel, sit back to your heels", "Reach your arms forward", "Sink hips to heels",
         "Breathe into your back"], "kneel", fold=True)

# ---- Hips

def hips_forward(a, **k):
    """The half kneel with the hips shifted forward: the back knee stays on the
    floor and the front foot where it was, the front knee bending over it."""
    b = kneel_lunge(**k)
    ja, jb = a.joints(), b.joints()
    foot = (jb["nkn"][0] + ja["fan"][0] - ja["nkn"][0], jb["nkn"][1] + ja["fan"][1] - ja["nkn"][1])
    b.reach("f", "leg", foot, +1)
    b.a["ffoot"] = None
    return kneel_lunge(**{**k, "fth": b.a["fth"], "fsh": b.a["fsh"]})


a = kneel_lunge(nth=-106)
stretch("kneeling_hip_flexor", "Hip flexor", a,
        hips_forward(a, torso=92, nth=-116), ["nth"], 30,
        ["Half kneel, front knee at 90°", "Tuck your tailbone under", "Squeeze the back glute",
         "Shift hips forward", "Gently pull back knee forward"], "kneel",
        flags=F_SIDED | F_PNF, anchor="nkn")

# the crossed knee points up and out (its thigh turned out shows from the
# side as a hip bent further): arms by the sides, then hands behind the thigh
def over_knee(p):
    """The near ankle across the far leg, just past its knee."""
    j = p.joints()
    return p.reach("n", "leg", pt(pt(j["fkn"], p.a["fsh"], 0.09), p.a["fsh"] + 90, 0.03), +1)


a = over_knee(supine(nfoot=None))
b = over_knee(supine(nfoot=None, fth=94, fsh=4, ffoot=94))
b.reach("n", "arm", pt(b.joints()["fkn"], 190, 0.08), -1)
b.reach("f", "arm", pt(b.joints()["fkn"], 190, 0.08), -1)
stretch("figure_four", "Figure four", a, b, ["nth"], 30,
        ["On your back, ankle over knee", "Pull thigh toward chest", "Knee opens out",
         "Head stays down", "Hand on knee, press out gently"], "floor", flags=F_SIDED | F_PNF)

# the near ankle on top of the other knee, the foot hanging past it: drawn at
# full length the crossed thigh rises (its knee really points out toward us),
# so the trunk sits tall and hinges only a little, the hip within its range
def crossed(torso):
    p = seated(torso=torso, nfoot=None)
    j = p.joints()
    p.reach("n", "leg", (j["fkn"][0] + 0.03, j["fkn"][1] - 0.04), +1)
    j = p.joints()
    p.reach("n", "arm", j["nkn"], -1)
    p.reach("f", "arm", (0.6 * j["nkn"][0] + 0.4 * j["nan"][0], 0.6 * j["nkn"][1] + 0.4 * j["nan"][1]), -1)
    return p


a, b = crossed(94), crossed(86)
stretch("chair_figure_four", "Chair figure 4", a, b, ["nth"], 20,
        ["Sit tall, ankle on knee", "Hinge forward from hips", "Keep your spine long",
         "Let the knee relax down"], "chair", flags=F_SIDED | F_CHAIR)

def butterfly(out):
    """Sitting on the floor seen from the front, soles together tucked in at
    the groin, the knees out to the sides (a knee folded right up shows its
    shin behind the thigh), the hands holding the feet. The ankles `out` past
    the hips: further out, the knees ride higher; under the hips, they lie
    level with the groin, fallen open."""
    p = Pose(front=True)
    p.reach("n", "leg", (HIP_W + out, -0.035), +1)
    p.reach("f", "leg", (-HIP_W - out, -0.035), -1)
    p.a["nfoot"], p.a["ffoot"] = 180, 0
    j = p.joints()
    p.reach("n", "arm", (j["nan"][0], j["nan"][1] + 0.02), +1)
    p.reach("f", "arm", (j["fan"][0], j["fan"][1] + 0.02), -1)
    return p


stretch("butterfly", "Butterfly", butterfly(0.035), butterfly(0.012), ["nth", "fth"], 30,
        ["Sit, soles of feet together", "Sit tall on your sit bones", "Let your knees fall open",
         "Hold feet, don't push", "Gently lift knees into elbows"], "floor", flags=F_FRONT | F_PNF)

# seen from the front the hips go from side to side, the head still over the
# feet; the halves of the round that pass in front and behind look the same
# from here, so the dot says which one it is
def hips_at(u):
    c = math.cos(2 * math.pi * u)
    p = wide(torso=90 - 6 * c).plant(wide(), (-0.05 * c, 0))
    j = p.joints()
    p.reach("n", "arm", pt(j["nho"], 30, 0.03), +1)
    p.reach("f", "arm", pt(j["fho"], 150, 0.03), -1)
    return p


circle("hip_circles", "Hip circles", hips_at, ["torso"], 16, 20,
       ["Hands on hips, knees soft", "Draw big slow circles", "Change direction halfway",
        "Head stays still"], "stand", flags=F_FRONT, anchor="nan", turn=True, orbit=True)

reps("glute_bridge", "Glute bridge", supine(),
     # the neck bends so the head stays on the floor with the shoulders
     supine(torso=207, head=-27, fua=-4, nua=-2).plant(supine(), (-0.05, 0.13)), ["nth", "fth"], 10, 40,
     ["On your back, feet hip-width", "Press heels, lift hips", "Squeeze glutes at the top",
      "Ribs stay down"], "floor", anchor="nan")

# feet wide, both legs straight; then the hips sit over to one side and down,
# that knee bending over its foot (the shin upright) while the other leg
# stays one straight line to its foot
def side_lunge(alpha=34):
    import math
    from gen_stretch import L_TH, L_SH
    a = wide(nth=-90 + alpha, fth=-90 - alpha)
    j = a.joints()
    an, fa = j["nan"], j["fan"]
    best = None
    for k in range(5, 300):
        dy = -k / 1000
        rem = (L_TH + L_SH) ** 2 - (fa[1] - dy) ** 2
        if rem < 0:
            continue
        dx = fa[0] + math.sqrt(rem) + HIP_W
        knee = (an[0], an[1] + L_SH)
        err = abs(math.hypot(knee[0] - HIP_W - dx, knee[1] - dy) - L_TH)
        if best is None or err < best[0]:
            best = (err, dx, dy, knee)
    _, dx, dy, knee = best
    far = math.degrees(math.atan2(fa[1] - dy, fa[0] - (-HIP_W + dx)))
    near = math.degrees(math.atan2(knee[1] - dy, knee[0] - (HIP_W + dx)))
    return a, wide(nth=near, nsh=-90, fth=far, fsh=far)


a, b = side_lunge()
reps("side_lunge", "Side lunge", a, b,
     ["fth"], 6, 40,
     ["Feet wide, toes forward", "Sit back into one hip", "Other leg stays straight",
      "Chest stays up"], "stand", flags=F_FRONT | F_SIDED, anchor="nan", bent="n")

# ---- Hamstrings, quads

# both hands hold the thigh, about halfway up it
def hold_thigh(p):
    j = p.joints()
    p.reach("n", "arm", pt(j["nho"], p.a["nth"], 0.14), -1)
    p.reach("f", "arm", pt(j["nho"], p.a["nth"], 0.12), -1)
    return p


a = hold_thigh(supine(nth=88, nsh=-5, nfoot=85))
b = hold_thigh(supine(nth=96, nsh=94, nfoot=184))
stretch("supine_hamstring", "Hamstring", a, b, ["nth"], 30,
        ["On your back, hold your thigh", "Straighten the knee slowly", "Other leg stays bent",
         "Hips stay down", "Gently press thigh into hands"], "floor", flags=F_SIDED | F_PNF)

# the knee bends: the shin swings back and up behind (clockwise), the foot with it
spot = wall_point(stand(), "fan", 0.27, -20)
s = on_wall(stand(nth=-96, nsh=110, nfoot=200), "fan", spot, "f")
s.reach("n", "arm", s.joints()["nan"], -1)
stretch("standing_quad", "Standing quad", on_wall(stand(), "fan", spot, "f"), s, ["nth"], 30,
        ["Hand on a wall, hold one foot", "Knees side by side", "Tuck your tailbone a little",
         "Stand tall", "Gently press foot into hand"], "wall",
        flags=F_SIDED | F_WALL | F_PNF, anchor="fan")

# ---- Calves and ankles

def calf(torso, back, knee=0, step=0.30):
    """Hands on a wall, one leg back: the back leg `back` degrees from the
    floor, its knee bent `knee`, heel down; the front foot `step` ahead, its
    knee bending over it; the hands on the wall, all held where the back
    ankle (the anchor) is."""
    p = Pose(torso=torso, nth=back + knee, nsh=back - knee, nfoot=-2)
    j = p.joints()
    p.reach("f", "leg", (j["nan"][0] + step, j["nan"][1]), +1)
    p.a["ffoot"] = 0
    return p


def calves(a, b):
    """Both poses' hands on the one wall: where the start pose reaches"""
    spot = wall_point(a, "nan", 0.30, -4)
    return on_wall(a, "nan", spot), on_wall(b, "nan", spot)


# the back leg 18 to 24 degrees from upright, knee straight: about as far as
# the calf lets the ankle bend (10 to 20 degrees with a straight knee)
a, b = calves(calf(82, -108), calf(76, -114))
stretch("wall_calf", "Wall calf", a, b,
        ["nsh"], 30,
        ["Hands on a wall, one leg back", "Back heel stays down", "Back knee straight",
         "Toes point forward", "Gently press ball of foot down"], "wall",
        flags=F_SIDED | F_WALL | F_PNF, anchor="nan")

# the back knee bent all the way (the soleus lets the ankle bend further)
a, b = calves(calf(84, -110, 10, 0.26), calf(82, -112, 18, 0.24))
stretch("soleus_calf", "Soleus calf", a, b,
        ["nsh"], 30,
        ["Like the wall calf, step closer", "Bend the back knee", "Heel stays down",
         "Sink your hips down"], "wall", flags=F_SIDED | F_WALL, anchor="nan")

a = Pose(torso=86, nth=-78, nsh=-95, fth=-108, fsh=-110)
b = Pose(torso=84, fth=-108, fsh=-110)
b.plant(a, (0.05, -0.03), 1, 1)
spot = wall_point(a, "nan", 0.29, -6)
on_wall(a, "nan", spot)
on_wall(b, "nan", spot)
reps("ankle_rocks", "Ankle rocks", a, b, ["nsh"], 10, 20,
     ["Foot near a wall, knee forward", "Knee toward the wall", "Heel stays down",
      "Knee tracks over your toes"], "wall", flags=F_SIDED | F_WALL, anchor="nan")

spot = wall_point(stand(), "nto", 0.24, -35)       # fingertips on the wall, low enough to reach on tiptoe
reps("calf_raises", "Calf raises", on_wall(stand(), "nto", spot),
     on_wall(stand(nfoot=-48, ffoot=-48), "nto", spot), ["nsh", "fsh"], 12, 20,
     ["Stand tall, fingers on a wall", "Rise onto the balls of your feet", "Pause at the top",
      "Lower slowly"], "wall", flags=F_WALL, anchor="nto")

# ---- Wrists

# the arm straight throughout, raised to level; the other hand comes up from
# below to the fingertips and draws them back
b = stand(nua=0, nfa=0)
b.reach("f", "arm", pt(b.joints()["nha"], 40, 0.03), +1)
stretch("wrist_flexor", "Wrist flexor", stand(nua=-60, nfa=-60), b, ["nfa"], 20,
        ["Arm straight, palm up", "Pull fingers back gently", "Elbow stays straight",
         "Shoulder stays down"], "stand", flags=F_SIDED | F_CLOSEUP)

# ---- Moving warm-up

# one knee at a time, a side each: two poses can't alternate the legs without
# sinking into a squat between them (the physiotherapy review, 2026-12-08)
reps("march", "March", stand(nua=-100, nfa=-92, fua=-80, ffa=-70),
     stand(nth=0, nsh=-92, nua=-125, nfa=-100, fua=-55, ffa=-15), ["nth"], 20, 20,
     ["Stand tall", "Lift the knee, swing arms", "Breathe easy", "Pick up the pace"], "stand",
     flags=F_SIDED)

# the hand is on a wall at the far side, which the side view can't draw: the
# arm hangs a little out. The swinging knee stays soft so the foot clears the
# floor as it passes under
reps("leg_swing_fb", "Leg swing", stand(nth=-116, nsh=-162, nfoot=-55, fua=-84, ffa=-70),
     stand(nth=-30, nsh=-76, nfoot=31, fua=-84, ffa=-70), ["nth"], 10, 15,
     ["Hand on a wall, stand tall", "Swing forward and back", "Grow the range each swing",
      "Trunk stays upright"], "wall", flags=F_SIDED, anchor="fan")

# the hip on the swinging side hitched a little, so the foot clears the floor
# as the straight leg swings across under it
reps("leg_swing_side", "Side swing",
     front(torso=98, bend=8, nth=-102, nsh=-102, fth=-90, fsh=-90, nua=-60, nfa=85, fua=-120, ffa=95),
     front(torso=98, bend=8, nth=-26, nsh=-26, fth=-90, fsh=-90, nua=-60, nfa=85, fua=-120, ffa=95),
     ["nth"], 10, 15,
     ["Face a wall, hands on it", "Swing across and out", "Hips face the wall",
      "Grow the range each swing"], "wall", flags=F_FRONT | F_SIDED, anchor="fan")

# the arms rise in front, up past the ears: never round behind
a = stand(nua=-84, nfa=-80, fua=-82, ffa=-78)
b = stand(torso=92, nth=-112, nsh=-168, nfoot=-100, fth=-22, fsh=-92, nua=80, nfa=82, fua=82, ffa=80)
reps("lunge_reach", "Lunge & reach", a, b, ["nth"], 5, 40,
     ["Stand tall, then step forward", "Lunge, reach your arms up", "Front knee over ankle",
      "Push back to stand"], "stand", flags=F_SIDED, anchor="nto")

# a long lunge, back knee low, the back rounded down so the hands reach the
# floor beside the front foot (the chest goes inside the front knee: fold);
# then the chest turns open and the far arm rises in front, to the ceiling
def floor_by_front_foot(p, back):
    j = p.joints()
    return (j["fan"][0] - back, min(j["fan"][1], j["fto"][1]))


LUNGE = dict(nth=-140, nsh=-165, nfoot=-45, fth=0, fsh=-95)
a = Pose(torso=12, bend=20, head=-20, **LUNGE)
a.reach("n", "arm", floor_by_front_foot(a, 0.03), -1)
j = a.joints()
a.reach("f", "arm", (j["sh"][0] + 0.07, floor_by_front_foot(a, 0)[1]), -1)   # the floor under the shoulder
b = Pose(torso=15, bend=17, head=24, yaw=104, fua=82, ffa=84, **LUNGE)
b.reach("n", "arm", floor_by_front_foot(b, 0.03), -1)
reps("worlds_greatest", "World's best", a, b, ["nth", "torso"], 3, 80,
     ["Step into a long lunge", "Hand to floor inside front foot", "Turn, reach the arm high",
      "Back knee down if you need it"], "stand", flags=F_SIDED, anchor="fan", fold=True)

reps("air_squat", "Air squat", stand(nua=-80, nfa=-80, fua=-78, ffa=-78),
     stand(torso=62, bend=-4, nth=-10, nsh=-118, fth=-12, fsh=-116, nua=4, nfa=4, fua=6, ffa=6),
     ["nth", "fth"], 8, 30,
     ["Feet shoulder-width", "Sit hips back and down", "Knees follow your toes",
      "Chest stays up"], "stand", anchor="nan")

# folded forward, knees soft, the back rounded (the hamstrings stop the hips
# well before the floor), hands flat ahead of the toes
a = Pose(torso=-68, bend=35, head=-10, nth=-86, nsh=-96, fth=-88, fsh=-98)
a.reach("n", "arm", pt(a.joints()["nto"], 0, 0.12), -1)
a.reach("f", "arm", pt(a.joints()["fto"], 0, 0.11), -1)
# a plank on straight arms: the body slopes down to the toes, which are on
# the floor (arms longer than the trunk is deep)
b = Pose(torso=18, head=-14, nth=198, nsh=198, fth=197, fsh=197,
         nua=-90, nfa=-90, fua=-91, ffa=-91)
reps("inchworm", "Inchworm", a, b, ["nth", "fth"], 4, 100,
     ["Stand, hands to the floor", "Walk your hands to a plank", "Hips stay level",
      "Walk your feet up to your hands"], "stand", anchor="nto")

# ---- Breathing

# the hands on the belly rise as it fills
a = supine()
a.reach("n", "arm", (0.0, 0.07), -1)
a.reach("f", "arm", (0.01, 0.065), -1)
b = supine(bend=-4)
b.reach("n", "arm", (0.0, 0.10), -1)
b.reach("f", "arm", (0.01, 0.095), -1)
stretch("belly_breath", "Slow breath", a, b, ["torso"], 60,
        ["Lie down, a hand on your belly", "In for five, belly rises", "Out for five, let go",
         "Shoulders stay soft"], "floor", kind=KIND_BREATH)


# ---- What LEFT and RIGHT mean: the sub-line while a sided stretch plays

SIDE_WORDS = {
    "neck_side_tilt": "TILT %", "neck_rotation": "TURN %", "seated_twist": "TURN %",
    "supine_twist": "KNEES %", "side_bend": "% ARM UP", "side_lunge": "% KNEE BENT",
    "kneeling_hip_flexor": "% KNEE DOWN", "lunge_reach": "% LEG BACK",
    "worlds_greatest": "% LEG BACK", "wall_calf": "% LEG BACK", "soleus_calf": "% LEG BACK",
    "wall_pec": "% ARM", "cross_arm": "% ARM", "wrist_flexor": "% ARM",
    "figure_four": "% LEG", "chair_figure_four": "% LEG", "supine_hamstring": "% LEG",
    "standing_quad": "% LEG", "leg_swing_fb": "% LEG", "leg_swing_side": "% LEG",
    "ankle_rocks": "% ANKLE", "march": "% KNEE UP",
}

# ---- Routines: (stretch, hold seconds or reps, rounds); design #20

ROUTINES = [
    dict(const="R_MORNING", name="Morning", about="Gentle, no forward bends", flags=0,
         steps=[("march", 5, 1), ("shoulder_rolls", 10, 1), ("neck_side_tilt", 15, 1),
                ("chin_tuck", 6, 1), ("arm_circles", 12, 1), ("cat_cow", 6, 1),
                ("side_bend", 15, 1), ("torso_rotation", 8, 1), ("hip_circles", 16, 1),
                ("kneeling_hip_flexor", 30, 1), ("wall_calf", 30, 1)]),
    dict(const="R_QUICK", name="Quick 5", about="Hips, legs and chest", flags=0,
         steps=[("march", 4, 1), ("cat_cow", 6, 1), ("worlds_greatest", 3, 1),
                ("standing_quad", 15, 1), ("wall_calf", 15, 1), ("wall_pec", 15, 1)]),
    dict(const="R_DESK", name="Desk break", about="Undo sitting, no floor", flags=0,
         steps=[("chin_tuck", 6, 1), ("neck_side_tilt", 15, 1), ("chest_opener", 20, 1),
                ("chair_extension", 4, 1), ("seated_twist", 15, 1), ("chair_figure_four", 15, 1),
                ("wrist_flexor", 15, 1)]),
    dict(const="R_BEDTIME", name="Before bed", about="Long holds, slow breaths", flags=0,
         steps=[("belly_breath", 60, 1), ("wall_calf", 30, 1), ("child_pose", 45, 1),
                ("supine_hamstring", 40, 1), ("figure_four", 40, 1), ("butterfly", 40, 1),
                ("supine_twist", 30, 1), ("knees_to_chest", 40, 1), ("belly_breath", 60, 1)]),
    dict(const="R_FULL", name="Full body", about="Warm-up, then long holds", flags=RF_PNF,
         steps=[("march", 11, 1), ("wall_pec", 30, 2), ("cross_arm", 30, 1), ("kneeling_hip_flexor", 30, 2),
                ("standing_quad", 30, 2), ("supine_hamstring", 30, 2), ("figure_four", 30, 2),
                ("butterfly", 30, 2), ("wall_calf", 30, 2), ("child_pose", 30, 1)]),
    dict(const="R_BEFORE_RUN", name="Before a run", about="Moving warm-up, no holds", flags=RF_PRE,
         steps=[("march", 11, 1), ("leg_swing_fb", 10, 1), ("leg_swing_side", 10, 1),
                ("hip_circles", 16, 1), ("ankle_rocks", 10, 1), ("calf_raises", 12, 1),
                ("lunge_reach", 5, 1), ("worlds_greatest", 3, 1), ("air_squat", 8, 1)]),
    dict(const="R_AFTER_RUN", name="After a run", about="Calves, quads and hips",
         flags=RF_PNF,
         steps=[("wall_calf", 30, 1), ("soleus_calf", 30, 1), ("standing_quad", 30, 1),
                ("kneeling_hip_flexor", 30, 1), ("supine_hamstring", 30, 1), ("figure_four", 30, 1),
                ("butterfly", 30, 1), ("belly_breath", 30, 1)]),
    dict(const="R_BEFORE_RIDE", name="Before a ride", about="Hips, back and neck",
         flags=RF_PRE,
         steps=[("march", 8, 1), ("cat_cow", 6, 1), ("hip_circles", 16, 1), ("leg_swing_fb", 10, 1),
                ("air_squat", 8, 1), ("worlds_greatest", 3, 1), ("torso_rotation", 8, 1),
                ("neck_rotation", 5, 2)]),
    dict(const="R_AFTER_RIDE", name="After a ride", about="Open the hips and chest",
         flags=RF_PNF,
         steps=[("kneeling_hip_flexor", 30, 2), ("standing_quad", 30, 1), ("supine_hamstring", 30, 1),
                ("figure_four", 30, 1), ("sphinx", 30, 1), ("wall_pec", 30, 1), ("chin_tuck", 6, 1)]),
    dict(const="R_BEFORE_LIFT", name="Before lifting", about="Warm up, wake the glutes",
         flags=RF_PRE,
         steps=[("march", 11, 1), ("arm_circles", 12, 1), ("cat_cow", 6, 1), ("glute_bridge", 10, 1),
                ("leg_swing_fb", 10, 1), ("side_lunge", 6, 1), ("worlds_greatest", 3, 1),
                ("inchworm", 3, 1), ("air_squat", 10, 1)]),
    dict(const="R_AFTER_LIFT", name="After lifting", about="One hold a big muscle",
         flags=RF_PNF,
         steps=[("child_pose", 30, 1), ("wall_pec", 30, 1), ("cross_arm", 30, 1),
                ("kneeling_hip_flexor", 30, 1), ("standing_quad", 30, 1), ("supine_hamstring", 30, 1),
                ("figure_four", 30, 1), ("butterfly", 30, 1)]),
    dict(const="R_BEFORE_HIKE", name="Before a hike", about="Ankles, calves and hips",
         flags=RF_PRE,
         steps=[("march", 11, 1), ("ankle_rocks", 10, 1), ("calf_raises", 12, 1),
                ("leg_swing_fb", 10, 1), ("leg_swing_side", 10, 1), ("hip_circles", 16, 1),
                ("lunge_reach", 5, 1), ("air_squat", 8, 1)]),
]
