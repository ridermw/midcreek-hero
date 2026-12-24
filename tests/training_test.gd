# godot_test_args: --fixed-fps 60
extends SceneTree

const LEVEL = preload("res://game/level.tscn")
const Runner = preload("res://game/route_runner.gd")
const LevelParser = preload("res://game/level_parser.gd")
const TRAINING := "res://levels/TA-training-a.level"
const ELEMENTS := {
	"ladder": "Ladder", "lift": "Lift", "coolant": "Coolant",
	"repair": "Repair a rack", "diagnose_repair": "Diagnose then repair", "fetch": "Fetch a part",
	"reseat": "Reseat a cable", "reboot": "Throw switches",
	"cable_snag": "Cable pile", "heat_vent": "Heat vent", "moving_snag": "Moving cable", "spark_arc": "Spark", "drone": "Drone",
	"pit": "Jump a gap",
}
var checks := 0
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	check_inventory()
	await check_route()
	await check_knock_back()
	await check_airborne_checkpoint()
	await check_gates()
	print("TRAINING_TEST_COMPLETE: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func parse(path: String) -> Dictionary:
	var parser := LevelParser.new()
	var level := parser.parse(FileAccess.get_file_as_string(path), path)
	check(not level.is_empty(), path + " parses: " + parser.error_message)
	return level


func elements_of(level: Dictionary) -> Dictionary:
	var found := {}
	if not level["ladders"].is_empty():
		found["ladder"] = true
	if not level["lifts"].is_empty():
		found["lift"] = true
	if not level["coolant"].is_empty():
		found["coolant"] = true
	for hazard: Dictionary in level["hazards"]:
		found[hazard["kind"]] = true
	for task: Dictionary in level["header"]["tasks"]:
		found[task["type"]] = true
	var width: int = level["width"]
	var floor_row: int = level["height"] - 1
	for x: int in range(width):
		if not level["solids"].has(Vector2i(x, floor_row)):
			found["pit"] = true
	return found


# Every element of levels 01 to 05 has to be taught: a new element there fails this until the training level shows it.
func check_inventory() -> void:
	var taught := elements_of(parse(TRAINING))
	var needed := {}
	for path: String in ["01-cold-aisle", "02-hot-aisle", "03-cable-jungle", "04-power-room", "05-outage-night"]:
		for element: String in elements_of(parse("res://levels/%s.level" % path)):
			needed[element] = true
	for element: String in needed:
		check(ELEMENTS.has(element), "Element %s is in the training list." % element)
		check(taught.has(element), "Training shows %s." % ELEMENTS.get(element, element))
	for element: String in ["ladder", "lift", "coolant", "pit", "repair", "diagnose_repair", "fetch", "reseat", "reboot", "cable_snag", "heat_vent", "moving_snag", "spark_arc", "drone"]:
		check(needed.has(element), "Levels 01 to 05 use %s." % element)
	var header: Dictionary = parse(TRAINING)["header"]
	check(not header.has("prompts"), "Training has no instruction text.")
	check(not header.has("slide"), "Training leaves out slide.")


func make_level(hero: String) -> Node:
	var level := LEVEL.instantiate()
	level.character = hero
	level.level_path = TRAINING
	root.add_child(level)
	check(level.error_message.is_empty(), "Training loads: " + level.error_message)
	return level


func check_route() -> void:
	var budgets: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/route_budgets.json"))
	var steps: Array = JSON.parse_string(FileAccess.get_file_as_string("res://levels/routes/TA-training-a.route.json"))
	for hero: String in ["man", "woman"]:
		var level := make_level(hero)
		var runner := Runner.new(steps)
		var frames := 0
		var budget := float(budgets["TA"])
		while not level.completed and not runner.failed and frames < int(budget * 60) and level.respawns == 0:
			runner.apply(level, 1.0 / 60.0)
			await physics_frame
			frames += 1
		check(not runner.failed, hero + ": " + runner.error_message)
		check(level.completed and level.training, hero + ": the route leaves training through the exit.")
		check(level.respawns == 0 and level.health.hits_taken == 0, hero + ": the route has no hits or respawns.")
		check(level.tasks.required_done(), hero + ": the route does every job.")
		check(frames / 60.0 <= budget, "%s: the route meets its budget (%.1f s)." % [hero, frames / 60.0])
		check(not level.timer.running, hero + ": training never starts the countdown.")
		print("TRAINING_ROUTE %s seconds=%.2f hits=%d" % [hero, frames / 60.0, level.health.hits_taken])
		level.queue_free()
		await process_frame


func step_frames(level: Node, count: int) -> void:
	for i: int in range(count):
		await physics_frame
	check(level != null, "steps ran")


func check_knock_back() -> void:
	var level := make_level("man")
	var pile: Node2D = level.entities["hazards"].filter(func(h: Node2D) -> bool: return h.get_script().resource_path.ends_with("cable_snag.gd"))[0]
	var start: Vector2 = level.checkpoints.spawn_position
	var reached: Node2D = null
	for checkpoint: Node2D in level.entities["checkpoints"]:
		if checkpoint.position.x < pile.position.x and (reached == null or checkpoint.position.x > reached.position.x):
			reached = checkpoint
	level.tasks.complete("r1")
	level.player.position = pile.position + Vector2(0, -1)
	level.player.velocity = Vector2.ZERO
	await step_frames(level, 6)
	check(level.respawns == 1, "A hit before the next checkpoint still knocks the hero back.")
	check(level.checkpoints.spawn_position.is_equal_approx(start), "A hit before the next checkpoint returns to the previous start.")
	check(level.tasks.is_done("r1"), "A finished job stays done after a hit before the next checkpoint.")
	check(level.entities["gates"][0].open, "A gate for a finished job stays open after that hit.")
	level.player.position = reached.position
	await step_frames(level, 3)
	check(level.checkpoints.spawn_position.is_equal_approx(reached.position), "Walking into a station records its start.")
	check(level.tasks.is_done("r1"), "A finished job is kept after a knock-back.")
	check(level.health.segments == 4, "The hit still shows on the hearts.")
	check(not level.timer.running, "The countdown stays off after a knock-back.")
	level.queue_free()
	await process_frame


func check_airborne_checkpoint() -> void:
	var level := make_level("man")
	var pile: Node2D = level.entities["hazards"].filter(func(h: Node2D) -> bool: return h.get_script().resource_path.ends_with("cable_snag.gd"))[0]
	var station: Node2D = null
	for checkpoint: Node2D in level.entities["checkpoints"]:
		if checkpoint.position.x < pile.position.x and (station == null or checkpoint.position.x > station.position.x):
			station = checkpoint
	await step_frames(level, 2)
	level.player.position = Vector2(station.position.x - 80.0, level.player.position.y)
	level.player.use_override = true
	level.player.input_override = {"direction": 1.0, "jump_pressed": true, "jump_held": true}
	for i: int in range(60):
		await physics_frame
		if level.player.position.x > station.position.x + 16.0:
			break
	check(level.player.position.x > station.position.x + 16.0, "A held running jump crosses the station checkpoint.")
	check(station.reached and level.checkpoints.spawn_position.is_equal_approx(station.position), "Crossing the station activates its checkpoint while airborne.")
	level.player.input_override = {}
	level.player.position = pile.position + Vector2(0, -1)
	level.player.velocity = Vector2.ZERO
	await step_frames(level, 6)
	check(level.respawns == 1, "The cable pile hits after the station jump.")
	check(level.player.position.distance_to(station.position) < 4.0, "A hit after the jump returns to the hazard station.")
	level.queue_free()
	await process_frame


func check_gates() -> void:
	var level := make_level("man")
	var gates: Array = level.entities["gates"]
	check(gates.size() == 5, "Five jobs have five gates.")
	await step_frames(level, 2)
	for gate: Node2D in gates:
		check(not gate.open and not gate.get_node("Shape").disabled, "A gate is shut until its job is done: " + gate.task_id)
	level.tasks.complete("r1")
	await step_frames(level, 3)
	check(gates[0].open and gates[0].get_node("Shape").disabled and not gates[1].open, "A job opens only its own gate.")
	level.queue_free()
	await process_frame


func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		print("FAIL: " + message)
