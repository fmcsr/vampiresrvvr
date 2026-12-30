"""The hero's moves. Most are made here, key by key (posing.py turns the keys into poses): how he stands and
runs in eight directions with each weapon, each weapon's chain of three strikes and its special move, the
bow shot and the casts. A few still come from the Universal Animation Library. hero.py calls build() when it
exports the model; the clips go into models/hero/hero.gltf under the game's names.

Everything is in the model's own space: r = its right, f = ahead, u = up, angles in degrees, seconds at
the hero's base speed. See posing.py for what each channel means.
"""
import json
import math
import os

import bpy
from mathutils import Vector

import posing as X
from posing import curves

FPS = 60
# The game shows the hero this much bigger (HeroLook.SCALE) and moves it at this speed (m/s).
SCALE = 2.0 / 1.82
RUN_SPEED = 6.5
HEADINGS = {"Run_F": 0, "Run_FL": 45, "Run_L": 90, "Run_BL": 135, "Run_B": 180, "Run_BR": -135, "Run_R": -90, "Run_FR": -45}

# Clips taken from the library: game name: library clip.
CLIPS = {"Death": "Death01", "Roll": "Roll"}
# Clips played backward: the roll back, for a roll away from where the hero faces.
REVERSED = {"Roll_Back": "Roll"}


def ramp(x, points):
    """A smooth curve through points [(x, y), ...] (posing.curves' cubic)."""
    xs, ys = [p[0] for p in points], [p[1] for p in points]
    return X._hermite(x, xs, ys, X._tangents(xs, ys, False, 0.0), False, 0.0)


def wrap(angle):
    return (angle + 180.0) % 360.0 - 180.0


# --- Standing and running ----------------------------------------------------------------------------

# The sword's guard: side on, weight low, the hand by his right hip and the sword up before him, its point at the
# enemy's throat. The moves every weapon shares (a cast, a leap) start from it and end in it, unless the game goes on
# into the guard of the weapon in hand first (SETTLE).
GUARD = {
    "hips": (0.01, -0.03, -0.075), "hips_rot": (-24, 5, 0), "chest": (-28, 7, 1), "head": (0, 3, 0),
    "arm_r": (-30, -54, 0.70), "elbow_r": 6, "blade": (6, 34), "arm_l": (30, -50, 0.60), "elbow_l": 0, "fist_l": 0.55,
    "hand_l_on": 0, "over": 0, "loose": 0, "grip": 0, "grip_at": -0.1,
    "foot_l": (-0.12, 0.20, 4), "foot_r": (0.17, -0.22, -46), "heel_r": 8, "heel_l": 0, "lift_r": 0, "lift_l": 0,
    "blade_l": (0, 30), "blade_l_on": 0,
}
# The axes, one in each hand: weight low and broad on his feet, the left one ahead of him, the right one drawn back and up
# by his shoulder.
AXE_GUARD = {
    **GUARD, "hips": (0.0, -0.03, -0.115), "hips_rot": (-20, 6, 0), "chest": (-24, 10, -1), "head": (2, 2, 0),
    "arm_r": (-58, -26, 0.68), "elbow_r": 10, "blade": (-14, 62), "arm_l": (14, -34, 0.68), "elbow_l": 8, "fist_l": 1,
    "blade_l": (-22, 44), "blade_l_on": 1, "foot_l": (-0.17, 0.23, 8), "foot_r": (0.21, -0.22, -46), "heel_r": 8,
}
# The daggers, one in each hand: crouched and nearly square on, the left one ahead, the right one low by the hip.
DAGGERS_GUARD = {
    **GUARD, "hips": (0.0, -0.01, -0.145), "hips_rot": (-12, 9, 0), "chest": (-14, 17, 0), "head": (0, 0, 0),
    "arm_r": (-38, -52, 0.68), "elbow_r": 14, "blade": (12, 30), "arm_l": (16, -34, 0.70), "elbow_l": 10, "fist_l": 1,
    "blade_l": (-30, 46), "blade_l_on": 1, "foot_l": (-0.17, 0.22, 12), "foot_r": (0.21, -0.22, -44), "heel_r": 14,
}
# The spear, level at the hip and pointing at the enemy: turned well to the side, the left hand ahead on the haft.
SPEAR_GUARD = {
    **GUARD, "hips": (0.02, -0.03, -0.11), "hips_rot": (-36, 5, 0), "chest": (-46, 8, 0), "head": (4, 3, 0),
    "arm_r": (-128, -62, 0.72), "elbow_r": 0, "blade": (6, 5), "grip": 1, "grip_at": 0.40, "fist_l": 1, "arm_l": (0, -40, 0.8),
    "foot_l": (-0.10, 0.27, 2), "foot_r": (0.17, -0.27, -58), "heel_r": 0,
}
GUARDS = {"Sword": GUARD, "Axe": AXE_GUARD, "Daggers": DAGGERS_GUARD, "Spear": SPEAR_GUARD}
# Breathing out and in while he stands: what moves, on top of the guard.
IDLE = {
    "Sword": ({"hips": (0.018, -0.035, -0.084), "chest": (-29, 9, 1.5), "head": (0, 2, 0), "arm_r": (-31, -52, 0.71), "blade": (8, 37), "arm_l": (31, -48, 0.61)},
              {"hips": (-0.004, -0.024, -0.072), "chest": (-27, 6, 0), "arm_r": (-29, -55, 0.695), "blade": (4, 32), "arm_l": (29, -51, 0.595)}),
    "Axe": ({"hips": (0.020, -0.036, -0.127), "chest": (-26, 12, 0), "head": (4, 1, 0), "arm_r": (-60, -24, 0.69), "blade": (-18, 66), "arm_l": (12, -32, 0.70), "blade_l": (-26, 49)},
            {"hips": (-0.012, -0.024, -0.107), "chest": (-22, 8, -2), "head": (0, 3, 0), "arm_r": (-56, -28, 0.67), "blade": (-10, 58), "arm_l": (16, -37, 0.66), "blade_l": (-18, 39)}),
    "Daggers": ({"hips": (0.022, -0.016, -0.158), "chest": (-17, 19, 1), "head": (2, -2, 0), "arm_r": (-40, -50, 0.69), "blade": (16, 34), "arm_l": (14, -32, 0.72), "blade_l": (-34, 50)},
                {"hips": (-0.016, -0.004, -0.138), "chest": (-11, 16, -1), "head": (-2, 1, 0), "arm_r": (-36, -54, 0.67), "blade": (8, 27), "arm_l": (18, -37, 0.68), "blade_l": (-26, 42)}),
    "Spear": ({"hips": (0.030, -0.036, -0.120), "chest": (-47, 10, 1), "head": (4, 2, 0), "arm_r": (-128, -60, 0.73), "blade": (5, 7)},
              {"hips": (0.004, -0.022, -0.106), "chest": (-45, 7, 0), "head": (4, 4, 0), "arm_r": (-128, -64, 0.715), "blade": (7, 3)}),
}


# At rest, in the camp and the inventory: he stands up straight and at his ease, showing what he's armed with. The
# sword stands on its point before him, turned over in his hands, one axe lies on his shoulder and the other hangs in
# his left hand, the daggers hang in both, and the spear stands by his side. He holds the sword nearer to its pommel than he fights with it, and the
# spear nearer to its point (m); the game puts the weapon in his hand that way (HeroLook.stand()).
SWORD_UP, SPEAR_UP = 0.05, 0.56
RESTING = {
    **GUARD, "hips": (0.012, 0.0, -0.012), "hips_rot": (-6, 0, 0), "chest": (-6, -2, 0), "head": (0, 2, 0), "elbow_l": 0, "fist_l": 0.35,
    "foot_l": (-0.15, 0.05, 16), "foot_r": (0.15, -0.03, -20), "heel_r": 0,
}
RESTS = {
    "Sword": {**RESTING, "hips": (0.0, -0.01, -0.035), "hips_rot": (0, 1, 0), "chest": (0, 5, 0), "head": (0, 0, 0), "arm_r": (34, -60, 0.985), "elbow_r": 0, "blade": (0, -87),
              "over": 1, "grip": 1, "grip_at": -0.10, "arm_l": (-20, -50, 0.8), "foot_l": (-0.21, 0.02, 22), "foot_r": (0.21, 0.0, -22)},
    "Axe": {**RESTING, "arm_r": (4, -24, 0.52), "elbow_r": -6, "blade": (-150, 34), "arm_l": (66, -73, 0.92), "elbow_l": 10, "blade_l": (22, -44),
            "blade_l_on": 1, "fist_l": 1},
    "Daggers": {**RESTING, "arm_r": (-62, -72, 0.92), "elbow_r": 10, "blade": (-24, -30), "arm_l": (62, -72, 0.92), "elbow_l": 10, "blade_l": (24, -30), "blade_l_on": 1, "fist_l": 1},
    "Spear": {**RESTING, "arm_r": (-46, -26, 0.66), "elbow_r": 0, "blade": (0, 89), "arm_l": (76, -76, 0.93)},
}
# Breathing in, and the weight going from one leg to the other: what moves, on top of that.
REST_SECONDS = 5.2


def rest_keys(kind):
    """Two slow breaths, one with his weight on each leg."""
    at_ease = RESTS[kind]
    keys = [(0.0, at_ease)]
    for time, breath, onto in ((1.2, 1.0, 0.5), (2.6, 0.0, 1.0), (3.8, 1.0, 0.2)):
        moved = {}
        r, f, u = at_ease["hips"]
        moved["hips"] = (r + 0.016 * onto, f, u + 0.004 * breath - 0.004 * onto)
        yaw, pitch, roll = at_ease["hips_rot"]
        moved["hips_rot"] = (yaw - 1.5 * onto, pitch, roll - 1.6 * onto)
        yaw, pitch, roll = at_ease["chest"]
        moved["chest"] = (yaw + 1.0 * onto, pitch - 2.2 * breath, roll + 1.0 * onto)
        yaw, pitch, roll = at_ease["head"]
        moved["head"] = (yaw + 5.0 * (onto - 0.5) * (1.0 - breath), pitch - 1.0 * breath, roll)
        for arm in ("arm_r", "arm_l"):
            azimuth, elevation, reach = at_ease[arm]
            moved[arm] = (azimuth, elevation + 1.0 * breath, reach)
        keys.append((time, moved))
    return keys + [(REST_SECONDS, at_ease)], REST_SECONDS


def clip_of(kind, name):
    """The game's name of how he stands or runs with a weapon: the sword's have no prefix."""
    return name if kind == "Sword" else "%s_%s" % (kind, name)


def idle_keys(kind="Sword"):
    """Slow breath and a shift of the weight; the weapon drifts a little."""
    breath, sway = IDLE[kind]
    return [(0.0, GUARDS[kind]), (0.9, breath), (1.9, sway), (2.8, GUARDS[kind])], 2.8


# What the arms do in the run with each weapon: carry(values, turned, lead, bob, back) sets it. turned: which way
# the chest faces; lead: + when the right foot is ahead; bob: up and down; back: going backward.

def carry_sword(values, turned, lead, bob, back):
    """It trails low behind on the right, swept out so the wrist holds it without wringing; the left arm pumps."""
    values["arm_r"] = (-146.0 + turned * 0.6 - 5.0 * lead, -47.0 + 4.0 * bob, 0.90)
    values["blade"] = (-130.0 + turned * 0.5 - 7.0 * lead, -13.0 - 4.0 * bob)
    values["elbow_r"] = (40.0,)
    values["arm_l"] = (-12.0 + turned, -76.0 + 47.0 * lead * (0.75 if back else 1.0), 0.63 - 0.05 * lead)
    values["elbow_l"] = (0.0,)
    values["fist_l"] = (0.85,)


def carry_axe(values, turned, lead, bob, back):
    """One in each fist, heads up and ahead, the arms swinging wide and heavy against the legs."""
    swing = lead * (0.6 if back else 1.0)
    for arm, blade, elbow, side, ahead in (("arm_r", "blade", "elbow_r", -1.0, -swing), ("arm_l", "blade_l", "elbow_l", 1.0, swing)):
        values[arm] = (side * (30.0 - 14.0 * ahead) + turned, -56.0 + 24.0 * ahead + 2.0 * bob, 0.76)
        values[blade] = (side * (12.0 - 12.0 * ahead) + turned, 30.0 + 22.0 * ahead - 3.0 * bob)
        values[elbow] = (16.0,)
    values["blade_l_on"] = (1.0,)
    values["fist_l"] = (1.0,)


def carry_daggers(values, turned, lead, bob, back):
    """Both arms bent and pumping against the legs, the points up and ahead, ready to cut."""
    swing = lead * (0.6 if back else 1.0)
    for arm, blade, elbow, side, ahead in (("arm_r", "blade", "elbow_r", -1.0, -swing), ("arm_l", "blade_l", "elbow_l", 1.0, swing)):
        values[arm] = (side * (16.0 - 10.0 * ahead) + turned, -50.0 + 27.0 * ahead + 2.0 * bob, 0.70)
        values[blade] = (side * (4.0 - 10.0 * ahead) + turned, 42.0 + 22.0 * ahead - 3.0 * bob)
        values[elbow] = (14.0,)
    values["blade_l_on"] = (1.0,)
    values["fist_l"] = (1.0,)


def carry_spear(values, turned, lead, bob, _back):
    """Level at his right hip, its point on the enemy whichever way he runs."""
    values["arm_r"] = (-112.0 + turned, -62.0 + 2.0 * bob, 0.72)
    values["elbow_r"] = (0.0,)
    values["blade"] = (7.0 - 1.5 * lead, 6.0 - 2.5 * bob)
    values["grip"], values["grip_at"] = (1.0,), (0.36,)
    values["fist_l"] = (1.0,)


# carry, how much of the shoulders' swing is left with the hands full, how far they stay turned to the weapon's
# side, how much deeper he runs (m) and how much farther he leans (degrees).
CARRY = {"Sword": (carry_sword, 1.0, 0.0, 0.0, 0.0), "Axe": (carry_axe, 0.95, 0.0, -0.02, 4.0), "Daggers": (carry_daggers, 0.8, 0.0, -0.035, 7.0),
         "Spear": (carry_spear, 0.3, -34.0, -0.02, 0.0)}


