"""What the powers throw about: real shapes for their effects, lit like everything else on the ground
instead of drawn on flat cards. Slabs of broken earth and lumps of rock, splinters of bone, ice
crystals, the Piercing Arrow's bolt, Soul Chain's hook and the Lindworm's head, body and tail. All of them go into one model,
models/fx/kit.gltf, each a mesh of its own named after its piece; scripts/fx/fx_shapes.gd takes them out of
it and shaders/fx/ dresses them, so they carry no materials. A vertex's color says what the shaders need to
know about the spot:
  red: how far up the piece it lies (0 at its foot, 1 at its tip), or on a slab how much it is ground
       (1) rather than broken earth (0)
  green: ambient occlusion
  blue: a value of its own for every piece of a cluster (a crystal), or the part of an arrow
       or hook (0 blade, 0.5 fittings, 1 grip or vanes), or how molten the serpent is there (0 crust, 1 fire)
The rocks and splinters are thrown as particles, whose tint multiplies the vertex colors: theirs are plain
occlusion.

blender --background --factory-startup --python art/blender/fx_kit.py -- [--export] [--render <file>]
--render lays the pieces out in rows, seen like in the game.
"""
import math
import os
import random
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Euler, Matrix, Vector, noise

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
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


# --- Steel --------------------------------------------------------------------------------------------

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


# --- The kit --------------------------------------------------------------------------------------------

# --- The Lindworm: it looks along +Z, its back to +Y ------------------------------------------------------

def loft(name, rings, sides=14, rough=0.02, blue=0.0, smooth=0.6, square=1.0):
    """A body through rings of (z, middle y, half width, half height above, half height below); square below 1 gives it
    corners, rough (m) breaks its surface."""
    bm = bmesh.new()
    made = []
    for z, y, wide, above, below in rings:
        ring = []
        for k in range(sides):
            a = math.tau * k / sides
            c, s = math.cos(a), math.sin(a)
            c, s = math.copysign(abs(c) ** square, c), math.copysign(abs(s) ** square, s)
            p = Vector((c * wide, y + s * (above if s > 0.0 else below), z))
            ring.append(bm.verts.new(p + noise.noise_vector(p * 5.0 + Vector((3.0, 1.0, 7.0))) * rough))
        made.append(ring)
    for low, high in zip(made, made[1:]):
        for k in range(sides):
            j = (k + 1) % sides
            bm.faces.new((low[k], low[j], high[j], high[k]))
    bm.faces.new(made[0][::-1])
    bm.faces.new(made[-1])
    bmesh.ops.triangulate(bm, faces=bm.faces)
    return finish(name, bm, blue=blue, smooth=smooth)


def horn(at, way, bend, length, girth, blue=0.0, sides=6, steps=6):
    """A horn, a tooth or a spike from `at` along way, bending toward bend."""
    bm = bmesh.new()
    way = Vector(way).normalized()
    here = Vector(at)
    rings = []
    for i in range(steps):
        share = i / (steps - 1)
        across = way.orthogonal().normalized()
        beside = way.cross(across)
        size = max(girth * (1.0 - share) ** 0.8, 0.004)
        rings.append([bm.verts.new(here + (across * math.cos(math.tau * k / sides) + beside * math.sin(math.tau * k / sides)) * size * rng.uniform(0.92, 1.08))
                      for k in range(sides)])
        way = (way + Vector(bend) * (1.0 / steps)).normalized()
        here = here + way * (length / (steps - 1))
    for low, high in zip(rings, rings[1:]):
        for k in range(sides):
            j = (k + 1) % sides
            bm.faces.new((low[k], low[j], high[j], high[k]))
    bm.faces.new(rings[0][::-1])
    bm.faces.new(rings[-1])
    return finish("horn", bm, blue=blue, smooth=0.7)


def ball(at, size, blue=0.0):
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=2, radius=1.0)
    for v in bm.verts:
        v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2])) + Vector(at)
    return finish("ball", bm, blue=blue, smooth=1.2)


def turned(objects, angle, about):
    """Turns pieces about the X axis through `about` (y, z)."""
    turn = Matrix.Translation((0.0, about[0], about[1])) @ Matrix.Rotation(angle, 4, 'X') @ Matrix.Translation((0.0, -about[0], -about[1]))
    for obj in objects:
        obj.data.transform(turn)
    return objects


