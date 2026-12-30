"""Makes the pictures of the powers, the weapons' special moves and the boons (ui/powers/<name>.png): each one shows what
happens when it's used. The things in it are the game's own models (weapons, rocks, ice, the hero), photographed in the dark
with one strong light; fire, lightning and light are laid over them out of noise; a lens' bloom and dark corners finish them
all the same way.

  Blender --background --factory-startup --python art/blender/power_icons.py -- [name ...] [--sheet <png>]

No names: all of them. --sheet: also puts them side by side in one picture, large and as small as the game shows them.
"""
import math
import os
import re
import sys
import tempfile
import zipfile

import bmesh
import bpy
import numpy as np
from mathutils import Euler, Matrix, Quaternion, Vector

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import painted as P  # noqa: E402
from brush import blur, clouds, halve, look_up, ramp, shown, smooth, spline  # noqa: E402
from fire_flipbook import write_png  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "ui", "powers")
MODELS = os.path.join(ROOT, "models")
# Pixels painted on, and in the finished picture.
SIZE = 1024
FINAL = 512
# How large a sheet shows them.
SHEET = 256
# Pixels in the measure that brushes, blurs and outlines are given in.
GRAIN = SIZE / 512.0
# The camera's lens, mm; it stands where the plane y = 0 fills the picture from -1 to 1.
LENS = 70.0

# Colors of heat, from the edge of a flame to its heart: (heat, linear RGB).
FIRE = [(0.0, (0.05, 0.003, 0.0)), (0.22, (0.42, 0.035, 0.004)), (0.48, (1.15, 0.21, 0.02)), (0.74, (2.0, 0.78, 0.12)), (1.0, (2.8, 2.1, 1.05))]
CRIMSON = [(0.0, (0.04, 0.0, 0.0)), (0.25, (0.30, 0.006, 0.006)), (0.55, (1.1, 0.05, 0.03)), (0.8, (2.1, 0.42, 0.16)), (1.0, (2.9, 1.7, 1.1))]
FROST = [(0.0, (0.0, 0.01, 0.04)), (0.25, (0.01, 0.09, 0.24)), (0.55, (0.08, 0.42, 0.85)), (0.8, (0.5, 1.15, 1.6)), (1.0, (2.0, 2.5, 2.8))]
SPIRIT = [(0.0, (0.0, 0.02, 0.02)), (0.25, (0.01, 0.13, 0.13)), (0.55, (0.10, 0.55, 0.50)), (0.8, (0.6, 1.5, 1.35)), (1.0, (2.1, 2.7, 2.5))]
SHADOW = [(0.0, (0.01, 0.0, 0.03)), (0.25, (0.07, 0.02, 0.20)), (0.55, (0.32, 0.11, 0.85)), (0.8, (0.95, 0.55, 1.9)), (1.0, (2.2, 1.9, 2.9))]
GOLD = [(0.0, (0.03, 0.012, 0.0)), (0.25, (0.24, 0.10, 0.015)), (0.55, (0.95, 0.48, 0.09)), (0.8, (2.0, 1.35, 0.5)), (1.0, (2.9, 2.5, 1.7))]
STEEL = [(0.0, (0.01, 0.012, 0.018)), (0.25, (0.07, 0.09, 0.13)), (0.55, (0.36, 0.45, 0.62)), (0.8, (1.1, 1.3, 1.6)), (1.0, (2.4, 2.6, 2.8))]
ANCESTORS = [(0.0, (0.0, 0.006, 0.03)), (0.25, (0.03, 0.06, 0.24)), (0.55, (0.16, 0.30, 0.90)), (0.8, (0.75, 1.0, 1.9)), (1.0, (2.0, 2.3, 2.9))]
DUST = [(0.0, (0.02, 0.014, 0.01)), (0.3, (0.10, 0.07, 0.048)), (0.65, (0.34, 0.25, 0.17)), (1.0, (0.85, 0.68, 0.48))]

PAINTERS = {}


def picture(name):
    def keep(function):
        PAINTERS[name] = function
        return function
    return keep


# --- The canvas -------------------------------------------------------------------------------------

class Canvas:
    """A square picture in linear light. Places in it are (x, y) from -1 to 1, right and up."""

    def __init__(self, seed):
        self.rng = np.random.default_rng(seed)
        line = (np.arange(SIZE) + 0.5) / SIZE * 2.0 - 1.0
        self.x, self.y = np.meshgrid(line, line[::-1])
        self.x = self.x.astype(np.float32)
        self.y = self.y.astype(np.float32)
        self.rgb = np.zeros((SIZE, SIZE, 3), dtype=np.float32)

    def noise(self, slope=1.9, low=1.0, high=None, size=256):
        """Tiling clouds, 0..1, evenly spread."""
        return clouds(self.rng, slope, low, high, size)

    def backdrop(self, dark, light, at=(0.0, 0.0), reach=1.2, clouds=0.75):
        """Dark air with a dim light somewhere behind."""
        haze = look_up(self.noise(2.2, 1.0, 24), self.x * 0.34 + 0.3, self.y * 0.34)
        fall = np.exp(-((self.x - at[0]) ** 2 + (self.y - at[1]) ** 2) / (reach * reach) * 2.2)
        glow = fall * (1.0 - clouds + clouds * haze * 1.7)
        self.rgb = np.asarray(dark, np.float32) + glow[..., None] * np.asarray(light, np.float32)

    def over(self, color, alpha):
        alpha = np.clip(alpha, 0.0, 1.0)[..., None]
        self.rgb = self.rgb * (1.0 - alpha) + color * alpha

    def add(self, color):
        self.rgb = self.rgb + color

    def lay(self, shot):
        """Puts a render (premultiplied RGBA, see shoot()) over what's painted so far."""
        self.rgb = self.rgb * (1.0 - shot[..., 3:4]) + shot[..., :3]

    def shade(self, at, reach, amount, squash=1.0):
        """Darkens round a place, so what comes over it stands out."""
        fall = np.exp(-((self.x - at[0]) ** 2 + ((self.y - at[1]) / squash) ** 2) / (reach * reach))
        self.rgb = self.rgb * (1.0 - amount * fall)[..., None]

    def light(self, at, reach, color, power=2.0):
        """A soft ball of light."""
        fall = np.exp(-(np.hypot(self.x - at[0], self.y - at[1]) / reach) ** power)
        self.add(fall[..., None] * np.asarray(color, np.float32))

    def star(self, at, reach, color, points=4, turn=0.0, thin=0.045):
        """A flash with spikes of light."""
        dx, dy = self.x - at[0], self.y - at[1]
        glow = np.zeros_like(dx)
        for i in range(points):
            angle = turn + math.pi * i / points
            along = np.abs(dx * math.cos(angle) + dy * math.sin(angle)) / reach
            across = np.abs(-dx * math.sin(angle) + dy * math.cos(angle)) / reach
            spike = np.clip(1.0 - along, 0.0, 1.0)
            glow += np.exp(-(across / (thin * (0.15 + spike))) ** 2) * spike ** 2
        self.add(glow[..., None] * np.asarray(color, np.float32))
        self.light(at, reach * 0.2, np.asarray(color, np.float32) * 1.4)

    def follow(self, points, count=60):
        """How far along a line drawn through points each pixel's nearest place is (0..1), and how far beside it the
        pixel lies (left of its way: positive)."""
        line = spline(points, count)
        best = np.full(self.x.shape, 1e9, dtype=np.float32)
        t = np.zeros_like(self.x)
        side = np.zeros_like(self.x)
        for i in range(count - 1):
            a, b = line[i], line[i + 1]
            step = b - a
            length = float(np.hypot(*step)) + 1e-9
            way = step / length
            dx, dy = self.x - a[0], self.y - a[1]
            along = np.clip(dx * way[0] + dy * way[1], 0.0, length)
            away = np.hypot(dx - way[0] * along, dy - way[1] * along)
            nearer = away < best
            best[nearer] = away[nearer]
            t[nearer] = ((i + along / length) / (count - 1))[nearer]
            side[nearer] = np.where(way[0] * dy - way[1] * dx >= 0.0, away, -away)[nearer]
        return t, side

    def flame(self, points, width, colors=FIRE, ragged=1.0, heat=1.0, root=0.12, solid=1.0, streaks=(3.2, 0.9)):
        """A tongue of fire (or of anything that burns like it) along points, width wide at its fullest."""
        t, side = self.follow(points)
        tear = look_up(self.noise(1.7, 2.0, 60), side * streaks[0] + self.rng.random(), t * streaks[1] + self.rng.random())
        full = width * smooth(-0.02, root, t) * np.clip(1.0 - t, 0.0, 1.0) ** 0.75
        body = 1.0 - np.abs(side) / np.maximum(full, 1e-4) + (tear - 0.5) * ragged * (0.35 + 1.5 * t)
        body = np.clip(body, 0.0, 1.0) * smooth(1.0, 0.94, t)
        glow = body ** 0.8 * heat * (1.0 - 0.35 * t)
        self.over(ramp(colors, glow), smooth(0.02, 0.4 / max(solid, 0.01), body))
        return body

    def slash(self, center, radius, start, end, width, colors=STEEL, squash=1.0, turn=0.0, heat=1.0, tail=1.0, solid=1.0, comb=0.55):
        """The path of a blade: a crescent round center from angle start to end (degrees), widest and brightest near its
        end, combed by streaks. squash flattens the circle (seen from a slant), turn leans it."""
        lean = math.radians(turn)
        dx = (self.x - center[0]) * math.cos(lean) + (self.y - center[1]) * math.sin(lean)
        dy = (-(self.x - center[0]) * math.sin(lean) + (self.y - center[1]) * math.cos(lean)) / squash
        away = np.hypot(dx, dy)
        swept = math.radians(end - start)
        angle = (np.arctan2(dy, dx) - math.radians(start)) * np.sign(swept)
        t = np.mod(angle, 2.0 * math.pi) / abs(swept)
        shape = smooth(0.0, 0.75, t) ** tail * smooth(1.0, 0.97, t)
        inner = (radius - away) / np.maximum(width * shape, 1e-4)
        body = smooth(-0.04, 0.05, inner) * np.clip(1.0 - inner, 0.0, 1.0) ** 1.4 * (t <= 1.0)
        lines = look_up(self.noise(1.2, 3.0, 90), (radius - away) * 1.9, t * 0.12)
        body = body * (1.0 - comb + comb * 1.7 * lines)
        glow = np.clip(body, 0.0, 1.0) * (0.35 + 0.65 * smooth(0.1, 0.95, t)) * heat
        self.over(ramp(colors, glow), np.clip(body * 1.6 * solid, 0.0, 1.0) * smooth(0.0, 0.2, t))
        return body

    def ring(self, center, radius, width, colors, squash=1.0, heat=1.0, broken=0.5, turn=0.0):
        """A ring of light, seen from a slant when squashed."""
        lean = math.radians(turn)
        dx = (self.x - center[0]) * math.cos(lean) + (self.y - center[1]) * math.sin(lean)
        dy = (-(self.x - center[0]) * math.sin(lean) + (self.y - center[1]) * math.cos(lean)) / squash
        away = np.hypot(dx, dy)
        angle = np.arctan2(dy, dx) / (2.0 * math.pi)
        tear = look_up(self.noise(1.6, 2.0, 40), away * 1.5, np.abs(angle * 2.0))
        inside = (radius - away) / width
        body = np.where(inside < 0.0, np.exp(-(inside * 5.0) ** 2), np.exp(-np.clip(inside, 0.0, None) * 1.6))
        body = body * (1.0 - broken + broken * 1.8 * tear)
        glow = np.clip(body, 0.0, 1.0) * heat
        self.add(ramp(colors, glow) * smooth(0.08, 0.5, glow)[..., None])

    def bolt(self, start, end, width, colors=GOLD, jag=0.2, forks=3, heat=1.0):
        """Lightning from start to end, with side branches."""
        line = np.array([start, end], dtype=np.float32)
        spread = jag * np.hypot(end[0] - start[0], end[1] - start[1])
        for _ in range(5):
            middle = (line[:-1] + line[1:]) * 0.5
            way = line[1:] - line[:-1]
            normal = np.stack([-way[:, 1], way[:, 0]], axis=1) / (np.hypot(way[:, 0], way[:, 1])[:, None] + 1e-6)
            middle = middle + normal * (self.rng.random((len(middle), 1)) - 0.5) * spread
            woven = np.empty((len(line) + len(middle), 2), dtype=np.float32)
            woven[0::2], woven[1::2] = line, middle
            line = woven
            spread *= 0.52
        t, side = self.follow(line, len(line))
        near = np.abs(side) / (width * (1.0 - 0.55 * t))
        self.add(ramp(colors, 0.62 * heat * np.exp(-near / 5.0)) * (0.5 * np.exp(-near / 4.0))[..., None])
        self.over(ramp(colors, heat * np.clip(1.25 - near * 0.5, 0.0, 1.0)), smooth(1.5, 0.7, near))
        for i in range(forks):
            place = line[int(len(line) * (0.2 + 0.6 * (i + self.rng.random()) / max(forks, 1)))]
            way = np.array([end[0] - start[0], end[1] - start[1]])
            angle = math.atan2(way[1], way[0]) + (1 if i % 2 else -1) * (0.45 + 0.5 * self.rng.random())
            long = np.hypot(*way) * (0.2 + 0.2 * self.rng.random())
            self.bolt(place, (place[0] + math.cos(angle) * long, place[1] + math.sin(angle) * long), width * 0.42, colors, jag, 0, heat * 0.85)

    def sparks(self, count, at, spread, way, colors=FIRE, size=0.011, stretch=5.0, reach=1.0, heat=0.9):
        """Bits of fire flying off from at, along way (an angle in degrees) more or less."""
        for _ in range(count):
            angle = math.radians(way + (self.rng.random() - 0.5) * spread)
            far = reach * self.rng.random() ** 0.6
            x, y = at[0] + math.cos(angle) * far, at[1] + math.sin(angle) * far
            big = size * (0.4 + self.rng.random() ** 2 * 1.3)
            dx, dy = self.x - x, self.y - y
            along = (dx * math.cos(angle) + dy * math.sin(angle)) / (big * stretch)
            across = (-dx * math.sin(angle) + dy * math.cos(angle)) / big
            shape = np.exp(-(along ** 2 + across ** 2))
            self.add(ramp(colors, shape * heat) * shape[..., None])

    def cracks(self, center, count, reach, width, colors=FIRE, squash=0.45, heat=1.0, seed_angle=0.0):
        """Glowing cracks running out from center over ground seen from a slant."""
        for i in range(count):
            angle = seed_angle + 2.0 * math.pi * (i + 0.7 * self.rng.random()) / count
            points = [np.array(center, dtype=np.float32)]
            long = reach * (0.65 + 0.35 * self.rng.random())
            for _ in range(5):
                angle += (self.rng.random() - 0.5) * 0.95
                points.append(points[-1] + np.array([math.cos(angle), math.sin(angle) * squash]) * long / 5.0)
            t, side = self.follow(points, 24)
            near = np.abs(side) / (width * (1.05 - t))
            self.add(ramp(colors, 0.5 * heat * np.exp(-near / 3.5)) * (0.45 * np.exp(-near / 3.0))[..., None])
            self.over(ramp(colors, heat * np.clip(1.15 - near * 0.55, 0.0, 1.0)), smooth(1.3, 0.6, near))

    def finish(self, bloom=0.5, vignette=0.62):
        """Bloom, the light of a real lens squeezed into what a screen shows, and darker corners."""
        rgb = np.maximum(self.rgb, 0.0)
        bright = np.maximum(rgb - 0.75, 0.0)
        rgb = rgb + (blur(bright, 9.0 * GRAIN) * 0.6 + blur(bright, 30.0 * GRAIN) * 0.5) * bloom
        picture_ = shown(rgb)
        edge = np.maximum(np.abs(self.x), np.abs(self.y))
        corner = np.hypot(self.x, self.y)
        picture_ = picture_ * (1.0 - vignette * smooth(0.72, 1.42, corner) - 0.35 * smooth(0.86, 1.0, edge))[..., None]
        return np.clip(halve(picture_, SIZE // FINAL), 0.0, 1.0)


def seen(point):
    """Where on the canvas a place in the scene is."""
    away = LENS / 18.0 / (LENS / 18.0 + point[1])
    return (point[0] * away, point[2] * away)


def shift(shot, x, y):
    """A render moved by x, y (in the canvas's units); what comes in from outside is clear."""
    right, down = int(round(x * SIZE / 2)), int(round(-y * SIZE / 2))
    moved = np.zeros_like(shot)
    moved[max(down, 0):SIZE + min(down, 0), max(right, 0):SIZE + min(right, 0)] = shot[max(-down, 0):SIZE + min(-down, 0), max(-right, 0):SIZE + min(-right, 0)]
    return moved


def ghost(shot, colors, heat=1.0, solid=0.8, fill=0.2):
    """What's in a render as a thing of light: brightest along its outline; fill: how bright it is within."""
    alpha = shot[..., 3]
    inside = blur(alpha, 7.0 * GRAIN)
    line = alpha * np.clip(1.6 - 1.7 * inside, 0.0, 1.0)
    value = np.clip(shot[..., :3].mean(axis=-1) * 1.6, 0.0, 1.0)
    glow = alpha * np.clip(fill + 0.45 * value + line, 0.0, 1.0) * heat
    veil = np.clip(alpha * (0.3 + 0.7 * line + 0.35 * value) * solid, 0.0, 1.0)
    return np.concatenate([ramp(colors, glow) * veil[..., None], veil[..., None]], axis=-1)


def rim(shot, color, wide=3.0, way=(0.0, 0.0)):
    """Light on the outline of what's in a render, more on the side it comes from (way)."""
    alpha = shot[..., 3]
    soft = blur(alpha, wide * GRAIN)
    line = alpha * np.clip(1.0 - soft, 0.0, 1.0) * 2.0
    if way != (0.0, 0.0):
        gy, gx = np.gradient(soft)
        line = line * np.clip((-gx * way[0] + gy * way[1]) / (np.hypot(gx, gy) + 1e-5) * 0.7 + 0.4, 0.0, 1.0)
    lit = shot.copy()
    lit[..., :3] += np.clip(line, 0.0, 1.0)[..., None] * np.asarray(color, np.float32)
    return lit


# --- The models -------------------------------------------------------------------------------------

def bring(path, *names):
    """Loads a model and returns its named objects (all of them without names), standing at the origin."""
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(MODELS, path))
    new = [obj for obj in bpy.data.objects if obj not in before]
    found = [next(obj for obj in new if obj.name.split(".")[0] == name) for name in names] if names else [obj for obj in new if obj.type == 'MESH']
    for obj in new:
        if obj not in found and obj.type == 'MESH':
            bpy.data.objects.remove(obj, do_unlink=True)
    for obj in found:
        obj.rotation_mode = 'XYZ'
    return found if len(found) != 1 else found[0]


def weapon(name):
    return bring("items/%s.gltf" % name)


# What the hero wears in the pictures.
CLOTHES = ["Head", "Trousers", "Coat", "Skirts", "Sash", "Sash_Back", "Boots", "Bracers", "Cape", "Pelt"]


def hood(armature):
    """A hood in place of the hero's head, so nobody can tell who he is or what he has on it. His hands are part of the
    same mesh as his head (hero_coat.py) and stay."""
    bone = next(bone for bone in armature.pose.bones if bone.name.lower().endswith("head"))
    skull = next(obj for obj in armature.children_recursive if obj.name.startswith("Head"))
    low, high = np.min([v.co for v in skull.data.vertices], axis=0), np.max([v.co for v in skull.data.vertices], axis=0)
    middle = Vector(((low[0] + high[0]) / 2.0, (low[1] + high[1]) / 2.0 + 0.012, high[2] - 0.115))
    hands = bmesh.new()
    hands.from_mesh(skull.data)
    bmesh.ops.delete(hands, geom=[vertex for vertex in hands.verts if abs(vertex.co.x) < 0.4], context='VERTS')
    hands.to_mesh(skull.data)
    hands.free()
    skull.name = "Hands"
    for name in ("Hood", "Hollow"):
        shell = bmesh.new()
        bmesh.ops.create_uvsphere(shell, u_segments=32, v_segments=22, radius=1.0)
        if name == "Hood":
            open_ = [face for face in shell.faces if face.calc_center_median().y < -0.62 and -0.8 < face.calc_center_median().z < 0.5]
            bmesh.ops.delete(shell, geom=open_, context='FACES')
        for vertex in shell.verts:
            x, y, z = vertex.co
            flare = 1.0 + 1.5 * max(-z - 0.35, 0.0) ** 1.3
            # It comes to a soft point over the brow and falls back from there.
            peak = max(z, 0.0) ** 2 * (1.0 - min(abs(x) * 1.3, 1.0))
            behind = max(y, 0.0) * max(z + 0.3, 0.0)
            vertex.co = Vector((x * 0.126 * flare, y * 0.158 * flare + 0.055 * behind - 0.035 * peak, z * 0.150 + 0.030 * behind + 0.034 * peak))
            if name == "Hollow":
                vertex.co *= 0.93
            vertex.co += middle
        data = bpy.data.meshes.new(name)
        shell.to_mesh(data)
        shell.free()
        obj = bpy.data.objects.new(name, data)
        bpy.context.scene.collection.objects.link(obj)
        obj.parent = armature
        obj.matrix_local = bone.matrix @ bone.bone.matrix_local.inverted()
        if name == "Hood":
            obj.modifiers.new("Thick", 'SOLIDIFY').thickness = 0.010
        for polygon in data.polygons:
            polygon.use_smooth = True


def hero(clip, share, wears=None, holds="sword"):
    """The hero as he is share (0..1) of the way through clip, a weapon (items/) in his right hand: his armature. He's a
    black shape in a hood that only the light on his edges draws, so the pictures are true whatever he wears. Facing the
    camera, 1.8 m tall, his feet at the origin."""
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(MODELS, "hero", "hero.gltf"))
    new = [obj for obj in bpy.data.objects if obj not in before]
    armature = next(obj for obj in new if obj.type == 'ARMATURE')
    keep = (CLOTHES if wears is None else wears) + (["Sword"] if holds else [])
    for obj in new:
        if obj.type == 'MESH' and obj.name.split(".")[0] not in keep:
            bpy.data.objects.remove(obj, do_unlink=True)
    held = next((obj for obj in armature.children_recursive if obj.name.startswith("Sword")), None)
    if held:
        # Every weapon is built the way the hand holds it.
        held.data = weapon(holds).data
    action = bpy.data.actions[clip]
    data = armature.animation_data
    for track in list(data.nla_tracks):
        data.nla_tracks.remove(track)
    data.action = action
    if data.action_slot is None and len(action.slots):
        data.action_slot = action.slots[0]
    start, end = action.frame_range
    frame = start + (end - start) * share
    bpy.context.scene.frame_set(int(frame), subframe=frame - int(frame))
    armature.rotation_mode = 'XYZ'
    if "Head" in keep:
        hood(armature)
    dress(surface("shade", (0.004, 0.004, 0.005), 0.5), *[obj for obj in armature.children_recursive if obj.type == 'MESH' and obj != held])
    night = surface("night", (0.0, 0.0, 0.0), 1.0)
    night.node_tree.nodes["Principled BSDF"].inputs["Specular IOR Level"].default_value = 0.0
    dress(night, *[obj for obj in armature.children_recursive if obj.name.startswith("Hollow")])
    if held:
        dress(surface("dark steel", (0.02, 0.02, 0.024), 0.28, 0.8), held)
    return armature


