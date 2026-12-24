extends StaticBody2D

const TILE := 32.0
const HEIGHT := 96.0
const CEILING_LAYER := 4

var art: RefCounted
var task_id := ""
var open := false


func _ready() -> void:
	collision_layer = 1 | CEILING_LAYER
	var shape := CollisionShape2D.new()
	var box := RectangleShape2D.new()
	box.size = Vector2(TILE, HEIGHT)
	shape.shape = box
	shape.position = Vector2(0, -HEIGHT / 2.0)
	shape.name = "Shape"
	add_child(shape)


func set_open(value: bool) -> void:
	if value == open:
		return
	open = value
	get_node("Shape").set_deferred("disabled", value)
	queue_redraw()


func _draw() -> void:
	if art != null:
		draw_texture(art.texture("tiles", "exit-open" if open else "exit-closed"), Vector2(-32, -HEIGHT))
		return
	draw_rect(Rect2(-16, -HEIGHT, TILE, HEIGHT), Color(0.2, 0.62, 0.35, 0.5) if open else Color(0.45, 0.12, 0.12))
