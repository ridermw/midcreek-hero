extends SceneTree

const MAIN := preload("res://game/main.tscn")
const Prompt = preload("res://game/control_prompt.gd")
var checks := 0
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var main := MAIN.instantiate()
	main.save_path = "user://help-test.json"
	root.add_child(main)
	await process_frame
	check(has_button(main.screen, "How to Play"), "Title exposes How to Play.")
	check(main.has_method("open_help"), "Help has a pause-safe entry point.")
	if main.has_method("open_help"):
		var title: Node = main.screen
		main.open_help()
		check(main.help_view != null and main.screen == title, "Title help preserves its return screen.")
		check(main.help_view.page_count() == 12, "Help pages cover controls, original tasks, and all six expansion tasks.")
		var authored: Array = main.help_view.pages.duplicate(true)
		main.help_view.pages[1] = authored[6]
		main.help_view.page_index = 1
		main.help_view._show_page()
		check(main.art.has("work", "spool"), "Expansion help loads its art by task identity, not page position.")
		main.help_view.pages = authored
		main.help_view.page_index = 0
		main.help_view._show_page()
		var browser: Dictionary = main.mobile.menu_model()
		check(browser["screen"] == "help" and browser.has("help"), "Phone receives the same help model.")
		check(browser["help"]["controls"].size() == 7, "Phone controls include movement, A, B and pause.")
		main.save.settings["control_display"] = "touch"
		main.help_view._show_page()
		var layout = main.help_view.get("touch_layout")
		check(layout is Control and layout.is_inside_tree(), "Touch help pictures where the joystick and buttons appear.")
		check(
			not layout.accessibility_description.contains("Slide") and layout.accessibility_description.contains("B, the orange button below and left of A"),
			"Touch control layout names only A and B."
		)
		check(main.help_view.find_children("*", "GridContainer", true, false).is_empty(), "Touch help drops the list of removed direction buttons.")
		var touch_text := "\n".join(main.mobile.menu_model()["help"]["controls"].map(func(c: Dictionary) -> String: return c["description"]))
		check(touch_text.contains("left half") and touch_text.contains("orange button") and not touch_text.contains("Hold Left"), "Touch help teaches the joystick and contextual buttons.")
		check(not touch_text.contains("Slide") and not touch_text.contains("slide"), "Touch help no longer mentions Slide.")
		check(touch_text.contains("direction buttons") and not touch_text.contains("Repair and Diagnose"), "Touch help keeps the screen reader movement note and drops the old buttons.")
		check(Prompt.render(Prompt.make("move_right", "hold", "approach the rack"), "touch")["description"] == "Drag right to approach the rack", "Touch demonstrations describe joystick movement.")
		main.save.settings.erase("control_display")
		main.help_view._show_page()
		main.close_help()
		check(main.screen == title and not paused, "Back from title help returns to title.")
		main.start_level("01")
		await process_frame
		var level: Node = main.screen
		main.toggle_pause()
		var elapsed: float = level.timer.elapsed
		var position: Vector2 = level.player.position
		var task_state: Array = level.tasks.completed_ids()
		check(has_button(main.pause_menu, "How to Play"), "Escape pause exposes How to Play.")
		main.open_help()
		check(paused and not main.pause_menu.visible and main.screen == level, "Help overlays, rather than replaces or resumes, the paused level.")
		main.mobile.enabled = true
		var saved_size := root.size
		var saved_scale := root.content_scale_factor
		var saved_aspect := root.content_scale_aspect
		root.size = Vector2i(480, 320)
		root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
		root.content_scale_factor = 1.25
		main.save.settings["control_display"] = "touch"
		main.help_view.page_index = 0
		main.help_view._show_page()
		await process_frame
		var phone_instructions: Array = main.help_view._column.find_children("*", "Label", true, false).filter(
			func(label: Label) -> bool: return label.text == main.help_view.pages[0]["instructions"]
		)
		var fitted_width: float = root.get_visible_rect().size.x
		check(
			not phone_instructions.is_empty()
			and phone_instructions[0].custom_minimum_size.x < 960.0
			and is_equal_approx(main.help_view.size.x, fitted_width)
			and is_equal_approx(phone_instructions[0].custom_minimum_size.x, fitted_width),
			"Touch help instructions use the fitted width on a 480 pixel landscape phone."
		)
		root.size = saved_size
		root.content_scale_factor = saved_scale
		root.content_scale_aspect = saved_aspect
		var taught: Array[String] = []
		for page: int in range(1, main.help_view.page_count()):
			check(activate(main.mobile, main.mobile.menu_model(), "Next"), "Phone Next navigates the real help view.")
			browser = main.mobile.menu_model()
			check(main.help_view.demo != null and main.help_view.demo.is_inside_tree(), "Phone task pages show the in-game demonstration.")
			check(not browser["help"]["instructions"].is_empty(), "Phone has equivalent ordered task instructions.")
			check(main.help_view.demo.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST, "Native help preserves pixel edges when it scales hero and prop art.")
			var native: Dictionary = main.help_view.demo.snapshot(0.0)
			var looped: Dictionary = main.help_view.demo.snapshot(main.help_view.demo.duration())
			check(native == looped, "Task demonstration loops predictably.")
			check(main.help_view.demo.snapshot(1.4) != native, "Task demonstration advances its existing hero frames or phase.")
			check(main.help_view.demo.snapshot(8.0, true) == native, "Reduced-motion demonstration is static, with instructions retained.")
			taught.append(browser["help"]["id"])
			await check_stable_demo_layout(main.help_view)
		for task: String in ["repair", "fetch", "diagnose_repair", "reseat", "switch", "run_cable", "assemble_rack", "extinguish_fire", "restore_cooling", "contain_leak", "restore_power"]:
			check(task in taught, "Help teaches task " + task)
		main.route_runner = preload("res://game/route_runner.gd").new([{"wait": 0.1}])
		await create_timer(0.2).timeout
		check(level.timer.elapsed == elapsed and level.player.position == position and level.tasks.completed_ids() == task_state, "Time, position and task state remain intact during help.")
		check(main.route_runner.index == 0, "Help also pauses a live smoke route rather than advancing its inputs.")
		main.route_runner = null
		var event := InputEventAction.new()
		event.action = "pause"
		event.pressed = true
		main._unhandled_input(event)
		check(main.help_view == null and paused and main.pause_menu.visible and main.screen == level, "Escape returns to pause, never gameplay or a new level.")
		main.open_help()
		check(activate(main.mobile, main.mobile.menu_model(), "Back"), "Phone Back closes help.")
		check(paused and main.screen == level, "Back follows the same pause-safe path.")
		main.toggle_pause()
		check(not paused and main.screen == level, "Only Resume continues the original level.")
	main.queue_free()
	await process_frame
	await create_timer(0.3).timeout
	if FileAccess.file_exists("user://help-test.json"):
		DirAccess.remove_absolute("user://help-test.json")
	print("HELP_TEST_COMPLETE: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func has_button(source: Node, text: String) -> bool:
	for button: Button in source.find_children("*", "Button", true, false):
		if button.text == text:
			return true
	return false


func activate(bridge: Node, model: Dictionary, text: String) -> bool:
	for control: Dictionary in model["controls"]:
		if control.get("text") == text:
			return bridge.command({"type": "menu", "revision": model["revision"], "id": control["id"]})
	return false


func check_stable_demo_layout(view: Control) -> void:
	view.set_process(false)
	view.demo.set_process(false)
	var first: Array = []
	var seconds := 0.0
	for phase: Dictionary in view.demo.steps:
		view.demo.clock = seconds + 0.01
		view._process(0.0)
		for i: int in range(3):
			await process_frame
		var positions: Array = [view._column.global_position.y, view.demo.global_position.y]
		for button: Button in view.find_children("*", "Button", true, false):
			positions.append(button.global_position.y)
		if first.is_empty():
			first = positions
		else:
			check(positions == first, "Changing demo cue or completing the task must not move the title, demonstration or navigation.")
		seconds += phase["seconds"]


func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		print("FAIL: " + message)
