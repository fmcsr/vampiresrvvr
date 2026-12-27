"""The hero's hair, combed back, his beard, and the fur he wears: locks of it, each a narrow ribbon that
tapers to its tip, laid over a soft shape the way it grows (for his own, the base characters' hairstyles:
Quaternius, CC0).

Each kind wears one small texture of strands made here (no scans): columns of them, dark ones for what
lies underneath and lighter ones for what lies on top, dark at the roots and paler toward the tips.
"""
import math
import os
import random

import bmesh
import bpy
import numpy
from mathutils import Vector, noise

import boss_gear as W
import hero_gear as G
import painted as P
import skeleton as K

smooth, table = W.smooth, W.table

# Linear colors: at the roots, along the locks, at the tips, and the odd ones among them. His own is brown,
# going gray here and there.
BROWN = ((0.0082, 0.0047, 0.003), (0.0245, 0.0138, 0.0081), (0.05, 0.0293, 0.0171), (0.068, 0.06, 0.053))
# The texture: its columns, each a slice of hair as wide as a lock, and its size.
COLUMNS, WIDE, TALL = 8, 512, 1024


def _encoded(linear):
    """Linear light as an sRGB picture holds it."""
    return numpy.where(linear <= 0.0031308, linear * 12.92, 1.055 * numpy.maximum(linear, 0.0031308) ** (1.0 / 2.4) - 0.055)


def strands(kind, palette):
    """The strands' pictures: color, normal, and occlusion-roughness-metal."""
    root, lock, tip, odd = palette
    pick = numpy.random.default_rng(19)
    slice_ = WIDE // COLUMNS
    v = numpy.linspace(0.0, 1.0, TALL)[:, None]
    height = numpy.zeros((TALL, WIDE))
    tone = numpy.zeros((TALL, WIDE))
    gray = numpy.zeros((TALL, WIDE))
    for column in range(COLUMNS):
        # Strands of a few widths side by side, wandering a little on their way down.
        x = numpy.arange(slice_)[None, :] + 1.6 * numpy.sin(v * 5.0 + column) + 0.7 * numpy.sin(v * 17.0 + column * 2.3)
        piled, shade, pale = numpy.zeros((TALL, slice_)), numpy.zeros((TALL, slice_)), numpy.zeros((TALL, slice_))
        for thick, count, tall in ((9.0, 9, 0.5), (4.0, 22, 0.32), (1.8, 46, 0.2)):
            for _strand in range(count):
                at = pick.uniform(0.0, slice_)
                away = (x - at + slice_ * 0.5) % slice_ - slice_ * 0.5
                away = away + 2.5 * numpy.sin(v * pick.uniform(2.0, 6.0) + pick.uniform(0.0, 6.0))
                bump = numpy.exp(-(away / (thick * 0.5)) ** 2) * tall
                piled = numpy.maximum(piled, bump + pick.uniform(0.0, 0.5))  * 1.0
                shade = numpy.where(bump > tall * 0.35, pick.uniform(-1.0, 1.0) * 0.5 + shade * 0.5, shade)
                if pick.random() < 0.09:
                    pale = numpy.maximum(pale, bump / tall)
        span = slice(column * slice_, (column + 1) * slice_)
        height[:, span] = piled
        # The first columns lie underneath.
        tone[:, span] = shade * 0.34 + (column / (COLUMNS - 1) - 0.5) * 0.9
        gray[:, span] = pale * smooth(1.0, 5.0, column)
    along = numpy.clip(v * 1.15, 0.0, 1.0) ** 0.8
    level = numpy.clip(along * 0.85 + tone * 0.42 + (height - height.mean()) * 0.5, 0.0, 1.0)
    color = numpy.zeros((TALL, WIDE, 3))
    for k in range(3):
        low = root[k] + (lock[k] - root[k]) * numpy.clip(level * 2.0, 0.0, 1.0)
        color[..., k] = low + (tip[k] - lock[k]) * numpy.clip(level * 2.0 - 1.0, 0.0, 1.0)
        color[..., k] += (odd[k] - color[..., k]) * gray * 0.55 * numpy.clip(level * 1.4, 0.0, 1.0)
    slope = numpy.gradient(height, axis=1) * 5.0
    fall = numpy.gradient(height, axis=0) * 5.0
    size = numpy.sqrt(slope ** 2 + fall ** 2 + 1.0)
    normal = numpy.stack((-slope / size, -fall / size, 1.0 / size), axis=-1) * 0.5 + 0.5
    hollow = numpy.clip(0.45 + (height - height.min()) / (numpy.ptp(height) + 1e-6), 0.0, 1.0)
    orm = numpy.stack((hollow, numpy.clip(0.62 - 0.16 * level, 0.0, 1.0), numpy.zeros_like(hollow)), axis=-1)
    return {"color": _picture(kind + "_color", _encoded(color), False), "normal": _picture(kind + "_normal", normal, True), "orm": _picture(kind + "_orm", orm, True)}


