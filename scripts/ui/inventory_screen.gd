class_name InventoryScreen
extends CanvasLayer
## The inventory, opened with Tab during a run (Main pauses the game), laid out like Diablo's: the
## hero in 3D (HeroDoll; drag to turn it) between the slots of what it wears, the helmet, chest armor,
## gloves and boots on its left and the weapon, cloak and charm on its right, armor with what's left of
## its durability; the bag of found items beside it; the gold, potions and cores carried; and the boons
## waiting since the last level-ups. A click (left or right) on an item in the bag wears it, what
## was worn going into the bag; on a worn one, puts it in the bag. Items can be dragged as well:
## onto a worn slot to wear, onto the bag to take off, out of the window to drop on the ground,
## where it lies until the hero walks off and comes back for it. Hovering an item shows it in full
## beside it, compared with what's worn in its slot. Mouse only, like the level-up cards. Tab, Esc or a
## click beside the window closes it.

signal toggle_requested
signal boon_requested

const SLOT_SIZE := 78.0
const BAG_COLUMNS := 6
## The worn slots on the doll's left and on its right.
const LEFT_SLOTS: Array[String] = ["helmet", "chest", "gloves", "boots"]
const RIGHT_SLOTS: Array[String] = ["weapon", "cloak", "trinket"]
const DOLL_SIZE := Vector2(290, 450)
const TOOLTIP_WIDTH := 340.0
## The tooltip stands this far (px) from the item it shows.
const TOOLTIP_GAP := 12.0


## An item's place: one of the worn slots (slot names it) or one of the bag's (slot is ""),
## holding an item or empty. Clicks, drags and drops on it go to the screen.
class ItemSlot extends PanelContainer:
	var screen: InventoryScreen
	var item: Item
	var slot := ""
	var _dragged := false

	func _gui_input(event: InputEvent) -> void:
		var click := event as InputEventMouseButton
		if click == null or item == null:
			return
		# A right click acts at once; a left one when it's let go, unless the item was dragged away.
		if click.button_index == MOUSE_BUTTON_RIGHT and click.pressed:
			accept_event()
			screen.use(self)
		elif click.button_index == MOUSE_BUTTON_LEFT and not click.pressed and not _dragged:
			accept_event()
			screen.use(self)
		elif click.button_index == MOUSE_BUTTON_LEFT and click.pressed:
			_dragged = false

	func _get_drag_data(_at: Vector2) -> Variant:
		if item == null:
			return null
		_dragged = true
		set_drag_preview(screen.drag_preview(item))
		screen.hide_tooltip()
		return {"item": item, "worn": slot != ""}

	func _can_drop_data(_at: Vector2, data: Variant) -> bool:
		if not (data is Dictionary and data.has("item")):
			return false
		var dragged: Item = data["item"]
		if slot != "":
			# A worn slot takes an item of its own kind from the bag.
			return not data["worn"] and dragged.slot == slot
		# The bag takes a worn item off.
		return data["worn"]

	func _drop_data(_at: Vector2, data: Variant) -> void:
		screen.dropped_on(self, data["item"])

	func _notification(what: int) -> void:
		if what == NOTIFICATION_MOUSE_ENTER:
			screen.show_tooltip(self)
		elif what == NOTIFICATION_MOUSE_EXIT:
			screen.hide_tooltip()


## The dim screen around the window: an item dragged out onto it is dropped on the ground, a click on it closes
## the window.
class DropZone extends ColorRect:
	var screen: InventoryScreen

	func _gui_input(event: InputEvent) -> void:
		var click := event as InputEventMouseButton
		if click and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
			accept_event()
			screen.toggle_requested.emit()

	func _can_drop_data(_at: Vector2, data: Variant) -> bool:
		return data is Dictionary and data.has("item")

	func _drop_data(_at: Vector2, data: Variant) -> void:
		screen.drop(data["item"])


var _player: Player
var _left: VBoxContainer
var _doll: HeroDoll
var _right: VBoxContainer
var _bag_title: Label
var _bag: GridContainer
var _boon_button: Button
var _purse: Label
var _armor_label: Label
var _tooltip: PanelContainer
var _tooltip_body: VBoxContainer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 12
	_build()
	hide()


func setup(player: Player) -> void:
	_player = player


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("inventory"):
		get_viewport().set_input_as_handled()
		toggle_requested.emit()


func open() -> void:
	refresh()
	show()


