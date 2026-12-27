"""The cloaks he can wear besides the navy one with the wolf's pelt (hero_armor.py): a short black mantle in
two layers, a crimson drape over one shoulder, a grave cloth in rags and a bear's hide.

What hangs down his back is cut from that cloak's sheet and swings on its chains (hero_armor.hang_cape());
what lies round his shoulders is laid there in the pose (hero_coat.mantle()) and follows his arms.
"""
import math
import random

import bpy
from mathutils import Matrix, Vector, noise
from mathutils.kdtree import KDTree

import boss_gear as W
import hero_armor as A
import hero_coat as C
import hero_fur as F
import hero_gear as G

smooth, table = W.smooth, W.table

BLACK, CRIMSON, ASH = (0.0085, 0.0075, 0.0085), (0.105, 0.0065, 0.0075), (0.07, 0.0655, 0.0565)
GILT = ((0.075, 0.041, 0.014), (0.3, 0.186, 0.066))


# --- Helpers ------------------------------------------------------------------------------------------------

def hung(f, rows):
    """A sheet cut from the cloak's: rows of places (u, v) on it (u: 0 his right edge, 1 his left one; v: 0 its
    top, 1 its hem), as points."""
    return [[C.along_sheet(f.cape[0], u, (v,))[0] for u, v in row] for row in rows]


def on_chains(f, obj, places):
    """Hangs a mesh on the cloak's chains, given its points' places on the cloak."""
    if not hasattr(f, "cape_top"):
        laid, held = f.cape
        points = [point for row in laid for point in row]
        near = KDTree(len(points))
        for index, point in enumerate(points):
            near.insert(point, index)
        near.balance()
        f.cape_top = lambda p: held[near.find(p)[1]]
    return C.hang(obj, places, f.ropes["cape"], A.CAPE_COLUMNS, A.CAPE_STOPS, f.cape_top)


def on_him(f):
    """What cloth round his shoulders falls on, in the pose: himself, and the cloak down his back."""
    laid, held = f.cape
    sheet = W.grid("cape_rest", laid)
    for bone in {bone for shares in held for bone in shares}:
        group = sheet.vertex_groups.new(name=bone)
        for index, shares in enumerate(held):
            if shares.get(bone, 0.0) > 0.001:
                group.add([index], shares[bone], 'REPLACE')
    posed = f.pose.shape(sheet, "cape_under")
    posed.vertex_groups.clear()
    bpy.data.objects.remove(sheet)
    return [C.shoulders(f.pose, f.bodice, f.body), posed]


def laid_round(f, name, solids, reach, lengths=12, columns=96, **shape):
    """A cloth laid round his shoulders in the pose, reaching reach(angle) metres out from his neck, on solids:
    the sheet at rest with its weights, where to find a place on it (hero_armor.finder()), and a copy of
    it in the pose for the next one to lie on."""
    sheet, _places, weights = C.mantle(name, f.pose, 0.008, solids, [f.bodice], reach, lengths=lengths, columns=columns, depth=0.0, **shape)
    posed = C._copy(sheet, name + "_posed")
    posed.vertex_groups.clear()
    f.pose.undo(sheet, weights)
    return sheet, A.finder(C.rows_of(sheet, lengths + 1, columns)), posed


def cutting(on, first, last, rows, columns, hem=lambda t: 1.0, top=0.0, lift=0.0):
    """Rows of points cut from a cloth round his shoulders: from first(s) to last(s) degrees (s: 0 at the
    neck, 1 at the hem), hem(t) of the way down it (t: 0 at its first edge, 1 at its last)."""
    laid = []
    for i in range(rows + 1):
        s, row = i / rows, []
        for j in range(columns + 1):
            t = j / columns
            at, out = on(first(s) + (last(s) - first(s)) * t, top + (hem(t) - top) * s)
            row.append(at + out * lift)
        laid.append(row)
    return laid


def rim_of(laid):
    """The border of a sheet but for its top: down its first edge, along the hem and up the last one."""
    return [row[0] for row in laid] + laid[-1][1:] + [row[-1] for row in laid[-2::-1]]


