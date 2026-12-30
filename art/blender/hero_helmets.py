"""More helmets for the hero: a northern cap, a war hat, a barbute, a great helm, a horned helm and a
wolf's head worn as a hood (the first four are in hero_armor.py).

They all fit the same head. The open ones go over the coif or leave his beard out; the barbute and the great
helm shut him in, so they bring a mail collar of their own instead of the coif.
"""
import math

import bmesh
import bpy
import numpy
from mathutils import Euler, Matrix, Vector, geometry, noise

import boss_gear as W
import hero_armor as A
import hero_coat as C
import hero_fur as F
import hero_gear as G
import painted as P

smooth, table = W.smooth, W.table

BRASS = (0.17, 0.105, 0.036)
# Plates are cut from a flat sheet bent round the head: an angle a lies a * BEND across it.
BEND = 0.1


# --- Helpers ------------------------------------------------------------------------------------------------

class Skull:
    """How far out his head is in every direction, bare or in the coif, for fitting helmets on it."""

    def __init__(self, f):
        hood, _border, middle = A.coif_mesh(f)
        self.y, self.top = middle.y, max(vertex.co.z for vertex in hood.data.vertices)
        self.hood, self.skin = C.tree_of(hood), C.tree_of(f.body)
        bpy.data.objects.remove(hood)

    def at(self, a, out, z):
        """The place at an angle from the front (his left positive), out metres from the head's middle."""
        return Vector((math.sin(a) * out, self.y - math.cos(a) * out, z))

    def _far(self, tree, a, z):
        return G._outer_radius(tree, Vector((0.0, self.y, z)), Vector((math.sin(a), -math.cos(a), 0.0)), 0.3) or 0.0

    def bare(self, a, z):
        return self._far(self.skin, a, z)

    def hooded(self, a, z):
        return max(self._far(self.hood, a, z), self.bare(a, z) + 0.0085)

    def girth(self, heights, far=None, rounds=5, count=72):
        """How wide the head is at its widest over some heights, evened out: a function of the angle."""
        far = far or self.bare
        widest = even([max(far(math.tau * k / count, z) for z in heights) for k in range(count)], rounds)

        def out(a):
            at = a / math.tau % 1.0 * count
            k = int(at) % count
            return widest[k] + (widest[(k + 1) % count] - widest[k]) * (at - int(at))
        return out


def skull(f):
    if not hasattr(f, "skull"):
        f.skull = Skull(f)
    return f.skull


def even(values, rounds):
    """A closed row of numbers with its bumps smoothed away."""
    for _round in range(rounds):
        values = [(values[k - 1] + values[k] * 2.0 + values[(k + 1) % len(values)]) * 0.25 for k in range(len(values))]
    return values


def dome(head, ring, top, steps=14, square=1.75, full=0.6):
    """The rows of points that close a level ring of them over the head, up to a crown at top."""
    low = ring[0].z
    rows = []
    for k in range(1, steps + 1):
        u = k / steps
        shrink = max(1.0 - u ** square, 0.0) ** full
        rows.append([Vector((p.x * shrink, head.y + (p.y - head.y) * shrink, low + (top - low) * u ** 0.95)) for p in ring])
    return rows


def keel(rows, head, high, wide=0.0085, low=1.7, whole=1.76):
    """Raises a ridge along the middle of a helmet's rows, from height low up."""
    for row in rows:
        for p in row:
            out = Vector((0.0, p.y - head.y, (p.z - 1.7) * 1.2)).normalized()
            p += out * high * math.exp(-(p.x / wide) ** 2) * smooth(low, whole, p.z)
    return rows


def _inside(points, rows):
    """Which of some flat points lie inside closed rows of them (what's inside two of them is a hole)."""
    points = numpy.asarray(points)
    found = numpy.zeros(len(points), bool)
    for row in rows:
        for (ax, ay), (bx, by) in zip(row, row[1:] + row[:1]):
            if ay != by:
                found ^= ((ay > points[:, 1]) != (by > points[:, 1])) & (points[:, 0] < (bx - ax) * (points[:, 1] - ay) / (by - ay) + ax)
    return found


def _clear(points, rows, gap):
    """Which of some flat points are at least gap from every closed row."""
    points = numpy.asarray(points)
    free = numpy.ones(len(points), bool)
    for row in rows:
        for a, b in zip(row, row[1:] + row[:1]):
            a, way = numpy.array(a), numpy.array(b) - numpy.array(a)
            t = numpy.clip(((points - a) @ way) / max(way @ way, 1e-12), 0.0, 1.0)
            free &= numpy.hypot(*(points - a - t[:, None] * way).T) > gap
    return free


def cut(name, place, outline, holes=(), step=0.006):
    """A sheet cut to a closed outline, with holes, and stood in space by place(x, y): even triangles about
    step wide. Returns it with its borders there, the outline's first."""
    rows = []
    for row in (outline, *holes):
        dense = []
        for a, b in zip(row, list(row[1:]) + [row[0]]):
            count = max(int(math.dist(a, b) / step + 0.35), 1)
            dense += [(a[0] + (b[0] - a[0]) * k / count, a[1] + (b[1] - a[1]) * k / count) for k in range(count)]
        rows.append(dense)
    points, edges = [], []
    for row in rows:
        edges += [(len(points) + k, len(points) + (k + 1) % len(row)) for k in range(len(row))]
        points += row
    xs, ys = zip(*rows[0])
    lattice = [(min(xs) + (i + 0.5 * (j % 2)) * step, min(ys) + j * step * 0.87) for j in range(int((max(ys) - min(ys)) / step / 0.87) + 1) for i in range(int((max(xs) - min(xs)) / step) + 1)]
    good = _inside(lattice, rows) & _clear(lattice, rows, step * 0.55)
    points += [spot for spot, keep in zip(lattice, good) if keep]
    spots, _edges, faces, *_origins = geometry.delaunay_2d_cdt([Vector(p) for p in points], edges, [], 0, 1e-7)
    # Without the slivers between points in a line: they have no normal to speak of.
    faces = [face for face in faces if abs(geometry.area_tri(*(spots[k].to_3d() for k in face))) > step * step * 0.01]
    middles = [sum((spots[k] for k in face), Vector((0.0, 0.0))) / len(face) for face in faces]
    faces = [face for face, keep in zip(faces, _inside(middles, rows)) if keep]
    return W.mesh(name, [place(*spot) for spot in spots], faces, tidy=False), [[place(*p) for p in row] for row in rows]


