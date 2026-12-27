"""The smith's bench: what the interface is forged from (ui_kit.py, emblems.py, hud_bar.py). A piece is drawn as a relief, a
picture of heights in px of the game's screen, with masks for what's laid into it (red enamel, gold, embers). forge()
turns that into a real mesh of dark iron, photographed from straight above by Cycles in the light of a fire and the moon, so
every groove throws its own shadow. Rust and wear come from scanned metal (art/sources/polyhaven), and iron is rubbed bright
wherever it stands out.

Px are the game's at 1600 x 900; x to the right, y up, the origin in the middle of the piece.
"""
import math
import os
import sys
import tempfile

import bpy
import numpy as np
from mathutils import Vector

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import painted as P  # noqa: E402
from brush import blur, clouds, look_up, shown, smooth  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SCANS = os.path.join(ROOT, "art", "sources", "polyhaven")
# Points of a relief, and px of its photograph, for each px of the game.
FINE = 4
# How many px of the game one tile of a scan covers.
SCAN_TILE = 300.0
# The fire, low and to the left, and the moon, low and behind: which way each lies, its color, how strong it is.
FIRE = (Vector((-0.58, 0.66, 0.46)).normalized(), (1.0, 0.74, 0.47), 5.2)
MOON = (Vector((0.70, -0.60, 0.34)).normalized(), (0.42, 0.57, 1.0), 2.4)

GOLD = np.array((0.150, 0.090, 0.034), np.float32)
# Enamel: dark red glass melted into a hollow in the iron, for words to stand on.
WINE = (0.022, 0.0026, 0.0028)


class Iron:
    """A kind of iron: its color, what gathers in its grooves, where it's rubbed bright, what its rust is tinted with and how
    much of that it has; and the moon it's seen by."""
    def __init__(self, color, soot, bare, tint, rust, moon):
        self.color, self.soot, self.bare, self.tint = (np.array(value, np.float32) for value in (color, soot, bare, tint))
        self.rust, self.moon = rust, moon


# Stained dark red: frames, buttons, the HUD. (A blue moon would turn it purple.)
RED = Iron((0.044, 0.0052, 0.0052), (0.0050, 0.0012, 0.0012), (0.40, 0.088, 0.062), (0.62, 0.20, 0.15), 0.25,
           (MOON[0], (0.80, 0.70, 0.85), 1.7))
# As it comes from the fire: the mouse and the tree's emblems.
GREY = Iron((0.036, 0.035, 0.037), (0.016, 0.014, 0.014), (0.27, 0.255, 0.24), (0.62, 0.46, 0.38), 1.0, MOON)

_scans = {}


def scan(name, kind="diff"):
    """A scanned surface, rows from the top: linear color, or the plain values of its other maps."""
    key = (name, kind)
    if key not in _scans:
        folder = os.path.join(SCANS, name)
        path = next(os.path.join(folder, file) for file in sorted(os.listdir(folder)) if "_%s_" % kind in file)
        image = bpy.data.images.load(path)
        image.colorspace_settings.name = "Non-Color"
        wide, high = image.size
        pixels = np.empty(wide * high * 4, np.float32)
        image.pixels.foreach_get(pixels)
        bpy.data.images.remove(image)
        pixels = pixels.reshape(high, wide, 4)[::-1, :, :3].copy()
        if kind in ("diff", "albedo"):
            pixels = np.where(pixels <= 0.04045, pixels / 12.92, ((pixels + 0.055) / 1.055) ** 2.4).astype(np.float32)
        _scans[key] = pixels
    return _scans[key]


def scanned(field, x, y, tile=SCAN_TILE):
    """A scan (any channels) at places in px."""
    if field.ndim == 2:
        return look_up(field, x / tile, -y / tile)
    return np.stack([look_up(field[..., i], x / tile, -y / tile) for i in range(field.shape[2])], axis=-1)


# --- Drawing heights ----------------------------------------------------------------------------------

def bench(width, height):
    """The places x, y of every point of a relief width by height px."""
    w, h = round(width * FINE), round(height * FINE)
    x = (np.arange(w, dtype=np.float32) + 0.5) / FINE - width / 2.0
    y = height / 2.0 - (np.arange(h, dtype=np.float32) + 0.5) / FINE
    return np.meshgrid(x, y)


