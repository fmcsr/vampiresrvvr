class_name PowerFx
extends Node3D
## The powers' effects, in a realistic style: fire that rolls out and cools into soot, drifting
## embers, dust, frost mist, shadow smoke, sparks and debris; ground marks that scorch, crack or frost;
## shockwaves that bend the air; lights that flare and flicker.
## The run's node (under Game.world, built by prepare()) holds shared particle systems that effects
## emit into one particle at a time, so an effect adds no nodes beyond its ground marks, beams and
## lights. Each power's look is a short script in scripts/fx/powers/ built from the helpers here.

const PARTICLES := preload("res://shaders/fx/fx_particles.gdshader")
const FIRE := preload("res://shaders/fx/fire.gdshader")
const SMOKE := preload("res://shaders/fx/smoke.gdshader")
const STREAK := preload("res://shaders/fx/streak.gdshader")
const GLOW := preload("res://shaders/fx/soft_glow.gdshader")
const DEBRIS := preload("res://shaders/fx/debris.gdshader")
## Ground marks, beams and shells.
const SCORCH := preload("res://shaders/fx/scorch.gdshader")
const CRACKS := preload("res://shaders/fx/cracks.gdshader")
const FROST := preload("res://shaders/fx/frost_ground.gdshader")
const HAZE := preload("res://shaders/fx/heat_haze.gdshader")
const SHOCK := preload("res://shaders/fx/shock_ring.gdshader")
const SIGIL := preload("res://shaders/fx/sigil.gdshader")
const CHAIN := preload("res://shaders/fx/chain.gdshader")
const BEAM := preload("res://shaders/fx/light_beam.gdshader")
const BLADE := preload("res://shaders/fx/blade_arc.gdshader")
const SPECTRAL := preload("res://shaders/fx/spectral.gdshader")
const BARRIER := preload("res://shaders/fx/barrier.gdshader")
const WARNING := preload("res://shaders/fx/warning.gdshader")
## The fire shader's flipbooks, a flame and a burst simulated in Blender (art/blender/fire_flipbook.py).
const FIRE_FLIPBOOK := preload("res://textures/fx/fire_flipbook.png")
const FIRE_BURST := preload("res://textures/fx/fire_burst.png")
const EMIT_ALL := GPUParticles3D.EMIT_FLAG_POSITION | GPUParticles3D.EMIT_FLAG_ROTATION_SCALE \
		| GPUParticles3D.EMIT_FLAG_VELOCITY | GPUParticles3D.EMIT_FLAG_COLOR | GPUParticles3D.EMIT_FLAG_CUSTOM
