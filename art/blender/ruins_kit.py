"""The fortress's ruins: graves, crypts, railings and dead trees; ruined smithies, chimneys, forges, anvils
and ore carts; the prison yard's cages, gibbets and gallows; the wrecked trebuchet; trenches, stakes and
craters; bridges, the keep's altar, doorway, windows and banners; and rubble for everywhere. Walls are laid
stone by stone: every block is hewn on its own (worn edges, a corner knocked off here and there), courses
break off where a wall has fallen, and the fallen stones lie at its foot. Wood, iron, rope and cloth come
from camp_kit.py, and so do the vertex colors every piece wears (occlusion, mud, soot, stains). The parts
only name their surface (stone, earth, soil, coals, flame, and the camp's), which the game swaps for
materials/camp/*.tres. A piece's front faces -Y, toward the camera.

blender --background --factory-startup --python art/blender/ruins_kit.py -- --export [piece ...]
writes models/ruins/<piece>.gltf.
"""
import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Euler, Matrix, Vector, noise

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bones as B  # noqa: E402
import camp_kit as C  # noqa: E402
from camp_kit import bar, board, drape, lathe, pole, rope, sheet, tint_where, weather, wheel  # noqa: E402

EXPORT = os.path.join(C.ROOT, "models", "ruins", "%s.gltf")
rng = C.rng

STONE = (0.6, 0.565, 0.52)
DARK = (0.4, 0.375, 0.35)
SOOT = (0.1, 0.095, 0.09)
CHAR = (0.2, 0.17, 0.15)
WAX = (0.3, 0.22, 0.125)
ROPE = (0.55, 0.49, 0.4)
DECK = (0.62, 0.56, 0.49)

# The ruined smithies: width and depth (m), where the doorway in the south wall is (from, to), and how
# tall each wall still stands (north, west, east, south).
HOUSES = {"house_a": (6.4, 5.0, (-0.9, 0.3), (2.9, 2.1, 1.5, 0.75)), "house_b": (5.4, 4.5, (0.5, 1.7), (2.5, 1.2, 2.3, 0.6)),
          "house_c": (4.6, 4.0, (-0.6, 0.6), (3.0, 2.4, 0.9, 0.5))}
WALL = 0.42


# --- Stone ------------------------------------------------------------------------------------------

CORNERS = [(x, y, z) for x in (-1, 1) for y in (-1, 1) for z in (-1, 1)]


def _block_faces():
    """A beveled box's faces over its 24 points (three to a corner, one on each side that meets there):
    (points, the axis its texture is laid along)."""
    def at(corner, axis):
        return CORNERS.index(tuple(corner)) * 3 + axis
    spots = [Vector([c[k] * (1.0 if k == axis else 0.8) for k in range(3)]) for c in CORNERS for axis in range(3)]
    faces = []
    for axis in range(3):
        a, b = [k for k in range(3) if k != axis]
        for side in (-1, 1):
            ring = []
            for sa, sb in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                corner = [0, 0, 0]
                corner[axis], corner[a], corner[b] = side, sa, sb
                ring.append(at(corner, axis))
            faces.append((ring, axis))
        # The bevels along this axis, between the sides a and b.
        for sa in (-1, 1):
            for sb in (-1, 1):
                low, high = [0, 0, 0], [0, 0, 0]
                low[a] = high[a] = sa
                low[b] = high[b] = sb
                low[axis], high[axis] = -1, 1
                faces.append(([at(low, a), at(high, a), at(high, b), at(low, b)], a))
    for corner in CORNERS:
        faces.append(([at(corner, 0), at(corner, 1), at(corner, 2)], 2))
    ready = []
    for ring, axis in faces:
        middle = sum((spots[i] for i in ring), Vector()) / len(ring)
        normal = (spots[ring[1]] - spots[ring[0]]).cross(spots[ring[2]] - spots[ring[1]])
        ready.append((ring if normal.dot(middle) > 0.0 else ring[::-1], axis))
    return ready


BLOCK_FACES = _block_faces()


def tone(base, spread=0.14):
    """A stone's own shade of a color: a little lighter or darker, warmer or colder."""
    light, warm = rng.uniform(1.0 - spread, 1.0 + spread), rng.uniform(-0.05, 0.05)
    return (base[0] * light * (1.0 + warm), base[1] * light, base[2] * light * (1.0 - warm))


class Mason:
    """Hewn blocks laid one by one into a single mesh. The faces keep flat normals that turn over the
    worn edges, so the blocks look round-edged without the triangles."""

    def __init__(self, tint=STONE, material="stone", spread=0.17, tile=1.7):
        self.tint, self.material, self.spread, self.tile = tint, material, spread, tile
        self.points, self.normals, self.faces, self.uvs, self.colors = [], [], [], [], []

    def lay(self, center, size, turn=None, wear=0.024, tint=None, loose=0.0, chips=0.07):
        """One block: size along its own axes, turned by a 3x3 matrix; loose tips it by up to that angle."""
        center, half = Vector(center), [s * 0.5 for s in size]
        turn = turn or Matrix.Identity(3)
        if loose:
            turn = turn @ Euler([rng.uniform(-loose, loose) for _ in range(3)]).to_matrix()
        base, color = len(self.points), tone(tint or self.tint, self.spread)
        shift = (rng.random(), rng.random())
        own = []
        for corner in CORNERS:
            cut = wear * rng.uniform(0.6, 1.7)
            if rng.random() < chips:
                cut *= rng.uniform(2.0, 4.5)
            cut = min(cut, min(half) * 0.7)
            for axis in range(3):
                p = Vector([corner[k] * (half[k] if k == axis else half[k] - cut) + rng.uniform(-0.25, 0.25) * wear for k in range(3)])
                own.append(p)
                normal = Vector((0.0, 0.0, 0.0))
                normal[axis] = corner[axis]
                self.points.append(center + turn @ p)
                self.normals.append(turn @ normal)
        for ring, axis in BLOCK_FACES:
            u, v = [k for k in range(3) if k != axis]
            self.faces.append([base + i for i in ring])
            self.uvs += [(own[i][u] / self.tile + shift[0], own[i][v] / self.tile + shift[1]) for i in ring]
            self.colors += [color] * len(ring)

    def wall(self, start, end, top, thick=WALL, course=0.27, block=(0.34, 0.74), holes=(), foot=0.0, tint=None, lintels=True):
        """Courses of blocks from start to end (x, y), broken off above top(metres along); holes [(from,
        to, low, high)] stay open, each under a lintel."""
        a, b = Vector(start), Vector(end)
        length = (b - a).length
        ahead = (b - a) / length
        turn = Matrix.Rotation(math.atan2(ahead.y, ahead.x), 3, 'Z')
        openings = list(holes)
        for low_x, high_x, low, high in holes:
            if lintels and top((low_x + high_x) * 0.5) > high + 0.1:
                self.lay((*(a + ahead * (low_x + high_x) * 0.5), foot + high + 0.13), (high_x - low_x + 0.5, thick * 1.08, 0.26), turn, tint=tint)
                openings.append((low_x - 0.25, high_x + 0.25, high, high + 0.26))
        tallest = max(top(length * k / 24) for k in range(25))
        z, row = 0.0, 0
        while z < tallest:
            tall = course * rng.uniform(0.84, 1.2)
            x = 0.0
            while x < length - 0.03:
                wide = rng.uniform(*block) * (0.55 if x == 0.0 and row % 2 else 1.0)
                if length - x - wide < block[0] * 0.55:
                    wide = length - x
                spans = [(x, x + wide)]
                for low_x, high_x, low, high in openings:
                    if low < z + tall * 0.5 < high:
                        spans = [cut for s, e in spans for cut in ((s, min(e, low_x)), (max(s, high_x), e)) if cut[1] - cut[0] > 0.09]
                for s, e in spans:
                    middle = (s + e) * 0.5
                    room = top(middle) + rng.uniform(-0.1, 0.1) - z - tall * 0.5
                    if room > 0.0:
                        self.lay((*(a + ahead * middle), foot + z + tall * 0.5), (e - s, thick * rng.uniform(0.94, 1.05), tall), turn,
                                 loose=0.07 if room < course * 1.3 else 0.012, tint=tint)
                x += wide
            z += tall
            row += 1

    def ring(self, center, half, z, tall, thick, gap=None, tint=None, block=0.5):
        """One course round a square stack; gap (from, to) leaves its front open there."""
        cx, cy = center
        for side in range(4):
            along = half[0] if side % 2 == 0 else half[1]
            out = half[1] if side % 2 == 0 else half[0]
            turn = Matrix.Rotation(side * math.pi * 0.5, 3, 'Z')
            length = 2.0 * along - thick
            count = max(1, round(length / block))
            for k in range(count):
                x = -along + length * (k + 0.5) / count
                wide = length / count
                if side == 0 and gap and gap[0] < x < gap[1]:
                    continue
                at = turn @ Vector((x, -out + thick * 0.5, 0.0))
                self.lay((cx + at.x, cy + at.y, z + tall * 0.5), (wide, thick * rng.uniform(0.94, 1.06), tall), turn, loose=0.012, tint=tint)

    def fallen(self, center, reach, count, size=(0.16, 0.42), height=0.25, tint=None):
        """Stones lying where they fell, heaped toward the middle."""
        for _ in range(count):
            angle, away = rng.uniform(0.0, math.tau), rng.random() ** 0.7
            s = rng.uniform(*size)
            tall = s * rng.uniform(0.5, 0.85)
            self.lay((center[0] + math.cos(angle) * away * reach[0], center[1] + math.sin(angle) * away * reach[1],
                      tall * 0.32 + height * (1.0 - away ** 1.5) * rng.uniform(0.3, 1.0)), (s * rng.uniform(0.9, 1.6), s, tall),
                     Matrix.Rotation(rng.uniform(0.0, math.tau), 3, 'Z'), loose=0.5, chips=0.2, tint=tint)

    def build(self, name="stones"):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(self.points, [], self.faces)
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        mesh.materials.append(C._material(self.material))
        for polygon in mesh.polygons:
            polygon.use_smooth = True
        mesh.uv_layers.new(name="UVMap").data.foreach_set("uv", np.array(self.uvs, dtype=np.float32).ravel())
        colors = np.ones((len(mesh.loops), 4), dtype=np.float32)
        colors[:, :3] = self.colors
        mesh.color_attributes.new("Color", 'FLOAT_COLOR', 'CORNER').data.foreach_set("color", colors.ravel())
        mesh.normals_split_custom_set_from_vertices([n.normalized() for n in self.normals])
        return obj


def ragged(start, end, length, rough=0.45, bite=None):
    """How tall a broken wall stands along its length: from start to end, crumbling; bite (at, wide, deep)
    is where a piece has fallen out."""
    seed = rng.uniform(0.0, 90.0)

    def top(x):
        tall = start + (end - start) * x / length + rough * noise.fractal(Vector((x * 0.9, seed, 0.0)), 1.0, 2.0, 3)
        if bite:
            tall -= bite[2] * max(0.0, 1.0 - (abs(x - bite[0]) / bite[1]) ** 2)
        return tall
    return top


