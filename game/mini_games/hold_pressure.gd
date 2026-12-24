extends RefCounted

# Hold the pressure: hold A to turn it up and B to turn it down. The needle drifts by itself; the bar fills
# while it is in the green and drains slowly outside it. Holding one button never keeps it there.
# The panel owns the frame, the buttons and the pause; this file owns the rules and the drawing.
const PUSH := 0.62
const FALL := 0.16
const SWAY := 0.2
const SWAY_RATE := 2.1
const START := 0.15
const ZONE := Vector2(0.55, 0.76)
const FILL_SECONDS := 2.4
const DRAIN_RATE := 0.15
const BAD_SECONDS := 0.5
const EASE_AFTER := 3
# Once eased the green is wider and the drift gentler.
const EASED_ZONE := Vector2(0.5, 0.8)
const EASED_SWAY := 0.12
const TICK_SECONDS := 0.45
const CENTER := Vector2(34, 35)
const RADIUS := 24.0
const INK := Color(0.04, 0.06, 0.09)
const GOOD := Color(0.31, 0.86, 0.54)
const WARN := Color(1.0, 0.72, 0.25)
const LIGHT := Color(0.93, 0.96, 0.98)
const DIM := Color(0.29, 0.35, 0.41)
const CASE := Color(0.2, 0.25, 0.31)
const WATER := Color(0.4, 0.7, 1.0)

var needle := START
var fill := 0.0
var slips := 0
var eased := false
var done := false
var pressed_any := false
var bad_left := 0.0
var time := 0.0
var _phase := 0.0
var _pegged := false
var _tick := 0.0
# A button that was already down when the panel opened has to be let go of before it counts.
var _armed_a := false
var _armed_b := false


# The same seed always gives the same drift.
func start(seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	_phase = rng.randf_range(0.0, 9.0)
	needle = START
	fill = 0.0
	slips = 0
	eased = false
	done = false
	bad_left = 0.0
	time = 0.0
	_pegged = false
	_tick = 0.0
	_armed_a = false
	_armed_b = false


func zone() -> Vector2:
	return EASED_ZONE if eased else ZONE


func in_zone() -> bool:
	var band := zone()
	return needle > band.x and needle < band.y


# input: a_down turns it up, b_down turns it down. Returns what happened, for sounds: tick, slip, done.
func step(delta: float, input: Dictionary) -> Array[String]:
	var events: Array[String] = []
	bad_left = maxf(0.0, bad_left - delta)
	if done:
		return events
	var a_down: bool = input.get("a_down", false)
	var b_down: bool = input.get("b_down", false)
	_armed_a = _armed_a or not a_down
	_armed_b = _armed_b or not b_down
	var up := a_down and _armed_a
	var down := b_down and _armed_b
	if up or down:
		pressed_any = true
	time += delta
	var sway := EASED_SWAY if eased else SWAY
	var push := (PUSH if up else 0.0) - (PUSH if down else 0.0)
	needle = clampf(needle + (push - FALL + sway * sin(time * SWAY_RATE + _phase)) * delta, 0.0, 1.0)
	_track_slips(events)
	if in_zone():
		fill = minf(1.0, fill + delta / FILL_SECONDS)
		_tick -= delta
		if _tick <= 0.0:
			_tick = TICK_SECONDS
			events.append("tick")
	else:
		fill = maxf(0.0, fill - delta * DRAIN_RATE)
		_tick = 0.0
	if fill >= 1.0:
		done = true
		events.append("done")
	return events


# Pinning the needle against either end is a slip; after three the green gets wider and the drift gentler.
func _track_slips(events: Array[String]) -> void:
	var at_end := needle <= 0.0 or needle >= 1.0
	if at_end and not _pegged:
		_pegged = true
		slips += 1
		bad_left = BAD_SECONDS
		events.append("slip")
		if slips >= EASE_AFTER:
			eased = true
	elif needle > 0.05 and needle < 0.95:
		_pegged = false


func edge() -> String:
	if bad_left > 0.0:
		return "bad"
	return "good" if done else ""


func shake() -> float:
	return bad_left / BAD_SECONDS


# What each big button shows and does right now. The positions and sizes never change.
func buttons() -> Dictionary:
	return {
		"a": {"icon": "up", "enabled": not done, "hold": true, "ring": "", "fill": 0.0, "label": "Hold to turn it up"},
		"b": {"icon": "down", "enabled": not done, "hold": true, "ring": "", "fill": 0.0, "label": "Hold to turn it down"},
	}


func summary() -> String:
	if done:
		return "Pressure held"
	var where := "in the green"
	if needle <= zone().x:
		where = "too low"
	elif needle >= zone().y:
		where = "too high"
	return "Needle %s. Bar %d percent full" % [where, roundi(fill * 10.0) * 10]


func _angle(value: float) -> float:
	return PI * (1.0 + value)


func _needle_tip(value: float, length: float) -> Vector2:
	return CENTER + Vector2(cos(_angle(value)), sin(_angle(value))) * length


# Draws into a 160 x 46 plate; the buttons take the right edge.
func draw(c: CanvasItem, clock: float, reduced: bool) -> void:
	var band := zone()
	var held := in_zone() or done
	c.draw_arc(CENTER, RADIUS, _angle(0.0), _angle(1.0), 40, INK, 9.0, true)
	c.draw_arc(CENTER, RADIUS, _angle(0.02), _angle(0.98), 40, DIM, 6.0, true)
	c.draw_arc(CENTER, RADIUS, _angle(band.x), _angle(band.y), 16, GOOD, 6.0, true)
	# Ticks at both ends of the green say where it is without color.
	for edge_value: float in [band.x, band.y]:
		c.draw_line(_needle_tip(edge_value, RADIUS - 5.0), _needle_tip(edge_value, RADIUS + 5.0), LIGHT, 1.0)
	c.draw_line(CENTER, _needle_tip(needle, RADIUS), INK, 4.0, true)
	c.draw_line(CENTER, _needle_tip(needle, RADIUS), LIGHT if held else WARN, 2.5 if held else 1.5, true)
	c.draw_circle(CENTER, 4.0, LIGHT)
	if held:
		c.draw_circle(_needle_tip(needle, RADIUS), 2.0, LIGHT)
	# The bar fills left to right; bubbles climb through it while it fills.
	c.draw_rect(Rect2(66, 12, 66, 22), INK)
	c.draw_rect(Rect2(68, 14, 62, 18), CASE)
	c.draw_rect(Rect2(68, 14, 62.0 * fill, 18), GOOD if done else WATER)
	for k: int in range(1, 4):
		c.draw_rect(Rect2(68.0 + 62.0 * k / 4.0 - 0.5, 14, 1, 18), Color(INK, 0.5))
	if in_zone() and not done and not reduced:
		for k: int in range(5):
			var x := fposmod(clock * 30.0 + k * 13.0, 60.0)
			if x < 62.0 * fill:
				c.draw_rect(Rect2(68.0 + x, 16.0 + k * 2.4, 4, 1), Color(0.75, 0.89, 1.0))
