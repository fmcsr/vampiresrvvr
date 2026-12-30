"""Ash Fortress: the layout of the map, built in Blender from the tables below so it can be changed
and rebuilt quickly. A ruined fortress on a volcanic plateau above a lava sea: a breached outer wall
(the playable edge; exit gates open in the breaches), a courtyard with forges, lava cracks crossed by
bridges and a landmark in each corner, an inner wall with gates, and at the center the ruined keep
inside a ring of lava channels. This script models only the ground, the lava and the horizon; everything
that stands on the ground is a piece the game places (fort_kit.py, ruins_kit.py, camp_kit.py and Poly
Haven's scans), and its collider.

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
from mathutils import Euler, Vector, noise
from mathutils.geometry import delaunay_2d_cdt

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import painted as P  # noqa: E402
import heights as H  # noqa: E402
import ruins_kit as R  # noqa: E402  (its pieces' sizes)
import terraces as T  # noqa: E402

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
# The lava river has taken the place of this one; it's only here so that what is scattered by chance falls as ever.
OLD_CRACK = 1
BRIDGE_WIDTH = 3.4
# Forges in the courtyard: position and which way the hearth faces (degrees, 0 = south, toward the camera).
FORGES = [(-46.8, 2.4, 0.0), (46.8, -2.4, 0.0), (2.4, 46.8, 0.0), (-33.6, -32.4, 0.0), (32.4, -33.6, 0.0)]
# The corner landmarks: where each one's group stands (its pieces keep their own spacing around it).
COLOSSUS = (43.2, 40.8)
PRISON = (-43.2, 44.4)
SIEGE_ENGINE = (45.6, -48.0)
SLAG_HEAPS = (-46.8, -45.6)
START = (0.0, -45.6)
# The corner whose ground has heights of its own (heights.py; x and y from, to), what stands on its terraces and where
# treasure always lies there.
RELIEF = (22.0, -74.0, 74.0, -12.5)
TERRACE_FORGE = (31.6, -31.4)
BATTERY_ENGINE = (58.8, -41.6)
CORNER_TORCHES = [(28.35, -41.42), (35.25, -41.42), (43.2, -39.8), (38.0, -58.9), (44.6, -54.2), (54.4, -48.9), (62.8, -36.8), (50.4, -21.0)]
TREASURES = [(61.4, -33.0), (41.6, -28.6)]
RUBBLE_SOLID = R.RUBBLE

# Heights of the flat layers above the ground (m). Characters walk at 0 and effects are drawn from
# 0.03 up, so every walkable surface stays below that: lava is waded through, bridges lie flush.
YARD_TOP = 0.005
KEEP_FLOOR_TOP = 0.01
CRUST_TOP = 0.015
LAVA_TOP = 0.02
BRIDGE_TOP = 0.025
# Solid pieces stop characters at least this tall, so a point check at 1 m (the spawner's) finds them.
MIN_COLLIDER_HEIGHT = 2.0

GROUND = (0.30, 0.27, 0.25)
FLAGSTONE = (0.36, 0.33, 0.31)
CLIFF = (0.12, 0.1, 0.1)
LAVA = (1.0, 0.22, 0.03)
EXIT = (0.15, 0.85, 0.6)
# Glow strengths. The game tonemaps and blooms them, so they stay low: brighter lava turns pale yellow.
LAVA_GLOW = 1.0
SEA_GLOW = 0.8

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
# And so does the corner with heights.
ledge = random.Random(43)
# Scanned rocks the game scatters (Poly Haven, CC0; models/polyhaven/<kind>/<kind>_scatter.gltf), each
# [x, y, z, yaw, tilt_x, tilt_z, size, height ratio] in Godot's coordinates; and props the game places.
SCATTER = {"rock_07": [], "rock_09": [], "boulder_01": [], "pebble": []}
PROPS = []
# Where flames burn: [x, y, z, size] (Godot's coordinates), a wall torch's being 1; the game draws them.
FLAMES = []
TORCH_HEIGHT = 2.7
# What the game needs besides the model, gathered while the pieces are built (Blender coordinates
# until export_layout turns them into Godot's).
COLLIDERS = []
BRIDGES = []
LIGHTS = []
# Dug-up graves (x, y, yaw), where the ground is cut open.
OPEN_GRAVES = []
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


def bridge(center, gap, along):
    """A bridge of stone slabs across lava gap metres wide that runs in direction along (radians). It lies
    flush with the ground, since characters walk at z = 0; its rectangle is safe from the lava."""
    half = (BRIDGE_WIDTH * 0.5, gap * 0.5 + 1.2)
    ruin("bridge", center[0], center[1], along, (BRIDGE_WIDTH / R.BRIDGE[0], half[1] * 2.0 / R.BRIDGE[1], 1.0))
    BRIDGES.append({"center": tuple(center), "half": half, "yaw": along})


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
    _cut_ground(plateau)
    sea = P.block("lava_sea", (220.0, 220.0, 0.5), rng, jitter=0.0, bevel_width=0.0, location=(0, 0, LAVA_SEA_DEPTH))
    paint(sea, "lava_sea", (0.55, 0.09, 0.02), SEA_GLOW)
    # Jagged rocks along the plateau's rim.
    for side in range(4):
        for step in range(-15, 16):
            along = step * 5.0 + rng.uniform(-1.5, 1.5)
            out = PLATEAU_HALF + rng.uniform(-1.6, 0.6)
            x, y = [(along, out), (out, along), (along, -out), (-out, along)][side]
            scan_rock(rng.choice(("rock_07", "rock_09", "boulder_01")), x, y, rng.uniform(2.8, 5.6), 1.1, 0.25, 0.5)
    # Two far volcanoes on the horizon.
    for name, at, size in [("volcano_a", (-170.0, 190.0), 60.0), ("volcano_b", (190.0, 160.0), 45.0)]:
        cone = P.lathe(name, rng, [(0.0, size), (size * 0.9, size * 0.18), (size * 0.95, size * 0.16)], 12, 0.08,
                location=(at[0], at[1], LAVA_SEA_DEPTH))
        paint(cone, "cliff", CLIFF)
        crater = P.lathe(name + "_glow", rng, [(0.0, size * 0.15), (0.6, size * 0.14)], 12, 0.05,
                location=(at[0], at[1], LAVA_SEA_DEPTH + size * 0.95 - 0.3))
        paint(crater, "lava_sea", LAVA, LAVA_GLOW)


def _cut_ground(plateau):
    """Takes the part of the plateau's top out that has ups and downs of its own (build_relief())."""
    x0, y0, x1, y1 = RELIEF
    bm = bmesh.new()
    bm.from_mesh(plateau.data)
    bm.transform(plateau.matrix_basis)

    def top():
        return [f for f in bm.faces if f.normal.z > 0.9 and abs(f.calc_center_median().z) < 0.05]
    for axis, at in ((0, x0), (0, x1), (1, y0), (1, y1)):
        point, across = Vector((0.0, 0.0, 0.0)), Vector((0.0, 0.0, 0.0))
        point[axis], across[axis] = at, 1.0
        faces = top()
        bmesh.ops.bisect_plane(bm, geom=list({*faces, *(e for f in faces for e in f.edges), *(v for f in faces for v in f.verts)}), plane_co=point, plane_no=across)
        bm.normal_update()
    gone = [f for f in top() if x0 < f.calc_center_median().x < x1 and y0 < f.calc_center_median().y < y1]
    assert gone, "nothing cut out of the plateau"
    bmesh.ops.delete(bm, geom=gone, context='FACES')
    bm.transform(plateau.matrix_basis.inverted())
    bm.to_mesh(plateau.data)
    bm.free()


