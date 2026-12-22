"""What the hero can wear, built onto its rig so the game shows the gear worn (Player.dress): for each
kind of helmet, chest armor and boots (ItemGenerator.BASES) the meshes that show it, and hair and a
beard for a bare head. Every piece deforms with the rig:
- some are the outfit packs' own parts: the ranger's hood, jerkin and boots, the peasant's shirt and
  foot wraps (in its two sets of colors);
- some are made from them: a mail coif shrunk from the hood onto the head, a robe and a hauberk swelled
  out from the shirt (the robe's sleeves from the ranger's), greaves and sabatons from the boots;
- some are built here around the body: helmet shells, skirts falling from the hips, a cloak. They get
  their weights from where they sit (a helmet on the head, a skirt from the hips toward the thighs,
  a belt from the shirt under it).
Their surfaces are painted procedurally (wool, mail, steel worn bright at the edges, leather, gold)
and baked into a texture each (art/build/hero_gear/), which the export carries.

hero.py calls add_gear() before it exports; `hero.py -- --gear <folder>` renders every look.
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

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SOURCES = os.path.join(ROOT, "art", "sources", "quaternius")
PARTS = os.path.join(SOURCES, "outfits_fantasy", "glTF", "Modular Parts", "%s.gltf")
PEASANT_COLORS_2 = os.path.join(SOURCES, "outfits_fantasy", "Textures", "Peasant", "T_Peasant_2_BaseColor.png")
HAIRSTYLES = os.path.join(SOURCES, "base_characters", "Hairstyles", "%s.gltf")
BUILD = os.path.join(ROOT, "art", "build", "hero_gear")
# Dark brown, for the hair, the beard and the eyebrows (the pack's hair texture is grey, to be tinted).
HAIR_COLOR = (0.16, 0.09, 0.05)

# The meshes that show each worn base, by slot ("" for nothing worn); the rest of a slot's meshes are
# hidden. The arms, head and eyes always show; under the robe only the legs below its hem do
# (Robe_Legs), so the thighs can't push through its skirt. Keep in step with Player.WORN_LOOKS.
JERKIN = ["Male_Ranger_Body", "Male_Ranger_Body_Belt_1", "Male_Ranger_Body_Belt_2"]
LEGS = "Male_Ranger_Legs"
BRACERS = "Male_Ranger_Arms_Bracer"
LOOKS = {
    "helmet": {"": ["Hair", "Beard"], "Hood": ["Male_Ranger_Head_Hood", "Beard"], "Coif": ["Coif"],
               "Helm": ["Coif", "Helm"], "Sallet": ["Sallet"]},
    "chest": {"": ["Shirt", BRACERS, LEGS], "Jerkin": JERKIN + ["Male_Ranger_Acc_Pauldron", BRACERS, LEGS],
              "Robe": ["Robe", "Robe_Legs"], "Hauberk": ["Hauberk", BRACERS, LEGS], "Cloak": JERKIN + [BRACERS, LEGS, "Cloak"]},
    "boots": {"": ["Wraps"], "Boots": ["Male_Ranger_Feet_Boots"], "Greaves": ["Male_Ranger_Feet_Boots", "Greaves"],
              "Treads": ["Treads"], "Sabatons": ["Sabatons"]},
}

# Steel and mail keep some shine in the game; cloth and leather don't (metallic, roughness).
FINISH = {"Robe": (0.0, 0.85), "Cloak": (0.0, 0.85), "Hauberk": (0.3, 0.55), "Coif": (0.3, 0.55),
          "Helm": (0.3, 0.45), "Sallet": (0.3, 0.45), "Greaves": (0.3, 0.45), "Sabatons": (0.3, 0.48)}
TEXTURE_SIZES = {"Robe": 1024, "Cloak": 1024, "Hauberk": 1024, "Sabatons": 1024, "Greaves": 512, "Coif": 512,
                 "Helm": 512, "Sallet": 512}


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


def _import_part(path, armature, name):
    """A modular outfit part (the same rig as the hero's), moved onto the hero's rig."""
    objects = _import(path)
    mesh = _main_mesh(objects)
    world = mesh.matrix_world.copy()
    mesh.parent = armature
    mesh.matrix_world = world
    for modifier in mesh.modifiers:
        if modifier.type == 'ARMATURE':
            modifier.object = armature
    for obj in objects:
        if obj is not mesh:
            bpy.data.objects.remove(obj)
    mesh.name = name
    mesh.data.name = name
    return mesh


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


def _sphere(name, radius, location, scale, material, segments=16):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=segments, v_segments=max(6, segments // 2), radius=radius)
    for vertex in bm.verts:
        vertex.co = Vector((vertex.co.x * scale[0], vertex.co.y * scale[1], vertex.co.z * scale[2])) + Vector(location)
    return _new_object(name, bm, material)


def _tube(name, points, radius, material, sides=8):
    """A tube along points."""
    rows = []
    for index, point in enumerate(points):
        ahead = points[min(index + 1, len(points) - 1)] - points[max(index - 1, 0)]
        ahead.normalize()
        side = ahead.cross(Vector((0.0, 0.0, 1.0)))
        if side.length < 1e-4:
            side = ahead.cross(Vector((1.0, 0.0, 0.0)))
        side.normalize()
        up = side.cross(ahead)
        rows.append([point + (side * math.cos(2.0 * math.pi * j / sides) + up * math.sin(2.0 * math.pi * j / sides)) * radius
                     for j in range(sides)])
    return _grid(name, rows, material, closed=True)


# --- Materials (painted, baked) -----------------------------------------------------------------

def _shaded(p, color, occlusion_distance, hollow=0.45):
    """Darker in the hollows (the piece's own)."""
    occlusion = p.math('POWER', p.occlusion(occlusion_distance), 1.5)
    shadow = p.mix('MULTIPLY', 1.0, color, p.rgb((hollow, hollow, hollow)))
    return p.mix('MIX', occlusion, shadow, color)


def cloth(name, color, folds=True):
    """Wool: mottled, woven both ways, with long soft folds painted down it."""
    p = P.Painter(name, True)
    base = p.rgb(color)
    mottle = p.noise(9.0, detail=2.0)
    painted = p.mix('MULTIPLY', 1.0, base, p.ramp(mottle, [(0.3, (0.82, 0.8, 0.8)), (0.7, (1.12, 1.1, 1.08))]))
    weave_x = p.nodes.new('ShaderNodeTexWave')
    weave_x.bands_direction = 'X'
    weave_x.inputs['Scale'].default_value = 220.0
    p.link(p.coords.outputs['Object'], weave_x.inputs['Vector'])
    weave_z = p.nodes.new('ShaderNodeTexWave')
    weave_z.bands_direction = 'Z'
    weave_z.inputs['Scale'].default_value = 220.0
    p.link(p.coords.outputs['Object'], weave_z.inputs['Vector'])
    threads = p.math('MULTIPLY', weave_x.outputs['Fac'], weave_z.outputs['Fac'])
    painted = p.mix('MULTIPLY', 1.0, painted, p.ramp(threads, [(0.0, (0.86, 0.86, 0.86)), (1.0, (1.04, 1.04, 1.04))]))
    if folds:
        streaks = p.noise(6.0, detail=1.0, distortion=0.4, stretch=(1.0, 1.0, 0.12))
        painted = p.mix('MULTIPLY', 1.0, painted, p.ramp(streaks, [(0.35, (0.72, 0.7, 0.7)), (0.65, (1.08, 1.06, 1.05))]))
    return p.finish(_shaded(p, painted, 0.06))


def mail(name):
    """Mail: rows of small steel rings, dark between them, a little rust in the hollows."""
    p = P.Painter(name, True)
    cells = p.voronoi(95.0, 'F1', 0.15)
    ring = p.math('PINGPONG', cells.outputs['Distance'], 0.22)
    ring = p.map_range(ring, 0.02, 0.2)
    metal = p.ramp(ring, [(0.0, (0.04, 0.04, 0.045)), (0.55, (0.26, 0.265, 0.28)), (1.0, (0.45, 0.46, 0.48))])
    rust = p.map_range(p.noise(14.0, detail=3.0), 0.55, 0.75)
    metal = p.mix('MIX', p.math('MULTIPLY', rust, 0.35), metal, p.rgb((0.3, 0.17, 0.08)))
    return p.finish(_shaded(p, metal, 0.04, 0.35))


def steel(name, color=(0.3, 0.31, 0.33), bands=0.0):
    """Steel worn bright at the edges, scratched and stained; bands: grooves around it so many to a
    metre (lames)."""
    p = P.Painter(name, True)
    stain = p.noise(10.0, detail=3.0)
    metal = p.mix('MULTIPLY', 1.0, p.rgb(color), p.ramp(stain, [(0.35, (0.75, 0.74, 0.74)), (0.7, (1.08, 1.08, 1.1))]))
    scratches = p.noise(160.0, detail=6.0, stretch=(1.0, 1.0, 0.2))
    metal = p.mix('MULTIPLY', 1.0, metal, p.ramp(scratches, [(0.45, (0.9, 0.9, 0.9)), (0.6, (1.06, 1.06, 1.06))]))
    if bands > 0.0:
        lines = p.nodes.new('ShaderNodeTexWave')
        lines.bands_direction = 'Z'
        lines.wave_profile = 'SAW'
        lines.inputs['Scale'].default_value = bands
        p.link(p.coords.outputs['Object'], lines.inputs['Vector'])
        groove = p.map_range(lines.outputs['Fac'], 0.88, 0.98)
        metal = p.mix('MIX', p.math('MULTIPLY', groove, 0.85), metal, p.rgb((0.06, 0.06, 0.065)))
        lip = p.map_range(lines.outputs['Fac'], 0.06, 0.0)
        metal = p.mix('MIX', p.math('MULTIPLY', lip, 0.5), metal, p.rgb((0.58, 0.59, 0.62)))
    metal = _shaded(p, metal, 0.03, 0.4)
    wear = p.math('MULTIPLY', p.edges(0.006, 0.35), 0.8)
    return p.finish(p.mix('MIX', wear, metal, p.rgb((0.62, 0.63, 0.66))))


def leather(name, color):
    p = P.Painter(name, True)
    grain = p.voronoi(260.0, 'F1', 1.0).outputs['Distance']
    mottle = p.noise(18.0, detail=2.0)
    hide = p.mix('MULTIPLY', 1.0, p.rgb(color), p.ramp(mottle, [(0.3, (0.75, 0.74, 0.72)), (0.7, (1.2, 1.15, 1.1))]))
    hide = p.mix('MULTIPLY', 1.0, hide, p.ramp(grain, [(0.0, (0.85, 0.85, 0.85)), (0.5, (1.0, 1.0, 1.0))]))
    hide = _shaded(p, hide, 0.02)
    wear = p.math('MULTIPLY', p.edges(0.004, 0.4), 0.5)
    return p.finish(p.mix('MIX', wear, hide, p.rgb((color[0] * 2.2, color[1] * 2.0, color[2] * 1.8))))


def gold(name):
    p = P.Painter(name, True)
    metal = _shaded(p, p.rgb((0.78, 0.55, 0.22)), 0.01, 0.4)
    wear = p.edges(0.003, 0.4)
    return p.finish(p.mix('MIX', wear, metal, p.rgb((1.0, 0.86, 0.5))))


def gem(name, color):
    p = P.Painter(name, True)
    return p.finish(p.rgb(color))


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


def _tint_hair(obj):
    for slot in obj.material_slots:
        if slot.material is None or slot.material.node_tree is None:
            continue
        for node in slot.material.node_tree.nodes:
            if node.type == 'TEX_IMAGE' and node.image and "Hair" in node.image.name and "Normal" not in node.image.name:
                node.image = _tinted_hair_image(node.image)


def hair(armature, eyebrows):
    """Swept-back hair and a beard (the base characters' hairstyles), held by the head bone, and the
    eyebrows tinted to match."""
    armature.data.pose_position = 'REST'
    bpy.context.view_layer.update()
    pieces = []
    for style, name in (("Hair_SimpleParted", "Hair"), ("Hair_Beard", "Beard")):
        objects = _import(HAIRSTYLES % style)
        mesh = _main_mesh(objects)
        world = mesh.matrix_world.copy()
        for obj in objects:
            if obj is not mesh:
                bpy.data.objects.remove(obj)
        mesh.parent = None
        mesh.matrix_world = world
        P.select_only(mesh)
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        mesh.name = name
        mesh.data.name = name
        _bind(mesh, armature)
        _set_weights(mesh, lambda position: {"Head": 1.0})
        _tint_hair(mesh)
        pieces.append(mesh)
    _tint_hair(eyebrows)
    armature.data.pose_position = 'POSE'
    return pieces


def coif(hood, head):
    """A mail coif: the hood pulled in close round the head (its mantle left on the shoulders)."""
    obj = _copy(hood, "Coif")
    _clean(obj)
    tree = _bvh([head])

    def change(bm, world, inverse):
        for vertex in bm.verts:
            position = world @ vertex.co
            pull = _smoothstep(1.555, 1.62, position.z)
            if pull <= 0.0:
                continue
            nearest, normal, _index, distance = tree.find_nearest(position)
            goal = nearest + normal * (0.011 + 0.2 * distance)
            vertex.co = inverse @ position.lerp(goal, pull)
    _edit(obj, change)
    obj.data.materials.clear()
    obj.data.materials.append(mail("coif_mail"))
    for polygon in obj.data.polygons:
        polygon.material_index = 0
    return obj


def _head_shell(name, proxy, rings, material, center_y, gap, lower, top, apex, slit=None):
    """A helmet shell round the head: rings from lower(angle) up to top, each gap outside the
    outermost of proxy (or wider), closing to a point at apex; slit = (z0, z1, half angle) leaves an
    eye slit open across the front."""
    tree = _bvh(proxy)
    sides = 40
    rows = []
    for i in range(rings + 1):
        t = i / rings
        row = []
        for j in range(sides):
            angle = 2.0 * math.pi * j / sides
            direction = Vector((math.sin(angle), -math.cos(angle), 0.0))
            z = lower(angle) + (top - lower(angle)) * t
            center = Vector((0.0, center_y, z))
            radius = _outer_radius(tree, center, direction) or 0.0
            row.append(center + direction * (radius + gap))
        rows.append(row)
    # Closed over the top as a dome, shrinking to the apex.
    ring = rows[rings]
    for k in range(1, 6):
        u = k / 6.0
        scale = math.sqrt(1.0 - u * u)
        rows.append([Vector((point.x * scale, center_y + (point.y - center_y) * scale, top + (apex - top) * u)) for point in ring])
    rows.append([Vector((0.0, center_y, apex))] * sides)
    obj = _grid(name, rows, material, closed=True)
    _weld(obj)
    if slit:
        z0, z1, half = slit

        def in_slit(middle, normal, face):
            angle = math.atan2(middle.x, -(middle.y - center_y))
            return z0 < middle.z < z1 and abs(angle) < half
        _delete_faces(obj, in_slit)
    return obj


def helm(coif_mesh, head):
    """A nasal helm over the coif: a steel dome rising to a low point, a riveted band at the brow and a
    nasal down over the nose."""
    steel_material = steel("helm_steel", (0.33, 0.34, 0.36))
    center_y = _head_center_y(head)
    brow = 1.722
    shell = _head_shell("Helm", [coif_mesh], 8, steel_material, center_y, 0.006, lambda angle: brow, 1.80, 1.865)
    _thicken(shell, 0.004)
    tree = _bvh([shell])
    band_rows = []
    for z in (brow - 0.004, brow + 0.026):
        row = []
        for j in range(40):
            angle = 2.0 * math.pi * j / 40
            direction = Vector((math.sin(angle), -math.cos(angle), 0.0))
            center = Vector((0.0, center_y, z))
            row.append(center + direction * ((_outer_radius(tree, center, direction) or 0.1) + 0.003))
        band_rows.append(row)
    band = _grid("helm_band", band_rows, steel_material, closed=True)
    _thicken(band, 0.004)
    parts = [shell, band]
    # Rivets round the band.
    for j in range(10):
        point = band_rows[0][j * 4].lerp(band_rows[1][j * 4], 0.5)
        out = (point - Vector((0.0, center_y, point.z))).normalized()
        parts.append(_sphere(f"rivet{j}", 0.0045, point + out * 0.004, (1.0, 1.0, 1.0), steel_material, 8))
    # The nasal: a tapered bar down the front of the face, clear of the nose.
    front = _outer_radius(_bvh([head]), Vector((0.0, center_y, 1.675)), Vector((0.0, -1.0, 0.0)))
    nose_y = center_y - front - 0.008
    top_y = band_rows[0][0].y
    nasal = _grid("nasal", [[Vector((-0.012, top_y, brow + 0.02)), Vector((0.012, top_y, brow + 0.02))],
                            [Vector((-0.01, nose_y, 1.69)), Vector((0.01, nose_y, 1.69))],
                            [Vector((-0.007, nose_y + 0.004, 1.655)), Vector((0.007, nose_y + 0.004, 1.655))]], steel_material)
    _thicken(nasal, 0.004)
    parts.append(nasal)
    obj = P.join(parts, "Helm")
    return obj


def sallet(head):
    """A sallet: a rounded steel shell sweeping back into a tail over the nape, its visor down over the
    face with an eye slit, and a bevor guarding the chin and throat."""
    steel_material = steel("sallet_steel", (0.31, 0.32, 0.34))
    center_y = _head_center_y(head)

    def lower(angle):
        back = (1.0 - math.cos(angle)) * 0.5      # 0 at the front, 1 at the back
        return 1.652 - 0.05 * back ** 2

    shell = _head_shell("Sallet", [head], 9, steel_material, center_y, 0.03, lower, 1.80, 1.86, slit=(1.693, 1.712, 1.0))
    # The tail flares out over the nape.
    def flare(bm, world, inverse):
        for vertex in bm.verts:
            position = world @ vertex.co
            back = max(0.0, position.y - center_y) / 0.12
            low = _smoothstep(1.66, 1.6, position.z)
            out = Vector((position.x, position.y - center_y, 0.0)).normalized()
            vertex.co = inverse @ (position + out * 0.035 * low * min(back, 1.0))
    _edit(shell, flare)
    _thicken(shell, 0.005)
    # The bevor: a plate round the front of the chin and throat.
    tree = _bvh([head])
    rows = []
    for z in (1.575, 1.6, 1.625, 1.65, 1.668):
        row = []
        for j in range(15):
            angle = -1.75 + 3.5 * j / 14
            direction = Vector((math.sin(angle), -math.cos(angle), 0.0))
            center = Vector((0.0, center_y, z))
            radius = _outer_radius(tree, center, direction) or 0.06
            row.append(center + direction * (radius + 0.03 + 0.012 * (1.668 - z) / 0.09))
        rows.append(row)
    bevor = _grid("bevor", rows, steel_material)
    _face_out(bevor, Vector((0.0, center_y, 1.62)), axis=True)
    _thicken(bevor, 0.005)
    return P.join([shell, bevor], "Sallet")


def _head_center_y(head):
    world = head.matrix_world
    ys = [(world @ vertex.co).y for vertex in head.data.vertices if (world @ vertex.co).z > 1.62]
    return (min(ys) + max(ys)) * 0.5


# --- Body ---------------------------------------------------------------------------------------------

def _skirt(name, proxy_points, top, bottom, clearance, flare, material, arc=None, rings=12, sides=48, center_y=0.03):
    """A skirt falling from height top to bottom round the hips and legs: each ring follows the convex
    outline of the proxy at its height, clearance outside it, flaring out by flare toward the hem.
    arc = (from, to) angles (0 at the front, toward the left, +X) makes a flap instead of a ring."""
    rows = []
    previous = None
    for i in range(rings + 1):
        t = i / rings
        z = top + (bottom - top) * t
        outline = _section(proxy_points, z) or previous
        previous = outline
        center = Vector((0.0, center_y))
        count = sides if arc is None else sides + 1
        row = []
        for j in range(count):
            angle = (2.0 * math.pi * j / sides) if arc is None else arc[0] + (arc[1] - arc[0]) * j / sides
            direction = Vector((math.sin(angle), -math.cos(angle)))
            radius = _section_radius(outline, center, direction) + clearance(t) + flare * t ** 1.4
            row.append(Vector((direction.x * radius, center_y + direction.y * radius, z)))
        rows.append(row)
    obj = _grid(name, rows, material, closed=arc is None)
    _face_out(obj, Vector((0.0, center_y, 0.0)), axis=True)
    return obj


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


def robe(armature, shirt, arms, legs):
    """A long robe of dark red wool: the shirt swelled out, the ranger's sleeves widened into wide ones
    down to the wrists, a skirt to below the knees, and a leather belt with a gold buckle."""
    wool = cloth("robe_wool", (0.24, 0.03, 0.025))
    body = shirt_based("robe_body", shirt, 0.007, wool)
    sleeves = _copy(arms, "robe_sleeves")
    _clean(sleeves)
    # The sleeves only: not the skin, nor the gloves (the ranger's cloth past the wrists).
    skin = [index for index, slot in enumerate(sleeves.material_slots) if slot.material and "Regular" in slot.material.name]
    _delete_faces(sleeves, lambda middle, normal, face: face.material_index in skin or abs(middle.x) > 0.655)
    _swell(sleeves, lambda position: 0.008 + 0.02 * _smoothstep(0.5, 0.7, abs(position.x)))
    sleeves.data.materials.clear()
    sleeves.data.materials.append(wool)
    for polygon in sleeves.data.polygons:
        polygon.material_index = 0
    proxy = _world_geometry([shirt, legs])[0]
    skirt = _skirt("robe_skirt", proxy, 1.07, 0.47, lambda t: 0.012 + 0.02 * t, 0.075, wool)
    _thicken(skirt, 0.004)
    _bind(skirt, armature)
    _set_weights(skirt, _skirt_weights(1.07, 0.47, 0.03))
    belt = _belt("robe_belt", [body], 1.085, 0.04, 0.006, leather("robe_belt", (0.17, 0.09, 0.045)), gold("robe_buckle"))
    for piece in belt:
        _bind(piece, armature)
        _weights_from(piece, body)
    return P.join([body, sleeves, skirt] + belt, "Robe")


def robe_legs(legs):
    """The legs from just above the knees down, worn under the robe instead of the whole legs."""
    obj = _copy(legs, "Robe_Legs")
    _delete_faces(obj, lambda middle, normal, face: middle.z > 0.6)
    return obj


def hauberk(armature, shirt, legs):
    """A hauberk: the shirt swelled out into a shirt of mail with short sleeves, falling to the thighs
    in two flaps (slit front and back, so each follows its leg), belted in leather."""
    rings = mail("hauberk_mail")
    body = shirt_based("hauberk_body", shirt, 0.009, rings)
    proxy = _world_geometry([shirt, legs])[0]
    flaps = []
    for side, arc, extra in ((1.0, (-0.25, math.pi + 0.25), 0.003), (-1.0, (math.pi - 0.25, 2.0 * math.pi + 0.25), 0.0)):
        flap = _skirt("hauberk_flap", proxy, 1.0, 0.68, lambda t, extra=extra: 0.006 + extra + 0.01 * t, 0.045, rings, arc=arc,
                      rings=8, sides=24)
        _thicken(flap, 0.005)
        _bind(flap, armature)
        _set_weights(flap, _skirt_weights(1.0, 0.68, 0.03, side))
        flaps.append(flap)
    belt = _belt("hauberk_belt", [body], 1.075, 0.045, 0.006, leather("hauberk_belt", (0.15, 0.08, 0.04)), steel("hauberk_buckle"))
    for piece in belt:
        _bind(piece, armature)
        _weights_from(piece, body)
    return P.join([body] + flaps + belt, "Hauberk")


def cloak(armature, jerkin, legs):
    """A cloak of grey wool: falling from the shoulders down the back to the knees, flaring away from
    the legs, its hood lying on the back, held at the throat by cords to a gold brooch with a blue
    stone."""
    wool = cloth("cloak_wool", (0.12, 0.12, 0.13))
    points = _world_geometry(jerkin + [legs])[0]
    rows = []
    widest = None
    count = 29
    reach = math.radians(100.0)
    top, bottom = 1.535, 0.6
    for i in range(23):
        v = i / 22
        row = []
        for j in range(count):
            angle = -reach + 2.0 * reach * j / (count - 1)
            z_top = top - 0.045 * (angle / reach) ** 2
            z = z_top + (bottom - z_top) * v
            outline = _section(points, z, 0.015)
            direction = Vector((math.sin(angle), math.cos(angle)))
            radius = _section_radius(outline, Vector((0.0, 0.02)), direction) if outline else 0.0
            row.append([angle, z, radius])
        # It falls from the widest it has been: it doesn't follow the waist back in.
        if widest is not None:
            for k in range(count):
                row[k][2] = max(row[k][2], widest[k] * 0.995)
        widest = [entry[2] for entry in row]
        rows.append([Vector((math.sin(a) * (r + 0.014 + 0.17 * v ** 1.6), 0.02 + math.cos(a) * (r + 0.014 + 0.17 * v ** 1.6), z))
                     for a, z, r in row])
    cape = _grid("cloak_cape", rows, wool)
    _face_out(cape, Vector((0.0, 0.02, 0.0)), axis=True)
    _thicken(cape, 0.006)

    def cape_weights(position):
        angle = math.atan2(position.x, position.y - 0.02)
        z = position.z
        weights = {"spine_03": _smoothstep(1.25, 1.38, z), "spine_02": _smoothstep(1.1, 1.25, z) * (1.0 - _smoothstep(1.25, 1.38, z)),
                   "spine_01": _smoothstep(0.95, 1.1, z) * (1.0 - _smoothstep(1.1, 1.25, z)), "pelvis": 1.0 - _smoothstep(0.95, 1.1, z)}
        shoulder = 0.5 * _smoothstep(0.9, 1.5, abs(angle)) * _smoothstep(1.42, 1.5, z)
        if shoulder > 0.0:
            weights["clavicle_l" if angle > 0.0 else "clavicle_r"] = shoulder
        low = 0.3 * _smoothstep(0.85, 0.6, z) * _smoothstep(0.1, 0.8, abs(math.sin(angle)))
        if low > 0.0:
            weights["thigh_l" if angle > 0.0 else "thigh_r"] = low
            weights["pelvis"] = weights.get("pelvis", 0.0) * (1.0 - low)
        return weights
    _bind(cape, armature)
    _set_weights(cape, cape_weights)
    body_tree = _bvh(jerkin)
    back = _outer_radius(body_tree, Vector((0.0, 0.02, 1.43)), Vector((0.0, 1.0, 0.0))) or 0.12
    hood = _sphere("cloak_hood", 1.0, (0.0, 0.02 + back + 0.05, 1.43), (0.13, 0.055, 0.1), wool)
    front = _outer_radius(body_tree, Vector((0.0, 0.02, 1.5)), Vector((0.0, -1.0, 0.0))) or 0.1
    brooch_at = Vector((0.0, 0.02 - front - 0.008, 1.5))
    brooch = _lathe("cloak_brooch", [(-0.004, 0.0), (-0.004, 0.024), (0.004, 0.022), (0.005, 0.0)], 20, gold("cloak_gold"),
                    caps=True)
    for vertex in brooch.data.vertices:
        x, y, z = vertex.co
        vertex.co = Vector((x, -z, y)) + brooch_at
    stone = _sphere("cloak_stone", 0.011, brooch_at + Vector((0.0, -0.006, 0.0)), (1.0, 0.6, 1.0), gem("cloak_gem", (0.05, 0.25, 0.9)))
    cords = []
    cord_leather = leather("cloak_cord", (0.12, 0.07, 0.035))
    for corner in (rows[0][0], rows[0][-1]):
        bend = corner.lerp(brooch_at, 0.5) + Vector((0.0, -0.03, 0.02))
        # A curve from the cape's corner over the shoulder's front to the brooch.
        curve = [corner.lerp(bend, s).lerp(bend.lerp(brooch_at, s), s) for s in (k / 8 for k in range(9))]
        cords.append(_tube("cloak_cord", curve, 0.004, cord_leather, 6))
    extras = [hood, brooch, stone] + cords
    for piece in extras:
        _bind(piece, armature)
        _weights_from(piece, jerkin[0])
    return P.join([cape] + extras, "Cloak")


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


def sabatons(boots):
    """Steel boots: the ranger's boots swelled a little and made of banded steel, the lames running
    round the leg and foot."""
    obj = _copy(boots, "Sabatons")
    _clean(obj)
    _swell(obj, lambda position: 0.004)
    obj.data.materials.clear()
    obj.data.materials.append(steel("sabatons_steel", (0.3, 0.31, 0.33), bands=38.0))
    for polygon in obj.data.polygons:
        polygon.material_index = 0
    return obj


def treads(wraps):
    """Light shoes: the peasant's foot wraps in the pack's second, darker colors."""
    obj = _copy(wraps, "Treads")
    colors = bpy.data.images.load(PEASANT_COLORS_2, check_existing=True)
    materials = []
    for slot in obj.material_slots:
        material = slot.material.copy()
        material.name = "MI_Peasant_Treads"
        for node in material.node_tree.nodes:
            if node.type == 'TEX_IMAGE' and node.image and "BaseColor" in node.image.name:
                node.image = colors
        materials.append(material)
    for slot, material in zip(obj.material_slots, materials):
        slot.material = material
    return obj


# --- Baking -------------------------------------------------------------------------------------------

def bake(obj, size, metallic, roughness):
    """Bakes the object's painted materials into one texture (saved under BUILD) on fresh UVs and
    gives it a single plain material wearing it."""
    armature = obj.parent
    armature.data.pose_position = 'REST'
    bpy.context.view_layer.update()
    mesh = obj.data
    while mesh.uv_layers:
        mesh.uv_layers.remove(mesh.uv_layers[0])
    mesh.uv_layers.new(name="UVMap")
    P.unwrap(obj, margin=0.008)
    image = bpy.data.images.new(obj.name + "_color", size, size, alpha=False)
    for slot in obj.material_slots:
        nodes = slot.material.node_tree.nodes
        node = nodes.new('ShaderNodeTexImage')
        node.image = image
        nodes.active = node
    P.select_only(obj)
    bpy.ops.object.bake(type='EMIT', margin=6, use_clear=True)
    os.makedirs(BUILD, exist_ok=True)
    image.filepath_raw = os.path.join(BUILD, obj.name + "_color.png")
    image.file_format = 'PNG'
    image.save()
    final = bpy.data.materials.new("Gear_" + obj.name)
    final.use_nodes = True
    principled = final.node_tree.nodes.get('Principled BSDF')
    texture = final.node_tree.nodes.new('ShaderNodeTexImage')
    texture.image = image
    final.node_tree.links.new(texture.outputs['Color'], principled.inputs['Base Color'])
    principled.inputs['Metallic'].default_value = metallic
    principled.inputs['Roughness'].default_value = roughness
    mesh.materials.clear()
    mesh.materials.append(final)
    for polygon in mesh.polygons:
        polygon.material_index = 0
    armature.data.pose_position = 'POSE'


# --- All of it ----------------------------------------------------------------------------------------

def trim_collar(jerkin_body):
    """Cuts the strip of the jerkin's inner collar that rises up the back of the neck: the hood hid it,
    but with bare hair it showed as a tag on the nape."""
    _delete_faces(jerkin_body, lambda middle, normal, face: middle.z > 1.555 and middle.y > 0.035 and abs(middle.x) < 0.05)


def add_gear(armature, baked=True):
    """Builds every piece onto the hero (build_hero's armature with the ranger outfit and the head) and,
    if baked, bakes the painted ones; returns the new objects."""
    meshes = {obj.name: obj for obj in armature.children if obj.type == 'MESH'}
    armature.data.pose_position = 'REST'
    bpy.context.view_layer.update()
    shirt = _import_part(PARTS % "Male_Peasant_Body", armature, "Shirt")
    wraps = _import_part(PARTS % "Male_Peasant_Feet", armature, "Wraps")
    head = meshes["Head"]
    jerkin = [meshes[name] for name in JERKIN]
    trim_collar(meshes["Male_Ranger_Body"])
    new = [shirt, wraps, treads(wraps), robe_legs(meshes[LEGS])]
    new += hair(armature, meshes["Eyebrows"])
    armature.data.pose_position = 'REST'
    bpy.context.view_layer.update()
    coif_mesh = coif(meshes["Male_Ranger_Head_Hood"], head)
    painted = [coif_mesh, helm(coif_mesh, head), sallet(head),
               robe(armature, shirt, meshes["Male_Ranger_Arms"], meshes["Male_Ranger_Legs"]),
               hauberk(armature, shirt, meshes["Male_Ranger_Legs"]),
               cloak(armature, jerkin, meshes["Male_Ranger_Legs"]),
               greaves(armature, meshes["Male_Ranger_Feet_Boots"]), sabatons(meshes["Male_Ranger_Feet_Boots"])]
    for obj in painted:
        if obj.parent is not armature:
            world = obj.matrix_world.copy()
            obj.parent = armature
            obj.matrix_world = world
        if not any(modifier.type == 'ARMATURE' for modifier in obj.modifiers):
            modifier = obj.modifiers.new("Armature", 'ARMATURE')
            modifier.object = armature
        else:
            for modifier in obj.modifiers:
                if modifier.type == 'ARMATURE':
                    modifier.object = armature
        if obj.name in ("Helm", "Sallet") and not obj.vertex_groups:
            _set_weights(obj, lambda position: {"Head": 1.0})
    armature.data.pose_position = 'POSE'
    if baked:
        P.setup_cycles(24)
        for obj in painted:
            metallic, roughness = FINISH[obj.name]
            bake(obj, TEXTURE_SIZES[obj.name], metallic, roughness)
    return new + painted


def show(armature, worn):
    """Shows the meshes of the worn bases ({slot: base}) and hides the rest of each slot's (renders)."""
    meshes = {obj.name: obj for obj in armature.children if obj.type == 'MESH'}
    for slot, looks in LOOKS.items():
        shown = looks.get(worn.get(slot, ""), looks[""])
        for names in looks.values():
            for name in names:
                if name in meshes:
                    meshes[name].hide_render = name not in shown
                    meshes[name].hide_viewport = name not in shown
