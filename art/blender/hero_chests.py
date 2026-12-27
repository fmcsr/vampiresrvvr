"""More armor for the hero's chest: a quilted gambeson, a northerner's furs, bronze scales, black lamellar,
a polished cuirass and full plate (the robe, the brigandine and the mail are in hero_armor.py).

All but the furs go over the navy tunic and under the red sash. What hangs below the sash lies on the
tunic's own panels and hangs on their chains, so it swings with them. What stands off his shoulders is a
part of its own ("Shoulders") that a cloak with a pelt hides, and what is thick at the small of his back
another ("Back") that every cloak does.
"""
import math
import random

import bmesh
import bpy
from mathutils import Matrix, Vector, kdtree, noise

import boss_gear as W
import hero_armor as A
import hero_coat as C
import hero_fur as F
import hero_gear as G
import painted as P

smooth, table = W.smooth, W.table

# The line up the middle of his trunk, and the one along his arms as he stands at rest.
MIDDLE, ARM = Vector((0.0, 0.028, 0.0)), Vector((0.0, 0.0695, 1.4545))
SIDES = ((1, "l"), (-1, "r"))
BINDING = (0.045, 0.0055, 0.0065)


# --- Shapes -------------------------------------------------------------------------------------------------

def around(a, lean=0.0):
    """The way out at an angle from the front (his left positive), leaning up."""
    return Vector((math.sin(a) * math.cos(lean), -math.cos(a) * math.cos(lean), math.sin(lean)))


def on_neck(at, wide=0.1):
    return at.z > 1.42 and math.hypot(at.x, at.y - 0.026) < wide


def room(f, p, more=0.0055):
    """How much further out a point must be to clear the brooch that shuts the tunic's neck."""
    if not hasattr(f, "brooch"):
        f.brooch = C.tree_of(f.bodice).ray_cast(Vector((0.0, -0.5, C.round_neck(f)[0].z - 0.0435)), Vector((0.0, 1.0, 0.0)))[0]
    return more * math.exp(-((p - f.brooch).length / 0.028) ** 2)


def over(f, name, keep, need, rounds=12, after=3):
    """The tunic's upper part again where keep(position) is true, in something stiffer: its folds evened out
    and need(position) metres outside it, close to it under the sash, with its weights."""
    tree, made = C.tree_of(f.bodice), C._copy(f.bodice, name)

    def stiffen(bm, world, inverse):
        for times in (rounds, after):
            for _round in range(times):
                bmesh.ops.smooth_vert(bm, verts=bm.verts, factor=0.5, use_axis_x=True, use_axis_y=True, use_axis_z=True)
            bm.normal_update()
            for vertex in bm.verts:
                hit, normal, _index, _distance = tree.find_nearest(vertex.co)
                out, least = (vertex.co - hit).dot(normal), need(vertex.co) + room(f, vertex.co)
                most = least + 0.001 + 0.05 * smooth(1.135, 1.2, vertex.co.z)
                vertex.co += normal * (min(max(out, least), most) - out)
    G._edit(made, stiffen)
    G._delete_faces(made, lambda at, normal, face: not keep(at))
    G._weights_from(made, f.bodice)
    return made


class Trunk:
    """How far out his trunk is in the tunic, its folds evened out, for plates beaten to fit it."""
    HEIGHTS, TURNS = [0.98 + 0.02 * i for i in range(28)], 72

    def __init__(self, f):
        cloth, skin = C.tree_of(f.bodice), C.tree_of(f.body)
        raw = []
        for z in self.HEIGHTS:
            # The arms aren't part of it.
            most = table(z, [(1.25, 0.21), (1.36, 0.2), (1.44, 0.188), (1.5, 0.16)])
            at = Vector((0.0, MIDDLE.y, z))
            raw.append([min(max(G._outer_radius(cloth, at, around(math.tau * k / self.TURNS), 0.6) or 0.0,
                                (G._outer_radius(skin, at, around(math.tau * k / self.TURNS), 0.6) or 0.0) + 0.009), most) for k in range(self.TURNS)])
        even, last = raw, len(raw) - 1
        for _round in range(7):
            even = [[(even[max(i - 1, 0)][k] + even[min(i + 1, last)][k] + even[i][k - 1] + even[i][(k + 1) % self.TURNS] + even[i][k] * 2.0) / 6.0 for k in range(self.TURNS)] for i in range(last + 1)]
            even = [[max(a, b - 0.003) for a, b in zip(row, bare)] for row, bare in zip(even, raw)]
        self.radii = even

    def r(self, a, z):
        x = a / math.tau % 1.0 * self.TURNS
        y = min(max((z - self.HEIGHTS[0]) / 0.02, 0.0), len(self.HEIGHTS) - 1.001)
        k, i = int(x) % self.TURNS, int(y)
        low, high = ((row[k] + (row[(k + 1) % self.TURNS] - row[k]) * (x - int(x))) for row in self.radii[i:i + 2])
        return low + (high - low) * (y - i)

    def at(self, a, out, z):
        return Vector((math.sin(a) * out, MIDDLE.y - math.cos(a) * out, z))


def trunk(f):
    if not hasattr(f, "trunk"):
        f.trunk = Trunk(f)
    return f.trunk


def beaten(body, lows, highs, arc, out, rows=22, columns=40, turn=0.0):
    """Rows of points of a plate round his trunk, from the bottom up: from lows(s) to highs(s), s (-1 to 1)
    across it; arc(t) degrees to each side of turn, t (0 to 1) up it; out(s, t, z) off the tunic."""
    laid = []
    for i in range(rows + 1):
        t, row = i / rows, []
        for j in range(columns + 1):
            s = -1.0 + 2.0 * j / columns
            z, a = lows(s) + (highs(s) - lows(s)) * t, math.radians(turn + s * arc(t))
            row.append(body.at(a, body.r(a, z) + out(s, t, z), z))
        laid.append(row)
    return laid


def skirted(f, deep, off, more=0.006, dag=0.0, teeth=4.0):
    """What's worn over the tunic below the sash: its panels again, deep of their rows long, off metres
    outside them and more by the thighs, but close to them under the belt; the hem runs in teeth points of
    dag metres. Yields (panel, rows of points, how far down it)."""
    for key, laid in f.panels.items():
        made = C.two_faced(key + "_under", laid, 0.001, 1)
        normals = [vertex.normal.copy() for vertex in made[0].data.vertices]
        for obj in made:
            bpy.data.objects.remove(obj)
        columns, close = len(laid[0]), min(off, 0.0045)
        far = lambda i: close + (off - close + more * smooth(4, 12, i)) * smooth(2.0, 5.0, i)
        rows = [[laid[i][j] + normals[i * columns + j] * far(i) for j in range(columns)] for i in range(deep + 1)]
        for j, point in enumerate(rows[-1]):
            point.z -= dag * (1.0 - abs((j / (columns - 1) * teeth) % 1.0 - 0.5) * 2.0)
        yield key, rows, deep / (len(laid) - 1)


def edge_of(laid):
    """The border of a sheet of points, all the way round."""
    return laid[0] + [row[-1] for row in laid[1:]] + laid[-1][-2::-1] + [row[0] for row in laid[-2::-1]]


def finer(laid, down, across):
    """A sheet of points with down and across times as many squares each way."""
    rows, columns, made = len(laid) - 1, len(laid[0]) - 1, []
    for i in range(rows * down + 1):
        y = min(i / down, rows - 1e-6)
        a, b, t = laid[int(y)], laid[int(y) + 1], y - int(y)
        row = []
        for j in range(columns * across + 1):
            x = min(j / across, columns - 1e-6)
            k, s = int(x), x - int(x)
            row.append(a[k].lerp(a[k + 1], s).lerp(b[k].lerp(b[k + 1], s), t))
        made.append(row)
    return made


def on_sheet(laid, u, v):
    """The place u across and v down a sheet of points hanging from his waist, and the way out of it."""
    x, y = min(max(u, 0.0), 1.0) * (len(laid[0]) - 1), min(max(v, 0.0), 1.0) * (len(laid) - 1)
    j, i = min(int(x), len(laid[0]) - 2), min(int(y), len(laid) - 2)
    a, b = laid[i][j].lerp(laid[i][j + 1], x - j), laid[i + 1][j].lerp(laid[i + 1][j + 1], x - j)
    down = (b - a).normalized()
    out = (laid[i][min(j + 2, len(laid[0]) - 1)] - laid[i][max(j - 1, 0)]).cross(down).normalized()
    at = a.lerp(b, y - i)
    return at, out if out.dot(Vector((at.x, at.y - MIDDLE.y, 0.0))) > 0.0 else -out


def hung(f, key, obj):
    """Weights whatever lies over one of the tunic's panels to the chains the panel hangs on."""
    laid = f.panels[key]
    spots, points = C.spots(laid), [point for row in laid for point in row]
    tree = kdtree.KDTree(len(points))
    for index, point in enumerate(points):
        tree.insert(point, index)
    tree.balance()
    places = []
    for vertex in obj.data.vertices:
        near = [(index, 1.0 / (far + 1e-4)) for _point, index, far in tree.find_n(vertex.co, 4)]
        total = sum(share for _index, share in near)
        places.append(tuple(sum(spots[index][axis] * share for index, share in near) / total for axis in (0, 1)))
    return C.hang(obj, places, f.ropes[key], f.COLUMNS, f.STOPS, C._hips)


def seat(at, out, up):
    """Puts something made lying flat (its face up +Z, its top toward +Y) at a place on a surface."""
    up = up.normalized()
    across = up.cross(out).normalized()
    return Matrix.Translation(at) @ Matrix((across, up, across.cross(up))).transposed().to_4x4()