def run_pose(phase, heading, seconds, kind="Sword"):
    """The run at phase (0..1, the right foot landing at 0) going heading degrees left of where the hero
    faces, with a weapon of that kind. The hips turn half way toward it, the chest a little, the head not at
    all; the feet travel along the way it goes. Going back, the legs step backward under hips turned half way
    from there."""
    carry, sways, aside, deeper, leans = CARRY[kind]
    speed = RUN_SPEED / SCALE
    back = abs(heading) > 100
    share = abs(math.sin(math.radians(heading)))
    hips_yaw = wrap(heading - 180.0) * 0.5 if back else heading * 0.5
    chest_yaw = hips_yaw * 0.4 + aside
    # The way it goes and the way across it (to its left), as (r, f).
    h = math.radians(heading)
    along, across = (-math.sin(h), math.cos(h)), (-math.cos(h), -math.sin(h))
    # Where a foot lands and leaves the ground, ahead of the hips along the way it goes.
    land, leave = (0.36, -0.50) if not back else (0.40, -0.36)
    land, leave = land + 0.03 * share * (not back), leave + 0.10 * share * (not back)
    down = (land - leave) / (speed * seconds)
    lift = 1.0 if not back else 0.62
    lift *= 1.0 - 0.2 * share
    values = dict(X.DEFAULTS)
    feet = {}
    for side, offset in (("r", 0.0), ("l", 0.5)):
        p = (phase + offset) % 1.0
        out = 1.0 if side == "r" else -1.0
        # The hip's place across the way it goes: the feet run on a narrower track.
        y = math.radians(hips_yaw)
        hip = (0.089 * out * math.cos(y), 0.089 * out * math.sin(y))
        track = hip[0] * across[0] + hip[1] * across[1]
        track *= 0.55 + 0.45 * share
        if p < down:
            s = p / down
            a = land + (leave - land) * s
            raised = 0.0
            heel = ramp(s, [(0, -5), (0.16, 0), (0.42, 2), (0.72, 24), (1, 60)]) if not back else ramp(
                    s, [(0, 38), (0.3, 12), (0.6, 0), (1, -6)])
        else:
            s = (p - down) / (1.0 - down)
            if not back:
                a = ramp(s, [(0, leave), (0.1, leave - 0.07), (0.34, -0.33), (0.56, 0.10), (0.78, land + 0.13), (0.92, land + 0.10), (1, land)])
                raised = lift * ramp(s, [(0, 0), (0.12, 0.09), (0.34, 0.29), (0.56, 0.25), (0.78, 0.12), (0.93, 0.025), (1, 0)])
                heel = ramp(s, [(0, 60), (0.12, 78), (0.34, 92), (0.56, 58), (0.78, 16), (0.93, -7), (1, -5)])
            else:
                a = ramp(s, [(0, leave), (0.1, leave - 0.05), (0.5, 0.02), (0.85, land + 0.06), (1, land)])
                raised = lift * ramp(s, [(0, 0), (0.25, 0.13), (0.5, 0.21), (0.8, 0.10), (1, 0)])
                heel = ramp(s, [(0, -6), (0.25, 10), (0.55, 34), (0.85, 48), (1, 38)])
        toe = hips_yaw + 0.4 * (wrap(heading - (180.0 if back else 0.0)) - hips_yaw)
        values["foot_" + side] = (along[0] * a + across[0] * track, along[1] * a + across[1] * track, toe)
        values["lift_" + side] = (raised,)
        values["heel_" + side] = (heel,)
        feet[side] = a
    # Lowest just after a foot lands, highest in the air between two.
    air = (down + 0.5) * 0.5
    bob = math.cos(4.0 * math.pi * (phase - air))
    # + when the right foot is ahead.
    lead = (feet["r"] - feet["l"]) / 0.86
    onto_right = math.cos(2.0 * math.pi * (phase - down * 0.5))
    low = -0.088 if not back else -0.105
    values["hips"] = (0.014 * onto_right, 0.0, low + deeper + (0.030 if not back else 0.018) * bob)
    lean = (15.0 if not back else -1.0) - 4.0 * share * (not back) + leans
    swing = 9.0 * (1.0 if not back else -0.7)
    pelvis_yaw = hips_yaw + swing * lead * (1.0 - 0.4 * share)
    turned = chest_yaw - swing * 1.25 * lead * (1.0 - 0.3 * share) * sways
    away = math.radians(heading - pelvis_yaw)
    values["hips_rot"] = (pelvis_yaw, lean * 0.55 * math.cos(away) + 3.0, -lean * 0.55 * math.sin(away) - 3.5 * onto_right)
    away = math.radians(heading - turned)
    values["chest"] = (turned, lean * math.cos(away) + 2.0 + 1.5 * bob, -lean * math.sin(away) + 2.0 * onto_right)
    values["head"] = (0.0, 5.0 - bob, 0.0)
    carry(values, turned, lead, bob, back)
    return values


# --- Strikes -----------------------------------------------------------------------------------------

# A weapon's three strikes are one movement that never stops: each cut runs on into the wind-up of the next, and the
# last one's into the first's, so a held attack flows. chain() makes each strike's clip out of its stretch of that:
# its pose at a time ("sample"); when it lands ("hit"), when the next one follows ("next") and when he's back in his
# guard if none does ("end"); the blade's fast stretch, for its trail ("trail"); how far the hero steps into it when he
# stands ("step", m in the game); which hands' weapons cut ("hands", "r", "l" or both); a thrust, and how much of
# the weapon's arc it takes in and how much farther than its reach it goes ("arc", "reach").
STRIKES = {}
# What a hand has been doing for so long (s) before a strike starts still tells on it (posing.Rig.solve()'s memory).
LEAD = 0.4
# How long (s) before and after a cut his wrists are on their way to and from giving way to the blade.
LOOSENING, FIRMING = 0.05, 0.08
# A chain let go swings on for about so long (s) as he comes back to his guard.
SWINGING_OUT = 0.07


def chain(kind, strikes, round_him=None):
    """A weapon's chain. strikes: for each a dict of the above and its keys, in seconds from its start. round_him: how
    many whole turns to the left a channel has made (its azimuth) when the chain comes round to its start again."""
    keys, cuts, starts, whole = [], [], [], 0.0
    for s in strikes:
        starts.append(whole)
        keys += [(whole + time, values) for time, values in s["keys"]]
        cuts.append((whole + s["trail"][0], whole + s["trail"][1]))
        whole += s["next"]
    keys = loosened(keys, cuts)
    # It closes on itself: every channel's first key comes once more a whole chain later.
    seen = {}
    for time, values in keys:
        for channel, value in values.items():
            seen.setdefault(channel, (time, value))
    for channel, (time, value) in seen.items():
        turns = (round_him or {}).get(channel, 0)
        keys.append((time + whole, {channel: (value[0] + 360.0 * turns,) + tuple(value[1:]) if turns else value}))
    flow = curves(sorted(keys, key=lambda key: key[0]), whole, True)
    for index, (s, start) in enumerate(zip(strikes, starts)):
        facts = {"step": 0.25, "hands": "r", "thrust": False, "arc": 1.0, "reach": 1.0}
        facts.update({key: value for key, value in s.items() if key != "keys"})
        facts["sample"] = let_go(lambda t, start=start: flow(start + t), s["next"], s["end"], GUARDS[kind])
        STRIKES["%s_%d" % (kind, index + 1)] = facts


def let_go(flow, at, end, guard):
    """flow(time) up to `at`; from there it swings out and settles into the guard by end."""
    guard = full(guard)
    here, before = flow(at), flow(at - 0.002)

    def sample(t):
        if t <= at:
            return flow(t)
        swung = SWINGING_OUT * (1.0 - math.exp((at - t) / SWINGING_OUT))
        share = min((t - at) / (end - at), 1.0)
        share = share * share * share * (10.0 - 15.0 * share + 6.0 * share * share)
        values = {}
        for channel, rest in guard.items():
            row = []
            for k, (x, y, to) in enumerate(zip(here[channel], before[channel], rest)):
                if k == 0 and channel in ("arm_r", "arm_l", "blade", "blade_l"):
                    to = x + wrap(to - x)
                row.append((x + (x - y) / 0.002 * swung) * (1.0 - share) + to * share)
            values[channel] = tuple(row)
        return values
    return sample


def loosened(keys, cuts):
    """keys, with the wrists giving way to the weapon's swing while it cuts, from the first to the second time of
    each of cuts: too quick to be seen, and the blade goes where it's meant to."""
    keys = [(time, {channel: value for channel, value in values.items() if channel != "loose"}) for time, values in keys]
    end = keys[-1][0]
    points = [(0.0, 0.0)]
    for start, stop in cuts:
        for time, loose in ((start - LOOSENING, 0.0), (start, 1.0), (stop, 1.0), (stop + FIRMING, 0.0)):
            if points[-1][0] + 0.001 < time < end:
                points.append((time, loose))
    points.append((end, 0.0))
    return sorted(keys + [(time, {"loose": loose}) for time, loose in points], key=lambda key: key[0])


def mirrored(values):
    """A pose's values with left and right changed over."""
    flat = {"hips": (-1, 1, 1), "hips_rot": (-1, 1, -1), "chest": (-1, 1, -1), "head": (-1, 1, -1), "arm": (-1, 1, 1), "blade": (-1, 1), "blade_l": (-1, 1), "foot": (-1, 1, -1)}
    swap = {"arm_r": "arm_l", "elbow_r": "elbow_l", "blade": "blade_l", "foot_r": "foot_l", "heel_r": "heel_l", "lift_r": "lift_l"}
    swap.update({b: a for a, b in list(swap.items())})
    result = {}
    for channel, value in values.items():
        signs = flat.get(channel) or flat.get(channel.split("_")[0])
        result[swap.get(channel, channel)] = tuple(s * v for s, v in zip(signs, value)) if signs and isinstance(value, tuple) else value
    return result


def back_to_guard(keys, end, kind="Sword"):
    """keys, ending in the guard of a weapon of that kind: its angles taken the short way round from the last
    ones."""
    guard = dict(GUARDS[kind])
    for channel in ("blade", "blade_l", "arm_r", "arm_l"):
        last = [values[channel] for _time, values in keys if channel in values]
        if last:
            azimuth = guard[channel][0]
            guard[channel] = (last[-1][0] + wrap(azimuth - last[-1][0]),) + tuple(guard[channel][1:])
    return keys + [(end, guard)]


def full(values):
    """A pose's values with the channels it leaves out at rest, each a tuple."""
    return {channel: value if isinstance(value, tuple) else (float(value),) for channel, value in {**X.DEFAULTS, **values}.items()}


# The sword: a cut down from the right shoulder, one down from the left, the blade rolling over by his shoulder in
# between, and a wide two-handed sweep with a long lunge, which carries it on over his head to the right shoulder again.
chain("Sword", [
    {"hit": 0.130, "next": 0.395, "end": 0.80, "trail": (0.075, 0.225), "step": 0.32, "keys": [
        (0.030, {"chest": (-50, 1, 5), "hips_rot": (-29, 3, 0), "hips": (0.03, -0.07, -0.095), "head": (2, 3, 0), "arm_r": (-102, 30, 0.80), "elbow_r": 0, "blade": (-172, 52),
                 "arm_l": (8, -16, 0.80), "elbow_l": 0, "fist_l": 0.3, "grip": 0, "grip_at": -0.1, "foot_l": (-0.12, 0.18, 6), "heel_l": 0, "lift_l": 0,
                 "foot_r": (0.16, -0.20, -30), "lift_r": 0.04, "heel_r": 40}),
        (0.104, {"chest": (-16, 9, 1), "hips_rot": (2, 6, 0), "hips": (0.0, 0.04, -0.10), "arm_r": (-42, 14, 0.95), "blade": (-78, 17), "arm_l": (40, -34, 0.62),
                 "foot_r": (0.11, 0.16, -14), "lift_r": 0.05, "heel_r": 8}),
        (0.130, {"chest": (4, 12, -2), "hips_rot": (12, 7, 0), "arm_r": (-2, -2, 0.99), "blade": (-20, -4), "foot_r": (0.10, 0.30, -8), "lift_r": 0, "heel_r": 0, "heel_l": 18}),
        (0.156, {"chest": (21, 14, -4), "hips_rot": (19, 8, 0), "hips": (-0.02, 0.09, -0.115), "arm_r": (38, -14, 0.97), "blade": (42, -18), "arm_l": (92, -46, 0.58)}),
        (0.198, {"chest": (36, 14, -5), "hips_rot": (25, 8, 0), "arm_r": (66, -23, 0.87), "blade": (104, -25)}),
        (0.262, {"chest": (47, 11, -5), "hips_rot": (29, 7, 0), "hips": (-0.03, 0.09, -0.12), "arm_r": (86, -14, 0.72), "blade": (148, -10), "arm_l": (124, -44, 0.60),
                 "foot_l": (-0.13, -0.16, 22), "heel_l": 34}),
        (0.330, {"chest": (55, 6, -4), "hips_rot": (33, 5, 0), "arm_r": (95, 8, 0.62), "blade": (172, 26), "foot_r": (0.10, 0.27, -8)}),
        (0.392, {"chest": (55, 2, -3), "hips_rot": (33, 4, 0), "hips": (-0.03, 0.02, -0.105), "arm_r": (90, 28, 0.62), "blade": (176, 55), "arm_l": (104, -38, 0.64)}),
    ]},
    {"hit": 0.130, "next": 0.395, "end": 0.80, "trail": (0.075, 0.225), "step": 0.30, "keys": [
        (0.050, {"chest": (43, 3, -2), "hips_rot": (24, 5, 0), "hips": (-0.02, 0.01, -0.10), "head": (-2, 3, 0), "arm_r": (76, 34, 0.76), "blade": (136, 58), "foot_l": (-0.14, -0.06, 18),
                 "lift_l": 0.05, "heel_l": 34}),
        (0.104, {"chest": (18, 8, 0), "hips_rot": (6, 6, 0), "hips": (0.0, 0.05, -0.105), "arm_r": (40, 16, 0.95), "blade": (68, 20), "arm_l": (66, -36, 0.68),
                 "foot_l": (-0.12, 0.20, 8), "lift_l": 0.04, "heel_l": 6}),
        (0.130, {"chest": (-1, 12, 2), "hips_rot": (-6, 7, 0), "arm_r": (4, -2, 1.0), "blade": (13, -3), "foot_l": (-0.12, 0.31, 4), "lift_l": 0, "heel_l": 0, "heel_r": 20}),
        (0.156, {"chest": (-17, 15, 4), "hips_rot": (-15, 8, 0), "hips": (0.02, 0.08, -0.115), "arm_r": (-32, -16, 0.98), "blade": (-40, -19), "arm_l": (66, -30, 0.78)}),
        (0.198, {"chest": (-32, 15, 5), "hips_rot": (-22, 8, 0), "arm_r": (-60, -26, 0.92), "blade": (-94, -26)}),
        (0.262, {"chest": (-46, 12, 6), "hips_rot": (-30, 7, 0), "hips": (0.04, 0.03, -0.125), "arm_r": (-90, -24, 0.86), "blade": (-140, -14), "arm_l": (72, -26, 0.80),
                 "foot_r": (0.16, -0.08, -30), "heel_r": 28}),
        (0.340, {"chest": (-62, 9, 7), "hips_rot": (-39, 6, 1), "hips": (0.055, -0.05, -0.14), "arm_r": (-114, -8, 0.78), "blade": (-174, 10), "arm_l": (40, -32, 0.74), "grip": 0,
                 "foot_l": (-0.12, 0.27, 4), "foot_r": (0.19, -0.20, -42), "lift_r": 0.03}),
    ]},
    {"hit": 0.200, "next": 0.573, "end": 1.02, "trail": (0.135, 0.300), "step": 0.85, "keys": [
        (0.040, {"chest": (-76, 7, 7), "hips_rot": (-46, 7, 2), "hips": (0.07, -0.12, -0.165), "head": (0, 5, 0), "arm_r": (-128, 10, 0.75), "blade": (-198, 27), "fist_l": 0.6,
                 "grip": 0.9, "foot_r": (0.22, -0.32, -52), "lift_r": 0, "heel_r": 6, "heel_l": -4}),
        (0.095, {"chest": (-68, 9, 6), "hips_rot": (-38, 8, 1), "hips": (0.055, -0.07, -0.17), "arm_r": (-116, 10, 0.78), "blade": (-182, 20), "grip": 1, "heel_r": 22}),
        (0.168, {"chest": (-28, 13, 3), "hips_rot": (-8, 9, 0), "hips": (0.0, 0.06, -0.17), "arm_r": (-56, 1, 0.92), "blade": (-100, 5), "grip": 1, "foot_r": (0.14, 0.14, -18),
                 "lift_r": 0.07, "heel_r": 14}),
        (0.200, {"chest": (0, 17, 0), "hips_rot": (10, 10, 0), "hips": (-0.01, 0.13, -0.18), "arm_r": (-7, -4, 0.98), "blade": (-32, -4), "grip": 0.9, "foot_r": (0.12, 0.44, -8),
                 "lift_r": 0.01, "heel_r": -6, "heel_l": 30}),
        (0.230, {"chest": (28, 19, -3), "hips_rot": (24, 11, 0), "arm_r": (42, -8, 0.98), "blade": (34, -9), "grip": 0.35, "arm_l": (92, -30, 0.7), "foot_r": (0.12, 0.50, -6),
                 "lift_r": 0, "heel_r": 0}),
        (0.268, {"chest": (52, 20, -6), "hips_rot": (34, 11, 0), "hips": (-0.03, 0.17, -0.20), "arm_r": (80, -9, 0.92), "blade": (98, -9), "grip": 0, "arm_l": (138, -14, 0.86),
                 "foot_l": (-0.17, -0.24, 30), "heel_l": 52, "lift_l": 0}),
        (0.325, {"chest": (66, 17, -7), "hips_rot": (40, 10, 0), "hips": (-0.03, 0.16, -0.195), "arm_r": (102, 2, 0.82), "blade": (144, 6), "arm_l": (152, -12, 0.88)}),
        (0.395, {"chest": (60, 9, -4), "hips_rot": (36, 8, 0), "hips": (-0.02, 0.12, -0.165), "arm_r": (90, 36, 0.74), "blade": (172, 34), "arm_l": (138, -22, 0.82),
                 "foot_l": (-0.15, -0.12, 22), "lift_l": 0.05, "heel_l": 40, "foot_r": (0.12, 0.46, -8)}),
        (0.465, {"chest": (34, 0, 0), "hips_rot": (20, 5, 0), "hips": (0.0, 0.05, -0.12), "head": (0, 3, 0), "arm_r": (42, 66, 0.80), "blade": (188, 48), "arm_l": (104, -32, 0.74),
                 "foot_l": (-0.13, 0.14, 10), "lift_l": 0.01, "heel_l": 4, "foot_r": (0.13, 0.26, -14), "lift_r": 0.04, "heel_r": 20}),
        (0.535, {"chest": (-10, -2, 3), "hips_rot": (-6, 4, 0), "hips": (0.01, -0.02, -0.095), "arm_r": (-50, 62, 0.82), "blade": (194, 56), "arm_l": (46, -26, 0.74),
                 "foot_r": (0.15, -0.06, -22), "lift_r": 0.06, "heel_r": 34}),
    ]},
], round_him={"blade": 1})

