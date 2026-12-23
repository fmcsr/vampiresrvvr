"""The hero's weapons in detail: a longsword, a dagger, a bearded axe and a staff, of the same forge:
fullered steel worn bright at the edges and etched with a line of small marks, dark leather bound in
wire, and dark red enamel in the pommels. Each is built twice: fine, with its cords, wire, nicks and
rivets, and light, for the game; the fine one is baked into the light one's textures.

items.py exports them as the items' models and renders their icons. A weapon is built the way the hero
holds it (see items.py): the middle of its grip at the origin, its point up +Z, its flat sides facing
-Y and +Y.
"""
import math
import random

import bpy
import numpy
from mathutils import Matrix, Vector, noise

import boss_gear as W
import hero_coat as C
import painted as P
import skeleton as K

smooth, table = W.smooth, W.table


# --- Surfaces ----------------------------------------------------------------------------------------------------------------------

def _marks(name, count, seed, long):
    """A line of small marks, long times as long as it's tall, as an image: strokes, crosses, wedges and
    dots, no known script."""
    tall = 64
    wide = max(int(tall * long), tall)
    canvas = numpy.zeros((tall, wide), dtype=numpy.float32)
    rng = random.Random(seed)
    rows, columns = numpy.mgrid[0:tall, 0:wide].astype(numpy.float32)

    def stroke(ax, ay, bx, by, thick=2.6):
        dx, dy = bx - ax, by - ay
        t = numpy.clip(((columns - ax) * dx + (rows - ay) * dy) / max(dx * dx + dy * dy, 1e-6), 0.0, 1.0)
        far = numpy.hypot(columns - (ax + dx * t), rows - (ay + dy * t))
        canvas[:] = numpy.maximum(canvas, numpy.clip(thick - far, 0.0, 1.0))
    step = wide / (count + 1)
    for k in range(count):
        x, h = step * (k + 1), 17.0
        kind = rng.choice(("bar", "cross", "wedge", "twin", "gate", "dot"))
        lean = rng.uniform(-5.0, 5.0)
        if kind in ("bar", "cross"):
            stroke(x - lean, 32 - h, x + lean, 32 + h)
        if kind == "cross":
            stroke(x - 9, 32 + rng.uniform(-8, 8), x + 9, 32 + rng.uniform(-8, 8))
        if kind == "wedge":
            stroke(x - 9, 32 - h, x + 7, 32)
            stroke(x + 7, 32, x - 9, 32 + h)
        if kind == "twin":
            stroke(x - 6, 32 - h, x - 6, 32 + h)
            stroke(x + 6, 32 - h * 0.6, x + 6, 32 + h * 0.6)
        if kind == "gate":
            stroke(x - 8, 32 - h, x - 8, 32 + h)
            stroke(x + 8, 32 - h, x + 8, 32 + h)
            stroke(x - 8, 32 - h * 0.2, x + 8, 32 + h * 0.2)
        if kind == "dot":
            for y in (22, 42):
                stroke(x, y, x + 0.5, y, 4.2)
        stroke(x + step * 0.5, 31.5, x + step * 0.5 + 0.5, 32, 2.6)
    image = bpy.data.images.new(name, wide, tall, alpha=False, is_data=True)
    pixels = numpy.ones((tall, wide, 4), dtype=numpy.float32)
    pixels[..., :3] = canvas[..., None]
    image.pixels.foreach_set(pixels.ravel())
    image.pack()
    return image


