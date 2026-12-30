class_name ReapingThrustFx
extends Node3D
## Reaping Thrust's look: the spear winds a storm up. As it whirls, its point and its butt each draw a ring of pale
## light round him, dust streams about his feet and rises in streaks, and with every cut a gust runs out to that side. Before the
## thrust the whole storm is sucked into the point, till it burns like a star; then it breaks loose along the lance:
## a ghost of the spear, twice as long as a man, bores ahead with two ribbons of wind wound about it, the air bursts open in
## rings, and the ground below is torn up as far as it goes. His feet plough two furrows as he slides after it.

const CLIP := &"Reaping_Thrust"
const STEEL := Color(0.5, 0.58, 0.7)
const BRASS := Color(0.95, 0.74, 0.4)
const PALE := Color(1.0, 0.96, 0.85)
const WIND := Color(0.82, 0.84, 0.8, 0.5)
const EMBERS := preload("res://shaders/fx/ember_blade.gdshader")
const GALE := preload("res://shaders/fx/gale.gdshader")
## The light behind the spear's two ends: how long (s) it hangs there, how far round (radians) apart its rows lie, and how
## bright the butt's is against the point's.
const TRAIL_TIME := 0.2
const TRAIL_STEP := 0.09
const BUTT_BRIGHT := 0.25
## How fast the dust runs round him (radians/s), and how long it takes to settle (s).
const TURNING := 9.0
const SETTLING := 0.7
## The storm on its way out of the thrust: how fast (m/s) the spear's ghost flies ahead of it, how big it is, and how
## long it lasts there (s).
const BORING := 34.0
const GHOST_SIZE := 2.1
const GHOST_TIME := 0.32
## The furrows of his feet: how wide, how long (m) and how far apart (m), and how long they last (s). The one under
## the lance is so wide (m).
const FURROW := Vector2(0.42, 3.4)
const FEET := 0.24
const LASTING := 2.2
const TORN := 0.95

var _player: Player
var _reach := 3.6
var _thrust: Dictionary
var _hits: Array[float] = []
var _time := 0.0
## The light behind the point and the butt, and where that end and the hand were when it was last drawn on.
var _trails: Array[SweepTrail] = []
var _ends: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _hand := Vector3.ZERO
var _turned := 0.0
var _gale: ShaderMaterial
var _lamp: OmniLight3D
var _glow: ShaderMaterial
var _color := BRASS
var _is_over := false


## player starts the move (moments: its StrikeMoves.SPECIALS): the cuts reach reach (m) and half_angle (radians) to
## either side.
static func start(player: Player, moments: Dictionary, reach: float, half_angle: float) -> void:
	var cuts: Array = moments["cuts"]
	for i in cuts.size() - 1:
		var look := SwordSwingFx.look_of("Spear", player.weapon_burns)
		look.merge({"tail": 0.95, "linger": 0.17, "line": 1.25, "body": 1.25, "inner": 0.26, "bright": float(look["bright"]) * 1.15}, true)
		player.trail_cut(CLIP, cuts[i], look, reach, half_angle)
	var lance := SwordSwingFx.look_of("Spear", player.weapon_burns)
	lance.merge({"linger": 0.34, "width": 0.4, "bright": float(lance["bright"]) * 1.5}, true)
	player.trail_cut(CLIP, cuts.back(), lance, reach * 1.2, half_angle)
	var storm := ReapingThrustFx.new()
	storm._player = player
	storm._reach = reach
	storm._thrust = cuts.back()
	for i in cuts.size() - 1:
		storm._hits.append(cuts[i]["hit"])
	PowerFx.node().add_child(storm)


