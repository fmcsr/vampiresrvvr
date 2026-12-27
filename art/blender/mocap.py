"""Motion capture onto the Universal Animation Library rig: walk and run cycles from the 100STYLE
dataset (Ian Mason, CC BY 4.0: https://zenodo.org/records/8127870), cut into seamless in-place loops
and retargeted onto the rig the hero, the skeletons and the bosses share.

The dataset isn't in the repo: download 100STYLE.zip from the record above and unzip it into
art/sources/100style/ (so the styles' folders are in art/sources/100style/100STYLE/).

Each BVH file holds one style doing one kind of move for a minute or more: forward walking (FW) and
running (FR), backward (BW, BR), sideways (SW, SR), idling (ID). The actor walks to and fro across
the capture area, so a file is mostly straight stretches with turns between them. A clip is cut from
a straight stretch: one gait cycle (left foot down to left foot down) whose last pose meets its first
best, with what's left of the mismatch spread over the cycle so it loops cleanly, the forward drift
taken out (the game moves the body) and the cycle's speed kept for the game.

Retargeting: the BVH skeleton's rest pose is a T-pose facing +Z (Y up), and so is the rig's (facing
-Y, Z up, in Blender). Each rig bone takes the world-space rotation its mocap joint has turned from
the T-pose, applied to its own T-pose orientation; the pelvis also takes the hips' sway and bob,
scaled by the ratio of leg lengths.

Run inside Blender (numpy comes with it):
blender --background --factory-startup --python art/blender/mocap.py -- --analyze <Style> <MOVE>
prints the straight stretches and gait cycles found in one file. The model scripts (hero.py, ...)
import this module and call clip() to add retargeted actions to their armature.
"""
import math
import os
import sys

import numpy as np

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
DATA = os.path.join(ROOT, "art", "sources", "100style", "100STYLE")
CREDIT = "The 100STYLE Dataset - Ian Mason (CC BY 4.0)"

# Mocap joint for each rig bone. The mocap spine has four joints and the rig's three: the rig's
# spine_03 follows Chest4 (Chest3's turn included, since rotations are matched in world space).
BONE_MAP = {
    "pelvis": "Hips", "spine_01": "Chest", "spine_02": "Chest2", "spine_03": "Chest4", "neck_01": "Neck",
    "Head": "Head",
    "clavicle_l": "LeftCollar", "upperarm_l": "LeftShoulder", "lowerarm_l": "LeftElbow", "hand_l": "LeftWrist",
    "clavicle_r": "RightCollar", "upperarm_r": "RightShoulder", "lowerarm_r": "RightElbow", "hand_r": "RightWrist",
    "thigh_l": "LeftHip", "calf_l": "LeftKnee", "foot_l": "LeftAnkle", "ball_l": "LeftToe",
    "thigh_r": "RightHip", "calf_r": "RightKnee", "foot_r": "RightAnkle", "ball_r": "RightToe",
}
# A foot is down while its ankle is this close (cm) above its lowest and nearly still (cm/s).
CONTACT_HEIGHT = 4.0
CONTACT_SPEED = 25.0
# A straight stretch turns less than this (degrees per second, hips heading) and keeps its speed.
STRAIGHT_TURN = 25.0


# --- BVH --------------------------------------------------------------------------------------------

