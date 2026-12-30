"""The other kinds of the hero's four weapons, each a shape and a make of its own: seven more swords, five more
axes, five more daggers (one of the pair he carries) and five more spears. Forged like the plain ones in
weapons.py, of its surfaces and shapes, fine and light, and held the same way: the middle of the grip at the
origin, the point up +Z, the flat sides facing -Y and +Y, and the edge, where there's only one, to +X.

A weapon must be told by its outline from as far as the game's camera is, so every one has a line no other of
its kind has: a hooked back, a wave, a square end, a moon. Up close, what its fittings are made of tells it.
"""
import math

import bpy
from mathutils import Matrix, Vector, noise

import boss_gear as W
import hero_coat as C
import weapons as A

smooth, table, steps, Forge = W.smooth, W.table, A.steps, A.Forge


# --- Surfaces ----------------------------------------------------------------------------------------------------------------------

def bronze(name, color=(0.33, 0.165, 0.055), green=0.5):
    """Old bronze: rubbed golden at its edges, brown on its faces, green where no hand gets to it."""
    s = C.G.Gear(name)
    clouds = s.noise(15.0, 5.0, 0.6)
    metal = s.mix('MULTIPLY', 1.0, s.rgb(color), s.ramp(clouds, [(0.34, (0.5, 0.48, 0.46)), (0.66, (1.15, 1.13, 1.08))]))
    scratches = s.noise(150.0, 6.0, 0.7, 0.2, (1.0, 1.0, 0.25))
    metal = s.mix('MULTIPLY', 1.0, metal, s.ramp(scratches, [(0.36, (0.8, 0.8, 0.8)), (0.64, (1.15, 1.15, 1.15))]))
    hollow = s.math('POWER', s.occlusion(0.02), 1.6)
    crust = s.math('MULTIPLY', s.map_range(hollow, 0.92, 0.5), s.map_range(s.noise(48.0, 6.0, 0.7), 0.4, 0.62, 0.0, green))
    metal = s.mix('MIX', crust, metal, s.rgb((0.05, 0.095, 0.07)))
    metal = s.mix('MIX', s.math('MULTIPLY', s.edges(0.0035, 0.32), 0.85), metal, s.rgb((0.62, 0.38, 0.15)))
    height = s.math('ADD', s.math('MULTIPLY', s.noise(34.0, 3.0, 0.5), 0.5), s.math('MULTIPLY', scratches, 0.15))
    return s.done(metal, s.math('ADD', s.map_range(clouds, 0.3, 0.7, 0.42, 0.29), s.math('MULTIPLY', crust, 0.4)), s.map_range(crust, 0.0, 0.5, 0.92, 0.2),
                  height, 0.0018, grime=(0.02, 0.014, 0.008), ash=0.0)


def bone(name, color=(0.42, 0.335, 0.21), long=0.02, dark=0.0):
    """Bone or horn, polished by hands: its grain along +Z, brown in the cracks; dark: how much of it is black horn."""
    s = C.G.Gear(name)
    grain = s.noise(170.0, 5.0, 0.7, 0.4, (1.0, 1.0, long * 3.0))
    cracks = s.map_range(s.noise(62.0, 7.0, 0.75, 1.2, (1.0, 1.0, 0.07)), 0.6, 0.66)
    tint = s.mix('MULTIPLY', 1.0, s.rgb(color), s.ramp(grain, [(0.32, (0.68, 0.62, 0.54)), (0.66, (1.14, 1.13, 1.1))]))
    if dark:
        tint = s.mix('MIX', s.math('MULTIPLY', s.map_range(s.noise(12.0, 4.0, 0.6, 0.6, (1.0, 1.0, 0.4)), 0.4, 0.62), dark), tint, s.rgb((0.024, 0.017, 0.012)))
    tint = s.mix('MIX', s.math('MULTIPLY', cracks, 0.7), tint, s.rgb((0.07, 0.04, 0.02)))
    tint = s.mix('MIX', s.math('MULTIPLY', s.edges(0.004, 0.4), 0.35), tint, s.rgb((0.62, 0.54, 0.38)))
    height = s.math('SUBTRACT', s.math('MULTIPLY', grain, 0.35), s.math('MULTIPLY', cracks, 0.5))
    return s.done(tint, 0.36, 0.0, height, 0.0012, grime=(0.03, 0.018, 0.009), ash=0.0)


def fittings(name):
    return C.plate(name, (0.12, 0.118, 0.12), bright=0.85, rust=0.35, rough=0.38)


def black_iron(name, rust=0.35):
    return C.plate(name, (0.05, 0.049, 0.053), bright=0.6, rust=rust, rough=0.46)


def silver(name):
    return C.plate(name, (0.24, 0.235, 0.22), bright=0.8, rust=0.1, rough=0.3)


RED = (0.17, 0.012, 0.012)


# --- Shapes --------------------------------------------------------------------------------------------------------------------------

def course(stops):
    """A smooth line in the plane of the blade through stops [(t, x, z)]: where it is at t."""
    def at(t):
        count = len(stops)
        for k in range(count - 1):
            (t0, *p0), (t1, *p1) = stops[k], stops[k + 1]
            if t <= t1 or k == count - 2:
                before = stops[k - 1] if k else stops[k]
                after = stops[k + 2] if k + 2 < count else stops[k + 1]
                u = min(max((t - t0) / (t1 - t0), 0.0), 1.0)
                got = []
                for axis in (0, 1):
                    m0 = (p1[axis] - before[axis + 1]) / max(t1 - before[0], 1e-6) * (t1 - t0)
                    m1 = (after[axis + 1] - p0[axis]) / max(after[0] - t0, 1e-6) * (t1 - t0)
                    got.append((2 * u ** 3 - 3 * u ** 2 + 1) * p0[axis] + (u ** 3 - 2 * u ** 2 + u) * m0
                               + (3 * u ** 2 - 2 * u ** 3) * p1[axis] + (u ** 3 - u ** 2) * m1)
                return Vector((got[0], 0.0, got[1]))
        raise ValueError("no such place")
    return at


def evenly(stops):
    """A number that runs smoothly through stops [(t, number)]: a thickness that changed its slope all at once would show
    as a crease across the steel."""
    at = course([(t, value, 0.0) for t, value in stops])
    return lambda t: at(t).x


def ribbon(name, back, edge, thick, rows, both=False, bevel=0.012, fuller=None, nicks=0.0, seed=0.0):
    """A blade between two lines, its back and its edge (each a course()), thick(t) half through. Sharp along the edge,
    along both if so told. fuller: (how far across from the back, half how wide, from t, to t), as shares of the width."""
    rings, near = [], []
    for i in range(rows + 1):
        t = i / rows
        a, b = back(t), edge(t)
        width = max((b - a).length, 0.0004)
        across = (b - a) / width
        h = max(thick(t), 0.0002)
        bite = nicks * abs(noise.noise(Vector((t * 170.0, 2.0, seed)))) ** 1.5
        notch = nicks * abs(noise.noise(Vector((t * 170.0, 7.0, seed)))) ** 1.5 if both else 0.0
        c = min(bevel, width * 0.36)
        middle, half, start, stop = fuller or (0.5, 0.02, 2.0, 3.0)
        open_now = smooth(start - 0.03, start + 0.05, t) * smooth(stop + 0.08, stop - 0.14, t) if fuller else 0.0
        half = max(half * width * open_now, 0.0002)
        middle = min(max(middle * width, (c if both else 0.003) + half + 0.0004), width - c - half - 0.0002)
        deep = 0.45 * h * open_now
        line = [(notch, 0.0), (c + notch, h)] if both else [(0.0, h * 0.62), (min(0.0022, width * 0.1), h)]
        line += [(middle - half, h), (middle - half * 0.62, h - deep * 0.8), (middle, h - deep), (middle + half * 0.62, h - deep * 0.8), (middle + half, h)]
        line += [(width - c, h * (1.0 if both else 0.86)), (width - bite, 0.0)]
        front = [a + across * d + Vector((0.0, -y, 0.0)) for d, y in line]
        rear = [a + across * d + Vector((0.0, y, 0.0)) for d, y in line[-2:(0 if both else None):-1]]
        rings.append(front + rear)
        far = [min(width - d, d if both else 1.0) for d, _y in line]
        near += far + far[-2:(0 if both else None):-1]
    made = W.loft(name, rings, True, 11.0)
    return C.mark(made, near, [0.0] * len(near))


def grip(f, low, high, girth, leather, wound=None, cord=0.0019, pitch=0.011, flat=0.82, ends=None):
    """A grip of leather over cord, wire wound between, ferrules at its ends."""
    profile = [(low + (high - low) * t, r) for t, r in girth]
    fine = [(z, table(z, profile)) for z in steps(low, high, int((high - low) * 1150))]
    f.add(A.oval(fine, 32, flat, cord, pitch), leather, A.oval([(z, r + cord * 0.55) for z, r in profile], 12, flat))
    if wound:
        f.add(A.wire(profile, pitch, 0.0006, 0.00065, flat), wound, 0)
    if ends:
        for z, r in ((low, profile[0][1]), (high, profile[-1][1])):
            f.add(W.turned("ferrule", [(z - 0.0035, r - 0.0004), (z - 0.003, r + 0.0034), (z, r + 0.004), (z + 0.003, r + 0.0034), (z + 0.0035, r - 0.0004)], 20), ends, 70)


def bar(name, half, middle, tall, deep, bend=0.0, sides=14, count=17, ends=0.62):
    """A crossguard as plain as a boat: a thick bar rounded at its ends, bending toward the point or (below 0) the hand."""
    rings = []
    for k in range(count):
        u = -1.0 + 2.0 * k / (count - 1)
        s = 1.0 - (1.0 - ends) * abs(u) ** 2.2 if abs(u) < 0.97 else ends * 0.45
        rings.append([Vector((u * half, math.sin(math.tau * j / sides) * deep * s, middle + bend * u * u + math.cos(math.tau * j / sides) * tall * s)) for j in range(sides)])
    return W.loft(name, rings, True, 40.0)