## Ground marks sit a little above the floor.
const GROUND := 0.05
## Particle kinds: the draw shader, how many can live at once, the render priority (higher draws
## later: ground marks are 0 to 1), whether they're sorted back to front, their motion (uniforms of
## fx_particles) and their look (uniforms of the draw shader). Size, velocity, life, spin and tint
## come with each particle.
const KINDS := {
	# Flames from a simulated fire, each licking up and burning out; additive, they cool to dull red as they rise.
	&"fire": {"shader": FIRE, "amount": 768, "priority": 4, "sorted": false,
			"motion": {"gravity": Vector3(0.0, 1.8, 0.0), "drag": 1.6, "wander": 1.5}, "look": {}},
	# Round fireballs (the burst at a hand or an impact).
	&"fireball": {"shader": FIRE, "amount": 48, "priority": 5, "sorted": false,
			"motion": {"drag": 3.0}, "look": {"ball": 1.0, "intensity": 1.4}},
	# Sooty smoke over fire: dark, glowing warm inside while fresh.
	&"soot": {"shader": SMOKE, "amount": 192, "priority": 3, "sorted": true,
			"motion": {"gravity": Vector3(0.0, 0.5, 0.0), "drag": 0.8, "wander": 0.8}, "look": {}},
	# Dust kicked up by impacts and feet: earthy, slow to settle, no glow.
	&"dust": {"shader": SMOKE, "amount": 256, "priority": 3, "sorted": true,
			"motion": {"gravity": Vector3(0.0, 0.15, 0.0), "drag": 2.2, "wander": 0.6},
			"look": {"smoke_color": Color(0.3, 0.26, 0.22), "lit_color": Color(0.52, 0.46, 0.39), "fire_glow": 0.0,
					"density": 0.6, "start_scale": 0.55, "end_scale": 1.5}},
	# Cold mist rolling over frost: pale and thin.
	&"mist": {"shader": SMOKE, "amount": 192, "priority": 3, "sorted": true,
			"motion": {"gravity": Vector3(0.0, 0.1, 0.0), "drag": 1.6, "wander": 0.7},
			"look": {"smoke_color": Color(0.5, 0.64, 0.76), "lit_color": Color(0.82, 0.92, 1.0), "fire_glow": 0.0,
					"density": 0.45, "start_scale": 0.6, "end_scale": 1.7}},
	# Shadow smoke: near black with a violet glow inside while fresh.
	&"shadow": {"shader": SMOKE, "amount": 192, "priority": 3, "sorted": true,
			"motion": {"gravity": Vector3(0.0, 0.45, 0.0), "drag": 1.4, "wander": 1.2},
			"look": {"smoke_color": Color(0.03, 0.015, 0.05), "lit_color": Color(0.16, 0.08, 0.24),
					"fire_color": Color(0.55, 0.2, 1.0), "fire_glow": 1.6, "density": 0.85}},
	# Embers: little glowing streaks that drift up on the heat and flicker.
	&"embers": {"shader": STREAK, "amount": 768, "priority": 6, "sorted": false,
			"motion": {"gravity": Vector3(0.0, 0.7, 0.0), "drag": 0.9, "wander": 4.0, "align_to_velocity": true},
			"look": {"intensity": 4.0, "flicker": 0.6}},
	# Sparks: bright streaks thrown off by steel and impacts; they fall.
	&"sparks": {"shader": STREAK, "amount": 256, "priority": 6, "sorted": false,
			"motion": {"gravity": Vector3(0.0, -12.0, 0.0), "drag": 1.5, "align_to_velocity": true},
			"look": {"intensity": 3.2, "hardness": 0.3}},
	# Wisps: streaks of light in the particle's color that wander (souls, shadow, holy light).
	&"wisps": {"shader": STREAK, "amount": 256, "priority": 6, "sorted": false,
			"motion": {"drag": 1.0, "wander": 3.0, "align_to_velocity": true},
			"look": {"intensity": 2.4, "flicker": 0.2, "head_color": Color.WHITE, "tail_color": Color.WHITE}},
	# Ice shards: crisp pale streaks that fly out and fall.
	&"shards": {"shader": STREAK, "amount": 192, "priority": 6, "sorted": false,
			"motion": {"gravity": Vector3(0.0, -9.0, 0.0), "drag": 1.2, "align_to_velocity": true},
			"look": {"intensity": 1.7, "hardness": 1.0, "head_color": Color(0.95, 1.0, 1.0),
					"tail_color": Color(0.45, 0.75, 1.0)}},
	# Motes: small soft lights in the particle's color that hang in the air and twinkle.
	&"motes": {"shader": GLOW, "amount": 256, "priority": 6, "sorted": false,
			"motion": {"gravity": Vector3(0.0, 0.4, 0.0), "drag": 1.2, "wander": 1.5},
			"look": {"intensity": 2.5, "flicker": 0.5, "flash": 0.0}},
	# Debris: solid lumps lit by the scene (rock, bone, ice by the particle's tint) that fall and land.
	&"debris": {"shader": DEBRIS, "amount": 256, "priority": 2, "sorted": false,
			"motion": {"gravity": Vector3(0.0, -16.0, 0.0), "drag": 0.3}, "look": {}},
	# Flashes: a big soft light that swells and fades in a moment.
	&"flash": {"shader": GLOW, "amount": 16, "priority": 7, "sorted": false, "motion": {}, "look": {"intensity": 2.0}},
}

static var _noise: ImageTexture
static var _cells: ImageTexture
static var _current: PowerFx

var _systems: Dictionary[StringName, GPUParticles3D] = {}


## Every material drawn with the fire shader (the camp's fire pit too) plays its flipbooks.
static func _static_init() -> void:
	FIRE.set_default_texture_parameter(&"flipbook", FIRE_FLIPBOOK)
	FIRE.set_default_texture_parameter(&"burst", FIRE_BURST)


## Builds the run's effect node and its particle systems ahead of the first power.
static func prepare() -> void:
	node()


## The run's effect node (built on first use).
static func node() -> PowerFx:
	if not is_instance_valid(_current):
		_current = PowerFx.new()
		Game.world.add_child(_current)
	return _current