def _picture(name, pixels, data):
    """A picture made here, kept beside the others and in the .blend; pixels: rows from the bottom up."""
    tall, wide, deep = pixels.shape
    image = bpy.data.images.new(name, wide, tall, alpha=deep == 4, is_data=data)
    whole = numpy.ones((tall, wide, 4), dtype=numpy.float32)
    whole[..., :deep] = pixels
    if deep == 4:
        # What's see-through keeps its color.
        image.alpha_mode = 'CHANNEL_PACKED'
    image.pixels.foreach_set(whole.ravel())
    os.makedirs(G.BUILD, exist_ok=True)
    image.filepath_raw = os.path.join(G.BUILD, name + ".png")
    image.file_format = 'PNG'
    image.save()
    image.pack()
    return image


# The cards of fur in their texture, side by side.
CARDS = 4


def pelt(kind, palette, wide=256, tall=256, wisps=15):
    """The pictures of fur (color with what's see-through, normal, occlusion-roughness-metal): CARDS cards of
    wisps, one over the other, closed at their roots, each running out in a point of its own. Wisps, not
    hairs: from the game's height finer ones would only flicker."""
    root, lock, tip, odd = (numpy.array(color) for color in palette)
    pick = numpy.random.default_rng(23)
    slice_ = wide // CARDS
    v = numpy.linspace(0.0, 1.0, tall)[:, None]
    color, alpha, height = numpy.zeros((tall, wide, 3)), numpy.zeros((tall, wide)), numpy.zeros((tall, wide))
    color[:] = root
    for card in range(CARDS):
        span = slice(card * slice_, (card + 1) * slice_)
        x = numpy.arange(slice_)[None, :] + 0.5
        for k, depth in enumerate(numpy.linspace(0.0, 1.0, wisps)):
            # The middle ones are the longest, the ones on top the palest.
            at = pick.uniform(0.15, 0.85)
            ends = pick.uniform(0.76, 1.0) * (1.0 - 0.34 * abs(at * 2.0 - 1.0) ** 2.0)
            bend = pick.uniform(-0.08, 0.08) + (0.5 - at) * 0.16
            middle = (at + bend * v ** 1.6) * slice_
            half = slice_ * pick.uniform(0.1, 0.155) * numpy.clip((ends - v) / ends, 0.0, 1.0) ** 0.6
            across = (x - middle) / numpy.maximum(half, 1e-6)
            body = numpy.abs(across) < 1.0
            t = numpy.clip(v / ends, 0.0, 1.0)[..., None]
            pale = odd if pick.random() < 0.14 else tip
            shade = numpy.where(t < 0.45, root + (lock - root) * (t / 0.45), lock + (pale - lock) * ((t - 0.45) / 0.55) ** 1.2)
            hairs = 1.0 + 0.22 * numpy.sin(across * 5.0 + pick.uniform(0.0, 6.0)) + 0.14 * numpy.sin(across * 11.0 + pick.uniform(0.0, 6.0))
            round_ = numpy.sqrt(numpy.clip(1.0 - across ** 2, 0.0, 1.0))
            shade = shade * ((0.62 + 0.5 * depth) * pick.uniform(0.86, 1.14) * hairs * (0.62 + 0.38 * round_))[..., None]
            color[:, span][body] = shade[body]
            alpha[:, span][body] = 1.0
            height[:, span][body] = (depth * 2.0 + round_ * 1.2 + 0.12 * hairs)[body]
    # The roots close up.
    alpha = numpy.maximum(alpha, (v < 0.14) * 1.0)
    slope, fall = numpy.gradient(height, axis=1) * 1.3, numpy.gradient(height, axis=0) * 0.5
    size = numpy.sqrt(slope ** 2 + fall ** 2 + 1.0)
    normal = numpy.stack((-slope / size, -fall / size, 1.0 / size), axis=-1) * 0.5 + 0.5
    along = numpy.broadcast_to(v, (tall, wide))
    orm = numpy.stack((numpy.clip(0.35 + along * 1.1, 0.0, 1.0), numpy.full((tall, wide), 0.85), numpy.zeros((tall, wide))), axis=-1)
    return {"color": _picture(kind + "_color", numpy.concatenate((_encoded(color), alpha[..., None]), axis=-1), False),
            "normal": _picture(kind + "_normal", normal, True), "orm": _picture(kind + "_orm", orm, True)}


