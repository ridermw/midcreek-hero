extends RefCounted

# Find the break: a pulse runs along a tester line. Small spikes are joints; the cable is broken where the line drops to the floor.
# B marks the point under the pulse, A sends a new pulse. Do it twice, a little faster the second time.
# The panel owns the frame, the buttons and the pause; this file owns the rules and the drawing.
const ROUNDS := 2
const SPEED := 0.42
const SPEED_STEP := 0.14
const EASED_SPEED := 0.8
const WINDOW := 0.05
const EASED_WINDOW := 0.075
const MARK_SECONDS := 0.55
const BAD_SECONDS := 0.35
# How many seconds of pulse travel before the mark window the near cue sounds.
const NEAR_SECONDS := 0.4
const EASE_AFTER := 3
const SPIKE := 0.012
const INK := Color(0.04, 0.06, 0.09)
const GOOD := Color(0.31, 0.86, 0.54)
const BAD := Color(1.0, 0.33, 0.25)
const LIGHT := Color(0.93, 0.96, 0.98)
const DIM := Color(0.29, 0.35, 0.41)
const SCREEN := Color(0.07, 0.17, 0.15)
const GRID := Color(0.12, 0.29, 0.25)
const TRAIL := Color(0.31, 0.86, 0.54, 0.38)
const LEFT := 8.0
const WIDTH := 118.0

var found := 0
var break_at := 0.7
var joints: Array[float] = []
var pulse := 0.0
var seen := 0.0
var near_sounded := false
var mark_left := 0.0
var bad_left := 0.0
var mistakes := 0
var eased := false
var done := false
var pressed_any := false
var _rng := RandomNumberGenerator.new()


# The same seed always puts the break and the joints in the same places.
func start(seed_value: int) -> void:
	_rng.seed = seed_value
	found = 0
	mistakes = 0
	eased = false
	done = false
	bad_left = 0.0
	_deal()


func _deal() -> void:
	break_at = _rng.randf_range(0.5, 0.9)
	joints = [_rng.randf_range(0.14, 0.22), _rng.randf_range(0.3, 0.42)]
	pulse = 0.0
	seen = 0.0
	near_sounded = false
	mark_left = 0.0


func speed() -> float:
	return (EASED_SPEED if eased else 1.0) * (SPEED + SPEED_STEP * found)


func window() -> float:
	return EASED_WINDOW if eased else WINDOW


# input: a_pressed sends a new pulse, b_pressed marks the break. A hold or no press does nothing.
# Returns what happened, for sounds: move, near (the pulse is about to reach the break), bad, repair, fixed.
func step(delta: float, input: Dictionary) -> Array[String]:
	var events: Array[String] = []
	bad_left = maxf(0.0, bad_left - delta)
	if done:
		return events
	if mark_left > 0.0:
		mark_left -= delta
		if mark_left <= 0.0:
			mark_left = 0.0
			found += 1
			if found >= ROUNDS:
				done = true
				events.append("fixed")
			else:
				_deal()
		return events
	pulse += delta * speed()
	if input.get("a_pressed", false):
		pressed_any = true
		pulse = 0.0
		events.append("move")
	if pulse > 1.05:
		pulse = 0.0
	if input.get("a_pressed", false) or pulse == 0.0:
		near_sounded = false
	if not near_sounded and pulse >= break_at - window() - NEAR_SECONDS * speed() and pulse <= break_at + window():
		near_sounded = true
		events.append("near")
	seen = maxf(seen, minf(1.0, pulse))
	if input.get("b_pressed", false):
		pressed_any = true
		if absf(pulse - break_at) <= window():
			mark_left = MARK_SECONDS
			mistakes = 0
			events.append("repair")
		else:
			bad_left = BAD_SECONDS
			mistakes += 1
			if mistakes >= EASE_AFTER:
				eased = true
			events.append("bad")
	return events


func edge() -> String:
	if mark_left > 0.0 or done:
		return "good"
	return "bad" if bad_left > 0.0 else ""


func shake() -> float:
	return bad_left / BAD_SECONDS


# What each big button shows and does right now. The positions and sizes never change.
func buttons() -> Dictionary:
	return {
		"a": {"icon": "pulse", "enabled": not done, "ring": "", "fill": 0.0, "label": "Send a new pulse"},
		"b": {"icon": "mark", "enabled": not done, "ring": "", "fill": 0.0, "label": "Mark the break"},
	}


func summary() -> String:
	if done:
		return "Break found"
	return "Test %d of %d" % [found + 1, ROUNDS]


# The height of the line at a point along it, in plate pixels: a slow slope, a spike and a step at each joint, then a spike and the floor at the break.
func line_y(x: float) -> float:
	var y := 9.0 + x * 13.0
	for joint: float in joints:
		if x > joint:
			y += 1.6
		if absf(x - joint) < SPIKE:
			y -= 8.0
	if absf(x - break_at) < SPIKE:
		y -= 9.0
	if x > break_at + SPIKE:
		y = 33.0 + sin(x * 190.0) * 1.2 + sin(x * 331.0)
	return y


func _trace(from: float, to: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	var x := from
	while x <= to:
		points.append(Vector2(LEFT + x * WIDTH, line_y(x)))
		x += 0.006
	points.append(Vector2(LEFT + to * WIDTH, line_y(to)))
	return points


# Draws into a 160 x 46 plate; the buttons take the right edge.
func draw(c: CanvasItem, _time: float, _reduced: bool) -> void:
	c.draw_rect(Rect2(5, 3, 124, 35), INK)
	c.draw_rect(Rect2(6, 4, 122, 33), SCREEN)
	for k: int in range(1, 6):
		c.draw_rect(Rect2(6 + k * 20.3, 4, 0.5, 33), GRID)
	for k: int in range(1, 4):
		c.draw_rect(Rect2(6, 4 + k * 8.2, 122, 0.5), GRID)
	if seen > 0.0:
		c.draw_polyline(_trace(0.0, seen), TRAIL, 1.2)
	var showing_break := mark_left > 0.0 or done
	if not done and pulse > 0.0 and not showing_break:
		var head := minf(1.0, pulse)
		c.draw_polyline(_trace(maxf(0.0, head - 0.22), head), GOOD, 2.0)
		var at := Vector2(LEFT + head * WIDTH, line_y(head))
		c.draw_rect(Rect2(at.x - 0.5, 4, 1, 33), Color(0.93, 0.96, 0.98, 0.45))
		c.draw_circle(at, 2.6, Color.WHITE)
	if showing_break:
		var x := LEFT + break_at * WIDTH
		c.draw_rect(Rect2(x - 0.7, 4, 1.6, 33), BAD)
		c.draw_circle(Vector2(x, 7), 3.4, BAD)
	if bad_left > 0.0:
		c.draw_line(Vector2(61, 9), Vector2(73, 21), BAD, 2.4)
		c.draw_line(Vector2(73, 9), Vector2(61, 21), BAD, 2.4)
	for k: int in range(ROUNDS):
		c.draw_rect(Rect2(60 + k * 8, 41, 6, 2.5), GOOD if k < found or done else DIM)
