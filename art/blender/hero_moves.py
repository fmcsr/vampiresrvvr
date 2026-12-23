"""The hero's moves. Most are made here, key by key (posing.py turns the keys into poses): the guard, the
runs in eight directions, each weapon's chain of three strikes, the Whirlwind's spin, the bow shot and
the casts. A few still come from the Universal Animation Library. hero.py calls build() when it exports
the model; the clips go into models/hero/hero.gltf under the game's names.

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

# The guard: side on, weight low, the sword low on the right with its point toward the enemy.
GUARD = {
    "hips": (0.01, -0.03, -0.075), "hips_rot": (-24, 5, 0), "chest": (-28, 7, 1), "head": (0, 3, 0),
    "arm_r": (-44, -58, 0.84), "elbow_r": 8, "blade": (-16, -20), "arm_l": (34, -52, 0.60), "elbow_l": 0, "fist_l": 0.55,
    "hand_l_on": 0, "grip": 0, "grip_at": -0.1,
    "foot_l": (-0.12, 0.20, 4), "foot_r": (0.17, -0.22, -46), "heel_r": 8, "heel_l": 0, "lift_r": 0, "lift_l": 0,
}


def idle_keys():
    """Slow breath and a shift of the weight; the sword's point drifts a little."""
    breath = {"hips": (0.018, -0.035, -0.084), "chest": (-29, 9, 1.5), "head": (0, 2, 0), "arm_r": (-45, -56.5, 0.85),
              "blade": (-14, -17), "arm_l": (35, -50, 0.61)}
    sway = {"hips": (-0.004, -0.024, -0.072), "chest": (-27, 6, 0), "arm_r": (-43, -58.5, 0.835), "blade": (-18, -22),
            "arm_l": (33, -53, 0.595)}
    return [(0.0, GUARD), (0.9, breath), (1.9, sway), (2.8, GUARD)], 2.8


def run_pose(phase, heading, seconds):
    """The run at phase (0..1, the right foot landing at 0) going heading degrees left of where the hero
    faces. The hips turn half way toward it, the chest a little, the head not at all; the feet travel
    along the way it goes. Going back, the legs step backward under hips turned half way from there."""
    speed = RUN_SPEED / SCALE
    back = abs(heading) > 100
    share = abs(math.sin(math.radians(heading)))
    hips_yaw = wrap(heading - 180.0) * 0.5 if back else heading * 0.5
    chest_yaw = hips_yaw * 0.4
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
    values["hips"] = (0.014 * onto_right, 0.0, low + (0.030 if not back else 0.018) * bob)
    lean = (15.0 if not back else -1.0) - 4.0 * share * (not back)
    swing = 9.0 * (1.0 if not back else -0.7)
    pelvis_yaw = hips_yaw + swing * lead * (1.0 - 0.4 * share)
    turned = chest_yaw - swing * 1.25 * lead * (1.0 - 0.3 * share)
    away = math.radians(heading - pelvis_yaw)
    values["hips_rot"] = (pelvis_yaw, lean * 0.55 * math.cos(away) + 3.0, -lean * 0.55 * math.sin(away) - 3.5 * onto_right)
    away = math.radians(heading - turned)
    values["chest"] = (turned, lean * math.cos(away) + 2.0 + 1.5 * bob, -lean * math.sin(away) + 2.0 * onto_right)
    values["head"] = (0.0, 5.0 - bob, 0.0)
    # The sword trails low behind on the right, swept out so the wrist holds it without wringing; the left
    # arm pumps.
    values["arm_r"] = (-146.0 + turned * 0.6 - 5.0 * lead, -47.0 + 4.0 * bob, 0.90)
    values["blade"] = (-130.0 + turned * 0.5 - 7.0 * lead, -13.0 - 4.0 * bob)
    values["elbow_r"] = (40.0,)
    values["arm_l"] = (-12.0 + turned, -76.0 + 47.0 * lead * (0.75 if back else 1.0), 0.63 - 0.05 * lead)
    values["elbow_l"] = (0.0,)
    values["fist_l"] = (0.85,)
    return values


# --- Strikes -----------------------------------------------------------------------------------------

# A strike: its keys; when it lands ("hit"), when the next one of the chain may start ("next") and when
# the guard is back ("end"); the blade's fast stretch, for its trail ("trail"); how far the hero steps
# into it when it stands ("step", m in the game).
STRIKES = {}


def strike(name, keys, hit, follow, end, trail, step=0.25):
    STRIKES[name] = {"keys": back_to_guard(keys, end), "hit": hit, "next": follow, "end": end, "trail": trail, "step": step}


def back_to_guard(keys, end):
    """keys, ending in the guard: its angles taken the short way round from the last ones."""
    guard = dict(GUARD)
    for channel in ("blade", "arm_r", "arm_l"):
        last = [values[channel] for _time, values in keys if channel in values]
        if last:
            azimuth = guard[channel][0]
            guard[channel] = (last[-1][0] + wrap(azimuth - last[-1][0]),) + tuple(guard[channel][1:])
    return keys + [(end, guard)]


# The sword: a forehand cut down from the right shoulder, a backhand rising from the left hip, and a wide
# two-handed sweep with a long lunge.
strike("Sword_1", [
    (0.00, {"chest": (-38, 4, 2), "hips_rot": (-20, 4, 0), "hips": (0.02, -0.05, -0.085), "head": (2, 3, 0), "arm_r": (-88, 14, 0.80),
            "elbow_r": 0, "blade": (-150, 42), "arm_l": (18, -24, 0.72), "fist_l": 0.3, "foot_l": (-0.12, 0.18, 6),
            "foot_r": (0.17, -0.24, -38), "heel_r": 20, "lift_r": 0, "heel_l": 0, "lift_l": 0}),
    (0.055, {"chest": (-52, 1, 5), "hips_rot": (-30, 3, 0), "hips": (0.03, -0.07, -0.095), "arm_r": (-106, 28, 0.80), "blade": (-170, 54),
             "arm_l": (4, -12, 0.82), "foot_r": (0.16, -0.20, -30), "lift_r": 0.05, "heel_r": 40}),
    (0.115, {"chest": (-15, 9, 1), "hips_rot": (2, 6, 0), "hips": (0.0, 0.04, -0.10), "arm_r": (-40, 13, 0.95), "blade": (-74, 16),
             "arm_l": (40, -34, 0.62), "foot_r": (0.11, 0.16, -14), "lift_r": 0.05, "heel_r": 8}),
    (0.140, {"chest": (4, 12, -2), "hips_rot": (12, 7, 0), "arm_r": (-2, -2, 0.99), "blade": (-20, -4), "foot_r": (0.10, 0.30, -8),
             "lift_r": 0, "heel_r": 0, "heel_l": 18}),
    (0.165, {"chest": (20, 14, -4), "hips_rot": (19, 8, 0), "hips": (-0.02, 0.09, -0.115), "arm_r": (37, -14, 0.97), "blade": (40, -18),
             "arm_l": (96, -46, 0.58)}),
    (0.200, {"chest": (34, 15, -5), "hips_rot": (24, 8, 0), "arm_r": (64, -24, 0.87), "blade": (102, -26)}),
    (0.260, {"chest": (42, 14, -4), "hips_rot": (26, 8, 0), "hips": (-0.03, 0.10, -0.12), "arm_r": (80, -27, 0.73), "blade": (140, -20),
             "arm_l": (130, -44, 0.60), "foot_l": (-0.13, -0.16, 22), "heel_l": 34}),
    (0.420, {"chest": (41, 10, -3), "hips_rot": (24, 6, 0), "hips": (-0.02, 0.07, -0.10), "arm_r": (86, -16, 0.64), "blade": (160, 2),
             "arm_l": (118, -48, 0.60), "foot_r": (0.10, 0.28, -8), "foot_l": (-0.13, -0.17, 24), "heel_l": 28, "elbow_r": 0}),
], hit=0.135, follow=0.40, end=0.78, trail=(0.085, 0.235), step=0.32)

