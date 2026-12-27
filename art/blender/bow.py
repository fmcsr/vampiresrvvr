"""The bow and arrow of Piercing Arrow (models/hero/bow.gltf), called into the hero's left hand to shoot
once: a short recurved war bow of dark wood backed with horn, its grip bound in leather between steel
collars, with a line of runes down each limb that lights up (HeroBow dresses it in the game's shader and
draws the string). The bow is built the way the hand holds it: its grip at the origin, the limbs up and
down +Z, shooting toward +Y. Its shape key "Draw" bends the limbs as the string comes back. The arrow lies
along +Y with its nock at the origin.

blender --background --factory-startup --python art/blender/bow.py -- [--render <png>]
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import painted as P  # noqa: E402
from stamp import stamp  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
EXPORT = os.path.join(ROOT, "models", "hero", "bow.gltf")
# The line of the upper limb, (z, y) from the grip to its tip: at rest with the string on, and drawn.
REST = [(0.0, 0.006), (0.09, 0.016), (0.20, 0.006), (0.33, -0.042), (0.45, -0.108), (0.535, -0.150), (0.590, -0.150), (0.632, -0.118), (0.655, -0.075)]
DRAWN = [(0.0, 0.006), (0.09, 0.013), (0.196, -0.012), (0.312, -0.086), (0.402, -0.190), (0.455, -0.276), (0.490, -0.318), (0.535, -0.334), (0.575, -0.318)]
# Half width and half thickness along it.
SIZE = [(0.0155, 0.021), (0.0175, 0.018), (0.0235, 0.0125), (0.0235, 0.0105), (0.0205, 0.0092), (0.0170, 0.0085), (0.0130, 0.0090), (0.0095, 0.0095), (0.0035, 0.0050)]
STEPS = 34
ARROW = 0.80

COLORS = {"wood": (0.055, 0.030, 0.018), "horn": (0.16, 0.13, 0.09), "leather": (0.045, 0.028, 0.018), "steel": (0.30, 0.31, 0.33),
          "rune": (0.62, 0.92, 0.72), "feather": (0.42, 0.42, 0.38)}


def material(name):
    mat = bpy.data.materials.get(name)
    if mat is None:
        mat = bpy.data.materials.new(name)
        mat.use_nodes = True
        shader = mat.node_tree.nodes["Principled BSDF"]
        shader.inputs["Base Color"].default_value = (*COLORS[name], 1.0)
        shader.inputs["Metallic"].default_value = 0.85 if name == "steel" else 0.0
        shader.inputs["Roughness"].default_value = 0.4 if name == "steel" else 0.6
        if name == "rune":
            shader.inputs["Emission Color"].default_value = (*COLORS[name], 1.0)
            shader.inputs["Emission Strength"].default_value = 3.0
    return mat


def along(points, t):
    """A smooth curve through points at t (0..1, even in points), running on evenly into the other limb."""
    at = min(max(t, 0.0), 1.0) * (len(points) - 1)
    i = min(int(at), len(points) - 2)
    f = at - i
    before = points[i - 1] if i else ((-points[1][0] if points is not SIZE else points[1][0]), points[1][1])
    p = [before, points[i], points[i + 1], points[min(i + 2, len(points) - 1)]]
    return tuple(0.5 * (2 * p[1][k] + (p[2][k] - p[0][k]) * f + (2 * p[0][k] - 5 * p[1][k] + 4 * p[2][k] - p[3][k]) * f * f
                        + (3 * p[1][k] - p[0][k] - 3 * p[2][k] + p[3][k]) * f ** 3) for k in range(len(points[0])))


def frame(line, t):
    """The limb's middle at t, and which way its back faces there (both in the Y-Z plane)."""
    z, y = along(line, t)
    z0, y0 = along(line, max(t - 0.01, 0.0))
    z1, y1 = along(line, min(t + 0.01, 1.0))
    run = Vector((0.0, y1 - y0, z1 - z0)).normalized()
    return Vector((0.0, y, z)), Vector((0.0, run.z, -run.y))