def curve(points, steps=6, closed=False):
    """A smooth flat row through flat points."""
    made = W.spline([Vector((x, y, 0.0)) for x, y in (list(points) + [points[0]] if closed else points)], steps)
    return [(p.x, p.y) for p in (made[:-1] if closed else made)]


def mirrored(points):
    return [(-x, y) for x, y in reversed(points)]


def degrees(points):
    """A flat row from places given in degrees round the head and metres up."""
    return [(math.radians(a) * BEND, z) for a, z in points]


def studs(d, tree, points, surface, weights="Head", radius=0.0055, lift=0.0):
    """Rivets on a surface at the places nearest to points."""
    for point in points:
        hit, normal, _index, _distance = tree.find_nearest(point)
        if normal.dot(point - Vector((0.0, 0.0, point.z))) < 0.0 and abs(normal.z) < 0.7:
            normal = -normal
        d.add(W.stud(hit + normal * lift, normal, radius), weights, surface)


def collar(d, f, mail, brass):
    """Mail from inside a closed helmet down round his neck and out over the shoulders."""
    head = skull(f)
    turning = W.on_neck(1.54, 1.63)
    pitch, columns = 0.0105, 60
    # The tunic's own collar stands high at the nape: the mail lies outside it, and only above it goes in close.
    clear = lambda a: table(abs((a + math.pi) % math.tau - math.pi), [(0.0, 1.512), (0.9, 1.525), (1.55, 1.558), (2.0, 1.588), (math.pi, 1.588)])
    rows = []
    for z in [1.44, 1.46, 1.48, 1.5, 1.515, 1.53, 1.545, 1.56, 1.573, 1.585, 1.596, 1.608, 1.622, 1.64]:
        close = even([head.bare(math.tau * k / columns, z) + 0.011 for k in range(columns)], 3)
        row = []
        for k in range(columns):
            a = math.tau * k / columns
            outer = head.hooded(a, max(z, 1.5)) + 0.002
            row.append(head.at(a, outer + (close[k] - outer) * smooth(clear(a), clear(a) + 0.026, z), z))
        rows.append(row)
    neck = W.outward(W.grid("collar", rows, closed=True), Vector((0.0, 0.03, 1.55)), axis=True)
    around = round(math.tau * 0.1 / pitch)
    W.chart(neck, lambda p, _face: (math.atan2(p.x, -(p.y - 0.026)) / math.tau * around, p.z / pitch), around)

    def on_head(p):
        down = smooth(1.515, 1.455, p.z)
        return {"spine_03": down, "neck_01": 1.0 - down} if down > 0.0 else turning(p)
    d.add(neck, on_head, mail, light=520, round=1)
    solid = C.shoulders(f.pose, f.bodice, f.body)
    under, places, weights = C.mantle("collar_mantle", f.pose, 0.005, [solid], [f.bodice], lambda a: 0.112 + 0.02 * abs(math.sin(a)) + 0.022 * max(math.cos(a), 0.0), seed=8.0, columns=64, lengths=11,
                                      drop=0.9, pleats=5.0, depth=0.0, neck=(0.1, 0.096))
    bpy.data.objects.remove(solid)
    f.pose.undo(under, weights)
    A.flat(under, places, round(math.tau * 0.2 / 0.0125), round(0.14 / 0.0125), True)
    hem = C._hem_of(under)
    d.add(under, None, mail, light=760, round=1)
    edge = W.tube("collar_hem", (hem[:-1] if (hem[0] - hem[-1]).length < 1e-5 else hem)[::2], 0.004, 4, closed=True)
    G._weights_from(edge, under)
    d.add(edge, None, brass, light=250)


# --- Open ones ----------------------------------------------------------------------------------------------------

