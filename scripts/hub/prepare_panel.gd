class_name PreparePanel
extends HubPanel
## Camp home: everything you take into the next run on one screen. The hero stands in the
## middle (drag to turn it), the gear slots are on the left, the total bonuses on the
## right and the four powers on keys 1–4 below. Slots and powers open their tabs when clicked.

const GEAR_SLOT_SIZE := 56.0
const POWER_SLOT_SIZE := 76.0
## A power slot's button, its name under the icon; five of them fit the camp at 1600 px.
const POWER_SLOT_WIDTH := 112.0


## The hero in its own little 3D world, dressed in the gear worn: standing on a platform of volcanic
## paving among scanned rocks, lit by a burning fire pit in front of it and a cold moon behind, like
## the fortress at night.
class HeroPreview extends SubViewportContainer:
	const TURN_PER_PIXEL := 0.01
	const FLOOR := preload("res://materials/fortress/flagstone.tres")
	const FIRE_PIT := preload("res://models/polyhaven/stone_fire_pit/stone_fire_pit_1k.gltf")
	const ROCK := preload("res://models/polyhaven/rock_07/rock_07_scatter.gltf")
	## Everything stands on the platform (1.55 m across): the fire pit at the front left, rocks at the edge.
	const FIRE_AT := Vector3(-0.95, 0.0, 0.72)
	const ROCKS := [[Vector3(1.2, 0.0, -0.55), 0.45], [Vector3(-1.2, 0.0, -0.75), 0.55], [Vector3(1.05, 0.0, 0.9), 0.3],
			[Vector3(-0.2, 0.0, -1.35), 0.35]]

	var _pivot: Node3D
	var _model: Node3D
	var _fire: OmniLight3D
	var _time := 0.0

	func _ready() -> void:
		stretch = true
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_DRAG
		tooltip_text = "Drag to turn"
		var viewport := SubViewport.new()
		viewport.own_world_3d = true
		viewport.transparent_bg = true
		viewport.msaa_3d = Viewport.MSAA_4X
		add_child(viewport)

		var environment := Environment.new()
		environment.background_mode = Environment.BG_CLEAR_COLOR
		environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		environment.ambient_light_color = Color(0.42, 0.44, 0.52)
		environment.ambient_light_energy = 0.45
		environment.tonemap_mode = Environment.TONE_MAPPER_AGX
		environment.tonemap_exposure = 1.25
		environment.glow_enabled = true
		environment.glow_intensity = 0.7
		var world := WorldEnvironment.new()
		world.environment = environment
		viewport.add_child(world)

		_fire = OmniLight3D.new()
		_fire.position = FIRE_AT + Vector3.UP * 0.9
		_fire.light_color = Color(1.0, 0.58, 0.28)
		_fire.light_energy = 3.0
		_fire.omni_range = 7.0
		viewport.add_child(_fire)
		var moon := DirectionalLight3D.new()
		moon.rotation_degrees = Vector3(-35.0, 150.0, 0.0)
		moon.light_color = Color(0.55, 0.63, 0.9)
		moon.light_energy = 1.0
		moon.shadow_enabled = true
		viewport.add_child(moon)
		# The night's own light from the front, faint: without it the side of him turned from the fire,
		# and his navy, would be black.
		var fill := OmniLight3D.new()
		fill.position = Vector3(1.8, 2.0, 3.0)
		fill.light_color = Color(0.7, 0.8, 1.0)
		fill.light_energy = 2.4
		fill.omni_range = 7.0
		viewport.add_child(fill)

		var platform := CylinderMesh.new()
		platform.top_radius = 1.55
		platform.bottom_radius = 1.7
		platform.height = 0.24
		platform.radial_segments = 24
		platform.material = FLOOR
		var stage := MeshInstance3D.new()
		stage.mesh = platform
		stage.position.y = -0.12
		viewport.add_child(stage)
		var rock_scene := ROCK.instantiate()
		var rock_mesh := (rock_scene.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
		rock_scene.free()
		var rock_material := rock_mesh.surface_get_material(0).duplicate() as BaseMaterial3D
		rock_material.albedo_color = Color(0.6, 0.57, 0.54)
		for entry: Array in ROCKS:
			var rock := MeshInstance3D.new()
			rock.mesh = rock_mesh
			rock.material_override = rock_material
			rock.position = entry[0] - Vector3.UP * 0.05
			rock.rotation.y = entry[0].x * 2.3
			rock.scale = Vector3.ONE * float(entry[1])
			viewport.add_child(rock)
		var pit := FIRE_PIT.instantiate() as Node3D
		pit.position = FIRE_AT
		pit.scale = Vector3.ONE * 0.5
		viewport.add_child(pit)
		viewport.add_child(_flames())
		viewport.add_child(_embers())

		_pivot = Node3D.new()
		viewport.add_child(_pivot)
		_model = HeroLook.create()
		_pivot.add_child(_model)
		_pivot.rotation.y = deg_to_rad(-18.0)
		var player := _model.get_node("AnimationPlayer") as AnimationPlayer
		player.get_animation("Idle").loop_mode = Animation.LOOP_LINEAR
		player.play("Idle")

		var camera := Camera3D.new()
		camera.fov = 30.0
		viewport.add_child(camera)
		camera.look_at_from_position(Vector3(0.0, 1.9, 6.4), Vector3(0.0, 1.05, 0.0))

	## The gear worn changed: the hero's look follows it.
	func refresh() -> void:
		if _model:
			HeroLook.dress(_model)

	func _process(delta: float) -> void:
		_time += delta
		_fire.light_energy = 3.0 * (0.85 + 0.1 * sin(_time * 9.0) + 0.06 * sin(_time * 23.0 + 1.3))

	## The fire in the pit: the effects' fire, fed by a plain particle emitter. Its flames lick up on
	## their own, so they rise only slowly off the pit; a few long-lived ones keep their tongues
	## apart (many at once blur into a glowing ball).
	func _flames() -> GPUParticles3D:
		var process := ParticleProcessMaterial.new()
		process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		process.emission_sphere_radius = 0.12
		process.direction = Vector3.UP
		process.spread = 12.0
		process.initial_velocity_min = 0.2
		process.initial_velocity_max = 0.45
		process.gravity = Vector3(0.0, 0.6, 0.0)
		process.scale_min = 0.65
		process.scale_max = 0.95
		var look := ShaderMaterial.new()
		look.shader = PowerFx.FIRE
		look.set_shader_parameter("intensity", 0.9)
		return _emitter(process, look, 10, 1.2)

	## Embers drifting up from the fire.
	func _embers() -> GPUParticles3D:
		var process := ParticleProcessMaterial.new()
		process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		process.emission_sphere_radius = 0.25
		process.direction = Vector3.UP
		process.spread = 25.0
		process.initial_velocity_min = 0.6
		process.initial_velocity_max = 1.4
		process.gravity = Vector3(0.0, 0.4, 0.0)
		process.turbulence_enabled = true
		process.turbulence_noise_strength = 0.6
		process.scale_min = 0.05
		process.scale_max = 0.09
		process.color = Color(1.0, 0.55, 0.2)
		var look := ShaderMaterial.new()
		look.shader = PowerFx.GLOW
		look.set_shader_parameter("intensity", 3.0)
		look.set_shader_parameter("flicker", 0.6)
		look.set_shader_parameter("flash", 0.0)
		return _emitter(process, look, 14, 1.6)

	func _emitter(process: ParticleProcessMaterial, look: ShaderMaterial, amount: int, lifetime: float) -> GPUParticles3D:
		var particles := GPUParticles3D.new()
		particles.amount = amount
		particles.lifetime = lifetime
		particles.process_material = process
		var quad := QuadMesh.new()
		quad.material = look
		particles.draw_pass_1 = quad
		particles.position = FIRE_AT + Vector3.UP * 0.1
		particles.visibility_aabb = AABB(Vector3(-2.0, -1.0, -2.0), Vector3(4.0, 5.0, 4.0))
		return particles

	func _gui_input(event: InputEvent) -> void:
		var motion := event as InputEventMouseMotion
		if motion and motion.button_mask & MOUSE_BUTTON_MASK_LEFT:
			_pivot.rotation.y += motion.relative.x * TURN_PER_PIXEL
			accept_event()


var _preview: HeroPreview
var _gear_box: VBoxContainer
var _bonus_box: VBoxContainer
var _power_row: HBoxContainer


func _ready() -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 22)
	add_child(row)

	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 300
	left.add_theme_constant_override("separation", 10)
	row.add_child(left)
	left.add_child(heading("Gear you take in"))
	_gear_box = VBoxContainer.new()
	_gear_box.add_theme_constant_override("separation", 6)
	left.add_child(_gear_box)

	var middle := VBoxContainer.new()
	middle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	middle.add_theme_constant_override("separation", 10)
	row.add_child(middle)
	_preview = HeroPreview.new()
	_preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_preview.custom_minimum_size = Vector2(300, 300)
	middle.add_child(_preview)
	middle.add_child(heading("Powers"))
	_power_row = HBoxContainer.new()
	_power_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_power_row.add_theme_constant_override("separation", 8)
	middle.add_child(_power_row)

	var right := VBoxContainer.new()
	right.custom_minimum_size.x = 250
	right.add_theme_constant_override("separation", 10)
	row.add_child(right)
	right.add_child(heading("Bonuses"))
	_bonus_box = VBoxContainer.new()
	_bonus_box.add_theme_constant_override("separation", 6)
	right.add_child(_bonus_box)


