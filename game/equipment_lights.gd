extends Node2D

# Small status lights drawn over racks, cable ports, switches, work order
# machines and the exit door. They show condition only: a broken one is mostly
# dark with a single blinking light, a repair lights up from the bottom, and a
# working one shows many steady lights. The halo (halo.gd) shows what the
# player can use now, so these lights stay small and never cover it.

enum State { BROKEN, DIAGNOSE, REPAIRING, WORKING }

const RED := Color(1.0, 0.2, 0.17)
const AMBER := Color(1.0, 0.72, 0.15)
const WARM := Color(1.0, 0.88, 0.4)
const GREEN := Color(0.3, 1.0, 0.5)
const BLUE := Color(0.35, 0.72, 1.0)
const PULSE_COLOR := Color(0.75, 1.0, 0.85)
const PANEL_COLOR := Color(0.0, 0.02, 0.05, 0.4)
const BROKEN_PERIOD := 2.4
const BROKEN_ON := 0.6
const DIAGNOSE_PERIOD := 2.0
const DIAGNOSE_BLINKS: Array[Vector2] = [Vector2(0.0, 0.22), Vector2(0.4, 0.62)]
const FLICKER_STEP := 0.34
const FLICKERING := 3
const FLICKER_DIM := 0.25
const DIM_COLOR := Color(0.03, 0.05, 0.08, 0.75)
const PULSE_SECONDS := 0.45
const PULSE_SECONDS_REDUCED := 1.2
const PULSE_ALPHA := 0.7
const PULSE_ALPHA_REDUCED := 0.3
const OFF_ALPHA := 0.0
const STEADY_ALPHA := 0.9
const REDRAW_RATE := 20.0
const GLOW_SIZE := 14.0
const CORE_RADIUS := 0.2
const MARGIN := 64.0
const LAYOUTS := {
	"rack": {"cols": 2, "rows": 8, "origin": Vector2(-6, -16), "step": Vector2(12, -9), "area": Rect2(-16, -96, 32, 96)},
	"port": {"cols": 4, "rows": 1, "origin": Vector2(-9, -56), "step": Vector2(6, 0), "area": Rect2(-16, -72, 32, 32)},
	"switch": {"cols": 1, "rows": 3, "origin": Vector2(9, -14), "step": Vector2(0, -9), "area": Rect2(-16, -48, 32, 48)},
	"station": {"cols": 2, "rows": 3, "origin": Vector2(-5, -10), "step": Vector2(10, -10), "area": Rect2(-16, -48, 32, 48)},
}

var reduced_motion := false
var clock := 0.0
var level: Node2D
var _done: Dictionary = {}
var _finished_at: Dictionary = {}
var _slots: Dictionary = {}
var _working_colors: Dictionary = {}
var _baked: Dictionary = {}
var view_override := Rect2()
var _tick := -1
var _visible: Array = []
var _glow: Texture2D


# Alpha of a light at a distance from its centre, where 1.0 is the glow's edge.
static func glow_alpha(distance: float) -> float:
	var strength := clampf(1.0 - distance, 0.0, 1.0)
	return maxf(strength * strength * 0.6, 1.0 if distance < CORE_RADIUS else 0.0)


# All lights of a working object in one image, so a busy screen costs one draw per object.
static func bake_working(kind: String) -> ImageTexture:
	var area: Rect2 = LAYOUTS[kind]["area"]
	var bounds := area.grow(GLOW_SIZE)
	var image := Image.create(int(bounds.size.x), int(bounds.size.y), false, Image.FORMAT_RGBA8)
	for slot: int in range(slot_count(kind)):
		var color := working_color(slot, LAYOUTS[kind]["cols"])
		var center := slot_position(kind, slot) - bounds.position
		for y: int in range(int(center.y - GLOW_SIZE / 2.0) - 1, int(center.y + GLOW_SIZE / 2.0) + 2):
			for x: int in range(int(center.x - GLOW_SIZE / 2.0) - 1, int(center.x + GLOW_SIZE / 2.0) + 2):
				if x < 0 or y < 0 or x >= image.get_width() or y >= image.get_height():
					continue
				var alpha := glow_alpha(Vector2(x + 0.5, y + 0.5).distance_to(center) / (GLOW_SIZE / 2.0)) * STEADY_ALPHA
				var below := image.get_pixel(x, y)
				var out_alpha := alpha + below.a * (1.0 - alpha)
				if out_alpha > 0.0:
					var mixed := (color * alpha + below * below.a * (1.0 - alpha)) / out_alpha
					image.set_pixel(x, y, Color(mixed.r, mixed.g, mixed.b, out_alpha))
	return ImageTexture.create_from_image(image)


