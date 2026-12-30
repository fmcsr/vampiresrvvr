"""The items the hero finds and wears, one model for each base (ItemGenerator.BASES: twenty-six weapons, ten
helmets, ten chest armors, five kinds each of gloves, boots and cloaks, and four charms) and for each
rune (Rune.KINDS), exported for the game (models/items/<base>.gltf) and rendered as the item's icon (ui/items/<base>.png).
- Weapons are forged in weapons.py and arsenal.py with textures of their own, built the way the hero holds them: the
  middle of the grip at the origin, pointing up +Z, flat sides facing -Y and +Y, so the game can swap
  one for another in the hand.
- Armor is the hero's own, taken off him (worn_items.py), wearing his textures: what lies on the ground
  and shows in the icon is what he'll have on.
- The charms are built here from shapes. The exported model only names what its parts are made of, and the
  game dresses them in its own materials (PropLook); the icon shows them in richer ones: gold worn bright
  at the edges, grained leather and bone, stones lit from within.
- The runes are river stones, split flat, with a letter of the old northern alphabet cut into the face and
  light standing in the cuts.

blender --background --factory-startup --python art/blender/items.py -- [--export] [--icons] [--portraits] [base ...]
--export writes models/items/<base>.gltf; --icons renders ui/items/<base>.png (256 px); --portraits renders
ui/items/<base>_laid.png, a weapon laid out along its card (640 x 208 px). Name bases (Sword, Circlet, ...) to
build only those.
"""
import math
import os
import random
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Euler, Matrix, Vector, noise

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import painted as P  # noqa: E402
from brush import blur, halve  # noqa: E402
from fire_flipbook import write_png  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
EXPORT = os.path.join(ROOT, "models", "items", "%s.gltf")
ICONS = os.path.join(ROOT, "ui", "items", "%s.png")
PORTRAITS = os.path.join(ROOT, "ui", "items", "%s_laid.png")
ICON_SIZE = 256
PORTRAIT_SIZE = (640, 208)
# Icons are rendered this many times as large, portraits this many.
OVER = 4
PORTRAIT_OVER = 2

# What each base is made of shows in its icon; the exported model carries only these names.
# (base color, metallic, roughness) of the plain materials the export carries.
PLAIN = {
    "gold": ((0.85, 0.6, 0.25), 1.0, 0.3), "leather_dark": ((0.07, 0.045, 0.03), 0.0, 0.6), "bone": ((0.66, 0.6, 0.48), 0.0, 0.5),
    "gem_red": ((0.6, 0.03, 0.03), 0.0, 0.05), "gem_blue": ((0.05, 0.2, 0.7), 0.0, 0.05), "stone": ((0.2, 0.19, 0.18), 0.0, 0.85),
    "rune_stone": ((0.017, 0.017, 0.020), 0.0, 0.62), "rune_might": ((1.0, 0.50, 0.14), 0.0, 0.4), "rune_fire": ((1.0, 0.12, 0.01), 0.0, 0.4),
    "rune_storm": ((0.04, 0.32, 1.0), 0.0, 0.4), "rune_shadow": ((0.24, 0.04, 1.0), 0.0, 0.4),
}

MODE = "export"


# --- Geometry -------------------------------------------------------------------------------------

def _object(name, bm, smooth=True, subdivide=0, solidify=0.0):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    obj = P.mesh_object(name, bm)
    for polygon in obj.data.polygons:
        polygon.use_smooth = smooth
    if solidify > 0.0:
        modifier = obj.modifiers.new("solidify", 'SOLIDIFY')
        modifier.thickness = solidify
        modifier.offset = 0.0
    if subdivide:
        modifier = obj.modifiers.new("subdivide", 'SUBSURF')
        modifier.levels = subdivide
        modifier.render_levels = subdivide
    return obj