# The axes: the right one chops down across from over his shoulder, then the left one, his whole back behind each, and
# then both come down together from over his head, at the end of a leap. While one bites the other goes up.
_CHOP = [
    (0.050, {"chest": (-52, -8, 7), "hips_rot": (-32, 1, 0), "hips": (0.03, -0.09, -0.08), "head": (2, 3, 0), "arm_r": (-98, 54, 0.80), "elbow_r": 0, "blade": (-184, 56),
             "arm_l": (14, -24, 0.72), "elbow_l": 8, "blade_l": (-28, 30), "foot_r": (0.16, -0.14, -30), "lift_r": 0.05, "heel_r": 34}),
    (0.098, {"chest": (-20, 8, 3), "hips_rot": (-6, 7, 0), "hips": (0.0, 0.03, -0.10), "arm_r": (-50, 40, 0.92), "blade": (-88, 60), "arm_l": (42, -40, 0.60),
             "foot_r": (0.13, 0.20, -14), "lift_r": 0.05, "heel_r": 6}),
    (0.126, {"chest": (6, 22, -2), "hips_rot": (10, 12, 0), "hips": (-0.01, 0.10, -0.15), "arm_r": (-5, 6, 0.99), "blade": (-14, 12), "foot_r": (0.12, 0.36, -8), "lift_r": 0, "heel_r": 0,
             "heel_l": 26}),
    (0.152, {"chest": (22, 29, -6), "hips_rot": (18, 14, 0), "hips": (-0.02, 0.13, -0.18), "arm_r": (28, -26, 0.96), "blade": (28, -34), "arm_l": (76, -30, 0.62), "blade_l": (46, 40)}),
    (0.200, {"chest": (35, 29, -8), "hips_rot": (24, 14, 0), "hips": (-0.03, 0.14, -0.19), "arm_r": (54, -44, 0.86), "blade": (74, -44), "arm_l": (93, -8, 0.70), "blade_l": (98, 52),
             "foot_l": (-0.15, -0.18, 24), "heel_l": 40}),
    # What bit comes up again in front of him, and the other one is over its shoulder.
    (0.290, {"chest": (43, 18, -7), "hips_rot": (28, 10, 0), "hips": (-0.03, 0.10, -0.15), "arm_r": (45, -52, 0.74), "blade": (64, -36), "arm_l": (98, 22, 0.76), "blade_l": (140, 62)}),
    (0.375, {"chest": (48, 3, -7), "hips_rot": (30, 5, 0), "hips": (-0.03, -0.01, -0.105), "arm_r": (14, -44, 0.70), "blade": (30, -8), "arm_l": (99, 44, 0.79), "blade_l": (168, 62),
             "foot_r": (0.15, 0.24, -8), "foot_l": (-0.18, -0.20, 34), "heel_l": 24}),
]
_CHOP_BACK = [(time, mirrored(values)) for time, values in _CHOP]
chain("Axe", [
    {"hit": 0.126, "next": 0.420, "end": 0.84, "trail": (0.075, 0.200), "step": 0.36, "keys": [(0.0, {"grip": 0, "fist_l": 1, "blade_l_on": 1})] + _CHOP},
    {"hit": 0.126, "next": 0.420, "end": 0.84, "trail": (0.075, 0.200), "step": 0.34, "hands": "l", "keys": _CHOP_BACK[:-2] + [
        # Both go up over his head.
        (0.290, {"chest": (-36, 10, 6), "hips_rot": (-22, 7, 0), "hips": (0.03, 0.05, -0.13), "arm_r": (-88, 32, 0.78), "elbow_r": 0, "blade": (-130, 62), "arm_l": (-26, -34, 0.70),
                 "elbow_l": 0, "blade_l": (-34, 8), "foot_l": (-0.15, 0.30, 8)}),
        (0.380, {"chest": (-14, -4, 3), "hips_rot": (-10, 2, 0), "hips": (0.01, -0.04, -0.11), "arm_r": (-68, 56, 0.84), "blade": (-132, 70), "arm_l": (26, 36, 0.76), "blade_l": (40, 72),
                 "foot_l": (-0.15, 0.24, 8), "foot_r": (0.18, -0.20, -36), "heel_r": 18}),
    ]},
    {"hit": 0.215, "next": 0.610, "end": 1.02, "trail": (0.145, 0.235), "step": 0.95, "hands": "rl", "keys": [
        (0.055, {"chest": (-2, -16, 0), "hips_rot": (-2, -4, 0), "hips": (0.0, -0.10, -0.12), "head": (0, 2, 0), "arm_r": (-46, 72, 0.88), "blade": (-132, 74), "arm_l": (46, 72, 0.88),
                 "blade_l": (132, 74), "foot_r": (0.18, -0.24, -34), "heel_r": 14}),
        (0.130, {"chest": (0, -24, 0), "hips_rot": (0, -9, 0), "hips": (0.0, -0.05, 0.02), "head": (0, -2, 0), "arm_r": (-28, 82, 0.92), "blade": (-164, 62), "arm_l": (28, 82, 0.92),
                 "blade_l": (164, 62), "foot_r": (0.16, -0.12, -22), "lift_r": 0.08, "heel_r": 26, "heel_l": 34}),
        (0.178, {"chest": (0, 6, 0), "hips_rot": (0, 7, 0), "hips": (0.0, 0.10, -0.04), "head": (0, 8, 0), "arm_r": (-18, 48, 0.96), "blade": (-22, 84), "arm_l": (18, 48, 0.96),
                 "blade_l": (22, 84), "foot_r": (0.15, 0.30, -10), "lift_r": 0.09, "heel_r": 2}),
        (0.209, {"chest": (0, 42, 0), "hips_rot": (0, 24, 0), "hips": (0.0, 0.20, -0.30), "arm_r": (-13, -14, 0.98), "blade": (-9, -10), "arm_l": (13, -14, 0.98), "blade_l": (9, -10),
                 "foot_r": (0.15, 0.56, -8), "lift_r": 0, "heel_r": 0, "heel_l": 50}),
        (0.233, {"chest": (0, 55, 0), "hips_rot": (0, 31, 0), "hips": (0.0, 0.23, -0.40), "head": (0, 14, 0), "arm_r": (-13, -42, 0.98), "blade": (-8, -40), "arm_l": (13, -42, 0.98),
                 "blade_l": (8, -40), "foot_l": (-0.15, -0.26, 20), "heel_l": 64, "lift_l": 0}),
        (0.310, {"chest": (0, 58, 0), "hips_rot": (0, 32, 0), "hips": (0.0, 0.225, -0.415), "arm_r": (-16, -49, 0.95), "blade": (-12, -47), "arm_l": (16, -49, 0.95), "blade_l": (12, -47)}),
        (0.410, {"chest": (-6, 38, 0), "hips_rot": (-4, 20, 0), "hips": (0.0, 0.16, -0.27), "head": (0, 6, 0), "arm_r": (-38, -50, 0.82), "blade": (-28, -14), "arm_l": (20, -48, 0.80),
                 "blade_l": (8, -8), "foot_r": (0.15, 0.50, -10), "foot_l": (-0.15, -0.16, 18), "lift_l": 0.03, "heel_l": 44}),
        (0.510, {"chest": (-22, 12, 1), "hips_rot": (-14, 8, 0), "hips": (0.0, 0.05, -0.14), "arm_r": (-74, -12, 0.70), "blade": (-74, 42), "arm_l": (24, -42, 0.68), "elbow_l": 8,
                 "blade_l": (-10, 22), "foot_l": (-0.15, 0.14, 10), "lift_l": 0.01, "heel_l": 4, "foot_r": (0.16, 0.24, -18), "lift_r": 0.05, "heel_r": 24}),
        (0.585, {"chest": (-42, -2, 5), "hips_rot": (-26, 3, 0), "hips": (0.02, -0.05, -0.095), "arm_r": (-94, 30, 0.74), "blade": (-140, 62), "arm_l": (18, -32, 0.68), "blade_l": (-24, 32),
                 "foot_l": (-0.15, 0.20, 8), "lift_l": 0, "heel_l": 0, "foot_r": (0.17, -0.04, -28), "lift_r": 0.06, "heel_r": 34}),
    ]},
])

# The daggers: the right one cuts across, the left one cuts back across the other way, then both come down
# crossing in front of him behind a long lunge. The hand that has cut is already on its way back up.
_CUT = [
    (0.028, {"chest": (-44, 9, 3), "hips_rot": (-27, 7, 0), "hips": (0.03, -0.07, -0.13), "head": (0, 2, 0), "arm_r": (-106, 16, 0.72), "elbow_r": 0, "blade": (-170, 50),
             "arm_l": (14, -28, 0.70), "elbow_l": 10, "blade_l": (-34, 28), "foot_r": (0.15, -0.12, -28), "lift_r": 0.05, "heel_r": 30}),
    (0.072, {"chest": (-8, 15, 0), "hips_rot": (4, 10, 0), "hips": (0.0, 0.07, -0.14), "arm_r": (-42, 3, 0.95), "blade": (-74, 8), "arm_l": (44, -40, 0.58),
             "foot_r": (0.12, 0.26, -12), "lift_r": 0.03, "heel_r": 4}),
    (0.094, {"chest": (10, 17, -2), "hips_rot": (13, 11, 0), "hips": (-0.01, 0.12, -0.15), "arm_r": (0, -11, 1.0), "blade": (-16, -8), "foot_r": (0.11, 0.35, -8),
             "lift_r": 0, "heel_r": 0, "heel_l": 28}),
    (0.117, {"chest": (24, 18, -4), "hips_rot": (19, 11, 0), "arm_r": (40, -20, 0.95), "blade": (48, -18), "arm_l": (78, -34, 0.60), "blade_l": (34, 34)}),
    (0.158, {"chest": (36, 15, -4), "hips_rot": (24, 10, 0), "hips": (-0.02, 0.13, -0.15), "arm_r": (66, -28, 0.80), "blade": (104, -20), "arm_l": (94, -14, 0.68), "blade_l": (92, 38)}),
    (0.225, {"chest": (42, 11, -4), "hips_rot": (27, 8, 0), "hips": (-0.03, 0.05, -0.135), "arm_r": (50, -38, 0.66), "blade": (88, 10), "arm_l": (102, 6, 0.72), "blade_l": (144, 47),
             "foot_r": (0.15, 0.22, -8), "foot_l": (-0.17, -0.20, 36), "heel_l": 24}),
]
_CUT_BACK = [(time, mirrored(values)) for time, values in _CUT]
chain("Daggers", [
    {"hit": 0.094, "next": 0.292, "end": 0.68, "trail": (0.048, 0.155), "step": 0.34, "keys": [(0.0, {"grip": 0, "fist_l": 1, "blade_l_on": 1})] + _CUT},
    {"hit": 0.094, "next": 0.292, "end": 0.68, "trail": (0.048, 0.155), "step": 0.30, "hands": "l", "keys": _CUT_BACK[:-1] + [
        # Both go up and apart.
        (0.230, {"chest": (-26, 6, 3), "hips_rot": (-17, 6, 0), "hips": (0.02, 0.0, -0.125), "arm_r": (-102, 14, 0.76), "elbow_r": 0, "blade": (-146, 48), "arm_l": (20, -26, 0.72), "elbow_l": 0,
                 "blade_l": (20, 24), "foot_l": (-0.15, 0.24, 8), "foot_r": (0.17, -0.18, -36), "heel_r": 22}),
    ]},
    {"hit": 0.150, "next": 0.425, "end": 0.86, "trail": (0.092, 0.215), "step": 1.0, "hands": "rl", "keys": [
        (0.018, {"chest": (-6, -6, 1), "hips_rot": (-7, 2, 0), "hips": (0.02, -0.10, -0.125), "head": (0, 5, 0), "arm_r": (-106, 32, 0.85), "blade": (-160, 57), "arm_l": (88, 26, 0.82),
                 "blade_l": (120, 58), "foot_r": (0.19, -0.30, -44), "lift_r": 0, "heel_r": 4}),
        (0.072, {"chest": (0, -13, 0), "hips_rot": (-5, 0, 0), "hips": (0.02, -0.14, -0.155), "arm_r": (-113, 40, 0.90), "blade": (-170, 60), "arm_l": (112, 40, 0.90), "blade_l": (168, 60),
                 "heel_r": 16}),
        (0.120, {"chest": (0, 14, 0), "hips_rot": (2, 10, 0), "hips": (0.0, 0.10, -0.17), "arm_r": (-64, 20, 0.97), "blade": (-98, 26), "arm_l": (66, 10, 0.95), "blade_l": (98, 16),
                 "foot_r": (0.13, 0.26, -14), "lift_r": 0.07, "heel_r": 8}),
        (0.150, {"chest": (0, 28, 0), "hips_rot": (4, 16, 0), "hips": (-0.01, 0.20, -0.23), "head": (0, 8, 0), "arm_r": (-20, -4, 1.0), "blade": (-32, -4), "arm_l": (22, -16, 0.97),
                 "blade_l": (34, -16), "foot_r": (0.12, 0.58, -8), "lift_r": 0.01, "heel_r": 0, "foot_l": (-0.15, -0.22, 20), "heel_l": 48}),
        (0.180, {"chest": (0, 36, 0), "hips_rot": (5, 19, 0), "hips": (-0.01, 0.24, -0.26), "arm_r": (22, -20, 0.92), "blade": (36, -22), "arm_l": (-20, -34, 0.88), "blade_l": (-34, -36),
                 "lift_r": 0}),
        (0.226, {"chest": (0, 37, 0), "hips_rot": (5, 19, 0), "hips": (-0.01, 0.235, -0.255), "arm_r": (48, -31, 0.78), "blade": (86, -26), "arm_l": (-46, -44, 0.74), "blade_l": (-86, -38),
                 "foot_l": (-0.15, -0.28, 22), "heel_l": 54, "lift_l": 0}),
        (0.290, {"chest": (-3, 29, 0), "hips_rot": (1, 15, 0), "hips": (-0.01, 0.17, -0.215), "arm_r": (22, -44, 0.68), "blade": (52, -8), "arm_l": (-26, -44, 0.68), "blade_l": (-68, -10),
                 "foot_r": (0.13, 0.52, -10), "foot_l": (-0.15, -0.12, 16), "lift_l": 0.04, "heel_l": 36}),
        (0.365, {"chest": (-20, 15, 1), "hips_rot": (-13, 10, 0), "hips": (0.01, 0.04, -0.15), "head": (0, 3, 0), "arm_r": (-62, -24, 0.66), "blade": (-52, 34), "arm_l": (8, -36, 0.70),
                 "blade_l": (-44, 18), "foot_l": (-0.15, 0.17, 8), "lift_l": 0.005, "heel_l": 4, "foot_r": (0.15, 0.18, -20), "lift_r": 0.06, "heel_r": 26}),
        (0.415, {"chest": (-36, 10, 2), "hips_rot": (-22, 8, 0), "hips": (0.02, -0.04, -0.135), "arm_r": (-96, 6, 0.69), "blade": (-128, 47), "arm_l": (14, -30, 0.70), "elbow_l": 10,
                 "blade_l": (-36, 26), "foot_l": (-0.15, 0.20, 8), "lift_l": 0, "heel_l": 0, "foot_r": (0.16, -0.02, -26), "lift_r": 0.06, "heel_r": 32}),
    ]},
])

