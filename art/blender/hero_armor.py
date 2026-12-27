"""The gear that changes the hero's look: what goes over or in place of his tunic (hero_coat.py).

The navy tunic and the red sash stay under every chest armor, so he's himself in all of them: a heavy
navy cloak with a wolf's pelt on its shoulders (what he starts in), a riveted leather brigandine, a mail
shirt, both with steel shoulders, or a longer, embroidered robe. Only without any does he stand in his
linen shirt. Helmets sit on the head they were made for, and boots, greaves and sabatons are built round
his legs. Every builder takes the fitting and returns a Piece, as in hero_coat.py.
"""
import math
import random

import bmesh
import bpy
from mathutils import Matrix, Vector, noise

import boss_gear as W
import hero_coat as C
import hero_gear as G
import hero_hair as T
import painted as P

smooth, table = W.smooth, W.table

DEEP = (0.0047, 0.0082, 0.025)
# The robe's red, darker and colder than the sash's.
ROBE = (0.034, 0.0042, 0.0078)
LINEN, WINE = C.LINEN, C.WINE
# The pelt on the cloak: a gray wolf's.
PELT = ((0.0085, 0.0078, 0.0072), (0.033, 0.0295, 0.026), (0.088, 0.079, 0.068), (0.13, 0.12, 0.105))


# --- Helpers ------------------------------------------------------------------------------------------------

def flat(obj, places, turns, rows, closed=False):
    """Gives a sheet the flat coordinates mail needs (boss_gear.mail()) from its points' places on it: turns
    rings across it, rows down it."""
    layers = obj.data.uv_layers
    while layers:
        layers.remove(layers[0])
    layer = layers.new(name="scan")
    for polygon in obj.data.polygons:
        most = max(places[index][0] for index in polygon.vertices)
        for loop, index in zip(polygon.loop_indices, polygon.vertices):
            u, v = places[index]
            if closed and most - u > 0.5:
                u += 1.0
            layer.data[loop].uv = (u * turns, v * rows)
    return obj


def taut(heights, radii):
    """A column of cloth stretched over a shape: straight across its hollows."""
    hull = []
    for point in zip(heights, radii):
        while len(hull) >= 2 and (hull[-1][1] - hull[-2][1]) * (point[0] - hull[-2][0]) <= (point[1] - hull[-2][1]) * (hull[-1][0] - hull[-2][0]):
            hull.pop()
        hull.append(point)
    made = []
    for z in heights:
        k = max(index for index in range(len(hull)) if hull[index][0] <= z + 1e-9)
        if k == len(hull) - 1:
            made.append(hull[k][1])
            continue
        (z0, r0), (z1, r1) = hull[k], hull[k + 1]
        made.append(r0 + (r1 - r0) * (z - z0) / (z1 - z0))
    return made


def leg_axis(side, z):
    return Vector((side * 0.091, table(z, [(0.086, 0.082), (0.3, 0.07), (0.54, 0.045), (0.9, 0.036)]), z))


def legs(f, side, high=0.475, wrinkle=0.012, gap=0.009):
    """A boot over one leg (made once): (its shaft and foot, its sole)."""
    if not hasattr(f, "booted"):
        f.booted = {}
    key = (side, high, wrinkle, gap)
    if key not in f.booted:
        f.booted[key] = C.boot(f.body, side, high, gap, wrinkle, seed=3.0 + side)
    return tuple(C._copy(obj, obj.name + "_copy") for obj in f.booted[key])


def one_leg(f, side):
    """The trousers' leg on one side."""
    made = C._copy(f.trousers, "one_leg")
    G._delete_faces(made, lambda at, normal, face: at.x * side < 0.004)
    return made


def shell(tree, side, low, high, arc, lift, rows=14, columns=24, ridge=0.006, flare=0.006, cusp=0.0, turn=0.0):
    """A plate round a leg from low to high, arc degrees to each side of its front, lift off what's under it
    (tree): ridged down the shin, turned out at its ends, its top drawn up to a point by cusp."""
    radii = []
    for i in range(rows + 1):
        z = low + (high - low) * i / rows
        radii.append([G._outer_radius(tree, leg_axis(side, z), Vector((math.sin(a), -math.cos(a), 0.0)), 0.2) or 0.055
                      for a in [math.radians(turn - arc + 2.0 * arc * j / columns) for j in range(columns + 1)]])
    even = radii
    for _round in range(5):
        even = [[(even[max(i - 1, 0)][j] + even[min(i + 1, rows)][j] + even[i][max(j - 1, 0)] + even[i][min(j + 1, columns)] + even[i][j] * 2.0) / 6.0
                 for j in range(columns + 1)] for i in range(rows + 1)]
        even = [[max(a, b - 0.002) for a, b in zip(row, raw)] for row, raw in zip(even, radii)]
    laid = []
    for i in range(rows + 1):
        t = i / rows
        row = []
        for j in range(columns + 1):
            angle = math.radians(turn - arc + 2.0 * arc * j / columns)
            keel = math.exp(-((angle - math.radians(turn)) / 0.2) ** 2)
            z = low + (high + cusp * keel - low) * t
            out = even[i][j] + lift + ridge * keel + flare * (smooth(0.86, 1.0, t) + 0.7 * smooth(0.12, 0.0, t))
            row.append(leg_axis(side, z) + Vector((math.sin(angle), -math.cos(angle), 0.0)) * out)
        laid.append(row)
    return laid


def plated(d, name, laid, surface, rim, weights, middle, light=None, thick=0.0022, edges=("top", "bottom")):
    """A steel sheet through rows of points, with a little thickness and rolled edges."""
    made = W.outward(W.grid(name, laid), middle)
    G._thicken(made, thick)
    d.add(made, weights, surface, light=light, round=0)
    for edge in edges:
        row = {"top": laid[-1], "bottom": laid[0], "left": [r[0] for r in laid], "right": [r[-1] for r in laid]}[edge]
        d.add(W.tube("rolled", row, 0.0032, 5), weights, rim)
    return made


def rivets(d, points, middle, surface, weights, radius=0.0048):
    for point in points:
        d.add(W.stud(point + (point - middle).normalized() * 0.0015, point - middle, radius), weights, surface)


# --- Chests -----------------------------------------------------------------------------------------------------

def shirt_piece(f, name="Shirt"):
    """A worn linen shirt: a round neck and a slit under it drawn together with a cord, its sleeves tied at
    the wrists, its tail out under the sash."""
    d = C.Piece(name, f.rig, 1024, reach=0.012)
    linen = C.broadcloth("shirt", LINEN, worn=(0.125, 0.105, 0.08), braid=None, fade=0.35, weave=0.26, ash=0.03)
    d.add(C._copy(f.bodice, "shirt_light"), None, linen, light=4600, round=1)
    rows = W.pleat(W.skirt_rows(f.reach_points, 1.07, 0.865, lambda t: 0.006 + 0.02 * t, 0.03, rings=12, sides=84), 0.011, 11, seed=2.0)
    for j, point in enumerate(rows[-1]):
        point.z += 0.014 * math.sin(j / 84 * math.tau * 2.0 + 0.6) + 0.006 * math.sin(j * 0.9)

    def hips(p):
        down = smooth(1.03, 0.87, p.z) * 0.85
        left = smooth(-0.07, 0.07, p.x)
        return {"pelvis": 1.0 - down, "thigh_l": down * left, "thigh_r": down * (1.0 - left)}
    outer = W.outward(W.grid("tail", rows, closed=True), Vector((0.0, 0.03, 0.97)), axis=True)
    inner = C._copy(outer, "tail_inside")
    for vertex in inner.data.vertices:
        out = Vector((vertex.co.x, vertex.co.y - 0.03, 0.0)).normalized()
        vertex.co -= out * 0.004
    inner.data.flip_normals()
    d.add(outer, hips, linen, light=900, round=1)
    d.add(inner, hips, C.lining_cloth("shirt_inside", tuple(c * 0.6 for c in LINEN)), light=260)
    # Its neck and the slit under it, hemmed, and the cord that laces it.
    C.linen_collar(f, d)
    cord = C.saddle("shirt_cord", (0.04, 0.025, 0.016), sewn=0)
    hem = C.broadcloth("shirt_hem", tuple(c * 0.75 for c in LINEN), braid=None, fade=0.2, weave=0.26, ash=0.03)
    tree = C.tree_of(f.bodice)
    neck = C.round_neck(f)
    line = [tree.ray_cast(Vector((0.0, -0.5, neck[0].z - 0.004 - 0.0125 * k)), Vector((0.0, 1.0, 0.0)))[0] for k in range(9)]
    line = [p for p in line if p]
    beside = {side: [p + Vector((side * 0.0085, 0.0, 0.0)) for p in line] for side in (1, -1)}
    for points, width, closed in ((neck, 0.022, True), (beside[1], 0.013, False), (beside[-1], 0.013, False)):
        made, _path = C.ribbon("hem", tree, points, width, 0.003, 0.0012, across=4, closed=closed, rounds=4)
        G._weights_from(made, f.bodice)
        d.add(made, None, hem, round=1)
    up = lambda p, more: p + tree.find_nearest(p)[1] * more
    for turn in (1, -1):
        lace = []
        for k in range(1, len(line), 2):
            side = turn * (1 if k % 4 == 1 else -1)
            lace += [up(beside[side][k], 0.0052), up(line[min(k + 1, len(line) - 1)], 0.0078)]
        made = W.tube("lace", W.spline(lace, 3), 0.0016, 5)
        G._weights_from(made, f.bodice)
        d.add(made, None, cord)
    # Cords round the wrists.
    for side, end in ((1, "l"), (-1, "r")):
        for x in (0.636, 0.643):
            points = []
            for k in range(20):
                a = math.tau * k / 20
                way = Vector((0.0, math.sin(a), math.cos(a)))
                at = Vector((side * (x + 0.002 * math.sin(a * 2.0)), 0.0695, 1.4545))
                points.append(at + way * ((G._outer_radius(tree, at, way, 0.2) or 0.04) + 0.001))
            d.add(W.tube("cord", points, 0.0026, 5, closed=True), "lowerarm_" + end, cord)
    return d


