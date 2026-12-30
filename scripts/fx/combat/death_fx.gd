class_name DeathFx
extends Node3D
## How the horde's skeletons die, by the blow that killed them. Steel throws the body in the blow's
## direction; a heavy blow knocks it apart, its bones and gear flying; fire chars it and it crumbles to
## ash; ice freezes it and it shatters; what's killed by spirits comes undone, its ghost unravelling as
## the bones drop; lightning lights it up, burnt black, and it falls to pieces smoking. A boss's ring
## guards just drop.
## The spawner owns this node. The bodies come from a pool per kind of enemy (Ragdoll), moved by the
## physics; past MAX_FALLEN at once, enemies play their death animations instead (Enemy). Only
## STARTS_PER_FRAME are taken over in a frame, so a power that kills sixty doesn't stall the game.

const MAX_FALLEN := 34
const STARTS_PER_FRAME := 5
## Of each kind of enemy and each kind of ragdoll (held together or not), so many are built when the run
## starts (by how common the kind is) and at most MOST_OF_A_KIND in all.
const FIRST := [Vector2i(9, 7), Vector2i(4, 3), Vector2i(2, 2)]
const MOST_OF_A_KIND := 18
const SURFACE := preload("res://shaders/fx/death.gdshader")
const GHOST := preload("res://shaders/fx/ghost.gdshader")
const GHOST_DEPTH := preload("res://shaders/fx/ghost_depth.gdshader")
const GHOST_TIME := 0.9
## Ghosts of each kind built when the run starts, and at most in all.
const FIRST_GHOSTS := [4, 2, 1]
const MOST_GHOSTS := 8
const ICE_COLOR := Color(0.36, 0.52, 0.66)
const ASH_COLOR := Color(0.36, 0.345, 0.335)
const CHIP_COLOR := Color(0.42, 0.35, 0.25)


## One that waits its turn: the enemy still stands as it died.
class Dead:
	var enemy: Enemy
	var element := Enemy.Element.STEEL
	var heavy := false
	## The blow's push (m/s, flat).
	var push := Vector3.ZERO
	var color := Color.WHITE


## A ghost: the enemy's mesh again, see-through, on a skeleton of its own that keeps the pose it died in
## while the bones drop.
class Ghost:
	var skeleton: Skeleton3D
	var mesh: MeshInstance3D
	## Its first pass, which only hides what lies behind the ghost's front; material is the one that's seen.
	var depth: ShaderMaterial
	var material: ShaderMaterial
	var is_free := true

	## How much of it is gone (0..1).
	func fray(amount: float) -> void:
		depth.set_shader_parameter("dissolve", amount)
		material.set_shader_parameter("dissolve", amount)


## The run's node (null outside a run).
static var current: DeathFx

var _pools: Dictionary[EnemyType, Dictionary] = {}
var _frames: Dictionary[EnemyType, Ragdoll.Frame] = {}
var _materials: Dictionary[EnemyType, Array] = {}
var _queue: Array[Dead] = []
var _heap: ArrayMesh
var _ghosts: Dictionary[EnemyType, Array] = {}
var _ghosts_up := 0


func _init(types: Array[EnemyType] = []) -> void:
	for i in types.size():
		if types[i].falls_apart:
			_pools[types[i]] = {true: [], false: []}
			_pools[types[i]]["first"] = FIRST[mini(i, FIRST.size() - 1)]
			_ghosts[types[i]] = []
			for ghost in FIRST_GHOSTS[mini(i, FIRST_GHOSTS.size() - 1)]:
				_ghosts[types[i]].append(null)


func _ready() -> void:
	current = self
	top_level = true
	global_transform = Transform3D.IDENTITY
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_lay_floor.call_deferred()
	_heap = _make_heap()
	for type: EnemyType in _pools:
		var first: Vector2i = _pools[type]["first"]
		for i in first.x:
			_build(type, true)
		for i in first.y:
			_build(type, false)
		for i in _ghosts[type].size():
			_ghosts[type][i] = _build_ghost(type)