def sections(line):
    """Rings of points down the whole bow, from the lower tip to the upper: a rounded, flattened box whose
    back (toward +Y) is the horn. Returns [(t, [points])]."""
    rings = []
    for step in range(-STEPS, STEPS + 1):
        t = abs(step) / STEPS
        middle, back = frame(line, t)
        side = Vector((1.0, 0.0, 0.0))
        w, h = along(SIZE, t)
        ring = []
        for k in range(12):
            angle = 2.0 * math.pi * k / 12
            c, s = math.cos(angle), math.sin(angle)
            power = 0.55 if t > 0.17 else 0.8
            x = math.copysign(abs(c) ** power, c) * w
            y = math.copysign(abs(s) ** power, s) * h
            ring.append(middle + side * x + back * y)
        if step < 0:
            ring = [Vector((p.x, p.y, -p.z)) for p in ring]
        rings.append((step / STEPS, ring))
    return rings


def runes(line):
    """The marks cut into the back of each limb: short strokes in little groups, as flat pieces just off it.
    Returns [(face corners)]."""
    marks = []
    for sign in (1, -1):
        t = 0.27
        k = 0
        while t < 0.72:
            middle, back = frame(line, t)
            ahead, _ = frame(line, t + 0.012)
            run = (ahead - middle).normalized()
            w, h = along(SIZE, t)
            lift = back * (h + 0.0012)
            kind = k % 5
            strokes = [((-0.55, -1.0), (0.0, 1.0)), ((0.55, -1.0), (0.0, 1.0))] if kind == 0 else \
                [((0.0, -1.2), (0.0, 1.2))] if kind == 1 else \
                [((-0.5, 0.9), (0.5, -0.9)), ((0.0, -1.1), (0.0, 1.1))] if kind == 2 else \
                [((-0.5, 0.0), (0.0, 1.0)), ((0.5, 0.0), (0.0, 1.0)), ((0.5, 0.0), (0.0, -1.0)), ((-0.5, 0.0), (0.0, -1.0))] if kind == 3 else \
                [((0.0, -1.2), (0.0, 1.2)), ((0.0, 0.3), (0.55, 1.1))]
            for (ax, ay), (bx, by) in strokes:
                a = middle + Vector((1, 0, 0)) * ax * w * 0.75 + run * ay * 0.0095 + lift
                b = middle + Vector((1, 0, 0)) * bx * w * 0.75 + run * by * 0.0095 + lift
                wide = (b - a).cross(back).normalized() * 0.0016
                corners = [a - wide, a + wide, b + wide, b - wide]
                if sign < 0:
                    corners = [Vector((p.x, p.y, -p.z)) for p in reversed(corners)]
                marks.append(corners)
            t += 0.047
            k += 1
    return marks


def collar(line, t0, t1, grow):
    """A steel band round the bow between t0 and t1, both limbs."""
    pieces = []
    for sign in (1, -1):
        rings = []
        for t, g in ((t0, 0.6), (t0 + (t1 - t0) * 0.2, 1.0), (t0 + (t1 - t0) * 0.5, 1.25), (t0 + (t1 - t0) * 0.8, 1.0), (t1, 0.6)):
            middle, back = frame(line, t)
            w, h = along(SIZE, t)
            ring = []
            for k in range(12):
                angle = 2.0 * math.pi * k / 12
                p = middle + Vector((1, 0, 0)) * math.cos(angle) * (w + grow * g) * 1.08 + back * math.sin(angle) * (h + grow * g) * 1.08
                ring.append(Vector((p.x, p.y, p.z * sign)))
            rings.append(ring)
        pieces.append(rings)
    return pieces


def grip_rings(line):
    """The grip: a leather cord wound round it, swelling to fill the hand."""
    rings = []
    count = 40
    for i in range(count + 1):
        u = i / count * 2.0 - 1.0
        t = abs(u) * 0.155
        middle, back = frame(line, t)
        w, h = along(SIZE, t)
        swell = 0.0035 + 0.0035 * math.cos(u * math.pi * 0.5) + (0.0016 if i % 2 else 0.0)
        ring = []
        for k in range(12):
            angle = 2.0 * math.pi * k / 12
            p = middle + Vector((1, 0, 0)) * math.cos(angle) * (w + swell) + back * math.sin(angle) * (h + swell)
            ring.append(Vector((p.x, p.y, p.z if u >= 0 else -p.z)))
        rings.append(ring)
    return rings