def blade_steel(name, low, high, half=0.0072, marks=13, seed=3, color=(0.145, 0.15, 0.162)):
    """A blade's steel: polished along its length, the ground edges brighter, darker in the fuller, where a
    line of marks is etched from low to high metres up."""
    s = C.G.Gear(name)
    grind = s.noise(210.0, 5.0, 0.7, 0.15, (1.0, 1.0, 0.03))
    clouds = s.noise(13.0, 5.0, 0.62)
    metal = s.mix('MULTIPLY', 1.0, s.rgb(color), s.ramp(grind, [(0.34, (0.74, 0.74, 0.75)), (0.66, (1.2, 1.2, 1.21))]))
    metal = s.mix('MULTIPLY', 1.0, metal, s.ramp(clouds, [(0.35, (0.66, 0.65, 0.64)), (0.62, (1.1, 1.1, 1.12))]))
    near, _along = C._border(s)
    ground = s.map_range(near, 0.0098, 0.0078)
    metal = s.mix('MIX', s.math('MULTIPLY', ground, 0.75), metal, s.rgb((0.285, 0.29, 0.305)))
    metal = s.mix('MIX', s.math('MULTIPLY', s.map_range(near, 0.0022, 0.0004), 0.8), metal, s.rgb((0.42, 0.42, 0.43)))
    spots = s.math('MULTIPLY', s.map_range(s.noise(46.0, 6.0, 0.7), 0.6, 0.7), 0.55)
    metal = s.mix('MIX', spots, metal, s.rgb((0.05, 0.043, 0.038)))
    hollow = s.math('POWER', s.occlusion(0.02), 1.8)
    metal = s.mix('MIX', s.math('MULTIPLY', s.map_range(hollow, 0.9, 0.4), 0.7), metal, s.rgb((0.035, 0.028, 0.023)))
    # The etching.
    spot = s.coords.outputs['Object']
    place = s.nodes.new('ShaderNodeCombineXYZ')
    s.link(s.map_range(s.axis(spot, 'Z'), low, high), place.inputs[0])
    s.link(C._free(s, 'ADD', C._free(s, 'DIVIDE', s.axis(spot, 'X'), half * 2.0), 0.5), place.inputs[1])
    etched = s.nodes.new('ShaderNodeTexImage')
    etched.image, etched.extension = _marks(name + "_marks", marks, seed, (high - low) / (half * 2.0)), 'CLIP'
    s.link(place.outputs[0], etched.inputs['Vector'])
    cut = s.gray(etched.outputs['Color'])
    metal = s.mix('MIX', s.math('MULTIPLY', cut, 0.92), metal, s.rgb((0.014, 0.01, 0.008)))
    height = s.math('SUBTRACT', s.math('ADD', s.math('MULTIPLY', grind, 0.12), 0.5), s.math('MULTIPLY', cut, 0.5))
    rough = s.math('ADD', s.map_range(clouds, 0.32, 0.66, 0.4, 0.27), s.math('ADD', s.math('MULTIPLY', spots, 0.4), s.math('MULTIPLY', cut, 0.35)))
    return s.done(metal, rough, s.map_range(s.math('ADD', cut, spots), 0.0, 1.0, 0.86, 0.35), height, 0.0012, grime=(0.016, 0.012, 0.01), ash=0.0)


def grip_leather(name, tint=(0.05, 0.027, 0.018)):
    return C.saddle(name, tint, tile=0.12, rough=0.5, worn=0.8, sewn=0, ash=0.0)


def enamel(name, color=(0.24, 0.008, 0.012)):
    """Dark red enamel, crazed and glossy."""
    s = C.G.Gear(name)
    cells = s.voronoi(420.0, 'DISTANCE_TO_EDGE').outputs['Distance']
    cracks = s.map_range(cells, 0.05, 0.0)
    tint = s.mix('MIX', s.map_range(s.noise(90.0, 4.0), 0.4, 0.65), s.rgb(tuple(c * 0.45 for c in color)), s.rgb(color))
    tint = s.mix('MIX', s.math('MULTIPLY', cracks, 0.6), tint, s.rgb((0.02, 0.004, 0.004)))
    return s.done(tint, 0.16, 0.0, cracks, 0.0004, grime=(0.02, 0.004, 0.004), ash=0.0)


def haft_wood(name, tint=(0.3, 0.27, 0.25)):
    """Old ash wood, dark with hands and weather, its grain running up the haft."""
    s = C.G.Gear(name)
    plank = s.scan("weathered_planks", 0.55)
    grain = s.noise(95.0, 6.0, 0.7, 0.35, (1.0, 1.0, 0.045))
    color = s.mix('MULTIPLY', 1.0, plank, s.rgb(tint))
    color = s.mix('MIX', 0.6, color, s.ramp(grain, [(0.34, (0.018, 0.0105, 0.0065)), (0.5, (0.062, 0.036, 0.021)), (0.66, (0.125, 0.077, 0.045))]))
    color = s.mix('MIX', s.math('MULTIPLY', s.edges(0.004, 0.4), 0.5), color, s.rgb((0.17, 0.115, 0.07)))
    return s.done(color, 0.62, 0.0, grain, 0.0016, grime=(0.012, 0.008, 0.006), ash=0.0)


# --- Shapes --------------------------------------------------------------------------------------------------------------------------

