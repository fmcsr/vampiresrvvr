"""The skeleton horde: skeletons with human proportions on the hero's rig (the Universal Animation
Library's), so they play the same library's clips. Each part is a chunky shape bound whole to one
bone; the parts are joined, painted and baked into one texture like the kit pieces, and the eyes are
a separate glowing surface. Three types: the soldier (sword and round shield), the rogue (two
daggers, old brown bones) and the Bone Giant (great axe, bronze helm and pauldron; scaled up in the
game). The finger bones are dropped: the hands are single pieces, and the horde animates faster.

Needs the Universal Animation Library in art/sources/quaternius/ (see art/README.md).

blender --background --factory-startup --python art/blender/skeleton.py -- [--export] [--render <folder>]
--export writes models/skeletons/<type>.gltf with its .bin and painted texture and the clips the
horde plays (CLIPS). --render renders the three types beside the hero (front and from the game camera).
"""
import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import mocap  # noqa: E402
import painted as P  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SOURCES = os.path.join(ROOT, "art", "sources", "quaternius", "animation_library")
LIBRARIES = [os.path.join(SOURCES, name) for name in ("UAL1_Standard.glb", "UAL2_Standard.glb")]
EXPORT = os.path.join(ROOT, "models", "skeletons", "%s.gltf")
BUILD = os.path.join(ROOT, "art", "build", "skeletons")
HERO = os.path.join(ROOT, "models", "hero", "hero.gltf")
TEXTURE_SIZE = 1024

# The clips the horde plays: game name: library clip.
CLIPS = {
    "Walk": "Jog_Fwd_Loop",
    "Guard": "Sword_Idle",
    "Slash": "Sword_Regular_A",
    "Cut": "Sword_Regular_B",
    "Heavy": "Sword_Attack",
    "Death": "Death01",
    "Rise": "LayToIdle",
}
# Walks from motion capture (100STYLE, see mocap.py): game name: (style, move, which cycle). The
# soldier jogs and the Bone Giant stomps along like a tensed-up strongman.
MOCAP = {
    "Jog": ("Neutral", "FR", "fastest"),
    "Stomp": ("Heavyset", "FW", "fastest"),
}
FINGERS = ("index_", "middle_", "pinky_", "ring_", "thumb_")
# Each type: its bones' colors, its eyes' glow and what it carries.
TYPES = {
# bulk: how thick its bones are.
    "skeleton_soldier": {"bones": P.BONE, "eyes": (0.45, 0.85, 1.0), "gear": ["sword", "shield"], "bulk": 1.0},
    "skeleton_rogue": {"bones": P.OLD_BONE, "eyes": (1.0, 0.3, 0.22), "gear": ["dagger_r", "dagger_l"], "bulk": 0.9},
    "bone_giant": {"bones": P.BONE, "eyes": (1.0, 0.6, 0.18), "gear": ["axe", "helm", "pauldron"], "bulk": 1.45},
}

rng = random.Random(23)


def import_gltf(path):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    return [obj for obj in bpy.data.objects if obj not in before]


def load_rig():
    """The library's armature without its mannequin and finger bones; the library's clips stay as
    actions."""
    for path in LIBRARIES:
        for obj in import_gltf(path):
            if obj.type == 'MESH':
                bpy.data.objects.remove(obj)
    armatures = [obj for obj in bpy.data.objects if obj.type == 'ARMATURE']
    rig = armatures[0]
    for extra in armatures[1:]:
        bpy.data.objects.remove(extra)
    rig.name = "Rig"
    P.select_only(rig)
    bpy.ops.object.mode_set(mode='EDIT')
    for bone in list(rig.data.edit_bones):
        if bone.name.startswith(FINGERS):
            rig.data.edit_bones.remove(bone)
    bpy.ops.object.mode_set(mode='OBJECT')
    return rig


