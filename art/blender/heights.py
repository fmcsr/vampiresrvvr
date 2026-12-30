"""The ups and downs of the Ash Fortress: its terraces and the stairs up to them, the lava river sunk in its
bed and the bridges over it. ash_fortress.py models the ground after these tables and writes them into the
map's layout, from which the game knows how high everyone stands (scripts/world/ground_field.gd: the same
sums as height_at()); terraces.py lays the walls, stairs and bridges stone by stone.

Blender units are metres: x east, y north, z up. Outlines run counterclockwise. So far the south-east corner
is built this way; the rest of the map is flat.
"""
import math

# One level is four steps up.
LEVEL = 1.2
STEP_RISE = 0.3
STEP_TREAD = 0.45
# One climbs a flight along a slope that runs through the middle of its steps, so it begins half a tread before the
# first one and is up half a tread before the edge.
STAIR_SHIFT = STEP_TREAD * 0.5

# Terraces: their outline, how high they are and what they stand on.
TERRACES = {
    "terrace_forge": {"outline": [(25.5, -41.0), (38.5, -41.0), (43.6, -38.6), (44.0, -30.0), (40.5, -26.4), (31.0, -27.4), (25.5, -31.5)],
                      "top": LEVEL, "base": 0.0},
    "terrace_watch": {"outline": [(37.2, -33.0), (43.86, -33.0), (44.0, -30.0), (40.5, -26.4), (37.2, -26.75)], "top": LEVEL * 2.0, "base": LEVEL},
    "terrace_battery": {"outline": [(53.6, -48.0), (63.6, -48.0), (63.6, -31.0), (57.4, -31.0), (54.5, -34.2), (54.5, -41.2), (53.6, -45.0)],
                        "top": LEVEL, "base": 0.0},
    "terrace_tower": {"outline": [(57.4, -36.0), (63.6, -36.0), (63.6, -31.0), (57.4, -31.0)], "top": LEVEL * 2.0, "base": LEVEL},
}
# Stairs: the middle of their top edge, which way they climb (radians, 0 = east), how wide they are, and the
# heights they join.
NORTH, EAST = math.pi * 0.5, 0.0
STAIRS = {
    "stairs_broad": {"head": (31.8, -41.0), "climbs": NORTH, "width": 5.2, "low": 0.0, "high": LEVEL},
    "stairs_west": {"head": (25.5, -36.2), "climbs": EAST, "width": 3.6, "low": 0.0, "high": LEVEL},
    "stairs_watch": {"head": (39.6, -33.0), "climbs": NORTH, "width": 3.0, "low": LEVEL, "high": LEVEL * 2.0},
    "stairs_battery": {"head": (57.6, -48.0), "climbs": NORTH, "width": 4.4, "low": 0.0, "high": LEVEL},
    "stairs_tower": {"head": (59.6, -36.0), "climbs": NORTH, "width": 3.0, "low": LEVEL, "high": LEVEL * 2.0},
}
# The lava river: points along its middle and how far its melt reaches to either side there. The melt lies this
# deep, its bed a little deeper (whoever wades in it sinks to the shins), and the banks slope up to the ground.
RIVER = [(76.0, -15.5, 2.3), (69.0, -17.0, 2.2), (62.5, -19.3, 2.1), (56.5, -23.0, 2.0), (52.0, -28.5, 1.9), (49.6, -35.0, 1.9), (48.4, -41.5, 2.1),
         (45.2, -47.5, 2.4), (41.8, -52.5, 2.1), (41.0, -58.5, 2.0), (43.2, -65.0, 2.1), (44.5, -71.0, 2.2), (44.8, -76.0, 2.2)]
MELT = -0.45
BED = -0.6
BANK = 1.2
# Bridges over it that rise to a hump and come down again: their middle, which way they lead, how long and wide
# they are, how much of their length each ramp takes and how high they rise.
ARCHES = {
    "bridge_south": {"at": (41.15, -56.6), "along": 0.0, "length": 9.0, "width": 4.0, "ramp": 3.0, "rise": 0.75},
    "bridge_north": {"at": (54.1, -25.7), "along": -0.72, "length": 9.0, "width": 3.6, "ramp": 3.0, "rise": 0.75},
}
# The high bridge between the two terraces, its middle fallen into the river: what still stands at either end
# (from, to: x along it) level with the terraces.
BROKEN_BRIDGE = {"y": -36.6, "width": 3.4, "top": LEVEL, "stubs": [(43.4, 47.5), (51.1, 54.8)]}


def smooth(t):
    t = max(0.0, min(1.0, t))
    return t * t * (3.0 - 2.0 * t)


def _course():
    """The river's way as a smooth line, a point every metre or less: [(x, y, half width)]."""
    points = [RIVER[0]] + RIVER + [RIVER[-1]]
    line = []
    for p0, p1, p2, p3 in zip(points, points[1:], points[2:], points[3:]):
        count = math.ceil(math.dist(p1[:2], p2[:2]))
        for k in range(count):
            t = k / count
            line.append(tuple(0.5 * (2.0 * b + (c - a) * t + (2.0 * a - 5.0 * b + 4.0 * c - d) * t ** 2 + (3.0 * b - a - 3.0 * c + d) * t ** 3)
                              for a, b, c, d in zip(p0, p1, p2, p3)))
    return line + [RIVER[-1]]


