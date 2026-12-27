"""The interface kit, forged on the smith's bench (smithy.py): iron stained dark red, with ribbons that wind round each
other between two rails, words on dark red glass, and grooves that run with fire under the mouse.
(The HUD's bar has its own script, hud_bar.py; the tree's emblems have emblems.py.)

  Blender --background --factory-startup --python art/blender/ui_kit.py -- [piece ...]

No names: every piece in PIECES. They go into ui/kit/<piece>.png, and what the game needs to draw them (KitFrame, KitPlate)
into ui/kit/kit.json, in px of the pictures, which are drawn at SCALE:
  size      the picture's
  margins   left, top, right, bottom: these keep their shape, what's between them repeats
  border    how wide a frame is, from the rect it goes round inward
  outset    how far the picture reaches out of that rect
"""
import json
import math
import os
import sys

import numpy as np

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import emblems as E  # noqa: E402
from brush import blur, clouds, halve, look_up, smooth  # noqa: E402
from fire_flipbook import write_png  # noqa: E402
from smithy import (FINE, GREY, ROOT, WINE, bead, bench, braid, forge, glassy, knot, rectangle, ribbons, scan, scanned, shadowed,
                    step, stud)  # noqa: E402

KIT = os.path.join(ROOT, "ui", "kit")
# The game draws the pictures at this share of their size, so they stay sharp on a big screen; they're photographed OVER
# times as large as they are.
SCALE = 0.5
OVER = 2


def save(name, picture, folder=KIT, **info):
    """Writes a photograph (premultiplied RGBA, or RGB) and what the game needs to draw it."""
    small = halve(picture, OVER)
    if small.shape[2] == 4:
        small[..., :3] /= np.maximum(small[..., 3:4], 1e-3)
    os.makedirs(folder, exist_ok=True)
    write_png(os.path.join(folder, name + ".png"), (np.clip(small, 0.0, 1.0) * 255.0 + 0.5).astype(np.uint8))
    info["size"] = [small.shape[1], small.shape[0]]
    note(name, info)


def note(name, info):
    """Writes a piece's entry into the manifest."""
    path = os.path.join(KIT, "kit.json")
    manifest = {"pieces": {}}
    if os.path.exists(path):
        with open(path) as handle:
            manifest = json.load(handle)
    kept = {key: value for key, value in manifest["pieces"].items() if key in PIECES or key.startswith("hud_")}
    manifest = {"scale": SCALE, "pieces": kept}
    manifest["pieces"][name] = info
    with open(path, "w") as handle:
        json.dump(manifest, handle, indent=1, sort_keys=True)
    print("PIECE", name, info)


def repeating(picture, margin, blend, axes=(0, 1)):
    """Makes what's between a picture's margins (px of the photograph) repeat without a seam: its end turns, over blend px,
    into what comes before its beginning."""
    for axis in axes:
        first, last = margin, picture.shape[axis] - margin
        line_ = np.moveaxis(picture, axis, 0)
        before = line_.copy()
        for i in range(blend):
            t = (i + 1) / (blend + 1)
            t = t * t * (3.0 - 2.0 * t)
            line_[last - blend + i] = before[last - blend + i] * (1.0 - t) + before[first - blend + i] * t
            line_[last + i] = before[first + i] * (1.0 - t) + before[last + i] * t
    return picture


# --- Frames ------------------------------------------------------------------------------------------

def frame(name, side, margin, outset, border, relief, shadow=(4.0, 0.9, 1.5), blend=0.0, **metal):
    """A square frame of side px: relief(x, y, inside, along) gives its heights, where it is, and where it's glass; inside is
    how far in from its edge a place is, along how far along the nearest bar."""
    whole = side + 2 * outset
    x, y = bench(whole, whole)
    inside = rectangle(x, y, side, side)
    along = np.where(side / 2.0 - np.abs(x) < side / 2.0 - np.abs(y), y, x)
    height, cover, glass = relief(x, y, inside, along)
    picture = forge(height, cover.astype(np.float32), enamel=glass, **metal)
    if blend:
        repeating(picture, round((margin + outset) * FINE), round(blend * FINE))
    picture = shadowed(picture, *shadow)
    if glass is not None:
        picture = glassy(picture, glass, CLEAR)
    edge = round((margin + outset) / SCALE)
    save(name, picture, margins=[edge] * 4, border=round(border / SCALE), outset=round(outset / SCALE))


