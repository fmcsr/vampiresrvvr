"""The three bosses on the hero's rig, so they play the Universal Animation Library's clips: the Grave
Warden (the ranger outfit in its green colors, with a crossbow), the Blood Butcher (the peasant outfit,
with a great axe) and the Bone King (a big-boned skeleton crowned in gold, with a skull-topped
staff). Their eyes glow (GlowEyes, recolored by the game); the game scales them up and tints them
(resources/bosses/). The same way it builds the Hooded Stalker, the elite that hunts the hero: the
ranger outfit gone dark, a long dagger in each hand (resources/enemies/hooded_stalker.tres).

Needs the Quaternius packs in art/sources/quaternius/ (see art/README.md).

blender --background --factory-startup --python art/blender/bosses.py -- [--export] [--only <name>] [--render <folder>]
--export writes models/bosses/<boss>.gltf with its .bin and textures and the clips bosses play (CLIPS),
and models/elites/<elite>.gltf with the clips elites play (ELITE_CLIPS); --only exports just that one.
--render renders the exported bosses and elites beside the hero, posed in their stance.
"""
import math
import os
import sys

import bpy
import numpy
from mathutils import Euler, Vector

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import hero as H  # noqa: E402
import painted as P  # noqa: E402
import skeleton as K  # noqa: E402

ROOT = H.ROOT
OUTFITS = os.path.join(H.SOURCES, "outfits_fantasy", "glTF", "Outfits")
EXPORT = os.path.join(ROOT, "models", "bosses", "%s.gltf")
ELITE_EXPORT = os.path.join(ROOT, "models", "elites", "%s.gltf")
RANGER_COLORS = os.path.join(H.SOURCES, "outfits_fantasy", "Textures", "Ranger", "T_Ranger_BaseColor.png")
STALKER_COLORS = os.path.join(ROOT, "art", "build", "elites", "T_Stalker_BaseColor.png")

# The clips bosses play: game name: library clip.
CLIPS = {
    "Stance": "Sword_Idle",
    "Attack": "Sword_Regular_A",
    "Slam": "Sword_Attack",
    "Cast": "Spell_Simple_Shoot",
    "Summon": "Spell_Simple_Enter",
    "Roar": "Shield_Dash",
    "Charge": "Sprint_Loop",
    "Aim": "Pistol_Aim_Up",
    "Shoot": "Pistol_Shoot",
    "Death": "Death01",
}
BOSSES = ["grave_warden", "blood_butcher", "bone_king"]
# Each boss's Walk, from motion capture (100STYLE, see mocap.py): (style, move, which cycle, keep the
# arms). The Warden and the King stride with a straight back, their crossbow and staff held steady
# as in their stance; the Butcher stomps like a tensed-up strongman.
WALKS = {"grave_warden": ("Proud", "FW", "fastest", True), "blood_butcher": ("Heavyset", "FW", "fastest"),
         "bone_king": ("Proud", "FW", "fastest", True)}
# The clips elites play: game name: library clip.
ELITE_CLIPS = {
    "Walk": "Jog_Fwd_Loop",
    "Guard": "Crouch_Idle_Loop",
    "Cut": "Sword_Regular_B",
    "Strike": "Sword_Attack",
    "Hit": "Hit_Chest",
    "Death": "Death01",
    "Rise": "LayToIdle",
}
ELITES = ["hooded_stalker"]


def material(name, color, metallic=0.0):
    mat = bpy.data.materials.new(name)
    principled = mat.node_tree.nodes['Principled BSDF']
    principled.inputs['Base Color'].default_value = (*color, 1.0)
    principled.inputs['Metallic'].default_value = metallic
    principled.inputs['Roughness'].default_value = 0.7
    return mat


def held(armature, obj, color, metallic=0.0, hand="hand_r"):
    """obj in a hand: built in the hand's space (the knuckles; +Z leaves the fist on the thumb's
    side, +Y points on from the knuckles), like the hero's sword. The left hand mirrors the right."""
    # Origin back at the grip (the joined object starts at its first part's place).
    P.bake_transform(obj)
    obj.data.materials.append(material(obj.name, color, metallic))
    P.flat_shade(obj)
    obj.parent = armature
    obj.parent_type = 'BONE'
    obj.parent_bone = hand
    offset = Vector(H.SWORD_OFFSET)
    if hand.endswith("_l"):
        offset.x = -offset.x
    obj.location = offset
    return obj