def ball(at, radius, sides=16, tall=1.0, deep=1.0):
    profile = [(-math.cos(math.pi * k / 10) * radius * tall, max(math.sin(math.pi * k / 10) * radius, 0.0003)) for k in range(11)]
    made = W.turned("ball", profile, sides, angle=60.0)
    made.data.transform(Matrix.Translation(at) @ Matrix.Diagonal((1.0, deep, 1.0, 1.0)))
    return made


def strap(name, points, wide, thick, sides=8):
    """A flat band of metal bent along points, its width across the bend (Y): a knuckle bow, a side ring."""
    rings = []
    count = len(points)
    for i, point in enumerate(points):
        ahead = (points[min(i + 1, count - 1)] - points[max(i - 1, 0)]).normalized()
        out = ahead.cross(Vector((0.0, 1.0, 0.0))).normalized()
        taper = 1.0 - 0.35 * abs(2.0 * i / (count - 1) - 1.0) ** 3
        rings.append([point + Vector((0.0, math.cos(math.tau * (j + 0.5) / sides) * wide * taper, 0.0)) + out * math.sin(math.tau * (j + 0.5) / sides) * thick for j in range(sides)])
    return W.loft(name, rings, True, 40.0)


def curve(stops, count):
    at = course([(k / (len(stops) - 1), *stop) for k, stop in enumerate(stops)])
    return [at(k / count) for k in range(count + 1)]


def bit(name, fine, lows, highs, thicks, start, reach, bow, at, across=(30, 40), few=(9, 12), side=1.0, dent=0.0009):
    """An axe's head: from its eye (start from the haft's middle) reach out to its edge, between lows(u) and highs(u) about at
    (x, z), u from the eye to the edge; bow: how far its edge curves out."""
    columns, rows = across if fine else few
    rings, near = [], []
    for i in range(columns + 1):
        u = i / columns
        low, high, thick = table(u, lows), table(u, highs), max(table(u, thicks), 0.0003)
        front, back = [], []
        for j in range(rows + 1):
            v = j / rows
            z = low + (high - low) * v
            x = start + reach * u + bow * (1.0 - (2.0 * v - 1.0) ** 2) * u ** 2.0
            rim = thick * (0.5 + 0.5 * smooth(0.0, 0.1, min(v, 1.0 - v)))
            if fine:
                x -= dent * abs(noise.noise(Vector((z * 120.0, side, 4.0)))) * smooth(0.97, 1.0, u)
                rim += 0.0009 * noise.noise(Vector((x * 34.0, z * 34.0, side))) * smooth(0.86, 0.6, u)
            front.append(Vector((at[0] + x * side, -rim, at[1] + z)))
            back.append(Vector((at[0] + x * side, rim, at[1] + z)))
        rings.append(front + back[::-1])
        near += [(1.0 - u) * reach] * (2 * (rows + 1))
    made = W.loft(name, rings, True, 30.0)
    return C.mark(made, near, [0.0] * len(near))


def beak(name, stops, fine):
    """A spike bent along stops [(x, z, half across, half through)], four-sided."""
    count = 40 if fine else 9
    line = course([(k / (len(stops) - 1), s[0], s[1]) for k, s in enumerate(stops)])
    wide = [(k / (len(stops) - 1), s[2]) for k, s in enumerate(stops)]
    deep = [(k / (len(stops) - 1), s[3]) for k, s in enumerate(stops)]
    rings = []
    for k in range(count + 1):
        t = k / count
        ahead = (line(min(t + 0.01, 1.0)) - line(max(t - 0.01, 0.0))).normalized()
        across = Vector((ahead.z, 0.0, -ahead.x))
        w, d = table(t, wide), table(t, deep)
        rings.append([line(t) + across * x * w + Vector((0.0, y * d, 0.0)) for x, y in ((-1.0, 0.0), (-0.35, -0.8), (0.35, -0.8), (1.0, 0.0), (0.35, 0.8), (-0.35, 0.8))])
    return W.loft(name, rings, True, 26.0)


def inlay(f, middle, out, radius, stone, rim, deep=0.004):
    """A round stone set into both faces of a pommel or an eye, in a thin rim; out: how far from the middle plane."""
    x, z = middle
    for side in (-1, 1):
        f.add(A.cabochon("inlay", (x, side * out, z), radius, deep, side), stone, 50)
        f.add(W.ring("bezel", (x, side * (out + 0.0012), z), radius * 1.12, 0.0011, 22, 6, Matrix.Rotation(math.radians(90.0), 4, 'X')), rim, 0)


# --- Swords --------------------------------------------------------------------------------------------------------------------------

def broadsword():
    """The old northern sword: broad and round-ended, a wide fuller down most of it, a bronze guard no longer than a hand is
    wide and a pommel of five lobes."""
    f = Forge("Broadsword")
    steel = A.blade_steel("broadsword_steel", 0.13, 0.6, 0.0105, 11, 41, (0.15, 0.148, 0.15))
    gold, leather, wire = bronze("broadsword_bronze"), A.grip_leather("broadsword_grip", (0.036, 0.022, 0.015)), silver("broadsword_silver")
    wide = lambda t: table(t, [(0.0, 0.0318), (0.5, 0.0296), (0.86, 0.0262), (1.0, 0.0255)])
    thick = evenly([(0.0, 0.0036), (0.6, 0.003), (1.0, 0.0018)])
    shape = dict(low=0.066, long=0.838, wide=wide, thick=thick, fuller=0.0112, fuller_to=0.8, tip=0.115, bevel=0.0095, seed=43)
    f.add(A.blade("blade", nicks=0.0013, rows=400, **shape), steel, A.blade("blade_light", light=True, **shape))
    f.add(bar("guard", 0.06, 0.0605, 0.0115, 0.0165), gold, 260)
    grip(f, -0.047, 0.049, [(0.0, 0.0138), (0.5, 0.0158), (1.0, 0.0142)], leather, wire)
    f.add(bar("pommel_foot", 0.041, -0.0555, 0.0085, 0.0155), gold, 200)
    for x, r in ((0.0, 0.0172), (0.0185, 0.0142), (-0.0185, 0.0142), (0.0335, 0.0102), (-0.0335, 0.0102)):
        f.add(ball((x, 0.0, -0.0655 - r * 0.35), r, 18, 1.05, 0.82), gold, 90 if r > 0.012 else 60)
    # Silver wire laid round the foot and the guard.
    for z, half, r in ((-0.0635, 0.036, 0.0012), (0.0735, 0.044, 0.0012)):
        ring = [Vector((math.cos(math.tau * k / 40) * half, math.sin(math.tau * k / 40) * 0.0135, z)) for k in range(41)]
        f.add(W.tube("line", ring, r, 6), wire, 0)
    return f.finish(1024)


def falchion():
    """A butcher's idea of a sword: one edge, swelling to a heavy belly near the point, its back cut off aslant."""
    f = Forge("Falchion")
    steel = A.blade_steel("falchion_steel", 0.0, 0.01, color=(0.11, 0.112, 0.12), marks=1)
    iron, leather, wire = black_iron("falchion_iron"), A.grip_leather("falchion_grip", (0.13, 0.014, 0.012)), silver("falchion_silver")
    back = course([(0.0, -0.0185, 0.082), (0.3, -0.0205, 0.3185), (0.6, -0.0215, 0.5572), (0.78, -0.0215, 0.7146), (0.84, -0.013, 0.7688), (0.92, 0.0095, 0.8415), (1.0, 0.038, 0.9131)])
    edge = course([(0.0, 0.0185, 0.082), (0.3, 0.0225, 0.3185), (0.6, 0.0365, 0.5572), (0.78, 0.0525, 0.7146), (0.87, 0.0585, 0.7927), (0.95, 0.052, 0.8675), (1.0, 0.0385, 0.9137)])
    thick = evenly([(0.0, 0.0042), (0.6, 0.0032), (0.9, 0.0024), (1.0, 0.0008)])
    f.add(ribbon("blade", back, edge, thick, 380, bevel=0.0155, fuller=(0.24, 0.075, 0.03, 0.72), nicks=0.0016, seed=3.0), steel,
          ribbon("blade_light", back, edge, thick, 30, bevel=0.0155, fuller=(0.24, 0.075, 0.03, 0.72)))
    # A guard like an S: up before the knuckles, down behind them.
    line = curve([(-0.088, 0.052), (-0.062, 0.049), (-0.03, 0.067), (0.0, 0.0755), (0.03, 0.084), (0.062, 0.102), (0.09, 0.099)], 34)
    f.add(W.tube("guard", line, [0.0062 + 0.0055 * smooth(0.55, 0.0, abs(k / 17.0 - 1.0)) for k in range(35)], 10, 1.1), iron, 260)
    for x, z in ((-0.092, 0.0515), (0.094, 0.0985)):
        f.add(ball((x, 0.0, z), 0.0105, 14), iron, 60)
    f.add(A.chape("collar", 0.082, 0.1, 0.0215, 0.0075, 0.006), iron, 120)
    grip(f, -0.062, 0.064, [(0.0, 0.0136), (0.35, 0.0158), (0.7, 0.0148), (1.0, 0.0135)], leather, wire, ends=iron)
    # The pommel leans over like a bird's head.
    f.add(beak("pommel", [(-0.002, -0.06, 0.016, 0.0125), (0.0, -0.074, 0.0215, 0.0155), (0.008, -0.09, 0.0215, 0.015), (0.022, -0.1, 0.0125, 0.0105), (0.031, -0.1, 0.0045, 0.004)], True), iron, 150)
    f.add(W.stud((0.004, -0.0125, -0.081), (0.0, -1.0, 0.0), 0.0058, 0.5), wire, 0)
    f.add(W.stud((0.004, 0.0125, -0.081), (0.0, 1.0, 0.0), 0.0058, 0.5), wire, 0)
    return f.finish(1024)