def pieces(line):
    """Every ring stack and flat piece of the bow for a line of its limbs: [(material, kind, data)]."""
    out = [("wood", "limbs", [ring for _, ring in sections(line)]), ("leather", "tube", grip_rings(line))]
    for t0, t1, grow in ((0.150, 0.185, 0.0035), (0.735, 0.760, 0.0022), (0.90, 0.925, 0.0020)):
        for rings in collar(line, t0, t1, grow):
            out.append(("steel", "tube", rings))
    out.append(("rune", "flat", runes(line)))
    return out


def build_bow():
    """One mesh whose basis is the bow at rest and whose key Draw is the same rings on the drawn line."""
    bm = bmesh.new()
    order = []
    names = []
    drawn = []
    for (name, kind, data), (_, _, target) in zip(pieces(REST), pieces(DRAWN)):
        if name not in names:
            names.append(name)
        slot = names.index(name)
        if kind == "flat":
            for corners, moved in zip(data, target):
                verts = [bm.verts.new(p) for p in corners]
                drawn += moved
                face = bm.faces.new(verts)
                face.material_index = slot
                face.smooth = False
            continue
        rows = []
        for ring, moved in zip(data, target):
            rows.append([bm.verts.new(p) for p in ring])
            drawn += moved
        for low, high in zip(rows, rows[1:]):
            for k in range(len(low)):
                n = (k + 1) % len(low)
                face = bm.faces.new((low[k], low[n], high[n], high[k]))
                face.smooth = True
                face.material_index = slot
                if kind == "limbs":
                    # Horn on the back of the limbs (their +Y side), wood on the belly.
                    order.append((face, k))
        for cap in (list(reversed(rows[0])), rows[-1]):
            face = bm.faces.new(cap)
            face.material_index = slot
    names.append("horn")
    for face, k in order:
        if 1 <= k <= 4:
            face.material_index = names.index("horn")
    bm.verts.index_update()
    mesh = bpy.data.meshes.new("Bow")
    # (Faces wound outward: the rings run round +X toward the back, up the bow.)
    bmesh.ops.recalc_face_normals(bm, faces=[f for f in bm.faces if names[f.material_index] != "rune"])
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new("Bow", mesh)
    bpy.context.scene.collection.objects.link(obj)
    for name in names:
        mesh.materials.append(material(name))
    obj.shape_key_add(name="Basis")
    key = obj.shape_key_add(name="Draw")
    for i, point in enumerate(drawn):
        key.data[i].co = point
    return obj


def build_arrow():
    bm = bmesh.new()
    names = ["wood", "steel", "feather", "rune"]

    def tube(profile, slot, sides=8):
        rows = [[bm.verts.new((math.cos(2 * math.pi * k / sides) * r, y, math.sin(2 * math.pi * k / sides) * r)) for k in range(sides)] for y, r in profile]
        for low, high in zip(rows, rows[1:]):
            for k in range(sides):
                n = (k + 1) % sides
                face = bm.faces.new((low[k], high[k], high[n], low[n]))
                face.material_index = slot
                face.smooth = True
        for cap in (rows[0], list(reversed(rows[-1]))):
            bm.faces.new(cap).material_index = slot
    tube([(0.0, 0.0065), (0.012, 0.0065), (0.02, 0.0048), (ARROW, 0.0048)], 0)
    tube([(ARROW - 0.03, 0.0066), (ARROW + 0.006, 0.0056)], 1)
    # The head: a long four-sided bodkin with two swept blades.
    tip = bm.verts.new((0.0, ARROW + 0.125, 0.0))
    for turn in (0.0, math.pi / 2.0):
        wide = 0.021 if turn == 0.0 else 0.008
        x, z = math.cos(turn), math.sin(turn)
        for sign in (1, -1):
            root = bm.verts.new((0.0, ARROW - 0.004, 0.0))
            barb = bm.verts.new((x * wide * sign, ARROW - 0.018, z * wide * sign))
            belly = bm.verts.new((x * wide * 0.72 * sign, ARROW + 0.045, z * wide * 0.72 * sign))
            for corner in (Vector((-z, 0, x)) * 0.004, Vector((z, 0, -x)) * 0.004):
                spine = bm.verts.new(Vector((0.0, ARROW + 0.03, 0.0)) + corner)
                bm.faces.new((root, barb, spine)).material_index = 1
                bm.faces.new((barb, belly, spine)).material_index = 1
                bm.faces.new((belly, tip, spine)).material_index = 1
    # Three feathers.
    for k in range(3):
        angle = math.pi / 2.0 + 2.0 * math.pi * k / 3.0
        x, z = math.cos(angle), math.sin(angle)
        profile = [(0.030, 0.006), (0.040, 0.021), (0.090, 0.018), (0.145, 0.006)]
        verts = [bm.verts.new((x * r, y, z * r)) for y, r in profile]
        verts += [bm.verts.new((x * 0.0045, y, z * 0.0045)) for y in (0.145, 0.030)]
        bm.faces.new(verts).material_index = 2
    # A ring of light where the head sits.
    tube([(ARROW - 0.052, 0.0060), (ARROW - 0.034, 0.0060)], 3)
    bmesh.ops.recalc_face_normals(bm, faces=[f for f in bm.faces if f.material_index != 2])
    mesh = bpy.data.meshes.new("Arrow")
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new("Arrow", mesh)
    bpy.context.scene.collection.objects.link(obj)
    for name in names:
        mesh.materials.append(material(name))
    return obj


