class_name SkillLibrary
extends RefCounted
## The powers: what each does, the bough of the skill tree it hangs on (SkillTree) and the three forms it can take. A power
## works without a form; one is chosen in the camp, for free. A great power is only on a key while two other powers of its
## bough are. An epic one hangs at its bough's tip and opens once enough of the bough is (SkillTree.FOR_EPIC); it goes on
## any key.

const SKILLS := {
	"piercing_arrow": {
		"title": "Piercing Arrow", "bough": "might", "color": Color(1.0, 0.8, 0.42),
		"script": "res://scripts/abilities/piercing_arrow.gd",
		"cast": ["Bow", 0.7],
		"text": "An arrow that goes through every enemy up to 16 m away and stuns them. Hold the key and it hits up to 50% harder.",
		"forms": [
			["Fan of Arrows", "Two more arrows fly to the sides, each with 60% of the damage."],
			["Momentum", "Each enemy it goes through makes it hit the next 12% harder, up to 60%."],
			["Splinters", "Where the arrow stops it bursts and hits everyone within 3 m."],
		],
	},
	"earthquake_leap": {
		"title": "Earthquake Leap", "bough": "might", "color": Color(0.85, 0.6, 0.3),
		"script": "res://scripts/abilities/earthquake_leap.gd",
		"text": "A high leap to where you aim. The landing knocks everyone near it to the ground. Nothing hurts you in the air.",
		"forms": [
			["Aftershock", "The ground there shakes for 3 more seconds and hurts whoever stands on it."],
			["Winged Leap", "It's ready again 3 s sooner."],
			["Fault Line", "The quake runs on: the ground breaks once more, 5 m farther ahead."],
		],
	},
	"skyfall": {
		"title": "Skyfall", "bough": "might", "color": Color(1.0, 0.56, 0.36), "great": true,
		"script": "res://scripts/abilities/skyfall.gd",
		"text": "You leap out of sight and come down like a meteor: heavy damage, and whoever lives is stunned.",
		"forms": [
			["Molten Crater", "The crater burns for 4 s and hurts enemies standing in it."],
			["Second Impact", "A second shockwave hits the same place a moment later."],
			["Twice Fallen", "For 4 s after the landing you can leap once more, with half the force."],
		],
	},
	"wake_the_giant": {
		"title": "Wake the Giant", "bough": "might", "color": Color(1.0, 0.66, 0.3), "epic": true,
		"script": "res://scripts/abilities/wake_the_giant.gd",
		"cast": ["Roar", 0.8],
		"text": "A giant of old rises behind you and stays for 8 s. Every strike you make he makes too, and the ground breaks under his weapon.",
		"forms": [
			["Long Memory", "He stays 4 s longer."],
			["Earthshaker", "His finishers knock down everyone they reach."],
			["Standing Stone", "While he stands behind you, you take half as much damage."],
		],
	},
	"fire_wave": {
		"title": "Fire Wave", "bough": "fire", "color": Color(1.0, 0.45, 0.15),
		"script": "res://scripts/abilities/fire_wave.gd",
		"cast": ["Cast_Shoot", 0.5],
		"text": "A wave of flame rolls out ahead of you and throws enemies back.",
		"forms": [
			["Embers", "Enemies it hits burn for 3 s."],
			["Firestorm", "The wave opens to a half circle. It takes 1 s longer to be ready again."],
			["Dragon's Breath", "Hold the key: the flames keep pouring out for up to 3 s while you walk and turn."],
		],
	},
	"war_cry": {
		"title": "War Cry", "bough": "fire", "color": Color(1.0, 0.3, 0.3),
		"script": "res://scripts/abilities/war_cry.gd",
		"cast": ["Roar", 0.8],
		"text": "A roar throws back everyone near you. For 7 s your weapon burns: you hit 25% harder and faster.",
		"forms": [
			["Terror", "Those it reaches flee from you for 3 s."],
			["Battle Fury", "Every kill makes the fire last half a second longer."],
			["Called to Arms", "It also readies your weapon's special move."],
		],
	},
	"meteor_rain": {
		"title": "Meteor Rain", "bough": "fire", "color": Color(1.0, 0.52, 0.22), "great": true,
		"script": "res://scripts/abilities/meteor_rain.gd",
		"text": "You raise your weapon, and for 5 s small meteors rain down on the enemies around you. Nothing hurts you until it ends.",
		"forms": [
			["Shower", "Twice as many meteors fall."],
			["Heavy Stones", "Bigger meteors that hit a wider area."],
			["Pointing Hand", "They fall where you aim, wherever that is."],
		],
	},
	"lindworm": {
		"title": "Lindworm", "bough": "fire", "color": Color(1.0, 0.42, 0.12), "epic": true,
		"script": "res://scripts/abilities/lindworm.gd",
		"text": "A serpent of molten rock breaks out of the ground, rears up over you and dives into the horde where you aim.",
		"forms": [
			["Hungry", "It dives once more, where most of those left stand, for two thirds of the damage."],
			["Molten Wake", "Where it dives lava stays for 5 s and burns whoever stands in it."],
			["Twin Worms", "Two of them come, from both sides, each with two thirds of the damage."],
		],
	},
	"shadow_dash": {
		"title": "Dash", "bough": "agility", "color": Color(0.6, 0.4, 1.0),
		"script": "res://scripts/abilities/shadow_dash.gd",
		"text": "On Shift: a long dash toward the mouse. Nothing hurts you on the way, and you cut everyone you pass.",
		"dash": true,
	},
	"stolen_time": {
		"title": "Stolen Time", "bough": "agility", "color": Color(0.62, 0.86, 1.0), "epic": true,
		"script": "res://scripts/abilities/stolen_time.gd",
		"cast": ["Roar", 0.6],
		"text": "Time stands still for everyone but you for 4 s. Every blow you land waits, and when time moves again they all strike at once.",
		"forms": [
			["Held Breath", "It lasts 1.5 s longer."],
			["Gathered Force", "Every blow waiting on an enemy makes them all hit it 5% harder, up to 50%."],
			["Quick Hands", "Your other powers are ready three times as fast while it lasts."],
		],
	},
	"frost_nova": {
		"title": "Frost Nova", "bough": "storm", "color": Color(0.45, 0.85, 1.0),
		"script": "res://scripts/abilities/frost_nova.gd",
		"cast": ["Cast_Raise", 0.45],
		"text": "Ice bursts out of the ground around you and freezes everyone in it for 2.5 s.",
		"forms": [
			["Shatter", "Frozen enemies take 25% more damage, whatever froze them."],
			["Frost Burst", "The ice reaches 40% farther."],
			["Second Frost", "2 s later the ice bursts out again, where you stand by then."],
		],
	},
	"lightning_spear": {
		"title": "Lightning Spear", "bough": "storm", "color": Color(0.5, 0.78, 1.0),
		"script": "res://scripts/abilities/lightning_spear.gd",
		"cast": ["Cast_Shoot", 0.62],
		"text": "You hurl a spear of lightning. Where it strikes, the lightning leaps on from enemy to enemy.",
		"forms": [
			["Storm Rod", "The spear stays in the ground for 4 s and strikes whoever comes near it."],
			["Long Chain", "The lightning leaps to twice as many."],
			["Stunning Bolt", "Everyone it strikes is stunned for 1 s."],
		],
	},
	"heavens_wrath": {
		"title": "Heaven's Wrath", "bough": "storm", "color": Color(1.0, 0.85, 0.35), "great": true,
		"script": "res://scripts/abilities/heavens_wrath.gd",
		"text": "A moment after you call it, the sky opens and strikes where you aimed.",
		"forms": [
			["Triple Strike", "Three smaller blows land one after another; together they do more."],
			["Apocalypse", "It's ready again 15 s sooner."],
			["Open Sky", "For 5 s lightning goes on striking one enemy after another there."],
		],
	},
	"living_lightning": {
		"title": "Living Lightning", "bough": "storm", "color": Color(0.42, 0.72, 1.0), "epic": true,
		"script": "res://scripts/abilities/living_lightning.gd",
		"text": "You turn into lightning and leap through eight enemies. Then you strike the ground where you began and throw down everyone near it.",
		"forms": [
			["Wildfire Bolt", "Every enemy it kills adds a leap, up to sixteen."],
			["Thunderclap", "The last blow reaches half again as far and hits half again as hard."],
			["Numbing Touch", "Everyone you leap through is stunned for 2 s."],
		],
	},
	"soul_chain": {
		"title": "Soul Chain", "bough": "shadow", "color": Color(0.55, 0.9, 0.85),
		"script": "res://scripts/abilities/soul_chain.gd",
		"text": "You rise off the ground and chains burst out of you to every side. They hurt all they seize and drag them to you.",
		"forms": [
			["Shackles", "Those it drags in can't move for 1.5 s."],
			["Soul Harvest", "Every enemy it drags in gives you 1 health."],
			["Gallows", "Those it drags in are thrown to the ground."],
		],
	},
	"blood_bond": {
		"title": "Blood Bond", "bough": "shadow", "color": Color(0.92, 0.17, 0.13),
		"script": "res://scripts/abilities/blood_bond.gd",
		"cast": ["Block", 0.5],
		"text": "For 7 s every enemy you hit gives you blood: a tenth of the damage you do comes back as health.",
		"forms": [
			["Red Harvest", "Health you draw past full becomes a shield of up to 40."],
			["Blood Debt", "When it ends, the blood bursts out of you and does three times what it healed."],
			["Bloodlust", "You strike 25% faster while it lasts."],
		],
	},
	"ancestor_spirits": {
		"title": "Ancestor Spirits", "bough": "shadow", "color": Color(0.62, 0.62, 1.0), "great": true,
		"script": "res://scripts/abilities/ancestor_spirits.gd",
		"cast": ["Cast_Raise", 0.8],
		"text": "Three of your forebears rise out of the ground and fight beside you for 10 s.",
		"forms": [
			["War Band", "Five of them come."],
			["Last Stand", "Each bursts when their time is up and hurts everyone near."],
			["Shield Wall", "While they fight you take 40% less damage."],
		],
	},
	"nightfall": {
		"title": "Nightfall", "bough": "shadow", "color": Color(0.5, 0.28, 1.0), "epic": true,
		"script": "res://scripts/abilities/nightfall.gd",
		"text": "You rise straight up, dissolve into shadow and sweep through everything ahead of you. Whoever is in your way falls.",
		"forms": [
			["There and Back", "You sweep back to where you began, with two thirds of the force."],
			["Long Night", "The way is half again as long and as wide."],
			["Reaping", "Every enemy it kills gives you 3 health."],
		],
	},
}

