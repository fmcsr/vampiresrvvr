class_name ModelTools
extends RefCounted
## Helpers for the characters' models.

## The render layer characters are drawn on, theirs alone. A run's rim light (CharacterRim in main.tscn)
## shines on nothing else, so they stand out from the dark ground; the light a boss or an elite carries
## leaves it out (CorruptedLook).
const CHARACTER_LAYERS := 0b10
## The hero is on this one too: a small light of his own (HeroLight in player.tscn) keeps his dark clothes from
## drowning in the night.
const HERO_LAYER := 0b100
## Which parts of a model (by the mesh's name) are cloth, and which are wood and metal; the rest is bone.
## A merged mesh keeps it in its vertices' color (red: BONE, CLOTH or GEAR), for the way each burns.
const CLOTH_PARTS: Array[String] = ["Mantle", "Skirt", "Hood"]
const GEAR_PARTS: Array[String] = ["Blades", "Shield", "Hat", "Pauldrons"]
const BONE := 0.0
const CLOTH := 0.5
const GEAR := 1.0


## Puts every mesh of a character on the characters' render layer, or on more.
static func light_as_character(model: Node, layers := CHARACTER_LAYERS) -> void:
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		mesh.layers = layers


## Fur is cut out of its texture: this lets the multisampling smooth the cuts, which would crawl otherwise.
static func soften_cutouts(material: Material) -> void:
	var cut := material as BaseMaterial3D
	if cut and cut.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR:
		cut.alpha_antialiasing_mode = BaseMaterial3D.ALPHA_ANTIALIASING_ALPHA_TO_COVERAGE
		cut.alpha_antialiasing_edge = 0.3