def robe_piece(f, name="Robe"):
    """The robe above the sash: the tunic's cut in deep wine red, with wide sleeves over close navy ones, and a
    stole of navy and gold round the neck and down the chest. The wide sleeves end above the wrists and stand
    clear of whatever he wears there."""
    d = C.Piece(name, f.rig, 2048)
    wool = C.broadcloth("robe", ROBE, braid=C.GOLD, band=(0.003, 0.024), fade=0.35)
    under = C.broadcloth("robe_under", DEEP, braid=C.GOLD, band=(0.002, 0.011), fade=0.3)
    cloth = C._copy(f.bodice, "robe_light")
    sleeves = C._copy(f.bodice, "robe_sleeves")
    G._delete_faces(cloth, lambda at, normal, face: abs(at.x) > 0.46)
    G._delete_faces(sleeves, lambda at, normal, face: abs(at.x) < 0.44)
    C.mark(sleeves, [max(0.664 - abs(v.co.x), 0.0) for v in sleeves.data.vertices], [math.atan2(v.co.z - 1.45, v.co.y - 0.07) * 0.045 for v in sleeves.data.vertices])
    d.add(cloth, None, wool, light=3200, round=1)
    d.add(C.tucked(sleeves), None, under, light=700, round=1)
    lining = C.lining_cloth("robe_lining", tuple(c * 0.45 for c in DEEP))
    tree = C.tree_of(f.bodice)
    for side, end in ((1, "l"), (-1, "r")):
        rows, count, steps = [], 48, 20
        for i in range(steps + 1):
            t = i / steps
            x = 0.33 + 0.27 * t
            base = table(t, [(0.0, 0.004), (0.25, 0.012), (0.42, 0.024), (0.6, 0.044), (0.8, 0.062), (1.0, 0.074)])
            row = []
            for j in range(count):
                a = math.tau * j / count
                way = Vector((0.0, math.sin(a), math.cos(a)))
                at = Vector((side * x, 0.0695, 1.4545))
                under_it = G._outer_radius(tree, at, way, 0.25) or 0.045
                fold = 0.011 * t * (math.sin(a * 7.0 + 2.0 * noise.noise(Vector((t * 1.4, side, math.sin(a))))) + 0.5 * math.sin(a * 13.0 + t * 3.0))
                # Its back edge hangs lower than its front one.
                long = 0.03 * t * math.cos(a - math.pi * 0.75)
                row.append(at + way * (under_it * (1.0 - 0.35 * t) + 0.045 * 0.35 * t + base + fold) + Vector((side * long, 0.0, -0.012 * t)))
            rows.append(row)
        outer = W.outward(W.grid("sleeve", rows, closed=True), Vector((side * 0.5, 0.0695, 1.4545)))
        inner = C._copy(outer, "sleeve_inside")
        for vertex, normal in zip(inner.data.vertices, [v.normal.copy() for v in outer.data.vertices]):
            vertex.co -= normal * 0.005
        inner.data.flip_normals()
        C.mark_from(outer, rows[-1] + rows[-1][:1])
        elbow = lambda p, end=end: {"lowerarm_" + end: smooth(0.385, 0.47, abs(p.x)), "upperarm_" + end: 1.0 - smooth(0.385, 0.47, abs(p.x))}
        d.add(outer, elbow, wool, light=760, round=1)
        d.add(inner, elbow, lining, light=420)
        d.add(W.tube("sleeve_rim", rows[-1], 0.0034, 4, closed=True), elbow, wool)
    # A shirt's linen inside its round neck, which is bound in navy.
    C.linen_collar(f, d)
    bound, _path = C.ribbon("neck", tree, C.round_neck(f), 0.02, 0.0032, 0.0012, across=4, closed=True, rounds=4)
    G._weights_from(bound, f.bodice)
    d.add(bound, None, C.lining_cloth("robe_neck", DEEP), round=1)
    # The stole: from the sash up the chest, round the neck and down again.
    front = [(0.05, 1.135), (0.053, 1.2), (0.06, 1.27), (0.07, 1.34), (0.082, 1.41), (0.092, 1.46)]
    path = []
    for x, z in front:
        path.append(tree.ray_cast(Vector((x, -0.5, z)), Vector((0.0, 1.0, 0.0)))[0] or Vector((x, -0.1, z)))
    back = [(0.098, 0.03, 1.6), (0.088, 0.075, 1.6), (0.055, 0.105, 1.6), (0.0, 0.118, 1.6)]
    for x, y, z in back:
        path.append(tree.ray_cast(Vector((x, y, 1.75)), Vector((0.0, 0.0, -1.0)))[0] or Vector((x, y, 1.48)))
    path = W.spline(path + [Vector((-p.x, p.y, p.z)) for p in path[-2::-1]], 4)
    stole, _line = C.ribbon("stole", tree, path, 0.062, 0.005, 0.0035, across=8, rounds=8)
    G._weights_from(stole, f.bodice)
    d.add(stole, None, C.brocade("stole", (0.0058, 0.0105, 0.031)), light=900, round=1)
    # A high collar.
    rows = []
    for t, out in ((0.0, 0.013), (0.3, 0.006), (0.65, 0.006), (1.0, 0.014)):
        row = []
        for j in range(41):
            a = math.radians(24.0 + 312.0 * j / 40)
            way = Vector((math.sin(a), -math.cos(a), 0.0))
            behind = 0.5 - 0.5 * math.cos(a)
            row.append(Vector((way.x * (0.074 + out), 0.026 + way.y * (0.08 + out), 1.484 + 0.024 * behind + (0.048 + 0.026 * behind) * t)))
        rows.append(row)
    outer, inner, rim = C.two_faced("collar", rows, 0.0055, 1, axis=Vector((0.0, 0.026, 0.0)))
    C.marked(outer, [(u, v) for u, v in C.spots(rows)], 0.44, 0.07, ("hem", "left", "right"))
    for obj, surface in ((outer, wool), (inner, lining), (rim, wool)):
        d.add(obj, lambda p: {"spine_03": 0.55, "neck_01": 0.45}, surface, round=1 if obj is outer else 0)
    return d


ROBE_HEM = 0.17
ROBE_PANELS = {"front": ((4.0, 93.0), (13.0, 92.0)), "back": ((95.0, 179.0), (96.0, 173.0))}


def cut_robe(f):
    """The robe's long panels, fallen."""
    f.robe = {}
    for part, corners in ROBE_PANELS.items():
        for side, end in ((1, "l"), (-1, "r")):
            f.robe[part + "_" + end] = f.fallen_panel(part + "_" + end, side, corners, ROBE_HEM, seed=7.0 + side + (3.0 if part == "back" else 0.0), rows=60, flare=0.15, folds=0.03,
                                                      hem=lambda u: 0.012 * math.sin(u * 9.0))


def robe_skirts_piece(f, name="Robe_Skirts"):
    """The robe below the sash: to the ankles, broadly edged with gold."""
    share = (C.WAIST - C.HEM) / (C.WAIST - ROBE_HEM)
    return C.skirts_piece(f, name, dye=ROBE, inside=DEEP, panels=f.robe, size=2048, band=(0.004, 0.03), braid=C.GOLD, trim=None, borders_=("left", "right", "hem"), mud=(0.12, 0.4, C.MUD), stops=tuple(stop * share for stop in f.STOPS))


def over_panels(f, deep, near=0.006, more=0.007, dag=0.0, teeth=4.0):
    """What's worn over the tunic below the sash: its panels again, deep of their rows long, a little outside
    them, the hem running in teeth points of dag metres. Yields (panel, rows of points, how far down it)."""
    for key, laid in f.panels.items():
        outer, inner, rim = C.two_faced(key + "_under", laid, 0.001, 1)
        normals = [vertex.normal.copy() for vertex in outer.data.vertices]
        for obj in (outer, inner, rim):
            bpy.data.objects.remove(obj)
        columns = len(laid[0])
        rows = [[laid[i][j] + normals[i * columns + j] * (near + more * smooth(0, 8, i)) for j in range(columns)] for i in range(deep + 1)]
        for j, point in enumerate(rows[-1]):
            point.z -= dag * (1.0 - abs((j / (columns - 1) * teeth) % 1.0 - 0.5) * 2.0)
        yield key, rows, deep / (len(laid) - 1)


def mail_piece(f, name="Mail"):
    """A mail shirt over the tunic, split into panels below the sash like it, with steel on both shoulders."""
    d = C.Piece(name, f.rig, 2048)
    mail, rim = W.mail("hauberk", 0.22), C.plate("mail_rim", (0.13, 0.085, 0.04), bright=0.8, rust=0.15)
    pitch = 0.0125
    shirt = C._copy(f.bodice, "mail_light")
    normals = [vertex.normal.copy() for vertex in shirt.data.vertices]
    for vertex, normal in zip(shirt.data.vertices, normals):
        # Close under the sash, loose on the chest.
        vertex.co += normal * (0.0035 + 0.0065 * smooth(1.12, 1.2, vertex.co.z))
    G._delete_faces(shirt, lambda at, normal, face: abs(at.x) > 0.405 or at.z < 1.03)
    W.ringed(shirt, pitch)
    d.add(shirt, None, mail, light=3400, round=1)
    for side, end in ((1, "l"), (-1, "r")):
        tree = C.tree_of(shirt)
        points = []
        for k in range(28):
            a = math.tau * k / 28
            way = Vector((0.0, math.sin(a), math.cos(a)))
            at = Vector((side * 0.402, 0.0695, 1.4545))
            points.append(at + way * ((G._outer_radius(tree, at, way, 0.2) or 0.055) + 0.001))
        d.add(W.tube("mail_hem", points, 0.0042, 5, closed=True), "upperarm_" + end, rim)
    # Its skirt, down to the thigh; its hem runs in points.
    for key, rows, share in over_panels(f, 28, dag=0.016):
        ropes, columns = f.ropes[key], len(rows[0])
        for fine, across, down in ((True, 1, 1), (False, 2, 3)):
            sheet_rows = rows if fine else C.every(rows, down, across)
            sheet = C.two_faced(key + "_mail", sheet_rows, 0.001, 1)
            for obj in sheet[1:]:
                bpy.data.objects.remove(obj)
            places = [(u, v * share) for u, v in C.spots(sheet_rows)]
            flat(sheet[0], C.spots(sheet_rows), round(0.26 / pitch), round(0.33 / pitch))
            if fine:
                dense = sheet[0]
            else:
                C.hang(sheet[0], places, ropes, f.COLUMNS, f.STOPS, C._hips)
                d.add(sheet[0], None, mail, fine=dense)
        hem = W.tube("mail_skirt_hem", rows[-1][::2] + ([rows[-1][-1]] if columns % 2 == 0 else []), 0.0036, 4)
        spots_ = [(min(range(columns), key=lambda j: (rows[-1][j] - v.co).length) / (columns - 1), share) for v in hem.data.vertices]
        C.hang(hem, spots_, ropes, f.COLUMNS, f.STOPS, C._hips)
        d.add(hem, None, rim)
    steel, bright, leather = C.plate("mail_shoulder", (0.15, 0.152, 0.16)), C.plate("mail_shoulder_rim", (0.24, 0.238, 0.235), bright=0.9, rust=0.15), C.saddle("mail_strap", (0.05, 0.028, 0.017), sewn=0.006)
    for side in (1, -1):
        C.pauldron(d, side, steel, bright, leather, radius=0.121, lift=0.01)
    return d


