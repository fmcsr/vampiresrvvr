"""What the powers throw about: real shapes for their effects, lit like everything else on the ground
instead of drawn on flat cards. Slabs of broken earth and lumps of rock, splinters of bone and the great
ribs and skull of Bone Shield (scanned bones, bones.py), ice crystals, Sword Rain's greatsword, the
Piercing Arrow's bolt, Soul Chain's hook and the blade and hilt of the Whirlwind's chain. All of them go
into one model, models/fx/kit.gltf, each a mesh of its own named after its piece; scripts/fx/fx_shapes.gd
takes them out of it and shaders/fx/ dresses them, so they carry no materials. A vertex's color says what the shaders need to know about the spot:
  red: how far up the piece it lies (0 at its foot, 1 at its tip), or on a slab how much it is ground
       (1) rather than broken earth (0)
  green: ambient occlusion
  blue: a value of its own for every piece of a cluster (a crystal), or the part of a sword, arrow or
       hook (0 blade, 0.25 enamel, 0.5 fittings, 1 grip or vanes)
The rocks and splinters are thrown as particles, whose tint multiplies the vertex colors: theirs are plain
occlusion.

blender --background --factory-startup --python art/blender/fx_kit.py -- [--export] [--render <file>]
--render lays the pieces out in rows, seen like in the game.

The bones are BodyParts3D, (c) The Database Center for Life Science, licensed under CC Attribution 4.0
International: credit it wherever the game ships (see bones.py).
"""
import math
import os
import random
import re
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Euler, Matrix, Vector, noise

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bones as B  # noqa: E402
from stamp import stamp  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
EXPORT = os.path.join(ROOT, "models", "fx", "kit.gltf")

rng = random.Random(41)


# --- Shapes -------------------------------------------------------------------------------------------

def finish(name, bm, red=None, blue=0.0, smooth=None):
    """The bmesh as an object; red gives a vertex's height or part from its place. Edges sharper than
    smooth (radians) stay crisp; None keeps every face flat."""
    mesh = bpy.data.meshes.new(name)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    for polygon in mesh.polygons:
        polygon.use_smooth = smooth is not None
    if smooth is not None:
        mesh.set_sharp_from_angle(angle=smooth)
    colors = mesh.color_attributes.new("Color", 'FLOAT_COLOR', 'CORNER')
    values = np.ones((len(mesh.loops), 4), dtype=np.float32)
    low, high = min(v.co.z for v in mesh.vertices), max(v.co.z for v in mesh.vertices)
    for loop in mesh.loops:
        p = mesh.vertices[loop.vertex_index].co
        values[loop.index, 0] = red(p) if red else (p.z - low) / max(high - low, 0.001)
    values[:, 2] = blue
    colors.data.foreach_set("color", values.ravel())
    return obj


def join(objects, name):
    bpy.ops.object.select_all(action='DESELECT')
    for obj in objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    if len(objects) > 1:
        bpy.ops.object.join()
    obj = bpy.context.view_layer.objects.active
    obj.name = obj.data.name = name
    return obj


def cut(bm, point, normal):
    """Knocks off everything beyond a plane and closes the hole."""
    geometry = bm.verts[:] + bm.edges[:] + bm.faces[:]
    made = bmesh.ops.bisect_plane(bm, geom=geometry, plane_co=point, plane_no=normal, clear_outer=True)
    edges = [e for e in made["geom_cut"] if isinstance(e, bmesh.types.BMEdge)]
    if len(edges) > 2:
        bmesh.ops.contextual_create(bm, geom=edges)


# --- Rock and earth -----------------------------------------------------------------------------------

def rock(name, stretch, cuts):
    """A broken lump about 1 m across, all faces and corners: a ball with slices knocked off."""
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=2, radius=0.5)
    for v in bm.verts:
        v.co *= 1.0 + 0.16 * noise.noise(v.co * 2.6 + Vector((rng.uniform(0, 9),) * 3))
    for _ in range(cuts):
        normal = Vector((rng.gauss(0, 1), rng.gauss(0, 1), rng.gauss(0, 1))).normalized()
        cut(bm, normal * rng.uniform(0.26, 0.4), normal)
    for v in bm.verts:
        v.co = Vector((v.co.x * stretch[0], v.co.y * stretch[1], v.co.z * stretch[2]))
    bmesh.ops.triangulate(bm, faces=bm.faces)
    bmesh.ops.dissolve_limit(bm, angle_limit=0.32, verts=bm.verts, edges=bm.edges)
    bmesh.ops.triangulate(bm, faces=bm.faces)
    return finish(name, bm, blue=rng.random(), smooth=0.45)