def spread(name, shape, places, seed=1, angle=40.0):
    """Copies of a small mesh at many places as one, each with a number of its own (0 to 1, "trim")."""
    rng = random.Random(seed)
    points, faces = [vertex.co.copy() for vertex in shape.data.vertices], [tuple(polygon.vertices) for polygon in shape.data.polygons]
    marks = [value.value for value in shape.data.attributes["along"].data] if "along" in shape.data.attributes else None
    every, whole, own, down = [], [], [], []
    for matrix in places:
        first = len(every)
        every += [matrix @ point for point in points]
        whole += [tuple(first + index for index in face) for face in faces]
        own += [rng.random()] * len(points)
        down += marks or []
    data = bpy.data.meshes.new(name)
    data.from_pydata(every, [], whole)
    data.attributes.new("trim", 'FLOAT', 'POINT').data.foreach_set("value", own)
    if marks:
        data.attributes.new("along", 'FLOAT', 'POINT').data.foreach_set("value", down)
    made = bpy.data.objects.new(name, data)
    bpy.context.scene.collection.objects.link(made)
    bpy.data.objects.remove(shape)
    return W.crisp(made, angle)


def leaf(name, wide, long, thick, square=0.0, crown=0.1, ridge=0.0, across=8, down=8):
    """A small plate lying flat, hanging from its top edge at the origin: its foot rounded, or cut straight
    by square (0 to 1); hollowed by crown of its width, ridged down the middle. How far down it each point
    is ("along", 0 to 1) is painted on."""
    top, under, far = [], [], []
    for i in range(down + 1):
        t = i / down
        # How wide it is this far down.
        low = max((t - 0.55) / 0.45, 0.0)
        half = wide * 0.5 * (math.sqrt(max(1.0 - low ** 2.4, 0.0)) * (1.0 - square) + square * (1.0 - 0.12 * low ** 6))
        for j in range(across + 1):
            s = -1.0 + 2.0 * j / across
            x = max(half, wide * 0.04) * s
            up = crown * wide * (1.0 - (x / (wide * 0.5)) ** 2) + ridge * math.exp(-(x / (wide * 0.07)) ** 2)
            top.append(Vector((x, -long * t, up + thick)))
            under.append(Vector((x, -long * t, up)))
            far.append(t)
    count, faces = len(top), []
    index = lambda i, j: i * (across + 1) + j
    for i in range(down):
        for j in range(across):
            faces.append((index(i, j), index(i + 1, j), index(i + 1, j + 1), index(i, j + 1)))
    rim = [index(0, j) for j in range(across + 1)] + [index(i, across) for i in range(1, down + 1)] + [index(down, j) for j in range(across - 1, -1, -1)] + [index(i, 0) for i in range(down - 1, 0, -1)]
    faces += [(b, a, a + count, b + count) for a, b in zip(rim, rim[1:] + rim[:1])]
    made = W.mesh(name, top + under, faces, tidy=False)
    made.data.attributes.new("along", 'FLOAT', 'POINT').data.foreach_set("value", far + far)
    return made


def ring_on(tree, s, a, top=1.36, bend=0.2):
    """The place on a shape round his trunk at an angle from the front, s metres up it (in level rings to his
    chest, then closing in over the shoulders), and the way out of it; None where there isn't any."""
    way, at = around(a, max(s - top, 0.0) / bend), Vector((0.0, MIDDLE.y, min(s, top)))
    hit, normal, _index, _distance = tree.ray_cast(at + way * 0.55, -way, 0.52)
    return (hit, normal if normal.dot(way) > 0.0 else -normal) if hit else None


def laid_on(top, foot, stand=0.0035):
    """Puts something made lying flat between two places on a surface, each with the way out of it: its top on
    the one, its foot standing off the other."""
    return seat(top[0] + top[1] * 0.0008, (top[1] + foot[1]).normalized(), top[0] + top[1] * 0.0008 - foot[0] - foot[1] * stand)


def rings(tree, start, pitch, count, wide, long, borders=(), clear=0.012, half=True, stand=0.0035):
    """Where small plates long metres long go in rings up a shape round his trunk, wide metres apart along
    each ring, every other one shifted by half of that; none nearer to its borders than clear."""
    points = [point for border in borders for point in border]
    tree_ = kdtree.KDTree(len(points) + 1)
    for index, point in enumerate(points):
        tree_.insert(point, index)
    tree_.insert(Vector((9.0, 9.0, 9.0)), len(points))
    tree_.balance()
    for k in range(count):
        s = start + pitch * k
        spots = [ring_on(tree, s, math.tau * j / 90) for j in range(90)]
        # How far round it is, the armholes too.
        round_ = sum((b[0] - a[0]).length if a and b else 0.0 for a, b in zip(spots, spots[1:] + spots[:1])) + 0.018 * sum(1 for spot in spots if not spot)
        # Each place where the ring has come so far.
        ways, far = [], 0.0
        many = max(round(round_ / wide), 8)
        step = round_ / many
        want = step * (0.5 if half and k % 2 else 0.0)
        for j in range(90):
            a, b = spots[j], spots[(j + 1) % 90]
            long = (b[0] - a[0]).length if a and b else 0.018
            while want < far + long:
                ways.append(math.tau * (j + (want - far) / long) / 90)
                want += step
            far += long
        for a in ways:
            here, foot = ring_on(tree, s, a), ring_on(tree, s - long, a)
            if here and tree_.find(here[0])[2] > clear:
                if not foot or (foot[0] - here[0]).length > long * 1.5:
                    foot = (here[0] - Vector((0.0, 0.0, long)), here[1])
                yield laid_on(here, foot, stand)


def bound(d, f, borders, surface, radius=0.0046, light=260, sides=5):
    """A binding round each opening."""
    for row in borders:
        if (row[0] - row[-1]).length < 1e-5:
            row = row[:-1]
        cord = W.tube("binding", row[::2] if len(row) > 40 else row, radius, sides, closed=True)
        G._weights_from(cord, f.bodice)
        d.add(cord, None, surface, light=light)


# --- Surfaces -------------------------------------------------------------------------------------------------

def shaded(s):
    """How light a small plate is from its top, in the shadow of the row above, to its foot."""
    return s.ramp(W._given(s, "along"), [(0.3, (0.22, 0.22, 0.22)), (0.55, (0.72, 0.72, 0.72)), (0.92, (1.18, 1.18, 1.18))])


def beaten_metal(name, color, other=None, bright=0.7, rough=0.34, rust=0.15, patina=None, band=None, inlay=None):
    """Metal somebody looks after: polished or not (rough), worn bright at its edges, a little rust in its
    hollows, or patina, a color of its own. other: it's for many small plates (see spread()), each somewhere
    between the two colors and dull where the row above hangs over it. band: etched from, to metres in from its border, a chain of lozenges on
    blackened ground; inlay: what color that chain is."""
    s = G.Gear(name)
    clouds, scratches = s.noise(9.0, 5.0, 0.6), s.noise(140.0, 6.0, 0.7, 0.2, (1.0, 1.0, 0.22))
    base = s.rgb(color)
    if other:
        base = s.mix('MULTIPLY', 1.0, s.mix('MIX', W._given(s, "trim"), base, s.rgb(other)), shaded(s))
    metal = s.mix('MULTIPLY', 1.0, base, s.ramp(clouds, [(0.34, (0.68, 0.68, 0.69)), (0.66, (1.14, 1.14, 1.15))]))
    metal = s.mix('MULTIPLY', 1.0, metal, s.ramp(scratches, [(0.36, (0.78, 0.78, 0.79)), (0.64, (1.16, 1.16, 1.16))]))
    hollow = s.math('POWER', s.occlusion(0.02), 1.5)
    eaten = s.math('MULTIPLY', s.map_range(s.noise(19.0, 7.0, 0.68), 0.46, 0.62), s.map_range(hollow, 0.95, 0.4, rust * 0.4, min(rust * 2.6, 1.0)))
    crust = s.rgb(patina) if patina else s.mix('MULTIPLY', 1.0, s.scan("rust_coarse_01", 0.3), s.rgb((0.45, 0.31, 0.22)))
    metal = s.mix('MIX', eaten, metal, crust)
    pale = tuple(min(max(c * 2.1, c + 0.09), 0.5) for c in color)
    metal = s.mix('MIX', s.math('MULTIPLY', s.edges(0.0035, 0.32), bright), metal, s.rgb(pale))
    height = s.math('ADD', s.math('MULTIPLY', s.noise(24.0, 3.0, 0.5), 0.5), s.math('MULTIPLY', scratches, 0.1))
    shine = s.math('ADD', s.map_range(clouds, 0.3, 0.7, rough + 0.1, rough - 0.04), s.math('MULTIPLY', eaten, 0.4))
    if band:
        near, along = C._border(s)
        low, high = band
        half = (high - low) * 0.5
        inside = C._between(s, near, low, high)
        across = C._free(s, 'ABSOLUTE', C._free(s, 'SUBTRACT', near, low + half))
        drawn = s.math('MULTIPLY', inside, s.math('ADD', C._lozenges(s, across, along, half * 1.2, half * 3.0), C._between(s, across, half * 0.82, half * 0.98)))
        metal = s.mix('MIX', s.math('MULTIPLY', inside, 0.82), metal, s.rgb((0.012, 0.0115, 0.012)))
        metal = s.mix('MIX', drawn, metal, s.rgb(inlay or tuple(c * 1.25 for c in color)))
        height = s.math('ADD', height, s.math('SUBTRACT', s.math('ADD', drawn, 0.35), inside))
        shine = s.math('ADD', shine, s.math('MULTIPLY', s.math('SUBTRACT', inside, drawn), 0.3))
    return s.done(metal, shine, s.map_range(eaten, 0.0, 1.0, 0.9, 0.12), height, 0.0018, grime=(0.012, 0.0095, 0.0075), ash=0.02)