class Forge:
    """A weapon being made: its fine parts and its light ones."""

    def __init__(self, name):
        self.name, self.fine, self.light = name, [], []

    def add(self, fine, surface, light=None):
        """light: the light mesh of the part, or how many triangles to leave of the fine one, or 0 for
        none (it only shows in the textures)."""
        C.right_side_out(fine)
        if light is None or isinstance(light, int):
            if light != 0:
                copy = C._copy(fine, fine.name + "_light")
                if light:
                    K._light(copy, light)
                self.light.append(copy)
        else:
            self.light.append(C.right_side_out(light))
        fine.data.materials.clear()
        fine.data.materials.append(surface)
        for polygon in fine.data.polygons:
            polygon.material_index = 0
        self.fine.append(fine)

    def finish(self, size=1024, reach=0.003):
        light = P.join(self.light, self.name)
        light.data.name = self.name
        for name in [a.name for a in light.data.attributes if a.name in ("edge", "along")]:
            light.data.attributes.remove(light.data.attributes[name])
        for fine in self.fine:
            while len(fine.data.uv_layers) > 0:
                fine.data.uv_layers.remove(fine.data.uv_layers[-1])
        fine = P.join(self.fine, self.name + "_fine")
        P.setup_cycles(32)
        C.bake(light, fine, size, "weapon_" + self.name.lower(), reach)
        bpy.data.objects.remove(fine)
        return light


def blade(name, low, long, wide, thick, fuller=0.0, fuller_to=0.72, tip=0.16, bevel=0.0085, rows=300, nicks=0.0, seed=0.0, light=False):
    """A double-edged blade from low up, long, wide(t) half across and thick(t) half through: ground to its
    edges in bevels, a fuller of half its width down the middle of each side."""
    rings, edge = [], []
    rng = random.Random(seed)
    bites = [(rng.uniform(0.12, 0.92), rng.choice((-1, 1)), rng.uniform(0.0006, 0.0017)) for _k in range(11)]
    steps = 26 if light else rows
    for i in range(steps + 1):
        t = i / steps if not light else [0.0, 0.03, 0.1, 0.2, 0.3, 0.4, 0.5, 0.6, 0.68, 0.72, 0.76, 0.8, 0.84, 0.86, 0.88, 0.9, 0.92, 0.935, 0.95, 0.962, 0.972, 0.98, 0.987, 0.992, 0.996, 0.9985, 1.0][i]
        point = max(t - (1.0 - tip), 0.0) / tip
        w = wide(t) * max(1.0 - point ** 2.1, 0.0) ** 0.75 + 0.0002
        h = thick(t) * max(1.0 - point ** 2.6, 0.0) ** 0.7 + 0.0002
        b = min(bevel, w * 0.62)
        f = min(fuller * smooth(fuller_to + 0.04, fuller_to - 0.05, t), max(w - b - 0.0012, 0.0002)) + 0.0002
        d = 0.42 * h * smooth(0.0008, 0.004, f) if fuller else 0.0
        sides = []
        for side in (-1, 1):
            out = w
            if nicks and not light:
                out -= nicks * abs(noise.noise(Vector((t * 190.0, side * 3.0, seed)))) ** 1.5
                for at, which, deep in bites:
                    if which == side:
                        out -= deep * math.exp(-((t - at) * long / 0.0022) ** 2)
            sides.append(out)
        z = low + long * t
        half = [(-sides[0], 0.0), (-(w - b), -h), (-f, -h), (-f * 0.62, -h + d * 0.8), (0.0, -h + d), (f * 0.62, -h + d * 0.8), (f, -h), (w - b, -h)]
        ring = [Vector((x, y, z)) for x, y in half] + [Vector((sides[1], 0.0, z))] + [Vector((x, -y, z)) for x, y in half[:0:-1]]
        rings.append(ring)
        edge += [max(w - abs(p.x), 0.0) for p in ring]
    made = W.loft(name, rings, True, 26.0)
    return C.mark(made, edge, [0.0] * len(edge))


def oval(profile, sides=24, flat=0.8, cords=0.0, pitch=0.011):
    """A grip turned round +Z from [(z, radius)], flattened front to back; cords raises the leather over a
    cord wound under it."""
    rings = []
    for z, r in profile:
        ring = []
        for j in range(sides):
            a = math.tau * j / sides
            out = r + cords * (0.5 + 0.5 * math.cos((z / pitch + j / sides) * math.tau)) ** 1.6
            ring.append(Vector((math.cos(a) * out, math.sin(a) * out * flat, z)))
        rings.append(ring)
    return W.loft("grip", rings, True, 50.0)


