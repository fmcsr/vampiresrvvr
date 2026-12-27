"""The hand-painted art pipeline: chunky shapes, a procedural "painted" material, baking it into
textures and exporting a piece as .glb for Godot. Runs inside Blender (5.2) in background mode;
see art/README.md.

The look: soft blobs of color like broad brush work, painted chips with darker grout and a few
dark cracks, lighter and warmer tops, cooler and darker feet, colored shadows in the crevices and
worn edges that catch the light. It all goes into one texture per piece, so the game only
needs a plain textured material."""
import math
import os

import bmesh
import bpy
from mathutils import Euler, Vector

from stamp import stamp

TAU = math.tau

# Palettes (see docs/art/style-guide.md). dark, mid, light: base colors; shadow: the tint of
# crevices and cracks; edge: worn edges and chip rims; scale: color blobs per metre; chips:
# painted chips per metre (0 for none); cracks: 0..1, how many chip borders crack; ripples:
# sand ripples per metre (0 for none); top_light: how much faces looking up are lightened;
# edge_strength; ao_distance (m); z: (low, high) of the top-to-bottom gradient (m).
SANDSTONE = {
    'dark': (0.50, 0.30, 0.16), 'mid': (0.86, 0.60, 0.34), 'light': (0.98, 0.84, 0.55),
    'shadow': (0.46, 0.30, 0.52), 'edge': (1.0, 0.93, 0.70), 'scale': 0.9, 'chips': 1.2, 'cracks': 0.35,
    'ripples': 0.0, 'top_light': 0.2, 'edge_strength': 1.0, 'ao_distance': 0.8, 'z': (0.0, 4.0),
}
DARK_STONE = {
    'dark': (0.15, 0.13, 0.16), 'mid': (0.29, 0.27, 0.31), 'light': (0.44, 0.42, 0.44),
    'shadow': (0.30, 0.22, 0.42), 'edge': (0.74, 0.69, 0.62), 'scale': 1.2, 'chips': 1.3, 'cracks': 0.6,
    'ripples': 0.0, 'top_light': 0.12, 'edge_strength': 1.0, 'ao_distance': 0.4, 'z': (-0.25, 0.3),
}
ROCK = {
    'dark': (0.30, 0.22, 0.22), 'mid': (0.56, 0.44, 0.38), 'light': (0.80, 0.68, 0.52),
    'shadow': (0.34, 0.24, 0.55), 'edge': (1.0, 0.90, 0.72), 'scale': 1.5, 'chips': 1.5, 'cracks': 0.3,
    'ripples': 0.0, 'top_light': 0.2, 'edge_strength': 1.0, 'ao_distance': 0.5, 'z': (0.0, 1.2),
}
TERRACOTTA = {
    'dark': (0.36, 0.14, 0.09), 'mid': (0.70, 0.33, 0.18), 'light': (0.90, 0.55, 0.32),
    'shadow': (0.30, 0.16, 0.42), 'edge': (1.0, 0.82, 0.58), 'scale': 1.4, 'chips': 0.0, 'cracks': 0.0,
    'ripples': 0.0, 'top_light': 0.18, 'edge_strength': 0.9, 'ao_distance': 0.4, 'z': (0.0, 1.2),
}
BRONZE = {
    'dark': (0.16, 0.10, 0.07), 'mid': (0.42, 0.28, 0.14), 'light': (0.72, 0.56, 0.30),
    'shadow': (0.10, 0.18, 0.22), 'edge': (0.98, 0.86, 0.52), 'scale': 2.0, 'chips': 0.0, 'cracks': 0.0,
    'ripples': 0.0, 'top_light': 0.2, 'edge_strength': 1.0, 'ao_distance': 0.4, 'z': (0.0, 1.4),
}
BONE = {
    'dark': (0.48, 0.40, 0.29), 'mid': (0.80, 0.74, 0.60), 'light': (0.96, 0.92, 0.80),
    'shadow': (0.30, 0.22, 0.38), 'edge': (1.0, 0.97, 0.88), 'scale': 7.0, 'chips': 0.0, 'cracks': 0.0,
    'ripples': 0.0, 'top_light': 0.15, 'edge_strength': 0.8, 'ao_distance': 0.06, 'z': (0.0, 1.9),
}
OLD_BONE = {
    'dark': (0.30, 0.22, 0.17), 'mid': (0.58, 0.47, 0.36), 'light': (0.78, 0.68, 0.54),
    'shadow': (0.26, 0.16, 0.30), 'edge': (0.95, 0.86, 0.70), 'scale': 7.0, 'chips': 0.0, 'cracks': 0.0,
    'ripples': 0.0, 'top_light': 0.12, 'edge_strength': 0.8, 'ao_distance': 0.06, 'z': (0.0, 1.9),
}
IRON = {
    'dark': (0.10, 0.10, 0.12), 'mid': (0.30, 0.30, 0.33), 'light': (0.55, 0.55, 0.58),
    'shadow': (0.22, 0.12, 0.10), 'edge': (0.85, 0.85, 0.88), 'scale': 5.0, 'chips': 0.0, 'cracks': 0.0,
    'ripples': 0.0, 'top_light': 0.15, 'edge_strength': 1.0, 'ao_distance': 0.05, 'z': (0.0, 1.9),
}
GOLD = {
    'dark': (0.36, 0.22, 0.06), 'mid': (0.82, 0.6, 0.2), 'light': (1.0, 0.86, 0.45),
    'shadow': (0.3, 0.14, 0.1), 'edge': (1.0, 0.95, 0.7), 'scale': 4.0, 'chips': 0.0, 'cracks': 0.0,
    'ripples': 0.0, 'top_light': 0.25, 'edge_strength': 1.0, 'ao_distance': 0.05, 'z': (0.0, 1.9),
}
SAND = {
    'dark': (0.62, 0.38, 0.21), 'mid': (0.86, 0.62, 0.36), 'light': (0.98, 0.83, 0.56),
    'shadow': (0.55, 0.38, 0.55), 'edge': (1.0, 0.95, 0.8), 'scale': 0.22, 'chips': 0.0, 'cracks': 0.0,
    'ripples': 0.75, 'top_light': 0.0, 'edge_strength': 0.0, 'ao_distance': 1.2, 'z': (-0.4, 0.9),
}