def cap_piece(f, name="Cap"):
    """A northerner's cap: six gores of thick leather, a roll of gray fur at the brow, and flaps lined with
    the same fur over the ears and the nape."""
    d = F.Furred(name, f.rig, 1024)
    hide, flap = C.saddle("cap", (0.05, 0.027, 0.0155), sewn=0.0055, rough=0.62, thread=(0.17, 0.14, 0.1)), C.saddle("cap_flap", (0.036, 0.02, 0.0125), sewn=0.007, rough=0.62)
    head, count, low = skull(f), 96, 1.724
    out = even([head.bare(math.tau * j / count, z) + 0.0105 for z in (low,) for j in range(count)], 4)
    rows = [[head.at(math.tau * j / count, out[j] * wide, z) for j in range(count)] for z, wide in ((low - 0.012, 0.995), (low, 1.0), (low + 0.014, 1.0))]
    rows += dome(head, rows[-1], 1.8365, 15, 1.9, 0.56)
    gores, edge, along = 6, [], []
    for i, row in enumerate(rows):
        for j, p in enumerate(row):
            from_seam = abs((j / count * gores + 0.5) % 1.0 - 0.5) / gores * math.tau
            far = math.hypot(p.x, p.y - head.y)
            edge.append(from_seam * far)
            along.append(i * 0.0095)
            swell = 0.0055 * math.sin(math.pi * (j / count * gores % 1.0)) ** 0.8 * smooth(low, low + 0.04, p.z)
            p += Vector((p.x, p.y - head.y, (p.z - 1.74) * 0.9)).normalized() * swell
    crown = C.mark(W.grid("gores", rows, closed=True), edge, along)
    d.add(W.outward(crown, Vector((0.0, head.y, 1.72))), "Head", hide, light=760, round=1)
    d.add(W.turned("button", [(-0.003, 0.0125), (0.0015, 0.0125), (0.0055, 0.0085), (0.007, 0.002)], 12, (0.0, head.y, 1.8365)), "Head", flap)
    # The flaps hang from under the fur.
    wall = head.girth((1.69, 1.7, 1.71, 1.72), rounds=4)
    place = lambda x, z: head.at(x / BEND, max(wall(x / BEND) + 0.012 - 0.12 * (1.71 - z), head.bare(x / BEND, z) + 0.017), z)
    cheek = degrees([(47.0, 1.728)]) + curve(degrees([(49.0, 1.67), (57.0, 1.62), (70.0, 1.594), (84.0, 1.603), (97.0, 1.64), (104.0, 1.68)]), 4) + degrees([(106.0, 1.728)])
    nape = degrees([(110.0, 1.728)]) + curve(degrees([(111.0, 1.66), (119.0, 1.607), (150.0, 1.583), (180.0, 1.578), (210.0, 1.583), (241.0, 1.607), (249.0, 1.66)]), 4) + degrees([(250.0, 1.728)])
    for outline, many in ((cheek, 190), (mirrored(cheek), 190), (nape, 300)):
        made, (border,) = cut("flap", place, outline, step=0.007)
        W.outward(made, Vector((0.0, head.y, 1.66)))
        C.mark_from(made, border)
        G._thicken(made, 0.0045)
        d.add(made, "Head", flap, light=many)
        # The lining's fur shows all round their edges.
        rows_, middle = [], sum(border, Vector()) / len(border)
        for a, b in zip(border, border[1:]):
            if min(a.z, b.z) < 1.71:
                normal = Vector((a.x, a.y - head.y, 0.0)).normalized()
                way = (b - a).cross(normal).normalized()
                rows_.append((a, way if way.dot(a - middle) > 0.0 else -way, normal))
        d.fur(F.fringe(rows_, "Fur", (0.02, 0.03), (0.02, 0.028), (0.0, 0.009), 0.012, seed=len(border)), "Head")
    for side in (1, -1):
        tip = place(side * math.radians(74.0) * BEND, 1.6)
        d.add(W.tube("tie", W.spline([tip, tip + Vector((side * 0.002, -0.006, -0.025)), tip + Vector((-side * 0.004, -0.01, -0.05)), tip + Vector((side * 0.001, -0.012, -0.078))], 3), 0.0028, 5), "Head", flap)
        d.add(W.turned("bead", [(-0.008, 0.003), (-0.003, 0.0065), (0.003, 0.0065), (0.008, 0.003)], 8, tip + Vector((side * 0.001, -0.012, -0.08))), "Head", flap)
    # The roll of fur, tilted down a little behind.
    rows = []
    for up, thick in ((-0.017, 0.002), (-0.013, 0.0115), (0.0, 0.0155), (0.013, 0.0115), (0.018, 0.002)):
        rows.append([head.at(math.tau * j / 48, out[j * 2] + thick, low + 0.013 + up - 0.01 * (0.5 - 0.5 * math.cos(math.tau * j / 48))) for j in range(48)])
    roll = W.outward(W.grid("roll", rows, closed=True), Vector((0.0, head.y, low + 0.01)))

    def flow(p, normal):
        aside = Vector((-(p.y - head.y), p.x, 0.0)).normalized()
        return aside * (1.0 if noise.noise(p * 14.0) > -0.35 else -0.6) + Vector((0.0, 0.0, -0.55 + 1.1 * noise.noise(p * 31.0 + Vector((5.0, 0.0, 0.0)))))
    d.fur(F.coat(roll, "Fur", flow, 170, (0.032, 0.046), (0.024, 0.034), (0.006, 0.0145), steps=2, seed=4), "Head")
    d.fur(F.under(roll, "Fur"), "Head")
    return d


def warhat_piece(f, name="Warhat"):
    """A war hat over the coif: a round bowl ridged over the middle and a broad brim sloping down all
    round it, strapped under the chin."""
    d = C.Piece(name, f.rig, 1024)
    steel, band = C.plate("warhat", (0.13, 0.133, 0.14), bright=0.85, rust=0.35, rough=0.38), C.plate("warhat_band", (0.062, 0.06, 0.06), bright=0.85, rust=0.5)
    bright, strap = C.plate("warhat_edge", (0.21, 0.205, 0.195), bright=0.9, rust=0.2), C.saddle("warhat_strap", (0.045, 0.025, 0.015), sewn=0.0035)
    head, count, low = skull(f), 72, 1.738
    seat = even([head.hooded(math.tau * j / count, low) + 0.0065 for j in range(count)], 4)
    rows = [[head.at(math.tau * j / count, seat[j], z) for j in range(count)] for z in (low - 0.004, low + 0.014)]
    rows += dome(head, rows[-1], head.top + 0.026, 14, 1.9, 0.55)
    keel(rows, head, 0.0075, 0.0075, 1.745, 1.78)
    bowl = W.outward(W._tidy(W.grid("bowl", rows, closed=True)), Vector((0.0, head.y, 1.74)))
    d.add(bowl, "Head", steel, light=620, round=1)
    rows = []
    for s in (0.0, 0.05, 0.2, 0.4, 0.6, 0.8, 1.0):
        row = []
        for j in range(count):
            a = math.tau * j / count
            wide = 0.072 + 0.012 * math.cos(a) ** 2
            row.append(head.at(a, seat[j] + 0.0025 + wide * s, low + 0.004 - (0.047 + 0.006 * math.cos(a) ** 2) * (0.42 * s + 0.58 * s * s)))
        rows.append(row)
    brim = W.outward(W.grid("brim", rows, closed=True), Vector((0.0, head.y, 1.5)))
    G._thicken(brim, 0.0026)
    d.add(brim, "Head", steel, light=760, round=1)
    d.add(W.tube("brim_edge", rows[-1], 0.0042, 6, closed=True), "Head", bright, light=560)
    tree = C.tree_of(bowl)
    points = C.around_body(tree, low + 0.0125, count, center=Vector((0.0, head.y)))
    made, path = C.ribbon("band", tree, points, 0.024, 0.0036, 0.0006, across=4, closed=True, rounds=3, sharp=10.0)
    d.add(made, "Head", band, light=420)
    for k in range(3, count, 6):
        d.add(W.stud(path[k][0] + path[k][1] * 0.004, path[k][1], 0.0062), "Head", bright)
    # The chin strap, over the coif.
    points = []
    for k in range(33):
        b = -78.0 + 156.0 * k / 32
        z = table(abs(b), [(0.0, 1.567), (22.0, 1.574), (45.0, 1.608), (64.0, 1.66), (78.0, 1.722)])
        a = math.radians(b)
        points.append(head.at(a, head.hooded(a, z), z))
    made, path = C.ribbon("chin_strap", head.hood, points, 0.017, 0.0034, 0.0016, across=4, rounds=5)
    d.add(made, lambda p: {"Head": smooth(1.55, 1.6, p.z), "neck_01": 1.0 - smooth(1.55, 1.6, p.z)}, strap, light=240)
    at, normal = path[24]
    ahead = (path[25][0] - path[23][0]).normalized()
    d.add(C.placed(W.buckle((0.0, 0.0, 0.0), 0.023, 0.024), at + normal * 0.0045, normal, ahead.cross(normal)), "Head", bright, light=110)
    return d


