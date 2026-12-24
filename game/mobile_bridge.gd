extends Node

const MobileInput = preload("res://game/mobile_input.gd")

var enabled := false
var input := MobileInput.new()
var main: Node
var revision := 0
var _controls: Dictionary = {}
var _callback: JavaScriptObject
var _browser: JavaScriptObject
var _publish_after := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_physics_priority = -100
	if not OS.has_feature("web"):
		return
	_browser = JavaScriptBridge.get_interface("MidcreekTouch")
	if _browser == null:
		return
	enabled = bool(_browser.enabled)
	if enabled:
		_callback = JavaScriptBridge.create_callback(_on_browser_command)
		_browser.connectGame(_callback)


func _on_browser_command(arguments: Array) -> void:
	var data = JSON.parse_string(String(arguments[0]))
	if not data is Dictionary or not command(data):
		_browser.reportError("The touch command is no longer available.")


func invalidate() -> void:
	revision += 1
	input.clear()
	_controls.clear()
	_publish_after = 0.0
	if enabled and _browser != null:
		_browser.releaseAll()


func command(data: Dictionary) -> bool:
	if not enabled:
		return false
	match data.get("type", ""):
		"clear":
			input.clear()
			return true
		"suspend":
			input.clear()
			if main.screen_name == "level" and not get_tree().paused:
				main.toggle_pause()
			return true
		"pause":
			if main.screen_name != "level":
				return false
			main.audio.unlock()
			main.toggle_pause()
			return true
		"skip":
			# Every touch sends this, so a tap with nothing to skip is not an error.
			if main.screen_name == "level" and not get_tree().paused and is_instance_valid(main.screen):
				main.screen.skip_screen_change()
			return true
		"leave_training":
			if main.screen_name == "level" and not get_tree().paused and is_instance_valid(main.screen) and main.screen.training:
				main.screen.leave_training()
				return true
			return false
		"action":
			if main.screen_name != "level" or get_tree().paused:
				# A finger that lifts after the level pauses or ends has nothing left to release.
				return not bool(data.get("down", false)) and StringName(data.get("action", "")) in MobileInput.ACTIONS
			if bool(data.get("down", false)):
				main.audio.unlock()
			return input.set_action(StringName(data.get("action", "")), bool(data.get("down", false)))
		"menu_focus":
			if data.get("revision", -1) != revision:
				return false
			var control = _controls.get(String(data.get("id", "")))
			if not is_instance_valid(control) or control.focus_mode == Control.FOCUS_NONE:
				return false
			if control is Button and control.disabled:
				return false
			control.grab_focus()
			return control.has_focus()
		"menu":
			if data.get("revision", -1) != revision:
				return false
			var control = _controls.get(String(data.get("id", "")))
			if not is_instance_valid(control):
				return false
			if control is Button and not control.disabled:
				main.audio.unlock()
				control.pressed.emit()
				return true
			if control is HSlider and data.get("value") is float:
				var value: float = data["value"]
				if is_finite(value) and value >= control.min_value and value <= control.max_value:
					main.audio.unlock()
					control.value = value
					return true
	return false