## A shared noise texture (soft, layered fbm, 0..1).
static func noise_texture() -> Texture2D:
	_build_textures()
	return _noise


## Voronoi cell edges (0 on an edge, rising toward the cells' middles): cracks, crystals, webs.
static func cells_texture() -> Texture2D:
	_build_textures()
	return _cells


static func _build_textures() -> void:
	if _noise:
		return
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.012
	noise.fractal_octaves = 4
	var image := noise.get_seamless_image(256, 256)
	image.generate_mipmaps()
	_noise = ImageTexture.create_from_image(image)
	var cells := FastNoiseLite.new()
	cells.noise_type = FastNoiseLite.TYPE_CELLULAR
	cells.frequency = 0.03
	cells.fractal_type = FastNoiseLite.FRACTAL_NONE
	cells.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
	var cell_image := cells.get_seamless_image(256, 256)
	cell_image.generate_mipmaps()
	_cells = ImageTexture.create_from_image(cell_image)


func _ready() -> void:
	_build_textures()
	# Particles live in world space, so the node stays at the origin.
	top_level = true
	global_transform = Transform3D.IDENTITY
	for kind: StringName in KINDS:
		_systems[kind] = _system(KINDS[kind])


func _system(spec: Dictionary) -> GPUParticles3D:
	var particles := GPUParticles3D.new()
	particles.emitting = false
	particles.amount = spec["amount"]
	# The longest life any particle gets; each ends on its own before that.
	particles.lifetime = 4.0
	particles.local_coords = false
	particles.fixed_fps = 0
	particles.interpolate = false
	particles.visibility_aabb = AABB(Vector3(-300.0, -20.0, -300.0), Vector3(600.0, 60.0, 600.0))
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	particles.draw_order = GPUParticles3D.DRAW_ORDER_VIEW_DEPTH if spec["sorted"] else GPUParticles3D.DRAW_ORDER_INDEX
	var process := ShaderMaterial.new()
	process.shader = PARTICLES
	for key: String in spec["motion"]:
		process.set_shader_parameter(key, spec["motion"][key])
	particles.process_material = process
	var material := ShaderMaterial.new()
	material.shader = spec["shader"]
	material.render_priority = spec["priority"]
	material.set_shader_parameter("noise", _noise)
	for key: String in spec["look"]:
		material.set_shader_parameter(key, spec["look"][key])
	var quad := QuadMesh.new()
	quad.material = material
	particles.draw_pass_1 = quad
	add_child(particles)
	return particles


# --- Particles -------------------------------------------------------------------------------------

## One particle of kind at `at`, size (width, height) m, moving with velocity, living lifetime s,
## turning at spin rad/s, tinted.
func emit(kind: StringName, at: Vector3, size: Vector2, velocity := Vector3.ZERO, lifetime := 1.0, spin := 0.0,
		tint := Color.WHITE) -> void:
	var basis := Basis.from_scale(Vector3(size.x, size.y, 1.0))
	_systems[kind].emit_particle(Transform3D(basis, at), velocity, tint, Color(randf(), 0.0, lifetime, spin), EMIT_ALL)


## One streak (embers, sparks, wisps, shards) along its velocity, width wide and length long.
func emit_streak(kind: StringName, at: Vector3, width: float, length: float, velocity: Vector3, lifetime: float,
		tint := Color.WHITE) -> void:
	var along := velocity.normalized() if velocity.length_squared() > 0.0001 else Vector3.UP
	var across := along.cross(Vector3.UP if absf(along.y) < 0.95 else Vector3.RIGHT).normalized()
	var basis := Basis(across * width, along * length, across.cross(along).normalized())
	_systems[kind].emit_particle(Transform3D(basis, at), velocity, tint, Color(randf(), 0.0, lifetime, 0.0), EMIT_ALL)


## A spray of count streaks from at, flying out in every direction at speed (min, max) and up by
## lift (min, max).
func spray(kind: StringName, at: Vector3, count: int, speed: Vector2, lift: Vector2, width: float, length: float,
		lifetime: Vector2, tint := Color.WHITE) -> void:
	for i in count:
		var velocity := Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU) * randf_range(speed.x, speed.y)
		velocity.y = randf_range(lift.x, lift.y)
		emit_streak(kind, at, width, length, velocity, randf_range(lifetime.x, lifetime.y), tint)


