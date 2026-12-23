class_name HudBar
extends Control
## The HUD's bottom bar: one piece of blackened iron (art/blender/hud_bar.py) gripping the health orb on
## its left and the armor orb on its right, the powers in its middle and two smaller slots on either side of
## them. Where the orbs and the slots go is read from the kit's manifest, written with the picture, so the two
## can't drift apart and both halves mirror each other.

## The bar for the four powers of a run, and the one with every power in a row (dev mode, temporary).
const RUN := "hud_bar"
const DEV := "hud_bar_dev"
## Small slots on each side of the powers.
const SIDE_SLOTS := 2
## Health: blood red; armor: steel blue.
const HEALTH_LIQUID := Color(0.66, 0.05, 0.035)
const HEALTH_DEEP := Color(0.14, 0.0, 0.0)
const ARMOR_LIQUID := Color(0.16, 0.36, 0.78)
const ARMOR_DEEP := Color(0.0, 0.02, 0.09)

var health: Orb
var armor: Orb

var _slots: Array[Rect2] = []


## piece: RUN or DEV.
func _init(piece := RUN) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var info := KitFrame.piece_info(piece)
	var shown := KitFrame.draw_scale()
	custom_minimum_size = _vector(info["size"]) * shown
	size = custom_minimum_size
	# The liquid lies under the iron, seen through the holes in it.
	var hole := float(info["hole"]) * shown
	health = Orb.new(hole, "Health", HEALTH_LIQUID, HEALTH_DEEP, 0.0)
	armor = Orb.new(hole, "Armor", ARMOR_LIQUID, ARMOR_DEEP, 0.37)
	var orbs := [health, armor]
	for i in 2:
		var orb: Orb = orbs[i]
		orb.position = _vector(info["orbs"][i]) * shown - orb.size * 0.5
		add_child(orb)
	var iron := TextureRect.new()
	iron.texture = load(KitFrame.KIT + piece + ".png") as Texture2D
	iron.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	iron.stretch_mode = TextureRect.STRETCH_SCALE
	iron.size = size
	iron.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(iron)
	for slot: Array in info["slots"]:
		var side := float(slot[2]) * shown
		_slots.append(Rect2(Vector2(slot[0], slot[1]) * shown - Vector2.ONE * side * 0.5, Vector2.ONE * side))


## How many powers the bar has slots for.
func power_count() -> int:
	return _slots.size() - 2 * SIDE_SLOTS


## Slots from left to right: the small ones left of the powers come first, then the powers, then the small ones
## right of them.
func slot_count() -> int:
	return _slots.size()


## Where a slot is in the bar, px.
func slot_rect(index: int) -> Rect2:
	return _slots[index]


## How wide (and high) a slot is, px.
func slot_size(index: int) -> float:
	return _slots[index].size.x


## Sets a slot's contents in its place in the iron.
func put(index: int, slot: Control) -> void:
	add_child(slot)
	slot.position = _slots[index].position
	slot.size = _slots[index].size


static func _vector(pair: Array) -> Vector2:
	return Vector2(pair[0], pair[1])
