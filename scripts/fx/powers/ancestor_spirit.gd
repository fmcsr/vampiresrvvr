class_name AncestorSpirit
extends Node3D
## One of the hero's forebears (Ancestor Spirits): a see-through warrior in the armor of his day. He rises out of the
## ground, runs at whoever the power picks for him, strikes in the hero's own three-hit chain, comes back to the hero
## when nobody is left, and goes up in wisps when his time is over. Nothing touches him.

enum State { AWAY, RISING, FIGHTING, LEAVING }

const RISE := 0.7
const LEAVE := 0.55
const SPEED := 8.5
const TURN := 14.0
## How far around the hero they look for prey (m), how near they come to it, and how far their blows reach.
const SIGHT := 11.0
const NEAR := 1.7
const REACH := 2.5
const HALF_ANGLE := 1.0
const CHAIN := [1.0, 1.0, 1.5]
const FOLLOW := 2.6
## What each of them wears.
const GEAR: Array[Dictionary] = [
	{"weapon": "Twinbits", "helmet": "Hornhelm", "chest": "Furs", "gloves": "Bracers", "boots": "Furboots"},
	{"weapon": "Broadsword", "helmet": "Helm", "chest": "Hauberk", "gloves": "Gauntlets", "boots": "Greaves", "cloak": "Cloak"},
	{"weapon": "Spear", "helmet": "Wolfhead", "chest": "Lamellar", "gloves": "Vambraces", "boots": "Boots"},
	{"weapon": "Seaxes", "helmet": "Coif", "chest": "Gambeson", "gloves": "Gloves", "boots": "Boots"},
	{"weapon": "Crescents", "helmet": "Greathelm", "chest": "Plate", "gloves": "Gauntlets", "boots": "Sabatons"},
]

var prey: Enemy
var _power: AncestorSpirits
var _place := 0
## The family of his weapon, which picks his strikes.
var _weapon := "Sword"
var _state := State.AWAY
var _time := 0.0
var _left := 0.0
var _model: Node3D
var _player: AnimationPlayer
var _look: ShaderMaterial
var _depth: ShaderMaterial
var _lamp: OmniLight3D
var _strike := 0
var _strike_time := -1.0
var _landed := false
var _yaw := 0.0
var _shown_frayed := 1.0


## index: which of them he is (GEAR).
func setup(power: AncestorSpirits, index: int) -> void:
	_power = power
	_place = index
	top_level = true
	var gear := GEAR[index % GEAR.size()]
	_weapon = WeaponLibrary.family(gear["weapon"])
	_model = HeroLook.MODEL_SCENE.instantiate() as Node3D
	_model.scale = Vector3.ONE * HeroLook.SCALE
	add_child(_model)
	var skeleton := _model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	HeroLook.fill_left_hand(_model, skeleton)
	HeroLook.dress(_model, gear)
	_look = AncestorSpiritFx.ghost(5)
	_depth = AncestorSpiritFx.ghost_depth(4, _look)
	for mesh: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		if not mesh.visible:
			mesh.queue_free()
			continue
		mesh.material_override = _depth
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_player = _model.get_node("AnimationPlayer") as AnimationPlayer
	visible = false
	process_mode = Node.PROCESS_MODE_DISABLED


## He rises there and stays for seconds.
func rise(at: Vector3, seconds: float) -> void:
	_state = State.RISING
	_time = 0.0
	_left = seconds
	_strike = 0
	_strike_time = -1.0
	prey = null
	global_position = at
	_yaw = randf() * TAU
	rotation.y = _yaw
	reset_physics_interpolation()
	visible = true
	process_mode = Node.PROCESS_MODE_INHERIT
	_fray(1.0)
	_play(&"Idle", 0.0)
	if not is_instance_valid(_lamp):
		_lamp = PowerFx.node().light(at + Vector3.UP * 1.4, AncestorSpiritFx.SPIRIT, 0.0, 4.5)
	AncestorSpiritFx.rise(at)


