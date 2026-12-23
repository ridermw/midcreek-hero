extends Node2D

# A soft halo behind every object the player can use now. The one object the
# action button would use from where the hero stands gets a brighter, faster
# pulse. Halos say "usable" only, so they never depend on a work order's
# sequence. Hazards and finished or unusable objects never get one.

const Health = preload("res://game/health.gd")
const USABLE := 1
const TARGET := 2
const USABLE_ALPHA := 0.45
const USABLE_FADE := 0.1
const USABLE_PERIOD := 3.0
const TARGET_ALPHA := 0.9
const TARGET_PULSE := 0.1
const TARGET_PERIOD := 0.9
const TARGET_STILL_ALPHA := 1.0
const USABLE_COLOR := Color(0.7, 0.9, 1.0)
const TARGET_COLOR := Color(1.0, 0.97, 0.8)
const PAD := 9.0
const TARGET_GROW := 4.0
const LAYERS := 4
const SITE_ASSETS := {
	"assemble_rack": ["work", "chassis"], "restore_cooling": ["work", "valve"], "contain_leak": ["work", "valve"],
	"extinguish_fire": ["work", "extinguisher"],
}
const RESOURCE_GROUPS := {"psu": "props", "dimm": "props"}

var reduced_motion := false
var clock := 0.0
var marks: Array = []


static func alpha(strength: int, time: float, reduced: bool) -> float:
	if strength == TARGET:
		if reduced:
			return TARGET_STILL_ALPHA
		return TARGET_ALPHA + TARGET_PULSE * (0.5 + 0.5 * sin(TAU * time / TARGET_PERIOD))
	if strength == USABLE:
		return USABLE_ALPHA if reduced else USABLE_ALPHA + USABLE_FADE * sin(TAU * time / USABLE_PERIOD)
	return 0.0


static func pad_for(strength: int, time: float, reduced: bool) -> float:
	if strength == TARGET and not reduced:
		return PAD + TARGET_GROW * (0.5 + 0.5 * sin(TAU * time / TARGET_PERIOD))
	return PAD


static func collect(level: Node2D) -> Array:
	if level.explore or level.completed or level.player.dead:
		return []
	var result: Array = []
	var feet: Vector2 = level.player.position
	var carrying: bool = not level.carried_part.is_empty() or not level.work_inventory.carried.is_empty()
	var target = _target(level, feet)
	for part in level.entities["parts"]:
		if not part.taken and not carrying:
			result.append({"node": part, "rect": Rect2(part.position + Vector2(-16, -26), Vector2(32, 26)), "strength": USABLE})
	for pickup in level.entities["coolant"]:
		if not pickup.taken and level.health.segments > 0 and level.health.segments < Health.MAX_SEGMENTS:
			result.append({"node": pickup, "rect": Rect2(pickup.position + Vector2(-8, -16), Vector2(16, 16)), "strength": USABLE})
	for source in level.entities["work_resources"]:
		if source.available() and level.carried_part.is_empty():
			var size := _size(level, "props" if source.order.definition["resources"][source.index]["kind"] in RESOURCE_GROUPS else "work", source.order.definition["resources"][source.index]["kind"], Vector2(24, 24))
			result.append({"node": source, "rect": Rect2(source.position + Vector2(-size.x / 2.0, -size.y), size), "strength": TARGET if target != null and target["node"] == source else USABLE})
	for rack in level.entities["racks"]:
		if not rack.done and (rack.kind != "fetch" or level.carried_part == rack.task_id):
			result.append({"node": rack, "rect": Rect2(rack.position + Vector2(-20, -96), Vector2(40, 96)), "strength": TARGET if target != null and target["node"] == rack else USABLE})
	for port in level.entities["ports"]:
		if not port.done:
			result.append({"node": port, "rect": Rect2(port.position + Vector2(-16, -72), Vector2(32, 32)), "strength": TARGET if target != null and target["node"] == port else USABLE})
	for panel in level.entities["switches"]:
		if not panel.on and not level.tasks.is_done(panel.task_id):
			result.append({"node": panel, "rect": Rect2(panel.position + Vector2(-16, -48), Vector2(32, 48)), "strength": TARGET if target != null and target["node"] == panel else USABLE})
	for station in level.entities["work"]:
		if station.order.done:
			continue
		var asset: Array = SITE_ASSETS.get(station.order.definition["type"], ["tiles", "switch-off"])
		var size := _size(level, asset[0], asset[1], Vector2(32, 48))
		for i: int in range(station.sites.size()):
			var chosen: bool = target != null and target["node"] == station and target["site"] == i
			result.append({"node": station, "site": i, "rect": Rect2(station.sites[i] + Vector2(-size.x / 2.0, -size.y), size), "strength": TARGET if chosen else USABLE})
	return result


