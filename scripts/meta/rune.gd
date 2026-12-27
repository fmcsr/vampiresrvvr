class_name Rune
extends RefCounted
## Runes: stones carved with the sign of one of the skill tree's boughs. A rune is an Item (slot "rune") that's found, bought
## and sold like any other, and set into another item's socket in the camp.
## In a weapon it counts as one more power of its bough (SkillTree.together()), gives the strikes something of the bough and
## the swing its color; in what's worn it adds to a stat. The rarer it is, the more it does. Nothing of it shows on the hero.

const SLOT := "rune"
## "weapon": what it does in a weapon, its number in values, by rarity; "stat": what it adds to in clothes, by rarity too.
const KINDS := {
	"might": {"title": "Might Rune", "color": Color(1.0, 0.82, 0.55), "weapon": "Finishers hit {v}% harder", "values": [0.10, 0.15, 0.22, 0.35],
			"stat": "armor_points", "amounts": [4.0, 6.0, 9.0, 14.0]},
	"fire": {"title": "Fire Rune", "color": Color(1.0, 0.45, 0.12), "weapon": "Strikes burn for {v} damage a second", "values": [8.0, 12.0, 18.0, 28.0],
			"stat": "strike_damage", "amounts": [1.0, 1.5, 2.0, 3.0]},
	"storm": {"title": "Storm Rune", "color": Color(0.45, 0.78, 1.0), "weapon": "Strikes freeze {v}% of enemies for a moment", "values": [0.05, 0.08, 0.12, 0.18],
			"stat": "cooldown_pct", "amounts": [0.01, 0.02, 0.03, 0.04]},
	"shadow": {"title": "Shadow Rune", "color": Color(0.62, 0.4, 1.0), "weapon": "Enemies your strikes kill give you {v} health", "values": [0.5, 0.8, 1.2, 2.0],
			"stat": "regen", "amounts": [0.1, 0.2, 0.3, 0.5]},
}
## Shop price by rarity.
const PRICES: Array[int] = [40, 110, 260, 560]
const PICTURE := "res://ui/items/rune_%s.png"
## A burn lasts so long (s), and so long the storm holds an enemy.
const BURNING := 2.0
const FREEZING := 1.2


static func make(bough: String, rarity: int) -> Item:
	var rune := Item.new()
	rune.id = ItemGenerator.new_id()
	rune.slot = SLOT
	rune.base = bough
	rune.rarity = rarity
	rune.title = KINDS[bough]["title"]
	return rune


static func color(bough: String) -> Color:
	return KINDS[bough]["color"]


static func picture(bough: String) -> Texture2D:
	return load(PICTURE % bough)


## Its number in a weapon.
static func strength(rune: Item) -> float:
	return KINDS[rune.base]["values"][rune.rarity]


static func stat(rune: Item) -> String:
	return KINDS[rune.base]["stat"]


static func amount(rune: Item) -> float:
	return KINDS[rune.base]["amounts"][rune.rarity]


## "Strikes burn for 12 damage a second".
static func weapon_text(rune: Item) -> String:
	var number := strength(rune)
	var shares: bool = (KINDS[rune.base]["weapon"] as String).contains("{v}%")
	return (KINDS[rune.base]["weapon"] as String).format({"v": UiKit.format_number(number * 100.0 if shares else number)})


## "Strike damage +1.5".
static func worn_text(rune: Item) -> String:
	return Stats.describe(stat(rune), amount(rune))
