"""Builds the Ash Fortress's terraces, stairs and bridges stone by stone after the tables in heights.py, with
the mason of the ruins kit (ruins_kit.py) and its weathering: retaining walls under a rim of worn slabs, flights
of stairs between low cheeks, arched bridges and the stubs of the one that fell into the lava. The game places
them like the kit's pieces, each about its own middle (middle()).

    Blender -b --factory-startup --python art/blender/terraces.py -- --export [piece ...]
"""
import math
import os
import sys

import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import camp_kit as C  # noqa: E402
import heights as H  # noqa: E402
import ruins_kit as R  # noqa: E402
from camp_kit import tint_where, weather  # noqa: E402

rng = R.rng
WALL = (0.5, 0.465, 0.425)
RIM = (0.56, 0.52, 0.475)
STEP = (0.55, 0.51, 0.465)
DARK = (0.4, 0.375, 0.345)
# How thick the walls that hold the earth are, how far down they reach, and the rim's slabs: deep, thick and how far
# they stand out over the wall and over the floor.
THICK = 0.5
FOOT = -0.35
SLAB = (0.62, 0.17)
OUT, OVER = 0.07, 0.035


def middle(name):
    """The point (x, y) a piece is built about."""
    if name in H.TERRACES:
        points = H.TERRACES[name]["outline"]
        return tuple(round(sum(p[k] for p in points) / len(points), 1) for k in (0, 1))
    if name in H.STAIRS:
        return H.STAIRS[name]["head"]
    if name in H.ARCHES:
        return H.ARCHES[name]["at"]
    start, end = H.BROKEN_BRIDGE["stubs"][int(name[-1])]
    return ((start + end) * 0.5, H.BROKEN_BRIDGE["y"])


def _clear_spans(a, b, base):
    """The parts of a terrace's edge that show: not where stairs or a bridge lead up to it, or where another terrace
    as high goes on."""
    length = math.dist(a, b)
    ahead = ((b[0] - a[0]) / length, (b[1] - a[1]) / length)
    out = (ahead[1], -ahead[0])
    count = math.ceil(length / 0.1)
    spans, begun = [], None
    for k in range(count + 1):
        along = length * k / count
        x, y = a[0] + ahead[0] * along + out[0] * 0.2, a[1] + ahead[1] * along + out[1] * 0.2
        shows = k < count and H.height_at(x, y) < base + 0.7
        if shows and begun is None:
            begun = along
        elif not shows and begun is not None:
            spans.append((begun, along))
            begun = None
    return ahead, out, spans


def terrace(name):
    """The walls round a terrace, the slabs along its rim, posts where stairs come up and the stones that fell."""
    table = H.TERRACES[name]
    cx, cy = middle(name)
    top, base = table["top"], table["base"]
    m = R.Mason(tint=WALL, tile=1.8)
    outline = table["outline"]
    for a, b in zip(outline, outline[1:] + outline[:1]):
        ahead, out, spans = _clear_spans(a, b, base)
        turn = Matrix.Rotation(math.atan2(ahead[1], ahead[0]), 3, 'Z')
        for start, end in spans:
            if end - start < 0.3:
                continue
            def at(along, inward):
                return (a[0] + ahead[0] * along - out[0] * inward - cx, a[1] + ahead[1] * along - out[1] * inward - cy)
            m.wall(at(start, THICK * 0.5), at(end, THICK * 0.5), lambda x: top - SLAB[1] + OVER - FOOT - base, THICK, 0.31, (0.45, 0.95), foot=base + FOOT)
            along = start
            while along < end - 0.02:
                wide = rng.uniform(0.7, 1.3)
                if end - along - wide < 0.45:
                    wide = end - along
                if rng.random() > 0.07:
                    slips = rng.random() < 0.09
                    m.lay((*at(along + wide * 0.5, SLAB[0] * 0.5 - OUT - (0.09 if slips else 0.0)), top + OVER - SLAB[1] * 0.5 - (0.03 if slips else 0.0)),
                          (wide - 0.012, SLAB[0] * rng.uniform(0.94, 1.08), SLAB[1]), turn, wear=0.032, loose=0.07 if slips else 0.007, tint=RIM, chips=0.22)
                along += wide
            # What came off the wall lies at its foot.
            for _ in range(round((end - start) / 4.5)):
                x, y = at(rng.uniform(start, end), -rng.uniform(0.3, 0.75))
                if H.height_at(x + cx, y + cy) > base - 0.05:
                    _fallen(m, (x, y), base, rng.randint(3, 8))
    return m.build()