class Bvh:
    """A parsed BVH file: joints (name, parent index, offset, channel names) and the motion."""

    def __init__(self, path):
        self.path = path
        self.names = []
        self.parents = []
        self.offsets = []
        self.channels = []
        with open(path, "r", encoding="ascii", errors="replace") as handle:
            lines = handle.read().split("\n")
        stack = []
        index = 0
        while index < len(lines):
            words = lines[index].split()
            index += 1
            if not words:
                continue
            head = words[0]
            if head in ("ROOT", "JOINT"):
                self.names.append(words[1])
                self.parents.append(stack[-1] if stack else -1)
                self.offsets.append((0.0, 0.0, 0.0))
                self.channels.append([])
                stack.append(len(self.names) - 1)
            elif head == "End":
                # An end site: a block with an offset and no channels, skipped.
                depth = 0
                while index < len(lines):
                    token = lines[index].split()
                    index += 1
                    if token and token[0] == "{":
                        depth += 1
                    elif token and token[0] == "}":
                        depth -= 1
                        if depth == 0:
                            break
            elif head == "OFFSET":
                self.offsets[stack[-1]] = tuple(float(value) for value in words[1:4])
            elif head == "CHANNELS":
                self.channels[stack[-1]] = words[2:]
            elif head == "}":
                stack.pop()
            elif head == "MOTION":
                break
        count = int(lines[index].split()[1])
        self.frame_time = float(lines[index + 1].split()[2])
        rows = [line for line in lines[index + 2:index + 2 + count] if line.strip()]
        self.motion = np.array([[float(value) for value in row.split()] for row in rows], dtype=np.float64)
        self.offsets = np.array(self.offsets)

    def index(self, name):
        return self.names.index(name)

    def kinematics(self):
        """World rotations (frames x joints x 3 x 3) and positions (frames x joints x 3), in the
        file's space (Y up, cm)."""
        frames = len(self.motion)
        joints = len(self.names)
        rotations = np.zeros((frames, joints, 3, 3))
        positions = np.zeros((frames, joints, 3))
        column = 0
        local = []
        root_position = None
        for joint in range(joints):
            matrix = np.tile(np.eye(3), (frames, 1, 1))
            for channel in self.channels[joint]:
                values = self.motion[:, column]
                column += 1
                if channel.endswith("position"):
                    if root_position is None:
                        root_position = np.zeros((frames, 3))
                    root_position[:, "XYZ".index(channel[0])] = values
                else:
                    matrix = matrix @ _axis_rotation(channel[0], np.radians(values))
            local.append(matrix)
        for joint in range(joints):
            parent = self.parents[joint]
            if parent < 0:
                rotations[:, joint] = local[joint]
                positions[:, joint] = self.offsets[joint] + (root_position if root_position is not None else 0.0)
            else:
                rotations[:, joint] = rotations[:, parent] @ local[joint]
                positions[:, joint] = positions[:, parent] + np.einsum("fij,j->fi", rotations[:, parent], self.offsets[joint])
        return rotations, positions

    def leg_length(self):
        """Hip to ankle along the rest pose (cm)."""
        knee = self.offsets[self.index("LeftKnee")]
        ankle = self.offsets[self.index("LeftAnkle")]
        return float(np.linalg.norm(knee) + np.linalg.norm(ankle))


def _axis_rotation(axis, angles):
    cos = np.cos(angles)
    sin = np.sin(angles)
    matrix = np.zeros((len(angles), 3, 3))
    if axis == "X":
        matrix[:, 0, 0] = 1.0
        matrix[:, 1, 1] = cos
        matrix[:, 1, 2] = -sin
        matrix[:, 2, 1] = sin
        matrix[:, 2, 2] = cos
    elif axis == "Y":
        matrix[:, 1, 1] = 1.0
        matrix[:, 0, 0] = cos
        matrix[:, 0, 2] = sin
        matrix[:, 2, 0] = -sin
        matrix[:, 2, 2] = cos
    else:
        matrix[:, 2, 2] = 1.0
        matrix[:, 0, 0] = cos
        matrix[:, 0, 1] = -sin
        matrix[:, 1, 0] = sin
        matrix[:, 1, 1] = cos
    return matrix


def path_for(style, move):
    return os.path.join(DATA, style, "%s_%s.bvh" % (style, move))


# --- Gait ----------------------------------------------------------------------------------------------

class Gait:
    """Where the body goes in a file: heading, speed and direction of travel relative to the
    heading, and the feet's contacts, frame by frame."""

    def __init__(self, bvh):
        self.bvh = bvh
        self.rotations, self.positions = bvh.kinematics()
        self.fps = 1.0 / bvh.frame_time
        hips = bvh.index("Hips")
        left = bvh.index("LeftHip")
        right = bvh.index("RightHip")
        # Heading: perpendicular to the line from the right hip to the left one, on the ground.
        across = self.positions[:, left] - self.positions[:, right]
        across[:, 1] = 0.0
        across /= np.linalg.norm(across, axis=1, keepdims=True)
        # The actor faces +Z at rest with its left hip at +X: forward = left x up.
        self.forward = np.cross(across, np.array([0.0, 1.0, 0.0]))
        self.right = -across
        self.heading = np.degrees(np.arctan2(self.forward[:, 0], self.forward[:, 2]))
        ground = self.positions[:, hips].copy()
        ground[:, 1] = 0.0
        self.ground = _smooth(ground, 9)
        velocity = np.gradient(self.ground, axis=0) * self.fps
        self.speed = np.linalg.norm(velocity, axis=1)
        self.local_forward = np.einsum("fi,fi->f", velocity, self.forward)
        self.local_right = np.einsum("fi,fi->f", velocity, self.right)
        turn = np.degrees(np.gradient(np.unwrap(np.radians(self.heading)))) * self.fps
        self.turn_rate = _smooth(turn[:, None], 15)[:, 0]
        self.contacts = {side: self._contact("%sAnkle" % side) for side in ("Left", "Right")}

    def _contact(self, joint):
        ankle = self.positions[:, self.bvh.index(joint)]
        height = ankle[:, 1] - np.percentile(ankle[:, 1], 2)
        moving = np.linalg.norm(np.gradient(ankle[:, [0, 2]], axis=0), axis=1) * self.fps
        return (height < CONTACT_HEIGHT) & (moving < CONTACT_SPEED)

    def strikes(self, side):
        """Frames where the foot comes down."""
        down = self.contacts[side]
        return [int(i) for i in np.nonzero(down[1:] & ~down[:-1])[0] + 1]

    def stretches(self, first, last, min_seconds=2.0):
        """Straight stretches between first and last: [start, end) frame ranges."""
        steady = (np.abs(self.turn_rate) < STRAIGHT_TURN) & (self.speed > 0.25 * np.median(self.speed[first:last]))
        steady[:first] = False
        steady[last:] = False
        ranges = []
        start = None
        for frame, ok in enumerate(steady):
            if ok and start is None:
                start = frame
            elif not ok and start is not None:
                if frame - start >= min_seconds * self.fps:
                    ranges.append((start, frame))
                start = None
        if start is not None and len(steady) - start >= min_seconds * self.fps:
            ranges.append((start, len(steady)))
        return ranges


