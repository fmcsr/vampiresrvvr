"""The hero: a 2 m warrior with human proportions, assembled from Quaternius' CC0 packs (the ranger outfit
in its brown colors, the superhero head with its eyes and eyebrows) on the rig of the Universal
Animation Library, with a sword in the right hand.

The packs aren't in the repo: download the free [Standard] versions of Universal Base Characters,
Modular Character Outfits - Fantasy and Universal Animation Library 1 and 2 from quaternius.itch.io
into art/sources/quaternius/ (see art/README.md for the layout).

The gear the hero can wear (every kind of helmet, chest armor and boots, and hair and a beard for a
bare head) is built onto the same rig by hero_gear.py and exported with it; the game shows the pieces
of what's worn and hides the rest (Player.dress).

blender --background --factory-startup --python art/blender/hero.py -- [--export] [--sheet <folder>] [--gear <folder>]
--export writes models/hero/hero.gltf (with its .bin and textures) holding the model, its gear and the
clips the game plays (CLIPS). --sheet renders contact sheets of candidate clips (a few moments of each).
--gear renders the hero in every look, standing and running, from the front and the back.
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
import hero_gear as G  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SOURCES = os.path.join(ROOT, "art", "sources", "quaternius")
OUTFIT = os.path.join(SOURCES, "outfits_fantasy", "glTF", "Outfits", "Male_Ranger.gltf")
OUTFIT_COLORS = os.path.join(SOURCES, "outfits_fantasy", "Textures", "Ranger", "T_Ranger_3_BaseColor.png")
BODY = os.path.join(SOURCES, "base_characters", "glTF", "Superhero_Male_FullBody.gltf")
LIBRARIES = [os.path.join(SOURCES, "animation_library", name) for name in ("UAL1_Standard.glb", "UAL2_Standard.glb")]
EXPORT = os.path.join(ROOT, "models", "hero", "hero.gltf")
# Textures are scaled down to this size: the hero is about 80 px tall on screen.
TEXTURE_SIZE = 1024

# Clips worth a look for each thing the hero does (--sheet).
CANDIDATES = [
    "Idle_Loop", "Sword_Idle", "Jog_Fwd_Loop", "Sprint_Loop", "Sword_Regular_A", "Sword_Regular_B",
    "Sword_Regular_C", "Sword_Attack", "Melee_Hook", "Sword_Dash", "Roll", "Hit_Chest", "Hit_Knockback",
    "Death01", "Jump_Start", "Jump_Land", "NinjaJump_Start", "NinjaJump_Land", "Spell_Simple_Shoot",
    "Spell_Simple_Enter", "OverhandThrow", "Sword_Block", "Shield_OneShot", "Sword_Heavy_Combo",
]

# The clips the game plays: game name: library clip. They're exported under the game's names, so the
# game doesn't depend on the library's.
CLIPS = {
    "Idle": "Sword_Idle",
    "Run": "Jog_Fwd_Loop",
    "Swing_A": "Sword_Regular_A",
    "Swing_B": "Sword_Regular_B",
    "Swing_C": "Sword_Attack",
    "Hit": "Hit_Chest",
    "Death": "Death01",
    "Roll": "Roll",
    # Power casts, played on the upper body: Fire Wave; Frost Nova, Heaven's Wrath and Sword Rain;
    # Soul Chain; Bone Shield; War Cry (crouched, the sword raised high).
    "Cast_Shoot": "Spell_Simple_Shoot",
    "Cast_Raise": "Spell_Simple_Enter",
    "Throw": "OverhandThrow",
    "Block": "Sword_Block",
    "Roar": "Shield_Dash",
    # Drinking a healing potion (on the upper body, so the legs keep running).
    "Drink": "Consume",
}
# Clips joined end to end into one: game name: library clips in order (the leap's take-off and landing).
JOINED = {"Leap": ["NinjaJump_Start", "NinjaJump_Land"]}
# Clips played backward: the roll back, for a roll away from where the hero faces.
REVERSED = {"Roll_Back": "Roll"}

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


def keep_head(mesh):
    """Deletes every vertex of a full body except the head and neck (by their strongest bone): the
    outfit brings its own body."""
    keep = {mesh.vertex_groups[name].index for name in ("Head", "neck_01") if name in mesh.vertex_groups}
    bm = bmesh.new()
    bm.from_mesh(mesh.data)
    deform = bm.verts.layers.deform.active
    doomed = []
    for vertex in bm.verts:
        weights = vertex[deform]
        strongest = max(weights.items(), key=lambda item: item[1])[0] if len(weights) else None
        if strongest not in keep:
            doomed.append(vertex)
    bmesh.ops.delete(bm, geom=doomed, context='VERTS')
    bm.to_mesh(mesh.data)
    bm.free()


def recolor(objects, path):
    """Swaps the outfit's color texture (the pack's third, brown set of colors)."""
    image = bpy.data.images.load(path, check_existing=True)
    for obj in objects:
        if obj.type != 'MESH':
            continue
        for slot in obj.material_slots:
            if slot.material is None or slot.material.node_tree is None:
                continue
            for node in slot.material.node_tree.nodes:
                if node.type == 'TEX_IMAGE' and node.image and "Ranger_BaseColor" in node.image.name:
                    node.image = image


def sword(armature):
    """A plain longsword held in the right hand (a Blender bone child sits at the bone's tail, the
    knuckles; the hand runs along the bone's Y axis)."""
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
    blade.location = SWORD_OFFSET
    blade.rotation_euler = Euler(SWORD_ROTATION)
    return blade


# The middle of the sword's grip in the hand bone's tail space: the hand bone is short (its tail is
# 4.4 cm past the wrist), so the fist is 3 cm further along it and 2.5 cm toward the palm. The blade
# leaves the fist on the thumb's side (the bone's +Z). Chosen from close-up renders.
SWORD_OFFSET = (-0.025, 0.03, 0.0)
SWORD_ROTATION = (0.0, 0.0, 0.0)


def build_hero():
    """The outfit with its rig, the head, eyes and eyebrows of the superhero body, and the sword."""
    outfit = import_gltf(OUTFIT)
    armature = armature_of(outfit)
    armature.name = "Hero"
    recolor(outfit, OUTFIT_COLORS)
    body = import_gltf(BODY)
    for obj in body:
        if obj.type != 'MESH':
            continue
        if obj.name.startswith("SuperHero_Male"):
            keep_head(obj)
            obj.name = "Head"
        rebind(obj, armature)
    for obj in body:
        if obj.type in ('ARMATURE', 'EMPTY'):
            bpy.data.objects.remove(obj)
    sword(armature)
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
    hero = build_hero()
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

def _channelbag(action):
    """The F-curves of an action's first slot (Blender's layered actions)."""
    return action.layers[0].strips[0].channelbag(action.slots[0])


def join(name, parts):
    """A new action made of the parts' keys one after the other (one frame apart)."""
    joined = bpy.data.actions.new(name)
    slot = joined.slots.new(id_type='OBJECT', name="Hero")
    bag = joined.layers.new("Layer").strips.new(type='KEYFRAME').channelbags.new(slot)
    offset = 0.0
    for part in parts:
        start, end = part.frame_range
        for source in _channelbag(part).fcurves:
            curve = bag.fcurves.find(source.data_path, index=source.array_index)
            if curve is None:
                curve = bag.fcurves.new(source.data_path, index=source.array_index)
            for key in source.keyframe_points:
                point = curve.keyframe_points.insert(key.co.x - start + offset, key.co.y, options={'FAST'})
                point.interpolation = key.interpolation
        offset += end - start + 1.0
    for curve in bag.fcurves:
        curve.update()
    joined.use_frame_range = False
    return joined


def reverse(name, source):
    """A new action with the source's keys in reverse order (its last frame first)."""
    reversed_action = bpy.data.actions.new(name)
    slot = reversed_action.slots.new(id_type='OBJECT', name="Hero")
    bag = reversed_action.layers.new("Layer").strips.new(type='KEYFRAME').channelbags.new(slot)
    start, end = source.frame_range
    for curve_in in _channelbag(source).fcurves:
        curve = bag.fcurves.new(curve_in.data_path, index=curve_in.array_index)
        for key in curve_in.keyframe_points:
            point = curve.keyframe_points.insert(start + end - key.co.x, key.co.y, options={'FAST'})
            point.interpolation = 'LINEAR'
        curve.update()
    reversed_action.use_frame_range = False
    return reversed_action


def simplify_materials(objects):
    """Keeps only the color textures, scaled down: the hero is small on screen, and the painted look
    comes from color, not from normal or roughness maps."""
    for obj in objects:
        for slot in obj.material_slots:
            material = slot.material
            # The gear's baked materials keep their own finish (steel and mail some shine).
            if material is None or material.node_tree is None or material.name.startswith("Gear_"):
                continue
            principled = next((n for n in material.node_tree.nodes if n.type == 'BSDF_PRINCIPLED'), None)
            if principled is None:
                continue
            for socket_name in ("Normal", "Metallic", "Roughness"):
                for link in list(principled.inputs[socket_name].links):
                    material.node_tree.links.remove(link)
            principled.inputs['Metallic'].default_value = 0.0
            principled.inputs['Roughness'].default_value = 0.8
            # Every texture, even one reaching the color through a node in between (the peasant
            # parts' color is multiplied by a tint on import).
            for node in material.node_tree.nodes:
                image = getattr(node, "image", None)
                if node.type == 'TEX_IMAGE' and image and max(image.size) > TEXTURE_SIZE:
                    image.scale(TEXTURE_SIZE, TEXTURE_SIZE)


def export_hero():
    actions = load_libraries()
    hero = build_hero()
    G.add_gear(hero)
    keep = {}
    for game_name, clip in CLIPS.items():
        action = actions[clip]
        action.name = game_name
        keep[game_name] = action
    for game_name, parts in JOINED.items():
        keep[game_name] = join(game_name, [actions[clip] for clip in parts])
    for game_name, clip in REVERSED.items():
        keep[game_name] = reverse(game_name, actions[clip])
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
    os.makedirs(os.path.dirname(EXPORT), exist_ok=True)
    bpy.ops.object.select_all(action='DESELECT')
    for obj in parts:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = hero
    bpy.ops.export_scene.gltf(filepath=EXPORT, export_format='GLTF_SEPARATE', use_selection=True, export_yup=True,
            export_animations=True, export_animation_mode='NLA_TRACKS', export_force_sampling=True,
            export_optimize_animation_size=True, export_def_bones=False, export_apply=False)
    for game_name, action in keep.items():
        start, end = action.frame_range
        print("CLIP %s %.2f s" % (game_name, (end - start) / bpy.context.scene.render.fps))
    print("EXPORTED", EXPORT)


# Looks for --gear: the free kit's, then each kind of helmet, chest armor and boots in turn ("" for
# nothing worn) with the rest of the kit.
KIT = {"helmet": "Hood", "chest": "Jerkin", "boots": "Boots"}
GEAR_LOOKS = [("kit", KIT)] + [(f"{slot}_{base or 'none'}", {**KIT, slot: base}) for slot, bases in
                                (("helmet", ["", "Coif", "Helm", "Sallet"]), ("chest", ["", "Robe", "Hauberk", "Cloak"]),
                                 ("boots", ["", "Greaves", "Treads", "Sabatons"])) for base in bases]


def gear_sheet(folder):
    """Renders the hero in every look (GEAR_LOOKS), standing and mid-stride, from the front and the
    back: <look>_<pose>_<view>.png."""
    os.makedirs(folder, exist_ok=True)
    actions = load_libraries()
    hero = build_hero()
    G.add_gear(hero)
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


if __name__ == "__main__":
    main()
