"""Fire flipbooks: real fire for the fire particles. Small fires are simulated with Mantaflow, rendered
from the side in Cycles as glowing gas on black and packed into atlases that the fire shader plays
over each particle's life (shaders/fx/fire.gdshader). See art/README.md for how to run it.

blender --background --factory-startup --python art/blender/fire_flipbook.py -- [name ...] [--rebake] [--pack]

There are two (FLIPBOOKS): the flame, fuel from a burner that catches, licks upward in tongues and
burns out (the fire particles), and the burst, fuel flung out in every direction that blooms into a
ragged fireball and burns away (the fireballs). Name them to build only those.

A bake is kept in art/build/fire_flipbook/<name>/ with its scene (<name>.blend), so a later run only
renders and packs again; --rebake simulates again (after changing the simulation's settings), and
--pack only packs the frames already rendered there. Mantaflow runs on many threads, so a new bake
differs a little from the last one.

An atlas, textures/fx/<atlas>, holds its frames row by row from the top left. Its red channel is the
fire seen from the front and its green channel the same fire seen from the side (blue is empty), so
a particle can show one of four fires: either view or its mirror image, which is the fire seen from
behind (glowing gas has no front or back). A value is the glow's heat, sqrt(1 - exp(-glow / scale))
with the scale at the 99.9th percentile of the glow: dim edges keep their detail and only the
hottest cores saturate, softly.
"""
import math
import os
import struct
import sys
import zlib

import bmesh
import bpy
import numpy as np
from mathutils import Euler, Vector

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import painted as P  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
BUILD = os.path.join(ROOT, "art", "build", "fire_flipbook")
TEXTURES = os.path.join(ROOT, "textures", "fx")

# Frames are rendered this many times larger and averaged down: smooth edges, less noise.
SUPERSAMPLE = 2
SAMPLES = 8
# Ray marching step through the gas, in cells of the simulation.
VOLUME_STEP = 0.5
# The two views (the atlases' red and green channels): name, angle (radians) around the fire.
VIEWS = (("front", 0.0), ("side", math.pi * 0.5))
# Fades every frame to black this close to its edges (px), so no quad edge ever shows.
EDGE = 10
# The atlases' frames go this many to a row.
COLUMNS = 8
FPS = 24

