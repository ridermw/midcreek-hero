extends SceneTree

const LEVEL_SCENE := preload("res://game/level.tscn")
const LEVELS := [
	"01-cold-aisle", "02-hot-aisle", "03-cable-jungle", "04-power-room", "05-outage-night",
	"06-cooling-gallery", "07-operations-suite", "08-fiber-exchange", "09-loading-yard", "10-fire-response-hall",
]
const EYE_LEVEL_ABOVE_FEET := 62.0
const FAR_FLOOR_ABOVE_FEET := 31.0
var checks: int = 0
var failures: int = 0


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	for name: String in LEVELS:
		var level := LEVEL_SCENE.instantiate()
		level.level_path = "res://levels/%s.level" % name
		root.add_child(level)
		check(level.error_message.is_empty(), name + " loads: " + level.error_message)
		var feet_y := float(level.level["height"] * 32 - 32)
		var far := level.get_node("World/Far") as Parallax2D
		var equipment := level.get_node("World/Equipment") as Parallax2D
		var far_sprite := _sprite(far)
		var equipment_sprite := _sprite(equipment)
		check(far_sprite.scale.x <= equipment_sprite.scale.x, name + " far layer is not drawn larger than the equipment in front.")
		check(equipment_sprite.scale.x <= 1.0, name + " equipment is not larger than the hero's world.")
		check(far_sprite.has_meta("floor_y"), name + " far layer declares a floor line.")
		if far_sprite.has_meta("floor_y"):
			var above: float = feet_y - float(far_sprite.get_meta("floor_y"))
			check(absf(above - FAR_FLOOR_ABOVE_FEET) <= 2.0, name + " far floor line is about 31 px above the feet, got %.1f." % above)
		check(equipment_sprite.has_meta("floor_y"), name + " equipment declares a floor line.")
		if equipment_sprite.has_meta("floor_y"):
			var behind: float = feet_y - float(equipment_sprite.get_meta("floor_y"))
			check(behind >= 0.0 and behind <= 12.0, name + " equipment floor line is just behind the feet, got %.1f." % behind)
		check(far.scroll_scale.x == 0.5, name + " far layer scrolls at 0.5.")
		check(equipment.scroll_scale.x >= 0.8 and equipment.scroll_scale.x <= 0.9, name + " equipment scrolls at 0.8 to 0.9.")
		check(far.scroll_scale.x < equipment.scroll_scale.x, name + " smaller layers scroll slower.")
		var top: float = far_sprite.position.y
		var filled := false
		var seamless := false
		for child in far.get_children():
			if child.name == "Fill" and child is Sprite2D:
				var fill_sprite := child as Sprite2D
				if fill_sprite.position.y <= level.camera.limit_top and fill_sprite.position.y + fill_sprite.scale.y >= top:
					filled = true
				var edge_image: Image = fill_sprite.texture.get_image()
				var far_image: Image = far_sprite.texture.get_image()
				seamless = edge_image.get_width() == far_image.get_width()
				for x in far_image.get_width():
					if edge_image.get_pixel(x, 0) != far_image.get_pixel(x, 0):
						seamless = false
						break
		check(filled, name + " fills the space above the far picture.")
		check(seamless, name + " fill continues the far picture's top edge without a seam.")
		level.queue_free()
		await process_frame
	print("BACKGROUND_PERSPECTIVE_TEST_COMPLETE: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func _sprite(parent: Node) -> Sprite2D:
	for child in parent.get_children():
		if child is Sprite2D and child.name != "Fill":
			return child
	return null


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)
