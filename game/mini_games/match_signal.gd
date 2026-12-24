extends RefCounted

# Match the signal: a faint wave and a bright one. A changes how tall the bright wave is, B changes how close together it is.
# Cover the faint one and hold it for a moment. Do it twice.
# The panel owns the frame, the buttons and the pause; this file owns the rules and the drawing.
const ROUNDS := 2
const SPACINGS := 4
const HEIGHTS := 3
const HOLD_SECONDS := 0.7
const EASED_HOLD_SECONDS := 0.4
const HIT_SECONDS := 0.2
const EASE_AFTER := 3
const INK := Color(0.04, 0.06, 0.09)
const GOOD := Color(0.31, 0.86, 0.54)
const WARM := Color(0.98, 0.7, 0.15)
const DIM := Color(0.29, 0.35, 0.41)
const SCREEN := Color(0.09, 0.19, 0.23)
const FAINT := Color(0.93, 0.96, 0.98, 0.42)

var target_spacing := 1
var target_height := 1
var spacing := 0
var height := 0
var held := 0.0
var found := 0
var hit_left := 0.0
var wasted := 0
var eased := false
var done := false
var pressed_any := false
var _rng := RandomNumberGenerator.new()


# The same seed always asks for the same waves.
func start(seed_value: int) -> void:
	_rng.seed = seed_value
	target_spacing = _rng.randi_range(1, SPACINGS - 1)
	target_height = _rng.randi_range(1, HEIGHTS - 1)
	spacing = 0
	height = 0
	held = 0.0
	found = 0
	hit_left = 0.0
	wasted = 0
	eased = false
	done = false


func matched() -> bool:
	return spacing == target_spacing and height == target_height


func hold_seconds() -> float:
	return EASED_HOLD_SECONDS if eased else HOLD_SECONDS


# input: a_pressed changes the height, b_pressed changes the spacing. A hold or no press does nothing.
# Returns what happened, for sounds: move, repair, fixed.
func step(delta: float, input: Dictionary) -> Array[String]:
	var events: Array[String] = []
	hit_left = maxf(0.0, hit_left - delta)
	if done:
		return events
	if input.get("a_pressed", false):
		pressed_any = true
		_change(height == target_height)
		height = (height + 1) % HEIGHTS
		events.append("move")
	if input.get("b_pressed", false):
		pressed_any = true
		_change(spacing == target_spacing)
		spacing = (spacing + 1) % SPACINGS
		events.append("move")
	if not matched():
		held = 0.0
		return events
	held += delta
	if held >= hold_seconds():
		held = 0.0
		hit_left = HIT_SECONDS
		wasted = 0
		found += 1
		if found >= ROUNDS:
			done = true
			events.append("fixed")
		else:
			target_spacing = (spacing + 1 + _rng.randi_range(0, SPACINGS - 2)) % SPACINGS
			target_height = (height + 1 + _rng.randi_range(0, HEIGHTS - 2)) % HEIGHTS
			events.append("repair")
	return events


# Turning a setting that was already right is a mistake; three before a hold completes make the hold shorter.
func _change(was_right: bool) -> void:
	if not was_right:
		return
	wasted += 1
	if wasted >= EASE_AFTER:
		eased = true


func edge() -> String:
	return "good" if done or hit_left > 0.0 else ""


func shake() -> float:
	return 0.0


# What each big button shows and does right now. The positions and sizes never change.
func buttons() -> Dictionary:
	return {
		"a": {"icon": "tall", "enabled": not done, "ring": "", "fill": 0.0, "label": "Change the height"},
		"b": {"icon": "wide", "enabled": not done, "ring": "", "fill": 0.0, "label": "Change the spacing"},
	}


func summary() -> String:
	if done:
		return "Signal matched"
	var word := "Covering the faint wave" if matched() else "Not covering the faint wave"
	return "Match %d of %d. %s" % [found + 1, ROUNDS, word]


func _wave(c: CanvasItem, wave_spacing: int, wave_height: int, phase: float, color: Color, width: float) -> void:
	var points := PackedVector2Array()
	var x := 0.0
	while x <= 120.0:
		points.append(Vector2(7.0 + x, 20.5 + sin(x * (0.09 + wave_spacing * 0.075) + phase) * (4.0 + wave_height * 4.6)))
		x += 1.5
	c.draw_polyline(points, color, width)


# Draws into a 160 x 46 plate; the buttons take the right edge. Reduced motion holds the waves still.
func draw(c: CanvasItem, time: float, reduced: bool) -> void:
	c.draw_rect(Rect2(5, 4, 124, 33), INK)
	c.draw_rect(Rect2(6, 5, 122, 31), SCREEN)
	var phase := 0.0 if reduced else time * 3.0
	_wave(c, target_spacing, target_height, phase, FAINT, 5.0)
	_wave(c, spacing, height, phase, GOOD if matched() or done else WARM, 2.0)
	for k: int in range(ROUNDS):
		c.draw_rect(Rect2(60 + k * 8, 40, 6, 2.5), GOOD if k < found else DIM)