# The flipbooks, in metres with z up. domain: width, depth and height of the gas, standing on z = 0,
# simulated at resolution cells along its longest side. gas: Mantaflow's domain settings. emitter:
# where the fuel comes out (a squashed sphere: center, radii) and how (Mantaflow's flow settings).
# fuel: (frame, amount) keys, changing linearly in between; nothing at all comes out after the last.
# particles: a spray of particles from the emitter that leave the fuel along their paths (count,
# (first, last) frame they leave, lifetime in frames, speed in m/s, drag), or None. texture: the size
# of the patches the emitter's cloud texture breaks the fuel into, and how far it drifts over the
# simulation. turbulence: a field of turbulence rising through the fire (strength, size in m, speed
# in m/s), or None. flame: the flame field's glow, none below the floor, then rising as the power of
# the rest (see flame_material()). frames: the first frame rendered and how many. view: the bottom
# and the height (m) of what the camera sees, its width following frame_size (px).
FLIPBOOKS = {
    # A small fire: fuel and a little smoke from a flat burner just above the floor, pushed up and
    # out, in pulses that each lick higher than the last ebb; the gas is slowed down a little, has
    # no smoke buoyancy but strong heat buoyancy, vortices that curl the flames, smoke that
    # dissolves and noise that breaks the flames' edges into fine tongues. A field of turbulence
    # drifting up makes it sway and lick to the sides. It catches, burns and, once the fuel stops,
    # rises off the burner and burns out by the last frame.
    "flame": {
        "atlas": "fire_flipbook.png", "frame_size": (256, 352), "frames": (4, 40),
        "domain": (1.6, 1.6, 2.4), "resolution": 128,
        "gas": {"time_scale": 0.7, "alpha": 0.0, "beta": 2.5, "vorticity": 0.15, "use_dissolve_smoke": True,
                "dissolve_speed": 18, "burning_rate": 0.9, "flame_smoke": 0.3, "flame_vorticity": 1.0,
                "flame_ignition": 1.25, "flame_max_temp": 3.0, "use_noise": True, "noise_scale": 2,
                "noise_strength": 0.6, "noise_pos_scale": 2.5, "noise_time_anim": 0.2},
        "emitter": ((0.0, 0.0, 0.12), (0.14, 0.14, 0.06),
                    {"flow_type": 'BOTH', "flow_behavior": 'INFLOW', "flow_source": 'MESH', "surface_distance": 1.5,
                     "volume_density": 1.0, "density": 0.25, "temperature": 1.5, "use_initial_velocity": True,
                     "velocity_coord": (0.0, 0.0, 0.6), "velocity_normal": 0.2}),
        "fuel": ((1, 2.2), (4, 1.2), (7, 2.4), (10, 1.1), (13, 2.2), (16, 1.3), (19, 2.4), (22, 1.2), (25, 2.2),
                 (28, 1.4), (31, 2.3), (34, 1.3), (36, 2.0), (37, 0.0)),
        "particles": None, "texture": (0.06, 1.0), "turbulence": (3.0, 0.25, 1.0), "flame": (0.4, 1.5),
        "view": (0.04, 1.75),
    },
    # A burst: fuel (and a little smoke) flung out in every direction by a spray of particles in the
    # middle of the air, which leave it along their paths (the gas can't be squeezed, so pushing it
    # out from one point would not spread it); it blooms into a ragged, rolling fireball, rises a
    # little and burns away.
    "burst": {
        "atlas": "fire_burst.png", "frame_size": (256, 256), "frames": (2, 28),
        "domain": (2.0, 2.0, 2.4), "resolution": 128,
        "gas": {"time_scale": 0.7, "alpha": 0.0, "beta": 0.6, "vorticity": 0.4, "use_dissolve_smoke": True,
                "dissolve_speed": 15, "burning_rate": 0.35, "flame_smoke": 0.3, "flame_vorticity": 1.5,
                "flame_ignition": 1.25, "flame_max_temp": 3.0, "use_noise": True, "noise_scale": 2,
                "noise_strength": 1.0, "noise_pos_scale": 2.5, "noise_time_anim": 0.2},
        "emitter": ((0.0, 0.0, 0.9), (0.15, 0.15, 0.15),
                    {"flow_type": 'BOTH', "flow_behavior": 'INFLOW', "density": 0.3, "temperature": 2.0,
                     "use_initial_velocity": True, "velocity_factor": 1.0, "subframes": 5, "use_particle_size": False,
                     "particle_size": 4.0}),
        "fuel": ((1, 2.4), (8, 2.4), (9, 0.0)),
        "particles": (1500, (1, 4), 8, 1.4, 0.6), "texture": (0.08, 0.5), "turbulence": None, "flame": (0.4, 1.5),
        "view": (0.0, 2.0),
    },
}


# --- The simulation --------------------------------------------------------------------------------

def build_scene(name, spec):
    P.reset_scene()
    scene = bpy.context.scene
    scene.render.fps = FPS
    first, count = spec["frames"]
    scene.frame_start = 1
    scene.frame_end = first + count
    domain = build_domain(name, spec, scene.frame_end)
    build_emitter(spec, scene.frame_end)
    return domain


def build_domain(name, spec, last_frame):
    width, depth, height = spec["domain"]
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for vert in bm.verts:
        vert.co = Vector((vert.co.x * width, vert.co.y * depth, (vert.co.z + 0.5) * height))
    domain = P.mesh_object("domain", bm)
    modifier = domain.modifiers.new("Fluid", 'FLUID')
    modifier.fluid_type = 'DOMAIN'
    settings = modifier.domain_settings
    settings.domain_type = 'GAS'
    settings.resolution_max = spec["resolution"]
    settings.use_adaptive_domain = False
    for key, value in spec["gas"].items():
        setattr(settings, key, value)
    settings.cache_type = 'ALL'
    settings.cache_directory = os.path.join(BUILD, name, "cache")
    settings.cache_data_format = 'OPENVDB'
    settings.cache_noise_format = 'OPENVDB'
    settings.cache_frame_start = 1
    settings.cache_frame_end = last_frame
    return domain


