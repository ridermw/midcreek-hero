extends Node2D

const ControlIcons = preload("res://game/control_icons.gd")
# Plate size in game pixels, and how many screen pixels one of them takes.
const PLATE := Vector2(160, 46)
const POINTER := 7.0
const SCALE := 3.0
const EDGE := 8.0
const BORDER_EXTENT := 2.5
const INK_EXTENT := BORDER_EXTENT * 1.5
const TOP_SAFE := 84.0
const BOTTOM_SAFE_FRACTION := 0.62
const MIN_SCALE := 2.0
const SCALE_STEP := 0.25
const SMALL_COST := 60.0
const NO_POINTER_COST := 30.0
const COVER_COST := 500.0
const POP_SECONDS := 0.18
const A_AT := Vector2(147, 12)
const B_AT := Vector2(147, 34)
const BUTTON_RADIUS := 9.6
const PLATE_COLOR := Color(0.063, 0.094, 0.141, 0.80)
const INK := Color(0.04, 0.06, 0.09)
const EDGE_COLOR := Color(0.84, 0.88, 0.92)
const GOOD := Color(0.31, 0.86, 0.54)
const BAD := Color(1.0, 0.33, 0.25)

var game: RefCounted
# Top of the machine on screen, and the whole machine when the level knows it.
var anchor := Vector2.ZERO
var target := Rect2()
var reduced_motion := false
# The buttons glow until the player first presses something; that stays true for the whole level.
var used := false
var _pop := 0.0
var _closing := false
var _clock := 0.0
var _avoid: Array[Rect2] = []
var _keep_clear: Array[Rect2] = []


func open(value: RefCounted) -> void:
	game = value
	_closing = false
	_pop = 0.0
	visible = true
	queue_redraw()


func close() -> void:
	_closing = true


# Gone at once, for a respawn or a restored checkpoint.
func dismiss() -> void:
	game = null
	_closing = false
	visible = false


func is_open() -> bool:
	return game != null and not _closing


func is_showing() -> bool:
	return game != null


func _process(delta: float) -> void:
	advance(delta)


func advance(delta: float) -> void:
	if game == null:
		return
	_clock += delta
	if game.get("pressed_any"):
		used = true
	if _closing:
		_pop = maxf(0.0, _pop - delta / POP_SECONDS)
		if _pop <= 0.0:
			game = null
			visible = false
	else:
		_pop = minf(1.0, _pop + delta / POP_SECONDS)
	queue_redraw()


func set_avoid(rects: Array[Rect2]) -> void:
	_avoid = rects


# Things to stay off when there is room, such as a lift; the buttons and the timer in set_avoid always win.
func set_keep_clear(rects: Array[Rect2]) -> void:
	_keep_clear = rects


func scale_for(view: Vector2) -> float:
	return layout(view)["scale"]


# Where the plate goes on screen: next to its machine, inside the view and off anything in set_avoid.
func plate_rect(view: Vector2) -> Rect2:
	return layout(view)["rect"]


# The plate rect, its scale and which way its pointer points ("down", "up" or "none"), so the pointer
# only shows when it really lands on the machine.
func layout(view: Vector2) -> Dictionary:
	var max_scale := minf(SCALE, (view.x - 2.0 * EDGE) / PLATE.x)
	var goal := target if target.has_area() else Rect2(anchor, Vector2.ZERO)
	var best: Dictionary = {}
	var best_cost := INF
	var scale_factor := max_scale
	while true:
		for candidate: Rect2 in _candidates(view, goal, scale_factor):
			var cost := _cost(candidate, scale_factor, view, goal)
			if cost < best_cost:
				best_cost = cost
				best = {"rect": candidate, "scale": scale_factor}
		if scale_factor <= MIN_SCALE:
			break
		scale_factor = maxf(MIN_SCALE, scale_factor - SCALE_STEP)
	if best.is_empty():
		best = {"rect": _legacy_rect(view, max_scale), "scale": max_scale}
	best["pointer"] = _pointer_for(best["rect"], best["scale"], goal)
	return best


