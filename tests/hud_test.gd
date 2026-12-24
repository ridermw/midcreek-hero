extends SceneTree

const Health = preload("res://game/health.gd")
const SlaTimer = preload("res://game/sla_timer.gd")
const TaskSystem = preload("res://game/task_system.gd")
const CueMarks = preload("res://game/cue_marks.gd")
const Hud = preload("res://game/hud.gd")
const SpriteLibrary = preload("res://game/sprite_library.gd")

var checks: int = 0
var failures: int = 0


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var hud := Hud.new()
	var art := SpriteLibrary.new()
	art.load_group("ui")
	hud.art = art
	root.add_child(hud)
	var health := Health.new()
	var timer := SlaTimer.new()
	var tasks := TaskSystem.new()
	tasks.add_task("r1", "repair", true)
	tasks.add_task("f1", "fetch", false, "Fix")
	timer.start(125.0)
	hud.bind(health, timer, tasks)
	check(hud.health_shown() == 5, "HUD shows 5 full segments.")
	health.damage()
	check(hud.health_shown() == 4, "HUD follows damage.")
	check(hud.segments[4].texture == art.texture("ui", "health-empty"), "Empty segments use the empty icon.")
	check(hud.timer_label.text == "02:05", "Timer shows minutes and seconds.")
	check(Hud.format_time(29.2) == "00:30", "format_time rounds up.")
	check(hud.get_node("Panel") is ColorRect, "A dark panel sits behind the HUD text.")
	var expected: Array[String] = ["[ ] Repair rack R1", "[ ] Fix (optional)"]
	check(hud.task_lines() == expected, "Task list shows open tasks.")
	tasks.complete("r1")
	check(hud.task_lines()[0] == "[x] Repair rack R1", "Task list marks done tasks.")
	check(hud.task_icon(0) == art.texture("ui", "task-done"), "Done tasks show the done icon.")
	check(hud.task_list.get_child(0).get_child(1).text == "Repair rack R1", "Labels do not repeat the checkbox.")
	hud.show_stars(3)
	var before := hud.get_child_count()
	hud.show_stars(2)
	check(hud.get_child_count() == before, "show_stars reuses one row.")
	check(hud.star_icons.size() == 3 and hud.star_icons[1].texture == art.texture("ui", "star-on") and hud.star_icons[2].texture == art.texture("ui", "star-off"), "Results show earned stars.")
	timer.tick(100.0)
	hud.update_timer()
	var shown := hud.timer_label.modulate
	check(Color(shown.r, shown.g, shown.b) == Hud.WARNING_COLOR, "Timer turns red at 30 s or less.")
	check(hud.warning_label.visible and hud.warning_label.text == "TIME LOW", "Warning adds a text cue at 30 s.")
	hud.reduced_motion = true
	hud.update_timer()
	check(hud.timer_label.modulate.a == 1.0, "Reduced motion stops the timer pulse.")
	hud.set_panel_buttons({
		"a": {"icon": "next", "enabled": true, "ring": "extra", "fill": 0.0, "label": "Next"},
		"b": {"icon": "magnifier", "enabled": true, "ring": "", "fill": 0.0, "label": "Open"},
	}, true)
	hud.control_buttons.show_model(hud.prompt_model(), "keyboard")
	check(is_equal_approx(hud.control_buttons._glow_amount(), 0.5), "Desktop button glow is steady in reduced-motion mode.")
	timer.restore(31.0)
	hud.update_timer()
	check(not hud.warning_label.visible and hud.timer_label.modulate == Color.WHITE, "No warning at 31 s.")
	var strip := hud.get_node("StatusStrip") as Control
	check(absf(strip.get_global_rect().get_center().x - 480.0) < 1.0 and strip.position.y < 16.0, "Health and the countdown sit at the top center.")
	check(strip.get_global_rect().encloses(hud.timer_label.get_global_rect()) and strip.get_global_rect().encloses(hud.health_bar.get_global_rect()), "The strip holds health and the countdown.")
	check(hud.timer_label.get_theme_font_size("font_size") >= 28, "The countdown is large.")
	check(not strip.get_global_rect().intersects((hud.get_node("Panel") as Control).get_global_rect()), "Health and time do not overlap the task list.")
	tasks.add_task("bay-b", "extinguish_fire", true, "Extinguish the second equipment bay")
	hud.refresh_tasks()
	await process_frame
	await process_frame
	var long_label := hud.task_list.get_child(2).get_child(1) as Label
	check(long_label.autowrap_mode == TextServer.AUTOWRAP_WORD_SMART, "Long task labels wrap in the task column.")
	check(long_label.size_flags_horizontal & Control.SIZE_EXPAND_FILL, "Task labels expand to the remaining row width.")
	check(not strip.get_global_rect().intersects(long_label.get_global_rect()), "Long task labels stay clear of the status strip.")
	check(not strip.get_global_rect().intersects((hud.get_node("Panel") as Control).get_global_rect()), "The task panel stays clear of the status strip after layout.")
	hud.show_message("Stars: 3")
	check(hud.message_label.visible and hud.message_label.text == "Stars: 3", "show_message shows text.")
	for i: int in range(3):
		tasks.add_task("extra%d" % i, "repair", true)
	hud.refresh_tasks()
	hud.set_carry("Carrying PSU")
	await process_frame
	await process_frame
	check(not hud.carry_label.visible and hud.carry_label.text == "Carrying PSU", "The carried part is not written on screen but its text is kept for screen readers.")
	check(hud.prompt_label.accessibility_description.contains("Carrying PSU"), "Native screen readers can find the held-item description.")
	hud.visual_cues = true
	hud.refresh_tasks()
	check(hud.task_list.visible and not (hud.task_list.get_child(0).get_child(1) as Label).visible, "Cue mode keeps task icons while hiding task labels.")
	check(hud.prompt_label.accessibility_description.contains("Tasks: [x] Repair rack R1"), "Cue mode keeps task instructions in the native screen-reader description.")
	var marks: Array[Dictionary] = []
	for row: Node in hud.task_list.get_children():
		var mark := row.get_child(2) as Control
		marks.append({"type": mark.type_index, "color": mark.mark_color()})
	check(marks[0]["type"] != marks[1]["type"] and marks[0]["color"] != marks[1]["color"], "Cue mode tells a repair job from a fetch job by a picture.")
	check((marks[1]["color"] as Color).a < 1.0 and (marks[0]["color"] as Color).a == 1.0, "Cue mode dims optional jobs.")
	check(hud.task_list.get_child(0).get_child(2).custom_minimum_size.x > 0, "Every cue-mode task row has a visible picture.")
	await process_frame
	check((hud.get_node("Panel") as Control).size.x < 120.0, "The task panel hugs the pictures instead of leaving an empty box.")
	tasks.add_task("cool", "restore_cooling", true)
	tasks.add_task("leak", "contain_leak", true)
	hud.refresh_tasks()
	var cooling := hud.task_list.get_child(hud.task_list.get_child_count() - 2).get_child(2)
	var leak := hud.task_list.get_child(hud.task_list.get_child_count() - 1).get_child(2)
	check(cooling.shape_index() == 1 and cooling.mark_color() == CueMarks.order_color(1), "A work order's picture matches its station cue (the second work order here).")
	check(leak.shape_index() == 2 and leak.mark_color() == CueMarks.order_color(2), "The next work order's picture matches the third station cue.")
	tasks.complete("f1")
	check(hud.prompt_label.accessibility_description.contains("[x] Fix (optional)"), "Task completion refreshes the accessible task description.")
	hud.show_training()
	hud.refresh_tasks()
	check(not hud.task_list.visible, "Training keeps task labels hidden after a task refresh.")
	var explore := Hud.new()
	explore.art = art
	root.add_child(explore)
	explore.show_explore()
	check(explore.timer_label.text == "Explore" and explore.warning_label.text == "No timer or damage" and not explore.health_bar.visible, "Explore shows no countdown or health.")
	explore.queue_free()
	hud.queue_free()
	await process_frame
	print("HUD_TEST_COMPLETE: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)
