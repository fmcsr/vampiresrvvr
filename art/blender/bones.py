"""A real human skeleton on the game's rig: the bones of BodyParts3D (scanned from a person, each bone a
mesh of its own), lightened for a horde and laid bone by bone onto the Universal Animation Library's
rest pose. The scan stands with its arms hanging and palms forward; the rig stands in a T with its
palms down. So the trunk keeps its shape and is only scaled to the rig's height, and every limb
segment is turned and stretched from the scan's joints (found where two bones meet) to the rig's. The
fingers are curled round a grip, and the jaw hangs a little open.

BodyParts3D, (c) The Database Center for Life Science, licensed under CC Attribution 4.0 International
(https://dbarchive.biosciencedbc.jp/en/bodyparts3d/): credit it wherever the game ships.
"""
import math
import os
import re
import zipfile

import bmesh
import bpy
from mathutils import Matrix, Vector
from mathutils.kdtree import KDTree

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SCAN = os.path.join(ROOT, "art", "sources", "bodyparts3d", "isa_BP3D_4.0_obj_99.zip")

ORDINALS = "first second third fourth fifth sixth seventh eighth ninth tenth eleventh twelfth".split()
CARPALS = "scaphoid lunate triquetral pisiform trapezium trapezoid capitate hamate".split()
FINGERS = ("index finger", "middle finger", "ring finger", "little finger")
TOES = ("big toe", "second toe", "third toe", "fourth toe", "little toe")
SKULL = ("Frontal bone", "Occipital bone", "Sphenoid bone", "Ethmoid", "Vomer")
SKULL_SIDES = ("parietal bone", "temporal bone", "maxilla", "zygomatic bone", "nasal bone", "lacrimal bone", "palatine bone", "inferior nasal concha")

# How many triangles each kind of bone keeps (the first pattern that fits its name).
TRIANGLES = [("tooth", 10), ("Mandible", 340), ("maxilla", 200), ("Frontal|parietal", 170), ("temporal", 140), ("Occipital", 130),
             ("zygomatic", 70), ("Sphenoid|Ethmoid", 60), ("nasal|lacrimal|palatine|Vomer|concha", 20),
             ("rib$", 64), ("costal cartilage", 20), ("Body of sternum|Manubrium", 60), ("Xiphoid", 10), ("scapula", 170), ("clavicle", 60),
             ("vertebra|Atlas|Axis", 74), ("Sacrum", 150), ("Coccyx", 16), ("hip bone", 300), ("femur", 230), ("tibia", 170), ("fibula", 60),
             ("patella", 24), ("humerus", 170), ("radius|ulna", 90), ("calcaneus|talus", 60), ("metatarsal|metacarpal", 28), ("phalanx", 14),
             (".", 14)]


def scans(archive):
    """(English name, path) of every scan in it."""
    for path in archive.namelist():
        if path.endswith(".obj"):
            with archive.open(path) as file:
                head = file.read(1500).decode("utf8", "replace")
            found = re.search(r"English name\s*:\s*(.*)", head)
            if found:
                yield found.group(1).strip(), path


def _names():
    """Scan file of every bone, by its English name."""
    names = {}
    with zipfile.ZipFile(SCAN) as archive:
        for name, path in scans(archive):
            names.setdefault(name, path)
    return names


def scan(archive, path, name, triangles=20000):
    """One scan as a mesh of no more triangles than that, in metres."""
    vertices, faces = [], []
    for line in archive.read(path).decode("utf8", "replace").splitlines():
        if line.startswith("v "):
            vertices.append([float(value) * 0.001 for value in line.split()[1:4]])
        elif line.startswith("f "):
            faces.append([int(part.split("/")[0]) - 1 for part in line.split()[1:]])
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(vertices, [], faces)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0002)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    now = sum(len(polygon.vertices) - 2 for polygon in mesh.polygons)
    if now > triangles:
        modifier = obj.modifiers.new("Decimate", 'DECIMATE')
        modifier.ratio = triangles / now
        modifier.use_collapse_triangulate = True
        light = bpy.data.meshes.new_from_object(obj.evaluated_get(bpy.context.evaluated_depsgraph_get()))
        obj.modifiers.clear()
        obj.data = light
        bpy.data.meshes.remove(mesh)
    for polygon in obj.data.polygons:
        polygon.use_smooth = True
    return obj


def triangles_for(name, detail):
    return max(8, int(next(count for pattern, count in TRIANGLES if re.search(pattern, name)) * detail))


