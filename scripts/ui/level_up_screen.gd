class_name LevelUpScreen
extends CanvasLayer
## Boon picker shown on level-up: a card for each boon offered, its picture running out into the dark over its name,
## what it does and its rank. Runs while the game is paused.
## Mouse only: keys 1-4 are ability keys, so there are no keyboard shortcuts and the cards never
## take focus; that way pressing an ability key can't pick a card by accident.

signal boon_chosen(boon_id: String)
## Other cards, please (the core tree's Cast Again).
signal swap_requested

const CARD_SIZE := Vector2(316, 492)
const PICTURE_FADE := preload("res://shaders/ui/picture_fade.gdshader")
## Where a card's text starts (px down): over the picture's ragged foot.
const TEXT_TOP := 262.0
## Short delay so nothing gets picked by accident the moment the screen opens.
const INPUT_LOCK_TIME := 0.35

var _choices: Array[String] = []
var _lock_time := 0.0
var _title: Label
var _cards: HBoxContainer
var _swap: Button


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Over the inventory (12), which it's opened from, and under the pause screen (15).
	layer = 13
	_build()
	hide()


func _process(delta: float) -> void:
	_lock_time = maxf(_lock_time - delta, 0.0)


## can_swap: the cards can be exchanged for others once.
func open(choices: Array[String], player: Player, shown_level: int, can_swap := false) -> void:
	_choices = choices
	_title.text = "Level %d" % shown_level if shown_level > 1 else CoreTree.title("head_start")
	_swap.modulate.a = 1.0 if can_swap else 0.0
	_swap.disabled = not can_swap
	UiKit.clear(_cards)
	for i in choices.size():
		_cards.add_child(_make_card(i, choices[i], player))
	_lock_time = INPUT_LOCK_TIME
	show()


func close() -> void:
	hide()


func _choose(index: int) -> void:
	if _lock_time > 0.0 or index >= _choices.size():
		return
	_lock_time = INPUT_LOCK_TIME
	Audio.play("boon")
	# The pressed card may be freed by this signal, so the choice is emitted at the end of the frame.
	boon_chosen.emit.call_deferred(_choices[index])


func _build() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.012, 0.01, 0.012, 0.84)
	UiKit.fill(dim)
	add_child(dim)

	var center := CenterContainer.new()
	UiKit.fill(center)
	UiTheme.use_on(center)
	add_child(center)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 2)
	center.add_child(column)

	_title = UiKit.title("", 58, UiTheme.TITLE, false, 500)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_title)
	var subtitle := UiKit.label("Choose a boon", 21, UiTheme.TEXT_DIM)
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(subtitle)
	var gap := Control.new()
	gap.custom_minimum_size.y = 26
	column.add_child(gap)

	_cards = HBoxContainer.new()
	_cards.alignment = BoxContainer.ALIGNMENT_CENTER
	_cards.add_theme_constant_override("separation", 30)
	column.add_child(_cards)
	var below := Control.new()
	below.custom_minimum_size.y = 14
	column.add_child(below)
	_swap = UiKit.button("Cast again", UiTheme.Kind.SECONDARY, 19)
	_swap.focus_mode = Control.FOCUS_NONE
	_swap.custom_minimum_size.x = 210
	_swap.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_swap.pressed.connect(func() -> void:
		if _lock_time <= 0.0:
			Audio.play("ui_open")
			swap_requested.emit())
	column.add_child(_swap)


func _make_card(index: int, boon_id: String, player: Player) -> Button:
	var info := BoonLibrary.info(boon_id)
	var accent := BoonLibrary.accent(boon_id)
	var card := Button.new()
	card.custom_minimum_size = CARD_SIZE
	card.focus_mode = Control.FOCUS_NONE
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		card.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	card.pressed.connect(_choose.bind(index))

	# From the back: the canvas, the picture, the frame over both, and the words.
	var canvas := KitFrame.new()
	canvas.piece = ""
	canvas.backing_tint = Color(1.15, 1.12, 1.1)
	card.add_child(_layer(canvas))
	var picture := TextureRect.new()
	picture.texture = BoonLibrary.picture(boon_id)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture.position = Vector2(4.0, 4.0)
	picture.size = Vector2.ONE * (CARD_SIZE.x - 8.0)
	var fade := ShaderMaterial.new()
	fade.shader = PICTURE_FADE
	fade.set_shader_parameter("strokes", KitFrame.texture("liquid"))
	picture.material = fade
	card.add_child(picture)
	var frame := KitFrame.new()
	frame.piece = "card_frame"
	frame.backing = false
	frame.vignette = 0.5
	frame.vignette_width = 40.0
	frame.glow_width = 70.0
	var rim := _layer(frame)
	card.add_child(rim)
	card.mouse_entered.connect(func() -> void:
		Audio.play("ui_hover")
		frame.glow = Color(accent, 0.42)
		frame.frame_tint = Color(1.9, 1.7, 1.45)
		rim.queue_redraw())
	card.mouse_exited.connect(func() -> void:
		frame.glow = Color.TRANSPARENT
		frame.frame_tint = Color.WHITE
		rim.queue_redraw())

	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 8)
	UiKit.place(column, Vector4(0, 0, 1, 1), Vector4(24, TEXT_TOP, -24, -24))
	card.add_child(column)
	var title := UiKit.title(info["title"], 27, accent.lerp(UiTheme.TITLE, 0.35), true)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(title)
	var description := UiKit.wrapped(BoonLibrary.describe(boon_id), 19, UiTheme.TEXT)
	description.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	description.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(description)

	var current := player.rank(boon_id)
	var max_rank: int = info["max_rank"]
	if current > 0 and max_rank > 0:
		var total := UiKit.bold(_total_text(info, current), 16, UiTheme.TEXT_DIM)
		total.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		column.add_child(total)
	if max_rank > 0:
		var pips := UiKit.pips(current, max_rank, accent, Vector2(28, 7), current)
		pips.alignment = BoxContainer.ALIGNMENT_CENTER
		column.add_child(pips)
	var rank_text := "Works at once" if max_rank == 0 else ("New" if current == 0 else "Rank %d of %d" % [current + 1, max_rank])
	var rank := UiKit.label(rank_text, 15, UiTheme.EMBER_BRIGHT if current == 0 and max_rank > 0 else UiTheme.TEXT_MUTED)
	rank.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(rank)
	return card


## A style over the whole card.
static func _layer(style: StyleBox) -> Panel:
	var layer := Panel.new()
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_theme_stylebox_override("panel", style)
	UiKit.fill(layer)
	return layer


## "Now +10%, then +20%": what the boon adds in all so far and after this pick.
static func _total_text(info: Dictionary, rank: int) -> String:
	var text: String = info["text"]
	var sign := "−" if text.contains("−{v}") else "+"
	var unit := "%" if info["percent"] else ""
	var factor := 100.0 if info["percent"] else 1.0
	var value: float = info["value"]
	return "Now %s%s%s, then %s%s%s" % [sign, UiKit.format_number(value * rank * factor), unit,
			sign, UiKit.format_number(value * (rank + 1) * factor), unit]