class Builder:
    """Collects the parts: each one a mesh object placed in the rig's rest pose, bound whole to
    one bone, with its palette."""

    def __init__(self, rig, palettes, bulk=1.0):
        self.rig = rig
        self.palettes = palettes
        self.bulk = bulk
        self.parts = []
        self.materials = {}

    def at(self, bone):
        return self.rig.matrix_world @ self.rig.data.bones[bone].head_local

    def frame(self, bone):
        """The bone's rest transform in the world (at its head, Y along the bone)."""
        return self.rig.matrix_world @ self.rig.data.bones[bone].matrix_local

    def length(self, bone):
        return self.rig.data.bones[bone].length

    def add(self, obj, bone, palette="bones", weapon=False):
        self.parts.append((obj, bone, palette, weapon))
        return obj

    def material(self, palette):
        if palette not in self.materials:
            self.materials[palette] = P.painted("skeleton_" + palette, self.palettes[palette])
        return self.materials[palette]

    def shaft(self, name, a, b, radius, bone, sides=7):
        """A bone between two points, knobbed at both ends."""
        a, b = Vector(a), Vector(b)
        length = (b - a).length
        radius *= self.bulk
        profile = [(0.0, radius * 1.45), (length * 0.12, radius), (length * 0.88, radius * 0.92), (length, radius * 1.35)]
        obj = P.lathe(name, rng, profile, sides, 0.04, 0.0, a)
        obj.rotation_euler = Vector((0.0, 0.0, 1.0)).rotation_difference((b - a).normalized()).to_euler()
        return self.add(obj, bone)

    def knob(self, name, at, size, bone, palette="bones"):
        size *= self.bulk
        return self.add(P.rock(name, rng, size, location=at, flatten=1.0, squash=(0.85, 1.15, 0.85, 1.1)), bone, palette)

    def block(self, name, half, at, bone, palette="bones", rotation=(0.0, 0.0, 0.0), weapon=False):
        bevel = min(half) * 0.35
        return self.add(P.block(name, half, rng, jitter=min(half) * 0.08, bevel_width=bevel, location=at,
                rotation=rotation), bone, palette, weapon)


def arc(name, rx, ry, thickness, start, end, segments=12):
    """A bent bar (a rib): part of an ellipse rx by ry around the origin in the XY plane, from angle
    start to end (degrees, 0 = +X, counter-clockwise), thickness wide."""
    bm = bmesh.new()
    rings = []
    half = thickness * 0.5
    for k in range(segments + 1):
        t = math.radians(start + (end - start) * k / segments)
        point = Vector((rx * math.cos(t), ry * math.sin(t), 0.0))
        out = Vector((math.cos(t) / rx, math.sin(t) / ry, 0.0)).normalized()
        up = Vector((0.0, 0.0, 1.0))
        rings.append([bm.verts.new(point + out * dx + up * dz) for dx, dz in ((-half, -half), (half, -half), (half, half), (-half, half))])
    for k in range(segments):
        for i in range(4):
            bm.faces.new((rings[k][i], rings[k][(i + 1) % 4], rings[k + 1][(i + 1) % 4], rings[k + 1][i]))
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return P.mesh_object(name, bm)


