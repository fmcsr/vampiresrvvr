class_name EquipmentPanel
extends HubPanel
## Gear tab, laid out like the inventory in a run: the hero in 3D (HeroDoll; drag to turn it) between
## the slots of what it wears, armor with what's left of its durability; beside it the stash as a grid
## of item icons (filter by slot, sort by rarity or slot); and the item picked in either, compared with
## what's worn in its slot, where it can be equipped or taken off, repaired or sold. A right click on an
## item equips it or takes it off at once. Rare and better items ask before they are sold.

const TILE_SIZE := 78.0
const WORN_SIZE := 72.0
const DOLL_SIZE := Vector2(196, 430)
const GRID_COLUMNS := 6
## Filter buttons: slot ("" for all), label, icon.
const FILTERS := [["", "All", "backpack"], ["weapon", "Weapons", "broadsword"], ["helmet", "Helmets", "visored-helm"],
		["chest", "Chest armor", "leather-armor"], ["gloves", "Gloves", "long-glove"], ["boots", "Boots", "boots"],
		["cloak", "Cloaks", "hung-cloak"], ["trinket", "Charms", "gem-pendant"]]

var _left: VBoxContainer
var _doll: HeroDoll
var _right: VBoxContainer
var _armor_label: Label
var _repair_box: CenterContainer
var _stash_title: Label
var _filter_buttons: Array[Button] = []
var _sort_button: Button
var _grid: GridContainer
var _empty_label: Label
var _details: VBoxContainer
var _filter := ""
var _sort_by_rarity := true
## The item picked, in the stash or worn, or the empty slot picked ("" for none).
var _selected: Item
var _empty_slot := ""


func _ready() -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 22)
	add_child(row)

	var worn := VBoxContainer.new()
	worn.add_theme_constant_override("separation", 10)
	row.add_child(worn)
	worn.add_child(heading("Equipped"))
	var figure := HBoxContainer.new()
	figure.add_theme_constant_override("separation", 10)
	worn.add_child(figure)
	_left = _slot_column(figure)
	_doll = HeroDoll.new()
	_doll.custom_minimum_size = DOLL_SIZE
	figure.add_child(_doll)
	_right = _slot_column(figure)
	_armor_label = UiKit.title("", 16, Color(0.75, 0.86, 1.0), false, 600)
	_armor_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	worn.add_child(_armor_label)
	_repair_box = CenterContainer.new()
	worn.add_child(_repair_box)
	worn.add_child(UiKit.wrapped("Everything you wear is at risk: fail to escape and it's gone. The free basic kit can always be taken again.",
			15, DIM_COLOR))

	var middle := VBoxContainer.new()
	middle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	middle.add_theme_constant_override("separation", 10)
	row.add_child(middle)
	var stash_heading := heading("")
	_stash_title = stash_heading.get_child(0) as Label
	middle.add_child(stash_heading)
	var tools := HBoxContainer.new()
	tools.add_theme_constant_override("separation", 2)
	middle.add_child(tools)
	for filter: Array in FILTERS:
		# Slot filters show only their icon (named in the tooltip), so the row stays narrow.
		var button := UiKit.icon_button(filter[1] if filter[0] == "" else "", filter[2], UiTheme.Kind.QUIET, 14)
		button.tooltip_text = filter[1]
		button.toggle_mode = true
		button.pressed.connect(_set_filter.bind(filter[0]))
		tools.add_child(button)
		_filter_buttons.append(button)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tools.add_child(gap)
	_sort_button = UiKit.button("", UiTheme.Kind.QUIET, 14)
	_sort_button.pressed.connect(func() -> void:
		_sort_by_rarity = not _sort_by_rarity
		refresh())
	tools.add_child(_sort_button)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	middle.add_child(scroll)
	_grid = GridContainer.new()
	_grid.columns = GRID_COLUMNS
	_grid.add_theme_constant_override("h_separation", 8)
	_grid.add_theme_constant_override("v_separation", 8)
	scroll.add_child(_grid)
	_empty_label = UiKit.wrapped("", 16, DIM_COLOR)
	middle.add_child(_empty_label)

	var right := UiKit.plate(UiTheme.GOLD, 16.0, false)
	right.custom_minimum_size.x = 330
	right.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(right)
	_details = VBoxContainer.new()
	_details.add_theme_constant_override("separation", 10)
	right.add_child(_details)


func _slot_column(parent: Control) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	parent.add_child(column)
	return column


