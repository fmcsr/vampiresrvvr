"""The hero: a 2 m fighter in a navy tunic and a heavy navy cloak with a wolf's pelt on its shoulders, a red
sash at his waist, on the rig of the Universal Animation Library, with a sword in the right hand. His body
and clothes are made in hero_coat.py (what is always under his armor), what he can put on in hero_armor.py,
hero_helmets.py, hero_chests.py, hero_gloves.py and hero_cloaks.py, his hair and beard in hero_hair.py, and
his clips in hero_moves.py. Eyes and brows come from Quaternius' CC0 base characters.

The packs aren't in the repo: download the free [Standard] versions of Universal Base Characters,
Modular Character Outfits - Fantasy and Universal Animation Library 1 and 2 from quaternius.itch.io
into art/sources/quaternius/ (see art/README.md for the layout).

He is exported wearing every kind of helmet, chest armor, gloves, boots and cloak at once; the game shows the
meshes of what's worn and hides the rest (HeroLook).

blender --background --factory-startup --python art/blender/hero.py -- [--export | --moves | --pieces <names> | --sheet <folder> | --gear <folder>]
--export dresses him, keeps him in art/build/hero/dressed.blend and writes models/hero/hero.gltf (with its
.bin and textures): the model, the gear and the clips the game plays. --moves exports new clips on the hero
as last dressed, in seconds. --pieces makes the pieces named anew (hero_coat.pieces()) on the hero as last dressed
and exports him. --sheet renders contact sheets of the animation library's clips (a few moments
of each). --gear renders the hero as last dressed in every look, standing and running, front and back.
"""
import json
import math
import os
import random
import sys

import bpy
from mathutils import Matrix, Vector

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import painted as P  # noqa: E402
from stamp import stamp  # noqa: E402
import hero_gear as G  # noqa: E402
import hero_moves as M  # noqa: E402
import posing as X  # noqa: E402
import skeleton as K  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SOURCES = os.path.join(ROOT, "art", "sources", "quaternius")
OUTFIT = os.path.join(SOURCES, "outfits_fantasy", "glTF", "Outfits", "Male_Ranger.gltf")
BODY = os.path.join(SOURCES, "base_characters", "glTF", "Superhero_Male_FullBody.gltf")
LIBRARIES = [os.path.join(SOURCES, "animation_library", name) for name in ("UAL1_Standard.glb", "UAL2_Standard.glb")]
EXPORT = os.path.join(ROOT, "models", "hero", "hero.gltf")
# The hero as the last whole export dressed him: his clothes take minutes to make, his moves seconds.
DRESSED = os.path.join(ROOT, "art", "build", "hero", "dressed.blend")
# How large textures are in the game: he's about 110 px tall in play and 700 in the inventory and the camp
# (twice that on a large screen), so only what covers at least so much of him (m2 of cloth or steel) gets the
# large ones, and what's painted in the occlusion-roughness-metal ones is coarse anyway. DRESSED keeps them all
# as large as they were baked, for the icons.
TEXTURE_SIZE, SMALL_TEXTURE, LARGE_PIECE = 1024, 512, 0.45

# Clips worth a look for each thing the hero does (--sheet).
CANDIDATES = [
    "Idle_Loop", "Sword_Idle", "Jog_Fwd_Loop", "Sprint_Loop", "Sword_Regular_A", "Sword_Regular_B",
    "Sword_Regular_C", "Sword_Attack", "Melee_Hook", "Sword_Dash", "Roll", "Hit_Chest", "Hit_Knockback",
    "Death01", "Jump_Start", "Jump_Land", "NinjaJump_Start", "NinjaJump_Land", "Spell_Simple_Shoot",
    "Spell_Simple_Enter", "OverhandThrow", "Sword_Block", "Shield_OneShot", "Sword_Heavy_Combo",
]

rng = random.Random(11)


def import_gltf(path):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    return [obj for obj in bpy.data.objects if obj not in before]


def armature_of(objects):
    return next(obj for obj in objects if obj.type == 'ARMATURE')


def rebind(mesh, armature):
    """Moves a skinned mesh onto another armature with the same bone names."""
    world = mesh.matrix_world.copy()
    mesh.parent = armature
    mesh.matrix_world = world
    for modifier in mesh.modifiers:
        if modifier.type == 'ARMATURE':
            modifier.object = armature


