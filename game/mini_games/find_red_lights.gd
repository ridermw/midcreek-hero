extends RefCounted

# Find the red lights: choose a rack, then the blade with a blinking red light, and repair it.
# The panel owns the frame, the buttons and the pause; this file owns the rules and the drawing.
const RACKS := 6
const BLADES := 5
const HOLD_SECONDS := 0.38
const REPAIR_SECONDS := 0.3
const BAD_SECONDS := 0.35
const FIXED_SECONDS := 0.12
const EASE_AFTER := 3
const BLINK_SECONDS := 0.8
const INK := Color(0.04, 0.06, 0.09)
const GOOD := Color(0.31, 0.86, 0.54)
const BAD := Color(1.0, 0.33, 0.25)
const LIGHT := Color(0.93, 0.96, 0.98)
const DIM := Color(0.29, 0.35, 0.41)
const CASE := Color(0.2, 0.25, 0.31)

var faults: Array[Vector2i] = []
var rack := 0
var blade := 0
var inside := false
var mistakes := 0
var wrong := Vector2i(-1, -1)
var bad_left := 0.0
var fixed_left := 0.0
var repair_left := 0.0
var repairing := Vector2i(-1, -1)
var done := false
var pressed_any := false
var _armed := false
var _hold := 0.0
var _hold_done := false


# One to three faults, never the same blade twice; the same seed always gives the same job.
static func layout(seed_value: int) -> Array[Vector2i]:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var result: Array[Vector2i] = []
	var count := rng.randi_range(1, 3)
	while result.size() < count:
		var fault := Vector2i(rng.randi_range(0, RACKS - 1), rng.randi_range(0, BLADES - 1))
		if fault not in result:
			result.append(fault)
	return result


func start(remaining: Array) -> void:
	faults.assign(remaining)
	rack = 0
	blade = 0
	inside = false
	mistakes = 0
	wrong = Vector2i(-1, -1)
	bad_left = 0.0
	fixed_left = 0.0
	repair_left = 0.0
	repairing = Vector2i(-1, -1)
	done = faults.is_empty()
	_armed = false
	_hold = 0.0
	_hold_done = false


func is_repairing() -> bool:
	return repair_left > 0.0


func fault_here() -> bool:
	return Vector2i(rack, blade) in faults


func faults_in(rack_index: int) -> int:
	return faults.filter(func(f: Vector2i) -> bool: return f.x == rack_index).size()


func hold_progress() -> float:
	return clampf(_hold / HOLD_SECONDS, 0.0, 1.0) if _armed and not _hold_done else 0.0


# input: a_down, a_pressed, a_released, b_pressed. A tap acts on release, so a hold never also moves the choice.
# Returns what happened, for sounds: move, enter, exit, repair, fixed, bad, done.
func step(delta: float, input: Dictionary) -> Array[String]:
	var events: Array[String] = []
	bad_left = maxf(0.0, bad_left - delta)
	fixed_left = maxf(0.0, fixed_left - delta)
	if bad_left <= 0.0:
		wrong = Vector2i(-1, -1)
	if done:
		return events
	if repair_left > 0.0:
		_armed = false
		_hold = 0.0
		repair_left -= delta
		if repair_left <= 0.0:
			repair_left = 0.0
			_finish_repair(events)
		return events
	if input.get("a_pressed", false) or input.get("b_pressed", false):
		pressed_any = true
	if input.get("a_pressed", false):
		_armed = true
		_hold = 0.0
		_hold_done = false
	if _armed and not _hold_done and input.get("a_down", false):
		_hold += delta
		if _hold >= HOLD_SECONDS:
			_hold_done = true
			inside = not inside
			blade = 0
			events.append("enter" if inside else "exit")
	if input.get("a_released", false):
		if _armed and not _hold_done:
			if inside:
				blade = (blade + 1) % BLADES
			else:
				rack = (rack + 1) % RACKS
			events.append("move")
		_armed = false
		_hold = 0.0
	elif not input.get("a_down", false) and not input.get("a_pressed", false):
		_armed = false
		_hold = 0.0
	if input.get("b_pressed", false):
		if not inside:
			inside = true
			blade = 0
			events.append("enter")
		elif fault_here():
			repairing = Vector2i(rack, blade)
			repair_left = REPAIR_SECONDS
			events.append("repair")
		else:
			_mistake(events)
	return events


func _finish_repair(events: Array[String]) -> void:
	faults.erase(repairing)
	repairing = Vector2i(-1, -1)
	mistakes = 0
	fixed_left = FIXED_SECONDS
	events.append("fixed")
	if faults.is_empty():
		done = true
		events.append("done")
	elif faults_in(rack) == 0:
		inside = false
		events.append("exit")