def great_axe(armature):
    rng = H.rng
    parts = [P.block("haft", (0.03, 0.03, 0.8), rng, jitter=0.0, bevel_width=0.008, location=(0.0, 0.0, 0.35)),
             P.block("head", (0.03, 0.26, 0.2), rng, jitter=0.01, bevel_width=0.015, location=(0.0, 0.2, 1.0)),
             P.block("spike", (0.025, 0.07, 0.05), rng, jitter=0.0, bevel_width=0.008, location=(0.0, -0.1, 1.0))]
    return held(armature, P.join(parts, "GreatAxe"), (0.32, 0.3, 0.3), 0.6)


def crossbow(armature):
    rng = H.rng
    parts = [P.block("stock", (0.03, 0.32, 0.035), rng, jitter=0.0, bevel_width=0.008, location=(0.0, 0.18, 0.0)),
             P.block("limb_l", (0.3, 0.025, 0.02), rng, jitter=0.0, bevel_width=0.006, location=(0.27, 0.46, 0.0),
                     rotation=(0.0, 0.0, math.radians(-14.0))),
             P.block("limb_r", (0.3, 0.025, 0.02), rng, jitter=0.0, bevel_width=0.006, location=(-0.27, 0.46, 0.0),
                     rotation=(0.0, 0.0, math.radians(14.0)))]
    return held(armature, P.join(parts, "Crossbow"), (0.3, 0.2, 0.12))


def daggers(armature):
    """A long, dark dagger in each hand."""
    rng = H.rng
    for side in ("r", "l"):
        parts = [P.block("blade", (0.024, 0.007, 0.21), rng, jitter=0.0, bevel_width=0.005, location=(0.0, 0.0, 0.34)),
                 P.block("guard", (0.07, 0.018, 0.018), rng, jitter=0.0, bevel_width=0.006, location=(0.0, 0.0, 0.11)),
                 P.block("grip", (0.016, 0.016, 0.08), rng, jitter=0.0, bevel_width=0.004, location=(0.0, 0.0, 0.0)),
                 P.block("pommel", (0.024, 0.024, 0.024), rng, jitter=0.0, bevel_width=0.006, location=(0.0, 0.0, -0.095))]
        held(armature, P.join(parts, f"Dagger_{side}"), (0.3, 0.3, 0.33), 0.75, f"hand_{side}")


def shadow_colors():
    """The ranger outfit's colors gone dark for the Hooded Stalker: its cloth and leather turned to
    charcoal with a cold cast (the game darkens it further and lights it in its aura color)."""
    source = bpy.data.images.load(RANGER_COLORS, check_existing=True)
    pixels = numpy.array(source.pixels[:], dtype=numpy.float32).reshape(-1, 4)
    luma = pixels[:, :3] @ numpy.array([0.299, 0.587, 0.114], dtype=numpy.float32)
    dark = numpy.clip(luma * 0.5 + 0.02, 0.0, 1.0)
    pixels[:, 0] = dark * 0.9
    pixels[:, 1] = dark * 0.9
    pixels[:, 2] = dark * 1.05
    image = bpy.data.images.new("T_Stalker_BaseColor", source.size[0], source.size[1], alpha=True)
    image.pixels.foreach_set(pixels.ravel())
    os.makedirs(os.path.dirname(STALKER_COLORS), exist_ok=True)
    image.filepath_raw = STALKER_COLORS
    image.file_format = 'PNG'
    image.save()
    bpy.data.images.remove(image)
    return STALKER_COLORS


def glow_eyes(eyes, armature):
    """Swaps the real eyes for two glowing ones in their place (the game colors them)."""
    points = [eyes.matrix_world @ v.co for v in eyes.data.vertices]
    centers = []
    for side in (-1, 1):
        half = [p for p in points if p.x * side > 0.0]
        centers.append(sum(half, Vector()) / max(len(half), 1))
    spheres = [P.rock(f"glow_{i}", H.rng, 0.02, location=center + Vector((0.0, -0.012, 0.0)), flatten=1.0)
               for i, center in enumerate(centers)]
    glow = P.join(spheres, "GlowEyes")
    P.bake_transform(glow)
    glow.vertex_groups.new(name="Head").add(list(range(len(glow.data.vertices))), 1.0, 'REPLACE')
    glow.data.materials.append(P.glow("GlowEyes", (1.0, 1.0, 1.0), 3.0))
    P.unwrap(glow)
    glow.parent = armature
    glow.modifiers.new("Armature", 'ARMATURE').object = armature
    bpy.data.objects.remove(eyes)


