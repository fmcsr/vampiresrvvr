"""The ash tree the powers hang on: burnt black, its five boughs carry the skill tree and its four roots the core tree. It
grows after resources/skills/ash_tree.json, which says where each limb goes and where the game hangs what (px of the menu
at 1600 x 900; 100 of them are a metre here).

  Blender --background --factory-startup --python art/blender/ash_tree.py -- [--bark] [--export]

--bark writes the bark's textures (textures/ash_tree/), tiling, with the depth of its cracks for the light in them.
--export writes models/ash_tree/ash_tree.gltf: a mesh for each limb and for each twig, named after what it carries. UV is
the bark; UV2.x is how far along the limb a point is (0 at the trunk, 1 at the tip), which the light climbs by.
"""
import json
import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Vector

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import painted as P  # noqa: E402
from brush import blur, smooth, spline  # noqa: E402
from fire_flipbook import write_png  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
LAYOUT = os.path.join(ROOT, "resources", "skills", "ash_tree.json")
MODEL = os.path.join(ROOT, "models", "ash_tree", "ash_tree.gltf")
TEXTURES = os.path.join(ROOT, "textures", "ash_tree")
SIZE = 2048
# How much of a limb (m) one tile of the bark covers, along it and round it.
TILE = (2.6, 1.3)


# --- The bark -----------------------------------------------------------------------------------------

def grain(rng, along, round_, slope=1.6, size=SIZE):
    """Tiling noise, 0..1, evenly spread, with (low, high) waves along the limb and round it."""
    f = np.fft.fftfreq(size) * size
    fx, fy = np.meshgrid(f, f)
    a, b = np.abs(fx) / along[1], np.abs(fy) / round_[1]
    reach = np.hypot(a, b)
    low = np.hypot(np.abs(fx) / max(along[0], 1e-3), np.abs(fy) / max(round_[0], 1e-3))
    band = (reach <= 1.0) & (low >= 1.0)
    amount = np.zeros_like(reach)
    amount[band] = (reach[band] + 0.02) ** (-slope)
    field = np.real(np.fft.ifft2(amount * np.exp(2j * np.pi * rng.random((size, size)))))
    order = np.argsort(field, axis=None)
    even = np.empty(size * size, dtype=np.float32)
    even[order] = np.linspace(0.0, 1.0, size * size, dtype=np.float32)
    return even.reshape(size, size)


def furrows(field, wide):
    """0 along the lines where a field crosses its middle, 1 away from them."""
    return smooth(0.0, wide, np.abs(field - 0.5) * 2.0)


