"""Ash Fortress: the layout of the map, built in Blender from the tables below so it can be changed
and rebuilt quickly. A ruined fortress on a volcanic plateau above a lava sea: a breached outer wall
(the playable edge; exit gates open in the breaches), a courtyard with forges, lava cracks crossed by
bridges and a landmark in each corner, an inner wall with gates, and at the center the ruined keep
inside a ring of lava channels. Flat colors and glowing lava for now (a blockout); the painted pieces
come once the layout is settled.

Blender units are metres: x east, y north (Godot's -z), z up; the ground the game plays on is z = 0.
Sizes follow the scale table in docs/art/style-guide.md. The plan grew by 1.2 when the camera moved in
to 20 m; heights and the size of each piece stayed.

blender --background --factory-startup --python art/blender/ash_fortress.py -- [--export] [--render <folder>]
Saves art/build/ash_fortress_blockout.blend. --export writes what the game loads: the model
(models/blockout/ash_fortress.gltf) and the layout (resources/maps/ash_fortress.json: colliders, lava,
bridges, exits, the start and the lights, in Godot's coordinates). --render renders previews.
"""
import json
import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Euler, Vector

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import painted as P  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
BLEND = os.path.join(ROOT, "art", "build", "ash_fortress_blockout.blend")
MODEL = os.path.join(ROOT, "models", "blockout", "ash_fortress.gltf")
LAYOUT = os.path.join(ROOT, "resources", "maps", "ash_fortress.json")

# --- Layout (metres) ---------------------------------------------------------------------------

# The plateau's edge; beyond it the cliffs drop to the lava sea.
PLATEAU_HALF = 76.0
LAVA_SEA_DEPTH = -14.0
# Outer wall: the center line of each side, its thickness and height; round towers on the corners.
OUTER_HALF = 65.0
OUTER_THICKNESS = 3.0
OUTER_HEIGHT = 5.5
# The camera looks from the south, so the south wall is mostly collapsed.
SOUTH_HEIGHT = 2.0
CORNER_TOWER_RADIUS = 5.5
# Breaches in the outer wall: side, start and end along it (m). Exit gates open in them.
BREACHES = [("north", -5.0, 5.0), ("east", 10.0, 19.0), ("west", -14.5, -5.0), ("south", -45.5, -36.0),
            ("south", 21.5, 31.0)]
# An exit gate stands this far inside the wall's center line, in the middle of its breach.
EXIT_INSET = 1.0
# Inner wall: a ring around the keep, with gaps (center angle in degrees, 0 = east, and width in m).
INNER_RADIUS = 32.5
INNER_THICKNESS = 2.2
INNER_HEIGHT = 4.0
INNER_GATES = [(90.0, 9.5), (270.0, 9.5), (0.0, 8.5), (180.0, 8.5), (45.0, 6.0), (225.0, 6.0)]
# Lava channels around the keep, crossed by bridges at these angles.
CHANNEL_RADIUS = 18.5
CHANNEL_WIDTH = 2.6
CHANNEL_BRIDGES = [45.0, 135.0, 225.0, 315.0]
KEEP_RADIUS = 12.0
# Lava cracks across the courtyard: points (x, y) and width.
CRACKS = [
    ([(-65.0, 31.2), (-56.0, 27.7), (-49.1, 33.1), (-39.5, 27.7), (-33.0, 30.0)], 2.2),
    ([(65.0, -27.2), (57.6, -23.5), (50.2, -29.3), (40.6, -24.5), (34.2, -27.6)], 2.2),
    ([(-28.8, -63.6), (-25.6, -57.6), (-29.9, -50.6), (-25.1, -43.2)], 2.0),
]
# Bridges over the cracks: which crack, which of its segments and how far along it (0..1).
CRACK_BRIDGES = [(0, 2, 0.5), (1, 2, 0.5), (2, 1, 0.5)]
BRIDGE_WIDTH = 3.4
# Forges in the courtyard: position and which way the hearth faces (degrees, 0 = south, toward the camera).
FORGES = [(-46.8, 2.4, 0.0), (46.8, -2.4, 0.0), (2.4, 46.8, 0.0), (-33.6, -32.4, 0.0), (32.4, -33.6, 0.0)]
# The corner landmarks: where each one's group stands (its pieces keep their own spacing around it).
COLOSSUS = (43.2, 40.8)
PRISON = (-43.2, 44.4)
SIEGE_ENGINE = (45.6, -48.0)
SLAG_HEAPS = (-46.8, -45.6)
START = (0.0, -45.6)

# Heights of the flat layers above the ground (m). Characters walk at 0 and effects are drawn from
# 0.03 up, so every walkable surface stays below that: lava is waded through, bridges lie flush.
YARD_TOP = 0.005
KEEP_FLOOR_TOP = 0.01
CRUST_TOP = 0.015
LAVA_TOP = 0.02
BRIDGE_TOP = 0.025
# Solid pieces stop characters at least this tall, so a point check at 1 m (the spawner's) finds them.
MIN_COLLIDER_HEIGHT = 2.0

STONE = (0.42, 0.38, 0.35)
STONE_DARK = (0.25, 0.22, 0.21)
GROUND = (0.30, 0.27, 0.25)
FLAGSTONE = (0.36, 0.33, 0.31)
CLIFF = (0.12, 0.1, 0.1)
IRON = (0.16, 0.15, 0.15)
WOOD = (0.32, 0.2, 0.12)
BONE = (0.78, 0.72, 0.6)
LAVA = (1.0, 0.22, 0.03)
COALS = (1.0, 0.36, 0.08)
EXIT = (0.15, 0.85, 0.6)
# Glow strengths. The game tonemaps and blooms them, so they stay low: brighter lava turns pale yellow.
LAVA_GLOW = 1.0
SEA_GLOW = 0.8
COALS_GLOW = 2.5

SIDES = ("north", "east", "south", "west")

rng = random.Random(4207)
MATERIALS = {}
# Decoration (battlements, broken tops, the scattered scans and props) draws its own random numbers,
# so the layout's pieces and their colliders stay where they are when it changes.
deco = random.Random(77)
# The breakable crates, barrels and urns get their own, so adding some moves nothing else.
loot = random.Random(61)
# So do the four zones' set dressing (camp, graveyard, forge district, battlefield).
zone = random.Random(19)
# The darker course along the foot of the walls.
TRIM = []
# Scanned rocks the game scatters (Poly Haven, CC0; models/polyhaven/<kind>/<kind>_scatter.gltf), each
# [x, y, z, yaw, tilt_x, tilt_z, size, height ratio] in Godot's coordinates; and props the game places.
SCATTER = {"rock_07": [], "rock_09": [], "boulder_01": [], "pebble": []}
PROPS = []
# Where the wall torches' flames burn (Godot's coordinates); the game draws the flames.
FLAMES = []
TORCH_HEIGHT = 2.7
# What the game needs besides the model, gathered while the pieces are built (Blender coordinates
# until export_layout turns them into Godot's).
COLLIDERS = []
BRIDGES = []
LIGHTS = []
# Preview-only objects (exit sites, a stand-in for the player), left out of the export.
MARKERS = []


def material(name, color, glow=0.0):
    if name not in MATERIALS:
        mat = bpy.data.materials.new(name)
        mat.use_nodes = True
        principled = mat.node_tree.nodes.get('Principled BSDF')
        principled.inputs['Base Color'].default_value = (*color, 1.0)
        principled.inputs['Roughness'].default_value = 0.9
        if glow > 0.0:
            principled.inputs['Emission Color'].default_value = (*color, 1.0)
            principled.inputs['Emission Strength'].default_value = glow
        MATERIALS[name] = mat
    return MATERIALS[name]


def paint(obj, name, color, glow=0.0):
    obj.data.materials.clear()
    obj.data.materials.append(material(name, color, glow))
    P.flat_shade(obj)
    return obj


# --- Collision -----------------------------------------------------------------------------------

def solid_box(center, half, yaw, height):
    """A box characters can't walk through: center (x, y) on the ground, half extents along its own
    x and y, turned by yaw (radians), height tall."""
    COLLIDERS.append({"kind": "box", "center": tuple(center), "half": tuple(half), "yaw": yaw,
                      "height": max(height, MIN_COLLIDER_HEIGHT)})


def solid_cylinder(center, radius, height):
    COLLIDERS.append({"kind": "cylinder", "center": tuple(center), "radius": radius,
                      "height": max(height, MIN_COLLIDER_HEIGHT)})


def solid_rock(obj, inset=0.85):
    """A cylinder a little inside a rock's outline, so characters brush against its sides."""
    xs = [v.co.x for v in obj.data.vertices]
    ys = [v.co.y for v in obj.data.vertices]
    top = max(v.co.z for v in obj.data.vertices)
    middle = obj.matrix_basis @ Vector(((max(xs) + min(xs)) * 0.5, (max(ys) + min(ys)) * 0.5, 0.0))
    radius = ((max(xs) - min(xs)) + (max(ys) - min(ys))) * 0.25 * inset
    solid_cylinder((middle.x, middle.y), radius, obj.location.z + top)


def stone_block(name, center, half, height, yaw=0.0, z=0.0, tilt=(0.0, 0.0), jitter=0.1, bevel_width=0.15, solid=True):
    """A block standing on the ground (its foot at z, sunk when negative), height tall, half (x, y)
    wide along its own axes and turned by yaw. Solid ones block the way; a tilt only shows."""
    obj = P.block(name, (half[0], half[1], height * 0.5), rng, jitter=jitter, bevel_width=bevel_width,
                  location=(center[0], center[1], z + height * 0.5), rotation=(tilt[0], tilt[1], yaw))
    if solid:
        solid_box(center, half, yaw, z + height)
    return obj


# --- Flat shapes -----------------------------------------------------------------------------------

def _channel_uvs(bm, faces):
    """Lava's UVs, so its shader can make it flow along a channel: UVMap is (metres along, metres
    across from the left bank), UV2 is (0 at the left bank to 1 at the right, 0). faces: [(face,
    [(along, across, across share) per corner])]."""
    uv = bm.loops.layers.uv.new("UVMap")
    uv2 = bm.loops.layers.uv.new("UV2")
    for face, corners in faces:
        for loop, (along, across, share) in zip(face.loops, corners):
            loop[uv].uv = (along, across)
            loop[uv2].uv = (share, 0.0)


def ribbon(name, points, width, z, jagged=0.0, uvs=False):
    """A flat strip along a polyline (lava cracks), its edges a little ragged; uvs: lava's channel UVs."""
    bm = bmesh.new()
    left, right, halves, lengths = [], [], [], [0.0]
    for i, point in enumerate(points):
        a = Vector(points[max(i - 1, 0)])
        b = Vector(points[min(i + 1, len(points) - 1)])
        tangent = (b - a).normalized()
        normal = Vector((-tangent.y, tangent.x))
        half = width * 0.5 * (1.0 + rng.uniform(-jagged, jagged))
        p = Vector(point)
        left.append(bm.verts.new((*(p + normal * half), z)))
        right.append(bm.verts.new((*(p - normal * half), z)))
        halves.append(half)
        if i > 0:
            lengths.append(lengths[-1] + (p - Vector(points[i - 1])).length)
    faces = []
    for i in range(len(points) - 1):
        face = bm.faces.new((left[i], right[i], right[i + 1], left[i + 1]))
        faces.append((face, [(lengths[i], 0.0, 0.0), (lengths[i], halves[i] * 2.0, 1.0),
                             (lengths[i + 1], halves[i + 1] * 2.0, 1.0), (lengths[i + 1], 0.0, 0.0)]))
    if uvs:
        _channel_uvs(bm, faces)
    return P.mesh_object(name, bm)


def annulus(name, radius_in, radius_out, z, segments=96, gaps=(), gap_width=0.0, uvs=False):
    """A flat ring; gaps (degrees) leave openings gap_width metres wide; uvs: lava's channel UVs (it
    flows around the ring)."""
    bm = bmesh.new()
    middle = (radius_in + radius_out) * 0.5
    width = radius_out - radius_in
    faces = []
    for k in range(segments):
        a0 = math.tau * k / segments
        a1 = math.tau * (k + 1) / segments
        mid = math.degrees((a0 + a1) * 0.5)
        if any(abs((mid - gap + 180.0) % 360.0 - 180.0) < math.degrees(gap_width / middle) * 0.5 for gap in gaps):
            continue
        corners = [(radius_in, a0), (radius_out, a0), (radius_out, a1), (radius_in, a1)]
        verts = [bm.verts.new((r * math.cos(a), r * math.sin(a), z)) for r, a in corners]
        face = bm.faces.new(verts)
        faces.append((face, [(a * middle, r - radius_in, (r - radius_in) / width) for r, a in corners]))
    if uvs:
        _channel_uvs(bm, faces)
    return P.mesh_object(name, bm)


def bridge(name, center, gap, along):
    """A stone slab across lava gap metres wide that runs in direction along (radians). It lies flush
    with the ground, since characters walk at z = 0; its rectangle is safe from the lava."""
    half = (BRIDGE_WIDTH * 0.5, gap * 0.5 + 1.2)
    obj = P.block(name, (half[0], half[1], 0.09), rng, jitter=0.03, bevel_width=0.06,
                  location=(center[0], center[1], BRIDGE_TOP - 0.09), rotation=(0, 0, along))
    BRIDGES.append({"center": tuple(center), "half": half, "yaw": along})
    return obj


def distance_to_lava(x, y):
    """How far a point is from the edge of the nearest lava crack (negative inside)."""
    best = math.inf
    p = Vector((x, y))
    for points, width in CRACKS:
        for a, b in zip(points, points[1:]):
            a, b = Vector(a), Vector(b)
            t = max(0.0, min(1.0, (p - a).dot(b - a) / (b - a).length_squared))
            best = min(best, (p - a.lerp(b, t)).length - width * 0.5)
    return best


# --- Ground, cliffs and the lava sea ------------------------------------------------------------

def build_ground():
    plateau = P.block("plateau", (PLATEAU_HALF, PLATEAU_HALF, 10.0), rng, jitter=0.0, bevel_width=1.2,
            location=(0, 0, -10.0))
    paint(plateau, "ground", GROUND)
    sea = P.block("lava_sea", (220.0, 220.0, 0.5), rng, jitter=0.0, bevel_width=0.0, location=(0, 0, LAVA_SEA_DEPTH))
    paint(sea, "lava_sea", (0.55, 0.09, 0.02), SEA_GLOW)
    # Jagged rocks along the plateau's rim.
    rocks = []
    for side in range(4):
        for step in range(-15, 16):
            along = step * 5.0 + rng.uniform(-1.5, 1.5)
            out = PLATEAU_HALF + rng.uniform(-1.0, 1.5)
            x, y = [(along, out), (out, along), (along, -out), (-out, along)][side]
            rocks.append(P.rock(f"rim_{side}_{step}", rng, rng.uniform(1.2, 2.6), location=(x, y, -0.4)))
    paint(P.join(rocks, "plateau_rim"), "cliff", CLIFF)
    # Two far volcanoes on the horizon.
    for name, at, size in [("volcano_a", (-170.0, 190.0), 60.0), ("volcano_b", (190.0, 160.0), 45.0)]:
        cone = P.lathe(name, rng, [(0.0, size), (size * 0.9, size * 0.18), (size * 0.95, size * 0.16)], 12, 0.08,
                location=(at[0], at[1], LAVA_SEA_DEPTH))
        paint(cone, "cliff", CLIFF)
        crater = P.lathe(name + "_glow", rng, [(0.0, size * 0.15), (0.6, size * 0.14)], 12, 0.05,
                location=(at[0], at[1], LAVA_SEA_DEPTH + size * 0.95 - 0.3))
        paint(crater, "lava_sea", LAVA, LAVA_GLOW)


