"""What the hero wears on his arms up to the elbow, besides the bracers he starts in (hero_coat.py): long
leather gloves, cuffs of goat's fur, plate vambraces with elbow guards, and steel gauntlets over mail; and
the fur boots that go with the cuffs.

They lie outside his sleeves, which are drawn in for them (hero_coat.tucked()). The gloves and the gauntlets
have hands of their own; under the rest he keeps his fingerless ones (the part "Hands" of his head's piece).
Every builder takes the fitting and returns a Piece, as in hero_coat.py.
"""
import math
import random

import bpy
from mathutils import Matrix, Vector, noise

import boss_gear as W
import hero_armor as A
import hero_coat as C
import hero_fur as F
import hero_gear as G
import painted as P

smooth, table = W.smooth, W.table

# The line his arms lie along in the rest pose, and where on it (metres from his middle) the elbow and the
# wrist are.
AXIS = Vector((0.0, 0.0695, 1.4545))
ELBOW, WRIST = 0.443, 0.683
FINGERS = ("index", "middle", "ring", "pinky")


# --- Helpers ------------------------------------------------------------------------------------------------

def way(a):
    """The way out of the arm at an angle round it: 0 up (the back of the hand), a quarter turn to his back."""
    return Vector((0.0, math.sin(a), math.cos(a)))


def arms(f):
    """The arms as the gloves find them: the drawn-in sleeves and the hands (made once)."""
    if not hasattr(f, "arms"):
        sleeves = C.tucked(C._copy(f.bodice, "arm_sleeves"))
        G._delete_faces(sleeves, lambda at, normal, face: abs(at.x) < 0.36)
        hands = C._copy(f.body, "arm_hands")
        G._delete_faces(hands, lambda at, normal, face: abs(at.x) < 0.655)
        f.arms = C.tree_of(sleeves, hands)
        f.arm_sleeves = C.tree_of(sleeves)
        for obj in (sleeves, hands):
            bpy.data.objects.remove(obj)
    return f.arms


def rounds(f, side, xs, count=32, stiff=0.65):
    """How far out the arm goes at each of xs and count angles round it, evened out the way stiff stuff spans
    a sleeve's folds."""
    tree = arms(f)
    raw = [[G._outer_radius(tree, Vector((side * x, AXIS.y, AXIS.z)), way(math.tau * j / count), 0.16) or 0.04 for j in range(count)] for x in xs]
    steps = len(xs) - 1
    full = [[max(raw[min(max(i + di, 0), steps)][(j + dj) % count] for di in (-1, 0, 1) for dj in (-2, -1, 0, 1, 2)) for j in range(count)] for i in range(steps + 1)]
    mean = [sum(row) / count for row in full]
    # Toward the wrist the arm is flat, and so is what's on it.
    share = [stiff * smooth(WRIST - 0.005, WRIST - 0.07, x) for x in xs]
    made = [[full[i][j] * (1.0 - share[i]) + mean[i] * share[i] for j in range(count)] for i in range(steps + 1)]
    for _round in range(2):
        made = [[(made[i][(j - 1) % count] + made[i][j] * 2.0 + made[i][(j + 1) % count]) / 4.0 for j in range(count)] for i in range(steps + 1)]
    return made


def tube(name, side, xs, radii, shape=lambda i, a: 0.0, slide=lambda i, a: 0.0):
    """A sleeve through rings round the arm at xs, shape(row, angle) metres outside radii and shifted slide
    toward the hand; marked by how far each point is from its ends. Returns it and its rows of points."""
    count = len(radii[0])
    laid = []
    for i, x in enumerate(xs):
        row = []
        for j in range(count):
            a = math.tau * j / count
            row.append(Vector((side * (x + slide(i, a)), AXIS.y, AXIS.z)) + way(a) * (radii[i][j] + shape(i, a)))
        laid.append(row)
    made = W.outward(W.grid(name, laid, closed=True), Vector((side * (xs[0] + xs[-1]) * 0.5, AXIS.y, AXIS.z)))
    C.mark(made, [min(abs(p.x - row0.x), abs(p.x - row1.x)) for row in laid for p, row0, row1 in zip(row, laid[0], laid[-1])], [j / count * 0.36 for _row in laid for j in range(count)])
    return made, laid