def bark():
    rng = np.random.default_rng(12)
    # Long furrows that part and meet again round plates of bark, cracks across them, and the fibers of the wood.
    deep = furrows(grain(rng, (1.0, 6.0), (3.0, 10.0), 0.7), 0.34)
    finer = furrows(grain(rng, (3.0, 16.0), (9.0, 30.0), 0.8), 0.24)
    across = furrows(grain(rng, (14.0, 46.0), (5.0, 18.0), 0.8), 0.13)
    fiber = grain(rng, (3.0, 60.0), (70.0, 620.0), 1.0)
    lumps = grain(rng, (1.0, 10.0), (2.0, 14.0), 1.4)
    flakes = grain(rng, (10.0, 120.0), (20.0, 240.0), 1.1)
    plates = deep * (0.72 + 0.28 * finer) * (0.80 + 0.20 * across)
    height = 0.66 * plates + 0.14 * lumps * deep + 0.12 * fiber * (0.35 + 0.65 * plates) + 0.08 * flakes * plates
    high = np.clip((height - 0.2) / 0.75, 0.0, 1.0)
    # Charcoal, brown where it only singed, and grey ash along the plates' edges.
    coal, brown, ash = (np.array(c, np.float32) for c in ((0.018, 0.016, 0.017), (0.105, 0.078, 0.060), (0.330, 0.310, 0.290)))
    singed = smooth(0.38, 0.86, lumps * 0.6 + fiber * 0.4)[..., None]
    color = coal * (1.0 - singed) + brown * singed
    dusted = (smooth(0.55, 0.95, high) * smooth(0.35, 0.8, flakes * 0.5 + fiber * 0.5))[..., None]
    color = color * (1.0 - 0.72 * dusted) + ash * 0.72 * dusted
    color = color * (0.25 + 0.75 * smooth(0.0, 0.55, high))[..., None]
    color = np.where(color <= 0.0031308, color * 12.92, 1.055 * np.maximum(color, 1e-6) ** (1.0 / 2.4) - 0.055)
    steep = 20.0
    dx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * steep * 0.5
    dy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * steep
    normal = np.stack([-dx, dy, np.ones_like(dx)], axis=-1)
    normal /= np.linalg.norm(normal, axis=-1, keepdims=True)
    sunk = np.clip((blur(height, 14.0, "wrap") - height) * 2.4 + 0.12, 0.0, 1.0)
    crack = np.clip((1.0 - smooth(0.0, 0.55, deep)) * (0.55 + 0.45 * (1.0 - finer)) + 0.35 * (1.0 - smooth(0.0, 0.5, finer)) * (1.0 - deep * 0.7), 0.0, 1.0)
    orm = np.stack([1.0 - 0.85 * sunk, 0.94 - 0.26 * high * singed[..., 0], crack], axis=-1)
    os.makedirs(TEXTURES, exist_ok=True)
    for name, picture in (("bark_color", color), ("bark_normal", normal * 0.5 + 0.5), ("bark_ocr", orm)):
        write_png(os.path.join(TEXTURES, name + ".png"), (np.clip(picture, 0.0, 1.0) * 255.0 + 0.5).astype(np.uint8))
        print("TEXTURE", name)


# --- The tree -----------------------------------------------------------------------------------------

class Limb:
    """A limb along points (m): its middle line, how thick it is and which way it goes at each step."""

    def __init__(self, points, thick, rng, wobble=1.0, taper=0.8, step=0.035):
        points = np.asarray(points, np.float32)
        long = np.linalg.norm(np.diff(points, axis=0), axis=1).sum()
        count = max(int(long / step), 6)
        line = spline(points, count)
        t = np.linspace(0.0, 1.0, count, dtype=np.float32)
        free = np.minimum(1.0, np.minimum(t, 1.0 - t) * 7.0)[:, None]
        sway = np.zeros_like(line)
        for wave, size in ((1.45, 0.060), (0.62, 0.020)):
            phase = rng.uniform(0.0, 2.0 * math.pi, 3)
            sway += np.stack([np.sin(t * long / wave * 2.0 * math.pi + p) for p in phase], axis=1) * size
        self.line = line + sway * free * wobble
        self.long, self.t = long, t
        full = thick[0] + (thick[1] - thick[0]) * t ** taper
        knots = 1.0 + 0.055 * np.sin(t * long * 3.1 + rng.uniform(0, 6)) + 0.030 * np.sin(t * long * 7.7 + rng.uniform(0, 6))
        self.thick = full * (1.0 + (knots - 1.0) * min(wobble, 1.0))

    def way(self, i):
        a, b = self.line[max(i - 1, 0)], self.line[min(i + 1, len(self.line) - 1)]
        return Vector(b - a).normalized()

    def nearest(self, point):
        return int(np.argmin(np.linalg.norm(self.line - np.asarray(point, np.float32), axis=1)))

    def add_to(self, bm, uv, along, rng, sides, whole=(0.0, 1.0)):
        """Its skin; whole: where on the limb it's part of it begins and ends."""
        spin = rng.uniform(0.0, 6.28, 4)
        turns = max(1, round(2.0 * math.pi * float(self.thick.max()) * 0.8 / TILE[1]))
        rings = []
        side = Vector((0.0, 1.0, 0.0))
        shift = rng.uniform(0.0, 1.0, 2)
        for i in range(len(self.line)):
            way = self.way(i)
            side = (side - way * side.dot(way)).normalized()
            up = way.cross(side)
            ring = []
            for k in range(sides):
                a = 2.0 * math.pi * k / sides
                far = self.t[i] * self.long
                swell = 1.0 + 0.10 * math.sin(2.0 * a + far * 0.8 + spin[0]) + 0.09 * math.sin(3.0 * a - far * 1.1 + spin[1]) + 0.050 * math.sin(7.0 * a + far * 0.9 + spin[2]) + 0.025 * math.sin(13.0 * a - far * 1.7 + spin[3])
                ring.append(bm.verts.new(Vector(self.line[i]) + (side * math.cos(a) + up * math.sin(a)) * float(self.thick[i]) * swell))
            rings.append(ring)
        for i in range(len(rings) - 1):
            for k in range(sides):
                j = (k + 1) % sides
                face = bm.faces.new((rings[i][k], rings[i][j], rings[i + 1][j], rings[i + 1][k]))
                face.smooth = True
                for loop, (a, b) in zip(face.loops, ((i, k), (i, k + 1), (i + 1, k + 1), (i + 1, k))):
                    loop[uv].uv = (self.t[a] * self.long / TILE[0] + shift[0], b / sides * turns + shift[1])
                    loop[along].uv = (whole[0] + (whole[1] - whole[0]) * self.t[a], 0.0)
        tip = bm.verts.new(Vector(self.line[-1]) + self.way(len(self.line) - 1) * float(self.thick[-1]) * 0.8)
        for k in range(sides):
            face = bm.faces.new((rings[-1][k], rings[-1][(k + 1) % sides], tip))
            face.smooth = True
            for loop in face.loops:
                loop[uv].uv = (self.long / TILE[0], 0.0)
                loop[along].uv = (whole[1], 0.0)