def load(detail=1.0, light_skull=False):
    """Every bone of the scan by name (Right .../Left ... as in the scan). The bones of the braincase stay
    whole: they're thin, and made light one by one, their two sides would cross and leave holes in it.
    light_skull makes them light all the same, for a skull nobody sees up close."""
    whole = re.compile("$^" if light_skull else "|".join(SKULL + SKULL_SIDES))
    wanted = list(SKULL) + ["Mandible", "Atlas", "Axis", "Sacrum", "Coccyx", "Manubrium", "Body of sternum", "Xiphoid process"]
    wanted += [f"{n.capitalize()} cervical vertebra" for n in ORDINALS[2:7]] + [f"{n.capitalize()} thoracic vertebra" for n in ORDINALS]
    wanted += [f"{n.capitalize()} lumbar vertebra" for n in ORDINALS[:5]]
    for side in ("Left", "Right"):
        low = side.lower()
        wanted += [f"{side} {n}" for n in SKULL_SIDES + ("clavicle", "scapula", "humerus", "radius", "ulna", "hip bone", "femur", "patella", "tibia",
                                                         "fibula", "talus", "calcaneus", "cuboid bone", "medial cuneiform bone",
                                                         "intermediate cuneiform bone", "lateral cuneiform bone")]
        wanted += [f"{side} {n} rib" for n in ORDINALS] + [f"{side} {n} costal cartilage" for n in ORDINALS[:7]] + [f"{side} {n}" for n in CARPALS]
        wanted += [f"{side} {n} {kind} bone" for n in ORDINALS[:5] for kind in ("metacarpal", "metatarsal")] + [f"Navicular bone of {low} foot"]
        wanted += [f"{joint} phalanx of {low} {digit}" for digit in FINGERS + TOES + ("thumb",) for joint in ("Proximal", "Middle", "Distal")]
        wanted += [f"{side} {row} {tooth} tooth" for row in ("upper", "lower") for tooth in
                   ("central secondary incisor", "lateral secondary incisor", "secondary canine", "first secondary premolar",
                    "second secondary premolar", "first secondary molar", "second secondary molar")]
    names = _names()
    bones = {}
    with zipfile.ZipFile(SCAN) as archive:
        for name in wanted:
            if name in names:
                bones[name] = scan(archive, names[name], name, 1 << 30 if whole.search(name) else triangles_for(name, detail))
    return bones


# --- Joints -------------------------------------------------------------------------------------------

def _points(objects):
    return [vertex.co.copy() for obj in objects for vertex in obj.data.vertices]


def _meet(a, b):
    """Where two bones (or groups of them) meet: the middle of the parts closest to each other."""
    first, second = _points(a), _points(b)
    tree = KDTree(len(second))
    for index, point in enumerate(second):
        tree.insert(point, index)
    tree.balance()
    near = sorted(((tree.find(point), point) for point in first), key=lambda hit: hit[0][2])
    reach = near[0][0][2] + 0.012
    close = [(point + hit[0]) * 0.5 for hit, point in near if hit[2] <= reach]
    return sum(close, Vector()) / len(close)


def _middle(objects):
    points = _points(objects)
    low = Vector([min(p[k] for p in points) for k in range(3)])
    high = Vector([max(p[k] for p in points) for k in range(3)])
    return (low + high) * 0.5


def _basis(along, reference):
    """A right-handed frame: Y along a limb, Z as near reference as it gets."""
    y = along.normalized()
    x = y.cross(reference).normalized()
    return Matrix((x, y, x.cross(y))).transposed()


def _carry(start, end, reference, to_start, to_end, to_reference, thick=1.0):
    """The transform that lays a limb from start-end onto to_start-to_end, its reference side turned to
    to_reference; thick scales it across."""
    stretch = (to_end - to_start).length / (end - start).length
    scale = Matrix.Diagonal((stretch * thick, stretch, stretch * thick))
    turn = _basis(to_end - to_start, to_reference) @ scale @ _basis(end - start, reference).transposed()
    return Matrix.Translation(to_start) @ turn.to_4x4() @ Matrix.Translation(-start)


def _move(objects, matrix):
    for obj in objects:
        obj.data.transform(matrix)
        if matrix.determinant() < 0.0:
            obj.data.flip_normals()
        obj.data.update()