def build_relief():
    """The ground of the corner with heights: the river's bed and its banks, which it has burned black, the lava
    in it and the terraces' floors."""
    x0, y0, x1, y1 = RELIEF
    points, taken = [], set()

    def add(x, y):
        cell = (round(x / 0.2), round(y / 0.2))
        if cell not in taken:
            taken.add(cell)
            points.append(Vector((x, y)))
    # The border first, then rows along the river, close together where it slopes, then the plain ground.
    steps = 36
    for k in range(steps):
        t = k / steps
        for x, y in ((x0 + (x1 - x0) * t, y0), (x1, y0 + (y1 - y0) * t), (x1 + (x0 - x1) * t, y1), (x0, y1 + (y0 - y1) * t)):
            add(x, y)
    line = H.COURSE
    for i, (x, y, half) in enumerate(line):
        a, b = line[max(i - 1, 0)], line[min(i + 1, len(line) - 1)]
        away = Vector((-(b[1] - a[1]), b[0] - a[0])).normalized()
        for reach in (0.0, -0.45, -0.1, 0.2, 0.5, 0.8, 1.1, 1.6, 2.4):
            for side in (-1, 1):
                out = (half + reach if reach else 0.0) * side
                p = (x + away.x * out, y + away.y * out)
                if x0 + 0.3 < p[0] < x1 - 0.3 and y0 + 0.3 < p[1] < y1 - 0.3 and (reach == 0.0 or abs(H.to_melt(*p) - reach) < 0.15):
                    add(*p)
    x = x0 + 1.5
    while x < x1 - 1.0:
        y = y0 + 1.5
        while y < y1 - 1.0:
            if H.to_melt(x, y) > 3.2:
                add(x + ledge.uniform(-0.5, 0.5), y + ledge.uniform(-0.5, 0.5))
            y += 2.4
        x += 2.4
    flat, _, faces, _, _, _ = delaunay_2d_cdt(points, [], [], 0, 0.001)
    bm = bmesh.new()
    corners = []
    for p in flat:
        away = H.to_melt(p.x, p.y)
        lift = H.bank_height(away)
        if 0.0 < away < 2.2:
            # Lumps on the banks, no higher than a boot's sole.
            lift += 0.05 * noise.noise(Vector((p.x * 1.7, p.y * 1.7, 3.0))) * max(0.0, 1.0 - abs(away - 0.9) / 1.3)
        corners.append(bm.verts.new((p.x, p.y, lift)))
    burned = bm.loops.layers.float_color.new("Color")
    for ring in faces:
        face = bm.faces.new([corners[i] for i in ring])
        face.smooth = True
        for loop in face.loops:
            x, y = loop.vert.co.x, loop.vert.co.y
            share = max(0.0, 1.0 - max(H.to_melt(x, y) - 0.1 + 0.5 * noise.noise(Vector((x * 0.6, y * 0.6, 8.0))), 0.0) / 2.6)
            dark = 1.0 - 0.8 * share * share * (3.0 - 2.0 * share)
            loop[burned] = (dark, dark * (1.0 - 0.04 * share), dark * (1.0 - 0.08 * share), 1.0)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if sum(f.normal.z for f in bm.faces) < 0.0:
        bmesh.ops.reverse_faces(bm, faces=bm.faces)
    ground = P.mesh_object("relief", bm)
    ground.data.materials.append(material("bank", GROUND))
    for polygon in ground.data.polygons:
        polygon.use_smooth = True
    _river()
    for name, terrace in H.TERRACES.items():
        bm = bmesh.new()
        bm.faces.new([bm.verts.new((x, y, terrace["top"])) for x, y in terrace["outline"]])
        bmesh.ops.triangulate(bm, faces=bm.faces)
        paint(P.mesh_object(name + "_floor", bm), "flagstone", FLAGSTONE)


def _river():
    """The melt, its edges under the banks, with the channel's UVs lava flows by."""
    bm = bmesh.new()
    rows, faces, gone, across = [], [], 0.0, 6
    line = H.COURSE
    for i, (x, y, half) in enumerate(line):
        a, b = line[max(i - 1, 0)], line[min(i + 1, len(line) - 1)]
        away = Vector((-(b[1] - a[1]), b[0] - a[0])).normalized()
        if i:
            gone += math.dist((x, y), line[i - 1][:2])
        reach = half + 0.22
        rows.append((gone, reach, [bm.verts.new((x + away.x * reach * (1.0 - 2.0 * k / across), y + away.y * reach * (1.0 - 2.0 * k / across), H.MELT)) for k in range(across + 1)]))
    for (gone0, reach0, row0), (gone1, reach1, row1) in zip(rows, rows[1:]):
        for k in range(across):
            s0, s1 = k / across, (k + 1) / across
            face = bm.faces.new((row0[k], row0[k + 1], row1[k + 1], row1[k]))
            faces.append((face, [(gone0, s0 * reach0 * 2.0, s0), (gone0, s1 * reach0 * 2.0, s1), (gone1, s1 * reach1 * 2.0, s1), (gone1, s0 * reach1 * 2.0, s0)]))
    _channel_uvs(bm, faces)
    paint(P.mesh_object("river", bm), "lava", LAVA, LAVA_GLOW)


# --- Walls ---------------------------------------------------------------------------------------

def _wall_run(start, end, thickness, height, ruin=0.35):
    """Pieces of the fort kit side by side between two points, some sunk lower and without their
    battlements, so the top steps up and down like a ruin."""
    a, b = Vector(start), Vector(end)
    length = (b - a).length
    direction = (b - a) / length
    out = Vector((-direction.y, direction.x))
    if out.dot((a + b) * 0.5) < 0.0:
        out = -out
    count = max(1, round(length / 7.0))
    for i in range(count):
        middle = a + direction * length * (i + 0.5) / count
        fallen = rng.uniform(0.0, ruin)
        top = height * (1.0 - fallen)
        fort("wall" if fallen < ruin * 0.55 else "wall_plain", middle.x, middle.y, math.atan2(out.y, out.x), thickness * 1.02, length / count + 0.06, top)
    middle = (a + b) * 0.5
    solid_box((middle.x, middle.y), (length * 0.5 + 0.05, thickness * 0.5), math.atan2(direction.y, direction.x), height)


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
    inward = -_outward(side)
    for k in range(4):
        along = a + rng.uniform(0.2, 1.2) if k % 2 == 0 else b - rng.uniform(0.2, 1.2)
        point = Vector(_side_point(side, along)) + inward * rng.uniform(1.8, 3.2)
        rubble(point.x, point.y, rng.uniform(0.8, 1.15), rng.uniform(0.0, math.tau))


def _breach_blocker(side, a, b):
    """An unseen wall across the outside of a breach: the breaches show the way out, but the only
    way out is an exit gate."""
    middle = Vector(_side_point(side, (a + b) * 0.5)) + _outward(side) * (OUTER_THICKNESS * 0.5 + 0.5)
    yaw = 0.0 if side in ("north", "south") else math.pi / 2
    solid_box((middle.x, middle.y), ((b - a) * 0.5 + 1.0, 0.5), yaw, 4.0)


def build_outer_wall():
    inner_end = OUTER_HALF - CORNER_TOWER_RADIUS + 0.5
    for side in SIDES:
        cuts = sorted([(a, b) for s, a, b in BREACHES if s == side])
        stops = [-inner_end] + [v for cut in cuts for v in cut] + [inner_end]
        height = SOUTH_HEIGHT if side == "south" else OUTER_HEIGHT
        ruin = 0.6 if side == "south" else 0.35
        for i in range(0, len(stops), 2):
            _wall_run(_side_point(side, stops[i]), _side_point(side, stops[i + 1]), OUTER_THICKNESS, height, ruin)
        for a, b in cuts:
            _breach_rubble(side, a, b)
            _breach_blocker(side, a, b)
    for sx in (-1, 1):
        for sy in (-1, 1):
            height = 8.5 if sy > 0 else 4.0
            wide = CORNER_TOWER_RADIUS * 2.0
            fort("tower", sx * OUTER_HALF, sy * OUTER_HALF, 0.0, wide, wide, height)
            solid_cylinder((sx * OUTER_HALF, sy * OUTER_HALF), CORNER_TOWER_RADIUS, height)
    # A gatehouse of two square towers flanking the north breach.
    west_end, east_end = next((a, b) for s, a, b in BREACHES if s == "north")
    for x in (west_end - 2.2, east_end + 2.2):
        fort("post", x, OUTER_HALF - 0.5, math.pi * 0.5, 5.2, 5.2, 7.4)
        solid_box((x, OUTER_HALF - 0.5), (2.6, 2.6), 0.0, 7.2)


