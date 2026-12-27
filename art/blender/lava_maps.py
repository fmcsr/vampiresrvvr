"""Bakes the lava's two tiling maps out of nothing but noise (textures/lava/, shaders/lava.gdshader):

  lava_relief.png  red, green: the crust's normal (OpenGL); blue: its height; alpha is unused
  lava_heat.png    red: how hot the melt showing through is (1 in open pools and wide cracks, 0 where the crust holds);
                   green: a number of its own for each raft of crust; blue: ropes and folds in the open melt

The crust is broken into rafts of very different sizes; the cracks between them are wide here and hairlines there, some
only run part of the way, and finer ones craze the rafts near them. Where the crust is thinnest the melt lies open.

  Blender --background --factory-startup --python art/blender/lava_maps.py [-- --size 1024]
"""
import os
import sys

import bpy
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.normpath(os.path.join(HERE, "..", "..", "textures", "lava"))
# How many rafts, and how many of the finer pieces they craze into, one tile holds.
RAFTS = 46
PIECES = 420


def fbm(rng, size, slope, low=1.0, high=None):
    """Tiling noise with a 1/f^slope spectrum between low and high (waves across the tile), 0..1, evenly spread."""
    freq = np.fft.fftfreq(size) * size
    fx, fy = np.meshgrid(freq, freq)
    radius = np.hypot(fx, fy)
    band = (radius >= low) & (radius <= (high or size / 2))
    amount = np.zeros_like(radius)
    amount[band] = radius[band] ** (-slope * 0.5 - 0.5)
    phase = np.exp(2j * np.pi * rng.random((size, size)))
    field = np.real(np.fft.ifft2(amount * phase))
    order = np.argsort(field, axis=None)
    even = np.empty(size * size, dtype=np.float32)
    even[order] = np.linspace(0.0, 1.0, size * size, dtype=np.float32)
    return even.reshape(size, size)