def sewn(d, name, laid, sheet, cloth, lining, thick=0.006, light=None, axis=C.CENTER, border=None):
    """Adds a layer of cloth to a piece, its two faces and its edge, its border marked for braid; sheet is what
    it takes its weights from (or a function giving them to the outer face)."""
    outer, inner, rim = C.two_faced(name, laid, thick, 1, axis=axis)
    C.mark_from(outer, border or rim_of(laid))
    C.mark_from(rim, border or rim_of(laid))
    if callable(sheet):
        sheet(outer)
        sheet = C._copy(outer, name + "_held")
    else:
        G._weights_from(outer, sheet)
    for obj in (inner, rim):
        G._weights_from(obj, sheet)
    d.add(outer, None, cloth, light=light, round=1)
    d.add(inner, None, lining, light=light and light * 0.6)
    d.add(rim, None, cloth)


def cord(points, radius, turns):
    """Two strands twisted round each other along points."""
    frames = W.frames(points)
    strands = []
    for phase in (0.0, math.pi):
        line = []
        for k, (point, a, b) in enumerate(frames):
            turn = phase + math.tau * turns * k / (len(frames) - 1)
            line.append(point + (a * math.cos(turn) + b * math.sin(turn)) * radius * 0.62)
        strands.append(W.tube("strand", line, radius * 0.72, 5))
    return strands


def tassel(d, f, points, cloth, metal, size=1.0):
    """A cord's end hanging along points, with a tassel on it."""
    for strand in cord(points, 0.0042, 5.0):
        G._weights_from(strand, f.bodice)
        d.add(strand, None, cloth, light=90)
    end, down = points[-1], (points[-1] - points[-2]).normalized()
    turn = down.to_track_quat('Z', 'Y').to_matrix().to_4x4()
    knob = W.turned("knob", [(-0.004, 0.003), (0.0, 0.0085), (0.007, 0.0105), (0.0135, 0.008), (0.016, 0.0065)], 12, end, turn)
    skirt = W.turned("skirt", [(0.0155 * size, 0.0068), (0.026 * size, 0.0098), (0.046 * size, 0.0122), (0.05 * size, 0.0118)], 14, end, turn)
    for obj, surface in ((knob, metal), (skirt, cloth)):
        G._weights_from(obj, f.bodice)
        d.add(obj, None, surface)


# --- The mantle ------------------------------------------------------------------------------------------------

def mantle_piece(f, name="Mantle"):
    """A nobleman's short mantle: two layers of black velvet cut into points at the hem, edged with gold braid,
    with a high collar, on a chain between two clasps."""
    d = C.Piece(name, f.rig, 1536)
    velvet, lining = C.broadcloth("mantle", BLACK, worn=(0.026, 0.023, 0.027), braid=GILT, band=(0.0015, 0.0135), thread=0.02, fade=0.4), C.lining_cloth("mantle_lining", A.WINE)
    solids = on_him(f)
    long, on_long, under = laid_round(f, "mantle_long", solids, lambda a: 0.17 + 0.075 * abs(math.sin(a)) ** 1.6 + 0.02 * max(-math.cos(a), 0.0), lengths=14, drop=0.8, seed=2.0, pleats=9.0, gap=0.012)
    short, on_short, over = laid_round(f, "mantle_short", solids + [under], lambda a: 0.1 + 0.035 * abs(math.sin(a)) ** 1.6 + 0.012 * max(-math.cos(a), 0.0), lengths=10, drop=0.8, seed=5.0, pleats=7.0, gap=0.01)

    def points(count, deep):
        # The hem's points: straight-sided, a little round at their tips.
        return lambda t: 1.0 - deep * abs(2.0 * (t * count % 1.0) - 1.0) ** 1.25
    for title, sheet, on, first, count, deep, rows, lift in (("long", long, on_long, (7.0, 13.0), 17, 0.26, 9, 0.001), ("short", short, on_short, (7.0, 14.0), 13, 0.3, 7, 0.003)):
        edge = lambda s, first=first: first[0] + (first[1] - first[0]) * s
        laid = cutting(on, edge, lambda s, edge=edge: 360.0 - edge(s), rows, count * 6, points(count, deep), lift=lift)
        sewn(d, title, laid, sheet, velvet, lining, axis=Vector((0.0, 0.026, 0.0)))
    # The collar stands on the neck of it.
    rows = []
    for t, out in ((0.0, 0.002), (0.35, 0.003), (0.7, 0.008), (1.0, 0.017)):
        row = []
        for j in range(45):
            degrees = 9.0 + 342.0 * j / 44
            a = math.radians(degrees)
            behind = 0.5 - 0.5 * math.cos(a)
            at = on_short(degrees, 0.03)[0]
            row.append(at + Vector((math.sin(a), -math.cos(a), 0.0)) * out + Vector((0.0, 0.0, 0.002 + (0.044 + 0.022 * behind) * t)))
        rows.append(row)
    outer, inner, rim = C.two_faced("collar", rows, 0.006, 1, axis=Vector((0.0, 0.026, 0.0)))
    C.mark_from(outer, rim_of(rows))
    C.mark_from(rim, rim_of(rows))
    for obj, surface in ((outer, velvet), (inner, lining), (rim, velvet)):
        d.add(obj, lambda p: {"spine_03": 0.6, "neck_01": 0.4}, surface, round=1 if obj is outer else 0)
    A.clasped(d, f, on_short(17.0, 0.3), on_short(-17.0, 0.3), 0.011, 0.86, 0.016)
    for obj in (*solids, under, over, long, short):
        bpy.data.objects.remove(obj)
    return d


