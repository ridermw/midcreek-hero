extends RefCounted

const ROOT := "res://art/cel-shift/environment/"
const LAYER_SCALES := {"far": [1.0], "shell": [1.0], "equipment": [1.0], "racks": [1.0]}
# Levels 11 to 15 still draw far layers at 2.0 and have no floor line; their rework is not part of the levels 1 to 10 change.
const OLD_SIZE_SETS := ["pump-station", "rooftop-air-handlers", "generator-courtyard", "facility-approach", "expansion-site"]

var layers: Array[Dictionary] = []
var error_message := ""
var _old_size := false


func load_set(name: String) -> bool:
	if not _valid_name(name):
		return _fail("Invalid background set name: " + name)
	_old_size = name in OLD_SIZE_SETS
	var path := ROOT + name + "/manifest.json"
	if not FileAccess.file_exists(path):
		return _fail("Pending artwork: missing background manifest: " + path)
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK:
		return _fail("Invalid background JSON: " + path)
	return parse(json.data)


func parse(data: Variant) -> bool:
	layers.clear()
	error_message = ""
	if not data is Dictionary or data.get("version") != 1 or not data.get("layers") is Array or data["layers"].is_empty():
		return _fail("Background manifest needs version 1 and a nonempty layers array.")
	var names := {}
	var pending: Array[Dictionary] = []
	for entry: Variant in data["layers"]:
		if not entry is Dictionary:
			return _fail("Background layer must be an object.")
		if not entry.get("name") is String or not _valid_name(entry["name"]):
			return _fail("Background layer names must be valid identifiers.")
		var layer_name := String(entry["name"]).to_lower()
		if names.has(layer_name):
			return _fail("Background layer names must be unique identifiers.")
		if not LAYER_SCALES.has(layer_name):
			return _fail("Background layer names must be Far, Shell, Equipment, or Racks.")
		names[layer_name] = true
		var path: Variant = entry.get("texture")
		if not path is String or not path.begins_with(ROOT) or ".." in path or not path.ends_with(".png"):
			return _fail("Background textures must be PNG files in the environment directory.")
		if not _number(entry.get("scroll")) or float(entry["scroll"]) < 0.0 or float(entry["scroll"]) > 1.0:
			return _fail("Background scroll must be between zero and one.")
		if not _number(entry.get("scale")) or float(entry["scale"]) <= 0.0:
			return _fail("Background scale must be finite and positive.")
		var scale := float(entry["scale"])
		if not is_equal_approx(scale, round(scale)):
			return _fail("Background scale must be an integer texel ratio.")
		var allowed_scales: Array = LAYER_SCALES[layer_name]
		if _old_size and layer_name in ["far", "shell"]:
			allowed_scales = [2.0]
		if not allowed_scales.any(func(allowed: float) -> bool: return is_equal_approx(scale, allowed)):
			return _fail("Background %s scale must be one of %s world px per texel." % [entry["name"], allowed_scales])
		if layer_name in ["far", "shell"] and not _old_size and not entry.has("floor_row"):
			return _fail("Background %s needs a floor_row and floor_above_feet from the eye level rule." % entry["name"])
		var floor_row := -1.0
		var floor_above_feet := 0.0
		if entry.has("floor_row") or entry.has("floor_above_feet"):
			if not _number(entry.get("floor_row")) or float(entry["floor_row"]) < 0.0:
				return _fail("Background floor_row must be a texel row.")
			if not _number(entry.get("floor_above_feet")) or float(entry["floor_above_feet"]) < 0.0:
				return _fail("Background floor_above_feet must be zero or more world px.")
			floor_row = float(entry["floor_row"])
			floor_above_feet = float(entry["floor_above_feet"])
		if entry.get("coverage") != "native":
			return _fail("Background coverage must be native; level coverage must be pre-normalized.")
		var tint: Variant = entry.get("tint")
		if not tint is Array or tint.size() != 3:
			return _fail("Background tint needs three color components.")
		for value: Variant in tint:
			if not _number(value) or float(value) < 0.0 or float(value) > 1.0:
				return _fail("Background tint components must be between zero and one.")
		if not ResourceLoader.exists(path):
			return _fail("Pending artwork: missing background texture: " + path)
		var texture := load(path) as Texture2D
		if texture == null:
			return _fail("Pending artwork: invalid background texture: " + path)
		pending.append({
			"name": entry["name"], "texture": texture, "path": path,
			"scroll": float(entry["scroll"]), "scale": float(entry["scale"]),
			"coverage": entry["coverage"], "tint": Color(tint[0], tint[1], tint[2]),
			"floor_row": floor_row, "floor_above_feet": floor_above_feet,
		})
	layers = pending
	return true


func validate_level_height(level_height: float) -> bool:
	for layer: Dictionary in layers:
		var name := String(layer["name"]).to_lower()
		if name not in ["far", "shell"]:
			continue
		var texture: Texture2D = layer["texture"]
		var actual := texture.get_height() * float(layer["scale"])
		var expected := level_height if _old_size else level_height * 0.5
		if not is_equal_approx(actual, expected):
			return _fail("Background texture height mismatch: %s is %.1f world px tall; expected %.1f." % [layer["path"], actual, expected])
	return true


static func _number(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(float(value))


static func _valid_name(value: String) -> bool:
	if value.is_empty():
		return false
	for character: String in value:
		if character not in "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_":
			return false
	return true


func _fail(message: String) -> bool:
	layers.clear()
	error_message = message
	return false
