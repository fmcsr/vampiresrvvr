class_name CorruptedLook
extends RefCounted
## The look bosses and elites share, gone bad: the model tinted, its eyes (the model's GlowEyes)
## glowing, and a light in an aura color that it carries in front of it, on the camera's side, coloring
## the ground around it. The body itself doesn't glow: that would paint its armor, cloth and bones in
## one flat color.

## How brightly the eyes glow in their color (above 1, so they bloom).
const EYE_GLOW := 4.0
## The light hangs this far from its feet at size 1.
const LIGHT_OFFSET := Vector3(0.0, 1.3, 0.9)

## Tinted copies of the models' materials, shared by every boss or elite that looks the same and
## kept for the whole session. Besides not copying them again for each one, this keeps them alive
## until after the bodies wearing them are gone: a material freed before its body prints an error.
static var _tinted: Dictionary[String, Material] = {}


## Dresses the model's own parts (each shadowed, skinned ones culled by bounds) and returns them.
static func dress(model: Node3D, tint: Color, eye_color: Color, bounds: AABB) -> Array[GeometryInstance3D]:
	var skeleton := model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var eyes := StandardMaterial3D.new()
	eyes.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	eyes.albedo_color = Color(eye_color.r * EYE_GLOW, eye_color.g * EYE_GLOW, eye_color.b * EYE_GLOW)
	var meshes: Array[GeometryInstance3D] = []
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if not mesh.visible:
			continue
		# Skinned parts are culled by a box big enough for every pose.
		if mesh.get_parent() == skeleton:
			mesh.custom_aabb = bounds
		if mesh.name == "GlowEyes":
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mesh.material_override = eyes
			continue
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		for surface in mesh.mesh.get_surface_count():
			var material := mesh.get_active_material(surface) as BaseMaterial3D
			if material == null:
				continue
			var key := "%d %s" % [material.get_instance_id(), tint]
			if not _tinted.has(key):
				var copy := material.duplicate() as BaseMaterial3D
				copy.albedo_color = material.albedo_color * tint
				_tinted[key] = copy
			mesh.set_surface_override_material(surface, _tinted[key])
		meshes.append(mesh)
	return meshes


## The light it carries, for a body of size (EnemyType.size). It leaves out the characters: this close
## it would paint its own carrier in one flat color.
static func light(aura_color: Color, energy: float, size: float) -> OmniLight3D:
	var lamp := OmniLight3D.new()
	lamp.light_color = aura_color
	lamp.light_energy = energy
	lamp.omni_range = 3.0 * size
	lamp.position = LIGHT_OFFSET * size
	lamp.light_cull_mask &= ~ModelTools.CHARACTER_LAYERS
	# No bright ball of light mirrored in the puddles.
	lamp.light_specular = 0.0
	return lamp
