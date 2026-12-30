class_name EnemySpawner
extends Node3D
## Spawns enemies where the camera can't see them. Spawn rate and enemy health rise as time
## goes on; every minute a siege wave climbs out of the ground around the player, and now and then
## an elite comes hunting (one at a time). Keeps a pool of enemies per type, since each one is built
## with its type's model. Paused during a boss fight (BossArena), when only the boss's own summons
## appear, and only inside the ring.

@export var enemy_scene: PackedScene
## The first type is used for siege waves and boss summons.
@export var enemy_types: Array[EnemyType] = []

@export_group("Arena")
## Main sets it from the map: points stay within -arena_half_size..arena_half_size.
@export var arena_half_size := 58.0
## Just past the edge of the camera's view (the camera is 20 m from the player).
@export var spawn_distance_min := 20.0
@export var spawn_distance_max := 27.0
## Enemies that get this far from the player are moved back near them.
@export var relocate_distance := 37.0

@export_group("Difficulty")
## Diablo-like (2026-11-26): a third of the old swarm, each three times as tough (the types' health).
@export var max_alive := 100
@export var spawns_per_second := 0.4
@export var spawns_per_second_per_minute := 0.22
## Enemy health increase per minute (0.1 = 10%).
@export var health_growth_per_minute := 0.1

@export_group("Siege Wave")
@export var wave_interval := 50.0
@export var wave_base_count := 8
@export var wave_count_per_minute := 2
@export var wave_radius := 18.0
## Siege waves and boss summons may exceed max_alive by at most this many.
@export var wave_overflow := 20
## After a boss fight, the next siege wave waits at least this long (s).
@export var wave_grace_after_boss := 20.0

@export_group("Elites")
@export var elite_scene: PackedScene
## One is picked at random each time an elite comes.
@export var elite_types: Array[EliteType] = []
## The first elite comes at this run time (s), then one every elite_interval while none is hunting.
@export var elite_first_time := 150.0
@export var elite_interval := 100.0
## None come from this run time on (the final boss and the escape).
@export var elite_last_time := 870.0
## After a boss fight, the next elite waits at least this long (s).
@export var elite_grace_after_boss := 30.0

## Spawn rate multiplier; RunDirector raises it during the final escape.
var intensity := 1.0
## No spawns, siege waves or straggler moves while true (the boss ring's duel).
var paused := false
## While a boss ring stands, ring spawns (the boss's summons) only appear within this distance of
## confine_center; 0 means anywhere.
var confine_radius := 0.0
var confine_center := Vector3.ZERO
## The elite hunting the player now (null when none).
var elite: Elite

## EnemyType -> pooled enemies built for it
var _pools: Dictionary[EnemyType, Array] = {}
var _spawn_budget := 0.0
var _next_wave_time := 0.0
var _next_elite_time := 0.0
var _relocate_timer := 0.0
var _point_query := PhysicsPointQueryParameters3D.new()


func _ready() -> void:
	add_child(DeathFx.new(enemy_types))
	_next_wave_time = wave_interval
	_next_elite_time = elite_first_time
	_point_query.collision_mask = 1
	for enemy_type in enemy_types:
		var pool := _pool_for(enemy_type)
		for i in enemy_type.prewarm_count:
			pool.append(_create_enemy(enemy_type))


func _physics_process(delta: float) -> void:
	var player := Game.player
	if player == null or enemy_types.is_empty() or paused:
		return
	var minutes := Game.run_time / 60.0
	_spawn_budget += (spawns_per_second + spawns_per_second_per_minute * minutes) * intensity * delta
	while _spawn_budget >= 1.0:
		_spawn_budget -= 1.0
		if Game.enemies.size() < max_alive:
			var point := random_spawn_point(player.global_position)
			spawn_one(pick_type(), point, _is_seen(point))
	if Game.run_time >= _next_wave_time:
		# If time was fast-forwarded, missed waves don't pile up; only one wave arrives.
		_next_wave_time = (floorf(Game.run_time / wave_interval) + 1.0) * wave_interval
		Game.announce("Surrounded!")
		Audio.play("howl")
		spawn_ring(player.global_position, wave_base_count + int(wave_count_per_minute * minutes), wave_radius)
	if Game.run_time >= _next_elite_time and not elite_types.is_empty():
		_next_elite_time = Game.run_time + elite_interval
		if not is_instance_valid(elite) or not elite.is_alive:
			if Game.run_time < elite_last_time:
				spawn_elite(elite_types.pick_random(), random_spawn_point(player.global_position))
	_relocate_timer -= delta
	if _relocate_timer <= 0.0:
		_relocate_timer = 1.0
		_relocate_stragglers(player.global_position)


## Spawning picks up again after a boss fight; the next siege wave gives the player a moment first.
func resume() -> void:
	paused = false
	confine_radius = 0.0
	_spawn_budget = 0.0
	_next_wave_time = maxf(_next_wave_time, Game.run_time + wave_grace_after_boss)
	_next_elite_time = maxf(_next_elite_time, Game.run_time + elite_grace_after_boss)