def rectangle(x, y, width, height, corner=0.0):
    """How far inside a rectangle a place is (px; less than 0 outside), its corners cut off corner px in."""
    a, b = width / 2.0 - np.abs(x), height / 2.0 - np.abs(y)
    inside = np.minimum(a, b)
    return np.minimum(inside, (a + b - corner) / math.sqrt(2.0)) if corner else inside


def step(inside, edge, high, soft=1.0):
    """A step of high px, edge px in, its shoulder soft px wide."""
    return smooth(edge - soft * 0.5, edge + soft * 0.5, inside) * high


def bead(distance, radius):
    """A round bar's height over its middle line."""
    return np.sqrt(np.maximum(radius * radius - distance * distance, 0.0))


def braid(along, across, period, swing, thick, strands=3):
    """A plait of round strands running along an axis: heights (0 between the strands), repeating every period px."""
    turn = 2.0 * math.pi * along / period
    out = np.zeros_like(along)
    for k in range(strands):
        phase = turn + 2.0 * math.pi * k / strands
        middle = swing * np.sin(phase)
        lean = np.cos(np.arctan(swing * 2.0 * math.pi / period * np.cos(phase)))
        away = np.abs(across - middle) * lean
        over = 0.5 + 0.5 * np.sin(2.0 * phase + (0.0 if strands == 3 else math.pi / 2.0))
        lift = bead(away, thick)
        out = np.maximum(out, np.where(away < thick, lift + thick * 0.95 * over, 0.0))
    return out


def ribbons(along, across, period, swing, wide):
    """Two ribbons that wind round each other down a band, as northern carvers cut them: straight, turned sharply at the
    band's edges, each with a line down its middle; over at one crossing, under at the next. Heights, 0 to about 1.6."""
    out = np.zeros_like(along)
    for k in range(2):
        t = (along / period + 0.5 * k) % 1.0
        # Up, along the edge, down, along the other edge.
        saw = np.abs(((t + 0.25) % 1.0) - 0.5) * 4.0 - 1.0
        flat = 0.62
        middle = swing * np.clip(saw / flat, -1.0, 1.0)
        steep = np.where(np.abs(saw) < flat, math.cos(math.atan(swing * 4.0 / (period * flat))), 1.0)
        away = np.abs(across - middle) * steep
        ribbon = smooth(wide / 2.0 + 0.35, wide / 2.0 - 0.45, away) * (1.0 - 0.6 * smooth(0.95, 0.35, away))
        # Which one lies on top changes from crossing to crossing.
        over = 0.5 + 0.5 * np.sin(2.0 * math.pi * (along / period) + math.pi * k)
        edge = smooth(wide / 2.0 + 1.5, wide / 2.0 + 0.5, away)
        lifted = ribbon * (1.0 + 0.6 * over)
        out = np.where(edge * (over > 0.5) > 0.5, lifted, np.maximum(out, lifted)) if k else lifted
        if k == 0:
            first, first_over = lifted, over
            first_edge = edge
    # (Where the first lies over the second, it takes its place back, with a gap on either side.)
    out = np.where((first_over > 0.5) & (first_edge > 0.5), first, out)
    return out


def stud(x, y, side):
    """A square block with a pyramid on its point cut into it: heights over the block's foot, and how far inside it a place is."""
    inside = rectangle(x, y, side, side)
    point = side / 2.0 - 3.6 - (np.abs(x) + np.abs(y))
    raised = step(inside, 0.3, 3.0, 1.0) - step(inside, 2.6, 2.2, 0.8)
    return raised + np.maximum(np.minimum(point * 0.62, 4.2), 0.0), inside