# How much of what's behind it the red glass between the lines of a frame lets through.
CLEAR = 0.34
# The band round a panel: how wide, its rails, one turn of its ribbons and how wide those are.
BAND = 21.0
RAIL = 1.7
TURN = 38.0
RIBBON = 5.4


def panel_frame():
    """Round a panel: two ribbons winding round each other between two rails, and a block with a pyramid cut into it at each
    corner."""
    margin, bar = 28.0, 2.0 * TURN
    side = bar + 2.0 * margin
    middle = BAND / 2.0

    def relief(x, y, inside, along):
        wound = ribbons(along, inside - middle, TURN, middle - 2.0 * RAIL - RIBBON / 2.0, RIBBON)
        rails = np.maximum(smooth(RAIL, RAIL - 0.7, np.abs(inside - RAIL)), smooth(RAIL, RAIL - 0.7, np.abs(inside - BAND + RAIL)))
        height = np.maximum(0.8 + 1.9 * wound, 0.8 + 3.4 * rails)
        cx, cy = np.abs(x) - side / 2.0 + middle, np.abs(y) - side / 2.0 + middle
        raised, block = stud(cx, cy, 27.0)
        glass = np.where(block > -0.6, 0.0, smooth(1.5, 1.0, height))
        return np.where(block > 0.0, 2.2 + raised, height), ((inside > 0.0) & (inside < BAND)) | (block > 0.0), glass

    frame("panel_frame", side, margin, 12, BAND, relief, shadow=(6.0, 0.95, 2.0), blend=2.0, seed=1)


def card_frame():
    """Round a card: two thin rails, glass between them, and a small block at each corner."""
    side, wide = 136.0, 8.0

    def relief(x, y, inside, along):
        rails = np.maximum(smooth(1.5, 0.9, np.abs(inside - 1.5)), smooth(1.1, 0.6, np.abs(inside - wide + 1.1)))
        cx, cy = np.abs(x) - side / 2.0 + wide / 2.0, np.abs(y) - side / 2.0 + wide / 2.0
        block = rectangle(cx, cy, 12.0, 12.0)
        raised = 2.0 + step(block, 0.2, 2.4, 0.8) - step(block, 1.8, 1.4, 0.7) + np.maximum(np.minimum((4.4 - np.abs(cx) - np.abs(cy)) * 0.8, 2.6), 0.0)
        height = 0.8 + 2.6 * rails
        return np.where(block > 0.0, raised, height), ((inside > 0.0) & (inside < wide)) | (block > 0.0), np.where(block > -0.4, 0.0, smooth(1.5, 1.0, height))

    frame("card_frame", side, 24, 6, wide, relief, blend=10.0, seed=4)


def slot_frame():
    """Round a power's picture or an item: a rail with its corners cut back in steps, and a thin one inside it."""
    side = 104.0

    def relief(x, y, inside, along):
        edge = rectangle(x, y, side, side, 5.0)
        height = step(edge, 0.2, 3.4, 0.9) - step(edge, 2.5, 2.2, 0.7) + step(edge, 3.5, 1.4, 0.6) - step(edge, 5.0, 3.0, 1.0)
        return height, (edge > 0.0) & (edge < 5.8), None

    frame("slot_frame", side, 12, 5, 5.2, relief, shadow=(3.0, 0.9, 1.0), blend=4.0, seed=6, bright=1.25)