class Skin:
    """A mesh made of limbs."""

    def __init__(self, name):
        self.name, self.bm = name, bmesh.new()
        self.uv = self.bm.loops.layers.uv.new("UVMap")
        self.along = self.bm.loops.layers.uv.new("UVAlong")

    def add(self, limb, rng, sides, whole=(0.0, 1.0)):
        limb.add_to(self.bm, self.uv, self.along, rng, sides, whole)

    def done(self, material):
        bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces)
        obj = P.mesh_object(self.name, self.bm)
        obj.data.materials.append(material)
        return obj


def tree():
    layout = json.load(open(LAYOUT))
    rng = np.random.default_rng(5)
    material = bpy.data.materials.new("bark")
    middle = layout["width"] / 2.0
    made = []
    trunk = Skin("Trunk")
    heart = Limb([(0.0, 0.05, -1.15), (-0.02, 0.03, -0.45), (0.03, 0.0, 0.20), (-0.01, 0.04, 0.75), (0.02, 0.10, 1.12)], (0.50, 0.50), rng, 0.6, 1.0)
    # (Drawn in at both ends, where the roots and the boughs take over.)
    heart.thick = heart.thick * (0.30 + 0.70 * np.sin(np.pi * np.clip(0.10 + 0.84 * heart.t, 0.0, 1.0)) ** 0.7)
    trunk.add(heart, rng, 56)
    # Its folds: strands of wood winding up it from each root into a bough.
    for k in range(9):
        a = 2.0 * math.pi * k / 9.0 + 0.3
        low, high = -1.0 - 0.35 * rng.random(), 0.75 + 0.5 * rng.random()
        spots = [(math.cos(a + 0.5 * h) * r, math.sin(a + 0.5 * h) * r * 0.9, h) for h, r in ((low, 0.52), (-0.5, 0.42), (0.1, 0.40), (0.55, 0.36), (high, 0.42))]
        strand = Limb(spots, (0.17, 0.17), rng, 0.8, 1.0)
        strand.thick = strand.thick * (0.12 + 0.88 * np.sin(np.pi * np.clip(0.06 + 0.88 * strand.t, 0.0, 1.0)) ** 0.8)
        trunk.add(strand, rng, 18)
    made.append(trunk.done(material))
    for part, up in (("crown", True), ("roots", False)):
        data = layout[part]

        def place(x, y, deep=0.0):
            return ((x - middle) / 100.0, deep, (data["height"] - y) / 100.0 if up else -y / 100.0)

        limbs = {}
        for order, (name, points) in enumerate(data["limbs"].items()):
            # Each leans its own way out of the picture, so they lie in front of and behind one another.
            lean = ((0.10, -0.16, 0.14, 0.12, -0.10) if up else (0.10, -0.16, 0.12, -0.10))[order]
            count = len(points)
            spots = [place(x, y, lean * math.sin(math.pi * min(i / (count - 1) * 1.4, 1.0)) + 0.05 * math.sin(i * 1.9 + order)) for i, (x, y) in enumerate(points)]
            thick = ((0.46, 0.04) if name == "agility" else (0.38, 0.035)) if up else (0.34, 0.03)
            limb = Limb(spots, thick, rng, 1.0, 0.62)
            limbs[name] = limb
            skin = Skin("%s_%s" % ("Bough" if up else "Root", name))
            skin.add(limb, rng, 40)
            made.append(skin.done(material))

        def tie(skin, name, spot, thick, back):
            limb = limbs[name]
            near = limb.nearest(spot)
            begin = max(near - int(back / 0.035), 0)
            a, c = limb.line[begin], np.asarray(spot, np.float32)
            way = np.asarray(limb.way(begin), np.float32)
            far = float(np.linalg.norm(c - a))
            b = a + way * far * 0.42 + (c - a) * 0.22
            skin.add(Limb([a, b, c], (min(thick[0], float(limb.thick[begin]) * 0.7), thick[1]), rng, 0.35, 0.7, 0.03), rng, 12)

        for node, (names, x, y) in data["nodes"].items():
            spot = place(x, y, -0.06)
            if "+" in names:
                for name in names.split("+"):
                    skin = Skin("Tie_%s_%s" % (node, name))
                    tie(skin, name, spot, (0.050, 0.020), 0.95)
                    made.append(skin.done(material))
            elif float(np.linalg.norm(limbs[names].line - np.asarray(spot, np.float32), axis=1).min()) > 0.22:
                skin = Skin("Twig_%s" % node)
                tie(skin, names, spot, (0.070, 0.026), 0.42)
                made.append(skin.done(material))
        # What carries nothing: bare twigs up in the crown, fine roots feeling their way down below.
        bare = Skin("Bare_" + part)
        for limb in limbs.values():
            for i in range(26 if up else 30):
                begin = int(len(limb.line) * rng.uniform(0.30 if up else 0.12, 0.99))
                way = np.asarray(limb.way(begin), np.float32)
                out = rng.normal(0.0, 1.0, 3)
                out[1] *= 0.8
                out = out - way * out.dot(way)
                out /= np.linalg.norm(out)
                long = rng.uniform(0.35, 1.25) * (1.15 - 0.55 * float(limb.t[begin]))
                fall = np.array((0.0, 0.0, 0.25 if up else -0.45))
                spots = [limb.line[begin], limb.line[begin] + (out * 0.62 + way * 0.7) * long * 0.45, limb.line[begin] + (out * 0.9 + way * 1.15 + fall + rng.normal(0, 0.16, 3)) * long * 0.9]
                twig = Limb(spots, (min(float(limb.thick[begin]) * 0.42, 0.050), 0.005), rng, 0.7, 0.7, 0.05)
                bare.add(twig, rng, 7)
                for _ in range(rng.integers(1, 4)):
                    k = int(len(twig.line) * rng.uniform(0.35, 0.9))
                    aim = np.asarray(twig.way(k), np.float32) + rng.normal(0.0, 0.55, 3) + fall * 0.5
                    aim /= np.linalg.norm(aim)
                    s = long * rng.uniform(0.18, 0.45)
                    bare.add(Limb([twig.line[k], twig.line[k] + aim * s * 0.5 + rng.normal(0, 0.03, 3), twig.line[k] + aim * s], (float(twig.thick[k]) * 0.7, 0.003), rng, 0.4, 0.8, 0.05), rng, 5)
        made.append(bare.done(material))
    return made