func _ready() -> void:
	var fx := PowerFx.node()
	var here := _player.global_position
	var burning := _player.weapon_burns
	_color = SwordSwingFx.FLAME if burning else BRASS
	for bright: float in [1.0, BUTT_BRIGHT]:
		_trails.append(SweepTrail.start(here, _reach * 2.5, TRAIL_TIME, _color if burning else STEEL, SwordSwingFx.FLAME_EDGE if burning else PALE, 0.8 * bright))
	_gale = fx.ground(GALE, here, Vector3.FORWARD, _reach * 1.25, PI, 1, {"room": _reach * 1.25, "seed": randf()})
	_lamp = fx.light(_player.weapon_tip(), _color.lerp(PALE, 0.4), 0.0, 6.0)
	# (A spear alight with War Cry keeps its fire.)
	if not burning:
		_glow = ShaderMaterial.new()
		_glow.shader = EMBERS
		_glow.set_shader_parameter("noise", PowerFx.noise_texture())
		_glow.set_shader_parameter("hot_color", PALE)
		_glow.set_shader_parameter("cold_color", BRASS)
		_player.cover_weapon(_glow)


func _exit_tree() -> void:
	_end_trails()
	if is_instance_valid(_lamp):
		_lamp.queue_free()


func _process(delta: float) -> void:
	_time += delta
	if not is_instance_valid(_player):
		queue_free()
		return
	if _is_over:
		return
	var from := float(_thrust["from"])
	if not _player.is_in_move() or _time >= from:
		_settle()
		return
	var spear := _player.weapons()[0]
	var box := spear.mesh.get_aabb()
	var hand := spear.global_position
	_turned += TURNING * delta
	# It whirls until the last cut has gone by; what's left of the time he draws it back.
	var whirling := 1.0 - smoothstep(_hits.back() + 0.05, _hits.back() + 0.16, _time)
	if whirling > 0.0:
		_draw_on(0, hand, spear.global_transform * (Vector3.UP * box.end.y), delta)
		_draw_on(1, hand, spear.global_transform * (Vector3.UP * box.position.y), delta)
	else:
		_end_trails()
	_hand = hand
	var here := _player.get_global_transform_interpolated().origin
	PowerFx.node_of(_gale).global_position = here + Vector3.UP * PowerFx.GROUND
	_gale.set_shader_parameter("turn", _turned)
	_gale.set_shader_parameter("strength", smoothstep(0.02, 0.25, _time) * lerpf(0.5, 1.0, whirling))
	var tip := _player.weapon_tip()
	var drawn := clampf((_time - _hits.back()) / (from - _hits.back()), 0.0, 1.0)
	_lamp.global_position = tip
	_lamp.light_energy = 1.3 * smoothstep(0.0, 0.2, _time) + 3.2 * drawn * drawn
	if _glow:
		_glow.set_shader_parameter("heat", lerpf(0.45 * smoothstep(0.0, 0.25, _time), 1.0, drawn))
	_blow(here, whirling, delta)
	for hit in _hits:
		if _time - delta < hit and _time >= hit:
			_gust(here, tip)
	if drawn > 0.35:
		_suck_in(tip, drawn, delta)


## The light behind one end of the spear is drawn on to where that end is now.
func _draw_on(i: int, hand: Vector3, end: Vector3, delta: float) -> void:
	var before := _ends[i]
	_ends[i] = end
	if before == Vector3.ZERO:
		return
	var steps := clampi(ceili((before - _hand).angle_to(end - hand) / TRAIL_STEP), 1, 12)
	var row := PackedVector3Array()
	row.resize(SweepTrail.LINES.size())
	for step in range(1, steps + 1):
		var share := float(step) / steps
		var middle := _hand.lerp(hand, share)
		var out := (before - _hand).slerp(end - hand, share)
		for k in row.size():
			row[k] = middle + out * SweepTrail.LINES[k]
		_trails[i].lay(row, _turned / TAU + i * 0.5, delta * (1.0 - share))


