"""The desert crypt kit: modular ruins in the hand-painted style. Each piece is built here, painted,
baked into its own texture and exported as models/painted/desert_crypt/<piece>.gltf with its
pivot on the ground at its center. Walls run along X and end flush at x = -2 and 2 m, so they
line up. See art/README.md for how to run it.

blender --background --factory-startup --python art/blender/desert_crypt_kit.py -- [piece ...]
"""
import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Vector

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import painted as P  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
EXPORT = os.path.join(ROOT, "models", "painted", "desert_crypt")
BUILD = os.path.join(ROOT, "art", "build", "desert_crypt")
COAL_COLOR = (1.0, 0.42, 0.12)


# --- Columns ---------------------------------------------------------------------------------

def _plinth(rng, name):
    return [P.block(name + "_foot", (0.86, 0.86, 0.14), rng, jitter=0.04, bevel_width=0.07, location=(0, 0, 0.14)),
            P.block(name + "_step", (0.72, 0.72, 0.13), rng, jitter=0.04, bevel_width=0.07, location=(0, 0, 0.41))]


def column(rng):
    parts = _plinth(rng, "column")
    parts.append(P.drum("shaft", rng, 3.3, 0.55, 0.46, bulge=0.06, location=(0, 0, 0.54)))
    parts.append(P.lathe("band", rng, [(0.0, 0.56), (0.07, 0.6), (0.14, 0.56)], 12, 0.02, 0.02, location=(0, 0, 3.45)))
    parts.append(P.lathe("echinus", rng, [(0.0, 0.48), (0.12, 0.62), (0.26, 0.72)], 12, 0.02, 0.03, location=(0, 0, 3.84)))
    parts.append(P.block("abacus", (0.82, 0.82, 0.13), rng, jitter=0.04, bevel_width=0.07, location=(0, 0, 4.23)))
    return [P.join(parts, "column")]


def column_broken(rng, height, broken, name):
    parts = _plinth(rng, name)
    parts.append(P.drum("shaft", rng, height, 0.55, 0.5, bulge=0.04, broken_top=broken, location=(0, 0, 0.54)))
    return [P.join(parts, name)]


def column_drum(rng):
    shaft = P.drum("column_drum", rng, 1.5, 0.55, 0.53, bulge=0.03, broken_top=0.25)
    shaft.location = (-0.75, 0.0, 0.52)
    shaft.rotation_euler = (0.0, math.pi / 2, 0.0)
    return [shaft]


# --- Walls -----------------------------------------------------------------------------------

def _course(rng, name, z, half_height, half_depth, start, end, lengths=(0.45, 0.75)):
    """A row of uneven bricks from x = start to end, the last one cut to end flush."""
    bricks = []
    x = start
    while x < end - 0.05:
        half = rng.uniform(*lengths)
        half = min(half, (end - x) / 2.0)
        bricks.append(P.block(f"{name}_{len(bricks)}", (half - 0.02, half_depth + rng.uniform(-0.03, 0.03), half_height),
                rng, jitter=0.035, bevel_width=0.06, location=(x + half, rng.uniform(-0.03, 0.03), z)))
        x += half * 2.0
    return bricks


def wall(rng):
    parts = _course(rng, "base", 0.3, 0.3, 0.52, -2.0, 2.0, (0.55, 0.9))
    for row in range(4):
        z = 0.6 + 0.29 + row * 0.58
        parts += _course(rng, f"row{row}", z, 0.28, 0.44, -2.0, 2.0)
    return [P.join(parts, "wall")]


def wall_broken(rng):
    parts = _course(rng, "base", 0.3, 0.3, 0.52, -2.0, 2.0, (0.55, 0.9))
    left, right = -2.0, 2.0
    for row in range(4):
        # Each course gives way a little more, more on the right.
        left += rng.uniform(0.0, 0.5)
        right -= rng.uniform(0.6, 1.2)
        if right - left < 0.6:
            break
        parts += _course(rng, f"row{row}", 0.6 + 0.29 + row * 0.58, 0.28, 0.44, left, right)
    for index in range(3):
        parts.append(P.block(f"fallen_{index}", (0.4, 0.28, 0.26), rng, jitter=0.05, bevel_width=0.06,
                location=(rng.uniform(0.2, 1.7), rng.uniform(-1.1, -0.75), 0.24),
                rotation=(rng.uniform(-0.3, 0.3), rng.uniform(-0.3, 0.3), rng.uniform(0, math.pi))))
    return [P.join(parts, "wall_broken")]