def lathe(name, profile, sides=32, caps=(True, True), subdivide=0, solidify=0.0, keep=None):
    """Turned around +Z from a profile [(z, r)] (bottom up). keep(x, y, z) drops the faces whose
    middle it rejects (a hood's face)."""
    bm = bmesh.new()
    rings = []
    for z, r in profile:
        ring = []
        for k in range(sides):
            angle = 2.0 * math.pi * k / sides
            ring.append(bm.verts.new((math.cos(angle) * r, math.sin(angle) * r, z)))
        rings.append(ring)
    for low, high in zip(rings, rings[1:]):
        for k in range(sides):
            n = (k + 1) % sides
            bm.faces.new((low[k], low[n], high[n], high[k]))
    if caps[0] and profile[0][1] > 0.0:
        bm.faces.new(list(reversed(rings[0])))
    if caps[1] and profile[-1][1] > 0.0:
        bm.faces.new(rings[-1])
    if keep:
        doomed = [face for face in bm.faces if not keep(*face.calc_center_median())]
        bmesh.ops.delete(bm, geom=doomed, context='FACES')
    return _object(name, bm, subdivide=subdivide, solidify=solidify)


def sweep(name, points, radii, sides=12, caps=True, subdivide=0):
    """A tube along points (a polyline), radii[i] thick at points[i]."""
    bm = bmesh.new()
    points = [Vector(point) for point in points]
    rings = []
    normal = None
    for i, point in enumerate(points):
        ahead = (points[min(i + 1, len(points) - 1)] - points[max(i - 1, 0)]).normalized()
        if normal is None:
            helper = Vector((0.0, 0.0, 1.0)) if abs(ahead.z) < 0.9 else Vector((1.0, 0.0, 0.0))
            normal = ahead.cross(helper).normalized()
        else:
            normal = (normal - ahead * normal.dot(ahead)).normalized()
        binormal = ahead.cross(normal).normalized()
        ring = []
        for k in range(sides):
            angle = 2.0 * math.pi * k / sides
            offset = (normal * math.cos(angle) + binormal * math.sin(angle)) * radii[i]
            ring.append(bm.verts.new(point + offset))
        rings.append(ring)
    for low, high in zip(rings, rings[1:]):
        for k in range(sides):
            n = (k + 1) % sides
            bm.faces.new((low[k], low[n], high[n], high[k]))
    if caps:
        bm.faces.new(list(reversed(rings[0])))
        bm.faces.new(rings[-1])
    return _object(name, bm, subdivide=subdivide)


def loop(center, radius, count=24, axis="z", tilt=0.0):
    """Points around a circle (closed: the first repeated at the end)."""
    points = []
    for k in range(count + 1):
        a = 2.0 * math.pi * k / count
        if axis == "z":
            point = Vector((math.cos(a) * radius, math.sin(a) * radius * math.cos(tilt), math.sin(a) * radius * math.sin(tilt)))
        elif axis == "y":
            point = Vector((math.cos(a) * radius, 0.0, math.sin(a) * radius))
        else:
            point = Vector((0.0, math.cos(a) * radius, math.sin(a) * radius))
        points.append(Vector(center) + point)
    return points


def box(name, size, location=(0.0, 0.0, 0.0), rotation=(0.0, 0.0, 0.0), bevel=0.0, subdivide=0):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for vert in bm.verts:
        vert.co = Vector((vert.co.x * size[0], vert.co.y * size[1], vert.co.z * size[2]))
    obj = _object(name, bm, smooth=subdivide > 0, subdivide=subdivide)
    if bevel > 0.0:
        modifier = obj.modifiers.new("bevel", 'BEVEL')
        modifier.width = bevel
        modifier.segments = 2
        obj.modifiers.move(len(obj.modifiers) - 1, 0)
        for polygon in obj.data.polygons:
            polygon.use_smooth = True
    obj.location = location
    obj.rotation_euler = Euler(rotation)
    return obj


def sphere(name, radius, location=(0.0, 0.0, 0.0), scale=(1.0, 1.0, 1.0), segments=24):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=segments, v_segments=segments // 2, radius=radius)
    for vert in bm.verts:
        vert.co = Vector((vert.co.x * scale[0], vert.co.y * scale[1], vert.co.z * scale[2]))
    obj = _object(name, bm)
    obj.location = location
    return obj


def paint(obj, name):
    obj.data.materials.clear()
    obj.data.materials.append(material(name))
    return obj


