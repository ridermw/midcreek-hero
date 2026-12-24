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
var taut_cells: Array[Vector2i] = []
var final_cells: Array[Vector2i] = []
var swing_offsets: Dictionary = {}
static var searches := 0
static var blend_comparisons := 0


func connect_points(a: Vector2, b: Vector2, solid_cells: Dictionary, settled: bool) -> void:
	from_point = a
	to_point = b
	solids = solid_cells
	age = SETTLE_SECONDS if settled else 0.0
	set_process(not settled)
	final_cells = drape(a, b, solid_cells)
	if settled:
		taut_cells.clear()
		swing_offsets.clear()
	else:
		taut_cells = drape(a, b, solid_cells, 0.0)
		swing_offsets = offsets_between(taut_cells, final_cells)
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
	if is_settled():
		cells = final_cells
	else:
		var animated := swing(taut_cells, swing_offsets, solids, sag_factor(age))
		var blend := clampf((age - SETTLE_SECONDS * 0.75) / (SETTLE_SECONDS * 0.25), 0.0, 1.0)
		cells = blend_to_rest(animated, final_cells, solids, blend)
	queue_redraw()


func _draw() -> void:
	paint(self, cells)


# Drops from a taut line, overshoots, then stays at full sag.
static func sag_factor(seconds: float) -> float:
	if seconds >= SETTLE_SECONDS:
		return 1.0
	return 1.0 - exp(-seconds * 5.0) * cos(seconds * 14.0)


static func offsets_between(start: Array[Vector2i], finish: Array[Vector2i]) -> Dictionary:
	var sums := {}
	var counts := {}
	var finish_sums := {}
	var finish_counts := {}
	for cell: Vector2i in start:
		sums[cell.x] = float(sums.get(cell.x, 0.0)) + cell.y
		counts[cell.x] = int(counts.get(cell.x, 0)) + 1
	for cell: Vector2i in finish:
		finish_sums[cell.x] = float(finish_sums.get(cell.x, 0.0)) + cell.y
		finish_counts[cell.x] = int(finish_counts.get(cell.x, 0)) + 1
	var offsets := {}
	for x: int in sums:
		if not finish_counts.has(x):
			offsets[x] = 0.0
			continue
		var start_y := float(sums[x]) / int(counts[x])
		var finish_y := float(finish_sums[x]) / int(finish_counts[x])
		offsets[x] = finish_y - start_y
	return offsets


static func swing(start: Array[Vector2i], offsets: Dictionary, solid_cells: Dictionary, sag: float) -> Array[Vector2i]:
	if sag <= 0.0:
		return start
	var candidate := swing_at(start, offsets, solid_cells, sag)
	if not candidate.is_empty():
		return candidate
	var safe_sag := 0.0
	var blocked_sag := sag
	var safest := start
	for attempt: int in range(8):
		var middle := (safe_sag + blocked_sag) * 0.5
		candidate = swing_at(start, offsets, solid_cells, middle)
		if candidate.is_empty():
			blocked_sag = middle
		else:
			safe_sag = middle
			safest = candidate
	return safest


static func swing_at(start: Array[Vector2i], offsets: Dictionary, solid_cells: Dictionary, sag: float) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for i: int in range(start.size()):
		var cell := start[i]
		var moved := cell
		if i > 0 and i < start.size() - 1:
			moved.y = roundi(cell.y + float(offsets.get(cell.x, 0.0)) * sag)
			if blocked(solid_cells, moved):
				return []
		if result.is_empty():
			result.append(moved)
			continue
		var previous := result[result.size() - 1]
		if previous == moved:
			continue
		var bridge := bridge_cells(previous, moved, solid_cells, i == start.size() - 1)
		if bridge.is_empty():
			return []
		result.append_array(bridge)
	return result


static func blend_to_rest(animated: Array[Vector2i], resting: Array[Vector2i], solid_cells: Dictionary, blend: float) -> Array[Vector2i]:
	if blend <= 0.0 or animated.is_empty() or resting.is_empty():
		return animated
	var animated_index := build_blend_index(animated)
	var safe := animated
	for attempt: int in range(8):
		var candidate := blend_route(animated, resting, solid_cells, blend, animated_index)
		if not candidate.is_empty():
			return candidate
		blend *= 0.5
	return safe


static func blend_route(animated: Array[Vector2i], resting: Array[Vector2i], solid_cells: Dictionary, blend: float, animated_index: Dictionary = {}) -> Array[Vector2i]:
	if animated.is_empty() or resting.is_empty():
		return []
	if animated_index.is_empty():
		animated_index = build_blend_index(animated)
	var x_keys: Array = animated_index["x_keys"]
	var animated_by_x: Dictionary = animated_index["by_x"]
	var result: Array[Vector2i] = []
	for i: int in range(resting.size()):
		var closest := nearest_animated_index(animated, resting[i], x_keys, animated_by_x)
		var moved := Vector2i(roundi(lerpf(animated[closest].x, resting[i].x, blend)), roundi(lerpf(animated[closest].y, resting[i].y, blend)))
		if i > 0 and i < resting.size() - 1 and blocked(solid_cells, moved):
			moved = resting[i]
		if result.is_empty():
			result.append(moved)
			continue
		var previous := result[result.size() - 1]
		if previous == moved:
			continue
		var bridge := bridge_cells(previous, moved, solid_cells, i == resting.size() - 1)
		if bridge.is_empty():
			return []
		result.append_array(bridge)
	return result