def material(kind="Hair", palette=BROWN, painted=None):
    """The one material of all hair of a kind: painted (kind, palette) makes its pictures, strands() or pelt()."""
    if "Gear_" + kind in bpy.data.materials:
        return bpy.data.materials["Gear_" + kind]
    made, pictures = bpy.data.materials.new("Gear_" + kind), (painted or strands)(kind, palette)
    made.use_nodes = True
    nodes, links = made.node_tree.nodes, made.node_tree.links
    principled = nodes['Principled BSDF']

    def texture(name):
        node = nodes.new('ShaderNodeTexImage')
        node.image = pictures[name]
        return node.outputs['Color']
    base = texture("color")
    links.new(base, principled.inputs['Base Color'])
    if pictures["color"].alpha_mode == 'CHANNEL_PACKED':
        # There or not there (the exporter knows this pair of nodes), a little fuller than half.
        less, there = nodes.new('ShaderNodeMath'), nodes.new('ShaderNodeMath')
        less.operation, there.operation = 'LESS_THAN', 'SUBTRACT'
        links.new(base.node.outputs['Alpha'], less.inputs[0])
        less.inputs[1].default_value = 0.4
        there.inputs[0].default_value = 1.0
        links.new(less.outputs[0], there.inputs[1])
        links.new(there.outputs[0], principled.inputs['Alpha'])
    split = nodes.new('ShaderNodeSeparateColor')
    links.new(texture("orm"), split.inputs[0])
    links.new(split.outputs[1], principled.inputs['Roughness'])
    links.new(split.outputs[2], principled.inputs['Metallic'])
    normal = nodes.new('ShaderNodeNormalMap')
    links.new(texture("normal"), normal.inputs['Color'])
    links.new(normal.outputs[0], principled.inputs['Normal'])
    return made


class Grown:
    """A finished mesh of hair in the place of a hero_coat.Piece: nothing of it is baked."""

    def __init__(self, obj, rig):
        self.obj, self.rig = obj, rig

    def finish(self, baked=True):
        K.bind([self.obj], self.rig)
        return self.obj


def _style(style):
    """One of the pack's hairstyles as a plain mesh where the hero wears it."""
    objects = G._import(G.HAIRSTYLES % style)
    mesh = G._main_mesh(objects)
    world = mesh.matrix_world.copy()
    for obj in objects:
        if obj is not mesh:
            bpy.data.objects.remove(obj)
    mesh.parent = None
    mesh.matrix_world = world
    P.select_only(mesh)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    mesh.modifiers.clear()
    mesh.vertex_groups.clear()
    return mesh


