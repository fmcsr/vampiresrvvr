"""Lighter copies of the Poly Haven scans the Ash Fortress scatters (CC0, in models/polyhaven/): each
rock and the dead tree trunk is decimated to a few thousand triangles (its normal map keeps the scanned
detail), set on its lowest point at the origin and scaled so its widest side is 1 m (the game scales
each copy), then exported next to the original with the same texture files.

blender --background --factory-startup --python art/blender/scan_props.py
"""
import os

import bpy
from mathutils import Vector

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
FOLDER = os.path.join(ROOT, "models", "polyhaven")
# Scan, triangles to keep, whether to scale it to 1 m (rocks) or keep its size (the trunk), and the
# copy's name (the pebble is rock_09 with far fewer triangles, for the hundreds of small stones).
SCANS = [("rock_07", 1800, True, "rock_07_scatter"), ("rock_09", 1500, True, "rock_09_scatter"),
         ("boulder_01", 2600, True, "boulder_01_scatter"), ("dead_tree_trunk", 4000, False, "dead_tree_trunk_scatter"),
         ("rock_09", 140, True, "rock_09_pebble")]


def clear():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def lighten(name, triangles, unit, copy):
    clear()
    bpy.ops.import_scene.gltf(filepath=os.path.join(FOLDER, name, f"{name}_1k.gltf"))
    meshes = [obj for obj in bpy.context.scene.objects if obj.type == 'MESH']
    bpy.ops.object.select_all(action='DESELECT')
    for obj in meshes:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    if len(meshes) > 1:
        bpy.ops.object.join()
    obj = bpy.context.view_layer.objects.active
    # Bake the import's transforms into the mesh.
    obj.parent = None
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    # The import splits vertices along seams; join them again (UVs live on the corners, so they stay)
    # or collapsing can't cross the seams.
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.mesh.remove_doubles(threshold=0.0005)
    bpy.ops.object.mode_set(mode='OBJECT')
    faces = sum(len(polygon.vertices) - 2 for polygon in obj.data.polygons)
    # Collapsing can stop early, so it takes a few passes.
    for attempt in range(4):
        now = sum(len(polygon.vertices) - 2 for polygon in obj.data.polygons)
        if now <= triangles * 1.15:
            break
        modifier = obj.modifiers.new("decimate", 'DECIMATE')
        modifier.ratio = triangles / now
        modifier.use_collapse_triangulate = True
        bpy.ops.object.modifier_apply(modifier=modifier.name)
    # Lowest point at the origin, centered over it.
    points = [obj.matrix_world @ v.co for v in obj.data.vertices]
    low = min(p.z for p in points)
    middle = Vector(((max(p.x for p in points) + min(p.x for p in points)) * 0.5,
                     (max(p.y for p in points) + min(p.y for p in points)) * 0.5, low))
    for vertex in obj.data.vertices:
        vertex.co -= middle
    if unit:
        width = max(max(p.x for p in points) - min(p.x for p in points), max(p.y for p in points) - min(p.y for p in points))
        for vertex in obj.data.vertices:
            vertex.co /= width
    obj.location = (0.0, 0.0, 0.0)
    for empty in [o for o in bpy.context.scene.objects if o.type != 'MESH']:
        bpy.data.objects.remove(empty)
    obj.name = name
    obj.data.name = name
    left = sum(len(polygon.vertices) - 2 for polygon in obj.data.polygons)
    path = os.path.join(FOLDER, name, f"{copy}.gltf")
    bpy.ops.export_scene.gltf(filepath=path, export_format='GLTF_SEPARATE', export_keep_originals=True,
                              use_selection=False, export_apply=True)
    print(f"SCAN {name}: {faces} -> {left} triangles, {path}")


def main():
    for name, triangles, unit, copy in SCANS:
        lighten(name, triangles, unit, copy)


if __name__ == "__main__":
    main()