def bar_frame():
    """Round a bar: a thin rim."""
    def relief(x, y, inside, along):
        return step(inside, 0.2, 2.4, 0.8) - step(inside, 1.9, 3.0, 1.0), (inside > 0.0) & (inside < 2.8), None

    frame("bar_frame", 80.0, 5, 4, 2.6, relief, shadow=(2.0, 0.8, 0.6), blend=2.0, seed=8, bright=1.25)


def boss():
    """What holds a panel's frame together in the middle of its foot: a plate on its point with a knot in it."""
    side = 46.0
    x, y = bench(side, side)
    inside = (side / 2.0 - 3.0 - np.abs(x) - np.abs(y) * 1.15) * 0.72
    tie = knot(x, y * 1.15, 8.6, 4, 3, 1.15, 0.40, 0.0)
    height = 3.4 + step(inside, 0.3, 3.0, 1.0) - step(inside, 2.4, 2.0, 0.8) + np.where(inside > 2.6, tie * 0.9, 0.0)
    save("boss", shadowed(forge(height, (inside > 0.0).astype(np.float32), seed=11), 4.0, 0.9, 1.5))


# --- Buttons -----------------------------------------------------------------------------------------

def forge_button(name, width, height, margin, relief, corner, hot=False, groove=3.2, clear=0.0, glaze=WINE, light=1.0, **metal):
    """A plate width by height px, its corners cut off; hot: fire runs in the groove round it. light: how much brighter its
    glass is in its middle than at its edges, as if something burned under it."""
    room = 8.0
    x, y = bench(width + 2 * room, height + 2 * room)
    inside = rectangle(x, y, width, height, corner)
    raised, glass = relief(x, y, inside)
    ember = 0.62 * smooth(1.1, 0.2, np.abs(inside - groove)) if hot else None
    heart = np.exp(-(((y + height * 0.10) / (height * 0.30)) ** 2)) * smooth(0.0, height * 1.1, width / 2.0 - np.abs(x))
    lit = np.array(glaze, np.float32) * (0.42 + light * heart)[..., None] * np.array((1.0, 1.0, 1.0), np.float32)
    picture = forge(raised, (inside > 0.0).astype(np.float32), ember=ember, enamel=glass, glaze=lit, **metal)
    repeating(picture, round((margin + room) * FINE), round(12.0 * FINE), axes=(1,))
    edge = round((margin + room) / SCALE)
    picture = glassy(shadowed(picture, 3.0, 0.85, 1.0), glass, clear)
    save(name, picture, margins=[edge, 0, edge, 0], room=round(room / SCALE))


def rims(inside):
    """The edge every button has: a rail, a groove, a thin rail."""
    return step(inside, 0.3, 3.6, 1.1) - step(inside, 2.5, 2.4, 0.8) + step(inside, 3.8, 1.7, 0.7) - step(inside, 5.3, 1.5, 0.8)


def button(hot=False):
    """Every other button: dark glass in an iron edge."""
    def relief(x, y, inside):
        return 0.6 + rims(inside), smooth(5.2, 5.9, inside)

    forge_button("button_hot" if hot else "button", 300.0, 44.0, 56.0, relief, 11.0, hot, clear=0.22, light=2.3, seed=2)


def button_main(hot=False):
    """A screen's one main action: the same dark glass, a knot at each end of it."""
    width, height = 330.0, 60.0
    cheek = 52.0

    def relief(x, y, inside):
        end = width / 2.0 - np.abs(x)
        tie = knot(end - 29.0, y, 17.6, 4, 3, 2.1, 0.40, math.pi / 4.0)
        rail = np.abs(end - cheek)
        raised = 0.6 + rims(inside) + np.where((end < cheek) & (inside > 5.6), tie * 0.9, 0.0)
        raised = np.where((rail < 1.7) & (inside > 4.6), np.maximum(raised, 0.6 + 3.0 * smooth(1.7, 0.8, rail)), raised)
        return raised, np.maximum(smooth(0.0, 0.7, np.minimum(end - cheek - 1.6, inside - 5.2)), 0.0)

    forge_button("button_main_hot" if hot else "button_main", width, height, 72.0, relief, 15.0, hot, clear=0.22, light=2.3, seed=3)