def _fallen(m, at, z, count, size=(0.13, 0.36)):
    """Stones lying in a heap at a height."""
    before = len(m.points)
    m.fallen(at, (0.7, 0.55), count, size, 0.1)
    for point in m.points[before:]:
        point.z += z


def stairs(name):
    """A flight of stairs between two low cheeks; its steps' edges are worn by an army's boots."""
    table = H.STAIRS[name]
    wide, low = table["width"], table["low"]
    turn = Matrix.Rotation(table["climbs"], 3, 'Z')
    count = round((table["high"] - low) / H.STEP_RISE)
    m = R.Mason(tint=STEP, tile=1.8)

    def lay(along, across, z, size, **look):
        p = turn @ Vector((along, across, 0.0))
        m.lay((p.x, p.y, z), size, turn, **look)
    for k in range(count):
        top = low + H.STEP_RISE * (k + 1)
        # Each step reaches back under the next one.
        front = -H.STEP_TREAD * (count - k)
        deep = H.STEP_TREAD + 0.18
        across = -wide * 0.5
        while across < wide * 0.5 - 0.02:
            w = rng.uniform(0.7, 1.35)
            if wide * 0.5 - across - w < 0.4:
                w = wide * 0.5 - across
            sunk = rng.uniform(-0.012, 0.008) - (0.05 if rng.random() < 0.08 else 0.0)
            lay(front + deep * 0.5 + rng.uniform(-0.02, 0.015), across + w * 0.5, top - 0.24 + sunk, (deep, w - 0.012, 0.48), wear=0.04, loose=0.008, chips=0.3)
            across += w
    # The cheeks: a course of long blocks that steps up with the flight, a post at the foot and one at the head.
    long = H.STEP_TREAD * count
    for side in (-1, 1):
        across = side * (wide * 0.5 + 0.19)
        for k in range(count):
            top = low + H.STEP_RISE * (k + 1) + 0.2
            m_low = low - 0.4
            lay(-H.STEP_TREAD * (count - k - 0.5), across, (top + m_low) * 0.5, (H.STEP_TREAD - 0.01, 0.4, top - m_low), wear=0.035, loose=0.012, tint=WALL, chips=0.2)
        for along, tall in ((-long - 0.24, 0.75), (0.26, 0.55)):
            foot = low if along < 0.0 else table["high"]
            if rng.random() < 0.75:
                lay(along, across, foot + tall * 0.5 - 0.15, (0.5, 0.5, tall + 0.3), wear=0.045, loose=0.03, tint=RIM, chips=0.3)
                lay(along, across, foot + tall + 0.06, (0.6, 0.6, 0.13), wear=0.04, loose=0.03, tint=RIM, chips=0.3)
            else:
                lay(along, across, foot + 0.1, (0.5, 0.5, 0.5), wear=0.05, loose=0.06, tint=RIM, chips=0.5)
    return m.build()


