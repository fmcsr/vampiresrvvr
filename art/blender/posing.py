"""Posing by intent: turns "where the hips, chest, hands, blade and feet should be" into bone rotations
of the Universal Animation Library rig (a T-pose facing -Y, Z up), and writes them as an action.

A move (hero_moves.py) is a table of keys in time; each key names the channels it sets and the rest are
carried through smoothly. The channels, all in the model's own space (r = its right, f = ahead, u = up;
angles in degrees):
  hips        (r, f, u) offset of the pelvis from its place in the rest pose (m)
  hips_rot    (yaw, pitch, roll): yaw + turns left, pitch + leans ahead, roll + leans right
  chest       (yaw, pitch, roll) of the upper chest, not relative to the hips
  head        (yaw, pitch, roll) of the head, the same way
  arm_r/arm_l (azimuth, elevation, reach): where the wrist is as seen from the shoulder; azimuth 0 is
              ahead and + is left, reach 1 is a straight arm
  elbow_r/_l  turns the elbow about the line from shoulder to wrist (0: it hangs down and out)
  blade       (azimuth, elevation) the weapon in the right hand points
  blade_l     (azimuth, elevation) a second weapon in the left hand points, as far as blade_l_on (0..1) says
  hand_l, palm_l  (azimuth, elevation) the left hand's fingers point and its palm faces, as far as
              hand_l_on (0..1) says; without it the hand goes on from the forearm
  over        1: the weapon in the right hand is turned over, its blade leaving the fist on the little finger's side
              (the game turns it, HeroLook.turn_over); it changes from one frame to the next
  loose       0..1: how far a weapon may point where a wrist can't bend: only in the blink of a cut
  grip        0..1: how far the left hand holds on to the weapon, `grip_at` m along it from the right
  foot_r/_l   (r, f, yaw): where the ball of the foot stands and the way it points
  heel_r/_l   how far the heel is lifted (degrees; negative lifts the toes)
  lift_r/_l   how high the ball of the foot is off the ground (m)
  fist_l      0 open .. 1 closed left hand
  open_r      0 closed round the weapon .. 1 open right hand
"""
import math

import bpy
from mathutils import Matrix, Quaternion, Vector

UP = Vector((0.0, 0.0, 1.0))
SPINE = ("spine_01", "spine_02", "spine_03")
FINGERS = ("index", "middle", "ring", "pinky", "thumb")
# How fast the elbow may swivel about the line from shoulder to wrist (degrees from one frame to the
# next), and the shares of the hand's turn about the forearm that the elbow and the forearm take over.
ELBOW_STEP = 13.0
ELBOW_SHARE = 0.3
FOREARM_SHARE = 0.55
# How fast the left hand turns in its wrist while it lets go of the weapon or takes hold (degrees a frame).
HAND_STEP = 32.0
# Holding on with the left hand: how often the wrist's place is worked out again, how close the two fists come (m),
# and from how far a bent wrist (degrees) the haft lies aslant in the palm instead, and by how much at most.
HOLD_STEPS = 4
FISTS_APART = 0.1
# A weapon lies aslant in the fist: it leans so far (degrees) from square across the hand toward the fingers.
TILT = 20.0
# How far a wrist bends before it resists, and how much farther at most (degrees): pointing the weapon on along the
# forearm, and cocking it back.
POINTING, COCKING, RESISTING = 26.0, 24.0, 13.0
# With both hands on a haft it lies slanter in them, so it points so much farther along the forearm.
TWO_HANDED = 14.0
# How fast (degrees a frame) a weapon that would point along the forearm changes the side of it it lies on.
SIDE_STEP = 30.0
# How much farther than the wrist the hand holding on reaches (m).
HAND_REACH = 0.03
ASLANT_FROM = 25.0
ASLANT_MOST = 32.0
DEFAULTS = {
    "hips": (0.0, 0.0, 0.0), "hips_rot": (0.0, 0.0, 0.0), "chest": (0.0, 0.0, 0.0), "head": (0.0, 0.0, 0.0),
    "arm_r": (-20.0, -70.0, 0.9), "arm_l": (20.0, -70.0, 0.9), "elbow_r": (0.0,), "elbow_l": (0.0,),
    "blade": (0.0, 30.0), "blade_l": (0.0, 30.0), "blade_l_on": (0.0,), "hand_l": (0.0, 0.0), "palm_l": (-90.0, 0.0), "hand_l_on": (0.0,), "over": (0.0,), "loose": (0.0,), "grip": (0.0,), "grip_at": (-0.1,),
    "foot_r": (0.12, 0.0, -12.0), "foot_l": (-0.12, 0.0, 12.0), "heel_r": (0.0,), "heel_l": (0.0,),
    "lift_r": (0.0,), "lift_l": (0.0,), "fist_l": (0.5,), "open_r": (0.0,),
}