# --- The drape -------------------------------------------------------------------------------------------------

def drape_piece(f, name="Drape"):
    """A half cloak over the left shoulder: crimson wool with a broad border of gold on black, held by a gold
    cord round his neck and a great brooch."""
    d = C.Piece(name, f.rig, 2048, reach=0.012)
    band = ((0.004, 0.036), (0.0105, 0.0065, 0.0075), (0.3, 0.19, 0.07))
    wool, lining = C.broadcloth("drape", CRIMSON, trim=band, mud=(0.24, 0.6, C.MUD), fade=0.4), C.lining_cloth("drape_lining", (0.017, 0.0105, 0.0115))
    solids = on_him(f)
    # Down his back, longest at its outer edge.
    rows, columns = 26, 18
    inner = lambda s: 0.5 - 0.05 * s
    places = [[(inner(i / rows) + (1.0 - inner(i / rows)) * j / columns, 0.03 + i / rows * (0.6 + 0.34 * (j / columns) ** 0.9)) for j in range(columns + 1)] for i in range(rows + 1)]
    laid = hung(f, places)
    spots = [spot for row in places for spot in row]
    sewn(d, "fall", laid, lambda outer: on_chains(f, outer, spots), wool, lining, 0.007)
    # Round the shoulder, over the top of that.
    left = lambda a: max(math.sin(a), 0.0)
    sheet, on, over = laid_round(f, "drape_round", solids, lambda a: 0.085 + 0.09 * smooth(-0.15, 0.25, math.sin(a)) + 0.085 * left(a) ** 1.4, lengths=14, drop=0.8, seed=8.0, pleats=6.0, gap=0.013)
    hem = lambda t: 1.0 - 0.1 * math.cos(t * math.tau) ** 2 * abs(2.0 * t - 1.0)
    laid = cutting(on, lambda s: 4.0 + 12.0 * s, lambda s: 200.0 - 14.0 * s, 13, 40, hem, lift=0.002)
    sewn(d, "round", laid, sheet, wool, lining, 0.007, axis=Vector((0.06, 0.026, 0.0)))
    # The cord, round the other side of his neck.
    gold, bronze = C.silk("drape_cord", (0.2, 0.118, 0.04)), C.plate("drape_knob", (0.2, 0.118, 0.042), bright=0.9, rust=0.05)
    seat = on(17.0, 0.42)
    for start, low in ((0.36, 0.1), (0.46, 0.2)):
        path = []
        for k in range(25):
            t = k / 24
            at, out = on(15.0 - 178.0 * t, start + (low - start) * math.sin(math.pi * min(t * 1.6, 1.0) * 0.5) + 0.12 * smooth(0.7, 1.0, t))
            path.append(at + out * (0.009 if t > 0.06 else 0.014))
        for strand in cord(path, 0.0058, 26.0):
            G._weights_from(strand, f.bodice)
            d.add(strand, None, gold, light=300)
    for shift, far in ((-0.012, 0.085), (0.012, 0.115)):
        at, out = seat[0] + seat[1] * 0.012 + Vector((shift, 0.0, -0.012)), seat[1]
        tassel(d, f, [at + Vector((shift * 0.6 * t, -0.006 * math.sin(math.pi * t), -far * t)) for t in (0.0, 0.2, 0.4, 0.6, 0.8, 1.0)], gold, bronze)
    A.clasp(d, f, seat[0] + seat[1] * 0.012, seat[1], 1.3)
    for obj in (*solids, over, sheet):
        bpy.data.objects.remove(obj)
    return d


