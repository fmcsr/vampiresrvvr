"""The items the hero finds and wears, one model for each base (ItemGenerator.BASES: four weapons,
four helmets, four chest armors, four boots and four charms), built from shapes in Blender. Each is
exported for the game (models/items/<base>.gltf: its parts only name what they're made of, and the
game dresses them in its own materials, PropLook) and rendered as the item's icon
(ui/items/<base>.png) in rich materials: steel and iron worn bright at the edges, ringed mail,
grained leather, woven wool, wood, gold, bone and stones lit from within.

A weapon is built the way the hero holds it: the middle of its grip at the origin, pointing up +Z,
its flat sides facing -Y and +Y, like the hero's own sword (hero.py), so the game can swap one for
another in the hand.

blender --background --factory-startup --python art/blender/items.py -- [--export] [--icons] [base ...]
--export writes models/items/<base>.gltf; --icons renders ui/items/<base>.png (256 px). Name bases
(Sword, Hood, ...) to build only those.
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import painted as P  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
EXPORT = os.path.join(ROOT, "models", "items", "%s.gltf")
ICONS = os.path.join(ROOT, "ui", "items", "%s.png")
ICON_SIZE = 256

# What each base is made of shows in its icon; the exported model carries only these names.
# (base color, metallic, roughness) of the plain materials the export carries.
PLAIN = {
    "steel": ((0.62, 0.63, 0.66), 1.0, 0.3), "iron": ((0.34, 0.34, 0.36), 1.0, 0.45), "mail": ((0.5, 0.5, 0.52), 1.0, 0.4),
    "gold": ((0.85, 0.6, 0.25), 1.0, 0.3), "leather": ((0.2, 0.11, 0.05), 0.0, 0.6), "leather_dark": ((0.07, 0.045, 0.03), 0.0, 0.6),
    "cloth_red": ((0.32, 0.03, 0.025), 0.0, 0.85), "cloth_gray": ((0.11, 0.11, 0.12), 0.0, 0.85),
    "cloth_brown": ((0.2, 0.11, 0.05), 0.0, 0.85), "wood": ((0.28, 0.16, 0.08), 0.0, 0.65), "bone": ((0.66, 0.6, 0.48), 0.0, 0.5),
    "gem_red": ((0.6, 0.03, 0.03), 0.0, 0.05), "gem_blue": ((0.05, 0.2, 0.7), 0.0, 0.05), "stone": ((0.2, 0.19, 0.18), 0.0, 0.85),
}

MODE = "export"


# --- Geometry -------------------------------------------------------------------------------------

def _object(name, bm, smooth=True, subdivide=0, solidify=0.0):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    obj = P.mesh_object(name, bm)
    for polygon in obj.data.polygons:
        polygon.use_smooth = smooth
    if solidify > 0.0:
        modifier = obj.modifiers.new("solidify", 'SOLIDIFY')
        modifier.thickness = solidify
        modifier.offset = 0.0
    if subdivide:
        modifier = obj.modifiers.new("subdivide", 'SUBSURF')
        modifier.levels = subdivide
        modifier.render_levels = subdivide
    return obj


def lathe(name, profile, sides=32, caps=(True, True), radius_at=None, subdivide=0, solidify=0.0, keep=None):
    """Turned around +Z from a profile [(z, r)] (bottom up). radius_at(z, angle, r) can bend the
    rings out of round; keep(x, y, z) drops the faces whose middle it rejects (a hood's face, a
    greave's back)."""
    bm = bmesh.new()
    rings = []
    for z, r in profile:
        ring = []
        for k in range(sides):
            angle = 2.0 * math.pi * k / sides
            radius = radius_at(z, angle, r) if radius_at else r
            ring.append(bm.verts.new((math.cos(angle) * radius, math.sin(angle) * radius, z)))
        rings.append(ring)
    for low, high in zip(rings, rings[1:]):
        for k in range(sides):
            n = (k + 1) % sides
            bm.faces.new((low[k], low[n], high[n], high[k]))
    if caps[0] and profile[0][1] > 0.0:
        bm.faces.new(list(reversed(rings[0])))
    if caps[1] and profile[-1][1] > 0.0:
        bm.faces.new(rings[-1])
    if keep:
        doomed = [face for face in bm.faces if not keep(*face.calc_center_median())]
        bmesh.ops.delete(bm, geom=doomed, context='FACES')
    return _object(name, bm, subdivide=subdivide, solidify=solidify)


def sweep(name, points, radii, sides=12, caps=True, subdivide=0):
    """A tube along points (a polyline), radii[i] thick at points[i]."""
    bm = bmesh.new()
    points = [Vector(point) for point in points]
    rings = []
    normal = None
    for i, point in enumerate(points):
        ahead = (points[min(i + 1, len(points) - 1)] - points[max(i - 1, 0)]).normalized()
        if normal is None:
            helper = Vector((0.0, 0.0, 1.0)) if abs(ahead.z) < 0.9 else Vector((1.0, 0.0, 0.0))
            normal = ahead.cross(helper).normalized()
        else:
            normal = (normal - ahead * normal.dot(ahead)).normalized()
        binormal = ahead.cross(normal).normalized()
        ring = []
        for k in range(sides):
            angle = 2.0 * math.pi * k / sides
            offset = (normal * math.cos(angle) + binormal * math.sin(angle)) * radii[i]
            ring.append(bm.verts.new(point + offset))
        rings.append(ring)
    for low, high in zip(rings, rings[1:]):
        for k in range(sides):
            n = (k + 1) % sides
            bm.faces.new((low[k], low[n], high[n], high[k]))
    if caps:
        bm.faces.new(list(reversed(rings[0])))
        bm.faces.new(rings[-1])
    return _object(name, bm, subdivide=subdivide)


def loop(center, radius, count=24, axis="z", tilt=0.0):
    """Points around a circle (closed: the first repeated at the end)."""
    points = []
    for k in range(count + 1):
        a = 2.0 * math.pi * k / count
        if axis == "z":
            point = Vector((math.cos(a) * radius, math.sin(a) * radius * math.cos(tilt), math.sin(a) * radius * math.sin(tilt)))
        elif axis == "y":
            point = Vector((math.cos(a) * radius, 0.0, math.sin(a) * radius))
        else:
            point = Vector((0.0, math.cos(a) * radius, math.sin(a) * radius))
        points.append(Vector(center) + point)
    return points


def box(name, size, location=(0.0, 0.0, 0.0), rotation=(0.0, 0.0, 0.0), bevel=0.0, subdivide=0):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for vert in bm.verts:
        vert.co = Vector((vert.co.x * size[0], vert.co.y * size[1], vert.co.z * size[2]))
    obj = _object(name, bm, smooth=subdivide > 0, subdivide=subdivide)
    if bevel > 0.0:
        modifier = obj.modifiers.new("bevel", 'BEVEL')
        modifier.width = bevel
        modifier.segments = 2
        obj.modifiers.move(len(obj.modifiers) - 1, 0)
        for polygon in obj.data.polygons:
            polygon.use_smooth = True
    obj.location = location
    obj.rotation_euler = Euler(rotation)
    return obj


def sphere(name, radius, location=(0.0, 0.0, 0.0), scale=(1.0, 1.0, 1.0), segments=24):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=segments, v_segments=segments // 2, radius=radius)
    for vert in bm.verts:
        vert.co = Vector((vert.co.x * scale[0], vert.co.y * scale[1], vert.co.z * scale[2]))
    obj = _object(name, bm)
    obj.location = location
    return obj


def blade(name, length, width, thickness, tip=0.22, taper=0.82, base_z=0.0, curve=0.0, steps=18):
    """A blade from base_z up +Z: a diamond cross-section (edges toward -X and +X, a ridge down each
    flat side), narrowing to taper x width before the point, which takes the last tip of it.
    curve bends it toward +X along its length (a saber)."""
    bm = bmesh.new()
    rings = []
    for k in range(steps):
        t = k / steps
        if t < 1.0 - tip:
            w = width * (1.0 - (1.0 - taper) * t / (1.0 - tip))
        else:
            u = (t - (1.0 - tip)) / tip
            w = width * taper * math.cos(u * math.pi * 0.5) ** 0.8
        thick = thickness * max(w / width, 0.25)
        x = curve * t * t
        z = base_z + t * length
        rings.append([bm.verts.new((x + w / 2.0, 0.0, z)), bm.verts.new((x, -thick / 2.0, z)),
                      bm.verts.new((x - w / 2.0, 0.0, z)), bm.verts.new((x, thick / 2.0, z))])
    point = bm.verts.new((curve, 0.0, base_z + length))
    for low, high in zip(rings, rings[1:]):
        for k in range(4):
            n = (k + 1) % 4
            bm.faces.new((low[k], low[n], high[n], high[k]))
    for k in range(4):
        bm.faces.new((rings[-1][k], rings[-1][(k + 1) % 4], point))
    bm.faces.new(list(reversed(rings[0])))
    obj = _object(name, bm, smooth=False)
    return obj


def outline(name, points, thickness, edge_thin=0.0, location=(0.0, 0.0, 0.0), rotation=(0.0, 0.0, 0.0)):
    """A flat plate cut to an outline of (x, z) points in its XZ plane, thickness along Y; with
    edge_thin > 0 the points listed after the first half thin toward a sharp edge."""
    bm = bmesh.new()
    front = []
    back = []
    count = len(points)
    for i, (x, z) in enumerate(points):
        half = thickness / 2.0
        if edge_thin > 0.0 and i >= count // 2:
            half *= edge_thin
        front.append(bm.verts.new((x, -half, z)))
        back.append(bm.verts.new((x, half, z)))
    bm.faces.new(front)
    bm.faces.new(list(reversed(back)))
    for i in range(count):
        n = (i + 1) % count
        bm.faces.new((front[n], front[i], back[i], back[n]))
    obj = _object(name, bm, smooth=False)
    modifier = obj.modifiers.new("bevel", 'BEVEL')
    modifier.width = min(thickness * 0.35, 0.006)
    modifier.segments = 2
    obj.location = location
    obj.rotation_euler = Euler(rotation)
    return obj


def paint(obj, name):
    obj.data.materials.clear()
    obj.data.materials.append(material(name))
    return obj


def finish(name, parts):
    """The parts joined into one object named after the base, its modifiers applied."""
    for part in parts:
        P.apply_modifiers(part)
        P.select_only(part)
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    joined = P.join(parts, name)
    return joined


def pair(build):
    """Two of a boot or greave: build(side) for the left (-1) and the right (+1), a little apart and
    each turned a little outward about its own middle."""
    parts = []
    for side in (-1, 1):
        turn = Matrix.Rotation(side * -0.12, 4, 'Z')
        shift = Matrix.Translation((side * 0.09, 0.0, 0.0))
        for part in build(side):
            # matrix_basis follows location, rotation and scale at once (matrix_world waits for an update).
            part.matrix_basis = shift @ turn @ part.matrix_basis
            parts.append(part)
    return parts


# --- Weapons -----------------------------------------------------------------------------------------

def build_sword():
    """A longsword: a ridged steel blade, a guard swept a little forward, a leather-wrapped grip and
    a gold wheel pommel."""
    parts = [paint(blade("blade", 0.86, 0.058, 0.012, tip=0.16, taper=0.75, base_z=0.115), "steel"),
             paint(box("guard", (0.21, 0.028, 0.026), location=(0.0, 0.0, 0.1), bevel=0.008), "iron"),
             paint(sweep("grip", [(0.0, 0.0, -0.1), (0.0, 0.0, 0.0), (0.0, 0.0, 0.09)], [0.016, 0.018, 0.016], sides=10), "leather"),
             paint(lathe("pommel", [(-0.15, 0.0), (-0.145, 0.026), (-0.12, 0.034), (-0.1, 0.022), (-0.095, 0.0)], sides=16), "gold")]
    for k, z in enumerate((-0.06, -0.02, 0.02, 0.06)):
        parts.append(paint(lathe(f"wrap{k}", [(z - 0.006, 0.0185), (z + 0.006, 0.0185)], sides=10, caps=(False, False)), "leather_dark"))
    return finish("Sword", parts)


def build_dagger():
    """A dagger: a short, broad steel blade with a strong point, a small curved guard, a grip of
    dark leather and a round iron pommel."""
    parts = [paint(blade("blade", 0.3, 0.05, 0.012, tip=0.35, taper=0.85, base_z=0.07), "steel"),
             paint(box("guard", (0.11, 0.022, 0.02), location=(0.0, 0.0, 0.06), bevel=0.007), "iron"),
             paint(sweep("grip", [(0.0, 0.0, -0.06), (0.0, 0.0, 0.05)], [0.015, 0.016], sides=10), "leather_dark"),
             paint(sphere("pommel", 0.022, location=(0.0, 0.0, -0.075)), "iron")]
    return finish("Dagger", parts)


def build_axe():
    """A bearded axe: an ash haft bound in iron and a dark iron head whose edge sweeps down into a
    beard, bright where it was sharpened."""
    haft = sweep("haft", [(0.0, 0.0, -0.32), (0.0, 0.0, 0.0), (0.004, 0.0, 0.3), (0.0, 0.0, 0.52)], [0.02, 0.021, 0.02, 0.019],
                 sides=10)
    head_points = [(0.0, 0.43), (0.0, 0.55), (0.06, 0.56), (0.13, 0.6), (0.19, 0.62), (0.2, 0.5), (0.185, 0.38), (0.15, 0.33),
                   (0.09, 0.36), (0.05, 0.42)]
    head = outline("head", head_points, 0.022, location=(0.0, 0.0, 0.0))
    edge = outline("edge", [(0.18, 0.62), (0.205, 0.6), (0.21, 0.5), (0.196, 0.38), (0.17, 0.35), (0.185, 0.38), (0.195, 0.5),
                            (0.19, 0.6)], 0.012)
    socket = lathe("socket", [(0.41, 0.03), (0.57, 0.03)], sides=12)
    bands = [lathe(f"band{k}", [(z - 0.008, 0.024), (z + 0.008, 0.024)], sides=12, caps=(False, False)) for k, z in enumerate((-0.25, 0.26))]
    parts = [paint(haft, "wood"), paint(head, "iron"), paint(edge, "steel"), paint(socket, "iron")] + [paint(b, "iron") for b in bands]
    return finish("Axe", parts)


def build_staff():
    """A staff: a gnarled length of dark wood with iron bands, three iron prongs at its head holding
    a red stone, held in the middle."""
    path = []
    radii = []
    for k in range(21):
        t = k / 20.0
        z = -0.78 + t * 1.5
        path.append((math.sin(t * 7.0) * 0.012, math.cos(t * 5.0) * 0.008, z))
        radii.append(0.032 + 0.007 * math.sin(t * 23.0) ** 2 - t * 0.005)
    parts = [paint(sweep("shaft", path, radii, sides=10), "wood")]
    for k, z in enumerate((-0.6, 0.05, 0.62)):
        parts.append(paint(lathe(f"band{k}", [(z - 0.012, 0.03), (z + 0.012, 0.03)], sides=12, caps=(False, False)), "iron"))
    top = 0.72
    for k in range(3):
        a = k * 2.0 * math.pi / 3.0
        prong = [(math.cos(a) * 0.02, math.sin(a) * 0.02, top), (math.cos(a) * 0.055, math.sin(a) * 0.055, top + 0.06),
                 (math.cos(a) * 0.05, math.sin(a) * 0.05, top + 0.13), (math.cos(a) * 0.02, math.sin(a) * 0.02, top + 0.17)]
        parts.append(paint(sweep(f"prong{k}", prong, [0.009, 0.008, 0.007, 0.004], sides=8), "iron"))
    parts.append(paint(sphere("stone", 0.055, location=(0.0, 0.0, top + 0.095), scale=(1.0, 1.0, 1.15)), "gem_red"))
    return finish("Staff", parts)


# --- Helmets -----------------------------------------------------------------------------------------

def _head_dome(z0, z1, radius):
    """A dome's profile from z0 (its rim) up to z1 (its crown)."""
    profile = []
    for k in range(9):
        t = k / 8.0
        angle = t * math.pi * 0.5
        profile.append((z0 + (z1 - z0) * math.sin(angle), radius * math.cos(angle) + 0.0005))
    return profile


def build_hood():
    """A wool hood: a cowl peaked at the back, open over the face, falling into a short cape."""
    profile = [(0.0, 0.3), (0.06, 0.26), (0.14, 0.17), (0.2, 0.13)] + _head_dome(0.2, 0.52, 0.15)[1:]

    def peak(z, angle, r):
        return r

    def keep(x, y, z):
        return not (y < -0.06 and 0.24 < z < 0.44 and abs(x) < 0.105)

    hood = lathe("hood", profile, sides=40, caps=(False, False), radius_at=peak, keep=keep, solidify=0.012, subdivide=1)
    # The point at the back of the head.
    for vert in hood.data.vertices:
        if vert.co.z > 0.42:
            vert.co.y += (vert.co.z - 0.42) * 0.9
    return finish("Hood", [paint(hood, "cloth_brown")])


def build_coif():
    """A mail coif: a hood of riveted rings close round the head, open at the face, its mantle
    spreading over the shoulders, a leather band at the brow."""
    profile = [(0.0, 0.25), (0.05, 0.21), (0.12, 0.15), (0.18, 0.13)] + _head_dome(0.18, 0.44, 0.135)[1:]

    def keep(x, y, z):
        return not (y < -0.05 and 0.22 < z < 0.38 and abs(x) < 0.09)

    coif = lathe("coif", profile, sides=40, caps=(False, False), keep=keep, solidify=0.012, subdivide=1)
    band = lathe("band", [(0.205, 0.139), (0.228, 0.137)], sides=40, caps=(False, False), solidify=0.008)
    return finish("Coif", [paint(coif, "mail"), paint(band, "leather")])


def build_helm():
    """A nasal helm: an iron dome raised in a ridge front to back, a riveted band at the brow, a
    nasal guard, and a curtain of mail round the sides and back."""
    dome = lathe("dome", _head_dome(0.0, 0.24, 0.13), sides=40, caps=(False, False), solidify=0.008, subdivide=1)
    ridge = box("ridge", (0.016, 0.27, 0.016), location=(0.0, 0.0, 0.2), bevel=0.005)
    ridge.scale = (1.0, 1.0, 1.0)
    band = lathe("band", [(-0.005, 0.138), (0.035, 0.138)], sides=40, caps=(False, False), solidify=0.006)
    nasal = box("nasal", (0.032, 0.012, 0.13), location=(0.0, -0.14, -0.035), bevel=0.004)
    # A curtain of mail hangs from the band round the sides and back.
    aventail = lathe("aventail", [(-0.13, 0.155), (-0.06, 0.145), (0.0, 0.138)], sides=40, caps=(False, False), solidify=0.008,
                     keep=lambda x, y, z: y > -0.07)
    rivets = [sphere(f"rivet{k}", 0.008, location=(math.cos(a) * 0.141, math.sin(a) * 0.141, 0.015))
              for k, a in enumerate(2.0 * math.pi * i / 14 for i in range(14))]
    parts = [paint(dome, "iron"), paint(ridge, "iron"), paint(band, "iron"), paint(nasal, "iron")]
    parts += [paint(aventail, "mail")] + [paint(r, "steel") for r in rivets]
    return finish("Helm", parts)


def build_sallet():
    """A sallet: a rounded helmet sweeping back into a long tail, a slit for the eyes and a bevor
    below it guarding the chin."""
    def tail(z, angle, r):
        # The back (+Y) reaches out and down into the tail.
        back = max(0.0, math.sin(angle))
        return r * (1.0 + back * (0.55 if z < 0.06 else 0.25 * (0.2 - z) / 0.2 if z < 0.2 else 0.0))

    dome = lathe("dome", [(0.0, 0.16), (0.04, 0.152)] + _head_dome(0.06, 0.25, 0.148)[1:], sides=48, caps=(False, False),
                 radius_at=tail, solidify=0.008, subdivide=1)
    slit = box("slit", (0.2, 0.02, 0.016), location=(0.0, -0.148, 0.075), bevel=0.003)
    bevor = lathe("bevor", [(-0.06, 0.13), (0.0, 0.15), (0.05, 0.155)], sides=40, caps=(False, False), solidify=0.008,
                  keep=lambda x, y, z: y < 0.02)
    parts = [paint(dome, "steel"), paint(slit, "leather_dark"), paint(bevor, "steel")]
    return finish("Sallet", parts)


# --- Chest armor -------------------------------------------------------------------------------------

def _body(name, profile, depth=0.62, folds=0.0, keep=None):
    """A garment's body turned from hem to neck and flattened front to back (depth), its hem
    rippling in folds."""
    def shape(z, angle, r):
        ripple = folds * math.sin(angle * 9.0) * max(0.0, 0.45 - z) / 0.45
        return r * (1.0 + ripple)

    body = lathe(name, profile, sides=48, caps=(False, False), radius_at=shape, keep=keep, solidify=0.012, subdivide=1)
    body.scale = (1.0, depth, 1.0)
    return body


def _sleeves(top, reach, drop, radius_top, radius_end, length=1.0):
    return [sweep(f"sleeve{side}", [(side * 0.2, 0.0, top), (side * (0.2 + reach * 0.5 * length), 0.0, top - drop * 0.4 * length),
                                    (side * (0.2 + reach * length), 0.0, top - drop * length)],
                  [radius_top, (radius_top + radius_end) * 0.5, radius_end], sides=14, caps=False, subdivide=1) for side in (-1, 1)]


def build_robe():
    """A long robe of dark red wool: full to the knees, wide sleeves, a leather belt with a gold
    buckle, a rolled collar."""
    body = _body("body", [(0.0, 0.3), (0.2, 0.25), (0.45, 0.19), (0.62, 0.2), (0.82, 0.23), (0.93, 0.21), (0.99, 0.1)], folds=0.05)
    belt = lathe("belt", [(0.43, 0.196), (0.48, 0.194)], sides=48, caps=(False, False), solidify=0.01)
    belt.scale = (1.0, 0.64, 1.0)
    buckle = box("buckle", (0.05, 0.02, 0.05), location=(0.0, -0.125, 0.455), bevel=0.006)
    collar = lathe("collar", [(0.96, 0.12), (1.0, 0.11)], sides=32, caps=(False, False), solidify=0.02)
    collar.scale = (1.0, 0.7, 1.0)
    parts = [paint(body, "cloth_red"), paint(belt, "leather"), paint(buckle, "gold"), paint(collar, "cloth_red")]
    parts += [paint(s, "cloth_red") for s in _sleeves(0.9, 0.2, 0.4, 0.07, 0.1)]
    return finish("Robe", parts)


def build_hauberk():
    """A hauberk: a shirt of mail to the thighs with short sleeves, belted in leather."""
    body = _body("body", [(0.0, 0.25), (0.25, 0.21), (0.42, 0.2), (0.62, 0.23), (0.72, 0.21), (0.77, 0.1)])
    belt = lathe("belt", [(0.3, 0.206), (0.345, 0.204)], sides=48, caps=(False, False), solidify=0.012)
    belt.scale = (1.0, 0.64, 1.0)
    buckle = box("buckle", (0.045, 0.02, 0.045), location=(0.0, -0.132, 0.322), bevel=0.006)
    parts = [paint(body, "mail"), paint(belt, "leather"), paint(buckle, "iron")]
    parts += [paint(s, "mail") for s in _sleeves(0.69, 0.14, 0.12, 0.065, 0.07)]
    return finish("Hauberk", parts)


def build_jerkin():
    """A jerkin: a sleeveless coat of brown leather, laced up the front, with stitched shoulder
    pads."""
    body = _body("body", [(0.0, 0.22), (0.2, 0.2), (0.4, 0.21), (0.55, 0.22), (0.62, 0.17), (0.65, 0.1)])
    laces = []
    for k in range(5):
        z = 0.12 + k * 0.1
        laces.append(sweep(f"lace{k}", [(-0.035, -0.142, z), (0.0, -0.146, z + 0.04), (0.035, -0.142, z + 0.08)], [0.004] * 3, sides=6))
    pads = [sphere(f"pad{side}", 0.085, location=(side * 0.19, 0.0, 0.58), scale=(1.0, 0.8, 0.45)) for side in (-1, 1)]
    seam = box("seam", (0.012, 0.01, 0.56), location=(0.0, -0.138, 0.32))
    parts = [paint(body, "leather"), paint(seam, "leather_dark")] + [paint(lace, "leather_dark") for lace in laces]
    parts += [paint(pad, "leather_dark") for pad in pads]
    return finish("Jerkin", parts)


def build_cloak():
    """A cloak of grey wool: falling in folds from the shoulders, its hood lying on the back, held
    at the throat by a gold brooch with a blue stone."""
    def folds(z, angle, r):
        return r * (1.0 + 0.06 * math.sin(angle * 11.0) * (1.0 - z))

    cape = lathe("cape", [(0.0, 0.34), (0.35, 0.28), (0.7, 0.2), (0.86, 0.14), (0.9, 0.1)], sides=56, caps=(False, False),
                 radius_at=folds, keep=lambda x, y, z: y > -0.02 or z > 0.8, solidify=0.012, subdivide=1)
    cape.scale = (1.0, 0.75, 1.0)
    hood = sphere("hood", 0.12, location=(0.0, 0.17, 0.78), scale=(1.1, 0.55, 0.9))
    brooch = lathe("brooch", [(0.0, 0.035), (0.012, 0.035), (0.016, 0.0)], sides=20)
    brooch.rotation_euler = Euler((math.pi * 0.5, 0.0, 0.0))
    brooch.location = (0.0, -0.075, 0.87)
    stone = sphere("stone", 0.016, location=(0.0, -0.09, 0.87))
    parts = [paint(cape, "cloth_gray"), paint(hood, "cloth_gray"), paint(brooch, "gold"), paint(stone, "gem_blue")]
    return finish("Cloak", parts)


# --- Boots -------------------------------------------------------------------------------------------

def _foot(name, length=0.25, width=0.09, height=0.08):
    """A foot's rounded block (bevelled, not subdivided, so it keeps its size and straps sit on it)."""
    foot = box(name, (width, length, height), location=(0.0, -0.06, height / 2.0), bevel=min(width, height) * 0.4)
    foot.modifiers["bevel"].segments = 5
    return foot


def build_boots():
    """A pair of tall leather boots, their tops folded down into cuffs."""
    def boot(side):
        foot = _foot(f"foot{side}")
        shaft = lathe(f"shaft{side}", [(0.04, 0.055), (0.2, 0.058), (0.3, 0.062)], sides=24, caps=(False, False), solidify=0.008)
        shaft.scale = (0.85, 1.0, 1.0)
        cuff = lathe(f"cuff{side}", [(0.27, 0.068), (0.33, 0.072)], sides=24, caps=(False, False), solidify=0.008)
        cuff.scale = (0.85, 1.0, 1.0)
        sole = box(f"sole{side}", (0.095, 0.26, 0.016), location=(0.0, -0.06, 0.006), bevel=0.004)
        return [paint(foot, "leather"), paint(shaft, "leather"), paint(cuff, "leather_dark"), paint(sole, "leather_dark")]

    return finish("Boots", pair(boot))


def build_treads():
    """A pair of light shoes of soft leather, strapped across the instep."""
    def shoe(side):
        foot = _foot(f"foot{side}", height=0.07)
        collar = lathe(f"collar{side}", [(0.05, 0.05), (0.1, 0.048)], sides=20, caps=(False, False), solidify=0.006)
        collar.scale = (0.85, 1.0, 1.0)
        straps = [box(f"strap{side}{k}", (0.088, 0.014, 0.01), location=(0.0, -0.09 - k * 0.05, 0.07 - k * 0.006), bevel=0.003)
                  for k in range(2)]
        return [paint(foot, "leather"), paint(collar, "leather")] + [paint(s, "leather_dark") for s in straps]

    return finish("Treads", pair(shoe))


def build_greaves():
    """A pair of greaves: steel shin plates with knee cops, strapped on with leather."""
    def greave(side):
        shin = lathe(f"shin{side}", [(0.04, 0.05), (0.2, 0.06), (0.32, 0.058)], sides=28, caps=(False, False), solidify=0.006,
                     keep=lambda x, y, z: y < 0.015)
        knee = sphere(f"knee{side}", 0.06, location=(0.0, -0.025, 0.36), scale=(1.0, 0.75, 0.8))
        foot = _foot(f"foot{side}")
        straps = [lathe(f"strap{side}{k}", [(z - 0.008, 0.059), (z + 0.008, 0.059)], sides=24, caps=(False, False))
                  for k, z in enumerate((0.1, 0.26))]
        return ([paint(shin, "steel"), paint(knee, "steel"), paint(foot, "leather_dark")]
                + [paint(s, "leather") for s in straps])

    return finish("Greaves", pair(greave))


def build_sabatons():
    """A pair of sabatons: armored shoes of steel banded across the instep, coming to a pointed toe,
    an ankle guard above."""
    def sabaton(side):
        foot = _foot(f"foot{side}", height=0.075)
        toe = sphere(f"toe{side}", 0.045, location=(0.0, -0.19, 0.035), scale=(0.95, 1.7, 0.75))
        bands = [box(f"band{side}{k}", (0.1, 0.022, 0.012), location=(0.0, -0.02 - k * 0.045, 0.078 - k * 0.006),
                     rotation=(0.25, 0.0, 0.0), bevel=0.004) for k in range(3)]
        ankle = lathe(f"ankle{side}", [(0.06, 0.06), (0.15, 0.062)], sides=24, caps=(False, False), solidify=0.006)
        ankle.scale = (0.9, 1.0, 1.0)
        return [paint(foot, "steel"), paint(toe, "steel"), paint(ankle, "steel")] + [paint(b, "iron") for b in bands]

    return finish("Sabatons", pair(sabaton))


# --- Charms ------------------------------------------------------------------------------------------

def build_charm():
    """A bone charm: a carved fang of bone with a red bead, hung on a leather cord."""
    fang_path = [(0.0, 0.0, 0.0), (0.006, 0.0, -0.04), (0.018, 0.0, -0.09), (0.04, 0.0, -0.13)]
    fang = sweep("fang", fang_path, [0.022, 0.02, 0.012, 0.002], sides=12)
    bead = sphere("bead", 0.016, location=(0.0, 0.0, 0.025))
    cord = sweep("cord", loop((0.0, 0.0, 0.11), 0.085, count=28, axis="y"), [0.004] * 29, sides=6, caps=False)
    return finish("Charm", [paint(fang, "bone"), paint(bead, "gem_red"), paint(cord, "leather_dark")])


def build_ring():
    """A gold ring set with a red stone in a raised setting."""
    band = sweep("band", loop((0.0, 0.0, 0.0), 0.045, count=36, axis="y"), [0.008] * 37, sides=12, caps=False)
    setting = lathe("setting", [(0.04, 0.012), (0.05, 0.02), (0.058, 0.02)], sides=16)
    stone = sphere("stone", 0.016, location=(0.0, 0.0, 0.063), scale=(1.0, 1.0, 0.7))
    return finish("Ring", [paint(band, "gold"), paint(setting, "gold"), paint(stone, "gem_red")])


def build_amulet():
    """An amulet: a gold pendant with a blue stone, hung on a fine gold chain."""
    chain = sweep("chain", loop((0.0, 0.0, 0.06), 0.11, count=36, axis="y"), [0.004] * 37, sides=6, caps=False)
    pendant = lathe("pendant", [(0.0, 0.0), (0.004, 0.05), (0.014, 0.052), (0.018, 0.04), (0.02, 0.0)], sides=28)
    pendant.rotation_euler = Euler((math.pi * 0.5, 0.0, 0.0))
    pendant.location = (0.0, 0.0, -0.08)
    stone = sphere("stone", 0.022, location=(0.0, -0.02, -0.08), scale=(1.0, 0.6, 1.0))
    return finish("Amulet", [paint(chain, "gold"), paint(pendant, "gold"), paint(stone, "gem_blue")])


def build_talisman():
    """A talisman: a disc of dark stone cut with a glowing rune, hung on a leather cord."""
    disc = lathe("disc", [(0.0, 0.0), (0.003, 0.06), (0.018, 0.064), (0.03, 0.058), (0.034, 0.0)], sides=32)
    disc.rotation_euler = Euler((math.pi * 0.5, 0.0, 0.0))
    disc.location = (0.0, 0.017, -0.07)
    rune = [box(f"rune{k}", size, location=(x, -0.018, -0.07 + z), rotation=(0.0, angle, 0.0))
            for k, (size, x, z, angle) in enumerate([((0.008, 0.004, 0.07), 0.0, 0.0, 0.0), ((0.008, 0.004, 0.04), 0.014, 0.012, 0.7),
                                                     ((0.008, 0.004, 0.04), -0.014, -0.012, 0.7)])]
    cord = sweep("cord", loop((0.0, 0.0, 0.04), 0.09, count=28, axis="y"), [0.0045] * 29, sides=6, caps=False)
    return finish("Talisman", [paint(disc, "stone"), paint(cord, "leather_dark")] + [paint(r, "gem_red") for r in rune])


BUILDERS = {
    "Sword": build_sword, "Axe": build_axe, "Staff": build_staff, "Dagger": build_dagger,
    "Hood": build_hood, "Helm": build_helm, "Coif": build_coif, "Sallet": build_sallet,
    "Robe": build_robe, "Hauberk": build_hauberk, "Cloak": build_cloak, "Jerkin": build_jerkin,
    "Boots": build_boots, "Greaves": build_greaves, "Treads": build_treads, "Sabatons": build_sabatons,
    "Charm": build_charm, "Ring": build_ring, "Amulet": build_amulet, "Talisman": build_talisman,
}
WEAPONS = ("Sword", "Axe", "Staff", "Dagger")
BOOTS = ("Boots", "Greaves", "Treads", "Sabatons")
CHARMS = ("Charm", "Ring", "Amulet", "Talisman")


# --- Materials ---------------------------------------------------------------------------------------

def material(name):
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    return _icon_material(name) if MODE == "icon" else _plain_material(name)


def _plain_material(name):
    color, metallic, roughness = PLAIN[name]
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    shader = mat.node_tree.nodes["Principled BSDF"]
    shader.inputs["Base Color"].default_value = (*color, 1.0)
    shader.inputs["Metallic"].default_value = metallic
    shader.inputs["Roughness"].default_value = roughness
    return mat


def _icon_material(name):
    """The icon's version of a material: the plain one with wear, grain, weave or glow."""
    mat = _plain_material(name)
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links
    shader = nodes["Principled BSDF"]
    color, metallic, roughness = PLAIN[name]
    coords = nodes.new("ShaderNodeTexCoord")
    bump = nodes.new("ShaderNodeBump")
    links.new(bump.outputs["Normal"], shader.inputs["Normal"])
    occlusion = nodes.new("ShaderNodeAmbientOcclusion")
    occlusion.inputs["Distance"].default_value = 0.02
    darken = nodes.new("ShaderNodeMix")
    darken.data_type = 'RGBA'
    darken.blend_type = 'MULTIPLY'
    links.new(occlusion.outputs["AO"], darken.inputs[0])
    hollow = 0.6 if metallic > 0.5 else 0.35
    darken.inputs[6].default_value = (color[0] * hollow, color[1] * hollow, color[2] * hollow, 1.0)
    darken.inputs[7].default_value = (*color, 1.0)
    base = darken
    if metallic > 0.5:
        # Worn bright at the edges, scratched across.
        geometry = nodes.new("ShaderNodeNewGeometry")
        edges = nodes.new("ShaderNodeValToRGB")
        edges.color_ramp.elements[0].position = 0.52
        edges.color_ramp.elements[1].position = 0.6
        links.new(geometry.outputs["Pointiness"], edges.inputs["Fac"])
        wear = nodes.new("ShaderNodeMix")
        wear.data_type = 'RGBA'
        links.new(edges.outputs["Color"], wear.inputs[0])
        links.new(darken.outputs[2], wear.inputs[6])
        wear.inputs[7].default_value = (min(color[0] * 1.6 + 0.1, 1.0), min(color[1] * 1.6 + 0.1, 1.0), min(color[2] * 1.6 + 0.1, 1.0), 1.0)
        base = wear
        scratches = nodes.new("ShaderNodeTexNoise")
        scratches.inputs["Scale"].default_value = 180.0
        scratches.inputs["Detail"].default_value = 12.0
        links.new(coords.outputs["Object"], scratches.inputs["Vector"])
        rough = nodes.new("ShaderNodeMapRange")
        rough.inputs["To Min"].default_value = max(roughness - 0.12, 0.05)
        rough.inputs["To Max"].default_value = roughness + 0.15
        links.new(scratches.outputs["Fac"], rough.inputs["Value"])
        links.new(rough.outputs["Result"], shader.inputs["Roughness"])
        bump.inputs["Strength"].default_value = 0.08
        links.new(scratches.outputs["Fac"], bump.inputs["Height"])
        if name == "mail":
            # Rings of mail: the cells of a fine grid, each a little ring raised round a hole.
            cells = nodes.new("ShaderNodeTexVoronoi")
            cells.inputs["Scale"].default_value = 60.0
            links.new(coords.outputs["Object"], cells.inputs["Vector"])
            ring = nodes.new("ShaderNodeMath")
            ring.operation = 'PINGPONG'
            ring.inputs[1].default_value = 0.25
            links.new(cells.outputs["Distance"], ring.inputs[0])
            bump.inputs["Strength"].default_value = 0.9
            links.new(ring.outputs[0], bump.inputs["Height"])
            gaps = nodes.new("ShaderNodeMix")
            gaps.data_type = 'RGBA'
            gaps.blend_type = 'MULTIPLY'
            links.new(ring.outputs[0], gaps.inputs[0])
            links.new(wear.outputs[2], gaps.inputs[6])
            gaps.inputs[7].default_value = (0.6, 0.6, 0.6, 1.0)
            base = gaps
    elif name.startswith("cloth"):
        # Woven: threads both ways.
        for k, direction in enumerate(('X', 'Z')):
            weave = nodes.new("ShaderNodeTexWave")
            weave.bands_direction = direction
            weave.inputs["Scale"].default_value = 160.0
            links.new(coords.outputs["Object"], weave.inputs["Vector"])
            if k == 0:
                first = weave
            else:
                both = nodes.new("ShaderNodeMath")
                both.operation = 'MULTIPLY'
                links.new(first.outputs["Fac"], both.inputs[0])
                links.new(weave.outputs["Fac"], both.inputs[1])
                links.new(both.outputs[0], bump.inputs["Height"])
        bump.inputs["Strength"].default_value = 0.35
        shader.inputs["Sheen Weight"].default_value = 0.25
    elif name.startswith("leather") or name in ("bone", "stone", "wood"):
        grain = nodes.new("ShaderNodeTexVoronoi")
        grain.inputs["Scale"].default_value = 220.0 if name.startswith("leather") else 60.0
        links.new(coords.outputs["Object"], grain.inputs["Vector"])
        mottle = nodes.new("ShaderNodeTexNoise")
        mottle.inputs["Scale"].default_value = 25.0
        links.new(coords.outputs["Object"], mottle.inputs["Vector"])
        height = nodes.new("ShaderNodeMath")
        height.operation = 'MULTIPLY_ADD'
        height.inputs[1].default_value = 0.4
        links.new(grain.outputs["Distance"], height.inputs[0])
        links.new(mottle.outputs["Fac"], height.inputs[2])
        bump.inputs["Strength"].default_value = 0.3
        links.new(height.outputs[0], bump.inputs["Height"])
        tint = nodes.new("ShaderNodeMix")
        tint.data_type = 'RGBA'
        links.new(mottle.outputs["Fac"], tint.inputs[0])
        links.new(darken.outputs[2], tint.inputs[6])
        tint.inputs[7].default_value = (color[0] * 1.5, color[1] * 1.4, color[2] * 1.3, 1.0)
        base = tint
        if name == "wood":
            rings = nodes.new("ShaderNodeTexWave")
            rings.bands_direction = 'Z'
            rings.inputs["Scale"].default_value = 30.0
            rings.inputs["Distortion"].default_value = 6.0
            links.new(coords.outputs["Object"], rings.inputs["Vector"])
            links.new(rings.outputs["Fac"], tint.inputs[0])
    elif name.startswith("gem"):
        shader.inputs["Emission Color"].default_value = (*color, 1.0)
        shader.inputs["Emission Strength"].default_value = 2.0
        shader.inputs["Coat Weight"].default_value = 1.0
    links.new(base.outputs[2], shader.inputs["Base Color"])
    return mat


# --- Icons -------------------------------------------------------------------------------------------

def _icon_pose(name, obj):
    """How the item lies in its icon: weapons slanted corner to corner, the rest turned a little to
    show their shape, all seen from the front and a little above."""
    if name in WEAPONS:
        obj.rotation_euler = Euler((0.0, math.radians(-45.0), 0.0))
    elif name in BOOTS:
        obj.rotation_euler = Euler((0.0, 0.0, math.radians(-35.0)))
    elif name in CHARMS:
        obj.rotation_euler = Euler((math.radians(-10.0), 0.0, math.radians(-15.0)))
    else:
        obj.rotation_euler = Euler((0.0, 0.0, math.radians(-22.0)))


def render_icon(name, obj):
    """The item alone in the dark, lit warm from the upper left with a cold light behind it, its
    whole shape filling the square."""
    scene = bpy.context.scene
    _icon_pose(name, obj)
    bpy.context.view_layer.update()
    corners = [obj.matrix_world @ Vector(corner) for corner in obj.bound_box]
    low = Vector((min(c.x for c in corners), min(c.y for c in corners), min(c.z for c in corners)))
    high = Vector((max(c.x for c in corners), max(c.y for c in corners), max(c.z for c in corners)))
    middle = (low + high) / 2.0
    tilt = math.radians(16.0)
    camera = bpy.data.objects.new("camera", bpy.data.cameras.new("camera"))
    camera.data.type = 'ORTHO'
    # Seen from the front (-Y), a little from above.
    direction = Vector((0.0, -math.cos(tilt), math.sin(tilt)))
    camera.location = middle + direction * 5.0
    camera.rotation_euler = direction.to_track_quat('Z', 'Y').to_euler()
    scene.collection.objects.link(camera)
    scene.camera = camera
    bpy.context.view_layer.update()
    # Fit: the box's corners in the camera's view, with a margin.
    view = camera.matrix_world.inverted()
    spread = 0.0
    for corner in corners:
        local = view @ corner
        spread = max(spread, abs(local.x), abs(local.y))
    camera.data.ortho_scale = spread * 2.0 * 1.14
    for light_name, location, energy, color, size in (("key", (-2.0, -3.0, 4.0), 900.0, (1.0, 0.86, 0.7), 3.0),
                                                       ("rim", (2.5, 3.0, 2.0), 700.0, (0.55, 0.65, 1.0), 2.0),
                                                       ("fill", (3.0, -3.5, 0.5), 150.0, (1.0, 0.95, 0.9), 4.0)):
        light = bpy.data.objects.new(light_name, bpy.data.lights.new(light_name, 'AREA'))
        light.data.energy = energy
        light.data.color = color
        light.data.size = size
        light.location = middle + Vector(location)
        light.rotation_euler = (middle - light.location).to_track_quat('-Z', 'Y').to_euler()
        scene.collection.objects.link(light)
    world = bpy.data.worlds.new("world")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.3, 0.29, 0.28, 1.0)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 1.0
    scene.world = world
    P.setup_cycles(96)
    scene.cycles.use_denoising = True
    scene.render.film_transparent = True
    scene.render.resolution_x = ICON_SIZE
    scene.render.resolution_y = ICON_SIZE
    scene.view_settings.view_transform = 'AgX'
    scene.view_settings.look = 'AgX - Medium High Contrast'
    path = ICONS % name.lower()
    os.makedirs(os.path.dirname(path), exist_ok=True)
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    print("ICON", path)


def main():
    global MODE
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    names = [arg for arg in args if not arg.startswith("--")] or list(BUILDERS)
    if "--export" in args:
        MODE = "export"
        for name in names:
            P.reset_scene()
            obj = BUILDERS[name]()
            path = EXPORT % name.lower()
            os.makedirs(os.path.dirname(path), exist_ok=True)
            P.export_gltf([obj], path)
            print("EXPORTED", path)
    if "--icons" in args:
        MODE = "icon"
        for name in names:
            P.reset_scene()
            render_icon(name, BUILDERS[name]())


if __name__ == "__main__":
    main()
