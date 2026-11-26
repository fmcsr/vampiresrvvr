"""Props the hero breaks, opens or picks up in the Ash Fortress: a treasure chest whose lid swings
open on its hinge (separate Body and Lid objects, the lid's origin on the hinge) with a heap of gold
inside, three clay urns (a tall amphora, a squat pot and a jar), a healing potion (a red flask with
a cork), and the items that lie where they dropped: a helm, a breastplate, a pair of boots, a
sword and an amulet. Shapes only: each part carries a material name (wood, iron, gold, clay,
clay_dark, glass_red, leather) that the game swaps for its own materials
(scripts/world/prop_look.gd), so the props match the fortress.

blender --background --factory-startup --python art/blender/props.py -- [--export] [--render <folder>]
--export writes models/props/<prop>.gltf; --render draws them side by side, the chest open beside a
closed one.
"""
import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Euler, Vector

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import painted as P  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
EXPORT = os.path.join(ROOT, "models", "props", "%s.gltf")

# Preview colors only; the game uses its own materials by these names.
COLORS = {"wood": (0.42, 0.28, 0.17), "iron": (0.2, 0.2, 0.22), "gold": (1.0, 0.72, 0.25),
          "clay": (0.62, 0.34, 0.22), "clay_dark": (0.22, 0.11, 0.07), "glass_red": (0.7, 0.05, 0.05),
          "leather": (0.3, 0.18, 0.1)}

# The chest: its body (m: width along x, depth along y, height) and the lid's radius (half the depth).
CHEST_SIZE = (1.0, 0.62, 0.48)
LID_RADIUS = CHEST_SIZE[1] * 0.5
# The urns: [(height, radius)] from the foot up, the band (a darker painted stripe) and the mouth.
URNS = {
    "urn_a": {"profile": [(0.0, 0.11), (0.04, 0.15), (0.22, 0.26), (0.42, 0.28), (0.6, 0.21), (0.7, 0.1), (0.8, 0.085),
                          (0.86, 0.12), (0.89, 0.12)], "band": (0.46, 0.06), "mouth": 0.1},
    "urn_b": {"profile": [(0.0, 0.14), (0.04, 0.21), (0.16, 0.3), (0.3, 0.31), (0.42, 0.24), (0.48, 0.17), (0.52, 0.19),
                          (0.54, 0.19)], "band": (0.33, 0.05), "mouth": 0.16},
    "urn_c": {"profile": [(0.0, 0.15), (0.05, 0.19), (0.3, 0.22), (0.52, 0.22), (0.62, 0.19), (0.68, 0.14), (0.72, 0.16),
                          (0.74, 0.16)], "band": (0.56, 0.05), "mouth": 0.13},
}

rng = random.Random(5)


def material(name):
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    mat = bpy.data.materials.new(name)
    principled = mat.node_tree.nodes['Principled BSDF']
    principled.inputs['Base Color'].default_value = (*COLORS[name], 1.0)
    principled.inputs['Metallic'].default_value = 1.0 if name in ("iron", "gold") else 0.0
    if name == "glass_red":
        principled.inputs['Alpha'].default_value = 0.8
    principled.inputs['Roughness'].default_value = 0.45 if name in ("iron", "gold") else 0.85
    return mat


def paint(obj, name):
    obj.data.materials.clear()
    obj.data.materials.append(material(name))
    return obj


def half_cylinder(name, radius, length, sides=12, location=(0.0, 0.0, 0.0)):
    """A solid half cylinder lying along x, its flat side down: the chest's rounded lid."""
    bm = bmesh.new()
    rings = []
    for x in (-length * 0.5, length * 0.5):
        ring = [bm.verts.new((x, -radius * math.cos(math.pi * k / sides), radius * math.sin(math.pi * k / sides)))
                for k in range(sides + 1)]
        rings.append(ring)
    for k in range(sides):
        bm.faces.new((rings[0][k], rings[0][k + 1], rings[1][k + 1], rings[1][k]))
    bm.faces.new((rings[0][0], rings[1][0], rings[1][sides], rings[0][sides]))
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    obj = P.mesh_object(name, bm)
    return P.place(obj, location)


