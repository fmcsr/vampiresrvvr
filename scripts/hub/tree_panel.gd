class_name TreePanel
extends HubPanel
## Shared base of the Skills and Core tree tabs. Both look at the ash tree in the camp (AshTree): a medallion hangs on its
## limb for every node, lit in the limb's color once it's open; the light in the limb's bark climbs as far as the highest
## one that is. A click shows a node on the sheet on the right, a double click opens it at once.

const SHEET_WIDTH := 382.0
const TREE_PADDING := 28.0
## How wide the words on the sheet are (px).
const WORDS := SHEET_WIDTH - TREE_PADDING * 2.0

enum State { FAR, NEAR, OPEN }


## A node: an iron ring with a power's picture or an emblem of forged iron in it (shaders/ui/emblem.gdshader).
class Medal extends Control:
	const EMBLEM := preload("res://shaders/ui/emblem.gdshader")
	## The rings are drawn at twice their size on the screen.
	const RING_SCALE := 0.5

	signal chosen
	signal opened

	static var _glow_look: CanvasItemMaterial

	var id := ""
	var _hole := 0.0
	var _glow: TextureRect
	var _inside: TextureRect
	var _look: ShaderMaterial
	var _ring: TextureRect
	var _state := State.FAR
	var _is_chosen := false

	## ring: a piece of the kit; pictured: texture is a power's picture, not an emblem; larger: so many times its size.
	func _init(node_id: String, texture: Texture2D, ring: String, pictured: bool, color: Color, larger := 1.0) -> void:
		id = node_id
		var picture := KitFrame.texture(ring)
		_hole = float(KitFrame.piece_info(ring)["hole"]) * RING_SCALE * larger
		size = picture.get_size() * RING_SCALE * larger
		mouse_default_cursor_shape = Control.CURSOR_ARROW
		if _glow_look == null:
			_glow_look = CanvasItemMaterial.new()
			_glow_look.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		_glow = _layer(CampView.soft_dot(), _hole * 2.6)
		_glow.material = _glow_look
		_glow.self_modulate = Color(color, 0.0)
		var bridge := ring == "medal_bridge"
		if bridge:
			var back := Polygon2D.new()
			var reach := _hole * 1.3
			back.polygon = PackedVector2Array([Vector2(0, -reach), Vector2(reach, 0), Vector2(0, reach), Vector2(-reach, 0)])
			back.color = Color(0.03, 0.03, 0.035)
			back.position = size * 0.5
			add_child(back)
		_inside = _layer(texture, _hole * 0.95 if bridge else _hole + 1.5)
		_inside.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		_look = ShaderMaterial.new()
		_look.shader = EMBLEM
		_look.set_shader_parameter("pictured", pictured)
		_look.set_shader_parameter("light", color)
		_inside.material = _look
		_ring = _layer(picture, size.x * 0.5)
		mouse_entered.connect(func() -> void:
			Audio.play("ui_hover")
			_redraw())
		mouse_exited.connect(_redraw)

	func _layer(texture: Texture2D, half: float) -> TextureRect:
		var layer := TextureRect.new()
		layer.texture = texture
		layer.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.size = Vector2.ONE * half * 2.0
		layer.position = size * 0.5 - layer.size * 0.5
		add_child(layer)
		return layer

	func _has_point(point: Vector2) -> bool:
		return point.distance_to(size * 0.5) < _hole + 6.0

	func _gui_input(event: InputEvent) -> void:
		var click := event as InputEventMouseButton
		if click and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
			accept_event()
			if click.double_click:
				opened.emit()
			else:
				Audio.play("ui_click")
				chosen.emit()

	func show_as(state: State, is_chosen: bool) -> void:
		_state = state
		_is_chosen = is_chosen
		_redraw()

	func _redraw() -> void:
		var over := get_global_rect().has_point(get_global_mouse_position()) and _has_point(get_local_mouse_position())
		_glow.self_modulate.a = [0.0, 0.24, 0.42][_state] + (0.16 if over or _is_chosen else 0.0)
		_look.set_shader_parameter("lit", [0.0, 0.45, 1.0][_state])
		_look.set_shader_parameter("seen", [0.8, 1.3, 1.0][_state] * (1.2 if over else 1.0))
		if _is_chosen:
			_ring.self_modulate = Color(1.9, 1.5, 1.1)
		elif _state == State.FAR:
			_ring.self_modulate = Color(0.62, 0.63, 0.68) * (1.35 if over else 1.0)
		else:
			_ring.self_modulate = Color(1.25, 1.2, 1.12) * (1.25 if over else 1.0)