def hornhelm_piece(f, name="Hornhelm"):
    """A horned helm: a dark iron dome bound in bronze, a bull's horns, plates over the cheeks and a mail
    curtain at the nape."""
    d = C.Piece(name, f.rig, 1024)
    iron, bronze = C.plate("hornhelm", (0.05, 0.05, 0.054), bright=0.75, rust=0.35, rough=0.4), C.plate("hornhelm_bronze", (0.135, 0.076, 0.028), bright=0.9, rust=0.08, rough=0.36)
    mail, ivory = W.mail("hornhelm_mail", 0.3), horn("hornhelm_horn")
    head, count, low = skull(f), 72, 1.732
    seat = even([head.bare(math.tau * j / count, low) + 0.0145 for j in range(count)], 4)
    rows = [[head.at(math.tau * j / count, seat[j], z) for j in range(count)] for z in (low - 0.006, low + 0.012)]
    top = 1.846
    rows += dome(head, rows[-1], top, 14, 1.55, 0.6)
    shell = W.outward(W._tidy(W.grid("dome", rows, closed=True)), Vector((0.0, head.y, 1.74)))
    d.add(shell, "Head", iron, light=560, round=1)
    tree = C.tree_of(shell)
    heart = Vector((0.0, head.y, 1.735))
    points = []
    for k in range(27):
        b = math.radians(-86.0 + 172.0 * k / 26)
        way = Vector((0.0, math.sin(b), math.cos(b)))
        points.append(tree.ray_cast(heart + way * 0.4, -way, 0.4)[0])
    made, path = C.ribbon("crest", tree, points, 0.03, 0.0042, 0.0006, across=4, rounds=2, sharp=8.0)
    d.add(made, "Head", bronze, light=230)
    for k in range(3, len(path) - 2, 4):
        d.add(W.stud(path[k][0] + path[k][1] * 0.0045, path[k][1], 0.006), "Head", iron)
    points = C.around_body(tree, low + 0.008, count, center=Vector((0.0, head.y)))
    # It dips to a point between the brows.
    for j, p in enumerate(points):
        p.z -= 0.012 * math.exp(-(min(j, count - j) / count * math.tau / 0.2) ** 2)
    made, path = C.ribbon("brow", tree, points, 0.036, 0.0046, 0.0008, across=4, closed=True, rounds=2, sharp=9.0)
    d.add(made, "Head", bronze, light=420)
    for k in range(4, count, 8):
        d.add(W.stud(path[k][0] + path[k][1] * 0.0052, path[k][1], 0.0072), "Head", iron)
    # The horns, each in a bronze cup.
    for side in (1, -1):
        way = Vector((side, 0.0, 0.32)).normalized()
        start = tree.ray_cast(Vector((0.0, head.y + 0.004, 1.762)) + way * 0.3, -way, 0.3)[0]
        path = W.spline([start - way * 0.012, start + way * 0.03, start + Vector((side * 0.075, -0.006, 0.043)), start + Vector((side * 0.104, -0.022, 0.095)), start + Vector((side * 0.1, -0.044, 0.15)), start + Vector((side * 0.078, -0.062, 0.192))], 7)
        last, radii = len(path) - 1, []
        for k in range(last + 1):
            t = k / last
            rings = 0.045 * (1.0 - ((t * 15.0) % 1.0)) * smooth(0.85, 0.5, t)
            radii.append(0.0262 * (1.0 - t ** 1.7) ** 0.75 * (1.0 + rings) + 0.0012)
        made = W.tube("horn", path, radii, 14)
        C.mark(made, [0.0] * len(made.data.vertices), [min(range(last + 1), key=lambda k: (path[k] - v.co).length) / last for v in made.data.vertices])
        d.add(made, "Head", ivory, light=420)
        turn = way.to_track_quat('Z', 'Y').to_matrix().to_4x4()
        d.add(W.turned("cup", [(-0.014, 0.036), (0.0, 0.0365), (0.004, 0.0345), (0.014, 0.0315), (0.019, 0.0325), (0.022, 0.0315), (0.023, 0.027)], 16, start - way * 0.002, turn), "Head", bronze)
        # The cheek plates.
        wall = head.girth((1.62, 1.64, 1.66, 1.68, 1.7), rounds=3)
        place = lambda x, z: head.at(x / BEND, wall(x / BEND) + 0.0165 + 0.004 * smooth(1.66, 1.61, z), z)
        outline = degrees([(82.0, 1.732), (42.0, 1.732)]) + curve(degrees([(40.0, 1.71), (35.0, 1.675), (33.0, 1.645), (40.0, 1.607), (55.0, 1.618), (70.0, 1.645), (80.0, 1.69)]), 4)
        made, (border,) = cut("cheek", place, outline if side > 0 else [(-x, z) for x, z in reversed(outline)], step=0.006)
        W.outward(made, Vector((0.0, head.y, 1.67)))
        G._thicken(made, 0.003)
        d.add(made, "Head", iron, light=230)
        d.add(W.tube("cheek_rim", border[::2], 0.0032, 5, closed=True), "Head", bronze, light=260)
        studs(d, C.tree_of(made), [place(side * math.radians(a) * BEND, 1.7) for a in (50.0, 73.0)], bronze, radius=0.0062)
    # The curtain, its corners rounded, longest behind.
    rows, spots, pitch = [], [], 0.0105
    for i in range(17):
        row = []
        for j in range(53):
            # It ends where it meets the shoulders.
            hem = table(abs(j / 26.0 - 1.0), [(0.0, 1.505), (0.3, 1.527), (0.55, 1.532), (0.82, 1.512), (1.0, 1.53)])
            z = 1.735 - (1.735 - hem) * i / 16
            first = math.radians(table(z, [(1.5, 58.0), (1.58, 67.0), (1.64, 78.0), (1.735, 80.0)]))
            a = first + (math.tau - 2.0 * first) * j / 52
            wave = 0.004 * math.sin(a * 11.0) * smooth(1.68, 1.55, z)
            row.append(head.at(a, min(max(head.hooded(a, z), wall(a) + 0.011) + 0.003, 0.161 - 0.02 * abs(math.sin(a))) + wave, z))
            spots.append((a / math.tau * math.tau * 0.12 / pitch, z / pitch))
        rows.append(row)
    curtain = W.outward(W.grid("curtain", rows), Vector((0.0, head.y, 1.62)), axis=True)
    where = {tuple(round(c, 6) for c in p): spot for p, spot in zip([p for row in rows for p in row], spots)}
    W.chart(curtain, lambda p, _face: where.get(tuple(round(c, 6) for c in p), (0.0, 0.0)))
    turning = W.on_neck(1.53, 1.63)
    d.add(curtain, turning, mail, light=560, round=1)
    d.add(W.tube("curtain_hem", [row[0] for row in rows[::2]] + rows[-1][1:-1:2] + [row[-1] for row in rows[::-2]], 0.0042, 5), turning, bronze, light=330)
    return d


