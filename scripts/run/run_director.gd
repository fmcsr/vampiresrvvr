class_name RunDirector
extends Node3D
## Drives the run's extraction flow: boss timings, exit gates, the final countdown,
## run loot (gold, items, cores) and how the run ends (escape, death, gate closed).
## Each boss is fought inside a ring of the horde (BossArena), one fight at a time: a boss whose
## time comes during another fight waits for it to end.

## Emitted when gold, items or cores change.
signal loot_changed
## Emitted when the run ends: {"success", "reason", "gold", "items", "xp", "run_cores", "secured_cores", "core"}
signal run_ended(result: Dictionary)

enum PortalRequest { NONE, EARLY, FINAL }

const GOLD_COLOR := Color(1.0, 0.8, 0.3)
const CORE_COLOR := Color(0.45, 1.0, 0.7)
## A new gate should be at least this far from the previous one.
const PORTAL_SPACING := 25.0
## Number of items the final boss drops (mini-bosses drop 1).
const FINAL_BOSS_ITEMS := 2
## Healing potions every boss leaves when it dies.
const BOSS_POTIONS := 3
## How many found items the run's bag holds.
const BAG_SIZE := 12
## The clock ticks every second for the last this many seconds before the gate closes.
const TICK_SECONDS := 10

@export var boss_scene: PackedScene
## Mini-bosses in spawn order; their spawn times are in mini_boss_times.
@export var mini_bosses: Array[BossType] = []
@export var mini_boss_times: Array[float] = [300.0, 600.0]
@export var final_boss: BossType
@export var final_boss_time := 900.0

@export_group("Extraction")
## How long the final gate stays open after the final boss dies (s).
@export var final_countdown := 90.0
@export var early_portal_min_distance := 22.0
@export var final_portal_min_distance := 40.0
## Enemy spawn rate is multiplied by this once the final boss dies.
@export var escape_spawn_multiplier := 2.5

var gold := 0
## The bag: items found and not worn; they only reach the stash if you escape. What's worn
## (Profile.equipped) can be swapped with them during the run (the inventory, Tab).
var items: Array[Item] = []
## Mini-boss cores: yours if you escape, lost if you fail.
var run_cores := 0
## Final boss cores: secured the moment the boss is killed.
var secured_cores := 0
var core_secured := false
## The currently open gate (null if none).
var portal: ExitPortal
## Bosses in the scene (one at most: they're fought one at a time).
var bosses: Array[Boss] = []
var arena: BossArena
## Time left until the final gate closes; -1 when no countdown is running.
var countdown_left := -1.0

var _next_mini_boss := 0
var _final_spawned := false
var _ended := false
## Picking a gate spot needs a physics query, so the gate opens on the next physics frame.
var _portal_request := PortalRequest.NONE
var _has_last_portal := false
var _last_portal_position := Vector3.ZERO
var _last_tick := -1


func _ready() -> void:
	arena = BossArena.new()
	arena.name = "BossArena"
	add_child(arena)
	arena.boss_arrived.connect(_on_boss_arrived)


func _physics_process(delta: float) -> void:
	if _ended or Game.player == null:
		return
	if _portal_request != PortalRequest.NONE:
		_open_portal(_portal_request == PortalRequest.FINAL)
		_portal_request = PortalRequest.NONE
	if not arena.is_busy():
		var mini_boss_due := (_next_mini_boss < mini_bosses.size() and _next_mini_boss < mini_boss_times.size()
				and Game.run_time >= mini_boss_times[_next_mini_boss])
		if mini_boss_due:
			_start_boss_fight(mini_bosses[_next_mini_boss])
			_next_mini_boss += 1
		elif final_boss and not _final_spawned and Game.run_time >= final_boss_time:
			_final_spawned = true
			_start_boss_fight(final_boss)
	if countdown_left > 0.0:
		countdown_left = maxf(countdown_left - delta, 0.0)
		var seconds := ceili(countdown_left)
		if seconds <= TICK_SECONDS and seconds != _last_tick and seconds > 0:
			_last_tick = seconds
			# Each tick a little higher, so the last seconds feel urgent.
			Audio.play("tick", 1.0 + 0.04 * (TICK_SECONDS - seconds))
		if countdown_left <= 0.0:
			Audio.play("gong", 0.6)
			end_run(false, "The gate closed")