# --- Arch ------------------------------------------------------------------------------------

def _wedge(name, rng, center, inner, outer, angle_from, angle_to, half_depth):
    """A voussoir: the stone between two angles of an arch ring (in the XZ plane)."""
    bm = bmesh.new()
    corners = []
    for y in (-half_depth, half_depth):
        for radius, angle in ((inner, angle_from), (outer, angle_from), (outer, angle_to), (inner, angle_to)):
            point = Vector((math.cos(angle) * radius, y, math.sin(angle) * radius)) + P.jittered(rng, 0.03)
            corners.append(bm.verts.new(point + Vector(center)))
    front, back = corners[:4], corners[4:]
    bm.faces.new(front)
    bm.faces.new(list(reversed(back)))
    for k in range(4):
        bm.faces.new((front[k], front[(k + 1) % 4], back[(k + 1) % 4], back[k]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    obj = P.mesh_object(name, bm)
    P.bevel(obj, 0.06, 1)
    return obj


def arch(rng):
    parts = []
    for side in (-1, 1):
        for level in range(3):
            parts.append(P.block(f"pier_{side}_{level}", (0.56, 0.5, 0.4), rng, jitter=0.04, bevel_width=0.07,
                    location=(side * 2.05 + rng.uniform(-0.03, 0.03), 0.0, 0.4 + level * 0.82),
                    rotation=(0, 0, rng.uniform(-0.04, 0.04))))
        parts.append(P.block(f"impost_{side}", (0.68, 0.58, 0.14), rng, jitter=0.03, bevel_width=0.06,
                location=(side * 2.05, 0.0, 2.6)))
    stones = 9
    center = (0.0, 0.0, 2.74)
    for index in range(stones):
        a0 = math.pi * index / stones + 0.012
        a1 = math.pi * (index + 1) / stones - 0.012
        keystone = index == stones // 2
        parts.append(_wedge(f"wedge_{index}", rng, center, 1.55, 2.55 + (0.22 if keystone else 0.0), a0, a1,
                0.52 if keystone else 0.46))
    return [P.join(parts, "arch")]


# --- Rubble and rocks ------------------------------------------------------------------------

def rubble_pile(rng):
    parts = []
    for index in range(7):
        angle = rng.uniform(0, math.tau)
        distance = rng.uniform(0.0, 0.9)
        parts.append(P.block(f"stone_{index}", (rng.uniform(0.25, 0.42), rng.uniform(0.2, 0.32), rng.uniform(0.16, 0.24)),
                rng, jitter=0.05, bevel_width=0.05, location=(math.cos(angle) * distance, math.sin(angle) * distance,
                0.16 + (0.3 if distance < 0.4 else 0.0)),
                rotation=(rng.uniform(-0.4, 0.4), rng.uniform(-0.4, 0.4), rng.uniform(0, math.pi))))
    for index in range(5):
        angle = rng.uniform(0, math.tau)
        parts.append(P.rock(f"chunk_{index}", rng, rng.uniform(0.15, 0.3),
                location=(math.cos(angle) * 1.1, math.sin(angle) * 1.1, 0.05)))
    return [P.join(parts, "rubble_pile")]


def rock_piece(rng, size, name):
    return [P.rock(name, rng, size, location=(0, 0, size * 0.3))]


# --- Props -----------------------------------------------------------------------------------

def _open_top(obj, inset, depth):
    """Turns the top cap into a rim and a hollow going down."""
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    top = max(bm.faces, key=lambda face: face.calc_center_median().z)
    result = bmesh.ops.inset_region(bm, faces=[top], thickness=inset, depth=0.0)
    bmesh.ops.translate(bm, vec=(0, 0, -depth), verts=top.verts)
    del result
    bm.to_mesh(obj.data)
    bm.free()


URN_PROFILE = [(0.0, 0.22), (0.08, 0.3), (0.35, 0.47), (0.62, 0.43), (0.82, 0.23), (0.9, 0.2), (0.98, 0.28), (1.04, 0.27)]


def urn(rng):
    body = P.lathe("urn", rng, URN_PROFILE, 12, 0.02)
    _open_top(body, 0.06, 0.3)
    P.bevel(body, 0.015, 1, 40.0)
    return [body]


def urn_broken(rng):
    body = P.lathe("urn_broken", rng, URN_PROFILE[:5], 12, 0.03, jagged_top=0.3, cap_top=False)
    solidify = body.modifiers.new("Solidify", 'SOLIDIFY')
    solidify.thickness = 0.05
    P.apply_modifiers(body)
    body.rotation_euler = (0.0, 1.35, 0.4)
    body.location = (0.0, 0.0, 0.42)
    shards = [P.block(f"shard_{index}", (0.12, 0.09, 0.02), rng, jitter=0.02, bevel_width=0.01,
            location=(rng.uniform(-0.7, 0.7), rng.uniform(-0.6, 0.6), 0.02), rotation=(0.0, 0.0, rng.uniform(0, math.pi)))
            for index in range(4)]
    return [P.join([body] + shards, "urn_broken")]


def brazier(rng):
    stand = P.lathe("stand", rng, [(0.0, 0.34), (0.1, 0.36), (0.18, 0.17), (0.72, 0.13), (0.8, 0.2)], 10, 0.02, 0.015)
    bowl = P.lathe("bowl", rng, [(0.78, 0.18), (0.92, 0.5), (1.08, 0.64), (1.13, 0.62)], 12, 0.02)
    _open_top(bowl, 0.07, 0.16)
    body = P.join([stand, bowl], "brazier")
    coals = [P.rock(f"coal_{index}", rng, rng.uniform(0.12, 0.18),
            location=(rng.uniform(-0.25, 0.25), rng.uniform(-0.25, 0.25), 1.0)) for index in range(6)]
    glowing = P.join(coals, "brazier_coals")
    glowing.data.materials.append(P.glow("brazier_coals", COAL_COLOR, 6.0))
    return [body, glowing]


def sarcophagus(rng):
    parts = [P.block("sarcophagus_base", (1.32, 0.68, 0.12), rng, jitter=0.03, bevel_width=0.05, location=(0, 0, 0.12)),
             P.block("sarcophagus_box", (1.2, 0.58, 0.38), rng, jitter=0.03, bevel_width=0.06, location=(0, 0, 0.6)),
             P.block("sarcophagus_band", (1.24, 0.62, 0.07), rng, jitter=0.02, bevel_width=0.03, location=(0, 0, 0.82)),
             P.block("sarcophagus_lid", (1.3, 0.66, 0.13), rng, jitter=0.03, bevel_width=0.07,
                     location=(0.18, 0.06, 1.1), rotation=(0.0, 0.03, 0.14)),
             P.block("sarcophagus_ridge", (1.1, 0.3, 0.07), rng, jitter=0.02, bevel_width=0.04,
                     location=(0.18, 0.06, 1.27), rotation=(0.0, 0.03, 0.14))]
    return [P.join(parts, "sarcophagus")]


def obelisk_broken(rng):
    parts = [P.block("obelisk_base", (0.75, 0.75, 0.2), rng, jitter=0.04, bevel_width=0.07, location=(0, 0, 0.2))]
    shaft = P.lathe("obelisk_shaft", rng, [(0.0, 0.62), (1.4, 0.5), (2.6, 0.38)], 4, 0.03, 0.04, location=(0, 0, 0.4),
            jagged_top=0.45)
    shaft.rotation_euler = (0.0, 0.0, math.pi / 4)
    parts.append(shaft)
    return [P.join(parts, "obelisk_broken")]


# --- Floor -----------------------------------------------------------------------------------

def floor_tile(rng):
    return [P.block("floor_tile", (0.98, 0.98, 0.14), rng, jitter=0.025, bevel_width=0.06, location=(0, 0, -0.14))]


def floor_tile_cracked(rng):
    parts = [P.block("half_a", (0.47, 0.98, 0.14), rng, jitter=0.025, bevel_width=0.05, location=(-0.5, 0, -0.14),
                     rotation=(0.0, 0.01, 0.01)),
             P.block("half_b", (0.47, 0.98, 0.14), rng, jitter=0.025, bevel_width=0.05, location=(0.5, 0.02, -0.16),
                     rotation=(0.02, -0.015, -0.02))]
    return [P.join(parts, "floor_tile_cracked")]


def floor_tile_broken(rng):
    parts = [P.block("piece_a", (0.98, 0.58, 0.14), rng, jitter=0.03, bevel_width=0.05, location=(0, -0.39, -0.14)),
             P.block("piece_b", (0.5, 0.36, 0.14), rng, jitter=0.03, bevel_width=0.05, location=(-0.46, 0.6, -0.17),
                     rotation=(0.04, 0.03, 0.05)),
             P.rock("chip_a", rng, 0.12, location=(0.35, 0.55, -0.02)),
             P.rock("chip_b", rng, 0.08, location=(0.62, 0.78, -0.02))]
    return [P.join(parts, "floor_tile_broken")]


# name: (builder, palette, texture size)
PIECES = {
    "column": (column, P.SANDSTONE, 1024),
    "column_broken_tall": (lambda rng: column_broken(rng, 2.4, 0.55, "column_broken_tall"), P.SANDSTONE, 1024),
    "column_broken_short": (lambda rng: column_broken(rng, 1.0, 0.4, "column_broken_short"), P.SANDSTONE, 512),
    "column_drum": (column_drum, P.SANDSTONE, 512),
    "wall": (wall, P.SANDSTONE, 1024),
    "wall_broken": (wall_broken, P.SANDSTONE, 1024),
    "arch": (arch, P.SANDSTONE, 1024),
    "rubble_pile": (rubble_pile, P.SANDSTONE, 512),
    "rock_large": (lambda rng: rock_piece(rng, 0.9, "rock_large"), P.ROCK, 512),
    "rock_medium": (lambda rng: rock_piece(rng, 0.55, "rock_medium"), P.ROCK, 256),
    "rock_small": (lambda rng: rock_piece(rng, 0.32, "rock_small"), P.ROCK, 256),
    "urn": (urn, P.TERRACOTTA, 512),
    "urn_broken": (urn_broken, P.TERRACOTTA, 512),
    "brazier": (brazier, P.BRONZE, 512),
    "sarcophagus": (sarcophagus, P.DARK_STONE, 512),
    "obelisk_broken": (obelisk_broken, P.SANDSTONE, 512),
    "floor_tile": (floor_tile, P.DARK_STONE, 512),
    "floor_tile_cracked": (floor_tile_cracked, P.DARK_STONE, 512),
    "floor_tile_broken": (floor_tile_broken, P.DARK_STONE, 512),
}


def build(name):
    builder, palette, size = PIECES[name]
    rng = random.Random(f"desert_crypt/{name}")
    objects = builder(rng)
    body = objects[0]
    P.bake_transform(body)
    for extra in objects[1:]:
        P.bake_transform(extra)
    P.flat_shade(body)
    body.data.materials.clear()
    body.data.materials.append(P.painted(name + "_paint", palette))
    P.bake(body, size, BUILD)
    path = os.path.join(EXPORT, name + ".gltf")
    P.export_gltf(objects, path)
    print(f"KIT {name}: {sum(len(obj.data.polygons) for obj in objects)} faces, {size} px -> {path}")


def main():
    wanted = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    os.makedirs(EXPORT, exist_ok=True)
    os.makedirs(BUILD, exist_ok=True)
    P.reset_scene()
    P.setup_cycles()
    for name in wanted or PIECES:
        P.clear_objects()
        build(name)


main()
