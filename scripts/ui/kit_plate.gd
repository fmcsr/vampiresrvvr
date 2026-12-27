class_name KitPlate
extends StyleBox
## A forged plate as a style, for buttons (art/blender/ui_kit.py photographs it into ui/kit/): its ends keep their shape
## at any height, its middle repeats. Under the mouse fire runs in the groove round it: the same plate, photographed hot,
## laid over the cold one.

## The kit's plate: button or button_main; "" for none.
var piece := "button"
var tint := Color.WHITE
## How much of the hot plate shows (0 to 1).
var heat := 0.0


func _draw(to_canvas_item: RID, rect: Rect2) -> void:
	if piece == "":
		return
	_plate(to_canvas_item, rect, piece, tint)
	if heat > 0.0:
		_plate(to_canvas_item, rect, piece + "_hot", Color(tint, tint.a * heat))


func _get_draw_rect(rect: Rect2) -> Rect2:
	return rect.grow(_room(rect)) if piece != "" else rect


## How far its shadow reaches out of rect (px).
func _room(rect: Rect2) -> float:
	var info := KitFrame.piece_info(piece)
	return float(info["room"]) * rect.size.y / (float(info["size"][1]) - 2.0 * float(info["room"]))


func _plate(item: RID, rect: Rect2, name: String, color: Color) -> void:
	var picture := KitFrame.texture(name)
	var size := picture.get_size()
	var dest := rect.grow(_room(rect))
	var scale := dest.size.y / size.y
	var margin := float(KitFrame.piece_info(piece)["margins"][0])
	# (A plate too short for its two ends pushes them together.)
	var end := minf(margin * scale, dest.size.x * 0.5)
	RenderingServer.canvas_item_add_texture_rect_region(item, Rect2(dest.position, Vector2(end, dest.size.y)),
			picture.get_rid(), Rect2(0.0, 0.0, margin, size.y), color)
	RenderingServer.canvas_item_add_texture_rect_region(item, Rect2(dest.end.x - end, dest.position.y, end, dest.size.y),
			picture.get_rid(), Rect2(size.x - margin, 0.0, margin, size.y), color)
	var long := dest.size.x - 2.0 * end
	if long < 0.5:
		return
	var middle := size.x - 2.0 * margin
	var count := maxi(1, roundi(long / (middle * scale)))
	var step := long / count
	for i in count:
		RenderingServer.canvas_item_add_texture_rect_region(item, Rect2(dest.position.x + end + i * step, dest.position.y, step, dest.size.y),
				picture.get_rid(), Rect2(margin, 0.0, middle, size.y), color)