# --- Walls ---------------------------------------------------------------------------------------

def _wall_run(name, start, end, thickness, height, ruin=0.35):
    """Blocks of about 4 m between two points; their tops step up and down like a ruin."""
    a, b = Vector(start), Vector(end)
    length = (b - a).length
    direction = (b - a) / length
    angle = math.atan2(direction.y, direction.x)
    count = max(1, round(length / 4.0))
    blocks = []
    for i in range(count):
        middle = a + direction * length * (i + 0.5) / count
        top = height * (1.0 - rng.uniform(0.0, ruin))
        blocks.append(stone_block(f"{name}_{i}", (middle.x, middle.y), (length / count * 0.5 + 0.05, thickness * 0.5),
                top, yaw=angle, jitter=0.12, bevel_width=0.18))
        blocks += _dress_block(f"{name}_{i}", middle, direction, length / count, thickness, top, height)
    return blocks


def _dress_block(name, middle, direction, length, thickness, top, height):
    """What makes a wall block read as masonry from above: a wider course of darker stone at its foot
    (into TRIM), and on top either merlons along the outer edge, where the wall still stands to its
    height, or a few broken stones where it has fallen. Returns the pieces on top."""
    angle = math.atan2(direction.y, direction.x)
    out = Vector((-direction.y, direction.x))
    if out.dot(Vector((middle.x, middle.y))) < 0.0:
        out = -out
    TRIM.append(P.block(f"{name}_plinth", (length * 0.5 + 0.02, thickness * 0.5 + 0.28, 0.35), deco, jitter=0.06,
            bevel_width=0.1, location=(middle.x, middle.y, 0.33), rotation=(0.0, 0.0, angle)))
    pieces = []
    if top >= height * 0.84:
        count = max(1, int(length / 1.6))
        for k in range(count):
            at = Vector((middle.x, middle.y)) + direction * ((k + 0.5) / count - 0.5) * length + out * (thickness * 0.5 - 0.3)
            pieces.append(P.block(f"{name}_merlon_{k}", (0.45, 0.28, 0.42), deco, jitter=0.05, bevel_width=0.06,
                    location=(at.x, at.y, top + 0.38), rotation=(0.0, 0.0, angle)))
    else:
        for k in range(deco.randint(1, 3)):
            tall = deco.uniform(0.35, 1.2)
            at = (Vector((middle.x, middle.y)) + direction * deco.uniform(-0.4, 0.4) * length
                  + out * deco.uniform(-0.3, 0.3) * thickness)
            pieces.append(P.block(f"{name}_tooth_{k}", (deco.uniform(0.3, 0.7), thickness * deco.uniform(0.25, 0.45), tall * 0.5),
                    deco, jitter=0.12, bevel_width=0.08, location=(at.x, at.y, top + tall * 0.5 - 0.1),
                    rotation=(deco.uniform(-0.15, 0.15), deco.uniform(-0.15, 0.15), angle + deco.uniform(-0.2, 0.2))))
    return pieces


def _side_point(side, along):
    return {"north": (along, OUTER_HALF), "south": (along, -OUTER_HALF),
            "east": (OUTER_HALF, along), "west": (-OUTER_HALF, along)}[side]


def _outward(side):
    return Vector(_side_point(side, 0.0)).normalized()


def exit_sites():
    """Where the exit gates open: in the middle of each breach, a little inside the wall's line."""
    sites = []
    for side, a, b in BREACHES:
        point = Vector(_side_point(side, (a + b) * 0.5)) - _outward(side) * EXIT_INSET
        sites.append((point.x, point.y))
    return sites


def _breach_rubble(side, a, b):
    """Stones fallen from the broken ends of a breach, lying at its sides so the middle, where the
    exit gate opens, stays clear."""
    blocks = []
    inward = -_outward(side)
    for k in range(4):
        along = a + rng.uniform(0.2, 1.2) if k % 2 == 0 else b - rng.uniform(0.2, 1.2)
        point = Vector(_side_point(side, along)) + inward * rng.uniform(1.8, 3.2)
        blocks.append(stone_block(f"breach_rubble_{side}_{a:g}_{k}", (point.x, point.y),
                (rng.uniform(0.45, 0.7), rng.uniform(0.4, 0.6)), rng.uniform(0.6, 1.1), yaw=rng.uniform(0, math.pi),
                z=-0.1, tilt=(rng.uniform(-0.25, 0.25), rng.uniform(-0.25, 0.25)), jitter=0.1, bevel_width=0.12))
    return blocks


def _breach_blocker(side, a, b):
    """An unseen wall across the outside of a breach: the breaches show the way out, but the only
    way out is an exit gate."""
    middle = Vector(_side_point(side, (a + b) * 0.5)) + _outward(side) * (OUTER_THICKNESS * 0.5 + 0.5)
    yaw = 0.0 if side in ("north", "south") else math.pi / 2
    solid_box((middle.x, middle.y), ((b - a) * 0.5 + 1.0, 0.5), yaw, 4.0)


def build_outer_wall():
    blocks = []
    inner_end = OUTER_HALF - CORNER_TOWER_RADIUS + 0.5
    for side in SIDES:
        cuts = sorted([(a, b) for s, a, b in BREACHES if s == side])
        stops = [-inner_end] + [v for cut in cuts for v in cut] + [inner_end]
        height = SOUTH_HEIGHT if side == "south" else OUTER_HEIGHT
        ruin = 0.6 if side == "south" else 0.35
        for i in range(0, len(stops), 2):
            blocks += _wall_run(f"outer_{side}_{i}", _side_point(side, stops[i]), _side_point(side, stops[i + 1]),
                    OUTER_THICKNESS, height, ruin)
        for a, b in cuts:
            blocks += _breach_rubble(side, a, b)
            _breach_blocker(side, a, b)
    paint(P.join(blocks, "outer_wall"), "stone", STONE)
    towers = []
    for sx in (-1, 1):
        for sy in (-1, 1):
            height = 8.5 if sy > 0 else 4.0
            towers.append(P.drum(f"tower_{sx}_{sy}", rng, height, CORNER_TOWER_RADIUS, CORNER_TOWER_RADIUS * 0.9,
                    sides=12, levels=3, bulge=0.2, jitter=0.03, broken_top=1.8, location=(sx * OUTER_HALF, sy * OUTER_HALF, 0.0)))
            solid_cylinder((sx * OUTER_HALF, sy * OUTER_HALF), CORNER_TOWER_RADIUS, height)
    paint(P.join(towers, "corner_towers"), "stone", STONE)
    # A gatehouse of two square towers flanking the north breach.
    west_end, east_end = next((a, b) for s, a, b in BREACHES if s == "north")
    gate = [stone_block(f"gatehouse_{index}", (x, OUTER_HALF - 0.5), (2.6, 2.6), 7.2, jitter=0.15, bevel_width=0.2)
            for index, x in enumerate((west_end - 2.2, east_end + 2.2))]
    paint(P.join(gate, "north_gatehouse"), "stone", STONE)


def build_inner_wall():
    blocks = []
    count = int(math.tau * INNER_RADIUS / 3.6)
    for i in range(count):
        a0 = math.tau * i / count
        a1 = math.tau * (i + 1) / count
        mid = (a0 + a1) * 0.5
        degrees = math.degrees(mid)
        if any(abs((degrees - gate + 180.0) % 360.0 - 180.0) < math.degrees(width / INNER_RADIUS) * 0.5 + 2.0
               for gate, width in INNER_GATES):
            continue
        chord = 2.0 * INNER_RADIUS * math.sin((a1 - a0) * 0.5)
        top = INNER_HEIGHT * (1.0 - rng.uniform(0.0, 0.3))
        # The camera looks from the south: the southern arc stands lower.
        if math.sin(mid) < -0.3:
            top *= 0.6
        blocks.append(stone_block(f"inner_{i}", (math.cos(mid) * INNER_RADIUS, math.sin(mid) * INNER_RADIUS),
                (chord * 0.5 + 0.08, INNER_THICKNESS * 0.5), top, yaw=mid + math.pi / 2, jitter=0.1, bevel_width=0.15))
        blocks += _dress_block(f"inner_{i}", Vector((math.cos(mid), math.sin(mid))) * INNER_RADIUS,
                Vector((-math.sin(mid), math.cos(mid))), chord, INNER_THICKNESS, top, INNER_HEIGHT)
    # Thick posts on both sides of each gate.
    for gate, width in INNER_GATES:
        for side in (-1, 1):
            angle = math.radians(gate) + side * (width * 0.5 + 1.2) / INNER_RADIUS
            blocks.append(stone_block(f"gate_post_{gate:g}_{side}", (math.cos(angle) * INNER_RADIUS, math.sin(angle) * INNER_RADIUS),
                    (1.5, 1.5), 5.2, yaw=angle, jitter=0.1, bevel_width=0.2))
    paint(P.join(blocks, "inner_wall"), "stone", STONE)
    paint(P.join(TRIM, "wall_courses"), "stone_dark", STONE_DARK)


# --- The keep and its lava channels ----------------------------------------------------------------

def build_keep():
    paint(annulus("keep_floor", 0.0, KEEP_RADIUS, KEEP_FLOOR_TOP, 48), "flagstone", FLAGSTONE)
    paint(annulus("inner_yard", KEEP_RADIUS + 0.2, INNER_RADIUS - 1.2, YARD_TOP, 96), "flagstone", FLAGSTONE)
    inner_edge = CHANNEL_RADIUS - CHANNEL_WIDTH * 0.5
    outer_edge = CHANNEL_RADIUS + CHANNEL_WIDTH * 0.5
    paint(annulus("lava_channel", inner_edge, outer_edge, LAVA_TOP, 96, CHANNEL_BRIDGES, BRIDGE_WIDTH, uvs=True), "lava", LAVA,
          LAVA_GLOW)
    paint(annulus("lava_crust", inner_edge - 0.5, outer_edge + 0.5, CRUST_TOP, 96, CHANNEL_BRIDGES, BRIDGE_WIDTH),
            "cliff", CLIFF)
    bridges = []
    for angle in CHANNEL_BRIDGES:
        a = math.radians(angle)
        bridges.append(bridge(f"channel_bridge_{angle:g}", (math.cos(a) * CHANNEL_RADIUS, math.sin(a) * CHANNEL_RADIUS),
                CHANNEL_WIDTH, a + math.pi / 2))
    paint(P.join(bridges, "channel_bridges"), "stone", STONE)
    # The ruined keep: four corner piers, broken walls between them, taller on the north side.
    parts = []
    for sx in (-1, 1):
        for sy in (-1, 1):
            parts.append(stone_block(f"keep_pier_{sx}_{sy}", (sx * 4.6, sy * 4.6), (1.2, 1.2), 7.5 if sy > 0 else 3.5,
                    jitter=0.1, bevel_width=0.2))
    for name, at, half, height in [("keep_wall_n", (0.0, 4.6), (3.2, 0.7), 5.5), ("keep_wall_w", (-4.6, 1.5), (0.7, 1.8), 3.0),
                                   ("keep_wall_e", (4.6, -1.0), (0.7, 1.6), 2.4)]:
        parts.append(stone_block(name, at, half, height, jitter=0.12, bevel_width=0.18))
    parts.append(stone_block("keep_altar", (0.0, 0.5), (1.4, 0.9), 1.1, jitter=0.05, bevel_width=0.12))
    paint(P.join(parts, "keep"), "stone", STONE)
    flame = P.rock("keep_flame", rng, 0.6, location=(0.0, 0.5, 1.35))
    paint(flame, "coals", COALS, COALS_GLOW)


# --- Courtyard: cracks, forges and the corner landmarks ---------------------------------------------

def build_cracks():
    for index, (points, width) in enumerate(CRACKS):
        paint(ribbon(f"crack_{index}", points, width, LAVA_TOP, 0.15, uvs=True), "lava", LAVA, LAVA_GLOW)
        paint(ribbon(f"crack_crust_{index}", points, width + 1.2, CRUST_TOP, 0.2), "cliff", CLIFF)
    bridges = []
    for index, (crack, segment, t) in enumerate(CRACK_BRIDGES):
        points, width = CRACKS[crack]
        a, b = Vector(points[segment]), Vector(points[segment + 1])
        center = a.lerp(b, t)
        bridges.append(bridge(f"crack_bridge_{index}", (center.x, center.y), width, math.atan2(b.y - a.y, b.x - a.x)))
    paint(P.join(bridges, "crack_bridges"), "stone", STONE)


def build_forges():
    stone, glow, iron = [], [], []
    for index, (x, y, facing) in enumerate(FORGES):
        turn = math.radians(facing)

        def at(dx, dy):
            return (x + dx * math.cos(turn) - dy * math.sin(turn), y + dx * math.sin(turn) + dy * math.cos(turn))
        stone.append(stone_block(f"hearth_{index}", at(0.0, 0.0), (1.8, 1.2), 1.2, yaw=turn, jitter=0.08))
        stone.append(P.drum(f"chimney_{index}", rng, 7.0, 1.1, 0.8, sides=8, levels=3, bulge=0.05, jitter=0.03,
                broken_top=0.6, location=(*at(0.0, 1.8), 0.0)))
        solid_cylinder(at(0.0, 1.8), 1.1, 7.0)
        for k in range(4):
            glow.append(P.rock(f"coal_{index}_{k}", rng, rng.uniform(0.25, 0.4),
                    location=(*at(rng.uniform(-1.0, 1.0), rng.uniform(-0.5, 0.4)), 1.25)))
        iron.append(P.block(f"anvil_{index}", (0.55, 0.25, 0.35), rng, jitter=0.02, bevel_width=0.06,
                location=(*at(2.6, -1.4), 0.35)))
    paint(P.join(stone, "forges"), "stone_dark", STONE_DARK)
    paint(P.join(glow, "forge_coals"), "coals", COALS, COALS_GLOW)
    paint(P.join(iron, "anvils"), "iron", IRON)


