class_name GameMap
extends Node3D
## A map built from the layout file its Blender script writes (art/blender/ash_fortress.py): the
## colliders, the lava, the exit sites, the start, the fire lights, and the scanned rocks and props
## it scatters (Poly Haven, CC0); the model is a child in the map's scene. Lava burns everyone standing in it, the player,
## the horde and bosses alike, but not on a bridge. How high the ground is comes from the layout's heights (GroundField).
## The map also bakes the navigation mesh enemies find their way with: around walls and up the stairs, down over the
## edges of terraces and, for those that climb, up their sides.
## Main puts the player at the start and gives the playable size to the spawner; the director opens
## its exit gates at the exit sites.

## Colliders go on physics layer 1, which the player, the enemies and the spawner's free-point check see.
const WORLD_LAYER := 1
## Lava burns every this many seconds.
const LAVA_TICK := 0.25
## Around the hero, the lava sends up embers and wisps of smoke: this many tries a frame to find a
## lava spot within LAVA_AMBIENCE_REACH (m), each with these chances.
const LAVA_AMBIENCE_TRIES := 3
const LAVA_AMBIENCE_REACH := 16.0
const LAVA_EMBER_CHANCE := 0.12
const LAVA_SMOKE_CHANCE := 0.025
const LAVA_SMOKE := Color(0.32, 0.2, 0.16, 0.5)
## Smoke rising from the chimneys and the battlefield's craters, and the craters' glowing embers, within
## this distance of the hero (m); seconds between puffs.
const SMOKE_REACH := 40.0
const SMOKE_INTERVAL := 0.45
## Ash falling over the hero: how many flakes, and the box around the hero they drift down through.
const ASH_FLAKES := 280
const ASH_BOX := Vector3(26.0, 9.0, 20.0)
## Flakes nearer the camera than the first can't be seen; from the second on (m) they are whole.
const ASH_NEAR := Vector2(6.0, 12.0)
## Share of their max health lava burns each second: the player's, an enemy's, an elite's, a boss's.
const LAVA_PLAYER_SHARE := 0.1
const LAVA_ENEMY_SHARE := 0.35
const LAVA_ELITE_SHARE := 0.06
const LAVA_BOSS_SHARE := 0.02
## Enemies keep burning this long after they step out of the lava (s).
const LAVA_AFTERBURN := 1.0
## The lava grid reaches this far past the playable edge (cracks run under the walls).
const LAVA_MARGIN := 3.0
## Fire lights by kind (the layout lists where they are; the lava's own follow it, LAVA_LIGHT_STEP m apart and
## LAVA_LIGHT_HEIGHT m over it). haze: how brightly the air about one glows. Those farther than LIGHT_REACH m from the
## camera go out over LIGHT_FADE m.
const LIGHTS := {
	"lava": {"color": Color(1.0, 0.3, 0.07), "energy": 3.0, "range": 7.5, "haze": 1.2},
	"forge": {"color": Color(1.0, 0.56, 0.26), "energy": 6.0, "range": 13.0, "haze": 1.5},
	"keep": {"color": Color(1.0, 0.56, 0.26), "energy": 6.0, "range": 13.0, "haze": 1.5},
	"sea": {"color": Color(1.0, 0.3, 0.08), "energy": 4.0, "range": 40.0, "haze": 1.0},
	"pit": {"color": Color(1.0, 0.55, 0.25), "energy": 5.5, "range": 11.0, "haze": 1.5},
	"torch": {"color": Color(1.0, 0.58, 0.28), "energy": 5.5, "range": 11.0, "haze": 2.0},
}
const LAVA_LIGHT_STEP := 5.0
const LAVA_LIGHT_HEIGHT := 0.8
const LIGHT_REACH := 46.0
const LIGHT_FADE := 8.0
## The fires nearest to the hero (this many, within SHADOW_REACH m) cast shadows; they come and go over SHADOW_FADE s.
const SHADOWED := 2
const SHADOW_REACH := 15.0
const SHADOW_FADE := 0.6
## The scanned rocks the layout scatters, lightened by art/blender/scan_props.py. They are drawn
## darker, like the fortress's basalt, in squares SCATTER_CELL m across, so only the squares near
## the camera are drawn.
const SCATTER_MODELS := {
	"rock_07": "res://models/polyhaven/rock_07/rock_07_scatter.gltf",
	"rock_09": "res://models/polyhaven/rock_09/rock_09_scatter.gltf",
	"boulder_01": "res://models/polyhaven/boulder_01/boulder_01_scatter.gltf",
	"pebble": "res://models/polyhaven/rock_09/rock_09_pebble.gltf",
}
const ROCK_TINT := Color(0.72, 0.68, 0.64)
## The scans' own roughness makes the rocks look wet; this dry one takes its place.
const ROCK_ROUGHNESS := 0.88
const SCATTER_CELL := 24.0
## The props the layout places.
const PROP_MODELS := {
	"wooden_crate_01": "res://models/polyhaven/wooden_crate_01/wooden_crate_01_1k.gltf",
	"wooden_barrels_01": "res://models/polyhaven/wooden_barrels_01/wooden_barrels_01_1k.gltf",
	"large_iron_gate": "res://models/polyhaven/large_iron_gate/large_iron_gate_1k.gltf",
	"stone_fire_pit": "res://models/polyhaven/stone_fire_pit/stone_fire_pit_1k.gltf",
	"dead_tree_trunk": "res://models/polyhaven/dead_tree_trunk/dead_tree_trunk_scatter.gltf",
	"wooden_crate_02": "res://models/polyhaven/wooden_crate_02/wooden_crate_02_1k.gltf",
	"wine_barrel_01": "res://models/polyhaven/wine_barrel_01/wine_barrel_01_1k.gltf",
	"wooden_bucket_01": "res://models/polyhaven/wooden_bucket_01/wooden_bucket_01_1k.gltf",
	"large_castle_door": "res://models/polyhaven/large_castle_door/large_castle_door_light.gltf",
	"statue_base": "res://models/polyhaven/gothic_statue/statue_base.gltf",
	"statue_top": "res://models/polyhaven/gothic_statue/statue_top.gltf",
}
## Props of scanned stone and wood sooted down to the fortress around them.
const SOOTED := {"large_castle_door": Color(0.62, 0.56, 0.52), "statue_base": Color(0.72, 0.68, 0.65), "statue_top": Color(0.72, 0.68, 0.65)}
const WOODEN_PROPS: Array[String] = ["wooden_crate_01", "wooden_barrels_01", "wooden_crate_02", "wine_barrel_01", "wooden_bucket_01"]
## The camp's and the ruins' pieces (art/blender/camp_kit.py, ruins_kit.py) name what each part is made
## of; these are the surfaces.
const KIT_SURFACES := {
	"canvas": preload("res://materials/camp/canvas.tres"),
	"planks": preload("res://materials/camp/planks.tres"),
	"timber": preload("res://materials/camp/timber.tres"),
	"iron": preload("res://materials/camp/iron.tres"),
	"rope": preload("res://materials/camp/rope.tres"),
	"leather": preload("res://materials/camp/leather.tres"),
	"sack": preload("res://materials/camp/sack.tres"),
	"bone": preload("res://materials/camp/bone.tres"),
	"stone": preload("res://materials/camp/stone.tres"),
	"earth": preload("res://materials/camp/earth.tres"),
	"soil": preload("res://materials/camp/soil.tres"),
	"coals": preload("res://materials/camp/coals.tres"),
	"flame": preload("res://materials/camp/flame.tres"),
}
## Pieces lying lower than this (m) cast no shadow (bones, lost swords, bedrolls), nor do those that hold a flame:
## it would throw theirs, huge, over the ground.
const LOW_PIECE := 0.35
const FLAME_HOLDERS: Array[String] = ["ruins/sconce"]
## The fort kit's pale stone (art/blender/fort_kit.py), sooted down to the fortress's.
const FORT_TINT := Color(0.5, 0.46, 0.44)
## Seconds between the flames rising from each burning fire pit, and from each wall torch, forge and the
## altar. Those farther than TORCH_REACH m from the hero don't burn (no one sees them).
const PIT_FLAME_INTERVAL := 0.09
const TORCH_FLAME_INTERVAL := 0.07
const TORCH_REACH := 32.0
## Navigation: the agent's size, a little more than a skeleton's body (whole multiples of the
## navigation map's 0.25 m cells).
const AGENT_RADIUS := 0.5
const AGENT_HEIGHT := 2.0
## Two cells: with one, the slope of the stairs counts as a row of ledges.
const AGENT_CLIMB := 0.5
## Every so many metres along a terrace's side is a way down it, and one up it for those that climb. A way's layers, and
## what it costs them (as many metres' walk) to jump down or to climb.
const SIDE_STEP := 2.5
const WALK_LAYER := 1
const CLIMB_LAYER := 2
const DROP_COST := 1.5
const CLIMB_COST := 5.0

