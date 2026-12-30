class_name FxShapes
extends RefCounted
## The real shapes the powers throw about, call up or tear out of the ground: rocks, slabs of earth, ice
## crystals, splinters of bone, the Piercing Arrow's bolt and Soul Chain's hook, modelled in Blender
## (art/blender/fx_kit.py), and the few made here in code: the strips lightning is drawn on, a chain's link, a
## coil and a flat strip.

const KIT := "res://models/fx/kit.gltf"
const SLABS: Array[StringName] = [&"slab_a", &"slab_b", &"slab_c"]
const ICE: Array[StringName] = [&"ice_a", &"ice_b", &"ice_c"]
## The bolt's mesh: pieces its trunk is made of, its branches and theirs.
const BOLT_STEPS := 44
const BRANCHES := 9
const BRANCH_STEPS := 12

static var _shapes: Dictionary[StringName, Mesh] = {}


## A shape of the kit by its name there, or &"lightning", &"link", &"strip" or &"coil".
static func shape(name: StringName) -> Mesh:
	if _shapes.is_empty():
		var kit := (load(KIT) as PackedScene).instantiate()
		for node: MeshInstance3D in kit.find_children("*", "MeshInstance3D", true, false):
			_shapes[StringName(node.name)] = node.mesh
		kit.free()
		_shapes[&"lightning"] = _lightning()
		_shapes[&"link"] = _link()
		_shapes[&"strip"] = _strip()
		_shapes[&"coil"] = _coil()
	return _shapes[name]


## A flat strip a meter wide and long, in lengths, so that it can follow the ground (on_ground.gdshaderinc).
static func _strip() -> QuadMesh:
	var strip := QuadMesh.new()
	strip.subdivide_depth = 31
	return strip


## The two ribbons coil.gdshader winds about the way of an arrow: x = how far along (0..1), y = across (-0.5..0.5), z =
## which of the two.
static func _coil() -> ArrayMesh:
	const STEPS := 128
	var vertices := PackedVector3Array()
	var uvs := PackedVector2Array()
	for strand in 2:
		for i in STEPS:
			for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
				var along := (i + corner.x) / STEPS
				vertices.append(Vector3(along, corner.y - 0.5, strand))
				uvs.append(Vector2(along, corner.y))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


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
