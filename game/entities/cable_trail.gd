extends Node2D
## The loose cable paying out behind the hero during a cable job, plus the spool on his belt.
## It is only drawn: nothing collides with it. The hero lays a point every SPACING px of travel,
## each point drops to the floor below it, and walking back over the points winds them in.
## Only points that are still falling are simulated; resting cable costs nothing per frame.

const DrapedCable = preload("res://game/entities/draped_cable.gd")
const PIXEL := DrapedCable.PIXEL
const SPACING := 12.0
const REWIND := 6.0
const BELT := Vector2(0, -22)
const ANCHOR_LIFT := 40.0
const GRAVITY := 1600.0
const CHUNK := 12
const MAX_LAID := 40
const RESTORE_GAP := SPACING * 4.0
const SPOOL_SIZE := 16.0

var solids: Dictionary = {}
var art: RefCounted
var reduced_motion := false
var points: Array[Crumb] = []
var falling: Array[Crumb] = []
var spool_at := Vector2.ZERO
var spool_visible := false
var _chunks: Array[Node2D] = []
var _tip := Vector2.ZERO
var _spool: Node2D
var _dirty := {}


class Crumb:
	var origin := Vector2.ZERO
	var at := Vector2.ZERO
	var rest := Vector2.ZERO
	var speed := 0.0
	var index := 0


class Chunk:
	extends Node2D
	var cells: Array[Vector2i] = []

	func _draw() -> void:
		DrapedCable.paint(self, cells)


class Belt:
	extends Node2D
	var trail: Node2D

	func _draw() -> void:
		if trail.art == null:
			draw_rect(Rect2(-6, -6, 12, 12), Color8(6, 105, 208))
			return
		var texture: Texture2D = trail.art.texture("work", "spool")
		draw_texture_rect(texture, Rect2(-trail.SPOOL_SIZE / 2.0, -trail.SPOOL_SIZE / 2.0, trail.SPOOL_SIZE, trail.SPOOL_SIZE), false)


func _ready() -> void:
	_ensure_spool()


func _ensure_spool() -> void:
	if _spool != null:
		return
	_spool = Belt.new()
	_spool.trail = self
	_spool.z_index = 1
	_spool.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_spool.visible = false
	add_child(_spool)


func active() -> bool:
	return not points.is_empty()


func is_resting() -> bool:
	return falling.is_empty()


# Starts a loose cable fixed at `anchor_feet` (a cable point on the floor). A hero who is already far
# away, as after a respawn, gets the cable draped back to him instead of laid step by step.
func begin(anchor_feet: Vector2, feet: Vector2) -> void:
	clear()
	_ensure_spool()
	var anchor := anchor_feet + Vector2(0, -ANCHOR_LIFT)
	points.append(_point(anchor_feet, anchor, anchor))
	if anchor_feet.distance_to(feet) > RESTORE_GAP:
		var path := DrapedCable.drape(anchor, feet + BELT, solids)
		var step := int(SPACING / PIXEL)
		var i := step
		while i < path.size() - 1:
			var at := Vector2(path[i] * PIXEL)
			points.append(_point(at, at, at))
			i += step
	for i: int in range(points.size()):
		_mark(i)
	_tip = feet + BELT
	_flush()


func clear() -> void:
	points.clear()
	falling.clear()
	for chunk: Node2D in _chunks:
		chunk.queue_free()
	_chunks.clear()
	_dirty.clear()
	if _spool != null:
		_spool.visible = false
	spool_visible = false


func follow(feet: Vector2, facing: float, delta: float) -> void:
	if points.is_empty():
		return
	while points.size() > 1 and feet.distance_to(points[points.size() - 2].origin) <= REWIND:
		_pop()
	var laid := 0
	while laid < MAX_LAID and feet.distance_to(points[points.size() - 1].origin) >= SPACING:
		var last: Vector2 = points[points.size() - 1].origin
		_lay(last + (feet - last).normalized() * SPACING)
		laid += 1
	_fall(delta)
	var belt := feet + BELT
	if belt != _tip:
		_tip = belt
		_mark(points.size() - 1)
	_flush()
	spool_at = belt + Vector2(-facing * 7.0, 2.0)
	_spool.position = spool_at
	_spool.visible = true
	spool_visible = true


