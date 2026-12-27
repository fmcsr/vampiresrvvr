"""Lighter copies of the Poly Haven scans the Ash Fortress scatters (CC0, in models/polyhaven/): each
rock and the dead tree trunk is decimated to a few thousand triangles (its normal map keeps the scanned
detail), set on its lowest point at the origin and scaled so its widest side is 1 m (the game scales
each copy), then exported next to the original with the same texture files. The keep's door is lightened
the same way, and the gothic statue is broken at the waist in two pieces, the moss bleached out of its
stone. Scans that aren't in models/polyhaven/ yet are taken from art/sources/polyhaven/ (downloads, not in
the repository), and only their textures stay beside the lighter copy.

blender --background --factory-startup --python art/blender/scan_props.py [-- name ...]
"""
import math
import os
import shutil
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Euler, Matrix, Vector, noise

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from stamp import stamp  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
FOLDER = os.path.join(ROOT, "models", "polyhaven")
SOURCES = os.path.join(ROOT, "art", "sources", "polyhaven")
# Scan, triangles to keep, whether to scale it to 1 m (rocks) or keep its size (the trunk), and the
# copy's name (the pebble is rock_09 with far fewer triangles, for the hundreds of small stones).
SCANS = [("rock_07", 1800, True, "rock_07_scatter"), ("rock_09", 1500, True, "rock_09_scatter"),
         ("boulder_01", 2600, True, "boulder_01_scatter"), ("dead_tree_trunk", 4000, False, "dead_tree_trunk_scatter"),
         ("rock_09", 140, True, "rock_09_pebble"), ("large_castle_door", 7000, False, "large_castle_door_light")]
# The statue: how high it breaks (m), and the triangles each half keeps.
BREAK_AT = 0.83
STATUE = {"base": 9000, "top": 9000}


def clear():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def fetch(name):
    """Brings a scan over from the downloads if the game doesn't keep the original; True if it did."""
    if os.path.exists(os.path.join(FOLDER, name, f"{name}_1k.gltf")):
        return False
    shutil.copytree(os.path.join(SOURCES, name), os.path.join(FOLDER, name), dirs_exist_ok=True)
    return True


def leave_textures(name):
    for file in (f"{name}_1k.gltf", f"{name}.bin"):
        os.remove(os.path.join(FOLDER, name, file))


def load(name):
    """The scan as one mesh, its transforms baked in and its seams welded."""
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
    return obj


def reduce(obj, triangles):
    # Collapsing can stop early, so it takes a few passes.
    for attempt in range(4):
        now = sum(len(polygon.vertices) - 2 for polygon in obj.data.polygons)
        if now <= triangles * 1.15:
            break
        modifier = obj.modifiers.new("decimate", 'DECIMATE')
        modifier.ratio = triangles / now
        modifier.use_collapse_triangulate = True
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.modifier_apply(modifier=modifier.name)


def save(obj, name, copy):
    for empty in [o for o in bpy.context.scene.objects if o.type != 'MESH']:
        bpy.data.objects.remove(empty)
    obj.name = obj.data.name = copy
    path = os.path.join(FOLDER, name, f"{copy}.gltf")
    bpy.ops.export_scene.gltf(filepath=path, export_format='GLTF_SEPARATE', export_keep_originals=True,
                              use_selection=False, export_apply=True, export_vertex_color='ACTIVE')
    stamp(path)
    print(f"SCAN {copy}: {sum(len(polygon.vertices) - 2 for polygon in obj.data.polygons)} triangles, {path}")


def lighten(name, triangles, unit, copy):
    obj = load(name)
    reduce(obj, triangles)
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
    save(obj, name, copy)


def bleach(path):
    """Takes the moss's green out of the statue's stone and leaves it a warm, sooty grey."""
    image = bpy.data.images.load(path)
    pixels = np.empty(len(image.pixels), dtype=np.float32)
    image.pixels.foreach_get(pixels)
    pixels = pixels.reshape(-1, 4)
    light = pixels[:, :3] @ np.array((0.3, 0.55, 0.15), dtype=np.float32)
    # Its folds are painted nearly black and white; seen from high above that only flickers.
    light = light * 0.5 + 0.5 * light.mean()
    pixels[:, :3] = pixels[:, :3] * 0.08 + 0.92 * light[:, None] * np.array((1.05, 1.0, 0.93), dtype=np.float32)
    image.pixels.foreach_set(pixels.ravel())
    image.filepath_raw, image.file_format = path, 'JPEG'
    image.save(quality=92)