def wire(profile, pitch, lift, radius=0.00065, flat=0.8, phase=0.5):
    """Wire wound round a grip between its cords."""
    low, high = profile[0][0], profile[-1][0]
    turns = (high - low) / pitch
    points = []
    for k in range(int(turns * 18)):
        t = k / (turns * 18.0)
        z = low + (high - low) * t
        a = -(z / pitch - phase) * math.tau
        r = table(z, profile) + lift
        points.append(Vector((math.cos(a) * r, math.sin(a) * r * flat, z)))
    return W.tube("wire", points, radius, 5)


def steps(low, high, count):
    return [low + (high - low) * k / count for k in range(count + 1)]


def quillons(name, half, middle, rise, size, sides=8, count=33):
    """A crossguard: a square bar thickest at the grip, swept toward the point, its ends drawn out into
    faceted buds."""
    rings = []
    for k in range(count):
        u = -1.0 + 2.0 * k / (count - 1)
        x, a = u * half, abs(u)
        tall = table(a, [(0.0, 1.0), (0.12, 0.98), (0.24, 0.62), (0.62, 0.5), (0.8, 0.58), (0.87, 0.95), (0.93, 1.02), (0.97, 0.75), (1.0, 0.2)]) * size
        deep = table(a, [(0.0, 1.08), (0.12, 1.05), (0.24, 0.7), (0.62, 0.55), (0.8, 0.6), (0.87, 0.92), (0.93, 0.98), (0.97, 0.7), (1.0, 0.2)]) * size
        z = middle + rise * a ** 2.4
        rings.append([Vector((x, math.sin(math.tau * (j + 0.5) / sides) * deep, z + math.cos(math.tau * (j + 0.5) / sides) * tall)) for j in range(sides)])
    return W.loft(name, rings, True, 30.0)


def wheel(name, middle, radius, deep, sides=10, recess=0.5):
    """A faceted wheel pommel facing -Y and +Y, hollowed for its inlay."""
    rings = []
    for y, r in ((-0.72, recess * 0.96), (-0.98, recess), (-1.0, recess * 1.22), (-0.78, 0.87), (-0.36, 1.0), (0.36, 1.0), (0.78, 0.87), (1.0, recess * 1.22), (0.98, recess), (0.72, recess * 0.96)):
        rings.append([Vector((math.sin(math.tau * (j + 0.5) / sides) * r * radius, y * deep, middle + math.cos(math.tau * (j + 0.5) / sides) * r * radius)) for j in range(sides)])
    return W.loft(name, rings, True, 24.0)


def cabochon(name, at, radius, deep, side):
    """A low domed inlay facing -Y or +Y."""
    rings = [[Vector((math.sin(math.tau * j / 16) * radius * r, side * y * deep, math.cos(math.tau * j / 16) * radius * r)) + Vector(at) for j in range(16)]
             for y, r in ((0.0, 1.0), (0.5, 0.94), (0.85, 0.7), (1.0, 0.35))]
    made = W.loft(name, rings, True, 50.0)
    return W.outward(made, Vector(at) - Vector((0.0, side * 0.01, 0.0)))


def chape(name, low, high, wide, thick, cusp, sides=20):
    """A cuff hugging the blade's foot, its upper lip rising to a point in the middle: the rain guard."""
    rings = []
    for k, (t, grow) in enumerate(((0.0, 0.9), (0.02, 1.0), (0.35, 0.97), (0.7, 0.93), (0.96, 0.92), (1.0, 0.82))):
        ring = []
        for j in range(sides):
            a = math.tau * j / sides
            c, s = math.cos(a), math.sin(a)
            x = math.copysign(abs(c) ** 0.7, c) * wide * grow
            y = math.copysign(abs(s) ** 0.8, s) * thick * grow
            ring.append(Vector((x, y, low + (high - low) * t + cusp * t * (1.0 - min(abs(x) / wide, 1.0)) ** 1.3)))
        rings.append(ring)
    return W.loft(name, rings, True, 40.0)


