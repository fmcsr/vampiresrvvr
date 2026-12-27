"""The hero's body and clothes: a lean, bearded fighter in a navy tunic that falls in panels from a red
sash to below his knees, and what goes over it (hero_armor.py): first of all a heavy navy cloak with a
wolf's pelt on its shoulders.

Everything is made on the hero's rig (hero.py) the way the bosses' gear is (boss_gear.py): garments are
cut from the body's own shape, a little outside it, with more cloth than the body needs, and fall over
it as cloth in a pose he is often in, so sleeves and trousers wrinkle where real ones do; belts,
buckles, plates and boots are built from shapes; and all of it is baked from the fine meshes into the
textures of lighter ones. What hangs free (the tunic's panels, the sash's ends, the cloak) hangs on
chains of bones that the game swings as cloth (scripts/player/hero_cloth.gd).
"""
import math
import os

import bmesh
import bpy
import numpy
from mathutils import Matrix, Vector, noise

import boss_gear as W
import hero as H
import hero_gear as G
import hero_hair
import painted as P
import skeleton as K

BUILD = os.path.join(H.ROOT, "art", "build", "hero")

smooth, table = W.smooth, W.table


# --- The body ---------------------------------------------------------------------------------------------

def refit(mesh, source, rig):
    """Carries a skinned mesh from one rig's rest pose to another's with the same bones (their arms
    differ by two centimetres)."""
    skins = {}
    for group in mesh.vertex_groups:
        old, new = source.data.bones.get(group.name), rig.data.bones.get(group.name)
        if old and new:
            skins[group.index] = (rig.matrix_world @ new.matrix_local) @ (source.matrix_world @ old.matrix_local).inverted()
    for vertex in mesh.data.vertices:
        at, total = Vector(), 0.0
        for entry in vertex.groups:
            if entry.group in skins:
                at += (skins[entry.group] @ vertex.co) * entry.weight
                total += entry.weight
        if total > 0.0:
            vertex.co = at / total
    mesh.data.update()
    return mesh


def lean(body):
    """Takes the body from a bodybuilder's to a swordsman's: slimmer arms, chest and thighs. The joints
    stay where the rig has them."""
    for vertex in body.data.vertices:
        p = vertex.co
        x, z = abs(p.x), p.z
        # The trunk: a narrower chest and back, the waist nearly as it was.
        wide = table(z, [(0.8, 0.94), (0.95, 0.95), (1.08, 0.97), (1.22, 0.93), (1.36, 0.87), (1.47, 0.9), (1.56, 0.96), (1.6, 1.0)])
        deep = table(z, [(0.8, 0.95), (1.0, 0.95), (1.15, 1.0), (1.3, 0.92), (1.45, 0.94), (1.56, 1.0)])
        trunk = Vector((p.x * wide, 0.02 + (p.y - 0.02) * deep, z))
        # The arms, about their bones.
        thin = table(x, [(0.15, 0.86), (0.24, 0.79), (0.36, 0.8), (0.46, 0.88), (0.54, 0.84), (0.64, 0.95), (0.69, 1.0)])
        limb = Vector((p.x, 0.07 + (p.y - 0.07) * thin, 1.452 + (z - 1.452) * thin))
        arm = smooth(0.13, 0.25, x) * smooth(1.2, 1.3, z)
        shaped = trunk.lerp(limb, arm)
        # The legs, about theirs.
        if z < 0.95:
            side = 1.0 if p.x > 0.0 else -1.0
            bone = Vector((side * 0.091, table(z, [(0.086, 0.088), (0.54, 0.04), (0.97, 0.036)]), z))
            slim = table(z, [(0.1, 1.0), (0.2, 0.96), (0.36, 0.92), (0.54, 0.95), (0.75, 0.89), (0.9, 0.92)])
            leg = bone + (p - bone) * slim
            leg.z = z
            shaped = leg.lerp(shaped, smooth(0.84, 0.95, z))
        vertex.co = shaped
    body.data.update()
    return body


def bare(rig):
    """The whole bare body on the rig, in its rest pose, with its weights: what everything is cut from."""
    objects = H.import_gltf(H.BODY)
    source = H.armature_of(objects)
    body = next(obj for obj in objects if obj.type == 'MESH' and obj.name.startswith("SuperHero_Male"))
    W.loose(body)
    refit(body, source, rig)
    for obj in objects:
        if obj is not body:
            bpy.data.objects.remove(obj)
    body.name = body.data.name = "bare"
    return lean(body)


# --- Sewing -------------------------------------------------------------------------------------------------

def _copy(obj, name):
    copy = obj.copy()
    copy.data = obj.data.copy()
    copy.name = copy.data.name = name
    bpy.context.scene.collection.objects.link(copy)
    return copy


def cut(name, body, keep, voxel=0.011, rounds=14, gap=0.006, ease=lambda p: 0.0, flat=0.0):
    """A garment cut from the body: its shape evened out into small squares, smoothed so cloth spans the
    hollows between the muscles, and laid gap + ease(position) outside it; keep(position) says where
    there is any. Keeps the body's weights."""
    shape = W.dummy([_copy(body, name)], voxel)
    shape.name = shape.data.name = name
    G._delete_faces(shape, lambda at, normal, face: not keep(at))
    tree = G._bvh([body])

    def fit(bm, world, inverse):
        for _round in range(rounds):
            bmesh.ops.smooth_vert(bm, verts=bm.verts, factor=0.5, use_axis_x=True, use_axis_y=True, use_axis_z=True)
        bm.normal_update()
        for vertex in bm.verts:
            hit, normal, _index, _distance = tree.find_nearest(vertex.co)
            out = (vertex.co - hit).dot(normal)
            need = gap + ease(vertex.co)
            if out < need:
                vertex.co += (normal * 0.5 + vertex.normal * 0.5).normalized() * (need - out)
        for _round in range(3):
            bmesh.ops.smooth_vert(bm, verts=bm.verts, factor=0.5, use_axis_x=True, use_axis_y=True, use_axis_z=True)
    G._edit(shape, fit)
    for polygon in shape.data.polygons:
        polygon.use_smooth = True
    return shape


def fall(garment, body, pose, solid, held, blur=4, share=None, rest=None, frames=40, slack=0.05, back=None, **cloth):
    """Lets a garment made in the rest pose fall over the body in a pose, with slack more cloth than it
    needs (held(rest position) stays put), and carries it back to the rest pose with its weights;
    back(rest position) is how much of the way (0..1) a point then goes back to where it was cut."""
    before = [vertex.co.copy() for vertex in garment.data.vertices]
    weights = W.follow(garment, [body], rest, share or {}, blur)
    pins = [held(vertex.co) for vertex in garment.data.vertices]
    names = rest.names
    garment.vertex_groups.clear()
    for k in numpy.nonzero(weights.max(axis=0) > 0.001)[0]:
        group = garment.vertex_groups.new(name=names[k])
        for index in numpy.nonzero(weights[:, k] > 0.001)[0]:
            group.add([int(index)], float(weights[index, k]), 'REPLACE')
    posed, name = pose.shape(garment), garment.name
    bpy.data.objects.remove(garment)
    posed.name = posed.data.name = name
    W.drape(posed, lambda index: pins[index], [solid], frames, slack=slack, **cloth)
    pose.undo(posed, weights)
    if back:
        for vertex, at in zip(posed.data.vertices, before):
            vertex.co = vertex.co.lerp(at, back(at))
    return posed


def neckline(p, radius=0.07, low=1.492, center=(0.0, 0.026)):
    """False inside the round opening a neck comes out of."""
    return p.z < low or (p.z < 1.57 and math.hypot(p.x - center[0], (p.y - center[1]) * 0.92) > radius)


def armpit(p):
    """How much a point lies in the web of cloth between the arm and the side, that bunches up when the
    arm hangs and would hang like a bat's wing when it's raised."""
    x = abs(p.x)
    return smooth(0.1, 0.17, x) * smooth(0.4, 0.27, x) * smooth(1.47, 1.42, p.z) * smooth(1.18, 1.27, p.z)


def bodice(body, pose, solid, rest):
    """The tunic above the waist with its sleeves: close at the chest and the waist, easier in the arms,
    wrinkled at the elbows and the cuffs."""
    def ease(p):
        x, z = abs(p.x), p.z
        sleeve = smooth(0.17, 0.25, x) * smooth(1.25, 1.32, z)
        return (1.0 - sleeve) * (0.004 + 0.004 * smooth(1.12, 1.3, z)) + sleeve * (0.004 + 0.007 * smooth(0.3, 0.42, x) * smooth(0.66, 0.54, x))
    garment = cut("bodice", body, lambda p: p.z > 0.985 and neckline(p) and abs(p.x) < 0.668, voxel=0.0098, gap=0.007, ease=ease)
    return fall(garment, body, pose, solid, lambda p: p.z < 1.105 or abs(p.x) > 0.652 or not neckline(p, 0.09, 1.478),
                rest=rest, frames=36, slack=0.045, back=lambda p: 0.7 * armpit(p), weight=0.3, stiff=14.0, bend=0.35, gap=0.005)


def trousers(body, pose, solid, rest):
    """Close dark trousers, from the waist into the boots."""
    def ease(p):
        return 0.002 + 0.005 * smooth(0.95, 0.75, p.z) * smooth(0.12, 0.3, p.z)
    garment = cut("trousers", body, lambda p: 0.1 < p.z < 1.04, voxel=0.011, gap=0.005, ease=ease)
    return fall(garment, body, pose, solid, lambda p: p.z > 0.985 or p.z < 0.125, rest=rest, frames=30, slack=0.055,
                weight=0.3, stiff=14.0, bend=0.4, gap=0.004)


# --- What hangs from the waist ---------------------------------------------------------------------------------

# They meet in front and behind when he stands; his legs part them.
PANELS = {"front": ((1.0, 92.0), (3.0, 90.0)), "back": ((96.0, 179.0), (97.0, 176.5))}
WAIST, HEM = 1.075, 0.43
CENTER = Vector((0.0, 0.028))


def outlines(points, top, bottom, rows, sides=72):
    """The way out from the middle to the body's outline, by row and by direction, never less than at
    the row above: what hangs from the hips doesn't follow the legs in."""
    widest, rings = [0.0] * sides, []
    outline = None
    for i in range(rows + 1):
        z = top + (bottom - top) * i / rows
        outline = G._section(points, z, 0.012) or outline
        for j in range(sides):
            a = math.tau * j / sides
            widest[j] = max(widest[j], G._section_radius(outline, CENTER, Vector((math.sin(a), -math.cos(a)))))
        rings.append(list(widest))

    def reach(row, angle):
        at = (angle / math.tau % 1.0) * sides
        k = int(at) % sides
        return rings[row][k] + (rings[row][(k + 1) % sides] - rings[row][k]) * (at - int(at))
    return reach


def panel(name, side, reach, corners, top=WAIST, bottom=HEM, columns=18, rows=34, lift=0.012, flare=0.1, folds=0.02, seed=0.0, hem=None):
    """One of the tunic's panels as rows of points hanging from the waist: corners are its two edges'
    angles at the waist and at the hem, hem how far off bottom its hem is across it."""
    (a0, a1), (b0, b1) = corners
    laid = []
    for i in range(rows + 1):
        t = i / rows
        row = []
        for j in range(columns + 1):
            u = j / columns
            angle = math.radians((a0 + (b0 - a0) * t ** 1.3) * (1.0 - u) + (a1 + (b1 - a1) * t ** 1.3) * u)
            behind = max(-math.cos(angle), 0.0)
            phase = u * math.tau * 2.1 + seed + 1.6 * noise.noise(Vector((u * 2.2, t * 0.8, seed)))
            wave = (math.sin(phase) + 0.35 * math.sin(phase * 2.3 + seed)) * folds * t ** 1.3
            radius = reach(i, angle * side) + lift + (flare + 0.03 * behind) * t ** 1.25 + wave
            low = bottom if hem is None else bottom + hem(u)
            row.append(Vector((math.sin(angle) * radius * side, CENTER.y - math.cos(angle) * radius, top + (low - top) * t)))
        laid.append(row)
    return laid


def mark(obj, edge, along):
    """Marks a mesh's points with how far each is from the piece's border and how far along it, in metres,
    for braid and stitches (see bordered()). Kept as 1 - distance, so a part without marks has no border."""
    for name, values in (("edge", [max(1.0 - far, 0.0) for far in edge]), ("along", along)):
        if name in obj.data.attributes:
            obj.data.attributes.remove(obj.data.attributes[name])
        obj.data.attributes.new(name, 'FLOAT', 'POINT').data.foreach_set("value", values)
    return obj