def signs():
    """What stands for each kind of gear on the stash's filters: plain shapes on the emblems' sheet, -50 to 50, y up."""
    helmet = E.cut(E.shape([(-29, -30), (-31, 4), (-25, 25), (-12, 39), (0, 44), (12, 39), (25, 25), (31, 4), (29, -30), (15, -43), (-15, -43)]),
                   E.stroke([(-19, 5), (-5, 0)], 9.0, 7.0), E.stroke([(19, 5), (5, 0)], 9.0, 7.0), E.shape([(-3.5, -4), (3.5, -4), (6, -46), (-6, -46)]))
    chest = E.cut(E.shape([(-15, 41), (-8, 31), (8, 31), (15, 41), (35, 31), (41, 8), (27, 3), (24, -14), (28, -41), (-28, -41), (-24, -14), (-27, 3), (-41, 8), (-35, 31)]),
                  E.stroke([(0, 30), (0, -13)], 3.6), E.stroke([(-26, -18), (26, -18)], 3.6))
    hand = [E.stroke([(x, -8), (x * 1.12, top)], 9.4, 8.0) for x, top in ((-15.5, 24), (-5.0, 35), (5.5, 37), (16.0, 29))]
    glove = hand + [E.shape([(-20, 2), (21, 2), (19, -17), (-17, -17)]), E.stroke([(18, -11), (33, 9)], 10.0, 8.0), E.shape([(-17, -23), (18, -23), (25, -44), (-24, -44)])]
    boot = E.cut(E.turned(E.boot(), 0, -8, -3, 1.06), E.stroke([(-26, 22), (4, 22)], 3.6))
    cloak = E.cut(E.shape([(-13, 34), (13, 34), (24, 18), (36, -36), (20, -44), (7, -37), (-7, -37), (-20, -44), (-36, -36), (-24, 18)]),
                  E.stroke([(-6, 20), (-13, -40)], 3.2), E.stroke([(6, 20), (13, -40)], 3.2))
    rune = E.cut(E.shape([(-20, 42), (14, 44), (29, 27), (31, -12), (21, -38), (-8, -44), (-27, -32), (-31, 8)]),
                 E.stroke([(-9, -27), (-9, 28)], 6.0), E.stroke([(-9, 16), (12, 2), (-9, -12)], 6.0))
    return {
        "all": [E.turned(E.shape([(-15, -15), (15, -15), (15, 15), (-15, 15)]), 0, dx, dy) for dx in (-20, 20) for dy in (-20, 20)],
        "weapon": E.blade(-45.0, 0, 0, 1.12), "helmet": [helmet], "chest": [chest], "gloves": glove, "boots": [boot],
        "cloak": [cloak, E.stroke([(-14, 41), (14, 41)], 8.0)],
        "trinket": [E.curve([(-29, 44), (-24, 16), (0, 0), (24, 16), (29, 44)], 5.5), E.drop(0, -22, 0.62)],
        "rune": [rune],
    }