## The Gold find bonus is applied here; returns the gold added. announce: show it above `at` (the
## pickups show a run of small heaps as one sum instead).
func add_gold(amount: int, at: Vector3, announce := true) -> int:
	var final_amount := roundi(amount * (1.0 + Game.player.meta_value("gold_pct")))
	gold += final_amount
	loot_changed.emit()
	if announce:
		Fx.floating_text(at + Vector3.UP * 2.0, "+%d gold" % final_amount, GOLD_COLOR)
	Audio.play("gold")
	return final_amount


## An item can be taken if it's worn at once (its slot empty, or holding broken armor) or the bag
## has room.
func can_take(item: Item) -> bool:
	return _wears_at_once(item) or items.size() < BAG_SIZE


## A found item: worn at once if its slot is empty or holds broken armor (which goes into the bag
## if there's room), else into the bag. False if there was no room.
func take_item(item: Item, at: Vector3) -> bool:
	var text := item.title
	if _wears_at_once(item):
		var old := Profile.wear(item.slot, item)
		if old and items.size() < BAG_SIZE:
			items.append(old)
		Game.player.refresh_equipment()
		text = "%s (worn)" % item.title
	elif items.size() < BAG_SIZE:
		items.append(item)
	else:
		return false
	loot_changed.emit()
	Fx.floating_text(at + Vector3.UP * 2.8, text, item.color())
	Fx.burst(&"glints", at + Vector3.UP * 1.5, item.color())
	Audio.play("item")
	return true


## Kept for callers that hand over an item directly (a test, a reward).
func add_item(item: Item, at: Vector3) -> void:
	take_item(item, at)


## Inventory: wears an item from the bag; what was worn there goes into the bag in its place.
func wear_from_bag(item: Item) -> void:
	if not items.has(item):
		return
	items.erase(item)
	var old := Profile.wear(item.slot, item)
	if old:
		items.append(old)
	Game.player.refresh_equipment()
	loot_changed.emit()
	Audio.play("equip")


## Inventory: takes off what's worn in slot into the bag; false if the bag is full.
func take_off(slot: String) -> bool:
	var worn: Item = Profile.equipped.get(slot)
	if worn == null or items.size() >= BAG_SIZE:
		return false
	Profile.wear(slot, null)
	items.append(worn)
	Game.player.refresh_equipment()
	loot_changed.emit()
	Audio.play("unequip")
	return true


## Inventory: puts an item from the bag, or one worn, on the ground by the hero, to make room. It
## lies there (and doesn't fly back) until the hero has walked off and come back for it.
func drop(item: Item) -> bool:
	if items.has(item):
		items.erase(item)
	elif Profile.equipped.get(item.slot) == item:
		Profile.wear(item.slot, null)
		Game.player.refresh_equipment()
	else:
		return false
	loot_changed.emit()
	Game.pickups.spawn_item(Game.player.global_position, item, true)
	Audio.play("unequip", 0.85)
	return true


func _wears_at_once(item: Item) -> bool:
	var worn: Item = Profile.equipped.get(item.slot)
	return worn == null or worn.is_broken()


func end_run(success: bool, reason: String) -> void:
	if _ended:
		return
	_ended = true
	countdown_left = -1.0
	if success:
		Audio.play("extract")
	Audio.play_music("")
	run_ended.emit({
		"success": success,
		"reason": reason,
		"gold": gold,
		"items": items,
		"xp": Game.player.run_xp,
		"run_cores": run_cores,
		"secured_cores": secured_cores,
		"core": core_secured,
	})


## The horde gathers into a ring around the player; the boss rises inside it.
func _start_boss_fight(boss_type: BossType) -> void:
	arena.begin(boss_scene.instantiate() as Boss, boss_type)
	Audio.play_music("boss")


func _on_boss_arrived(boss: Boss) -> void:
	boss.died.connect(_on_boss_died)
	bosses.append(boss)