def brigandine_piece(f, name="Brigandine"):
    """Riveted leather over the tunic: small steel plates sewn into a dark hide, their rivets showing in rows,
    strapped shut in front, with steel and leather on both shoulders and leather lames over the thighs."""
    d = C.Piece(name, f.rig, 2048)
    hide = C.saddle("brigandine", (0.05, 0.0275, 0.0165), sewn=0.007, rough=0.5)
    lames, dark = C.saddle("brigandine_lames", (0.043, 0.024, 0.015), sewn=0.006, rough=0.5, gap=0.0022), C.saddle("brigandine_strap", (0.026, 0.0155, 0.011), sewn=0.004)
    rivet, metal = C.plate("rivet", (0.25, 0.243, 0.232), bright=0.9, rust=0.15), C.plate("brigandine_buckle", (0.2, 0.198, 0.2), rust=0.2)
    tree = C.tree_of(f.bodice)
    body = C._copy(f.bodice, "brigandine")
    rows, first, apart = 9, 1.118, 0.04

    def stiffen(bm, world, inverse):
        for _round in range(14):
            bmesh.ops.smooth_vert(bm, verts=bm.verts, factor=0.5, use_axis_x=True, use_axis_y=True, use_axis_z=True)
        bm.normal_update()
        for vertex in bm.verts:
            hit, normal, _index, _distance = tree.find_nearest(vertex.co)
            # Each row of plates stands out a little over the next one down.
            row = ((vertex.co.z - first + apart * 0.5) / apart) % 1.0
            need = 0.0085 + 0.0022 * smooth(0.95, 0.12, row)
            out = (vertex.co - hit).dot(normal)
            if out < need:
                vertex.co += normal * (need - out)
    G._edit(body, stiffen)
    G._delete_faces(body, lambda at, normal, face: abs(at.x) > 0.187 or at.z < 1.045 or (at.z > 1.42 and math.hypot(at.x, at.y - 0.026) < 0.1))
    rims = [row for row in C.borders(body) if len(row) > 12][:4]
    C.mark_from(body, *rims)
    G._weights_from(body, f.bodice)
    worn = C.tree_of(body)
    d.add(body, None, hide, light=2500, round=1)
    for row in rims:
        edge = W.tube("binding", row[:-1:2] if len(row) > 40 else row[:-1], 0.0046, 6, closed=True)
        G._weights_from(edge, f.bodice)
        d.add(edge, None, dark, light=260)
    studs = []
    for k in range(rows):
        z = first + apart * k
        for j in range(36):
            a = math.tau * (j + 0.5 * (k % 2)) / 36
            way = Vector((math.sin(a), -math.cos(a), 0.0))
            hit, normal, _index, _distance = worn.ray_cast(Vector((0.0, 0.028, z)) + way * 0.5, -way, 0.5)
            if hit and (hit - Vector((0.0, 0.028, z))).dot(way) > 0.05:
                studs.append(W.stud(hit, normal if normal.dot(way) > 0.0 else -normal, 0.0052))
    d.detail(P.join(studs, "rivets"), rivet)
    # Shut in front: one side over the other, three straps across.
    line = [worn.ray_cast(Vector((0.022, -0.6, z)), Vector((0.0, 1.0, 0.0)))[0] for z in [1.44 - 0.013 * k for k in range(29)]]
    flap, _path = C.ribbon("flap", worn, [p for p in line if p], 0.034, 0.0036, 0.0008, across=4, rounds=4)
    G._weights_from(flap, f.bodice)
    d.add(flap, None, hide)
    over = C.tree_of(body, flap)
    for z in (1.385, 1.275, 1.165):
        across = [over.ray_cast(Vector((x, -0.6, z)), Vector((0.0, 1.0, 0.0)))[0] for x in [-0.052 + 0.0125 * k for k in range(9)]]
        strap, path = C.ribbon("strap", over, [p for p in across if p], 0.02, 0.0034, 0.0012, across=4, rounds=3)
        G._weights_from(strap, f.bodice)
        d.add(strap, None, dark)
        at, normal = path[2]
        buckle = C.placed(W.buckle((0.0, 0.0, 0.0), 0.024, 0.027), at + normal * 0.004, normal, (1.0, 0.0, 0.0))
        G._weights_from(buckle, f.bodice)
        d.add(buckle, None, metal, light=110)
    # The lames over the thighs: strips of hide, cut apart, a rivet at the head and the foot of each.
    strips = 5
    for key, rows_, share in over_panels(f, 21, near=0.007, more=0.008, dag=0.012, teeth=strips):
        ropes, columns = f.ropes[key], len(rows_[0])
        light = C.every(rows_, 3, 2)
        dense, coarse = C.two_faced(key + "_lames_f", rows_, 0.004, 1), C.two_faced(key + "_lames", light, 0.004, 1)
        wide = sum((b - a).length for a, b in zip(rows_[-1], rows_[-1][1:])) / strips
        long = sum((b[0] - a[0]).length for a, b in zip(rows_, rows_[1:]))
        places = C.spots(rows_)
        C.mark(dense[0], [min(min(u * strips % 1.0, 1.0 - u * strips % 1.0) * wide, (1.0 - v) * long) for u, v in places], [v * long for _u, v in places])
        for made, fine, kind in zip(coarse, dense, (lames, C.lining_cloth("lames_inside", (0.02, 0.013, 0.01)), lames)):
            if made is coarse[2]:
                G._weights_from(made, coarse[0])
            else:
                C.hang(made, [(u, v * share) for u, v in C.spots(light)], ropes, f.COLUMNS, f.STOPS, C._hips)
            d.add(made, None, kind, fine=fine)
        heads = []
        for k in range(strips):
            j = int(round((k + 0.5) / strips * (columns - 1)))
            for i in (5, len(rows_) - 3):
                normal = (rows_[i][min(j + 1, columns - 1)] - rows_[i][j - 1]).cross(rows_[i + 1][j] - rows_[i - 1][j]).normalized()
                out = Vector((rows_[i][j].x, rows_[i][j].y - 0.028, 0.0))
                heads.append(W.stud(rows_[i][j], normal if normal.dot(out) > 0.0 else -normal, 0.0062))
        d.detail(P.join(heads, "lame_rivets"), rivet)
    steel, bright = C.plate("brigandine_shoulder", (0.125, 0.126, 0.132)), C.plate("brigandine_rim", (0.21, 0.208, 0.205), bright=0.9, rust=0.15)
    for side in (1, -1):
        C.pauldron(d, side, steel, bright, dark, radius=0.117, lift=0.01)
    return d


CAPE_STOPS = (0.17, 0.36, 0.56, 0.78, 1.0)
CAPE_COLUMNS = (0.08, 0.36, 0.64, 0.92)


