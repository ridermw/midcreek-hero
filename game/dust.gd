extends Node2D

const PIXEL := 2.0
const COLOR := Color(0.82, 0.8, 0.74)
const SECONDS := 0.32

var _specks: Array[Dictionary] = []
var _age: float = 0.0


# Square dust specks at the feet. Strength is a fall or run speed in pixels per second.
static func make(kind: StringName, at: Vector2, strength: float, direction: float) -> Node2D:
	var dust: Node2D = load("res://game/dust.gd").new()
	dust.position = at
	dust.z_index = 5
	dust.build(kind, strength, direction)
	return dust


func build(kind: StringName, strength: float, direction: float) -> void:
	var side := direction if direction != 0.0 else 1.0
	match kind:
		&"takeoff":
			_add(2, -side, 0.0, 30.0, 4.0)
			_add(2, side, 0.0, 30.0, 4.0)
		&"land":
			var hard := strength >= 420.0
			var each := 4 if hard else 2
			var reach := 64.0 if hard else 36.0
			_add(each, -1.0, 0.0, reach, 8.0 if hard else 4.0)
			_add(each, 1.0, 0.0, reach, 8.0 if hard else 4.0)
		&"start":
			_add(3, -side, 0.0, 34.0, 4.0)
		&"stop":
			_add(3, side, 0.0, 34.0, 4.0)
		&"turn":
			_add(3, direction, 0.0, 40.0, 6.0)


func _add(count: int, side: float, x: float, speed: float, lift: float) -> void:
	for i: int in range(count):
		var spread := float(i + 1) / float(count)
		_specks.append({
			"pos": Vector2(x + side * 4.0 * float(i), -PIXEL),
			"vel": Vector2(side * speed * spread, -lift * (1.4 - spread)),
			"size": PIXEL * (2.0 if i % 2 == 0 else 1.0),
		})


func advance(delta: float) -> void:
	_age += delta
	for speck: Dictionary in _specks:
		speck["pos"] += speck["vel"] * delta
		speck["vel"] *= 0.9
	queue_redraw()
	if _age >= SECONDS and is_inside_tree():
		queue_free()


func _process(delta: float) -> void:
	advance(delta)


func _draw() -> void:
	var life := clampf(1.0 - _age / SECONDS, 0.0, 1.0)
	for speck: Dictionary in _specks:
		# Specks shrink in whole pixels and sit on the pixel grid so they stay sharp.
		var size := maxf(PIXEL, floorf(float(speck["size"]) * life / PIXEL) * PIXEL)
		var at: Vector2 = (speck["pos"] as Vector2).snapped(Vector2(PIXEL, PIXEL))
		draw_rect(Rect2(at - Vector2(size / 2.0, size), Vector2(size, size)), COLOR)