strike("Sword_2", [
    (0.00, {"chest": (40, 10, -3), "hips_rot": (24, 6, 0), "hips": (-0.02, 0.06, -0.10), "head": (-2, 3, 0), "arm_r": (86, -16, 0.64),
            "elbow_r": 0, "blade": (160, 0), "arm_l": (116, -46, 0.60), "fist_l": 0.3, "foot_r": (0.10, 0.26, -8), "heel_r": 0,
            "lift_r": 0, "foot_l": (-0.13, -0.18, 24), "heel_l": 30, "lift_l": 0}),
    (0.050, {"chest": (51, 13, -5), "hips_rot": (32, 7, 0), "hips": (-0.03, 0.02, -0.12), "arm_r": (95, -26, 0.64), "blade": (170, -20),
             "arm_l": (104, -36, 0.66), "foot_l": (-0.14, -0.10, 18), "lift_l": 0.05, "heel_l": 34}),
    (0.105, {"chest": (18, 11, -1), "hips_rot": (6, 6, 0), "hips": (0.0, 0.05, -0.105), "arm_r": (48, -12, 0.93), "blade": (82, -10),
             "arm_l": (62, -34, 0.70), "foot_l": (-0.12, 0.20, 8), "lift_l": 0.04, "heel_l": 6}),
    (0.130, {"chest": (1, 8, 2), "hips_rot": (-6, 5, 0), "arm_r": (8, 0, 1.0), "blade": (20, 1), "foot_l": (-0.12, 0.31, 4), "lift_l": 0,
             "heel_l": 0, "heel_r": 20}),
    (0.155, {"chest": (-15, 5, 5), "hips_rot": (-15, 4, 0), "hips": (0.02, 0.07, -0.09), "arm_r": (-31, 11, 0.99), "blade": (-38, 15),
             "arm_l": (64, -30, 0.78)}),
    (0.190, {"chest": (-29, 2, 7), "hips_rot": (-22, 3, 0), "arm_r": (-56, 21, 0.95), "blade": (-78, 33)}),
    (0.250, {"chest": (-37, 0, 7), "hips_rot": (-26, 3, 0), "hips": (0.03, 0.06, -0.075), "arm_r": (-69, 29, 0.88), "blade": (-101, 54),
             "arm_l": (74, -26, 0.80), "foot_r": (0.15, -0.04, -28), "heel_r": 30}),
    (0.420, {"chest": (-40, 0, 5), "hips_rot": (-26, 3, 0), "hips": (0.03, 0.03, -0.08), "arm_r": (-80, 31, 0.80), "blade": (-132, 60),
             "arm_l": (60, -34, 0.72), "foot_l": (-0.12, 0.28, 4), "foot_r": (0.16, -0.08, -32), "heel_r": 26}),
], hit=0.125, follow=0.40, end=0.80, trail=(0.075, 0.225), step=0.30)

strike("Sword_3", [
    (0.00, {"chest": (-40, 0, 5), "hips_rot": (-26, 3, 0), "hips": (0.03, 0.02, -0.08), "head": (3, 3, 0), "arm_r": (-80, 31, 0.80),
            "elbow_r": 0, "blade": (-132, 60), "arm_l": (50, -34, 0.72), "fist_l": 0.6, "grip": 0, "grip_at": -0.1,
            "foot_l": (-0.12, 0.26, 4), "foot_r": (0.16, -0.10, -32), "heel_r": 20, "heel_l": 0, "lift_r": 0, "lift_l": 0}),
    (0.090, {"chest": (-68, 5, 7), "hips_rot": (-42, 5, 2), "hips": (0.06, -0.09, -0.14), "arm_r": (-122, 12, 0.74), "blade": (-192, 24),
             "grip": 0.55, "foot_r": (0.22, -0.32, -52), "heel_r": 0}),
    (0.170, {"chest": (-77, 8, 7), "hips_rot": (-47, 7, 2), "hips": (0.07, -0.12, -0.165), "head": (0, 5, 0), "arm_r": (-131, 4, 0.74),
             "blade": (-203, 12), "grip": 1, "lift_r": 0, "heel_r": 12, "heel_l": -4}),
    (0.235, {"chest": (-28, 13, 3), "hips_rot": (-8, 9, 0), "hips": (0.0, 0.06, -0.17), "arm_r": (-56, 0, 0.92), "blade": (-100, 4), "grip": 1,
             "foot_r": (0.14, 0.14, -18), "lift_r": 0.07, "heel_r": 14}),
    (0.265, {"chest": (0, 17, 0), "hips_rot": (10, 10, 0), "hips": (-0.01, 0.13, -0.18), "arm_r": (-7, -4, 0.98), "blade": (-32, -4), "grip": 0.9,
             "foot_r": (0.12, 0.44, -8), "lift_r": 0.01, "heel_r": -6, "heel_l": 30}),
    (0.295, {"chest": (28, 19, -3), "hips_rot": (24, 11, 0), "arm_r": (42, -8, 0.98), "blade": (34, -9), "grip": 0.35, "arm_l": (92, -30, 0.7),
             "foot_r": (0.12, 0.50, -6), "lift_r": 0, "heel_r": 0}),
    (0.335, {"chest": (53, 20, -6), "hips_rot": (34, 11, 0), "hips": (-0.03, 0.17, -0.20), "arm_r": (82, -10, 0.92), "blade": (102, -11), "grip": 0,
             "arm_l": (138, -14, 0.86), "foot_l": (-0.17, -0.24, 30), "heel_l": 52}),
    (0.400, {"chest": (69, 19, -7), "hips_rot": (40, 11, 0), "arm_r": (106, -10, 0.82), "blade": (148, -6), "arm_l": (156, -8, 0.90)}),
    (0.560, {"chest": (73, 18, -7), "hips_rot": (41, 11, 0), "hips": (-0.03, 0.17, -0.20), "arm_r": (111, -13, 0.79), "blade": (158, -6),
             "arm_l": (160, -12, 0.88), "foot_r": (0.12, 0.49, -6), "foot_l": (-0.17, -0.25, 31), "heel_l": 50}),
    (0.760, {"chest": (50, 14, -4), "hips_rot": (26, 9, 0), "hips": (-0.02, 0.10, -0.15), "arm_r": (80, -34, 0.70), "blade": (110, -26),
             "arm_l": (110, -44, 0.68), "lift_r": 0, "heel_l": 30}),
], hit=0.262, follow=0.78, end=1.10, trail=(0.200, 0.385), step=0.85)

