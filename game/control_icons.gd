extends RefCounted

# The pictures on the A and B buttons, drawn with plain shapes so they scale with the button.
const GREEN := Color(0.24, 0.66, 0.34)
const ORANGE := Color(0.93, 0.52, 0.16)
const GRAY := Color(0.42, 0.45, 0.48)
const INK := Color(1, 1, 1)


# ring_kind "hold" is a ring that keeps filling; "extra" is a faint ring that fills while held. glow is 0 to 1.
static func draw_button(canvas: CanvasItem, icon: String, center: Vector2, radius: float, base: Color, enabled: bool, ring: bool, ring_kind := "", fill := 0.0, glow := 0.0, time := 0.0) -> void:
	var fill_color := base if enabled else GRAY
	canvas.draw_circle(center, radius, Color(fill_color, 0.85 if enabled else 0.6))
	if glow > 0.0 and enabled:
		canvas.draw_circle(center, radius, Color(1, 1, 1, 0.12 + 0.18 * glow))
	canvas.draw_arc(center, radius, 0.0, TAU, 40, Color(INK, 0.9 if enabled else 0.4), 2.0, true)
	if ring and ring_kind.is_empty():
		canvas.draw_arc(center, radius + 5.0, 0.0, TAU, 40, Color(INK, 0.95 if enabled else 0.4), 2.5, true)
	elif ring_kind == "hold":
		canvas.draw_arc(center, radius + 5.0, 0.0, TAU, 40, Color(INK, 0.35), 2.5, true)
		canvas.draw_arc(center, radius + 5.0, -PI / 2.0, -PI / 2.0 + TAU * fposmod(time * 0.8, 1.0), 40, INK, 2.5, true)
	elif ring_kind == "extra":
		canvas.draw_arc(center, radius + 5.0, 0.0, TAU, 40, Color(INK, 0.35), 2.5, true)
		if fill > 0.0:
			canvas.draw_arc(center, radius + 5.0, -PI / 2.0, -PI / 2.0 + TAU * clampf(fill, 0.0, 1.0), 40, INK, 2.5, true)
	elif ring_kind == "inside":
		canvas.draw_arc(center, radius - 2.0, 0.0, TAU, 40, Color(INK, 0.95 if enabled else 0.4), 1.5, true)
	draw_icon(canvas, icon, center, radius * 0.62, Color(INK, 1.0 if enabled else 0.55))


