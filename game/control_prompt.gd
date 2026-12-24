extends RefCounted

const InputSetup = preload("res://game/input_setup.gd")
const PAD_LABELS := {
	JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y",
	JOY_BUTTON_DPAD_LEFT: "←", JOY_BUTTON_DPAD_RIGHT: "→",
	JOY_BUTTON_DPAD_UP: "↑", JOY_BUTTON_DPAD_DOWN: "↓", JOY_BUTTON_START: "Menu",
}
const TOUCH_LABELS := {
	"jump": "Jump", "interact": "B", "pause": "Pause",
}
# Level files and work orders still name the two old jobs; both are now the one B button.
const LEGACY := {"repair": "wrench", "diagnose": "magnifier"}
const ICON_NAMES := {
	"hand": "Pick up", "wrench": "Repair", "magnifier": "Diagnose", "switch": "Switch",
	"plug": "Connect cable", "door": "Exit",
}
# Touch movement comes from the floating joystick, so it is described as a drag direction.
const TOUCH_MOVES := {
	"move_left": ["←", "left"], "move_right": ["→", "right"], "move_up": ["↑", "up"], "move_down": ["↓", "down"],
}


static func make(action := "", intent := "", text := "", status := "", held := false, icon := "") -> Dictionary:
	return {"action": action, "intent": intent, "text": text, "status": status, "held": held, "pulse": not action.is_empty(), "icon": icon}


static func valid(prompt: Dictionary) -> bool:
	for key: String in ["action", "intent", "text", "status"]:
		if not prompt.get(key) is String:
			return false
	if prompt["action"].is_empty():
		return prompt["intent"].is_empty()
	return (InputSetup.KEYS.has(StringName(prompt["action"])) or LEGACY.has(prompt["action"])) and prompt["intent"] in ["press", "hold"] and not prompt["text"].is_empty()


static func graphic(action: String, display: String) -> Dictionary:
	if action.is_empty():
		return {}
	if display == "gamepad":
		return {"shape": "button", "label": PAD_LABELS[InputSetup.BUTTONS[StringName(action)][0]]}
	if display == "touch":
		if TOUCH_MOVES.has(action):
			return {"shape": "stick", "label": TOUCH_MOVES[action][0]}
		return {"shape": "touch", "label": TOUCH_LABELS[action]}
	return {"shape": "keycap", "label": OS.get_keycode_string(InputSetup.KEYS[StringName(action)][0])}


# What the B button shows and does for a prompt: its picture, whether pressing it would do anything, ring for hold.
static func b_button(prompt: Dictionary) -> Dictionary:
	var action: String = prompt.get("action", "")
	var icon: String = prompt.get("icon", "")
	if icon.is_empty():
		icon = LEGACY.get(action, "")
	var enabled: bool = (action == "interact" or LEGACY.has(action)) and not prompt.get("approach", false)
	if not enabled or icon.is_empty():
		return {"icon": "dot", "enabled": false, "hold": false, "label": "Nothing to do"}
	var hold: bool = prompt.get("intent", "") == "hold"
	return {"icon": icon, "enabled": true, "hold": hold, "label": ICON_NAMES.get(icon, "Act") + (", hold" if hold else "")}


static func render(prompt: Dictionary, display: String) -> Dictionary:
	var result := make()
	result.merge(prompt, true)
	result["b"] = b_button(prompt)
	if LEGACY.has(result["action"]):
		result["action"] = "interact"
	result["display"] = display
	result["graphic"] = graphic(result["action"], display)
	var description: String = result["status"]
	if not result["action"].is_empty():
		if display == "touch" and TOUCH_MOVES.has(result["action"]):
			description = "Drag %s to %s" % [TOUCH_MOVES[result["action"]][1], result["text"]]
		else:
			description = "%s %s to %s" % [String(result["intent"]).capitalize(), result["graphic"]["label"], result["text"]]
		if not result["status"].is_empty():
			description += ". " + result["status"]
	elif not result["text"].is_empty():
		description = result["text"] + (". " + description if not description.is_empty() else "")
	result["description"] = description
	return result