def saber():
    """A rider's blade: slim, long and curved, blued dark but for its edge, a brass bow over the knuckles."""
    f = Forge("Saber")
    steel = A.blade_steel("saber_steel", 0.0, 0.01, color=(0.07, 0.085, 0.125), marks=1)
    brass, leather, wire = bronze("saber_brass", (0.42, 0.24, 0.075), 0.25), A.grip_leather("saber_grip", (0.018, 0.016, 0.018)), bronze("saber_wire", (0.5, 0.3, 0.1), 0.0)
    back = course([(0.0, -0.0165, 0.08), (0.25, -0.0135, 0.29), (0.5, -0.0205, 0.5), (0.75, -0.0425, 0.705), (0.92, -0.069, 0.84), (1.0, -0.086, 0.902)])
    edge = course([(0.0, 0.0165, 0.08), (0.25, 0.0185, 0.29), (0.5, 0.0095, 0.5), (0.75, -0.0145, 0.71), (0.92, -0.048, 0.85), (1.0, -0.0855, 0.9025)])
    thick = evenly([(0.0, 0.0038), (0.6, 0.0029), (0.92, 0.002), (1.0, 0.0008)])
    f.add(ribbon("blade", back, edge, thick, 420, bevel=0.0095, fuller=(0.3, 0.16, 0.02, 0.8), nicks=0.0009, seed=9.0), steel,
          ribbon("blade_light", back, edge, thick, 30, bevel=0.0095, fuller=(0.3, 0.16, 0.02, 0.8)))
    f.add(bar("guard", 0.05, 0.0745, 0.0085, 0.0215, count=21, ends=0.5), brass, 240)
    bow = curve([(0.046, 0.0745), (0.066, 0.064), (0.077, 0.03), (0.073, -0.018), (0.058, -0.062), (0.03, -0.088), (0.006, -0.0915)], 36)
    f.add(strap("bow", bow, 0.0072, 0.0028), brass, strap("bow_light", bow[::3], 0.0072, 0.0028, 6))
    tail = curve([(-0.046, 0.0745), (-0.062, 0.071), (-0.073, 0.058), (-0.069, 0.047)], 14)
    f.add(W.tube("tail", tail, [0.0062 - 0.002 * k / 14 for k in range(15)], 8), brass, 70)
    f.add(A.chape("collar", 0.079, 0.099, 0.0195, 0.0068, 0.007), brass, 120)
    grip(f, -0.07, 0.066, [(0.0, 0.0145), (0.28, 0.0135), (0.6, 0.0158), (1.0, 0.0138)], leather, wire, cord=0.0021, pitch=0.0098, ends=brass)
    f.add(W.turned("pommel", [(-0.104, 0.003), (-0.1025, 0.0085), (-0.096, 0.0145), (-0.085, 0.0172), (-0.075, 0.0165), (-0.0695, 0.0148)], 20), brass, 110)
    return f.finish(1024)


def estoc():
    """Made to find the gaps in armor: hardly a blade at all, a stiff bright bar four-sided to its needle point, with rings to
    keep a finger over the guard."""
    f = Forge("Estoc")
    steel = A.blade_steel("estoc_steel", 0.0, 0.01, color=(0.2, 0.205, 0.215), marks=1)
    iron, horn, wire = silver("estoc_iron"), bone("estoc_bone", (0.33, 0.255, 0.155)), black_iron("estoc_wire")
    wide = lambda t: table(t, [(0.0, 0.0152), (0.12, 0.0132), (0.6, 0.0102), (1.0, 0.0078)])
    thick = evenly([(0.0, 0.0068), (0.5, 0.0058), (1.0, 0.0042)])
    shape = dict(low=0.082, long=0.9, wide=wide, thick=thick, tip=0.22, bevel=0.03, seed=51)
    f.add(A.blade("blade", nicks=0.0004, rows=380, **shape), steel, A.blade("blade_light", light=True, **shape))
    f.add(A.quillons("guard", 0.118, 0.078, 0.0, 0.0098, count=45), iron, 330)
    for side in (-1, 1):
        # The rings: a big one standing off the guard, a small one over the blade's foot.
        for out, up, radius, lean in ((0.024, 0.078, 0.026, 90.0), (0.0145, 0.098, 0.0155, 74.0)):
            hoop = W.ring("hoop", (0.0, 0.0, 0.0), radius, 0.0034, 26, 8, stretch=0.72)
            hoop.data.transform(Matrix.Translation((0.0, side * out, up)) @ Matrix.Rotation(math.radians(side * (90.0 - lean)), 4, 'X'))
            f.add(hoop, iron, 110)
    f.add(A.chape("collar", 0.082, 0.118, 0.0172, 0.0092, 0.0), iron, 110)
    profile = [(0.0, 0.0126), (0.3, 0.0142), (0.65, 0.0146), (1.0, 0.0126)]
    low, high = -0.068, 0.066
    # Carved in a twist, black wire lying in it.
    shape = [(low + (high - low) * t, r) for t, r in profile]
    fine = [(z, table(z, shape)) for z in steps(low, high, 160)]
    f.add(A.oval(fine, 36, 0.86, 0.0026, 0.0215), horn, A.oval([(z, r + 0.0014) for z, r in shape], 12, 0.86))
    f.add(A.wire(shape, 0.0215, 0.0006, 0.0009, 0.86), wire, 0)
    for z in (low, high):
        f.add(W.turned("ferrule", [(z - 0.0035, 0.0122), (z - 0.003, 0.0158), (z, 0.0164), (z + 0.003, 0.0158), (z + 0.0035, 0.0122)], 20), iron, 70)
    f.add(W.turned("pommel", [(-0.119, 0.0028), (-0.1175, 0.0072), (-0.113, 0.0092), (-0.1105, 0.0142), (-0.103, 0.0192), (-0.093, 0.0198), (-0.08, 0.0142), (-0.0705, 0.0112)], 8), iron, 130)
    return f.finish(1024)


def headsman():
    """The executioner's sword: broad and straight, square at the end, for it never had to stab; three holes let it sing."""
    f = Forge("Headsman")
    steel = A.blade_steel("headsman_steel", 0.15, 0.5, 0.0088, 9, 67, (0.128, 0.126, 0.128))
    brass, cord, dark = bronze("headsman_brass", (0.36, 0.2, 0.07), 0.55), A.grip_leather("headsman_grip", (0.15, 0.012, 0.012)), black_iron("headsman_dark")
    wide = [(0.0, 0.0335), (0.1, 0.0328), (0.9, 0.0352), (0.965, 0.0348), (0.985, 0.0318), (1.0, 0.0262)]
    left = lambda t: Vector((-table(t, wide), 0.0, 0.092 + 0.8 * t))
    right = lambda t: Vector((table(t, wide), 0.0, 0.092 + 0.8 * t))
    thick = evenly([(0.0, 0.004), (0.7, 0.0031), (0.95, 0.0022), (1.0, 0.0005)])
    f.add(ribbon("blade", left, right, thick, 380, True, 0.011, (0.5, 0.14, -1.0, 0.56), 0.0013, 15.0), steel,
          ribbon("blade_light", left, right, thick, 26, True, 0.011, (0.5, 0.14, -1.0, 0.56)))
    for x, z in ((0.0, 0.847), (-0.0125, 0.822), (0.0125, 0.822)):
        for side in (-1, 1):
            f.add(W.turned("hole", [(-0.0006, 0.0046), (0.0002, 0.0044), (0.0003, 0.002)], 18, at=(x, side * 0.0026, z), turn=Matrix.Rotation(math.radians(-90.0 * -side), 4, 'X')), dark, 0)
    f.add(bar("guard", 0.086, 0.0865, 0.0095, 0.0125, count=25, ends=0.9), brass, 220)
    for side in (-1, 1):
        f.add(W.turned("knob", [(-0.0105, 0.0045), (-0.008, 0.0118), (0.0, 0.0138), (0.008, 0.0118), (0.0105, 0.0045)], 8, at=(side * 0.087, 0.0, 0.0865), turn=Matrix.Rotation(math.radians(90.0), 4, 'Y')), brass, 90)
    grip(f, -0.088, 0.077, [(0.0, 0.0138), (0.3, 0.0156), (0.7, 0.0162), (1.0, 0.0145)], cord, cord=0.0028, pitch=0.0135, ends=brass)
    f.add(W.turned("ridge", [(-0.0125, 0.016), (-0.0095, 0.0185), (-0.0065, 0.016)], 20), brass, 60)
    f.add(W.turned("pommel", [(-0.134, 0.0035), (-0.132, 0.0125), (-0.1255, 0.0205), (-0.114, 0.0235), (-0.103, 0.0205), (-0.0965, 0.0135), (-0.0905, 0.0135)], 10), brass, 140)
    return f.finish(1024)