def build_inner_wall():
    """A ring of wall pieces between its gates, a squat tower on each side of every gate."""
    edges = []
    for gate, width in INNER_GATES:
        half = (width * 0.5 + 2.4) / INNER_RADIUS
        edges.append(((math.radians(gate) - half) % math.tau, (math.radians(gate) + half) % math.tau))
    edges.sort(key=lambda edge: edge[0])
    for (_, start), (end, _) in zip(edges, edges[1:] + edges[:1]):
        span = (end - start) % math.tau
        count = max(1, round(span * INNER_RADIUS / 6.4))
        for i in range(count):
            a = start + span * (i + 0.5) / count
            chord = 2.0 * INNER_RADIUS * math.sin(span / count * 0.5) + 0.22
            fallen = rng.uniform(0.0, 0.3)
            top = INNER_HEIGHT * (1.0 - fallen)
            # The camera looks from the south: the southern arc stands lower.
            if math.sin(a) < -0.3:
                top *= 0.6
            x, y = math.cos(a) * INNER_RADIUS, math.sin(a) * INNER_RADIUS
            fort("wall" if fallen < 0.17 else "wall_plain", x, y, a, INNER_THICKNESS, chord, top)
            solid_box((x, y), (chord * 0.5, INNER_THICKNESS * 0.5), a + math.pi / 2, top)
    for gate, width in INNER_GATES:
        for side in (-1, 1):
            angle = math.radians(gate) + side * (width * 0.5 + 1.2) / INNER_RADIUS
            x, y = math.cos(angle) * INNER_RADIUS, math.sin(angle) * INNER_RADIUS
            fort("post", x, y, angle, 3.1, 3.1, 5.2 if math.sin(angle) > -0.3 else 3.4)
            solid_box((x, y), (1.5, 1.5), angle, 5.2)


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
    for angle in CHANNEL_BRIDGES:
        a = math.radians(angle)
        bridge((math.cos(a) * CHANNEL_RADIUS, math.sin(a) * CHANNEL_RADIUS), CHANNEL_WIDTH, a + math.pi / 2)
    # The ruined keep: its north wall still stands between two tall piers; the rest has come down to
    # broken corners and stumps of wall.
    for side in (-1, 1):
        fort("post", side * 4.6, 4.6, math.pi * 0.5, 2.5, 2.5, 7.5)
        solid_box((side * 4.6, 4.6), (1.2, 1.2), 0.0, 7.5)
    fort("wall_plain", 0.0, 4.6, math.pi * 0.5, 1.4, 6.4, 5.5)
    solid_box((0.0, 4.6), (3.2, 0.7), 0.0, 5.5)
    ruin("keep_walls", 0.0, 0.0)
    for (ax, ay), (bx, by), tall, low in R.KEEP_WALLS:
        thick = R.KEEP_THICK * 0.5
        half = (abs(bx - ax) * 0.5 or thick, abs(by - ay) * 0.5 or thick)
        solid_box(((ax + bx) * 0.5, (ay + by) * 0.5), half, 0.0, (tall + low) * 0.5)
    # Inside: the altar with its bowl of coals, the roof's beams where they fell, a barred door between two
    # windows in the north wall, and long red banners on the piers beside it.
    ruin("altar", 0.0, 0.5)
    solid_box((0.0, 0.6), (2.5, 2.0), 0.0, 1.0)
    flame(0.0, 0.5, 1.85, 1.9)
    ruin("keep_beams", 0.0, 0.0)
    face = 4.6 - 0.7
    ruin("doorway", 0.0, face)
    prop("large_castle_door", 0.0, face - 0.06, 0.0)
    for side in (-1, 1):
        ruin("window", side * 2.42, face, z=2.5)
        ruin("wall_banner", side * 4.6, 4.6 - 1.25, z=6.3)


# --- Courtyard: cracks, forges and the corner landmarks ---------------------------------------------

def build_cracks():
    for index, (points, width) in enumerate(CRACKS):
        melt = paint(ribbon(f"crack_{index}", points, width, LAVA_TOP, 0.15, uvs=True), "lava", LAVA, LAVA_GLOW)
        crust = paint(ribbon(f"crack_crust_{index}", points, width + 1.2, CRUST_TOP, 0.2), "cliff", CLIFF)
        if index == OLD_CRACK:
            bpy.data.objects.remove(melt)
            bpy.data.objects.remove(crust)
    for crack, segment, t in CRACK_BRIDGES:
        points, width = CRACKS[crack]
        a, b = Vector(points[segment]), Vector(points[segment + 1])
        center = a.lerp(b, t)
        bridge((center.x, center.y), width, math.atan2(b.y - a.y, b.x - a.x))


def build_forges():
    """The great forges, still burning: the hearth, the chimney behind it and the bellows are solid."""
    for x, y, facing in FORGES:
        turn = math.radians(facing)
        ruin("forge", x, y, turn)
        solid_box((x, y), (1.85, 1.25), turn, 1.2)
        solid_box(local(x, y, turn, 0.0, 1.95), (1.15, 0.95), turn, 7.0)
        solid_box(local(x, y, turn, -2.45, 0.0), (0.6, 0.35), turn, 1.0)
        for dx in (-0.45, 0.4):
            flame(*local(x, y, turn, dx, -0.1), 1.2, 1.5)


