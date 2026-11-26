class_name InventoryScreen
extends CanvasLayer
## The inventory, opened with Tab during a run (Main pauses the game): what the hero wears in its
## five slots laid out like a body (helmet over chest armor, the weapon and charm at its sides,
## boots below; armor with what's left of its durability), the bag of found items, the gold,
## potions and cores carried, and the boons waiting since the last level-ups. Clicking an item in
## the bag wears it (what was worn goes into the bag), clicking a worn one takes it off into the bag;
## hovering one shows it in full. Mouse only, like the level-up cards.

signal toggle_requested
signal boon_requested

const SLOT_SIZE := 86.0
const BAG_COLUMNS := 4
## Where each worn slot sits in the 3 x 3 figure ("" is an empty cell).
const FIGURE := ["", "helmet", "", "weapon", "chest", "trinket", "", "boots", ""]
const EMPTY_ACCENT := Color(0.35, 0.33, 0.31)
const ARMOR_FILL := Color(0.26, 0.5, 0.92)

var _player: Player
var _figure: GridContainer
var _bag_title: Label
var _bag: GridContainer
var _details: VBoxContainer
var _boon_button: Button
var _purse: Label
var _armor_label: Label


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 12
	_build()
	hide()


func setup(player: Player) -> void:
	_player = player


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("inventory") or (visible and event.is_action_pressed("pause")):
		get_viewport().set_input_as_handled()
		toggle_requested.emit()


func open() -> void:
	refresh()
	show()


## Redraws the worn slots, the bag, the boon banner and what's carried.
func refresh() -> void:
	if _player == null or Game.director == null:
		return
	var director := Game.director
	UiKit.clear(_figure)
	for slot: String in FIGURE:
		_figure.add_child(_worn_slot(slot) if slot != "" else _spacer())
	UiKit.clear(_bag)
	for i in RunDirector.BAG_SIZE:
		_bag.add_child(_bag_tile(director.items[i] if i < director.items.size() else null))
	_bag_title.text = "Bag  ·  %d / %d" % [director.items.size(), RunDirector.BAG_SIZE]
	_boon_button.visible = _player.pending_boons > 0
	_boon_button.text = ("Choose a boon" if _player.pending_boons == 1 else "Choose a boon (%d)" % _player.pending_boons)
	_armor_label.text = "Armor  %d / %d" % [ceili(_player.armor), roundi(_player.max_armor)]
	_purse.text = "%d gold   ·   %s   ·   %s" % [director.gold, UiKit.count_text(_player.potions, "potion", "potions"),
			UiKit.count_text(director.run_cores, "core at risk", "cores at risk")]
	_show_details(null, "")


func _build() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.01, 0.01, 0.8)
	UiKit.place(dim, Vector4(0, 0, 1, 1), Vector4.ZERO)
	add_child(dim)
	var panel := UiKit.plate(UiTheme.GOLD, 24.0)
	UiKit.place(panel, Vector4(0.5, 0.5, 0.5, 0.5), Vector4(-580, -330, 580, 330))
	add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	panel.add_child(column)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 16)
	column.add_child(top)
	top.add_child(UiKit.title("Inventory", 30, UiTheme.GOLD_BRIGHT, true))
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(gap)
	_boon_button = UiKit.icon_button("Choose a boon", "upgrade", UiTheme.Kind.PRIMARY, 18)
	_boon_button.pressed.connect(func() -> void: boon_requested.emit())
	top.add_child(_boon_button)

	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 28)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(body)

	var worn := VBoxContainer.new()
	worn.add_theme_constant_override("separation", 10)
	body.add_child(worn)
	worn.add_child(UiKit.heading("Worn"))
	_figure = GridContainer.new()
	_figure.columns = 3
	_figure.add_theme_constant_override("h_separation", 18)
	_figure.add_theme_constant_override("v_separation", 10)
	worn.add_child(_figure)
	_armor_label = UiKit.title("", 17, Color(0.75, 0.86, 1.0), false, 600)
	worn.add_child(_armor_label)

	var bag_box := VBoxContainer.new()
	bag_box.add_theme_constant_override("separation", 10)
	body.add_child(bag_box)
	var bag_heading := UiKit.heading("")
	_bag_title = bag_heading.get_child(0) as Label
	bag_box.add_child(bag_heading)
	_bag = GridContainer.new()
	_bag.columns = BAG_COLUMNS
	_bag.add_theme_constant_override("h_separation", 10)
	_bag.add_theme_constant_override("v_separation", 10)
	bag_box.add_child(_bag)
	_purse = UiKit.label("", 16, UiTheme.TEXT_MUTED)
	bag_box.add_child(_purse)

	var details := UiKit.plate(UiTheme.GOLD, 16.0, false)
	details.custom_minimum_size = Vector2(330, 0)
	details.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	body.add_child(details)
	_details = VBoxContainer.new()
	_details.add_theme_constant_override("separation", 10)
	details.add_child(_details)

	column.add_child(UiKit.label("Click an item in the bag to wear it, and something you wear to put it in the bag.   %s: close"
			% UiKit.key_name("inventory"), 15, UiTheme.TEXT_MUTED))