def build_body(b):
    """Skull, spine, ribs, pelvis, arms and legs. The skeleton faces -Y, like the rig."""
    head = b.at("Head")
    neck = b.at("neck_01")
    # Skull: a dome, longer front to back, with a jaw and cheekbones; eyes go in later.
    skull = P.lathe("skull", rng, [(0.0, 0.066), (0.035, 0.094), (0.1, 0.112), (0.16, 0.098), (0.205, 0.058), (0.222, 0.0)],
            10, 0.03, 0.0, head + Vector((0.0, -0.01, 0.02)))
    skull.scale = (1.0, 1.18, 1.0)
    b.add(skull, "Head")
    b.block("jaw", (0.058, 0.04, 0.026), head + Vector((0.0, -0.075, 0.0)), "Head")
    for side in (-1, 1):
        b.block(f"cheek_{side}", (0.022, 0.03, 0.018), head + Vector((side * 0.06, -0.085, 0.07)), "Head")
    # Spine: vertebrae from the pelvis up to the skull.
    spine = [b.at("pelvis"), b.at("spine_01"), b.at("spine_02"), b.at("spine_03"), neck, head]
    owners = ["pelvis", "spine_01", "spine_02", "spine_03", "neck_01"]
    for i in range(len(spine) - 1):
        for k in range(2):
            t = (k + 0.5) / 2
            point = spine[i].lerp(spine[i + 1], t)
            b.add(P.lathe(f"vertebra_{i}_{k}", rng, [(0.0, 0.032), (0.03, 0.036), (0.05, 0.03)], 7, 0.05, 0.0,
                    point - Vector((0.0, 0.0, 0.025))), owners[i])
    # Ribs around the chest, open at the front; a sternum between them.
    chest = b.at("spine_03")
    for index, (height, rx, ry) in enumerate([(0.12, 0.13, 0.1), (0.05, 0.15, 0.11), (-0.02, 0.155, 0.115), (-0.09, 0.145, 0.105)]):
        rib = arc(f"rib_{index}", rx * b.bulk ** 0.5, ry * b.bulk ** 0.5, 0.024 * b.bulk, -62.0, 242.0)
        rib.location = chest + Vector((0.0, -0.07, height))
        rib.rotation_euler = Euler((math.radians(-18.0), 0.0, 0.0))
        b.add(rib, "spine_03" if index < 2 else "spine_02")
    b.block("sternum", (0.022, 0.016, 0.1), chest + Vector((0.0, -0.17, 0.02)), "spine_03", rotation=(math.radians(-12.0), 0.0, 0.0))
    # Pelvis: a broad bowl with hip knobs.
    pelvis = b.at("pelvis")
    b.block("pelvis", (0.1 * b.bulk, 0.05 * b.bulk, 0.04 * b.bulk), pelvis + Vector((0.0, 0.0, -0.03)), "pelvis")
    for side in (-1, 1):
        b.block(f"ilium_{side}", (0.06 * b.bulk, 0.016 * b.bulk, 0.055 * b.bulk), pelvis + Vector((side * 0.09, 0.0, 0.03)), "pelvis",
                rotation=(0.0, math.radians(side * 28.0), 0.0))
    # Arms: collarbone, upper arm, forearm, a blocky hand.
    for side in ("l", "r"):
        b.shaft(f"clavicle_{side}", b.at(f"clavicle_{side}") + Vector((0.0, -0.06, 0.0)), b.at(f"upperarm_{side}"), 0.022,
                f"clavicle_{side}")
        b.knob(f"shoulder_{side}", b.at(f"upperarm_{side}"), 0.05, f"upperarm_{side}")
        b.shaft(f"upperarm_{side}", b.at(f"upperarm_{side}"), b.at(f"lowerarm_{side}"), 0.034, f"upperarm_{side}")
        elbow = b.at(f"lowerarm_{side}")
        wrist = b.at(f"hand_{side}")
        for offset in (-0.02, 0.02):
            b.shaft(f"forearm_{side}_{offset}", elbow + Vector((0.0, offset, 0.0)), wrist + Vector((0.0, offset * 0.6, 0.0)),
                    0.02, f"lowerarm_{side}", sides=6)
        direction = (wrist - elbow).normalized()
        b.block(f"hand_{side}", (0.06, 0.045, 0.02), wrist + direction * 0.07, f"hand_{side}",
                rotation=(0.0, 0.0, math.atan2(direction.y, direction.x)))
    # Legs: thigh, shin, foot and toes.
    for side in ("l", "r"):
        b.knob(f"hipjoint_{side}", b.at(f"thigh_{side}"), 0.055, f"thigh_{side}")
        b.shaft(f"thigh_{side}", b.at(f"thigh_{side}"), b.at(f"calf_{side}"), 0.042, f"thigh_{side}")
        b.knob(f"knee_{side}", b.at(f"calf_{side}") + Vector((0.0, -0.02, 0.0)), 0.05, f"calf_{side}")
        b.shaft(f"shin_{side}", b.at(f"calf_{side}"), b.at(f"foot_{side}"), 0.034, f"calf_{side}")
        ankle = b.at(f"foot_{side}")
        ball = b.at(f"ball_{side}")
        middle = ankle.lerp(ball, 0.5)
        b.block(f"foot_{side}", (0.045 * b.bulk, 0.085, 0.035 * b.bulk), Vector((middle.x, middle.y, 0.045 * b.bulk)), f"foot_{side}")
        b.block(f"toes_{side}", (0.045 * b.bulk, 0.04, 0.02 * b.bulk), Vector((ball.x, ball.y - 0.04, 0.02 * b.bulk)), f"ball_{side}")