# The spear, both hands toward its butt: a wide sweep from the right, another back from the left that runs on until the
# point is ahead again, and then a long lunge with all of him behind it, the haft sliding through his left hand.
chain("Spear", [
    {"hit": 0.150, "next": 0.464, "end": 0.92, "trail": (0.085, 0.230), "step": 0.45, "keys": [
        (0.045, {"chest": (-62, 4, 5), "hips_rot": (-44, 4, 0), "hips": (0.05, -0.10, -0.135), "head": (4, 3, 0), "arm_r": (-118, -10, 0.80), "elbow_r": 0, "blade": (-142, 18), "grip": 1,
                 "grip_at": -0.34, "fist_l": 1, "arm_l": (-10, -36, 0.7), "foot_l": (-0.11, 0.26, 4), "heel_l": 0, "lift_l": 0, "foot_r": (0.18, -0.22, -46), "lift_r": 0.04, "heel_r": 24}),
        (0.117, {"chest": (-32, 11, 2), "hips_rot": (-13, 8, 0), "hips": (0.01, 0.02, -0.155), "arm_r": (-72, -10, 0.92), "blade": (-88, 6), "foot_r": (0.14, 0.14, -20), "lift_r": 0.05,
                 "heel_r": 8}),
        (0.150, {"chest": (0, 16, -1), "hips_rot": (8, 10, 0), "hips": (-0.01, 0.08, -0.17), "head": (0, 4, 0), "arm_r": (-20, -13, 0.96), "blade": (-22, -4), "foot_r": (0.12, 0.34, -10),
                 "lift_r": 0, "heel_r": 0, "heel_l": 22}),
        (0.180, {"chest": (28, 18, -4), "hips_rot": (22, 10, 0), "arm_r": (30, -18, 0.92), "blade": (42, -8)}),
        (0.226, {"chest": (46, 17, -5), "hips_rot": (30, 9, 0), "hips": (-0.03, 0.11, -0.17), "arm_r": (58, -22, 0.82), "blade": (102, -6)}),
        (0.310, {"chest": (59, 12, -5), "hips_rot": (35, 8, 0), "hips": (-0.04, 0.08, -0.155), "arm_r": (74, -17, 0.75), "blade": (120, 6), "foot_l": (-0.13, -0.18, 26), "heel_l": 34}),
        (0.410, {"chest": (67, 6, -6), "hips_rot": (39, 5, 0), "hips": (-0.05, 0.01, -0.14), "arm_r": (84, -8, 0.74), "blade": (130, 17), "foot_r": (0.12, 0.30, -10)}),
    ]},
    {"hit": 0.150, "next": 0.464, "end": 0.92, "trail": (0.085, 0.230), "step": 0.40, "keys": [
        (0.045, {"chest": (58, 7, -5), "hips_rot": (32, 6, 0), "hips": (-0.04, 0.0, -0.145), "head": (-4, 3, 0), "arm_r": (82, -6, 0.76), "blade": (126, 14), "foot_l": (-0.14, -0.08, 20),
                 "lift_l": 0.05, "heel_l": 30}),
        (0.117, {"chest": (32, 11, -2), "hips_rot": (14, 8, 0), "hips": (-0.01, 0.05, -0.16), "arm_r": (58, -8, 0.88), "blade": (92, 6), "foot_l": (-0.13, 0.20, 10), "lift_l": 0.04,
                 "heel_l": 4}),
        (0.150, {"chest": (2, 15, 2), "hips_rot": (-4, 9, 0), "hips": (0.01, 0.10, -0.17), "head": (0, 4, 0), "arm_r": (12, -11, 0.96), "blade": (24, -3), "foot_l": (-0.12, 0.36, 4),
                 "lift_l": 0, "heel_l": 0, "heel_r": 20}),
        (0.180, {"chest": (-26, 15, 5), "hips_rot": (-16, 9, 0), "arm_r": (-36, -13, 0.97), "blade": (-42, -5)}),
        (0.226, {"chest": (-44, 13, 6), "hips_rot": (-26, 8, 0), "hips": (0.03, 0.11, -0.165), "arm_r": (-72, -14, 0.92), "blade": (-100, -2)}),
        (0.300, {"chest": (-55, 8, 6), "hips_rot": (-33, 7, 0), "hips": (0.04, 0.05, -0.15), "arm_r": (-94, -20, 0.84), "blade": (-116, 26), "grip": 0.5, "grip_at": -0.30,
                 "foot_r": (0.16, -0.10, -36), "heel_r": 34}),
        (0.385, {"chest": (-60, 4, 5), "hips_rot": (-41, 5, 0), "hips": (0.05, -0.05, -0.15), "arm_r": (-116, -34, 0.80), "blade": (-90, 58), "grip": 0.0, "grip_at": 0.1, "arm_l": (0, -30, 0.8),
                 "foot_l": (-0.11, 0.30, 3), "foot_r": (0.18, -0.26, -52), "lift_r": 0.02, "heel_r": 14}),
    ]},
    {"hit": 0.225, "next": 0.675, "end": 1.08, "trail": (0.165, 0.272), "step": 1.1, "thrust": True, "arc": 0.42, "reach": 1.3, "keys": [
        (0.050, {"chest": (-67, 4, 5), "hips_rot": (-47, 4, 0), "hips": (0.05, -0.14, -0.18), "head": (4, 3, 0), "arm_r": (-137, -43, 0.89), "blade": (-10, 16), "grip": 0.8, "grip_at": 0.44,
                 "foot_r": (0.19, -0.34, -60), "lift_r": 0, "heel_r": 0, "foot_l": (-0.10, 0.23, 2), "heel_l": 6}),
        (0.130, {"chest": (-70, 5, 5), "hips_rot": (-48, 4, 0), "hips": (0.05, -0.17, -0.20), "arm_r": (-142, -44, 0.93), "blade": (3, 3), "grip": 1, "grip_at": 0.47, "foot_l": (-0.10, 0.27, 2),
                 "lift_l": 0.04, "heel_l": -8}),
        (0.192, {"chest": (-28, 20, 0), "hips_rot": (-14, 12, 0), "hips": (0.0, 0.08, -0.24), "arm_r": (-54, -44, 0.76), "blade": (2, 1), "grip_at": 0.30, "foot_l": (-0.10, 0.60, 2),
                 "lift_l": 0.03, "heel_l": -6, "heel_r": 34}),
        (0.227, {"chest": (6, 30, 0), "hips_rot": (8, 17, 0), "hips": (-0.01, 0.24, -0.30), "head": (0, 4, 0), "arm_r": (4, -20, 0.98), "blade": (1, 0), "grip_at": 0.14,
                 "foot_l": (-0.10, 0.74, 2), "lift_l": 0, "heel_l": 0, "heel_r": 54}),
        (0.310, {"chest": (9, 31, 0), "hips_rot": (9, 17, 0), "hips": (-0.01, 0.255, -0.31), "arm_r": (6, -20, 0.985), "blade": (0, -1)}),
        (0.430, {"chest": (-12, 22, 0), "hips_rot": (-6, 13, 0), "hips": (0.0, 0.17, -0.24), "arm_r": (-34, -38, 0.80), "blade": (-7, 14), "grip": 0.9, "grip_at": 0.20, "foot_l": (-0.10, 0.70, 2),
                 "heel_r": 38, "foot_r": (0.18, -0.28, -56), "lift_r": 0}),
        (0.545, {"chest": (-38, 11, 2), "hips_rot": (-27, 8, 0), "hips": (0.02, 0.03, -0.165), "head": (4, 3, 0), "arm_r": (-86, -36, 0.74), "blade": (-40, 60), "grip": 0.1, "grip_at": -0.10,
                 "arm_l": (-6, -36, 0.72), "foot_l": (-0.11, 0.46, 3), "lift_l": 0.05, "heel_l": 12, "heel_r": 18}),
        (0.640, {"chest": (-56, 6, 4), "hips_rot": (-39, 5, 0), "hips": (0.04, -0.07, -0.135), "arm_r": (-110, -20, 0.77), "blade": (-124, 44), "grip": 0.7, "grip_at": -0.30,
                 "foot_l": (-0.11, 0.28, 4), "lift_l": 0.01, "heel_l": 0, "foot_r": (0.18, -0.24, -50), "heel_r": 14}),
    ]},
])


# --- Poses worked out rather than keyed ---------------------------------------------------------------

def unit(v):
    size = math.sqrt(sum(x * x for x in v))
    return tuple(x / size for x in v)


def heading(v):
    """The azimuth and elevation (degrees) of a direction (right, ahead, up)."""
    r, f, u = unit(v)
    return math.degrees(math.atan2(-r, f)), math.degrees(math.asin(max(-1.0, min(1.0, u))))


def pointing(azimuth, elevation):
    a, e = math.radians(azimuth), math.radians(elevation)
    return (-math.sin(a) * math.cos(e), math.cos(a) * math.cos(e), math.sin(e))


def melt(a, b, share):
    """A pose between a and b: what points somewhere swings there the short way round."""
    a, b, result = full(a), full(b), {}
    for channel in X.DEFAULTS:
        one, other = a[channel], b[channel]
        if channel in ("arm_r", "arm_l", "blade", "blade_l"):
            p, q = Vector(pointing(*one[:2])), Vector(pointing(*other[:2]))
            way = p.slerp(q, share) if p.angle(q) < 3.1 else p.lerp(q, share)
            result[channel] = heading(way) + tuple(x + (y - x) * share for x, y in zip(one[2:], other[2:]))
        else:
            result[channel] = tuple(float(x) + (float(y) - float(x)) * share for x, y in zip(one, other))
    return result


# --- Everything else ---------------------------------------------------------------------------------

# The bow: it appears in the left hand, the right one draws to the cheek and lets go.
BOW_DRAWN, BOW_RELEASE, BOW_END = 0.24, 0.32, 0.70
_NOCK = {"arm_r": (62, 2, 0.86), "elbow_r": 60, "blade": (0, 84)}
_ANCHOR = {"arm_r": (10, 14, 0.44), "elbow_r": 74, "blade": (20, 82)}
BOW = [
    (0.00, dict(GUARD, hand_l_on=0.0, arm_l=(20, -50, 0.7))),
    (0.09, dict(_NOCK, chest=(-46, 3, 0), hips_rot=(-34, 4, 0), hips=(0.01, -0.03, -0.09), head=(0, 1, 0), arm_l=(6, -2, 0.90),
                hand_l_on=1, hand_l=(0, 0), palm_l=(-90, 0), fist_l=1, foot_l=(-0.10, 0.27, -14), foot_r=(0.15, -0.27, -72), heel_r=4)),
    (0.13, dict(_NOCK, arm_l=(3, 1, 0.97))),
    (BOW_DRAWN, dict(_ANCHOR, chest=(-70, -1, 3), hips_rot=(-48, 3, 0), hips=(0.01, -0.07, -0.10), arm_l=(1, 2, 0.995))),
    (BOW_RELEASE, dict(_ANCHOR, arm_r=(6, 14, 0.42), chest=(-72, -2, 3), arm_l=(1, 2, 0.995))),
    (0.40, dict(arm_r=(-82, 14, 0.66), elbow_r=36, blade=(-52, 64), chest=(-76, -3, 2), hips_rot=(-48, 3, 0), arm_l=(4, 3, 0.99))),
    (0.50, dict(arm_r=(-108, -4, 0.80), elbow_r=10, blade=(-80, 34), chest=(-70, 0, 1), hips_rot=(-44, 4, 0), hips=(0.01, -0.05, -0.09),
                arm_l=(8, -4, 0.94), hand_l_on=1)),
    (BOW_END, dict(GUARD, hand_l_on=0.0)),
]

# Casts, at the speed the powers play them. The flame wave: the left palm thrust ahead (at 0.14 s).
CAST_SHOOT = [
    (0.00, dict(GUARD, hand_l=(0, 30), palm_l=(0, -40))),
    (0.07, {"chest": (0, 4, -3), "hips_rot": (-6, 5, 0), "hips": (0.0, -0.07, -0.11), "arm_l": (74, -42, 0.46), "hand_l_on": 0.6, "fist_l": 0.3,
            "hand_l": (20, 50), "palm_l": (0, -20), "arm_r": (-78, -40, 0.84), "blade": (-70, -22)}),
    (0.14, {"chest": (-50, 12, 2), "hips_rot": (-32, 8, 0), "hips": (0.0, 0.10, -0.13), "head": (0, 5, 0), "arm_l": (-3, 2, 1.0), "hand_l_on": 1,
            "hand_l": (10, 82), "palm_l": (0, -8), "fist_l": 0, "arm_r": (-118, -34, 0.90), "blade": (-138, -14), "foot_l": (-0.11, 0.36, -4),
            "foot_r": (0.17, -0.26, -50), "heel_r": 26}),
    (0.30, {"chest": (-53, 13, 2), "hips_rot": (-33, 8, 0), "hips": (0.0, 0.11, -0.135), "arm_l": (-3, 4, 0.99), "hand_l_on": 1, "arm_r": (-120, -34, 0.90),
            "blade": (-140, -14)}),
    (0.50, dict(GUARD, hand_l_on=0.0)),
]
# Calling something down: sword and palm to the sky (highest at 35 %), then brought down (at 60 %).
CAST_RAISE = [
    (0.00, dict(GUARD)),
    (0.09, {"chest": (-20, 20, 0), "hips_rot": (-14, 10, 0), "hips": (0.0, -0.02, -0.17), "head": (0, 8, 0), "arm_r": (-40, -46, 0.72), "blade": (-24, 20),
            "arm_l": (30, -44, 0.62), "fist_l": 0.6}),
    (0.245, {"chest": (-8, -15, 0), "hips_rot": (-8, -6, 0), "hips": (0.0, 0.02, 0.0), "head": (0, -20, 0), "arm_r": (-34, 74, 0.97), "blade": (-10, 86),
             "arm_l": (42, 62, 0.95), "fist_l": 0, "heel_r": 26, "heel_l": 14}),
    (0.31, {"chest": (-8, -17, 0), "arm_r": (-34, 76, 0.98), "blade": (-10, 90), "arm_l": (42, 64, 0.96), "hips": (0.0, 0.02, 0.0)}),
    (0.42, {"chest": (-14, 31, 0), "hips_rot": (-10, 16, 0), "hips": (0.0, 0.03, -0.23), "head": (0, 12, 0), "arm_r": (-40, -28, 0.88), "blade": (-22, -44),
            "arm_l": (34, -32, 0.90), "hand_l_on": 0, "fist_l": 0, "heel_r": 20, "heel_l": 0}),
    (0.54, {"chest": (-14, 29, 0), "hips_rot": (-10, 15, 0), "hips": (0.0, 0.03, -0.22), "arm_r": (-41, -30, 0.87), "blade": (-22, -42), "arm_l": (35, -34, 0.88)}),
    (0.70, dict(GUARD)),
]
# Calling the sky down on them: the weapon goes straight up over his head and stays there, for as long as the game goes
# round and round between CALL_ROUND's two times; he breathes and looks about up there.
CALL_ROUND = (0.30, 2.30)
_ALOFT = {"chest": (-9, -9, 0), "hips_rot": (-10, -3, 0), "hips": (0.0, 0.01, -0.005), "head": (0, -17, 0), "arm_r": (-14, 80, 0.97), "blade": (-10, 88),
          "arm_l": (56, -58, 0.84), "elbow_l": 6, "fist_l": 0.8, "blade_l": (26, -16), "blade_l_on": 1, "foot_l": (-0.15, 0.18, 8), "foot_r": (0.17, -0.16, -32), "heel_r": 6}
