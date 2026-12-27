"""The tools the interface's pictures share (power_icons.py, ui_kit.py, hud_bar.py): soft edges, colors by heat and clouds of
noise, so everything looks like one hand's work.
"""
import math

import numpy as np


def smooth(low, high, values):
    t = np.clip((values - low) / (high - low), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def ramp(colors, heat):
    """The color of each heat (0..1), linear RGB."""
    heat = np.clip(heat, 0.0, 1.0)
    places = [place for place, _ in colors]
    return np.stack([np.interp(heat, places, [color[i] for _, color in colors]) for i in range(3)], axis=-1).astype(np.float32)


def blur(image, radius, edge="reflect"):
    """Gaussian blur, radius in pixels. edge: beyond the picture's edge it goes on as its mirror image (reflect), as its
    other side (wrap: for one that tiles)."""
    pad = int(min(max(radius * 3.0, 4), min(image.shape[:2]) // 2))
    wide = np.pad(image, [(pad, pad), (pad, pad)] + [(0, 0)] * (image.ndim - 2), mode=edge)
    fy = np.fft.fftfreq(wide.shape[0])[:, None]
    fx = np.fft.rfftfreq(wide.shape[1])[None, :]
    kernel = np.exp(-2.0 * (math.pi * radius) ** 2 * (fx * fx + fy * fy))
    if image.ndim == 3:
        kernel = kernel[..., None]
    soft = np.fft.irfft2(np.fft.rfft2(wide, axes=(0, 1)) * kernel, s=wide.shape[:2], axes=(0, 1))
    return soft[pad:-pad, pad:-pad].astype(np.float32)


def spline(points, count):
    """count places along a smooth curve through points."""
    points = np.asarray(points, dtype=np.float32)
    if len(points) == 2 or len(points) > 20:
        t = np.linspace(0.0, len(points) - 1, count)
        return np.stack([np.interp(t, np.arange(len(points)), points[:, i]) for i in range(points.shape[1])], axis=1).astype(np.float32)
    ends = np.concatenate([[2 * points[0] - points[1]], points, [2 * points[-1] - points[-2]]])
    line = []
    for u in np.linspace(0.0, len(points) - 1 - 1e-6, count):
        i = int(u)
        t = u - i
        a, b, c, d = ends[i:i + 4]
        line.append(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
    return np.asarray(line, dtype=np.float32)


def look_up(field, x, y):
    """A tiling field at places x, y (one tile: 0 to 1), smoothly."""
    size = field.shape[0]
    x = np.mod(x, 1.0) * size
    y = np.mod(y, 1.0) * size
    x0, y0 = np.floor(x).astype(np.int32), np.floor(y).astype(np.int32)
    fx, fy = x - x0, y - y0
    x0, y0 = x0 % size, y0 % size
    x1, y1 = (x0 + 1) % size, (y0 + 1) % size
    return ((field[y0, x0] * (1 - fx) + field[y0, x1] * fx) * (1 - fy) + (field[y1, x0] * (1 - fx) + field[y1, x1] * fx) * fy).astype(np.float32)


def clouds(rng, slope=1.9, low=1.0, high=None, size=256):
    """Tiling noise, 0..1, evenly spread: size px, its waves low to high of them across, the smaller ones fainter the
    steeper the slope."""
    freq = np.fft.fftfreq(size) * size
    fx, fy = np.meshgrid(freq, freq)
    radius = np.hypot(fx, fy)
    band = (radius >= low) & (radius <= (high or size / 2))
    amount = np.zeros_like(radius)
    amount[band] = radius[band] ** (-slope * 0.5 - 0.5)
    field = np.real(np.fft.ifft2(amount * np.exp(2j * np.pi * rng.random((size, size)))))
    order = np.argsort(field, axis=None)
    even = np.empty(size * size, dtype=np.float32)
    even[order] = np.linspace(0.0, 1.0, size * size, dtype=np.float32)
    return even.reshape(size, size)


def shown(light):
    """Light as a screen shows it: a lens's soft shoulder, then the screen's own curve. Linear in, 0..1 out."""
    light = np.maximum(light, 0.0)
    soft = (light * (2.51 * light + 0.03)) / (light * (2.43 * light + 0.59) + 0.14)
    return np.clip(soft, 0.0, 1.0) ** (1.0 / 2.2)


def halve(image, times=2):
    """A picture made times smaller, each pixel the mean of those it covers."""
    height, width = image.shape[0] // times, image.shape[1] // times
    return image[:height * times, :width * times].reshape(height, times, width, times, -1).mean(axis=(1, 3))
