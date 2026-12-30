class_name HeroBow
extends BoneAttachment3D
## The bow Piercing Arrow calls into the hero's left hand to shoot once (models/hero/bow.gltf, built by
## art/blender/bow.py), dark lacquer under worn gold leaf. It follows the Bow clip: it takes shape out of light from
## the grip outward, bends as the right hand brings the string back with an arrow on it, stays bent as long as he
## holds it there, snaps straight when the arrow leaves, and burns away. The weapon in the right hand is put away
## meanwhile. Frees itself.

const MODEL := preload("res://models/hero/bow.gltf")
const SHADER := preload("res://shaders/fx/bow.gdshader")
const STRING_SHADER := preload("res://shaders/fx/bow_string.gdshader")
const CLIP := &"Bow"
const LIGHT := Color(1.0, 0.72, 0.3)
## What the model's parts are made of: (color, metallic, roughness, how much gold leaf lies over it).
const PARTS := {
	"wood": [Color(0.09, 0.03, 0.022), 0.0, 0.32, 0.62], "horn": [Color(0.5, 0.43, 0.32), 0.0, 0.4, 0.45], "leather": [Color(0.24, 0.03, 0.025), 0.0, 0.65, 0.0],
	"steel": [Color(1.0, 0.71, 0.29), 0.95, 0.25, 1.0], "feather": [Color(0.86, 0.8, 0.66), 0.0, 0.9, 0.3], "rune": [LIGHT, 0.0, 0.5, 0.0],
}
## The model's space is Blender's turned to stand up in Godot; the hand's bone is still Blender's.
const TO_BONE := Basis(Vector3(1.0, 0.0, 0.0), Vector3(0.0, 0.0, 1.0), Vector3(0.0, -1.0, 0.0))
## Seconds of the clip: the arrow is on the string from NOCKED on; the bow is gone by BURNT.
const FORM_TIME := 0.09
const NOCKED := 0.07
const BURN_FROM := 0.46
const BURNT := 0.66
## Where the string meets the limbs, at rest and drawn (up and back, m), and how far back it comes.
const NOCK_REST := Vector2(0.548, -0.160)
const NOCK_DRAWN := Vector2(0.553, -0.345)
const STRING_REST := -0.16
const FULL_DRAW := -0.62
const STRING_WIDTH := 0.006

var _animator: CharacterAnimator
var _bow: MeshInstance3D
var _arrow: Node3D
var _weapon: Node3D
var _materials: Array[ShaderMaterial] = []
var _arrow_materials: Array[ShaderMaterial] = []
var _strings: Array[MeshInstance3D] = []
var _string_material: ShaderMaterial
var _time := 0.0
var _released_at := -1.0
var _pull := 0.0


## The bow in the left hand of the hero's model (body), for one shot of its animator's Bow clip.
static func hold(body: Node3D, animator: CharacterAnimator) -> HeroBow:
	var bow := HeroBow.new()
	bow._animator = animator
	bow._weapon = body.find_child("Sword", true, false) as Node3D
	bow.bone_name = "hand_l"
	(body.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D).add_child(bow)
	return bow


## A small one that nobody holds, for the graphics card to get to know before the first shot (PowerFx.prepare()).
static func sample() -> Node3D:
	var model := MODEL.instantiate() as Node3D
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		_dress(part, Vector3.UP, 0.66)
	ModelTools.light_as_character(model, ModelTools.CHARACTER_LAYERS | ModelTools.HERO_LAYER)
	model.scale = Vector3.ONE * 0.1
	return model


## An arrow is on the string (or on its way there).
func is_drawn() -> bool:
	return _released_at < 0.0


## The arrow has left the string.
func release() -> void:
	if _released_at < 0.0:
		_released_at = _time
		_arrow.visible = false


func _ready() -> void:
	var model := MODEL.instantiate() as Node3D
	add_child(model)
	# The grip sits in this fist where the weapon's does in the other.
	var grip := _weapon.position if _weapon else Vector3(-0.025, 0.12, 0.0)
	model.transform = Transform3D(TO_BONE, Vector3(-grip.x, grip.y, grip.z))
	_bow = model.find_child("Bow", true, false) as MeshInstance3D
	_arrow = model.find_child("Arrow", true, false) as Node3D
	_materials = _dress(_bow, Vector3.UP, 0.66)
	_arrow_materials = _dress(_arrow as MeshInstance3D, Vector3.FORWARD, 0.93)
	_string_material = ShaderMaterial.new()
	_string_material.shader = STRING_SHADER
	_string_material.set_shader_parameter("color", LIGHT)
	for i in 2:
		var half := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(STRING_WIDTH, STRING_WIDTH, 1.0)
		half.mesh = box
		half.material_override = _string_material
		half.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_bow.add_child(half)
		_strings.append(half)
	ModelTools.light_as_character(model, ModelTools.CHARACTER_LAYERS | ModelTools.HERO_LAYER)
	if _weapon:
		_weapon.visible = false
	_pose()


