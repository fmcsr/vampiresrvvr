"""The emblems on the ash tree: what each rule of the skill tree and each root of the core tree is known by, cast in relief
on a disc of iron (smithy.py). They're drawn here, as strokes and shapes on a sheet from -50 to 50 both ways, y up.

  Blender --background --factory-startup --python art/blender/emblems.py -- [--sheet file.png] [name ...]

No names: every emblem in EMBLEMS. Each goes into ui/emblems/<name>.png: red is the metal as photographed, green what's
raised (the game pours its bough's light into it), alpha the disc.
"""
import math
import os
import sys

import numpy as np

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
from brush import blur, halve, smooth  # noqa: E402
from fire_flipbook import write_png  # noqa: E402
from smithy import GREY, ROOT, bench, forge  # noqa: E402

FOLDER = os.path.join(ROOT, "ui", "emblems")
# The disc's radius and the picture's half, px of the game; the emblem's sheet reaches SHEET px from the middle.
DISC = 27.5
HALF = 28.0
SHEET = 21.5


# --- Shapes: each gives how far inside it a place is, less than 0 outside -----------------------------

def stroke(points, wide=7.0, end=None, closed=False):
    """A line through points, wide at its start and end wide at its end."""
    points = [np.asarray(p, np.float32) for p in points]
    if closed:
        points = points + [points[0]]
    end = wide if end is None else end
    lengths = [float(np.linalg.norm(b - a)) for a, b in zip(points, points[1:])]
    total = max(sum(lengths), 1e-6)

    def inside(x, y):
        out = np.full_like(x, -1e3)
        gone = 0.0
        for a, b, long in zip(points, points[1:], lengths):
            if long < 1e-6:
                continue
            way = (b - a) / long
            t = np.clip((x - a[0]) * way[0] + (y - a[1]) * way[1], 0.0, long)
            half = 0.5 * (wide + (end - wide) * (gone + t) / total)
            out = np.maximum(out, half - np.hypot(x - a[0] - way[0] * t, y - a[1] - way[1] * t))
            gone += long
        return out
    return inside


def shape(points):
    """A filled outline."""
    points = np.asarray(points, np.float32)

    def inside(x, y):
        far = np.full_like(x, 1e6)
        within = np.zeros(x.shape, bool)
        for a, b in zip(points, np.roll(points, -1, axis=0)):
            edge = b - a
            t = np.clip(((x - a[0]) * edge[0] + (y - a[1]) * edge[1]) / max(float(edge @ edge), 1e-6), 0.0, 1.0)
            far = np.minimum(far, np.hypot(x - a[0] - edge[0] * t, y - a[1] - edge[1] * t))
            crosses = (a[1] > y) != (b[1] > y)
            with np.errstate(divide='ignore', invalid='ignore'):
                within ^= crosses & (x < (b[0] - a[0]) * (y - a[1]) / (b[1] - a[1] + 1e-9) + a[0])
        return np.where(within, far, -far)
    return inside


def disc(cx, cy, radius):
    return lambda x, y: radius - np.hypot(x - cx, y - cy)


def ring(cx, cy, radius, wide=6.0):
    return lambda x, y: wide / 2.0 - np.abs(np.hypot(x - cx, y - cy) - radius)


def arc(cx, cy, radius, begin, end, wide=6.0, thin=None):
    """Part of a circle, from begin to end degrees."""
    steps = max(int(abs(end - begin) / 8.0), 3)
    return stroke([(cx + radius * math.cos(math.radians(a)), cy + radius * math.sin(math.radians(a))) for a in np.linspace(begin, end, steps + 1)], wide, thin)


def curve(points, wide=6.0, end=None):
    """A smooth line through points."""
    from brush import spline
    return stroke(spline(points, 26), wide, end)


def cut(whole, *holes):
    """A shape with others taken out of it, a groove left round them."""
    return lambda x, y: np.minimum(whole(x, y), np.min([-hole(x, y) for hole in holes], axis=0))