def open_hands(armature, how, sides="lr"):
    """Opens his fists: how far (0 as the clip has them, 1 with the fingers straight), and of which hands."""
    # The clip would close them again when the picture is taken; without it he stays as he stands.
    armature.animation_data.action = None
    for bone in armature.pose.bones:
        if bone.name.startswith(("thumb", "index", "middle", "ring", "pinky")) and bone.name[-1] in sides:
            bone.rotation_quaternion = bone.rotation_quaternion.slerp(Quaternion(), how)


def hands(armature):
    """His hands alone."""
    return next(obj for obj in armature.children_recursive if obj.name.startswith("Hands"))


def copy(obj):
    twin = obj.copy()
    bpy.context.scene.collection.objects.link(twin)
    return twin


def put(obj, at=(0.0, 0.0, 0.0), turn=(0.0, 0.0, 0.0), size=1.0, middle=(0.0, 0.0, 0.0)):
    """Moves obj so that its own point middle lies at at (x right, y away from the camera, z up), turned by turn
    (degrees round x, y, z) and scaled."""
    turned = Euler([math.radians(angle) for angle in turn], 'XYZ').to_matrix().to_4x4()
    scale = size if isinstance(size, (tuple, list)) else (size, size, size)
    obj.matrix_world = Matrix.Translation(at) @ turned @ Matrix.Diagonal((*scale, 1.0)) @ Matrix.Translation(-Vector(middle))
    return obj


def surface(name, color=(0.1, 0.1, 0.1), rough=0.5, metal=0.0, glow=None, strength=1.0, rim=None, bumps=0.0, rim_power=0.35):
    """A plain material; glow: it shines by itself in that color; rim: its edges do."""
    material = bpy.data.materials.new(name)
    material.use_nodes = True
    nodes, links = material.node_tree.nodes, material.node_tree.links
    shader = nodes["Principled BSDF"]
    shader.inputs["Base Color"].default_value = (*color, 1.0)
    shader.inputs["Roughness"].default_value = rough
    shader.inputs["Metallic"].default_value = metal
    if bumps > 0.0:
        noise = nodes.new("ShaderNodeTexNoise")
        noise.inputs["Scale"].default_value = 7.0
        noise.inputs["Detail"].default_value = 8.0
        bump = nodes.new("ShaderNodeBump")
        bump.inputs["Strength"].default_value = bumps
        bump.inputs["Distance"].default_value = 0.08
        links.new(noise.outputs["Fac"], bump.inputs["Height"])
        links.new(bump.outputs["Normal"], shader.inputs["Normal"])
    if glow or rim:
        shader.inputs["Emission Color"].default_value = (*(glow or rim), 1.0)
        shader.inputs["Emission Strength"].default_value = strength
    if rim:
        facing = nodes.new("ShaderNodeLayerWeight")
        facing.inputs["Blend"].default_value = rim_power
        power = nodes.new("ShaderNodeMath")
        power.operation = 'MULTIPLY'
        power.inputs[1].default_value = strength
        links.new(facing.outputs["Facing"], power.inputs[0])
        links.new(power.outputs[0], shader.inputs["Emission Strength"])
    return material


def molten(name, color=(0.02, 0.016, 0.014), scale=2.6, strength=9.0, hot=(1.0, 0.22, 0.02), wide=0.09):
    """Black rock with glowing cracks all over."""
    material = surface(name, color, 0.85, bumps=0.8)
    nodes, links = material.node_tree.nodes, material.node_tree.links
    shader = nodes["Principled BSDF"]
    place = nodes.new("ShaderNodeTexCoord")
    warp = nodes.new("ShaderNodeTexNoise")
    warp.inputs["Scale"].default_value = 3.0
    mix = nodes.new("ShaderNodeMix")
    mix.data_type = 'VECTOR'
    mix.inputs["Factor"].default_value = 0.18
    cells = nodes.new("ShaderNodeTexVoronoi")
    cells.feature = 'DISTANCE_TO_EDGE'
    cells.inputs["Scale"].default_value = scale
    band = nodes.new("ShaderNodeMapRange")
    band.interpolation_type = 'SMOOTHSTEP'
    band.inputs["From Min"].default_value = wide
    band.inputs["From Max"].default_value = 0.0
    power = nodes.new("ShaderNodeMath")
    power.operation = 'MULTIPLY'
    power.inputs[1].default_value = strength
    links.new(place.outputs["Object"], warp.inputs["Vector"])
    links.new(place.outputs["Object"], mix.inputs[4])
    links.new(warp.outputs["Color"], mix.inputs[5])
    links.new(mix.outputs[1], cells.inputs["Vector"])
    links.new(cells.outputs["Distance"], band.inputs["Value"])
    links.new(band.outputs["Result"], power.inputs[0])
    shader.inputs["Emission Color"].default_value = (*hot, 1.0)
    links.new(power.outputs[0], shader.inputs["Emission Strength"])
    return material


def ice(name, deep=(0.004, 0.05, 0.13), edge=(0.35, 0.85, 1.25), strength=1.6):
    """Ice lit from inside: dark and clear in the middle of a face, bright along its edges, cloudy here and there."""
    material = surface(name, deep, 0.12, rim=edge, strength=strength, bumps=0.25, rim_power=0.42)
    material.node_tree.nodes["Principled BSDF"].inputs["Specular IOR Level"].default_value = 1.0
    return material


def link_mesh(wide=0.62, thick=0.13, round_=26, sides=10):
    """One link of a chain, 1 long, along z."""
    vertices, faces = [], []
    straight = (1.0 - wide) / 2.0
    for i in range(round_):
        angle = 2.0 * math.pi * i / round_
        lift = straight if math.sin(angle) > 1e-6 else -straight if math.sin(angle) < -1e-6 else 0.0
        middle = Vector((math.cos(angle) * (wide / 2.0 - thick), 0.0, math.sin(angle) * (wide / 2.0 - thick) + lift))
        out = Vector((math.cos(angle), 0.0, math.sin(angle)))
        for k in range(sides):
            turn = 2.0 * math.pi * k / sides
            vertices.append(middle + out * math.cos(turn) * thick + Vector((0.0, math.sin(turn) * thick, 0.0)))
    for i in range(round_):
        for k in range(sides):
            j, m = (i + 1) % round_, (k + 1) % sides
            faces.append((i * sides + k, i * sides + m, j * sides + m, j * sides + k))
    mesh = bpy.data.meshes.new("link")
    mesh.from_pydata(vertices, [], faces)
    for face in mesh.polygons:
        face.use_smooth = True
    return mesh


