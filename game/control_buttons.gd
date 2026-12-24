extends Control

const ControlIcons = preload("res://game/control_icons.gd")
const ControlPrompt = preload("res://game/control_prompt.gd")
const RADIUS := 22.0
# A sits higher, near the right edge; B sits lower and to its left. The positions never change.
const A_CENTER := Vector2(920, 586)
const B_CENTER := Vector2(862, 640)

var model: Dictionary = {}
var display := "keyboard"
var _clock := 0.0


func _init() -> void:
	size = Vector2(960, 720)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


# Rings and the glow move, so the buttons redraw every frame only while the mini-game panel is open.
func _process(delta: float) -> void:
	if visible and model.get("paused", false):
		_clock += delta
		queue_redraw()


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
	var glow := _glow_amount()
	ControlIcons.draw_button(self, a["icon"], A_CENTER, RADIUS, ControlIcons.GREEN, a["enabled"], a.get("hold", false), a.get("ring", ""), a.get("fill", 0.0), glow, _clock)
	ControlIcons.draw_button(self, b["icon"], B_CENTER, RADIUS, ControlIcons.ORANGE, b["enabled"], b["hold"], b.get("ring", ""), b.get("fill", 0.0), glow, _clock)
	if model.get("quiet", false):
		return
	_label(font, ControlPrompt.graphic("jump", display).get("label", ""), A_CENTER)
	_label(font, ControlPrompt.graphic("interact", display).get("label", ""), B_CENTER)


func _glow_amount() -> float:
	if not model.get("glow", false):
		return 0.0
	if model.get("reduced_motion", false):
		return 0.5
	return 0.5 + 0.5 * sin(_clock * 6.0)


func _label(font: Font, text: String, center: Vector2) -> void:
	draw_string(font, center + Vector2(-40, RADIUS + 18), text, HORIZONTAL_ALIGNMENT_CENTER, 80, 14, Color.WHITE)