def build_chest():
    """Body: planked wood in iron bands, iron corners, a lock plate and gold heaped inside. Lid: a
    rounded wooden top with its own iron bands, hinged along the back edge."""
    width, depth, height = CHEST_SIZE
    body = [paint(P.block("body", (width * 0.5, depth * 0.5, height * 0.5), rng, jitter=0.004, bevel_width=0.015,
                          location=(0.0, 0.0, height * 0.5)), "wood")]
    # Planks: shallow grooves on the front and back, drawn as slightly darker strips of iron-black.
    for z in (0.16, 0.32):
        for side in (-1, 1):
            body.append(paint(P.block(f"groove_{z}_{side}", (width * 0.49, 0.004, 0.006), rng, jitter=0.0, bevel_width=0.0,
                                      location=(0.0, side * (depth * 0.5 + 0.002), z)), "iron"))
    for x in (-0.34, 0.34):
        body.append(paint(P.block(f"band_{x}", (0.035, depth * 0.5 + 0.012, height * 0.5 + 0.008), rng, jitter=0.0,
                                  bevel_width=0.006, location=(x, 0.0, height * 0.5)), "iron"))
    for x in (-1, 1):
        for y in (-1, 1):
            body.append(paint(P.block(f"corner_{x}_{y}", (0.045, 0.045, height * 0.5 + 0.01), rng, jitter=0.0, bevel_width=0.008,
                                      location=(x * (width * 0.5 - 0.03), y * (depth * 0.5 - 0.03), height * 0.5)), "iron"))
    body.append(paint(P.block("lock", (0.075, 0.018, 0.085), rng, jitter=0.0, bevel_width=0.01,
                              location=(0.0, -depth * 0.5 - 0.015, height - 0.06)), "iron"))
    # Gold heaped inside, hidden by the closed lid: a low mound along the chest.
    gold = P.lathe("gold", rng, [(0.0, 0.27), (0.03, 0.25), (0.07, 0.18), (0.1, 0.08), (0.11, 0.0)], sides=14, jitter=0.06,
                   location=(0.0, 0.0, height - 0.02))
    gold.scale = (1.6, 0.95, 1.0)
    P.bake_transform(gold)
    body.append(paint(gold, "gold"))
    body_object = P.join(body, "Body")
    P.flat_shade(body_object)
    # The lid, built around its hinge (the back top edge) so it swings about its own x axis.
    hinge = Vector((0.0, depth * 0.5, height))
    lid = [paint(half_cylinder("lid", LID_RADIUS, width, location=(0.0, -LID_RADIUS, 0.0)), "wood")]
    for x in (-0.34, 0.34):
        # Its flat side just inside the lid's, so the two never flicker against each other.
        lid.append(paint(half_cylinder(f"lid_band_{x}", LID_RADIUS + 0.012, 0.07, location=(x, -LID_RADIUS, 0.003)), "iron"))
    lid.append(paint(P.block("hasp", (0.05, 0.012, 0.07), rng, jitter=0.0, bevel_width=0.008,
                             location=(0.0, -2.0 * LID_RADIUS - 0.012, 0.02)), "iron"))
    lid_object = P.join(lid, "Lid")
    P.bake_transform(lid_object)
    P.flat_shade(lid_object)
    lid_object.location = hinge
    return [body_object, lid_object]


def build_urn(name):
    """A clay urn turned from its profile, with a darker painted band and a dark mouth."""
    look = URNS[name]
    profile = look["profile"]
    body = paint(P.lathe(name, rng, profile, sides=16, jitter=0.015, cap_top=False), "clay")
    band_height, band_width = look["band"]
    radius = max(r for h, r in profile if abs(h - band_height) < 0.12) + 0.006
    band = paint(P.lathe(f"{name}_band", rng, [(band_height - band_width * 0.5, radius), (band_height + band_width * 0.5, radius)],
                         sides=16, jitter=0.0, cap_top=False), "clay_dark")
    top = profile[-1][0]
    mouth = paint(P.lathe(f"{name}_mouth", rng, [(top - 0.016, look["mouth"]), (top - 0.012, look["mouth"])], sides=16,
                          jitter=0.0), "clay_dark")
    urn = P.join([body, band, mouth], name)
    for polygon in urn.data.polygons:
        polygon.use_smooth = True
    return [urn]