def forearm(end):
    """What holds stuff on the forearm: it bends with the elbow at one end and the wrist at the other."""
    def weights(p):
        x = abs(p.x)
        up, down = smooth(ELBOW + 0.035, ELBOW - 0.035, x) * 0.6, smooth(WRIST - 0.022, WRIST + 0.012, x)
        return {"upperarm_" + end: up, "lowerarm_" + end: (1.0 - up) * (1.0 - down), "hand_" + end: (1.0 - up) * down}
    return weights


def hand(f, side, gap=0.0042, start=0.662):
    """A close glove over one hand and its fingers, cut from the hand itself."""
    made = C._copy(f.body, "hand")
    G._delete_faces(made, lambda at, normal, face: at.x * side < start)
    normals = [vertex.normal.copy() for vertex in made.data.vertices]
    for vertex, normal in zip(made.data.vertices, normals):
        vertex.co += normal * gap
    made.data.update()
    return made


def strap(d, f, side, tree, x, wide, leather, metal, weights, buckle_at=-1.3, thick=0.0036, size=0.022, light=150):
    """A strap round the arm at x with its buckle on the front of it."""
    points = [Vector((side * x, AXIS.y, AXIS.z)) + way(math.tau * k / 36) * (G._outer_radius(tree, Vector((side * x, AXIS.y, AXIS.z)), way(math.tau * k / 36), 0.16) or 0.05) for k in range(36)]
    band, path = C.ribbon("strap", tree, points, wide, thick, 0.0008, across=2, closed=True, rounds=2, stiff=0.2)
    d.add(band, weights, leather, light=light)
    at, out = path[int(round(buckle_at / math.tau * 36)) % 36]
    d.add(C.placed(W.buckle((0.0, 0.0, 0.0), size, size * 1.15), at + out * (thick + 0.0016), out, (side, 0.0, 0.0)), weights, metal, light=64)


# --- Gloves -----------------------------------------------------------------------------------------------------

def gloves_piece(f, name="Gloves"):
    """Long gloves of black leather, creased at the wrist and sewn down the back of the hand, their tops
    folded over into oxblood cuffs."""
    d = C.Piece(name, f.rig, 1024)
    black = C.saddle("long_glove", (0.0165, 0.0135, 0.0125), sewn=0, rough=0.46, worn=0.5)
    ox, dark = C.saddle("glove_cuff", (0.082, 0.0125, 0.0105), sewn=0.006, rough=0.5, thread=(0.24, 0.17, 0.1)), C.saddle("glove_strap", (0.075, 0.04, 0.022), sewn=0)
    metal = C.plate("glove_buckle", (0.2, 0.125, 0.05), rust=0.1)
    for side, end in ((1, "l"), (-1, "r")):
        weights = forearm(end)
        fingers = hand(f, side)
        G._weights_from(fingers, f.body)
        d.add(fingers, None, black, light=820, round=1)
        over = C.tree_of(fingers)
        for y0, y1 in ((0.046, 0.05), (0.0665, 0.07), (0.087, 0.09)):
            # The three lines of stitching down the back of the hand.
            line = []
            for k in range(9):
                t = k / 8
                hit = over.ray_cast(Vector((side * (0.783 - 0.078 * t), y0 + (y1 - y0) * t, 1.6)), Vector((0.0, 0.0, -1.0)))[0]
                if hit:
                    line.append(hit + Vector((0.0, 0.0, 0.0002 - 0.0016 * (abs(t - 0.5) * 2.0) ** 4)))
            d.add(W.tube("seam", line, 0.0019, 5), "hand_" + end, black, light=40)
        xs = [0.481 + (0.7 - 0.481) * i / 22 for i in range(23)]
        radii = rounds(f, side, xs)

        def loose(i, a):
            x = xs[i]
            deep = W.creases(Vector((x * 30.0 + 0.8 * math.sin(a + side), a * 0.35 * side, 4.0)), 4.0 + side, 2.0) - 0.4
            return 0.0048 + 0.0045 * smooth(0.6, 0.5, x) + 0.0065 * deep * smooth(0.52, 0.6, x) * smooth(0.695, 0.67, x) - 0.0025 * smooth(0.68, 0.7, x)
        shaft, _laid = tube("shaft", side, xs, radii, loose)
        tree = C.tree_of(shaft)
        d.add(shaft, weights, black, light=560, round=1)
        # The folded top.
        top = rounds(f, side, [0.5, 0.52, 0.54], stiff=0.8)
        rows, count = [], len(top[0])
        for x, out in ((0.502, 0.006), (0.485, 0.0085), (0.4755, 0.0135), (0.4775, 0.0195), (0.492, 0.0215), (0.513, 0.0205), (0.533, 0.0215), (0.547, 0.0245)):
            row = []
            for j in range(count):
                a = math.tau * j / count
                wave = (0.007 * math.cos(a) + 0.004 * math.sin(a * 3.0 + side)) * smooth(0.49, 0.547, x) * (1.0 if out > 0.018 else 0.0)
                row.append(Vector((side * (x + wave), AXIS.y, AXIS.z)) + way(a) * (top[1][j] + out))
            rows.append(row)
        cuff = W.outward(W.grid("cuff", rows, closed=True), Vector((side * 0.51, AXIS.y, AXIS.z)))
        C.mark(cuff, [max(abs(rows[-1][j].x) - abs(p.x), 0.0) if i > 2 else 0.2 for i, row in enumerate(rows) for j, p in enumerate(row)], [j * 0.0125 for row in rows for j in range(count)])
        d.add(cuff, weights, ox, light=420, round=1)
        d.add(W.tube("cuff_edge", rows[-1], 0.0022, 4, closed=True), weights, ox, light=128)
        strap(d, f, side, tree, 0.664, 0.017, dark, metal, weights, size=0.022)
    return d


