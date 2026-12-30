class_name EquipmentPanel
extends HubPanel
## Gear tab. On the left the hero as he stands in the camp (drag to turn him), between the slots of what he wears, armor
## with what's left of its durability. On the right a sheet with the stash as a grid of items (one kind of them or all,
## by rarity or by slot) and the item picked in either: what it gives, how it compares with what's worn in its slot, and
## what can be done with it. A double click or a right click on an item equips it or takes it off at once. Runes are set
## here: a socket shows the runes that could go into it, a rune the gear it could go into. Rare and better items ask
## before they are sold.

const TILE_SIZE := 82.0
const WORN_SIZE := 80.0
const GRID_COLUMNS := 5
## Where the hero stands (px from the tab's left), how far to his sides his slots are, and where the sheet begins.
const HERO_X := 254.0
const SLOTS_ASIDE := 196.0
const SHEET_LEFT := 512.0
const DETAILS_WIDTH := 296.0
const DETAILS_PADDING := 18.0
## The kinds the stash can show, in order ("" for all), and what their buttons say in their tooltips.
const FILTERS := {"": "Everything", "weapon": "Weapons", "helmet": "Helmets", "chest": "Chest armor", "gloves": "Gloves",
		"boots": "Boots", "cloak": "Cloaks", "trinket": "Charms", "rune": "Runes"}

var _left: VBoxContainer
var _right: VBoxContainer
var _armor_label: Label
var _repair_box: CenterContainer
var _count_label: Label
var _filter_buttons: Dictionary[String, Button] = {}
var _sort_button: Button
var _grid: GridContainer
var _empty_label: Label
## The picked item's card, and what can be done with it under it.
var _details: VBoxContainer
var _actions: VBoxContainer
var _filter := ""
var _sort_by_rarity := true
## The item picked, in the stash or worn, or the empty slot picked ("" for none).
var _selected: Item
var _empty_slot := ""
## The socket of the picked item that a rune is being chosen for, or -1.
var _socket := -1
## The tile of every item in the stash's grid, and of every one worn.
var _tiles: Dictionary[Item, Button] = {}
var _worn_tiles: Dictionary[Item, Button] = {}


func _init() -> void:
	super(true)


func _ready() -> void:
	var layers := Control.new()
	layers.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(layers)
	_build_figure(layers)
	_build_sheet(layers)


func _build_figure(parent: Control) -> void:
	var turning := TurnArea.new(CampView.YAW)
	turning.tooltip_text = "Drag to turn"
	turning.turned.connect(func(yaw: float) -> void: camp.turn(yaw))
	UiKit.place(turning, Vector4(0, 0, 0, 1), Vector4(HERO_X - 140.0, 0, HERO_X + 140.0, -110))
	parent.add_child(turning)
	_left = _slot_column(parent, HERO_X - SLOTS_ASIDE)
	_right = _slot_column(parent, HERO_X + SLOTS_ASIDE)
	var foot := VBoxContainer.new()
	foot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	foot.alignment = BoxContainer.ALIGNMENT_END
	foot.add_theme_constant_override("separation", 6)
	UiKit.place(foot, Vector4(0, 1, 0, 1), Vector4(HERO_X - 236.0, -140, HERO_X + 236.0, 0))
	parent.add_child(foot)
	_armor_label = UiKit.title("", 21, UiTheme.ARMOR, true)
	foot.add_child(_armor_label)
	_repair_box = CenterContainer.new()
	foot.add_child(_repair_box)
	var risk := UiKit.wrapped("What you wear is at risk: fail to escape and it's gone. The free kit can always be taken again.", 16, UiTheme.TEXT_DIM, true)
	foot.add_child(risk)
	for label: Label in [_armor_label, risk]:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


func _slot_column(parent: Control, middle: float) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 10)
	UiKit.place(column, Vector4(0, 0, 0, 0), Vector4(middle - WORN_SIZE * 0.5, 4, middle + WORN_SIZE * 0.5, 4))
	parent.add_child(column)
	return column