func refresh() -> void:
	if _selected and not Profile.stash.has(_selected) and Profile.equipped.get(_selected.slot) != _selected:
		_selected = null
	if Profile.equipped.has(_empty_slot):
		# Filled since: what fills it takes its place.
		_selected = Profile.equipped[_empty_slot]
		_empty_slot = ""
	_doll.refresh()
	for side: Array in [[_left, InventoryScreen.LEFT_SLOTS], [_right, InventoryScreen.RIGHT_SLOTS]]:
		UiKit.clear(side[0])
		for slot: String in side[1]:
			side[0].add_child(_worn_slot(slot))
	var armor := 0.0
	var whole := 0.0
	for slot in Item.ARMOR_SLOTS:
		var item: Item = Profile.equipped.get(slot)
		if item:
			armor += item.durability
			whole += item.max_durability
	_armor_label.text = "Armor  %d / %d" % [ceili(armor), roundi(whole)]
	UiKit.clear(_repair_box)
	var repair_cost := Profile.repair_all_cost()
	_repair_box.visible = repair_cost > 0
	if repair_cost > 0:
		var repair := UiKit.icon_button("Repair all  %d" % repair_cost, "two-coins", UiTheme.Kind.SECONDARY, 15, UiTheme.GOLD_COIN)
		repair.disabled = Profile.gold < repair_cost
		repair.pressed.connect(func() -> void:
			if Profile.repair_all():
				Audio.play("equip"))
		_repair_box.add_child(repair)

	for i in FILTERS.size():
		_filter_buttons[i].set_pressed_no_signal(FILTERS[i][0] == _filter)
	_sort_button.text = "Sort: rarity" if _sort_by_rarity else "Sort: slot"
	var items := Profile.stash.filter(func(item: Item) -> bool: return _filter == "" or item.slot == _filter)
	items.sort_custom(_by_rarity if _sort_by_rarity else _by_slot)
	_stash_title.text = "Stash  ·  %s" % UiKit.count_text(Profile.stash.size(), "item", "items")
	UiKit.clear(_grid)
	for item: Item in items:
		_grid.add_child(_tile(item, TILE_SIZE))
	_empty_label.visible = items.is_empty()
	if Profile.stash.is_empty():
		_empty_label.text = "Your stash is empty. Escape with loot or buy items in the Shop."
	else:
		_empty_label.text = "Nothing of this kind in your stash."
	_build_details()


## From the Prepare tab: show what's in that slot, and the stash items for it.
func focus_on(focus: String) -> void:
	if focus in Item.SLOTS:
		_filter = focus
		_selected = Profile.equipped.get(focus)
		_empty_slot = "" if _selected else focus
		refresh()


func _set_filter(slot: String) -> void:
	_filter = slot
	refresh()


func _select(item: Item) -> void:
	_selected = item
	_empty_slot = ""
	# The pressed tile is freed by this refresh, so refresh at the end of the frame.
	refresh.call_deferred()


func _select_empty(slot: String) -> void:
	_selected = null
	_empty_slot = slot
	refresh.call_deferred()


func _equip(item: Item) -> void:
	Audio.play("equip")
	Profile.equip(item)


func _unequip(slot: String) -> void:
	Audio.play("unequip")
	Profile.unequip(slot)


func _worn_slot(slot: String) -> Control:
	var item: Item = Profile.equipped.get(slot)
	return UiKit.worn_slot(_tile(item, WORN_SIZE) if item else _empty_tile(slot), slot, item, WORN_SIZE)


## An item, in the stash or worn, as an icon in a frame of its rarity color; the selected one glows.
func _tile(item: Item, size: float) -> Button:
	var button := UiKit.button("", UiTheme.Kind.QUIET)
	button.custom_minimum_size = Vector2(size, size)
	button.tooltip_text = "%s\n%s %s" % [item.title, item.rarity_name(), item.slot_name().to_lower()]
	button.pressed.connect(_select.bind(item))
	var worn: bool = Profile.equipped.get(item.slot) == item
	button.gui_input.connect(func(event: InputEvent) -> void:
		var click := event as InputEventMouseButton
		if click and click.pressed and click.button_index == MOUSE_BUTTON_RIGHT:
			button.accept_event()
			# At the end of the frame: the profile's change rebuilds the tiles, this one too.
			if worn:
				_unequip.call_deferred(item.slot)
			else:
				_equip.call_deferred(item))
	var frame := UiKit.item_slot(item, size - 8.0, item == _selected)
	UiKit.place(frame, Vector4(0, 0, 1, 1), Vector4(4, 4, -4, -4))
	button.add_child(frame)
	if item.free and not worn:
		var tag := UiKit.label("kit", 12, UiTheme.TEXT_MUTED, true)
		UiKit.place(tag, Vector4(1, 1, 1, 1), Vector4(-28, -22, -8, -6))
		button.add_child(tag)
	return button


