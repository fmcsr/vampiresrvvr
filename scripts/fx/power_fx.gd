class_name PowerFx
extends Node3D
## The powers' effects, in a realistic style: fire that rolls out and cools into soot, drifting
## embers, dust and smoke lit by the scene, frost mist, sparks, and solid pieces of rock, bone and ice
## that tumble and come to rest; ground marks that scorch, crack or frost; slabs torn out of the ground
## and crystals that burst from it; lightning; shockwaves that bend the air; lights that flare and flicker.
## The run's node (under Game.world, built by prepare()) holds shared particle systems that effects
## emit into one particle at a time, so an effect adds no nodes beyond its ground marks, its pieces and its
## lights. Each power's look is a short script in scripts/fx/powers/ built from the helpers here.

const PARTICLES := preload("res://shaders/fx/fx_particles.gdshader")
const TUMBLE := preload("res://shaders/fx/fx_tumble.gdshader")
const FIRE := preload("res://shaders/fx/fire.gdshader")
const SMOKE := preload("res://shaders/fx/smoke.gdshader")
const STREAK := preload("res://shaders/fx/streak.gdshader")
const GLOW := preload("res://shaders/fx/soft_glow.gdshader")
const CHUNK := preload("res://shaders/fx/chunk.gdshader")
## Ground marks, pieces, beams and shells.
const SCORCH := preload("res://shaders/fx/scorch.gdshader")
const CRACKS := preload("res://shaders/fx/cracks.gdshader")
const FROST := preload("res://shaders/fx/frost_ground.gdshader")
const FRONT := preload("res://shaders/fx/fire_front.gdshader")
const HAZE := preload("res://shaders/fx/heat_haze.gdshader")
const SHOCK := preload("res://shaders/fx/shock_ring.gdshader")
const SIGIL := preload("res://shaders/fx/sigil.gdshader")
const BURN := preload("res://shaders/fx/storm_burn.gdshader")
const FURROW := preload("res://shaders/fx/furrow.gdshader")
const SLAB := preload("res://shaders/fx/slab.gdshader")
const ICE := preload("res://shaders/fx/ice.gdshader")
const CONJURED := preload("res://shaders/fx/conjured.gdshader")
const LIGHTNING := preload("res://shaders/fx/lightning.gdshader")
const CHAIN := preload("res://shaders/fx/chain.gdshader")
const FORGED := preload("res://shaders/fx/hot_links.gdshader")
const WHIRL := preload("res://shaders/fx/whirl_trail.gdshader")
const WAKE := preload("res://shaders/fx/wake.gdshader")
const COIL := preload("res://shaders/fx/coil.gdshader")
const AIM_LINE := preload("res://shaders/fx/aim_line.gdshader")
const LEAF := preload("res://shaders/fx/gold_leaf.gdshader")
const SHADE := preload("res://shaders/fx/shade.gdshader")
const BEAM := preload("res://shaders/fx/light_beam.gdshader")
const WARNING := preload("res://shaders/fx/warning.gdshader")
const RING := preload("res://shaders/fx/light_ring.gdshader")
## The fire shader's flipbooks, a flame and a burst simulated in Blender (art/blender/fire_flipbook.py).
const FIRE_FLIPBOOK := preload("res://textures/fx/fire_flipbook.png")
const FIRE_BURST := preload("res://textures/fx/fire_burst.png")
## The mud the ground is made of, for the slabs torn out of it.
const EARTH := preload("res://textures/polyhaven/brown_mud_03/brown_mud_03_diff_2k.jpg")
const EMIT_ALL := GPUParticles3D.EMIT_FLAG_POSITION | GPUParticles3D.EMIT_FLAG_ROTATION_SCALE \
		| GPUParticles3D.EMIT_FLAG_VELOCITY | GPUParticles3D.EMIT_FLAG_COLOR | GPUParticles3D.EMIT_FLAG_CUSTOM
