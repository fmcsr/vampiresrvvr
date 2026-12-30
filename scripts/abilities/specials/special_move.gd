class_name SpecialMove
extends BodyMove
## Shared base for the special move each kind of weapon has (SpecialLibrary; right click or Q). It hits as hard as
## the hero's strikes do, times what the move is worth; StrikeMoves.SPECIALS says what happens when in its clip.

## The family of weapons it belongs to (WeaponLibrary.FAMILIES).
var weapon := ""


func _init(move := &"") -> void:
	base_cooldown = 6.0
	clip = move
	moments = StrikeMoves.SPECIALS.get(move, {})


## The hero has a weapon of this family in hand now.
func take_up(owner_player: Player, kind: String) -> void:
	player = owner_player
	weapon = kind
	display_name = SpecialLibrary.title(kind)
	color = SpecialLibrary.color(kind)


func picture() -> Texture2D:
	return SpecialLibrary.picture(weapon)


func cooldown_duration() -> float:
	return maxf(super() - player.rules.special_sooner(), 1.0)


## It grows with the hero's strikes, not with his level.
func power() -> float:
	return 1.0


## Hits enemy with times what a plain strike deals, throwing it along push (m/s).
func _hit(enemy: Enemy, times: float, push: Vector3, heavy := false) -> void:
	var blow := player.strike_damage() * times * player.rules.strike_share(false)
	enemy.take_damage(player.rules.weapon_blow(enemy, blow), push, true, color, element, heavy)
	player.rules.touched(enemy)


## The flat way from the hero to enemy (ahead, for one he stands in).
func _away(enemy: Enemy) -> Vector3:
	var away := enemy.global_position - player.global_position
	away.y = 0.0
	return away.normalized() if away.length_squared() > 0.0001 else facing