def sword():
    """The longsword: a tapering blade with a long fuller and a line of marks in it, a guard swept toward
    the point, a leather rain guard, a grip in cord, leather and wire, and a faceted wheel pommel inlaid
    with dark red enamel. 1.12 m in the game."""
    f = Forge("Sword")
    steel = blade_steel("sword_steel", 0.17, 0.62)
    fittings = C.plate("sword_fittings", (0.12, 0.118, 0.12), bright=0.85, rust=0.35, rough=0.38)
    leather, dark, red = grip_leather("sword_grip"), grip_leather("sword_flap", (0.03, 0.018, 0.013)), enamel("sword_enamel")
    silver = C.plate("sword_silver", (0.24, 0.235, 0.22), bright=0.8, rust=0.1, rough=0.3)
    wide = lambda t: table(t, [(0.0, 0.0268), (0.06, 0.0255), (0.5, 0.0222), (0.84, 0.0186), (1.0, 0.0175)])
    thick = lambda t: table(t, [(0.0, 0.0036), (0.5, 0.0029), (0.85, 0.0021), (1.0, 0.0017)])
    shape = dict(low=0.084, long=0.816, wide=wide, thick=thick, fuller=0.0072, fuller_to=0.7, tip=0.17, seed=7)
    f.add(blade("blade", nicks=0.0011, rows=420, **shape), steel, blade("blade_light", light=True, **shape))
    f.add(quillons("guard", 0.103, 0.079, 0.021, 0.0125, count=45), fittings, 330)
    f.add(chape("rain_guard", 0.088, 0.121, 0.0292, 0.0072, 0.017), dark, 150)
    for side in (-1, 1):
        # A small stud pins the rain guard, and lines cross the guard's middle.
        f.add(W.stud((0.0, side * 0.0136, 0.079), (0.0, side, 0.0), 0.0062, 0.45), silver, 0)
    profile = [(-0.0655, 0.0128), (-0.045, 0.0142), (-0.015, 0.0156), (0.01, 0.0158), (0.04, 0.0146), (0.067, 0.0131)]
    fine = [(z, table(z, profile)) for z in steps(-0.0655, 0.067, 150)]
    f.add(oval(fine, 32, 0.82, 0.0019), leather, oval([(z, r + 0.0011) for z, r in profile], 12, 0.82))
    f.add(wire(profile, 0.011, 0.0006), silver, 0)
    for z in (-0.066, 0.0665):
        f.add(W.turned("ferrule", [(z - 0.0035, 0.0125), (z - 0.003, 0.0163), (z, 0.0169), (z + 0.003, 0.0163), (z + 0.0035, 0.0125)], 20), fittings, 70)
    f.add(wheel("pommel", -0.0925, 0.0252, 0.0134), fittings, 190)
    f.add(W.turned("neck", [(-0.0765, 0.0085), (-0.0665, 0.0112)], 8), fittings, 0)
    f.add(W.turned("peen", [(-0.1235, 0.0022), (-0.1225, 0.0046), (-0.1185, 0.0058), (-0.115, 0.0052)], 8), fittings, 40)
    for side in (-1, 1):
        f.add(cabochon("inlay", (0.0, side * 0.0096, -0.0925), 0.0121, 0.0042, side), red, 60)
        f.add(W.ring("bezel", (0.0, side * 0.0131, -0.0925), 0.0135, 0.0011, 24, 6, Matrix.Rotation(math.radians(90.0), 4, 'X')), silver, 0)
    return f.finish(2048)


