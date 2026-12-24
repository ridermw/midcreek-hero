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
var final_cells: Array[Vector2i] = []
static var searches := 0


func connect_points(a: Vector2, b: Vector2, solid_cells: Dictionary, settled: bool) -> void:
	from_point = a
	to_point = b
	solids = solid_cells
	age = SETTLE_SECONDS if settled else 0.0
	set_process(not settled)
	final_cells = drape(a, b, solid_cells)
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
	cells = final_cells if is_settled() else swing(final_cells, from_point, to_point, solids, sag_factor(age))
	queue_redraw()


func _draw() -> void:
	paint(self, cells)


# Drops from a taut line, overshoots, then stays at full sag.
static func sag_factor(seconds: float) -> float:
	if seconds >= SETTLE_SECONDS:
		return 1.0
	return 1.0 - exp(-seconds * 5.0) * cos(seconds * 14.0)


# Moves the settled path towards or past its resting shape using the sag factor. Cells that would
# enter a solid tile stay where they settle, so no new search is needed.
static func swing(final: Array[Vector2i], a: Vector2, b: Vector2, solid_cells: Dictionary, sag: float) -> Array[Vector2i]:
	var first := Vector2i(roundi(a.x / PIXEL), roundi(a.y / PIXEL))
	var last := Vector2i(roundi(b.x / PIXEL), roundi(b.y / PIXEL))
	var span := last.x - first.x
	var hang := minf(absf(b.x - a.x) * SAG_RATIO, MAX_SAG) / PIXEL
	var result: Array[Vector2i] = []
	for cell: Vector2i in final:
		var t := 0.0 if span == 0 else clampf(float(cell.x - first.x) / span, 0.0, 1.0)
		var line := lerpf(first.y, last.y, t)
		var rest := line + 4.0 * hang * t * (1.0 - t)
		var moved := Vector2i(cell.x, roundi(lerpf(line, rest, sag) + (cell.y - rest)))
		if cell != first and cell != last and blocked(solid_cells, moved):
			moved = cell
		if not result.is_empty():
			var step := result[result.size() - 1]
			var dir := signi(moved.y - step.y)
			while absi(moved.y - step.y) > 1:
				step.y += dir
				if not blocked(solid_cells, step):
					result.append(step)
		result.append(moved)
	return result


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
	searches += 1
	var first := Vector2i(roundi(a.x / PIXEL), roundi(a.y / PIXEL))
	var last := Vector2i(roundi(b.x / PIXEL), roundi(b.y / PIXEL))
	var hang := minf(absf(b.x - a.x) * SAG_RATIO, MAX_SAG) * sag
	var padding := TILE / PIXEL
	var min_x := mini(first.x, last.x) - padding
	var max_x := maxi(first.x, last.x) + padding
	var min_y := mini(first.y, last.y) - padding
	var max_y := maxi(first.y, last.y) + ceili((MAX_SAG + MAX_DROP) / PIXEL) + padding
	var grid := AStarGrid2D.new()
	grid.region = Rect2i(Vector2i(min_x, min_y), Vector2i(max_x - min_x + 1, max_y - min_y + 1))
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	grid.update()
	for cell: Vector2i in solids:
		var solid_left := cell.x * TILE
		var solid_top := cell.y * TILE
		var solid_height := TILE / 2 if solids[cell] == "tray" else TILE
		var left := maxi(min_x, floori((solid_left - PIXEL * 2) / float(PIXEL)) + 1)
		var right := mini(max_x, floori((solid_left + TILE + PIXEL) / float(PIXEL)))
		var top := maxi(min_y, floori((solid_top - PIXEL * 2) / float(PIXEL)) + 1)
		var bottom := mini(max_y, floori((solid_top + solid_height + PIXEL) / float(PIXEL)))
		for x: int in range(left, right + 1):
			for y: int in range(top, bottom + 1):
				var point := Vector2i(x, y)
				if point != first and point != last:
					grid.set_point_solid(point)
	var span := last.x - first.x
	for x: int in range(min_x, max_x + 1):
		var t := 0.0 if span == 0 else clampf(float(x - first.x) / span, 0.0, 1.0)
		var target := lerpf(first.y, last.y, t) + 4.0 * hang / PIXEL * t * (1.0 - t)
		for y: int in range(min_y, max_y + 1):
			var point := Vector2i(x, y)
			var deviation := target - y
			var weight := maxf(deviation, 0.0) * 0.5 + maxf(-deviation, 0.0) * 0.02
			var one_below_solid := y < max_y and grid.is_point_solid(point + Vector2i(0, 1))
			var two_below_solid := y + 2 <= max_y and grid.is_point_solid(point + Vector2i(0, 2))
			if not one_below_solid and two_below_solid and target >= y - 8.0:
				weight += 10.0
			elif not grid.is_point_solid(point) and one_below_solid and target >= y - 8.0:
				weight = 0.0
			grid.set_point_weight_scale(point, 1.0 + weight)
	var path: Array[Vector2i] = []
	for point: Vector2i in grid.get_id_path(first, last):
		path.append(point)
	if path.is_empty():
		push_error("Could not route a cable between %s and %s." % [a, b])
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