def flamberge():
    """The flame: a blade whose edges run in waves, so a wound from it won't close."""
    f = Forge("Flamberge")
    steel = A.blade_steel("flamberge_steel", 0.0, 0.01, color=(0.155, 0.142, 0.138), marks=1)
    gold, leather, red = bronze("flamberge_gold", (0.44, 0.25, 0.08), 0.3), A.grip_leather("flamberge_grip", (0.05, 0.02, 0.016)), A.enamel("flamberge_enamel")
    wire = bronze("flamberge_wire", (0.5, 0.3, 0.1), 0.0)
    low, long = 0.088, 0.882
    swing = lambda t: 0.0098 * math.sin((t - 0.09) * math.tau * 7.6) * smooth(0.07, 0.17, t) * (1.0 - 0.55 * t)
    half = lambda t: table(t, [(0.0, 0.0178), (0.1, 0.0188), (0.16, 0.0232), (0.6, 0.0198), (0.86, 0.0158), (0.95, 0.009), (1.0, 0.0002)])
    left = lambda t: Vector((swing(t) - half(t), 0.0, low + long * t))
    right = lambda t: Vector((swing(t) + half(t), 0.0, low + long * t))
    thick = evenly([(0.0, 0.0044), (0.5, 0.0035), (0.95, 0.0022), (1.0, 0.0003)])
    f.add(ribbon("blade", left, right, thick, 460, True, 0.0105, (0.5, 0.13, 0.0, 0.82), 0.0007, 27.0), steel,
          ribbon("blade_light", left, right, thick, 84, True, 0.0105, (0.5, 0.13, 0.0, 0.82)))
    # Lugs guard the foot of the blade.
    for side in (-1, 1):
        f.add(beak("lug", [(side * 0.012, 0.172, 0.012, 0.004), (side * 0.028, 0.181, 0.0075, 0.0034), (side * 0.041, 0.198, 0.001, 0.001)], True), steel, 40)
        # Quillons that hang down and curl up again.
        line = curve([(0.0, 0.084), (side * 0.035, 0.088), (side * 0.07, 0.08), (side * 0.098, 0.06), (side * 0.112, 0.036), (side * 0.104, 0.021), (side * 0.092, 0.0285)], 34)
        f.add(W.tube("quillon", line, [table(k / 34, [(0.0, 0.0118), (0.2, 0.0082), (0.8, 0.0062), (1.0, 0.0085)]) for k in range(35)], 10), gold, 170)
        f.add(ball((side * 0.0925, 0.0, 0.0295), 0.0092, 12), gold, 40)
    f.add(ball((0.0, 0.0, 0.084), 0.0185, 18, 0.85, 0.85), gold, 110)
    inlay(f, (0.0, 0.084), 0.0135, 0.0082, red, wire, 0.0036)
    grip(f, -0.083, 0.069, [(0.0, 0.0132), (0.35, 0.0152), (0.75, 0.016), (1.0, 0.014)], leather, wire, ends=gold)
    f.add(W.turned("pommel", [(-0.137, 0.003), (-0.1355, 0.0092), (-0.13, 0.0118), (-0.1275, 0.0098), (-0.124, 0.0165), (-0.114, 0.0215), (-0.102, 0.0195), (-0.091, 0.0128), (-0.0855, 0.0122)], 20), gold, 150)
    return f.finish(1024)


def greatsword():
    """The biggest thing with a hilt: a hand and a half more of blade, a leather-bound foot to take hold of behind two lugs, a
    guard as wide as his shoulders are deep."""
    f = Forge("Greatsword")
    steel = A.blade_steel("greatsword_steel", 0.31, 0.74, 0.0092, 12, 71, (0.135, 0.138, 0.148))
    iron, leather, dark = fittings("greatsword_iron"), A.grip_leather("greatsword_grip", (0.044, 0.026, 0.018)), A.grip_leather("greatsword_foot", (0.026, 0.017, 0.013))
    red, wire = A.enamel("greatsword_enamel"), silver("greatsword_silver")
    wide = [(0.0, 0.0202), (0.155, 0.0202), (0.185, 0.041), (0.5, 0.0372), (0.86, 0.031), (0.93, 0.0235), (0.975, 0.0125), (1.0, 0.0002)]
    left = lambda t: Vector((-table(t, wide), 0.0, 0.112 + 0.968 * t))
    right = lambda t: Vector((table(t, wide), 0.0, 0.112 + 0.968 * t))
    thick = evenly([(0.0, 0.0052), (0.2, 0.005), (0.7, 0.0038), (0.95, 0.0024), (1.0, 0.0003)])
    f.add(ribbon("blade", left, right, thick, 460, True, 0.0125, (0.5, 0.115, 0.17, 0.72), 0.0014, 33.0), steel,
          ribbon("blade_light", left, right, thick, 44, True, 0.0125, (0.5, 0.115, 0.17, 0.72)))
    foot = [(z, 0.0225 + 0.0007 * math.sin(z * 900.0)) for z in steps(0.122, 0.236, 100)]
    f.add(A.oval(foot, 28, 0.42, 0.0013, 0.0125), dark, A.oval([(0.122, 0.0236), (0.18, 0.0236), (0.236, 0.0236)], 12, 0.44))
    for side in (-1, 1):
        f.add(beak("lug", [(side * 0.018, 0.247, 0.0165, 0.0052), (side * 0.043, 0.258, 0.0115, 0.0046), (side * 0.068, 0.279, 0.0045, 0.0028), (side * 0.076, 0.29, 0.0008, 0.0008)], True), steel, 50)
        for shift in (-1, 1):
            hoop = W.ring("hoop", (0.0, 0.0, 0.0), 0.029, 0.0042, 28, 8, stretch=0.8)
            hoop.data.transform(Matrix.Translation((0.0, shift * 0.0265, 0.104)))
            if side > 0:
                f.add(hoop, iron, 120)
            else:
                bpy.data.objects.remove(hoop)
    f.add(A.quillons("guard", 0.158, 0.104, 0.03, 0.0142, count=57), iron, 380)
    grip(f, -0.146, 0.093, [(0.0, 0.0145), (0.25, 0.0166), (0.6, 0.0176), (1.0, 0.0158)], leather, wire, ends=iron)
    f.add(W.turned("ridge", [(-0.034, 0.0172), (-0.0305, 0.0202), (-0.027, 0.0172)], 20), iron, 60)
    f.add(A.wheel("pommel", -0.178, 0.0305, 0.0165), iron, 190)
    f.add(W.turned("neck", [(-0.158, 0.0105), (-0.147, 0.0135)], 10), iron, 0)
    inlay(f, (0.0, -0.178), 0.0118, 0.0145, red, wire, 0.005)
    return f.finish(1024)


# --- Axes ------------------------------------------------------------------------------------------------------------------------------

HEAD = A.AXE_AT


def _haft(f, wood, leather, iron, top=0.462, low=-0.165, thick=1.0, bound=(-0.128, 0.098), bow=0.011):
    """A hand axe's haft, bowed a little, bound in leather where he holds it and shod in iron; returns where its middle is and how
    thick it is at a height."""
    middle = lambda z: bow * math.sin((z + 0.17) * 5.0)
    girth = lambda z: table(z, [(low, 0.0212), (low + 0.045, 0.0165), (0.0, 0.0152), (0.25, 0.0146), (top, 0.0158)]) * thick
    around = lambda z, sides, radius: [Vector((middle(z) + math.cos(math.tau * j / sides) * radius(j / sides) * 1.12, math.sin(math.tau * j / sides) * radius(j / sides) * 0.92, z)) for j in range(sides)]
    f.add(W.loft("haft", [around(z, 20, lambda _u, z=z: girth(z)) for z in steps(low, top, 54)], True, 60.0), wood,
          W.loft("haft_light", [around(z, 9, lambda _u, z=z: girth(z)) for z in steps(low, top, 10)], True, 60.0))
    start, stop = bound
    f.add(W.loft("wrap", [around(z, 26, lambda u, z=z: girth(z) + 0.0016 + 0.002 * abs(math.sin((z / 0.021 + u) * math.pi)) ** 0.5) for z in steps(start, stop, 160)], True, 50.0), leather,
          W.loft("wrap_light", [around(z, 10, lambda _u, z=z: girth(z) + 0.0032) for z in steps(start, stop, 5)], True, 50.0))
    for z in bound:
        _band(f, iron, middle(z), z, girth(z) * 1.05 + 0.0056)
    f.add(W.turned("butt", [(low - 0.017, 0.004), (low - 0.014, 0.013), (low - 0.007, 0.0195), (low + 0.004, 0.0232), (low + 0.015, 0.022)], 14, at=Vector((middle(low), 0.0, 0.0))), iron, 80)
    return middle, girth, around


def _band(f, metal, x, z, r, tall=0.0075):
    f.add(W.turned("band", [(z - tall, r - 0.003), (z - tall * 0.85, r - 0.0004), (z - tall * 0.43, r + 0.0008), (z + tall * 0.43, r + 0.0008), (z + tall * 0.85, r - 0.0004), (z + tall, r - 0.003)], 18,
                   at=Vector((x, 0.0, 0.0))), metal, 70)


def _wound(f, cord, around, girth, low, high, pitch=0.006, thick=0.0032):
    """A cord wound close round a haft."""
    points = []
    for z in steps(low, high, int((high - low) / pitch * 20)):
        turn = z / pitch * math.tau
        ring = around(z, 1, lambda _u: 0.0)[0]
        points.append(ring + Vector((math.cos(turn) * (girth(z) * 1.12 + 0.002), math.sin(turn) * (girth(z) * 0.92 + 0.002), 0.0)))
    f.add(W.tube("cord", points, thick, 6), cord, W.loft("cord_light", [around(z, 9, lambda _u, z=z: girth(z) + thick + 0.0012) for z in (low - 0.003, high + 0.003)], True, 50.0))


def _eye(f, metal, x, low, high, half=0.023, deep=0.021, poll=0.0):
    """The block of an axe's head that the haft goes through; poll: how far it stands out behind."""
    square = lambda z, grow: [Vector((x + sx * (half * grow + (poll if sx < 0 else 0.0)), sy * deep * grow, z)) for sx, sy in ((-1.0, -0.72), (-0.72, -1.0), (0.8, -1.0), (1.0, -0.7), (1.0, 0.7), (0.8, 1.0), (-0.72, 1.0), (-1.0, 0.72))]
    f.add(W.loft("eye", [square(low, 0.86), square(low + 0.005, 1.0), square((low + high) * 0.5, 1.05), square(high - 0.005, 1.0), square(high, 0.86)], True, 30.0), metal, 90)


