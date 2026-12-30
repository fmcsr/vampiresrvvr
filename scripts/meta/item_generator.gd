class_name ItemGenerator
extends RefCounted
## Generates random items. Each slot has an implicit stat; higher rarity means bigger values
## plus random extra affixes (Magic 1, Rare 2, Legendary 3). Armor gets a durability by slot and
## rarity, give or take 15%.

enum Source { CHEST, MINI_BOSS, FINAL_BOSS, SHOP, ELITE }

## The kinds of thing each slot holds: weapons by family, everything else light ones first. Each has its own model, icon and look on the hero.
const BASES := {
	"weapon": ["Sword", "Broadsword", "Falchion", "Saber", "Estoc", "Headsman", "Flamberge", "Greatsword",
			"Axes", "Hatchets", "Crescents", "Cleavers", "Twinbits", "Crowbills",
			"Daggers", "Stilettos", "Seaxes", "Kukris", "Sickles", "Fangs",
			"Spear", "Pike", "Trident", "Glaive", "Halberd", "Warscythe"],
	"helmet": ["Circlet", "Cap", "Coif", "Warhat", "Helm", "Barbute", "Sallet", "Greathelm", "Hornhelm", "Wolfhead"],
	"chest": ["Tunic", "Gambeson", "Robe", "Furs", "Brigandine", "Scalemail", "Hauberk", "Lamellar", "Cuirass", "Plate"],
	"gloves": ["Bracers", "Gloves", "Cuffs", "Vambraces", "Gauntlets"],
	"boots": ["Boots", "Furboots", "Greaves", "Treads", "Sabatons"],
	"cloak": ["Cloak", "Mantle", "Drape", "Shroud", "Bearskin"],
	"trinket": ["Charm", "Ring", "Amulet", "Talisman"],
}
## The slot's implicit stat; if there are several, one is picked at random.
const IMPLICITS := {
	"weapon": ["damage_pct"],
	"helmet": ["max_health", "regen"],
	"chest": ["max_health", "damage_reduction_pct"],
	"gloves": ["attack_speed_pct"],
	"boots": ["move_speed_pct"],
	"cloak": ["damage_reduction_pct", "item_find_pct"],
	"trinket": ["cooldown_pct", "pickup_pct", "gold_pct"],
}
## Armor's durability on a Common piece (scaled by the rarity multiplier).
const DURABILITY := {"helmet": 22.0, "chest": 35.0, "gloves": 13.0, "boots": 15.0}
## Value range (min, max) on a Common item; scaled up by the rarity multiplier.
const RANGES := {
	"damage_pct": [0.04, 0.10],
	"max_health": [10.0, 25.0],
	"move_speed_pct": [0.03, 0.06],
	"cooldown_pct": [0.03, 0.06],
	"attack_speed_pct": [0.05, 0.12],
	"area_pct": [0.05, 0.10],
	"pickup_pct": [0.10, 0.25],
	"regen": [0.2, 0.5],
	"damage_reduction_pct": [0.02, 0.05],
	"gold_pct": [0.05, 0.15],
	"item_find_pct": [0.05, 0.15],
}
const RARITY_MULTIPLIERS: Array[float] = [1.0, 1.25, 1.5, 2.0]
const EXTRA_AFFIXES: Array[int] = [0, 1, 2, 3]
## Rarity weights by source: Common, Magic, Rare, Legendary.
const DROP_WEIGHTS := {
	Source.CHEST: [0.0, 70.0, 25.0, 5.0],
	Source.MINI_BOSS: [0.0, 30.0, 60.0, 10.0],
	Source.FINAL_BOSS: [0.0, 0.0, 60.0, 40.0],
	Source.SHOP: [0.0, 65.0, 30.0, 5.0],
	Source.ELITE: [0.0, 45.0, 45.0, 10.0],
}
## How likely a boss, an elite or a chest is to leave a rune.
const RUNE_CHANCES := {Source.CHEST: 0.12, Source.MINI_BOSS: 1.0, Source.FINAL_BOSS: 1.0, Source.ELITE: 0.5}
## A rune's rarity weights: they turn up Common too.
const RUNE_WEIGHTS := {
	Source.CHEST: [50.0, 35.0, 13.0, 2.0],
	Source.MINI_BOSS: [0.0, 55.0, 38.0, 7.0],
	Source.FINAL_BOSS: [0.0, 0.0, 65.0, 35.0],
	Source.SHOP: [40.0, 40.0, 17.0, 3.0],
	Source.ELITE: [20.0, 50.0, 26.0, 4.0],
}
## The adjective in an item's name is chosen by its first extra affix.
const ADJECTIVES := {
	"damage_pct": "Keen", "max_health": "Sturdy", "move_speed_pct": "Nimble", "cooldown_pct": "Wise",
	"attack_speed_pct": "Swift", "area_pct": "Vast", "pickup_pct": "Magnetic", "regen": "Renewing",
	"damage_reduction_pct": "Warded", "gold_pct": "Greedy", "item_find_pct": "Lucky",
}
const LEGENDARY_NAMES: Array[String] = ["Shadoweater", "Ember Heart", "Frost Claw", "Bone King's", "Eternal Night", "Cursed"]
## Common items that are always for sale in the shop, and their bases: what the hero is drawn in (a navy
## tunic under a cloak with a wolf's pelt on its shoulders, an iron circlet, bracers and boots), with a
## sword and a charm.
const BASIC_TITLES := {"weapon": "Rusty Sword", "helmet": "Tarnished Circlet", "chest": "Weathered Tunic", "gloves": "Scuffed Bracers",
		"boots": "Worn Boots", "cloak": "Ragged Cloak", "trinket": "Bone Charm"}