def build_landmarks():
    # North-east: a great statue of a queen in chains, broken at the waist. Her skirts still stand on the
    # plinth; the rest of her lies on its back beside it.
    cx, cy = COLOSSUS
    ruin("plinth", cx + 5.0, cy + 6.0)
    solid_box((cx + 5.0, cy + 6.0), (R.PLINTH[0] * 0.5 + 0.2, R.PLINTH[0] * 0.5 + 0.2), 0.0, 5.0)
    prop("statue_base", cx + 5.0, cy + 6.0, 0.0, STATUE_SIZE, z=R.PLINTH[1] - 0.05)
    lie = math.radians(75.0)
    prop("statue_top", cx + 0.2, cy - 0.6, lie, STATUE_SIZE)
    solid_box(local(cx + 0.2, cy - 0.6, lie, 0.0, 2.1), (1.6, 2.3), lie, 2.5)
    for dx, dy, size in ((2.4, -1.4, 1.3), (-4.0, 5.6, 1.15), (4.6, -3.2, 0.9)):
        rubble(cx + dx, cy + dy, size, rng.uniform(0.0, math.tau))
    # North-west: the prison yard, iron cages, two of the dead hung out in gibbets, a gallows.
    px, py = PRISON
    for (dx, dy), kind, turn in (((-2.0, -1.0), "cage", 0.12), ((3.0, 2.5), "cage_open", -0.2), ((-5.0, 5.0), "cage", 0.45)):
        ruin(kind, px + dx, py + dy, turn)
        solid_box((px + dx, py + dy), (1.15, 1.15), turn, 2.3)
    for dx, dy, turn in ((-6.6, -4.6, 0.2), (7.6, 3.6, math.pi + 0.3)):
        ruin("gibbet", px + dx, py + dy, turn)
        solid_cylinder((px + dx, py + dy), 0.3, 4.0)
    ruin("gallows", px + 7.0, py - 4.6)
    solid_box((px + 7.0, py - 4.6), (1.95, 1.35), 0.0, 1.0)
    # The yard's gate stands between two pillars with short stretches of wall.
    gx, gy = px + 1.0, py - 8.6
    for side in (-1, 1):
        ruin("pillar", gx + side * 1.85, gy)
        solid_box((gx + side * 1.85, gy), (0.5, 0.5), 0.0, 3.3)
        ruin("low_wall", gx + side * 4.0, gy, 0.0, (-side, 1.0, 1.0))
        solid_box((gx + side * 4.0, gy), (1.7, 0.35), 0.0, 1.3)
    # South-east: a wrecked trebuchet.
    sx, sy = SIEGE_ENGINE
    ruin("trebuchet", sx, sy, -0.12)
    for (dx, dy), half in (((0.0, -1.35), (3.9, 0.3)), ((-1.3, 1.35), (2.3, 0.3)), ((3.4, -0.1), (1.0, 0.9)), ((2.6, 3.1), (0.6, 0.6))):
        solid_box(local(sx, sy, -0.12, dx, dy), half, -0.12, 1.4)
    # South-west: heaps of slag, still hot inside, and those who raked them.
    hx, hy = SLAG_HEAPS
    for dx, dy, size in ((-1.6, 1.0, 1.35), (2.6, -1.4, 1.1), (1.4, 3.4, 0.9), (-3.4, -3.2, 1.0), (-4.8, 3.6, 0.75)):
        ruin("slag", hx + dx, hy + dy, rng.uniform(0.0, math.tau), size)
        solid_cylinder((hx + dx, hy + dy), 1.45 * size, 0.9)
        EMBERS.append(godot_point(hx + dx, hy + dy, 0.6) + [round(1.2 * size, 2)])
    for k in range(4):
        prop(f"camp/remains_{'abbc'[k]}", hx + 8.0 + rng.uniform(-3, 3), hy + 3.0 + rng.uniform(-3, 3), rng.uniform(0.0, math.tau))
    # Rubble and fallen blocks scattered over the courtyard, away from the start, the exits, the
    # forges, the landmarks and the lava.
    keep_out = ([(x, y, 9.0) for x, y in exit_sites()] + [(x, y, 6.5) for x, y, _ in FORGES]
                + [(*COLOSSUS, 13.0), (*PRISON, 11.0), (*SIEGE_ENGINE, 9.0), (*SLAG_HEAPS, 9.0), (*START, 16.0)])
    for k in range(60):
        x, y, size, turn = rng.uniform(-60, 60), rng.uniform(-60, 60), rng.uniform(0.6, 1.3), rng.uniform(0.0, math.tau)
        if (math.hypot(x, y) < INNER_RADIUS + 3.5 or distance_to_lava(x, y) < 2.5
                or any(math.hypot(x - kx, y - ky) < r for kx, ky, r in keep_out)):
            continue
        rubble(x, y, size, turn)


# --- Architecture: stones at the towers' feet, stairs to the wall walk ------------------------------

def _rubble_ring(cx, cy, radius, count):
    """Stones fallen around a ruin's foot (no colliders: low enough to step over)."""
    for k in range(count):
        angle, away = deco.uniform(0.0, math.tau), radius + deco.uniform(0.5, 1.9)
        ruin(deco.choice(("rubble_heap", "rubble_few", "rubble_few")), cx + math.cos(angle) * away, cy + math.sin(angle) * away,
             deco.uniform(0.0, math.tau), round(deco.uniform(0.75, 1.2), 3))


# Stairs up the inside of the outer wall: side, where along the wall it starts (m) and which way it climbs.
WALL_STAIRS = [("north", -30.0, 1), ("east", 30.0, -1), ("west", 26.0, 1), ("north", 34.0, -1)]
# The fort kit's flight, scaled to reach the wall walk: how long, deep and tall it is (m).
STAIRS = (9.2, 2.2, 4.67)
STAIRS_SCALE = 0.62


def _wall_frame(side):
    """For a side of the outer wall: (inward unit vector, along unit vector)."""
    inward = -_outward(side)
    along = Vector((-inward.y, inward.x))
    return inward, along


def build_architecture():
    for sx in (-1, 1):
        for sy in (-1, 1):
            _rubble_ring(sx * OUTER_HALF, sy * OUTER_HALF, CORNER_TOWER_RADIUS, 6)
    _rubble_ring(*COLOSSUS, 4.5, 5)
    # Stairs climbing the inside of the outer wall to its walk.
    for side, start, direction in WALL_STAIRS:
        inward, along = _wall_frame(side)
        climb = along * direction
        middle = Vector(_side_point(side, start)) + inward * (OUTER_THICKNESS + STAIRS[1]) * 0.5 + climb * STAIRS[0] * 0.5
        yaw = math.atan2(climb.x, -climb.y)
        prop("fort/stairs", middle.x, middle.y, yaw, STAIRS_SCALE)
        solid_box((middle.x, middle.y), (STAIRS[1] * 0.5, STAIRS[0] * 0.5), yaw, STAIRS[2])


# --- Scanned rocks and props the game places (Poly Haven, CC0) -------------------------------------

def scan_rock(kind, x, y, size, height=1.0, sink=0.15, tilt=0.25):
    """One scanned rock of kind at (x, y), size metres across, sunk a little into the ground."""
    SCATTER[kind].append([*godot_point(x, y, -sink * size * height), round(deco.uniform(0.0, math.tau), 3),
                          round(deco.uniform(-tilt, tilt), 3), round(deco.uniform(-tilt, tilt), 3), round(size, 3),
                          round(height, 3)])


def prop(model, x, y, yaw, scale=1.0, fire=False, breakable=False, z=0.0):
    """A prop the game places: model is its folder in models/polyhaven/, a piece of the camp or the fort
    ("camp/tent", "fort/wall") or, for a breakable one, a kind the game's BreakableManager knows; scale is
    one number or one for each of its own axes (x, y, z in Blender); fire lights it up; breakable ones
    can be smashed."""
    size = [round(scale[0], 3), round(scale[2], 3), round(scale[1], 3)] if isinstance(scale, tuple) else scale
    PROPS.append({"model": model, "at": godot_point(x, y, z), "yaw": round(yaw, 4), "scale": size, "fire": fire,
                  "breakable": breakable})


def ruin(piece, x, y, yaw=0.0, scale=1.0, z=0.0):
    """A piece of the ruins kit (ruins_kit.py)."""
    prop("ruins/" + piece, x, y, yaw, scale, z=z)


def rubble(x, y, size, yaw):
    """Hewn blocks or a chunk of wall that came down, size times as big as the kit's; solid."""
    kind = rng.choice(("rubble_block", "rubble_chunk"))
    ruin(kind, x, y, yaw, round(size, 3))
    solid_box((x, y), (R.RUBBLE[kind][0] * 0.5 * size, R.RUBBLE[kind][1] * 0.5 * size), yaw, R.RUBBLE[kind][2] * size)


def flame(x, y, z, size=1.0):
    FLAMES.append(godot_point(x, y, z) + [size])


# How many times larger than the scan the queen's statue is.
STATUE_SIZE = 4.7
# The fort kit's pieces (fort_kit.py): how thick, long and tall each one is.
FORT = {"wall": (2.55, 7.41, 8.61), "wall_plain": (2.55, 7.41, 7.79), "wall_thick": (4.23, 14.56, 8.52), "post": (4.17, 4.85, 7.79),
        "tower": (15.84, 15.84, 13.5)}


