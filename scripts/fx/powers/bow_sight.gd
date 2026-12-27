class_name BowSight
extends Node3D
## What shows while the hero keeps the Piercing Arrow on the string: threads of gold light over the ground where the
## arrows will fly (aim_line.gdshader), gold drawn in along the bow to the arrow, and a star on its point once the
## shot is as strong as it gets. PiercingArrowFx.draw() makes it; it frees itself after end().

const GOLD := PiercingArrowFx.GOLD
const PALE := PiercingArrowFx.PALE
## The bow as it's held: how high and far ahead of the hero its grip is (m), and half its height.
const GRIP := Vector2(1.35, 0.45)
const LIMB := 0.85
## How far off him the threads start (m), and how quickly they come and go (per second).
const START := 0.9
const COMING := 7.0
const GOING := 9.0

var _player: Player
var _half_width := 0.5
var _lines: Array[ShaderMaterial] = []
var _lamp: OmniLight3D
## Where the arrows will fly, from him (m), and how strong the shot is (0..1).
var _ways: Array[Vector3] = []
var _charge := 0.0
var _steady := false
var _shown := 0.0
var _is_full := false
var _ended := false
var _time := 0.0


func setup(player: Player, half_width: float) -> void:
	_player = player
	_half_width = half_width
	_lamp = PowerFx.node().light(player.global_position + Vector3.UP * GRIP.x, GOLD, 0.0, 5.5)


## The arrows would fly along ways (from the hero, as far as they'd get) and hit as hard as charge (0..1); steady: the
## string is all the way back.
func aim(ways: Array[Vector3], charge: float, steady: bool) -> void:
	_ways = ways
	_charge = charge
	_steady = steady


## The arrow is gone.
func end() -> void:
	_ended = true


func _process(delta: float) -> void:
	_time += delta
	if not is_instance_valid(_player):
		queue_free()
		return
	_shown = move_toward(_shown, 1.0 if _steady and not _ended else 0.0, (GOING if _ended else COMING) * delta)
	_lay_lines()
	if _ended:
		_lamp.light_energy = lerpf(_lamp.light_energy, 0.0, 1.0 - exp(-GOING * delta))
		if _shown <= 0.0:
			queue_free()
	else:
		_gather(delta)


func _exit_tree() -> void:
	if is_instance_valid(_lamp):
		_lamp.queue_free()
	for line in _lines:
		PowerFx.node_of(line).queue_free()


func _lay_lines() -> void:
	var fx := PowerFx.node()
	var here := _player.get_global_transform_interpolated().origin
	while _lines.size() < _ways.size():
		_lines.append(fx.mesh(FxShapes.shape(&"strip"), PowerFx.AIM_LINE, Vector3.ZERO, 1, {"half_width": _half_width}))
	for i in _ways.size():
		var line := _lines[i]
		var ground := Vector3(here.x, PowerFx.GROUND + 0.02, here.z)
		var way := _ways[i].normalized()
		fx.stretch(line, ground + way * minf(START, _ways[i].length() * 0.5), ground + _ways[i])
		line.set_shader_parameter("charge", _charge)
		line.set_shader_parameter("shown", smoothstep(0.0, 1.0, _shown) * (1.0 if i == 0 else 0.55))


## Gold runs down the limbs to the arrow, and swells there.
func _gather(delta: float) -> void:
	var fx := PowerFx.node()
	var drawn := clampf(_time / StrikeMoves.BOW_DRAWN, 0.0, 1.0)
	var way := _player.aim_direction()
	var here := _player.get_global_transform_interpolated().origin
	var grip := here + way * GRIP.y + Vector3.UP * GRIP.x
	var nock := grip - way * lerpf(0.1, 0.62, drawn)
	var point := grip + way * 0.28
	_lamp.global_position = point + Vector3.UP * 0.2
	_lamp.light_energy = 1.5 * drawn * drawn + 1.5 * _charge + 0.25 * sin(_time * 9.0) * _charge
	if randf() < (70.0 if not _steady else 34.0) * delta:
		# Down a limb from a random height to the nock, faster as the string comes back.
		var share := randf_range(0.35, 1.0)
		var from := grip + Vector3.UP * LIMB * share * (1.0 if randf() < 0.5 else -1.0) - way * 0.3 * share * share
		var life := lerpf(0.2, 0.1, drawn)
		fx.emit_streak(&"wisps", from, 0.032, 0.2, (nock - from) / life, life, GOLD.lerp(PALE, randf() * 0.6))
	if randf() < (24.0 + 26.0 * _charge) * delta:
		# And out of the air to its point, turning about its way.
		var side := way.cross(Vector3.UP).rotated(way, randf() * TAU)
		var out := side * randf_range(0.5, 1.1) - way * randf_range(0.0, 0.5)
		fx.emit(&"motes", point + out, Vector2.ONE * randf_range(0.05, 0.1), -out / 0.34 + way.cross(side) * 1.6, 0.32, 0.0, GOLD.lerp(PALE, randf()))
	if randf() < 5.0 * _charge * delta:
		fx.emit(&"leaf", point + PowerFx.jitter(0.25), Vector2.ONE * randf_range(0.05, 0.09), PowerFx.jitter(0.5) + Vector3.UP * randf_range(0.3, 0.8),
				randf_range(0.8, 1.3), randf_range(4.0, 9.0))
	if _charge >= 1.0 and not _is_full:
		_is_full = true
		fx.emit(&"glint", point + way * 0.35, Vector2.ONE * 1.5, Vector3.ZERO, 0.3, 0.0, PALE)
		fx.spray(&"wisps", point, 9, Vector2(1.0, 2.6), Vector2(-0.6, 1.4), 0.03, 0.26, Vector2(0.15, 0.28), GOLD)
		Audio.play("blade", 1.9, -8.0)
