"""The three bosses and the elite on the hero's rig, so they play the Universal Animation Library's clips:
the Grave Warden (a dead gravekeeper: a skull in a torn hood, a heavy cloak over rusted mail, a siege
crossbow), the Blood Butcher (a hulking brute in a stitched sack and an iron faceplate, a leather apron,
a cleaver on an axe's haft), the Bone King (skeleton.py's biggest skeleton, crowned in gold, with a
horn-topped staff) and the Hooded Stalker, the elite that hunts the hero (an assassin in torn dark
cloth, a curved dagger in each hand). What they wear and carry is built in boss_gear.py; each one is a
single mesh with one baked set of textures. Their eyes glow (GlowEyes, recolored by the game); the game
scales them up and tints them (resources/bosses/, resources/enemies/hooded_stalker.tres).

Needs the Quaternius packs, the bone scans and the scanned surfaces in art/sources/ (see art/README.md).

blender --background --factory-startup --python art/blender/bosses.py -- [--export] [--only <name>] [--render <folder>]
--export writes models/bosses/<boss>.gltf with its .bin and textures and the clips bosses play (CLIPS),
and models/elites/<elite>.gltf with the clips elites play (ELITE_CLIPS); --only exports just that one.
--render renders the exported bosses and elites beside the hero, posed in their stance.
"""
import math
import os
import sys
import types

import bpy
from mathutils import Euler, Matrix, Vector, noise

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import boss_gear as W  # noqa: E402
import hero as H  # noqa: E402
import hero_gear as G  # noqa: E402
import painted as P  # noqa: E402
import skeleton as K  # noqa: E402
from stamp import stamp  # noqa: E402

ROOT = H.ROOT
EXPORT = os.path.join(ROOT, "models", "bosses", "%s.gltf")
ELITE_EXPORT = os.path.join(ROOT, "models", "elites", "%s.gltf")
# Rays for each texel when the surfaces are baked.
SAMPLES = 16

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


def begin(name, outfit, names):
    """A fresh scene with an outfit's rig, the parts of it named (loose), the library's clips and the
    boss's walk; returns (its Dresser, the parts by name, the clips made here)."""
    P.reset_scene()
    K.SURFACES.clear()
    H.rng.seed(name)
    W.rng.seed(name)
    objects = H.import_gltf(W.OUTFITS % outfit)
    rig = H.armature_of(objects)
    rig.name = "Rig"
    rig.data.pose_position = 'REST'
    bpy.context.view_layer.update()
    parts = {}
    for obj in objects:
        if obj.type == 'MESH' and obj.name in names:
            parts[obj.name] = W.loose(obj)
        elif obj is not rig:
            bpy.data.objects.remove(obj)
    rig.data.pose_position = 'POSE'
    H.load_libraries()
    # The walk's fingers grip the weapon as in the stance.
    walks = {} if name in ELITES else K.mocap_clips(rig, {"Walk": WALKS[name]}, bpy.data.actions.get(CLIPS["Stance"]))
    return W.Dresser(rig), parts, walks


def finish(d, name, glows, action, phase):
    """Joins the parts, bakes their surfaces (in a pose the boss is often in, so its folds shade it as
    they fall) and adds what glows; returns the rig."""
    body = d.assemble()
    K.bind([body], d.rig)
    # What the cloth fell on is still around, and would shade it.
    for obj in bpy.context.scene.objects:
        obj.hide_render = obj is not body
    W.strike(d.rig, action, phase)
    P.setup_cycles(SAMPLES)
    os.makedirs(K.BUILD, exist_ok=True)
    K.bake_all(body, K.TEXTURE_SIZE, name)
    W.relax(d.rig)
    glow = W.glowing(glows)
    glow.hide_render = False
    K.bind([glow], d.rig)
    print("BUILT %s: %d triangles" % (name, W.triangles(body) + W.triangles(glow)))
    return d.rig


