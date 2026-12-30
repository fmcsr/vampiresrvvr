"""What the bosses and the elite wear and carry, made on the hero's rig for bosses.py to put together.

Three kinds of parts end up in one skinned mesh with one baked set of textures (skeleton.py's):
- the outfit packs' own parts (boots, trousers, bracers, the bare body), loosened from their pack
  (take()), lightened and worn dark: their textures keep the seams, straps and folds;
- hard things built here: a heavy crossbow, a cleaver on an axe's haft, curved daggers, a lantern, a
  spade, chains, hooks, an iron mask, shoulder plates;
- cloth that really hangs: a sheet with tears cut in it is laid round the body in a pose the boss is
  often in (Pose), falls over it as cloth (drape()), takes the weights of the body under it
  (follow()) and is carried back to the rig's rest pose, so in that pose it hangs just as it fell.

Weapons are built in the hand's space, like the hero's sword: the origin in the fist, +Z leaving it on
the thumb's side, +Y pointing on from the knuckles, +X out of the back of the hand (the right one's).
"""
import math
import os
import random

import bmesh
import bpy
import numpy
from mathutils import Euler, Matrix, Vector, noise
from mathutils.kdtree import KDTree

import bones as B
import hero as H
import hero_gear as G
import painted as P
import skeleton as K

OUTFITS = os.path.join(H.SOURCES, "outfits_fantasy", "glTF", "Outfits", "%s.gltf")
TEXTURES = os.path.join(H.SOURCES, "outfits_fantasy", "Textures")
BODY_TEXTURES = os.path.dirname(H.BODY)
# The packs' painted textures: (color, normals, occlusion-roughness-metal or None).
SHEETS = {
    "ranger": [os.path.join(TEXTURES, "Ranger", "T_Ranger_%s.png" % kind) for kind in ("BaseColor", "Normal", "ORM")],
    "peasant": [os.path.join(TEXTURES, "Peasant", "T_Peasant_%s.png" % kind) for kind in ("BaseColor", "Normal", "ORM")],
    "hands": [os.path.join(TEXTURES, "Base", "T_Regular_Male_%s.png" % kind) for kind in ("Dark_BaseColor", "Normal")] + [None],
    "body": [os.path.join(BODY_TEXTURES, "T_Superhero_Male_%s.png" % kind) for kind in ("Dark", "Normal")] + [None],
}
# At most this many bones move a vertex (what the game's meshes keep).
INFLUENCES = 4

rng = random.Random(5)


# --- Shapes -----------------------------------------------------------------------------------------

def smooth(edge0, edge1, x):
    return K.P_smooth(edge0, edge1, x)


def table(x, stops):
    """A smooth curve through stops [(x, value)]."""
    if x <= stops[0][0]:
        return stops[0][1]
    for (x0, v0), (x1, v1) in zip(stops, stops[1:]):
        if x <= x1:
            return v0 + (v1 - v0) * smooth(x0, x1, x)
    return stops[-1][1]


def mesh(name, vertices, faces, soft=True, tidy=True):
    bm = bmesh.new()
    made = [bm.verts.new(v) for v in vertices]
    for face in faces:
        bm.faces.new([made[i] for i in face])
    if tidy:
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-6)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    obj = P.mesh_object(name, bm)
    for polygon in obj.data.polygons:
        polygon.use_smooth = soft
    return obj


def crisp(obj, angle=34.0):
    """Smooth shading that breaks at edges sharper than angle."""
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    for face in bm.faces:
        face.smooth = True
    for edge in bm.edges:
        edge.smooth = len(edge.link_faces) == 2 and edge.calc_face_angle(0.0) < math.radians(angle)
    bm.to_mesh(obj.data)
    bm.free()
    return obj


def loft(name, rings, caps=True, angle=34.0):
    """A skin over rings of points (each closed, all the same length)."""
    count = len(rings[0])
    vertices = [p for ring in rings for p in ring]
    faces = []
    for i in range(len(rings) - 1):
        for j in range(count):
            k = (j + 1) % count
            faces.append((i * count + j, i * count + k, (i + 1) * count + k, (i + 1) * count + j))
    if caps:
        faces.append(tuple(range(count))[::-1])
        faces.append(tuple(range((len(rings) - 1) * count, len(rings) * count)))
    return crisp(mesh(name, vertices, faces), angle)


def grid(name, rows, closed=False, tidy=False):
    """A sheet through rows of points."""
    count = len(rows[0])
    faces = []
    for i in range(len(rows) - 1):
        for j in range(count if closed else count - 1):
            k = (j + 1) % count
            faces.append((i * count + j, i * count + k, (i + 1) * count + k, (i + 1) * count + j))
    return mesh(name, [p for row in rows for p in row], faces, tidy=tidy)


def box(name, size, at=(0.0, 0.0, 0.0), turn=(0.0, 0.0, 0.0), chamfer=0.003):
    """A box of full size with its edges broken."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for vertex in bm.verts:
        vertex.co = Vector((vertex.co.x * size[0], vertex.co.y * size[1], vertex.co.z * size[2]))
    if chamfer > 0.0:
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=min(chamfer, min(size) * 0.35), segments=1, affect='EDGES')
    obj = P.mesh_object(name, bm)
    obj.data.transform(Matrix.Translation(at) @ Euler(turn).to_matrix().to_4x4())
    return crisp(obj)


def frames(points):
    """Two directions across a path at each of its points, turning with it as little as they can."""
    points = [Vector(p) for p in points]
    across, made = None, []
    for i, point in enumerate(points):
        ahead = (points[min(i + 1, len(points) - 1)] - points[max(i - 1, 0)]).normalized()
        if across is None:
            helper = Vector((0.0, 0.0, 1.0)) if abs(ahead.z) < 0.9 else Vector((1.0, 0.0, 0.0))
            across = ahead.cross(helper).normalized()
        else:
            across = (across - ahead * across.dot(ahead)).normalized()
        made.append((point, across.copy(), ahead.cross(across).normalized()))
    return made


def tube(name, points, radii, sides=8, flat=1.0, caps=True, closed=False):
    """A tube along points; radii one number or one for each point; flat squashes it."""
    if isinstance(radii, (int, float)):
        radii = [radii] * len(points)
    rings = [[point + (a * math.cos(math.tau * j / sides) + b * math.sin(math.tau * j / sides) * flat) * radius for j in range(sides)]
             for (point, a, b), radius in zip(frames(points), radii)]
    if closed:
        rings.append(rings[0])
    return loft(name, rings, caps and not closed, 60.0)


def ring(name, at, radius, wire, count=12, sides=5, turn=Matrix.Identity(4), stretch=1.0):
    """A closed ring lying flat (its axis +Z) before turn; stretch lengthens it along its Y."""
    rings = []
    for i in range(count):
        a = math.tau * i / count
        out = Vector((math.cos(a), math.sin(a) * stretch, 0.0))
        rings.append([out * radius + (Vector((math.cos(a), math.sin(a), 0.0)) * math.cos(math.tau * j / sides) + Vector((0.0, 0.0, math.sin(math.tau * j / sides)))) * wire
                      for j in range(sides)])
    rings.append(rings[0])
    obj = loft(name, rings, False, 60.0)
    obj.data.transform(Matrix.Translation(at) @ turn)
    return obj


def turned(name, profile, sides=12, at=(0.0, 0.0, 0.0), turn=Matrix.Identity(4), angle=34.0):
    """Turned round +Z from a profile [(z, radius)]."""
    rings = [[Vector((math.cos(math.tau * j / sides) * r, math.sin(math.tau * j / sides) * r, z)) for j in range(sides)] for z, r in profile]
    obj = crisp(loft(name, rings, True), angle)
    obj.data.transform(Matrix.Translation(at) @ turn)
    return obj


def stud(at, normal, radius=0.007, height=0.6):
    """A rivet's head."""
    rings = [[Vector((math.cos(math.tau * j / 6) * r, math.sin(math.tau * j / 6) * r, z)) for j in range(6)]
             for r, z in ((radius, -radius * 0.3), (radius * 0.85, radius * height * 0.6), (radius * 0.35, radius * height))]
    obj = loft("stud", rings, True, 80.0)
    obj.data.transform(Matrix.Translation(at) @ Vector(normal).to_track_quat('Z', 'Y').to_matrix().to_4x4())
    return obj


def chain(points, pitch=0.03, wire=0.0048, count=7, sides=4):
    """Links along a path, each turned a quarter from the last."""
    points = [Vector(p) for p in points]
    lengths = [0.0]
    for a, b in zip(points, points[1:]):
        lengths.append(lengths[-1] + (b - a).length)
    links = []
    for k in range(int(lengths[-1] / pitch)):
        at = (k + 0.5) * pitch
        i = max(index for index in range(len(points) - 1) if lengths[index] <= at)
        t = (at - lengths[i]) / max(lengths[i + 1] - lengths[i], 1e-6)
        middle = points[i].lerp(points[i + 1], t)
        along = (points[i + 1] - points[i]).normalized()
        turn = along.to_track_quat('Y', 'Z').to_matrix().to_4x4() @ Matrix.Rotation(math.radians(45.0 + 90.0 * (k % 2)), 4, 'Y')
        links.append(ring("link", middle, pitch * 0.44, wire, count, sides, turn, 1.55))
    return P.join(links, "chain")


def spline(points, steps):
    """A smooth curve through points (Catmull-Rom)."""
    points = [Vector(p) for p in points]
    ends = [points[0] * 2.0 - points[1]] + points + [points[-1] * 2.0 - points[-2]]
    made = []
    for i in range(len(points) - 1):
        a, b, c, d = ends[i:i + 4]
        for s in range(steps):
            t = s / steps
            made.append(0.5 * ((b * 2.0) + (c - a) * t + (a * 2.0 - b * 5.0 + c * 4.0 - d) * t * t + (b * 3.0 - a - c * 3.0 + d) * t ** 3))
    return made + [points[-1]]


def band(name, tree, points, width, thickness, lift=0.002):
    """A strap lying on a surface along points (each moved onto the surface first)."""
    path = []
    for point in points:
        hit, normal, _index, _distance = tree.find_nearest(Vector(point))
        path.append((hit + normal * lift, normal))
    rings = []
    for i, (point, normal) in enumerate(path):
        ahead = (path[min(i + 1, len(path) - 1)][0] - path[max(i - 1, 0)][0]).normalized()
        side = ahead.cross(normal).normalized() * width * 0.5
        out = side.cross(ahead).normalized() * thickness
        if out.dot(normal) < 0.0:
            out.negate()
        rings.append([point - side, point + side, point + side * 0.86 + out, point - side * 0.86 + out])
    return loft(name, rings, True, 50.0), path


def move(obj, matrix):
    obj.data.transform(matrix)
    if matrix.determinant() < 0.0:
        obj.data.flip_normals()
    return obj


def triangles(obj):
    return sum(len(polygon.vertices) - 2 for polygon in obj.data.polygons)


# --- Surfaces ---------------------------------------------------------------------------------------

def _image(s, path, data=False):
    """A pack's texture through the part's own UVs."""
    node = s.nodes.new('ShaderNodeTexImage')
    node.image = bpy.data.images.load(path, check_existing=True)
    if data:
        node.image.colorspace_settings.name = 'Non-Color'
    uv = s.nodes.new('ShaderNodeUVMap')
    uv.uv_map = "scan"
    s.link(uv.outputs[0], node.inputs['Vector'])
    return node.outputs['Color']


def _with_normals(s, path, strength=1.0):
    """Adds a pack's normal map under the surface's own relief."""
    node = s.nodes.new('ShaderNodeNormalMap')
    node.uv_map = "scan"
    node.inputs['Strength'].default_value = strength
    s.link(_image(s, path, True), node.inputs['Color'])
    socket = s.principled.inputs['Normal']
    if socket.links:
        socket = socket.links[0].from_node.inputs['Normal']
    s.link(node.outputs['Normal'], socket)


def _scaled(s, color, factor):
    """A color times a number that may go over 1."""
    node = s.nodes.new('ShaderNodeVectorMath')
    node.operation = 'SCALE'
    s.link(color, node.inputs[0])
    if isinstance(factor, (int, float)):
        node.inputs['Scale'].default_value = factor
    else:
        s.link(factor, node.inputs['Scale'])
    return node.outputs[0]


def _height(s, low, high):
    """0 below low to 1 above high (metres over the ground, in the pose it's baked in)."""
    return s.map_range(s.axis(s.geometry.outputs['Position'], 'Z'), low, high)


def _muddy(s, color, low, high, mud=(0.085, 0.062, 0.044)):
    """Mud climbing up from the hem in patches, dried in crusts and splashes."""
    climb = s.math('SUBTRACT', s.math('ADD', _height(s, high, low), s.math('MULTIPLY', s.noise(8.0, 7.0, 0.65), 0.8)), 0.66)
    crust = s.mix('MULTIPLY', 1.0, s.rgb(mud), s.ramp(s.noise(27.0, 6.0, 0.7), [(0.33, (0.4, 0.4, 0.4)), (0.66, (1.0, 1.0, 1.0))]))
    return s.mix('MIX', s.math('MULTIPLY', s.map_range(climb, 0.0, 0.34), 0.78), color, crust)