def marked(sheet, places, wide, long, borders=("left", "right", "hem")):
    """Marks a sheet (its points' places on it, 0 to 1) wide by long metres along the borders named."""
    edge, along = [], []
    for u, v in places:
        near = [(u * wide, v * long)] if "left" in borders else []
        near += [((1.0 - u) * wide, v * long)] if "right" in borders else []
        near += [((1.0 - v) * long, u * wide)] if "hem" in borders else []
        near += [(v * long, u * wide)] if "top" in borders else []
        closest = min(near) if near else (1.0, 0.0)
        edge.append(closest[0])
        along.append(closest[1])
    return mark(sheet, edge, along)


# --- Putting a piece together --------------------------------------------------------------------------------

# How much of the triangles counted for each part the game's own copies keep: about 40,000 for the free kit,
# all of it together.
SHARE = 0.84


class Piece(W.Dresser):
    """One of the meshes the game shows or hides: parts, each a fine mesh with its surface and weights,
    and how many triangles the game's own copy of it has. finish() bakes the fine ones into it."""

    def __init__(self, name, rig, size=1024, reach=0.006):
        """reach: how far apart the fine and the light mesh may lie."""
        super().__init__(rig)
        self.name, self.size, self.reach, self.fine = name, size, reach, []
        # What the game hides on its own (see add()), once finished: meshes named <piece>_<part>.
        self.apart = []
        self.part = None

    def add(self, obj, weights, surface=None, light=None, round=0, fine=None, split=False):
        """light: the triangles to leave of it (None: all of them); round: how many times the fine mesh
        is rounded off for the bake; fine: the fine mesh, if it isn't the same one. What's added while
        self.part is set becomes a mesh of its own wearing the same textures, which something worn over it
        hides (hero_gear.COVERS): "Shoulders" (one for each, as a cloak may lie on only one), "Elbows" or
        "Back". split: what of it lies on his back becomes the part "Back": cloaks hang right there, and
        thick cloth round the hips would show through them whenever he twists."""
        right_side_out(obj)
        fine = fine or _copy(obj, obj.name + "_fine")
        if surface:
            fine.data.materials.clear()
            fine.data.materials.append(surface)
            for polygon in fine.data.polygons:
                polygon.material_index = 0
        if round:
            modifier = fine.modifiers.new("Round", 'SUBSURF')
            modifier.levels = modifier.render_levels = round
            P.select_only(fine)
            bpy.ops.object.modifier_apply(modifier=modifier.name)
        fine.vertex_groups.clear()
        self.fine.append(fine)
        if light:
            K._light(obj, int(light * SHARE + 0.5))
        if self.part == "Shoulders":
            self._flag(obj, "Shoulders_L", lambda at: at.x >= 0.0)
            self._flag(obj, "Shoulders_R", lambda at: at.x < 0.0)
        elif self.part:
            self._flag(obj, self.part, lambda at: True)
        elif split:
            self._flag(obj, "Back", lambda at: at.y > 0.045)
        return super().add(obj, weights, surface)

    def _flag(self, obj, part, belongs):
        """Marks the faces of obj whose middles belong to a part, for finish()."""
        flag = obj.data.attributes.new("part_" + part, 'INT', 'FACE')
        flag.data.foreach_set("value", [int(belongs(obj.matrix_world @ polygon.center)) for polygon in obj.data.polygons])

    def detail(self, obj, surface):
        """Something only the textures show, like small rivets."""
        obj.data.materials.clear()
        obj.data.materials.append(surface)
        for polygon in obj.data.polygons:
            polygon.material_index = 0
        obj.vertex_groups.clear()
        self.fine.append(obj)

    def finish(self, baked=True):
        """The piece as one light mesh on the rig wearing its baked textures."""
        for fine in self.fine:
            fine.modifiers.clear()
            while len(fine.data.uv_layers) > 1:
                fine.data.uv_layers.remove(fine.data.uv_layers[-1])
            if len(fine.data.uv_layers) == 0:
                fine.data.uv_layers.new(name="scan")
            fine.data.uv_layers[0].name = "scan"
        light = self.assemble()
        light.name = light.data.name = self.name
        fine = P.join(self.fine, self.name + "_fine")
        if baked:
            bake(light, fine, self.size, self.name, self.reach)
            bpy.data.objects.remove(fine)
        else:
            light["fine"] = fine.name
        for name in [a.name for a in light.data.attributes if a.name in ("edge", "along", "trim", "blood")]:
            light.data.attributes.remove(light.data.attributes[name])
        for name in [a.name for a in light.data.attributes if a.name.startswith("part_")]:
            self.apart.append(self._parted(light, name))
        K.bind([light] + self.apart, self.rig)
        return light

    def _parted(self, light, flag):
        """Takes the faces flagged so out of the finished piece into a mesh of their own."""
        chosen = [value.value for value in light.data.attributes[flag].data]
        other = _copy(light, self.name + "_" + flag.removeprefix("part_"))
        for obj, keep in ((light, 0), (other, 1)):
            bm = bmesh.new()
            bm.from_mesh(obj.data)
            bm.faces.ensure_lookup_table()
            bmesh.ops.delete(bm, geom=[face for face, value in zip(bm.faces, chosen) if value != keep], context='FACES')
            bm.to_mesh(obj.data)
            bm.free()
            obj.data.attributes.remove(obj.data.attributes[flag])
        return other


# The largest texture the game gets: the hero is about 110 px tall in play and 700 at most in the inventory
# and the camp.
TEXTURE_MOST = 1024


def bake(light, fine, size, name, reach):
    """Bakes a fine mesh's surfaces into color, normal and occlusion-roughness-metal textures of a light one
    lying on it, and gives that one plain material wearing them. A larger size than TEXTURE_MOST is only
    baked at, then scaled down: finer than baking it small."""
    os.makedirs(BUILD, exist_ok=True)
    while light.data.uv_layers:
        light.data.uv_layers.remove(light.data.uv_layers[0])
    light.data.uv_layers.new(name="UVMap")
    P.unwrap(light, 0.003)
    material = bpy.data.materials.new("Gear_" + name)
    material.use_nodes = True
    light.data.materials.clear()
    light.data.materials.append(material)
    for polygon in light.data.polygons:
        polygon.material_index = 0
    nodes, links = material.node_tree.nodes, material.node_tree.links
    target = nodes.new('ShaderNodeTexImage')
    nodes.active = target
    hidden = [obj for obj in bpy.context.scene.objects if obj.type == 'MESH' and obj not in (light, fine) and not obj.hide_render]
    for obj in hidden:
        obj.hide_render = True
    used = [K.SURFACES[slot.material.name] for slot in fine.material_slots]
    images = {}
    for channel in ("color", "orm", "normal"):
        image = bpy.data.images.new(f"{name}_{channel}", size, size, alpha=False, is_data=channel != "color")
        target.image = image
        for surface in used:
            surface.show(channel)
        P.select_only(light)
        fine.select_set(True)
        bpy.ops.object.bake(type='NORMAL' if channel == "normal" else 'EMIT', margin=6, use_clear=True, use_selected_to_active=True,
                            cage_extrusion=reach, max_ray_distance=reach * 4.0)
        if size > TEXTURE_MOST:
            image.scale(TEXTURE_MOST, TEXTURE_MOST)
        image.filepath_raw = os.path.join(BUILD, f"{name}_{channel}.png")
        image.file_format = 'PNG'
        image.save()
        # Into the .blend too (hero.DRESSED).
        image.pack()
        images[channel] = image
    for obj in hidden:
        obj.hide_render = False
    nodes.remove(target)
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
    return light


def tree_of(*objects):
    return G._bvh(objects)


# --- The sash ------------------------------------------------------------------------------------------------------

def winding(name, points, middle, tall, tilt=0.0, phase=0.0, lift=0.004, thick=0.012, folds=0.0045, seed=0.0, columns=84, rows=13):
    """One turn of a broad cloth wound round the waist over points (the tunic's): gathered in long folds that
    run round with it, dipping by tilt."""
    laid = []
    for i in range(rows):
        v = -1.0 + 2.0 * i / (rows - 1)
        row = []
        for j in range(columns):
            a = math.tau * j / columns
            way = Vector((math.sin(a), -math.cos(a)))
            z = middle + tilt * math.sin(a + phase) + v * tall * 0.5 * (1.0 + 0.1 * noise.noise(Vector((way.x * 1.7, way.y * 1.7, seed))))
            drift = 1.4 * noise.noise(Vector((way.x * 1.3, way.y * 1.3, seed + 3.0))) + 0.5 * noise.noise(Vector((way.x * 3.5, way.y * 3.5, v * 1.2 + seed)))
            ridge = 0.5 + 0.5 * math.cos((v * 1.75 + drift) * math.pi)
            swell = thick * (1.0 - abs(v) ** 3.0) + folds * (ridge ** 0.7 - 0.3) * (1.0 - v * v)
            row.append((way, z, lift + swell))
        laid.append(row)
    outline = {}

    def reach(way, z, j):
        k = round(z / 0.008)
        if k not in outline:
            outline[k] = G._section(points, k * 0.008, 0.012)
        return G._section_radius(outline[k], CENTER, way)
    placed = []
    for i, row in enumerate(laid):
        placed.append([Vector((way.x * (reach(way, z, j) + out), CENTER.y + way.y * (reach(way, z, j) + out), z)) for j, (way, z, out) in enumerate(row)])
    return W.outward(W.grid(name, placed, closed=True), Vector((CENTER.x, CENTER.y, middle)), axis=True)


def knot(at, out, size=1.0, seed=2.0):
    """The sash's knot, standing out from the hip at a point: a fold drawn tight over two crossed ends."""
    out = Vector(out).normalized()
    up = Vector((0.0, 0.0, 1.0))
    side = up.cross(out).normalized()

    def lump(center, wide, tall, deep, lean, turns, amount):
        rows = []
        for i in range(13):
            v = math.pi * i / 12
            row = []
            for j in range(20):
                a = math.tau * j / 20
                p = Vector((math.cos(a) * math.sin(v), math.cos(v), math.sin(a) * math.sin(v)))
                crease = 1.0 + amount * math.sin(p.x * turns + p.y * 2.0 + 2.0 * noise.noise(p * 1.6 + Vector((seed, 0.0, 0.0))))
                x, y = p.x * math.cos(lean) - p.y * math.sin(lean), p.x * math.sin(lean) + p.y * math.cos(lean)
                row.append(center + (side * x * wide + up * y * tall + out * p.z * deep) * crease * size)
            rows.append(row)
        return W._tidy(W.grid("knot", rows, closed=True))
    return P.join([lump(at + out * 0.018, 0.03, 0.04, 0.024, 0.25, 9.0, 0.11), lump(at + out * 0.006 - side * 0.034, 0.03, 0.026, 0.017, 0.9, 8.0, 0.1),
                   lump(at + out * 0.006 + side * 0.034 - up * 0.004, 0.03, 0.024, 0.017, -0.7, 8.0, 0.1)], "knot")


def sash_tail(name, start, out, over, long, lean, wide=0.105, seed=0.0, columns=10, rows=30, lift=0.012):
    """One end of the sash hanging from the knot at start over the tunic (over(angle, z): how far out it
    is there), leaning lean metres to his left at its end: gathered at the knot, folded lengthwise."""
    angle = math.atan2(start.x, -(start.y - CENTER.y))
    top = math.hypot(start.x, start.y - CENTER.y)
    laid, far = [], 0.0
    for i in range(rows + 1):
        t = i / rows
        z = start.z - long * t
        broad = wide * table(t, [(0.0, 0.3), (0.12, 0.45), (0.5, 0.8), (1.0, 1.0)])
        middle = angle + (lean * t + 0.012 * math.sin(t * 5.0 + seed)) / 0.24
        far = max(far, max(over(middle + d, z) for d in (-0.12, 0.0, 0.12)))
        base = max(far + lift, top * (1.0 - smooth(0.0, 0.25, t)))
        row = []
        for j in range(columns + 1):
            u = j / columns - 0.5
            fold = 0.013 * (0.35 + 0.65 * (1.0 - t)) * math.cos(u * math.tau * 1.5 + seed + 0.8 * t) + 0.006 * math.sin(t * 9.0 + u * 3.0 + seed)
            a = middle + u * broad / base
            row.append(Vector((math.sin(a) * (base + fold + 0.01), CENTER.y - math.cos(a) * (base + fold + 0.01), z)))
        laid.append(row)
    return W.torn(name, laid, lambda u: 0.97 + 0.03 * math.sin(u * 40.0 + seed))


# --- On the shoulders ---------------------------------------------------------------------------------------------------

