class_name UiKit
extends RefCounted
## Small helpers for building the UI from code: text, buttons, panels, pictures and icons, bars and layout. The look
## itself (colors, fonts, styles) lives in UiTheme.

## How high a weapon's portrait is for its width.
const PORTRAIT_SHAPE := 208.0 / 640.0
const ICON_PATH := "res://ui/icons/%s.svg"
## The pictures of the powers, the special moves, the boons, the potions and the bag (art/blender/power_icons.py).
const PICTURE_PATH := "res://ui/powers/%s.png"
## What's left of armor's durability, as a bar.
const ARMOR_FILL := Color(0.32, 0.47, 0.76)
const SOCKET_SIZE := 28.0
const BROKEN_FILL := Color(0.36, 0.36, 0.38)


## Body text. outline: a dark outline for text drawn straight over the game world (the HUD).
static func label(text: String, font_size: int, color := UiTheme.TEXT, outline := false) -> Label:
	var node := Label.new()
	node.text = text
	node.add_theme_font_size_override("font_size", roundi(font_size * UiTheme.BODY_SCALE))
	node.add_theme_color_override("font_color", color)
	if outline:
		node.add_theme_constant_override("outline_size", maxi(3, int(font_size / 5.0)))
	return node


## Text in Texturina, for titles, names and numbers that matter.
static func title(text: String, font_size: int, color := UiTheme.TITLE, outline := false, weight := 600) -> Label:
	var node := label(text, font_size, color, outline)
	node.add_theme_font_override("font", UiTheme.title_font(weight, font_size >= UiTheme.LARGE_TITLE))
	node.add_theme_font_size_override("font_size", font_size)
	# (Its lines stand far apart by themselves.)
	node.add_theme_constant_override("line_spacing", roundi(font_size * -0.42))
	return node


## Body text in the medium weight (values, item names).
static func bold(text: String, font_size: int, color := UiTheme.TEXT) -> Label:
	var node := label(text, font_size, color)
	node.add_theme_font_override("font", UiTheme.bold_font())
	return node


## Body text that wraps at the width of its container.
static func wrapped(text: String, font_size: int, color := UiTheme.TEXT, outline := false) -> Label:
	var node := label(text, font_size, color, outline)
	node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return node


## Tells a text that wraps how wide it is (px) before it's laid out: until it knows, it takes itself for a column of
## single letters, and what holds it grows as tall as that.
static func as_wide(text: Label, width: float) -> Label:
	text.custom_minimum_size.x = width
	text.size.x = width
	return text


## A section's title.
static func heading(text: String, font_size := 21) -> Label:
	return title(text, font_size, UiTheme.TITLE, false, 560)


## A few dim words beside a heading, on its line.
static func aside(text: String, font_size := 16) -> Label:
	var node := label(text, font_size, UiTheme.TEXT_MUTED)
	var lowered := StyleBoxEmpty.new()
	lowered.content_margin_top = 7.0
	node.add_theme_stylebox_override("normal", lowered)
	node.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return node


## A button with click and hover sounds. It never takes focus, so the keyboard can't press it by accident. kind:
## UiTheme.Kind; accent: the color of the light on it.
static func button(text: String, kind := UiTheme.Kind.SECONDARY, font_size := 17, accent := UiTheme.EMBER) -> Button:
	var node := Button.new()
	node.text = text
	node.focus_mode = Control.FOCUS_NONE
	node.pressed.connect(Audio.play.bind("ui_click"))
	node.mouse_entered.connect(func() -> void:
		if not node.disabled:
			Audio.play("ui_hover"))
	node.add_theme_font_size_override("font_size", font_size)
	var styles := UiTheme.button_styles(kind, accent)
	for state: String in styles:
		node.add_theme_stylebox_override(state, styles[state])
	match kind:
		UiTheme.Kind.PRIMARY:
			# The text keeps to the glass between the two knots.
			for state: String in styles:
				var style: StyleBox = styles[state]
				style.content_margin_left = maxf(style.content_margin_left, font_size * 1.6 + 20.0)
				style.content_margin_right = style.content_margin_left
			node.add_theme_color_override("font_color", UiTheme.TITLE)
			node.add_theme_color_override("font_hover_color", Color(1.0, 0.96, 0.88))
		UiTheme.Kind.DANGER:
			node.add_theme_color_override("font_color", UiTheme.DANGER)
			node.add_theme_color_override("font_hover_color", UiTheme.DANGER.lightened(0.3))
			node.add_theme_color_override("font_pressed_color", UiTheme.DANGER.lightened(0.3))
	return node