## Written by the map's Blender script.
@export var layout: JSON

## Where the player starts.
var start := Vector3.ZERO
## The playable area: -playable_half_size..playable_half_size on x and z, inside the outer walls.
var playable_half_size := 60.0
## Where exit gates open.
var exits: Array[Vector3] = []
## The layout's breakable props (crates, barrels, urns); BreakableManager puts them up.
var breakable_props: Array[Dictionary] = []
## Where treasure always lies: up on the heights.
var treasures: Array[Vector3] = []
var lava: LavaField
## How high it is where.
var ground: GroundField

var _bodies: Node3D
## The ways up and down the sides of terraces (_link_sides()).
var _ways: Node3D
var _scenery: Node3D
## Where fire pits burn.
var _pits: Array[Vector3] = []
var _pit_timer := 0.0
## Where the wall torches, the forges and the altar burn; w is the flame's size, a torch's being 1.
var _torches: Array[Vector4] = []
var _torch_timer := 0.0
var _smokes: Array[Vector3] = []
## Crater beds: center (x, y, z) and radius in w.
var _embers: Array[Vector4] = []
var _smoke_timer := 0.0
var _ash: GPUParticles3D
var _region: NavigationRegion3D
var _navigation_ready := false
var _lava_timer := 0.0
var _lights: Array[OmniLight3D] = []
var _light_energy := PackedFloat32Array()
## The lights whose fire can cast shadows.
var _fires: Array[OmniLight3D] = []
var _time := 0.0