def chain(points, link, material, end=None, end_size=1.0, taper=1.0):
    """A chain through points (x, y, z), its links link long at the start and taper times that at the end, and end (a
    model that points along +y, like the hook) on its last one."""
    mesh = link_mesh()
    mesh.materials.append(material)
    line = spline(points, 200)
    far = np.concatenate([[0.0], np.cumsum(np.linalg.norm(np.diff(line, axis=0), axis=1))])
    parts = []
    along, i = 0.0, 0
    while along < far[-1]:
        long = link * (1.0 + (taper - 1.0) * along / far[-1])
        at = Vector([np.interp(along, far, line[:, k]) for k in range(3)])
        after = Vector([np.interp(min(along + long * 0.5, far[-1]), far, line[:, k]) for k in range(3)])
        before = Vector([np.interp(max(along - long * 0.5, 0.0), far, line[:, k]) for k in range(3)])
        way = (after - before).normalized()
        part = bpy.data.objects.new("link", mesh)
        bpy.context.scene.collection.objects.link(part)
        part.matrix_world = Matrix.Translation(at) @ way.to_track_quat('Z', 'Y').to_matrix().to_4x4() @ Matrix.Rotation(math.pi / 2.0 * (i % 2) + 0.4, 4, 'Z') @ Matrix.Scale(long, 4)
        parts.append(part)
        along += long * 0.74
        i += 1
    if end:
        end.matrix_world = Matrix.Translation(Vector(line[-1])) @ way.to_track_quat('Y', 'Z').to_matrix().to_4x4() @ Matrix.Scale(end_size, 4)
        parts.append(end)
    return parts


def lathe(profile, material, sides=40):
    """A turned shape: profile (radius, height) spun round z."""
    vertices = [(r * math.cos(2 * math.pi * k / sides), r * math.sin(2 * math.pi * k / sides), z) for r, z in profile for k in range(sides)]
    faces = [(i * sides + k, i * sides + (k + 1) % sides, (i + 1) * sides + (k + 1) % sides, (i + 1) * sides + k) for i in range(len(profile) - 1) for k in range(sides)]
    mesh = bpy.data.meshes.new("lathe")
    mesh.from_pydata(vertices, [], faces)
    for face in mesh.polygons:
        face.use_smooth = True
    mesh.materials.append(material)
    obj = bpy.data.objects.new("lathe", mesh)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def dress(material, *objects):
    for obj in objects:
        obj.data = obj.data.copy()
        obj.data.materials.clear()
        obj.data.materials.append(material)


def shoot(objects, lights, air=(0.02, 0.022, 0.03), samples=64):
    """Renders just these objects: a premultiplied RGBA picture in linear light. lights: (where from, color, power, how
    big) each, aimed at the middle."""
    scene = bpy.context.scene
    visible = set()
    for obj in objects:
        visible.add(obj)
        visible.update(obj.children_recursive)
    for obj in scene.objects:
        obj.hide_render = obj.type == 'MESH' and obj not in visible
    if scene.camera is None:
        camera = bpy.data.objects.new("camera", bpy.data.cameras.new("camera"))
        camera.data.lens = LENS
        camera.location = (0.0, -LENS / 18.0, 0.0)
        camera.rotation_euler = (math.pi / 2.0, 0.0, 0.0)
        scene.collection.objects.link(camera)
        scene.camera = camera
    for old in [obj for obj in scene.objects if obj.type == 'LIGHT']:
        bpy.data.objects.remove(old, do_unlink=True)
    for where, color, power, big in lights:
        lamp = bpy.data.objects.new("light", bpy.data.lights.new("light", 'AREA'))
        lamp.data.energy = power
        lamp.data.color = color
        lamp.data.size = big
        lamp.location = where
        lamp.rotation_euler = (-Vector(where)).to_track_quat('-Z', 'Y').to_euler()
        scene.collection.objects.link(lamp)
    world = scene.world or bpy.data.worlds.new("world")
    scene.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (*air, 1.0)
    P.setup_cycles(samples)
    scene.cycles.use_denoising = True
    scene.render.film_transparent = True
    scene.render.resolution_x = scene.render.resolution_y = SIZE
    scene.render.resolution_percentage = 100
    scene.view_settings.view_transform = 'Raw'
    scene.render.image_settings.file_format = 'OPEN_EXR'
    scene.render.image_settings.color_mode = 'RGBA'
    path = os.path.join(tempfile.mkdtemp(), "shot.exr")
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    image = bpy.data.images.load(path)
    pixels = np.empty(SIZE * SIZE * 4, dtype=np.float32)
    image.pixels.foreach_get(pixels)
    bpy.data.images.remove(image)
    os.remove(path)
    return pixels.reshape(SIZE, SIZE, 4)[::-1].copy()


# --- The pictures -----------------------------------------------------------------------------------

# Lights the pictures share: one strong and warm from the upper left, a cold one behind.
LAMP = ((-2.6, -3.0, 3.0), (1.0, 0.84, 0.66), 330.0, 2.0)
MOON = ((3.0, 2.6, 2.2), (0.42, 0.56, 1.0), 420.0, 1.5)


@picture("fire_wave")
def fire_wave():
    """A cone of flame bursting out of the lower left corner."""
    c = Canvas(12)
    c.backdrop((0.005, 0.003, 0.004), (0.15, 0.030, 0.010), (0.1, 0.1), 1.5)
    root = np.array((-1.12, -1.12))
    # From the back of the cone to its heart: (angle, bend, how long, how wide, how hot).
    tongues = [(80, 10, 1.80, 0.40, 0.42), (10, -10, 1.80, 0.40, 0.42), (68, 12, 2.15, 0.46, 0.56), (22, -12, 2.15, 0.46, 0.56),
               (57, 9, 2.45, 0.52, 0.72), (33, -9, 2.45, 0.52, 0.72), (45, 3, 2.75, 0.62, 0.95)]
    for angle, bend, long, wide, heat in tongues:
        points = [root]
        for i in range(1, 5):
            way = math.radians(angle + bend * math.sin(math.pi * i / 4.0) - bend * 0.8 * (i / 4.0) ** 2)
            points.append(root + np.array((math.cos(way), math.sin(way))) * long * i / 4.0)
        c.flame(points, wide, heat=heat, ragged=0.95, root=0.55, streaks=(1.5, 0.55))
    c.light((-1.0, -1.0), 0.5, (1.2, 0.55, 0.15))
    c.sparks(26, (-0.2, -0.2), 90, 45, reach=1.35, size=0.013)
    return c.finish(bloom=0.4)


@picture("frost_nova")
def frost_nova():
    """Ice bursting out to every side."""
    c = Canvas(23)
    c.backdrop((0.002, 0.005, 0.012), (0.012, 0.06, 0.13), (0.0, 0.0), 1.15)
    shapes = bring("fx/kit.gltf", "ice_a", "ice_b", "ice_c")
    dress(ice("ice"), *shapes)
    spikes = []
    count = 13
    for i in range(count):
        long = 0.98 if i % 2 == 0 else 0.66
        long *= 0.9 + 0.18 * c.rng.random()
        angle = 360.0 * i / count + (c.rng.random() - 0.5) * 9.0
        spike = copy(shapes[i % 3])
        # Lying in the picture's plane and leaning a little out of it.
        spike.matrix_world = (Euler((0.0, math.radians(angle), 0.0)).to_matrix().to_4x4() @ Euler((math.radians(16.0 + 10.0 * (i % 2)), 0.0, 0.0)).to_matrix().to_4x4()
                              @ Matrix.Translation((0.0, 0.0, 0.10)) @ Matrix.Diagonal((long * 0.58, long * 0.58, long, 1.0)))
        spikes.append(spike)
    c.ring((0.0, 0.0), 0.90, 0.32, FROST, heat=0.42)
    c.lay(shoot(spikes, [((0.0, -1.2, 0.0), (0.5, 0.85, 1.0), 30.0, 0.5), ((-3.0, -2.5, 3.0), (0.75, 0.9, 1.0), 260.0, 2.0), ((3.0, 1.5, -2.0), (0.2, 0.4, 1.0), 200.0, 2.0)]))
    c.light((0.0, 0.0), 0.26, (0.6, 1.2, 1.6))
    c.star((0.0, 0.0), 0.8, (0.4, 0.8, 1.05), points=4, turn=0.4, thin=0.03)
    c.sparks(20, (0.0, 0.0), 360, 0, FROST, size=0.012, stretch=2.0, reach=1.15)
    return c.finish(bloom=0.35)


@picture("meteor_rain")
def meteor_rain():
    """A burning stone coming down, two more behind it."""
    c = Canvas(37)
    c.backdrop((0.006, 0.004, 0.006), (0.13, 0.028, 0.014), (0.3, 0.3), 1.4)
    stone, second = bring("fx/kit.gltf", "rock_a", "rock_b")
    dress(molten("molten", scale=3.4, strength=7.0, wide=0.07), stone, second)
    way = math.radians(52.0)

    def tail(at, long, wide, heat):
        for bend, w, h in ((0.30, 0.62, 0.62), (-0.28, 0.6, 0.62), (0.0, 1.0, 1.0)):
            points = [(at[0] + math.cos(way + bend * t * 0.8) * long * t, at[1] + math.sin(way + bend * t * 0.8) * long * t) for t in (0.0, 0.3, 0.65, 1.0)]
            c.flame(points, wide * w, heat=heat * h, ragged=1.2, root=0.1, streaks=(2.4, 0.8))

    tail((0.62, -0.18), 0.95, 0.17, 0.6)
    tail((-0.72, 0.46), 0.8, 0.13, 0.5)
    small = [put(copy(second), (0.66, 0.5, -0.24), (30, 20, 70), 0.34), put(copy(second), (-0.76, 0.6, 0.46), (80, 10, 10), 0.26)]
    c.lay(shoot(small, [((-2.0, -2.0, -2.5), (1.0, 0.42, 0.12), 330.0, 1.5)]))
    tail((-0.24, -0.34), 1.9, 0.56, 0.95)
    big = put(stone, (-0.30, 0.0, -0.40), (25, 35, 10), 1.18)
    c.lay(rim(shoot([big], [((-2.4, -2.6, -1.0), (1.0, 0.45, 0.16), 210.0, 1.2), ((2.2, 1.2, 2.5), (1.0, 0.5, 0.15), 900.0, 1.0), ((-3.0, -2.0, 2.5), (0.35, 0.42, 0.75), 90.0, 2.0)]),
              (2.4, 0.75, 0.12), 5.0, (-0.6, -0.8)))
    c.sparks(26, (-0.3, -0.35), 130, 52, reach=1.6, size=0.013)
    return c.finish(bloom=0.4)


@picture("piercing_arrow")
def piercing_arrow():
    """A gilded arrow flying up to the right, the air coiling round it."""
    c = Canvas(41)
    c.backdrop((0.006, 0.005, 0.007), (0.10, 0.055, 0.02), (0.35, 0.35), 1.2)
    arrow = bring("hero/bow.gltf", "Arrow")
    gold = surface("gold", (1.0, 0.60, 0.18), 0.22, 1.0)
    vane = surface("feather", (0.30, 0.035, 0.03), 0.7)
    for slot in arrow.material_slots:
        slot.material = vane if slot.material and slot.material.name.startswith("feather") else gold
    # The model points along +y: stood up along z, then leaned over to the upper right.
    arrow.matrix_world = (Matrix.Rotation(math.radians(45.0), 4, 'Y') @ Matrix.Translation((0.0, 0.0, -1.12)) @ Matrix.Rotation(math.radians(90.0), 4, 'X')
                          @ Matrix.Rotation(math.radians(20.0), 4, 'Y') @ Matrix.Diagonal((6.2, 2.25, 6.2, 1.0)))
    c.flame([(0.45, 0.45), (0.0, 0.0), (-0.6, -0.6), (-1.2, -1.2)], 0.26, GOLD, ragged=0.9, heat=0.40, root=0.05)
    turns = ((-0.44, 0.46, 0.5), (0.02, 0.34, 0.68), (0.36, 0.22, 0.85))
    # The far half of each coil goes behind the arrow, the near one before it.
    for place, big, heat in turns:
        c.ring((place, place), big, big * 0.5, GOLD, squash=0.36, heat=heat, turn=-45.0, broken=0.7)
    c.lay(rim(shoot([arrow], [((-2.5, -2.0, 3.0), (1.0, 0.85, 0.6), 700.0, 2.5), ((3.0, -1.0, -2.0), (1.0, 0.55, 0.2), 300.0, 1.5), ((0.0, 2.5, 2.0), (0.6, 0.7, 1.0), 160.0, 1.5)],
                    air=(0.16, 0.13, 0.10)), (1.4, 0.95, 0.4), 3.0, (-0.7, 0.7)))
    c.star((0.80, 0.80), 0.34, (1.5, 1.1, 0.5), points=4, turn=0.25, thin=0.045)
    c.sparks(20, (0.5, 0.5), 70, 225, GOLD, reach=1.4, size=0.011)
    return c.finish(bloom=0.4)


@picture("soul_chain")
def soul_chain():
    """The hero off the ground, arms spread, chains bursting out of him to every side."""
    c = Canvas(53)
    c.backdrop((0.001, 0.005, 0.006), (0.012, 0.10, 0.095), (0.0, 0.1), 1.0)
    c.ring((0.0, 0.05), 0.80, 0.4, SPIRIT, heat=0.45, broken=0.8)
    hook = bring("fx/kit.gltf", "hook")
    iron = surface("chain", (0.10, 0.16, 0.16), 0.35, 0.9, rim=(0.10, 0.9, 0.8), strength=1.6)
    dress(iron, hook)
    behind, before = [], []
    ends = [((-0.9, 0.2, 0.95), 0.10), ((0.95, 0.3, 0.80), 0.10), ((1.0, -0.5, -0.25), 0.15), ((-1.0, -0.4, -0.15), 0.14), ((-0.55, -0.9, -0.95), 0.18), ((0.62, -0.8, -1.0), 0.18)]
    for i, (end, big) in enumerate(ends):
        middle = (end[0] * 0.5 + 0.10 * (-1) ** i, end[1] * 0.4, end[2] * 0.5 + 0.12)
        parts = chain([(0.0, 0.15, 0.1), middle, (end[0] * 0.86, end[1], end[2] * 0.86)], big * 0.8, iron, copy(hook), big * 2.4, 1.5)
        (behind if i < 2 else before).extend(parts)
    lights = [((-2.0, -3.0, 2.5), (0.7, 1.0, 0.95), 260.0, 2.0), ((0.0, 1.4, 0.2), (0.2, 1.0, 0.9), 160.0, 0.6)]
    c.lay(shoot(behind, lights))
    c.light((0.0, 0.12), 0.62, (0.22, 1.05, 0.96))
    man = put(hero("Soul_Rise", 0.5, holds=""), (0.0, 0.0, -1.62), (0, 0, 0), 1.02)
    open_hands(man, 0.8)
    # The clip turns this hand over for the sword it holds; empty, it's held like the other one.
    man.pose.bones["hand_r"].rotation_quaternion = [way * turn for way, turn in zip((1.0, 1.0, -1.0, -1.0), man.pose.bones["hand_l"].rotation_quaternion)]
    c.lay(rim(shoot([man], [((-1.6, 2.4, 1.6), (0.2, 1.0, 0.9), 900.0, 1.2), ((1.6, 2.4, 1.6), (0.2, 1.0, 0.9), 900.0, 1.2)], air=(0.001, 0.004, 0.004)), (0.3, 1.7, 1.5), 4.0))
    c.lay(rim(shoot(before, lights), (0.1, 0.7, 0.62), 3.0))
    c.sparks(20, (0.0, 0.1), 360, 0, SPIRIT, reach=1.1, size=0.012, stretch=3.0)
    return c.finish(bloom=0.4)