static func slot_count(kind: String) -> int:
	return int(LAYOUTS[kind]["cols"]) * int(LAYOUTS[kind]["rows"])


# Where a light sits, relative to the object's feet. Row 0 is the bottom row.
static func slot_position(kind: String, slot: int) -> Vector2:
	var layout: Dictionary = LAYOUTS[kind]
	var cols: int = layout["cols"]
	return layout["origin"] + Vector2((slot % cols) * layout["step"].x, (slot / cols) * layout["step"].y)


# A repeatable offset in [0, 1) so neighbours do not blink together.
static func phase_for(position: Vector2, extra: int = 0) -> float:
	var h := ((int(position.x) * 73856093) ^ (int(position.y) * 19349663) ^ (extra * 83492791)) & 0xFFFFFFFF
	h = ((h ^ (h >> 16)) * 0x85EBCA6B) & 0xFFFFFFFF
	h = ((h ^ (h >> 13)) * 0xC2B2AE35) & 0xFFFFFFFF
	h = h ^ (h >> 16)
	return float(h & 0xFFFF) / 65536.0


static func blink(time: float, phase: float, period: float, windows: Array) -> float:
	var local := fposmod(time + phase * period, period)
	for window: Vector2 in windows:
		if local >= window.x and local < window.y:
			return 1.0
	return OFF_ALPHA


# The lit lights for one state: an array of {slot, color, alpha}. Anything left out is dark.
static func lights(kind: String, state: int, progress: float, time: float, phase: float, reduced: bool) -> Array:
	var layout: Dictionary = LAYOUTS[kind]
	var cols: int = layout["cols"]
	var rows: int = layout["rows"]
	var count := cols * rows
	var result: Array = []
	if state == State.BROKEN:
		var alpha := STEADY_ALPHA if reduced else blink(time, phase, BROKEN_PERIOD, [Vector2(0.0, BROKEN_ON)])
		result.append({"slot": (rows - 1) * cols, "color": RED, "alpha": alpha})
	elif state == State.DIAGNOSE:
		var top := (rows - 1) * cols
		var alpha := STEADY_ALPHA if reduced else blink(time, phase, DIAGNOSE_PERIOD, DIAGNOSE_BLINKS)
		result.append({"slot": top + cols - 1, "color": AMBER, "alpha": alpha})
		if reduced and rows > 1:
			result.append({"slot": top + cols - 1 - cols, "color": AMBER, "alpha": alpha})
	elif state == State.REPAIRING:
		var exact := clampf(progress, 0.0, 1.0) * rows
		for slot: int in range(count):
			var row := slot / cols
			var alpha := clampf(exact - row, 0.0, 1.0)
			if alpha > 0.0:
				result.append({"slot": slot, "color": WARM, "alpha": alpha * STEADY_ALPHA})
	else:
		var flickering := flicker_slots(count, phase, reduced)
		var step := int(floor(time / FLICKER_STEP))
		for slot: int in range(count):
			result.append({"slot": slot, "color": working_color(slot, cols), "alpha": working_alpha(slot, flickering, step)})
	return result


static func flicker_slots(count: int, phase: float, reduced: bool) -> Array[int]:
	var found: Array[int] = []
	if not reduced:
		for j: int in range(FLICKERING):
			found.append((int(phase * count) + j * 5) % count)
	return found


static func working_color(slot: int, cols: int) -> Color:
	return GREEN if (slot / cols + slot % cols) % 2 == 0 else BLUE


static func working_alpha(slot: int, flickering: Array[int], step: int) -> float:
	if slot in flickering and absi(hash(Vector2i(step, slot))) % 3 == 0:
		return FLICKER_DIM
	return STEADY_ALPHA


static func pulse_alpha(since: float, reduced: bool) -> float:
	var length := PULSE_SECONDS_REDUCED if reduced else PULSE_SECONDS
	if since < 0.0 or since >= length:
		return 0.0
	var left := 1.0 - since / length
	return (PULSE_ALPHA_REDUCED * left) if reduced else PULSE_ALPHA * left * left


static func rack_state(rack: Node2D) -> Dictionary:
	if rack.done:
		return {"state": State.WORKING, "progress": 1.0}
	if rack.progress > 0.0:
		return {"state": State.REPAIRING, "progress": rack.progress}
	if rack.kind == "diagnose_repair" and not rack.diagnosed:
		return {"state": State.DIAGNOSE, "progress": 0.0}
	return {"state": State.BROKEN, "progress": 0.0}