def fort(piece, x, y, outward, thick, length, top):
    """A piece of the fort kit at (x, y), its outer face toward outward (an angle), thick and length
    metres, sunk into the ground until its top stands at top."""
    deep, long, tall = FORT[piece]
    lift = min(1.0, (deep / thick + long / length) * 0.5) ** -1.0 if piece == "tower" else 1.0
    prop("fort/" + piece, x, y, outward, (thick / deep, length / long, thick / deep if piece == "tower" else lift),
         z=top - tall * (thick / deep if piece == "tower" else 1.0))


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
ZONE_TAKEN = []
SMOKES = []
EMBERS = []


def local(x, y, yaw, dx, dy):
    """(dx, dy) in a prop's own frame, turned by yaw and moved to (x, y)."""
    c, s = math.cos(yaw), math.sin(yaw)
    return (x + dx * c - dy * s, y + dx * s + dy * c)


def place_zone(x, y, radius):
    """True (and the spot is taken) if a prop of radius fits at (x, y)."""
    if not _free_spot(x, y, radius, ZONE_TAKEN):
        return False
    ZONE_TAKEN.append((x, y, radius))
    return True


def tent(x, y, yaw, collapsed=False, scale=1.0):
    """A soldier's tent (camp_kit.py): canvas over a ridge pole, some torn, or fallen in on its poles."""
    kind = "camp/tent_fallen" if collapsed else "camp/tent_torn" if zone.random() < 0.35 else "camp/tent"
    prop(kind, x, y, yaw, round(scale, 3))
    solid_box((x, y), (1.5 * scale, 1.25 * scale), yaw, 0.9 if collapsed else 1.8 * scale)


def pavilion(x, y, yaw):
    """An officer's round, striped pavilion."""
    prop("camp/pavilion", x, y, yaw)
    solid_cylinder((x, y), 1.9, 3.0)


def wagon(x, y, yaw, broken=False):
    """A supply wagon, loaded or down on a broken wheel."""
    prop("camp/wagon_broken" if broken else "camp/wagon", x, y, yaw)
    solid_box((x, y), (1.3, 0.75), yaw, 1.3)


def weapon_rack(x, y, yaw):
    prop("camp/weapon_rack", x, y, yaw)
    solid_box((x, y), (1.0, 0.35), yaw, 1.2)


def stake_wall(x, y, yaw, length):
    """A row of crossed, sharpened stakes (cheval de frise), two metres to a piece."""
    count = max(1, round(length / 2.0))
    for k in range(count):
        px, py = local(x, y, yaw, (k + 0.5 - count * 0.5) * 2.0, zone.uniform(-0.08, 0.08))
        prop("camp/barricade", px, py, yaw + zone.uniform(-0.08, 0.08) + (math.pi if zone.random() < 0.5 else 0.0))
    solid_box((x, y), (count, 0.45), yaw, 1.0)


def banner(x, y, yaw, torn=False):
    prop("camp/banner", x, y, yaw)


def campfire(x, y):
    prop("stone_fire_pit", x, y, zone.uniform(0.0, math.tau), fire=True)
    fire_light("pit", (x, y, 1.2), 200.0, (1.0, 0.5, 0.2))
    prop("camp/tripod", x, y, zone.uniform(0.0, math.tau))
    # Logs to sit on and bedrolls around it, each turned to the fire.
    turn = zone.uniform(0.0, math.tau)
    for k, (kind, away) in enumerate((("log_seat", 1.75), ("bedroll", 2.35), ("log_seat", 1.8), ("bedroll", 2.5))):
        angle = turn + k * math.tau / 4 + zone.uniform(-0.25, 0.25)
        prop("camp/" + kind, x + math.cos(angle) * away, y + math.sin(angle) * away, angle + (math.pi * 0.5 if kind == "log_seat" else zone.uniform(2.7, 3.5)))


GRAVES = ("grave_round", "grave_round", "grave_point", "grave_shoulders", "grave_shoulders", "grave_picture", "grave_broken", "grave_ledger", "grave_wood")


def tombstone(x, y, yaw, size=1.0):
    """A grave: a stone or two boards over a heap of earth, or a slab on a low tomb."""
    ruin(zone.choice(GRAVES), x, y, yaw, round(size * zone.uniform(0.92, 1.12), 3))


def crypt(x, y, yaw):
    """A tomb house, its door barred."""
    ruin("crypt", x, y, yaw)
    solid_box((x, y), (1.85, 2.3), yaw, 3.2)
    solid_box(local(x, y, yaw, 0.0, -2.55), (0.95, 0.3), yaw, 2.4)


def open_grave(x, y, yaw):
    """A dug-up grave; the ground is cut open under it, so no one may walk over it."""
    ruin("open_grave", x, y, yaw)
    solid_box((x, y), (0.5, 1.02), yaw, 0.5)
    OPEN_GRAVES.append((x, y, yaw))


FENCE_POSTS = set()


def fence(x0, y0, x1, y1):
    """Iron railings between two stone posts (solid)."""
    length = math.hypot(x1 - x0, y1 - y0)
    yaw = math.atan2(y1 - y0, x1 - x0)
    for px, py in ((x0, y0), (x1, y1)):
        if (px, py) not in FENCE_POSTS:
            FENCE_POSTS.add((px, py))
            ruin("fence_post", px, py, yaw)
    count = max(1, round((length - 0.4) / 2.25))
    for k in range(count):
        t = (0.2 + (length - 0.4) * (k + 0.5) / count) / length
        ruin("fence_bent" if zone.random() < 0.35 else "fence", x0 + (x1 - x0) * t, y0 + (y1 - y0) * t, yaw + (math.pi if zone.random() < 0.5 else 0.0),
             ((length - 0.4) / count / 2.25, 1.0, 1.0))
    solid_box(((x0 + x1) * 0.5, (y0 + y1) * 0.5), (length * 0.5, 0.12), yaw, 1.0)


def dead_tree(x, y, size=1.0):
    ruin("tree_" + zone.choice("abc"), x, y, zone.uniform(0.0, math.tau), round(size, 3))
    solid_cylinder((x, y), 0.35 * size, 3.0 * size)


def candles(x, y):
    ruin("candles_" + zone.choice("ab"), x, y, zone.uniform(0.0, math.tau))


def bone_pile(x, y, count=8):
    """Someone who fell here: loose bones, or now and then the whole skeleton."""
    kind = "remains_body" if zone.random() < 0.16 else zone.choice(("remains_a", "remains_c")) if count < 5 else "remains_b"
    prop("camp/" + kind, x, y, zone.uniform(0.0, math.tau), round(zone.uniform(0.95, 1.15), 3))


def house_ruin(x, y, yaw, width):
    """A burned smithy's broken walls, the kit's nearest to width metres; its doorway faces the camera."""
    name = min(R.HOUSES, key=lambda kind: abs(R.HOUSES[kind][0] - width))
    wide, deep, door, _heights = R.HOUSES[name]
    ruin(name, x, y, yaw)
    half_w, half_d, thick = wide * 0.5, deep * 0.5, R.WALL * 0.5
    solid_box(local(x, y, yaw, 0.0, half_d), (half_w + thick, thick), yaw, 2.0)
    for side in (-1, 1):
        solid_box(local(x, y, yaw, side * half_w, 0.0), (thick, half_d), yaw, 2.0)
    for a, b in ((-half_w, door[0] - 0.08), (door[1] + 0.08, half_w)):
        solid_box(local(x, y, yaw, (a + b) * 0.5, -half_d), ((b - a) * 0.5, thick), yaw, 2.0)


def anvil(x, y, yaw):
    ruin("anvil", x, y, yaw)


def chimney(x, y):
    ruin("chimney", x, y, zone.uniform(-0.2, 0.2))
    solid_box((x, y), (0.72, 0.62), 0.0, 5.3)
    SMOKES.append(godot_point(x, y, 5.5))


def rails(x0, y0, x1, y1):
    length = math.hypot(x1 - x0, y1 - y0)
    yaw = math.atan2(y1 - y0, x1 - x0)
    count = max(1, round(length / 2.6))
    for k in range(count):
        t = (k + 0.5) / count
        ruin("rails", x0 + (x1 - x0) * t, y0 + (y1 - y0) * t, yaw, (length / count / 2.6, 1.0, 1.0))
    return yaw