def arch(name):
    """A stone bridge that rises to a hump over the lava: its deck of slabs, a kerb on either side and the arch
    under it, whose stones the lava has blackened."""
    table = H.ARCHES[name]
    turn = Matrix.Rotation(table["along"], 3, 'Z')
    long, wide = table["length"], table["width"]
    m = R.Mason(tint=(0.52, 0.485, 0.445), tile=1.9)

    def lay(along, across, z, size, tilt, **look):
        p = turn @ Vector((along, across, 0.0))
        m.lay((p.x, p.y, z), size, turn @ Matrix.Rotation(tilt, 3, 'Y'), **look)
    along = -long * 0.5
    while along < long * 0.5 - 0.02:
        deep = min(rng.uniform(0.42, 0.62), long * 0.5 - along)
        if long * 0.5 - along - deep < 0.3:
            deep = long * 0.5 - along
        z0, z1 = H.arch_height(table, along), H.arch_height(table, along + deep)
        tilt = -math.atan2(z1 - z0, deep)
        across = -wide * 0.5
        while across < wide * 0.5 - 0.02:
            w = rng.uniform(0.6, 1.2)
            if wide * 0.5 - across - w < 0.35:
                w = wide * 0.5 - across
            lay(along + deep * 0.5, across + w * 0.5, (z0 + z1) * 0.5 - 0.11 + rng.uniform(-0.012, 0.006), (deep + 0.02, w - 0.012, 0.26), tilt, wear=0.035, loose=0.008, chips=0.2)
            across += w
        along += deep
    # The sides: stones between the deck and the curve of the arch.
    opening, rise = long * 0.5 - 1.75, 0.62
    for side in (-1, 1):
        along = -long * 0.5 + 0.1
        while along < long * 0.5 - 0.15:
            w = rng.uniform(0.36, 0.6)
            at = along + w * 0.5
            deck = H.arch_height(table, at)
            under = -1.0
            if abs(at) < opening:
                under = -0.6 + (rise + 0.42) * math.sqrt(max(0.0, 1.0 - (at / opening) ** 2))
            tilt = -math.atan2(H.arch_height(table, at + 0.2) - H.arch_height(table, at - 0.2), 0.4)
            tall = max(deck - 0.12 - under, 0.24)
            for k in range(max(1, round(tall / 0.42))):
                part = tall / max(1, round(tall / 0.42))
                lay(at, side * (wide * 0.5 - 0.17), under + part * (k + 0.5), (w - 0.012, 0.42, part - 0.01), tilt * (k + 1) / max(1, round(tall / 0.42)), wear=0.035, loose=0.015,
                    tint=WALL, chips=0.18)
            # The kerb, broken away here and there.
            if rng.random() > 0.13:
                lay(at, side * (wide * 0.5 - 0.1), deck + 0.1, (w - 0.012, 0.32, rng.uniform(0.3, 0.38)), tilt, wear=0.045, loose=0.03, tint=RIM, chips=0.25)
            along += w
        for end in (-1, 1):
            lay(end * (long * 0.5 - 0.1), side * (wide * 0.5 + 0.02), 0.32, (0.55, 0.55, 1.1), 0.0, wear=0.045, loose=0.03, tint=RIM, chips=0.3)
            lay(end * (long * 0.5 - 0.1), side * (wide * 0.5 + 0.02), 0.93, (0.68, 0.68, 0.14), 0.0, wear=0.04, loose=0.03, tint=RIM, chips=0.35)
    # The vault between the sides.
    along = -opening
    while along < opening - 0.1:
        at = along + 0.25
        under = -0.6 + (rise + 0.42) * math.sqrt(max(0.0, 1.0 - (at / opening) ** 2))
        lay(at, 0.0, min(under + 0.1, H.arch_height(table, at) - 0.3), (0.52, wide - 0.7, 0.2), 0.0, wear=0.03, tint=DARK)
        along += 0.5
    return m.build()


