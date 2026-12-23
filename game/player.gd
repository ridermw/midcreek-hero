extends CharacterBody2D

signal sound(sound_name: String)
# Visual cue only; nothing in movement or hazards reads it. Kinds: takeoff, land, start, stop, turn.
signal effect(kind: StringName, at: Vector2, strength: float, direction: float)

const PlayerMotor = preload("res://game/player_motor.gd")
const CarriedItem = preload("res://game/carried_item.gd")
const HeroAnimations = preload("res://game/animation_library.gd")
const BODY_SIZE := Vector2(18, 64)
const EDGE_INSET := 40.0
const SLIDE_HEIGHT := 24.0
const CEILING_MASK := 4
const HURT_SECONDS := 0.4
const RUN_THRESHOLD := 120.0
const WALK_THRESHOLD := 10.0
const CLIMB_CYCLE_PIXELS := 32.0
const RUN_START_SPEED := 60.0
const RUN_STOP_SPEED := 20.0
const TURN_MIN_SPEED := 80.0
const HARD_LANDING_SPEED := 420.0
const SQUASH_SECONDS := 0.09
const SQUASH_SMALL := 0.1
const SQUASH_HARD := 0.18
const SPRITE_BASE_SCALE := Vector2(0.5, 0.5)
const SPRITE_BASE_POSITION := Vector2(0, -40)

@export_enum("man", "woman") var character: String = "man"

var motor := PlayerMotor.new()
var use_override: bool = false
var input_override: Dictionary = {}
var locked: bool = false
var action: StringName = &""
var sliding: bool = false
var hurt_remaining: float = 0.0
var on_ladder: bool = false
var frozen: bool = false
var dead: bool = false
var _pending_jump: bool = false
var _pending_slide: bool = false
var _shape: RectangleShape2D
var _suppress_landing: bool = true
var mobile_input: RefCounted
var reduced_motion: bool = false
var _squash_remaining: float = 0.0
var _squash_amount: float = 0.0
var _running: bool = false
var _turning: bool = false
# Left and right edge of the map; the body is kept inside so the ends never act as walls.
var x_limits := Vector2(-INF, INF)

@onready var sprite: AnimatedSprite2D = $Sprite
@onready var collision: CollisionShape2D = $Collision
var carried: CarriedItem


func _ready() -> void:
	_shape = (collision.shape as RectangleShape2D).duplicate()
	collision.shape = _shape
	carried = CarriedItem.new()
	carried.name = "Carried"
	add_child(carried)


static func choose_clip(
	on_floor: bool,
	motion: Vector2,
	is_sliding: bool,
	is_hurt: bool,
	current_action: StringName,
	is_climbing: bool = false,
) -> StringName:
	if is_hurt:
		return &"reaction"
	if not current_action.is_empty():
		return current_action
	if is_climbing:
		return &"climb"
	if is_sliding:
		return &"slide"
	if not on_floor:
		return &"jump"
	if absf(motion.x) > RUN_THRESHOLD:
		return &"run"
	if absf(motion.x) > WALK_THRESHOLD:
		return &"walk"
	return &"idle"


func configure(library: HeroAnimations) -> void:
	# Held repair loops on the render clock without changing shared single action clips.
	sprite.sprite_frames = library.variants[StringName(character + "-midcreek")].duplicate()
	sprite.sprite_frames.set_animation_loop(&"primary", true)
	sprite.play(&"idle")


func read_input() -> Dictionary:
	if use_override:
		var current := input_override.duplicate()
		input_override.erase("jump_pressed")
		return current
	return {
		"direction": clampf(Input.get_axis(&"move_left", &"move_right") + _touch_axis(&"move_left", &"move_right"), -1.0, 1.0),
		"vertical": clampf(Input.get_axis(&"move_up", &"move_down") + _touch_axis(&"move_up", &"move_down"), -1.0, 1.0),
		"jump_pressed": Input.is_action_just_pressed(&"jump") or (mobile_input != null and mobile_input.pressed(&"jump")),
		"jump_held": Input.is_action_pressed(&"jump") or (mobile_input != null and mobile_input.held(&"jump")),
		"slide_pressed": Input.is_action_just_pressed(&"slide") or (mobile_input != null and mobile_input.pressed(&"slide")),
	}


func _touch_axis(negative: StringName, positive: StringName) -> float:
	if mobile_input == null:
		return 0.0
	return float(mobile_input.held(positive)) - float(mobile_input.held(negative))


func body_height() -> float:
	return _shape.size.y


func _set_body_height(height: float) -> void:
	if _shape.size.y != height:
		_shape.size = Vector2(BODY_SIZE.x, height)
		collision.position = Vector2(0, -height / 2.0)


func standing_blocked() -> bool:
	var query := PhysicsShapeQueryParameters2D.new()
	var standing := RectangleShape2D.new()
	standing.size = Vector2(BODY_SIZE.x - 2.0, BODY_SIZE.y - 2.0)
	query.shape = standing
	query.transform = Transform2D(0.0, global_position + Vector2(0, -BODY_SIZE.y / 2.0 - 1.0))
	query.collision_mask = CEILING_MASK
	query.exclude = [get_rid()]
	return not get_world_2d().direct_space_state.intersect_shape(query, 1).is_empty()


