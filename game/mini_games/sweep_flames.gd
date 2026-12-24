extends RefCounted

# Sweep the flames: five flames in a row and a nozzle that sweeps back and forth above them. Hold B to spray
# and press A to turn the nozzle around. Spraying empties the tank, and the tank only refills while B is let
# go. The flames slowly grow back until they are fully out, so holding B for ever never puts them out.
# The panel owns the frame, the buttons and the pause; this file owns the rules and the drawing.
const FLAMES := 5
const START_HEIGHTS: Array[float] = [0.6, 0.8, 1.0, 0.9, 0.7]
const HEIGHT_JITTER := 0.08
const SWEEP_SPEED := 2.3
const SWEEP_RANGE := Vector2(-0.4, 4.4)
const REACH := 0.8
const POWER := 2.3
const DRAIN_RATE := 0.42
const REFILL_RATE := 0.6
const REFILL_NEEDED := 0.3
const REGROW_RATE := 0.05
const BAD_SECONDS := 0.5
const EASE_AFTER := 3
const GOOD_BURST := 0.05
# Once eased the spray reaches further, the tank lasts longer and the flames grow back more slowly.
const EASED_REACH := 1.1
const EASED_DRAIN := 0.3
const EASED_REGROW := 0.03
const BASE_Y := 35.0
const FLAME_X := 28.0
const FLAME_GAP := 23.0
const INK := Color(0.04, 0.06, 0.09)
const GOOD := Color(0.31, 0.86, 0.54)
const BAD := Color(1.0, 0.33, 0.25)
const LIGHT := Color(0.93, 0.96, 0.98)
const MID := Color(0.52, 0.58, 0.65)
const DIM := Color(0.29, 0.35, 0.41)
const CASE := Color(0.15, 0.19, 0.25)
const WATER := Color(0.29, 0.66, 1.0)
const SPRAY := Color(0.88, 0.94, 1.0, 0.8)
const FLAME_OUTER := Color(1.0, 0.42, 0.1)
const FLAME_INNER := Color(1.0, 0.82, 0.3)

var heights: Array[float] = []
var nozzle := 0.0
var direction := 1.0
var tank := 1.0
var dry := false
var spraying := false
var mistakes := 0
var eased := false
var done := false
var pressed_any := false
var bad_left := 0.0
var time := 0.0
# A button that was already down when the panel opened has to be let go of before it counts.
var _armed_b := false
var _burst_damage := 0.0
var _burst_on := false