def earth():
    """The ground cut open in front of the camp, so the roots are seen: a face of soil with stones in it, a ragged lip along
    its top, and the camp's ground behind that (the game's own plane)."""
    from brush import clouds, look_up
    rng = np.random.default_rng(21)
    wide, deep, cell = 26.0, 9.0, 0.07
    across, down = int(wide / cell), int(deep / cell)
    x, h = np.meshgrid(np.linspace(-wide / 2.0, wide / 2.0, across), np.linspace(0.0, 1.0, down))
    big, fine = clouds(rng, 2.0, 1.0, 14, 256), clouds(rng, 1.6, 4.0, 90, 256)
    lip = 0.16 * (look_up(big, x / 9.0, np.zeros_like(x) + 0.3) - 0.5)
    z = lip - h * deep
    swell = 0.34 * (look_up(big, x / 8.0, z / 8.0) - 0.5) + 0.14 * (look_up(fine, x / 7.0, z / 7.0) - 0.5) + 0.05 * (look_up(fine, x / 1.7, z / 1.7) - 0.5)
    # (Toward the camp behind at the lip, bellying out below it; y is away from the camera.)
    y = 0.16 - swell - 0.10 * np.exp(-((h * deep - 0.35) / 0.3) ** 2) + 0.22 * np.exp(-(h * deep / 0.12) ** 2)
    bm = bmesh.new()
    uv, spots = bm.loops.layers.uv.new("UVMap"), {}
    rows = [[bm.verts.new((x[i, j], y[i, j], z[i, j])) for j in range(across)] for i in range(down)]
    for i in range(down - 1):
        for j in range(across - 1):
            face = bm.faces.new((rows[i + 1][j], rows[i + 1][j + 1], rows[i][j + 1], rows[i][j]))
            face.smooth = True
            for loop in face.loops:
                loop[uv].uv = (loop.vert.co.x / 2.4, loop.vert.co.z / 2.4)
    soil = P.mesh_object("Earth", bm)
    soil.data.materials.append(bpy.data.materials.new("soil"))
    stones = []
    for k in range(95):
        size = float(rng.choice([0.10, 0.16, 0.24, 0.38], p=[0.42, 0.33, 0.18, 0.07])) * rng.uniform(0.8, 1.25)
        at = (rng.uniform(-9.5, 9.5), rng.uniform(0.02, 0.16) + size * 0.25, -0.25 - (deep - 1.6) * rng.uniform(0.0, 1.0) ** 1.2)
        stone = P.rock("stone", rng, size, at)
        P.bevel(stone, size * 0.10, 2, 25.0)
        P.apply_modifiers(stone)
        stones.append(stone)
    stones = P.join(stones, "Stones")
    stones.data.materials.clear()
    stones.data.materials.append(bpy.data.materials.new("stones"))
    for polygon in stones.data.polygons:
        polygon.use_smooth = True
    return [soil, stones]


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if "--bark" in args:
        bark()
    if "--export" in args:
        P.reset_scene()
        made = tree() + earth()
        os.makedirs(os.path.dirname(MODEL), exist_ok=True)
        P.select_only(made[0])
        for obj in made:
            obj.select_set(True)
        bpy.ops.export_scene.gltf(filepath=MODEL, export_format='GLTF_SEPARATE', use_selection=True, export_apply=True,
                                  export_materials='PLACEHOLDER', export_tangents=True, export_animations=False)
        print("MODEL", len(made), "meshes,", sum(len(obj.data.polygons) for obj in made), "faces")


if __name__ == "__main__":
    main()