def turned(part, degrees, dx=0.0, dy=0.0, size=1.0):
    c, s = math.cos(math.radians(degrees)), math.sin(math.radians(degrees))
    return lambda x, y: size * part(((x - dx) * c + (y - dy) * s) / size, (-(x - dx) * s + (y - dy) * c) / size)


def around(part, count, begin=0.0):
    """The same shape count times round the middle."""
    return [turned(part, begin + 360.0 * k / count) for k in range(count)]


# --- What recurs --------------------------------------------------------------------------------------

def flame(cx=0.0, cy=0.0, size=1.0):
    outer = shape([(0, 42), (6, 30), (17, 19), (21, 4), (19, -14), (9, -28), (-6, -30), (-18, -20), (-21, -4), (-15, 9), (-10, 2), (-7, 14), (-6, 27)])
    heart = shape([(1, 6), (8, -5), (8, -16), (1, -22), (-7, -17), (-8, -7), (-3, -3)])
    return turned(cut(outer, heart), 0, cx, cy, size)


def bolt(cx=0.0, cy=0.0, size=1.0, turn=0.0):
    return turned(shape([(9, 44), (-19, -3), (-3, -1), (-11, -44), (20, 8), (3, 6)]), turn, cx, cy, size)


def flake(size=1.0):
    arm = [stroke([(0, 6), (0, 44)], 6.0), stroke([(0, 26), (12, 37)], 5.0, 3.0), stroke([(0, 26), (-12, 37)], 5.0, 3.0)]
    return [turned(part, 60.0 * k, 0, 0, size) for k in range(6) for part in arm]


def drop(cx=0.0, cy=0.0, size=1.0):
    return turned(shape([(0, 42), (8, 24), (19, 6), (22, -10), (15, -25), (0, -32), (-15, -25), (-22, -10), (-19, 6), (-8, 24)]), 0, cx, cy, size)


def star(cx, cy, size, points=4, thin=0.28, turn=0.0):
    spots = []
    for k in range(points * 2):
        a = math.pi * k / points + math.pi / 2.0 + math.radians(turn)
        r = size * (1.0 if k % 2 == 0 else thin)
        spots.append((cx + r * math.cos(a), cy + r * math.sin(a)))
    return shape(spots)


def blade(turn=0.0, dx=0.0, dy=0.0, size=1.0):
    parts = [shape([(-5, -12), (-6, 34), (0, 46), (6, 34), (5, -12)]), stroke([(-16, -16), (16, -16)], 7.0), stroke([(0, -18), (0, -36)], 6.5), disc(0, -40, 6.5)]
    return [turned(part, turn, dx, dy, size) for part in parts]


def skeleton_key(turn=0.0):
    parts = [ring(0, 28, 11, 7), stroke([(0, 17), (0, -38)], 7.0), stroke([(0, -34), (15, -34)], 7.0), stroke([(0, -20), (11, -20)], 6.0)]
    return [turned(part, turn) for part in parts]


def wing(side=1.0):
    return [curve([(side * 3, -14 + 9 * k), (side * (18 + 4 * k), -8 + 10 * k), (side * (30 + 5 * k), 6 + 12 * k)], 8.0, 3.0) for k in range(4)]


def boot():
    return shape([(-14, 40), (8, 40), (8, 4), (13, -8), (32, -16), (36, -28), (34, -34), (-16, -34), (-17, -10)])


def boot_sole():
    return shape([(-14, 44), (0, 48), (14, 44), (19, 26), (13, 2), (15, -14), (8, -24), (-8, -24), (-15, -14), (-13, 2), (-19, 26)])


def heart(size=1.0, dy=0.0):
    spots = [(16 * math.sin(t) ** 3 * 2.35, (13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t)) * 2.35) for t in np.linspace(0, 2 * math.pi, 40, endpoint=False)]
    return turned(shape(spots), 0, 0, dy, size)


def shield():
    return shape([(0, 42), (30, 31), (29, 2), (20, -20), (0, -42), (-20, -20), (-29, 2), (-30, 31)])