func _exit_tree() -> void:
	if _weapon:
		_weapon.visible = true


func _process(delta: float) -> void:
	var at := _animator.time_in(CLIP)
	if at >= 0.0:
		_time = at
	else:
		# (A strike or a cast that cuts the shot short takes the bow away early.)
		_time = maxf(_time + delta, BURN_FROM)
		release()
	if _time >= BURNT:
		queue_free()
		return
	if _weapon and _time > BURN_FROM + 0.1:
		_weapon.visible = true
	_pose()


func _pose() -> void:
	var shown := smoothstep(0.0, FORM_TIME, _time)
	var gone := smoothstep(BURN_FROM, BURNT, _time)
	# How far back the string hand is, in the bow's own space (its back faces -Z).
	var hand := Vector3(0.0, 0.0, -STRING_REST)
	if _weapon and _released_at < 0.0 and _time > NOCKED:
		hand = _bow.global_transform.affine_inverse() * _weapon.global_position
	var back := clampf(hand.z, -STRING_REST, -FULL_DRAW * 1.15)
	if _released_at >= 0.0:
		# The string twangs about its rest.
		var since := _time - _released_at
		_pull = 0.16 * cos(since * 95.0) * exp(-since * 16.0)
		back = -STRING_REST + _pull * 0.25
		hand = Vector3(0.0, 0.0, back)
	else:
		_pull = clampf((back + STRING_REST) / (STRING_REST - FULL_DRAW), 0.0, 1.0)
	_bow.set("blend_shapes/Draw", clampf(_pull, -0.15, 1.0))
	for material in _materials:
		material.set_shader_parameter("shown", shown)
		material.set_shader_parameter("gone", gone)
		material.set_shader_parameter("heat", maxf(_pull, 0.0))
	for material in _arrow_materials:
		material.set_shader_parameter("shown", smoothstep(NOCKED, NOCKED + 0.07, _time))
		material.set_shader_parameter("heat", maxf(_pull, 0.0))
	_string_material.set_shader_parameter("strength", shown * (1.0 - gone) * (0.35 + 0.65 * maxf(_pull, 0.0)))
	var nock := NOCK_REST.lerp(NOCK_DRAWN, clampf(_pull, 0.0, 1.0))
	var middle := Vector3(clampf(hand.x, -0.06, 0.06), clampf(hand.y, -0.12, 0.12), back)
	for i in 2:
		_stretch(_strings[i], Vector3(0.0, nock.x * (1.0 if i == 0 else -1.0), -nock.y), middle)
	if _released_at < 0.0:
		_arrow.visible = _time > NOCKED
		# From the string over the hand that holds the bow.
		var ahead := (Vector3(0.0, 0.015, 0.0) - middle).normalized()
		_arrow.transform = Transform3D(Basis.looking_at(ahead, Vector3.UP), middle) if absf(ahead.y) < 0.95 else _arrow.transform


## Lays a unit-long box from a to b.
static func _stretch(box: MeshInstance3D, a: Vector3, b: Vector3) -> void:
	var way := b - a
	box.transform = Transform3D(Basis.looking_at(way.normalized(), Vector3.RIGHT) * Basis.from_scale(Vector3(1.0, 1.0, way.length())), (a + b) * 0.5)


static func _dress(mesh: MeshInstance3D, axis: Vector3, extent: float) -> Array[ShaderMaterial]:
	var materials: Array[ShaderMaterial] = []
	for surface in mesh.mesh.get_surface_count():
		var name := mesh.mesh.surface_get_material(surface).resource_name
		var look: Array = PARTS[name]
		var material := ShaderMaterial.new()
		material.shader = SHADER
		material.set_shader_parameter("noise", PowerFx.noise_texture())
		material.set_shader_parameter("albedo", look[0])
		material.set_shader_parameter("metallic", look[1])
		material.set_shader_parameter("roughness", look[2])
		material.set_shader_parameter("gilded", look[3])
		material.set_shader_parameter("rune", 1.0 if name == "rune" else 0.0)
		material.set_shader_parameter("light_color", LIGHT)
		material.set_shader_parameter("axis", axis)
		material.set_shader_parameter("extent", extent)
		mesh.set_surface_override_material(surface, material)
		materials.append(material)
	return materials