def build_landmarks():
    # North-east: a fallen colossus of the forge god, its hammer beside it.
    cx, cy = COLOSSUS
    head = P.rock("colossus_head", rng, 3.0, location=(cx, cy, 1.6), flatten=0.6)
    solid_rock(head)
    plinth = stone_block("colossus_plinth", (cx + 5.0, cy + 6.0), (3.5, 3.5), 2.0, jitter=0.2, bevel_width=0.3)
    handle = stone_block("hammer_handle", (cx - 4.0, cy + 7.5), (5.5, 0.45), 0.9, yaw=0.5, z=0.05, jitter=0.05,
            bevel_width=0.1)
    hammer = stone_block("hammer_head", (cx - 8.5, cy + 5.0), (1.4, 2.2), 2.8, yaw=0.5, bevel_width=0.2)
    paint(P.join([head, plinth, hammer, handle], "colossus"), "stone", STONE)
    # North-west: the prison yard, iron cages and a gallows.
    px, py = PRISON
    bars = []
    for index, (dx, dy) in enumerate([(-2.0, -1.0), (3.0, 2.5), (-5.0, 5.0)]):
        x, y = px + dx, py + dy
        for bx in (-1.0, 1.0):
            for by in (-1.0, 1.0):
                bars.append(P.block(f"cage_{index}_{bx:g}_{by:g}", (0.08, 0.08, 1.1), rng, jitter=0.0, bevel_width=0.0,
                        location=(x + bx, y + by, 1.1)))
        bars.append(P.block(f"cage_top_{index}", (1.1, 1.1, 0.08), rng, jitter=0.0, bevel_width=0.0, location=(x, y, 2.25)))
        solid_box((x, y), (1.1, 1.1), 0.0, 2.3)
    gallows = [P.block("gallows_post", (0.25, 0.25, 2.5), rng, jitter=0.0, bevel_width=0.05, location=(px + 6.0, py - 5.0, 2.5)),
               P.block("gallows_beam", (1.6, 0.2, 0.2), rng, jitter=0.0, bevel_width=0.05, location=(px + 7.0, py - 5.0, 4.8))]
    solid_box((px + 6.0, py - 5.0), (0.25, 0.25), 0.0, 5.0)
    paint(P.join(bars, "cages"), "iron", IRON)
    paint(P.join(gallows, "gallows"), "wood", WOOD)
    # South-east: a broken siege engine, beams thrown about.
    sx, sy = SIEGE_ENGINE
    beams = []
    for k in range(7):
        half = (rng.uniform(1.8, 3.2), 0.25)
        at = (sx + rng.uniform(-3, 3), sy + rng.uniform(-3, 3))
        beams.append(stone_block(f"beam_{k}", at, half, 0.5, yaw=rng.uniform(0, math.pi), z=0.05 + k * 0.15,
                tilt=(0.0, rng.uniform(-0.2, 0.2)), jitter=0.0, bevel_width=0.05))
    beams.append(P.drum("siege_wheel", rng, 0.3, 1.2, 1.2, sides=10, levels=1, bulge=0.0, jitter=0.0, location=(sx + 3.0, sy + 3.0, 0.3)))
    paint(P.join(beams, "siege_engine"), "wood", WOOD)
    # South-west: slag heaps, some still glowing, and bones.
    hx, hy = SLAG_HEAPS
    slag, embers, bones = [], [], []
    for k in range(10):
        angle = rng.uniform(0, math.tau)
        distance = rng.uniform(0.0, 5.0)
        heap = P.rock(f"slag_{k}", rng, rng.uniform(0.9, 2.0), location=(hx + math.cos(angle) * distance, hy + math.sin(angle) * distance, 0.2))
        solid_rock(heap, 0.8)
        slag.append(heap)
    for k in range(6):
        embers.append(P.rock(f"ember_{k}", rng, rng.uniform(0.25, 0.45), location=(hx + rng.uniform(-4, 4), hy + rng.uniform(-4, 4), 0.25)))
    for k in range(8):
        bones.append(P.block(f"bone_{k}", (0.6, 0.08, 0.08), rng, jitter=0.0, bevel_width=0.03,
                location=(hx + 8.0 + rng.uniform(-3, 3), hy + 3.0 + rng.uniform(-3, 3), 0.1), rotation=(0, 0, rng.uniform(0, math.pi))))
    paint(P.join(slag, "slag_heaps"), "cliff", CLIFF)
    paint(P.join(embers, "slag_embers"), "coals", COALS, COALS_GLOW)
    paint(P.join(bones, "bones"), "bone", BONE)
    # Rubble and fallen blocks scattered over the courtyard, away from the start, the exits, the
    # forges, the landmarks and the lava.
    keep_out = ([(x, y, 9.0) for x, y in exit_sites()] + [(x, y, 6.5) for x, y, _ in FORGES]
                + [(*COLOSSUS, 13.0), (*PRISON, 10.0), (*SIEGE_ENGINE, 7.0), (*SLAG_HEAPS, 9.0), (*START, 16.0)])
    rubble = []
    for k in range(60):
        x, y = rng.uniform(-60, 60), rng.uniform(-60, 60)
        half = (rng.uniform(0.4, 1.0), rng.uniform(0.4, 0.9))
        tall = rng.uniform(0.5, 1.2)
        yaw = rng.uniform(0, math.pi)
        tilt = (rng.uniform(-0.3, 0.3), 0.0)
        if (math.hypot(x, y) < INNER_RADIUS + 3.5 or distance_to_lava(x, y) < 2.5
                or any(math.hypot(x - kx, y - ky) < r for kx, ky, r in keep_out)):
            continue
        rubble.append(stone_block(f"rubble_{k}", (x, y), half, tall, yaw=yaw, z=-0.1, tilt=tilt, bevel_width=0.1))
    paint(P.join(rubble, "rubble"), "stone", STONE)


# --- Details: towers, gatehouse, keep and landmarks --------------------------------------------------

def _rubble_ring(name, cx, cy, radius, count, stones, size=(0.35, 0.8)):
    """Blocks fallen around a ruin's foot (no colliders: low enough to step over)."""
    for k in range(count):
        angle = deco.uniform(0.0, math.tau)
        distance = radius + deco.uniform(0.2, 1.6)
        half = deco.uniform(*size)
        stones.append(P.block(f"{name}_fallen_{k}", (half, half * deco.uniform(0.6, 1.0), half * deco.uniform(0.4, 0.7)), deco,
                jitter=0.1, bevel_width=0.08, location=(cx + math.cos(angle) * distance, cy + math.sin(angle) * distance, half * 0.25),
                rotation=(deco.uniform(-0.4, 0.4), deco.uniform(-0.4, 0.4), deco.uniform(0.0, math.pi))))


def _merlons_on_box(name, cx, cy, half, top, stones, size=(0.4, 0.28, 0.4)):
    """Merlons around the top edge of a square block."""
    for side in range(4):
        along_x = side % 2 == 0
        sign = -1.0 if side < 2 else 1.0
        length = half[0] if along_x else half[1]
        count = max(2, int(length * 2.0 / 1.4))
        for k in range(count):
            t = ((k + 0.5) / count - 0.5) * 2.0 * length
            if along_x:
                x, y, yaw = cx + t, cy + sign * (half[1] - size[1]), 0.0
            else:
                x, y, yaw = cx + sign * (half[0] - size[1]), cy + t, math.pi / 2
            stones.append(P.block(f"{name}_merlon_{side}_{k}", size, deco, jitter=0.04, bevel_width=0.05,
                    location=(x, y, top + size[2] - 0.05), rotation=(0.0, 0.0, yaw)))


def _beam(name, a, b, thickness, parts):
    """A squared timber from point a to point b (x, y, z)."""
    a, b = Vector(a), Vector(b)
    middle = (a + b) * 0.5
    direction = (b - a).normalized()
    obj = P.block(name, ((b - a).length * 0.5, thickness, thickness), deco, jitter=0.02, bevel_width=0.03, location=middle)
    obj.rotation_euler = direction.to_track_quat('X', 'Z').to_euler()
    parts.append(obj)
    return obj


def build_details():
    stone, dark, wood, iron, void, banner = [], [], [], [], [], []
    # Corner towers: a darker plinth, a cornice band, slits on the side the camera sees, and fallen
    # stones around their feet.
    for sx in (-1, 1):
        for sy in (-1, 1):
            cx, cy = sx * OUTER_HALF, sy * OUTER_HALF
            height = 8.5 if sy > 0 else 4.0
            r = CORNER_TOWER_RADIUS
            dark.append(P.lathe(f"tower_plinth_{sx}_{sy}", deco, [(0.0, r + 0.55), (0.8, r + 0.45), (1.05, r + 0.04)], 18, 0.01,
                    location=(cx, cy, 0.0)))
            band = height * 0.62
            dark.append(P.lathe(f"tower_band_{sx}_{sy}", deco, [(band, r * 0.94), (band + 0.25, r * 0.94 + 0.22),
                    (band + 0.5, r * 0.94 + 0.22), (band + 0.62, r * 0.93)], 18, 0.01, location=(cx, cy, 0.0)))
            if sy > 0:
                # Slits on the side facing the courtyard and the camera.
                for k, (angle_offset, z) in enumerate([(-0.35, 3.0), (0.35, 3.0), (0.0, 5.6)]):
                    angle = math.atan2(-cy, -cx) + angle_offset
                    at = Vector((cx, cy)) + Vector((math.cos(angle), math.sin(angle))) * (r * 0.92)
                    void.append(P.block(f"tower_slit_{sx}_{sy}_{k}", (0.12, 0.14, 0.55), deco, jitter=0.0, bevel_width=0.0,
                            location=(at.x, at.y, z), rotation=(0.0, 0.0, angle)))
            _rubble_ring(f"tower_{sx}_{sy}", cx, cy, r, 7, stone)
    # The north gatehouse: plinths, merlons and an arch over the gateway.
    west_end, east_end = next((a, b) for s2, a, b in BREACHES if s2 == "north")
    gy = OUTER_HALF - 0.5
    for index, x in enumerate((west_end - 2.2, east_end + 2.2)):
        dark.append(P.block(f"gatehouse_plinth_{index}", (2.95, 2.95, 0.5), deco, jitter=0.05, bevel_width=0.1, location=(x, gy, 0.45)))
        _merlons_on_box(f"gatehouse_{index}", x, gy, (2.6, 2.6), 7.2, stone)
    span = (east_end + 2.2 - 2.6) - (west_end - 2.2 + 2.6)
    radius = span * 0.5
    spring = 7.2 - radius - 0.9
    for k in range(11):
        angle = math.pi * (k + 0.5) / 11
        stone.append(P.block(f"gate_arch_{k}", (radius * math.pi / 22 + 0.02, 1.15, 0.42), deco, jitter=0.02, bevel_width=0.05,
                location=(math.cos(angle) * radius, gy, spring + math.sin(angle) * radius), rotation=(0.0, -(angle + math.pi / 2), 0.0)))
    stone.append(P.block("gate_lintel", (radius + 0.2, 1.2, 0.35), deco, jitter=0.03, bevel_width=0.06, location=(0.0, gy, 7.0)))
    _merlons_on_box("gate_lintel", 0.0, gy, (radius, 1.2), 7.35, stone)
    # The keep: plinths and broken tops on its piers, windows and banners on the north wall, burnt
    # roof beams fallen inside, rubble, and an iron brazier on the altar.
    for sx in (-1, 1):
        for sy in (-1, 1):
            x, y = sx * 4.6, sy * 4.6
            dark.append(P.block(f"keep_plinth_{sx}_{sy}", (1.5, 1.5, 0.35), deco, jitter=0.04, bevel_width=0.08, location=(x, y, 0.3)))
            top = 7.5 if sy > 0 else 3.5
            for k in range(deco.randint(1, 3)):
                tall = deco.uniform(0.3, 0.9)
                stone.append(P.block(f"keep_tooth_{sx}_{sy}_{k}", (deco.uniform(0.3, 0.55), deco.uniform(0.3, 0.55), tall * 0.5), deco,
                        jitter=0.1, bevel_width=0.06, location=(x + deco.uniform(-0.6, 0.6), y + deco.uniform(-0.6, 0.6), top + tall * 0.5 - 0.1),
                        rotation=(deco.uniform(-0.2, 0.2), deco.uniform(-0.2, 0.2), deco.uniform(0.0, math.pi))))
    for index, x in enumerate((-1.6, 1.6)):
        void.append(P.block(f"keep_window_{index}", (0.45, 0.12, 0.85), deco, jitter=0.0, bevel_width=0.02, location=(x, 3.95, 3.3)))
        banner.append(P.block(f"keep_banner_{index}", (0.5, 0.03, 1.15), deco, jitter=0.03, bevel_width=0.0, location=(x, 3.85, 2.2)))
        iron.append(P.block(f"keep_banner_rod_{index}", (0.62, 0.05, 0.05), deco, jitter=0.0, bevel_width=0.01, location=(x, 3.83, 3.4)))
    _beam("keep_beam_0", (-3.4, 3.9, 0.15), (2.6, -2.8, 0.6), 0.22, wood)
    _beam("keep_beam_1", (3.6, 3.6, 3.8), (1.8, -3.0, 0.2), 0.2, wood)
    _beam("keep_beam_2", (-3.0, -3.4, 0.12), (-0.6, -1.2, 0.12), 0.18, wood)
    _rubble_ring("keep", 0.0, 0.5, 2.6, 8, stone, (0.25, 0.5))
    iron.append(P.lathe("keep_brazier", deco, [(1.05, 0.3), (1.2, 0.62), (1.6, 0.82), (1.65, 0.78)], 14, 0.01, location=(0.0, 0.5, 0.0),
            cap_top=False))
    # The fallen colossus: its broken legs still on the plinth, a torso and an arm with its fist on
    # the ground, chunks all around.
    cx, cy = COLOSSUS
    for k, (dx, dy) in enumerate([(4.0, 6.6), (6.2, 5.4)]):
        stone.append(P.drum(f"colossus_leg_{k}", deco, 2.4 + k * 0.9, 0.95, 0.85, sides=10, levels=2, bulge=0.05, jitter=0.03,
                broken_top=0.6, location=(cx + dx, cy + dy, 2.0)))
    torso = P.block("colossus_torso", (2.4, 1.6, 1.3), deco, jitter=0.25, bevel_width=0.3, location=(cx + 1.6, cy + 2.6, 1.0),
            rotation=(0.15, -0.2, 0.7))
    stone.append(torso)
    solid_box((cx + 1.6, cy + 2.6), (2.2, 1.5), 0.7, 2.2)
    arm = P.drum("colossus_arm", deco, 5.0, 0.75, 0.6, sides=10, levels=3, bulge=0.04, jitter=0.03, location=(0.0, 0.0, 0.0))
    arm.rotation_euler = Euler((0.0, math.pi / 2 - 0.08, -0.6))
    arm.location = (cx - 2.0, cy - 2.8, 0.55)
    stone.append(arm)
    fist = P.rock("colossus_fist", deco, 1.1, location=(cx + 2.2, cy - 5.6, 0.7), flatten=0.5)
    stone.append(fist)
    solid_box((cx, cy - 4.2), (2.8, 0.8), -0.6, 1.4)
    _rubble_ring("colossus", cx, cy, 4.0, 10, stone, (0.4, 0.9))
    # The prison yard: more bars on each cage, bones inside, a rope and a platform at the gallows.
    px, py = PRISON
    for index, (dx, dy) in enumerate([(-2.0, -1.0), (3.0, 2.5), (-5.0, 5.0)]):
        x, y = px + dx, py + dy
        for side in range(4):
            for t in (-0.5, 0.0, 0.5):
                bx, by = [(t, -1.0), (1.0, t), (t, 1.0), (-1.0, t)][side]
                iron.append(P.block(f"cage_bar_{index}_{side}_{t:g}", (0.035, 0.035, 1.1), deco, jitter=0.0, bevel_width=0.0,
                        location=(x + bx, y + by, 1.1)))
        iron.append(P.block(f"cage_floor_{index}", (1.1, 1.1, 0.05), deco, jitter=0.0, bevel_width=0.0, location=(x, y, 0.06)))
    # The yard's gate stands between two posts with short stretches of wall.
    gx, gy = px + 1.0, py - 8.6
    for side in (-1, 1):
        post_x = gx + side * 1.75
        stone.append(P.block(f"prison_post_{side}", (0.45, 0.45, 1.65), deco, jitter=0.06, bevel_width=0.08, location=(post_x, gy, 1.65)))
        solid_box((post_x, gy), (0.45, 0.45), 0.0, 3.3)
        stub_x = gx + side * 3.9
        stone.append(P.block(f"prison_wall_{side}", (1.7, 0.35, 0.65), deco, jitter=0.08, bevel_width=0.06, location=(stub_x, gy, 0.65)))
        solid_box((stub_x, gy), (1.7, 0.35), 0.0, 1.3)
    wood.append(P.block("gallows_platform", (1.4, 1.2, 0.35), deco, jitter=0.03, bevel_width=0.04, location=(px + 7.2, py - 5.0, 0.35)))
    iron.append(P.drum("gallows_rope", deco, 1.4, 0.04, 0.04, sides=5, levels=1, bulge=0.0, jitter=0.0, location=(px + 8.3, py - 5.0, 3.4)))
    # The broken siege engine: an A-frame still standing, its throwing arm and a counterweight on the
    # ground, a second wheel lying flat.
    sx_, sy_ = SIEGE_ENGINE
    for side in (-1, 1):
        _beam(f"siege_frame_{side}", (sx_ + 1.0 + side * 1.6, sy_ - 1.0, 0.0), (sx_ + 1.0, sy_ - 1.0 + side * 0.15, 4.2), 0.22, wood)
    _beam("siege_axle", (sx_ + 1.0, sy_ - 2.2, 3.9), (sx_ + 1.0, sy_ + 0.2, 3.9), 0.15, wood)
    _beam("siege_arm", (sx_ - 4.5, sy_ + 2.0, 0.25), (sx_ + 2.8, sy_ + 3.6, 0.9), 0.25, wood)
    iron.append(P.block("siege_counterweight", (0.9, 0.9, 0.7), deco, jitter=0.03, bevel_width=0.06, location=(sx_ - 2.5, sy_ - 3.0, 0.65),
            rotation=(0.0, 0.2, 0.5)))
    wheel = P.drum("siege_wheel_flat", deco, 0.3, 1.2, 1.2, sides=10, levels=1, bulge=0.0, jitter=0.0, location=(sx_ - 3.5, sy_ + 4.5, 0.0))
    wood.append(wheel)
    for name, parts, material, color in [("detail_stone", stone, "stone", STONE), ("detail_dark", dark, "stone_dark", STONE_DARK),
                                         ("detail_wood", wood, "wood", WOOD), ("detail_iron", iron, "iron", IRON),
                                         ("detail_void", void, "void", (0.02, 0.02, 0.02)), ("detail_banner", banner, "banner", (0.35, 0.05, 0.04))]:
        if parts:
            paint(P.join(parts, name), material, color)