func menu_model() -> Dictionary:
	var source: Node = main.pause_menu if get_tree().paused and main.screen_name == "level" else main.screen
	var model := {"screen": main.screen_name, "paused": get_tree().paused, "revision": revision, "controls": [], "summary": ""}
	if is_instance_valid(main.help_view):
		source = main.help_view
		model["screen"] = "help"
		var help_model: Dictionary = main.help_view.browser_model()
		var instructions: Label = main.help_view.get("_instructions")
		if is_instance_valid(instructions):
			help_model["instructions_rect"] = _rect(instructions)
		model["help"] = help_model
	_controls.clear()
	if not is_instance_valid(source):
		model["summary"] = main.error_message if not main.error_message.is_empty() else ("Work order unavailable." if model["screen"] == "level" else "")
		return model
	if model["screen"] == "level":
		var hud = main.screen.get("hud") if is_instance_valid(main.screen) else null
		var health = main.screen.get("health") if is_instance_valid(main.screen) else null
		if not is_instance_valid(hud) or not is_instance_valid(health):
			model["summary"] = main.error_message if not main.error_message.is_empty() else "Work order unavailable."
			return model
		model["prompt"] = hud.prompt_model()
		if main.screen.explore:
			model["status"] = "Explore | No timer or damage"
			model["explore"] = true
			model["time"] = "Explore"
			model["health"] = 0
			model["warning"] = false
			model["explanation"] = "No timer or damage"
		elif main.screen.training:
			model["status"] = "Training | Health %d/5" % health.segments
			model["explore"] = false
			model["training"] = true
			model["time"] = ""
			model["health"] = health.segments
			model["warning"] = false
			model["explanation"] = ""
		else:
			var warning := " | TIME LOW" if hud.warning_label.visible else ""
			model["status"] = "%s | Health %d/5%s" % [hud.timer_label.text, health.segments, warning]
			model["explore"] = false
			model["time"] = hud.timer_label.text
			model["health"] = health.segments
			model["warning"] = hud.warning_label.visible
			model["explanation"] = ""
		model["tasks"] = "\n".join(hud.task_lines())
		# Held objects are drawn in the hero's hands, so only the status label announces them.
		model["carry"] = ""
		model["held"] = hud.carry_label.text
	if model["screen"] == "level" and not get_tree().paused:
		return model
	var labels: Array[String] = []
	if not main.notice_message.is_empty():
		labels.append(main.notice_message)
	var last_label := ""
	for node: Node in source.find_children("*", "", true, false):
		if node is Label and not node.text.is_empty():
			labels.append(node.text)
			last_label = node.text
		elif node is Button:
			var id := str(node.get_instance_id())
			_controls[id] = node
			model["controls"].append({"id": id, "kind": "button", "text": node.text, "disabled": node.disabled, "focused": node.has_focus(), "rect": _rect(node)})
		elif node is HSlider:
			var id := str(node.get_instance_id())
			_controls[id] = node
			model["controls"].append({"id": id, "kind": "slider", "text": last_label, "value": node.value, "min": node.min_value, "max": node.max_value, "step": node.step, "focused": node.has_focus(), "rect": _rect(node)})
	if main.screen_name == "results":
		labels.append("%d stars" % main.screen.stars)
	if main.screen_name == "level_select" and not main.screen.explore:
		for id: String in main.level_ids():
			labels.append("Work order %s: %d stars" % [id, main.save.stars(id)])
	model["summary"] = "\n".join(labels)
	return model


# The timer, Full screen, Pause and Tasks, in game view pixels, for the mini-game panel to stay off.
func avoid_rects_in_viewport() -> Array[Rect2]:
	var rects: Array[Rect2] = []
	if not enabled or _browser == null:
		return rects
	var parsed = JSON.parse_string(String(_browser.avoidBounds()))
	if not parsed is Array:
		return rects
	var view := get_viewport().get_visible_rect().size
	for normalized in parsed:
		if normalized is Array and normalized.size() == 4:
			rects.append(Rect2(
				Vector2(float(normalized[0]) * view.x, float(normalized[1]) * view.y),
				Vector2(float(normalized[2]) * view.x, float(normalized[3]) * view.y)))
	return rects


# Fractions of the game view, so the browser can place each screen reader control over its in-game twin.
func _rect(control: Control) -> Array:
	var view := get_viewport().get_visible_rect().size
	var rect := control.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, control.size)
	return [snappedf(rect.position.x / view.x, 0.0001), snappedf(rect.position.y / view.y, 0.0001),
		snappedf(rect.size.x / view.x, 0.0001), snappedf(rect.size.y / view.y, 0.0001)]


func _physics_process(_delta: float) -> void:
	input.advance()


func _process(delta: float) -> void:
	if not enabled or _browser == null:
		return
	_publish_after -= delta
	if _publish_after > 0.0:
		return
	_publish_after = 0.1
	_browser.render(JSON.stringify(menu_model()))