def cushion(mesh, voxel, rounds, within):
    """The soft shape under the locks: a hairstyle melted into one body and evened out, within metres
    inside where it was."""
    body = W.dummy([mesh], voxel)

    def soften(bm, world, inverse):
        for _round in range(rounds):
            bmesh.ops.smooth_vert(bm, verts=bm.verts, factor=0.5, use_axis_x=True, use_axis_y=True, use_axis_z=True)
        bm.normal_update()
        for vertex, normal in [(v, v.normal.copy()) for v in bm.verts]:
            vertex.co -= normal * within
    G._edit(body, soften)
    for polygon in body.data.polygons:
        polygon.use_smooth = True
    return body


class Locks:
    """Ribbons of hair, gathered into one mesh that wears a material()."""

    def __init__(self, worn):
        self.worn, self.normals = worn, []
        self.bm = bmesh.new()
        self.uv = self.bm.loops.layers.uv.new("UVMap")

    def add(self, points, normals, width, column, arch=0.24, start=0.55, blunt=0.1, across=3, columns=COLUMNS):
        """A ribbon along points, its back to normals: as wide as width in its middle, start of that at the
        root, tapering to blunt of it; arch: how round its back is, for its width; across: how many points
        wide it is. It's lit like what it lies on, a little rounder: that's what makes many of them one
        head of hair instead of so many leaves."""
        last = len(points) - 1
        rows, places = [], [-1.0 + 2.0 * k / (across - 1) for k in range(across)]
        for k, (point, normal) in enumerate(zip(points, normals)):
            t = k / last
            ahead = (points[min(k + 1, last)] - points[max(k - 1, 0)]).normalized()
            side = ahead.cross(normal).normalized()
            wide = width * table(t, [(0.0, start), (0.3, 1.0), (0.6, 0.86), (0.85, 0.48), (1.0, blunt)])
            row = []
            for x in places:
                row.append(self.bm.verts.new(point + side * wide * 0.5 * x + normal * wide * arch * (0.4 - abs(x))))
                self.normals.append((normal + side * x * 0.5).normalized())
            rows.append(row)
        for k in range(last):
            for j in range(across - 1):
                corners = (rows[k][j], rows[k][j + 1], rows[k + 1][j + 1], rows[k + 1][j])
                face = self.bm.faces.new(corners)
                face.smooth = True
                for loop, (a, b) in zip(face.loops, ((j, k), (j + 1, k), (j + 1, k + 1), (j, k + 1))):
                    loop[self.uv].uv = ((column + 0.04 + 0.92 * a / (across - 1)) / columns, 0.02 + 0.96 * b / last)

    def finish(self, name):
        self.bm.normal_update()
        made = P.mesh_object(name, self.bm)
        for polygon in made.data.polygons:
            polygon.use_smooth = True
        made.data.materials.append(self.worn)
        made.data.normals_split_custom_set_from_vertices(self.normals)
        return made


def spread(body, count, apart, keep, rng):
    """Up to count places on a body where keep(place, normal) is true, at least apart metres from each other."""
    faces = [polygon for polygon in body.data.polygons if keep(polygon.center, polygon.normal)]
    areas, total = [], 0.0
    for polygon in faces:
        total += polygon.area
        areas.append(total)
    chosen = []
    for _try in range(count * 30):
        if len(chosen) >= count:
            break
        at = rng.uniform(0.0, total)
        low, high = 0, len(areas) - 1
        while low < high:
            middle = (low + high) // 2
            low, high = (middle + 1, high) if areas[middle] < at else (low, middle)
        point = faces[low].center
        if all((point - other).length > apart for other, _n in chosen):
            chosen.append((point.copy(), faces[low].normal.copy()))
    return chosen


def comb(tree, root, flow, long, steps, lift, free=0.006, fine=4):
    """A lock's way from its root over a body (tree), in steps of fine smaller ones: led by flow(place,
    normal), its height over it lift(t). Past the body's edge it hangs down on its own."""
    points, normals = [], []
    point, normal, _index, _distance = tree.find_nearest(root)
    hanging, way = False, flow(point, normal)
    step = long / steps / fine
    for k in range(steps * fine + 1):
        if k % fine == 0:
            points.append(point + normal * lift(k / (steps * fine)))
            normals.append(normal.copy())
        if hanging:
            way = (way + Vector((0.0, 0.0, -0.35 / fine))).normalized()
        else:
            way = flow(point, normal)
            way = (way - normal * way.dot(normal)).normalized()
        ahead = point + way * step
        hit, there, _index, distance = tree.find_nearest(ahead)
        if hanging or distance > free:
            hanging = True
            point = ahead
        else:
            blend = 0.65 / fine * 1.6
            point, normal = hit, (normal * (1.0 - blend) + there * blend).normalized()
    return points, normals