# --- Architecture: buttresses, stairs to the wall walk, the keep's dais and doorway ------------------

# Stairs up the inside of the outer wall: side, where along the wall it starts (m) and which way it climbs.
WALL_STAIRS = [("north", -30.0, 1), ("east", 30.0, -1), ("west", 26.0, 1), ("north", 34.0, -1)]
STAIR_STEPS = 12
# Each step's run along the wall (m): 12 steps make a 9 m flight up to the wall walk.
STAIR_RUN = 0.75
STAIR_DEPTH = 1.6


def _wall_frame(side):
    """For a side of the outer wall: (inward unit vector, along unit vector)."""
    inward = -_outward(side)
    along = Vector((-inward.y, inward.x))
    return inward, along


def build_architecture():
    stone, dark, void = [], [], []
    inner_end = OUTER_HALF - CORNER_TOWER_RADIUS - 2.0
    stair_spans = [(side, start, start + direction * STAIR_STEPS * STAIR_RUN) for side, start, direction in WALL_STAIRS]
    # Buttresses on the inside of the outer wall, between the torches.
    for side in SIDES:
        if side == "south":
            continue
        inward, _along = _wall_frame(side)
        along = -inner_end + 15.0
        while along < inner_end:
            clear = (not any(a - 3.0 < along < b + 3.0 for s2, a, b in BREACHES if s2 == side)
                     and not any(s2 == side and min(a, b) - 2.0 < along < max(a, b) + 2.0 for s2, a, b in stair_spans))
            if clear:
                base = Vector(_side_point(side, along)) + inward * (OUTER_THICKNESS * 0.5 + 0.55)
                angle = math.atan2(inward.y, inward.x)
                stone.append(P.block(f"buttress_{side}_{along:g}", (0.6, 0.75, 1.9), deco, jitter=0.06, bevel_width=0.1,
                        location=(base.x, base.y, 1.9), rotation=(0.0, 0.0, angle)))
                slope = base + inward * 0.55
                stone.append(P.block(f"buttress_foot_{side}_{along:g}", (0.55, 0.7, 0.75), deco, jitter=0.05, bevel_width=0.08,
                        location=(slope.x, slope.y, 0.55), rotation=(0.0, -0.35, angle)))
                solid_box((base.x + inward.x * 0.3, base.y + inward.y * 0.3), (1.0, 0.8), angle, 3.8)
            along += 18.0
    # Stairs climbing the inside of the outer wall to its walk.
    for side, start, direction in WALL_STAIRS:
        inward, along_vector = _wall_frame(side)
        face = Vector(_side_point(side, start)) + inward * (OUTER_THICKNESS * 0.5 + STAIR_DEPTH * 0.5)
        top = OUTER_HEIGHT * 0.85
        angle = math.atan2(along_vector.y, along_vector.x)
        for k in range(STAIR_STEPS):
            rise = top * (k + 1) / STAIR_STEPS
            at = face + along_vector * direction * (k + 0.5) * STAIR_RUN
            stone.append(P.block(f"stair_{side}_{start:g}_{k}", (STAIR_RUN * 0.5 + 0.02, STAIR_DEPTH * 0.5, rise * 0.5), deco, jitter=0.03,
                    bevel_width=0.04, location=(at.x, at.y, rise * 0.5), rotation=(0.0, 0.0, angle)))
        middle = face + along_vector * direction * STAIR_STEPS * STAIR_RUN * 0.5
        solid_box((middle.x, middle.y), (STAIR_STEPS * STAIR_RUN * 0.5, STAIR_DEPTH * 0.5), angle, 2.0)
    # The keep: a dais under the altar with a step in front, and an arched doorway in its north wall.
    dark.append(P.block("keep_dais", (2.5, 2.0, 0.18), deco, jitter=0.03, bevel_width=0.06, location=(0.0, 0.6, 0.18)))
    dark.append(P.block("keep_step", (2.7, 0.45, 0.09), deco, jitter=0.02, bevel_width=0.04, location=(0.0, -1.85, 0.09)))
    solid_box((0.0, 0.6), (2.5, 2.0), 0.0, 1.0)
    face_y = 4.6 - 0.7
    void.append(P.block("keep_door", (0.75, 0.1, 1.3), deco, jitter=0.0, bevel_width=0.0, location=(0.0, face_y - 0.02, 1.3)))
    for side in (-1, 1):
        stone.append(P.block(f"keep_jamb_{side}", (0.22, 0.18, 1.2), deco, jitter=0.02, bevel_width=0.03,
                location=(side * 0.97, face_y - 0.1, 1.2)))
    for k in range(7):
        angle = math.pi * (k + 0.5) / 7
        stone.append(P.block(f"keep_door_arch_{k}", (0.22, 0.2, 0.16), deco, jitter=0.01, bevel_width=0.03,
                location=(math.cos(angle) * 0.97, face_y - 0.1, 2.4 + math.sin(angle) * 0.97), rotation=(0.0, -(angle + math.pi / 2), 0.0)))
    for name, parts, material, color in [("architecture_stone", stone, "stone", STONE), ("architecture_dark", dark, "stone_dark", STONE_DARK),
                                         ("architecture_void", void, "void", (0.02, 0.02, 0.02))]:
        if parts:
            paint(P.join(parts, name), material, color)


# --- Scanned rocks and props the game places (Poly Haven, CC0) -------------------------------------

def scan_rock(kind, x, y, size, height=1.0, sink=0.15, tilt=0.25):
    """One scanned rock of kind at (x, y), size metres across, sunk a little into the ground."""
    SCATTER[kind].append([*godot_point(x, y, -sink * size * height), round(deco.uniform(0.0, math.tau), 3),
                          round(deco.uniform(-tilt, tilt), 3), round(deco.uniform(-tilt, tilt), 3), round(size, 3),
                          round(height, 3)])


def prop(model, x, y, yaw, scale=1.0, fire=False, breakable=False):
    """A prop the game places: model is its folder in models/polyhaven/ (or, for a breakable one, a
    kind the game's BreakableManager knows); fire lights it up; breakable ones can be smashed."""
    PROPS.append({"model": model, "at": godot_point(x, y), "yaw": round(yaw, 4), "scale": scale, "fire": fire,
                  "breakable": breakable})


def _clear_of(x, y, keep_out):
    return all(math.hypot(x - kx, y - ky) >= r for kx, ky, r in keep_out)


def build_scatter():
    """Rubble along the foot of the walls, banks of flat rocks along the lava, pebbles over the
    courtyard, boulders by the towers and landmarks, and the props: crates and barrels by the forges,
    an iron gate at the prison yard, burned-out fire pits and fallen tree trunks."""
    rocks = ("rock_07", "rock_07", "rock_09", "boulder_01")
    exits = [(x, y, 5.0) for x, y in exit_sites()]
    # Outer wall, inside foot: stones fallen from it, more of them toward the breaches.
    inner_end = OUTER_HALF - CORNER_TOWER_RADIUS
    for side in SIDES:
        inward = -_outward(side)
        along = -inner_end
        while along < inner_end:
            along += deco.uniform(1.4, 2.8)
            if any(a - 2.0 < along < b + 2.0 for s2, a, b in BREACHES if s2 == side):
                continue
            base = Vector(_side_point(side, along)) + inward * (OUTER_THICKNESS * 0.5 + 0.35)
            for k in range(deco.randint(1, 3)):
                at = base + inward * deco.uniform(0.0, 1.6) + Vector((deco.uniform(-0.6, 0.6), deco.uniform(-0.6, 0.6)))
                if _clear_of(at.x, at.y, exits):
                    scan_rock(deco.choice(rocks), at.x, at.y, deco.uniform(0.5, 1.2) if k else deco.uniform(0.9, 1.8))
    # Inner wall, both feet.
    count = int(math.tau * INNER_RADIUS / 2.2)
    for i in range(count):
        angle = math.tau * (i + deco.uniform(-0.3, 0.3)) / count
        degrees = math.degrees(angle)
        if any(abs((degrees - gate + 180.0) % 360.0 - 180.0) < math.degrees(width / INNER_RADIUS) * 0.5 + 4.0
               for gate, width in INNER_GATES):
            continue
        for side in (-1, 1):
            if deco.random() < 0.55:
                radius = INNER_RADIUS + side * (INNER_THICKNESS * 0.5 + deco.uniform(0.35, 1.3))
                scan_rock(deco.choice(rocks), math.cos(angle) * radius, math.sin(angle) * radius, deco.uniform(0.5, 1.4))
    # Banks of flat, dark rocks along both edges of each lava crack and the keep's channel, clear of
    # the bridges.
    bridge_spots = [(b["center"][0], b["center"][1], BRIDGE_WIDTH * 0.5 + 1.2) for b in BRIDGES]
    for points, width in CRACKS:
        for a, b in zip(points, points[1:]):
            a, b = Vector(a), Vector(b)
            length = (b - a).length
            normal = Vector((-(b - a).y, (b - a).x)) / length
            steps = int(length / 0.9)
            for k in range(steps):
                middle = a.lerp(b, (k + deco.uniform(0.0, 1.0)) / steps)
                for side in (-1, 1):
                    at = middle + normal * side * (width * 0.5 + deco.uniform(0.25, 0.75))
                    if _clear_of(at.x, at.y, bridge_spots) and deco.random() < 0.8:
                        scan_rock(deco.choice(rocks), at.x, at.y, deco.uniform(0.6, 1.3), height=0.8, sink=0.15, tilt=0.15)
    channel_steps = int(math.tau * CHANNEL_RADIUS / 0.9)
    for k in range(channel_steps):
        angle = math.tau * (k + deco.uniform(0.0, 1.0)) / channel_steps
        for side in (-1, 1):
            radius = CHANNEL_RADIUS + side * (CHANNEL_WIDTH * 0.5 + deco.uniform(0.25, 0.7))
            x, y = math.cos(angle) * radius, math.sin(angle) * radius
            if _clear_of(x, y, bridge_spots) and deco.random() < 0.8:
                scan_rock(deco.choice(rocks), x, y, deco.uniform(0.6, 1.2), height=0.8, sink=0.15, tilt=0.15)
    # Pebbles and small stones over the courtyard and the inner yard (walkable, no colliders).
    for k in range(700):
        x, y = deco.uniform(-62.0, 62.0), deco.uniform(-62.0, 62.0)
        if distance_to_lava(x, y) < 0.4 or abs(math.hypot(x, y) - CHANNEL_RADIUS) < CHANNEL_WIDTH * 0.5 + 0.3:
            continue
        scan_rock("pebble", x, y, deco.uniform(0.18, 0.45), sink=0.1, tilt=0.5)
    # Boulders: solid, by the corner towers and the landmarks.
    boulders = [(OUTER_HALF - 9.0, OUTER_HALF - 4.0), (-OUTER_HALF + 8.0, OUTER_HALF - 9.0), (OUTER_HALF - 7.5, -OUTER_HALF + 9.5),
                (-OUTER_HALF + 9.0, -OUTER_HALF + 6.0), (COLOSSUS[0] - 6.0, COLOSSUS[1] - 4.0), (SLAG_HEAPS[0] + 7.0, SLAG_HEAPS[1] - 3.0),
                (SIEGE_ENGINE[0] - 6.5, SIEGE_ENGINE[1] + 3.0), (PRISON[0] + 8.0, PRISON[1] - 8.0), (-22.0, 12.0), (24.0, 14.0)]
    for x, y in boulders:
        size = deco.uniform(1.6, 2.6)
        scan_rock("boulder_01", x, y, size, height=0.75, sink=0.12, tilt=0.12)
        solid_cylinder((x, y), size * 0.38, size * 0.6)
    # Props.
    for index, (x, y, _facing) in enumerate(FORGES):
        prop("wooden_crate_01", x + 3.2, y - 0.6, deco.uniform(0.0, math.tau), breakable=True)
        prop("wooden_crate_01", x + 3.4, y + 0.5, deco.uniform(0.0, math.tau), breakable=True)
        if index % 2 == 0:
            prop("wooden_barrels_01", x - 3.6, y - 1.0, deco.uniform(0.0, math.tau), 0.8, breakable=True)
    prop("large_iron_gate", PRISON[0] + 1.0, PRISON[1] - 8.6, 0.0)
    for x, y in [(START[0] + 7.0, START[1] + 3.0), (SLAG_HEAPS[0] + 9.0, SLAG_HEAPS[1] + 8.0), (-12.0, -26.0)]:
        prop("stone_fire_pit", x, y, deco.uniform(0.0, math.tau), fire=True)
        fire_light("pit", (x, y, 1.2), 200.0, (1.0, 0.5, 0.2))
    for x, y, yaw in [(SIEGE_ENGINE[0] - 3.0, SIEGE_ENGINE[1] - 6.0, 0.4), (COLOSSUS[0] + 2.0, COLOSSUS[1] - 9.0, 2.2),
                      (-50.0, 12.0, 1.1), (30.0, 52.0, 2.8)]:
        prop("dead_tree_trunk", x, y, yaw)


