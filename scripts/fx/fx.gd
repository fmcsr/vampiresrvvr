class_name Fx
extends RefCounted
## Small shared effects: bursts of particles (drawn by the run's PowerFx), floating text, the Grave
## Warden's falling arrows, and the flat ring slices the ground effects are drawn on. The powers' and
## combat's own looks are in scripts/fx/powers/ and scripts/fx/combat/.

const GROUND_HEIGHT := 0.06
## How long a volley's arrows take to reach the ground (s).
const VOLLEY_DROP_TIME := 0.12
const ARROWS_PER_CIRCLE := 4
## Floating texts within TEXT_STACK_REACH m of each other and TEXT_STACK_TIME s apart stack up
## TEXT_STACK_STEP m each.
const TEXT_STACK_TIME := 0.6
const TEXT_STACK_REACH := 1.5
const TEXT_STACK_STEP := 1.05

## Flat meshes come in rings this wide (m); this many of them are kept to be drawn again.
const MARK_RING := 0.5
const MOST_FLAT_MESHES := 160

## Flat meshes made before, by their measures (flat_mesh()).
static var _flat_meshes: Dictionary[Vector4, ArrayMesh] = {}
## The floating texts that came up a moment ago: [where, when].
static var _recent_texts: Array = []


## A burst of particles of kind at `at`, in color, amount (0..1+) of a full one; the run's PowerFx
## draws it. Kinds: sparks (off steel), bones and gore (chips flying), dust, embers, shards (ice),
## wisps, glints (motes of light), ring (light flung out flat), smoke. Does nothing outside a run.
static func burst(kind: StringName, at: Vector3, color: Color, amount := 1.0) -> void:
	if Game.world == null:
		return
	var fx := PowerFx.node()
	var count := func(full: int) -> int: return maxi(1, roundi(full * amount))
	match kind:
		&"sparks":
			fx.spray(&"sparks", at, count.call(10), Vector2(3.0, 8.0), Vector2(1.0, 4.0), 0.045, 0.3, Vector2(0.2, 0.35),
					color.lerp(Color.WHITE, 0.4))
		&"bones":
			fx.debris(at, count.call(9), Vector2(0.14, 0.36), Vector2(2.0, 5.0), Vector2(2.0, 5.0), color, 1.4, &"chips")
		&"gore":
			fx.debris(at, count.call(10), Vector2(0.08, 0.2), Vector2(2.0, 5.0), Vector2(2.0, 5.0), color, 1.0)
			fx.emit(&"mist", at, Vector2.ONE * 1.4, Vector3.UP * 0.4, 0.8, randf_range(-1.0, 1.0), Color(color, 0.8))
		&"dust":
			fx.puff_ring(&"dust", at, 0.4, count.call(6), Vector2(0.8, 1.3), 2.5, Vector2(0.6, 1.0))
		&"embers":
			fx.spray(&"embers", at, count.call(14), Vector2(0.5, 2.5), Vector2(1.5, 3.5), 0.035, 0.14, Vector2(0.6, 1.2))
		&"shards":
			fx.spray(&"shards", at, count.call(14), Vector2(3.0, 8.0), Vector2(1.0, 4.0), 0.05, 0.4, Vector2(0.3, 0.55))
		&"wisps":
			fx.spray(&"wisps", at, count.call(8), Vector2(0.4, 1.5), Vector2(1.0, 3.0), 0.05, 0.5, Vector2(0.6, 1.0), color)
		&"glints":
			for i in count.call(12):
				fx.emit(&"motes", at + PowerFx.jitter(0.5), Vector2.ONE * randf_range(0.12, 0.22), Vector3.UP * randf_range(1.0, 3.0)
						+ PowerFx.jitter(1.0), randf_range(0.6, 1.1), 0.0, color)
		&"ring":
			fx.spray(&"wisps", at, count.call(24), Vector2(5.0, 8.0), Vector2(-0.2, 0.4), 0.05, 0.6, Vector2(0.3, 0.5), color)
		&"smoke":
			for i in count.call(8):
				fx.emit(&"dust", at + PowerFx.jitter(0.6) + Vector3.UP * randf_range(0.0, 0.6), Vector2.ONE * randf_range(1.0, 1.6),
						Vector3.UP * randf_range(0.6, 1.4) + PowerFx.jitter(0.5), randf_range(0.9, 1.4), randf_range(-0.8, 0.8),
						Color(0.38, 0.36, 0.4))