def mantle(name, pose, seam_height, solids, bodies, reach, drop=0.7, seed=0.0, lengths=12, columns=72, neck=(0.105, 0.1), pleats=7.0, depth=0.03, lift=0.02, gap=0.008):
    """A short cape round the shoulders from the neck down: reaching reach(angle) out (0 in front). Falls in
    the pose and follows the bodies under it. Returns it with each point's place on it."""
    middle = pose.heads["neck_01"].copy()
    under = tree_of(*solids)
    laid = []
    for i in range(lengths + 1):
        t = i / lengths
        row = []
        for j in range(columns):
            a = math.tau * j / columns
            way = Vector((math.sin(a), -math.cos(a), 0.0))
            pleat = 0.03 * t * math.sin(a * pleats + 2.0 * noise.noise(Vector((way.x * 1.5, way.y * 1.5, seed))))
            spot = Vector((middle.x + way.x * neck[0], middle.y + 0.0 + way.y * neck[1], 0.0)) + way * (reach(a) * t + pleat * 0.5)
            hit = under.ray_cast(Vector((spot.x, spot.y, middle.z + 0.12)), Vector((0.0, 0.0, -1.0)))[0]
            if i == 0:
                spot.z = max(hit.z + lift if hit else 0.0, middle.z + seam_height - 0.02 * max(math.cos(a), 0.0))
            else:
                step = (Vector((spot.x, spot.y, 0.0)) - Vector((laid[-1][j].x, laid[-1][j].y, 0.0))).length
                spot.z = max(hit.z + lift if hit else 0.0, laid[-1][j].z - step * drop) + pleat * 0.2
            row.append(spot)
        laid.append(row)
    sheet, places = W.torn(name, laid, lambda u: 1.0 - depth * 0.5 + depth * noise.noise(Vector((math.sin(math.tau * u) * 5.0, math.cos(math.tau * u) * 5.0, seed))), closed=True)
    W.drape(sheet, lambda index: places[index][1] < 0.02, solids, 60, weight=0.5, stiff=20.0, bend=2.0, gap=gap)
    W.outward(sheet, Vector((middle.x, middle.y, middle.z - 0.1)))
    weights = W.follow(sheet, bodies, pose, W.MANTLE, 10)
    return sheet, places, weights


def head_place(body):
    """Where the head stands: the middle of its outline, and its top."""
    head = [vertex.co for vertex in body.data.vertices if vertex.co.z > 1.62]
    middle = (min(p.y for p in head) + max(p.y for p in head)) * 0.5
    return Vector((0.0, middle, 0.0)), max(p.z for p in head)


def shoulders(pose, coat, body, voxel=0.013):
    """What lies on the shoulders falls on, in the pose: the tunic's and the neck, without the head."""
    neck = _copy(body, "neck")
    G._delete_faces(neck, lambda at, normal, face: at.z > 1.585 or abs(at.x) > 0.3 or at.z < 1.2)
    parts = [pose.shape(coat), pose.shape(neck)]
    bpy.data.objects.remove(neck)
    return W.dummy(parts, voxel)


# --- Straps, plates and boots ----------------------------------------------------------------------------------------------

def ribbon(name, tree, points, width, thick=0.004, lift=0.002, across=6, closed=False, sharp=6.0, rounds=6, stiff=0.5, center=None):
    """A strap lying on a surface along points (each moved onto it first): it spans the surface's folds
    (rounds: how evenly) and follows its curve across, its edges turned down; marked along its two edges."""
    path = []
    for point in points:
        hit, normal, _index, _distance = tree.find_nearest(Vector(point))
        path.append((hit, normal))
    count = len(path)
    inside = Vector(center) if center else None
    raw = [p for p, _n in path]
    for _round in range(rounds):
        path = [((path[i - 1][0] + path[i][0] * 2.0 + path[(i + 1) % count][0]) / 4.0 if closed or 0 < i < count - 1 else path[i][0],
                 (path[i - 1][1] + path[i][1] * 2.0 + path[(i + 1) % count][1]).normalized() if closed or 0 < i < count - 1 else path[i][1]) for i in range(count)]
        # Never into what it lies on.
        path = [(p + n * max((q - p).dot(n), 0.0), n) for (p, n), q in zip(path, raw)]
    rows, edge, along, far = [], [], [], 0.0
    for i, (point, normal) in enumerate(path):
        ahead = (path[(i + 1) % count if closed else min(i + 1, count - 1)][0] - path[i - 1 if closed or i else 0][0]).normalized()
        side = ahead.cross(normal).normalized()
        if i:
            far += (point - path[i - 1][0]).length
        row = []
        for k in range(across + 3):
            c = min(max(-1.0 + 2.0 * (k - 1) / across, -1.0), 1.0)
            spot = point + side * c * width * 0.5
            hit, _local, _index, distance = tree.find_nearest(spot)
            if distance < width:
                under = (hit - spot).dot(normal)
                spot = spot + normal * (under if under > 0.0 else under * stiff)
            tucked = k in (0, across + 2)
            row.append(spot + normal * (lift + (0.0 if tucked else thick * (1.0 - 0.25 * abs(c) ** sharp))) - (normal * 0.004 if tucked else Vector()))
            edge.append((1.0 - abs(c)) * width * 0.5)
            along.append(far)
        rows.append(row)
    if closed:
        rows.append([p.copy() for p in rows[0]])
        edge += edge[:across + 3]
        along += [far + (path[0][0] - path[-1][0]).length] * (across + 3)
    made = W.grid(name, rows)
    mark(made, edge, along)
    # Facing away from what it lies on.
    middle = len(path) // 2
    face = min(made.data.polygons, key=lambda polygon: (polygon.center - path[middle][0]).length)
    if face.normal.dot(path[middle][1]) < 0.0:
        made.data.flip_normals()
    return made, path


def placed(obj, at, out, up=(0.0, 0.0, 1.0)):
    """Stands something built at the origin facing -Y, its top to +Z, at a point facing out."""
    out = Vector(out).normalized()
    up = Vector(up)
    side = up.cross(-out).normalized()
    over = (-out).cross(side).normalized()
    turn = Matrix((side, -out, over)).transposed().to_4x4()
    return W.move(obj, Matrix.Translation(at) @ turn)


def around_body(tree, height, columns=64, tilt=0.0, phase=0.0, center=CENTER):
    """Points round the body at a height, dipping by tilt: where a strap goes."""
    points = []
    for j in range(columns):
        a = math.tau * j / columns
        way = Vector((math.sin(a), -math.cos(a), 0.0))
        at = Vector((center.x, center.y, height + tilt * math.sin(a + phase)))
        hit = tree.ray_cast(at + way * 0.7, -way, 0.7)[0]
        points.append(hit or at + way * 0.15)
    return points


def purse(wide=0.085, tall=0.1, deep=0.042):
    """A small leather pouch with a flap, at the origin (the middle of its back, near its top)."""
    def section(z, w, d, out=0.0):
        return [Vector((x * w * 0.5, -d * (0.5 - y * 0.5) - out, z)) for x, y in ((-1, 0.9), (-1, -0.4), (-0.72, -1), (0.72, -1), (1, -0.4), (1, 0.9))]
    body = W.loft("purse", [section(-tall * 0.93, wide * 0.72, deep * 0.6), section(-tall * 0.8, wide * 0.98, deep * 1.0), section(-tall * 0.4, wide * 1.04, deep * 1.05),
                            section(0.0, wide * 0.92, deep * 0.72), section(tall * 0.05, wide * 0.8, deep * 0.4)], True, 60.0)
    rows = []
    for z, d, w in ((tall * 0.07, 0.1, 0.9), (tall * 0.075, 0.55, 0.96), (tall * 0.02, 0.95, 1.02), (-tall * 0.2, 1.16, 1.07), (-tall * 0.42, 1.2, 1.0), (-tall * 0.56, 1.2, 0.72)):
        rows.append([Vector((x * wide * 0.5 * w, -deep * d - 0.002, z - (0.012 * (1.0 - abs(x)) if z < -tall * 0.3 else 0.0))) for x in (-1.0, -0.5, 0.0, 0.5, 1.0)])
    flap = W.grid("flap", rows)
    W.outward(flap, Vector((0.0, 0.02, -0.02)))
    G._thicken(flap, 0.003)
    return [(body, "leather"), (flap, "leather_dark"), (W.stud((0.0, -deep * 1.2 - 0.004, -tall * 0.44), (0.0, -1.0, 0.0), 0.0075), "metal")]


def scabbard(long=0.8):
    """An empty scabbard hanging down from its mouth (the origin), its flat to -Y: leather over wood, bound
    in steel at the mouth and the tip, with two carrying rings."""
    def section(z, wide, thick):
        return [Vector((x * wide * 0.45, y * thick * 0.44, z)) for x, y in ((1, 0), (0.72, 0.62), (0.25, 1), (-0.25, 1), (-0.72, 0.62), (-1, 0), (-0.72, -0.62), (-0.25, -1), (0.25, -1), (0.72, -0.62))]
    parts = [(W.loft("sheath", [section(-0.03, 0.066, 0.026), section(-0.25, 0.063, 0.025), section(-0.5, 0.058, 0.023), section(-long * 0.86, 0.05, 0.021), section(-long * 0.98, 0.026, 0.016)], True, 50.0), "leather"),
             (W.loft("locket", [section(0.004, 0.066, 0.026), section(0.006, 0.076, 0.034), section(-0.004, 0.077, 0.035), section(-0.012, 0.072, 0.031), section(-0.075, 0.071, 0.03),
                                section(-0.083, 0.076, 0.034), section(-0.092, 0.076, 0.034), section(-0.097, 0.066, 0.026)], True, 34.0), "metal"),
             (W.loft("chape", [section(-long * 0.8, 0.053, 0.022), section(-long * 0.803, 0.06, 0.029), section(-long * 0.82, 0.059, 0.028), section(-long * 0.95, 0.043, 0.026), section(-long * 0.99, 0.026, 0.021),
                               section(-long, 0.016, 0.017), section(-long - 0.012, 0.018, 0.018), section(-long - 0.022, 0.006, 0.006)], True, 34.0), "metal")]
    for z in (-0.045, -0.25):
        parts.append((W.loft("binding", [section(z + 0.016, 0.066, 0.027), section(z + 0.014, 0.0705, 0.032), section(z - 0.014, 0.0705, 0.032), section(z - 0.016, 0.066, 0.027)], True, 34.0), "leather_dark" if z < -0.1 else "metal"))
        parts.append((W.ring("ring", (0.033, 0.0, z), 0.0125, 0.003, 10, 5, Matrix.Rotation(math.radians(90.0), 4, 'X')), "metal"))
    return parts


def last(body, side):
    """The shape of a booted leg, from the bare one: its toes together, evened out."""
    leg = _copy(body, "leg")
    G._delete_faces(leg, lambda at, normal, face: at.x < 0.004 or at.z > 0.62)
    points = [vertex.co.copy() for vertex in leg.data.vertices if vertex.co.z < 0.1]
    bm = bmesh.new()
    for point in points:
        bm.verts.new(point)
    bmesh.ops.convex_hull(bm, input=bm.verts)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context='VERTS')
    shape = solid_of([leg, P.mesh_object("foot", bm)], 0.008)
    if side < 0.0:
        # The body is the same on both sides.
        for vertex in shape.data.vertices:
            vertex.co.x = -vertex.co.x
        shape.data.flip_normals()
        shape.data.update()
    return shape


def boot(body, side, high=0.475, gap=0.009, wrinkle=0.012, seed=0.0):
    """A tall boot over one leg: the shaft and the foot in one, creased at the ankle, seamed down its sides,
    with a stitched toe cap and heel piece; and its welted sole with a heel."""
    shape = last(body, side)
    tree = tree_of(shape)
    shoe = _copy(shape, "boot")
    bpy.data.objects.remove(shape)
    G._delete_faces(shoe, lambda at, normal, face: at.z > high)

    def dress(bm, world, inverse):
        for _round in range(10):
            bmesh.ops.smooth_vert(bm, verts=bm.verts, factor=0.5, use_axis_x=True, use_axis_y=True, use_axis_z=True)
        bm.normal_update()
        for vertex in bm.verts:
            p = vertex.co
            hit, normal, _index, _distance = tree.find_nearest(p)
            shaft = smooth(0.1, 0.17, p.z)
            loose = gap + 0.004 * shaft + 0.007 * smooth(0.3, 0.44, p.z)
            around = math.atan2(p.x - side * 0.091, -(p.y - 0.07))
            # Creases slant round the ankle; the shaft sags in a few soft ones.
            deep = W.creases(Vector((p.z * 24.0 + 1.1 * math.sin(around + seed), around * 0.4, seed)), seed, 2.4) - 0.35
            sag = W.creases(Vector((p.z * 9.0 + 0.7 * math.sin(around * 1.0 + seed * 2.0), around * 0.3, seed + 5.0)), seed, 1.8) - 0.35
            loose += wrinkle * deep * smooth(0.07, 0.11, p.z) * smooth(0.24, 0.16, p.z) + 0.007 * sag * smooth(0.15, 0.22, p.z) * smooth(0.42, 0.36, p.z)
            vertex.co = hit + (vertex.normal * 0.6 + normal * 0.4).normalized() * loose
            vertex.co.z = max(vertex.co.z, 0.006)
        bmesh.ops.smooth_vert(bm, verts=bm.verts, factor=0.4, use_axis_x=True, use_axis_y=True, use_axis_z=True)
    G._edit(shoe, dress)
    for polygon in shoe.data.polygons:
        polygon.use_smooth = True
    # The sole: the foot's outline a little wider, thicker under the heel.
    outline = G._section([vertex.co for vertex in shoe.data.vertices], 0.028, 0.012)
    middle = sum(outline, Vector((0.0, 0.0))) / len(outline)
    count = 26
    ring = []
    for j in range(count):
        a = math.tau * j / count
        way = Vector((math.sin(a), -math.cos(a)))
        ring.append(middle + way * (G._section_radius(outline, middle, way) + 0.005))
    level = lambda z, grow: [Vector((middle.x + (p.x - middle.x) * grow, middle.y + (p.y - middle.y) * grow, z)) for p in ring]
    sole = W.loft("sole", [level(-0.006, 0.985), level(-0.004, 1.0), level(0.014, 1.0), level(0.018, 0.985)], True, 40.0)
    return shoe, sole