def flask(size=1.0):
    parts = [cut(shape([(-8, 26), (-8, 10), (-26, -14), (-26, -28), (-17, -38), (17, -38), (26, -28), (26, -14), (8, 10), (8, 26)]),
                 shape([(-18, -13), (18, -13), (19, -26), (13, -31), (-13, -31), (-19, -26)])), stroke([(-13, 31), (13, 31)], 8.0)]
    return [turned(part, 0, 0, 0, size) for part in parts]


def coin(cx, cy, radius):
    return [ring(cx, cy, radius, 5.5), disc(cx, cy, radius * 0.42)]


def hourglass():
    return [stroke([(-22, 38), (22, 38)], 8.0), stroke([(-22, -38), (22, -38)], 8.0),
            cut(shape([(-18, 32), (18, 32), (15, 14), (4, 0), (15, -14), (18, -32), (-18, -32), (-15, -14), (-4, 0), (-15, 14)]), shape([(-10, 25), (10, 25), (0, 10)]))]


def fist():
    return [shape([(-26, 18), (-26, -6), (-18, -20), (-16, -40), (14, -40), (16, -20), (25, -8), (25, 18)]),
            *[shape([(a, 24), (a + 10.5, 24), (a + 11, 36), (a + 5.5, 40), (a, 36)]) for a in (-26, -13, 0, 13)]]


def wisp(cx=0.0, cy=0.0, size=1.0):
    return [turned(part, 0, cx, cy, size) for part in (disc(0, -10, 16), curve([(-6, 2), (-2, 20), (10, 28), (6, 42)], 13.0, 3.0))]


def mountain():
    return [cut(shape([(-46, -30), (-8, 38), (6, 14), (14, 24), (46, -30)]), shape([(-8, 26), (-17, 9), (-9, 4), (-5, 11), (2, 5)]))]


