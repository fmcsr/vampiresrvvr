class_name InventoryScreen
extends CanvasLayer
## The inventory, opened with Tab during a run (Main pauses the game), laid out like Diablo's: the
## hero in 3D (HeroDoll; drag to turn it) between the slots of what it wears, the helmet, chest armor
## and boots on its left and the weapon and charm on its right, armor with what's left of its
## durability; the bag of found items beside it; the gold, potions and cores carried; and the boons
## waiting since the last level-ups. A click (left or right) on an item in the bag wears it, what
## was worn going into the bag; on a worn one, puts it in the bag. Items can be dragged as well:
## onto a worn slot to wear, onto the bag to take off, out of the window to drop on the ground,
## where it lies until the hero walks off and comes back for it. Hovering an item shows it in full
## beside it, compared with what's worn in its slot. Mouse only, like the level-up cards.

signal toggle_requested
signal boon_requested

const SLOT_SIZE := 84.0
const BAG_COLUMNS := 6
## The worn slots on the doll's left and on its right.
const LEFT_SLOTS: Array[String] = ["helmet", "chest", "boots"]
const RIGHT_SLOTS: Array[String] = ["weapon", "trinket"]
const DOLL_SIZE := Vector2(250, 340)
const EMPTY_ACCENT := Color(0.35, 0.33, 0.31)
const ARMOR_FILL := Color(0.26, 0.5, 0.92)
const TOOLTIP_WIDTH := 340.0
## The tooltip stands this far (px) from the item it shows.
const TOOLTIP_GAP := 12.0
const HINT_COLOR := Color(0.62, 0.58, 0.52)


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


## The dim screen around the window: an item dragged out onto it is dropped on the ground.
class DropZone extends ColorRect:
	var screen: InventoryScreen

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
	for i in RunDirector.BAG_SIZE:
		_bag.add_child(_item_slot(director.items[i] if i < director.items.size() else null, ""))
	_bag_title.text = "Bag  ·  %d / %d" % [director.items.size(), RunDirector.BAG_SIZE]
	_boon_button.visible = _player.pending_boons > 0
	_boon_button.text = ("Choose a boon" if _player.pending_boons == 1 else "Choose a boon (%d)" % _player.pending_boons)
	_armor_label.text = "Armor  %d / %d" % [ceili(_player.armor), roundi(_player.max_armor)]
	_purse.text = "%d gold   ·   %s   ·   %s" % [director.gold, UiKit.count_text(_player.potions, "potion", "potions"),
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
	var icon := UiKit.item_icon(item, SLOT_SIZE - 20.0)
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
	_tooltip_body.add_child(UiKit.item_card(item, 56.0))
	if place.slot == "":
		_tooltip_body.add_child(HSeparator.new())
		var worn: Item = Profile.equipped.get(item.slot)
		if worn:
			_tooltip_body.add_child(UiKit.comparison(item, worn, 15))
		else:
			_tooltip_body.add_child(UiKit.wrapped("Nothing worn in this slot: every bonus is a gain.", 14, UiTheme.GOOD))
	_tooltip_body.add_child(HSeparator.new())
	var hint := "Click: wear it  ·  drag out: drop it" if place.slot == "" else "Click: put it in the bag  ·  drag out: drop it"
	_tooltip_body.add_child(UiKit.label(hint, 14, HINT_COLOR))
	(_tooltip.get_theme_stylebox("panel") as KitFrame).glow = Color(item.color(), 0.18)
	(_tooltip.get_theme_stylebox("panel") as KitFrame).line = Color(item.color(), 0.6)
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
	dim.color = Color(0.02, 0.01, 0.01, 0.8)
	UiKit.place(dim, Vector4(0, 0, 1, 1), Vector4.ZERO)
	add_child(dim)
	var panel := UiKit.plate(UiTheme.GOLD, 24.0)
	UiKit.place(panel, Vector4(0.5, 0.5, 0.5, 0.5), Vector4(-590, -320, 590, 320))
	add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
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
	body.add_theme_constant_override("separation", 40)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(body)

	# The doll: the hero between the worn slots.
	var worn := VBoxContainer.new()
	worn.add_theme_constant_override("separation", 8)
	body.add_child(worn)
	worn.add_child(UiKit.heading("Worn"))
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
	_armor_label = UiKit.title("", 17, Color(0.75, 0.86, 1.0), false, 600)
	_armor_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	worn.add_child(_armor_label)

	# The bag and what's carried.
	var bag_box := VBoxContainer.new()
	bag_box.add_theme_constant_override("separation", 10)
	bag_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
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
	var spacer := Control.new()
	spacer.custom_minimum_size.y = 12.0
	bag_box.add_child(spacer)
	bag_box.add_child(UiKit.wrapped("What you wear and carry is at risk: fail to escape and it's gone, with everything in the bag.",
			15, UiTheme.TEXT_MUTED))

	column.add_child(UiKit.label("Click an item to wear it or put it in the bag. Drag it onto a slot, or out of the window to drop it.   %s: close"
			% UiKit.key_name("inventory"), 15, UiTheme.TEXT_MUTED))

	_tooltip = PanelContainer.new()
	_tooltip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tooltip.custom_minimum_size.x = TOOLTIP_WIDTH
	_tooltip.add_theme_stylebox_override("panel", UiTheme.plate(UiTheme.GOLD, false, 14.0))
	_tooltip.hide()
	add_child(_tooltip)
	_tooltip_body = VBoxContainer.new()
	_tooltip_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tooltip_body.add_theme_constant_override("separation", 8)
	_tooltip.add_child(_tooltip_body)


## A worn slot: the item (or the slot's dim icon), and for armor what's left of its durability,
## the slot's name below.
func _worn_slot(slot: String) -> Control:
	var item: Item = Profile.equipped.get(slot)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	box.add_child(_item_slot(item, slot))
	if item and item.is_armor():
		var bar := UiKit.bar(ARMOR_FILL if not item.is_broken() else Color(0.4, 0.4, 0.42), Color(0.02, 0.03, 0.07, 0.9))
		bar.custom_minimum_size = Vector2(SLOT_SIZE, 8)
		bar.value = item.durability / maxf(item.max_durability, 1.0)
		box.add_child(bar)
	var name := UiKit.label(Item.SLOT_NAMES[slot], 13, UiTheme.TEXT_MUTED)
	name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name.custom_minimum_size.x = SLOT_SIZE
	box.add_child(name)
	return box


## A slot (worn when slot names one, else the bag's) holding item, or empty.
func _item_slot(item: Item, slot: String) -> ItemSlot:
	var place := ItemSlot.new()
	place.screen = self
	place.item = item
	place.slot = slot
	place.custom_minimum_size = Vector2(SLOT_SIZE, SLOT_SIZE)
	place.mouse_filter = Control.MOUSE_FILTER_STOP
	var accent := item.color() if item else EMPTY_ACCENT
	place.add_theme_stylebox_override("panel", UiTheme.slot(accent, item != null and item.rarity >= Item.Rarity.RARE))
	if item:
		place.add_child(UiKit.item_icon(item, SLOT_SIZE - 20.0))
	elif slot != "":
		var glyph := UiKit.icon(UiKit.icon_texture(Item.SLOT_ICONS[slot]), SLOT_SIZE - 20.0, accent)
		glyph.modulate.a = 0.35
		place.add_child(glyph)
	if item and item.is_broken():
		place.modulate = Color(0.6, 0.6, 0.6)
	return place