func _ready() -> void:
	var data: Dictionary = layout.data
	start = _vector3(data["start"])
	playable_half_size = float(data["playable_half_size"])
	for site: Array in data["exits"]:
		exits.append(_vector3(site))
	for at: Array in data.get("treasures", []):
		treasures.append(_vector3(at))
	lava = LavaField.new(playable_half_size + LAVA_MARGIN, data["lava_cracks"], data["lava_rings"], data["bridges"])
	ground = GroundField.new(playable_half_size + LAVA_MARGIN, data.get("heights", {}))
	_drape_marks(playable_half_size + LAVA_MARGIN)
	_bodies = Node3D.new()
	_bodies.name = "Colliders"
	add_child(_bodies)
	for entry: Dictionary in data["colliders"]:
		_add_collider(entry)
	for solid: Dictionary in ground.ledges():
		_add_ledge(solid["points"])
	for entry: Dictionary in data["lights"]:
		if entry["kind"] != "lava":
			_add_light(entry["kind"], _vector3(entry["at"]))
	_light_lava(data["lava_cracks"], data["lava_rings"])
	for at in ground.along_river(LAVA_LIGHT_STEP):
		_add_light("lava", at + Vector3.UP * LAVA_LIGHT_HEIGHT)
	_scenery = Node3D.new()
	_scenery.name = "Scenery"
	add_child(_scenery)
	_scatter_rocks(data.get("scatter", {}))
	_place_props(data.get("props", []))
	for at: Array in data.get("flames", []):
		_torches.append(Vector4(float(at[0]), float(at[1]), float(at[2]), float(at[3])))
	for at: Array in data.get("smokes", []):
		_smokes.append(_vector3(at))
	for bed: Array in data.get("embers", []):
		_embers.append(Vector4(float(bed[0]), float(bed[1]), float(bed[2]), float(bed[3])))
	_ash = _make_ash()
	add_child(_ash)
	_bake_navigation()


func _exit_tree() -> void:
	RenderingServer.global_shader_parameter_set("ground_half_size", 0.0)