CALL_UP = [
    (0.00, dict(GUARD)),
    (0.10, {"chest": (-20, 9, 0), "hips_rot": (-16, 6, 0), "hips": (0.0, -0.02, -0.11), "head": (0, -2, 0), "arm_r": (-40, 4, 0.80), "blade": (-22, 62), "arm_l": (40, -54, 0.72)}),
    (CALL_ROUND[0], dict(_ALOFT)),
    (0.85, {"chest": (-11, -11, 1), "hips": (0.008, 0.005, 0.0), "head": (6, -20, 0), "arm_r": (-17, 81, 0.975), "blade": (-20, 86), "arm_l": (57, -56, 0.85)}),
    (1.45, {"chest": (-8, -8, 0), "hips": (0.0, 0.012, -0.01), "head": (-5, -15, 0), "arm_r": (-12, 79, 0.965), "blade": (0, 87), "arm_l": (55, -59, 0.83)}),
    (1.90, {"chest": (-10, -11, -1), "hips": (-0.006, 0.006, -0.002), "head": (-2, -19, 0), "arm_r": (-15, 81, 0.975), "blade": (-16, 87), "arm_l": (57, -57, 0.845)}),
    (CALL_ROUND[1], {channel: _ALOFT[channel] for channel in ("chest", "hips", "head", "arm_r", "blade", "arm_l")}),
]
# Bracing behind the forearm and the flat of the blade (up at 0.12 s).
BLOCK = [
    (0.00, dict(GUARD)),
    (0.12, {"chest": (-18, 14, 0), "hips_rot": (-16, 8, 0), "hips": (0.0, -0.05, -0.16), "head": (0, 8, 0), "arm_l": (-8, 14, 0.60), "elbow_l": 30, "fist_l": 1,
            "arm_r": (18, 2, 0.60), "elbow_r": 20, "blade": (72, 42), "foot_l": (-0.15, 0.25, 6), "foot_r": (0.19, -0.26, -46)}),
    (0.34, {"chest": (-18, 13, 0), "hips": (0.0, -0.05, -0.155), "arm_l": (-8, 15, 0.61), "elbow_l": 30, "arm_r": (18, 3, 0.61), "elbow_r": 20, "blade": (72, 44)}),
    (0.50, dict(GUARD)),
]
# The war cry: drawn in, then everything thrown open (chest out at 0.25 s).
ROAR = [
    (0.00, dict(GUARD)),
    (0.12, {"chest": (-10, 30, 0), "hips_rot": (-10, 14, 0), "hips": (0.0, -0.03, -0.20), "head": (0, 22, 0), "arm_r": (-14, -50, 0.62), "blade": (24, 10),
            "arm_l": (10, -46, 0.58), "fist_l": 1}),
    (0.25, {"chest": (-4, -20, 0), "hips_rot": (-6, -8, 0), "hips": (0.0, 0.05, -0.07), "head": (0, -24, 0), "arm_r": (-104, -18, 0.90), "blade": (-92, 24),
            "arm_l": (104, -22, 0.84), "fist_l": 1, "foot_l": (-0.19, 0.18, 16), "foot_r": (0.21, -0.20, -30)}),
    (0.31, {"chest": (-5, -17, 1.5), "head": (0, -21, 2)}),
    (0.37, {"chest": (-3, -20, -1.5), "head": (0, -24, -2)}),
    (0.43, {"chest": (-5, -17, 1.5), "head": (0, -21, 2)}),
    (0.49, {"chest": (-3, -19, -1), "head": (0, -23, -1), "arm_r": (-106, -20, 0.90), "blade": (-94, 22), "arm_l": (106, -24, 0.84), "hips": (0.0, 0.05, -0.075)}),
    (0.58, {"chest": (-6, -14, 0), "head": (0, -14, 0), "arm_r": (-98, -26, 0.88), "blade": (-84, 14), "arm_l": (96, -30, 0.80)}),
    (0.80, dict(GUARD)),
]
# A hit that hurts: knocked back at the chest.
HIT = [
    (0.00, dict(GUARD)),
    (0.06, {"chest": (-12, -11, 7), "hips_rot": (-18, 0, 3), "hips": (0.02, -0.09, -0.11), "head": (8, -12, 6), "arm_r": (-62, -44, 0.80), "blade": (-40, -6),
            "arm_l": (52, -26, 0.62)}),
    (0.14, {"chest": (-16, -5, 4), "hips": (0.015, -0.08, -0.12), "head": (4, 6, 3), "arm_r": (-58, -48, 0.82), "blade": (-34, -10), "arm_l": (46, -34, 0.62)}),
    (0.35, dict(GUARD)),
]
# A potion from the belt, drunk with the head thrown back (it heals at 0.6 s).
DRINK = [
    (0.00, dict(GUARD)),
    (0.14, {"chest": (-18, 10, -4), "hips_rot": (-18, 5, 0), "head": (6, 12, 0), "arm_l": (96, -74, 0.84), "fist_l": 0.8, "arm_r": (-58, -56, 0.88), "blade": (-40, -30)}),
    (0.36, {"chest": (-14, 0, -2), "head": (0, -8, 0), "arm_l": (-50, 24, 0.55), "elbow_l": 46, "fist_l": 1, "arm_r": (-66, -58, 0.90), "blade": (-54, -34)}),
    (0.50, {"chest": (-12, -8, -2), "head": (0, -30, 0), "arm_l": (-54, 38, 0.55), "elbow_l": 62, "hips": (0.0, -0.02, -0.05)}),
    (0.66, {"chest": (-12, -9, -2), "head": (0, -32, 0), "arm_l": (-54, 40, 0.55), "elbow_l": 64, "fist_l": 1, "hips": (0.0, -0.02, -0.05)}),
    (0.80, {"chest": (-20, 6, 0), "head": (0, 4, 0), "arm_l": (74, -30, 0.80), "elbow_l": 0, "fist_l": 0.2}),
    (0.90, dict(GUARD)),
]

# The leaps: thrown up from a crouch with the weapon overhead (LEAP_UP, held at its end), and the slam
# that lands (its blade meets the ground at SLAM_HIT).
LEAP_UP = [
    (0.00, dict(GUARD)),
    (0.10, {"chest": (-14, 36, 0), "hips_rot": (-12, 22, 0), "hips": (0.0, -0.06, -0.30), "head": (0, 6, 0), "arm_r": (-128, -46, 0.90), "blade": (-150, -10),
            "arm_l": (128, -48, 0.88), "fist_l": 0.6, "grip": 0, "heel_r": 20, "heel_l": 12, "foot_l": (-0.13, 0.16, 6), "foot_r": (0.15, -0.16, -20)}),
    (0.20, {"chest": (-6, 6, 0), "hips_rot": (-4, 4, 0), "hips": (0.0, 0.06, 0.06), "head": (0, 2, 0), "arm_r": (-40, 40, 0.90), "blade": (-40, 70), "arm_l": (40, 30, 0.86), "grip": 0,
            "heel_r": 70, "heel_l": 62, "lift_r": 0.06, "lift_l": 0.10, "foot_l": (-0.12, 0.02, 4), "foot_r": (0.13, -0.24, -12)}),
    (0.36, {"chest": (0, -14, 0), "hips_rot": (0, 6, 0), "hips": (0.0, 0.0, 0.10), "head": (0, 14, 0), "arm_r": (-14, 82, 0.84), "blade": (-6, 142), "grip": 1, "grip_at": -0.16,
            "arm_l": (20, 80, 0.8), "lift_l": 0.52, "foot_l": (-0.12, 0.26, 4), "heel_l": 34, "lift_r": 0.34, "foot_r": (0.14, -0.30, -10), "heel_r": 80}),
    (0.60, {"chest": (0, -18, 0), "hips_rot": (0, 8, 0), "hips": (0.0, 0.0, 0.10), "head": (0, 20, 0), "arm_r": (-14, 86, 0.84), "blade": (-6, 150), "grip": 1,
            "lift_l": 0.56, "foot_l": (-0.12, 0.24, 4), "heel_l": 36, "lift_r": 0.40, "foot_r": (0.14, -0.32, -10), "heel_r": 84}),
]
SLAM_HIT, SLAM_END = 0.16, 0.86
LEAP_SLAM = [
    (0.00, dict(LEAP_UP[-1][1], foot_l=(-0.12, 0.24, 4))),
    (0.07, {"chest": (0, -12, 0), "hips_rot": (0, 10, 0), "hips": (0.0, 0.0, 0.06), "head": (0, 22, 0), "arm_r": (-14, 88, 0.88), "blade": (-6, 146), "grip": 1,
            "lift_l": 0.40, "lift_r": 0.26, "foot_r": (0.15, 0.06, -10), "heel_r": 40, "foot_l": (-0.14, -0.02, 10), "heel_l": 50}),
    (0.12, {"chest": (0, 16, 0), "hips_rot": (0, 14, 0), "hips": (0.0, 0.05, -0.06), "arm_r": (-8, 44, 0.94), "blade": (-4, 66), "lift_l": 0.12, "lift_r": 0.05,
            "foot_r": (0.16, 0.34, -8), "heel_r": -4, "foot_l": (-0.16, -0.24, 16), "heel_l": 56}),
    (SLAM_HIT, {"chest": (0, 56, 0), "hips_rot": (0, 31, 0), "hips": (0.0, 0.08, -0.42), "head": (0, 20, 0), "arm_r": (-3, -42, 0.93), "blade": (-1, -40), "grip": 1,
                "lift_l": 0, "lift_r": 0, "foot_r": (0.17, 0.42, -8), "heel_r": 0, "foot_l": (-0.17, -0.32, 18), "heel_l": 62}),
    (0.21, {"chest": (0, 60, 0), "hips_rot": (0, 32, 0), "hips": (0.0, 0.08, -0.455), "arm_r": (-3, -44, 0.92), "blade": (-1, -40)}),
    (0.46, {"chest": (0, 57, 0), "hips_rot": (0, 31, 0), "hips": (0.0, 0.08, -0.44), "head": (0, 14, 0), "arm_r": (-3, -44, 0.92), "blade": (-1, -40), "grip": 1, "heel_l": 60}),
    (0.66, {"chest": (-12, 26, 0), "hips_rot": (-10, 14, 0), "hips": (0.0, 0.04, -0.19), "head": (0, 5, 0), "arm_r": (-26, -46, 0.80), "blade": (-12, -26), "grip": 0.3,
            "foot_r": (0.17, 0.22, -14), "lift_r": 0.03, "heel_l": 26}),
    (SLAM_END, dict(GUARD)),
]
# The Earthquake Leap's: he springs up with both arms thrown high and his knees drawn to his chest (STOMP_UP, held
# at its end) and comes down on both feet, driving his fist into the ground at SLAM_HIT, the weapon flung out behind.
STOMP_UP = [
    (0.00, dict(GUARD)),
    (0.10, {"chest": (-8, 42, 0), "hips_rot": (-8, 24, 0), "hips": (0.0, -0.07, -0.36), "head": (0, -8, 0), "arm_r": (-132, -36, 0.93), "blade": (-148, -4),
            "arm_l": (132, -38, 0.93), "fist_l": 1, "grip": 0, "heel_r": 22, "heel_l": 18, "foot_l": (-0.16, 0.10, 10), "foot_r": (0.17, -0.10, -18)}),
    (0.19, {"chest": (-4, -4, 0), "hips_rot": (-4, 0, 0), "hips": (0.0, 0.05, 0.07), "head": (0, -10, 0), "arm_r": (-70, 48, 0.94), "blade": (-70, 60),
            "arm_l": (64, 50, 0.94), "heel_r": 72, "heel_l": 68, "lift_r": 0.05, "lift_l": 0.07, "foot_l": (-0.13, -0.02, 6), "foot_r": (0.13, -0.18, -10)}),
    (0.36, {"chest": (0, 22, 0), "hips_rot": (0, 20, 0), "hips": (0.0, 0.0, 0.10), "head": (0, 10, 0), "arm_r": (-72, 62, 0.93), "blade": (-78, 58),
            "arm_l": (56, 62, 0.90), "lift_l": 0.60, "foot_l": (-0.15, 0.20, 8), "heel_l": 30, "lift_r": 0.54, "foot_r": (0.16, 0.10, -10), "heel_r": 38}),
    (0.60, {"chest": (0, 30, 0), "hips_rot": (0, 24, 0), "hips": (0.0, 0.0, 0.10), "head": (0, 14, 0), "arm_r": (-76, 58, 0.93), "blade": (-86, 50),
            "arm_l": (48, 68, 0.90), "fist_l": 1, "lift_l": 0.64, "foot_l": (-0.16, 0.22, 8), "heel_l": 28, "lift_r": 0.58, "foot_r": (0.17, 0.12, -10), "heel_r": 36}),
]
STOMP_SLAM = [
    (0.00, dict(STOMP_UP[-1][1])),
    (0.08, {"chest": (6, 14, 0), "hips_rot": (4, 14, 0), "hips": (0.0, 0.0, 0.06), "head": (0, 18, 0), "arm_r": (-92, 34, 0.94), "blade": (-104, 34),
            "arm_l": (22, 74, 0.86), "lift_l": 0.32, "lift_r": 0.30, "foot_l": (-0.20, 0.16, 12), "foot_r": (0.21, 0.02, -16), "heel_l": 6, "heel_r": 10}),
    (0.13, {"chest": (-6, 32, 0), "hips_rot": (-4, 20, 0), "hips": (0.0, 0.0, -0.06), "head": (0, 10, 0), "arm_r": (-112, 16, 0.95), "blade": (-124, 22),
            "arm_l": (6, 8, 0.90), "lift_l": 0.07, "lift_r": 0.06, "foot_l": (-0.24, 0.17, 16), "foot_r": (0.25, -0.06, -26), "heel_l": 0, "heel_r": 0}),
    (SLAM_HIT, {"chest": (-20, 62, 0), "hips_rot": (-10, 38, 0), "hips": (0.0, -0.04, -0.46), "head": (0, -18, 0), "arm_r": (-128, 26, 0.96), "blade": (-140, 34),
                "arm_l": (-4, -72, 0.97), "fist_l": 1, "lift_l": 0, "lift_r": 0, "foot_l": (-0.25, 0.18, 18), "foot_r": (0.27, -0.10, -30), "heel_l": 0, "heel_r": 8}),
    (0.21, {"chest": (-22, 66, 0), "hips_rot": (-11, 40, 0), "hips": (0.0, -0.05, -0.50), "head": (0, -24, 0), "arm_r": (-130, 30, 0.96), "blade": (-142, 40),
            "arm_l": (-4, -74, 0.95)}),
    (0.46, {"chest": (-21, 62, 0), "hips_rot": (-11, 38, 0), "hips": (0.0, -0.05, -0.47), "head": (0, -28, 0), "arm_r": (-128, 22, 0.95), "blade": (-140, 32),
            "arm_l": (-4, -73, 0.95), "fist_l": 1}),
    (0.66, {"chest": (-18, 28, 0), "hips_rot": (-14, 16, 0), "hips": (0.0, -0.03, -0.24), "head": (0, 0, 0), "arm_r": (-88, -28, 0.88), "blade": (-78, -4),
            "arm_l": (20, -58, 0.76), "foot_l": (-0.18, 0.20, 10), "lift_l": 0.02, "foot_r": (0.21, -0.18, -40), "lift_r": 0.02}),
    (SLAM_END, dict(GUARD)),
]
# The Soul Chain's: he gathers himself, rises off the ground with his arms at his sides, and everything breaks out of
# him at RISE_BURST, his arms thrown wide. At RISE_HAUL he draws them in with all his strength, and comes down.
RISE_BURST, RISE_HAUL, RISE_LAND, RISE_FREE, RISE_END = 0.44, 0.70, 0.90, 1.02, 1.32
RISE = [
    (0.00, dict(GUARD)),
    (0.11, {"chest": (-8, 34, 0), "hips_rot": (-8, 20, 0), "hips": (0.0, -0.03, -0.28), "head": (0, 26, 0), "arm_r": (-52, -56, 0.72), "blade": (-40, -40), "arm_l": (48, -56, 0.72),
            "fist_l": 1, "grip": 0, "open_r": 0, "heel_r": 14, "heel_l": 8, "foot_l": (-0.12, 0.13, 8), "foot_r": (0.14, -0.12, -18), "lift_r": 0, "lift_l": 0}),
    (0.24, {"chest": (-2, -6, 0), "hips_rot": (-2, -2, 0), "hips": (0.0, 0.02, 0.24), "head": (0, -12, 0), "arm_r": (-88, -50, 0.94), "blade": (-70, -58), "arm_l": (88, -50, 0.94),
            "fist_l": 0.3, "hand_l_on": 0, "heel_r": 76, "heel_l": 70, "lift_r": 0.20, "lift_l": 0.26, "foot_r": (0.11, -0.12, -12), "foot_l": (-0.11, 0.02, 10)}),
    (0.38, {"chest": (0, -13, 0), "hips_rot": (0, -8, 0), "hips": (0.0, 0.03, 0.56), "head": (0, -20, 0), "arm_r": (-94, -34, 0.95), "blade": (-84, -50), "arm_l": (94, -34, 0.95),
            "fist_l": 0.1, "hand_l": (80, -40), "palm_l": (10, 20), "hand_l_on": 0.8, "heel_r": 82, "heel_l": 78, "lift_r": 0.50, "lift_l": 0.60, "foot_r": (0.10, -0.20, -8), "foot_l": (-0.10, -0.06, 8)}),
    (RISE_BURST, {"chest": (0, -24, 0), "hips_rot": (0, -13, 0), "hips": (0.0, 0.06, 0.64), "head": (0, -32, 0), "arm_r": (-100, 2, 1.0), "blade": (-92, -14), "arm_l": (100, 2, 1.0),
                  "fist_l": 0, "hand_l": (96, 14), "palm_l": (10, 40), "hand_l_on": 1, "lift_r": 0.56, "lift_l": 0.66, "foot_r": (0.12, -0.26, -8), "foot_l": (-0.12, -0.14, 8)}),
    (0.52, {"chest": (0, -21, 0), "hips_rot": (0, -11, 0), "hips": (0.0, 0.05, 0.66), "head": (0, -28, 0), "arm_r": (-98, -2, 0.99), "blade": (-90, -18), "arm_l": (98, -2, 0.99)}),
    (0.60, {"chest": (0, -23, 0), "hips_rot": (0, -12, 0), "hips": (0.0, 0.06, 0.665), "head": (0, -30, 0), "arm_r": (-101, 3, 1.0), "blade": (-93, -12), "arm_l": (101, 3, 1.0),
            "lift_r": 0.57, "lift_l": 0.67, "hand_l_on": 1, "fist_l": 0}),
    (RISE_HAUL, {"chest": (0, 6, 0), "hips_rot": (0, 4, 0), "hips": (0.0, 0.0, 0.60), "head": (0, 2, 0), "arm_r": (-70, -18, 0.80), "blade": (-64, 10), "arm_l": (70, -18, 0.80),
                 "fist_l": 1, "hand_l_on": 0, "lift_r": 0.54, "lift_l": 0.66, "foot_r": (0.12, -0.10, -10), "foot_l": (-0.12, 0.10, 8), "heel_r": 60, "heel_l": 44}),
    (0.79, {"chest": (0, 40, 0), "hips_rot": (0, 28, 0), "hips": (0.0, 0.0, 0.36), "head": (0, 26, 0), "arm_r": (-32, -46, 0.56), "blade": (10, 6), "arm_l": (32, -46, 0.56),
            "lift_r": 0.32, "lift_l": 0.40, "foot_r": (0.15, -0.02, -16), "foot_l": (-0.15, 0.14, 12), "heel_r": 30, "heel_l": 16}),
    (RISE_LAND, {"chest": (-6, 48, 0), "hips_rot": (-6, 30, 0), "hips": (0.0, -0.03, -0.38), "head": (0, 12, 0), "arm_r": (-60, -58, 0.86), "blade": (-66, -14), "arm_l": (54, -58, 0.84),
                 "lift_r": 0, "lift_l": 0, "foot_r": (0.20, -0.14, -26), "foot_l": (-0.19, 0.20, 14), "heel_r": 16, "heel_l": 0}),
    (0.97, {"chest": (-8, 46, 0), "hips": (0.0, -0.03, -0.37), "head": (0, 2, 0), "arm_r": (-62, -56, 0.85), "blade": (-64, -12), "arm_l": (54, -56, 0.82), "heel_r": 14}),
    (1.12, {"chest": (-16, 20, 0), "hips_rot": (-14, 11, 0), "hips": (0.0, -0.02, -0.17), "head": (0, 2, 0), "arm_r": (-46, -58, 0.76), "blade": (-24, 14), "arm_l": (40, -54, 0.66),
            "lift_l": 0.015, "heel_r": 8}),
    (RISE_END, dict(GUARD)),
]
# Shadow Dash: low behind the shoulder, the blade drawn across from the left hip as it flies.
DASH_END = 0.48
DASH = [
    (0.00, {"chest": (34, 30, -4), "hips_rot": (22, 18, 0), "hips": (0.0, 0.04, -0.20), "head": (0, 10, 0), "arm_r": (74, -34, 0.66), "blade": (150, -14),
            "arm_l": (96, -40, 0.62), "fist_l": 1, "foot_r": (0.12, 0.34, -6), "lift_r": 0.03, "heel_r": 0, "foot_l": (-0.12, -0.42, 10), "heel_l": 66, "lift_l": 0.02}),
    (0.07, {"chest": (22, 38, -4), "hips_rot": (14, 24, 0), "hips": (0.0, 0.10, -0.24), "arm_r": (62, -26, 0.80), "blade": (118, -12), "foot_r": (0.12, 0.44, -6),
            "foot_l": (-0.12, -0.50, 10), "heel_l": 74}),
    (0.13, {"chest": (-16, 34, 3), "hips_rot": (-6, 20, 0), "arm_r": (-6, -12, 0.98), "blade": (6, -6)}),
    (0.185, {"chest": (-46, 26, 8), "hips_rot": (-24, 16, 0), "hips": (0.0, 0.10, -0.23), "arm_r": (-78, 0, 0.97), "blade": (-92, 4), "arm_l": (78, -20, 0.80)}),
    (0.25, {"chest": (-60, 20, 9), "hips_rot": (-32, 13, 0), "arm_r": (-108, 6, 0.93), "blade": (-134, 10), "foot_r": (0.12, 0.42, -8), "lift_r": 0, "heel_l": 60,
            "foot_l": (-0.12, -0.40, 12)}),
    (0.32, {"chest": (-58, 16, 7), "hips_rot": (-34, 11, 0), "hips": (0.0, 0.06, -0.19), "arm_r": (-110, 2, 0.92), "blade": (-136, 8), "lift_l": 0.04}),
    (DASH_END, back_to_guard([(0.0, {"blade": (-136, 8)})], 1.0)[-1][1]),
]