def vec(r, f, u):
    """Right, ahead, up to the rig's axes."""
    return Vector((-r, -f, u))


def aim(azimuth, elevation):
    """The unit vector pointing azimuth degrees left of ahead and elevation degrees up."""
    a, e = math.radians(azimuth), math.radians(elevation)
    return vec(-math.sin(a) * math.cos(e), math.cos(a) * math.cos(e), math.sin(e))


def turn(yaw, pitch, roll):
    """The rotation (from the rest pose) that turns left by yaw, then leans ahead and to the right."""
    return (Quaternion(UP, math.radians(yaw)) @ Quaternion(Vector((1.0, 0.0, 0.0)), math.radians(pitch))
            @ Quaternion(Vector((0.0, 1.0, 0.0)), math.radians(-roll)))


def held(side, over=False):
    """The way a weapon in that hand points in the rest pose, and the way the hand's fingers do."""
    out = -1.0 if side == "r" else 1.0
    tilt = math.radians(TILT)
    return Vector((out * math.sin(tilt), math.cos(tilt) * (1.0 if over else -1.0), 0.0)), Vector((out, 0.0, 0.0))


def frame(primary, secondary):
    """A right-handed frame: x along primary, z as near to secondary as it gets."""
    x = primary.normalized()
    z = (secondary - x * secondary.dot(x))
    z = z.normalized() if z.length > 1e-6 else x.orthogonal().normalized()
    y = z.cross(x)
    return Matrix((x, y, z)).transposed()


def turned(rest_primary, rest_secondary, primary, secondary):
    """The rotation that carries one pair of directions onto another."""
    return (frame(primary, secondary) @ frame(rest_primary, rest_secondary).transposed()).to_quaternion()