def ore_cart(x, y, yaw):
    ruin("ore_cart", x, y, yaw)
    solid_box((x, y), (0.75, 0.55), yaw, 1.0)


def scaffold(x, y, yaw):
    ruin("scaffold", x, y, yaw)
    solid_box((x, y), (1.15, 0.6), yaw, 3.4)


def trench(points):
    """A trench: lengths of it end to end, earth heaped up where it stops and turns."""
    for a, b in zip(points, points[1:]):
        a, b = Vector(a), Vector(b)
        yaw, count = math.atan2(b.y - a.y, b.x - a.x), max(1, round((b - a).length / R.TRENCH_LONG))
        for k in range(count):
            at = a.lerp(b, (k + 0.5) / count)
            ZONE_TAKEN.append((at.x, at.y, 2.3))
            ruin("trench_" + zone.choice("ab"), at.x, at.y, yaw + (math.pi if zone.random() < 0.5 else 0.0), ((b - a).length / count / R.TRENCH_LONG, 1.0, 1.0))
    for end, before in ((points[0], points[1]), (points[-1], points[-2])):
        out = (Vector(end) - Vector(before)).normalized()
        at = Vector(end) + out * 0.7
        ruin("dirt_heap", at.x, at.y, math.atan2(out.y, out.x) + math.pi * 0.5, round(zone.uniform(0.95, 1.15), 3))
    for corner, a, b in zip(points[1:], points, points[2:]):
        # Out of the bend, where the two lengths' banks part.
        out = ((Vector(corner) - Vector(a)).normalized() + (Vector(corner) - Vector(b)).normalized()).normalized()
        at = Vector(corner) + out * 1.35
        ruin("dirt_heap", at.x, at.y, math.atan2(out.y, out.x) + math.pi * 0.5, 0.8)


def spike_row(x0, y0, x1, y1):
    length = math.hypot(x1 - x0, y1 - y0)
    yaw = math.atan2(y1 - y0, x1 - x0)
    count = max(1, round(length / 2.4))
    for k in range(count):
        t = (k + 0.5) / count
        ruin("stakes", x0 + (x1 - x0) * t, y0 + (y1 - y0) * t, yaw + zone.uniform(-0.06, 0.06), (length / count / 2.4, 1.0, 1.0))
    solid_box(((x0 + x1) * 0.5, (y0 + y1) * 0.5), (length * 0.5, 0.45), yaw, 1.0)


def crater(x, y, radius):
    """Where a burning stone came down, embers still glowing in it."""
    ruin("crater", x, y, zone.uniform(0.0, math.tau), (round(radius, 3), round(radius, 3), 1.0 + 0.15 * (radius - 1.5)))
    EMBERS.append(godot_point(x, y, 0.1) + [round(radius, 2)])


def giant_skeleton(x, y, yaw):
    """The bones of a fallen giant, on its back in the mud, ribs standing higher than a man."""
    prop("camp/giant_bones", x, y, yaw)
    solid_box(local(x, y, yaw, 1.1, 0.0), (2.3, 1.2), yaw, 1.6)
    solid_box(local(x, y, yaw, -3.2, 0.0), (2.0, 0.8), yaw, 0.7)
    solid_cylinder(local(x, y, yaw, 4.6, 0.0), 0.8, 1.2)


def supplies(x, y):
    """A camp's stores: a heap of sacks, some with a crate or a barrel by it."""
    yaw = zone.uniform(0.0, math.tau)
    prop("camp/sacks", x, y, yaw)
    beside = zone.choice(("wooden_crate_02", "wine_barrel_01", "wooden_bucket_01", None))
    if beside:
        bx, by = local(x, y, yaw, zone.uniform(-0.4, 0.4), -0.95)
        prop(beside, bx, by, zone.uniform(0.0, math.tau))


def siege_wreck(x, y):
    """A wrecked war machine: a wheel lying flat, a broken frame and splintered planks."""
    yaw = zone.uniform(0.0, math.tau)
    prop("camp/wreck", x, y, yaw)
    solid_box(local(x, y, yaw, 1.4, 0.5), (1.7, 0.4), yaw, 0.6)


def spear(x, y):
    prop("camp/lost_spear", x, y, zone.uniform(0.0, math.tau), round(zone.uniform(0.85, 1.05), 3))


def weapon_debris(x, y):
    """A sword, a shield or a volley of arrows left where they fell."""
    prop("camp/" + zone.choice(("lost_sword", "lost_sword", "lost_shield", "lost_shield", "arrows")), x, y, zone.uniform(0.0, math.tau))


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
    for x, y, yaw in [(12.5, -38.5, 3.9), (-23.5, -53.5, 0.6)]:
        if place_zone(x, y, 2.9):
            pavilion(x, y, yaw)
    for x, y, yaw, broken in [(-12.0, -38.5, 0.8, False), (12.5, -46.0, -0.6, True), (21.0, -49.0, 1.5, False)]:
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
                elif place_zone(gx, gy, 0.7):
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
    scatter_zone(-50.0, 0.0, 10.0, 28.0, 25, 0.8, lambda x, y: tombstone(x, y, zone.uniform(-0.5, 0.5)))
    # C · A quarter of ruined smithies, east: houses, anvils, a rail line with ore carts, chimneys.
    for x, y, yaw, width, depth in [(43.0, 20.0, 0.1, 6.5, 5.0), (55.0, 24.0, -0.05, 5.5, 4.5), (42.0, -16.0, 0.0, 6.0, 5.0),
                                    (55.5, -14.0, 0.08, 5.0, 4.5), (56.0, 6.5, 0.0, 4.5, 4.0)]:
        if place_zone(x, y, max(width, depth) * 0.62):
            house_ruin(x, y, yaw, width)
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
    scatter_zone(49.0, 2.0, 12.0, 27.0, 4, 3.2, lambda x, y: house_ruin(x, y, zone.uniform(-0.15, 0.15), zone.uniform(4.0, 6.0)))
    scatter_zone(49.0, 2.0, 12.0, 27.0, 5, 0.6, lambda x, y: anvil(x, y, zone.uniform(0.0, math.tau)))
    scatter_zone(49.0, 2.0, 12.0, 27.0, 8, 0.9, supplies)
    scatter_zone(49.0, 2.0, 12.0, 27.0, 2, 0.8, chimney)
    # D · A battlefield's wreckage, north: trenches, stakes, craters, a fallen giant, spears, smoke.
    for x, y in [(-13.0, 52.0), (-17.0, 50.0), (15.0, 47.0), (18.0, 45.0), (-20.0, 48.0), (12.0, 52.0), (24.0, 50.0), (-24.0, 52.0)]:
        if place_zone(x, y, 4.0):
            giant_skeleton(x, y, 0.3)
            break
    trench([(-28.0, 40.0), (-18.0, 41.5), (-9.0, 39.5)])
    trench([(9.0, 56.5), (18.0, 54.5), (28.0, 56.0)])
    for x0, y0, x1, y1 in [(-27.0, 44.5, -19.0, 46.0), (10.0, 51.0, 17.0, 50.0), (-8.0, 58.0, -2.5, 58.5)]:
        mx, my = (x0 + x1) * 0.5, (y0 + y1) * 0.5
        if place_zone(mx, my, math.hypot(x1 - x0, y1 - y0) * 0.5):
            spike_row(x0, y0, x1, y1)
    for x, y, radius in [(-5.0, 44.0, 2.4), (13.0, 41.0, 1.8), (22.0, 47.0, 2.8), (-22.0, 55.0, 2.2), (-12.0, 50.5, 1.6)]:
        if place_zone(x, y, radius + 0.6):
            crater(x, y, radius)
    scatter_zone(0.0, 50.0, 28.0, 11.0, 40, 0.3, spear)
    scatter_zone(0.0, 50.0, 28.0, 11.0, 4, 2.4, lambda x, y: crater(x, y, zone.uniform(1.5, 2.6)))
    scatter_zone(0.0, 50.0, 28.0, 11.0, 3, 2.6, siege_wreck)
    scatter_zone(0.0, 50.0, 28.0, 11.0, 20, 0.5, weapon_debris)
    scatter_zone(0.0, 50.0, 28.0, 11.0, 16, 0.7, bone_pile)
    scatter_zone(0.0, 50.0, 28.0, 11.0, 5, 0.5, lambda x, y: banner(x, y, zone.uniform(0.0, math.tau), True))
    # Everywhere: bones and broken weapons over the courtyard.
    for k in range(320):
        x, y = zone.uniform(-62.0, 62.0), zone.uniform(-62.0, 62.0)
        if math.hypot(x, y) < INNER_RADIUS + 2.0 or not place_zone(x, y, 0.25):
            continue
        if zone.random() < 0.6:
            bone_pile(x, y, zone.randint(2, 5))
        else:
            weapon_debris(x, y)
    print("ZONES", len(SMOKES), "smokes,", len(EMBERS), "ember beds,", len(OPEN_GRAVES), "open graves")


