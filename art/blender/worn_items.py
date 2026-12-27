"""The armor the hero finds, as it lies on the ground and shows in its icon: his own clothes
(hero_coat.py, hero_armor.py) taken off him, so an item looks like what he'll be wearing.

They come from the hero as the last whole export left him (hero.DRESSED; run hero.py --export first),
hang the way they do on a man with his arms down, and share his textures (models/hero). items.py asks
for them by the item's name and exports or renders them with the rest.
"""
import json
import math
import os

import bpy
from mathutils import Matrix, Vector

import hero as H
import hero_gear as G
import painted as P

# The hero's meshes each item is made of (all those of hero_gear.LOOKS that are its own), and how many
# triangles the model on the ground has.
PIECES = {
    "Circlet": (("Circlet",), 1300), "Cap": (("Cap",), 2400), "Coif": (("Coif",), 2000), "Warhat": (("Warhat",), 1800), "Helm": (("Helm",), 1700),
    "Barbute": (("Barbute",), 1900), "Sallet": (("Sallet",), 2200), "Greathelm": (("Greathelm",), 2200), "Hornhelm": (("Hornhelm",), 2600),
    "Wolfhead": (("Wolfhead",), 3600),
    "Tunic": (G.TUNIC, 5000), "Gambeson": (["Gambeson"], 4200), "Robe": (["Robe", "Robe_Skirts"] + G.SASH, 5200),
    "Furs": (("Furs", "Furs_Back"), 5200), "Brigandine": (["Brigandine"] + G.shoulders("Brigandine"), 5200),
    "Scalemail": (["Scalemail"] + G.shoulders("Scalemail"), 4200), "Hauberk": (["Mail"] + G.shoulders("Mail"), 3600),
    "Lamellar": (["Lamellar"] + G.shoulders("Lamellar"), 4200), "Cuirass": (["Cuirass"] + G.shoulders("Cuirass"), 4600),
    "Plate": (["Plate", "Plate_Back"] + G.shoulders("Plate"), 5200),
    "Bracers": (("Bracers",), 1600), "Gloves": (("Gloves",), 2200), "Cuffs": (("Cuffs", "Cuffs_Elbows"), 3000),
    "Vambraces": (("Vambraces", "Vambraces_Elbows"), 2400), "Gauntlets": (("Gauntlets",), 3400),
    "Boots": (("Boots",), 2400), "Furboots": (("Furboots",), 4200), "Greaves": (("Greaves",), 2400), "Treads": (("Treads",), 2200),
    "Sabatons": (("Sabatons",), 3200),
    "Cloak": (("Cape", "Pelt"), 5200), "Mantle": (("Mantle",), 4600), "Drape": (("Drape",), 4400), "Shroud": (("Shroud",), 5200),
    "Bearskin": (("Bearskin",), 5600),
}
# What comes in pairs for his arms: shown side by side, the backs of the hands to the front.
GLOVES = ("Bracers", "Gloves", "Cuffs", "Vambraces", "Gauntlets")
# The ones of navy wool.
NAVY_PIECES = ("Cape", "Coat", "Skirts")
# The arms brought down from the rest pose's T: bone, axis, degrees (his left; the right mirrors it).
ARMS_DOWN = (("clavicle", 'Y', 6.0), ("upperarm", 'Y', 62.0), ("lowerarm", 'X', -14.0))


def _hang(rig):
    """Lets the hero's arms hang."""
    rig.animation_data_clear()
    rig.data.pose_position = 'POSE'
    for bone in rig.pose.bones:
        bone.matrix_basis = Matrix()
    for side, sign in (("_l", 1.0), ("_r", -1.0)):
        for name, axis, degrees in ARMS_DOWN:
            bpy.context.view_layer.update()
            bone = rig.pose.bones[name + side]
            turn = Matrix.Rotation(math.radians(degrees * (sign if axis == 'Y' else 1.0)), 4, axis)
            bone.matrix = Matrix.Translation(bone.head) @ turn @ Matrix.Translation(-bone.head) @ bone.matrix
    bpy.context.view_layer.update()


