extends RefCounted

# Small pictures drawn where words used to be: a row of pips counts a site or a switch, a coloured plate
# says which work order a thing belongs to, and a circling arrow says a supply refills the tank.
const ORDER_COLORS := [
	Color(0.62, 0.78, 0.98), Color(0.3, 0.9, 0.5), Color(1.0, 0.75, 0.2),
	Color(0.95, 0.5, 0.8), Color(0.75, 0.6, 1.0), Color(1.0, 0.5, 0.35),
]
const PLATE := Color(0.04, 0.07, 0.1, 0.9)
const PIP := 6.0
const GAP := 3.0
const REFILL_ORDER_MARK_OFFSET := Vector2(22.0, 0.0)


static func order_color(index: int) -> Color:
	return ORDER_COLORS[index % ORDER_COLORS.size()]


# A distinct shape for an order, shared by its stations and supplies.
static func order_mark(canvas: CanvasItem, center: Vector2, index: int, color: Color) -> void:
	canvas.draw_rect(Rect2(center - Vector2(9, 9), Vector2(18, 18)), color)
	canvas.draw_rect(Rect2(center - Vector2(7, 7), Vector2(14, 14)), PLATE)
	match index % 6:
		0:
			canvas.draw_arc(center, 4.0, 0.0, TAU, 12, color, 2.0)
		1:
			canvas.draw_colored_polygon(PackedVector2Array([
				center + Vector2(0, -5), center + Vector2(5, 0),
				center + Vector2(0, 5), center + Vector2(-5, 0),
			]), color)
		2:
			canvas.draw_rect(Rect2(center - Vector2(5, 1), Vector2(10, 2)), color)
			canvas.draw_rect(Rect2(center - Vector2(1, 5), Vector2(2, 10)), color)
		3:
			canvas.draw_colored_polygon(PackedVector2Array([
				center + Vector2(0, -5), center + Vector2(5, 4), center + Vector2(-5, 4),
			]), color)
		4:
			canvas.draw_line(center + Vector2(-4, -4), center + Vector2(4, 4), color, 2.0)
			canvas.draw_line(center + Vector2(-4, 4), center + Vector2(4, -4), color, 2.0)
		5:
			canvas.draw_rect(Rect2(center - Vector2(4, 4), Vector2(8, 8)), color)


static func pips_width(count: int) -> float:
	return count * PIP + (count + 1) * GAP


# A plate with `count` pips. `origin` is the plate's top left corner.
static func pips(canvas: CanvasItem, origin: Vector2, count: int, color: Color) -> void:
	var width := pips_width(count)
	canvas.draw_rect(Rect2(origin - Vector2(1, 1), Vector2(width + 2, PIP + 2 * GAP + 2)), color)
	canvas.draw_rect(Rect2(origin, Vector2(width, PIP + 2 * GAP)), PLATE)
	for i: int in range(count):
		canvas.draw_rect(Rect2(origin + Vector2(GAP + i * (PIP + GAP), GAP), Vector2(PIP, PIP)), color)


# A plate with a circling arrow, drawn centred on `center`.
static func refill(canvas: CanvasItem, center: Vector2, color: Color) -> void:
	canvas.draw_rect(Rect2(center - Vector2(11, 11), Vector2(22, 22)), color)
	canvas.draw_rect(Rect2(center - Vector2(10, 10), Vector2(20, 20)), PLATE)
	canvas.draw_arc(center, 6.0, 0.4, TAU - 0.9, 14, color, 2.0)
	var tip := center + Vector2(cos(TAU - 0.9), sin(TAU - 0.9)) * 6.0
	canvas.draw_colored_polygon(PackedVector2Array([tip + Vector2(-4, -1), tip + Vector2(4, -1), tip + Vector2(0, 5)]), color)


# A plain coloured plate, drawn centred on `center`.
static func plate(canvas: CanvasItem, center: Vector2, color: Color) -> void:
	canvas.draw_rect(Rect2(center - Vector2(7, 7), Vector2(14, 14)), color)
	canvas.draw_rect(Rect2(center - Vector2(5, 5), Vector2(10, 10)), PLATE)
	canvas.draw_rect(Rect2(center - Vector2(2, 2), Vector2(4, 4)), color)