## Ground marks sit a little above the floor.
const GROUND := 0.05
## Stones and clods thrown up: as dark as the mud they come out of, or they shine like snow in the torchlight.
const ROCK := Color(0.1, 0.082, 0.063)
## Tints dust paler than what blows raise, so a small cloud of it still shows against the mud.
const PALE := Color(2.6, 2.45, 2.25)
const VAPOR := Color(3.0, 2.85, 2.5, 0.8)
## What molten ground glows like, and how long slabs take to sink back and crystals to break (s).
const MAGMA := Color(1.0, 0.42, 0.12)
const SINKING := 0.9
## How many slices a wall of fire is made of.
const FRONT_SLICES := 16
const BREAKING := 0.45
## Particle kinds: the draw shader, how many can live at once, the render priority (higher draws
## later: ground marks are 0 to 1), whether they're sorted back to front, their motion (uniforms of
## fx_particles) and their look (uniforms of the draw shader). Those with a shape (FxShapes) are solid
## pieces of it, moved by fx_tumble. Size, velocity, life, spin and tint come with each particle.
const KINDS := {
	# Flames from a simulated fire, each licking up and burning out; additive, they cool to dull red as they rise.
	&"fire": {"shader": FIRE, "amount": 768, "priority": 4, "sorted": false,
			"motion": {"gravity": Vector3(0.0, 1.8, 0.0), "drag": 1.6, "wander": 1.5}, "look": {}},
	# Round fireballs (the burst at a hand or an impact).
	&"fireball": {"shader": FIRE, "amount": 48, "priority": 5, "sorted": false,
			"motion": {"drag": 3.0}, "look": {"ball": 1.0, "intensity": 1.4}},
	# A wall of flame running outward: big flames that keep pace with it, slow and burn out where it ends.
	&"wave": {"shader": FIRE, "amount": 128, "priority": 5, "sorted": false,
			"motion": {"gravity": Vector3(0.0, 0.8, 0.0), "drag": 4.5}, "look": {"intensity": 0.8, "swell": 0.55, "start_spread": 0.35}},
	# Sooty smoke over fire: dark, glowing warm inside while fresh.
	&"soot": {"shader": SMOKE, "amount": 192, "priority": 3, "sorted": true,
			"motion": {"gravity": Vector3(0.0, 0.5, 0.0), "drag": 0.8, "wander": 0.8}, "look": {}},
	# Smoke from a chimney or a dying fire: grey and thin, spreading as it drifts off, no glow.
	&"smoke": {"shader": SMOKE, "amount": 128, "priority": 3, "sorted": true,
			"motion": {"gravity": Vector3(0.0, 0.3, 0.0), "drag": 0.5, "wander": 0.7},
			"look": {"smoke_color": Color(0.26, 0.25, 0.25), "lit_color": Color(0.46, 0.45, 0.45), "fire_glow": 0.0,
					"density": 0.5, "start_scale": 0.45, "end_scale": 1.9}},
	# Dust kicked up by impacts and feet: earthy, slow to settle, no glow.
	&"dust": {"shader": SMOKE, "amount": 256, "priority": 3, "sorted": true,
			"motion": {"gravity": Vector3(0.0, 0.15, 0.0), "drag": 2.2, "wander": 0.6},
			"look": {"smoke_color": Color(0.25, 0.21, 0.175), "lit_color": Color(0.42, 0.365, 0.31), "fire_glow": 0.0,
					"density": 0.62, "start_scale": 0.5, "end_scale": 1.6}},
	# Cold mist rolling over frost: pale and thin.
	&"mist": {"shader": SMOKE, "amount": 192, "priority": 3, "sorted": true,
			"motion": {"gravity": Vector3(0.0, 0.1, 0.0), "drag": 1.6, "wander": 0.7},
			"look": {"smoke_color": Color(0.42, 0.52, 0.6), "lit_color": Color(0.7, 0.8, 0.88), "fire_glow": 0.0,
					"density": 0.4, "start_scale": 0.6, "end_scale": 1.8}},
	# Shadow smoke: near black with a violet glow inside while fresh.
	&"shadow": {"shader": SMOKE, "amount": 192, "priority": 3, "sorted": true,
			"motion": {"gravity": Vector3(0.0, 0.45, 0.0), "drag": 1.4, "wander": 1.2},
			"look": {"smoke_color": Color(0.012, 0.008, 0.02), "lit_color": Color(0.05, 0.03, 0.075),
					"fire_color": Color(0.42, 0.16, 0.9), "fire_glow": 0.6, "density": 0.68}},
	# Spirit smoke: thin and grey-green, lit from inside while fresh, that hangs over the ground.
	&"spirit": {"shader": SMOKE, "amount": 160, "priority": 3, "sorted": true,
			"motion": {"gravity": Vector3(0.0, 0.25, 0.0), "drag": 1.8, "wander": 1.0},
			"look": {"smoke_color": Color(0.06, 0.1, 0.085), "lit_color": Color(0.17, 0.27, 0.23),
					"fire_color": Color(0.16, 0.75, 0.5), "fire_glow": 0.75, "density": 0.5, "end_scale": 1.9}},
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
	# Leaf: flakes of gold leaf that flutter down, flashing as they turn.
	&"leaf": {"shader": LEAF, "amount": 256, "priority": 6, "sorted": false,
			"motion": {"gravity": Vector3(0.0, -1.3, 0.0), "drag": 1.7, "wander": 3.4}, "look": {}},
	# Debris: solid lumps of rock and earth in the particle's color. An alpha below 1 makes them hot coals.
	&"debris": {"shape": &"rock_a", "shader": CHUNK, "amount": 256, "priority": 2, "sorted": false, "motion": {}, "look": {}},
	# Chips: splinters of bone or wood in the particle's color.
	&"chips": {"shape": &"splinter_a", "shader": CHUNK, "amount": 192, "priority": 2, "sorted": false,
			"motion": {"rest": 0.06, "drag": 0.4}, "look": {"roughness_value": 0.75, "tone": 0.5}},
	# Ice: glassy splinters that fall and lie glittering.
	&"ice": {"shape": &"splinter_b", "shader": CHUNK, "amount": 160, "priority": 2, "sorted": false,
			"motion": {"rest": 0.05, "bounce": 0.4}, "look": {"roughness_value": 0.12, "specular_value": 0.8, "rim_light": 0.9}},
	# Flashes: a big soft light that swells and fades in a moment.
	&"flash": {"shader": GLOW, "amount": 16, "priority": 7, "sorted": false, "motion": {}, "look": {"intensity": 2.0}},
	# Glints: steel or light catching the eye for a moment, a star of thin points.
	&"glint": {"shader": GLOW, "amount": 48, "priority": 7, "sorted": false, "motion": {}, "look": {"intensity": 3.0, "glint": 1.0}},
}