def in_hand(b, hand, turn=Matrix.Identity(4)):
    """Where something held in a hand goes, as a world matrix: in the rig's rest pose the arms point
    out to the sides with the palms down, so the fist (a little past the wrist, under the palm) holds
    a blade pointing forward (-Y); local +Z of the held thing becomes -Y. turn is applied first."""
    wrist = b.at(hand)
    outward = Vector((math.copysign(1.0, wrist.x), 0.0, 0.0))
    grip = wrist + outward * 0.075 + Vector((0.0, 0.0, -0.02))
    return Matrix.Translation(grip) @ Matrix.Rotation(math.radians(90.0), 4, 'X') @ turn


def blade(b, name, hand, length, width):
    """A sword or dagger in a hand: blade, guard, grip and pommel along the bone's +Z."""
    parts = [P.block(f"{name}_blade", (width, 0.008, length * 0.5), rng, jitter=0.0, bevel_width=0.006,
                     location=(0.0, 0.0, 0.13 + length * 0.5)),
             P.block(f"{name}_guard", (width * 3.5, 0.022, 0.022), rng, jitter=0.0, bevel_width=0.008, location=(0.0, 0.0, 0.11)),
             P.block(f"{name}_grip", (0.017, 0.017, 0.085), rng, jitter=0.0, bevel_width=0.004, location=(0.0, 0.0, 0.0)),
             P.block(f"{name}_pommel", (0.028, 0.028, 0.028), rng, jitter=0.0, bevel_width=0.008, location=(0.0, 0.0, -0.1))]
    weapon = P.join(parts, name)
    # Origin back at the grip (the joined object starts at its first part's place).
    P.bake_transform(weapon)
    weapon.matrix_world = in_hand(b, hand)
    return b.add(weapon, hand, "iron", weapon=True)


def build_gear(b, gear):
    if "sword" in gear:
        blade(b, "sword", "hand_r", 0.8, 0.032)
    if "dagger_r" in gear:
        blade(b, "dagger_r", "hand_r", 0.32, 0.028)
    if "dagger_l" in gear:
        blade(b, "dagger_l", "hand_l", 0.32, 0.028)
    if "shield" in gear:
        # A round shield strapped on the left forearm, facing away from the palm (up, in the rest pose).
        elbow, wrist = b.at("lowerarm_l"), b.at("hand_l")
        board = P.drum("shield", rng, 0.035, 0.27, 0.27, sides=12, levels=1, bulge=0.0, jitter=0.01,
                location=elbow.lerp(wrist, 0.55) + Vector((0.0, 0.0, 0.05)))
        b.add(board, "lowerarm_l", "iron", weapon=True)
        b.knob("shield_boss", elbow.lerp(wrist, 0.55) + Vector((0.0, 0.0, 0.1)), 0.06, "lowerarm_l", "iron").name = "shield_boss"
        b.parts[-1] = (b.parts[-1][0], "lowerarm_l", "iron", True)
    if "axe" in gear:
        haft = P.block("axe_haft", (0.022, 0.022, 0.62), rng, jitter=0.0, bevel_width=0.006, location=(0.0, 0.0, 0.3))
        head = P.block("axe_head", (0.2, 0.025, 0.13), rng, jitter=0.01, bevel_width=0.012, location=(0.16, 0.0, 0.78))
        spike = P.block("axe_spike", (0.05, 0.02, 0.04), rng, jitter=0.0, bevel_width=0.008, location=(-0.08, 0.0, 0.78))
        axe = P.join([haft, head, spike], "axe")
        P.bake_transform(axe)
        # The blade's edge (local +X) turned down.
        axe.matrix_world = in_hand(b, "hand_r", Matrix.Rotation(math.radians(-90.0), 4, 'Z'))
        b.add(axe, "hand_r", "iron", weapon=True)
    if "helm" in gear:
        head = b.at("Head")
        helm = P.lathe("helm", rng, [(0.0, 0.125), (0.06, 0.13), (0.14, 0.11), (0.2, 0.06), (0.235, 0.0)], 10, 0.03, 0.0,
                head + Vector((0.0, -0.01, 0.08)))
        helm.scale = (1.0, 1.15, 1.0)
        b.add(helm, "Head", "bronze", weapon=True)
        for side in (-1, 1):
            horn = P.lathe(f"horn_{side}", rng, [(0.0, 0.035), (0.08, 0.025), (0.16, 0.0)], 7, 0.02, 0.0,
                    head + Vector((side * 0.12, -0.01, 0.2)))
            horn.rotation_euler = Euler((0.0, math.radians(side * 55.0), 0.0))
            b.add(horn, "Head", "bone_dark", weapon=True)
    if "crown" in gear:
        # A gold band with spikes around the top of the skull.
        head = b.at("Head")
        band = P.drum("crown", rng, 0.07, 0.125, 0.135, sides=12, levels=1, bulge=0.0, jitter=0.01,
                location=head + Vector((0.0, -0.01, 0.16)))
        b.add(band, "Head", "gold", weapon=True)
        for k in range(6):
            angle = math.tau * k / 6
            spike = P.lathe(f"crown_spike_{k}", rng, [(0.0, 0.03), (0.09, 0.0)], 5, 0.0, 0.0,
                    head + Vector((math.cos(angle) * 0.12, -0.01 + math.sin(angle) * 0.13, 0.22)))
            b.add(spike, "Head", "gold", weapon=True)
    if "staff" in gear:
        # A tall staff with a horned skull at its top end (forward from the fist in the rest pose).
        shaft = P.block("staff_shaft", (0.025, 0.025, 0.95), rng, jitter=0.0, bevel_width=0.008, location=(0.0, 0.0, 0.25))
        top = P.rock("staff_top", rng, 0.08, location=(0.0, 0.0, 1.25), flatten=1.0)
        staff = P.join([shaft, top], "staff")
        P.bake_transform(staff)
        staff.matrix_world = in_hand(b, "hand_r")
        b.add(staff, "hand_r", "bone_dark", weapon=True)
    if "pauldron" in gear:
        shoulder = b.at("upperarm_l")
        plate = P.lathe("pauldron", rng, [(0.0, 0.14), (0.05, 0.13), (0.1, 0.08), (0.12, 0.0)], 10, 0.03, 0.0,
                shoulder + Vector((0.02, 0.0, 0.02)))
        b.add(plate, "upperarm_l", "bronze", weapon=True)


