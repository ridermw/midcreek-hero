extends SceneTree

const LEVEL_SCENE := preload("res://game/level.tscn")
const LevelParser = preload("res://game/level_parser.gd")
const Halo = preload("res://game/halo.gd")
const Rack = preload("res://game/entities/rack.gd")
const CueMarks = preload("res://game/cue_marks.gd")
const DT := 1.0 / 60.0
const COLD := "res://levels/01-cold-aisle.level"
const HOT := "res://levels/02-hot-aisle.level"
const LATER := [
	"03-cable-jungle", "04-power-room", "05-outage-night", "06-cooling-gallery", "07-operations-suite",
	"08-fiber-exchange", "09-loading-yard", "10-fire-response-hall",
]

var checks := 0
var failures := 0
var level: Node2D


func _initialize() -> void:
	run.call_deferred()


func load_level(path: String) -> void:
	if is_instance_valid(level):
		level.free()
		level = null
	level = LEVEL_SCENE.instantiate()
	level.level_path = path
	root.add_child(level)
	level.set_physics_process(false)
	level.player.set_physics_process(false)
	level.use_action_override = true


func parse(path: String) -> Dictionary:
	var parser := LevelParser.new()
	var parsed := parser.parse(FileAccess.get_file_as_string(path), path)
	check(not parsed.is_empty(), path + " parses: " + parser.error_message)
	return parsed