static func icon_texture(icon_name: String) -> Texture2D:
	return load(ICON_PATH % icon_name)


## A picture by its name (a skill's id, a boon's, "dodge", "potion", "bag").
static func picture(name: String) -> Texture2D:
	return load(PICTURE_PATH % name)


## An icon tinted with color, size × size pixels.
static func icon(texture: Texture2D, size: float, color := Color.WHITE) -> TextureRect:
	var node := TextureRect.new()
	node.texture = texture
	node.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	node.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	node.custom_minimum_size = Vector2(size, size)
	node.self_modulate = color
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	return node


## A small iron frame for gear, with paint in the color light behind what's in it, brighter when lit (chosen, rare).
static func slot_frame(size: float, light := Color.TRANSPARENT, lit := false) -> PanelContainer:
	var frame := PanelContainer.new()
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_theme_stylebox_override("panel", UiTheme.slot(light, lit))
	frame.custom_minimum_size = Vector2(size, size)
	return frame


## An empty gear slot: the ghost of what goes there.
static func empty_slot(slot: String, size: float, lit := false) -> PanelContainer:
	var frame := slot_frame(size, UiTheme.EMBER if lit else Color.TRANSPARENT, lit)
	frame.add_child(centered(ghost(slot, size * 0.8)))
	return frame


## What goes into a gear slot, faint and grey.
static func ghost(slot: String, size: float) -> TextureRect:
	var picture := icon(Item.slot_icon(slot), size, Color(1.0, 1.0, 1.0, 0.42))
	picture.material = ShaderMaterial.new()
	(picture.material as ShaderMaterial).shader = PictureSlot.UNLEARNED
	return picture


## A small plate with a sign raised on it (sign_<name> in ui/kit/): fire creeps into it under the mouse, and fills it while
## it's pressed.
static func sign_button(name: String) -> Button:
	var node := button("", UiTheme.Kind.QUIET)
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		node.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	var piece := "sign_" + name
	var info := KitFrame.piece_info(piece)
	var room := float(info["room"]) * KitFrame.draw_scale()
	node.custom_minimum_size = Vector2(info["size"][0], info["size"][1]) * KitFrame.draw_scale() - Vector2.ONE * room * 2.0
	node.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	node.draw.connect(func() -> void:
		var place := Rect2(Vector2.ZERO, node.size).grow(room)
		node.draw_texture_rect(KitFrame.texture(piece), place, false)
		var heat := 1.0 if node.button_pressed else (0.45 if node.is_hovered() else 0.0)
		if heat > 0.0:
			node.draw_texture_rect(KitFrame.texture(piece + "_hot"), place, false, Color(1.0, 1.0, 1.0, heat)))
	return node


## A picture in a small iron frame (PictureSlot), lit in color. learned: false shows it in grey.
static func picture_slot(texture: Texture2D, size: float, color := Color.TRANSPARENT, learned := true) -> PictureSlot:
	var slot := PictureSlot.new(texture, size)
	slot.set_learned(learned)
	if color.a > 0.0:
		slot.light(color, 0.34)
	return slot


## An item's icon in a small iron frame, on paint in its rarity color (brighter when lit).
static func item_slot(item: Item, size: float, lit := false) -> PanelContainer:
	var frame := slot_frame(size, item.color(), lit)
	frame.add_child(centered(icon(item.icon(), size * 0.88)))
	return frame


## Keeps a control at its own size in the middle of a container that would stretch it.
static func centered(node: Control) -> CenterContainer:
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(node)
	return center