@picture("shadow_dash")
def shadow_dash():
    """The hero shooting ahead, a shadow himself, his shades still behind him."""
    c = Canvas(61)
    c.backdrop((0.004, 0.002, 0.010), (0.050, 0.020, 0.13), (-0.4, 0.0), 1.3)
    man = put(hero("Dash", 0.5), (0.18, 0.0, -1.10), (0, 0, 78), 1.22)
    open_hands(man, 0.7, "l")
    shot = shoot([man], [((-2.6, 2.4, 1.2), (0.5, 0.22, 1.0), 1500.0, 1.4), ((2.4, 2.2, 2.0), (0.75, 0.62, 1.0), 420.0, 1.0), ((-1.0, -3.0, 1.5), (0.45, 0.35, 1.0), 40.0, 2.0)],
                 air=(0.004, 0.003, 0.008))
    for height, wide, heat in ((0.55, 0.10, 0.5), (0.30, 0.20, 0.62), (0.02, 0.24, 0.7), (-0.32, 0.20, 0.6), (-0.66, 0.14, 0.5)):
        c.flame([(0.25, height), (-0.3, height + 0.03), (-0.8, height - 0.03), (-1.25, height + 0.04)], wide, SHADOW, ragged=1.2, heat=heat, root=0.2, streaks=(2.0, 0.6))
    c.light((0.30, 0.05), 0.75, (0.16, 0.06, 0.42))
    for i, back in enumerate((-0.86, -0.56, -0.28)):
        c.lay(ghost(shift(shot, back, 0.0), SHADOW, 0.60 + 0.14 * i, 0.70 + 0.25 * i, 0.50))
    c.lay(rim(shot, (1.0, 0.62, 2.4), 4.0, (-0.7, 0.6)))
    return c.finish(bloom=0.4)


@picture("earthquake_leap")
def earthquake_leap():
    """The hero's boot coming down: the ground bursts under it."""
    c = Canvas(67)
    c.backdrop((0.006, 0.005, 0.004), (0.17, 0.085, 0.028), (0.0, -0.35), 1.2)
    slabs = bring("fx/kit.gltf", "slab_a", "slab_b", "slab_c")
    dress(surface("ground", (0.095, 0.066, 0.046), 0.9, bumps=0.7), *slabs)
    behind, before = [], []
    for i in range(13):
        angle = 2.0 * math.pi * i / 13 + 0.1
        out = 0.66 + 0.14 * c.rng.random()
        slab = copy(slabs[i % 3])
        big = 0.40 + 0.18 * c.rng.random()
        slab.matrix_world = (Matrix.Translation((math.cos(angle) * out * 0.95, math.sin(angle) * out * 0.8 + 0.1, -0.76 + 0.10 * math.sin(angle)))
                             @ Matrix.Rotation(angle, 4, 'Z') @ Matrix.Rotation(math.radians(-38.0 - 26.0 * c.rng.random()), 4, 'Y') @ Matrix.Scale(big, 4))
        (behind if math.sin(angle) > -0.1 else before).append(slab)
    for i in range(9):
        # What it throws up.
        slab = copy(slabs[i % 3])
        side = -1.0 if i % 2 else 1.0
        put(slab, (side * (0.42 + 0.42 * c.rng.random()), 0.1, -0.30 + 0.75 * c.rng.random()), tuple(360.0 * c.rng.random(3)), 0.07 + 0.10 * c.rng.random())
        behind.append(slab)
    lights = [((-2.6, -3.0, 2.6), (1.0, 0.82, 0.6), 300.0, 1.6), ((0.0, 0.1, -0.70), (1.0, 0.5, 0.15), 90.0, 0.4)]
    for x, tall, heat in ((-0.95, 0.75, 0.5), (0.95, 0.8, 0.5), (-0.6, 1.0, 0.62), (0.62, 0.95, 0.62)):
        c.flame([(x * 0.4, -0.85), (x * 0.8, -0.5), (x * 1.1, -0.15), (x * 1.25, tall - 0.6)], 0.42, DUST, ragged=1.3, heat=heat, root=0.3, solid=0.7, streaks=(1.6, 0.7))
    c.light((0.0, -0.66), 0.80, (1.15, 0.46, 0.10), 1.5)
    c.lay(shoot(behind, lights))
    c.ring((0.0, -0.74), 0.95, 0.30, FIRE, squash=0.26, heat=0.75, broken=0.6)
    c.cracks((0.0, -0.76), 13, 1.4, 0.040, FIRE, squash=0.30, heat=1.0)
    boots = bring("items/boots.gltf")
    shell = bmesh.new()
    shell.from_mesh(boots.data)
    bmesh.ops.delete(shell, geom=[vertex for vertex in shell.verts if vertex.co.x > 0.0], context='VERTS')
    low, high = (np.asarray(edge([v.co[k] for v in shell.verts] for k in range(3))) for edge in (lambda sides: [min(side) for side in sides], lambda sides: [max(side) for side in sides]))
    shell.to_mesh(boots.data)
    shell.free()
    dress(surface("boot", (0.007, 0.005, 0.004), 0.55), boots)
    put(boots, (-0.02, 0.0, -0.72), (0, -8, 66), 1.72 / (high[2] - low[2]), ((low[0] + high[0]) / 2.0, (low[1] + high[1]) / 2.0, low[2]))
    c.lay(rim(shoot([boots], [((-2.4, 2.4, 1.2), (1.0, 0.58, 0.24), 420.0, 1.4), ((2.6, 2.2, 0.6), (1.0, 0.62, 0.30), 420.0, 1.4), ((0.2, -1.2, -1.6), (1.0, 0.40, 0.09), 70.0, 0.6)],
                              air=(0.004, 0.003, 0.002)), (1.9, 0.90, 0.28), 4.0))
    c.star((0.05, -0.74), 0.70, (1.9, 0.85, 0.22), points=3, turn=0.0, thin=0.08)
    c.lay(shoot(before, lights))
    c.sparks(22, (0.0, -0.7), 170, 90, reach=1.5, size=0.016, heat=1.0)
    return c.finish(bloom=0.38)


@picture("war_cry")
def war_cry():
    """The hero roaring, his sword alight, the roar rolling out of him."""
    c = Canvas(71)
    c.backdrop((0.008, 0.002, 0.002), (0.20, 0.014, 0.009), (0.0, 0.3), 1.25)
    for radius, heat in ((0.62, 0.66), (0.92, 0.52), (1.22, 0.38)):
        c.ring((0.02, 0.36), radius, 0.24, CRIMSON, heat=heat, broken=0.6)
    man = put(hero("Roar", 0.4), (0.02, 0.0, -2.28), (-9, 0, 8), 1.72)
    shot = shoot([man], [((-2.2, 2.2, 1.8), (1.0, 0.20, 0.09), 1300.0, 1.4), ((2.6, 2.2, 2.0), (1.0, 0.16, 0.08), 1300.0, 1.4)], air=(0.004, 0.001, 0.001))
    c.lay(rim(shot, (2.0, 0.24, 0.10), 4.0))
    held = next(obj for obj in man.children_recursive if obj.name.startswith("Sword"))
    grip, tip = (seen(held.matrix_world @ Vector((0.0, 0.0, z))) for z in (0.12, 0.92))
    way = np.array(tip) - np.array(grip)
    for lift, wide, heat in ((0.30, 0.20, 0.75), (0.14, 0.15, 1.0)):
        c.flame([grip, np.array(grip) + way * 0.45 + (0.0, lift * 0.5), np.array(tip) + (0.0, lift), np.array(tip) + way * 0.25 + (0.05, lift * 2.2)], wide, FIRE, ragged=1.2, heat=heat, root=0.08)
    c.sparks(20, (-0.6, 0.4), 120, 90, reach=1.0, size=0.012)
    return c.finish(bloom=0.4)


def heart():
    """A human heart, the great vessels cut short, 1 across and in the middle of everything (from the bodies in
    art/sources/bodyparts3d, see bones.py)."""
    import bones
    names = {"Wall of ventricle", "Wall of left atrium", "Wall of right atrium", "Pulmonary trunk", "Arch of aorta", "Ascending aorta", "Superior vena cava"}
    vessels = re.compile("(coronary|interventricular|circumflex)")
    flesh, veins = [], []
    with zipfile.ZipFile(bones.SCAN) as archive:
        for name, path in bones.scans(archive):
            if name in names or vessels.search(name) and "lateral" not in name and "medial" not in name and "foramen" not in name and "humeral" not in name and "scapular" not in name:
                (flesh if name in names else veins).append(bones.scan(archive, path, name))
    middle = Vector((0.026, -0.128, 1.238))
    for obj in flesh + veins:
        obj.data.transform(Matrix.Scale(1.0 / 0.118, 4) @ Matrix.Translation(-middle))
        for polygon in obj.data.polygons:
            polygon.use_smooth = True
    return flesh, veins


@picture("blood_bond")
def blood_bond():
    """A heart that blood streams into, thread by thread."""
    c = Canvas(97)
    c.backdrop((0.003, 0.001, 0.001), (0.030, 0.002, 0.003), (-0.2, -0.2), 1.1)
    c.light((-0.20, -0.18), 0.78, (0.30, 0.010, 0.008), 1.6)
    flesh, veins = heart()
    dress(surface("flesh", (0.15, 0.006, 0.006), 0.24), *flesh)
    dress(surface("vein", (0.35, 0.012, 0.010), 0.3, glow=(1.0, 0.07, 0.03), strength=1.4), *veins)
    for obj in flesh + veins:
        put(obj, (-0.22, 0.0, -0.24), (0, 6, -14), 1.18)
    threads = []
    for i in range(13):
        share = i / 12.0
        far = np.array((0.05 + 1.55 * share ** 0.8, 1.40 - 1.35 * share ** 1.6))
        end = np.array((-0.16 + 0.20 * share, 0.36 - 0.24 * share))
        across = np.array((far[1] - end[1], end[0] - far[0])) * (c.rng.random() - 0.5) * 0.55
        threads.append([end, end + (far - end) * 0.30 + across, end + (far - end) * 0.68 - across * 0.8, far])
    for thread in threads[::2]:
        c.flame(thread, 0.075, CRIMSON, ragged=0.25, heat=0.62, root=0.02, streaks=(3.0, 0.5))
    c.lay(rim(shoot(flesh + veins, [((-2.4, -2.8, 2.8), (1.0, 0.82, 0.74), 260.0, 1.0), ((2.6, 2.2, 2.2), (1.0, 0.14, 0.08), 900.0, 1.2)], air=(0.006, 0.001, 0.001)), (1.9, 0.18, 0.09), 4.0))
    for thread in threads[1::2]:
        c.flame(thread, 0.085, CRIMSON, ragged=0.25, heat=0.92, root=0.02, streaks=(3.0, 0.5))
    c.light((-0.04, 0.26), 0.26, (1.5, 0.22, 0.10))
    c.sparks(16, (0.5, 0.7), 60, 45, CRIMSON, reach=0.9, size=0.012, stretch=2.5)
    return c.finish(bloom=0.28)


@picture("heavens_wrath")
def heavens_wrath():
    """Lightning striking the ground out of a torn sky."""
    c = Canvas(83)
    c.backdrop((0.006, 0.005, 0.012), (0.10, 0.075, 0.12), (0.0, 0.75), 1.1, clouds=1.0)
    c.shade((0.0, -0.1), 0.9, 0.35)
    ground = smooth(-0.60, -0.66, c.y + 0.04 * look_up(c.noise(1.8, 2, 40), c.x * 0.5, c.x * 0 + 0.3))
    c.over(np.asarray((0.012, 0.009, 0.008), np.float32), ground)
    c.light((0.02, -0.66), 0.85, (0.42, 0.26, 0.08), 1.6)
    c.cracks((0.02, -0.72), 9, 1.0, 0.026, GOLD, squash=0.26, heat=0.9)
    c.bolt((-0.62, 1.1), (-0.32, -0.2), 0.012, GOLD, 0.24, 1, 0.6)
    c.bolt((0.70, 1.1), (0.52, -0.05), 0.012, GOLD, 0.24, 1, 0.6)
    c.bolt((0.16, 1.1), (0.02, -0.68), 0.052, GOLD, 0.26, 4, 1.0)
    c.ring((0.02, -0.70), 0.62, 0.30, GOLD, squash=0.27, heat=0.8, broken=0.5)
    c.star((0.02, -0.66), 0.75, (1.9, 1.35, 0.6), points=3, turn=0.0, thin=0.06)
    c.sparks(26, (0.02, -0.66), 170, 90, GOLD, reach=0.95, size=0.013)
    return c.finish(bloom=0.45)


@picture("lightning_spear")
def lightning_spear():
    """A spear standing in the ground where it was thrown, lightning leaping from it."""
    c = Canvas(127)
    c.backdrop((0.001, 0.002, 0.006), (0.006, 0.022, 0.062), (0.15, 0.35), 1.1, clouds=1.0)
    ground = smooth(-0.62, -0.68, c.y + 0.04 * look_up(c.noise(1.8, 2, 40), c.x * 0.5, c.x * 0 + 0.3))
    c.over(np.asarray((0.006, 0.008, 0.012), np.float32), ground)
    c.light((-0.14, -0.66), 0.60, (0.05, 0.20, 0.52), 1.8)
    c.cracks((-0.14, -0.72), 9, 0.95, 0.020, FROST, squash=0.26, heat=0.9)
    c.ring((-0.14, -0.70), 0.72, 0.30, FROST, squash=0.27, heat=0.6, broken=0.55)
    for start, end, wide, turns in (((0.17, -0.07), (-1.02, 0.50), 0.016, 3), ((0.26, 0.14), (1.04, -0.12), 0.015, 3), ((0.04, -0.34), (-0.94, -0.40), 0.010, 2), ((0.06, -0.30), (0.90, -0.58), 0.012, 2)):
        c.bolt(start, end, wide, FROST, 0.26, turns, 0.8)
    # Leaning back the way it came, its point in the ground.
    spear = put(weapon("spear"), (-0.16, 0.0, -0.80), (0, 204, 0), (2.7, 2.7, 1.62), (0.0, 0.0, 1.26))
    shot = shoot([spear], [((-2.4, -2.8, 2.6), (0.75, 0.88, 1.0), 420.0, 1.4), ((2.6, 1.6, 0.6), (0.25, 0.6, 1.0), 900.0, 1.2), ((-2.4, 1.8, -0.4), (0.25, 0.6, 1.0), 700.0, 1.2)], air=(0.06, 0.09, 0.14))
    shot = shot * smooth(-0.72, -0.66, c.y)[..., None]
    c.lay(rim(shot, (0.5, 1.2, 2.0), 3.5))
    c.bolt((0.30, 0.95), (-0.10, -0.52), 0.011, FROST, 0.12, 2, 0.9)
    c.star((-0.14, -0.68), 0.38, (0.35, 0.75, 1.1), points=3, turn=0.0, thin=0.045)
    c.sparks(26, (-0.12, -0.62), 170, 90, FROST, reach=0.95, size=0.012)
    return c.finish(bloom=0.42)


