extends SceneTree

const MAIN_SCENE := preload("res://game/main.tscn")
const SaveStore := preload("res://game/save_store.gd")
const FinalScore := preload("res://game/final_score.gd")
const PATH := "user://test-final-save.json"

var checks := 0
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var ids := SaveStore.SHIPPED_IDS
	var totals := {"01": 1, "02": 2}
	var store := SaveStore.new(PATH)
	for id: String in ids:
		store.record(id, 3, 60.0, 0)
	store.record("01", 3, 50.5, 1)
	store.record("02", 3, 70.0, 5)
	var full := FinalScore.summarize(store, ids, totals)
	check(full["stars"] == 30 and full["max_stars"] == 30 and full["grade"] == "S", "Every star earns an S out of 30.")
	check(is_equal_approx(full["seconds"], 50.5 + 60.0 * 9), "The total uses the best time of each level.")
	check(full["optional_done"] == 3 and full["optional_total"] == 3, "Optional work counts saved bests, capped by each level's total.")
	var partial := SaveStore.new(PATH)
	partial.record("01", 3, 10.0, 0)
	partial.record("02", 1, 10.0, 0)
	var open := FinalScore.summarize(partial, ids, totals)
	check(open["unfinished"].size() == 8 and open["grade"] == "" and open["stars"] == 4, "Unfinished levels are listed and withhold the grade.")
	var grades := []
	for stars: int in [30, 29, 24, 23, 18, 17, 12, 11]:
		grades.append(FinalScore.grade(stars, 30))
	check(grades == ["S", "A", "A", "B", "B", "C", "C", "D"], "Grades fall from S to D by share of stars: " + str(grades))

	var old := {"version": 1, "unlocked": ["01", "02", "12", "13"], "levels": {"01": {"stars": 2, "best_seconds": 40, "best_optional": 0}, "12": {"stars": 3, "best_seconds": 99, "best_optional": 2}}}
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	file.store_string(JSON.stringify(old))
	file.close()
	var main := MAIN_SCENE.instantiate()
	main.save_path = PATH
	root.add_child(main)
	await process_frame
	check(main.save.stars("12") == 3 and main.save.best_seconds("12") == 99.0, "An old save keeps its result for level 12.")
	check(not main.level_ids().has("12") and main.level_ids().size() == 10, "A result for level 12 is not shown in the level list.")
	main.go_to("level_select")
	await process_frame
	check(main.level_button("12") == null and main.level_button("02") != null, "Level select has no level 12 button.")
	var summary: Dictionary = main.final_summary()
	check(summary["stars"] == 2 and summary["unfinished"].size() == 9 and summary["max_stars"] == 30, "Level 12 stars do not count toward the total.")
	main.queue_free()
	await process_frame
	await create_timer(0.25).timeout
	DirAccess.remove_absolute(PATH)
	print("FINAL_SCORE_TEST_COMPLETE: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)