func _physics_process(delta: float) -> void:
	if dead:
		return
	if frozen:
		# Keep jump and slide presses during hit stop; replay each once on the next frame.
		if not locked:
			var held := read_input()
			_pending_jump = _pending_jump or held.get("jump_pressed", false)
			_pending_slide = _pending_slide or held.get("slide_pressed", false)
		return
	var input := {} if locked else read_input()
	if _pending_jump:
		_pending_jump = false
		input["jump_pressed"] = true
		input["jump_held"] = input.get("jump_held", true)
	if _pending_slide:
		_pending_slide = false
		input["slide_pressed"] = true
	var was_on_floor := is_on_floor()
	var context := {
		"on_floor": was_on_floor,
		"on_wall": is_on_wall_only(),
		"wall_normal_x": get_wall_normal().x if is_on_wall() else 0.0,
		"ceiling_blocked": motor.sliding and standing_blocked(),
		"on_ladder": on_ladder,
		"locked": locked,
	}
	velocity = motor.step(input, context, delta)
	sliding = motor.sliding
	_set_body_height(SLIDE_HEIGHT if sliding else BODY_SIZE.y)
	if motor.jumped:
		sound.emit("jump")
		if not on_ladder:
			effect.emit(&"takeoff", position, 0.0, motor.facing)
	var fall_speed := velocity.y
	move_and_slide()
	_keep_inside()
	if not _suppress_landing and not was_on_floor and is_on_floor():
		sound.emit("land")
		effect.emit(&"land", position, fall_speed, motor.facing)
		_start_squash(fall_speed)
	_track_run(float(input.get("direction", 0.0)))
	_update_squash(delta)
	_suppress_landing = false
	motor.velocity = velocity
	hurt_remaining = maxf(hurt_remaining - delta, 0.0)
	update_animation()


func _track_run(direction: float) -> void:
	if not is_on_floor() or sliding or locked:
		_running = false
		_turning = false
		return
	var speed := absf(velocity.x)
	var moving := signf(velocity.x)
	if not _running and speed >= RUN_START_SPEED:
		_running = true
		if direction != 0.0:
			effect.emit(&"start", position, speed, motor.facing)
	elif _running and speed < RUN_STOP_SPEED:
		_running = false
		if direction == 0.0:
			effect.emit(&"stop", position, speed, motor.facing)
	if _running and direction == -moving and not _turning and speed >= TURN_MIN_SPEED:
		_turning = true
		effect.emit(&"turn", position, speed, moving)
	elif direction == 0.0 or direction == moving:
		_turning = false


func _start_squash(fall_speed: float) -> void:
	if reduced_motion:
		return
	_squash_remaining = SQUASH_SECONDS
	_squash_amount = SQUASH_HARD if fall_speed >= HARD_LANDING_SPEED else SQUASH_SMALL


func _update_squash(delta: float) -> void:
	_squash_remaining = maxf(_squash_remaining - delta, 0.0)
	var amount := _squash_amount * _squash_remaining / SQUASH_SECONDS
	if reduced_motion:
		amount = 0.0
	# Scale about the feet so the sprite stays planted; the collision shape is not touched.
	var ratio := Vector2(1.0 + amount, 1.0 - amount)
	sprite.scale = SPRITE_BASE_SCALE * ratio
	sprite.position = Vector2(SPRITE_BASE_POSITION.x, SPRITE_BASE_POSITION.y * ratio.y)


func _keep_inside() -> void:
	var clamped := clampf(position.x, x_limits.x + EDGE_INSET, x_limits.y - EDGE_INSET)
	if clamped != position.x:
		position.x = clamped
		velocity.x = 0.0


func update_animation() -> void:
	sprite.flip_h = motor.facing < 0.0
	if sprite.sprite_frames == null:
		return
	var clip := choose_clip(is_on_floor(), velocity, sliding, hurt_remaining > 0.0, action, motor.climbing)
	carried.pose(-1.0 if motor.facing < 0.0 else 1.0, clip)
	if clip == &"climb":
		# Face the ladder: the climb clip is drawn from behind, so it never mirrors.
		sprite.flip_h = false
		if sprite.animation != clip:
			sprite.play(clip)
		if velocity == Vector2.ZERO:
			sprite.pause()
		elif velocity.y == 0.0:
			sprite.play(clip)
		else:
			# The alternating hand cycle covers the two rungs in one ladder tile.
			var cycles_per_second := absf(velocity.y) / CLIMB_CYCLE_PIXELS
			var frames := sprite.sprite_frames
			var speed := cycles_per_second * frames.get_frame_count(clip) / frames.get_animation_speed(clip)
			sprite.play(clip, -speed if velocity.y > 0.0 else speed)
		return
	if sprite.animation != clip:
		sprite.play(clip)
	elif clip == action and not sprite.is_playing():
		sprite.play(clip)
		sprite.set_frame_and_progress(0, 0.0)
	elif clip == &"jump" and sprite.frame == sprite.sprite_frames.get_frame_count(clip) - 1:
		sprite.pause()


func hurt() -> void:
	hurt_remaining = HURT_SECONDS


func hit_rect() -> Rect2:
	var height := body_height() if _shape != null else BODY_SIZE.y
	return Rect2(position + Vector2(-BODY_SIZE.x / 2.0, -height), Vector2(BODY_SIZE.x, height))


func respawn(at: Vector2) -> void:
	dead = false
	_pending_jump = false
	_pending_slide = false
	input_override.erase("jump_pressed")
	input_override.erase("slide_pressed")
	position = at
	velocity = Vector2.ZERO
	motor.reset()
	hurt_remaining = 0.0
	sliding = false
	on_ladder = false
	_running = false
	_turning = false
	_squash_remaining = 0.0
	if sprite != null:
		sprite.scale = SPRITE_BASE_SCALE
		sprite.position = SPRITE_BASE_POSITION
	if _shape != null:
		_set_body_height(BODY_SIZE.y)
	_suppress_landing = true
