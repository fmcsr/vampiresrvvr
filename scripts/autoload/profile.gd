extends Node
## Everything that persists between runs: gold, cores, stash, equipped items, the roots of the core
## tree, shop wares, character level, the skill tree and the power loadout.
## Saved to user://profile.json.
## A run marks run_in_progress when it starts; if the game closes mid-run, the next launch
## counts that run as a failure and the equipped gear is lost (the Tarkov rule).
## Dev mode (temporary): while Settings.dev_mode is on, the camp and runs use a dev save instead,
## a copy of the real one with unlimited gold, cores and skill points and gear of every kind in the
## stash (user://profile_dev.json).
## Turning it off brings the real save back untouched.

signal changed
## A great power has left its key: too few others of its bough are left there to bear it.
signal power_fell(skill_id: String)

const SAVE_PATH := "user://profile.json"
## 2: skill tree and character level. 3: English item names. 4: helmet, chest and boots with
## durability instead of one armor slot. 5: gloves, and a cloak of its own. 6: the ash tree (nodes and
## forms instead of ranks, roots instead of the old core tree) and runes.
const SAVE_VERSION := 6
const STARTING_GOLD := 50
const SHOP_STOCK_SIZE := 3
const SHOP_RUNES := 2
const MAX_CHAR_LEVEL := 40
## Skill points at level 1; every level after that adds one.
const STARTING_SKILL_POINTS := 4
## A new hero knows these powers and has them on keys 1–3; the fourth starting point is free to spend
## (the dash, on its own key once it's open, is one choice).
const STARTER_SKILLS: Array[String] = ["fire_wave", "frost_nova", "soul_chain"]
const STARTER_LOADOUT: Array[String] = ["fire_wave", "frost_nova", "soul_chain", ""]
## Gold it costs to take a node back: a base plus an increase per level.
const REFUND_BASE_COST := 10
const REFUND_COST_PER_LEVEL := 3
## Dev mode (temporary): where the dev save lives, and the gold, cores and free skill points it
## always has (it's topped up after every change).
const DEV_SAVE_PATH := "user://profile_dev.json"
const DEV_GOLD := 999999
const DEV_CORES := 9999
const DEV_FREE_SKILL_POINTS := 99

## When false nothing is read from or written to disk (tests run with --no-save).
var persist := true
var gold := 0
var cores := 0
var stash: Array[Item] = []
var equipped: Dictionary[String, Item] = {}
## The roots of the core tree that are awake.
var unlocked: Array[String] = []
var shop_stock: Array[Item] = []
var runs := 0
var extractions := 0
var failures := 0
var run_in_progress := false
var char_level := 1
var char_xp := 0
## The open nodes of the skill tree, and the form each power has taken: {skill_id: "a", "b" or "c"}.
var open_nodes: Array[String] = []
var forms: Dictionary[String, String] = {}
## The four power slots (keys 1–4); an empty slot is "".
var loadout: Array[String] = ["", "", "", ""]
## Summary of an abandoned run found while loading; the camp screen shows it once.
var abandoned_summary: Dictionary = {}
## Something the camp should tell the player once ("" for nothing).
var news := ""
## Dev mode (temporary): true while the dev save is in use; the real save waits in _real_save.
var in_dev_save := false
var _real_save: Dictionary = {}


func _ready() -> void:
	if "--no-save" in OS.get_cmdline_user_args():
		persist = false
		reset()
	else:
		load_profile()
	# Dev mode (temporary)
	Settings.changed.connect(_sync_dev_save)
	_sync_dev_save(true)


func load_profile() -> void:
	_load_file(SAVE_PATH)


## Reads a save file; a missing or unreadable one starts a new profile. A run still marked as in
## progress counts as abandoned.
func _load_file(path: String) -> void:
	if not FileAccess.file_exists(path):
		reset()
		return
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (data is Dictionary):
		push_warning("Could not read the profile; starting a new one.")
		reset()
		return
	from_dict(data)
	if run_in_progress:
		abandoned_summary = apply_run_result({"success": false, "reason": "Run abandoned"})