## Text that rises and fades (e.g. "+25 gold").
static func floating_text(at: Vector3, text: String, color: Color) -> void:
	# Texts that come up close together, in place and in time, stack upward instead of overlapping.
	var now := Time.get_ticks_msec() * 0.001
	_recent_texts = _recent_texts.filter(func(entry: Array) -> bool: return now - float(entry[1]) < TEXT_STACK_TIME)
	var below := 0
	for entry: Array in _recent_texts:
		var other: Vector3 = entry[0]
		if Vector2(other.x - at.x, other.z - at.z).length() < TEXT_STACK_REACH:
			below += 1
	_recent_texts.append([at, now])
	at += Vector3.UP * TEXT_STACK_STEP * below
	var label := Label3D.new()
	label.text = text
	label.modulate = color
	label.outline_modulate = Color(0.0, 0.0, 0.0, 0.85)
	label.font = UiTheme.title_font(800)
	label.font_size = 56
	label.outline_size = 14
	label.pixel_size = 0.0095 * Game.text_size(at)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	Game.world.add_child(label)
	label.global_position = at
	var tween := label.create_tween().set_parallel()
	tween.tween_property(label, "position:y", label.position.y + 1.5, 0.9).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tween.tween_property(label, "modulate:a", 0.0, 0.5).set_delay(0.5)
	tween.tween_property(label, "outline_modulate:a", 0.0, 0.5).set_delay(0.5)
	tween.chain().tween_callback(label.queue_free)


## Arrows falling into a circle (the Grave Warden's volley); they land VOLLEY_DROP_TIME after the
## call and stay stuck in the ground for a moment.
static func arrow_rain(center: Vector3, radius: float, color: Color) -> void:
	var shaft := BoxMesh.new()
	shaft.size = Vector3(0.06, 1.2, 0.06)
	var bright := Color(color.r * 2.0, color.g * 2.0, color.b * 2.0, 0.95)
	for i in ARROWS_PER_CIRCLE:
		var angle := randf() * TAU
		var spot := center + Vector3(cos(angle), 0.0, sin(angle)) * radius * 0.8 * sqrt(randf())
		var node := _spawn(shaft, unshaded_material(bright, true), spot + Vector3.UP * 7.0)
		node.rotation = Vector3(randf_range(-0.2, 0.2), 0.0, randf_range(-0.2, 0.2))
		var tween := node.create_tween()
		tween.tween_property(node, "position:y", node.position.y - 6.5, VOLLEY_DROP_TIME).set_ease(Tween.EASE_IN)
		tween.tween_interval(0.35)
		tween.tween_property(node.material_override, "albedo_color:a", 0.0, 0.3)
		tween.tween_callback(node.queue_free)


## Unshaded, transparent, double-sided material; additive ones add light (beams).
static func unshaded_material(color: Color, additive := false) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.albedo_color = color
	if additive:
		material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		material.disable_fog = true
	return material


## Ring slice on the XZ plane facing -Z. inner = 0 gives a solid slice, half_angle = PI a full circle.
## UV.x runs along the arc (0 to 1), UV.y from the inner edge (0) to the outer edge (1). It comes in rings no
## wider than MARK_RING, so that it can follow the ups and downs of the ground (on_ground.gdshaderinc).
static func flat_mesh(inner: float, outer: float, half_angle: float, segments: int) -> ArrayMesh:
	var key := Vector4(inner, outer, half_angle, segments)
	if _flat_meshes.has(key):
		return _flat_meshes[key]
	var vertices := PackedVector3Array()
	var uvs := PackedVector2Array()
	var rings := maxi(ceili((outer - inner) / MARK_RING), 1)
	for i in segments:
		var u0 := float(i) / segments
		var u1 := float(i + 1) / segments
		var a0 := lerpf(-half_angle, half_angle, u0)
		var a1 := lerpf(-half_angle, half_angle, u1)
		var d0 := Vector3(sin(a0), 0.0, -cos(a0))
		var d1 := Vector3(sin(a1), 0.0, -cos(a1))
		for k in rings:
			var v0 := float(k) / rings
			var v1 := float(k + 1) / rings
			var near := lerpf(inner, outer, v0)
			var far := lerpf(inner, outer, v1)
			vertices.append_array([d0 * near, d0 * far, d1 * far])
			uvs.append_array([Vector2(u0, v0), Vector2(u0, v1), Vector2(u1, v1)])
			if near > 0.0:
				vertices.append_array([d0 * near, d1 * far, d1 * near])
				uvs.append_array([Vector2(u0, v0), Vector2(u1, v1), Vector2(u1, v0)])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	# What lies on the stairs or hangs over an edge isn't within the flat mesh's own box.
	mesh.custom_aabb = AABB(Vector3(-outer, -3.0, -outer), Vector3(outer * 2.0, 6.0, outer * 2.0))
	if _flat_meshes.size() >= MOST_FLAT_MESHES:
		_flat_meshes.clear()
	_flat_meshes[key] = mesh
	return mesh


static func _spawn(mesh: Mesh, material: Material, at: Vector3) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	Game.world.add_child(node)
	node.global_position = at
	return node


