extends Ability
## Blood Bond: for a while every enemy the hero strikes, with his weapon or a power, gives him blood: threads of red
## light run from it to him, and a share of the damage it took comes back to him as health when they arrive. No blow,
## no blood. Red Harvest: what he draws past full health becomes a shield. Blood Debt: when the bond ends, all it drew
## bursts out of him and hurts enemies around him. Bloodlust: he strikes faster meanwhile.

## How often the health drawn so far is shown over his head (s).
const TELLING := 0.5

## Health per point of damage.
@export var share := 0.1
@export var duration := 7.0
## The most one blow draws from one enemy.
@export var most_per_blow := 8.0
@export var shield_limit := 40.0
@export var shield_time := 5.0
## Blood Debt: damage per point of health drawn, and how far it reaches (m).
@export var debt := 3.0
@export var debt_radius := 4.5
## Bloodlust: so many times as fast.
@export var lust := 1.25

var _left := 0.0
var _drawn := 0.0
## Blood on its way to him: [seconds until it arrives, health].
var _coming: Array[Vector2] = []
var _untold := 0.0
var _telling := 0.0
var _look: BloodBondFx


func _init() -> void:
	base_cooldown = 12.0
	element = Enemy.Element.SPIRIT


func activate() -> void:
	_left = duration
	_drawn = 0.0
	if not Game.enemy_struck.is_connected(_on_enemy_struck):
		Game.enemy_struck.connect(_on_enemy_struck)
	if is_instance_valid(_look):
		_look.free()
	_look = BloodBondFx.open(player, duration)
	if form == "c":
		player.set_modifier(Player.Modifier.ATTACK_SPEED, "bloodlust", lust)
	Audio.play("soul_chain", 0.6, -4.0)


func lasting() -> Vector2:
	return Vector2(_left, duration)


func _on_enemy_struck(enemy: Enemy, amount: float) -> void:
	_coming.append(Vector2(BloodBondFx.TRAVEL, minf(amount * share * power(), most_per_blow)))
	if is_instance_valid(_look):
		_look.draw_from(enemy.global_position)


func _tick(delta: float) -> void:
	for i in range(_coming.size() - 1, -1, -1):
		_coming[i].x -= delta
		if _coming[i].x <= 0.0:
			_take_in(_coming[i].y)
			_coming.remove_at(i)
	_telling -= delta
	if _telling <= 0.0 and _untold >= 1.0:
		_telling = TELLING
		Fx.floating_text(player.global_position + Vector3.UP * 2.2, "+%d" % floori(_untold), PickupManager.HEAL_TEXT_COLOR)
		_untold -= floorf(_untold)
	if _left > 0.0:
		_left -= delta
		if _left <= 0.0:
			_close()


func _take_in(amount: float) -> void:
	var missing := player.max_health - player.health
	player.heal(amount)
	_drawn += amount
	_untold += minf(amount, missing)
	if form == "a" and amount > missing:
		player.add_shield(minf(player.shield + amount - missing, shield_limit), shield_time)


func _close() -> void:
	Game.enemy_struck.disconnect(_on_enemy_struck)
	player.clear_modifier(Player.Modifier.ATTACK_SPEED, "bloodlust")
	var pays := form == "b" and _drawn > 0.0
	var radius := debt_radius * player.area_multiplier
	if is_instance_valid(_look):
		_look.close(radius if pays else 0.0)
	if pays:
		_blast(player.global_position, radius, _drawn * debt * player.damage_multiplier(), 5.0, true)
		Audio.play("slam", 1.2, -3.0)
		Game.shake(0.3)