def covered(body, name, worn, copy=True, roots=0.3):
    """The soft shape itself, in the darkest strands (only as much of them as roots), under the locks (a
    copy, or the shape as it is)."""
    under = body
    if copy:
        under = body.copy()
        under.data = body.data.copy()
        under.name = under.data.name = name
        bpy.context.scene.collection.objects.link(under)
    while under.data.uv_layers:
        under.data.uv_layers.remove(under.data.uv_layers[0])
    layer = under.data.uv_layers.new(name="UVMap")
    for loop in under.data.loops:
        p = under.data.vertices[loop.vertex_index].co
        layer.data[loop.index].uv = ((0.1 + 0.8 * abs((p.x * 9.0) % 2.0 - 1.0)) / COLUMNS, 0.02 + roots * abs((p.y * 5.0 + p.z * 4.0) % 2.0 - 1.0))
    under.data.materials.clear()
    under.data.materials.append(worn)
    for polygon in under.data.polygons:
        polygon.material_index = 0
        polygon.use_smooth = True
    return under


def _lightened(obj, triangles):
    now = W.triangles(obj)
    if now > triangles:
        modifier = obj.modifiers.new("Light", 'DECIMATE')
        modifier.ratio = triangles / now
        P.select_only(obj)
        bpy.ops.object.modifier_apply(modifier=modifier.name)
    return obj


def hair(body, name="Hair"):
    """Hair to the nape, combed back from the brow, over a bare body."""
    rng = random.Random(5)
    shape = cushion(_style("Hair_SimpleParted"), 0.0055, 9, 0.004)
    points = [vertex.co for vertex in shape.data.vertices]
    middle = Vector((0.0, (min(p.y for p in points) + max(p.y for p in points)) * 0.5, 1.7))
    # Past its edge the hair lies on the skin.
    alone, tree = G._bvh([shape]), G._bvh([shape, body])

    def turn(p):
        """How far round over the head from its crown (0) a place is: front -90, back 90 degrees."""
        return math.degrees(math.atan2(p.y - middle.y, p.z - middle.z))

    def flow(p, normal):
        a = math.radians(turn(p))
        # Away from the parting on the left in front, together again behind.
        aside = 0.3 * smooth(20.0, -40.0, turn(p)) * smooth(0.06, 0.03, abs(p.x)) * (1.0 if p.x > 0.022 else -1.0) - 2.2 * p.x * smooth(30.0, 100.0, turn(p))
        return Vector((aside + 0.28 * noise.noise(p * 26.0), math.cos(a), -math.sin(a) - 0.12 * smooth(0.05, 0.08, abs(p.x))))
    outside = lambda p, normal: normal.dot(p - middle) > 0.0 and alone.ray_cast(p + normal * 0.002, normal, 0.03)[0] is None
    locks = Locks(material())
    roots = spread(shape, 165, 0.0092, outside, rng)
    # From the nape up, so what grows in front lies on what grows behind it.
    roots.sort(key=lambda root: -turn(root[0]))
    for root, normal in roots:
        at = turn(root)
        front = smooth(-25.0, -60.0, at)
        long = rng.uniform(0.07, 0.11) * (1.0 - 0.45 * smooth(70.0, 125.0, at)) * (1.0 - 0.3 * smooth(0.06, 0.085, abs(root.x)))
        # The hairline is a little in front of the shape's edge.
        root = root - flow(root, normal).normalized() * 0.016 * front
        high, flip = rng.uniform(0.0025, 0.006) + 0.0045 * front, rng.uniform(-0.001, 0.0035)
        points, normals = comb(tree, root, flow, long, 6, lambda t: 0.0005 + high * math.sin(math.pi * min(t * 1.15, 1.0)) ** 0.8 + flip * t ** 3)
        locks.add(points, normals, rng.uniform(0.0125, 0.0195), min(int(1 + 7 * rng.random() ** 0.9), 7))
    # Thin ones that got loose.
    for root, _normal in spread(shape, 26, 0.014, outside, rng):
        flip = rng.uniform(0.003, 0.008)
        points, normals = comb(tree, root, flow, rng.uniform(0.05, 0.085), 5, lambda t: 0.004 + flip * t ** 1.5)
        locks.add(points, normals, rng.uniform(0.003, 0.0045), 7)
    made = locks.finish(name)
    under = _lightened(covered(shape, "under", material()), 600)
    bpy.data.objects.remove(shape)
    return _joined([under, made], name)


