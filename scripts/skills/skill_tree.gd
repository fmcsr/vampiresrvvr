class_name SkillTree
extends RefCounted
## The skill tree: the crown of the ash tree. Five boughs grow from its trunk, and on them hang powers (SkillLibrary), rules
## that change how the hero fights (SkillRules puts them into effect), bridges between two boughs and, near the top of each,
## its crown: a great rule with a price, of which only one can be open at a time. At its very tip hangs its epic power. A
## point opens a node next to an open one; a bridge needs both its neighbors, an epic power so many others of its bough.
## What's open stays open until it's taken back.
## Where each node hangs is in resources/skills/ash_tree.json.

enum Kind { POWER, RULE, BRIDGE, CROWN }

## The boughs from left to right: "effect" is what three of a bough's powers on the keys bring.
const BOUGHS := {
	"might": {"title": "Might", "effect": "Your finishers knock enemies to the ground."},
	"fire": {"title": "Fire", "effect": "Enemies that die burning explode."},
	"agility": {"title": "Agility", "effect": ""},
	"storm": {"title": "Storm", "effect": "Lightning leaps on from every frozen enemy you strike."},
	"shadow": {"title": "Shadow", "effect": "Enemies you strike below a fifth of their health die at once. Bosses don't."},
}
## The boughs that powers for the keys hang on: only these gather strength.
const POWER_BOUGHS: Array[String] = ["might", "fire", "storm", "shadow"]
## How much stronger a bough's powers are with none, one, two, three and four of them together (a rune in the weapon
## counts as one).
const TOGETHER: Array[float] = [0.0, 0.0, 0.15, 0.3, 0.45]
## So many of a bough bring its effect, and so many of its other powers have to be on the keys for its great one.
const FOR_EFFECT := 3
const FOR_GREAT := 2
## So many other nodes of a bough have to be open before its epic power can be.
const FOR_EPIC := 7

