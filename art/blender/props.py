"""Props the hero breaks, opens or picks up in the Ash Fortress: a treasure chest whose lid swings
open on its hinge (separate Body and Lid objects, the lid's origin on the hinge), built of real
boards strapped in iron, with coins heaped inside; a small heap of coins; three clay urns (a tall
amphora, a squat pot and a jar) and a healing potion (a flask of red under a neck of clear glass).
(The items that drop are built by items.py.) Shapes only: each part carries a material name (planks,
wood, iron, gold, clay, clay_dark, glass, glass_red) that the game swaps for its own materials
(scripts/world/prop_look.gd), so the props match the fortress; the chest and the coins also wear
their shade in their vertex colors (camp_kit.py).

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
from mathutils import Euler, Matrix, Vector

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import camp_kit as C  # noqa: E402
import painted as P  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
EXPORT = os.path.join(ROOT, "models", "props", "%s.gltf")

# Preview colors only; the game uses its own materials by these names.
COLORS = {"wood": (0.42, 0.28, 0.17), "iron": (0.2, 0.2, 0.22), "gold": (1.0, 0.72, 0.25),
          "clay": (0.62, 0.34, 0.22), "clay_dark": (0.22, 0.11, 0.07), "glass_red": (0.7, 0.05, 0.05),
          "leather": (0.3, 0.18, 0.1), "planks": (0.42, 0.28, 0.17), "glass": (0.75, 0.8, 0.8)}

# The chest: its body (m: width along x, depth along y, height) and the lid's radius (half the depth).
CHEST_SIZE = (1.0, 0.62, 0.48)
LID_RADIUS = CHEST_SIZE[1] * 0.5
# Its boards and iron, darker than the camp's: oiled oak.
WORN = (0.5, 0.36, 0.27)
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
    if name.startswith("glass"):
        principled.inputs['Alpha'].default_value = 0.8 if name == "glass_red" else 0.35
    principled.inputs['Roughness'].default_value = 0.45 if name in ("iron", "gold") else 0.85
    return mat


def paint(obj, name):
    obj.data.materials.clear()
    obj.data.materials.append(material(name))
    return obj


def coin(at, turn, radius=0.036, sides=9):
    """A struck coin: a thin disc with a raised rim."""
    thick = radius * 0.13
    shade = rng.uniform(0.72, 1.0)
    return C.lathe([(0.0, -thick), (radius, -thick), (radius, thick), (radius * 0.84, thick), (radius * 0.78, thick * 0.4), (0.0, thick * 0.4)],
                   at, "gold", sides, (shade, shade * rng.uniform(0.9, 1.0), shade * rng.uniform(0.75, 1.0)), turn)


def scattered(at, up, lean, radius=0.036):
    """How a coin lies there: on a slope facing up, tipped off it by about lean."""
    up = (Vector(up) + Vector((rng.gauss(0.0, lean), rng.gauss(0.0, lean), 0.0))).normalized()
    return coin(at, up.to_track_quat('Z', 'Y').to_matrix(), radius)


def build_coins():
    """What the dead and the chests drop: a small spill of coins, three high in the middle."""
    parts = []
    for _ in range(20):
        a, away = rng.uniform(0.0, math.tau), 0.2 * rng.random() ** 0.75
        parts.append(scattered((math.cos(a) * away, math.sin(a) * away, 0.01 + 0.07 * max(0.0, 1.0 - away / 0.15)), (0.0, 0.0, 1.0), 0.22, 0.045))
    parts.append(coin((0.1, -0.06, 0.035), Matrix.Rotation(1.1, 3, 'X'), 0.045))
    coins = C.join(parts, "Coins")
    C.shade(coins, 0.6)
    return [coins]


def build_chest():
    """Body: boards round the sides between iron corners, two straps, a lock plate, runners under it and
    coins heaped inside. Lid: staves bent over in a barrel, its ends closed by boards, the straps running
    on over it, hinged along the back edge."""
    width, depth, height = CHEST_SIZE
    thick, foot = 0.035, 0.05
    tall = (height - foot) / 3.0
    parts = [C.board((-width * 0.5 + 0.03, side * (depth * 0.5 - 0.08), foot * 0.5), (width * 0.5 - 0.03, side * (depth * 0.5 - 0.08), foot * 0.5), 0.09, foot)
             for side in (-1, 1)]
    for row in range(3):
        z = foot + tall * (row + 0.5)
        for side in (-1, 1):
            y, x = side * (depth - thick) * 0.5, side * (width - thick) * 0.5
            parts.append(C.board((-width * 0.5, y, z), (width * 0.5, y, z), tall - 0.006, thick, roll=math.pi * 0.5, wear=0.008))
            parts.append(C.board((x, -depth * 0.5 + thick, z), (x, depth * 0.5 - thick, z), tall - 0.006, thick, roll=math.pi * 0.5, wear=0.008))
    parts.append(C.board((-width * 0.5 + thick, 0.0, foot + 0.01), (width * 0.5 - thick, 0.0, foot + 0.01), depth - 2.0 * thick, 0.02))
    # Iron: an angle on every corner, two straps front, back and under, their rivets, the lock.
    for sx in (-1, 1):
        for sy in (-1, 1):
            x, y = sx * (width * 0.5 + 0.004), sy * (depth * 0.5 + 0.004)
            parts.append(C.bar((x, y - sy * 0.035, foot), (x, y - sy * 0.035, height), 0.012, 0.08))
            parts.append(C.bar((x - sx * 0.035, y, foot), (x - sx * 0.035, y, height), 0.08, 0.012))
        for sy in (-1, 1):
            parts.append(C.bar((sx * 0.27, sy * (depth * 0.5 + 0.005), foot - 0.01), (sx * 0.27, sy * (depth * 0.5 + 0.005), height), 0.065, 0.014))
            for k in range(3):
                parts.append(C.lathe([(0.0, 0.014), (0.009, 0.01), (0.013, 0.0)], (sx * 0.27, sy * (depth * 0.5 + 0.011), foot + tall * (k + 0.5)), "iron", 6,
                                     turn=Matrix.Rotation(sy * -math.pi * 0.5, 3, 'X')))
    parts.append(C.bar((0.0, -depth * 0.5 - 0.008, height - 0.17), (0.0, -depth * 0.5 - 0.008, height - 0.01), 0.15, 0.022))
    for part in parts:
        C.tint_where(part, lambda p: 1.0, WORN)
        C.weather(part, 0.16, 0.5, 2.4)
    # The coins: a mound of them under a skin of loose ones.
    inside_x, inside_y, low = width * 0.5 - thick - 0.03, depth * 0.5 - thick - 0.03, height - 0.15
    parts.append(C.dye(P.lathe("mound", rng, [(0.0, 1.0), (0.05, 0.92), (0.1, 0.6), (0.125, 0.0)], sides=16, jitter=0.02), "gold", (0.45, 0.38, 0.28)))
    parts[-1].data.transform(Matrix.Translation((0.0, 0.0, low)) @ Matrix.Diagonal((inside_x, inside_y, 1.0, 1.0)))
    for _ in range(150):
        a, away = rng.uniform(0.0, math.tau), math.sqrt(rng.random())
        x, y = math.cos(a) * away, math.sin(a) * away
        parts.append(scattered((x * inside_x, y * inside_y, low + 0.128 - 0.1 * away ** 2.2), (x * 0.5, y * 0.8, 1.0), 0.3))
    body = C.join(parts, "Body")
    C.shade(body, 0.8)

    # The lid, built around its hinge (the back top edge) so it swings about its own x axis.
    staves, middle, parts = 7, Vector((0.0, -LID_RADIUS, 0.0)), []

    def around(angle, radius):
        return middle + Vector((0.0, -math.cos(angle) * radius, math.sin(angle) * radius))
    for k in range(staves):
        angle = math.pi * (k + 0.5) / staves
        at = around(angle, LID_RADIUS - thick * 0.5)
        broad = 2.0 * (LID_RADIUS - thick * 0.25) * math.sin(math.pi * 0.5 / staves)
        parts.append(C.board((-width * 0.5, at.y, at.z), (width * 0.5, at.y, at.z), broad, thick, roll=math.pi * 0.5 - angle, wear=0.007))
    for side in (-1, 1):
        for row in range(3):
            z = LID_RADIUS * (row + 0.5) / 3.3
            half = math.sqrt(max((LID_RADIUS - thick) ** 2 - (z + LID_RADIUS / 7.0) ** 2, 0.003))
            parts.append(C.board((side * (width * 0.5 - 0.03), -LID_RADIUS - half, z), (side * (width * 0.5 - 0.03), -LID_RADIUS + half, z), LID_RADIUS / 3.4, 0.03,
                                 roll=math.pi * 0.5))
        for x, broad in ((0.27, 0.065), (width * 0.5 - 0.035, 0.08)):
            for k in range(10):
                a, b = around(math.pi * k / 10, LID_RADIUS + 0.004), around(math.pi * (k + 1) / 10, LID_RADIUS + 0.004)
                parts.append(C.bar((side * x, a.y, a.z), (side * x, b.y, b.z), broad, 0.014))
    hasp = around(0.0, LID_RADIUS + 0.014)
    parts.append(C.bar(hasp + Vector((0.0, 0.0, 0.07)), hasp - Vector((0.0, 0.0, 0.06)), 0.055, 0.014))
    for part in parts:
        C.tint_where(part, lambda p: 1.0, WORN)
        C.weather(part, 0.0, 0.5, 2.4)
    lid = C.join(parts, "Lid")
    C.shade(lid, 0.6, level=-3.0)
    lid.location = Vector((0.0, depth * 0.5, height))
    return [body, lid]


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
    """A round-bellied flask, red to its shoulders and clear glass above, corked under a ring of iron."""
    flask = paint(P.lathe("potion_flask", rng, [(0.0, 0.03), (0.02, 0.075), (0.07, 0.095), (0.12, 0.085), (0.135, 0.074)], sides=20, jitter=0.0), "glass_red")
    neck = paint(P.lathe("potion_neck", rng, [(0.134, 0.076), (0.16, 0.05), (0.19, 0.026), (0.24, 0.026), (0.25, 0.031)], sides=20, jitter=0.0), "glass")
    ring = paint(P.lathe("potion_ring", rng, [(0.2, 0.03), (0.22, 0.03)], sides=16, jitter=0.0, cap_top=False), "iron")
    cork = paint(P.lathe("potion_cork", rng, [(0.235, 0.022), (0.29, 0.025), (0.3, 0.02)], sides=12, jitter=0.0), "wood")
    potion = P.join([flask, neck, ring, cork], "Potion")
    for polygon in potion.data.polygons:
        polygon.use_smooth = True
    return [potion]


def export(name, objects):
    path = EXPORT % name
    os.makedirs(os.path.dirname(path), exist_ok=True)
    if "Color" in objects[0].data.color_attributes:
        C.save(objects, path)
    else:
        P.export_gltf(objects, path)
    print("EXPORTED", path, sum(len(p.vertices) - 2 for obj in objects for p in obj.data.polygons), "triangles")


def build_all():
    P.reset_scene()
    built = {"chest": build_chest(), "coins": build_coins()}
    for name in URNS:
        built[name] = build_urn(name)
    built["potion"] = build_potion()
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
    for index, name in enumerate(["potion", "coins"]):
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
        # Named props only, or all of them.
        for name in [arg for arg in sys.argv if arg in built] or built:
            export(name, built[name])
    if "--render" in sys.argv:
        render(sys.argv[sys.argv.index("--render") + 1], built)


if __name__ == "__main__":
    main()
