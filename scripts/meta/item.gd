class_name Item
extends RefCounted
## A piece of equipment: slot, rarity and stat bonuses. The first bonus is the slot's implicit stat;
## the rest are random affixes that come with rarity. Armor (helmet, chest, boots) also has a
## durability: the armor bar is the sum of what's left of it, worn down by hits in a run and
## repaired in the camp for gold. Stored in the profile as a dictionary.

enum Rarity { COMMON, MAGIC, RARE, LEGENDARY }

const SLOTS: Array[String] = ["weapon", "helmet", "chest", "boots", "trinket"]
## The slots that hold armor (with durability).
const ARMOR_SLOTS: Array[String] = ["helmet", "chest", "boots"]
const SLOT_NAMES := {"weapon": "Weapon", "helmet": "Helmet", "chest": "Chest armor", "boots": "Boots", "trinket": "Charm"}
const SLOT_ICONS := {"weapon": "broadsword", "helmet": "visored-helm", "chest": "leather-armor", "boots": "boots",
		"trinket": "gem-pendant"}
## Gold to repair one point of durability, by rarity.
const REPAIR_COSTS: Array[float] = [0.4, 0.6, 0.9, 1.4]
const RARITY_NAMES: Array[String] = ["Common", "Magic", "Rare", "Legendary"]
const RARITY_COLORS: Array[Color] = [
	Color(0.85, 0.85, 0.82), Color(0.45, 0.65, 1.0), Color(1.0, 0.85, 0.3), Color(1.0, 0.55, 0.15)]
## Shop price; the sell price is a quarter of it.
const RARITY_PRICES: Array[int] = [60, 180, 420, 900]

var id := ""
var slot := "weapon"
var rarity: int = Rarity.COMMON
var title := ""
## [{"stat": String, "value": float}]
var affixes: Array[Dictionary] = []
## Part of the free basic kit: the camp hands these out at no cost, so they are worth
## nothing and can't be sold.
var free := false
## Armor only: what's left of it and what it has when whole (both 0 for other items).
var durability := 0.0
var max_durability := 0.0


func is_armor() -> bool:
	return slot in ARMOR_SLOTS


func is_broken() -> bool:
	return is_armor() and durability <= 0.0


## Gold to make it whole again (0 if it is whole, or not armor).
func repair_cost() -> int:
	if not is_armor():
		return 0
	return ceili((max_durability - durability) * REPAIR_COSTS[rarity])


func price() -> int:
	return 0 if free else RARITY_PRICES[rarity]


func sell_price() -> int:
	return int(price() / 4.0)


func color() -> Color:
	return RARITY_COLORS[rarity]


func rarity_name() -> String:
	return RARITY_NAMES[rarity]


func slot_name() -> String:
	return SLOT_NAMES[slot]


func icon() -> Texture2D:
	return UiKit.icon_texture(SLOT_ICONS[slot])


func describe_affixes() -> Array[String]:
	var lines: Array[String] = []
	for affix in affixes:
		lines.append(Stats.describe(affix["stat"], affix["value"]))
	return lines


func to_dict() -> Dictionary:
	var data := {"id": id, "slot": slot, "rarity": rarity, "title": title, "affixes": affixes.duplicate(true)}
	if free:
		data["free"] = true
	if is_armor():
		data["durability"] = durability
		data["max_durability"] = max_durability
	return data


static func from_dict(data: Dictionary) -> Item:
	var item := Item.new()
	item.id = str(data.get("id", ""))
	item.slot = str(data.get("slot", "weapon"))
	# Saves before the armor slots split held body armor in "armor".
	if item.slot == "armor":
		item.slot = "chest"
	item.rarity = clampi(int(data.get("rarity", 0)), Rarity.COMMON, Rarity.LEGENDARY)
	item.title = str(data.get("title", ""))
	item.free = bool(data.get("free", false))
	for affix in data.get("affixes", []):
		item.affixes.append({"stat": str(affix["stat"]), "value": float(affix["value"])})
	if item.is_armor():
		item.max_durability = float(data.get("max_durability", ItemGenerator.base_durability(item.slot, item.rarity)))
		item.durability = clampf(float(data.get("durability", item.max_durability)), 0.0, item.max_durability)
	return item
