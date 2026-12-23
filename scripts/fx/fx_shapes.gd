class_name FxShapes
extends RefCounted
## The real shapes the powers throw about, call up or tear out of the ground: rocks, slabs of earth, ice
## crystals, splinters and ribs of bone, a skull, Sword Rain's sword, the Piercing Arrow's bolt, Soul Chain's
## hook and the Whirlwind's blade and hilt, modelled in Blender (art/blender/fx_kit.py; the bones are BodyParts3D scans, CC BY 4.0), and
## the few made here in code: the strips lightning is drawn on, a chain's link, and a flat strip.

const KIT := "res://models/fx/kit.gltf"
const SLABS: Array[StringName] = [&"slab_a", &"slab_b", &"slab_c"]
const ICE: Array[StringName] = [&"ice_a", &"ice_b", &"ice_c"]
const RIBS: Array[StringName] = [&"rib_a", &"rib_b", &"rib_c"]
## Where the skull's jaw hangs from (from the skull's middle, the skull 1 m tall).
const JAW_HINGE := Vector3(0.0, -0.115, 0.029)
## The bolt's mesh: pieces its trunk is made of, its branches and theirs.
const BOLT_STEPS := 44
const BRANCHES := 9
const BRANCH_STEPS := 12

static var _shapes: Dictionary[StringName, Mesh] = {}


## A shape of the kit by its name there, or &"lightning", &"link" or &"strip".
static func shape(name: StringName) -> Mesh:
	if _shapes.is_empty():
		var kit := (load(KIT) as PackedScene).instantiate()
		for node: MeshInstance3D in kit.find_children("*", "MeshInstance3D", true, false):
			_shapes[StringName(node.name)] = node.mesh
		kit.free()
		_shapes[&"lightning"] = _lightning()
		_shapes[&"link"] = _link()
		_shapes[&"strip"] = QuadMesh.new()
	return _shapes[name]


## The strips lightning.gdshader bends into a bolt: UV = (across, along its own branch), UV2 = (which
## branch, 0 the trunk; where on the trunk it forks off).
static func _lightning() -> ArrayMesh:
	var vertices := PackedVector3Array()
	var uvs := PackedVector2Array()
	var forks := PackedVector2Array()
	for branch in BRANCHES + 1:
		var steps := BOLT_STEPS if branch == 0 else BRANCH_STEPS
		var fork := 0.0 if branch == 0 else lerpf(0.12, 0.9, (branch - 0.5) / BRANCHES)
		for i in steps:
			for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
				vertices.append(Vector3.ZERO)
				uvs.append(Vector2(corner.x, (i + corner.y) / steps))
				forks.append(Vector2(branch, fork))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = forks
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## One link of a chain, a ring 1 m long that chain.gdshader stands up and stretches.
static func _link() -> TorusMesh:
	var ring := TorusMesh.new()
	ring.inner_radius = 0.33
	ring.outer_radius = 0.62
	ring.rings = 10
	ring.ring_segments = 6
	return ring