# Where a robe's wide sleeve ends over them (x, at rest).
CUFF_SLEEVE = 0.565


def cuffs_piece(f, name="Cuffs"):
    """Cuffs of a shaggy goat's fur bound round his forearms with crossed thongs."""
    d = F.Furred(name, f.rig, 512)
    hide = C.saddle("cuff_hide", (0.052, 0.03, 0.017), sewn=0, rough=0.7)
    thong, metal = C.saddle("cuff_thong", (0.03, 0.0175, 0.011), sewn=0), C.plate("cuff_ring", (0.2, 0.125, 0.05), rust=0.1)
    for side, end in ((1, "l"), (-1, "r")):
        weights = forearm(end)
        xs = [0.478 + (0.672 - 0.478) * i / 12 for i in range(13)]
        radii = rounds(f, side, xs, 24)
        swell = lambda i, a: 0.0045 + 0.007 * math.sin(math.pi * i / 12) ** 0.6
        under, laid = tube("hide", side, xs, radii, swell)
        tree = C.tree_of(under)
        # What's nearest the elbows is a part of its own: a robe's wide sleeves hide it.
        parts = (("Elbows", lambda x: x < CUFF_SLEEVE), (None, lambda x: x >= CUFF_SLEEVE))
        fur_on = {}
        for part, keeps in parts:
            half = C._copy(under, "hide_half")
            G._delete_faces(half, lambda at, normal, face, keeps=keeps: not keeps(abs(at.x)))
            fur_on[part] = C._copy(half, "fur_on")
            d.part = part
            d.add(half, weights, hide, light=150)
        d.part = None
        bpy.data.objects.remove(under)
        # Two thongs wound round it the opposite ways, and one tied off at each end.
        bound = []
        for turn in (1.0, -1.0):
            points = []
            for k in range(49):
                t = k / 48
                a, x = turn * (0.5 + t * math.tau * 1.5), 0.505 + 0.142 * t
                at = Vector((side * x, AXIS.y, AXIS.z))
                points.append(at + way(a) * ((G._outer_radius(tree, at, way(a), 0.16) or 0.06) + 0.0055))
            bound.append(points)
        for x in (0.502, 0.65):
            at = Vector((side * x, AXIS.y, AXIS.z))
            bound.append([at + way(math.tau * k / 24) * ((G._outer_radius(tree, at, way(math.tau * k / 24), 0.16) or 0.06) + 0.0055) for k in range(25)])
        for points in bound:
            for part, keeps in parts:
                run = [point for point in points if keeps(abs(point.x))]
                if len(run) > 2:
                    d.part = part
                    d.add(W.tube("thong", run, 0.0038, 5), weights, thong, light=20 + int(3.5 * len(run)))
        d.part = None
        lines = [point for points in bound for point in points]
        near = lambda p: min((p - other).length for other in lines)
        # The fur lies toward the hand, pressed down where it's bound.
        flow = lambda p, n: Vector((side, -0.25, -0.22))
        for part, on in fur_on.items():
            d.part = part
            d.fur(F.coat(on, "Goat", flow, 95, (0.036, 0.056), (0.022, 0.032), (0.008, 0.02), size=lambda p: 0.55 + 0.45 * smooth(0.004, 0.022, near(p)), apart=0.0075,
                         seed=21 + side + (4 if part else 0), name="cuff_fur"), weights)
            d.fur(F.under(on, "Goat", 150, "cuff_under"), weights)
        mean = lambda i: sum(radii[i]) / len(radii[i])
        for x, back, r, long in ((0.488, -1.0, mean(1), (0.026, 0.038)), (0.66, 1.0, mean(11), (0.036, 0.052))):
            d.part = "Elbows" if back < 0.0 else None
            rows = []
            for k in range(33):
                a = math.tau * k / 32
                rows.append((Vector((side * x, AXIS.y, AXIS.z)) + way(a) * (r + 0.008), (Vector((side * back, 0.0, 0.0)) + way(a) * 0.45).normalized(), way(a)))
            d.fur(F.fringe(rows, "Goat", long, (0.022, 0.03), (0.004, 0.014), 0.0085, seed=31 + side + int(x * 100), name="cuff_fringe"), weights)
        d.part = None
        at, out = Vector((side * 0.65, AXIS.y, AXIS.z)) + way(-0.5) * ((G._outer_radius(tree, Vector((side * 0.65, AXIS.y, AXIS.z)), way(-0.5), 0.16) or 0.05) + 0.011), way(-0.5)
        d.add(W.ring("tie", (0.0, 0.0, 0.0), 0.0085, 0.0022, 16, 5, Matrix.Translation(at) @ out.to_track_quat('Z', 'Y').to_matrix().to_4x4()), weights, metal)
    return d