def hatchets():
    """A pair of light throwing axes: a small steep head, a spike behind it, pale hide round the haft."""
    f = Forge("Hatchets")
    honed = A.blade_steel("hatchet_steel", 0.0, 0.01, color=(0.15, 0.152, 0.16), marks=1)
    iron, wood, hide = fittings("hatchet_iron"), A.haft_wood("hatchet_haft", (0.42, 0.33, 0.26)), A.grip_leather("hatchet_hide", (0.2, 0.135, 0.08))
    middle, girth, around = _haft(f, wood, hide, iron, 0.44, thick=0.88)
    at = (middle(HEAD), HEAD)
    shape = dict(lows=[(0.0, -0.026), (0.35, -0.019), (0.7, -0.034), (1.0, -0.062)], highs=[(0.0, 0.026), (0.35, 0.02), (0.7, 0.026), (1.0, 0.04)],
                 thicks=[(0.0, 0.0142), (0.4, 0.0075), (0.8, 0.0045), (1.0, 0.0003)], start=0.01, reach=0.106, bow=0.014, at=at)
    f.add(bit("head", True, **shape), honed, bit("head_light", False, few=(6, 8), **shape))
    _eye(f, iron, at[0], HEAD - 0.027, HEAD + 0.027, 0.0205, 0.0195)
    spike = [(at[0] - 0.014, HEAD + 0.002, 0.0135, 0.0115), (at[0] - 0.045, HEAD + 0.004, 0.0092, 0.008), (at[0] - 0.078, HEAD - 0.002, 0.0045, 0.004), (at[0] - 0.098, HEAD - 0.012, 0.0004, 0.0004)]
    f.add(beak("spike", spike, True), iron, beak("spike_light", spike, False))
    _wound(f, hide, around, girth, 0.318, 0.366, 0.0068, 0.0034)
    # Strips of the hide hang from the knot.
    for k, (lean, long) in enumerate(((-0.3, 0.075), (0.25, 0.09), (0.7, 0.06))):
        root = around(0.316, 1, lambda _u: 0.0)[0] + Vector((math.cos(lean + 2.6) * 0.016, math.sin(lean + 2.6) * 0.016, 0.0))
        f.add(W.tube("strip", [root + Vector((-0.006 * t * (k + 1), 0.004 * math.sin(t * 3.0 + k), -long * t)) for t in (0.0, 0.25, 0.5, 0.75, 1.0)], 0.0026, 5, 0.5), hide, 24)
    return f.finish(512)


def crescents():
    """Moons on sticks: thin blades that reach far up and down round a slim neck, etched, on black hafts."""
    f = Forge("Crescents")
    honed = A.blade_steel("crescent_steel", 0.0, 0.01, color=(0.185, 0.19, 0.205), marks=1)
    iron, wood, leather, cord = silver("crescent_iron"), A.haft_wood("crescent_haft", (0.13, 0.12, 0.13)), A.grip_leather("crescent_grip", (0.022, 0.018, 0.022)), A.grip_leather("crescent_cord", RED)
    middle, girth, around = _haft(f, wood, leather, iron, 0.47)
    at = (middle(HEAD), HEAD)
    shape = dict(lows=[(0.0, -0.024), (0.3, -0.0165), (0.52, -0.026), (0.72, -0.068), (0.88, -0.122), (1.0, -0.152)],
                 highs=[(0.0, 0.024), (0.3, 0.0165), (0.52, 0.026), (0.72, 0.068), (0.88, 0.122), (1.0, 0.152)],
                 thicks=[(0.0, 0.0145), (0.35, 0.0085), (0.7, 0.005), (1.0, 0.0003)], start=0.012, reach=0.094, bow=0.062, at=at)
    f.add(bit("head", True, across=(40, 60), **shape), honed, bit("head_light", False, few=(10, 16), **shape))
    _eye(f, iron, at[0], HEAD - 0.028, HEAD + 0.028, 0.021, 0.0205)
    f.add(W.turned("cap", [(0.462, 0.0195), (0.466, 0.021), (0.474, 0.017), (0.488, 0.0075), (0.508, 0.0008)], 8, at=Vector((middle(0.47), 0.0, 0.0))), iron, 60)
    f.add(ball((at[0] - 0.029, 0.0, HEAD), 0.0125, 12), iron, 50)
    for side in (-1, 1):
        # A thin ridge follows the moon.
        arc = [Vector((at[0] + 0.062 + 0.05 * math.cos(a), side * 0.0056, HEAD + 0.085 * math.sin(a))) for a in [(-1.15 + 2.3 * k / 24) for k in range(25)]]
        f.add(W.tube("line", arc, 0.0016, 6), iron, 0)
    _wound(f, cord, around, girth, 0.31, 0.356)
    return f.finish(1024)


def cleavers():
    """Two slabs from a butcher's block, chopped square, rusty where nobody whets them, hung on short thick hafts."""
    f = Forge("Cleavers")
    honed = C.plate("cleaver_steel", (0.115, 0.107, 0.102), bright=0.9, rust=0.95, rough=0.42)
    edge_steel = A.blade_steel("cleaver_edge", 0.0, 0.01, color=(0.16, 0.158, 0.158), marks=1)
    iron, wood, leather = black_iron("cleaver_iron", 0.8), A.haft_wood("cleaver_haft", (0.3, 0.22, 0.17)), A.grip_leather("cleaver_grip", (0.07, 0.032, 0.022))
    middle, girth, around = _haft(f, wood, leather, iron, 0.452, thick=1.08, bow=0.006)
    at = (middle(0.36), 0.36)
    # The slab, and its honed strip.
    slab = dict(lows=[(0.0, -0.05), (0.12, -0.07), (0.2, -0.108), (0.3, -0.114), (1.0, -0.12)], highs=[(0.0, 0.07), (0.15, 0.084), (0.3, 0.085), (1.0, 0.078)],
                thicks=[(0.0, 0.0105), (0.3, 0.0068), (1.0, 0.0046)], start=0.004, reach=0.104, bow=0.0, at=at)
    f.add(bit("slab", True, **slab), honed, bit("slab_light", False, few=(4, 4), **slab))
    strip = dict(lows=[(0.0, -0.1195), (1.0, -0.112)], highs=[(0.0, 0.0775), (1.0, 0.07)], thicks=[(0.0, 0.0047), (1.0, 0.0003)], start=0.106, reach=0.024, bow=0.007, at=at)
    f.add(bit("strip", True, dent=0.0032, across=(12, 60), **strip), edge_steel, bit("strip_light", False, few=(2, 6), **strip))
    for side in (-1, 1):
        f.add(W.ring("hole", (at[0] + 0.086, side * 0.0052, at[1] + 0.058), 0.0098, 0.0021, 20, 6, Matrix.Rotation(math.radians(90.0), 4, 'X')), iron, 0)
        f.add(W.turned("dark", [(-0.0004, 0.0092), (0.0004, 0.009), (0.0006, 0.004)], 18, at=(at[0] + 0.086, side * 0.0047, at[1] + 0.058), turn=Matrix.Rotation(math.radians(90.0 * side), 4, 'X')), iron, 0)
        for z in (-0.03, 0.012, 0.054):
            f.add(W.stud((at[0] + 0.026, side * 0.0085, at[1] + z), (0.0, side, 0.0), 0.0062, 0.5), iron, 0)
    for z in (-0.045, 0.062):
        _band(f, iron, middle(at[1] + z), at[1] + z, girth(at[1] + z) * 1.12 + 0.004, 0.0105)
    return f.finish(1024)


def twinbits():
    """An edge on either side: whichever way he swings them, they bite. Bronze holds the two halves together."""
    f = Forge("Twinbits")
    honed = A.blade_steel("twinbit_steel", 0.0, 0.01, color=(0.12, 0.122, 0.13), marks=1)
    gold, wood, leather, red = bronze("twinbit_bronze"), A.haft_wood("twinbit_haft", (0.26, 0.2, 0.17)), A.grip_leather("twinbit_grip", (0.05, 0.027, 0.018)), A.enamel("twinbit_enamel")
    middle, girth, around = _haft(f, wood, leather, gold, 0.468, bow=0.0)
    at = (0.0, HEAD)
    shape = dict(lows=[(0.0, -0.032), (0.3, -0.026), (0.6, -0.044), (0.85, -0.078), (1.0, -0.1)], highs=[(0.0, 0.032), (0.3, 0.026), (0.6, 0.044), (0.85, 0.078), (1.0, 0.1)],
                 thicks=[(0.0, 0.0155), (0.35, 0.0092), (0.75, 0.0055), (1.0, 0.0003)], start=0.01, reach=0.1, bow=0.028, at=at)
    for side in (1.0, -1.0):
        f.add(bit("head", True, across=(34, 46), side=side, **shape), honed, bit("head_light", False, few=(8, 11), side=side, **shape))
    _eye(f, gold, 0.0, HEAD - 0.04, HEAD + 0.04, 0.0225, 0.0225)
    f.add(W.turned("point", [(0.44, 0.0165), (0.452, 0.0175), (0.462, 0.0125), (0.49, 0.008), (0.532, 0.0006)], 4, turn=Matrix.Rotation(math.radians(45.0), 4, 'Z')), honed, 0)
    f.light.append(W.turned("point_light", [(0.452, 0.0175), (0.462, 0.0125), (0.49, 0.008), (0.532, 0.0006)], 4, turn=Matrix.Rotation(math.radians(45.0), 4, 'Z')))
    inlay(f, (0.0, HEAD), 0.0222, 0.0125, red, gold, 0.0042)
    for z in (0.335, 0.3):
        _band(f, gold, 0.0, z, girth(z) * 1.05 + 0.003)
    return f.finish(1024)