def horn(name, pale=(0.17, 0.132, 0.085), dark=(0.016, 0.0125, 0.0095)):
    """Horn and teeth: pale and streaked at the root, dark toward the tip (its marks' "along", 0 to 1)."""
    s = G.Gear(name)
    along = W._given(s, "along")
    grain = s.noise(34.0, 6.0, 0.65)
    color = s.mix('MIX', s.map_range(s.math('ADD', along, s.math('MULTIPLY', grain, 0.3)), 0.5, 1.02), s.rgb(pale), s.rgb(dark))
    color = s.mix('MULTIPLY', 1.0, color, s.ramp(grain, [(0.34, (0.55, 0.5, 0.45)), (0.64, (1.15, 1.12, 1.1))]))
    color = s.mix('MULTIPLY', 1.0, color, s.ramp(s.noise(150.0, 4.0, 0.6), [(0.36, (0.72, 0.7, 0.68)), (0.62, (1.08, 1.08, 1.08))]))
    return s.done(color, 0.42, 0.0, s.math('ADD', s.math('MULTIPLY', grain, 0.6), s.math('MULTIPLY', s.noise(110.0, 3.0), 0.3)), 0.002, grime=(0.03, 0.02, 0.013), ash=0.02)


# --- Closed ones --------------------------------------------------------------------------------------------------

