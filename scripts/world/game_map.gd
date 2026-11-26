class_name GameMap
extends Node3D
## A map built from the layout file its Blender script writes (art/blender/ash_fortress.py): the
## colliders, the lava, the exit sites, the start, the fire lights, and the scanned rocks and props
## it scatters (Poly Haven, CC0); the model is a child in the map's scene. Lava burns everyone standing in it, the player, the horde and bosses alike, but not
## on a bridge. The map also bakes the navigation mesh enemies find their way around walls with.
## Main puts the player at the start and gives the playable size to the spawner; the director opens
## its exit gates at the exit sites.

## Colliders go on physics layer 1, which the player, the enemies and the spawner's free-point check see.
const WORLD_LAYER := 1
## Lava burns every this many seconds.
const LAVA_TICK := 0.25
## Share of their max health lava burns each second: the player's, an enemy's, an elite's, a boss's.
const LAVA_PLAYER_SHARE := 0.1
const LAVA_ENEMY_SHARE := 0.35
const LAVA_ELITE_SHARE := 0.06
const LAVA_BOSS_SHARE := 0.02
## Enemies keep burning this long after they step out of the lava (s).
const LAVA_AFTERBURN := 1.0
## The lava grid reaches this far past the playable edge (cracks run under the walls).
const LAVA_MARGIN := 3.0
## Fire lights by kind (the layout lists where they are). None casts shadows.
const LIGHTS := {
	"lava": {"color": Color(1.0, 0.42, 0.14), "energy": 2.0, "range": 9.0},
	"forge": {"color": Color(1.0, 0.56, 0.26), "energy": 2.8, "range": 10.0},
	"keep": {"color": Color(1.0, 0.56, 0.26), "energy": 2.4, "range": 9.0},
	"sea": {"color": Color(1.0, 0.32, 0.1), "energy": 5.0, "range": 40.0},
	"pit": {"color": Color(1.0, 0.55, 0.25), "energy": 2.2, "range": 7.0},
	"torch": {"color": Color(1.0, 0.58, 0.28), "energy": 3.5, "range": 9.0},
}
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
const SCATTER_CELL := 24.0
## The props the layout places.
const PROP_MODELS := {
	"wooden_crate_01": "res://models/polyhaven/wooden_crate_01/wooden_crate_01_1k.gltf",
	"wooden_barrels_01": "res://models/polyhaven/wooden_barrels_01/wooden_barrels_01_1k.gltf",
	"large_iron_gate": "res://models/polyhaven/large_iron_gate/large_iron_gate_1k.gltf",
	"stone_fire_pit": "res://models/polyhaven/stone_fire_pit/stone_fire_pit_1k.gltf",
	"dead_tree_trunk": "res://models/polyhaven/dead_tree_trunk/dead_tree_trunk_scatter.gltf",
}
## Seconds between the flames rising from each burning fire pit, and from each wall torch. Torches
## farther than TORCH_REACH m from the hero don't burn (no one sees them).
const PIT_FLAME_INTERVAL := 0.09
const TORCH_FLAME_INTERVAL := 0.07
const TORCH_REACH := 32.0
## Navigation: the agent's size, a little more than a skeleton's body (whole multiples of the
## navigation map's 0.25 m cells).
const AGENT_RADIUS := 0.5
const AGENT_HEIGHT := 2.0

## Written by the map's Blender script.
@export var layout: JSON

## Where the player starts.
var start := Vector3.ZERO
## The playable area: -playable_half_size..playable_half_size on x and z, inside the outer walls.
var playable_half_size := 60.0
## Where exit gates open.
var exits: Array[Vector3] = []
var lava: LavaField

var _bodies: Node3D
var _scenery: Node3D
## Where fire pits burn.
var _pits: Array[Vector3] = []
var _pit_timer := 0.0
## Where the wall torches burn.
var _torches: Array[Vector3] = []
var _torch_timer := 0.0
var _region: NavigationRegion3D
var _navigation_ready := false
var _lava_timer := 0.0
var _lights: Array[OmniLight3D] = []
var _light_energy := PackedFloat32Array()
var _time := 0.0