# The axe, in both hands: a chop from the right shoulder, round over the left one into the next, and one
# from overhead into the ground.
strike("Axe_1", [
    (0.00, {"chest": (-34, -2, 3), "hips_rot": (-20, 3, 0), "hips": (0.02, -0.05, -0.07), "head": (2, 3, 0), "arm_r": (-76, 34, 0.76),
            "elbow_r": 0, "blade": (-150, 62), "arm_l": (20, -20, 0.7), "fist_l": 1, "grip": 1, "grip_at": -0.24, "foot_l": (-0.12, 0.20, 6),
            "heel_l": 0, "lift_l": 0, "foot_r": (0.17, -0.24, -38), "heel_r": 20, "lift_r": 0}),
    (0.085, {"chest": (-50, -9, 7), "hips_rot": (-32, 0, 0), "hips": (0.03, -0.09, -0.05), "arm_r": (-94, 54, 0.74), "blade": (-196, 52),
             "foot_r": (0.17, -0.20, -32), "lift_r": 0.05, "heel_r": 34}),
    (0.130, {"chest": (-22, 5, 3), "hips_rot": (-8, 5, 0), "hips": (0.0, 0.0, -0.07), "arm_r": (-50, 42, 0.86), "blade": (-86, 66),
             "foot_r": (0.12, 0.14, -16), "lift_r": 0.06, "heel_r": 8}),
    (0.160, {"chest": (0, 21, -2), "hips_rot": (8, 11, 0), "hips": (-0.01, 0.07, -0.13), "arm_r": (-4, 5, 0.95), "blade": (-12, 20),
             "foot_r": (0.11, 0.31, -8), "lift_r": 0, "heel_r": 0}),
    (0.185, {"chest": (14, 30, -6), "hips_rot": (16, 14, 0), "hips": (-0.02, 0.10, -0.17), "arm_r": (22, -26, 0.93), "blade": (24, -30)}),
    (0.225, {"chest": (26, 34, -9), "hips_rot": (20, 15, 0), "hips": (-0.03, 0.11, -0.19), "arm_r": (46, -47, 0.86), "blade": (66, -46),
             "foot_l": (-0.13, -0.17, 22), "heel_l": 36}),
    (0.420, {"chest": (28, 28, -8), "hips_rot": (20, 12, 0), "hips": (-0.02, 0.08, -0.16), "arm_r": (55, -49, 0.80), "blade": (90, -42), "grip": 1,
             "heel_l": 30}),
], hit=0.165, follow=0.44, end=0.86, trail=(0.115, 0.240), step=0.32)

strike("Axe_2", [
    (0.00, {"chest": (28, 28, -8), "hips_rot": (20, 12, 0), "hips": (-0.02, 0.07, -0.16), "head": (-2, 3, 0), "arm_r": (55, -49, 0.80),
            "elbow_r": 0, "blade": (90, -42), "arm_l": (40, -40, 0.7), "fist_l": 1, "grip": 1, "grip_at": -0.24, "foot_r": (0.11, 0.26, -8),
            "heel_r": 0, "lift_r": 0, "foot_l": (-0.13, -0.18, 22), "heel_l": 30, "lift_l": 0}),
    (0.085, {"chest": (44, 8, -5), "hips_rot": (28, 5, 0), "hips": (-0.03, 0.01, -0.09), "arm_r": (84, 4, 0.68), "blade": (152, -4),
             "foot_l": (-0.14, -0.14, 20), "heel_l": 30}),
    (0.130, {"chest": (38, -5, -4), "hips_rot": (22, 1, 0), "hips": (-0.02, 0.01, -0.05), "arm_r": (74, 40, 0.72), "blade": (182, 46),
             "foot_l": (-0.13, 0.04, 12), "lift_l": 0.07, "heel_l": 18}),
    (0.172, {"chest": (16, 6, 1), "hips_rot": (6, 5, 0), "hips": (0.0, 0.04, -0.07), "arm_r": (42, 43, 0.86), "blade": (80, 68),
             "foot_l": (-0.12, 0.24, 6), "lift_l": 0.04, "heel_l": 0}),
    (0.200, {"chest": (0, 21, 4), "hips_rot": (-6, 11, 0), "hips": (0.01, 0.08, -0.13), "arm_r": (6, 5, 0.95), "blade": (14, 20),
             "foot_l": (-0.12, 0.32, 4), "lift_l": 0, "heel_r": 20}),
    (0.225, {"chest": (-14, 30, 8), "hips_rot": (-14, 14, 0), "hips": (0.02, 0.10, -0.17), "arm_r": (-20, -26, 0.93), "blade": (-22, -30)}),
    (0.265, {"chest": (-27, 33, 11), "hips_rot": (-19, 15, 0), "hips": (0.03, 0.10, -0.19), "arm_r": (-43, -47, 0.87), "blade": (-64, -46),
             "foot_r": (0.15, -0.06, -26), "heel_r": 34}),
    (0.450, {"chest": (-28, 27, 9), "hips_rot": (-20, 12, 0), "hips": (0.02, 0.07, -0.16), "arm_r": (-51, -49, 0.81), "blade": (-86, -42), "grip": 1,
             "heel_r": 28}),
], hit=0.205, follow=0.46, end=0.90, trail=(0.155, 0.280), step=0.30)

strike("Axe_3", [
    (0.00, {"chest": (-28, 26, 9), "hips_rot": (-20, 12, 0), "hips": (0.02, 0.06, -0.15), "head": (0, 3, 0), "arm_r": (-50, -48, 0.81),
            "elbow_r": 0, "blade": (-84, -42), "arm_l": (30, -40, 0.7), "fist_l": 1, "grip": 1, "grip_at": -0.24, "foot_l": (-0.12, 0.28, 4),
            "heel_l": 0, "lift_l": 0, "foot_r": (0.15, -0.10, -26), "heel_r": 28, "lift_r": 0}),
    (0.100, {"chest": (-24, 4, 4), "hips_rot": (-14, 2, 0), "hips": (0.02, -0.03, -0.07), "arm_r": (-46, 18, 0.70), "blade": (-52, 38),
             "foot_r": (0.16, -0.18, -24)}),
    (0.190, {"chest": (-6, -20, 0), "hips_rot": (-4, -8, 0), "hips": (0.0, -0.05, -0.005), "head": (0, -4, 0), "arm_r": (-14, 72, 0.82),
             "blade": (-16, 118), "heel_r": 34, "heel_l": 22}),
    (0.255, {"chest": (-2, -25, 0), "hips_rot": (0, -10, 0), "hips": (0.0, -0.02, 0.01), "arm_r": (-9, 84, 0.84), "blade": (-8, 140),
             "foot_r": (0.16, -0.10, -18), "lift_r": 0.05, "heel_l": 26}),
    (0.305, {"chest": (0, 4, 0), "hips_rot": (0, 6, 0), "hips": (0.0, 0.09, -0.07), "head": (0, 8, 0), "arm_r": (-5, 50, 0.92), "blade": (-4, 80),
             "foot_r": (0.15, 0.24, -10), "lift_r": 0.07, "heel_r": 4}),
    (0.335, {"chest": (0, 35, 0), "hips_rot": (0, 19, 0), "hips": (0.0, 0.14, -0.22), "arm_r": (-3, -12, 0.95), "blade": (-2, -10),
             "foot_r": (0.15, 0.42, -8), "lift_r": 0, "heel_r": 0, "heel_l": 40}),
    (0.355, {"chest": (0, 44, 0), "hips_rot": (0, 23, 0), "hips": (0.0, 0.14, -0.28), "head": (0, 14, 0), "arm_r": (-3, -34, 0.93), "blade": (-1, -27),
             "heel_l": 50}),
    (0.560, {"chest": (0, 43, 0), "hips_rot": (0, 22, 0), "hips": (0.0, 0.14, -0.275), "arm_r": (-3, -34, 0.93), "blade": (-1, -26), "grip": 1}),
    (0.780, {"chest": (-10, 24, 0), "hips_rot": (-10, 12, 0), "hips": (0.0, 0.08, -0.16), "head": (0, 5, 0), "arm_r": (-22, -44, 0.80),
             "blade": (-12, -30), "grip": 0.6, "heel_l": 24, "heel_r": 0}),
], hit=0.345, follow=0.84, end=1.16, trail=(0.270, 0.358), step=0.70)