def render(path, objects):
    scene = bpy.context.scene
    bow, arrow = objects
    copy = bow.copy()
    copy.data = bow.data.copy()
    scene.collection.objects.link(copy)
    copy.location.y = 1.0
    copy.data.shape_keys.key_blocks["Draw"].value = 1.0
    copy.data.update()
    print("KEYS", [(k.name, k.value, max((k.data[i].co - copy.data.vertices[i].co).length for i in range(len(k.data)))) for k in copy.data.shape_keys.key_blocks])
    arrow.location = (0.0, 1.0 - 0.62, 0.0)
    world = bpy.data.worlds.new("w")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.06, 0.065, 0.08, 1.0)
    scene.world = world
    for location, energy, color in (((3, -1.5, 2), 160, (1, 0.9, 0.75)), ((-2, 2.5, 1.5), 90, (0.7, 0.8, 1)), ((2.5, 2.5, -1), 40, (1, 1, 1))):
        light = bpy.data.lights.new("l", 'AREA')
        light.energy = energy
        light.color = color
        light.size = 1.0
        node = bpy.data.objects.new("l", light)
        node.location = location
        node.rotation_euler = (Vector((0, 0.4, 0)) - Vector(location)).to_track_quat('-Z', 'Y').to_euler()
        scene.collection.objects.link(node)
    camera = bpy.data.objects.new("c", bpy.data.cameras.new("c"))
    scene.collection.objects.link(camera)
    camera.data.type = 'ORTHO'
    camera.data.ortho_scale = 2.4
    camera.location = (3.0, 1.35, 0.5)
    camera.rotation_euler = (Vector((0, 0.5, 0)) - camera.location).to_track_quat('-Z', 'Y').to_euler()
    scene.camera = camera
    scene.render.engine = 'BLENDER_EEVEE'
    scene.render.resolution_x, scene.render.resolution_y = 1500, 900
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    copy.data.shape_keys.key_blocks["Draw"].value = 0.0
    bpy.data.objects.remove(copy)
    arrow.location = (0.0, 0.0, 0.0)


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    P.reset_scene()
    objects = [build_bow(), build_arrow()]
    print("BOW", [(o.name, len(o.data.polygons)) for o in objects])
    if "--render" in args:
        render(args[args.index("--render") + 1], objects)
        return
    for other in bpy.context.scene.objects:
        other.select_set(other in objects)
    # (export_apply would drop the shape key.)
    bpy.ops.export_scene.gltf(filepath=EXPORT, export_format='GLTF_SEPARATE', use_selection=True, export_apply=False, export_yup=True,
                              export_morph=True, export_morph_normal=False)
    stamp(EXPORT)
    print("EXPORTED", EXPORT)


if __name__ == "__main__":
    main()