func _process(delta: float) -> void:
	_time += delta
	for i in _lights.size():
		var phase := _time * 6.0 + i * 11.3
		_lights[i].light_energy = _light_energy[i] * (0.9 + 0.07 * sin(phase) + 0.04 * sin(phase * 2.7 + 1.3))
	_cast_shadows(delta)
	_pit_timer -= delta
	if _pit_timer <= 0.0 and not _pits.is_empty() and Game.world:
		_pit_timer = PIT_FLAME_INTERVAL
		var fx := PowerFx.node()
		for at in _pits:
			var size := randf_range(0.75, 1.1)
			fx.emit(&"fire", at + PowerFx.jitter(0.3) + Vector3.UP * 0.15, Vector2(size, size * 1.3), Vector3.UP * 0.4,
					randf_range(0.5, 0.8), randf_range(-0.4, 0.4))
			if randf() < 0.3:
				fx.emit_streak(&"embers", at + Vector3.UP * 0.6, 0.03, 0.12, Vector3.UP * randf_range(1.5, 3.0) + PowerFx.jitter(0.6),
						randf_range(0.8, 1.6))
	_torch_timer -= delta
	if _torch_timer <= 0.0 and Game.world and Game.player:
		_torch_timer = TORCH_FLAME_INTERVAL
		var fx := PowerFx.node()
		var hero := Game.player.global_position
		for torch in _torches:
			var at := Vector3(torch.x, torch.y, torch.z)
			if at.distance_squared_to(hero) > TORCH_REACH * TORCH_REACH:
				continue
			var size := randf_range(0.45, 0.65) * torch.w
			fx.emit(&"fire", at + PowerFx.jitter(0.05 + 0.3 * (torch.w - 1.0)), Vector2(size, size * 1.4), Vector3.UP * 0.3, randf_range(0.3, 0.45),
					randf_range(-0.4, 0.4))
			if randf() < 0.15:
				fx.emit_streak(&"embers", at + Vector3.UP * 0.3, 0.025, 0.1, Vector3.UP * randf_range(1.0, 2.5) + PowerFx.jitter(0.4),
						randf_range(0.6, 1.2))
	_lava_ambience()
	_smoke_and_embers(delta)
	if Game.player and _ash:
		_ash.global_position = Game.player.global_position + Vector3.UP * ASH_BOX.y


## Chimneys and the battlefield's fires send up smoke, and embers glow up out of its craters.
func _smoke_and_embers(delta: float) -> void:
	_smoke_timer -= delta
	if Game.world == null or Game.player == null or _smoke_timer > 0.0:
		return
	_smoke_timer = SMOKE_INTERVAL
	var fx := PowerFx.node()
	var hero := Game.player.global_position
	for at in _smokes:
		if at.distance_squared_to(hero) > SMOKE_REACH * SMOKE_REACH:
			continue
		fx.emit(&"smoke", at + PowerFx.jitter(0.25), Vector2.ONE * randf_range(1.5, 2.3), Vector3.UP * randf_range(1.0, 1.6)
				+ Vector3(0.35, 0.0, 0.1), randf_range(3.5, 5.0), randf_range(-0.4, 0.4))
	for bed in _embers:
		var center := Vector3(bed.x, bed.y, bed.z)
		if center.distance_squared_to(hero) > SMOKE_REACH * SMOKE_REACH:
			continue
		for i in 2:
			var at := center + Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU) * randf() * bed.w * 0.7
			fx.emit_streak(&"embers", at, 0.03, 0.12, Vector3.UP * randf_range(1.0, 2.5) + PowerFx.jitter(0.4),
					randf_range(0.8, 1.6))
		if randf() < 0.5:
			fx.emit(&"smoke", center + Vector3.UP * 0.3 + PowerFx.jitter(0.3), Vector2.ONE * randf_range(0.6, 0.9) * bed.w, Vector3.UP * 0.8
					+ Vector3(0.25, 0.0, 0.1), randf_range(2.5, 4.0), randf_range(-0.4, 0.4))