func _build_sheet(parent: Control) -> void:
	var sheet := UiKit.plate(26.0)
	UiKit.place(sheet, Vector4(0, 0, 1, 1), Vector4(SHEET_LEFT, 0, 0, 0))
	parent.add_child(sheet)
	UiKit.name_panel(sheet, "Stash")
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	sheet.add_child(row)

	var stash := VBoxContainer.new()
	stash.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stash.add_theme_constant_override("separation", 10)
	row.add_child(stash)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	stash.add_child(top)
	_count_label = UiKit.aside("")
	_count_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_count_label)
	_sort_button = UiKit.button("", UiTheme.Kind.QUIET, 15)
	_sort_button.pressed.connect(func() -> void:
		_sort_by_rarity = not _sort_by_rarity
		refresh())
	top.add_child(_sort_button)
	var kinds := HBoxContainer.new()
	kinds.add_theme_constant_override("separation", 3)
	# In line with the tiles under it, whose frames begin a little inside them.
	var row_of_kinds := MarginContainer.new()
	row_of_kinds.add_theme_constant_override("margin_left", 4)
	row_of_kinds.add_child(kinds)
	stash.add_child(row_of_kinds)
	for kind: String in FILTERS:
		var button := _filter_button(kind)
		kinds.add_child(button)
		_filter_buttons[kind] = button

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	stash.add_child(scroll)
	_grid = GridContainer.new()
	_grid.columns = GRID_COLUMNS
	_grid.add_theme_constant_override("h_separation", 4)
	_grid.add_theme_constant_override("v_separation", 4)
	scroll.add_child(_grid)
	_empty_label = UiKit.wrapped("", 17, DIM_COLOR)
	stash.add_child(_empty_label)

	var picked := PanelContainer.new()
	picked.add_theme_stylebox_override("panel", UiTheme.shade(DETAILS_PADDING))
	picked.custom_minimum_size.x = DETAILS_WIDTH
	row.add_child(picked)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	picked.add_child(column)
	var told := ScrollContainer.new()
	told.size_flags_vertical = Control.SIZE_EXPAND_FILL
	told.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(told)
	_details = VBoxContainer.new()
	_details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_details.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_details.add_theme_constant_override("separation", 12)
	told.add_child(_details)
	_actions = VBoxContainer.new()
	_actions.add_theme_constant_override("separation", 8)
	column.add_child(_actions)


## A button that shows one kind of gear in the stash ("" for all of it): a small plate with its sign, burning once chosen.
func _filter_button(kind: String) -> Button:
	var button := UiKit.sign_button("all" if kind == "" else kind)
	button.toggle_mode = true
	button.tooltip_text = FILTERS[kind]
	button.pressed.connect(_set_filter.bind(kind))
	return button


func refresh() -> void:
	_socket = -1
	if _selected and not Profile.stash.has(_selected) and Profile.equipped.get(_selected.slot) != _selected:
		_selected = null
	if Profile.equipped.has(_empty_slot):
		# Filled since: what fills it takes its place.
		_selected = Profile.equipped[_empty_slot]
		_empty_slot = ""
	_worn_tiles.clear()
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
	_armor_label.text = "Armor %d of %d" % [ceili(armor), roundi(whole)]
	UiKit.clear(_repair_box)
	var repair_cost := Profile.repair_all_cost()
	_repair_box.visible = repair_cost > 0
	if repair_cost > 0:
		var repair := UiKit.button("Repair all for %d gold" % repair_cost, UiTheme.Kind.SECONDARY, 16)
		repair.disabled = Profile.gold < repair_cost
		repair.pressed.connect(func() -> void:
			if Profile.repair_all():
				Audio.play("equip"))
		_repair_box.add_child(repair)

	for kind in _filter_buttons:
		_filter_buttons[kind].set_pressed_no_signal(kind == _filter)
	_sort_button.text = "By rarity" if _sort_by_rarity else "By slot"
	var items := Profile.stash.filter(func(item: Item) -> bool: return _filter == "" or item.slot == _filter)
	items.sort_custom(_by_rarity if _sort_by_rarity else _by_slot)
	_count_label.text = UiKit.count_text(Profile.stash.size(), "item", "items")
	_lay_out(items)
	_empty_label.visible = items.is_empty()
	if Profile.stash.is_empty():
		_empty_label.text = "Your stash is empty. Escape with loot or buy items in the Shop."
	else:
		_empty_label.text = "Nothing of this kind in your stash."
	_build_details()