def slab(name, long, wide, thick):
    """A slab of trodden ground torn up in one piece: flat on top with a crumbled rim, ragged and
    tapering beneath. Its hinge, the edge it tips up from, lies along Y through the origin; the slab
    reaches out along +X."""
    count = 13
    rim = []
    for k in range(count):
        a = math.tau * k / count
        reach = 1.0 / max(abs(math.cos(a)), abs(math.sin(a))) ** 0.72 * rng.uniform(0.8, 1.06)
        rim.append(Vector((math.cos(a) * long * 0.5 * reach, math.sin(a) * wide * 0.5 * reach)))
    middle = Vector((long * 0.5, 0.0))
    bm = bmesh.new()
    levels = [(0.0, 0.66, 0.0), (0.0, 0.93, 0.012), (-0.045, 1.0, 0.02), (-0.5 * thick, 0.92, 0.07), (-thick, 0.62, 0.1)]
    rings = []
    for depth, size, rough in levels:
        ring = []
        for p in rim:
            at = middle + p * size
            z = depth + (0.035 * noise.noise(Vector((at.x * 3.0, at.y * 3.0, 2.0 + long))) if depth == 0.0 else 0.0)
            ring.append(bm.verts.new((at.x + rng.uniform(-rough, rough), at.y + rng.uniform(-rough, rough), z + rng.uniform(-rough, rough) * 0.6)))
        rings.append(ring)
    top = bm.verts.new((middle.x, middle.y, 0.02))
    under = bm.verts.new((middle.x, middle.y, -thick * 1.12))
    for k in range(count):
        j = (k + 1) % count
        bm.faces.new((top, rings[0][k], rings[0][j]))
        bm.faces.new((under, rings[-1][j], rings[-1][k]))
        for upper, lower in zip(rings, rings[1:]):
            bm.faces.new((upper[k], lower[k], lower[j], upper[j]))
    bmesh.ops.triangulate(bm, faces=bm.faces)
    obj = finish(name, bm, red=lambda p: 1.0 if p.z > -0.03 else 0.0, blue=rng.random(), smooth=0.6)
    return obj


# --- Ice ----------------------------------------------------------------------------------------------

def crystal(height, girth, lean=(0.0, 0.0), at=(0.0, 0.0), blue=0.0):
    """One ice crystal: an uneven six-sided shaft that narrows a little, cut to a slanting chisel point."""
    sides = 6
    bm = bmesh.new()
    turn, radii = rng.uniform(0.0, math.tau), [rng.uniform(0.72, 1.18) for _ in range(sides)]
    rings = []
    for t, size in ((-0.12, 1.0), (0.0, 1.0), (0.42, 0.88), (0.76, 0.66)):
        ring = []
        for k in range(sides):
            a = turn + math.tau * k / sides
            slant = 0.09 * math.sin(a + 1.0) if t > 0.7 else 0.0
            ring.append(bm.verts.new((math.cos(a) * girth * radii[k] * size, math.sin(a) * girth * radii[k] * size, (t + slant) * height)))
        rings.append(ring)
    tip = bm.verts.new((girth * rng.uniform(-0.25, 0.25), girth * rng.uniform(-0.25, 0.25), height))
    for lower, upper in zip(rings, rings[1:]):
        for k in range(sides):
            j = (k + 1) % sides
            bm.faces.new((lower[k], lower[j], upper[j], upper[k]))
    for k in range(sides):
        bm.faces.new((rings[-1][k], rings[-1][(k + 1) % sides], tip))
    obj = finish("crystal", bm, red=lambda p: max(0.0, min(1.0, p.z / height)), blue=blue)
    obj.data.transform(Matrix.Translation((at[0], at[1], 0.0)) @ Euler((lean[1], lean[0], 0.0)).to_matrix().to_4x4())
    return obj


def ice_cluster(name, count, spread):
    """A tall crystal about 1 m high with lesser ones leaning away from its foot."""
    parts = [crystal(1.0, 0.135, (rng.uniform(-0.06, 0.06), rng.uniform(-0.06, 0.06)), blue=rng.random())]
    for k in range(count):
        a = math.tau * (k + rng.uniform(-0.25, 0.25)) / count
        out = Vector((math.cos(a), math.sin(a)))
        size, lean = rng.uniform(0.3, 0.68), rng.uniform(0.32, 0.75)
        parts.append(crystal(size, rng.uniform(0.07, 0.115), (out.x * lean, -out.y * lean), out * spread * rng.uniform(0.7, 1.2), rng.random()))
    return join(parts, name)


