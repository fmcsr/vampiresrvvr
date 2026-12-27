"""Fur on the hero's gear: cards of hair (hero_hair.Locks) laid over a shape the way fur grows on it, and
the kind of piece that wears them.

The cards aren't baked. They wear the pelts' own pictures (hero_hair.pelt) and join the finished mesh with
a material of their own, one for each kind of fur whatever it's on.
"""
import random

import bpy

import boss_gear as W
import hero_coat as C
import hero_gear as G
import hero_hair as T
import painted as P

# Linear colors: at the roots, along the wisps, at their tips, and the odd ones among them. A gray wolf's
# (hero_armor.PELT, the one on his cloak), a brown bear's and a shaggy goat's.
KINDS = {
    "Fur": ((0.0085, 0.0078, 0.0072), (0.033, 0.0295, 0.026), (0.088, 0.079, 0.068), (0.13, 0.12, 0.105)),
    "Bear": ((0.0045, 0.0028, 0.0019), (0.0165, 0.0089, 0.005), (0.046, 0.0255, 0.0135), (0.07, 0.043, 0.024)),
    "Goat": ((0.0135, 0.0098, 0.0068), (0.062, 0.047, 0.032), (0.145, 0.118, 0.085), (0.075, 0.048, 0.028)),
}


def worn(kind):
    return T.material(kind, KINDS[kind], T.pelt)


def _blunt(steps):
    """How wide a card is at its tip: spread out, but no more than its few triangles can take, or the hairs
    drawn on it kink where they meet."""
    return 1.9 if steps > 2 else 1.15


def scatter(shape, count, keep, rng, apart=0.0):
    """Up to count places on a mesh where keep(place, normal) is true, each with the normal there."""
    faces, areas, total = [], [], 0.0
    for polygon in shape.data.polygons:
        if keep(polygon.center, polygon.normal):
            total += polygon.area
            faces.append(polygon)
            areas.append(total)
    chosen = []
    for _try in range(count * (12 if apart else 1)):
        if len(chosen) >= count or not faces:
            break
        at, low, high = rng.uniform(0.0, total), 0, len(areas) - 1
        while low < high:
            middle = (low + high) // 2
            low, high = (middle + 1, high) if areas[middle] < at else (low, middle)
        corners = [shape.data.vertices[index].co for index in faces[low].vertices]
        a, (b, c) = corners[0], rng.choice(list(zip(corners[1:], corners[2:])))
        u, v = rng.random(), rng.random()
        if u + v > 1.0:
            u, v = 1.0 - u, 1.0 - v
        point = a + (b - a) * u + (c - a) * v
        if not apart or all((point - other).length > apart for other, _normal in chosen):
            chosen.append((point, faces[low].normal.copy()))
    return chosen


def coat(shape, kind, flow, count, long, wide, up, keep=lambda p, n: True, size=lambda p: 1.0, steps=3, apart=0.0, tree=None, free=0.012, seed=1, name="tufts"):
    """Fur over a mesh, or over the part of it where keep(place, normal) is true: count cards rooted all
    over it, each lying along flow(place, normal). long, wide and up (how far its tip stands off what it
    lies on) are each between two limits, in metres; size(place) is how much of them it has there."""
    rng = random.Random(seed)
    tree = tree or C.tree_of(shape)
    tufts = T.Locks(worn(kind))
    for root, _normal in scatter(shape, count, keep, rng, apart):
        much = size(root)
        high = rng.uniform(*up) * much
        points, normals = T.comb(tree, root, flow, rng.uniform(*long) * much, steps, lambda t: 0.0012 + high * t ** 0.85, free)
        ways = [(points[min(k + 1, steps)] - points[max(k - 1, 0)]).normalized() for k in range(steps + 1)]
        tufts.add(points, [(normal + way * 0.12).normalized() for normal, way in zip(normals, ways)], rng.uniform(*wide) * much ** 0.6, rng.randrange(T.CARDS),
                  arch=0.0, start=1.0, blunt=_blunt(steps), across=2, columns=T.CARDS)
    return tufts.finish(name)


def fringe(rows, kind, long, wide, up, step, seed=2, fray=0.25, steps=2, back=0.006, name="fringe"):
    """A line of cards off an edge: rows are (point, the way the hairs go, the way out of it), a card every
    step metres, rooted back metres in from it."""
    rng = random.Random(seed)
    tufts, far = T.Locks(worn(kind)), 0.0
    for (at, way, out), (after, _way, _out) in zip(rows, rows[1:]):
        far += (after - at).length
        while far > 0.0:
            far -= step * rng.uniform(0.7, 1.3)
            length, high = rng.uniform(*long), rng.uniform(*up)
            side = way.cross(out).normalized()
            lean = (way + side * rng.uniform(-fray, fray)).normalized()
            root = at.lerp(after, rng.random()) - way * back
            points = [root + lean * length * t + out * (0.001 + high * t) for t in [k / steps for k in range(steps + 1)]]
            tufts.add(points, [(out + lean * 0.15).normalized()] * (steps + 1), rng.uniform(*wide), rng.randrange(T.CARDS), arch=0.0, start=1.0, blunt=_blunt(steps), across=2, columns=T.CARDS)
    return tufts.finish(name)


def under(shape, kind, triangles=None, name="under"):
    """The hide the hairs stand on (the mesh itself), as dark as their roots, sunk a little under them."""
    for vertex, normal in zip(shape.data.vertices, [vertex.normal.copy() for vertex in shape.data.vertices]):
        vertex.co -= normal * 0.0035
    if triangles:
        T._lightened(shape, triangles)
    return T.covered(shape, name, worn(kind), copy=False, roots=0.09)


class Furred(C.Piece):
    """A piece with fur on it."""

    def __init__(self, *given, **more):
        super().__init__(*given, **more)
        self.furs = []

    def fur(self, obj, weights):
        """Adds cards (or what lies under them); weights: as for add(), or a weighted mesh to take them from."""
        if isinstance(weights, bpy.types.Object):
            G._weights_from(obj, weights)
        elif weights is not None:
            G._set_weights(obj, weights if callable(weights) else lambda position: {weights: 1.0})
        self.furs.append((self.part, obj))

    def finish(self, baked=True):
        light = super().finish(baked)
        meshes = {None: light, **{other.name.removeprefix(self.name + "_"): other for other in self.apart}}
        for part, mesh in meshes.items():
            grown = [obj for on, obj in self.furs if on == part]
            if grown:
                P.join([mesh] + grown, mesh.name)
        return light
