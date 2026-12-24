extends RefCounted

# Reel it in: hold B to pull the plug toward the port, let go to ease off, A to give slack at once.
# The cable catches now and then and tightens fast, so holding B all the way always snaps it.
# The panel owns the frame, the buttons and the pause; this file owns the rules and the drawing.
const EASE_AFTER := 3
const EASED := 0.7
const SNAP_SECONDS := 0.5
const DONE_SECONDS := 0.3
const WARN := 0.55
const DANGER := 0.8
const INK := Color(0.04, 0.06, 0.09)
const GOOD := Color(0.31, 0.86, 0.54)
const BAD := Color(1.0, 0.33, 0.25)
const WARM := Color(0.98, 0.7, 0.15)
const COOL := Color(0.4, 0.7, 1.0)
const LIGHT := Color(0.93, 0.96, 0.98)
const DIM := Color(0.29, 0.35, 0.41)
const CASE := Color(0.2, 0.25, 0.31)
const PORT_X := 8.0
const ANCHOR_X := 128.0
const PLUG_FAR := 98.0
const CABLE_Y := 15.0
# One row per level: the hardest part of a try is the catch, which tightens faster and lasts longer later on.
# start: plug position at the start, pull: progress per second (free, caught),
# tight: tension per second while reeling (free, caught), ease: tension lost per second letting go,
# slack: tension lost per second with A, slip: progress lost per second letting go,
# first: seconds before the first catch, caught and free: seconds a catch and a gap between catches last (low, high).
const TIERS := {
	"03": {"start": 0.12, "pull": [0.33, 0.08], "tight": [0.34, 0.85], "ease": 0.8, "slack": 1.7, "slip": 0.03, "first": 1.3, "caught": [0.6, 1.0], "free": [1.1, 2.0]},
	"05": {"start": 0.1, "pull": [0.33, 0.08], "tight": [0.38, 0.95], "ease": 0.8, "slack": 1.7, "slip": 0.03, "first": 1.1, "caught": [0.7, 1.1], "free": [1.0, 1.8]},
}

var plug := 0.0
var tension := 0.0
var caught := false
var snaps := 0
var easier := false
var done := false
var pressed_any := false
var snap_left := 0.0
var done_left := 0.0
var tier: Dictionary = TIERS["03"]
var _rng := RandomNumberGenerator.new()
var _until_change := 0.0
var _tick := 0.0
var released_after_assistance := false


# A seed that depends only on the text, so every platform and every replay gets the same catches.
static func seed_for(level_name: String, task_id: String) -> int:
	var value := 17
	for byte: int in (level_name + "/" + task_id).to_utf8_buffer():
		value = (value * 31 + byte) & 0x7fffffff
	return value


# The same level and port always give the same catches.
func start(tier_name: String, seed_value: int) -> void:
	tier = TIERS.get(tier_name, TIERS["03"])
	_rng.seed = seed_value
	plug = tier["start"]
	tension = 0.0
	caught = false
	snaps = 0
	easier = false
	done = false
	snap_left = 0.0
	done_left = 0.0
	_until_change = tier["first"]
	_tick = 0.0
	released_after_assistance = false


# input: a_down, b_down. Returns what happened, for sounds: reel (a tick that speeds up with tension), snap, done.
func step(delta: float, input: Dictionary) -> Array[String]:
	var events: Array[String] = []
	snap_left = maxf(0.0, snap_left - delta)
	if done:
		done_left = maxf(0.0, done_left - delta)
		return events
	var a_down: bool = input.get("a_down", false)
	var b_down: bool = input.get("b_down", false)
	if a_down or b_down:
		pressed_any = true
	_until_change -= delta
	if _until_change < 0.0:
		caught = not caught
		var span: Array = tier["caught"] if caught else tier["free"]
		_until_change = _rng.randf_range(span[0], span[1])
	var soft := EASED if easier else 1.0
	var index := 1 if caught else 0
	if a_down:
		if easier:
			released_after_assistance = true
		tension -= tier["slack"] * delta
	elif b_down:
		if easier and not released_after_assistance:
			tension = maxf(0.0, tension)
			_tick = 0.0
		else:
			plug += tier["pull"][index] * (0.72 if easier else 1.0) * delta
			tension += tier["tight"][index] * soft * delta
			_tick -= delta
			if _tick <= 0.0:
				_tick = lerpf(0.32, 0.1, clampf(tension, 0.0, 1.0))
				events.append("reel")
	else:
		if easier:
			released_after_assistance = true
		tension -= tier["ease"] * delta
		plug -= tier["slip"] * delta
		_tick = 0.0
	tension = maxf(0.0, tension)
	plug = maxf(0.0, plug)
	if tension >= 1.0:
		_snap(events)
	elif plug >= 1.0:
		plug = 1.0
		done = true
		done_left = DONE_SECONDS
		snaps = 0
		events.append("done")
	return events