# --- Zones: the courtyard filled in four ways ----------------------------------------------------
# South: the camp of a fallen army around the start. West: a graveyard. East: a quarter of ruined
# smithies. North: a battlefield's wreckage. Bones and broken weapons lie everywhere. Big pieces are
# solid; small ones (gravestones, spears, bones) aren't. The game also gets where smoke rises and
# embers glow (SMOKES, EMBERS).
ZONE_PARTS = {}
ZONE_TAKEN = []
SMOKES = []
EMBERS = []
CANVAS = (0.42, 0.36, 0.28)


def zpart(material, obj):
    ZONE_PARTS.setdefault(material, []).append(obj)
    return obj


def local(x, y, yaw, dx, dy):
    """(dx, dy) in a prop's own frame, turned by yaw and moved to (x, y)."""
    c, s = math.cos(yaw), math.sin(yaw)
    return (x + dx * c - dy * s, y + dx * s + dy * c)


def zblock(material, name, half, x, y, z, yaw=0.0, tilt=(0.0, 0.0), jitter=0.015, bevel=0.025):
    return zpart(material, P.block(name, half, zone, jitter=jitter, bevel_width=bevel, location=(x, y, z),
                                   rotation=(tilt[0], tilt[1], yaw)))


def zlathe(material, name, profile, x, y, z, rotation=(0.0, 0.0, 0.0), sides=10, jitter=0.02):
    obj = P.lathe(name, zone, profile, sides, jitter, location=(x, y, z))
    obj.rotation_euler = Euler(rotation)
    return zpart(material, obj)


def place_zone(x, y, radius):
    """True (and the spot is taken) if a prop of radius fits at (x, y)."""
    if not _free_spot(x, y, radius, ZONE_TAKEN):
        return False
    ZONE_TAKEN.append((x, y, radius))
    return True


def tent_prism(name, length, half_width, height, x, y, yaw, sag=0.08):
    """A tent's canvas: two slopes over a sagging ridge, closed at the back, open at the front, with a
    dark way in just inside."""
    bm = bmesh.new()
    front, back = length * 0.5, -length * 0.5
    ridge = [bm.verts.new((front, 0.0, height)), bm.verts.new((0.0, 0.0, height - sag)), bm.verts.new((back, 0.0, height))]
    left = [bm.verts.new((front, half_width, 0.0)), bm.verts.new((0.0, half_width * 1.04, 0.0)), bm.verts.new((back, half_width, 0.0))]
    right = [bm.verts.new((front, -half_width, 0.0)), bm.verts.new((0.0, -half_width * 1.04, 0.0)), bm.verts.new((back, -half_width, 0.0))]
    for k in range(2):
        bm.faces.new((ridge[k], ridge[k + 1], left[k + 1], left[k]))
        bm.faces.new((ridge[k + 1], ridge[k], right[k], right[k + 1]))
    bm.faces.new((ridge[2], right[2], left[2]))
    obj = P.mesh_object(name, bm)
    obj.location = (x, y, 0.0)
    obj.rotation_euler = Euler((0.0, 0.0, yaw))
    zpart("canvas", obj)
    door = bmesh.new()
    inset = front - 0.12
    corners = [door.verts.new((inset, -half_width * 0.8, 0.01)), door.verts.new((inset, half_width * 0.8, 0.01)),
               door.verts.new((inset, 0.0, height * 0.85))]
    door.faces.new(corners)
    hole = P.mesh_object(name + "_door", door)
    hole.location = (x, y, 0.0)
    hole.rotation_euler = Euler((0.0, 0.0, yaw))
    zpart("void", hole)


def tent(x, y, yaw, collapsed=False, scale=1.0):
    """A soldier's tent: canvas over a ridge pole, or fallen in on its poles."""
    length, half_width, height = 2.8 * scale, 1.1 * scale, 1.6 * scale
    if collapsed:
        # Fallen in: the canvas sags low between the ends, its poles lying across it.
        tent_prism("tent_down", length, half_width * 1.25, height * 0.32, x, y, yaw, sag=0.18)
        for end in (-1, 1):
            px, py = local(x, y, yaw, end * length * 0.5, 0.0)
            zblock("wood", "tent_pole", (0.04, 0.04, height * 0.5), px, py, height * 0.35, yaw, (1.1, 0.0))
    else:
        tent_prism("tent", length, half_width, height, x, y, yaw)
        zblock("wood", "tent_ridge", (length * 0.5 + 0.12, 0.04, 0.04), x, y, height + 0.02, yaw)
        for end in (-1, 1):
            px, py = local(x, y, yaw, end * length * 0.5, 0.0)
            zblock("wood", "tent_pole", (0.04, 0.04, height * 0.5), px, py, height * 0.5, yaw)
    solid_box((x, y), (length * 0.5, half_width), yaw, height)


def wagon(x, y, yaw, broken=False):
    """A supply wagon: a plank bed with low sides on four wheels, its shafts on the ground."""
    tilt = (0.22, 0.0) if broken else (0.0, 0.0)
    zblock("wood", "wagon_bed", (1.2, 0.55, 0.07), x, y, 0.78 - (0.15 if broken else 0.0), yaw, tilt)
    for side_sign in (-1, 1):
        cx, cy = local(x, y, yaw, 0.0, side_sign * 0.55)
        zblock("wood", "wagon_side", (1.2, 0.03, 0.17), cx, cy, 0.98 - (0.15 if broken else 0.0), yaw, tilt)
    for wx in (-0.75, 0.75):
        for wy in (-1, 1):
            if broken and wx > 0 and wy > 0:
                lx, ly = local(x, y, yaw, 1.6, 1.1)
                zlathe("wood", "wagon_wheel_off", [(0.0, 0.42), (0.07, 0.42)], lx, ly, 0.0, (0.0, 0.0, 0.0), 14, 0.0)
                continue
            cx, cy = local(x, y, yaw, wx, wy * 0.66)
            zlathe("wood", "wagon_wheel", [(-0.04, 0.42), (0.04, 0.42)], cx, cy, 0.42, (math.pi * 0.5, 0.0, yaw), 14, 0.0)
    for side_sign in (-1, 1):
        cx, cy = local(x, y, yaw, 2.0, side_sign * 0.3)
        zblock("wood", "wagon_shaft", (0.85, 0.03, 0.03), cx, cy, 0.2, yaw, (0.0, 0.22))
    solid_box((x, y), (1.3, 0.72), yaw, 1.3)


def weapon_rack(x, y, yaw):
    for end in (-1, 1):
        px, py = local(x, y, yaw, end * 0.7, 0.0)
        zblock("wood", "rack_post", (0.045, 0.045, 0.6), px, py, 0.6, yaw)
    zblock("wood", "rack_bar", (0.78, 0.04, 0.04), x, y, 1.12, yaw)
    for k in range(5):
        if zone.random() < 0.25:
            continue
        px, py = local(x, y, yaw, -0.5 + k * 0.25, 0.18)
        zblock("wood", "rack_spear", (0.018, 0.018, 0.95), px, py, 0.95, yaw, (0.2, 0.0))
        tx, ty = local(x, y, yaw, -0.5 + k * 0.25, -0.18)
        zblock("iron", "rack_tip", (0.03, 0.01, 0.09), tx, ty, 1.95, yaw, (0.2, 0.0))


def stake_wall(x, y, yaw, length):
    """A row of crossed, sharpened stakes on a log (cheval de frise)."""
    zblock("wood", "stakes_log", (length * 0.5, 0.08, 0.08), x, y, 0.32, yaw)
    count = int(length / 0.5)
    for k in range(count + 1):
        px, py = local(x, y, yaw, -length * 0.5 + k * length / count, 0.0)
        for sign in (-1, 1):
            zblock("wood", "stake", (0.032, 0.032, 0.62), px, py, 0.34, yaw, (sign * 0.62, 0.0))
    solid_box((x, y), (length * 0.5, 0.45), yaw, 1.0)


def banner(x, y, yaw, torn=False):
    zblock("wood", "banner_pole", (0.035, 0.035, 1.65), x, y, 1.65, yaw)
    zblock("wood", "banner_bar", (0.36, 0.02, 0.02), x, y, 3.05, yaw)
    drop = 0.35 if torn else 0.6
    cx, cy = local(x, y, yaw, 0.0, 0.03)
    zblock("banner", "banner_cloth", (0.32, 0.012, drop), cx, cy, 3.05 - drop, yaw, (0.0, zone.uniform(-0.06, 0.06)))


def campfire(x, y):
    prop("stone_fire_pit", x, y, zone.uniform(0.0, math.tau), fire=True)
    fire_light("pit", (x, y, 1.2), 200.0, (1.0, 0.5, 0.2))
    for k in range(2):
        angle = zone.uniform(0.0, math.tau)
        lx, ly = x + math.cos(angle) * 1.6, y + math.sin(angle) * 1.6
        zblock("wood", "fire_log", (0.6, 0.13, 0.13), lx, ly, 0.13, angle + math.pi * 0.5)
    for k in range(2):
        angle = zone.uniform(0.0, math.tau)
        bx, by = x + math.cos(angle) * 2.3, y + math.sin(angle) * 2.3
        zblock("canvas", "bedroll", (0.55, 0.22, 0.06), bx, by, 0.06, angle + math.pi * 0.5)


def tombstone(x, y, yaw, size=1.6):
    """A grave: a slab, a cross or a broken stone, over a low mound. Chunky, so it reads from above."""
    kind = zone.random()
    tilt = (zone.uniform(-0.14, 0.14), zone.uniform(-0.1, 0.1))
    material = "stone" if zone.random() < 0.7 else "stone_dark"
    k = size
    if kind < 0.5:
        zblock(material, "grave_slab", (0.26 * k, 0.08 * k, 0.34 * k), x, y, 0.3 * k, yaw, tilt, 0.02, 0.03)
        zblock(material, "grave_top", (0.19 * k, 0.08 * k, 0.06 * k), x, y, 0.68 * k, yaw, tilt, 0.01, 0.03)
    elif kind < 0.8:
        zblock(material, "grave_cross", (0.07 * k, 0.07 * k, 0.48 * k), x, y, 0.45 * k, yaw, tilt)
        zblock(material, "grave_arm", (0.25 * k, 0.07 * k, 0.07 * k), x, y, 0.68 * k, yaw, tilt)
    else:
        zblock(material, "grave_broken", (0.26 * k, 0.08 * k, 0.14 * k), x, y, 0.12 * k, yaw, tilt)
        bx, by = local(x, y, yaw, 0.15 * k, 0.45 * k)
        zblock(material, "grave_piece", (0.24 * k, 0.08 * k, 0.08 * k), bx, by, 0.06 * k, yaw + 0.4, (0.0, 1.4))
    mx, my = local(x, y, yaw, 0.0, -0.75 * k)
    zblock("ground", "grave_mound", (0.34 * k, 0.6 * k, 0.08), mx, my, 0.03, yaw, (0.0, 0.0), 0.04, 0.06)


def crypt(x, y, yaw):
    """A small mausoleum: a stone house under a pitched roof, its door dark."""
    zblock("stone", "crypt_body", (1.7, 2.1, 1.3), x, y, 1.3, yaw, (0.0, 0.0), 0.03, 0.06)
    for side_sign in (-1, 1):
        rx, ry = local(x, y, yaw, side_sign * 0.95, 0.0)
        zblock("stone_dark", "crypt_roof", (1.12, 2.3, 0.09), rx, ry, 2.95, yaw, (0.0, side_sign * 0.5))
    dx, dy = local(x, y, yaw, 0.0, -2.12)
    zblock("void", "crypt_door", (0.5, 0.03, 0.85), dx, dy, 0.85, yaw, (0.0, 0.0), 0.0, 0.0)
    for side_sign in (-1, 1):
        cx, cy = local(x, y, yaw, side_sign * 0.72, -2.2)
        zblock("stone_dark", "crypt_column", (0.13, 0.13, 1.15), cx, cy, 1.15, yaw)
    sx, sy = local(x, y, yaw, 0.0, -2.6)
    zblock("stone_dark", "crypt_step", (0.85, 0.32, 0.08), sx, sy, 0.08, yaw)
    solid_box((x, y), (1.75, 2.15), yaw, 3.2)


def open_grave(x, y, yaw):
    zblock("void", "grave_pit", (0.42, 0.92, 0.006), x, y, 0.008, yaw, (0.0, 0.0), 0.0, 0.0)
    mx, my = local(x, y, yaw, 1.0, 0.0)
    zblock("ground", "grave_dirt", (0.45, 0.8, 0.2), mx, my, 0.08, yaw, (0.0, 0.0), 0.08, 0.12)
    lx, ly = local(x, y, yaw, -0.75, 0.1)
    zblock("wood", "coffin_lid", (0.28, 0.9, 0.03), lx, ly, 0.35, yaw, (0.0, -1.15))


def fence(x0, y0, x1, y1):
    """Iron railings between two stone posts (solid)."""
    length = math.hypot(x1 - x0, y1 - y0)
    yaw = math.atan2(y1 - y0, x1 - x0)
    cx, cy = (x0 + x1) * 0.5, (y0 + y1) * 0.5
    for px, py in ((x0, y0), (x1, y1)):
        zblock("stone_dark", "fence_post", (0.1, 0.1, 0.55), px, py, 0.55, yaw)
    for z in (0.28, 0.88):
        zblock("iron", "fence_rail", (length * 0.5, 0.02, 0.02), cx, cy, z, yaw, (0.0, 0.0), 0.0, 0.005)
    count = int(length / 0.22)
    for k in range(1, count):
        bx, by = x0 + (x1 - x0) * k / count, y0 + (y1 - y0) * k / count
        zblock("iron", "fence_bar", (0.014, 0.014, 0.52), bx, by, 0.5, yaw, (zone.uniform(-0.05, 0.05), 0.0), 0.0, 0.004)
    solid_box((cx, cy), (length * 0.5, 0.12), yaw, 1.0)