def _bloody(s, color, amount, scale=6.0, fresh=0.35):
    """Dried blood: amount (0..1, a number or a socket) of it covered, running down in streaks, black
    where it's thick."""
    splash = s.noise(scale, 8.0, 0.68, 0.9)
    runs = s.noise(scale * 2.6, 4.0, 0.55, 0.15, (1.0, 1.0, 0.09))
    wet = s.math('ADD', s.math('MULTIPLY', splash, 0.55), s.math('MULTIPLY', runs, 0.45))
    over = s.math('SUBTRACT', wet, s.math('SUBTRACT', 0.8, s.math('MULTIPLY', amount, 0.62)))
    mask = s.map_range(over, 0.0, 0.05)
    dark = s.ramp(s.map_range(over, 0.0, 0.2), [(0.0, (0.06 + 0.09 * fresh, 0.015, 0.011)), (0.45, (0.038 + 0.06 * fresh, 0.009, 0.007)), (1.0, (0.017, 0.006, 0.005))])
    drops = s.map_range(s.noise(scale * 9.0, 2.0, 0.4), 0.68, 0.72)
    mask = s.math('ADD', mask, s.math('MULTIPLY', drops, s.map_range(amount if not isinstance(amount, (int, float)) else s.math('ADD', amount, 0.0), 0.05, 0.4)))
    return s.mix('MIX', s.math('MULTIPLY', mask, 0.93), color, dark), mask


def pack(name, sheet, tint, lift=5.0, own=0.2, metal=(0.1, 0.097, 0.093), relief=1.0, mud=None, scan=None, blood=0.0, ash=0.25, depth=0.7, shine=0.75):
    """A pack's painted parts worn dark: how light they're painted (times lift, evened out by a lower
    depth) keeps the seams, straps and folds, tint gives the color, own is how much of their own color
    stays and shine how metallic their metal is (at 0 it's all cloth)."""
    s = K.Surface(name)
    color_path, normal_path, orm_path = SHEETS[sheet]
    painted = _image(s, color_path)
    shade = _scaled(s, s.rgb(tint), s.math('MULTIPLY', s.math('POWER', s.gray(painted), depth), 0.6))
    color = s.mix('MIX', own, _scaled(s, shade, lift), painted)
    rough, metallic = 0.92, 0.0
    if orm_path and shine > 0.0:
        split = s.nodes.new('ShaderNodeSeparateColor')
        s.link(_image(s, orm_path, True), split.inputs[0])
        metallic = s.math('MULTIPLY', split.outputs[2], shine)
        rough = s.map_range(split.outputs[1], 0.0, 1.0, 0.35, 0.95)
        color = s.mix('MIX', split.outputs[2], color, _scaled(s, s.rgb(metal), s.math('MULTIPLY', s.gray(painted), 2.2)))
    color = s.mix('MULTIPLY', 1.0, color, s.ramp(s.noise(6.0, 5.0), [(0.34, (0.62, 0.6, 0.58)), (0.66, (1.0, 1.0, 1.0))]))
    grain = s.gray(s.scan(*scan)) if scan else s.noise(70.0, 5.0, 0.7)
    if scan:
        color = s.mix('MULTIPLY', 0.7, color, s.ramp(grain, [(0.04, (0.3, 0.3, 0.3)), (0.45, (1.0, 1.0, 1.0))]))
    if blood > 0.0:
        color, _mask = _bloody(s, color, blood)
    if mud:
        color = _muddy(s, color, *mud)
    made = s.done(color, rough, metallic, grain, 0.002, grime=tuple(t * 0.35 + 0.004 for t in tint), ash=ash)
    _with_normals(s, normal_path, relief)
    return made


def wool(name, dye, mud=None, worn=(0.2, 0.18, 0.15), weave=("hessian_230", 0.34), blood=0.0, ash=0.3, trim=None):
    """Heavy cloth gone thin and dirty: patches faded to worn, streaks down the folds, mud at the hem.
    trim: the color of the worn embroidery where the mesh's points are marked with it (see cloak)."""
    s = K.Surface(name)
    threads = s.gray(s.scan(*weave))
    color = s.mix('MIX', s.map_range(s.noise(11.0, 9.0, 0.72), 0.44, 0.74), s.rgb(dye), s.rgb(tuple(d * 0.4 + w * 0.6 for d, w in zip(dye, worn))))
    color = s.mix('MIX', s.math('MULTIPLY', s.edges(0.012, 0.5), 0.5), color, s.rgb(worn))
    streaks = s.noise(13.0, 6.0, 0.65, 0.3, (1.0, 1.0, 0.1))
    color = s.mix('MULTIPLY', 1.0, color, s.ramp(streaks, [(0.34, (0.36, 0.35, 0.34)), (0.6, (1.0, 1.0, 1.0))]))
    color = s.mix('MULTIPLY', 1.0, color, s.ramp(s.noise(3.0, 4.0), [(0.36, (0.55, 0.55, 0.55)), (0.6, (1.0, 1.0, 1.0))]))
    color = s.mix('MULTIPLY', 1.0, color, s.ramp(threads, [(0.04, (0.35, 0.35, 0.35)), (0.42, (1.0, 1.0, 1.0))]))
    if trim:
        stitched = s.math('MULTIPLY', s.map_range(_given(s, "trim"), 0.35, 0.6), s.map_range(s.noise(26.0, 5.0, 0.7), 0.62, 0.46))
        color = s.mix('MIX', stitched, color, s.mix('MULTIPLY', 1.0, s.rgb(trim), s.ramp(s.noise(70.0, 2.0), [(0.35, (0.45, 0.42, 0.4)), (0.6, (1.2, 1.2, 1.2))])))
    if blood > 0.0:
        color, _mask = _bloody(s, color, blood)
    if mud:
        color = _muddy(s, color, *mud)
    return s.done(color, 0.95, 0.0, threads, 0.005, grime=tuple(d * 0.4 + 0.004 for d in dye), ash=ash)


def fur(name="fur", dark=(0.022, 0.016, 0.012), tips=(0.085, 0.062, 0.043)):
    """A pelt gone matted: dark, its locks lighter at the tips."""
    s = K.Surface(name)
    hair = s.noise(60.0, 5.0, 0.7, 0.6, (1.0, 1.0, 0.25))
    color = s.mix('MIX', s.map_range(hair, 0.4, 0.68), s.rgb(dark), s.rgb(tips))
    color = s.mix('MULTIPLY', 1.0, color, s.ramp(s.noise(9.0, 5.0, 0.7), [(0.34, (0.5, 0.48, 0.46)), (0.62, (1.15, 1.15, 1.15))]))
    return s.done(color, 0.95, 0.0, hair, 0.012, grime=(0.012, 0.009, 0.007), ash=0.06)


def _given(s, name):
    """A number painted on the mesh's points (an attribute; 0 where a part hasn't got it)."""
    node = s.nodes.new('ShaderNodeAttribute')
    node.attribute_name = name
    return node.outputs['Fac']


def flesh(name="flesh"):
    """Pale, filthy skin over the bare body's painted muscles: blotched, scarred, bloody where the mesh's
    "blood" says."""
    s = K.Surface(name)
    painted = s.gray(_image(s, SHEETS["body"][0]))
    color = s.ramp(s.noise(5.0, 6.0, 0.6), [(0.34, (0.2, 0.155, 0.125)), (0.5, (0.3, 0.24, 0.195)), (0.66, (0.4, 0.335, 0.275))])
    color = s.mix('MULTIPLY', 1.0, color, s.ramp(painted, [(0.015, (0.4, 0.36, 0.34)), (0.11, (1.0, 1.0, 1.0))]))
    color = s.mix('MIX', s.math('MULTIPLY', s.map_range(s.noise(19.0, 5.0, 0.6), 0.5, 0.7), 0.45), color, s.rgb((0.17, 0.09, 0.082)))
    seams = s.math('MULTIPLY', s.map_range(s.voronoi(7.0, 'DISTANCE_TO_EDGE', 1.0).outputs['Distance'], 0.014, 0.004), s.map_range(s.noise(3.0, 2.0), 0.54, 0.58))
    color = s.mix('MIX', s.math('MULTIPLY', seams, 0.65), color, s.rgb((0.42, 0.21, 0.18)))
    color = s.mix('MIX', s.math('MULTIPLY', s.map_range(s.noise(8.0, 9.0, 0.74), 0.45, 0.68), 0.75), color, s.rgb((0.085, 0.063, 0.05)))
    color, wet = _bloody(s, color, _given(s, "blood"), 7.0, 0.5)
    made = s.done(color, s.map_range(wet, 0.0, 1.0, 0.62, 0.5), 0.0, s.math('ADD', s.math('MULTIPLY', s.noise(140.0, 3.0), 0.4), s.math('MULTIPLY', seams, 0.6)), 0.0025, ash=0.06)
    _with_normals(s, SHEETS["body"][1], 1.3)
    return made


def _flat(s):
    """A part's own flat coordinates (see chart()): (u, v)."""
    uv = s.nodes.new('ShaderNodeUVMap')
    uv.uv_map = "scan"
    return s.axis(uv.outputs[0], 'X'), s.axis(uv.outputs[0], 'Y')


def mail(name="mail", rust=0.6):
    """Mail: rows of rings (one to each unit of the part's flat coordinates), every other row shifted
    half a ring, dark between them, gone to rust in patches."""
    s = K.Surface(name)
    u, v = _flat(s)

    def free(operation, a, b=None):
        # Not clamped, unlike Painter.math.
        result = s.math(operation, a, b)
        result.node.use_clamp = False
        return result
    row = free('FLOOR', v)
    along = free('SUBTRACT', free('FRACT', free('ADD', u, free('MULTIPLY', free('FLOORED_MODULO', row, 2.0), 0.5))), 0.5)
    down = free('SUBTRACT', free('FRACT', v), 0.5)
    far = free('SQRT', free('ADD', free('MULTIPLY', along, along), free('MULTIPLY', down, down)))
    rings = s.map_range(free('ABSOLUTE', free('SUBTRACT', far, 0.36)), 0.2, 0.03)
    # Each ring catches the light above and falls into the next one's shadow below.
    lit = s.map_range(down, -0.5, 0.5, 0.45, 1.0)
    metal = s.mix('MULTIPLY', 1.0, s.ramp(rings, [(0.0, (0.012, 0.011, 0.01)), (0.6, (0.1, 0.096, 0.09)), (1.0, (0.2, 0.194, 0.185))]), s.ramp(lit, [(0.0, (0.0, 0.0, 0.0)), (1.0, (1.0, 1.0, 1.0))]))
    red = s.mix('MULTIPLY', 1.0, metal, s.rgb((0.72, 0.42, 0.27)))
    eaten = s.math('MULTIPLY', s.map_range(s.noise(6.0, 7.0, 0.65), 0.42, 0.64), rust)
    color = s.mix('MIX', eaten, metal, red)
    color = s.mix('MULTIPLY', 1.0, color, s.ramp(s.noise(3.5, 4.0), [(0.35, (0.55, 0.53, 0.5)), (0.62, (1.0, 1.0, 1.0))]))
    return s.done(color, s.map_range(eaten, 0.0, 0.6, 0.5, 0.75), s.map_range(eaten, 0.0, 0.6, 0.7, 0.3), rings, 0.006, grime=(0.03, 0.022, 0.017), ash=0.08)


def iron(name="iron", bright=0.6, color=(0.115, 0.112, 0.115), rust=0.5, blood=0.0):
    """Forged iron: dark, pitted, rust in patches, its edges worn bright."""
    s = K.Surface(name)
    pits = s.noise(34.0, 6.0, 0.7)
    metal = s.mix('MULTIPLY', 1.0, s.rgb(color), s.ramp(pits, [(0.3, (0.45, 0.45, 0.45)), (0.62, (1.0, 1.0, 1.0))]))
    red = s.mix('MULTIPLY', 1.0, s.scan("rust_coarse_01", 0.3), s.rgb((0.5, 0.33, 0.22)))
    eaten = s.math('MULTIPLY', s.map_range(s.noise(13.0, 8.0, 0.68), 0.47, 0.6), rust)
    metal = s.mix('MIX', eaten, metal, red)
    metal = s.mix('MIX', s.math('MULTIPLY', s.edges(0.005, 0.35), bright), metal, s.rgb((0.2, 0.195, 0.19)))
    rough, metallic = s.map_range(eaten, 0.0, 0.5, 0.42, 0.85), s.map_range(eaten, 0.0, 0.5, 0.75, 0.1)
    if blood > 0.0:
        metal, mask = _bloody(s, metal, blood)
        metallic = s.math('MULTIPLY', metallic, s.math('SUBTRACT', 1.0, mask))
    return s.done(metal, rough, metallic, pits, 0.004, grime=(0.045, 0.03, 0.021), ash=0.08)


def steel(name="edge", blood=0.0, color=(0.2, 0.196, 0.19)):
    """A ground edge, scratched across. Metals stay dark here (0.1 to 0.2): in the game's light a mid-gray
    one turns white."""
    s = K.Surface(name)
    scratches = s.noise(90.0, 5.0, 0.7, 0.2, (0.3, 1.0, 1.0))
    metal = s.mix('MULTIPLY', 1.0, s.rgb(color), s.ramp(scratches, [(0.35, (0.55, 0.54, 0.53)), (0.62, (1.0, 1.0, 1.0))]))
    metal = s.mix('MIX', s.math('MULTIPLY', s.map_range(s.noise(16.0, 4.0), 0.55, 0.68), 0.6), metal, s.rgb((0.13, 0.075, 0.045)))
    metallic = 0.8
    if blood > 0.0:
        metal, mask = _bloody(s, metal, blood, 9.0, 0.8)
        metallic = s.math('MULTIPLY', s.math('SUBTRACT', 1.0, mask), 0.8)
    return s.done(metal, 0.4, metallic, scratches, 0.002, ash=0.05)


def hide(name, tint, tile=0.45, blood=0.0, mud=None, rough=0.62, worn=0.6):
    """Leather: a scanned hide dyed tint, its edges rubbed pale."""
    s = K.Surface(name)
    skin = s.scan("brown_leather", tile)
    color = _scaled(s, s.mix('MULTIPLY', 1.0, skin, s.rgb(tint)), 1.6)
    color = s.mix('MULTIPLY', 1.0, color, s.ramp(s.noise(5.0, 5.0), [(0.36, (0.5, 0.48, 0.46)), (0.64, (1.0, 1.0, 1.0))]))
    color = s.mix('MIX', s.math('MULTIPLY', s.edges(0.004, 0.4), worn), color, s.rgb(tuple(min(c * 0.55 + 0.06, 1.0) for c in tint)))
    if blood:
        color, mask = _bloody(s, color, blood)
        rough = s.map_range(mask, 0.0, 1.0, rough, rough * 0.85)
    if mud:
        color = _muddy(s, color, *mud)
    return s.done(color, rough, 0.0, s.gray(skin), 0.004, grime=(0.03, 0.021, 0.015), ash=0.12)