def dome(f, side, lift, spread, rows=9, columns=22, point=0.0, center=ELBOW, wide=1.0, turn=0.0):
    """A cap over the point of the elbow, which is at his back when he stretches out his arms: rows of points
    from its rim in to its middle, spread degrees out from there, lift outside the sleeve."""
    tree = arms(f)
    middle = Vector((side * center, AXIS.y + 0.004, AXIS.z))
    ahead = Vector((0.0, math.cos(turn), math.sin(turn)))
    along, over = Vector((side, 0.0, 0.0)), Vector((0.0, -math.sin(turn), math.cos(turn)))
    laid = []
    for i in range(rows + 1):
        polar = math.radians(spread * (1.0 - i / rows))
        row = []
        for j in range(columns):
            a = math.tau * j / columns
            out = (ahead * math.cos(polar) + (along * math.cos(a) * wide + over * math.sin(a)) * math.sin(polar)).normalized()
            far = G._outer_radius(tree, middle, out, 0.16) or 0.07
            keel = 0.0035 * math.exp(-((math.cos(a) * math.sin(polar)) / 0.1) ** 2)
            row.append((out, far, keel, polar))
        laid.append(row)
    even = [[max(cell[1] for cell in laid[i]) * 0.5 + 0.5 * sum(cell[1] for cell in laid[i]) / columns for _j in range(columns)] for i in range(rows + 1)]
    share = lambda i: 0.7 * smooth(0.0, 0.5, i / rows)
    return [[middle + out * (even[i][j] * share(i) + far * (1.0 - share(i)) + lift * (0.45 + 0.55 * smooth(0.0, 0.4, i / rows)) + keel * smooth(0.0, 0.3, i / rows) + point * math.exp(-(polar / 0.42) ** 2))
             for j, (out, far, keel, polar) in enumerate(laid[i])] for i in range(rows + 1)]