def dead_tree(x, y, size=1.0):
    trunk = [(0.0, 0.26 * size), (0.4 * size, 0.2 * size), (1.5 * size, 0.14 * size), (2.8 * size, 0.08 * size), (3.4 * size, 0.03 * size)]
    zlathe("wood", "tree_trunk", trunk, x, y, -0.05, (zone.uniform(-0.05, 0.05), zone.uniform(-0.05, 0.05), 0.0), 9, 0.08)
    for k in range(zone.randint(3, 5)):
        height = zone.uniform(1.4, 2.9) * size
        angle = zone.uniform(0.0, math.tau)
        lean = zone.uniform(0.7, 1.2)
        length = zone.uniform(0.9, 1.6) * size
        zlathe("wood", "tree_branch", [(0.0, 0.07 * size), (length, 0.015)], x, y, height,
               (math.cos(angle) * lean, math.sin(angle) * lean, 0.0), 6, 0.05)
    solid_cylinder((x, y), 0.3 * size, 3.0 * size)


def candles(x, y):
    for k in range(zone.randint(3, 6)):
        cx, cy = x + zone.uniform(-0.35, 0.35), y + zone.uniform(-0.35, 0.35)
        height = zone.uniform(0.08, 0.22)
        zlathe("bone", "candle", [(0.0, 0.028), (height, 0.026)], cx, cy, 0.0, (0.0, 0.0, 0.0), 8, 0.0)
        zblock("coals", "candle_flame", (0.014, 0.014, 0.025), cx, cy, height + 0.03, 0.0, (0.0, 0.0), 0.0, 0.004)


def bone_pile(x, y, count=8):
    for k in range(count):
        bx, by = x + zone.uniform(-0.6, 0.6), y + zone.uniform(-0.6, 0.6)
        zblock("bone", "bone", (zone.uniform(0.07, 0.16), 0.018, 0.018), bx, by, 0.02, zone.uniform(0.0, math.tau),
               (zone.uniform(-0.3, 0.3), 0.0), 0.005, 0.008)
    zpart("bone", P.rock("skull", zone, 0.11, location=(x + zone.uniform(-0.3, 0.3), y + zone.uniform(-0.3, 0.3), 0.07), flatten=0.0))


def house_ruin(x, y, yaw, width, depth):
    """A smithy's ruin: a flagstone floor inside broken walls, a doorway, a fallen beam and rubble."""
    zblock("flagstone", "house_floor", (width * 0.5, depth * 0.5, 0.02), x, y, 0.02, yaw, (0.0, 0.0), 0.0, 0.01)
    door_side = zone.randint(0, 3)
    for side in range(4):
        along = width if side % 2 == 0 else depth
        offset = (depth if side % 2 == 0 else width) * 0.5
        normal = [(0, -1), (1, 0), (0, 1), (-1, 0)][side]
        wall_yaw = yaw + (0.0 if side % 2 == 0 else math.pi * 0.5)
        pieces = [(-along * 0.5, along * 0.5)]
        if side == door_side:
            pieces = [(-along * 0.5, -0.75), (0.75, along * 0.5)]
        elif zone.random() < 0.35:
            cut = zone.uniform(-along * 0.25, along * 0.25)
            pieces = [(-along * 0.5, cut - 0.8)]
        for a, b in pieces:
            if b - a < 0.6:
                continue
            middle = (a + b) * 0.5
            height = zone.uniform(1.1, 3.0)
            dx, dy = (middle, normal[1] * offset) if side % 2 == 0 else (normal[0] * offset, middle)
            wx, wy = local(x, y, yaw, dx, dy)
            zblock("stone", "house_wall", ((b - a) * 0.5, 0.18, height * 0.5), wx, wy, height * 0.5, wall_yaw,
                   (0.0, 0.0), 0.05, 0.06)
            solid_box((wx, wy), ((b - a) * 0.5, 0.2), wall_yaw, height)
    bx, by = local(x, y, yaw, zone.uniform(-0.5, 0.5), zone.uniform(-0.5, 0.5))
    zblock("wood", "house_beam", (width * 0.42, 0.1, 0.1), bx, by, 0.25, yaw + zone.uniform(-0.6, 0.6), (0.0, 0.18))
    for k in range(4):
        rx, ry = local(x, y, yaw, zone.uniform(-width * 0.35, width * 0.35), zone.uniform(-depth * 0.35, depth * 0.35))
        zblock("stone", "house_rubble", (zone.uniform(0.15, 0.3), zone.uniform(0.12, 0.25), zone.uniform(0.08, 0.16)), rx, ry, 0.1,
               zone.uniform(0.0, math.tau), (zone.uniform(-0.3, 0.3), 0.0), 0.04, 0.04)


def anvil(x, y, yaw):
    zlathe("wood", "anvil_stump", [(0.0, 0.27), (0.5, 0.24)], x, y, 0.0, (0.0, 0.0, 0.0), 10, 0.04)
    zblock("iron", "anvil_base", (0.12, 0.09, 0.05), x, y, 0.55, yaw)
    zblock("iron", "anvil_body", (0.26, 0.1, 0.07), x, y, 0.66, yaw)
    hx, hy = local(x, y, yaw, 0.34, 0.0)
    zblock("iron", "anvil_horn", (0.1, 0.05, 0.045), hx, hy, 0.67, yaw)


def chimney(x, y):
    zblock("stone", "chimney", (0.55, 0.55, 2.6), x, y, 2.6, 0.0, (0.0, 0.0), 0.04, 0.05)
    zblock("stone_dark", "chimney_cap", (0.62, 0.62, 0.08), x, y, 5.25, 0.0)
    solid_box((x, y), (0.55, 0.55), 0.0, 5.3)
    SMOKES.append(godot_point(x, y, 5.5))


def rails(x0, y0, x1, y1):
    length = math.hypot(x1 - x0, y1 - y0)
    yaw = math.atan2(y1 - y0, x1 - x0)
    cx, cy = (x0 + x1) * 0.5, (y0 + y1) * 0.5
    for side_sign in (-1, 1):
        rx, ry = local(cx, cy, yaw, 0.0, side_sign * 0.45)
        zblock("iron", "rail", (length * 0.5, 0.03, 0.025), rx, ry, 0.06, yaw, (0.0, 0.0), 0.0, 0.006)
    count = int(length / 0.7)
    for k in range(count + 1):
        sx, sy = x0 + (x1 - x0) * k / count, y0 + (y1 - y0) * k / count
        zblock("wood", "sleeper", (0.1, 0.62, 0.035), sx, sy, 0.03, yaw + zone.uniform(-0.05, 0.05), (0.0, 0.0), 0.01, 0.01)
    return yaw


def ore_cart(x, y, yaw):
    zblock("iron", "cart_box", (0.55, 0.4, 0.28), x, y, 0.56, yaw, (0.0, 0.0), 0.01, 0.03)
    for dx in (-0.33, 0.33):
        for side_sign in (-1, 1):
            wx, wy = local(x, y, yaw, dx, side_sign * 0.45)
            zlathe("iron", "cart_wheel", [(-0.03, 0.15), (0.03, 0.15)], wx, wy, 0.15, (math.pi * 0.5, 0.0, yaw), 10, 0.0)
    for k in range(3):
        ox, oy = local(x, y, yaw, zone.uniform(-0.3, 0.3), zone.uniform(-0.2, 0.2))
        zpart("cliff", P.rock("ore", zone, zone.uniform(0.18, 0.28), location=(ox, oy, 0.86)))
    solid_box((x, y), (0.62, 0.5), yaw, 0.9)


def scaffold(x, y, yaw):
    for dx in (-1.0, 1.0):
        for dy in (-0.5, 0.5):
            px, py = local(x, y, yaw, dx, dy)
            zblock("wood", "scaffold_pole", (0.05, 0.05, 1.7), px, py, 1.7, yaw)
    zblock("wood", "scaffold_deck", (1.1, 0.55, 0.03), x, y, 1.75, yaw, (0.0, 0.05))
    for dy in (-0.5, 0.5):
        bx, by = local(x, y, yaw, 0.0, dy)
        zblock("wood", "scaffold_brace", (1.05, 0.03, 0.03), bx, by, 0.9, yaw, (0.0, 0.7))
    solid_box((x, y), (1.05, 0.55), yaw, 3.4)


def trench(points):
    """A trench: a dark, trodden strip between banks of heaped earth, shored up with stakes."""
    for a, b in zip(points, points[1:]):
        a, b = Vector(a), Vector(b)
        length = (b - a).length
        yaw = math.atan2(b.y - a.y, b.x - a.x)
        middle = (a + b) * 0.5
        zblock("cliff", "trench_floor", (length * 0.5 + 0.3, 0.75, 0.006), middle.x, middle.y, 0.006, yaw, (0.0, 0.0), 0.0, 0.0)
        for side_sign in (-1, 1):
            for k in range(int(length / 1.1) + 1):
                t = (k + zone.uniform(0.0, 0.6)) / (int(length / 1.1) + 1)
                px, py = a.lerp(b, t)
                ox, oy = local(px, py, yaw, 0.0, side_sign * zone.uniform(1.05, 1.35))
                zpart("ground", P.rock("trench_bank", zone, zone.uniform(0.8, 1.3), location=(ox, oy, -0.05), flatten=0.8))
                if zone.random() < 0.5:
                    sx, sy = local(px, py, yaw, 0.0, side_sign * 0.78)
                    zblock("wood", "trench_stake", (0.03, 0.03, 0.4), sx, sy, 0.3, yaw, (-side_sign * 0.25, 0.0))


def spike_row(x0, y0, x1, y1):
    length = math.hypot(x1 - x0, y1 - y0)
    yaw = math.atan2(y1 - y0, x1 - x0)
    cx, cy = (x0 + x1) * 0.5, (y0 + y1) * 0.5
    zblock("wood", "spike_log", (length * 0.5, 0.07, 0.07), cx, cy, 0.08, yaw)
    count = int(length / 0.45)
    for k in range(count + 1):
        sx, sy = x0 + (x1 - x0) * k / count, y0 + (y1 - y0) * k / count
        if zone.random() < 0.15:
            continue
        zblock("wood", "spike", (0.035, 0.035, 0.6), sx, sy, 0.38, yaw, (0.7 + zone.uniform(-0.15, 0.15), 0.0))
    solid_box((cx, cy), (length * 0.5, 0.45), yaw, 1.0)


def crater(x, y, radius):
    """A blast crater: scorched rock inside a lip of thrown-up earth, embers still glowing."""
    zlathe("cliff", "crater_floor", [(0.0, radius), (0.006, radius * 0.97)], x, y, 0.004, (0.0, 0.0, 0.0), 14, 0.12)
    count = int(radius * 5)
    for k in range(count):
        angle = math.tau * (k + zone.uniform(0.0, 0.5)) / count
        rx, ry = x + math.cos(angle) * radius, y + math.sin(angle) * radius
        zpart("ground", P.rock("crater_lip", zone, zone.uniform(0.6, 1.1), location=(rx, ry, -0.05), flatten=0.85))
    for k in range(zone.randint(4, 8)):
        angle, distance = zone.uniform(0.0, math.tau), zone.uniform(0.0, radius * 0.7)
        ex, ey = x + math.cos(angle) * distance, y + math.sin(angle) * distance
        zpart("coals", P.rock("crater_ember", zone, zone.uniform(0.08, 0.2), location=(ex, ey, 0.02), flatten=0.6))
    EMBERS.append(godot_point(x, y, 0.1) + [round(radius, 2)])


def giant_skeleton(x, y, yaw):
    """The bones of a fallen giant: skull, spine, ribs rising from it, arm and leg bones."""
    length = 7.0
    for k in range(14):
        vx, vy = local(x, y, yaw, -length * 0.5 + k * 0.5, 0.0)
        zblock("bone", "giant_vertebra", (0.18, 0.2, 0.14), vx, vy, 0.16, yaw, (0.0, 0.0), 0.03, 0.04)
    sx, sy = local(x, y, yaw, length * 0.5 + 0.8, 0.1)
    zpart("bone", P.rock("giant_skull", zone, 1.5, location=(sx, sy, 0.55), flatten=0.25))
    jx, jy = local(x, y, yaw, length * 0.5 + 1.3, -0.5)
    zblock("bone", "giant_jaw", (0.55, 0.25, 0.12), jx, jy, 0.14, yaw + 0.5)
    for k in range(7):
        along = length * 0.5 - 0.6 - k * 0.55
        for side_sign in (-1, 1):
            for segment in range(5):
                t0, t1 = segment / 5.0 * 1.9, (segment + 1) / 5.0 * 1.9
                rib_y = lambda t: side_sign * (0.25 + math.sin(t) * 1.25)
                rib_z = lambda t: 0.2 + (1.0 - math.cos(t)) * 0.8
                mx, my = local(x, y, yaw, along, (rib_y(t0) + rib_y(t1)) * 0.5)
                pitch = math.atan2(rib_z(t1) - rib_z(t0), abs(rib_y(t1) - rib_y(t0)))
                zblock("bone", "giant_rib", (0.07, 0.17, 0.07), mx, my, (rib_z(t0) + rib_z(t1)) * 0.5, yaw,
                       (side_sign * pitch, 0.0), 0.01, 0.02)
    for limb, dx, dy, half in [("arm", 1.2, 2.4, 1.3), ("arm", 0.8, -2.6, 1.2), ("leg", -length * 0.5 - 1.0, 1.0, 1.6),
                               ("leg", -length * 0.5 - 1.4, -0.8, 1.7)]:
        lx, ly = local(x, y, yaw, dx, dy)
        zblock("bone", f"giant_{limb}", (half, 0.16, 0.14), lx, ly, 0.14, yaw + zone.uniform(-0.5, 0.5))
    solid_box(local(x, y, yaw, 0.6, 0.0), (length * 0.5 + 0.4, 1.7), yaw, 1.8)
    solid_cylinder(local(x, y, yaw, length * 0.5 + 0.8, 0.1), 0.9, 1.2)


def supplies(x, y):
    """A camp's stores: sacks heaped by a couple of crates."""
    yaw = zone.uniform(0.0, math.tau)
    for k in range(zone.randint(3, 6)):
        sx, sy = local(x, y, yaw, zone.uniform(-0.7, 0.7), zone.uniform(-0.5, 0.5))
        zpart("canvas", P.rock("sack", zone, zone.uniform(0.45, 0.65), location=(sx, sy, 0.12), flatten=0.4))
    for k in range(zone.randint(1, 2)):
        cx, cy = local(x, y, yaw, zone.uniform(-0.5, 0.5), zone.uniform(0.6, 0.9))
        zblock("wood", "store_crate", (0.32, 0.32, 0.3), cx, cy, 0.3 + k * 0.6, yaw + zone.uniform(-0.3, 0.3))