def build_grave_warden():
    """One of the dead who buried the others: a skull deep in a torn hood, rusted mail under a heavy cloak
    and a mantle, a spade on its back, a lantern and keys at its belt, a siege crossbow in its hand."""
    d, parts, walks = begin("grave_warden", "Male_Ranger", ("Male_Ranger_Arms", "Male_Ranger_Legs", "Male_Ranger_Feet_Boots"))
    walk = walks["Walk"]
    pose = W.Pose(d.rig, walk, 0.27)
    shirt = W.take(G.PARTS % "Male_Peasant_Body")
    arms, legs, boots = [parts["Male_Ranger_" + part] for part in ("Arms", "Legs", "Feet_Boots")]
    cloak_wool = W.wool("cloak", (0.05, 0.05, 0.042), mud=(0.2, 0.95), worn=(0.14, 0.13, 0.1), ash=0.12)
    hood_wool = W.wool("hood", (0.068, 0.064, 0.05), worn=(0.175, 0.158, 0.118), ash=0.12)
    under = W.wool("under", (0.05, 0.04, 0.032), mud=(0.3, 0.7), ash=0.1)
    mail, iron, edge = W.mail(), W.iron(rust=0.75), W.steel()
    leather, dark = W.hide("leather", (0.21, 0.13, 0.08)), W.hide("leather_dark", (0.11, 0.075, 0.055))
    wood = K.scan_surface("wood", "weathered_planks", 0.9, (0.62, 0.5, 0.4), 0.8)
    bone = K.bone_surface("bone", ((0.34, 0.27, 0.17), (0.2, 0.145, 0.09), (0.085, 0.055, 0.035)))
    made_of = {"wood": wood, "iron": iron, "edge": edge, "leather": leather, "leather_dark": dark, "bone": bone, "brass": K.gold_surface("brass"),
               "cord": W.wool("cord", (0.3, 0.25, 0.17))}

    # The dead man: his skull and hands.
    bones, place = W.skull(d, 0.8, 1.25)
    for obj, bone_name in bones:
        d.add(obj, bone_name, bone)
    middle, half_wide, half_long, top = place

    # Legs, boots and greaves.
    G._delete_faces(legs, lambda at, normal, face: at.z > 0.96)
    d.add(K._light(legs, 700), None, under)
    greaves = W.loose(G.greaves(d.rig, boots))
    d.add(K._light(greaves, 900), None, iron)
    W.repaint(boots, {"MI": W.pack("boots", "ranger", (0.1, 0.068, 0.047), 3.2, 0.1, mud=(0.1, 0.5), ash=0.08)})
    d.add(K._light(boots, 2300), None)

    # Sleeves, and iron over the forearms.
    skin = [index for index, slot in enumerate(arms.material_slots) if slot.material and "Regular" in slot.material.name]
    G._delete_faces(arms, lambda at, normal, face: face.material_index in skin or abs(at.x) > 0.62)
    sleeves = G._bvh([arms])
    d.add(K._light(arms, 800), None, under)
    for side in (-1, 1):
        W.bracer(d, side, sleeves, iron, iron)

    # Mail to the knees, slit before and behind, belted.
    torso = G.shirt_based("hauberk", shirt, 0.011, mail)
    G._delete_faces(torso, lambda at, normal, face: at.z < 0.96)
    proxy = G._world_geometry([shirt, legs])[0]
    for side, arc in ((1, (0.3, math.pi + 0.3)), (-1, (math.pi - 0.3, math.tau - 0.3))):
        rows = W.skirt_rows(proxy, 1.02, 0.56, lambda t, side=side: 0.012 + 0.003 * (side > 0) + 0.014 * t, 0.055, arc, 11, 26)
        flap, _places = W.torn("flap", rows, lambda u, side=side: 0.86 + 0.22 * noise.noise(Vector((u * 7.0, side * 3.0, 0.0))),
                               [(0.3, 0.3, 0.02), (0.72, 0.42, 0.03)])
        W.outward(flap, Vector((0.0, 0.03, 0.8)), axis=True)
        d.add(W.ringed(flap), G._skirt_weights(1.02, 0.56, 0.03, side), mail)
    W.girdle(d, [torso], 1.075, 0.062, 0.007, leather, iron, torso)
    G._weights_from(torso, shirt)
    d.add(W.ringed(K._light(torso, 1900)), None, mail)
    rows = W.skirt_rows(proxy, 1.05, 0.42, lambda t: 0.03 + 0.045 * t, 0.075, (-0.62, 0.62), 12, 10)
    tabard, _places = W.torn("tabard", rows, lambda u: 0.84 + 0.4 * noise.noise(Vector((u * 5.0, 8.0, 0.0))), [(0.4, 0.34, 0.03), (0.8, 0.22, 0.02)])
    W.outward(tabard, Vector((0.0, 0.03, 0.8)), axis=True)
    d.add(tabard, G._skirt_weights(1.05, 0.42, 0.03), cloak_wool)

    # The cloak, then the hood and its cape over it, hung in the walk.
    wearing = [torso, arms, legs, boots]
    solid = W.dummy([pose.shape(obj) for obj in wearing])
    cloak = K._light(W.cloak(pose, solid, 1.32), 3300)
    fallen = cloak.copy()
    fallen.data = cloak.data.copy()
    bpy.context.scene.collection.objects.link(fallen)
    pose.undo(cloak, W.follow(cloak, wearing, pose))
    d.add(cloak, None, cloak_wool)
    rows = W.hood_rows(middle, W.over_body(torso, 0.014, 1.462), top + 0.075, [(0.0, 0.128), (0.14, 0.11), (0.35, 0.124), (0.58, 0.13), (0.78, 0.108), (0.92, 0.056), (1.0, 0.0)],
                       [(0.0, 0.118), (0.14, 0.112), (0.35, 0.155), (0.58, 0.172), (0.78, 0.186), (0.92, 0.12), (1.0, 0.03)],
                       [(0.0, 0.125), (0.14, 0.106), (0.4, 0.13), (0.65, 0.158), (0.82, 0.172), (0.94, 0.17), (1.0, 0.15)],
                       [(0.0, 0.0), (0.05, 1.0), (0.16, 16.0), (0.34, 36.0), (0.55, 42.0), (0.75, 40.0)], seed=2.0)
    cowl, lining = W.cowl(pose, rows, W.on_neck(1.535, 1.645), [solid, fallen], wearing, lambda angle: 0.3 - 0.17 * W.smooth(0.45, 0.95, math.sin(angle)),
                          tears=[(0.08, 0.5, 0.03), (0.21, 0.62, 0.03), (0.33, 0.4, 0.02), (0.46, 0.55, 0.03), (0.6, 0.45, 0.02), (0.74, 0.65, 0.03), (0.89, 0.42, 0.02)])
    d.add(cowl, None, hood_wool)
    d.add(W.lined(lining, middle, 1.53), None, W.wool("lining", (0.012, 0.012, 0.011), worn=(0.02, 0.019, 0.017), ash=0.0))

    W.spaulder(d, 1, iron, iron, radii=(0.128, 0.13, 0.124, 0.114), studs=edge)

    # The chain of its office over the cape, a coffin's plate hanging from it.
    cape = G._bvh([cowl])
    path = []
    for point in W.spline([(-0.17, 0.1, 1.5), (-0.185, 0.0, 1.5), (-0.13, -0.12, 1.4), (0.0, -0.17, 1.27), (0.13, -0.12, 1.4), (0.185, 0.0, 1.5), (0.17, 0.1, 1.5)], 4):
        hit, normal, _index, _distance = cape.find_nearest(point)
        path.append(hit + (normal if normal.dot(hit - Vector((0.0, 0.03, 1.4))) > 0.0 else -normal) * 0.011)
    office = [(W.chain(path, 0.052, 0.0075, 6, 3), iron)]
    lowest = min(path, key=lambda p: p.z)
    office += [(W.move(obj, Matrix.Translation(lowest + Vector((0.0, -0.006, -0.02)))), made_of[kind]) for obj, kind in W.plaque()]
    for obj, surface in office:
        G._weights_from(obj, cowl)
        d.add(obj, None, surface)

    # What it carries.
    hand = d.hand("hand_r")
    for obj, kind in W.crossbow():
        d.add(W.move(obj, hand), "hand_r", made_of[kind])
    hang = lambda p: {"pelvis": 0.6, "thigh_l": 0.4}
    hook = Vector((0.232, -0.03, 1.06))
    d.add(W.chain([hook, hook + Vector((0.012, 0.0, -0.1))], 0.032, 0.0048), hang, iron)
    lamp, core = W.lantern()
    place = Matrix.Translation(hook + Vector((0.014, 0.0, -0.085))) @ Matrix.Diagonal((1.15, 1.15, 1.15, 1.0))
    for obj, kind in lamp:
        d.add(W.move(obj, place), hang, made_of[kind])
    W.move(core, place)
    for obj, kind in W.keys():
        d.add(W.move(obj, Matrix.Translation((-0.115, -0.138, 1.055)) @ Matrix.Rotation(-0.5, 4, 'Z')), lambda p: {"pelvis": 0.6, "thigh_r": 0.4}, made_of[kind])
    for obj, kind in W.quiver():
        d.add(W.move(obj, Matrix.Translation((-0.215, 0.05, 1.04)) @ Matrix.Rotation(0.25, 4, 'X') @ Matrix.Rotation(1.3, 4, 'Z')), lambda p: {"pelvis": 0.6, "thigh_r": 0.4}, made_of[kind])
    for obj, kind in W.spade():
        d.add(W.move(obj, Matrix.Translation((0.03, 0.262, 1.27)) @ Matrix.Rotation(-0.5, 4, 'Y')), lambda p: {"spine_03": 0.6, "spine_02": 0.4}, made_of[kind])
    glows = [(W.eye(middle + Vector((side * half_wide * 0.43, -half_long * 0.66, top - half_long * 1.12)), 0.0135), "Head") for side in (-1, 1)]
    return finish(d, "grave_warden", glows + [(core, hang)], walk, 0.27), walks