class Rig:
    """The rig's rest pose, and how a set of channel values poses it."""

    def __init__(self, armature, finger_poses):
        """finger_poses: {"grip": {bone: quaternion}, "free": ..., "open": ..., "fist": ...} local rotations of
        the right hand's fingers round a weapon and open, and of the left hand's open and closed."""
        self.armature = armature
        self.rest = {bone.name: bone.matrix_local.copy() for bone in armature.data.bones}
        self.parent = {bone.name: bone.parent.name if bone.parent else None for bone in armature.data.bones}
        self.order = [bone.name for bone in armature.data.bones]
        self.local = {name: (self.rest[self.parent[name]].inverted() @ matrix if self.parent[name] else matrix.copy())
                      for name, matrix in self.rest.items()}
        self.fingers = finger_poses
        head = {name: matrix.translation for name, matrix in self.rest.items()}
        self.head = head
        self.upper = (head["lowerarm_r"] - head["upperarm_r"]).length
        self.lower = (head["hand_r"] - head["lowerarm_r"]).length
        self.thigh = (head["calf_r"] - head["thigh_r"]).length
        self.shin = (head["foot_r"] - head["calf_r"]).length
        # The middle of the weapon's grip in the hand bone's space (hero.py: SWORD_OFFSET from its tail).
        self.grip_in_hand = Vector((-0.025, armature.data.bones["hand_r"].length + 0.03, 0.0))
        self.grip_in_left = Vector((0.025, self.grip_in_hand.y, 0.0))

    def _place(self, pose, name, delta):
        """Puts a bone on its parent with the given rotation from its rest orientation (None: it goes on
        as the parent does)."""
        parent = self.parent[name]
        if parent:
            matrix = pose[parent] @ self.local[name]
        else:
            matrix = self.local[name].copy()
        if delta is not None:
            rotation = (delta @ self.rest[name].to_quaternion()).to_matrix().to_4x4()
            rotation.translation = matrix.translation
            matrix = rotation
        pose[name] = matrix
        return matrix

    def _delta(self, pose, name):
        return pose[name].to_quaternion() @ self.rest[name].to_quaternion().inverted()

    def solve(self, c, memory=None):
        """The pose for channel values c: ({bone: matrix in the armature's space}, notes). memory carries
        the hand's roll from one frame to the next, so it never flips."""
        memory = memory if memory is not None else {}
        pose = {}
        self._place(pose, "root", None)
        hips = turn(*c["hips_rot"])
        pelvis = self._place(pose, "pelvis", hips)
        pelvis.translation = self.head["pelvis"] + vec(*c["hips"])
        chest = turn(*c["chest"])
        for k, name in enumerate(SPINE):
            self._place(pose, name, hips.slerp(chest, (k + 1.0) / len(SPINE)))
        head = turn(*c["head"])
        self._place(pose, "neck_01", chest.slerp(head, 0.45))
        self._place(pose, "Head", head)
        grip_point = self._weapon_arm(pose, c, chest, memory)
        second = self._free_arm(pose, c, chest, grip_point, memory)
        notes = {"grip": grip_point, "grip_l": second, "stretch": max(self._leg(pose, c, side, hips) for side in ("r", "l"))}
        for name in self.order:
            if name not in pose:
                self._place(pose, name, None)
                local = self._finger(name, c)
                if local is not None:
                    pose[name] = pose[name] @ local.to_matrix().to_4x4()
        return pose, notes

    def _finger(self, name, c):
        kind = name.split("_")[0]
        if kind not in FINGERS:
            return None
        if name.endswith("_r"):
            a, b = self.fingers["grip"].get(name), self.fingers["free"].get(name)
            return a.slerp(b, min(max(c["open_r"][0], 0.0), 1.0)) if a and b else a
        closed = max(c["fist_l"][0], c["grip"][0])
        a, b = self.fingers["open"].get(name), self.fingers["fist"].get(name)
        return a.slerp(b, min(max(closed, 0.0), 1.0)) if a and b else None

    def _shoulder(self, pose, side, direction, chest):
        """The clavicle follows the arm a little: up when it's raised, ahead when it reaches across."""
        out = Vector((-1.0 if side == "r" else 1.0, 0.0, 0.0))
        local = chest.inverted() @ direction
        lift = max(local.z, 0.0) * 24.0 + max(-local.z, 0.0) * -4.0
        reach = max(-local.y, 0.0) * 12.0 + max(-local.x * out.x, 0.0) * 14.0 - max(local.y, 0.0) * 12.0
        axis_up = Vector((0.0, -out.x, 0.0))
        rotation = Quaternion(axis_up, math.radians(lift)) @ Quaternion(UP, math.radians(-reach * out.x))
        self._place(pose, "clavicle_" + side, chest @ rotation)
        return self._place(pose, "upperarm_" + side, None).translation

    def _bend(self, start, target, first, second, pole):
        """Where the joint between two bones goes: (joint, end reached, hinge axis)."""
        line = target - start
        length = min(max(line.length, abs(first - second) + 0.02), (first + second) * 0.998)
        along = line.normalized()
        side = pole - along * pole.dot(along)
        side = side.normalized() if side.length > 1e-5 else along.orthogonal().normalized()
        cosine = (first * first + length * length - second * second) / (2.0 * first * length)
        sine = math.sqrt(max(1.0 - cosine * cosine, 0.0))
        joint = start + along * (first * cosine) + side * (first * sine)
        end = start + along * length
        hinge = (joint - start).cross(end - joint)
        return joint, end, hinge.normalized() if hinge.length > 1e-6 else side.cross(along)

    def _elbow_pole(self, side, direction, chest, turned_by):
        """The way the elbow points: down, back and out of the way of the body; back and out for a hand
        that trails low behind, where hanging down would bend it the wrong way."""
        out = -1.0 if side == "r" else 1.0
        local = chest.inverted() @ direction
        pole = Vector((out * (0.55 + 0.5 * max(local.z, 0.0)), 0.35, -0.9 + 0.55 * max(local.z, 0.0)))
        trailing = _ramp((local.y + 0.15) / 0.35) * _ramp((-local.z - 0.1) / 0.35)
        pole = pole.lerp(Vector((out * 0.55, 1.2, -0.2)), trailing)
        return Quaternion(direction, math.radians(turned_by * -out)) @ (chest @ pole)

    def _arm(self, pose, side, target, direction, chest, elbow, swivel=0.0, memory=None):
        """Upper and lower arm toward a wrist position, the elbow turned by swivel (radians) more than
        its own place; returns (forearm direction, its twist-free frame). memory carries the elbow's
        place from one frame to the next, so it never jumps from one side to the other."""
        out = Vector((-1.0 if side == "r" else 1.0, 0.0, 0.0))
        shoulder = pose["upperarm_" + side].translation
        pole = Quaternion(direction, swivel) @ self._elbow_pole(side, direction, chest, elbow)
        if memory is not None:
            pole = _across(pole, direction)
            before = memory.get("elbow_" + side)
            if before is not None:
                before = _across(before, direction)
                angle = math.atan2(direction.dot(before.cross(pole)), before.dot(pole))
                most = math.radians(ELBOW_STEP)
                pole = Quaternion(direction, min(max(angle, -most), most)) @ before
            memory["elbow_" + side] = pole
        joint, wrist, hinge = self._bend(shoulder, target, self.upper, self.lower, pole)
        rest_hinge = Vector((0.0, 0.0, 1.0 if side == "r" else -1.0))
        self._place(pose, "upperarm_" + side, turned(out, rest_hinge, joint - shoulder, hinge))
        forearm = (wrist - joint).normalized()
        plain = turned(out, rest_hinge, forearm, hinge)
        return forearm, plain

    def _reach(self, pose, side, target, direction, chest, elbow, orient, memory):
        """The arm to a wrist position with the hand as orient(forearm, plain, memory) turns it: the elbow gives
        way to a turned hand, and the forearm and the wrist share what's left."""
        forearm, plain = self._arm(pose, side, target, direction, chest, elbow)
        hand = orient(forearm, plain, dict(memory))
        swivel = _share(_roll(forearm, plain, hand), ELBOW_SHARE)
        forearm, plain = self._arm(pose, side, target, direction, chest, elbow, swivel, memory)
        hand = orient(forearm, plain, memory)
        self._place(pose, "lowerarm_" + side, Quaternion(forearm, _share(_roll(forearm, plain, hand), FOREARM_SHARE)) @ plain)
        self._place(pose, "hand_" + side, hand)

    def _in_hand(self, side, forearm, blade, loose, memory, hold=0.0):
        """The way a weapon really points that is asked to point along blade: as near to that as the wrist bends,
        past it only as far as loose (0..1) says. hold: how far the other hand is on it too."""
        across = _across(blade, forearm) if forearm.cross(blade).length > 0.02 else None
        before = memory.get("side_" + side)
        if before is not None:
            before = _across(before, forearm)
            if across is None:
                across = before
            angle = math.atan2(forearm.dot(before.cross(across)), before.dot(across))
            # Nearly along the forearm any side of it will do, so it hardly changes.
            most = math.radians(SIDE_STEP) * min(max((forearm.cross(blade).length - 0.05) / 0.4, 0.0), 1.0)
            across = Quaternion(forearm, min(max(angle, -most), most)) @ before
        elif across is None:
            across = _across(UP, forearm)
        memory["side_" + side] = across
        wrist = 90.0 - math.degrees(forearm.angle(blade)) - TILT
        most = POINTING + TWO_HANDED * hold
        if wrist > most:
            wrist = most + RESISTING * (1.0 - math.exp((most - wrist) / RESISTING))
        elif wrist < -COCKING:
            wrist = -COCKING - RESISTING * (1.0 - math.exp((wrist + COCKING) / RESISTING))
        bend = math.radians(wrist + TILT)
        natural = forearm * math.sin(bend) + across * math.cos(bend)
        return natural.slerp(blade, min(max(loose, 0.0), 1.0)).normalized()

    def _knuckles(self, side, forearm, blade, memory):
        """Which way the knuckles of a hand holding a weapon along blade face: as near ahead of the forearm as
        that allows, and carried on from the frame before where the weapon goes on from the forearm and any
        way would do."""
        natural = forearm - blade * forearm.dot(blade)
        strength = natural.length
        before = memory.get("knuckles_" + side)
        if before is not None:
            carried = before - blade * before.dot(blade)
            carried = carried.normalized() if carried.length > 1e-5 else natural
            pull = min(max((strength - 0.12) / 0.5, 0.0), 1.0) * 0.35
            knuckles = _toward(carried, natural.normalized() if strength > 1e-5 else carried, blade, pull)
        else:
            knuckles = natural.normalized()
        memory["knuckles_" + side] = knuckles
        return knuckles

    def _weapon_arm(self, pose, c, chest, memory):
        """The right arm: the wrist where arm_r says, the hand turned so the weapon points along blade,
        knuckles as near ahead of the forearm as that allows. With both hands on the weapon it stays where the
        left one reaches it too. Returns the weapon's grip and direction."""
        azimuth, elevation, reach = c["arm_r"]
        direction = aim(azimuth, elevation)
        shoulder = self._shoulder(pose, "r", direction, chest)
        target = shoulder + direction * (self.upper + self.lower) * reach
        asked = aim(*c["blade"])
        blade = asked
        hold = _smooth(min(max(c["grip"][0], 0.0), 1.0))

        def orient(forearm, _plain, memory):
            nonlocal blade
            blade = self._in_hand("r", forearm, asked, c["loose"][0], memory, hold)
            return turned(*held("r", c["over"][0] > 0.5), blade, self._knuckles("r", forearm, blade, memory))

        before = dict(memory)
        for _ in range(HOLD_STEPS if hold > 0.0 else 0):
            self._reach(pose, "r", target, direction, chest, c["elbow_r"][0], orient, memory)
            memory.clear()
            memory.update(before)
            other = self._shoulder(pose, "l", aim(*c["arm_l"][:2]), chest)
            back = other - self._on_haft(other, pose["hand_r"] @ self.grip_in_hand, blade, c["grip_at"][0])
            beyond = back.length - (self.upper + self.lower) * 0.985 - HAND_REACH
            if beyond <= 0.0:
                break
            target = target + back.normalized() * beyond * hold
            direction = (target - shoulder).normalized()
        self._reach(pose, "r", target, direction, chest, c["elbow_r"][0], orient, memory)
        return pose["hand_r"] @ self.grip_in_hand, blade

    def _free_arm(self, pose, c, chest, weapon, memory):
        """The left arm: where arm_l says, or holding on to the weapon as far as grip says. Returns where the
        middle of a weapon of its own would be, and the way that points."""
        azimuth, elevation, reach = c["arm_l"]
        direction = aim(azimuth, elevation)
        shoulder = self._shoulder(pose, "l", direction, chest)
        target = shoulder + direction * (self.upper + self.lower) * reach
        hold = min(max(c["grip"][0], 0.0), 1.0)
        point, blade = weapon
        own, asked = min(max(c["blade_l_on"][0], 0.0), 1.0), aim(*c["blade_l"])
        second = asked

        def holding(forearm, _plain, _memory):
            """The hand round the haft: the fingers across it, the haft lying a little aslant in the palm where
            the forearm runs along it, so the wrist needn't bend all the way."""
            # (A forearm along the haft says nothing of the side it comes from; the shoulder does.)
            knuckles = (forearm - blade * forearm.dot(blade) - aside * 0.35).normalized()
            # The left thumb lies along the weapon the way the right one does.
            hand = turned(Vector((0.0, -1.0, 0.0)), Vector((1.0, 0.0, 0.0)), -blade if c["over"][0] > 0.5 else blade, knuckles)
            bent = knuckles.angle(forearm)
            slant = min(max(bent - math.radians(ASLANT_FROM), 0.0) * 0.6, math.radians(ASLANT_MOST))
            axis = knuckles.cross(forearm)
            return Quaternion(axis.normalized(), slant) @ hand if axis.length > 1e-5 else hand

        if hold > 0.0:
            at = self._on_haft(shoulder, point, blade, c["grip_at"][0])
            # The wrist goes where it puts the fist round the haft; how the hand turns depends on that in turn.
            back = shoulder - at
            aside = (back - blade * back.dot(blade)).normalized()
            wrist = at + aside * self.grip_in_left.y
            for _ in range(HOLD_STEPS):
                self._reach(pose, "l", wrist, (wrist - shoulder).normalized(), chest, c["elbow_l"][0], holding, dict(memory))
                wrist = wrist + at - pose["hand_l"] @ self.grip_in_left
            target = shoulder + _round_front(target - shoulder, wrist - shoulder, chest, _smooth(hold))
            direction = (target - shoulder).normalized()

        def orient(forearm, plain, memory):
            nonlocal second
            hand = plain
            if c["hand_l_on"][0] > 0.0:
                # In the rest pose the left hand's fingers point left (+X) and its palm faces down.
                hand = plain.slerp(turned(Vector((1.0, 0.0, 0.0)), Vector((0.0, 0.0, -1.0)), aim(*c["hand_l"]), aim(*c["palm_l"])),
                                   min(c["hand_l_on"][0], 1.0))
            if own > 0.0:
                second = self._in_hand("l", forearm, asked, c["loose"][0], memory)
                hand = hand.slerp(turned(*held("l"), second, self._knuckles("l", forearm, second, memory)), own)
            if hold > 0.0:
                hand = hand.slerp(holding(forearm, plain, memory), _smooth(hold))
            relative = plain.inverted() @ hand
            before = memory.get("hand_l")
            if before is not None and hold < 1.0 and own < 1.0:
                angle = before.rotation_difference(relative).angle
                angle = min(angle, 2.0 * math.pi - angle)
                if angle > math.radians(HAND_STEP):
                    relative = before.slerp(relative, math.radians(HAND_STEP) / angle)
            memory["hand_l"] = relative
            return plain @ relative

        self._reach(pose, "l", target, direction, chest, c["elbow_l"][0], orient, memory)
        return pose["hand_l"] @ self.grip_in_left, second

    def _on_haft(self, shoulder, point, blade, at):
        """Where the left hand holds on to a weapon held at point: at metres along it. A haft that would take
        the hand out of the arm's reach slides through it, as far as the right hand."""
        reach = self.upper + self.lower
        nearest = (shoulder - point).dot(blade)
        away = (point + blade * nearest - shoulder).length
        slack = math.sqrt(max(reach * reach - away * away, 0.0))
        side = 1.0 if at > 0.0 else -1.0
        held = min(max(at, nearest - slack), nearest + slack)
        return point + blade * side * max(held * side, FISTS_APART)

    def _leg(self, pose, c, side, hips):
        """A leg from the hip to the foot on its spot; returns how much too far it reached (1: just)."""
        r, f, yaw = c["foot_" + side]
        heel, lift = c["heel_" + side][0], c["lift_" + side][0]
        rest_ball = self.head["ball_" + side]
        rest_ankle = self.head["foot_" + side] - rest_ball
        flat = Quaternion(UP, math.radians(yaw))
        # Lifting the heel tips the foot about its ball: toes down is a lean ahead.
        foot = flat @ Quaternion(Vector((1.0, 0.0, 0.0)), math.radians(heel))
        ball = Vector((0.0, 0.0, rest_ball.z)) + vec(r, f, lift)
        ankle = ball + foot @ rest_ankle
        hip = self._place(pose, "thigh_" + side, None).translation
        stretch = (ankle - hip).length / (self.thigh + self.shin)
        ahead = (flat @ vec(0.0, 1.0, 0.0)) * 0.6 + (hips @ vec(0.0, 1.0, 0.0)) * 0.4
        # Knees fall a little outward.
        ahead += (hips @ vec(1.0 if side == "r" else -1.0, 0.0, 0.0)) * 0.12
        joint, end, hinge = self._bend(hip, ankle, self.thigh, self.shin, ahead)
        # A knee bends the shin back, so the hinge (thigh x shin) is the rig's +X in the rest pose.
        down, left = Vector((0.0, 0.0, -1.0)), Vector((1.0, 0.0, 0.0))
        self._place(pose, "thigh_" + side, turned(down, left, joint - hip, hinge))
        self._place(pose, "calf_" + side, turned(down, left, end - joint, hinge))
        self._place(pose, "foot_" + side, foot)
        # The toes stay flat on the ground under a lifted heel, and hang a little in the air.
        toes = max(heel, 0.0) * (1.0 - min(lift / 0.12, 1.0) * 0.75)
        self._place(pose, "ball_" + side, foot @ Quaternion(Vector((1.0, 0.0, 0.0)), math.radians(-toes)))
        return stretch

    def write(self, name, frames, fps, upper=False):
        """An action with one key per frame of the poses given (a list of {bone: matrix}). upper: the
        clip also plays above legs that do something else, so its lowest spine bone is written as if the
        hips stood straight; the game (HeroPose) puts that right again over whatever the hips do."""
        action = bpy.data.actions.new(name)
        slot = action.slots.new(id_type='OBJECT', name="Hero")
        bag = action.layers.new("Layer").strips.new(type='KEYFRAME').channelbags.new(slot)
        count = len(frames)
        for bone in self.order:
            parent = self.parent[bone]
            inverse_local = self.local[bone].inverted()
            values = []
            previous = None
            for pose in frames:
                if upper and bone == SPINE[0]:
                    straight = self.rest[parent].to_quaternion().to_matrix().to_4x4()
                    relative = straight.inverted() @ pose[bone].to_quaternion().to_matrix().to_4x4()
                    relative.translation = self.local[bone].translation
                else:
                    relative = pose[parent].inverted() @ pose[bone] if parent else pose[bone]
                basis = inverse_local @ relative
                rotation = basis.to_quaternion()
                if previous is not None and previous.dot(rotation) < 0.0:
                    rotation.negate()
                previous = rotation
                values.append((rotation, basis.translation))
            channels = [("rotation_quaternion", 4, 0)]
            if bone in ("root", "pelvis"):
                channels.append(("location", 3, 1))
            for path, size, which in channels:
                for index in range(size):
                    curve = bag.fcurves.new(f'pose.bones["{bone}"].{path}', index=index)
                    curve.keyframe_points.add(count)
                    flat = []
                    for k, value in enumerate(values):
                        flat += [float(k), value[which][index]]
                    curve.keyframe_points.foreach_set("co", flat)
                    for point in curve.keyframe_points:
                        point.interpolation = 'LINEAR'
                    curve.update()
        action.use_frame_range = False
        return action