def siege_wreck(x, y):
    """A wrecked war machine: a wheel lying flat, splintered beams and planks."""
    yaw = zone.uniform(0.0, math.tau)
    zlathe("wood", "wreck_wheel", [(0.0, 0.9), (0.14, 0.88)], x, y, 0.0, (0.08, 0.05, 0.0), 16, 0.02)
    zlathe("iron", "wreck_hub", [(0.0, 0.18), (0.2, 0.15)], x, y, 0.1, (0.08, 0.05, 0.0), 8, 0.0)
    bx, by = local(x, y, yaw, 1.6, 0.4)
    zblock("wood", "wreck_beam", (1.8, 0.16, 0.16), bx, by, 0.22, yaw, (0.0, 0.12))
    for k in range(4):
        px, py = local(x, y, yaw, zone.uniform(-1.5, 2.5), zone.uniform(-1.4, 1.4))
        zblock("wood", "wreck_plank", (zone.uniform(0.5, 1.0), 0.12, 0.03), px, py, 0.04, zone.uniform(0.0, math.tau),
               (zone.uniform(-0.2, 0.2), 0.0))
    solid_box((bx, by), (1.8, 0.3), yaw, 0.6)


def spear(x, y):
    tilt = (zone.uniform(-0.45, 0.45), zone.uniform(-0.45, 0.45))
    zblock("wood", "spear_shaft", (0.022, 0.022, 0.95), x, y, 0.75, zone.uniform(0.0, math.tau), tilt, 0.0, 0.006)


def weapon_debris(x, y):
    """A sword or a shield lying on the ground."""
    yaw = zone.uniform(0.0, math.tau)
    if zone.random() < 0.55:
        zblock("iron", "lost_blade", (0.42, 0.03, 0.006), x, y, 0.012, yaw, (0.0, 0.0), 0.0, 0.004)
        gx, gy = local(x, y, yaw, -0.44, 0.0)
        zblock("iron", "lost_guard", (0.025, 0.11, 0.015), gx, gy, 0.02, yaw)
        hx, hy = local(x, y, yaw, -0.55, 0.0)
        zblock("wood", "lost_grip", (0.09, 0.018, 0.018), hx, hy, 0.02, yaw)
    else:
        zlathe("wood", "lost_shield", [(0.0, 0.34), (0.035, 0.32)], x, y, 0.0,
               (zone.uniform(-0.15, 0.15), zone.uniform(-0.15, 0.15), 0.0), 12, 0.03)
        zlathe("iron", "lost_boss", [(0.0, 0.08), (0.06, 0.05)], x, y, 0.035, (0.0, 0.0, 0.0), 8, 0.0)


def scatter_zone(cx, cy, half_x, half_y, count, radius, build, tries=8):
    """count props built by build(x, y) at free spots within a box around (cx, cy)."""
    placed = 0
    for k in range(count):
        for attempt in range(tries):
            x, y = cx + zone.uniform(-half_x, half_x), cy + zone.uniform(-half_y, half_y)
            if place_zone(x, y, radius):
                build(x, y)
                placed += 1
                break
    return placed


def build_zones():
    start_clear = [(START[0], START[1], 9.0)]
    ZONE_TAKEN.extend([(x, y, r) for x, y, r in start_clear])
    ZONE_TAKEN.extend([(x, y, 7.0) for x, y, _ in FORGES])
    # A · The camp of a fallen army, south, around the start.
    for x, y, yaw, collapsed in [(-20.0, -51.0, 0.3, False), (-14.0, -57.5, -0.2, True), (-20.5, -42.0, 1.4, False),
                                 (13.0, -53.0, -0.4, False), (18.5, -58.0, 0.1, False), (16.0, -46.0, 1.7, True),
                                 (-9.0, -59.5, 0.05, False), (8.0, -60.0, -0.1, True)]:
        if place_zone(x, y, 1.9):
            tent(x, y, yaw, collapsed)
    for x, y, yaw, broken in [(-12.0, -38.5, 0.8, False), (12.0, -38.0, -0.6, True), (21.0, -49.0, 1.5, False)]:
        if place_zone(x, y, 2.2):
            wagon(x, y, yaw, broken)
    for x, y, yaw in [(-6.0, -54.5, 0.0), (5.5, -55.0, 0.2)]:
        if place_zone(x, y, 1.0):
            weapon_rack(x, y, yaw)
    for x, y, yaw, length in [(-18.0, -61.5, 0.05, 6.0), (11.0, -62.0, -0.05, 5.0), (-23.5, -36.0, 0.9, 4.0)]:
        if place_zone(x, y, length * 0.5):
            stake_wall(x, y, yaw, length)
    for x, y in [(-13.0, -47.0), (9.5, -48.5)]:
        if place_zone(x, y, 2.6):
            campfire(x, y)
    for x, y in [(-16.0, -44.5), (4.0, -51.0), (19.0, -42.0), (-3.5, -62.0)]:
        if place_zone(x, y, 0.5):
            banner(x, y, zone.uniform(-0.3, 0.3), zone.random() < 0.4)
    # More tents in rough rows, stores, racks and banners filling the rest of the camp.
    scatter_zone(-4.0, -50.0, 27.0, 11.0, 12, 1.9, lambda x, y: tent(x, y, zone.uniform(-0.5, 0.5) + (math.pi * 0.5 if zone.random() < 0.3 else 0.0),
                                                                   zone.random() < 0.3, zone.uniform(0.9, 1.15)))
    scatter_zone(-4.0, -50.0, 27.0, 11.0, 10, 0.9, supplies)
    scatter_zone(-4.0, -50.0, 27.0, 11.0, 3, 1.0, lambda x, y: weapon_rack(x, y, zone.uniform(0.0, math.tau)))
    scatter_zone(-4.0, -50.0, 27.0, 11.0, 6, 0.5, lambda x, y: banner(x, y, zone.uniform(-0.4, 0.4), zone.random() < 0.5))
    scatter_zone(-4.0, -50.0, 27.0, 11.0, 2, 2.2, lambda x, y: wagon(x, y, zone.uniform(0.0, math.tau), zone.random() < 0.5))
    # B · A graveyard, west: two fenced blocks of graves, crypts, open graves and dead trees.
    for block_x, block_y in [(-50.0, 17.0), (-50.0, -20.0), (-52.0, -4.0)]:
        rows, columns = 4, 7
        for r in range(rows):
            for c in range(columns):
                gx = block_x - 7.0 + c * 2.3 + zone.uniform(-0.25, 0.25)
                gy = block_y - 4.5 + r * 2.8 + zone.uniform(-0.2, 0.2)
                if zone.random() < 0.15:
                    if place_zone(gx, gy, 1.1):
                        open_grave(gx, gy, zone.uniform(-0.08, 0.08))
                elif place_zone(gx, gy, 0.6):
                    tombstone(gx, gy, zone.uniform(-0.1, 0.1))
        for x0, y0, x1, y1 in [(block_x - 9.0, block_y - 6.5, block_x - 2.0, block_y - 6.5), (block_x + 2.0, block_y - 6.5, block_x + 9.0, block_y - 6.5),
                               (block_x - 9.0, block_y + 7.0, block_x + 9.0, block_y + 7.0), (block_x + 9.0, block_y - 6.5, block_x + 9.0, block_y + 7.0)]:
            ok = all(_free_spot(x0 + (x1 - x0) * t, y0 + (y1 - y0) * t, 0.2, []) for t in (0.0, 0.25, 0.5, 0.75, 1.0))
            if ok:
                fence(x0, y0, x1, y1)
    for x, y, yaw in [(-57.0, 3.5, math.pi * 0.5), (-41.0, -9.0, -math.pi * 0.5)]:
        if place_zone(x, y, 3.0):
            crypt(x, y, yaw)
    scatter_zone(-50.0, 0.0, 9.0, 30.0, 11, 0.9, lambda x, y: dead_tree(x, y, zone.uniform(0.85, 1.35)))
    scatter_zone(-50.0, 0.0, 10.0, 28.0, 14, 0.5, candles)
    scatter_zone(-50.0, 0.0, 10.0, 28.0, 10, 0.7, bone_pile)
    scatter_zone(-50.0, 0.0, 10.0, 28.0, 25, 0.7, lambda x, y: tombstone(x, y, zone.uniform(0.0, math.tau), zone.uniform(1.3, 1.8)))
    # C · A quarter of ruined smithies, east: houses, anvils, a rail line with ore carts, chimneys.
    for x, y, yaw, width, depth in [(43.0, 20.0, 0.1, 6.5, 5.0), (55.0, 24.0, -0.05, 5.5, 4.5), (42.0, -16.0, 0.0, 6.0, 5.0),
                                    (55.5, -14.0, 0.08, 5.0, 4.5), (56.0, 6.5, 0.0, 4.5, 4.0)]:
        if place_zone(x, y, max(width, depth) * 0.62):
            house_ruin(x, y, yaw, width, depth)
    for x, y in [(50.0, 13.0), (39.5, 4.0)]:
        if place_zone(x, y, 0.8):
            chimney(x, y)
    for x, y in [(41.5, -6.0), (52.5, -7.5), (40.0, 10.5)]:
        if place_zone(x, y, 0.6):
            anvil(x, y, zone.uniform(0.0, math.tau))
    rail_x = 60.2
    if all(_free_spot(rail_x, y, 0.6, []) for y in (-20.0, -10.0, 0.0, 10.0, 20.0, 30.0)):
        yaw = rails(rail_x, -21.0, rail_x, 31.0)
        for y in (-4.0, 18.0):
            ore_cart(rail_x, y, yaw)
    for x, y, yaw in [(47.0, 26.5, 0.1), (38.0, -22.0, 1.5)]:
        if place_zone(x, y, 1.3):
            scaffold(x, y, yaw)
    scatter_zone(49.0, 2.0, 12.0, 27.0, 4, 3.2, lambda x, y: house_ruin(x, y, zone.uniform(-0.15, 0.15), zone.uniform(4.0, 6.0),
                                                                        zone.uniform(3.6, 5.0)))
    scatter_zone(49.0, 2.0, 12.0, 27.0, 5, 0.6, lambda x, y: anvil(x, y, zone.uniform(0.0, math.tau)))
    scatter_zone(49.0, 2.0, 12.0, 27.0, 8, 0.9, supplies)
    scatter_zone(49.0, 2.0, 12.0, 27.0, 2, 0.8, chimney)
    # D · A battlefield's wreckage, north: trenches, stakes, craters, a fallen giant, spears, smoke.
    trench([(-28.0, 40.0), (-18.0, 41.5), (-9.0, 39.5)])
    trench([(9.0, 56.5), (18.0, 54.5), (28.0, 56.0)])
    for x0, y0, x1, y1 in [(-27.0, 44.5, -19.0, 46.0), (10.0, 51.0, 17.0, 50.0), (-8.0, 58.0, -2.5, 58.5)]:
        mx, my = (x0 + x1) * 0.5, (y0 + y1) * 0.5
        if place_zone(mx, my, math.hypot(x1 - x0, y1 - y0) * 0.5):
            spike_row(x0, y0, x1, y1)
    for x, y, radius in [(-5.0, 44.0, 2.4), (13.0, 41.0, 1.8), (22.0, 47.0, 2.8), (-22.0, 55.0, 2.2), (-12.0, 50.5, 1.6)]:
        if place_zone(x, y, radius + 0.6):
            crater(x, y, radius)
    if place_zone(-15.0, 59.0, 5.0):
        giant_skeleton(-15.0, 59.0, 0.15)
    scatter_zone(0.0, 50.0, 28.0, 11.0, 40, 0.3, spear)
    scatter_zone(0.0, 50.0, 28.0, 11.0, 4, 2.4, lambda x, y: crater(x, y, zone.uniform(1.5, 2.6)))
    scatter_zone(0.0, 50.0, 28.0, 11.0, 3, 2.6, siege_wreck)
    scatter_zone(0.0, 50.0, 28.0, 11.0, 20, 0.5, weapon_debris)
    scatter_zone(0.0, 50.0, 28.0, 11.0, 16, 0.7, bone_pile)
    scatter_zone(0.0, 50.0, 28.0, 11.0, 5, 0.5, lambda x, y: banner(x, y, zone.uniform(0.0, math.tau), True))
    trench([(-4.0, 52.5), (3.0, 50.0), (8.0, 47.0)])
    for x, y in [(-25.0, 50.0), (6.0, 60.0), (26.0, 42.0)]:
        SMOKES.append(godot_point(x, y, 0.5))
    # Everywhere: bones and broken weapons over the courtyard.
    for k in range(320):
        x, y = zone.uniform(-62.0, 62.0), zone.uniform(-62.0, 62.0)
        if math.hypot(x, y) < INNER_RADIUS + 2.0 or not place_zone(x, y, 0.25):
            continue
        if zone.random() < 0.6:
            bone_pile(x, y, zone.randint(2, 5))
        else:
            weapon_debris(x, y)
    for material, parts in ZONE_PARTS.items():
        color = {"canvas": CANVAS, "wood": WOOD, "iron": IRON, "stone": STONE, "stone_dark": STONE_DARK, "bone": BONE,
                 "banner": (0.4, 0.06, 0.05), "void": (0.02, 0.02, 0.02), "ground": GROUND, "cliff": CLIFF,
                 "flagstone": FLAGSTONE, "coals": COALS}[material]
        glow = COALS_GLOW if material == "coals" else 0.0
        paint(P.join(parts, f"zone_{material}"), material, color, glow)
    print("ZONES", sum(len(parts) for parts in ZONE_PARTS.values()), "parts,", len(SMOKES), "smokes,", len(EMBERS), "ember beds")


# Breakables: clusters of clay urns (and a few crates and barrels) by the walls under the torches, in
# the keep, at the landmarks, outside the narrow inner gates and near the start; each cluster is
# (x, y, how many, kinds to pick from). Spots inside a collider, in or by the lava, on an exit or too
# close to another breakable are skipped.
URNS = ("urn_a", "urn_b", "urn_c")
BREAKABLE_RADIUS = {"urn_a": 0.3, "urn_b": 0.33, "urn_c": 0.3, "wooden_crate_01": 0.55, "wooden_barrels_01": 0.75}


def breakable_clusters():
    clusters = [(START[0] - 5.5, START[1] + 3.5, 3, URNS), (START[0] + 9.5, START[1] + 5.0, 2, ("wooden_crate_01",)),
                (-3.6, -2.4, 2, URNS), (3.6, -2.4, 2, URNS), (-4.2, 2.6, 1, URNS), (4.2, 2.6, 1, URNS),
                (PRISON[0] + 4.5, PRISON[1] + 2.5, 3, URNS), (COLOSSUS[0] - 3.0, COLOSSUS[1] - 6.0, 3, URNS),
                (SIEGE_ENGINE[0] - 4.5, SIEGE_ENGINE[1] + 4.5, 3, ("wooden_crate_01", "wooden_barrels_01", "urn_b")),
                (SLAG_HEAPS[0] + 5.0, SLAG_HEAPS[1] + 6.0, 2, URNS), (-50.0, -24.0, 3, ("wooden_crate_01", "urn_a", "urn_c")),
                (50.0, -22.0, 3, ("wooden_barrels_01", "urn_b", "urn_a")), (-24.0, 50.0, 2, URNS), (22.0, 50.0, 2, URNS)]
    for side, along in [("north", -33.5), ("north", 38.5), ("east", -15.5), ("east", 38.5), ("west", -33.5), ("west", 20.5)]:
        inward, _along = _wall_frame(side)
        x, y = Vector(_side_point(side, along)) + inward * (OUTER_THICKNESS * 0.5 + 1.0)
        clusters.append((x, y, 3, URNS))
    for gate in (45.0, 225.0):
        out = Vector((math.cos(math.radians(gate)), math.sin(math.radians(gate))))
        side = Vector((-out.y, out.x))
        x, y = out * (INNER_RADIUS + INNER_THICKNESS * 0.5 + 1.6) + side * 4.2
        clusters.append((x, y, 2, URNS))
    return clusters