COURSE = _course()


def to_melt(x, y):
    """How far a point is from the river's melt (m; negative over it)."""
    best = math.inf
    for (ax, ay, aw), (bx, by, bw) in zip(COURSE, COURSE[1:]):
        dx, dy = bx - ax, by - ay
        t = max(0.0, min(1.0, ((x - ax) * dx + (y - ay) * dy) / (dx * dx + dy * dy)))
        best = min(best, math.hypot(x - ax - dx * t, y - ay - dy * t) - aw - (bw - aw) * t)
    return best


def bank_height(away):
    """The ground's height this far (m) from the melt."""
    return BED * (1.0 - smooth((away + 0.3) / (BANK + 0.3)))


def inside(outline, x, y):
    within = False
    for (ax, ay), (bx, by) in zip(outline, outline[1:] + outline[:1]):
        if (ay > y) != (by > y) and x < ax + (y - ay) * (bx - ax) / (by - ay):
            within = not within
    return within


def stair_length(stairs):
    return round((stairs["high"] - stairs["low"]) / STEP_RISE) * STEP_TREAD


def in_frame(at, yaw, x, y):
    """A point as (along, across) of something at `at` that points toward yaw."""
    dx, dy = x - at[0], y - at[1]
    return dx * math.cos(yaw) + dy * math.sin(yaw), dy * math.cos(yaw) - dx * math.sin(yaw)


def arch_height(arch, along):
    """How high an arched bridge's deck is so far (m) from its middle."""
    return arch["rise"] * smooth((arch["length"] * 0.5 - abs(along)) / arch["ramp"])


def height_at(x, y):
    """How high the ground is that one walks on there."""
    height = None
    for terrace in TERRACES.values():
        if inside(terrace["outline"], x, y):
            height = max(height or 0.0, terrace["top"])
    for stairs in STAIRS.values():
        along, across = in_frame(stairs["head"], stairs["climbs"], x, y)
        long = stair_length(stairs)
        if -long - STAIR_SHIFT <= along <= 0.0 and abs(across) <= stairs["width"] * 0.5:
            share = min(1.0, 1.0 + (along + STAIR_SHIFT) / long)
            height = max(height or 0.0, stairs["low"] + (stairs["high"] - stairs["low"]) * share)
    for start, end in BROKEN_BRIDGE["stubs"]:
        if start <= x <= end and abs(y - BROKEN_BRIDGE["y"]) <= BROKEN_BRIDGE["width"] * 0.5:
            height = max(height or 0.0, BROKEN_BRIDGE["top"])
    for arch in ARCHES.values():
        along, across = in_frame(arch["at"], arch["along"], x, y)
        if abs(along) <= arch["length"] * 0.5 and abs(across) <= arch["width"] * 0.5:
            height = max(height or 0.0, arch_height(arch, along))
    if height is not None:
        return height
    return bank_height(to_melt(x, y))


def layout():
    """All this in Godot's coordinates (x, z) for the map's layout, lowest first: what lies higher counts."""
    def flat(x, y):
        return [round(x, 3) + 0.0, round(-y, 3) + 0.0]

    def way(yaw):
        return [round(math.cos(yaw), 5) + 0.0, round(-math.sin(yaw), 5) + 0.0]
    tops = []
    for arch in ARCHES.values():
        tops.append({"at": flat(*arch["at"]), "way": way(arch["along"]), "width": arch["width"], "length": arch["length"],
                     "ramp": arch["ramp"], "high": arch["rise"]})
    for terrace in sorted(TERRACES.values(), key=lambda t: t["top"]):
        tops.append({"outline": [flat(x, y) for x, y in terrace["outline"]], "low": terrace["base"], "high": terrace["top"]})
    half = BROKEN_BRIDGE["width"] * 0.5
    for start, end in BROKEN_BRIDGE["stubs"]:
        y = BROKEN_BRIDGE["y"]
        tops.append({"outline": [flat(start, y - half), flat(end, y - half), flat(end, y + half), flat(start, y + half)],
                     "low": 0.0, "high": BROKEN_BRIDGE["top"]})
    for stairs in STAIRS.values():
        x, y = stairs["head"]
        yaw = stairs["climbs"]
        tops.append({"at": flat(x - math.cos(yaw) * STAIR_SHIFT, y - math.sin(yaw) * STAIR_SHIFT), "way": way(yaw), "width": stairs["width"],
                     "length": round(stair_length(stairs), 3), "landing": STAIR_SHIFT, "low": stairs["low"], "high": stairs["high"]})
    return {"tops": tops, "river": {"points": [[*flat(x, y), round(half, 3)] for x, y, half in COURSE],
                                    "melt": MELT + 0.05, "surface": MELT, "bed": BED, "bank": BANK}}