def _toward(a, b, axis, share):
    """Turns a toward b about axis by a share of the angle between them."""
    angle = math.atan2(axis.dot(a.cross(b)), a.dot(b))
    return Quaternion(axis, angle * share) @ a


def _round_front(a, b, chest, share):
    """From a to b (both from the shoulder) by share: straight there if they're close, round the front of
    the chest if they're on opposite sides of it, never through the body."""
    one, other = a.normalized(), b.normalized()
    apart = math.degrees(one.angle(other))
    ahead = chest @ Vector((0.0, -1.0, 0.0))
    direction = one.lerp(other, share) + ahead * (2.0 * share * (1.0 - share) * _ramp((apart - 60.0) / 80.0))
    return direction.normalized() * (a.length + (b.length - a.length) * share)


def _roll(forearm, plain, hand):
    """How far the hand is turned about the forearm from plain (radians, half a turn either way)."""
    relative = hand @ plain.inverted()
    roll = 2.0 * math.atan2(Vector((relative.x, relative.y, relative.z)).dot(forearm), relative.w)
    return (roll + math.pi) % (2.0 * math.pi) - math.pi


def _share(roll, share):
    """A joint's share of a hand's turn. It fades to nothing toward half a turn, where the turn changes
    sides (+180 is -180), so the joint never flips from one side to the other."""
    return roll * share * (1.0 - _ramp((abs(math.degrees(roll)) - 90.0) / 90.0))