def build_blood_butcher():
    """A brute with a sack tied over his head and an iron plate riveted to its front: a leather apron
    stiff with blood on his bare chest, a spiked plate chained to one shoulder, a chain round one arm,
    meat hooks at his belt, and a cleaver the size of a door on an axe's haft."""
    d, parts, walks = begin("blood_butcher", "Male_Peasant", ("Male_Peasant_Legs", "Male_Peasant_Feet"))
    walk = walks["Walk"]
    moment = W.passing(d.rig, walk)
    iron, blade = W.iron(rust=0.7), W.iron("blade", 0.8, (0.17, 0.167, 0.17), 0.45, 0.34)
    edge, rivet = W.steel(blood=0.32), W.steel("rivet", color=(0.17, 0.165, 0.16))
    leather, strap = W.hide("leather", (0.27, 0.17, 0.115), blood=0.44, mud=(0.35, 0.75), rough=0.8), W.hide("strap", (0.12, 0.075, 0.05), blood=0.1, rough=0.78)
    burlap = W.wool("burlap", (0.33, 0.255, 0.16), worn=(0.46, 0.38, 0.26), weave=("hessian_230", 0.2), blood=0.3, ash=0.05)
    trousers = W.wool("trousers", (0.045, 0.036, 0.032), mud=(0.25, 0.7), worn=(0.1, 0.082, 0.068), blood=0.15, ash=0.05)
    wood = K.scan_surface("wood", "weathered_planks", 0.9, (0.42, 0.3, 0.22), 0.75)
    made_of = {"iron": iron, "edge": edge, "blade": blade, "leather": strap, "wood": wood, "rivet": rivet}

    # The man: a bare body blown up into a brute's, dressed from the waist down.
    body = W.take(H.BODY)
    G._delete_faces(body, lambda at, normal, face: at.z > 1.59 or (at.z < 0.9 and abs(at.x) < 0.3))
    waist = {vertex.index for vertex in body.data.vertices if vertex.co.z < 1.07 and abs(vertex.co.x) < 0.3}
    W.brute(body)
    skin = G._bvh([body])
    legs, boots = W.stout(parts["Male_Peasant_Legs"]), W.stout(parts["Male_Peasant_Feet"])
    trunk = body.copy()
    trunk.data = body.data.copy()
    bpy.context.scene.collection.objects.link(trunk)
    G._delete_faces(trunk, lambda at, normal, face: abs(at.x) > 0.235)
    G._delete_faces(body, lambda at, normal, face: any(vertex.index in waist for vertex in face.verts))

    # The apron, belted; a hide behind.
    around = [vertex.co for obj in (trunk, legs) for vertex in obj.data.vertices]
    apron, corners = W.apron(around)
    below = G._skirt_weights(1.06, 0.4, 0.03)
    G._weights_from(apron, trunk)
    held = {vertex.index: {apron.vertex_groups[entry.group].name: entry.weight for entry in vertex.groups} for vertex in apron.data.vertices}
    apron.vertex_groups.clear()
    for vertex in apron.data.vertices:
        for bone, weight in (below(vertex.co) if vertex.co.z < 1.06 else held[vertex.index]).items():
            (apron.vertex_groups.get(bone) or apron.vertex_groups.new(name=bone)).add([vertex.index], weight, 'REPLACE')
    d.add(apron, None, leather)
    rows = W.skirt_rows(around, 1.045, 0.6, lambda t: 0.012 + 0.02 * t, 0.05, (1.1, math.tau - 1.1), 9, 26)
    hide, _places = W.torn("hide", rows, lambda u: 0.8 + 0.35 * noise.noise(Vector((u * 6.0, 4.0, 0.0))), [(0.2, 0.4, 0.03), (0.45, 0.3, 0.02), (0.6, 0.5, 0.03), (0.82, 0.35, 0.02)])
    d.add(W.outward(hide, Vector((0.0, 0.03, 0.8)), axis=True), G._skirt_weights(1.045, 0.6, 0.03), strap)
    W.girdle(d, [trunk, legs, apron], 1.062, 0.085, 0.008, strap, iron, trunk)
    shoulders = G._bvh([body, apron])
    for side, corner in zip((-1, 1), sorted(corners, key=lambda p: p.x)):
        path = W.spline([corner, (side * 0.135, -0.04, 1.56), (side * 0.13, 0.08, 1.56), (side * 0.07, 0.2, 1.4), (0.0, 0.2, 1.28), (-side * 0.09, 0.17, 1.09)], 4)
        piece, _path = W.band("strap", shoulders, path, 0.036, 0.0055, 0.003)
        G._weights_from(piece, body)
        d.add(piece, None, strap)
        d.add(W.stud(corner + Vector((0.0, -0.008, -0.015)), (0.0, -1.0, 0.1), 0.012), "spine_03", rivet)

    # The sack and the plate on its front.
    middle = Vector((0.0, -0.018, 0.0))
    cloth = W.sack("sack", middle, 1.585, 1.81, W.over_body(body, 0.012, 1.4))
    neck = W.on_neck(1.535, 1.595)
    G._set_weights(cloth, neck)
    covered = G._bvh([cloth])
    d.add(cloth, None, burlap)
    rope = [middle + Vector((math.sin(math.tau * k / 16) * 0.091, -0.002 - math.cos(math.tau * k / 16) * 0.095, 1.585 + 0.004 * math.sin(math.tau * k / 8))) for k in range(17)]
    for lift in (0.0, 0.017):
        d.add(W.tube("rope", [p + Vector((0.0, 0.0, lift)) for p in rope], 0.0092, 6, caps=False), "Head", made_of["leather"])
    plate, eyes, _rows = W.faceplate(covered, middle, 1.602, 1.752)
    for obj, kind in plate:
        d.add(obj, "Head", iron if kind == "iron" else rivet)
    # Iron bands round the head and over it hold the plate.
    behind = [(math.sin(a) * 0.13, -0.018 - math.cos(a) * 0.14, 1.722) for a in [math.radians(58.0 + 244.0 * k / 12) for k in range(13)]]
    over = [(0.0, y, z) for y, z in ((-0.16, 1.744), (-0.14, 1.79), (-0.09, 1.84), (-0.02, 1.87), (0.06, 1.85), (0.11, 1.8), (0.13, 1.722))]
    for path in (behind, over):
        piece, spots = W.band("band", covered, path, 0.03, 0.005, 0.003)
        d.add(piece, "Head", iron)
        for at, normal in spots[1:-1:2]:
            d.add(W.stud(at + normal * 0.005, normal, 0.0062), "Head", rivet)
    glows = []
    for eye in eyes:
        hit = covered.ray_cast(eye + Vector((0.0, -0.4, 0.0)), Vector((0.0, 1.0, 0.0)))[0]
        ball = W.eye((0.0, 0.0, 0.0), 0.02)
        ball.data.transform(Matrix.Translation(hit + Vector((0.0, -0.004, 0.0))) @ Matrix.Diagonal((1.0, 0.45, 0.8, 1.0)))
        glows.append((ball, "Head"))

    # A spiked plate on one shoulder, held by a chain round the chest.
    W.spaulder(d, 1, iron, iron, radii=(0.166, 0.172, 0.164, 0.15), steps=(-0.055, 0.02, 0.065, 0.107), width=0.075, lift=0.002, reach=100.0, studs=rivet)
    joint = d.at("upperarm_l")
    for step, radius, share, angles in ((-0.02, 0.157, 0.3, (-30.0, 12.0)), (0.055, 0.174, 0.55, (-52.0, -8.0, 34.0))):
        for angle in angles:
            out = Vector((0.12, math.sin(math.radians(angle)), math.cos(math.radians(angle))))
            at = joint + Vector((step, 0.0, 0.004)) + Vector((0.0, out.y, out.z)) * radius
            d.add(W.spike(at, out, 0.095, 0.0155, (0.012, 0.0, 0.0)), lambda p, share=share: {"clavicle_l": 1.0 - share, "upperarm_l": share}, edge)
    loop = [(0.13, -0.1, 1.49), (0.05, -0.15, 1.41), (-0.08, -0.15, 1.32), (-0.2, -0.05, 1.27), (-0.22, 0.05, 1.26), (-0.17, 0.16, 1.29), (-0.02, 0.2, 1.4), (0.1, 0.19, 1.5)]
    path = []
    for point in W.spline(loop, 4):
        hit, normal, _index, _distance = shoulders.find_nearest(point)
        path.append(hit + normal * 0.012)
    links = W.chain(path, 0.047, 0.0072, 6, 3)
    G._weights_from(links, body)
    d.add(links, None, iron)

    # The arms: a chain round one, rags round the other.
    coil = []
    for k in range(40):
        t = k / 39
        x, a = 0.49 + 0.14 * t, math.tau * 3.0 * t
        center, out = Vector((x, 0.074, 1.448)), Vector((0.0, math.sin(a), math.cos(a)))
        coil.append(center + out * ((G._outer_radius(skin, center, out, 0.3) or 0.07) + 0.009))
    links = W.chain(coil, 0.05, 0.0078, 6, 3)
    G._weights_from(links, body)
    d.add(links, None, iron)
    rags = W.wrapped(skin, (-0.455, 0.074, 1.448), (-0.66, 0.07, 1.448), 6.0, 0.046, slack=0.008)
    G._weights_from(rags, body)
    d.add(rags, None, burlap)
    G._delete_faces(trunk, lambda at, normal, face: True)

    for rags, bone in W.shins(boots, 0.16, 0.38, 5.0, 0.055):
        d.add(rags, bone, strap)

    # At his belt, hooks on chains.
    for x, y, long, size, turn, leg in ((0.215, -0.03, 0.13, 1.15, 0.4, "thigh_l"), (0.165, -0.115, 0.075, 1.0, -0.5, "thigh_l"), (-0.2, -0.06, 0.1, 1.1, 0.9, "thigh_r")):
        top = Vector((x, y, 1.03))
        hang = lambda p, leg=leg: {"pelvis": 0.55, leg: 0.45}
        d.add(W.chain([top, top + Vector((0.004, 0.0, -long))], 0.036, 0.0052, 6, 3), hang, iron)
        d.add(W.move(W.meat_hook(size), Matrix.Translation(top + Vector((0.004, 0.0, -long - 0.012))) @ Matrix.Rotation(turn, 4, 'Z')), hang, edge)

    # The cleaver.
    hand = d.hand("hand_r")
    for obj, kind in W.cleaver():
        d.add(W.move(obj, hand), "hand_r", made_of[kind])

    # Blood to the elbows and down the chest.
    d.add(K._light(body, 6000), None, W.flesh())
    blood = body.data.attributes.new("blood", 'FLOAT', 'POINT')
    for vertex in body.data.vertices:
        x, z = abs(vertex.co.x), vertex.co.z
        blood.data[vertex.index].value = max(W.smooth(0.4, 0.74, x) * 0.72, 0.45 * W.smooth(1.5, 1.2, z) * W.smooth(0.0, -0.08, vertex.co.y))
    d.add(K._light(legs, 1000), None, trousers)
    W.repaint(boots, {"MI": W.pack("boots", "peasant", (0.075, 0.05, 0.036), 3.0, 0.08, mud=(0.08, 0.45), blood=0.25, ash=0.05)})
    d.add(K._light(boots, 2000), None)
    return finish(d, "blood_butcher", glows, walk, moment), walks