# The dagger: a stab, a quick backhand cut, and a long lunge behind the point.
strike("Dagger_1", [
    (0.00, {"chest": (-32, 8, 0), "hips_rot": (-18, 6, 0), "hips": (0.02, -0.04, -0.10), "head": (0, 4, 0), "arm_r": (-70, -52, 0.52),
            "elbow_r": 0, "blade": (-14, 4), "arm_l": (18, -12, 0.72), "fist_l": 0.7, "foot_l": (-0.12, 0.20, 6), "heel_l": 0, "lift_l": 0,
            "foot_r": (0.16, -0.22, -38), "heel_r": 20, "lift_r": 0}),
    (0.045, {"chest": (-46, 9, 0), "hips_rot": (-28, 6, 0), "hips": (0.03, -0.07, -0.12), "arm_r": (-104, -48, 0.52), "blade": (-18, 2),
             "arm_l": (6, -4, 0.84), "foot_r": (0.15, -0.14, -28), "lift_r": 0.05, "heel_r": 30}),
    (0.095, {"chest": (18, 18, 0), "hips_rot": (14, 11, 0), "hips": (-0.01, 0.13, -0.15), "arm_r": (7, -26, 0.99), "blade": (4, 4),
             "arm_l": (112, -38, 0.62), "foot_r": (0.11, 0.36, -8), "lift_r": 0, "heel_r": 0, "heel_l": 30}),
    (0.140, {"chest": (22, 19, 0), "hips_rot": (16, 11, 0), "hips": (-0.01, 0.14, -0.155), "arm_r": (9, -26, 0.99), "blade": (5, 3)}),
    (0.240, {"chest": (14, 14, 0), "hips_rot": (12, 9, 0), "hips": (-0.01, 0.10, -0.13), "arm_r": (24, -30, 0.72), "blade": (36, 8),
             "arm_l": (90, -44, 0.62)}),
    (0.360, {"chest": (30, 11, 0), "hips_rot": (18, 8, 0), "hips": (-0.02, 0.07, -0.12), "arm_r": (66, -22, 0.58), "blade": (122, 4),
             "arm_l": (90, -44, 0.62), "foot_l": (-0.13, -0.17, 22), "heel_l": 28}),
], hit=0.095, follow=0.36, end=0.70, trail=(0.050, 0.125), step=0.34)

strike("Dagger_2", [
    (0.00, {"chest": (30, 11, 0), "hips_rot": (18, 8, 0), "hips": (-0.02, 0.06, -0.12), "head": (0, 4, 0), "arm_r": (66, -22, 0.58),
            "elbow_r": 0, "blade": (122, 4), "arm_l": (88, -42, 0.62), "fist_l": 0.7, "foot_r": (0.11, 0.26, -8), "heel_r": 0, "lift_r": 0,
            "foot_l": (-0.13, -0.17, 22), "heel_l": 28, "lift_l": 0}),
    (0.045, {"chest": (42, 12, -3), "hips_rot": (26, 8, 0), "hips": (-0.03, 0.03, -0.13), "arm_r": (82, -22, 0.58), "blade": (150, 0),
             "foot_l": (-0.13, -0.06, 16), "lift_l": 0.05, "heel_l": 24}),
    (0.085, {"chest": (8, 11, 0), "hips_rot": (2, 8, 0), "hips": (0.0, 0.07, -0.12), "arm_r": (24, -12, 0.93), "blade": (48, 0),
             "foot_l": (-0.12, 0.24, 6), "lift_l": 0.03, "heel_l": 4}),
    (0.105, {"chest": (-6, 9, 2), "hips_rot": (-8, 7, 0), "arm_r": (-4, -7, 0.98), "blade": (2, 2), "foot_l": (-0.12, 0.32, 4), "lift_l": 0,
             "heel_l": 0, "heel_r": 18}),
    (0.130, {"chest": (-22, 7, 4), "hips_rot": (-16, 6, 0), "hips": (0.02, 0.09, -0.11), "arm_r": (-40, 1, 0.96), "blade": (-46, 8),
             "arm_l": (70, -34, 0.74)}),
    (0.175, {"chest": (-34, 6, 5), "hips_rot": (-22, 5, 0), "arm_r": (-64, 4, 0.86), "blade": (-88, 14), "foot_r": (0.15, -0.05, -28), "heel_r": 28}),
    (0.360, {"chest": (-38, 8, 2), "hips_rot": (-24, 6, 0), "hips": (0.03, 0.02, -0.12), "arm_r": (-88, -36, 0.56), "blade": (-38, 6),
             "arm_l": (30, -16, 0.74)}),
], hit=0.105, follow=0.36, end=0.70, trail=(0.060, 0.170), step=0.30)

strike("Dagger_3", [
    (0.00, {"chest": (-38, 8, 2), "hips_rot": (-24, 6, 0), "hips": (0.03, 0.01, -0.12), "head": (0, 4, 0), "arm_r": (-88, -36, 0.56),
            "elbow_r": 0, "blade": (-38, 6), "arm_l": (28, -14, 0.76), "fist_l": 0.6, "foot_l": (-0.12, 0.26, 4), "heel_l": 0, "lift_l": 0,
            "foot_r": (0.16, -0.10, -32), "heel_r": 24, "lift_r": 0}),
    (0.090, {"chest": (-60, 11, 2), "hips_rot": (-42, 8, 0), "hips": (0.05, -0.12, -0.18), "arm_r": (-122, -36, 0.54), "blade": (-24, 7),
             "arm_l": (6, 0, 0.95), "fist_l": 0.2, "foot_r": (0.20, -0.34, -48), "heel_r": 0}),
    (0.165, {"chest": (-66, 13, 2), "hips_rot": (-46, 9, 0), "hips": (0.06, -0.15, -0.21), "arm_r": (-130, -34, 0.54), "blade": (-22, 6),
             "arm_l": (4, 1, 0.97), "heel_r": 14}),
    (0.215, {"chest": (-10, 20, 0), "hips_rot": (-4, 12, 0), "hips": (0.0, 0.14, -0.18), "arm_r": (-30, -30, 0.84), "blade": (-6, 4),
             "arm_l": (70, -20, 0.85), "foot_r": (0.12, 0.28, -14), "lift_r": 0.07, "heel_r": 10}),
    (0.250, {"chest": (32, 28, -2), "hips_rot": (26, 16, 0), "hips": (-0.02, 0.25, -0.25), "arm_r": (11, -24, 1.0), "blade": (6, 2),
             "arm_l": (150, -14, 0.92), "foot_r": (0.10, 0.62, -6), "lift_r": 0, "heel_r": 0, "foot_l": (-0.14, -0.28, 22), "heel_l": 55}),
    (0.430, {"chest": (34, 28, -2), "hips_rot": (27, 16, 0), "hips": (-0.02, 0.26, -0.255), "arm_r": (12, -24, 1.0), "blade": (7, 1),
             "arm_l": (152, -16, 0.90), "heel_l": 55}),
    (0.640, {"chest": (4, 18, 0), "hips_rot": (4, 10, 0), "hips": (0.0, 0.14, -0.16), "arm_r": (-18, -44, 0.78), "blade": (0, -10),
             "arm_l": (80, -44, 0.68), "foot_r": (0.12, 0.42, -10), "heel_l": 34}),
], hit=0.250, follow=0.72, end=1.02, trail=(0.170, 0.262), step=1.0)