def _across(vector, axis):
    """What of a vector points across an axis, one long."""
    across = vector - axis * vector.dot(axis)
    return across.normalized() if across.length > 1e-5 else axis.orthogonal().normalized()


def _smooth(x):
    return x * x * (3.0 - 2.0 * x)


def _ramp(x):
    return _smooth(min(max(x, 0.0), 1.0))


# --- Keys in time ------------------------------------------------------------------------------------

def curves(keys, length, loop=False):
    """keys: [(time, {channel: value, ...}), ...] in order. Returns f(time) -> channel values: each
    channel runs through its own keys on a cubic that never overshoots them (Fritsch-Carlson), so a hold
    stays a hold and a fast stretch between two keys starts and ends as fast as its neighbors ask."""
    tracks = {}
    for time, values in keys:
        for channel, value in values.items():
            value = value if isinstance(value, (tuple, list)) else (value,)
            if channel not in DEFAULTS:
                raise KeyError(channel)
            tracks.setdefault(channel, []).append((time, tuple(float(v) for v in value)))
    prepared = {}
    for channel, points in tracks.items():
        times = [p[0] for p in points]
        columns = []
        for index in range(len(points[0][1])):
            ys = [p[1][index] for p in points]
            columns.append((times, ys, _tangents(times, ys, loop, length)))
        prepared[channel] = columns

    def at(time):
        values = {channel: value for channel, value in DEFAULTS.items()}
        for channel, columns in prepared.items():
            values[channel] = tuple(_hermite(time, *column, loop, length) for column in columns)
        return values
    return at