def build_hooded_stalker():
    """An assassin from among the dead king's: a sharp hood and a torn cape over its shoulders, its face
    bound in cloth but for the eyes, rags wound round arms and shins, a coat cut to ribbons, two tails
    of a scarf behind it as it runs, knives on its chest and a curved dagger in each hand."""
    d, parts, walks = begin("hooded_stalker", "Male_Ranger", ("Male_Ranger_Arms", "Male_Ranger_Body", "Male_Ranger_Legs", "Male_Ranger_Feet_Boots"))
    run = bpy.data.actions[ELITE_CLIPS["Walk"]]
    moment = W.passing(d.rig, run)
    pose = W.Pose(d.rig, run, moment)
    torso, arms, legs, boots = [parts["Male_Ranger_" + part] for part in ("Body", "Arms", "Legs", "Feet_Boots")]
    charcoal = W.wool("charcoal", (0.021, 0.021, 0.025), worn=(0.056, 0.054, 0.059), ash=0.05)
    coat = W.wool("coat", (0.026, 0.021, 0.02), mud=(0.2, 0.7), worn=(0.07, 0.058, 0.052), ash=0.05)
    red = W.wool("red", (0.13, 0.012, 0.011), worn=(0.17, 0.034, 0.027), ash=0.03)
    bandage = W.wool("bandage", (0.16, 0.14, 0.115), worn=(0.27, 0.245, 0.2), weave=("hessian_230", 0.2), blood=0.12, ash=0.1)
    cloth = W.pack("cloth", "ranger", (0.043, 0.041, 0.047), 2.3, 0.02, scan=("hessian_230", 0.3), ash=0.06, depth=0.42, shine=0.0)
    skin = W.pack("skin", "hands", (0.055, 0.05, 0.05), 3.0, 0.03, ash=0.05)
    strap, blade, edge = W.hide("strap", (0.12, 0.08, 0.06), rough=0.8), W.iron("blade", 0.9, (0.13, 0.13, 0.14), 0.15), W.steel(color=(0.2, 0.2, 0.208))
    made_of = {"blade": blade, "edge": edge, "leather": strap}

    # The clothes it wears underneath.
    G._delete_faces(legs, lambda at, normal, face: at.z > 0.97)
    sleeves, shirt = G._bvh([arms]), G._bvh([torso])
    wearing = [torso, arms, legs, boots]
    solid = W.dummy([pose.shape(obj) for obj in wearing])
    ribbons = [vertex.co.copy() for obj in (torso, legs) for vertex in obj.data.vertices]

    # The face: a head bound in cloth, the eyes burning in the gap.
    head = W.take(H.BODY)
    G._delete_faces(head, lambda at, normal, face: at.z < 1.52 or abs(at.x) > 0.12)
    face = G._bvh([head])
    d.add(K._light(head, 700), "Head", W.wool("shade", (0.016, 0.015, 0.016), worn=(0.03, 0.028, 0.03), ash=0.0))
    d.add(W.wrapped(face, (0.0, 0.005, 1.565), (0.0, 0.0, 1.655), 3.0, 0.05, 0.005, 0.004, 2.0, 20), "Head", red)
    d.add(W.wrapped(face, (0.0, 0.0, 1.735), (0.0, 0.004, 1.775), 2.0, 0.034, 0.005, 0.004, 4.0, 20), "Head", bandage)

    # The hood and its cape.
    rows = W.hood_rows(Vector((0.0, 0.0, 0.0)), W.over_body(torso, 0.013, 1.455), 1.875,
                       [(0.0, 0.122), (0.14, 0.102), (0.35, 0.114), (0.58, 0.12), (0.78, 0.1), (0.92, 0.05), (1.0, 0.0)],
                       [(0.0, 0.115), (0.14, 0.112), (0.35, 0.145), (0.58, 0.16), (0.78, 0.172), (0.9, 0.145), (1.0, 0.05)],
                       [(0.0, 0.12), (0.14, 0.1), (0.4, 0.118), (0.65, 0.14), (0.82, 0.146), (0.94, 0.14), (1.0, 0.12)],
                       [(0.0, 0.0), (0.05, 1.0), (0.14, 15.0), (0.3, 34.0), (0.52, 41.0), (0.74, 38.0)], peak=0.87, droop=0.075, folds=0.013, seed=5.0)
    cowl, lining = W.cowl(pose, rows, W.on_neck(1.52, 1.625), [solid], wearing, lambda angle: 0.21 - 0.1 * W.smooth(0.3, 0.95, -math.sin(angle)) - 0.07 * W.smooth(0.6, 1.0, math.cos(angle)), depth=0.42, seed=8.0,
                          tears=[(0.05, 0.6, 0.03), (0.17, 0.7, 0.04), (0.27, 0.5, 0.02), (0.38, 0.75, 0.04), (0.5, 0.55, 0.03), (0.61, 0.7, 0.04), (0.72, 0.5, 0.02), (0.83, 0.7, 0.03), (0.94, 0.5, 0.02)])
    d.add(cowl, None, charcoal)
    d.add(W.lined(lining, Vector((0.0, 0.0, 0.0)), 1.53), None, W.wool("lining", (0.01, 0.009, 0.01), worn=(0.016, 0.015, 0.016), ash=0.0))

    # The scarf's tails, streaming behind it.
    nape = pose.heads["neck_01"] + Vector((0.0, 0.085, 0.0))
    trail = lambda t: {"spine_03": 1.0 - 0.6 * t, "spine_01": 0.6 * t}
    for seed, points in ((1.0, [(0.03, 0.0, 0.03), (0.055, 0.12, -0.03), (0.09, 0.32, -0.15), (0.15, 0.5, -0.32), (0.14, 0.72, -0.42)]),
                         (2.6, [(-0.03, 0.0, 0.02), (-0.05, 0.1, -0.06), (-0.05, 0.25, -0.24), (-0.1, 0.4, -0.4), (-0.07, 0.55, -0.56)])):
        d.add(W.tail(pose, [nape + Vector(point) for point in points], 0.115, trail, seed), None, red)

    # The coat's skirts in ribbons, two layers of them, and its belts.
    for low, clear, flare, arc, hem, seed in ((0.44, 0.012, 0.075, (0.42, math.tau - 0.42), 0.8, 1.0), (0.66, 0.026, 0.085, (0.7, math.tau - 0.55), 0.78, 6.0)):
        rows = W.skirt_rows(ribbons, 1.0, low, lambda t, clear=clear: clear + 0.02 * t, flare, arc, 9, 30)
        cuts = [((k + 0.5) / 9 + 0.03 * noise.noise(Vector((k * 3.7, seed, 0.0))), 0.45 + 0.35 * abs(noise.noise(Vector((k * 1.9, seed, 2.0)))), 0.035) for k in range(9)]
        skirt, _places = W.torn("ribbons", rows, lambda u, hem=hem, seed=seed: hem + 0.42 * noise.noise(Vector((u * 8.0, seed, 0.0))), cuts)
        d.add(W.outward(skirt, Vector((0.0, 0.03, 0.7)), axis=True), G._skirt_weights(1.0, low, 0.03), coat if low < 0.5 else charcoal)
    for height, wide, clear in ((1.0, 0.055, 0.018), (1.06, 0.042, 0.014)):
        W.girdle(d, [torso, legs], height, wide, clear, strap, blade, torso)

    # Knives on a strap across the chest.
    path = W.spline([(0.15, 0.03, 1.49), (0.12, -0.08, 1.42), (0.03, -0.13, 1.29), (-0.08, -0.12, 1.16), (-0.15, -0.04, 1.06)], 4)
    piece, spots = W.band("harness", shirt, path, 0.042, 0.006, 0.004)
    G._weights_from(piece, torso)
    d.add(piece, None, strap)
    for index in (5, 7, 9, 11):
        at, normal = spots[index]
        down = (spots[index + 1][0] - spots[index - 1][0]).normalized()
        across = normal.cross(down).normalized()
        frame = Matrix((across, normal, across.cross(normal))).transposed().to_4x4()
        place = Matrix.Translation(at + normal * 0.012) @ frame @ Matrix.Rotation(math.radians(38.0), 4, 'Y') @ Matrix.Translation((0.0, 0.0, 0.045))
        for obj, kind in W.knife():
            d.add(W.move(obj, place), "spine_03" if at.z > 1.25 else "spine_02", made_of[kind])

    # Rags round the forearms and the shins.
    for side, bone in ((-1, "lowerarm_r"), (1, "lowerarm_l")):
        d.add(W.wrapped(sleeves, (side * 0.485, 0.074, 1.449), (side * 0.665, 0.07, 1.449), 6.0, 0.042, seed=side), bone, bandage)
    for rags, bone in W.shins(boots, 0.17, 0.4, 5.0, 0.05):
        d.add(rags, bone, bandage)

    # A dagger in each hand.
    for hand in ("hand_l", "hand_r"):
        for obj, kind in W.dagger():
            d.add(W.move(obj, d.hand(hand)), hand, made_of[kind])

    W.repaint(arms, {"MI_Ranger": cloth, "MI_Regular": skin})
    for obj, count in ((torso, 2600), (arms, 2800), (legs, 800), (boots, 2600)):
        if obj is not arms:
            W.repaint(obj, {"MI": cloth})
        d.add(K._light(obj, count), None)
    glows = [(W.eye(Vector((side * 0.032, -0.1, 1.697)), 0.0145), "Head") for side in (-1, 1)]
    return finish(d, "hooded_stalker", glows, run, moment), walks