# Mirrors the order the level gives each object when the action button is pressed.
static func _target(level: Node2D, feet: Vector2):
	for panel in level.entities["switches"]:
		if not level.tasks.is_done(panel.task_id) and not panel.on and panel.in_range(feet):
			return {"node": panel, "site": -1}
	for port in level.entities["ports"]:
		if not port.done and (port.state == "active" or port.in_range(feet)):
			return {"node": port, "site": -1}
	for rack in level.entities["racks"]:
		if not rack.done and rack.in_range(feet):
			var usable: bool = rack.kind != "fetch" or level.carried_part == rack.task_id
			return {"node": rack, "site": -1} if usable else null
	var best = null
	var distance := INF
	for station in level.entities["work"]:
		if station.order.done:
			continue
		var site: int = station.site_in_range(feet)
		if site >= 0 and feet.distance_squared_to(station.sites[site]) < distance:
			best = {"node": station, "site": site}
			distance = feet.distance_squared_to(station.sites[site])
	for source in level.entities["work_resources"]:
		if source.available() and source.in_range(feet) and feet.distance_squared_to(source.position) < distance:
			if level.carried_part.is_empty():
				best = {"node": source, "site": -1}
			else:
				best = null
			distance = feet.distance_squared_to(source.position)
	if best != null and best.has("site") and best["site"] >= 0 and best["node"].order.prompt(best["site"])["action"].is_empty():
		return null
	return best


static func _size(level: Node2D, group: String, asset: String, fallback: Vector2) -> Vector2:
	return level.art.texture(group, asset).get_size() if level.art.has(group, asset) else fallback


func _ready() -> void:
	if OS.has_feature("web"):
		reduced_motion = bool(JavaScriptBridge.eval("window.matchMedia('(prefers-reduced-motion: reduce)').matches"))


func refresh(level: Node2D, delta: float) -> void:
	clock += delta
	marks = collect(level)
	queue_redraw()


func _draw() -> void:
	for mark: Dictionary in marks:
		var rect: Rect2 = mark["rect"]
		var strength: int = mark["strength"]
		var level_alpha := alpha(strength, clock, reduced_motion)
		var color := TARGET_COLOR if strength == TARGET else USABLE_COLOR
		var center := rect.get_center()
		var pad := pad_for(strength, clock, reduced_motion)
		var radius := Vector2(rect.size.x / 2.0 + pad, rect.size.y / 2.0 + pad)
		draw_set_transform(center, 0.0, Vector2(1.0, maxf(radius.y / radius.x, 0.1)))
		for i: int in range(LAYERS):
			var fraction := float(LAYERS - i) / LAYERS
			draw_circle(Vector2.ZERO, radius.x * fraction, Color(color.r, color.g, color.b, level_alpha * 0.5))
		if strength == TARGET:
			draw_arc(Vector2.ZERO, radius.x, 0.0, TAU, 40, Color(TARGET_COLOR.r, TARGET_COLOR.g, TARGET_COLOR.b, minf(level_alpha + 0.1, 1.0)), 2.0)
		draw_set_transform(Vector2.ZERO)