# The other moves: name: (keys, seconds, whether they move the upper body only while the hero runs).
MOVES = {
    "Bow": (BOW, BOW_END, True), "Cast_Shoot": (CAST_SHOOT, 0.50, True), "Cast_Raise": (CAST_RAISE, 0.70, True), "Call_Up": (CALL_UP, CALL_ROUND[1], True),
    "Block": (BLOCK, 0.50, True), "Roar": (ROAR, 0.80, True), "Hit": (HIT, 0.35, True), "Drink": (DRINK, 0.90, True),
    "Leap_Up": (LEAP_UP, 0.60, False), "Leap_Slam": (loosened(LEAP_SLAM, [(0.08, SLAM_HIT + 0.02)]), SLAM_END, False),
    "Stomp_Up": (STOMP_UP, 0.60, False), "Stomp_Slam": (STOMP_SLAM, SLAM_END, False), "Dash": (loosened(DASH, [(0.07, 0.25)]), DASH_END, False), "Soul_Rise": (RISE, RISE_END, False),
}
# From when on a move only goes back to the sword's guard: with another weapon in hand the game goes back to that
# weapon's guard instead.
SETTLE = {name: keys[-2][0] for name, (keys, _seconds, _upper) in MOVES.items() if not name.endswith("_Up")}


# --- The special moves -------------------------------------------------------------------------------

# Each weapon's own, on the right click (scripts/abilities/specials). They take all of him, and end in the
# guard of their weapon. name: weapon, the pose t into it, its length, when he is free to go on, and what else
# the game needs to know (write_strikes()).
SPECIALS = {}


def special(name, kind, sample, end, free, **facts):
    if isinstance(sample, list):
        sample = curves(back_to_guard(sample, end, kind), end)
    loose = curves(loosened([(0.0, {}), (end, {})], [(cut["from"], cut["to"]) for cut in facts.get("cuts", [])]), end)
    SPECIALS[name] = {"kind": kind, "sample": lambda t: {**sample(t), "loose": loose(t)["loose"]}, "end": end, "free": free, "facts": facts}


# The sword's: held up to the sky with all of him behind it, turned over in his hand and driven into the ground
# with both, down on one knee. It's turned over in his hands from TURN on, until BACK.
TURN, BACK = 0.40, 0.85
special("Verdict", "Sword", [
    (0.00, dict(GUARD)),
    (0.11, {"chest": (-34, 24, 2), "hips_rot": (-24, 12, 0), "hips": (0.01, -0.05, -0.23), "head": (0, 2, 0), "arm_r": (-92, -48, 0.90), "blade": (-104, -24),
            "arm_l": (16, -46, 0.62), "fist_l": 0.8}),
    (0.29, {"chest": (-8, -13, 0), "hips_rot": (-8, -4, 0), "hips": (0.0, 0.02, 0.01), "head": (0, -24, 0), "arm_r": (-16, 80, 0.96), "blade": (-20, 87),
            "arm_l": (70, -34, 0.84), "fist_l": 0.2, "heel_r": 30, "heel_l": 16, "foot_l": (-0.13, 0.17, 6), "foot_r": (0.16, -0.18, -36)}),
    (TURN, {"chest": (-6, -16, 0), "hips": (0.0, 0.02, 0.025), "head": (0, -28, 0), "arm_r": (-14, 83, 0.985), "blade": (-20, 89), "arm_l": (72, -30, 0.86), "heel_r": 34,
            "heel_l": 20, "over": 0, "grip_at": 0.10}),
    (TURN + 1.0 / FPS, {"blade": (-20, -86), "over": 1, "grip_at": -0.10}),
    # The left hand comes up to the hilt as it turns over.
    (0.48, {"chest": (0, -10, 0), "hips_rot": (-2, 0, 0), "hips": (0.0, 0.05, -0.02), "head": (0, 2, 0), "arm_r": (-12, 62, 0.76), "blade": (0, -78), "grip": 1, "grip_at": -0.10,
            "arm_l": (10, 50, 0.8), "fist_l": 1, "foot_r": (0.16, -0.24, -26), "heel_r": 44, "heel_l": 6}),
    (0.55, {"chest": (2, 38, 0), "hips_rot": (0, 18, 0), "hips": (0.0, 0.05, -0.44), "head": (0, 16, 0), "arm_r": (-12, -26, 0.92), "blade": (0, -88), "grip": 1, "grip_at": -0.10,
            "foot_l": (-0.17, 0.30, 8), "heel_l": 0, "foot_r": (0.16, -0.42, -12), "heel_r": 74}),
    (0.60, {"chest": (2, 42, 0), "hips_rot": (0, 20, 0), "hips": (0.0, 0.05, -0.47), "arm_r": (-12, -28, 0.91), "blade": (0, -88)}),
    (0.80, {"chest": (2, 38, 0), "hips_rot": (0, 18, 0), "hips": (0.0, 0.05, -0.45), "head": (0, 2, 0), "arm_r": (-12, -26, 0.92), "blade": (0, -88), "grip": 1, "heel_r": 74}),
    (BACK, {"blade": (-4, -80), "over": 1, "grip": 0.7, "grip_at": -0.10}),
    (BACK + 1.0 / FPS, {"blade": (-4, 80), "over": 0, "grip": 0.7, "grip_at": 0.10}),
    # Up again, and the sword out of the ground and over into his right hand.
    (0.92, {"chest": (-10, 14, 0), "hips_rot": (-8, 8, 0), "hips": (0.0, 0.0, -0.20), "head": (0, 2, 0), "arm_r": (-26, -24, 0.70), "blade": (-10, 60), "grip": 0.2, "grip_at": 0.10,
            "foot_l": (-0.14, 0.24, 6), "foot_r": (0.17, -0.30, -30), "heel_r": 44}),
], 1.12, 0.86, hit=0.545, turn=(TURN, TURN + 0.08), back=(BACK, BACK + 0.08))