func refresh() -> void:
	_preview.refresh()
	UiKit.clear(_gear_box)
	for slot in Item.SLOTS:
		_gear_box.add_child(_gear_slot(slot))
	UiKit.clear(_power_row)
	for i in Profile.loadout.size():
		_power_row.add_child(_power_slot(i, Profile.loadout[i]))
	_power_row.add_child(_dash_slot())
	UiKit.clear(_bonus_box)
	var totals := Profile.bonuses()
	if totals.is_empty():
		_bonus_box.add_child(UiKit.wrapped("No bonuses yet. Gear and the Core Tree add them.", 16, DIM_COLOR))
	for stat in Stats.DEFS:
		if totals.has(stat):
			_bonus_box.add_child(UiKit.stat_line(stat, totals[stat], UiTheme.TEXT, 17))


## An equipped item (or the empty slot) as a button that opens the Gear tab.
func _gear_slot(slot: String) -> Button:
	var item: Item = Profile.equipped.get(slot)
	var button := UiKit.button("", UiTheme.Kind.QUIET)
	button.custom_minimum_size = Vector2(0, GEAR_SLOT_SIZE + 16.0)
	button.pressed.connect(func() -> void: navigate_requested.emit(1, slot))
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 12)
	UiKit.place(row, Vector4(0, 0, 1, 1), Vector4(8, 0, -8, 0))
	button.add_child(row)
	var frame: PanelContainer
	if item:
		frame = UiKit.item_slot(item, GEAR_SLOT_SIZE, item.rarity >= Item.Rarity.RARE)
	else:
		frame = UiKit.icon_slot(UiKit.icon_texture(Item.SLOT_ICONS[slot]), GEAR_SLOT_SIZE, UiTheme.TEXT_MUTED)
		frame.modulate.a = 0.55
	frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(frame)
	var text := VBoxContainer.new()
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	text.add_theme_constant_override("separation", 0)
	row.add_child(text)
	if item:
		text.add_child(UiKit.title(item.title, 17, item.color(), false, 700))
		var at_risk := "free kit" if item.free else "at risk"
		text.add_child(UiKit.label("%s %s  ·  %s" % [item.rarity_name(), item.slot_name().to_lower(), at_risk], 14,
				UiTheme.TEXT_MUTED if item.free else Color(1.0, 0.62, 0.48)))
	else:
		text.add_child(UiKit.title("Empty %s slot" % Item.SLOT_NAMES[slot].to_lower(), 16, UiTheme.TEXT_DIM, false, 600))
		text.add_child(UiKit.label("Take the free %s in Gear" % ItemGenerator.BASIC_TITLES[slot], 14, UiTheme.GOOD))
	return button


