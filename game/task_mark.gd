extends Control

const CueMarks = preload("res://game/cue_marks.gd")
const TaskSystem = preload("res://game/task_system.gd")
const SIZE := Vector2(24, 24)

var type_index := 0
var required := true


func _init() -> void:
	custom_minimum_size = SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE


# Every kind of job has its own shape, and two kinds that share a shape differ in colour.
func show_type(type: String, is_required: bool) -> void:
	type_index = maxi(0, TaskSystem.TYPES.find(type))
	required = is_required
	queue_redraw()


func mark_color() -> Color:
	var color := CueMarks.order_color(type_index % 6 + type_index / 6)
	color.a = 1.0 if required else 0.55
	return color


func _draw() -> void:
	CueMarks.order_mark(self, SIZE / 2.0, type_index, mark_color())