# The staff, in both hands: a wide sweep each way, then round overhead into one that clears everything.
strike("Staff_1", [
    (0.00, {"chest": (-44, 4, 3), "hips_rot": (-26, 4, 0), "hips": (0.02, -0.05, -0.09), "head": (2, 3, 0), "arm_r": (-84, -6, 0.72),
            "elbow_r": 0, "blade": (-140, 10), "arm_l": (0, -30, 0.8), "fist_l": 1, "grip": 1, "grip_at": -0.38, "foot_l": (-0.13, 0.19, 6),
            "heel_l": 0, "lift_l": 0, "foot_r": (0.18, -0.24, -40), "heel_r": 18, "lift_r": 0}),
    (0.070, {"chest": (-62, 5, 5), "hips_rot": (-38, 4, 0), "hips": (0.04, -0.08, -0.11), "arm_r": (-108, -4, 0.72), "blade": (-172, 9),
             "foot_r": (0.18, -0.20, -36), "lift_r": 0.04, "heel_r": 30}),
    (0.130, {"chest": (-18, 12, 1), "hips_rot": (-4, 7, 0), "hips": (0.0, 0.04, -0.12), "arm_r": (-46, -7, 0.86), "blade": (-80, 0),
             "foot_r": (0.13, 0.16, -16), "lift_r": 0.05, "heel_r": 8}),
    (0.160, {"chest": (5, 14, -1), "hips_rot": (10, 8, 0), "arm_r": (-4, -12, 0.90), "blade": (-16, -4), "foot_r": (0.12, 0.31, -8),
             "lift_r": 0, "heel_r": 0, "heel_l": 20}),
    (0.190, {"chest": (27, 16, -4), "hips_rot": (20, 9, 0), "hips": (-0.02, 0.09, -0.13), "arm_r": (36, -16, 0.86), "blade": (44, -8)}),
    (0.240, {"chest": (47, 16, -6), "hips_rot": (27, 9, 0), "hips": (-0.03, 0.10, -0.135), "arm_r": (66, -18, 0.76), "blade": (106, -8),
             "foot_l": (-0.14, -0.17, 24), "heel_l": 36}),
    (0.420, {"chest": (52, 12, -5), "hips_rot": (28, 7, 0), "hips": (-0.02, 0.07, -0.11), "arm_r": (78, -16, 0.68), "blade": (136, 0), "grip": 1,
             "heel_l": 30}),
], hit=0.160, follow=0.44, end=0.86, trail=(0.095, 0.260), step=0.28)

strike("Staff_2", [
    (0.00, {"chest": (52, 12, -5), "hips_rot": (28, 7, 0), "hips": (-0.02, 0.06, -0.11), "head": (-2, 3, 0), "arm_r": (78, -16, 0.68),
            "elbow_r": 0, "blade": (136, 0), "arm_l": (60, -30, 0.7), "fist_l": 1, "grip": 1, "grip_at": -0.38, "foot_r": (0.12, 0.25, -8),
            "heel_r": 0, "lift_r": 0, "foot_l": (-0.14, -0.18, 24), "heel_l": 30, "lift_l": 0}),
    (0.060, {"chest": (62, 13, -6), "hips_rot": (36, 7, 0), "hips": (-0.04, 0.02, -0.125), "arm_r": (88, -14, 0.68), "blade": (162, -2),
             "foot_l": (-0.14, -0.10, 18), "lift_l": 0.05, "heel_l": 28}),
    (0.125, {"chest": (20, 12, -1), "hips_rot": (6, 7, 0), "hips": (0.0, 0.05, -0.12), "arm_r": (44, -10, 0.82), "blade": (78, -2),
             "foot_l": (-0.13, 0.18, 8), "lift_l": 0.05, "heel_l": 6}),
    (0.155, {"chest": (-3, 11, 2), "hips_rot": (-8, 7, 0), "arm_r": (6, -8, 0.90), "blade": (14, 0), "foot_l": (-0.13, 0.32, 4), "lift_l": 0,
             "heel_l": 0, "heel_r": 20}),
    (0.185, {"chest": (-25, 9, 5), "hips_rot": (-18, 6, 0), "hips": (0.02, 0.09, -0.12), "arm_r": (-32, -4, 0.92), "blade": (-46, 4)}),
    (0.235, {"chest": (-46, 8, 8), "hips_rot": (-27, 5, 0), "hips": (0.03, 0.08, -0.11), "arm_r": (-66, 2, 0.88), "blade": (-108, 8),
             "foot_r": (0.16, -0.06, -28), "heel_r": 32}),
    (0.420, {"chest": (-52, 7, 7), "hips_rot": (-29, 5, 0), "hips": (0.03, 0.05, -0.10), "arm_r": (-80, 8, 0.82), "blade": (-136, 14), "grip": 1,
             "heel_r": 28}),
], hit=0.155, follow=0.44, end=0.86, trail=(0.090, 0.255), step=0.28)

strike("Staff_3", [
    (0.00, {"chest": (-52, 7, 7), "hips_rot": (-29, 5, 0), "hips": (0.03, 0.04, -0.10), "head": (0, 2, 0), "arm_r": (-80, 8, 0.82),
            "elbow_r": 0, "blade": (-136, 14), "arm_l": (40, 0, 0.8), "fist_l": 0.5, "grip": 1, "grip_at": -0.38, "foot_l": (-0.13, 0.26, 4),
            "heel_l": 0, "lift_l": 0, "foot_r": (0.16, -0.10, -30), "heel_r": 24, "lift_r": 0}),
    (0.090, {"grip": 0}),
    (0.100, {"chest": (-20, -8, 0), "hips_rot": (-14, 0, 0), "hips": (0.02, -0.02, -0.05), "arm_r": (-24, 74, 0.86), "blade": (30, 8),
             "arm_l": (62, 6, 0.85)}),
    (0.170, {"chest": (-46, -3, 5), "hips_rot": (-30, 2, 0), "hips": (0.04, -0.08, -0.09), "head": (0, 4, 0), "arm_r": (-68, 54, 0.86),
             "blade": (176, 14), "arm_l": (30, 0, 0.92), "foot_r": (0.21, -0.30, -48), "heel_r": 0}),
    (0.225, {"chest": (-48, 9, 5), "hips_rot": (-28, 6, 0), "hips": (0.04, -0.03, -0.15), "arm_r": (-92, 14, 0.90), "blade": (258, 5),
             "foot_r": (0.19, -0.12, -34), "lift_r": 0.06, "heel_r": 16}),
    (0.268, {"chest": (-8, 17, 0), "hips_rot": (6, 10, 0), "hips": (-0.01, 0.11, -0.18), "arm_r": (-20, -4, 0.97), "blade": (338, -4),
             "arm_l": (96, -20, 0.86), "foot_r": (0.12, 0.42, -8), "lift_r": 0.01, "heel_r": 0, "heel_l": 28}),
    (0.298, {"chest": (24, 19, -4), "hips_rot": (24, 11, 0), "hips": (-0.02, 0.15, -0.195), "arm_r": (34, -10, 0.97), "blade": (402, -8),
             "arm_l": (130, -14, 0.88), "lift_r": 0}),
    (0.348, {"chest": (56, 19, -8), "hips_rot": (35, 11, 0), "hips": (-0.03, 0.16, -0.20), "arm_r": (84, -12, 0.90), "blade": (474, -8),
             "arm_l": (150, -10, 0.90), "foot_l": (-0.17, -0.24, 30), "heel_l": 50}),
    (0.420, {"chest": (70, 18, -8), "hips_rot": (40, 11, 0), "arm_r": (106, -13, 0.82), "blade": (508, -5)}),
    (0.580, {"chest": (73, 17, -7), "hips_rot": (41, 10, 0), "hips": (-0.03, 0.16, -0.20), "arm_r": (110, -16, 0.79), "blade": (516, -5),
             "arm_l": (154, -14, 0.88), "foot_r": (0.12, 0.43, -8), "heel_l": 48}),
    (0.780, {"chest": (48, 13, -4), "hips_rot": (24, 8, 0), "hips": (-0.02, 0.09, -0.15), "arm_r": (78, -36, 0.72), "blade": (470, -22),
             "arm_l": (110, -44, 0.68), "heel_l": 30}),
], hit=0.265, follow=0.80, end=1.14, trail=(0.175, 0.400), step=0.70)


