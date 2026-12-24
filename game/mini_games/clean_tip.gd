extends RefCounted

# Clean the tip: the end of a fiber cable, seen from the front, with dust and oil on it.
# A is the wet tool, which loosens oil. B is the dry tool, which lifts dust and anything loosened.
# Use them until it is clean, then a green ring sweeps round as the second look. The wrong tool does nothing, so it cannot be failed.
# The panel owns the frame, the buttons and the pause; this file owns the rules and the drawing.
const SPOTS := 6
const WIPE_SECONDS := 0.3
const LOOK_SECONDS := 0.6
const PER_WIPE := 2
const EASED_PER_WIPE := 3
const EASE_AFTER := 3
const CENTER := Vector2(42, 23)
const INK := Color(0.04, 0.06, 0.09)
const GOOD := Color(0.31, 0.86, 0.54)
const LIGHT := Color(0.93, 0.96, 0.98)
const OIL := Color(0.89, 0.63, 0.06)
const FILM := Color(0.47, 0.8, 1.0)
const WET_TOOL := Color(0.29, 0.66, 1.0)
const WET_TIP := Color(0.18, 0.44, 0.68)
const DRY_TIP := Color(0.58, 0.63, 0.69)

# Each spot is {kind: "oil", "dust" or "film", at: Vector2 from the middle of the tip, tilt: float}.
var spots: Array[Dictionary] = []
var tool := ""
var wipe_left := 0.0
var look := 0.0
var useless := 0
var eased := false
var done := false
var pressed_any := false