def finish(name, parts):
    """The parts joined into one object named after the base, its modifiers applied."""
    for part in parts:
        P.apply_modifiers(part)
        P.select_only(part)
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    joined = P.join(parts, name)
    return joined


# --- Weapons -----------------------------------------------------------------------------------------

def forged(name):
    """A weapon from weapons.py or arsenal.py, baked into its own textures. (Not imported at the top: only weapons and
    worn clothes need the hero's workshop.)"""
    def build():
        import arsenal
        import weapons
        return {**weapons.BUILDERS, **arsenal.BUILDERS}[name]()
    return build


def pair(name, middle):
    """Weapons that come in pairs: the one the game puts in each of his hands; the icon shows both, crossed at middle
    (m up from the grip), each with its edge outward."""
    def build():
        made = forged(name)()
        if MODE == "icon":
            other = made.copy()
            other.data = made.data.copy()
            bpy.context.scene.collection.objects.link(other)
            for obj, side in ((made, 1.0), (other, -1.0)):
                facing = Matrix.Rotation(0.0 if side > 0.0 else math.pi, 4, 'Z')
                obj.data.transform(Matrix.Translation((0.0, side * 0.02, 0.0)) @ Matrix.Rotation(math.radians(side * 36.0), 4, 'Y') @ facing @ Matrix.Translation((0.0, 0.0, -middle)))
            made = P.join([made, other], name)
        return made
    return build


def spear(name):
    """A spear; in the icon its haft is cut short, or it would be a thin line across the square."""
    def build():
        made = forged(name)()
        if MODE == "icon":
            for vertex in made.data.vertices:
                if vertex.co.z < CUT_HAFT:
                    vertex.co.z = CUT_HAFT + (vertex.co.z - CUT_HAFT) * 0.26
        return made
    return build


# --- Armor -------------------------------------------------------------------------------------------

def _worn(name):
    """Armor: the hero's own, off his back (worn_items.py)."""
    def build():
        import worn_items
        item = worn_items.build(name, light=MODE == "export")
        if MODE == "icon":
            worn_items.lit_for_icon(item)
        return item
    return build


# --- Charms ------------------------------------------------------------------------------------------

def build_charm():
    """A bone charm: a carved fang of bone with a red bead, hung on a leather cord."""
    fang_path = [(0.0, 0.0, 0.0), (0.006, 0.0, -0.04), (0.018, 0.0, -0.09), (0.04, 0.0, -0.13)]
    fang = sweep("fang", fang_path, [0.022, 0.02, 0.012, 0.002], sides=12)
    bead = sphere("bead", 0.016, location=(0.0, 0.0, 0.025))
    cord = sweep("cord", loop((0.0, 0.0, 0.11), 0.085, count=28, axis="y"), [0.004] * 29, sides=6, caps=False)
    return finish("Charm", [paint(fang, "bone"), paint(bead, "gem_red"), paint(cord, "leather_dark")])


def build_ring():
    """A gold ring set with a red stone in a raised setting."""
    band = sweep("band", loop((0.0, 0.0, 0.0), 0.045, count=36, axis="y"), [0.008] * 37, sides=12, caps=False)
    setting = lathe("setting", [(0.04, 0.012), (0.05, 0.02), (0.058, 0.02)], sides=16)
    stone = sphere("stone", 0.016, location=(0.0, 0.0, 0.063), scale=(1.0, 1.0, 0.7))
    return finish("Ring", [paint(band, "gold"), paint(setting, "gold"), paint(stone, "gem_red")])


def build_amulet():
    """An amulet: a gold pendant with a blue stone, hung on a fine gold chain."""
    chain = sweep("chain", loop((0.0, 0.0, 0.06), 0.11, count=36, axis="y"), [0.004] * 37, sides=6, caps=False)
    pendant = lathe("pendant", [(0.0, 0.0), (0.004, 0.05), (0.014, 0.052), (0.018, 0.04), (0.02, 0.0)], sides=28)
    pendant.rotation_euler = Euler((math.pi * 0.5, 0.0, 0.0))
    pendant.location = (0.0, 0.0, -0.08)
    stone = sphere("stone", 0.022, location=(0.0, -0.02, -0.08), scale=(1.0, 0.6, 1.0))
    return finish("Amulet", [paint(chain, "gold"), paint(pendant, "gold"), paint(stone, "gem_blue")])