func _exit_tree() -> void:
	if current == self:
		current = null


## The map's floor is only drawn; the dead need one to land on, as high as the ground is everywhere.
func _lay_floor() -> void:
	var floor_body := StaticBody3D.new()
	floor_body.name = "Floor"
	floor_body.collision_layer = Ragdoll.FLOOR_LAYER
	floor_body.collision_mask = 0
	var shape := CollisionShape3D.new()
	if Game.map and Game.map.ground:
		var field := HeightMapShape3D.new()
		var ground := Game.map.ground
		field.map_width = ground.size()
		field.map_depth = ground.size()
		field.map_data = ground.samples()
		shape.shape = field
		# (Its points are a meter apart, whatever the cells' size.)
		shape.scale = Vector3.ONE * GroundField.CELL
	else:
		shape.shape = WorldBoundaryShape3D.new()
	floor_body.add_child(shape)
	add_child(floor_body)


## Takes a dying enemy's body, if there's room for one more: it holds its pose until its turn comes
## (a few frames at most), then Enemy.leave_body() is called. push: the blow's (m/s); color: the power's.
static func take(enemy: Enemy, element: Enemy.Element, heavy: bool, push: Vector3, color: Color) -> bool:
	if current == null or not current._pools.has(enemy.type) or enemy.get_skeleton() == null:
		return false
	return current._take(enemy, element, heavy, push, color)


## How many bodies are falling, lying or waiting to fall.
func count() -> int:
	return _queue.size() + _fallen().size()


## The bodies in use now.
func _fallen() -> Array[Ragdoll]:
	var list: Array[Ragdoll] = []
	for type: EnemyType in _pools:
		for joined: bool in [true, false]:
			for ragdoll: Ragdoll in _pools[type][joined]:
				if not ragdoll.is_free:
					list.append(ragdoll)
	return list


func _take(enemy: Enemy, element: Enemy.Element, heavy: bool, push: Vector3, color: Color) -> bool:
	var fallen := _fallen()
	if fallen.size() + _queue.size() >= MAX_FALLEN - 4:
		_make_room(fallen)
	if fallen.size() + _queue.size() >= MAX_FALLEN:
		return false
	var dead := Dead.new()
	dead.enemy = enemy
	dead.element = element
	dead.heavy = heavy
	dead.push = Vector3(push.x, 0.0, push.z)
	dead.color = color
	_queue.append(dead)
	return true


## The two that have lain longest sink early.
func _make_room(fallen: Array[Ragdoll]) -> void:
	fallen.sort_custom(func(a: Ragdoll, b: Ragdoll) -> bool: return a.fallen > b.fallen)
	var hurried := 0
	for ragdoll in fallen:
		if ragdoll.hurry():
			hurried += 1
			if hurried >= 2:
				return


func _process(_delta: float) -> void:
	for i in mini(_queue.size(), STARTS_PER_FRAME):
		var dead: Dead = _queue.pop_front()
		if not is_instance_valid(dead.enemy):
			continue
		if not _begin(dead):
			dead.enemy.play_death()


## Hands the body over to a ragdoll of its kind; false when there's none left.
func _begin(dead: Dead) -> bool:
	var enemy := dead.enemy
	var burns := dead.element == Enemy.Element.FIRE
	var joined := not dead.heavy and (burns or dead.element == Enemy.Element.STEEL) and not enemy.is_dismissed
	var ragdoll := _free_ragdoll(enemy.type, joined)
	if ragdoll == null:
		ragdoll = _free_ragdoll(enemy.type, not joined)
	if ragdoll == null:
		return false
	var fall := _fall_of(dead)
	if dead.element == Enemy.Element.SPIRIT and not enemy.is_dismissed:
		_raise_ghost(enemy, dead.color)
	ragdoll.take_over(enemy.get_skeleton(), enemy.get_look(), fall, Enemy.blob_mesh())
	enemy.leave_body()
	return true