def barbute_piece(f, name="Barbute"):
    """A barbute: one keeled shell of blued steel down to the collar, brass round its T of an opening."""
    d = C.Piece(name, f.rig, 1024)
    steel, brass = C.plate("barbute", (0.062, 0.075, 0.105), bright=0.85, rust=0.12, rough=0.32), C.plate("barbute_rim", BRASS, bright=0.85, rust=0.06, rough=0.33)
    dark, mail = C.lining_cloth("barbute_dark", (0.008, 0.006, 0.005)), W.mail("barbute_mail", 0.2)
    head = skull(f)
    wall = head.girth([1.6 + 0.0135 * k for k in range(11)], rounds=5)
    top, count = 1.737, 112

    def out(a, z):
        b = abs((a + math.pi) % math.tau - math.pi)
        behind = smooth(1.5, 2.5, b)
        r = wall(a) + 0.0175 - 0.02 * behind * smooth(1.715, 1.645, z)
        r += (0.006 + 0.026 * behind) * smooth(1.635, 1.59, z)
        # Drawn forward to the opening, a crease down its middle.
        return r + 0.009 * math.exp(-(b / 0.42) ** 2) + 0.005 * math.exp(-(b / 0.09) ** 2)
    place = lambda x, z, less=0.0: head.at(x / BEND, out(x / BEND, z) - less, z)
    foot = lambda a: table(a, [(0.0, 1.546), (40.0, 1.553), (90.0, 1.572), (130.0, 1.601), (180.0, 1.604)])
    bend = [(0.0195 + 0.008 * math.cos(math.radians(t)), 1.6755 + 0.008 * math.sin(math.radians(t))) for t in (180.0, 157.0, 135.0, 112.0, 90.0)]
    end = [(0.07 + 0.0155 * math.sin(math.radians(t)), 1.698 - 0.0155 * math.cos(math.radians(t))) for t in range(0, 181, 18)]
    half = [(0.0195, foot(11.0)), (0.0135, 1.61), (0.0115, 1.655)] + bend + [(0.045, 1.683)] + end + [(0.035, 1.716)]
    opening = half + [(0.0, 1.7175)] + [(-x, z) for x, z in reversed(half)]
    right = [(math.radians(a) * BEND, foot(a)) for a in range(180, 11, -6)]
    crown = [(math.pi * BEND * (-1.0 + 2.0 * k / count), top) for k in range(count + 1)]
    outline = crown + right + opening + [(-x, z) for x, z in reversed(right)]
    made, _borders = cut("shell", place, outline, step=0.0062)
    base = [head.at(math.pi * (-1.0 + 2.0 * k / count), out(math.pi * (-1.0 + 2.0 * k / count), top), top) for k in range(count)]
    rows = [base] + dome(head, base, 1.8475, 15, 1.7, 0.56)
    keel(rows, head, 0.0095, 0.0095, top + 0.002, 1.775)
    shell = P.join([made, W.grid("crown", rows, closed=True)], "shell")
    bm = bmesh.new()
    bm.from_mesh(shell.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0006)
    bmesh.ops.dissolve_degenerate(bm, dist=1e-4, edges=bm.edges)
    bm.to_mesh(shell.data)
    bm.free()
    W.outward(shell, Vector((0.0, head.y, 1.7)))
    chin = lambda p: {"neck_01": 0.5 * smooth(1.6, 1.55, p.z), "Head": 1.0 - 0.5 * smooth(1.6, 1.55, p.z)}
    d.add(shell, chin, steel, light=1150, round=1)
    # All its lower edge is one: round the neck, up the slit, about the eyes and down again.
    edge = [place(x, z) for x, z in right + opening + [(-x, z) for x, z in reversed(right)][:-1]]
    d.add(W.tube("rim", edge, 0.0042, 6, closed=True), chin, brass, light=620)
    # Dark inside.
    near = [p for p in right if p[0] < 0.17]
    inside = crown[count // 2 - 30:count // 2 + 31]
    made, _borders = cut("inside", lambda x, z: place(x, z, 0.0045), [(x, top - 0.004) for x, _z in inside] + near + opening + [(-x, z) for x, z in reversed(near)], step=0.012)
    made = W.outward(made, Vector((0.0, head.y, 1.66)))
    made.data.flip_normals()
    d.add(made, chin, dark, light=300)
    # A row of brass rivets over the brow, all the way round.
    tree = C.tree_of(shell)
    studs(d, tree, [place(math.radians(a) * BEND, 1.733) for a in range(18, 360, 18)], brass, radius=0.0058)
    collar(d, f, mail, brass)
    return d


def greathelm_piece(f, name="Greathelm"):
    """A great helm: a flat-topped bucket of steel plates, slits for the eyes in iron rims, a brass brow over them
    that sweeps up at the temples like a hawk's wings, its beak for a nose guard, and holes to breathe through."""
    d = C.Piece(name, f.rig, 1024)
    steel, edge_ = C.plate("greathelm", (0.115, 0.115, 0.12), bright=0.85, rust=0.35, rough=0.4), C.plate("greathelm_edge", (0.085, 0.084, 0.086), bright=0.9, rust=0.35)
    # Its flat top faces the moon and the player: dull, or it's a white disc in the game.
    dull = C.plate("greathelm_lid", (0.05, 0.05, 0.053), bright=0.35, rust=0.6, rough=0.62)
    brass, dark, mail = C.plate("greathelm_brow", BRASS, bright=0.85, rust=0.05, rough=0.32), C.lining_cloth("greathelm_dark", (0.004, 0.0035, 0.003)), W.mail("greathelm_mail", 0.2)
    head = skull(f)
    wall = head.girth([1.58 + 0.014 * k for k in range(12)], rounds=9)
    top, count = 1.829, 112

    def out(a, z):
        b = abs((a + math.pi) % math.tau - math.pi)
        r = wall(a) + 0.0185 + 0.007 * math.exp(-(b / 0.12) ** 2)
        r *= 1.0 - 0.1 * smooth(1.7, top, z) + 0.03 * smooth(1.66, 1.55, z)
        # The face's plate lies over the one behind.
        return r + 0.0026 * smooth(1.62, 1.58, b)
    place = lambda x, z, more=0.0: head.at(x / BEND, out(x / BEND, z) + more, z)
    foot = lambda a: table(abs(a), [(0.0, 1.527), (50.0, 1.548), (90.0, 1.566), (130.0, 1.595), (180.0, 1.598)])
    crown = [(math.pi * BEND * (-1.0 + 2.0 * k / count), top) for k in range(count + 1)]
    lower = [(math.radians(a) * BEND, foot(a)) for a in range(180, -181, -6)]

    def slit(side, half=0.031, high=0.0052, middle=0.0445):
        row = [(middle + half * x, 1.699 + high * y) for x, y in ((-1.0, -0.6), (-0.9, -1.0), (0.9, -1.0), (1.0, -0.6), (1.0, 0.6), (0.9, 1.0), (-0.9, 1.0), (-1.0, 0.6))]
        return row if side > 0 else [(-x, z) for x, z in reversed(row)]
    made, borders = cut("bucket", place, crown + lower, [slit(1), slit(-1)], step=0.0064)
    W._tidy(made)
    W.outward(made, Vector((0.0, head.y, 1.7)))
    lower_part = lambda p: {"neck_01": 0.4 * smooth(1.6, 1.54, p.z), "Head": 1.0 - 0.4 * smooth(1.6, 1.54, p.z)}
    d.add(made, lower_part, steel, light=900, round=0)
    tree = C.tree_of(made)
    # The flat top, its edge turned down over the sides.
    ring = lambda less, z: [head.at(math.tau * j / 56, out(math.tau * j / 56, min(z, top)) - less, z) for j in range(56)]
    lid = W.outward(W._tidy(W.grid("lid", [ring(-0.0035, top - 0.014), ring(-0.0035, top - 0.002), ring(-0.001, top + 0.002), ring(0.004, top + 0.0045), ring(0.03, top + 0.0075), ring(0.06, top + 0.0095), [Vector((0.0, head.y, top + 0.0105))] * 56], closed=True)), Vector((0.0, head.y, 1.78)))
    d.add(lid, "Head", dull, light=420, round=1)
    studs(d, C.tree_of(lid), [head.at(math.radians(a), out(math.radians(a), top) + 0.004, top - 0.007) for a in range(12, 372, 24)], edge_, radius=0.005)
    # The seam at each side, and the rolled edge below.
    for side in (1, -1):
        line = [place(side * math.radians(91.0) * BEND, z, 0.001) for z in [1.572 + 0.0166 * k for k in range(17)]]
        made, path = C.ribbon("seam", tree, line, 0.019, 0.003, 0.0005, across=4, rounds=2, sharp=9.0)
        d.add(made, lower_part, edge_, light=90)
        for k in range(1, len(path), 3):
            d.add(W.stud(path[k][0] + path[k][1] * 0.0034, path[k][1], 0.0056), "Head", steel)
    d.add(W.tube("foot", [place(x, z) for x, z in lower[:-1]], 0.0046, 6, closed=True), lower_part, edge_, light=420)
    # Iron rims round the slits.
    for side in (1, -1):
        rim, _borders = cut("rim", lambda x, z: place(x, z, 0.0006), slit(side, 0.0375, 0.0112), [slit(side)], step=0.004)
        W.outward(rim, Vector((0.0, head.y, 1.7)))
        G._thicken(rim, 0.0026)
        d.add(rim, "Head", edge_, light=150)
    # The brow, each half drawn from the bridge of the nose out to the tip of its wing and back under it.
    over = curve([(0.0, 1.7325), (0.018, 1.7385), (0.042, 1.7395), (0.068, 1.746), (0.092, 1.7615), (0.1125, 1.788)])
    under = curve([(0.1125, 1.788), (0.1045, 1.758), (0.089, 1.7335), (0.064, 1.7185), (0.036, 1.7135), (0.0125, 1.7095)])
    beak = curve([(0.0125, 1.7095), (0.0095, 1.695), (0.0085, 1.678), (0.0, 1.6545)], 4)
    half = over[1:] + under[1:] + beak[1:-1]
    made, borders = cut("brow", lambda x, z: place(x, z, 0.0012), [over[0]] + half + [beak[-1]] + mirrored(half), step=0.005)
    W.outward(made, Vector((0.0, head.y, 1.7)))
    G._thicken(made, 0.0038)
    d.add(made, "Head", brass, light=520)
    face = C.tree_of(made)
    studs(d, face, [place(x, z, 0.005) for x, z in ((0.0, 1.722), (0.034, 1.7265), (-0.034, 1.7265), (0.074, 1.738), (-0.074, 1.738))], edge_, radius=0.0046)
    # Behind the slits, and the holes to breathe through: painted black, too small to cut.
    shade = [[place(x, z, -0.007) for x in [-0.095 + 0.19 * k / 24 for k in range(25)]] for z in (1.682, 1.699, 1.716)]
    d.add(W.outward(W.grid("shade", shade), Vector((0.0, head.y, 1.7))), "Head", dark)
    holes = []
    for side in (1, -1):
        for i in range(4):
            for j in range(4 - i % 2):
                x, z = side * (0.029 + 0.0135 * j + 0.00675 * (i % 2)), 1.655 - 0.0145 * i
                hit, normal, _index, _distance = tree.find_nearest(place(x, z))
                normal = normal if normal.y < 0.0 else -normal
                holes.append(W.turned("hole", [(-0.0002, 0.0036), (0.0006, 0.0034)], 10, hit, normal.to_track_quat('Z', 'Y').to_matrix().to_4x4()))
    d.detail(P.join(holes, "holes"), dark)
    collar(d, f, mail, brass)
    return d


# --- The wolf ------------------------------------------------------------------------------------------------------

def egg(at, size, turn=(0.0, 0.0, 0.0)):
    """A rounded lump."""
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=4, radius=1.0)
    made = P.mesh_object("egg", bm)
    made.data.transform(Matrix.Translation(at) @ Euler(turn).to_matrix().to_4x4() @ Matrix.Diagonal((*size, 1.0)))
    return made