def build_eyes(b, color):
    head = b.at("Head")
    eyes = [P.rock(f"eye_{side}", rng, 0.022, location=head + Vector((side * 0.038, -0.115, 0.09)), flatten=1.0)
            for side in (-1, 1)]
    obj = P.join(eyes, "Eyes")
    P.bake_transform(obj)
    group = obj.vertex_groups.new(name="Head")
    group.add(list(range(len(obj.data.vertices))), 1.0, 'REPLACE')
    obj.data.materials.append(P.glow("SkeletonEyes", color, 4.0))
    # UVs too, so the eyes' mesh has the same arrays as the body's when the game merges them.
    P.unwrap(obj)
    return obj


def assemble(b):
    """Binds every part whole to its bone, gives it its material and joins them into one mesh."""
    objects = []
    for obj, bone, palette, weapon in b.parts:
        P.bake_transform(obj)
        group = obj.vertex_groups.new(name=bone)
        group.add(list(range(len(obj.data.vertices))), 1.0, 'REPLACE')
        if weapon:
            obj.vertex_groups.new(name="weapon").add(list(range(len(obj.data.vertices))), 1.0, 'REPLACE')
        obj.data.materials.clear()
        obj.data.materials.append(b.material(palette))
        objects.append(obj)
    body = P.join(objects, "Body")
    P.flat_shade(body)
    return body


def bake_all(obj, size, path):
    """Like painted.bake(), for a mesh with several painted materials: all go into one image."""
    P.unwrap(obj, 0.01)
    image = bpy.data.images.new(obj.name + "_paint", size, size, alpha=False)
    for material in {slot.material for slot in obj.material_slots}:
        node = material.node_tree.nodes.new('ShaderNodeTexImage')
        node.image = image
        material.node_tree.nodes.active = node
    P.select_only(obj)
    bpy.ops.object.bake(type='EMIT', margin=8, use_clear=True)
    image.filepath_raw = path
    image.file_format = 'PNG'
    image.save()
    baked = bpy.data.materials.new(os.path.splitext(os.path.basename(path))[0])
    principled = baked.node_tree.nodes.get('Principled BSDF')
    texture = baked.node_tree.nodes.new('ShaderNodeTexImage')
    texture.image = image
    baked.node_tree.links.new(texture.outputs['Color'], principled.inputs['Base Color'])
    principled.inputs['Roughness'].default_value = 1.0
    principled.inputs['Specular IOR Level'].default_value = 0.0
    obj.data.materials.clear()
    obj.data.materials.append(baked)