func _free_ragdoll(type: EnemyType, joined: bool) -> Ragdoll:
	var pool: Array = _pools[type][joined]
	for ragdoll: Ragdoll in pool:
		if ragdoll.is_free:
			return ragdoll
	return _build(type, joined) if pool.size() < MOST_OF_A_KIND else null


# --- The ways to die ----------------------------------------------------------------------------------

func _fall_of(dead: Dead) -> Ragdoll.Fall:
	var fx := PowerFx.node()
	var size := dead.enemy.type.size
	var at := dead.enemy.global_position
	var center := at + Vector3.UP * (0.9 * size)
	var weight := 1.0 - 0.6 * dead.enemy.type.knockback_resistance
	var blow := dead.push.length()
	var fall := Ragdoll.Fall.new()
	fall.way = dead.push / blow if blow > 0.01 else Vector3.ZERO
	fall.look = _lie
	if dead.enemy.is_dismissed:
		fall.spread = 0.5
		fall.spin = 2.0
		return fall
	if dead.heavy:
		fall.speed = clampf(3.5 + 0.35 * blow, 4.0, 8.0) * weight if blow > 0.01 else 0.0
		fall.spread = 2.6
		fall.lift = 4.2 * weight
		fall.spin = 13.0
	match dead.element:
		Enemy.Element.STEEL:
			if dead.heavy:
				fx.debris(center, roundi(10 * size), Vector2(0.04, 0.1) * size, Vector2(2.0, 6.0), Vector2(2.0, 6.0), CHIP_COLOR, 1.0)
				fx.puff_ring(&"dust", at, 0.4 * size, 5, Vector2(0.8, 1.3) * size, 2.5, Vector2(0.6, 1.0))
			else:
				fall.speed = clampf(2.4 + 0.45 * blow, 2.6, 6.5) * weight if blow > 0.01 else 0.6
				fall.lift = 1.7 * weight
				fall.spread = 0.3
				fall.spin = 7.0
				fx.debris(center, roundi(5 * size), Vector2(0.04, 0.08) * size, Vector2(1.5, 4.0), Vector2(1.5, 4.0), CHIP_COLOR, 0.8)
		Enemy.Element.FIRE:
			fall.look = _burn
			if not dead.heavy:
				fall.hold = 0.34
				fall.speed = 0.5
				fall.spread = 0.25
				fall.spin = 1.5
			for i in 3:
				fx.emit(&"fire", center + PowerFx.jitter(0.3 * size) + Vector3.UP * randf_range(-0.6, 0.3) * size, Vector2(1.0, 1.4) * size,
						Vector3.UP * 0.9, 0.55, randf_range(-0.6, 0.6))
		Enemy.Element.ICE:
			fall.look = _freeze
			fall.let_go = _shatter
			fall.hold = 0.13
			if not dead.heavy:
				fall.speed = 1.6
				fall.spread = 2.3
				fall.lift = 1.9
				fall.spin = 9.0
		Enemy.Element.SPIRIT:
			fall.look = _come_undone.bind(dead.color)
			fall.hold = 0.1
			if not dead.heavy:
				fall.speed = 0.4
				fall.spread = 0.45
				fall.spin = 2.5
		Enemy.Element.STORM:
			fall.look = _smolder
			fall.hold = 0.2
			if not dead.heavy:
				fall.spread = 0.8
				fall.lift = 0.8
				fall.spin = 5.0
			else:
				fall.speed *= 0.4
				fall.spread = 1.6
				fall.lift = 2.0
			fx.spray(&"sparks", center, 9, Vector2(2.0, 6.0), Vector2(0.5, 4.0), 0.04, 0.3, Vector2(0.2, 0.4), Color(0.75, 0.88, 1.0))
	return fall


## The eyes go out; the rest just lies there.
static func _lie(body: Ragdoll, age: float) -> void:
	if age < 0.6:
		body.mesh.set_instance_shader_parameter(&"eye_light", maxf(1.0 - age / 0.35, 0.0))