## Grey ash drifting down through the air around the hero, a few flakes still glowing.
func _make_ash() -> GPUParticles3D:
	var ash := GPUParticles3D.new()
	ash.name = "Ash"
	ash.amount = ASH_FLAKES
	ash.lifetime = 12.0
	ash.preprocess = 12.0
	ash.local_coords = false
	ash.visibility_aabb = AABB(-ASH_BOX * 1.5, ASH_BOX * 3.0)
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process.emission_box_extents = Vector3(ASH_BOX.x, 0.5, ASH_BOX.z)
	process.direction = Vector3(0.3, -1.0, 0.1)
	process.spread = 25.0
	process.initial_velocity_min = 0.4
	process.initial_velocity_max = 0.9
	process.gravity = Vector3(0.08, -0.15, 0.03)
	process.turbulence_enabled = true
	process.turbulence_noise_strength = 0.4
	process.turbulence_noise_scale = 6.0
	process.scale_min = 0.6
	process.scale_max = 1.4
	var colors := Gradient.new()
	colors.set_color(0, Color(0.13, 0.12, 0.12, 0.0))
	colors.add_point(0.15, Color(0.13, 0.12, 0.12, 0.8))
	colors.add_point(0.85, Color(0.12, 0.11, 0.11, 0.8))
	colors.set_color(colors.get_point_count() - 1, Color(0.1, 0.1, 0.1, 0.0))
	var ramp := GradientTexture1D.new()
	ramp.gradient = colors
	process.color_ramp = ramp
	ash.process_material = process
	var flake := QuadMesh.new()
	flake.size = Vector2.ONE * 0.07
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.vertex_color_use_as_albedo = true
	var dot := GradientTexture2D.new()
	dot.fill = GradientTexture2D.FILL_RADIAL
	dot.fill_from = Vector2(0.5, 0.5)
	dot.fill_to = Vector2(0.5, 0.0)
	var falloff := Gradient.new()
	falloff.set_color(0, Color.WHITE)
	falloff.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	dot.gradient = falloff
	material.albedo_texture = dot
	# One drifting right past the camera would be a big bright ball.
	material.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	material.distance_fade_min_distance = ASH_NEAR.x
	material.distance_fade_max_distance = ASH_NEAR.y
	flake.material = material
	ash.draw_pass_1 = flake
	ash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return ash


## Embers drift up off the lava near the hero, and now and then a wisp of smoke.
func _lava_ambience() -> void:
	if Game.world == null or Game.player == null or lava == null:
		return
	var fx := PowerFx.node()
	var hero := Game.player.global_position
	for i in LAVA_AMBIENCE_TRIES:
		var at := hero + Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU) * randf_range(2.0, LAVA_AMBIENCE_REACH)
		if not is_lava(at):
			continue
		at = ground.on_ground(at)
		if randf() < LAVA_EMBER_CHANCE:
			fx.emit_streak(&"embers", at + Vector3.UP * 0.1, 0.03, 0.12, Vector3.UP * randf_range(1.0, 2.8) + PowerFx.jitter(0.5),
					randf_range(1.0, 2.0))
		if randf() < LAVA_SMOKE_CHANCE:
			fx.emit(&"soot", at + Vector3.UP * 0.4, Vector2.ONE * randf_range(1.2, 2.0), Vector3.UP * randf_range(0.6, 1.1),
					randf_range(2.0, 3.0), randf_range(-0.4, 0.4), LAVA_SMOKE)


func _physics_process(delta: float) -> void:
	_lava_timer -= delta
	if _lava_timer > 0.0:
		return
	_lava_timer += LAVA_TICK
	_burn_in_lava()


## The ash hangs in the air (Stolen Time), or falls on.
func hold_still(still: bool) -> void:
	_ash.speed_scale = 0.0 if still else 1.0


func is_lava(at: Vector3) -> bool:
	return lava != null and (lava.is_lava(at) or ground.is_melt(at))


## True once the navigation mesh is baked and paths can be found.
func navigation_ready() -> bool:
	return _navigation_ready


## The way from one point to another around the walls: from, then the corners to turn at, then to. climbs: for one who can
## climb a terrace's side. Empty while the navigation mesh is still baking.
func find_path(from: Vector3, to: Vector3, climbs := false) -> PackedVector3Array:
	if not _navigation_ready:
		return PackedVector3Array()
	return NavigationServer3D.map_get_path(get_world_3d().navigation_map, from, to, true, WALK_LAYER | CLIMB_LAYER if climbs else WALK_LAYER)