static var _noise: ImageTexture
static var _cells: ImageTexture
static var _current: PowerFx

var _systems: Dictionary[StringName, GPUParticles3D] = {}


## Every material drawn with the fire shader plays its flipbooks.
static func _static_init() -> void:
	FIRE.set_default_texture_parameter(&"flipbook", FIRE_FLIPBOOK)
	FIRE.set_default_texture_parameter(&"burst", FIRE_BURST)
	SLAB.set_default_texture_parameter(&"earth", EARTH)


## Builds the run's effect node and its particle systems ahead of the first power.
static func prepare() -> void:
	node()._warm_up()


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
	var solid := spec.has("shape")
	var process := ShaderMaterial.new()
	process.shader = TUMBLE if solid else PARTICLES
	for key: String in spec["motion"]:
		process.set_shader_parameter(key, spec["motion"][key])
	particles.process_material = process
	var material := ShaderMaterial.new()
	material.shader = spec["shader"]
	material.render_priority = spec["priority"]
	material.set_shader_parameter("noise", _noise)
	for key: String in spec["look"]:
		material.set_shader_parameter(key, spec["look"][key])
	if solid:
		particles.draw_pass_1 = FxShapes.shape(spec["shape"])
		particles.material_override = material
	else:
		var quad := QuadMesh.new()
		quad.material = material
		particles.draw_pass_1 = quad
	add_child(particles)
	return particles