## Charred black where it stands, it slumps and crumbles to ash; what was wood and metal lies there burnt.
func _burn(body: Ragdoll, age: float) -> void:
	var size := body.type.size
	body.mesh.set_instance_shader_parameter(&"charred", smoothstep(0.0, 0.32, age))
	body.mesh.set_instance_shader_parameter(&"heat", smoothstep(0.0, 0.2, age) * (1.0 - smoothstep(1.3, 2.4, age)))
	body.mesh.set_instance_shader_parameter(&"eye_light", 1.6 * (1.0 - smoothstep(0.35, 0.7, age)))
	var crumbled := clampf((age - 0.55) / 1.25, 0.0, 1.0)
	body.mesh.set_instance_shader_parameter(&"crumbled", crumbled)
	if crumbled > 0.12:
		body.heap_ash(_heap, smoothstep(0.12, 0.95, crumbled))
	if age > 1.9:
		return
	var fx := PowerFx.node()
	var chance := get_process_delta_time() / maxf(size, 0.8)
	var at := body.any_piece() if body.fallen >= 0.0 else body.global_position + Vector3.UP * randf_range(0.2, 1.7) * size + PowerFx.jitter(0.2)
	if randf() < chance * 12.0 * (1.0 - age / 2.2):
		fx.emit(&"fire", at, Vector2(0.45, 0.65) * size, Vector3.UP * 0.7, 0.45, randf_range(-0.6, 0.6))
	if randf() < chance * 9.0:
		fx.emit_streak(&"embers", at, 0.035, 0.12, Vector3.UP * randf_range(0.8, 2.2) + PowerFx.jitter(0.7), randf_range(0.6, 1.2))
	if randf() < chance * 9.0 * crumbled:
		fx.emit(&"dust", at, Vector2.ONE * randf_range(0.4, 0.75) * size, Vector3.UP * 0.35 + PowerFx.jitter(0.4), randf_range(0.7, 1.2),
				randf_range(-0.8, 0.8), ASH_COLOR)


## Ice all through; its pieces lie frosted, and the frost goes slowly.
static func _freeze(body: Ragdoll, age: float) -> void:
	body.mesh.set_instance_shader_parameter(&"frost", 1.0 - smoothstep(2.4, 4.0, age))
	if age < 0.3:
		body.mesh.set_instance_shader_parameter(&"eye_light", maxf(1.0 - age / 0.13, 0.0))


static func _shatter(body: Ragdoll) -> void:
	var fx := PowerFx.node()
	var size := body.type.size
	var at := body.middle()
	fx.spray(&"shards", at, roundi(13 * size), Vector2(2.0, 6.5), Vector2(0.5, 4.0), 0.05, 0.34, Vector2(0.3, 0.55))
	fx.debris(at, roundi(9 * size), Vector2(0.06, 0.14) * size, Vector2(1.5, 4.5), Vector2(1.0, 4.0), ICE_COLOR, 1.5)
	for i in 2:
		fx.emit(&"mist", at + PowerFx.jitter(0.3), Vector2.ONE * randf_range(0.9, 1.4) * size, PowerFx.jitter(0.7), randf_range(0.6, 1.0), randf_range(-0.8, 0.8))


## What held it together has gone; its last light leaves the bones.
static func _come_undone(body: Ragdoll, age: float, color: Color) -> void:
	if age < 1.4:
		body.mesh.set_instance_shader_parameter(&"eye_light", maxf(1.0 - age / 0.15, 0.0))
		body.mesh.set_instance_shader_parameter(&"aura", Color(color, 1.3 * maxf(1.0 - age / 1.1, 0.0)))