## A slot worn gear lies in (place shows it), as the inventory and the camp's Gear tab lay them out round the hero:
## under it what's left of the item's durability if it's armor, and the slot's name.
static func worn_slot(place: Control, slot: String, item: Item, width: float) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	box.add_child(place)
	if item and item.is_armor():
		var left := bar(ARMOR_FILL if not item.is_broken() else BROKEN_FILL)
		left.custom_minimum_size = Vector2(width, 7)
		left.value = item.durability / maxf(item.max_durability, 1.0)
		box.add_child(left)
	var name := label(Item.SLOT_NAMES[slot], 13, UiTheme.TEXT_MUTED)
	name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name.custom_minimum_size.x = width
	box.add_child(name)
	return box


## A panel: in the big frame with the ribbons, or in a card's. light: see UiTheme.plate().
static func plate(padding := 16.0, big := true, light := Color.TRANSPARENT) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiTheme.plate(light, big, padding))
	return panel


## Writes a panel's name on a plate in the top of its frame, and makes room for it.
static func name_panel(panel: PanelContainer, title: String) -> void:
	var style := panel.get_theme_stylebox("panel") as KitFrame
	style.title = title
	style.content_margin_top += KitFrame.TITLE_HIGH * 0.5


## A row of lights showing a rank: as many in color as it has, the rest dark. next: the one it would get now.
static func pips(filled: int, total: int, color: Color, size := Vector2(14, 5), next := -1) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 3)
	for i in total:
		var pip := Panel.new()
		pip.custom_minimum_size = size
		pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if i < filled or i == next:
			pip.add_theme_stylebox_override("panel", UiTheme.bar_fill(color if i < filled else Color(color, 0.42)))
		else:
			var hollow := StyleBoxFlat.new()
			hollow.bg_color = Color(0.0, 0.0, 0.0, 0.55)
			hollow.border_color = Color(UiTheme.IRON, 0.55)
			hollow.border_width_bottom = 1
			pip.add_theme_stylebox_override("panel", hollow)
		row.add_child(pip)
	return row


## A number or a word in color beside what it's about.
static func badge(text: String, color: Color) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bare := StyleBoxEmpty.new()
	bare.content_margin_left = 8.0
	bare.content_margin_right = 8.0
	panel.add_theme_stylebox_override("panel", bare)
	panel.add_child(bold(text, 17, color.lightened(0.2)))
	return panel


## A bar for values from 0 to 1, with no percentage text: a dark groove filled with color, in a thin iron frame.
static func bar(fill: Color) -> ProgressBar:
	var node := ProgressBar.new()
	node.show_percentage = false
	node.max_value = 1.0
	node.step = 0.0
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var groove := StyleBoxFlat.new()
	groove.bg_color = Color(0.022, 0.02, 0.02, 0.92)
	node.add_theme_stylebox_override("fill", UiTheme.bar_fill(fill))
	node.add_theme_stylebox_override("background", groove)
	var rim := Panel.new()
	rim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rim_style := KitFrame.new()
	rim_style.piece = "bar_frame"
	rim_style.backing = false
	rim_style.vignette = 0.0
	rim.add_theme_stylebox_override("panel", rim_style)
	place(rim, Vector4(0, 0, 1, 1), Vector4(-1, -1, 1, 1))
	node.add_child(rim)
	return node


