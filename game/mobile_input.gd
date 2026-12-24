extends RefCounted

const ACTIONS := [&"move_left", &"move_right", &"move_up", &"move_down", &"jump", &"interact"]

var _held: Dictionary = {}
var _pending: Dictionary = {}
var _pressed: Dictionary = {}
var _pending_released: Dictionary = {}
var _released: Dictionary = {}


func set_action(action: StringName, down: bool) -> bool:
	if action not in ACTIONS:
		return false
	if down and not held(action):
		_pending[action] = true
	if not down and held(action):
		_pending_released[action] = true
	_held[action] = down
	return true


func advance() -> void:
	_pressed = _pending
	_pending = {}
	_released = _pending_released
	_pending_released = {}


func held(action: StringName) -> bool:
	return _held.get(action, false)


func pressed(action: StringName) -> bool:
	return _pressed.get(action, false)


# A quick tap that goes down and up between two steps reports both pressed and released.
func released(action: StringName) -> bool:
	return _released.get(action, false)


func clear() -> void:
	_held.clear()
	_pending.clear()
	_pressed.clear()
	_pending_released.clear()
	_released.clear()


# Drops unread presses but keeps what a finger still holds, so a thumb that stays down works after a respawn.
func forget_presses() -> void:
	_pending.clear()
	_pressed.clear()