# --- Scene -----------------------------------------------------------------------------------

def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def clear_objects():
    for obj in list(bpy.data.objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    for mesh in list(bpy.data.meshes):
        bpy.data.meshes.remove(mesh)
    for material in list(bpy.data.materials):
        bpy.data.materials.remove(material)
    for image in list(bpy.data.images):
        bpy.data.images.remove(image)
    bpy.context.view_layer.update()


def select_only(obj):
    for other in bpy.context.scene.objects:
        other.select_set(False)
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj


def mesh_object(name, bm):
    mesh = bpy.data.meshes.new(name)
    bm.normal_update()
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def apply_modifiers(obj):
    select_only(obj)
    for modifier in list(obj.modifiers):
        bpy.ops.object.modifier_apply(modifier=modifier.name)


def bevel(obj, width=0.05, segments=2, angle=35.0):
    modifier = obj.modifiers.new("Bevel", 'BEVEL')
    modifier.width = width
    modifier.segments = segments
    modifier.limit_method = 'ANGLE'
    modifier.angle_limit = math.radians(angle)
    apply_modifiers(obj)


def join(objects, name):
    """Joins the objects into the first one, keeping their placements."""
    select_only(objects[0])
    for obj in objects[1:]:
        obj.select_set(True)
    bpy.ops.object.join()
    joined = bpy.context.view_layer.objects.active
    joined.name = name
    joined.data.name = name
    return joined


def bake_transform(obj):
    """Applies location, rotation and scale, so the mesh sits where the object did and the
    object's origin is the world origin (the piece's pivot)."""
    select_only(obj)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)


def flat_shade(obj):
    for polygon in obj.data.polygons:
        polygon.use_smooth = False


def place(obj, location=(0, 0, 0), rotation=(0, 0, 0)):
    obj.location = location
    obj.rotation_euler = Euler(rotation)
    return obj


# --- Shapes ----------------------------------------------------------------------------------