func _mistake(events: Array[String]) -> void:
	wrong = Vector2i(rack, blade)
	bad_left = BAD_SECONDS
	mistakes += 1
	events.append("bad")
	if mistakes >= EASE_AFTER:
		# A little easier: the choice moves to a blade that really is blinking.
		mistakes = 0
		var found := false
		for i: int in range(1, BLADES + 1):
			var next := (blade + i) % BLADES
			if Vector2i(rack, next) in faults:
				blade = next
				found = true
				break
		if not found and not faults.is_empty():
			rack = faults[0].x
			blade = faults[0].y


func edge() -> String:
	if bad_left > 0.0:
		return "bad"
	if fixed_left > 0.0 or done:
		return "good"
	return ""


func shake() -> float:
	return bad_left / BAD_SECONDS


# What each big button shows and does right now. The positions and sizes never change.
func buttons() -> Dictionary:
	if repair_left > 0.0:
		return {
			"a": {"icon": "dot", "enabled": false, "ring": "", "fill": 0.0, "label": "Nothing to do"},
			"b": {"icon": "wrench", "enabled": true, "ring": "", "fill": 0.0, "label": "Repairing"},
		}
	if inside:
		return {
			"a": {"icon": "down", "enabled": true, "ring": "extra", "fill": hold_progress(), "label": "Next blade, hold to go back"},
			"b": {"icon": "wrench", "enabled": true, "ring": "", "fill": 0.0, "label": "Repair"},
		}
	return {
		"a": {"icon": "next", "enabled": true, "ring": "extra", "fill": hold_progress(), "label": "Next rack, hold to switch"},
		"b": {"icon": "magnifier", "enabled": true, "ring": "", "fill": 0.0, "label": "Open rack"},
	}


func summary() -> String:
	var left := faults.size()
	var lights := "red light" if left == 1 else "red lights"
	if inside:
		return "Rack %d, blade %d of %d. %d %s left" % [rack + 1, blade + 1, BLADES, left, lights]
	return "Rack %d of %d. %d %s left" % [rack + 1, RACKS, left, lights]


func _lamp(time: float, steady: bool, r: int, b: int, k: int) -> Color:
	var fault := Vector2i(r, b)
	if fault == repairing and repair_left > 0.0:
		return GOOD if float(k) < 3.0 * (1.0 - repair_left / REPAIR_SECONDS) else CASE
	if fault in faults:
		if k != 0:
			return CASE
		var on := steady or fposmod(time, BLINK_SECONDS) < BLINK_SECONDS * 0.52
		return BAD if on else Color(0.36, 0.12, 0.11)
	if steady or sin(time * (3.0 + k) + r * 9.0 + b * 4.0 + k * 2.0) > -0.3:
		return GOOD
	return Color(0.12, 0.42, 0.28)


# Draws into a 160 x 46 plate; the buttons take the right edge.
func draw(c: CanvasItem, time: float, reduced: bool) -> void:
	for r: int in range(RACKS):
		var x := 4.0 + r * 11.0
		var here := r == rack
		var faded := 0.45 if inside and not here else 1.0
		c.draw_rect(Rect2(x, 6, 9, 30), Color(INK, faded))
		c.draw_rect(Rect2(x + 0.5, 6.5, 8, 29), Color(CASE, faded))
		for b: int in range(BLADES):
			c.draw_rect(Rect2(x + 1.5, 8 + b * 5.6, 3, 3), Color(INK, faded))
			c.draw_rect(Rect2(x + 5, 8 + b * 5.6, 3, 3), Color(_lamp(time, reduced, r, b, 0), faded))
		if here:
			c.draw_rect(Rect2(x - 0.5, 38.5, 10, 2.5), DIM if inside else LIGHT)
	c.draw_rect(Rect2(74, 2, 58, 42), INK)
	c.draw_rect(Rect2(75, 3, 56, 40), Color(0.36, 0.42, 0.49))
	for b: int in range(BLADES):
		var y := 4.5 + b * 7.6
		var me := inside and b == blade
		var o := (-4.0 if repair_left > 0.0 else -1.5) if me else 0.0
		c.draw_rect(Rect2(79 + o, y, 48, 6.6), INK)
		c.draw_rect(Rect2(79.5 + o, y + 0.5, 47, 5.6), Color(0.3, 0.37, 0.45) if me else CASE)
		for k: int in range(5):
			c.draw_rect(Rect2(83 + o + k * 4.5, y + 2, 3, 2.6), INK)
		for k: int in range(3):
			c.draw_rect(Rect2(109 + o + k * 5.5, y + 1.6, 3 if k > 0 else 4, 3.4), _lamp(time, reduced, rack, b, k))
		if me:
			var frame := BAD if wrong == Vector2i(rack, b) else (GOOD if repair_left > 0.0 else LIGHT)
			c.draw_rect(Rect2(78.5 + o, y - 0.4, 49, 7.4), frame, false, 1.3)
