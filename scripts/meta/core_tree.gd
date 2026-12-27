class_name CoreTree
extends RefCounted
## The core tree: the roots of the ash tree. Four roots change how a run goes rather than how the hero fights (that's the
## crown, SkillTree), and are woken for good with cores. A root wakes once one it grows from is awake; the first of each
## grows from the trunk, and the last is its great one.
## "value" is what the root's text calls {v}; with a "stat" it's added to that stat (Stats), otherwise the code that does
## what the text says asks for it. Where each root lies is in resources/skills/ash_tree.json.

const ROOTS := {
	"war": {"title": "War", "text": "What you bring to the fight"},
	"flesh": {"title": "Flesh", "text": "What it takes to stop you"},
	"fortune": {"title": "Fortune", "text": "What you carry home"},
	"paths": {"title": "Paths", "text": "How you get through"},
}
const NODES := {
	"keen_spirit": {"title": "Keen Spirit", "cost": 1, "next": [], "stat": "damage_pct", "value": 0.06, "text": "You do {v}% more damage with everything."},
	"cast_again": {"title": "Cast Again", "cost": 2, "next": ["keen_spirit"], "text": "Once at every level you can swap the boons you're offered for others."},
	"giant_slayer": {"title": "Giant Slayer", "cost": 2, "next": ["keen_spirit"], "value": 0.2, "text": "Bosses and stalkers take {v}% more damage from you."},
	"quick_hands": {"title": "Quick Hands", "cost": 2, "next": ["cast_again", "giant_slayer"], "stat": "attack_speed_pct", "value": 0.08, "text": "You strike {v}% faster."},
	"fourth_card": {"title": "Fourth Card", "cost": 3, "next": ["quick_hands"], "text": "Every level offers you four boons instead of three."},
	"first_blood": {"title": "First Blood", "cost": 3, "next": ["quick_hands"], "value": 0.5, "text": "Your first blow at an unhurt enemy does {v}% more damage."},
	"double_edge": {"title": "Double Edge", "cost": 5, "next": ["fourth_card", "first_blood"], "great": true, "value": 0.25,
			"text": "You do {v}% more damage, and take 15% more."},

	"sturdy_body": {"title": "Sturdy Body", "cost": 1, "next": [], "stat": "max_health", "value": 20.0, "text": "You have {v} more health."},
	"strong_brew": {"title": "Strong Brew", "cost": 2, "next": ["sturdy_body"], "value": 0.5, "text": "Potions heal you {v}% more."},
	"tempered_plate": {"title": "Tempered Plate", "cost": 2, "next": ["sturdy_body"], "value": 0.25, "text": "Your armor wears down {v}% slower."},
	"bone_skin": {"title": "Bone Skin", "cost": 2, "next": ["strong_brew", "tempered_plate"], "value": 0.15, "text": "Once your armor is gone, you take {v}% less damage."},
	"third_flask": {"title": "Spare Flask", "cost": 3, "next": ["bone_skin"], "value": 1.0, "text": "You can carry one more potion, and every run begins with it full."},
	"victory_feast": {"title": "Victory Feast", "cost": 3, "next": ["bone_skin"], "value": 0.5, "text": "A boss or a stalker you kill gives you back {v}% of your health."},
	"second_dawn": {"title": "Second Dawn", "cost": 5, "next": ["third_flask", "victory_feast"], "great": true, "value": 0.5,
			"text": "Once in a run, death lets you go: you rise again with half your health."},

	"greedy_eye": {"title": "Greedy Eye", "cost": 1, "next": [], "stat": "gold_pct", "value": 0.15, "text": "You find {v}% more gold."},
	"haggler": {"title": "Haggler", "cost": 2, "next": ["greedy_eye"], "value": 0.15, "text": "The shop asks {v}% less for its wares and pays {v}% more for yours."},
	"treasure_nose": {"title": "Treasure Nose", "cost": 2, "next": ["greedy_eye"], "value": 4.0, "text": "{v} more chests lie in every run."},
	"lucky_star": {"title": "Lucky Star", "cost": 2, "next": ["haggler", "treasure_nose"], "stat": "item_find_pct", "value": 0.3, "text": "Chests hold something {v}% more often."},
	"deep_bag": {"title": "Deep Bag", "cost": 3, "next": ["lucky_star"], "value": 6.0, "text": "Your bag holds {v} more things."},
	"keepsake": {"title": "Keepsake", "cost": 3, "next": ["lucky_star"], "text": "When a run fails, the best thing you wore stays with you."},
	"grave_goods": {"title": "Grave Goods", "cost": 5, "next": ["deep_bag", "keepsake"], "great": true, "value": 0.5,
			"text": "When a run fails, half its gold and experience still find their way to the camp."},

	"nimble_step": {"title": "Nimble Step", "cost": 1, "next": [], "stat": "move_speed_pct", "value": 0.05, "text": "You run {v}% faster."},
	"soul_magnet": {"title": "Soul Magnet", "cost": 2, "next": ["nimble_step"], "stat": "pickup_pct", "value": 0.3, "text": "Souls come to you from {v}% farther."},
	"open_road": {"title": "Open Road", "cost": 2, "next": ["nimble_step"], "value": 0.5, "text": "A gate lets you through in half the time."},
	"time_bender": {"title": "Time Bender", "cost": 2, "next": ["soul_magnet", "open_road"], "stat": "cooldown_pct", "value": 0.06, "text": "Your powers are ready again {v}% sooner."},
	"old_map": {"title": "Old Map", "cost": 3, "next": ["time_bender"], "text": "You always know where the next gate will open."},
	"head_start": {"title": "Head Start", "cost": 3, "next": ["time_bender"], "text": "Every run begins with a boon of your choice."},
	"ash_road": {"title": "Ash Road", "cost": 5, "next": ["old_map", "head_start"], "great": true, "text": "A gate stands open from the first moment of the run: leave whenever you like."},
}
## What the roots of the old core tree cost, by the ids older saves know: those cores are given back.
const OLD_COSTS := {"a1": 1, "a2": 2, "a3": 2, "a4": 3, "a5": 3, "a6": 4, "b1": 1, "b2": 2, "b3": 2, "b4": 3, "b5": 3, "b6": 4,
		"c1": 1, "c2": 2, "c3": 2, "c4": 3, "c5": 3, "c6": 4}