## Shadow Dash on its own key (Shift), or, until it's learned, a dim slot saying so; either opens
## it in the Skills tab.
func _dash_slot() -> Button:
	var skill_id := SkillLibrary.DASH_SKILL
	var learned := Profile.skill_rank(skill_id) > 0
	var button := _power_slot(-1, skill_id if learned else "", skill_id)
	if not learned:
		var frame := button.get_child(0).get_child(0) as PanelContainer
		frame.add_child(UiKit.icon(SkillLibrary.icon(skill_id), POWER_SLOT_SIZE - 16.0, Color(UiTheme.TEXT_MUTED, 0.45)))
		frame.move_child(frame.get_child(frame.get_child_count() - 1), 0)
		var title := button.get_child(0).get_child(1) as Label
		title.text = SkillLibrary.title(skill_id)
		var note := UiKit.label("not learned", 13, UiTheme.TEXT_MUTED)
		note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.get_child(0).add_child(note)
	return button


## A loadout slot (index -1: Shadow Dash's key); clicking opens the power in the Skills tab (opens,
## when given, instead of the slot's own).
func _power_slot(index: int, skill_id: String, opens := "") -> Button:
	var button := UiKit.button("", UiTheme.Kind.QUIET)
	button.custom_minimum_size = Vector2(POWER_SLOT_WIDTH, POWER_SLOT_SIZE + 64.0)
	var target := opens if opens != "" else skill_id
	button.pressed.connect(func() -> void: navigate_requested.emit(2, target))
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 4)
	UiKit.place(column, Vector4(0, 0, 1, 1), Vector4.ZERO)
	button.add_child(column)
	var learned := skill_id != ""
	var accent := SkillLibrary.color(skill_id) if learned else UiTheme.TEXT_MUTED
	var frame := UiKit.icon_slot(SkillLibrary.icon(skill_id) if learned else null, POWER_SLOT_SIZE, accent, learned)
	frame.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(frame)
	# The frame lays out its children, so the key sits in a plain Control on top of the icon.
	var corner := Control.new()
	corner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(corner)
	var key_name := UiKit.key_name(Player.ABILITY_ACTIONS[index] if index >= 0 else Player.DASH_ACTION)
	# A long key name (Shift) in smaller letters, so it stays inside the frame.
	var key := UiKit.title(key_name, 15 if key_name.length() <= 3 else 12, UiTheme.GOLD, true, 700)
	UiKit.place(key, Vector4(0, 0, 0, 0), Vector4(-1, -4, 64, 18))
	corner.add_child(key)
	var title := UiKit.title(SkillLibrary.title(skill_id) if learned else "Empty", 15, accent if learned else UiTheme.TEXT_MUTED, false, 600)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	if learned:
		var pips := UiKit.pips(Profile.skill_state(skill_id)["rank"], SkillLibrary.MAX_RANK, accent, Vector2(14, 4))
		pips.alignment = BoxContainer.ALIGNMENT_CENTER
		column.add_child(pips)
	return button