# --- Surfaces ---------------------------------------------------------------------------------------------------------------------

# Dark: the game's light is strong, and this navy is meant to look like deep ink there, not royal blue.
# Bluer than they look: his torch is warm, and in its light a truer navy goes black.
NAVY = (0.0053, 0.0093, 0.0236)
SLATE = (0.0061, 0.0116, 0.029)
RED = (0.15, 0.0085, 0.0085)
WINE = (0.05, 0.0055, 0.0065)
LINEN = (0.085, 0.07, 0.051)
# The woven band along the tunic's borders: wine red, its pattern in undyed yarn.
TRIM = ((0.006, 0.042), (0.06, 0.007, 0.008), (0.17, 0.135, 0.09))
GOLD = ((0.06, 0.032, 0.012), (0.25, 0.155, 0.055))
MUD = (0.022, 0.0165, 0.0125)
LEATHER = (0.042, 0.0235, 0.0125)


def _free(s, operation, a, b=None):
    """Arithmetic that isn't clamped to 0..1, unlike Painter.math."""
    result = s.math(operation, a, b)
    result.node.use_clamp = False
    return result


def _border(s):
    """How far a point is from its piece's border and how far along it (see mark()), in metres."""
    return _free(s, 'SUBTRACT', 1.0, W._given(s, "edge")), W._given(s, "along")


def _between(s, value, low, high, soft=0.0008):
    return s.math('MULTIPLY', s.map_range(value, low - soft, low + soft), s.map_range(value, high + soft, high - soft))


def _braid(s, near, along, low, high, pitch=0.011):
    """A braid sewn on along the border, from low to high metres in: its mask and its twisted cords."""
    inside = _between(s, near, low, high)
    lean = _free(s, 'ADD', _free(s, 'DIVIDE', along, pitch), _free(s, 'MULTIPLY', _free(s, 'ABSOLUTE', _free(s, 'SUBTRACT', near, (low + high) * 0.5)), 0.9 / pitch))
    cord = s.map_range(_free(s, 'ABSOLUTE', _free(s, 'SUBTRACT', _free(s, 'FRACT', lean), 0.5)), 0.5, 0.12)
    return inside, cord


def _stitches(s, near, along, at, length=0.007, thick=0.0011):
    """A row of stitches along the border, at metres in."""
    dash = _between(s, _free(s, 'FRACT', _free(s, 'DIVIDE', along, length)), 0.2, 0.8, 0.08)
    return s.math('MULTIPLY', _between(s, near, at - thick, at + thick, 0.0005), dash)


def _lozenges(s, across, along, wide, pitch):
    """The pattern of a woven band, wide metres to each side of its middle (across: how far from there): a
    chain of lozenges, each round a smaller one, with knots between them."""
    k = wide / 0.031
    beat = _free(s, 'MULTIPLY', _free(s, 'ABSOLUTE', _free(s, 'SUBTRACT', _free(s, 'FRACT', _free(s, 'DIVIDE', along, pitch)), 0.5)), pitch * 0.62)
    far = _free(s, 'ADD', across, beat)
    lozenge = s.math('ADD', _between(s, far, 0.0118 * k, 0.0148 * k), s.map_range(far, 0.0056 * k, 0.0044 * k))
    return s.math('ADD', lozenge, _between(s, _free(s, 'ADD', across, _free(s, 'SUBTRACT', 0.016 * k, beat)), -0.001, 0.0034 * k))


def broadcloth(name, dye, worn=None, braid=None, band=(0.004, 0.019), trim=None, mud=None, ash=0.05, weave=0.32, fade=0.45, thread=0.026):
    """Good heavy wool, well worn: a fine weave, faded on its ridges, darker in its folds. Its borders (see
    mark()) can be sewn with a tarnished braid and a row of stitches inside it, or with a woven band:
    trim, (from, to) metres in from the border and its two colors."""
    worn = worn or tuple(d * 1.9 + 0.003 for d in dye)
    s = G.Gear(name)
    threads = s.map_range(s.gray(s.scan("rough_linen", weave)), 0.3, 0.5)
    color = s.mix('MIX', s.math('MULTIPLY', s.map_range(s.noise(9.0, 8.0, 0.7), 0.46, 0.72), fade), s.rgb(dye), s.rgb(worn))
    color = s.mix('MIX', s.math('MULTIPLY', s.edges(0.012, 0.45), 0.55), color, s.rgb(worn))
    color = s.mix('MULTIPLY', 1.0, color, s.ramp(s.noise(3.2, 4.0), [(0.36, (0.7, 0.7, 0.72)), (0.6, (1.06, 1.06, 1.05))]))
    color = s.mix('MULTIPLY', 1.0, color, s.ramp(s.noise(15.0, 5.0, 0.6, 0.3, (1.0, 1.0, 0.12)), [(0.36, (0.72, 0.71, 0.7)), (0.6, (1.05, 1.05, 1.05))]))
    color = s.mix('MULTIPLY', 1.0, color, s.ramp(threads, [(0.0, (0.62, 0.62, 0.62)), (1.0, (1.12, 1.12, 1.12))]))
    height = s.math('MULTIPLY', threads, 0.25)
    rough, metallic = 0.93, 0.0
    if braid:
        near, along = _border(s)
        inside, cord = _braid(s, near, along, *band)
        seam = _stitches(s, near, along, band[1] + thread * 0.25)
        shade = s.math('MULTIPLY', _between(s, near, -0.01, band[1] + 0.004, 0.0015), 0.5)
        color = s.mix('MIX', shade, color, s.mix('MULTIPLY', 1.0, color, s.rgb((0.35, 0.35, 0.36))))
        metal = s.mix('MIX', cord, s.rgb(braid[0]), s.rgb(braid[1]))
        metal = s.mix('MULTIPLY', 1.0, metal, s.ramp(s.noise(38.0, 4.0, 0.6), [(0.36, (0.45, 0.43, 0.4)), (0.6, (1.1, 1.1, 1.1))]))
        sewn = s.math('ADD', inside, s.math('MULTIPLY', seam, 0.8))
        color = s.mix('MIX', sewn, color, metal)
        height = s.math('ADD', height, s.math('MULTIPLY', sewn, s.map_range(cord, 0.0, 1.0, 0.35, 0.75)))
        rough, metallic = s.map_range(inside, 0.0, 1.0, 0.93, 0.5), s.math('MULTIPLY', inside, 0.6)
    if trim:
        (low, high), ground, yarn = trim
        near, along = _border(s)
        half = (high - low) * 0.5
        inside = _between(s, near, low, high)
        across = _free(s, 'ABSOLUTE', _free(s, 'SUBTRACT', near, low + half))
        sewn = s.math('MULTIPLY', inside, s.math('ADD', _lozenges(s, across, along, half * 1.3, half * 2.6), _between(s, across, half * 0.8, half * 0.97)))
        nap = s.ramp(threads, [(0.0, (0.55, 0.53, 0.52)), (1.0, (1.15, 1.15, 1.15))])
        color = s.mix('MIX', inside, color, s.mix('MULTIPLY', 1.0, s.rgb(ground), nap))
        color = s.mix('MIX', s.math('MULTIPLY', sewn, 0.92), color, s.mix('MULTIPLY', 1.0, s.rgb(yarn), nap))
        color = s.mix('MIX', s.math('MULTIPLY', _between(s, near, high, high + 0.0035, 0.001), 0.6), color, s.rgb(tuple(d * 0.3 for d in dye)))
        height = s.math('ADD', height, s.math('ADD', s.math('MULTIPLY', inside, 0.3), s.math('MULTIPLY', sewn, 0.35)))
    if mud:
        color = W._muddy(s, color, *mud)
    return s.done(color, rough, metallic, height, 0.0035, grime=tuple(d * 0.35 + 0.002 for d in dye), ash=ash)


def brocade(name, dye, gold=None, wide=0.031, pitch=0.052):
    """Embroidered cloth for a stole: a chain of lozenges in gold thread down its middle, between gold edges."""
    gold = gold or GOLD
    s = G.Gear(name)
    threads = s.map_range(s.gray(s.scan("rough_linen", 0.22)), 0.3, 0.5)
    color = s.mix('MULTIPLY', 1.0, s.rgb(dye), s.ramp(threads, [(0.0, (0.6, 0.58, 0.58)), (1.0, (1.15, 1.15, 1.15))]))
    near, along = _border(s)
    inside, cord = _braid(s, near, along, 0.0025, 0.0095, 0.009)
    sewn = s.math('ADD', inside, _lozenges(s, _free(s, 'SUBTRACT', wide, near), along, wide, pitch))
    relief = s.map_range(s.noise(240.0, 3.0, 0.6, 0.0, (1.0, 1.0, 1.0)), 0.35, 0.65)
    thread = s.mix('MIX', s.math('MAXIMUM', relief, s.math('MULTIPLY', cord, inside)), s.rgb(gold[0]), s.rgb(gold[1]))
    color = s.mix('MIX', sewn, color, thread)
    height = s.math('ADD', s.math('MULTIPLY', threads, 0.2), s.math('MULTIPLY', sewn, s.map_range(relief, 0.0, 1.0, 0.4, 0.8)))
    return s.done(color, s.map_range(sewn, 0.0, 1.0, 0.9, 0.46), s.math('MULTIPLY', sewn, 0.65), height, 0.003, grime=tuple(d * 0.3 for d in dye), ash=0.03)


def enamel(name, color=(0.11, 0.0045, 0.0055)):
    """Red glass melted onto metal, cracked with age."""
    s = G.Gear(name)
    shade = s.mix('MULTIPLY', 1.0, s.rgb(color), s.ramp(s.noise(26.0, 4.0, 0.6), [(0.34, (0.6, 0.55, 0.55)), (0.66, (1.15, 1.1, 1.1))]))
    crazed = s.map_range(s.voronoi(210.0, 'DISTANCE_TO_EDGE').outputs['Distance'], 0.05, 0.01)
    shade = s.mix('MIX', s.math('MULTIPLY', crazed, 0.55), shade, s.rgb(tuple(c * 0.25 for c in color)))
    return s.done(shade, 0.2, 0.0, s.map_range(crazed, 0.0, 1.0, 1.0, 0.0), 0.0008, grime=(0.02, 0.004, 0.004), ash=0.0)


def silk(name, dye=RED, deep=0.4):
    """The sash's raw silk: a soft sheen on its folds, dark in the creases, frayed threads."""
    s = G.Gear(name)
    threads = s.map_range(s.gray(s.scan("rough_linen", 0.24)), 0.3, 0.5)
    color = s.mix('MIX', s.map_range(s.noise(7.0, 6.0, 0.65), 0.42, 0.68), s.rgb(tuple(d * 0.72 for d in dye)), s.rgb(tuple(d * 1.12 + 0.004 for d in dye)))
    color = s.mix('MULTIPLY', 1.0, color, s.ramp(threads, [(0.0, (0.66, 0.6, 0.6)), (1.0, (1.12, 1.12, 1.12))]))
    color = s.mix('MIX', s.math('MULTIPLY', s.edges(0.008, 0.5), 0.45), color, s.rgb((dye[0] * 1.55, dye[1] * 2.2 + 0.012, dye[2] * 2.2 + 0.012)))
    hollow = s.map_range(s.math('POWER', s.occlusion(0.03), 1.4), 0.15, 0.85, deep, 1.0)
    color = s.mix('MULTIPLY', 1.0, color, s.ramp(hollow, [(0.0, (0.0, 0.0, 0.0)), (1.0, (1.0, 1.0, 1.0))]))
    return s.done(color, 0.62, 0.0, threads, 0.0025, grime=(dye[0] * 0.25, dye[1] * 0.3, dye[2] * 0.3), ash=0.02)