def dagger():
    """The dagger: a broad, stiff blade with a short fuller, a small swept guard and the longsword's grip
    and pommel in small."""
    f = Forge("Dagger")
    steel = blade_steel("dagger_steel", 0.085, 0.2, 0.0055, 5, 11)
    fittings = C.plate("dagger_fittings", (0.12, 0.118, 0.12), bright=0.85, rust=0.35, rough=0.38)
    leather, red = grip_leather("dagger_grip", (0.034, 0.02, 0.014)), enamel("dagger_enamel")
    silver = C.plate("dagger_silver", (0.24, 0.235, 0.22), bright=0.8, rust=0.1, rough=0.3)
    wide = lambda t: table(t, [(0.0, 0.0205), (0.1, 0.0212), (0.5, 0.0188), (1.0, 0.0135)])
    thick = lambda t: table(t, [(0.0, 0.0036), (0.6, 0.003), (1.0, 0.0019)])
    shape = dict(low=0.058, long=0.315, wide=wide, thick=thick, fuller=0.0062, fuller_to=0.5, tip=0.42, bevel=0.0078, seed=17)
    f.add(blade("blade", nicks=0.0009, rows=220, **shape), steel, blade("blade_light", light=True, **shape))
    f.add(quillons("guard", 0.058, 0.0545, 0.013, 0.0102, count=37), fittings, 280)
    profile = [(-0.049, 0.0118), (-0.03, 0.0133), (0.0, 0.0143), (0.025, 0.0135), (0.045, 0.0122)]
    fine = [(z, table(z, profile)) for z in steps(-0.049, 0.045, 110)]
    f.add(oval(fine, 32, 0.84, 0.0017, 0.0095), leather, oval([(z, r + 0.001) for z, r in profile], 12, 0.84))
    f.add(wire(profile, 0.0095, 0.0006, 0.0006, 0.84), silver, 0)
    for z in (-0.0495, 0.0445):
        f.add(W.turned("ferrule", [(z - 0.003, 0.0115), (z - 0.0026, 0.0152), (z, 0.0157), (z + 0.0026, 0.0152), (z + 0.003, 0.0115)], 18), fittings, 60)
    f.add(wheel("pommel", -0.0695, 0.0192, 0.0112), fittings, 170)
    for side in (-1, 1):
        f.add(cabochon("inlay", (0.0, side * 0.008, -0.0695), 0.0092, 0.0036, side), red, 50)
        f.add(W.ring("bezel", (0.0, side * 0.0109, -0.0695), 0.0103, 0.001, 20, 6, Matrix.Rotation(math.radians(90.0), 4, 'X')), silver, 0)
    return f.finish(512)


def axe_head(name, fine):
    """The bearded head, forged thick at its eye and drawn thin to a long curved edge."""
    across, up = (30, 40) if fine else (9, 12)
    rings, edge = [], []
    for i in range(across + 1):
        u = i / across
        low = table(u, [(0.0, 0.452), (0.2, 0.468), (0.42, 0.462), (0.62, 0.42), (0.82, 0.365), (1.0, 0.33)])
        high = table(u, [(0.0, 0.548), (0.2, 0.54), (0.42, 0.55), (0.62, 0.57), (0.82, 0.598), (1.0, 0.622)])
        thick = table(u, [(0.0, 0.0165), (0.15, 0.0125), (0.5, 0.0085), (0.82, 0.0052), (1.0, 0.0003)])
        front, back = [], []
        for j in range(up + 1):
            v = j / up
            z = low + (high - low) * v
            bow = 0.03 * (1.0 - (2.0 * v - 1.05) ** 2) * u ** 2.0
            x = 0.012 + 0.172 * u + bow
            rim = thick * (0.55 + 0.45 * smooth(0.0, 0.1, min(v, 1.0 - v)))
            if fine:
                x -= 0.0009 * abs(noise.noise(Vector((z * 120.0, 0.0, 4.0)))) * smooth(0.97, 1.0, u)
                rim += 0.0009 * noise.noise(Vector((x * 34.0, z * 34.0, 1.0))) * smooth(0.86, 0.6, u)
            front.append(Vector((x, -rim, z)))
            back.append(Vector((x, rim, z)))
            edge.append((1.0 - u) * 0.19)
        edge += edge[-(up + 1):][::-1]
        rings.append(front + back[::-1])
    made = W.loft(name, rings, True, 30.0)
    return C.mark(made, edge, [0.0] * len(edge))


