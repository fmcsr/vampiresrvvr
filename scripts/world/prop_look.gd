class_name PropLook
extends RefCounted
## Dresses the props built by art/blender/props.py (the chest, the urns, the potion, the helm): each
## part's material only names what it is made of, and gets the game's material of that name, the
## fortress's scanned wood and iron (triplanar in the prop's own space, so the texture stays put on a
## lid that swings), fired clay, gold, leather and glowing red glass.

const MATERIALS := {
	"wood": preload("res://materials/props/wood.tres"),
	"iron": preload("res://materials/props/iron.tres"),
	"clay": preload("res://materials/props/clay.tres"),
	"clay_dark": preload("res://materials/props/clay_dark.tres"),
	"gold": preload("res://materials/props/gold.tres"),
	"glass_red": preload("res://materials/props/glass_red.tres"),
	"leather": preload("res://materials/props/leather.tres"),
}


## Swaps the materials of every mesh under node for the game's; returns the meshes.
static func dress(node: Node, shadows := true) -> Array[MeshInstance3D]:
	var meshes: Array[MeshInstance3D] = []
	for mesh: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		for surface in mesh.mesh.get_surface_count():
			var source := mesh.mesh.surface_get_material(surface)
			var name := source.resource_name if source else ""
			if MATERIALS.has(name):
				mesh.set_surface_override_material(surface, MATERIALS[name])
		mesh.cast_shadow = (GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows
				else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
		meshes.append(mesh)
	return meshes