## Dust and streaks of wind run round him.
func _blow(here: Vector3, whirling: float, delta: float) -> void:
	var fx := PowerFx.node()
	for i in 3:
		if randf() > 55.0 * delta * (0.35 + 0.65 * whirling):
			continue
		var way := Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU)
		var round_him := way.cross(Vector3.DOWN)
		var out := randf_range(0.8, _reach * 0.95)
		if i == 0:
			fx.emit(&"dust", here + way * out + Vector3.UP * randf_range(0.1, 0.5), Vector2.ONE * randf_range(0.8, 1.4),
					round_him * randf_range(3.0, 6.0) + way * 0.6 + Vector3.UP * randf_range(0.3, 1.4), randf_range(0.45, 0.8), randf_range(-1.5, 1.5), PowerFx.PALE)
		else:
			fx.emit_streak(&"wisps", here + way * out + Vector3.UP * randf_range(0.15, 1.9), 0.028, randf_range(0.6, 1.1),
					round_him * randf_range(8.0, 13.0) - way * 1.5 + Vector3.UP * 0.8, randf_range(0.12, 0.22), WIND)
	if _player.weapon_burns and randf() < 30.0 * delta:
		fx.emit(&"fire", _ends[0], Vector2.ONE * randf_range(0.4, 0.7), Vector3.UP * 0.8, randf_range(0.2, 0.35), randf_range(-1.0, 1.0))


## A cut has come round: a gust runs out past the point.
func _gust(here: Vector3, tip: Vector3) -> void:
	var fx := PowerFx.node()
	var out := PowerFx.outward(here, tip)
	fx.shockwave(here, _reach * 1.15, 0.26, PALE, 0.02, 0.6, 0.12)
	for i in 9:
		var way := out.rotated(Vector3.UP, randf_range(-1.0, 1.0))
		fx.emit(&"dust", here + way * _reach * randf_range(0.55, 0.85) + Vector3.UP * 0.2, Vector2.ONE * randf_range(0.8, 1.4), way * randf_range(3.0, 6.5) + Vector3.UP * 0.5,
				randf_range(0.4, 0.75), randf_range(-1.0, 1.0), PowerFx.PALE)
	fx.debris(here + out * _reach * 0.7, 4, Vector2(0.04, 0.1), Vector2(1.0, 3.0), Vector2(1.0, 2.5), PowerFx.ROCK, 0.8)


## Everything the spear has stirred up runs into its point.
func _suck_in(tip: Vector3, drawn: float, delta: float) -> void:
	var fx := PowerFx.node()
	for i in 3:
		if randf() < 60.0 * delta:
			var from := Vector3(randfn(0.0, 1.0), randfn(-0.1, 0.5), randfn(0.0, 1.0)).normalized() * randf_range(1.0, 2.6)
			fx.emit_streak(&"wisps", tip + from, 0.035, 0.6, -from / 0.13 + from.cross(Vector3.UP) * 2.5, 0.12, _color.lerp(PALE, randf()))
	if drawn > 0.75 and randf() < 40.0 * delta:
		fx.emit(&"glint", tip, Vector2.ONE * randf_range(1.0, 1.7), Vector3.ZERO, 0.07, 0.0, PALE)


## The trails burn out by themselves from here on.
func _end_trails() -> void:
	for trail in _trails:
		if is_instance_valid(trail):
			trail.end()
	_trails.clear()


## It's loosed, or it was broken off: the dust settles and the spear cools.
func _settle() -> void:
	_is_over = true
	_end_trails()
	var fx := PowerFx.node()
	fx.fade(_gale, "strength", 0.0, SETTLING)
	fx.fade(_gale, "turn", _turned + TURNING * SETTLING * 0.4, SETTLING)
	fx.free_later(SETTLING + 0.02, [_gale])
	if _glow:
		fx.fade(_glow, "heat", 0.0, SETTLING)
	var tween := create_tween()
	tween.tween_property(_lamp, "light_energy", 0.0, 0.3)
	tween.tween_interval(SETTLING)
	tween.tween_callback(func() -> void:
		if _glow and is_instance_valid(_player) and not _player.weapon_burns:
			_player.cover_weapon(null)
		queue_free())


