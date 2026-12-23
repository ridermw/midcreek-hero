extends SceneTree

const LEVEL_SCENE := preload("res://game/level.tscn")
# A landscape phone at 844 x 390 shows about 780 world px across at the 2x camera.
const PHONE_SIZE := Vector2i(1557, 720)
const PHONE_VIEW_WIDTH := 780.0
var checks: int = 0
var failures: int = 0


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	root.size = PHONE_SIZE
	await process_frame
	for name: String in ["01-cold-aisle", "06-cooling-gallery", "07-operations-suite"]:
		var level := LEVEL_SCENE.instantiate()
		level.level_path = "res://levels/%s.level" % name
		root.add_child(level)
		check(level.error_message.is_empty(), name + " loads: " + level.error_message)
		check(level.get_viewport_rect().size.x / 2.0 >= PHONE_VIEW_WIDTH - 2.0, name + " is checked at a phone-wide view.")
		for layer_name: String in ["Far", "Equipment"]:
			check_layer(level, name, layer_name, PHONE_VIEW_WIDTH)
		root.size = Vector2i(2400, 720)
		await process_frame
		for layer_name: String in ["Far", "Equipment"]:
			check_layer(level, name, layer_name, 1200.0)
		root.size = PHONE_SIZE
		level.queue_free()
		await process_frame
	print("BACKGROUND_REPEAT_TEST_COMPLETE: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


# Copies spread around the source, so each side needs a full view plus one period.
func check_layer(level: Node, name: String, layer_name: String, view_width: float) -> void:
	var layer := level.get_node("World/" + layer_name) as Parallax2D
	var each_side := float(layer.repeat_times / 2) * layer.repeat_size.x
	check(each_side >= view_width + layer.repeat_size.x, "%s %s repeats %d x %.0f px, which cannot fill a %.0f px view." % [name, layer_name, layer.repeat_times, layer.repeat_size.x, view_width])


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)
		print("FAIL: " + message)