def _tangents(xs, ys, loop, length):
    n = len(xs)
    if n == 1:
        return [0.0]
    slopes = [(ys[k + 1] - ys[k]) / (xs[k + 1] - xs[k]) for k in range(n - 1)]
    result = []
    for k in range(n):
        if k == 0 or k == n - 1:
            if loop:
                # The last key is the first one again.
                before, after = slopes[-1], slopes[0]
                h0, h1 = xs[-1] - xs[-2], xs[1] - xs[0]
            else:
                result.append(0.0)
                continue
        else:
            before, after = slopes[k - 1], slopes[k]
            h0, h1 = xs[k] - xs[k - 1], xs[k + 1] - xs[k]
        if before * after <= 0.0:
            result.append(0.0)
        else:
            w1, w2 = 2.0 * h1 + h0, h1 + 2.0 * h0
            result.append((w1 + w2) / (w1 / before + w2 / after))
    return result


def _hermite(x, xs, ys, ms, loop, length):
    if loop and len(xs) > 1:
        x = xs[0] + (x - xs[0]) % (xs[-1] - xs[0])
    if x <= xs[0] or len(xs) == 1:
        return ys[0]
    if x >= xs[-1]:
        return ys[-1]
    k = 0
    while x > xs[k + 1]:
        k += 1
    h = xs[k + 1] - xs[k]
    t = (x - xs[k]) / h
    t2, t3 = t * t, t * t * t
    return ((2 * t3 - 3 * t2 + 1) * ys[k] + (t3 - 2 * t2 + t) * h * ms[k] + (-2 * t3 + 3 * t2) * ys[k + 1]
            + (t3 - t2) * h * ms[k + 1])


def finger_poses(action_grip, action_open):
    """The hands' finger rotations out of two library clips: the right hand's grip and the left fist from
    one holding a sword, the open hand from an idle."""
    def local(action, side):
        bag = action.layers[0].strips[0].channelbag(action.slots[0])
        start = action.frame_range[0]
        poses = {}
        for curve in bag.fcurves:
            path = curve.data_path
            if not path.endswith("rotation_quaternion"):
                continue
            bone = path.split('"')[1]
            if bone.split("_")[0] in FINGERS and bone.endswith(side):
                poses.setdefault(bone, [1.0, 0.0, 0.0, 0.0])[curve.array_index] = curve.evaluate(start)
        return {bone: Quaternion(values).normalized() for bone, values in poses.items()}
    def other(poses, side):
        # The rig's sides mirror across X, which flips two axes.
        return {bone[:-2] + side: Quaternion((q.w, q.x, -q.y, -q.z)) for bone, q in poses.items()}
    grip, opened = local(action_grip, "_r"), local(action_open, "_l")
    return {"grip": grip, "free": other(opened, "_r"), "open": opened, "fist": other(grip, "_l")}