## An item's card, so wide (px): its icon beside its name and kind, and what it gives below them. A weapon lies along the
## top at full length instead, with what it does and the special move it brings. worn: the one in its slot that a
## comparison() under the card holds it against, and so lists its bonuses.
static func item_card(item: Item, icon_size: float, width: float, worn: Item = null, on_socket := Callable()) -> VBoxContainer:
	var card := VBoxContainer.new()
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_theme_constant_override("separation", 10)
	if item.is_weapon():
		_weapon_card(card, item, width, worn, on_socket)
		return card
	var names := _card_header(card, item, icon_size, width)
	if item.is_rune():
		names.add_child(label("%s rune" % item.rarity_name(), 15, UiTheme.TEXT_MUTED))
		for line: Array in [["In a weapon", Rune.weapon_text(item) + ". It counts as one more %s power." % SkillTree.bough_title(item.base)],
				["In what you wear", Rune.worn_text(item)]]:
			card.add_child(label(line[0], 15, UiTheme.TEXT_MUTED))
			card.add_child(as_wide(wrapped(line[1], 17, UiTheme.TEXT), width))
		return card
	names.add_child(as_wide(wrapped(_kind_line(item), 15, UiTheme.TEXT_MUTED), width - icon_size - 14.0))

	var lines := _bonuses(item, worn)
	card.add_child(lines)
	if item.is_armor():
		var durability := "Durability %d of %d" % [ceili(item.durability), roundi(item.max_durability)]
		lines.add_child(label(durability + (", broken" if item.is_broken() else ""), 16, UiTheme.ARMOR))
	_add_sockets(card, item, width, on_socket)
	return card


## The card of a thing for sale, among others: a weapon's is shorter there, with its icon like the rest, and holds it against
## the worn one at once.
static func ware_card(item: Item, icon_size: float, width: float) -> VBoxContainer:
	if not item.is_weapon():
		return item_card(item, icon_size, width)
	var card := VBoxContainer.new()
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_theme_constant_override("separation", 7)
	var names := _card_header(card, item, icon_size, width)
	names.add_child(as_wide(wrapped(_kind_line(item), 15, UiTheme.TEXT_MUTED), width - icon_size - 14.0))
	card.add_child(_weapon_figures(item, Profile.equipped.get("weapon")))
	card.add_child(_weapon_trait(item, width))
	if not item.affixes.is_empty():
		var bonuses := GridContainer.new()
		bonuses.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bonuses.columns = 2
		bonuses.add_theme_constant_override("h_separation", 14)
		bonuses.add_theme_constant_override("v_separation", 0)
		for affix in item.affixes:
			bonuses.add_child(stat_line(affix["stat"], affix["value"], UiTheme.TEXT, 16))
		card.add_child(bonuses)
	var sockets := HBoxContainer.new()
	sockets.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sockets.add_theme_constant_override("separation", 14)
	for i in item.sockets():
		sockets.add_child(socket_line(item, i, (width - 14.0) / 2.0))
	if item.sockets() > 0:
		card.add_child(sockets)
	return card


## The top of a card: the item's icon and its name; what stands under the name goes into the box this gives back.
static func _card_header(card: VBoxContainer, item: Item, icon_size: float, width: float) -> VBoxContainer:
	var header := HBoxContainer.new()
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_theme_constant_override("separation", 14)
	card.add_child(header)
	var frame := item_slot(item, icon_size, item.rarity >= Item.Rarity.RARE)
	frame.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	header.add_child(frame)
	var names := VBoxContainer.new()
	names.mouse_filter = Control.MOUSE_FILTER_IGNORE
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	names.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	names.add_theme_constant_override("separation", 0)
	header.add_child(names)
	var beside := width - icon_size - 14.0
	var name := title(item.title, 20, item.color())
	name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	names.add_child(as_wide(name, beside))
	return names


## "Rare pair of axes", "Common boots, free kit".
static func _kind_line(item: Item) -> String:
	return "%s %s" % [item.rarity_name(), item.kind_name()] + (", free kit" if item.free else "")


## An item's bonuses, unless a comparison with worn lists them.
static func _bonuses(item: Item, worn: Item) -> VBoxContainer:
	var lines := VBoxContainer.new()
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.add_theme_constant_override("separation", 1)
	if worn == null:
		for affix in item.affixes:
			lines.add_child(stat_line(affix["stat"], affix["value"], UiTheme.TEXT, 17))
	return lines


static func _add_sockets(card: VBoxContainer, item: Item, width: float, on_socket: Callable) -> void:
	if item.sockets() == 0:
		return
	var sockets := VBoxContainer.new()
	sockets.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sockets.add_theme_constant_override("separation", 4)
	card.add_child(sockets)
	for i in item.sockets():
		sockets.add_child(_socket_button(item, i, width, on_socket) if on_socket.is_valid() else socket_line(item, i, width))


