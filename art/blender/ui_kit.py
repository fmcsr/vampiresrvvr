"""The interface kit: ornate frames, item slots, buttons, dividers and the HUD's orbs, modelled and
lit in Blender and rendered from straight above, so the game's menus get real metal (or stone) with
bevels catching the light instead of flat lines. The pieces are built from profiles (a frame is its
cross-section swept around a rectangle, with an ornament on each corner) and dressed in one of the
STYLES' materials.

blender --background --factory-startup --python art/blender/ui_kit.py -- --kit [piece ...]
blender --background --factory-startup --python art/blender/ui_kit.py -- --mockup <folder> [style ...]
--kit renders the kit (KIT_STYLE; every piece in PIECES, or the ones named) into ui/kit/ and writes
ui/kit/kit.json, the pieces' sizes and nine-patch margins the game draws them with (KitFrame).
--mockup renders a sample of each style (a panel with a title, item slots, a button and the health
orb) into <folder>/ui_<style>.png, to choose a style from.
"""
import json
import math
import os
import sys

import bmesh
import bpy
from mathutils import Euler, Vector

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import painted as P  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
TITLE_FONT = os.path.join(ROOT, "ui", "fonts", "Cinzel-Variable.ttf")

# Each style: the metal (or stone) of the frames, the accent stones set in them, the panel's
# backing and the title's color. Colors are linear RGB.
STYLES = {
    # Blackened iron worn silver at the edges, blood-red stones: Diablo IV's grim look.
    "iron": {"base": (0.02, 0.019, 0.019), "worn": (0.2, 0.195, 0.19), "metallic": 1.0, "roughness": 0.4,
             "grime": (0.004, 0.003, 0.003), "gem": (0.16, 0.005, 0.003), "gem_glow": 1.1,
             "backing": (0.0045, 0.0038, 0.0035), "title": (0.78, 0.56, 0.32), "ornament": "thorns",
             "button": (0.05, 0.006, 0.004)},
    # Aged gold over bronze, dark in the grooves, blue stones: Diablo III's ornate look.
    "gold": {"base": (0.26, 0.16, 0.06), "worn": (0.62, 0.46, 0.22), "metallic": 1.0, "roughness": 0.36,
             "grime": (0.02, 0.012, 0.005), "gem": (0.03, 0.1, 0.4), "gem_glow": 2.0,
             "backing": (0.005, 0.004, 0.0035), "title": (0.95, 0.76, 0.44), "ornament": "curls",
             "button": (0.045, 0.02, 0.006)},
    # Carved grey stone, chipped and dusty, a dull ember in the corners: Diablo II's stone.
    "stone": {"base": (0.05, 0.046, 0.042), "worn": (0.14, 0.13, 0.115), "metallic": 0.0, "roughness": 0.9,
              "grime": (0.008, 0.007, 0.006), "gem": (0.4, 0.09, 0.015), "gem_glow": 1.6,
              "backing": (0.006, 0.0055, 0.005), "title": (0.74, 0.66, 0.52), "ornament": "blocks",
              "button": (0.04, 0.03, 0.022)},
}

# A frame's cross-section from its outer edge inward: (inset, height), in units (1 unit = 100 px
# in the renders). An outer bead, a groove and an inner bead, falling to the panel.
FRAME_PROFILE = [(0.0, 0.0), (0.015, 0.07), (0.045, 0.12), (0.08, 0.1), (0.1, 0.065), (0.12, 0.07),
                 (0.145, 0.11), (0.175, 0.12), (0.205, 0.085), (0.225, 0.03), (0.235, 0.0)]
SLOT_PROFILE = [(0.0, 0.0), (0.01, 0.045), (0.03, 0.06), (0.05, 0.045), (0.065, 0.0), (0.075, -0.03)]


# --- Geometry ---------------------------------------------------------------------------------------

def _crisp(points, size=0.012):
    """Each corner of a closed outline split in two, size apart along its edges, so subdivision
    rounds only its very tip and the outline keeps its shape."""
    crisp = []
    count = len(points)
    for i in range(count):
        here = Vector(points[i])
        before = Vector(points[i - 1])
        after = Vector(points[(i + 1) % count])
        crisp.append(tuple(here + (before - here).normalized() * size))
        crisp.append(tuple(here + (after - here).normalized() * size))
    return crisp