## Redraws the worn slots, the bag, the boon banner and what's carried.
func refresh() -> void:
	if _player == null or Game.director == null:
		return
	hide_tooltip()
	var director := Game.director
	_doll.refresh()
	UiKit.clear(_left)
	for slot in LEFT_SLOTS:
		_left.add_child(_worn_slot(slot))
	UiKit.clear(_right)
	for slot in RIGHT_SLOTS:
		_right.add_child(_worn_slot(slot))
	UiKit.clear(_bag)
	for i in RunDirector.bag_size():
		_bag.add_child(_item_slot(director.items[i] if i < director.items.size() else null, ""))
	_bag_title.text = "Bag, %d of %d" % [director.items.size(), RunDirector.bag_size()]
	_boon_button.visible = _player.pending_boons > 0
	_boon_button.text = ("Choose a boon" if _player.pending_boons == 1 else "Choose a boon (%d)" % _player.pending_boons)
	_armor_label.text = "Armor %d of %d" % [ceili(_player.armor), roundi(_player.max_armor)]
	_purse.text = "You carry %d gold, %s and %s." % [director.gold, UiKit.count_text(_player.potions, "potion", "potions"),
			UiKit.count_text(director.run_cores, "core at risk", "cores at risk")]


## A click (left or right) on an item: from the bag it's worn, a worn one goes into the bag.
func use(place: ItemSlot) -> void:
	if place.slot != "":
		Game.director.take_off(place.slot)
	else:
		Game.director.wear_from_bag(place.item)
	refresh.call_deferred()


## An item dragged onto a slot: onto a worn one it's worn, onto the bag it's taken off.
func dropped_on(place: ItemSlot, item: Item) -> void:
	if place.slot != "":
		Game.director.wear_from_bag(item)
	else:
		Game.director.take_off(item.slot)
	refresh.call_deferred()


## An item dragged out of the window: it goes on the ground by the hero.
func drop(item: Item) -> void:
	Game.director.drop(item)
	refresh.call_deferred()


## What follows the mouse while an item is dragged: its icon, a little see-through.
func drag_preview(item: Item) -> Control:
	var icon := UiKit.icon(item.icon(), SLOT_SIZE * 0.88)
	icon.modulate.a = 0.85
	return icon


## The item in place, in full, beside it: what it is and gives, how it compares with what's worn
## in its slot (for one in the bag), and what clicking and dragging do with it.
func show_tooltip(place: ItemSlot) -> void:
	var item := place.item
	if item == null:
		hide_tooltip()
		return
	UiKit.clear(_tooltip_body)
	var width: float = TOOLTIP_WIDTH - _tooltip.get_theme_stylebox("panel").get_minimum_size().x
	var worn: Item = Profile.equipped.get(item.slot) if place.slot == "" else null
	_tooltip_body.add_child(UiKit.item_card(item, 56.0, width, worn))
	if item.is_rune():
		_tooltip_body.add_child(HSeparator.new())
		_tooltip_body.add_child(UiKit.as_wide(UiKit.wrapped("Set it into your gear in the camp. Drag it out to drop it.", 14, UiTheme.TEXT_MUTED), width))
		_show_tooltip_at(place, item)
		return
	# (He knows the move of the weapon he wears.)
	if item.is_weapon() and (worn == null or worn.family() != item.family()):
		_tooltip_body.add_child(UiKit.as_wide(UiKit.wrapped(SpecialLibrary.text(item.family()), 14, UiTheme.TEXT_MUTED), width))
	if place.slot == "":
		_tooltip_body.add_child(HSeparator.new())
		if worn:
			_tooltip_body.add_child(UiKit.comparison(item, worn, 15))
		else:
			_tooltip_body.add_child(UiKit.as_wide(UiKit.wrapped("Nothing worn in this slot: every bonus is a gain.", 14, UiTheme.TEXT_DIM), width))
	_tooltip_body.add_child(HSeparator.new())
	var hint := "Click to wear it, drag it out to drop it" if place.slot == "" else "Click to put it in the bag, drag it out to drop it"
	_tooltip_body.add_child(UiKit.label(hint, 14, UiTheme.TEXT_MUTED))
	_show_tooltip_at(place, item)


func _show_tooltip_at(place: ItemSlot, item: Item) -> void:
	(_tooltip.get_theme_stylebox("panel") as KitFrame).glow = Color(item.color(), 0.2)
	_tooltip.reset_size()
	var size := _tooltip.get_combined_minimum_size()
	var screen := _tooltip.get_viewport_rect().size
	var at := place.global_position + Vector2(place.size.x + TOOLTIP_GAP, 0.0)
	if at.x + size.x > screen.x - 8.0:
		at.x = place.global_position.x - TOOLTIP_GAP - size.x
	at.y = clampf(at.y, 8.0, screen.y - size.y - 8.0)
	_tooltip.position = at
	_tooltip.show()


func hide_tooltip() -> void:
	if _tooltip:
		_tooltip.hide()


## The tooltip showing now (for tests).
func tooltip_text_lines() -> Array[String]:
	var lines: Array[String] = []
	if _tooltip and _tooltip.visible:
		for node in _tooltip.find_children("*", "Label", true, false):
			lines.append((node as Label).text)
	return lines


## The slot showing item, or null (for tests).
func slot_of(item: Item) -> ItemSlot:
	for container: Node in [_left, _right, _bag]:
		for node in container.find_children("*", "PanelContainer", true, false):
			if node is ItemSlot and (node as ItemSlot).item == item:
				return node
	return null