def smooth(low, high, values):
    t = np.clip((values - low) / (high - low), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def voronoi(points, x, y):
    """The nearest point's number at each place, and how far the place is from the line where the next one begins."""
    near = np.full(x.shape, 9.0, dtype=np.float32)
    which = np.zeros(x.shape, dtype=np.int32)
    offsets = {}
    for i, (px, py) in enumerate(points):
        dx = (px - x + 0.5) % 1.0 - 0.5
        dy = (py - y + 0.5) % 1.0 - 0.5
        d = dx * dx + dy * dy
        closer = d < near
        near[closer] = d[closer]
        which[closer] = i
        offsets[i] = (dx.astype(np.float32), dy.astype(np.float32)) if len(points) < 80 else None
    own_x = np.empty_like(near)
    own_y = np.empty_like(near)
    own_x = (points[which, 0] - x + 0.5) % 1.0 - 0.5
    own_y = (points[which, 1] - y + 0.5) % 1.0 - 0.5
    edge = np.full(x.shape, 9.0, dtype=np.float32)
    for i, (px, py) in enumerate(points):
        dx = (px - x + 0.5) % 1.0 - 0.5
        dy = (py - y + 0.5) % 1.0 - 0.5
        ax, ay = dx - own_x, dy - own_y
        length = np.sqrt(ax * ax + ay * ay)
        apart = length > 1e-6
        gap = np.where(apart, ((own_x + dx) * 0.5 * ax + (own_y + dy) * 0.5 * ay) / np.maximum(length, 1e-6), 9.0)
        edge = np.minimum(edge, gap)
    return which, np.maximum(edge, 0.0)


def scattered(rng, count, spread):
    """Points over the tile, crowded here and sparse there (spread: a 0..1 field, the odds of a point)."""
    size = spread.shape[0]
    points = []
    gap = 0.55 / np.sqrt(count)
    while len(points) < count:
        x, y = rng.random(2)
        odds = spread[int(y * size), int(x * size)]
        if rng.random() > 0.08 + odds ** 2:
            continue
        room = gap * (1.35 - 0.8 * odds)
        if any(np.hypot((x - px + 0.5) % 1.0 - 0.5, (y - py + 0.5) % 1.0 - 0.5) < room for px, py in points):
            gap *= 0.9995
            continue
        points.append((x, y))
    return np.array(points, dtype=np.float32)


def save(name, channels):
    size = channels[0].shape[0]
    pixels = np.ones((size, size, 4), dtype=np.float32)
    for i, channel in enumerate(channels):
        pixels[..., i] = np.clip(channel, 0.0, 1.0)
    image = bpy.data.images.new(name, size, size, alpha=False)
    image.colorspace_settings.name = "Non-Color"
    # (Blender's rows run up from the bottom, the maps' down from the top.)
    image.pixels.foreach_set(pixels[::-1].ravel())
    image.filepath_raw = os.path.join(OUT, name + ".png")
    image.file_format = "PNG"
    image.save()
    print("SAVED", image.filepath_raw)


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    size = int(args[args.index("--size") + 1]) if "--size" in args else 1024
    os.makedirs(OUT, exist_ok=True)
    rng = np.random.default_rng(17)
    line = (np.arange(size, dtype=np.float32) + 0.5) / size
    x, y = np.meshgrid(line, line)
    # Everything is bent by the same slow and quick noise, so no crack runs straight.
    bend_x = (fbm(rng, size, 2.4, 2) - 0.5) * 0.10 + (fbm(rng, size, 1.6, 9) - 0.5) * 0.030
    bend_y = (fbm(rng, size, 2.4, 2) - 0.5) * 0.10 + (fbm(rng, size, 1.6, 9) - 0.5) * 0.030
    crowd = fbm(rng, size, 2.2, 1, 6)
    rafts, raft_edge = voronoi(scattered(rng, RAFTS, crowd), x + bend_x, y + bend_y)
    pieces, piece_edge = voronoi(scattered(rng, PIECES, fbm(rng, size, 2.0, 2, 10)), x + bend_x * 1.2, y + bend_y * 1.2)
    # How far each crack gapes: hairlines for the most part, wide where the slow noise is high.
    gape = fbm(rng, size, 2.2, 2, 14)
    thin = fbm(rng, size, 2.0, 2, 12)
    width = 0.0012 + 0.021 * gape ** 3.2
    crack = np.exp(-(raft_edge / width) ** 1.15)
    # Some cracks have healed over.
    crack *= smooth(0.10, 0.34, fbm(rng, size, 2.0, 3, 16))
    craze = np.exp(-(piece_edge / (0.0009 + 0.0042 * gape ** 2)) ** 1.1)
    craze *= smooth(0.52, 0.86, thin * 0.6 + np.exp(-raft_edge / 0.035) * 0.5) * 0.62
    # Open melt, its shores following the rafts.
    shore = fbm(rng, size, 2.3, 1, 9)
    pool = smooth(0.80, 0.90, shore * 0.92 + np.exp(-raft_edge / 0.02) * 0.16)
    heat = np.maximum(np.maximum(crack, craze), pool)
    # The heat soaks a little way into the rafts' rims.
    soak = np.exp(-raft_edge / (width * 2.8 + 0.003)) * smooth(0.25, 0.8, gape) * 0.34
    heat = np.maximum(heat, soak)
    number = rng.random(RAFTS).astype(np.float32)[rafts]
    folds = fbm(rng, size, 2.3, 3, 40)
    ropes = 0.5 + 0.5 * np.sin((folds * 1.6 + shore * 3.0) * 2.0 * np.pi)
    ropes = ropes * 0.45 + fbm(rng, size, 1.9, 6, 90) * 0.55
    # The crust: rafts at their own heights and tilts with curled rims, clinker all over, the finer pieces standing proud.
    tilt = rng.normal(0.0, 1.0, (RAFTS, 2)).astype(np.float32)
    slope = (np.sin((x + bend_x) * 2 * np.pi) * tilt[rafts, 0] + np.cos((y + bend_y) * 2 * np.pi) * tilt[rafts, 1]) * 0.10
    height = 0.42 + 0.22 * number + slope
    height += 0.16 * np.exp(-((raft_edge - 0.012) / 0.010) ** 2)
    height += 0.13 * (rng.random(PIECES).astype(np.float32)[pieces] - 0.5) * smooth(0.0, 0.004, piece_edge)
    clinker = np.abs(fbm(rng, size, 2.2, 10, 150) - 0.5) * 2.0
    height += 0.2 * (1.0 - clinker) + 0.05 * fbm(rng, size, 1.6, 40, 200)
    sunk = np.clip(np.maximum(np.exp(-(raft_edge / (width * 1.6)) ** 1.3), np.maximum(pool, craze * 0.6)), 0.0, 1.0)
    height = height * (1.0 - sunk) + (0.12 + 0.05 * ropes) * sunk
    height = np.clip(height, 0.0, 1.2) / 1.2
    # A tile is about 6 m across and the crust stands about 9 cm proud of the melt.
    steep = 0.11 * size / 6.0
    dx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * 0.5 * steep
    dy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * 0.5 * steep
    length = np.sqrt(dx * dx + dy * dy + 1.0)
    save("lava_relief", [0.5 - 0.5 * dx / length, 0.5 + 0.5 * dy / length, height])
    save("lava_heat", [heat, number, ropes])
    print("SHARES open %.2f hot %.2f" % (float((heat > 0.6).mean()), float((heat > 0.2).mean())))


main()