def vambraces_piece(f, name="Vambraces"):
    """Blued steel closed round the forearms, ridged down the back of the arm and edged with brass, with
    guards over the elbows."""
    d = C.Piece(name, f.rig, 1024)
    blue = C.plate("vambrace", (0.05, 0.057, 0.075), bright=0.55, rust=0.12, rough=0.34)
    brass = C.plate("vambrace_rim", (0.2, 0.118, 0.042), bright=0.85, rust=0.06, rough=0.32)
    leather, steel = C.saddle("vambrace_strap", (0.04, 0.0235, 0.0145), sewn=0), C.plate("vambrace_buckle", (0.19, 0.19, 0.2), rust=0.2)
    for side, end in ((1, "l"), (-1, "r")):
        weights = forearm(end)
        xs = [0.486 + (0.671 - 0.486) * i / 14 for i in range(15)]
        radii = rounds(f, side, xs, 40, stiff=0.85)

        def closed(i, a):
            t = i / 14
            turned = (a + math.pi) % math.tau - math.pi
            keel = 0.0065 * math.exp(-(turned / 0.17) ** 2) * smooth(0.0, 0.12, t)
            # The outer half laps over the inner one.
            half = 0.0026 * smooth(2.02, 1.9, abs(turned))
            return 0.0052 + 0.0125 * smooth(0.22, 0.0, t) ** 1.5 + 0.0055 * smooth(0.86, 1.0, t) + keel + half
        slide = lambda i, a: -0.014 * math.exp(-(((a + math.pi) % math.tau - math.pi) / 0.55) ** 2) * smooth(0.3, 0.0, i / 14)
        plate, laid = tube("vambrace", side, xs, radii, closed, slide)
        tree = C.tree_of(plate)
        G._thicken(plate, 0.0022)
        d.add(plate, "lowerarm_" + end, blue, light=680)
        for row in (laid[0], laid[-1]):
            d.add(W.tube("rolled", row, 0.0036, 6, closed=True), "lowerarm_" + end, brass, light=190)
        # The seams its halves close on, and the ridge between two brass lines.
        for a, radius in ((1.96, 0.0026), (-1.96, 0.0026), (0.3, 0.0024), (-0.3, 0.0024)):
            line = [Vector((side * x, AXIS.y, AXIS.z)) + way(a) * ((G._outer_radius(tree, Vector((side * x, AXIS.y, AXIS.z)), way(a), 0.16) or 0.05) + 0.0006) for x in xs[1:-1]]
            d.detail(W.tube("line", line, radius, 6), brass)
        for x in (0.532, 0.628):
            strap(d, f, side, tree, x, 0.015, leather, steel, "lowerarm_" + end, buckle_at=-1.25, size=0.02)
        for a in (1.72, -1.72):
            for x in (0.51, 0.58, 0.652):
                at = Vector((side * x, AXIS.y, AXIS.z))
                d.detail(W.stud(at + way(a) * ((G._outer_radius(tree, at, way(a), 0.16) or 0.05) + 0.0004), way(a), 0.0046), brass)
        # The elbow: a pointed cap between two lames.
        d.part = "Elbows"
        bend = {"upperarm_" + end: 0.5, "lowerarm_" + end: 0.5}
        cap = dome(f, side, 0.009, 62.0, point=0.016, turn=0.12)
        shell = W.outward(W.grid("elbow", cap, closed=True), Vector((side * ELBOW, AXIS.y - 0.05, AXIS.z)))
        G._thicken(shell, 0.0022)
        d.add(shell, lambda p, bend=bend: bend, blue, light=380)
        d.add(W.tube("rolled", cap[0], 0.0036, 6, closed=True), lambda p, bend=bend: bend, brass, light=130)
        for shift, hold in ((-0.043, 0.22), (0.041, 0.8)):
            share = {"upperarm_" + end: 1.0 - hold, "lowerarm_" + end: hold}
            arc = []
            for width, up in ((-0.021, 0.0045), (0.0, 0.0085), (0.021, 0.0045)):
                row = []
                for k in range(17):
                    a = math.radians(90.0 - 82.0 + 164.0 * k / 16)
                    at = Vector((side * (ELBOW + shift + width), AXIS.y, AXIS.z))
                    row.append(at + way(a) * (max(G._outer_radius(f.arms, at, way(a + s), 0.16) or 0.06 for s in (-0.25, 0.0, 0.25)) + up))
                arc.append(row)
            lame = W.outward(W.grid("lame", arc), Vector((side * (ELBOW + shift), AXIS.y - 0.04, AXIS.z)))
            G._thicken(lame, 0.002)
            d.add(lame, lambda p, share=share: share, blue, light=90)
        belt = arms(f)
        points = [Vector((side * ELBOW, AXIS.y, AXIS.z)) + way(math.radians(150.0 + 240.0 * k / 20)) * (G._outer_radius(belt, Vector((side * ELBOW, AXIS.y, AXIS.z)), way(math.radians(150.0 + 240.0 * k / 20)), 0.16) or 0.06) for k in range(21)]
        band, _path = C.ribbon("elbow_strap", belt, points, 0.018, 0.0035, 0.0015, across=2, rounds=6, stiff=0.3)
        d.add(band, lambda p, bend=bend: bend, leather, light=70)
        d.part = None
    return d


