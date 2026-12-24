# godot_test_args: --fixed-fps 60
extends SceneTree

const LEVEL = preload("res://game/level.tscn")
const Runner = preload("res://game/route_runner.gd")
const LevelParser = preload("res://game/level_parser.gd")
const TRAINING := "res://levels/TA-training-a.level"
const TRAINING_B := "res://levels/TB-training-b.level"
const ELEMENTS := {
	"ladder": "Ladder", "lift": "Lift", "coolant": "Coolant",
	"repair": "Repair a rack", "diagnose_repair": "Diagnose then repair", "fetch": "Fetch a part",
	"reseat": "Reseat a cable", "reboot": "Throw switches",
	"cable_snag": "Cable pile", "heat_vent": "Heat vent", "moving_snag": "Moving cable", "spark_arc": "Spark", "drone": "Drone",
	"pit": "Jump a gap",
	"run_cable": "Run a cable", "restore_cooling": "Restore cooling", "contain_leak": "Contain a leak",
	"assemble_rack": "Assemble a rack", "restore_power": "Restore power", "extinguish_fire": "Put out a fire",
	"electrified_liquid": "Electrified liquid", "fire": "Fire", "swap": "Swap the carried item",
}
const NEW_IN_B := ["run_cable", "restore_cooling", "contain_leak", "assemble_rack", "restore_power", "extinguish_fire", "electrified_liquid", "fire", "swap"]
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
	check_inventory_b()
	await check_route_b()
	await check_swap_required_b()
	await check_knock_back_b()
	await check_gates_b()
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
func resource_cells(level: Dictionary) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for task: Dictionary in level["header"]["tasks"]:
		for resource: Dictionary in task.get("resources", []):
			cells.append(Vector2i(int(resource["cell"][0]), int(resource["cell"][1])))
	return cells


# Carrying one item and taking another swaps them, so any level with two shelves needs it.
func swap_needed(level: Dictionary) -> bool:
	return resource_cells(level).size() >= 2


# The training shows it with two shelves close enough to take one after the other without walking away.
func swap_shown(level: Dictionary) -> bool:
	var cells := resource_cells(level)
	for first: Vector2i in cells:
		for second: Vector2i in cells:
			if first != second and first.y == second.y and absi(first.x - second.x) <= 4:
				return true
	return false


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


# Everything levels 06 to 10 use is taught by Training A or Training B.
func check_inventory_b() -> void:
	var training: Dictionary = parse(TRAINING_B)
	var taught := elements_of(training)
	if swap_shown(training):
		taught["swap"] = true
	var earlier := elements_of(parse(TRAINING))
	var before_b := {}
	for path: String in ["01-cold-aisle", "02-hot-aisle", "03-cable-jungle", "04-power-room", "05-outage-night"]:
		var old := parse("res://levels/%s.level" % path)
		for element: String in elements_of(old):
			before_b[element] = true
		if swap_needed(old):
			before_b["swap"] = true
	var needed := {}
	for path: String in ["06-cooling-gallery", "07-operations-suite", "08-fiber-exchange", "09-loading-yard", "10-fire-response-hall"]:
		var level := parse("res://levels/%s.level" % path)
		for element: String in elements_of(level):
			needed[element] = true
		if swap_needed(level):
			needed["swap"] = true
	for element: String in needed:
		check(ELEMENTS.has(element), "Element %s is in the training list." % element)
		check(taught.has(element) or earlier.has(element), "Training shows %s before level 06." % ELEMENTS.get(element, element))
	for element: String in NEW_IN_B:
		check(needed.has(element), "Levels 06 to 10 use %s." % element)
		check(not before_b.has(element), "Levels 01 to 05 leave out %s." % element)
		check(taught.has(element), "Training B shows %s." % ELEMENTS[element])
	for element: String in ["run_cable", "restore_cooling", "contain_leak", "assemble_rack", "restore_power", "extinguish_fire"]:
		var count := 0
		for task: Dictionary in training["header"]["tasks"]:
			count += 1 if task["type"] == element else 0
		check(count == 1, "Training B has one %s job." % ELEMENTS[element])
	var header: Dictionary = training["header"]
	check(not header.has("prompts") and header.get("visual_cues", false) == true, "Training B has no instruction text.")
	check(header["training"] == true and header["tasks"].size() == 6 and header["gates"].size() == 6, "Training B is a skippable level with a gate per job.")


func make_level(hero: String, path := TRAINING) -> Node:
	var level := LEVEL.instantiate()
	level.character = hero
	level.level_path = path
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


