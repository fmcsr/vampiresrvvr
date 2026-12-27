"""The fallen army's camp: tents, a pavilion, wagons, barricades, racks, sacks, bedrolls and a cooking
tripod, built in Blender piece by piece. Canvas is real cloth: a sheet pegged and pinned where a tent
is, hung with some slack and left to fall in a cloth simulation. Every board takes one plank of a
scanned planking texture, so its grain runs along it. The pieces carry tiling surfaces instead of
textures of their own (materials named canvas, planks, timber, iron, rope, leather, sack and bone, which the
game swaps for materials/camp/*.tres) and wear their dirt, shade and dyes in their vertex colors:
occlusion baked over the ground, mud climbing from the hem, stains and stripes.

blender --background --factory-startup --python art/blender/camp_kit.py -- [--export] [--render <file>] [piece ...]
--export writes models/camp/<piece>.gltf; --render lays the pieces out in a row, seen like in the game.
"""
import math
import os
import random
import re
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector, noise

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bones as B  # noqa: E402
from stamp import stamp  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
EXPORT = os.path.join(ROOT, "models", "camp", "%s.gltf")
SCANS = os.path.join(ROOT, "models", "polyhaven", "%s", "%s_1k.gltf")

# Where each plank of the scanned planking lies across its texture (u from, u to), and the metres one
# tile covers along the grain.
STRIPS = {
    "planks": ([(0.066, 0.163), (0.171, 0.277), (0.285, 0.388), (0.396, 0.5), (0.508, 0.613), (0.621, 0.723), (0.731, 0.836)], 2.0),
    "timber": ([(0.17, 0.3), (0.314, 0.45), (0.464, 0.592), (0.606, 0.734), (0.748, 0.873)], 2.2),
}
IVORY = (0.86, 0.79, 0.66)
RED = (0.42, 0.075, 0.055)
MUD = (0.2, 0.15, 0.11)

rng = random.Random(5)


# --- Shapes ---------------------------------------------------------------------------------------

def _material(name):
    return bpy.data.materials.get(name) or bpy.data.materials.new(name)


def _finish(name, bm, material, tint=(1.0, 1.0, 1.0), smooth=True):
    """The bmesh as an object of one material, every corner tinted."""
    mesh = bpy.data.meshes.new(name)
    bm.normal_update()
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    mesh.materials.append(_material(material))
    for polygon in mesh.polygons:
        polygon.use_smooth = smooth
    colors = mesh.color_attributes.new("Color", 'FLOAT_COLOR', 'CORNER')
    values = np.ones(len(mesh.loops) * 4, dtype=np.float32)
    values.reshape(-1, 4)[:, :3] = tint
    colors.data.foreach_set("color", values)
    return obj


def _frame(direction):
    """A basis whose X runs along direction, Z as near up as it gets."""
    x = direction.normalized()
    up = Vector((0.0, 0.0, 1.0)) if abs(x.z) < 0.98 else Vector((0.0, 1.0, 0.0))
    y = up.cross(x).normalized()
    return Matrix((x, y, x.cross(y))).transposed()


def board(a, b, width, thickness, material="planks", roll=0.0, tint=None, wear=0.006):
    """A plank from a to b: worn edges, a slight bow, one plank of the texture along it."""
    a, b = Vector(a), Vector(b)
    length = (b - a).length
    cuts = max(1, int(length / 0.35))
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    long_edges = [e for e in bm.edges if abs((e.verts[0].co - e.verts[1].co).x) > 0.5]
    bmesh.ops.subdivide_edges(bm, edges=long_edges, cuts=cuts, use_grid_fill=True)
    bow = rng.uniform(-1.0, 1.0) * length * 0.008
    for v in bm.verts:
        t = v.co.x
        v.co = Vector((t * length, v.co.y * width, v.co.z * thickness))
        v.co += Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-1, 1))) * wear * 0.5
        v.co.z += bow * (1.0 - (2.0 * t) ** 2)
    bmesh.ops.bevel(bm, geom=[e for e in bm.edges if e.calc_face_angle(0.0) > 0.8], offset=min(wear * 1.6, thickness * 0.3),
                    segments=1, affect='EDGES')
    strips, tile = STRIPS[material]
    left, right = rng.choice(strips)
    along = rng.random()
    uv = bm.loops.layers.uv.new("UVMap")
    for face in bm.faces:
        n = face.normal
        flat = abs(n.z) >= abs(n.y)
        for loop in face.loops:
            p = loop.vert.co
            across = p.y / width if flat else p.z / max(width, thickness)
            loop[uv].uv = (left + (min(max(across, -0.5), 0.5) + 0.5) * (right - left), along + p.x / tile)
    shade = rng.uniform(0.75, 1.1)
    obj = _finish("board", bm, material, tint or (shade, shade * 0.97, shade * 0.93))
    obj.matrix_world = Matrix.Translation((a + b) * 0.5) @ (_frame(b - a) @ Matrix.Rotation(roll, 3, 'X')).to_4x4()
    return obj


def pole(points, radius, material="timber", sides=8, tip=None, tint=None, knots=0.05):
    """A round pole or rope along points; radius may be a list; tip sharpens its end over tip metres,
    showing pale wood."""
    points = [Vector(p) for p in points]
    radii = list(radius) if isinstance(radius, (list, tuple)) else [radius] * len(points)
    if len(points) == 2 and material != "rope":
        steps = max(2, int((points[1] - points[0]).length / 0.3))
        a, b = points
        r0, r1 = radii
        points = [a.lerp(b, k / steps) for k in range(steps + 1)]
        radii = [r0 + (r1 - r0) * k / steps for k in range(steps + 1)]
    if tip:
        end = points[-1]
        back = (points[-2] - end).normalized()
        points[-1:] = [end + back * tip, end]
        radii[-1:] = [radii[-1], 0.004]
    strips, tile = STRIPS.get(material, ([(0.0, 1.0)], 0.25))
    left, right = rng.choice(strips)
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    rings, travelled = [], [0.0]
    for k, point in enumerate(points):
        ahead = points[min(k + 1, len(points) - 1)] - points[max(k - 1, 0)]
        turn = _frame(ahead)
        wobble = 1.0 + rng.uniform(-knots, knots)
        rings.append([bm.verts.new(point + turn @ Vector((0.0, math.cos(math.tau * j / sides), math.sin(math.tau * j / sides)))
                                   * radii[k] * wobble) for j in range(sides)])
        if k:
            travelled.append(travelled[-1] + (point - points[k - 1]).length)
    for k in range(len(rings) - 1):
        for j in range(sides):
            i = (j + 1) % sides
            face = bm.faces.new((rings[k][j], rings[k][i], rings[k + 1][i], rings[k + 1][j]))
            for loop, (u, v) in zip(face.loops, ((j, k), (j + 1, k), (j + 1, k + 1), (j, k + 1))):
                loop[uv].uv = (left + u / sides * (right - left), travelled[v] / tile)
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    shade = rng.uniform(0.8, 1.1)
    obj = _finish("pole", bm, material, tint or (shade, shade * 0.96, shade * 0.9))
    # The sawn ends stay flat; smoothed over, they look like balls.
    for polygon in obj.data.polygons:
        if len(polygon.vertices) == sides and sides > 4:
            polygon.use_smooth = False
    if tip:
        tint_where(obj, lambda p: 0.0 if (p - points[-1]).length > tip * 1.05 else 0.85, (1.5, 1.3, 1.0))
    return obj


