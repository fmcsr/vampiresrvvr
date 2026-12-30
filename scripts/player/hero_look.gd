class_name HeroLook
extends RefCounted
## The hero's body: the model every view of the hero shows (a run, the inventory's doll, the camp's
## preview; models/hero/hero.gltf, built by art/blender/hero.py) and the gear it wears. The meshes of
## the worn helmet, chest armor, gloves, boots and cloak show and the rest hide, and the weapon in hand
## takes the worn one's shape (daggers one in each hand). The tunic's panels, the sash and the cloak swing
## as cloth (HeroCloth).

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
## The scabbard at the hip only shows with a sword in hand that has one (WeaponLibrary.KINDS).
const SCABBARD := "Scabbard"
## The weapon's mesh on the right hand's bone (hero.py), whatever its shape now, and the left hand's own.
const RIGHT := "Sword"
const LEFT := "LeftWeapon"
## A weapon stands aslant in his fist, so turned over in it, it leans as far the other way: so much in all (degrees;
## twice TILT in art/blender/posing.py).
const OVER_LEAN := 40.0
## How he holds a weapon at rest where that's not how he fights with it, by family: how far it's turned over in his hand
## (0..1), and how much farther along itself it sits (m; that's the plain sword's, see rest_hold()). Keep in step with RESTS, SWORD_UP and SPEAR_UP in hero_moves.py.
const REST_HOLD: Dictionary[String, Vector2] = {"Sword": Vector2(1.0, 0.05), "Spear": Vector2(0.0, -0.56)}
## How long (s) he takes from one weapon's stance to another's where nothing else moves him (stand()).
const STANCE_BLEND := 0.25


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
	var skeleton := model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	fill_left_hand(model, skeleton)
	dress(model)
	HeroCloth.hang_on(skeleton)
	return model


## A second weapon in his left hand, held the way the right one is (its place mirrored).
static func fill_left_hand(model: Node3D, skeleton: Skeleton3D) -> void:
	var right := (model.find_child(RIGHT, true, false) as Node3D).transform
	var hand := BoneAttachment3D.new()
	hand.bone_name = "hand_l"
	skeleton.add_child(hand)
	var left := MeshInstance3D.new()
	left.name = LEFT
	left.transform = Transform3D(right.basis, Vector3(-right.origin.x, right.origin.y, right.origin.z))
	hand.add_child(left)


## The gear worn now: the base worn in every slot that has one.
static func worn_now() -> Dictionary:
	var gear := {"weapon": weapon_worn()}
	for slot: String in WORN:
		var worn: Item = Profile.equipped.get(slot)
		if worn:
			gear[slot] = worn.base
	return gear


## Dresses a hero (create()) in gear (a base by slot): what's worn now if it isn't given.
static func dress(model: Node3D, gear := worn_now()) -> void:
	# Every mesh the tables name: whether it shows.
	var shows := {}
	var covered: Array[String] = []
	for slot: String in WORN:
		var looks: Dictionary = WORN[slot]
		var base: String = gear.get(slot, "")
		if not looks.has(base):
			base = ""
		for parts: Array in looks.values():
			for part: String in parts:
				shows[part] = shows.get(part, false) or part in looks[base]
		covered.append_array(COVERS.get(base, []))
	for part: String in shows:
		var mesh := model.find_child(part, true, false) as Node3D
		if mesh:
			mesh.visible = shows[part] and not covered.any(func(ending: String) -> bool: return part.ends_with(ending))
	hold_weapon(model, gear["weapon"])


## The weapon in the hand of a hero takes the shape of that kind: every weapon model is built the way
## the hand holds it (art/blender/weapons.py, arsenal.py).
static func hold_weapon(model: Node3D, kind: String) -> void:
	var held := weapons(model)
	for mesh in held:
		mesh.mesh = PropLook.item_mesh(kind)
	set_hold(held[0])
	held[1].visible = WeaponLibrary.is_pair(kind)
	var scabbard := model.find_child(SCABBARD, true, false) as Node3D
	if scabbard:
		scabbard.visible = WeaponLibrary.KINDS[kind].has("scabbard")


## Puts a weapon in his fist the way he fights with it, or turned over in it as far as over says (0..1; 1: it points
## down) and moved along itself (m).
static func set_hold(weapon: MeshInstance3D, over := 0.0, along := 0.0) -> void:
	if not weapon.has_meta(&"held"):
		weapon.set_meta(&"held", weapon.transform)
	var turned := Basis(Vector3.BACK, deg_to_rad(OVER_LEAN * over)) * Basis(Vector3.RIGHT, PI * over)
	weapon.transform = (weapon.get_meta(&"held") as Transform3D) * Transform3D(turned, turned * Vector3.UP * along)


## The meshes of what a hero holds: the right hand's, and the left one's (hidden unless they're a pair).
static func weapons(model: Node3D) -> Array[MeshInstance3D]:
	return [model.find_child(RIGHT, true, false) as MeshInstance3D, model.find_child(LEFT, true, false) as MeshInstance3D]


## The kind of weapon worn (an ItemGenerator base), a sword with none.
static func weapon_worn() -> String:
	var weapon: Item = Profile.equipped.get("weapon")
	return weapon.base if weapon else "Sword"


## The family of the weapon worn: how he stands and fights.
static func family_worn() -> String:
	return WeaponLibrary.family(weapon_worn())


## How he holds a weapon of that kind at rest (see REST_HOLD). A sword stands on its point, so a long one sits higher in
## his hands and a short one lower.
static func rest_hold(base: String) -> Vector2:
	var family := WeaponLibrary.family(base)
	var hold: Vector2 = REST_HOLD.get(family, Vector2.ZERO)
	if family == "Sword":
		hold.y += PropLook.item_mesh("Sword").get_aabb().end.y - PropLook.item_mesh(base).get_aabb().end.y
	return hold


## The hero stands at his ease with the weapon worn, breathing, where no CharacterAnimator moves him (the inventory,
## the camp).
static func stand(model: Node3D) -> void:
	var player := model.get_node("AnimationPlayer") as AnimationPlayer
	var rest := CharacterAnimator.clip_of(family_worn(), &"Rest")
	if player.current_animation != rest:
		player.get_animation(rest).loop_mode = Animation.LOOP_LINEAR
		player.play(rest, STANCE_BLEND)
	var hold := rest_hold(weapon_worn())
	set_hold(weapons(model)[0], hold.x, hold.y)