## He launches into the thrust the way ahead: the storm breaks loose along it for length (m), dust flies up behind him, and his feet
## plough the ground as far as he slides.
static func launch(player: Player, ahead: Vector3, length: float) -> void:
	var fx := PowerFx.node()
	var from := player.global_position
	var side := ahead.cross(Vector3.UP)
	_bore(fx, player, from, ahead, length)
	for i in 10:
		fx.emit(&"dust", from + PowerFx.jitter(0.35) + Vector3.UP * randf_range(0.15, 0.5), Vector2.ONE * randf_range(0.9, 1.5),
				-ahead * randf_range(1.5, 4.5) + PowerFx.jitter(1.2) + Vector3.UP * randf_range(0.3, 1.0), randf_range(0.5, 0.95), randf_range(-1.0, 1.0), PowerFx.PALE)
	fx.debris(from, 7, Vector2(0.05, 0.12), Vector2(0.8, 2.5), Vector2(1.5, 3.5), PowerFx.ROCK, 0.9)
	var strip: Array[StringName] = [&"strip"]
	var places: Array[Transform3D] = []
	var customs: Array[Color] = []
	for foot: float in [-1.0, 1.0]:
		places.append(Transform3D(Basis(side, ahead, Vector3.UP).scaled_local(Vector3(FURROW.x, FURROW.y, 1.0)),
				from + ahead * (FURROW.y * 0.5 - 0.1 * foot) + side * FEET * foot + Vector3.UP * PowerFx.GROUND))
		customs.append(Color(randf(), 0.0, 0.0, 0.0))
	var furrows := fx.crowd(strip, PowerFx.FURROW, places, customs, {"front": 0.0, "fade": 0.0, "glow": 0.0})
	fx.fade(furrows, "fade", 1.0, LASTING * 0.4, LASTING * 0.6)
	fx.free_later(LASTING + 0.05, [furrows])
	var state := {"slid": 0.0}
	fx.over(0.42, func(_progress: float) -> void:
		if not is_instance_valid(player) or not player.is_in_move():
			return
		var slid := minf((player.global_position - from).dot(ahead), FURROW.y)
		if slid <= float(state["slid"]) + 0.02:
			return
		state["slid"] = slid
		furrows.set_shader_parameter("front", slid / FURROW.y * 1.15)
		for foot: float in [-1.0, 1.0]:
			fx.emit(&"dust", player.global_position + side * FEET * foot + Vector3.UP * 0.12, Vector2.ONE * randf_range(0.6, 1.0),
					side * foot * randf_range(1.0, 2.4) + ahead * 1.5 + Vector3.UP * randf_range(0.3, 0.8), randf_range(0.45, 0.8), randf_range(-1.0, 1.0), PowerFx.PALE)
		fx.emit_streak(&"wisps", player.global_position + side * randf_range(-0.9, 0.9) + Vector3.UP * randf_range(0.4, 1.7), 0.03, 0.9,
				-ahead * randf_range(3.0, 7.0), 0.14, WIND)
	, func() -> void:
		if is_instance_valid(player) and player.is_in_move():
			fx.puff_ring(&"dust", player.global_position + ahead * 0.4, 0.35, 7, Vector2(0.7, 1.1), 1.8, Vector2(0.4, 0.8), PowerFx.PALE))