# The same seed always gives the same flames and the same start for the nozzle.
func start(seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	heights = []
	for base: float in START_HEIGHTS:
		heights.append(minf(1.0, base + rng.randf_range(-HEIGHT_JITTER, HEIGHT_JITTER)))
	nozzle = rng.randf_range(0.0, float(FLAMES - 1))
	direction = 1.0 if rng.randf() < 0.5 else -1.0
	tank = 1.0
	dry = false
	spraying = false
	mistakes = 0
	eased = false
	done = false
	bad_left = 0.0
	time = 0.0
	_armed_b = false
	_burst_damage = 0.0
	_burst_on = false


func reach() -> float:
	return EASED_REACH if eased else REACH


func burning() -> int:
	var count := 0
	for h: float in heights:
		if h > 0.0:
			count += 1
	return count


# The flame the nozzle is over, or -1 when it is between flames and past the ends.
func flame_under() -> int:
	var at := roundi(nozzle)
	if at < 0 or at >= FLAMES or absf(float(at) - nozzle) > reach():
		return -1
	return at


# input: b_down sprays, a_pressed turns the nozzle around. Returns what happened, for sounds:
# flip, bolt (a flame went out), miss (the tank ran dry), done.
func step(delta: float, input: Dictionary) -> Array[String]:
	var events: Array[String] = []
	bad_left = maxf(0.0, bad_left - delta)
	if done:
		spraying = false
		return events
	var b_down: bool = input.get("b_down", false)
	_armed_b = _armed_b or not b_down or input.get("b_pressed", false)
	var hold := b_down and _armed_b
	if input.get("a_pressed", false):
		pressed_any = true
		direction = -direction
		events.append("flip")
	if hold:
		pressed_any = true
	time += delta
	nozzle += direction * SWEEP_SPEED * delta
	if nozzle > SWEEP_RANGE.y:
		nozzle = SWEEP_RANGE.y
		direction = -1.0
	elif nozzle < SWEEP_RANGE.x:
		nozzle = SWEEP_RANGE.x
		direction = 1.0
	spraying = hold and tank > 0.0 and not dry
	if spraying:
		_spray(delta, events)
	else:
		_rest(delta, hold)
	var regrow := EASED_REGROW if eased else REGROW_RATE
	for i: int in range(FLAMES):
		if heights[i] > 0.0:
			heights[i] = minf(1.0, heights[i] + regrow * delta)
	if burning() == 0:
		done = true
		spraying = false
		events.append("done")
	return events


func _spray(delta: float, events: Array[String]) -> void:
	_burst_on = true
	tank = maxf(0.0, tank - (EASED_DRAIN if eased else DRAIN_RATE) * delta)
	for i: int in range(FLAMES):
		var strength := 1.0 - absf(float(i) - nozzle) / reach()
		if strength <= 0.0 or heights[i] <= 0.0:
			continue
		var before := heights[i]
		heights[i] = maxf(0.0, before - strength * POWER * delta)
		_burst_damage += before - heights[i]
		if heights[i] <= 0.0:
			events.append("bolt")
	if tank <= 0.0 and burning() > 0:
		dry = true
		_burst_on = false
		_burst_damage = 0.0
		mistakes += 1
		bad_left = BAD_SECONDS
		events.append("miss")
		if mistakes >= EASE_AFTER:
			eased = true


# Not spraying: the tank refills only while B is up. A burst let go of with water left, that hit something, is a good one.
func _rest(delta: float, hold: bool) -> void:
	if _burst_on and not hold:
		_burst_on = false
		if _burst_damage >= GOOD_BURST:
			mistakes = 0
		_burst_damage = 0.0
	if hold:
		return
	tank = minf(1.0, tank + REFILL_RATE * delta)
	if tank > REFILL_NEEDED:
		dry = false


func edge() -> String:
	if bad_left > 0.0:
		return "bad"
	return "good" if done else ""


func shake() -> float:
	return bad_left / BAD_SECONDS


# What each big button shows and does right now. The positions and sizes never change.
func buttons() -> Dictionary:
	return {
		"a": {"icon": "turn", "enabled": not done, "hold": false, "ring": "", "fill": 0.0, "label": "Turn the nozzle around"},
		"b": {"icon": "spray", "enabled": not done and not dry, "hold": true, "ring": "" if dry or done else "inside", "fill": 0.0, "label": "Hold to spray"},
	}


# Only changes when a flame goes out, the tank runs dry or is ready again, so the web status is not repeated while the nozzle sweeps.
func summary() -> String:
	if done:
		return "All flames out"
	var tank_text := "Tank empty. Let go of B to refill" if dry else "Tank ready"
	var lit: Array[String] = []
	for i: int in range(FLAMES):
		if heights[i] > 0.0:
			lit.append(str(i + 1))
	return "%s. Flames burning: %s" % [tank_text, ", ".join(lit)]


func _flame_x(i: int) -> float:
	return FLAME_X + i * FLAME_GAP


func _draw_flame(c: CanvasItem, i: int, clock: float, reduced: bool) -> void:
	var x := _flame_x(i)
	var h := heights[i]
	if h <= 0.0:
		c.draw_rect(Rect2(x - 3.0, BASE_Y - 2.0, 6, 2), DIM)
		return
	var tall := 9.0 + h * 20.0
	if not reduced:
		tall += sin(clock * 5.0 + i * 2.0) * 1.2
	var half := 3.0 + h * 4.0
	c.draw_colored_polygon(PackedVector2Array([Vector2(x - half, BASE_Y), Vector2(x - half * 0.6, BASE_Y - tall * 0.55), Vector2(x, BASE_Y - tall), Vector2(x + half * 0.6, BASE_Y - tall * 0.55), Vector2(x + half, BASE_Y)]), FLAME_OUTER)
	c.draw_colored_polygon(PackedVector2Array([Vector2(x - half * 0.5, BASE_Y), Vector2(x, BASE_Y - tall * 0.6), Vector2(x + half * 0.5, BASE_Y)]), FLAME_INNER)


# Draws into a 160 x 46 plate; the buttons take the right edge.
func draw(c: CanvasItem, clock: float, reduced: bool) -> void:
	c.draw_rect(Rect2(18, BASE_Y, 112, 2), MID)
	for i: int in range(FLAMES):
		_draw_flame(c, i, clock, reduced)
	var x := FLAME_X + nozzle * FLAME_GAP
	if spraying:
		for k: int in range(9):
			var q := fposmod(clock * 4.0 + k * 0.37, 1.0) if not reduced else (k + 1) / 10.0
			c.draw_circle(Vector2(x + sin(k * 7.0) * q * 8.0, 6.0 + q * 27.0), 1.0 + q * 2.0, SPRAY)
	c.draw_rect(Rect2(x - 3.0, 2, 6, 5), LIGHT)
	c.draw_rect(Rect2(x - 1.5, 6, 3, 3), LIGHT if spraying else MID)
	# The tank is a tube that empties from the top; an empty one shows a cross as well as a red level.
	c.draw_rect(Rect2(4, 4, 8, 34), INK)
	c.draw_rect(Rect2(5, 5, 6, 32), CASE)
	c.draw_rect(Rect2(5, 5.0 + 32.0 * (1.0 - tank), 6, 32.0 * tank), BAD if dry else WATER)
	if dry:
		c.draw_line(Vector2(5, 5), Vector2(11, 37), LIGHT, 1.0)
		c.draw_line(Vector2(11, 5), Vector2(5, 37), LIGHT, 1.0)