## A ring of puffs (dust, mist, soot) at radius around center, rolling outward at speed.
func puff_ring(kind: StringName, center: Vector3, radius: float, count: int, size: Vector2, speed: float,
		lifetime: Vector2, tint := Color.WHITE) -> void:
	for i in count:
		var out := Vector3.RIGHT.rotated(Vector3.UP, (i + randf() * 0.6) * TAU / count)
		var at := center + out * radius * randf_range(0.85, 1.1) + Vector3.UP * randf_range(0.2, 0.6)
		emit(kind, at, Vector2.ONE * randf_range(size.x, size.y), out * speed * randf_range(0.7, 1.2) + Vector3.UP * 0.3,
				randf_range(lifetime.x, lifetime.y), randf_range(-0.8, 0.8), tint)


## Lumps of debris thrown up from at: count of them, size (min, max) m, flying out at speed and up at lift.
func debris(at: Vector3, count: int, size: Vector2, speed: Vector2, lift: Vector2, tint: Color, lifetime := 1.6) -> void:
	for i in count:
		var velocity := Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU) * randf_range(speed.x, speed.y)
		velocity.y = randf_range(lift.x, lift.y)
		var size_now := randf_range(size.x, size.y)
		emit(&"debris", at + jitter(0.3) + Vector3.UP * 0.2, Vector2.ONE * size_now, velocity,
				lifetime * randf_range(0.8, 1.2), randf_range(-9.0, 9.0), tint)


# --- Ground marks, beams, lights -------------------------------------------------------------------

## A flat mark on the ground at origin, a slice opening toward direction (half_angle radians; PI for
## a disc) of radius m (a ring from inner m), drawn with shader and its parameters. The material keeps
## its node in the "node" meta; the caller frees it (see free_later()).
func ground(shader: Shader, origin: Vector3, direction: Vector3, radius: float, half_angle: float, priority: int,
		params := {}, inner := 0.0) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = shader
	material.render_priority = priority
	material.set_shader_parameter("noise", _noise)
	material.set_shader_parameter("cells", _cells)
	material.set_shader_parameter("half_angle", half_angle)
	for key: String in params:
		material.set_shader_parameter(key, params[key])
	var node := MeshInstance3D.new()
	node.mesh = Fx.flat_mesh(inner, radius, half_angle, maxi(16, int(half_angle * 30.0)))
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	node.global_position = Vector3(origin.x, origin.y + GROUND, origin.z)
	node.rotation.y = atan2(-direction.x, -direction.z)
	material.set_meta(&"node", node)
	return material


## A mesh drawn with shader and its parameters, placed at `at`. The material keeps its node in the
## "node" meta; the caller frees it (see free_later()).
func mesh(shape: Mesh, shader: Shader, at: Vector3, priority: int, params := {}) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = shader
	material.render_priority = priority
	material.set_shader_parameter("noise", _noise)
	material.set_shader_parameter("cells", _cells)
	for key: String in params:
		material.set_shader_parameter(key, params[key])
	var node := MeshInstance3D.new()
	node.mesh = shape
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	node.global_position = at
	material.set_meta(&"node", node)
	return material


## The node a ground() or mesh() material is drawn on.
static func node_of(material: ShaderMaterial) -> MeshInstance3D:
	return material.get_meta(&"node") as MeshInstance3D


## A light at `at` (no shadows).
func light(at: Vector3, color: Color, energy: float, light_range: float) -> OmniLight3D:
	var lamp := OmniLight3D.new()
	lamp.light_color = color
	lamp.light_energy = energy
	lamp.omni_range = light_range
	lamp.shadow_enabled = false
	add_child(lamp)
	lamp.global_position = at
	return lamp


## A light that flares at `at` and dies away over seconds (flickering like fire when asked).
func flare(at: Vector3, color: Color, energy: float, light_range: float, seconds: float, flicker := false) -> OmniLight3D:
	var lamp := light(at, color, energy, light_range)
	var tween := create_tween()
	tween.tween_method(func(time: float) -> void:
		var left := 1.0 - time
		var wobble := 0.8 + 0.25 * sin(time * 47.0) * sin(time * 29.0) if flicker else 1.0
		lamp.light_energy = energy * left * left * wobble
	, 0.0, 1.0, seconds)
	tween.tween_callback(lamp.queue_free)
	return lamp


