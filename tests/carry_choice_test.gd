# godot_test_args: --fixed-fps 60
extends SceneTree

const RouteRunner = preload("res://game/route_runner.gd")
const LEVEL_SCENE := preload("res://game/level.tscn")
const LEVEL := "res://levels/09-loading-yard.level"
const BEST := "res://levels/routes/09-loading-yard.route.json"
const EMPTY_HANDED := "res://tests/routes/09-loading-yard-empty-handed.route.json"
const DT := 1.0 / 60.0
const MIN_COST_SECONDS := 8.0

var checks: int = 0
var failures: int = 0


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var best := await play(BEST)
	var empty := await play(EMPTY_HANDED)
	check(not best.is_empty(), "Carrying the chassis over the walkway finishes the level.")
	check(not empty.is_empty(), "Crossing empty-handed still finishes the level without a restart.")
	if not best.is_empty() and not empty.is_empty():
		check(best["respawns"] == 0 and best["hits"] == 0, "The better choice takes no hit.")
		check(empty["respawns"] == 0 and empty["hits"] == 0, "The costlier choice takes no hit and no respawn.")
		check(empty["elapsed"] >= best["elapsed"] + MIN_COST_SECONDS,
			"Crossing empty-handed costs at least %.0f s (%.1f vs %.1f)." % [MIN_COST_SECONDS, empty["elapsed"], best["elapsed"]])
	if not best.is_empty() and not empty.is_empty():
		print("CARRY_CHOICE best=%.1f s empty-handed=%.1f s" % [best["elapsed"], empty["elapsed"]])
	print("CARRY_CHOICE_TEST_COMPLETE: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func play(route_path: String) -> Dictionary:
	var json := JSON.new()
	check(json.parse(FileAccess.get_file_as_string(route_path)) == OK, route_path + " parses.")
	var runner := RouteRunner.new(json.data)
	var level := LEVEL_SCENE.instantiate()
	level.level_path = LEVEL
	root.add_child(level)
	check(level.error_message.is_empty(), "Level 09 loads.")
	var results: Array[Dictionary] = []
	level.finished.connect(func(result: Dictionary) -> void: results.append(result))
	var frames := 0
	while results.is_empty() and not runner.failed and frames < 200 * 60:
		runner.apply(level, DT)
		await physics_frame
		frames += 1
	check(not runner.failed, route_path + ": " + runner.error_message)
	var seal_cell: Array = []
	for task: Dictionary in level.level["header"]["tasks"]:
		if task["id"] == "trench":
			seal_cell = task["resources"][0]["cell"]
			check(int(seal_cell[0]) > 31, "The seal waits across the water, so the first crossing needs a plan.")
	var result: Dictionary = results[0] if results.size() == 1 else {}
	level.queue_free()
	await process_frame
	return result


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)