def build_potion():
    """A round-bellied flask of red glass, stoppered with a cork under a ring of iron."""
    flask = paint(P.lathe("potion_flask", rng, [(0.0, 0.03), (0.02, 0.075), (0.07, 0.095), (0.12, 0.085), (0.16, 0.05),
                                                (0.19, 0.026), (0.24, 0.026), (0.25, 0.031)], sides=16, jitter=0.0), "glass_red")
    ring = paint(P.lathe("potion_ring", rng, [(0.2, 0.03), (0.22, 0.03)], sides=16, jitter=0.0, cap_top=False), "iron")
    cork = paint(P.lathe("potion_cork", rng, [(0.235, 0.022), (0.29, 0.025), (0.3, 0.02)], sides=12, jitter=0.0), "wood")
    potion = P.join([flask, ring, cork], "Potion")
    for polygon in potion.data.polygons:
        polygon.use_smooth = True
    return [potion]


def build_helm():
    """A kettle helm: a rounded iron dome over a wide brim, with a band of rivets."""
    dome = P.lathe("helm_dome", rng, [(0.0, 0.17), (0.06, 0.172), (0.14, 0.158), (0.21, 0.122), (0.26, 0.07), (0.285, 0.022),
                                      (0.29, 0.0)], sides=20, jitter=0.0)
    brim = P.lathe("helm_brim", rng, [(0.0, 0.17), (0.0, 0.27), (0.016, 0.27), (0.03, 0.17)], sides=20, jitter=0.0)
    band = P.lathe("helm_band", rng, [(0.05, 0.176), (0.075, 0.176)], sides=20, jitter=0.0, cap_top=False)
    rivets = [P.block(f"rivet_{k}", (0.012, 0.012, 0.012), rng, jitter=0.0, bevel_width=0.004,
                      location=(math.cos(k * math.tau / 10) * 0.178, math.sin(k * math.tau / 10) * 0.178, 0.062)) for k in range(10)]
    helm = P.join([paint(dome, "iron"), paint(brim, "iron"), paint(band, "iron")] + [paint(r, "iron") for r in rivets], "Helm")
    for polygon in helm.data.polygons:
        polygon.use_smooth = True
    return [helm]


def build_breastplate():
    """A breastplate lying on its back: a curved plate with a rolled collar, shoulder guards and a belt."""
    plate = paint(half_cylinder("plate", 0.2, 0.46, location=(0.0, 0.0, 0.0)), "iron")
    plate.rotation_euler = Euler((0.0, 0.0, math.pi * 0.5))
    collar = paint(P.block("collar", (0.13, 0.035, 0.025), rng, jitter=0.0, bevel_width=0.012, location=(0.0, 0.24, 0.16)), "iron")
    shoulders = [paint(half_cylinder(f"shoulder_{side}", 0.09, 0.16, location=(side * 0.25, 0.14, 0.02)), "iron") for side in (-1, 1)]
    belt = paint(P.block("belt", (0.2, 0.03, 0.02), rng, jitter=0.0, bevel_width=0.008, location=(0.0, -0.21, 0.12)), "leather")
    breastplate = P.join([plate, collar, belt] + shoulders, "Breastplate")
    P.bake_transform(breastplate)
    return [breastplate]


def build_boots():
    """A pair of leather boots, one standing, one fallen on its side."""
    parts = []
    for side, tilt in ((-1, 0.0), (1, 1.35)):
        foot = P.block(f"boot_foot_{side}", (0.06, 0.13, 0.045), rng, jitter=0.0, bevel_width=0.025,
                       location=(side * 0.1, 0.03, 0.045), rotation=(0.0, tilt, 0.0))
        shaft = P.block(f"boot_shaft_{side}", (0.06, 0.06, 0.12), rng, jitter=0.0, bevel_width=0.02,
                        location=(side * 0.1 + (0.12 if tilt else 0.0), -0.06, 0.15 if not tilt else 0.06),
                        rotation=(0.0, tilt, 0.0))
        cuff = P.block(f"boot_cuff_{side}", (0.07, 0.07, 0.02), rng, jitter=0.0, bevel_width=0.01,
                       location=(side * 0.1 + (0.24 if tilt else 0.0), -0.06, 0.27 if not tilt else 0.06), rotation=(0.0, tilt, 0.0))
        parts += [paint(foot, "leather"), paint(shaft, "leather"), paint(cuff, "iron")]
    return [P.join(parts, "Boots")]


