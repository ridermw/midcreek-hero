extends RefCounted

# Lock it down: three bolts, each with a marker going round it. Press B when the marker crosses the notch,
# and A flips the direction. Each bolt is a little faster than the last, a miss never undoes a finished
# bolt, and a miss costs a short moment, so pressing all the time does not help.
# The panel owns the frame, the buttons and the pause; this file owns the rules and the drawing.
const BOLTS := 3
const BASE_SPEED := 2.6
const SPEED_STEP := 0.7
const WINDOW := 0.36
const MISS_SECONDS := 0.3
const HIT_SECONDS := 0.2
const EASE_AFTER := 3
const EASED_WINDOW := 0.5
const EASED_SPEED := 0.8
const NOTCH_RANGE := Vector2(1.0, 5.0)
const NEAR_SECONDS := 0.4
const BOLT_Y := 23.0
const BOLT_X := 24.0
const BOLT_GAP := 42.0
const INK := Color(0.04, 0.06, 0.09)
const GOOD := Color(0.31, 0.86, 0.54)
const BAD := Color(1.0, 0.33, 0.25)
const LIGHT := Color(0.93, 0.96, 0.98)
const MID := Color(0.36, 0.42, 0.49)
const DIM := Color(0.29, 0.35, 0.41)
const CASE := Color(0.2, 0.25, 0.31)
const LOCKED := Color(0.12, 0.42, 0.28)

var notches: Array[float] = []
var bolt := 0
var angle := 0.0
var direction := 1.0
var misses := 0
var eased := false
var done := false
var pressed_any := false
var bad_left := 0.0
var hit_left := 0.0
var _near_sounded := false


# The same seed always puts the notches in the same places.
func start(seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	notches = []
	for i: int in range(BOLTS):
		notches.append(rng.randf_range(NOTCH_RANGE.x, NOTCH_RANGE.y))
	bolt = 0
	angle = 0.0
	direction = 1.0
	misses = 0
	eased = false
	done = false
	bad_left = 0.0
	hit_left = 0.0
	_near_sounded = false


func window() -> float:
	return EASED_WINDOW if eased else WINDOW


func speed() -> float:
	return (BASE_SPEED + bolt * SPEED_STEP) * (EASED_SPEED if eased else 1.0)


# How far the marker is from the notch of the bolt being turned, round the short way.
func distance() -> float:
	if bolt >= BOLTS:
		return PI
	var gap := absf(angle - notches[bolt])
	return minf(gap, TAU - gap)


# input: a_pressed flips the direction, b_pressed tightens. A hold or no press does nothing.
# Returns what happened, for sounds: flip, near, bolt, miss, done.
func step(delta: float, input: Dictionary) -> Array[String]:
	var events: Array[String] = []
	bad_left = maxf(0.0, bad_left - delta)
	hit_left = maxf(0.0, hit_left - delta)
	if done:
		return events
	angle = fposmod(angle + direction * speed() * delta, TAU)
	var flip: bool = input.get("a_pressed", false)
	var tighten: bool = input.get("b_pressed", false)
	if flip:
		pressed_any = true
		direction = -direction
		_near_sounded = false
		events.append("flip")
	var to_notch := fposmod(direction * (notches[bolt] - angle), TAU)
	var cue_distance := window() + NEAR_SECONDS * speed()
	if to_notch <= cue_distance:
		if not _near_sounded:
			_near_sounded = true
			events.append("near")
	else:
		_near_sounded = false
	if not tighten:
		return events
	pressed_any = true
	if bad_left > 0.0:
		return events
	if distance() <= window():
		bolt += 1
		_near_sounded = false
		misses = 0
		angle = 0.0
		hit_left = HIT_SECONDS
		if bolt >= BOLTS:
			done = true
			events.append("done")
		else:
			events.append("bolt")
	else:
		misses += 1
		bad_left = MISS_SECONDS
		events.append("miss")
		if misses >= EASE_AFTER:
			eased = true
	return events


func edge() -> String:
	if bad_left > 0.0:
		return "bad"
	return "good" if done else ""


func shake() -> float:
	return bad_left / MISS_SECONDS


# What each big button shows and does right now. The positions and sizes never change.
func buttons() -> Dictionary:
	return {
		"a": {"icon": "swap", "enabled": not done, "ring": "", "fill": 0.0, "label": "Flip the direction"},
		"b": {"icon": "stop", "enabled": not done, "ring": "", "fill": 0.0, "label": "Tighten the bolt"},
	}


func summary() -> String:
	if done:
		return "All three bolts tight"
	return "Bolt %d of %d. Press B when the marker crosses the notch" % [bolt + 1, BOLTS]


func _on_ring(center: Vector2, radius: float, value: float) -> Vector2:
	return center + Vector2(cos(value), sin(value)) * radius


# Draws into a 160 x 46 plate; the buttons take the right edge.
func draw(c: CanvasItem, _time: float, _reduced: bool) -> void:
	for k: int in range(BOLTS):
		var center := Vector2(BOLT_X + k * BOLT_GAP, BOLT_Y)
		var tight := k < bolt or done
		c.draw_circle(center, 17.0, INK)
		c.draw_circle(center, 15.5, LOCKED if tight else CASE)
		var ring := GOOD if (tight or k == bolt) else DIM
		if tight:
			c.draw_arc(center, 13.0, 0.0, TAU, 32, ring, 4.5, true)
		else:
			var at: float = notches[k]
			var span := window()
			c.draw_arc(center, 13.0, at - span, at + span, 12, ring, 4.5, true)
		# The hex head is solid and bright once it is tight.
		var hex := PackedVector2Array()
		for q: int in range(6):
			hex.append(center + Vector2(cos(q * PI / 3.0), sin(q * PI / 3.0)) * 7.0)
		c.draw_colored_polygon(hex, GOOD if tight else MID)
		if k == bolt and not done:
			var marker := _on_ring(center, 13.0, angle)
			c.draw_circle(marker, 3.8, INK)
			c.draw_circle(marker, 3.0, BAD if bad_left > 0.0 else LIGHT)
		elif not tight:
			c.draw_line(center + Vector2(-3, 0), center + Vector2(3, 0), INK, 1.0)