## A new profile: the free basic kit equipped, the four starter powers and a little gold.
func reset() -> void:
	gold = STARTING_GOLD
	cores = 0
	stash.clear()
	equipped.clear()
	for slot in Item.SLOTS:
		equipped[slot] = ItemGenerator.free_basic(slot)
	unlocked.clear()
	shop_stock = ItemGenerator.roll_shop_stock(SHOP_STOCK_SIZE, SHOP_RUNES)
	runs = 0
	extractions = 0
	failures = 0
	run_in_progress = false
	char_level = 1
	char_xp = 0
	_reset_skills()
	abandoned_summary = {}
	news = ""
	_commit()


func equip(item: Item) -> void:
	if not stash.has(item) or item.is_rune():
		return
	stash.erase(item)
	if equipped.has(item.slot):
		stash.append(equipped[item.slot])
	equipped[item.slot] = item
	_commit()


func unequip(slot: String) -> void:
	if not equipped.has(slot):
		return
	stash.append(equipped[slot])
	equipped.erase(slot)
	_commit()


## During a run: puts item on (or empties the slot with null) without touching the stash; the
## run's bag holds what comes off. Returns what was worn there.
func wear(slot: String, item: Item) -> Item:
	var old: Item = equipped.get(slot)
	if item:
		equipped[slot] = item
	else:
		equipped.erase(slot)
	_commit()
	return old


## Gold to make every damaged piece of armor whole again (worn and in the stash).
func repair_all_cost() -> int:
	var total := 0
	for item in stash + equipped.values():
		total += item.repair_cost()
	return total


## Repairs one piece of armor for its repair cost; false if it's whole or there isn't enough gold.
func repair(item: Item) -> bool:
	var cost := item.repair_cost()
	if cost <= 0 or gold < cost:
		return false
	gold -= cost
	item.durability = item.max_durability
	_commit()
	return true


## Repairs every damaged piece, if the gold covers all of it.
func repair_all() -> bool:
	var cost := repair_all_cost()
	if cost <= 0 or gold < cost:
		return false
	gold -= cost
	for item in stash + equipped.values():
		if item.is_armor():
			item.durability = item.max_durability
	_commit()
	return true


## What the shop asks for an item, and what it gives for one (Haggler moves both).
func shop_price(item: Item) -> int:
	return roundi(item.price() * (1.0 - root_value("haggler")))


func sell_price(item: Item) -> int:
	return roundi(item.sell_price() * (1.0 + root_value("haggler")))


## Shop wares leave the stock; the item goes to the stash.
func buy(item: Item) -> bool:
	if gold < shop_price(item):
		return false
	gold -= shop_price(item)
	shop_stock.erase(item)
	stash.append(item)
	_commit()
	return true


## Runes in what's sold stay behind in the stash.
func sell(item: Item) -> void:
	sell_all([item])


## Sells every item given that lies in the stash and is worth anything; returns the gold they brought.
func sell_all(items: Array[Item]) -> int:
	var earned := 0
	for item in items:
		if not stash.has(item) or item.free:
			continue
		stash.erase(item)
		stash.append_array(item.take_runes())
		earned += sell_price(item)
	gold += earned
	if earned > 0:
		_commit()
	return earned


## Sets a rune from the stash into a socket of host; what was in it goes back to the stash.
func set_rune(host: Item, socket: int, rune: Item) -> bool:
	if not stash.has(rune) or not rune.is_rune() or socket >= host.sockets():
		return false
	stash.erase(rune)
	var old := host.put_rune(socket, rune)
	if old:
		stash.append(old)
	_commit()
	return true


## Takes a rune out of host into the stash.
func take_rune(host: Item, socket: int) -> void:
	if host.rune_in(socket):
		stash.append(host.put_rune(socket, null))
		_commit()


## True if a free basic item for this slot is equipped or in the stash.
func has_free_basic(slot: String) -> bool:
	for item in stash + equipped.values():
		if item.free and item.slot == slot:
			return true
	return false