def lacquer(name, color, under=(0.075, 0.05, 0.035)):
    """Lacquer over iron or hide: deep and glossy, crazed, chipped at the edges down to what's under it."""
    s = G.Gear(name)
    shade = s.mix('MULTIPLY', 1.0, s.rgb(color), s.ramp(s.noise(12.0, 5.0, 0.6), [(0.34, (0.65, 0.65, 0.65)), (0.66, (1.3, 1.3, 1.3))]))
    shade = s.mix('MULTIPLY', 1.0, s.mix('MULTIPLY', 1.0, shade, s.ramp(W._given(s, "trim"), [(0.0, (0.75, 0.75, 0.75)), (1.0, (1.3, 1.3, 1.3))])), shaded(s))
    worn = s.math('MULTIPLY', s.edges(0.0022, 0.35), s.map_range(s.noise(48.0, 6.0, 0.7), 0.46, 0.6))
    shade = s.mix('MIX', s.math('MULTIPLY', worn, 0.85), shade, s.rgb(under))
    dust = s.map_range(s.noise(30.0, 6.0, 0.7), 0.52, 0.72)
    shade = s.mix('MIX', s.math('MULTIPLY', dust, 0.16), shade, s.rgb((0.06, 0.05, 0.04)))
    rough = s.math('ADD', s.map_range(dust, 0.0, 1.0, 0.36, 0.5), s.math('MULTIPLY', worn, 0.3))
    return s.done(shade, rough, 0.0, s.math('SUBTRACT', 1.0, s.math('MULTIPLY', worn, 0.8)), 0.0012, grime=(0.01, 0.008, 0.0065), ash=0.03)


def cord(name, dye):
    """Silk cord, twisted."""
    s = G.Gear(name)
    twist = s.map_range(s.noise(300.0, 3.0, 0.6), 0.36, 0.64)
    color = s.mix('MULTIPLY', 1.0, s.rgb(dye), s.ramp(twist, [(0.0, (0.5, 0.45, 0.45)), (1.0, (1.25, 1.2, 1.2))]))
    color = s.mix('MULTIPLY', 1.0, color, s.ramp(s.noise(14.0, 5.0, 0.6), [(0.36, (0.6, 0.58, 0.58)), (0.62, (1.08, 1.08, 1.08))]))
    return s.done(color, 0.74, 0.0, twist, 0.0015, grime=tuple(c * 0.25 for c in dye), ash=0.02)


# --- The gambeson -----------------------------------------------------------------------------------------------

def standing(f, high, gap, rise=0.0, open_=0.0, columns=48, steps=6, lean=0.0, low=0.004, foot=0.005):
    """Rows of points of a collar standing high metres up from the tunic's neck, gap metres off his own (and
    lean more at its top), rise higher at the nape, open_ degrees open to each side in front; it starts low
    metres under the tunic's edge and foot metres outside it."""
    rim, skin = C.round_neck(f), C.tree_of(f.body)
    middle = lambda z: Vector((0.0, table(z, [(1.5, 0.036), (1.62, 0.018)]), z))
    turns = 72
    base = []
    for k in range(turns):
        way = around(math.tau * k / turns)
        base.append(max(rim, key=lambda p: Vector((p.x, p.y - 0.036)).normalized().dot(way.xy)))
    made = []
    for i in range(steps + 1):
        t, ring = i / steps, []
        for k in range(turns):
            a = math.tau * k / turns
            z = base[k].z - low + (high + low + rise * (0.5 - 0.5 * math.cos(a))) * t
            r = (G._outer_radius(skin, middle(z), around(a), 0.2) or 0.06) + gap + lean * t
            first = (Vector((base[k].x, base[k].y, z)) - middle(z)).length + foot
            r = min(r, first + 0.012)
            ring.append((r + (first - r) * smooth(0.45, 0.0, t), z))
        for _round in range(5):
            ring = [tuple((ring[k - 1][n] + ring[k][n] * 2.0 + ring[(k + 1) % turns][n]) * 0.25 for n in (0, 1)) for k in range(turns)]
        row = []
        for j in range(columns + 1):
            a = math.radians(open_ + (360.0 - 2.0 * open_) * j / columns)
            x = a / math.tau * turns
            k, part = int(x) % turns, x - int(x)
            r, z = (ring[k][n] + (ring[(k + 1) % turns][n] - ring[k][n]) * part for n in (0, 1))
            row.append(middle(z) + around(a) * r)
        made.append(row)
    return made


def quilted(p, seam):
    """Which channel of its quilting a point of the jacket lies in, as a number: they run down from the neck,
    and along the arms past the seam."""
    if abs(p.x) > seam:
        return math.atan2(p.y - ARM.y, p.z - ARM.z) / math.tau * 10.0 + 0.5
    return math.atan2(p.x, -(p.y - MIDDLE.y)) / math.tau * 28.0


def puffed(obj, channel, high=0.0078, levels=1):
    """Sews a mesh into channels (channel(position) tells which, counting on) stuffed high metres thick."""
    if levels:
        modifier = obj.modifiers.new("Finer", 'SUBSURF')
        modifier.levels = modifier.render_levels = levels
        P.select_only(obj)
        bpy.ops.object.modifier_apply(modifier=modifier.name)
    normals = [vertex.normal.copy() for vertex in obj.data.vertices]
    for vertex, normal in zip(obj.data.vertices, normals):
        fill = abs(math.sin(math.pi * channel(vertex.co))) ** 0.5
        lump = 1.0 + 0.35 * noise.noise(vertex.co * 22.0)
        vertex.co += normal * high * (fill * lump - 0.62)
    return obj


def gambeson_piece(f, name="Gambeson"):
    """A quilted jack of undyed wool, stuffed, down to mid-thigh and bound in wine red: a high collar, sleeves
    of its own, horn toggles down the front."""
    d = C.Piece(name, f.rig, 2048, reach=0.012)
    dye, worn = (0.06, 0.0375, 0.0165), (0.1, 0.0675, 0.0355)
    wool = C.broadcloth("jack", dye, worn=worn, fade=0.5, weave=0.3, ash=0.03)
    edged = C.broadcloth("jack_skirt", dye, worn=worn, trim=((0.0, 0.0125), BINDING, (0.06, 0.011, 0.0115)), fade=0.5, weave=0.3, ash=0.03, mud=(0.62, 0.8, C.MUD))
    red, inside = C.broadcloth("jack_binding", BINDING, fade=0.3, weave=0.2), C.lining_cloth("jack_inside", (0.03, 0.02, 0.0115))
    horn, loop = C.saddle("toggle", (0.16, 0.115, 0.066), sewn=0, rough=0.38), C.saddle("toggle_loop", (0.03, 0.017, 0.011), sewn=0)
    seam = 0.196
    need = lambda p: 0.0095 - 0.0045 * smooth(1.16, 1.12, p.z) - 0.0065 * smooth(0.43, 0.49, abs(p.x))
    jack = over(f, "jack", lambda at: at.z > 1.035 and not on_neck(at, 0.079) and abs(at.x) < 0.66, need, rounds=15)
    fine = puffed(C._copy(jack, "jack_f"), lambda p: quilted(p, seam))
    C.tucked(jack), C.tucked(fine)
    cuffs = [row for row in C.borders(jack) if min(abs(p.x) for p in row) > 0.6]
    tree = C.tree_of(fine)
    d.add(jack, None, wool, light=4700, fine=fine)
    bound(d, f, cuffs, red, 0.0042, light=150)
    # The seam round each armhole.
    for side, _end in SIDES:
        points = []
        for k in range(40):
            way = Vector((0.0, math.sin(math.tau * k / 40), math.cos(math.tau * k / 40)))
            at = Vector((side * seam, ARM.y, ARM.z))
            points.append(at + way * ((G._outer_radius(tree, at, way, 0.16) or 0.09) + 0.0006))
        bound(d, f, [points], red, 0.0046, light=240)
    # The collar, standing up round the neck.
    rows, dense = [standing(f, 0.047, 0.0125, 0.0045, open_=5.0, columns=columns, steps=steps, low=0.012, foot=0.021) for columns, steps in ((40, 5), (200, 16))]
    collar = lambda p: {"spine_03": 0.55 * smooth(1.63, 1.5, p.z), "neck_01": 1.0 - 0.55 * smooth(1.63, 1.5, p.z)}
    center = Vector((0.0, 0.03, 0.0))
    outer, inner, rim = C.two_faced("collar", rows, 0.0075, 1, axis=center)
    dense = C.two_faced("collar_f", dense, 0.0075, 1, axis=center)[0]
    d.add(outer, collar, wool, fine=puffed(dense, lambda p: math.atan2(p.x, -(p.y - 0.03)) / math.tau * 24.0, 0.0055, 0))
    d.add(inner, collar, inside)
    d.add(rim, collar, red)
    lip = [p - Vector((p.x, p.y - 0.03, 0.0)).normalized() * 0.0036 for p in edge_of(rows)[len(rows[0]) - 1:-1]]
    d.add(W.tube("lip", lip + [rows[0][0]], 0.0062, 5), collar, red, light=360)
    # Shut in front: the edge that lies on top, and toggles through loops of cord.
    line = [tree.ray_cast(Vector((0.012, -0.6, z)), Vector((0.0, 1.0, 0.0)))[0] for z in [1.462 - 0.0125 * k for k in range(31)]]
    flap, _path = C.ribbon("flap", tree, [p for p in line if p], 0.026, 0.0045, 0.002, across=4, rounds=6)
    G._weights_from(flap, f.bodice)
    d.add(flap, None, red)
    on_flap = C.tree_of(flap, fine)
    for k in range(6):
        z = 1.435 - 0.055 * k
        at = on_flap.ray_cast(Vector((0.008, -0.6, z)), Vector((0.0, 1.0, 0.0)))
        if not at[0]:
            continue
        spot, out = at[0], -at[1] if at[1].y > 0.0 else at[1]
        bar = W.tube("toggle", [spot + out * 0.0058 + Vector((x, 0.0, 0.0015 * math.sin(x * 60.0))) for x in (-0.0195, -0.012, 0.0, 0.012, 0.0195)], [0.0032, 0.0056, 0.0044, 0.0056, 0.0032], 6)
        loops = [W.tube("loop", [on_flap.ray_cast(Vector((x, -0.6, z + dz)), Vector((0.0, 1.0, 0.0)))[0] + out * high for x, dz, high in ((-0.052, 0.0, 0.0015), (-0.03, lift * 0.6, 0.0025), (0.0, lift, 0.0062), (0.034, lift * 0.5, 0.0022), (0.046, 0.0, 0.0015))], 0.0021, 4)
                 for lift in (0.0062, -0.0062)]
        G._weights_from(bar, f.bodice)
        d.add(bar, None, horn)
        d.detail(P.join(loops, "loops"), loop)
    # Its skirt, in the tunic's four panels.
    for key, laid, share in skirted(f, 23, 0.0095, 0.007):
        ropes = f.ropes[key]
        light = C.every(laid, 3, 2)
        coarse = C.two_faced(key + "_jack", light, 0.0075, 1)
        tall = finer(laid, 2, 5)
        dense = C.two_faced(key + "_jack_f", tall, 0.0075, 1)
        wide, long = sum((b - a).length for a, b in zip(laid[-1], laid[-1][1:])), sum((b[0] - a[0]).length for a, b in zip(laid, laid[1:]))
        places = C.spots(tall)
        normals = [vertex.normal.copy() for vertex in dense[0].data.vertices]
        for vertex, normal, (u, v) in zip(dense[0].data.vertices, normals, places):
            hem = smooth(0.0, 0.014, min(u * wide, (1.0 - u) * wide, (1.0 - v) * long)) * smooth(0.06, 0.2, v)
            vertex.co += normal * 0.0075 * (abs(math.sin(math.pi * u * 7.0)) ** 0.5 * hem - 0.6)
        C.marked(dense[0], places, wide, long)
        for made, fine, surface in zip(coarse, dense, (edged, inside, red)):
            if made is coarse[0]:
                C.hang(made, [(u, v * share) for u, v in C.spots(light)], ropes, f.COLUMNS, f.STOPS, C._hips)
            else:
                G._weights_from(made, coarse[0])
            d.add(made, None, surface, fine=fine)
    return d