## The storm bores ahead of the spear from where he stands, length (m) far.
static func _bore(fx: PowerFx, player: Player, from: Vector3, ahead: Vector3, length: float) -> void:
	var burning := player.weapon_burns
	var color := SwordSwingFx.FLAME if burning else BRASS
	var pale := SwordSwingFx.FLAME_EDGE if burning else PALE
	var side := ahead.cross(Vector3.UP)
	var chest := from + Vector3.UP * 1.2
	var start_at := chest + ahead * 1.2
	fx.flare(start_at, color.lerp(pale, 0.5), 5.0, 7.5, 0.3)
	fx.emit(&"glint", chest + ahead * 2.4, Vector2.ONE * 3.0, Vector3.ZERO, 0.16, 0.0, pale)
	fx.coil(start_at, ahead, length - 1.2, BORING, {"width": 0.2, "radius": Vector2(0.16, 0.95), "pitch": 2.5, "opening": 0.22, "lasting": 0.48,
			"turning": 11.0, "color": color.lerp(STEEL, 0.35) if not burning else color, "core_color": pale, "intensity": 0.95})
	for i in 3:
		var way := lerpf(1.6, length * 0.92, i / 2.0)
		fx.create_tween().tween_callback(fx.wind_ring.bind(chest + ahead * way, ahead, 0.8 + 0.42 * i, 0.26 + 0.05 * i, color)).set_delay(way / BORING)
	# The ghost of the spear, thinning out as it goes.
	var ghost := MeshInstance3D.new()
	ghost.mesh = PropLook.item_mesh(HeroLook.weapon_worn())
	ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var look := ShaderMaterial.new()
	look.shader = DeathFx.GHOST
	look.render_priority = 6
	for pair: Array in [["noise", PowerFx.noise_texture()], ["color", pale], ["intensity", 3.0], ["solid", 0.4], ["dissolve", 0.0]]:
		look.set_shader_parameter(pair[0], pair[1])
	ghost.material_override = look
	fx.add_child(ghost)
	var big := HeroLook.SCALE * GHOST_SIZE
	var flat := Basis(side, ahead, side.cross(ahead)).scaled_local(Vector3(big * 1.7, big, big * 1.7))
	var point := ghost.mesh.get_aabb().end.y * big
	var lamp := fx.light(chest, color.lerp(pale, 0.5), 3.0, 6.0)
	fx.over(GHOST_TIME, func(progress: float) -> void:
		var flown := lerpf(2.4, length, 1.0 - pow(1.0 - progress, 2.6))
		ghost.global_transform = Transform3D(flat, chest + ahead * (flown - point))
		look.set_shader_parameter("dissolve", smoothstep(0.35, 1.0, progress))
		# (It comes out of the real one: nothing of it reaches back through him.)
		look.set_shader_parameter("above", (point + 1.1 - flown) / big)
		lamp.global_position = chest + ahead * flown
		lamp.light_energy = 3.4 * (1.0 - progress)
		if progress < 0.7:
			for i in 2:
				var off := side * (1.0 if i == 0 else -1.0)
				fx.emit(&"dust", from + ahead * flown * randf_range(0.6, 1.0) + off * 0.3 + Vector3.UP * 0.2, Vector2.ONE * randf_range(0.9, 1.5),
						off * randf_range(2.0, 4.5) + ahead * randf_range(2.0, 5.0) + Vector3.UP * randf_range(0.3, 1.2), randf_range(0.5, 0.9), randf_range(-1.0, 1.0), PowerFx.PALE)
	, func() -> void:
		ghost.queue_free()
		lamp.queue_free())
	# The ground under its way.
	var strip: Array[StringName] = [&"strip"]
	var long := length - 1.4
	var place: Array[Transform3D] = [Transform3D(Basis(side, ahead, Vector3.UP).scaled_local(Vector3(TORN, long, 1.0)),
			from + ahead * (1.4 + long * 0.5) + Vector3.UP * PowerFx.GROUND)]
	var torn := fx.crowd(strip, PowerFx.FURROW, place, [Color(randf(), 0.0, 0.0, 0.0)], {"front": 0.0, "fade": 0.0, "glow": 0.9, "glow_color": color})
	fx.fade(torn, "front", 1.15, long / BORING)
	fx.fade(torn, "glow", 0.0, 0.7)
	fx.fade(torn, "fade", 1.0, LASTING * 0.4, LASTING * 0.6)
	fx.free_later(LASTING + 0.05, [torn])
	fx.create_tween().tween_callback(func() -> void:
		var end := from + ahead * length
		fx.debris(end - ahead * 0.6, 9, Vector2(0.06, 0.18), Vector2(1.0, 4.0), Vector2(2.0, 4.5), PowerFx.ROCK, 1.2)
		fx.puff_ring(&"dust", end - ahead * 0.5, 0.4, 9, Vector2(1.0, 1.6), 3.4, Vector2(0.5, 0.9), PowerFx.PALE)).set_delay(length / BORING)
