extends SceneTree

const MAIN_SCENE := preload("res://game/main.tscn")
const SAVE_PATH := "user://test-training-save.json"
var checks := 0
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	await check_menu_and_skip()
	print("TRAINING_MENU_TEST_COMPLETE: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func check_menu_and_skip() -> void:
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(SAVE_PATH)
	var main := MAIN_SCENE.instantiate()
	main.save_path = SAVE_PATH
	root.add_child(main)
	await process_frame
	main.go_to("character_select")
	await process_frame
	main.choose_character("man")
	await process_frame
	check(main.screen_name == "level_select" and main.has_training(), "Training is on the level list.")
	var training_button: Button = main.level_button("TA")
	check(training_button != null and not training_button.disabled, "Training is always open, with no progress saved.")
	check(main.level_ids().size() == 10 and not main.level_ids().has("TA") and not main.level_ids().has("TB"), "Training is not one of the ten campaign levels.")
	var list: Array[String] = main.list_ids()
	check(list.size() == 12 and list[0] == "TA" and list[list.find("05") + 1] == "TB" and list[list.find("05") + 2] == "06", "Training A leads the list and Training B sits between levels 05 and 06.")
	var training_b: Button = main.level_button("TB")
	check(training_b != null and not training_b.disabled and main.level_button("06").disabled, "Training B is open while level 06 is still locked.")
	var before := FileAccess.get_file_as_string(SAVE_PATH) if FileAccess.file_exists(SAVE_PATH) else ""
	training_button.pressed.emit()
	await process_frame
	check(main.screen_name == "level" and main.screen.training, "Choosing training starts it.")
	var skip: Button = main.screen.hud.skip_button
	check(skip != null and skip.visible, "Skip is on screen.")
	skip.pressed.emit()
	await process_frame
	check(main.screen.completed, "Skip leaves at once.")
	main.screen.skip_exit()
	for i: int in range(30):
		await process_frame
	check(main.screen_name == "level_select", "Skipping goes back to the level list.")
	var after := FileAccess.get_file_as_string(SAVE_PATH) if FileAccess.file_exists(SAVE_PATH) else ""
	check(before == after, "Skipping writes no progress.")
	check(not main.save.is_unlocked("02") and main.save.stars("01") == 0, "Skipping neither unlocks nor scores anything.")
	await check_training_b(main)
	main.start_level("TA")
	await process_frame
	main.toggle_pause()
	var labels: Array[String] = []
	for button: Button in main.pause_menu.find_children("*", "Button", true, false):
		labels.append(button.text)
	check("Skip training" in labels, "The pause menu offers Skip training.")
	main.toggle_pause()
	main.start_level("01")
	await process_frame
	check(not main.screen.training and main.screen.hud.skip_button == null, "Real levels have no skip control and keep their clock.")
	check(main.screen.timer.running, "A real level still counts down.")
	main.queue_free()
	for i: int in range(4):
		await process_frame
	# The audio server releases stopped playbacks on its own thread.
	await create_timer(0.25).timeout
	DirAccess.remove_absolute(SAVE_PATH)


func check_training_b(main: Node) -> void:
	var before := FileAccess.get_file_as_string(SAVE_PATH) if FileAccess.file_exists(SAVE_PATH) else ""
	main.level_button("TB").pressed.emit()
	await process_frame
	check(main.screen_name == "level" and main.screen.training and main.current_level_id == "TB", "Choosing Training B starts it.")
	var skip: Button = main.screen.hud.skip_button
	check(skip != null and skip.visible, "Skip is on screen in Training B.")
	skip.pressed.emit()
	await process_frame
	main.screen.skip_exit()
	for i: int in range(30):
		await process_frame
	check(main.screen_name == "level_select", "Skipping Training B goes back to the level list.")
	var after := FileAccess.get_file_as_string(SAVE_PATH) if FileAccess.file_exists(SAVE_PATH) else ""
	check(before == after and not main.save.is_unlocked("02"), "Skipping Training B writes no progress and unlocks nothing.")
	main.save.unlocked.append("06")
	main.go_to("results", {"level_id": "05", "result": {"stars": 2, "elapsed": 100.0, "hits": 0, "optional_total": 0, "optional_done": 0}})
	await process_frame
	var labels: Array[String] = []
	for button: Button in main.screen.find_children("*", "Button", true, false):
		labels.append(button.text)
	check("Next work order" in labels and "Training B" in labels, "Finishing level 05 offers level 06 or Training B: %s." % [labels])
	main.go_to("results", {"level_id": "04", "result": {"stars": 2, "elapsed": 100.0, "hits": 0, "optional_total": 0, "optional_done": 0}})
	await process_frame
	labels.clear()
	for button: Button in main.screen.find_children("*", "Button", true, false):
		labels.append(button.text)
	check("Training B" not in labels, "Other levels do not offer Training B.")


func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		print("FAIL: " + message)
