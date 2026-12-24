extends RefCounted

const TaskSystem = preload("res://game/task_system.gd")
const ControlPrompt = preload("res://game/control_prompt.gd")
const WorkSchema = preload("res://game/tasks/work_schema.gd")

const SOLIDS := {"#": "floor", "=": "platform", "T": "tray"}
const HAZARDS := {
	"s": "cable_snag",
	"m": "moving_snag",
	"v": "heat_vent",
	"k": "spark_arc",
	"d": "drone",
	"f": "fire",
	"~": "electrified_liquid",
}
const RESERVED_UPPER: Array[String] = ["C", "E", "P", "T"]
const HEADER_STRINGS: Array[String] = ["name", "music", "background"]
const SINGLE_ANCHOR_TYPES: Array[String] = ["diagnose_repair", "fetch", "reseat"]
const MAX_CHECKPOINTS := 3
const MAX_TRAINING_CHECKPOINTS := 12
const NO_CELL := Vector2i(-1, -1)

var error_message: String = ""


func parse(text: String, source: String) -> Dictionary:
	error_message = ""
	var lines := text.replace("\r\n", "\n").split("\n")
	var separator := lines.find("---")
	if separator < 0:
		return _fail(source, 1, "Missing '---' line between header and grid.")
	var json := JSON.new()
	if json.parse("\n".join(lines.slice(0, separator))) != OK:
		return _fail(source, json.get_error_line(), "Invalid header JSON: " + json.get_error_message())
	if not json.data is Dictionary:
		return _fail(source, 1, "Header must be a JSON object.")
	var header: Dictionary = json.data
	var header_error := _check_header(header)
	if not header_error.is_empty():
		return _fail(source, 1, header_error)
	var rows: Array[String] = []
	for i: int in range(separator + 1, lines.size()):
		rows.append(lines[i])
	while not rows.is_empty() and rows.back().is_empty():
		rows.pop_back()
	if rows.is_empty():
		return _fail(source, separator + 2, "Grid is empty.")
	var level := {
		"source": source,
		"header": header,
		"validate_background_size": header.get("validate_background_size", false),
		"width": rows[0].length(),
		"height": rows.size(),
		"solids": {},
		"ladders": [],
		"lifts": [],
		"player_start": NO_CELL,
		"exit": NO_CELL,
		"checkpoints": [],
		"coolant": [],
		"hazards": [],
		"anchors": {},
	}
	for y: int in range(rows.size()):
		var line_number := separator + 2 + y
		var row := rows[y]
		if row.length() != level["width"]:
			return _fail(
				source,
				line_number,
				"Row width %d differs from first row width %d." % [row.length(), level["width"]],
			)
		for x: int in range(row.length()):
			var problem := _place(level, row[x], Vector2i(x, y))
			if not problem.is_empty():
				return _fail(source, line_number, "%s (column %d)" % [problem, x + 1])
	var prompt_error := _check_prompts(header, level["width"])
	if not prompt_error.is_empty():
		return _fail(source, 1, prompt_error)
	if header.has("lighting"):
		var lighting: Dictionary = header["lighting"]
		if int(lighting["lamp_row"]) >= rows.size() or lighting["lamps"].any(func(column: Variant) -> bool: return int(column) >= level["width"]):
			return _fail(source, 1, "Lighting lamps must be inside the grid.")
	var grid_error := _check_grid(level)
	if grid_error.is_empty():
		grid_error = _check_tasks(level)
	if not grid_error.is_empty():
		return _fail(source, 1, grid_error)
	return level


