class_name StolenTimeFx
extends CanvasLayer
## Stolen Time's look: a ring runs out from the hero and leaves the world gray and still behind it, with him in the only
## color there is. Pale images of him hang where he has been, and every blow he strikes stays as a white cut across the
## enemy who hasn't felt it yet. Then the ring comes back in to him, the color with it, and all of the cuts burst.

const PALE := Color(0.6, 0.86, 1.0)
const VEIL := preload("res://shaders/fx/still_world.gdshader")
## How long the ring takes out over the screen, and back in at the end (s); how far out it goes (screen heights).
const OPENING := 0.5
const CLOSING := 0.32
const OUT := 1.6
## An image of him every so far (m), and how long it hangs there (s).
const STEP := 1.5
const LINGERING := 1.0
## No more cuts than this on one enemy, or in all.
const CUTS_EACH := 3
const CUTS_MOST := 70
## How long the cuts take to burst (s).
const BURST := 0.22

var _player: Player
var _veil: ShaderMaterial
var _cuts: Array[ShaderMaterial] = []
var _stood := Vector3.ZERO
var _seconds := 0.0
var _gone := 0.0
var _tick := 0.0


static func begin(player: Player, seconds: float) -> StolenTimeFx:
	var look := StolenTimeFx.new()
	look._player = player
	look._seconds = seconds
	look._stood = player.global_position
	PowerFx.node().add_child(look)
	return look


func _ready() -> void:
	# Over the world and under the interface.
	layer = 0
	var veil := ColorRect.new()
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_veil = ShaderMaterial.new()
	_veil.shader = VEIL
	# (A tween needs a value to start from.)
	_veil.set_shader_parameter("radius", 0.0)
	_veil.set_shader_parameter("flash", 0.0)
	veil.material = _veil
	add_child(veil)
	_follow()
	create_tween().tween_property(_veil, "shader_parameter/radius", OUT, OPENING).from(0.0).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_SINE)
	var fx := PowerFx.node()
	var here := _player.global_position
	fx.shockwave(here, 12.0, OPENING, PALE, 0.05, 1.4, 0.3)
	fx.flare(here + Vector3.UP * 1.5, PALE, 6.0, 11.0, 0.5)
	fx.puff_ring(&"dust", here, 0.8, 12, Vector2(1.1, 1.8), 6.0, Vector2(0.6, 1.0))


func _process(delta: float) -> void:
	if not is_instance_valid(_player):
		return
	_follow()
	_gone += delta
	_tick -= delta
	if _tick <= 0.0 and _gone < _seconds - CLOSING:
		# It ticks faster as his time runs out.
		_tick = lerpf(0.5, 0.2, _gone / _seconds)
		Audio.play("tick", 0.7, -6.0)
	if _player.global_position.distance_to(_stood) > STEP:
		_stood = _player.global_position
		var shade := HeroShade.material(PALE, Color(0.05, 0.1, 0.16), 0.8, 0.7)
		HeroShade.fray(HeroShade.image(_player, shade), shade, LINGERING, 0.25)


func _follow() -> void:
	var camera := get_viewport().get_camera_3d()
	var size := get_viewport().get_visible_rect().size
	if camera == null or size.y <= 0.0:
		return
	var heart := _player.get_global_transform_interpolated().origin + Vector3.UP * (0.95 + _player.model_height())
	_veil.set_shader_parameter("middle", camera.unproject_position(heart) / size)
	_veil.set_shader_parameter("aspect", size.x / size.y)


## A blow waits on enemy: a white cut across it.
func cut(enemy: Enemy, count: int) -> void:
	var fx := PowerFx.node()
	var chest := enemy.global_position + Vector3.UP * RuleFx.CHEST
	fx.spray(&"sparks", chest, 5, Vector2(1.0, 3.0), Vector2(0.5, 2.5), 0.03, 0.2, Vector2(0.15, 0.3), PALE)
	if count > CUTS_EACH or _cuts.size() >= CUTS_MOST:
		return
	# Across the screen, whichever way the enemy faces: slanting one way, then the other.
	var right := get_viewport().get_camera_3d().global_basis.x
	var slant := (right * (1.0 if count % 2 == 1 else -1.0) + Vector3.UP * randf_range(0.35, 0.9)).normalized() * randf_range(0.8, 1.05)
	var middle := chest + PowerFx.jitter(0.15)
	var line := fx.wake(middle - slant, middle - slant * 0.9, 0.1, 6, {"color": PALE, "core_color": Color.WHITE, "intensity": 1.5, "core": 0.4, "torn": 0.05, "rush": 0.0,
			"body": 0.9, "taper": 1.0, "tail": 0.0, "fade": 0.0})
	_cuts.append(line)
	fx.over(0.07, func(progress: float) -> void: fx.stretch(line, middle - slant, middle - slant + slant * 2.0 * progress))


## His time runs out: the ring comes back in.
func close() -> void:
	create_tween().tween_property(_veil, "shader_parameter/radius", 0.0, CLOSING).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_SINE)


## Time goes on, and all of the cuts burst.
func release() -> void:
	set_process(false)
	var fx := PowerFx.node()
	var here := _player.global_position
	fx.shockwave(here, 11.0, 0.45, PALE, 0.06, 1.5, 0.4)
	fx.flare(here + Vector3.UP * 2.0, PALE, 8.0, 14.0, 0.45)
	for line in _cuts:
		fx.fade(line, "width", 0.55, BURST)
		fx.fade(line, "fade", 1.0, BURST)
	fx.free_later(BURST + 0.03, _cuts.duplicate())
	_cuts.clear()
	_veil.set_shader_parameter("radius", 0.0)
	var tween := create_tween()
	tween.tween_property(_veil, "shader_parameter/flash", 0.0, 0.22).from(0.16)
	tween.tween_callback(queue_free)


## The blows that waited on an enemy (count of them) land.
static func land(at: Vector3, count: int) -> void:
	var fx := PowerFx.node()
	var chest := at + Vector3.UP * RuleFx.CHEST
	fx.emit(&"flash", chest, Vector2.ONE * (1.5 + 0.15 * mini(count, 6)), Vector3.ZERO, 0.14, 0.0, PALE)
	fx.spray(&"sparks", chest, 7 + 2 * mini(count, 6), Vector2(3.0, 9.0), Vector2(0.5, 5.0), 0.045, 0.4, Vector2(0.25, 0.5), PALE)
	fx.debris(chest, 4, Vector2(0.08, 0.22), Vector2(2.5, 6.0), Vector2(2.0, 5.0), Color(0.75, 0.68, 0.55), 1.2, &"chips")
	fx.shockwave(at, 1.8, 0.2, PALE, 0.02, 0.4, 0.25)
	Audio.play_at("hit", at, randf_range(0.8, 1.0), -5.0)
