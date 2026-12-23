extends SceneTree

const MAIN := preload("res://game/main.tscn")
const SAVE := "user://test-explore.json"

var checks := 0
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	if FileAccess.file_exists(SAVE):
		DirAccess.remove_absolute(SAVE)
	var main := MAIN.instantiate()
	main.save_path = SAVE
	root.add_child(main)
	await process_frame
	check(root.gui_get_focus_owner().text == "Start", "Campaign is the default.")
	var explore := main.screen.find_child("Explore", true, false) as Button
	check(explore != null, "A fresh title menu offers Explore.")
	if explore:
		explore.pressed.emit()
		await process_frame
		check(main.level_ids().size() == 10 and main.level_ids().back() == "10", "Explore lists levels 01 to 10 only.")
		for id: String in main.level_ids():
			check(not main.level_button(id).disabled, "Explore unlocks " + id)
		main.level_button("01").pressed.emit()
		await process_frame
		check(not main.screen.player.use_override and main.route_runner == null, "The player has control.")
		check(main.screen.hud.timer_label.text == "Explore", "Desktop shows Explore.")
		check(main.mobile.menu_model().status == "Explore | No timer or damage", "Phone explains Explore has no timer or damage.")
		main.toggle_pause()
		main.open_help()
		main.close_help()
		check(paused and main.screen.explore, "Help returns to paused Explore.")
		press(main.pause_menu, "Restart level")
		await process_frame
		check(not paused and main.screen.explore, "Restart stays in Explore.")
		main.toggle_pause()
		press(main.pause_menu, "Quit to level select")
		await process_frame
		check(main.screen.explore and not FileAccess.file_exists(SAVE), "Leaving Explore creates no save.")
		main.save.record("01", 2, 52.0, 1)
		main.save.save()
		var before := FileAccess.get_file_as_string(SAVE)
		for id: String in main.level_ids():
			main.level_button(id).pressed.emit()
			await process_frame
			var level: Node = main.screen
			check(level.entities.exit.open and not level.tasks.required_done(), id + ": door starts open without work.")
			level.step(float(level.level.header.sla_seconds) + 1.0)
			check(not level.timer.running and level.timer.elapsed == 0 and level.respawns == 0, id + ": no deadline.")
			level.player.position = level.entities.exit.position
			Input.action_press("move_up")
			level.step(0.016)
			Input.action_release("move_up")
			level.skip_exit()
			await process_frame
			check(main.screen_name == "level_select" and main.screen.explore, id + ": arrival returns to Explore.")
		check(FileAccess.get_file_as_string(SAVE) == before and main.save.levels.size() == 1 and main.save.stars("01") == 2 and not main.save.is_unlocked("03"), "Existing results and unlocks stay unchanged.")
		press(main.screen, "Back")
		await process_frame
		check(main.screen_name == "title", "Back leaves Explore.")
		press(main.screen, "Start")
		await process_frame
		main.choose_character("man")
		await process_frame
		check(main.level_button("03").disabled, "Campaign locks return.")
		main.level_button("01").pressed.emit()
		await process_frame
		check(main.screen.timer.running and not main.screen.entities.exit.open, "Campaign deadline and work return.")
	main.queue_free()
	for i in range(4):
		await process_frame
	await create_timer(0.25).timeout
	main = MAIN.instantiate()
	main.save_path = SAVE
	root.add_child(main)
	await process_frame
	check(main.screen_name == "title" and root.gui_get_focus_owner().text == "Start", "Reload defaults to campaign.")
	check(main.save.stars("01") == 2 and not main.save.is_unlocked("03"), "Reload preserves campaign progress.")
	main.mobile.enabled = true
	root.size = Vector2i(844, 390)
	main.go_to("title")
	await process_frame
	press(main.screen, "Explore")
	await process_frame
	await process_frame
	for id: String in main.level_ids():
		var button: Button = main.level_button(id)
		check(not button.disabled and root.get_visible_rect().encloses(button.get_global_rect()), "Phone can tap " + id)
	main.queue_free()
	for i in range(4):
		await process_frame
	await create_timer(0.25).timeout
	if FileAccess.file_exists(SAVE):
		DirAccess.remove_absolute(SAVE)
	print("EXPLORE_TEST_COMPLETE: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func press(menu: Node, text: String) -> void:
	for button: Button in menu.find_children("*", "Button", true, false):
		if button.text == text:
			button.pressed.emit()
			return
	check(false, "Missing button: " + text)


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL: ", message)
