"""The HUD's bottom bar, one piece of blackened iron: the health and the armor orb's rings gripped by the
claws of a bar that steps up to the middle, where the powers sit under a cast skull, everything the same
to the left and to the right. Modelled in the interface kit's style (ui_kit.py) and rendered from
straight above into ui/kit/<name>.png, one for each layout in LAYOUTS. Where the orbs' holes and the
slots' settings are goes into ui/kit/kit.json (texture px from the picture's top left), and the game lays
them out by it (HudBar).

blender --background --factory-startup --python art/blender/hud_bar.py -- [layout ...]
"""
import json
import math
import os
import sys
import zipfile

import bmesh
import bpy
from mathutils import Euler, Vector

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import bones as B  # noqa: E402
import painted as P  # noqa: E402
import ui_kit as K  # noqa: E402

# Sizes are in px on screen (100 to a unit). main: how many powers, how big and how far apart; side: the two
# smaller slots on each side of them.
LAYOUTS = {
    "hud_bar": {"main": (4, 74, 10), "side": (54, 8)},
    # Dev mode (temporary): every power in one row.
    "hud_bar_dev": {"main": (11, 52, 7), "side": (48, 7)},
}
HOLE = 62.0
RING = 21.0
FOOT = 6.0
MARGIN = 12.0
TOP = 188.0
# Where the skull's eyes are, from its middle, as shares of its height.
EYE = (0.142, -0.103)


def u(px):
    return px / 100.0


def outline_plate(name, points, thickness, bevel, z=0.0):
    """A flat plate with the outline points (px), its top edge bevelled."""
    bm = bmesh.new()
    low = [bm.verts.new((u(x), u(y), z)) for x, y in points]
    face = bm.faces.new(low)
    if face.calc_area() and face.normal.z < 0:
        face.normal_flip()
    bm.normal_update()
    out = bmesh.ops.extrude_face_region(bm, geom=[face])
    for v in out["geom"]:
        if isinstance(v, bmesh.types.BMVert):
            v.co.z += thickness
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    obj = P.mesh_object(name, bm)
    if bevel > 0.0:
        P.bevel(obj, bevel, 3, 50.0)
        P.apply_modifiers(obj)
    return obj