def frame_ring(name, width, height, profile, corner_cut=0.0):
    """A rectangular frame: profile (inset, height) swept around a width x height rectangle centered
    at the origin, mitered at the corners. corner_cut bevels the outer corners off (an octagon)."""
    bm = bmesh.new()
    loops = []
    for inset, z in profile:
        half_w = width / 2.0 - inset
        half_h = height / 2.0 - inset
        # Every loop needs the same number of corners, so a cut never shrinks away to nothing.
        cut = max(corner_cut - inset * 0.4, 0.004) if corner_cut > 0.0 else 0.0
        if cut > 0.0:
            points = [(-half_w + cut, -half_h), (half_w - cut, -half_h), (half_w, -half_h + cut), (half_w, half_h - cut),
                      (half_w - cut, half_h), (-half_w + cut, half_h), (-half_w, half_h - cut), (-half_w, -half_h + cut)]
        else:
            points = [(-half_w, -half_h), (half_w, -half_h), (half_w, half_h), (-half_w, half_h)]
        loops.append([bm.verts.new((x, y, z)) for x, y in _crisp(points)])
    for outer, inner in zip(loops, loops[1:]):
        count = len(outer)
        for i in range(count):
            j = (i + 1) % count
            bm.faces.new((outer[i], outer[j], inner[j], inner[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    obj = P.mesh_object(name, bm)
    _smooth(obj, subdivide=2)
    return obj


def banner_ring(name, width, height, profile, point=0.35):
    """A frame around a banner whose ends come to a point (a title's plate)."""
    bm = bmesh.new()
    loops = []
    for inset, z in profile:
        half_w = width / 2.0 - inset
        half_h = height / 2.0 - inset
        tip = point * (1.0 - inset / max(height / 2.0, 0.001))
        points = [(-half_w + tip, -half_h), (half_w - tip, -half_h), (half_w, 0.0), (half_w - tip, half_h),
                  (-half_w + tip, half_h), (-half_w, 0.0)]
        loops.append([bm.verts.new((x, y, z)) for x, y in _crisp(points)])
    for outer, inner in zip(loops, loops[1:]):
        count = len(outer)
        for i in range(count):
            j = (i + 1) % count
            bm.faces.new((outer[i], outer[j], inner[j], inner[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    obj = P.mesh_object(name, bm)
    _smooth(obj, subdivide=2)
    return obj


def circle_ring(name, radius, profile, segments=96):
    """A round frame: profile (inset, height) swept around a circle of radius."""
    bm = bmesh.new()
    loops = []
    for inset, z in profile:
        r = radius - inset
        loops.append([bm.verts.new((math.cos(a) * r, math.sin(a) * r, z))
                      for a in (2.0 * math.pi * k / segments for k in range(segments))])
    for outer, inner in zip(loops, loops[1:]):
        for i in range(segments):
            j = (i + 1) % segments
            bm.faces.new((outer[i], outer[j], inner[j], inner[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    obj = P.mesh_object(name, bm)
    _smooth(obj, subdivide=1)
    return obj


def plate(name, width, height, thickness, bevel=0.03, location=(0.0, 0.0, 0.0), rotation=0.0):
    """A flat bevelled plate (a button's face, an ornament's boss)."""
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=location)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = (width, height, thickness)
    obj.rotation_euler = Euler((0.0, 0.0, rotation))
    P.apply_modifiers(obj)
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    P.bevel(obj, bevel, 3, 60.0)
    P.apply_modifiers(obj)
    _smooth(obj)
    return obj


def stud(name, radius, height, location):
    """A rounded rivet or a gem's dome."""
    bpy.ops.mesh.primitive_uv_sphere_add(segments=24, ring_count=12, radius=radius, location=location)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = (1.0, 1.0, height / radius)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    _smooth(obj)
    return obj


def thorn(name, length, base, location, direction, lift=0.06):
    """A curved spike lying along direction (radians), widest at its base."""
    bm = bmesh.new()
    sides = 8
    rings = 10
    previous = None
    for k in range(rings + 1):
        t = k / rings
        radius = base * (1.0 - t) ** 1.3 + 0.002
        along = t * length
        bend = math.sin(t * math.pi * 0.5) * length * 0.12
        z = lift * (1.0 - t * 0.6)
        ring = []
        for s in range(sides):
            a = 2.0 * math.pi * s / sides
            ring.append(bm.verts.new((along, bend + math.cos(a) * radius, z + math.sin(a) * radius * 0.6)))
        if previous:
            for s in range(sides):
                n = (s + 1) % sides
                bm.faces.new((previous[s], previous[n], ring[n], ring[s]))
        previous = ring
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    obj = P.mesh_object(name, bm)
    obj.rotation_euler = Euler((0.0, 0.0, direction))
    obj.location = location
    _smooth(obj, subdivide=1)
    return obj


def curl(name, size, location, direction, mirror=False):
    """A scroll: a spiral of round wire lying flat, ending in a tight curl."""
    curve = bpy.data.curves.new(name, 'CURVE')
    curve.dimensions = '3D'
    curve.bevel_depth = size * 0.07
    curve.bevel_resolution = 4
    spline = curve.splines.new('POLY')
    points = []
    turns = 1.35
    steps = 60
    for k in range(steps + 1):
        t = k / steps
        angle = t * turns * 2.0 * math.pi
        radius = size * (1.0 - t * 0.78)
        x = t * size * 1.1 + math.sin(angle) * radius * 0.35
        y = (1.0 - math.cos(angle)) * radius * 0.35
        points.append((x, -y if mirror else y, size * 0.08))
    spline.points.add(len(points) - 1)
    for point, (x, y, z) in zip(spline.points, points):
        point.co = (x, y, z, 1.0)
    obj = bpy.data.objects.new(name, curve)
    bpy.context.collection.objects.link(obj)
    obj.location = location
    obj.rotation_euler = Euler((0.0, 0.0, direction))
    return obj


def ornament(style, name, location, rotation, scale=1.0):
    """A corner piece: a diamond boss with a stone set in it and the style's flourish (thorns,
    curls or carved blocks) running along both edges. rotation turns the corner (0: bottom left)."""
    kind = STYLES[style]["ornament"]
    parts = []
    s = scale
    cx, cy = location

    def at(x, y):
        c, n = math.cos(rotation), math.sin(rotation)
        return (cx + (x * c - y * n) * s, cy + (x * n + y * c) * s)

    boss = plate(name + "_boss", 0.26 * s, 0.26 * s, 0.09 * s, 0.03 * s, location=(*at(0.0, 0.0), 0.06 * s),
                 rotation=math.pi / 4.0)
    parts.append(boss)
    parts.append(stud(name + "_gem", 0.065 * s, 0.05 * s, (*at(0.0, 0.0), 0.12 * s)))
    parts[-1]["gem"] = True
    if kind == "thorns":
        for k, angle in enumerate((0.0, math.pi / 2.0)):
            parts.append(thorn(f"{name}_thorn{k}", 0.42 * s, 0.045 * s, (*at(0.0, 0.0), 0.0), rotation + angle, 0.075 * s))
            parts.append(thorn(f"{name}_spur{k}", 0.2 * s, 0.03 * s, (*at(0.0, 0.0), 0.0), rotation + angle + 0.45 - k * 0.9,
                               0.07 * s))
    elif kind == "curls":
        parts.append(curl(name + "_curl0", 0.3 * s, (*at(0.08, 0.0), 0.0), rotation))
        parts.append(curl(name + "_curl1", 0.3 * s, (*at(0.0, 0.08), 0.0), rotation + math.pi / 2.0, mirror=True))
    else:
        for k, (x, y) in enumerate(((0.26, 0.0), (0.0, 0.26))):
            parts.append(plate(f"{name}_block{k}", 0.16 * s, 0.16 * s, 0.07 * s, 0.02 * s, location=(*at(x, y), 0.04 * s)))
    return parts


def _smooth(obj, subdivide=0):
    if subdivide:
        modifier = obj.modifiers.new("subdivide", 'SUBSURF')
        modifier.levels = subdivide
        modifier.render_levels = subdivide
    if obj.type == 'MESH':
        for polygon in obj.data.polygons:
            polygon.use_smooth = True


# --- Materials ---------------------------------------------------------------------------------------

def metal(style):
    """The frames' material: base metal (or stone) with worn, brighter convex edges, grime in the
    hollows and fine scratches (or chips) in its roughness."""
    look = STYLES[style]
    material = bpy.data.materials.new("frame_" + style)
    material.use_nodes = True
    nodes = material.node_tree.nodes
    links = material.node_tree.links
    shader = nodes["Principled BSDF"]
    shader.inputs["Metallic"].default_value = look["metallic"]
    geometry = nodes.new("ShaderNodeNewGeometry")
    edges = nodes.new("ShaderNodeValToRGB")
    edges.color_ramp.elements[0].position = 0.5
    edges.color_ramp.elements[1].position = 0.56
    links.new(geometry.outputs["Pointiness"], edges.inputs["Fac"])
    occlusion = nodes.new("ShaderNodeAmbientOcclusion")
    occlusion.inputs["Distance"].default_value = 0.05
    noise = nodes.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = 60.0
    noise.inputs["Detail"].default_value = 10.0
    worn = nodes.new("ShaderNodeMix")
    worn.data_type = 'RGBA'
    worn.inputs[6].default_value = (*look["base"], 1.0)
    worn.inputs[7].default_value = (*look["worn"], 1.0)
    links.new(edges.outputs["Color"], worn.inputs[0])
    grime = nodes.new("ShaderNodeMix")
    grime.data_type = 'RGBA'
    grime.inputs[7].default_value = (*look["grime"], 1.0)
    links.new(worn.outputs[2], grime.inputs[6])
    hollows = nodes.new("ShaderNodeMath")
    hollows.operation = 'SUBTRACT'
    hollows.inputs[0].default_value = 1.0
    links.new(occlusion.outputs["AO"], hollows.inputs[1])
    links.new(hollows.outputs[0], grime.inputs[0])
    links.new(grime.outputs[2], shader.inputs["Base Color"])
    roughness = nodes.new("ShaderNodeMapRange")
    roughness.inputs["To Min"].default_value = look["roughness"] - 0.12
    roughness.inputs["To Max"].default_value = look["roughness"] + 0.18
    links.new(noise.outputs["Fac"], roughness.inputs["Value"])
    links.new(roughness.outputs["Result"], shader.inputs["Roughness"])
    bump = nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.35 if look["metallic"] < 0.5 else 0.12
    bump.inputs["Distance"].default_value = 0.004
    links.new(noise.outputs["Fac"], bump.inputs["Height"])
    links.new(bump.outputs["Normal"], shader.inputs["Normal"])
    return material


def gem(style):
    look = STYLES[style]
    material = bpy.data.materials.new("gem_" + style)
    material.use_nodes = True
    shader = material.node_tree.nodes["Principled BSDF"]
    shader.inputs["Base Color"].default_value = (*look["gem"], 1.0)
    shader.inputs["Roughness"].default_value = 0.08
    shader.inputs["Emission Color"].default_value = (*look["gem"], 1.0)
    shader.inputs["Emission Strength"].default_value = look["gem_glow"]
    shader.inputs["Coat Weight"].default_value = 1.0
    return material


def backing(style):
    """The panel behind the frame: dark leather, its grain raised a little."""
    look = STYLES[style]
    material = bpy.data.materials.new("backing_" + style)
    material.use_nodes = True
    nodes = material.node_tree.nodes
    links = material.node_tree.links
    shader = nodes["Principled BSDF"]
    shader.inputs["Base Color"].default_value = (*look["backing"], 1.0)
    shader.inputs["Roughness"].default_value = 0.75
    cells = nodes.new("ShaderNodeTexVoronoi")
    cells.inputs["Scale"].default_value = 90.0
    noise = nodes.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = 8.0
    mix = nodes.new("ShaderNodeMath")
    mix.operation = 'MULTIPLY_ADD'
    mix.inputs[1].default_value = 0.6
    links.new(cells.outputs["Distance"], mix.inputs[0])
    links.new(noise.outputs["Fac"], mix.inputs[2])
    bump = nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.12
    links.new(mix.outputs[0], bump.inputs["Height"])
    links.new(bump.outputs["Normal"], shader.inputs["Normal"])
    tint = nodes.new("ShaderNodeMix")
    tint.data_type = 'RGBA'
    tint.inputs[0].default_value = 0.35
    tint.inputs[6].default_value = (*look["backing"], 1.0)
    tint.inputs[7].default_value = (look["backing"][0] * 1.8, look["backing"][1] * 1.5, look["backing"][2] * 1.35, 1.0)
    links.new(noise.outputs["Fac"], tint.inputs[0])
    coords = nodes.new("ShaderNodeTexCoord")
    centered = nodes.new("ShaderNodeVectorMath")
    centered.operation = 'SUBTRACT'
    centered.inputs[1].default_value = (0.5, 0.5, 0.5)
    links.new(coords.outputs["Generated"], centered.inputs[0])
    absolute = nodes.new("ShaderNodeVectorMath")
    absolute.operation = 'ABSOLUTE'
    links.new(centered.outputs[0], absolute.inputs[0])
    split = nodes.new("ShaderNodeSeparateXYZ")
    links.new(absolute.outputs[0], split.inputs[0])
    edge = nodes.new("ShaderNodeMath")
    edge.operation = 'MAXIMUM'
    links.new(split.outputs[0], edge.inputs[0])
    links.new(split.outputs[1], edge.inputs[1])
    vignette = nodes.new("ShaderNodeMapRange")
    vignette.inputs["From Min"].default_value = 0.3
    vignette.inputs["From Max"].default_value = 0.5
    vignette.inputs["To Min"].default_value = 1.0
    vignette.inputs["To Max"].default_value = 0.3
    links.new(edge.outputs[0], vignette.inputs["Value"])
    darken = nodes.new("ShaderNodeMix")
    darken.data_type = 'RGBA'
    darken.blend_type = 'MULTIPLY'
    darken.inputs[0].default_value = 1.0
    links.new(tint.outputs[2], darken.inputs[6])
    links.new(vignette.outputs["Result"], darken.inputs[7])
    links.new(darken.outputs[2], shader.inputs["Base Color"])
    return material


def glass():
    material = bpy.data.materials.new("orb_glass")
    material.use_nodes = True
    shader = material.node_tree.nodes["Principled BSDF"]
    shader.inputs["Base Color"].default_value = (0.55, 0.52, 0.5, 1.0)
    shader.inputs["Roughness"].default_value = 0.05
    shader.inputs["Transmission Weight"].default_value = 1.0
    shader.inputs["IOR"].default_value = 1.45
    return material


def liquid(color, glow):
    material = bpy.data.materials.new("orb_liquid")
    material.use_nodes = True
    nodes = material.node_tree.nodes
    links = material.node_tree.links
    shader = nodes["Principled BSDF"]
    shader.inputs["Base Color"].default_value = (*color, 1.0)
    shader.inputs["Roughness"].default_value = 0.25
    noise = nodes.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = 3.0
    noise.inputs["Detail"].default_value = 6.0
    ramp = nodes.new("ShaderNodeMapRange")
    ramp.inputs["To Min"].default_value = glow * 0.35
    ramp.inputs["To Max"].default_value = glow
    links.new(noise.outputs["Fac"], ramp.inputs["Value"])
    shader.inputs["Emission Color"].default_value = (*color, 1.0)
    links.new(ramp.outputs["Result"], shader.inputs["Emission Strength"])
    return material


def dress(objects, style):
    frame = metal(style)
    stone = gem(style)
    for obj in objects:
        material = stone if obj.get("gem") else frame
        if obj.type == 'CURVE':
            obj.data.materials.append(material)
        elif obj.type == 'MESH':
            obj.data.materials.clear()
            obj.data.materials.append(material)


# --- Scene -------------------------------------------------------------------------------------------

def studio(width_px, height_px, units_per_px=0.01, samples=64, view="AgX"):
    """An orthographic camera looking straight down over width_px x height_px (1 unit = 100 px),
    a warm key light from the top left and a cool rim from the bottom right; transparent film."""
    scene = bpy.context.scene
    P.setup_cycles(samples)
    scene.cycles.use_denoising = True
    scene.render.film_transparent = True
    scene.render.resolution_x = width_px
    scene.render.resolution_y = height_px
    scene.view_settings.view_transform = view
    camera = bpy.data.objects.new("camera", bpy.data.cameras.new("camera"))
    camera.data.type = 'ORTHO'
    camera.data.ortho_scale = max(width_px, height_px) * units_per_px
    camera.location = (0.0, 0.0, 10.0)
    scene.collection.objects.link(camera)
    scene.camera = camera
    world = bpy.data.worlds.new("world")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.05, 0.048, 0.046, 1.0)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.25
    scene.world = world
    for name, angle, energy, color in (("key", (40, 0, -135), 2.6, (1.0, 0.9, 0.78)),
                                       ("rim", (55, 0, 45), 0.7, (0.75, 0.82, 1.0)),
                                       ("top", (8, 0, 0), 0.25, (1.0, 1.0, 1.0))):
        light = bpy.data.objects.new(name, bpy.data.lights.new(name, 'SUN'))
        light.data.energy = energy
        light.data.color = color
        light.data.angle = math.radians(28)
        light.rotation_euler = Euler([math.radians(a) for a in angle])
        scene.collection.objects.link(light)
    return camera


def text(body, size, location, color, extrude=0.01):
    font = bpy.data.fonts.load(TITLE_FONT)
    curve = bpy.data.curves.new("text", 'FONT')
    curve.body = body
    curve.font = font
    curve.size = size
    curve.extrude = extrude
    curve.align_x = 'CENTER'
    curve.align_y = 'CENTER'
    obj = bpy.data.objects.new("text", curve)
    bpy.context.collection.objects.link(obj)
    obj.location = location
    material = bpy.data.materials.new("text")
    material.use_nodes = True
    shader = material.node_tree.nodes["Principled BSDF"]
    shader.inputs["Base Color"].default_value = (*color, 1.0)
    shader.inputs["Metallic"].default_value = 0.6
    shader.inputs["Roughness"].default_value = 0.35
    shader.inputs["Emission Color"].default_value = (*color, 1.0)
    shader.inputs["Emission Strength"].default_value = 0.35
    curve.materials.append(material)
    return obj


# --- Mockup ------------------------------------------------------------------------------------------

def mockup(style, folder):
    """A sample of the style: a framed panel with a title, three item slots (plain, magic and
    legendary), a button, a divider, and the health orb in its frame. 1400 x 800 px."""
    P.reset_scene()
    studio(1400, 800)
    look = STYLES[style]
    built = []
    # The panel.
    width, height = 8.4, 6.4
    center = (-2.4, 0.0)
    panel = frame_ring("panel", width, height, FRAME_PROFILE, corner_cut=0.12)
    panel.location = (*center, 0.0)
    built.append(panel)
    bpy.ops.mesh.primitive_plane_add(size=1.0, location=(*center, -0.01))
    back = bpy.context.active_object
    back.scale = (width - 0.2, height - 0.2, 1.0)
    back.data.materials.append(backing(style))
    for k, (dx, dy) in enumerate(((-1, -1), (1, -1), (1, 1), (-1, 1))):
        corner = (center[0] + dx * (width / 2.0 - 0.09), center[1] + dy * (height / 2.0 - 0.09))
        rotation = math.atan2(dy, dx) - math.atan2(-1, -1)
        built += ornament(style, f"corner{k}", corner, rotation, 1.5)
    # The title on a plate, with a divider under it.
    title_plate = banner_ring("title_plate", 4.0, 0.74, [(0.0, 0.0), (0.02, 0.06), (0.05, 0.075), (0.085, 0.03), (0.1, 0.0)],
                              point=0.36)
    title_plate.location = (center[0], center[1] + height / 2.0 - 0.75, 0.02)
    built.append(title_plate)
    text("INVENTORY", 0.38, (center[0], center[1] + height / 2.0 - 0.76, 0.05), look["title"])
    divider = frame_ring("divider", 6.6, 0.06, [(0.0, 0.0), (0.012, 0.02), (0.03, 0.0)])
    divider.location = (center[0], center[1] + height / 2.0 - 1.35, 0.0)
    built.append(divider)
    built.append(plate("divider_boss", 0.16, 0.16, 0.06, 0.02, location=(center[0], center[1] + height / 2.0 - 1.35, 0.04),
                       rotation=math.pi / 4.0))
    # Three item slots: plain, magic (blue) and legendary (orange), each with an item lying in it.
    for k, glow in enumerate((None, (0.15, 0.35, 1.0), (1.0, 0.45, 0.08))):
        x = center[0] - 2.3 + k * 2.3
        y = center[1] + 0.3
        slot = frame_ring(f"slot{k}", 1.5, 1.5, SLOT_PROFILE, corner_cut=0.06)
        slot.location = (x, y, 0.0)
        built.append(slot)
        for c, (dx, dy) in enumerate(((-1, -1), (1, -1), (1, 1), (-1, 1))):
            built.append(stud(f"slot{k}_rivet{c}", 0.035, 0.03, (x + dx * 0.68, y + dy * 0.68, 0.05)))
        if glow:
            bpy.ops.mesh.primitive_plane_add(size=1.34, location=(x, y, -0.005))
            light_plane = bpy.context.active_object
            emission = bpy.data.materials.new(f"glow{k}")
            emission.use_nodes = True
            nodes = emission.node_tree.nodes
            out = nodes["Material Output"]
            shader = nodes.new("ShaderNodeEmission")
            shader.inputs["Color"].default_value = (*glow, 1.0)
            gradient = nodes.new("ShaderNodeTexGradient")
            gradient.gradient_type = 'SPHERICAL'
            mapping = nodes.new("ShaderNodeMapping")
            coords = nodes.new("ShaderNodeTexCoord")
            mapping.inputs["Location"].default_value = (0.0, 0.0, 0.0)
            mapping.inputs["Scale"].default_value = (1.3, 1.3, 1.3)
            emission.node_tree.links.new(coords.outputs["Object"], mapping.inputs["Vector"])
            emission.node_tree.links.new(mapping.outputs["Vector"], gradient.inputs["Vector"])
            strength = nodes.new("ShaderNodeMath")
            strength.operation = 'POWER'
            strength.inputs[1].default_value = 3.0
            emission.node_tree.links.new(gradient.outputs["Fac"], strength.inputs[0])
            scale = nodes.new("ShaderNodeMath")
            scale.operation = 'MULTIPLY'
            scale.inputs[1].default_value = 0.9
            emission.node_tree.links.new(strength.outputs[0], scale.inputs[0])
            emission.node_tree.links.new(scale.outputs[0], shader.inputs["Strength"])
            emission.node_tree.links.new(shader.outputs[0], out.inputs["Surface"])
            light_plane.data.materials.append(emission)
        # The item: a sword lying across the slot.
        turn = math.pi / 4.0
        along = Vector((math.cos(turn), math.sin(turn), 0.0))
        blade = plate(f"blade{k}", 0.9, 0.09, 0.03, 0.012, location=Vector((x, y, 0.1)) + along * 0.12, rotation=turn)
        guard = plate(f"guard{k}", 0.08, 0.36, 0.05, 0.015, location=Vector((x, y, 0.12)) - along * 0.36, rotation=turn)
        grip = plate(f"grip{k}", 0.2, 0.06, 0.05, 0.015, location=Vector((x, y, 0.11)) - along * 0.5, rotation=turn)
        pommel = stud(f"pommel{k}", 0.05, 0.04, tuple(Vector((x, y, 0.12)) - along * 0.63))
        for part in (blade, guard, grip, pommel):
            part["item"] = True
    # A button.
    button = frame_ring("button", 3.0, 0.8, [(0.0, 0.0), (0.015, 0.04), (0.04, 0.05), (0.07, 0.02), (0.08, 0.0)],
                        corner_cut=0.08)
    button.location = (center[0], center[1] - 2.2, 0.0)
    built.append(button)
    face = plate("button_face", 2.86, 0.66, 0.02, 0.01, location=(center[0], center[1] - 2.2, 0.0))
    red = bpy.data.materials.new("button_face")
    red.use_nodes = True
    shader = red.node_tree.nodes["Principled BSDF"]
    shader.inputs["Base Color"].default_value = (*look["button"], 1.0)
    shader.inputs["Roughness"].default_value = 0.6
    face.data.materials.append(red)
    text("EQUIP", 0.3, (center[0], center[1] - 2.22, 0.05), look["title"])
    # The health orb, its frame and the stones around it.
    orb_at = (4.6, -0.4)
    radius = 1.55
    ring = circle_ring("orb_ring", radius + 0.36, [(inset * 1.5, z * 1.5) for inset, z in FRAME_PROFILE])
    ring.location = (*orb_at, 0.0)
    built.append(ring)
    for k in range(4):
        angle = math.pi / 4.0 + k * math.pi / 2.0
        at = (orb_at[0] + math.cos(angle) * (radius + 0.2), orb_at[1] + math.sin(angle) * (radius + 0.2))
        built += ornament(style, f"orb{k}", at, angle - math.atan2(-1, -1) + math.pi, 1.1)
    bpy.ops.mesh.primitive_uv_sphere_add(segments=64, ring_count=32, radius=radius, location=(*orb_at, -radius * 0.55))
    sphere = bpy.context.active_object
    _smooth(sphere)
    sphere.data.materials.append(glass())
    bpy.ops.mesh.primitive_uv_sphere_add(segments=64, ring_count=32, radius=radius * 0.97, location=(*orb_at, -radius * 0.55))
    fill = bpy.context.active_object
    _smooth(fill)
    cut = fill.modifiers.new("level", 'BOOLEAN')
    # Two thirds full: everything above the level (screen up is +Y) is cut away.
    bpy.ops.mesh.primitive_cube_add(size=radius * 2.2, location=(orb_at[0], orb_at[1] + radius * 1.45, -radius * 0.55))
    cutter = bpy.context.active_object
    cutter.hide_render = True
    cut.object = cutter
    cut.operation = 'DIFFERENCE'
    fill.data.materials.append(liquid((0.3, 0.006, 0.003), 1.1))
    dress([obj for obj in built if not obj.get("item")], style)
    item = metal("iron" if style != "iron" else "gold")
    for obj in bpy.data.objects:
        if obj.get("item"):
            obj.data.materials.append(item)
    os.makedirs(folder, exist_ok=True)
    bpy.context.scene.render.filepath = os.path.join(folder, f"ui_{style}.png")
    bpy.ops.render.render(write_still=True)
    print("RENDERED", bpy.context.scene.render.filepath)


# --- The kit -----------------------------------------------------------------------------------------

KIT = os.path.join(ROOT, "ui", "kit")
# The style the game uses (the user's pick, 2026-11-28).
KIT_STYLE = "iron"
# Texture pixels per unit. The game draws the pieces at half their size (100 px per unit, as in the
# mockups), so they stay sharp on screens bigger than the 1600 x 900 the interface is laid out for.
PX = 200.0
DRAW_SCALE = 0.5
CARD_PROFILE = [(0.0, 0.0), (0.01, 0.045), (0.028, 0.07), (0.05, 0.06), (0.065, 0.07), (0.085, 0.05),
                (0.1, 0.015), (0.105, 0.0)]
BUTTON_PROFILE = [(0.0, 0.0), (0.012, 0.045), (0.03, 0.06), (0.05, 0.04), (0.065, 0.012), (0.07, 0.0)]
BAR_PROFILE = [(0.0, 0.0), (0.01, 0.035), (0.025, 0.045), (0.04, 0.02), (0.045, 0.0)]
# Faces of the buttons: (normal, hover, pressed, disabled) linear colors for each kind.
BUTTON_FACES = {
    "primary": [(0.075, 0.009, 0.005), (0.14, 0.02, 0.009), (0.04, 0.005, 0.003), (0.022, 0.018, 0.016)],
    "secondary": [(0.012, 0.011, 0.01), (0.026, 0.023, 0.02), (0.006, 0.0055, 0.005), (0.01, 0.0095, 0.009)],
}


def _units(px):
    return px / PX


def _flat_material(name, color, roughness=0.6, metallic=0.0, emission=0.0):
    material = bpy.data.materials.new(name)
    material.use_nodes = True
    shader = material.node_tree.nodes["Principled BSDF"]
    shader.inputs["Base Color"].default_value = (*color, 1.0)
    shader.inputs["Roughness"].default_value = roughness
    shader.inputs["Metallic"].default_value = metallic
    if emission > 0.0:
        shader.inputs["Emission Color"].default_value = (*color, 1.0)
        shader.inputs["Emission Strength"].default_value = emission
    return material


def _face(name, width, height, color, location=(0.0, 0.0, 0.0), lit=False):
    """A button's face: a slab lit from above, the shading done by a soft vertical gradient in its
    color (brighter at the top) and a fine grain."""
    face = plate(name, width, height, 0.02, 0.008, location=location)
    material = bpy.data.materials.new(name)
    material.use_nodes = True
    nodes = material.node_tree.nodes
    links = material.node_tree.links
    shader = nodes["Principled BSDF"]
    shader.inputs["Roughness"].default_value = 0.7
    # Little shine, so the face keeps its color instead of washing out pale.
    shader.inputs["Specular IOR Level"].default_value = 0.12
    coords = nodes.new("ShaderNodeTexCoord")
    split = nodes.new("ShaderNodeSeparateXYZ")
    links.new(coords.outputs["Generated"], split.inputs[0])
    shade = nodes.new("ShaderNodeMapRange")
    shade.inputs["To Min"].default_value = 0.65
    shade.inputs["To Max"].default_value = 1.35
    links.new(split.outputs[1], shade.inputs["Value"])
    tint = nodes.new("ShaderNodeMix")
    tint.data_type = 'RGBA'
    tint.blend_type = 'MULTIPLY'
    tint.inputs[0].default_value = 1.0
    tint.inputs[6].default_value = (*color, 1.0)
    links.new(shade.outputs["Result"], tint.inputs[7])
    links.new(tint.outputs[2], shader.inputs["Base Color"])
    if lit:
        links.new(tint.outputs[2], shader.inputs["Emission Color"])
        shader.inputs["Emission Strength"].default_value = 0.6
    noise = nodes.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = 120.0
    bump = nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.08
    links.new(noise.outputs["Fac"], bump.inputs["Height"])
    links.new(bump.outputs["Normal"], shader.inputs["Normal"])
    face.data.materials.append(material)
    return face


def _seamless(nodes, links, scale):
    """Texture coordinates for 4D noise that tiles: u and v each wrapped around a circle."""
    coords = nodes.new("ShaderNodeTexCoord")
    split = nodes.new("ShaderNodeSeparateXYZ")
    links.new(coords.outputs["UV"], split.inputs[0])
    parts = []
    for channel in (0, 1):
        angle = nodes.new("ShaderNodeMath")
        angle.operation = 'MULTIPLY'
        angle.inputs[1].default_value = 2.0 * math.pi
        links.new(split.outputs[channel], angle.inputs[0])
        for operation in ('COSINE', 'SINE'):
            wave = nodes.new("ShaderNodeMath")
            wave.operation = operation
            links.new(angle.outputs[0], wave.inputs[0])
            sized = nodes.new("ShaderNodeMath")
            sized.operation = 'MULTIPLY'
            sized.inputs[1].default_value = scale / (2.0 * math.pi)
            links.new(wave.outputs[0], sized.inputs[0])
            parts.append(sized)
    vector = nodes.new("ShaderNodeCombineXYZ")
    for k in range(3):
        links.new(parts[k].outputs[0], vector.inputs[k])
    return vector, parts[3]


def piece_backing():
    """A tile of dark leather (512 x 512, seamless): fine pores and creases in a faint warm mottle."""
    look = STYLES[KIT_STYLE]
    size = _units(512)
    bpy.ops.mesh.primitive_plane_add(size=size, location=(0.0, 0.0, 0.0))
    tile = bpy.context.active_object
    material = bpy.data.materials.new("backing_tile")
    material.use_nodes = True
    nodes = material.node_tree.nodes
    links = material.node_tree.links
    shader = nodes["Principled BSDF"]
    shader.inputs["Roughness"].default_value = 0.72
    pores_at, pores_w = _seamless(nodes, links, 70.0)
    pores = nodes.new("ShaderNodeTexVoronoi")
    pores.voronoi_dimensions = '4D'
    links.new(pores_at.outputs[0], pores.inputs["Vector"])
    links.new(pores_w.outputs[0], pores.inputs["W"])
    folds_at, folds_w = _seamless(nodes, links, 7.0)
    folds = nodes.new("ShaderNodeTexNoise")
    folds.noise_dimensions = '4D'
    folds.inputs["Detail"].default_value = 8.0
    links.new(folds_at.outputs[0], folds.inputs["Vector"])
    links.new(folds_w.outputs[0], folds.inputs["W"])
    height = nodes.new("ShaderNodeMath")
    height.operation = 'MULTIPLY_ADD'
    height.inputs[1].default_value = 0.5
    links.new(pores.outputs["Distance"], height.inputs[0])
    links.new(folds.outputs["Fac"], height.inputs[2])
    bump = nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.18
    links.new(height.outputs[0], bump.inputs["Height"])
    links.new(bump.outputs["Normal"], shader.inputs["Normal"])
    tint = nodes.new("ShaderNodeMix")
    tint.data_type = 'RGBA'
    tint.inputs[6].default_value = (*look["backing"], 1.0)
    tint.inputs[7].default_value = (look["backing"][0] * 1.9, look["backing"][1] * 1.55, look["backing"][2] * 1.35, 1.0)
    links.new(folds.outputs["Fac"], tint.inputs[0])
    links.new(tint.outputs[2], shader.inputs["Base Color"])
    tile.data.materials.append(material)
    return {"size": [512, 512], "tile": True}


def piece_panel_frame():
    """The big panels' frame: the deep iron molding, a stone set in a diamond boss on each corner
    and thorns running off it along both edges."""
    texture, outset = 512, 24
    frame = _units(texture - 2 * outset)
    built = [frame_ring("panel_frame", frame, frame, FRAME_PROFILE, corner_cut=0.05)]
    half = frame / 2.0 - 0.09
    for k, (dx, dy) in enumerate(((-1, -1), (1, -1), (1, 1), (-1, 1))):
        built += ornament(KIT_STYLE, f"corner{k}", (dx * half, dy * half), math.atan2(dy, dx) - math.atan2(-1, -1), 1.15)
    dress(built, KIT_STYLE)
    # The corner piece reaches this far along each edge (its thorns), with a little to spare.
    margin = 144
    return {"size": [texture, texture], "margins": [margin] * 4, "outset": outset, "border": round(0.235 * PX)}


def piece_card_frame():
    """Cards, rows, item details and tooltips: a slimmer molding with a rivet on each corner (many
    of them sit side by side, so they stay plain)."""
    texture, outset = 256, 10
    frame = _units(texture - 2 * outset)
    built = [frame_ring("card_frame", frame, frame, CARD_PROFILE, corner_cut=0.03)]
    half = frame / 2.0 - 0.05
    for k, (dx, dy) in enumerate(((-1, -1), (1, -1), (1, 1), (-1, 1))):
        built.append(stud(f"card_rivet{k}", 0.026, 0.022, (dx * half, dy * half, 0.065)))
    dress(built, KIT_STYLE)
    return {"size": [texture, texture], "margins": [40] * 4, "outset": outset, "border": round(0.105 * PX)}


def piece_slot_frame():
    """An item or power slot: an iron rim with a rivet on each corner around a sunken, dark floor."""
    texture, outset = 160, 4
    frame = _units(texture - 2 * outset)
    built = [frame_ring("slot_frame", frame, frame, SLOT_PROFILE, corner_cut=0.03)]
    half = frame / 2.0 - 0.04
    for k, (dx, dy) in enumerate(((-1, -1), (1, -1), (1, 1), (-1, 1))):
        built.append(stud(f"slot_rivet{k}", 0.028, 0.025, (dx * half, dy * half, 0.05)))
    dress(built, KIT_STYLE)
    bpy.ops.mesh.primitive_plane_add(size=frame - 0.1, location=(0.0, 0.0, -0.03))
    floor = bpy.context.active_object
    floor.data.materials.append(backing(KIT_STYLE))
    return {"size": [texture, texture], "margins": [28] * 4, "outset": outset, "border": round(0.075 * PX)}


def piece_button(kind, state):
    """A button: a slim iron rim around a face in the kind's color; hovered, the face glows faintly;
    pressed, it sinks darker. (The diamond studs on its ends are a piece of their own, so they keep
    their shape on a button of any height.)"""
    width_px, height_px, outset = 360, 96, 6
    width = _units(width_px - 2 * outset)
    height = _units(height_px - 2 * outset)
    states = ["normal", "hover", "pressed", "disabled"]
    color = BUTTON_FACES[kind][states.index(state)]
    built = [frame_ring(f"button_{kind}", width, height, BUTTON_PROFILE, corner_cut=0.02)]
    dress(built, KIT_STYLE)
    _face(f"button_face_{kind}_{state}", width - 0.12, height - 0.1, color, location=(0.0, 0.0, -0.01 if state == "pressed" else 0.0),
          lit=state == "hover")
    return {"size": [width_px, height_px], "margins": [48, 30, 48, 30], "outset": outset, "border": round(0.07 * PX)}


def piece_stud():
    """A diamond stud with a stone in it, for the ends of a button."""
    built = [plate("stud", 0.12, 0.12, 0.05, 0.015, location=(0.0, 0.0, 0.03), rotation=math.pi / 4.0)]
    stone = stud("stud_gem", 0.026, 0.02, (0.0, 0.0, 0.062))
    stone["gem"] = True
    built.append(stone)
    dress(built, KIT_STYLE)
    return {"size": [48, 48]}


def piece_orb_frame():
    """The HUD orb's ring: a heavy iron molding around a round hole the liquid shows through, rivets
    all around it, a stone set at the bottom and thorns curling up off its top. The hole's radius
    goes in the manifest for the game to fit the liquid to."""
    size_px = 360
    hole = 0.6
    profile = [(inset * 0.85, z * 1.3) for inset, z in FRAME_PROFILE]
    ring_outer = hole + profile[-1][0]
    built = [circle_ring("orb_ring", ring_outer, profile, segments=128)]
    # A dark lip just inside the ring, so the liquid sits in a socket.
    lip = circle_ring("orb_lip", hole + 0.01, [(0.0, 0.0), (0.025, -0.02), (0.04, -0.06)], segments=128)
    built.append(lip)
    middle = (ring_outer + hole) / 2.0
    for k in range(12):
        angle = math.pi / 2.0 + k * math.pi / 6.0
        if k in (0, 6):
            continue
        built.append(stud(f"orb_rivet{k}", 0.028, 0.03, (math.cos(angle) * middle, math.sin(angle) * middle, 0.15)))
    for k, angle in enumerate((math.radians(62), math.radians(118))):
        base = (math.cos(angle) * (ring_outer - 0.03), math.sin(angle) * (ring_outer - 0.03), 0.0)
        built.append(thorn(f"orb_thorn{k}", 0.24, 0.045, base, angle, 0.09))
        built.append(thorn(f"orb_spur{k}", 0.13, 0.03, base, angle + (0.6 if k == 0 else -0.6), 0.08))
    at = (0.0, -middle)
    built.append(plate("orb_boss", 0.17, 0.17, 0.08, 0.025, location=(*at, 0.12), rotation=math.pi / 4.0))
    stone = stud("orb_gem", 0.045, 0.035, (*at, 0.17))
    stone["gem"] = True
    built.append(stone)
    top = (0.0, middle)
    built.append(plate("orb_crest", 0.13, 0.13, 0.07, 0.02, location=(*top, 0.12), rotation=math.pi / 4.0))
    dress(built, KIT_STYLE)
    return {"size": [size_px, size_px], "hole": round(hole * PX)}


def piece_banner():
    """The plate a panel's title sits on: pointed at both ends, a dark face inside an iron rim."""
    width_px, height_px, outset = 640, 112, 6
    width = _units(width_px - 2 * outset)
    height = _units(height_px - 2 * outset)
    profile = [(0.0, 0.0), (0.02, 0.06), (0.05, 0.075), (0.085, 0.03), (0.1, 0.0)]
    built = [banner_ring("banner", width, height, profile, point=0.36)]
    dress(built, KIT_STYLE)
    face = banner_ring("banner_face", width - 0.16, height - 0.16, [(0.0, 0.0), (0.2, 0.0)], point=0.3)
    face.data.materials.append(_flat_material("banner_face", STYLES[KIT_STYLE]["backing"], 0.7))
    return {"size": [width_px, height_px], "margins": [110, 0, 110, 0], "outset": outset}


def piece_divider():
    """The middle of a divider: a diamond boss with a stone, spurs reaching out both ways."""
    width_px, height_px = 224, 64
    built = [plate("divider_boss", 0.15, 0.15, 0.06, 0.02, location=(0.0, 0.0, 0.03), rotation=math.pi / 4.0)]
    stone = stud("divider_gem", 0.035, 0.028, (0.0, 0.0, 0.065))
    stone["gem"] = True
    built.append(stone)
    for k, direction in enumerate((0.0, math.pi)):
        built.append(thorn(f"divider_spur{k}", 0.42, 0.028, (0.0, 0.0, 0.0), direction, 0.04))
    dress(built, KIT_STYLE)
    return {"size": [width_px, height_px]}


def piece_divider_line():
    """A divider's line: a thin rounded iron bar, the same all along so it stretches."""
    width_px, height_px = 64, 16
    bar = frame_ring("divider_line", _units(width_px) * 3.0, _units(10), [(0.0, 0.0), (0.012, 0.018), (0.025, 0.0)])
    dress([bar], KIT_STYLE)
    return {"size": [width_px, height_px], "margins": [0, 0, 0, 0]}


def piece_bar_frame():
    """A frame for a progress bar (experience, a boss's health, durability)."""
    width_px, height_px, outset = 256, 48, 4
    width = _units(width_px - 2 * outset)
    height = _units(height_px - 2 * outset)
    built = [frame_ring("bar_frame", width, height, BAR_PROFILE, corner_cut=0.01)]
    dress(built, KIT_STYLE)
    return {"size": [width_px, height_px], "margins": [20, 20, 20, 20], "outset": outset, "border": round(0.045 * PX)}


PIECES = {
    "backing": piece_backing,
    "panel_frame": piece_panel_frame,
    "card_frame": piece_card_frame,
    "slot_frame": piece_slot_frame,
    "banner": piece_banner,
    "divider": piece_divider,
    "divider_line": piece_divider_line,
    "bar_frame": piece_bar_frame,
    "stud": piece_stud,
    "orb_frame": piece_orb_frame,
}
for _kind in BUTTON_FACES:
    for _state in ("normal", "hover", "pressed", "disabled"):
        PIECES[f"button_{_kind}_{_state}"] = (lambda kind, state: lambda: piece_button(kind, state))(_kind, _state)


def export_kit(names=None):
    """Renders the pieces into ui/kit/ and records their sizes and margins in ui/kit/kit.json."""
    os.makedirs(KIT, exist_ok=True)
    manifest_path = os.path.join(KIT, "kit.json")
    manifest = {"scale": DRAW_SCALE, "style": KIT_STYLE, "pieces": {}}
    if os.path.exists(manifest_path):
        with open(manifest_path) as handle:
            manifest["pieces"] = json.load(handle).get("pieces", {})
    for name in names or list(PIECES):
        P.reset_scene()
        info = None
        # The studio needs the piece's size first; the builders report it, so build into a probe.
        sizes = {"backing": (512, 512), "panel_frame": (512, 512), "card_frame": (256, 256), "slot_frame": (160, 160),
                 "banner": (640, 112), "divider": (224, 64), "divider_line": (64, 16), "bar_frame": (256, 48),
                 "stud": (48, 48), "orb_frame": (360, 360)}
        width_px, height_px = sizes.get(name, (360, 96))
        # Standard, not AgX: the kit's colors come out as they're set (AgX turns dark reds pink).
        studio(width_px, height_px, units_per_px=1.0 / PX, samples=128, view="Standard")
        info = PIECES[name]()
        bpy.context.scene.render.filepath = os.path.join(KIT, name + ".png")
        bpy.ops.render.render(write_still=True)
        manifest["pieces"][name] = info
        print("PIECE", name, info)
    with open(manifest_path, "w") as handle:
        json.dump(manifest, handle, indent=1, sort_keys=True)
    print("KIT", manifest_path)


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if args and args[0] == "--kit":
        export_kit(args[1:] or None)
    elif args and args[0] == "--mockup":
        folder = args[1]
        for style in args[2:] or list(STYLES):
            mockup(style, folder)


if __name__ == "__main__":
    main()
