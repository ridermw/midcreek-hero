extends SceneTree

const CleanTip = preload("res://game/mini_games/clean_tip.gd")
const FindBreak = preload("res://game/mini_games/find_break.gd")
const MatchSignal = preload("res://game/mini_games/match_signal.gd")
const WorkSchema = preload("res://game/tasks/work_schema.gd")
const LEVEL = preload("res://game/level.tscn")
const DT := 1.0 / 60.0
const REACTION := 0.35

var checks: int = 0
var failures: int = 0


func _initialize() -> void:
	run.call_deferred()


func tap(game: RefCounted, input: String) -> Array[String]:
	var events: Array[String] = game.step(DT, {input: true})
	game.step(DT, {})
	return events


# Plays like someone who needs a third of a second to react; returns the seconds it took, or -1 if it never finished.
func play(game: RefCounted, limit := 30.0) -> float:
	var time := 0.0
	var wait := 0.0
	while time < limit and not game.done:
		time += DT
		wait = maxf(0.0, wait - DT)
		var input := {}
		if wait <= 0.0:
			input = decide(game)
			if not input.is_empty():
				wait = REACTION
		game.step(DT, input)
	return time if game.done else -1.0


func decide(game: RefCounted) -> Dictionary:
	if game is FindBreak:
		return {"b_pressed": true} if game.mark_left <= 0.0 and absf(game.pulse - game.break_at) < 0.02 else {}
	if game is CleanTip:
		if game.wipe_left > 0.0 or game.spots.is_empty():
			return {}
		return {"a_pressed": true} if game.count("oil") > 0 else {"b_pressed": true}
	if game.matched():
		return {}
	if game.spacing != game.target_spacing:
		return {"b_pressed": true}
	return {"a_pressed": true}


func make(kind: GDScript, seed_value := 7) -> RefCounted:
	var game: RefCounted = kind.new()
	game.start(seed_value)
	return game