@picture("ancestor_spirits")
def ancestor_spirits():
    """Warriors long dead standing up out of the mist, their weapons ready."""
    c = Canvas(131)
    c.backdrop((0.001, 0.003, 0.010), (0.016, 0.035, 0.12), (0.0, 0.1), 1.2)
    c.light((0.0, -0.1), 0.95, (0.012, 0.030, 0.12))
    light = [((-2.2, 2.2, 1.8), (0.6, 0.75, 1.0), 900.0, 1.4), ((2.2, 2.2, 1.8), (0.6, 0.75, 1.0), 900.0, 1.4), ((0.0, -3.0, 2.0), (0.6, 0.75, 1.0), 110.0, 2.0)]
    crowd = (("Axe_Idle", "axes", 0.80, 1.0, -24, 0.62, 0.05), ("Spear_Idle", "spear", -0.74, 1.0, 26, 0.62, 0.05), ("Idle", "sword", 0.02, 0.0, 8, 1.0, 0.09))
    for clip, holds, x, back, turn, heat, fill in crowd:
        man = put(hero(clip, 0.3, holds=holds), (x, back, -1.06), (0, 0, turn), 1.04)
        shot = shoot([man], light, air=(0.02, 0.03, 0.06))
        # Their feet are lost in the mist they rise from; the one in front hides those behind him.
        mist = smooth(-0.98, -0.40, c.y)
        c.over(np.asarray((0.002, 0.005, 0.018), np.float32), shot[..., 3] * mist * 0.97)
        c.lay(ghost(shot, ANCESTORS, heat, 1.0, fill) * mist[..., None])
        # Held before the dark of their bodies, their hands would be lost without a light of their own on the knuckles.
        for part in man.children_recursive:
            part.is_holdout = part != hands(man)
        fists = shoot([man], [((-1.6, -2.0, 2.6), (1.0, 1.0, 1.0), 1500.0, 0.7), ((2.4, -1.2, 1.0), (1.0, 1.0, 1.0), 500.0, 0.7)], air=(0.0, 0.0, 0.0))
        shine = np.clip(fists[..., :3].mean(axis=-1) * 1.6, 0.0, 1.0) * heat
        c.add(ramp(ANCESTORS, 0.10 * fists[..., 3] * heat + 0.62 * shine) * fists[..., 3:])
        for obj in list(bpy.data.objects):
            bpy.data.objects.remove(obj, do_unlink=True)
    for x, wide, heat in ((-0.72, 0.30, 0.42), (0.0, 0.36, 0.50), (0.72, 0.30, 0.42)):
        c.flame([(x, -1.05), (x + 0.10, -0.80), (x - 0.12, -0.52), (x + 0.06, -0.15)], wide, ANCESTORS, ragged=1.1, heat=heat, root=0.25, solid=0.7, streaks=(1.5, 0.6))
    c.sparks(22, (0.0, -0.6), 120, 90, ANCESTORS, reach=1.2, size=0.011, stretch=3.0)
    return c.finish(bloom=0.35)


def aim(obj, at, ahead, up, size=1.0):
    """Moves obj so that its +z points along ahead and its +y as near to up as that allows."""
    z = Vector(ahead).normalized()
    x = Vector(up).cross(z).normalized()
    y = z.cross(x)
    obj.matrix_world = Matrix.Translation(at) @ Matrix((x, y, z)).transposed().to_4x4() @ Matrix.Scale(size, 4)
    return obj