def finger_plates(f, d, side, end, over, steel, rim):
    """Lames over the fingers' backs, one or two to each bone of theirs."""
    bones = f.rig.data.bones
    world = f.rig.matrix_world
    for finger in FINGERS + ("thumb",):
        for joint in ("01", "02", "03"):
            bone = bones.get("%s_%s_%s" % (finger, joint, end))
            if bone is None or (finger == "thumb" and joint == "01"):
                continue
            head, tail = world @ bone.head_local, world @ bone.tail_local
            along = (tail - head).normalized()
            up = Vector((0.0, 0.0, 1.0)) if finger != "thumb" else Vector((0.25 * side, -0.62, 0.75))
            up = (up - along * up.dot(along)).normalized()
            across = along.cross(up).normalized()
            long = (tail - head).length
            low, high = (0.12, 1.02) if joint == "01" else (-0.04, 1.0)
            if joint == "03":
                high = 0.92
            rows = []
            for t, lift in ((low, 0.0026), (low + 0.08, 0.0036), (high - 0.12, 0.003), (high, 0.0014)):
                middle = head + along * long * t
                row = []
                for k in range(8):
                    a = math.radians(-96.0 + 192.0 * k / 7)
                    out = up * math.cos(a) + across * math.sin(a)
                    hit = over.ray_cast(middle + out * 0.03, -out, 0.03)[0]
                    far = min((hit - middle).length if hit else 0.0125, 0.0155)
                    row.append(middle + out * (far + lift))
                rows.append(row)
            lame = W.outward(W.grid("finger", rows), (head + tail) * 0.5)
            G._thicken(lame, 0.0012)
            d.add(lame, bone.name, steel, light=28)