# --- The shroud ------------------------------------------------------------------------------------------------

def shroud_piece(f, name="Shroud"):
    """A dead man's winding sheet worn as a cloak: ashen linen in tatters to his calves, a torn second layer
    round the shoulders and a roll of it about the neck."""
    d = C.Piece(name, f.rig, 2048, reach=0.012)
    linen = C.broadcloth("shroud", ASH, worn=(0.125, 0.118, 0.102), mud=(0.2, 0.85, C.MUD), fade=0.6, weave=0.6, ash=0.12)
    dark = C.broadcloth("shroud_inside", tuple(c * 0.42 for c in ASH), fade=0.25, weave=0.6)
    solids = on_him(f)

    def tatters(title, laid, hem, slits, holes, weigh, light, axis):
        """Both faces of a torn sheet."""
        outer, places = W.torn(title, laid, hem, slits, holes)
        facing = sum(polygon.normal.dot(polygon.center - Vector((axis.x, axis.y, polygon.center.z))) * polygon.area for polygon in outer.data.polygons)
        if facing < 0.0:
            outer.data.flip_normals()
            outer.data.update()
        weigh(outer, places)
        inner = C._copy(outer, title + "_inside")
        for vertex, normal in zip(inner.data.vertices, [v.normal.copy() for v in outer.data.vertices]):
            vertex.co -= normal * 0.0035
        inner.data.flip_normals()
        d.add(outer, None, linen, light=light, round=1)
        d.add(inner, None, dark, light=light * 0.8)
    rag = lambda x, y, seed: noise.noise(Vector((x, y, seed))) + 0.5 * noise.noise(Vector((x * 2.3, y * 2.3, seed + 4.0)))
    rows, columns = 88, 72
    laid = hung(f, [[(0.02 + 0.96 * j / columns, 0.02 + 0.98 * i / rows) for j in range(columns + 1)] for i in range(rows + 1)])
    # Every strand of it hangs a little apart from the next.
    slits = [(0.09, 0.3, 0.02), (0.21, 0.52, 0.035), (0.34, 0.24, 0.018), (0.46, 0.6, 0.04), (0.6, 0.34, 0.02), (0.72, 0.5, 0.03), (0.86, 0.38, 0.03)]
    hem = lambda u: 0.86 + 0.2 * rag(u * 9.0, 2.0, 3.0) + 0.05 * noise.noise(Vector((u * 40.0, 0.0, 1.0)))
    holes = lambda u, v: v > 0.3 and rag(u * 10.0, v * 17.0, 9.0) > 0.98 - 0.42 * v
    tatters("shroud", laid, hem, slits, holes, lambda obj, places: on_chains(f, obj, [(0.02 + 0.96 * u, 0.02 + 0.98 * v) for u, v in places]), 2700, C.CENTER)
    sheet, on, over = laid_round(f, "shroud_round", solids, lambda a: 0.155 + 0.06 * abs(math.sin(a)) ** 1.5 + 0.05 * max(-math.cos(a), 0.0), lengths=14, drop=0.85, seed=12.0, pleats=5.0, gap=0.013)
    laid = cutting(on, lambda s: -8.0 + 14.0 * s, lambda s: 346.0 - 4.0 * s, 26, 132, lift=0.002)
    slits = [(0.12, 0.4, 0.02), (0.3, 0.3, 0.02), (0.42, 0.55, 0.03), (0.63, 0.42, 0.02), (0.8, 0.5, 0.03), (0.93, 0.3, 0.02)]
    hem = lambda u: 0.88 + 0.22 * rag(u * 14.0, 6.0, 5.0) + 0.05 * noise.noise(Vector((u * 60.0, 0.0, 2.0)))
    holes = lambda u, v: 0.3 < v and rag(u * 17.0, v * 5.0, 2.0) > 0.8
    tatters("round", laid, hem, slits, holes, lambda obj, places: G._weights_from(obj, sheet), 2300, Vector((0.0, 0.026, 0.0)))
    # The roll about his neck, and its loose end down the chest.
    for turn, (v, thick, lift, phase) in enumerate(((0.13, 0.026, 0.014, 0.4), (0.02, 0.022, 0.026, 2.6))):
        around, count = [], 60
        for j in range(count):
            degrees = 360.0 * j / count
            a = math.radians(degrees)
            at, out = on(degrees, v + 0.05 * math.sin(a + phase))
            around.append((at + out * lift + Vector((0.0, 0.0, 0.008 * math.sin(a * 2.0 + phase))), out))
        rings = []
        for j, (at, out) in enumerate(around):
            ahead = (around[(j + 1) % count][0] - around[j - 1][0]).normalized()
            up = ahead.cross(out).normalized()
            ring = []
            for k in range(18):
                b = math.tau * k / 18
                # Its folds wind round it.
                fold = 0.16 * math.sin(b * 3.0 + j / count * math.tau * 4.0 + 1.5 * noise.noise(Vector((j * 0.12, 1.0, turn)))) + 0.09 * math.sin(b * 7.0 - j / count * math.tau * 6.0)
                r = thick * (1.0 + fold + 0.18 * noise.noise(Vector((math.sin(math.tau * j / count) * 2.0, math.cos(math.tau * j / count) * 2.0, turn + 5.0))))
                ring.append(at + out * math.cos(b) * r * 0.85 + up * math.sin(b) * r * 1.1)
            rings.append(ring)
        rings.append(rings[0])
        roll = W.loft("roll", rings, False, 80.0)
        G._weights_from(roll, sheet)
        d.add(roll, None, linen, light=620, round=1)
    start = on(24.0, 0.12)
    rows, columns = 30, 14
    tail = []
    under = C.tree_of(f.bodice)
    for i in range(rows + 1):
        s, row = i / rows, []
        wide = table(s, [(0.0, 0.028), (0.25, 0.05), (1.0, 0.066)])
        for j in range(columns + 1):
            x = -1.0 + 2.0 * j / columns
            spot = Vector((start[0].x + 0.012 * s + x * wide, start[0].y, start[0].z - 0.31 * s))
            hit = under.ray_cast(Vector((spot.x, -0.6, spot.z)), Vector((0.0, 1.0, 0.0)))[0]
            front = (hit.y if hit else -0.1) - 0.026
            row.append(Vector((spot.x, min(front, start[0].y - 0.02) if s < 0.12 else front, spot.z)) + Vector((0.0, -0.007 * math.cos(x * 7.0 + 2.0 * s) - 0.012 * (1.0 - s) ** 2, 0.0)))
        tail.append(row)
    for _round in range(4):
        tail = [[(tail[max(i - 1, 0)][j] + tail[i][j] * 2.0 + tail[min(i + 1, rows)][j]) / 4.0 for j in range(columns + 1)] for i in range(rows + 1)]
    tatters("tail", tail, lambda u: 0.84 + 0.26 * rag(u * 5.0, 1.0, 7.0), [(0.36, 0.5, 0.012), (0.7, 0.3, 0.01)], lambda u, v: v > 0.4 and rag(u * 4.0, v * 8.0, 6.0) > 0.75, lambda obj, places: G._weights_from(obj, f.bodice), 260, Vector((0.0, 0.1, 0.0)))
    for obj in (*solids, over, sheet):
        bpy.data.objects.remove(obj)
    return d