## Spawns enemies in a ring around center (siege wave, boss summon); they climb out of the ground.
func spawn_ring(center: Vector3, count: int, radius: float, enemy_type: EnemyType = null) -> void:
	var ring_type := enemy_type if enemy_type else enemy_types[0]
	var limit := arena_half_size - 1.5
	for i in count:
		if Game.enemies.size() >= max_alive + wave_overflow:
			break
		var angle := TAU * i / count
		var point := center + Vector3(cos(angle), 0.0, sin(angle)) * radius
		if confine_radius > 0.0 and Vector2(point.x - confine_center.x, point.z - confine_center.z).length() > confine_radius:
			continue
		if absf(point.x) < limit and absf(point.z) < limit and is_point_free(point):
			spawn_one(ring_type, point, true)


## Looks for an unobstructed point around the player, outside the camera's view.
func random_spawn_point(center: Vector3) -> Vector3:
	var limit := arena_half_size - 1.5
	var fallback := center
	for attempt in 10:
		var angle := randf() * TAU
		var distance := randf_range(spawn_distance_min, spawn_distance_max)
		var point := center + Vector3(cos(angle), 0.0, sin(angle)) * distance
		point.x = clampf(point.x, -limit, limit)
		point.z = clampf(point.z, -limit, limit)
		if not is_point_free(point):
			continue
		point = Game.on_ground(point)
		fallback = point
		if not _is_seen(point):
			return point
	return fallback


## Would someone standing there be in the picture?
func _is_seen(point: Vector3) -> bool:
	var camera := get_viewport().get_camera_3d()
	return camera != null and (camera.is_position_in_frustum(point) or camera.is_position_in_frustum(point + Vector3.UP * 2.0))


## True if there is no pillar, wall or lava at the point. Only call during a physics frame.
func is_point_free(point: Vector3) -> bool:
	if Game.map and Game.map.is_lava(point):
		return false
	_point_query.position = Game.on_ground(point) + Vector3.UP
	return get_world_3d().direct_space_state.intersect_point(_point_query, 1).is_empty()


## Takes an enemy of the type from its pool (or builds one) and puts it at `at`; rising: it
## climbs out of the ground first.
func spawn_one(enemy_type: EnemyType, at: Vector3, rising := false) -> Enemy:
	var pool := _pool_for(enemy_type)
	var enemy: Enemy = pool.pop_back() if not pool.is_empty() else _create_enemy(enemy_type)
	enemy.spawn(enemy_type, at, 1.0 + health_growth_per_minute * Game.run_time / 60.0, rising)
	return enemy


## An elite comes hunting the player from `at` (out of their sight), announced to them.
func spawn_elite(elite_type: EliteType, at: Vector3) -> Elite:
	elite = elite_scene.instantiate() as Elite
	elite.died.connect(_on_enemy_died)
	add_child(elite)
	elite.spawn(elite_type, at, 1.0 + health_growth_per_minute * Game.run_time / 60.0)
	Game.announce("A %s is hunting you!" % elite_type.display_name)
	Audio.play("howl", 0.7)
	return elite


## The hunting elite slips away into the shadows, without loot (a boss ring is gathering).
func withdraw_elite() -> void:
	if is_instance_valid(elite):
		elite.withdraw()


func _create_enemy(enemy_type: EnemyType) -> Enemy:
	var enemy := enemy_scene.instantiate() as Enemy
	enemy.process_mode = Node.PROCESS_MODE_DISABLED
	enemy.visible = false
	enemy.died.connect(_on_enemy_died)
	enemy.returned_to_pool.connect(_on_enemy_returned)
	add_child(enemy)
	enemy.prepare(enemy_type)
	return enemy


func _pool_for(enemy_type: EnemyType) -> Array:
	if not _pools.has(enemy_type):
		_pools[enemy_type] = []
	return _pools[enemy_type]


## A random type among those unlocked by now, by spawn weight.
func pick_type() -> EnemyType:
	var total_weight := 0.0
	for enemy_type in enemy_types:
		if Game.run_time >= enemy_type.unlock_time:
			total_weight += enemy_type.spawn_weight
	var roll := randf() * total_weight
	for enemy_type in enemy_types:
		if Game.run_time >= enemy_type.unlock_time:
			roll -= enemy_type.spawn_weight
			if roll <= 0.0:
				return enemy_type
	return enemy_types[0]


func _relocate_stragglers(center: Vector3) -> void:
	var limit_squared := relocate_distance * relocate_distance
	for enemy in Game.enemies:
		var offset := enemy.global_position - center
		offset.y = 0.0
		if offset.length_squared() > limit_squared:
			enemy.relocate(random_spawn_point(center))


func _on_enemy_died(enemy: Enemy) -> void:
	Game.pickups.drop_for(enemy)


func _on_enemy_returned(enemy: Enemy) -> void:
	_pool_for(enemy.type).append(enemy)
