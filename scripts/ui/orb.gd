class_name Orb
extends Control
## A glass vessel on the HUD: liquid (shaders/ui/orb.gdshader) filled to a value's share, turning slowly, how
## much and what it holds written across its lower half. The level eases to a new value instead of jumping. The glass
## and the thin ring round it belong to the bar it sits in (HudBar).

const SHADER := preload("res://shaders/ui/orb.gdshader")
## The liquid reaches this far (px) under the ring round it, so no gap shows at its edge.
const UNDER := 3.0
## How quickly the shown level follows the value (higher is snappier).
const EASE := 7.0

var _label: Label
var _title: Label
var _material: ShaderMaterial
var _shown := 1.0
var _target := 1.0


## hole: the radius (px) of the hole it's seen through; title: what it holds. colors: the liquid's own color, where
## it's lightest and where it's darkest. seed: so that two vessels don't turn alike.
func _init(hole: float, title: String, colors: Array[Color], seed := 0.0) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2.ONE * (hole + UNDER) * 2.0
	size = custom_minimum_size
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_material.set_shader_parameter("liquid_color", colors[0])
	_material.set_shader_parameter("light_color", colors[1])
	_material.set_shader_parameter("deep_color", colors[2])
	_material.set_shader_parameter("strokes", KitFrame.texture("liquid"))
	_material.set_shader_parameter("seed", seed)
	var liquid := ColorRect.new()
	liquid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	liquid.material = _material
	liquid.size = size
	add_child(liquid)
	_label = UiKit.title("", 19, UiTheme.TITLE, true)
	_title = UiKit.label(title, 13, UiTheme.TEXT, true)


## The words on the vessel; over is what they're written over (the bar: the glass is part of its picture).
func write_on(over: Control) -> void:
	for line: Array in [[_label, 0.5], [_title, 0.69]]:
		var label: Label = line[0]
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.position = position + Vector2(0.0, size.y * float(line[1]) - 14.0)
		label.size = Vector2(size.x, 28.0)
		over.add_child(label)


## The value's share (0 to 1), the text written on the vessel, and a shield's share (pale light).
func set_value(share: float, text: String, shield_share := 0.0) -> void:
	_target = clampf(share, 0.0, 1.0)
	_label.text = text
	_material.set_shader_parameter("shield", clampf(shield_share, 0.0, 1.0))


## The level the vessel shows now (it eases toward the value).
func shown_level() -> float:
	return _shown


func _process(delta: float) -> void:
	if absf(_shown - _target) > 0.0005:
		_shown = lerpf(_shown, _target, 1.0 - exp(-EASE * delta))
	else:
		_shown = _target
	_material.set_shader_parameter("fill", _shown)