# --- The scale coat -----------------------------------------------------------------------------------------------

def scalemail_piece(f, name="Scalemail"):
    """Bronze scales in overlapping rows on dark hide, down to the thighs, with a cap of them on each
    shoulder, bound in red leather."""
    d = C.Piece(name, f.rig, 2048, reach=0.012)
    hide, red = C.saddle("scale_backing", (0.016, 0.0105, 0.0075), sewn=0), C.saddle("scale_binding", (0.05, 0.0105, 0.0085), sewn=0)
    bronze = beaten_metal("scales", (0.088, 0.045, 0.016), (0.118, 0.066, 0.0245), bright=0.8, rough=0.43, rust=0.3, patina=(0.017, 0.026, 0.02))
    rim = beaten_metal("scale_rim", (0.15, 0.085, 0.03), bright=0.8, rough=0.32, rust=0.12, patina=(0.017, 0.026, 0.02))
    wide, long, pitch = 0.042, 0.054, 0.0335
    scale = lambda: leaf("scale", wide, long, 0.0018, crown=0.085, ridge=0.0018)
    keep = lambda at: abs(at.x) < 0.187 and at.z > 1.045 and not on_neck(at, 0.1)
    light = over(f, "scalemail", keep, lambda p: 0.0085 - 0.003 * smooth(1.16, 1.12, p.z), rounds=16)
    fine = over(f, "scalemail_f", keep, lambda p: 0.0045 - 0.0025 * smooth(1.16, 1.12, p.z), rounds=16)
    borders = [row for row in C.borders(light) if len(row) > 12][:4]
    tree = C.tree_of(fine)
    places = list(rings(tree, 1.1, pitch, 16, wide * 0.94, long, [row for row in borders if max(p.z for p in row) > 1.2], clear=0.011))
    d.add(light, None, hide, light=2600, fine=fine)
    d.detail(spread("scales", scale(), places), bronze)
    bound(d, f, [row for row in borders if max(p.z for p in row) > 1.2], red, 0.005, light=280)
    # Down to the thighs.
    many = 7
    for key, laid, share in skirted(f, 25, 0.0095, 0.006, dag=0.014, teeth=many):
        sheet = C.two_faced(key + "_scales", C.every(laid, 3, 2), 0.001, 1)
        low = [[point for point in row] for row in laid]
        under = C.two_faced(key + "_backing", [[p - Vector((p.x, p.y - MIDDLE.y, 0.0)).normalized() * 0.0045 for p in row] for row in low], 0.001, 1)
        for obj in sheet[1:] + under[1:]:
            bpy.data.objects.remove(obj)
        C.hang(sheet[0], [(u, v * share) for u, v in C.spots(C.every(laid, 3, 2))], f.ropes[key], f.COLUMNS, f.STOPS, C._hips)
        d.add(sheet[0], None, hide, fine=under[0])
        deep = sum((b[0] - a[0]).length for a, b in zip(laid, laid[1:]))
        count, places = int(deep / pitch), []
        backing = [[p - Vector((p.x, p.y - MIDDLE.y, 0.0)).normalized() * 0.0045 for p in row] for row in low]
        # From the hem up, so its last row lies full on the hem.
        for k in range(count):
            v = 1.0 - (long * 0.98 + pitch * k) / deep
            if v < 0.0:
                break
            across = sum((b - a).length for a, b in zip(laid[-1 - k], laid[-1 - k][1:]))
            for j in range(many + (1 if k % 2 else 0)):
                u = (j + (0.0 if k % 2 else 0.5)) / many
                u = min(max(u, 0.012), 0.988)
                places.append(laid_on(on_sheet(backing, u, v), on_sheet(backing, u, v + long / deep)) @ Matrix.Diagonal((min(across / many / (wide * 0.94), 1.25), 1.0, 1.0, 1.0)))
        d.detail(spread("scales", scale(), places, seed=len(key) + ord(key[0])), bronze)
    # A cap on each shoulder: rows of the same scales over the arm, on hide edged with bronze.
    for side, end in SIDES:
        d.part = "Shoulders"
        joint = d.at("upperarm_" + end)
        profile = [(-0.072, 0.098), (-0.05, 0.112), (-0.02, 0.1185), (0.02, 0.1185), (0.06, 0.114), (0.1, 0.109), (0.128, 0.108)]
        spread_ = 92.0

        def cap(x, b, more=0.0):
            r = table(x, profile) + more
            return joint + Vector((side * x, math.sin(b) * r * 0.98, math.cos(b) * r + 0.004 - 0.012 * max(abs(b) - 1.2, 0.0)))
        rows = lambda steps, turns, more: [[cap(-0.072 + 0.2 * i / steps, math.radians(-spread_ + 2.0 * spread_ * j / turns), more) for j in range(turns + 1)] for i in range(steps + 1)]
        heart = joint + Vector((side * 0.02, 0.0, -0.06))
        base, dense = W.outward(W.grid("cap", rows(7, 18, 0.0035)), heart), W.outward(W.grid("cap_f", rows(20, 40, 0.0)), heart)
        weights = lambda p, side=side, end=end: {"clavicle_" + end: 1.0 - smooth(0.13, 0.25, p.x * side) * 0.8, "upperarm_" + end: smooth(0.13, 0.25, p.x * side) * 0.8}
        d.add(base, weights, hide, fine=dense)
        places = []
        for k in range(5):
            x = 0.128 - long * 0.98 - pitch * k
            r = table(x, profile)
            half = math.radians(spread_)
            many_ = round(2.0 * half * r / (wide * 0.94))
            for j in range(many_ + (k % 2)):
                b = -half + 2.0 * half * (j + (0.0 if k % 2 else 0.5)) / many_
                b = min(max(b, -half * 0.97), half * 0.97)
                out = Vector((0.0, math.sin(b), math.cos(b)))
                places.append(laid_on((cap(x, b), out), (cap(x + long, b), out)))
        d.detail(spread("scales", scale(), places, seed=7 + side), bronze)
        laid = rows(7, 18, 0.0035)
        whole = edge_of(laid)[:-1]
        d.add(W.tube("cap_rim", whole, 0.0046, 5, closed=True), weights, red, light=420)
        for b in (-1.15, 0.0, 1.15):
            at = cap(-0.05, b, 0.005)
            d.add(W.turned("boss", [(-0.002, 0.0125), (0.002, 0.0128), (0.005, 0.0095), (0.0085, 0.0045), (0.0095, 0.001)], 10, at, Vector((0.0, math.sin(b), math.cos(b))).to_track_quat('Z', 'Y').to_matrix().to_4x4()), weights, rim)
        d.part = None
    return d


# --- The lamellar -------------------------------------------------------------------------------------------------

LAME = (0.029, 0.06, 0.047)


def laced(d, places, black, silk, seed=1):
    """Rows of narrow lacquered plates, each tied to the one above and its neighbors with cord."""
    wide, long, pitch = LAME
    d.detail(spread("lames", leaf("lame", wide, long, 0.002, square=0.86, crown=0.05, across=6, down=6), places, seed), black)
    crown = 0.05 * wide + 0.002
    ties = [W.tube("tie", [Vector((x, y, crown + up)) for y, up in ((-0.0125, -0.001), (-0.0155, 0.0016), (-0.0265, 0.0016), (-0.0295, -0.001))], 0.0019, 5) for x in (-0.0052, 0.0052)]
    ties.append(W.tube("lace", [Vector((x, -0.0495 - 0.0012 * math.cos(x * 420.0), crown + 0.0008 - 0.0016 * (2.0 * x / wide) ** 2)) for x in [wide * (-0.52 + 1.04 * k / 6) for k in range(7)]], 0.0031, 6))
    d.detail(spread("laces", P.join(ties, "ties"), places, seed), silk)