static func _weapon_card(card: VBoxContainer, item: Item, width: float, worn: Item, on_socket: Callable) -> void:
	var frame := slot_frame(0.0, item.color(), item.rarity >= Item.Rarity.RARE)
	var picture := icon(item.portrait(), 0.0)
	picture.custom_minimum_size = Vector2(width - 12.0, roundf((width - 12.0) * PORTRAIT_SHAPE))
	frame.custom_minimum_size = Vector2(width, 0.0)
	frame.add_child(centered(picture))
	card.add_child(frame)

	var names := VBoxContainer.new()
	names.mouse_filter = Control.MOUSE_FILTER_IGNORE
	names.add_theme_constant_override("separation", 0)
	var name := title(item.title, 20, item.color())
	name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	names.add_child(as_wide(name, width))
	names.add_child(as_wide(wrapped(_kind_line(item), 15, UiTheme.TEXT_MUTED), width))
	card.add_child(names)

	card.add_child(_weapon_figures(item, worn))
	card.add_child(_weapon_trait(item, width))
	if worn == null and not item.affixes.is_empty():
		card.add_child(_bonuses(item, worn))
	_add_sockets(card, item, width, on_socket)

	var family := item.family()
	var special := HBoxContainer.new()
	special.mouse_filter = Control.MOUSE_FILTER_IGNORE
	special.add_theme_constant_override("separation", 10)
	special.add_child(picture_slot(SpecialLibrary.picture(family), 44.0))
	var words := VBoxContainer.new()
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	words.add_theme_constant_override("separation", -2)
	words.add_child(title(SpecialLibrary.title(family), 17, SpecialLibrary.color(family)))
	words.add_child(label(key_name(Player.SPECIAL_ACTION), 14, UiTheme.TEXT_MUTED))
	special.add_child(words)
	card.add_child(special)
	if on_socket.is_valid():
		card.add_child(as_wide(wrapped(SpecialLibrary.text(family), 15, UiTheme.TEXT_MUTED), width))


## What only this kind of weapon does.
static func _weapon_trait(item: Item, width: float) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", -1)
	box.add_child(title(WeaponLibrary.trait_title(item.base), 17, UiTheme.EMBER_BRIGHT))
	box.add_child(as_wide(wrapped(WeaponLibrary.trait_text(item.base), 16, UiTheme.TEXT), width))
	return box


## What a weapon does in the hero's hand: its damage a second, and under it what makes it up, each with how much more or
## less that is than with the worn one.
static func _weapon_figures(item: Item, worn: Item) -> VBoxContainer:
	var now := WeaponLibrary.figures(item)
	var before := WeaponLibrary.figures(worn) if worn else now
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 0)
	var whole := HBoxContainer.new()
	whole.mouse_filter = Control.MOUSE_FILTER_IGNORE
	whole.add_theme_constant_override("separation", 7)
	whole.add_child(title(str(roundi(now["per_second"])), 30, UiTheme.TITLE))
	var unit := label("damage a second", 16, UiTheme.TEXT_DIM)
	unit.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	whole.add_child(unit)
	_add_change(whole, roundf(now["per_second"]) - roundf(before["per_second"]), 0, 17)
	box.add_child(whole)
	var parts := GridContainer.new()
	parts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parts.columns = 2
	parts.add_theme_constant_override("h_separation", 10)
	parts.add_theme_constant_override("v_separation", 0)
	box.add_child(parts)
	for figure: Array in [["Damage", "damage", 0, "%s"], ["Speed", "speed", 1, "%s/s"], ["Reach", "reach", 1, "%s m"], ["Sweep", "sweep", 0, "%s°"]]:
		var key: String = figure[1]
		var decimals: int = figure[2]
		var step := pow(10.0, -decimals)
		var part := HBoxContainer.new()
		part.mouse_filter = Control.MOUSE_FILTER_IGNORE
		part.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		part.add_theme_constant_override("separation", 5)
		part.add_child(label(figure[0], 15, UiTheme.TEXT_MUTED))
		part.add_child(bold(figure[3] % String.num(now[key], decimals), 15))
		_add_change(part, snappedf(now[key], step) - snappedf(before[key], step), decimals, 14)
		parts.add_child(part)
	return box