def crowbills():
    """For opening what won't be cut: a long beak bent down before the fist, a hammer's toothed face behind it, all black iron."""
    f = Forge("Crowbills")
    iron, steel = black_iron("crowbill_iron", 0.25), C.plate("crowbill_steel", (0.14, 0.142, 0.15), bright=0.95, rust=0.15, rough=0.32)
    wood, leather, cord = A.haft_wood("crowbill_haft", (0.17, 0.14, 0.13)), A.grip_leather("crowbill_grip", (0.03, 0.02, 0.016)), A.grip_leather("crowbill_cord", RED)
    middle, girth, around = _haft(f, wood, leather, iron, 0.45)
    x, z = middle(HEAD), HEAD
    long = [(x + 0.012, z + 0.004, 0.0205, 0.0165), (x + 0.052, z + 0.01, 0.0178, 0.0135), (x + 0.1, z + 0.002, 0.0135, 0.0098), (x + 0.142, z - 0.026, 0.0085, 0.0062), (x + 0.168, z - 0.066, 0.0008, 0.0008)]
    f.add(beak("beak", long, True), steel, beak("beak_light", long, False))
    _eye(f, iron, x, z - 0.032, z + 0.034, 0.0235, 0.0225)
    face = lambda at, w: [Vector((at, sy * w, z + 0.001 + sz * w)) for sy, sz in ((-1.0, -0.6), (-0.6, -1.0), (0.6, -1.0), (1.0, -0.6), (1.0, 0.6), (0.6, 1.0), (-0.6, 1.0), (-1.0, 0.6))]
    f.add(W.loft("hammer", [face(x - 0.016, 0.0165), face(x - 0.03, 0.0125), face(x - 0.042, 0.0135), face(x - 0.052, 0.0205), face(x - 0.07, 0.0215), face(x - 0.074, 0.0195)], True, 30.0), iron, 90)
    for sy in (-1, 1):
        for sz in (-1, 1):
            tooth = W.turned("tooth", [(0.0, 0.0088), (0.0135, 0.0006)], 4, at=(x - 0.0735, sy * 0.0095, z + 0.001 + sz * 0.0095), turn=Matrix.Rotation(math.radians(-90.0), 4, 'Y') @ Matrix.Rotation(math.radians(45.0), 4, 'Z'))
            f.add(tooth, iron)
    f.add(W.turned("top", [(0.436, 0.0175), (0.442, 0.0185), (0.45, 0.0125), (0.472, 0.0085), (0.51, 0.0006)], 6, at=Vector((middle(0.45), 0.0, 0.0))), steel, 50)
    for side in (-1, 1):
        f.add(W.loft("langet", [[Vector((middle(h) + sx * w, side * (0.0152 + y), h)) for sx, y in ((-1, 0.0), (1, 0.0), (0.7, 0.003), (-0.7, 0.003))] for h, w in ((z - 0.03, 0.0098), (0.29, 0.0085), (0.262, 0.0102), (0.248, 0.0026))], True, 40.0), iron)
        for h in (0.342, 0.272):
            f.add(W.stud((middle(h), side * 0.0178, h), (0.0, side, 0.0), 0.0046, 0.6), steel, 0)
    _wound(f, cord, around, girth, 0.19, 0.236)
    return f.finish(1024)


# --- Daggers ---------------------------------------------------------------------------------------------------------------------------

def stilettos():
    """Needles: no edge to speak of, a three-sided spike on a black grip, with a ball at every end."""
    f = Forge("Stilettos")
    steel = A.blade_steel("stiletto_steel", 0.0, 0.01, color=(0.2, 0.205, 0.215), marks=1)
    iron, leather, wire = black_iron("stiletto_iron"), A.grip_leather("stiletto_grip", (0.02, 0.016, 0.016)), silver("stiletto_silver")
    wide = lambda t: table(t, [(0.0, 0.0112), (0.08, 0.0098), (1.0, 0.0055)])
    thick = evenly([(0.0, 0.0088), (0.08, 0.0076), (1.0, 0.0042)])
    shape = dict(low=0.056, long=0.362, wide=wide, thick=thick, tip=0.86, bevel=0.03, seed=77)
    f.add(A.blade("blade", nicks=0.0002, rows=200, **shape), steel, A.blade("blade_light", light=True, **shape))
    f.add(W.turned("collar", [(0.05, 0.0135), (0.056, 0.0152), (0.062, 0.0125), (0.066, 0.0142), (0.072, 0.0108)], 14), wire, 80)
    f.add(bar("guard", 0.047, 0.0495, 0.0052, 0.0062, count=19, ends=0.75), iron, 110)
    for side in (-1, 1):
        f.add(ball((side * 0.049, 0.0, 0.0495), 0.0092, 14), iron, 60)
    grip(f, -0.05, 0.042, [(0.0, 0.0098), (0.5, 0.0138), (1.0, 0.0108)], leather, wire, cord=0.0014, pitch=0.0078, flat=0.95, ends=iron)
    f.add(W.turned("pommel_neck", [(-0.06, 0.0072), (-0.0505, 0.0088)], 12), iron, 24)
    f.add(ball((0.0, 0.0, -0.0675), 0.0142, 16), iron, 90)
    return f.finish(512)


def seaxes():
    """The knife every northman wore: a thick straight back broken off at an angle to the point, marks along it, no guard, a grip
    of bone between bronze bands."""
    f = Forge("Seaxes")
    steel = A.blade_steel("seax_steel", 0.085, 0.235, 0.0052, 7, 83, (0.13, 0.13, 0.136))
    gold, horn = bronze("seax_bronze"), bone("seax_bone", (0.24, 0.17, 0.09))
    back = course([(0.0, -0.0175, 0.054), (0.35, -0.0185, 0.17), (0.62, -0.019, 0.262), (0.68, -0.0165, 0.283), (0.84, 0.001, 0.337), (1.0, 0.0205, 0.392)])
    edge = course([(0.0, 0.0165, 0.054), (0.35, 0.0185, 0.17), (0.66, 0.0232, 0.272), (0.85, 0.0248, 0.336), (0.95, 0.0232, 0.373), (1.0, 0.0208, 0.3925)])
    thick = evenly([(0.0, 0.0046), (0.66, 0.0042), (1.0, 0.0009)])
    f.add(ribbon("blade", back, edge, thick, 220, bevel=0.0135, fuller=(0.17, 0.06, 0.06, 0.64), nicks=0.0011, seed=5.0), steel,
          ribbon("blade_light", back, edge, thick, 22, bevel=0.0135, fuller=(0.17, 0.06, 0.06, 0.64)))
    profile = [(-0.052, 0.0158), (-0.035, 0.0142), (0.0, 0.0138), (0.03, 0.0148), (0.047, 0.0162)]
    f.add(A.oval([(z, table(z, profile) + 0.0004 * math.sin(z * 1400.0)) for z in steps(-0.052, 0.047, 90)], 30, 0.78), horn, A.oval(profile, 12, 0.78))
    for z, r, tall in ((0.05, 0.0172, 0.0062), (-0.0545, 0.0168, 0.0052), (0.026, 0.0152, 0.0028), (-0.03, 0.0148, 0.0028)):
        band = W.turned("band", [(z - tall, r - 0.0014), (z - tall * 0.8, r + 0.0006), (z + tall * 0.8, r + 0.0006), (z + tall, r - 0.0014)], 24)
        band.data.transform(Matrix.Diagonal((1.0, 0.8, 1.0, 1.0)))
        f.add(band, gold, 70)
    f.add(bar("cap", 0.0225, -0.0635, 0.0075, 0.0125, bend=0.004, count=13), gold, 110)
    f.add(ball((0.0, 0.0, -0.0715), 0.0085, 12, 0.7), gold, 40)
    return f.finish(512)


def kukris():
    """Bent forward like an elbow, narrow at the waist and heavy at the belly: they fall into a cut by themselves."""
    f = Forge("Kukris")
    steel = A.blade_steel("kukri_steel", 0.0, 0.01, color=(0.14, 0.142, 0.152), marks=1)
    iron, horn, red = silver("kukri_iron"), bone("kukri_horn", (0.1, 0.062, 0.036), dark=0.85), A.enamel("kukri_enamel")
    back = course([(0.0, -0.0155, 0.052), (0.2, -0.0215, 0.115), (0.42, -0.0205, 0.185), (0.6, -0.003, 0.243), (0.8, 0.031, 0.31), (1.0, 0.0735, 0.376)])
    edge = course([(0.0, 0.0135, 0.052), (0.16, 0.0085, 0.1), (0.34, 0.0135, 0.152), (0.55, 0.0395, 0.205), (0.74, 0.0665, 0.262), (0.9, 0.0785, 0.324), (1.0, 0.0738, 0.3765)])
    thick = evenly([(0.0, 0.005), (0.5, 0.0046), (0.85, 0.0032), (1.0, 0.0008)])
    f.add(ribbon("blade", back, edge, thick, 220, bevel=0.0128, fuller=(0.2, 0.055, 0.1, 0.62), nicks=0.001, seed=12.0), steel,
          ribbon("blade_light", back, edge, thick, 24, bevel=0.0128, fuller=(0.2, 0.055, 0.1, 0.62)))
    # The little notch at its foot that lets blood run off before the hand.
    f.add(W.ring("notch", (0.0085, 0.0, 0.0805), 0.0048, 0.0014, 14, 6, Matrix.Rotation(math.radians(90.0), 4, 'X')), iron, 0)
    profile = [(-0.058, 0.0195), (-0.046, 0.0162), (-0.015, 0.0145), (0.0, 0.0158), (0.015, 0.0143), (0.045, 0.0152)]
    f.add(A.oval([(z, table(z, profile)) for z in steps(-0.058, 0.045, 90)], 30, 0.78), horn, A.oval(profile, 12, 0.78))
    for z, r, tall in ((0.048, 0.0165, 0.0058), (0.0, 0.0158, 0.002)):
        band = W.turned("band", [(z - tall, r - 0.001), (z - tall * 0.8, r + 0.0012), (z + tall * 0.8, r + 0.0012), (z + tall, r - 0.001)], 24)
        band.data.transform(Matrix.Diagonal((1.0, 0.82, 1.0, 1.0)))
        f.add(band, iron, 70)
    f.add(bar("cap", 0.0225, -0.0605, 0.0052, 0.0165, bend=-0.003, count=13), iron, 100)
    for side in (-1, 1):
        f.add(A.cabochon("inlay", (0.0, side * 0.0112, -0.038), 0.0052, 0.0026, side), red, 0)
    return f.finish(512)


