class_name HudBar
extends Control
## The HUD's bar, in two pieces (art/blender/hud_bar.py) that stand in the lower corners of the screen and leave its
## middle to the fight, each coming down toward it in steps. Left: the glass of health, the roll, the dash, the potions and
## the bag. Right: the powers, the weapon's special move and the glass of armor. The key of each slot is written under it.
## Where everything goes is read from the kit's manifest, written with the pictures, so the two can't drift apart.

const LEFT := "hud_left"
const RIGHT := "hud_right"
## The right piece with a slot for every power (dev mode, temporary).
const RIGHT_DEV := "hud_right_dev"
## The slots, from left to right; the powers follow, and the special move comes last.
enum { ROLL, DASH, POTION, BAG, FIRST_POWER }
## Blood and steel: the liquid's color, its lightest and its darkest.
const HEALTH: Array[Color] = [Color(0.50, 0.026, 0.022), Color(0.93, 0.25, 0.13), Color(0.085, 0.0, 0.004)]
const ARMOR: Array[Color] = [Color(0.115, 0.215, 0.42), Color(0.50, 0.66, 0.90), Color(0.008, 0.018, 0.06)]
## What a key's picture is called (ui/icons/), for one that would be too long to write.
const KEY_GLYPHS := {"Right click": "mouse-right"}

var health: Orb
var armor: Orb

var _slots: Array[Rect2] = []
## The piece each slot is in, and the line its key is written on: how far down it begins and ends (px).
var _homes: Array[Control] = []
var _bands: Array[Vector2] = []
var _keys: Dictionary[int, Control] = {}


## every_power: a slot for each power there is (dev mode, temporary).
func _init(every_power := false) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	health = _build(LEFT, "Health", HEALTH, 0.0)
	armor = _build(RIGHT_DEV if every_power else RIGHT, "Armor", ARMOR, 0.37)


## One piece in its corner: the liquid lies under the picture, seen through the hole in it.
func _build(piece: String, title: String, colors: Array[Color], seed: float) -> Orb:
	var info := KitFrame.piece_info(piece)
	var shown := KitFrame.draw_scale()
	var home := Control.new()
	home.mouse_filter = Control.MOUSE_FILTER_IGNORE
	home.size = _vector(info["size"]) * shown
	var side := 0.0 if piece == LEFT else 1.0
	UiKit.place(home, Vector4(side, 1, side, 1), Vector4(-side * home.size.x, -home.size.y, (1.0 - side) * home.size.x, 0.0))
	add_child(home)
	var orb := Orb.new(float(info["hole"]) * shown, title, colors, seed)
	orb.position = _vector(info["orb"]) * shown - orb.size * 0.5
	home.add_child(orb)
	var picture := TextureRect.new()
	picture.texture = KitFrame.texture(piece)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_SCALE
	picture.size = _vector(info["size"]) * shown
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	home.add_child(picture)
	orb.write_on(home)
	for slot: Array in info["slots"]:
		var big := float(slot[2]) * shown
		_slots.append(Rect2(Vector2(slot[0], slot[1]) * shown - Vector2.ONE * big * 0.5, Vector2.ONE * big))
		_homes.append(home)
		_bands.append(_vector(info["keys"]) * shown)
	return orb


## How many powers the bar has slots for.
func power_count() -> int:
	return _slots.size() - FIRST_POWER - 1


func special_slot() -> int:
	return _slots.size() - 1


## The slot of a power (0 is the first).
func power_slot(power: int) -> int:
	return FIRST_POWER + power


## How wide (and high) a slot is, px.
func slot_size(index: int) -> float:
	return _slots[index].size.x


## Where a slot is on the screen.
func slot_rect(index: int) -> Rect2:
	return Rect2(_homes[index].global_position + _slots[index].position, _slots[index].size)


## Sets a slot's contents in its place, with its key under it.
func put(index: int, slot: Control, key: String) -> void:
	_homes[index].add_child(slot)
	slot.position = _slots[index].position
	slot.size = _slots[index].size
	if _keys.has(index):
		_keys[index].queue_free()
	var band := _bands[index]
	var high := band.y - band.x
	var written: Control
	if KEY_GLYPHS.has(key):
		written = UiKit.icon(UiKit.icon_texture(KEY_GLYPHS[key]), high - 3.0, UiTheme.TITLE)
	else:
		var label := UiKit.label(key, 13, UiTheme.TITLE)
		label.add_theme_font_override("font", UiTheme.bold_font())
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		written = label
	_homes[index].add_child(written)
	written.position = Vector2(_slots[index].position.x - 8.0, band.x)
	written.size = Vector2(_slots[index].size.x + 16.0, high)
	_keys[index] = written


static func _vector(pair: Array) -> Vector2:
	return Vector2(pair[0], pair[1])
