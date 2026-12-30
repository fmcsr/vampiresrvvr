"""The HUD's bar, in two pieces that stand in the lower corners of the screen and leave its middle to the fight. Each comes
down toward the middle in steps: a glass in a thin ring, then what's big, then what's small. On the left health, the roll and
the dash, the potions and the bag; on the right armor, the weapon's special move, the powers. Made like the buttons of the
menus: dark glass in a thin double edge of red iron. What goes where is written into the kit's manifest (HudBar reads it).

  Blender --background --factory-startup --python art/blender/hud_bar.py -- [piece ...]
"""
import math
import os
import sys

import numpy as np

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import ui_kit as K  # noqa: E402
from brush import clouds, look_up, shown, smooth  # noqa: E402
from smithy import FIRE, MOON, WINE, bench, forge, glassy, shadowed, step  # noqa: E402

BIG = 66.0
SMALL = 48.0
# From the glass inward: how many big slots, how many small ones, how big those are, and the gap between two big ones, from
# the big ones to the small ones, and between two small ones (px on the game's screen).
PIECES = {
    "hud_left": (2, 2, SMALL, (20.0, 38.0, 22.0)),
    "hud_right": (1, 4, SMALL, (0.0, 26.0, 8.0)),
    # Dev mode (temporary): every power in one row.
    "hud_right_dev": (1, 17, 38.0, (0.0, 24.0, 6.0)),
}
# The slots stand on this height (the game frames their pictures), their keys are written under it (from, to).
FLOOR = 25.0
KEYS = (6.0, 22.0)
# How far the plate reaches over its slots, and past the last one.
OVER = 12.0
# The glasses: how wide the hole they're seen through is, and how thin the ring round it.
HOLE = 60.0
RING = 6.4
CUT = 11.0
MARGIN = 10.0


def cut(a, b, corner):
    """How far inside the corner of two edges a place is, a and b px in from them, with the corner cut off."""
    return np.minimum(np.minimum(a, b), (a + b - corner) / math.sqrt(2.0))


def piece(name):
    """Forges one piece; places are measured from its outer end, aside, and from the foot of the screen, up."""
    left = name == "hud_left"
    bigs, smalls, small, (gap_big, gap_step, gap_small) = PIECES[name]
    outside = HOLE + RING
    orb, orb_y = MARGIN + outside, outside + 4.0
    begin = orb + outside + 9.0
    slots, at = [], begin
    for i in range(bigs):
        slots.append((at + BIG / 2.0, BIG))
        at += BIG + (gap_big if i < bigs - 1 else 0.0)
    # (The first step ends as close past the last big one as it reaches over it.)
    ends = at + min(gap_step / 2.0, OVER)
    at += gap_step
    for i in range(smalls):
        slots.append((at + small / 2.0, small))
        at += small + (gap_small if i < smalls - 1 else 0.0)
    end = at + OVER
    high, low = FLOOR + BIG + OVER, FLOOR + small + OVER
    width = 2.0 * math.ceil((end + MARGIN) / 2.0)
    tall = 2.0 * math.ceil((orb_y + outside + MARGIN) / 2.0)
    x, y = bench(width, tall)
    up = y + tall / 2.0
    aside = x + width / 2.0 if left else width / 2.0 - x

    # The plate: two steps, their corners cut off, the outer end under the glass; its foot is the foot of the screen.
    inside = np.maximum(cut(ends - aside, high - up, CUT), cut(end - aside, low - up, CUT))
    inside = np.where(aside > orb, np.minimum(inside, up + 6.0), -1.0)
    height = 0.6 + K.rims(inside)
    enamel = smooth(5.2, 5.9, inside)

    # The ring of the glass, with a gap of shadow between it and the plate.
    away = np.hypot(aside - orb, up - orb_y)
    ring = outside - away
    held = 2.4 + step(ring, 0.2, 3.4, 0.9) - step(ring, 2.5, 2.2, 0.7) + step(ring, 3.7, 1.6, 0.6) - step(ring, RING - 1.0, 3.0, 0.8)
    height = np.where(ring > -2.2, 0.0, height)
    enamel = np.where(ring > -2.2, 0.0, enamel)
    height = np.where(ring > 0.0, held, height)
    cover = ((inside > 0.0) | (ring > 0.0)) & (away > HOLE - 0.4)

    glow = 0.45 + 2.1 * np.exp(-(((up - FLOOR - small * 0.45) / 26.0) ** 2)) * smooth(0.0, 40.0, inside)
    picture = forge(height, cover.astype(np.float32), enamel=enamel, glaze=np.array(WINE, np.float32) * glow[..., None], bright=1.15, seed=14, samples=64)
    glass(picture, away / HOLE, (aside - orb) * (1.0 if left else -1.0) / HOLE, (up - orb_y) / HOLE)
    picture = glassy(shadowed(picture, 6.0, 0.85, 0.0), enamel, 0.26)

    px = 1.0 / K.SCALE

    def spot(at_, height_):
        return [round((at_ if left else width - at_) * px, 1), round((tall - height_) * px, 1)]

    K.save(name, picture, hole=round(HOLE * px), orb=spot(orb, orb_y),
           slots=[[*spot(at_, FLOOR + size / 2.0), round(size * px)] for at_, size in (slots if left else slots[::-1])],
           keys=[round((tall - edge) * px, 1) for edge in reversed(KEYS)])


def glass(picture, away, x, y):
    """The front of the glasses, over the liquid the game fills them with: it darkens toward its edge, where the fire and the
    moon glide along it. x, y: places in a glass, -1 to 1."""
    turn = np.arctan2(y, x)
    smear = look_up(clouds(np.random.default_rng(21), 1.5, 2.0, 40, 256), turn * 0.16, away * 0.30)
    light = np.zeros((*away.shape, 3), np.float32)
    for toward, wide, at, thick, tint, strong in ((2.25, 0.95, 0.875, 0.050, FIRE[1], 0.26), (-0.85, 0.80, 0.91, 0.040, MOON[1], 0.12)):
        off = np.abs((turn - toward + math.pi) % (2.0 * math.pi) - math.pi)
        # A crescent: thickest in its middle, running out to both sides.
        full = thick * np.sqrt(np.clip(1.0 - (off / wide) ** 2, 0.0, 1.0))
        shine = smooth(full + 0.012, full * 0.25, np.abs(away - at)) * smooth(wide, wide * 0.3, off)
        light += (shine * strong * (0.45 + 0.75 * smear))[..., None] * np.array(tint, np.float32)
    seen = shown(np.clip(light, 0.0, 1.0))
    edge = smooth(0.62, 1.0, away)
    dark = np.clip(0.80 * edge ** 1.6 + 0.30 * smooth(0.2, -1.0, y) * smooth(0.2, 1.0, away), 0.0, 0.92)
    # (The light covers a little of what's behind it, as a gleam does.)
    alpha = 1.0 - (1.0 - dark) * (1.0 - 0.55 * seen.max(axis=-1))
    room = (1.0 - picture[..., 3]) * smooth(1.0, 0.985, away)
    picture[..., :3] += seen * room[..., None]
    picture[..., 3] += alpha * room


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    for name in args or list(PIECES):
        piece(name)


if __name__ == "__main__":
    main()