def chart(obj, place, around=None):
    """Gives a mesh flat coordinates, place(position, face's middle) -> (u, v), for patterns that follow
    it; around is how much u grows once round it, where it closes on itself."""
    layers = obj.data.uv_layers
    while layers:
        layers.remove(layers[0])
    layer = layers.new(name="scan")
    for polygon in obj.data.polygons:
        spots = [Vector(place(obj.data.vertices[index].co, polygon.center)) for index in polygon.vertices]
        if around:
            most = max(spot.x for spot in spots)
            spots = [spot + Vector((around, 0.0)) if most - spot.x > around * 0.5 else spot for spot in spots]
        for loop, spot in zip(polygon.loop_indices, spots):
            layer.data[loop].uv = spot
    return obj


def ringed(obj, pitch=0.024, center_y=0.02):
    """Mail's rows round the body and round the arms."""
    turns = round(math.tau * 0.17 / pitch)

    def place(p, middle):
        if abs(middle.x) > 0.225 and middle.z > 1.3:
            return math.atan2(p.y - 0.068, p.z - 1.456) / math.tau * round(turns * 0.5) * 2.0 * 0.5, abs(p.x) / pitch
        return math.atan2(p.x, -(p.y - center_y)) / math.tau * turns, p.z / pitch
    return chart(obj, place, turns)


# --- The boss being dressed ---------------------------------------------------------------------------

class Dresser:
    """The rig and its parts so far: each a mesh in the rest pose with its surfaces, and its weights (a
    bone's name, a function of the position giving {bone: weight}, or None to keep its own)."""

    def __init__(self, rig):
        self.rig = rig
        self.parts = []

    def at(self, bone):
        return self.rig.matrix_world @ self.rig.data.bones[bone].head_local

    def add(self, obj, weights, surface=None):
        if surface:
            obj.data.materials.clear()
            obj.data.materials.append(surface)
            for polygon in obj.data.polygons:
                polygon.material_index = 0
        self.parts.append((obj, weights))
        return obj

    def hand(self, hand):
        """The hand's space (see the top) as a world matrix, in the rest pose."""
        bone = self.rig.data.bones[hand]
        offset = Vector(H.SWORD_OFFSET)
        if hand.endswith("_l"):
            offset.x = -offset.x
        return self.rig.matrix_world @ bone.matrix_local @ Matrix.Translation(Vector((0.0, bone.length, 0.0)) + offset)

    def assemble(self):
        """All the parts as one mesh, each vertex moved by a few bones."""
        objects = []
        for obj, weights in self.parts:
            obj.modifiers.clear()
            world = obj.matrix_world.copy()
            obj.parent = None
            obj.matrix_world = world
            P.bake_transform(obj)
            if weights is not None:
                obj.vertex_groups.clear()
            if isinstance(weights, str):
                obj.vertex_groups.new(name=weights).add(list(range(len(obj.data.vertices))), 1.0, 'REPLACE')
            elif weights is not None:
                for vertex in obj.data.vertices:
                    for bone, weight in weights(vertex.co).items():
                        if weight > 0.001:
                            (obj.vertex_groups.get(bone) or obj.vertex_groups.new(name=bone)).add([vertex.index], weight, 'REPLACE')
            # A pack's part keeps its own UVs beside the new ones, for its own texture.
            while len(obj.data.uv_layers) > 1:
                obj.data.uv_layers.remove(obj.data.uv_layers[-1])
            if len(obj.data.uv_layers) == 0:
                obj.data.uv_layers.new(name="scan")
            obj.data.uv_layers[0].name = "scan"
            objects.append(obj)
        body = P.join(objects, "Body")
        P.select_only(body)
        bpy.ops.object.vertex_group_limit_total(group_select_mode='ALL', limit=INFLUENCES)
        bpy.ops.object.vertex_group_normalize_all(group_select_mode='ALL', lock_active=False)
        return body


def loose(obj):
    """A pack's part cut free: a plain mesh in the rest pose that keeps its weights."""
    obj.modifiers.clear()
    world = obj.matrix_world.copy()
    obj.parent = None
    obj.matrix_world = world
    P.bake_transform(obj)
    G._clean(obj)
    return obj


def take(path):
    """The mesh of one of the outfit pack's modular parts, loose."""
    objects = H.import_gltf(path)
    part = G._main_mesh(objects)
    loose(part)
    for obj in objects:
        if obj is not part:
            bpy.data.objects.remove(obj)
    return part


def repaint(obj, surfaces):
    """Swaps an object's materials for surfaces by the start of their names."""
    for slot in obj.material_slots:
        slot.material = next(surface for start, surface in surfaces.items() if slot.material.name.startswith(start))
    return obj


# --- Posed cloth ----------------------------------------------------------------------------------------

def _weights(obj, names):
    """Its vertex weights as an array (vertices x bones), each row summing to 1."""
    index = {name: k for k, name in enumerate(names)}
    columns = {group.index: index.get(group.name) for group in obj.vertex_groups}
    array = numpy.zeros((len(obj.data.vertices), len(names)))
    for vertex in obj.data.vertices:
        for entry in vertex.groups:
            if columns.get(entry.group) is not None:
                array[vertex.index, columns[entry.group]] += entry.weight
    return array / numpy.maximum(array.sum(axis=1, keepdims=True), 1e-9)


def _positions(obj):
    flat = numpy.empty(len(obj.data.vertices) * 3)
    obj.data.vertices.foreach_get("co", flat)
    return flat.reshape(-1, 3)


class Pose:
    """The rig held at a moment of a clip (None: its rest pose)."""

    def __init__(self, rig, action=None, phase=0.0):
        self.names = [bone.name for bone in rig.data.bones]
        self.skin = numpy.array([numpy.identity(4)] * len(self.names))
        self.heads = {bone.name: rig.matrix_world @ bone.head_local for bone in rig.data.bones}
        if action:
            strike(rig, action, phase)
            world = rig.matrix_world
            for k, name in enumerate(self.names):
                bone = rig.pose.bones[name]
                self.skin[k] = numpy.array(world @ bone.matrix @ bone.bone.matrix_local.inverted() @ world.inverted())
                self.heads[name] = world @ bone.head
            relax(rig)

    def matrix(self, bone):
        return Matrix(self.skin[self.names.index(bone)].tolist())

    def shape(self, obj, name="posed"):
        """A copy of a weighted mesh, in the pose."""
        blend = numpy.einsum('nb,bij->nij', _weights(obj, self.names), self.skin)
        points = numpy.einsum('nij,nj->ni', blend, numpy.c_[_positions(obj), numpy.ones(len(obj.data.vertices))])[:, :3]
        copy = obj.copy()
        copy.data = obj.data.copy()
        copy.name = name
        bpy.context.scene.collection.objects.link(copy)
        copy.data.vertices.foreach_set("co", points.ravel())
        copy.data.update()
        return copy

    def carry(self, points, weights_of):
        """Rest-pose points, in the pose."""
        moved = []
        for point in points:
            shares = weights_of(point)
            blend = sum(self.skin[self.names.index(bone)] * weight for bone, weight in shares.items()) / sum(shares.values())
            moved.append(Vector((blend @ numpy.array([*point, 1.0]))[:3].tolist()))
        return moved

    def undo(self, obj, weights):
        """Carries a mesh made in the pose back to the rest pose, so with these weights it comes out of
        the skinning as it was made."""
        order = numpy.argsort(-weights, axis=1)[:, INFLUENCES:]
        numpy.put_along_axis(weights, order, 0.0, axis=1)
        weights = weights / weights.sum(axis=1, keepdims=True)
        blend = numpy.linalg.inv(numpy.einsum('nb,bij->nij', weights, self.skin))
        points = numpy.einsum('nij,nj->ni', blend, numpy.c_[_positions(obj), numpy.ones(len(obj.data.vertices))])[:, :3]
        obj.data.vertices.foreach_set("co", points.ravel())
        obj.data.update()
        obj.vertex_groups.clear()
        for k in numpy.nonzero(weights.max(axis=0) > 0.001)[0]:
            group = obj.vertex_groups.new(name=self.names[k])
            for index in numpy.nonzero(weights[:, k] > 0.001)[0]:
                group.add([int(index)], float(weights[index, k]), 'REPLACE')
        return obj


def strike(rig, action, phase):
    """Poses the rig at a moment (0..1) of a clip."""
    data = rig.animation_data_create()
    for track in list(data.nla_tracks):
        data.nla_tracks.remove(track)
    data.action = action
    if len(action.slots):
        data.action_slot = action.slots[0]
    start, end = action.frame_range
    bpy.context.scene.frame_set(int(round(start + (end - start) * phase)))
    bpy.context.view_layer.update()


def passing(rig, action):
    """The moment (0..1) of a walk in which the feet pass each other."""
    best = (9.0, 0.0)
    for step in range(20):
        strike(rig, action, step / 20.0)
        feet = [rig.pose.bones["foot_" + side].head for side in "lr"]
        best = min(best, ((feet[0] - feet[1]).length, step / 20.0))
    relax(rig)
    return best[1]


def relax(rig):
    if rig.animation_data:
        rig.animation_data.action = None
    for bone in rig.pose.bones:
        bone.matrix_basis = Matrix.Identity(4)
    bpy.context.view_layer.update()


def torn(name, rows, hem=lambda u: 1.0, slits=(), holes=None, closed=False):
    """A sheet of cloth through rows of points (top to bottom), torn: hem(u) is how far down (0..1) each
    column reaches; slits are cuts up from the hem [(u, how far up 0..1, how wide it gapes)]; holes(u, v)
    is true where there's nothing left. Returns it with each vertex's place on it, [(u, v)]."""
    count, last = len(rows[0]), len(rows) - 1
    bm = bmesh.new()
    column, row = bm.verts.layers.int.new("column"), bm.verts.layers.int.new("row")
    strip = bm.faces.layers.int.new("strip")
    laid = []
    for i in range(last + 1):
        line = []
        for j in range(count):
            down = i / last * min(max(hem(j / (count if closed else count - 1)), 0.08), 1.0) * last
            k = min(int(down), last - 1)
            vertex = bm.verts.new(rows[k][j].lerp(rows[k + 1][j], down - k))
            vertex[column], vertex[row] = j, i
            line.append(vertex)
        laid.append(line)
    spans = count if closed else count - 1
    for i in range(last):
        for j in range(spans):
            k = (j + 1) % count
            if holes is None or not holes((j + 0.5) / spans, (i + 0.5) / last):
                bm.faces.new((laid[i][j], laid[i][k], laid[i + 1][k], laid[i + 1][j]))[strip] = j
    cuts = []
    for u, up, gape in slits:
        j = int(round(u * spans)) % count
        first = int(round((1.0 - up) * last))
        cuts.append((j, first, gape))
        edges = [bm.edges.get((laid[i][j], laid[i + 1][j])) for i in range(first, last)]
        bmesh.ops.split_edges(bm, edges=[edge for edge in edges if edge])
    for j, first, gape in cuts:
        left, right = rows[-1][(j - 1) % count], rows[-1][(j + 1) % count]
        across = (right - left).normalized()
        for vertex in bm.verts:
            if vertex[column] == j and vertex[row] > first and vertex.link_faces:
                on_left = all(face[strip] == (j - 1) % count for face in vertex.link_faces)
                on_right = all(face[strip] == j for face in vertex.link_faces)
                if on_left or on_right:
                    vertex.co += across * gape * 0.5 * (vertex[row] - first) / max(last - first, 1) * (-1.0 if on_left else 1.0)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context='VERTS')
    bm.verts.index_update()
    places = [(vertex[column] / spans, vertex[row] / last) for vertex in bm.verts]
    obj = P.mesh_object(name, bm)
    for polygon in obj.data.polygons:
        polygon.use_smooth = True
    return obj, places


def dummy(objects, voxel=0.016):
    """The posed parts as one closed body for cloth to fall on (they're used up)."""
    copies = []
    for obj in objects:
        copy = obj
        # The remesh keeps only what's closed.
        bm = bmesh.new()
        bm.from_mesh(copy.data)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
        bmesh.ops.holes_fill(bm, edges=[edge for edge in bm.edges if edge.is_boundary], sides=0)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.to_mesh(copy.data)
        bm.free()
        copies.append(copy)
    body = P.join(copies, "dummy")
    modifier = body.modifiers.new("Remesh", 'REMESH')
    modifier.mode = 'VOXEL'
    modifier.voxel_size = voxel
    P.select_only(body)
    bpy.ops.object.modifier_apply(modifier=modifier.name)
    return body