def gauntlets_piece(f, name="Gauntlets"):
    """Bright steel gauntlets: lames over the fingers, a studded plate over the knuckles, a flared cuff drawn up
    to a point, and a sleeve of mail above it to the elbow."""
    d = C.Piece(name, f.rig, 1024)
    steel, rim = C.plate("gauntlet", (0.135, 0.137, 0.145), bright=0.85, rust=0.16), C.plate("gauntlet_rim", (0.22, 0.218, 0.215), bright=0.95, rust=0.1)
    black, lined = C.saddle("gauntlet_glove", (0.019, 0.0145, 0.0125), sewn=0, rough=0.55), C.saddle("gauntlet_lining", (0.075, 0.012, 0.0105), sewn=0)
    rings, brass = W.mail("gauntlet_mail", rust=0.35), C.plate("gauntlet_stud", (0.2, 0.118, 0.042), bright=0.9, rust=0.05)
    for side, end in ((1, "l"), (-1, "r")):
        weights, on_hand = forearm(end), "hand_" + end
        fingers = hand(f, side, 0.0036)
        G._weights_from(fingers, f.body)
        d.add(fingers, None, black, light=480, round=1)
        over = C.tree_of(fingers)
        finger_plates(f, d, side, end, over, steel, rim)

        def back(x, y, lift):
            """A place over the back of the hand."""
            hit = over.ray_cast(Vector((side * x, y, 1.6)), Vector((0.0, 0.0, -1.0)))[0]
            return Vector((side * x, y, (hit.z if hit else 1.45) + lift))
        # The back of the hand: three lames from the wrist and a domed plate to the knuckles.
        for x0, x1, near, wide0, wide1, lift in ((0.694, 0.713, 0.0665, 0.036, 0.04, 0.0072), (0.708, 0.727, 0.0672, 0.04, 0.0445, 0.0062), (0.722, 0.793, 0.0685, 0.0445, 0.0535, 0.0052)):
            rows = []
            steps = 7 if x1 > 0.75 else 3
            for i in range(steps + 1):
                t = i / steps
                x, wide = x0 + (x1 - x0) * t, wide0 + (wide1 - wide0) * t
                row = []
                for k in range(13):
                    u = -1.0 + 2.0 * k / 12
                    y = near + u * wide
                    keel = 0.0024 * math.exp(-(u / 0.16) ** 2)
                    spot = back(x, min(max(y, near - wide * 0.86), near + wide * 0.86), lift + keel + 0.002 * smooth(0.2, 0.0, t))
                    spot.y = y
                    spot.z -= 0.014 * max(abs(u) - 0.72, 0.0) / 0.28
                    row.append(spot)
                rows.append(row)
            lame = W.outward(W.grid("back", rows), Vector((side * (x0 + x1) * 0.5, near, 1.42)))
            G._thicken(lame, 0.0018)
            d.add(lame, on_hand, steel, light=170 if steps == 7 else 64)
            d.add(W.tube("rolled", rows[-1], 0.0019, 5), on_hand, rim, light=60)
        knuckle_rows = []
        ys = [0.0115 + 0.112 * k / 28 for k in range(29)]
        centers = [f.rig.matrix_world @ f.rig.data.bones["%s_01_%s" % (finger, end)].head_local for finger in FINGERS]
        for x_, up in ((-0.0125, 0.0045), (-0.006, 0.0088), (0.004, 0.0092), (0.0115, 0.0042)):
            row = []
            for y in ys:
                close = min(centers, key=lambda c: abs(c.y - y))
                bump = math.exp(-((y - close.y) / 0.0078) ** 2)
                line = table(y, sorted((c.y, abs(c.x)) for c in centers))
                spot = back(line + 0.003 + x_, min(max(y, 0.019), 0.117), up * (0.55 + 0.45 * bump))
                spot.y = y
                row.append(spot)
            knuckle_rows.append(row)
        guard = W.outward(W.grid("knuckles", knuckle_rows), Vector((side * 0.79, 0.0685, 1.42)))
        G._thicken(guard, 0.0016)
        d.add(guard, on_hand, steel, light=150)
        for c in centers:
            at = back(abs(c.x) + 0.002, c.y, 0.0098)
            d.add(W.spike(at, Vector((0.15 * side, 0.0, 1.0)).normalized(), 0.0115, 0.0056), on_hand, brass, light=10)
        # The cuff: close at the wrist, wide open at the forearm, its lining red.
        xs = [0.703, 0.694, 0.683, 0.67, 0.654, 0.637, 0.619, 0.6, 0.581, 0.563, 0.549]
        radii = rounds(f, side, xs[::-1], 40, stiff=0.7)[::-1]
        open_ = [0.0075, 0.0055, 0.0052, 0.0056, 0.0066, 0.0085, 0.0112, 0.015, 0.0198, 0.0252, 0.0292]
        keel = lambda a, wide=0.16: math.exp(-(((a + math.pi) % math.tau - math.pi) / wide) ** 2)
        cuff, laid = tube("cuff", side, xs, radii, lambda i, a: open_[i] + 0.005 * keel(a), lambda i, a: -0.024 * keel(a, 0.6) * (i / 10) ** 2)
        inside = C._copy(cuff, "cuff_lining")
        for vertex, normal in zip(inside.data.vertices, [v.normal.copy() for v in cuff.data.vertices]):
            vertex.co -= normal * 0.0026
        inside.data.flip_normals()
        d.add(cuff, weights, steel, light=440)
        d.add(inside, weights, lined, light=150)
        d.add(W.tube("rolled", laid[-1], 0.0038, 6, closed=True), weights, rim, light=160)
        d.add(W.tube("rolled", laid[0], 0.0024, 5, closed=True), weights, rim, light=90)
        cuff_tree = C.tree_of(cuff)
        for a in (0.42, 0.95, 1.5, -0.42, -0.95, -1.5):
            at = Vector((side * (0.566 if abs(a) > 0.5 else 0.56), AXIS.y, AXIS.z))
            hit = cuff_tree.ray_cast(at + way(a) * 0.16, -way(a), 0.16)
            if hit[0]:
                d.add(W.stud(hit[0] + way(a) * 0.0006, way(a), 0.0046), weights, brass)
        # The mail, from inside the cuff to the elbow.
        xs = [0.474 + (0.62 - 0.474) * i / 12 for i in range(13)]
        radii = rounds(f, side, xs, 40, stiff=0.4)
        mail, laid = tube("mail", side, xs, radii, lambda i, a: 0.0062 + 0.0016 * math.sin(a * 5.0 + i * 0.7))
        flat_places = [(j / 40, i / 12) for i in range(13) for j in range(40)]
        A.flat(mail, flat_places, 25.0, 9.2, closed=True)
        d.add(mail, weights, rings, light=300)
        d.add(W.tube("mail_rim", laid[0], 0.0034, 5, closed=True), weights, black, light=150)
    return d


# --- Boots -------------------------------------------------------------------------------------------------------