# --- The Whirlwind -----------------------------------------------------------------------------------

# He plants his feet, his weapon turns into a blade on a chain (scripts/player/chain_blade.gd) and he whirls
# it round him to the left with all of him but the feet: the arm sweeps across in front, lifts the chain
# over his head and brings it down again on his right, and hips and chest circle the other way, against
# its pull. th is where the chain's blade is round him (degrees, 0 ahead, + to his left, growing).
# Three clips: Spin_Start (wind up, the weapon turns, the chain flies out), Spin (one turn, looping) and
# Spin_End (one more turn, low and faster, then the chain comes back in and is a weapon again).
SPIN_SECONDS = 0.45
START_SECONDS = 0.28
END_SECONDS = 0.95
# Where the chain is as the loop begins, and its speed there (degrees a second).
SPIN_FROM = -30.0
SPIN_SPEED = 360.0 / SPIN_SECONDS
# When the weapon turns into the chain (s into Spin_Start), when the last lash is through its turn, when the
# chain is a weapon again and when he is free to move (s into Spin_End).
CHAIN_OUT = 0.06
LASH_OVER = 0.38
CHAIN_BACK = 0.54
SPIN_FREE = 0.58
# The weapon's length as a share of the chain's reach: the chain is that long as it turns from one to the other.
CHAIN_SHORT = 0.2
# The last lash reaches a little farther.
LASH_REACH = 1.1
# His stance: wide, the left foot ahead.
PLANTED = {"foot_l": (-0.28, 0.24, 14), "foot_r": (0.32, -0.23, -46), "heel_r": 0, "heel_l": 0, "lift_r": 0, "lift_l": 0}
# The way of the hand that swings it, as seen from the shoulder: th, (right, ahead, up), how far it reaches.
# It leads the chain by a third of a right angle or so.
SWING = [(-120, (0.98, 0.08, 0.14), 0.97), (-75, (0.68, 0.72, 0.0), 0.97), (-30, (-0.05, 1.0, -0.04), 0.95), (15, (-0.72, 0.68, 0.10), 0.86),
         (55, (-0.78, 0.42, 0.52), 0.86), (95, (-0.42, 0.28, 0.92), 0.95), (140, (0.04, 0.0, 1.0), 0.97), (185, (0.50, -0.32, 0.86), 0.97),
         (218, (0.88, -0.24, 0.48), 0.97), (240, (0.98, 0.08, 0.14), 0.97)]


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


def full(values):
    """A pose's values with the channels it leaves out at rest, each a tuple."""
    return {channel: value if isinstance(value, tuple) else (float(value),) for channel, value in {**X.DEFAULTS, **values}.items()}


def melt(a, b, share):
    """A pose between a and b: what points somewhere swings there the short way round."""
    a, b, result = full(a), full(b), {}
    for channel in X.DEFAULTS:
        one, other = a[channel], b[channel]
        if channel in ("arm_r", "arm_l", "blade"):
            p, q = Vector(pointing(*one[:2])), Vector(pointing(*other[:2]))
            way = p.slerp(q, share) if p.angle(q) < 3.1 else p.lerp(q, share)
            result[channel] = heading(way) + tuple(x + (y - x) * share for x, y in zip(one[2:], other[2:]))
        else:
            result[channel] = tuple(float(x) + (float(y) - float(x)) * share for x, y in zip(one, other))
    return result


def swing_at(th):
    """The swinging arm's direction and reach with the chain's blade at th."""
    xs = [k[0] for k in SWING]
    x = xs[0] + (th - xs[0]) % 360.0
    way = []
    for index in range(4):
        ys = [k[1][index] if index < 3 else k[2] for k in SWING]
        way.append(X._hermite(x, xs, ys, X._tangents(xs, ys, True, 360.0), True, 360.0))
    return unit(way[:3]), way[3]


def whirl(th, low=0.0):
    """Whirling the chain, its blade at th; low (0..1): bent down into the last lash."""
    a = math.radians(th)
    away, side = math.cos(a), math.sin(a)
    values = dict(PLANTED)
    # Hips and shoulders hang back against the chain, so they circle opposite to it; his eyes stay level.
    values["hips"] = (0.02 + 0.09 * side, -0.01 - 0.095 * away + 0.03 * low, -0.21 + 0.015 * math.cos(2.0 * a) - 0.10 * low)
    values["hips_rot"] = (-6.0 + 17.0 * math.sin(a + math.radians(62.0)), 1.0 - 10.0 * away + 8.0 * low, 7.0 * side)
    yaw = 48.0 * math.sin(a + math.radians(40.0))
    values["chest"] = (yaw, 1.0 - 28.0 * away * (1.0 - 0.4 * low) + 20.0 * low, 23.0 * side)
    values["head"] = (0.25 * yaw, 6.0 + 8.0 * away - 4.0 * low, -6.0 * side)
    way, reach = swing_at(th)
    way = unit((way[0], way[1], way[2] - 0.45 * low * max(0.0, 1.0 - max(way[2], 0.0) * 1.6)))
    values["arm_r"] = heading(way) + (reach,)
    values["blade"] = (th + 8.0, -6.0 - 8.0 * low)
    values["arm_l"] = (112.0 + 0.45 * yaw, -34.0 + 9.0 * side, 0.80)
    values["fist_l"] = 0.25
    return full(values)


def chain_start(t):
    """Where the chain is t into Spin_Start: (th, share of its reach, height in m)."""
    begin = CHAIN_OUT - 0.01
    left = START_SECONDS - max(t, begin)
    th = SPIN_FROM - SPIN_SPEED * left * left / (2.0 * (START_SECONDS - begin))
    out = min(max((t - CHAIN_OUT) / (START_SECONDS - CHAIN_OUT), 0.0), 1.0)
    share = CHAIN_SHORT + (1.0 - CHAIN_SHORT) * (1.0 - (1.0 - out) ** 2)
    return th, share, chain_height(th)


def chain_height(th, low=0.0):
    """How high the chain's blade flies: lower in front of him than behind, and close to the ground in the last lash."""
    return (1.24 - 0.26 * math.cos(math.radians(th))) * (1.0 - low) + (0.42 - 0.10 * math.cos(math.radians(th))) * low


def chain_end(t):
    turn = SPIN_FROM + 360.0
    gain = (360.0 - SPIN_SPEED * LASH_OVER) / LASH_OVER ** 2
    if t <= LASH_OVER:
        th = SPIN_FROM + SPIN_SPEED * t + gain * t * t
        return th, 1.0 + (LASH_REACH - 1.0) * lowered(t), chain_height(th, lowered(t))
    # It runs out of swing as it comes in.
    speed, whole = SPIN_SPEED + 2.0 * gain * LASH_OVER, CHAIN_BACK - LASH_OVER
    x = min((t - LASH_OVER) / whole, 1.0)
    th = turn + speed * whole * (1.0 - (1.0 - x) ** 3) / 3.0
    return th, LASH_REACH - (LASH_REACH - CHAIN_SHORT) * X._smooth(x), 0.32 + (1.05 - 0.32) * X._smooth(x)


