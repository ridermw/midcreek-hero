extends RefCounted

# Balance the load: send each block to the left or the right of a beam and keep the two sides within three.
# The panel owns the frame, the buttons and the pause; this file owns the rules and the drawing.
const BLOCKS := 8
const MAX_GAP := 3
const BAD_SECONDS := 0.6
const EASE_AFTER := 3
const TILT_PER_BLOCK := 0.045
const TILT_RATE := 9.0
const CENTER := Vector2(67, 31)
const INK := Color(0.04, 0.06, 0.09)
const GOOD := Color(0.31, 0.86, 0.54)
const WARN := Color(1.0, 0.72, 0.25)
const LIGHT := Color(0.93, 0.96, 0.98)
const MID := Color(0.36, 0.42, 0.49)
const DIM := Color(0.29, 0.35, 0.41)
const NEXT := Color(0.45, 0.75, 1.0)

var queue: Array[int] = []
var left := 0
var right := 0
var placed := 0
var trips := 0
var eased := false
var done := false
var pressed_any := false
var bad_left := 0.0
var tilt := 0.0
var _seed := 0


# Blocks of one to three; the same seed always gives the same blocks. Once eased they are never bigger than two.
static func blocks(seed_value: int, easier := false) -> Array[int]:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var result: Array[int] = []
	for i: int in range(BLOCKS):
		result.append(rng.randi_range(1, 2 if easier else 3))
	return result


# Sending every block to the lighter side never leaves a gap of more than three, so a win always exists.
static func winnable(list: Array[int]) -> bool:
	var a := 0
	var b := 0
	for size: int in list:
		if a <= b:
			a += size
		else:
			b += size
		if absi(a - b) > MAX_GAP:
			return false
	return true


func start(seed_value: int) -> void:
	_seed = seed_value
	queue = blocks(seed_value)
	left = 0
	right = 0
	placed = 0
	trips = 0
	eased = false
	done = false
	bad_left = 0.0
	tilt = 0.0


func gap() -> int:
	return absi(left - right)


# input: a_pressed sends the next block right, b_pressed sends it left. A hold or no press does nothing.
# Returns what happened, for sounds: place, trip, done.
func step(delta: float, input: Dictionary) -> Array[String]:
	var events: Array[String] = []
	bad_left = maxf(0.0, bad_left - delta)
	var target := float(right - left) * TILT_PER_BLOCK
	tilt += (target - tilt) * minf(1.0, delta * TILT_RATE)
	if done:
		return events
	var to_right: bool = input.get("a_pressed", false)
	var to_left: bool = input.get("b_pressed", false)
	if not to_right and not to_left:
		return events
	pressed_any = true
	if to_right:
		right += queue[placed]
	else:
		left += queue[placed]
	placed += 1
	if gap() > MAX_GAP:
		_trip()
		events.append("trip")
	elif placed >= BLOCKS:
		done = true
		events.append("done")
	else:
		events.append("place")
	return events


# The blocks clear and the same ones come again; after three trips in a row they get smaller.
func _trip() -> void:
	trips += 1
	bad_left = BAD_SECONDS
	left = 0
	right = 0
	placed = 0
	if trips >= EASE_AFTER and not eased:
		eased = true
		queue = blocks(_seed, true)


func edge() -> String:
	if bad_left > 0.0:
		return "bad"
	return "good" if done else ""


func shake() -> float:
	return bad_left / BAD_SECONDS


# What each big button shows and does right now. The positions and sizes never change.
func buttons() -> Dictionary:
	return {
		"a": {"icon": "right", "enabled": not done, "ring": "", "fill": 0.0, "label": "Send the block right"},
		"b": {"icon": "left", "enabled": not done, "ring": "", "fill": 0.0, "label": "Send the block left"},
	}


func summary() -> String:
	if done:
		return "Balanced"
	return "Block %d of %d. Left %d, right %d. Next block is %d" % [placed + 1, BLOCKS, left, right, queue[placed]]


func _at(point: Vector2) -> Vector2:
	return CENTER + point.rotated(tilt)


func _quad(c: CanvasItem, origin: Vector2, size: Vector2, color: Color, hollow := false) -> void:
	var points := PackedVector2Array([
		_at(origin), _at(origin + Vector2(size.x, 0)), _at(origin + size), _at(origin + Vector2(0, size.y)),
	])
	if hollow:
		points.append(points[0])
		c.draw_polyline(points, color, 1.0)
	else:
		c.draw_colored_polygon(points, color)


# The load that comes next, above the beam and clear of the support.
func next_rects() -> Array[Rect2]:
	var rects: Array[Rect2] = []
	if placed >= BLOCKS or done:
		return rects
	var size: int = queue[placed]
	for k: int in range(size):
		rects.append(Rect2(CENTER.x - size * 3.2 + k * 6.4, 4, 5, 5))
	return rects


# Draws into a 160 x 46 plate; the buttons take the right edge.
func draw(c: CanvasItem, _time: float, _reduced: bool) -> void:
	_quad(c, Vector2(-58, -1.5), Vector2(116, 3), LIGHT)
	for side: Array in [[left, -40.0], [right, 40.0]]:
		var count: int = side[0]
		var x: float = side[1]
		_quad(c, Vector2(x - 15, -4), Vector2(30, 3), MID)
		var tight := gap() > MAX_GAP - 1
		for k: int in range(count):
			var origin := Vector2(x - 14 + (k % 6) * 4.8, -8 - floorf(k / 6.0) * 5.0)
			_quad(c, origin, Vector2(4, 4), WARN if tight else GOOD, tight)
	c.draw_colored_polygon(PackedVector2Array([CENTER, CENTER + Vector2(-7, 11), CENTER + Vector2(7, 11)]), MID)
	if placed < BLOCKS and not done:
		for rect: Rect2 in next_rects():
			c.draw_rect(rect, NEXT)
	for k: int in range(BLOCKS):
		c.draw_rect(Rect2(CENTER.x - 15.5 + k * 4, CENTER.y + 12, 3, 1.5), GOOD if k < placed else DIM)