## Draws one of everything the powers use that isn't a particle for a moment, small and just under the
## ground, so its shaders are ready before the first cast.
func _warm_up() -> void:
	var at := Vector3.DOWN * 0.6 + (Game.player.global_position if Game.player else Vector3.ZERO)
	var near := {"start": at, "end": at + Vector3.RIGHT * 0.1, "top": at, "bottom": at + Vector3.RIGHT * 0.1, "width": 0.05, "stray": 0.0}
	var things: Array = []
	for shader: Shader in [SCORCH, CRACKS, FROST, HAZE, SHOCK, SIGIL, BURN, WARNING, RING, ReapingThrustFx.GALE, BloodBondFx.PULSE]:
		things.append(ground(shader, at, Vector3.FORWARD, 0.2, PI, 0))
	for pair: Array in [[&"lightning", LIGHTNING], [&"strip", WAKE], [&"bolt", CONJURED], [&"rock_a", SHADE],
			[&"strip", WHIRL], [&"strip", AIM_LINE], [&"coil", COIL], [&"strip", MeteorRainFx.COMET],
			[&"rock_a", MeteorRainFx.METEOR], [&"strip", BloodBondFx.THREAD], [&"rock_a", BloodBondFx.BLADE], [&"rock_a", WarCryFx.BLADE], [&"rock_a", DeathFx.GHOST], [&"rock_a", LindwormFx.WYRM]]:
		things.append(mesh(FxShapes.shape(pair[0]), pair[1], at, 0, near))
		node_of(things.back()).scale = Vector3.ONE * 0.1
	things.append(front(at, Vector3.FORWARD, 0.2, 0.5))
	var bow := HeroBow.sample()
	add_child(bow)
	bow.global_position = at
	things.append(bow)
	things.append(mesh(FxShapes.shape(&"strip"), HeroBow.STRING_SHADER, at, 0))
	node_of(things.back()).scale = Vector3.ONE * 0.1
	var place: Array[Transform3D] = [Transform3D(Basis.from_scale(Vector3.ONE * 0.1), at)]
	for pair: Array in [[&"slab_a", SLAB], [&"ice_a", ICE], [&"link", CHAIN], [&"link", FORGED], [&"strip", FURROW], [&"wyrm_a", LindwormFx.WYRM]]:
		var shapes: Array[StringName] = [pair[0]]
		things.append(crowd(shapes, pair[1], place, [Color.TRANSPARENT], near))
	free_later(0.3, things)


# --- Particles -------------------------------------------------------------------------------------

## One particle of kind at `at`, size (width, height) m, moving with velocity, living lifetime s,
## turning at spin rad/s, tinted. A solid piece is size.x across, thrown any way up.
func emit(kind: StringName, at: Vector3, size: Vector2, velocity := Vector3.ZERO, lifetime := 1.0, spin := 0.0,
		tint := Color.WHITE) -> void:
	var basis := Basis.from_scale(Vector3(size.x, size.y, 1.0))
	if KINDS[kind].has("shape"):
		basis = Basis(Vector3(randfn(0.0, 1.0), randfn(0.0, 1.0), randfn(0.0, 1.0) + 0.01).normalized(), randf() * TAU).scaled(Vector3.ONE * size.x)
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
		var at := over_ground(center, center + out * radius * randf_range(0.85, 1.1)) + Vector3.UP * randf_range(0.2, 0.6)
		emit(kind, at, Vector2.ONE * randf_range(size.x, size.y), out * speed * randf_range(0.7, 1.2) + Vector3.UP * 0.3,
				randf_range(lifetime.x, lifetime.y), randf_range(-0.8, 0.8), tint)


## Pieces of debris thrown up from at: count of them, size (min, max) m, flying out at speed and up at
## lift; kind is what they are (debris, chips, ice). Most are small, a few big.
func debris(at: Vector3, count: int, size: Vector2, speed: Vector2, lift: Vector2, tint: Color, lifetime := 1.6,
		kind := &"debris") -> void:
	for i in count:
		var velocity := Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU) * randf_range(speed.x, speed.y)
		velocity.y = randf_range(lift.x, lift.y)
		var size_now := lerpf(size.x, size.y, pow(randf(), 1.8))
		emit(kind, at + jitter(0.3) + Vector3.UP * 0.2, Vector2.ONE * size_now, velocity,
				lifetime * randf_range(0.8, 1.2), randf_range(-14.0, 14.0), tint)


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