def drape(cloth, held, solids, frames=50, weight=0.4, stiff=18.0, bend=1.5, gap=0.008, wind=None, slack=0.0):
    """Lets the sheet fall on the solids: the vertices held(index) keep their place."""
    group = cloth.vertex_groups.new(name="pin")
    group.add([v.index for v in cloth.data.vertices if held(v.index)], 1.0, 'REPLACE')
    modifier = cloth.modifiers.new("Cloth", 'CLOTH')
    settings = modifier.settings
    settings.quality = 14
    settings.mass = weight
    settings.tension_stiffness = settings.compression_stiffness = stiff
    settings.shear_stiffness = stiff * 0.5
    settings.bending_stiffness = bend
    settings.air_damping = 4.0
    settings.vertex_group_mass = "pin"
    settings.shrink_min = -slack
    modifier.collision_settings.use_self_collision = False
    modifier.collision_settings.distance_min = gap
    modifier.collision_settings.collision_quality = 5
    for solid in solids:
        solid.modifiers.new("Collision", 'COLLISION')
        solid.collision.thickness_outer = gap
    blower = None
    if wind:
        direction, strength = wind
        bpy.ops.object.effector_add(type='WIND', location=(0.0, 0.0, 1.0), rotation=Vector(direction).to_track_quat('Z', 'Y').to_euler())
        blower = bpy.context.object
        blower.field.strength = strength
        blower.field.noise = 1.0
    scene = bpy.context.scene
    scene.frame_set(1)
    modifier.point_cache.frame_start, modifier.point_cache.frame_end = 1, frames
    for frame in range(1, frames + 1):
        scene.frame_set(frame)
    fallen = bpy.data.meshes.new_from_object(cloth.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    cloth.modifiers.clear()
    cloth.vertex_groups.clear()
    cloth.data = fallen
    scene.frame_set(1)
    for solid in solids:
        solid.modifiers.clear()
    if blower:
        bpy.data.objects.remove(blower)
    return cloth


# How cloth follows the body near it: a bone's share goes to others, so a cloak swings with the legs
# without wrapping round them.
CLOAK = {"thigh": {"thigh": 0.62, "pelvis": 0.38}, "calf": {"thigh": 0.68, "calf": 0.12, "pelvis": 0.2}, "foot": {"thigh": 0.68, "calf": 0.12, "pelvis": 0.2},
         "ball": {"thigh": 0.68, "calf": 0.12, "pelvis": 0.2}, "lowerarm": {"spine_03": 1.0}, "hand": {"spine_03": 1.0}, "upperarm": {"clavicle": 0.7, "spine_03": 0.3}}
SKIRT = {"thigh": {"thigh": 0.92, "pelvis": 0.08}, "calf": {"thigh": 0.92, "calf": 0.08}, "foot": {"thigh": 0.92, "calf": 0.08}, "ball": {"thigh": 0.92, "calf": 0.08},
         "lowerarm": {"pelvis": 1.0}, "hand": {"pelvis": 1.0}, "upperarm": {"spine_02": 1.0}}
MANTLE = {"lowerarm": {"upperarm": 1.0}, "hand": {"upperarm": 1.0}, "Head": {"neck_01": 0.4, "spine_03": 0.6}, "neck_01": {"spine_03": 0.8, "neck_01": 0.2}}


def follow(cloth, bodies, pose, share=CLOAK, blur=14):
    """The weights of cloth that hangs in the pose: those of the nearest of the bodies (parts in their
    rest pose), shared out and blurred along the cloth."""
    names = pose.names
    shares = numpy.identity(len(names))
    for k, name in enumerate(names):
        stem, side = (name[:-2], name[-2:]) if name[-2:] in ("_l", "_r") else (name, "")
        for finger in K.FINGERS:
            if stem.startswith(finger):
                stem = "hand"
        if stem in share:
            shares[k] = 0.0
            for other, part in share[stem].items():
                shares[k, names.index(other + side if other + side in names else other)] += part
    points, rows = [], []
    for body in bodies:
        posed = pose.shape(body)
        points.append(_positions(posed))
        rows.append(_weights(body, names))
        bpy.data.objects.remove(posed)
    points, rows = numpy.concatenate(points), numpy.concatenate(rows)
    tree = KDTree(len(points))
    for index, point in enumerate(points):
        tree.insert(point, index)
    tree.balance()
    weights = numpy.array([rows[[hit[1] for hit in tree.find_n(vertex.co, 4)]].mean(axis=0) for vertex in cloth.data.vertices]) @ shares
    return blurred(cloth, weights, blur)


def blurred(cloth, weights, times):
    """Weights smoothed along the mesh."""
    edges = numpy.array([edge.vertices[:] for edge in cloth.data.edges])
    degree = numpy.zeros(len(weights))
    numpy.add.at(degree, edges.ravel(), 1.0)
    for _time in range(times):
        around = numpy.zeros_like(weights)
        numpy.add.at(around, edges[:, 0], weights[edges[:, 1]])
        numpy.add.at(around, edges[:, 1], weights[edges[:, 0]])
        weights = weights * 0.4 + 0.6 * around / numpy.maximum(degree, 1.0)[:, None]
    return weights


# --- Heads ----------------------------------------------------------------------------------------------

def skull(d, detail=0.8, bulk=1.2, hands=("hand_l", "hand_r"), hooded=True):
    """The scanned skull and the bones of the hands (skeleton.py's) for one of the dead; returns the
    parts [(object, bone)] and where the skull is, as skeleton.build_body does. The skull is filled, so
    its thin walls stay whole when it's lightened; under a hood it ends behind the ears."""
    head, teeth, jaw, kept = [], [], [], []
    for obj, bone in B.fit(d.rig, max(detail, 0.5), bulk):
        if bone == "Head" and not obj.name.startswith("Atlas"):
            (teeth if "tooth" in obj.name else jaw if obj.name.startswith("Mandible") else head).append(obj)
        elif bone in hands:
            kept.append((K._light(obj, B.triangles_for(obj.name, detail)), bone))
        else:
            bpy.data.objects.remove(obj)
    points = [obj.matrix_world @ v.co for obj in head for v in obj.data.vertices]
    low, high = [Vector([pick(p[k] for p in points) for k in range(3)]) for pick in (min, max)]
    middle = Vector(((low.x + high.x) * 0.5, (low.y + high.y) * 0.5, 0.0))
    # What fills it: out to the bone's outer face above and behind, to its inner one toward the face.
    tree = G._bvh(head)
    core = Vector((middle.x, middle.y + 0.02, high.z - 0.075))
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=4, radius=1.0)
    for vertex in bm.verts:
        out = vertex.co.normalized()
        inner = tree.ray_cast(core, out, 0.2)[0]
        outer = tree.ray_cast(core + out * 0.3, -out, 0.3)[0]
        behind = out.z > 0.12 or out.y > 0.25
        reach = (outer - core).length - 0.002 if outer and behind else (inner - core).length + 0.001 if inner else 0.05
        vertex.co = core + out * reach
    head.append(P.mesh_object("filling", bm))
    cranium = P.join(head, "skull")
    modifier = cranium.modifiers.new("Remesh", 'REMESH')
    modifier.mode = 'VOXEL'
    modifier.voxel_size = 0.0036
    P.select_only(cranium)
    bpy.ops.object.modifier_apply(modifier=modifier.name)
    if hooded:
        G._delete_faces(cranium, lambda at, normal, face: at.y > middle.y + 0.012)
    kept.append((P.join(teeth, "teeth"), "Head"))
    kept.append((K._light(jaw[0], int(340 * detail)), "Head"))
    kept.append((K._light(cranium, int((1300 if hooded else 1700) * detail)), "Head"))
    for obj, _bone in kept:
        for polygon in obj.data.polygons:
            polygon.use_smooth = True
    return kept, (middle, (high.x - low.x) * 0.5, (high.y - low.y) * 0.5, high.z)


def creases(p, seed=0.0, sharp=2.5):
    """Folds in cloth, 0 to 1: ridges with soft valleys between them."""
    broad = 1.0 - math.hypot(noise.noise(p + Vector((seed, 0.0, 0.0))), 0.09) * 1.9
    fine = 1.0 - math.hypot(noise.noise(p * 2.3 + Vector((0.0, seed, 5.0))), 0.12) * 1.9
    return 0.7 * max(broad, 0.0) ** sharp + 0.3 * max(fine, 0.0) ** sharp


def hood_rows(middle, bottom, top, wide, front, back, opening, peak=0.8, lip=0.024, droop=0.05, folds=0.014, seed=0.0, rings=20, columns=36):
    """Rows of points of a hood round a head standing at middle, from bottom to top: wide, front and back
    are curves (stops for table(), over 0..1 from bottom to top) of its half width and how far it
    reaches forward and back, opening the half angle (degrees) it's open at the front, closing at
    peak. bottom is a height, or a function of the point (x, y) giving it. Its lip turns in, its top
    runs together in a seam that slumps back by droop, and folds sweep from the brow down round the
    back of the neck."""
    rows = []
    for i in range(rings + 1):
        s = i / rings
        a, ahead, behind = table(s, wide), table(s, front), table(s, back)
        gap = math.radians(table(s, opening)) * max(1.0 - (s / peak) ** 5, 0.0) ** 0.6
        row = []
        for j in range(columns + 1):
            u = j / columns
            angle = gap + (math.tau - 2.0 * gap) * u
            c, side = math.cos(angle), math.sin(angle)
            around = min(angle, math.tau - angle)
            near = 1.0 - smooth(0.0, 0.1, min(u, 1.0 - u))
            point = Vector((side * a, -c * (ahead if c > 0.0 else behind), 0.0))
            low = bottom if isinstance(bottom, float) else bottom(middle.x + side * wide[0][1], middle.y - c * (front if c > 0.0 else back)[0][1])
            z = low + (top - low) * s
            # The two halves fold differently, but meet in front and behind.
            hand = 3.0 * smooth(0.0, 0.5, abs(side)) * (1.0 if side > 0.0 else -1.0)
            flow = Vector((s * 5.2 + around * 0.85, around * 0.55 - s * 0.8, hand))
            fold = folds * (creases(flow, seed) - 0.35) * (1.0 - 0.75 * near)
            fold += folds * 0.7 * (creases(Vector((s * 13.0, around * 0.6, hand * 3.0)), seed + 2.0) - 0.3) * smooth(0.42, 0.1, s)
            point += point.normalized() * fold * smooth(1.0, 0.82, s)
            slump = max(-c, 0.0) * smooth(0.5, 1.0, s)
            point.z = z - droop * slump - 0.016 * near * smooth(0.45, 0.7, s) * smooth(0.95, 0.78, s)
            row.append(middle + point)
        turn = lip * smooth(math.radians(2.0), math.radians(16.0), gap)
        rolled = []
        for end in (row[0], row[-1]):
            inward = Vector((middle.x - end.x, 0.0, 0.0))
            inward = inward.normalized() if inward.length > 1e-4 else inward
            rolled.append([end + inward * turn * 0.55 + Vector((0.0, turn * 0.9, 0.0)), end + inward * turn * 0.35 + Vector((0.0, -turn * 0.12, 0.0))])
        rows.append(rolled[0] + row + rolled[1][::-1])
    return rows


def over_body(obj, lift, least):
    """Heights just over a rest-pose mesh, or least where it's lower: a function of (x, y)."""
    tree = G._bvh([obj])

    def height(x, y):
        hit = tree.ray_cast(Vector((x, y, 2.0)), Vector((0.0, 0.0, -1.0)))[0]
        return max(hit.z + lift if hit else least, least)
    return height


def outward(obj, center, axis=False):
    """Turns each piece of a mesh, as a whole, to face away from center (a point, or with axis the
    vertical line through it)."""
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    left = set(bm.faces)
    while left:
        piece, edge = set(), [left.pop()]
        while edge:
            face = edge.pop()
            piece.add(face)
            for link in face.edges:
                for other in link.link_faces:
                    if other in left:
                        left.remove(other)
                        edge.append(other)
        facing = 0.0
        for face in piece:
            out = face.calc_center_median() - center
            if axis:
                out.z = 0.0
            facing += face.normal.dot(out.normalized()) * face.calc_area()
        if facing < 0.0:
            bmesh.ops.reverse_faces(bm, faces=list(piece))
    bm.to_mesh(obj.data)
    bm.free()
    return obj


def _tidy(obj):
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=2e-4)
    bmesh.ops.dissolve_degenerate(bm, dist=1e-4, edges=bm.edges)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context='VERTS')
    bm.to_mesh(obj.data)
    bm.free()
    return obj


