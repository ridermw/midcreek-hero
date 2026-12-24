extends Node2D

const RANGE_X := 40.0

var task_id: String = ""
var done: bool = false
var state: String = "idle"
# How far the plug is in while the reel-in panel is open, 0 to 1.
var progress: float = 0.0
var art: RefCounted


func in_range(feet: Vector2) -> bool:
	return absf(feet.x - position.x) <= RANGE_X and absf(feet.y - position.y) <= 16.0


func set_reeling(value: float) -> void:
	state = "active"
	progress = value
	queue_redraw()


func cancel() -> void:
	_reset()


func finish() -> void:
	done = true
	_reset()


func capture_state() -> Dictionary:
	return {"done": done}


func restore_state(saved: Dictionary) -> void:
	done = bool(saved["done"])
	_reset()


func _reset() -> void:
	state = "idle"
	progress = 0.0
	queue_redraw()


func _draw() -> void:
	if art != null and art.has("tiles", "cable-port"):
		draw_texture(art.texture("tiles", "cable-port"), Vector2(-16, -72))
	else:
		draw_rect(Rect2(-16, -72, 32, 32), Color(0.3, 0.35, 0.4))
	var light := Color(0.16, 0.68, 0.39) if done else Color(0.98, 0.7, 0.15)
	draw_rect(Rect2(-3, -80, 6, 6), light)
	if state == "active":
		draw_rect(Rect2(-13, -38, 26, 4), Color(0.25, 0.28, 0.3))
		draw_rect(Rect2(-13, -38, 26.0 * progress, 4), Color(0.6, 0.95, 0.3))