def build_talisman():
    """A talisman: a disc of dark stone cut with a glowing rune, hung on a leather cord."""
    disc = lathe("disc", [(0.0, 0.0), (0.003, 0.06), (0.018, 0.064), (0.03, 0.058), (0.034, 0.0)], sides=32)
    disc.rotation_euler = Euler((math.pi * 0.5, 0.0, 0.0))
    disc.location = (0.0, 0.017, -0.07)
    rune = [box(f"rune{k}", size, location=(x, -0.018, -0.07 + z), rotation=(0.0, angle, 0.0))
            for k, (size, x, z, angle) in enumerate([((0.008, 0.004, 0.07), 0.0, 0.0, 0.0), ((0.008, 0.004, 0.04), 0.014, 0.012, 0.7),
                                                     ((0.008, 0.004, 0.04), -0.014, -0.012, 0.7)])]
    cord = sweep("cord", loop((0.0, 0.0, 0.04), 0.09, count=28, axis="y"), [0.0045] * 29, sides=6, caps=False)
    return finish("Talisman", [paint(disc, "stone"), paint(cord, "leather_dark")] + [paint(r, "gem_red") for r in rune])


# --- Runes -------------------------------------------------------------------------------------------

# Each bough's letter as strokes on a face from -1 to 1: ur (the aurochs, strength), kaun (the torch), thurs (the
# giant, the thunderer's foe) and perth (what's hidden).
LETTERS = {
    "might": [((-0.42, -0.95), (-0.42, 0.95)), ((-0.42, 0.95), (0.42, 0.45)), ((0.42, 0.45), (0.42, -0.95))],
    "fire": [((0.38, 0.9), (-0.36, 0.0)), ((-0.36, 0.0), (0.38, -0.9))],
    "storm": [((-0.32, -0.98), (-0.32, 0.98)), ((-0.32, 0.5), (0.4, 0.02)), ((0.4, 0.02), (-0.32, -0.46))],
    "shadow": [((-0.36, -0.95), (-0.36, 0.95)), ((-0.36, 0.95), (0.08, 0.52)), ((0.08, 0.52), (0.44, 0.92)),
               ((-0.36, -0.95), (0.08, -0.52)), ((0.08, -0.52), (0.44, -0.92))],
}
RUNE_SIZE = (0.062, 0.017, 0.078)


def rune(bough):
    """A flat river stone, no two alike, the bough's letter cut into its face with light in the cuts."""
    def build():
        rng = random.Random(bough)
        stone = sphere("stone", 1.0, segments=96)
        shift = Vector([rng.uniform(-20.0, 20.0) for _ in range(3)])
        for vertex in stone.data.vertices:
            way = vertex.co.normalized()
            # Nearer a rounded slab than a ball, its edge uneven and its face slightly worn.
            slab = Vector((way.x, math.copysign(min(abs(way.y) * 2.1, 1.0) ** 0.8, way.y), way.z))
            edge = 1.0 + 0.10 * noise.noise(Vector((way.x, 0.0, way.z)) * 1.4 + shift) + 0.03 * noise.noise(way * 4.5 + shift)
            chip = max(0.0, noise.noise(way * 2.6 - shift) - 0.32) * 0.35
            face = 1.0 + 0.07 * noise.noise(way * 3.2 + shift) + 0.02 * noise.noise(way * 14.0 + shift)
            vertex.co = Vector((slab.x * RUNE_SIZE[0] * (edge - chip), slab.y * RUNE_SIZE[1] * face, slab.z * RUNE_SIZE[2] * (edge - chip)))
        cuts, lights = [], []
        for k, ((x0, z0), (x1, z1)) in enumerate(LETTERS[bough]):
            begin, end = Vector((x0 * 0.040, 0.0, z0 * 0.046)), Vector((x1 * 0.040, 0.0, z1 * 0.046))
            middle, length = (begin + end) / 2.0, (end - begin).length
            turn = math.atan2(end.x - begin.x, end.z - begin.z)
            for parts, wide, deep, at in ((cuts, 0.0125, 0.016, -0.0170), (lights, 0.0064, 0.0016, -0.0092)):
                part = box(f"cut{k}", (wide, deep, length + wide * 0.7), location=(middle.x, at + k * 0.00023, middle.z), rotation=(0.0, turn, 0.0))
                parts.append(part)
        for part in cuts:
            P.select_only(part)
            bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
            carve = stone.modifiers.new("carve", 'BOOLEAN')
            carve.operation = 'DIFFERENCE'
            carve.solver = 'MANIFOLD'
            carve.object = part
        P.apply_modifiers(stone)
        for part in cuts:
            bpy.data.objects.remove(part)
        return finish("Rune_" + bough, [paint(stone, "rune_stone")] + [paint(light, "rune_" + bough) for light in lights])
    return build