def _curl(bones, side, matrix_hand):
    """Curls the fingers (in the scan's pose, hanging) round a grip before the hand is carried over."""
    low = side.lower()
    forward = Vector((0.0, -1.0, 0.0))
    for digit in FINGERS:
        nth = {"index finger": "second", "middle finger": "third", "ring finger": "fourth", "little finger": "fifth"}[digit]
        chain = [bones[f"{joint} phalanx of {low} {digit}"] for joint in ("Proximal", "Middle", "Distal") if f"{joint} phalanx of {low} {digit}" in bones]
        previous = bones.get(f"{side} {nth} metacarpal bone")
        if previous is None:
            continue
        for index, angle in enumerate((68.0, 82.0, 48.0)[:len(chain)]):
            joint = _meet([previous], [chain[index]])
            hang = (_middle([chain[index]]) - joint).normalized()
            axis = hang.cross(forward).normalized()
            _move(chain[index:], Matrix.Translation(joint) @ Matrix.Rotation(math.radians(angle), 4, axis) @ Matrix.Translation(-joint))
            previous = chain[index]
    thumb = [bones[name] for name in (f"{side} first metacarpal bone", f"Proximal phalanx of {low} thumb", f"Distal phalanx of {low} thumb") if name in bones]
    if len(thumb) == 3:
        wrist = _middle([thumb[0]])
        across = Vector((-1.0 if side == "Left" else 1.0, 0.0, 0.0))
        _move(thumb, Matrix.Translation(wrist) @ Matrix.Rotation(math.radians(38.0), 4, (_middle([thumb[1]]) - wrist).cross(forward + across)) @ Matrix.Translation(-wrist))


