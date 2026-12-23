extends RefCounted

const LOOK_AHEAD := 48.0
const LOOK_SPEED := 160.0
const MOVING_SPEED := 20.0
# Vertical band the hero may use before the camera follows; a normal jump stays mostly inside it.
const BAND_ABOVE := 72.0
const BAND_BELOW := 24.0
const SETTLE_SPEED := 360.0

var look: float = 0.0
var anchor_y: float = 0.0
var _direction: float = 1.0


func snap(feet: Vector2) -> Vector2:
	look = 0.0
	anchor_y = feet.y
	return Vector2(roundf(feet.x), roundf(anchor_y))


# Returns the whole-pixel camera centre for the hero's feet.
func follow(feet: Vector2, velocity_x: float, facing: float, grounded: bool, delta: float) -> Vector2:
	if absf(velocity_x) > MOVING_SPEED:
		_direction = signf(velocity_x)
	elif facing != 0.0 and absf(look) < 1.0:
		_direction = signf(facing)
	look = move_toward(look, _direction * LOOK_AHEAD, LOOK_SPEED * delta)
	if grounded:
		anchor_y = move_toward(anchor_y, feet.y, SETTLE_SPEED * delta)
	else:
		anchor_y = clampf(anchor_y, feet.y - BAND_BELOW, feet.y + BAND_ABOVE)
	return Vector2(roundf(feet.x + look), roundf(anchor_y))