def soften(obj):
    """Big faces keep their flat normals and the narrow ones between them turn, so edges look worn."""
    for polygon in obj.data.polygons:
        polygon.use_smooth = True
    modifier = obj.modifiers.new("Weighted", 'WEIGHTED_NORMAL')
    modifier.weight = 90
    done = bpy.data.meshes.new_from_object(obj.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    obj.modifiers.clear()
    obj.data = done
    return obj


def slab(outline, thick, tint=STONE, panel=0.0, wear=0.02, material="stone", tile=0.95, chips=0.12):
    """A slab standing on edge, cut to an outline [(x, z)], its rim worn and chipped; panel sinks the
    middle of its front by a finger's width, leaving a border that wide."""
    middle = Vector((sum(x for x, _ in outline) / len(outline), sum(z for _, z in outline) / len(outline)))
    rim = []
    for x, z in outline:
        p = Vector((x, z))
        if rng.random() < chips:
            p += (middle - p).normalized() * rng.uniform(0.02, 0.06)
        rim.append(p + Vector((rng.uniform(-0.006, 0.006), rng.uniform(-0.006, 0.006))))
    bm = bmesh.new()
    front = [bm.verts.new((p.x, -thick * 0.5, p.y)) for p in rim]
    back = [bm.verts.new((p.x, thick * 0.5, p.y)) for p in rim]
    face = bm.faces.new(front)
    bm.faces.new(back[::-1])
    for k in range(len(rim)):
        j = (k + 1) % len(rim)
        bm.faces.new((front[k], back[k], back[j], front[j]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if panel:
        bmesh.ops.inset_region(bm, faces=[face], thickness=panel, depth=0.0)
        bmesh.ops.inset_region(bm, faces=[face], thickness=0.012, depth=-0.016)
    sharp = [e for e in bm.edges if len(e.link_faces) == 2 and e.calc_face_angle(0.0) > 1.2]
    bmesh.ops.bevel(bm, geom=sharp, offset=wear, segments=1, affect='EDGES', clamp_overlap=True)
    low, high = min(z for _, z in outline), max(z for _, z in outline)
    left, right = min(x for x, _ in outline), max(x for x, _ in outline)
    for axis, start, end in ((2, low, high), (0, left, right)):
        count = max(1, round((end - start) / 0.17))
        for k in range(1, count):
            at, across = Vector((0.0, 0.0, 0.0)), Vector((0.0, 0.0, 0.0))
            at[axis], across[axis] = start + (end - start) * k / count, 1.0
            bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=at, plane_no=across)
    seed = rng.uniform(0.0, 50.0)
    for v in bm.verts:
        v.co.y += 0.012 * noise.noise(Vector((v.co.x * 4.0, v.co.z * 4.0, seed + (9.0 if v.co.y > 0.0 else 0.0))))
    return _box_mapped("slab", bm, material, tone(tint, 0.1), tile)


def _box_mapped(name, bm, material, tint, tile=1.5, soft=True):
    """Finishes a bmesh with its texture laid on from the side each face looks to."""
    shift = (rng.random(), rng.random())
    uv = bm.loops.layers.uv.get("UVMap") or bm.loops.layers.uv.new("UVMap")
    bm.normal_update()
    for face in bm.faces:
        axis = max(range(3), key=lambda k: abs(face.normal[k]))
        u, v = [k for k in range(3) if k != axis]
        for loop in face.loops:
            loop[uv].uv = (loop.vert.co[u] / tile + shift[0], loop.vert.co[v] / tile + shift[1])
    obj = C._finish(name, bm, material, tint)
    return soften(obj) if soft else obj


def arch(width, foot, top, point=0.0, shoulders=0.0, steps=9):
    """The outline of a gravestone: straight sides up to a round top, a pointed one or one with shoulders."""
    half, outline = width * 0.5, []
    for k in range(4):
        outline.append((half, foot + (top - half - foot) * k / 4))
    inner = half - shoulders
    base = top - inner if not point else top - half * 1.45
    if shoulders:
        outline += [(half, base - 0.02), (inner, base)]
    for k in range(steps + 1):
        a = math.pi * k / steps
        x, z = math.cos(a) * inner, math.sin(a) * inner
        if point:
            z = (half * 1.45) * (1.0 - abs(math.cos(a)) ** 1.7)
        outline.append((x, base + z))
    if shoulders:
        outline += [(-inner, base), (-half, base - 0.02)]
    for k in range(4):
        outline.append((-half, foot + (top - half - foot) * (3 - k) / 4))
    clean = [outline[0]]
    for p in outline[1:]:
        if math.dist(p, clean[-1]) > 0.015:
            clean.append(p)
    return clean


def beam(a, b, wide, tall=None, tint=None, wear=0.018, broken=0.0, roll=0.0):
    """A squared timber; broken leaves its ends snapped off by up to that much (m)."""
    obj = board(a, b, wide, tall or wide, "timber", roll=roll, tint=tint, wear=wear)
    if broken:
        reach = max(v.co.x for v in obj.data.vertices)
        for v in obj.data.vertices:
            if abs(v.co.x) > reach - 0.08:
                v.co.x -= math.copysign(broken * (0.5 + 0.5 * noise.noise(Vector((v.co.y * 14.0, v.co.z * 14.0, v.co.x)))) * rng.uniform(0.5, 1.0), v.co.x)
    return soften(obj)


def tip(objects, lean, at=(0.0, 0.0, 0.0), yaw=0.0):
    """Leans and moves finished parts together."""
    turn = Matrix.Translation(Vector(at)) @ Matrix.Rotation(yaw, 4, 'Z') @ Euler((*lean, 0.0)).to_matrix().to_4x4()
    for obj in objects:
        obj.matrix_world = turn @ obj.matrix_world
    return objects


def lumps(items, material="stone", tile=0.7):
    """Broken stones or coals in one mesh: [(center, size, color, how flat)]."""
    t = (1.0 + math.sqrt(5.0)) * 0.5
    ico = [Vector(p).normalized() for p in ((-1, t, 0), (1, t, 0), (-1, -t, 0), (1, -t, 0), (0, -1, t), (0, 1, t), (0, -1, -t), (0, 1, -t),
                                            (t, 0, -1), (t, 0, 1), (-t, 0, -1), (-t, 0, 1))]
    faces = [(0, 11, 5), (0, 5, 1), (0, 1, 7), (0, 7, 10), (0, 10, 11), (1, 5, 9), (5, 11, 4), (11, 10, 2), (10, 7, 6), (7, 1, 8),
             (3, 9, 4), (3, 4, 2), (3, 2, 6), (3, 6, 8), (3, 8, 9), (4, 9, 5), (2, 4, 11), (6, 2, 10), (8, 6, 7), (9, 8, 1)]
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    paint = bm.loops.layers.float_color.new("Color")
    for center, size, color, flat in items:
        turn = Euler([rng.uniform(0.0, math.tau) for _ in range(3)]).to_matrix()
        stretch = Vector((rng.uniform(0.75, 1.3), rng.uniform(0.75, 1.2), rng.uniform(0.75, 1.1)))
        points = []
        for p in ico:
            q = turn @ (Vector([p[k] * stretch[k] for k in range(3)]) * size * 0.5 * rng.uniform(0.78, 1.18))
            points.append(bm.verts.new(Vector(center) + Vector((q.x, q.y, q.z * flat))))
        shift = rng.random()
        for ring in faces:
            face = bm.faces.new([points[i] for i in ring])
            for loop in face.loops:
                p = loop.vert.co
                loop[uv].uv = (p.x / tile + shift, (p.y + p.z) / tile + shift)
                loop[paint] = (*color, 1.0)
    mesh = bpy.data.meshes.new("lumps")
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new("lumps", mesh)
    bpy.context.scene.collection.objects.link(obj)
    mesh.materials.append(C._material(material))
    return obj


# --- Earth ------------------------------------------------------------------------------------------

def settle(obj, height):
    """Turns an earth piece's normals upright toward its foot, so there it takes the light just as the
    ground does and grows out of it without a seam."""
    normals = []
    for v in obj.data.vertices:
        share = max(0.0, min(1.0, v.co.z / height))
        normals.append((v.normal * share * share * (3.0 - 2.0 * share) + Vector((0.0, 0.0, 1.0)) * (1.0 - share)).normalized())
    obj.data.normals_split_custom_set_from_vertices(normals)
    return obj


def mound(at, half, height, material="earth", tint=(1.0, 1.0, 1.0), yaw=0.0, rough=0.5, rings=7, sides=26, crest=1.25, tile=2.0):
    """Earth heaped on the ground; its edge runs under the ground, so the heap grows out of it."""
    seed, turn = Vector((rng.uniform(0, 60), rng.uniform(0, 60), 0.0)), Matrix.Rotation(yaw, 3, 'Z')
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    rows = []
    for r in range(rings + 1):
        share, row = r / rings, []
        for s in range(sides):
            a = math.tau * s / sides
            reach = share * (1.0 + 0.2 * noise.noise(Vector((math.cos(a) * 1.4, math.sin(a) * 1.4, seed.x))))
            p = turn @ Vector((math.cos(a) * half[0] * reach, math.sin(a) * half[1] * reach, 0.0)) + Vector((at[0], at[1], 0.0))
            lift = height * (1.0 - share ** 2) ** crest * (1.0 + rough * noise.fractal(p * 2.4 + seed, 1.0, 2.0, 3))
            row.append(bm.verts.new((p.x, p.y, lift - 0.05 * share ** 3)))
        rows.append(row)
    for r in range(rings):
        for s in range(sides):
            n = (s + 1) % sides
            face = bm.faces.new((rows[r][s], rows[r + 1][s], rows[r + 1][n], rows[r][n]))
            for loop in face.loops:
                loop[uv].uv = (loop.vert.co.x / tile, loop.vert.co.y / tile)
    bmesh.ops.remove_doubles(bm, verts=rows[0], dist=0.01 * max(half) + height * 0.5)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if sum(f.normal.z for f in bm.faces) < 0.0:
        bmesh.ops.reverse_faces(bm, faces=bm.faces)
    return settle(C._finish("mound", bm, material, tint), height * 0.7)


def clods(at, half, count, size=(0.05, 0.14), tint=(0.17, 0.125, 0.09)):
    """Clods and small stones lying on and around a heap of earth."""
    items = []
    for _ in range(count):
        a, away = rng.uniform(0.0, math.tau), rng.uniform(0.4, 1.15)
        s = rng.uniform(*size)
        items.append(((at[0] + math.cos(a) * half[0] * away, at[1] + math.sin(a) * half[1] * away, at[2] * max(0.0, 1.0 - away ** 2) + s * 0.2), s,
                      tone(tint, 0.3), 0.75))
    return lumps(items, "stone")


# --- The graveyard ----------------------------------------------------------------------------------

def _grave(stone, lean, long=1.95):
    """A headstone leaning over the heap of its grave."""
    parts = tip(stone, lean)
    parts.append(mound((0.0, -0.2 - long * 0.5), (0.5, long * 0.52), 0.2))
    parts.append(clods((0.0, -0.2 - long * 0.5, 0.14), (0.52, long * 0.52), 14))
    return parts


def grave_round():
    stone = slab(arch(0.78, -0.25, 1.18), 0.17, panel=0.07)
    return _grave([stone], (rng.uniform(-0.14, -0.05), 0.05))


def grave_point():
    m = Mason()
    long = 2.0
    for side in (-1, 1):
        m.wall((side * 0.52, -0.15), (side * 0.52, -0.15 - long), lambda x: 0.16, 0.13, 0.17, (0.45, 0.8))
    m.wall((-0.52, -0.2 - long), (0.52, -0.2 - long), lambda x: 0.16, 0.13, 0.17, (0.4, 0.6))
    stone = slab(arch(0.7, -0.25, 1.42, point=1.0), 0.19, panel=0.08, tint=DARK)
    base = Mason()
    base.lay((0.0, 0.0, 0.06), (0.98, 0.36, 0.2))
    return tip([stone], (-0.03, -0.04)) + [base.build(), m.build(), mound((0.0, -0.2 - long * 0.5), (0.5, 1.0), 0.13)]


def grave_shoulders():
    stone = slab(arch(0.86, -0.25, 1.05, shoulders=0.13), 0.2, tint=DARK, panel=0.0)
    m = Mason()
    for k in range(4):
        m.lay((0.0, -0.105, 0.72 - k * 0.12), (0.46 - 0.07 * (k % 2), 0.012, 0.022), tint=(0.16, 0.15, 0.14), wear=0.002, chips=0.0)
    return _grave([stone, m.build()], (0.12, -0.09))


def grave_picture():
    """A picture stone: tall and slender, its head broad and round over a narrow neck, a band cut round its face."""
    side = [(0.33, 0.2), (0.29, 0.62), (0.235, 1.02), (0.225, 1.12), (0.3, 1.2), (0.345, 1.32), (0.34, 1.46), (0.27, 1.6), (0.14, 1.69)]
    stone = slab(side + [(-x, z) for x, z in reversed(side)], 0.16, panel=0.055)
    m = Mason()
    m.lay((0.0, 0.0, 0.08), (0.92, 0.56, 0.2))
    m.lay((0.0, 0.0, 0.26), (0.72, 0.38, 0.2))
    return _grave([stone, m.build()], (0.05, 0.08))


def grave_broken():
    """A gravestone snapped off, its top lying on the grave."""
    outline = arch(0.8, -0.25, 1.15)
    crack = lambda x: 0.42 + 0.16 * x + 0.05 * noise.noise(Vector((x * 9.0, 3.0, 0.0)))  # noqa: E731
    edge = [(0.4 - 0.8 * k / 8, crack(0.4 - 0.8 * k / 8)) for k in range(9)]
    stump = slab([p for p in outline[:3] if p[1] < crack(p[0])] + edge + [p for p in outline[-3:] if p[1] < crack(p[0])], 0.18, chips=0.0)
    top = slab([(x, z - 0.8) for x, z in edge[::-1] + [p for p in outline if p[1] > crack(p[0]) + 0.02]], 0.18, chips=0.0)
    tip([top], (math.pi * 0.5 - 0.1, 0.05), (0.12, -0.78, 0.17), 0.35)
    m = Mason()
    m.fallen((0.1, -0.35), (0.5, 0.3), 6, (0.07, 0.16), 0.03)
    return _grave([stump], (0.1, 0.06)) + [top, m.build()]


def grave_ledger():
    """A slab laid flat over a low tomb, cracked across, one half sunk."""
    m = Mason()
    for side in (-1, 1):
        m.wall((side * 0.42, 0.95), (side * 0.42, -0.95), lambda x: 0.36, 0.16, 0.36, (0.5, 0.8))
    m.wall((-0.5, -0.9), (0.5, -0.9), lambda x: 0.36, 0.14, 0.36, (0.5, 0.9))
    m.wall((-0.5, 0.9), (0.5, 0.9), lambda x: 0.36, 0.14, 0.36, (0.5, 0.9))
    parts = [m.build()]
    wide, long = 0.56, 1.1
    crack = [(-wide + 2.0 * wide * k / 8, 0.1 + 0.12 * noise.noise(Vector((k * 0.8, 9.0, 0.0)))) for k in range(9)]
    upper = slab([(wide, crack[-1][1]), (wide, long), (-wide, long)] + crack[:-1], 0.13, tint=DARK, panel=0.0, chips=0.0)
    lower = slab([(-wide, -long), (wide, -long)] + [(x, z - 0.03) for x, z in crack[::-1]], 0.13, tint=DARK, chips=0.0)
    flat = Matrix.Rotation(-math.pi * 0.5, 4, 'X')
    upper.matrix_world = Matrix.Translation((0.0, 0.0, 0.45)) @ flat
    lower.matrix_world = Matrix.Translation((0.03, -0.03, 0.36)) @ Euler((0.11, 0.07, 0.04)).to_matrix().to_4x4() @ flat
    return parts + [upper, lower]


def grave_wood():
    """A soldier's grave: three boards stood side by side and lashed together, earth still fresh, stones round it."""
    ropes = [pole([(-0.225, 0.0, z), (-0.215, -0.036, z), (0.0, -0.042, z + 0.012), (0.215, -0.036, z), (0.225, 0.0, z), (0.215, 0.036, z), (0.0, 0.042, z), (-0.215, 0.036, z), (-0.225, 0.0, z)],
                  0.013, "rope", 6) for z in (0.46, 0.485, 0.51)]
    parts = tip([board((-0.145, 0.0, -0.25), (-0.15, 0.0, 0.78), 0.13, 0.045, "planks"), board((0.0, 0.004, -0.25), (0.01, 0.004, 1.02), 0.14, 0.05, "planks"),
                 board((0.145, 0.0, -0.25), (0.155, 0.0, 0.7), 0.13, 0.045, "planks")] + ropes, (0.1, -0.07))
    parts.append(mound((0.0, -1.05), (0.55, 1.05), 0.3, rough=0.7))
    parts.append(clods((0.0, -1.05, 0.2), (0.56, 1.05), 26, (0.06, 0.17)))
    return parts


def crypt():
    """A small tomb house: hewn walls under a roof of stone slabs, some slid off, a barred door between two
    columns and the dark behind it."""
    half_w, half_d, wall, tall, rise = 1.55, 1.95, 0.4, 2.15, 0.95
    m = Mason(tint=(0.54, 0.51, 0.475))
    for a, b in (((-half_w - 0.08, -half_d), (half_w + 0.08, -half_d)), ((-half_w - 0.08, half_d), (half_w + 0.08, half_d)),
                 ((-half_w, -half_d), (-half_w, half_d)), ((half_w, -half_d), (half_w, half_d))):
        m.wall(a, b, lambda x: 0.28, wall + 0.16, 0.3, (0.6, 1.0))
    gable = lambda x: tall + rise * (1.0 - abs(x - half_w) / half_w) - 0.1  # noqa: E731
    m.wall((-half_w, -half_d), (half_w, -half_d), gable, wall, 0.29, holes=[(half_w - 0.48, half_w + 0.48, 0.0, 1.85)], foot=0.02)
    m.wall((-half_w, half_d), (half_w, half_d), gable, wall, 0.29)
    for side in (-1, 1):
        m.wall((side * half_w, -half_d + 0.2), (side * half_w, half_d - 0.2), lambda x: tall - 0.05, wall, 0.29)
    # The roof's slabs, from the eaves up, each row over the one below.
    slope = math.atan2(rise, half_w)
    long = math.hypot(rise, half_w) + 0.35
    for side in (-1, 1):
        for i in range(4):
            along = (i + 0.5) / 4 * long - 0.3
            for j in range(4):
                if (side, i, j) in ((1, 0, 0), (-1, 1, 2), (1, 1, 0)):
                    continue
                y = (j + 0.5 - 2.0) * (2.0 * half_d + 0.5) / 4 + (0.08 if i % 2 else -0.08)
                turn = Matrix.Rotation(side * slope, 3, 'Y')
                at = Vector((side * (half_w - along * math.cos(slope)), y, tall + along * math.sin(slope) + 0.07 + 0.012 * (i % 2)))
                m.lay(at, (long / 4 + 0.13, (2.0 * half_d + 0.5) / 4 - 0.01, 0.1), turn @ Matrix.Rotation(-side * 0.07, 3, 'Y'), loose=0.025, tint=DARK, chips=0.2)
    for k in range(7):
        m.lay((0.0, (k - 3) * 0.62, tall + rise + 0.12), (0.26, 0.6, 0.2), loose=0.04, tint=DARK)
    # The porch: a step, two columns and the beam they carry.
    front = -half_d - 0.62
    m.lay((0.0, front + 0.05, 0.05), (2.5, 1.0, 0.18), wear=0.035)
    m.lay((0.0, front + 0.08, 2.24), (2.3, 0.42, 0.24), wear=0.03)
    m.lay((-0.75, front + 0.35, 2.24), (0.3, 0.6, 0.22))
    m.lay((0.75, front + 0.35, 2.24), (0.3, 0.6, 0.22))
    m.lay((1.75, -1.0, 0.14), (0.62, 1.1, 0.1), Matrix.Rotation(0.5, 3, 'Z') @ Matrix.Rotation(-0.35, 3, 'Y'), tint=DARK)
    m.fallen((1.9, -1.2), (0.5, 0.8), 9, (0.1, 0.24), 0.05)
    m.lay((0.0, 0.0, 0.02), (2.8, 3.6, 0.05), tint=(0.03, 0.03, 0.03))
    stones = m.build()
    tint_where(stones, lambda p: 0.92 if abs(p.x) < half_w - 0.12 and abs(p.y) < half_d - 0.12 and p.z < tall + 0.4 else 0.0, (0.03, 0.03, 0.035), multiply=False)
    parts = [stones]
    column = [(0.0, 0.0), (0.2, 0.0), (0.2, 0.1), (0.155, 0.16), (0.14, 0.22), (0.135, 1.1), (0.12, 1.72), (0.16, 1.8), (0.2, 1.88), (0.2, 1.98), (0.0, 1.98)]
    for side in (-1, 1):
        parts.append(lathe(column, (side * 0.75, front + 0.08, 0.14), "stone", 14, tone(STONE, 0.08), scale_uv=0.6))
    urn = [(0.0, -0.05), (0.17, -0.05), (0.17, 0.05), (0.09, 0.1), (0.07, 0.17), (0.13, 0.26), (0.185, 0.38), (0.18, 0.46), (0.11, 0.51), (0.13, 0.54), (0.1, 0.58), (0.0, 0.62)]
    parts += tip([lathe(urn, (0.0, 0.0, 0.0), "stone", 14, tone(STONE, 0.08), scale_uv=0.6)], (0.0, 0.1), (0.0, -half_d + 0.02, tall + rise + 0.18))
    # Bars over the doorway, one side sprung open.
    for k in range(6):
        x = -0.4 + 0.16 * k
        parts.append(pole([(x, -half_d - 0.1 - (0.06 * k if k > 2 else 0.0), 0.1), (x, -half_d - 0.1 - (0.06 * k if k > 2 else 0.0), 1.8)], [0.018, 0.018], "iron", 6))
    for z in (0.35, 1.0, 1.6):
        parts.append(bar((-0.44, -half_d - 0.1, z), (0.0, -half_d - 0.1, z), 0.014, 0.05))
        parts.append(bar((0.02, -half_d - 0.24, z), (0.46, -half_d - 0.42, z), 0.014, 0.05))
    return parts


GRAVE_HALF, GRAVE_DEEP = (0.46, 1.0), 1.1


def open_grave():
    """A dug-up grave: a real pit (the map cuts the ground open under it), a coffin broken open at its
    bottom, the earth thrown up beside it with the shovel still in, and the lid."""
    dead = C.remains(4)
    for obj in dead:
        obj.matrix_world = Matrix.Translation((0.0, 0.35, -GRAVE_DEEP + 0.14)) @ Matrix.Diagonal((0.62, 1.0, 1.0, 1.0)) @ obj.matrix_world
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    seed, sides, rows = rng.uniform(0.0, 50.0), 36, []
    for out, z in ((0.24, -0.02), (0.1, 0.05), (0.0, 0.03), (-0.02, -0.12), (0.0, -0.4), (-0.03, -0.75), (-0.05, -GRAVE_DEEP)):
        row = []
        for s in range(sides):
            a = math.tau * s / sides
            c, d = math.cos(a), math.sin(a)
            # A rounded rectangle.
            k = (abs(c) ** 7 + abs(d) ** 7) ** (-1.0 / 7)
            ragged_edge = 0.05 * noise.noise(Vector((c * 2.2, d * 2.2, z * 1.4 + seed)))
            row.append(bm.verts.new((c * k * (GRAVE_HALF[0] + out + ragged_edge), d * k * (GRAVE_HALF[1] + out + ragged_edge), z)))
        rows.append(row)
    for r in range(len(rows) - 1):
        for s in range(sides):
            n = (s + 1) % sides
            face = bm.faces.new((rows[r][s], rows[r][n], rows[r + 1][n], rows[r + 1][s]))
            for loop, (i, j) in zip(face.loops, ((r, s), (r, s + 1), (r + 1, s + 1), (r + 1, s))):
                loop[uv].uv = (j / sides * 3.0, i * 0.17)
    face = bm.faces.new(rows[-1])
    for loop in face.loops:
        loop[uv].uv = (loop.vert.co.x * 0.5, loop.vert.co.y * 0.5)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if face.normal.z < 0.0:
        bmesh.ops.reverse_faces(bm, faces=bm.faces)
    pit = C._finish("pit", bm, "soil", (0.95, 0.9, 0.85))
    tint_where(pit, lambda p: min(1.0, max(0.0, -p.z) * 1.1), (0.42, 0.4, 0.4))
    parts = [pit] + dead
    deep = -GRAVE_DEEP
    for side in (-1, 1):
        parts.append(board((side * 0.27, -0.85, deep + 0.18), (side * 0.3, 0.85, deep + 0.18), 0.3, 0.025, "planks", roll=math.pi * 0.5, tint=(0.4, 0.36, 0.32)))
    parts.append(board((-0.1, -0.8, deep + 0.04), (-0.1, 0.85, deep + 0.04), 0.3, 0.02, "planks", tint=(0.3, 0.27, 0.25)))
    parts.append(board((0.14, -0.85, deep + 0.05), (0.13, 0.8, deep + 0.05), 0.26, 0.02, "planks", tint=(0.33, 0.29, 0.26)))
    parts.append(mound((1.2, 0.05), (0.62, 1.2), 0.52, rough=0.65))
    parts.append(clods((1.2, 0.05, 0.4), (0.66, 1.25), 44, (0.05, 0.16)))
    # The lid, thrown aside.
    lid = [board((dx, -0.92, 0.0), (dx, 0.92, 0.0), 0.2, 0.026, "planks") for dx in (-0.2, 0.0, 0.2)]
    lid += [board((-0.3, y, 0.03), (0.3, y, 0.03), 0.1, 0.025, "planks") for y in (-0.6, 0.6)]
    parts += tip(lid, (0.04, 0.34), (-0.92, -0.1, 0.13), 0.22)
    parts.append(pole([(1.05, 0.35, 0.42), (0.86, 0.12, 1.45)], [0.018, 0.016], sides=7))
    parts.append(bar((1.09, 0.4, 0.2), (1.05, 0.35, 0.46), 0.2, 0.02))
    parts.append(pole([(0.78, 0.12, 1.45), (0.94, 0.12, 1.45)], [0.016, 0.016], sides=6))
    return parts


def fence(bent=False):
    """Two and a quarter metres of iron railings, spear-headed, some of them bent or gone."""
    long, parts = 2.25, []
    for z in (0.24, 0.92):
        parts.append(bar((-long * 0.5 - 0.02, 0.0, z), (long * 0.5 + 0.02, 0.0, z + rng.uniform(-0.02, 0.02)), 0.02, 0.05))
    count = 11
    for k in range(count):
        x = -long * 0.5 + long * (k + 0.5) / count
        if bent and rng.random() < 0.2:
            continue
        swing = rng.uniform(-0.2, 0.2) if bent and rng.random() < 0.45 else rng.uniform(-0.02, 0.02)
        lean = rng.uniform(-0.12, 0.12) if bent else rng.uniform(-0.01, 0.01)
        foot, middle, head = Vector((x, 0.0, -0.05)), Vector((x, 0.0, 0.62)), Vector((x + swing, lean, 1.12))
        parts.append(pole([foot, middle, head], [0.013, 0.013, 0.012], "iron", 5))
        way = Vector((0.0, 0.0, 1.0)).rotation_difference((head - middle).normalized()).to_matrix()
        parts.append(lathe([(0.012, 0.0), (0.03, 0.035), (0.026, 0.07), (0.0, 0.19)], head, "iron", 5, turn=way))
    return parts


def fence_post():
    m = Mason(tint=(0.5, 0.475, 0.44))
    m.lay((0.0, 0.0, 0.1), (0.5, 0.5, 0.26), wear=0.03)
    for k in range(4):
        m.lay((0.0, 0.0, 0.35 + k * 0.27), (0.36, 0.36, 0.27), loose=0.015, wear=0.03)
    m.lay((0.0, 0.0, 1.37), (0.5, 0.5, 0.12), wear=0.03)
    return [m.build(), lathe([(0.0, 0.0), (0.15, 0.0), (0.1, 0.06), (0.17, 0.17), (0.15, 0.28), (0.07, 0.35), (0.0, 0.36)], (0.0, 0.0, 1.42), "stone", 12, tone(DARK, 0.05))]


def _limb(parts, start, heading, length, radius, depth, sides, bend, lift):
    """A bough that twists its way up and gives off smaller ones."""
    steps = max(4, int(length / 0.16))
    way = heading.normalized()
    points, radii = [Vector(start)], [radius]
    for k in range(steps):
        way = (way + Vector([rng.uniform(-1.0, 1.0) for _ in range(3)]) * bend + Vector((0.0, 0.0, lift))).normalized()
        points.append(points[-1] + way * length / steps)
        radii.append(radius * (1.0 - 0.86 * ((k + 1) / steps) ** 0.65))
    light = rng.uniform(0.34, 0.46)
    parts.append(pole(points, radii, "timber", sides, tint=(light, light * 0.93, light * 0.86), knots=0.14))
    if depth == 0:
        return points, radii
    count = {3: rng.randint(6, 8), 2: rng.randint(4, 5), 1: rng.randint(3, 4)}[depth]
    turn = rng.uniform(0.0, math.tau)
    for i in range(count):
        k = min(steps - 1, int(rng.uniform(0.38 if depth == 3 else 0.15, 0.97) * steps))
        ahead = (points[k + 1] - points[k]).normalized()
        out = Matrix.Rotation(turn + math.tau * i * 0.38 + rng.uniform(-0.3, 0.3), 3, ahead) @ ahead.orthogonal().normalized()
        _limb(parts, points[k], ahead * 0.75 + out * rng.uniform(0.7, 1.4), length * rng.uniform(0.34, 0.54), radii[k] * rng.uniform(0.45, 0.66), depth - 1,
              {3: 7, 2: 5, 1: 3}[depth], min(0.34, bend * 1.35), lift * 0.8)
    return points, radii


def dead_tree(tall, girth, lean):
    """A dead tree: a twisted, barkless trunk that spreads into its roots, and bare boughs."""
    parts = []
    points, radii = _limb(parts, (0.0, 0.0, 0.0), Vector((lean, rng.uniform(-0.15, 0.15), 1.0)), tall, girth, 3, 11, 0.17, 0.06)
    high, sides, seed = tall * 0.15, 72, rng.uniform(0.0, 40.0)
    roots = [(math.tau * (k + rng.uniform(-0.36, 0.36)) / 6, girth * rng.uniform(1.6, 5.4), rng.uniform(0.15, 0.24)) for k in range(6)]
    left, right = rng.choice(C.STRIPS["timber"][0])
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    rows, levels = [], [1.0, 0.8, 0.62, 0.46, 0.33, 0.22, 0.14, 0.075, 0.025, -0.03]
    for level in levels:
        z = level * high
        k = min(range(len(points)), key=lambda i: abs(points[i].z - z))
        base, spread, row = radii[k] * 1.04, max(0.0, 1.0 - max(level, 0.0)) ** 4.5, []
        for s in range(sides):
            a = math.tau * s / sides
            reach = 0.0
            for at, long, wide in roots:
                bent = at + 0.5 * spread * noise.noise(Vector((at, seed, 0.0)))
                off = (a - bent + math.pi) % math.tau - math.pi
                reach = max(reach, long * spread * math.exp(-(off / (wide * (1.6 - 0.75 * spread))) ** 2))
            r = base * (1.0 + 0.55 * spread) + reach + (0.03 + 0.05 * spread) * noise.noise(Vector((math.cos(a) * 3.0, math.sin(a) * 3.0, z * 3.0 + seed)))
            row.append(bm.verts.new((points[k].x * max(0.0, level) + math.cos(a) * r, points[k].y * max(0.0, level) + math.sin(a) * r, z)))
        rows.append(row)
    for r in range(len(rows) - 1):
        for s in range(sides):
            n = (s + 1) % sides
            face = bm.faces.new((rows[r][s], rows[r + 1][s], rows[r + 1][n], rows[r][n]))
            for loop, (i, j) in zip(face.loops, ((r, s), (r + 1, s), (r + 1, s + 1), (r, s + 1))):
                loop[uv].uv = (left + (right - left) * abs((j / sides * 4.0) % 2.0 - 1.0), (1.0 - levels[i]) * high / 1.1)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    parts.append(C._finish("foot", bm, "timber", (0.38, 0.35, 0.32)))
    return parts


def candles(count):
    """Burnt-down candles in their pools of wax, still lit."""
    parts = []
    for k in range(count):
        a, away = math.tau * k / count + rng.uniform(-0.4, 0.4), rng.uniform(0.06, 0.32) if k else 0.0
        x, y = math.cos(a) * away, math.sin(a) * away
        tall, r = rng.uniform(0.09, 0.3), rng.uniform(0.028, 0.045)
        light = tone(WAX, 0.08)
        parts.append(lathe([(0.0, 0.0), (r * rng.uniform(2.0, 2.8), 0.0), (r * 1.6, 0.012), (r * 1.12, 0.035), (r, tall * 0.6), (r * 1.08, tall * 0.8), (r, tall),
                            (r * 0.55, tall - 0.012), (0.0, tall - 0.012)], (x, y, 0.0), "bone", 10, light))
        for _ in range(3):
            b = rng.uniform(0.0, math.tau)
            end = tall * rng.uniform(0.2, 0.6)
            parts.append(pole([(x + math.cos(b) * r, y + math.sin(b) * r, tall - 0.01), (x + math.cos(b) * r * 1.1, y + math.sin(b) * r * 1.1, end)], [0.007, 0.011], "bone", 4, tint=light))
        parts.append(lathe([(0.0, 0.0), (0.013, 0.016), (0.011, 0.04), (0.0, 0.085)], (x, y, tall + 0.004), "flame", 6))
    return parts


# --- The smithies -----------------------------------------------------------------------------------

def house(name):
    """A smithy that burned: broken walls round a paved floor, a doorway, a window, charred roof beams."""
    width, depth, door, (north, west, east, south) = HOUSES[name]
    hw, hd = width * 0.5, depth * 0.5
    m = Mason(tint=(0.52, 0.48, 0.44))
    m.wall((-hw, hd), (hw, hd), ragged(north, north * 0.85, width, 0.5, (width * 0.78, 0.9, 1.3)),
           holes=[(width * 0.36, width * 0.36 + 0.8, 1.1, 1.95)])
    m.wall((-hw, -hd + WALL * 0.5), (-hw, hd - WALL * 0.5), ragged(west * 0.55, west * 1.15, depth - WALL, 0.45),
           holes=[(depth * 0.52, depth * 0.52 + 0.7, 1.0, 1.7)] if west > 2.0 else [])
    m.wall((hw, -hd + WALL * 0.5), (hw, hd - WALL * 0.5), ragged(east * 0.5, east * 1.2, depth - WALL, 0.45))
    m.wall((-hw, -hd), (door[0], -hd), ragged(south * 1.3, south, door[0] + hw, 0.3))
    m.wall((door[1], -hd), (hw, -hd), ragged(south, south * 1.3, hw - door[1], 0.3))
    # Doorstep, floor and the stones that came down.
    m.lay(((door[0] + door[1]) * 0.5, -hd, 0.0), (door[1] - door[0], WALL * 1.3, 0.07), tint=DARK)
    y = -hd + WALL
    while y < hd - WALL * 0.6:
        deep = min(rng.uniform(0.45, 0.7), hd - WALL * 0.45 - y)
        x = -hw + WALL * 0.5
        while x < hw - WALL * 0.6:
            wide = min(rng.uniform(0.45, 0.95), hw - WALL * 0.5 - x)
            if rng.random() > 0.13:
                m.lay((x + wide * 0.5, y + deep * 0.5, -0.02), (wide - 0.012, deep - 0.012, 0.08 + rng.uniform(-0.008, 0.008)), tint=(0.36, 0.335, 0.31), loose=0.006)
            x += wide
        y += deep
    m.fallen((hw * 0.72, hd * 0.55), (0.9, 0.8), 24, (0.18, 0.42), 0.5)
    m.fallen((-hw * 0.8, -hd * 0.3), (0.5, 0.9), 12, (0.16, 0.36), 0.25)
    m.fallen((hw * 0.4, -hd - 0.4), (1.2, 0.35), 9, (0.14, 0.34), 0.08)
    m.fallen((-hw * 0.2, hd + 0.5), (1.6, 0.4), 9, (0.16, 0.38), 0.1)
    walls = m.build()
    seed = Vector((rng.uniform(0, 40), 0.0, 0.0))
    # Soot up the inside of the walls.
    tint_where(walls, lambda p: 0.75 * max(0.0, min(1.0, 0.45 + p.z * 0.35 + noise.fractal(p * 1.1 + seed, 1.0, 2.0, 3)))
               if abs(p.x) < hw - 0.05 and abs(p.y) < hd - 0.05 and p.z > 0.15 else 0.0, (0.26, 0.24, 0.23))
    parts = [walls]
    for a, b, wide in (((-hw * 0.55, hd - 0.2, north * 0.9), (-hw * 0.1, -hd * 0.45, 0.12), 0.2), ((hw * 0.15, hd - 0.2, north * 0.72), (hw * 0.5, -hd * 0.2, 0.1), 0.18),
                       ((-hw * 0.7, -hd * 0.1, 0.12), (hw * 0.35, hd * 0.12, 0.34), 0.19), ((-hw + 0.1, hd * 0.3, west * 0.8), (-hw * 0.35, -hd * 0.62, 0.1), 0.16)):
        parts.append(beam(a, b, wide, wide * 0.9, tone(CHAR, 0.3), 0.03, 0.25))
    for _ in range(9):
        x, y, a = rng.uniform(-hw * 0.7, hw * 0.7), rng.uniform(-hd * 0.6, hd * 0.7), rng.uniform(0.0, math.pi)
        way = Vector((math.cos(a), math.sin(a), rng.uniform(-0.03, 0.12))) * rng.uniform(0.35, 0.75)
        parts.append(board(Vector((x, y, 0.09)) - way, Vector((x, y, 0.09)) + way, 0.15, 0.03, "planks", tint=tone(CHAR, 0.35)))
    return parts


def chimney():
    """A smithy's chimney still standing on its hearth, the top broken off."""
    m = Mason(tint=(0.5, 0.455, 0.41))
    z, row = 0.0, 0
    while z < 5.2:
        tall = 0.25 * rng.uniform(0.88, 1.15)
        half = 0.72 if z < 1.35 else max(0.46, 0.72 - (z - 1.35) * 0.4)
        m.ring((0.0, 0.0), (half, half * 0.86), z, tall, 0.3, (-0.36, 0.36) if z < 0.92 else None, block=0.42)
        z += tall
        row += 1
    m.lay((0.0, -0.5, 1.0), (1.1, 0.34, 0.24))
    m.ring((0.0, 0.0), (0.56, 0.5), z, 0.14, 0.34, block=0.55, tint=DARK)
    m.fallen((0.2, 0.2), (0.45, 0.4), 6, (0.16, 0.26), 0.0)
    for k, at in enumerate(((-0.3, -0.3, 5.42), (0.32, 0.22, 5.44), (0.05, 0.32, 5.4))):
        m.lay(at, (0.34, 0.28, 0.2), loose=0.35)
    m.fallen((0.9, -0.6), (0.5, 0.6), 10, (0.14, 0.3), 0.06)
    m.lay((0.0, 0.1, 0.03), (0.8, 0.8, 0.08), tint=SOOT)
    stack = m.build()
    tint_where(stack, lambda p: 0.85 if abs(p.x) < 0.5 and -0.5 < p.y < 0.4 and p.z < 1.0 else 0.65 * max(0.0, min(1.0, (p.z - 4.3) * 0.9)), (0.2, 0.18, 0.17))
    return [stack, lumps([((rng.uniform(-0.3, 0.3), rng.uniform(-0.35, 0.2), 0.12), rng.uniform(0.08, 0.16), tone(SOOT, 0.4), 0.8) for _ in range(14)])]


def _coal_bed(at, half, height, count, size=(0.13, 0.27), hot=0.6):
    """Coals heaped in a bed, dull at the edges and hottest in the middle (the red in their color says how
    hot each one is)."""
    items = []
    for _ in range(count):
        a, away = rng.uniform(0.0, math.tau), math.sqrt(rng.random())
        heat = max(0.0, min(1.0, hot * 1.5 * (1.0 - away ** 1.6) + rng.uniform(-0.3, 0.25)))
        items.append(((at[0] + math.cos(a) * away * half[0], at[1] + math.sin(a) * away * half[1], at[2] + height * (1.0 - away ** 2) * rng.uniform(0.6, 1.0)),
                      rng.uniform(*size), (heat, heat, heat), 0.85))
    return lumps(items, "coals")


def anvil_parts(at, yaw=0.0, stump=True):
    """An anvil on its block: feet, waist, face and horn."""
    m = Mason(tint=(0.85, 0.85, 0.87), material="iron", spread=0.05, tile=0.8)
    base = 0.5 if stump else 0.0
    for z, size in ((0.04, (0.36, 0.25, 0.08)), (0.13, (0.2, 0.14, 0.12)), (0.24, (0.5, 0.15, 0.12))):
        m.lay((0.0, 0.0, base + z), size, wear=0.012, chips=0.0)
    m.lay((-0.02, 0.0, base + 0.305), (0.44, 0.15, 0.022), wear=0.004, chips=0.0, tint=(1.5, 1.5, 1.55))
    parts = [m.build(), lathe([(0.07, 0.0), (0.062, 0.1), (0.035, 0.22), (0.0, 0.3)], (0.23, 0.0, base + 0.25), "iron", 10, (0.95, 0.95, 0.97),
                              Matrix.Rotation(math.pi * 0.5, 3, 'Y'))]
    if stump:
        block = lathe([(0.0, 0.0), (0.33, 0.0), (0.29, 0.08), (0.27, 0.46), (0.25, 0.5), (0.0, 0.5)], (0.0, 0.0, 0.0), "timber", 14, (0.55, 0.48, 0.42), scale_uv=0.5)
        parts += [block, lathe([(0.285, 0.33), (0.295, 0.33), (0.29, 0.39), (0.28, 0.39)], (0.0, 0.0, 0.0), "iron", 14)]
        # The hammer left on it.
        parts += [pole([(-0.32, -0.1, base + 0.36), (0.02, 0.03, base + 0.345)], [0.014, 0.012], sides=6)]
        h = Mason(tint=(1.0, 1.0, 1.02), material="iron", spread=0.02, tile=0.6)
        h.lay((0.04, 0.035, base + 0.36), (0.075, 0.18, 0.07), Matrix.Rotation(0.36, 3, 'Z'), wear=0.008, chips=0.0)
        parts.append(h.build())
    return tip(parts, (0.0, 0.0), at, yaw)


def anvil():
    return anvil_parts((0.0, 0.0, 0.0))


def forge():
    """One of the great forges: a walled hearth heaped with glowing coal, an iron hood over its back and a
    chimney taller than the walls behind it; bellows on one side and an anvil on the other."""
    m = Mason(tint=(0.46, 0.425, 0.39))
    half, z = (1.8, 1.2), 0.0
    while z < 0.92:
        tall = 0.3 * rng.uniform(0.9, 1.12)
        m.ring((0.0, 0.0), half, z, tall, 0.45, block=0.62)
        z += tall
    # Coping round the rim, one stone gone.
    for side in range(4):
        along, out = (half[0], half[1]) if side % 2 == 0 else (half[1], half[0])
        turn = Matrix.Rotation(side * math.pi * 0.5, 3, 'Z')
        count = round(along * 2.0 / 0.75)
        for k in range(count):
            if side == 0 and k == 1:
                continue
            at = turn @ Vector((-along + 2.0 * along * (k + 0.5) / count, -out + 0.24, 0.0))
            m.lay((at.x, at.y, z + 0.08), (2.0 * along / count - 0.01, 0.56, 0.17), turn, loose=0.025, tint=(0.56, 0.52, 0.48), wear=0.03)
    # The chimney, stepping in as it climbs.
    level, back = 0.0, 1.95
    while level < 6.7:
        tall = 0.34 * rng.uniform(0.9, 1.12)
        wide = 1.15 if level < 2.6 else max(0.68, 1.15 - (level - 2.6) * 0.32)
        m.ring((0.0, back), (wide, wide * 0.8), level, tall, 0.36, block=0.6)
        level += tall
    m.ring((0.0, back), (0.78, 0.64), level, 0.16, 0.4, block=0.7, tint=DARK)
    for at in ((-0.5, back - 0.35, level + 0.24), (0.52, back + 0.2, level + 0.25), (0.1, back + 0.42, level + 0.22)):
        m.lay(at, (0.42, 0.34, 0.22), loose=0.3)
    m.fallen((-1.9, 1.3), (0.6, 0.7), 12, (0.18, 0.4), 0.15)
    m.fallen((1.7, 1.7), (0.5, 0.6), 8, (0.16, 0.36), 0.1)
    m.lay((0.0, 0.0, 0.72), (3.0, 1.9, 0.14), tint=SOOT)
    stones = m.build()
    tint_where(stones, lambda p: 0.8 * max(0.0, 1.0 - (Vector((p.x * 0.62, p.y, 0.0)).length) / 1.15) if p.z > 0.6 and p.y < 1.1 else 0.0, (0.2, 0.17, 0.15))
    tint_where(stones, lambda p: 0.7 * max(0.0, min(1.0, (p.z - 4.6) * 0.6)) if p.y > 1.0 else 0.0, (0.25, 0.23, 0.22))
    parts = [stones, _coal_bed((0.0, -0.05, 0.82), (1.18, 0.66), 0.34, 150, hot=0.72)]
    # The hood: riveted plates on two posts.
    low = [(-1.45, -0.15), (1.45, -0.15), (1.45, 1.3), (-1.45, 1.3)]
    high = [(-0.62, 0.95), (0.62, 0.95), (0.62, 1.35), (-0.62, 1.35)]
    for side in (0, 1, 3):
        a, b, c, d = low[side], low[(side + 1) % 4], high[(side + 1) % 4], high[side]
        rows = [[Vector((*a, 2.05)).lerp(Vector((*b, 2.05)), j / 4).lerp(Vector((*d, 3.35)).lerp(Vector((*c, 3.35)), j / 4), i / 4) for j in range(5)] for i in range(5)]
        for push in (0.0, 0.03):
            plate = sheet([[p + Vector((0.0, push, -push)) for p in row] for row in (rows if push else rows[::-1])], 1.2, "hood", "iron", tone((0.75, 0.72, 0.7), 0.08))
            parts.append(plate)
    for (x0, y0), (x1, y1) in ((low[0], low[1]), (low[1], low[2]), (low[0], low[3])):
        parts.append(bar((x0, y0, 2.05), (x1, y1, 2.05), 0.04, 0.15))
    for x in (-1.4, 1.4):
        parts.append(pole([(x, -0.13, 1.1), (x, -0.13, 2.1)], [0.045, 0.045], "iron", 8))
        for k in range(5):
            parts.append(lathe([(0.0, 0.03), (0.02, 0.016), (0.026, 0.0)], (x * (0.95 - 0.2 * k), -0.225, 2.05), "iron", 6, turn=Matrix.Rotation(math.pi * 0.5, 3, 'X')))
    # The bellows: two boards and the leather between, their nozzle in the hearth's side.
    bag = [[Vector((-1.95 - 0.95 * i / 6, (0.05 + 0.3 * math.sin(min(1.0, i / 4.5) * math.pi * 0.5)) * math.cos(a), 0.86 + (0.05 + 0.2 * i / 6) * math.sin(a) * (0.86 + 0.14 * math.cos(a * 6))))
            for a in (math.tau * j / 18 for j in range(18))] for i in range(7)]
    parts.append(sheet(bag, 0.6, "bag", "leather", (0.75, 0.6, 0.5), closed=True))
    for side in (-1, 1):
        parts.append(board((-1.98, 0.0, 0.86 + side * 0.07), (-3.0, 0.0, 0.86 + side * 0.28), 0.6, 0.035, "planks"))
    parts.append(pole([(-2.0, 0.0, 0.86), (-1.62, 0.0, 0.88)], [0.06, 0.035], "iron", 8))
    for x, y in ((-2.3, 0.3), (-2.3, -0.3), (-2.95, 0.3), (-2.95, -0.3)):
        parts.append(pole([(x, y, 0.0), (x, y, 0.72)], [0.045, 0.04], sides=7))
    # Tongs and hammers hung along the front.
    parts.append(bar((-1.1, -1.24, 0.82), (0.9, -1.24, 0.82), 0.02, 0.05))
    for k in range(5):
        x = -0.95 + 0.4 * k
        parts.append(pole([(x, -1.27, 0.86), (x + rng.uniform(-0.04, 0.04), -1.27, 0.32)], [0.012, 0.011], "iron" if k % 2 else "timber", 5))
        if k % 2 == 0:
            head = Mason(tint=(1.0, 1.0, 1.0), material="iron", spread=0.05, tile=0.6)
            head.lay((x, -1.27, 0.32), (0.17, 0.07, 0.07), wear=0.01, chips=0.0)
            parts.append(head.build())
    return parts + anvil_parts((2.6, -1.4, 0.0), 0.4)


def rails():
    """A length of the ore line: rails spiked to sleepers in the dirt."""
    long, parts = 2.6, []
    for k in range(4):
        x = -long * 0.5 + long * (k + 0.5) / 4 + rng.uniform(-0.05, 0.05)
        parts.append(board((x, -0.68, 0.015), (x + rng.uniform(-0.05, 0.05), 0.68, 0.015), 0.2, 0.07, "timber", tint=tone((0.6, 0.53, 0.46), 0.2), wear=0.02))
    for side in (-1, 1):
        parts.append(bar((-long * 0.5 - 0.01, side * 0.45, 0.075), (long * 0.5 + 0.01, side * 0.45, 0.075), 0.055, 0.05, tint=(1.1, 1.05, 1.0)))
    return parts


def ore_cart():
    """A mine cart heaped with ore."""
    parts = []
    corners = lambda z: [(sx * (0.5 + 0.12 * z), sy * (0.3 + 0.12 * z)) for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1))]  # noqa: E731
    for side in range(4):
        for k in range(3):
            z = 0.42 + 0.19 * k
            low, high = corners(k / 3), corners((k + 1) / 3)
            a, b = Vector((*low[side], z)), Vector((*low[(side + 1) % 4], z))
            up = (Vector((*high[side], z + 0.19)) + Vector((*high[(side + 1) % 4], z + 0.19))) * 0.5 - (a + b) * 0.5
            lean = math.atan2(math.hypot(up.x, up.y), up.z)
            parts.append(board(a + up * 0.5, b + up * 0.5, 0.185, 0.035, "planks", roll=math.pi * 0.5 + (lean if side in (0, 1) else lean), tint=tone((0.62, 0.56, 0.5), 0.15)))
    for z, share in ((0.44, 0.0), (0.97, 1.0)):
        ring = [Vector((*p, z)) for p in corners(share)]
        for a, b in zip(ring, ring[1:] + ring[:1]):
            grow = Vector((a.x + b.x, a.y + b.y, 0.0)).normalized() * 0.025
            parts.append(bar(a + grow, b + grow, 0.02, 0.07))
    for low, high in zip(corners(0.0), corners(1.0)):
        parts.append(bar((low[0] * 1.03, low[1] * 1.05, 0.38), (high[0] * 1.03, high[1] * 1.05, 1.0), 0.06, 0.06))
    parts.append(board((-0.52, 0.0, 0.38), (0.52, 0.0, 0.38), 0.6, 0.06, "timber"))
    for x in (-0.33, 0.33):
        parts.append(pole([(x, -0.52, 0.17), (x, 0.52, 0.17)], [0.025, 0.025], "iron", 6))
        for side in (-1, 1):
            parts += wheel((x, side * 0.46, 0.18), 0.17, 0.0, 0.0, 5)
    ore = [((rng.uniform(-0.42, 0.42), rng.uniform(-0.24, 0.24), 0.9 + rng.uniform(0.0, 0.16)), rng.uniform(0.16, 0.32), tone((0.3, 0.22, 0.17), 0.35), 0.85) for _ in range(26)]
    ore += [((rng.uniform(-0.9, 0.9), rng.choice((-1, 1)) * rng.uniform(0.55, 0.85), 0.05), rng.uniform(0.08, 0.2), tone((0.3, 0.22, 0.17), 0.35), 0.8) for _ in range(9)]
    return parts + [lumps(ore)]


