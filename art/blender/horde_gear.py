"""What the skeletons carry and wear besides their scanned shields: a longsword, a dagger, a bearded axe,
a nasal helm and a wool hood, built from simple shapes. skeleton.py rusts and dents them, cuts them down
to a few hundred triangles and swaps their materials for the army's own, so the materials here are only
names (steel, iron, leather, wood, ...). Everything stands at the origin the way an item does: weapons
with the middle of the grip there, pointing up +Z.
"""
import math

import bmesh
import bpy
from mathutils import Euler

from items import _object, box, finish, lathe, sphere, sweep


def paint(obj, name):
    """Names what a part is made of."""
    material = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    obj.data.materials.clear()
    obj.data.materials.append(material)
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


def _head_dome(z0, z1, radius):
    """A dome's profile from z0 (its rim) up to z1 (its crown)."""
    profile = []
    for k in range(9):
        t = k / 8.0
        angle = t * math.pi * 0.5
        profile.append((z0 + (z1 - z0) * math.sin(angle), radius * math.cos(angle) + 0.0005))
    return profile


def build_helm():
    """A nasal helm: an iron dome raised in a ridge front to back, a riveted band at the brow, a
    nasal guard, and a curtain of mail round the sides and back."""
    dome = lathe("dome", _head_dome(0.0, 0.24, 0.13), sides=40, caps=(False, False), solidify=0.008, subdivide=1)
    ridge = box("ridge", (0.016, 0.27, 0.016), location=(0.0, 0.0, 0.2), bevel=0.005)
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


def build_hood():
    """A wool hood: a cowl peaked at the back, open over the face, falling into a short cape."""
    profile = [(0.0, 0.3), (0.06, 0.26), (0.14, 0.17), (0.2, 0.13)] + _head_dome(0.2, 0.52, 0.15)[1:]

    def keep(x, y, z):
        return not (y < -0.06 and 0.24 < z < 0.44 and abs(x) < 0.105)

    hood = lathe("hood", profile, sides=40, caps=(False, False), keep=keep, solidify=0.012, subdivide=1)
    # The point at the back of the head.
    for vert in hood.data.vertices:
        if vert.co.z > 0.42:
            vert.co.y += (vert.co.z - 0.42) * 0.9
    return finish("Hood", [paint(hood, "cloth_brown")])