## The free basic kit: one free basic item per slot, so a player who lost everything is never
## left empty-handed. It is equipped right away if the slot is empty, otherwise it goes to the stash.
func take_free_basic(slot: String) -> bool:
	if has_free_basic(slot):
		return false
	var item := ItemGenerator.free_basic(slot)
	if equipped.has(slot):
		stash.append(item)
	else:
		equipped[slot] = item
	_commit()
	return true


## Wakes a root of the core tree.
func wake(root_id: String) -> bool:
	if not CoreTree.can_wake(root_id, unlocked, cores):
		return false
	cores -= CoreTree.cost(root_id)
	unlocked.append(root_id)
	_commit()
	return true


func is_awake(root_id: String) -> bool:
	return root_id in unlocked


## The number of a root that's awake; 0 while it sleeps.
func root_value(root_id: String) -> float:
	return CoreTree.value(root_id) if is_awake(root_id) else 0.0


## Total permanent bonuses from equipped items and the roots awake: {stat: value}.
func bonuses() -> Dictionary:
	var totals := {}
	for item: Item in equipped.values():
		var sums := item.totals()
		for stat: String in sums:
			totals[stat] = totals.get(stat, 0.0) + sums[stat]
	for root_id in unlocked:
		var stat: String = CoreTree.NODES[root_id].get("stat", "")
		if stat != "":
			totals[stat] = totals.get(stat, 0.0) + CoreTree.value(root_id)
	for stat in totals.keys():
		totals[stat] = Stats.capped(stat, totals[stat])
	return totals


# --- Character level -------------------------------------------------------------------

func xp_to_next_level() -> int:
	return 400 + 100 * (char_level - 1)


## Adds XP; returns how many levels were gained.
func add_char_xp(amount: int) -> int:
	var gained := 0
	char_xp += amount
	while char_level < MAX_CHAR_LEVEL and char_xp >= xp_to_next_level():
		char_xp -= xp_to_next_level()
		char_level += 1
		gained += 1
	if char_level >= MAX_CHAR_LEVEL:
		char_xp = 0
	if gained > 0 or amount > 0:
		_commit()
	return gained


# --- Skill tree --------------------------------------------------------------------------
# Functions that change the tree return "" on success, otherwise the reason it failed.

func skill_points_total() -> int:
	# Dev mode (temporary): the dev save always has points to spend.
	if in_dev_save:
		return skill_points_spent() + DEV_FREE_SKILL_POINTS
	return STARTING_SKILL_POINTS + char_level - 1


func skill_points_spent() -> int:
	return open_nodes.size()


func skill_points_free() -> int:
	return skill_points_total() - skill_points_spent()


func is_open(node_id: String) -> bool:
	return node_id in open_nodes


## The form a power has taken, or "".
func form_of(skill_id: String) -> String:
	return forms.get(skill_id, "")


func refund_cost() -> int:
	return REFUND_BASE_COST + REFUND_COST_PER_LEVEL * (char_level - 1)


func respec_cost() -> int:
	return refund_cost() * skill_points_spent()


## Why a node can't be opened now ("" if it can).
func why_closed(node_id: String) -> String:
	if is_open(node_id):
		return "It's open already."
	if not SkillTree.is_reached(node_id, open_nodes):
		if SkillLibrary.SKILLS.has(node_id) and SkillLibrary.is_epic(node_id) and SkillTree.open_beside(node_id, open_nodes) < SkillTree.FOR_EPIC:
			return "It needs %d points in %s. You have %d there." % [SkillTree.FOR_EPIC, SkillTree.bough_title(SkillLibrary.bough(node_id)),
					SkillTree.open_beside(node_id, open_nodes)]
		var from := SkillTree.grows_from(node_id).map(func(id: String) -> String: return SkillTree.title(id))
		return "Open %s first." % (" and " if SkillTree.kind(node_id) == SkillTree.Kind.BRIDGE else " or ").join(from)
	if SkillTree.kind(node_id) == SkillTree.Kind.CROWN and SkillTree.open_crown(open_nodes) != "":
		return "Only one crown at a time: take back %s first." % SkillTree.title(SkillTree.open_crown(open_nodes))
	if skill_points_free() < 1:
		return "You have no skill points left."
	return ""