SWORDS = ("Sword", "Broadsword", "Falchion", "Saber", "Estoc", "Headsman", "Flamberge", "Greatsword")
# Those that come in pairs, and how far up from the grip the two cross in their icon (m).
PAIRS = {"Axes": 0.14, "Hatchets": 0.13, "Crescents": 0.13, "Cleavers": 0.12, "Twinbits": 0.13, "Crowbills": 0.13,
         "Daggers": 0.15, "Stilettos": 0.16, "Seaxes": 0.15, "Kukris": 0.1, "Sickles": 0.05, "Fangs": 0.11}
SPEARS = ("Spear", "Pike", "Trident", "Glaive", "Halberd", "Warscythe")
WEAPONS = SWORDS + tuple(PAIRS) + SPEARS
# How a pair lies in its portrait: how far along and how far across from the middle each is (m), one pointing each way,
# or both the same way if they lie in a row.
LAID = {"Axes": (0.03, 0.062), "Hatchets": (0.03, 0.052), "Crescents": (0.03, 0.068), "Cleavers": (0.03, 0.06), "Twinbits": (0.05, 0.06),
        "Crowbills": (0.03, 0.058), "Daggers": (0.03, 0.036), "Stilettos": (0.03, 0.028), "Seaxes": (0.03, 0.026), "Kukris": (0.02, 0.05),
        "Sickles": (0.17, 0.0), "Fangs": (0.02, 0.036)}
# In its icon a spear's haft is cut short below here (m up from the grip); it runs out of its portrait there.
CUT_HAFT = 0.58
HELMETS = ("Circlet", "Cap", "Coif", "Warhat", "Helm", "Barbute", "Sallet", "Greathelm", "Hornhelm", "Wolfhead")
CHESTS = ("Tunic", "Gambeson", "Robe", "Furs", "Brigandine", "Scalemail", "Hauberk", "Lamellar", "Cuirass", "Plate")
GLOVES = ("Bracers", "Gloves", "Cuffs", "Vambraces", "Gauntlets")
BOOTS = ("Boots", "Furboots", "Greaves", "Treads", "Sabatons")
CLOAKS = ("Cloak", "Mantle", "Drape", "Shroud", "Bearskin")
ARMOR = HELMETS + CHESTS + GLOVES + BOOTS + CLOAKS
CHARMS = ("Charm", "Ring", "Amulet", "Talisman")
RUNES = tuple("rune_" + bough for bough in LETTERS)
BUILDERS = {
    **{name: forged(name) for name in SWORDS}, **{name: pair(name, middle) for name, middle in PAIRS.items()}, **{name: spear(name) for name in SPEARS},
    **{name: _worn(name) for name in ARMOR},
    "Charm": build_charm, "Ring": build_ring, "Amulet": build_amulet, "Talisman": build_talisman,
    **{"rune_" + bough: rune(bough) for bough in LETTERS},
}


# --- Materials ---------------------------------------------------------------------------------------

def material(name):
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    return _icon_material(name) if MODE == "icon" else _plain_material(name)


def _plain_material(name):
    color, metallic, roughness = PLAIN[name]
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    shader = mat.node_tree.nodes["Principled BSDF"]
    shader.inputs["Base Color"].default_value = (*color, 1.0)
    shader.inputs["Metallic"].default_value = metallic
    shader.inputs["Roughness"].default_value = roughness
    return mat