def cowl(pose, rows, on_head, solids, bodies, cape, drop=0.75, seed=3.0, tears=(), depth=0.2, lengths=11, pleats=9.0):
    """A hood (hood_rows()) that runs out into a torn cape over the shoulders, reaching cape(angle)
    metres out from the neck (0 in front). on_head gives the hood's weights in the rest pose; in the
    pose the cape falls over the solids, following the bodies. Returns the garment and the hood alone
    (for its lining), both in the rest pose with their weights."""
    head = _tidy(grid("cowl", rows))
    G._set_weights(head, on_head)
    lining = head.copy()
    lining.data = head.data.copy()
    bpy.context.scene.collection.objects.link(lining)
    # How far up the hood each of its points is, kept as a weight.
    marks = head.vertex_groups.new(name="hood")
    tree = KDTree(len(rows) * len(rows[0]))
    for i, row in enumerate(rows):
        for j, point in enumerate(row):
            tree.insert(point, i * len(row) + j)
    tree.balance()
    for vertex in head.data.vertices:
        marks.add([vertex.index], 0.001 + 0.999 * (tree.find(vertex.co)[1] // len(rows[0])) / (len(rows) - 1), 'REPLACE')
    posed = pose.shape(head, "cowl")
    bpy.data.objects.remove(head)
    # The cape's rows leave the hood's lowest one and lie over the shoulders.
    seam = pose.carry(rows[0][2:-3], on_head)
    middle = sum(seam, Vector()) / len(seam)
    under = G._bvh(solids)
    laid = [seam]
    for i in range(1, lengths + 1):
        t = i / lengths
        line = []
        for j, point in enumerate(seam):
            out = Vector((point.x - middle.x, point.y - middle.y, 0.0)).normalized()
            angle = math.atan2(out.x, -out.y)
            pleat = 0.05 * t * math.sin(angle * pleats + 2.6 * noise.noise(Vector((math.sin(angle) * 1.5, math.cos(angle) * 1.5, seed))))
            spot = point + out * (cape(angle) * t + pleat * 0.6)
            step = (Vector((spot.x, spot.y, 0.0)) - Vector((laid[-1][j].x, laid[-1][j].y, 0.0))).length
            hit = under.ray_cast(Vector((spot.x, spot.y, 2.0)), Vector((0.0, 0.0, -1.0)))[0]
            spot.z = max(hit.z + 0.022 if hit else 0.0, laid[-1][j].z - step * drop) + pleat * 0.25
            line.append(spot)
        laid.append(line)
    sheet, _places = torn("cape", laid, lambda u: 1.0 - depth * 0.45 + depth * (0.8 * noise.noise(Vector((math.sin(math.tau * u) * 2.6, math.cos(math.tau * u) * 2.6, seed)))
                                                                         + 0.7 * noise.noise(Vector((math.sin(math.tau * u) * 6.5, math.cos(math.tau * u) * 6.5, seed + 2.0)))), tears, closed=True)
    whole = _tidy(P.join([posed, sheet], "cowl"))
    group = whole.vertex_groups["hood"].index
    up = numpy.array([max([entry.weight for entry in vertex.groups if entry.group == group], default=0.0) for vertex in whole.data.vertices])
    own = _weights(whole, pose.names)
    drape(whole, lambda index: up[index] > 0.04, solids, 70, weight=0.5, stiff=18.0, bend=1.0, gap=0.012)
    keep = numpy.array([smooth(0.0, 0.2, share) for share in up])[:, None]
    weights = blurred(whole, own * keep + follow(whole, bodies, pose, MANTLE, 8) * (1.0 - keep), 2)
    outward(whole, Vector((middle.x, middle.y, middle.z + 0.02)))
    pose.undo(whole, weights)
    return whole, lining


def lined(hood, middle, low, back=0.05, deep=0.005):
    """The dark inside of a hood: its front half again, a little further in, facing the head."""
    outward(hood, middle + Vector((0.0, 0.0, low + 0.1)))
    G._delete_faces(hood, lambda at, normal, face: at.z < low or at.y > middle.y + back)
    G._swell(hood, lambda position: -deep)
    hood.data.flip_normals()
    return hood


def on_neck(low, high):
    """A hood's weights: the head above high, the chest below low."""
    return lambda p: {"Head": smooth(low, high, p.z), "spine_03": 1.0 - smooth(low, high, p.z)}


def _portly(p):
    """A point of the trunk, moved out for a heavy build."""
    wide = table(p.z, [(0.88, 1.16), (1.04, 1.4), (1.2, 1.46), (1.34, 1.2), (1.5, 1.1)])
    ahead = table(p.z, [(0.88, 1.16), (1.03, 1.66), (1.15, 1.72), (1.3, 1.24), (1.45, 1.1)])
    behind = table(p.z, [(0.88, 1.14), (1.1, 1.3), (1.25, 1.3), (1.38, 1.16), (1.5, 1.14)])
    spine = 0.035
    moved = Vector((p.x * wide, spine + (p.y - spine) * (ahead if p.y < spine else behind), p.z))
    moved.z -= 0.022 * smooth(1.24, 1.05, p.z) * smooth(0.02, -0.12, p.y)
    return moved


def stout(legs, thigh=1.42, calf=1.32, foot=1.2):
    """Trousers or boots over legs as heavy as the brute()'s."""
    for vertex in legs.data.vertices:
        p = vertex.co
        side = 1.0 if p.x > 0.0 else -1.0
        bone = Vector((side * 0.091, table(p.z, [(0.086, 0.088), (0.54, 0.062), (0.97, 0.036)]), p.z))
        thick = table(p.z, [(0.06, foot), (0.2, calf), (0.4, calf), (0.6, (thigh + calf) * 0.5), (0.8, thigh)])
        leg = bone + Vector(((p.x - bone.x) * thick, (p.y - bone.y) * thick, 0.0))
        if side * leg.x < 0.0:
            leg.x = side * 0.002
        vertex.co = leg.lerp(_portly(p), smooth(0.8, 0.96, p.z))
    legs.data.update()
    return legs


def brute(body):
    """Sculpts the bare body into a hulking butcher's: arms like thighs, a bull's neck, a heavy belly. The
    joints stay where the rig has them."""
    for vertex in body.data.vertices:
        p = vertex.co
        x, z = abs(p.x), p.z
        arm = smooth(0.13, 0.27, x)
        trunk = _portly(p)
        # The muscles that run from the neck out to the shoulders.
        trunk.z += 0.055 * math.exp(-((x - 0.11) / 0.065) ** 2) * smooth(1.4, 1.52, z) * smooth(1.62, 1.56, z)
        neck = 1.0 + 0.35 * smooth(1.5, 1.56, z)
        trunk.x, trunk.y = trunk.x * neck, 0.03 + (trunk.y - 0.03) * neck
        # The arms, thicker about the bones.
        thick = table(x, [(0.15, 1.16), (0.24, 1.5), (0.33, 1.62), (0.43, 1.36), (0.51, 1.62), (0.58, 1.5), (0.66, 1.26), (0.72, 1.2)])
        middle = Vector((0.0, 0.074, 1.448))
        limb = Vector((p.x, middle.y + (p.y - middle.y) * thick, middle.z + (z - middle.z) * thick))
        vertex.co = trunk.lerp(limb, arm)
    body.data.update()
    return body


def sack(name, middle, tie, crown, shoulders, size=0.9, ragged=0.045, columns=36, seed=6.0):
    """A sack pulled over a head standing at middle, tied at the height tie, its mouth spread on the
    shoulders (heights, see over_body()), its bottom seam slumped across the crown."""
    deep = crown - tie
    # Heights over the tie (as a share of the way to the crown), half width, half length, how far ahead.
    shape = [(-0.3, 0.165, 0.155, 0.02), (-0.2, 0.14, 0.134, 0.012), (-0.09, 0.106, 0.106, 0.0), (0.0, 0.092, 0.096, -0.002), (0.07, 0.102, 0.107, -0.006), (0.2, 0.112, 0.124, -0.012),
             (0.36, 0.115, 0.131, -0.013), (0.52, 0.113, 0.13, -0.009), (0.68, 0.108, 0.122, -0.002), (0.82, 0.1, 0.1, 0.008), (0.92, 0.092, 0.066, 0.016), (0.975, 0.088, 0.028, 0.02), (1.0, 0.088, 0.0, 0.021)]
    rows = []
    for k, (share, wide, long, back) in enumerate(shape):
        row = []
        for j in range(columns):
            angle = math.tau * j / columns
            side, ahead = math.sin(angle), -math.cos(angle)
            square = table(share, [(0.6, 1.0), (1.0, 0.85)])
            x = math.copysign(abs(side) ** square, side) * wide
            gather = smooth(0.42, 0.0, abs(share)) * 0.011 * math.sin(angle * 13.0 + 2.0 * noise.noise(Vector((angle, 0.0, seed)))) * smooth(-0.3, -0.05, share)
            sag = 0.011 * (creases(Vector((share * 5.0 + side * 0.6, side * 1.3, ahead * 1.3)), seed, 1.6) - 0.35) * smooth(0.98, 0.8, share)
            grow = (1.0 + (gather + sag) / 0.11) * (size if share > -0.15 else 1.0)
            z = tie + deep * share - (0.03 if side > 0.0 else 0.014) * smooth(0.7, 1.0, share) * abs(side) ** 2.5
            spot = middle + Vector((x * grow, back + ahead * long * grow * (1.0 - 0.35 * max(ahead, 0.0) if share < -0.05 else 1.0), z))
            if share < -0.05:
                if k == 0:
                    spot += Vector((side, ahead, 0.0)) * ragged * (0.7 * noise.noise(Vector((side * 3.0, ahead * 3.0, seed))) + 0.9 * noise.noise(Vector((side * 9.0, ahead * 9.0, seed))))
                over = shoulders(spot.x, spot.y)
                spot.z = max(spot.z, over) if over < tie - 0.012 + 0.1 * share else over - 0.06
            row.append(spot)
        rows.append(row)
    obj = _tidy(grid(name, rows, closed=True))
    return outward(obj, middle + Vector((0.0, 0.0, tie + deep * 0.5)))


def faceplate(tree, middle, low, high, reach=66.0, out=0.006, thick=0.006):
    """An iron plate over the front of a covered head, hammered to its shape: eye holes cut at a slant,
    slits to breathe through. Returns [(object, what it's made of)] and where the eyes are."""
    rows = []
    ups, spans = 12, 16
    for i in range(ups + 1):
        t = i / ups
        z = low + (high - low) * t
        half = math.radians(reach) * table(t, [(0.0, 0.36), (0.16, 0.6), (0.4, 0.78), (0.62, 1.0), (0.86, 1.0), (1.0, 0.86)])
        row = []
        for j in range(spans + 1):
            angle = -half + 2.0 * half * j / spans
            heading = Vector((math.sin(angle), -math.cos(angle), 0.0))
            center = middle + Vector((0.0, 0.0, z))
            hit = tree.ray_cast(center + heading * 0.4, -heading, 0.4)[0]
            radius = max((hit - center).length, 0.096 * math.cos(angle) + 0.07 * abs(math.sin(angle)))
            brow = 0.014 * math.exp(-((t - 0.82 + 0.1 * math.cos(angle * 2.2)) / 0.07) ** 2) * smooth(1.1, 0.5, abs(angle))
            nose = 0.016 * math.exp(-(angle / 0.16) ** 2) * smooth(0.25, 0.42, t) * smooth(0.82, 0.6, t)
            row.append(center + heading * (radius + out + brow + nose))
        rows.append(row)
    for _time in range(2):
        rows = [[(rows[i][j] * 2.0 + rows[max(i - 1, 0)][j] + rows[min(i + 1, ups)][j]) / 4.0 if 0 < i < ups else rows[i][j] for j in range(spans + 1)] for i in range(ups + 1)]
    plate = outward(grid("faceplate", rows), middle + Vector((0.0, 0.0, (low + high) * 0.5)))
    eyes = []
    cutters = []
    for side in (-1, 1):
        z = low + (high - low) * 0.63
        eyes.append(middle + Vector((side * 0.034, 0.0, z)))
        slot = turned("cutter", [(-0.2, 1.0), (0.2, 1.0)], 10)
        slot.data.transform(Matrix.Translation(eyes[-1] + Vector((0.0, -0.16, 0.0))) @ Matrix.Rotation(side * 0.42, 4, 'Y') @ Matrix.Diagonal((0.021, 1.0, 0.0125, 1.0)) @ Matrix.Rotation(math.radians(90.0), 4, 'X'))
        cutters.append(slot)
    for k in range(-2, 3):
        cutters.append(box("cutter", (0.0055, 0.2, 0.05 - 0.007 * abs(k)), middle + Vector((k * 0.0165, -0.16, low + (high - low) * 0.2)), chamfer=0.0))
    solid = plate.modifiers.new("Solid", 'SOLIDIFY')
    solid.thickness = thick
    solid.offset = 1.0
    cutter = P.join(cutters, "cutter")
    cut = plate.modifiers.new("Cut", 'BOOLEAN')
    cut.operation = 'DIFFERENCE'
    cut.solver = 'EXACT'
    cut.object = cutter
    P.select_only(plate)
    for modifier in list(plate.modifiers):
        bpy.ops.object.modifier_apply(modifier=modifier.name)
    bpy.data.objects.remove(cutter)
    crisp(plate, 40.0)
    parts = [(plate, "iron")]
    edge = rows[0][1:-1:3] + [rows[i][-1] for i in range(2, ups, 3)] + rows[-1][-2:0:-3] + [rows[i][0] for i in range(ups - 1, 1, -3)]
    for point in edge:
        normal = (point - middle - Vector((0.0, 0.0, point.z))).normalized()
        parts.append((stud(point.lerp(middle + Vector((0.0, 0.0, point.z)), 0.03) + normal * (thick + 0.003), normal, 0.0062), "edge"))
    return parts, eyes, rows


# --- Armor ------------------------------------------------------------------------------------------------

def spaulder(d, side, surface, rim, radii=(0.112, 0.112, 0.106, 0.098), steps=(-0.045, 0.012, 0.05, 0.086), width=0.066, lift=0.022, reach=104.0, turn=(0.3, 0.55, 0.8, 1.0),
             studs=None, dents=0.003):
    """Shoulder plates: a cap and lames down the arm, each an arch over it with a rolled rim. Each turns
    a bigger share (turn) with the arm than the one above it, so they fan out over the shoulder when
    the arm hangs."""
    end = "l" if side > 0 else "r"
    joint = d.at("upperarm_" + end)
    for k, (radius, step, share) in enumerate(zip(radii, steps, turn)):
        weights = {"clavicle_" + end: 1.0 - share, "upperarm_" + end: share}
        spread = math.radians(reach - 9.0 * k)
        rows, edge = [], []
        lengths = 6 if k == 0 else 4
        for i in range(lengths):
            t = i / (lengths - 1)
            if k == 0:
                # The cap closes in toward the neck.
                r, x = radius * math.sin(math.radians(38.0 + 52.0 * t)) ** 0.9, step - width * 0.45 + (width * 1.5) * t
            else:
                r, x = radius * (0.93 + 0.07 * math.sin(math.pi * min(t * 1.15, 1.0) * 0.5)), step + width * t
            r += 0.006 * smooth(0.75, 1.0, t)
            row = []
            for j in range(15):
                angle = -spread + 2.0 * spread * j / 14
                point = Vector((side * x, math.sin(angle) * r * 1.02, math.cos(angle) * r + lift))
                point += point.normalized() * noise.noise(Vector((k * 3.1 + side, j * 0.7, i * 0.9))) * dents * 1.5
                row.append(joint + point)
            rows.append(row)
        plate = grid("spaulder", rows)
        G._face_out(plate, joint + Vector((side * (step + 0.02), 0.0, -0.05)))
        d.add(plate, lambda p, w=weights: w, surface)
        d.add(tube("rim", rows[-1], 0.0052, 5), lambda p, w=weights: w, rim)
        if studs:
            for j in (2, 5, 9, 12):
                at = rows[1][j]
                d.add(stud(at + (at - joint).normalized() * 0.002, at - joint, 0.0065), lambda p, w=weights: w, studs)


def bracer(d, side, tree, surface, rim, start=0.475, end=0.66, gap=0.008, flare=0.02, sides=14, plates=3):
    """An iron sleeve over the forearm in overlapping plates, flaring at the elbow."""
    name = "l" if side > 0 else "r"
    axis = d.at("lowerarm_" + name)
    for k in range(plates):
        a, b = start + (end - start) * k / plates, start + (end - start) * (k + 1.18) / plates
        rows = []
        for t in (0.0, 0.5, 1.0):
            x = side * min(a + (b - a) * t, end + 0.004)
            center = Vector((x, axis.y, axis.z))
            row = []
            for j in range(sides):
                angle = math.tau * j / sides
                direction = Vector((0.0, math.sin(angle), math.cos(angle)))
                radius = min(G._outer_radius(tree, center, direction, 0.3) or 0.045, 0.062)
                row.append(center + direction * (radius + gap + flare * (1.0 - smooth(0.0, 0.3, (abs(x) - start) / (end - start))) + 0.005 * (1.0 - t)))
            rows.append(row)
        plate = grid("bracer", rows, closed=True)
        G._face_out(plate, Vector((side * (a + b) * 0.5, axis.y, axis.z)))
        d.add(plate, "lowerarm_" + name, surface)
        d.add(tube("bracer_rim", rows[0] + [rows[0][0]], 0.0042, 4), "lowerarm_" + name, rim)


def wrapped(tree, start, end, turns=5.0, width=0.034, lift=0.004, slack=0.004, seed=0.0, around=11, name="wrap", reach=0.3):
    """A strip wound round a limb from start to end, each turn lying on the last."""
    start, end = Vector(start), Vector(end)
    axis = (end - start).normalized()
    across = axis.cross(Vector((0.0, 1.0, 0.0)) if abs(axis.y) < 0.8 else Vector((1.0, 0.0, 0.0))).normalized()
    other = axis.cross(across)
    count = int(turns * around)
    rows = []
    for i in range(count + 1):
        t = i / count
        angle = math.tau * turns * t
        out = across * math.cos(angle) + other * math.sin(angle)
        wander = 0.35 * noise.noise(Vector((t * turns * 1.3, seed, 0.0)))
        row = []
        for k, share in enumerate((-0.5, 0.0, 0.5)):
            at = start.lerp(end, t) + axis * width * (share + wander * 0.4)
            radius = G._outer_radius(tree, at, out, reach) or 0.05
            row.append(at + out * (radius + lift + (0.0045, 0.0035, 0.0)[k] + slack * (0.5 + noise.noise(Vector((i * 0.35, seed, k * 0.2))))))
        rows.append(row)
    return outward(grid(name, rows), (start + end) * 0.5)


def shins(boots, low, high, turns, width):
    """Strips wound round both shins, over the boots: [(object, bone)]."""
    made = []
    for side, bone in ((-1, "calf_r"), (1, "calf_l")):
        leg = boots.copy()
        leg.data = boots.data.copy()
        bpy.context.scene.collection.objects.link(leg)
        G._delete_faces(leg, lambda at, normal, face, side=side: at.x * side < 0.0)
        strip = wrapped(G._bvh([leg]), (side * 0.091, 0.082, low), (side * 0.091, 0.07, high), turns, width, seed=side, around=10)
        bpy.data.objects.remove(leg)
        made.append((strip, bone))
    return made


def spike(at, out, length, radius, bend=(0.0, 0.0, 0.0)):
    """A forged spike standing on a plate."""
    out = Vector(out).normalized()
    points = [Vector(at) + out * length * t + Vector(bend) * t * t for t in (-0.08, 0.0, 0.5, 1.0)]
    return crisp(tube("spike", points, [radius * 1.3, radius, radius * 0.62, radius * 0.06], 6), 50.0)


# --- The Warden's things -------------------------------------------------------------------------------------

def crossbow():
    """A heavy siege crossbow in the hand's space, loaded: a wooden tiller bound in iron, an iron prod,
    its cord drawn to a bone nut, a stirrup at the front and a crank behind. Returns [(object, what
    it's made of)]."""
    up = 0.078

    def section(y, half, low, high):
        c = 0.35
        w, h = half, (high - low) * 0.5
        m = (high + low) * 0.5
        return [Vector((x * w, y, m + z * h)) for x, z in ((-1, -1 + c), (-1 + c, -1), (1 - c, -1), (1, -1 + c), (1, 1 - c), (1 - c, 1), (-1 + c, 1), (-1, 1 - c))]
    tiller = loft("tiller", [section(*s) for s in ((-0.29, 0.012, 0.062, 0.086), (-0.27, 0.021, 0.05, 0.1), (-0.16, 0.019, 0.053, 0.1), (-0.06, 0.022, 0.048, 0.103),
                                                   (0.05, 0.029, 0.04, 0.108), (0.2, 0.029, 0.04, 0.108), (0.3, 0.023, 0.048, 0.104), (0.5, 0.023, 0.048, 0.104),
                                                   (0.55, 0.018, 0.056, 0.098))])
    parts = [(tiller, "wood")]
    parts.append((tube("grip", [(0.0, 0.012, 0.055), (0.0, 0.004, 0.02), (0.0, -0.002, -0.02), (0.0, -0.012, -0.06), (0.0, -0.018, -0.08)], [0.021, 0.018, 0.0195, 0.02, 0.023], 8), "leather"))
    parts.append((tube("trigger", spline([(0.0, 0.13, 0.042), (0.0, 0.085, 0.012), (0.0, 0.05, -0.02), (0.0, 0.055, -0.055)], 3), 0.0052, 5), "iron"))
    for y, half, low, high in ((-0.2, 0.0215, 0.049, 0.103), (-0.03, 0.0255, 0.044, 0.107), (0.235, 0.0285, 0.0415, 0.1075), (0.4, 0.0255, 0.0455, 0.1065)):
        parts.append((loft("band", [section(y + e, half * f, low - 0.0025 * f, high + 0.0025 * f) for e, f in ((-0.014, 1.0), (-0.012, 1.08), (0.012, 1.08), (0.014, 1.0))]), "iron"))
    # The prod: thick in the middle, swept back to its tips, which turn forward again.
    span, count = 0.5, 15

    def bow(x):
        t = abs(x) / span
        return Vector((x, 0.5 - 0.2 * t ** 1.7 + 0.035 * smooth(0.82, 1.0, t), up))
    rings = []
    for k in range(count):
        x = -span + 2.0 * span * k / (count - 1)
        t = abs(x) / span
        tall, thick = 0.031 * (1.0 - t) ** 0.8 + 0.011, 0.015 * (1.0 - t) + 0.007
        ahead = (bow(x + 0.01) - bow(x - 0.01)).normalized()
        out = Vector((ahead.y, -ahead.x, 0.0))
        rings.append([bow(x) + out * (a * thick) + Vector((0.0, 0.0, b * tall)) for a, b in ((1, 0.55), (0.6, 1), (-0.6, 1), (-1, 0.55), (-1, -0.55), (-0.6, -1), (0.6, -1), (1, -0.55))])
    parts.append((loft("prod", rings), "iron"))
    parts.append((box("prod_block", (0.074, 0.05, 0.078), (0.0, 0.497, up), chamfer=0.008), "iron"))
    for side in (-1, 1):
        # The lashing that holds the prod on, the cord from the tip to the nut, and the crank.
        parts.append((tube("lashing", [(side * 0.027, 0.42, up + 0.03), (side * 0.045, 0.47, up + 0.041), (side * 0.05, 0.525, up), (side * 0.045, 0.47, up - 0.041), (side * 0.027, 0.42, up - 0.03)],
                           0.008, 5), "leather"))
        tip = bow(side * (span - 0.018))
        parts.append((tube("cord", [tip + Vector((0.0, -0.004, 0.0)), Vector((side * 0.013, 0.168, up + 0.033)), Vector((0.0, 0.163, up + 0.033))], [0.006, 0.0052, 0.0052], 5), "cord"))
        parts.append((tube("cord_end", [tip + Vector((side * -0.02, 0.006, 0.0)), tip + Vector((side * 0.004, -0.002, 0.0))], 0.0165, 6), "cord"))
        parts.append((box("lockplate", (0.005, 0.15, 0.044), (side * 0.0305, 0.125, up - 0.004), chamfer=0.002), "iron"))
        for y in (0.07, 0.125, 0.18):
            parts.append((stud((side * 0.033, y, up - 0.004), (side, 0.0, 0.0), 0.0062), "edge"))
        crank = [(side * 0.018, -0.235, up), (side * 0.075, -0.235, up), (side * 0.082, -0.24, up + side * 0.02), (side * 0.082, -0.262, up + side * 0.07), (side * 0.12, -0.264, up + side * 0.074)]
        parts.append((tube("crank", crank, [0.0095, 0.0085, 0.008, 0.008, 0.0125], 6), "iron"))
    nut = turned("nut", [(-0.02, 0.015), (0.02, 0.015)], 8, (0.0, 0.158, up + 0.022), Matrix.Rotation(math.radians(90.0), 4, 'Y'))
    parts.append((nut, "bone"))
    stirrup = [(0.026, 0.52, up - 0.012), (0.05, 0.56, up - 0.012), (0.06, 0.615, up - 0.012), (0.046, 0.655, up - 0.012), (0.0, 0.668, up - 0.012)]
    parts.append((tube("stirrup", spline(stirrup + [(-x, y, z) for x, y, z in stirrup[-2::-1]], 2), 0.0088, 6), "iron"))
    parts += [(move(obj, Matrix.Translation((0.0, 0.17, up + 0.036))), kind) for obj, kind in bolt()]
    return parts


def bolt(length=0.47, thick=0.0075):
    """A quarrel pointing along +Y, its nock at the origin."""
    parts = [(tube("shaft", [(0.0, 0.0, 0.0), (0.0, length, 0.0)], thick, 5), "wood")]
    head = [[Vector((x * r, y, z * r)) for x, z in ((1, 0), (0, 1), (-1, 0), (0, -1))] for y, r in ((length - 0.02, 0.009), (length, 0.019), (length + 0.075, 0.0012))]
    parts.append((loft("head", head), "edge"))
    for angle in (90.0, 210.0, 330.0):
        out = Vector((math.cos(math.radians(angle)), 0.0, math.sin(math.radians(angle))))
        vane = mesh("vane", [out * thick * 0.6 + Vector((0.0, 0.015, 0.0)), out * thick * 0.6 + Vector((0.0, 0.12, 0.0)), out * 0.03 + Vector((0.0, 0.045, 0.0)), out * 0.03 + Vector((0.0, 0.0, 0.0))],
                    [(0, 1, 2, 3)], False)
        parts.append((vane, "cord"))
    return parts


def lantern():
    """A shuttered iron lantern hanging from its ring (the origin): parts, and its burning core apart."""
    sides = 6
    corner = lambda r, z, j: Vector((math.cos(math.tau * (j + 0.5) / sides) * r, math.sin(math.tau * (j + 0.5) / sides) * r, z))
    ring_at = lambda r, z: [corner(r, z, j) for j in range(sides)]
    parts = [(ring("handle", (0.0, 0.0, -0.02), 0.022, 0.0042, 10, 5, Matrix.Rotation(math.radians(90.0), 4, 'X')), "iron"),
             (loft("roof", [ring_at(0.01, -0.036), ring_at(0.018, -0.05), ring_at(0.03, -0.062), ring_at(0.066, -0.1), ring_at(0.068, -0.108), ring_at(0.05, -0.108)]), "iron"),
             (loft("floor", [ring_at(0.052, -0.222), ring_at(0.064, -0.226), ring_at(0.064, -0.238), ring_at(0.04, -0.25), ring_at(0.012, -0.262)]), "iron")]
    for j in range(sides):
        a, b = corner(0.053, -0.106, j), corner(0.053, -0.224, j)
        parts.append((tube("post", [a, b], 0.0058, 4), "iron"))
        middle = (corner(1.0, 0.0, j) + corner(1.0, 0.0, j + 1)) * 0.5
        face = math.atan2(middle.y, middle.x)
        if j in (0, 3, 4):
            # A shutter left ajar.
            shut = box("shutter", (0.004, 0.044, 0.108), (0.002, 0.012, 0.0), (0.0, 0.0, 0.0), 0.0015)
            hinge = Matrix.Translation(Vector((math.cos(face), math.sin(face), 0.0)) * 0.05 + Vector((0.0, 0.0, -0.165))) @ Matrix.Rotation(face + 0.35, 4, 'Z')
            parts.append((move(shut, hinge), "iron"))
        else:
            for z in (-0.145, -0.185):
                parts.append((tube("bar", [corner(0.053, z, j), corner(0.053, z, j + 1)], 0.0032, 4), "iron"))
    core = loft("flame", [ring_at(0.016, -0.216), ring_at(0.036, -0.2), ring_at(0.036, -0.135), ring_at(0.014, -0.114)])
    return parts, core


def keys(count=4):
    """A ring of heavy keys, hanging from the origin."""
    parts = [(ring("keyring", (0.0, 0.0, -0.045), 0.045, 0.0042, 14, 5, Matrix.Rotation(math.radians(90.0), 4, 'X')), "iron")]
    for k in range(count):
        lean = math.radians(-30.0 + 60.0 * k / max(count - 1, 1))
        long = 0.115 + 0.022 * math.sin(k * 2.3)
        key = [tube("shaft", [(0.0, 0.0, -0.03), (0.0, 0.0, -long)], 0.0052, 5), ring("bow", (0.0, 0.0, -0.014), 0.0165, 0.0042, 8, 4, Matrix.Rotation(math.radians(90.0), 4, 'X')),
               box("bit", (0.028, 0.006, 0.013), (0.015, 0.0, -long + 0.008), chamfer=0.001), box("bit", (0.021, 0.006, 0.008), (0.011, 0.0, -long + 0.026), chamfer=0.001)]
        place = Matrix.Translation(Vector((math.sin(lean) * 0.045, 0.006 * (k - 1.5), -0.045 - math.cos(lean) * 0.045))) @ Matrix.Rotation(-lean * 0.7, 4, 'Y') @ Matrix.Rotation(0.5 * k, 4, 'Z')
        parts += [(move(obj, place), "iron" if k % 2 else "brass") for obj in key]
    return parts


def plaque():
    """A coffin's name plate hanging from its ring (the origin), facing -Y: iron, coffin shaped, two
    lines of brass for the name on it."""
    outline = [(-0.018, -0.012), (0.018, -0.012), (0.036, -0.045), (0.022, -0.125), (-0.022, -0.125), (-0.036, -0.045)]
    face = lambda grow, y: [Vector((x * grow, y, -0.066 + (z + 0.066) * grow)) for x, z in outline]
    return [(ring("ring", (0.0, 0.0, 0.0), 0.0135, 0.004, 7, 4, Matrix.Rotation(math.radians(90.0), 4, 'X')), "iron"),
            (loft("plaque", [face(1.0, 0.004), face(1.0, -0.004), face(0.86, -0.008)]), "iron"),
            (box("line", (0.044, 0.006, 0.0075), (0.0, -0.01, -0.047), chamfer=0.0), "brass"), (box("line", (0.036, 0.006, 0.0075), (0.0, -0.01, -0.064), chamfer=0.0), "brass")]


def spade(length=1.16):
    """A gravedigger's spade along +Z, the blade up, its flat to the back (+Y)."""
    parts = [(tube("handle", [(0.004 * math.sin(k * 1.7), 0.004 * math.cos(k * 2.1), -length * 0.5 + (length - 0.24) * k / 9) for k in range(10)], 0.0155, 7), "wood"),
             (tube("grip", [(-0.06, 0.0, -length * 0.5), (0.06, 0.0, -length * 0.5)], [0.0145, 0.0145], 7), "wood")]
    rows = []
    low, high = length * 0.5 - 0.3, length * 0.5
    for i in range(8):
        t = i / 7
        half = 0.088 * (table(t, [(0.0, 0.8), (0.12, 1.0), (0.6, 0.98), (0.82, 0.8), (1.0, 0.12)]))
        rows.append([Vector((half * (-1.0 + 2.0 * j / 6), 0.03 * (abs(-1.0 + 2.0 * j / 6) ** 2) - 0.012 * math.sin(math.pi * t) + 0.004 * noise.noise(Vector((i * 0.8, j * 0.9, 3.0))), low + (high - low) * t)) for j in range(7)])
    parts.append((grid("blade", rows), "iron"))
    parts.append((tube("socket", [(0.0, 0.0, low - 0.1), (0.0, 0.0, low + 0.02), (0.0, -0.004, low + 0.12)], [0.0195, 0.0215, 0.006], 7), "iron"))
    return parts


def quiver(count=7):
    """A case of quarrels hanging from its rim (the origin), their ends sticking out."""
    side = lambda w, d, z: [Vector((x * w, y * d, z)) for x, y in ((-1, -0.7), (-0.7, -1), (0.7, -1), (1, -0.7), (1, 0.7), (0.7, 1), (-0.7, 1), (-1, 0.7))]
    parts = [(loft("case", [side(0.05, 0.032, 0.0), side(0.052, 0.034, -0.01), side(0.044, 0.029, -0.2), side(0.034, 0.022, -0.3), side(0.02, 0.014, -0.31)]), "leather"),
             (loft("rim", [side(0.054, 0.036, -0.004), side(0.056, 0.038, 0.006), side(0.056, 0.038, 0.016), side(0.052, 0.034, 0.018)]), "iron"),
             (loft("strap", [side(0.0505, 0.0335, -0.13), side(0.052, 0.035, -0.125), side(0.052, 0.035, -0.095), side(0.051, 0.034, -0.09)]), "leather_dark")]
    for k in range(count):
        x, y = -0.034 + 0.068 * ((k * 0.618) % 1.0), -0.014 + 0.028 * ((k * 0.37) % 1.0)
        place = Matrix.Translation((x, y, 0.13 + 0.03 * math.sin(k * 2.7))) @ Euler((math.radians(-90.0) + 0.07 * math.sin(k * 1.9), 0.0, 0.09 * math.sin(k * 3.1))).to_matrix().to_4x4()
        parts += [(move(obj, place), kind) for obj, kind in bolt(0.15, 0.006) if not obj.name.startswith("head")]
    return parts


# --- The Butcher's things ---------------------------------------------------------------------------------

def cleaver():
    """A butcher's cleaver the size of a door on an axe's haft, in the hand's space: notched, a hook
    forged on its back. Returns [(object, what it's made of)]."""
    parts = []
    # The blade: from its foot to its head (t), from the haft to the edge (c).
    foot = lambda c: Vector((0.0, 0.015 + 0.3 * c, 0.665 - 0.165 * c ** 2.2 + 0.03 * math.sin(math.pi * c)))
    head = lambda c: Vector((0.0, 0.015 + 0.305 * c, 1.1 + 0.115 * c ** 1.5 - 0.018 * math.sin(math.pi * c)))
    count = 19
    nicks = {3: 0.012, 6: 0.02, 7: 0.006, 10: 0.009, 13: 0.024, 14: 0.01, 16: 0.007}

    def spot(c, i):
        t = i / (count - 1)
        p = foot(c).lerp(head(c), t)
        p.y += 0.07 * math.sin(math.pi * (0.08 + 0.86 * t)) * c ** 2
        if c > 0.8:
            p.y -= nicks.get(i, 0.0) * (c - 0.8) / 0.2
            p.y += 0.0025 * math.sin(i * 2.7)
        return p
    columns = [(0.0, 0.021), (0.3, 0.018), (0.62, 0.0135), (0.83, 0.0105)]
    flat = []
    for i in range(count):
        front = [spot(c, i) + Vector((half * (1.0 + 0.1 * noise.noise(Vector((c * 4.0, i * 0.7, 1.0)))), 0.0, 0.0)) for c, half in columns]
        back = [spot(c, i) - Vector((half * (1.0 + 0.1 * noise.noise(Vector((c * 4.0, i * 0.7, 7.0)))), 0.0, 0.0)) for c, half in columns]
        flat.append(front + back[::-1])
    blade = loft("blade", flat, True, 28.0)
    hole = turned("cutter", [(-0.1, 0.024), (0.1, 0.024)], 12, (0.0, 0.245, 1.075), Matrix.Rotation(math.radians(90.0), 4, 'Y'))
    cut = blade.modifiers.new("Cut", 'BOOLEAN')
    cut.operation, cut.solver, cut.object = 'DIFFERENCE', 'EXACT', hole
    P.select_only(blade)
    bpy.ops.object.modifier_apply(modifier=cut.name)
    bpy.data.objects.remove(hole)
    parts.append((crisp(blade, 28.0), "blade"))
    ground = []
    for i in range(count):
        inner, outer = spot(0.83, i), spot(1.0, i)
        ground.append([inner + Vector((0.0108, 0.0, 0.0)), outer + Vector((0.0012, 0.0, 0.0)), outer - Vector((0.0012, 0.0, 0.0)), inner - Vector((0.0108, 0.0, 0.0))])
    parts.append((crisp(loft("ground", ground, True), 28.0), "edge"))
    # The hook on its back.
    parts.append((tube("beak", spline([(0.0, 0.0, 0.86), (0.0, -0.075, 0.885), (0.0, -0.15, 0.845), (0.0, -0.195, 0.755)], 3), [0.036, 0.034, 0.031, 0.027, 0.023, 0.019, 0.015, 0.01, 0.006, 0.0015], 6, 0.5), "blade"))
    # The haft, its socket and its grips.
    parts.append((tube("haft", [(0.004 * math.sin(k * 1.4), 0.004 * math.cos(k * 1.9), -0.47 + 1.6 * k / 9) for k in range(10)], [0.0215 + 0.002 * math.sin(k * 2.2) for k in range(10)], 8), "wood"))
    parts.append((turned("socket", [(0.6, 0.0265), (0.612, 0.034), (0.645, 0.034), (0.66, 0.0295), (1.075, 0.0295), (1.09, 0.034), (1.125, 0.034), (1.14, 0.02), (1.17, 0.004)], 10), "blade"))
    for z in (0.715, 0.8, 0.965, 1.045):
        for side in (-1, 1):
            parts.append((stud((side * 0.0185, 0.052, z), (side, 0.0, 0.0), 0.0105), "edge"))
    for low, high in ((-0.13, 0.13), (0.34, 0.55)):
        rings = 9
        parts.append((tube("wrapping", [(0.0, 0.0, low + (high - low) * k / (rings - 1)) for k in range(rings)], [0.0265 + 0.0028 * (k % 2) for k in range(rings)], 9), "leather"))
    parts.append((turned("pommel", [(-0.52, 0.004), (-0.505, 0.022), (-0.47, 0.031), (-0.44, 0.031), (-0.43, 0.024)], 8), "blade"))
    parts.append((chain([(0.0, 0.0, -0.5), (0.0, 0.03, -0.56), (0.0, 0.035, -0.68)], 0.042, 0.0055, 6, 3), "iron"))
    return parts


def buckle(at, wide, tall):
    """An iron buckle on the front of a belt: a frame, its bar and the prong across it."""
    at = Vector(at)
    parts = []
    for side in (-1, 1):
        parts.append(box("buckle", (0.013, 0.013, tall), at + Vector((side * wide * 0.5, -0.004, 0.0)), chamfer=0.003))
        parts.append(box("buckle", (wide, 0.013, 0.013), at + Vector((0.0, -0.005, side * (tall * 0.5 - 0.005))), chamfer=0.003))
    parts.append(tube("prong", [at + Vector((-wide * 0.42, -0.008, 0.0)), at + Vector((0.0, -0.016, 0.002)), at + Vector((wide * 0.52, -0.012, 0.0))], [0.0065, 0.006, 0.004], 5))
    return P.join(parts, "buckle")


def girdle(d, around, height, wide, clearance, strap, metal, like):
    """A belt with an iron buckle round the parts around, moving as the part like does."""
    belt, plain = G._belt("belt", around, height, wide, clearance, strap, metal)
    bpy.data.objects.remove(plain)
    front = min(vertex.co.y for vertex in belt.data.vertices)
    for obj, surface in ((belt, strap), (buckle((0.0, front - 0.004, height), wide, wide * 1.24), metal)):
        G._weights_from(obj, like)
        d.add(obj, None, surface)


def meat_hook(size=1.0):
    """A meat hook hanging from its eye (the origin), its point to +Y."""
    bend = [(0.0, 0.0, -0.012), (0.0, 0.0, -0.09), (0.0, 0.004, -0.13), (0.0, 0.03, -0.165), (0.0, 0.066, -0.155), (0.0, 0.082, -0.118), (0.0, 0.078, -0.088)]
    points = [Vector(p) * size for p in spline(bend, 2)]
    parts = [tube("hook", points, [0.0072 * size] * (len(points) - 4) + [0.0066 * size, 0.0052 * size, 0.0032 * size, 0.0006], 6),
             ring("eye", (0.0, 0.0, 0.0), 0.0135 * size, 0.0055 * size, 7, 4, Matrix.Rotation(math.radians(90.0), 4, 'X'))]
    return P.join(parts, "hook")


# --- The Stalker's things ---------------------------------------------------------------------------------

def dagger(length=0.36):
    """A long curved dagger in the hand's space, bending on past the knuckles: a ground edge inside the
    bend, a wrapped grip, a ring for a finger. Returns [(object, what it's made of)]."""
    rows, count = [], 12
    along = lambda t: Vector((0.0, 0.004 + 0.13 * t ** 2.1, 0.072 + length * (t - 0.12 * t ** 3)))
    for i in range(count):
        t = i / (count - 1)
        ahead = (along(t + 0.01) - along(t - 0.01 if t > 0.0 else 0.0)).normalized()
        over = Vector((0.0, ahead.z, -ahead.y))
        wide = 0.05 * table(t, [(0.0, 0.8), (0.18, 0.74), (0.55, 1.0), (0.85, 0.62), (1.0, 0.04)])
        thick = 0.0062 * (1.0 - 0.7 * t)
        middle = along(t)
        rows.append([middle - over * wide * 0.5, middle + over * wide * 0.08, middle + over * wide * 0.52, thick])
    aside = lambda x: Vector((x, 0.0, 0.0))
    flat = loft("blade", [[a + aside(thick), b + aside(thick * 0.85), b - aside(thick * 0.85), a - aside(thick)] for a, b, _c, thick in rows], True, 28.0)
    ground = loft("ground", [[b + aside(thick * 0.85), c + aside(0.0007), c - aside(0.0007), b - aside(thick * 0.85)] for _a, b, c, thick in rows], True, 28.0)
    grip = 7
    parts = [(flat, "blade"), (ground, "edge"),
             (tube("guard", [(0.0, -0.046, 0.058), (0.0, -0.02, 0.066), (0.0, 0.02, 0.066), (0.0, 0.05, 0.054), (0.0, 0.062, 0.036)], [0.004, 0.0075, 0.0085, 0.0075, 0.0035], 6), "blade"),
             (tube("grip", [(0.0, 0.0, -0.062 + 0.124 * k / (grip - 1)) for k in range(grip)], [0.0142 + 0.0022 * (k % 2) for k in range(grip)], 7), "leather"),
             (ring("pommel", (0.0, 0.0, -0.083), 0.0185, 0.0052, 9, 5, Matrix.Rotation(math.radians(90.0), 4, 'Y')), "blade")]
    return parts


def knife():
    """A throwing knife in its loop, its ring up at the origin."""
    parts = [(ring("ring", (0.0, 0.0, 0.0), 0.0105, 0.0032, 7, 4, Matrix.Rotation(math.radians(90.0), 4, 'X')), "edge"),
             (box("grip", (0.011, 0.007, 0.052), (0.0, 0.0, -0.038), chamfer=0.0), "leather"),
             (loft("sheath", [[Vector((x * w, y * d, z)) for x, y in ((-1, -1), (1, -1), (1, 1), (-1, 1))] for z, w, d in ((-0.06, 0.0135, 0.0075), (-0.115, 0.0125, 0.0065), (-0.142, 0.003, 0.003))]), "leather")]
    return parts


def tail(pose, points, width, bones, seed=0.0, rows=16, columns=4, flutter=0.035, name="tail"):
    """A torn strip of cloth trailing along points (in the pose): bones(t) gives its weights along it."""
    path = spline(points, 6)
    laid = []
    for i in range(rows + 1):
        t = i / rows
        k = min(int(t * (len(path) - 1)), len(path) - 2)
        at = path[k].lerp(path[k + 1], t * (len(path) - 1) - k)
        ahead = (path[k + 1] - path[k]).normalized()
        roll = 0.9 * noise.noise(Vector((t * 2.2, seed, 0.0))) * smooth(0.0, 0.4, t) + 0.5 * math.sin(seed) * t
        side = ahead.cross(Vector((0.0, 0.0, 1.0))).normalized()
        up = side.cross(ahead)
        across = side * math.cos(roll) + up * math.sin(roll)
        lift = up * math.cos(roll) - side * math.sin(roll)
        wave = flutter * t * math.sin(t * 11.0 + seed * 2.0)
        broad = width * table(t, [(0.0, 0.55), (0.2, 0.9), (0.7, 1.0), (1.0, 0.7)])
        laid.append([at + across * broad * (j / columns - 0.5) + lift * (wave + 0.012 * math.sin(math.pi * j / columns * 2.0 + t * 7.0)) for j in range(columns + 1)])
    sheet, places = torn(name, laid, lambda u: 0.86 + 0.32 * noise.noise(Vector((u * 7.0, seed, 4.0))), [(0.5, 0.22 + 0.1 * math.sin(seed), 0.02)],
                         lambda u, v: v > 0.45 and noise.noise(Vector((u * 5.0, v * 11.0, seed))) > 0.5)
    weights = numpy.zeros((len(sheet.data.vertices), len(pose.names)))
    for index, (_u, v) in enumerate(places):
        for bone, share in bones(v).items():
            weights[index, pose.names.index(bone)] += share
    pose.undo(sheet, weights)
    return sheet


# --- Cloth pieces -------------------------------------------------------------------------------------------

def skirt_rows(points, top, bottom, clearance, flare, arc=None, rings=12, sides=48, center_y=0.03):
    """Rows of points round the hips and legs from top to bottom, each clearance(t) outside the outline
    of the body's points at its height, flaring toward the hem; arc = (from, to) angles (0 in front,
    toward +X) for a flap (see hero_gear._skirt)."""
    rows, previous = [], None
    center = Vector((0.0, center_y))
    for i in range(rings + 1):
        t = i / rings
        z = top + (bottom - top) * t
        outline = G._section(points, z) or previous
        previous = outline
        row = []
        for j in range(sides if arc is None else sides + 1):
            angle = math.tau * j / sides if arc is None else arc[0] + (arc[1] - arc[0]) * j / sides
            direction = Vector((math.sin(angle), -math.cos(angle)))
            radius = G._section_radius(outline, center, direction) + clearance(t) + flare * t ** 1.4
            row.append(Vector((direction.x * radius, center_y + direction.y * radius, z)))
        rows.append(row)
    return rows


def cloak(pose, solid, long=1.14, half=0.175, columns=60, rows=46, seed=4.0, spread=2.1, tears=((0.1, 0.3, 0.03), (0.24, 0.52, 0.05), (0.4, 0.2, 0.03), (0.55, 0.4, 0.04), (0.7, 0.26, 0.03), (0.88, 0.46, 0.05))):
    """A heavy cloak hung from the shoulders in the pose, its top edge (half wide to each side) lying on
    them behind the neck, long down the back, spread times as wide at the hem, torn. It falls over the
    body and over a cone behind the legs that keeps it from closing round them."""
    neck = pose.heads["neck_01"]
    tree = G._bvh([solid])
    cone = loft("cone", [[Vector((neck.x + math.sin(math.tau * j / 28) * w, neck.y + 0.02 + math.cos(math.tau * j / 28) * d, z)) for j in range(28)]
                         for z, w, d in ((1.0, 0.16, 0.12), (0.8, 0.22, 0.17), (0.5, 0.28, 0.22), (0.1, 0.35, 0.28))])
    laid = []
    for i in range(rows + 1):
        s = i / rows
        line = []
        for j in range(columns + 1):
            u = 2.0 * j / columns - 1.0
            broad = half * (1.0 + (spread - 1.0) * s ** 0.8)
            pleat = math.sin((u + 1.0) * math.tau * 4.5 + 2.4 * noise.noise(Vector((u * 2.0, s * 1.2, seed)))) * (0.004 + 0.04 * s) * (0.75 + 0.7 * noise.noise(Vector((u * 2.5, seed, 1.0))))
            x = neck.x + u * broad + pleat * 0.35
            if i == 0:
                y = neck.y + 0.012 + 0.045 * math.cos(u * 1.3)
                z = -1.0
            else:
                y = laid[-1][j].y + long / rows * table(s, [(0.0, 0.95), (0.12, 0.8), (0.3, 0.3), (1.0, 0.16)]) + pleat * 0.12
                step = long / rows
                z = laid[-1][j].z - (max(step ** 2 - (y - laid[-1][j].y) ** 2, 0.0)) ** 0.5
            hit = tree.ray_cast(Vector((x, y, 1.9)), Vector((0.0, 0.0, -1.0)))[0]
            if s < 0.3 and hit:
                z = max(z, hit.z + 0.02)
            line.append(Vector((x, y, z)))
        laid.append(line)
    sheet, places = torn("cloak", laid, lambda u: 0.9 + 0.2 * noise.noise(Vector((u * 9.0, seed, 0.0))) + 0.14 * noise.noise(Vector((u * 31.0, seed, 3.0))), tears,
                         lambda u, v: v > 0.5 and noise.noise(Vector((u * 13.0, v * 8.0, seed + 5.0))) > 0.55)
    # Its two long edges, for embroidery (wool's trim).
    marks = sheet.data.attributes.new("trim", 'FLOAT', 'POINT')
    marks.data.foreach_set("value", [smooth(0.86, 0.9, abs(2.0 * u - 1.0)) for u, _v in places])
    drape(sheet, lambda index: places[index][1] < 0.01, [solid, cone], 70, weight=0.5, stiff=22.0, bend=2.0, gap=0.012)
    bpy.data.objects.remove(cone)
    outward(sheet, Vector((neck.x, neck.y - 0.1, 0.0)), axis=True)
    return sheet


def pleat(rows, depth, count, seed=0.0, center_y=0.03):
    """Folds rows of points round the hips in and out, deeper toward the hem (count of them all round)."""
    for i, row in enumerate(rows):
        t = i / (len(rows) - 1)
        for point in row:
            out = Vector((point.x, point.y - center_y, 0.0)).normalized()
            angle = math.atan2(out.x, -out.y)
            wave = math.sin(angle * count + 2.2 * noise.noise(Vector((math.cos(angle) * 1.5, math.sin(angle) * 1.5, seed + t * 0.7))))
            point += out * depth * (0.15 + 0.85 * t) * wave * (0.7 + 0.6 * noise.noise(Vector((out.x * 3.0, out.y * 3.0, seed + 4.0))))
    return rows


def fur_collar(d, under, wide=0.172, deep=0.118, thick=0.048, seed=5.0, steps=54, sides=12):
    """A thick fur collar round the neck on the shoulders, lying on the objects under it, lower in front,
    where its ends nearly meet. Returns it with its two ends' place in front."""
    neck = d.at("neck_01")
    tree, heart = G._bvh(under), neck + Vector((0.0, 0.03, -0.16))
    points, radii = [], []
    for k in range(steps + 1):
        t = k / steps
        a = math.radians(13.0 + 334.0 * t)
        front = ((1.0 + math.cos(a)) * 0.5) ** 1.5
        point = neck + Vector((math.sin(a) * wide * (1.0 - 0.25 * front), 0.006 - math.cos(a) * deep * (1.0 + 0.12 * front), 0.012 - 0.15 * front))
        # The outermost of what's under it, seen from the chest.
        way = (point - heart).normalized()
        reach = max((hit - heart).length for hit in [tree.ray_cast(heart + way * 0.6, -way, 0.6)[0] or point])
        points.append(heart + way * (reach + thick * 0.45))
        radii.append(thick * (0.62 + 0.38 * smooth(0.0, 0.16, min(t, 1.0 - t))))
    for _time in range(4):
        points = [points[0]] + [a * 0.25 + b * 0.5 + c * 0.25 for a, b, c in zip(points, points[1:], points[2:])] + [points[-1]]
    core = tube("collar", points, [radius * 0.82 for radius in radii], sides, 0.8)
    middle = Vector((0.0, neck.y, neck.z - 0.05))
    for vertex in core.data.vertices:
        vertex.co += (vertex.co - middle).normalized() * noise.noise(vertex.co * 34.0 + Vector((seed, 0.0, 0.0))) * 0.014
    # Matted locks all over it, lying outward and down.
    locks = [core]
    for k in range(1, steps):
        along = (points[k + 1] - points[k - 1]).normalized()
        away = (points[k] - middle).normalized()
        away = (away - along * away.dot(along)).normalized()
        over = along.cross(away)
        for turn in (-1.9, -1.1, -0.4, 0.3, 1.0, 1.8):
            angle = turn + rng.uniform(-0.35, 0.35)
            out = (away * math.cos(angle) + over * math.sin(angle)).normalized()
            root = points[k] + out * radii[k] * 0.62 + along * rng.uniform(-0.01, 0.01)
            tip = out * rng.uniform(0.55, 0.95) + away * 0.35 + along * rng.uniform(-0.6, 0.6) + Vector((0.0, 0.0, -0.45))
            long = radii[k] * rng.uniform(0.75, 1.35)
            path = [root, root + out * long * 0.45, root + out * long * 0.45 + tip.normalized() * long * 0.55]
            locks.append(tube("lock", path, [radii[k] * 0.3, radii[k] * 0.22, 0.0015], 3, 0.6, caps=False))
    return P.join(locks, "collar"), (points[0] + points[-1]) * 0.5


def apron(points, top=1.375, waist=1.06, bottom=0.4, columns=30, rows=30, seed=12.0):
    """A leather apron over the trunk's and the legs' points in the rest pose: a bib on the chest, tied at
    the waist, wide over the thighs, its hem worn and cut. Too stiff to fall like cloth. Returns it
    with its bib's two corners."""
    laid, reached = [], [0.0] * (columns + 1)
    for i in range(rows + 1):
        s = i / rows
        z = top + (bottom - top) * s
        outline = G._section(points, z, 0.035)
        hang = smooth(waist, bottom, z)
        half = math.radians(table(z, [(bottom, 46.0), (0.8, 54.0), (waist, 64.0), (waist + 0.1, 54.0), (top - 0.08, 33.0), (top, 30.0)]))
        line = []
        for j in range(columns + 1):
            u = 2.0 * j / columns - 1.0
            heading = Vector((math.sin(u * half), -math.cos(u * half)))
            fold = 0.016 * hang * math.sin(u * 7.0 + 2.6 * noise.noise(Vector((u * 1.4, s * 1.6, seed)))) + 0.008 * noise.noise(Vector((u * 5.0, z * 9.0, seed)))
            radius = G._section_radius(outline, Vector((0.0, 0.03)), heading) + 0.01 + 0.022 * smooth(waist, waist - 0.08, z)
            # Below the belt it hangs straight down from the widest place above.
            if z < waist:
                radius = max(radius, reached[j] + 0.0012)
            reached[j] = radius
            radius += fold
            line.append(Vector((heading.x * radius, 0.03 + heading.y * radius, z + 0.012 * (1.0 - s) * u * u)))
        laid.append(line)
    corners = [laid[0][0].copy(), laid[0][-1].copy()]
    sheet, _places = torn("apron", laid, lambda u: 0.95 + 0.07 * noise.noise(Vector((u * 6.0, seed, 0.0))) + 0.05 * noise.noise(Vector((u * 23.0, seed, 1.0))), [(0.27, 0.2, 0.02), (0.66, 0.12, 0.015)])
    return outward(sheet, Vector((0.0, 0.05, 0.0)), axis=True), corners


# --- What glows ---------------------------------------------------------------------------------------------

def eye(at, radius):
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=1, radius=radius)
    obj = P.mesh_object("eye", bm)
    obj.data.transform(Matrix.Translation(at))
    return obj


def glowing(parts):
    """The eyes and whatever else burns, as the mesh the game colors: [(object, weights)]."""
    lit = Dresser(None)
    for obj, weights in parts:
        lit.add(obj, weights)
    obj = lit.assemble()
    obj.name = obj.data.name = "GlowEyes"
    while obj.data.uv_layers:
        obj.data.uv_layers.remove(obj.data.uv_layers[0])
    obj.data.uv_layers.new(name="UVMap")
    P.unwrap(obj)
    obj.data.materials.clear()
    obj.data.materials.append(P.glow("GlowEyes", (1.0, 1.0, 1.0), 3.0))
    return obj