def sickles():
    """A harvester's crescents, thin and keen on the inside, with the teeth of the old ones still at their feet."""
    f = Forge("Sickles")
    steel = A.blade_steel("sickle_steel", 0.0, 0.01, color=(0.14, 0.138, 0.14), marks=1)
    iron, wood, leather = black_iron("sickle_iron", 0.6), A.haft_wood("sickle_haft", (0.32, 0.25, 0.2)), A.grip_leather("sickle_cord", RED)
    middle, inner, outer = Vector((0.108, 0.0, 0.178)), 0.092, 0.124

    def arc(t, radius, deep):
        # From just over the grip, up its back and round to a point that hangs before it.
        a = math.radians(212.0 - 214.0 * t)
        r = radius + deep * t ** 1.8
        return middle + Vector((math.cos(a) * r, 0.0, math.sin(a) * r * 1.08))
    back = lambda t: arc(t, outer, -0.01)
    edge = lambda t: arc(t, inner, 0.0218)
    thick = evenly([(0.0, 0.0044), (0.5, 0.0034), (1.0, 0.0006)])
    f.add(ribbon("blade", back, edge, thick, 260, bevel=0.0115, fuller=(0.22, 0.08, 0.06, 0.8), nicks=0.0012, seed=18.0), steel,
          ribbon("blade_light", back, edge, thick, 30, bevel=0.0115, fuller=(0.22, 0.08, 0.06, 0.8)))
    neck = [(0.0, 0.05, 0.0125, 0.0092), (-0.002, 0.072, 0.0105, 0.0072), (0.002, 0.096, 0.0125, 0.006), (0.006, 0.12, 0.0135, 0.0046)]
    f.add(beak("neck", neck, True), iron, beak("neck_light", neck, False))
    profile = [(-0.062, 0.0178), (-0.05, 0.0152), (0.0, 0.0146), (0.035, 0.0152), (0.048, 0.0138)]
    f.add(A.oval([(z, table(z, profile)) for z in steps(-0.062, 0.048, 60)], 28, 0.88), wood, A.oval(profile, 12, 0.88))
    for z, r in ((0.05, 0.0158), (-0.058, 0.0182)):
        f.add(W.turned("band", [(z - 0.0055, r - 0.0016), (z - 0.0045, r + 0.0006), (z + 0.0045, r + 0.0006), (z + 0.0055, r - 0.0016)], 20), iron, 70)
    low, high, pitch = -0.034, 0.028, 0.0062
    wound = [Vector((math.cos(z / pitch * math.tau) * (table(z, profile) + 0.0016), math.sin(z / pitch * math.tau) * (table(z, profile) * 0.88 + 0.0016), z)) for z in steps(low, high, 200)]
    f.add(W.tube("cord", wound, 0.0031, 6), leather, A.oval([(low - 0.003, 0.019), (0.0, 0.0188), (high + 0.003, 0.0192)], 12, 0.9))
    f.add(ball((0.0, 0.0, -0.0665), 0.0125, 14, 0.7), iron, 60)
    return f.finish(512)


def fangs():
    """The teeth of something that shouldn't have been that big, bound into bronze, venom gone brown along them."""
    f = Forge("Fangs")
    tooth, gold = _tooth("fang_tooth"), bronze("fang_bronze", (0.27, 0.15, 0.055), 0.9)
    leather, cord = A.grip_leather("fang_grip", (0.036, 0.042, 0.024)), A.grip_leather("fang_cord", (0.06, 0.1, 0.03))
    line = course([(0.0, 0.0, 0.045), (0.25, -0.0075, 0.125), (0.5, -0.0045, 0.21), (0.75, 0.0155, 0.292), (1.0, 0.0535, 0.372)])
    thick = [(0.0, 0.0215), (0.12, 0.0225), (0.5, 0.0165), (0.8, 0.0088), (0.95, 0.0032), (1.0, 0.0005)]

    def body(rows, sides, rough):
        rings = []
        for i in range(rows + 1):
            t = i / rows
            ahead = (line(min(t + 0.01, 1.0)) - line(max(t - 0.01, 0.0))).normalized()
            across = Vector((ahead.z, 0.0, -ahead.x))
            r = table(t, thick)
            ring = []
            for j in range(sides):
                a = math.tau * j / sides
                # Keeled inside its bend, round behind, and grooved lengthwise.
                keel = 1.0 + 0.16 * max(math.cos(a), 0.0) ** 6
                groove = rough * 0.035 * math.cos(a * 11.0) * smooth(1.0, 0.7, t)
                ring.append(line(t) + across * math.cos(a) * r * (keel + groove) + Vector((0.0, math.sin(a) * r * (0.66 + groove), 0.0)))
            rings.append(ring)
        return W.loft("fang", rings, True, 60.0)
    f.add(body(180, 66, 1.0), tooth, body(16, 12, 0.0))
    f.add(W.turned("mouth", [(0.038, 0.0175), (0.043, 0.0238), (0.05, 0.0262), (0.06, 0.0268), (0.066, 0.0252), (0.0685, 0.0222)], 20), gold, 130)
    for k in range(5):
        # Claws of bronze hold the root.
        a = math.tau * (k + 0.5) / 5
        out = Vector((math.cos(a), math.sin(a) * 0.72, 0.0))
        f.add(W.tube("claw", [out * 0.0255 + Vector((0.0, 0.0, 0.062)), out * 0.0262 + Vector((-0.002, 0.0, 0.078)), out * 0.0238 + Vector((-0.004, 0.0, 0.095))], [0.0036, 0.003, 0.0008], 6), gold, 24)
    grip(f, -0.05, 0.038, [(0.0, 0.0125), (0.5, 0.0148), (1.0, 0.0142)], leather, cord=0.0024, pitch=0.0125, flat=0.88)
    for z in (-0.046, 0.026):
        wound = [Vector((math.cos(h / 0.0052 * math.tau) * 0.0172, math.sin(h / 0.0052 * math.tau) * 0.0152, h)) for h in steps(z - 0.007, z + 0.007, 60)]
        f.add(W.tube("cord", wound, 0.0026, 6), cord, A.oval([(z - 0.009, 0.0192), (z + 0.009, 0.0192)], 12, 0.9))
    f.add(W.turned("pommel", [(-0.082, 0.0008), (-0.072, 0.0062), (-0.064, 0.0135), (-0.057, 0.0172), (-0.051, 0.0152)], 8), gold, 90)
    return f.finish(512)


def _tooth(name):
    """A beast's tooth: old ivory, brown at its root and cracked along, green-black toward the point."""
    s = C.G.Gear(name)
    grain = s.noise(150.0, 5.0, 0.7, 0.4, (1.0, 1.0, 0.05))
    up = s.axis(s.coords.outputs['Object'], 'Z')
    tint = s.mix('MULTIPLY', 1.0, s.rgb((0.33, 0.255, 0.145)), s.ramp(grain, [(0.32, (0.62, 0.55, 0.44)), (0.66, (1.12, 1.1, 1.06))]))
    ragged = s.math('ADD', s.math('MULTIPLY', s.noise(26.0, 5.0, 0.65, 0.4, (1.0, 1.0, 0.3)), 0.12), 0.0)
    root = s.map_range(C._free(s, 'SUBTRACT', up, ragged), 0.1, -0.02)
    tint = s.mix('MIX', s.math('MULTIPLY', root, 0.85), tint, s.rgb((0.085, 0.045, 0.02)))
    point = s.map_range(C._free(s, 'SUBTRACT', up, ragged), 0.09, 0.27)
    tint = s.mix('MIX', s.math('MULTIPLY', point, 0.93), tint, s.rgb((0.04, 0.075, 0.018)))
    cracks = s.map_range(s.noise(52.0, 7.0, 0.75, 1.2, (1.0, 1.0, 0.06)), 0.6, 0.65)
    tint = s.mix('MIX', s.math('MULTIPLY', cracks, 0.75), tint, s.rgb((0.05, 0.028, 0.013)))
    return s.done(tint, s.map_range(point, 0.0, 1.0, 0.34, 0.2), 0.0, s.math('SUBTRACT', s.math('MULTIPLY', grain, 0.4), s.math('MULTIPLY', cracks, 0.5)), 0.0013, grime=(0.03, 0.018, 0.008), ash=0.0)


# --- Spears ----------------------------------------------------------------------------------------------------------------------------

def pike():
    """Longer than it's wise to carry: a needle of steel on long straps, a round plate to stop what runs up it."""
    f = Forge("Pike")
    iron = A.pole(f, "pike", tassel=(0.655, 0.735))
    steel = A.blade_steel("pike_steel", 0.0, 0.01, color=(0.19, 0.195, 0.205), marks=1)
    f.add(W.turned("socket", [(0.77, 0.0168), (0.774, 0.0198), (0.79, 0.0202), (0.86, 0.0172), (0.93, 0.0142), (0.945, 0.0132)], 16), iron, 110)
    f.add(W.turned("plate", [(0.929, 0.012), (0.931, 0.044), (0.9345, 0.0472), (0.9395, 0.0445), (0.949, 0.018)], 24), iron, 140)
    for side in (-1, 1):
        A.langet(f, iron, side, 0.785, 0.62)
    wide = lambda t: table(t, [(0.0, 0.0128), (0.05, 0.0118), (1.0, 0.0062)])
    shape = dict(low=0.946, long=0.5, wide=wide, thick=lambda t: wide(t) * 0.82, tip=0.9, bevel=0.03, seed=91)
    f.add(A.blade("blade", nicks=0.0003, rows=240, **shape), steel, A.blade("blade_light", light=True, **shape))
    return f.finish(1024)


def trident():
    """A fisher's fork made for bigger fish: three barbed points, the outer two swung out like horns."""
    f = Forge("Trident")
    iron = A.pole(f, "trident", tassel=(0.6, 0.668))
    gold, steel = bronze("trident_bronze"), A.blade_steel("trident_steel", 0.0, 0.01, color=(0.15, 0.155, 0.165), marks=1)
    f.add(W.turned("socket", [(0.77, 0.0168), (0.774, 0.0202), (0.79, 0.0206), (0.87, 0.0182), (0.905, 0.0172)], 16), iron, 100)
    f.add(W.turned("collar", [(0.896, 0.0172), (0.899, 0.0235), (0.912, 0.0265), (0.93, 0.0262), (0.942, 0.0225), (0.946, 0.0152)], 16), gold, 100)
    middle = [(0.0, 0.93, 0.0135, 0.0105), (0.0, 1.02, 0.0105, 0.0088), (0.0, 1.12, 0.0092, 0.0078), (0.0, 1.18, 0.0082, 0.007)]
    f.add(beak("shank", middle, True), steel, beak("shank_light", middle, False))
    _barb(f, steel, (0.0, 1.17), 0.128, 0.0)
    for side in (-1, 1):
        A.langet(f, iron, side, 0.79, 0.69)
        horn = [(0.0, 0.921, 0.0145, 0.0112), (side * 0.046, 0.926, 0.0112, 0.0094), (side * 0.088, 0.951, 0.0102, 0.0086), (side * 0.102, 1.005, 0.0092, 0.008), (side * 0.096, 1.075, 0.0082, 0.007), (side * 0.092, 1.112, 0.0076, 0.0066)]
        f.add(beak("horn", horn, True), steel, beak("horn_light", horn, False))
        _barb(f, steel, (side * 0.092, 1.1), 0.108, side * 0.02)
    return f.finish(1024)


