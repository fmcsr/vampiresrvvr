extends Ability
## The dash (Shift, once its node is open): a long, quick rush toward the mouse. Nothing hurts the hero on the way; he
## slips through enemies and cuts everyone he passes. It becomes what most of the powers on his keys are
## (SkillTree.dash_bough()): Shadow Dash makes him hit harder afterwards, Flame Dash leaves fire behind him, Storm Dash
## stuns those he passes and lets lightning leap on from them, Crushing Dash knocks them down and breaks the ground.

const TRAIL_SOURCE := "shadow_dash"
const ELEMENTS := {"shadow": Enemy.Element.SPIRIT, "fire": Enemy.Element.FIRE, "storm": Enemy.Element.STORM, "might": Enemy.Element.STEEL}

@export var distance := 10.0
@export var duration := 0.25
@export var damage := 27.0
@export var hit_radius := 1.2
@export var trail_duration := 2.0
@export var trail_bonus := 0.3
@export var fire_duration := 2.5
@export var stun_duration := 0.8
@export var leap_share := 0.5
@export var down_time := 1.5
@export var break_damage := 38.0
@export var break_radius := 3.0

## The bough it takes after.
var kind := "shadow"
var _active := false
var _from := Vector3.ZERO
var _last_position := Vector3.ZERO
var _hit: Dictionary[Enemy, bool] = {}
var _trail_left := 0.0


func _init() -> void:
	base_cooldown = 4.5
	breaks_off = true


func _configure() -> void:
	kind = SkillTree.dash_bough(Profile.loadout)
	element = ELEMENTS[kind]
	display_name = SkillLibrary.DASHES[kind][0]
	color = ShadowDashFx.LOOKS[kind]["color"]


func activate() -> void:
	var direction := player.aim_direction()
	player.start_dash(direction * (distance * player.rules.stride() / duration), duration)
	player.animator.play_full(&"Dash")
	_active = true
	_from = player.global_position
	_last_position = _from
	_hit.clear()
	ShadowDashFx.start(player, direction, kind)
	player.rules.set_off(duration)
	Audio.play("swing", 0.6, 8.0)


func lasting() -> Vector2:
	return Vector2(_trail_left, trail_duration)


func _tick(delta: float) -> void:
	if _trail_left > 0.0:
		_trail_left -= delta
		if _trail_left <= 0.0:
			player.clear_modifier(Player.Modifier.DAMAGE, TRAIL_SOURCE)
	if not _active:
		return
	var current := player.global_position
	for enemy in Game.enemies_near_segment(_last_position, current, hit_radius):
		if not _hit.has(enemy):
			_hit[enemy] = true
			_pass(enemy, current)
	ShadowDashFx.trail(player, _last_position, current)
	_last_position = current
	if not player.is_dashing():
		_active = false
		_finish(current)


func _pass(enemy: Enemy, from: Vector3) -> void:
	var push := enemy.global_position - from
	push.y = 0.0
	var at := enemy.global_position
	enemy.take_damage(damage * damage_scale(), push.normalized() * 4.0, true, color, element)
	ShadowDashFx.slash(at)
	if kind == "storm":
		enemy.freeze(stun_duration, Enemy.Hold.STUN)
		player.rules.leap(at, 1, damage * leap_share * damage_scale(), _passed())
	elif kind == "might":
		enemy.knock_down(down_time, from)


func _passed() -> Array[Enemy]:
	var passed: Array[Enemy] = []
	passed.assign(_hit.keys())
	return passed


func _finish(at: Vector3) -> void:
	ShadowDashFx.finish(at)
	match kind:
		"shadow":
			_trail_left = trail_duration
			player.set_modifier(Player.Modifier.DAMAGE, TRAIL_SOURCE, 1.0 + trail_bonus)
			ShadowDashFx.shroud(player, trail_duration)
		"fire":
			player.rules.leave_fire(_from, at, fire_duration)
		"might":
			var radius := break_radius * player.area_multiplier
			_blast(at, radius, break_damage * damage_scale(), 6.0, true)
			EarthquakeFx.land(at, radius, 0.0)
			Audio.play("slam", 1.2, -4.0)
			Game.shake(0.3)