## "+3" in green or "−3" in red at the end of a line; nothing for no change.
static func _add_change(line: HBoxContainer, change: float, decimals: int, font_size: int) -> void:
	if absf(change) < 0.0001:
		return
	var text := bold("%s%s" % ["+" if change > 0.0 else "−", String.num(absf(change), decimals)], font_size, UiTheme.GOOD if change > 0.0 else UiTheme.DANGER)
	text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(text)


## A socket to click on: what's in it, or the offer to set a rune into it.
static func _socket_button(item: Item, socket: int, width: float, on_socket: Callable) -> Button:
	var line := socket_line(item, socket, width - 12.0)
	var rune := item.rune_in(socket)
	if rune == null:
		(line.get_child(1) as Label).text = "Set a rune"
		(line.get_child(1) as Label).add_theme_color_override("font_color", UiTheme.EMBER_BRIGHT)
	var socket_button := button("", UiTheme.Kind.QUIET)
	socket_button.name = "Socket_%d" % socket
	socket_button.custom_minimum_size = Vector2(width, maxf(line.get_combined_minimum_size().y, SOCKET_SIZE) + 8.0)
	socket_button.tooltip_text = "Change the rune" if rune else "Empty rune socket"
	socket_button.pressed.connect(on_socket.bind(socket))
	place(line, Vector4(0, 0, 1, 1), Vector4(6, 4, -6, -4))
	socket_button.add_child(line)
	return socket_button


## A socket of an item: the rune in it and what it does there, or that it's empty.
static func socket_line(item: Item, socket: int, width: float) -> HBoxContainer:
	var rune := item.rune_in(socket)
	var line := HBoxContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_constant_override("separation", 9)
	line.add_child(PictureSlot.new(rune.icon() if rune else null, SOCKET_SIZE))
	var text := "Empty rune socket"
	if rune:
		text = Rune.weapon_text(rune) if item.slot == "weapon" else Rune.worn_text(rune)
	var words := as_wide(wrapped(text, 15, Rune.color(rune.base).lerp(UiTheme.TEXT, 0.45) if rune else UiTheme.TEXT_MUTED), width - SOCKET_SIZE - 9.0)
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(words)
	return line


## How item compares with worn, the one in its slot: "Compared with <worn>" and every stat either
## has, with its value on item and the difference (green when it goes up, red when it goes down,
## "lost" for one only worn has).
static func comparison(item: Item, worn: Item, font_size := 16) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 2)
	var against := label("Compared with %s" % worn.title, font_size - 1, UiTheme.TEXT_MUTED)
	# (A long name ends in dots rather than widen what the box is in.)
	against.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	box.add_child(against)
	var gains := item.totals()
	var current := worn.totals()
	for stat: String in Stats.DEFS:
		if gains.has(stat) or current.has(stat):
			box.add_child(_compare_line(stat, gains.get(stat, 0.0), current.get(stat, 0.0), gains.has(stat), font_size))
	return box


static func _compare_line(stat: String, value: float, worn_value: float, on_item: bool, font_size: int) -> HBoxContainer:
	var line := HBoxContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var stats := stat_line(stat, value if on_item else worn_value, UiTheme.TEXT if on_item else UiTheme.TEXT_MUTED, font_size)
	stats.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(stats)
	var delta := value - worn_value
	var text := "same"
	var color := UiTheme.TEXT_MUTED
	if not on_item:
		text = "lost"
		color = UiTheme.DANGER
	elif absf(delta) > 0.0001:
		text = "%s%s" % ["+" if delta > 0.0 else "−", Stats.amount(stat, delta)]
		color = UiTheme.GOOD if delta > 0.0 else UiTheme.DANGER
	line.add_child(bold(text, font_size - 1, color))
	return line


## What a stat gives: "Damage +7%".
static func stat_line(stat: String, value: float, color := UiTheme.TEXT, font_size := 16) -> Label:
	return label(Stats.describe(stat, value), font_size, color)