def hang_cape(f):
    """Lays the cloak over his shoulders and down his back in the pose, in deep folds, to below his knees, its
    hem worn ragged, and hangs its chains."""
    columns, rows, long = 52, 54, 1.24
    notches = ((-0.74, 0.07, 0.085), (-0.33, 0.055, 0.06), (0.1, 0.085, 0.115), (0.47, 0.05, 0.05), (0.8, 0.075, 0.09))
    solid = W.dummy([f.pose.shape(obj) for obj in (f.trousers, f.bodice)], 0.014)
    # It hangs outside the sash and the tunic's skirt too.
    loose = [C._copy(winding, "under") for winding in f.sash[0]] + [W.grid("under", laid) for laid in f.panels.values()]
    for obj in loose:
        G._set_weights(obj, lambda position: {"pelvis": 1.0})
    posed = [f.pose.shape(obj) for obj in loose]
    tree = C.tree_of(solid, *posed)
    neck = f.pose.heads["neck_01"]
    lines, clear = [], 0.02
    for j in range(columns + 1):
        u = 2.0 * j / columns - 1.0
        way = Vector((u * 1.1, 1.0, 0.0)).normalized()
        at = Vector((neck.x + u * 0.175, neck.y + 0.012 + 0.045 * math.cos(u * 1.3), 1.6))
        height = lambda p: (tree.ray_cast(Vector((p.x, p.y, 1.95)), Vector((0.0, 0.0, -1.0)))[0] or Vector((0.0, 0.0, -1.0))).z
        at.z = height(at) + clear
        line = [at.copy()]
        # Over the shoulders and the shoulder blades, as steep as cloth goes, then hanging a little away.
        while at.z > 1.62 - long and len(line) < 400:
            step = 0.008
            ahead = at + way * step
            low = height(ahead) + clear
            if low > at.z - step * 3.2:
                at = Vector((ahead.x, ahead.y, max(low, at.z - step * 3.2)))
            else:
                at = at + way * step * 0.16 + Vector((0.0, 0.0, -step))
            line.append(at.copy())
        whole = [0.0]
        for a, b in zip(line, line[1:]):
            whole.append(whole[-1] + (b - a).length)
        torn = max(deep * max(1.0 - abs(u - at_) / wide, 0.0) for at_, wide, deep in notches) + 0.028 * noise.noise(Vector((u * 9.0, 4.0, 0.0)))
        want = whole[-1] * (1.0 - 0.035 * abs(u) ** 2 - max(torn, 0.0))
        lay, k = [], 0
        for i in range(rows + 1):
            t = want * i / rows
            while k < len(whole) - 2 and whole[k + 1] < t:
                k += 1
            lay.append(line[k].lerp(line[k + 1], (t - whole[k]) / max(whole[k + 1] - whole[k], 1e-6)))
        lines.append(lay)
    laid = [[lines[j][i] for j in range(columns + 1)] for i in range(rows + 1)]
    for obj in [solid] + loose + posed:
        bpy.data.objects.remove(obj)
    for _round in range(6):
        laid = [[(laid[i][max(j - 1, 0)] + laid[i][j] * 2.0 + laid[i][min(j + 1, columns)] + laid[max(i - 1, 0)][j] + laid[min(i + 1, rows)][j]) / 6.0 if 0 < i < rows and 0 < j < columns else laid[i][j]
                 for j in range(columns + 1)] for i in range(rows + 1)]
    folded = []
    for i, row in enumerate(laid):
        s = i / rows
        line = []
        for j, p in enumerate(row):
            u = 2.0 * j / columns - 1.0
            side = (row[min(j + 1, columns)] - row[max(j - 1, 0)]).normalized()
            down = (laid[min(i + 1, rows)][j] - laid[max(i - 1, 0)][j]).normalized()
            out = side.cross(down)
            out = -out if out.y + out.z < 0.0 else out
            drift = 0.55 * noise.noise(Vector((u * 1.7, s * 1.1, 6.0)))
            wave = math.cos((u * 2.6 + drift) * math.tau) + 0.22 * math.cos((u * 4.7 - drift * 1.6) * math.tau + 1.0)
            deep = 0.004 * smooth(0.0, 0.12, s) + 0.034 * smooth(0.12, 1.0, s) ** 1.2
            hem = 0.012 * noise.noise(Vector((u * 5.0, 2.0, 0.0))) * smooth(0.9, 1.0, s)
            line.append(p + out * (deep * (wave + 0.7)) + down * hem)
        folded.append(line)
    sheet = W.outward(W.grid("cape_laid", folded), Vector((neck.x, neck.y - 0.1, 0.0)), axis=True)
    weights = W.follow(sheet, [f.bodice], f.pose, {"lowerarm": {"spine_03": 1.0}, "hand": {"spine_03": 1.0}, "upperarm": {"clavicle": 0.6, "spine_03": 0.4}, "pelvis": {"spine_03": 1.0},
                                                   "spine_01": {"spine_03": 1.0}, "spine_02": {"spine_03": 1.0}, "thigh": {"spine_03": 1.0}, "neck_01": {"spine_03": 1.0}}, 12)
    f.cape_posed = C._copy(sheet, "cape_posed")
    f.cape_posed.vertex_groups.clear()
    chest = f.pose.names.index("spine_03")
    for index in range(len(sheet.data.vertices)):
        whole = smooth(0.1, 0.2, (index // (columns + 1)) / rows)
        weights[index] *= 1.0 - whole
        weights[index, chest] += whole
    f.pose.undo(sheet, weights)
    names = {group.index: group.name for group in sheet.vertex_groups}
    held = [{names[entry.group]: entry.weight for entry in vertex.groups} for vertex in sheet.data.vertices]
    laid = C.rows_of(sheet, rows + 1, columns + 1)
    bpy.data.objects.remove(sheet)
    f.cape = (laid, held)
    f.ropes["cape"] = [C.Rope("cape_%s" % "abcd"[k], "spine_03", C.along_sheet(laid, u, CAPE_STOPS)) for k, u in enumerate(CAPE_COLUMNS)]


def cape_piece(f, name="Cape"):
    """The cloak: heavy navy wool down to his calves, lined in wine red, muddy and frayed at the hem, held by
    a chain between two bronze clasps."""
    d = C.Piece(name, f.rig, 2048, reach=0.013)
    laid, held = f.cape
    wool = C.broadcloth("cape", C.SLATE, mud=(0.28, 0.72, C.MUD), fade=0.5)
    lining = C.lining_cloth("cape_lining", tuple(c * 0.8 for c in WINE))
    known = {tuple(round(c, 5) for c in point): held[index] for index, point in enumerate(point for row in laid for point in row)}

    def top(p):
        return known.get(tuple(round(c, 5) for c in p)) or {"spine_03": 1.0}
    light = C.every(laid, 3, 1)
    parts = C.two_faced("cape", light, 0.008, 1)
    dense = C.two_faced("cape_f", laid, 0.008, 1)
    order = C.spots(light)
    C.hang(parts[0], order, f.ropes["cape"], CAPE_COLUMNS, CAPE_STOPS, top)
    # The inside's points lie off the outside's: they take their weights from it.
    for obj in parts[1:]:
        G._weights_from(obj, parts[0])
    for obj, surface, fine in zip(parts, (wool, lining, wool), dense):
        d.add(obj, None, surface, fine=fine)
    clasped(d, f, *[f.pelt_on(side * CLASP[0], CLASP[1]) for side in (1, -1)], lift=0.019)
    return d


def clasp(d, f, at, out, size=1.0):
    """A round bronze clasp with a heart of red enamel on his chest, at a place there and facing out."""
    bronze, red = C.plate("clasp", (0.18, 0.104, 0.038), bright=0.85, rust=0.08, rough=0.33), C.enamel("clasp_enamel")
    turn = out.to_track_quat('Z', 'Y').to_matrix().to_4x4() @ Matrix.Scale(size, 4)
    for obj, surface in ((W.turned("clasp", [(-0.004, 0.0255), (0.0, 0.0275), (0.004, 0.027), (0.0058, 0.0235), (0.0045, 0.02), (0.0048, 0.0118)], 22, at, turn), bronze),
                         (W.turned("clasp_heart", [(0.0035, 0.0125), (0.0058, 0.0114), (0.0082, 0.0078), (0.0092, 0.003)], 18, at, turn), red),
                         (W.ring("clasp_rim", (0.0, 0.0, 0.0), 0.0132, 0.0017, 22, 5, Matrix.Translation(at + out * 0.0052 * size) @ turn), bronze)):
        G._weights_from(obj, f.bodice)
        d.add(obj, None, surface)
    return bronze


def clasped(d, f, left, right, lift, size=1.0, sag=0.03):
    """Two clasps on his chest with a chain between them, each at (a place, the way out of it), lift metres
    off it."""
    ends = []
    for side, (at, out) in ((1, left), (-1, right)):
        seat = at + out * lift
        bronze = clasp(d, f, seat, out, size)
        ends.append(seat + out * 0.004 + Vector((-side * 0.026 * size, 0.0, -0.006)))
    slack = [ends[0].lerp(ends[1], t) + Vector((0.0, -0.4 * sag * math.sin(math.pi * t), -sag * math.sin(math.pi * t))) for t in [k / 12 for k in range(13)]]
    links = W.chain(slack, 0.0155, 0.0023, 8, 4)
    G._weights_from(links, f.bodice)
    d.add(links, None, bronze)


# Where the clasps sit on the pelt: degrees from the front, how far down it.
CLASP = (31.0, 0.74)
# The pelt's edge in front: degrees from the middle at the neck and at its foot.
PELT_FRONT = (15.0, 27.0)


def lay_pelt(f):
    """Lays the wolf's pelt over the cloak on his shoulders, open in front."""
    columns, lengths = 80, 14
    solid = C.shoulders(f.pose, f.bodice, f.body)
    reach = lambda a: 0.112 + 0.052 * abs(math.sin(a)) ** 1.5 + 0.045 * max(-math.cos(a), 0.0)
    sheet, _places, weights = C.mantle("pelt", f.pose, 0.008, [solid, f.cape_posed], [f.bodice], reach, seed=9.0, columns=columns, lengths=lengths, drop=0.85, pleats=5.0, depth=0.0, neck=(0.098, 0.094), gap=0.014)
    bpy.data.objects.remove(solid)
    bpy.data.objects.remove(f.cape_posed)
    f.pose.undo(sheet, weights)
    f.pelt, f.pelt_on = sheet, finder(C.rows_of(sheet, lengths + 1, columns))


def finder(rows):
    """For cloth laid round his shoulders (its rows of points, from the neck down): a function giving the place
    on it at an angle from the front (his left positive), v (0..1) of the way down, and the way out of it."""
    lengths, columns = len(rows) - 1, len(rows[0])

    def on(degrees, v):
        u, w = degrees / 360.0 % 1.0 * columns, min(max(v, 0.0), 1.0) * lengths
        j, i = int(u) % columns, min(int(w), lengths - 1)
        a, b = rows[i][j].lerp(rows[i][(j + 1) % columns], u - int(u)), rows[i + 1][j].lerp(rows[i + 1][(j + 1) % columns], u - int(u))
        side = rows[i][(j + 2) % columns] - rows[i][(j - 1) % columns]
        out = (b - a).cross(side).normalized()
        away = a - Vector((0.0, 0.026, 1.36))
        return a.lerp(b, w - i), out if out.dot(away) > 0.0 else -out
    return on


def pelt_piece(f, name="Pelt"):
    """The gray wolf's pelt on the cloak's shoulders: thick round the neck, lying outward in tufts."""
    rng = random.Random(3)
    fur = T.material("Fur", PELT, T.pelt)
    open_ = lambda v: PELT_FRONT[0] + (PELT_FRONT[1] - PELT_FRONT[0]) * v
    under = C._copy(f.pelt, "pelt_under")
    middle = Vector((0.0, 0.026, 0.0))
    angle = lambda p: abs(math.degrees(math.atan2(p.x, -(p.y - middle.y))))
    G._delete_faces(under, lambda at, normal, face: angle(at) < 14.0)
    T.covered(under, "pelt_under", fur, copy=False, roots=0.09)
    tufts = T.Locks(fur)

    def tuft(degrees, v, long, width, up, spread, droop=0.3, steps=3, rise=0.0):
        """A card of fur rooted at a place on the pelt, lying down it and lifting toward its tip by up metres;
        rise: how much it stands up instead."""
        point, out = f.pelt_on(degrees, v)
        ahead = f.pelt_on(degrees + spread * 8.0, min(v + 0.12, 1.0))[0] - f.pelt_on(degrees, min(v, 0.88))[0]
        way = (ahead - out * ahead.dot(out)).normalized()
        away = Vector((point.x, point.y - 0.026, 0.0)).normalized()
        way, out = way.lerp(Vector((away.x * 0.42, away.y * 0.42, 1.0)), rise).normalized(), out.lerp(away, rise).normalized()
        points, normals = [], []
        for k in range(steps + 1):
            t = k / steps
            points.append(point + way * long * t + out * (0.0015 + up * t ** 0.85) + Vector((0.0, 0.0, -droop * long * t * t)))
            normals.append((out + way * 0.12).normalized())
        tufts.add(points, normals, width, rng.randrange(T.CARDS), arch=0.0, start=1.0, blunt=1.9, across=2, columns=T.CARDS)
    laid = []
    for _k in range(430):
        v = rng.random() ** 0.85 * 0.97
        laid.append((v, rng.uniform(open_(v), 360.0 - open_(v))))
    for v, degrees in sorted(laid, reverse=True):
        thick = 1.15 - 0.3 * v
        tuft(degrees, v, rng.uniform(0.055, 0.08) * thick, rng.uniform(0.026, 0.038) * thick, rng.uniform(0.004, 0.0125) * thick, rng.uniform(-1.0, 1.0))
    # Round the neck it stands up, highest at the nape.
    for _k in range(150):
        degrees = rng.uniform(17.0, 343.0)
        nape = smooth(75.0, 150.0, min(degrees, 360.0 - degrees))
        tuft(degrees, rng.uniform(0.0, 0.09), rng.uniform(0.042, 0.056) + 0.018 * nape, rng.uniform(0.026, 0.036), rng.uniform(0.012, 0.026), rng.uniform(-1.3, 1.3), 0.12, rise=rng.uniform(0.2, 0.45) + 0.42 * nape)
    made = tufts.finish("tufts")
    G._weights_from(made, f.pelt)
    whole = P.join([under, made], name)
    whole.data.name = name
    return T.Grown(whole, f.rig)


# --- Helmets --------------------------------------------------------------------------------------------------------

def circlet_piece(f, name="Circlet"):
    """A plain iron band round his hair, drawn up to a point over the brow round a drop of red enamel."""
    d = C.Piece(name, f.rig, 512)
    iron, bright, red = C.plate("circlet", (0.15, 0.148, 0.146), bright=0.9, rust=0.3), C.plate("circlet_edge", (0.24, 0.235, 0.225), bright=0.9, rust=0.15), C.enamel("circlet_enamel")
    middle, _top = C.head_place(f.body)
    tree, count = C.tree_of(f.body, f.hair), 96
    level = lambda a: 1.7385 + 0.012 * (0.5 - 0.5 * math.cos(a))
    radii = []
    for k in range(count):
        a = math.tau * k / count
        way = Vector((math.sin(a), -math.cos(a), 0.0))
        radii.append(max(G._outer_radius(tree, Vector((0.0, middle.y, level(a) + dz)), way, 0.3) or 0.08 for dz in (-0.006, 0.0, 0.006)))
    radii = [r + 0.0016 for r in radii]
    # It spans the locks' hollows and presses the highest of them down.
    for _round in range(4):
        radii = [max((radii[k - 1] + radii[k] * 2.0 + radii[(k + 1) % count]) * 0.25, radii[k] - 0.0012) for k in range(count)]
    for _round in range(6):
        radii = [(radii[k - 1] + radii[k] * 2.0 + radii[(k + 1) % count]) * 0.25 for k in range(count)]

    def on(k, dz, out):
        a = math.tau * (k % count) / count
        r = radii[k % count] + out
        return Vector((math.sin(a) * r, middle.y - math.cos(a) * r, level(a) + dz))
    front = lambda k: math.exp(-(min(k % count, count - k % count) / count * math.tau / 0.2) ** 2)
    rows = [[on(k, low - high * front(k) * 0.35 if low < 0.0 else low + high * front(k), out) for k in range(count)]
            for low, high, out in ((-0.0075, 0.012, 0.0), (-0.0075, 0.012, 0.0024), (0.0, 0.0, 0.003), (0.0075, 0.02, 0.0024), (0.0075, 0.02, 0.0))]
    band = W.outward(W.grid("band", rows, closed=True), Vector((0.0, middle.y, 1.74)), axis=True)
    d.add(band, "Head", iron)
    for row in (rows[1], rows[3]):
        d.add(W.tube("edge", row[::2], 0.0016, 5, closed=True), "Head", bright)
    out = Vector((0.0, -1.0, 0.0))
    seat = on(0, 0.0055, 0.0026)
    turn = out.to_track_quat('Z', 'Y').to_matrix().to_4x4()
    tall = Matrix.Diagonal((0.72, 1.0, 1.0, 1.0))
    for obj, surface in ((W.turned("drop", [(0.0, 0.0098), (0.0024, 0.0092), (0.0046, 0.006), (0.0053, 0.0022)], 16, (0.0, 0.0, 0.0)), red), (W.ring("drop_rim", (0.0, 0.0, 0.0008), 0.0103, 0.0015, 18, 5), bright)):
        obj.data.transform(Matrix.Translation(seat) @ turn @ tall)
        d.add(obj, "Head", surface)
    for k in (9, 24, 40, 56, 72, 87):
        a = math.tau * k / count
        d.add(W.stud(on(k, 0.0, 0.0028), Vector((math.sin(a), -math.cos(a), 0.0)), 0.0034), "Head", bright)
    return d


COIF_FACE = [(1.583, 0.0), (1.59, 14.0), (1.604, 30.0), (1.633, 42.0), (1.668, 47.0), (1.704, 46.0), (1.726, 38.0), (1.739, 22.0), (1.745, 0.0)]
# It hugs the neck: no wider than this however wide the shoulders under it are.
COIF_NECK = [(1.44, 0.152), (1.468, 0.134), (1.495, 0.118), (1.52, 0.104), (1.56, 0.096), (1.6, 0.103), (1.64, 0.135)]


def coif_mesh(f, gap=0.0085, columns=72, turns=96):
    """A hood close round the head and the neck with an opening for the face, and its opening's border."""
    middle, top = C.head_place(f.body)
    tree, clothed = C.tree_of(f.body), C.tree_of(f.body, f.bodice)
    crown = 1.747
    # It reaches down past the collar under it, so no gap opens at the nape under the part on the shoulders.
    heights = sorted([1.44, 1.458, 1.476] + [1.495 + (crown - 1.495) * k / 40 for k in range(41)] + [z for z, _a in COIF_FACE[1:-1]])
    spans = []
    for k in range(turns):
        a = math.tau * k / turns
        way = Vector((math.sin(a), -math.cos(a), 0.0))
        radii = [min((G._outer_radius(tree if z > 1.49 else clothed, Vector((0.0, middle.y, z)), way, 0.3) or 0.07) + (gap if z > 1.49 else 0.0125), table(z, COIF_NECK) * (1.0 + 0.4 * max(-math.cos(a), 0.0) * smooth(1.52, 1.476, z))) for z in heights]
        radii[3] = max(radii[3], 0.108)
        spans.append(taut(heights, radii))
    for _round in range(3):
        spans = [[(spans[k - 1][i] + spans[k][i] * 2.0 + spans[(k + 1) % turns][i]) * 0.25 for i in range(len(heights))] for k in range(turns)]

    def radius(i, a):
        at = a / math.tau % 1.0 * turns
        k = int(at) % turns
        return spans[k][i] + (spans[(k + 1) % turns][i] - spans[k][i]) * (at - int(at))
    laid, rim = [], []
    for i, z in enumerate(heights):
        half = math.radians(table(z, COIF_FACE)) if COIF_FACE[0][0] < z < COIF_FACE[-1][0] else 0.0
        row = []
        for j in range(columns + 1):
            u = j / columns
            u += 0.3 * math.sin(u * math.tau) / math.tau * (1.0 if half else 0.0)
            a = half + (math.tau - 2.0 * half) * u
            sag = 0.004 * math.sin(z * 190.0 + 2.0 * math.sin(a * 2.0)) * smooth(1.6, 1.53, z)
            row.append(Vector((math.sin(a) * (radius(i, a) + sag), middle.y - math.cos(a) * (radius(i, a) + sag), z)))
        laid.append(row)
        if half:
            rim.append((row[0].copy(), row[-1].copy()))
    ring = laid[-1]
    for k in range(1, 9):
        u = k / 8.0
        shrink = math.sqrt(max(1.0 - u * u, 0.0))
        laid.append([Vector((p.x * shrink, middle.y + (p.y - middle.y) * shrink, crown + (top + gap - crown) * u)) for p in ring])
    made = W._tidy(W.grid("coif", laid))
    W.outward(made, middle + Vector((0.0, 0.0, 1.66)))
    border = [a for a, _b in rim] + [b for _a, b in reversed(rim)]
    return made, border, middle


def coif_piece(f, name="Coif"):
    """A mail coif: close round the head, edged with leather at the face, spreading over the shoulders."""
    d = C.Piece(name, f.rig, 1024, reach=0.014)
    mail, brass, leather = W.mail("coif", 0.22), C.plate("coif_hem", (0.13, 0.085, 0.04), bright=0.8, rust=0.15), C.saddle("coif_edge", (0.05, 0.028, 0.017), sewn=0)
    made, border, middle = coif_mesh(f)
    pitch = 0.0095
    turns = round(math.tau * 0.1 / pitch)

    def place(p, _face):
        r = math.hypot(p.x, p.y - middle.y)
        return math.atan2(p.x, -(p.y - middle.y)) / math.tau * turns, (p.z if p.z < 1.76 else p.z + max(0.1 - r, 0.0)) / pitch
    W.chart(made, place, turns)
    turning = W.on_neck(1.54, 1.63)

    def on_head(p):
        down = smooth(1.515, 1.455, p.z)
        return {"spine_03": down, "neck_01": 1.0 - down} if down > 0.0 else turning(p)
    d.add(made, on_head, mail, light=2000, round=1)
    inside = C._copy(made, "coif_inside")
    G._delete_faces(inside, lambda at, normal, face: at.y > middle.y or at.z < 1.56 or at.z > 1.755)
    for vertex in inside.data.vertices:
        vertex.co = middle + Vector((0.0, 0.0, vertex.co.z)) + (vertex.co - middle - Vector((0.0, 0.0, vertex.co.z))) * 0.965
    inside.data.flip_normals()
    d.add(inside, on_head, C.lining_cloth("coif_lining", (0.03, 0.022, 0.018)), light=260)
    d.add(W.tube("coif_rim", border, 0.0045, 6, closed=True), on_head, leather, light=480)
    solid = C.shoulders(f.pose, f.bodice, f.body)
    under, places, weights = C.mantle("coif_mantle", f.pose, 0.005, [solid], [f.bodice], lambda a: 0.118 + 0.02 * abs(math.sin(a)) + 0.022 * max(math.cos(a), 0.0), seed=8.0, columns=88, lengths=14,
                                      drop=0.9, pleats=5.0, depth=0.0, neck=(0.1, 0.096))
    bpy.data.objects.remove(solid)
    f.pose.undo(under, weights)
    flat(under, places, round(math.tau * 0.2 / 0.0115), round(0.14 / 0.0115), True)
    hem = C._hem_of(under)
    # Which of its two borders is the outer one.
    d.add(under, None, mail, light=1100, round=1)
    edge = W.tube("coif_hem", hem[:-1] if (hem[0] - hem[-1]).length < 1e-5 else hem, 0.0036, 4, closed=True)
    G._weights_from(edge, under)
    d.add(edge, None, brass, light=520)
    return d


def crest(name, tree, points, wide, thick=0.003, lift=0.0008):
    """A riveted band over a helmet, and where its rivets go."""
    strap, path = C.ribbon(name, tree, points, wide, thick, lift, across=4, rounds=2, sharp=10.0)
    return strap, path


def helm_piece(f, name="Helm"):
    """A nasal helm over the coif: four plates under crossed bands riveted to a brow band, gilded brows over
    the eyes and a nasal between them."""
    d = C.Piece(name, f.rig, 1024)
    steel, bands, gilt = C.plate("helm", (0.15, 0.152, 0.16)), C.plate("helm_band", (0.085, 0.084, 0.086), bright=0.85, rust=0.35), C.plate("helm_gilt", (0.2, 0.115, 0.038), bright=0.85, rust=0.1, rough=0.32)
    made, _border, middle = coif_mesh(f)
    brow, center = 1.733, middle.y
    tree, skin = C.tree_of(made), C.tree_of(f.body)
    rows, count = [], 56
    top = max(v.co.z for v in made.data.vertices)
    levels = [brow + (1.748 - brow) * k / 2 for k in range(3)]

    def reach(a, z):
        """How far out the coif is, or would be over the bare brow."""
        way = Vector((math.sin(a), -math.cos(a), 0.0))
        at = Vector((0.0, center, z))
        return max(G._outer_radius(tree, at, way, 0.3) or 0.0, (G._outer_radius(skin, at, way, 0.3) or 0.0) + 0.0085)
    for z in levels:
        ring_radii = [reach(math.tau * j / count, z) + 0.0075 for j in range(count)]
        ring_radii = [(ring_radii[j - 2] + ring_radii[j - 1] * 2 + ring_radii[j] * 3 + ring_radii[(j + 1) % count] * 2 + ring_radii[(j + 2) % count]) / 9.0 for j in range(count)]
        rows.append([Vector((math.sin(math.tau * j / count) * r, center - math.cos(math.tau * j / count) * r, z)) for j, r in enumerate(ring_radii)])
    last_, apex = rows[-1], top + 0.03
    for k in range(1, 15):
        u = k / 14.0
        shrink = max(1.0 - u ** 1.75, 0.0) ** 0.6
        rows.append([Vector((p.x * shrink, center + (p.y - center) * shrink, 1.748 + (apex - 1.748) * u ** 0.95)) for p in last_])
    bpy.data.objects.remove(made)
    shell_ = W._tidy(W.grid("dome", rows, closed=True))
    W.outward(shell_, Vector((0.0, center, 1.75)))
    d.add(shell_, "Head", steel, light=620, round=1)
    tree = C.tree_of(shell_)
    heart = Vector((0.0, center, 1.75))

    def over(angle, steps=22):
        """Points over the dome from the brow at angle to the brow behind it."""
        points = []
        for k in range(steps + 1):
            b = math.radians(-84.0 + 168.0 * k / steps)
            way = Vector((math.sin(angle) * -math.sin(b), -math.cos(angle) * -math.sin(b), math.cos(b)))
            points.append(tree.ray_cast(heart + way * 0.4, -way, 0.4)[0] or heart + way * 0.12)
        return points
    for angle in (0.0, math.pi * 0.5):
        strap, path = crest("rib", tree, over(angle), 0.023)
        d.add(strap, "Head", bands, light=170)
        for k in range(2, len(path) - 2, 3):
            d.add(W.stud(path[k][0] + path[k][1] * 0.0036, path[k][1], 0.0042), "Head", gilt)
    d.add(W.turned("finial", [(-0.004, 0.017), (0.0, 0.0175), (0.003, 0.0125), (0.007, 0.0075), (0.012, 0.0095), (0.018, 0.0065), (0.024, 0.0012)], 14, (0.0, center, apex - 0.0015)), "Head", gilt)
    points = C.around_body(tree, brow + 0.013, 72, center=Vector((0.0, center)))
    band, path = C.ribbon("brow", tree, points, 0.034, 0.0036, 0.0008, across=4, closed=True, rounds=3, sharp=10.0)
    d.add(band, "Head", bands, light=380)
    for k in range(3, 72, 6):
        d.add(W.stud(path[k][0] + path[k][1] * 0.0042, path[k][1], 0.0046), "Head", gilt)
    # The brows and the nasal.
    face = C.tree_of(f.body)
    front = lambda z: center - (G._outer_radius(face, Vector((0.0, center, z)), Vector((0.0, -1.0, 0.0)), 0.3) or 0.1)
    for side in (1, -1):
        arc = []
        for k in range(9):
            a = side * (0.06 + 0.92 * k / 8)
            z = brow - 0.0055 + 0.014 * math.sin(min(k / 8 * 1.35, 1.0) * math.pi) - 0.004 * k / 8
            hit = C.tree_of(band).ray_cast(Vector((0.0, center, z)) + Vector((math.sin(a), -math.cos(a), 0.0)) * 0.3, Vector((-math.sin(a), math.cos(a), 0.0)), 0.3)[0]
            hit = hit or tree.find_nearest(Vector((math.sin(a) * 0.11, center - math.cos(a) * 0.11, z)))[0]
            arc.append(hit + Vector((math.sin(a), -math.cos(a), 0.0)) * 0.002)
        d.add(W.tube("brow_ridge", arc, [0.0052 - 0.0026 * k / 8 for k in range(9)], 6), "Head", gilt)
    nose = min(front(z) for z in (1.66, 1.67, 1.68, 1.69)) - 0.0105
    head_y = path[0][0].y - 0.003
    sections = []
    for z, wide, y in ((brow + 0.026, 0.013, head_y + 0.001), (brow + 0.004, 0.0125, head_y - 0.001), (1.713, 0.0095, (head_y + nose) * 0.5), (1.692, 0.0095, nose), (1.668, 0.0125, nose - 0.001), (1.652, 0.0145, nose + 0.001), (1.643, 0.008, nose + 0.003)):
        sections.append([Vector((x * wide, y + dy, z)) for x, dy in ((-1.0, 0.0), (0.0, -0.0055), (1.0, 0.0), (1.0, 0.0035), (-1.0, 0.0035))])
    d.add(W.loft("nasal", sections, True, 30.0), "Head", steel)
    return d


def sallet_piece(f, name="Sallet"):
    """A sallet over the coif: a keeled skull drawn out into a tail over the nape, a pivoted visor with a slit
    for the eyes, and a bevor round the chin."""
    d = C.Piece(name, f.rig, 1024)
    steel, rim, dark = C.plate("sallet", (0.145, 0.148, 0.158)), C.plate("sallet_rim", (0.23, 0.228, 0.225), bright=0.9, rust=0.15), C.lining_cloth("sallet_dark", (0.006, 0.005, 0.005))
    made, _border, middle = coif_mesh(f)
    center = middle.y
    tree, skin = C.tree_of(made), C.tree_of(f.body)
    top = max(v.co.z for v in made.data.vertices)
    bpy.data.objects.remove(made)
    count = 64

    def reach(a, z, gap):
        at, way = Vector((0.0, center, min(z, top - 0.035))), Vector((math.sin(a), -math.cos(a), 0.0))
        bare = G._outer_radius(skin, at, way, 0.3) or 0.0
        return max(G._outer_radius(tree, at, way, 0.3) or 0.0, bare + 0.0085 if z > 1.6 and abs(a) < 1.2 else 0.0, 0.07) + gap

    def even(row, rounds=4):
        for _round in range(rounds):
            row = [(row[j - 1] + row[j] * 2.0 + row[(j + 1) % len(row)]) * 0.25 for j in range(len(row))]
        return row
    rows, levels = [], 12
    crown = 1.752
    for i in range(levels + 1):
        t = i / levels
        radii, heights = [], []
        for j in range(count):
            a = math.tau * j / count
            back = 0.5 - 0.5 * math.cos(a)
            low = 1.716 - 0.022 * smooth(0.12, 0.45, back) - 0.066 * smooth(0.45, 1.0, back)
            z = low + (crown - low) * t
            flare = 0.05 * smooth(0.55, 1.0, back) * smooth(1.69, 1.628, z)
            radii.append(reach(a, z, 0.0095) + flare)
            heights.append(z)
        radii = even(radii)
        rows.append([Vector((math.sin(math.tau * j / count) * r, center - math.cos(math.tau * j / count) * r, z)) for j, (r, z) in enumerate(zip(radii, heights))])
    last_, apex = rows[-1], top + 0.022
    for k in range(1, 14):
        u = k / 13.0
        shrink = max(1.0 - u ** 1.9, 0.0) ** 0.56
        rows.append([Vector((p.x * shrink, center + (p.y - center) * shrink + 0.006 * u, crown + (apex - crown) * u)) for p in last_])
    for row in rows:
        # The keel over the middle.
        for p in row:
            up = math.exp(-(p.x / 0.0085) ** 2)
            out = Vector((0.0, p.y - center, (p.z - 1.7) * 1.2)).normalized()
            p += out * 0.0075 * up * smooth(1.7, 1.76, p.z)
    skull = W._tidy(W.grid("skull", rows, closed=True))
    W.outward(skull, Vector((0.0, center, 1.74)))
    d.add(skull, "Head", steel, light=760, round=1)
    d.add(W.tube("skull_rim", rows[0], 0.0034, 5, closed=True), "Head", rim, light=420)
    outside = C.tree_of(skull)

    across = [max(reach(math.radians(-120.0 + 5.0 * k), z, 0.0) for z in (1.6, 1.62, 1.64, 1.66, 1.68, 1.7)) for k in range(49)]
    for _round in range(6):
        across = [(across[max(k - 1, 0)] + across[k] * 2.0 + across[min(k + 1, 48)]) * 0.25 for k in range(49)]

    def round_(b):
        """How far out a plate round the whole face is at an angle."""
        k = min(max((math.degrees(b) + 120.0) / 5.0, 0.0), 47.999)
        return across[int(k)] + (across[int(k) + 1] - across[int(k)]) * (k - int(k))

    def plate_(name_, lows, highs, arc, gap, prow, steps=7, columns=40, share="Head", under=0.0):
        """A plate round the front of the head between two curves of height, pushed out to a prow in the middle."""
        laid = []
        for i in range(steps + 1):
            t = i / steps
            row = []
            for j in range(columns + 1):
                b = -arc + 2.0 * arc * j / columns
                z = lows(abs(b) / arc) * (1.0 - t) + highs(abs(b) / arc) * t
                way = Vector((math.sin(b), -math.cos(b), 0.0))
                r = round_(b)
                hit = outside.ray_cast(Vector((0.0, center, max(z, 1.722))) + way * 0.3, -way, 0.3)[0]
                skin = math.hypot(hit.x, hit.y - center) if hit else r
                row.append((max(r + 0.004, skin * (1.0 - under)) + gap + prow(t) * math.exp(-(b / 0.55) ** 2) + 0.004 * math.exp(-(b / 0.07) ** 2), b, z))
            laid.append(row)
        points = [[Vector((math.sin(b) * r, center - math.cos(b) * r, z)) for r, b, z in row] for row in laid]
        made_ = W.outward(W.grid(name_, points), Vector((0.0, center + 0.02, 1.68)))
        G._thicken(made_, 0.0025)
        d.add(made_, share, steel, light=300)
        for row in (points[0], points[-1]):
            d.add(W.tube("rolled", row, 0.0026, 4), share, rim)
        return points
    arc = math.radians(98.0)
    plate_("visor", lambda s: 1.644 + 0.03 * s ** 2.0, lambda s: 1.6935 + 0.004 * s, arc, 0.003, lambda t: 0.022 * (1.0 - t) ** 0.8 + 0.012, steps=8)
    plate_("visor_brow", lambda s: 1.7045 - 0.002 * s, lambda s: 1.744 - 0.016 * s ** 2.0, arc, 0.003, lambda t: 0.012 * (1.0 - t), steps=5)
    # Behind the slit: dark.
    shade = []
    for z in (1.685, 1.699, 1.713):
        shade.append([Vector((math.sin(b) * (reach(b, z, 0.0) + 0.0075), center - math.cos(b) * (reach(b, z, 0.0) + 0.0075), z)) for b in [math.radians(-94.0 + 188.0 * j / 30) for j in range(31)]])
    d.add(W.outward(W.grid("shade", shade), Vector((0.0, center, 1.7))), "Head", dark)
    # The pivots.
    for side in (1, -1):
        way = Vector((side, -0.12, 0.0)).normalized()
        hit = outside.ray_cast(Vector((0.0, center, 1.728)) + way * 0.3, -way, 0.3)[0]
        turn = way.to_track_quat('Z', 'Y').to_matrix().to_4x4()
        d.add(W.turned("pivot", [(0.0, 0.0165), (0.0065, 0.016), (0.0085, 0.0125), (0.0085, 0.006), (0.0115, 0.005), (0.013, 0.002)], 12, (hit or way * 0.11 + Vector((0.0, center, 1.728))) - way * 0.001, turn), "Head", rim)
    chin = lambda p: {"neck_01": smooth(1.6, 1.54, p.z), "Head": 1.0 - smooth(1.6, 1.54, p.z)}
    rows = []
    for i in range(9):
        t = i / 8
        z = 1.535 + (1.662 - 1.535) * t
        row = []
        for j in range(37):
            b = math.radians(-104.0 + 208.0 * j / 36)
            r = round_(b) + table(t, [(0.0, 0.026), (0.25, 0.012), (0.7, 0.0035), (1.0, 0.005)]) - 0.004 * smooth(0.7, 0.2, t) + 0.012 * math.exp(-(b / 0.5) ** 2) * smooth(0.0, 0.5, t) + 0.004 * math.exp(-(b / 0.07) ** 2)
            row.append(Vector((math.sin(b) * r, center - math.cos(b) * r, z + 0.012 * (abs(b) / 1.8) ** 2)))
        rows.append(row)
    bevor = W.outward(W.grid("bevor", rows), Vector((0.0, center, 1.6)))
    G._thicken(bevor, 0.0025)
    d.add(bevor, chin, steel, light=380)
    for row in (rows[0], rows[-1]):
        d.add(W.tube("rolled", row, 0.0032, 5), chin, rim)
    return d


# --- Boots ------------------------------------------------------------------------------------------------------------

def wraps_piece(f, name="Wraps"):
    """Linen strips wound round the feet and the shins over thin soles, tied with crossed thongs."""
    d = C.Piece(name, f.rig, 1024)
    linen = C.broadcloth("wraps", (0.068, 0.055, 0.04), worn=(0.1, 0.084, 0.062), braid=None, fade=0.4, weave=0.2, mud=(0.0, 0.3, C.MUD))
    thong, sole_leather = C.saddle("thong", (0.045, 0.027, 0.017), sewn=0), C.saddle("wrap_sole", (0.03, 0.02, 0.014), sewn=0, mud=(0.0, 0.06, C.MUD))
    pitch = 0.036
    for side, end in ((1, "l"), (-1, "r")):
        shoe, sole = legs(f, side, 0.465, 0.0, 0.0045)
        normals = [vertex.normal.copy() for vertex in shoe.data.vertices]
        for vertex, normal in zip(shoe.data.vertices, normals):
            p = vertex.co
            around = math.atan2(p.x - side * 0.091, -(p.y - 0.07)) / math.tau
            # Along the leg, then forward along the foot.
            along = p.z - max(0.07 - p.y, 0.0) * smooth(0.17, 0.08, p.z)
            turn = (along + 0.01 * noise.noise(Vector((around * 3.0, along * 9.0, side)))) / pitch + around * side
            step = turn - math.floor(turn)
            vertex.co += normal * (0.0062 * step ** 0.7 * smooth(1.0, 0.93, step) + 0.0015 * noise.noise(p * 60.0))
            vertex.co.z = max(vertex.co.z, 0.004)
        G._weights_from(shoe, f.body)
        G._weights_from(sole, f.body)
        tree = C.tree_of(shoe)
        d.add(shoe, None, linen, light=1000, round=1)
        d.add(sole, None, sole_leather)
        for way in (1.0, -1.0):
            points = []
            for k in range(61):
                t = k / 60
                a = way * (0.35 + t * math.tau * 1.6)
                at = leg_axis(side, 0.135 + 0.3 * t)
                out = Vector((math.sin(a), -math.cos(a), 0.0))
                points.append(at + out * ((G._outer_radius(tree, at, out, 0.25) or 0.05) + 0.002))
            cord = W.tube("thong", points, 0.0032, 5)
            d.add(cord, "calf_" + end, thong, light=420)
        ring = []
        for k in range(24):
            a = math.tau * k / 24
            out = Vector((math.sin(a), -math.cos(a), 0.0))
            at = leg_axis(side, 0.437)
            ring.append(at + out * ((G._outer_radius(tree, at, out, 0.25) or 0.05) + 0.002))
        d.add(W.tube("thong", ring, 0.0036, 5, closed=True), "calf_" + end, thong, light=200)
    return d


def knee(d, f, tree, side, steel, rim, lift=0.012):
    """A knee cop: a ridged dome over the knee with a fan on its outer side."""
    end = "l" if side > 0 else "r"
    bend = {"calf_" + end: 0.5, "thigh_" + end: 0.5}
    middle = Vector((side * 0.091, 0.04, 0.522))
    rows = []
    for i in range(9):
        t = -1.0 + 2.0 * i / 8
        z = middle.z + 0.064 * t
        row = []
        for j in range(19):
            a = math.radians(-82.0 + 164.0 * j / 18)
            way = Vector((math.sin(a), -math.cos(a), 0.0))
            r = (G._outer_radius(tree, Vector((middle.x, middle.y, z)), way, 0.25) or 0.06) + lift
            dome = 0.017 * math.cos(t * math.pi * 0.5) * math.cos(a * 0.9)
            row.append(Vector((middle.x, middle.y, z - 0.012 * (abs(a) / 1.4) ** 2 * t)) + way * (r + dome + 0.006 * math.exp(-(a / 0.12) ** 2) + 0.004 * abs(t) ** 4))
        rows.append(row)
    plated(d, "knee", rows, steel, rim, lambda p: bend, middle, light=300)
    # The fan.
    out = Vector((side, -0.25, 0.0)).normalized()
    ahead = Vector((0.0, 0.0, 1.0))
    aside = ahead.cross(out)
    seat = middle + out * ((G._outer_radius(tree, middle, out, 0.25) or 0.06) + lift + 0.004)
    fan = []
    for r, h in ((0.0, 0.007), (0.012, 0.0055), (0.028, 0.0015), (0.042, 0.003), (0.046, 0.0065)):
        fan.append([seat + (aside * math.cos(math.tau * j / 24) * 0.85 + ahead * math.sin(math.tau * j / 24)) * r * (1.0 + 0.1 * math.cos(math.tau * j / 24 * 6.0) * smooth(0.02, 0.046, r)) + out * h for j in range(24)])
    made = W.outward(W.grid("fan", fan, closed=True), middle)
    G._thicken(made, 0.002)
    d.add(made, lambda p: bend, steel, light=260)
    d.add(W.stud(seat + out * 0.0075, out, 0.0065), lambda p: bend, rim)


def greaves_piece(f, name="Greaves"):
    """Steel over the boots: a ridged plate down each shin, a cop on each knee and the straps that hold them."""
    d = C.Piece(name, f.rig, 1024)
    steel, rim, leather = C.plate("greave", (0.15, 0.152, 0.16)), C.plate("greave_rim", (0.24, 0.238, 0.235), bright=0.9, rust=0.15), C.saddle("greave_strap", (0.045, 0.027, 0.017), sewn=0)
    for side, end in ((1, "l"), (-1, "r")):
        shoe, sole = legs(f, side)
        bpy.data.objects.remove(sole)
        # The boots' folded tops stand out this far.
        for vertex, normal in zip(shoe.data.vertices, [v.normal.copy() for v in shoe.data.vertices]):
            vertex.co += normal * 0.017 * smooth(0.37, 0.4, vertex.co.z)
        leg = one_leg(f, side)
        tree = C.tree_of(shoe, leg)
        laid = shell(tree, side, 0.145, 0.468, 96.0, 0.005, rows=18, columns=26, ridge=0.008, flare=0.007, cusp=0.02)
        plated(d, "greave", laid, steel, rim, lambda p, end=end: {"calf_" + end: 1.0}, leg_axis(side, 0.3), light=520, edges=("top", "bottom", "left", "right"))
        rivets(d, [laid[i][j] for i in (3, 15) for j in (2, 24)], leg_axis(side, 0.3), rim, "calf_" + end)
        for z in (0.2, 0.33):
            points = []
            for k in range(30):
                a = math.tau * k / 30
                out = Vector((math.sin(a), -math.cos(a), 0.0))
                points.append(leg_axis(side, z) + out * ((G._outer_radius(tree, leg_axis(side, z), out, 0.25) or 0.05) + 0.001))
            strap, path = C.ribbon("strap", tree, points, 0.022, 0.0035, 0.0015, across=4, closed=True, rounds=6, stiff=0.3)
            d.add(strap, "calf_" + end, leather, light=220)
        knee(d, f, tree, side, steel, rim)
        bpy.data.objects.remove(shoe)
        bpy.data.objects.remove(leg)
    return d


def treads_piece(f, name="Treads"):
    """Light, soft boots of near-black leather, laced up the shins, with fur at their tops."""
    d = C.Piece(name, f.rig, 1024)
    suede, dark, lace = C.saddle("tread", (0.024, 0.021, 0.022), sewn=0, rough=0.72, worn=0.5, mud=(-0.02, 0.14, C.MUD)), C.saddle("tread_sole", (0.02, 0.015, 0.012), sewn=0, mud=(0.0, 0.06, C.MUD)), C.saddle("tread_lace", (0.17, 0.12, 0.075), sewn=0)
    pelt = W.fur("tread_fur", (0.02, 0.017, 0.015), (0.085, 0.073, 0.062))
    for side, end in ((1, "l"), (-1, "r")):
        shoe, sole = legs(f, side, 0.47, 0.018, 0.0055)
        G._weights_from(shoe, f.body)
        G._weights_from(sole, f.body)
        tree = C.tree_of(shoe)
        d.add(shoe, None, suede, light=1100, round=1)
        d.add(sole, None, dark)
        for way in (1.0, -1.0):
            points = []
            for k in range(41):
                t = k / 40
                a = way * 0.42 * math.sin(t * math.pi * 7.0 + 0.4)
                at = leg_axis(side, 0.115 + 0.29 * t)
                out = Vector((math.sin(a), -math.cos(a), 0.0))
                points.append(at + out * ((G._outer_radius(tree, at, out, 0.25) or 0.05) + 0.0022))
            d.add(W.tube("lace", points, 0.0031, 4), "calf_" + end, lace, light=260)
        rows = []
        for z, lift in ((0.428, 0.003), (0.432, 0.016), (0.448, 0.022), (0.466, 0.021), (0.48, 0.013), (0.482, 0.001)):
            row = []
            for k in range(34):
                a = math.tau * k / 34
                out = Vector((math.sin(a), -math.cos(a), 0.0))
                at = leg_axis(side, min(z, 0.463))
                row.append(Vector((at.x, at.y, z + 0.004 * math.sin(k * 2.3))) + out * ((G._outer_radius(tree, at, out, 0.25) or 0.055) + lift + 0.004 * noise.noise(Vector((k * 0.9, z * 60.0, side)))))
            rows.append(row)
        d.add(W.outward(W.grid("pelt", rows, closed=True), leg_axis(side, 0.455)), "calf_" + end, pelt, light=300, round=1)
    return d


def sabatons_piece(f, name="Sabatons"):
    """Full plate from the knee down: closed greaves, knee cops, and lames over the foot down to a steel toe."""
    d = C.Piece(name, f.rig, 1024)
    steel, rim, leather = C.plate("sabaton", (0.145, 0.148, 0.158)), C.plate("sabaton_rim", (0.24, 0.238, 0.235), bright=0.9, rust=0.15), C.saddle("sabaton_boot", (0.03, 0.02, 0.015), sewn=0, mud=(-0.02, 0.1, C.MUD))
    for side, end in ((1, "l"), (-1, "r")):
        shoe, sole = legs(f, side, 0.432, 0.0, 0.0065)
        G._weights_from(shoe, f.body)
        G._weights_from(sole, f.body)
        leg = one_leg(f, side)
        tree, whole = C.tree_of(shoe), C.tree_of(shoe, leg)
        bpy.data.objects.remove(leg)
        front = shell(tree, side, 0.122, 0.448, 100.0, 0.007, rows=18, columns=26, ridge=0.007, flare=0.008, cusp=0.026)
        back = shell(tree, side, 0.128, 0.438, 92.0, 0.0045, rows=16, columns=22, ridge=0.0, flare=0.006, turn=180.0)
        middle = leg_axis(side, 0.3)
        plated(d, "greave", front, steel, rim, "calf_" + end, middle, light=460, edges=("top", "bottom", "left", "right"))
        plated(d, "calf", back, steel, rim, "calf_" + end, middle, light=320)
        rivets(d, [front[i][j] for i in (3, 8, 13) for j in (1, 25)], middle, rim, "calf_" + end)
        knee(d, f, whole, side, steel, rim, 0.01)
        # Lames over the foot, from the ankle forward, each under the one behind it.
        line = lambda y: side * table(y, [(-0.135, 0.076), (-0.12, 0.078), (-0.09, 0.0915), (-0.06, 0.1), (-0.03, 0.104), (0.05, 0.102)])
        for k in range(6):
            y = 0.034 - 0.025 * k
            rows = []
            for i in range(4):
                t = i / 3
                at = Vector((line(y - 0.034 * t), y - 0.034 * t, 0.012))
                row = []
                for j in range(17):
                    a = math.radians(-86.0 + 172.0 * j / 16)
                    # Leaning back over the instep, upright at the toes.
                    way = Vector((math.sin(a), 0.62 * math.cos(a) * smooth(5.0, 0.0, k), math.cos(a))).normalized()
                    r = min(G._outer_radius(tree, at, way, 0.2) or 0.05, 0.098 - 0.006 * k)
                    row.append(at + way * (r + 0.0052 + 0.0022 * t - 0.0004 * k + 0.0035 * math.exp(-(a / 0.12) ** 2)))
                rows.append(row)
            rows = [[(row[max(j - 1, 0)] + row[j] * 2.0 + row[min(j + 1, 16)]) * 0.25 if 0 < j < 16 else row[j] for j in range(17)] for row in rows]
            toes = smooth(-0.045, -0.085, y)
            weights = lambda p, toes=toes, end=end: {"foot_" + end: 1.0 - toes, "ball_" + end: toes}
            made = W.outward(W.grid("lame", rows), Vector((line(y), y - 0.02, -0.03)))
            G._thicken(made, 0.0018)
            d.add(made, weights, steel, light=110)
            d.add(W.tube("rolled", rows[-1], 0.0024, 4), weights, rim, light=70)
        # The toe cap.
        rows = []
        at = Vector((line(-0.092), -0.088, 0.012))
        for i in range(9):
            b = math.radians(-12.0 + 98.0 * i / 8)
            row = []
            for j in range(17):
                a = math.radians(-90.0 + 180.0 * j / 16)
                way = Vector((math.sin(a) * math.cos(b), -math.sin(b), math.cos(a) * math.cos(b)))
                row.append(at + way * ((G._outer_radius(tree, at, way, 0.2) or 0.045) + 0.0064 + 0.003 * math.exp(-(a / 0.14) ** 2) * math.cos(b)))
            rows.append(row)
        made = W.outward(W.grid("toe", rows), at)
        G._thicken(made, 0.002)
        d.add(made, "ball_" + end, steel, light=240)
        d.add(W.tube("rolled", rows[0], 0.0024, 4), "ball_" + end, rim, light=70)
        d.add(shoe, None, leather, light=520, round=1)
        d.add(sole, None, leather)
    return d


def prepare(f):
    """What must be cut and hung before the chains are strung (see hero_coat.dress())."""
    cut_robe(f)
    hang_cape(f)
    lay_pelt(f)


PIECES = {"Shirt": shirt_piece, "Robe": robe_piece, "Robe_Skirts": robe_skirts_piece, "Brigandine": brigandine_piece, "Mail": mail_piece, "Cape": cape_piece, "Pelt": pelt_piece,
          "Circlet": circlet_piece, "Coif": coif_piece, "Helm": helm_piece, "Sallet": sallet_piece,
          "Wraps": wraps_piece, "Greaves": greaves_piece, "Treads": treads_piece, "Sabatons": sabatons_piece}