## The bolt: white, a black shape, white again; then burnt bones that smoke.
func _smolder(body: Ragdoll, age: float) -> void:
	var flash := 0.0
	if age < 0.2:
		flash = 1.0 if age < 0.06 or (age > 0.11 and age < 0.15) else -1.0
	body.mesh.set_instance_shader_parameter(&"flash", flash)
	body.mesh.set_instance_shader_parameter(&"charred", 0.9)
	body.mesh.set_instance_shader_parameter(&"heat", 0.22 * (1.0 - smoothstep(0.3, 1.5, age)))
	body.mesh.set_instance_shader_parameter(&"eye_light", 0.0)
	if age > 0.2 and age < 2.4 and randf() < get_process_delta_time() * 9.0 * (1.0 - age / 2.6):
		PowerFx.node().emit(&"smoke", body.any_piece(), Vector2.ONE * randf_range(0.35, 0.6) * body.type.size, Vector3.UP * randf_range(0.5, 0.9),
				randf_range(0.9, 1.5), randf_range(-0.6, 0.6))


## The ghost: a see-through copy in the pose it died in, drawn up and out as it frays into wisps.
func _raise_ghost(enemy: Enemy, color: Color) -> void:
	var fx := PowerFx.node()
	var size := enemy.type.size
	var at := enemy.global_position
	for i in roundi(7 * size):
		var up := Vector3.UP * randf_range(0.3, 1.7) * size
		fx.emit_streak(&"wisps", at + up + PowerFx.jitter(0.3 * size), 0.05, 0.5, Vector3.UP * randf_range(1.2, 3.0) + PowerFx.jitter(0.8),
				randf_range(0.6, 1.1), color)
	var ghost := _free_ghost(enemy.type)
	if ghost == null:
		return
	ghost.is_free = false
	_ghosts_up += 1
	ghost.mesh.mesh = enemy.get_body_mesh().mesh
	ghost.mesh.skin = enemy.get_body_mesh().skin
	var source := enemy.get_skeleton()
	for bone in source.get_bone_count():
		ghost.skeleton.set_bone_pose(bone, source.get_bone_pose(bone))
	ghost.skeleton.transform = source.global_transform
	ghost.skeleton.visible = true
	ghost.material.set_shader_parameter("color", color)
	ghost.material.set_shader_parameter("intensity", 1.1)
	var tween := create_tween().set_parallel()
	tween.tween_property(ghost.skeleton, "position:y", ghost.skeleton.position.y + 1.5 * size, GHOST_TIME).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	# Drawn out upward as it goes.
	tween.tween_property(ghost.skeleton, "scale", ghost.skeleton.scale * Vector3(0.7, 1.5, 0.7), GHOST_TIME).set_ease(Tween.EASE_IN)
	tween.tween_method(ghost.fray, 0.0, 1.0, GHOST_TIME)
	tween.tween_property(ghost.material, "shader_parameter/intensity", 0.5, GHOST_TIME)
	tween.chain().tween_callback(func() -> void:
		ghost.skeleton.visible = false
		ghost.is_free = true
		_ghosts_up -= 1)


func _free_ghost(type: EnemyType) -> Ghost:
	if _ghosts_up >= MOST_GHOSTS:
		return null
	for ghost: Ghost in _ghosts[type]:
		if ghost.is_free:
			return ghost
	_ghosts[type].append(_build_ghost(type))
	return _ghosts[type].back()


# --- Building -----------------------------------------------------------------------------------------

func _build(type: EnemyType, joined: bool) -> Ragdoll:
	var model := type.model.instantiate() as Node3D
	if not _frames.has(type):
		_measure(type, model)
	var ragdoll := Ragdoll.new()
	add_child(ragdoll)
	ragdoll.build(type, joined, model, _frames[type], _materials[type])
	_pools[type][joined].append(ragdoll)
	return ragdoll