func _on_boss_died(enemy: Enemy) -> void:
	var boss := enemy as Boss
	var at := boss.global_position
	bosses.erase(boss)
	add_gold(boss.boss_type.gold_reward, at)
	Game.pickups.spawn_xp(at, boss.boss_type.xp_value)
	for i in BOSS_POTIONS:
		Game.pickups.spawn_potion(at)
	if boss.boss_type.is_final:
		core_secured = true
		secured_cores += boss.boss_type.core_reward
		for i in FINAL_BOSS_ITEMS:
			Game.pickups.spawn_item(at, ItemGenerator.roll_drop(ItemGenerator.Source.FINAL_BOSS))
		_portal_request = PortalRequest.FINAL
		countdown_left = final_countdown
		Game.spawner.intensity = escape_spawn_multiplier
		Game.announce("Core secured — run for the gate!")
		# The boss music keeps playing through the escape.
		Audio.play("bell")
	else:
		run_cores += boss.boss_type.core_reward
		Game.pickups.spawn_item(at, ItemGenerator.roll_drop(ItemGenerator.Source.MINI_BOSS))
		if not core_secured:
			_portal_request = PortalRequest.EARLY
			Game.announce("An exit gate has opened")
		if bosses.is_empty() and countdown_left <= 0.0:
			Audio.play_music("run")
	var core_text := "+%d core" if boss.boss_type.core_reward == 1 else "+%d cores"
	Fx.floating_text(at + Vector3.UP * 3.6, core_text % boss.boss_type.core_reward, CORE_COLOR)
	Audio.play("core")
	loot_changed.emit()


## Closes the old gate if there is one and opens a new one away from both the player and the old gate.
func _open_portal(is_final: bool) -> void:
	if portal:
		_has_last_portal = true
		_last_portal_position = portal.global_position
		portal.close()
	portal = ExitPortal.new()
	portal.is_final = is_final
	portal.position = _pick_portal_point(is_final)
	add_child(portal)
	portal.extracted.connect(end_run.bind(true, "Escaped"))
	Fx.burst(&"glints", portal.global_position + Vector3.UP, portal.color())
	Audio.play("gong")


func _pick_portal_point(is_final: bool) -> Vector3:
	if Game.map and not Game.map.exits.is_empty():
		return _pick_exit_site(is_final)
	var center := Game.player.global_position
	var min_distance := final_portal_min_distance if is_final else early_portal_min_distance
	var limit := Game.spawner.arena_half_size - ExitPortal.RADIUS - 2.0
	var best := Vector3.ZERO
	var best_score := -1.0
	for attempt in 60:
		var point := Vector3(randf_range(-limit, limit), 0.0, randf_range(-limit, limit))
		if not _area_is_free(point):
			continue
		var from_player := point.distance_to(center)
		var from_last := point.distance_to(_last_portal_position) if _has_last_portal else PORTAL_SPACING
		if from_player >= min_distance and from_last >= PORTAL_SPACING:
			return point
		var score := minf(from_player / min_distance, from_last / PORTAL_SPACING)
		if score > best_score:
			best_score = score
			best = point
	return best


## One of the map's exit sites (the breaches in its outer wall): a random one far enough from the
## player and from the last gate, else the one that comes closest to that.
func _pick_exit_site(is_final: bool) -> Vector3:
	var center := Game.player.global_position
	var min_distance := final_portal_min_distance if is_final else early_portal_min_distance
	var good: Array[Vector3] = []
	var best := Game.map.exits[0]
	var best_score := -1.0
	for site in Game.map.exits:
		var from_player := site.distance_to(center)
		var from_last := site.distance_to(_last_portal_position) if _has_last_portal else PORTAL_SPACING
		if from_player >= min_distance and from_last >= PORTAL_SPACING:
			good.append(site)
		var score := minf(from_player / min_distance, from_last / PORTAL_SPACING)
		if score > best_score:
			best_score = score
			best = site
	if good.is_empty():
		return best
	return good[randi() % good.size()]


func _area_is_free(point: Vector3) -> bool:
	var r := ExitPortal.RADIUS
	for offset in [Vector3.ZERO, Vector3(r, 0, 0), Vector3(-r, 0, 0), Vector3(0, 0, r), Vector3(0, 0, -r)]:
		if not Game.spawner.is_point_free(point + offset):
			return false
	return true