## Asks before something that can't be undone: a dimmed overlay over parent with a plate, the
## question, what it costs and two buttons. on_confirm runs only if the player confirms.
static func confirm(parent: Node, question: String, details: String, confirm_text: String, on_confirm: Callable) -> Control:
	var overlay := Control.new()
	var buttons := _overlay(parent, overlay, question, details, UiTheme.DANGER)
	var keep := button("Cancel")
	keep.pressed.connect(overlay.queue_free)
	buttons.add_child(keep)
	var go := button(confirm_text, UiTheme.Kind.DANGER)
	go.pressed.connect(func() -> void:
		overlay.queue_free()
		on_confirm.call())
	buttons.add_child(go)
	return overlay


## Tells the player something that has to be read: the same plate with one button.
static func tell(parent: Node, news: String, details: String) -> Control:
	var overlay := Control.new()
	var close := button("Good", UiTheme.Kind.SECONDARY, 19)
	close.pressed.connect(overlay.queue_free)
	_overlay(parent, overlay, news, details, Color.TRANSPARENT).add_child(close)
	return overlay


## A dimmed overlay with a title and words on a plate; returns the row its buttons go in.
static func _overlay(parent: Node, overlay: Control, heading_text: String, details: String, light: Color) -> HBoxContainer:
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	fill(overlay)
	UiTheme.use_on(overlay)
	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.66)
	fill(dim)
	overlay.add_child(dim)
	var center := CenterContainer.new()
	fill(center)
	overlay.add_child(center)
	var panel := plate(30.0, true, light)
	panel.custom_minimum_size.x = 520
	center.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	panel.add_child(column)
	column.add_child(title(heading_text, 26))
	if details != "":
		column.add_child(as_wide(wrapped(details, 17, UiTheme.TEXT_DIM), 460.0))
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 22)
	buttons.alignment = BoxContainer.ALIGNMENT_END
	column.add_child(buttons)
	parent.add_child(overlay)
	return buttons


## Places a control in its parent with anchors. anchors: (left, top, right, bottom) 0..1, offsets: pixels.
static func place(control: Control, anchors: Vector4, offsets: Vector4) -> void:
	control.anchor_left = anchors.x
	control.anchor_top = anchors.y
	control.anchor_right = anchors.z
	control.anchor_bottom = anchors.w
	control.offset_left = offsets.x
	control.offset_top = offsets.y
	control.offset_right = offsets.z
	control.offset_bottom = offsets.w


## Fills its parent.
static func fill(control: Control) -> void:
	place(control, Vector4(0, 0, 1, 1), Vector4.ZERO)


## Name of the mouse button bound to an action, or else of its first key ("Right click", "Q", "Space").
static func key_name(action: String) -> String:
	var name_of_key := "?"
	for event in InputMap.action_get_events(action):
		var click := event as InputEventMouseButton
		if click:
			return "Right click" if click.button_index == MOUSE_BUTTON_RIGHT else "Left click"
		var key := event as InputEventKey
		if key and name_of_key == "?":
			var code := key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode
			name_of_key = "Esc" if code == KEY_ESCAPE else OS.get_keycode_string(code)
	return name_of_key


## A count with the right noun form: "1 item", "3 items".
static func count_text(count: int, singular: String, plural: String) -> String:
	return "%d %s" % [count, singular if count == 1 else plural]


## For a sentence that follows another word: "Armor +4" as "armor +4".
static func lower_first(text: String) -> String:
	return text.left(1).to_lower() + text.substr(1)


## Writes whole numbers without decimals, others with up to two decimal places (e.g. 0.75).
static func format_number(number: float) -> String:
	if is_equal_approx(number, roundf(number)):
		return str(int(roundf(number)))
	return str(snappedf(number, 0.01))


## Removes all children from a container right away and frees them.
static func clear(container: Node) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()


static func format_time(seconds: float) -> String:
	var total := int(seconds)
	return "%02d:%02d" % [floori(seconds / 60.0), total % 60]