## Lava burns whoever stands in it: the player (unless they leap or dash over it) and every enemy
## that isn't shielded by the boss ring.
func _burn_in_lava() -> void:
	var player := Game.player
	if player and not player.is_airborne() and is_lava(player.global_position):
		player.take_damage(player.max_health * LAVA_PLAYER_SHARE * LAVA_TICK, true)
	for enemy in Game.enemies:
		if is_lava(enemy.global_position):
			var share := LAVA_BOSS_SHARE if enemy is Boss else LAVA_ELITE_SHARE if enemy is Elite else LAVA_ENEMY_SHARE
			enemy.apply_burn(enemy.max_health * share, LAVA_AFTERBURN)


func _add_collider(entry: Dictionary) -> void:
	var shape: Shape3D
	var yaw := 0.0
	if entry.has("box"):
		var box := BoxShape3D.new()
		box.size = _vector3(entry["box"])
		shape = box
		yaw = float(entry["yaw"])
	else:
		var size: Array = entry["cylinder"]
		var cylinder := CylinderShape3D.new()
		cylinder.radius = float(size[0])
		cylinder.height = float(size[1])
		shape = cylinder
	var body := StaticBody3D.new()
	body.collision_layer = WORLD_LAYER
	body.collision_mask = 0
	body.transform = Transform3D(Basis(Vector3.UP, yaw), _vector3(entry["at"]))
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	_bodies.add_child(body)


## One solid of a terrace's side or a flight of stairs.
func _add_ledge(points: PackedVector3Array) -> void:
	var shape := ConvexPolygonShape3D.new()
	shape.points = points
	var body := StaticBody3D.new()
	body.collision_layer = GroundField.LEDGE_LAYER
	body.collision_mask = 0
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	_bodies.add_child(body)


## Lets everything drawn on the ground follow its ups and downs (shaders/fx/on_ground.gdshaderinc).
func _drape_marks(half_size: float) -> void:
	RenderingServer.global_shader_parameter_set("ground_heights", ImageTexture.create_from_image(ground.picture()))
	RenderingServer.global_shader_parameter_set("ground_half_size", half_size)


## The scanned rocks, one MultiMesh per kind and square of the map.
func _scatter_rocks(scatter: Dictionary) -> void:
	for kind: String in scatter:
		var source := _scan_mesh(SCATTER_MODELS[kind])
		var cells := {}
		for entry: Array in scatter[kind]:
			var cell := Vector2i(floori(float(entry[0]) / SCATTER_CELL), floori(float(entry[2]) / SCATTER_CELL))
			if not cells.has(cell):
				cells[cell] = []
			cells[cell].append(entry)
		for cell: Vector2i in cells:
			var entries: Array = cells[cell]
			var multimesh := MultiMesh.new()
			multimesh.transform_format = MultiMesh.TRANSFORM_3D
			multimesh.mesh = source["mesh"]
			multimesh.instance_count = entries.size()
			for i in entries.size():
				var entry: Array = entries[i]
				var size := float(entry[6])
				var turn := Basis.from_euler(Vector3(float(entry[4]), float(entry[3]), float(entry[5])))
				var shape := Basis.from_scale(Vector3(size, size * float(entry[7]), size))
				multimesh.set_instance_transform(i, Transform3D(turn * shape, _vector3(entry)))
			var node := MultiMeshInstance3D.new()
			node.name = "%s_%d_%d" % [kind, cell.x, cell.y]
			node.multimesh = multimesh
			node.material_override = source["material"]
			node.cast_shadow = (GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if kind == "pebble"
					else GeometryInstance3D.SHADOW_CASTING_SETTING_ON)
			_scenery.add_child(node)


