"""Tools for dressing characters on the Universal Animation Library's rig, shared by the hero
(hero_coat.py, hero_armor.py) and the bosses (boss_gear.py): cutting, swelling and thickening meshes,
giving them weights from a point's place or from the mesh under them, a surface whose hollows are its
own, and which of the hero's meshes show each thing he wears (LOOKS, COVERS).
"""
import math
import os

import bmesh
import bpy
import numpy as np
from mathutils import Vector, geometry
from mathutils.bvhtree import BVHTree
from mathutils.kdtree import KDTree

import painted as P
import skeleton as K

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SOURCES = os.path.join(ROOT, "art", "sources", "quaternius")
PARTS = os.path.join(SOURCES, "outfits_fantasy", "glTF", "Modular Parts", "%s.gltf")
HAIRSTYLES = os.path.join(SOURCES, "base_characters", "Hairstyles", "%s.gltf")
BUILD = os.path.join(ROOT, "art", "build", "hero_gear")
# The eyebrows' brown (the pack's hair texture is grey, to be tinted).
HAIR_COLOR = (0.075, 0.043, 0.026)

# What most chest armor is worn over: the navy tunic, and the sash round it.
SASH = ["Sash", "Sash_Back"]
TUNIC = ["Coat", "Skirts"] + SASH


def shoulders(name):
    """The meshes of a piece's two shoulder guards."""
    return [name + "_Shoulders_L", name + "_Shoulders_R"]


# The hero's meshes that show each worn base, by slot ("" for nothing worn); the rest of a slot's meshes
# are hidden and what no slot names always shows. Keep in step with HeroLook.WORN.
LOOKS = {
    "helmet": {"": ["Hair", "Beard"], "Circlet": ["Hair", "Beard", "Circlet"], "Cap": ["Beard", "Cap"], "Coif": ["Coif", "Whiskers"],
               "Warhat": ["Coif", "Whiskers", "Warhat"], "Helm": ["Coif", "Whiskers", "Helm"], "Barbute": ["Whiskers", "Barbute"],
               "Sallet": ["Coif", "Sallet"], "Greathelm": ["Greathelm"], "Hornhelm": ["Beard", "Hornhelm"], "Wolfhead": ["Beard", "Wolfhead"]},
    "chest": {"": ["Shirt"] + SASH, "Tunic": TUNIC, "Gambeson": ["Gambeson", "Skirts"] + SASH, "Robe": ["Robe", "Robe_Skirts"] + SASH,
              "Furs": ["Torso", "Furs", "Furs_Back"] + SASH, "Brigandine": TUNIC + ["Brigandine"] + shoulders("Brigandine"),
              "Scalemail": TUNIC + ["Scalemail"] + shoulders("Scalemail"), "Hauberk": TUNIC + ["Mail"] + shoulders("Mail"),
              "Lamellar": TUNIC + ["Lamellar"] + shoulders("Lamellar"), "Cuirass": TUNIC + ["Cuirass"] + shoulders("Cuirass"),
              "Plate": TUNIC + ["Plate", "Plate_Back"] + shoulders("Plate")},
    "gloves": {"": [], "Bracers": ["Bracers"], "Gloves": ["Gloves"], "Cuffs": ["Cuffs", "Cuffs_Elbows"], "Vambraces": ["Vambraces", "Vambraces_Elbows"],
               "Gauntlets": ["Gauntlets"]},
    "boots": {"": ["Wraps"], "Boots": ["Boots"], "Furboots": ["Furboots"], "Greaves": ["Boots", "Greaves"], "Treads": ["Treads"],
              "Sabatons": ["Sabatons"]},
    "cloak": {"": [], "Cloak": ["Cape", "Pelt"], "Mantle": ["Mantle"], "Drape": ["Drape"], "Shroud": ["Shroud"], "Bearskin": ["Bearskin"]},
}
# What a thing worn leaves no room for, by how the meshes' names end. Keep in step with HeroLook.COVERS.
WRAPPED = ["_Shoulders_L", "_Shoulders_R", "_Back"]
COVERS = {"Cloak": WRAPPED, "Shroud": WRAPPED, "Bearskin": WRAPPED, "Mantle": ["_Shoulders_L", "_Shoulders_R"], "Drape": ["_Shoulders_L"], "Robe": ["_Elbows"]}


# --- Small tools ----------------------------------------------------------------------------------

def _import(path):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    return [obj for obj in bpy.data.objects if obj not in before]


def _main_mesh(objects):
    """The imported model's mesh: the biggest one in the scene (the importer also makes an icosphere,
    out of the scene, to draw bones with)."""
    meshes = [obj for obj in objects if obj.type == 'MESH' and obj.users_collection]
    return max(meshes, key=lambda obj: len(obj.data.vertices))


