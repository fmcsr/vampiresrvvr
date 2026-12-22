class_name PropLook
extends RefCounted
## Dresses the props built by art/blender/props.py (the chest, the urns, the potion) and the items
## built by art/blender/items.py: each part's material only names what it is made of, and gets the
## game's material of that name: the fortress's scanned wood and iron (triplanar in the prop's own
## space, so the texture stays put on a lid that swings), steel, mail, fired clay, gold, leather,
## wool, bone, stone and glowing stones.

const MATERIALS := {
	"wood": preload("res://materials/props/wood.tres"),
	"iron": preload("res://materials/props/iron.tres"),
	"clay": preload("res://materials/props/clay.tres"),
	"clay_dark": preload("res://materials/props/clay_dark.tres"),
	"gold": preload("res://materials/props/gold.tres"),
	"glass_red": preload("res://materials/props/glass_red.tres"),
	"leather": preload("res://materials/props/leather.tres"),
	"leather_dark": preload("res://materials/props/leather_dark.tres"),
	"steel": preload("res://materials/props/steel.tres"),
	"mail": preload("res://materials/props/mail.tres"),
	"cloth_red": preload("res://materials/props/cloth_red.tres"),
	"cloth_gray": preload("res://materials/props/cloth_gray.tres"),
	"cloth_brown": preload("res://materials/props/cloth_brown.tres"),
	"bone": preload("res://materials/props/bone.tres"),
	"stone": preload("res://materials/props/stone.tres"),
	"gem_red": preload("res://materials/props/glass_red.tres"),
	"gem_blue": preload("res://materials/props/gem_blue.tres"),
}
const ITEM_MODEL := "res://models/items/%s.gltf"

## Item models already dressed, by base.
static var _item_meshes: Dictionary[String, Mesh] = {}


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


## The mesh of a prop or item model, a copy wearing the game's materials.
static func dressed_mesh(model: PackedScene) -> Mesh:
	var scene := model.instantiate()
	var source := (scene.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
	var mesh := source.duplicate() as Mesh
	for surface in mesh.get_surface_count():
		var material := source.surface_get_material(surface)
		mesh.surface_set_material(surface, MATERIALS.get(material.resource_name if material else "", material))
	scene.free()
	return mesh


## The model of an item base (ItemGenerator.BASES) wearing the game's materials, dressed once and
## shared: on the ground, in the hero's hand.
static func item_mesh(base: String) -> Mesh:
	if not _item_meshes.has(base):
		_item_meshes[base] = dressed_mesh(load(ITEM_MODEL % base.to_lower()))
	return _item_meshes[base]