def split_weapons(body):
    """Moves what it carries into its own mesh (same baked material), so the game can tell."""
    group = body.vertex_groups.get("weapon")
    if group is None:
        return None
    P.select_only(body)
    bpy.ops.object.mode_set(mode='EDIT')
    mesh = bmesh.from_edit_mesh(body.data)
    deform = mesh.verts.layers.deform.active
    for face in mesh.faces:
        face.select_set(False)
    for vertex in mesh.verts:
        vertex.select_set(group.index in vertex[deform])
    mesh.select_flush(True)
    bmesh.update_edit_mesh(body.data)
    bpy.ops.mesh.separate(type='SELECTED')
    bpy.ops.object.mode_set(mode='OBJECT')
    weapons = next(obj for obj in bpy.context.selected_objects if obj != body)
    weapons.name = "Weapons"
    weapons.data.name = "Weapons"
    for obj in (body, weapons):
        obj.vertex_groups.remove(obj.vertex_groups["weapon"])
    return weapons


def bind(objects, rig):
    for obj in objects:
        obj.parent = rig
        modifier = obj.modifiers.new("Armature", 'ARMATURE')
        modifier.object = rig


def build_type(name):
    """A fresh scene with the rig, the type's skeleton and its clips; returns the rig."""
    return build_skeleton(TYPES[name], name)


def build_skeleton(look, name):
    """A fresh scene with the rig and a skeleton dressed as look says (see TYPES); its painted
    texture is named after name. Returns the rig."""
    P.reset_scene()
    rig = load_rig()
    palettes = {"bones": look["bones"], "bone_dark": P.OLD_BONE, "iron": P.IRON, "bronze": P.BRONZE, "gold": P.GOLD}
    builder = Builder(rig, palettes, look["bulk"])
    build_body(builder)
    build_gear(builder, look["gear"])
    body = assemble(builder)
    if "--quick" not in sys.argv:
        P.setup_cycles(24)
        os.makedirs(BUILD, exist_ok=True)
        bake_all(body, TEXTURE_SIZE, os.path.join(BUILD, f"{name}_paint.png"))
    weapons = split_weapons(body)
    eyes = build_eyes(builder, look["eyes"])
    bind([obj for obj in (body, weapons, eyes) if obj], rig)
    return rig


def mocap_clips(rig, walks, hold=None):
    """Retargets each walk (game name: (style, move, which cycle[, keep the arms])) onto the rig
    (mocap.clip(); hold poses the fingers, and the arms when kept); returns {game name: action}.
    Prints each one's speed, the walk_cycle_speed its EnemyType wants."""
    made = {}
    for game_name, walk in walks.items():
        style, move, speed = walk[:3]
        keep_arms = len(walk) > 3 and walk[3]
        action, ground_speed = mocap.clip(rig, style, move, game_name, speed, hold=hold, keep_arms=keep_arms)
        made[game_name] = action
        print("WALK_CYCLE_SPEED %s %.3f" % (game_name, ground_speed))
    return made


def keep_clips(rig, clips=CLIPS, extra=None):
    """Renames the clips to play (game name: library clip) to the game's names, drops the rest, and
    lays each on its own NLA track (the exporter writes one animation per track). extra: clips made
    already (game name: action), kept as they are."""
    actions = {action.name: action for action in bpy.data.actions}
    keep = dict(extra or {})
    for game_name, clip in clips.items():
        actions[clip].name = game_name
        keep[game_name] = actions[clip]
    for action in list(bpy.data.actions):
        if action not in keep.values():
            bpy.data.actions.remove(action)
    rig.animation_data_create()
    rig.animation_data.action = None
    for track in list(rig.animation_data.nla_tracks):
        rig.animation_data.nla_tracks.remove(track)
    for game_name, action in keep.items():
        track = rig.animation_data.nla_tracks.new()
        track.name = game_name
        strip = track.strips.new(game_name, int(action.frame_range[0]), action)
        if hasattr(strip, "action_slot") and len(action.slots):
            strip.action_slot = action.slots[0]
    return keep