def saddle(name, tint, tile=0.32, rough=0.55, worn=0.65, sewn=0.007, thread=(0.2, 0.17, 0.13), mud=None, ash=0.04, gap=0.0):
    """Leather: a scanned hide dyed tint, rubbed pale at the edges, its straps stitched along theirs; gap:
    how far in from its borders it's cut through, in metres."""
    s = G.Gear(name)
    skin = s.gray(s.scan("brown_leather", tile))
    color = s.mix('MULTIPLY', 1.0, s.rgb(tint), s.ramp(skin, [(0.015, (0.42, 0.4, 0.38)), (0.09, (1.25, 1.22, 1.18))]))
    color = s.mix('MULTIPLY', 1.0, color, s.ramp(s.noise(6.0, 6.0, 0.62), [(0.35, (0.55, 0.53, 0.5)), (0.63, (1.12, 1.1, 1.08))]))
    pale = tuple(min(c * 2.1 + 0.03, 1.0) for c in tint)
    color = s.mix('MIX', s.math('MULTIPLY', s.edges(0.005, 0.4), worn), color, s.rgb(pale))
    scuffs = s.math('MULTIPLY', s.map_range(s.noise(60.0, 5.0, 0.7, 0.2, (1.0, 1.0, 0.3)), 0.6, 0.72), 0.35)
    color = s.mix('MIX', scuffs, color, s.rgb(pale))
    height = s.math('MULTIPLY', skin, 1.0)
    if sewn:
        near, along = _border(s)
        row = _stitches(s, near, along, sewn, 0.0085, 0.0011)
        color = s.mix('MIX', s.math('MULTIPLY', _between(s, near, sewn - 0.002, sewn + 0.002, 0.0008), 0.55), color, s.rgb(tuple(c * 0.3 for c in tint)))
        color = s.mix('MIX', row, color, s.rgb(thread))
        height = s.math('ADD', height, s.math('MULTIPLY', row, 0.5))
    if gap:
        cutaway = s.map_range(_border(s)[0], gap + 0.0012, gap - 0.0004)
        color = s.mix('MIX', cutaway, color, s.rgb(tuple(c * 0.12 for c in tint)))
        height = s.math('SUBTRACT', s.math('ADD', height, 0.6), cutaway)
    if mud:
        color = W._muddy(s, color, *mud)
    return s.done(color, rough, 0.0, height, 0.003, grime=(0.016, 0.011, 0.008), ash=ash)


def plate(name, color=(0.15, 0.152, 0.16), bright=0.7, rust=0.25, rough=0.36, etched=False):
    """Armor steel, kept but old: hammer marks, fine scratches, a little rust in the hollows, bright worn
    edges."""
    s = G.Gear(name)
    clouds = s.noise(11.0, 5.0, 0.6)
    scratches = s.noise(140.0, 6.0, 0.7, 0.2, (1.0, 1.0, 0.22))
    metal = s.mix('MULTIPLY', 1.0, s.rgb(color), s.ramp(clouds, [(0.34, (0.6, 0.6, 0.62)), (0.66, (1.15, 1.15, 1.16))]))
    metal = s.mix('MULTIPLY', 1.0, metal, s.ramp(scratches, [(0.36, (0.72, 0.72, 0.73)), (0.64, (1.18, 1.18, 1.18))]))
    hollow = s.math('POWER', s.occlusion(0.025), 1.6)
    eaten = s.math('MULTIPLY', s.map_range(s.noise(17.0, 7.0, 0.68), 0.5, 0.64), s.map_range(hollow, 0.95, 0.45, rust * 0.5, min(rust * 2.4, 1.0)))
    metal = s.mix('MIX', eaten, metal, s.mix('MULTIPLY', 1.0, s.scan("rust_coarse_01", 0.3), s.rgb((0.45, 0.31, 0.22))))
    metal = s.mix('MIX', s.math('MULTIPLY', s.edges(0.004, 0.32), bright), metal, s.rgb((0.36, 0.36, 0.37)))
    dents = s.noise(30.0, 3.0, 0.5)
    height = s.math('ADD', s.math('MULTIPLY', dents, 0.6), s.math('MULTIPLY', scratches, 0.16))
    return s.done(metal, s.math('ADD', s.map_range(clouds, 0.3, 0.7, rough + 0.12, rough - 0.04), s.math('MULTIPLY', eaten, 0.35)),
                  s.map_range(eaten, 0.0, 1.0, 0.86, 0.15), height, 0.0022, grime=(0.014, 0.011, 0.009), ash=0.03)


def skin(name="skin"):
    """The face, the neck and the hands: the pack's painted skin, weathered."""
    s = G.Gear(name)
    painted = W._image(s, W.SHEETS["body"][0])
    color = s.mix('MULTIPLY', 1.0, painted, s.rgb((0.78, 0.72, 0.7)))
    color = s.mix('MULTIPLY', 1.0, color, s.ramp(s.noise(16.0, 6.0, 0.65), [(0.36, (0.7, 0.66, 0.64)), (0.62, (1.08, 1.04, 1.02))]))
    color = s.mix('MIX', s.math('MULTIPLY', s.map_range(s.noise(34.0, 6.0, 0.7), 0.52, 0.72), 0.3), color, s.rgb((0.12, 0.075, 0.055)))
    pores = s.math('ADD', s.math('MULTIPLY', s.noise(420.0, 3.0), 0.6), s.math('MULTIPLY', s.noise(90.0, 4.0), 0.4))
    made = s.done(color, 0.58, 0.0, pores, 0.0012, grime=(0.07, 0.035, 0.025), ash=0.0)
    W._with_normals(s, W.SHEETS["body"][1], 1.0)
    return made


def lining_cloth(name, dye):
    """The plain inside of a garment."""
    return broadcloth(name, dye, braid=None, fade=0.25)


# --- Chains -------------------------------------------------------------------------------------------------------------------------

class Rope:
    """A chain of bones a piece of cloth hangs on: its name (cloth_...), the bone it hangs from and its
    points from there to its end."""

    def __init__(self, name, parent, points):
        self.name, self.parent, self.points = name, parent, points
        self.bones = ["cloth_%s_%d" % (name, k) for k in range(len(points) - 1)]


def string(rig, ropes):
    """Adds the chains' bones to the rig."""
    P.select_only(rig)
    bpy.ops.object.mode_set(mode='EDIT')
    into = rig.matrix_world.inverted()
    for rope in ropes:
        parent = rig.data.edit_bones[rope.parent]
        for bone_name, head, tail in zip(rope.bones, rope.points, rope.points[1:]):
            bone = rig.data.edit_bones.new(bone_name)
            bone.head, bone.tail = into @ head, into @ tail
            bone.parent = parent
            bone.use_connect = False
            parent = bone
    bpy.ops.object.mode_set(mode='OBJECT')


def hang(obj, places, ropes, columns, stops, top=None, blend=0.38):
    """Weights a sheet to the chains it hangs on: each at its column (0..1 across), its joints at stops (0..1
    down); above the first joint it's held like top(position) says (or by the chains' parent)."""
    obj.vertex_groups.clear()

    def give(index, bone, share):
        if share > 0.001:
            (obj.vertex_groups.get(bone) or obj.vertex_groups.new(name=bone)).add([index], share, 'ADD')
    for vertex, (u, v) in zip(obj.data.vertices, places):
        near = 0
        while near < len(columns) - 2 and u > columns[near + 1]:
            near += 1
        if len(columns) == 1:
            across = [(ropes[0], 1.0)]
        else:
            t = min(max((u - columns[near]) / (columns[near + 1] - columns[near]), 0.0), 1.0)
            across = [(ropes[near], 1.0 - t), (ropes[near + 1], t)]
        k = 0
        while k < len(stops) - 2 and v > stops[k + 1]:
            k += 1
        f = min(max((v - stops[k]) / (stops[k + 1] - stops[k]), 0.0), 1.0)
        for rope, share in across:
            held = {k: 1.0}
            if f < blend:
                held = {k: 0.5 + 0.5 * f / blend, k - 1: 0.5 - 0.5 * f / blend}
            elif f > 1.0 - blend and k < len(rope.bones) - 1:
                held = {k: 0.5 + 0.5 * (1.0 - f) / blend, k + 1: 0.5 - 0.5 * (1.0 - f) / blend}
            if k == 0 and v <= stops[0]:
                held = {-1: 1.0}
            for joint, part in held.items():
                if joint >= 0:
                    give(vertex.index, rope.bones[joint], share * part)
                elif top:
                    for bone, piece in top(vertex.co).items():
                        give(vertex.index, bone, share * part * piece)
                else:
                    give(vertex.index, rope.parent, share * part)
    return obj


def along_sheet(laid, u, stops):
    """The points of a sheet (its rows) down one column, at stops."""
    points = []
    for v in stops:
        row, column = v * (len(laid) - 1), u * (len(laid[0]) - 1)
        i, j = min(int(row), len(laid) - 2), min(int(column), len(laid[0]) - 2)
        a = laid[i][j].lerp(laid[i][j + 1], column - j)
        b = laid[i + 1][j].lerp(laid[i + 1][j + 1], column - j)
        points.append(a.lerp(b, row - i))
    return points


def rows_of(sheet, rows, columns):
    """The rows of points of a sheet made by boss_gear.torn() without cuts or holes."""
    points = [vertex.co.copy() for vertex in sheet.data.vertices]
    return [points[i * columns:(i + 1) * columns] for i in range(rows)]


def every(laid, step, across=None):
    """Every step-th row and across-th column of a sheet, its last ones always among them."""
    pick = lambda count, by: sorted(set(range(0, count, by)) | {count - 1})
    return [[laid[i][j] for j in pick(len(laid[0]), across or step)] for i in pick(len(laid), step)]


def spots(laid):
    """Each point's place on a sheet, in the order grid() makes them."""
    rows, columns = len(laid), len(laid[0])
    return [(j / (columns - 1), i / (rows - 1)) for i in range(rows) for j in range(columns)]


def two_faced(name, laid, thick, inner_step=2, closed=False, axis=CENTER):
    """A sheet's outer face, its inner face thick behind it (coarser) and the edge between them; outer is
    away from the vertical line through axis."""
    def outward(obj, sign):
        facing = 0.0
        for polygon in obj.data.polygons:
            out = Vector((polygon.center.x - axis.x, polygon.center.y - axis.y, 0.0))
            facing += polygon.normal.dot(out) * polygon.area
        if facing * sign < 0.0:
            obj.data.flip_normals()
            obj.data.update()
        return obj
    outer = outward(W.grid(name, laid, closed=closed), 1.0)
    normals = [vertex.normal.copy() for vertex in outer.data.vertices]
    columns = len(laid[0])
    behind = [[laid[i][j] - normals[i * columns + j] * thick for j in range(columns)] for i in range(len(laid))]
    coarse = every(behind, inner_step)
    if closed:
        coarse = [row[:-1] if len(laid[0]) % inner_step == 0 else row for row in coarse]
    inner = outward(W.grid(name + "_inside", coarse, closed=closed), -1.0)
    if closed:
        border, back = laid[-1] + laid[-1][:1], behind[-1] + behind[-1][:1]
    else:
        border, back = [[row[0] for row in source] + source[-1][1:] + [row[-1] for row in source[-2::-1]] for source in (laid, behind)]
    return outer, inner, W.grid(name + "_rim", [border, back])


# --- Dressing him ----------------------------------------------------------------------------------------------------------------------