func _bounds(view: Vector2, size: Vector2, scale_factor: float) -> Rect2:
	var top := EDGE + BORDER_EXTENT * scale_factor if not _avoid.is_empty() else TOP_SAFE
	var bottom := maxf(top, view.y * BOTTOM_SAFE_FRACTION - size.y)
	return Rect2(Vector2(EDGE, top), Vector2(view.x - 2.0 * EDGE - size.x, bottom - top))


func _candidates(view: Vector2, goal: Rect2, scale_factor: float) -> Array[Rect2]:
	var size := PLATE * scale_factor
	var limits := _bounds(view, size, scale_factor)
	var border := BORDER_EXTENT * scale_factor
	var gap := POINTER * scale_factor
	var xs: Array[float] = [goal.get_center().x - size.x / 2.0, limits.position.x, limits.end.x,
		goal.end.x + gap, goal.position.x - gap - size.x]
	var ys: Array[float] = [goal.position.y - gap - size.y, goal.end.y + gap, goal.get_center().y - size.y / 2.0,
		limits.position.y, limits.end.y]
	for other: Rect2 in _avoid:
		xs.append_array([other.end.x + EDGE + border, other.position.x - EDGE - border - size.x])
		ys.append(other.end.y + EDGE + border)
	var found: Array[Rect2] = []
	for y: float in ys:
		for x: float in xs:
			var rect := Rect2(Vector2(clampf(x, limits.position.x, maxf(limits.position.x, limits.end.x)),
				clampf(y, limits.position.y, maxf(limits.position.y, limits.end.y))), size)
			if rect.position.x + size.x <= view.x - EDGE + 0.01 and rect.position.x >= EDGE - 0.01:
				found.append(rect)
	return found


func _cost(rect: Rect2, scale_factor: float, view: Vector2, goal: Rect2) -> float:
	var border := BORDER_EXTENT * scale_factor
	var grown := rect.grow(border)
	for other: Rect2 in _avoid:
		if rect.grow(border + EDGE).intersects(other):
			return INF
	if target.has_area() and rect.grow(INK_EXTENT * scale_factor).intersects(target):
		return INF
	var cost := _distance(rect, goal) + (minf(SCALE, (view.x - 2.0 * EDGE) / PLATE.x) - scale_factor) * SMALL_COST
	if _pointer_for(rect, scale_factor, goal) == "none":
		cost += NO_POINTER_COST
	for other: Rect2 in _keep_clear:
		if grown.intersects(other):
			cost += COVER_COST
	return cost


func _distance(a: Rect2, b: Rect2) -> float:
	var dx := maxf(0.0, maxf(a.position.x - b.end.x, b.position.x - a.end.x))
	var dy := maxf(0.0, maxf(a.position.y - b.end.y, b.position.y - a.end.y))
	return sqrt(dx * dx + dy * dy)


func _pointer_x(rect: Rect2, scale_factor: float, goal: Rect2) -> float:
	return clampf((goal.get_center().x - rect.position.x) / scale_factor, 10.0, 128.0)


func _pointer_y(rect: Rect2, scale_factor: float, goal: Rect2) -> float:
	return clampf((goal.get_center().y - rect.position.y) / scale_factor, 10.0, PLATE.y - 10.0)


func _pointer_for(rect: Rect2, scale_factor: float, goal: Rect2) -> String:
	var tip_x := rect.position.x + _pointer_x(rect, scale_factor, goal) * scale_factor
	if tip_x >= goal.position.x - 1.0 and tip_x <= goal.end.x + 1.0:
		if rect.end.y <= goal.position.y + 0.5:
			return "down"
		if rect.position.y >= goal.end.y - 0.5:
			return "up"
	var tip_y := rect.position.y + _pointer_y(rect, scale_factor, goal) * scale_factor
	if tip_y >= goal.position.y - 1.0 and tip_y <= goal.end.y + 1.0:
		if rect.end.x <= goal.position.x + 0.5:
			return "right"
		if rect.position.x >= goal.end.x - 0.5:
			return "left"
	return "none"