func open_node(node_id: String) -> String:
	var reason := why_closed(node_id)
	if reason != "":
		return reason
	open_nodes.append(node_id)
	_commit()
	return ""


## Takes a node back for gold; the rest has to hang together without it.
func take_back(node_id: String) -> String:
	if not is_open(node_id):
		return "It isn't open."
	if not SkillTree.holds_without(node_id, open_nodes):
		return "Other nodes grow from it: take those back first."
	if gold < refund_cost():
		return "You need %d gold for that." % refund_cost()
	gold -= refund_cost()
	open_nodes.erase(node_id)
	forms.erase(node_id)
	var slot := loadout.find(node_id)
	if slot != -1:
		loadout[slot] = ""
		_drop_unborne()
	_commit()
	return ""


## Takes every node back; the keys are emptied.
func respec_all() -> String:
	if open_nodes.is_empty():
		return "Nothing is open."
	if gold < respec_cost():
		return "You need %d gold for that." % respec_cost()
	gold -= respec_cost()
	open_nodes.clear()
	forms.clear()
	loadout.assign(["", "", "", ""])
	_commit()
	return ""


## Gives an open power another form (or its plain one back, with ""): free, as often as you like.
func set_form(skill_id: String, form: String) -> String:
	if not is_open(skill_id):
		return "Open it first."
	if form == "":
		forms.erase(skill_id)
	else:
		forms[skill_id] = form
	_commit()
	return ""


## Puts a power on a key; if it is already on another the two swap. An empty id clears the key. A great power needs two
## others of its bough beside it, and leaves its key when one of them goes.
func set_loadout(slot: int, skill_id: String) -> String:
	var next: Array[String] = loadout.duplicate()
	if skill_id != "":
		if not is_open(skill_id):
			return "Open it first."
		if SkillLibrary.is_dash(skill_id):
			return "The dash has its own key: %s." % UiKit.key_name(Player.DASH_ACTION).capitalize()
		var previous := next.find(skill_id)
		if previous != -1:
			next[previous] = next[slot]
	next[slot] = skill_id
	if skill_id != "" and not SkillTree.is_borne(skill_id, next):
		return "%s needs two other %s powers on your keys." % [SkillLibrary.title(skill_id), SkillTree.bough_title(SkillLibrary.bough(skill_id))]
	loadout.assign(next)
	_drop_unborne()
	_commit()
	return ""


func _drop_unborne() -> void:
	for i in loadout.size():
		var skill_id := loadout[i]
		if skill_id != "" and not SkillTree.is_borne(skill_id, loadout):
			loadout[i] = ""
			power_fell.emit(skill_id)


# --- Runs --------------------------------------------------------------------------------

func begin_run() -> void:
	run_in_progress = true
	runs += 1
	_commit()


## Applies a run result to the profile and returns a summary for the result screen.
## On an escape, gold, XP, run cores and found items are added. On a failure those are lost
## along with the equipped gear, but the runes set in it come back to the stash (and Keepsake and Grave Goods save
## something). Cores from the final boss (already secured) are always kept.
func apply_run_result(result: Dictionary) -> Dictionary:
	var success: bool = result.get("success", false)
	var lost_equipment: Array[Item] = []
	var runes_back: Array[Item] = []
	var kept: Item = null
	var levels_gained := 0
	cores += int(result.get("secured_cores", 0))
	if success:
		gold += int(result.get("gold", 0))
		cores += int(result.get("run_cores", 0))
		for item in result.get("items", []):
			stash.append(item)
		levels_gained = add_char_xp(int(result.get("xp", 0)))
		extractions += 1
	else:
		if is_awake("keepsake"):
			kept = _best_worn()
		for item: Item in equipped.values():
			if item != kept:
				lost_equipment.append(item)
				runes_back.append_array(item.take_runes())
				equipped.erase(item.slot)
		stash.append_array(runes_back)
		if is_awake("grave_goods"):
			result = result.duplicate()
			result["gold"] = roundi(int(result.get("gold", 0)) * root_value("grave_goods"))
			result["xp"] = roundi(int(result.get("xp", 0)) * root_value("grave_goods"))
			result["saved"] = true
			gold += int(result["gold"])
			levels_gained = add_char_xp(int(result["xp"]))
		failures += 1
	run_in_progress = false
	shop_stock = ItemGenerator.roll_shop_stock(SHOP_STOCK_SIZE, SHOP_RUNES)
	_commit()
	# Dev mode (temporary): a switch asked for during the run happens now that it's over.
	_sync_dev_save.call_deferred()
	var summary := result.duplicate()
	summary["lost_equipment"] = lost_equipment
	summary["runes_back"] = runes_back
	summary["kept"] = kept
	summary["levels_gained"] = levels_gained
	summary["char_level"] = char_level
	return summary


