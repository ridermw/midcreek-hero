extends RefCounted

# Player-facing names. The ids stay as they are in saves, art and scenes.
const NAMES := {"man": "Max", "woman": "Jo"}


static func display(character: String) -> String:
	return String(NAMES.get(character, character))
