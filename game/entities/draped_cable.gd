extends Node2D
## A cable hanging between two points. It sags, rests on floors and drops over
## ledges without entering solid tiles. It is only drawn: nothing collides with it.
## `drape` and `paint` are static so other code can reuse them for any pair of points.

const TILE := 32
const PIXEL := 2
const SAG_RATIO := 0.12
const MAX_SAG := 120.0
const MAX_DROP := 192
const SETTLE_SECONDS := 1.2
const OUTLINE := Color8(0, 28, 84)
const BODY := [Color8(6, 105, 208), Color8(2, 83, 196), Color8(1, 62, 168)]
const HIGHLIGHT := Color8(70, 160, 240)

var cells: Array[Vector2i] = []
var from_point := Vector2.ZERO
var to_point := Vector2.ZERO
var solids: Dictionary = {}
var age := 0.0


func connect_points(a: Vector2, b: Vector2, solid_cells: Dictionary, settled: bool) -> void:
	from_point = a
	to_point = b
	solids = solid_cells
	age = SETTLE_SECONDS if settled else 0.0
	set_process(not settled)
	_rebuild()


func is_settled() -> bool:
	return age >= SETTLE_SECONDS


func _process(delta: float) -> void:
	if is_settled():
		set_process(false)
		return
	age = minf(age + delta, SETTLE_SECONDS)
	_rebuild()


func _rebuild() -> void:
	cells = drape(from_point, to_point, solids, sag_factor(age))
	queue_redraw()


func _draw() -> void:
	paint(self, cells)


# Drops from a taut line, overshoots, then stays at full sag.
static func sag_factor(seconds: float) -> float:
	if seconds >= SETTLE_SECONDS:
		return 1.0
	return 1.0 - exp(-seconds * 5.0) * cos(seconds * 14.0)


static func blocked(solids: Dictionary, block: Vector2i) -> bool:
	var left := block.x * PIXEL - PIXEL
	var top := block.y * PIXEL - PIXEL
	var size := PIXEL * 3
	for cx: int in range(floori(left / float(TILE)), floori((left + size - 1) / float(TILE)) + 1):
		for cy: int in range(floori(top / float(TILE)), floori((top + size - 1) / float(TILE)) + 1):
			var kind: String = solids.get(Vector2i(cx, cy), "")
			if kind.is_empty():
				continue
			var solid_height := TILE / 2 if kind == "tray" else TILE
			if top < cy * TILE + solid_height and top + size > cy * TILE:
				return true
	return false


# Returns the cable's centre line as 2 px blocks, left to right (or the reverse for a leftward span).
static func drape(a: Vector2, b: Vector2, solids: Dictionary, sag := 1.0) -> Array[Vector2i]:
	var first := Vector2i(roundi(a.x / PIXEL), roundi(a.y / PIXEL))
	var last := Vector2i(roundi(b.x / PIXEL), roundi(b.y / PIXEL))
	var path: Array[Vector2i] = []
	var span := absi(last.x - first.x)
	var step := 1 if last.x >= first.x else -1
	var hang := minf(absf(b.x - a.x) * SAG_RATIO, MAX_SAG) * sag
	var previous := first
	for i: int in range(span + 1):
		var t := 0.0 if span == 0 else float(i) / span
		var target := roundi(lerpf(a.y, b.y, t) / PIXEL + 4.0 * hang / PIXEL * t * (1.0 - t))
		var block := Vector2i(first.x + step * i, previous.y)
		if i > 0 and i < span:
			if blocked(solids, previous + Vector2i(0, 1)) and not blocked(solids, block + Vector2i(0, 1)):
				# Over a ledge the cable falls to the next surface.
				var limit := previous.y + MAX_DROP / PIXEL
				while block.y < limit and not blocked(solids, block + Vector2i(0, 1)):
					block.y += 1
			elif target > block.y:
				while block.y < target and not blocked(solids, block + Vector2i(0, 1)):
					block.y += 1
			else:
				block.y = maxi(target, block.y - 1)
			while blocked(solids, block):
				block.y -= 1
		elif i > 0:
			block.y = target
		if i > 0:
			var low := mini(previous.y, block.y)
			var high := maxi(previous.y, block.y)
			var column := block.x if block.y >= previous.y else previous.x
			for y: int in range(low + 1, high):
				if not blocked(solids, Vector2i(column, y)):
					path.append(Vector2i(column, y))
		path.append(block)
		previous = block
	return path


static func paint(canvas: CanvasItem, path: Array[Vector2i]) -> void:
	var outline := {}
	for block: Vector2i in path:
		for dx: int in range(-1, 2):
			for dy: int in range(-1, 2):
				outline[block + Vector2i(dx, dy)] = true
	for block: Vector2i in outline:
		canvas.draw_rect(Rect2(block * PIXEL, Vector2(PIXEL, PIXEL)), OUTLINE)
	for i: int in range(path.size()):
		var at := Vector2(path[i] * PIXEL)
		canvas.draw_rect(Rect2(at, Vector2(PIXEL, PIXEL)), BODY[i % 3])
		if i % 3 == 0:
			canvas.draw_rect(Rect2(at - Vector2(0, PIXEL), Vector2(PIXEL, PIXEL)), HIGHLIGHT)