def lamellar_piece(f, name="Lamellar"):
    """Narrow plates of black lacquer laced in rows with crimson cord, down to the thighs, and a square board
    of them on each shoulder."""
    d = C.Piece(name, f.rig, 2048, reach=0.013)
    black, silk = lacquer("lamellar", (0.0105, 0.0098, 0.0105)), cord("lamellar_cord", (0.17, 0.0075, 0.0095))
    hide, red = C.saddle("lamellar_backing", (0.013, 0.0095, 0.0085), sewn=0), C.saddle("lamellar_binding", (0.075, 0.0075, 0.008), sewn=0.004, thread=(0.012, 0.01, 0.01))
    wide, long, pitch = LAME
    keep = lambda at: abs(at.x) < 0.187 and at.z > 1.045 and not on_neck(at, 0.1)
    light = over(f, "lamellar", keep, lambda p: 0.0088 - 0.003 * smooth(1.16, 1.12, p.z), rounds=20)
    fine = over(f, "lamellar_f", keep, lambda p: 0.0045 - 0.0025 * smooth(1.16, 1.12, p.z), rounds=20)
    borders = [row for row in C.borders(light) if len(row) > 12][:4]
    upper = [row for row in borders if max(p.z for p in row) > 1.2]
    d.add(light, None, hide, light=2500, fine=fine)
    laced(d, list(rings(C.tree_of(fine), 1.112, pitch, 11, wide * 0.95, long, upper, clear=0.01, half=False)), black, silk)
    bound(d, f, upper, red, 0.006, light=300)
    many = 10
    for key, laid, share in skirted(f, 26, 0.0095, 0.006):
        light = C.every(laid, 3, 2)
        sheet = C.two_faced(key + "_lamellar", light, 0.001, 1)
        backing = [[p - Vector((p.x, p.y - MIDDLE.y, 0.0)).normalized() * 0.0045 for p in row] for row in laid]
        under = C.two_faced(key + "_backing", backing, 0.001, 1)
        for obj in sheet[1:] + under[1:]:
            bpy.data.objects.remove(obj)
        C.hang(sheet[0], [(u, v * share) for u, v in C.spots(light)], f.ropes[key], f.COLUMNS, f.STOPS, C._hips)
        d.add(sheet[0], None, hide, fine=under[0])
        deep, places = sum((b[0] - a[0]).length for a, b in zip(laid, laid[1:])), []
        for k in range(int(deep / pitch)):
            v = 1.0 - (long + pitch * k) / deep
            if v < -0.03:
                break
            level = laid[min(max(int((v + 0.5 * long / deep) * (len(laid) - 1)), 0), len(laid) - 1)]
            across = sum((b - a).length for a, b in zip(level, level[1:]))
            for j in range(many):
                u = (j + 0.5) / many
                places.append(laid_on(on_sheet(backing, u, max(v, 0.0)), on_sheet(backing, u, max(v, 0.0) + long / deep)) @ Matrix.Diagonal((across / many / (wide * 0.95), 1.0, 1.0, 1.0)))
        laced(d, places, black, silk, seed=len(key) + ord(key[0]))
    # The boards: five rows on each, curved round the arm, hanging from cords at the neck.
    for side, end in SIDES:
        d.part = "Shoulders"
        joint = d.at("upperarm_" + end)
        start, stop, half = -0.052, 0.186, 0.126

        def board(x, q, more=0.0):
            """The place x out along the arm and q (-1 to 1) across the board, more off it, and the way out."""
            lie = lambda c: Vector((0.0, half * c, 0.118 - 0.062 * abs(c) ** 2.4))
            a, b = lie(q - 0.02), lie(q + 0.02)
            out = Vector((0.0, -(b.z - a.z), b.y - a.y)).normalized()
            low = 0.011 * smooth(0.02, -0.05, x) + 0.012 * smooth(0.05, 0.19, x)
            return joint + Vector((side * x, 0.0, -low)) + lie(q) + out * more, out
        grid = lambda steps, turns, more: [[board(start + (stop - start) * i / steps, -1.0 + 2.0 * j / turns, more)[0] for j in range(turns + 1)] for i in range(steps + 1)]
        heart = joint + Vector((side * 0.07, 0.0, 0.0))
        weights = lambda p, side=side, end=end: {"clavicle_" + end: 1.0 - 0.85 * smooth(0.14, 0.24, p.x * side), "upperarm_" + end: 0.85 * smooth(0.14, 0.24, p.x * side)}
        d.add(W.outward(W.grid("board", grid(6, 14, 0.0042)), heart), weights, hide, fine=W.outward(W.grid("board_f", grid(18, 40, 0.0)), heart))
        inside = W.outward(W.grid("board_inside", grid(4, 10, -0.002)), heart)
        inside.data.flip_normals()
        d.add(inside, weights, hide)
        places = []
        for k in range(5):
            x = stop - long - pitch * k
            for j in range(9):
                q = -1.0 + 2.0 * (j + 0.5) / 9
                places.append(laid_on(board(max(x, start), q), board(max(x, start) + long, q)) @ Matrix.Diagonal((1.09, 1.0, 1.0, 1.0)))
        laced(d, places, black, silk, seed=9 + side)
        d.add(W.tube("board_rim", edge_of(grid(6, 14, 0.0042))[:-1], 0.0062, 5, closed=True), weights, red, light=420)
        d.part = None
    return d


# --- The cuirass ----------------------------------------------------------------------------------------------------

def shoulder_strap(f, d, side, over_, surface, metal, wide=0.036, front=(41.0, 1.45), back=(139.0, 1.488)):
    """A strap from the breastplate over the shoulder to the backplate, buckled in front."""
    body = trunk(f)
    tree = C.tree_of(f.bodice, *over_)
    ends = [body.at(math.radians(side * a), body.r(math.radians(a), z) + 0.02, z) for a, z in (front, back)]
    high = max(ends[0].z, ends[1].z) + 0.16
    points = [ends[0]]
    for k in range(1, 12):
        spot = ends[0].lerp(ends[1], k / 12)
        points.append(tree.ray_cast(Vector((spot.x, spot.y, high)), Vector((0.0, 0.0, -1.0)))[0] or spot)
    points.append(ends[1])
    strap, path = C.ribbon("strap", tree, points, wide, 0.004, 0.002, across=4, rounds=5, stiff=0.3)
    G._weights_from(strap, f.bodice)
    d.add(strap, None, surface)
    at, normal = path[2]
    buckle = C.placed(W.buckle((0.0, 0.0, 0.0), wide * 1.1, 0.034), at + normal * 0.0055, normal, path[3][0] - path[1][0])
    G._weights_from(buckle, f.bodice)
    d.add(buckle, None, metal, light=90)
    return path