## A shockwave ring growing from center out to radius over seconds, bending the air, with a faint
## edge in color (as bright as brightness).
func shockwave(center: Vector3, radius: float, seconds: float, color: Color, strength := 0.025, width := 0.9,
		brightness := 0.45) -> void:
	var material := ground(SHOCK, center, Vector3.FORWARD, radius + width, PI, 0,
			{"radius": 0.0, "width": width, "strength": strength, "amount": 1.0, "color": color, "brightness": brightness})
	var tween := create_tween().set_parallel()
	tween.tween_property(material, "shader_parameter/radius", radius, seconds).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tween.tween_property(material, "shader_parameter/amount", 0.0, seconds).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(node_of(material).queue_free)


## Frees the nodes behind ground marks (their materials) and other nodes after seconds.
func free_later(seconds: float, things: Array) -> void:
	var tween := create_tween()
	tween.tween_interval(seconds)
	tween.tween_callback(func() -> void:
		for thing: Variant in things:
			var target: Variant = (thing as Material).get_meta(&"node") if thing is Material else thing
			if is_instance_valid(target):
				(target as Node).queue_free())


## Animates a shader parameter of material to value over seconds, after delay.
func fade(material: ShaderMaterial, parameter: String, value: float, seconds: float, delay := 0.0) -> void:
	var tween := create_tween()
	if delay > 0.0:
		tween.tween_interval(delay)
	tween.tween_property(material, "shader_parameter/" + parameter, value, seconds)


# --- Sweeps and placement --------------------------------------------------------------------------

## Calls step(from, to) every frame as a front sweeps from the center out to reach over seconds,
## slowing toward the end, then done().
func sweep(reach: float, seconds: float, step: Callable, done := Callable()) -> void:
	var state := {"front": 0.0}
	var tween := create_tween()
	tween.tween_method(func(progress: float) -> void:
		var front := reach * (1.0 - pow(1.0 - progress, 1.6))
		step.call(state["front"], front)
		state["front"] = front
	, 0.0, 1.0, seconds)
	if done.is_valid():
		tween.tween_callback(done)


## Calls step(progress 0..1) every frame for seconds, then done().
func over(seconds: float, step: Callable, done := Callable()) -> void:
	var tween := create_tween()
	tween.tween_method(step, 0.0, 1.0, seconds)
	if done.is_valid():
		tween.tween_callback(done)


## How many particles to emit in the band from..to (m) of a slice at density per m², keeping the
## fractions between calls in counts.
static func count(counts: Dictionary, key: StringName, density: float, half_angle: float, from: float, to: float) -> int:
	var exact: float = density * half_angle * (to * to - from * from) + counts.get(key, 0.0)
	var whole := int(exact)
	counts[key] = exact - whole
	return whole


## A random point on the ground of a slice (or disc, half_angle PI), between from and to m out.
static func band_point(origin: Vector3, direction: Vector3, half_angle: float, from: float, to: float) -> Vector3:
	var far := maxf(to, from)
	var radius := sqrt(randf_range(from * from, far * far))
	var point := origin + direction.rotated(Vector3.UP, randf_range(-half_angle, half_angle)) * radius
	point.y = origin.y
	return point


## The flat direction from origin to at.
static func outward(origin: Vector3, at: Vector3) -> Vector3:
	var away := at - origin
	away.y = 0.0
	return away.normalized() if away.length_squared() > 0.0001 else Vector3.FORWARD


static func jitter(amount: float) -> Vector3:
	return Vector3(randf_range(-amount, amount), 0.0, randf_range(-amount, amount))


## The enemies with their flat distance from origin, nearest first, for take_reached().
static func by_distance(origin: Vector3, enemies: Array[Enemy]) -> Array:
	var list := []
	for enemy in enemies:
		var at := enemy.global_position
		list.append({"enemy": enemy, "at": at, "distance": Vector2(at.x - origin.x, at.z - origin.z).length()})
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["distance"] < b["distance"])
	return list


## Takes the enemies within front (m) out of a by_distance() list and returns where they stand now.
static func take_reached(list: Array, front: float) -> Array[Vector3]:
	var reached: Array[Vector3] = []
	while not list.is_empty() and list[0]["distance"] <= front:
		var entry: Dictionary = list.pop_front()
		var enemy := entry["enemy"] as Enemy
		reached.append(enemy.global_position if is_instance_valid(enemy) and enemy.is_alive else entry["at"])
	return reached