def build_emitter(spec, last_frame):
    """The emitter pours out fuel (or a spray of particles carries it out) through a drifting cloud
    texture, so it burns unevenly."""
    center, radii, flow_settings = spec["emitter"]
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=24, v_segments=12, radius=1.0)
    for vert in bm.verts:
        vert.co = Vector(tuple(vert.co[axis] * radii[axis] for axis in range(3)))
    emitter = P.mesh_object("emitter", bm)
    emitter.location = center
    emitter.hide_render = True
    particles = None
    if spec["particles"]:
        count, (start, end), lifetime, speed, drag = spec["particles"]
        particles = emitter.modifiers.new("particles", 'PARTICLE_SYSTEM').particle_system
        motion = particles.settings
        motion.count = count
        motion.frame_start = start
        motion.frame_end = end
        motion.lifetime = lifetime
        motion.lifetime_random = 0.5
        motion.emit_from = 'FACE'
        motion.normal_factor = speed
        motion.factor_random = speed * 0.6
        motion.drag_factor = drag
        motion.effector_weights.gravity = 0.0
        motion.render_type = 'NONE'
    modifier = emitter.modifiers.new("Fluid", 'FLUID')
    modifier.fluid_type = 'FLOW'
    flow = modifier.flow_settings
    for key, value in flow_settings.items():
        setattr(flow, key, value)
    if particles:
        flow.flow_source = 'PARTICLES'
        flow.particle_system = particles
    patches, drift = spec["texture"]
    texture = bpy.data.textures.new("fuel", 'CLOUDS')
    texture.noise_scale = patches
    texture.noise_depth = 2
    texture.contrast = 1.6
    flow.use_texture = True
    flow.noise_texture = texture
    flow.texture_size = 1.0
    bpy.context.preferences.edit.keyframe_new_interpolation_type = 'LINEAR'
    for frame, fuel in spec["fuel"]:
        flow.fuel_amount = fuel
        flow.keyframe_insert("fuel_amount", frame=frame)
    # Nothing at all comes out once the fuel stops, so what is left leaves the emitter.
    for frame, on in ((1, True), (spec["fuel"][-1][0], False)):
        flow.use_inflow = on
        flow.keyframe_insert("use_inflow", frame=frame)
    for frame, offset in ((1, 0.0), (last_frame, drift)):
        flow.texture_offset = offset
        flow.keyframe_insert("texture_offset", frame=frame)
    if spec["turbulence"]:
        strength, size, rise = spec["turbulence"]
        bpy.ops.object.effector_add(type='TURBULENCE')
        turbulence = bpy.context.active_object
        turbulence.field.strength = strength
        turbulence.field.size = size
        turbulence.field.flow = 0.0
        for frame in (1, last_frame):
            turbulence.location = (center[0], center[1], center[2] + rise * (frame - 1) / FPS)
            turbulence.keyframe_insert("location", frame=frame)
    return emitter


def flame_material(spec):
    """Emission only, white glow on black: none below the floor of the flame field (the burned-out
    haze), then rising as the power of the rest, so the flames have crisp edges and hot cores."""
    floor_value, power_value = spec["flame"]
    material = bpy.data.materials.new("flame")
    material.use_nodes = True
    nodes = material.node_tree.nodes
    links = material.node_tree.links
    nodes.clear()
    flame = nodes.new('ShaderNodeAttribute')
    flame.attribute_name = "flame"
    floor = nodes.new('ShaderNodeMapRange')
    floor.clamp = True
    floor.inputs['From Min'].default_value = floor_value
    links.new(flame.outputs['Fac'], floor.inputs['Value'])
    power = nodes.new('ShaderNodeMath')
    power.operation = 'POWER'
    power.inputs[1].default_value = power_value
    links.new(floor.outputs['Result'], power.inputs[0])
    emission = nodes.new('ShaderNodeEmission')
    emission.inputs['Color'].default_value = (1.0, 1.0, 1.0, 1.0)
    links.new(power.outputs[0], emission.inputs['Strength'])
    output = nodes.new('ShaderNodeOutputMaterial')
    links.new(emission.outputs['Emission'], output.inputs['Volume'])
    return material