def build_bone_king():
    """The dead king: skeleton.py's biggest skeleton in a crown, a long torn cape of purple wool with gold
    along its edges and a fur collar, plates over his shoulders, a horned staff in his hand."""
    look = {"bones": K.PALE, "eyes": (1.0, 1.0, 1.0), "gear": ["crown", "staff", "skirt"], "bulk": 1.5, "detail": 1.0}
    P.reset_scene()
    K.SURFACES.clear()
    K.rng.seed("bone_king")
    W.rng.seed("bone_king")
    rig = K.load_rig()
    walks = K.mocap_clips(rig, {"Walk": WALKS["bone_king"]}, bpy.data.actions.get(CLIPS["Stance"]))
    b = K.Builder(rig, look)
    dye, worn = (0.05, 0.012, 0.045), (0.12, 0.06, 0.085)
    thread = (0.42, 0.25, 0.07)
    b.made.update({"cloth": W.wool("rags", dye, mud=(0.35, 0.6), worn=worn, ash=0.08, trim=thread), "fur": W.fur(),
                   "cape": W.wool("cape", dye, mud=(0.2, 0.9), worn=worn, ash=0.12, trim=thread)})
    K.build_body(b)
    # His bare skull is seen from above: a whole one.
    b.parts = [part for part in b.parts if not part[0].name.startswith(("skull", "teeth", "Mandible"))]
    bones, skull = W.skull(b, look["detail"], look["bulk"], (), False)
    for obj, bone in bones:
        b.add(obj, bone)
    K.build_gear(b, look["gear"], skull)
    plates = types.SimpleNamespace(at=b.at, add=lambda obj, weights, surface: b.add(obj, weights, surface, weapon=True))
    for side, end in ((1, "l"), (-1, "r")):
        W.spaulder(plates, side, "rust", "gold", radii=(0.116, 0.118, 0.11, 0.1), steps=(-0.04, 0.02, 0.06, 0.096), lift=0.026, studs="gold")
        for step, radius, share, angles in ((-0.01, 0.108, 0.3, (-26.0, 26.0)), (0.05, 0.118, 0.55, (0.0,))):
            for angle in angles:
                out = Vector((side * 0.35, math.sin(math.radians(angle)), math.cos(math.radians(angle))))
                at = b.at("upperarm_" + end) + Vector((side * step, out.y * radius, 0.026 + out.z * radius))
                plates.add(W.spike(at, out, 0.085 if angle else 0.11, 0.0135, (side * 0.012, 0.0, 0.01)),
                           lambda p, end=end, share=share: {"clavicle_" + end: 1.0 - share, "upperarm_" + end: share}, "gold")

    # The cape falls, in his walk, over a body his size in the packs' clothes, which he doesn't wear.
    pose = W.Pose(rig, walks["Walk"], 0.27)
    body = [W.take(G.PARTS % part) for part in ("Male_Peasant_Body", "Male_Ranger_Legs", "Male_Ranger_Feet_Boots")]
    solid = W.dummy([pose.shape(obj) for obj in body])
    cape = K._light(W.cloak(pose, solid, 1.4, half=0.2, seed=11.0, spread=2.3), 3600)
    pose.undo(cape, W.follow(cape, body, pose))
    b.add(cape, None, "cape", weapon=True)
    collar, clasp = W.fur_collar(b, [cape, body[0]])
    b.add(collar, on_shoulders, "fur", weapon=True)
    # A gold boss where the collar's ends meet.
    disc = W.turned("clasp", [(0.0, 0.02), (0.018, 0.019), (0.026, 0.01), (0.036, 0.013), (0.044, 0.006), (0.047, 0.0), (0.0, -0.006)], 16,
                    clasp + Vector((0.0, -0.036, 0.0)), Matrix.Rotation(math.pi * 0.5, 4, 'X'))
    b.add(disc, "spine_03", "gold", weapon=True)

    # Rags from his belt instead of the horde's: long in front between bands of gold, short at the sides.
    b.parts = [part for part in b.parts if not part[0].name.startswith("rags")]
    rows = W.pleat(W.skirt_rows(G._world_geometry(body)[0], 1.0, 0.34, lambda t: 0.012 + 0.02 * t, 0.05, None, 14, 84), 0.03, 11.0, 3.0)
    around = lambda u: math.cos(math.tau * u)
    rags, places = W.torn("rags_king", rows, lambda u: 0.5 + 0.42 * W.smooth(0.55, 0.85, abs(around(u))) + 0.28 * noise.noise(Vector((around(u) * 4.0, math.sin(math.tau * u) * 4.0, 2.0)))
                          + 0.12 * noise.noise(Vector((u * 40.0, 5.0, 0.0))), [(0.04, 0.3, 0.03), (0.93, 0.4, 0.03), (0.12, 0.55, 0.05), (0.87, 0.6, 0.05), (0.45, 0.4, 0.03), (0.56, 0.3, 0.03)],
                          lambda u, v: v > 0.55 and noise.noise(Vector((around(u) * 7.0, math.sin(math.tau * u) * 7.0, v * 6.0))) > 0.5, closed=True)
    marks = rags.data.attributes.new("trim", 'FLOAT', 'POINT')
    marks.data.foreach_set("value", [1.0 if 0.07 < min(u, 1.0 - u) < 0.1 else 0.0 for u, _v in places])
    W.outward(rags, Vector((0.0, 0.03, 0.7)), axis=True)
    b.add(rags, G._skirt_weights(1.0, 0.34, 0.03), "cloth", weapon=True)
    for obj in body + [solid]:
        bpy.data.objects.remove(obj)

    body = K.assemble(b)
    K.bind([body], rig)
    for obj in bpy.context.scene.objects:
        obj.hide_render = obj is not body
    # Baked in the walk, so the cape's folds shade it as they fall.
    W.strike(rig, walks["Walk"], 0.27)
    P.setup_cycles(SAMPLES)
    os.makedirs(K.BUILD, exist_ok=True)
    K.bake_all(body, K.TEXTURE_SIZE, "bone_king")
    W.relax(rig)
    body.modifiers.clear()
    armor = K.split_weapons(body)
    eyes = K.build_eyes(b, look["eyes"], skull)
    eyes.name = eyes.data.name = "GlowEyes"
    K.bind([body, armor, eyes], rig)
    print("BUILT bone_king: %d triangles" % sum(W.triangles(obj) for obj in (body, armor, eyes)))
    return rig, walks


def on_shoulders(p):
    """Weights for what lies round the neck: the shoulders lift its sides a little."""
    out = W.smooth(0.08, 0.2, abs(p.x)) * 0.5
    return {"spine_03": 1.0 - out, "clavicle_l" if p.x > 0.0 else "clavicle_r": out}


def build(name):
    """The boss's rig with its meshes, and the clips made for it (its walk)."""
    return {"grave_warden": build_grave_warden, "blood_butcher": build_blood_butcher, "bone_king": build_bone_king,
            "hooded_stalker": build_hooded_stalker}[name]()


def export_boss(name):
    rig, walks = build(name)
    elite = name in ELITES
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
    stamp(path)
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