def sign(kind, hot=False):
    """A filter: a small plate of dark glass with a kind of gear raised on it in iron; hot: both its groove and its sign burn."""
    side, room = 44.0, 6.0
    x, y = bench(side + 2 * room, side + 2 * room)
    inside = rectangle(x, y, side, side, 8.0)
    unit = 16.4 / 50.0
    shape = np.max([part(x / unit, y / unit) for part in signs()[kind]], axis=0) * unit
    raised = 0.6 + step(inside, 0.3, 3.0, 1.0) - step(inside, 2.2, 2.2, 0.8)
    round_top = np.sqrt(np.clip(1.0 - (1.0 - np.clip(shape / 1.7, 0.0, 1.0)) ** 2, 0.0, 1.0))
    height = raised + blur(np.where(shape > 0.0, 0.8 + 1.7 * round_top, 0.0).astype(np.float32), 0.3)
    on = smooth(-0.1, 0.3, shape).astype(np.float32)
    glass = smooth(3.4, 4.1, inside) * (1.0 - on)
    ember = None
    if hot:
        ember = 0.62 * smooth(1.0, 0.2, np.abs(inside - 2.7)) + 0.30 * on
    glow = np.exp(-((x ** 2 + y ** 2) / (side * 0.36) ** 2))
    picture = forge(height, (inside > 0.0).astype(np.float32), ember=ember, enamel=glass,
                    glaze=np.array(WINE, np.float32) * (0.5 + (2.6 if hot else 2.3) * glow)[..., None], bright=1.5, seed=20)
    if not hot:
        # The sign is rubbed paler than the plate's edge, so it reads at a glance.
        gray = picture[..., :3].max(axis=-1, keepdims=True)
        pale = np.clip(gray * np.array((1.75, 1.22, 1.02), np.float32), 0.0, 1.0)
        picture[..., :3] += (pale - picture[..., :3]) * on[..., None] * 0.85
    save("sign_%s%s" % (kind, "_hot" if hot else ""), glassy(shadowed(picture, 2.5, 0.85, 0.8), glass, 0.2), room=round(room / SCALE))


def plaque():
    """What a panel's name is written on, set into the top of its frame: deep glass in an iron edge, a pyramid at each end."""
    width, height = 330.0, 46.0

    def relief(x, y, inside):
        end = width / 2.0 - np.abs(x)
        point = 8.0 - np.abs(end - 19.0) - np.abs(y)
        raised = 0.6 + rims(inside) + np.maximum(np.minimum(point * 0.6, 3.0), 0.0)
        return raised, np.where(point > -0.5, 0.0, smooth(5.2, 5.9, inside))

    forge_button("plaque", width, height, 56.0, relief, 11.0, light=2.3, seed=13)


# --- Grounds -----------------------------------------------------------------------------------------

def canvas():
    """What panels are lined with: leather gone nearly black, lit low from the left. It tiles."""
    size = 512 * OVER
    line_ = (np.arange(size, dtype=np.float32) + 0.5) / size
    x, y = np.meshgrid(line_, line_)
    tile = 1.0 / 2.0
    hide = scanned(scan("brown_leather", "albedo"), x, -y, tile)
    bumps = scanned(scan("brown_leather", "nor_gl"), x, -y, tile) * 2.0 - 1.0
    rng = np.random.default_rng(11)
    big = look_up(clouds(rng, 2.4, 1.0, 10, 256), x, y)
    gray = hide.mean(axis=-1, keepdims=True)
    hide = gray * 0.70 + hide * 0.30
    light = np.clip(0.72 - 1.7 * bumps[..., 0] + 1.2 * bumps[..., 1], 0.03, 3.0)
    tone = np.array((2.30, 0.50, 0.46), np.float32) * (0.72 + 0.5 * big[..., None])
    lin = (hide / float(gray.mean())) ** 1.6 * light[..., None] * tone * 0.0088
    save("canvas", np.clip(lin, 0.0, 1.0) ** (1.0 / 2.2), tile=True)


def wash():
    """What an item lies on: a soft light from under it, for the game to tint with its rarity."""
    size = 128 * OVER
    line_ = (np.arange(size, dtype=np.float32) + 0.5) / size * 2.0 - 1.0
    x, y = np.meshgrid(line_, line_)
    rng = np.random.default_rng(17)
    haze = look_up(clouds(rng, 2.0, 1.0, 14, 256), x * 0.3 + 0.1, y * 0.3 + 0.6)
    alpha = smooth(1.35, 0.0, np.hypot(x, y * 0.98 - 0.12)) * (0.72 + 0.40 * haze)
    light = np.clip(0.62 + 0.45 * alpha, 0.0, 1.0)
    save("wash", np.concatenate([np.repeat((light * alpha)[..., None], 3, axis=2), alpha[..., None]], axis=-1).astype(np.float32))


