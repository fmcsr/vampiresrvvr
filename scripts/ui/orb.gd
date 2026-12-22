class_name Orb
extends Control
## A Diablo-style orb on the HUD: liquid in a glass ball (shaders/ui/orb.gdshader) filled to a
## value's share, rippling and swirling, inside the interface kit's iron ring (ui/kit/orb_frame.png),
## with the value written across its lower half. The level eases to a new value instead of jumping.

const SHADER := preload("res://shaders/ui/orb.gdshader")
const FRAME := preload("res://ui/kit/orb_frame.png")
## How quickly the shown level follows the value (higher is snappier).
const EASE := 7.0

var _liquid: ColorRect
var _label: Label
var _material: ShaderMaterial
var _shown := 1.0
var _target := 1.0


## liquid: the color of the liquid where it's lit; deep: where it's darkest. seed: so that two orbs
## don't swirl alike.
func _init(liquid: Color, deep: Color, seed := 0.0) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var scale := KitFrame.draw_scale()
	var frame_size := FRAME.get_size() * scale
	custom_minimum_size = frame_size
	size = frame_size
	var hole := float(KitFrame.piece_info("orb_frame").get("hole", 120)) * scale
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_material.set_shader_parameter("liquid_color", liquid)
	_material.set_shader_parameter("deep_color", deep)
	_material.set_shader_parameter("noise", PowerFx.noise_texture())
	_material.set_shader_parameter("seed", seed)
	_liquid = ColorRect.new()
	_liquid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_liquid.material = _material
	# A little wider than the hole, so no gap shows under the ring's edge.
	var reach := hole + 3.0
	_liquid.position = frame_size * 0.5 - Vector2.ONE * reach
	_liquid.size = Vector2.ONE * reach * 2.0
	add_child(_liquid)
	var frame := TextureRect.new()
	frame.texture = FRAME
	frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	frame.stretch_mode = TextureRect.STRETCH_SCALE
	frame.size = frame_size
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(frame)
	_label = UiKit.title("", 15, Color.WHITE, true, 600)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.position = Vector2(0.0, frame_size.y * 0.58)
	_label.size = Vector2(frame_size.x, 22.0)
	add_child(_label)


## The value's share (0 to 1), the text written on the orb, and a shield's share (pale light).
func set_value(share: float, text: String, shield_share := 0.0) -> void:
	_target = clampf(share, 0.0, 1.0)
	_label.text = text
	_material.set_shader_parameter("shield", clampf(shield_share, 0.0, 1.0))


## The level the orb shows now (it eases toward the value).
func shown_level() -> float:
	return _shown


func _process(delta: float) -> void:
	if absf(_shown - _target) > 0.0005:
		_shown = lerpf(_shown, _target, 1.0 - exp(-EASE * delta))
	else:
		_shown = _target
	_material.set_shader_parameter("fill", _shown)