def lathe(profile, at, material, sides=20, tint=(1.0, 1.0, 1.0), turn=None, scale_uv=1.0):
    """Turned round +Z from a profile [(r, z)], then turned and moved."""
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    rings = [[bm.verts.new((math.cos(math.tau * j / sides) * r, math.sin(math.tau * j / sides) * r, z)) for j in range(sides)]
             for r, z in profile]
    run = [0.0]
    for (r0, z0), (r1, z1) in zip(profile, profile[1:]):
        run.append(run[-1] + math.hypot(r1 - r0, z1 - z0))
    wide = max(r for r, _ in profile) * math.tau
    for k in range(len(rings) - 1):
        for j in range(sides):
            i = (j + 1) % sides
            face = bm.faces.new((rings[k][j], rings[k][i], rings[k + 1][i], rings[k + 1][j]))
            for loop, (u, v) in zip(face.loops, ((j, k), (j + 1, k), (j + 1, k + 1), (j, k + 1))):
                loop[uv].uv = (u / sides * wide * scale_uv, run[v] * scale_uv)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    obj = _finish("lathe", bm, material, tint)
    obj.matrix_world = Matrix.Translation(Vector(at)) @ (turn.to_4x4() if turn else Matrix.Identity(4))
    return obj


def sheet(rows, tile=0.9, name="canvas", material="canvas", tint=IVORY, closed=False):
    """Cloth from rows of points (all the same length), its UVs measured along the cloth."""
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    grid = [[bm.verts.new(p) for p in row] for row in rows]
    count = len(rows[0])
    across = [0.0]
    for a, b in zip(rows[len(rows) // 2], rows[len(rows) // 2][1:]):
        across.append(across[-1] + (Vector(b) - Vector(a)).length)
    across.append(across[-1] + across[1])
    down = [0.0]
    for r0, r1 in zip(rows, rows[1:]):
        down.append(down[-1] + (Vector(r1[count // 2]) - Vector(r0[count // 2])).length)
    for i in range(len(rows) - 1):
        for j in range(count if closed else count - 1):
            k = (j + 1) % count
            face = bm.faces.new((grid[i][j], grid[i][k], grid[i + 1][k], grid[i + 1][j]))
            for loop, (c, r) in zip(face.loops, ((j, i), (j + 1, i), (j + 1, i + 1), (j, i + 1))):
                loop[uv].uv = (across[c] / tile, down[r] / tile)
    return _finish(name, bm, material, tint)


# --- Cloth ------------------------------------------------------------------------------------------

def drape(cloth, pinned, solids=(), frames=45, slack=0.05, stiffness=12.0, pressure=0.0, self_collide=False, mass=0.35):
    """Lets the sheet fall: the vertices pinned(index, position) is true for hold still; slack is how
    much more cloth there is than its shape needs; pressure stuffs a closed one; mass is a vertex's (kg);
    solids and the ground stop it."""
    group = cloth.vertex_groups.new(name="pin")
    held = [v.index for v in cloth.data.vertices if pinned(v.index, cloth.matrix_world @ v.co)]
    group.add(held, 1.0, 'REPLACE')
    modifier = cloth.modifiers.new("Cloth", 'CLOTH')
    settings = modifier.settings
    settings.quality = 6
    settings.mass = mass
    settings.tension_stiffness = settings.compression_stiffness = stiffness
    settings.shear_stiffness = stiffness * 0.5
    settings.bending_stiffness = 0.6
    settings.air_damping = 2.0
    settings.vertex_group_mass = "pin"
    settings.shrink_min = -slack
    if pressure > 0.0:
        settings.use_pressure = True
        settings.uniform_pressure_force = pressure
    modifier.collision_settings.use_self_collision = self_collide
    modifier.collision_settings.distance_min = 0.012
    modifier.collision_settings.collision_quality = 3
    bpy.ops.mesh.primitive_plane_add(size=30.0)
    ground = bpy.context.object
    for solid in [ground] + list(solids):
        solid.modifiers.new("Collision", 'COLLISION')
        solid.collision.thickness_outer = 0.012
    scene = bpy.context.scene
    modifier.point_cache.frame_end = frames
    for frame in range(1, frames + 1):
        scene.frame_set(frame)
    fallen = bpy.data.meshes.new_from_object(cloth.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    cloth.modifiers.clear()
    cloth.vertex_groups.clear()
    cloth.data = fallen
    scene.frame_set(1)
    for solid in solids:
        solid.modifiers.clear()
    bpy.data.objects.remove(ground)
    return cloth


# --- Color --------------------------------------------------------------------------------------------

def _corners(obj):
    mesh = obj.data
    count = len(mesh.loops)
    points = np.empty(len(mesh.vertices) * 3, dtype=np.float32)
    mesh.vertices.foreach_get("co", points)
    points = points.reshape(-1, 3)
    world = np.array(obj.matrix_world)
    points = points @ world[:3, :3].T + world[:3, 3]
    index = np.empty(count, dtype=np.int32)
    mesh.loops.foreach_get("vertex_index", index)
    colors = np.empty(count * 4, dtype=np.float32)
    mesh.color_attributes["Color"].data.foreach_get("color", colors)
    return points, index, colors.reshape(-1, 4)


def tint_where(obj, amount, color, multiply=True):
    """Blends color into the vertex colors by amount(world position) (0..1)."""
    points, index, colors = _corners(obj)
    share = np.array([amount(Vector(p)) for p in points], dtype=np.float32)[index][:, None]
    target = colors[:, :3] * np.array(color) if multiply else np.array(color)
    colors[:, :3] = colors[:, :3] * (1.0 - share) + target * share
    obj.data.color_attributes["Color"].data.foreach_set("color", colors.ravel())


def weather(obj, mud=0.45, stains=0.35, scale=1.3):
    """Mud climbing from the ground and broad stains."""
    seed = Vector((rng.uniform(0, 50), rng.uniform(0, 50), rng.uniform(0, 50)))
    tint_where(obj, lambda p: stains * max(0.0, min(1.0, noise.fractal(p * scale + seed, 1.0, 2.0, 4) * 1.3 + 0.35)), (0.5, 0.44, 0.37))
    if mud > 0.0:
        tint_where(obj, lambda p: 0.85 * max(0.0, 1.0 - max(p.z, 0.0) / (mud * (1.0 + 0.6 * noise.noise(p * 2.7 + seed)))) ** 1.2, MUD,
                   multiply=False)


def join(parts, name):
    bpy.ops.object.select_all(action='DESELECT')
    for part in parts:
        part.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.make_single_user(object=True, obdata=True)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    if len(parts) > 1:
        bpy.ops.object.join()
    obj = bpy.context.view_layer.objects.active
    obj.name = obj.data.name = name
    return obj


def _yard(level, hole):
    """The ground a piece stands on while its shade is baked, open over a hole (half x, half y)."""
    if hole is None:
        bpy.ops.mesh.primitive_plane_add(size=30.0, location=(0.0, 0.0, level))
        return bpy.context.object
    xs, ys = (-15.0, -hole[0], hole[0], 15.0), (-15.0, -hole[1], hole[1], 15.0)
    points = [(x, y, level) for y in ys for x in xs]
    mesh = bpy.data.meshes.new("yard")
    mesh.from_pydata(points, [], [(j * 4 + i, j * 4 + i + 1, j * 4 + i + 5, j * 4 + i + 4) for j in range(3) for i in range(3) if (i, j) != (1, 1)])
    ground = bpy.data.objects.new("yard", mesh)
    bpy.context.scene.collection.objects.link(ground)
    return ground


def shade(obj, strength=0.85, level=0.0, hole=None):
    """Bakes the ambient occlusion of the piece standing on the ground into its vertex colors. The ground
    lies at level, below the edges of a piece that has earth of its own."""
    scene = bpy.context.scene
    mesh = obj.data
    painted = np.empty(len(mesh.loops) * 4, dtype=np.float32)
    mesh.color_attributes["Color"].data.foreach_get("color", painted)
    occlusion = mesh.color_attributes.new("Occlusion", 'FLOAT_COLOR', 'CORNER')
    mesh.color_attributes.active_color = occlusion
    ground = _yard(level, hole)
    scene.render.engine = 'CYCLES'
    scene.cycles.samples = 48
    if scene.world is None:
        scene.world = bpy.data.worlds.new("world")
    scene.world.light_settings.distance = 1.2
    bpy.ops.object.select_all(action='DESELECT')
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.bake(type='AO', target='VERTEX_COLORS')
    bpy.data.objects.remove(ground)
    baked = np.empty(len(mesh.loops) * 4, dtype=np.float32)
    mesh.color_attributes["Occlusion"].data.foreach_get("color", baked)
    depth = np.clip(baked.reshape(-1, 4)[:, 0], 0.0, 1.0)
    # Heaped earth has none where it meets the ground, or its outline would show there.
    corner = np.empty(len(mesh.loops), dtype=np.int32)
    mesh.loops.foreach_get("vertex_index", corner)
    heights = np.array([v.co.z for v in mesh.vertices], dtype=np.float32)[corner]
    earthen = np.repeat([mesh.materials[p.material_index].name == "earth" for p in mesh.polygons], [p.loop_total for p in mesh.polygons])
    light = 1.0 - strength * (1.0 - depth) * np.where(earthen, np.clip(heights / 0.09, 0.0, 1.0), 1.0)
    painted = painted.reshape(-1, 4)
    painted[:, :3] *= light[:, None]
    mesh.color_attributes.remove(mesh.color_attributes["Occlusion"])
    colors = mesh.color_attributes["Color"]
    colors.data.foreach_set("color", painted.ravel())
    mesh.color_attributes.active_color = colors
    return obj


# --- Small things -------------------------------------------------------------------------------------

def rope(a, b, sag=0.04, radius=0.011, steps=8):
    a, b = Vector(a), Vector(b)
    points = [a.lerp(b, k / steps) - Vector((0.0, 0.0, sag * math.sin(math.pi * k / steps))) for k in range(steps + 1)]
    return pole(points, radius, "rope", 5, knots=0.12)


def peg(at, lean):
    at = Vector(at)
    return pole([at + Vector(lean) * 0.22 + Vector((0.0, 0.0, 0.17)), at - Vector((0.0, 0.0, 0.06))], [0.022, 0.012], "timber", 6)


# How a sack fills out: the slack in its cloth, its stiffness, and the pressure of the grain in it, a
# vertex's mass.
SACK = (0.03, 12.0, 8.0, 0.2)


def sack(at, size, yaw, lean=0.0, tint=(0.44, 0.37, 0.29), on=()):
    """A stuffed sack let fall at a spot, on its side (lean about 1.4) or its bottom, slumping over the
    ground and whatever it lands on; its mouth is gathered and tied with a cord."""
    cuts = 11
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.subdivide_edges(bm, edges=bm.edges, cuts=cuts, use_grid_fill=True)
    uv = bm.loops.layers.uv.new("UVMap")
    for face in bm.faces:
        n = face.normal
        axis = max(range(3), key=lambda k: abs(n[k]))
        a, b = [k for k in range(3) if k != axis]
        for loop in face.loops:
            loop[uv].uv = (loop.vert.co[a] * 1.1 + axis * 0.37, loop.vert.co[b] * 1.1)
    # The ring of vertices the cord draws in, two rows under the mouth.
    tied = 0.5 - 2.0 / (cuts + 1)
    neck = [v.index for v in bm.verts if abs(v.co.z - tied) < 1e-4 and max(abs(v.co.x), abs(v.co.y)) > 0.499]
    folds = rng.uniform(0.0, math.tau)
    for v in bm.verts:
        x, y, z = v.co
        # Sewn flat along the bottom, drawn in at the neck and open again above it, its folds running down.
        flat = 1.0 - (2.0 * max(-z, 0.0)) ** 3 * 0.8
        close = max(0.0, 1.0 - abs(z - tied) / (0.3 if z < tied else 0.2)) ** 1.4
        around = math.atan2(y, x)
        ruck = 1.0 + 0.16 * math.sin(around * 7.0 + folds) * max(0.0, z + 0.15) * 2.0
        narrow = (1.0 - 0.74 * close) * ruck
        v.co = Vector((x * 1.25 * narrow, y * 0.95 * flat * narrow, z * 1.9))
    obj = _finish("sack", bm, "sack", tint)
    lift = size * (0.55 if lean > 0.8 else 1.0)
    obj.matrix_world = Matrix.Translation(Vector(at) + Vector((0.0, 0.0, lift + 0.03))) @ Matrix.Rotation(yaw, 4, 'Z') @ Matrix.Rotation(lean, 4, 'X') @ Matrix.Diagonal((size, size, size, 1.0))
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.select_all(action='DESELECT')
    obj.select_set(True)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    drape(obj, lambda index, p: False, on, frames=42, slack=SACK[0], stiffness=SACK[1], pressure=SACK[2], self_collide=False, mass=SACK[3])
    weather(obj, 0.16, 0.8, 4.0)
    ring = [obj.data.vertices[k].co.copy() for k in neck]
    middle = sum(ring, Vector()) / len(ring)
    along = np.linalg.svd(np.array([p - middle for p in ring]))[2]
    ring.sort(key=lambda p: math.atan2((p - middle).dot(Vector(along[1])), (p - middle).dot(Vector(along[0]))))
    cord = pole([middle + (p - middle) * 1.08 for p in ring[::2]] + [middle + (ring[0] - middle) * 1.08], [size * 0.035] * (len(ring[::2]) + 1), "rope", 5)
    return join([obj, cord], "sack")


def wheel(at, radius, axis_yaw=0.0, tilt=0.0, spokes=10, missing=0, flat=False):
    """A spoked wheel with an iron tyre; its axle along local Y."""
    parts = []
    turn = Matrix.Translation(Vector(at)) @ (Matrix.Rotation(tilt, 4, 'X') if flat else
           Matrix.Rotation(axis_yaw, 4, 'Z') @ Matrix.Rotation(math.pi * 0.5 + tilt, 4, 'X'))
    rim, wide = 0.055, 0.05
    felloe = lathe([(radius - rim, -wide / 2), (radius, -wide / 2), (radius, wide / 2), (radius - rim, wide / 2), (radius - rim, -wide / 2)],
                   (0, 0, 0), "timber_ring", 28, scale_uv=0.5, tint=(0.85, 0.8, 0.74))
    tyre = lathe([(radius, -wide * 0.55), (radius + 0.014, -wide * 0.55), (radius + 0.014, wide * 0.55), (radius, wide * 0.55)], (0, 0, 0), "iron", 28)
    hub = lathe([(0.0, -0.11), (0.05, -0.11), (0.075, -0.05), (0.075, 0.05), (0.05, 0.11), (0.0, 0.11)], (0, 0, 0), "timber_ring", 12, scale_uv=0.5)
    parts += [felloe, tyre, hub]
    gone = set(rng.sample(range(spokes), missing))
    for k in range(spokes):
        if k in gone:
            continue
        a = math.tau * k / spokes
        d = Vector((math.cos(a), math.sin(a), 0.0))
        parts.append(pole([d * 0.06, d * (radius - rim * 0.6)], [0.024, 0.018], "timber", 6))
    for part in parts:
        part.matrix_world = turn @ part.matrix_world
    return parts


# --- Pieces ---------------------------------------------------------------------------------------------

def tent(torn=False):
    """A soldier's tent: canvas over a ridge pole, pegged down along both sides, its front open with the
    flaps hanging, guy ropes front and back."""
    length, half, height = 3.0, 1.35, 1.85
    parts = []
    for end in (-1, 1):
        x = end * (length * 0.5 + 0.04)
        parts.append(pole([(x, rng.uniform(-0.04, 0.04), 0.0), (x + end * 0.03, 0.0, height + 0.24)], [0.045, 0.036]))
        out = (x + end * 1.0, rng.uniform(-0.15, 0.15), 0.0)
        parts += [rope((x, 0.0, height + 0.04), Vector(out) + Vector((0.0, 0.0, 0.1))), peg(out, (end * 0.6, 0.0, 0.0))]
    ridge = pole([(-length * 0.5 - 0.1, 0.0, height), (length * 0.5 + 0.1, 0.0, height - 0.02)], [0.04, 0.04])
    parts.append(ridge)
    columns, slope = 40, 18
    rows = []
    for i in range(columns + 1):
        x = -length * 0.5 + length * i / columns
        row = []
        for j in range(-slope, slope + 1):
            t = abs(j) / slope
            row.append(Vector((x, math.copysign(half * t, j) if j else 0.0, 0.045 + (height + 0.0) * (1.0 - t) + 0.01)))
        rows.append(row)
    count = 2 * slope + 1
    canvas = sheet(rows)
    pegs = {0, 8, 16, 24, 32, 40}

    def held(index, _p):
        i, j = divmod(index, count)
        edge = j in (0, count - 1)
        return j == slope or (edge and i in pegs)
    drape(canvas, held, frames=36, slack=0.055)
    weather(canvas, 0.55, 0.4)
    parts.append(canvas)
    for i in sorted(pegs):
        for side in (-1, 1):
            x = -length * 0.5 + length * i / columns
            parts.append(peg((x, side * (half + 0.05), 0.0), (0.0, side * 0.5, 0.0)))
    # The back wall: a sheet between the slopes.
    back = -length * 0.5 + 0.06
    wall = []
    for i in range(15):
        z = 0.03 + (height - 0.1) * i / 14
        w = half * (1.0 - i / 14) * 0.97
        wall.append([Vector((back, -w + 2 * w * j / 16, z)) for j in range(17)])
    end_wall = sheet(wall)
    drape(end_wall, lambda index, p: index % 17 in (0, 16) or index // 17 in (0, 14), frames=26, slack=0.04)
    weather(end_wall, 0.6, 0.45)
    parts.append(end_wall)
    # The front flaps: gathered to each side, falling in folds.
    front = length * 0.5 - 0.02
    for side in (-1, 1):
        flap = []
        for i in range(13):
            t = i / 12
            z = height * (1.0 - t) * 0.93 + 0.05
            edge = side * half * min(1.0, t * 1.02)
            wide = 0.12 + 0.36 * t
            flap.append([Vector((front + 0.03 * math.sin(j * 1.9) * (0.4 + t), edge - side * wide * j / 10, z)) for j in range(11)])
        curtain = sheet(flap)
        weather(curtain, 0.6, 0.4)
        parts.append(curtain)
    # Straw and a bedroll inside, seen through the opening.
    parts += bedroll_parts((0.55, 0.35, 0.0), 0.1)
    if torn:
        tear(canvas, [((0.4, -0.75, 0.9), 0.34), ((-0.7, 0.6, 1.1), 0.22)])
    return parts


def tear(canvas, holes):
    """Ragged holes in a sheet, cut out of a finer mesh around each, longer along the cloth's fall."""
    seed = Vector((3.1, 7.7, 1.3))

    def inside(p, grow=1.0):
        return any((Vector((p.x, p.y, p.z)) - Vector(at)).length < radius * grow * (0.75 + 1.1 * abs(noise.fractal(p * 4.0 + seed, 1.0, 2.0, 3)))
                   for at, radius in holes)
    bm = bmesh.new()
    bm.from_mesh(canvas.data)
    for _level in range(2):
        near = [f for f in bm.faces if any((f.calc_center_median() - Vector(at)).length < radius * 2.0 for at, radius in holes)]
        bmesh.ops.subdivide_edges(bm, edges=list({e for f in near for e in f.edges}), cuts=1, use_grid_fill=True)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if inside(f.calc_center_median())], context='FACES')
    bm.to_mesh(canvas.data)
    bm.free()
    tint_where(canvas, lambda p: 0.7 if inside(p, 1.25) else 0.0, (0.45, 0.4, 0.35))


def tent_fallen():
    """A tent brought down: its canvas lying over the poles and whatever stood inside."""
    solids = [board((-0.9, -0.3, 0.16), (-0.35, -0.3, 0.16), 0.5, 0.32), board((0.5, 0.3, 0.12), (1.0, 0.45, 0.12), 0.4, 0.24)]
    fallen = pole([(-1.6, 0.25, 0.05), (1.35, -0.2, 0.62)], [0.045, 0.04])
    cross = pole([(1.3, -0.9, 0.05), (1.35, 0.5, 0.72)], [0.04, 0.035])
    count = 44
    rows = [[Vector((-1.7 + 3.4 * i / count, -1.55 + 3.1 * j / count, 0.95 + 0.05 * math.sin(i * 0.6) * math.cos(j * 0.5)))
             for j in range(count + 1)] for i in range(count + 1)]
    canvas = sheet(rows)
    drape(canvas, lambda index, p: False, solids + [fallen, cross], frames=55, slack=0.0, stiffness=8.0)
    weather(canvas, 0.3, 0.7)
    tear(canvas, [((0.2, 0.9, 0.1), 0.3), ((1.2, -0.2, 0.55), 0.2)])
    for solid in solids:
        bpy.data.objects.remove(solid)
    return [canvas, fallen, cross, pole([(1.9, 0.9, 0.04), (0.7, 1.5, 0.04)], [0.04, 0.036]), peg((-1.8, 1.4, 0.0), (0.3, 0.5, 0.0))]


def pavilion():
    """An officer's round pavilion: a peaked roof in faded red and ivory sagging between eight poles,
    a scalloped valance, its wall open on one side."""
    corners, per = 8, 6
    around = corners * per
    radius, eave, peak = 1.85, 1.75, 3.15
    parts = [pole([(0.0, 0.0, 0.0), (0.0, 0.0, peak + 0.35)], [0.06, 0.045])]

    def rim(j, r):
        # Straight between the poles, like the canvas pulled from one to the next.
        a = math.tau * j / around
        near = math.tau / corners * (math.floor(j / per) + 0.5)
        return r * math.cos(math.pi / corners) / math.cos(a - near), a
    rows = []
    for i in range(15):
        t = i / 14
        row = []
        for j in range(around):
            r, a = rim(j, 0.05 + (radius - 0.05) * t)
            row.append(Vector((math.cos(a) * r, math.sin(a) * r, peak + (eave - peak) * t ** 0.85)))
        rows.append(row)
    roof = sheet(rows, closed=True)
    drape(roof, lambda index, p: index < around or (index // around == 14 and index % around % per == 0), frames=36, slack=0.035)
    sector = math.tau / corners
    stripe = lambda p: 1.0 if int(((math.atan2(p.y, p.x) + math.tau) % math.tau) / sector) % 2 == 0 else 0.0
    tint_where(roof, stripe, RED, multiply=False)
    weather(roof, 0.0, 0.5)
    parts.append(roof)
    bottom = [(roof.matrix_world @ roof.data.vertices[14 * around + j].co) for j in range(around)]
    # The valance: scallops hanging from the eave.
    rows = []
    for i in range(4):
        row = []
        for j in range(around):
            drop = 0.12 + 0.13 * abs(math.sin(math.pi * j / per * 1.5))
            p = bottom[j] * 1.012
            row.append(Vector((p.x, p.y, bottom[j].z - drop * i / 3)))
        rows.append(row)
    valance = sheet(rows, closed=True)
    tint_where(valance, lambda p: 1.0 - stripe(p), RED, multiply=False)
    weather(valance, 0.0, 0.4)
    parts.append(valance)
    # The wall, left open over one sector and a half.
    open_from, open_to = 0, int(per * 1.4)
    keep = list(range(open_to, around + open_from + 1))
    rows = []
    for i in range(12):
        t = i / 11
        row = []
        for j in keep:
            r, a = rim(j % around, radius * (0.985 + 0.05 * t))
            fold = 0.018 * math.sin(j * 2.1) * t
            row.append(Vector((math.cos(a) * (r + fold), math.sin(a) * (r + fold), bottom[j % around].z * (1.0 - t) + 0.02)))
        rows.append(row)
    wall = sheet(rows)
    n = len(keep)
    drape(wall, lambda index, p: index < n or (index // n == 11 and (index % n) % 3 == 0), frames=22, slack=0.02)
    tint_where(wall, lambda p: 1.0 - stripe(p), RED, multiply=False)
    weather(wall, 0.6, 0.4)
    parts.append(wall)
    for k in range(corners):
        a = math.tau * k / corners
        d = Vector((math.cos(a), math.sin(a), 0.0))
        parts.append(pole([d * (radius - 0.04), d * (radius - 0.04) + Vector((0.0, 0.0, eave))], [0.032, 0.03]))
        parts += [rope(d * radius + Vector((0.0, 0.0, eave)), d * (radius + 0.95) + Vector((0.0, 0.0, 0.1))), peg(d * (radius + 0.95), d * 0.5)]
    parts.append(lathe([(0.0, 0.0), (0.06, 0.02), (0.075, 0.08), (0.03, 0.14), (0.012, 0.3), (0.0, 0.32)], (0.0, 0.0, peak + 0.3), "iron", 10))
    return parts


def wagon(broken=False):
    """A supply wagon: planked bed, boarded sides on stakes, spoked wheels with iron tyres; broken, a
    wheel off and its bed down on one corner."""
    length, wide, bed = 2.5, 1.15, 0.74
    body, parts = [], []
    planks = 6
    for k in range(planks):
        y = -wide * 0.5 + wide * (k + 0.5) / planks
        if broken and k == 3:
            body.append(board((-length * 0.5, y, bed), (-0.1, y + 0.02, bed - 0.02), wide / planks * 0.94, 0.035))
            continue
        body.append(board((-length * 0.5 + rng.uniform(-0.03, 0.03), y, bed), (length * 0.5 + rng.uniform(-0.03, 0.03), y, bed), wide / planks * 0.94, 0.035))
    for x in (-0.85, 0.0, 0.85):
        body.append(board((x, -wide * 0.55, bed - 0.05), (x, wide * 0.55, bed - 0.05), 0.09, 0.07, "timber"))
    for side in (-1, 1):
        y = side * (wide * 0.5 + 0.02)
        for x in (-1.1, -0.35, 0.4, 1.1):
            body.append(board((x, y + side * 0.03, bed - 0.12), (x + 0.01, y + side * 0.1, bed + 0.46), 0.06, 0.045, "timber"))
        for level in (0.12, 0.31):
            if broken and side > 0 and level > 0.2:
                continue
            body.append(board((-length * 0.5, y + side * level * 0.12, bed + level), (length * 0.5, y + side * level * 0.12, bed + level), 0.16, 0.026, roll=math.pi * 0.5 - side * 0.12))
    body.append(board((-length * 0.5 + 0.02, -wide * 0.5, bed + 0.2), (-length * 0.5 + 0.02, wide * 0.5, bed + 0.2), 0.3, 0.026, roll=math.pi * 0.5))
    axles = (-0.78, 0.8)
    for x in axles:
        body.append(board((x, -wide * 0.5 - 0.18, 0.5), (x, wide * 0.5 + 0.18, 0.5), 0.1, 0.1, "timber"))
        body.append(board((x, -0.35, 0.6), (x, 0.35, 0.6), 0.12, 0.16, "timber"))
    for side in (-0.28, 0.28):
        parts.append(pole([(length * 0.5 - 0.25, side, 0.52), (length * 0.5 + 0.7, side * 1.05, 0.24), (length * 0.5 + 1.5, side * 1.1, 0.05)], [0.045, 0.04, 0.032]))
    for x, radius in zip(axles, (0.52, 0.46)):
        for side in (-1, 1):
            if broken and x > 0 and side > 0:
                continue
            body += wheel((x, side * (wide * 0.5 + 0.13), 0.5 if x < 0 else 0.46), radius, tilt=side * 0.03, missing=1 if broken else 0)
    if broken:
        tilt = Matrix.Translation((-0.8, -0.7, 0.0)) @ Matrix.Rotation(-0.24, 4, 'X') @ Matrix.Rotation(0.12, 4, 'Y') @ Matrix.Translation((0.8, 0.7, 0.0))
        for part in body:
            part.matrix_world = tilt @ part.matrix_world
        parts += wheel((1.35, 1.35, 0.06), 0.46, tilt=0.07, missing=2, flat=True)
        parts.append(board((-0.2, 1.25, 0.03), (0.9, 1.0, 0.05), 0.17, 0.03))
        parts += [sack((0.1, 1.15, 0.0), 0.3, 0.7, 1.45), sack((-0.65, 1.3, 0.0), 0.3, 2.2, 1.5)]
    else:
        load = [board((-length * 0.5, 0.0, bed), (length * 0.5, 0.0, bed), wide, 0.03)]
        for at, size, yaw, lean in (((-0.88, 0.27, bed), 0.29, 1.5, 1.45), ((-0.86, -0.28, bed), 0.29, 1.65, 1.5), ((-0.7, 0.0, bed + 0.42), 0.28, 1.25, 1.45)):
            load.append(sack(at, size, yaw, lean, on=load))
        body += load[1:]
        bpy.data.objects.remove(load[0])
        cover = [[Vector((0.1 + 1.05 * i / 16, -0.62 + 1.24 * j / 18, bed + 0.75)) for j in range(19)] for i in range(17)]
        load = [board((0.2, -0.15, bed + 0.22), (0.75, -0.15, bed + 0.22), 0.5, 0.4), board((0.7, 0.22, bed + 0.16), (1.1, 0.22, bed + 0.16), 0.42, 0.28)]
        sides = [part for part in body if part.name.startswith("board")]
        tarp = sheet(cover, tint=(0.62, 0.56, 0.44))
        drape(tarp, lambda index, p: False, load + sides, frames=48, slack=0.0, stiffness=6.0)
        weather(tarp, 0.0, 0.6)
        for piece in load:
            bpy.data.objects.remove(piece)
        parts.append(tarp)
    return body + parts


def barricade():
    """Two metres of crossed, sharpened stakes bound to a log."""
    parts = [pole([(-1.05, 0.0, 0.52), (1.05, 0.02, 0.5)], [0.1, 0.085], sides=10)]
    for k in range(6):
        x = -0.88 + 1.76 * k / 5 + rng.uniform(-0.04, 0.04)
        for side in (-1, 1):
            reach = rng.uniform(0.95, 1.1)
            low = Vector((x - 0.04 * side, side * 0.62, -0.08))
            high = Vector((x + 0.03 * side + rng.uniform(-0.05, 0.05), -side * 0.68 * reach, 1.18 * reach))
            parts.append(pole([low, high], [0.05, 0.042], sides=7, tip=0.24))
        parts.append(lathe([(0.115, -0.05), (0.125, -0.02), (0.125, 0.02), (0.115, 0.05)], (x, 0.0, 0.51), "rope", 12,
                           turn=Matrix.Rotation(math.pi * 0.5, 3, 'Y'), scale_uv=4.0))
    return parts


def weapon_rack():
    """A rack of spears."""
    parts = []
    for end in (-1, 1):
        x = end * 0.85
        parts += [board((x, -0.34, 0.0), (x, 0.03, 1.2), 0.08, 0.06, "timber"), board((x, 0.34, 0.0), (x, -0.03, 1.2), 0.08, 0.06, "timber")]
    parts += [board((-1.0, 0.0, 1.13), (1.0, 0.0, 1.13), 0.09, 0.07, "timber"), board((-0.95, -0.2, 0.4), (0.95, -0.2, 0.4), 0.09, 0.05, "timber")]
    for k in range(5):
        if k == 3:
            continue
        x = -0.66 + 0.33 * k + rng.uniform(-0.04, 0.04)
        foot, head = Vector((x, -0.46, 0.0)), Vector((x + rng.uniform(-0.06, 0.06), 0.12, 2.0))
        parts.append(pole([foot, head], [0.019, 0.016], sides=6))
        along = (head - foot).normalized()
        parts.append(lathe([(0.02, 0.0), (0.019, 0.08), (0.045, 0.13), (0.03, 0.24), (0.0, 0.36)], head, "iron", 4,
                           turn=Vector((0.0, 0.0, 1.0)).rotation_difference(along).to_matrix() @ Matrix.Diagonal((1.0, 0.35, 1.0))))
    return parts


def bedroll_parts(at, yaw):
    """A straw pad with a rumpled blanket thrown over it, turned back at the top."""
    turn = Matrix.Translation(Vector(at)) @ Matrix.Rotation(yaw, 4, 'Z')
    seed = Vector((rng.uniform(0, 60), rng.uniform(0, 60), 0.0))

    def pad(x, y):
        return 0.15 * max(0.0, 1.0 - (abs(x) / 0.95) ** 6) ** 0.5 * max(0.0, 1.0 - (abs(y) / 0.4) ** 4) ** 0.5
    straw = sheet([[turn @ Vector((-0.95 + 1.9 * i / 24, -0.4 + 0.8 * j / 14, pad(-0.95 + 1.9 * i / 24, -0.4 + 0.8 * j / 14)
                                   + 0.012 * noise.noise(Vector((i * 0.9, j * 0.9, 3.0))))) for j in range(15)] for i in range(25)],
                  0.5, "pad", "sack", (0.6, 0.45, 0.22))
    rows = []
    for i in range(37):
        row = []
        for j in range(31):
            q = Vector((-0.4 + 1.42 * i / 36, (-0.56 + 1.12 * j / 30) * (1.0 - 0.1 * i / 36), 0.0))
            fold = 0.075 * abs(noise.noise(Vector((q.x * 2.2 + q.y * 1.5, q.y * 4.5 - q.x, 0.0)) + seed)) + 0.02 * noise.noise(q * 11.0 + seed)
            back = 0.05 * max(0.0, 1.0 - abs(q.x + 0.33) / 0.09)
            row.append(turn @ Vector((q.x, q.y, 0.014 + pad(q.x, q.y) + fold + back)))
        rows.append(row)
    blanket = sheet(rows, 0.5, "blanket", "sack", rng.choice([(0.4, 0.09, 0.06), (0.22, 0.25, 0.2), (0.42, 0.31, 0.19)]))
    inverse = turn.inverted()
    tint_where(blanket, lambda p: 0.8 if (inverse @ p).x < -0.26 else 0.0, (1.9, 1.9, 1.7))
    weather(blanket, 0.05, 0.5, 3.0)
    return [straw, blanket]


def bedroll():
    return bedroll_parts((0.0, 0.0, 0.0), 0.0) + [sack((-0.72, 0.0, 0.08), 0.21, math.pi * 0.5, math.pi * 0.5, (0.6, 0.52, 0.4))]


def sacks():
    """A heap of full sacks, each fallen on the ones before it."""
    heap = []
    for at, size, yaw, lean in (((-0.06, -0.06, 0.0), 0.36, 0.1, 1.45), ((0.68, 0.06, 0.0), 0.34, 1.0, 1.5), ((0.3, 0.84, 0.0), 0.35, 2.7, 1.45),
                                ((0.3, 0.3, 0.5), 0.34, -1.1, 1.4), ((-0.72, 0.42, 0.0), 0.33, 0.5, 0.15)):
        heap.append(sack(at, size, yaw, lean, on=heap))
    return heap


def tripod():
    """A pot hung over the fire from three poles."""
    top = Vector((0.0, 0.0, 1.75))
    parts = []
    for k in range(3):
        a = math.tau * k / 3 + 0.4
        d = Vector((math.cos(a), math.sin(a), 0.0))
        parts.append(pole([d * 0.95, top + d * -0.12 + Vector((0.0, 0.0, 0.22))], [0.036, 0.026], sides=7))
    parts.append(lathe([(0.05, -0.07), (0.075, -0.03), (0.075, 0.04), (0.05, 0.08)], top, "rope", 10, scale_uv=4.0))
    for k in range(7):
        ring = lathe([(0.016, -0.006), (0.026, 0.0), (0.016, 0.006)], (0.0, 0.0, 1.66 - k * 0.055), "iron", 8,
                     turn=Matrix.Rotation(math.pi * 0.5, 3, 'X') @ Matrix.Rotation(k * math.pi * 0.5, 3, 'Y'))
        parts.append(ring)
    pot = [(0.0, 0.0), (0.14, 0.015), (0.23, 0.08), (0.27, 0.18), (0.25, 0.28), (0.215, 0.32), (0.235, 0.35), (0.215, 0.35), (0.2, 0.31), (0.235, 0.2), (0.0, 0.17)]
    parts.append(lathe(pot, (0.0, 0.0, 0.86), "iron", 20, (0.4, 0.38, 0.37)))
    handle = [Vector((math.cos(t) * 0.235, 0.0, 1.2 + math.sin(t) * 0.1)) for t in (math.pi * k / 8 for k in range(9))]
    parts.append(pole(handle, 0.012, "rope", 6, tint=(0.25, 0.24, 0.24)))
    return parts


def log_seat():
    """A length of trunk to sit on by the fire."""
    log = pole([(-0.75, 0.0, 0.19), (0.75, 0.04, 0.18)], [0.2, 0.18], sides=16, knots=0.1, tint=(0.42, 0.34, 0.27))
    seed = Vector((4.0, 2.0, 7.0))
    for v in log.data.vertices:
        ring = Vector((0.0, v.co.y - 0.02, v.co.z - 0.185))
        v.co += ring * (0.16 * noise.fractal(Vector((v.co.x * 2.5, v.co.y * 16.0, v.co.z * 16.0)) + seed, 1.0, 2.0, 3))
    tint_where(log, lambda p: 0.8 if abs(p.x) > 0.745 else 0.0, (1.7, 1.5, 1.2))
    return [log, pole([(-0.2, -0.17, 0.2), (-0.34, -0.36, 0.3)], [0.05, 0.03], sides=7)]


def banner():
    """An army's standard: a torn red cloth on a cross bar, sagging and pulled by the wind."""
    parts = [pole([(0.0, 0.0, 0.0), (0.03, 0.0, 3.3)], [0.042, 0.032]), pole([(-0.5, -0.05, 3.02), (0.52, -0.05, 3.06)], [0.022, 0.02], sides=6)]
    parts.append(lathe([(0.0, 0.0), (0.03, 0.02), (0.05, 0.12), (0.02, 0.2), (0.0, 0.34)], (0.03, 0.0, 3.28), "iron", 6))
    rows = [[Vector((-0.44 + 0.9 * j / 16, -0.075 - 0.02 * math.sin(j * 0.9), 3.03 - 1.55 * i / 26)) for j in range(17)] for i in range(27)]
    cloth = sheet(rows, 0.7, tint=RED)
    drape(cloth, lambda index, p: index < 17 and index % 4 == 0, [parts[0]], frames=34, slack=0.02, stiffness=6.0)
    # The device: a pale tower on the red.
    points = [Vector((-0.44 + 0.9 * (index % 17) / 16, 0.0, -1.55 * (index // 17) / 26)) for index in range(27 * 17)]
    lookup = {tuple(round(c, 4) for c in cloth.data.vertices[k].co): points[k] for k in range(len(points))}

    def device(p):
        q = lookup.get(tuple(round(c, 4) for c in p))
        if q is None:
            return 0.0
        x, z = abs(q.x), -q.z
        tower = x < 0.13 and 0.55 < z < 1.0
        crown = 0.4 < z < 0.56 and (x < 0.045 or 0.1 < x < 0.19)
        return 0.9 if tower or crown else 0.0
    tint_where(cloth, device, IVORY, multiply=False)
    weather(cloth, 0.0, 0.6, 2.2)
    bm = bmesh.new()
    bm.from_mesh(cloth.data)
    bm.verts.ensure_lookup_table()
    ragged = [f for f in bm.faces if points[min(v.index for v in f.verts)].z < -1.2 - 0.33 * abs(noise.noise(Vector((points[min(v.index for v in f.verts)].x * 6.0, 1.0, 0.0))))]
    bmesh.ops.delete(bm, geom=ragged, context='FACES')
    bm.to_mesh(cloth.data)
    bm.free()
    return parts + [cloth]


# --- What the battle left ------------------------------------------------------------------------------
# The dead are the scanned skeleton of bones.py (BodyParts3D, CC BY 4.0: credit it).

BONE = (0.47, 0.385, 0.27)
ARM = "humerus|radius|ulna|metacarpal|(finger|thumb)$|" + "|".join(B.CARPALS)
LEG = "femur|patella|tibia|fibula|talus|calcaneus|cuboid|cuneiform|metatarsal|Navicular|toe$"


def dye(obj, material, tint):
    """Gives a mesh that came from elsewhere its surface and its vertex colors."""
    mesh = obj.data
    mesh.materials.clear()
    mesh.materials.append(_material(material))
    colors = mesh.color_attributes.new("Color", 'FLOAT_COLOR', 'CORNER')
    values = np.ones(len(mesh.loops) * 4, dtype=np.float32)
    values.reshape(-1, 4)[:, :3] = tint
    colors.data.foreach_set("color", values)
    return obj


def age(obj, size=1.0):
    """Years in the open: bones browned and greyed in patches, nearly black where rot sat on them."""
    seed = Vector((rng.uniform(0, 50), rng.uniform(0, 50), rng.uniform(0, 50)))

    def patches(p, scale, bias):
        return max(0.0, min(1.0, noise.fractal(p * scale + seed, 1.0, 2.0, 5) * 1.7 + bias))
    tint_where(obj, lambda p: 0.75 * patches(p, 3.2 / size ** 0.6, 0.25), (0.5, 0.42, 0.33))
    tint_where(obj, lambda p: 0.8 * patches(p, 7.0 / size ** 0.6, -0.25), (0.36, 0.33, 0.28))


def _swing(group, pivot, angle):
    """Turns bones round an upright axis through pivot (the body lies on the ground)."""
    turn = Matrix.Translation(pivot) @ Matrix.Rotation(angle, 4, 'Z') @ Matrix.Translation(-pivot)
    for obj in group:
        obj.data.transform(turn)


def _top_of(obj):
    """The end of a limb bone nearer the head, of a body lying along +X."""
    points = [v.co for v in obj.data.vertices]
    reach = max(p.x for p in points)
    near = [p for p in points if p.x > reach - 0.03]
    return sum(near, Vector()) / len(near)


def body(detail, size=1.0, sunk=0.05):
    """A whole skeleton on its back, head toward +X: arms flung out, legs apart, half in the mud."""
    found = B.load(detail)
    points = np.concatenate([np.array([v.co for v in obj.data.vertices]) for obj in found.values()])
    middle = Vector(points.mean(axis=0))
    front = 1.0 if found["Body of sternum"].data.vertices[0].co.y > found["Sacrum"].data.vertices[0].co.y else -1.0
    # Up (z) runs along the ground, the chest (front) faces the sky.
    lay = Matrix(((0.0, 0.0, 1.0), (front, 0.0, 0.0), (0.0, front, 0.0))).to_4x4() @ Matrix.Translation(-middle)
    for obj in found.values():
        obj.data.transform(lay)
    for side, upper, lower, leg in (("right", 0.6, 0.9, 0.16), ("left", 1.25, -0.5, 0.3)):
        ours = {name: obj for name, obj in found.items() if side in name.lower()}
        arm = [obj for name, obj in ours.items() if re.search(ARM, name)]
        forearm = [obj for name, obj in ours.items() if re.search(ARM, name) and "humerus" not in name]
        shoulder, elbow = _top_of(ours[f"{side.capitalize()} humerus"]), _top_of(ours[f"{side.capitalize()} ulna"])
        out = 1.0 if shoulder.y > 0.0 else -1.0
        _swing(forearm, elbow, out * lower)
        _swing(arm, shoulder, out * upper)
        _swing([obj for name, obj in ours.items() if re.search(LEG, name)], _top_of(ours[f"{side.capitalize()} femur"]), out * leg)
    low = min(v.co.z for obj in found.values() for v in obj.data.vertices)
    for name, obj in found.items():
        loose = Matrix.Rotation(rng.uniform(-0.06, 0.06), 4, 'Z')
        obj.data.transform(Matrix.Scale(size, 4) @ Matrix.Translation(Vector((0.0, 0.0, -low - sunk))) @ loose)
    whole = [dye(obj, "bone", BONE) for obj in found.values()]
    for obj in whole:
        age(obj, size)
        weather(obj, 0.1 * size, 0.5, 3.0 / size)
    return whole


def remains(count):
    """A skull and loose bones, each lying flat where it fell."""
    found = B.load(0.3)
    kinds = [n for n in found if re.search("femur|tibia|humerus|radius|ulna|hip bone|clavicle|(third|fifth|sixth|eighth) rib$", n)]
    chosen = rng.sample(kinds, count)
    skull = [obj for name, obj in found.items() if re.search("|".join(B.SKULL + B.SKULL_SIDES) + "|upper .* tooth", name)]
    parts = [dye(obj, "bone", BONE) for obj in skull]
    skull = join(parts, "skull")
    keep = [skull] + [dye(found[name], "bone", BONE) for name in chosen]
    if rng.random() < 0.7:
        keep.append(dye(found["Mandible"], "bone", BONE))
    for obj in [o for o in bpy.context.scene.objects if o.type == 'MESH' and o not in keep]:
        bpy.data.objects.remove(obj)
    for k, obj in enumerate(keep):
        points = np.array([v.co for v in obj.data.vertices])
        center = points.mean(axis=0)
        axes = np.linalg.svd(points - center, full_matrices=False)[2]
        if np.linalg.det(axes) < 0.0:
            axes[2] *= -1.0
        flat = Matrix(axes.tolist()).to_4x4() @ Matrix.Translation(-Vector(center))
        away = 0.0 if k == 0 else rng.uniform(0.18, 0.55)
        angle = rng.uniform(0.0, math.tau)
        lean = Matrix.Rotation(rng.uniform(0.5, 1.2) if k == 0 else rng.uniform(-0.12, 0.12), 4, 'X')
        obj.data.transform(Matrix.Rotation(rng.uniform(0.0, math.tau), 4, 'Z') @ lean @ flat)
        low = min(v.co.z for v in obj.data.vertices)
        obj.data.transform(Matrix.Translation(Vector((math.cos(angle) * away, math.sin(angle) * away, -low - 0.012))))
        weather(obj, 0.07, 0.5, 5.0)
    return keep


def bar(a, b, width, thickness, material="iron", tint=(1.0, 1.0, 1.0), point=0.0):
    """A flat bar from a to b, tapering to a point over its last `point` metres."""
    a, b = Vector(a), Vector(b)
    length = (b - a).length
    frame = _frame((b - a).normalized())
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    rings = []
    for along, wide in ((0.0, 1.0), (max(length - point, 0.0) if point else length, 0.86 if point else 1.0)):
        rings.append([bm.verts.new(a + frame @ Vector((along, y * width * 0.5 * wide, z * thickness * 0.5)))
                      for y, z in ((-1.0, 0.0), (0.0, 1.0), (1.0, 0.0), (0.0, -1.0))] if point else
                     [bm.verts.new(a + frame @ Vector((along, y * width * 0.5, z * thickness * 0.5)))
                      for y, z in ((-1.0, -1.0), (-1.0, 1.0), (1.0, 1.0), (1.0, -1.0))])
    for j in range(4):
        k = (j + 1) % 4
        bm.faces.new((rings[0][j], rings[1][j], rings[1][k], rings[0][k]))
    bm.faces.new(rings[0][::-1] if point else rings[0])
    if point:
        tip = bm.verts.new(b)
        for j in range(4):
            bm.faces.new((rings[1][j], tip, rings[1][(j + 1) % 4]))
    else:
        bm.faces.new(rings[1][::-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    for face in bm.faces:
        for loop in face.loops:
            at = frame.transposed() @ (loop.vert.co - a)
            loop[uv].uv = (at.x * 2.0, (at.y + at.z) * 2.0)
    return _finish("bar", bm, material, tint, smooth=False)


def lost_shield():
    """A round shield of planks, iron-rimmed, one board broken out."""
    parts, radius = [], 0.42
    tilt = Matrix.Rotation(0.13, 3, 'X')
    for k in range(6):
        x = -radius + (k + 0.5) * radius / 3.0
        reach = math.sqrt(max(radius ** 2 - x ** 2, 0.02))
        start = -reach if k != 4 else reach * 0.15
        parts.append(board(tilt @ Vector((x, start, 0.075)), tilt @ Vector((x, reach, 0.075)), radius / 3.0 * 0.96, 0.016, "planks",
                           tint=(0.85, 0.3, 0.22) if k % 2 else (0.75, 0.68, 0.58)))
    parts.append(lathe([(0.0, 0.145), (0.05, 0.135), (0.085, 0.1), (0.105, 0.083), (0.105, 0.078)], (0.0, 0.0, 0.0), "iron", 14, turn=tilt))
    parts.append(lathe([(radius - 0.012, 0.066), (radius + 0.012, 0.066), (radius + 0.012, 0.088), (radius - 0.012, 0.088), (radius - 0.012, 0.066)],
                       (0.0, 0.0, 0.0), "iron", 26, turn=tilt))
    return parts


def lost_sword():
    """A notched sword dropped in the mud."""
    parts = [bar((0.0, 0.0, 0.024), (0.88, 0.0, 0.014), 0.056, 0.012, tint=(1.9, 1.95, 2.0), point=0.14),
             bar((0.0, -0.12, 0.024), (0.0, 0.12, 0.024), 0.028, 0.022, tint=(1.3, 1.3, 1.3)),
             pole([(-0.01, 0.0, 0.024), (-0.17, 0.0, 0.024)], [0.015, 0.014], "leather", 8)]
    parts.append(lathe([(0.0, -0.028), (0.024, -0.016), (0.028, 0.0), (0.024, 0.016), (0.0, 0.028)], (-0.19, 0.0, 0.026), "iron", 10, tint=(1.2, 1.2, 1.2)))
    return parts


def lost_spear():
    """A spear where it struck: its head in the ground, the shaft leaning."""
    foot, end = Vector((0.0, 0.0, 0.0)), Vector((0.62, 0.0, 1.72))
    along = (end - foot).normalized()
    return [pole([foot - along * 0.1, end], [0.018, 0.015], sides=6),
            lathe([(0.0, -0.2), (0.032, 0.02), (0.045, 0.1), (0.02, 0.16), (0.022, 0.26), (0.018, 0.27)], foot, "iron", 6, tint=(1.3, 1.3, 1.3),
                  turn=Vector((0.0, 0.0, 1.0)).rotation_difference(along).to_matrix())]


def arrows():
    """A volley's worth of arrows standing in the mud."""
    parts = []
    for k in range(7):
        foot = Vector((rng.uniform(-0.8, 0.8), rng.uniform(-0.6, 0.6), -0.05))
        lean = Vector((0.42 + rng.uniform(-0.14, 0.14), rng.uniform(-0.16, 0.16), 1.0)).normalized()
        end = foot + lean * rng.uniform(0.62, 0.72)
        parts.append(pole([foot, end], [0.0075, 0.0075], sides=4))
        for turn in (0.0, 2.1, 4.2):
            out = (Matrix.Rotation(turn, 3, lean) @ lean.orthogonal().normalized()) * 0.03
            parts.append(sheet([[end - lean * 0.17, end - lean * 0.17 + out * 0.4], [end - lean * 0.1, end - lean * 0.12 + out], [end, end - lean * 0.02 + out]],
                               0.5, "feather", "canvas", (0.75, 0.7, 0.62) if k % 3 else (0.5, 0.1, 0.08)))
    return parts


def wreck():
    """What's left of a siege engine: a wheel in the mud, a broken frame, splintered beams."""
    parts = wheel((-1.1, -0.35, 0.1), 0.95, 0.4, 0.06, 10, 3, flat=True)
    for a, b, wide in [((-0.3, 0.5, 0.12), (3.1, 0.75, 0.2), 0.24), ((0.9, -0.9, 0.1), (1.5, 1.7, 0.42), 0.2), ((1.9, -0.7, 0.1), (2.4, 1.6, 0.36), 0.2),
                       ((2.0, 0.6, 0.2), (2.9, 0.1, 1.5), 0.18), ((0.1, -1.0, 0.07), (2.2, -1.25, 0.08), 0.16)]:
        parts.append(board(a, b, wide, wide * 0.85, "timber", wear=0.02))
    for k in range(6):
        at = Vector((rng.uniform(-0.4, 3.0), rng.uniform(-1.6, 1.5), 0.05 + 0.03 * k))
        angle = rng.uniform(0.0, math.tau)
        reach = Vector((math.cos(angle), math.sin(angle), rng.uniform(-0.08, 0.1))) * rng.uniform(0.4, 0.8)
        parts.append(board(at - reach, at + reach, 0.17, 0.035, "planks"))
    for x in (1.15, 2.15):
        parts.append(bar((x - 0.12, 0.6, 0.31), (x + 0.12, 0.62, 0.32), 0.3, 0.02))
    return parts


PIECES = {
    "remains_body": lambda: body(0.35), "remains_a": lambda: remains(4), "remains_b": lambda: remains(7), "remains_c": lambda: remains(3),
    "giant_bones": lambda: body(1.0, 6.5, 0.06), "lost_shield": lost_shield, "lost_sword": lost_sword, "lost_spear": lost_spear,
    "arrows": arrows, "wreck": wreck,
    "tent": tent, "tent_torn": lambda: tent(True), "tent_fallen": tent_fallen, "pavilion": pavilion, "wagon": wagon,
    "wagon_broken": lambda: wagon(True), "barricade": barricade, "weapon_rack": weapon_rack, "bedroll": bedroll, "sacks": sacks,
    "tripod": tripod, "log_seat": log_seat, "banner": banner,
}


def build(name):
    """A fresh scene with the piece in it, joined, colored and shaded."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    rng.seed(name)
    parts = PIECES[name]()
    for part in parts:
        if part.data.materials and part.data.materials[0].name in ("planks", "timber", "timber_ring", "rope", "iron"):
            bpy.context.view_layer.update()
            weather(part, 0.22, 0.3, 2.0)
    obj = join(parts, name)
    # The wheels' rims take the timber too, their grain running round.
    for slot in obj.material_slots:
        if slot.material.name == "timber_ring":
            slot.material = _material("timber")
    shade(obj)
    print("PIECE %-13s %6d triangles  %.1f x %.1f x %.1f m" % (name, sum(len(p.vertices) - 2 for p in obj.data.polygons), *obj.dimensions))
    return obj


def save(piece, path):
    """Exports a piece: one object, or a list of them."""
    os.makedirs(os.path.dirname(path), exist_ok=True)
    bpy.ops.object.select_all(action='DESELECT')
    for obj in piece if isinstance(piece, list) else [piece]:
        obj.select_set(True)
    bpy.ops.export_scene.gltf(filepath=path, export_format='GLTF_SEPARATE', use_selection=True, export_apply=True, export_yup=True,
                              export_vertex_color='ACTIVE', export_active_vertex_color_when_no_material=True, export_animations=False)
    stamp(path)


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    names = [arg for arg in args if arg in PIECES] or list(PIECES)
    if "--export" in args:
        for name in names:
            save(build(name), EXPORT % name)


if __name__ == "__main__":
    main()