func _point(origin: Vector2, at: Vector2, rest: Vector2) -> Crumb:
	var crumb := Crumb.new()
	crumb.origin = origin
	crumb.at = at
	crumb.rest = rest
	crumb.index = points.size()
	return crumb


func _lay(origin: Vector2) -> void:
	var at := origin + BELT
	var rest := _drop(at)
	var point := _point(origin, at, rest)
	if reduced_motion or rest.y <= at.y:
		point.at = rest
	else:
		falling.append(point)
	points.append(point)
	_mark(points.size() - 1)


func _pop() -> void:
	var point: Crumb = points.pop_back()
	falling.erase(point)
	var index := points.size()
	_mark(index - 1)
	var chunk_count := index / CHUNK + 1
	while _chunks.size() > chunk_count:
		_chunks.pop_back().queue_free()


# The first position straight below `at` that rests on a solid, in whole cable blocks.
func _drop(at: Vector2) -> Vector2:
	var block := Vector2i(roundi(at.x / PIXEL), roundi(at.y / PIXEL))
	var limit := block.y + DrapedCable.MAX_DROP / PIXEL
	while block.y < limit and not DrapedCable.blocked(solids, block + Vector2i(0, 1)):
		block.y += 1
	return Vector2(block * PIXEL)


func _fall(delta: float) -> void:
	var landed: Array[Crumb] = []
	for point: Crumb in falling:
		point.speed += GRAVITY * delta
		point.at.y = minf(point.at.y + point.speed * delta, point.rest.y)
		if point.at.y >= point.rest.y:
			landed.append(point)
		_mark(point.index)
	for point: Crumb in landed:
		falling.erase(point)


func _mark(index: int) -> void:
	if index < 0:
		return
	_dirty[index / CHUNK] = true
	if index % CHUNK == 0 and index > 0:
		_dirty[index / CHUNK - 1] = true


func _flush() -> void:
	var count := (points.size() - 1) / CHUNK + 1
	while _chunks.size() < count:
		var chunk := Chunk.new()
		chunk.show_behind_parent = true
		add_child(chunk)
		_chunks.append(chunk)
	_dirty[count - 1] = true
	for index: int in _dirty:
		if index >= count:
			continue
		var chunk: Chunk = _chunks[index]
		chunk.cells = cells_for(_chunk_points(index, count))
		chunk.queue_redraw()
	_dirty.clear()


func _chunk_points(index: int, count: int) -> Array[Vector2]:
	var result: Array[Vector2] = []
	for i: int in range(index * CHUNK, mini(index * CHUNK + CHUNK, points.size() - 1) + 1):
		result.append(points[i].at)
	if index == count - 1:
		result.append(_tip)
	return result


# The whole loose cable as 2 px blocks, for tests and captures.
func all_cells() -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for chunk: Node2D in _chunks:
		result.append_array((chunk as Chunk).cells)
	return result


# Joins points with a right angle whose corner sits at the lower point's x and the higher point's y,
# so a cable stays on top of a ledge and drops down beside it rather than cutting the corner.
static func cells_for(line: Array[Vector2]) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var previous := Vector2i.ZERO
	for i: int in range(line.size()):
		var block := Vector2i(roundi(line[i].x / PIXEL), roundi(line[i].y / PIXEL))
		if i == 0:
			result.append(block)
		else:
			var corner := Vector2i(block.x if block.y > previous.y else previous.x, mini(block.y, previous.y))
			_walk(result, previous, corner)
			_walk(result, corner, block)
		previous = block
	return result


static func _walk(result: Array[Vector2i], from: Vector2i, to: Vector2i) -> void:
	var at := from
	while at != to:
		at += Vector2i(signi(to.x - at.x), signi(to.y - at.y))
		result.append(at)
