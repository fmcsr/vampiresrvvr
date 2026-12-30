class_name ShopPanel
extends HubPanel
## Shop tab, in two halves. Buying: today's wares and runes, new ones after every run, and the free kit: one plain item for
## each slot, so a player who lost everything can always gear up. Selling: the stash laid out on the counter; a click puts
## a thing on the pile or takes it off, and the pile is sold in one go.

const WARE_ICON := 64.0
const RUNE_ICON := 60.0
const KIT_SIZE := 52.0
const PADDING := 18.0
## How wide what's written on a ware's card is (px), three of them side by side, and on a rune's, two under them.
const WARE_WIDTH := 370.0
const RUNE_WIDTH := 326.0
const TILE_SIZE := 82.0
const COUNTER_COLUMNS := 9
const DETAILS_WIDTH := 330.0
## The pile asks before it's sold when something this rare lies in it.
const ASKS_FROM := Item.Rarity.RARE

var _halves: Dictionary[String, Button] = {}
var _buying: VBoxContainer
var _selling: HBoxContainer
var _wares: HBoxContainer
var _runes: HBoxContainer
var _kit: HBoxContainer
## The free kit with its words, hidden while he sells.
var _free: HBoxContainer
var _is_selling := false
## What lies on the pile, and the thing shown beside the counter.
var _pile: Array[Item] = []
var _shown: Item
var _counter: GridContainer
var _tiles: Dictionary[Item, Button] = {}
var _nothing: Label
var _details: VBoxContainer
var _sum: Label
var _sell: Button
var _quick: HBoxContainer


func _ready() -> void:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	add_child(column)
	var halves := HBoxContainer.new()
	halves.add_theme_constant_override("separation", 8)
	column.add_child(halves)
	for half: String in ["Buy", "Sell"]:
		var button := UiKit.button(half, UiTheme.Kind.TAB, 22)
		button.toggle_mode = true
		button.custom_minimum_size = Vector2(130, 42)
		button.pressed.connect(show_half.bind(half == "Sell"))
		button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		halves.add_child(button)
		_halves[half] = button
	_build_free_kit(halves)
	_build_buying(column)
	_build_selling(column)


## The free kit, at the right end of the row the halves are picked in.
func _build_free_kit(parent: Control) -> void:
	_free = HBoxContainer.new()
	_free.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_free.alignment = BoxContainer.ALIGNMENT_END
	_free.add_theme_constant_override("separation", 14)
	parent.add_child(_free)
	var words := VBoxContainer.new()
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	words.add_theme_constant_override("separation", -4)
	var name := heading("Free kit")
	name.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	words.add_child(name)
	var what := UiKit.label("One plain piece for each slot, whenever you've lost yours.", 15, DIM_COLOR)
	what.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	words.add_child(what)
	_free.add_child(words)
	_kit = HBoxContainer.new()
	_kit.add_theme_constant_override("separation", 6)
	_free.add_child(_kit)


func _build_buying(parent: Control) -> void:
	_buying = VBoxContainer.new()
	_buying.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_buying.add_theme_constant_override("separation", 10)
	parent.add_child(_buying)
	_wares = HBoxContainer.new()
	_wares.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_wares.add_theme_constant_override("separation", 14)
	_buying.add_child(_wares)
	_runes = HBoxContainer.new()
	_runes.add_theme_constant_override("separation", 14)
	_buying.add_child(_runes)

func _build_selling(parent: Control) -> void:
	_selling = HBoxContainer.new()
	_selling.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_selling.add_theme_constant_override("separation", 20)
	parent.add_child(_selling)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 10)
	_selling.add_child(left)
	_quick = HBoxContainer.new()
	_quick.add_theme_constant_override("separation", 4)
	left.add_child(_quick)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left.add_child(scroll)
	_counter = GridContainer.new()
	_counter.columns = COUNTER_COLUMNS
	_counter.add_theme_constant_override("h_separation", 4)
	_counter.add_theme_constant_override("v_separation", 4)
	scroll.add_child(_counter)
	_nothing = UiKit.wrapped("Nothing in your stash is worth gold. Escape with loot and bring it here.", 18, DIM_COLOR)
	left.add_child(_nothing)
	var side := PanelContainer.new()
	side.add_theme_stylebox_override("panel", UiTheme.shade(PADDING))
	side.custom_minimum_size.x = DETAILS_WIDTH
	_selling.add_child(side)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	side.add_child(column)
	var told := ScrollContainer.new()
	told.size_flags_vertical = Control.SIZE_EXPAND_FILL
	told.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(told)
	_details = VBoxContainer.new()
	_details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_details.add_theme_constant_override("separation", 12)
	told.add_child(_details)
	_sum = UiKit.label("", 17, UiTheme.TEXT_DIM)
	_sum.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_sum)
	_sell = UiKit.button("", UiTheme.Kind.PRIMARY, 20)
	_sell.custom_minimum_size.y = 52
	_sell.pressed.connect(_on_sell_pressed)
	column.add_child(_sell)