func _check_header(header: Dictionary) -> String:
	if header.has("darkness") and not header["darkness"] is bool:
		return "Header key 'darkness' must be true or false."
	if header.has("lighting"):
		var lighting_error := _check_lighting(header["lighting"])
		if not lighting_error.is_empty():
			return lighting_error
	for key: String in HEADER_STRINGS:
		if not header.get(key) is String or String(header[key]).is_empty():
			return "Header key '%s' must be a non-empty string." % key
	for key: String in ["sla_seconds", "par_seconds"]:
		var value: Variant = header.get(key)
		if not (value is float or value is int):
			return "Header key '%s' must be a number." % key
	if float(header["par_seconds"]) <= 0.0 or float(header["par_seconds"]) >= float(header["sla_seconds"]):
		return "par_seconds must be above 0 and below sla_seconds."
	if header.has("training") and not header["training"] is bool:
		return "Header key 'training' must be true or false."
	if header.has("visual_cues"):
		if not header["visual_cues"] is bool:
			return "Header key 'visual_cues' must be true or false."
	var gate_error := _check_gates(header)
	if not gate_error.is_empty():
		return gate_error
	if header.has("validate_background_size") and not header["validate_background_size"] is bool:
		return "Header key 'validate_background_size' must be true or false."
	if not header.get("tasks") is Array or header["tasks"].is_empty():
		return "Header key 'tasks' must be a non-empty array."
	return ""


func _check_gates(header: Dictionary) -> String:
	if not header.has("gates"):
		return ""
	if not header["gates"] is Array or not header.get("training", false):
		return "Header key 'gates' must be an array and needs training: true."
	for gate: Variant in header["gates"]:
		if not gate is Dictionary or not _whole(gate.get("x")) or not gate.get("task") is String:
			return "Each gate needs a whole column x and a task id."
		if not header.get("tasks") is Array or not header["tasks"].any(func(task: Variant) -> bool: return task is Dictionary and task.get("id") == gate["task"]):
			return "Gate task must name an existing task."
	return ""


func _check_lighting(lighting: Variant) -> String:
	if not lighting is Dictionary or lighting.get("style") != "emergency":
		return "Header key 'lighting' must be an object with style \"emergency\"."
	if not _whole(lighting.get("lamp_row")) or int(lighting["lamp_row"]) < 0:
		return "Lighting lamp_row must be a whole number of rows from the top."
	if not lighting.get("lamps") is Array or lighting["lamps"].is_empty():
		return "Lighting lamps must be a non-empty array of columns."
	for column: Variant in lighting["lamps"]:
		if not _whole(column) or int(column) < 0:
			return "Each lighting lamp must be a whole column number."
	return ""


func _whole(value: Variant) -> bool:
	return (value is float or value is int) and float(value) == floorf(float(value))


func _check_prompts(header: Dictionary, width: int) -> String:
	if not header.has("prompts"):
		return ""
	if not header["prompts"] is Array:
		return "Header key 'prompts' must be an array."
	for prompt: Variant in header["prompts"]:
		if (
			not prompt is Dictionary
			or not (prompt.get("x") is float or prompt.get("x") is int)
			or float(prompt["x"]) != floorf(float(prompt["x"]))
			or not prompt.get("text") is String
		):
			return "Each prompt needs an integer x and a text string."
		if int(prompt["x"]) < 0 or int(prompt["x"]) >= width:
			return "Prompt column %d is outside the grid." % int(prompt["x"])
		if not ControlPrompt.valid(prompt):
			return "Each prompt needs a known action, press/hold intent, text and separate status."
		if prompt.has("task") and (not prompt["task"] is String or not header["tasks"].any(func(task: Variant) -> bool: return task is Dictionary and task.get("id") == prompt["task"])):
			return "Prompt task must name an existing task."
	return ""


func _place(level: Dictionary, symbol: String, cell: Vector2i) -> String:
	if symbol == ".":
		return ""
	if SOLIDS.has(symbol):
		level["solids"][cell] = SOLIDS[symbol]
	elif symbol == "|":
		level["ladders"].append(cell)
	elif symbol == "l":
		level["lifts"].append(cell)
	elif symbol == "P" or symbol == "E":
		var key := "player_start" if symbol == "P" else "exit"
		if level[key] != NO_CELL:
			return "Second '%s' marker." % symbol
		level[key] = cell
	elif symbol == "C":
		level["checkpoints"].append(cell)
	elif symbol == "h":
		level["coolant"].append(cell)
	elif HAZARDS.has(symbol):
		level["hazards"].append({"kind": HAZARDS[symbol], "cell": cell})
	elif _is_anchor(symbol):
		if level["anchors"].has(symbol):
			return "Anchor '%s' appears more than once." % symbol
		level["anchors"][symbol] = cell
	else:
		return "Unknown legend character '%s'." % symbol
	return ""