def build_human(outfit, weapon, colors=None):
    """An outfit (in other colors when given a color texture) with the superhero head, glowing eyes
    and a weapon (like the hero)."""
    P.reset_scene()
    objects = H.import_gltf(os.path.join(OUTFITS, outfit))
    armature = H.armature_of(objects)
    armature.name = "Rig"
    if colors:
        H.recolor(objects, colors)
    body = H.import_gltf(H.BODY)
    for obj in body:
        if obj.type != 'MESH':
            continue
        if obj.name.startswith("SuperHero_Male"):
            H.keep_head(obj)
            obj.name = "Head"
        H.rebind(obj, armature)
    for obj in body:
        if obj.type in ('ARMATURE', 'EMPTY'):
            bpy.data.objects.remove(obj)
    eyes = next(obj for obj in armature.children if obj.name.startswith("Eyes"))
    glow_eyes(eyes, armature)
    weapon(armature)
    H.simplify_materials([obj for obj in armature.children_recursive if obj.type == 'MESH'])
    return armature


def build_bone_king():
    look = {"bones": P.BONE, "eyes": (1.0, 1.0, 1.0), "gear": ["crown", "staff"], "bulk": 1.3}
    rig = K.build_skeleton(look, "bone_king")
    eyes = next(obj for obj in rig.children if obj.name.startswith("Eyes"))
    eyes.name = "GlowEyes"
    eyes.data.name = "GlowEyes"
    return rig


def build(name):
    if name == "grave_warden":
        return build_human("Male_Ranger.gltf", crossbow)
    if name == "blood_butcher":
        return build_human("Male_Peasant.gltf", great_axe)
    if name == "hooded_stalker":
        return build_human("Male_Ranger.gltf", daggers, shadow_colors())
    return build_bone_king()


def export_boss(name):
    rig = build(name)
    if name != "bone_king":
        # The skeleton's builder brings the library's clips with its rig; the others load them here.
        H.load_libraries()
    elite = name in ELITES
    # The walk's fingers grip the weapon as in the stance.
    walks = {} if elite else K.mocap_clips(rig, {"Walk": WALKS[name]}, bpy.data.actions.get(CLIPS["Stance"]))
    K.keep_clips(rig, ELITE_CLIPS if elite else CLIPS, walks)
    path = (ELITE_EXPORT if elite else EXPORT) % name
    os.makedirs(os.path.dirname(path), exist_ok=True)
    bpy.ops.object.select_all(action='DESELECT')
    for obj in [rig] + list(rig.children_recursive):
        obj.select_set(True)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.export_scene.gltf(filepath=path, export_format='GLTF_SEPARATE', use_selection=True, export_yup=True,
            export_animations=True, export_animation_mode='NLA_TRACKS', export_force_sampling=True,
            export_optimize_animation_size=True, export_def_bones=False, export_apply=False)
    print("EXPORTED", path)


def render(folder):
    """The exported bosses at their game sizes beside the hero, in their stance."""
    os.makedirs(folder, exist_ok=True)
    P.reset_scene()
    lineup = ([(H.EXPORT, "Idle", -3.2, 2.0 / 1.82)] + [(EXPORT % name, "Stance", x, size) for name, x, size in
                                                       [("grave_warden", -1.2, 2.4), ("blood_butcher", 1.8, 2.5), ("bone_king", 5.2, 3.0)]]
              + [(ELITE_EXPORT % "hooded_stalker", "Guard", -4.8, 1.15)])
    for path, clip, x, scale in lineup:
        before = set(bpy.data.actions)
        rig = next(obj for obj in K.import_gltf(path) if obj.type == 'ARMATURE')
        if path == H.EXPORT:
            # The hero holds every piece of gear it can wear: show the free kit's.
            H.G.show(rig, H.KIT)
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
    camera = bpy.data.objects.new("front", bpy.data.cameras.new("front"))
    camera.data.type = 'ORTHO'
    camera.data.ortho_scale = 13.5
    camera.location = (0.6, -20.0, 3.1)
    camera.rotation_euler = Euler((math.radians(90), 0, 0))
    scene.collection.objects.link(camera)
    scene.camera = camera
    scene.render.resolution_x = 1600
    scene.render.resolution_y = 900
    scene.render.filepath = os.path.join(folder, "bosses_front.png")
    bpy.ops.render.render(write_still=True)
    # The elite up close, from the front and from the game camera's height (55 degrees down).
    camera.data.ortho_scale = 3.2
    for view, location, tilt in [("front", (-4.8, -20.0, 1.15), 90), ("above", (-4.8, -11.5, 17.5), 35)]:
        camera.location = location
        camera.rotation_euler = Euler((math.radians(tilt), 0, 0))
        scene.render.resolution_x = 900
        scene.render.resolution_y = 900
        scene.render.filepath = os.path.join(folder, f"stalker_{view}.png")
        bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    if "--export" in sys.argv:
        only = sys.argv[sys.argv.index("--only") + 1] if "--only" in sys.argv else None
        for boss in BOSSES + ELITES:
            if only in (None, boss):
                export_boss(boss)
    if "--render" in sys.argv:
        render(sys.argv[sys.argv.index("--render") + 1])
