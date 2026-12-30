extends EpicPower
## Wake the Giant (Might): a giant of old rises behind the hero and stays for a while. Every strike of the hero's chain he
## strikes too, a moment later, and the ground breaks where his weapon comes down, farther out than the hero reaches.
## Long Memory: he stays longer. Earthshaker: his finishers knock everyone they reach off their feet. Standing Stone:
## while he stands the hero takes half as much damage.

const SOURCE := "standing_stone"
## His strikes are so much slower than the hero's.
const SLOWER := 0.86

@export var duration := 8.0
@export var long_memory := 4.0
@export var damage := 34.0
@export var finisher_damage := 72.0
@export var radius := 2.9
@export var finisher_radius := 4.2
## How far ahead of the hero his weapon comes down (m).
@export var ahead := 3.4
@export var down_time := 1.8
@export var shield := 0.5

var _giant: Giant
var _left := 0.0


## He's made when the run starts, and waits unseen.
func _configure() -> void:
	if form == "a":
		duration += long_memory
	if _giant == null:
		_giant = Giant.new()
		add_child(_giant)
		_giant.setup(player)
		player.swung.connect(_on_swung)


func activate() -> void:
	_left = duration + Giant.RISE
	_giant.rise()
	if form == "c":
		player.set_modifier(Player.Modifier.SUFFERED, SOURCE, 1.0 - shield)
	Audio.play("boss_roar", 0.62, 0.0)
	Audio.play("slam", 0.6, -2.0)
	Game.shake(0.5)


func lasting() -> Vector2:
	return Vector2(minf(_left, duration), duration)


func _tick(delta: float) -> void:
	if _left <= 0.0:
		return
	_left -= delta
	if _left <= 0.0:
		player.clear_modifier(Player.Modifier.SUFFERED, SOURCE)
		_giant.leave()
		Audio.play("boss_growl", 0.6, -4.0)


func _on_swung(strike: StringName, speed: float, finisher: bool) -> void:
	if _left <= 0.0 or not _giant.is_up():
		return
	_giant.strike(strike, speed * SLOWER, finisher)
	_after(float(StrikeMoves.ALL[strike]["hit"]) / (speed * SLOWER), _land.bind(finisher))


func _land(finisher: bool) -> void:
	var at := player.global_position + player.facing_direction() * ahead
	var reach := (finisher_radius if finisher else radius) * player.area_multiplier
	var hit := _blast(at, reach, (finisher_damage if finisher else damage) * damage_scale(), 7.0 if finisher else 3.0, finisher)
	if finisher and form == "b":
		for enemy in hit:
			if enemy.is_alive:
				enemy.knock_down(down_time, at)
	GiantFx.blow(at, reach, finisher)
	Audio.play("slam", 0.8 if finisher else 1.05, -1.0 if finisher else -7.0)
	Game.shake(0.42 if finisher else 0.14)
	if finisher and not hit.is_empty():
		Game.hit_stop(0.05)