func _build() -> void:
	var dim := DropZone.new()
	dim.screen = self
	dim.color = Color(0.012, 0.01, 0.012, 0.8)
	UiKit.fill(dim)
	add_child(dim)
	var panel := UiKit.plate(32.0)
	UiKit.place(panel, Vector4(0.5, 0.5, 0.5, 0.5), Vector4(-600, -345, 600, 345))
	UiTheme.use_on(panel)
	add_child(panel)
	UiKit.name_panel(panel, "Inventory")
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	panel.add_child(column)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 16)
	column.add_child(top)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(gap)
	_boon_button = UiKit.button("Choose a boon", UiTheme.Kind.PRIMARY, 21)
	_boon_button.custom_minimum_size.x = 268
	_boon_button.pressed.connect(func() -> void: boon_requested.emit())
	top.add_child(_boon_button)

	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 40)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(body)

	# The doll: the hero between the worn slots.
	var worn := VBoxContainer.new()
	worn.add_theme_constant_override("separation", 8)
	body.add_child(worn)
	var doll := HBoxContainer.new()
	doll.add_theme_constant_override("separation", 14)
	worn.add_child(doll)
	_left = VBoxContainer.new()
	_left.add_theme_constant_override("separation", 10)
	_left.alignment = BoxContainer.ALIGNMENT_CENTER
	doll.add_child(_left)
	_doll = HeroDoll.new()
	_doll.custom_minimum_size = DOLL_SIZE
	doll.add_child(_doll)
	_right = VBoxContainer.new()
	_right.add_theme_constant_override("separation", 10)
	_right.alignment = BoxContainer.ALIGNMENT_CENTER
	doll.add_child(_right)
	_armor_label = UiKit.title("", 18, UiTheme.ARMOR)
	_armor_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	worn.add_child(_armor_label)

	# The bag and what's carried.
	var bag_box := VBoxContainer.new()
	bag_box.add_theme_constant_override("separation", 10)
	bag_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(bag_box)
	_bag_title = UiKit.heading("")
	bag_box.add_child(_bag_title)
	_bag = GridContainer.new()
	_bag.columns = BAG_COLUMNS
	_bag.add_theme_constant_override("h_separation", 10)
	_bag.add_theme_constant_override("v_separation", 10)
	bag_box.add_child(_bag)
	_purse = UiKit.label("", 17, UiTheme.TEXT_DIM)
	bag_box.add_child(_purse)
	var spacer := Control.new()
	spacer.custom_minimum_size.y = 12.0
	bag_box.add_child(spacer)
	bag_box.add_child(UiKit.wrapped("What you wear and carry is at risk: fail to escape and it's gone, with everything in the bag.",
			16, UiTheme.TEXT_MUTED))

	column.add_child(UiKit.label("Click an item to wear it or put it in the bag. Drag it out of the window to drop it. %s, Esc or a click outside closes the inventory."
			% UiKit.key_name("inventory"), 15, UiTheme.TEXT_MUTED))

	_tooltip = PanelContainer.new()
	_tooltip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tooltip.custom_minimum_size.x = TOOLTIP_WIDTH
	UiTheme.use_on(_tooltip)
	var ground := UiTheme.plate(Color.TRANSPARENT, false, 16.0)
	# (It lies over other words, which mustn't show through.)
	ground.backing_tint.a = 0.98
	_tooltip.add_theme_stylebox_override("panel", ground)
	_tooltip.hide()
	add_child(_tooltip)
	_tooltip_body = VBoxContainer.new()
	_tooltip_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tooltip_body.add_theme_constant_override("separation", 8)
	_tooltip.add_child(_tooltip_body)
	# (A card wider than the tooltip leaves its text fewer lines.)
	_tooltip_body.minimum_size_changed.connect(_tooltip.reset_size)


## A worn slot: the item, or the slot's dim icon.
func _worn_slot(slot: String) -> Control:
	var item: Item = Profile.equipped.get(slot)
	return UiKit.worn_slot(_item_slot(item, slot), slot, item, SLOT_SIZE)


## A slot (worn when slot names one, else the bag's) holding item, or empty.
func _item_slot(item: Item, slot: String) -> ItemSlot:
	var place := ItemSlot.new()
	place.screen = self
	place.item = item
	place.slot = slot
	place.custom_minimum_size = Vector2(SLOT_SIZE, SLOT_SIZE)
	place.mouse_filter = Control.MOUSE_FILTER_STOP
	place.add_theme_stylebox_override("panel", UiTheme.slot(item.color() if item else Color.TRANSPARENT, item != null and item.rarity >= Item.Rarity.RARE))
	if item:
		place.add_child(UiKit.centered(UiKit.icon(item.icon(), SLOT_SIZE * 0.88)))
	elif slot != "":
		place.add_child(UiKit.centered(UiKit.ghost(slot, SLOT_SIZE * 0.8)))
	if item and item.is_broken():
		place.modulate = Color(0.6, 0.6, 0.6)
	return place