@picture("wake_the_giant")
def wake_the_giant():
    """The hero, small and dark, his sword raised, and behind him the ghost of a giant raising its own."""
    c = Canvas(211)
    c.backdrop((0.007, 0.004, 0.003), (0.13, 0.060, 0.018), (0.1, 0.25), 1.2, clouds=0.9)
    lamps = [((-2.4, 2.2, 2.2), (1.0, 0.75, 0.42), 1000.0, 1.4), ((2.4, 2.2, 1.6), (1.0, 0.75, 0.42), 1000.0, 1.4), ((-1.0, -3.0, 2.4), (1.0, 0.8, 0.5), 130.0, 2.0)]
    giant = put(hero("Cast_Raise", 0.42), (0.16, 0.3, -1.62), (0, 0, 14), 0.98)
    shot = shoot([giant], lamps, air=(0.05, 0.035, 0.02))
    for obj in list(bpy.data.objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    c.light((0.05, 0.30), 0.85, (0.20, 0.09, 0.022), 1.7)
    mist = smooth(-0.95, -0.35, c.y)
    c.over(np.asarray((0.030, 0.013, 0.004), np.float32), shot[..., 3] * mist * 0.85)
    c.lay(ghost(shot, GOLD, 1.0, 1.0, 0.16) * mist[..., None])
    ground = smooth(-0.70, -0.78, c.y + 0.05 * look_up(c.noise(1.8, 2, 40), c.x * 0.5, c.x * 0 + 0.3))
    c.over(np.asarray((0.012, 0.008, 0.005), np.float32), ground)
    c.cracks((-0.30, -0.84), 9, 1.2, 0.022, GOLD, squash=0.24, heat=0.8)
    c.light((-0.30, -0.76), 0.60, (0.60, 0.30, 0.07))
    man = put(hero("Cast_Raise", 0.42), (-0.46, 0.0, -0.92), (0, 0, 14), 0.40)
    c.lay(rim(shoot([man], [((-2.2, 2.4, 2.0), (1.0, 0.62, 0.24), 1300.0, 1.4), ((2.2, 2.4, 2.0), (1.0, 0.62, 0.24), 1300.0, 1.4)], air=(0.004, 0.002, 0.001)), (2.4, 1.3, 0.4), 3.0))
    c.sparks(24, (0.0, -0.6), 130, 90, GOLD, reach=1.4, size=0.011)
    return c.finish(bloom=0.42)


@picture("lindworm")
def lindworm():
    """A serpent of molten rock coming down with its jaws open, its body winding up out of the fire behind it."""
    c = Canvas(223)
    c.backdrop((0.008, 0.004, 0.004), (0.19, 0.042, 0.014), (0.35, -0.1), 1.3)
    c.flame([(0.55, -1.15), (0.75, -0.5), (0.55, 0.2), (0.75, 1.1)], 0.60, FIRE, ragged=1.1, heat=0.55, root=0.1, streaks=(1.5, 0.6))
    c.flame([(-0.5, -1.2), (-0.7, -0.7), (-0.5, -0.2), (-0.75, 0.4)], 0.42, FIRE, ragged=1.1, heat=0.45, root=0.1, streaks=(1.5, 0.6))
    head, first, second = bring("fx/kit.gltf", "wyrm_head", "wyrm_a", "wyrm_b")
    crust = molten("crust", (0.022, 0.016, 0.013), scale=2.8, strength=2.6, wide=0.035)
    dress(crust, head, first, second)
    # What's molten in the kit (the blue of its vertices) burns here too.
    nodes, links = crust.node_tree.nodes, crust.node_tree.links
    shader = nodes["Principled BSDF"]
    color = nodes.new("ShaderNodeVertexColor")
    split = nodes.new("ShaderNodeSeparateColor")
    links.new(color.outputs["Color"], split.inputs["Color"])
    old = shader.inputs["Emission Strength"].links[0].from_socket
    burn = nodes.new("ShaderNodeMath")
    burn.operation = 'MULTIPLY_ADD'
    burn.inputs[1].default_value = 16.0
    links.new(split.outputs["Blue"], burn.inputs[0])
    links.new(old, burn.inputs[2])
    links.new(burn.outputs[0], shader.inputs["Emission Strength"])
    way = spline([(0.10, 0.75, 0.30), (0.52, 1.1, 0.72), (1.02, 1.5, 0.55), (1.12, 1.7, -0.10), (0.66, 1.6, -0.62), (0.40, 1.5, -1.50)], 200)
    far = np.concatenate([[0.0], np.cumsum(np.linalg.norm(np.diff(way, axis=0), axis=1))])
    parts = []
    heart = Vector((0.45, 1.3, -0.1))
    for i in range(12):
        along = 0.12 + i * 0.29
        if along + 0.05 > far[-1]:
            break
        size = 0.44 - 0.010 * i
        here = Vector([np.interp(along, far, way[:, k]) for k in range(3)])
        before = Vector([np.interp(max(along - 0.05, 0.0), far, way[:, k]) for k in range(3)])
        after = Vector([np.interp(along + 0.05, far, way[:, k]) for k in range(3)])
        parts.append(aim(copy(first if i % 2 else second), here, before - after, here - heart, size))
    parts.append(aim(head, (-0.02, 0.45, 0.16), (-0.62, -0.62, -0.36), (-0.15, -0.30, 1.0), 0.66))
    shot = shoot(parts, [((-2.6, -2.6, 2.6), (1.0, 0.62, 0.36), 520.0, 1.2), ((2.6, 1.6, 2.4), (1.0, 0.42, 0.12), 900.0, 1.2), ((-1.4, -2.4, -2.4), (1.0, 0.36, 0.08), 160.0, 1.0)], air=(0.05, 0.03, 0.025))
    c.shade((-0.15, 0.0), 0.8, 0.55)
    c.lay(rim(shot, (2.0, 0.62, 0.12), 3.5))
    mouth = (-0.42, -0.22)
    c.flame([(mouth[0] + 0.10, mouth[1] + 0.10), (-0.62, -0.46), (-0.80, -0.78), (-1.05, -1.10)], 0.26, FIRE, ragged=1.2, heat=0.95, root=0.35, streaks=(2.0, 0.7))
    c.light(mouth, 0.42, (0.85, 0.30, 0.06))
    c.sparks(30, mouth, 120, 235, reach=1.0, size=0.013)
    c.sparks(18, (0.4, -0.4), 160, 90, reach=1.3, size=0.011)
    return c.finish(bloom=0.42)


@picture("stolen_time")
def stolen_time():
    """An hourglass whose sand hangs in the air where it was, the world round it gray."""
    c = Canvas(227)
    c.backdrop((0.004, 0.005, 0.007), (0.050, 0.066, 0.088), (0.0, 0.0), 1.1, clouds=0.9)
    c.ring((0.0, 0.0), 0.86, 0.16, FROST, heat=0.50, broken=0.55)
    for i in range(24):
        a = math.tau * i / 24
        near, wide = (0.90, 0.010) if i % 6 else (0.84, 0.018)
        for t in np.linspace(near, 0.97, 5):
            c.light((math.cos(a) * t, math.sin(a) * t), wide * 1.8, (0.26, 0.42, 0.58))
    brass = surface("brass", (0.30, 0.17, 0.055), 0.34, 0.95, bumps=0.25)
    sand = surface("sand", (0.62, 0.36, 0.12), 0.9, bumps=0.8, glow=(1.0, 0.50, 0.13), strength=0.55)
    glass = surface("glass", (0.03, 0.035, 0.04), 0.05, rim=(0.62, 0.85, 1.0), strength=0.50, rim_power=0.16)
    glass.node_tree.nodes["Principled BSDF"].inputs["Alpha"].default_value = 0.10

    def bulb(z):
        return 0.050 + 0.335 * math.sin(math.pi * min(abs(z) / 0.60, 1.0) ** 0.85 * 0.86) ** 0.8 if z else 0.050

    heights = np.linspace(-0.60, 0.60, 61)
    parts = [lathe([(bulb(z), z) for z in heights], glass, 72)]
    below = [(bulb(z) * 0.93, z) for z in np.linspace(-0.585, -0.36, 14)]
    parts.append(lathe([(0.0, -0.585)] + below + [(0.16, -0.27), (0.0, -0.20)], sand, 56))
    above = [(bulb(z) * 0.93, z) for z in np.linspace(0.075, 0.33, 16)]
    parts.append(lathe([(0.0, 0.06)] + above + [(0.14, 0.27), (0.0, 0.245)], sand, 56))
    for side in (-1, 1):
        parts.append(lathe([(0.0, side * 0.60), (0.40, side * 0.60), (0.43, side * 0.625), (0.43, side * 0.665), (0.37, side * 0.69), (0.33, side * 0.735), (0.0, side * 0.745)], brass, 64))
    for k in range(3):
        a = math.tau * k / 3 + 0.55
        pole = lathe([(0.024, -0.60), (0.034, -0.44), (0.022, -0.30), (0.030, 0.0), (0.022, 0.30), (0.034, 0.44), (0.024, 0.60)], brass, 20)
        pole.data.transform(Matrix.Translation((math.cos(a) * 0.385, math.sin(a) * 0.385, 0.0)))
        parts.append(pole)
    grain = surface("grain", (0.8, 0.5, 0.2), 0.9, glow=(1.0, 0.58, 0.20), strength=2.2)
    for i in range(46):
        bmesh_ = bmesh.new()
        bmesh.ops.create_icosphere(bmesh_, subdivisions=1, radius=0.009 + 0.008 * c.rng.random())
        data = bpy.data.meshes.new("grain")
        bmesh_.to_mesh(data)
        bmesh_.free()
        data.materials.append(grain)
        obj = bpy.data.objects.new("grain", data)
        bpy.context.scene.collection.objects.link(obj)
        z = -0.03 - 0.17 * i / 46 - 0.02 * c.rng.random()
        spread = 0.012 + 0.09 * (abs(z) / 0.2) ** 2
        obj.location = ((c.rng.random() - 0.5) * 2 * spread, (c.rng.random() - 0.5) * 2 * spread, z)
        obj.data.transform(Matrix.Translation(obj.location))
        obj.location = (0.0, 0.0, 0.0)
        parts.append(obj)
    tilt = Matrix.Rotation(math.radians(14.0), 4, 'Y') @ Matrix.Rotation(math.radians(12.0), 4, 'X') @ Matrix.Scale(1.02, 4)
    for part in parts:
        part.matrix_world = tilt
    c.shade((0.0, 0.0), 0.62, 0.5)
    c.light((0.0, 0.0), 0.55, (0.10, 0.052, 0.018), 1.6)
    c.lay(rim(shoot(parts, [((-2.2, -2.8, 2.6), (1.0, 0.86, 0.68), 460.0, 1.0), ((2.8, 1.8, 0.8), (0.45, 0.75, 1.0), 900.0, 1.4), ((-2.6, 1.6, -0.6), (0.45, 0.75, 1.0), 500.0, 1.2)],
                    air=(0.05, 0.055, 0.065)), (0.55, 0.95, 1.3), 3.0))
    c.star((0.04, 0.0), 0.34, (0.55, 0.85, 1.15), points=2, turn=0.24, thin=0.05)
    return c.finish(bloom=0.36)


@picture("living_lightning")
def living_lightning():
    """The hero turned into lightning, in the middle of a leap; behind him the places he has struck from."""
    c = Canvas(229)
    c.backdrop((0.001, 0.002, 0.007), (0.010, 0.034, 0.095), (0.0, 0.2), 1.2, clouds=1.0)
    lamps = [((-2.4, 2.2, 2.0), (0.6, 0.82, 1.0), 1100.0, 1.4), ((2.4, 2.2, 1.4), (0.6, 0.82, 1.0), 1100.0, 1.4), ((0.0, -3.0, 2.0), (0.7, 0.85, 1.0), 150.0, 2.0)]
    stops = (("Sword_1", 0.20, (-0.70, 0.9, -0.38), 60, 0.62, 0.50), ("Sword_2", 0.22, (0.78, 0.9, -0.30), -64, 0.62, 0.62))
    for clip, share, at, turn, size, heat in stops:
        shot = shoot([put(hero(clip, share), at, (0, 0, turn), size)], lamps, air=(0.03, 0.05, 0.08))
        c.lay(ghost(shot, FROST, heat, 0.9, 0.12))
        for obj in list(bpy.data.objects):
            bpy.data.objects.remove(obj, do_unlink=True)
    c.bolt((-0.56, 0.16), (0.62, 0.30), 0.020, FROST, 0.20, 3, 0.9)
    c.bolt((0.62, 0.22), (0.02, -0.18), 0.026, FROST, 0.20, 3, 1.0)
    man = put(hero("Sword_3", 0.24), (-0.04, 0.0, -1.02), (0, 0, 34), 1.10)
    shot = shoot([man], lamps, air=(0.05, 0.08, 0.13))
    c.light((0.0, -0.10), 0.80, (0.035, 0.13, 0.34), 1.7)
    c.over(np.asarray((0.010, 0.045, 0.14), np.float32), shot[..., 3])
    c.lay(ghost(shot, FROST, 1.05, 1.0, 0.24))
    for start, end, wide in (((-0.16, 0.34), (-0.98, 0.66), 0.012), ((0.20, -0.30), (0.98, -0.62), 0.013), ((-0.20, -0.40), (-0.92, -0.80), 0.012), ((0.12, 0.44), (0.34, 1.05), 0.012)):
        c.bolt(start, end, wide, FROST, 0.24, 2, 0.9)
    c.sparks(34, (0.0, -0.1), 360, 90, FROST, reach=1.0, size=0.011)
    return c.finish(bloom=0.45)


@picture("nightfall")
def nightfall():
    """The hero high in the air, nothing but a shadow before a violet moon, his shadows beside him and the dark pouring down
    from him."""
    c = Canvas(233)
    c.backdrop((0.003, 0.002, 0.008), (0.045, 0.018, 0.115), (0.0, 0.3), 1.2, clouds=1.0)
    away = np.hypot(c.x, c.y - 0.26)
    craters = look_up(c.noise(2.0, 2, 40), c.x * 0.7, c.y * 0.7)
    moon = smooth(0.66, 0.645, away)
    c.light((0.0, 0.26), 0.98, (0.12, 0.050, 0.32), 2.2)
    c.over(np.asarray((0.34, 0.20, 0.72), np.float32) * (0.45 + 0.9 * craters)[..., None] * (1.05 - 0.45 * (away / 0.66))[..., None], moon)
    for x, wide, heat in ((-0.52, 0.34, 0.30), (0.52, 0.34, 0.30), (-0.22, 0.34, 0.24), (0.22, 0.34, 0.24)):
        t, side = c.follow([(x * 0.35, 0.20), (x * 0.75, -0.25), (x * 1.1, -0.70), (x * 1.5, -1.25)])
        tear = look_up(c.noise(1.7, 2.0, 60), side * 2.4 + c.rng.random(), t * 0.7 + c.rng.random())
        body = np.clip(1.0 - np.abs(side) / (wide * (0.35 + 0.65 * t)) + (tear - 0.5) * 1.5, 0.0, 1.0)
        c.over(ramp(SHADOW, 0.30 * body * (1.0 - body) * 4.0 * heat * 3.0), np.clip(body * 2.4, 0.0, 0.97) * smooth(0.0, 0.08, t))
    lamps = [((-2.2, 2.6, 1.6), (0.62, 0.36, 1.0), 1500.0, 1.4), ((2.2, 2.6, 1.6), (0.62, 0.36, 1.0), 1500.0, 1.4)]
    shades = ((-0.62, -0.06, 0.62, 14), (0.62, -0.06, 0.62, -14))
    for x, z, size, turn in shades:
        shot = shoot([put(hero("Leap_Up", 0.55), (x, 0.6, z - 1.42 * size), (0, 0, turn), size)], lamps, air=(0.002, 0.001, 0.004))
        c.lay(rim(shot, (0.42, 0.20, 1.15), 3.0) * 0.94)
        for obj in list(bpy.data.objects):
            bpy.data.objects.remove(obj, do_unlink=True)
    man = put(hero("Leap_Up", 0.55), (0.0, 0.0, -1.16), (0, 0, 0), 0.86)
    c.lay(rim(shoot([man], lamps, air=(0.002, 0.001, 0.004)), (0.95, 0.58, 2.3), 4.0))
    c.sparks(26, (0.0, 0.0), 360, 90, SHADOW, reach=1.0, size=0.010)
    return c.finish(bloom=0.4)


@picture("skyfall")
def skyfall():
    """The hero where he has come down out of the sky, his sword in the ground, the fire of his fall still standing over
    him."""
    c = Canvas(89)
    c.backdrop((0.008, 0.004, 0.006), (0.17, 0.040, 0.016), (0.0, 0.2), 1.3)
    for lean, wide, heat in ((-0.42, 0.42, 0.44), (0.42, 0.42, 0.44), (0.0, 0.92, 0.70), (0.02, 0.46, 0.92)):
        c.flame([(0.0, -0.78), (lean * 0.45, -0.25), (lean * 0.95, 0.45), (lean * 1.25, 1.35)], wide, FIRE, ragged=1.0, heat=heat, root=0.10, streaks=(1.5, 0.5))
    ground = smooth(-0.66, -0.74, c.y + 0.05 * look_up(c.noise(1.8, 2, 40), c.x * 0.5, c.x * 0 + 0.3))
    c.over(np.asarray((0.014, 0.008, 0.006), np.float32), ground)
    c.ring((0.0, -0.78), 0.92, 0.26, FIRE, squash=0.24, heat=0.85, broken=0.5)
    c.cracks((0.0, -0.78), 11, 1.3, 0.030, FIRE, squash=0.26, heat=1.0)
    c.light((0.0, -0.70), 0.70, (1.3, 0.50, 0.11))
    man = put(hero("Leap_Slam", 0.3), (0.02, 0.0, -0.84), (0, 0, 16), 1.16)
    c.lay(rim(shoot([man], [((-2.2, 2.4, 2.0), (1.0, 0.48, 0.14), 1500.0, 1.4), ((2.2, 2.4, 2.0), (1.0, 0.48, 0.14), 1500.0, 1.4), ((0.0, -1.6, -1.4), (1.0, 0.42, 0.10), 45.0, 0.6)],
                              air=(0.005, 0.002, 0.001)), (2.4, 0.95, 0.22), 4.0))
    c.sparks(30, (0.0, -0.7), 170, 90, reach=1.5, size=0.014)
    return c.finish(bloom=0.4)


@picture("verdict")
def verdict():
    """The sword driven into the ground, a ring of light running out from it."""
    c = Canvas(97)
    c.backdrop((0.003, 0.005, 0.010), (0.035, 0.055, 0.11), (0.0, 0.0), 1.2)
    c.light((0.0, -0.58), 0.75, (0.16, 0.26, 0.48), 1.5)
    c.ring((0.0, -0.60), 0.98, 0.42, STEEL, squash=0.30, heat=0.85, broken=0.45)
    c.ring((0.0, -0.60), 0.50, 0.22, STEEL, squash=0.30, heat=0.65, broken=0.6)
    c.cracks((0.0, -0.60), 9, 0.85, 0.022, STEEL, squash=0.28, heat=0.85)
    blade = put(weapon("sword"), (0.02, 0.0, 0.62), (12, 183, 24), 1.62)
    shot = shoot([blade], [LAMP, ((2.4, -1.0, -2.0), (0.5, 0.7, 1.0), 260.0, 1.0), ((-2.2, 2.0, 0.6), (0.6, 0.8, 1.0), 700.0, 1.2)], air=(0.10, 0.12, 0.16))
    # Its point is in the ground.
    shot = shot * smooth(-0.62, -0.57, c.y)[..., None]
    c.lay(rim(shot, (0.9, 1.25, 1.8), 3.0, (-0.8, 0.2)))
    c.star((0.02, -0.58), 0.72, (1.1, 1.4, 1.9), points=3, turn=0.0, thin=0.05)
    c.sparks(20, (0.0, -0.55), 170, 90, STEEL, reach=1.0, size=0.012)
    return c.finish(bloom=0.4)


@picture("spirit_axes")
def spirit_axes():
    """Two axes of light whirling across each other."""
    c = Canvas(101)
    c.backdrop((0.002, 0.005, 0.014), (0.014, 0.05, 0.13), (0.0, 0.0), 1.2)
    c.slash((-0.12, -0.55), 1.30, 28, 150, 0.40, FROST, heat=0.5, comb=0.85)
    c.slash((0.12, -0.55), 1.26, 152, 30, 0.38, FROST, heat=0.5, comb=0.85)
    axe = weapon("axe")
    light = [((-2.4, -3.0, 2.8), (0.8, 0.95, 1.0), 420.0, 1.6), ((2.6, 2.0, 1.0), (0.4, 0.7, 1.0), 700.0, 1.2)]
    # Its edge is on +x: each axe's edge looks out and ahead of its own swing.
    right = shoot([put(axe, (0.06, 0.0, -0.05), (0, 34, 0), (1.95, 1.95, 1.62), (0.0, 0.0, 0.20))], light, air=(0.10, 0.12, 0.17))
    left = shoot([put(axe, (-0.06, 0.0, -0.05), (0, -34, 0), (-1.95, 1.95, 1.62), (0.0, 0.0, 0.20))], light, air=(0.10, 0.12, 0.17))
    for shot in (left, right):
        c.lay(ghost(shot, FROST, 1.0, 1.4))
    c.star((0.0, -0.20), 0.36, (0.6, 1.1, 1.5), points=4, turn=0.35, thin=0.05)
    c.sparks(18, (0.0, 0.1), 360, 0, FROST, reach=1.0, size=0.011, stretch=3.0)
    return c.finish(bloom=0.4)


@picture("chain_storm")
def chain_storm():
    """Two daggers whirling round on burning chains."""
    c = Canvas(103)
    c.backdrop((0.007, 0.002, 0.002), (0.15, 0.016, 0.008), (0.0, 0.0), 1.2)
    c.slash((0.0, 0.0), 1.00, 238, 62, 0.62, FIRE, heat=0.78, comb=0.8)
    c.slash((0.0, 0.0), 1.00, 58, -118, 0.62, FIRE, heat=0.78, comb=0.8)
    dagger = weapon("daggers")
    iron = surface("chain", (0.20, 0.13, 0.10), 0.35, 0.9, rim=(1.0, 0.16, 0.03), strength=1.4)
    parts = []
    for side in (1.0, -1.0):
        # From the middle out along a curl to the dagger, which leads on along the circle.
        parts += chain([(0.02 * side, 0.05, -0.02 * side), (0.30 * side, -0.05, -0.26 * side), (0.62 * side, -0.10, -0.12 * side), (0.62 * side, -0.10, 0.22 * side)], 0.20, iron)
        blade = copy(dagger)
        blade.matrix_world = (Matrix.Translation((0.60 * side, -0.12, 0.22 * side)) @ Matrix.Rotation(math.radians(-26.0 if side > 0 else 154.0), 4, 'Y')
                              @ Matrix.Rotation(0.35, 4, 'Z') @ Matrix.Diagonal((2.6, 2.6, 2.0, 1.0)))
        parts.append(blade)
    c.shade((0.0, 0.0), 0.8, 0.35)
    c.lay(rim(shoot(parts, [LAMP, ((-1.0, -3.0, 1.0), (1.0, 0.8, 0.7), 240.0, 1.4), ((2.6, 2.0, -1.4), (1.0, 0.3, 0.08), 800.0, 1.2), ((-2.6, 2.0, 1.4), (1.0, 0.3, 0.08), 600.0, 1.2)],
                    air=(0.12, 0.09, 0.08)), (1.6, 0.4, 0.07), 3.0))
    c.sparks(26, (0.0, 0.0), 360, 0, reach=1.15, size=0.012)
    return c.finish(bloom=0.4)


@picture("reaping_thrust")
def reaping_thrust():
    """A spear's long thrust, light gathered in its point."""
    c = Canvas(107)
    c.backdrop((0.006, 0.005, 0.006), (0.085, 0.055, 0.026), (0.3, 0.3), 1.2)
    c.slash((-0.55, -0.55), 1.42, -34, 104, 0.40, GOLD, heat=0.42, comb=0.9)
    c.slash((-0.55, -0.55), 1.02, 124, -12, 0.30, GOLD, heat=0.36, comb=0.9)
    c.flame([(0.55, 0.55), (0.2, 0.2), (-0.3, -0.3), (-0.8, -0.8)], 0.20, GOLD, ragged=0.9, heat=0.42, root=0.05)
    spear = put(weapon("spear"), (0.74, -0.25, 0.74), (0, 45, 0), (2.7, 2.7, 1.9), (0.0, 0.0, 1.26))
    c.lay(rim(shoot([spear], [LAMP, ((-0.5, -3.0, 0.5), (1.0, 0.92, 0.8), 260.0, 1.2), ((3.0, -0.5, -1.0), (1.0, 0.75, 0.4), 320.0, 1.2), ((1.0, 2.4, 2.5), (1.0, 0.8, 0.5), 500.0, 1.2)],
                    air=(0.14, 0.12, 0.10)), (1.3, 0.95, 0.45), 3.0, (-0.6, 0.6)))
    for place, big, heat in ((-0.12, 0.36, 0.55), (0.16, 0.26, 0.72)):
        c.ring((place, place), big, big * 0.5, GOLD, squash=0.36, heat=heat, turn=-45.0, broken=0.7)
    c.star((0.76, 0.76), 0.36, (1.6, 1.2, 0.6), points=4, turn=0.2, thin=0.05)
    c.sparks(20, (0.6, 0.6), 100, 225, GOLD, reach=1.3, size=0.011)
    return c.finish(bloom=0.45)


@picture("dodge")
def dodge():
    """The hero come up out of a roll, the way he tumbled still hanging in the air behind him."""
    c = Canvas(109)
    c.backdrop((0.005, 0.006, 0.008), (0.060, 0.072, 0.088), (0.2, 0.0), 1.1)
    c.light((0.25, 0.0), 0.75, (0.12, 0.155, 0.20))
    loop = [(-1.30, -0.50), (-0.80, -0.66), (-0.18, -0.52), (0.02, 0.02), (-0.30, 0.50), (-0.74, 0.32), (-0.72, -0.22), (-0.28, -0.60), (0.30, -0.72)]
    c.flame(loop, 0.26, STEEL, ragged=0.7, heat=0.55, root=0.12, solid=0.7, streaks=(5.0, 0.6))
    c.flame([(x * 0.94 - 0.03, y * 0.9) for x, y in loop], 0.12, STEEL, ragged=0.5, heat=0.95, root=0.12, streaks=(5.0, 0.5))
    for x, tall in ((0.20, 0.26), (-0.30, 0.34), (-0.80, 0.30)):
        c.flame([(x + 0.35, -0.94), (x, -0.92), (x - 0.30, -0.84), (x - 0.55, -0.92 + tall)], 0.16, DUST, ragged=1.2, heat=0.55, root=0.2, solid=0.6, streaks=(1.6, 0.6))
    man = put(hero("Roll", 0.62, holds=""), (0.36, 0.0, -0.86), (0, 0, 72), 1.18)
    c.lay(rim(shoot([man], [((-2.4, 2.2, 1.8), (0.75, 0.86, 1.0), 1000.0, 1.4), ((2.4, 2.2, 1.4), (0.75, 0.86, 1.0), 1000.0, 1.4)], air=(0.004, 0.005, 0.007)), (0.95, 1.15, 1.45), 4.0))
    return c.finish(bloom=0.32)


@picture("might")
def might():
    """A mailed fist in red fire."""
    c = Canvas(113)
    c.backdrop((0.007, 0.002, 0.002), (0.16, 0.014, 0.008), (0.0, -0.1), 1.2)
    for lean, wide, heat in ((-0.55, 0.42, 0.55), (0.55, 0.42, 0.55), (-0.25, 0.55, 0.75), (0.25, 0.55, 0.75)):
        c.flame([(lean * 0.6, -1.0), (lean, -0.35), (lean * 1.05, 0.30), (lean * 0.7, 1.15)], wide, CRIMSON, ragged=1.0, heat=heat, root=0.25, streaks=(1.5, 0.6))
    c.shade((0.0, 0.0), 0.5, 0.5)
    man = put(hero("Cast_Raise", 0.35, ["Coat", "Gauntlets"], holds=""), (0.0, 0.0, 0.0), (0, 0, 0), 1.0)
    bpy.context.view_layer.update()
    hand = man.matrix_world @ man.pose.bones["hand_r"].head
    big = 4.4
    man.matrix_world = Matrix.Translation(Vector((0.0, 0.0, 0.12)) - hand * big) @ Matrix.Scale(big, 4)
    c.lay(rim(shoot([man], [LAMP, ((-0.6, -3.0, 0.2), (1.0, 0.8, 0.7), 160.0, 1.2), ((2.6, 2.0, 1.2), (1.0, 0.16, 0.08), 900.0, 1.2)], air=(0.05, 0.03, 0.03)), (1.8, 0.24, 0.10), 5.0))
    c.sparks(22, (0.0, -0.3), 120, 90, CRIMSON, reach=1.4, size=0.013)
    return c.finish(bloom=0.4)


@picture("vitality")
def vitality():
    """A drop of blood falling, rings running out over a red pool."""
    c = Canvas(127)
    c.backdrop((0.005, 0.001, 0.002), (0.050, 0.004, 0.005), (0.0, 0.3), 1.1)
    pool = smooth(-0.28, -0.36, c.y)
    c.over(np.asarray((0.032, 0.002, 0.003), np.float32), pool)
    for radius, heat in ((0.34, 0.80), (0.66, 0.62), (1.02, 0.46)):
        c.ring((0.0, -0.66), radius, 0.16, CRIMSON, squash=0.30, heat=heat, broken=0.35)
    red = surface("blood", (0.20, 0.001, 0.003), 0.06, rim=(1.0, 0.02, 0.015), strength=0.28)
    red.node_tree.nodes["Principled BSDF"].inputs["Specular IOR Level"].default_value = 1.0
    profile = [(0.0, 1.18), (0.012, 1.10)]
    for i in range(1, 25):
        u = i / 24.0
        profile.append((0.46 * math.sin(math.pi * u) ** 0.9 * (0.10 + 0.90 * u ** 1.25), 1.10 - 1.62 * u ** 0.92))
    profile[-1] = (0.0, profile[-1][1])
    drop = put(lathe(profile, red, 64), (0.0, 0.0, -0.10), (0, 0, 0), 0.98)
    c.light((0.0, 0.18), 0.75, (0.16, 0.008, 0.007))
    c.lay(rim(shoot([drop], [((-2.2, -2.6, 2.6), (1.0, 0.85, 0.8), 420.0, 1.1), ((2.8, 1.6, 0.4), (1.0, 0.2, 0.14), 500.0, 1.4), ((1.6, -2.4, -2.2), (1.0, 0.16, 0.10), 90.0, 1.0)]), (1.3, 0.12, 0.07), 4.0))
    c.sparks(12, (0.0, -0.60), 150, 90, CRIMSON, reach=0.6, size=0.018, stretch=1.2, heat=0.8)
    return c.finish(bloom=0.4)


@picture("swiftness")
def swiftness():
    """Boots with the wind streaming off them."""
    c = Canvas(131)
    c.backdrop((0.004, 0.006, 0.006), (0.045, 0.075, 0.070), (0.2, 0.0), 1.2)
    for height, wide, heat in ((0.62, 0.12, 0.5), (0.34, 0.18, 0.62), (0.02, 0.20, 0.7), (-0.30, 0.20, 0.66), (-0.62, 0.18, 0.6)):
        c.flame([(0.70, height), (0.1, height + 0.10), (-0.55, height + 0.02), (-1.3, height + 0.16)], wide, SPIRIT, ragged=1.0, heat=heat, root=0.2, solid=0.7, streaks=(1.8, 0.5))
    c.shade((0.10, 0.0), 0.7, 0.35)
    boots = put(bring("items/boots.gltf"), (0.12, 0.0, -0.80), (0, 14, 62), 3.05)
    c.lay(rim(shoot([boots], [LAMP, ((-0.6, -3.0, 0.4), (1.0, 0.9, 0.8), 200.0, 1.4), ((-2.4, 2.4, 1.4), (0.4, 1.0, 0.92), 800.0, 1.4)], air=(0.05, 0.05, 0.05)), (0.5, 1.4, 1.25), 4.0, (-0.8, 0.4)))
    c.ring((0.34, -0.80), 0.60, 0.26, SPIRIT, squash=0.22, heat=0.6, broken=0.7)
    return c.finish(bloom=0.35)


@picture("haste")
def haste():
    """An hourglass, its sand alight."""
    c = Canvas(137)
    c.backdrop((0.005, 0.004, 0.006), (0.085, 0.055, 0.030), (0.0, 0.0), 1.1)
    for turn, heat in ((0.0, 0.45), (180.0, 0.45)):
        c.slash((0.0, 0.0), 0.98, turn + 200, turn + 40, 0.22, GOLD, heat=heat, comb=0.9)
    brass = surface("brass", (0.72, 0.42, 0.14), 0.3, 1.0, bumps=0.1)
    sand = surface("sand", (0.9, 0.45, 0.08), 0.8, glow=(1.0, 0.42, 0.06), strength=2.6)
    glass = surface("glass", (0.12, 0.14, 0.16), 0.06, rim=(0.75, 0.9, 1.0), strength=0.9, rim_power=0.25)
    glass.node_tree.nodes["Principled BSDF"].inputs["Alpha"].default_value = 0.22
    bulb = lambda z: 0.045 + 0.36 * math.sin(math.pi * min(abs(z) / 0.66, 1.0) * 0.80) ** 0.85
    parts = [lathe([(bulb(z), z) for z in np.linspace(-0.66, 0.66, 61)], glass, 56)]
    parts.append(lathe([(0.0, 0.34)] + [(bulb(z) * 0.90, z) for z in np.linspace(0.30, 0.02, 20)] + [(0.0, 0.0)], sand, 48))
    parts.append(lathe([(0.0, -0.22), (0.10, -0.34)] + [(bulb(z) * 0.90, z) for z in np.linspace(-0.46, -0.64, 12)] + [(0.0, -0.64)], sand, 48))
    parts.append(lathe([(0.0, 0.0), (0.014, 0.0), (0.014, -0.40), (0.0, -0.40)], sand, 12))
    for end in (1.0, -1.0):
        parts.append(lathe([(0.0, end * 0.64), (0.40, end * 0.64), (0.45, end * 0.67), (0.45, end * 0.72), (0.38, end * 0.75), (0.41, end * 0.80), (0.30, end * 0.84), (0.0, end * 0.85)], brass, 56))
    for i in range(3):
        angle = 2.0 * math.pi * i / 3.0 + 0.55
        post = lathe([(0.0, -0.66)] + [(0.032 + 0.016 * math.cos(z * 19.0), z) for z in np.linspace(-0.66, 0.66, 60)] + [(0.0, 0.66)], brass, 16)
        post.location = (math.cos(angle) * 0.40, math.sin(angle) * 0.40, 0.0)
        parts.append(post)
    stand = Matrix.Rotation(math.radians(16.0), 4, 'Y') @ Matrix.Rotation(math.radians(9.0), 4, 'X') @ Matrix.Scale(1.02, 4)
    bpy.context.view_layer.update()
    for part in parts:
        part.matrix_world = stand @ part.matrix_world
    c.light((0.0, 0.0), 0.55, (0.36, 0.17, 0.04))
    c.lay(rim(shoot(parts, [LAMP, ((2.6, 2.2, 1.4), (1.0, 0.7, 0.35), 700.0, 1.4)], air=(0.10, 0.09, 0.08)), (1.1, 0.75, 0.34), 3.0, (-0.7, 0.5)))
    c.sparks(16, (0.0, 0.0), 360, 0, GOLD, reach=1.0, size=0.011, stretch=2.0)
    return c.finish(bloom=0.4)


@picture("magnet")
def magnet():
    """Soul crystals drawn in along curling lines of light."""
    c = Canvas(139)
    c.backdrop((0.002, 0.005, 0.010), (0.012, 0.065, 0.11), (0.0, 0.0), 1.1)
    shapes = bring("fx/kit.gltf", "ice_a", "ice_b", "ice_c")
    dress(ice("soul", (0.004, 0.09, 0.12), (0.3, 1.1, 1.1), 2.2), *shapes)
    crystals = []
    for i in range(7):
        start = 2.0 * math.pi * i / 7.0 + 0.3
        far = 0.98 if i % 2 == 0 else 0.68
        path = [(math.cos(start - 1.5 * u) * far * (1.0 - u), math.sin(start - 1.5 * u) * far * (1.0 - u)) for u in (0.0, 0.3, 0.62, 0.92)]
        c.flame(path, 0.13 * (0.7 + 0.5 * far), SPIRIT, ragged=0.8, heat=0.72, root=0.10, streaks=(2.0, 0.6))
        crystal = copy(shapes[i % 3])
        big = 0.36 * (0.6 + 0.5 * far)
        crystal.matrix_world = Matrix.Translation((path[0][0] * 0.92, -0.1, path[0][1] * 0.92)) @ Matrix.Rotation(-start + 0.4, 4, 'Y') @ Matrix.Rotation(0.4 * i, 4, 'Z') @ Matrix.Translation((0, 0, -big * 0.5)) @ Matrix.Diagonal((big, big, big, 1.0))
        crystals.append(crystal)
    c.lay(shoot(crystals, [LAMP, ((0.0, -1.0, 0.0), (0.4, 1.0, 0.95), 40.0, 0.5), MOON]))
    c.light((0.0, 0.0), 0.22, (0.7, 1.6, 1.6))
    c.star((0.0, 0.0), 0.62, (0.5, 1.2, 1.2), points=4, turn=0.3, thin=0.04)
    return c.finish(bloom=0.45)


GREEN = [(0.0, (0.004, 0.02, 0.0)), (0.25, (0.03, 0.12, 0.012)), (0.55, (0.20, 0.52, 0.07)), (0.8, (0.85, 1.5, 0.42)), (1.0, (2.3, 2.7, 1.5))]


@picture("regen")
def regen():
    """A shining sprig growing out of the ash."""
    c = Canvas(149)
    c.backdrop((0.003, 0.006, 0.003), (0.030, 0.060, 0.016), (0.0, 0.1), 1.1)
    c.light((0.0, 0.05), 0.75, (0.05, 0.12, 0.02), 1.6)
    stem = [(0.02, -0.78), (-0.06, -0.35), (0.03, 0.10), (0.02, 0.55)]
    line = spline(stem, 100)
    # (how far up the stem, its side, how long, how far it leans out)
    leaves = [(0.30, 1, 0.52, 62), (0.38, -1, 0.56, 60), (0.56, 1, 0.52, 50), (0.64, -1, 0.50, 48), (0.80, 1, 0.40, 36), (0.86, -1, 0.38, 34), (0.97, 0, 0.44, 4)]
    for place, side, long, lean in leaves:
        root = line[int(place * 99)]
        way = math.radians(90.0 - side * lean)
        dx, dy = c.x - root[0], c.y - root[1]
        along = (dx * math.cos(way) + dy * math.sin(way)) / long
        # The leaf droops toward its tip.
        across = (-dx * math.sin(way) + dy * math.cos(way)) / long + side * 0.22 * np.clip(along, 0.0, 1.0) ** 2
        half = 0.25 * np.sin(math.pi * np.clip(along, 0.0, 1.0) ** 0.8)
        inside = np.where((along > 0.0) & (along < 1.0), 1.0 - np.abs(across) / np.maximum(half, 1e-4), -1.0)
        vein = np.exp(-(across / 0.018) ** 2) + 0.45 * np.exp(-(np.mod(along * 7.0 - np.abs(across) * 9.0, 1.0) - 0.5) ** 2 / 0.012)
        edge = smooth(0.30, 0.0, inside)
        light = 0.40 + 0.14 * np.sign(across) * side + 0.30 * edge + 0.34 * vein * smooth(0.0, 0.2, inside)
        c.over(ramp(GREEN, np.clip(light, 0.0, 1.0)), smooth(0.0, 0.08, inside))
    t_, side = c.follow(stem, 60)
    near = np.abs(side) / (0.040 * (1.15 - 0.75 * t_))
    c.over(ramp(GREEN, np.clip(1.05 - 0.6 * near, 0.0, 1.0)), smooth(1.1, 0.7, near))
    # Ash and broken ground at its foot, lit by it.
    rough = look_up(c.noise(1.8, 2, 50), c.x * 0.6, c.y * 0.9)
    ground = smooth(-0.62, -0.70, c.y - 0.16 * np.exp(-(c.x / 0.32) ** 2) + 0.10 * (rough - 0.5))
    c.over(np.asarray((0.030, 0.034, 0.024), np.float32) * (0.3 + 1.5 * rough)[..., None] * (0.4 + 1.6 * np.exp(-(c.x / 0.5) ** 2))[..., None], ground)
    c.cracks((0.02, -0.74), 7, 0.75, 0.020, GREEN, squash=0.24, heat=0.75)
    c.star((0.02, 0.62), 0.26, (0.7, 1.1, 0.4), points=4, turn=0.3, thin=0.06)
    c.sparks(20, (0.0, -0.4), 110, 90, GREEN, reach=1.3, size=0.013, stretch=1.4)
    return c.finish(bloom=0.45)


@picture("attack_speed")
def attack_speed():
    """One blade in many places at once."""
    c = Canvas(151)
    c.backdrop((0.004, 0.005, 0.009), (0.050, 0.065, 0.10), (0.1, 0.1), 1.2)
    sword = weapon("sword")
    light = [LAMP, ((0.0, -3.0, 0.4), (0.9, 0.95, 1.0), 260.0, 1.4), ((2.4, 2.0, 1.6), (0.6, 0.8, 1.0), 700.0, 1.2)]
    turns = (-38, -14, 10, 34)
    c.slash((-0.72, -0.86), 1.66, 118, 34, 0.75, STEEL, heat=0.36, comb=0.9)
    for i, turn in enumerate(turns):
        sword.matrix_world = Matrix.Translation((-0.72, 0.0, -0.86)) @ Matrix.Rotation(math.radians(turn + 14.0), 4, 'Y') @ Matrix.Diagonal((2.1, 2.1, 1.85, 1.0))
        shot = shoot([sword], light, air=(0.12, 0.14, 0.18))
        if i < len(turns) - 1:
            c.lay(ghost(shot, STEEL, 0.5 + 0.12 * i, 0.35 + 0.2 * i))
        else:
            c.lay(rim(shot, (1.0, 1.25, 1.7), 3.0, (-0.6, 0.6)))
    c.star((0.76, 0.42), 0.34, (1.0, 1.25, 1.6), points=4, turn=0.2, thin=0.05)
    return c.finish(bloom=0.4)


@picture("arc")
def arc():
    """A swing that sweeps the whole picture."""
    c = Canvas(157)
    c.backdrop((0.006, 0.004, 0.004), (0.10, 0.045, 0.020), (0.0, 0.2), 1.2)
    c.slash((-0.18, -0.52), 1.30, 176, 28, 1.05, GOLD, heat=0.82, comb=0.75, tail=0.8)
    sword = weapon("sword")
    sword.matrix_world = Matrix.Translation((-0.18, -0.1, -0.52)) @ Matrix.Rotation(math.radians(62.0), 4, 'Y') @ Matrix.Rotation(0.5, 4, 'Z') @ Matrix.Diagonal((2.5, 2.5, 1.42, 1.0))
    c.lay(rim(shoot([sword], [LAMP, ((0.0, -3.0, 0.8), (1.0, 0.9, 0.8), 240.0, 1.4), ((1.6, 2.0, 2.4), (1.0, 0.7, 0.3), 700.0, 1.2)], air=(0.12, 0.10, 0.08)), (1.3, 0.85, 0.35), 3.0, (0.0, 1.0)))
    c.sparks(20, (0.7, -0.1), 120, 100, GOLD, reach=0.9, size=0.012)
    return c.finish(bloom=0.4)


@picture("reach")
def reach():
    """A long blade, its light running on past the point."""
    c = Canvas(163)
    c.backdrop((0.004, 0.005, 0.008), (0.045, 0.065, 0.095), (0.3, 0.3), 1.2)
    c.flame([(-0.35, -0.35), (0.2, 0.2), (0.75, 0.75), (1.35, 1.35)], 0.34, STEEL, ragged=0.6, heat=0.62, root=0.3, streaks=(2.6, 0.3))
    sword = weapon("sword")
    sword.matrix_world = Matrix.Translation((-0.70, 0.0, -0.70)) @ Matrix.Rotation(math.radians(45.0), 4, 'Y') @ Matrix.Rotation(0.45, 4, 'Z') @ Matrix.Diagonal((2.4, 2.4, 1.95, 1.0))
    c.lay(rim(shoot([sword], [LAMP, ((0.0, -3.0, 0.4), (0.95, 0.97, 1.0), 300.0, 1.4), ((2.4, 2.0, -0.6), (0.6, 0.8, 1.0), 700.0, 1.2)], air=(0.13, 0.15, 0.19)), (1.0, 1.25, 1.7), 3.0, (-0.6, 0.6)))
    c.star((0.56, 0.56), 0.50, (1.2, 1.45, 1.9), points=4, turn=0.785, thin=0.035)
    c.sparks(14, (0.3, 0.3), 60, 45, STEEL, reach=1.1, size=0.011)
    return c.finish(bloom=0.4)


@picture("heal")
def heal():
    """A stone bowl brimming with shining water."""
    c = Canvas(167)
    c.backdrop((0.002, 0.006, 0.006), (0.020, 0.095, 0.080), (0.0, 0.1), 1.1)
    stone = surface("stone", (0.075, 0.075, 0.072), 0.9, bumps=0.9)
    water = surface("water", (0.01, 0.16, 0.14), 0.08, glow=(0.05, 0.62, 0.50), strength=0.42, bumps=0.5)
    bowl = lathe([(0.0, -0.62), (0.34, -0.62), (0.36, -0.54), (0.20, -0.46), (0.17, -0.34), (0.40, -0.22), (0.66, -0.02), (0.74, 0.16), (0.72, 0.21), (0.64, 0.20), (0.60, 0.10), (0.0, 0.10)], stone, 64)
    pool = lathe([(0.0, 0.14), (0.62, 0.14)], water, 64)
    tilt = Matrix.Translation((0.0, 0.0, -0.20)) @ Matrix.Rotation(math.radians(24.0), 4, 'X') @ Matrix.Scale(1.12, 4)
    for part in (bowl, pool):
        part.matrix_world = tilt
    for x, tall, wide, heat in ((-0.34, 0.75, 0.16, 0.6), (0.36, 0.65, 0.16, 0.6), (0.0, 1.10, 0.26, 0.85)):
        c.flame([(x * 0.7, -0.05), (x, 0.25), (x * 0.8, 0.25 + tall * 0.4), (x * 1.1, tall)], wide, SPIRIT, ragged=0.9, heat=heat, root=0.15, streaks=(2.0, 0.6))
    c.light((0.0, 0.0), 0.7, (0.06, 0.40, 0.33))
    c.lay(rim(shoot([bowl, pool], [LAMP, ((0.0, -0.2, 1.2), (0.3, 1.0, 0.85), 60.0, 0.7), MOON]), (0.25, 0.9, 0.75), 4.0, (0.0, 1.0)))
    for radius, heat in ((0.20, 0.8), (0.42, 0.6)):
        c.ring((0.0, 0.02), radius, 0.10, SPIRIT, squash=0.40, heat=heat, broken=0.5)
    c.star((0.0, 0.04), 0.36, (0.6, 1.6, 1.35), points=3, turn=0.0, thin=0.05)
    c.sparks(24, (0.0, 0.1), 90, 90, SPIRIT, reach=0.95, size=0.013, stretch=1.4)
    return c.finish(bloom=0.45)


@picture("potion")
def potion():
    """A round flask of health."""
    c = Canvas(173)
    c.backdrop((0.006, 0.003, 0.003), (0.055, 0.012, 0.009), (0.0, -0.1), 1.1)
    fluid = surface("fluid", (0.26, 0.002, 0.004), 0.12, rim=(1.0, 0.03, 0.015), strength=0.40, bumps=0.15)
    glass = surface("glass", (0.03, 0.028, 0.028), 0.05, rim=(0.85, 0.80, 0.78), strength=0.34, rim_power=0.16)
    glass.node_tree.nodes["Principled BSDF"].inputs["Alpha"].default_value = 0.12
    cork = surface("cork", (0.17, 0.09, 0.045), 0.95, bumps=1.0)
    cord = surface("cord", (0.26, 0.17, 0.085), 0.9, bumps=0.6)
    ball = [(0.62 * math.sin(a), -0.24 - 0.60 * math.cos(a)) for a in np.linspace(0.0, 2.72, 40)]
    neck = [(0.22, 0.42), (0.20, 0.60), (0.27, 0.64), (0.27, 0.69), (0.20, 0.70)]
    full = [(r * 0.93, -0.24 + (z + 0.24) * 0.93) for r, z in ball if z < 0.02]
    parts = [lathe(ball + neck, glass, 72), lathe(full + [(0.0, full[-1][1] + 0.012)], fluid, 72),
             lathe([(0.0, 0.58), (0.17, 0.58), (0.19, 0.84), (0.16, 0.87), (0.0, 0.88)], cork, 32),
             lathe([(0.21, 0.42), (0.265, 0.44), (0.225, 0.475), (0.27, 0.50), (0.215, 0.53)], cord, 40)]
    tilt = Matrix.Rotation(math.radians(13.0), 4, 'Y') @ Matrix.Rotation(math.radians(10.0), 4, 'X') @ Matrix.Scale(0.97, 4)
    for part in parts:
        part.matrix_world = tilt
    c.light((0.0, -0.25), 0.85, (0.10, 0.006, 0.005), 1.6)
    c.lay(rim(shoot(parts, [((-2.0, -2.8, 2.6), (1.0, 0.92, 0.85), 420.0, 0.9), ((2.8, 1.8, 0.6), (1.0, 0.34, 0.22), 800.0, 1.4)], air=(0.05, 0.04, 0.04)), (1.1, 0.30, 0.20), 4.0))
    c.star((-0.30, 0.02), 0.20, (1.5, 1.2, 1.1), points=4, turn=0.3, thin=0.07)
    return c.finish(bloom=0.35)


@picture("bag")
def bag():
    """A leather bag drawn shut with a cord."""
    c = Canvas(179)
    c.backdrop((0.006, 0.005, 0.005), (0.070, 0.050, 0.032), (0.0, 0.0), 1.1)
    leather = surface("leather", (0.115, 0.052, 0.022), 0.55, bumps=0.35)
    cord = surface("cord", (0.42, 0.28, 0.13), 0.8, bumps=0.5)
    sides, rows = 96, 48
    vertices, faces = [], []
    for i in range(rows + 1):
        u = i / rows
        # Belly, neck pulled in by the cord, and the mouth flaring out over it.
        belly = 0.66 * math.sin(min(u / 0.80, 1.0) * math.pi * 0.94 + 0.05) ** 0.62 if u < 0.78 else 0.0
        neck = 0.24 + max(0.0, u - 0.80) * 1.5
        radius = belly * (1.0 - smooth(0.62, 0.80, np.float32(u))) + neck * smooth(0.62, 0.80, np.float32(u))
        if i == 0:
            radius = 0.02
        for k in range(sides):
            angle = 2.0 * math.pi * k / sides
            fold = 0.13 * math.cos(angle * 11.0 + 0.8 * math.sin(angle * 3.0)) * float(smooth(0.35, 0.80, np.float32(u))) + 0.035 * math.cos(angle * 5.0 + 1.0) * math.sin(u * 3.0)
            r = float(radius) * (1.0 + fold)
            vertices.append((r * math.cos(angle), r * math.sin(angle) * 0.86, -0.72 + 1.45 * u - 0.10 * math.cos(angle) * u * (1.0 - u)))
    for i in range(rows):
        for k in range(sides):
            faces.append((i * sides + k, i * sides + (k + 1) % sides, (i + 1) * sides + (k + 1) % sides, (i + 1) * sides + k))
    mesh = bpy.data.meshes.new("bag")
    mesh.from_pydata(vertices, [], faces)
    for face in mesh.polygons:
        face.use_smooth = True
    mesh.materials.append(leather)
    sack = bpy.data.objects.new("bag", mesh)
    bpy.context.scene.collection.objects.link(sack)
    rope = lathe([(0.25, 0.42), (0.31, 0.435), (0.325, 0.46), (0.31, 0.485), (0.25, 0.50)], cord, 48)
    rope2 = lathe([(0.25, 0.35), (0.31, 0.365), (0.325, 0.39), (0.31, 0.415), (0.25, 0.43)], cord, 48)
    parts = [sack, rope, rope2]
    for x in (-0.10, 0.12):
        points = [(x * 0.4, -0.30, 0.42), (x, -0.40, 0.30), (x * 1.7, -0.52, 0.10), (x * 2.1, -0.60, -0.12)]
        line = spline(points, 14)
        for a, b in zip(line[:-1], line[1:]):
            way = Vector(b) - Vector(a)
            piece = lathe([(0.026, -0.1), (0.026, 1.1)], cord, 10)
            piece.matrix_world = Matrix.Translation(Vector(a)) @ way.to_track_quat('Z', 'Y').to_matrix().to_4x4() @ Matrix.Diagonal((1.0, 1.0, way.length, 1.0))
            parts.append(piece)
        parts.append(put(lathe([(0.0, -0.06), (0.05, -0.05), (0.06, 0.0), (0.045, 0.05), (0.0, 0.06)], cord, 16), tuple(line[-1])))
    bpy.context.view_layer.update()
    tilt = Matrix.Rotation(math.radians(8.0), 4, 'Y') @ Matrix.Rotation(math.radians(12.0), 4, 'X') @ Matrix.Translation((0.0, 0.0, -0.02)) @ Matrix.Scale(1.10, 4)
    for part in parts:
        part.matrix_world = tilt @ part.matrix_world
    c.lay(rim(shoot(parts, [((-2.2, -2.8, 2.6), (1.0, 0.86, 0.68), 560.0, 1.4), ((2.8, 1.8, 0.8), (0.5, 0.62, 1.0), 520.0, 1.4)], air=(0.05, 0.045, 0.04)), (0.75, 0.62, 0.45), 4.0, (-0.6, 0.7)))
    return c.finish(bloom=0.3)


# --- All of them ------------------------------------------------------------------------------------

def sheet(paths, path):
    """The pictures side by side, and under each as small as the HUD shows it."""
    columns = 6
    rows = math.ceil(len(paths) / columns)
    cell_w, cell_h = SHEET + 16, SHEET + 80
    board = np.full((rows * cell_h, columns * cell_w, 3), 14, dtype=np.uint8)
    for i, name in enumerate(paths):
        image = bpy.data.images.load(name)
        pixels = np.empty(FINAL * FINAL * 4, dtype=np.float32)
        image.pixels.foreach_get(pixels)
        full = pixels.reshape(FINAL, FINAL, 4)[::-1, :, :3] * 255.0 + 0.5
        top, left = (i // columns) * cell_h + 8, (i % columns) * cell_w + 8
        board[top:top + SHEET, left:left + SHEET] = halve(full, FINAL // SHEET).astype(np.uint8)
        board[top + SHEET + 4:top + SHEET + 68, left:left + 64] = halve(full, FINAL // 64).astype(np.uint8)
    write_png(path, board)


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    board = args[args.index("--sheet") + 1] if "--sheet" in args else ""
    names = [arg for arg in args if not arg.startswith("--") and arg != board] or list(PAINTERS)
    os.makedirs(OUT, exist_ok=True)
    for name in names:
        P.reset_scene()
        path = os.path.join(OUT, name + ".png")
        write_png(path, (PAINTERS[name]() * 255.0 + 0.5).astype(np.uint8))
        print("PICTURE", path)
    if board:
        sheet([os.path.join(OUT, name + ".png") for name in names], board)
        print("SHEET", board)


if __name__ == "__main__":
    main()