def _copy(obj, name):
    """A copy of a skinned mesh: its own mesh data, the same rig and weights."""
    copy = obj.copy()
    copy.data = obj.data.copy()
    copy.name = name
    copy.data.name = name
    bpy.context.scene.collection.objects.link(copy)
    return copy


def _clean(obj):
    """Drops the imported custom normals and welds the vertices split along seams, so the mesh can be
    reshaped without its surface cracking or its shading going wrong."""
    mesh = obj.data
    P.select_only(obj)
    try:
        bpy.ops.mesh.customdata_custom_splitnormals_clear()
    except RuntimeError:
        pass
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0002)
    for face in bm.faces:
        face.smooth = True
    bm.to_mesh(mesh)
    bm.free()


def _edit(obj, change):
    """Runs change(bm, world, inverse) on the object's mesh as a bmesh (positions in the object's own
    space; world and inverse map them to and from world space)."""
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bm.normal_update()
    change(bm, obj.matrix_world, obj.matrix_world.inverted())
    bm.normal_update()
    bm.to_mesh(obj.data)
    bm.free()


def _swell(obj, distance):
    """Moves every vertex out along its normal by distance(world position)."""
    def change(bm, world, inverse):
        rotation = world.to_3x3()
        moves = [(vertex, (rotation @ vertex.normal).normalized() * distance(world @ vertex.co)) for vertex in bm.verts]
        for vertex, move in moves:
            vertex.co = inverse @ (world @ vertex.co + move)
    _edit(obj, change)


def _delete_faces(obj, doomed):
    """Deletes the faces for which doomed(face center in world space, world normal, face) is true."""
    def change(bm, world, inverse):
        rotation = world.to_3x3()
        faces = [face for face in bm.faces if doomed(world @ face.calc_center_median(), (rotation @ face.normal).normalized(), face)]
        bmesh.ops.delete(bm, geom=faces, context='FACES')
        loose = [vertex for vertex in bm.verts if not vertex.link_faces]
        bmesh.ops.delete(bm, geom=loose, context='VERTS')
    _edit(obj, change)


def _world_geometry(objects):
    """The objects' rest shapes in world space: (vertices, polygons)."""
    vertices, polygons = [], []
    for obj in objects:
        offset = len(vertices)
        world = obj.matrix_world
        vertices.extend(world @ vertex.co for vertex in obj.data.vertices)
        polygons.extend([offset + index for index in polygon.vertices] for polygon in obj.data.polygons)
    return vertices, polygons


def _bvh(objects):
    return BVHTree.FromPolygons(*_world_geometry(objects))


def _outer_radius(bvh, center, direction, reach=1.5):
    """How far from center along direction the outermost surface is (None if nothing is there)."""
    hit = bvh.ray_cast(center + direction * reach, -direction, reach)[0]
    return None if hit is None else (hit - center).length


def _section(points, z, band=0.012):
    """The convex outline of the points within band of height z, as 2D points (or None)."""
    flat = [Vector((point.x, point.y)) for point in points if abs(point.z - z) < band]
    if len(flat) < 3:
        return None
    return [flat[index] for index in geometry.convex_hull_2d(flat)]


def _section_radius(outline, center, direction):
    """How far from center along direction the outline is."""
    far = center + direction * 3.0
    best = 0.0
    for a, b in zip(outline, outline[1:] + outline[:1]):
        hit = geometry.intersect_line_line_2d(center, far, a, b)
        if hit:
            best = max(best, (hit - center).length)
    return best


def _bind(obj, armature):
    """Makes a new mesh skinned to the hero's rig, keeping where it is."""
    world = obj.matrix_world.copy()
    obj.parent = armature
    obj.matrix_world = world
    modifier = obj.modifiers.new("Armature", 'ARMATURE')
    modifier.object = armature


def _set_weights(obj, weights_of):
    """Each vertex's bone weights from weights_of(world position) -> {bone: weight}."""
    groups = {group.name: group for group in obj.vertex_groups}
    world = obj.matrix_world
    for vertex in obj.data.vertices:
        weights = weights_of(world @ vertex.co)
        total = sum(weights.values()) or 1.0
        for bone, weight in weights.items():
            if weight <= 0.0:
                continue
            if bone not in groups:
                groups[bone] = obj.vertex_groups.new(name=bone)
            groups[bone].add([vertex.index], weight / total, 'REPLACE')