# --- Bone ---------------------------------------------------------------------------------------------

def splinter(name, long, girth, bend):
    """A shard of a broken long bone, 1 m long lengthwise along Z: split along its length, jagged at both ends."""
    bm = bmesh.new()
    sides, rings = 5, []
    for t, size in ((0.0, 0.18), (0.14, 0.75), (0.45, 1.0), (0.72, 0.8), (0.93, 0.3)):
        ring = []
        for k in range(sides):
            a = math.tau * k / sides
            flat = 0.55 if math.sin(a) > 0.0 else 1.0
            ring.append(bm.verts.new((math.cos(a) * girth * size * rng.uniform(0.8, 1.2) + bend * math.sin(math.pi * t),
                                      math.sin(a) * girth * size * flat, (t - 0.5 + rng.uniform(-0.04, 0.04)) * long)))
        rings.append(ring)
    tip = bm.verts.new((rng.uniform(-0.3, 0.3) * girth, 0.0, 0.53 * long))
    for lower, upper in zip(rings, rings[1:]):
        for k in range(sides):
            j = (k + 1) % sides
            bm.faces.new((lower[k], lower[j], upper[j], upper[k]))
    for k in range(sides):
        bm.faces.new((rings[-1][k], rings[-1][(k + 1) % sides], tip))
    bm.faces.new(rings[0][::-1])
    bmesh.ops.triangulate(bm, faces=bm.faces)
    return finish(name, bm, blue=rng.random(), smooth=0.7)


def scanned():
    """The scan's bones the kit uses, everything else thrown away."""
    finer = [("rib$", 260), ("tooth", 26), ("Mandible", 900), ("maxilla", 620), ("Frontal|parietal", 560), ("temporal", 360), ("Occipital", 320),
             ("zygomatic", 300), ("Sphenoid|Ethmoid", 240), ("nasal|lacrimal|palatine|Vomer|concha", 60)]
    B.TRIANGLES[:0] = finer
    found = B.load(1.0, light_skull=True)
    del B.TRIANGLES[:len(finer)]
    return found


def rib(found, name, bone):
    """A great rib standing like a claw, 1 m from foot to tip: its foot (the end at the spine) on the origin,
    its tip above it, bowed out along +X."""
    obj = found[bone]
    points = np.array([v.co for v in obj.data.vertices])
    # The end at the spine is the thick one with the head on it; the two ends are the points furthest apart.
    middle = points.mean(axis=0)
    first = points[np.argmax(((points - middle) ** 2).sum(axis=1))]
    second = points[np.argmax(((points - first) ** 2).sum(axis=1))]
    foot, tip = sorted((first, second), key=lambda p: -p[1] if points[:, 1].mean() < 0 else p[1])
    foot, tip = Vector(foot), Vector(tip)
    up = (tip - foot)
    length = up.length
    up.normalize()
    bow = Vector(middle) - (foot + tip) * 0.5
    bow = (bow - up * bow.dot(up)).normalized()
    side = up.cross(bow)
    stand = Matrix((bow, side, up)).to_4x4()
    obj.data.transform(Matrix.Scale(1.0 / length, 4) @ stand @ Matrix.Translation(-foot))
    # A scan's rib is a hand's breadth thick next to its length only if it's fattened: these are seen from far.
    return dress(obj, name, thicken=0.009)


def dress(obj, name, thicken=0.0):
    mesh = obj.data
    obj.name = mesh.name = name
    if thicken:
        mesh.update()
        normals = [v.normal.copy() for v in mesh.vertices]
        for v, n in zip(mesh.vertices, normals):
            v.co += n * thicken
    for polygon in mesh.polygons:
        polygon.use_smooth = True
    mesh.materials.clear()
    for old in list(mesh.color_attributes):
        mesh.color_attributes.remove(old)
    colors = mesh.color_attributes.new("Color", 'FLOAT_COLOR', 'CORNER')
    low, high = min(v.co.z for v in mesh.vertices), max(v.co.z for v in mesh.vertices)
    values = np.ones((len(mesh.loops), 4), dtype=np.float32)
    for loop in mesh.loops:
        values[loop.index, 0] = (mesh.vertices[loop.vertex_index].co.z - low) / (high - low)
    values[:, 2] = rng.random()
    colors.data.foreach_set("color", values.ravel())
    return obj