func _is_anchor(symbol: String) -> bool:
	var code := symbol.unicode_at(0)
	return code >= 65 and code <= 90 and symbol not in RESERVED_UPPER


func _check_grid(level: Dictionary) -> String:
	if level["player_start"] == NO_CELL:
		return "Missing player start 'P'."
	if level["exit"] == NO_CELL:
		return "Missing exit 'E'."
	var limit := MAX_TRAINING_CHECKPOINTS if level["header"].get("training", false) else MAX_CHECKPOINTS
	if level["checkpoints"].size() > limit:
		return "More than %d checkpoints." % limit
	for hazard: Dictionary in level["hazards"]:
		if hazard["kind"] == "electrified_liquid" and level["solids"].get(hazard["cell"] + Vector2i.DOWN) != "floor":
			return "Electrified liquid requires solid floor directly below it."
	return ""


func _check_tasks(level: Dictionary) -> String:
	var anchors: Dictionary = level["anchors"]
	var used := {}
	var task_ids := {}
	var work_cells := {}
	var effect_cells := {}
	for cell: Vector2i in anchors.values():
		work_cells[cell] = true
	var required := 0
	for task: Variant in level["header"]["tasks"]:
		if not task is Dictionary:
			return "Each task must be an object."
		var id: Variant = task.get("id")
		var type: Variant = task.get("type")
		var at: Variant = task.get("at")
		if (
			not id is String
			or not type is String
			or not task.get("required") is bool
		):
			return "Each task needs string id, string type, and bool required."
		if id.is_empty():
			return "Task id must not be empty."
		if task_ids.has(id):
			return "Duplicate task id: " + id
		task_ids[id] = true
		if task.has("label") and not task["label"] is String:
			return "Task '%s' label must be a string." % id
		if type not in TaskSystem.TYPES:
			return "Task '%s' has unknown type '%s'." % [id, type]
		if type in WorkSchema.TYPES:
			var problem := WorkSchema.validate(task, level)
			if not problem.is_empty():
				return "Task '%s': %s" % [id, problem]
			var placements: Array = task["sites"].duplicate()
			for resource: Dictionary in task["resources"]:
				placements.append(resource["cell"])
			for coordinate: Array in placements:
				var cell := Vector2i(coordinate[0], coordinate[1])
				if work_cells.has(cell) or effect_cells.has(cell):
					return "Task '%s' overlaps another interaction or bound hazard." % id
				work_cells[cell] = true
			for coordinate: Array in task.get("effect_cells", []):
				var cell := Vector2i(coordinate[0], coordinate[1])
				if effect_cells.has(cell):
					return "Task '%s' binds another task's hazard." % id
				if work_cells.has(cell):
					return "Task '%s' binds a hazard on another interaction." % id
				effect_cells[cell] = true
			if task["required"]:
				required += 1
			continue
		if not at is Array or at.is_empty():
			return "Task '%s' needs a non-empty 'at' array." % id
		var references: Array = at.duplicate()
		if type == "fetch":
			if not task.get("part_at") is String:
				return "Fetch task '%s' needs 'part_at'." % id
			if not task.get("part") is String or String(task["part"]) not in ["psu", "dimm"]:
				return "Fetch task '%s' part must be psu or dimm." % id
			references.append(task["part_at"])
		if type in SINGLE_ANCHOR_TYPES and at.size() != 1:
			return "Task '%s' needs exactly 1 'at' anchor." % id
		if type == "reboot" and at.size() != 3:
			return "Reboot task '%s' needs 3 'at' anchors." % id
		for anchor: Variant in references:
			if not anchor is String or not anchors.has(anchor):
				return "Task '%s' references missing anchor '%s'." % [id, anchor]
			if used.has(anchor):
				return "Anchor '%s' is used by more than one task reference." % anchor
			used[anchor] = true
		if task["required"]:
			required += 1
	if required == 0:
		return "At least one task must be required."
	for anchor: String in anchors:
		if not used.has(anchor):
			return "Anchor '%s' is not used by any task." % anchor
	return ""


func _fail(source: String, line: int, message: String) -> Dictionary:
	error_message = "%s:%d: %s" % [source, line, message]
	return {}