def _smooth(values, width):
    kernel = np.ones(width) / width
    padded = np.pad(values, ((width // 2, width - 1 - width // 2), (0, 0)), mode="edge")
    return np.stack([np.convolve(padded[:, i], kernel, mode="valid") for i in range(values.shape[1])], axis=1)


def frame_cuts(style, move):
    """The usable frame range of a file (Frame_Cuts.csv), or the whole file if it isn't listed."""
    path = os.path.join(DATA, "Frame_Cuts.csv")
    with open(path, "r", encoding="ascii", errors="replace") as handle:
        rows = [line.strip().split(",") for line in handle if line.strip()]
    header = rows[0]
    for row in rows[1:]:
        if row[0] == style:
            start = row[header.index("%s_START" % move)]
            stop = row[header.index("%s_STOP" % move)]
            if start != "N/A" and stop != "N/A":
                return int(start), int(stop)
    return None


def cycles(gait, first, last):
    """Gait cycles between first and last (a left foot coming down to the next), each a dict:
    start, end (frames), speed (cm/s), turn (mean |deg/s| of heading), side (share of the travel
    that is sideways) and error (how far, in cm, the body's pose at the end is from its pose at the
    start, joints measured from the hips in the hips' heading)."""
    strikes = [frame for frame in gait.strikes("Left") if first <= frame < last]
    found = []
    for start, end in zip(strikes, strikes[1:]):
        if not 0.45 * gait.fps <= end - start <= 2.2 * gait.fps:
            continue
        travel = gait.ground[end] - gait.ground[start]
        seconds = (end - start) / gait.fps
        heading = np.radians(np.mean(gait.heading[start:end]))
        forward = np.array([math.sin(heading), 0.0, math.cos(heading)])
        along = float(np.dot(travel, forward))
        found.append({
            "start": start, "end": end, "seconds": seconds, "speed": float(np.linalg.norm(travel)) / seconds,
            "turn": float(np.mean(np.abs(gait.turn_rate[start:end]))),
            "side": math.sqrt(max(0.0, 1.0 - (along / max(float(np.linalg.norm(travel)), 1e-6)) ** 2)),
            "error": pose_error(gait, start, end),
        })
    return found


def body_pose(gait, frame):
    """Every joint's position measured from the hips, turned so the hips' heading is +Z (cm)."""
    hips = gait.bvh.index("Hips")
    heading = math.radians(gait.heading[frame])
    turn = _yaw_matrix(-heading)
    return (gait.positions[frame] - gait.positions[frame, hips]) @ turn.T


def pose_error(gait, a, b):
    return float(np.mean(np.linalg.norm(body_pose(gait, a) - body_pose(gait, b), axis=1)))


def _yaw_matrix(angle):
    """Turns about +Y (the BVH's up) by angle (radians), counter-clockwise seen from above."""
    cos, sin = math.cos(angle), math.sin(angle)
    return np.array([[cos, 0.0, sin], [0.0, 1.0, 0.0], [-sin, 0.0, cos]])


# A clean cycle: straight enough and looping well enough to cut as it is.
CLEAN_TURN = 20.0
CLEAN_ERROR = 6.0


def best_cycle(style, move, speed="fast", sideways=False):
    """The cleanest gait cycle of a file: straight (low turning), going the file's way (ahead or
    back; sideways for SW/SR), looping well, and as fast as asked: "fastest" (the fastest clean
    one), "fast" (around the top 15% of the file's speeds) or "typical" (around the median).
    Returns (gait, start, end)."""
    bvh = Bvh(path_for(style, move))
    gait = Gait(bvh)
    first, last = frame_cuts(style, move) or (0, len(bvh.motion))
    found = cycles(gait, first, last)
    if not found:
        raise RuntimeError("No gait cycles in %s_%s" % (style, move))
    speeds = np.array([cycle["speed"] for cycle in found])
    if speed == "fastest":
        clean = [cycle for cycle in found if cycle["turn"] < CLEAN_TURN and cycle["error"] < CLEAN_ERROR]
        if clean:
            found = clean
            speeds = np.array([cycle["speed"] for cycle in found])
        goal = float(np.max(speeds))
    else:
        goal = np.percentile(speeds, 85 if speed == "fast" else 50)
    def cost(cycle):
        off_way = (1.0 - cycle["side"]) if sideways else cycle["side"]
        return (cycle["turn"] / 10.0 + cycle["error"] / 2.0 + off_way * 10.0
                + abs(cycle["speed"] - goal) / max(goal, 1.0) * 8.0)
    pick = min(found, key=cost)
    print("CYCLE %s_%s %d-%d: %.2f s, %.0f cm/s, turning %.0f deg/s, sideways %.2f, loop error %.1f cm" % (
        style, move, pick["start"], pick["end"], pick["seconds"], pick["speed"], pick["turn"], pick["side"], pick["error"]))
    return gait, pick["start"], pick["end"]


def survey(move, styles=None):
    """Every style's cleanest straight cycles of one move, fastest first: style, speed (cm/s), turn,
    loop error."""
    styles = styles or sorted(name for name in os.listdir(DATA) if os.path.isdir(os.path.join(DATA, name)))
    rows = []
    for style in styles:
        if not os.path.exists(path_for(style, move)):
            continue
        bvh = Bvh(path_for(style, move))
        gait = Gait(bvh)
        first, last = frame_cuts(style, move) or (0, len(bvh.motion))
        clean = [cycle for cycle in cycles(gait, first, last) if cycle["turn"] < 20.0 and cycle["error"] < 6.0]
        if clean:
            fastest = max(clean, key=lambda cycle: cycle["speed"])
            rows.append((style, fastest["speed"], fastest["turn"], fastest["error"], fastest["seconds"], len(clean)))
    for row in sorted(rows, key=lambda row: -row[1]):
        print("SURVEY %s %-18s %5.0f cm/s  turn %4.1f  error %4.1f cm  cycle %.2f s  (%d clean)" % ((move,) + row))


def analyze(style, move):
    bvh = Bvh(path_for(style, move))
    gait = Gait(bvh)
    cuts = frame_cuts(style, move) or (0, len(bvh.motion))
    print("FILE %s_%s: %d frames at %.0f fps, usable %d-%d, leg %.1f cm" % (
        style, move, len(bvh.motion), gait.fps, cuts[0], cuts[1], bvh.leg_length()))
    for start, end in gait.stretches(*cuts):
        forward = float(np.mean(gait.local_forward[start:end]))
        right = float(np.mean(gait.local_right[start:end]))
        strikes = [frame for frame in gait.strikes("Left") if start <= frame < end]
        periods = np.diff(strikes) / gait.fps if len(strikes) > 1 else []
        print("  stretch %5d-%5d (%.1f s): forward %+6.1f cm/s, right %+6.1f cm/s, left strikes %d, cycle %s s" % (
            start, end, (end - start) / gait.fps, forward, right, len(strikes),
            "%.2f" % float(np.median(periods)) if len(periods) else "-"))


# --- Retargeting ------------------------------------------------------------------------------------

def _rest_frame(rig):
    """The rig's facing at rest in the world: (right, up, forward) unit vectors, with up +Z and
    forward the way its toes point."""
    from mathutils import Vector
    bones = rig.data.bones
    world = rig.matrix_world
    toes = sum((world @ bones["ball_%s" % side].head_local for side in "lr"), Vector()) / 2.0
    ankles = sum((world @ bones["foot_%s" % side].head_local for side in "lr"), Vector()) / 2.0
    forward = Vector((toes.x - ankles.x, toes.y - ankles.y, 0.0)).normalized()
    up = Vector((0.0, 0.0, 1.0))
    return forward.cross(up), up, forward


def _leg(rig):
    """Hip to ankle along the rig's rest pose, in world units."""
    bones = rig.data.bones
    world = rig.matrix_world
    thigh, calf, foot = (world @ bones[name].head_local for name in ("thigh_l", "calf_l", "foot_l"))
    return (calf - thigh).length + (foot - calf).length


# The arms, from the collarbones down: kept in the hold's pose with keep_arms.
ARMS = ("clavicle_", "upperarm_", "lowerarm_", "hand_")


def retarget(rig, gait, start, end, name, fps=None, hold=None, keep_arms=False):
    """Adds an action called name to the rig: frames start..end of the gait (one cycle) as a seamless
    in-place loop sampled at fps, the scene's if not given (a clip keyed at any other rate would come out
    of the exporter longer or shorter than it was walked, and its feet would slide). hold: an action whose first frame poses the bones the mocap doesn't
    move (the fingers gripping a weapon); without one they stay at rest. keep_arms: the arms keep
    the hold's pose too, riding on the walking chest (a staff or a crossbow held steady instead of
    swinging). Returns (action, speed): speed is the ground speed (world units per second) at which
    its feet don't slide."""
    import bpy
    from mathutils import Matrix, Quaternion, Vector
    fps = fps or bpy.context.scene.render.fps
    bvh = gait.bvh
    world_rotation = rig.matrix_world.to_3x3().normalized()
    world_scale = rig.matrix_world.to_scale()[0]
    bones = rig.data.bones
    # BVH axes (right -X, up +Y, forward +Z) onto the rig's.
    right, up, forward = _rest_frame(rig)
    rig_axes = np.array([list(right), list(up), list(forward)]).T
    bvh_axes = np.array([[-1.0, 0.0, 0.0], [0.0, 1.0, 0.0], [0.0, 0.0, 1.0]]).T
    axes = rig_axes @ bvh_axes.T
    scale = _leg(rig) / bvh.leg_length()

    frames = np.arange(start, end + 1)
    # Straighten the cycle: its heading (a line fitted through it) turned to face ahead, frame by frame.
    heading = np.unwrap(np.radians(gait.heading[frames]))
    slope, offset = np.polyfit(frames - start, heading, 1)
    straight = [_yaw_matrix(-(offset + slope * (frame - start))) for frame in frames]
    mean_turn = _yaw_matrix(-(offset + slope * (end - start) / 2.0))
    hips = bvh.index("Hips")
    standing = float(np.median(gait.positions[:20, hips, 1]))
    travel = mean_turn @ (gait.positions[end, hips] - gait.positions[start, hips])
    travel[1] = 0.0

    rest = {bone.name: np.array(world_rotation @ bone.matrix_local.to_3x3()) for bone in bones}
    rest_local = {bone.name: np.array(bone.matrix_local.to_3x3()) for bone in bones}
    # The hold's grip, for the bones below the hands (the fingers), and the arms with keep_arms.
    held = {}
    in_hands = {bone.name for side in "lr" if "hand_%s" % side in bones for bone in bones["hand_%s" % side].children_recursive}
    if keep_arms:
        in_hands |= {bone.name for bone in bones if bone.name.startswith(ARMS)}
    if hold is not None:
        for curve in _channelbag(hold).fcurves:
            if curve.data_path.endswith(".rotation_quaternion"):
                bone_name = curve.data_path.split('"')[1]
                if bone_name in in_hands:
                    held.setdefault(bone_name, [1.0, 0.0, 0.0, 0.0])[curve.array_index] = curve.evaluate(hold.frame_range[0])
    joint = {bone: bvh.index(source) for bone, source in BONE_MAP.items() if bone in bones and bone not in held}
    order = [bone for bone in _hierarchy(rig)]

    rotations = {name: [] for name in order}
    pelvis_offsets = []
    for index, frame in enumerate(frames):
        armature = {}
        for bone_name in order:
            bone = bones[bone_name]
            parent = bone.parent.name if bone.parent else None
            if bone_name in joint:
                source = axes @ straight[index] @ gait.rotations[frame, joint[bone_name]] @ axes.T
                armature[bone_name] = world_rotation_inverse(world_rotation) @ (source @ rest[bone_name])
            else:
                basis = np.array(Quaternion(held.get(bone_name, (1.0, 0.0, 0.0, 0.0))).to_matrix())
                relative = (np.linalg.inv(rest_local[parent]) @ rest_local[bone_name]) if parent else rest_local[bone_name]
                armature[bone_name] = (armature[parent] if parent else np.eye(3)) @ relative @ basis
            if parent:
                basis = np.linalg.inv(rest_local[bone_name]) @ rest_local[parent] @ np.linalg.inv(armature[parent]) @ armature[bone_name]
            else:
                basis = np.linalg.inv(rest_local[bone_name]) @ armature[bone_name]
            rotations[bone_name].append(Matrix(basis.tolist()).to_quaternion())
        # The hips' sway and bob (the drift ahead taken out), turned and scaled onto the rig.
        along = (frame - start) / max(end - start, 1)
        hips_at = mean_turn @ (gait.positions[frame, hips] - gait.positions[start, hips]) - travel * along
        hips_at[1] = gait.positions[frame, hips, 1] - standing
        world_offset = axes @ hips_at * scale
        pelvis_offsets.append(np.linalg.inv(rest_local["pelvis"]) @ (world_rotation_inverse(world_rotation) @ world_offset) / world_scale)

    count = max(2, round((end - start) / gait.fps * fps))
    action = bpy.data.actions.new(name)
    slot = action.slots.new(id_type='OBJECT', name=rig.name)
    bag = action.layers.new("Layer").strips.new(type='KEYFRAME').channelbags.new(slot)
    for bone_name in order:
        samples = _resample_quaternions(rotations[bone_name], count)
        _close_loop_quaternions(samples)
        path = 'pose.bones["%s"].rotation_quaternion' % bone_name
        for component in range(4):
            _key(bag, path, component, [sample[component] for sample in samples])
        location = [Vector((0.0, 0.0, 0.0))] * (count + 1)
        if bone_name == "pelvis":
            location = _resample_vectors(pelvis_offsets, count)
            drift = (location[-1] - location[0])
            location = [value - drift * (k / count) for k, value in enumerate(location)]
        path = 'pose.bones["%s"].location' % bone_name
        for component in range(3):
            _key(bag, path, component, [value[component] for value in location])
        path = 'pose.bones["%s"].scale' % bone_name
        for component in range(3):
            _key(bag, path, component, [1.0] * (count + 1))
    action.use_frame_range = False
    seconds = count / fps
    speed = float(np.linalg.norm(travel)) * scale / seconds
    print("CLIP %s: %d frames (%.2f s) at %d fps, %.2f m/s, scale %.4f" % (name, count, seconds, fps, speed, scale))
    return action, speed


def clip(rig, style, move, name, speed="fast", fps=None, hold=None, keep_arms=False):
    """retarget() of a file's cleanest cycle (best_cycle())."""
    gait, start, end = best_cycle(style, move, speed, sideways=move in ("SW", "SR"))
    return retarget(rig, gait, start, end, name, fps, hold, keep_arms)


def restride(rig, action, name, stride=1.0, lower=0.0, lift=1.0, pitch=None, arms=None, sway=1.0):
    """A walk or run made over: a copy of a looping action, called name, whose steps are stride times as
    long. Every ankle's way ahead and back (measured from the hips' middle) is scaled and the legs are
    bent to follow (two-bone IK), so the feet still plant without sliding; the feet keep their own
    slant. lower drops the hips (world units), lift scales how high the feet come up, pitch leans bones
    forward ({bone: degrees}; negative leans them back), arms = (hold, weight) draws the arms toward a
    pose (hold's first frame) by weight, and sway scales the hips' bob and sway. Returns (action,
    speed): the ground speed (world units a second) at which its feet don't slide, measured."""
    import bpy
    from mathutils import Matrix, Quaternion, Vector
    scene = bpy.context.scene
    bones = rig.data.bones
    order = _hierarchy(rig)
    unit = rig.matrix_world.to_scale()[0]
    turn = rig.matrix_world.to_3x3().normalized().inverted()
    _right, up, forward = _rest_frame(rig)
    up, forward = (turn @ up).normalized(), (turn @ forward).normalized()
    across = up.cross(forward).normalized()
    lower /= unit

    held = {}
    if arms is not None:
        _wear(rig, arms[0])
        scene.frame_set(int(arms[0].frame_range[0]))
        held = {bone: rig.pose.bones[bone].matrix_basis.to_quaternion() for bone in order if bone.startswith(ARMS)}
    _wear(rig, action)
    first, last = action.frame_range
    seconds = (last - first) / scene.render.fps
    count = max(2, round(last - first))
    source = []
    for k in range(count + 1):
        at = first + (last - first) * k / count
        scene.frame_set(int(at), subframe=at - int(at))
        source.append({bone: (rig.pose.bones[bone].matrix.copy(), rig.pose.bones[bone].matrix_basis.copy()) for bone in order})
    middle = sum((pose["pelvis"][0].translation for pose in source), Vector()) / len(source)
    floor = {side: min(pose["foot_" + side][0].translation.dot(up) for pose in source) for side in "lr"}
    to_rest = {bone: (bones[bone].parent.matrix_local.inverted() @ bones[bone].matrix_local) if bones[bone].parent else bones[bone].matrix_local.copy()
               for bone in order}

    keys = {bone: ([], []) for bone in order}
    short = 0
    for pose in source:
        made, basis = {}, {}

        def settle(bone, wanted=None):
            """Puts a bone where its source pose (or wanted, in the armature's space) has it."""
            parent = bones[bone].parent
            above = (made[parent.name] @ to_rest[bone]) if parent else to_rest[bone]
            basis[bone] = pose[bone][1].copy() if wanted is None else above.inverted() @ wanted
            made[bone] = above @ basis[bone]

        for bone in order:
            side = bone[-1]
            if bone.startswith("thigh_"):
                calf, foot = "calf_" + side, "foot_" + side
                hip0, knee0, ankle0 = (pose[b][0].translation for b in (bone, calf, foot))
                hip = (made["pelvis"] @ to_rest[bone]).translation
                ankle = ankle0 + forward * ((ankle0 - middle).dot(forward) * (stride - 1.0)) + up * ((ankle0.dot(up) - floor[side]) * (lift - 1.0))
                upper, under = (knee0 - hip0).length, (ankle0 - knee0).length
                way = ankle - hip
                reach = way.length
                if reach > (upper + under) * 0.998:
                    short += 1
                    reach = (upper + under) * 0.998
                way.normalize()
                ankle = hip + way * reach
                line = (ankle0 - hip0).normalized()
                bend = (knee0 - hip0) - line * (knee0 - hip0).dot(line)
                bend = bend if bend.length > 0.01 * upper else forward.copy()
                bend = (bend - way * bend.dot(way)).normalized()
                along = (upper * upper + reach * reach - under * under) / (2.0 * reach)
                knee = hip + way * along + bend * math.sqrt(max(upper * upper - along * along, 0.0))
                settle(bone, _turned(pose[bone][0], (knee0 - hip0).rotation_difference(knee - hip), hip))
                settle(calf, _turned(pose[calf][0], (ankle0 - knee0).rotation_difference(ankle - knee), knee))
                settle(foot, _turned(pose[foot][0], Quaternion(), ankle))
            elif bone.startswith(("calf_", "foot_")):
                continue
            else:
                settle(bone)
                if bone == "pelvis":
                    here = made[bone].translation
                    off = here - middle
                    settle(bone, _turned(made[bone], Quaternion(), middle + off * sway - up * lower))
                elif pitch and bone in pitch:
                    settle(bone, _turned(made[bone], Quaternion(across, math.radians(pitch[bone])), made[bone].translation))
                elif bone in held:
                    own = basis[bone].to_quaternion()
                    blended = own.slerp(held[bone] if own.dot(held[bone]) >= 0.0 else -held[bone], arms[1])
                    basis[bone] = Matrix.Translation(basis[bone].translation) @ blended.to_matrix().to_4x4()
                    parent = bones[bone].parent
                    made[bone] = made[parent.name] @ to_rest[bone] @ basis[bone]
        for bone in order:
            keys[bone][0].append(basis[bone].to_quaternion())
            keys[bone][1].append(basis[bone].translation.copy())
    if short:
        print("RESTRIDE %s: a leg was too short for its step in %d of %d poses" % (name, short, 2 * len(source)))

    made_action = bpy.data.actions.new(name)
    slot = made_action.slots.new(id_type='OBJECT', name=rig.name)
    bag = made_action.layers.new("Layer").strips.new(type='KEYFRAME').channelbags.new(slot)
    for bone in order:
        turns, places = keys[bone]
        for k in range(1, len(turns)):
            if turns[k].dot(turns[k - 1]) < 0.0:
                turns[k].negate()
        for component in range(4):
            _key(bag, 'pose.bones["%s"].rotation_quaternion' % bone, component, [value[component] for value in turns])
        for component in range(3):
            _key(bag, 'pose.bones["%s"].location' % bone, component, [value[component] for value in places])
            _key(bag, 'pose.bones["%s"].scale' % bone, component, [1.0] * (count + 1))
    made_action.use_frame_range = False
    speed = planted_speed(rig, made_action, seconds)
    print("RESTRIDE %s: %.2f s, steps x%.2f, %.2f m/s" % (name, seconds, stride, speed))
    return made_action, speed


def pose_clip(rig, name, poses):
    """A clip made of single poses: [(seconds, action or its name, the second of it to take)], eased from
    one to the next. Returns the action."""
    import bpy
    scene = bpy.context.scene
    fps = scene.render.fps
    order = _hierarchy(rig)
    taken = []
    for at, action, second in poses:
        action = bpy.data.actions[action] if isinstance(action, str) else action
        _wear(rig, action)
        frame = action.frame_range[0] + second * fps
        scene.frame_set(int(frame), subframe=frame - int(frame))
        taken.append((at, {bone: (rig.pose.bones[bone].matrix_basis.to_quaternion(), rig.pose.bones[bone].matrix_basis.translation.copy()) for bone in order}))
    count = max(2, round(taken[-1][0] * fps))
    made = bpy.data.actions.new(name)
    slot = made.slots.new(id_type='OBJECT', name=rig.name)
    bag = made.layers.new("Layer").strips.new(type='KEYFRAME').channelbags.new(slot)
    for bone in order:
        turns, places = [], []
        for k in range(count + 1):
            now = taken[-1][0] * k / count
            index = max(i for i, pose in enumerate(taken) if pose[0] <= now + 1e-6)
            here, there = taken[index], taken[min(index + 1, len(taken) - 1)]
            t = (now - here[0]) / (there[0] - here[0]) if there[0] > here[0] else 0.0
            t = t * t * (3.0 - 2.0 * t)
            a, b = here[1][bone], there[1][bone]
            turn = a[0].slerp(b[0] if a[0].dot(b[0]) >= 0.0 else -b[0], t)
            if turns and turn.dot(turns[-1]) < 0.0:
                turn.negate()
            turns.append(turn)
            places.append(a[1].lerp(b[1], t))
        for component in range(4):
            _key(bag, 'pose.bones["%s"].rotation_quaternion' % bone, component, [value[component] for value in turns])
        for component in range(3):
            _key(bag, 'pose.bones["%s"].location' % bone, component, [value[component] for value in places])
            _key(bag, 'pose.bones["%s"].scale' % bone, component, [1.0] * (count + 1))
    made.use_frame_range = False
    return made


def planted_speed(rig, action, seconds=None):
    """How fast (world units a second) the ground must go by under a looping action for its planted foot
    not to slide: the median speed of the balls of the feet going back while they're down."""
    import bpy
    scene = bpy.context.scene
    _wear(rig, action)
    first, last = action.frame_range
    seconds = seconds or (last - first) / scene.render.fps
    _right, _up, forward = _rest_frame(rig)
    steps = 90
    tracks = {"l": [], "r": []}
    for k in range(steps + 1):
        at = first + (last - first) * k / steps
        scene.frame_set(int(at), subframe=at - int(at))
        for side in "lr":
            point = rig.matrix_world @ rig.pose.bones["ball_" + side].head
            tracks[side].append((point.dot(forward), point.z))
    speeds = []
    for side in "lr":
        track = np.array(tracks[side])
        back = -np.gradient(track[:, 0], seconds / steps)
        down = track[:, 1] < track[:, 1].min() + 0.025
        speeds += list(back[down & (back > 0.0)])
    return float(np.median(speeds)) if speeds else 0.0


def _turned(matrix, rotation, place):
    """A bone's matrix turned (in the armature's space) and moved to place."""
    turned = (rotation.to_matrix() @ matrix.to_3x3()).to_4x4()
    turned.translation = place
    return turned


def _wear(rig, action):
    rig.animation_data_create()
    rig.animation_data.action = action
    if hasattr(rig.animation_data, "action_slot") and len(action.slots):
        rig.animation_data.action_slot = action.slots[0]


def world_rotation_inverse(world_rotation):
    return np.array(world_rotation.transposed())


def _hierarchy(rig):
    """Bone names, parents before children."""
    ordered = []
    def visit(bone):
        ordered.append(bone.name)
        for child in bone.children:
            visit(child)
    for bone in rig.data.bones:
        if bone.parent is None:
            visit(bone)
    return ordered


def _channelbag(action):
    return action.layers[0].strips[0].channelbag(action.slots[0])


def _resample_quaternions(values, count):
    """count + 1 samples evenly over the values (the last one at the end), nlerp between them."""
    from mathutils import Quaternion
    steady = [values[0].copy()]
    for value in values[1:]:
        value = value.copy()
        if steady[-1].dot(value) < 0.0:
            value.negate()
        steady.append(value)
    samples = []
    for k in range(count + 1):
        at = k * (len(steady) - 1) / count
        low = min(int(at), len(steady) - 2)
        weight = at - low
        sample = steady[low].slerp(steady[low + 1], weight)
        samples.append(Quaternion(sample))
    return samples


def _close_loop_quaternions(samples):
    """Spreads the end's mismatch with the start over the loop, so the last sample is the first."""
    from mathutils import Quaternion
    count = len(samples) - 1
    if samples[0].dot(samples[-1]) < 0.0:
        for sample in samples:
            sample.negate()
    error = samples[-1] @ samples[0].inverted()
    undo = error.inverted()
    identity = Quaternion((1.0, 0.0, 0.0, 0.0))
    for k, sample in enumerate(samples):
        fix = identity.slerp(undo, k / count)
        samples[k] = fix @ sample
    samples[-1] = samples[0].copy()


def _resample_vectors(values, count):
    from mathutils import Vector
    samples = []
    for k in range(count + 1):
        at = k * (len(values) - 1) / count
        low = min(int(at), len(values) - 2)
        weight = at - low
        samples.append(Vector(values[low]).lerp(Vector(values[low + 1]), weight))
    return samples


def _key(bag, path, index, values):
    curve = bag.fcurves.new(path, index=index)
    curve.keyframe_points.add(len(values))
    coordinates = []
    for frame, value in enumerate(values):
        coordinates += [float(frame), float(value)]
    curve.keyframe_points.foreach_set("co", coordinates)
    for point in curve.keyframe_points:
        point.interpolation = 'LINEAR'
    curve.update()


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if args and args[0] == "--analyze":
        for move in args[2:]:
            analyze(args[1], move)
    elif args and args[0] == "--survey":
        survey(args[1], args[2:] or None)
