class_name HeroShade
extends RefCounted
## The hero as something other than flesh: his shape in one dark material with light in its edges. He wears it himself
## (Player.turn_into()) or leaves it standing behind him (image()), where it frays into smoke.

const SHADOW_BODY := Color(0.012, 0.007, 0.022)


static func material(color: Color, body := SHADOW_BODY, intensity := 1.0, opacity := 0.85) -> ShaderMaterial:
	var shade := ShaderMaterial.new()
	shade.shader = PowerFx.SHADE
	shade.set_shader_parameter("noise", PowerFx.noise_texture())
	shade.set_shader_parameter("dissolve", 0.0)
	shade.set_shader_parameter("color", color)
	shade.set_shader_parameter("body_color", body)
	shade.set_shader_parameter("intensity", intensity)
	shade.set_shader_parameter("opacity", opacity)
	return shade


## The hero as he stands now, in shade, without his scripts and signals: only the pose, what he wears and what's in his
## hands. The caller frees it (see fray()).
static func image(player: Player, shade: ShaderMaterial) -> Skeleton3D:
	var original := player.skeleton()
	var copy := original.duplicate(0) as Skeleton3D
	for child in copy.get_children():
		if child is SkeletonModifier3D or (child is GeometryInstance3D and not (child as GeometryInstance3D).visible):
			copy.remove_child(child)
			child.free()
	for bone in original.get_bone_count():
		copy.set_bone_pose(bone, original.get_bone_pose(bone))
	for mesh: GeometryInstance3D in copy.find_children("*", "GeometryInstance3D", true, false):
		mesh.material_override = shade
		mesh.material_overlay = null
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	copy.process_mode = Node.PROCESS_MODE_DISABLED
	PowerFx.node().add_child(copy)
	copy.global_transform = original.global_transform
	# Its meshes let go of the shade before they're gone, or the server asks after a material that no longer is.
	copy.tree_exiting.connect(func() -> void:
		for mesh: GeometryInstance3D in copy.find_children("*", "GeometryInstance3D", true, false):
			mesh.material_override = null)
	return copy


## An image frays into smoke over seconds, from as far gone as it is (0..1), and is freed.
static func fray(copy: Skeleton3D, shade: ShaderMaterial, seconds: float, from := 0.0) -> void:
	PowerFx.node().over(seconds, func(progress: float) -> void:
		shade.set_shader_parameter("dissolve", lerpf(from, 1.0, progress))
	, copy.queue_free)