def _icon_material(name):
    """The icon's version of a material: the plain one with wear, grain or glow."""
    mat = _plain_material(name)
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links
    shader = nodes["Principled BSDF"]
    color, metallic, roughness = PLAIN[name]
    coords = nodes.new("ShaderNodeTexCoord")
    bump = nodes.new("ShaderNodeBump")
    links.new(bump.outputs["Normal"], shader.inputs["Normal"])
    occlusion = nodes.new("ShaderNodeAmbientOcclusion")
    occlusion.inputs["Distance"].default_value = 0.02
    darken = nodes.new("ShaderNodeMix")
    darken.data_type = 'RGBA'
    darken.blend_type = 'MULTIPLY'
    links.new(occlusion.outputs["AO"], darken.inputs[0])
    hollow = 0.6 if metallic > 0.5 else 0.35
    darken.inputs[6].default_value = (color[0] * hollow, color[1] * hollow, color[2] * hollow, 1.0)
    darken.inputs[7].default_value = (*color, 1.0)
    base = darken
    if metallic > 0.5:
        # Worn bright at the edges, scratched across.
        geometry = nodes.new("ShaderNodeNewGeometry")
        edges = nodes.new("ShaderNodeValToRGB")
        edges.color_ramp.elements[0].position = 0.52
        edges.color_ramp.elements[1].position = 0.6
        links.new(geometry.outputs["Pointiness"], edges.inputs["Fac"])
        wear = nodes.new("ShaderNodeMix")
        wear.data_type = 'RGBA'
        links.new(edges.outputs["Color"], wear.inputs[0])
        links.new(darken.outputs[2], wear.inputs[6])
        wear.inputs[7].default_value = (min(color[0] * 1.6 + 0.1, 1.0), min(color[1] * 1.6 + 0.1, 1.0), min(color[2] * 1.6 + 0.1, 1.0), 1.0)
        base = wear
        scratches = nodes.new("ShaderNodeTexNoise")
        scratches.inputs["Scale"].default_value = 180.0
        scratches.inputs["Detail"].default_value = 12.0
        links.new(coords.outputs["Object"], scratches.inputs["Vector"])
        rough = nodes.new("ShaderNodeMapRange")
        rough.inputs["To Min"].default_value = max(roughness - 0.12, 0.05)
        rough.inputs["To Max"].default_value = roughness + 0.15
        links.new(scratches.outputs["Fac"], rough.inputs["Value"])
        links.new(rough.outputs["Result"], shader.inputs["Roughness"])
        bump.inputs["Strength"].default_value = 0.08
        links.new(scratches.outputs["Fac"], bump.inputs["Height"])
    elif name.startswith("leather") or name in ("bone", "stone", "rune_stone"):
        grain = nodes.new("ShaderNodeTexVoronoi")
        grain.inputs["Scale"].default_value = 220.0 if name.startswith("leather") else 60.0
        links.new(coords.outputs["Object"], grain.inputs["Vector"])
        mottle = nodes.new("ShaderNodeTexNoise")
        mottle.inputs["Scale"].default_value = 25.0
        links.new(coords.outputs["Object"], mottle.inputs["Vector"])
        height = nodes.new("ShaderNodeMath")
        height.operation = 'MULTIPLY_ADD'
        height.inputs[1].default_value = 0.4
        links.new(grain.outputs["Distance"], height.inputs[0])
        links.new(mottle.outputs["Fac"], height.inputs[2])
        bump.inputs["Strength"].default_value = 0.3
        links.new(height.outputs[0], bump.inputs["Height"])
        tint = nodes.new("ShaderNodeMix")
        tint.data_type = 'RGBA'
        links.new(mottle.outputs["Fac"], tint.inputs[0])
        links.new(darken.outputs[2], tint.inputs[6])
        tint.inputs[7].default_value = (color[0] * 1.5, color[1] * 1.4, color[2] * 1.3, 1.0)
        base = tint
    elif name.startswith(("gem", "rune_")):
        shader.inputs["Emission Color"].default_value = (*color, 1.0)
        shader.inputs["Emission Strength"].default_value = 2.0 if name.startswith("gem") else 0.9
        shader.inputs["Coat Weight"].default_value = 1.0
    links.new(base.outputs[2], shader.inputs["Base Color"])
    return mat


