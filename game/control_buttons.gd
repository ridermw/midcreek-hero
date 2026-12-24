extends Control

const ControlIcons = preload("res://game/control_icons.gd")
const ControlPrompt = preload("res://game/control_prompt.gd")
const RADIUS := 22.0
# A sits higher, near the right edge; B sits lower and to its left. The positions never change.
const A_CENTER := Vector2(920, 586)
const B_CENTER := Vector2(862, 640)

var model: Dictionary = {}
var display := "keyboard"


func _init() -> void:
	size = Vector2(960, 720)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func show_model(value: Dictionary, device: String) -> void:
	if value == model and device == display:
		return
	model = value.duplicate(true)
	display = device
	visible = display != "touch"
	queue_redraw()


func _draw() -> void:
	if model.is_empty():
		return
	var font := get_theme_default_font()
	var a: Dictionary = model["a"]
	var b: Dictionary = model["b"]
	ControlIcons.draw_button(self, "jump", A_CENTER, RADIUS, ControlIcons.GREEN, a["enabled"], false)
	ControlIcons.draw_button(self, b["icon"], B_CENTER, RADIUS, ControlIcons.ORANGE, b["enabled"], b["hold"])
	_label(font, ControlPrompt.graphic("jump", display).get("label", ""), A_CENTER)
	_label(font, ControlPrompt.graphic("interact", display).get("label", ""), B_CENTER)


func _label(font: Font, text: String, center: Vector2) -> void:
	draw_string(font, center + Vector2(-40, RADIUS + 18), text, HORIZONTAL_ALIGNMENT_CENTER, 80, 14, Color.WHITE)