def _weights_from(obj, source):
    """Each vertex takes the bone weights of the nearest vertex of source (a skinned mesh)."""
    world = source.matrix_world
    tree = KDTree(len(source.data.vertices))
    for vertex in source.data.vertices:
        tree.insert(world @ vertex.co, vertex.index)
    tree.balance()
    names = {group.index: group.name for group in source.vertex_groups}

    def weights_of(position):
        index = tree.find(position)[1]
        return {names[g.group]: g.weight for g in source.data.vertices[index].groups if g.group in names}
    _set_weights(obj, weights_of)


def _smoothstep(edge0, edge1, x):
    t = min(max((x - edge0) / (edge1 - edge0), 0.0), 1.0)
    return t * t * (3.0 - 2.0 * t)


def _new_object(name, bm, material):
    obj = P.mesh_object(name, bm)
    obj.data.materials.append(material)
    for polygon in obj.data.polygons:
        polygon.use_smooth = True
    return obj


def _thicken(obj, thickness):
    """A solidify modifier, applied: cloth and plates get a back face (weights carry over)."""
    rigs = [modifier.object for modifier in obj.modifiers if modifier.type == 'ARMATURE']
    for modifier in [m for m in obj.modifiers if m.type == 'ARMATURE']:
        obj.modifiers.remove(modifier)
    modifier = obj.modifiers.new("Solidify", 'SOLIDIFY')
    modifier.thickness = thickness
    modifier.offset = 1.0
    modifier.use_even_offset = True
    P.select_only(obj)
    bpy.ops.object.modifier_apply(modifier=modifier.name)
    for rig in rigs:
        obj.modifiers.new("Armature", 'ARMATURE').object = rig


def _weld(obj, distance=1e-6):
    """Merges vertices that sit together (a lathe's tip, a dome's apex)."""
    _edit(obj, lambda bm, world, inverse: bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=distance))


def _grid(name, rows, material, closed=False):
    """A mesh from rows of points (each row the same length): faces between neighbouring rows, UVs
    running along the rows (u) and down them (v). closed joins each row's last point to its first."""
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    grid = [[bm.verts.new(point) for point in row] for row in rows]
    count = len(rows[0])
    spans = count if closed else count - 1
    for i in range(len(rows) - 1):
        for j in range(spans):
            k = (j + 1) % count
            face = bm.faces.new((grid[i][j], grid[i][k], grid[i + 1][k], grid[i + 1][j]))
            for loop, (u, v) in zip(face.loops, ((j, i), (j + 1, i), (j + 1, i + 1), (j, i + 1))):
                loop[uv].uv = (u / spans, 1.0 - v / (len(rows) - 1))
    return _new_object(name, bm, material)


def _face_out(obj, center, axis=False):
    """Turns the faces to face away from center (a point, or with axis the vertical line through it)."""
    def change(bm, world, inverse):
        for face in bm.faces:
            out = world @ face.calc_center_median() - center
            if axis:
                out.z = 0.0
            if (world.to_3x3() @ face.normal).dot(out) < 0.0:
                face.normal_flip()
    _edit(obj, change)


def _lathe(name, profile, sides, material, center=Vector((0.0, 0.0, 0.0)), squash=(1.0, 1.0), caps=False):
    """Turned around a vertical axis through center from a profile [(z, r)] (bottom up)."""
    rows = []
    for z, r in profile:
        rows.append([Vector((center.x + math.sin(2.0 * math.pi * j / sides) * r * squash[0],
                             center.y - math.cos(2.0 * math.pi * j / sides) * r * squash[1], center.z + z))
                     for j in range(sides)])
    obj = _grid(name, rows, material, closed=True)
    _weld(obj)
    if caps:
        _edit(obj, lambda bm, world, inverse: bmesh.ops.holes_fill(bm, edges=[e for e in bm.edges if e.is_boundary], sides=0))
    return obj


def _box(name, size, location, material):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for vertex in bm.verts:
        vertex.co = Vector((vertex.co.x * size[0], vertex.co.y * size[1], vertex.co.z * size[2])) + Vector(location)
    obj = _new_object(name, bm, material)
    for polygon in obj.data.polygons:
        polygon.use_smooth = False
    return obj


# --- Surfaces ---------------------------------------------------------------------------

class Gear(K.Surface):
    """A surface of the hero's gear. Its hollows are the piece's own, since every other piece of gear
    stands in the same place on the rig."""

    def __init__(self, name):
        super().__init__(name)
        self.local_occlusion = True

    def tile(self, image, across):
        """A tiling image laid on from all sides, across metres wide."""
        node = self.nodes.new('ShaderNodeTexImage')
        node.image = image
        node.projection = 'BOX'
        node.projection_blend = 0.15
        self.link(self._mapped((1.0 / across,) * 3), node.inputs['Vector'])
        return node.outputs['Color']