def skull(found):
    """The skull and the jaw, each an object of its own so the jaw can drop: 1 m tall together, looking along
    -Y (the game's +Z), the skull's middle on the origin; the jaw hangs from its hinge."""
    head = [obj for name, obj in found.items() if re.search("|".join(B.SKULL + B.SKULL_SIDES) + "|upper .* tooth", name)]
    chin = [obj for name, obj in found.items() if name == "Mandible" or re.search("lower .* tooth", name)]
    points = np.concatenate([np.array([v.co for v in obj.data.vertices]) for obj in head + chin])
    low, high = points.min(axis=0), points.max(axis=0)
    front = np.array([v.co for v in found["Mandible"].data.vertices])
    teeth = np.concatenate([np.array([v.co for v in obj.data.vertices]) for obj in chin if "tooth" in obj.name.lower()] or [front])
    looks = 1.0 if teeth[:, 1].mean() > points[:, 1].mean() else -1.0
    turn = Matrix.Rotation(math.pi if looks > 0.0 else 0.0, 4, 'Z')
    size = 1.0 / (high[2] - low[2])
    place = Matrix.Scale(size, 4) @ turn @ Matrix.Translation(-Vector((low + high) * 0.5))
    for obj in head + chin:
        obj.data.transform(place)
        obj.data.materials.clear()
    head, chin = join(head, "skull"), join(chin, "jaw")
    # The jaw turns about the joints at its two upper back corners.
    back = np.array([v.co for v in chin.data.vertices])
    joint = back[np.argsort(-back[:, 2] - back[:, 1] * 0.8 * 1.0)[:20]].mean(axis=0)
    hinge = Vector((0.0, joint[1], joint[2]))
    chin.data.transform(Matrix.Translation(-hinge))
    dress(head, "skull", 0.004)
    dress(chin, "jaw", 0.004)
    print("JAW HINGE (game axes) %.3f %.3f %.3f" % (hinge.x, hinge.z, -hinge.y))
    return [head, chin]


# --- Steel --------------------------------------------------------------------------------------------

def greatsword():
    """An old headsman's sword, point down on the origin and pommel up, 1.9 m long: a broad blade with a
    fuller down its middle, a cross whose arms flare and droop toward the blade, a bound grip and a heavy
    pommel."""
    parts = []
    bm = bmesh.new()
    rings, steps, length = [], 16, 1.36
    for k in range(steps + 1):
        t = k / steps
        z = 0.1 + (length - 0.1) * t
        w = 0.058 + 0.02 * t
        if t < 0.12:
            w *= 0.62 + 0.38 * (t / 0.12) ** 0.6
        thick = 0.011 + 0.006 * t
        fuller = max(0.0, min(1.0, (t - 0.3) / 0.12)) * 0.62
        ring = []
        for x, y in ((1.0, 0.0), (0.6, 0.72), (0.3, 1.0), (0.14, 1.0 - fuller), (-0.14, 1.0 - fuller), (-0.3, 1.0), (-0.6, 0.72),
                     (-1.0, 0.0), (-0.6, -0.72), (-0.3, -1.0), (-0.14, -1.0 + fuller), (0.14, -1.0 + fuller), (0.3, -1.0), (0.6, -0.72)):
            nick = rng.uniform(-0.0035, 0.0015) if abs(x) == 1.0 and rng.random() < 0.5 else 0.0
            ring.append(bm.verts.new((x * (w + nick), y * thick, z)))
        rings.append(ring)
    tip = bm.verts.new((0.0, 0.0, 0.0))
    sides = len(rings[0])
    for lower, upper in zip(rings, rings[1:]):
        for k in range(sides):
            j = (k + 1) % sides
            bm.faces.new((lower[k], lower[j], upper[j], upper[k]))
    for k in range(sides):
        bm.faces.new((rings[0][(k + 1) % sides], rings[0][k], tip))
    bmesh.ops.triangulate(bm, faces=bm.faces)
    red = lambda p: p.z / 1.9
    parts.append(finish("blade", bm, red=red, blue=0.0, smooth=0.5))

    def tube(points, radii, sides=8, blue=0.5, squash=1.0):
        bm = bmesh.new()
        rings = []
        for (x, z), r in zip(points, radii):
            rings.append([bm.verts.new((x, math.cos(math.tau * k / sides) * r * squash, z + math.sin(math.tau * k / sides) * r)) for k in range(sides)])
        for a, b in zip(rings, rings[1:]):
            for k in range(sides):
                bm.faces.new((a[k], a[(k + 1) % sides], b[(k + 1) % sides], b[k]))
        bm.faces.new(rings[0][::-1])
        bm.faces.new(rings[-1])
        return finish("tube", bm, red=red, blue=blue, smooth=0.6)

    def lathe(profile, sides=8, blue=0.5, squash=1.0):
        bm = bmesh.new()
        rings = [[bm.verts.new((math.cos(math.tau * k / sides) * r, math.sin(math.tau * k / sides) * r * squash, z)) for k in range(sides)] for r, z in profile]
        for a, b in zip(rings, rings[1:]):
            for k in range(sides):
                bm.faces.new((a[k], a[(k + 1) % sides], b[(k + 1) % sides], b[k]))
        bm.faces.new(rings[0][::-1])
        bm.faces.new(rings[-1])
        return finish("lathe", bm, red=red, blue=blue, smooth=0.6)

    for side in (-1.0, 1.0):
        arm = [(side * x, 1.4 - 0.1 * (x / 0.27) ** 2.2) for x in (0.0, 0.07, 0.14, 0.2, 0.25, 0.285)]
        parts.append(tube(arm, [0.034, 0.026, 0.022, 0.024, 0.034, 0.02], squash=0.8))
    parts.append(lathe([(0.05, 1.36), (0.062, 1.385), (0.062, 1.425), (0.045, 1.45)], squash=0.62))
    wrap = []
    for k in range(9):
        z = 1.45 + 0.29 * k / 8
        wrap += [(0.0235, z), (0.0275, z + 0.018)]
    parts.append(lathe(wrap, blue=1.0))
    parts.append(lathe([(0.02, 1.758), (0.052, 1.785), (0.066, 1.825), (0.052, 1.868), (0.016, 1.9)], blue=0.5, squash=0.72))
    return join(parts, "greatsword")