def liquid():
    """What swirls in the glass of the health and the armor. It tiles."""
    size = 512 * OVER
    line_ = (np.arange(size, dtype=np.float32) + 0.5) / size
    x, y = np.meshgrid(line_, line_)
    rng = np.random.default_rng(31)
    big, fine = clouds(rng, 2.2, 1.0, 9, 512), clouds(rng, 1.8, 3.0, 60, 512)
    bend_x, bend_y = look_up(big, x, y) - 0.5, look_up(big, x + 0.4, y + 0.7) - 0.5
    bend_x, bend_y = bend_x + 0.4 * (look_up(big, x + 0.5 * bend_y, y) - 0.5), bend_y + 0.4 * (look_up(big, x, y + 0.5 * bend_x) - 0.5)
    value = look_up(big, x + 0.42 * bend_x, y + 0.42 * bend_y) * 0.62 + look_up(fine, x + 0.34 * bend_y, y + 0.34 * bend_x) * 0.38
    save("liquid", np.repeat(smooth(0.12, 0.88, value)[..., None], 3, axis=2).astype(np.float32), tile=True)


# --- Small things ------------------------------------------------------------------------------------

def line():
    """A rule: a thin rod, worn away toward both ends."""
    width, high = 512.0, 8.0
    x, y = bench(width, high)
    thick = 1.15 * smooth(0.0, 90.0, width / 2.0 - np.abs(x)) ** 0.5
    rod = np.sqrt(np.maximum(thick * thick - y * y, 0.0))
    knob = bead(np.hypot(x, y), 2.6)
    height = np.maximum(rod, knob)
    save("line", forge(height, (height > 0.05).astype(np.float32), bright=2.2, seed=5, samples=32), stretch=True)


def fill():
    """What fills a bar: light in frosted glass, brighter along its middle. White: the game tints it."""
    width, high = 256 * OVER, 24 * OVER
    x, y = np.meshgrid((np.arange(width, dtype=np.float32) + 0.5) / width, (np.arange(high, dtype=np.float32) + 0.5) / high * 2.0 - 1.0)
    haze = look_up(clouds(np.random.default_rng(9), 1.7, 1.0, 40, 256), x, y * 0.05 + 0.4)
    light = 0.50 + 0.30 * np.exp(-((y + 0.30) / 0.42) ** 2) + 0.24 * (haze - 0.5) - 0.24 * smooth(0.2, 1.0, y)
    save("fill", np.repeat(np.clip(light, 0.0, 1.0)[..., None], 3, axis=2).astype(np.float32))


def check(name, on):
    """A box to tick: iron round a hollow, empty or with a coal glowing in it."""
    side = 22.0
    x, y = bench(side + 6.0, side + 6.0)
    inside = rectangle(x, y, side, side, 2.0)
    height = step(inside, 0.2, 3.0, 0.9) - step(inside, 2.6, 3.4, 1.2)
    ember = None
    if on:
        coal = 1.0 - np.hypot(x, y) / 6.4 + 0.25 * (look_up(clouds(np.random.default_rng(2), 1.4, 2.0, 20, 128), x / 30.0, y / 30.0) - 0.5)
        height = height + smooth(0.0, 0.6, coal) * 2.6
        ember = smooth(0.0, 0.5, coal) * 0.95
    save(name, shadowed(forge(height, (inside > 0.0).astype(np.float32), ember=ember, bright=1.6, seed=9), 2.0, 0.8, 0.5))


def bead_():
    """What a slider is held by."""
    x, y = bench(20.0, 20.0)
    away = np.hypot(x, y)
    height = bead(away, 7.0) * 0.55 + np.where(np.abs(away - 5.0) < 0.9, -0.5, 0.0)
    save("bead", shadowed(forge(height, (away < 7.0).astype(np.float32), bright=2.0, seed=10), 2.0, 0.85, 0.6))