## A wall of fire (fire_front.gdshader and its params) rolling out over the ground from origin toward
## direction, out to radius m within half_angle radians; the caller moves its "front" and frees it.
func front(origin: Vector3, direction: Vector3, radius: float, half_angle: float, params := {}) -> ShaderMaterial:
	# Its edge runs unevenly, so its mesh reaches a little past where it ends.
	var wall := mesh(_front_mesh(radius + 1.6, minf(half_angle + 0.25, PI)), FRONT, origin + Vector3.UP * GROUND * 2.0, 5, params)
	wall.set_shader_parameter("half_angle", half_angle)
	wall.set_shader_parameter("seed", randf() * 9.0)
	node_of(wall).rotation.y = atan2(-direction.x, -direction.z)
	node_of(wall).extra_cull_margin = 2.0
	return wall


## Flat slices of a disc stacked on each other: UV2.x tells how high in the stack each one is (0..1).
static func _front_mesh(radius: float, half_angle: float) -> ArrayMesh:
	var flat := Fx.flat_mesh(0.0, radius, half_angle, maxi(12, int(half_angle * 14.0))).surface_get_arrays(0)
	var slice: PackedVector3Array = flat[Mesh.ARRAY_VERTEX]
	var vertices := PackedVector3Array()
	var levels := PackedVector2Array()
	for level in FRONT_SLICES:
		vertices.append_array(slice)
		for i in slice.size():
			levels.append(Vector2(float(level) / (FRONT_SLICES - 1), 0.0))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV2] = levels
	var stack := ArrayMesh.new()
	stack.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return stack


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


## Many copies of the kit's shapes (taken in turn) drawn at once with shader: where each stands, and what
## the shader wants to know about it (its INSTANCE_CUSTOM). The material keeps the node that holds them in
## the "node" meta; the caller frees it (see free_later()).
func crowd(shapes: Array[StringName], shader: Shader, places: Array[Transform3D], customs: Array[Color], params := {},
		shadows := false) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("noise", _noise)
	material.set_shader_parameter("cells", _cells)
	for key: String in params:
		material.set_shader_parameter(key, params[key])
	var holder := Node3D.new()
	add_child(holder)
	for k in mini(shapes.size(), places.size()):
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.use_custom_data = true
		many.mesh = FxShapes.shape(shapes[k])
		many.instance_count = ceili(float(places.size() - k) / shapes.size())
		for i in many.instance_count:
			many.set_instance_transform(i, places[i * shapes.size() + k])
			many.set_instance_custom_data(i, customs[i * shapes.size() + k])
		var node := MultiMeshInstance3D.new()
		node.multimesh = many
		node.material_override = material
		node.extra_cull_margin = 3.0
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(node)
	material.set_meta(&"node", holder)
	return material


## Slabs of the ground torn up between from and to m around center: count of them, size (min, max) m
## across, tipped outward by tilt (min, max) radians. They stay for stay s, then sink back. heat lets their
## roots glow like the molten ground they stand in (the material's "heat"; "jolt" shakes them).
func upheaval(center: Vector3, from: float, to: float, count: int, size: Vector2, tilt: Vector2, stay: float,
		heat := 0.0, glow := MAGMA) -> ShaderMaterial:
	var places: Array[Transform3D] = []
	var customs: Array[Color] = []
	var turn := randf() * TAU
	for i in count:
		var angle := turn + (i + randf_range(-0.3, 0.3)) * TAU / count
		var out := Vector3(cos(angle), 0.0, sin(angle))
		var big := randf_range(size.x, size.y)
		var away := randf_range(from, to)
		var basis := Basis(Vector3.UP, -angle + randf_range(-0.4, 0.4)).scaled_local(Vector3(big, big * randf_range(0.8, 1.2),
				big * randf_range(0.75, 1.15)))
		places.append(Transform3D(basis, Vector3(center.x, center.y, center.z) + out * away))
		# The nearest break out first, and stand steepest.
		var share := (away - from) / maxf(to - from, 0.01)
		customs.append(Color(share * 0.06 + randf() * 0.03, lerpf(tilt.y, tilt.x, share) * randf_range(0.8, 1.2), randf(), randf_range(0.6, 1.0)))
	var slabs := crowd(FxShapes.SLABS, SLAB, places, customs, {"age": 0.0, "sink": 0.0, "heat": heat, "glow_color": glow}, true)
	over(stay + SINKING, func(progress: float) -> void:
		var now := progress * (stay + SINKING)
		slabs.set_shader_parameter("age", now)
		slabs.set_shader_parameter("sink", clampf((now - stay) / SINKING, 0.0, 1.0))
	, (slabs.get_meta(&"node") as Node).queue_free)
	return slabs