func run() -> void:
	check_headers()
	check_first_obstacle()
	check_parser()
	await check_silent_prompts()
	await check_part_match()
	await check_later_levels()
	print("VISUAL_CUES_TEST_COMPLETE: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func check_headers() -> void:
	for path: String in [COLD, HOT] + LATER.map(func(slug: String) -> String: return "res://levels/%s.level" % slug):
		var header: Dictionary = parse(path)["header"]
		check(header.get("visual_cues", false) == true, path + " explains itself with pictures.")


# The first thing in the way is a gap in the floor, so the only way on is to jump.
func check_first_obstacle() -> void:
	for path: String in [COLD, HOT]:
		var parsed := parse(path)
		var floor_row: int = parsed["height"] - 1
		var start_x: int = parsed["player_start"].x
		var first_gap := -1
		for x: int in range(start_x, parsed["width"]):
			if not parsed["solids"].has(Vector2i(x, floor_row)):
				first_gap = x
				break
		var first_hazard: int = parsed["width"]
		for hazard: Dictionary in parsed["hazards"]:
			first_hazard = mini(first_hazard, int(hazard["cell"].x))
		check(first_gap > 0 and first_gap < first_hazard, path + " opens with a gap before any hazard.")


func check_parser() -> void:
	var parser := LevelParser.new()
	var raw := FileAccess.get_file_as_string(COLD).split("\n---\n")
	var header: Dictionary = JSON.parse_string(raw[0])
	header["visual_cues"] = "yes"
	check(parser.parse(JSON.stringify(header) + "\n---\n" + raw[1], "p").is_empty(), "visual_cues must be true or false.")


func check_silent_prompts() -> void:
	load_level(COLD)
	await process_frame
	level.player.position = Vector2(48, level.player.position.y)
	level.step(DT)
	var model: Dictionary = level.hud.prompt_model()
	check(model["action"] == "move_right" and model["description"].contains("run right"), "Screen readers still hear the opening instruction.")
	check(model["graphic"].is_empty() and not level.hud.prompt_graphic.visible, "No key label is drawn for it.")
	check(model["status"] == "" and level.hud.prompt_label.text == "" and not level.hud.hold_label.visible, "No words are drawn for it.")
	check(model["quiet"], "The phone controls are told to stay silent.")
	check(level.hud.control_buttons.model.get("quiet", false), "The desktop buttons drop their key labels.")
	load_level(HOT)
	await process_frame
	var rack_a: Node2D = level.entities["racks"].filter(func(rack: Node2D) -> bool: return rack.kind == "fetch")[0]
	level.player.position = rack_a.position
	level.step(DT)
	model = level.hud.prompt_model()
	check(model["status"] == "" and level.hud.prompt_label.text == "", "A rack that needs a part shows no words.")
	check(model["description"].contains("PSU"), "Screen readers still hear which part the rack needs.")
	level.hud.set_prompt({"action": "repair", "intent": "hold", "text": "repair", "status": "Working..."})
	check(not level.hud.hold_label.visible, "Holding shows the ring, not the word Hold.")
	check(level.hud.prompt_model()["description"] == "Hold E to repair. Working...", "Screen readers still hear how to repair.")


func check_part_match() -> void:
	load_level(HOT)
	await process_frame
	var racks: Array = level.entities["racks"].filter(func(rack: Node2D) -> bool: return rack.kind == "fetch")
	var psu_rack: Node2D = racks.filter(func(rack: Node2D) -> bool: return rack.part_kind == "psu")[0]
	var dimm_rack: Node2D = racks.filter(func(rack: Node2D) -> bool: return rack.part_kind == "dimm")[0]
	check(Rack.PART_COLORS["psu"] != Rack.PART_COLORS["dimm"], "Each part has its own colour.")
	level.player.position = psu_rack.position + Vector2(200, 0)
	level.step(DT)
	check(not psu_rack.lit and not dimm_rack.lit, "No machine is lit while the hero holds nothing.")
	level.carried_part = psu_rack.task_id
	level.step(DT)
	check(psu_rack.lit and not dimm_rack.lit, "Only the machine that takes the held part is lit.")
	var marks: Array = Halo.collect(level).filter(func(mark: Dictionary) -> bool: return mark["node"] == psu_rack)
	check(marks.size() == 1 and marks[0]["tint"] == Rack.PART_COLORS["psu"], "Its halo takes the part's colour.")
	var psu_art: Vector2i = level.art.texture("props", "psu").get_image().get_used_rect().size
	var dimm_art: Vector2i = level.art.texture("props", "dimm").get_image().get_used_rect().size
	check(float(psu_art.x) / psu_art.y != float(dimm_art.x) / dimm_art.y, "The two parts differ in shape, so colour is not the only clue.")
	level.carried_part = ""
	level.step(DT)
	check(not psu_rack.lit, "The light goes out when the part is let go.")
	level.free()
	level = null


# Every prompt on levels 03 to 10 stays in the header for screen readers but draws no words.
func check_later_levels() -> void:
	for slug: String in LATER:
		load_level("res://levels/%s.level" % slug)
		await process_frame
		var header: Dictionary = level.level["header"]
		for prompt: Dictionary in header.get("prompts", []):
			level.hud.set_prompt(prompt)
			var model: Dictionary = level.hud.prompt_model()
			var spoken: String = prompt["text"] if not prompt["text"].is_empty() else prompt["status"]
			check(model["description"].contains(spoken), "%s: screen readers still hear '%s'." % [slug, spoken])
			check(model["quiet"] and model["status"] == "" and level.hud.prompt_label.text == "" and not level.hud.hold_label.visible and not level.hud.prompt_graphic.visible, "%s: '%s' draws no words." % [slug, spoken])
		for node: Node in level.entities["switches"] + level.entities["work"] + level.entities["work_resources"]:
			check(node.visual_cues, "%s: %s draws pictures, not labels." % [slug, node.name])
		for source: Node in level.entities["work_resources"]:
			if source.order.definition["type"] == "extinguish_fire":
				check(CueMarks.REFILL_ORDER_MARK_OFFSET.x >= 22.0, "%s: refill and order badges have a clear gap." % slug)
		check(level.hud.task_list.get_child_count() > 0 and level.hud.task_list.get_children().all(func(row: Node) -> bool: return not (row.get_child(1) as Label).visible and row.get_child(0).visible), "%s: the task list keeps its done and open icons but draws no words." % slug)
		check(level.hud.task_lines().size() == level.tasks.entries().size(), "%s: task instructions stay available to screen readers." % slug)
		check(level.hud.prompt_row.accessibility_description.contains(level.hud.task_lines()[0]), "%s: the task words are in the native screen reader description." % slug)
		for panel in level.entities["switches"]:
			check(panel.order >= 1 and panel.order <= 3, "%s: a switch counts its place with 1 to 3 pips." % slug)
		var tints := {}
		for station in level.entities["work"]:
			tints[station.tint] = station.order.definition["id"]
			for source in level.entities["work_resources"]:
				if source.order == station.order:
					check(source.tint == station.tint, "%s: a supply wears the colour of its work order." % slug)
					check(source.order_index == station.order_index, "%s: a supply shares the station's order symbol." % slug)
		check(tints.size() == level.entities["work"].size(), "%s: each work order has its own colour." % slug)
		var station_indexes := {}
		for station in level.entities["work"]:
			station_indexes[station.order_index] = true
		check(station_indexes.size() == level.entities["work"].size(), "%s: each work order has its own symbol." % slug)
		if slug == "06-cooling-gallery":
			var cooling: Node = level.entities["work"].filter(func(station: Node) -> bool: return station.order.definition["type"] == "restore_cooling")[0]
			cooling.order.unit.diagnosed = true
			cooling.order.unit.valve_open = true
			cooling.order.unit.filter_installed = false
			cooling.queue_redraw()
			check(cooling.shows_missing_filter_cue(), "06-cooling-gallery: the controller shows the missing filter cue.")
			check(cooling.art.has("work", "filter"), "06-cooling-gallery: the filter picture the controller shows exists.")
	level.free()


func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)
	else:
		print("ok: ", message)