def scaffold():
    """Lashed poles, a plank deck and a ladder up to it."""
    parts = []
    for x in (-1.0, 1.0):
        for y in (-0.5, 0.5):
            parts.append(pole([(x + rng.uniform(-0.04, 0.04), y, -0.1), (x + rng.uniform(-0.08, 0.08), y + rng.uniform(-0.05, 0.05), rng.uniform(2.9, 3.6))], [0.055, 0.04]))
            for z in (0.85, 1.7):
                parts.append(lathe([(0.06, -0.05), (0.075, 0.0), (0.06, 0.05)], (x, y, z), "rope", 8, ROPE, scale_uv=4.0))
        parts.append(pole([(x, -0.75, 1.7), (x, 0.75, 1.72)], [0.045, 0.04]))
    for y in (-0.5, 0.5):
        parts += [pole([(-1.3, y * 1.12, 1.66), (1.3, y * 1.12, 1.68)], [0.045, 0.04]), pole([(-1.25, y * 1.14, 0.84), (1.25, y * 1.14, 0.88)], [0.04, 0.036])]
    parts += [pole([(-1.05, -0.58, 0.1), (1.05, -0.6, 1.66)], [0.036, 0.034]), pole([(1.05, 0.6, 0.1), (-1.05, 0.58, 1.66)], [0.036, 0.034])]
    for k in range(6):
        if k != 4:
            y = -0.52 + k * 0.21
            parts.append(board((-1.35 + rng.uniform(-0.1, 0.1), y, 1.78), (1.35 + rng.uniform(-0.1, 0.1), y, 1.78), 0.2, 0.04, "planks", tint=tone(DECK, 0.18)))
    foot, head = Vector((0.62, -1.35, 0.0)), Vector((0.62, -0.62, 2.2))
    for x in (-0.2, 0.2):
        parts.append(pole([foot + Vector((x, 0.0, 0.0)), head + Vector((x, 0.0, 0.0))], [0.032, 0.028], sides=7))
    for k in range(7):
        if k != 3:
            at = foot.lerp(head, (k + 0.7) / 7.4)
            parts.append(pole([at - Vector((0.24, 0.0, 0.0)), at + Vector((0.24, 0.0, 0.0))], [0.02, 0.02], sides=6))
    return parts