def bolt():
    """The Piercing Arrow: a long war arrow flying along -Y (the game's +Z turned by the script), its point on
    the origin, 1 m from point to nock: a narrow armor-piercing head, a slim shaft and three ragged vanes."""
    parts = []
    red = lambda p: 1.0 - p.y

    def lathe(profile, sides, blue, turn=0.0):
        bm = bmesh.new()
        rings = [[bm.verts.new((math.cos(turn + math.tau * k / sides) * r, y, math.sin(turn + math.tau * k / sides) * r)) for k in range(sides)] for r, y in profile]
        for a, b in zip(rings, rings[1:]):
            for k in range(sides):
                bm.faces.new((a[k], b[k], b[(k + 1) % sides], a[(k + 1) % sides]))
        bm.faces.new(rings[-1])
        bm.faces.new(rings[0][::-1])
        return finish("part", bm, red=red, blue=blue, smooth=0.5)
    parts.append(lathe([(0.001, 0.0), (0.02, 0.09), (0.026, 0.16), (0.012, 0.2), (0.012, 0.23)], 4, 0.0))
    parts.append(lathe([(0.0085, 0.2), (0.0085, 1.0)], 6, 0.5))
    for k in range(3):
        a = math.tau * k / 3
        out = Vector((math.cos(a), 0.0, math.sin(a)))
        bm = bmesh.new()
        edge = [(0.008, 0.74), (0.045, 0.83), (0.052, 0.9), (0.04, 0.97), (0.008, 0.965)]
        bm.faces.new([bm.verts.new(out * r + Vector((0.0, y, 0.0))) for r, y in edge])
        parts.append(finish("vane", bm, red=red, blue=1.0))
    return join(parts, "bolt")


def hook():
    """The head of Soul Chain's chains, a barbed grapnel 1 m long flying like the bolt: an eye for the chain, a
    shank, a spear point and three hooks bent back from it."""
    red = lambda p: 1.0 - p.y
    parts = []

    def tube(points, radii, sides, blue):
        bm = bmesh.new()
        rings = []
        for k, (p, r) in enumerate(zip(points, radii)):
            along = (points[min(k + 1, len(points) - 1)] - points[max(k - 1, 0)]).normalized()
            x = along.cross(Vector((0.31, 0.2, 0.93))).normalized()
            y = along.cross(x)
            rings.append([bm.verts.new(p + (x * math.cos(math.tau * i / sides) + y * math.sin(math.tau * i / sides)) * r) for i in range(sides)])
        for a, b in zip(rings, rings[1:]):
            for i in range(sides):
                bm.faces.new((a[i], a[(i + 1) % sides], b[(i + 1) % sides], b[i]))
        bm.faces.new(rings[0][::-1])
        bm.faces.new(rings[-1])
        return finish("part", bm, red=red, blue=blue, smooth=0.7)
    parts.append(tube([Vector((0.0, y, 0.0)) for y in (0.0, 0.16, 0.3, 0.36, 0.95)], [0.004, 0.06, 0.085, 0.045, 0.04], 4, 0.0))
    for k in range(3):
        a = math.tau * k / 3
        out = Vector((math.cos(a), 0.0, math.sin(a)))
        bend = [(0.03, 0.78), (0.2, 0.7), (0.31, 0.5), (0.3, 0.27), (0.37, 0.12)]
        parts.append(tube([out * r + Vector((0.0, y, 0.0)) for r, y in bend], [0.045, 0.05, 0.045, 0.05, 0.004], 5, 0.0))
    return join(parts, "hook")