func _spacer() -> Control:
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(SLOT_SIZE, SLOT_SIZE)
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return gap


## A worn slot: the item (or the slot's dim icon), its name below and, for armor, its durability.
func _worn_slot(slot: String) -> Control:
	var item: Item = Profile.equipped.get(slot)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	var frame := _frame(item, slot)
	frame.gui_input.connect(func(event: InputEvent) -> void:
		if _clicked(event) and item and Game.director.take_off(slot):
			refresh.call_deferred())
	frame.mouse_entered.connect(_show_details.bind(item, "Click to put it in the bag" if item else ""))
	box.add_child(frame)
	if item and item.is_armor():
		var bar := UiKit.bar(ARMOR_FILL if not item.is_broken() else Color(0.4, 0.4, 0.42), Color(0.02, 0.03, 0.07, 0.9))
		bar.custom_minimum_size = Vector2(SLOT_SIZE, 6)
		bar.value = item.durability / maxf(item.max_durability, 1.0)
		box.add_child(bar)
	var name := UiKit.label(Item.SLOT_NAMES[slot], 13, UiTheme.TEXT_MUTED)
	name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name.custom_minimum_size.x = SLOT_SIZE
	box.add_child(name)
	return box


func _bag_tile(item: Item) -> Control:
	var frame := _frame(item, "")
	if item:
		frame.gui_input.connect(func(event: InputEvent) -> void:
			if _clicked(event):
				Game.director.wear_from_bag(item)
				refresh.call_deferred())
		var worn: Item = Profile.equipped.get(item.slot)
		frame.mouse_entered.connect(_show_details.bind(item, "Click to wear it" + (" in place of %s" % worn.title if worn else "")))
	return frame


func _frame(item: Item, slot: String) -> PanelContainer:
	var texture := item.icon() if item else (UiKit.icon_texture(Item.SLOT_ICONS[slot]) if slot != "" else null)
	var accent := item.color() if item else EMPTY_ACCENT
	var frame := UiKit.icon_slot(texture, SLOT_SIZE, accent, item != null and item.rarity >= Item.Rarity.RARE)
	frame.mouse_filter = Control.MOUSE_FILTER_STOP
	if item == null and slot != "":
		(frame.get_child(0) as TextureRect).self_modulate.a = 0.35
	if item and item.is_broken():
		frame.modulate = Color(0.6, 0.6, 0.6)
	return frame


func _show_details(item: Item, hint: String) -> void:
	UiKit.clear(_details)
	if item == null:
		_details.add_child(UiKit.wrapped("Hover over an item to see it. What you wear is at risk: fail to escape and it's gone, with everything in the bag.",
				15, UiTheme.TEXT_MUTED))
		return
	_details.add_child(UiKit.item_card(item))
	if hint != "":
		_details.add_child(UiKit.label(hint, 14, UiTheme.GOLD))


static func _clicked(event: InputEvent) -> bool:
	var click := event as InputEventMouseButton
	return click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT
