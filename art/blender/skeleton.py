"""The skeleton horde: the fallen army whose camp lies around the start, risen as bones. Each is a real
human skeleton (bones.py: scanned bones laid onto the Universal Animation Library's rig, so they play
its clips), every bone bound whole to one bone of the rig, dressed in what's left of its gear: the
soldier in a kettle hat, a torn red mantle and skirt, with a rusted sword and a kite shield in the
army's colors; the rogue in a ragged hood with two daggers; the Bone Giant in a horned helm and
pauldrons with a great axe (scaled up in the game). The surfaces are made of scanned rust, leather,
cloth and wood (Poly Haven, CC0) and painted bone, with dirt in every hollow and ash settled on top,
baked into one color, one normal and one occlusion-roughness-metal texture. The eyes are a separate
glowing surface. The finger bones of the rig are dropped: the hands are single pieces, and the horde
animates faster.

A hundred of them walk under a camera 20 m up, so the mesh is made for that distance and the game draws
it whole, near or far: every bone is simplified on its own, down to a few-sided shape (HORDE_BONES), so
none can go missing the way they do when a whole skeleton is simplified at once. The skull is larger
than life, some ribs are gone and the rest are thicker, so they read as skeletons at eighty pixels.
What they wear is split into parts (Hat, Mantle, Shield, ...) the game leaves out here and there for
variety (EnemyType.looks), and what they'd drop when they fall apart hangs on bones of its own (PROPS).

Needs the Universal Animation Library in art/sources/quaternius/, BodyParts3D in
art/sources/bodyparts3d/ and some of Poly Haven in art/sources/polyhaven/ (see art/README.md).

blender --background --factory-startup --python art/blender/skeleton.py -- [--export] [--render <folder>] [type ...]
--export writes models/skeletons/<type>.gltf with its .bin and textures and the clips the horde plays
(CLIPS). --render renders the three types beside the hero (front and from the game camera). Name types
to export only those.
"""
import math
import os
import random
import re
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Euler, Matrix, Vector, noise
from mathutils.bvhtree import BVHTree

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import bones as B  # noqa: E402
import horde_gear as G  # noqa: E402
import mocap  # noqa: E402
import painted as P  # noqa: E402
from stamp import stamp  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SOURCES = os.path.join(ROOT, "art", "sources", "quaternius", "animation_library")
LIBRARIES = [os.path.join(SOURCES, name) for name in ("UAL1_Standard.glb", "UAL2_Standard.glb")]
EXPORT = os.path.join(ROOT, "models", "skeletons", "%s.gltf")
BUILD = os.path.join(ROOT, "art", "build", "skeletons")
HERO = os.path.join(ROOT, "models", "hero", "hero.gltf")
SCANS = os.path.join(ROOT, "art", "sources", "polyhaven")
TEXTURE_SIZE = 1024

# The clips they all play: game name: library clip. "Flung" is a death too, for when there are more dead
# than the physics takes at once.
CLIPS = {"Guard": "Sword_Idle", "Death": "Death01", "Flung": "Hit_Knockback", "Rise": "LayToIdle"}
# Each type's own strike.
STRIKES = {"skeleton_soldier": {"Slash": "Sword_Regular_A"}, "skeleton_rogue": {"Cut": "Sword_Regular_B"}, "bone_giant": {"Heavy": "Sword_Attack"}}
# Reeling from a heavy blow: doubled over it, thrown upright, then back on guard (seconds, clip, its second).
STAGGER = [(0.0, "Hit_Knockback", 0.0), (0.13, "Hit_Knockback", 0.03), (0.3, "Hit_Chest", 0.08), (0.5, "Sword_Idle", 0.0)]
# Their walks: game name: the clip it's made of (motion capture, see mocap.py, or the library's) and how
# it is made over (mocap.restride) so its steps cover the type's ground at the pace they should have. The
# soldiers charge bent over their swords, or upright behind the shield; the rogue scurries, low, its
# daggers spread; the Bone Giant stomps along like a strongman, dragging its axe. Their heads are raised
# to the player, so the faces show from the game's camera.
WALKS = {
    "skeleton_soldier": {
        "Charge": (("BentForward", "FR"), {"stride": 1.8, "lower": 0.03, "pitch": {"spine_01": -12, "spine_02": -12, "neck_01": -12, "Head": -22}, "hold": ("Sword_Idle", 0.55)}),
        "Advance": (("Neutral", "FR"), {"stride": 1.55, "lower": 0.06, "pitch": {"spine_01": 8, "spine_02": 8, "neck_01": -10, "Head": -18}, "hold": ("Sword_Idle", 0.6)}),
    },
    "skeleton_rogue": {
        "Scurry": ("Sprint_Loop", {"stride": 0.62, "lower": 0.14, "pitch": {"spine_01": 10, "spine_02": 10, "spine_03": 6, "neck_01": -16, "Head": -28},
                                   "hold": (("Aeroplane", "FR"), 0.7)}),
    },
    "bone_giant": {
        "Stomp": (("Heavyset", "FW"), {"stride": 1.4, "lower": 0.05, "pitch": {"spine_01": 8, "spine_02": 8, "neck_01": -10, "Head": -16}, "sway": 1.3,
                                       "hold": (("WideLegs", "FW"), 0.7)}),
    },
}
# Bones for what comes loose when one falls apart, each on the bone that carries it.
PROPS = {"hat": "Head", "shield": "lowerarm_l", "blade_r": "hand_r", "blade_l": "hand_l"}
FINGERS = ("index_", "middle_", "pinky_", "ring_", "thumb_")
# Bone colors: worn high spots, the body of the bone, stains.
PALE, OLD = ((0.62, 0.53, 0.38), (0.42, 0.32, 0.2), (0.2, 0.13, 0.075)), ((0.56, 0.45, 0.3), (0.38, 0.27, 0.165), (0.17, 0.105, 0.06))
ARMY_RED, RAG, DUSK, SACK = (0.36, 0.035, 0.022), (0.2, 0.145, 0.1), (0.075, 0.085, 0.11), (0.1, 0.062, 0.038)
# How many triangles each kind of bone keeps in the horde (the first pattern that fits its name; 0: it's
# left out), and the skull's, for a type with detail 1.
HORDE_BONES = [("(second|third) (premolar|molar)|second secondary", 0), ("tooth", 8), ("rib$", 34), ("costal cartilage", 8), ("Body of sternum|Manubrium", 20),
               ("Xiphoid", 0), ("scapula", 48), ("clavicle", 16), ("vertebra|Axis", 22), ("Sacrum", 44), ("Coccyx", 8), ("hip bone", 96), ("femur", 52),
               ("tibia", 40), ("fibula", 14), ("patella", 8), ("humerus", 42), ("radius|ulna", 22), ("metatarsal|metacarpal", 8), ("phalanx", 8)]
HORDE_SKULL, HORDE_JAW = 640, 130
# Each type: its bones' colors, its eyes' glow, what it wears and carries, how thick its bones are (they
# must read from the game's camera), how large its skull is, how much detail its bones keep, which bones
# it has lost, and how dark its iron is.
TYPES = {
    "skeleton_soldier": {"bones": PALE, "eyes": (0.45, 0.85, 1.0), "gear": ["kettle_hat", "mantle", "skirt", "sword", "shield"],
                         "bulk": 1.5, "head": 1.27, "detail": 1.0, "cloth": ARMY_RED, "iron": 0.62,
                         "lost": ["Left (second|sixth|ninth) ", "Right (fourth|seventh|eleventh) "]},
    "skeleton_rogue": {"bones": OLD, "eyes": (1.0, 0.3, 0.22), "gear": ["hood", "cowl", "skirt", "dagger_r", "dagger_l"], "bulk": 1.45, "head": 1.32,
                       "detail": 0.95, "cloth": DUSK, "iron": 0.8, "lost": ["Left (third|eighth|tenth) ", "Right (second|sixth|ninth) "]},
    "bone_giant": {"bones": PALE, "eyes": (1.0, 0.6, 0.18), "gear": ["horned_helm", "pauldrons", "skirt", "axe"], "bulk": 1.95, "head": 1.18,
                   "tabard": True, "detail": 1.3, "cloth": SACK, "iron": 0.62, "lost": ["Right (fifth|tenth) "]},
}

rng = random.Random(23)


def import_gltf(path):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    return [obj for obj in bpy.data.objects if obj not in before]


def load_rig():
    """The library's armature without its mannequin and finger bones; the library's clips stay as
    actions. Everything runs at the 30 frames a second the clips were made at (at Blender's own 24, the
    motion capture came out a quarter too slow for its ground speed, and the feet slid)."""
    bpy.context.scene.render.fps = 30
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


# --- Surfaces: each a node tree that can put out its color, its roughness and metal, or its relief ---------

SURFACES = {}


class Surface(P.Painter):
    """A material that emits one of its channels at a time, for baking, or shows them all in the light."""

    def __init__(self, name):
        # Prefixed, so it doesn't clash with the plain materials the items come with.
        super().__init__("worn_" + name, False)
        self.emission = self.nodes.new('ShaderNodeEmission')
        self.output = self.nodes.new('ShaderNodeOutputMaterial')
        self.principled = self.nodes.new('ShaderNodeBsdfPrincipled')
        self.channels = {}
        SURFACES[self.material.name] = self

    def scan(self, folder, tile, kind="diff"):
        """A tiling scan laid on from all sides, tile metres across."""
        path = os.path.join(SCANS, folder)
        name = next((f for f in sorted(os.listdir(path)) if kind in f), None) or next(f for f in sorted(os.listdir(path)) if "albedo" in f)
        node = self.nodes.new('ShaderNodeTexImage')
        node.image = bpy.data.images.load(os.path.join(path, name), check_existing=True)
        node.projection = 'BOX'
        node.projection_blend = 0.3
        self.link(self._mapped((1.0 / tile,) * 3), node.inputs['Vector'])
        return node.outputs['Color']

    def done(self, color, rough, metal, height=None, relief=0.004, grime=(0.07, 0.05, 0.035), ash=0.3):
        """Grime in the hollows and ash on what faces up, whatever it's made of."""
        hollow = self.math('POWER', self.occlusion(0.06), 1.7)
        color = self.mix('MIX', hollow, self.mix('MIX', 0.75, color, self.rgb(grime)), color)
        up = self.map_range(self.axis(self.geometry.outputs['Normal'], 'Z'), 0.45, 1.0)
        settled = self.math('MULTIPLY', self.math('MULTIPLY', up, self.map_range(self.noise(14.0, 4.0), 0.42, 0.62)), ash)
        color = self.mix('MIX', settled, color, self.rgb((0.36, 0.34, 0.32)))
        orm = self.nodes.new('ShaderNodeCombineColor')
        self.link(self.map_range(hollow, 0.0, 1.0, 0.35, 1.0), orm.inputs[0])
        for socket, value in ((orm.inputs[1], rough), (orm.inputs[2], metal)):
            if isinstance(value, (int, float)):
                socket.default_value = value
            else:
                self.link(value, socket)
        self.channels = {"color": color, "orm": orm.outputs[0]}
        if height is not None:
            bump = self.nodes.new('ShaderNodeBump')
            bump.inputs['Distance'].default_value = relief
            self.link(height, bump.inputs['Height'])
            self.link(bump.outputs['Normal'], self.principled.inputs['Normal'])
        return self.material

    def show(self, channel):
        if channel == "lit":
            # As it looks in the light: for a photograph rather than a bake.
            split = self.nodes.new('ShaderNodeSeparateColor')
            self.link(self.channels["orm"], split.inputs[0])
            for socket, value in (('Base Color', self.channels["color"]), ('Roughness', split.outputs[1]), ('Metallic', split.outputs[2])):
                self.link(value, self.principled.inputs[socket])
            self.link(self.principled.outputs[0], self.output.inputs['Surface'])
        elif channel == "normal":
            self.link(self.principled.outputs[0], self.output.inputs['Surface'])
        else:
            self.link(self.channels[channel], self.emission.inputs['Color'])
            self.link(self.emission.outputs[0], self.output.inputs['Surface'])


def bone_surface(name, colors, holes=()):
    """Old bone; holes are [(middle, radius)] painted black: a skull's sockets, which must read from afar.
    With them comes the grave's dirt in broad patches, or a bare skull would shine like a bald head."""
    s = Surface(name)
    pale, body, stain = colors
    color = s.ramp(s.noise(7.0, 4.0), [(0.36, body), (0.62, pale)])
    color = s.mix('MIX', s.map_range(s.noise(17.0, 5.0, 0.65), 0.5, 0.68), color, s.rgb(stain))
    cracks = s.voronoi(38.0, 'DISTANCE_TO_EDGE', 1.0).outputs['Distance']
    fine = s.math('MULTIPLY', s.map_range(cracks, 0.035, 0.0), s.map_range(s.noise(9.0), 0.5, 0.6))
    color = s.mix('MIX', s.math('MULTIPLY', fine, 0.7), color, s.rgb(tuple(c * 0.4 for c in stain)))
    if holes:
        patches = s.map_range(s.noise(11.0, 6.0, 0.7), 0.47, 0.6)
        color = s.mix('MIX', s.math('MULTIPLY', patches, 0.78), color, s.rgb(tuple(c * 0.62 for c in stain)))
        crazed = s.voronoi(15.0, 'DISTANCE_TO_EDGE', 1.0).outputs['Distance']
        split = s.math('MULTIPLY', s.map_range(crazed, 0.03, 0.008), s.map_range(s.noise(6.0), 0.46, 0.54))
        color = s.mix('MIX', s.math('MULTIPLY', split, 0.9), color, s.rgb((0.03, 0.02, 0.013)))
    for middle, radius in holes:
        away = s.nodes.new('ShaderNodeVectorMath')
        away.operation = 'DISTANCE'
        s.link(s.geometry.outputs['Position'], away.inputs[0])
        away.inputs[1].default_value = middle
        color = s.mix('MIX', s.map_range(away.outputs['Value'], radius, radius * 0.72), color, s.rgb((0.012, 0.009, 0.007)))
    height = s.math('SUBTRACT', s.math('MULTIPLY', s.noise(120.0, 4.0), 0.5), s.math('MULTIPLY', fine, 0.4))
    return s.done(color, 0.78, 0.0, height, 0.003)


def rust_surface(name="rust", bright=0.5, shade=1.0):
    """Old steel gone to rust; shade below 1 darkens it and dulls its shine, so pale bone stands out
    against it."""
    s = Surface(name)
    rust = s.mix('MULTIPLY', 1.0, s.scan("rust_coarse_01", 0.55), s.rgb(tuple(c * shade for c in (0.62, 0.5, 0.42))))
    left = s.map_range(s.noise(9.0, 5.0, 0.6), 0.53, 0.44)
    color = s.mix('MIX', left, rust, s.rgb(tuple(c * shade for c in (0.13, 0.13, 0.14))))
    worn = s.math('MULTIPLY', s.edges(0.006, 0.4), bright)
    color = s.mix('MIX', worn, color, s.rgb((0.42, 0.4, 0.38)))
    dull = (1.0 - shade) * 0.45
    return s.done(color, s.map_range(left, 0.0, 1.0, 0.8, 0.45 + dull), s.map_range(left, 0.0, 1.0, 0.15, 0.75 - dull), s.noise(60.0, 6.0, 0.7), 0.003)


def cloth_surface(name, dye):
    s = Surface(name)
    weave = s.gray(s.scan("hessian_230", 0.28))
    color = s.mix('MULTIPLY', 1.0, s.rgb(dye), s.ramp(weave, [(0.05, (0.25, 0.25, 0.25)), (0.5, (1.0, 1.0, 1.0))]))
    color = s.mix('MIX', s.map_range(s.noise(5.0, 4.0), 0.46, 0.66), color, s.rgb((0.085, 0.065, 0.05)))
    return s.done(color, 0.95, 0.0, weave, 0.004)


def scan_surface(name, folder, tile, tint, rough, metal=0.0):
    s = Surface(name)
    color = s.mix('MULTIPLY', 1.0, s.scan(folder, tile), s.rgb(tint))
    return s.done(color, rough, metal, s.gray(s.scan(folder, tile)), 0.003)


def gold_surface(name="gold"):
    s = Surface(name)
    color = s.mix('MIX', s.map_range(s.noise(16.0, 4.0), 0.45, 0.65), s.rgb((0.62, 0.41, 0.12)), s.rgb((0.2, 0.12, 0.05)))
    color = s.mix('MIX', s.math('MULTIPLY', s.edges(0.004, 0.4), 0.7), color, s.rgb((0.95, 0.75, 0.36)))
    return s.done(color, 0.38, 0.8, s.noise(70.0, 4.0), 0.002, ash=0.15)


class Builder:
    """Collects the parts: each a mesh in the rig's rest pose with its surface and its weights, a bone's
    name or a function of the position giving {bone: weight}."""

    def __init__(self, rig, look):
        self.rig = rig
        self.look = look
        self.bulk = look["bulk"]
        self.parts = []
        self.made = {}

    def at(self, bone):
        return self.rig.matrix_world @ self.rig.data.bones[bone].head_local

    def surface(self, name):
        if name not in self.made:
            self.made[name] = {
                "bone": lambda: bone_surface("bone", self.look["bones"]), "gold": gold_surface,
                "rust": lambda: rust_surface(shade=self.look.get("iron", 1.0)),
                "cloth": lambda: cloth_surface("cloth", self.look.get("cloth", RAG)),
                "leather": lambda: scan_surface("leather", "brown_leather", 0.4, (0.55, 0.5, 0.48), 0.7),
                "wood": lambda: scan_surface("wood", "weathered_planks", 0.9, (0.9, 0.8, 0.7), 0.85),
            }[name]()
        return self.made[name]

    def add(self, obj, weights, surface="bone", weapon=False):
        """surface None keeps the materials the object has. weapon: it's worn or carried, not grown; the
        name of the part it belongs to in the horde's split models (split_parts), or just True."""
        if surface:
            obj.data.materials.clear()
            obj.data.materials.append(self.surface(surface))
            for polygon in obj.data.polygons:
                polygon.material_index = 0
        self.parts.append((obj, weights, weapon))
        return obj


def _light(obj, triangles):
    """Collapses a mesh to about so many triangles."""
    now = sum(len(polygon.vertices) - 2 for polygon in obj.data.polygons)
    if now > triangles:
        modifier = obj.modifiers.new("Decimate", 'DECIMATE')
        modifier.ratio = triangles / now
        modifier.use_collapse_triangulate = True
        P.select_only(obj)
        bpy.ops.object.modifier_apply(modifier=modifier.name)
    return obj


def _shell(obj, seen=0.14):
    """Drops the faces that hardly see out (less than this share of what's before them): the inside of a
    braincase, which would come through the outside once the skull is made light."""
    tree = BVHTree.FromObject(obj, bpy.context.evaluated_depsgraph_get())
    ways = [Vector((math.sqrt(1.0 - z * z) * math.cos(turn), math.sqrt(1.0 - z * z) * math.sin(turn), z))
            for z, turn in ((1.0 - (2.0 * i + 1.0) / 64.0, i * 2.39996) for i in range(64))]
    mesh = bmesh.new()
    mesh.from_mesh(obj.data)
    inside = []
    for face in mesh.faces:
        before = [way for way in ways if way.dot(face.normal) > 0.1]
        start = face.calc_center_median() + face.normal * 0.0015
        if sum(tree.ray_cast(start, way, 0.5)[0] is None for way in before) < seen * len(before):
            inside.append(face)
    bmesh.ops.delete(mesh, geom=inside, context='FACES')
    # Scraps the size of a tooth are left of what was in there.
    loose, done = [], set()
    for start in mesh.faces:
        if start in done:
            continue
        piece, edge = [], [start]
        done.add(start)
        while edge:
            face = edge.pop()
            piece.append(face)
            for near in (other for e in face.edges for other in e.link_faces):
                if near not in done:
                    done.add(near)
                    edge.append(near)
        if len(piece) < 40:
            loose += piece
    bmesh.ops.delete(mesh, geom=loose, context='FACES')
    mesh.to_mesh(obj.data)
    mesh.free()
    return obj


def _fused(objects, name, voxel, triangles, shell=False):
    """Bones that belong together (a skull) run into one closed surface; shell: only its outside."""
    obj = P.join(objects, name)
    modifier = obj.modifiers.new("Remesh", 'REMESH')
    modifier.mode = 'VOXEL'
    modifier.voxel_size = voxel
    modifier.use_smooth_shade = True
    P.select_only(obj)
    bpy.ops.object.modifier_apply(modifier=modifier.name)
    return _light(_shell(obj) if shell else obj, triangles)


def build_body(b):
    """The scanned skeleton; returns where the skull is: (its middle, half its width, half its length,
    its top)."""
    detail = b.look.get("detail", 0.6)
    skull, teeth, jaw = [], [], []
    for obj, bone in B.fit(b.rig, max(detail, 0.5), b.bulk):
        if bone != "Head" or obj.name.startswith("Atlas"):
            b.add(_light(obj, B.triangles_for(obj.name, detail)), bone)
        elif "tooth" in obj.name:
            teeth.append(obj)
        elif obj.name.startswith("Mandible"):
            jaw.append(obj)
        else:
            skull.append(obj)
    b.add(P.join(teeth, "teeth"), "Head")
    b.add(_light(jaw[0], int(320 * detail + 60)), "Head")
    head = b.add(_fused(skull, "skull", 0.0042, int(1500 * detail + 250)), "Head")
    points = [v.co for v in head.data.vertices]
    low, high = [Vector([pick(p[k] for p in points) for k in range(3)]) for pick in (min, max)]
    return Vector(((low.x + high.x) * 0.5, (low.y + high.y) * 0.5, 0.0)), (high.x - low.x) * 0.5, (high.y - low.y) * 0.5, high.z


def _pattern(name, table):
    return next((count for pattern, count in table if re.search(pattern, name)), 8)


def _swell(obj, amount):
    """Thickens a bone all round, by amount (m)."""
    normals = [vertex.normal.copy() for vertex in obj.data.vertices]
    for vertex, normal in zip(obj.data.vertices, normals):
        vertex.co += normal * amount
    return obj


def build_horde_body(b):
    """The scanned skeleton made light (HORDE_BONES), each bone on its own; the small bones of a wrist, a
    foot or a toe run into one piece. Returns where the skull is, like build_body."""
    look = b.look
    detail = look["detail"]
    skull, jaw, fused = [], [], {}
    for obj, bone in B.fit(b.rig, 1.0, b.bulk, 17.0, look["head"]):
        name = obj.name
        side = "l" if " left " in name.lower() or name.startswith("Left") else "r"
        count = _pattern(name, HORDE_BONES)
        gone = ("rib" in name or "costal" in name) and any(re.search(pattern, name) for pattern in look.get("lost", ()))
        if gone or count == 0:
            bpy.data.objects.remove(obj)
        elif bone == "Head" and name.startswith("Mandible"):
            jaw.append(obj)
        elif bone == "Head" and "tooth" not in name and not name.startswith("Atlas"):
            skull.append(obj)
        elif bone.startswith("hand_") and re.search("|".join(B.CARPALS), name):
            fused.setdefault(("wrist_" + side, bone, 26, 0.004), []).append(obj)
        elif bone.startswith("foot_") and "metatarsal" not in name:
            fused.setdefault(("ankle_" + side, bone, 56, 0.006), []).append(obj)
        elif bone.startswith("ball_"):
            fused.setdefault((name.split(" of ")[1], bone, 12, 0.004), []).append(obj)
        else:
            if name.endswith("rib"):
                _swell(obj, 0.0024)
            elif re.search("radius|ulna|fibula|clavicle|metacarpal|phalanx", name):
                _swell(obj, 0.0016)
            b.add(_light(obj, int(count * detail) if count > 8 else count), bone)
    for (name, bone, count, voxel), objects in fused.items():
        b.add(_fused(objects, name, voxel, int(count * detail)), bone)
    b.add(_light(jaw[0], int(HORDE_JAW * detail)), "Head")
    head = _fused(skull, "skull", 0.0036, int(HORDE_SKULL * detail), shell=True)
    points = [v.co for v in head.data.vertices]
    low, high = [Vector([pick(p[k] for p in points) for k in range(3)]) for pick in (min, max)]
    where = Vector(((low.x + high.x) * 0.5, (low.y + high.y) * 0.5, 0.0)), (high.x - low.x) * 0.5, (high.y - low.y) * 0.5, high.z
    b.made["skull"] = bone_surface("skull", look["bones"], [(eye, 0.031 * look["head"] / 1.27) for eye in eye_sockets(where)])
    b.add(head, "Head", "skull")
    return where


def eye_sockets(skull):
    middle, half_wide, half_long, top = skull
    return [middle + Vector((side * half_wide * 0.43, -half_long * 0.72, top - half_long * 1.12)) for side in (-1, 1)]


def _clear_of(obj, inner, middle, gap):
    """Pushes a helmet's shell out wherever the skull (inner) would come through it: at least gap clear
    of it, seen from middle."""
    tree = BVHTree.FromObject(inner, bpy.context.evaluated_depsgraph_get())
    for vertex in obj.data.vertices:
        way = vertex.co - middle
        length = way.length
        if length < 1e-5:
            continue
        way /= length
        hit, _normal, _index, far = tree.ray_cast(middle + way * 0.4, -way, 0.4)
        if hit is not None and 0.4 - far + gap > length:
            vertex.co = middle + way * (0.4 - far + gap)


def in_hand(b, hand, turn=Matrix.Identity(4)):
    """Where something held in a hand goes, as a world matrix: in the rig's rest pose the arms point
    out to the sides with the palms down, so the fist (a little past the wrist, under the palm) holds
    a blade pointing forward (-Y); local +Z of the held thing becomes -Y. turn is applied first."""
    wrist = b.at(hand)
    outward = Vector((math.copysign(1.0, wrist.x), 0.0, 0.0))
    grip = wrist + outward * 0.088 + Vector((0.0, 0.0, -0.034))
    return Matrix.Translation(grip) @ Matrix.Rotation(math.radians(90.0), 4, 'X') @ turn


def _tumble(obj, amount, scale=9.0, seed=0.0):
    """Dents and wear."""
    for vertex in obj.data.vertices:
        vertex.co += noise.noise_vector(vertex.co * scale + Vector((seed, 0.0, 0.0))) * amount


def _item(b, build, weights, matrix, surfaces, triangles, dents=0.0, part=True):
    """A weapon or helm (horde_gear.py), rusted: its steel, wood and leather become this army's."""
    obj = build()
    if dents:
        _tumble(obj, dents)
    obj.data.transform(matrix)
    for slot in obj.material_slots:
        slot.material = b.surface(surfaces.get(slot.material.name.split(".")[0], "rust"))
    return b.add(_light(obj, triangles), weights, None, weapon=part)


def _ragged(rows, name, hem, keep=lambda u, v: True, closed=False):
    """Cloth from rows of points (top to bottom), torn: hem(u) is how far down (0..1) each column
    reaches, keep(u, v) is false where there's a hole."""
    bm = bmesh.new()
    count, last = len(rows[0]), len(rows) - 1
    grid = []
    for i in range(last + 1):
        row = []
        for j in range(count):
            down = i / last * min(max(hem(j / count), 0.12), 1.0) * last
            k = min(int(down), last - 1)
            row.append(bm.verts.new(rows[k][j].lerp(rows[k + 1][j], down - k)))
        grid.append(row)
    for i in range(last):
        for j in range(count if closed else count - 1):
            k = (j + 1) % count
            if keep((j + 0.5) / count, (i + 0.5) / last):
                bm.faces.new((grid[i][j], grid[i][k], grid[i + 1][k], grid[i + 1][j]))
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context='VERTS')
    obj = P.mesh_object(name, bm)
    modifier = obj.modifiers.new("Solidify", 'SOLIDIFY')
    modifier.thickness = 0.007
    P.select_only(obj)
    bpy.ops.object.modifier_apply(modifier=modifier.name)
    for polygon in obj.data.polygons:
        polygon.use_smooth = True
    return obj


def _hem(depth, seed, teeth=7.0):
    return lambda u: (depth + 0.32 * noise.noise(Vector((u * teeth, seed, 0.0)))
                      + 0.3 * noise.noise(Vector((u * teeth * 4.3, seed, 4.0))))


def build_gear(b, gear, skull):
    middle, half_wide, half_long, top = skull
    seed = len(b.look["gear"]) * 3.1 + b.bulk
    broad = 1.0 + (b.bulk - 1.0) * 0.35
    if "sword" in gear:
        _item(b, G.build_sword, "blade_r", in_hand(b, "hand_r", Matrix.Diagonal((1.6, 1.9, 1.1, 1.0))), {"leather": "leather", "leather_dark": "leather"}, 170, 0.004,
              "Blades")
    for hand in ("hand_r", "hand_l"):
        if "dagger_" + hand[-1] in gear:
            _item(b, G.build_dagger, "blade" + hand[-2:], in_hand(b, hand, Matrix.Diagonal((1.55, 1.8, 1.75, 1.0))), {"leather_dark": "leather"}, 110, 0.003, "Blades")
    if "axe" in gear:
        # The blade's edge (local +X) turned down.
        turn = Matrix.Rotation(math.radians(-90.0), 4, 'Z') @ Matrix.Diagonal((1.75, 2.2, 1.45, 1.0))
        _item(b, G.build_axe, "blade_r", in_hand(b, "hand_r", turn), {"wood": "wood"}, 330, 0.006, "Blades")
    if "shield" in gear:
        # A kite shield in the army's red and white, strapped outside the left forearm, its point toward
        # the little finger's side: down, once the arm is raised.
        elbow, wrist = b.at("lowerarm_l"), b.at("hand_l")
        parts = [obj for obj in import_gltf(os.path.join(SCANS, "kite_shield", "kite_shield_1k.gltf")) if obj.type == 'MESH' and obj.users_collection]
        shield = P.join(parts, "shield")
        P.bake_transform(shield)
        points = [v.co for v in shield.data.vertices]
        center = Vector([(min(p[k] for p in points) + max(p[k] for p in points)) * 0.5 for k in range(3)])
        # The scan stands up facing -Y: laid flat, its face up and its point toward +Y.
        lay = Matrix.Translation(elbow.lerp(wrist, 0.78) + Vector((0.0, 0.05, 0.09))) @ Matrix.Rotation(math.radians(-90.0), 4, 'X') @ Matrix.Diagonal((0.74, 1.0, 0.6, 1.0)) @ Matrix.Translation(-center)
        shield.data.transform(lay)
        for slot in shield.material_slots:
            slot.material = own_surface(slot.material)
        b.add(_light(shield, 220), "shield", None, weapon="Shield")
    if "kettle_hat" in gear:
        wide = half_wide + 0.013
        stretch = (half_long + 0.013) / wide
        # Its brim is narrow, most of all in front, and it sits back on the head: from above, the face shows.
        profile = [(0.0, 0.118), (wide * 0.52, 0.104), (wide * 0.86, 0.06), (wide, 0.0), (wide * 1.02, -0.026), (wide * 1.42, -0.058),
                   (wide * 1.4, -0.068), (wide * 0.97, -0.038), (wide * 0.8, 0.04), (0.0, 0.09)]
        hat = _turned("kettle_hat", profile, 16)
        for v in hat.data.vertices:
            reach = math.hypot(v.co.x, v.co.y)
            if reach > wide * 1.05 and v.co.y < 0.0:
                v.co *= 1.0 - 0.24 * (-v.co.y / reach) ** 2
            # A low ridge front to back, the brim a little longer there.
            v.co.y *= stretch
            v.co.z += 0.014 * max(0.0, 1.0 - abs(v.co.x) / 0.03) if v.co.z > 0.0 else 0.0
        place = Matrix.Translation(middle + Vector((0.0, 0.016, top - 0.088))) @ Euler((math.radians(-17.0), math.radians(5.0), 0.2)).to_matrix().to_4x4()
        hat.data.transform(place)
        _clear_of(hat, next(part[0] for part in b.parts if part[0].name.startswith("skull")), middle + Vector((0.0, 0.0, top - 0.1)), 0.007)
        _tumble(hat, 0.005, 11.0, seed)
        b.add(hat, "hat", "rust", weapon="Hat")
    if "horned_helm" in gear:
        # Pushed back on the brow, its mail hanging behind only, so the eyes and the jaw show.
        fit = (Matrix.Translation(middle + Vector((0.0, 0.012, top + 0.045 - 0.24 * 1.12))) @ Matrix.Rotation(math.radians(-13.0), 4, 'X')
               @ Matrix.Diagonal(((half_wide + 0.036) / 0.15, (half_long + 0.034) / 0.15, 1.12, 1.0)))

        def open_helm():
            helm = G.build_helm()
            bm = bmesh.new()
            bm.from_mesh(helm.data)
            bmesh.ops.delete(bm, geom=[face for face in bm.faces if (lambda c: c.z < -0.012 and c.y < 0.05 and abs(c.x) > 0.02)(face.calc_center_median())], context='FACES')
            bm.to_mesh(helm.data)
            bm.free()
            return helm
        _item(b, open_helm, "hat", fit, {"leather": "leather"}, 440, 0.004, "Hat")
        for side in (-1, 1):
            points = [middle + Vector((side * (half_wide * 0.9 + 0.17 * t), -0.02 - 0.05 * t, top - 0.07 + 0.02 * t + 0.2 * t ** 2.2)) for t in (k / 7 for k in range(8))]
            b.add(_tube("horn", points[::2] + points[-1:], [0.046 * (1.0 - k / 7) ** 0.75 + 0.003 for k in (0, 2, 4, 6, 7)], 7), "hat", "bone", weapon="Hat")
    if "hood" in gear:
        fit = Matrix.Translation(middle + Vector((0.0, 0.018, top + 0.045 - 0.52 * 0.78))) @ Matrix.Diagonal(((half_wide + 0.055) / 0.17, (half_long + 0.045) / 0.17, 0.78, 1.0))
        hood = G.build_hood()
        # Fallen back from the brow: the face and the top of the skull show.
        bm = bmesh.new()
        bm.from_mesh(hood.data)
        bmesh.ops.delete(bm, geom=[face for face in bm.faces if (lambda c: c.z > 0.17 and c.y < -0.085 + 0.36 * (c.z - 0.17))(face.calc_center_median())], context='FACES')
        bm.to_mesh(hood.data)
        bm.free()
        hood.data.transform(fit)
        _tumble(hood, 0.012, 14.0, seed)
        shoulder = b.at("neck_01").z
        b.add(_light(hood, 330), lambda p: {"hat": P_smooth(shoulder - 0.02, shoulder + 0.09, p.z), "spine_03": 1.0 - P_smooth(shoulder - 0.02, shoulder + 0.09, p.z)},
              "cloth", weapon="Hood")
    if "cowl" in gear:
        # A ragged cowl round the neck, its bag hanging down the back.
        neck, count = b.at("neck_01"), 22
        rows = []
        for i in range(6):
            t = i / 5
            row = []
            for j in range(count):
                a = math.tau * j / count
                back = max(0.0, -math.cos(a)) ** 1.5
                r = 0.08 + 0.125 * t ** 0.8 * broad
                fold = 1.0 + 0.09 * math.sin(a * 5.0 + 1.0) * t
                row.append(Vector((math.sin(a) * r * fold * 1.05, neck.y + 0.005 - math.cos(a) * r * 0.8 * fold + back * 0.085 * math.sin(math.pi * min(t * 1.15, 1.0)),
                                   neck.z + 0.03 + 0.045 * back - 0.17 * t ** 1.3 - 0.05 * back * t)))
            rows.append(row)
        cowl = _ragged(rows, "cowl", _hem(0.85, seed + 2.0), closed=True)

        def round_neck(p):
            out = P_smooth(0.1, 0.22, abs(p.x)) * 0.6
            return {"spine_03": 1.0 - out, "clavicle_l" if p.x > 0.0 else "clavicle_r": out}
        b.add(cowl, round_neck, "cloth", weapon="Mantle")
    if "mantle" in gear:
        # What's left of a mantle round the neck and shoulders, torn open over the ribs on one side.
        neck, count = b.at("neck_01"), 24
        rows = []
        for i in range(6):
            t = i / 5
            row = []
            for j in range(count):
                a = math.tau * j / count
                rx, ry = 0.075 + 0.165 * t ** 0.7 * broad, 0.08 + 0.085 * t ** 0.8 * broad
                fold = 1.0 + 0.07 * math.sin(a * 7.0 + 1.0) * t + 0.05 * math.sin(a * 13.0) * t
                row.append(Vector((math.sin(a) * rx * fold, neck.y + 0.005 - math.cos(a) * ry * fold, neck.z + 0.045 - 0.25 * t ** 1.35)))
            rows.append(row)
        # It hangs over the shield's shoulder and is torn away from the other and the chest, where the
        # bones show; u is 0 in front, 0.25 on the left, 0.5 behind.
        mantle = _ragged(rows, "mantle", lambda u: _hem(0.85, seed)(u) * (1.0 if 0.12 < u < 0.6 else 0.45),
                         lambda u, v: 0.12 < u < 0.6 or v < 0.42 + 0.3 * noise.noise(Vector((u * 9.0, v * 4.0, seed))), closed=True)

        def on_shoulders(p):
            out = P_smooth(0.1, 0.22, abs(p.x)) * 0.6
            return {"spine_03": 1.0 - out, "clavicle_l" if p.x > 0.0 else "clavicle_r": out}
        b.add(mantle, on_shoulders, "cloth", weapon="Mantle")
        strap = [Vector((-0.13 + 0.27 * t, (-0.135 - 0.05 * math.sin(math.pi * t)) * broad, neck.z - 0.02 - 0.44 * t)) for t in (k / 6 for k in range(7))]
        b.add(_tube("baldric", strap, [0.026] * 7, 4, 0.35), lambda p: {"spine_03": P_smooth(1.12, 1.3, p.z), "spine_01": 1.0 - P_smooth(1.12, 1.3, p.z)}, "leather",
              weapon="Mantle")
    if "skirt" in gear:
        # A belt, and rags hanging from it: long before and behind, short at the sides; a tabard is two
        # heavy folded panels, his hips bare between them.
        horde = "head" in b.look
        tabard = b.look.get("tabard", False)
        belt_z, count, steps = (0.99, 28, 6) if tabard else (1.02, 26, 6) if horde else (1.02, 44, 12)
        rx, ry, cy = (0.132 if tabard else 0.15) * broad, (0.1 if tabard else 0.112) * broad, 0.02
        ring = lambda z, r, wave=0.0: [Vector((math.sin(math.tau * j / count) * (rx * r + wave * math.sin(j * 1.9)), cy - math.cos(math.tau * j / count) * (ry * r + wave * math.sin(j * 1.9)), z))
                                       for j in range(count)]
        belt = _ragged([ring(belt_z + 0.028, 1.0), ring(belt_z - 0.028, 1.05)], "belt", lambda u: 1.0, closed=True)
        b.add(belt, "pelvis", "leather", weapon="Skirt")
        b.add(P.block("buckle", (0.032, 0.008, 0.034), rng, jitter=0.0, bevel_width=0.0 if horde else 0.006, location=(0.0, cy - ry * 1.12, belt_z)), "pelvis", "rust", weapon="Skirt")
        drop = 0.58 if tabard else 0.46 if horde else 0.52
        flare, fold, folded = (0.14, 0.046, 0.4) if tabard else (0.32, 0.014, 0.0)
        if tabard:
            # Seen from above, the belt of one without a belly would gape: cloth is wound in to his spine.
            wound = _ragged([ring(belt_z + 0.05, 0.3), ring(belt_z + 0.055, 0.66, 0.008), ring(belt_z + 0.02, 0.99)], "wound", lambda u: 1.0, closed=True)
            b.add(wound, "pelvis", "cloth", weapon="Skirt")
        rows = [ring(belt_z - 0.02 - drop * i / steps, 1.05 + flare * (i / steps) ** 1.2, fold * (folded + (1.0 - folded) * i / steps)) for i in range(steps + 1)]
        torn = _hem(0.78, seed + 5.0, 9.0)
        short = (lambda u: 0.9 * P_smooth(0.52, 0.8, abs(math.sin(math.tau * u)))) if tabard else (lambda u: 0.42 * abs(math.sin(math.tau * u)) ** 1.5)
        rags = _ragged(rows, "rags", lambda u: torn(u) - short(u),
                       lambda u, v: noise.noise(Vector((u * 11.0, v * 5.0, seed + 9.0))) < 0.42, closed=True)

        def on_hips(p):
            follow = 0.9 * P_smooth(belt_z, belt_z - 0.2, p.z)
            left = P_smooth(-0.09, 0.09, p.x)
            return {"pelvis": 1.0 - follow, "thigh_l": follow * left, "thigh_r": follow * (1.0 - left)}
        b.add(rags, on_hips, "cloth", weapon="Skirt")
    if "pauldrons" in gear:
        for side, bone in ((1, "upperarm_l"), (-1, "upperarm_r")):
            shoulder = b.at(bone)
            for k, (radius, drop_z, out) in enumerate(((0.15, 0.05, 0.0), (0.14, 0.0, 0.055), (0.125, -0.045, 0.1))):
                if side < 0 and k == 2:
                    continue
                plate = _turned("pauldron", [(0.0, 0.075), (radius * 0.55, 0.06), (radius * 0.9, 0.015), (radius, -0.04), (radius * 0.97, -0.044), (radius * 0.86, 0.008), (0.0, 0.066)], 12)
                _tumble(plate, 0.007, 9.0, seed + k)
                plate.data.transform(Matrix.Translation(shoulder + Vector((side * (0.02 + out), 0.0, 0.05 + drop_z))) @ Matrix.Rotation(side * (0.25 + 0.3 * k), 4, 'Y'))
                b.add(plate, bone, "rust", weapon="Pauldrons")
            if side > 0:
                for angle in (-0.7, 0.0, 0.7):
                    base = shoulder + Vector((0.05, math.sin(angle) * 0.09, 0.15))
                    b.add(_tube("spike", [base, base + Vector((0.035, math.sin(angle) * 0.05, 0.1))], [0.022, 0.002], 5), bone, "rust", weapon="Pauldrons")
    if "crown" in gear:
        wide, long = half_wide + 0.006, half_long + 0.006
        band = _turned("crown", [(1.0, -0.03), (1.06, -0.03), (1.09, 0.03), (1.03, 0.03), (1.0, -0.03)], 28)
        band.data.transform(Matrix.Translation(middle + Vector((0.0, 0.0, top - 0.055))) @ Matrix.Diagonal((wide, long, 1.0, 1.0)))
        b.add(band, "Head", "gold", weapon=True)
        for k in range(9):
            a = math.tau * k / 9 - math.pi * 0.5
            tall = 0.15 if k == 0 else 0.12 if k % 2 == 0 else 0.075
            base = middle + Vector((math.cos(a) * wide * 1.05, math.sin(a) * long * 1.05, top - 0.035))
            # They lean out, so the game's camera sees them round his skull.
            b.add(_tube("crown_spike", [base, base + Vector((math.cos(a) * 0.055, math.sin(a) * 0.055, tall))], [0.019, 0.002], 6), "Head", "gold", weapon=True)
    if "staff" in gear:
        # A tall staff with a ring of horns round a glowing stone's setting at its top.
        turn = in_hand(b, "hand_r")
        shaft = _tube("staff", [Vector((0.012 * math.sin(k * 0.9), 0.012 * math.cos(k * 1.3), -0.85 + 1.95 * k / 14)) for k in range(15)], [0.026] * 15, 8)
        shaft.data.transform(turn)
        b.add(shaft, "hand_r", "wood", weapon=True)
        for k in range(5):
            a = math.tau * k / 5
            d = Vector((math.cos(a), math.sin(a), 0.0))
            horn = _tube("staff_horn", [Vector((0.0, 0.0, 1.05)) + d * (0.02 + 0.09 * math.sin(math.pi * t * 0.8)) + Vector((0.0, 0.0, 0.3 * t)) for t in (m / 6 for m in range(7))],
                         [0.024 * (1.0 - m / 6) ** 0.7 + 0.002 for m in range(7)], 6)
            horn.data.transform(turn)
            b.add(horn, "hand_r", "bone", weapon=True)


def P_smooth(edge0, edge1, x):
    t = min(max((x - edge0) / (edge1 - edge0), 0.0), 1.0)
    return t * t * (3.0 - 2.0 * t)


def _turned(name, profile, sides):
    """Turned round +Z from a profile [(r, z)]."""
    bm = bmesh.new()
    rings = [[bm.verts.new((math.cos(math.tau * j / sides) * r, math.sin(math.tau * j / sides) * r, z)) for j in range(sides)] for r, z in profile]
    for a, b in zip(rings, rings[1:]):
        for j in range(sides):
            k = (j + 1) % sides
            bm.faces.new((a[j], a[k], b[k], b[j]))
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    obj = P.mesh_object(name, bm)
    for polygon in obj.data.polygons:
        polygon.use_smooth = True
    return obj


def _tube(name, points, radii, sides, flat=1.0):
    """A tube along points; flat squashes it into a strap."""
    bm = bmesh.new()
    rings = []
    for k, point in enumerate(points):
        ahead = (points[min(k + 1, len(points) - 1)] - points[max(k - 1, 0)]).normalized()
        side = ahead.cross(Vector((0.0, 1.0, 0.0)) if abs(ahead.y) < 0.9 else Vector((1.0, 0.0, 0.0))).normalized()
        up = side.cross(ahead)
        rings.append([bm.verts.new(point + (side * math.cos(math.tau * j / sides) + up * math.sin(math.tau * j / sides) * flat) * radii[k]) for j in range(sides)])
    for a, b in zip(rings, rings[1:]):
        for j in range(sides):
            bm.faces.new((a[j], a[(j + 1) % sides], b[(j + 1) % sides], b[j]))
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    obj = P.mesh_object(name, bm)
    for polygon in obj.data.polygons:
        polygon.use_smooth = True
    return obj


def own_surface(material):
    """A scanned model's own color, dirtied like everything else."""
    image = next(node.image for node in material.node_tree.nodes if node.type == 'TEX_IMAGE' and "diff" in node.image.name)
    s = Surface("own_" + image.name)
    node = s.nodes.new('ShaderNodeTexImage')
    node.image = image
    uv = s.nodes.new('ShaderNodeUVMap')
    uv.uv_map = "scan"
    s.link(uv.outputs[0], node.inputs['Vector'])
    color = s.mix('MULTIPLY', 1.0, node.outputs['Color'], s.rgb((0.4, 0.33, 0.25)))
    return s.done(color, 0.75, 0.05, s.gray(node.outputs['Color']), 0.003)


def build_eyes(b, color, skull):
    middle, half_wide, half_long, top = skull
    head = b.look.get("head")
    eyes = [P.rock(f"eye_{side}", rng, 0.0185 * head / 1.27 if head else 0.017, location=middle + Vector((side * half_wide * 0.43, -half_long * 0.66, top - half_long * 1.12)),
                   flatten=1.0) for side in (-1, 1)]
    obj = P.join(eyes, "Eyes")
    P.bake_transform(obj)
    group = obj.vertex_groups.new(name="Head")
    group.add(list(range(len(obj.data.vertices))), 1.0, 'REPLACE')
    obj.data.materials.append(P.glow("SkeletonEyes", color, 4.0))
    # UVs too, so the eyes' mesh has the same arrays as the body's when the game merges them.
    P.unwrap(obj)
    return obj


def assemble(b):
    """Gives every part its weights (None: it keeps its own) and joins them into one mesh."""
    objects = []
    for obj, weights, weapon in b.parts:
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
        if weapon:
            # The horde's parts by name (split_parts), anyone else's all together (split_weapons).
            group = "part_" + weapon if isinstance(weapon, str) and "head" in b.look else "weapon"
            obj.vertex_groups.new(name=group).add(list(range(len(obj.data.vertices))), 1.0, 'REPLACE')
        # A scan keeps its own UVs beside the new ones, for its own texture.
        while len(obj.data.uv_layers) > 1:
            obj.data.uv_layers.remove(obj.data.uv_layers[-1])
        if len(obj.data.uv_layers) == 0:
            obj.data.uv_layers.new(name="scan")
        obj.data.uv_layers[0].name = "scan"
        objects.append(obj)
    return P.join(objects, "Body")


def _unwrap_in_halves(obj, angle):
    """Lays the mesh flat with as few cuts as will do: each bone in two halves, split across its thinnest
    way like a mussel, and what it wears wherever it bends more than angle (degrees)."""
    mesh = bmesh.new()
    mesh.from_mesh(obj.data)
    mesh.faces.ensure_lookup_table()
    worn = {group.index for group in obj.vertex_groups if group.name.startswith("part_")}
    deform = mesh.verts.layers.deform.active
    bones, seen = set(), set()
    for start in mesh.faces:
        if start in seen:
            continue
        piece, edge = [], [start]
        seen.add(start)
        while edge:
            face = edge.pop()
            piece.append(face)
            for near in (other for e in face.edges for other in e.link_faces):
                if near not in seen:
                    seen.add(near)
                    edge.append(near)
        if worn & set(piece[0].verts[0][deform].keys()):
            continue
        points = np.array([vertex.co for vertex in {v for face in piece for v in face.verts}])
        _sizes, axes = np.linalg.eigh(np.cov((points - points.mean(axis=0)).T))
        thin = Vector(axes[:, 0])
        front = {face: face.normal.dot(thin) >= 0.0 for face in piece}
        # A lone face among the other half's goes over to it.
        for _pass in range(3):
            for face in piece:
                near = [other for e in face.edges for other in e.link_faces if other is not face]
                if near and sum(front[other] != front[face] for other in near) * 2 > len(near):
                    front[face] = not front[face]
        for face in piece:
            bones.add(face.index)
            for e in face.edges:
                if len(e.link_faces) < 2 or front[e.link_faces[0]] != front[e.link_faces[1]]:
                    e.seam = True
    mesh.to_mesh(obj.data)
    mesh.free()

    def pick(chosen):
        bpy.ops.object.mode_set(mode='OBJECT')
        obj.data.vertices.foreach_set("select", [False] * len(obj.data.vertices))
        obj.data.edges.foreach_set("select", [False] * len(obj.data.edges))
        obj.data.polygons.foreach_set("select", [chosen(polygon.index) for polygon in obj.data.polygons])
        bpy.ops.object.mode_set(mode='EDIT')
        bpy.ops.mesh.select_mode(type='FACE')
    pick(lambda index: index not in bones)
    bpy.ops.uv.smart_project(angle_limit=math.radians(angle), island_margin=0.003)
    pick(lambda index: index in bones)
    bpy.ops.uv.unwrap(method='ANGLE_BASED', margin=0.003)
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.uv.select_all(action='SELECT')
    bpy.ops.uv.average_islands_scale()
    bpy.ops.uv.pack_islands(margin=0.003, rotate=True)
    bpy.ops.object.mode_set(mode='OBJECT')


def bake_all(obj, size, name, folder=BUILD, seams=None):
    """Bakes the parts' surfaces into three textures (color, normal, occlusion-roughness-metal) and
    gives the mesh one plain material wearing them. seams: the angle (degrees) past which its surface is
    cut apart to lie flat; the fewer cuts, the fewer vertices the game has to move."""
    layer = obj.data.uv_layers.new(name="UVMap")
    obj.data.uv_layers.active = layer
    layer.active_render = True
    P.unwrap(obj, 0.003)
    if seams:
        _unwrap_in_halves(obj, seams)
    images = {}
    used = [SURFACES[slot.material.name] for slot in obj.material_slots]
    P.select_only(obj)
    for channel in ("color", "orm", "normal"):
        image = bpy.data.images.new(f"{name}_{channel}", size, size, alpha=False, is_data=channel != "color")
        for surface in used:
            surface.show(channel)
            node = surface.nodes.new('ShaderNodeTexImage')
            node.image = image
            surface.nodes.active = node
        bpy.ops.object.bake(type='NORMAL' if channel == "normal" else 'EMIT', margin=6, use_clear=True)
        image.filepath_raw = os.path.join(folder, f"{name}_{channel}.png")
        image.file_format = 'PNG'
        image.save()
        images[channel] = image
    if "scan" in obj.data.uv_layers:
        obj.data.uv_layers.remove(obj.data.uv_layers["scan"])
    baked = bpy.data.materials.new(name)
    baked.use_nodes = True
    nodes, links = baked.node_tree.nodes, baked.node_tree.links
    principled = nodes.get('Principled BSDF')

    def texture(channel):
        node = nodes.new('ShaderNodeTexImage')
        node.image = images[channel]
        return node.outputs['Color']
    links.new(texture("color"), principled.inputs['Base Color'])
    split = nodes.new('ShaderNodeSeparateColor')
    links.new(texture("orm"), split.inputs[0])
    links.new(split.outputs[1], principled.inputs['Roughness'])
    links.new(split.outputs[2], principled.inputs['Metallic'])
    normal = nodes.new('ShaderNodeNormalMap')
    links.new(texture("normal"), normal.inputs['Color'])
    links.new(normal.outputs[0], principled.inputs['Normal'])
    obj.data.materials.clear()
    obj.data.materials.append(baked)
    for polygon in obj.data.polygons:
        polygon.material_index = 0


def split_weapons(body):
    """Moves what it wears and carries into its own mesh (same baked material), so the game can tell."""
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


def split_parts(body):
    """Moves what it wears and carries into meshes of their own (same baked material), each named after
    its part, so the game can leave some out. Returns them."""
    parts = []
    for group in [group.name for group in body.vertex_groups if group.name.startswith("part_")]:
        P.select_only(body)
        bpy.ops.object.mode_set(mode='EDIT')
        mesh = bmesh.from_edit_mesh(body.data)
        deform, index = mesh.verts.layers.deform.active, body.vertex_groups[group].index
        for face in mesh.faces:
            face.select_set(False)
        for vertex in mesh.verts:
            vertex.select_set(index in vertex[deform])
        mesh.select_flush(True)
        bmesh.update_edit_mesh(body.data)
        bpy.ops.mesh.separate(type='SELECTED')
        bpy.ops.object.mode_set(mode='OBJECT')
        part = next(obj for obj in bpy.context.selected_objects if obj != body)
        part.name = part.data.name = group.removeprefix("part_")
        parts.append(part)
    for obj in [body] + parts:
        for group in [group for group in obj.vertex_groups if group.name.startswith("part_")]:
            obj.vertex_groups.remove(group)
    return parts


def add_props(rig, builder):
    """Bones for the gear that can come loose (PROPS), each at the middle of what it carries. Added once
    the gear is made: until then its parts are only named after them."""
    places = {}
    for obj, weights, _part in builder.parts:
        if weights in PROPS:
            places.setdefault(weights, []).extend(obj.matrix_world @ vertex.co for vertex in obj.data.vertices)
        elif obj.name.lower().startswith("hood"):
            places.setdefault("hat", []).extend(obj.matrix_world @ vertex.co for vertex in obj.data.vertices)
    P.select_only(rig)
    bpy.ops.object.mode_set(mode='EDIT')
    into = rig.matrix_world.inverted()
    for name, points in places.items():
        low, high = [Vector([pick(p[k] for p in points) for k in range(3)]) for pick in (min, max)]
        bone = rig.data.edit_bones.new(name)
        bone.head = into @ ((low + high) * 0.5)
        bone.tail = bone.head + Vector((0.0, 0.0, 0.08))
        bone.parent = rig.data.edit_bones[PROPS[name]]
        bone.use_deform = True
    bpy.ops.object.mode_set(mode='OBJECT')
    for name in places:
        rig.pose.bones[name].rotation_mode = 'QUATERNION'


def bind(objects, rig):
    for obj in objects:
        obj.parent = rig
        modifier = obj.modifiers.new("Armature", 'ARMATURE')
        modifier.object = rig


def build_type(name):
    """A fresh scene with the rig and one of the TYPES in its rest pose, its textures named after it.
    Returns the rig."""
    look = TYPES[name]
    P.reset_scene()
    SURFACES.clear()
    rng.seed(name)
    rig = load_rig()
    builder = Builder(rig, look)
    skull = build_horde_body(builder)
    build_gear(builder, look["gear"], skull)
    add_props(rig, builder)
    body = assemble(builder)
    P.setup_cycles(16)
    os.makedirs(BUILD, exist_ok=True)
    bake_all(body, TEXTURE_SIZE, name, seams=86.0)
    parts = split_parts(body)
    eyes = build_eyes(builder, look["eyes"], skull)
    meshes = [body, eyes] + parts
    bind(meshes, rig)
    counts = {obj.name: sum(len(p.vertices) - 2 for p in obj.data.polygons) for obj in meshes}
    print("BUILT %s: %d triangles %s" % (name, sum(counts.values()), counts))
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


def make_walks(rig, walks):
    """The type's walks (see WALKS): {game name: action}. Prints each one's ground speed, the
    walk_cycle_speed its EnemyType wants."""
    def source(what):
        return bpy.data.actions[what] if isinstance(what, str) else mocap.clip(rig, what[0], what[1], "_" + what[0], "fastest")[0]
    made = {}
    for game_name, (clip, how) in walks.items():
        how = dict(how)
        hold = how.pop("hold", None)
        action, speed = mocap.restride(rig, source(clip), game_name, arms=(source(hold[0]), hold[1]) if hold else None, **how)
        made[game_name] = action
        print("WALK_CYCLE_SPEED %s %.3f" % (game_name, speed))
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
    made = make_walks(rig, WALKS[name])
    made["Stagger"] = mocap.pose_clip(rig, "Stagger", STAGGER)
    keep_clips(rig, {**CLIPS, **STRIKES[name]}, made)
    path = EXPORT % name
    os.makedirs(os.path.dirname(path), exist_ok=True)
    bpy.ops.object.select_all(action='DESELECT')
    for obj in [rig] + list(rig.children):
        obj.select_set(True)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.export_scene.gltf(filepath=path, export_format='GLTF_SEPARATE', use_selection=True, export_yup=True,
            export_animations=True, export_animation_mode='NLA_TRACKS', export_force_sampling=True,
            export_optimize_animation_size=True, export_def_bones=False, export_apply=False)
    stamp(path)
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
        for name in [name for name in TYPES if name in sys.argv] or TYPES:
            export_type(name)
    if "--render" in sys.argv:
        render_preview(sys.argv[sys.argv.index("--render") + 1])


if __name__ == "__main__":
    main()