## An empty slot: its dim glyph; with "free" on it while the kit's own item for it can be taken.
func _empty_tile(slot: String) -> Button:
	var button := UiKit.button("", UiTheme.Kind.QUIET)
	button.custom_minimum_size = Vector2(WORN_SIZE, WORN_SIZE)
	button.tooltip_text = "Empty %s slot" % Item.SLOT_NAMES[slot].to_lower()
	button.pressed.connect(_select_empty.bind(slot))
	var frame := UiKit.icon_slot(UiKit.icon_texture(Item.SLOT_ICONS[slot]), WORN_SIZE - 8.0, UiTheme.TEXT_MUTED, slot == _empty_slot)
	frame.modulate.a = 0.55
	UiKit.place(frame, Vector4(0, 0, 1, 1), Vector4(4, 4, -4, -4))
	button.add_child(frame)
	if not Profile.has_free_basic(slot):
		var tag := UiKit.label("free", 12, UiTheme.GOOD, true)
		UiKit.place(tag, Vector4(1, 1, 1, 1), Vector4(-32, -22, -8, -6))
		button.add_child(tag)
	return button


## The selected item, how it compares with what you wear in its slot, and what you can do with it.
func _build_details() -> void:
	UiKit.clear(_details)
	if _empty_slot != "":
		_build_empty_details()
		return
	if _selected == null:
		_details.add_child(UiKit.title("No item selected", 18, UiTheme.TEXT_DIM, false, 600))
		_details.add_child(UiKit.wrapped("Pick an item you wear or one in your stash. A right click equips it or takes it off at once.",
				16, DIM_COLOR))
		return
	var item := _selected
	_details.add_child(UiKit.item_card(item, 64.0))
	_details.add_child(HSeparator.new())
	var worn: Item = Profile.equipped.get(item.slot)
	if worn == item:
		_details.add_child(UiKit.wrapped("You wear this.", 15, DIM_COLOR))
	elif worn == null:
		_details.add_child(UiKit.wrapped("Nothing worn in this slot: every bonus is a gain.", 15, UiTheme.GOOD))
	else:
		_details.add_child(UiKit.comparison(item, worn))
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 8)
	_details.add_child(buttons)
	var change := UiKit.button("Equip" if worn != item else "Unequip", UiTheme.Kind.PRIMARY if worn != item else UiTheme.Kind.SECONDARY, 17)
	change.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	change.pressed.connect(_equip.bind(item) if worn != item else _unequip.bind(item.slot))
	buttons.add_child(change)
	if item.repair_cost() > 0:
		_details.add_child(_repair_button(item))
	if item.free:
		_details.add_child(UiKit.label("Free kit: can't be sold", 14, DIM_COLOR))
	elif worn != item:
		var sell := UiKit.icon_button("Sell  %d" % item.sell_price(), "two-coins", UiTheme.Kind.SECONDARY, 16, UiTheme.GOLD_COIN)
		sell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sell.pressed.connect(_on_sell_pressed.bind(item))
		buttons.add_child(sell)


## An empty slot, and the free kit's item for it.
func _build_empty_details() -> void:
	_details.add_child(UiKit.title("Empty %s slot" % Item.SLOT_NAMES[_empty_slot].to_lower(), 18, UiTheme.TEXT_DIM, false, 600))
	if Profile.has_free_basic(_empty_slot):
		_details.add_child(UiKit.wrapped("The free kit's %s is in your stash." % ItemGenerator.BASIC_TITLES[_empty_slot], 16, DIM_COLOR))
		return
	_details.add_child(UiKit.item_card(ItemGenerator.free_basic(_empty_slot), 64.0))
	var take := UiKit.button("Take it  ·  free", UiTheme.Kind.PRIMARY, 17)
	take.pressed.connect(func() -> void:
		Audio.play("equip")
		Profile.take_free_basic(_empty_slot))
	_details.add_child(take)


## Repairs one damaged piece of armor for its cost in gold.
func _repair_button(item: Item) -> Button:
	var repair := UiKit.icon_button("Repair  %d" % item.repair_cost(), "two-coins", UiTheme.Kind.SECONDARY, 16, UiTheme.GOLD_COIN)
	repair.disabled = Profile.gold < item.repair_cost()
	repair.pressed.connect(func() -> void:
		if Profile.repair(item):
			Audio.play("equip"))
	return repair


func _on_sell_pressed(item: Item) -> void:
	if item.rarity < Item.Rarity.RARE:
		_sell(item)
		return
	UiKit.confirm(get_tree().root, "Sell %s?" % item.title,
			"You get %d gold. A sold item is gone for good." % item.sell_price(), "Sell", _sell.bind(item))


func _sell(item: Item) -> void:
	Profile.sell(item)
	Audio.play("gold")


static func _by_rarity(a: Item, b: Item) -> bool:
	if a.rarity != b.rarity:
		return a.rarity > b.rarity
	return Item.SLOTS.find(a.slot) < Item.SLOTS.find(b.slot)


static func _by_slot(a: Item, b: Item) -> bool:
	if a.slot != b.slot:
		return Item.SLOTS.find(a.slot) < Item.SLOTS.find(b.slot)
	return a.rarity > b.rarity