def _barb(f, steel, foot, long, lean):
    """A barbed point at foot (x, z), leaning so far aside at its tip."""
    x, z = foot
    half = [(0.0, 0.0065), (0.1, 0.0075), (0.16, 0.024), (0.2, 0.0245), (0.6, 0.0125), (1.0, 0.0002)]
    drop = lambda t: -0.02 * smooth(0.1, 0.16, t) * smooth(0.3, 0.17, t)
    left = lambda t: Vector((x + lean * t - table(t, half), 0.0, z + long * t + drop(t)))
    right = lambda t: Vector((x + lean * t + table(t, half), 0.0, z + long * t + drop(t)))
    thick = evenly([(0.0, 0.006), (0.25, 0.0048), (1.0, 0.0004)])
    f.add(ribbon("barb", left, right, thick, 90, True, 0.02, nicks=0.0005, seed=x), steel, ribbon("barb_light", left, right, thick, 18, True, 0.02))


def glaive():
    """A broad single-edged blade as long as a forearm, a hook on its back to catch what it misses, a red tassel under it."""
    f = Forge("Glaive")
    iron = A.pole(f, "glaive", tassel=(0.66, 0.752), hair=True)
    steel, gold = A.blade_steel("glaive_steel", 0.0, 0.01, color=(0.145, 0.15, 0.162), marks=1), bronze("glaive_bronze", (0.38, 0.21, 0.07), 0.35)
    f.add(W.turned("socket", [(0.77, 0.0172), (0.774, 0.0212), (0.79, 0.0216), (0.85, 0.0192), (0.885, 0.0182)], 16), gold, 100)
    f.add(W.turned("collar", [(0.872, 0.0182), (0.876, 0.0242), (0.886, 0.0262), (0.896, 0.0242), (0.9, 0.0172)], 16), gold, 80)
    back = course([(0.0, -0.0175, 0.892), (0.2, -0.0255, 0.98), (0.45, -0.0305, 1.09), (0.7, -0.021, 1.2), (0.88, 0.0025, 1.285), (1.0, 0.0315, 1.345)])
    edge = course([(0.0, 0.0175, 0.892), (0.14, 0.0225, 0.95), (0.4, 0.043, 1.06), (0.64, 0.0605, 1.165), (0.82, 0.0605, 1.248), (0.93, 0.0478, 1.31), (1.0, 0.032, 1.3455)])
    thick = evenly([(0.0, 0.0075), (0.3, 0.0052), (0.85, 0.0032), (1.0, 0.0008)])
    f.add(ribbon("blade", back, edge, thick, 300, bevel=0.0165, fuller=(0.2, 0.06, 0.1, 0.72), nicks=0.0012, seed=22.0), steel,
          ribbon("blade_light", back, edge, thick, 26, bevel=0.0165, fuller=(0.2, 0.06, 0.1, 0.72)))
    hook = [(-0.022, 1.095, 0.0135, 0.0044), (-0.046, 1.112, 0.0092, 0.0038), (-0.062, 1.14, 0.0052, 0.0026), (-0.066, 1.172, 0.0004, 0.0004)]
    f.add(beak("hook", hook, True), steel, beak("hook_light", hook, False))
    return f.finish(1024)


def halberd():
    """Three weapons on one haft: an axe to fell with, a spike to stab with, a hook to pull riders down."""
    f = Forge("Halberd")
    iron = A.pole(f, "halberd", tassel=(0.6, 0.668))
    steel = A.blade_steel("halberd_steel", 0.0, 0.01, color=(0.125, 0.128, 0.136), marks=1)
    f.add(W.turned("socket", [(0.77, 0.0172), (0.774, 0.0212), (0.79, 0.0216), (0.83, 0.02), (0.842, 0.0172)], 16), iron, 90)
    square = lambda z, w: [Vector((sx * w, sy * w, z)) for sx, sy in ((-1.0, -0.6), (-0.6, -1.0), (0.6, -1.0), (1.0, -0.6), (1.0, 0.6), (0.6, 1.0), (-0.6, 1.0), (-1.0, 0.6))]
    f.add(W.loft("block", [square(0.836, 0.0165), square(0.842, 0.0195), square(0.905, 0.0202), (square(0.968, 0.0192)), square(0.975, 0.0162), square(1.0, 0.0125)], True, 30.0), iron, 100)
    head = dict(lows=[(0.0, -0.05), (0.3, -0.04), (0.6, -0.056), (0.85, -0.092), (1.0, -0.118)], highs=[(0.0, 0.05), (0.3, 0.042), (0.6, 0.05), (0.85, 0.07), (1.0, 0.086)],
                thicks=[(0.0, 0.0118), (0.35, 0.0078), (0.75, 0.0052), (1.0, 0.0003)], start=0.012, reach=0.142, bow=0.026, at=(0.0, 0.905))
    f.add(bit("head", True, across=(34, 46), **head), steel, bit("head_light", False, **head))
    claw = [(-0.012, 0.915, 0.0205, 0.0098), (-0.048, 0.922, 0.0152, 0.0072), (-0.086, 0.914, 0.0102, 0.0052), (-0.114, 0.886, 0.0055, 0.0032), (-0.124, 0.85, 0.0004, 0.0004)]
    f.add(beak("claw", claw, True), steel, beak("claw_light", claw, False))
    for side in (-1, 1):
        A.langet(f, iron, side, 0.79, 0.69)
        for x, z in ((0.0, 0.875), (0.0, 0.935)):
            f.add(W.stud((x, side * 0.0202, z), (0.0, side, 0.0), 0.0062, 0.5), iron, 0)
        for x, z in ((0.058, 0.905), (0.082, 0.925), (0.082, 0.885)):
            f.add(W.turned("hole", [(-0.0006, 0.0056), (0.0004, 0.0052), (0.0006, 0.002)], 16, at=(x, side * 0.0072, z), turn=Matrix.Rotation(math.radians(90.0 * side), 4, 'X')), iron, 0)
    wide = lambda t: table(t, [(0.0, 0.0125), (0.08, 0.0165), (0.16, 0.0172), (1.0, 0.0085)])
    shape = dict(low=0.985, long=0.36, wide=wide, thick=lambda t: table(t, [(0.0, 0.0115), (0.12, 0.0088), (1.0, 0.0042)]), tip=0.8, bevel=0.03, seed=95)
    f.add(A.blade("spike", nicks=0.0006, rows=220, **shape), steel, A.blade("spike_light", light=True, **shape))
    return f.finish(1024)


def warscythe():
    """A harvest blade set straight on its pole: long, thin, keen on the inside of its bend."""
    f = Forge("Warscythe")
    iron = A.pole(f, "warscythe", tassel=(0.69, 0.755), tint=(0.16, 0.14, 0.14))
    steel = A.blade_steel("warscythe_steel", 0.0, 0.01, color=(0.115, 0.115, 0.125), marks=1)
    back = course([(0.0, -0.019, 0.86), (0.2, -0.0325, 0.975), (0.4, -0.0305, 1.09), (0.6, -0.007, 1.2), (0.8, 0.0465, 1.298), (1.0, 0.131, 1.372)])
    edge = course([(0.0, 0.017, 0.86), (0.2, 0.0125, 0.972), (0.4, 0.0195, 1.075), (0.6, 0.044, 1.17), (0.8, 0.0835, 1.268), (0.92, 0.111, 1.33), (1.0, 0.1313, 1.3725)])
    thick = evenly([(0.0, 0.0072), (0.3, 0.0048), (0.85, 0.003), (1.0, 0.0008)])
    f.add(ribbon("blade", back, edge, thick, 320, bevel=0.0125, fuller=(0.17, 0.055, 0.12, 0.86), nicks=0.0014, seed=31.0), steel,
          ribbon("blade_light", back, edge, thick, 28, bevel=0.0125, fuller=(0.17, 0.055, 0.12, 0.86)))
    # Two rings and a tang riveted along the haft hold it.
    f.add(W.loft("tang", [[Vector((x + sx * 0.0095, sy * 0.0065, z)) for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1))] for x, z in ((-0.0205, 0.762), (-0.0195, 0.82), (-0.004, 0.885))], True, 30.0), steel, 20)
    for z, tall in ((0.778, 0.011), (0.83, 0.013)):
        ring = W.turned("ring", [(z - tall, 0.0192), (z - tall * 0.8, 0.0232), (z + tall * 0.8, 0.0232), (z + tall, 0.0192)], 18, at=(-0.0045, 0.0, 0.0))
        ring.data.transform(Matrix.Diagonal((1.12, 0.92, 1.0, 1.0)))
        f.add(ring, iron, 80)
    f.add(W.turned("cap", [(0.832, 0.0162), (0.842, 0.0172), (0.852, 0.0125), (0.858, 0.005)], 14), iron, 50)
    return f.finish(1024)


BUILDERS = {
    "Broadsword": broadsword, "Falchion": falchion, "Saber": saber, "Estoc": estoc, "Headsman": headsman, "Flamberge": flamberge, "Greatsword": greatsword,
    "Hatchets": hatchets, "Crescents": crescents, "Cleavers": cleavers, "Twinbits": twinbits, "Crowbills": crowbills,
    "Stilettos": stilettos, "Seaxes": seaxes, "Kukris": kukris, "Sickles": sickles, "Fangs": fangs,
    "Pike": pike, "Trident": trident, "Glaive": glaive, "Halberd": halberd, "Warscythe": warscythe,
}
