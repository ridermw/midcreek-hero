extends SceneTree

const MAIN_SCENE := preload("res://game/main.tscn")
const SAVE_PATH := "user://test-main-save.json"

var checks: int = 0
var failures: int = 0


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(SAVE_PATH)
	var main := MAIN_SCENE.instantiate()
	main.save_path = SAVE_PATH
	root.add_child(main)
	await process_frame
	check(InputMap.has_action(&"jump") and InputMap.has_action(&"pause"), "main installs input actions.")
	check(main.screen_name == "title", "The game starts on the title screen.")
	check(main.audio != null and main.audio.get_parent() == main, "main owns one audio director.")
	check(main.music_name() == "title", "The title screen asks for title music.")
	check(main.get_viewport().gui_get_focus_owner() != null, "The title screen focuses a button.")
	check(main.screen.find_children("Settings", "Button", true, false).size() == 1, "The title screen has a Settings button.")
	main.go_to("settings")
	await process_frame
	check(main.screen_name == "settings" and main.screen.find_children("*", "HSlider", true, false).size() == 2, "Settings shows 2 volume sliders.")
	main.set_volume("music_volume", 0.3)
	main.set_volume("sfx_volume", 0.6)
	check(is_equal_approx(float(main.save.settings["music_volume"]), 0.3), "The music volume is saved.")
	check(is_equal_approx(db_to_linear(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Music"))), 0.3), "The music bus follows the slider.")
	check(main.route_from_query("?route=03") == "03" and main.route_from_query("?route=9") == "" and main.route_from_query("") == "", "Smoke mode parses ?route=0N.")
	check(main.route_from_args(["--route=02"]) == "02" and main.route_from_args(["--x"]) == "", "Smoke mode parses --route=0N.")
	main.go_to("character_select")
	await process_frame
	check(main.screen_name == "character_select", "Character select opens.")
	main.choose_character("woman")
	await process_frame
	check(main.save.character == "woman" and main.screen_name == "level_select", "Choosing a character opens level select.")
	var ids: Array[String] = main.level_ids()
	check(ids.size() >= 1 and ids[0] == "01" and not "00" in ids, "Level select lists shipped levels only.")
	check(main.level_button("01") != null and not main.level_button("01").disabled, "Level 01 is playable.")
	if main.level_button("02") != null:
		check(main.level_button("02").disabled, "Locked levels are disabled.")
	main.start_level("01")
	await process_frame
	check(main.screen_name == "level", "Starting a level opens it.")
	check(main.music_name() == "level1", "The level asks for its own music.")
	main.screen.sound.emit("jump")
	check(main.last_sfx == "jump", "Level sounds reach the audio director.")
	check(main.screen.level_path.ends_with("01-cold-aisle.level") and main.screen.character == "woman", "The level gets its file and character.")
	main.toggle_pause()
	check(paused and main.pause_menu.visible, "Pause stops the tree and shows the menu.")
	main.toggle_pause()
	check(not paused and not main.pause_menu.visible, "Pause again resumes.")
	var pause_buttons: Array[Node] = main.pause_menu.find_children("*", "Button", true, false)
	check(pause_buttons.size() == 4, "The pause menu includes help alongside its existing actions.")
	for button: Button in pause_buttons:
		if button.text == "How to Play":
			continue
		main.toggle_pause()
		main.last_sfx = ""
		button.pressed.emit()
		check(main.last_sfx == "menu_select", "Pause action plays selection audio: " + button.text)
		await process_frame
		check(not paused, "Pause action resumes the tree: " + button.text)
		if main.screen_name != "level":
			main.start_level("01")
			await process_frame
	main.screen.finished.emit({"elapsed": 40.0, "hits": 0, "respawns": 0, "stars": 3, "optional_done": 1, "optional_total": 1})
	await process_frame
	check(main.screen_name == "results", "Finishing a level opens results.")
	check(main.music_name() == "results", "Results ask for results music.")
	check(main.save.stars("01") == 3 and main.save.is_unlocked("02"), "Results are saved and unlock the next level.")
	check(main.screen.stars == 3, "Results show the earned stars.")
	var reloaded := preload("res://game/save_store.gd").new(SAVE_PATH)
	reloaded.load_data()
	check(reloaded.stars("01") == 3 and reloaded.character == "woman", "Progress is written to disk.")
	main.go_to("level_select")
	await process_frame
	check(main.screen_name == "level_select", "Results return to level select.")
	check(main.save.stars("02") == 0 and not main.save.is_unlocked("03"), "Level 2 has no saved progress before the smoke run.")

	main.start_level("02")
	await process_frame
	var interrupted_level = main.screen
	interrupted_level._begin_exit(1, true)
	interrupted_level.finished.emit({"elapsed": 40.0, "hits": 0, "respawns": 0, "stars": 1, "optional_done": 0})
	await process_frame
	check(main.screen_name == "level" and main.save.stars("02") == 1, "Campaign results save before the cosmetic exit completes.")
	var interrupted_progress := preload("res://game/save_store.gd").new(SAVE_PATH)
	interrupted_progress.load_data()
	check(interrupted_progress.stars("02") == 1, "Campaign progress reaches disk before the cosmetic exit completes.")
	main.go_to("level_select")
	await process_frame

	main.quit_after_smoke = false
	var stars_before_smoke: int = main.save.stars("02")
	main.start_smoke("02")
	await process_frame
	main.screen.finished.emit({"elapsed": 1.0, "sla_seconds": 195.0, "hits": 0, "respawns": 0, "stars": 3, "optional_done": 0, "optional_total": 0})
	await process_frame
	check(main.save.stars("02") == stars_before_smoke, "A smoke run does not change saved progress.")
	main.start_smoke("01")
	await process_frame
	check(main.screen_name == "level" and main.route_runner != null, "Smoke mode starts the level with its route.")
	check(AudioServer.is_bus_mute(AudioServer.get_bus_index("Master")), "Smoke mode plays silently.")
	check(main.smoke_status() .begins_with("MIDCREEK SMOKE 01 step="), "Smoke mode reports progress: " + main.smoke_status())
	main.go_to("level_select")
	await process_frame
	check(main.route_runner == null, "Leaving the level stops the route.")
	check(not main.smoke and not AudioServer.is_bus_mute(AudioServer.get_bus_index("Master")), "Leaving smoke mode restores sound and normal play.")
	var reloaded_settings := preload("res://game/save_store.gd").new(SAVE_PATH)
	reloaded_settings.load_data()
	check(is_equal_approx(float(reloaded_settings.settings["sfx_volume"]), 0.6), "Volume settings persist.")
	main.start_level("06")
	await process_frame
	check(main.screen.error_message.is_empty() and main.music_name() == "level1", "Cooling Gallery loads its work and a declared music track.")
	main.save.unlocked.assign(main.level_ids())
	main.go_to("level_select")
	await process_frame
	var scrolls: Array[Node] = main.screen.find_children("*", "ScrollContainer", true, false)
	check(scrolls.size() == 1, "Level selection scrolls without moving its title or Back control.")
	if scrolls.size() == 1:
		var last: Button = main.level_button(main.level_ids().back())
		last.grab_focus()
		await process_frame
		await process_frame
		check(scrolls[0].get_global_rect().intersects(last.get_global_rect()), "The last unlocked level scrolls into view on focus.")
		for device: String in ["keyboard", "gamepad"]:
			main.level_button("01").grab_focus()
			await process_frame
			for step: int in range(main.list_ids().size() - 1 - main.list_ids().find("01")):
				var navigation: InputEvent
				if device == "keyboard":
					var key := InputEventKey.new()
					key.keycode = KEY_DOWN
					navigation = key
				else:
					var button := InputEventJoypadButton.new()
					button.button_index = JOY_BUTTON_DPAD_DOWN
					navigation = button
				navigation.pressed = true
				Input.parse_input_event(navigation)
				await process_frame
				navigation.pressed = false
				Input.parse_input_event(navigation)
				await process_frame
			check(last.has_focus(), device + " navigation reaches the last unlocked level.")
			check(scrolls[0].get_global_rect().encloses(last.get_global_rect()), device + " navigation keeps the whole last button visible.")
		main.level_button("01").grab_focus()
		await process_frame
		await process_frame
		var area: Rect2 = scrolls[0].get_global_rect()
		var previous_touch := Input.emulate_touch_from_mouse
		var previous_mouse := Input.emulate_mouse_from_touch
		Input.emulate_touch_from_mouse = true
		Input.emulate_mouse_from_touch = true
		check(DisplayServer.is_touchscreen_available(), "The test enables the engine's supported touchscreen emulation.")
		for gesture: int in range(4):
			var start := Vector2(area.end.x - 35, area.end.y - 30)
			var touch := InputEventMouseButton.new()
			touch.button_index = MOUSE_BUTTON_LEFT
			touch.button_mask = MOUSE_BUTTON_MASK_LEFT
			touch.position = start
			touch.global_position = start
			touch.pressed = true
			root.push_input(touch, true)
			await process_frame
			var drag := InputEventMouseMotion.new()
			drag.button_mask = MOUSE_BUTTON_MASK_LEFT
			drag.position = start - Vector2(0, 280)
			drag.global_position = drag.position
			drag.relative = Vector2(0, -280)
			root.push_input(drag, true)
			await process_frame
			touch.position = drag.position
			touch.global_position = drag.position
			touch.button_mask = 0
			touch.pressed = false
			root.push_input(touch, true)
			await process_frame
		check(scrolls[0].scroll_vertical > 0, "Touch gestures scroll the real level list.")
		check(scrolls[0].get_global_rect().encloses(last.get_global_rect()), "Touch scrolling exposes the last unlocked level.")
		Input.emulate_touch_from_mouse = previous_touch
		Input.emulate_mouse_from_touch = previous_mouse
	check(not main.level_ids().has("11") and main.level_ids().size() == 10, "Level select lists levels 01 to 10 only.")
	check(main.screen.find_children("*", "Button", true, false).all(func(button: Button) -> bool: return button.text != "Final score"), "The final score is not offered before level 10 is finished.")
	for id: String in main.level_ids():
		if id != "04":
			main.save.record(id, 3, 60.0, 0)
	main.start_level("10")
	await process_frame
	check(main.screen.error_message.is_empty(), "The last campaign level loads.")
	main.screen.finished.emit({"elapsed": 50.0, "hits": 0, "respawns": 0, "stars": 3, "optional_done": 0, "optional_total": 0})
	await process_frame
	check(main.screen_name == "results" and main.save.stars("10") == 3 and main.next_playable("10").is_empty(), "Level 10 shows its results and ends progression.")
	var final_buttons: Array[Node] = main.screen.find_children("*", "Button", true, false)
	check(not final_buttons.any(func(button: Button) -> bool: return button.text == "Next work order"), "The last result does not offer a nonexistent next level.")
	for button: Button in final_buttons:
		if button.text == "Final score":
			button.pressed.emit()
	await process_frame
	check(main.screen_name == "final", "The last result leads to the final screen.")
	var summary: Dictionary = main.screen.summary
	check(summary["unfinished"] == ["04"] and summary["grade"] == "" and summary["stars"] == 27, "An unfinished level is listed and earns no grade.")
	main.save.record("04", 3, 60.0, 0)
	main.go_to("level_select")
	await process_frame
	check(main.screen.final_button != null, "The level list reopens the final screen once level 10 is finished.")
	main.screen.final_button.pressed.emit()
	await process_frame
	check(main.screen_name == "final" and main.screen.summary["grade"] == "S" and main.screen.summary["stars"] == 30, "Every star earns an S.")
	main.queue_free()
	for i: int in range(4):
		await process_frame
	# The audio server releases stopped playbacks on its own thread.
	await create_timer(0.25).timeout
	DirAccess.remove_absolute(SAVE_PATH)
	print("MAIN_FLOW_TEST_COMPLETE: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)