def dig_graves():
    """Cuts the ground open under the dug-up graves; each piece lines its own pit."""
    pits = []
    for x, y, yaw in OPEN_GRAVES:
        bpy.ops.mesh.primitive_cube_add(size=2.0, location=(x, y, -0.4), rotation=(0.0, 0.0, yaw), scale=(R.GRAVE_HALF[0] + 0.11, R.GRAVE_HALF[1] + 0.11, 1.0))
        pits.append(bpy.context.object)
    bpy.ops.object.select_all(action='DESELECT')
    for pit in pits:
        pit.select_set(True)
    bpy.context.view_layer.objects.active = pits[0]
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    bpy.ops.object.join()
    holes, ground = bpy.context.object, bpy.data.objects["plateau"]
    modifier = ground.modifiers.new("graves", 'BOOLEAN')
    modifier.operation, modifier.solver, modifier.object = 'DIFFERENCE', 'EXACT', holes
    bpy.context.view_layer.objects.active = ground
    bpy.ops.object.modifier_apply(modifier=modifier.name)
    bpy.data.objects.remove(holes)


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


def _torch(x, y, facing):
    """A torch in an iron basket on a wall face at (x, y), sticking out toward facing (a unit vector on
    the ground), and its fire light."""
    ruin("sconce", x, y, math.atan2(facing.x, -facing.y), z=TORCH_HEIGHT)
    head = Vector((x, y)) + facing * 0.6
    flame(head.x, head.y, TORCH_HEIGHT + 0.1)
    fire_light("torch", (head.x, head.y, TORCH_HEIGHT + 0.3), 120.0, (1.0, 0.55, 0.25))


def build_torches():
    """Torches along the inside of the outer wall, on the outside of the inner wall, and on the
    inner gates' posts, so pools of firelight mark the walls and the way through them."""
    inner_end = OUTER_HALF - CORNER_TOWER_RADIUS - 2.0
    for side in SIDES:
        if side == "south":
            continue
        inward = -_outward(side)
        along = -inner_end + 6.0
        while along < inner_end:
            if not any(a - 3.0 < along < b + 3.0 for s2, a, b in BREACHES if s2 == side):
                x, y = Vector(_side_point(side, along)) + inward * (OUTER_THICKNESS * 0.5)
                _torch(x, y, inward)
            along += 18.0
    for gate, width in INNER_GATES:
        for post in (-1, 1):
            angle = math.radians(gate) + post * (width * 0.5 + 1.2) / INNER_RADIUS
            out = Vector((math.cos(angle), math.sin(angle)))
            x, y = out * (INNER_RADIUS + 1.5)
            _torch(x, y, out)


# --- The corner with heights ------------------------------------------------------------------------

def _in_corner(x, y):
    """Where the terraces and the river have taken the place of what stood there."""
    if max(abs(x), abs(y)) > OUTER_HALF - 3.2 or math.hypot(x, y) < INNER_RADIUS + 3.0:
        return False
    return (x > 23.0 and y < -20.5) or H.to_melt(x, y) < 1.8 or (x > 56.0 and -20.5 <= y < -13.0)


def _clear_corner():
    def blender(at):
        return at[0], -at[2]
    for things in (PROPS, FLAMES, SMOKES, EMBERS, *SCATTER.values()):
        things[:] = [entry for entry in things if not _in_corner(*blender(entry["at"] if isinstance(entry, dict) else entry))]
    COLLIDERS[:] = [c for c in COLLIDERS if not _in_corner(*c["center"])]
    BRIDGES[:] = [b for b in BRIDGES if not _in_corner(*b["center"])]
    LIGHTS[:] = [entry for entry in LIGHTS if entry["kind"] == "sea" or not _in_corner(*entry["at"][:2])]


def _raise_to_ground():
    """Everything placed on a height or a bank stands as high as the ground does there."""
    for things in (PROPS, FLAMES, SMOKES, EMBERS, *SCATTER.values()):
        for entry in things:
            at = entry["at"] if isinstance(entry, dict) else entry
            if abs(at[0]) < OUTER_HALF - 3.0 and abs(at[2]) < OUTER_HALF - 3.0:
                # (What lies in the river lies on its bed, but shows.)
                at[1] = round(at[1] + max(H.height_at(at[0], -at[2]), H.MELT + 0.02), 3)
    for c in COLLIDERS:
        if max(abs(k) for k in c["center"]) < OUTER_HALF - 3.0:
            c["height"] += max(H.height_at(*c["center"]), 0.0)
    for entry in LIGHTS:
        x, y, z = entry["at"]
        if entry["kind"] != "sea" and max(abs(x), abs(y)) < OUTER_HALF - 3.0:
            entry["at"] = (x, y, z + H.height_at(x, y))


def _on_level(x, y, radius):
    """The ground is level that far round a point, and nothing leads up or down there."""
    here = H.height_at(x, y)
    return all(abs(H.height_at(x + math.cos(k * 0.785) * radius, y + math.sin(k * 0.785) * radius) - here) < 0.02 for k in range(8))


def _corner_torch(x, y, turn=0.0):
    """A burning post of stone at a terrace's edge or a bridge's head."""
    ruin("pillar", x, y, turn, 0.62)
    PROPS[-1]["holds_flame"] = True
    solid_cylinder((x, y), 0.36, 2.2)
    flame(x, y, 2.3, 1.15)
    LIGHTS.append({"kind": "torch", "at": (x, y, 2.75)})