def sword(armature):
    """A plain stand-in for the weapon in the right hand, which the game swaps for the item's own model (a
    Blender bone child sits at the bone's tail, the knuckles; the hand runs along the bone's Y axis)."""
    parts = [P.block("blade", (0.032, 0.007, 0.42), rng, jitter=0.0, bevel_width=0.006, location=(0, 0, 0.55)),
             P.block("guard", (0.12, 0.022, 0.022), rng, jitter=0.0, bevel_width=0.008, location=(0, 0, 0.11)),
             P.block("grip", (0.017, 0.017, 0.085), rng, jitter=0.0, bevel_width=0.004, location=(0, 0, 0.0)),
             P.block("pommel", (0.028, 0.028, 0.028), rng, jitter=0.0, bevel_width=0.008, location=(0, 0, -0.1))]
    blade = P.join(parts, "Sword")
    # The joined object starts out at the first part's place (the blade's middle); move its origin
    # back to the middle of the grip, where it's held.
    P.bake_transform(blade)
    steel = bpy.data.materials.new("Steel")
    steel.use_nodes = True
    principled = steel.node_tree.nodes['Principled BSDF']
    principled.inputs['Base Color'].default_value = (0.55, 0.56, 0.6, 1.0)
    principled.inputs['Metallic'].default_value = 0.7
    principled.inputs['Roughness'].default_value = 0.4
    blade.data.materials.append(steel)
    P.flat_shade(blade)
    blade.parent = armature
    blade.parent_type = 'BONE'
    blade.parent_bone = "hand_r"
    put_in_hand(blade)
    return blade


def put_in_hand(blade):
    """The weapon's place in the fist, aslant in it the way the moves hold it (posing.TILT)."""
    blade.location = SWORD_OFFSET
    blade.rotation_euler = (Matrix.Rotation(-math.radians(X.TILT), 3, 'X') @ Matrix.Rotation(math.pi / 2.0, 3, 'Z')).to_euler()


# The middle of the sword's grip in the hand bone's tail space: the hand bone is short (its tail is
# 4.4 cm past the wrist), so the fist is 3 cm further along it and 2.5 cm toward the palm. The blade
# leaves the fist on the thumb's side (the bone's +Z). Chosen from close-up renders.
SWORD_OFFSET = (-0.025, 0.03, 0.0)


def build_hero(actions, baked=True, only=None):
    """The outfit pack's rig wearing the clothes and the hair made on it (hero_coat.py), the base character's
    eyes and brows, and a sword in hand. The clothes fall in one of the library's poses."""
    # Not at the top: they need this module whole.
    import hero_coat as C
    import hero_armor  # noqa: F401 (hero_coat asks for it)
    outfit = import_gltf(OUTFIT)
    armature = armature_of(outfit)
    armature.name = "Hero"
    for obj in outfit:
        if obj is not armature:
            bpy.data.objects.remove(obj)
    for obj in import_gltf(BODY):
        if obj.type != 'MESH' or obj.name.startswith("SuperHero_Male"):
            continue
        rebind(obj, armature)
        if obj.name.startswith("Eyebrows"):
            G.tint_hair(obj)
    for obj in [obj for obj in bpy.data.objects if obj is not armature and obj.parent is not armature]:
        bpy.data.objects.remove(obj)
    sword(armature)
    C.dress(armature, actions, only=only, baked=baked)
    return armature


def load_libraries():
    """The animation libraries' clips, as actions; their own mannequins are deleted."""
    for path in LIBRARIES:
        for obj in import_gltf(path):
            bpy.data.objects.remove(obj)
    return {action.name: action for action in bpy.data.actions}


def play(armature, action, local_frame, scene_frame):
    """Shows `action` at its `local_frame` when the scene is at `scene_frame` (an NLA strip)."""
    armature.animation_data_create()
    track = armature.animation_data.nla_tracks.new()
    strip = track.strips.new(action.name, int(scene_frame - local_frame), action)
    if hasattr(strip, "action_slot") and strip.action_slot is None and len(action.slots):
        strip.action_slot = action.slots[0]


def duplicate(armature):
    """A linked copy of the hero (armature and parts)."""
    bpy.ops.object.select_all(action='DESELECT')
    armature.select_set(True)
    for child in armature.children_recursive:
        child.select_set(True)
    bpy.context.view_layer.objects.active = armature
    bpy.ops.object.duplicate(linked=True)
    return bpy.context.view_layer.objects.active