## The nodes that aren't powers. "next": the ones they grow from (any of them opens it; a bridge needs all).
const RULES := {
	"heavy_hand": {"title": "Heavy Hand", "next": ["piercing_arrow"], "text": "Your finisher sends a shockwave 4 m farther ahead."},
	"rhythm": {"title": "Rhythm", "next": ["piercing_arrow"], "text": "Every chain you finish makes you strike 8% faster, up to 24%, until you pause for 2 s."},
	"crushing_weight": {"title": "Crushing Weight", "next": ["earthquake_leap"], "text": "Enemies on the ground take 40% more damage."},
	"weapon_master": {"title": "Weapon Master", "next": ["earthquake_leap"], "text": "Every finisher takes 1.5 s off your weapon's special move."},
	"thick_skin": {"title": "Thick Skin", "next": ["skyfall"], "text": "Every blow does 3 less damage to you."},
	"mountain": {"title": "Mountain", "next": ["thick_skin"], "crown": true, "text": "You take 35% less damage and every strike knocks enemies back like a finisher.", "price": "You can't roll."},

	"wildfire": {"title": "Wildfire", "next": ["fire_wave"], "text": "When a burning enemy dies, the fire spreads to those near it."},
	"smoldering_steel": {"title": "Smoldering Steel", "next": ["fire_wave"], "text": "Your finishers set enemies on fire."},
	"thermal_shock": {"title": "Thermal Shock", "next": ["war_cry"], "text": "Fire on a frozen enemy breaks the ice: that blow does triple damage."},
	"backdraft": {"title": "Backdraft", "next": ["war_cry"], "text": "Every enemy that dies burning takes half a second off your Fire powers."},
	"ash_cloak": {"title": "Ash Cloak", "next": ["meteor_rain"], "text": "Whoever hits you catches fire."},
	"pyre": {"title": "Pyre", "next": ["ash_cloak"], "crown": true, "text": "Everything your weapon hits burns, for as long as you keep hitting.", "price": "The blow itself does 30% less damage."},

	"long_shadow": {"title": "Long Stride", "next": ["shadow_dash"], "text": "Your roll and your dash carry you 30% farther."},
	"thin_air": {"title": "Out of Thin Air", "next": ["shadow_dash"], "text": "Your first strike after a roll or a dash hits twice as hard."},
	"second_wind": {"title": "Second Wind", "next": ["long_shadow", "thin_air"], "text": "You can roll twice in a row before you have to catch your breath."},
	"slip_away": {"title": "Tripping Roll", "next": ["second_wind"], "text": "Enemies you roll through fall over."},
	"fleet_foot": {"title": "Fleet of Foot", "next": ["second_wind"], "text": "You run 25% faster for 2 s after a roll or a dash."},
	"battle_dance": {"title": "Battle Dance", "next": ["slip_away", "fleet_foot"], "text": "Every finisher takes 1 s off your dash."},
	"windborne": {"title": "Windborne", "next": ["battle_dance"], "crown": true, "text": "Your roll cuts everyone you pass as hard as a strike, and goes half again as far.", "price": "You have a quarter less health."},

	"ice_shards": {"title": "Ice Shards", "next": ["frost_nova"], "text": "Frozen enemies burst into shards when they die and hurt those near them."},
	"overcharge": {"title": "Overcharge", "next": ["frost_nova"], "text": "After every power, your next strike leaps on as lightning to three more enemies."},
	"cold_wind": {"title": "Cold Wind", "next": ["lightning_spear"], "text": "Enemies within 5 m of you are 25% slower."},
	"conductor": {"title": "Conductor", "next": ["lightning_spear"], "text": "All your lightning leaps to two more enemies."},
	"static": {"title": "Static", "next": ["heavens_wrath"], "text": "Every sixth strike lets lightning leap from your weapon."},
	"eye_of_the_storm": {"title": "Eye of the Storm", "next": ["static"], "crown": true, "text": "Every enemy your weapon hits takes 0.2 s off all your powers.", "price": "They no longer recharge by themselves."},

	"restless_souls": {"title": "Restless Souls", "next": ["soul_chain"], "text": "One in four enemies you kill leaves a soul that hunts another."},
	"dread": {"title": "Dread", "next": ["soul_chain"], "text": "Enemies a Shadow power has hit do a third less damage for 5 s."},
	"cruelty": {"title": "Cruelty", "next": ["blood_bond"], "text": "Enemies that can't move take 25% more damage."},
	"soul_feast": {"title": "Soul Feast", "next": ["blood_bond"], "text": "Every tenth kill gives you back 5% of your health."},
	"last_breath": {"title": "Last Breath", "next": ["ancestor_spirits"], "text": "When you fall below a quarter of your health, nothing can hurt you for 2 s. Once a minute."},
	"blood_price": {"title": "Blood Price", "next": ["last_breath"], "crown": true, "text": "You can use a power before it's ready again.", "price": "It costs 2 health for every second still missing."},

	"scorched_earth": {"title": "Scorched Earth", "next": ["earthquake_leap", "war_cry"], "bridge": true, "text": "Enemies you knock to the ground catch fire."},
	"tempered": {"title": "Tempered", "next": ["skyfall", "meteor_rain"], "bridge": true, "text": "While War Cry burns, every strike staggers enemies like a finisher."},
	"firewalk": {"title": "Firewalk", "next": ["war_cry", "second_wind"], "bridge": true, "text": "Your roll leaves fire on the ground."},
	"slipstream": {"title": "Slipstream", "next": ["second_wind", "lightning_spear"], "bridge": true, "text": "Every roll and dash lets lightning leap to the two nearest enemies."},
	"shared_pain": {"title": "Shared Pain", "next": ["lightning_spear", "blood_bond"], "bridge": true, "text": "What hurts one frozen or chained enemy hurts the others near it a quarter as much."},
	"grave_cold": {"title": "Grave Cold", "next": ["heavens_wrath", "ancestor_spirits"], "bridge": true, "text": "When a Shadow power kills, those around the dead freeze for 1.5 s."},
}
## What each power grows from; the first of each bough grows from the trunk.
const POWERS_NEXT := {
	"piercing_arrow": [], "earthquake_leap": ["heavy_hand", "rhythm"], "skyfall": ["crushing_weight", "weapon_master"],
	"wake_the_giant": ["thick_skin"],
	"fire_wave": [], "war_cry": ["wildfire", "smoldering_steel"], "meteor_rain": ["thermal_shock", "backdraft"],
	"lindworm": ["ash_cloak"],
	"shadow_dash": [], "stolen_time": ["battle_dance"],
	"frost_nova": [], "lightning_spear": ["ice_shards", "overcharge"], "heavens_wrath": ["cold_wind", "conductor"],
	"living_lightning": ["static"],
	"soul_chain": [], "blood_bond": ["restless_souls", "dread"], "ancestor_spirits": ["cruelty", "soul_feast"],
	"nightfall": ["last_breath"],
}