def bake(name, domain):
    with bpy.context.temp_override(object=domain, active_object=domain, selected_objects=[domain]):
        bpy.ops.fluid.free_all()
        bpy.ops.fluid.bake_all()
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(BUILD, name, name + ".blend"))
    print("BAKED", name)


# --- Rendering ---------------------------------------------------------------------------------------

def view_camera(spec, name, angle):
    """An orthographic camera looking level at the fire from angle around it."""
    bottom, height = spec["view"]
    data = bpy.data.cameras.new(name)
    data.type = 'ORTHO'
    data.sensor_fit = 'VERTICAL'
    data.ortho_scale = height
    data.clip_start = 0.1
    data.clip_end = 20.0
    camera = bpy.data.objects.new(name, data)
    bpy.context.scene.collection.objects.link(camera)
    camera.location = (math.sin(angle) * 6.0, -math.cos(angle) * 6.0, bottom + height * 0.5)
    camera.rotation_euler = Euler((math.pi * 0.5, 0.0, angle))
    return camera


def render(name, spec):
    scene = bpy.context.scene
    domain = bpy.data.objects["domain"]
    domain.data.materials.clear()
    domain.data.materials.append(flame_material(spec))
    P.setup_cycles(SAMPLES)
    scene.cycles.use_denoising = False
    scene.cycles.max_bounces = 0
    # Ray marching rather than unbiased (and far noisier) volume sampling: the glow is all there is.
    scene.cycles.volume_biased = True
    scene.cycles.volume_step_rate = VOLUME_STEP
    scene.render.resolution_x = spec["frame_size"][0] * SUPERSAMPLE
    scene.render.resolution_y = spec["frame_size"][1] * SUPERSAMPLE
    scene.render.resolution_percentage = 100
    scene.render.film_transparent = False
    world = bpy.data.worlds.new("black")
    world.use_nodes = True
    world.node_tree.nodes['Background'].inputs['Strength'].default_value = 0.0
    scene.world = world
    scene.view_settings.view_transform = 'Standard'
    settings = scene.render.image_settings
    settings.file_format = 'OPEN_EXR'
    settings.color_depth = '32'
    settings.color_mode = 'RGB'
    first, count = spec["frames"]
    scene.frame_start = first
    scene.frame_end = first + count - 1
    for view, angle in VIEWS:
        scene.camera = view_camera(spec, view, angle)
        scene.render.filepath = os.path.join(BUILD, name, "frames", view + "_")
        bpy.ops.render.render(animation=True)
        print("RENDERED", name, view)


# --- The atlas ---------------------------------------------------------------------------------------

def load_view(name, spec, view):
    """The view's frames as glow: frame count x height x width, top row first."""
    width, height = spec["frame_size"]
    first, count = spec["frames"]
    frames = np.zeros((count, height, width), np.float32)
    for index in range(count):
        path = os.path.join(BUILD, name, "frames", f"{view}_{first + index:04d}.exr")
        image = bpy.data.images.load(path, check_existing=False)
        pixels = np.empty(image.size[0] * image.size[1] * 4, np.float32)
        image.pixels.foreach_get(pixels)
        bpy.data.images.remove(image)
        glow = pixels.reshape(height * SUPERSAMPLE, width * SUPERSAMPLE, 4)[::-1, :, 0]
        frames[index] = glow.reshape(height, SUPERSAMPLE, width, SUPERSAMPLE).mean(axis=(1, 3))
    return frames


def edge_fade(width, height):
    """1 inside a frame, falling smoothly to 0 at its edges."""
    def ramp(count):
        t = np.clip(np.minimum(np.arange(count) + 0.5, count - np.arange(count) - 0.5) / EDGE, 0.0, 1.0)
        return t * t * (3.0 - 2.0 * t)
    return np.outer(ramp(height), ramp(width))