# The axes': his own go and a great ghost of one fills either hand, and he hurls the right one from far behind him,
# sidearm, and then the left one the other way round, each with his whole body behind it; then he lifts his hands and
# his own are back in them.
special("Spirit_Axes", "Axe", [
    (0.00, dict(AXE_GUARD)),
    (0.10, {"chest": (-12, -10, 0), "hips_rot": (-14, 0, 0), "hips": (0.01, -0.03, -0.05), "head": (0, -8, 0), "arm_r": (-72, 10, 0.80), "blade": (-78, 66),
            "arm_l": (72, 8, 0.80), "blade_l": (78, 66), "blade_l_on": 1, "fist_l": 1, "open_r": 0}),
    # Wound up on the right foot, the left one off the ground.
    (0.23, {"chest": (-76, 4, 10), "hips_rot": (-52, 6, 2), "hips": (0.10, -0.12, -0.20), "head": (10, 4, 0), "arm_r": (-156, 14, 0.97), "blade": (-190, 34),
            "arm_l": (34, 10, 0.92), "blade_l": (60, 52), "foot_r": (0.24, -0.32, -64), "heel_r": 0, "foot_l": (-0.10, 0.12, -10), "lift_l": 0.09, "heel_l": 16}),
    (0.295, {"chest": (-44, 13, 4), "hips_rot": (-20, 10, 0), "hips": (0.05, 0.02, -0.20), "arm_r": (-104, 2, 1.0), "blade": (-122, 6), "arm_l": (70, 4, 0.86), "blade_l": (92, 44),
             "foot_l": (-0.16, 0.44, 10), "lift_l": 0.02, "heel_l": -6, "heel_r": 20}),
    # Out of his right hand.
    (0.34, {"chest": (2, 22, -3), "hips_rot": (10, 14, 0), "hips": (-0.02, 0.12, -0.23), "head": (0, 6, 0), "arm_r": (-28, -4, 1.0), "blade": (-34, 0), "arm_l": (108, 0, 0.88),
             "blade_l": (134, 36), "open_r": 0, "lift_l": 0, "heel_l": 0, "heel_r": 40}),
    (0.385, {"chest": (36, 24, -7), "hips_rot": (28, 15, 0), "hips": (-0.05, 0.13, -0.24), "arm_r": (34, -22, 0.96), "blade": (40, -10), "arm_l": (132, 8, 0.93),
             "blade_l": (166, 30), "open_r": 1, "foot_r": (0.17, -0.16, -36), "lift_r": 0.05, "heel_r": 44}),
    # Wound up the other way.
    (0.50, {"chest": (74, 6, -10), "hips_rot": (52, 7, -2), "hips": (-0.10, 0.04, -0.21), "head": (-10, 4, 0), "arm_r": (30, 0, 0.90), "blade": (40, 20), "arm_l": (158, 16, 0.97),
            "blade_l": (192, 32), "open_r": 0.6, "foot_r": (0.12, 0.20, 6), "lift_r": 0.08, "heel_r": 10, "foot_l": (-0.20, 0.10, 56), "heel_l": 0}),
    (0.565, {"chest": (44, 14, -4), "hips_rot": (20, 11, 0), "hips": (-0.05, 0.10, -0.21), "arm_r": (-34, -12, 0.86), "blade": (-30, 30), "arm_l": (104, 2, 1.0), "blade_l": (122, 6),
             "foot_r": (0.17, 0.50, -12), "lift_r": 0.02, "heel_r": -6, "heel_l": 22}),
    # And out of his left.
    (0.61, {"chest": (-2, 23, 3), "hips_rot": (-10, 14, 0), "hips": (0.02, 0.20, -0.24), "head": (0, 6, 0), "arm_r": (-84, -22, 0.84), "blade": (-90, 20), "arm_l": (28, -4, 1.0), "blade_l": (34, 0),
            "fist_l": 1, "lift_r": 0, "heel_r": 0, "heel_l": 42}),
    (0.66, {"chest": (-36, 25, 7), "hips_rot": (-28, 15, 0), "hips": (0.05, 0.21, -0.25), "arm_r": (-116, -24, 0.88), "blade": (-120, 6), "arm_l": (-34, -22, 0.96), "blade_l": (-40, -10),
            "fist_l": 0, "foot_l": (-0.17, 0.02, 34), "heel_l": 50}),
    (0.77, {"chest": (-34, 16, 4), "hips_rot": (-26, 10, 0), "hips": (0.04, 0.12, -0.19), "arm_r": (-92, -10, 0.86), "blade": (-70, 40), "arm_l": (-20, -44, 0.74), "blade_l": (-50, 0),
            "blade_l_on": 1, "foot_l": (-0.15, 0.20, 14), "lift_l": 0.03, "heel_l": 20, "foot_r": (0.17, 0.26, -20), "heel_r": 0}),
    # His hands to the sky, and his own axes in them.
    (0.88, {"chest": (-4, -13, 0), "hips_rot": (-8, -3, 0), "hips": (0.01, 0.04, -0.02), "head": (0, -18, 0), "arm_r": (-30, 74, 0.97), "blade": (-34, 82), "arm_l": (30, 74, 0.97),
            "blade_l": (34, 82), "fist_l": 1, "open_r": 0, "foot_l": (-0.15, 0.26, 8), "lift_l": 0, "heel_l": 0, "foot_r": (0.18, 0.02, -30), "lift_r": 0, "heel_r": 14}),
    (0.97, {"chest": (-5, -11, 0), "hips": (0.01, 0.03, -0.025), "head": (0, -15, 0), "arm_r": (-31, 72, 0.97), "blade": (-36, 84), "arm_l": (31, 72, 0.97), "blade_l": (36, 84)}),
    (1.14, {"chest": (-20, 4, 0), "hips_rot": (-18, 4, 0), "hips": (0.0, -0.02, -0.08), "head": (0, 2, 0), "arm_r": (-52, 0, 0.72), "blade": (-24, 70), "arm_l": (20, -8, 0.72),
            "blade_l": (-10, 58), "foot_l": (-0.16, 0.24, 8), "foot_r": (0.19, -0.10, -38), "heel_r": 10}),
], 1.30, 0.98, gone=0.06, ghosts=(0.10, 0.23), own=0.84, over=0.90, ghost_size=2.2,
    cuts=[{"hit": 0.34, "from": 0.25, "to": 0.36, "hands": "r"}, {"hit": 0.61, "from": 0.52, "to": 0.63, "hands": "l"}])

# The spear's: he goes on at the enemy with it whirling in both hands through a figure of eight lying on its
# side, which cuts across in front of him from the right and from the left, and ends in a thrust with all of
# him behind it, sliding on his feet.
REAP_FROM, REAP_LOOP = 0.04, 0.21
REAP_LAUNCH, REAP_HIT, REAP_FREE, REAP_END = 0.90, 0.97, 1.38, 1.66
# How wide and how steep the eight is, with the point ahead 1.
REAP_WIDE, REAP_STEEP = 1.7, 0.62


def reap_drive(t):
    """How fast he goes on (m/s, in the game's size)."""
    if t >= REAP_LAUNCH:
        return 16.0 * max(1.0 - (t - REAP_LAUNCH) / (REAP_FREE - REAP_LAUNCH), 0.0) ** 1.7
    return ramp(t, [(0.0, 0.0), (0.08, 3.6), (0.74, 3.6), (0.86, 1.2), (REAP_LAUNCH, 1.2)])


_reap_steps = curves([
    # Quick steps under the eight, a foot landing with every cut: what stands goes back as fast as he goes on.
    (0.00, {"foot_r": (0.17, -0.27, -58), "heel_r": 0, "lift_r": 0, "foot_l": (-0.10, 0.27, 2), "heel_l": 0, "lift_l": 0}),
    (0.05, {"foot_r": (0.16, -0.33, -50), "heel_r": 30}),
    (0.145, {"foot_r": (0.14, 0.03, -26), "lift_r": 0.08, "heel_r": 14, "foot_l": (-0.12, -0.02, 6), "heel_l": 0}),
    (0.25, {"foot_r": (0.13, 0.37, -14), "lift_r": 0, "heel_r": -4, "foot_l": (-0.13, -0.36, 12), "heel_l": 34, "lift_l": 0}),
    (0.355, {"foot_r": (0.13, 0.02, -14), "heel_r": 0, "foot_l": (-0.12, 0.03, 8), "lift_l": 0.08, "heel_l": 14}),
    (0.46, {"foot_r": (0.14, -0.35, -18), "heel_r": 34, "lift_r": 0, "foot_l": (-0.11, 0.37, 4), "lift_l": 0, "heel_l": -4}),
    (0.565, {"foot_r": (0.14, 0.03, -20), "lift_r": 0.08, "heel_r": 14, "foot_l": (-0.12, 0.02, 6), "heel_l": 0}),
    (0.67, {"foot_r": (0.15, 0.37, -26), "lift_r": 0, "heel_r": 0, "foot_l": (-0.13, -0.36, 10), "heel_l": 34, "lift_l": 0}),
    (0.79, {"foot_r": (0.16, 0.02, -44), "heel_r": 0, "foot_l": (-0.12, 0.10, 6), "lift_l": 0.07, "heel_l": 6}),
    (REAP_LAUNCH, {"foot_r": (0.17, -0.16, -50), "heel_r": 10, "foot_l": (-0.10, 0.46, 2), "lift_l": 0.03, "heel_l": -8}),
    (REAP_HIT, {"foot_r": (0.17, -0.44, -46), "heel_r": 44, "foot_l": (-0.10, 0.62, 2), "lift_l": 0, "heel_l": 0}),
    (REAP_FREE, {"foot_r": (0.17, -0.42, -48), "heel_r": 34, "foot_l": (-0.10, 0.58, 2), "heel_l": 0}),
    (REAP_END, {"foot_r": (0.17, -0.27, -58), "heel_r": 0, "foot_l": (-0.10, 0.27, 2)}),
], REAP_END)
_reap_thrust = curves(back_to_guard([
    (0.86, {"chest": (-60, 7, 3), "hips_rot": (-44, 4, 0), "hips": (0.04, -0.12, -0.17), "head": (4, 3, 0), "arm_r": (-138, -46, 0.88), "elbow_r": 0, "blade": (4, 3),
            "grip": 1, "grip_at": 0.46, "fist_l": 1, "arm_l": (0, -40, 0.8)}),
    (REAP_LAUNCH, {"chest": (-62, 8, 3), "hips_rot": (-45, 5, 0), "hips": (0.04, -0.12, -0.18), "arm_r": (-140, -46, 0.89), "blade": (4, 3), "grip_at": 0.46}),
    (0.945, {"chest": (-22, 22, 0), "hips_rot": (-10, 13, 0), "hips": (0.0, 0.10, -0.22), "arm_r": (-50, -44, 0.74), "blade": (2, 1), "grip_at": 0.30}),
    (REAP_HIT, {"chest": (6, 30, 0), "hips_rot": (8, 17, 0), "hips": (-0.01, 0.21, -0.27), "head": (0, 4, 0), "arm_r": (4, -20, 0.98), "blade": (1, 0), "grip_at": 0.14}),
    # Leaning back against the slide.
    (1.10, {"chest": (5, 25, 0), "hips_rot": (7, 14, 0), "hips": (-0.01, 0.16, -0.28), "arm_r": (4, -21, 0.98), "blade": (1, 0)}),
    (1.28, {"chest": (2, 21, 0), "hips_rot": (5, 12, 0), "hips": (-0.01, 0.12, -0.25), "arm_r": (3, -23, 0.97), "blade": (1, 1), "grip_at": 0.14}),
    (1.44, {"chest": (-24, 13, 0), "hips_rot": (-16, 8, 0), "hips": (0.0, 0.04, -0.17), "arm_r": (-62, -44, 0.68), "blade": (3, 3), "grip_at": 0.30}),
], REAP_END, "Spear"), REAP_END)


def reap(t):
    # A loop of the eight on his right, one on his left, and so on; u goes round one of them.
    at = max(t - REAP_FROM, 0.0) / REAP_LOOP
    side = 1.0 if int(at) % 2 == 0 else -1.0
    u = 2.0 * math.pi * (at % 1.0)
    out = side * math.sin(u / 2.0)
    way = unit((REAP_WIDE * out, math.cos(u), -REAP_STEEP * math.sin(u)))
    # His waist goes ahead of the spear.
    lead = math.sin(math.pi * (at + 0.16)) if at > 0.0 else 0.0
    values = {
        "hips": (0.05 * out, 0.03, -0.16 - 0.03 * abs(lead)), "hips_rot": (-6.0 - 26.0 * lead, 9.0, 4.0 * out),
        "chest": (-8.0 - 50.0 * lead, 16.0, 7.0 * lead), "head": (-6.0 * lead, 4.0, 0.0),
        "arm_r": (-16.0 - 44.0 * out, -34.0 + 16.0 * way[2], 0.70 + 0.10 * abs(out)), "blade": heading(way),
        "grip": 1.0, "grip_at": 0.32, "fist_l": 1.0, "arm_l": (0.0, -40.0, 0.8),
    }
    values = melt(SPEAR_GUARD, values, X._ramp(t / 0.12))
    if t > 0.74:
        values = melt(values, _reap_thrust(max(t, 0.86)), X._ramp((t - 0.74) / 0.13))
    steps = _reap_steps(t)
    for channel in ("foot_r", "foot_l", "heel_r", "heel_l", "lift_r", "lift_l"):
        values[channel] = steps[channel]
    return values


special("Reaping_Thrust", "Spear", reap, REAP_END, REAP_FREE, drive=reap_drive, over=REAP_HIT + 0.13,
        cuts=[{"hit": REAP_FROM + REAP_LOOP * k, "from": REAP_FROM + REAP_LOOP * k - 0.075, "to": REAP_FROM + REAP_LOOP * k + 0.075, "hands": "r"} for k in (1, 2, 3)]
        + [{"hit": REAP_HIT, "from": 0.915, "to": 1.0, "hands": "r", "thrust": True}])

# The daggers': both run out on chains, and he plants his feet and whirls them round him to the left, one opposite the
# other: each arm sweeps its chain across in front of him, lifts it over his head and brings it down again on its own
# side, half a turn after the other one, and hips and shoulders go round under them. The last turn is a low lash over
# the ground, and they snap back into his hands.
STORM_OUT, STORM_FULL, STORM_LASH, STORM_LASHED, STORM_BACK, STORM_FREE, STORM_END = 0.08, 0.32, 1.10, 1.46, 1.60, 1.66, 1.98
# Where the right one is as they run out (degrees round him, 0 ahead, + to his left, growing), and how fast they go
# round once they're at full swing (degrees a second).
STORM_FROM, STORM_SPEED = -96.0, 860.0
# The chains' reach their way is made for (m), and how much farther the lash goes.
STORM_REACH, LASH_REACH = 4.2, 1.1
# His stance: wide, the left foot ahead.
PLANTED = {"foot_l": (-0.28, 0.24, 14), "foot_r": (0.32, -0.23, -46), "heel_r": 0, "heel_l": 0, "lift_r": 0, "lift_l": 0}
# The way of the right hand, as seen from the shoulder: where its blade is, (right, ahead, up), how far it reaches.
SWING = [(-120, (0.98, 0.08, 0.14), 0.97), (-75, (0.68, 0.72, 0.0), 0.97), (-30, (-0.05, 1.0, -0.04), 0.95), (15, (-0.72, 0.68, 0.10), 0.86),
         (55, (-0.78, 0.42, 0.52), 0.86), (95, (-0.42, 0.28, 0.92), 0.95), (140, (0.04, 0.0, 1.0), 0.97), (185, (0.50, -0.32, 0.86), 0.97),
         (218, (0.88, -0.24, 0.48), 0.97), (240, (0.98, 0.08, 0.14), 0.97)]
# It goes so far (degrees) ahead of its blade.
SWING_LEAD = 32.0


def swing_at(th, hand="r"):
    """The direction and reach of the arm that swings a chain whose blade is at th."""
    if hand == "l":
        # They go round the same way, so the left one's is the right one's way mirrored and run backward.
        way, reach = swing_at(-th - 2.0 * SWING_LEAD)
        return (-way[0], way[1], way[2]), reach
    xs = [k[0] for k in SWING]
    x = xs[0] + (th - xs[0]) % 360.0
    way = []
    for index in range(4):
        ys = [k[1][index] if index < 3 else k[2] for k in SWING]
        way.append(X._hermite(x, xs, ys, X._tangents(xs, ys, True, 360.0), True, 360.0))
    return unit(way[:3]), way[3]


def storm_turn(t):
    """How far round the right one is t into it (degrees); the left one is half a turn on."""
    if t <= STORM_FULL:
        run = max(t - STORM_OUT + 0.03, 0.0)
        return STORM_FROM + 0.5 * STORM_SPEED * run * run / (STORM_FULL - STORM_OUT + 0.03)
    th = storm_turn(STORM_FULL) + STORM_SPEED * (min(t, STORM_LASH) - STORM_FULL)
    if t > STORM_LASH:
        # Once more, and faster and faster.
        run, whole = min(t, STORM_LASHED) - STORM_LASH, STORM_LASHED - STORM_LASH
        th += STORM_SPEED * run + (400.0 - STORM_SPEED * whole) * (run / whole) ** 2
    if t > STORM_LASHED:
        # They run out of swing as they come in.
        speed, whole = STORM_SPEED + 2.0 * (400.0 / (STORM_LASHED - STORM_LASH) - STORM_SPEED), STORM_BACK - STORM_LASHED
        th += speed * whole * (1.0 - (1.0 - min((t - STORM_LASHED) / whole, 1.0)) ** 3) / 3.0
    return th


def storm_low(t):
    return X._ramp((t - STORM_LASH) / 0.14)