def build_heights():
    """Terraces, stairs, bridges and what stands on and around them; every number is random by its own stream, so the
    rest of the map stays as it was."""
    build_relief()
    _clear_corner()
    del CRACKS[OLD_CRACK]
    taken = ZONE_TAKEN
    taken[:] = [spot for spot in taken if not _in_corner(*spot[:2])]
    # The forge on its terrace, still burning; it looks down the broad stairs.
    fx, fy = TERRACE_FORGE
    ruin("forge", fx, fy, 0.0)
    solid_box((fx, fy), (1.85, 1.25), 0.0, 1.2)
    solid_box((fx, fy + 1.95), (1.15, 0.95), 0.0, 7.0)
    solid_box((fx - 2.45, fy), (0.6, 0.35), 0.0, 1.0)
    for dx in (-0.45, 0.4):
        flame(fx + dx, fy - 0.1, 1.2, 1.5)
    LIGHTS.append({"kind": "forge", "at": (fx, fy - 1.6, 2.0)})
    SMOKES.append(godot_point(fx, fy + 1.95, 7.2))
    taken.append((fx, fy, 3.6))
    # The war machine that shelled the keep from the battery.
    ruin("trebuchet", *BATTERY_ENGINE, math.radians(118.0))
    solid_box(BATTERY_ENGINE, (2.7, 1.5), math.radians(118.0), 1.6)
    taken.append((*BATTERY_ENGINE, 4.0))
    for x, y, radius in ((*H.STAIRS["stairs_broad"]["head"], 3.6), (*H.STAIRS["stairs_west"]["head"], 3.0), (*H.STAIRS["stairs_watch"]["head"], 2.6),
                         (*H.STAIRS["stairs_battery"]["head"], 3.4), (*H.STAIRS["stairs_tower"]["head"], 2.6), (44.0, -36.6, 2.4), (54.5, -36.6, 2.4),
                         (26.25, -61.0, 6.0), (*H.ARCHES["bridge_south"]["at"], 5.4), (*H.ARCHES["bridge_north"]["at"], 5.0),
                         *[(x, y, 1.6) for x, y in TREASURES]):
        taken.append((x, y, radius))
    for x, y in CORNER_TORCHES:
        _corner_torch(x, y, ledge.uniform(-0.1, 0.1))
        taken.append((x, y, 1.0))

    def strew(box, count, radius, build, level=True):
        x0, y0, x1, y1 = box
        placed = 0
        for _ in range(count * 14):
            x, y = ledge.uniform(x0, x1), ledge.uniform(y0, y1)
            if placed >= count or max(abs(x), abs(y)) > OUTER_HALF - 3.2:
                continue
            if H.to_melt(x, y) < radius + 0.9 or (level and not _on_level(x, y, radius + 0.35)) or not _free_spot(x, y, radius, taken):
                continue
            taken.append((x, y, radius))
            build(x, y)
            placed += 1

    def block(x, y, sizes=(0.7, 1.25)):
        kind, size, turn = ledge.choice(("rubble_block", "rubble_chunk")), ledge.uniform(*sizes), ledge.uniform(0.0, math.tau)
        ruin(kind, x, y, turn, round(size, 3))
        solid_box((x, y), (RUBBLE_SOLID[kind][0] * 0.5 * size, RUBBLE_SOLID[kind][1] * 0.5 * size), turn, RUBBLE_SOLID[kind][2] * size)

    def broken(kind, x, y):
        prop(kind, x, y, ledge.uniform(0.0, math.tau), round(ledge.uniform(0.95, 1.1), 3), breakable=True)

    def heap(x, y):
        ruin(ledge.choice(("rubble_heap", "rubble_few", "rubble_few")), x, y, ledge.uniform(0.0, math.tau), round(ledge.uniform(0.75, 1.25), 3))
    forge_box, watch_box = (25.5, -41.0, 44.0, -26.0), (37.2, -33.0, 44.0, -26.4)
    battery_box, tower_box = (53.6, -48.0, 63.6, -31.0), (57.4, -36.0, 63.6, -31.0)
    court, island = (23.0, -62.0, 40.0, -42.0), (45.5, -62.0, 61.8, -48.5)
    # The smithy's yard.
    strew(forge_box, 3, 0.75, lambda x, y: anvil(x, y, ledge.uniform(0.0, math.tau)))
    strew(forge_box, 3, 1.0, lambda x, y: broken("wooden_barrels_01", x, y))
    strew(forge_box, 4, 0.7, lambda x, y: broken("wooden_crate_01", x, y))
    strew(forge_box, 1, 1.4, lambda x, y: ore_cart(x, y, ledge.uniform(0.0, math.tau)))
    strew(watch_box, 3, 0.45, lambda x, y: broken(ledge.choice(URNS), x, y))
    strew(watch_box, 1, 0.7, lambda x, y: banner(x, y, 0.2, True))
    # The battery: shot for the engine, stores, the dead.
    strew(battery_box, 6, 0.8, lambda x, y: block(x, y, (0.5, 0.75)))
    strew(battery_box, 4, 0.7, lambda x, y: broken("wooden_crate_01", x, y))
    strew(battery_box, 2, 1.0, lambda x, y: broken("wooden_barrels_01", x, y))
    strew(battery_box, 2, 0.6, lambda x, y: banner(x, y, ledge.uniform(-0.4, 0.4), True))
    strew(tower_box, 2, 0.45, lambda x, y: broken(ledge.choice(URNS), x, y))
    # The court before the broad stairs, the way to the gate, and the far bank.
    strew(court, 5, 1.2, block)
    strew(court, 2, 1.6, lambda x, y: ruin("scaffold", x, y, ledge.uniform(0.0, math.tau)) or solid_box((x, y), (0.9, 0.6), 0.0, 1.2))
    strew(court, 3, 1.0, lambda x, y: dead_tree(x, y, ledge.uniform(0.9, 1.25)))
    strew(court, 4, 0.45, lambda x, y: broken(ledge.choice(URNS), x, y))
    strew(island, 6, 1.2, block)
    strew(island, 2, 2.4, siege_wreck)
    strew(island, 2, 2.2, lambda x, y: crater(x, y, ledge.uniform(1.3, 1.8)))
    strew(island, 3, 0.9, lambda x, y: dead_tree(x, y, ledge.uniform(0.9, 1.3)))
    strew((45.0, -34.0, 62.0, -21.0), 5, 1.1, block)
    everywhere = (22.0, -62.0, 62.0, -20.0)
    strew(everywhere, 26, 0.7, heap)
    strew(everywhere, 18, 0.3, spear)
    strew(everywhere, 22, 0.45, weapon_debris)
    strew(everywhere, 30, 0.6, lambda x, y: bone_pile(x, y, ledge.randint(3, 6)))
    # Rocks along the river: great ones in its bends, smaller ones on its banks and pebbles about.
    for x, y, half in H.COURSE:
        for side in (-1, 1):
            for _ in range(3):
                angle = ledge.uniform(0.0, math.tau)
                px, py = x + math.cos(angle) * (half + ledge.uniform(0.0, 1.6)), y + math.sin(angle) * (half + ledge.uniform(0.0, 1.6))
                away = H.to_melt(px, py)
                if not -0.35 < away < 1.5 or max(abs(px), abs(py)) > OUTER_HALF + 1.0 or abs(H.height_at(px, py) - H.bank_height(away)) > 0.01:
                    continue
                if any(math.dist((px, py), spot[:2]) < 5.0 and H.height_at(px + dx, py + dy) > 0.05 for spot in ((41.15, -56.6), (54.1, -25.7), (45.3, -36.6), (53.0, -36.6))
                       for dx, dy in ((0.9, 0.0), (-0.9, 0.0), (0.0, 0.9), (0.0, -0.9))):
                    continue
                size = ledge.uniform(0.35, 0.8) if away > 0.3 else ledge.uniform(0.6, 1.35)
                scan_rock(ledge.choice(("rock_07", "rock_09", "boulder_01")), px, py, size, ledge.uniform(0.6, 0.9), 0.3, 0.4)
    for _ in range(420):
        x, y = ledge.uniform(23.0, 62.0), ledge.uniform(-62.0, -19.0)
        if _in_corner(x, y) and H.to_melt(x, y) > 0.2 and abs(H.height_at(x, y) - H.bank_height(H.to_melt(x, y))) < 0.01:
            scan_rock("pebble", x, y, ledge.uniform(0.1, 0.3), 0.8, 0.2, 0.5)
    _raise_to_ground()
    for piece in T.PIECES:
        ruin(piece, *T.middle(piece))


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
        "heights": H.layout(),
        "treasures": [godot_point(x, y, H.height_at(x, y)) for x, y in TREASURES],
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
    build_architecture()
    build_lights()
    build_scatter()
    build_zones()
    dig_graves()
    build_breakables()
    build_torches()
    build_heights()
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
