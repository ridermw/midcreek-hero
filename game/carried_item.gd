extends Node2D

# The object the hero is holding. It is placed relative to the body (the
# player's feet), never to an animation frame, so any hero frame can change
# without moving it. Facing is +1 or -1; the pose follows the clip name.
# A climbing hero faces the ladder, so the object is then carried on the back, in view.

const MAX_SIZE := 36.0
const TALL_SCALE := 0.5
const TALL_HEIGHT := 64.0
const FLY_SECONDS := 0.18
const POP := 0.3
const RELEASE_SECONDS := 0.2
const CHEST := Vector2(5.0, -32.0)
const SLIDING := Vector2(11.0, -12.0)
const CLIMBING := Vector2(0.0, -34.0)
const SIDE := Vector2(17.0, -32.0)

var art: RefCounted
var kind := ""
var reduced_motion := false
var icon := Sprite2D.new()
var _bounds := {}
var _facing := 1.0
var _clip: StringName = &"idle"
var _from := Vector2.ZERO
var _fly := FLY_SECONDS
var _flying := false


func _ready() -> void:
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.visible = false
	add_child(icon)


# The painted part of a sprite, since cells carry empty margins that would leave the object low or off the chest.
func bounds(texture: Texture2D) -> Rect2:
	if not _bounds.has(texture):
		var rect := Rect2(Vector2.ZERO, texture.get_size())
		var image := texture.get_image()
		if image != null and not image.is_empty():
			var used := image.get_used_rect()
			if used.size.x > 0 and used.size.y > 0:
				rect = Rect2(used)
		_bounds[texture] = rect
	return _bounds[texture]


func held_scale(texture: Texture2D) -> float:
	var size := bounds(texture).size
	if size.y > TALL_HEIGHT:
		return TALL_SCALE
	return minf(1.0, MAX_SIZE / maxf(size.x, size.y))


func fit(sprite: Sprite2D, texture: Texture2D) -> void:
	sprite.texture = texture
	sprite.scale = Vector2.ONE * held_scale(texture)
	var rect := bounds(texture)
	sprite.offset = texture.get_size() / 2.0 - (rect.position + rect.size / 2.0)


func resting_position() -> Vector2:
	var spot := CHEST
	if icon.texture != null and bounds(icon.texture).size.y > TALL_HEIGHT:
		spot = SIDE
	elif _clip == &"slide":
		spot = SLIDING
	elif _clip == &"climb":
		spot = CLIMBING
	return Vector2(spot.x * _facing, spot.y)


func pose(facing: float, clip: StringName) -> void:
	_facing = facing
	_clip = clip
	icon.flip_h = facing < 0.0
	if not _flying:
		icon.position = resting_position()


func hold(item: String, from_world: Variant = null) -> void:
	kind = item
	var texture := _texture(item)
	icon.visible = texture != null
	if texture == null:
		icon.texture = null
		return
	fit(icon, texture)
	icon.position = resting_position()
	_flying = false
	if from_world is Vector2 and not reduced_motion:
		_from = to_local(from_world)
		_fly = 0.0
		_flying = true
		icon.position = _from


func clear() -> void:
	kind = ""
	icon.visible = false
	icon.texture = null
	_flying = false


func release(item: String, to_world: Vector2) -> void:
	# A copy leaves the hands for the machine or shelf while the hero's hands change.
	var texture := _texture(item)
	if texture == null or reduced_motion or not is_inside_tree():
		return
	var ghost := Sprite2D.new()
	fit(ghost, texture)
	ghost.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	ghost.top_level = true
	ghost.global_position = icon.global_position if icon.visible else global_position + CHEST
	add_child(ghost)
	var tween := ghost.create_tween()
	tween.tween_property(ghost, "global_position", to_world, RELEASE_SECONDS)
	tween.parallel().tween_property(ghost, "modulate:a", 0.0, RELEASE_SECONDS)
	tween.tween_callback(ghost.queue_free)


func settle() -> void:
	_flying = false
	icon.position = resting_position()


func _process(delta: float) -> void:
	if not _flying:
		return
	_fly += delta
	var progress := clampf(_fly / FLY_SECONDS, 0.0, 1.0)
	var base := Vector2.ONE * held_scale(icon.texture)
	icon.position = _from.lerp(resting_position(), progress)
	icon.scale = base * (1.0 + POP * sin(PI * progress))
	if progress >= 1.0:
		_flying = false
		icon.scale = base


func _texture(item: String) -> Texture2D:
	if art == null or item.is_empty():
		return null
	var group := "props" if item in ["psu", "dimm"] else "work"
	return art.texture(group, item) if art.has(group, item) else null