# --- Saving ------------------------------------------------------------------------------

func to_dict() -> Dictionary:
	var saved_equipped := {}
	for slot in equipped:
		saved_equipped[slot] = equipped[slot].to_dict()
	return {
		"version": SAVE_VERSION,
		"gold": gold,
		"cores": cores,
		"stash": stash.map(func(item: Item) -> Dictionary: return item.to_dict()),
		"equipped": saved_equipped,
		"unlocked": unlocked,
		"shop": shop_stock.map(func(item: Item) -> Dictionary: return item.to_dict()),
		"runs": runs,
		"extractions": extractions,
		"failures": failures,
		"run_in_progress": run_in_progress,
		"char_level": char_level,
		"char_xp": char_xp,
		"open_nodes": open_nodes,
		"forms": forms,
		"loadout": loadout,
	}


## Older saves load too. Those from before the ash tree get every skill point and every core spent on the old trees back,
## with the starter powers open; items from saves before version 3 get English names.
func from_dict(data: Dictionary) -> void:
	var version := int(data.get("version", 1))
	gold = int(data.get("gold", 0))
	cores = int(data.get("cores", 0))
	stash.clear()
	stash.append_array(_read_items(data.get("stash", [])))
	equipped.clear()
	var saved_equipped: Dictionary = data.get("equipped", {})
	for slot in saved_equipped:
		# By the item's own slot, so an old "armor" item lands in the chest slot.
		var item := Item.from_dict(saved_equipped[slot])
		equipped[item.slot] = item
	# Saves before version 5 had no gloves or cloak, and a cloak was worn as chest armor: the free kit
	# fills those slots.
	if version < 5 and not equipped.is_empty():
		for slot: String in ["chest", "gloves", "cloak"]:
			if not equipped.has(slot):
				equipped[slot] = ItemGenerator.free_basic(slot)
	unlocked.clear()
	var returned := 0
	for root_id: String in data.get("unlocked", []):
		if CoreTree.NODES.has(root_id):
			unlocked.append(root_id)
		returned += CoreTree.OLD_COSTS.get(root_id, 0)
	cores += returned
	shop_stock.clear()
	shop_stock.append_array(_read_items(data.get("shop", [])))
	if version < 3:
		for item in _all_items():
			ItemGenerator.retitle(item)
	runs = int(data.get("runs", 0))
	extractions = int(data.get("extractions", 0))
	failures = int(data.get("failures", 0))
	run_in_progress = bool(data.get("run_in_progress", false))
	char_level = clampi(int(data.get("char_level", 1)), 1, MAX_CHAR_LEVEL)
	char_xp = maxi(int(data.get("char_xp", 0)), 0)
	news = ""
	if version < 6:
		_reset_skills()
		if data.has("skills"):
			news = "Your trees have grown anew: every skill point you had is free to spend again."
			if returned > 0:
				news = "Your trees have grown anew: every skill point you had and %s are free to spend again." % UiKit.count_text(returned, "core", "cores")
		return
	open_nodes.clear()
	for node_id: String in data.get("open_nodes", []):
		if SkillTree.has(node_id) and node_id not in open_nodes:
			open_nodes.append(node_id)
	open_nodes = SkillTree.rooted(open_nodes)
	forms.clear()
	var saved_forms: Dictionary = data.get("forms", {})
	for skill_id: String in saved_forms:
		if is_open(skill_id) and SkillLibrary.SKILLS.has(skill_id) and str(saved_forms[skill_id]) in SkillLibrary.FORMS:
			forms[skill_id] = saved_forms[skill_id]
	loadout.assign(["", "", "", ""])
	var saved_loadout: Array = data.get("loadout", [])
	for i in mini(saved_loadout.size(), loadout.size()):
		var skill_id := str(saved_loadout[i])
		if is_open(skill_id) and SkillLibrary.SKILLS.has(skill_id) and not SkillLibrary.is_dash(skill_id) and skill_id not in loadout:
			loadout[i] = skill_id
	_drop_unborne()