def knot(x, y, radius, folds, turns, thick, deep=0.36, spin=0.0):
    """An endless knot as a rosette: one strand going round turns times while it swings in and out folds times."""
    t = np.linspace(0.0, 2.0 * math.pi, 1400, endpoint=False, dtype=np.float32)
    away = radius * (1.0 - deep + deep * np.cos(folds * t))
    angle = turns * t + spin
    px, py, pz = away * np.cos(angle), away * np.sin(angle), thick * 0.62 * (1.0 + np.sin(folds * t))
    out = np.zeros(x.size, np.float32)
    flat_x, flat_y = x.ravel(), y.ravel()
    near = np.nonzero(np.hypot(flat_x, flat_y) < radius + thick + 1.0)[0]
    for part in np.array_split(near, max(len(near) // 6000, 1)):
        d2 = (flat_x[part, None] - px) ** 2 + (flat_y[part, None] - py) ** 2
        height = np.where(d2 < thick * thick, np.sqrt(np.maximum(thick * thick - d2, 0.0)) + pz, 0.0)
        out[part] = height.max(axis=1)
    return out.reshape(x.shape)


# --- Photographing them -------------------------------------------------------------------------------

def _picture(name, values):
    """A Blender image of values (rows from the top)."""
    high, wide = values.shape[:2]
    if values.ndim == 2:
        values = np.repeat(values[..., None], 3, axis=2)
    image = bpy.data.images.new(name, wide, high, alpha=False, float_buffer=True)
    image.colorspace_settings.name = "Non-Color"
    full = np.ones((high, wide, 4), np.float32)
    full[..., :3] = values[::-1]
    image.pixels.foreach_set(full.ravel())
    return image


def _material(maps):
    material = bpy.data.materials.new("metal")
    material.use_nodes = True
    nodes, links = material.node_tree.nodes, material.node_tree.links
    shader = nodes["Principled BSDF"]
    for key, socket in (("color", "Base Color"), ("rough", "Roughness"), ("metal", "Metallic"), ("glow", "Emission Color")):
        if key not in maps:
            continue
        node = nodes.new("ShaderNodeTexImage")
        node.image = _picture(key, maps[key])
        node.interpolation = 'Linear'
        node.extension = 'EXTEND'
        links.new(node.outputs["Color"], shader.inputs[socket])
    shader.inputs["Specular IOR Level"].default_value = 0.22
    if "glow" in maps:
        shader.inputs["Emission Strength"].default_value = 1.0
    return material


def _mesh(height, cover):
    high, wide = height.shape
    unit = 1.0 / (FINE * 100.0)
    x = (np.arange(wide, dtype=np.float32) + 0.5 - wide / 2.0) * unit
    y = (high / 2.0 - np.arange(high, dtype=np.float32) - 0.5) * unit
    gx, gy = np.meshgrid(x, y)
    keep = cover > 0.5
    quads = keep[:-1, :-1] & keep[1:, :-1] & keep[1:, 1:] & keep[:-1, 1:]
    index = np.arange(high * wide, dtype=np.int32).reshape(high, wide)
    faces = np.stack([index[1:, :-1][quads], index[1:, 1:][quads], index[:-1, 1:][quads], index[:-1, :-1][quads]], axis=1)
    used, faces = np.unique(faces, return_inverse=True)
    faces = faces.reshape(-1, 4)
    points = np.stack([gx.ravel()[used], gy.ravel()[used], height.ravel()[used] / 100.0], axis=1).astype(np.float32)
    mesh = bpy.data.meshes.new("relief")
    mesh.vertices.add(len(points))
    mesh.vertices.foreach_set("co", points.ravel())
    mesh.loops.add(faces.size)
    mesh.loops.foreach_set("vertex_index", faces.astype(np.int32).ravel())
    mesh.polygons.add(len(faces))
    mesh.polygons.foreach_set("loop_start", np.arange(0, faces.size, 4, dtype=np.int32))
    mesh.polygons.foreach_set("use_smooth", np.ones(len(faces), bool))
    uv = mesh.uv_layers.new(name="UVMap")
    places = np.stack([(used % wide + 0.5) / wide, 1.0 - (used // wide + 0.5) / high], axis=1).astype(np.float32)
    uv.data.foreach_set("uv", places[faces.ravel()].ravel())
    mesh.update(calc_edges=True)
    obj = bpy.data.objects.new("relief", mesh)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def _sky(scene, moon):
    """What the metal mirrors: a dark night, warm toward the fire and cold toward the moon."""
    world = bpy.data.worlds.new("night")
    scene.world = world
    world.use_nodes = True
    nodes, links = world.node_tree.nodes, world.node_tree.links
    place = nodes.new("ShaderNodeTexCoord")
    color = nodes.new("ShaderNodeCombineXYZ")
    for i, value in enumerate((0.045, 0.047, 0.056)):
        color.inputs[i].default_value = value
    total = color.outputs[0]
    for way, tint, power, near in ((FIRE[0], FIRE[1], 1.5, 0.35), (moon[0], moon[1], 0.75, 0.45)):
        toward = nodes.new("ShaderNodeVectorMath")
        toward.operation = 'DOT_PRODUCT'
        toward.inputs[1].default_value = way
        links.new(place.outputs["Generated"], toward.inputs[0])
        reach = nodes.new("ShaderNodeMapRange")
        reach.interpolation_type = 'SMOOTHSTEP'
        reach.inputs["From Min"].default_value = near
        reach.inputs["To Max"].default_value = power
        links.new(toward.outputs["Value"], reach.inputs["Value"])
        light = nodes.new("ShaderNodeVectorMath")
        light.operation = 'SCALE'
        light.inputs[0].default_value = tint
        links.new(reach.outputs["Result"], light.inputs["Scale"])
        add = nodes.new("ShaderNodeVectorMath")
        links.new(total, add.inputs[0])
        links.new(light.outputs["Vector"], add.inputs[1])
        total = add.outputs["Vector"]
    links.new(total, nodes["Background"].inputs["Color"])


def shoot(width, height, samples=48, moon=MOON):
    """The scene from straight above, width x height px round the origin: premultiplied linear RGBA, FINE times as large."""
    scene = bpy.context.scene
    camera = bpy.data.objects.new("camera", bpy.data.cameras.new("camera"))
    camera.data.type = 'ORTHO'
    camera.data.ortho_scale = max(width, height) / 100.0
    camera.location = (0.0, 0.0, 10.0)
    scene.collection.objects.link(camera)
    scene.camera = camera
    for way, color, power in (FIRE, moon):
        sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", 'SUN'))
        sun.data.energy, sun.data.color, sun.data.angle = power, color, math.radians(9.0)
        sun.rotation_euler = way.to_track_quat('Z', 'Y').to_euler()
        scene.collection.objects.link(sun)
    _sky(scene, moon)
    P.setup_cycles(samples)
    scene.cycles.use_denoising = True
    scene.render.film_transparent = True
    scene.render.resolution_x, scene.render.resolution_y = round(width * FINE), round(height * FINE)
    scene.render.resolution_percentage = 100
    scene.view_settings.view_transform = 'Raw'
    scene.render.image_settings.file_format = 'OPEN_EXR'
    scene.render.image_settings.color_mode = 'RGBA'
    path = os.path.join(tempfile.mkdtemp(), "piece.exr")
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    image = bpy.data.images.load(path)
    wide, high = image.size
    pixels = np.empty(wide * high * 4, np.float32)
    image.pixels.foreach_get(pixels)
    bpy.data.images.remove(image)
    os.remove(path)
    return pixels.reshape(high, wide, 4)[::-1].copy()


def forge(height, cover, gold=None, ember=None, bright=1.0, rust=None, worn=1.0, seed=0, samples=48, enamel=None, glaze=WINE, iron=RED):
    """Photographs a relief in iron: premultiplied RGBA as a screen shows it. Masks (0 to 1) of what's laid into it: gold;
    enamel, glass in the color glaze; ember, how hot it glows. rust: how much, the iron's own when it's left out."""
    rust = iron.rust if rust is None else rust
    P.reset_scene()
    high, wide = height.shape
    x, y = bench(wide / FINE, high / FINE)
    x, y = x + 71.0 * seed, y - 43.0 * seed
    height = height.astype(np.float32)
    stands_out = height - blur(height, 1.6 * FINE)
    broad = height - blur(height, 4.5 * FINE)
    metal, metal_arm = scanned(scan("rusty_metal_02"), x, y), scanned(scan("rusty_metal_02", "arm"), x, y)
    flakes = metal.mean(axis=-1)
    flakes = flakes / max(float(flakes.mean()), 1e-3)
    patches = look_up(clouds(np.random.default_rng(3), 1.9, 1.0, 40, 256), x / 420.0, y / 420.0)
    # Dark iron, rust in the hollows and here and there on the flat, soot in the grooves.
    rusty = np.clip(smooth(0.62, 1.0, patches) * 0.55 + smooth(-0.1, -0.9, broad) * 0.5, 0.0, 1.0) * rust
    color = iron.color * bright * (0.55 + 0.45 * flakes[..., None])
    color = color * (1.0 - 0.8 * rusty[..., None]) + metal * iron.tint * 0.34 * rusty[..., None]
    rough = np.clip(0.36 + 0.30 * metal_arm[..., 1] + 0.18 * rusty, 0.0, 1.0)
    if gold is not None:
        dirt = smooth(0.25, 0.8, patches * 0.5 + flakes * 0.28)[..., None]
        color = color * (1.0 - gold[..., None]) + GOLD * (0.55 + 0.45 * dirt) * gold[..., None]
        rough = rough * (1.0 - gold) + (0.34 + 0.16 * (1.0 - dirt[..., 0])) * gold
    # Rubbed bright where hands and cloth pass over it.
    scratched = look_up(clouds(np.random.default_rng(7), 1.1, 6.0, 120, 512), x / 260.0, y / 90.0)
    rubbed = smooth(0.10, 0.75, stands_out * (0.7 + 0.6 * scratched)) * worn
    shine = iron.bare if gold is None else iron.bare * (1.0 - gold[..., None]) + np.array((0.44, 0.285, 0.12), np.float32) * gold[..., None]
    color = color * (1.0 - 0.72 * rubbed[..., None]) + shine * 0.72 * rubbed[..., None]
    rough = np.clip(rough - 0.16 * rubbed, 0.16, 1.0)
    sooty = smooth(-0.15, -1.5, stands_out + 0.5 * broad)[..., None]
    color = color * (1.0 - 0.85 * sooty) + iron.soot * 0.85 * sooty
    metallic = np.clip(1.0 - 0.75 * rusty - 0.6 * sooty[..., 0], 0.0, 1.0)
    grain = (flakes - 1.0) * 0.16 * (1.0 - 0.5 * (gold if gold is not None else 0.0)) + (scratched - 0.5) * 0.06
    if enamel is not None:
        # It pooled unevenly, and hands have dulled it.
        depth = (0.84 + 0.32 * patches) * (0.94 + 0.12 * scratched)
        color = color * (1.0 - enamel[..., None]) + np.array(glaze, np.float32) * depth[..., None] * enamel[..., None]
        rough = rough * (1.0 - enamel) + (0.44 + 0.10 * scratched) * enamel
        metallic = metallic * (1.0 - enamel)
        grain = grain * (1.0 - 0.9 * enamel)
    maps = {"color": np.clip(color, 0.0, 1.0), "rough": rough, "metal": metallic}
    if ember is not None:
        coals = look_up(clouds(np.random.default_rng(5), 1.5, 2.0, 60, 256), x / 120.0, y / 120.0)
        heat = ember * (0.45 + 0.9 * coals)
        maps["glow"] = np.stack([4.6 * heat, 0.80 * heat ** 1.8, 0.05 * heat ** 2.8], axis=-1)
    obj = _mesh(height + blur(grain, 0.5), cover)
    obj.data.materials.append(_material(maps))
    shot = shoot(wide / FINE, high / FINE, samples, iron.moon)
    alpha = shot[..., 3:4]
    seen = shown(shot[..., :3] / np.maximum(alpha, 1e-4)) * alpha
    return np.concatenate([seen, alpha], axis=-1).astype(np.float32)


def glassy(picture, glass, clear):
    """Lets what's behind a picture show through where glass (0 to 1) is, a share clear of it."""
    return picture * (1.0 - glass * clear)[..., None]


def shadowed(picture, reach, dark, down=0.0):
    """A premultiplied picture with its own soft shadow under it: reach and down in px of the game."""
    cast = blur(picture[..., 3], reach * FINE)
    if down:
        cast = np.roll(cast, round(down * FINE), axis=0)
    out = picture.copy()
    out[..., 3] = picture[..., 3] + (1.0 - picture[..., 3]) * np.clip(cast * dark, 0.0, 1.0)
    return out