## A scanned model's mesh, and a darker copy of its material.
func _scan_mesh(path: String) -> Dictionary:
	var scene := (load(path) as PackedScene).instantiate()
	var mesh := (scene.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
	var material := mesh.surface_get_material(0).duplicate() as BaseMaterial3D
	material.albedo_color = ROCK_TINT
	material.roughness_texture = null
	material.roughness = ROCK_ROUGHNESS
	scene.free()
	return {"mesh": mesh, "material": material}


func _place_props(props: Array) -> void:
	for entry: Dictionary in props:
		if entry.get("breakable", false):
			breakable_props.append(entry)
			continue
		var node := make_piece(entry["model"])
		node.position = _vector3(entry["at"])
		node.rotation.y = float(entry["yaw"])
		var size: Variant = entry["scale"]
		node.scale = _vector3(size) if size is Array else Vector3.ONE * float(size)
		if entry.get("holds_flame", false):
			_drop_shadow(node)
		_scenery.add_child(node)
		if entry["fire"]:
			_pits.append(node.position)


## A piece that stands on a map (a name in PROP_MODELS or a path under res://models/), with the surfaces it wears
## here.
static func make_piece(model: String) -> Node3D:
	var node := (load(PROP_MODELS.get(model, "res://models/%s.gltf" % model)) as PackedScene).instantiate() as Node3D
	if model.begins_with("camp/") or model.begins_with("ruins/"):
		_dress(node)
		if model in FLAME_HOLDERS:
			_drop_shadow(node)
	elif model.begins_with("fort/"):
		PropLook.tint(node, FORT_TINT)
	elif model in WOODEN_PROPS:
		PropLook.tint(node, PropLook.wood_tint(model))
	elif SOOTED.has(model):
		PropLook.tint(node, SOOTED[model])
		_dress(node, false)
	return node


## What holds a flame would lay a slab of shadow round its own foot.
static func _drop_shadow(node: Node3D) -> void:
	for mesh: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Gives every part of a piece of the camp or the ruins the surface it names; all of them must (a scan
## has its own materials beside the kit's).
static func _dress(node: Node3D, all := true) -> void:
	for mesh: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		for surface in mesh.mesh.get_surface_count():
			var name := mesh.mesh.surface_get_material(surface).resource_name
			if all or KIT_SURFACES.has(name):
				mesh.set_surface_override_material(surface, KIT_SURFACES[name])
		if mesh.get_aabb().size.y < LOW_PIECE:
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _add_light(kind: String, at: Vector3) -> void:
	var look: Dictionary = LIGHTS.get(kind, LIGHTS["lava"])
	var light := OmniLight3D.new()
	light.position = at
	light.light_color = look["color"]
	light.light_energy = look["energy"]
	light.omni_range = look["range"]
	light.omni_attenuation = 1.4
	light.light_volumetric_fog_energy = look["haze"]
	light.distance_fade_enabled = true
	light.distance_fade_begin = LIGHT_REACH
	light.distance_fade_length = LIGHT_FADE
	light.shadow_enabled = false
	light.shadow_opacity = 0.0
	add_child(light)
	_lights.append(light)
	_light_energy.append(look["energy"])
	if kind != "lava" and kind != "sea":
		_fires.append(light)


## The lava lights what stands beside it, all along its way but not on its bridges.
func _light_lava(cracks: Array, rings: Array) -> void:
	var places: Array[Vector2] = []
	for crack: Dictionary in cracks:
		var points: Array = crack["points"]
		var left := LAVA_LIGHT_STEP * 0.5
		for i in points.size() - 1:
			var from := Vector2(float(points[i][0]), float(points[i][1]))
			var to := Vector2(float(points[i + 1][0]), float(points[i + 1][1]))
			while left < from.distance_to(to):
				places.append(from.move_toward(to, left))
				left += LAVA_LIGHT_STEP
			left -= from.distance_to(to)
	for ring: Dictionary in rings:
		var center := Vector2(float(ring["center"][0]), float(ring["center"][1]))
		var count := roundi(TAU * float(ring["radius"]) / LAVA_LIGHT_STEP)
		for i in count:
			places.append(center + Vector2.RIGHT.rotated(TAU * i / count) * float(ring["radius"]))
	for place in places:
		var at := Vector3(place.x, LAVA_LIGHT_HEIGHT, place.y)
		if lava.is_lava(at):
			_add_light("lava", at)


## The fires nearest to the hero cast shadows.
func _cast_shadows(delta: float) -> void:
	if Game.player == null:
		return
	var hero := Game.player.global_position
	var near := _fires.filter(func(fire: OmniLight3D) -> bool: return fire.global_position.distance_squared_to(hero) < SHADOW_REACH * SHADOW_REACH)
	near.sort_custom(func(a: OmniLight3D, b: OmniLight3D) -> bool:
		return a.global_position.distance_squared_to(hero) < b.global_position.distance_squared_to(hero))
	for fire in _fires:
		var place := near.find(fire)
		var goal := 1.0 if place >= 0 and place < SHADOWED and Settings.graphics != Picture.Level.FAST else 0.0
		if fire.shadow_opacity != goal:
			fire.shadow_opacity = move_toward(fire.shadow_opacity, goal, delta / SHADOW_FADE)
			fire.shadow_enabled = fire.shadow_opacity > 0.0


## Bakes the navigation mesh on a worker thread from the colliders and the ground. The ground has no
## collider (characters know by themselves how high it is), so its faces are added by hand. The lava river is left out:
## the horde goes over its bridges.
func _bake_navigation() -> void:
	var mesh := NavigationMesh.new()
	mesh.agent_radius = AGENT_RADIUS
	mesh.agent_height = AGENT_HEIGHT
	mesh.agent_max_climb = AGENT_CLIMB
	mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	mesh.geometry_collision_mask = WORLD_LAYER
	var edge := playable_half_size + 1.0
	mesh.filter_baking_aabb = AABB(Vector3(-edge, -1.0, -edge), Vector3(edge * 2.0, 12.0, edge * 2.0))
	var source := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(mesh, source, _bodies)
	# Two triangles wound the way the baker takes as facing up.
	var corners := [Vector3(-edge, 0.0, -edge), Vector3(edge, 0.0, -edge), Vector3(edge, 0.0, edge), Vector3(-edge, 0.0, edge)]
	source.add_faces(PackedVector3Array([corners[0], corners[1], corners[2], corners[0], corners[2], corners[3]]),
			Transform3D.IDENTITY)
	if not ground.tops.is_empty():
		source.add_faces(ground.faces(), Transform3D.IDENTITY)
	for stretch in ground.melt():
		source.add_projected_obstruction(stretch, -1.0, 1.3, false)
	for cheek in ground.cheeks():
		source.add_projected_obstruction(cheek["ring"], cheek["low"], cheek["high"] - cheek["low"], false)
	_link_sides()
	_region = NavigationRegion3D.new()
	_region.name = "Navigation"
	add_child(_region)
	# The region's polygons are built in one go on the map's next update instead of in the background
	# over real time, so the way around walls is there a set number of frames after the bake, at any
	# frame rate (the headless tests run far faster than real time).
	NavigationServer3D.region_set_use_async_iterations(_region.get_rid(), false)
	NavigationServer3D.bake_from_source_geometry_data_async(mesh, source, _on_navigation_baked.bind(mesh))


## The ways down the sides of terraces, for everyone, and up them for those that climb.
func _link_sides() -> void:
	_ways = Node3D.new()
	_ways.name = "Ways"
	add_child(_ways)
	for side in ground.sides(SIDE_STEP):
		_link(side["high"], side["low"], WALK_LAYER, DROP_COST)
		# Two levels at once are too high to climb.
		if side["high"].y - side["low"].y <= GroundField.VAULT:
			_link(side["low"], side["high"], CLIMB_LAYER, CLIMB_COST)


func _link(from: Vector3, to: Vector3, layers: int, cost: float) -> void:
	var link := NavigationLink3D.new()
	link.bidirectional = false
	link.navigation_layers = layers
	link.enter_cost = cost
	link.start_position = from
	link.end_position = to
	_ways.add_child(link)


## May be called from the baking thread, so the mesh is handed over on the main thread.
func _on_navigation_baked(mesh: NavigationMesh) -> void:
	_use_navigation_mesh.call_deferred(mesh)


func _use_navigation_mesh(mesh: NavigationMesh) -> void:
	if not is_inside_tree():
		return
	_region.navigation_mesh = mesh
	var map_rid := get_world_3d().navigation_map
	# Ready once the navigation map has taken the region's polygons in (asking before its first update
	# is an error).
	while (NavigationServer3D.map_get_iteration_id(map_rid) == 0
			or NavigationServer3D.map_get_closest_point_owner(map_rid, start) != _region.get_rid()):
		await get_tree().physics_frame
		if not is_inside_tree():
			return
	_navigation_ready = true


static func _vector3(values: Array) -> Vector3:
	return Vector3(float(values[0]), float(values[1]), float(values[2]))