## Merges skinned mesh parts that share one skeleton and skin into a single mesh with one surface per
## material, so a character is drawn with one or two draw calls instead of one per part. Bone indices
## stay valid because every part uses the same skin. The mesh is drawn whole at any distance: a horde's
## models are made light enough for that (art/blender/skeleton.py), and lighter versions made here
## would drop whole bones, which are thinner than the detail those leave out.
## Each vertex's color says what it's made of (red, see CLOTH_PARTS) and holds a random number for each
## of its bones (green), so a body can come apart piece by piece. stiff binds a part whole to one bone
## (part's name: bone's name), for a body that falls into pieces: cloth hung between two of them
## would stretch.
static func merge_skinned_parts(parts: Array[MeshInstance3D], stiff: Dictionary = {}) -> ArrayMesh:
	# material -> merged surface arrays
	var groups: Dictionary = {}
	var bones_per_vertex := 4
	for part in parts:
		for surface in part.mesh.get_surface_count():
			var material: Material = part.get_active_material(surface)
			var arrays := part.mesh.surface_get_arrays(surface)
			var vertex_count := (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
			bones_per_vertex = (arrays[Mesh.ARRAY_BONES] as PackedInt32Array).size() / maxi(vertex_count, 1)
			if not groups.has(material):
				groups[material] = _empty_arrays()
			if stiff.has(String(part.name)):
				_stiffen(arrays, find_bind(part.skin, stiff[String(part.name)]), bones_per_vertex)
			_color_by_bone(arrays, _stuff_of(part.name), bones_per_vertex)
			_append(groups[material], arrays)
	var flags := Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS if bones_per_vertex == 8 else 0
	var mesh := ArrayMesh.new()
	for material: Material in groups:
		var arrays: Array = groups[material]
		if (arrays[Mesh.ARRAY_TANGENT] as PackedFloat32Array).size() != (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() * 4:
			arrays[Mesh.ARRAY_TANGENT] = null
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, flags)
		mesh.surface_set_material(mesh.get_surface_count() - 1, material)
	return mesh


## Which of the skin's binds moves with the bone of that name (-1: none).
static func find_bind(skin: Skin, bone: String) -> int:
	for i in skin.get_bind_count():
		if String(skin.get_bind_name(i)) == bone:
			return i
	return -1


static func _stuff_of(part: String) -> float:
	return CLOTH if part in CLOTH_PARTS else GEAR if part in GEAR_PARTS else BONE


## Binds every vertex whole to one bone (its bind in the skin).
static func _stiffen(arrays: Array, bind: int, bones_per_vertex: int) -> void:
	if bind < 0:
		return
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	bones.fill(0)
	weights.fill(0.0)
	for i in range(0, bones.size(), bones_per_vertex):
		bones[i] = bind
		weights[i] = 1.0
	arrays[Mesh.ARRAY_BONES] = bones
	arrays[Mesh.ARRAY_WEIGHTS] = weights


## Colors the vertices with what they're made of and a number of their bone's own.
static func _color_by_bone(arrays: Array, stuff: float, bones_per_vertex: int) -> void:
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var count := (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	var colors := PackedColorArray()
	colors.resize(count)
	for i in count:
		colors[i] = Color(stuff, fposmod(bones[i * bones_per_vertex] * 0.618034, 1.0), 0.0)
	arrays[Mesh.ARRAY_COLOR] = colors


static func _empty_arrays() -> Array:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array()
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array()
	arrays[Mesh.ARRAY_TANGENT] = PackedFloat32Array()
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array()
	arrays[Mesh.ARRAY_COLOR] = PackedColorArray()
	arrays[Mesh.ARRAY_BONES] = PackedInt32Array()
	arrays[Mesh.ARRAY_WEIGHTS] = PackedFloat32Array()
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array()
	return arrays


## Packed arrays are copied when read out of an Array, so each one is extended and stored back.
static func _append(target: Array, source: Array) -> void:
	var vertices: PackedVector3Array = target[Mesh.ARRAY_VERTEX]
	var offset := vertices.size()
	var added: PackedVector3Array = source[Mesh.ARRAY_VERTEX]
	vertices.append_array(added)
	target[Mesh.ARRAY_VERTEX] = vertices
	var normals: PackedVector3Array = target[Mesh.ARRAY_NORMAL]
	normals.append_array(source[Mesh.ARRAY_NORMAL])
	target[Mesh.ARRAY_NORMAL] = normals
	if source[Mesh.ARRAY_TANGENT] != null:
		var tangents: PackedFloat32Array = target[Mesh.ARRAY_TANGENT]
		tangents.append_array(source[Mesh.ARRAY_TANGENT])
		target[Mesh.ARRAY_TANGENT] = tangents
	var uvs: PackedVector2Array = target[Mesh.ARRAY_TEX_UV]
	if source[Mesh.ARRAY_TEX_UV] == null:
		# A part without UVs (glowing eyes have no texture): zeros keep the arrays in step.
		var blank := PackedVector2Array()
		blank.resize(added.size())
		uvs.append_array(blank)
	else:
		uvs.append_array(source[Mesh.ARRAY_TEX_UV])
	target[Mesh.ARRAY_TEX_UV] = uvs
	var colors: PackedColorArray = target[Mesh.ARRAY_COLOR]
	colors.append_array(source[Mesh.ARRAY_COLOR])
	target[Mesh.ARRAY_COLOR] = colors
	var bones: PackedInt32Array = target[Mesh.ARRAY_BONES]
	bones.append_array(source[Mesh.ARRAY_BONES])
	target[Mesh.ARRAY_BONES] = bones
	var weights: PackedFloat32Array = target[Mesh.ARRAY_WEIGHTS]
	weights.append_array(source[Mesh.ARRAY_WEIGHTS])
	target[Mesh.ARRAY_WEIGHTS] = weights
	var source_indices: PackedInt32Array = source[Mesh.ARRAY_INDEX]
	var indices: PackedInt32Array = target[Mesh.ARRAY_INDEX]
	if source_indices.is_empty():
		for i in added.size():
			indices.append(offset + i)
	else:
		for index in source_indices:
			indices.append(offset + index)
	target[Mesh.ARRAY_INDEX] = indices