def molding(name, points, profile, closed=True):
    """profile (inset, height; units) swept round an outline of points (px, counterclockwise)."""
    bm = bmesh.new()
    count = len(points)
    flat = [Vector((u(x), u(y))) for x, y in points]
    loops = []
    for inset, z in profile:
        loop = []
        for i in range(count):
            here, before, after = flat[i], flat[(i - 1) % count], flat[(i + 1) % count]
            a = (here - before).normalized()
            b = (after - here).normalized()
            na, nb = Vector((-a.y, a.x)), Vector((-b.y, b.x))
            miter = (na + nb)
            miter = miter / max(miter.dot(na), 0.2) if miter.length > 1e-6 else na
            spot = here + miter * inset
            loop.append(bm.verts.new((spot.x, spot.y, z)))
        loops.append(loop)
    for outer, inner in zip(loops, loops[1:]):
        for i in range(count):
            j = (i + 1) % count
            bm.faces.new((outer[i], outer[j], inner[j], inner[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    obj = P.mesh_object(name, bm)
    P.bevel(obj, 0.012, 2, 35.0)
    P.apply_modifiers(obj)
    K._smooth(obj)
    return obj


def claw(name, center, radius, start, end, base, lift, swell=0.0):
    """A talon laid over a ring: a tapering horn along the circle of radius (px) round center from the angle
    start to end (degrees), its point curling in over the ring."""
    bm = bmesh.new()
    rings, sides = 26, 12
    previous = None
    for k in range(rings + 1):
        t = k / rings
        angle = math.radians(start + (end - start) * t)
        r = radius + swell * math.sin(t * math.pi) - 9.0 * t ** 3
        middle = Vector((u(center[0] + math.cos(angle) * r), u(center[1] + math.sin(angle) * r), 0.0))
        out = Vector((math.cos(angle), math.sin(angle), 0.0))
        thick = u(base) * (1.0 - t) ** 0.72 + 0.002
        z = lift * (0.72 + 0.5 * math.sin(min(t * 1.3, 1.0) * math.pi * 0.5)) - 0.03 * t
        ring = []
        for s in range(sides):
            a = 2.0 * math.pi * s / sides
            # A ridge along its back.
            ridge = 1.0 + 0.30 * max(math.sin(a), 0.0) ** 3
            ring.append(bm.verts.new(middle + out * math.cos(a) * thick + Vector((0.0, 0.0, z + math.sin(a) * thick * 0.95 * ridge))))
        if previous:
            for s in range(sides):
                n = (s + 1) % sides
                bm.faces.new((previous[s], previous[n], ring[n], ring[s]))
        previous = ring
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    obj = P.mesh_object(name, bm)
    K._smooth(obj, subdivide=1)
    return obj


def boss(name, size, height, at, z):
    """A diamond stud cut in facets: a low pyramid on a rim, its tip cut flat for a stone; size px across its sides."""
    bm = bmesh.new()
    loops = []
    for share, up in ((1.0, 0.0), (1.0, 0.35), (0.86, 0.5), (0.80, 0.42), (0.36, 1.0), (0.30, 0.92)):
        reach = u(size) * share / math.sqrt(2.0)
        loops.append([bm.verts.new((u(at[0]) + math.cos(a) * reach, u(at[1]) + math.sin(a) * reach, z + height * up))
                      for a in (k * math.pi / 2.0 for k in range(4))])
    for outer, inner in zip(loops, loops[1:]):
        for k in range(4):
            bm.faces.new((outer[k], outer[(k + 1) % 4], inner[(k + 1) % 4], inner[k]))
    bm.faces.new(loops[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    obj = P.mesh_object(name, bm)
    P.bevel(obj, 0.006, 2, 12.0)
    P.apply_modifiers(obj)
    return obj


def cast(name):
    """The skull's metal: the frames' iron rubbed brighter, so it's the first thing seen on the bar."""
    look = dict(K.STYLES[K.KIT_STYLE])
    look.update({"base": (0.075, 0.068, 0.062), "worn": (0.42, 0.40, 0.37), "roughness": 0.36})
    K.STYLES[name] = look
    return K.metal(name)


def skull(center, height, z):
    """The scanned skull cast in iron, facing up out of the bar, height px tall, and its eyes' gems."""
    names = B._names()
    wanted = list(B.SKULL) + ["Mandible"] + [f"{side} {n}" for side in ("Left", "Right") for n in B.SKULL_SIDES]
    wanted += [f"{side} upper {tooth} tooth" for side in ("Left", "Right") for tooth in
               ("central secondary incisor", "lateral secondary incisor", "secondary canine", "first secondary premolar", "second secondary premolar")]
    wanted += [f"{side} lower {tooth} tooth" for side in ("Left", "Right") for tooth in
               ("central secondary incisor", "lateral secondary incisor", "secondary canine", "first secondary premolar")]
    pieces = []
    with zipfile.ZipFile(B.SCAN) as archive:
        for name in wanted:
            if name in names:
                pieces.append(B._mesh(archive, names[name], name, 6000 if "tooth" not in name else 300))
    P.select_only(pieces[0])
    for piece in pieces:
        piece.select_set(True)
    bpy.context.view_layer.objects.active = pieces[0]
    bpy.ops.object.join()
    obj = bpy.context.active_object
    obj.name = "skull"
    points = [v.co.copy() for v in obj.data.vertices]
    low = Vector([min(p[k] for p in points) for k in range(3)])
    high = Vector([max(p[k] for p in points) for k in range(3)])
    middle = (low + high) / 2.0
    size = u(height) / (high.z - low.z)
    # Its face (-Y) looks up at the camera (+Z), its brow tipped a little forward; a relief, so flattened.
    turn = Euler((math.radians(-90.0 + 10.0), 0.0, 0.0)).to_matrix()
    for v in obj.data.vertices:
        p = turn @ (v.co - middle) * size
        v.co = Vector((p.x, p.y, p.z * 0.62)) + Vector((u(center[0]), u(center[1]), z))
    K._smooth(obj)
    return obj


def bar(name):
    """Builds a layout around the origin; returns what goes in the manifest and the picture's size (texture px)."""
    spec = LAYOUTS[name]
    count, size, gap = spec["main"]
    side, side_gap = spec["side"]
    main_width = count * size + (count - 1) * gap
    half = main_width / 2.0 + 25.0
    top = FOOT + size + 2.0 * 20.0
    wing_top = FOOT + side + 2.0 * 15.0
    wing = 2 * side + side_gap + 2.0 * 13.0
    ring = HOLE + RING
    orb = half + wing + ring - 11.0
    orb_y = FOOT + ring
    width = 2.0 * (orb + ring + MARGIN)
    middle_y = TOP / 2.0
    # Everything below is built with y = 0 at the bar's foot; the camera looks at middle_y.
    iron = []

    def both(build):
        """build(sign) for the left (-1) and the right (+1) side."""
        for sign in (-1, 1):
            made = build(sign)
            iron.extend(made if isinstance(made, list) else [made])

    def wing_outline(sign, low, high, inner, radius):
        """A wing from x = inner to the orb, its end hugging the circle of radius round the orb's center."""
        last = math.asin(max(-1.0, min(1.0, (high - orb_y) / radius)))
        points = [(inner, low), (orb, low)]
        for k in range(25):
            angle = -math.pi / 2.0 + (last + math.pi / 2.0) * k / 24
            points.append((orb - radius * math.cos(angle), orb_y + radius * math.sin(angle)))
        points.append((inner, high))
        return points if sign > 0 else [(-x, y) for x, y in reversed(points)]

    # The backs: dark leather under the slots, the wings' lower than the middle's.
    backs = [outline_plate("main_back", [(-half + 6, FOOT + 2), (half - 6, FOOT + 2), (half - 6, top - 6), (-half + 6, top - 6)], 0.02, 0.004, -0.02)]
    backs += [outline_plate("wing_back", wing_outline(sign, FOOT + 2, wing_top - 4, half - 10, HOLE + 10), 0.02, 0.0, -0.10) for sign in (-1, 1)]
    leather = K.backing(K.KIT_STYLE)
    for back in backs:
        back.data.materials.append(leather)

    slim = [(inset * 0.62, z * 0.72) for inset, z in K.FRAME_PROFILE]
    heavy = [(inset * 0.80, z * 1.05 + 0.03) for inset, z in K.FRAME_PROFILE]
    both(lambda sign: molding("wing_frame", wing_outline(sign, FOOT, wing_top, half - 8, HOLE + 6), slim))
    cut = 10.0
    iron.append(molding("main_frame", [(-half, FOOT), (half, FOOT), (half, top - cut), (half - cut, top), (-half + cut, top), (-half, top - cut)], heavy))
    # The sill everything stands on.
    sill = [(0.0, 0.0), (0.006, 0.09), (0.022, 0.15), (0.040, 0.165), (0.050, 0.135), (0.058, 0.135), (0.066, 0.17)]
    iron.append(molding("sill", [(-orb, 0.0), (orb, 0.0), (orb, 13.4), (-orb, 13.4)], sill))
    for k in range(-1, 2):
        iron.append(boss(f"sill_boss{k}", 17.0, 0.09, (k * half, 7.0), 0.15))
    gems = []

    def gem(at, radius, z):
        stone = K.stud("gem", radius, radius * 0.8, (u(at[0]), u(at[1]), z))
        stone["gem"] = True
        gems.append(stone)

    gem((0.0, 7.0), 0.036, 0.235)

    # The orbs' rings, their sockets and the rivets round them.
    ring_profile = [(inset * RING / 23.5, z * 1.35 + 0.02) for inset, z in K.FRAME_PROFILE]

    def orb_ring(sign):
        center = (sign * orb, orb_y)
        parts = [K.circle_ring("orb_ring", u(ring), ring_profile, segments=128), K.circle_ring("orb_lip", u(HOLE + 1), [(0.0, 0.0), (0.025, -0.02), (0.04, -0.06)], segments=128)]
        for part in parts:
            part.location = (u(center[0]), u(center[1]), 0.0)
        mid = HOLE + RING / 2.0
        for k in range(16):
            angle = math.pi / 2.0 + k * math.pi / 8.0
            toward = math.cos(angle) * -sign
            if k == 0 or toward > 0.35 or (math.sin(angle) < -0.8):
                continue
            parts.append(K.stud("rivet", 0.026, 0.03, (u(center[0] + math.cos(angle) * mid), u(center[1] + math.sin(angle) * mid), 0.165)))
        # The claws of the bar round it: from the bar over the top and under the foot, and a small one from below.
        flip = (lambda a: a) if sign < 0 else (lambda a: 180.0 - a)
        parts.append(claw("claw_top", center, ring - 5.0, flip(-6.0), flip(78.0), 13.0, 0.17, 3.0))
        parts.append(claw("claw_low", center, ring - 5.0, flip(-12.0), flip(-86.0), 12.0, 0.17, 2.0))
        parts.append(claw("claw_far", center, ring - 7.0, flip(-90.0), flip(-172.0), 9.0, 0.17, 2.0))
        parts.append(boss("foot_boss", 23.0, 0.13, (center[0], center[1] - ring + 9.0), 0.17))
        gem((center[0], center[1] - ring + 9.0), 0.046, 0.285)
        # The knuckle they grow from.
        knuckle = (center[0] - sign * (ring - 6.0), center[1] - 12.0)
        parts.append(boss("knuckle", 31.0, 0.17, knuckle, 0.15))
        gem(knuckle, 0.060, 0.31)
        # The crest on the ring.
        parts.append(boss("orb_crest", 18.0, 0.10, (center[0], center[1] + mid), 0.12))
        gem((center[0], center[1] + mid), 0.034, 0.20)
        for lean, length in ((24.0, 0.23), (43.0, 0.15)):
            for way in (-1, 1):
                angle = math.radians(90.0 + way * lean)
                base = (u(center[0] + math.cos(angle) * (ring - 3.0)), u(center[1] + math.sin(angle) * (ring - 3.0)), 0.0)
                parts.append(K.thorn("orb_thorn", length, 0.040, base, angle, 0.09))
        return parts

    both(orb_ring)

    # Where the middle steps down to the wings: a horn curving down along each side.
    def step(sign):
        parts = []
        corner = (sign * (half - 5.0), top - 5.0)
        parts.append(boss("corner", 20.0, 0.11, corner, 0.11))
        gem(corner, 0.040, 0.205)
        bm = bmesh.new()
        previous = None
        start, bend, end = Vector((corner[0], corner[1] + 1)), Vector((corner[0] + sign * 30, corner[1] - 1)), Vector((corner[0] + sign * 58, wing_top + 3))
        for k in range(19):
            t = k / 18
            spot = start.lerp(bend, t).lerp(bend.lerp(end, t), t)
            ahead = (bend.lerp(end, t) - start.lerp(bend, t)).normalized()
            across = Vector((-ahead.y, ahead.x))
            thick = 0.062 * (1.0 - t) ** 0.7 + 0.002
            loop = [bm.verts.new((u(spot.x) + across.x * math.cos(a) * thick, u(spot.y) + across.y * math.cos(a) * thick, 0.09 - 0.03 * t + math.sin(a) * thick))
                    for a in (2.0 * math.pi * s / 10 for s in range(10))]
            if previous:
                for s in range(10):
                    n = (s + 1) % 10
                    bm.faces.new((previous[s], previous[n], loop[n], loop[s]))
            previous = loop
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        horn = P.mesh_object("horn", bm)
        K._smooth(horn, subdivide=1)
        parts.append(horn)
        return parts

    both(step)

    # The skull over the middle, wings of thorns spreading from behind it.
    head = 50.0
    skull_at = (0.0, top + 13.0)
    crest = [(-43, top - 12), (43, top - 12), (35, top + 5), (22, top + 21), (0, top + 27), (-22, top + 21), (-35, top + 5)]
    back = outline_plate("crest_back", crest, 0.06, 0.0, 0.04)
    back.data.materials.append(leather)
    iron.append(molding("crest", crest, [(0.0, 0.0), (0.004, 0.12), (0.02, 0.165), (0.042, 0.15), (0.055, 0.11), (0.06, 0.05)]))
    face = skull(skull_at, head, 0.27)
    face.data.materials.append(cast("cast"))
    for sign in (-1, 1):
        for angle, length, base, x, y in ((10.0, 0.74, 0.050, 26.0, 2.0), (27.0, 0.52, 0.044, 24.0, 9.0), (48.0, 0.34, 0.036, 20.0, 15.0)):
            way = math.radians(angle if sign > 0 else 180.0 - angle)
            horn = K.thorn("crest_thorn", length, base, (u(sign * x), u(top + y), 0.06), way, 0.08)
            if sign < 0:
                # (thorn() bends to its left; the left side's bend the other way.)
                horn.scale.y = -1.0
            iron.append(horn)
        eye = (sign * EYE[0] * head, skull_at[1] + EYE[1] * head)
        hit, spot_at, _normal, _index = face.ray_cast(Vector((u(eye[0]), u(eye[1]), 5.0)), Vector((0.0, 0.0, -1.0)))
        gem(eye, 0.024, (spot_at.z if hit else 0.3) + 0.016)

    # A setting for every slot.
    slots = []
    rim = [(0.0, 0.0), (0.008, 0.028), (0.022, 0.034), (0.034, 0.012), (0.040, -0.02)]

    def setting(x, y, box, z):
        w = box / 2.0 + 3.5
        obj = molding("setting", [(x - w, y - w), (x + w, y - w), (x + w, y + w), (x - w, y + w)], rim)
        obj.location.z = z
        iron.append(obj)
        slots.append((x, y, box))

    main_y = (FOOT + top) / 2.0
    side_y = (FOOT + wing_top) / 2.0 + 1.0
    wing_middle = half + (wing - 11.0) / 2.0
    for k in (1, 0):
        setting(-wing_middle - (k - 0.5) * (side + side_gap), side_y, side, -0.07)
    for k in range(count):
        setting(-main_width / 2.0 + size / 2.0 + k * (size + gap), main_y, size, 0.01)
    for k in (0, 1):
        setting(wing_middle + (k - 0.5) * (side + side_gap), side_y, side, -0.07)

    K.dress(iron, K.KIT_STYLE)
    stone = K.gem(K.KIT_STYLE)
    for obj in gems:
        obj.data.materials.clear()
        obj.data.materials.append(stone)
    for obj in bpy.context.scene.objects:
        if obj.type == 'MESH':
            obj.location.y -= u(middle_y)

    px = K.PX / 100.0
    pictured = (2 * round(width * px / 2.0), 2 * round(TOP * px / 2.0))

    def spot(x, y):
        return [round(pictured[0] / 2.0 + x * px, 1), round(pictured[1] / 2.0 - (y - middle_y) * px, 1)]

    info = {"size": list(pictured), "hole": round(HOLE * px), "orbs": [spot(-orb, orb_y), spot(orb, orb_y)],
            "slots": [[*spot(x, y), box * px] for x, y, box in slots]}
    return info, pictured


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    samples = 128
    if args and args[0].startswith("--samples="):
        samples = int(args.pop(0).split("=")[1])
    path = os.path.join(K.KIT, "kit.json")
    for name in args or list(LAYOUTS):
        P.reset_scene()
        info, pictured = bar(name)
        K.studio(pictured[0], pictured[1], units_per_px=1.0 / K.PX, samples=samples, view="Standard")
        bpy.context.scene.render.filepath = os.path.join(K.KIT, name + ".png")
        bpy.ops.render.render(write_still=True)
        # (Read again just before writing: two layouts may render at once.)
        with open(path) as handle:
            manifest = json.load(handle)
        manifest["pieces"][name] = info
        with open(path, "w") as handle:
            json.dump(manifest, handle, indent=1, sort_keys=True)
        print("PIECE", name, info)


if __name__ == "__main__":
    main()