## Crystals bursting out of the ground where places say, each after its delay (s), that stay for stay s and
## then break. params: ice.gdshader's colors.
func crystals(shapes: Array[StringName], places: Array[Transform3D], delays: Array[float], stay: float, params := {}) -> ShaderMaterial:
	var customs: Array[Color] = []
	for delay in delays:
		customs.append(Color(delay, randf(), randf(), 0.0))
	var ice := crowd(shapes, ICE, places, customs, params, true)
	over(stay + BREAKING, func(progress: float) -> void:
		var now := progress * (stay + BREAKING)
		ice.set_shader_parameter("age", now)
		ice.set_shader_parameter("shatter", clampf((now - stay) / BREAKING, 0.0, 1.0))
	, (ice.get_meta(&"node") as Node).queue_free)
	return ice


## A bolt of lightning from top to bottom that strikes again along a new path at each of times (s, from
## 0 on; the last strike lingers for linger s). params: lightning.gdshader's width, stray, color, intensity.
func lightning(top: Vector3, bottom: Vector3, times: Array[float], linger: float, params := {}) -> void:
	var bolt := mesh(FxShapes.shape(&"lightning"), LIGHTNING, Vector3.ZERO, 7, params)
	bolt.set_shader_parameter("top", top)
	bolt.set_shader_parameter("bottom", bottom)
	node_of(bolt).custom_aabb = AABB(top, Vector3.ZERO).expand(bottom).grow(4.0)
	var length: float = times.back() + linger
	var state := {"strike": -1}
	over(length, func(progress: float) -> void:
		var now := progress * length
		var strike: int = state["strike"]
		while strike + 1 < times.size() and now >= times[strike + 1]:
			strike += 1
		if strike != state["strike"]:
			state["strike"] = strike
			bolt.set_shader_parameter("seed", randf() * 50.0)
		if strike < 0:
			bolt.set_shader_parameter("fade", 1.0)
			return
		var until := times[strike + 1] if strike + 1 < times.size() else length
		bolt.set_shader_parameter("fade", pow((now - times[strike]) / maxf(until - times[strike], 0.001), 1.5))
	, node_of(bolt).queue_free)


## A ribbon in the air from start to end (wake.gdshader's params); the caller frees it.
func wake(start: Vector3, end: Vector3, width: float, priority: int, params := {}) -> ShaderMaterial:
	var ribbon := mesh(FxShapes.shape(&"strip"), WAKE, Vector3.ZERO, priority, params)
	ribbon.set_shader_parameter("width", width)
	ribbon.set_shader_parameter("seed", randf() * 9.0)
	stretch(ribbon, start, end)
	return ribbon


## Lays a wake() (or a chain) from start to end.
func stretch(ribbon: ShaderMaterial, start: Vector3, end: Vector3) -> void:
	ribbon.set_shader_parameter("start", start)
	ribbon.set_shader_parameter("end", end)
	var node: Node = ribbon.get_meta(&"node")
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).custom_aabb = AABB(start, Vector3.ZERO).expand(end).grow(1.5)