const BASIC_BASES := {"weapon": "Sword", "helmet": "Circlet", "chest": "Tunic", "gloves": "Bracers", "boots": "Boots", "cloak": "Cloak",
		"trinket": "Charm"}
## Bases that are no more, and what became of them: older saves hold them.
const RENAMED := {"Hood": "Circlet", "Jerkin": "Brigandine", "Longcoat": "Brigandine", "Staff": "Spear", "Dagger": "Daggers", "Axe": "Axes"}


## The shop's basic item: fixed name and a fixed value in the middle of the range.
static func basic(slot: String) -> Item:
	var item := Item.new()
	item.id = new_id()
	item.slot = slot
	item.rarity = Item.Rarity.COMMON
	item.base = BASIC_BASES[slot]
	item.title = BASIC_TITLES[slot]
	var stat: String = IMPLICITS[slot][0]
	var bounds: Array = RANGES[stat]
	item.affixes.append({"stat": stat, "value": _round(stat, lerpf(bounds[0], bounds[1], 0.5))})
	if item.is_armor():
		item.max_durability = base_durability(slot, item.rarity)
		item.durability = item.max_durability
	return item


## The base an item's title names (its last word, "Bone King's Treads"), or the slot's first one
## (saves from before items kept their base, and the old free "Leather Cap").
static func base_from_title(slot: String, title: String) -> String:
	var words := title.split(" ", false)
	var last := words[-1] if not words.is_empty() else ""
	var bases: Array = BASES.get(slot, ["Sword"])
	return last if last in bases else bases[0]


## What a whole piece of armor of this slot and rarity holds.
static func base_durability(slot: String, rarity: int) -> float:
	return roundf(float(DURABILITY.get(slot, 0.0)) * RARITY_MULTIPLIERS[rarity])


## A basic item from the free kit (see Profile.take_free_basic).
static func free_basic(slot: String) -> Item:
	var item := basic(slot)
	item.free = true
	return item


## Gives an item from an older (Turkish) save a fresh English title.
static func retitle(item: Item) -> void:
	if item.affixes.is_empty():
		return
	if item.rarity == Item.Rarity.COMMON and item.affixes.size() == 1:
		item.title = BASIC_TITLES[item.slot]
	else:
		item.title = _make_title(item)


static func roll_drop(source: Source) -> Item:
	return roll(_pick_rarity(DROP_WEIGHTS[source]))


## The shop's wares: count things to wear, and rune_count runes, each of another bough.
static func roll_shop_stock(count: int, rune_count: int) -> Array[Item]:
	var stock: Array[Item] = []
	for i in count:
		stock.append(roll_drop(Source.SHOP))
	var boughs := Rune.KINDS.keys()
	boughs.shuffle()
	for i in mini(rune_count, boughs.size()):
		stock.append(Rune.make(boughs[i], _pick_rarity(RUNE_WEIGHTS[Source.SHOP])))
	return stock


## A rune from source, or null if there's none this time.
static func roll_rune(source: Source) -> Item:
	if randf() >= RUNE_CHANCES[source]:
		return null
	return Rune.make(Rune.KINDS.keys().pick_random(), _pick_rarity(RUNE_WEIGHTS[source]))


## A random item, of any slot and kind unless they're given.
static func roll(rarity: int, slot := "", base := "") -> Item:
	var item := Item.new()
	item.id = new_id()
	item.slot = slot if slot != "" else Item.SLOTS.pick_random()
	item.rarity = rarity
	item.base = base if base != "" else (BASES[item.slot] as Array).pick_random()
	var implicit: String = (IMPLICITS[item.slot] as Array).pick_random()
	item.affixes.append(_roll_affix(implicit, rarity))
	var pool: Array = RANGES.keys().filter(func(stat: String) -> bool: return stat != implicit)
	pool.shuffle()
	for i in EXTRA_AFFIXES[rarity]:
		item.affixes.append(_roll_affix(pool[i], rarity))
	item.title = _make_title(item)
	if item.is_armor():
		item.max_durability = roundf(base_durability(item.slot, rarity) * randf_range(0.85, 1.15))
		item.durability = item.max_durability
	return item


## A random piece of armor (one of Item.ARMOR_SLOTS) from source's rarities.
static func roll_armor(source: Source) -> Item:
	return roll(_pick_rarity(DROP_WEIGHTS[source]), Item.ARMOR_SLOTS.pick_random())


static func _roll_affix(stat: String, rarity: int) -> Dictionary:
	var bounds: Array = RANGES[stat]
	var value: float = randf_range(bounds[0], bounds[1]) * RARITY_MULTIPLIERS[rarity]
	return {"stat": stat, "value": _round(stat, value)}


static func _round(stat: String, value: float) -> float:
	match stat:
		"max_health":
			return roundf(value)
		"regen":
			return snappedf(value, 0.1)
	return maxf(snappedf(value, 0.01), 0.01)


static func _make_title(item: Item) -> String:
	if item.rarity == Item.Rarity.LEGENDARY:
		return "%s %s" % [LEGENDARY_NAMES.pick_random(), item.base]
	var key: String = item.affixes[1]["stat"] if item.affixes.size() > 1 else item.affixes[0]["stat"]
	return "%s %s" % [ADJECTIVES[key], item.base]


static func _pick_rarity(weights: Array) -> int:
	var total := 0.0
	for weight in weights:
		total += weight
	var roll_value := randf() * total
	for i in weights.size():
		roll_value -= weights[i]
		if roll_value <= 0.0 and weights[i] > 0.0:
			return i
	return weights.size() - 1


static func new_id() -> String:
	return "%d-%d" % [Time.get_ticks_usec(), randi()]