# Two or three patches of oil and the rest dust, at places that depend only on the seed.
func start(seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var oil := rng.randi_range(2, 3)
	spots.clear()
	for k: int in range(SPOTS):
		var angle := k * TAU / SPOTS + rng.randf_range(0.0, 0.5)
		var reach := rng.randf_range(4.0, 12.0)
		spots.append({
			"kind": "oil" if k % 2 == 0 and k / 2 < oil else "dust",
			"at": Vector2(cos(angle), sin(angle)) * reach,
			"tilt": rng.randf_range(0.0, 6.0),
		})
	tool = ""
	wipe_left = 0.0
	look = 0.0
	useless = 0
	eased = false
	done = false


func count(kind: String) -> int:
	return spots.filter(func(spot: Dictionary) -> bool: return spot["kind"] == kind).size()


func per_wipe() -> int:
	return EASED_PER_WIPE if eased else PER_WIPE


func looking() -> bool:
	return spots.is_empty() and not done


# input: a_pressed uses the wet tool, b_pressed the dry one. A hold or no press does nothing.
# Returns what happened, for sounds: move (a wipe that did nothing), repair, fixed.
func step(delta: float, input: Dictionary) -> Array[String]:
	var events: Array[String] = []
	if done:
		return events
	if wipe_left > 0.0:
		wipe_left = maxf(0.0, wipe_left - delta)
		if wipe_left <= 0.0:
			events.append(_finish_wipe())
		return events
	if spots.is_empty():
		look = minf(1.0, look + delta / LOOK_SECONDS)
		if look >= 1.0:
			done = true
			events.append("fixed")
		return events
	var wet: bool = input.get("a_pressed", false)
	var dry: bool = input.get("b_pressed", false)
	if wet or dry:
		pressed_any = true
		tool = "wet" if wet else "dry"
		wipe_left = WIPE_SECONDS
	return events


# The wet tool turns oil into film; the dry tool takes away dust and film. Oil is left alone by the dry tool.
func _finish_wipe() -> String:
	var left := per_wipe()
	var changed := 0
	if tool == "wet":
		for spot: Dictionary in spots:
			if left > 0 and spot["kind"] == "oil":
				spot["kind"] = "film"
				left -= 1
				changed += 1
	else:
		for i: int in range(spots.size() - 1, -1, -1):
			if left > 0 and spots[i]["kind"] != "oil":
				spots.remove_at(i)
				left -= 1
				changed += 1
	tool = ""
	if changed > 0:
		useless = 0
		return "repair"
	useless += 1
	if useless >= EASE_AFTER:
		eased = true
	return "move"


func edge() -> String:
	return "good" if looking() or done else ""


func shake() -> float:
	return 0.0


# What each big button shows and does right now. The positions and sizes never change.
func buttons() -> Dictionary:
	var active := not done and not looking()
	return {
		"a": {"icon": "wet", "enabled": active, "ring": "", "fill": 0.0, "label": "Wet tool, loosens oil"},
		"b": {"icon": "dry", "enabled": active, "ring": "", "fill": 0.0, "label": "Dry tool, lifts dust and loosened oil"},
	}


func summary() -> String:
	if done:
		return "Tip is clean"
	if looking():
		return "Tip is clean. Checking"
	return "Tip has %d oil, %d loosened and %d dust" % [count("oil"), count("film"), count("dust")]


func _blob(c: CanvasItem, at: Vector2, radius: Vector2, tilt: float, color: Color, filled := true) -> void:
	var points := PackedVector2Array()
	for k: int in range(13):
		var angle := TAU * k / 12.0
		var flat := Vector2(cos(angle) * radius.x, sin(angle) * radius.y).rotated(tilt)
		points.append(at + flat)
	if filled:
		c.draw_colored_polygon(points, color)
	else:
		c.draw_polyline(points, color, 1.2)


func _tool(c: CanvasItem, at: Vector2, wet: bool) -> void:
	c.draw_rect(Rect2(at.x - 3.5, at.y - 5, 7, 10), INK)
	c.draw_rect(Rect2(at.x - 2.5, at.y - 4, 5, 8), WET_TOOL if wet else LIGHT)
	c.draw_rect(Rect2(at.x + 3, at.y - 3, 17, 6), INK)
	c.draw_rect(Rect2(at.x + 3.5, at.y - 2, 16, 4), WET_TIP if wet else DRY_TIP)
	if wet:
		c.draw_circle(at + Vector2(11, 0), 1.4, Color.WHITE)


# Draws into a 160 x 46 plate; the buttons take the right edge.
func draw(c: CanvasItem, _time: float, reduced: bool) -> void:
	c.draw_circle(CENTER, 21.0, INK)
	c.draw_circle(CENTER, 19.5, Color(0.55, 0.6, 0.64))
	c.draw_circle(CENTER, 18.5, Color(0.67, 0.71, 0.75))
	c.draw_circle(CENTER, 6.5, Color(0.36, 0.42, 0.48))
	c.draw_circle(CENTER, 2.6, Color(1.0, 0.96, 0.78))
	for spot: Dictionary in spots:
		var at: Vector2 = CENTER + spot["at"]
		match spot["kind"]:
			"dust":
				c.draw_circle(at, 1.8, INK)
				c.draw_circle(at + Vector2(2.3, 1.5), 1.1, INK)
			"oil":
				_blob(c, at, Vector2(5, 3.4), spot["tilt"], OIL)
			"film":
				_blob(c, at, Vector2(5, 3.4), spot["tilt"], Color(FILM, 0.35))
				_blob(c, at, Vector2(5, 3.4), spot["tilt"], FILM, false)
	if looking() or done:
		var sweep := 1.0 if done else look
		c.draw_arc(CENTER, 20.0, -PI / 2.0, -PI / 2.0 + TAU * sweep, 48, GOOD, 2.0)
	var slide := 0.0
	if wipe_left > 0.0:
		slide = sin((1.0 - wipe_left / WIPE_SECONDS) * PI)
	var wiggle := 0.0 if reduced else sin((1.0 - wipe_left / WIPE_SECONDS) * 12.0) * 7.0 * slide
	var wet_used := tool == "wet"
	var dry_used := tool == "dry"
	_tool(c, Vector2(96.0 - (slide * 50.0 if wet_used else 0.0), 13.0 + (slide * 9.0 + wiggle if wet_used else 0.0)), true)
	_tool(c, Vector2(96.0 - (slide * 50.0 if dry_used else 0.0), 33.0 - (slide * 9.0 - wiggle if dry_used else 0.0)), false)