func _snap(events: Array[String]) -> void:
	plug = tier["start"]
	tension = 0.0
	snap_left = SNAP_SECONDS
	snaps += 1
	events.append("snap")
	if snaps >= EASE_AFTER:
		easier = true


func edge() -> String:
	if snap_left > 0.0:
		return "bad"
	if done:
		return "good"
	return ""


func shake() -> float:
	return maxf(snap_left / SNAP_SECONDS, clampf((tension - 0.75) / 0.25, 0.0, 1.0))


# What each big button shows and does right now. The positions and sizes never change.
func buttons() -> Dictionary:
	return {
		"a": {"icon": "slack", "enabled": not done, "ring": "", "fill": 0.0, "label": "Give slack"},
		"b": {"icon": "reel", "enabled": not done, "hold": true, "ring": "", "fill": clampf(tension, 0.0, 1.0), "label": "Hold to reel"},
	}


func summary() -> String:
	var word := "slack"
	if tension >= DANGER:
		word = "about to snap"
	elif tension >= WARN:
		word = "tight"
	return "Cable %s. Plug %d percent of the way in" % [word, roundi(plug * 10.0) * 10]


func tension_color() -> Color:
	if tension >= DANGER:
		return BAD
	return WARM if tension >= WARN else COOL


# The plug trembles when the cable is nearly tight; with reduced motion it stays still and the marks past the red line say the same.
func plug_jitter(time: float, reduced: bool) -> float:
	if reduced or done or tension < 0.75:
		return 0.0
	return sin(time * 70.0) * 1.2


# Draws into a 160 x 46 plate; the buttons take the right edge.
func draw(c: CanvasItem, time: float, reduced: bool) -> void:
	var color := GOOD if done else tension_color()
	var plug_x := lerpf(PLUG_FAR, PORT_X + 12.0, plug)
	var jitter := plug_jitter(time, reduced)
	# The port.
	c.draw_rect(Rect2(PORT_X - 3.0, 6.0, 15.0, 18.0), INK)
	c.draw_rect(Rect2(PORT_X - 2.0, 7.0, 13.0, 16.0), CASE)
	c.draw_rect(Rect2(PORT_X, 10.0, 8.0, 3.0), GOOD if done else DIM)
	c.draw_rect(Rect2(PORT_X, 16.0, 8.0, 3.0), GOOD if done else DIM)
	# The cable sags when slack and runs straight when tight; a caught cable shows a knot on its way.
	var sag := (1.0 - tension) * 22.0
	var start := Vector2(plug_x + 6.0, CABLE_Y + jitter)
	var end := Vector2(ANCHOR_X, 13.0)
	var points := PackedVector2Array()
	for i: int in range(17):
		var u := float(i) / 16.0
		var p := start.lerp(end, u)
		p.y += sag * 4.0 * u * (1.0 - u)
		points.append(p)
	c.draw_polyline(points, INK, 4.5 if tension >= DANGER else 4.0, true)
	c.draw_polyline(points, color, 2.5 if tension >= DANGER else 2.0, true)
	if caught and not done:
		var knot := points[8]
		c.draw_rect(Rect2(knot.x - 3.5, knot.y - 3.5, 7.0, 7.0), INK)
		c.draw_rect(Rect2(knot.x - 2.5, knot.y - 2.5, 5.0, 5.0), LIGHT)
	# The plug.
	c.draw_rect(Rect2(plug_x - 5.0, CABLE_Y - 4.0 + jitter, 12.0, 9.0), INK)
	c.draw_rect(Rect2(plug_x - 4.0, CABLE_Y - 3.0 + jitter, 10.0, 7.0), LIGHT)
	c.draw_rect(Rect2(plug_x - 7.0, CABLE_Y - 2.0 + jitter, 3.0, 2.0), WARM)
	c.draw_rect(Rect2(plug_x - 7.0, CABLE_Y + 1.0 + jitter, 3.0, 2.0), WARM)
	# The tightness gauge: its length, its notches and the steady marks past the red line say it without color.
	var width := 120.0
	c.draw_rect(Rect2(5.0, 36.0, width + 2.0, 6.0), INK)
	c.draw_rect(Rect2(6.0, 37.0, width, 4.0), CASE)
	c.draw_rect(Rect2(6.0, 37.0, width * clampf(tension, 0.0, 1.0), 4.0), color)
	for notch: float in [WARN, DANGER]:
		c.draw_rect(Rect2(6.0 + width * notch - 0.75, 34.0, 1.5, 8.0), LIGHT)
	if tension >= DANGER and not done:
		for k: int in range(3):
			c.draw_rect(Rect2(6.0 + width * DANGER + 4.0 + k * 7.0, 30.0, 4.0, 3.0), BAD)