def kite(x, y, tip, base, wide, shoulder=0.62):
    """How far inside a slim blade a place is: from its tip to its base (places in px), widest a share shoulder of the way
    along; and how far from its ridge it is."""
    way = np.array(base, np.float32) - np.array(tip, np.float32)
    long = float(np.hypot(*way))
    way = way / long
    along = (x - tip[0]) * way[0] + (y - tip[1]) * way[1]
    across = np.abs(-(x - tip[0]) * way[1] + (y - tip[1]) * way[0])
    half = np.where(along < long * shoulder, along / (long * shoulder), (long - along) / (long * (1.0 - shoulder))) * wide / 2.0
    lean = min(wide / 2.0 / (long * shoulder), 1.0)
    return (half - across) * math.cos(math.atan(lean)), across


def pointer():
    """The mouse in the menus: a spearhead, its tip where it points, bound to the stub of its shaft."""
    side = 44.0
    x, y = bench(side, side)
    tip = (-side / 2.0 + 5.0, side / 2.0 - 5.0)
    turn = math.radians(-57.0)
    way = np.array((math.cos(turn), math.sin(turn)))
    inside, ridge = kite(x, y, tip, tuple(np.array(tip) + way * 27.0), 14.0, 0.70)
    blade = np.where(inside > 0.0, 0.8 + np.minimum(inside, 3.2) * 1.1 - 0.9 * smooth(1.5, 0.4, ridge), 0.0)
    along = (x - tip[0]) * way[0] + (y - tip[1]) * way[1]
    across = -(x - tip[0]) * way[1] + (y - tip[1]) * way[0]
    shaft = np.where((along > 20.0) & (along < 33.0), bead(across, 2.5), 0.0)
    bound = np.where((along > 23.0) & (along < 29.0) & (np.abs(across) < 3.2), bead(across, 3.3) + 0.5 * np.sin(along * math.pi), 0.0)
    height = np.maximum(np.maximum(blade, shaft + 0.6 * (shaft > 0.0)), bound)
    picture = forge(height, (height > 0.05).astype(np.float32), gold=smooth(0.2, 0.6, bound), bright=4.2, worn=1.3, seed=15, iron=GREY)
    picture[..., :3] = np.minimum(picture[..., :3] * 1.45, picture[..., 3:])
    save("pointer", shadowed(shadowed(picture, 0.8, 1.6), 2.4, 0.8, 0.8), spot=[round((tip[0] + side / 2.0) / SCALE), round((side / 2.0 - tip[1]) / SCALE)])


def aim(hot=False):
    """The mouse in a fight: four slim blades that point at what will be struck; hot, over an enemy: they close in and glow."""
    side = 44.0
    x, y = bench(side, side)
    height, inside = np.zeros_like(x), np.full_like(x, -9.0)
    near, far = (4.2, 14.5) if hot else (6.4, 16.0)
    for i in range(4):
        a = math.radians(45.0 + 90.0 * i)
        way = np.array((math.cos(a), math.sin(a)))
        within, _ridge = kite(x, y, tuple(way * near), tuple(way * far), 5.2, 0.66)
        inside = np.maximum(inside, within)
    height = np.where(inside > 0.0, 0.7 + np.minimum(inside, 1.7) * 1.2, 0.0)
    ember = smooth(0.0, 0.9, inside) * 0.85 if hot else None
    picture = forge(height, (inside > 0.0).astype(np.float32), ember=ember, bright=6.5, rust=0.3, worn=1.5, seed=16, iron=GREY)
    if not hot:
        picture[..., :3] = np.minimum(picture[..., :3] * 1.9 + 0.10 * picture[..., 3:], picture[..., 3:])
    save("aim_hot" if hot else "aim", shadowed(shadowed(picture, 0.8, 1.7), 2.2, 0.8), spot=[round(side / 2.0 / SCALE)] * 2)