## The stash's grid shows items, in that order. Tiles of items that stay do too: one that was made anew under the
## mouse would be slower and lose a double click.
func _lay_out(items: Array) -> void:
	for item: Item in _tiles.keys():
		if item not in items:
			_grid.remove_child(_tiles[item])
			_tiles[item].queue_free()
			_tiles.erase(item)
	for i in items.size():
		var item: Item = items[i]
		if not _tiles.has(item):
			_tiles[item] = _tile(item, TILE_SIZE)
			_grid.add_child(_tiles[item])
		_grid.move_child(_tiles[item], i)
		_light_up(item, item == _selected)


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
	_socket = -1
	if _empty_slot != "":
		_selected = item
		_empty_slot = ""
		refresh.call_deferred()
		return
	_light_up(_selected, false)
	_selected = item
	_light_up(_selected, true)
	_build_details()


## The frame round an item's tile glows, or no more.
func _light_up(item: Item, lit: bool) -> void:
	var tile: Button = _tiles.get(item, _worn_tiles.get(item))
	if tile:
		(tile.get_child(0) as PanelContainer).add_theme_stylebox_override("panel", UiTheme.slot(item.color(), lit))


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
	var tile := _tile(item, WORN_SIZE) if item else _empty_tile(slot)
	if item:
		_worn_tiles[item] = tile
	return UiKit.worn_slot(tile, slot, item, WORN_SIZE)