def label(text, at):
    curve = bpy.data.curves.new(text, 'FONT')
    curve.body = text
    curve.size = 0.3
    curve.align_x = 'LEFT'
    obj = bpy.data.objects.new(text, curve)
    obj.location = at
    obj.rotation_euler = Euler((math.pi / 2, 0.0, 0.0))
    bpy.context.scene.collection.objects.link(obj)


def sheet(folder, clips, phases=(0.15, 0.4, 0.65, 0.9), rows_per_page=6):
    """Contact sheets: each clip on a row, the hero at a few moments of it, seen from the front-left
    and above like the game camera (orthographic)."""
    os.makedirs(folder, exist_ok=True)
    actions = load_libraries()
    hero = build_hero(actions, baked=False)
    scene = bpy.context.scene
    scene.render.engine = 'BLENDER_EEVEE'
    scene.eevee.taa_render_samples = 16
    scene.view_settings.view_transform = 'Standard'
    world = bpy.data.worlds.new("studio")
    world.use_nodes = True
    world.node_tree.nodes['Background'].inputs['Color'].default_value = (0.78, 0.77, 0.75, 1.0)
    world.node_tree.nodes['Background'].inputs['Strength'].default_value = 0.9
    scene.world = world
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", 'SUN'))
    sun.data.energy = 3.0
    sun.rotation_euler = Euler((math.radians(45), 0, math.radians(-30)))
    scene.collection.objects.link(sun)
    scene_frame = 2000
    pages = [clips[i:i + rows_per_page] for i in range(0, len(clips), rows_per_page)]
    for page_index, page in enumerate(pages):
        placed = []
        for row, name in enumerate(page):
            action = actions.get(name)
            if action is None:
                print("MISSING", name)
                continue
            start, end = action.frame_range
            for column, phase in enumerate(phases):
                copy = duplicate(hero)
                # Copies of the hidden original start out hidden too.
                for part in [copy] + list(copy.children_recursive):
                    part.hide_render = False
                copy.location = (column * 1.7, 0.0, -row * 2.7)
                play(copy, action, start + (end - start) * phase, scene_frame)
                placed.append(copy)
            label("%s  %.2f s" % (name, (end - start) / scene.render.fps), (-0.6, -0.6, -row * 2.7 + 2.15))
        hero.hide_render = True
        for child in hero.children_recursive:
            child.hide_render = True
        camera = bpy.data.objects.new("sheet_cam", bpy.data.cameras.new("sheet_cam"))
        camera.data.type = 'ORTHO'
        camera.data.ortho_scale = max(len(page) * 2.7, len(phases) * 1.7 + 1.0) + 0.6
        height = len(page) * 2.7
        middle = Vector(((len(phases) - 1) * 1.7 * 0.5, 0.0, -height * 0.5 + 2.0))
        direction = Vector((-0.35, -1.0, 0.45)).normalized()
        camera.location = middle + direction * 30.0
        camera.rotation_euler = (middle - camera.location).to_track_quat('-Z', 'Y').to_euler()
        scene.collection.objects.link(camera)
        scene.camera = camera
        scene.frame_set(scene_frame)
        scene.render.resolution_x = 1100
        scene.render.resolution_y = int(1100 * height / (len(phases) * 1.7 + 1.0))
        scene.render.filepath = os.path.join(folder, "sheet_%d.png" % page_index)
        bpy.ops.render.render(write_still=True)
        for obj in placed:
            for child in list(obj.children_recursive):
                bpy.data.objects.remove(child)
            bpy.data.objects.remove(obj)
        for obj in [o for o in scene.objects if o.type == 'FONT' or o.name.startswith("sheet_cam")]:
            bpy.data.objects.remove(obj)


# --- Export -----------------------------------------------------------------------------------------

def simplify_materials(objects):
    """Gives the pack's brows and eyes a dull finish where they bring none, and scales their textures down.
    The materials made here stay as they are."""
    for obj in objects:
        for slot in obj.material_slots:
            material = slot.material
            if material is None or material.node_tree is None or material.name.startswith("Gear_"):
                continue
            principled = next((n for n in material.node_tree.nodes if n.type == 'BSDF_PRINCIPLED'), None)
            if principled is None:
                continue
            if not principled.inputs['Metallic'].links:
                principled.inputs['Metallic'].default_value = 0.0
            if not principled.inputs['Roughness'].links:
                principled.inputs['Roughness'].default_value = 0.8
            for node in material.node_tree.nodes:
                image = getattr(node, "image", None)
                if node.type == 'TEX_IMAGE' and image and max(image.size) > TEXTURE_SIZE:
                    image.scale(TEXTURE_SIZE, TEXTURE_SIZE)


