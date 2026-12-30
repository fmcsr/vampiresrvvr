class_name SpecialLibrary
extends RefCounted
## The special move of each family of weapons (WeaponLibrary.FAMILIES): right click, or Q. It comes with the weapon in the hero's
## hand, so it takes no power slot and no skill points. What each does is a script in scripts/abilities/specials/.

const MOVES := {
	"Sword": {
		"title": "Verdict", "picture": "verdict", "color": Color(0.78, 0.86, 1.0),
		"script": "res://scripts/abilities/specials/verdict.gd",
		"text": "Drives the sword into the ground: a ring of light cuts down those close by and stuns most of the others.",
	},
	"Axe": {
		"title": "Spirit Axes", "picture": "spirit_axes", "color": Color(0.5, 0.78, 1.0),
		"script": "res://scripts/abilities/specials/spirit_axes.gd",
		"text": "Hurls a ghostly axe from each side, one after the other. They whirl across all that's ahead and stun half of those they hit.",
	},
	"Daggers": {
		"title": "Chain Storm", "picture": "chain_storm", "color": Color(1.0, 0.27, 0.13),
		"script": "res://scripts/abilities/specials/chain_storm.gd",
		"text": "Both daggers whirl round you on burning chains and throw back all they pass, then lash out once more.",
	},
	"Spear": {
		"title": "Reaping Thrust", "picture": "reaping_thrust", "color": Color(0.95, 0.8, 0.48),
		"script": "res://scripts/abilities/specials/reaping_thrust.gd",
		"text": "Whirl the spear to both sides as you go on, then slide into a long thrust.",
	},
}


static func title(family: String) -> String:
	return MOVES[family]["title"]


static func text(family: String) -> String:
	return MOVES[family]["text"]


static func color(family: String) -> Color:
	return MOVES[family]["color"]


static func picture(family: String) -> Texture2D:
	return UiKit.picture(MOVES[family]["picture"])


## Creates the node that runs the move during a run (SpecialMove.take_up() gets it ready).
static func create(family: String) -> SpecialMove:
	var script: GDScript = load(MOVES[family]["script"])
	return script.new() as SpecialMove