func run() -> void:
	find_break()
	clean_tip()
	match_signal()
	await level_flow()
	print("FIBER_MINI_GAMES_TEST_COMPLETE: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func find_break() -> void:
	var game: FindBreak = make(FindBreak)
	var seconds := play(game)
	check(game.done and seconds >= 2.0 and seconds <= 8.0, "Finding the break twice takes a few seconds on a first try (%.1f s)." % seconds)
	check(game.edge() == "good", "A found break lights the frame.")

	game = make(FindBreak)
	while game.pulse < game.joints[0] - 0.005:
		game.step(DT, {})
	var events: Array[String] = tap(game, "b_pressed")
	check(events == ["bad"] and game.found == 0 and game.mark_left == 0.0 and not game.done, "Marking a joint instead of the break is a mistake and finds nothing.")
	check(game.edge() == "bad" and game.shake() > 0.0, "The mistake shows in the frame and a shake.")
	game.step(1.0, {})
	check(game.edge() == "" and not game.done, "The frame settles and the job goes on.")

	game = make(FindBreak)
	var cues := 0
	var cue_gap := -1.0
	var early := game.summary()
	while game.pulse < game.break_at + game.window() + 0.01:
		var step_events: Array[String] = game.step(DT, {})
		if "near" in step_events:
			cues += 1
			cue_gap = (game.break_at - game.window() - game.pulse) / game.speed()
		check(game.summary() == early, "The spoken summary does not change as the pulse moves.")
	check(cues == 1 and cue_gap > 0.2, "A cue sounds once, at least 0.2 s before the pulse reaches the mark window (%.2f s)." % cue_gap)

	game = make(FindBreak)
	var slow: float = game.speed()
	for i: int in range(FindBreak.EASE_AFTER):
		game.step(DT, {"b_pressed": true})
		game.step(DT, {})
	check(game.eased and game.speed() < slow and game.window() > FindBreak.WINDOW, "Three mistakes in a row make the pulse slower and the mark wider.")

	game = make(FindBreak)
	for i: int in range(60 * 30):
		game.step(DT, {"a_down": true, "b_down": true})
	check(not game.done and not game.pressed_any and game.found == 0, "Holding either button for half a minute finds nothing.")
	var only_a: FindBreak = make(FindBreak)
	for i: int in range(60 * 30):
		tap(only_a, "a_pressed")
	check(not only_a.done, "Sending pulses without marking never finishes.")

	var second: FindBreak = make(FindBreak)
	var first_speed: float = second.speed()
	while second.found == 0:
		second.step(DT, {"b_pressed": absf(second.pulse - second.break_at) < 0.02})
	second.step(1.0, {})
	check(second.found == 1 and second.speed() > first_speed, "The second pulse is a little faster.")

	var sane := true
	for seed_value: int in range(300):
		var sample: FindBreak = make(FindBreak, seed_value)
		sane = sane and sample.break_at > sample.joints[1] + 0.05 and sample.joints[1] > sample.joints[0] + 0.05 and sample.break_at < 0.95
		sane = sane and play(sample) > 0.0
	check(sane, "Whatever the seed, the break comes after both joints and can be found.")
	check(make(FindBreak, 3).break_at == make(FindBreak, 3).break_at, "The same seed puts the break in the same place.")


func clean_tip() -> void:
	var game: CleanTip = make(CleanTip)
	var seconds := play(game)
	check(game.done and game.edge() == "good" and seconds >= 2.0 and seconds <= 8.0, "Using wet then dry until clean wins within a few seconds (%.1f s)." % seconds)

	game = make(CleanTip)
	var before: Array = game.spots.duplicate(true)
	game.spots.assign(game.spots.filter(func(spot: Dictionary) -> bool: return spot["kind"] == "oil"))
	var oily: Array = game.spots.duplicate(true)
	tap(game, "b_pressed")
	game.step(1.0, {})
	check(game.spots == oily and game.edge() == "" and not game.done, "The dry tool does nothing to oil, and it is not a mistake.")
	game.spots.assign(before.filter(func(spot: Dictionary) -> bool: return spot["kind"] == "dust"))
	var dusty: Array = game.spots.duplicate(true)
	tap(game, "a_pressed")
	game.step(1.0, {})
	check(game.spots == dusty and game.shake() == 0.0, "The wet tool does nothing to dust.")

	game = make(CleanTip)
	tap(game, "a_pressed")
	game.step(1.0, {})
	check(game.count("film") > 0 and game.count("oil") < make(CleanTip).count("oil"), "The wet tool loosens oil.")
	check(game.spots.size() == SPOTS_TOTAL, "Loosening takes nothing away.")
	tap(game, "b_pressed")
	game.step(1.0, {})
	check(game.spots.size() < SPOTS_TOTAL, "The dry tool lifts dust and loosened oil.")

	game = make(CleanTip)
	for i: int in range(60 * 30):
		game.step(DT, {"a_down": true, "b_down": true})
	check(not game.done and not game.pressed_any, "Holding either tool for half a minute cleans nothing.")
	for tool: String in ["a_pressed", "b_pressed"]:
		var spam: CleanTip = make(CleanTip)
		for i: int in range(60 * 30):
			tap(spam, tool)
		check(not spam.done, "Using only one tool never finishes.")

	game = make(CleanTip)
	game.spots.assign(game.spots.filter(func(spot: Dictionary) -> bool: return spot["kind"] == "oil"))
	for i: int in range(CleanTip.EASE_AFTER):
		tap(game, "b_pressed")
		game.step(1.0, {})
	check(game.eased and game.per_wipe() > CleanTip.PER_WIPE, "Three useless wipes in a row make each wipe clear more.")

	game = make(CleanTip)
	game.spots.clear()
	game.step(DT, {})
	check(game.looking() and not game.buttons()["a"]["enabled"] and game.look > 0.0, "A clean tip gets a second look before it is done.")
	check(make(CleanTip, 5).spots == make(CleanTip, 5).spots, "The same seed gives the same dust and oil.")


func match_signal() -> void:
	var game: MatchSignal = make(MatchSignal)
	var seconds := play(game)
	check(game.done and game.edge() == "good" and seconds >= 2.0 and seconds <= 8.0, "Covering the faint wave twice wins within a few seconds (%.1f s)." % seconds)

	game = make(MatchSignal)
	game.spacing = game.target_spacing
	game.height = game.target_height
	game.step(MatchSignal.HOLD_SECONDS * 0.5, {})
	check(game.matched() and not game.done and game.found == 0, "Covering the faint wave is not enough until it is held.")
	tap(game, "b_pressed")
	game.step(MatchSignal.HOLD_SECONDS * 0.6, {})
	check(not game.matched() and game.held == 0.0 and game.found == 0, "Turning away from the faint wave starts the hold over.")

	game = make(MatchSignal)
	game.height = game.target_height
	game.spacing = (game.target_spacing + 1) % MatchSignal.SPACINGS
	var presses := 0
	while not game.eased and presses < 30:
		tap(game, "a_pressed")
		presses += 1
	check(game.eased and not game.done and game.hold_seconds() < MatchSignal.HOLD_SECONDS, "Overshooting the faint wave three times with button presses alone shortens the hold (%d presses)." % presses)

	for button: String in ["a_down", "b_down"]:
		var held: MatchSignal = make(MatchSignal)
		for i: int in range(60 * 30):
			held.step(DT, {button: true})
		check(not held.done and not held.pressed_any, "Holding one button for half a minute never matches.")
	for tool: String in ["a_pressed", "b_pressed"]:
		var spam: MatchSignal = make(MatchSignal)
		for i: int in range(60 * 30):
			tap(spam, tool)
		check(not spam.done, "Changing only the height or only the spacing never matches both.")

	var different := true
	for seed_value: int in range(300):
		var sample: MatchSignal = make(MatchSignal, seed_value)
		different = different and not sample.matched()
		var first := [sample.target_spacing, sample.target_height]
		sample.spacing = sample.target_spacing
		sample.height = sample.target_height
		sample.step(MatchSignal.HOLD_SECONDS + DT, {})
		different = different and not sample.matched() and [sample.target_spacing, sample.target_height] != first
	check(different, "A new wave never starts already covered.")


func level_flow() -> void:
	var good := {"type": "run_cable", "sites": [[8, 3], [12, 3], [16, 3]], "resources": [{"kind": "spool", "cell": [4, 3]}], "games": ["clean_tip", "", "match_signal"]}
	var level_data := {"width": 56, "height": 5, "solids": {}, "hazards": []}
	check(WorkSchema.validate(good, level_data).is_empty(), "A cable job can name its mini-games.")
	for games: Variant in [["clean_tip", ""], ["clean_tip", "", "juggle"], "clean_tip", ["clean_tip", "", 3]]:
		var bad := good.duplicate(true)
		bad["games"] = games
		check(not WorkSchema.validate(bad, level_data).is_empty(), "Cable mini-games must be one known name or blank per point.")
	var rack := {"type": "assemble_rack", "sites": [[8, 3]], "resources": [{"kind": "chassis", "cell": [4, 3]}, {"kind": "psu", "cell": [12, 3]}, {"kind": "dimm", "cell": [16, 3]}], "games": ["clean_tip"]}
	check(not WorkSchema.validate(rack, level_data).is_empty(), "Only cable jobs can name mini-games.")

	var exchange := LEVEL.instantiate()
	exchange.level_path = "res://levels/08-fiber-exchange.level"
	root.add_child(exchange)
	check(exchange.error_message.is_empty(), "Level 08 loads: " + exchange.error_message)
	var table := {}
	for station: Node2D in exchange.entities["work"]:
		table[station.order.definition["id"]] = station.order.definition.get("games", [])
	check(table.get("upper") == ["clean_tip", "", "match_signal"] and table.get("return") == ["find_break", "", "clean_tip"], "Level 08 asks for the mini-games in the issue's table.")
	exchange.queue_free()
	await process_frame

	var header := {"name": "Fiber flow", "background": "cold-aisle", "music": "cold-aisle", "par_seconds": 100, "sla_seconds": 200, "tasks": [
		good.merged({"id": "cable", "required": true}),
		{"id": "plain", "type": "run_cable", "required": true, "sites": [[24, 3], [28, 3], [32, 3]], "resources": [{"kind": "spool", "cell": [20, 3]}]},
		{"id": "other", "type": "run_cable", "required": true, "sites": [[40, 3], [44, 3], [48, 3]], "resources": [{"kind": "spool", "cell": [36, 3]}]},
	]}
	var row := ".".repeat(56)
	for entry: Array in [[0, "P"], [2, "C"], [18, "C"], [34, "C"], [55, "E"]]:
		row[entry[0]] = entry[1]
	var file := FileAccess.open("user://fiber-flow.level", FileAccess.WRITE)
	file.store_string(JSON.stringify(header) + "\n---\n" + (".".repeat(56) + "\n").repeat(3) + row + "\n" + "#".repeat(56))
	file.close()
	var level := LEVEL.instantiate()
	level.level_path = "user://fiber-flow.level"
	root.add_child(level)
	level.set_physics_process(false)
	level.player.set_physics_process(false)
	check(level.error_message.is_empty(), "The flow level loads: " + level.error_message)
	var order = level.entities["work"][0].order
	act(level, 4, "interact")
	act(level, 8, "interact")
	check(level.mini_game is CleanTip and order.unit.next_point == 0 and level.work_inventory.carried == "cable:0", "B at the first point opens cleaning and does not connect it by itself.")
	check(level.mini_panel.is_open(), "The cleaning shows in the panel.")
	level.action_override = {"interact": true}
	for i: int in range(60 * 10):
		level.step(DT)
	check(level.mini_game != null and order.unit.next_point == 0, "Holding B in the panel never finishes the cleaning.")
	level.action_override = {}
	level.step(DT)
	win(level)
	check(level.mini_game == null and order.unit.next_point == 1 and level.work_inventory.carried.is_empty(), "Cleaning the tip connects the first point and uses the spool.")
	act(level, 12, "interact")
	check(level.mini_game == null and order.unit.next_point == 2, "A middle point stays a single press.")
	act(level, 16, "interact")
	check(level.mini_game is MatchSignal and not level.tasks.is_done("cable"), "The last point opens the signal match.")
	level.mini_game.start(4)
	level.mini_game.spacing = level.mini_game.target_spacing
	win(level)
	check(level.mini_game == null and level.tasks.is_done("cable"), "Matching the signal finishes the cable job.")
	level.queue_free()
	await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://fiber-flow.level"))


# Plays the open mini-game to the end by pressing buttons, one press per button at a time.
func win(level: Node) -> void:
	var guard := 0
	while level.mini_game != null and guard < 60 * 40:
		guard += 1
		var press := decide(level.mini_game)
		level.action_override = {}
		if press.has("a_pressed"):
			level.action_override = {"jump": true}
		elif press.has("b_pressed"):
			level.action_override = {"interact": true}
		level.step(DT)
		level.action_override = {}
		level.step(DT)


func act(level: Node, column: int, action: String) -> void:
	level.player.position = Vector2(column * 32 + 16, 128)
	level.use_action_override = true
	level.action_override = {}
	level.step(DT)
	if not action.is_empty():
		level.action_override = {action: true}
		level.step(DT)
		level.action_override = {}
		level.step(DT)


const SPOTS_TOTAL := CleanTip.SPOTS


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		print("FAIL: " + message)