func _physics_process(delta: float) -> void:
	_time += delta
	# He has no weight, but he keeps to the ground.
	global_position.y = move_toward(global_position.y, Game.ground_height(global_position), 5.0 * delta)
	match _state:
		State.RISING:
			var up := smoothstep(0.0, 1.0, _time / RISE)
			_fray(1.0 - up)
			_model.position.y = -1.3 * (1.0 - up)
			if _time >= RISE:
				_state = State.FIGHTING
		State.FIGHTING:
			_left -= delta
			_fight(delta)
			if _left <= 0.0:
				_state = State.LEAVING
				_time = 0.0
				_power.gone(global_position)
				AncestorSpiritFx.leave(global_position)
		State.LEAVING:
			var going := minf(_time / LEAVE, 1.0)
			_fray(going)
			_model.position.y = 0.6 * going * going
			if going >= 1.0:
				_away()
	if is_instance_valid(_lamp):
		_lamp.global_position = global_position + Vector3.UP * 1.4
		_lamp.light_energy = 1.1 * (1.0 - _shown_frayed) * randf_range(0.9, 1.1)
	if _state == State.FIGHTING and randf() < 7.0 * delta:
		AncestorSpiritFx.shed(global_position)


func _away() -> void:
	_state = State.AWAY
	visible = false
	process_mode = Node.PROCESS_MODE_DISABLED
	if is_instance_valid(_lamp):
		_lamp.queue_free()


func _fight(delta: float) -> void:
	if _strike_time >= 0.0:
		_go_on_striking(delta)
		return
	if not is_instance_valid(prey) or not prey.is_alive or prey.is_immune():
		prey = _power.pick(global_position, self, SIGHT)
	var goal := prey.global_position if prey else _place_by_hero()
	var way := goal - global_position
	way.y = 0.0
	var near := NEAR + prey.body_radius * 0.5 if prey else 0.4
	if way.length() <= near:
		if prey:
			_begin_strike(way)
		else:
			_play(CharacterAnimator.clip_of(_weapon, &"Idle"), 0.2)
		return
	_turn(way, delta)
	global_position += way.normalized() * minf(SPEED * delta, way.length())
	_play(CharacterAnimator.clip_of(_weapon, &"Run_F"), 0.12, SPEED / CharacterAnimator.RUN_ANIMATION_SPEED)


## Where he waits: around the hero, each on his own side.
func _place_by_hero() -> Vector3:
	return _power.player.global_position + Vector3.RIGHT.rotated(Vector3.UP, _place * TAU / 5.0 + 0.6) * FOLLOW


func _begin_strike(way: Vector3) -> void:
	_strike = _strike % 3 + 1
	_strike_time = 0.0
	_landed = false
	_yaw = atan2(way.x, way.z)
	_play(_clip(), 0.06)
	_player.seek(0.0)


func _clip() -> StringName:
	return StringName("%s_%d" % [_weapon, _strike])


func _go_on_striking(delta: float) -> void:
	_strike_time += delta
	rotation.y = lerp_angle(rotation.y, _yaw, 1.0 - exp(-TURN * delta))
	var move: Dictionary = StrikeMoves.ALL[_clip()]
	if not _landed and _strike_time >= move["hit"]:
		_landed = true
		_power.strike(global_position, Vector3(sin(_yaw), 0.0, cos(_yaw)), REACH, HALF_ANGLE, CHAIN[_strike - 1])
	if _strike_time >= float(move["next"]) * 1.1:
		_strike_time = -1.0
		if not is_instance_valid(prey) or not prey.is_alive:
			prey = null


func _turn(way: Vector3, delta: float) -> void:
	_yaw = atan2(way.x, way.z)
	rotation.y = lerp_angle(rotation.y, _yaw, 1.0 - exp(-TURN * delta))


## How much of him is frayed away (0..1).
func _fray(much: float) -> void:
	_shown_frayed = much
	_look.set_shader_parameter("dissolve", much)
	_depth.set_shader_parameter("dissolve", much)


func _play(clip: StringName, blend: float, speed := 1.0) -> void:
	if _player.current_animation != clip:
		_player.play(clip, blend, speed)