def wyrm_head(name):
    """Its skull, about 1.7 m long from the neck to the snout: jaws wide open over a throat full of fire, brows drawn
    down over burning eyes, horns laid back along its neck."""
    pieces = [loft("skull", [(-0.25, 0.02, 0.36, 0.36, 0.26), (0.05, 0.06, 0.50, 0.42, 0.20), (0.36, 0.10, 0.52, 0.40, 0.14), (0.62, 0.10, 0.42, 0.34, 0.12),
                             (0.86, 0.07, 0.31, 0.25, 0.11), (1.12, 0.05, 0.26, 0.20, 0.10), (1.34, 0.03, 0.22, 0.19, 0.11), (1.46, 0.0, 0.13, 0.12, 0.09)],
                   rough=0.045, square=0.86)]
    jaw = [loft("jaw", [(-0.12, -0.24, 0.34, 0.10, 0.17), (0.20, -0.25, 0.44, 0.07, 0.18), (0.52, -0.25, 0.34, 0.05, 0.14), (0.84, -0.23, 0.24, 0.05, 0.11),
                        (1.10, -0.21, 0.19, 0.05, 0.11), (1.24, -0.19, 0.10, 0.05, 0.07)], rough=0.035, square=0.86)]
    for side in (-1.0, 1.0):
        # Brow, and the horns: a great one laid back, two lesser ones under it, spikes along the cheek.
        pieces.append(horn((side * 0.20, 0.42, 0.98), (side * 0.42, 0.10, -1.0), (side * 0.5, 0.35, 0.0), 0.62, 0.12))
        pieces.append(horn((side * 0.27, 0.36, 0.10), (side * 0.45, 0.62, -0.75), (side * 0.15, -0.55, -1.1), 1.35, 0.16, sides=7, steps=9))
        pieces.append(horn((side * 0.42, 0.18, 0.02), (side * 0.85, 0.25, -0.75), (0.0, 0.1, -1.0), 0.75, 0.11))
        pieces.append(horn((side * 0.45, -0.02, 0.10), (side * 0.95, -0.15, -0.6), (0.0, 0.0, -1.0), 0.50, 0.09))
        jaw.append(horn((side * 0.36, -0.32, 0.16), (side * 0.7, -0.5, -0.65), (0.0, 0.2, -0.8), 0.42, 0.08))
        jaw.append(horn((side * 0.12, -0.32, 1.02), (side * 0.25, -0.8, 0.1), (0.0, 0.0, -0.9), 0.30, 0.055))
        pieces.append(ball((side * 0.375, 0.235, 0.68), (0.075, 0.06, 0.12), blue=1.0))
        # Teeth, long at the front.
        for i in range(6):
            z = 0.46 + 0.17 * i
            wide = 0.40 - 0.2 * (i / 5.0) ** 0.8
            long = (0.12, 0.13, 0.15, 0.18, 0.27, 0.20)[i]
            pieces.append(horn((side * wide, -0.02, z), (side * 0.08, -1.0, -0.06), (0.0, 0.0, -0.5), long, 0.038, sides=5, steps=4))
            if i < 5:
                jaw.append(horn((side * (wide - 0.05), -0.20, z - 0.04), (side * 0.12, 1.0, -0.04), (0.0, 0.0, -0.5), long * 0.85, 0.034, sides=5, steps=4))
    pieces.append(horn((0.0, 0.20, 1.24), (0.0, 0.75, 0.25), (0.0, 0.0, -1.4), 0.34, 0.09))
    for i in range(3):
        pieces.append(horn((0.0, 0.42 - 0.03 * i, 0.55 - 0.27 * i), (0.0, 0.8, -0.6), (0.0, 0.0, -0.8), 0.24 + 0.07 * i, 0.075))
    pieces += turned(jaw, math.radians(27.0), (-0.12, 0.0))
    # What burns inside: the throat, and a tongue of fire that fills the jaws.
    pieces.append(ball((0.0, -0.17, 0.34), (0.30, 0.19, 0.46), blue=1.0))
    return join(pieces, name)