def beard(body, name="Beard", short=False):
    """A full, short beard and a moustache; short: only what a coif leaves free of it, trimmed."""
    rng = random.Random(8)
    shape = cushion(_style("Hair_Beard"), 0.0042, 5, 0.0022)
    points = [vertex.co for vertex in shape.data.vertices]
    front, low, high = min(p.y for p in points), min(p.z for p in points), max(p.z for p in points)
    alone, tree = G._bvh([shape]), G._bvh([shape, body])
    lip = low + (high - low) * 0.5
    middle = Vector((0.0, front + 0.075, lip + 0.02))
    free = lambda p: p.z > 1.6 and abs(math.degrees(math.atan2(p.x, -(p.y - front - 0.1)))) < 38.0
    if short:
        G._delete_faces(shape, lambda at, normal, face: not free(at))

    def flow(p, normal):
        side = 1.0 if p.x > 0.0 else -1.0
        over = smooth(lip + 0.004, lip + 0.012, p.z) * smooth(0.036, 0.026, abs(p.x)) * smooth(front + 0.045, front + 0.03, p.y)
        down = Vector((-side * 0.35 * smooth(lip, low, p.z) * smooth(0.0, 0.02, abs(p.x)), -0.5, -1.0))
        return down.lerp(Vector((side, 0.15, -0.55)), over) + Vector((0.35 * noise.noise(p * 40.0), 0.0, 0.0))
    outside = lambda p, normal: normal.dot(p - middle) > 0.0 and alone.ray_cast(p + normal * 0.0015, normal, 0.02)[0] is None and (not short or free(p))
    locks = Locks(material())
    roots = spread(shape, 105 if short else 170, 0.0055, outside, rng)
    # From the bottom up: what grows higher lies on top.
    roots.sort(key=lambda root: root[0].z)
    for root, _normal in roots:
        chin = smooth(lip + 0.005, low + 0.015, root.z) * smooth(0.05, 0.02, abs(root.x))
        long = rng.uniform(0.011, 0.016) if short else rng.uniform(0.016, 0.025) + 0.007 * chin
        up = rng.uniform(0.0012, 0.003)
        points, normals = comb(tree, root, flow, long, 3, lambda t: 0.0004 + up * math.sin(math.pi * min(t * 1.1, 1.0)) + 0.0012 * t * t, 0.004)
        locks.add(points, normals, rng.uniform(0.006, 0.0095), min(int(1 + 6 * rng.random()), 6))
    made = locks.finish(name)
    under = _lightened(covered(shape, "under", material()), 420)
    bpy.data.objects.remove(shape)
    return _joined([under, made], name)


def _joined(parts, name):
    made = P.join(parts, name)
    made.data.name = name
    return made


def grow(rig, body):
    """His hair, his beard and what shows of it in a coif, held by the rig's head."""
    pieces = [hair(body), beard(body), beard(body, "Whiskers", True)]
    for piece in pieces:
        G._set_weights(piece, lambda position: {"Head": 1.0})
        Grown(piece, rig).finish()
        print("PIECE %s %d triangles" % (piece.name, W.triangles(piece)), flush=True)
    return pieces