# --- The prison yard --------------------------------------------------------------------------------

def _chain(at, drop, size=0.05):
    """Links hanging down from a point."""
    parts, count = [], max(2, int(drop / (size * 1.5)))
    for k in range(count):
        turn = Matrix.Rotation(math.pi * 0.5, 3, 'X') @ Matrix.Rotation(k * math.pi * 0.5, 3, 'Y')
        parts.append(lathe([(size * 0.55, -size * 0.14), (size * 0.85, 0.0), (size * 0.55, size * 0.14)], Vector(at) - Vector((0.0, 0.0, drop * (k + 0.5) / count)), "iron", 7, turn=turn))
    return parts


def cage(door_open=False, dead=True):
    """An iron cage a man can't stand straight in for long: banded bars, a barred roof, a door."""
    parts = C.remains(6) if dead else []
    for obj in parts:
        obj.matrix_world = Matrix.Translation((0.15, 0.2, 0.09)) @ obj.matrix_world
    half, tall = 1.02, 2.1
    for sx in (-1, 1):
        for sy in (-1, 1):
            parts.append(bar((sx * half, sy * half, -0.05), (sx * half, sy * half, tall + 0.03), 0.085, 0.085))
    for side in range(4):
        turn = Matrix.Rotation(side * math.pi * 0.5, 3, 'Z')
        gap = side == 0
        for z in (0.12, 1.08, tall):
            for a, b in (((-half, -0.42), (0.42, half)) if gap and z < tall else ((-half, half),)):
                parts.append(bar(turn @ Vector((a, -half - 0.02, z)), turn @ Vector((b, -half - 0.02, z)), 0.022, 0.085))
        for k in range(1, 10):
            x = -half + 2.0 * half * k / 10
            if gap and abs(x) < 0.43:
                continue
            push = rng.uniform(0.05, 0.16) * rng.choice((-1, 1)) if rng.random() < 0.1 else 0.0
            parts.append(pole([turn @ Vector((x, -half, 0.05)), turn @ Vector((x + push, -half + abs(push) * 0.5, 1.1)), turn @ Vector((x, -half, tall))], [0.017] * 3, "iron", 5))
    # The door, on its hinges at the left.
    swing = Matrix.Translation((-0.42, -half - 0.02, 0.0)) @ Matrix.Rotation(-1.9 if door_open else 0.0, 4, 'Z')
    door = [bar((0.02, 0.0, z), (0.82, 0.0, z), 0.024, 0.075) for z in (0.16, 1.06, 1.96)]
    door += [pole([(0.05 + 0.15 * k, 0.0, 0.14), (0.05 + 0.15 * k, 0.0, 1.98)], [0.016, 0.016], "iron", 5) for k in range(6)]
    door.append(bar((0.68, -0.03, 0.98), (0.84, -0.03, 0.98), 0.05, 0.16, tint=(1.2, 1.2, 1.2)))
    for obj in door:
        obj.matrix_world = swing @ obj.matrix_world
    parts += door
    for k in range(9):
        t = -half + 2.0 * half * k / 8
        parts.append(pole([(t, -half, tall + 0.02), (t, half, tall + 0.02)], [0.015, 0.015], "iron", 5))
    for t in (-0.5, 0.0, 0.5):
        parts.append(bar((-half, t, tall + 0.04), (half, t, tall + 0.04), 0.07, 0.02))
    parts.append(lathe([(0.1, -0.02), (0.14, 0.0), (0.1, 0.02)], (0.0, 0.0, tall + 0.16), "iron", 12, turn=Matrix.Rotation(math.pi * 0.5, 3, 'X')))
    for k in range(7):
        parts.append(board((-half + 0.05, -0.87 + 0.29 * k, 0.06), (half - 0.05, -0.87 + 0.29 * k, 0.06), 0.27, 0.035, "planks", tint=tone((0.45, 0.4, 0.36), 0.2)))
    return parts


