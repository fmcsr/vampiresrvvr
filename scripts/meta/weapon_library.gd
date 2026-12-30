class_name WeaponLibrary
extends RefCounted
## The kinds of weapon there are (item bases). Each belongs to a family, which decides how the hero stands, strikes and
## moves with it and what its special move is (StrikeMoves, SpecialLibrary); within the family every kind has a shape,
## a handling and a trait of its own. What the traits do is in WeaponTrait.

## The families, and what a card calls them.
const FAMILIES := {"Sword": "sword", "Axe": "pair of axes", "Daggers": "pair of daggers", "Spear": "spear"}
## Those that come in pairs, one for each hand.
const PAIRED: Array[String] = ["Axe", "Daggers"]

## The hero's strikes with a plain sword: damage, seconds between them, how far (m) and how wide (degrees). A kind's
## speed, damage, reach and arc multiply these; its pitch is that of the swing's sound.
const DAMAGE := 14.0
const INTERVAL := 0.47
const REACH := 3.0
const ARC := 90.0

## speed, damage, reach, arc, pitch: see above. scabbard: one hangs at his hip while he has it in hand. trait, text: the
## trait's name and what it does, with its numbers (share, times, most, seconds, distance) filled in.
const KINDS := {
	"Sword": {"family": "Sword", "speed": 1.0, "damage": 1.0, "reach": 1.0, "arc": 1.0, "pitch": 1.0, "scabbard": true,
			"trait": "Old Friend", "seconds": 1.5, "text": "Your special move is ready {seconds} s sooner."},
	"Broadsword": {"family": "Sword", "speed": 0.94, "damage": 1.08, "reach": 0.94, "arc": 1.15, "pitch": 0.93, "scabbard": true,
			"trait": "Wide Harvest", "share": 0.05, "most": 0.4, "text": "A strike does {share}% more damage for every enemy it hits, up to {most}%."},
	"Falchion": {"family": "Sword", "speed": 1.04, "damage": 1.0, "reach": 0.93, "arc": 1.0, "pitch": 0.97,
			"trait": "Butcher's Weight", "share": 0.3, "text": "The third strike of a chain does {share}% more damage."},
	"Saber": {"family": "Sword", "speed": 1.15, "damage": 0.87, "reach": 1.0, "arc": 1.05, "pitch": 1.14,
			"trait": "Full Gallop", "share": 0.04, "times": 5, "seconds": 4.0,
			"text": "Every kill makes you strike {share}% faster for {seconds} s, up to {times} times over."},
	"Estoc": {"family": "Sword", "speed": 1.12, "damage": 0.88, "reach": 1.14, "arc": 0.62, "pitch": 1.2, "scabbard": true,
			"trait": "Duelist", "share": 0.4, "text": "A strike that hits only one enemy does {share}% more damage."},
	"Headsman": {"family": "Sword", "speed": 0.84, "damage": 1.2, "reach": 0.97, "arc": 0.95, "pitch": 0.82,
			"trait": "Last Sentence", "share": 0.35, "text": "Enemies below half their health take {share}% more damage."},
	"Flamberge": {"family": "Sword", "speed": 0.9, "damage": 1.02, "reach": 1.1, "arc": 1.05, "pitch": 0.9,
			"trait": "Splitting Edge", "wound": 12.0, "seconds": 3.0, "text": "Leaves cracks that go on splitting: {wound} damage a second for {seconds} s."},
	"Greatsword": {"family": "Sword", "speed": 0.76, "damage": 1.36, "reach": 1.2, "arc": 1.12, "pitch": 0.74,
			"trait": "Make Way", "text": "Every strike throws enemies back, not only the third."},
	"Axes": {"family": "Axe", "speed": 0.94, "damage": 1.15, "reach": 0.88, "arc": 0.95, "pitch": 0.82,
			"trait": "Skull Splitter", "seconds": 0.8, "text": "The third strike of a chain stuns for {seconds} s."},
	"Hatchets": {"family": "Axe", "speed": 1.1, "damage": 0.92, "reach": 0.84, "arc": 0.9, "pitch": 1.04,
			"trait": "Light Feet", "share": 0.08, "text": "You walk {share}% faster with them in hand."},
	"Crescents": {"family": "Axe", "speed": 0.92, "damage": 1.06, "reach": 0.92, "arc": 1.2, "pitch": 0.94,
			"trait": "Moonrise", "share": 0.6, "text": "The third strike of a chain sends a cutting wave on ahead."},
	"Cleavers": {"family": "Axe", "speed": 0.98, "damage": 1.05, "reach": 0.84, "arc": 0.9, "pitch": 0.78,
			"trait": "Hacked Open", "share": 0.12, "seconds": 4.0, "text": "Those you hit take {share}% more damage from everything for {seconds} s."},
	"Twinbits": {"family": "Axe", "speed": 0.84, "damage": 1.16, "reach": 0.9, "arc": 1.0, "pitch": 0.8,
			"trait": "Both Edges", "share": 0.2, "text": "One strike in five lands a second time."},
	"Crowbills": {"family": "Axe", "speed": 0.95, "damage": 1.06, "reach": 0.9, "arc": 0.8, "pitch": 0.88,
			"trait": "Tall Prey", "share": 0.25, "text": "Bosses and stalkers take {share}% more damage."},
	"Daggers": {"family": "Daggers", "speed": 1.35, "damage": 0.75, "reach": 0.8, "arc": 0.85, "pitch": 1.3,
			"trait": "Restless Hands", "seconds": 0.15, "text": "Every strike that hits brings your special move {seconds} s nearer."},
	"Stilettos": {"family": "Daggers", "speed": 1.42, "damage": 0.66, "reach": 0.82, "arc": 0.65, "pitch": 1.45,
			"trait": "Between the Ribs", "share": 0.125, "times": 3, "text": "One hit in eight does {times} times the damage."},
	"Seaxes": {"family": "Daggers", "speed": 1.22, "damage": 0.84, "reach": 0.84, "arc": 0.9, "pitch": 1.16,
			"trait": "First Cut", "share": 0.5, "text": "Unhurt enemies take {share}% more damage."},
	"Kukris": {"family": "Daggers", "speed": 1.3, "damage": 0.74, "reach": 0.8, "arc": 1.0, "pitch": 1.22,
			"trait": "Falling Rhythm", "share": 0.04, "most": 0.32, "seconds": 2.0,
			"text": "Every strike that hits does {share}% more than the one before, up to {most}%. {seconds} s without a hit and it's gone."},
	"Sickles": {"family": "Daggers", "speed": 1.28, "damage": 0.74, "reach": 0.86, "arc": 1.15, "pitch": 1.26,
			"trait": "Gleaning", "heal": 1.0, "text": "Every kill gives you {heal} health."},
	"Fangs": {"family": "Daggers", "speed": 1.4, "damage": 0.64, "reach": 0.76, "arc": 0.8, "pitch": 1.36,
			"trait": "Bone Rot", "wound": 14.0, "seconds": 4.0, "text": "Their venom eats bone: {wound} damage a second for {seconds} s."},
	"Spear": {"family": "Spear", "speed": 0.85, "damage": 1.0, "reach": 1.25, "arc": 1.25, "pitch": 0.92,
			"trait": "Held at Bay", "share": 0.35, "seconds": 2.0, "text": "Those you hit walk {share}% slower for {seconds} s."},
	"Pike": {"family": "Spear", "speed": 0.8, "damage": 1.08, "reach": 1.48, "arc": 0.85, "pitch": 0.96,
			"trait": "Arm's Length", "share": 0.3, "distance": 3.0, "text": "Enemies more than {distance} m away take {share}% more damage."},
	"Trident": {"family": "Spear", "speed": 0.84, "damage": 1.04, "reach": 1.22, "arc": 1.15, "pitch": 0.9,
			"trait": "Skewered", "seconds": 1.2, "text": "The long thrust that ends a chain holds those it hits for {seconds} s."},
	"Glaive": {"family": "Spear", "speed": 0.92, "damage": 0.96, "reach": 1.18, "arc": 1.4, "pitch": 0.98,
			"trait": "Follow Through", "share": 0.3, "seconds": 2.5, "text": "After a roll or a dash you strike {share}% faster for {seconds} s."},
	"Halberd": {"family": "Spear", "speed": 0.74, "damage": 1.28, "reach": 1.2, "arc": 1.2, "pitch": 0.76,
			"trait": "Felled", "seconds": 1.4, "text": "The long thrust that ends a chain knocks enemies off their feet."},
	"Warscythe": {"family": "Spear", "speed": 0.82, "damage": 1.02, "reach": 1.24, "arc": 1.45, "pitch": 0.84,
			"trait": "Soul Harvest", "share": 0.25, "text": "One kill in four sends a soul at another enemy."},
}