func show_half(selling: bool) -> void:
	_is_selling = selling
	_pile.clear()
	_shown = null
	refresh()


func refresh() -> void:
	_halves["Buy"].set_pressed_no_signal(not _is_selling)
	_halves["Sell"].set_pressed_no_signal(_is_selling)
	_buying.visible = not _is_selling
	_free.visible = not _is_selling
	_selling.visible = _is_selling
	if _is_selling:
		_lay_out_counter()
		return
	UiKit.clear(_wares)
	var things := Profile.shop_stock.filter(func(item: Item) -> bool: return not item.is_rune())
	var runes := Profile.shop_stock.filter(func(item: Item) -> bool: return item.is_rune())
	if Profile.shop_stock.is_empty():
		_wares.add_child(UiKit.label("Sold out for today. New wares arrive after a run.", 18, DIM_COLOR))
	for item: Item in things:
		_wares.add_child(_ware(item))
	UiKit.clear(_runes)
	_runes.visible = not runes.is_empty()
	for rune: Item in runes:
		_runes.add_child(_rune_ware(rune))
	UiKit.clear(_kit)
	for slot in Item.SLOTS:
		_kit.add_child(_kit_piece(slot))


# --- Buying ------------------------------------------------------------------------------

## A thing for sale: its card with its price under it.
func _ware(item: Item) -> Control:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiTheme.shade(PADDING))
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	panel.add_child(column)
	var card := UiKit.ware_card(item, WARE_ICON, WARE_WIDTH)
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(card)
	column.add_child(_buy_button(item))
	return panel


## A rune for sale: what it does in a weapon and in clothes, and its price beside it.
func _rune_ware(rune: Item) -> Control:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiTheme.shade(12.0))
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	panel.add_child(row)
	var frame := UiKit.item_slot(rune, RUNE_ICON)
	frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(frame)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	words.add_theme_constant_override("separation", -1)
	words.add_child(UiKit.title("%s %s" % [rune.rarity_name(), rune.title], 18, rune.color()))
	words.add_child(UiKit.as_wide(UiKit.wrapped("Weapon: %s." % UiKit.lower_first(Rune.weapon_text(rune)), 15, UiTheme.TEXT), RUNE_WIDTH))
	words.add_child(UiKit.as_wide(UiKit.wrapped("Clothes: %s." % UiKit.lower_first(Rune.worn_text(rune)), 15, UiTheme.TEXT_DIM), RUNE_WIDTH))
	row.add_child(words)
	var buy := _buy_button(rune)
	buy.custom_minimum_size.x = 150.0
	buy.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(buy)
	return panel


func _buy_button(item: Item) -> Button:
	var price := Profile.shop_price(item)
	var missing := price - Profile.gold
	var buy := UiKit.button("Buy for %d gold" % price, UiTheme.Kind.SECONDARY, 18)
	buy.disabled = missing > 0
	buy.tooltip_text = "You need %d more gold" % missing if missing > 0 else ""
	buy.pressed.connect(Profile.buy.bind(item))
	buy.pressed.connect(func() -> void: Audio.play("gold"))
	return buy


## A piece of the free kit. While he has it, it's dim; once it's lost it glows, and a click takes a new one.
func _kit_piece(slot: String) -> Control:
	var item := ItemGenerator.free_basic(slot)
	var is_there := Profile.has_free_basic(slot)
	var piece := UiKit.button("", UiTheme.Kind.QUIET)
	piece.name = "Kit_" + slot
	piece.custom_minimum_size = Vector2.ONE * KIT_SIZE
	piece.disabled = is_there
	piece.tooltip_text = "%s\n%s\n%s" % [item.title, "\n".join(item.affixes.map(func(affix: Dictionary) -> String: return Stats.describe(affix["stat"], affix["value"]))),
			"You have it" if is_there else "Take it for free"]
	var frame := UiKit.item_slot(item, KIT_SIZE)
	if is_there:
		frame.modulate = Color(1.0, 1.0, 1.0, 0.4)
	else:
		frame.add_theme_stylebox_override("panel", UiTheme.slot(UiTheme.EMBER, true))
		var tag := UiKit.label("free", 14, UiTheme.EMBER_BRIGHT, true)
		UiKit.place(tag, Vector4(1, 1, 1, 1), Vector4(-32, -23, -6, -3))
		piece.add_child(tag)
		piece.pressed.connect(func() -> void:
			Audio.play("equip")
			Profile.take_free_basic(slot))
	piece.add_child(frame)
	piece.move_child(frame, 0)
	return piece


# --- Selling -----------------------------------------------------------------------------