def gibbet():
    """A man-shaped cage hung from a post at the roadside, someone still in it."""
    found = B.load(0.22)
    dead = [C.dye(obj, "bone", C.BONE) for obj in found.values()]
    low = min(v.co.z for obj in dead for v in obj.data.vertices)
    points = [v.co for obj in dead for v in obj.data.vertices]
    cx, cy = (max(p.x for p in points) + min(p.x for p in points)) * 0.5, (max(p.y for p in points) + min(p.y for p in points)) * 0.5
    turn = Matrix.Translation((1.12, 0.0, 1.06)) @ Matrix.Rotation(0.05, 4, 'Y') @ Matrix.Rotation(0.4, 4, 'Z') @ Matrix.Diagonal((0.82, 0.9, 0.95, 1.0))
    for obj in dead:
        obj.data.transform(turn @ Matrix.Translation((-cx, -cy, -low)))
        weather(obj, 0.0, 0.5, 3.0)
    parts = dead
    parts.append(beam((0.0, 0.0, -0.3), (0.03, 0.0, 3.95), 0.24, 0.22, (0.6, 0.54, 0.47)))
    parts.append(beam((-0.35, 0.0, 3.62), (1.4, 0.0, 3.66), 0.18, 0.2, (0.6, 0.54, 0.47)))
    parts.append(beam((0.02, 0.0, 2.75), (0.85, 0.0, 3.58), 0.13, 0.13, (0.55, 0.5, 0.44)))
    parts += _chain((1.12, 0.0, 3.58), 0.5)
    shape = [(0.04, 3.06), (0.15, 2.98), (0.19, 2.8), (0.2, 2.62), (0.3, 2.44), (0.31, 2.1), (0.28, 1.75), (0.24, 1.35), (0.2, 1.04)]
    for k in range(9):
        a = math.tau * k / 9
        parts.append(pole([(1.12 + math.cos(a) * r, math.sin(a) * r, z) for r, z in shape], [0.013] * len(shape), "iron", 4, knots=0.0))
    for r, z in ((0.15, 2.98), (0.2, 2.64), (0.31, 2.3), (0.31, 2.0), (0.28, 1.7), (0.24, 1.36), (0.2, 1.04)):
        parts.append(lathe([(r, -0.022), (r + 0.012, -0.022), (r + 0.012, 0.022), (r, 0.022), (r, -0.022)], (1.12, 0.0, z), "iron", 14))
    parts.append(lathe([(0.0, 0.0), (0.2, 0.0), (0.2, 0.02), (0.0, 0.02)], (1.12, 0.0, 1.02), "iron", 12))
    m = Mason()
    m.fallen((0.0, 0.0), (0.4, 0.4), 12, (0.13, 0.28), 0.12)
    return parts + [m.build()]


def _noose(at, drop):
    at = Vector(at)
    parts = [pole([at, at - Vector((0.0, 0.0, drop * 0.5)), at - Vector((0.0, 0.0, drop))], [0.014] * 3, "rope", 6, tint=ROPE)]
    low = at - Vector((0.0, 0.0, drop))
    parts.append(lathe([(0.02, -0.1), (0.032, -0.08), (0.03, 0.05), (0.018, 0.07)], low, "rope", 7, ROPE, scale_uv=4.0))
    loop = [low + Vector((math.sin(a) * 0.1, 0.0, -0.24 + math.cos(a) * 0.15)) for a in (math.tau * k / 14 for k in range(15))]
    return parts + [pole(loop, 0.013, "rope", 6, tint=ROPE)]


def gallows():
    """The hangman's stage: planks on posts, steps up, three ropes from one beam."""
    parts, wide, deep, top = [], 1.9, 1.25, 0.92
    wood = (0.62, 0.55, 0.48)
    for x in (-wide + 0.15, 0.0, wide - 0.15):
        for y in (-deep + 0.15, deep - 0.15):
            parts.append(beam((x, y, -0.1), (x, y, top - 0.12), 0.17, 0.17, tone(wood, 0.1)))
        parts.append(beam((x, -deep, top - 0.12), (x, deep, top - 0.12), 0.13, 0.13, tone(wood, 0.1)))
    count = 17
    for k in range(count):
        if k in (11,):
            continue
        x = -wide + 2.0 * wide * (k + 0.5) / count
        parts.append(board((x, -deep - rng.uniform(0.0, 0.08), top), (x, deep + rng.uniform(0.0, 0.08), top), 2.0 * wide / count - 0.012, 0.045, "planks", tint=tone(DECK, 0.16)))
    for x in (-1.6, 1.6):
        parts.append(beam((x, 0.55, 0.0), (x, 0.55, 3.85), 0.2, 0.2, tone(wood, 0.08)))
        parts.append(beam((x, 0.55, 3.05), (x * 0.52, 0.55, 3.68), 0.12, 0.12, tone(wood, 0.08)))
        parts.append(beam((x, 0.65, top), (x, 1.2, 0.05), 0.12, 0.12, tone(wood, 0.08)))
    parts.append(beam((-2.05, 0.55, 3.76), (2.05, 0.55, 3.8), 0.22, 0.2, tone(wood, 0.08)))
    for x, drop in ((-0.85, 1.15), (0.0, 1.0), (0.85, 0.42)):
        parts.append(lathe([(0.115, -0.05), (0.135, 0.0), (0.115, 0.05)], (x, 0.55, 3.78), "rope", 10, ROPE, turn=Matrix.Rotation(math.pi * 0.5, 3, 'Y'), scale_uv=4.0))
        parts += _noose((x, 0.55, 3.66), drop)
    for k in range(4):
        z = 0.2 + 0.21 * k
        parts.append(board((-1.55, -deep - 0.95 + 0.24 * k, z), (-0.75, -deep - 0.95 + 0.24 * k, z), 0.25, 0.045, "planks", tint=tone(DECK, 0.12)))
    for x in (-1.6, -0.7):
        parts.append(board((x, -deep - 1.1, 0.02), (x, -deep + 0.02, top - 0.05), 0.07, 0.17, "timber", tint=tone(wood, 0.1)))
    return parts