static func port_state(port: Node2D) -> Dictionary:
	if port.done:
		return {"state": State.WORKING, "progress": 1.0}
	if port.state == "active":
		return {"state": State.REPAIRING, "progress": float(port.step) / 3.0}
	return {"state": State.BROKEN, "progress": 0.0}


static func switch_state(panel: Node2D) -> Dictionary:
	return {"state": State.WORKING if panel.on else State.BROKEN, "progress": 1.0 if panel.on else 0.0}


static func station_state(station: Node2D) -> Dictionary:
	var order = station.order
	if order.done:
		return {"state": State.WORKING, "progress": 1.0}
	var progress := station_progress(order)
	return {"state": State.REPAIRING if progress > 0.0 else State.BROKEN, "progress": progress}


static func station_progress(order) -> float:
	var saved: Dictionary = order.capture_state()
	if order.definition["type"] == "run_cable":
		return clampf(float(saved["next_point"]) / maxf(float(order.unit.point_count), 1.0), 0.0, 1.0)
	if order.definition["type"] == "assemble_rack":
		return float(saved["installed"].size()) / 3.0
	if order.definition["type"] == "extinguish_fire":
		return clampf(1.0 - float(saved["intensity"]) / order.unit.MAX_INTENSITY, 0.0, 1.0)
	if order.definition["type"] == "contain_leak":
		var stages := int(saved["valve_closed"]) + int(saved["seal_installed"])
		var draining := clampf(float(saved["drained_seconds"]) / order.unit.DRAIN_SECONDS, 0.0, 1.0)
		return (float(stages) + draining) / 3.0
	var flags := 0
	var lit := 0
	for value in saved.values():
		if value is bool:
			flags += 1
			if value:
				lit += 1
	return float(lit) / flags if flags > 0 else 0.0


func _ready() -> void:
	for kind: String in LAYOUTS:
		var positions := PackedVector2Array()
		var colors: Array[Color] = []
		for slot: int in range(slot_count(kind)):
			positions.append(slot_position(kind, slot))
			colors.append(working_color(slot, LAYOUTS[kind]["cols"]))
		_slots[kind] = positions
		_working_colors[kind] = colors
		_baked[kind] = bake_working(kind)
	var image := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	for y: int in range(16):
		for x: int in range(16):
			var distance := Vector2(x + 0.5 - 8.0, y + 0.5 - 8.0).length() / 8.0
			image.set_pixel(x, y, Color(1.0, 1.0, 1.0, glow_alpha(distance)))
	_glow = ImageTexture.create_from_image(image)


# Called after a respawn or restore so the restored lights show with no finish pulse.
func resync(source: Node2D) -> void:
	level = source
	_finished_at.clear()
	_done.clear()
	_visible = _entries(_view())
	for entry: Dictionary in _visible:
		_done[entry["key"]] = entry["state"]["state"] == State.WORKING


func refresh(source: Node2D, delta: float) -> void:
	level = source
	reduced_motion = level.hud.reduced_motion
	clock += delta
	_visible = _entries(_view())
	var seen: Dictionary = {}
	for entry: Dictionary in _visible:
		var working: bool = entry["state"]["state"] == State.WORKING
		if _done.has(entry["key"]) and working and not _done[entry["key"]]:
			_finished_at[entry["key"]] = clock
		seen[entry["key"]] = working
	_done = seen
	# The lights only change a few times a second, so most frames can reuse the last drawing.
	var tick := int(floor(clock * REDRAW_RATE))
	if tick != _tick or not _finished_at.is_empty():
		_tick = tick
		queue_redraw()
	_prune_pulses()


func _prune_pulses() -> void:
	var length := PULSE_SECONDS_REDUCED if reduced_motion else PULSE_SECONDS
	for key in _finished_at.keys():
		if clock - float(_finished_at[key]) >= length:
			_finished_at.erase(key)


func _view() -> Rect2:
	if view_override.has_area():
		return view_override
	var view := get_canvas_transform().affine_inverse() * get_viewport_rect()
	return view.grow(MARGIN)


