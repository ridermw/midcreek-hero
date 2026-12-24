extends Node2D

const ControlIcons = preload("res://game/control_icons.gd")
# Plate size in game pixels, and how many screen pixels one of them takes.
const PLATE := Vector2(160, 46)
const POINTER := 7.0
const SCALE := 3.0
const EDGE := 8.0
const BORDER_EXTENT := 2.5
const TOP_SAFE := 84.0
const BOTTOM_SAFE_FRACTION := 0.62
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
var anchor := Vector2.ZERO
var reduced_motion := false
# The buttons glow until the player first presses something; that stays true for the whole level.
var used := false
var _pop := 0.0
var _closing := false
var _clock := 0.0
var _avoid: Array[Rect2] = []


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


# Where the plate goes on screen: above the machine, and always inside the view.
func plate_rect(view: Vector2) -> Rect2:
	var scale_factor := minf(SCALE, (view.x - 2.0 * EDGE) / PLATE.x)
	var size := PLATE * scale_factor
	var top := anchor.y - POINTER * scale_factor - size.y
	top = clampf(top, TOP_SAFE, maxf(TOP_SAFE, view.y * BOTTOM_SAFE_FRACTION - size.y))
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


func scale_for(view: Vector2) -> float:
	return minf(SCALE, (view.x - 2.0 * EDGE) / PLATE.x)


func _draw() -> void:
	if game == null:
		return
	var view := get_viewport_rect().size
	var rect := plate_rect(view)
	var s := scale_for(view)
	var pop := 1.0 if reduced_motion else _pop
	if reduced_motion and _closing:
		pop = 1.0
	var pointer_x := clampf((anchor.x - rect.position.x) / s, 10.0, 128.0)
	var pointer_down := anchor.y >= rect.end.y
	var pointer_base_y := PLATE.y if pointer_down else 0.0
	var tip := Vector2(pointer_x, pointer_base_y + (POINTER if pointer_down else -POINTER))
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
	draw_colored_polygon(PackedVector2Array([
		Vector2(pointer_x - 7.0, pointer_base_y), tip, Vector2(pointer_x + 7.0, pointer_base_y),
	]), INK)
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
