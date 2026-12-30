class_name EnemyType
extends Resource
## Tunable values for an enemy type. New type = new .tres under resources/enemies.

## Emission strength of the eyes (the model's glowing material), so they read in the dark.
const EYE_GLOW := 3.0
## What a mesh is for: the living, a dead body that holds together (Ragdoll) or one whose bones fall one
## by one. In those two, cloth goes whole with one bone, so it doesn't stretch between them.
enum Form { ALIVE, BODY, PIECES }
const STIFF_CLOTH := [{}, {"Mantle": "spine_03", "Hood": "hat"}, {"Mantle": "spine_03", "Hood": "hat", "Skirt": "pelvis"}]

@export var display_name := "Enemy"
@export var color := Color(0.8, 0.8, 0.8)
@export_range(0.5, 3.0) var size := 1.0
@export var max_health := 20.0
@export var move_speed := 3.0
@export var contact_damage := 6.0
## Time between attacks (s).
@export var attack_interval := 0.8
## Time from the start of a swing to the hit (s); a player who leaves reach by then takes no damage.
@export var attack_windup := 0.35
@export_range(0.0, 1.0) var knockback_resistance := 0.0
@export var xp_value := 1
## Climbs the side of a terrace instead of going around by the stairs.
@export var climbs := false

@export_group("Spawning")
## Run time (s) from which this type can spawn.
@export var unlock_time := 0.0
## Spawn weight relative to the other types.
@export var spawn_weight := 1.0
## Enemies of this type built when the run starts, so the first waves don't stall on building them.
@export var prewarm_count := 40

@export_group("Drops")
## Besides its soul (xp_value), the chance it leaves a heap of gold when it dies and how much (min,
## max; +10% for every minute of the run), the chance it leaves a health globe and the chance it
## leaves a healing potion (PickupManager).
@export_range(0.0, 1.0) var gold_chance := 0.0
@export var gold_amount := Vector2i(2, 4)
@export_range(0.0, 1.0) var health_chance := 0.0
@export_range(0.0, 1.0) var potion_chance := 0.0

@export_group("Model")
## Model drawn for this type (the skeletons from art/blender/skeleton.py carry their weapons). Types
## without one keep the meshes in their scene.
@export var model: PackedScene
## Model scale at size 1.
@export var model_scale := 0.8
## The looks its kind comes in, so a crowd isn't all alike: what each leaves out of the model (names of
## its parts: Hat, Mantle, Shield...). Every enemy has one of them. Empty: only the whole model.
@export var looks: Array[PackedStringArray] = []
## Casts a real shadow. The horde only gets a blob under its feet, which costs far less.
@export var casts_shadow := false

@export_group("Animation")
@export var walk_animation := &"Walk"
## Ground speed (m/s) at which the walk clip's feet don't slide, for a model at scale 1.
@export var walk_cycle_speed := 3.4
## Another walk that half of them have instead (none if empty), and its ground speed.
@export var other_walk_animation := &""
@export var other_walk_cycle_speed := 3.4
@export var attack_animation := &"Attack"
## When the weapon lands in the attack clip (s, at normal speed); the clip is sped up so this
## moment falls at the end of the windup.
@export var attack_hit_time := 0.4
@export var death_animation := &"Death"
## Played when it climbs out of the ground (siege waves, summons).
@export var rise_animation := &"Rise"
## Stance while it stands guard in a boss ring (looped).
@export var guard_animation := &"Guard"

@export_group("Blows")
## How far a blow jolts its upper body, over whatever it's doing (1: the horde's flinch, 0: not at all).
@export_range(0.0, 1.5) var flinch := 0.25
## A heavy blow (a finisher or a crushing power) stops it this long (s): it loses its swing and reels
## back. 0: it doesn't stop for one.
@export_range(0.0, 1.0) var stagger_time := 0.0
@export var stagger_animation := &"Stagger"
## Dead, it falls apart by the blow that killed it (DeathFx), as only the horde's skeletons can. Without
## this, or when there are too many dead for that, it plays death_animation, or flung_animation when a
## blow threw it.
@export var falls_apart := false
@export var flung_animation := &""

@export_group("Feedback")
## Particle burst when it dies (a kind of Fx.burst()) and its color.
@export var death_burst := &"bones"
@export var death_color := Color(0.88, 0.85, 0.75)
## Sound played when it dies (an id from Audio.SOUNDS).
@export var death_sound := "kill_bone"

var _material: StandardMaterial3D
## Its merged meshes, by look and form.
var _meshes: Dictionary[Vector2i, ArrayMesh] = {}


func get_material() -> StandardMaterial3D:
	if _material == null:
		_material = StandardMaterial3D.new()
		_material.albedo_color = color
		_material.roughness = 0.85
	return _material


## How many looks its kind comes in.
func look_count() -> int:
	return maxi(looks.size(), 1)


## The model's parts, less what the look leaves out, merged into one mesh that every enemy
## of this type with that look shares. Made from the parts when it's first asked for.
func get_mesh(parts: Array[MeshInstance3D], look := 0, form := Form.ALIVE) -> ArrayMesh:
	var key := Vector2i(look, form)
	if not _meshes.has(key):
		_meshes[key] = _merge(parts, look, STIFF_CLOTH[form])
	return _meshes[key]


func _merge(parts: Array[MeshInstance3D], look: int, stiff: Dictionary) -> ArrayMesh:
	var worn: Array[MeshInstance3D] = parts
	if look < looks.size():
		worn = parts.filter(func(part: MeshInstance3D) -> bool: return not looks[look].has(String(part.name)))
	var mesh := ModelTools.merge_skinned_parts(worn, stiff)
	for surface in mesh.get_surface_count():
		var material := mesh.surface_get_material(surface) as BaseMaterial3D
		if material and material.emission_enabled:
			var eyes := material.duplicate() as BaseMaterial3D
			eyes.emission_energy_multiplier = EYE_GLOW
			mesh.surface_set_material(surface, eyes)
	return mesh