def steel(name, color=(0.3, 0.31, 0.33), bands=0.0):
    """Dark steel worn bright at the edges, scratched, stained and rusty in the hollows; bands: grooves
    around it so many to a metre (lames)."""
    s = Gear(name)
    stain = s.noise(10.0, detail=4.0)
    metal = s.mix('MULTIPLY', 1.0, s.rgb(tuple(c * 0.5 for c in color)), s.ramp(stain, [(0.35, (0.55, 0.53, 0.52)), (0.7, (1.2, 1.2, 1.24))]))
    scratches = s.noise(170.0, detail=6.0, stretch=(1.0, 1.0, 0.15))
    metal = s.mix('MULTIPLY', 1.0, metal, s.ramp(scratches, [(0.42, (0.72, 0.72, 0.72)), (0.62, (1.2, 1.2, 1.2))]))
    hollow = s.math('POWER', s.occlusion(0.03), 1.5)
    rusty = s.math('MULTIPLY', s.map_range(s.noise(15.0, 5.0, 0.65), 0.5, 0.64), s.map_range(hollow, 0.95, 0.5, 0.35, 0.95))
    height = s.math('ADD', s.math('MULTIPLY', scratches, 0.12), s.math('MULTIPLY', s.noise(24.0, 2.0), 0.35))
    if bands > 0.0:
        lines = s.nodes.new('ShaderNodeTexWave')
        lines.bands_direction = 'Z'
        lines.wave_profile = 'SAW'
        lines.inputs['Scale'].default_value = bands
        s.link(s.coords.outputs['Object'], lines.inputs['Vector'])
        groove = s.map_range(lines.outputs['Fac'], 0.86, 0.98)
        metal = s.mix('MIX', s.math('MULTIPLY', groove, 0.9), metal, s.rgb((0.012, 0.012, 0.013)))
        metal = s.mix('MIX', s.math('MULTIPLY', s.map_range(lines.outputs['Fac'], 0.08, 0.0), 0.5), metal, s.rgb((0.4, 0.4, 0.42)))
        height = s.math('SUBTRACT', height, groove)
    metal = s.mix('MIX', rusty, metal, s.mix('MULTIPLY', 1.0, s.scan("rust_coarse_01", 0.4), s.rgb((0.42, 0.32, 0.25))))
    metal = s.mix('MIX', s.math('MULTIPLY', s.edges(0.006, 0.35), 0.8), metal, s.rgb((0.42, 0.42, 0.43)))
    return s.done(metal, s.math('ADD', s.map_range(stain, 0.3, 0.75, 0.46, 0.3), s.math('MULTIPLY', rusty, 0.35)),
                  s.map_range(rusty, 0.0, 1.0, 0.85, 0.2), height, 0.003, ash=0.0)


# --- Head -------------------------------------------------------------------------------------------

def _tinted_hair_image(source):
    """A copy of the pack's grey hair texture tinted HAIR_COLOR (saved under BUILD)."""
    name = "T_Hair_Brown"
    if name in bpy.data.images:
        return bpy.data.images[name]
    width, height = source.size
    pixels = np.empty(width * height * 4, dtype=np.float32)
    source.pixels.foreach_get(pixels)
    # The texture's values are stored in sRGB: tint them by the color's sRGB value.
    tint = np.array([channel ** (1.0 / 2.2) for channel in HAIR_COLOR], dtype=np.float32)
    pixels.reshape(-1, 4)[:, :3] *= tint
    image = bpy.data.images.new(name, width, height, alpha=True)
    image.pixels.foreach_set(pixels)
    os.makedirs(BUILD, exist_ok=True)
    image.filepath_raw = os.path.join(BUILD, name + ".png")
    image.file_format = 'PNG'
    image.save()
    return image


def tint_hair(obj):
    """Dyes a mesh that wears the pack's hair texture."""
    for slot in obj.material_slots:
        if slot.material is None or slot.material.node_tree is None:
            continue
        for node in slot.material.node_tree.nodes:
            if node.type == 'TEX_IMAGE' and node.image and "Hair" in node.image.name and "Normal" not in node.image.name:
                node.image = _tinted_hair_image(node.image)


# --- Body ---------------------------------------------------------------------------------------------