def axe():
    """The bearded axe: a dark forged head with a bright honed edge and langets riveted down the haft of
    old ash, bound in leather where it's held and shod in iron."""
    f = Forge("Axe")
    honed = blade_steel("axe_steel", 0.0, 0.01, color=(0.1, 0.102, 0.108), marks=1)
    iron = C.plate("axe_iron", (0.085, 0.084, 0.086), bright=0.75, rust=0.5, rough=0.46)
    wood, leather = haft_wood("axe_haft"), grip_leather("axe_grip")
    f.add(axe_head("head", True), honed, axe_head("head_light", False))
    # The eye round the haft, its poll behind.
    square = lambda z, x0, x1, y: [Vector((x0, -y * 0.8, z)), Vector((x0 + 0.004, -y, z)), Vector((x1, -y, z)), Vector((x1, y, z)), Vector((x0 + 0.004, y, z)), Vector((x0, y * 0.8, z))]
    f.add(W.loft("eye", [square(0.452, -0.024, 0.02, 0.0205), square(0.457, -0.027, 0.03, 0.0232), square(0.5, -0.0285, 0.034, 0.0242), square(0.543, -0.027, 0.03, 0.0232), square(0.548, -0.024, 0.02, 0.0205)], True, 30.0), iron)
    f.add(W.loft("poll", [[Vector((x, y * w, 0.5 + z * h)) for y, z in ((-1, -1), (1, -1), (1, 1), (-1, 1))] for x, w, h in ((-0.026, 0.017, 0.03), (-0.04, 0.0135, 0.022), (-0.046, 0.0165, 0.026), (-0.052, 0.0135, 0.022))], True, 30.0), iron)
    path = [Vector((0.006 * math.sin((z + 0.32) * 4.2), 0.0, z)) for z in steps(-0.33, 0.57, 60)]
    girth = lambda z: table(z, [(-0.33, 0.0225), (-0.27, 0.0185), (0.0, 0.0172), (0.3, 0.0168), (0.57, 0.0182)])
    body = lambda points, sides: W.loft("haft", [[Vector((p.x + math.cos(math.tau * j / sides) * girth(p.z) * 1.12, math.sin(math.tau * j / sides) * girth(p.z) * 0.92, p.z)) for j in range(sides)] for p in points], True, 60.0)
    f.add(body(path, 20), wood, body(path[::6], 9))
    for side in (-1, 1):
        f.add(W.loft("langet", [[Vector((x * w, side * (0.0178 + y), z)) for x, y in ((-1, 0.0), (1, 0.0), (0.7, 0.0034), (-0.7, 0.0034))] for z, w in ((0.455, 0.011), (0.33, 0.0095), (0.305, 0.0115), (0.29, 0.003))], True, 40.0), iron)
        for z in (0.42, 0.365, 0.313):
            f.add(W.stud((0.0, side * 0.0208, z), (0.0, side, 0.0), 0.0052, 0.6), iron, 0)
    profile = [(-0.12, 0.0192), (-0.06, 0.0198), (0.0, 0.0198), (0.06, 0.0196), (0.115, 0.0188)]
    wrap = lambda points, sides, cords: W.loft("wrap", [[Vector((0.006 * math.sin((z + 0.32) * 4.2) + math.cos(math.tau * j / sides) * 1.1 * (r + cords * abs(math.sin((z / 0.024 + j / sides) * math.pi)) ** 0.5),
                                                                     math.sin(math.tau * j / sides) * 0.93 * (r + cords * abs(math.sin((z / 0.024 + j / sides) * math.pi)) ** 0.5), z)) for j in range(sides)] for z, r in points], True, 50.0)
    f.add(wrap([(z, table(z, profile)) for z in steps(-0.12, 0.115, 160)], 28, 0.0022), leather, wrap([(z, r + 0.0012) for z, r in profile], 11, 0.0))
    bend = lambda z: Vector((0.006 * math.sin((z + 0.32) * 4.2), 0.0, 0.0))
    for z, r in ((-0.318, 0.0265), (0.118, 0.0212), (0.245, 0.0212)):
        f.add(W.turned("band", [(z - 0.011, r - 0.002), (z - 0.0095, r), (z - 0.005, r + 0.0012), (z + 0.005, r + 0.0012), (z + 0.0095, r), (z + 0.011, r - 0.002)], 18, at=bend(z)), iron, 90)
    f.add(W.turned("butt", [(-0.352, 0.004), (-0.348, 0.014), (-0.338, 0.021), (-0.325, 0.0245)], 14, at=bend(-0.33)), iron, 80)
    return f.finish()


