extends SceneTree

const MAIN_SCENE := preload("res://game/main.tscn")
const SAVE_PATH := "user://test-hero-names-save.json"

var checks: int = 0
var failures: int = 0


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(SAVE_PATH)
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	file.store_string('{"version": 1, "character": "woman", "unlocked": ["01"]}')
	file.close()
	var main := MAIN_SCENE.instantiate()
	main.save_path = SAVE_PATH
	root.add_child(main)
	await process_frame
	main.go_to("character_select")
	await process_frame
	var labels: Array[String] = []
	for button: Button in main.screen.find_children("*", "Button", true, false):
		labels.append(button.text)
		check(button.accessibility_name.is_empty() or button.accessibility_name == button.text, "Button '%s' has matching screen reader text." % button.text)
	check("Max" in labels and "Jo" in labels, "The hero screen offers Max and Jo.")
	check("Man" not in labels and "Woman" not in labels, "The hero screen no longer shows Man or Woman.")
	var focused := main.get_viewport().gui_get_focus_owner() as Button
	check(focused != null and focused.text == "Jo", "An older save with the woman id still selects Jo.")
	main.choose_character("woman")
	check(main.save.character == "woman", "Saved ids stay unchanged.")
	main.queue_free()
	for i: int in range(4):
		await process_frame
	await create_timer(0.25).timeout
	DirAccess.remove_absolute(SAVE_PATH)
	print("HERO_NAMES_TEST_COMPLETE: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)