# --- The Whirlwind's chained blade ---------------------------------------------------------------------

ENAMEL = 0.25


def rod(points, radii, sides, red, blue, closed=False):
    """A round bar through points (a ring, closed), as thick as radii say (one number: all the way)."""
    count = len(points)
    radii = [radii] * count if isinstance(radii, float) else radii
    bm = bmesh.new()
    rings, side = [], None
    for k, (p, r) in enumerate(zip(points, radii)):
        ahead = points[(k + 1) % count] if closed else points[min(k + 1, count - 1)]
        behind = points[k - 1] if closed else points[max(k - 1, 0)]
        along = (ahead - behind).normalized()
        if side is None:
            side = along.cross(Vector((0.13, 0.31, 0.94))).normalized()
        side = (side - along * side.dot(along)).normalized()
        up = along.cross(side)
        rings.append([bm.verts.new(p + (side * math.cos(math.tau * i / sides) + up * math.sin(math.tau * i / sides)) * r) for i in range(sides)])
    for k in range(count if closed else count - 1):
        a, b = rings[k], rings[(k + 1) % count]
        for i in range(sides):
            bm.faces.new((a[i], a[(i + 1) % sides], b[(i + 1) % sides], b[i]))
    if not closed:
        bm.faces.new(rings[0][::-1])
        bm.faces.new(rings[-1])
    return finish("rod", bm, red=red, blue=blue, smooth=0.7)


def dart():
    """The blade on the Whirlwind's chain, a piece of the longsword on its own: flying like the bolt and 1 m
    long, a slim leaf with a ridge down its middle, a small guard swept toward the point, a collar inlaid
    with red enamel and an eye with a ring for the chain."""
    red = lambda p: 1.0 - p.y
    parts = []
    bm = bmesh.new()
    leaf = [(0.05, 0.024, 0.010), (0.13, 0.050, 0.018), (0.22, 0.071, 0.024), (0.31, 0.081, 0.028), (0.39, 0.078, 0.030),
            (0.47, 0.062, 0.031), (0.54, 0.043, 0.031), (0.6, 0.034, 0.031)]
    rings = []
    for y, wide, thick in leaf:
        # Hollow ground: from the ridge the faces dip toward the edges.
        rings.append([bm.verts.new((x * wide, y, z * thick)) for x, z in
                      ((1.0, 0.0), (0.72, 0.17), (0.3, 0.48), (0.0, 1.0), (-0.3, 0.48), (-0.72, 0.17), (-1.0, 0.0), (-0.72, -0.17),
                       (-0.3, -0.48), (0.0, -1.0), (0.3, -0.48), (0.72, -0.17))])
    tip = bm.verts.new((0.0, 0.0, 0.0))
    sides = len(rings[0])
    for a, b in zip(rings, rings[1:]):
        for k in range(sides):
            bm.faces.new((a[k], a[(k + 1) % sides], b[(k + 1) % sides], b[k]))
    for k in range(sides):
        bm.faces.new((rings[0][(k + 1) % sides], rings[0][k], tip))
    bm.faces.new(rings[-1])
    parts.append(finish("leaf", bm, red=red, blue=0.0, smooth=0.3))
    for side in (-1.0, 1.0):
        arm = [Vector((side * x, y, 0.0)) for x, y in ((0.02, 0.625), (0.075, 0.612), (0.12, 0.575), (0.148, 0.515), (0.158, 0.47))]
        parts.append(rod(arm, [0.034, 0.026, 0.022, 0.02, 0.005], 6, red, 0.5))
    parts.append(rod([Vector((0.0, y, 0.0)) for y in (0.585, 0.605, 0.7, 0.72)], [0.036, 0.05, 0.047, 0.03], 8, red, 0.5))
    for side in (-1.0, 1.0):
        bm = bmesh.new()
        bmesh.ops.create_uvsphere(bm, u_segments=10, v_segments=6, radius=0.034)
        for v in bm.verts:
            v.co = Vector((v.co.x, v.co.y * 1.15 + 0.653, v.co.z * 0.6 + side * 0.042))
        parts.append(finish("bead", bm, red=red, blue=ENAMEL, smooth=1.0))
    parts.append(rod([Vector((0.0, y, 0.0)) for y in (0.71, 0.76, 0.83)], [0.028, 0.022, 0.026], 6, red, 0.5))
    ring = [Vector((math.sin(math.tau * k / 14) * 0.068, 0.9 + math.cos(math.tau * k / 14) * 0.078, 0.0)) for k in range(14)]
    parts.append(rod(ring, 0.021, 6, red, 0.5, closed=True))
    return join(parts, "dart")


