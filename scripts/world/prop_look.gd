class_name PropLook
extends RefCounted
## Dresses the props built by art/blender/props.py (the chest, the urns, the potion) and the charms
## built by art/blender/items.py: each part's material only names what it is made of, and gets the
## game's material of that name: the fortress's scanned wood and iron (triplanar in the prop's own
## space, so the texture stays put on a lid that swings), fired clay, gold, leather, bone, stone and
## glowing stones. Weapons and armor come with textures of their own and keep them.

const MATERIALS := {
	"wood": preload("res://materials/props/wood.tres"),
	"planks": preload("res://materials/camp/planks.tres"),
	"iron": preload("res://materials/props/iron.tres"),
	"clay": preload("res://materials/props/clay.tres"),
	"clay_dark": preload("res://materials/props/clay_dark.tres"),
	"gold": preload("res://materials/props/gold.tres"),
	"glass": preload("res://materials/props/glass.tres"),
	"glass_red": preload("res://materials/props/glass_red.tres"),
	"leather": preload("res://materials/props/leather.tres"),
	"leather_dark": preload("res://materials/props/leather_dark.tres"),
	"bone": preload("res://materials/props/bone.tres"),
	"stone": preload("res://materials/props/stone.tres"),
	"gem_red": preload("res://materials/props/glass_red.tres"),
	"gem_blue": preload("res://materials/props/gem_blue.tres"),
	"rune_stone": preload("res://materials/props/rune_stone.tres"),
	"rune_might": preload("res://materials/props/rune_might.tres"),
	"rune_fire": preload("res://materials/props/rune_fire.tres"),
	"rune_storm": preload("res://materials/props/rune_storm.tres"),
	"rune_shadow": preload("res://materials/props/rune_shadow.tres"),
}
const ITEM_MODEL := "res://models/items/%s.gltf"

## Scanned wooden props (barrels, buckets) are fresher than anything in the fortress should be, and the
## crates are of red, varnished wood: their tint also takes the red out.
const WORN_WOOD := Color(0.55, 0.47, 0.4)
const WORN_RED_WOOD := Color(0.5, 0.56, 0.52)

## Tinted copies of materials: material -> color -> copy.
static var _tinted: Dictionary[Material, Dictionary] = {}
## Item models already dressed, by base, and the pairs among them as they lie on the ground.
static var _item_meshes: Dictionary[String, Mesh] = {}
static var _pairs: Dictionary[String, Mesh] = {}
## How a pair lies crossed: turned each way (radians) round a place so far up the weapon (m), one on the other.
const CROSSED := 0.6
const CROSSED_AT := 0.15
const CROSSED_APART := 0.012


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


## Multiplies the color of every surface under node by a tint (one copy of each material per tint).
static func tint(node: Node, color: Color) -> void:
	for mesh: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		for surface in mesh.mesh.get_surface_count():
			var source := mesh.mesh.surface_get_material(surface) as BaseMaterial3D
			var copies: Dictionary = _tinted.get_or_add(source, {})
			if not copies.has(color):
				var copy := source.duplicate() as BaseMaterial3D
				copy.albedo_color *= color
				copies[color] = copy
			mesh.set_surface_override_material(surface, copies[color])


## The tint that wears out a scanned wooden prop.
static func wood_tint(model: String) -> Color:
	return WORN_RED_WOOD if model.begins_with("wooden_crate") else WORN_WOOD


## The mesh of a prop or item model, a copy wearing the game's materials.
static func dressed_mesh(model: PackedScene) -> Mesh:
	var scene := model.instantiate()
	var source := (scene.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
	var mesh := source.duplicate() as Mesh
	for surface in mesh.get_surface_count():
		var material := source.surface_get_material(surface)
		ModelTools.soften_cutouts(material)
		mesh.surface_set_material(surface, MATERIALS.get(material.resource_name if material else "", material))
	scene.free()
	return mesh


## The model of an item base (ItemGenerator.BASES) wearing the game's materials, dressed once and
## shared.
static func item_mesh(base: String) -> Mesh:
	if not _item_meshes.has(base):
		_item_meshes[base] = dressed_mesh(load(ITEM_MODEL % base.to_lower()))
	return _item_meshes[base]


## The same as it lies on the ground: weapons that come in pairs both, crossed.
static func ground_mesh(base: String) -> Mesh:
	if not WeaponLibrary.is_pair(base):
		return item_mesh(base)
	if not _pairs.has(base):
		var one := item_mesh(base)
		var pair := ArrayMesh.new()
		for surface in one.get_surface_count():
			var both := SurfaceTool.new()
			for side: float in [-1.0, 1.0]:
				var turn := Transform3D(Basis(Vector3.BACK, side * CROSSED), Vector3.BACK * side * CROSSED_APART)
				both.append_from(one, surface, turn.translated_local(Vector3.DOWN * CROSSED_AT))
			both.commit(pair)
			pair.surface_set_material(surface, one.surface_get_material(surface))
		_pairs[base] = pair
	return _pairs[base]
