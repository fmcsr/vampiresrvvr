class_name ChestManager
extends Node3D
## Places loot chests around the map; a chest opens when the player gets close: its lid swings up,
## gold light spills out and coins hop out of it to be picked up, sometimes with an item. This is run
## loot: you lose it if you don't make it out through a gate. The chest is art/blender/props.py's,
## dressed in the fortress's wood and iron (PropLook); an opened one stays a while, then sinks away.

const CHEST_MODEL := preload("res://models/props/chest.gltf")
const LIGHT_COLOR := Color(1.0, 0.72, 0.3)
## The lid swings open this far (radians about its hinge) over LID_TIME (s).
const LID_OPEN := -1.85
const LID_TIME := 0.45
## An opened chest stays this long (s), then sinks into the ground over SINK_TIME.
const OPENED_TIME := 15.0
const SINK_TIME := 1.0
## Chests face the camera within this much (radians), so their locks show.
const FACING_SPREAD := 0.7
## Coins hop out of an opened chest in this many heaps.
const GOLD_HEAPS := 5

@export var initial_count := 8
@export var max_count := 10
## Interval at which a new chest is added while the count is below max_count (s).
@export var respawn_interval := 45.0
@export var open_distance := 1.8
## New chests are never placed closer than this to the player.
@export var min_spawn_distance := 12.0
@export var base_gold := 15
## Each minute of the run adds this much gold per chest.
@export var gold_per_minute := 4
## Chance that a chest drops an item; the "Item find" bonus raises it.
@export_range(0.0, 1.0) var item_chance := 0.25
## Chance that a chest holds a piece of armor (a helmet, chest armor or boots of its own durability).
@export_range(0.0, 1.0) var armor_chance := 0.35
## Whether there may be a rune in one too (how often: ItemGenerator.roll_rune()).
@export var has_runes := true

var _chests: Array[Node3D] = []
var _respawn_timer := 0.0
var _started := false


func _physics_process(delta: float) -> void:
	var player := Game.player
	if player == null or Game.spawner == null or Game.director == null:
		return
	if not _started:
		_started = true
		# Some always lie where it takes a climb to get at them.
		if Game.map:
			for at in Game.map.treasures:
				place_chest(at)
		for i in initial_count + _more():
			_spawn_chest(player.global_position)
	_respawn_timer += delta
	if _respawn_timer >= respawn_interval:
		_respawn_timer = 0.0
		if _chests.size() < max_count + _more():
			_spawn_chest(player.global_position)
	var open_squared := open_distance * open_distance
	for i in range(_chests.size() - 1, -1, -1):
		var offset := _chests[i].global_position - player.global_position
		offset.y = 0.0
		if offset.length_squared() <= open_squared:
			var chest := _chests[i]
			_chests.remove_at(i)
			_open(chest)


## Treasure Nose: so many more.
static func _more() -> int:
	return roundi(Profile.root_value("treasure_nose"))


func _spawn_chest(avoid: Vector3) -> void:
	var limit := Game.spawner.arena_half_size - 3.0
	for attempt in 20:
		var point := Vector3(randf_range(-limit, limit), 0.0, randf_range(-limit, limit))
		if point.distance_to(avoid) < min_spawn_distance or not Game.spawner.is_point_free(point):
			continue
		place_chest(Game.on_ground(point))
		return


## A closed chest at `at`, with a faint gold light so it can be found in the dark.
func place_chest(at: Vector3) -> Node3D:
	var chest := CHEST_MODEL.instantiate() as Node3D
	chest.position = at
	chest.rotation.y = randf_range(-FACING_SPREAD, FACING_SPREAD)
	PropLook.dress(chest)
	var light := OmniLight3D.new()
	light.name = "Glow"
	light.light_color = LIGHT_COLOR
	light.light_energy = 0.6
	light.omni_range = 2.6
	light.position = Vector3(0.0, 0.9, 0.7)
	chest.add_child(light)
	add_child(chest)
	_chests.append(chest)
	return chest


func _open(chest: Node3D) -> void:
	var at := chest.global_position
	var lid := chest.get_node("Lid") as Node3D
	var light := chest.get_node("Glow") as OmniLight3D
	var tween := create_tween()
	tween.tween_property(lid, "rotation:x", LID_OPEN, LID_TIME).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	tween.parallel().tween_property(light, "light_energy", 3.5, LID_TIME * 0.6)
	tween.tween_property(light, "light_energy", 0.0, 1.4)
	tween.tween_interval(OPENED_TIME)
	tween.tween_property(chest, "position:y", at.y - 0.8, SINK_TIME).set_ease(Tween.EASE_IN)
	tween.tween_callback(chest.queue_free)
	var amount := base_gold + int(gold_per_minute * Game.run_time / 60.0)
	Game.pickups.spawn_gold(at + Vector3.UP * 0.55, amount, GOLD_HEAPS)
	if randf() < item_chance * (1.0 + Game.player.meta_value("item_find_pct")):
		Game.pickups.spawn_item(at + Vector3.UP * 0.55, ItemGenerator.roll_drop(ItemGenerator.Source.CHEST))
	if randf() < armor_chance:
		Game.pickups.spawn_item(at + Vector3.UP * 0.55, ItemGenerator.roll_armor(ItemGenerator.Source.CHEST))
	var rune := ItemGenerator.roll_rune(ItemGenerator.Source.CHEST) if has_runes else null
	if rune:
		Game.pickups.spawn_item(at + Vector3.UP * 0.55, rune)
	var fx := PowerFx.node()
	fx.shockwave(at, 2.2, 0.3, RunDirector.GOLD_COLOR, 0.015, 0.6)
	fx.emit(&"flash", at + Vector3.UP * 0.7, Vector2.ONE * 1.6, Vector3.ZERO, 0.25, 0.0, RunDirector.GOLD_COLOR)
	fx.spray(&"motes", at + Vector3.UP * 0.6, 14, Vector2(0.3, 1.2), Vector2(1.5, 3.5), 0.1, 0.1, Vector2(0.5, 0.9),
			RunDirector.GOLD_COLOR)
	Audio.play("chest")