def fit_textures(objects):
    """Scales the textures of his clothes and gear to how much of him each covers."""
    covers = {}
    for obj in objects:
        for slot in obj.material_slots:
            if slot.material and slot.material.name.startswith("Gear_"):
                covers[slot.material] = covers.get(slot.material, 0.0) + sum(polygon.area for polygon in obj.data.polygons)
    for material, area in covers.items():
        size = TEXTURE_SIZE if area >= LARGE_PIECE else SMALL_TEXTURE
        for node in material.node_tree.nodes:
            image = getattr(node, "image", None)
            if node.type == 'TEX_IMAGE' and image:
                most = size // 2 if image.name.split(".")[0].endswith("_orm") else size
                if max(image.size) > most:
                    image.scale(most, most)
        print("TEXTURES %s %.2f m2: %d px" % (material.name, area, size))


def drop_tracks(path, start):
    """Takes the tracks of the bones whose names begin with start out of an exported model's clips: the
    game moves those itself (scripts/player/hero_cloth.gd)."""
    with open(path, encoding="utf-8") as file:
        data = json.load(file)
    loose = {index for index, node in enumerate(data["nodes"]) if node.get("name", "").startswith(start)}
    for clip in data.get("animations", []):
        clip["channels"] = [channel for channel in clip["channels"] if channel["target"].get("node") not in loose]
        used = sorted({channel["sampler"] for channel in clip["channels"]})
        clip["samplers"] = [clip["samplers"][index] for index in used]
        for channel in clip["channels"]:
            channel["sampler"] = used.index(channel["sampler"])
    with open(path, "w", encoding="utf-8") as file:
        json.dump(data, file, ensure_ascii=False, separators=(",", ":"))


def change_pieces(names):
    """Makes the pieces named anew and puts them on the hero as the last whole export dressed him."""
    build_hero(load_libraries(), only=names)
    fresh = {obj for obj in bpy.data.objects if obj.type == 'MESH' and any(obj.name == name or obj.name.startswith(name + "_") for name in names)}
    for obj in fresh:
        obj.parent = None
        obj.modifiers.clear()
    found = [obj.name for obj in fresh]
    path = os.path.join(os.path.dirname(DRESSED), "pieces.blend")
    bpy.data.libraries.write(path, fresh)
    bpy.ops.wm.open_mainfile(filepath=DRESSED)
    hero = bpy.data.objects["Hero"]
    for name in found:
        old = bpy.data.objects.get(name)
        if old:
            for material in list(old.data.materials):
                for node in [node for node in material.node_tree.nodes if node.type == 'TEX_IMAGE' and node.image]:
                    bpy.data.images.remove(node.image)
                bpy.data.materials.remove(material)
            bpy.data.meshes.remove(old.data)
    with bpy.data.libraries.load(path) as (_theirs, ours):
        ours.objects = found
    for obj in ours.objects:
        bpy.context.scene.collection.objects.link(obj)
        K.bind([obj], hero)
    bpy.ops.wm.save_as_mainfile(filepath=DRESSED, copy=True)
    os.remove(path)


def export_hero(moves_only=False):
    """Exports the hero with his clips; moves_only: dressed as the last whole export left him."""
    if moves_only:
        bpy.ops.wm.open_mainfile(filepath=DRESSED)
        hero = bpy.data.objects["Hero"]
        put_in_hand(bpy.data.objects["Sword"])
        actions = load_libraries()
    else:
        actions = load_libraries()
        hero = build_hero(actions)
        os.makedirs(os.path.dirname(DRESSED), exist_ok=True)
        bpy.ops.wm.save_as_mainfile(filepath=DRESSED, copy=True)
    keep = M.build(hero, actions)
    for action in list(bpy.data.actions):
        if action not in keep.values():
            bpy.data.actions.remove(action)
    # One NLA track per clip: the exporter writes each track as an animation named after it.
    hero.animation_data_create()
    for game_name, action in keep.items():
        track = hero.animation_data.nla_tracks.new()
        track.name = game_name
        strip = track.strips.new(game_name, int(action.frame_range[0]), action)
        if hasattr(strip, "action_slot") and len(action.slots):
            strip.action_slot = action.slots[0]
    parts = [hero] + list(hero.children_recursive)
    simplify_materials([obj for obj in parts if obj.type == 'MESH'])
    fit_textures([obj for obj in parts if obj.type == 'MESH'])
    os.makedirs(os.path.dirname(EXPORT), exist_ok=True)
    bpy.ops.object.select_all(action='DESELECT')
    for obj in parts:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = hero
    bpy.ops.export_scene.gltf(filepath=EXPORT, export_format='GLTF_SEPARATE', use_selection=True, export_yup=True,
            export_animations=True, export_animation_mode='NLA_TRACKS', export_force_sampling=True,
            export_optimize_animation_size=True, export_def_bones=False, export_apply=False)
    drop_tracks(EXPORT, "cloth_")
    stamp(EXPORT)
    for game_name, action in keep.items():
        start, end = action.frame_range
        print("CLIP %s %.2f s" % (game_name, (end - start) / bpy.context.scene.render.fps))
    print("EXPORTED", EXPORT)