static func build_blend_index(animated: Array[Vector2i]) -> Dictionary:
	var animated_by_x := {}
	for j: int in range(animated.size()):
		blend_comparisons += 1
		var x := animated[j].x
		if not animated_by_x.has(x):
			animated_by_x[x] = {"ys": [], "indices": {}}
		var group: Dictionary = animated_by_x[x]
		var indices: Dictionary = group["indices"]
		if not indices.has(animated[j].y):
			var ys: Array = group["ys"]
			ys.append(animated[j].y)
			indices[animated[j].y] = j
	var x_keys: Array = animated_by_x.keys()
	x_keys.sort()
	for x: int in x_keys:
		var group: Dictionary = animated_by_x[x]
		var ys: Array = group["ys"]
		ys.sort()
	return {"x_keys": x_keys, "by_x": animated_by_x}


static func nearest_animated_index(animated: Array[Vector2i], target: Vector2i, x_keys: Array, animated_by_x: Dictionary) -> int:
	var low := 0
	var high := x_keys.size()
	while low < high:
		blend_comparisons += 1
		var middle := (low + high) / 2
		if int(x_keys[middle]) < target.x:
			low = middle + 1
		else:
			high = middle
	var left := low - 1
	var right := low
	var closest := 0
	var closest_distance := absi(animated[0].x - target.x) * 4 + absi(animated[0].y - target.y)
	blend_comparisons += 1
	while left >= 0 or right < x_keys.size():
		var left_distance := absi(int(x_keys[left]) - target.x) * 4 if left >= 0 else 1000000
		var right_distance := absi(int(x_keys[right]) - target.x) * 4 if right < x_keys.size() else 1000000
		if mini(left_distance, right_distance) > closest_distance:
			break
		var x_index: int
		if left_distance <= right_distance:
			x_index = left
			left -= 1
		else:
			x_index = right
			right += 1
		var group: Dictionary = animated_by_x[int(x_keys[x_index])]
		var ys: Array = group["ys"]
		var indices: Dictionary = group["indices"]
		var y_low := 0
		var y_high := ys.size()
		while y_low < y_high:
			blend_comparisons += 1
			var y_middle := (y_low + y_high) / 2
			if int(ys[y_middle]) < target.y:
				y_low = y_middle + 1
			else:
				y_high = y_middle
		for y_index: int in range(maxi(0, y_low - 1), mini(ys.size(), y_low + 1)):
			var y := int(ys[y_index])
			var candidate := int(indices[y])
			var distance := absi(animated[candidate].x - target.x) * 4 + absi(animated[candidate].y - target.y)
			blend_comparisons += 1
			if distance < closest_distance or (distance == closest_distance and candidate < closest):
				closest = candidate
				closest_distance = distance
	return closest


static func bridge_cells(from: Vector2i, to: Vector2i, solid_cells: Dictionary, allow_blocked_end: bool) -> Array[Vector2i]:
	var candidates: Array[Array] = []
	var horizontal_first: Array[Vector2i] = []
	var x_step := signi(to.x - from.x)
	if x_step != 0:
		for x: int in range(from.x + x_step, to.x + x_step, x_step):
			horizontal_first.append(Vector2i(x, from.y))
	var y_step := signi(to.y - from.y)
	if y_step != 0:
		for y: int in range(from.y + y_step, to.y + y_step, y_step):
			horizontal_first.append(Vector2i(to.x, y))
	if horizontal_first.is_empty() or horizontal_first[horizontal_first.size() - 1] != to:
		horizontal_first.append(to)
	candidates.append(horizontal_first)
	var vertical_first: Array[Vector2i] = []
	if y_step != 0:
		for y: int in range(from.y + y_step, to.y + y_step, y_step):
			vertical_first.append(Vector2i(from.x, y))
	if x_step != 0:
		for x: int in range(from.x + x_step, to.x + x_step, x_step):
			vertical_first.append(Vector2i(x, to.y))
	if vertical_first.is_empty() or vertical_first[vertical_first.size() - 1] != to:
		vertical_first.append(to)
	if vertical_first != horizontal_first:
		candidates.append(vertical_first)
	for path: Array in candidates:
		var clear := true
		for i: int in range(path.size()):
			var point: Vector2i = path[i]
			if allow_blocked_end and i == path.size() - 1:
				continue
			if blocked(solid_cells, point):
				clear = false
				break
		if clear:
			return path
	return []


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
