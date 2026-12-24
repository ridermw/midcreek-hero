extends SceneTree

const LEVEL = preload("res://game/level.tscn")
const Trail = preload("res://game/entities/cable_trail.gd")
const Cable = preload("res://game/entities/draped_cable.gd")
const DT := 1.0 / 60.0

var checks := 0
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var tasks := [
		{"id": "cable", "type": "run_cable", "required": true, "sites": [[8, 3], [14, 3], [18, 3]], "resources": [{"kind": "spool", "cell": [4, 3]}]},
		{"id": "cool", "type": "restore_cooling", "required": true, "sites": [[24, 3], [28, 3]], "resources": [{"kind": "filter", "cell": [22, 3]}], "effect_cells": [[32, 3]]},
		{"id": "leak", "type": "contain_leak", "required": true, "sites": [[40, 3], [44, 3]], "resources": [{"kind": "seal", "cell": [36, 3]}], "effect_cells": [[48, 3]]},
	]
	var header := {"name": "Cable trail", "background": "cold-aisle", "music": "cold-aisle", "par_seconds": 100, "sla_seconds": 200, "tasks": tasks}
	var row := ".".repeat(56)
	for entry: Array in [[0, "P"], [2, "C"], [50, "C"], [52, "C"], [32, "v"], [48, "~"], [55, "E"]]:
		row[entry[0]] = entry[1]
	var file := FileAccess.open("user://cable-trail.level", FileAccess.WRITE)
	file.store_string(JSON.stringify(header) + "\n---\n" + (".".repeat(56) + "\n").repeat(3) + row + "\n" + "#".repeat(56))
	file.close()
	var level := LEVEL.instantiate()
	level.level_path = "user://cable-trail.level"
	root.add_child(level)
	level.set_physics_process(false)
	level.player.set_physics_process(false)
	check(level.error_message.is_empty(), "The cable level loads: " + level.error_message)
	if level.error_message.is_empty():
		await trail_in_level(level)
	level.queue_free()
	await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://cable-trail.level"))
	ledge_and_ladder()
	restored_trail_rewinds()
	jumped_trail_rewinds()
	rewinding_removes_unused_chunks()
	upward_platform_crossing()
	print("CABLE_TRAIL_TEST_COMPLETE: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func trail_in_level(level: Node) -> void:
	var station = level.entities["work"][0]
	var before: Dictionary = level.capture_state()
	act(level, 4, "interact")
	act(level, 8, "")
	check(station.trail() == null or not station.trail().active(), "No cable trails the hero before the first point is connected.")
	act(level, 8, "interact")
	check(station.order.unit.next_point == 1, "The first point is connected.")
	walk(level, 8 * 32 + 16, 8 * 32 + 16 + 160, 4)
	var trail = station.trail()
	check(trail != null and trail.active() and trail.points.size() > 10, "Cable appears behind the hero after the first point.")
	check(trail != null and trail.spool_visible, "The spool is on the hero's belt while the job is under way.")
	for i in range(60):
		level.step(DT)
	check(trail.is_resting(), "Cable that has come to rest is no longer simulated.")
	var laid: Array[Vector2i] = trail.all_cells()
	check(laid.size() > 60, "The laid cable is drawn.")
	var floor_y := 4 * 32
	var lowest := 0
	for block: Vector2i in laid:
		lowest = maxi(lowest, block.y)
		check(not Cable.blocked(level.level["solids"], block), "Loose cable never enters solid tiles.")
	check(lowest * 2 + 4 == floor_y, "Loose cable falls to the floor and lies on top of it.")
	var hero_x: float = level.player.position.x
	walk(level, hero_x, 8 * 32 + 16 + 40, 4)
	check(trail.points.size() > 1 and trail.points.size() < 8, "Loose cable winds back in when the hero returns.")
	walk(level, level.player.position.x, 8 * 32 + 16, 4)
	check(trail.points.size() == 1, "Cable is fully wound in at the point it started from.")
	walk(level, 8 * 32 + 16, 14 * 32 + 16, 4)
	var settled_before: int = level.entities["work"][0].get_child_count()
	act(level, 14, "interact")
	check(station.order.unit.next_point == 2, "The second point is connected.")
	level.step(DT)
	level.step(DT)
	check(trail.points.size() == 1 and trail.points[0].origin.x == 14 * 32 + 16, "The next stretch starts from the connected point.")
	check(level.entities["work"][0].get_child_count() > settled_before, "The finished stretch becomes a draped cable.")
	var partial: Dictionary = level.capture_state()
	walk(level, 14 * 32 + 16, 17 * 32, 4)
	level.restore_state(partial)
	act(level, 17, "")
	level.step(DT)
	check(trail.active() and trail.points.size() > 10 and trail.points[0].origin.x == 14 * 32 + 16, "After a respawn the trailing cable matches the restored job.")
	level.restore_state(before)
	level.step(DT)
	check(not trail.active() and not trail.spool_visible, "No cable follows the hero when the first point was not connected at that checkpoint.")
	level.restore_state(partial)
	act(level, 18, "interact")
	level.step(DT)
	check(station.order.done and not trail.active() and not trail.spool_visible, "The spool is gone once the last point is connected.")


func ledge_and_ladder() -> void:
	var solids := {}
	for x: int in range(0, 60):
		solids[Vector2i(x, 10)] = "floor"
	for x: int in range(0, 10):
		solids[Vector2i(x, 6)] = "floor"
	var trail := Trail.new()
	trail.solids = solids
	var start := Vector2(4 * 32 + 16, 6 * 32)
	trail.begin(start, start)
	var x := start.x
	var feet := start
	var searches_before := Cable.searches
	while x < 14 * 32:
		x += 4.0
		# Walks along the ledge, steps off it and keeps going on the floor below.
		feet = Vector2(x, 6 * 32 if x < 10 * 32 - 10 else minf(feet.y + 6.0, 10 * 32))
		trail.follow(feet, 1.0, DT)
	check(not trail.is_resting(), "Cable behind a falling hero is still dropping.")
	for i in range(120):
		trail.follow(feet, 1.0, DT)
	check(trail.is_resting(), "Cable settles and stops moving.")
	print("Trail path searches while following over a ledge: %d" % (Cable.searches - searches_before))
	check(Cable.searches == searches_before, "Following the hero does not search for cable paths.")
	var cells := trail.all_cells()
	check(cells.size() > 100 and not cells.any(func(block: Vector2i) -> bool: return Cable.blocked(solids, block)), "Cable over a ledge stays out of solid tiles.")
	var on_ledge := cells.filter(func(block: Vector2i) -> bool: return block.x * 2 < 9 * 32 and block.y * 2 > 6 * 32 - 20)
	check(not on_ledge.is_empty() and on_ledge.all(func(block: Vector2i) -> bool: return block.y * 2 + 4 <= 6 * 32 + 1), "Cable rides along the top of the ledge, not through it.")
	check(cells.any(func(block: Vector2i) -> bool: return block.y * 2 + 4 == 10 * 32), "Cable ends up on the lower floor.")
	var motion := Trail.new()
	motion.solids = solids
	motion.reduced_motion = true
	motion.begin(start, start)
	for i in range(60):
		feet = Vector2(start.x + i * 5.0, 6 * 32)
		motion.follow(feet, 1.0, DT)
	check(motion.is_resting() and motion.points.size() > 10, "With reduced motion the cable follows but nothing swings.")
	var climb := Trail.new()
	climb.solids = solids
	climb.begin(Vector2(12 * 32, 10 * 32), Vector2(12 * 32, 10 * 32))
	for i in range(60):
		feet = Vector2(12 * 32, 10 * 32 - i * 4.0)
		climb.follow(feet, 1.0, DT)
	for i in range(120):
		climb.follow(feet, 1.0, DT)
	check(climb.is_resting() and climb.all_cells().any(func(block: Vector2i) -> bool: return block.y * 2 > 10 * 32 - 50), "Cable hangs down a ladder from the climbing hero.")
	for node: Node in [trail, motion, climb]:
		node.free()


func restored_trail_rewinds() -> void:
	var trail := Trail.new()
	var anchor := Vector2(64, 320)
	var end := Vector2(192, 320)
	trail.begin(anchor, end)
	for x in range(int(end.x) - 4, int(anchor.x) - 1, -4):
		trail.follow(Vector2(x, anchor.y), -1.0, DT)
	check(trail.points.size() == 1, "A restored trail rewinds all the way to its anchor.")
	trail.free()


func jumped_trail_rewinds() -> void:
	var solids := {}
	for x in range(0, 40):
		solids[Vector2i(x, 10)] = "floor"
	var trail := Trail.new()
	trail.solids = solids
	var anchor := Vector2(64, 320)
	trail.begin(anchor, anchor)
	var feet := anchor
	for i in range(1, 25):
		feet = Vector2(anchor.x + i * 4.0, anchor.y - i * 4.0)
		trail.follow(feet, 1.0, DT)
	for i in range(1, 25):
		feet = Vector2(anchor.x + 96.0, anchor.y - 96.0 - i * 4.0)
		trail.follow(feet, 1.0, DT)
	for i in range(120):
		trail.follow(feet, 1.0, DT)
	feet = Vector2(anchor.x + 96.0, anchor.y)
	trail.follow(feet, -1.0, DT)
	for i in range(1, 25):
		feet = Vector2(anchor.x + 96.0 - i * 4.0, anchor.y)
		trail.follow(feet, -1.0, DT)
	check(trail.points.size() == 1, "Walking back over cable after a jump winds it in instead of paying out more.")
	trail.free()


func rewinding_removes_unused_chunks() -> void:
	var trail := Trail.new()
	var anchor := Vector2(32, 320)
	trail.begin(anchor, anchor)
	for i in range(1, 14):
		trail.follow(Vector2(anchor.x + i * 12.0, anchor.y), 1.0, 0.0)
	trail.follow(Vector2(anchor.x + 12.0 * 12.0, anchor.y), -1.0, 0.0)
	trail.follow(Vector2(anchor.x + 11.0 * 12.0, anchor.y), -1.0, 0.0)
	var max_x := 0
	for block: Vector2i in trail.all_cells():
		max_x = maxi(max_x, block.x)
	check(max_x * Cable.PIXEL <= anchor.x + 12.0 * 11.0, "Rewinding across a chunk boundary removes its obsolete cable tail.")
	trail.free()


func upward_platform_crossing() -> void:
	var solids := {}
	for x in range(0, 20):
		solids[Vector2i(x, 10)] = "floor"
	solids[Vector2i(3, 4)] = "platform"
	var trail := Trail.new()
	trail.solids = solids
	var anchor := Vector2(3 * 32 + 16, 224)
	trail.begin(anchor, anchor)
	var crossed_platform := false
	var feet := anchor
	for i in range(1, 41):
		feet = Vector2(anchor.x, anchor.y - i * 4.0)
		trail.follow(feet, 1.0, DT)
		for point: Trail.Crumb in trail.points:
			if Cable.blocked(solids, Vector2i(roundi(point.at.x / Cable.PIXEL), roundi(point.at.y / Cable.PIXEL))):
				crossed_platform = true
	for i in range(120):
		trail.follow(feet, 1.0, DT)
	var cells := trail.all_cells()
	check(crossed_platform, "The upward-crossing regression creates cable inside a one-way platform.")
	check(not cells.any(func(block: Vector2i) -> bool: return Cable.blocked(solids, block)), "Cable and its connecting segments route clear of one-way platforms.")
	trail.free()


func walk(level: Node, from: float, to: float, step: float) -> void:
	var x := from
	while absf(to - x) > 0.01:
		x = move_toward(x, to, step)
		level.player.position = Vector2(x, 128)
		level.step(DT)


func act(level: Node, column: int, action: String) -> void:
	level.player.position = Vector2(column * 32 + 16, 128)
	level.use_action_override = true
	level.action_override = {}
	level.step(DT)
	if not action.is_empty():
		level.action_override = {action: true}
		level.step(DT)


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		print("FAIL: " + message)