## Everything in the stash that's worth gold, the rarest last: the first ones are the likeliest to go.
func _for_sale() -> Array[Item]:
	var things := Profile.stash.filter(func(item: Item) -> bool: return not item.free)
	things.sort_custom(func(a: Item, b: Item) -> bool:
		if a.is_rune() != b.is_rune():
			return b.is_rune()
		return a.rarity < b.rarity if a.rarity != b.rarity else a.slot < b.slot)
	return things


func _lay_out_counter() -> void:
	var things := _for_sale()
	_pile = _pile.filter(func(item: Item) -> bool: return item in things)
	if _shown not in things:
		_shown = null
	UiKit.clear(_counter)
	_tiles.clear()
	for item in things:
		_tiles[item] = _tile(item)
		_counter.add_child(_tiles[item])
	_nothing.visible = things.is_empty()
	UiKit.clear(_quick)
	_quick.add_child(UiKit.aside("Click what you want to sell."))
	for rarity in [Item.Rarity.COMMON, Item.Rarity.MAGIC]:
		var alike := things.filter(func(item: Item) -> bool: return item.rarity == rarity and not item.is_rune())
		if alike.is_empty():
			continue
		var add := UiKit.button("Add all %s gear" % Item.RARITY_NAMES[rarity], UiTheme.Kind.QUIET, 16)
		add.name = "All_%s" % Item.RARITY_NAMES[rarity]
		add.pressed.connect(func() -> void:
			for item: Item in alike:
				if item not in _pile:
					_pile.append(item)
			_show_pile())
		_quick.add_child(add)
	_show_pile()
	_show_details()


func _tile(item: Item) -> Button:
	var button := UiKit.button("", UiTheme.Kind.QUIET)
	button.custom_minimum_size = Vector2(TILE_SIZE, TILE_SIZE + 20.0)
	button.pressed.connect(_toggle.bind(item))
	button.mouse_entered.connect(func() -> void:
		_shown = item
		_show_details())
	var frame := UiKit.item_slot(item, TILE_SIZE - 8.0)
	UiKit.place(frame, Vector4(0, 0, 1, 0), Vector4(4, 4, -4, TILE_SIZE - 4.0))
	button.add_child(frame)
	var price := UiKit.label(str(Profile.sell_price(item)), 15, UiTheme.GOLD_COIN)
	price.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiKit.place(price, Vector4(0, 1, 1, 1), Vector4(0, -22, 0, 0))
	button.add_child(price)
	var tick := TextureRect.new()
	tick.texture = KitFrame.texture("check_on")
	tick.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tick.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tick.visible = false
	UiKit.place(tick, Vector4(1, 0, 1, 0), Vector4(-30, 4, -4, 30))
	button.add_child(tick)
	return button


func _toggle(item: Item) -> void:
	if item in _pile:
		_pile.erase(item)
	else:
		_pile.append(item)
	_show_pile()


## What's on the pile glows and is ticked, and the button says what it brings.
func _show_pile() -> void:
	var worth := 0
	for item in _tiles:
		var on := item in _pile
		(_tiles[item].get_child(0) as PanelContainer).add_theme_stylebox_override("panel", UiTheme.slot(UiTheme.EMBER if on else item.color(), on))
		(_tiles[item].get_child(2) as Control).visible = on
		if on:
			worth += Profile.sell_price(item)
	_sum.text = "%s on the pile" % UiKit.count_text(_pile.size(), "thing", "things") if not _pile.is_empty() else "Nothing on the pile yet"
	_sell.text = "Sell for %d gold" % worth
	_sell.disabled = _pile.is_empty()


## The thing under the mouse, and how it compares with what's worn.
func _show_details() -> void:
	UiKit.clear(_details)
	if _shown == null:
		return
	var wide := DETAILS_WIDTH - PADDING * 2.0
	var worn: Item = Profile.equipped.get(_shown.slot)
	_details.add_child(UiKit.item_card(_shown, 72.0, wide, worn))
	if worn:
		_details.add_child(HSeparator.new())
		_details.add_child(UiKit.comparison(_shown, worn))


func _on_sell_pressed() -> void:
	var precious := _pile.filter(func(item: Item) -> bool: return item.rarity >= ASKS_FROM)
	if precious.is_empty():
		_sell_pile()
		return
	var names := ", ".join(precious.slice(0, 4).map(func(item: Item) -> String: return item.title))
	UiKit.confirm(get_tree().root, "Sell %s?" % UiKit.count_text(_pile.size(), "thing", "things"),
			"Among them: %s%s. What's sold is gone for good." % [names, " and more" if precious.size() > 4 else ""], "Sell", _sell_pile)


func _sell_pile() -> void:
	var pile := _pile.duplicate()
	_pile.clear()
	Profile.sell_all(pile)
	Audio.play("gold")