def stub(index):
    """What still stands at one end of the high bridge: its deck on two broken walls, torn off over the lava."""
    table = H.BROKEN_BRIDGE
    start, end = table["stubs"][index]
    toward = 1.0 if index == 0 else -1.0
    long, wide, top = end - start, table["width"], table["top"]
    # Built from the terrace (x = 0) out toward the break (x = long), then turned round for the far side.
    turn = Matrix.Rotation(0.0 if toward > 0.0 else math.pi, 3, 'Z')
    m = R.Mason(tint=(0.52, 0.485, 0.445), tile=1.9)

    def lay(along, across, z, size, tilt=0.0, **look):
        p = turn @ Vector((along - long * 0.5, across, 0.0))
        m.lay((p.x, p.y, z), size, turn @ Matrix.Rotation(tilt, 3, 'Y'), **look)
    rows = 5
    for r in range(rows):
        across = -wide * 0.5 + wide * (r + 0.5) / rows
        reach = long + rng.uniform(-0.3, 0.22)
        along = 0.0
        while along < reach - 0.05:
            w = min(rng.uniform(0.5, 0.95), reach - along)
            if reach - along - w < 0.25:
                w = reach - along
            hangs = along + w > reach - 0.1
            lay(along + w * 0.5, across, top - 0.12 + rng.uniform(-0.012, 0.006) - (0.04 if hangs else 0.0), (w - 0.012, wide / rows - 0.012, 0.26),
                0.09 if hangs else 0.0, wear=0.036, loose=0.03 if hangs else 0.008, chips=0.25)
            along += w
    for side in (-1, 1):
        z = -0.75
        row = 0
        while z < top - 0.26:
            tall = min(rng.uniform(0.28, 0.36), top - 0.25 - z)
            # The walls lean out a little farther with every course, and end in torn stone.
            reach = long - 0.75 + 0.5 * (z + 0.75) / (top + 0.75) + rng.uniform(-0.2, 0.2)
            along = 0.0
            while along < reach - 0.05:
                w = min(rng.uniform(0.45, 0.9) * (0.55 if along == 0.0 and row % 2 else 1.0), reach - along)
                lay(along + w * 0.5, side * (wide * 0.5 - 0.24), z + tall * 0.5, (w - 0.012, 0.48, tall - 0.01), wear=0.034, loose=0.05 if along + w > reach - 0.1 else 0.012,
                    tint=WALL, chips=0.2)
                along += w
            z += tall
            row += 1
        along = 0.35
        while along < long - 0.5:
            w = rng.uniform(0.45, 0.8)
            if rng.random() > 0.2:
                lay(along + w * 0.5, side * (wide * 0.5 - 0.1), top + 0.12, (w - 0.015, 0.34, rng.uniform(0.32, 0.42)), wear=0.045, loose=0.04, tint=RIM, chips=0.3)
            along += w
    # The torn end between the walls, and rubble in the lava below it.
    for z in (-0.55, -0.2, 0.15, 0.5, 0.82):
        across = -wide * 0.5 + 0.5
        while across < wide * 0.5 - 0.5:
            w = rng.uniform(0.4, 0.7)
            lay(long - 0.95 + 0.22 * (z + 0.75) + rng.uniform(-0.2, 0.15), across + w * 0.5, z, (0.6, w, 0.34), wear=0.05, loose=0.2, tint=DARK, chips=0.35)
            across += w
    for _ in range(9):
        s = rng.uniform(0.35, 0.8)
        lay(long + rng.uniform(-0.1, 1.5), rng.uniform(-1.9, 1.9), -0.5 + rng.uniform(-0.1, 0.12), (s * 1.3, s, s * 0.7), rng.uniform(-0.4, 0.4), wear=0.05, loose=0.6, tint=DARK, chips=0.4)
    return m.build()


PIECES = {**{name: (lambda n=name: terrace(n)) for name in H.TERRACES}, **{name: (lambda n=name: stairs(n)) for name in H.STAIRS},
          **{name: (lambda n=name: arch(n)) for name in H.ARCHES}, "bridge_stub_0": lambda: stub(0), "bridge_stub_1": lambda: stub(1)}


def build(name):
    """A fresh scene with the piece in it, sooted and shaded."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    rng.seed(name)
    obj = PIECES[name]()
    bpy.context.view_layer.update()
    base = H.TERRACES[name]["base"] if name in H.TERRACES else H.STAIRS[name]["low"] if name in H.STAIRS else 0.0
    if base == 0.0:
        weather(obj, 0.22 if name.startswith(("terrace", "stairs")) else 0.05, 0.5, 1.5)
    cx, cy = middle(name)
    # Near the lava the stones are burned black.
    tint_where(obj, lambda p: max(0.0, min(0.85, (0.55 - p.z) * 0.9 * max(0.0, 1.0 - max(0.0, H.to_melt(p.x + cx, p.y + cy)) / 1.3))), (0.16, 0.13, 0.115))
    obj.name = obj.data.name = name
    C.shade(obj, level=base - 0.02 if name.startswith(("terrace", "stairs")) else -0.6)
    print("PIECE %-16s %6d triangles  %.1f x %.1f x %.1f m" % (name, sum(len(p.vertices) - 2 for p in obj.data.polygons), *obj.dimensions))
    return obj


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    names = [arg for arg in args if arg in PIECES] or list(PIECES)
    for name in names:
        obj = build(name)
        if "--export" in args:
            C.save(obj, R.EXPORT % name)


if __name__ == "__main__":
    main()