# --- The bearskin ----------------------------------------------------------------------------------------------

def bearskin_piece(f, name="Bearskin"):
    """A brown bear's whole hide: its fur over his shoulders and down his back to the knees, its hind legs
    hanging at the hem and its forelegs, claws and all, tied across his chest."""
    d = F.Furred(name, f.rig, 1024, reach=0.01)
    hide = C.saddle("bear_hide", (0.075, 0.047, 0.029), sewn=0, rough=0.75)
    horn, thong, metal = C.saddle("bear_claw", (0.15, 0.115, 0.075), sewn=0, rough=0.35, worn=0.4), C.saddle("bear_thong", (0.03, 0.0175, 0.011), sewn=0), C.plate("bear_ring", (0.2, 0.118, 0.042), rust=0.08)
    solids = on_him(f)
    rng = random.Random(4)
    # Down the back.
    rows, columns = 20, 18
    reach = lambda u: 0.6 + 0.15 * (math.exp(-((u - 0.12) / 0.1) ** 2) + math.exp(-((u - 0.88) / 0.1) ** 2)) + 0.05 * math.exp(-((u - 0.5) / 0.07) ** 2) + 0.02 * noise.noise(Vector((u * 7.0, 0.0, 3.0)))
    places = [[(j / columns, 0.02 + (reach(j / columns) - 0.02) * i / rows) for j in range(columns + 1)] for i in range(rows + 1)]
    laid = hung(f, places)
    spots = [spot for row in places for spot in row]
    outer, inner, rim = C.two_faced("bear", laid, 0.009, 1)
    on_chains(f, outer, spots)
    held = C._copy(outer, "bear_held")
    for obj in (inner, rim):
        G._weights_from(obj, held)
        d.add(obj, None, hide)
    down = lambda p, n: Vector((0.0, 0.0, -1.0))
    d.fur(F.coat(held, "Bear", down, 330, (0.085, 0.125), (0.045, 0.062), (0.012, 0.03), apart=0.022, seed=5, free=0.02), held)
    border = []
    for (a, b), way in zip(zip(rim_of(laid), rim_of(laid)[1:] + rim_of(laid)[-1:]), range(10 ** 6)):
        near = min(range(len(held.data.vertices)), key=lambda k: (held.data.vertices[k].co - a).length_squared)
        out = held.data.vertices[near].normal.copy()
        side = Vector((1.0 if way >= rows + columns else -1.0, 0.0, 0.0)) if way < rows or way > rows + columns else Vector()
        border.append((a, (Vector((0.0, 0.0, -1.0)) + side * 0.7).normalized(), out))
    d.fur(F.fringe(border, "Bear", (0.05, 0.085), (0.038, 0.055), (0.0, 0.016), 0.017, seed=6, back=0.02), held)
    d.fur(F.under(outer, "Bear", 420, "bear_under"), None)
    # Round the shoulders.
    sheet, on, over = laid_round(f, "bear_round", solids, lambda a: 0.135 + 0.06 * abs(math.sin(a)) ** 1.5 + 0.05 * max(-math.cos(a), 0.0), lengths=12, columns=80, drop=0.85, seed=3.0, pleats=4.0, gap=0.016)
    shape = W.outward(W.grid("bear_round_cut", cutting(on, lambda s: 13.0 + 12.0 * s, lambda s: 347.0 - 12.0 * s, 10, 48)), Vector((0.0, 0.026, 1.3)))
    away = lambda p, n: Vector((p.x, p.y - 0.026, 0.0)).normalized() * 0.8 + Vector((0.0, 0.0, -0.75))
    d.fur(F.coat(shape, "Bear", away, 330, (0.075, 0.11), (0.04, 0.056), (0.012, 0.03), apart=0.016, seed=8, free=0.02), sheet)
    neck = []
    for k in range(49):
        degrees = 16.0 + 328.0 * k / 48
        a = math.radians(degrees)
        way = Vector((math.sin(a), -math.cos(a), 0.0))
        nape = smooth(70.0, 150.0, min(degrees, 360.0 - degrees))
        neck.append((on(degrees, 0.02)[0] + way * 0.006, (way * (0.75 - 0.35 * nape) + Vector((0.0, 0.0, 0.35 + 0.75 * nape))).normalized(), (Vector((0.0, 0.0, 1.0)) - way * 0.4).normalized()))
    d.fur(F.fringe(neck, "Bear", (0.05, 0.08), (0.038, 0.052), (-0.004, 0.02), 0.0085, seed=9), sheet)
    d.fur(F.under(shape, "Bear", 420, "bear_round_under"), sheet)
    # The forelegs, over his collarbones and down the chest.
    chest = C.tree_of(f.bodice)
    for side in (1, -1):
        top = on(side * 38.0, 0.35)
        line = [on(side * 62.0, 0.22)[0] + Vector((0.0, 0.0, 0.012)), top[0] + top[1] * 0.012]
        for x, z, lift in ((0.098, 1.385, 0.034), (0.076, 1.31, 0.034), (0.057, 1.235, 0.035), (0.046, 1.18, 0.036)):
            hit = chest.ray_cast(Vector((side * x, -0.6, z)), Vector((0.0, 1.0, 0.0)))[0]
            line.append(Vector((side * x, (hit.y if hit else -0.1) - lift, z)))
        path = W.spline(line, 5)
        size = lambda t: table(t, [(0.0, 0.05), (0.35, 0.043), (0.7, 0.029), (0.84, 0.026), (0.95, 0.036), (1.0, 0.03)])
        steps = len(path) - 1
        leg = W.tube("foreleg", path, [size(k / steps) for k in range(steps + 1)], 12, flat=0.72)
        W.outward(leg, path[steps // 2])
        whole = C._copy(leg, "foreleg_fur")
        along = lambda p, n, path=path: (path[min(min(range(len(path)), key=lambda k: (path[k] - p).length_squared) + 2, len(path) - 1)] - path[max(min(range(len(path)), key=lambda k: (path[k] - p).length_squared) - 1, 0)]).normalized()
        front = lambda p, n: n.y < 0.45 and p.z > 1.176
        d.fur(F.coat(whole, "Bear", along, 96, (0.05, 0.078), (0.03, 0.042), (0.006, 0.02), keep=front, apart=0.014, seed=14 + side, free=0.02), f.bodice)
        d.fur(F.under(leg, "Bear", 180, "foreleg_under"), f.bodice)
        paw, ahead = path[-1], (path[-1] - path[-3]).normalized()
        for k in range(5):
            spread = -1.0 + 0.5 * k
            root = paw + Vector((spread * 0.022, -0.016 + 0.005 * abs(spread), 0.0)) + ahead * (0.004 - 0.006 * abs(spread))
            claw = [root + ahead * long + Vector((spread * 0.006 * long / 0.03, -0.012 * math.sin(math.pi * 0.8 * long / 0.036), 0.0)) for long in (0.0, 0.012, 0.024, 0.036)]
            tip = W.tube("claw", claw, [0.0052, 0.0047, 0.0032, 0.0006], 6)
            G._weights_from(tip, f.bodice)
            d.add(tip, None, horn)
    # What ties them.
    ends = []
    for side in (1, -1):
        hit = chest.ray_cast(Vector((side * 0.066, -0.6, 1.275)), Vector((0.0, 1.0, 0.0)))[0]
        ends.append(Vector((side * 0.066, hit.y - 0.062, 1.275)))
    for shift in (-0.007, 0.007):
        line = [ends[0].lerp(ends[1], t) + Vector((0.0, -0.006 * math.sin(math.pi * t), shift - 0.008 * math.sin(math.pi * t))) for t in [k / 8 for k in range(9)]]
        tie = W.tube("tie", line, 0.0042, 6)
        G._weights_from(tie, f.bodice)
        d.add(tie, None, thong)
    middle = ends[0].lerp(ends[1], 0.5) + Vector((0.0, -0.007, -0.008))
    ring = W.ring("ring", (0.0, 0.0, 0.0), 0.0165, 0.0036, 18, 6, Matrix.Translation(middle) @ Vector((0.0, -1.0, 0.12)).to_track_quat('Z', 'Y').to_matrix().to_4x4())
    G._weights_from(ring, f.bodice)
    d.add(ring, None, metal)
    for obj in (*solids, over):
        bpy.data.objects.remove(obj)
    return d


PIECES = {"Mantle": mantle_piece, "Drape": drape_piece, "Shroud": shroud_piece, "Bearskin": bearskin_piece}