def hilt():
    """What stays in the hand of the weapon that turned into the chain: the longsword's grip and its wheel
    pommel with red enamel, and over the stub of its guard a swivel with the ring the chain runs from. Life
    size, the middle of the grip on the origin like every weapon's, the chain's end up (+Z)."""
    red = lambda p: (p.z + 0.125) / 0.27
    parts = []

    def turned(profile, sides, blue, flat=0.82):
        obj = rod([Vector((0.0, 0.0, z)) for _r, z in profile], [r for r, _z in profile], sides, red, blue)
        for v in obj.data.vertices:
            v.co.y *= flat
        return obj
    cord = []
    for k in range(12):
        z = -0.064 + 0.128 * k / 11
        r = 0.0152 + 0.0022 * math.sin(math.pi * k / 11)
        cord += [(r - 0.0018, z - 0.0035), (r + 0.0006, z + 0.002)]
    parts.append(turned(cord, 12, 1.0))
    for z in (-0.069, 0.07):
        parts.append(turned([(0.0135, z - 0.005), (0.0185, z - 0.003), (0.0185, z + 0.003), (0.0135, z + 0.005)], 12, 0.5))
    # The wheel pommel, its flat sides ahead and behind.
    parts.append(rod([Vector((0.0, y, -0.097)) for y in (-0.0145, -0.011, 0.011, 0.0145)], [0.021, 0.0275, 0.0275, 0.021], 10, red, 0.5))
    for side in (-1.0, 1.0):
        bm = bmesh.new()
        bmesh.ops.create_uvsphere(bm, u_segments=12, v_segments=6, radius=0.0145)
        for v in bm.verts:
            v.co = Vector((v.co.x, v.co.y * 0.42 + side * 0.0135, v.co.z - 0.097))
        parts.append(finish("inlay", bm, red=red, blue=ENAMEL, smooth=1.0))
        arm = [Vector((side * x, 0.0, z)) for x, z in ((0.004, 0.083), (0.03, 0.086), (0.05, 0.095), (0.06, 0.109))]
        parts.append(rod(arm, [0.0125, 0.0092, 0.0078, 0.0028], 7, red, 0.5))
    parts.append(turned([(0.014, 0.076), (0.0185, 0.081), (0.0175, 0.093), (0.0095, 0.099), (0.0075, 0.108), (0.0095, 0.112)], 10, 0.5, 1.0))
    ring = [Vector((math.sin(math.tau * k / 12) * 0.0165, 0.0, 0.126 + math.cos(math.tau * k / 12) * 0.0185)) for k in range(12)]
    parts.append(rod(ring, 0.0052, 6, red, 0.5, closed=True))
    return join(parts, "hilt")


# --- The kit --------------------------------------------------------------------------------------------

def occlude(obj, distance):
    """Bakes the occlusion of a piece standing alone into its green."""
    scene, mesh = bpy.context.scene, obj.data
    baked = mesh.color_attributes.new("Occlusion", 'FLOAT_COLOR', 'CORNER')
    mesh.color_attributes.active_color = baked
    scene.world.light_settings.distance = distance
    bpy.ops.object.select_all(action='DESELECT')
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.bake(type='AO', target='VERTEX_COLORS')
    light = np.empty(len(mesh.loops) * 4, dtype=np.float32)
    mesh.color_attributes["Occlusion"].data.foreach_get("color", light)
    mesh.color_attributes.remove(mesh.color_attributes["Occlusion"])
    colors = mesh.color_attributes["Color"]
    values = np.empty(len(mesh.loops) * 4, dtype=np.float32)
    colors.data.foreach_get("color", values)
    depth = np.clip(light.reshape(-1, 4)[:, 0], 0.0, 1.0)
    if obj.name.startswith(("rock", "splinter")):
        values.reshape(-1, 4)[:, :3] = depth[:, None]
    values.reshape(-1, 4)[:, 1] = depth
    colors.data.foreach_set("color", values)
    mesh.color_attributes.active_color = colors