# Looks for --gear: the free kit's (ItemGenerator.BASIC_BASES), then every kind of each slot in turn (""
# for nothing worn) with the rest of the kit.
KIT = {"helmet": "Circlet", "chest": "Tunic", "gloves": "Bracers", "boots": "Boots", "cloak": "Cloak"}
GEAR_LOOKS = [("kit", KIT)] + [(f"{slot}_{base or 'none'}", {**KIT, slot: base}) for slot, looks in G.LOOKS.items() for base in looks if base != KIT[slot]]


def gear_sheet(folder):
    """Renders the hero in every look (GEAR_LOOKS), standing and mid-stride, from the front and the
    back: <look>_<pose>_<view>.png."""
    os.makedirs(folder, exist_ok=True)
    bpy.ops.wm.open_mainfile(filepath=DRESSED)
    hero = bpy.data.objects["Hero"]
    actions = load_libraries()
    scene = bpy.context.scene
    scene.render.engine = 'BLENDER_EEVEE'
    scene.eevee.taa_render_samples = 16
    scene.view_settings.view_transform = 'Standard'
    world = bpy.data.worlds.new("studio")
    world.use_nodes = True
    world.node_tree.nodes['Background'].inputs['Color'].default_value = (0.45, 0.45, 0.46, 1.0)
    world.node_tree.nodes['Background'].inputs['Strength'].default_value = 0.8
    scene.world = world
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", 'SUN'))
    sun.data.energy = 3.0
    sun.rotation_euler = Euler((math.radians(50), 0, math.radians(-30)))
    scene.collection.objects.link(sun)
    camera = bpy.data.objects.new("gear_cam", bpy.data.cameras.new("gear_cam"))
    camera.data.type = 'ORTHO'
    camera.data.ortho_scale = 2.3
    scene.collection.objects.link(camera)
    scene.camera = camera
    scene.render.resolution_x = 420
    scene.render.resolution_y = 600
    for pose, clip, phase in (("idle", "Sword_Idle", 0.0), ("run", "Jog_Fwd_Loop", 0.3)):
        if hero.animation_data:
            for track in list(hero.animation_data.nla_tracks):
                hero.animation_data.nla_tracks.remove(track)
        action = actions[clip]
        start, end = action.frame_range
        play(hero, action, start + (end - start) * phase, 1)
        scene.frame_set(1)
        for look, worn in GEAR_LOOKS:
            G.show(hero, worn)
            for view, direction in (("front", Vector((-0.5, -1.0, 0.25))), ("back", Vector((0.4, 1.0, 0.3)))):
                middle = Vector((0.0, 0.0, 0.95))
                camera.location = middle + direction.normalized() * 10.0
                camera.rotation_euler = (middle - camera.location).to_track_quat('-Z', 'Y').to_euler()
                scene.render.filepath = os.path.join(folder, f"{look}_{pose}_{view}.png")
                bpy.ops.render.render(write_still=True)
    print("GEAR SHEET", folder)


def main():
    P.reset_scene()
    if "--gear" in sys.argv:
        gear_sheet(sys.argv[sys.argv.index("--gear") + 1])
    elif "--sheet" in sys.argv:
        folder = sys.argv[sys.argv.index("--sheet") + 1]
        clips = [arg for arg in sys.argv[sys.argv.index("--sheet") + 2:] if not arg.startswith("--")] or CANDIDATES
        sheet(folder, clips)
    elif "--export" in sys.argv:
        export_hero()
    elif "--moves" in sys.argv:
        export_hero(moves_only=True)
    elif "--pieces" in sys.argv:
        change_pieces(sys.argv[sys.argv.index("--pieces") + 1:])
        export_hero(moves_only=True)


if __name__ == "__main__":
    main()
