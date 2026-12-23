class_name BreakableManager
extends Node3D
## The fortress's breakable things: crates and barrels by the forges and clay urns by the walls, in
## the keep and around the landmarks, placed by the map's layout (art/blender/ash_fortress.py). A
## sword swing or a power that reaches one smashes it into splinters or shards and dust, and it may
## leave gold, a soul or a health globe (PickupManager). With no enemy in reach, the hero swings at
## one nearby by itself. They don't come back during a run.

## What each kind looks like, how big it is to hit (m) and what it may leave: the chance of a heap
## of gold and how much (min, max; +10% a minute), of a soul (1-2 XP), of a health globe and of a
## healing potion.
const KINDS := {
	"wooden_crate_01": {"model": "res://models/polyhaven/wooden_crate_01/wooden_crate_01_1k.gltf", "radius": 0.55,
			"clay": false, "gold": 0.55, "gold_amount": Vector2i(4, 9), "soul": 0.25, "health": 0.1, "potion": 0.08},
	"wooden_barrels_01": {"model": "res://models/polyhaven/wooden_barrels_01/wooden_barrels_01_1k.gltf", "radius": 0.75,
			"clay": false, "gold": 0.65, "gold_amount": Vector2i(6, 12), "soul": 0.3, "health": 0.15, "potion": 0.1},
	"urn_a": {"model": "res://models/props/urn_a.gltf", "radius": 0.3, "clay": true, "gold": 0.45,
			"gold_amount": Vector2i(2, 6), "soul": 0.3, "health": 0.12, "potion": 0.06},
	"urn_b": {"model": "res://models/props/urn_b.gltf", "radius": 0.33, "clay": true, "gold": 0.45,
			"gold_amount": Vector2i(2, 6), "soul": 0.3, "health": 0.12, "potion": 0.06},
	"urn_c": {"model": "res://models/props/urn_c.gltf", "radius": 0.3, "clay": true, "gold": 0.45,
			"gold_amount": Vector2i(2, 6), "soul": 0.3, "health": 0.12, "potion": 0.06},
}
const WOOD_COLOR := Color(0.23, 0.125, 0.07)
const CLAY_COLOR := Color(0.23, 0.105, 0.062)
const DUST_COLOR := Color(0.5, 0.44, 0.38)

var _items: Array[Breakable] = []
var _started := false


## One breakable thing standing in the fortress.
class Breakable:
	var node: Node3D
	var kind := ""
	var radius := 0.5
	var at := Vector3.ZERO


func _physics_process(_delta: float) -> void:
	if not _started and Game.map:
		_started = true
		for entry: Dictionary in Game.map.breakable_props:
			add(entry["model"], Vector3(entry["at"][0], entry["at"][1], entry["at"][2]), float(entry["yaw"]), float(entry["scale"]))


## Puts a breakable thing of kind (a KINDS key) at `at`.
func add(kind: String, at: Vector3, yaw := 0.0, size := 1.0) -> void:
	var look: Dictionary = KINDS[kind]
	var item := Breakable.new()
	item.kind = kind
	item.at = at
	item.radius = float(look["radius"]) * size
	item.node = (load(look["model"]) as PackedScene).instantiate() as Node3D
	item.node.position = at
	item.node.rotation.y = yaw
	item.node.scale = Vector3.ONE * size
	if look["clay"]:
		PropLook.dress(item.node)
	else:
		PropLook.tint(item.node, PropLook.wood_tint(kind))
	add_child(item.node)
	_items.append(item)


## Still standing.
func count() -> int:
	return _items.size()


## The closest one within reach of origin (its edge, on the ground), or Vector3.INF if none.
func nearest(origin: Vector3, reach: float) -> Vector3:
	var best := Vector3.INF
	var best_distance := INF
	for item in _items:
		var distance := _flat(item.at - origin).length() - item.radius
		if distance <= reach and distance < best_distance:
			best_distance = distance
			best = item.at
	return best


## Smashes everything within radius of center; returns how many.
func hit_circle(center: Vector3, radius: float) -> int:
	var smashed := 0
	for i in range(_items.size() - 1, -1, -1):
		if _flat(_items[i].at - center).length() <= radius + _items[i].radius:
			_smash(i)
			smashed += 1
	return smashed


## Smashes everything in a slice from origin toward direction (flat), out to reach, within
## half_angle; returns how many.
func hit_cone(origin: Vector3, direction: Vector3, reach: float, half_angle: float) -> int:
	var smashed := 0
	var forward := _flat(direction).normalized()
	for i in range(_items.size() - 1, -1, -1):
		var offset := _flat(_items[i].at - origin)
		var distance := offset.length()
		if distance > reach + _items[i].radius:
			continue
		# Close enough that its body overlaps the hero's, or its edge inside the slice.
		var slack := atan2(_items[i].radius, maxf(distance, 0.01))
		if distance <= _items[i].radius + Player.BODY_RADIUS or forward.angle_to(offset) <= half_angle + slack:
			_smash(i)
			smashed += 1
	return smashed


func _smash(index: int) -> void:
	var item := _items[index]
	_items[index] = _items[_items.size() - 1]
	_items.pop_back()
	var look: Dictionary = KINDS[item.kind]
	var clay: bool = look["clay"]
	var at := item.at
	var size := item.radius / float(look["radius"])
	var fx := PowerFx.node()
	if clay:
		fx.debris(at + Vector3.UP * 0.3 * size, 18, Vector2(0.07, 0.2) * size, Vector2(1.5, 4.5), Vector2(2.0, 4.5), CLAY_COLOR, 1.3)
		fx.puff_ring(&"dust", at, 0.25, 6, Vector2(0.7, 1.0), 2.0, Vector2(0.5, 0.8), Color(0.62, 0.48, 0.38, 0.6))
		Audio.play_at("kill_bone", at, 1.3)
	else:
		fx.debris(at + Vector3.UP * 0.4 * size, 18, Vector2(0.14, 0.46) * size, Vector2(1.5, 4.0), Vector2(2.5, 5.0), WOOD_COLOR, 1.5,
				&"chips")
		fx.puff_ring(&"dust", at, 0.4, 8, Vector2(0.9, 1.3), 2.5, Vector2(0.6, 0.9), Color(DUST_COLOR, 0.6))
		Audio.play_at("gate_break", at, 1.5, -4.0)
	Game.shake(0.06)
	item.node.queue_free()
	_drop(at, look)


## What it leaves, each by its chance: a heap of gold, a soul, a health globe, a potion.
func _drop(at: Vector3, look: Dictionary) -> void:
	if Game.pickups == null:
		return
	if randf() < float(look["gold"]):
		var amount: Vector2i = look["gold_amount"]
		Game.pickups.spawn_gold(at, roundi(randi_range(amount.x, amount.y) * (1.0 + 0.1 * Game.run_time / 60.0)), 1)
	if randf() < float(look["soul"]):
		Game.pickups.spawn_xp(at, randi_range(1, 2))
	if randf() < float(look["health"]):
		Game.pickups.spawn_health(at)
	if randf() < float(look["potion"]):
		Game.pickups.spawn_potion(at)


static func _flat(vector: Vector3) -> Vector3:
	return Vector3(vector.x, 0.0, vector.z)