def whirling(th, low=0.0):
    """Whirling them, the right one's blade at th; low (0..1): bent down into the last lash."""
    a = math.radians(th)
    values = dict(PLANTED)
    values["hips"] = (0.05 * math.sin(a), -0.01 - 0.04 * math.cos(a) + 0.03 * low, -0.20 + 0.018 * math.cos(2.0 * a) - 0.11 * low)
    values["hips_rot"] = (-6.0 + 20.0 * math.sin(a + math.radians(62.0)), 4.0 - 4.0 * math.cos(a) + 9.0 * low, 5.0 * math.sin(a))
    yaw = 40.0 * math.sin(a + math.radians(40.0))
    values["chest"] = (yaw, 5.0 - 9.0 * math.cos(a) + 22.0 * low, 15.0 * math.sin(a))
    values["head"] = (0.25 * yaw, 5.0 - 3.0 * low, -4.0 * math.sin(a))
    for hand, at in (("r", th), ("l", th + 180.0)):
        way, reach = swing_at(at, hand)
        way = unit((way[0], way[1], way[2] - 0.45 * low * max(0.0, 1.0 - max(way[2], 0.0) * 1.6)))
        values["arm_" + hand] = heading(way) + (reach,)
        values["blade" if hand == "r" else "blade_l"] = (at + 8.0, -6.0 - 8.0 * low)
    values["blade_l_on"] = 1
    values["fist_l"] = 1
    return full(values)


# Both in again with a pull, and into the guard.
_storm_in = curves(back_to_guard([
    (STORM_LASHED, {**PLANTED, "hips": (0.0, 0.02, -0.27), "hips_rot": (6, 12, 0), "chest": (10, 26, 0), "head": (0, 8, 0), "arm_r": (-20, -20, 0.86), "blade": (4, -4),
                    "arm_l": (64, -8, 0.86), "blade_l": (40, 0), "blade_l_on": 1, "fist_l": 1}),
    (STORM_BACK, {"hips": (0.0, -0.05, -0.21), "hips_rot": (-6, 8, 0), "chest": (-6, 12, 0), "head": (0, 4, 0), "arm_r": (-80, -42, 0.72), "blade": (0, 14), "arm_l": (62, -42, 0.72),
                  "blade_l": (-10, 22), **PLANTED}),
], STORM_END, "Daggers"), STORM_END)


def storm(t):
    th = storm_turn(t)
    values = melt(DAGGERS_GUARD, whirling(th, storm_low(t)), X._ramp(t / 0.12))
    # Wound up further than the whirl ever is, for a moment.
    coil = X._ramp(t / 0.09) * (1.0 - X._ramp((t - 0.11) / 0.14))
    values["chest"] = (values["chest"][0] - 22.0 * coil, values["chest"][1] + 8.0 * coil, values["chest"][2])
    values["hips_rot"] = (values["hips_rot"][0] - 12.0 * coil,) + tuple(values["hips_rot"][1:])
    step = min(max(t / 0.12, 0.0), 1.0)
    for foot in ("lift_l", "lift_r"):
        values[foot] = (0.03 * math.sin(math.pi * step),)
    if t > STORM_LASHED - 0.05:
        values = melt(values, _storm_in(max(t, STORM_LASHED)), X._ramp((t - STORM_LASHED + 0.05) / 0.14))
    return values


def storm_chain(t, hand):
    """Where the blade on that hand's chain is: (right, ahead, up) in m."""
    a = math.radians(storm_turn(t) + (0.0 if hand == "r" else 180.0))
    low = storm_low(t)
    reach = STORM_REACH * ramp(t, [(0.0, 0.3), (STORM_OUT, 0.3), (STORM_FULL, 1.0), (STORM_LASH, 1.0), (STORM_LASH + 0.16, LASH_REACH), (STORM_LASHED, LASH_REACH), (STORM_END, LASH_REACH)])
    # Lower in front of him than behind, one a little over the other, and close to the ground in the lash.
    height = (1.20 - 0.26 * math.cos(a) + (0.07 if hand == "r" else -0.07)) * (1.0 - low) + (0.42 - 0.10 * math.cos(a)) * low
    return -math.sin(a) * reach, math.cos(a) * reach, height


special("Chain_Storm", "Daggers", storm, STORM_END, STORM_FREE, out=STORM_OUT, lash=STORM_LASH, reel=STORM_LASHED, back=STORM_BACK, reach=STORM_REACH, chains=storm_chain)


# --- Writing the clips -------------------------------------------------------------------------------

def _channelbag(action):
    """The F-curves of an action's first slot (Blender's layered actions)."""
    return action.layers[0].strips[0].channelbag(action.slots[0])


def reverse(name, source):
    """A new action with the source's keys in reverse order (its last frame first)."""
    reversed_action = bpy.data.actions.new(name)
    slot = reversed_action.slots.new(id_type='OBJECT', name="Hero")
    bag = reversed_action.layers.new("Layer").strips.new(type='KEYFRAME').channelbags.new(slot)
    start, end = source.frame_range
    for curve_in in _channelbag(source).fcurves:
        curve = bag.fcurves.new(curve_in.data_path, index=curve_in.array_index)
        for key in curve_in.keyframe_points:
            point = curve.keyframe_points.insert(start + end - key.co.x, key.co.y, options={'FAST'})
            point.interpolation = 'LINEAR'
        curve.update()
    reversed_action.use_frame_range = False
    return reversed_action


def retime(actions, factor):
    """Moves every key of the library's clips: they were read at the scene's old frame rate."""
    for action in actions.values():
        for curve in _channelbag(action).fcurves:
            for key in curve.keyframe_points:
                key.co.x *= factor
                key.handle_left.x *= factor
                key.handle_right.x *= factor
            curve.update()


def frames_of(rig, sample, seconds, loop=False, lead=0.0):
    """The poses of sample(time) -> channels, one per frame, and the farthest a leg had to stretch. lead: how long (s)
    before it starts it has been under way: what's carried between frames comes from there."""
    count = int(round(seconds * FPS)) + 1
    memory = {}
    poses, stretch = [], 0.0
    for k in range(int(round(lead * FPS)), 0, -1):
        rig.solve(sample(-k / FPS), memory)
    if loop:
        # Run into the loop once, so what's carried between frames meets itself.
        for k in range(count):
            rig.solve(sample(k / FPS), memory)
    for k in range(count):
        pose, notes = rig.solve(sample(min(k / FPS, seconds)), memory)
        poses.append(pose)
        stretch = max(stretch, notes["stretch"])
    return poses, stretch


RUN_SECONDS = 0.6
# Moves that keep to the upper body while the hero runs.
UPPER = set(STRIKES) | {name for name, (_keys, _seconds, upper) in MOVES.items() if upper}


def made(rig, only=None):
    """Every move made here: {game name: (poses, seconds)}."""
    result = {}

    def add(name, sample, seconds, loop=False, lead=0.0):
        if only and not any(name.startswith(o) for o in only):
            return
        poses, stretch = frames_of(rig, sample, seconds, loop, lead)
        if stretch > 1.02:
            print("STRETCH %s %.2f" % (name, stretch))
        result[name] = (poses, seconds)
    for kind in GUARDS:
        keys, seconds = idle_keys(kind)
        add(clip_of(kind, "Idle"), curves(keys, seconds, True), seconds, True)
        keys, seconds = rest_keys(kind)
        add(clip_of(kind, "Rest"), curves(keys, seconds, True), seconds, True)
        for name, heading in HEADINGS.items():
            add(clip_of(kind, name), lambda t, h=heading, k=kind: run_pose(t / RUN_SECONDS, h, RUN_SECONDS, k), RUN_SECONDS, True)
    for name, s in STRIKES.items():
        add(name, s["sample"], s["end"], lead=LEAD)
    for name, (keys, seconds, _upper) in MOVES.items():
        add(name, curves(keys, seconds), seconds)
    for name, s in SPECIALS.items():
        add(name, s["sample"], s["end"])
    return result


def build(hero, actions):
    """The game's clips as actions on the hero's rig: {game name: action}. hero: the armature;
    actions: the animation libraries' clips by name (hero.load_libraries())."""
    scene = bpy.context.scene
    retime(actions, FPS / scene.render.fps)
    scene.render.fps = FPS
    keep = {}
    for game_name, clip in CLIPS.items():
        action = actions[clip]
        action.name = game_name
        keep[game_name] = action
    for game_name, clip in REVERSED.items():
        keep[game_name] = reverse(game_name, actions[clip])
    rig = X.Rig(hero, X.finger_poses(actions["Sword_Idle"], actions["Idle_Loop"]))
    for name, (poses, _seconds) in made(rig).items():
        keep[name] = rig.write(name, poses, FPS, name in UPPER)
    write_strikes(rig)
    return keep


# --- What the game needs to know about the strikes ---------------------------------------------------

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
STRIKES_FILE = os.path.join(ROOT, "scripts", "player", "strike_moves.gd")
# How many places of the blade's path a trail is drawn through, and where along the weapon the trail's
# inner edge runs (share of its length from the hand).
PATH_POINTS = 25
INNER_SHARE = 0.45
# The plain weapon of each family, whose length the paths are drawn with (models/items).
PLAIN = {"Sword": "sword", "Axe": "axes", "Daggers": "daggers", "Spear": "spear"}


def weapon_length(kind):
    """From the middle of the grip to the far end of that family's plain weapon (m), out of its glTF."""
    with open(os.path.join(ROOT, "models", "items", "%s.gltf" % PLAIN[kind])) as file:
        document = json.load(file)
    tops = [document["accessors"][primitive["attributes"]["POSITION"]]["max"][1]
            for mesh in document["meshes"] for primitive in mesh["primitives"]]
    return max(tops)


def blade_path(rig, sample, start, end, length, hand="r", chain=None, lead=0.0):
    """Where the blade in that hand is from start to end of a move (sample: its pose at a time): (inner points,
    tip points), even in time, in the game's axes for the model (x to its left, y up, z ahead). length: of the
    weapon; chain: the blade is out on one, and this says where; lead: as for frames_of()."""
    memory = {}
    for k in range(-int(round(lead * FPS)), int(start * FPS)):
        rig.solve(sample(k / FPS), memory)
    inner, outer = [], []
    for k in range(PATH_POINTS):
        c = sample(start + (end - start) * k / (PATH_POINTS - 1))
        _pose, notes = rig.solve(c, memory)
        grip, blade = notes["grip" if hand == "r" else "grip_l"]
        tip = grip + blade * length
        if chain:
            right, ahead, up = chain(start + (end - start) * k / (PATH_POINTS - 1), hand)
            tip = Vector((-right, -ahead, up)) / SCALE
        for points, share in ((inner, INNER_SHARE), (outer, 1.0)):
            p = grip.lerp(tip, share)
            points.append((p.x, p.z, -p.y))
    return inner, outer


def gd(value):
    """A value the way GDScript writes it."""
    if isinstance(value, bool):
        return "true" if value else "false"
    if isinstance(value, tuple):
        return "Vector%d(%s)" % (len(value), ", ".join("%.3f" % v for v in value))
    if isinstance(value, list):
        return "PackedVector3Array([%s])" % ", ".join(gd(v) for v in value) if isinstance(value[0], tuple) else "PackedFloat32Array([%s])" % ", ".join(gd(v) for v in value)
    return "%.3f" % value


def written_special(rig, name, move):
    """The lines about a special move."""
    facts = dict(move["facts"])
    cuts = facts.pop("cuts", [])
    chain, drive = facts.pop("chains", None), facts.pop("drive", None)
    rows = [k / FPS for k in range(int(round(move["end"] * FPS)) + 1)]
    if drive:
        facts["drive"] = [float(drive(t)) for t in rows]
    line = '\t&"%s": {"free": %.3f, "end": %.3f, ' % (name, move["free"], move["end"])
    line += "".join('"%s": %s, ' % (key, gd(value)) for key, value in facts.items())
    if chain:
        # (Right, ahead, up) to the model's axes.
        line += '"blades": [%s], ' % ", ".join(gd([(-r, u, a) for r, a, u in (chain(t, hand) for t in rows)]) for hand in "rl")
    lines = [line + '"cuts": [']
    length = weapon_length(move["kind"]) * move["facts"].get("ghost_size", 1.0)
    for cut in cuts:
        lines.append('\t\t{"hit": %.3f, "from": %.3f, "to": %.3f, "thrust": %s, "paths": [' % (cut["hit"], cut["from"], cut["to"], gd(cut.get("thrust", False))))
        for hand in cut["hands"]:
            inner, outer = blade_path(rig, move["sample"], cut["from"], cut["to"], length, hand, chain)
            lines += ["\t\t\t[%s," % gd(inner), "\t\t\t\t%s]," % gd(outer)]
        lines.append("\t\t]},")
    return lines + ["\t]},"]


def write_strikes(rig):
    """scripts/player/strike_moves.gd: when each strike lands and may be followed, and the blade's path; the same
    for the special moves."""
    lines = ["class_name StrikeMoves", "extends RefCounted",
             "## The hero's strikes as its clips play them. Written by art/blender/hero_moves.py with the model: don't",
             "## edit. Seconds at the clip's own speed: hit (the blade lands), next (the following strike may start),",
             "## end (the clip's length), from and to (its trail is drawn). step: how far (m) the hero steps into it.",
             "## arc and reach: the share of the weapon's arc it takes in, and of its reach. paths: for each blade that",
             "## cuts, where its inner edge and its tip are between from and to, even in time, in the model's space.", "",
             "const SLAM_HIT := %.3f" % SLAM_HIT,
             "## The bow is drawn at BOW_DRAWN, and the arrow leaves it at BOW_RELEASE.",
             "const BOW_DRAWN := %.3f" % BOW_DRAWN, "const BOW_RELEASE := %.3f" % BOW_RELEASE,
             "## Soul_Rise: the chains break out of him, he hauls them in, he's back on the ground and he may go on.",
             "const RISE_BURST := %.3f" % RISE_BURST, "const RISE_HAUL := %.3f" % RISE_HAUL, "const RISE_LAND := %.3f" % RISE_LAND, "const RISE_FREE := %.3f" % RISE_FREE,
             "## Call_Up: from the first to the second it goes round for as long as he holds his weapon up.",
             "const CALL_ROUND := Vector2(%.3f, %.3f)" % CALL_ROUND,
             "## From when on a move every weapon shares only goes back to the sword's guard.",
             "const SETTLE: Dictionary[StringName, float] = {%s}" % ", ".join('&"%s": %.3f' % item for item in SETTLE.items()), "",
             "static var ALL: Dictionary[StringName, Dictionary] = {"]
    for name, s in STRIKES.items():
        lines.append('\t&"%s": {"hit": %.3f, "next": %.3f, "end": %.3f, "from": %.3f, "to": %.3f, "step": %.2f, "thrust": %s, "arc": %.2f, "reach": %.2f, "paths": ['
                     % (name, s["hit"], s["next"], s["end"], s["trail"][0], s["trail"][1], s["step"], "true" if s["thrust"] else "false", s["arc"], s["reach"]))
        for hand in s["hands"]:
            inner, outer = blade_path(rig, s["sample"], *s["trail"], weapon_length(name.split("_")[0]), hand, lead=LEAD)
            lines.append('\t\t[%s,' % gd(inner))
            lines.append('\t\t\t%s],' % gd(outer))
        lines.append('\t]},')
    lines += ["}", "",
              "## The special moves, each its weapon's own. free: he may go on from then; over: its last blow has landed, and a",
              "## strike may cut the rest short. cuts: what the blade does, as in ALL.",
              "## Verdict: turned over in his hand during turn, back again during back, into the ground at hit. Spirit_Axes:",
              "## his own axes are gone at gone and back at own, a ghost of one, ghost_size times as big, grows in each hand",
              "## during ghosts, and leaves it at its cut's hit. Reaping_Thrust: drive is how fast he goes on (m/s, a row every",
              "## 1/%d s). Chain_Storm: the chains run out from out on, the last, low turn begins at lash, and he pulls them in" % FPS,
              "## from reel to back. blades: where the right and the left one are (m, the hero's left +X and ahead +Z, a row",
              "## every 1/%d s) with chains reach long." % FPS,
              "static var SPECIALS: Dictionary[StringName, Dictionary] = {"]
    for name, move in SPECIALS.items():
        lines += written_special(rig, name, move)
    lines.append("}")
    with open(STRIKES_FILE, "w") as file:
        file.write("\n".join(lines) + "\n")