## Two ribbons of light wound about the way of something that flies from start for span m at speed m/s (coil.gdshader;
## params: its look). They wind on behind it, open and fray away, and free themselves.
func coil(start: Vector3, way: Vector3, span: float, speed: float, params := {}) -> void:
	var ribbons := mesh(FxShapes.shape(&"coil"), COIL, Vector3.ZERO, 6, {"start": start, "way": way, "span": span, "speed": speed, "seed": randf()})
	for key: String in params:
		ribbons.set_shader_parameter(key, params[key])
	node_of(ribbons).custom_aabb = AABB(start, Vector3.ZERO).expand(start + way * span).grow(1.0)
	var seconds := span / speed + float(params.get("lasting", 0.7))
	over(seconds, func(progress: float) -> void:
		ribbons.set_shader_parameter("flown", progress * seconds * speed)
	, node_of(ribbons).queue_free)


## A ring of wind opening to radius (m) about an axis along way, over seconds: the air bent, and a ring of vapor.
func wind_ring(at: Vector3, way: Vector3, radius: float, seconds: float, color: Color) -> void:
	var ring := mesh(Fx.flat_mesh(0.0, radius + 0.5, PI, 40), SHOCK, at, 0, {"radius": 0.1, "width": 0.4, "strength": 0.05, "amount": 1.0,
			"color": color, "brightness": 0.4, "ragged": 0.1})
	var up := way.normalized()
	var side := up.cross(Vector3.UP if absf(up.y) < 0.95 else Vector3.RIGHT).normalized()
	node_of(ring).global_basis = Basis(side, up, side.cross(up))
	var tween := create_tween().set_parallel()
	tween.tween_property(ring, "shader_parameter/radius", radius, seconds).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tween.tween_property(ring, "shader_parameter/amount", 0.0, seconds).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(node_of(ring).queue_free)
	for i in 12:
		var spoke := side.rotated(up, (i + randf_range(-0.3, 0.3)) * TAU / 12.0)
		emit(&"dust", at + spoke * radius * 0.3, Vector2.ONE * radius * randf_range(0.3, 0.45), spoke * radius * 3.2 + way * 1.2,
				seconds * randf_range(1.5, 2.2), randf_range(-2.0, 2.0), VAPOR)


## Light gathering into a moving point before a blow: for seconds, streaks of kind and a glow drawn in from
## radius m around where at() says it is, in color, swelling to energy.
func gather(at: Callable, radius: float, seconds: float, kind: StringName, color: Color, energy: float) -> void:
	var lamp := light(at.call(), color, 0.0, radius * 3.5)
	over(seconds, func(progress: float) -> void:
		# (Whoever it gathers into may be gone before it's done.)
		if not at.is_valid():
			return
		var point: Vector3 = at.call()
		lamp.global_position = point
		lamp.light_energy = energy * progress * progress
		for i in 2:
			var from := Vector3(randfn(0.0, 1.0), randfn(0.0, 0.7), randfn(0.0, 1.0)).normalized() * radius * randf_range(0.5, 1.0)
			var left := maxf(seconds * (1.0 - progress), 0.05)
			emit_streak(kind, point + from, 0.04, 0.16, -from / (left + 0.05), left + 0.05, color if kind == &"wisps" else Color.WHITE)
	, lamp.queue_free)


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
	if material.get_shader_parameter(parameter) == null:
		# A tween needs a value to start from: the shader's own default (none is known without a screen).
		var start: Variant = RenderingServer.shader_get_parameter_default(material.shader.get_rid(), parameter)
		material.set_shader_parameter(parameter, start if start != null else 0.0)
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
	return over_ground(origin, point)


## point, as high above the ground there as origin is above its own.
static func over_ground(origin: Vector3, point: Vector3) -> Vector3:
	var height := Game.ground_height(point) + maxf(origin.y - Game.ground_height(origin), 0.0)
	return Vector3(point.x, height, point.z)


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
		# It may have died and be gone by now.
		var standing: bool = is_instance_valid(entry["enemy"]) and (entry["enemy"] as Enemy).is_alive
		reached.append((entry["enemy"] as Enemy).global_position if standing else entry["at"])
	return reached