def wyrm_part(name, ridge):
    """A length of its body, 1 m from end to end: a core of fire in overlapping plates of black crust that stand off
    toward the tail, a spine ridge m high on its back."""
    pieces = [loft("core", [(z, 0.0, r, r, r) for z, r in ((-0.62, 0.30), (-0.3, 0.37), (0.0, 0.39), (0.3, 0.37), (0.62, 0.30))], sides=10, rough=0.03, blue=1.0)]
    count = 7
    for k in range(count):
        a = math.tau * (k + 0.5) / count + math.pi * 0.5 / count
        half = math.pi / count * 0.86
        bm = bmesh.new()
        grid = []
        length = rng.uniform(0.92, 1.12)
        for i in range(5):
            share = i / 4.0
            z = 0.5 - share * length
            out = 0.40 + 0.15 * share ** 1.4
            # Broad at the front, a blunt point at the back.
            wide = half * (1.0, 1.05, 1.0, 0.78, 0.30)[i]
            row = []
            for j in range(4):
                b = a + wide * (j / 1.5 - 1.0)
                lift = 0.035 * (1.0 - (j / 1.5 - 1.0) ** 2) + rng.uniform(-0.012, 0.012)
                row.append(Vector((math.cos(b) * (out + lift), math.sin(b) * (out + lift), z + rng.uniform(-0.02, 0.02))))
            grid.append(row)
        upper = [[bm.verts.new(p) for p in row] for row in grid]
        lower = [[bm.verts.new(Vector((p.x, p.y, 0.0)) * (1.0 - 0.10 / Vector((p.x, p.y)).length) + Vector((0.0, 0.0, p.z))) for p in row] for row in grid]
        for i in range(4):
            for j in range(3):
                bm.faces.new((upper[i][j], upper[i + 1][j], upper[i + 1][j + 1], upper[i][j + 1]))
                bm.faces.new((lower[i][j], lower[i][j + 1], lower[i + 1][j + 1], lower[i + 1][j]))
        rim = [(0, j) for j in range(4)] + [(i, 3) for i in range(1, 5)] + [(4, j) for j in (2, 1, 0)] + [(i, 0) for i in (3, 2, 1)]
        for p, q in zip(rim, rim[1:] + rim[:1]):
            bm.faces.new((upper[p[0]][p[1]], upper[q[0]][q[1]], lower[q[0]][q[1]], lower[p[0]][p[1]]))
        bmesh.ops.triangulate(bm, faces=bm.faces)
        pieces.append(finish("plate", bm, smooth=0.5))
    pieces.append(horn((0.0, 0.42, 0.18), (0.0, 0.9, -0.55), (0.0, -0.1, -0.9), ridge, 0.12, sides=5, steps=5))
    for side in (-1.0, 1.0):
        pieces.append(horn((side * 0.40, 0.16, 0.0), (side * 0.9, 0.2, -0.7), (0.0, 0.0, -0.8), ridge * 0.55, 0.075, sides=5, steps=4))
    return join(pieces, name)


def wyrm_tail(name):
    """Its last length, 1.6 m, drawn out to a barbed point."""
    pieces = [loft("tail", [(-1.1, 0.0, 0.02, 0.02, 0.02), (-0.7, 0.0, 0.10, 0.10, 0.10), (-0.25, 0.0, 0.22, 0.22, 0.22), (0.2, 0.0, 0.33, 0.33, 0.33), (0.5, 0.0, 0.38, 0.38, 0.38)],
                   sides=9, rough=0.035)]
    for z, long in ((0.2, 0.42), (-0.2, 0.36), (-0.55, 0.28)):
        pieces.append(horn((0.0, 0.3 + 0.25 * min(z, 0.0), z), (0.0, 0.9, -0.6), (0.0, 0.0, -0.9), long, 0.085, sides=5, steps=5))
        for side in (-1.0, 1.0):
            pieces.append(horn((side * (0.28 + 0.25 * min(z, 0.0)), 0.0, z), (side * 0.9, 0.0, -0.7), (0.0, 0.0, -0.9), long * 0.8, 0.07, sides=5, steps=4))
    return join(pieces, name)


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
    pieces = [rock("rock_a", (1.0, 0.8, 0.66), 7), rock("rock_b", (0.8, 1.0, 0.75), 8), rock("rock_c", (1.0, 0.7, 0.5), 7)]
    pieces += [slab("slab_a", 1.0, 1.1, 0.3), slab("slab_b", 1.0, 0.8, 0.34), slab("slab_c", 1.0, 1.35, 0.26)]
    pieces += [ice_cluster("ice_a", 4, 0.13), ice_cluster("ice_b", 3, 0.12), ice_cluster("ice_c", 5, 0.15)]
    pieces += [splinter("splinter_a", 1.0, 0.13, 0.05), splinter("splinter_b", 1.0, 0.1, -0.08)]
    pieces += [bolt(), hook()]
    pieces += [wyrm_head("wyrm_head"), wyrm_part("wyrm_a", 0.42), wyrm_part("wyrm_b", 0.62), wyrm_tail("wyrm_tail")]
    for obj in pieces:
        for other in pieces:
            other.hide_render = other != obj
        occlude(obj, 0.25)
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
        if obj.name.startswith("wyrm"):
            obj.rotation_euler = (math.radians(70.0), 0.0, math.radians(50.0))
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