## The power that, once learned, has its own key (Shift) and needs no slot.
const DASH_SKILL := "shadow_dash"
## What the dash becomes when most of the powers on the keys are of a bough.
const DASHES := {
	"shadow": ["Shadow Dash", "You hit 30% harder for 2 s after it."],
	"fire": ["Flame Dash", "It leaves fire burning behind you."],
	"storm": ["Storm Dash", "Those you pass are stunned, and lightning leaps on from them."],
	"might": ["Crushing Dash", "Those in your way are knocked down, and the ground breaks where you stop."],
}
const FORMS: Array[String] = ["a", "b", "c"]
## Powers that took another one's place, by the id older saves know.
const REPLACED := {"bone_shield": "blood_bond", "ice_armor": "blood_bond", "sword_rain": "meteor_rain"}


## The id a saved power goes by now.
static func current_id(saved_id: String) -> String:
	return REPLACED.get(saved_id, saved_id)


## True for the dash: it needs no slot.
static func is_dash(skill_id: String) -> bool:
	return SKILLS.get(skill_id, {}).get("dash", false)


static func info(skill_id: String) -> Dictionary:
	return SKILLS[skill_id]


## Upper-body animation played when the power fires: [animation, seconds], or [] when the
## power animates itself (Soul Chain, the dash, Earthquake Leap, Skyfall, what's called from the sky).
static func cast_animation(skill_id: String) -> Array:
	return info(skill_id).get("cast", [])