def build_sword():
    """A sword lying flat: steel blade, iron guard, leather grip and a gold pommel."""
    parts = [paint(P.block("blade", (0.42, 0.032, 0.007), rng, jitter=0.0, bevel_width=0.004, location=(0.18, 0.0, 0.03)), "iron"),
             paint(P.block("guard", (0.025, 0.12, 0.02), rng, jitter=0.0, bevel_width=0.008, location=(-0.26, 0.0, 0.03)), "iron"),
             paint(P.block("grip", (0.09, 0.02, 0.02), rng, jitter=0.0, bevel_width=0.006, location=(-0.37, 0.0, 0.03)), "leather"),
             paint(P.block("pommel", (0.03, 0.03, 0.03), rng, jitter=0.0, bevel_width=0.01, location=(-0.48, 0.0, 0.03)), "gold")]
    return [P.join(parts, "Sword")]


def build_amulet():
    """An amulet: a gold ring of chain around a setting with a red stone."""
    chain = paint(P.lathe("chain", rng, [(0.0, 0.15), (0.0, 0.17), (0.015, 0.17), (0.015, 0.15)], sides=20, jitter=0.0), "gold")
    setting = paint(P.lathe("setting", rng, [(0.0, 0.07), (0.03, 0.065)], sides=12, jitter=0.0, location=(0.0, -0.2, 0.0)), "gold")
    gem = paint(P.lathe("gem", rng, [(0.02, 0.05), (0.05, 0.03), (0.06, 0.0)], sides=8, jitter=0.0, location=(0.0, -0.2, 0.0)), "glass_red")
    return [P.join([chain, setting, gem], "Amulet")]


def export(name, objects):
    path = EXPORT % name
    os.makedirs(os.path.dirname(path), exist_ok=True)
    P.export_gltf(objects, path)
    print("EXPORTED", path)


def build_all():
    P.reset_scene()
    built = {"chest": build_chest()}
    for name in URNS:
        built[name] = build_urn(name)
    built["potion"] = build_potion()
    built["helm"] = build_helm()
    built["breastplate"] = build_breastplate()
    built["boots"] = build_boots()
    built["sword"] = build_sword()
    built["amulet"] = build_amulet()
    return built


def render(folder, built):
    """The props side by side: the chest closed and a copy with its lid open, then the urns."""
    os.makedirs(folder, exist_ok=True)
    body, lid = built["chest"]
    bpy.ops.object.select_all(action='DESELECT')
    for obj in (body, lid):
        obj.select_set(True)
    bpy.context.view_layer.objects.active = body
    bpy.ops.object.duplicate(linked=True)
    open_lid = next(obj for obj in bpy.context.selected_objects if obj.name.startswith("Lid"))
    for obj in bpy.context.selected_objects:
        obj.location.x += 1.4
    open_lid.rotation_euler = Euler((math.radians(-105.0), 0.0, 0.0))
    for index, name in enumerate(URNS):
        built[name][0].location = (2.9 + index * 0.75, 0.0, 0.0)
    for index, name in enumerate(["potion", "helm", "breastplate", "boots", "sword", "amulet"]):
        built[name][0].location = (5.1 + index * 0.7, 0.0, 0.0)
    scene = bpy.context.scene
    world = bpy.data.worlds.new("studio")
    world.node_tree.nodes['Background'].inputs['Color'].default_value = (0.78, 0.77, 0.75, 1.0)
    world.node_tree.nodes['Background'].inputs['Strength'].default_value = 0.9
    scene.world = world
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", 'SUN'))
    sun.data.energy = 3.0
    sun.rotation_euler = Euler((math.radians(45), 0, math.radians(-25)))
    scene.collection.objects.link(sun)
    scene.render.engine = 'BLENDER_EEVEE'
    scene.view_settings.view_transform = 'Standard'
    camera = bpy.data.objects.new("camera", bpy.data.cameras.new("camera"))
    camera.data.type = 'ORTHO'
    camera.data.ortho_scale = 9.5
    # From the game camera's angle (55 degrees down), looking north.
    camera.location = (4.0, -7.0, 10.0)
    camera.rotation_euler = Euler((math.radians(35), 0, 0))
    scene.collection.objects.link(camera)
    scene.camera = camera
    scene.render.resolution_x = 1400
    scene.render.resolution_y = 700
    scene.render.filepath = os.path.join(folder, "props.png")
    bpy.ops.render.render(write_still=True)


def main():
    built = build_all()
    if "--export" in sys.argv:
        export("chest", built["chest"])
        for name in list(URNS) + ["potion", "helm", "breastplate", "boots", "sword", "amulet"]:
            export(name, built[name])
    if "--render" in sys.argv:
        render(sys.argv[sys.argv.index("--render") + 1], built)


if __name__ == "__main__":
    main()