## An item, in the stash or worn, as an icon in a frame of its rarity color; the selected one glows.
func _tile(item: Item, size: float) -> Button:
	var button := UiKit.button("", UiTheme.Kind.QUIET)
	button.custom_minimum_size = Vector2(size, size)
	button.tooltip_text = "%s\n%s %s" % [item.title, item.rarity_name(), item.slot_name().to_lower()]
	button.pressed.connect(_select.bind(item))
	var worn: bool = Profile.equipped.get(item.slot) == item
	button.gui_input.connect(func(event: InputEvent) -> void:
		var click := event as InputEventMouseButton
		if click and click.pressed and (click.button_index == MOUSE_BUTTON_RIGHT or click.double_click and click.button_index == MOUSE_BUTTON_LEFT):
			button.accept_event()
			# At the end of the frame: the profile's change rebuilds the tiles, this one too.
			if item.is_rune():
				_set_into_weapon.call_deferred(item)
			elif worn:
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


## An empty slot: the ghost of what goes there; with "free" on it while the kit's own item for it can be taken.
func _empty_tile(slot: String) -> Button:
	var button := UiKit.button("", UiTheme.Kind.QUIET)
	button.custom_minimum_size = Vector2(WORN_SIZE, WORN_SIZE)
	button.tooltip_text = "Empty %s slot" % Item.SLOT_NAMES[slot].to_lower()
	button.pressed.connect(_select_empty.bind(slot))
	var frame := UiKit.empty_slot(slot, WORN_SIZE - 8.0, slot == _empty_slot)
	UiKit.place(frame, Vector4(0, 0, 1, 1), Vector4(4, 4, -4, -4))
	button.add_child(frame)
	if not Profile.has_free_basic(slot):
		var tag := UiKit.label("free", 13, UiTheme.EMBER_BRIGHT, true)
		UiKit.place(tag, Vector4(1, 1, 1, 1), Vector4(-34, -24, -8, -6))
		button.add_child(tag)
	return button


## The picked item, how it compares with what you wear in its slot, and what you can do with it.
func _build_details() -> void:
	UiKit.clear(_details)
	UiKit.clear(_actions)
	if _empty_slot != "":
		_build_empty_details()
		return
	if _selected == null:
		_details.add_child(UiKit.wrapped("Pick an item you wear or one in your stash. A double click or a right click equips it or takes it off at once.",
				17, DIM_COLOR))
		return
	if _selected.is_rune():
		_build_rune_details(_selected)
		return
	if _socket >= 0:
		_build_socket_details(_selected, _socket)
		return
	var item := _selected
	var worn: Item = Profile.equipped.get(item.slot)
	var wide := DETAILS_WIDTH - DETAILS_PADDING * 2.0
	_details.add_child(UiKit.item_card(item, 72.0, wide, worn if worn != item else null, func(socket: int) -> void:
		_socket = socket
		_build_details()))
	_details.add_child(HSeparator.new())
	if worn == item:
		_details.add_child(UiKit.wrapped("You wear this.", 16, DIM_COLOR))
	elif worn == null:
		_details.add_child(UiKit.as_wide(UiKit.wrapped("You wear nothing in this slot: all of it is a gain.", 16, UiTheme.TEXT_DIM), wide))
	else:
		_details.add_child(UiKit.comparison(item, worn))
	if item.repair_cost() > 0:
		_actions.add_child(_repair_button(item))
	if item.free:
		_actions.add_child(UiKit.label("Free kit: can't be sold", 15, DIM_COLOR))
	elif worn != item:
		_actions.add_child(_sell_button(item))
	var change := UiKit.button("Equip" if worn != item else "Take off", UiTheme.Kind.PRIMARY if worn != item else UiTheme.Kind.SECONDARY, 20)
	change.pressed.connect(_equip.bind(item) if worn != item else _unequip.bind(item.slot))
	_actions.add_child(change)


func _sell_button(item: Item) -> Button:
	var sell := UiKit.button("Sell for %d gold" % Profile.sell_price(item), UiTheme.Kind.SECONDARY, 17)
	sell.pressed.connect(_on_sell_pressed.bind(item))
	return sell


## A rune, and everything worn it could be set into: the weapon and the clothes that have sockets.
func _build_rune_details(rune: Item) -> void:
	var wide := DETAILS_WIDTH - DETAILS_PADDING * 2.0
	_details.add_child(UiKit.item_card(rune, 72.0, wide))
	_details.add_child(HSeparator.new())
	_details.add_child(UiKit.heading("Set it into", 19))
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 2)
	_details.add_child(rows)
	for slot in Item.SLOTS:
		var host: Item = Profile.equipped.get(slot)
		if host == null or host.sockets() == 0:
			continue
		var socket := _next_socket(host)
		var there := host.rune_in(socket)
		var row := _row(host.icon(), host.title, "Instead of the %s" % there.title if there else "Empty socket", host.color())
		row.name = "Host_" + slot
		row.pressed.connect(func() -> void:
			Audio.play("equip")
			Profile.set_rune(host, socket, rune))
		rows.add_child(row)
	if rows.get_child_count() == 0:
		_details.add_child(UiKit.as_wide(UiKit.wrapped("Nothing you wear has a socket. Every weapon has one, and Rare and Legendary clothes do.", 16, DIM_COLOR), wide))
	_actions.add_child(_sell_button(rune))


## The first empty socket, or the first one if they're all taken.
static func _next_socket(host: Item) -> int:
	for i in host.sockets():
		if host.rune_in(i) == null:
			return i
	return 0


## A double click on a rune: into the weapon in hand.
func _set_into_weapon(rune: Item) -> void:
	var weapon: Item = Profile.equipped.get("weapon")
	if weapon:
		Audio.play("equip")
		Profile.set_rune(weapon, 0, rune)