def cuirass_piece(f, name="Cuirass"):
    """A breastplate and a backplate, polished and quite plain but for an etched border, buckled together over
    strips of tanned leather that hang over his upper arms and his thighs."""
    d = C.Piece(name, f.rig, 2048, reach=0.009)
    steel = beaten_metal("cuirass", (0.2, 0.202, 0.208), bright=0.5, rough=0.24, rust=0.08, band=(0.008, 0.034), inlay=(0.23, 0.142, 0.056))
    rim, bronze = beaten_metal("cuirass_rim", (0.24, 0.24, 0.245), rough=0.26, rust=0.08), beaten_metal("cuirass_bronze", (0.17, 0.098, 0.036), rough=0.32, rust=0.1)
    tan, dark = C.saddle("cuirass_strips", (0.085, 0.043, 0.021), sewn=0.0055, rough=0.5, gap=0.0024), C.saddle("cuirass_strap", (0.036, 0.0195, 0.0115), sewn=0.0045, rough=0.5)
    under = C.lining_cloth("cuirass_inside", (0.018, 0.011, 0.008))
    body = trunk(f)
    swell = lambda s, z: 0.0125 * math.exp(-((z - 1.3) / 0.075) ** 2) * math.cos(s * 1.25) - 0.0035 * smooth(1.16, 1.09, z)
    arms = [(0.0, 95.0), (0.47, 93.5), (0.57, 86.0), (0.67, 73.0), (0.78, 61.0), (0.9, 54.0), (1.0, 50.0)]
    clasp = lambda s, t, z: 0.0045 * math.exp(-((s * table(t, arms) / 13.0) ** 2 + ((z - 1.4645) / 0.026) ** 2))
    front = lambda rows, columns: beaten(body, lambda s: 1.066, lambda s: 1.474 + 0.016 * abs(s) ** 2.0, lambda t: table(t, arms), lambda s, t, z: 0.0108 + swell(s, z) + clasp(s, t, z), rows, columns)
    arms_behind = [(0.0, 89.0), (0.48, 87.0), (0.6, 77.0), (0.74, 62.0), (0.86, 53.0), (1.0, 47.0)]
    blades = lambda s, z: 0.005 * math.exp(-((z - 1.36) / 0.06) ** 2) * math.exp(-((abs(s) - 0.5) / 0.28) ** 2) - 0.003 * smooth(1.16, 1.09, z)
    back = lambda rows, columns: beaten(body, lambda s: 1.066, lambda s: 1.527 - 0.02 * abs(s) ** 2.0, lambda t: table(t, arms_behind), lambda s, t, z: 0.0092 + blades(s, z), rows, columns, turn=180.0)
    plates = []
    for part, make, light in (("breast", front, 1150), ("back", back, 860)):
        made, dense = W.outward(W.grid(part, make(22, 34)), MIDDLE, axis=True), W.outward(W.grid(part + "_f", make(66, 120)), MIDDLE, axis=True)
        border = edge_of(make(22, 34))
        C.mark_from(dense, border)
        G._weights_from(made, f.bodice)
        plates.append(C._copy(made, part + "_tree"))
        d.add(made, None, steel, light=light, fine=dense)
        bound(d, f, [border[:-1]], rim, 0.0042, light=430)
    for side, _end in SIDES:
        path = shoulder_strap(f, d, side, plates, dark, bronze)
        for at, normal in (path[0], path[-2], path[-4]):
            boss = W.stud(at + normal * 0.0055, normal, 0.0062)
            G._weights_from(boss, f.bodice)
            d.add(boss, None, bronze)
        # Two more shut its sides.
        for z in (1.13, 1.21):
            tree = C.tree_of(*plates)
            across = [body.at(math.radians(side * a), 0.4, z) for a in range(74, 111, 6)]
            hits = [tree.ray_cast(p, (Vector((0.0, MIDDLE.y, z)) - p).normalized())[0] for p in across]
            strap, path = C.ribbon("side_strap", tree, [p for p in hits if p], 0.02, 0.0034, 0.0016, across=4, rounds=3)
            G._weights_from(strap, f.bodice)
            d.add(strap, None, dark)
            at, normal = path[2]
            buckle = C.placed(W.buckle((0.0, 0.0, 0.0), 0.024, 0.026), at + normal * 0.004, normal, (0.0, 1.0, 0.0))
            G._weights_from(buckle, f.bodice)
            d.add(buckle, None, bronze, light=80)
    for obj in plates:
        bpy.data.objects.remove(obj)
    # The strips over the upper arms, in two layers, cut to points tipped with bronze.
    tree = C.tree_of(f.bodice)
    d.part = "Shoulders"
    for side, end in SIDES:
        for layer, (long, lift, count, first) in enumerate(((0.315, 0.0055, 7, -94.0), (0.272, 0.0105, 6, -80.0))):
            for k in range(count):
                a = math.radians(first - 2.0 * first * k / (count - 1))

                def strip(steps, across, a=a, long=long, lift=lift):
                    rows = []
                    for i in range(steps + 1):
                        t, row = i / steps, []
                        for j in range(across + 1):
                            c = -1.0 + 2.0 * j / across
                            x = 0.158 + 0.014 * abs(math.sin(a)) + (long - 0.158 - 0.013 * abs(c) ** 1.6) * t
                            way = Vector((0.0, math.sin(a + c * 0.0205 / 0.09), math.cos(a + c * 0.0205 / 0.09)))
                            at = Vector((side * x, ARM.y, ARM.z))
                            r = max(G._outer_radius(tree, at, way, 0.16) or 0.07, 0.066)
                            row.append((at, way, r))
                        rows.append(row)
                    mean = [sum(r for _at, _way, r in row) / len(row) for row in rows]
                    mean = [(mean[max(i - 1, 0)] + mean[i] * 2.0 + mean[min(i + 1, steps)]) * 0.25 for i in range(steps + 1)]
                    return [[at + way * (m * 0.75 + r * 0.25 + lift + 0.0016 * math.cos(-1.0 + 2.0 * j / across)) for j, (at, way, r) in enumerate(row)] for row, m in zip(rows, mean)]
                laid, dense = strip(5, 2), strip(12, 8)
                heart = Vector((side * 0.24, ARM.y, ARM.z))
                made, fine = W.outward(W.grid("strip", laid), heart), W.outward(W.grid("strip_f", dense), heart)
                C.mark_from(fine, [row[0] for row in dense] + dense[-1][1:-1] + [row[-1] for row in reversed(dense)])
                G._weights_from(made, f.bodice)
                d.add(made, None, tan, fine=fine)
                tip, before = dense[-1][4], dense[-3][4]
                out = Vector((0.0, tip.y - ARM.y, tip.z - ARM.z)).normalized()
                head = W.turned("tip", [(-0.001, 0.0092), (0.0016, 0.0094), (0.0038, 0.0068), (0.0052, 0.002)], 9, before.lerp(tip, 0.35), out.to_track_quat('Z', 'Y').to_matrix().to_4x4())
                G._weights_from(head, f.bodice)
                d.add(head, None, bronze, light=26)
    d.part = None
    # The strips over the thighs: a short row over a long one.
    strips = 5
    for deep, off in ((25, 0.007), (13, 0.0135)):
        for key, laid, share in skirted(f, deep, off, dag=0.017, teeth=strips):
            light = C.every(laid, 3, 2)
            dense, coarse = C.two_faced(key + "_strips_f", finer(laid, 1, 2), 0.004, 1), C.two_faced(key + "_strips", light, 0.004, 1)
            places = C.spots(finer(laid, 1, 2))
            wide, long = sum((b - a).length for a, b in zip(laid[-1], laid[-1][1:])) / strips, sum((b[0] - a[0]).length for a, b in zip(laid, laid[1:]))
            C.mark(dense[0], [min(min(u * strips % 1.0, 1.0 - u * strips % 1.0) * wide, (1.0 - v) * long) for u, v in places], [v * long for _u, v in places])
            for made, fine, surface in zip(coarse, dense, (tan, under, tan)):
                if made is coarse[2]:
                    G._weights_from(made, coarse[0])
                else:
                    C.hang(made, [(u, v * share) for u, v in C.spots(light)], f.ropes[key], f.COLUMNS, f.STOPS, C._hips)
                d.add(made, None, surface, fine=fine)
            tips = []
            for k in range(strips):
                at, out = on_sheet(laid, (k + 0.5) / strips, 1.0 - 0.021 / long)
                tips.append(W.turned("tip", [(-0.001, 0.0105), (0.0016, 0.0108), (0.004, 0.0078), (0.0056, 0.0024)], 10, at, out.to_track_quat('Z', 'Y').to_matrix().to_4x4()))
            d.detail(P.join(tips, "tips"), bronze)
    return d


# --- Full plate -------------------------------------------------------------------------------------------------------

def plate_piece(f, name="Plate"):
    """Full plate, blued nearly black and edged with gilt: a keeled breastplate drawn up to a point from the
    waist, a gorget, big shoulders of overlapping lames, plates round the upper arms and elbows, and lames
    and tassets over the hips."""
    d = C.Piece(name, f.rig, 2048, reach=0.01)
    blue, deep_ = beaten_metal("plate", (0.052, 0.058, 0.074), bright=0.65, rough=0.27, rust=0.1), beaten_metal("plate_deep", (0.036, 0.041, 0.054), bright=0.65, rough=0.3, rust=0.12)
    gilt, dark = beaten_metal("plate_gilt", (0.215, 0.124, 0.04), rough=0.3, rust=0.05), C.saddle("plate_strap", (0.022, 0.0135, 0.0095), sewn=0)
    body = trunk(f)
    keel = lambda s, arc, wide=5.5: math.exp(-(s * arc / wide) ** 2)
    arms = [(0.0, 95.0), (0.5, 93.5), (0.6, 85.0), (0.7, 70.0), (0.82, 56.0), (0.92, 49.0), (1.0, 45.0)]
    swell = lambda s, z: 0.017 * math.exp(-((z - 1.29) / 0.085) ** 2) * math.cos(s * 1.3) - 0.004 * smooth(1.16, 1.09, z)
    front = lambda rows, columns: beaten(body, lambda s: 1.066, lambda s: 1.45 + 0.02 * abs(s) ** 2.0, lambda t: table(t, arms),
                                         lambda s, t, z: 0.0115 + swell(s, z) + 0.0085 * keel(s, table(t, arms)) * smooth(1.08, 1.2, z), rows, columns)
    behind = [(0.0, 89.0), (0.48, 87.0), (0.6, 77.0), (0.74, 62.0), (0.86, 53.0), (1.0, 46.0)]
    back = lambda rows, columns: beaten(body, lambda s: 1.066, lambda s: 1.5 - 0.012 * abs(s) ** 2.0, lambda t: table(t, behind),
                                        lambda s, t, z: 0.0095 + 0.0055 * math.exp(-((z - 1.36) / 0.06) ** 2) * math.exp(-((abs(s) - 0.5) / 0.28) ** 2) - 0.003 * smooth(1.16, 1.09, z) - 0.003 * keel(s, table(t, behind), 7.0), rows, columns, turn=180.0)
    # Over their lower halves a second plate each, up to a point in the middle.
    peak = lambda s: 1.165 + 0.15 * max(1.0 - abs(s), 0.0) ** 1.25
    low_front = lambda rows, columns: beaten(body, lambda s: 1.064, peak, lambda t: 93.0 * (1.0 - 0.02 * t),
                                             lambda s, t, z: 0.0158 + swell(s, z) + 0.0085 * keel(s, 93.0) * smooth(1.08, 1.2, z), rows, columns)
    low_back = lambda rows, columns: beaten(body, lambda s: 1.064, lambda s: 1.14 + 0.1 * max(1.0 - abs(s), 0.0) ** 1.25, lambda t: 87.0, lambda s, t, z: 0.0128 - 0.003 * smooth(1.16, 1.09, z), rows, columns, turn=180.0)
    for part, make, size, surface, light, whole in (("breast", front, (22, 34), blue, 760, True), ("back", back, (22, 34), blue, 600, True), ("plackart", low_front, (8, 34), deep_, 360, False), ("culet", low_back, (6, 30), deep_, 240, False)):
        laid = make(*size)
        made, dense = W.outward(W.grid(part, laid), MIDDLE, axis=True), W.outward(W.grid(part + "_f", make(size[0] * 3, 120)), MIDDLE, axis=True)
        G._weights_from(made, f.bodice)
        d.add(made, None, surface, light=light, fine=dense)
        if whole:
            bound(d, f, [edge_of(laid)[:-1]], gilt, 0.0042, light=310)
        else:
            edge = W.tube("edge", laid[-1], 0.0042, 5)
            G._weights_from(edge, f.bodice)
            d.add(edge, None, gilt, light=170)
    # The gorget: a collar of its own over two broad lames.
    tree = C.tree_of(f.bodice)
    neck = lambda p: {"spine_03": 0.6 * smooth(1.6, 1.5, p.z), "neck_01": 1.0 - 0.6 * smooth(1.6, 1.5, p.z)}
    center = Vector((0.0, 0.03, 0.0))
    high = standing(f, 0.05, 0.015, 0.006, columns=40, steps=5, lean=0.004)
    d.add(W.outward(W.grid("gorget", high), center, axis=True), neck, blue, light=280, fine=W.outward(W.grid("gorget_f", standing(f, 0.05, 0.015, 0.006, columns=120, steps=14, lean=0.004)), center, axis=True))
    d.add(W.tube("gorget_edge", high[-1][:-1], 0.0046, 5, closed=True), neck, gilt, light=220)
    plates = C.tree_of(f.bodice, W.outward(W.grid("solid", front(22, 34)), MIDDLE, axis=True), W.outward(W.grid("solid", back(22, 34)), MIDDLE, axis=True))
    ring_ = high[1][:-1]
    laid = []
    for t in (0.0, 0.3, 0.65, 1.0):
        row = []
        for k, p in enumerate(ring_):
            way = Vector((p.x, p.y - 0.034, 0.0)).normalized()
            wide = 0.046 + 0.014 * max(-way.y, 0.0) + 0.006 * max(way.y, 0.0)
            spot = p + way * wide * t
            hit = plates.ray_cast(Vector((spot.x, spot.y, p.z + 0.08)), Vector((0.0, 0.0, -1.0)))[0]
            row.append(Vector((spot.x, spot.y, max(hit.z if hit else 0.0, p.z - wide * t * 1.5))) if t else p.copy())
        for _round in range(3):
            row = [(row[k - 1] + row[k] * 2.0 + row[(k + 1) % len(row)]) * 0.25 for k in range(len(row))]
            # Clear of the band and the brooch at the tunic's neck.
            for p in row if t else ():
                hit, normal, _index, _distance = plates.find_nearest(p)
                p += normal * max(0.0088 + room(f, hit) - (p - hit).dot(normal), 0.0)
        laid.append(row)
    lower = W.outward(W.grid("gorget_low", laid, closed=True), Vector((0.0, 0.03, 1.3)))
    G._weights_from(lower, f.bodice)
    d.add(lower, None, deep_, light=300, round=1)
    bound(d, f, [laid[-1]], gilt, 0.0044, light=220)
    for side, end in SIDES:
        great_shoulder(d, side, end, blue, deep_, gilt)
        arm_plates(d, f, side, end, tree, blue, deep_, gilt, dark)
    # Lames round the hips and a tasset over each thigh.
    for key, laid, share in skirted(f, 30, 0.0, 0.0):
        front_ = key.startswith("front")
        deep = lambda i: i / 30.0
        parts = [("fauld", 0.0, 1.0, lambda u, k=k: deep(2.4 + 2.9 * k), lambda u, k=k: deep(6.4 + 2.9 * k + (0.9 * (1.0 - u) if front_ else 0.9 * u)), 0.0065 + 0.0032 * (2 - k), deep_ if k % 2 else blue) for k in range(3)]
        if front_:
            parts.append(("tasset", 0.04, 0.9, lambda u: deep(9.5), lambda u: deep(28.5 - 5.0 * abs(2.0 * u - 1.0) ** 2.6), 0.0065, blue))
        else:
            parts.append(("tasset", 0.06, 0.94, lambda u: deep(9.5), lambda u: deep(19.0 - 3.0 * abs(2.0 * u - 1.0) ** 2.6), 0.0065, blue))
        for part, first, last, top, foot, off, surface in reversed(parts):
            def shaped(rows, columns):
                made = []
                for i in range(rows + 1):
                    t, row = i / rows, []
                    for j in range(columns + 1):
                        w = j / columns
                        at, out = on_sheet(laid, first + (last - first) * w, top(w) + (foot(w) - top(w)) * t)
                        ridge = 0.0075 * math.exp(-((w - 0.5) / 0.05) ** 2) * smooth(0.0, 0.25, t) if part == "tasset" else 0.0
                        row.append(at + out * (off + 0.0045 * t + ridge + (0.006 * math.cos((w - 0.5) * 2.6) if part == "tasset" else 0.0)))
                    made.append(row)
                return made
            size = (5, 10) if part == "tasset" else (2, 7)
            rows = shaped(*size)
            middle = Vector((0.0, MIDDLE.y, 0.9))
            made, dense = W.outward(W.grid(part, rows), middle, axis=True), W.outward(W.grid(part + "_f", shaped(size[0] * 4, 40)), middle, axis=True)
            d.add(hung(f, key, made), None, surface, fine=dense, split=not front_)
            line = [row[0] for row in rows] + rows[-1][1:] + [row[-1] for row in rows[-2::-1]] if part == "tasset" else rows[-1]
            d.add(hung(f, key, W.tube("edge", line, 0.004, 3)), None, gilt, split=not front_)
            if part == "tasset":
                for w in (0.22, 0.78):
                    at, out = on_sheet(laid, first + (last - first) * w, deep(12.0))
                    d.detail(W.stud(at + out * (off + 0.009), out, 0.0062), gilt)
    return d


def great_shoulder(d, side, end, steel, deep_, gilt):
    """A shoulder of plate: a broad cap winged out before and behind, over four lames down the arm, all edged
    with gilt."""
    joint = d.at("upperarm_" + end)
    d.part = "Shoulders"

    def arch(profile, spread_, share, surface, wide=18, wing=0.0, light=None):
        weights = {"clavicle_" + end: 1.0 - share, "upperarm_" + end: share}

        def rows(steps, turns):
            laid = []
            for i in range(steps + 1):
                t = i / steps
                x, r = (table(t, [(k / (len(profile) - 1), p[axis]) for k, p in enumerate(profile)]) for axis in (0, 1))
                row = []
                for j in range(turns + 1):
                    b = math.radians(-spread_ + 2.0 * spread_ * j / turns)
                    ridge = 0.0065 * math.exp(-(b / 0.13) ** 2) * smooth(0.0, 0.35, t)
                    out = r + ridge + wing * abs(math.sin(b)) ** 3
                    row.append(joint + Vector((side * (x + 0.012 * t * math.exp(-(b / 0.4) ** 2)), math.sin(b) * out, math.cos(b) * out + 0.008)))
                laid.append(row)
            return laid
        steps = max(len(profile), 3)
        laid, heart = rows(steps, wide), joint + Vector((side * (profile[0][0] + profile[-1][0]) * 0.5, 0.0, -0.05))
        d.add(W.outward(W.grid("lame", laid), heart), lambda p: weights, surface, light=light, fine=W.outward(W.grid("lame_f", rows(steps * 4, 72)), heart))
        d.add(W.tube("edge", [row[0] for row in laid] + laid[-1][1:] + [row[-1] for row in laid[-2::-1]], 0.0046, 5), lambda p: weights, gilt, light=130 if light else 200)
        return laid
    cap = arch([(-0.092, 0.082), (-0.072, 0.104), (-0.04, 0.123), (0.0, 0.1335), (0.034, 0.137)], 96.0, 0.42, steel, wing=0.012)
    d.add(W.tube("edge", cap[0], 0.0042, 5), lambda p: {"clavicle_" + end: 0.58, "upperarm_" + end: 0.42}, gilt, light=90)
    for k, (first, r, spread_, share) in enumerate(((0.012, 0.13, 92.0, 0.6), (0.046, 0.1235, 88.0, 0.74), (0.08, 0.1165, 84.0, 0.87), (0.112, 0.109, 82.0, 1.0))):
        arch([(first, r - 0.004), (first + 0.024, r + 0.0005), (first + 0.05, r + 0.0015)], spread_, share, deep_ if k % 2 == 0 else steel, wide=14, light=90)
    for b in (-1.0, 0.0, 1.0):
        out = Vector((0.0, math.sin(b), math.cos(b)))
        d.add(W.turned("boss", [(-0.002, 0.0138), (0.0024, 0.0138), (0.007, 0.0085), (0.0098, 0.002)], 7, joint + Vector((side * -0.052, 0.0, 0.008)) + out * (0.12 + (0.006 if b == 0.0 else 0.008 * abs(math.sin(b)) ** 3)), out.to_track_quat('Z', 'Y').to_matrix().to_4x4()),
              lambda p: {"clavicle_" + end: 0.58, "upperarm_" + end: 0.42}, gilt)
    d.part = None


def arm_plates(d, f, side, end, tree, steel, deep_, gilt, dark):
    """A plate round the upper arm, below the shoulder's lames, and a cop on the elbow."""
    def reach(x, b):
        at, way = Vector((side * x, ARM.y, ARM.z)), Vector((0.0, math.sin(b), math.cos(b)))
        return at, way, G._outer_radius(tree, at, way, 0.16) or 0.05

    def sleeve(xs, low, high, lift, bulge=0.0, turns=18, shut=False):
        rows = []
        for i, x in enumerate(xs):
            t = i / (len(xs) - 1)
            ring_ = [reach(x, math.radians(low + (high - low) * j / turns)) for j in range(turns + (0 if shut else 1))]
            mean = sum(r for _at, _way, r in ring_) / len(ring_)
            rows.append([at + way * (max(r, mean) * 0.4 + mean * 0.6 + lift + bulge * math.sin(math.pi * t) ** 0.8 * (0.5 + 0.5 * math.cos(math.radians(low + (high - low) * j / turns - 90.0)))) for j, (at, way, r) in enumerate(ring_)])
        return rows
    heart = Vector((side * 0.36, ARM.y, ARM.z))
    xs = lambda a, b, n: [a + (b - a) * k / n for k in range(n + 1)]
    laid = sleeve(xs(0.292, 0.398, 4), 0.0, 360.0, 0.0085, 0.003, 16, True)
    made, dense = W.outward(W.grid("rerebrace", laid, closed=True), heart), W.outward(W.grid("rerebrace_f", sleeve(xs(0.292, 0.398, 14), 0.0, 360.0, 0.0085, 0.003, 64, True), closed=True), heart)
    d.add(made, "upperarm_" + end, steel, fine=dense)
    for row in (laid[0], laid[-1]):
        d.add(W.tube("edge", row, 0.004, 4, closed=True), "upperarm_" + end, gilt, light=90)
    # The elbow's on the side away from the front.
    bend = {"upperarm_" + end: 0.5, "lowerarm_" + end: 0.5}
    laid = sleeve(xs(0.402, 0.468, 6), -28.0, 208.0, 0.0085, 0.019, 14)
    heart = Vector((side * 0.436, ARM.y, ARM.z))
    d.add(W.outward(W.grid("couter", laid), heart), lambda p: bend, deep_, fine=W.outward(W.grid("couter_f", sleeve(xs(0.402, 0.468, 18), -28.0, 208.0, 0.0085, 0.019, 56)), heart))
    d.add(W.tube("edge", edge_of(laid)[:-1], 0.0038, 4, closed=True), lambda p: bend, gilt, light=130)


# --- The furs -----------------------------------------------------------------------------------------------------------

def torso_piece(f, name="Torso"):
    """His bare trunk and arms, for what leaves them uncovered."""
    d = C.Piece(name, f.rig, 1024)
    flesh = C._copy(f.body, "torso")
    # The head's mesh brings his neck, and his hands (see hero_coat.head_piece()).
    G._delete_faces(flesh, lambda at, normal, face: at.z < 1.0 or abs(at.x) > 0.635 or (abs(at.x) < 0.12 and (at.z > 1.535 or at.z > 1.445 and math.hypot(at.x, at.y - 0.026) < 0.08)))
    d.add(flesh, None, C.skin("torso_skin"), light=4200)
    return d


def furs_piece(f, name="Furs"):
    """A northerner's furs: a goat's pelt for a vest, open over his bare chest, two straps crossed under an iron
    boss, and a kilt of hide with fur over the hips."""
    d = F.Furred(name, f.rig, 2048, reach=0.01)
    hide, strap_ = C.saddle("fur_hide", (0.036, 0.0205, 0.0125), sewn=0, rough=0.72, mud=(0.5, 0.72, C.MUD)), C.saddle("fur_strap", (0.05, 0.026, 0.0145), sewn=0.005, rough=0.5)
    roots = C.saddle("fur_roots", (0.0135, 0.0098, 0.0068), sewn=0, rough=0.9)
    iron, edge = beaten_metal("fur_iron", (0.075, 0.0735, 0.072), rough=0.42, rust=0.35), beaten_metal("fur_iron_edge", (0.15, 0.148, 0.146), rough=0.36, rust=0.25)
    tree = C.tree_of(f.body)
    opening = lambda z: table(z, [(1.02, 0.062), (1.12, 0.056), (1.25, 0.062), (1.36, 0.074), (1.44, 0.088), (1.5, 0.094)])
    keep = lambda at: 1.0 < at.z and abs(at.x) < 0.212 and not on_neck(at, 0.108) and (at.y > 0.02 or abs(at.x) > opening(at.z))
    vest = C.cut("vest", f.body, keep, voxel=0.0125, rounds=22, gap=0.011, ease=lambda p: -0.003 * smooth(1.16, 1.08, p.z))
    G._weights_from(vest, f.body)
    inside = C._copy(vest, "vest_inside")
    for vertex, normal in zip(inside.data.vertices, [vertex.normal.copy() for vertex in vest.data.vertices]):
        vertex.co -= normal * 0.005
    inside.data.flip_normals()
    d.add(inside, None, hide, light=560)
    down = lambda p, n: (Vector((0.0, 0.0, -1.0)) + Vector((p.x, p.y - MIDDLE.y, 0.0)).normalized() * (0.25 + 0.6 * smooth(1.4, 1.5, p.z))).normalized()
    d.fur(F.coat(vest, "Goat", down, 400, (0.07, 0.1), (0.036, 0.05), (0.004, 0.015), steps=2, apart=0.018, seed=11), vest)
    for border in C.borders(vest):
        if len(border) < 12 or max(p.z for p in border) < 1.06:
            continue
        heart, rows = sum(border, Vector()) / len(border), []
        for k, p in enumerate(border):
            normal = tree.find_nearest(p)[1]
            along = (border[min(k + 1, len(border) - 1)] - border[max(k - 1, 0)]).normalized()
            away = along.cross(normal)
            inward = away if away.dot(p - heart) < 0.0 else -away
            rows.append((p, (inward * 0.55 + Vector((0.0, 0.0, -0.75))).normalized(), normal))
        d.fur(F.fringe(rows, "Goat", (0.042, 0.062), (0.03, 0.042), (0.004, 0.012), 0.017, seed=12, back=0.018), vest)
    d.fur(F.under(C._copy(vest, "vest_under"), "Goat", 620), vest)
    # The straps, from under the vest across his chest, and the boss where they meet.
    for turn in (1, -1):
        points = []
        for k in range(17):
            t = k / 16
            x, z = turn * (-0.115 + 0.23 * t), 1.455 - 0.36 * t
            hit = tree.ray_cast(Vector((x, -0.6, z)), Vector((0.0, 1.0, 0.0)))[0]
            if hit:
                points.append(hit)
        band, path = C.ribbon("strap", tree, points, 0.034, 0.0042, 0.0022 + (0.0 if turn > 0 else 0.003), across=4, rounds=8, stiff=0.3)
        G._weights_from(band, f.body)
        d.add(band, None, strap_)
        for k in (3, 5, 11, 13):
            boss = W.stud(path[k][0] + path[k][1] * (0.0064 + (0.0 if turn > 0 else 0.003)), path[k][1], 0.0055)
            G._weights_from(boss, f.body)
            d.add(boss, None, edge)
    at, normal = tree.ray_cast(Vector((0.0, -0.6, 1.275)), Vector((0.0, 1.0, 0.0)))[:2]
    normal = Vector((0.0, normal.y, normal.z)).normalized()
    turn = normal.to_track_quat('Z', 'Y').to_matrix().to_4x4()
    chest = lambda p: {"spine_03": 0.6, "spine_02": 0.4}
    d.add(W.turned("boss", [(-0.004, 0.044), (0.0015, 0.0455), (0.005, 0.043), (0.0062, 0.036), (0.0085, 0.031), (0.0095, 0.019), (0.0135, 0.0165), (0.02, 0.0095), (0.0225, 0.002)], 26, at + normal * 0.0105, turn), chest, iron, round=1)
    d.add(W.ring("boss_rim", (0.0, 0.0, 0.0), 0.0438, 0.0036, 28, 6, Matrix.Translation(at + normal * 0.0135) @ turn), chest, edge)
    for k in range(8):
        a = math.tau * (k + 0.5) / 8
        d.add(W.stud(at + turn.to_3x3() @ Vector((math.cos(a) * 0.0335, math.sin(a) * 0.0335, 0.0175)), normal, 0.0036), chest, edge)
    # The kilt: hide to the knees, worn ragged, with fur over it to the thighs.
    for key, laid in f.panels.items():
        ropes, whole = f.ropes[key], len(laid) - 1
        deep = 38
        ragged = [[p.copy() for p in row] for row in laid[:deep + 1]]
        columns = len(laid[0]) - 1
        for j in range(columns + 1):
            u = j / columns
            short = 5.0 * abs(noise.noise(Vector((u * 4.0, len(key), ord(key[0]))))) + 3.0 * abs(noise.noise(Vector((u * 11.0, 3.0, ord(key[-1])))))
            for i in range(deep + 1):
                y = i / deep * (deep - short)
                k = min(int(y), whole - 1)
                ragged[i][j] = laid[k][j].lerp(laid[k + 1][j], y - k)
        light = C.every(ragged, 5, 3)
        dense, coarse = C.two_faced(key + "_kilt_f", ragged, 0.005, 1), C.two_faced(key + "_kilt", light, 0.005, 2)
        for made, fine in zip(coarse, dense):
            hung(f, key, made)
            d.add(made, None, hide, fine=fine)
        over_ = [[row[j] + Vector((row[j].x, row[j].y - MIDDLE.y, 0.0)).normalized() * 0.006 for j in range(0, columns + 1, 2)] for row in ragged[4:21:4]]
        pelt = W.outward(W.grid(key + "_pelt", over_), Vector((0.0, MIDDLE.y, 0.9)), axis=True)
        hung(f, key, pelt)
        # Thick fur at the small of his back would show through a cloak.
        d.part = None if key.startswith("front") else "Back"
        straight = lambda p, n: Vector((0.0, 0.0, -1.0)) + Vector((p.x, p.y - MIDDLE.y, 0.0)).normalized() * 0.12
        d.fur(F.coat(pelt, "Goat", straight, 74, (0.085, 0.115), (0.04, 0.056), (0.006, 0.02), steps=2, seed=20 + len(key)), pelt)
        rows = [(p, Vector((0.0, 0.0, -1.0)), Vector((p.x, p.y - MIDDLE.y, 0.0)).normalized()) for p in over_[-1]]
        d.fur(F.fringe(rows, "Goat", (0.06, 0.09), (0.036, 0.05), (0.002, 0.012), 0.018, seed=21, back=0.02), pelt)
        d.add(pelt, None, roots)
        d.part = None
    return d


PIECES = {"Gambeson": gambeson_piece, "Torso": torso_piece, "Furs": furs_piece, "Scalemail": scalemail_piece, "Lamellar": lamellar_piece, "Cuirass": cuirass_piece, "Plate": plate_piece}