# The icon fits a square of side 2 * s around the center.
static func draw_icon(c: CanvasItem, icon: String, o: Vector2, s: float, color: Color) -> void:
	var w := maxf(2.0, s * 0.18)
	match icon:
		"jump":
			c.draw_colored_polygon(PackedVector2Array([o + Vector2(0, -s), o + Vector2(s * 0.85, -s * 0.1), o + Vector2(-s * 0.85, -s * 0.1)]), color)
			c.draw_rect(Rect2(o + Vector2(-s * 0.28, -s * 0.15), Vector2(s * 0.56, s * 1.1)), color)
		"hand":
			c.draw_rect(Rect2(o + Vector2(-s * 0.7, -s * 0.05), Vector2(s * 1.4, s * 0.95)), color)
			for i: int in range(4):
				var x := -s * 0.7 + i * s * 0.4
				c.draw_rect(Rect2(o + Vector2(x, -s * (0.9 - 0.1 * (i % 2 + (1 if i == 0 or i == 3 else 0)))), Vector2(s * 0.28, s * 1.0)), color)
		"wrench":
			c.draw_line(o + Vector2(-s * 0.8, s * 0.8), o + Vector2(s * 0.3, -s * 0.3), color, w * 1.8, true)
			c.draw_circle(o + Vector2(s * 0.45, -s * 0.45), s * 0.5, color)
			c.draw_circle(o + Vector2(s * 0.6, -s * 0.6), s * 0.2, Color(0.1, 0.1, 0.1, 0.9))
		"magnifier":
			c.draw_arc(o + Vector2(-s * 0.15, -s * 0.15), s * 0.6, 0.0, TAU, 28, color, w * 1.3, true)
			c.draw_line(o + Vector2(s * 0.28, s * 0.28), o + Vector2(s * 0.9, s * 0.9), color, w * 1.8, true)
		"switch":
			c.draw_rect(Rect2(o + Vector2(-s * 0.9, -s * 0.4), Vector2(s * 1.8, s * 0.8)), color, false, w)
			c.draw_rect(Rect2(o + Vector2(s * 0.0, -s * 0.28), Vector2(s * 0.8, s * 0.56)), color)
		"plug":
			c.draw_rect(Rect2(o + Vector2(-s * 0.45, -s * 0.15), Vector2(s * 0.9, s * 0.7)), color)
			c.draw_rect(Rect2(o + Vector2(-s * 0.3, -s * 0.8), Vector2(s * 0.14, s * 0.65)), color)
			c.draw_rect(Rect2(o + Vector2(s * 0.16, -s * 0.8), Vector2(s * 0.14, s * 0.65)), color)
			c.draw_line(o + Vector2(0, s * 0.55), o + Vector2(0, s * 0.95), color, w * 1.5, true)
		"dot":
			c.draw_circle(o, s * 0.28, color)
		"slack":
			var sag := PackedVector2Array()
			for i: int in range(9):
				var u := float(i) / 8.0
				sag.append(o + Vector2(lerpf(-s * 0.95, s * 0.95, u), -s * 0.3 + s * 1.2 * 4.0 * u * (1.0 - u)))
			c.draw_polyline(sag, color, w * 1.3, true)
			c.draw_circle(sag[0], s * 0.2, color)
			c.draw_circle(sag[8], s * 0.2, color)
		"reel":
			c.draw_arc(o, s * 0.8, 0.5, TAU - 0.9, 24, color, w * 1.3, true)
			c.draw_circle(o, s * 0.2, color)
			c.draw_colored_polygon(PackedVector2Array([o + Vector2(s * 0.95, -s * 0.15), o + Vector2(s * 0.45, -s * 0.25), o + Vector2(s * 0.8, -s * 0.75)]), color)
		"next":
			for dx: float in [-0.55, 0.15]:
				c.draw_polyline(PackedVector2Array([o + Vector2(s * dx, -s * 0.7), o + Vector2(s * (dx + 0.6), 0), o + Vector2(s * dx, s * 0.7)]), color, w * 1.3, true)
		"down":
			for dy: float in [-0.7, 0.0]:
				c.draw_polyline(PackedVector2Array([o + Vector2(-s * 0.7, s * dy), o + Vector2(0, s * (dy + 0.6)), o + Vector2(s * 0.7, s * dy)]), color, w * 1.3, true)
		"up":
			for dy: float in [0.7, 0.0]:
				c.draw_polyline(PackedVector2Array([o + Vector2(-s * 0.7, s * dy), o + Vector2(0, s * (dy - 0.6)), o + Vector2(s * 0.7, s * dy)]), color, w * 1.3, true)
		"swap":
			for d: float in [-1.0, 1.0]:
				var y := -s * 0.4 * d
				c.draw_line(o + Vector2(-s * 0.8, y), o + Vector2(s * 0.8, y), color, w * 1.3, true)
				c.draw_polyline(PackedVector2Array([o + Vector2(s * 0.3 * d, y - s * 0.3), o + Vector2(s * 0.8 * d, y), o + Vector2(s * 0.3 * d, y + s * 0.3)]), color, w * 1.3, true)
		"stop":
			c.draw_rect(Rect2(o + Vector2(-s * 0.7, -s * 0.7), Vector2(s * 1.4, s * 1.4)), color, false, w * 1.3)
			c.draw_rect(Rect2(o + Vector2(-s * 0.25, -s * 0.25), Vector2(s * 0.5, s * 0.5)), color)
		"spray":
			c.draw_rect(Rect2(o + Vector2(-s * 0.5, -s * 0.9), Vector2(s, s * 0.5)), color)
			for dot: Vector2 in [Vector2(0, -0.1), Vector2(-0.5, 0.4), Vector2(0.5, 0.4), Vector2(0, 0.85), Vector2(-0.85, 0.85), Vector2(0.85, 0.85)]:
				c.draw_circle(o + dot * s, s * 0.16, color)
		"turn":
			c.draw_arc(o + Vector2(0, -s * 0.1), s * 0.65, PI, TAU + 0.3, 20, color, w * 1.3, true)
			c.draw_line(o + Vector2(s * 0.65, -s * 0.1), o + Vector2(s * 0.65, s * 0.8), color, w * 1.3, true)
			c.draw_polyline(PackedVector2Array([o + Vector2(-s * 0.95, -s * 0.35), o + Vector2(-s * 0.65, s * 0.1), o + Vector2(-s * 0.25, -s * 0.35)]), color, w * 1.3, true)
		"left", "right":
			var d := -1.0 if icon == "left" else 1.0
			c.draw_line(o + Vector2(-s * 0.8 * d, 0), o + Vector2(s * 0.8 * d, 0), color, w * 1.3, true)
			c.draw_polyline(PackedVector2Array([o + Vector2(s * 0.1 * d, -s * 0.7), o + Vector2(s * 0.8 * d, 0), o + Vector2(s * 0.1 * d, s * 0.7)]), color, w * 1.3, true)
		"wet":
			c.draw_circle(o + Vector2(0, s * 0.3), s * 0.55, color)
			c.draw_colored_polygon(PackedVector2Array([o + Vector2(0, -s * 0.95), o + Vector2(s * 0.5, s * 0.1), o + Vector2(-s * 0.5, s * 0.1)]), color)
		"dry":
			c.draw_rect(Rect2(o + Vector2(-s * 0.8, -s * 0.6), Vector2(s * 1.6, s * 1.2)), color, false, w)
			for dy: float in [-0.2, 0.2]:
				c.draw_line(o + Vector2(-s * 0.4, s * dy), o + Vector2(s * 0.4, s * dy), color, w, true)
		"pulse":
			c.draw_polyline(PackedVector2Array([o + Vector2(-s * 0.95, s * 0.3), o + Vector2(-s * 0.35, s * 0.3), o + Vector2(-s * 0.1, -s * 0.8), o + Vector2(s * 0.2, s * 0.8), o + Vector2(s * 0.4, s * 0.3), o + Vector2(s * 0.95, s * 0.3)]), color, w * 1.3, true)
		"mark":
			c.draw_line(o + Vector2(-s * 0.5, s * 0.9), o + Vector2(-s * 0.5, -s * 0.9), color, w * 1.3, true)
			c.draw_colored_polygon(PackedVector2Array([o + Vector2(-s * 0.5, -s * 0.9), o + Vector2(s * 0.7, -s * 0.4), o + Vector2(-s * 0.5, s * 0.1)]), color)
		"tall":
			c.draw_line(o + Vector2(0, -s * 0.85), o + Vector2(0, s * 0.85), color, w * 1.3, true)
			c.draw_polyline(PackedVector2Array([o + Vector2(-s * 0.6, -s * 0.2), o + Vector2(0, -s * 0.85), o + Vector2(s * 0.6, -s * 0.2)]), color, w * 1.3, true)
			c.draw_polyline(PackedVector2Array([o + Vector2(-s * 0.6, s * 0.2), o + Vector2(0, s * 0.85), o + Vector2(s * 0.6, s * 0.2)]), color, w * 1.3, true)
		"wide":
			c.draw_line(o + Vector2(-s * 0.85, 0), o + Vector2(s * 0.85, 0), color, w * 1.3, true)
			c.draw_polyline(PackedVector2Array([o + Vector2(-s * 0.2, -s * 0.6), o + Vector2(-s * 0.85, 0), o + Vector2(-s * 0.2, s * 0.6)]), color, w * 1.3, true)
			c.draw_polyline(PackedVector2Array([o + Vector2(s * 0.2, -s * 0.6), o + Vector2(s * 0.85, 0), o + Vector2(s * 0.2, s * 0.6)]), color, w * 1.3, true)
		"door":
			c.draw_rect(Rect2(o + Vector2(-s * 0.55, -s * 0.9), Vector2(s * 1.1, s * 1.8)), color, false, w)
			c.draw_circle(o + Vector2(s * 0.28, s * 0.05), s * 0.12, color)
		_:
			c.draw_circle(o, s * 0.2, color)