# The hollows of the tree's medallions (px): how wide what lies in them is seen.
MEDALLIONS = {"medal_power": 27.0, "medal_rule": 18.0, "medal_bridge": 16.0, "medal_crown": 27.0}


def medallion(name):
    """A ring a picture or an emblem of the tree lies in: broad for a power, slim for a rule, square on its point for what
    grows between two boughs, and with a crown of plaitwork for the great ones at the top."""
    hole = MEDALLIONS[name]
    wide = {"medal_power": 6.6, "medal_rule": 4.4, "medal_bridge": 4.8, "medal_crown": 12.0}[name]
    whole = 2.0 * (hole + wide + 6.0)
    x, y = bench(whole, whole)
    if name == "medal_bridge":
        away = (np.abs(x) + np.abs(y)) / math.sqrt(2.0) * 1.12
    else:
        away = np.hypot(x, y)
    inside = hole + wide - away
    gold = None
    if name == "medal_crown":
        turn = np.arctan2(y, x) * (hole + wide / 2.0)
        plait = braid(turn, away - hole - wide / 2.0, 2.0 * math.pi * (hole + wide / 2.0) / 9.0, 2.5, 1.2)
        height = step(inside, 0.3, 3.2, 1.0) - step(inside, 2.0, 1.8, 0.8) + step(inside, wide - 2.6, 1.6, 0.9) - step(inside, wide - 0.8, 5.0, 1.2)
        height = height + np.where((inside > 2.0) & (inside < wide - 2.4), plait, 0.0)
        gold = np.where((inside > 2.0) & (inside < wide - 2.4), smooth(0.2, 0.8, plait), 0.0)
        # Four points, like a compass.
        for turn_ in range(4):
            a = turn_ * math.pi / 2.0 + math.pi / 4.0
            u, v = x * math.cos(a) + y * math.sin(a), np.abs(-x * math.sin(a) + y * math.cos(a))
            spike = np.minimum((hole + wide + 5.4 - u) * 0.62 - v, u - hole - 3.0)
            height = np.where(spike > 0.0, np.maximum(height, 1.2 + np.minimum(spike, 2.6) * 1.1), height)
            inside = np.maximum(inside, np.where(u > hole + 4.0, spike, -1.0))
    else:
        height = step(inside, 0.3, 3.4, 1.0) - step(inside, wide * 0.40, 1.3, 0.8) + step(inside, wide * 0.62, 0.8, 0.7) - step(inside, wide - 0.9, 4.6, 1.2)
        if name == "medal_power":
            notch = np.abs(((np.arctan2(y, x) / (2.0 * math.pi) * 24.0) % 1.0) - 0.5)
            height = height - np.where((inside > 0.6) & (inside < wide * 0.42), smooth(0.40, 0.47, notch) * 1.1, 0.0)
    cover = (inside > 0.0) & (away > hole - 0.4)
    save(name, shadowed(forge(height, cover.astype(np.float32), bright=1.35, seed=12), 3.0, 0.9, 1.0), hole=round(hole / SCALE))


PIECES = {
    "panel_frame": panel_frame, "boss": boss, "plaque": plaque, "card_frame": card_frame, "slot_frame": slot_frame, "bar_frame": bar_frame,
    "button": button, "button_hot": lambda: button(True), "button_main": button_main, "button_main_hot": lambda: button_main(True),
    "canvas": canvas, "wash": wash, "liquid": liquid, "line": line, "fill": fill,
    "check_off": lambda: check("check_off", False), "check_on": lambda: check("check_on", True), "bead": bead_,
    "pointer": pointer, "aim": aim, "aim_hot": lambda: aim(True),
    **{name: (lambda name=name: medallion(name)) for name in MEDALLIONS},
    **{"sign_%s%s" % (kind, "_hot" if hot else ""): (lambda kind=kind, hot=hot: sign(kind, hot)) for kind in signs() for hot in (False, True)},
}


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    for name in args or list(PIECES):
        PIECES[name]()


if __name__ == "__main__":
    main()