def export_type(name):
    rig = build_type(name)
    keep_clips(rig, extra=mocap_clips(rig, MOCAP))
    path = EXPORT % name
    os.makedirs(os.path.dirname(path), exist_ok=True)
    bpy.ops.object.select_all(action='DESELECT')
    for obj in [rig] + list(rig.children):
        obj.select_set(True)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.export_scene.gltf(filepath=path, export_format='GLTF_SEPARATE', use_selection=True, export_yup=True,
            export_animations=True, export_animation_mode='NLA_TRACKS', export_force_sampling=True,
            export_optimize_animation_size=True, export_def_bones=False, export_apply=False)
    print("EXPORTED", path)


def render_preview(folder):
    """The exported types beside the hero, each in its guard stance, from the front and from the game
    camera (run after --export)."""
    os.makedirs(folder, exist_ok=True)
    P.reset_scene()
    lineup = [(HERO, "Idle", -2.0, 2.0 / 1.82)] + [
        (EXPORT % name, "Guard", x, scale) for name, x, scale in
        [("skeleton_soldier", -0.6, 1.9 / 1.83), ("skeleton_rogue", 0.7, 0.85 * 1.9 / 1.83), ("bone_giant", 2.4, 1.6 * 1.9 / 1.83)]]
    for path, clip, x, scale in lineup:
        before = set(bpy.data.actions)
        objects = import_gltf(path)
        rig = next(obj for obj in objects if obj.type == 'ARMATURE')
        rig.location.x = x
        rig.scale = (scale, scale, scale)
        action = next(a for a in bpy.data.actions if a not in before and a.name.split(".")[0] == clip)
        rig.animation_data_create()
        for track in list(rig.animation_data.nla_tracks):
            rig.animation_data.nla_tracks.remove(track)
        rig.animation_data.action = action
        if hasattr(rig.animation_data, "action_slot") and len(action.slots):
            rig.animation_data.action_slot = action.slots[0]
    scene = bpy.context.scene
    scene.frame_set(12)
    world = bpy.data.worlds.new("studio")
    world.node_tree.nodes['Background'].inputs['Color'].default_value = (0.78, 0.77, 0.75, 1.0)
    world.node_tree.nodes['Background'].inputs['Strength'].default_value = 0.9
    scene.world = world
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", 'SUN'))
    sun.data.energy = 3.0
    sun.rotation_euler = Euler((math.radians(45), 0, math.radians(-25)))
    scene.collection.objects.link(sun)
    scene.render.engine = 'BLENDER_EEVEE'
    scene.eevee.taa_render_samples = 24
    scene.view_settings.view_transform = 'Standard'
    front = bpy.data.objects.new("front", bpy.data.cameras.new("front"))
    front.data.type = 'ORTHO'
    front.data.ortho_scale = 6.4
    front.location = (0.3, -12.0, 1.5)
    front.rotation_euler = Euler((math.radians(90), 0, 0))
    scene.collection.objects.link(front)
    game = bpy.data.objects.new("game", bpy.data.cameras.new("game"))
    game.data.sensor_fit = 'VERTICAL'
    game.data.angle_y = math.radians(45.0)
    pitch = math.radians(55.0)
    game.location = Vector((0.3, -math.cos(pitch) * 9.0, math.sin(pitch) * 9.0))
    game.rotation_euler = Euler((math.pi / 2 - pitch, 0, 0))
    scene.collection.objects.link(game)
    for camera, file_name, width, height in [(front, "lineup_front.png", 1500, 900), (game, "lineup_game.png", 1600, 900)]:
        scene.camera = camera
        scene.render.resolution_x = width
        scene.render.resolution_y = height
        scene.render.filepath = os.path.join(folder, file_name)
        bpy.ops.render.render(write_still=True)


def main():
    if "--export" in sys.argv:
        for name in TYPES:
            export_type(name)
    if "--render" in sys.argv:
        render_preview(sys.argv[sys.argv.index("--render") + 1])


if __name__ == "__main__":
    main()