EMBLEMS = {
    # Might
    "rhythm": [*[turned(p, -38 + 38 * k, 0, -34, 0.98) for k in range(3) for p in (shape([(-4.5, 20), (-5.5, 62), (0, 76), (5.5, 62), (4.5, 20)]), stroke([(-10, 17), (10, 17)], 6.0))], disc(0, -34, 9)],
    "crushing_weight": [cut(boot_sole(), stroke([(-12, 20), (12, 20)], 4.5), stroke([(-12, 8), (12, 8)], 4.5)), stroke([(-42, -20), (-22, -30), (-34, -44)], 6, 3), stroke([(42, -20), (22, -30), (34, -44)], 6, 3), stroke([(0, -30), (0, -46)], 6, 3)],
    "heavy_hand": [*fist()],
    "weapon_master": [*blade(42, -3, 0, 0.98), *blade(-42, 3, 0, 0.98)],
    "thick_skin": [cut(shield(), ring(0, 0, 14, 5)), disc(0, 0, 9)],
    "mountain": mountain(),
    # Fire
    "wildfire": [flame(0, 6, 0.86), flame(-27, -14, 0.52), flame(27, -14, 0.52)],
    "smoldering_steel": [*blade(0, 0, 0, 0.98), curve([(16, -8), (24, 4), (16, 14), (23, 30)], 7, 2.5), curve([(-16, -8), (-24, 4), (-16, 14), (-23, 30)], 7, 2.5)],
    "backdraft": [flame(0, -2, 0.62), arc(0, 0, 38, 70, 330, 7.0), shape([(4, 48), (20, 36), (6, 24)])],
    "ash_cloak": [cut(shape([(0, 44), (17, 32), (22, 10), (34, -40), (12, -33), (0, -42), (-12, -33), (-34, -40), (-22, 10), (-17, 32)]), shape([(0, 30), (9, 20), (8, 6), (0, -2), (-8, 6), (-9, 20)]))],
    "pyre": [flame(0, 10, 0.88), stroke([(-38, -36), (38, -36)], 8.0), *[stroke([(a, -26), (a * 1.25, -42)], 5.0) for a in (-26, 26)]],
    # Storm
    "ice_shards": [shape([(0, 46), (10, 14), (0, -34), (-10, 14)]), turned(shape([(0, 36), (8, 10), (0, -28), (-8, 10)]), 38, -17, -7), turned(shape([(0, 36), (8, 10), (0, -28), (-8, 10)]), -38, 17, -7)],
    "overcharge": [*blade(0, -10, 0, 0.98), bolt(20, 6, 0.62, -8)],
    "cold_wind": [curve([(-42, 14), (0, 16), (22, 20), (26, 34), (12, 38), (8, 28)], 7, 4), curve([(-42, -2), (14, -2), (36, 2), (40, -12), (28, -16)], 7, 4), curve([(-34, -18), (0, -20), (12, -26), (6, -38), (-6, -34)], 7, 4)],
    "conductor": [bolt(0, 0, 0.66), disc(-32, 26, 8.5), disc(32, -26, 8.5), disc(-32, -26, 6.5), disc(32, 26, 6.5)],
    "static": [*[turned(bolt(0, 28, 0.42), 120.0 * k) for k in range(3)], disc(0, 0, 7.5)],
    "eye_of_the_storm": [curve([(-44, 0), (-22, 22), (0, 28), (22, 22), (44, 0)], 7), curve([(-44, 0), (-22, -22), (0, -28), (22, -22), (44, 0)], 7), ring(0, 0, 14, 6), disc(0, 0, 6)],
    # Agility
    "long_shadow": [*[shape([(-40 + 26 * k, 26), (-26 + 26 * k, 26), (-4 + 26 * k, 0), (-26 + 26 * k, -26), (-40 + 26 * k, -26), (-18 + 26 * k, 0)]) for k in range(2)], stroke([(34, 34), (34, -34)], 8)],
    "thin_air": [*blade(-52, 4, -4, 0.90), curve([(-42, 30), (-14, 34), (8, 28)], 5.5, 2.5), curve([(-44, 14), (-24, 17), (-10, 13)], 5.5, 2.5)],
    "second_wind": [curve([(-40, 4), (-10, 6), (18, 10), (26, 26), (12, 34), (2, 24)], 9, 4), curve([(40, -4), (10, -6), (-18, -10), (-26, -26), (-12, -34), (-2, -24)], 9, 4)],
    "slip_away": [arc(0, -2, 30, 200, 20, 8, 4), shape([(40, 16), (16, 16), (32, -8)]), stroke([(-34, -38), (34, -38)], 7), disc(0, -4, 10)],
    "fleet_foot": [*[turned(p, 0, dx, dy, 0.60) for dx, dy in ((14, 16), (-14, -14)) for p in (boot(),)], stroke([(-46, 24), (-20, 24)], 5, 3), stroke([(-46, 6), (-28, 6)], 5, 3), stroke([(18, -18), (44, -18)], 5, 3)],
    "battle_dance": [*blade(24, 8, 6, 0.90), arc(0, 0, 38, 150, 330, 7, 4), arc(0, 0, 38, -30, 20, 4, 3), shape([(-44, 16), (-22, 16), (-33, 32)])],
    "windborne": [*[turned(p, 0, 2, 0, 1.0) for p in wing(1)], *[turned(p, 0, -2, 0, 1.0) for p in wing(-1)], shape([(0, 40), (8, 10), (0, -34), (-8, 10)])],
    # Shadow
    "dread": [cut(shape([(-38, 30), (-14, 22), (0, 30), (14, 22), (38, 30), (32, -4), (16, -30), (0, -42), (-16, -30), (-32, -4)]), shape([(-28, 14), (-8, 6), (-12, -4), (-24, 0)]), shape([(28, 14), (8, 6), (12, -4), (24, 0)]), stroke([(-10, -22), (0, -17), (10, -22)], 5))],
    "cruelty": [cut(ring(0, 0, 30, 8), stroke([(-34, 34), (34, -34)], 17)), *blade(45, 0, 0, 1.0)],
    "soul_feast": [curve([(-34, 6), (-28, -20), (0, -32), (28, -20), (34, 6)], 9), stroke([(-38, 8), (38, 8)], 7), stroke([(0, -32), (0, -44)], 9), stroke([(-16, -45), (16, -45)], 7), *wisp(0, 28, 0.52)],
    "restless_souls": [*wisp(0, 6, 0.86), *wisp(-28, -10, 0.52), *wisp(28, -10, 0.52)],
    "last_breath": [heart(0.80, 6), stroke([(-44, -36), (-16, -36), (-8, -24), (4, -46), (12, -36), (44, -36)], 6.0)],
    "blood_price": [drop(0, 12, 0.80), stroke([(-30, -34), (30, -34)], 7), stroke([(-22, -44), (22, -44)], 5)],
    # Between the boughs
    "firewalk": [turned(boot(), 0, 6, 12, 0.78), flame(-28, -28, 0.36), flame(0, -34, 0.30), flame(27, -30, 0.36)],
    "slipstream": [bolt(18, 0, 0.86), curve([(-44, 18), (-20, 22), (-2, 16)], 7, 3), curve([(-46, 0), (-24, 2), (-6, -4)], 7, 3), curve([(-40, -18), (-22, -17), (-8, -24)], 7, 3)],
    "scorched_earth": [flame(0, 14, 0.66), curve([(-42, -26), (-18, -20), (-6, -30), (14, -22), (42, -28)], 8), curve([(-28, -42), (-4, -38), (24, -42)], 6)],
    "tempered": [shape([(-34, 18), (30, 18), (42, 10), (22, 2), (12, -10), (22, -34), (-22, -34), (-12, -10), (-22, 4)]), flame(-2, 34, 0.34)],
    "thermal_shock": [cut(flame(-11, 2, 0.86), stroke([(4, 50), (4, -50)], 6.0)), *[turned(p, 0, 24, -2, 0.50) for p in flake()]],
    "shared_pain": [ring(-21, 0, 15, 7), ring(21, 0, 15, 7), stroke([(-14, 0), (14, 0)], 8)],
    "grave_cold": [stroke([(0, 40), (0, -40)], 9), stroke([(-22, 16), (22, 16)], 9), *[turned(p, 0, 0, 0, 0.0001) for p in flake()[:0]], star(-24, -22, 13, 6, 0.4), star(24, -22, 13, 6, 0.4)],
    # Roots: war
    "keen_spirit": [star(0, 4, 44, 4, 0.24), star(0, 4, 24, 4, 0.36, 45)],
    "cast_again": [arc(0, 0, 32, 60, 215, 8), arc(0, 0, 32, 240, 395, 8), turned(shape([(-11, 0), (11, 0), (0, 16)]), 215, -27, -18), turned(shape([(-11, 0), (11, 0), (0, 16)]), 35, 27, 18), disc(0, 0, 10)],
    "quick_hands": [*[shape([(-34 + 21 * k, 34), (-14 + 21 * k, 0), (-34 + 21 * k, -34), (-24 + 21 * k, -34), (0 + 21 * k, 0), (-24 + 21 * k, 34)]) for k in range(3)]],
    "giant_slayer": [cut(shape([(-26, -30), (-28, 6), (-18, 26), (0, 34), (18, 26), (28, 6), (26, -30), (10, -36), (7, -8), (-7, -8), (-10, -36)]), shape([(-20, 4), (-6, 0), (-6, -6), (-20, -3)]), shape([(20, 4), (6, 0), (6, -6), (20, -3)]), stroke([(-16, 44), (6, 10)], 4.5)), curve([(-26, 12), (-42, 22), (-44, 42)], 9, 3), curve([(26, 12), (42, 22), (44, 42)], 9, 3)],
    "fourth_card": [cut(shape([(-2, -38), (-2, 38), (40, 38), (40, -38)]), star(19, 0, 15, 4, 0.36)), *[shape([(-12 - 14 * k, 34 - 4 * k), (-6 - 14 * k, 34 - 4 * k), (-6 - 14 * k, -34 + 4 * k), (-12 - 14 * k, -34 + 4 * k)]) for k in range(3)]],
    "first_blood": [drop(20, -16, 0.62), *blade(38, -8, 6, 0.95)],
    "double_edge": [shape([(0, 34), (30, 40), (42, 4), (30, -28), (0, -20), (-30, -28), (-42, 4), (-30, 40)]), stroke([(0, 40), (0, -46)], 8)],
    # Roots: flesh
    "sturdy_body": [heart(1.02, 2)],
    "strong_brew": flask(),
    "tempered_plate": [shape([(-30, 38), (-12, 34), (0, 24), (12, 34), (30, 38), (34, 8), (22, 2), (20, -36), (0, -42), (-20, -36), (-22, 2), (-34, 8)])],
    "bone_skin": [stroke([(-24, -26), (24, 26)], 12), disc(-31, -23, 8.5), disc(-22, -33, 8.5), disc(31, 23, 8.5), disc(22, 33, 8.5)],
    "third_flask": [*[turned(p, 0, dx, dy, 0.46) for dx, dy in ((0, 22), (-23, -18), (23, -18)) for p in flask()]],
    "victory_feast": [cut(shape([(-24, 24), (24, 24), (22, -28), (14, -36), (-14, -36), (-22, -28)]), stroke([(-8, 12), (-8, -24)], 5), stroke([(8, 12), (8, -24)], 5)), arc(24, -4, 14, -80, 80, 7), curve([(-28, 30), (-14, 40), (0, 32), (14, 40), (28, 30)], 11)],
    "second_dawn": [arc(0, -14, 20, 0, 180, 8), stroke([(-44, -16), (44, -16)], 7), stroke([(-26, -32), (26, -32)], 6), *[stroke([(34 * math.cos(math.radians(a)), -14 + 34 * math.sin(math.radians(a))), (50 * math.cos(math.radians(a)), -14 + 50 * math.sin(math.radians(a)))], 7, 4) for a in (25, 57, 90, 123, 155)]],
    # Roots: fortune
    "greedy_eye": [curve([(-44, 0), (-22, 22), (0, 27), (22, 22), (44, 0)], 7), curve([(-44, 0), (-22, -22), (0, -27), (22, -22), (44, 0)], 7), *coin(0, 0, 14)],
    "haggler": [stroke([(0, 40), (0, -36)], 7), stroke([(-34, 26), (34, 26)], 6.5), arc(-30, -2, 14, 180, 360, 8), arc(30, -2, 14, 180, 360, 8), stroke([(-18, -39), (18, -39)], 8), stroke([(-30, 24), (-43, -2)], 3), stroke([(-30, 24), (-17, -2)], 3), stroke([(30, 24), (43, -2)], 3), stroke([(30, 24), (17, -2)], 3)],
    "treasure_nose": [cut(shape([(-36, -34), (36, -34), (36, 4), (-36, 4)]), stroke([(0, 0), (0, -14)], 9)), shape([(-36, 10), (36, 10), (30, 30), (0, 37), (-30, 30)])],
    "lucky_star": [star(0, 2, 45, 5, 0.42)],
    "deep_bag": [shape([(-10, 18), (10, 18), (28, -6), (30, -26), (18, -40), (-18, -40), (-30, -26), (-28, -6)]), stroke([(-13, 23), (13, 23)], 6), shape([(-16, 42), (0, 34), (16, 42), (10, 28), (-10, 28)])],
    "keepsake": [arc(0, 22, 22, 20, 160, 5), stroke([(-21, 28), (-8, -2)], 5), stroke([(21, 28), (8, -2)], 5), cut(disc(0, -20, 20), star(0, -20, 11, 4, 0.4))],
    "grave_goods": [cut(shape([(-26, -42), (-26, 18), (-14, 36), (14, 36), (26, 18), (26, -42)]), stroke([(0, 22), (0, -16)], 6), stroke([(-11, 9), (11, 9)], 6))],
    # Roots: paths
    "nimble_step": [turned(boot(), 0, 0, 0, 1.0), *[turned(p, 0, -20, 14, 0.62) for p in wing(-1)]],
    "soul_magnet": [arc(0, 4, 24, 180, 360, 14), stroke([(-24, 6), (-24, 34)], 14), stroke([(24, 6), (24, 34)], 14), disc(0, 14, 7)],
    "open_road": [cut(shape([(-32, -40), (-32, 10), (-20, 32), (0, 41), (20, 32), (32, 10), (32, -40)]), shape([(-19, -44), (-19, 6), (-12, 20), (0, 27), (12, 20), (19, 6), (19, -44)])), shape([(-9, -40), (-3, 6), (3, 6), (9, -40)])],
    "time_bender": hourglass(),
    "old_map": [cut(shape([(-40, 28), (-14, 36), (14, 26), (40, 34), (40, -30), (14, -38), (-14, -28), (-40, -36)]), stroke([(-14, 34), (-14, -30)], 3.5), stroke([(14, 28), (14, -38)], 3.5), curve([(-32, -18), (-20, 6), (4, -4), (22, 14)], 5), star(28, 16, 9, 4, 0.4, 45))],
    "head_start": [stroke([(-24, 42), (-24, -44)], 7), cut(shape([(-20, 38), (34, 30), (18, 12), (34, -6), (-20, 0)]), star(-2, 18, 10, 4, 0.36))],
    "ash_road": [curve([(-4, -46), (18, -26), (-14, -4), (12, 16), (0, 30)], 13, 5), star(0, 40, 9, 4, 0.4), flame(-30, 12, 0.42), flame(32, 4, 0.42)],
}