def fit(rig, detail=1.0, bulk=1.0, jaw=11.0, head=1.12):
    """The scan's bones laid onto the rig's rest pose; returns [(object, rig bone)]. bulk thickens the
    limbs; jaw is how far the mouth hangs open (degrees); head is the skull's size against the body's."""
    bones = load(detail)
    at = lambda name: rig.matrix_world @ rig.data.bones[name].head_local
    pick = lambda *patterns: [obj for name, obj in bones.items() if any(re.search(pattern, name) for pattern in patterns)]
    front, down = Vector((0.0, -1.0, 0.0)), Vector((0.0, 0.0, -1.0))
    bound = []

    def give(objects, bone):
        bound.extend((obj, bone) for obj in objects)
    # The scan's joints, before anything moves.
    joints = {}
    for side in ("Left", "Right"):
        low = side.lower()
        one = lambda name: [bones[f"{side} {name}"]]
        joints[side] = {
            "hip": _meet(one("hip bone"), one("femur")), "knee": _meet(one("femur"), one("tibia")), "ankle": _meet(one("tibia"), one("talus")),
            "shoulder": _meet(one("scapula"), one("humerus")), "elbow": _meet(one("humerus"), one("ulna") + one("radius")),
            "wrist": _meet(one("radius"), one("scaphoid") + one("lunate")),
            "knuckle": _meet(one("third metacarpal bone"), [bones[f"Proximal phalanx of {low} middle finger"]]),
            "ball": sum((_meet([bones[f"{side} {n} metatarsal bone"]], [bones[f"Proximal phalanx of {low} {toe}"]])
                         for n, toe in zip(ORDINALS[:3], TOES[:3])), Vector()) / 3.0,
        }
    neck_low = _meet([bones["Seventh cervical vertebra"]], [bones["First thoracic vertebra"]])
    neck_top = _meet([bones["Occipital bone"]], [bones["Atlas"]])
    left = "l" if joints["Left"]["hip"].x > 0.0 else "r"
    rig_side = {"Left": left, "Right": "r" if left == "l" else "l"}

    # The trunk: scaled so its hips and the foot of its neck sit at the rig's.
    hips = (joints["Left"]["hip"] + joints["Right"]["hip"]) * 0.5
    rig_hips = (at("thigh_l") + at("thigh_r")) * 0.5
    scale = (at("neck_01") - rig_hips).length / (neck_low - hips).length
    lean = (neck_low - hips).normalized().rotation_difference((at("neck_01") - rig_hips).normalized()).to_matrix().to_4x4()
    broad = 1.0 + (bulk - 1.0) * 0.35
    trunk = Matrix.Translation(rig_hips) @ lean @ Matrix.Diagonal((scale * broad, scale * broad, scale, 1.0)) @ Matrix.Translation(-hips)
    levels = {"pelvis": ("Sacrum", "Coccyx", "hip bone$", "(Fourth|Fifth|Third) lumbar"),
              "spine_01": ("(First|Second) lumbar", "(Eleventh|Twelfth) thoracic", " (eleventh|twelfth) rib"),
              "spine_02": ("(Eighth|Ninth|Tenth) thoracic", " (ninth|tenth) rib"),
              "spine_03": ("(First|Second|Third|Fourth|Fifth|Sixth|Seventh) thoracic", " (first|second|third|fourth|fifth|sixth|seventh|eighth) rib",
                           "costal cartilage", "sternum|Manubrium|Xiphoid")}
    for bone, patterns in levels.items():
        group = pick(*patterns)
        _move(group, trunk)
        give(group, bone)
    # The neck, and the skull a size larger than life, so it reads from the game's camera.
    neck = pick("cervical vertebra", "^Axis")
    _move(neck, _carry(neck_low, neck_top, front, at("neck_01"), at("Head") + Vector((0.0, 0.0, 0.015)), front, 1.1 * broad))
    give(neck, "neck_01")
    mandible = pick("Mandible", " lower .* tooth")
    hinge = Vector((0.0, max(p.y for p in _points([bones["Mandible"]])) - 0.012, max(p.z for p in _points([bones["Mandible"]])) - 0.01))
    _move(mandible, Matrix.Translation(hinge) @ Matrix.Rotation(math.radians(jaw), 4, 'X') @ Matrix.Translation(-hinge))
    skull = pick(*[f"^{name}$" for name in SKULL], *[f" {name}$" for name in SKULL_SIDES], "Atlas", " upper .* tooth") + mandible
    big = scale * head
    _move(skull, Matrix.Translation(at("Head") + Vector((0.0, 0.0, 0.015))) @ Matrix.Diagonal((big, big, big, 1.0)) @ Matrix.Translation(-neck_top))
    give(skull, "Head")

    for side in ("Left", "Right"):
        low, end = side.lower(), rig_side[side]
        j = joints[side]
        shoulder, elbow, wrist = at(f"upperarm_{end}"), at(f"lowerarm_{end}"), at(f"hand_{end}")
        out = Vector((math.copysign(1.0, shoulder.x), 0.0, 0.0))
        # The shoulder blade and collarbone go with the trunk, then out to the rig's shoulder.
        girdle = pick(f"^{side} (scapula|clavicle)$")
        _move(girdle, Matrix.Translation(shoulder - trunk @ j["shoulder"]) @ trunk)
        give(girdle, f"clavicle_{end}")
        humerus = pick(f"^{side} humerus$")
        _move(humerus, _carry(j["shoulder"], j["elbow"], front, shoulder, elbow, front, bulk ** 0.7))
        give(humerus, f"upperarm_{end}")
        # Turned halfway from the elbow's front to the palm facing down.
        forearm = pick(f"^{side} (radius|ulna)$")
        _move(forearm, _carry(j["elbow"], j["wrist"], front, elbow, wrist, (front + down * 1.4).normalized(), bulk ** 0.7))
        give(forearm, f"lowerarm_{end}")
        _curl(bones, side, None)
        hand = pick(f"^{side} ({'|'.join(CARPALS)})$", f"^{side} .* metacarpal bone$", f"phalanx of {low} (thumb|{'|'.join(FINGERS)})$")
        reach = (j["knuckle"] - j["wrist"]).length * scale * 1.12
        _move(hand, _carry(j["wrist"], j["knuckle"], front, wrist, wrist + out * reach, down, bulk ** 0.5))
        give(hand, f"hand_{end}")

        hip, knee, ankle, ball = at(f"thigh_{end}"), at(f"calf_{end}"), at(f"foot_{end}"), at(f"ball_{end}")
        femur = pick(f"^{side} femur$")
        _move(femur, _carry(j["hip"], j["knee"], front, trunk @ j["hip"], knee, front, bulk ** 0.7))
        give(femur, f"thigh_{end}")
        shin = pick(f"^{side} (tibia|fibula|patella)$")
        _move(shin, _carry(j["knee"], j["ankle"], front, knee, ankle, front, bulk ** 0.7))
        give(shin, f"calf_{end}")
        # The feet stay flat: scaled about the ankle, then set down on the ground.
        foot = pick(f"^{side} (talus|calcaneus|cuboid bone|.*cuneiform bone|.* metatarsal bone)$", f"^Navicular bone of {low} foot$")
        toes = pick(f"phalanx of {low} ({'|'.join(TOES)})$")
        grow = (ball - ankle).length / (j["ball"] - j["ankle"]).length
        wide = grow * bulk ** 0.5
        _move(foot + toes, Matrix.Translation(ankle) @ Matrix.Diagonal((wide, grow, grow, 1.0)) @ Matrix.Translation(-j["ankle"]))
        sole = min(p.z for p in _points(foot + toes))
        if sole < 0.0:
            _move(foot + toes, Matrix.Translation(Vector((0.0, 0.0, -sole))))
        give(foot, f"foot_{end}")
        give(toes, f"ball_{end}")
    return bound