## A socket of an item, and the runes in the stash that could go into it (alike ones once).
func _build_socket_details(host: Item, socket: int) -> void:
	var wide := DETAILS_WIDTH - DETAILS_PADDING * 2.0
	_details.add_child(UiKit.as_wide(UiKit.wrapped("Rune for %s" % host.title, 18, host.color()), wide))
	_details.add_child(UiKit.socket_line(host, socket, wide))
	_details.add_child(HSeparator.new())
	var runes := Profile.stash.filter(func(item: Item) -> bool: return item.is_rune())
	runes.sort_custom(_by_rarity)
	if runes.is_empty():
		_details.add_child(UiKit.as_wide(UiKit.wrapped("You have no runes. Bosses, elites and chests leave them, and the Shop sells some.", 16, DIM_COLOR), wide))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_details.add_child(scroll)
	var rows := VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 2)
	scroll.add_child(rows)
	var seen: Array[String] = []
	for rune: Item in runes:
		var kind := "%s_%d" % [rune.base, rune.rarity]
		if kind in seen:
			continue
		seen.append(kind)
		var row := _row(rune.icon(), "%s %s" % [rune.rarity_name(), rune.title], Rune.weapon_text(rune) if host.slot == "weapon" else Rune.worn_text(rune), rune.color())
		row.name = "Rune_" + kind
		row.pressed.connect(func() -> void:
			Audio.play("equip")
			Profile.set_rune(host, socket, rune))
		rows.add_child(row)
	if host.rune_in(socket):
		var out := UiKit.button("Take it out", UiTheme.Kind.SECONDARY, 17)
		out.pressed.connect(func() -> void:
			Audio.play("unequip")
			Profile.take_rune(host, socket))
		_actions.add_child(out)
	var back := UiKit.button("Back", UiTheme.Kind.QUIET, 17)
	back.pressed.connect(func() -> void:
		_socket = -1
		_build_details())
	_actions.add_child(back)


## A row to click: a picture, a name in its color and a few words under it.
func _row(picture: Texture2D, name: String, words: String, color: Color) -> Button:
	var row := UiKit.button("", UiTheme.Kind.QUIET)
	var inside := HBoxContainer.new()
	inside.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inside.add_theme_constant_override("separation", 10)
	UiKit.place(inside, Vector4(0, 0, 1, 1), Vector4(2, 0, -2, 0))
	row.add_child(inside)
	var icon := UiKit.icon(picture, 38.0)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	inside.add_child(icon)
	var lines := VBoxContainer.new()
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lines.add_theme_constant_override("separation", -1)
	inside.add_child(lines)
	var wide := DETAILS_WIDTH - DETAILS_PADDING * 2.0 - 54.0
	lines.add_child(UiKit.as_wide(UiKit.wrapped(name, 16, color), wide))
	lines.add_child(UiKit.as_wide(UiKit.wrapped(words, 14, UiTheme.TEXT_DIM), wide))
	row.custom_minimum_size.y = maxf(46.0, lines.get_combined_minimum_size().y + 8.0)
	return row


## An empty slot, and the free kit's item for it.
func _build_empty_details() -> void:
	_details.add_child(UiKit.wrapped("Nothing worn as %s." % Item.SLOT_NAMES[_empty_slot].to_lower(), 17, DIM_COLOR))
	if Profile.has_free_basic(_empty_slot):
		_details.add_child(UiKit.wrapped("The free kit's %s is in your stash." % ItemGenerator.BASIC_TITLES[_empty_slot], 17, DIM_COLOR))
		return
	_details.add_child(UiKit.item_card(ItemGenerator.free_basic(_empty_slot), 72.0, DETAILS_WIDTH - DETAILS_PADDING * 2.0))
	var take := UiKit.button("Take it for free", UiTheme.Kind.PRIMARY, 19)
	take.pressed.connect(func() -> void:
		Audio.play("equip")
		Profile.take_free_basic(_empty_slot))
	_actions.add_child(take)


## Repairs one damaged piece of armor for its cost in gold.
func _repair_button(item: Item) -> Button:
	var repair := UiKit.button("Repair for %d gold" % item.repair_cost(), UiTheme.Kind.SECONDARY, 17)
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
			("You get %d gold. A sold item is gone for good." + (" The runes in it stay with you." if not item.set_runes().is_empty() else "")) % Profile.sell_price(item), "Sell", _sell.bind(item))


func _sell(item: Item) -> void:
	Profile.sell(item)
	Audio.play("gold")


static func _by_rarity(a: Item, b: Item) -> bool:
	if a.rarity != b.rarity:
		return a.rarity > b.rarity
	return _place_of(a) < _place_of(b)


static func _by_slot(a: Item, b: Item) -> bool:
	if a.slot != b.slot:
		return _place_of(a) < _place_of(b)
	return a.rarity > b.rarity


## Runes come after everything that's worn, bough by bough.
static func _place_of(item: Item) -> int:
	return 10 + Rune.KINDS.keys().find(item.base) if item.is_rune() else Item.SLOTS.find(item.slot)