def _paired(item):
    """Sets a pair taken off his stretched-out arms side by side, upright, leaning a little apart."""
    points = [vertex.co for vertex in item.data.vertices]
    middle = Vector((0.0, sum(p.y for p in points) / len(points), sum(p.z for p in points) / len(points)))
    wide = max(p.y for p in points) - min(p.y for p in points)
    for vertex in item.data.vertices:
        side = 1.0 if vertex.co.x > 0.0 else -1.0
        # Along the arm becomes up; the back of the hand turns to the front, its thumb to the other hand.
        p = vertex.co - middle
        upright = Vector((-side * p.y - side * wide * 0.56, -p.z, side * p.x))
        vertex.co = Matrix.Rotation(math.radians(-side * 9.0), 3, 'Y') @ (upright - Vector((0.0, 0.0, 0.5))) + Vector((0.0, 0.0, 0.5))
    item.data.update()


def build(name, light=True):
    """The item as one mesh standing on the ground at the origin, facing -Y; light: with only the
    triangles the game needs."""
    bpy.ops.wm.open_mainfile(filepath=H.DRESSED)
    names, triangles = PIECES[name]
    rig = bpy.data.objects["Hero"]
    if name in GLOVES:
        rig.animation_data_clear()
        rig.data.pose_position = 'REST'
        bpy.context.view_layer.update()
    else:
        _hang(rig)
    graph = bpy.context.evaluated_depsgraph_get()
    laid = []
    for piece in names:
        worn = bpy.data.objects[piece]
        mesh = bpy.data.meshes.new_from_object(worn.evaluated_get(graph), preserve_all_data_layers=True, depsgraph=graph)
        mesh.transform(worn.matrix_world)
        obj = bpy.data.objects.new(piece, mesh)
        bpy.context.scene.collection.objects.link(obj)
        obj.vertex_groups.clear()
        laid.append(obj)
    for obj in list(bpy.data.objects):
        if obj not in laid:
            bpy.data.objects.remove(obj)
    item = P.join(laid, name)
    item.data.name = name
    if name in GLOVES:
        _paired(item)
    if light:
        now = sum(len(polygon.vertices) - 2 for polygon in item.data.polygons)
        if now > triangles:
            modifier = item.modifiers.new("Light", 'DECIMATE')
            modifier.ratio = triangles / now
            P.select_only(item)
            bpy.ops.object.modifier_apply(modifier=modifier.name)
    points = [vertex.co for vertex in item.data.vertices]
    low = Vector([min(p[k] for p in points) for k in range(3)])
    high = Vector([max(p[k] for p in points) for k in range(3)])
    item.data.transform(Matrix.Translation(-Vector(((low.x + high.x) / 2.0, (low.y + high.y) / 2.0, low.z))))
    return item


def share_textures(path):
    """Points an exported item at the hero's own textures instead of the copies beside it."""
    with open(path) as file:
        text = file.read()
    for image in json.loads(text)["images"]:
        text = text.replace('"uri":"%s"' % image["uri"], '"uri":"../hero/%s"' % image["uri"])
        copy = os.path.join(os.path.dirname(path), image["uri"])
        if os.path.exists(copy):
            os.remove(copy)
    with open(path, "w") as file:
        file.write(text)


def lit_for_icon(item, bright=2.6, navy=1.5):
    """The game's lights are strong and the clothes dyed dark for them; an icon has to show them
    without. The navy is dyed bluer than it looks there, so it needs less."""
    for material in item.data.materials:
        nodes, links = material.node_tree.nodes, material.node_tree.links
        shader = nodes['Principled BSDF']
        link = next(link for link in links if link.to_socket == shader.inputs['Base Color'])
        more = nodes.new('ShaderNodeMix')
        more.data_type = 'RGBA'
        more.blend_type = 'MULTIPLY'
        more.inputs[0].default_value = 1.0
        links.new(link.from_socket, more.inputs[6])
        light = navy if material.name.split(".")[0].removeprefix("Gear_") in NAVY_PIECES else bright
        more.inputs[7].default_value = (light, light, light, 1.0)
        links.new(more.outputs[2], shader.inputs['Base Color'])