def pillar():
    """A square gatepost of hewn stone under a cap."""
    m = Mason(tint=(0.52, 0.49, 0.45))
    z = 0.0
    m.ring((0.0, 0.0), (0.53, 0.53), z, 0.24, 0.5, block=0.55)
    z = 0.22
    while z < 3.05:
        tall = 0.3 * rng.uniform(0.9, 1.12)
        m.ring((0.0, 0.0), (0.44, 0.44), z, tall, 0.42, block=0.5)
        z += tall
    m.lay((0.0, 0.0, z + 0.08), (1.08, 1.08, 0.17), wear=0.035, tint=DARK)
    m.lay((0.0, 0.0, z + 0.24), (0.72, 0.72, 0.17), wear=0.05, tint=DARK)
    m.fallen((0.0, 0.0), (0.9, 0.9), 6, (0.12, 0.26), 0.0)
    return [m.build()]


def low_wall(long=3.4):
    """A yard's low wall, crumbled at one end."""
    m = Mason(tint=(0.54, 0.505, 0.46))
    m.wall((-long * 0.5, 0.0), (long * 0.5, 0.0), ragged(1.5, 0.75, long, 0.4), 0.62, 0.28, (0.4, 0.85))
    m.fallen((long * 0.3, -0.6), (1.0, 0.35), 10, (0.16, 0.38), 0.08)
    m.fallen((-0.2, 0.6), (1.4, 0.3), 7, (0.14, 0.32), 0.05)
    return [m.build()]


# --- War --------------------------------------------------------------------------------------------

def trebuchet():
    """A great trebuchet brought down: one frame still up, the other fallen in, the throwing arm across
    its axle with the sling end in the mud, the counterweight's box burst open."""
    wood, parts = (0.56, 0.5, 0.44), []

    def timber(a, b, wide, tall=None, charred=0.0):
        color = tone(tuple(w * (1.0 - charred) + c * charred for w, c in zip(wood, CHAR)), 0.12)
        parts.append(beam(a, b, wide, tall, color, 0.024, 0.3 if charred else 0.04))

    def band(at, along, wide, tall):
        """An iron strap round a beam."""
        frame = C._frame(Vector(along))
        for y, z, w, t in ((0.0, tall * 0.5, wide, 0.02), (0.0, -tall * 0.5, wide, 0.02), (wide * 0.5, 0.0, 0.02, tall), (-wide * 0.5, 0.0, 0.02, tall)):
            a = Vector(at) + frame @ Vector((-0.05, y, z))
            strap = bar(a, a + frame @ Vector((0.1, 0.0, 0.0)), max(w, 0.02), max(t, 0.02))
            parts.append(strap)

    timber((-3.8, -1.35, 0.5), (3.7, -1.35, 0.46), 0.34, 0.32)
    timber((-3.6, 1.4, 0.48), (0.9, 1.3, 0.44), 0.34, 0.32)
    timber((1.2, 1.55, 0.2), (3.9, 2.0, 0.24), 0.34, 0.32, 0.5)
    for x, skew in ((-3.3, 0.05), (-1.1, -0.04), (1.0, 0.1), (3.2, 0.22)):
        timber((x, -1.7, 0.72), (x + skew, 1.75, 0.68 if x < 2.0 else 0.3), 0.26)
    # The frame that stands, its braces and bands.
    apex = Vector((0.15, -1.35, 4.5))
    timber((-1.9, -1.35, 0.6), apex, 0.28)
    timber((2.2, -1.35, 0.6), apex, 0.28)
    timber((-1.0, -1.35, 2.35), (1.35, -1.35, 2.3), 0.18)
    timber((0.15, -1.35, 0.6), (0.15, -1.35, 2.3), 0.18)
    timber((-3.3, -1.35, 0.7), (-0.9, -1.32, 2.5), 0.16)
    band(apex - Vector((0.05, 0.0, 0.25)), (0.3, 0.0, 1.0), 0.32, 0.32)
    # The one that fell.
    timber((-1.7, 1.35, 0.62), (-0.3, 1.9, 3.1), 0.28, charred=0.6)
    timber((2.3, 1.3, 0.5), (-0.6, 2.6, 0.25), 0.28, charred=0.8)
    timber((-0.9, 2.9, 0.1), (1.4, 3.5, 0.16), 0.2, charred=0.7)
    # The axle and the arm lying over it.
    axle_a, axle_b = Vector((0.15, -1.75, 4.42)), Vector((0.45, 1.15, 2.9))
    parts.append(pole([axle_a, axle_b], [0.13, 0.13], "timber", 10, tint=tone(wood, 0.05)))
    tail, head = Vector((-5.2, 0.55, 0.12)), Vector((3.0, -0.75, 4.55))
    way = (head - tail).normalized()
    timber(tail, head, 0.32, 0.38)
    timber(tail.lerp(head, 0.45) + Vector((0.0, 0.05, 0.3)), head + Vector((0.0, 0.05, 0.3)), 0.26, 0.24)
    for t in (0.08, 0.3, 0.5, 0.62, 0.78, 0.95):
        band(tail.lerp(head, t) + (Vector((0.0, 0.02, 0.13)) if t > 0.46 else Vector()), way, 0.36, 0.44 if t < 0.46 else 0.7)
    frame = C._frame(way)
    for t in (0.55, 0.7, 0.86):
        middle, coil = tail.lerp(head, t) + Vector((0.0, 0.02, 0.14)), []
        for k in range(4 * 8 + 1):
            c, d = math.cos(math.tau * k / 8), math.sin(math.tau * k / 8)
            coil.append(middle + frame @ Vector((-0.11 + 0.055 * k / 8, 0.2 * max(-0.86, min(0.86, c * 1.3)), 0.38 * max(-0.86, min(0.86, d * 1.3)))))
        parts.append(pole(coil, 0.03, "rope", 5, tint=(0.62, 0.55, 0.45), knots=0.08))
    # The counterweight's box, its bottom fallen out.
    box = []
    for k in range(5):
        for y in (-0.62, 0.62):
            if (k, y) != (3, -0.62):
                box.append(board((-0.75, y, 0.12 + 0.24 * k), (0.75, y, 0.12 + 0.24 * k), 0.23, 0.06, "planks", roll=math.pi * 0.5))
        for x in (-0.78, 0.78):
            if (k, x) != (4, 0.78):
                box.append(board((x, -0.6, 0.12 + 0.24 * k), (x, 0.6, 0.12 + 0.24 * k), 0.23, 0.06, "planks", roll=math.pi * 0.5))
    for z in (0.12, 1.08):
        for a, b in (((-0.82, -0.66), (0.82, -0.66)), ((0.82, -0.66), (0.82, 0.66)), ((0.82, 0.66), (-0.82, 0.66)), ((-0.82, 0.66), (-0.82, -0.66))):
            box.append(bar((*a, z), (*b, z), 0.025, 0.1))
    parts += tip(box, (0.12, -0.28), (3.35, -0.15, 0.25), 0.35)
    parts += [rope(head, (3.3, -0.2, 1.55), 0.0, 0.026), rope(head + Vector((0.0, 0.1, 0.0)), (3.0, 0.4, 1.5), 0.0, 0.026)]
    m = Mason(tint=(0.5, 0.47, 0.44))
    m.fallen((3.9, -0.5), (1.1, 0.9), 26, (0.2, 0.42), 0.5)
    m.fallen((3.35, -0.1), (0.55, 0.45), 14, (0.2, 0.34), 1.0)
    parts.append(m.build())
    # Wheels, ropes, the sling with its stone.
    for at, yaw, lost in (((-3.0, -1.78, 0.62), 0.0, 1), ((2.8, -1.78, 0.62), 0.06, 0), ((-2.9, 1.82, 0.62), -0.05, 2)):
        parts += wheel(at, 0.62, yaw, 0.0, 8, lost)
    parts += wheel((2.6, 3.1, 0.12), 0.62, 0.3, 0.12, 8, 3, flat=True)
    parts += [rope(tail + Vector((0.0, 0.0, 0.1)), (-6.3, 0.9, 0.03), 0.02, 0.022), rope(tail + Vector((0.0, 0.1, 0.1)), (-6.4, 1.4, 0.03), 0.02, 0.022)]
    parts.append(sheet([[Vector((-6.75 + 0.55 * i / 5, 0.85 + 0.7 * j / 6, 0.02 + 0.09 * abs(math.sin(i * 1.1 + j * 0.8)))) for j in range(7)] for i in range(6)], 0.6, "sling", "leather", (0.7, 0.58, 0.5)))
    parts.append(lumps([((-6.9, 0.4, 0.2), 0.5, tone(DARK, 0.05), 0.95)]))
    for a, b in (((-1.5, -2.6, 0.05), (0.6, -2.9, 0.06)), ((-4.4, 2.3, 0.05), (-2.6, 2.7, 0.08)), ((0.8, 2.3, 0.08), (2.2, 2.6, 0.5))):
        parts.append(board(a, b, 0.2, 0.05, "planks", tint=tone(wood, 0.25)))
    return parts


TRENCH_LONG = 2.6