def build():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.world = bpy.data.worlds.new("world")
    scene.render.engine = 'CYCLES'
    scene.cycles.samples = 32
    found = scanned()
    pieces = [rib(found, "rib_a", "Right fifth rib"), rib(found, "rib_b", "Right seventh rib"), rib(found, "rib_c", "Left fourth rib")]
    pieces += skull(found)
    for obj in [o for o in scene.objects if o not in pieces]:
        bpy.data.objects.remove(obj)
    pieces += [rock("rock_a", (1.0, 0.8, 0.66), 7), rock("rock_b", (0.8, 1.0, 0.75), 8), rock("rock_c", (1.0, 0.7, 0.5), 7)]
    pieces += [slab("slab_a", 1.0, 1.1, 0.3), slab("slab_b", 1.0, 0.8, 0.34), slab("slab_c", 1.0, 1.35, 0.26)]
    pieces += [ice_cluster("ice_a", 4, 0.13), ice_cluster("ice_b", 3, 0.12), ice_cluster("ice_c", 5, 0.15)]
    pieces += [splinter("splinter_a", 1.0, 0.13, 0.05), splinter("splinter_b", 1.0, 0.1, -0.08)]
    pieces += [greatsword(), bolt(), hook(), dart(), hilt()]
    for obj in pieces:
        for other in pieces:
            other.hide_render = other != obj
        occlude(obj, 0.03 if obj.name == "hilt" else 0.25)
        print("PIECE %-12s %5d triangles  %.2f x %.2f x %.2f m" % (obj.name, sum(len(p.vertices) - 2 for p in obj.data.polygons), *obj.dimensions))
    for obj in pieces:
        obj.hide_render = False
    return pieces


def render(pieces, path):
    """The pieces side by side, half as grey clay, seen from the game's camera."""
    scene = bpy.context.scene
    clay = bpy.data.materials.new("clay")
    clay.use_nodes = True
    nodes = clay.node_tree
    color = nodes.nodes.new('ShaderNodeVertexColor')
    color.layer_name = "Color"
    split = nodes.nodes.new('ShaderNodeSeparateColor')
    nodes.links.new(color.outputs['Color'], split.inputs['Color'])
    nodes.links.new(split.outputs['Green'], nodes.nodes['Principled BSDF'].inputs['Base Color'])
    for k, obj in enumerate(pieces):
        obj.data.materials.append(clay)
        obj.location = ((k % 6) * 1.7, -(k // 6) * 2.2, 0.0)
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", 'SUN'))
    sun.data.energy = 3.0
    sun.rotation_euler = (0.7, 0.35, 0.0)
    scene.collection.objects.link(sun)
    scene.world.color = (0.25, 0.27, 0.32)
    camera = bpy.data.objects.new("camera", bpy.data.cameras.new("camera"))
    camera.data.type = 'ORTHO'
    camera.data.ortho_scale = 11.0
    camera.rotation_euler = (math.radians(55.0), 0.0, 0.0)
    camera.location = Vector((4.3, -3.0, 0.4)) + camera.rotation_euler.to_matrix() @ Vector((0.0, 0.0, 20.0))
    scene.collection.objects.link(camera)
    scene.camera = camera
    scene.render.resolution_x, scene.render.resolution_y = 1600, 1100
    scene.cycles.samples = 24
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    pieces = build()
    if "--export" in args:
        os.makedirs(os.path.dirname(EXPORT), exist_ok=True)
        bpy.ops.object.select_all(action='DESELECT')
        for obj in pieces:
            obj.select_set(True)
        bpy.ops.export_scene.gltf(filepath=EXPORT, export_format='GLTF_SEPARATE', use_selection=True, export_yup=True, export_materials='NONE',
                                  export_texcoords=False, export_vertex_color='ACTIVE', export_active_vertex_color_when_no_material=True,
                                  export_animations=False)
        stamp(EXPORT)
    if "--render" in args:
        render(pieces, args[args.index("--render") + 1])


if __name__ == "__main__":
    main()