def lowered(t):
    return X._ramp(t / 0.14)


def spin_start(t):
    """From the guard: twisted back to the right over the back foot, then into the whirl."""
    th, _share, _height = chain_start(t)
    values = melt(GUARD, whirl(th), X._ramp(t / 0.10))
    # Wound up further than the whirl ever is, for a moment.
    coil = X._ramp(t / 0.07) * (1.0 - X._ramp((t - 0.09) / 0.13))
    values["chest"] = (values["chest"][0] - 16.0 * coil, values["chest"][1] + 6.0 * coil, values["chest"][2])
    values["hips_rot"] = (values["hips_rot"][0] - 9.0 * coil,) + tuple(values["hips_rot"][1:])
    step = min(max(t / 0.10, 0.0), 1.0)
    for foot in ("lift_l", "lift_r"):
        values[foot] = (0.03 * math.sin(math.pi * step),)
    return values


# The chain is back in the hand and a weapon again: the arm comes in with it, then he stands as before.
REEL = [
    (LASH_OVER, {**PLANTED, "hips": (0.02, -0.03, -0.24), "hips_rot": (14, 8, 2), "chest": (24, 14, 2), "head": (4, 8, 0), "arm_r": (18, -14, 0.92),
                 "elbow_r": 0, "blade": (10, -8), "arm_l": (118, -34, 0.80), "fist_l": 0.3}),
    (CHAIN_BACK, {"hips": (0.03, -0.05, -0.17), "hips_rot": (-2, 5, 0), "chest": (2, 8, 0), "head": (2, 4, 0), "arm_r": (4, -34, 0.62), "blade": (22, 10),
                  "arm_l": (84, -48, 0.68), **PLANTED}),
    (0.66, {"chest": (-18, 7, 1), "hips_rot": (-14, 5, 0), "arm_r": (-26, -50, 0.74), "blade": (2, 4), "arm_l": (52, -52, 0.62), **PLANTED}),
    (END_SECONDS, GUARD),
]
_reel = curves(REEL, END_SECONDS)


def spin_end(t):
    th, _share, _height = chain_end(t)
    values = _reel(max(t, LASH_OVER))
    values = melt(whirl(th, lowered(t)), values, X._ramp((t - LASH_OVER + 0.04) / 0.13))
    # His feet come together again only once the weapon is back.
    step = min(max((t - SPIN_FREE - 0.04) / 0.24, 0.0), 1.0)
    for foot, planted in PLANTED.items():
        planted = planted if isinstance(planted, tuple) else (planted,)
        guard = GUARD[foot] if isinstance(GUARD[foot], tuple) else (GUARD[foot],)
        values[foot] = tuple(a + (b - a) * X._smooth(step) for a, b in zip(planted, guard))
    values["lift_l"] = (0.03 * math.sin(math.pi * step),)
    return values


# name: (the pose t into it, where the chain is then, seconds, whether it loops)
WHIRL = {
    "Spin_Start": (spin_start, chain_start, START_SECONDS, False),
    "Spin": (lambda t: whirl(SPIN_FROM + SPIN_SPEED * t), lambda t: (SPIN_FROM + SPIN_SPEED * t, 1.0, chain_height(SPIN_FROM + SPIN_SPEED * t)), SPIN_SECONDS, True),
    "Spin_End": (spin_end, chain_end, END_SECONDS, False),
}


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
# The soul chain: thrown overhand (let go at 0.2 s), then hauled in.
THROW = [
    (0.00, dict(GUARD)),
    (0.11, {"chest": (24, -4, -6), "hips_rot": (6, 3, 0), "hips": (0.0, -0.08, -0.08), "arm_l": (128, 34, 0.84), "fist_l": 1, "arm_r": (-56, -44, 0.84),
            "blade": (-40, -20)}),
    (0.20, {"chest": (-42, 16, 4), "hips_rot": (-28, 9, 0), "hips": (0.0, 0.11, -0.13), "head": (0, 5, 0), "arm_l": (0, 8, 1.0), "fist_l": 0,
            "arm_r": (-112, -36, 0.88), "blade": (-126, -14), "foot_l": (-0.11, 0.34, 0), "heel_r": 26}),
    (0.29, {"chest": (-46, 17, 4), "arm_l": (-5, 2, 0.99), "fist_l": 0.9, "hips": (0.0, 0.11, -0.13)}),
    (0.41, {"chest": (8, -5, -5), "hips_rot": (0, 1, 0), "hips": (-0.02, -0.12, -0.15), "head": (0, 2, 0), "arm_l": (92, -34, 0.44), "fist_l": 1,
            "arm_r": (-66, -42, 0.84), "blade": (-50, -20), "heel_r": 0, "heel_l": -6}),
    (0.55, dict(GUARD)),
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
    (SLAM_HIT, {"chest": (0, 50, 0), "hips_rot": (0, 28, 0), "hips": (0.0, 0.08, -0.34), "head": (0, 20, 0), "arm_r": (-3, -34, 0.94), "blade": (-1, -22), "grip": 1,
                "lift_l": 0, "lift_r": 0, "foot_r": (0.17, 0.42, -8), "heel_r": 0, "foot_l": (-0.17, -0.32, 18), "heel_l": 62}),
    (0.21, {"chest": (0, 55, 0), "hips_rot": (0, 30, 0), "hips": (0.0, 0.08, -0.39), "arm_r": (-3, -38, 0.92), "blade": (-1, -20)}),
    (0.46, {"chest": (0, 52, 0), "hips_rot": (0, 28, 0), "hips": (0.0, 0.08, -0.37), "head": (0, 14, 0), "arm_r": (-3, -38, 0.92), "blade": (-1, -20), "grip": 1, "heel_l": 60}),
    (0.66, {"chest": (-12, 26, 0), "hips_rot": (-10, 14, 0), "hips": (0.0, 0.04, -0.19), "head": (0, 5, 0), "arm_r": (-26, -46, 0.80), "blade": (-12, -26), "grip": 0.3,
            "foot_r": (0.17, 0.22, -14), "lift_r": 0.03, "heel_l": 26}),
    (SLAM_END, dict(GUARD)),
]
# Shadow Dash: low behind the shoulder, the blade drawn across from the left hip as it flies.
DASH_END = 0.42
DASH = [
    (0.00, {"chest": (34, 30, -4), "hips_rot": (22, 18, 0), "hips": (0.0, 0.04, -0.20), "head": (0, 10, 0), "arm_r": (74, -34, 0.66), "blade": (150, -14),
            "arm_l": (96, -40, 0.62), "fist_l": 1, "foot_r": (0.12, 0.34, -6), "lift_r": 0.03, "heel_r": 0, "foot_l": (-0.12, -0.42, 10), "heel_l": 66, "lift_l": 0.02}),
    (0.06, {"chest": (22, 38, -4), "hips_rot": (14, 24, 0), "hips": (0.0, 0.10, -0.24), "arm_r": (62, -26, 0.80), "blade": (118, -12), "foot_r": (0.12, 0.44, -6),
            "foot_l": (-0.12, -0.50, 10), "heel_l": 74}),
    (0.11, {"chest": (-16, 34, 3), "hips_rot": (-6, 20, 0), "arm_r": (-6, -12, 0.98), "blade": (6, -6)}),
    (0.155, {"chest": (-46, 26, 8), "hips_rot": (-24, 16, 0), "hips": (0.0, 0.10, -0.23), "arm_r": (-78, 0, 0.97), "blade": (-92, 4), "arm_l": (78, -20, 0.80)}),
    (0.20, {"chest": (-60, 20, 9), "hips_rot": (-32, 13, 0), "arm_r": (-108, 6, 0.93), "blade": (-134, 10), "foot_r": (0.12, 0.42, -8), "lift_r": 0, "heel_l": 60,
            "foot_l": (-0.12, -0.40, 12)}),
    (0.27, {"chest": (-58, 16, 7), "hips_rot": (-34, 11, 0), "hips": (0.0, 0.06, -0.19), "arm_r": (-110, 2, 0.92), "blade": (-136, 8), "lift_l": 0.04}),
    (DASH_END, back_to_guard([(0.0, {"blade": (-136, 8)})], 1.0)[-1][1]),
]