# The last resort when nothing fits: above the machine, pushed clear of the strip by sliding sideways or down.
func _legacy_rect(view: Vector2, scale_factor: float) -> Rect2:
	var size := PLATE * scale_factor
	var limits := _bounds(view, size, scale_factor)
	var top := clampf(anchor.y - POINTER * scale_factor - size.y, limits.position.y, limits.end.y)
	var left := clampf(anchor.x - size.x / 2.0, EDGE, view.x - EDGE - size.x)
	var rect := Rect2(Vector2(left, top), size)
	for other: Rect2 in _avoid:
		if rect.grow(BORDER_EXTENT * scale_factor).intersects(other):
			var right := other.end.x + EDGE
			var left_of_other := other.position.x - EDGE - size.x
			if right + size.x <= view.x - EDGE:
				rect.position.x = right
			elif left_of_other >= EDGE:
				rect.position.x = left_of_other
			else:
				var below := other.end.y + EDGE + BORDER_EXTENT * scale_factor
				rect.position.y = clampf(below, EDGE, view.y - EDGE - size.y)
	return rect


func _draw() -> void:
	if game == null:
		return
	var view := get_viewport_rect().size
	var placed := layout(view)
	var rect: Rect2 = placed["rect"]
	var s: float = placed["scale"]
	var pointer: String = placed["pointer"]
	var pop := 1.0 if reduced_motion else _pop
	if reduced_motion and _closing:
		pop = 1.0
	var goal := target if target.has_area() else Rect2(anchor, Vector2.ZERO)
	var tip := PLATE / 2.0
	var base: Array[Vector2] = []
	match pointer:
		"down", "up":
			var x := _pointer_x(rect, s, goal)
			var y := PLATE.y if pointer == "down" else 0.0
			tip = Vector2(x, y + (POINTER if pointer == "down" else -POINTER))
			base = [Vector2(x - 7.0, y), Vector2(x + 7.0, y)]
		"left", "right":
			var y := _pointer_y(rect, s, goal)
			var x := PLATE.x if pointer == "right" else 0.0
			tip = Vector2(x + (POINTER if pointer == "right" else -POINTER), y)
			base = [Vector2(x, y - 7.0), Vector2(x, y + 7.0)]
	var origin := rect.position + tip * s * (1.0 - pop)
	var shake := 0.0
	if not reduced_motion:
		shake = sin(_clock * 80.0) * 2.0 * game.shake()
	draw_set_transform(origin + Vector2(shake * s * pop, 0.0), 0.0, Vector2(s * pop, s * pop))
	var edge_name: String = game.edge()
	var edge_color := GOOD if edge_name == "good" else (BAD if edge_name == "bad" else EDGE_COLOR)
	draw_rect(Rect2(-2.5, -1.5, PLATE.x + 5.0, PLATE.y + 3.0), INK, false, BORDER_EXTENT)
	draw_rect(Rect2(-1.5, -2.5, PLATE.x + 3.0, PLATE.y + 5.0), INK, false, BORDER_EXTENT)
	draw_rect(Rect2(-0.5, -0.5, PLATE.x + 1.0, PLATE.y + 1.0), PLATE_COLOR)
	draw_rect(Rect2(-0.75, -0.75, PLATE.x + 1.5, PLATE.y + 1.5), edge_color, false, 1.5)
	if pointer != "none":
		draw_colored_polygon(PackedVector2Array([base[0], tip, base[1]]), INK)
	game.draw(self, _clock, reduced_motion)
	var model: Dictionary = game.buttons()
	var glow := glow_amount()
	for entry: Array in [["a", A_AT, ControlIcons.GREEN], ["b", B_AT, ControlIcons.ORANGE]]:
		var button: Dictionary = model[entry[0]]
		var show_glow := glow if button["enabled"] else 0.0
		ControlIcons.draw_button(self, button["icon"], entry[1], BUTTON_RADIUS, entry[2], button["enabled"], false, button["ring"], button["fill"], show_glow, _clock)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func glow_amount() -> float:
	if used:
		return 0.0
	return 0.5 if reduced_motion else 0.5 + 0.5 * sin(_clock * 6.0)