def wolfhead_piece(f, name="Wolfhead"):
    """A wolf's head and pelt worn as a hood: its upper jaw juts out over his brow, teeth and all, and its fur
    runs back over his head and down on his shoulders."""
    d = F.Furred(name, f.rig, 1024)
    hide, black = C.saddle("wolf_hide", (0.03, 0.0235, 0.0185), sewn=0, rough=0.7), C.saddle("wolf_nose", (0.011, 0.0095, 0.009), sewn=0, rough=0.38, worn=0.2)
    tooth, amber = horn("wolf_tooth", (0.24, 0.2, 0.135), (0.12, 0.09, 0.055)), C.enamel("wolf_eye", (0.2, 0.085, 0.012))
    head = skull(f)
    middle = Vector((0.0, head.y, 1.735))
    # The head's shape: the skull over his, the muzzle, the brows and the cheeks melted into one.
    muzzle = []
    for y, z, wide, tall in ((-0.06, 1.79, 0.05, 0.04), (-0.105, 1.7885, 0.04, 0.034), (-0.14, 1.782, 0.0325, 0.0285), (-0.172, 1.7765, 0.0285, 0.0245), (-0.2, 1.774, 0.0245, 0.0215), (-0.212, 1.774, 0.017, 0.016)):
        muzzle.append([Vector((math.cos(t) * wide, y, z + math.sin(t) * tall * (1.0 if math.sin(t) > 0.0 else 0.72))) for t in [math.tau * k / 24 for k in range(24)]])
    parts = [egg((0.0, 0.01, 1.736), (0.092, 0.124, 0.101)), W.loft("muzzle", muzzle, True, 60.0)]
    for side in (1, -1):
        parts += [egg((side * 0.033, -0.09, 1.815), (0.021, 0.03, 0.0165), (0.0, 0.0, side * 0.35)), egg((side * 0.063, -0.045, 1.772), (0.036, 0.06, 0.042))]
    shape = C.solid_of(parts, 0.0045)

    def soften(bm, world, inverse):
        for _round in range(5):
            bmesh.ops.smooth_vert(bm, verts=bm.verts, factor=0.5, use_axis_x=True, use_axis_y=True, use_axis_z=True)
    G._edit(shape, soften)
    # Open below: from over his brow down past the ears.
    angle = lambda p: abs(math.degrees(math.atan2(p.x, -(p.y - head.y))))
    mouth = lambda p: table(angle(p), [(0.0, 1.742), (48.0, 1.738), (72.0, 1.705), (180.0, 1.7)])
    G._delete_faces(shape, lambda at, normal, face: at.z < mouth(at) and at.y > -0.125)
    for polygon in shape.data.polygons:
        polygon.use_smooth = True
    whole = C.tree_of(shape)
    # The hood below it, over his ears and the nape down to the shoulders.
    rows = []
    for i in range(14):
        z = 1.765 - 0.245 * i / 13
        first = math.radians(table(z, [(1.52, 46.0), (1.57, 58.0), (1.64, 70.0), (1.72, 66.0), (1.765, 60.0)]))
        row = []
        for j in range(45):
            a = first + (math.tau - 2.0 * first) * j / 44
            tucked = head.bare(a, z) + 0.02 if z > 1.66 else 0.0
            row.append(head.at(a, min(max(head.hooded(a, z) + 0.006, tucked), 0.166) - 0.012 * smooth(1.72, 1.765, z), z))
        rows.append(row)
    hood = W.outward(W.grid("hood", rows), Vector((0.0, head.y, 1.62)), axis=True)
    solid = C.shoulders(f.pose, f.bodice, f.body)
    cape, _places, weights = C.mantle("wolf_mantle", f.pose, 0.012, [solid], [f.bodice], lambda a: 0.092 + 0.03 * abs(math.sin(a)) + 0.05 * max(-math.cos(a), 0.0), seed=4.0, columns=60, lengths=10, drop=0.85,
                                      pleats=4.0, depth=0.16, neck=(0.102, 0.098), gap=0.012)
    bpy.data.objects.remove(solid)
    f.pose.undo(cape, weights)
    G._delete_faces(cape, lambda at, normal, face: angle(at) < 26.0)
    on_neck = W.on_neck(1.53, 1.64)
    trunk = Vector((0.0, 0.026, 0.0))

    def back(p, normal):
        """The way the fur grows: up the nose, over the skull and down behind."""
        side = 1.0 if p.x > 0.0 else -1.0
        over, down = smooth(1.8, 1.72, p.z), smooth(0.02, 0.1, p.y)
        return Vector((0.25 * side * over + 0.35 * noise.noise(p * 24.0), 1.0 - 0.75 * max(over, down), 0.3 * (1.0 - max(over, down)) - 1.2 * max(over, down)))

    def outward(p, normal):
        away = Vector((p.x, p.y - trunk.y, 0.0)).normalized()
        return away + Vector((0.4 * noise.noise(p * 17.0), 0.3 * noise.noise(p * 17.0 + trunk), -0.7))
    eye = lambda p, side: (p - Vector((side * 0.0385, -0.107, 1.802))).length
    kept = lambda p, n: p.z > mouth(p) and n.z > -0.45 and p.y > -0.194 and n.dot(p - middle) > 0.0 and min(eye(p, 1), eye(p, -1)) > 0.0125
    muzzle_ = lambda p: p.y < -0.085
    d.fur(F.coat(cape, "Fur", outward, 95, (0.055, 0.08), (0.032, 0.046), (0.005, 0.014), seed=5, steps=2), cape)
    # Its edge, and the two in front, end in fur too.
    for border in C.borders(cape):
        far = lambda p: Vector((p.x, p.y - trunk.y, 0.0)).normalized()
        if sum(math.hypot(p.x, p.y - trunk.y) for p in border) / len(border) > 0.12:
            d.fur(F.fringe([(p, (far(p) + Vector((0.0, 0.0, -0.8))).normalized(), (far(p) * 0.8 + Vector((0.0, 0.0, 1.0))).normalized()) for p in border], "Fur", (0.045, 0.065), (0.034, 0.046), (0.0, 0.008), 0.018, back=0.024, steps=2), cape)
    d.fur(F.under(cape, "Fur", 360), cape)
    d.fur(F.coat(hood, "Fur", back, 165, (0.05, 0.075), (0.03, 0.044), (0.005, 0.016), seed=6, steps=2), on_neck)
    d.fur(F.under(hood, "Fur", 260), on_neck)
    d.fur(F.coat(shape, "Fur", back, 190, (0.034, 0.05), (0.024, 0.034), (0.003, 0.011), keep=lambda p, n: kept(p, n) and not muzzle_(p), size=lambda p: table(p.y, [(-0.085, 0.6), (-0.02, 0.9), (0.05, 1.1)]), seed=7, steps=2), "Head")
    d.fur(F.coat(shape, "Fur", back, 150, (0.017, 0.025), (0.0115, 0.0165), (0.001, 0.0035), keep=lambda p, n: kept(p, n) and muzzle_(p), seed=9, steps=1), "Head")
    # What shows between the hairs, and the jaw.
    light = C._copy(shape, "wolf_skin")
    d.add(light, "Head", hide, light=480)
    d.add(egg((0.0, -0.2075, 1.7845), (0.0165, 0.0115, 0.0125), (0.35, 0.0, 0.0)), "Head", black, light=110)
    dark = C.lining_cloth("wolf_dark", (0.003, 0.0025, 0.002))
    for side in (1, -1):
        d.add(egg((side * 0.0085, -0.2165, 1.7815), (0.0042, 0.004, 0.0032)), "Head", dark, light=30)
        # The lips, and the upper teeth inside them.
        lip = []
        for y in [-0.095 - 0.0117 * k for k in range(11)]:
            hit = whole.ray_cast(Vector((side * 0.2, y, 1.768)), Vector((-side, 0.0, 0.0)), 0.3)[0]
            edge = (hit.x if hit else side * 0.02) * 0.93
            lip.append(Vector((edge, y, 1.7605 + 0.004 * math.sin((y + 0.095) * 40.0))))
        lip.append(Vector((0.0, -0.2125, 1.7655)))
        d.add(W.tube("lip", lip, [0.0052] * 10 + [0.0046, 0.004], 6), "Head", black, light=150)
        for k, long, thick in ((9, 0.0235, 0.0046), (10, 0.011, 0.0032), (7, 0.0095, 0.0036), (6, 0.0105, 0.004), (5, 0.012, 0.0046), (3, 0.0135, 0.0054), (2, 0.0115, 0.005)):
            root = lip[k] + Vector((-side * 0.0035, 0.0, -0.0015))
            fang = W.spike(root, Vector((side * 0.08, -0.05, -1.0)), long, thick, (0.0, 0.004 if k == 9 else 0.0, 0.0))
            C.mark(fang, [0.0] * len(fang.data.vertices), [min(max((root.z - v.co.z) / long, 0.0), 1.0) for v in fang.data.vertices])
            d.add(fang, "Head", tooth, light=24 if k == 9 else 15)
        # Amber glass for eyes, in black lids.
        hit, normal, _index, _distance = whole.find_nearest(Vector((side * 0.0385, -0.107, 1.802)))
        turn = normal.to_track_quat('Z', 'Y').to_matrix().to_4x4()
        for obj, surface, many in ((W.turned("eye", [(-0.002, 0.0072), (0.0012, 0.0066), (0.0032, 0.0038), (0.0038, 0.0008)], 12, hit, turn), amber, 40), (W.turned("pupil", [(0.003, 0.0024), (0.0043, 0.0021), (0.0045, 0.0006)], 8, hit, turn), black, 12),
                                   (W.ring("lids", (0.0, 0.0, 0.0), 0.0078, 0.0021, 14, 5, Matrix.Translation(hit + normal * 0.0008) @ turn, 0.78), black, 70)):
            d.add(obj, "Head", surface, light=many)
        # The ears.
        root, up, wide = Vector((side * 0.057, 0.026, 1.822)), Vector((side * 0.3, 0.14, 1.0)).normalized(), 0.031
        across = Vector((1.0, -0.35 * side, 0.0)).normalized()
        ahead = across.cross(up).normalized()
        ahead = ahead if ahead.y < 0.0 else -ahead
        rows = []
        for i in range(8):
            t = i / 7
            w = wide * (1.0 - t) ** 0.72 * (1.0 + 0.35 * math.sin(math.pi * min(t * 1.3, 1.0)))
            rows.append([root + up * (0.082 * t - 0.012) + across * w * math.sin(b) - ahead * (w * 0.8 * math.cos(b) + 0.012 * t * t) for b in [math.radians(-98.0 + 196.0 * j / 10) for j in range(11)]])
        ear = W._tidy(W.grid("ear", rows))
        made = W.outward(ear, root + up * 0.03 + ahead * 0.05)
        fluff = F.coat(made, "Fur", lambda p, normal: up + across * 0.25 * noise.noise(p * 40.0), 26, (0.024, 0.036), (0.018, 0.026), (0.001, 0.005), seed=8 + side, steps=2, free=0.004)
        d.fur(fluff, "Head")
        G._thicken(made, 0.0035)
        d.add(made, "Head", hide, light=110)
    return d


PIECES = {"Cap": cap_piece, "Warhat": warhat_piece, "Barbute": barbute_piece, "Greathelm": greathelm_piece, "Hornhelm": hornhelm_piece, "Wolfhead": wolfhead_piece}
