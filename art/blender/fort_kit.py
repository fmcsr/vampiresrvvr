"""The fortress's walls and towers: pieces of Poly Haven's Modular Fort 01 (Rico Cilliers, CC0), taken
apart so the map can place each one. Every piece is set on the ground, centered, its outer face toward
+X and running along Y, and exported to models/fort/<piece>.gltf; all of them share the kit's textures in
models/polyhaven/modular_fort_01/textures.

blender --background --factory-startup --python art/blender/fort_kit.py
"""
import os
import sys

import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from stamp import stamp  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
KIT = os.path.join(ROOT, "models", "polyhaven", "modular_fort_01", "modular_fort_01_2k.gltf")
OUT = os.path.join(ROOT, "models", "fort", "%s.gltf")
PIECES = {"wall": "wall_thin_straight_04", "wall_plain": "wall_thin_straight_03", "wall_thick": "wall_thick_straight_02", "post": "wall_thick_end_01",
          "tower": "tower_round", "stairs": "wall_stairs_straight_01", "gate": "wall_thin_gate_01"}


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=KIT)
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    for name, source in PIECES.items():
        obj = bpy.data.objects["modular_fort_01_" + source]
        copy = bpy.data.objects.new(name, obj.data.copy())
        copy.data.name = name
        bpy.context.scene.collection.objects.link(copy)
        points = [obj.matrix_world @ v.co for v in obj.data.vertices]
        low = Vector([min(p[k] for p in points) for k in range(3)])
        high = Vector([max(p[k] for p in points) for k in range(3)])
        middle = Vector(((low.x + high.x) * 0.5, (low.y + high.y) * 0.5, low.z))
        for vertex, point in zip(copy.data.vertices, points):
            vertex.co = point - middle
        bpy.ops.object.select_all(action='DESELECT')
        copy.select_set(True)
        bpy.context.view_layer.objects.active = copy
        bpy.ops.export_scene.gltf(filepath=OUT % name, export_format='GLTF_SEPARATE', use_selection=True, export_yup=True, export_keep_originals=True)
        stamp(OUT % name)
        size = high - low
        print("FORT %-11s %.2f x %.2f x %.2f m" % (name, size.x, size.y, size.z))


main()
