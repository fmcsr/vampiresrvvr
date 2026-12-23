class_name Item
extends RefCounted
## A piece of equipment: slot, base (what kind of thing it is: a Sword or an Axe, a Coif or a Helm),
## rarity and stat bonuses. The first bonus is the slot's implicit stat; the rest are random affixes
## that come with rarity. Armor (helmet, chest, gloves, boots) also has a durability: the armor bar is
## the sum of what's left of it, worn down by hits in a run and repaired in the camp for gold. A weapon's
## base sets how it handles (WEAPON_HANDLING); every base has its own look on the hero (HeroLook). Stored
## in the profile as a dictionary.

enum Rarity { COMMON, MAGIC, RARE, LEGENDARY }

const SLOTS: Array[String] = ["weapon", "helmet", "chest", "gloves", "boots", "cloak", "trinket"]
## The slots that hold armor (with durability).
const ARMOR_SLOTS: Array[String] = ["helmet", "chest", "gloves", "boots"]
const SLOT_NAMES := {"weapon": "Weapon", "helmet": "Helmet", "chest": "Chest armor", "gloves": "Gloves", "boots": "Boots",
		"cloak": "Cloak", "trinket": "Charm"}
const SLOT_ICONS := {"weapon": "broadsword", "helmet": "visored-helm", "chest": "leather-armor", "gloves": "long-glove",
		"boots": "boots", "cloak": "hung-cloak", "trinket": "gem-pendant"}
## Gold to repair one point of durability, by rarity.
const REPAIR_COSTS: Array[float] = [0.4, 0.6, 0.9, 1.4]
const RARITY_NAMES: Array[String] = ["Common", "Magic", "Rare", "Legendary"]
const RARITY_COLORS: Array[Color] = [
	Color(0.85, 0.85, 0.82), Color(0.45, 0.65, 1.0), Color(1.0, 0.85, 0.3), Color(1.0, 0.55, 0.15)]
const ICON_PATH := "res://ui/items/%s.png"
## Shop price; the sell price is a quarter of it.
const RARITY_PRICES: Array[int] = [60, 180, 420, 900]
## How a weapon of each base handles, as multipliers of the Sword Swing's own attack speed, damage,
## reach and arc (the sword is the measure), and a few words for its card.
const WEAPON_HANDLING := {
	"Sword": {"speed": 1.0, "damage": 1.0, "reach": 1.0, "arc": 1.0, "note": "Balanced"},
	"Axe": {"speed": 0.8, "damage": 1.3, "reach": 1.0, "arc": 0.85, "note": "Slow, heavy blows"},
	"Dagger": {"speed": 1.35, "damage": 0.75, "reach": 0.8, "arc": 0.85, "note": "Quick, light, short reach"},
	"Staff": {"speed": 0.85, "damage": 1.0, "reach": 1.25, "arc": 1.25, "note": "Long, wide sweeps, a little slow"},
}

static var _icons: Dictionary[String, Texture2D] = {}

var id := ""
var slot := "weapon"
## What kind of thing it is within its slot (one of ItemGenerator.BASES[slot]): its model, its icon
## and, for a weapon, how it handles.
var base := "Sword"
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


## Each stat's total on the item: {stat: value}.
func totals() -> Dictionary:
	var sums := {}
	for affix in affixes:
		sums[affix["stat"]] = sums.get(affix["stat"], 0.0) + float(affix["value"])
	return sums


## How it handles if it's a weapon (see WEAPON_HANDLING); empty for the rest.
func handling() -> Dictionary:
	if slot != "weapon":
		return {}
	return WEAPON_HANDLING.get(base, WEAPON_HANDLING["Sword"])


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


## Its base's icon, rendered from its model (art/blender/items.py; ui/items/), or the slot's glyph.
func icon() -> Texture2D:
	var path := ICON_PATH % base.to_lower()
	if not _icons.has(path):
		_icons[path] = load(path) if ResourceLoader.exists(path) else UiKit.icon_texture(SLOT_ICONS[slot])
	return _icons[path]


## What to tint icon() with: a render keeps its own colors, a glyph takes the rarity color.
func icon_tint() -> Color:
	return Color.WHITE if icon().resource_path.begins_with(ICON_PATH.get_base_dir()) else color()


func describe_affixes() -> Array[String]:
	var lines: Array[String] = []
	for affix in affixes:
		lines.append(Stats.describe(affix["stat"], affix["value"]))
	return lines


func to_dict() -> Dictionary:
	var data := {"id": id, "slot": slot, "base": base, "rarity": rarity, "title": title, "affixes": affixes.duplicate(true)}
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
	item.base = str(data.get("base", ""))
	item.free = bool(data.get("free", false))
	# A cloak was a kind of chest armor before it got a slot of its own.
	if item.slot == "chest" and not item.free and (item.base == "Cloak" or item.title.ends_with(" Cloak")):
		item.slot = "cloak"
	for old: String in ItemGenerator.RENAMED:
		if item.base == old or item.title.ends_with(" " + old):
			item.base = ItemGenerator.RENAMED[old]
			item.title = item.title.trim_suffix(old) + item.base
	if not item.base in ItemGenerator.BASES[item.slot]:
		item.base = ItemGenerator.base_from_title(item.slot, item.title)
	# The free kit is always today's, whatever it was when it was saved.
	if item.free:
		item.title = ItemGenerator.BASIC_TITLES[item.slot]
		item.base = ItemGenerator.BASIC_BASES[item.slot]
	for affix in data.get("affixes", []):
		item.affixes.append({"stat": str(affix["stat"]), "value": float(affix["value"])})
	if item.is_armor():
		item.max_durability = float(data.get("max_durability", ItemGenerator.base_durability(item.slot, item.rarity)))
		item.durability = clampf(float(data.get("durability", item.max_durability)), 0.0, item.max_durability)
	return item
