class_name HeroLook
extends RefCounted
## The hero's body: the model every view of the hero shows (a run, the inventory's doll, the camp's
## preview; models/hero/hero.gltf, built by art/blender/hero.py) and the gear it wears. The meshes of
## the worn helmet, chest armor, gloves, boots and cloak show and the rest hide, and the weapon in hand
## takes the worn one's shape. The tunic's panels, the sash and the cloak swing as cloth (HeroCloth).

const MODEL_SCENE := preload("res://models/hero/hero.gltf")
## The hero is 1.82 m tall at scale 1; this brings it to the 2 m of the collision capsule.
const SCALE := 2.0 / 1.82
## How much his cloth and leather glint (the engine's usual is 0.5): under the game's strong, cool light
## more of it would wash the dark navy out.
const GLOSS := 0.15
## Which of the hero model's meshes each worn base shows, by slot ("" for none worn): the rest of a
## slot's meshes are hidden, and those no slot names (the head, the hands, the eyes, the trousers)
## always show. The navy tunic and the red sash stay under most chest armor, and his hair and beard
## show wherever a helmet leaves them free. Built by art/blender/hero_*.py (keep in step with LOOKS in
## hero_gear.py).
const WORN := {
	"helmet": {"": ["Hair", "Beard"], "Circlet": ["Hair", "Beard", "Circlet"], "Cap": ["Beard", "Cap"], "Coif": ["Coif", "Whiskers"],
		"Warhat": ["Coif", "Whiskers", "Warhat"], "Helm": ["Coif", "Whiskers", "Helm"], "Barbute": ["Whiskers", "Barbute"],
		"Sallet": ["Coif", "Sallet"], "Greathelm": ["Greathelm"], "Hornhelm": ["Beard", "Hornhelm"], "Wolfhead": ["Beard", "Wolfhead"]},
	"chest": {"": ["Shirt", "Sash", "Sash_Back"], "Tunic": ["Coat", "Skirts", "Sash", "Sash_Back"],
		"Gambeson": ["Gambeson", "Skirts", "Sash", "Sash_Back"], "Robe": ["Robe", "Robe_Skirts", "Sash", "Sash_Back"],
		"Furs": ["Torso", "Furs", "Furs_Back", "Sash", "Sash_Back"],
		"Brigandine": ["Coat", "Skirts", "Sash", "Sash_Back", "Brigandine", "Brigandine_Shoulders_L", "Brigandine_Shoulders_R"],
		"Scalemail": ["Coat", "Skirts", "Sash", "Sash_Back", "Scalemail", "Scalemail_Shoulders_L", "Scalemail_Shoulders_R"],
		"Hauberk": ["Coat", "Skirts", "Sash", "Sash_Back", "Mail", "Mail_Shoulders_L", "Mail_Shoulders_R"],
		"Lamellar": ["Coat", "Skirts", "Sash", "Sash_Back", "Lamellar", "Lamellar_Shoulders_L", "Lamellar_Shoulders_R"],
		"Cuirass": ["Coat", "Skirts", "Sash", "Sash_Back", "Cuirass", "Cuirass_Shoulders_L", "Cuirass_Shoulders_R"],
		"Plate": ["Coat", "Skirts", "Sash", "Sash_Back", "Plate", "Plate_Back", "Plate_Shoulders_L", "Plate_Shoulders_R"]},
	"gloves": {"": [], "Bracers": ["Bracers"], "Gloves": ["Gloves"], "Cuffs": ["Cuffs", "Cuffs_Elbows"], "Vambraces": ["Vambraces", "Vambraces_Elbows"],
		"Gauntlets": ["Gauntlets"]},
	"boots": {"": ["Wraps"], "Boots": ["Boots"], "Furboots": ["Furboots"], "Greaves": ["Boots", "Greaves"], "Treads": ["Treads"],
		"Sabatons": ["Sabatons"]},
	"cloak": {"": [], "Cloak": ["Cape", "Pelt"], "Mantle": ["Mantle"], "Drape": ["Drape"], "Shroud": ["Shroud"], "Bearskin": ["Bearskin"]},
}
## What a thing worn leaves no room for, by the end of the meshes' names: cloaks lie on his shoulders,
## where some armor has plates (the drape on the left one only), and the long ones hang right down his
## back, where the sash's knot and thick fur would show through them; the robe's wide sleeves have no
## room for elbow guards. Keep in step with COVERS in hero_gear.py.
const COVERS := {
	"Cloak": ["_Shoulders_L", "_Shoulders_R", "_Back"], "Shroud": ["_Shoulders_L", "_Shoulders_R", "_Back"],
	"Bearskin": ["_Shoulders_L", "_Shoulders_R", "_Back"], "Mantle": ["_Shoulders_L", "_Shoulders_R"], "Drape": ["_Shoulders_L"],
	"Robe": ["_Elbows"],
}
## The scabbard at the hip only shows with a sword in hand.
const SCABBARD := "Scabbard"


## A hero in the gear worn, scaled for the game and facing +Z like any model.
static func create() -> Node3D:
	var model := MODEL_SCENE.instantiate() as Node3D
	model.scale = Vector3.ONE * SCALE
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for surface in mesh.mesh.get_surface_count():
			var material := mesh.mesh.surface_get_material(surface) as BaseMaterial3D
			if material:
				material.metallic_specular = GLOSS
				ModelTools.soften_cutouts(material)
	dress(model)
	HeroCloth.hang_on(model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D)
	return model


## Dresses a hero (create()) in the gear worn now.
static func dress(model: Node3D) -> void:
	# Every mesh the tables name: whether it shows.
	var shows := {}
	var covered: Array[String] = []
	for slot: String in WORN:
		var worn: Item = Profile.equipped.get(slot)
		var looks: Dictionary = WORN[slot]
		var base := worn.base if worn and looks.has(worn.base) else ""
		for parts: Array in looks.values():
			for part: String in parts:
				shows[part] = shows.get(part, false) or part in looks[base]
		covered.append_array(COVERS.get(base, []))
	for part: String in shows:
		var mesh := model.find_child(part, true, false) as Node3D
		if mesh:
			mesh.visible = shows[part] and not covered.any(func(ending: String) -> bool: return part.ends_with(ending))
	hold_weapon(model)


## The weapon in the hand of a hero (the "Sword" on its right hand's bone, hero.py) takes the shape
## of the one worn, a sword when none is: every weapon model is built the way the hand holds it
## (art/blender/weapons.py).
static func hold_weapon(model: Node3D) -> void:
	var weapon: Item = Profile.equipped.get("weapon")
	var base := weapon.base if weapon else "Sword"
	var held := model.find_child("Sword", true, false) as MeshInstance3D
	if held:
		held.mesh = PropLook.item_mesh(base)
	var scabbard := model.find_child(SCABBARD, true, false) as Node3D
	if scabbard:
		scabbard.visible = base == "Sword"