## Which half of the tree it shows ("crown" or "roots").
var part := "crown"
var selected := ""
var _medals: Dictionary[String, Medal] = {}
## The words over (or under) each limb, and the node they stand by.
var _names: Dictionary[String, VBoxContainer] = {}
var _tops: Dictionary[String, String] = {}
var _over: Control
var _sheet: VBoxContainer
var _message := ""


func _init(half: String) -> void:
	super(true)
	part = half


func _ready() -> void:
	_over = Control.new()
	_over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_over)
	for limb in limbs():
		var name := VBoxContainer.new()
		name.mouse_filter = Control.MOUSE_FILTER_STOP
		name.add_theme_constant_override("separation", -4)
		name.custom_minimum_size.x = 170.0
		_names[limb] = name
		_over.add_child(name)
	for id: String in AshTree.layout()[part]["nodes"]:
		var medal := _make_medal(id)
		medal.chosen.connect(_select.bind(id))
		medal.opened.connect(_open.bind(id))
		_medals[id] = medal
		_over.add_child(medal)
	var sheet := UiKit.plate(TREE_PADDING)
	UiKit.place(sheet, Vector4(1, 0, 1, 1), Vector4(-SHEET_WIDTH, 0, 0, 0))
	_over.add_child(sheet)
	_sheet = VBoxContainer.new()
	_sheet.add_theme_constant_override("separation", 7)
	sheet.add_child(_sheet)


func _process(_delta: float) -> void:
	if is_visible_in_tree():
		_hang()


## Every medallion on its limb, wherever the camera has drifted to.
func _hang() -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null or camp.tree == null:
		return
	for id in _medals:
		_medals[id].global_position = _place_of(id, camera) - _medals[id].size * 0.5
	for limb in _names:
		var at := _place_of(_tops[limb], camera)
		var name := _names[limb]
		name.global_position = at + (Vector2(-name.size.x * 0.5, -48.0 - name.size.y) if part == "crown" else Vector2(-name.size.x * 0.5, 46.0))


func _place_of(id: String, camera: Camera3D) -> Vector2:
	return camera.unproject_position(camp.tree.to_global(AshTree.spot(part, id)))


func refresh() -> void:
	for id in _medals:
		_medals[id].show_as(state_of(id), id == selected)
	for limb in limbs():
		camp.tree.grow(limb, AshTree.reach(part, limb, _open_on(limb)))
		UiKit.clear(_names[limb])
		_name_limb(limb, _names[limb])
	UiKit.clear(_sheet)
	if selected != "":
		_fill_sheet(selected)
		_say_why()
	_hang()


## From another tab: show this node.
func focus_on(focus: String) -> void:
	if _medals.has(focus):
		_select(focus)


func _select(id: String) -> void:
	selected = id
	_message = ""
	refresh()


## What went wrong with the last thing asked for, at the sheet's foot.
func _say_why() -> void:
	if _message != "":
		_sheet.add_child(_words(_message, 16, UiTheme.DANGER))


## Does something to the profile that answers with "" or why it couldn't. A success refreshes the tab by itself.
func _act(error: String, sound := "ui_confirm") -> void:
	Audio.play(sound if error == "" else "ui_error")
	_message = error
	if error != "":
		refresh.call_deferred()


func _words(text: String, font_size: int, color := UiTheme.TEXT) -> Label:
	return UiKit.as_wide(UiKit.wrapped(text, font_size, color), WORDS)


## Room that pushes what follows to the sheet's foot.
static func _filler() -> Control:
	var filler := Control.new()
	filler.mouse_filter = Control.MOUSE_FILTER_IGNORE
	filler.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return filler


# --- What the two halves fill in ---------------------------------------------------------

func limbs() -> Array[String]:
	return []


func state_of(_id: String) -> State:
	return State.FAR


func _make_medal(_id: String) -> Medal:
	return null


## The ids of what's open on a limb.
func _open_on(_limb: String) -> Array[String]:
	return []


func _name_limb(_limb: String, _box: VBoxContainer) -> void:
	pass


func _fill_sheet(_id: String) -> void:
	pass


func _open(_id: String) -> void:
	pass