# --- Icons -------------------------------------------------------------------------------------------

def _icon_pose(name, obj):
    """How the item lies in its icon: weapons slanted corner to corner, the rest turned a little to
    show their shape, all seen from the front and a little above."""
    if name in WEAPONS:
        obj.rotation_euler = Euler((0.0, 0.0 if name in PAIRS else math.radians(-45.0), 0.0))
    elif name in BOOTS:
        obj.rotation_euler = Euler((0.0, 0.0, math.radians(-35.0)))
    elif name in CHARMS:
        obj.rotation_euler = Euler((math.radians(-10.0), 0.0, math.radians(-15.0)))
    elif name in RUNES:
        obj.rotation_euler = Euler((math.radians(-14.0), math.radians(8.0), math.radians(-20.0)))
    elif name in GLOVES:
        obj.rotation_euler = Euler((math.radians(-12.0), 0.0, math.radians(-10.0)))
    else:
        obj.rotation_euler = Euler((0.0, 0.0, math.radians(-22.0)))


def _finish_icon(path, over, runs_out):
    """Deepens a rendered icon's darks and lights, as the powers' pictures have them, and lays a soft shadow under it.
    runs_out: it fades away toward the left edge, where it goes on out of the picture."""
    image = bpy.data.images.load(path)
    wide, tall = image.size
    pixels = np.empty(wide * tall * 4, dtype=np.float32)
    image.pixels.foreach_get(pixels)
    bpy.data.images.remove(image)
    pixels = pixels.reshape(tall, wide, 4)[::-1].copy()
    light = pixels[..., :3]
    pixels[..., :3] = np.clip(light + (light * light * (3.0 - 2.0 * light) - light) * 0.55, 0.0, 1.0) * pixels[..., 3:]
    shadow = np.clip(np.roll(blur(pixels[..., 3], 6.5 * over), round(2.5 * over), axis=0) * 0.75, 0.0, 1.0)
    pixels[..., 3] += (1.0 - pixels[..., 3]) * shadow
    if runs_out:
        pixels *= np.clip(np.linspace(0.0, 7.0, wide), 0.0, 1.0)[None, :, None]
    small = halve(pixels, over)
    small[..., :3] /= np.maximum(small[..., 3:], 1e-3)
    write_png(path, (np.clip(small, 0.0, 1.0) * 255.0 + 0.5).astype(np.uint8))


def render_icon(name, obj):
    """An item's icon: its shape fills the square."""
    _icon_pose(name, obj)
    _photograph([obj], ICONS % name.lower(), (ICON_SIZE, ICON_SIZE), 16.0)


def render_portrait(name):
    """A weapon laid along its card, its point to the right, seen from above in all its detail: the forge's fine one."""
    import weapons
    weapons.Forge.pictured = True
    made = forged(name)()
    heights = [vertex.co.z for vertex in made.data.vertices]
    lay = Matrix.Rotation(math.radians(90.0), 4, 'Y') @ Matrix.Translation((0.0, 0.0, -(min(heights) + max(heights)) / 2.0))
    if name not in PAIRS:
        made.matrix_world = lay
        _photograph([made], PORTRAITS % name.lower(), PORTRAIT_SIZE, 4.0, PORTRAIT_OVER, CUT_HAFT if name in SPEARS else None)
        return
    other = made.copy()
    bpy.context.scene.collection.objects.link(other)
    along, across = LAID[name]
    made.matrix_world = Matrix.Translation((along, 0.0, across)) @ lay
    other.matrix_world = Matrix.Rotation(math.pi, 4, 'Y') @ made.matrix_world if across else Matrix.Translation((-2.0 * along, 0.0, 0.0)) @ made.matrix_world
    _photograph([made, other], PORTRAITS % name.lower(), PORTRAIT_SIZE, 4.0, PORTRAIT_OVER)