def relief(name):
    """An emblem's heights and its disc: (height, disc, how much a place belongs to the emblem)."""
    x, y = bench(2.0 * HALF, 2.0 * HALF)
    unit = SHEET / 50.0
    inside = np.max([part(x / unit, y / unit) for part in EMBLEMS[name]], axis=0) * unit
    away = np.hypot(x, y)
    # The field is dished; the emblem stands on it with rounded shoulders.
    field = 0.9 * (away / DISC) ** 2
    raised = np.where(inside > 0.0, 1.0 + 1.9 * np.sqrt(np.clip(1.0 - (1.0 - np.clip(inside / 2.1, 0.0, 1.0)) ** 2, 0.0, 1.0)), 0.0)
    height = field + blur(raised.astype(np.float32), 0.35)
    height = height - 0.5 * smooth(-1.6, -0.3, inside) * smooth(0.0, -0.4, inside)
    return height, (away < DISC).astype(np.float32), smooth(-0.15, 0.35, inside).astype(np.float32)


def cast(name):
    height, cover, on = relief(name)
    metal = forge(height, cover, bright=1.7, rust=0.5, iron=GREY, seed=14 + sorted(EMBLEMS).index(name) % 7, samples=32)
    gray = metal[..., :3].mean(axis=-1)
    picture = np.stack([gray, on * cover, np.zeros_like(gray), metal[..., 3]], axis=-1).astype(np.float32)
    small = halve(picture, 2)
    small[..., :3] /= np.maximum(small[..., 3:4], 1e-3)
    os.makedirs(FOLDER, exist_ok=True)
    write_png(os.path.join(FOLDER, name + ".png"), (np.clip(small, 0.0, 1.0) * 255.0 + 0.5).astype(np.uint8))
    return small


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    sheet = None
    if "--sheet" in args:
        at = args.index("--sheet")
        sheet = args[at + 1]
        args = args[:at] + args[at + 2:]
    names = args or list(EMBLEMS)
    made = [cast(name) for name in names]
    print("EMBLEMS", len(made))
    if sheet:
        side = made[0].shape[0]
        across = 12
        rows = -(-len(made) // across)
        page = np.full((rows * (side + 8), across * (side + 8), 3), 0.03, np.float32)
        for i, picture in enumerate(made):
            top, left = (i // across) * (side + 8) + 4, (i % across) * (side + 8) + 4
            gray, on, alpha = picture[..., 0:1], picture[..., 1:2], picture[..., 3:4]
            lit = gray * np.array((1.0, 0.97, 0.94), np.float32) * (1.0 - 0.6 * on) + on * (0.25 + gray) * np.array((1.0, 0.62, 0.30), np.float32) * 0.8
            page[top:top + side, left:left + side] = page[top:top + side, left:left + side] * (1.0 - alpha) + lit * alpha
        write_png(sheet, (np.clip(page, 0.0, 1.0) * 255.0 + 0.5).astype(np.uint8))


if __name__ == "__main__":
    main()