## The items of a saved list, without those that can't be read.
static func _read_items(saved: Array) -> Array[Item]:
	var items: Array[Item] = []
	for entry: Dictionary in saved:
		var item := Item.from_dict(entry)
		if item:
			items.append(item)
	return items


func save() -> void:
	if not persist:
		return
	var file := FileAccess.open(DEV_SAVE_PATH if in_dev_save else SAVE_PATH, FileAccess.WRITE)
	if file == null:
		push_error("Could not save the profile: %s" % error_string(FileAccess.get_open_error()))
		return
	file.store_string(JSON.stringify(to_dict(), "\t"))


func _reset_skills() -> void:
	open_nodes.assign(STARTER_SKILLS)
	forms.clear()
	loadout.assign(STARTER_LOADOUT)


## The most valuable thing worn, or null.
func _best_worn() -> Item:
	var best: Item = null
	for item: Item in equipped.values():
		if best == null or item.price() > best.price():
			best = item
	return best


func _all_items() -> Array[Item]:
	var items: Array[Item] = []
	items.append_array(stash)
	items.append_array(equipped.values())
	items.append_array(shop_stock)
	return items


func _commit() -> void:
	# Dev mode (temporary): the dev save never runs out of gold, cores or kinds of gear.
	if in_dev_save:
		gold = DEV_GOLD
		cores = DEV_CORES
		if not run_in_progress:
			_stock_dev_stash()
	changed.emit()
	save()


## Dev mode (temporary): puts every kind of item that's neither worn nor there yet in the dev save's
## stash, to see how they look: Common, Magic, Rare and Legendary by turns. And a rune of every kind and rarity.
func _stock_dev_stash() -> void:
	var owned := {}
	for item in stash:
		owned[item.base] = true
	for slot in equipped:
		owned[equipped[slot].base] = true
	for slot: String in ItemGenerator.BASES:
		var bases: Array = ItemGenerator.BASES[slot]
		for i in bases.size():
			if not owned.has(bases[i]):
				stash.append(ItemGenerator.roll(i % ItemGenerator.RARITY_MULTIPLIERS.size(), slot, bases[i]))
	for bough: String in Rune.KINDS:
		for rarity in Rune.PRICES.size():
			if not stash.any(func(item: Item) -> bool: return item.is_rune() and item.base == bough and item.rarity == rarity):
				stash.append(Rune.make(bough, rarity))


## Dev mode (temporary): switches between the real save and the dev save to match the setting.
## Turned on, the dev save starts as a fresh copy of the real one; at launch (resume) the dev
## save from last time is picked up again. During a run the switch waits until the run is over,
## so its result lands in the save it started from.
func _sync_dev_save(resume := false) -> void:
	if Settings.dev_mode == in_dev_save or run_in_progress:
		return
	if Settings.dev_mode:
		# A deep copy: to_dict() hands out the profile's own arrays, which the dev save then changes.
		_real_save = to_dict().duplicate(true)
		in_dev_save = true
		if resume and persist and FileAccess.file_exists(DEV_SAVE_PATH):
			_load_file(DEV_SAVE_PATH)
		else:
			from_dict(_real_save)
	else:
		in_dev_save = false
		from_dict(_real_save)
		_real_save = {}
	_commit()