def jittered(rng, amount):
    return Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-1, 1))) * amount


def block(name, half, rng, jitter=0.04, bevel_width=0.06, segments=1, location=(0, 0, 0), rotation=(0, 0, 0)):
    """A chunky stone block: a box (half extents) whose corners are pushed around a little, then
    bevelled (one segment: a chamfer)."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=2.0)
    for vert in bm.verts:
        vert.co = Vector((vert.co.x * half[0], vert.co.y * half[1], vert.co.z * half[2])) + jittered(rng, jitter)
    obj = mesh_object(name, bm)
    if bevel_width > 0.0:
        bevel(obj, bevel_width, segments)
    return place(obj, location, rotation)


def lathe(name, rng, profile, sides=10, jitter=0.02, bevel_width=0.0, location=(0, 0, 0), cap_top=True,
          jagged_top=0.0):
    """A round piece turned from a profile: [(height, radius)] from the bottom up. The rings wobble
    a little; jagged_top drops the top ring unevenly (a broken rim)."""
    bm = bmesh.new()
    rings = []
    last = len(profile) - 1
    for index, (height, radius) in enumerate(profile):
        ring = []
        for k in range(sides):
            angle = TAU * k / sides + rng.uniform(-0.05, 0.05)
            r = radius * (1.0 + rng.uniform(-jitter, jitter))
            z = height
            if index == last and jagged_top > 0.0:
                z -= rng.uniform(0.0, jagged_top)
            ring.append(bm.verts.new((r * math.cos(angle), r * math.sin(angle), z)))
        rings.append(ring)
    for level in range(len(rings) - 1):
        for k in range(sides):
            a, b = rings[level][k], rings[level][(k + 1) % sides]
            c, d = rings[level + 1][(k + 1) % sides], rings[level + 1][k]
            bm.faces.new((a, b, c, d))
    bm.faces.new(list(reversed(rings[0])))
    if cap_top:
        bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    obj = mesh_object(name, bm)
    if bevel_width > 0.0:
        bevel(obj, bevel_width, 1, 40.0)
    return place(obj, location)


def drum(name, rng, height, radius_bottom, radius_top, sides=9, levels=4, bulge=0.05, jitter=0.035,
         broken_top=0.0, location=(0, 0, 0)):
    """A column shaft: tapered, bulging a little in the middle, never quite round. broken_top
    drops the top ring unevenly by up to that much, for a snapped-off column."""
    profile = []
    for level in range(levels + 1):
        t = level / levels
        profile.append((height * t, radius_bottom + (radius_top - radius_bottom) * t + bulge * math.sin(math.pi * t)))
    obj = lathe(name, rng, profile, sides, jitter, 0.0, location, True, broken_top)
    bevel(obj, 0.05, 2, 40.0)
    return obj


def rock(name, rng, size, location=(0, 0, 0), flatten=0.35, squash=(0.8, 1.3, 0.6, 0.95)):
    """A faceted rock: a coarse sphere squashed and pushed around, flat underneath."""
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=1, radius=1.0)
    low, high, low_z, high_z = squash
    scale = Vector((rng.uniform(low, high), rng.uniform(low, high), rng.uniform(low_z, high_z)))
    for vert in bm.verts:
        co = Vector((vert.co.x * scale.x, vert.co.y * scale.y, vert.co.z * scale.z)) + jittered(rng, 0.18)
        co.z = max(co.z, -flatten)
        vert.co = co * size
    obj = mesh_object(name, bm)
    bevel(obj, 0.03 * size, 1, 50.0)
    obj.rotation_euler = Euler((0, 0, rng.uniform(0, TAU)))
    obj.location = location
    return obj


# --- The painted material --------------------------------------------------------------------

def _enabled(sockets, kind):
    return [socket for socket in sockets if socket.enabled and socket.type == kind]


class Painter:
    """Builds a material node tree that ends in an Emission shader, so baking captures the color
    exactly as painted."""

    def __init__(self, name, local_occlusion):
        self.material = bpy.data.materials.new(name)
        self.material.use_nodes = True
        self.nodes = self.material.node_tree.nodes
        self.links = self.material.node_tree.links
        self.nodes.clear()
        self.coords = self.nodes.new('ShaderNodeTexCoord')
        self.geometry = self.nodes.new('ShaderNodeNewGeometry')
        self.local_occlusion = local_occlusion

    def link(self, output, socket):
        self.links.new(output, socket)

    def rgb(self, color):
        node = self.nodes.new('ShaderNodeRGB')
        node.outputs[0].default_value = (*color, 1.0)
        return node.outputs[0]

    def _mapped(self, stretch):
        mapping = self.nodes.new('ShaderNodeMapping')
        mapping.inputs['Scale'].default_value = stretch
        self.link(self.coords.outputs['Object'], mapping.inputs['Vector'])
        return mapping.outputs['Vector']

    def noise(self, scale, detail=3.0, roughness=0.55, distortion=0.3, stretch=(1.0, 1.0, 1.0)):
        node = self.nodes.new('ShaderNodeTexNoise')
        node.inputs['Scale'].default_value = scale
        node.inputs['Detail'].default_value = detail
        node.inputs['Roughness'].default_value = roughness
        node.inputs['Distortion'].default_value = distortion
        self.link(self._mapped(stretch), node.inputs['Vector'])
        return node.outputs['Fac']

    def voronoi(self, scale, feature, randomness=1.0):
        node = self.nodes.new('ShaderNodeTexVoronoi')
        node.feature = feature
        node.inputs['Scale'].default_value = scale
        node.inputs['Randomness'].default_value = randomness
        self.link(self._mapped((1.0, 1.0, 1.0)), node.inputs['Vector'])
        return node

    def gray(self, color):
        node = self.nodes.new('ShaderNodeRGBToBW')
        self.link(color, node.inputs['Color'])
        return node.outputs['Val']

    def ripples(self, scale, distortion):
        node = self.nodes.new('ShaderNodeTexWave')
        node.wave_type = 'BANDS'
        node.bands_direction = 'Y'
        node.wave_profile = 'SIN'
        node.inputs['Scale'].default_value = scale
        node.inputs['Distortion'].default_value = distortion
        node.inputs['Detail'].default_value = 1.0
        self.link(self.coords.outputs['Object'], node.inputs['Vector'])
        return node.outputs['Fac']

    def ramp(self, factor, stops):
        """stops: [(position, (r, g, b))] in order."""
        node = self.nodes.new('ShaderNodeValToRGB')
        elements = node.color_ramp.elements
        while len(elements) < len(stops):
            elements.new(0.5)
        for element, (position, color) in zip(elements, stops):
            element.position = position
            element.color = (*color, 1.0)
        self.link(factor, node.inputs['Fac'])
        return node.outputs['Color']

    def map_range(self, value, from_min, from_max, to_min=0.0, to_max=1.0):
        node = self.nodes.new('ShaderNodeMapRange')
        node.clamp = True
        node.inputs['From Min'].default_value = from_min
        node.inputs['From Max'].default_value = from_max
        node.inputs['To Min'].default_value = to_min
        node.inputs['To Max'].default_value = to_max
        self.link(value, node.inputs['Value'])
        return node.outputs['Result']

    def math(self, operation, a, b=None):
        node = self.nodes.new('ShaderNodeMath')
        node.operation = operation
        node.use_clamp = operation in ('MULTIPLY', 'SUBTRACT', 'ADD')
        for socket, operand in zip(node.inputs, (a, b)):
            if operand is None:
                continue
            if isinstance(operand, (int, float)):
                socket.default_value = operand
            else:
                self.link(operand, socket)
        return node.outputs[0]

    def mix(self, blend, factor, a, b):
        node = self.nodes.new('ShaderNodeMix')
        node.data_type = 'RGBA'
        node.blend_type = blend
        factor_socket = [s for s in node.inputs if s.enabled and s.name == 'Factor'][0]
        if isinstance(factor, (int, float)):
            factor_socket.default_value = factor
        else:
            self.link(factor, factor_socket)
        color_a, color_b = _enabled(node.inputs, 'RGBA')
        self.link(a, color_a)
        self.link(b, color_b)
        return _enabled(node.outputs, 'RGBA')[0]

    def axis(self, vector, name):
        separate = self.nodes.new('ShaderNodeSeparateXYZ')
        self.link(vector, separate.inputs[0])
        return separate.outputs[name]

    def occlusion(self, distance):
        node = self.nodes.new('ShaderNodeAmbientOcclusion')
        node.samples = 16
        node.only_local = self.local_occlusion
        node.inputs['Distance'].default_value = distance
        return node.outputs['AO']

    def edges(self, radius, sharpness):
        """1 on bevelled edges and corners, 0 on flat faces."""
        bevel_node = self.nodes.new('ShaderNodeBevel')
        bevel_node.samples = 8
        bevel_node.inputs['Radius'].default_value = radius
        dot = self.nodes.new('ShaderNodeVectorMath')
        dot.operation = 'DOT_PRODUCT'
        self.link(bevel_node.outputs['Normal'], dot.inputs[0])
        self.link(self.geometry.outputs['Normal'], dot.inputs[1])
        return self.map_range(self.math('SUBTRACT', 1.0, dot.outputs['Value']), 0.0, sharpness)

    def finish(self, color):
        emission = self.nodes.new('ShaderNodeEmission')
        self.link(color, emission.inputs['Color'])
        output = self.nodes.new('ShaderNodeOutputMaterial')
        self.link(emission.outputs['Emission'], output.inputs['Surface'])
        return self.material


def painted(name, palette, local_occlusion=True):
    """A painted material from a palette (see the palettes at the top). local_occlusion: crevice
    shadows come from the piece itself only, as kit pieces must look right wherever they stand."""
    p = Painter(name, local_occlusion)
    # Soft blobs of color: smooth, low-detail, like broad brush work.
    blobs = p.noise(palette['scale'], detail=0.6, roughness=0.5, distortion=0.25)
    color = p.ramp(blobs, [(0.36, palette['dark']), (0.5, palette['mid']), (0.64, palette['light'])])
    if palette['chips'] > 0.0:
        # Painted chips: each cell gets its own shade, darker grout along its border and, here
        # and there, a dark crack.
        cells = p.voronoi(palette['chips'], 'F1', 0.9)
        shade = p.ramp(p.gray(cells.outputs['Color']), [(0.0, (0.74, 0.7, 0.76)), (1.0, (1.0, 0.97, 0.92))])
        color = p.mix('MULTIPLY', 1.0, color, shade)
        borders = p.voronoi(palette['chips'], 'DISTANCE_TO_EDGE', 0.9).outputs['Distance']
        grout = p.math('MULTIPLY', p.map_range(borders, 0.06, 0.015), 0.3)
        color = p.mix('MIX', grout, color, p.mix('MULTIPLY', 1.0, color, p.rgb(palette['shadow'])))
        crack_mask = p.map_range(p.noise(palette['chips'] * 0.6, detail=0.0), 1.0 - palette['cracks'] * 0.5, 1.0)
        crack = p.math('MULTIPLY', p.map_range(borders, 0.035, 0.012), crack_mask)
        color = p.mix('MIX', crack, color, p.rgb(palette['shadow']))
    if palette['ripples'] > 0.0:
        # Wind ripples: a light crest and a shadowed trough, plus a scatter of dark pebbles.
        crest = p.ramp(p.ripples(palette['ripples'], 7.0), [(0.0, (0.92, 0.88, 0.92)), (0.7, (1.0, 1.0, 1.0)), (1.0, (1.0, 0.98, 0.93))])
        color = p.mix('MULTIPLY', 1.0, color, crest)
        pebble = p.map_range(p.voronoi(9.0, 'F1', 1.0).outputs['Distance'], 0.09, 0.05)
        color = p.mix('MIX', p.math('MULTIPLY', pebble, 0.7), color, p.rgb(palette['shadow']))
    # Lighter and warmer on top, darker and cooler at the feet.
    low, high = palette['z']
    height = p.map_range(p.axis(p.geometry.outputs['Position'], 'Z'), low, high)
    gradient = p.ramp(height, [(0.0, (0.58, 0.5, 0.56)), (0.5, (0.9, 0.86, 0.82)), (1.0, (1.0, 0.95, 0.85))])
    color = p.mix('MULTIPLY', 1.0, color, gradient)
    # A painted top light: faces that look up are lighter, whatever lights the scene.
    top = p.math('MULTIPLY', p.map_range(p.axis(p.geometry.outputs['Normal'], 'Z'), 0.2, 0.95), palette['top_light'])
    color = p.mix('SCREEN', top, color, p.rgb(palette['light']))
    # Colored shadows in the crevices.
    occlusion = p.math('POWER', p.occlusion(palette['ao_distance']), 2.0)
    color = p.mix('MIX', occlusion, p.mix('MULTIPLY', 1.0, color, p.rgb(palette['shadow'])), color)
    # Worn edges catch the light; crevices don't.
    wear = p.math('MULTIPLY', p.math('MULTIPLY', p.edges(0.09, 0.25), occlusion), palette['edge_strength'])
    color = p.mix('MIX', wear, color, p.rgb(palette['edge']))
    return p.finish(color)


def glow(name, color, strength):
    """A plain glowing material (coals, embers), exported as glTF emission."""
    material = bpy.data.materials.new(name)
    material.use_nodes = True
    principled = material.node_tree.nodes.get('Principled BSDF')
    principled.inputs['Base Color'].default_value = (*color, 1.0)
    principled.inputs['Emission Color'].default_value = (*color, 1.0)
    principled.inputs['Emission Strength'].default_value = strength
    return material


# --- Baking and export -----------------------------------------------------------------------

def setup_cycles(samples=48):
    # Blender writes where the .blend lies on this computer, the date and more into every picture it saves; these go
    # into the game and the public repository.
    for note in ("filename", "date", "time", "render_time", "frame", "camera", "scene", "hostname", "memory"):
        setattr(bpy.context.scene.render, "use_stamp_" + note, False)
    scene = bpy.context.scene
    scene.render.engine = 'CYCLES'
    preferences = bpy.context.preferences.addons['cycles'].preferences
    preferences.compute_device_type = 'METAL'
    preferences.get_devices()
    for device in preferences.devices:
        device.use = device.type == 'METAL'
    scene.cycles.device = 'GPU'
    scene.cycles.samples = samples


def unwrap(obj, margin=0.02):
    select_only(obj)
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.uv.smart_project(angle_limit=math.radians(66.0), island_margin=margin)
    bpy.ops.object.mode_set(mode='OBJECT')


def bake(obj, size, folder):
    """Bakes the object's painted material into an image (saved in folder) and swaps in a plain
    textured material, which is what the glTF export and Godot get."""
    unwrap(obj)
    image = bpy.data.images.new(obj.name + "_paint", size, size, alpha=False)
    material = obj.active_material
    node = material.node_tree.nodes.new('ShaderNodeTexImage')
    node.image = image
    material.node_tree.nodes.active = node
    select_only(obj)
    bpy.ops.object.bake(type='EMIT', margin=8, use_clear=True)
    image.filepath_raw = os.path.join(folder, f"{obj.name}_paint.png")
    image.file_format = 'PNG'
    image.save()
    baked = bpy.data.materials.new(obj.name)
    baked.use_nodes = True
    principled = baked.node_tree.nodes.get('Principled BSDF')
    texture = baked.node_tree.nodes.new('ShaderNodeTexImage')
    texture.image = image
    baked.node_tree.links.new(texture.outputs['Color'], principled.inputs['Base Color'])
    principled.inputs['Roughness'].default_value = 1.0
    principled.inputs['Specular IOR Level'].default_value = 0.0
    obj.data.materials.clear()
    obj.data.materials.append(baked)
    return image


def export_gltf(objects, path):
    """Exports the objects as a .gltf with its .bin and textures beside it (Godot then imports the
    texture once, as its own file)."""
    for other in bpy.context.scene.objects:
        other.select_set(other in objects)
    bpy.ops.export_scene.gltf(filepath=path, export_format='GLTF_SEPARATE', use_selection=True, export_apply=True,
            export_yup=True)
    stamp(path)