func _build_ghost(type: EnemyType) -> Ghost:
	var ghost := Ghost.new()
	ghost.material = ShaderMaterial.new()
	ghost.material.shader = GHOST
	ghost.material.render_priority = 5
	ghost.material.set_shader_parameter("noise", PowerFx.noise_texture())
	ghost.depth = ShaderMaterial.new()
	ghost.depth.shader = GHOST_DEPTH
	ghost.depth.render_priority = 4
	ghost.depth.set_shader_parameter("noise", PowerFx.noise_texture())
	ghost.depth.next_pass = ghost.material
	ghost.skeleton = Ragdoll.take_skeleton(type.model.instantiate() as Node3D)
	ghost.skeleton.visible = false
	add_child(ghost.skeleton)
	ghost.mesh = MeshInstance3D.new()
	ghost.mesh.material_override = ghost.depth
	ghost.mesh.custom_aabb = Ragdoll.BOUNDS
	ghost.mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Drawn for the first time in a fight, its mesh would stall it: it has one from the start.
	ghost.mesh.mesh = type.get_mesh([])
	ghost.skeleton.add_child(ghost.mesh)
	ghost.mesh.skeleton = NodePath("..")
	return ghost


## Everything the ragdolls of a kind share: its meshes in every look, held together and coming apart, its
## bodies and its surfaces.
func _measure(type: EnemyType, model: Node3D) -> void:
	var skeleton := model.get_node("Rig/Skeleton3D") as Skeleton3D
	var parts: Array[MeshInstance3D] = []
	for child in skeleton.get_children():
		if child is MeshInstance3D:
			parts.append(child)
	for look in type.look_count():
		for form: EnemyType.Form in [EnemyType.Form.ALIVE, EnemyType.Form.BODY, EnemyType.Form.PIECES]:
			type.get_mesh(parts, look, form)
	var whole := type.get_mesh(parts, 0, EnemyType.Form.PIECES)
	_frames[type] = Ragdoll.measure(skeleton, parts[0].skin, whole, type.model_scale * type.size)
	var materials: Array[Material] = []
	for surface in whole.get_surface_count():
		materials.append(_surface_of(whole.surface_get_material(surface) as BaseMaterial3D))
	_materials[type] = materials


static func _surface_of(source: BaseMaterial3D) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = SURFACE
	material.set_shader_parameter("noise", PowerFx.noise_texture())
	if source.emission_enabled:
		var glow := source.emission * source.emission_energy_multiplier
		material.set_shader_parameter("eyes", true)
		material.set_shader_parameter("eye_color", Vector3(glow.r, glow.g, glow.b))
	else:
		material.set_shader_parameter("albedo_texture", source.albedo_texture)
		material.set_shader_parameter("orm_texture", source.roughness_texture)
		material.set_shader_parameter("normal_texture", source.normal_texture)
	return material


## A low heap of ash, about a metre across.
static func _make_heap() -> ArrayMesh:
	var noise := FastNoiseLite.new()
	noise.frequency = 1.7
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := 7
	var sides := 18
	for ring in rings + 1:
		var out := float(ring) / rings
		for side in sides:
			var angle := TAU * side / sides
			var rough := noise.get_noise_2d(cos(angle) * out * 2.0, sin(angle) * out * 2.0)
			var reach := out * (0.44 + 0.3 * noise.get_noise_2d(cos(angle) * 1.1 + 9.0, sin(angle) * 1.1))
			var height := 0.15 * pow(1.0 - out, 1.4) * (1.0 + 1.3 * rough) - 0.03 * out
			surface.set_uv(Vector2(cos(angle), sin(angle)) * out * 0.6)
			surface.add_vertex(Vector3(cos(angle) * reach, height, sin(angle) * reach))
	for ring in rings:
		for side in sides:
			var a := ring * sides + side
			var b := ring * sides + (side + 1) % sides
			for index: int in [a, a + sides, b, b, a + sides, b + sides]:
				surface.add_index(index)
	surface.generate_normals()
	var material := StandardMaterial3D.new()
	material.albedo_color = ASH_COLOR
	material.albedo_texture = PowerFx.noise_texture()
	material.roughness = 1.0
	material.metallic_specular = 0.1
	surface.set_material(material)
	return surface.commit()