static func ids() -> Array[String]:
	var all: Array[String] = []
	all.assign(AshTree.layout()["crown"]["nodes"].keys())
	return all


static func has(id: String) -> bool:
	return RULES.has(id) or SkillLibrary.SKILLS.has(id)


static func kind(id: String) -> Kind:
	if SkillLibrary.SKILLS.has(id):
		return Kind.POWER
	return Kind.CROWN if RULES[id].has("crown") else Kind.BRIDGE if RULES[id].has("bridge") else Kind.RULE


static func title(id: String) -> String:
	return SkillLibrary.title(id) if SkillLibrary.SKILLS.has(id) else RULES[id]["title"]


static func text(id: String) -> String:
	return SkillLibrary.info(id)["text"] if SkillLibrary.SKILLS.has(id) else RULES[id]["text"]


## What a crown costs the hero ("" for everything else).
static func price(id: String) -> String:
	return RULES[id].get("price", "") if RULES.has(id) else ""


## The bough a node hangs on; a bridge hangs on two.
static func boughs(id: String) -> PackedStringArray:
	return (AshTree.layout()["crown"]["nodes"][id][0] as String).split("+")


static func bough_title(bough: String) -> String:
	return BOUGHS[bough]["title"]


## The nodes one grows from (none: the trunk).
static func grows_from(id: String) -> Array[String]:
	var from: Array[String] = []
	from.assign(POWERS_NEXT[id] if POWERS_NEXT.has(id) else RULES[id]["next"])
	return from


## The nodes that grow from one.
static func leads_to(id: String) -> Array[String]:
	return ids().filter(func(other: String) -> bool: return id in grows_from(other))


## Is a node next to what's open? A bridge has to touch both its boughs, and an epic power needs enough of its own.
static func is_reached(id: String, open: Array[String]) -> bool:
	var from := grows_from(id)
	if SkillLibrary.SKILLS.has(id) and SkillLibrary.is_epic(id) and open_beside(id, open) < FOR_EPIC:
		return false
	if from.is_empty():
		return true
	if kind(id) == Kind.BRIDGE:
		return from.all(func(other: String) -> bool: return other in open)
	for other in from:
		if other in open:
			return true
	return false


## How many other nodes of an epic power's bough are open.
static func open_beside(id: String, open: Array[String]) -> int:
	return open.filter(func(other: String) -> bool: return other != id and boughs(other) == boughs(id)).size()


## Would everything open still hang on the trunk without this node?
static func holds_without(id: String, open: Array[String]) -> bool:
	var left := open.duplicate()
	left.erase(id)
	return left.size() == rooted(left).size()


## Those of the open nodes that hang on the trunk.
static func rooted(open: Array[String]) -> Array[String]:
	var held: Array[String] = []
	var found := true
	while found:
		found = false
		for id in open:
			if id not in held and is_reached(id, held):
				held.append(id)
				found = true
	return held


## How many powers of each bough stand together: those on the keys, and the rune in the weapon in hand (or null).
static func together(loadout: Array[String], weapon: Item) -> Dictionary[String, int]:
	var counts: Dictionary[String, int] = {}
	for id in loadout:
		if id != "":
			counts[SkillLibrary.bough(id)] = counts.get(SkillLibrary.bough(id), 0) + 1
	if weapon:
		for rune in weapon.set_runes():
			counts[rune.base] = counts.get(rune.base, 0) + 1
	return counts


## May a great power stay on the keys with what else is there? (Powers that aren't great always may.)
static func is_borne(id: String, loadout: Array[String]) -> bool:
	if not SkillLibrary.is_great(id):
		return true
	var others := loadout.filter(func(other: String) -> bool: return other != "" and other != id and SkillLibrary.bough(other) == SkillLibrary.bough(id))
	return others.size() >= FOR_GREAT


## What the dash becomes: the bough most powers on the keys are of (the first on the keys, of equals); Shadow with none.
static func dash_bough(loadout: Array[String]) -> String:
	var counts := together(loadout, null)
	var most := "shadow"
	var count := 0
	for id in loadout:
		if id != "" and SkillLibrary.bough(id) in POWER_BOUGHS and counts[SkillLibrary.bough(id)] > count:
			most = SkillLibrary.bough(id)
			count = counts[most]
	return most


static func open_crown(open: Array[String]) -> String:
	for id in open:
		if kind(id) == Kind.CROWN:
			return id
	return ""


## The picture on a node that isn't a power.
static func emblem(id: String) -> Texture2D:
	return load("res://ui/emblems/%s.png" % id)