def furboots_piece(f, name="Furboots"):
    """Boots for the snow: brown hide with a shaggy goat's fur outside over the shins, bound with thongs
    and thick round the top."""
    d = F.Furred(name, f.rig, 1024)
    hide = C.saddle("furboot", (0.058, 0.0335, 0.0185), sewn=0, mud=(-0.03, 0.12, C.MUD), rough=0.66)
    thong = C.saddle("furboot_thong", (0.028, 0.0165, 0.0105), sewn=0, mud=(-0.03, 0.12, C.MUD))
    sole_leather = C.saddle("furboot_sole", (0.02, 0.013, 0.009), sewn=0, mud=(0.0, 0.06, C.MUD))
    for side, end in ((1, "l"), (-1, "r")):
        shoe, sole = A.legs(f, side, 0.45, 0.009, 0.0085)
        G._weights_from(shoe, f.body)
        G._weights_from(sole, f.body)
        tree = C.tree_of(shoe)
        calf = "calf_" + end

        def on(z, a, lift):
            at, out = A.leg_axis(side, z), Vector((math.sin(a), -math.cos(a), 0.0))
            return at + out * ((G._outer_radius(tree, at, out, 0.25) or 0.06) + lift)
        fur_on = C._copy(shoe, "fur_on")
        G._delete_faces(fur_on, lambda at, normal, face: at.z < 0.135)
        d.add(shoe, None, hide, light=900, round=1)
        d.add(sole, None, sole_leather)
        bound = []
        for turn in (1.0, -1.0):
            bound.append([on(0.15 + 0.235 * k / 60, turn * (0.3 + k / 60 * math.tau * 1.75), 0.0075) for k in range(61)])
        for z in (0.15, 0.392):
            bound.append([on(z, math.tau * k / 28, 0.0075) for k in range(29)])
        for points in bound:
            d.add(W.tube("thong", points, 0.0044, 5), calf, thong, light=260 if len(points) == 61 else 120)
        # The ends of the knot.
        for k, (x, long) in enumerate(((-0.012, 0.085), (0.014, 0.07))):
            top = on(0.388, 0.5 * side, 0.013)
            line = [top + Vector((x * t * side, -0.012 * math.sin(math.pi * t), -long * t)) for t in (0.0, 0.25, 0.5, 0.75, 1.0)]
            d.add(W.tube("tie", line, [0.004, 0.0038, 0.0036, 0.0036, 0.005], 5), calf, thong)
        lines = [point for points in bound for point in points]
        near = lambda p: min((p - other).length for other in lines)
        down = lambda p, n: Vector((0.0, 0.0, -1.0)) + n * 0.1
        d.fur(F.coat(fur_on, "Goat", down, 330, (0.05, 0.08), (0.028, 0.04), (0.008, 0.022), size=lambda p: (0.55 + 0.45 * smooth(0.005, 0.03, near(p))) * (0.7 + 0.3 * smooth(0.14, 0.2, p.z)), apart=0.012, seed=41 + side, name="boot_fur"), fur_on)
        for z, long, up, flare in ((0.448, (0.05, 0.07), (0.01, 0.024), 0.9), (0.438, (0.06, 0.085), (0.014, 0.028), 0.75)):
            rows = []
            for k in range(41):
                a = math.tau * k / 40
                out = Vector((math.sin(a), -math.cos(a), 0.0))
                rows.append((on(z, a, 0.004), (out * flare + Vector((0.0, 0.0, -0.75))).normalized(), (out + Vector((0.0, 0.0, 0.6))).normalized()))
            d.fur(F.fringe(rows, "Goat", long, (0.03, 0.042), up, 0.0105, seed=51 + side + int(z * 1000), name="boot_top"), fur_on)
        rows = []
        for k in range(33):
            a = math.tau * k / 32
            out = Vector((math.sin(a), -math.cos(a), 0.0))
            rows.append((on(0.446, a, 0.001), (out * 0.35 + Vector((0.0, 0.0, 1.0))).normalized(), out))
        d.fur(F.fringe(rows, "Goat", (0.026, 0.038), (0.024, 0.034), (0.004, 0.012), 0.011, seed=61 + side, name="boot_lip"), fur_on)
        under = C._copy(fur_on, "under")
        d.fur(F.under(under, "Goat", 420, "boot_under"), fur_on)
    return d


PIECES = {"Gloves": gloves_piece, "Cuffs": cuffs_piece, "Vambraces": vambraces_piece, "Gauntlets": gauntlets_piece, "Furboots": furboots_piece}