def staff():
    """The staff: a gnarled length of dark wood bound in iron and leather, iron claws at its head round a red
    stone (a part of its own, so the game can light it)."""
    f = Forge("Staff")
    wood, iron, leather = haft_wood("staff_wood", (0.24, 0.215, 0.2)), C.plate("staff_iron", (0.085, 0.084, 0.086), bright=0.75, rust=0.45, rough=0.46), grip_leather("staff_grip")
    top = 0.72

    def course(z):
        return Vector((math.sin((z + 0.8) * 4.7) * 0.013, math.cos((z + 0.8) * 3.3) * 0.009 - 0.004, z))

    def shaft(count, sides, knots):
        rings = []
        for z in steps(-0.78, top + 0.01, count):
            girth = table(z, [(-0.78, 0.018), (-0.6, 0.0215), (0.0, 0.0205), (0.5, 0.0235), (0.7, 0.031), (0.73, 0.026)])
            ring = []
            for j in range(sides):
                a = math.tau * j / sides
                twist = a + z * 7.0
                r = girth * (1.0 + 0.09 * math.sin(twist * 3.0) + 0.05 * math.sin(twist * 5.0 + 1.0))
                if knots:
                    for at, side, big in ((-0.42, 0.8, 0.007), (-0.2, 3.6, 0.006), (0.27, 2.0, 0.008), (0.45, 5.1, 0.006)):
                        turn = math.atan2(math.sin(a - side), math.cos(a - side))
                        r += big * math.exp(-((z - at) / 0.017) ** 2 - (turn / 0.55) ** 2)
                    r += 0.0012 * noise.noise(Vector((math.cos(twist) * 5.0, math.sin(twist) * 5.0, z * 11.0)))
                ring.append(course(z) + Vector((math.cos(a) * r, math.sin(a) * r, 0.0)))
            rings.append(ring)
        return W.loft("shaft", rings, True, 60.0)
    f.add(shaft(260, 28, True), wood, shaft(46, 10, True))
    f.add(W.loft("wrap", [[course(z) + Vector((math.cos(math.tau * j / 26), math.sin(math.tau * j / 26), 0.0)) * (0.0242 + 0.0022 * abs(math.sin((z / 0.022 + j / 26) * math.pi)) ** 0.5) for j in range(26)] for z in steps(-0.13, 0.13, 170)], True, 50.0), leather,
          W.loft("wrap_light", [[course(z) + Vector((math.cos(math.tau * j / 10), math.sin(math.tau * j / 10), 0.0)) * 0.0262 for j in range(10)] for z in steps(-0.13, 0.13, 5)], True, 50.0))
    for z, r in ((-0.765, 0.0215), (-0.135, 0.0268), (0.135, 0.0268), (0.6, 0.0315), (0.69, 0.0365)):
        f.add(W.turned("band", [(z - 0.012, r - 0.003), (z - 0.0105, r), (z - 0.0055, r + 0.0016), (z + 0.0055, r + 0.0016), (z + 0.0105, r), (z + 0.012, r - 0.003)], 20, at=course(z) - Vector((0.0, 0.0, z))), iron, 100)
    f.add(W.turned("spike", [(-0.845, 0.001), (-0.8, 0.0095), (-0.775, 0.0195)], 8, at=course(-0.77) - Vector((0.0, 0.0, -0.77))), iron, 30)
    middle = course(top)
    for k in range(4):
        a = math.tau * k / 4 + 0.4
        way = Vector((math.cos(a), math.sin(a), 0.0))
        lean = Vector((-way.y, way.x, 0.0))
        points = W.spline([middle + way * r + lean * s + Vector((0.0, 0.0, z)) for r, s, z in ((0.03, 0.0, -0.05), (0.036, 0.0, 0.0), (0.062, 0.004, 0.05), (0.066, 0.01, 0.1), (0.046, 0.016, 0.15), (0.02, 0.018, 0.182), (0.014, 0.018, 0.2))], 5)
        f.add(W.tube("claw", points, [table(i / (len(points) - 1), [(0.0, 0.006), (0.2, 0.0098), (0.55, 0.0082), (0.85, 0.005), (1.0, 0.0008)]) for i in range(len(points))], 7, 0.75), iron, 130)
    made = f.finish()
    stone = W.loft("stone", [[middle + Vector((math.cos(math.tau * (j + 0.5 * (i % 2)) / 7) * r, math.sin(math.tau * (j + 0.5 * (i % 2)) / 7) * r, z)) for j in range(7)] for i, (z, r) in enumerate(((0.032, 0.004), (0.05, 0.03), (0.085, 0.043), (0.125, 0.035), (0.158, 0.004)))], True, 10.0)
    glass = bpy.data.materials.new("gem_red")
    glass.use_nodes = True
    glass.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value = (0.35, 0.012, 0.012, 1.0)
    glass.node_tree.nodes['Principled BSDF'].inputs['Roughness'].default_value = 0.08
    stone.data.materials.append(glass)
    stone.data.uv_layers.new(name="UVMap")
    joined = P.join([made, stone], "Staff")
    joined.data.name = "Staff"
    return joined


BUILDERS = {"Sword": sword, "Dagger": dagger, "Axe": axe, "Staff": staff}