# Level 06 to 10 jobs: the route finishes every job with no hit, swaps once, and leaves no hazard behind.
func check_route_b() -> void:
	var budgets: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/route_budgets.json"))
	var steps: Array = JSON.parse_string(FileAccess.get_file_as_string("res://levels/routes/TB-training-b.route.json"))
	for hero: String in ["man", "woman"]:
		var level := make_level(hero, TRAINING_B)
		var runner := Runner.new(steps)
		var frames := 0
		var budget := float(budgets["TB"])
		var swaps := 0
		var carried := ""
		while not level.completed and not runner.failed and frames < int(budget * 60) and level.respawns == 0:
			runner.apply(level, 1.0 / 60.0)
			await physics_frame
			frames += 1
			var now: String = level.work_inventory.carried
			if not carried.is_empty() and not now.is_empty() and now != carried:
				swaps += 1
			carried = now
		check(not runner.failed, hero + ": " + runner.error_message)
		check(level.completed and level.training, hero + ": the route leaves training B through the exit.")
		check(level.respawns == 0 and level.health.hits_taken == 0, hero + ": the route has no hits or respawns.")
		check(level.tasks.required_done(), hero + ": the route does every job.")
		check(swaps == 1, hero + ": the route swaps one carried item for another.")
		check(frames / 60.0 <= budget, "%s: the route meets its budget (%.1f s)." % [hero, frames / 60.0])
		check(not level.timer.running, hero + ": training B never starts the countdown.")
		for hazard: Node2D in level.entities["hazards"]:
			check(not hazard.active and not ("enabled" in hazard and hazard.enabled), hero + ": the jobs put every hazard out.")
		print("TRAINING_B_ROUTE %s seconds=%.2f hits=%d" % [hero, frames / 60.0, level.health.hits_taken])
		level.queue_free()
		await process_frame


# A player who takes the chassis first must swap it for another part before installing it.
func check_swap_required_b() -> void:
	var level := make_level("man", TRAINING_B)
	var rack: RefCounted
	for station: Node2D in level.entities["work"]:
		var order: RefCounted = station.get("order")
		if order.definition["id"] == "rack":
			rack = order
			break
	check(rack != null, "Training B has a rack station that requires a swap.")
	if rack == null:
		level.queue_free()
		await process_frame
		return
	check(rack.collect(0) == "taken", "The chassis-first route collects its chassis.")
	var blocked: Dictionary = rack.prompt(0)
	check(blocked["action"].is_empty() and blocked["status"].contains("Swap the chassis"), "The chassis cannot be installed before a swap.")
	var attempt: Dictionary = rack.step(0, true, true, false, false, 0.1)
	check(not attempt["completed"] and rack.unit.installed.is_empty(), "The chassis-first path cannot finish the rack without swapping.")
	check(rack.collect(1) == "swapped" and rack.collect(0) == "swapped", "Collecting another part and returning to the chassis performs a swap.")
	var state: Dictionary = rack.capture_state()
	rack.swap_made = false
	rack.restore_state(state)
	check(rack.swap_made, "A checkpoint preserves the completed swap.")
	check(rack.step(0, true, true, false, false, 0.1)["result"] == "installed", "The chassis can be installed after the swap.")
	for index: int in [1, 2]:
		rack.collect(index)
		rack.step(0, true, true, false, false, 0.1)
	var result: Dictionary = rack.step(0, false, false, true, true, 1.5)
	check(result["completed"] and rack.done, "The rack completes once all parts are installed and a swap was made.")
	level.queue_free()
	await process_frame


# The liquid kills at once, as in the real levels; here the hero only goes back to the start of the station.
func check_knock_back_b() -> void:
	var level := make_level("man", TRAINING_B)
	var liquid: Node2D = level.entities["hazards"].filter(func(h: Node2D) -> bool: return h.get_script().resource_path.ends_with("electrified_liquid.gd"))[0]
	var station: Node2D = null
	for checkpoint: Node2D in level.entities["checkpoints"]:
		if checkpoint.position.x < liquid.position.x and (station == null or checkpoint.position.x > station.position.x):
			station = checkpoint
	await step_frames(level, 2)
	for id: String in ["cable", "cool"]:
		level.tasks.complete(id)
	level.player.position = station.position
	await step_frames(level, 3)
	check(level.checkpoints.spawn_position.is_equal_approx(station.position), "Walking into the leak station records its start.")
	level.work_inventory.take("leak:0")
	level.player.position = liquid.position + Vector2(0, -1)
	level.player.velocity = Vector2.ZERO
	await step_frames(level, 6)
	check(level.player.dead and level.health.segments == 0, "The electrified liquid kills at once and the death shows.")
	await step_frames(level, 45)
	check(level.respawns == 1 and not level.player.dead, "The hero is back after the death reaction.")
	check(level.player.position.distance_to(station.position) < 4.0, "The hero starts again at the leak station.")
	check(level.tasks.is_done("cable") and level.tasks.is_done("cool"), "Finished jobs are kept after the liquid kills.")
	check(level.entities["gates"][0].open and level.entities["gates"][1].open, "Gates of finished jobs stay open.")
	check(level.work_inventory.carried == "leak:0", "The carried item is kept after the liquid kills.")
	check(level.health.segments == 5 and not level.timer.running, "The hero is whole again and no clock runs.")
	level.queue_free()
	await process_frame


func check_gates_b() -> void:
	var level := make_level("man", TRAINING_B)
	var gates: Array = level.entities["gates"]
	check(gates.size() == 6, "Six jobs have six gates.")
	await step_frames(level, 2)
	for gate: Node2D in gates:
		check(not gate.open and not gate.get_node("Shape").disabled, "A gate is shut until its job is done: " + gate.task_id)
	level.tasks.complete("cool")
	await step_frames(level, 3)
	check(gates[1].open and gates[1].get_node("Shape").disabled and not gates[0].open and not gates[2].open, "A job opens only its own gate.")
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
