class_name Orb
extends Control
## A Diablo-style orb on the HUD: liquid in a glass ball (shaders/ui/orb.gdshader) filled to a
## value's share, rippling and swirling, what it holds and how much written across its lower half. The level
## eases to a new value instead of jumping. The iron ring round it belongs to the bar it sits in (HudBar).

const SHADER := preload("res://shaders/ui/orb.gdshader")
## The liquid reaches this far (px) under the ring round it, so no gap shows at its edge.
const UNDER := 3.0
## How quickly the shown level follows the value (higher is snappier).
const EASE := 7.0

var _liquid: ColorRect
var _label: Label
var _material: ShaderMaterial
var _shown := 1.0
var _target := 1.0


## hole: the radius (px) of the hole it's seen through; title: what it holds. liquid: the color of the liquid
## where it's lit; deep: where it's darkest. seed: so that two orbs don't swirl alike.
func _init(hole: float, title: String, liquid: Color, deep: Color, seed := 0.0) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2.ONE * (hole + UNDER) * 2.0
	size = custom_minimum_size
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_material.set_shader_parameter("liquid_color", liquid)
	_material.set_shader_parameter("deep_color", deep)
	_material.set_shader_parameter("noise", PowerFx.noise_texture())
	_material.set_shader_parameter("seed", seed)
	_liquid = ColorRect.new()
	_liquid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_liquid.material = _material
	_liquid.size = size
	add_child(_liquid)
	_label = _line("", 16, Color.WHITE, size.y * 0.5 - 4.0)
	_line(title, 11, liquid.lightened(0.72), size.y * 0.5 + 15.0)


func _line(text: String, font_size: int, color: Color, top: float) -> Label:
	var label := UiKit.title(text, font_size, color, true, 600)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.position = Vector2(0.0, top)
	label.size = Vector2(size.x, font_size + 7.0)
	add_child(label)
	return label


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