func _ready() -> void:
	var data: Dictionary = layout.data
	start = _vector3(data["start"])
	playable_half_size = float(data["playable_half_size"])
	for site: Array in data["exits"]:
		exits.append(_vector3(site))
	lava = LavaField.new(playable_half_size + LAVA_MARGIN, data["lava_cracks"], data["lava_rings"], data["bridges"])
	_bodies = Node3D.new()
	_bodies.name = "Colliders"
	add_child(_bodies)
	for entry: Dictionary in data["colliders"]:
		_add_collider(entry)
	for entry: Dictionary in data["lights"]:
		_add_light(entry["kind"], _vector3(entry["at"]))
	_scenery = Node3D.new()
	_scenery.name = "Scenery"
	add_child(_scenery)
	_scatter_rocks(data.get("scatter", {}))
	_place_props(data.get("props", []))
	for at: Array in data.get("flames", []):
		_torches.append(_vector3(at))
	_bake_navigation()


func _process(delta: float) -> void:
	_time += delta
	for i in _lights.size():
		var phase := _time * 6.0 + i * 11.3
		_lights[i].light_energy = _light_energy[i] * (0.9 + 0.07 * sin(phase) + 0.04 * sin(phase * 2.7 + 1.3))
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
		for at in _torches:
			if at.distance_squared_to(hero) > TORCH_REACH * TORCH_REACH:
				continue
			var size := randf_range(0.45, 0.65)
			fx.emit(&"fire", at + PowerFx.jitter(0.05), Vector2(size, size * 1.4), Vector3.UP * 0.3, randf_range(0.3, 0.45),
					randf_range(-0.4, 0.4))
			if randf() < 0.15:
				fx.emit_streak(&"embers", at + Vector3.UP * 0.3, 0.025, 0.1, Vector3.UP * randf_range(1.0, 2.5) + PowerFx.jitter(0.4),
						randf_range(0.6, 1.2))


func _physics_process(delta: float) -> void:
	_lava_timer -= delta
	if _lava_timer > 0.0:
		return
	_lava_timer += LAVA_TICK
	_burn_in_lava()


func is_lava(at: Vector3) -> bool:
	return lava != null and lava.is_lava(at)


## True once the navigation mesh is baked and paths can be found.
func navigation_ready() -> bool:
	return _navigation_ready


## The way from one point to another around the walls: from, then the corners to turn at, then to.
## Empty while the navigation mesh is still baking.
func find_path(from: Vector3, to: Vector3) -> PackedVector3Array:
	if not _navigation_ready:
		return PackedVector3Array()
	return NavigationServer3D.map_get_path(get_world_3d().navigation_map, from, to, true)


## Lava burns whoever stands in it: the player (unless they leap or dash over it) and every enemy
## that isn't shielded by the boss ring.
func _burn_in_lava() -> void:
	var player := Game.player
	if player and not player.is_airborne() and lava.is_lava(player.global_position):
		player.take_damage(player.max_health * LAVA_PLAYER_SHARE * LAVA_TICK, true)
	for enemy in Game.enemies:
		if lava.is_lava(enemy.global_position):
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
	scene.free()
	return {"mesh": mesh, "material": material}


func _place_props(props: Array) -> void:
	for entry: Dictionary in props:
		var node := (load(PROP_MODELS[entry["model"]]) as PackedScene).instantiate() as Node3D
		node.position = _vector3(entry["at"])
		node.rotation.y = float(entry["yaw"])
		node.scale = Vector3.ONE * float(entry["scale"])
		_scenery.add_child(node)
		if entry["fire"]:
			_pits.append(node.position)


func _add_light(kind: String, at: Vector3) -> void:
	var look: Dictionary = LIGHTS.get(kind, LIGHTS["lava"])
	var light := OmniLight3D.new()
	light.position = at
	light.light_color = look["color"]
	light.light_energy = look["energy"]
	light.omni_range = look["range"]
	light.omni_attenuation = 1.2
	light.shadow_enabled = false
	add_child(light)
	_lights.append(light)
	_light_energy.append(look["energy"])


## Bakes the navigation mesh on a worker thread from the colliders and the ground. The ground has no
## collider (characters stay at y = 0 by themselves), so its faces are added by hand.
func _bake_navigation() -> void:
	var mesh := NavigationMesh.new()
	mesh.agent_radius = AGENT_RADIUS
	mesh.agent_height = AGENT_HEIGHT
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
	_region = NavigationRegion3D.new()
	_region.name = "Navigation"
	add_child(_region)
	# The region's polygons are built in one go on the map's next update instead of in the background
	# over real time, so the way around walls is there a set number of frames after the bake, at any
	# frame rate (the headless tests run far faster than real time).
	NavigationServer3D.region_set_use_async_iterations(_region.get_rid(), false)
	NavigationServer3D.bake_from_source_geometry_data_async(mesh, source, _on_navigation_baked.bind(mesh))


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