def broken_half(part, triangles):
    """Half of the statue, a rough face where it broke: that is the ruins' "stone" (GameMap.KIT_SURFACES),
    as the scan's own texture has nothing to show inside."""
    obj = load("gothic_statue")
    obj.data.materials.append(bpy.data.materials.new("stone"))

    def uneven(at):
        return 0.12 * at.x + 0.06 * noise.noise(Vector((at.x * 5.0, at.y * 5.0, 4.0))) + 0.02 * noise.cell(Vector((at.x * 8.0, at.y * 8.0, 1.0)))

    # Bent so that the break lies level, cut there, and bent back.
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    uv = bm.loops.layers.uv.active
    for vertex in bm.verts:
        vertex.co.z -= uneven(vertex.co)
    cut = bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=(0.0, 0.0, BREAK_AT), plane_no=(0.0, 0.0, 1.0),
                                 clear_outer=part == "base", clear_inner=part == "top")
    rim = [e for e in cut["geom_cut"] if isinstance(e, bmesh.types.BMEdge)]
    skin = set(bm.faces)
    up = 1.0 if part == "base" else -1.0
    bmesh.ops.triangle_fill(bm, use_beauty=True, use_dissolve=False, edges=rim, normal=(0.0, 0.0, up))
    inside = [f for f in bm.faces if f not in skin]
    print("BROKEN", part, len(rim), "rim edges,", len(inside), "faces fill it")
    edges = {e for f in inside for e in f.edges} - set(rim)
    bmesh.ops.subdivide_edges(bm, edges=[e for e in edges if e.calc_length() > 0.06], cuts=4, use_grid_fill=True)
    inside = [f for f in bm.faces if f not in skin]
    on_rim = {v for e in rim if e.is_valid for v in e.verts}
    for vertex in {v for f in inside for v in f.verts} - on_rim:
        vertex.co.z += 0.05 * noise.noise(vertex.co * 9.0) - 0.02 * up
    for vertex in bm.verts:
        vertex.co.z += uneven(vertex.co)
    for face in bm.faces:
        face.smooth = True
    for face in inside:
        face.smooth = False
        if face.normal.z * up < 0.0:
            face.normal_flip()
        for loop in face.loops:
            loop[uv].uv = (loop.vert.co.x * 2.6, loop.vert.co.y * 2.6)
        face.material_index = 1
    for edge in rim:
        if edge.is_valid:
            edge.smooth = False
    bm.to_mesh(obj.data)
    bm.free()
    colors = np.ones((len(obj.data.loops), 4), dtype=np.float32)
    for polygon in obj.data.polygons:
        if polygon.material_index:
            colors[polygon.loop_start:polygon.loop_start + polygon.loop_total, :3] = (0.5, 0.47, 0.44)
    obj.data.color_attributes.new("Color", 'FLOAT_COLOR', 'CORNER').data.foreach_set("color", colors.ravel())
    reduce(obj, triangles)
    if part == "top":
        # On its back, the head toward +Y, rolled a little to one side and sunk in the mud.
        middle = Vector((0.0, 0.0, BREAK_AT))
        turn = Euler((-math.pi * 0.5 - 0.07, 0.0, 0.0)).to_matrix() @ Matrix.Rotation(0.16, 3, 'Z')
        for vertex in obj.data.vertices:
            vertex.co = turn @ (vertex.co - middle)
        heights = sorted(vertex.co.z for vertex in obj.data.vertices)
        low = heights[len(heights) // 25]
        for vertex in obj.data.vertices:
            vertex.co.z -= low
    save(obj, "gothic_statue", "statue_" + part)


def main():
    wanted = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    for name, triangles, unit, copy in SCANS:
        if not wanted or name in wanted:
            fetched = fetch(name)
            lighten(name, triangles, unit, copy)
            if fetched:
                leave_textures(name)
    if not wanted or "gothic_statue" in wanted:
        if fetch("gothic_statue"):
            bleach(os.path.join(FOLDER, "gothic_statue", "textures", "gothic_statue_diff_1k.jpg"))
        for part, triangles in STATUE.items():
            broken_half(part, triangles)
        leave_textures("gothic_statue")


if __name__ == "__main__":
    main()