class Fitting:
    """The hero's rig with his body on it, and the garments under everything else, made once."""

    def __init__(self, rig, actions):
        rig.data.pose_position = 'POSE'
        W.relax(rig)
        self.rig, self.actions = rig, actions
        self.body = bare(rig)
        self.ropes = {}
        self.rest = W.Pose(rig)
        self.pose = W.Pose(rig, actions["Idle_Loop"], 0.0)
        self.solid = W.dummy([self.pose.shape(self.body)], 0.012)
        self.bodice = bodice(self.body, self.pose, self.solid, self.rest)
        self.trousers = trousers(self.body, self.pose, self.solid, self.rest)
        bpy.data.objects.remove(self.solid)
        points = [vertex.co.copy() for obj in (self.bodice, self.trousers) for vertex in obj.data.vertices if abs(vertex.co.x) < 0.3 and vertex.co.z < 1.1]
        self.reach_points = points
        self.reach = outlines(points, WAIST, HEM, 52)
        self.waist = [vertex.co.copy() for vertex in self.bodice.data.vertices if abs(vertex.co.x) < 0.25 and vertex.co.z < 1.2]
        cuffs = []
        for side in (1.0, -1.0):
            # Where the boots' folded tops will be.
            axis = lambda z: Vector((side * 0.091, table(z, [(0.3, 0.07), (0.54, 0.045)]), z))
            cuffs.append(W.loft("cuff", [[axis(z) + Vector((math.sin(math.tau * j / 20), -math.cos(math.tau * j / 20), 0.0)) * r for j in range(20)] for z, r in ((0.3, 0.07), (0.36, 0.088), (0.49, 0.09), (0.53, 0.075))]))
        self.legs_solid = W.dummy([_copy(self.trousers, "a"), _copy(self.bodice, "b"), *cuffs], 0.014)
        self.legs_solid.name = "legs_solid"
        # The rope each panel hangs on, and what the panels are.
        self.panels = {}
        for part, corners in PANELS.items():
            for side, end in ((1, "l"), (-1, "r")):
                self.panels[part + "_" + end] = self.fallen_panel(part + "_" + end, side, corners, HEM, seed=1.0 + side + (3.0 if part == "back" else 0.0))

    COLUMNS, STOPS = (0.12, 0.5, 0.88), (0.045, 0.28, 0.52, 0.76, 1.0)

    def fallen_panel(self, name, side, corners, bottom, seed, rows=52, columns=28, **shape):
        reach = self.reach if bottom == HEM else outlines(self.reach_points, WAIST, bottom, rows)
        shape.setdefault("hem", tails(name.split("_")[0]))
        laid = panel(name, side, reach, corners, bottom=bottom, rows=rows, columns=columns, seed=seed, **shape)
        sheet, places = W.torn(name, laid)
        W.drape(sheet, lambda index: places[index][1] < 0.04, [self.legs_solid], 44, weight=0.45, stiff=20.0, bend=3.0, gap=0.008)
        fallen = rows_of(sheet, rows + 1, columns + 1)
        bpy.data.objects.remove(sheet)
        return fallen

    def string(self):
        """Hangs the chains on the rig: the tunic's panels, the sash's ends, the scabbard, the cape."""
        for name, laid in self.panels.items():
            self.ropes[name] = [Rope("%s_%s" % (name, "abc"[k]), "pelvis", along_sheet(laid, u, self.STOPS)) for k, u in enumerate(self.COLUMNS)]
        string(self.rig, [rope for ropes in self.ropes.values() for rope in ropes])
        self.rest = W.Pose(self.rig)
        self.pose = W.Pose(self.rig, self.actions["Idle_Loop"], 0.0)


def _hips(p):
    """What holds the tunic's skirt at the waist."""
    up = smooth(1.0, 1.1, p.z)
    return {"pelvis": 1.0 - 0.6 * up, "spine_01": 0.6 * up}


def borders(obj):
    """The open borders of a mesh, each as a closed row of points, the longest first."""
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    left, rows = {edge for edge in bm.edges if edge.is_boundary}, []
    while left:
        edge = left.pop()
        row = [edge.verts[0], edge.verts[1]]
        while True:
            step = next((other for other in row[-1].link_edges if other in left), None)
            if step is None:
                break
            left.remove(step)
            row.append(step.other_vert(row[-1]))
        rows.append([vertex.co.copy() for vertex in row])
    bm.free()
    return sorted(rows, key=lambda row: -sum((b - a).length for a, b in zip(row, row[1:])))


def round_neck(f, lift=0.0, columns=48):
    """The edge of the opening the neck comes out of, evened out: points round it from the front."""
    rim = next(row for row in borders(f.bodice) if min(p.z for p in row) > 1.4 and max(abs(p.x) for p in row) < 0.2)
    points = []
    for j in range(columns):
        a = math.tau * j / columns
        way = Vector((math.sin(a), -math.cos(a)))
        points.append(max(rim, key=lambda p: Vector((p.x, p.y - 0.026)).normalized().dot(way)).copy())
    for _round in range(5):
        points = [(points[j - 1] + points[j] * 2.0 + points[(j + 1) % columns]) * 0.25 for j in range(columns)]
    return [p + Vector((0.0, 0.0, lift)) for p in points]


def linen_collar(f, d):
    """The shirt under it: a soft rim of linen inside the opening at the neck."""
    around = round_neck(f)
    around.append(around[0].copy())
    middle = Vector((0.0, 0.026, 0.0))
    rows = []
    for inward, up in ((-0.004, -0.007), (0.0045, -0.001), (0.0105, 0.0055), (0.0155, 0.0065), (0.019, 0.001)):
        row = []
        for j, p in enumerate(around):
            way = Vector((middle.x - p.x, middle.y - p.y, 0.0)).normalized()
            row.append(p + way * inward + Vector((0.0, 0.0, up + 0.0012 * math.sin(j % (len(around) - 1) * 2.3))))
        rows.append(row)
    linen = broadcloth("collar_linen", LINEN, worn=(0.125, 0.105, 0.08), fade=0.35, weave=0.26, ash=0.02)
    outer, inner, rim = two_faced("collar", rows, 0.0025, 1, axis=middle)
    for obj in (outer, inner, rim):
        G._weights_from(obj, f.bodice)
        d.add(obj, None, linen)


