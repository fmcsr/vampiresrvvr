extends Node
## Shared meeting point where systems find each other during a run.
## Main resets it at the start of every run and fills in the references.

## Shows a short announcement on the HUD (e.g. "Surrounded!").
signal announced(text: String)
## The hero, or something he set off, did amount of damage to enemy (no more than it had health left).
signal enemy_struck(enemy: Enemy, amount: float)
## An enemy has died of a blow of element.
signal enemy_fell(enemy: Enemy, element: Enemy.Element)
## Shakes the camera; strength ranges from 0 to 1.
signal camera_shake_requested(strength: float)
## Frames the camera partly on a point and zooms it out (the boss ring); see focus_camera().
signal camera_focus_requested(point: Vector3, weight: float, zoom: float)

var player: Player
## The camera that follows him.
var camera_rig: CameraRig
## The map: walls, lava, exit sites and the way around walls.
var map: GameMap
## Root node that projectiles and effects are added to.
var world: Node3D
var pickups: PickupManager
## Crates, barrels and urns that swings and powers smash.
var breakables: BreakableManager
var spawner: EnemySpawner
var director: RunDirector
var damage_numbers: DamageNumbers
## Enemies currently alive in the scene.
var enemies: Array[Enemy] = []
var run_time := 0.0
var kills := 0
## The world stands still for the hero (Stolen Time); null while time runs.
var still: StillTime

## Unscaled seconds left in the current hit-stop.
var _slow_left := 0.0


func _exit_tree() -> void:
	Pointer.let_go()


func reset() -> void:
	player = null
	camera_rig = null
	map = null
	world = null
	pickups = null
	breakables = null
	spawner = null
	director = null
	damage_numbers = null
	enemies.clear()
	run_time = 0.0
	kills = 0
	still = null
	_slow_left = 0.0
	Engine.time_scale = 1.0


func _process(delta: float) -> void:
	if _slow_left <= 0.0:
		return
	# delta is scaled by Engine.time_scale; dividing it back out counts unscaled seconds.
	_slow_left -= delta / maxf(Engine.time_scale, 0.001)
	if _slow_left <= 0.0:
		Engine.time_scale = 1.0


## How high the ground is at a point (0 without a map, as in the camp).
func ground_height(at: Vector3) -> float:
	return map.ground.height_at(at) if map and map.ground else 0.0


## point brought to the ground.
func on_ground(point: Vector3) -> Vector3:
	return Vector3(point.x, ground_height(point), point.z)


## Nobody has to climb to go straight from one point to the other.
func is_open(from: Vector3, to: Vector3) -> bool:
	return map == null or map.ground == null or map.ground.is_open(from, to)


## How large words over the fight are written there (see CameraRig).
func text_size(at: Vector3) -> float:
	return camera_rig.text_size(at) if camera_rig else 1.0


func announce(text: String) -> void:
	announced.emit(text)


func shake(strength: float) -> void:
	camera_shake_requested.emit(strength)


## The camera aims between the player and point (weight 0 = the player, 1 = point) and pulls back
## by zoom (1 = normal distance). focus_camera(Vector3.ZERO, 0.0, 1.0) gives the normal camera back.
func focus_camera(point: Vector3, weight: float, zoom: float) -> void:
	camera_focus_requested.emit(point, weight, zoom)


## Hit-stop: slows time for a moment so a big hit lands harder (a boss dying slows longer and
## gentler). A call shorter than what is left of the current one is ignored. The countdown
## pauses with the game.
func hit_stop(duration: float, time_scale := 0.05) -> void:
	if duration <= _slow_left:
		return
	_slow_left = duration
	Engine.time_scale = time_scale


## Time runs at its own speed again, whatever hit-stop was under way (the run has just ended in one).
func end_hit_stop() -> void:
	_slow_left = 0.0
	Engine.time_scale = 1.0


func nearest_enemy(origin: Vector3, max_distance: float) -> Enemy:
	var best: Enemy = null
	var best_distance_squared := max_distance * max_distance
	for enemy in enemies:
		var distance_squared := _flat_distance_squared(origin, enemy.global_position)
		if distance_squared < best_distance_squared:
			best_distance_squared = distance_squared
			best = enemy
	return best


func enemies_in_radius(center: Vector3, radius: float) -> Array[Enemy]:
	var result: Array[Enemy] = []
	for enemy in enemies:
		var reach := radius + enemy.body_radius
		if _flat_distance_squared(center, enemy.global_position) <= reach * reach:
			result.append(enemy)
	return result


## Cone on the ground opening from origin towards direction (half_angle in radians).
func enemies_in_cone(origin: Vector3, direction: Vector3, reach: float, half_angle: float) -> Array[Enemy]:
	var result: Array[Enemy] = []
	var forward := Vector3(direction.x, 0.0, direction.z).normalized()
	var min_dot := cos(half_angle)
	for enemy in enemies:
		var offset := enemy.global_position - origin
		offset.y = 0.0
		var distance := offset.length()
		if distance > reach + enemy.body_radius:
			continue
		# Enemies right next to the player are hit regardless of direction.
		if distance <= enemy.body_radius + 0.6 or forward.dot(offset / distance) >= min_dot:
			result.append(enemy)
	return result


## Enemies within radius of the segment from a to b (dash path).
func enemies_near_segment(a: Vector3, b: Vector3, radius: float) -> Array[Enemy]:
	var result: Array[Enemy] = []
	var start := Vector2(a.x, a.z)
	var end := Vector2(b.x, b.z)
	for enemy in enemies:
		var point := Vector2(enemy.global_position.x, enemy.global_position.z)
		var closest := Geometry2D.get_closest_point_to_segment(point, start, end)
		var reach := radius + enemy.body_radius
		if point.distance_squared_to(closest) <= reach * reach:
			result.append(enemy)
	return result


func _flat_distance_squared(a: Vector3, b: Vector3) -> float:
	var dx := a.x - b.x
	var dz := a.z - b.z
	return dx * dx + dz * dz