# The other moves: name: (keys, seconds, whether they move the upper body only while the hero runs).
MOVES = {
    "Bow": (BOW, BOW_END, True), "Cast_Shoot": (CAST_SHOOT, 0.50, True), "Throw": (THROW, 0.55, True), "Cast_Raise": (CAST_RAISE, 0.70, True),
    "Block": (BLOCK, 0.50, True), "Roar": (ROAR, 0.80, True), "Hit": (HIT, 0.35, True), "Drink": (DRINK, 0.90, True),
    "Leap_Up": (LEAP_UP, 0.60, False), "Leap_Slam": (LEAP_SLAM, SLAM_END, False), "Dash": (DASH, DASH_END, False),
}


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


def frames_of(rig, sample, seconds, loop=False):
    """The poses of sample(time) -> channels, one per frame, and the farthest a leg had to stretch."""
    count = int(round(seconds * FPS)) + 1
    memory = {}
    poses, stretch = [], 0.0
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
UPPER = set(STRIKES) | set(WHIRL) | {name for name, (_keys, _seconds, upper) in MOVES.items() if upper}


def made(rig, only=None):
    """Every move made here: {game name: (poses, seconds)}."""
    result = {}

    def add(name, sample, seconds, loop=False):
        if only and not any(name.startswith(o) for o in only):
            return
        poses, stretch = frames_of(rig, sample, seconds, loop)
        if stretch > 1.02:
            print("STRETCH %s %.2f" % (name, stretch))
        result[name] = (poses, seconds)
    keys, seconds = idle_keys()
    add("Idle", curves(keys, seconds, True), seconds, True)
    for name, heading in HEADINGS.items():
        add(name, lambda t, h=heading: run_pose(t / RUN_SECONDS, h, RUN_SECONDS), RUN_SECONDS, True)
    for name, (sample, _chain, seconds, loops) in WHIRL.items():
        add(name, sample, seconds, loops)
    for name, s in STRIKES.items():
        add(name, curves(s["keys"], s["end"]), s["end"])
    for name, (keys, seconds, _upper) in MOVES.items():
        add(name, curves(keys, seconds), seconds)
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
# Strikes that go along the blade instead of across it.
THRUSTS = ("Dagger_1", "Dagger_3")


def weapon_length(kind):
    """From the middle of the grip to the far end of an item's model (m), out of its glTF."""
    with open(os.path.join(ROOT, "models", "items", "%s.gltf" % kind.lower())) as file:
        document = json.load(file)
    tops = [document["accessors"][primitive["attributes"]["POSITION"]]["max"][1]
            for mesh in document["meshes"] for primitive in mesh["primitives"]]
    return max(tops)


def blade_path(rig, name):
    """Where the blade is while the strike's trail is drawn: (inner points, tip points), even in time, in
    the game's axes for the model (x to its left, y up, z ahead)."""
    kind = name.split("_")[0]
    s = STRIKES[name]
    length = weapon_length(kind)
    sample = curves(s["keys"], s["end"])
    start, end = s["trail"]
    memory = {}
    for k in range(int(start * FPS)):
        rig.solve(sample(k / FPS), memory)
    inner, outer = [], []
    for k in range(PATH_POINTS):
        c = sample(start + (end - start) * k / (PATH_POINTS - 1))
        _pose, notes = rig.solve(c, memory)
        grip, blade = notes["grip"]
        for points, share in ((inner, INNER_SHARE), (outer, 1.0)):
            p = grip + blade * length * share
            points.append((p.x, p.z, -p.y))
    return inner, outer


def write_strikes(rig):
    """scripts/player/strike_moves.gd: when each strike lands and may be followed, and the blade's path."""
    def packed(points):
        return "PackedVector3Array([%s])" % ", ".join("Vector3(%.3f, %.3f, %.3f)" % p for p in points)
    lines = ["class_name StrikeMoves", "extends RefCounted",
             "## The hero's strikes as its clips play them. Written by art/blender/hero_moves.py with the model: don't",
             "## edit. Seconds at the clip's own speed: hit (the blade lands), next (the following strike may start),",
             "## end (the clip's length), from and to (its trail is drawn). step: how far (m) the hero steps into it.",
             "## inner and outer: the blade's path between from and to, even in time, in the model's space.", "",
             "const SLAM_HIT := %.3f" % SLAM_HIT, "const BOW_RELEASE := %.3f" % BOW_RELEASE,
             "## The Whirlwind: the weapon turns into a blade on a chain CHAIN_OUT into Spin_Start, which goes round once in",
             "## every SPIN_SECONDS of Spin. In Spin_End its last lash is over at LASH_OVER, it's a weapon again at CHAIN_BACK",
             "## and the hero is free to go on at SPIN_FREE.",
             "const SPIN_SECONDS := %.3f" % SPIN_SECONDS, "const CHAIN_OUT := %.3f" % CHAIN_OUT, "const LASH_OVER := %.3f" % LASH_OVER,
             "const CHAIN_BACK := %.3f" % CHAIN_BACK, "const SPIN_FREE := %.3f" % SPIN_FREE,
             "## The share of its reach the chain is out to while it's still (or again) the weapon.",
             "const CHAIN_SHORT := %.3f" % CHAIN_SHORT,
             "## Where the chain's blade is in the Whirlwind's three clips, a row every 1/%d s: how far round the hero" % FPS,
             "## (degrees, 0 ahead, + to its left), how far out (share of the chain's reach) and how high (m).",
             "static var WHIRL: Dictionary[StringName, PackedVector3Array] = {"]
    for name, (_sample, chain, seconds, _loops) in WHIRL.items():
        rows = [chain(k / FPS) for k in range(int(round(seconds * FPS)) + 1)]
        lines.append('\t&"%s": PackedVector3Array([%s]),' % (name, ", ".join("Vector3(%.2f, %.3f, %.3f)" % row for row in rows)))
    lines += ["}", "",
             "static var ALL: Dictionary[StringName, Dictionary] = {"]
    for name, s in STRIKES.items():
        inner, outer = blade_path(rig, name)
        lines.append('\t&"%s": {"hit": %.3f, "next": %.3f, "end": %.3f, "from": %.3f, "to": %.3f, "step": %.2f, "thrust": %s,'
                     % (name, s["hit"], s["next"], s["end"], s["trail"][0], s["trail"][1], s["step"],
                        "true" if name in THRUSTS else "false"))
        lines.append('\t\t"inner": %s,' % packed(inner))
        lines.append('\t\t"outer": %s},' % packed(outer))
    lines.append("}")
    with open(STRIKES_FILE, "w") as file:
        file.write("\n".join(lines) + "\n")