def coat_piece(f, name="Coat", dye=NAVY):
    """The tunic above the sash, over a linen shirt: a round neck and a short slit under it, both edged with
    the woven band its hem has, and a bronze brooch that closes it."""
    d = Piece(name, f.rig, 2048)
    d.add(tucked(_copy(f.bodice, "bodice_light")), None, broadcloth("tunic", dye), light=5200, round=1)
    linen_collar(f, d)
    tree = tree_of(f.bodice)
    low, high = TRIM[0]
    narrow = broadcloth("tunic_band", TRIM[1], trim=((0.001, 0.025), TRIM[1], TRIM[2]))
    band, _path = ribbon("neck_band", tree, round_neck(f), 0.026, 0.0035, 0.0012, across=6, closed=True, rounds=4)
    # Its pattern runs across the whole band, from its outer edge.
    points = [vertex.co.copy() for vertex in band.data.vertices]
    row = 9
    edge = [(k % row - 1) / (row - 3) * 0.026 if 0 < k % row < row - 1 else 0.0 for k in range(len(points))]
    far, along = 0.0, []
    for i in range(len(points) // row):
        far += (points[i * row + row // 2] - points[max(i - 1, 0) * row + row // 2]).length
        along += [far] * row
    mark(band, edge, along)
    G._weights_from(band, f.bodice)
    d.add(band, None, narrow, round=1)
    top = round_neck(f)[0].z - 0.006
    line = [tree.ray_cast(Vector((0.0, -0.5, z)), Vector((0.0, 1.0, 0.0)))[0] for z in [top - 0.0125 * k for k in range(12)]]
    line = [p for p in line if p]
    for side in (1, -1):
        beside = [p + Vector((side * 0.0135, 0.0, 0.0)) for p in line]
        strip, _path = ribbon("slit_band", tree, beside, 0.024, 0.0035, 0.0012, across=4)
        count = len(strip.data.vertices) // 7
        far, along = 0.0, []
        for i in range(count):
            far += 0.0125 if i else 0.0
            along += [far] * 7
        mark(strip, [(k % 7 - 1) / 4 * 0.024 if 0 < k % 7 < 6 else 0.0 for k in range(count * 7)], along)
        G._weights_from(strip, f.bodice)
        d.add(strip, None, narrow, round=1)
    bronze = plate("brooch", (0.17, 0.098, 0.036), bright=0.8, rust=0.08, rough=0.34)
    at, normal = tree.find_nearest(line[3])[:2]
    turn = normal.to_track_quat('Z', 'Y').to_matrix().to_4x4()
    seat = at + normal * 0.0075
    for obj in (W.ring("brooch", (0.0, 0.0, 0.0), 0.0135, 0.0026, 20, 6, Matrix.Translation(seat) @ turn),
                W.tube("pin", [seat + turn @ Vector((-0.021, 0.006, 0.0015)), seat + turn @ Vector((0.0, 0.0, 0.004)), seat + turn @ Vector((0.021, -0.006, 0.0015))], [0.0012, 0.0017, 0.0009], 5)):
        G._weights_from(obj, f.bodice)
        d.add(obj, None, bronze)
    return d


def skirts_piece(f, name="Skirts", dye=NAVY, inside=(0.024, 0.02, 0.022), panels=None, size=2048, band=None, braid=None, trim=TRIM, borders_=("hem",), mud=(0.36, 0.58, MUD), stops=None):
    """The tunic below the waist: four panels on their chains, lined, with a woven band along the hem."""
    d = Piece(name, f.rig, size, reach=0.012)
    wool = broadcloth(name.lower() + "_wool", dye, band=band, braid=braid, trim=trim, mud=mud)
    lining = lining_cloth(name.lower() + "_lining", inside)
    for key, laid in (panels or f.panels).items():
        ropes = f.ropes[key]
        fine = W.grid(key + "_fine", laid)
        light = every(laid, 3, 2)
        outer, inner, rim = two_faced(key, light, 0.007, 1)
        fine_outer, fine_inner, fine_rim = two_faced(key + "_f", laid, 0.007, 1)
        bpy.data.objects.remove(fine)
        wide = sum((b - a).length for a, b in zip(laid[-1], laid[-1][1:]))
        long = sum((b[0] - a[0]).length for a, b in zip(laid, laid[1:]))
        marked(fine_outer, spots(laid), wide, long, borders_)
        mark(fine_rim, [0.0] * len(fine_rim.data.vertices), [0.0] * len(fine_rim.data.vertices))
        for obj, places, surface, dense in ((outer, spots(light), wool, fine_outer), (inner, spots(light), lining, fine_inner), (rim, None, wool, fine_rim)):
            if places is None:
                G._weights_from(obj, outer)
            else:
                hang(obj, places, ropes, f.COLUMNS, stops or f.STOPS, _hips)
            d.add(obj, None, surface, fine=dense)
    return d


KNOT_ANGLE = math.radians(56.0)


def make_sash(f):
    """The sash over the tunic: two windings, the knot at the left hip and its two hanging ends, whose chains
    it adds to the fitting's ropes."""
    windings = [winding("wind_a", f.waist, 1.09, 0.076, 0.012, 0.6, lift=0.004, seed=1.0), winding("wind_b", f.waist, 1.062, 0.072, 0.015, 2.6, lift=0.009, seed=5.0)]
    wound = tree_of(*windings)
    out = Vector((math.sin(KNOT_ANGLE), -math.cos(KNOT_ANGLE), 0.0))
    at = wound.ray_cast(Vector((out.x, CENTER.y + out.y, 1.07)), -out)[0]
    tie = knot(at, out)
    sheets = [W.grid("sheet", laid) for laid in f.panels.values()]
    skirt = tree_of(*sheets, *windings)
    for sheet in sheets:
        bpy.data.objects.remove(sheet)

    def over(angle, z):
        way = Vector((math.sin(angle), -math.cos(angle), 0.0))
        hit = skirt.ray_cast(Vector((CENTER.x, CENTER.y, z)) + way * 0.9, -way)[0]
        return math.hypot(hit.x - CENTER.x, hit.y - CENTER.y) if hit else 0.0
    f.tails = []
    for k, (long, lean, wide, seed) in enumerate(((0.58, 0.035, 0.115, 0.4), (0.47, -0.05, 0.105, 2.2))):
        sheet, _places = sash_tail("tail", at + out * 0.004 + Vector((0.0, 0.0, -0.028)), out, over, long, lean, wide=wide, seed=seed, columns=16, rows=44, lift=0.014 + 0.008 * k)
        laid = rows_of(sheet, 45, 17)
        bpy.data.objects.remove(sheet)
        f.tails.append((laid, long, wide))
        f.ropes["sash_%d" % k] = [Rope("sash_%s" % "ab"[k], "pelvis", along_sheet(laid, 0.5, SASH_STOPS))]
    f.sash = (windings, tie)
    f.wound = wound


SASH_STOPS = (0.03, 0.24, 0.48, 0.74, 1.0)


def sash_piece(f, name="Sash"):
    """The red sash with its knot and ends, and the belt slung over it with its buckle and pouches."""
    d = Piece(name, f.rig, 1024)
    red = silk("sash")
    windings, tie = f.sash
    for obj in windings:
        cloth = _copy(obj, "wind")
        G._weights_from(cloth, f.bodice)
        d.add(cloth, None, red, light=560, round=1, split=True)
    G._weights_from(tie, f.bodice)
    d.add(tie, None, red, light=420, round=1)
    end = silk("sash_end")
    for k, (laid, long, wide) in enumerate(f.tails):
        fine = W.grid("tail_fine", laid)
        light = W.grid("tail", every(laid, 2))
        hang(light, spots(every(laid, 2)), f.ropes["sash_%d" % k], (0.5,), SASH_STOPS, _hips)
        d.add(light, None, end, fine=fine)
        # Its fringe: threads hanging from the end.
        last_row, before = laid[-1], laid[-2]
        threads = []
        for j in range(len(last_row) - 1):
            for s in (0.2, 0.7):
                top = last_row[j].lerp(last_row[j + 1], s)
                down = (last_row[j] - before[j]).normalized()
                sway = Vector((0.004 * math.sin(j * 2.1 + s * 5.0), 0.004 * math.cos(j * 1.7 + s), 0.0))
                threads.append(W.tube("thread", [top - down * 0.004, top + down * 0.02 + sway * 0.4, top + down * (0.036 + 0.006 * math.sin(j * 3.7 + s * 9.0)) + sway], [0.0024, 0.002, 0.0009], 3, caps=False))
        d.add(P.join(threads, "fringe"), f.ropes["sash_%d" % k][0].bones[-1], end)
    # The belt.
    points = around_body(tree_of(*windings, f.bodice), 1.052, 72, 0.012, 2.2)
    belt_tree = tree_of(*windings, f.bodice)
    strap, path = ribbon("belt", belt_tree, points, 0.033, 0.0045, 0.002, across=4, closed=True, rounds=10, stiff=0.3)
    G._weights_from(strap, f.bodice)
    dark, metal = saddle("belt", (0.062, 0.034, 0.019), sewn=0.0045), plate("buckle", (0.2, 0.198, 0.2), rust=0.2)
    d.add(strap, None, dark, split=True)
    f.belt = path
    by_angle = lambda degrees: path[int(round(degrees / 360.0 * 72)) % 72]
    at, normal = by_angle(-10.0)
    buckle = placed(W.buckle((0.0, 0.0, 0.0), 0.046, 0.05), at + normal * 0.0085, normal)
    d.add(buckle, "pelvis", metal, light=150)
    # The belt's end, tucked under itself and hanging.
    at, normal = by_angle(-22.0)
    hanging = [at + normal * (0.009 + 0.004 * t) + Vector((-0.006 * t, 0.0, -0.13 * t)) for t in (0.0, 0.1, 0.25, 0.5, 0.75, 1.0)]
    ahead = normal.cross(Vector((0.0, 0.0, 1.0))).normalized()
    d.add(W.loft("belt_end", [[p + ahead * w * x + normal * y for x, y in ((-1, 0.0), (1, 0.0), (1, 0.004), (-1, 0.004))] for p, w in zip(hanging, (0.0155, 0.0155, 0.0155, 0.0155, 0.0155, 0.006))], True, 40.0), "pelvis", dark)
    kinds = {"leather": saddle("purse", (0.1, 0.055, 0.029), sewn=0), "leather_dark": dark, "metal": metal}
    for degrees, size in ((-58.0, 1.0), (-84.0, 0.8)):
        at, normal = by_angle(degrees)
        out = Vector((normal.x, normal.y, 0.0)).normalized()
        for obj, kind in purse(0.082 * size, 0.098 * size, 0.04 * size):
            placed(obj, at + out * 0.006 + Vector((0.0, 0.0, -0.026)), out)
            d.add(obj, _hips, kinds[kind], light={"leather": 60, "leather_dark": 50, "metal": None}[kind])
        for x in (-0.024, 0.024):
            aside = out.cross(Vector((0.0, 0.0, 1.0))).normalized()
            loop = [at + aside * x * size + out * o + Vector((0.0, 0.0, z)) for o, z in ((0.0105, -0.036), (0.0115, 0.0), (0.0095, 0.02), (0.0, 0.024))]
            d.add(W.loft("loop", [[p + aside * w + out * y for w, y in ((-0.006, 0.0), (0.006, 0.0), (0.006, 0.003), (-0.006, 0.003))] for p in loop], True, 50.0), _hips, dark)
    return d


def pauldron(d, side, steel, rim, leather, radius=0.113, lift=0.008, ridge=True):
    """A shoulder guard: a domed cap with a ridge over its crown, two lames under it down the arm, each with
    a rolled edge and riveted at its ends to the leather they're mounted on."""
    end = "l" if side > 0 else "r"
    joint = d.at("upperarm_" + end)
    wide = 24
    d.part = "Shoulders"

    def arch(rows, spread, share, surface, fine_edge=True, thick=0.0):
        weights = {"clavicle_" + end: 1.0 - share, "upperarm_" + end: share}
        laid = []
        for x, r, raise_, cusp in rows:
            row = []
            for j in range(wide + 1):
                angle = math.radians(-spread + 2.0 * spread * j / wide)
                crown = math.exp(-(angle / 0.16) ** 2)
                bulge = r + raise_ * crown
                out = x + cusp * math.exp(-(angle / 0.42) ** 2)
                row.append(joint + Vector((side * out, math.sin(angle) * bulge * 0.98, math.cos(angle) * bulge + lift)))
            laid.append(row)
        made = W.grid("plate", laid)
        G._face_out(made, joint + Vector((side * (rows[0][0] + rows[-1][0]) * 0.5, 0.0, -0.05)))
        border = laid[-1]
        mark_from(made, border, [row[0] for row in laid], [row[-1] for row in laid])
        d.add(made, lambda p: weights, surface)
        if fine_edge:
            d.add(W.tube("rolled", border, 0.0042, 5), lambda p: weights, rim)
            for j in (2, wide - 2):
                at = laid[len(laid) // 2][j]
                d.add(W.stud(at + (at - joint).normalized() * 0.0015, at - joint, 0.006), lambda p: weights, rim)
        return laid
    high = 0.0055 if ridge else 0.0
    # The cap closes in toward the neck.
    cap = [(-0.075 + 0.112 * t, radius * math.sin(math.radians(36.0 + 54.0 * t)) ** 0.85 + 0.005 * smooth(0.8, 1.0, t), high * smooth(0.0, 0.3, t), 0.008 * t) for t in [k / 8 for k in range(9)]]
    inner = arch(cap, 88.0, 0.42, steel)
    d.add(W.tube("rolled", inner[0], 0.0036, 5), lambda p: {"clavicle_" + end: 0.58, "upperarm_" + end: 0.42}, rim)
    for step, r, spread, share in ((0.0, radius - 0.005, 84.0, 0.66), (0.032, radius - 0.01, 80.0, 0.86)):
        arch([(step + 0.066 * t, r + 0.003 * math.sin(math.pi * t), high * 0.8, 0.009) for t in (0.0, 0.25, 0.5, 0.78, 1.0)], spread, share, steel)
    arch([(0.03 + 0.085 * t, radius - 0.019 - 0.004 * t, 0.0, 0.0) for t in (0.0, 0.3, 0.6, 0.85, 1.0)], 86.0, 0.95, leather, False)
    d.part = None


def bracers_piece(f, name="Bracers"):
    """Leather bracers laced over the sleeves, splinted with steel along the back of the arm."""
    d = Piece(name, f.rig, 1024)
    leather, metal = saddle("bracer", (0.09, 0.048, 0.026)), plate("splint", (0.17, 0.172, 0.18))
    dark = saddle("bracer_strap", (0.042, 0.025, 0.016), sewn=0)
    tree = tree_of(f.bodice)
    for side, end in ((1, "l"), (-1, "r")):
        axis = Vector((0.0, 0.0695, 1.4545))
        start, stop, sides, steps = 0.492, 0.668, 32, 16
        radii = [[G._outer_radius(tree, Vector((side * (start + (stop - start) * i / steps), axis.y, axis.z)), Vector((0.0, math.sin(math.tau * j / sides), math.cos(math.tau * j / sides))), 0.2) or 0.04
                  for j in range(sides)] for i in range(steps + 1)]
        # Stiff leather: it spans the sleeve's folds.
        round_ = [[max(radii[min(max(i + di, 0), steps)][(j + dj) % sides] for di in (-1, 0, 1) for dj in (-2, -1, 0, 1, 2)) for j in range(sides)] for i in range(steps + 1)]
        mean = [sum(row) / sides for row in round_]
        laid, edge, along = [], [], []
        for i in range(steps + 1):
            t = i / steps
            flare = 0.007 * smooth(0.18, 0.0, t) + 0.003 * smooth(0.9, 1.0, t)
            laid.append([Vector((side * (start + (stop - start) * t + 0.01 * math.cos(math.tau * j / sides) * (1.0 - t)), axis.y + math.sin(math.tau * j / sides) * r, axis.z + math.cos(math.tau * j / sides) * r))
                         for j in range(sides) for r in [round_[i][j] * 0.35 + mean[i] * 0.65 + 0.0035 + flare]])
        outer = W.grid("bracer", laid, closed=True)
        W.outward(outer, Vector((side * 0.58, axis.y, axis.z)))
        long = stop - start
        mark(outer, [min(i / steps, 1.0 - i / steps) * long for i in range(steps + 1) for _j in range(sides)], [j / sides * 0.28 for _i in range(steps + 1) for j in range(sides)])
        G._thicken(outer, 0.0035)
        d.add(outer, "lowerarm_" + end, leather, light=620)
        worn = tree_of(outer)

        def on(x, a, lift):
            way = Vector((0.0, math.sin(a), math.cos(a)))
            at = Vector((side * x, axis.y, axis.z))
            return at + way * ((G._outer_radius(worn, at, way, 0.2) or 0.045) + lift), way
        for a in (-0.85, -0.42, 0.0, 0.42):
            rows = []
            for x in (0.515, 0.519, 0.56, 0.6, 0.641, 0.645):
                half = 0.0062 if x in (0.515, 0.645) else 0.0078
                ring = []
                for w, up in ((-1.0, -0.001), (-0.75, 0.0032), (0.75, 0.0032), (1.0, -0.001)):
                    at, way = on(x, a + w * half / 0.045, up)
                    ring.append(at)
                rows.append(ring)
            d.add(W.loft("splint", rows, True, 40.0), "lowerarm_" + end, metal, light=26)
        for x in (0.532, 0.582, 0.63):
            spots_, normals = zip(*[on(x, math.tau * k / 28, 0.0036 if abs((math.tau * k / 28 + math.pi) % math.tau - math.pi + 0.2) < 1.1 else 0.0008) for k in range(28)])
            rows = [[p + n * h + Vector((side * w, 0.0, 0.0)) for p, n in zip(spots_, normals)] for w, h in ((-0.0085, -0.001), (-0.0075, 0.0025), (0.0075, 0.0025), (0.0085, -0.001))]
            band = W.outward(W.grid("band", rows, closed=True), Vector((side * x, axis.y, axis.z)))
            d.add(band, "lowerarm_" + end, dark, light=120)
            at, way = on(x, -1.35, 0.005)
            d.add(placed(W.buckle((0.0, 0.0, 0.0), 0.02, 0.024), at, way, (1.0, 0.0, 0.0)), "lowerarm_" + end, metal, light=70)
            for a in (-0.85, 0.42):
                at, way = on(x, a, 0.0062)
                d.add(W.stud(at, way, 0.0042), "lowerarm_" + end, metal)
    return d


def boots_piece(f, name="Boots", tint=LEATHER, high=0.475):
    """Tall leather boots, their tops folded down into cuffs, strapped at the ankle and the calf."""
    d = Piece(name, f.rig, 2048)
    leather, dark = saddle("boot", tint, sewn=0, mud=(-0.03, 0.1, MUD), rough=0.55), saddle("boot_strap", (0.026, 0.016, 0.01), mud=(-0.03, 0.1, MUD))
    cuff_leather, metal = saddle("cuff", tuple(c * 1.25 for c in tint), sewn=0.008), plate("boot_buckle", (0.2, 0.198, 0.195), rust=0.3)
    sole_leather = saddle("sole", (0.016, 0.011, 0.008), sewn=0, mud=(0.0, 0.06, MUD))
    for side in (1, -1):
        shoe, sole = boot(f.body, side, high, seed=3.0 + side)
        G._weights_from(shoe, f.body)
        G._weights_from(sole, f.body)
        tree = tree_of(shoe)
        d.add(shoe, None, leather, light=1150, round=1)
        d.add(sole, None, sole_leather)
        leg_axis = lambda z: Vector((side * 0.091, table(z, [(0.086, 0.082), (0.3, 0.07), (0.54, 0.045)]), z))

        def ring(z, lift, tilt=0.0, count=32):
            points = []
            for j in range(count):
                a = math.tau * j / count
                way = Vector((math.sin(a), -math.cos(a), 0.0))
                at = leg_axis(z + tilt * math.cos(a))
                hit = tree.ray_cast(at + way * 0.25, -way, 0.25)[0]
                points.append((hit or at + way * 0.05) + way * lift)
            return points
        rows = []
        for z, at, lift in ((high - 0.03, high - 0.018, 0.002), (high + 0.004, high - 0.018, 0.0035), (high + 0.012, high - 0.018, 0.009), (high + 0.006, high - 0.02, 0.0155), (high - 0.02, high - 0.03, 0.0175),
                            (high - 0.05, high - 0.05, 0.0165), (high - 0.078, high - 0.07, 0.0185)):
            row = ring(at, lift)
            for j, p in enumerate(row):
                a = math.tau * j / len(row)
                p.z = z + (0.012 * math.cos(a * 2.0 + 0.6) + 0.006 * math.sin(a * 5.0 + side)) * smooth(high, high - 0.08, z)
            rows.append(row)
        cuff = W.outward(W.grid("cuff", rows, closed=True), Vector((side * 0.091, 0.06, high - 0.03)))
        mark(cuff, [max((row[0].z - rows[-1][0].z) if i > 2 else 0.2, 0.0) for i, row in enumerate(rows) for _p in row], [j * 0.0105 for row in rows for j in range(len(row))])
        G._weights_from(cuff, f.body)
        d.add(cuff, None, cuff_leather, light=380, round=1)
        end = "l" if side > 0 else "r"
        for z, wide, tilt, bone in ((0.325, 0.024, 0.006, "calf_"), (0.215, 0.022, -0.006, "calf_"), (0.112, 0.024, -0.016, None)):
            strap, path = ribbon("strap", tree, ring(z, 0.0, tilt), wide, 0.004, 0.0015, across=4, closed=True, rounds=8, stiff=0.3)
            G._weights_from(strap, f.body)
            d.add(strap, bone + end if bone else None, dark, light=240)
            k = 10 if side > 0 else 22
            at, normal = path[k]
            ahead = (path[k + 1][0] - path[k - 1][0]).normalized()
            buckle = placed(W.buckle((0.0, 0.0, 0.0), 0.024, 0.03), at + normal * 0.0045, normal, normal.cross(ahead))
            G._weights_from(buckle, f.body)
            d.add(buckle, bone + end if bone else None, metal, light=90)
    return d


def scabbard_piece(f, name="Scabbard"):
    """The sword's empty scabbard at the left hip, on a bone of its own."""
    d = Piece(name, f.rig, 512)
    kinds = {"leather": saddle("scabbard", (0.05, 0.03, 0.02), sewn=0), "leather_dark": saddle("scabbard_dark", (0.03, 0.019, 0.013), sewn=0), "metal": plate("locket", (0.2, 0.198, 0.195))}
    for obj, kind in scabbard(0.8):
        W.move(obj, f.scabbard_place)
        d.add(obj, f.ropes["scabbard"][0].bones[0], kinds[kind])
    # The slings it hangs by.
    for z, degrees in ((-0.045, 74.0), (-0.25, 118.0)):
        ring = f.scabbard_place @ Vector((0.036, 0.0, z + 0.01))
        at, normal = f.belt[int(round(degrees / 360.0 * 72)) % 72]
        path = [at + normal * 0.007, at.lerp(ring, 0.5) + normal * 0.014, ring]
        points = W.spline(path, 4)
        aside = Vector((normal.y, -normal.x, 0.0))
        sling = W.loft("sling", [[p + aside * w + normal * y for w, y in ((-0.008, 0.0), (0.008, 0.0), (0.008, 0.003), (-0.008, 0.003))] for p in points], True, 50.0)
        bone = f.ropes["scabbard"][0].bones[0]
        far = (ring - at).length
        d.add(sling, lambda p, at=at, far=far, bone=bone: {bone: smooth(0.1, 0.9, (p - at).length / far), "pelvis": 1.0 - smooth(0.1, 0.9, (p - at).length / far)}, kinds["leather_dark"])
    return d


def hang_scabbard(f):
    """Where the scabbard hangs, and its bone."""
    down = Vector((0.09, 0.4, -0.91)).normalized()
    out = Vector((1.0, 0.05, 0.05)).normalized()
    y = -(out - down * out.dot(down)).normalized()
    z = -down
    x = y.cross(z)
    f.scabbard_place = Matrix.Translation(Vector((0.213, -0.035, 1.0))) @ Matrix((x, y, z)).transposed().to_4x4()
    f.ropes["scabbard"] = [Rope("scabbard", "pelvis", [f.scabbard_place @ Vector((0.0, 0.0, 0.01)), f.scabbard_place @ Vector((0.0, 0.0, -0.8))])]


def head_piece(f, name="Head"):
    """His face and neck, and his hands in fingerless leather gloves."""
    d = Piece(name, f.rig, 1024)
    flesh = _copy(f.body, "flesh")
    # The neck goes on down into his collar, without the shoulders.
    G._delete_faces(flesh, lambda at, normal, face: not (abs(at.x) > 0.62 or (abs(at.x) < 0.12 and (at.z > 1.535 or at.z > 1.445 and math.hypot(at.x, at.y - 0.026) < 0.084))))
    names = {group.index: group.name for group in flesh.vertex_groups}
    heads = {bone.name: f.rig.matrix_world @ bone.head_local for bone in f.rig.data.bones}
    tails = {bone.name: f.rig.matrix_world @ bone.tail_local for bone in f.rig.data.bones}
    covered = []
    for vertex in flesh.data.vertices:
        if vertex.co.z > 1.49 and abs(vertex.co.x) < 0.3:
            covered.append(-1.0)
            continue
        best = max(vertex.groups, key=lambda entry: entry.weight, default=None)
        bone = names[best.group] if best else "hand_l"
        line = glove_line(bone)
        if line in (0.0, 1.0):
            covered.append(0.03 if line else -0.03)
            continue
        way = tails[bone] - heads[bone]
        covered.append((line - (vertex.co - heads[bone]).dot(way) / way.length_squared) * way.length)
    glove = _copy(flesh, "glove")
    kept = lambda face: sum(covered[vertex.index] for vertex in face.verts) / len(face.verts) > 0.0
    G._delete_faces(flesh, lambda at, normal, face: kept(face))
    normals = [vertex.normal.copy() for vertex in glove.data.vertices]
    mark(glove, [max(c, 0.0) for c in covered], [vertex.co.y + vertex.co.z for vertex in glove.data.vertices])
    for vertex, normal, cover in zip(glove.data.vertices, normals, covered):
        vertex.co += normal * (0.0028 if cover > 0.0 else 0.0012)
    G._delete_faces(glove, lambda at, normal, face: not kept(face))
    d.add(flesh, None, skin(), light=3600)
    d.add(glove, None, saddle("glove", (0.07, 0.04, 0.024), sewn=0.004, rough=0.6), light=1100)
    return d


def trousers_piece(f, name="Trousers", low=0.43, high=1.04):
    """The dark trousers down to the boots."""
    d = Piece(name, f.rig, 1024)
    cloth = _copy(f.trousers, "trousers_light")
    G._delete_faces(cloth, lambda at, normal, face: at.z < low or at.z > high)
    d.add(cloth, None, broadcloth("trousers", (0.017, 0.0165, 0.02), braid=None, mud=(0.3, 0.56, MUD)), light=2400, round=1)
    return d


def mark_from(obj, *borders):
    """Marks a mesh (see mark()) by how far each point is from the nearest of some borders, each a row of
    points along it."""
    segments = []
    for border in borders:
        far = 0.0
        for a, b in zip(border, border[1:]):
            segments.append((a, b - a, max((b - a).length_squared, 1e-12), far))
            far += (b - a).length
    starts = numpy.array([s[0][:] for s in segments])
    ways = numpy.array([s[1][:] for s in segments])
    squares = numpy.array([s[2] for s in segments])
    fars = numpy.array([s[3] for s in segments])
    points = numpy.array([vertex.co[:] for vertex in obj.data.vertices])
    edge, along = [], []
    for point in points:
        t = numpy.clip(((point - starts) * ways).sum(1) / squares, 0.0, 1.0)
        distances = numpy.linalg.norm(point - (starts + ways * t[:, None]), axis=1)
        near = int(distances.argmin())
        edge.append(float(distances[near]))
        along.append(float(fars[near] + t[near] * math.sqrt(squares[near])))
    return mark(obj, edge, along)


def glove_line(name):
    """How much of a hand bone's skin a fingerless glove covers."""
    return 1.0 if name.startswith(("hand_", "lowerarm_")) or name.startswith("thumb_01") else 0.62 if "_01_" in name else 0.0


def tails(part):
    """How far a panel's hem is off the tunic's length across it: nearly level, a little worn."""
    seed = 1.3 if part == "front" else 4.1
    return lambda u: 0.009 * math.sin(u * 5.0 + seed) + 0.012 * noise.noise(Vector((u * 8.0, seed, 0.0)))


def tucked(sleeves, start=0.478, stop=0.668, share=0.86):
    """Draws the sleeves in where whatever he wears on his arms covers them, so they don't show through."""
    axis = Vector((0.0, 0.0695, 1.4545))
    rings = {}
    for vertex in sleeves.data.vertices:
        if abs(vertex.co.x) > start - 0.02:
            rings.setdefault((vertex.co.x > 0.0, int(abs(vertex.co.x) / 0.01)), []).append(math.hypot(vertex.co.y - axis.y, vertex.co.z - axis.z))
    mean = {key: sum(values) / len(values) for key, values in rings.items()}
    for vertex in sleeves.data.vertices:
        x = abs(vertex.co.x)
        inside = smooth(start - 0.004, start + 0.012, x) * smooth(stop + 0.004, stop - 0.01, x)
        if inside > 0.0:
            r = math.hypot(vertex.co.y - axis.y, vertex.co.z - axis.z)
            most = mean[(vertex.co.x > 0.0, int(x / 0.01))] * share
            if r > most:
                grow = 1.0 + (most / r - 1.0) * inside
                vertex.co.y, vertex.co.z = axis.y + (vertex.co.y - axis.y) * grow, axis.z + (vertex.co.z - axis.z) * grow
    return sleeves


def _hem_of(obj):
    """The longest open border of a mesh, as a closed row of points."""
    return borders(obj)[0]


def solid_of(objects, voxel):
    """Closed parts melted into one body (they're used up), each turned right side out first."""
    for obj in objects:
        bm = bmesh.new()
        bm.from_mesh(obj.data)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0002)
        bmesh.ops.holes_fill(bm, edges=[edge for edge in bm.edges if edge.is_boundary], sides=0)
        bmesh.ops.triangulate(bm, faces=bm.faces)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        if bm.calc_volume(signed=True) < 0.0:
            bmesh.ops.reverse_faces(bm, faces=bm.faces)
        bm.to_mesh(obj.data)
        bm.free()
    body = P.join(objects, "solid")
    modifier = body.modifiers.new("Remesh", 'REMESH')
    modifier.mode = 'VOXEL'
    modifier.voxel_size = voxel
    P.select_only(body)
    bpy.ops.object.modifier_apply(modifier=modifier.name)
    return body


def pieces():
    """What builds each piece of the hero's clothes and armor, by the name of its mesh."""
    # Not at the top: they need this module whole.
    import hero_chests
    import hero_cloaks
    import hero_gloves
    import hero_helmets
    return {"Head": head_piece, "Trousers": trousers_piece, "Coat": coat_piece, "Skirts": skirts_piece, "Sash": sash_piece,
            "Bracers": bracers_piece, "Boots": boots_piece, "Scabbard": scabbard_piece, **hero_armor().PIECES,
            **hero_helmets.PIECES, **hero_chests.PIECES, **hero_gloves.PIECES, **hero_cloaks.PIECES}


def hero_armor():
    """The first armor's module, which also prepares what the rest is fitted to."""
    import hero_armor as module
    return module


def dress(rig, actions, only=None, baked=True):
    """Builds and binds every piece (or those named in only) onto the hero's bare rig, with the chains its
    cloth hangs on; returns their meshes."""
    fitting = Fitting(rig, actions)
    grown = hero_hair.grow(rig, fitting.body)
    fitting.hair = grown[0]
    make_sash(fitting)
    hang_scabbard(fitting)
    hero_armor().prepare(fitting)
    fitting.string()
    if baked:
        P.setup_cycles(24)
    made = list(grown)
    kept = {o.name for o in bpy.data.objects}
    for name, build in pieces().items():
        if only and name not in only:
            continue
        piece = build(fitting)
        obj = piece.finish(baked)
        for loose in [o for o in bpy.data.objects if o.type == 'MESH' and o.parent is None and o.name not in kept]:
            bpy.data.objects.remove(loose)
        made.append(obj)
        made += getattr(piece, "apart", [])
        print("PIECE %s %d triangles" % (name, sum(W.triangles(o) for o in [obj] + getattr(piece, "apart", []))), flush=True)
    for obj in [obj for obj in bpy.data.objects if obj.type == 'MESH' and obj.parent is None and obj not in made]:
        bpy.data.objects.remove(obj)
    return made


def right_side_out(obj):
    """Turns a closed mesh the right way out if it's inside out (thin shapes can come out so)."""
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    flipped = bool(bm.faces) and not any(edge.is_boundary for edge in bm.edges) and bm.calc_volume(signed=True) < 0.0
    bm.free()
    if flipped:
        obj.data.flip_normals()
        obj.data.update()
    return obj