static func title(skill_id: String) -> String:
	return SKILLS[skill_id]["title"]


static func color(skill_id: String) -> Color:
	return SKILLS[skill_id]["color"]


static func bough(skill_id: String) -> String:
	return SKILLS[skill_id]["bough"]


## The power's picture (ui/powers/, named by its id).
static func picture(skill_id: String) -> Texture2D:
	return UiKit.picture(skill_id)


static func is_great(skill_id: String) -> bool:
	return SKILLS[skill_id].get("great", false)


static func is_epic(skill_id: String) -> bool:
	return SKILLS[skill_id].get("epic", false)


## Every power that goes on a key, bough by bough, and the epic ones last.
static func slotted_ids() -> Array[String]:
	var ids: Array[String] = []
	for skill_id: String in SKILLS:
		if not is_dash(skill_id) and not is_epic(skill_id):
			ids.append(skill_id)
	return ids + epic_ids()


static func epic_ids() -> Array[String]:
	var ids: Array[String] = []
	ids.assign(SKILLS.keys().filter(is_epic))
	return ids


## A form's name and what it does; form is "a", "b" or "c".
static func form_title(skill_id: String, form: String) -> String:
	return SKILLS[skill_id]["forms"][FORMS.find(form)][0]


static func form_text(skill_id: String, form: String) -> String:
	return SKILLS[skill_id]["forms"][FORMS.find(form)][1]


static func has_forms(skill_id: String) -> bool:
	return SKILLS[skill_id].has("forms")


## Creates the node that runs the power during a run.
static func create_ability(skill_id: String) -> Ability:
	var script: GDScript = load(SKILLS[skill_id]["script"])
	return script.new() as Ability