def pack(name, spec):
    glow = np.stack([load_view(name, spec, view) for view, _angle in VIEWS])
    scale = float(np.percentile(glow[glow > 1.0e-4], 99.9))
    width, height = spec["frame_size"]
    heat = np.sqrt(1.0 - np.exp(-glow / scale)) * edge_fade(width, height)
    count = spec["frames"][1]
    atlas = np.zeros((math.ceil(count / COLUMNS) * height, COLUMNS * width, 3), np.uint8)
    for index in range(count):
        y, x = (index // COLUMNS) * height, (index % COLUMNS) * width
        for channel in range(len(VIEWS)):
            atlas[y:y + height, x:x + width, channel] = np.round(heat[channel, index] * 255.0).astype(np.uint8)
    path = os.path.join(TEXTURES, spec["atlas"])
    os.makedirs(TEXTURES, exist_ok=True)
    write_png(path, atlas)
    # Fire this bright at the sides or the top was cut off by the frame (the bottom is where it stands).
    edges = max(float(glow[..., :EDGE].max()), float(glow[..., -EDGE:].max()), float(glow[:, :, :EDGE].max()))
    print("PACKED %s: %d frames of %dx%d px, %.2f MB; glow scale %.4f, brightest at the sides and top %.2f of it" % (
            path, count, width, height, os.path.getsize(path) / 1.0e6, scale, edges / scale))


def write_png(path, pixels):
    """An 8-bit PNG, RGB or RGBA, each row filtered the way that packs it best (as PNG optimizers do)."""
    height, width, channels = pixels.shape
    data = pixels.reshape(height, width * channels).astype(np.int16)
    left = np.zeros_like(data)
    left[:, channels:] = data[:, :-channels]
    up = np.zeros_like(data)
    up[1:] = data[:-1]
    up_left = np.zeros_like(data)
    up_left[1:, channels:] = data[:-1, :-channels]
    estimate = left + up - up_left
    near_left, near_up, near_up_left = np.abs(estimate - left), np.abs(estimate - up), np.abs(estimate - up_left)
    paeth = np.where((near_left <= near_up) & (near_left <= near_up_left), left, np.where(near_up <= near_up_left, up, up_left))
    filtered = [(data - guess) % 256 for guess in (0, left, up, (left + up) // 2, paeth)]
    cost = np.stack([np.minimum(rows, 256 - rows).sum(axis=1) for rows in filtered])
    best = cost.argmin(axis=0)
    stream = bytearray()
    for row in range(height):
        stream.append(int(best[row]))
        stream += filtered[best[row]][row].astype(np.uint8).tobytes()

    def chunk(kind, body):
        return struct.pack(">I", len(body)) + kind + body + struct.pack(">I", zlib.crc32(kind + body) & 0xFFFFFFFF)

    header = struct.pack(">IIBBBBB", width, height, 8, 6 if channels == 4 else 2, 0, 0, 0)
    with open(path, "wb") as file:
        file.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header) + chunk(b"IDAT", zlib.compress(bytes(stream), 9))
                   + chunk(b"IEND", b""))


def build(name, rebake, pack_only):
    spec = FLIPBOOKS[name]
    folder = os.path.join(BUILD, name)
    os.makedirs(folder, exist_ok=True)
    # Mantaflow writes its noise tile into the working folder as soon as the gas is set up, so that
    # is the build folder meanwhile.
    working = os.getcwd()
    os.chdir(folder)
    try:
        if not pack_only:
            blend = os.path.join(folder, name + ".blend")
            if rebake or not os.path.exists(blend):
                bake(name, build_scene(name, spec))
            else:
                bpy.ops.wm.open_mainfile(filepath=blend)
            render(name, spec)
        pack(name, spec)
    finally:
        os.chdir(working)


def main():
    arguments = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    names = [argument for argument in arguments if not argument.startswith("--")] or list(FLIPBOOKS)
    for name in names:
        build(name, "--rebake" in arguments, "--pack" in arguments)


if __name__ == "__main__":
    main()