## The kind's family; a sword's for one there is not.
static func family(base: String) -> String:
	return KINDS[base]["family"] if KINDS.has(base) else "Sword"


static func is_pair(base: String) -> bool:
	return family(base) in PAIRED


## The plain kind of a family: the first one of it.
static func plain(family_id: String) -> String:
	for base: String in KINDS:
		if KINDS[base]["family"] == family_id:
			return base
	return "Sword"


static func trait_title(base: String) -> String:
	return KINDS[base]["trait"]


static func trait_text(base: String) -> String:
	var kind: Dictionary = KINDS[base]
	var numbers := {}
	for key: String in ["share", "most", "times", "seconds", "distance", "wound", "heal"]:
		if kind.has(key):
			numbers[key] = UiKit.format_number(float(kind[key]) * (100.0 if key in ["share", "most"] else 1.0))
	return (kind["text"] as String).format(numbers)


## What a weapon does by itself in the hero's hand, its own bonuses in it: "damage" of its strikes on average, "speed"
## (strikes a second), "reach" (m), "sweep" (degrees), and "per_second", the damage it does to one enemy.
static func figures(weapon: Item) -> Dictionary:
	var kind: Dictionary = KINDS[weapon.base]
	var bonus := weapon.totals()
	var damage: float = DAMAGE * _mean(Player.CHAIN_DAMAGE) * float(kind["damage"]) * (1.0 + bonus.get("damage_pct", 0.0))
	var speed: float = float(kind["speed"]) * (1.0 + bonus.get("attack_speed_pct", 0.0)) / (INTERVAL * _mean(Player.CHAIN_TIME))
	return {"damage": damage, "speed": speed, "reach": REACH * float(kind["reach"]), "sweep": ARC * float(kind["arc"]), "per_second": damage * speed}


static func _mean(numbers: Array[float]) -> float:
	var sum := 0.0
	for number in numbers:
		sum += number
	return sum / numbers.size()