static func title(id: String) -> String:
	return NODES[id]["title"]


## What the root does, its number filled in.
static func text(id: String) -> String:
	var number := value(id)
	return (NODES[id]["text"] as String).format({"v": UiKit.format_number(number if number >= 1.0 else number * 100.0)})


static func value(id: String) -> float:
	return NODES[id].get("value", 0.0)


static func cost(id: String) -> int:
	return NODES[id]["cost"]


## The great one at a root's end.
static func is_great(id: String) -> bool:
	return NODES[id].get("great", false)


## Which of the four it belongs to.
static func root_of(id: String) -> String:
	return AshTree.layout()["roots"]["nodes"][id][0]


## The roots one grows from (none: the trunk), and those that grow from it.
static func grows_from(id: String) -> Array[String]:
	var from: Array[String] = []
	from.assign(NODES[id]["next"])
	return from


static func leads_to(id: String) -> Array[String]:
	var further: Array[String] = []
	for other: String in NODES:
		if id in NODES[other]["next"]:
			further.append(other)
	return further


static func is_reached(id: String, awake: Array[String]) -> bool:
	var from := grows_from(id)
	return from.is_empty() or from.any(func(other: String) -> bool: return other in awake)


static func can_wake(id: String, awake: Array[String], cores: int) -> bool:
	return id not in awake and is_reached(id, awake) and cores >= cost(id)


static func emblem(id: String) -> Texture2D:
	return load("res://ui/emblems/%s.png" % id)