def _free_spot(x, y, radius, taken):
    if max(abs(x), abs(y)) > OUTER_HALF - OUTER_THICKNESS * 0.5 - radius - 0.4:
        return False
    if distance_to_lava(x, y) < radius + 0.8 or abs(math.hypot(x, y) - CHANNEL_RADIUS) < CHANNEL_WIDTH * 0.5 + radius + 0.6:
        return False
    if not _clear_of(x, y, [(ex, ey, 5.0) for ex, ey in exit_sites()]):
        return False
    if not _clear_of(x, y, [(tx, ty, tr + radius + 0.1) for tx, ty, tr in taken]):
        return False
    for c in COLLIDERS:
        dx, dy = x - c["center"][0], y - c["center"][1]
        if c["kind"] == "box":
            cos, sin = math.cos(-c["yaw"]), math.sin(-c["yaw"])
            lx, ly = dx * cos - dy * sin, dx * sin + dy * cos
            if abs(lx) < c["half"][0] + radius + 0.15 and abs(ly) < c["half"][1] + radius + 0.15:
                return False
        elif math.hypot(dx, dy) < c["radius"] + radius + 0.15:
            return False
    return True


def build_breakables():
    """The breakable props (the game puts them up and smashes them; none of them is solid)."""
    taken = [(entry_x, entry_y, BREAKABLE_RADIUS.get(entry["model"], 0.6)) for entry in PROPS
             for entry_x, entry_y in [(entry["at"][0], -entry["at"][2])]] + [t for t in ZONE_TAKEN if t[2] < 5.0]
    placed = 0
    for cx, cy, count, kinds in breakable_clusters():
        for k in range(count):
            kind = loot.choice(kinds) if kinds is URNS else kinds[k % len(kinds)]
            radius = BREAKABLE_RADIUS[kind]
            for attempt in range(12):
                spread = 0.0 if k == 0 and attempt == 0 else loot.uniform(0.5, 1.6)
                angle = loot.uniform(0.0, math.tau)
                x, y = cx + math.cos(angle) * spread, cy + math.sin(angle) * spread
                if _free_spot(x, y, radius, taken):
                    scale = loot.uniform(0.9, 1.15) if kind in URNS else (0.8 if kind == "wooden_barrels_01" else 1.0)
                    prop(kind, x, y, loot.uniform(0.0, math.tau), round(scale, 3), breakable=True)
                    taken.append((x, y, radius * scale))
                    placed += 1
                    break
    print("BREAKABLES", placed, "placed,", sum(1 for entry in PROPS if entry["breakable"]), "in all")


def _torch(name, x, y, facing, parts_iron, parts_wood):
    """A torch in an iron bracket on a wall face at (x, y), sticking out toward facing (a unit
    vector on the ground), and its fire light."""
    base = Vector((x, y))
    parts_iron.append(P.block(f"{name}_bracket", (0.08, 0.32, 0.06), deco, jitter=0.0, bevel_width=0.02,
            location=(*(base + facing * 0.3), TORCH_HEIGHT - 0.35), rotation=(0.0, 0.0, math.atan2(facing.x, -facing.y))))
    tip = base + facing * 0.55
    parts_wood.append(P.block(f"{name}_stick", (0.05, 0.05, 0.3), deco, jitter=0.0, bevel_width=0.015,
            location=(tip.x, tip.y, TORCH_HEIGHT - 0.2), rotation=(facing.y * 0.35, -facing.x * 0.35, 0.0)))
    flame = tip + facing * 0.08
    FLAMES.append(godot_point(flame.x, flame.y, TORCH_HEIGHT + 0.1))
    fire_light("torch", (flame.x, flame.y, TORCH_HEIGHT + 0.3), 120.0, (1.0, 0.55, 0.25))


def build_torches():
    """Torches along the inside of the outer wall, on the outside of the inner wall, and on the
    inner gates' posts, so pools of firelight mark the walls and the way through them."""
    iron, wood = [], []
    inner_end = OUTER_HALF - CORNER_TOWER_RADIUS - 2.0
    for side in SIDES:
        if side == "south":
            continue
        inward = -_outward(side)
        along = -inner_end + 6.0
        while along < inner_end:
            if not any(a - 3.0 < along < b + 3.0 for s2, a, b in BREACHES if s2 == side):
                x, y = Vector(_side_point(side, along)) + inward * (OUTER_THICKNESS * 0.5)
                _torch(f"torch_{side}_{along:g}", x, y, inward, iron, wood)
            along += 18.0
    for gate, width in INNER_GATES:
        for post in (-1, 1):
            angle = math.radians(gate) + post * (width * 0.5 + 1.2) / INNER_RADIUS
            out = Vector((math.cos(angle), math.sin(angle)))
            x, y = out * (INNER_RADIUS + 1.5)
            _torch(f"torch_gate_{gate:g}_{post}", x, y, out, iron, wood)
    paint(P.join(iron, "torch_brackets"), "iron", IRON)
    paint(P.join(wood, "torch_sticks"), "wood", WOOD)


def build_markers():
    """Exit gate sites (teal rings), the start and a 2 m stand-in for the player; previews only."""
    for index, (x, y) in enumerate(exit_sites()):
        ring = paint(annulus(f"exit_{index}", 1.6, 2.2, 0.08, 32), "exit", EXIT, 3.0)
        ring.location = (x, y, 0.0)
        MARKERS.append(ring)
    player = P.lathe("player", rng, [(0.0, 0.3), (0.1, 0.45), (1.5, 0.45), (1.9, 0.22)], 10, 0.0, location=(START[0], START[1], 0.0))
    MARKERS.append(paint(player, "player", (0.2, 0.45, 0.9)))


# --- Lights, cameras and previews ----------------------------------------------------------------

def light(name, kind, energy, color, location, shadows=False):
    data = bpy.data.lights.new(name, kind)
    data.energy = energy
    data.color = color
    # Only the moon and the torch cast shadows; dozens of shadowed fire lights would overflow EEVEE's shadow pool.
    data.use_shadow = shadows
    obj = bpy.data.objects.new(name, data)
    obj.location = location
    bpy.context.scene.collection.objects.link(obj)
    return obj


def fire_light(kind, location, energy, color):
    """A fire light for the previews, also listed for the game (which sets its own color and strength)."""
    light(f"{kind}_light_{len(LIGHTS)}", 'POINT', energy, color, location)
    LIGHTS.append({"kind": kind, "at": location})


def build_lights():
    scene = bpy.context.scene
    world = bpy.data.worlds.new("ash_night")
    world.use_nodes = True
    background = world.node_tree.nodes['Background']
    background.inputs['Color'].default_value = (0.05, 0.03, 0.035, 1.0)
    background.inputs['Strength'].default_value = 1.0
    scene.world = world
    moon = light("moon", 'SUN', 1.0, (0.72, 0.76, 1.0), (0, 0, 50), shadows=True)
    moon.rotation_euler = Euler((math.radians(50), 0.0, math.radians(-35)))
    glows = []
    for points, _width in CRACKS:
        glows += [points[1], points[-2]]
    for angle in range(0, 360, 60):
        glows.append((math.cos(math.radians(angle)) * CHANNEL_RADIUS, math.sin(math.radians(angle)) * CHANNEL_RADIUS))
    for x, y in glows:
        fire_light("lava", (x, y, 1.5), 220.0, (1.0, 0.4, 0.12))
    for x, y, _facing in FORGES:
        fire_light("forge", (x, y - 1.5, 2.0), 300.0, (1.0, 0.5, 0.2))
    fire_light("keep", (0.0, -0.5, 2.0), 250.0, (1.0, 0.5, 0.2))
    light("player_torch", 'POINT', 350.0, (1.0, 0.78, 0.55), (START[0], START[1], 3.0), shadows=True)
    for side in range(4):
        for step in (-48.0, 0.0, 48.0):
            x, y = [(step, 84.0), (84.0, step), (step, -84.0), (-84.0, step)][side]
            fire_light("sea", (x, y, LAVA_SEA_DEPTH + 4.0), 6000.0, (1.0, 0.3, 0.08))


def camera(name, location, look_at, fov_degrees=45.0, orthographic=0.0):
    data = bpy.data.cameras.new(name)
    if orthographic > 0.0:
        data.type = 'ORTHO'
        data.ortho_scale = orthographic
    else:
        data.sensor_fit = 'VERTICAL'
        data.angle_y = math.radians(fov_degrees)
    data.clip_end = 1000.0
    cam = bpy.data.objects.new(name, data)
    cam.location = location
    cam.rotation_euler = (Vector(look_at) - Vector(location)).to_track_quat('-Z', 'Y').to_euler()
    bpy.context.scene.collection.objects.link(cam)
    return cam


def game_camera(name, target):
    """The game's camera: 20 m from the target, 55 degrees down, 45 degree vertical field of view."""
    pitch = math.radians(55.0)
    offset = Vector((0.0, -math.cos(pitch), math.sin(pitch))) * 20.0
    return camera(name, Vector((target[0], target[1], 0.0)) + offset, (target[0], target[1], 0.0))


def render(folder):
    scene = bpy.context.scene
    scene.render.engine = 'BLENDER_EEVEE'
    scene.eevee.taa_render_samples = 32
    if hasattr(scene.eevee, "use_raytracing"):
        scene.eevee.use_raytracing = True
    # Plain color handling keeps the lava saturated, the way the painted style will show it.
    scene.view_settings.view_transform = 'Standard'
    shots = [
        (camera("top_down", (0, 0, 150), (0, 0, 0), orthographic=160.0), "fortress_top_down.png", 1400, 1400),
        (camera("overview", (-93.6, -115.2, 69.6), (0.0, 4.8, 0.0), fov_degrees=50.0), "fortress_overview.png", 1600, 900),
        (game_camera("game_start", START), "fortress_game_start.png", 1600, 900),
        (game_camera("game_north_gate", (0.0, 52.8)), "fortress_game_north_gate.png", 1600, 900),
        (game_camera("game_keep", (0.0, -4.8)), "fortress_game_keep.png", 1600, 900),
        (game_camera("game_east_forge", (43.2, -12.0)), "fortress_game_east.png", 1600, 900),
    ]
    for cam, file_name, width, height in shots:
        scene.camera = cam
        scene.render.resolution_x = width
        scene.render.resolution_y = height
        scene.render.filepath = os.path.join(folder, file_name)
        bpy.ops.render.render(write_still=True)
        print("RENDERED", file_name)


# --- Export for the game -----------------------------------------------------------------------------

def godot_point(x, y, z=0.0):
    """Blender (x, y, z) in Godot's coordinates: y up, north is -z."""
    # Adding 0.0 turns -0.0 into 0.0.
    return [round(x, 3) + 0.0, round(z, 3) + 0.0, round(-y, 3) + 0.0]


def ground_point(x, y):
    """A point on the ground as Godot's (x, z)."""
    return [round(x, 3) + 0.0, round(-y, 3) + 0.0]


def export_model():
    meshes = [obj for obj in bpy.context.scene.objects if obj.type == 'MESH' and obj not in MARKERS]
    os.makedirs(os.path.dirname(MODEL), exist_ok=True)
    P.export_gltf(meshes, MODEL)
    print("EXPORTED", MODEL, len(meshes), "meshes")


def export_layout():
    """The layout the game builds its colliders, lava, exits and lights from (scripts/world/game_map.gd).
    A yaw turns a piece about the up axis; it is the same angle in Blender and in Godot."""
    colliders = []
    for c in COLLIDERS:
        at = godot_point(c["center"][0], c["center"][1], c["height"] * 0.5)
        if c["kind"] == "box":
            size = [round(c["half"][0] * 2.0, 3), round(c["height"], 3), round(c["half"][1] * 2.0, 3)]
            colliders.append({"box": size, "at": at, "yaw": round(c["yaw"], 4)})
        else:
            colliders.append({"cylinder": [round(c["radius"], 3), round(c["height"], 3)], "at": at})
    data = {
        "about": "Written by art/blender/ash_fortress.py --export: change the tables there and rebuild. Godot coordinates "
                 "(metres, y up, north is -z); ground points are (x, z); a yaw turns a piece about the up axis.",
        "start": godot_point(*START),
        "playable_half_size": OUTER_HALF - OUTER_THICKNESS * 0.5,
        "exits": [godot_point(x, y) for x, y in exit_sites()],
        "lava_cracks": [{"points": [ground_point(x, y) for x, y in points], "width": width} for points, width in CRACKS],
        "lava_rings": [{"center": [0.0, 0.0], "radius": CHANNEL_RADIUS, "width": CHANNEL_WIDTH}],
        "bridges": [{"at": ground_point(*b["center"]), "half": [round(b["half"][0], 3), round(b["half"][1], 3)],
                     "yaw": round(b["yaw"], 4)} for b in BRIDGES],
        "lights": [{"kind": entry["kind"], "at": godot_point(*entry["at"])} for entry in LIGHTS],
        "colliders": colliders,
        "scatter": SCATTER,
        "props": PROPS,
        "flames": FLAMES,
        "smokes": SMOKES,
        "embers": EMBERS,
    }
    os.makedirs(os.path.dirname(LAYOUT), exist_ok=True)
    with open(LAYOUT, "w") as file:
        file.write(_json_lines(data))
    print("EXPORTED", LAYOUT, len(colliders), "colliders")


def _json_lines(data):
    """JSON with one entry of each list per line, so a change to the layout reads as a short diff."""
    parts = []
    for key, value in data.items():
        if isinstance(value, list) and value and isinstance(value[0], dict):
            items = ",\n".join("  " + json.dumps(item, separators=(", ", ": ")) for item in value)
            parts.append(f' "{key}": [\n{items}\n ]')
        else:
            parts.append(f' "{key}": {json.dumps(value, separators=(", ", ": "))}')
    return "{\n" + ",\n".join(parts) + "\n}\n"


def main():
    folder = None
    if "--render" in sys.argv:
        folder = sys.argv[sys.argv.index("--render") + 1]
        os.makedirs(folder, exist_ok=True)
    P.reset_scene()
    build_ground()
    build_outer_wall()
    build_inner_wall()
    build_keep()
    build_cracks()
    build_forges()
    build_landmarks()
    build_details()
    build_architecture()
    build_lights()
    build_scatter()
    build_zones()
    build_breakables()
    build_torches()
    build_markers()
    os.makedirs(os.path.dirname(BLEND), exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=BLEND)
    print("SAVED", BLEND, len(bpy.data.objects), "objects")
    if "--export" in sys.argv:
        export_model()
        export_layout()
    if folder:
        render(folder)


main()