def _skirt_weights(top, bottom, center_y, flap_side=0.0):
    """Hips at the top, more and more the thighs toward the hem: each side its own thigh, the middle
    front and back both thighs evenly, so a leg swinging forward or back carries the skirt with it
    instead of pushing through it; flap_side +1 or -1 gives a flap to one thigh."""
    def weights_of(position):
        t = min(max((top - position.z) / (top - bottom), 0.0), 1.0)
        follow = 0.95 * _smoothstep(0.0, 0.35, t)
        if flap_side:
            return {"pelvis": 1.0 - follow, "thigh_l" if flap_side > 0 else "thigh_r": follow}
        angle = math.atan2(position.x, -(position.y - center_y))
        left = _smoothstep(-0.45, 0.45, math.sin(angle))
        return {"pelvis": 1.0 - follow, "thigh_l": follow * left, "thigh_r": follow * (1.0 - left)}
    return weights_of


def _belt(name, around, z, height, clearance, material_strap, material_buckle, center_y=0.02):
    """A belt round whatever is in `around` at height z, with a buckle at the front."""
    points = [vertex for vertex in _world_geometry(around)[0]]
    rows = []
    for level in (z - height * 0.5, z + height * 0.5):
        outline = _section(points, level, 0.01)
        row = []
        for j in range(48):
            angle = 2.0 * math.pi * j / 48
            direction = Vector((math.sin(angle), -math.cos(angle)))
            radius = _section_radius(outline, Vector((0.0, center_y)), direction) + clearance
            row.append(Vector((direction.x * radius, center_y + direction.y * radius, level)))
        rows.append(row)
    strap = _grid(name, rows, material_strap, closed=True)
    _face_out(strap, Vector((0.0, center_y, z)), axis=True)
    _thicken(strap, 0.004)
    front = rows[0][0].lerp(rows[1][0], 0.5)
    buckle = _box("buckle", (height * 1.1, 0.008, height * 1.2), front + Vector((0.0, -0.007, 0.0)), material_buckle)
    return [strap, buckle]


def shirt_based(name, shirt, swell, material):
    """The shirt swelled out by swell into a garment of its own."""
    obj = _copy(shirt, name)
    _clean(obj)
    _swell(obj, lambda position: swell)
    obj.data.materials.clear()
    obj.data.materials.append(material)
    for polygon in obj.data.polygons:
        polygon.material_index = 0
    return obj


# --- Feet ---------------------------------------------------------------------------------------------

def greaves(armature, boots):
    """Steel greaves over the boots: plates down the front of the shins, shaped on the boots and
    smoothed over their straps, with a cop over each knee."""
    plate = _copy(boots, "greaves_plates")
    _clean(plate)
    _delete_faces(plate, lambda middle, normal, face: not (0.17 < middle.z < 0.48 and normal.y < -0.05 and abs(normal.x) < 0.97))

    def smooth(bm, world, inverse):
        for _round in range(6):
            bmesh.ops.smooth_vert(bm, verts=bm.verts, factor=0.5, use_axis_x=True, use_axis_y=True, use_axis_z=True)
    _edit(plate, smooth)
    _swell(plate, lambda position: 0.013)
    metal = steel("greaves_steel", (0.33, 0.34, 0.36))
    plate.data.materials.clear()
    plate.data.materials.append(metal)
    for polygon in plate.data.polygons:
        polygon.material_index = 0
    _thicken(plate, 0.003)
    cops = []
    for x in (0.091, -0.091):
        cop = _lathe("greaves_cop", [(0.0, 0.052), (0.012, 0.047), (0.024, 0.032), (0.03, 0.0)], 16, metal, caps=True)
        for vertex in cop.data.vertices:
            cx, cy, cz = vertex.co
            vertex.co = Vector((cx, -cz, cy * 1.15)) + Vector((x, -0.035, 0.545))
        _face_out(cop, Vector((x, 0.0, 0.545)))
        _thicken(cop, 0.003)
        _bind(cop, armature)
        side = "l" if x > 0.0 else "r"
        _set_weights(cop, lambda position, side=side: {"thigh_" + side: 0.5, "calf_" + side: 0.5})
        cops.append(cop)
    return P.join([plate] + cops, "Greaves")


# --- All of it ----------------------------------------------------------------------------------------

def show(armature, worn):
    """Shows the meshes of the worn bases ({slot: base}) and hides the rest of each slot's (renders)."""
    shown = {name for slot, looks in LOOKS.items() for name in looks.get(worn.get(slot, ""), looks[""])}
    covered = tuple(ending for base in worn.values() for ending in COVERS.get(base, []))
    named = {name for looks in LOOKS.values() for names in looks.values() for name in names}
    for obj in armature.children:
        if obj.type == 'MESH' and obj.name in named:
            obj.hide_render = obj.hide_viewport = obj.name not in shown or (bool(covered) and obj.name.endswith(covered))