def _photograph(objects, path, frame, above, over=OVER, cut=None):
    """An item alone in the dark, in the light of the interface's pictures: a warm lamp from the upper left and a
    cold moon from the lower right. frame: the picture's size, in px; above: how far from above it's seen (degrees);
    cut: what's lower on it than this (m) runs out of the picture to the left."""
    scene = bpy.context.scene
    bpy.context.view_layer.update()
    clouds = []
    for obj in objects:
        mesh = obj.evaluated_get(bpy.context.evaluated_depsgraph_get()).data
        points = np.empty(len(mesh.vertices) * 3, dtype=np.float32)
        mesh.vertices.foreach_get("co", points)
        points = points.reshape(-1, 3)
        if cut is not None:
            points = points[points[:, 2] > cut]
        turned = np.asarray(obj.matrix_world, dtype=np.float32)
        clouds.append(points @ turned[:3, :3].T + turned[:3, 3])
    points = np.concatenate(clouds)
    middle = Vector((points.min(axis=0) + points.max(axis=0)) / 2.0)
    tilt = math.radians(above)
    camera = bpy.data.objects.new("camera", bpy.data.cameras.new("camera"))
    camera.data.type = 'ORTHO'
    # Seen from the front (-Y), a little from above.
    direction = Vector((0.0, -math.cos(tilt), math.sin(tilt)))
    camera.location = middle + direction * 5.0
    camera.rotation_euler = direction.to_track_quat('Z', 'Y').to_euler()
    scene.collection.objects.link(camera)
    scene.camera = camera
    bpy.context.view_layer.update()
    # What the camera sees of it, in the middle and with a margin.
    view = np.asarray(camera.matrix_world.inverted(), dtype=np.float32)
    seen = points @ view[:2, :3].T + view[:2, 3]
    low, high = seen.min(axis=0), seen.max(axis=0)
    aside = camera.matrix_world.to_3x3() @ Vector((*((low + high) / 2.0), 0.0))
    camera.location += aside
    # The scale is that of the picture's longer side.
    wide, tall = high - low
    camera.data.ortho_scale = float(max(wide, tall * frame[0] / frame[1])) * 1.12
    for light_name, location, energy, color, size in (("lamp", (-3.0, -2.2, 3.4), 1300.0, (1.0, 0.82, 0.62), 1.8),
                                                       ("moon", (3.4, 0.8, -1.6), 480.0, (0.42, 0.56, 1.0), 1.6),
                                                       ("rim", (2.0, 3.4, 2.6), 620.0, (0.62, 0.72, 1.0), 1.4),
                                                       ("front", (0.6, -4.0, 2.4), 300.0, (0.95, 0.94, 1.0), 5.0)):
        light = bpy.data.objects.new(light_name, bpy.data.lights.new(light_name, 'AREA'))
        light.data.energy = energy
        light.data.color = color
        light.data.size = size
        light.location = middle + Vector(location)
        light.rotation_euler = (middle - light.location).to_track_quat('-Z', 'Y').to_euler()
        scene.collection.objects.link(light)
    world = bpy.data.worlds.new("world")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.075, 0.075, 0.085, 1.0)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 1.0
    scene.world = world
    P.setup_cycles(48 if over == OVER else 32)
    scene.cycles.use_denoising = True
    scene.render.film_transparent = True
    scene.render.resolution_x, scene.render.resolution_y = frame[0] * over, frame[1] * over
    scene.view_settings.view_transform = 'AgX'
    scene.view_settings.look = 'AgX - Medium High Contrast'
    os.makedirs(os.path.dirname(path), exist_ok=True)
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    _finish_icon(path, over, cut is not None)
    print("ICON", path)


def main():
    global MODE
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    names = [arg for arg in args if not arg.startswith("--")] or list(BUILDERS)
    if "--export" in args:
        MODE = "export"
        for name in names:
            P.reset_scene()
            obj = BUILDERS[name]()
            path = EXPORT % name.lower()
            os.makedirs(os.path.dirname(path), exist_ok=True)
            P.export_gltf([obj], path)
            if name in ARMOR:
                import worn_items
                worn_items.share_textures(path)
            print("EXPORTED", path)
    if "--icons" in args:
        MODE = "icon"
        for name in names:
            P.reset_scene()
            render_icon(name, BUILDERS[name]())
    if "--portraits" in args:
        for name in names:
            if name in WEAPONS:
                P.reset_scene()
                render_portrait(name)


if __name__ == "__main__":
    main()