def trench():
    """A length of trench: banks of thrown-up earth shored with planks and stakes, duckboards down the
    middle. Its two ends match, so lengths run on into each other."""
    profile = [(-2.75, -0.05), (-2.35, 0.03), (-1.95, 0.09), (-1.6, 0.2), (-1.32, 0.32), (-1.1, 0.37), (-0.92, 0.31), (-0.8, 0.19), (-0.74, 0.02), (-0.35, 0.012), (0.0, 0.015)]
    profile += [(-y, z) for y, z in profile[-2::-1]]
    seed, steps = Vector((rng.uniform(0, 40), 0.0, 0.0)), 16
    bm = bmesh.new()
    bm.loops.layers.uv.new("UVMap")
    grid = []
    for i in range(steps + 1):
        x = -TRENCH_LONG * 0.5 + TRENCH_LONG * i / steps
        ease = math.sin(math.pi * i / steps) ** 0.6 if 0 < i < steps else 0.0
        row = []
        for y, z in profile:
            rough = noise.fractal(Vector((x * 1.5, y * 1.5, 0.0)) + seed, 1.0, 2.0, 3) * ease
            row.append(bm.verts.new((x, y + rough * 0.1, z * (1.0 + rough * 0.7) if z > 0.02 else z)))
        grid.append(row)
    for i in range(steps):
        for j in range(len(profile) - 1):
            bm.faces.new((grid[i][j], grid[i + 1][j], grid[i + 1][j + 1], grid[i][j + 1]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if sum(f.normal.z for f in bm.faces) < 0.0:
        bmesh.ops.reverse_faces(bm, faces=bm.faces)
    ground = settle(C._finish("trench", bm, "earth"), 0.3)
    tint_where(ground, lambda p: max(0.0, min(1.0, (0.95 - abs(p.y)) * 4.0)), (0.5, 0.47, 0.45))
    parts = [ground]
    for side in (-1, 1):
        for z in (0.12, 0.3):
            x = -TRENCH_LONG * 0.5 + rng.uniform(0.0, 0.3)
            while x < TRENCH_LONG * 0.5 - 0.4:
                long = rng.uniform(0.8, 1.3)
                if rng.random() < 0.8:
                    parts.append(board((x, side * 0.75, z), (min(x + long, TRENCH_LONG * 0.5 + 0.1), side * 0.75, z + rng.uniform(-0.04, 0.04)), 0.19, 0.035, "planks", roll=math.pi * 0.5,
                                       tint=tone((0.55, 0.49, 0.43), 0.2)))
                x += long + rng.uniform(0.0, 0.25)
        for k in range(3):
            x = -TRENCH_LONG * 0.5 + TRENCH_LONG * (k + rng.uniform(0.3, 0.7)) / 3
            parts.append(pole([(x, side * 0.69, -0.1), (x + rng.uniform(-0.05, 0.05), side * rng.uniform(0.7, 0.78), rng.uniform(0.5, 0.78))], [0.035, 0.03], sides=6, tip=0.09))
        parts.append(clods((0.0, side * 1.15, 0.42), (TRENCH_LONG * 0.45, 0.45), 16, (0.05, 0.13)))
    for k in range(6):
        if rng.random() < 0.78:
            x = -TRENCH_LONG * 0.5 + TRENCH_LONG * (k + 0.5) / 6
            parts.append(board((x, -0.5, 0.035), (x + rng.uniform(-0.08, 0.08), 0.5, 0.035), 0.19, 0.03, "planks", tint=tone((0.42, 0.37, 0.32), 0.2)))
    return parts


def dirt_heap():
    """Earth thrown up at the end of a trench."""
    return [mound((0.0, 0.0), (1.5, 1.15), 0.62, rough=0.7, sides=30, rings=8), clods((0.0, 0.0, 0.55), (1.45, 1.1), 40, (0.06, 0.2)),
            board((-0.9, -0.5, 0.18), (0.3, -0.85, 0.3), 0.2, 0.035, "planks", tint=(0.5, 0.44, 0.38))]


def stakes():
    """Two and a half metres of sharpened stakes set in a bank, leaning toward whoever charges."""
    parts = [mound((0.0, 0.25), (1.45, 0.6), 0.32, rough=0.6), clods((0.0, 0.25, 0.25), (1.4, 0.6), 18, (0.05, 0.14))]
    parts.append(pole([(-1.25, 0.05, 0.3), (1.25, 0.0, 0.32)], [0.07, 0.065], sides=9))
    for k in range(7):
        x = -1.1 + 0.37 * k + rng.uniform(-0.06, 0.06)
        if k == 4:
            parts.append(pole([(x, 0.35, 0.05), (x, -0.12, 0.55)], [0.05, 0.045], sides=7))
            continue
        reach = rng.uniform(0.75, 1.0)
        parts.append(pole([(x, 0.4, 0.0), (x + rng.uniform(-0.12, 0.12), -reach, reach * rng.uniform(1.1, 1.35))], [0.052, 0.04], sides=7, tip=0.24))
    return parts


def crater():
    """Where a burning stone came down: scorched earth thrown up in a ring, coals still glowing in it. One
    metre to its rim; the map stretches it."""
    sides, seed = 44, rng.uniform(0.0, 50.0)
    shape = [(0.0, 0.012), (0.25, 0.014), (0.5, 0.02), (0.68, 0.05), (0.8, 0.14), (0.9, 0.25), (0.98, 0.26), (1.1, 0.15), (1.28, 0.04), (1.5, -0.05)]
    bm = bmesh.new()
    bm.loops.layers.uv.new("UVMap")
    rows = []
    for r, z in shape:
        row = []
        for s in range(sides):
            a = math.tau * s / sides
            wave = noise.fractal(Vector((math.cos(a) * 1.8, math.sin(a) * 1.8, seed)), 1.0, 2.0, 3)
            grit = noise.fractal(Vector((math.cos(a) * r * 6.0, math.sin(a) * r * 6.0, seed + 9.0)), 1.0, 2.0, 3)
            out = r * (1.0 + 0.11 * wave)
            row.append(bm.verts.new((math.cos(a) * out, math.sin(a) * out, z * (1.0 + 0.55 * grit) if z > 0.03 else z)))
        rows.append(row)
    for r in range(len(rows) - 1):
        for s in range(sides):
            n = (s + 1) % sides
            bm.faces.new((rows[r][s], rows[r + 1][s], rows[r + 1][n], rows[r][n]))
    bmesh.ops.remove_doubles(bm, verts=rows[0], dist=0.02)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if sum(f.normal.z for f in bm.faces) < 0.0:
        bmesh.ops.reverse_faces(bm, faces=bm.faces)
    ground = settle(C._finish("crater", bm, "earth"), 0.16)

    def burnt(p):
        away = math.hypot(p.x, p.y)
        a = math.atan2(p.y, p.x)
        ray = 0.3 * noise.noise(Vector((math.cos(a) * 4.0, math.sin(a) * 4.0, seed + 3.0)))
        # Gone before the earth meets the ground, so no edge shows.
        return max(0.0, min(1.0, (1.42 + ray - away) * 1.5)) * max(0.0, min(1.0, (1.26 - away) * 2.6))
    tint_where(ground, burnt, (0.2, 0.18, 0.17))
    items = []
    for _ in range(46):
        a, away = rng.uniform(0.0, math.tau), rng.uniform(0.0, 0.62) ** 1.2
        heat = max(0.0, 0.95 - away * 1.1 + rng.uniform(-0.45, 0.2))
        items.append(((math.cos(a) * away, math.sin(a) * away, 0.035), rng.uniform(0.035, 0.1), (heat, heat, heat), 1.0))
    stones = [((math.cos(a) * r, math.sin(a) * r, 0.24 - abs(r - 0.95) * 0.4), rng.uniform(0.05, 0.15), tone((0.24, 0.215, 0.19), 0.35), 1.3)
              for a, r in ((rng.uniform(0.0, math.tau), rng.uniform(0.72, 1.35)) for _ in range(46))]
    return [ground, lumps(items, "coals"), lumps(stones)]


def slag():
    """A heap of slag and clinker raked out of the forges, still hot inside."""
    items = []
    for _ in range(260):
        a, away = rng.uniform(0.0, math.tau), math.sqrt(rng.random())
        s = rng.uniform(0.1, 0.38) * (0.7 + 0.5 * away)
        heat = max(0.0, rng.uniform(-0.75, 0.75)) * (1.0 - away * 0.7)
        items.append(((math.cos(a) * away * 1.6, math.sin(a) * away * 1.4, 0.95 * (1.0 - (away * 0.72) ** 2) ** 1.25 * rng.uniform(0.95, 1.08) + s * 0.1), s, (heat, heat, heat), 0.8))
    heap = mound((0.0, 0.0), (2.3, 2.05), 0.95, rough=0.5, rings=14, sides=40)
    seed = Vector((rng.uniform(0.0, 40.0), 0.0, 0.0))

    def ashes(p):
        # Raked out in tongues that thin into the mud, and gone before the heap meets the ground.
        away = math.hypot(p.x, p.y * 1.12) / 2.3
        return max(0.0, min(1.0, (0.78 + 0.55 * noise.fractal(p * 1.5 + seed, 1.0, 2.0, 3) - away) * 2.4)) * max(0.0, min(1.0, (0.9 - away) * 5.0))
    tint_where(heap, ashes, (0.3, 0.275, 0.26))
    return [heap, lumps(items, "coals")]


# --- Roads and the keep -------------------------------------------------------------------------------

BRIDGE = (3.4, 5.0)


def bridge():
    """A bridge's deck of worn slabs, flush with the ground, low kerbs and stubby posts at its corners.
    The way across runs along Y."""
    wide, long = BRIDGE
    m = Mason(tint=(0.5, 0.465, 0.43), tile=2.2)
    y = -long * 0.5
    while y < long * 0.5 - 0.05:
        deep = min(rng.uniform(0.5, 0.8), long * 0.5 - y)
        if long * 0.5 - y - deep < 0.3:
            deep = long * 0.5 - y
        x = -wide * 0.5
        while x < wide * 0.5 - 0.05:
            w = min(rng.uniform(0.55, 1.15), wide * 0.5 - x)
            if wide * 0.5 - x - w < 0.3:
                w = wide * 0.5 - x
            m.lay((x + w * 0.5, y + deep * 0.5, -0.045 + rng.uniform(-0.006, 0.004)), (w - 0.01, deep - 0.01, 0.14), wear=0.03, loose=0.004, chips=0.16)
            x += w
        y += deep
    for side in (-1, 1):
        y = -long * 0.5 + 0.2
        while y < long * 0.5 - 0.3:
            deep = rng.uniform(0.5, 0.85)
            if rng.random() > 0.14:
                m.lay((side * (wide * 0.5 + 0.08), y + deep * 0.5, 0.05), (0.34, min(deep, long * 0.5 - y) - 0.015, rng.uniform(0.28, 0.36)), wear=0.04, loose=0.03, tint=(0.44, 0.41, 0.38), chips=0.2)
            y += deep
        for end in (-1, 1):
            m.lay((side * (wide * 0.5 + 0.1), end * (long * 0.5 + 0.02), 0.26), (0.46, 0.46, 0.66 if side == end else 0.5), wear=0.045, loose=0.05, tint=(0.42, 0.39, 0.36), chips=0.25)
    return [m.build()]


def altar():
    """The keep's altar on its two steps: stones black with old blood, an iron bowl of coals, skulls and
    candles along the edge."""
    skull = C.remains(0)[0]
    copies = []
    for k, (x, y, yaw) in enumerate(((-1.12, -0.62, 0.3), (1.16, -0.55, -0.4), (-0.95, 0.7, 2.4))):
        copy = bpy.data.objects.new(f"skull_{k}", skull.data.copy())
        bpy.context.scene.collection.objects.link(copy)
        points = np.array([v.co for v in copy.data.vertices])
        middle = points.mean(axis=0)
        copy.data.transform(Matrix.Translation((x, y, 1.13)) @ Matrix.Rotation(yaw, 4, 'Z') @ Matrix.Translation((-middle[0], -middle[1], -points[:, 2].min())))
        copies.append(copy)
    bpy.data.objects.remove(skull)
    m = Mason(tint=(0.46, 0.42, 0.39), tile=2.0)
    for half, z in (((2.62, 2.12), 0.0), ((2.28, 1.76), 0.17)):
        m.ring((0.0, 0.1), half, z, 0.18, 0.62, block=0.95)
        m.lay((0.0, 0.1, z + 0.075), (half[0] * 2.0 - 0.9, half[1] * 2.0 - 0.9, 0.17), wear=0.01)
    m.lay((0.0, -2.42, 0.045), (4.6, 0.62, 0.11), wear=0.035, tint=DARK)
    m.ring((0.0, 0.0), (1.42, 0.94), 0.34, 0.16, 0.5, block=0.95, tint=DARK)
    m.ring((0.0, 0.0), (1.26, 0.8), 0.49, 0.44, 0.5, block=0.8)
    m.lay((0.0, 0.0, 1.02), (2.95, 1.98, 0.2), wear=0.04, tint=DARK, chips=0.4)
    stones = m.build()
    seed = Vector((rng.uniform(0, 30), 0.0, 0.0))

    def blood(p):
        drip = noise.noise(Vector((p.x * 3.4, p.y * 3.4, p.z * 0.5)) + seed)
        return max(0.0, min(0.9, (drip + 0.12) * 2.2)) * max(0.0, min(1.0, (p.z - 0.1) * 1.6)) if abs(p.x) < 1.5 and abs(p.y) < 1.05 else 0.0
    tint_where(stones, blood, (0.42, 0.09, 0.075))
    parts = [stones] + copies
    for k in range(3):
        parts += tip([slab(arch(0.52, 0.0, 0.42), 0.05, tint=(0.36, 0.33, 0.31), panel=0.05, wear=0.01, chips=0.0)], (0.0, 0.0), (-0.72 + 0.72 * k, -0.82, 0.5))
    bowl = [(0.0, 1.24), (0.3, 1.26), (0.6, 1.4), (0.8, 1.62), (0.86, 1.62), (0.86, 1.67), (0.76, 1.67), (0.55, 1.46), (0.0, 1.36)]
    parts.append(lathe(bowl, (0.0, 0.0, 0.0), "iron", 26, (0.85, 0.82, 0.8)))
    for k in range(4):
        a = math.tau * (k + 0.5) / 4
        d = Vector((math.cos(a), math.sin(a), 0.0))
        parts.append(pole([d * 0.68 + Vector((0.0, 0.0, 1.5)), d * 0.84 + Vector((0.0, 0.0, 1.28)), d * 0.72 + Vector((0.0, 0.0, 1.1))], [0.03, 0.035, 0.045], "iron", 7, knots=0.0))
    parts.append(_coal_bed((0.0, 0.0, 1.5), (0.68, 0.68), 0.26, 120, (0.1, 0.22), hot=0.75))
    for at in ((-0.6, -0.8), (0.72, -0.78), (1.15, 0.6), (-1.25, 0.2)):
        parts += tip(candles(3), (0.0, 0.0), (*at, 1.12), rng.uniform(0.0, math.tau))
    return parts


def doorway():
    """The surround of the keep's door: jambs, an arch of cut stones and a worn threshold."""
    m = Mason(tint=(0.56, 0.52, 0.47))
    for side in (-1, 1):
        z = 0.0
        k = 0
        while z < 1.95:
            tall = rng.uniform(0.28, 0.38)
            m.lay((side * (1.24 + (0.05 if k % 2 else 0.0)), -0.12, z + tall * 0.5), (0.42 + (0.12 if k % 2 else 0.0), 0.5, tall), wear=0.03, loose=0.01)
            z += tall
            k += 1
        m.lay((side * 1.24, -0.16, z + 0.07), (0.58, 0.6, 0.16), wear=0.03)
        spring = z + 0.14
    count = 11
    for k in range(count):
        a = math.pi * (k + 0.5) / count
        key = k == count // 2
        r = 1.24 + (0.06 if key else 0.0)
        m.lay((math.cos(a) * r, -0.14, spring + math.sin(a) * 0.98 * (r / 1.24)), (0.36, 0.5 + (0.08 if key else 0.0), 0.5 if key else 0.42), Matrix.Rotation(-(a - math.pi * 0.5), 3, 'Y'), wear=0.03, loose=0.012)
    m.lay((0.0, -0.3, 0.03), (2.3, 0.7, 0.12), wear=0.05, tint=DARK)
    m.lay((0.0, 0.1, 1.45), (2.2, 0.06, 2.95), tint=(0.02, 0.02, 0.02), wear=0.004, chips=0.0)
    return [m.build()]


def window():
    """A slit of a window in a thick wall, dark behind an iron grille."""
    m = Mason(tint=(0.54, 0.5, 0.455))
    for side in (-1, 1):
        for k in range(5):
            m.lay((side * (0.47 + (0.05 if k % 2 else 0.0)), -0.06, 0.16 + k * 0.31), (0.28 + (0.1 if k % 2 else 0.0), 0.3, 0.31), loose=0.012)
    m.lay((0.0, -0.12, -0.05), (1.4, 0.42, 0.16), wear=0.03)
    for k in range(5):
        a = math.pi * (k + 0.5) / 5
        m.lay((math.cos(a) * 0.46, -0.06, 1.56 + math.sin(a) * 0.46), (0.27, 0.3, 0.32), Matrix.Rotation(-(a - math.pi * 0.5), 3, 'Y'), loose=0.012)
    m.lay((0.0, 0.05, 0.95), (0.92, 0.04, 1.95), tint=(0.02, 0.02, 0.02), wear=0.004, chips=0.0)
    parts = [m.build()]
    for x in (-0.18, 0.0, 0.18):
        parts.append(pole([(x, -0.06, 0.0), (x, -0.06, 1.9)], [0.016, 0.016], "iron", 6))
    for z in (0.45, 0.95, 1.45):
        parts.append(bar((-0.36, -0.06, z), (0.36, -0.06, z), 0.02, 0.035))
    return parts


def wall_banner():
    """A long red hanging on an iron rod, the tower on it, its foot in rags."""
    wide, long, columns, rows = 1.1, 2.7, 18, 40
    parts = [pole([(-0.68, -0.14, 0.0), (0.68, -0.14, 0.0)], [0.022, 0.022], "iron", 8)]
    for side in (-1, 1):
        parts.append(lathe([(0.0, -0.05), (0.035, -0.02), (0.04, 0.02), (0.0, 0.11)], (side * 0.69, -0.14, 0.0), "iron", 8, turn=Matrix.Rotation(side * math.pi * 0.5, 3, 'Y')))
        parts.append(bar((side * 0.5, 0.05, 0.0), (side * 0.5, -0.15, 0.0), 0.03, 0.05))
    flat = [Vector((-wide * 0.5 + wide * j / columns, 0.0, -long * i / rows)) for i in range(rows + 1) for j in range(columns + 1)]
    cloth = sheet([[Vector((flat[i * (columns + 1) + j].x * 0.95, -0.14 - 0.035 * math.sin(j * 1.05) * min(1.0, i / 5), -0.02 - long * i / rows)) for j in range(columns + 1)]
                   for i in range(rows + 1)], 0.7, tint=C.RED)
    drape(cloth, lambda index, p: index <= columns and index % 3 == 0, frames=30, slack=0.03, stiffness=6.0)
    # The simulation keeps the grid's order, so each vertex still knows its place on the flat cloth.
    colors = cloth.data.color_attributes["Color"].data
    for loop in cloth.data.loops:
        p = flat[loop.vertex_index]
        x, z = abs(p.x), -p.z
        tower = (x < 0.17 and 0.72 < z < 1.32) or (x < 0.22 and 1.32 < z < 1.42) or (0.56 < z < 0.74 and (x < 0.06 or 0.12 < x < 0.23))
        hem = x > wide * 0.5 - 0.09 and x < wide * 0.5 - 0.045
        if tower or hem:
            colors[loop.index].color = (*[c * 0.72 for c in C.IVORY], 1.0)
    weather(cloth, 0.0, 0.7, 2.0)
    bm = bmesh.new()
    bm.from_mesh(cloth.data)
    bm.verts.ensure_lookup_table()
    gone = [f for f in bm.faces if -flat[min(v.index for v in f.verts)].z > long * 0.8 + 0.42 * noise.noise(Vector((flat[min(v.index for v in f.verts)].x * 7.0, 2.0, 0.0)))
            or noise.noise(Vector((flat[min(v.index for v in f.verts)].x * 5.0, flat[min(v.index for v in f.verts)].z * 3.0, 7.0))) > 0.62]
    bmesh.ops.delete(bm, geom=gone, context='FACES')
    bm.to_mesh(cloth.data)
    bm.free()
    return parts + [cloth]


def keep_beams():
    """The keep's roof where it fell in: charred beams across the floor and against the wall, and stones."""
    parts = [beam(a, b, wide, wide * 0.95, tone(CHAR, 0.2), 0.035, 0.45) for a, b, wide in
             (((-3.4, 3.7, 0.2), (2.9, -3.3, 0.62), 0.4), ((3.6, 3.5, 3.9), (2.6, -3.0, 0.2), 0.36), ((-3.4, -3.6, 0.17), (-0.9, -2.9, 0.2), 0.34),
              ((-3.6, 2.6, 2.7), (-2.9, -0.6, 0.15), 0.3))]
    for _ in range(12):
        x, y, a = rng.uniform(-3.7, 3.7), rng.choice((rng.uniform(-3.6, -2.3), rng.uniform(2.9, 3.7))), rng.uniform(0.0, math.pi)
        way = Vector((math.cos(a), math.sin(a), rng.uniform(0.0, 0.1))) * rng.uniform(0.4, 0.9)
        parts.append(board(Vector((x, y, 0.09)) - way, Vector((x, y, 0.09)) + way, 0.18, 0.04, "planks", tint=tone(CHAR, 0.35)))
    m = Mason(tint=(0.5, 0.465, 0.42))
    for at, reach, count in (((-3.4, 3.2), (0.7, 0.6), 22), ((3.5, -3.3), (0.6, 0.8), 18), ((-3.5, -2.2), (0.5, 0.8), 12), ((3.4, 2.6), (0.5, 0.8), 12)):
        m.fallen(at, reach, count, (0.2, 0.5), 0.4)
    return parts + [m.build()]


def _ruined_wall(m, start, end, top, thick):
    """A thick wall as masons built them: two faces of hewn stone with rubble thrown in between, laid open
    where the wall has come down."""
    a, b = Vector(start), Vector(end)
    length = (b - a).length
    ahead = (b - a) / length
    out = Vector((-ahead.y, ahead.x))
    leaf, shift = 0.42, rng.uniform(0.0, 40.0)
    for side in (-1.0, 1.0):
        off = out * side * (thick - leaf) * 0.5
        m.wall(a + off, b + off, lambda x, s=side: top(x) + 0.3 * noise.noise(Vector((x * 1.3, s * 7.0, shift))), leaf, 0.33, (0.42, 0.84))
    gap = thick - 2.0 * leaf
    x = 0.12
    while x < length - 0.1:
        tall, near_end = top(x), min(x, length - x) < 0.35
        z = 0.1 if near_end else max(0.1, tall - 0.7)
        while z < tall - 0.12:
            s = rng.uniform(0.2, 0.34)
            at = a + ahead * (x + rng.uniform(-0.08, 0.08)) + out * rng.uniform(-0.5, 0.5) * gap
            m.lay((at.x, at.y, z), (s * rng.uniform(0.9, 1.5), s, s * 0.75), Matrix.Rotation(rng.uniform(0.0, math.tau), 3, 'Z'), loose=0.4, chips=0.25, tint=(0.4, 0.37, 0.335))
            z += rng.uniform(0.14, 0.22)
        x += 0.19


# What still stands of the keep's lower walls: from and to (x, y), and how high at either end.
KEEP_WALLS = [((-5.25, -4.6), (-2.7, -4.6), 3.5, 0.5), ((-4.6, -3.95), (-4.6, -2.3), 3.1, 0.6),
              ((5.25, -4.6), (3.1, -4.6), 2.5, 0.4), ((4.6, -3.95), (4.6, -1.7), 2.3, 0.5),
              ((-4.6, 3.4), (-4.6, -0.6), 4.3, 0.7), ((4.6, 3.4), (4.6, 0.7), 3.7, 0.6)]
KEEP_THICK = 1.3


def keep_walls():
    """The keep's lower walls: two broken corners to the south, and the sides falling away from the north
    piers, the stones they lost lying round them."""
    m = Mason(tint=(0.47, 0.435, 0.4), tile=1.9)
    for start, end, tall, low in KEEP_WALLS:
        length = (Vector(end) - Vector(start)).length
        _ruined_wall(m, start, end, ragged(tall, low, length, 0.5), KEEP_THICK)
    for at, reach, count in (((-2.2, -4.7), (0.9, 0.8), 20), ((-4.7, -1.5), (0.8, 0.9), 16), ((2.6, -4.7), (0.9, 0.8), 18), ((4.7, -0.5), (0.8, 1.2), 24),
                             ((-5.9, -4.4), (0.5, 1.2), 10), ((5.9, -3.6), (0.5, 1.4), 12), ((-5.8, 1.0), (0.5, 1.6), 12), ((5.8, 1.6), (0.5, 1.4), 10)):
        m.fallen(at, reach, count, (0.2, 0.55), 0.25)
    walls = m.build()
    seed = Vector((rng.uniform(0.0, 40.0), 0.0, 0.0))
    # Sooted by the fire that brought it down, most on the inside.
    tint_where(walls, lambda p: max(0.0, min(0.85, 0.3 + 0.8 * noise.fractal(p * 0.7 + seed, 1.0, 2.0, 3) + (0.25 if abs(p.x) < 4.4 and abs(p.y) < 4.4 else 0.0))), (0.42, 0.4, 0.385))
    return [walls]


def sconce():
    """A torch in an iron basket on a wall; its head is where the flame burns."""
    parts = [bar((0.0, 0.02, -0.62), (0.0, 0.02, -0.12), 0.1, 0.03), pole([(0.0, 0.0, -0.5), (0.0, -0.3, -0.46), (0.0, -0.53, -0.3)], [0.018, 0.018, 0.018], "iron", 6, knots=0.0)]
    parts.append(pole([(0.0, -0.46, -0.66), (0.0, -0.6, -0.02)], [0.03, 0.038], sides=8, tint=(0.5, 0.42, 0.35)))
    out = Vector((0.0, -0.21, 0.98)).normalized()
    turn = Vector((0.0, 0.0, 1.0)).rotation_difference(out).to_matrix()
    for r, t in ((0.075, -0.3), (0.12, -0.12)):
        parts.append(lathe([(r, -0.016), (r + 0.012, -0.016), (r + 0.012, 0.016), (r, 0.016), (r, -0.016)], Vector((0.0, -0.6, -0.02)) + out * t, "iron", 10, turn=turn))
    for k in range(5):
        a = math.tau * k / 5
        d = turn @ Vector((math.cos(a), math.sin(a), 0.0))
        head = Vector((0.0, -0.6, -0.02))
        parts.append(pole([head - out * 0.32 + d * 0.06, head - out * 0.12 + d * 0.13, head + out * 0.05 + d * 0.15], [0.009] * 3, "iron", 4, knots=0.0))
    parts.append(lathe([(0.0, -0.17), (0.05, -0.15), (0.068, -0.04), (0.06, 0.05), (0.0, 0.08)], (0.0, -0.605, 0.0), "sack", 9, (0.16, 0.13, 0.11), turn))
    return parts


PLINTH = (7.6, 1.72)


def plinth():
    """What the great statue stands on: a stepped block of hewn courses, a corner of it fallen away."""
    half, tall = PLINTH[0] * 0.5, PLINTH[1]
    m = Mason(tint=(0.5, 0.465, 0.425), tile=2.0)
    m.ring((0.0, 0.0), (half + 0.32, half + 0.32), 0.0, 0.3, 0.8, block=1.1, tint=DARK)
    z = 0.28
    while z < tall - 0.42:
        course = 0.36 * rng.uniform(0.92, 1.08)
        m.ring((0.0, 0.0), (half, half), z, course, 0.7, block=0.95)
        z += course
    m.ring((0.0, 0.0), (half + 0.16, half + 0.16), z, tall - z, 0.9, block=1.05, tint=(0.56, 0.52, 0.47))
    # Its top is paved with great slabs.
    inner, count = half - 0.72, 5
    for i in range(count):
        for j in range(count):
            wide = 2.0 * inner / count
            m.lay((-inner + wide * (i + 0.5), -inner + wide * (j + 0.5), tall - 0.16 + rng.uniform(-0.02, 0.02)), (wide - 0.015, wide - 0.015, 0.24), wear=0.03, loose=0.012, chips=0.2,
                  tint=(0.48, 0.445, 0.405))
    # The words on its front are worn away.
    m.lay((0.0, -half - 0.03, 0.82), (3.4, 0.12, 0.62), wear=0.03, tint=(0.6, 0.555, 0.5))
    m.fallen((-half, -half - 0.5), (1.4, 0.8), 18, (0.2, 0.55), 0.3)
    m.fallen((half + 0.5, 0.6), (0.6, 1.8), 14, (0.18, 0.5), 0.2)
    m.fallen((0.9, -half - 0.7), (1.8, 0.4), 9, (0.16, 0.42), 0.05)
    return [m.build()]


# --- Rubble -------------------------------------------------------------------------------------------

# How wide, deep and tall the big block and the chunk of wall are, for the map to size them by.
RUBBLE = {"rubble_block": (1.3, 1.0, 0.8), "rubble_chunk": (1.7, 1.1, 0.75)}


def rubble_block():
    """Three great hewn stones, tumbled together and half sunk."""
    m = Mason(tint=(0.56, 0.52, 0.47))
    m.lay((-0.26, 0.04, 0.24), (0.82, 0.78, 0.62), Euler((0.12, -0.1, 0.25)).to_matrix(), wear=0.035, chips=0.35)
    m.lay((0.42, -0.12, 0.16), (0.6, 0.56, 0.5), Euler((-0.2, 0.22, -0.5)).to_matrix(), wear=0.032, chips=0.35)
    m.lay((0.12, 0.16, 0.58), (0.56, 0.46, 0.36), Euler((0.25, 0.3, 0.9)).to_matrix(), wear=0.03, chips=0.35)
    m.fallen((0.0, 0.0), (1.05, 0.95), 10, (0.1, 0.28), 0.0)
    return [m.build()]


def rubble_chunk():
    """A length of wall that came down in one piece."""
    m = Mason(tint=(0.55, 0.51, 0.46))
    m.wall((-0.8, 0.0), (0.8, 0.0), ragged(0.9, 0.75, 1.6, 0.6), 0.5, 0.26, (0.36, 0.66))
    chunk = tip([m.build()], (1.2, 0.12), (0.0, 0.35, 0.2))
    few = Mason(tint=(0.55, 0.51, 0.46))
    few.fallen((0.0, 0.0), (1.2, 0.85), 14, (0.12, 0.32), 0.05)
    return chunk + [few.build()]


def rubble_heap():
    m = Mason(tint=(0.55, 0.51, 0.46))
    m.fallen((0.0, 0.0), (1.1, 0.95), 42, (0.16, 0.48), 0.5)
    return [m.build(), mound((0.0, 0.0), (1.1, 0.95), 0.32, sides=20, rings=5)]


def rubble_few():
    m = Mason(tint=(0.54, 0.5, 0.455))
    m.fallen((0.0, 0.0), (1.0, 0.8), 9, (0.14, 0.4), 0.0)
    return [m.build()]


# --- The kit --------------------------------------------------------------------------------------------

PIECES = {
    "grave_round": grave_round, "grave_point": grave_point, "grave_shoulders": grave_shoulders, "grave_picture": grave_picture, "grave_broken": grave_broken,
    "grave_ledger": grave_ledger, "grave_wood": grave_wood, "crypt": crypt, "open_grave": open_grave, "fence": fence, "fence_bent": lambda: fence(True),
    "fence_post": fence_post, "tree_a": lambda: dead_tree(3.9, 0.19, 0.15), "tree_b": lambda: dead_tree(3.0, 0.23, -0.35), "tree_c": lambda: dead_tree(4.6, 0.24, 0.05),
    "candles_a": lambda: candles(5), "candles_b": lambda: candles(3), "house_a": lambda: house("house_a"), "house_b": lambda: house("house_b"),
    "house_c": lambda: house("house_c"), "chimney": chimney, "forge": forge, "anvil": anvil, "rails": rails, "ore_cart": ore_cart, "scaffold": scaffold,
    "cage": cage, "cage_open": lambda: cage(True, False), "gibbet": gibbet, "gallows": gallows, "pillar": pillar, "low_wall": low_wall, "trebuchet": trebuchet,
    "trench_a": trench, "trench_b": trench, "dirt_heap": dirt_heap, "stakes": stakes, "crater": crater, "slag": slag, "bridge": bridge, "altar": altar,
    "doorway": doorway, "window": window, "wall_banner": wall_banner, "keep_beams": keep_beams, "keep_walls": keep_walls, "sconce": sconce, "rubble_block": rubble_block,
    "rubble_chunk": rubble_chunk, "rubble_heap": rubble_heap, "rubble_few": rubble_few, "plinth": plinth,
}
# How high mud has crept up each piece's stone and wood (m); 0.25 for the rest.
MUD = {"bridge": 0.04, "altar": 0.0, "doorway": 0.1, "window": 0.0, "sconce": 0.0, "keep_beams": 0.12, "keep_walls": 0.12, "forge": 0.18}
GLOWING = ("coals", "flame")


def build(name):
    """A fresh scene with the piece in it, joined, weathered and shaded."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    rng.seed(name)
    parts = PIECES[name]()
    bpy.context.view_layer.update()
    mud = MUD.get(name, 0.25)
    glowing = []
    for part in parts:
        surface = part.data.materials[0].name
        if surface in GLOWING:
            glowing.append(part)
        elif surface == "stone":
            weather(part, mud, 0.5, 1.5)
        elif surface in ("planks", "timber", "timber_ring", "rope", "iron", "leather"):
            weather(part, mud * 0.8, 0.3, 2.0)
    obj = C.join([part for part in parts if part not in glowing], name)
    for slot in obj.material_slots:
        if slot.material.name == "timber_ring":
            slot.material = C._material("timber")
    C.shade(obj, level=-0.06, hole=GRAVE_HALF if name == "open_grave" else None)
    if glowing:
        obj = C.join([obj] + glowing, name)
    print("PIECE %-15s %6d triangles  %.1f x %.1f x %.1f m  %s" % (name, sum(len(p.vertices) - 2 for p in obj.data.polygons), *obj.dimensions,
                                                                  " ".join(sorted({s.material.name for s in obj.material_slots}))))
    return obj


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    names = [arg for arg in args if arg in PIECES] or list(PIECES)
    if "--export" in args:
        for name in names:
            C.save(build(name), EXPORT % name)


if __name__ == "__main__":
    main()