# Only equipment near the screen is described, so far away racks cost nothing.
func _entries(view: Rect2) -> Array:
	var found: Array = []
	if level == null or level.entities.is_empty():
		return found
	for rack in level.entities["racks"]:
		if _near(view, rack.position):
			found.append({"key": rack.get_instance_id(), "kind": "rack", "state": rack_state(rack), "origin": rack.position, "phase": phase_for(rack.position)})
	for port in level.entities["ports"]:
		if _near(view, port.position):
			found.append({"key": port.get_instance_id(), "kind": "port", "state": port_state(port), "origin": port.position, "phase": phase_for(port.position)})
	for panel in level.entities["switches"]:
		if _near(view, panel.position):
			found.append({"key": panel.get_instance_id(), "kind": "switch", "state": switch_state(panel), "origin": panel.position, "phase": phase_for(panel.position)})
	for station in level.entities["work"]:
		var state := {}
		for i: int in range(station.sites.size()):
			if _near(view, station.sites[i]):
				if state.is_empty():
					state = station_state(station)
				found.append({"key": station.get_instance_id(), "kind": "station", "state": state, "origin": station.sites[i], "phase": phase_for(station.sites[i], i)})
	return found


func _near(view: Rect2, origin: Vector2) -> bool:
	return view.has_point(origin) or view.has_point(origin + Vector2(0, -48))


func _draw() -> void:
	if level == null or level.entities.is_empty():
		return
	for entry: Dictionary in _visible:
		_draw_equipment(entry, entry["origin"])
	var door = level.entities["exit"]
	if door != null and _view().has_point(door.position):
		_draw_exit(door)


func _draw_equipment(entry: Dictionary, origin: Vector2) -> void:
	var kind: String = entry["kind"]
	var state: int = entry["state"]["state"]
	var pulse: float = 0.0
	if _finished_at.has(entry["key"]):
		pulse = pulse_alpha(clock - float(_finished_at[entry["key"]]), reduced_motion)
	if state != State.WORKING:
		draw_rect(Rect2(origin + LAYOUTS[kind]["area"].position, LAYOUTS[kind]["area"].size), PANEL_COLOR)
	if pulse > 0.0:
		var area: Rect2 = LAYOUTS[kind]["area"]
		var center := origin + area.get_center()
		var size := area.size + Vector2(24, 24)
		draw_texture_rect(_glow, Rect2(center - size / 2.0, size), false, Color(PULSE_COLOR.r, PULSE_COLOR.g, PULSE_COLOR.b, pulse))
	if state == State.WORKING:
		_draw_working(kind, origin, entry["phase"])
		return
	for light: Dictionary in lights(kind, state, entry["state"]["progress"], clock, entry["phase"], reduced_motion):
		_draw_light(origin + _slots[kind][light["slot"]], light["color"], light["alpha"])


# Working equipment is the common, busy case: one baked image, with the few flickering lights dimmed on top.
func _draw_working(kind: String, origin: Vector2, phase: float) -> void:
	var positions: PackedVector2Array = _slots[kind]
	var area: Rect2 = LAYOUTS[kind]["area"]
	draw_texture(_baked[kind], origin + area.grow(GLOW_SIZE).position)
	if reduced_motion:
		return
	var flickering := flicker_slots(positions.size(), phase, reduced_motion)
	var step := int(floor(clock / FLICKER_STEP))
	var size := Vector2(GLOW_SIZE, GLOW_SIZE)
	for slot: int in flickering:
		if working_alpha(slot, flickering, step) < STEADY_ALPHA:
			draw_texture_rect(_glow, Rect2(origin + positions[slot] - size / 2.0, size), false, DIM_COLOR)


func _draw_light(at: Vector2, color: Color, alpha: float) -> void:
	if alpha <= 0.0:
		return
	draw_texture_rect(_glow, Rect2(at - Vector2(GLOW_SIZE, GLOW_SIZE) / 2.0, Vector2(GLOW_SIZE, GLOW_SIZE)), false, Color(color.r, color.g, color.b, alpha))


# The red lamp fades slowly while the door is shut; an open door has a steady green lamp and doorway glow.
func _draw_exit(door: Node2D) -> void:
	var lamp := door.position + Vector2(0, -86)
	if door.open:
		var size := Vector2(44, 84)
		draw_texture_rect(_glow, Rect2(door.position + Vector2(-size.x / 2.0, -size.y - 6.0), size), false, Color(GREEN.r, GREEN.g, GREEN.b, 0.35))
		_draw_light(lamp, GREEN, 1.0)
	else:
		var alpha := STEADY_ALPHA if reduced_motion else 0.65 + 0.3 * sin(TAU * clock / 3.0)
		_draw_light(lamp, RED, alpha)
