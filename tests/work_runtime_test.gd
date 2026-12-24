extends SceneTree

const LEVEL = preload("res://game/level.tscn")
const HoldPressure = preload("res://game/mini_games/hold_pressure.gd")
const LockDown = preload("res://game/mini_games/lock_down.gd")
const SweepFlames = preload("res://game/mini_games/sweep_flames.gd")
var checks := 0
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var tasks := [
		{"id": "cable", "type": "run_cable", "required": true, "sites": [[8, 3], [12, 3], [16, 3]], "resources": [{"kind": "spool", "cell": [4, 3]}]},
		{"id": "cool", "type": "restore_cooling", "required": true, "sites": [[24, 3], [28, 3]], "resources": [{"kind": "filter", "cell": [20, 3]}], "effect_cells": [[32, 3]]},
		{"id": "leak", "type": "contain_leak", "required": true, "sites": [[40, 3], [44, 3]], "resources": [{"kind": "seal", "cell": [36, 3]}], "effect_cells": [[48, 3]]},
	]
	var row := ".".repeat(56)
	for entry: Array in [[0, "P"], [2, "C"], [18, "C"], [34, "C"], [32, "v"], [48, "~"], [55, "E"]]:
		row[entry[0]] = entry[1]
	var header := {"name": "Work runtime", "background": "cold-aisle", "music": "cold-aisle", "par_seconds": 100, "sla_seconds": 200, "tasks": tasks}
	var file := FileAccess.open("user://work-runtime.level", FileAccess.WRITE)
	file.store_string(JSON.stringify(header) + "\n---\n" + (".".repeat(56) + "\n").repeat(3) + row + "\n" + "#".repeat(56))
	file.close()
	var level := LEVEL.instantiate()
	level.level_path = "user://work-runtime.level"
	root.add_child(level)
	level.set_physics_process(false)
	level.player.set_physics_process(false)
	check(level.error_message.is_empty(), "Coordinate work loads into the real level: " + level.error_message)
	if level.error_message.is_empty():
		check(level.entities["work"].size() == 3 and level.entities["work_resources"].size() == 3, "Builder creates task owners and resource sources.")
		var before: Dictionary = level.capture_state()
		act(level, 4, "interact")
		check(level.work_inventory.carried == "cable:0", "Selected source puts its task resource in the shared slot.")
		act(level, 8, "interact")
		check(level.work_inventory.carried.is_empty(), "Connecting source consumes only its spool.")
		var partial: Dictionary = level.capture_state()
		act(level, 12, "interact")
		act(level, 16, "interact")
		check(level.tasks.is_done("cable"), "Last cable point completes its registry task.")
		level.restore_state(partial)
		check(level.entities["work"][0].order.unit.next_point == 1, "Restoring partial cable removes later anchors.")
		level.restore_state(before)
		check(level.work_inventory.available("cable:0"), "Earlier checkpoint returns consumed spool to source.")
		act(level, 20, "interact")
		act(level, 24, "interact")
		act(level, 28, "interact")
		act(level, 24, "interact")
		check(level.mini_game is LockDown and not level.tasks.is_done("cool"), "Fitting the filter opens the lock-down panel and does not finish by itself.")
		play(level)
		check(level.mini_game == null and level.entities["work"][1].order.unit.filter_installed and not level.tasks.is_done("cool"), "Locking the filter in fits it and the fan still waits.")
		hold(level, 24, "interact", 200)
		check(level.mini_game is HoldPressure and not level.tasks.is_done("cool"), "Holding B at the controller opens the pressure panel and never starts the fan.")
		level.action_override = {}
		level.step(1.0 / 60.0)
		play(level)
		check(level.tasks.is_done("cool"), "Cooling stages complete through level input.")
		var vent = level.entities["hazards"][0]
		vent.advance(10.0)
		check(not vent.active, "Cooling completion disables the bound heat source across later cycles.")
		level.restore_state(before)
		vent.advance(10.0)
		check(vent.enabled, "Earlier checkpoint restores cooling's bound hazard.")
		act(level, 36, "interact")
		act(level, 40, "interact")
		act(level, 40, "interact")
		check(level.mini_game is LockDown, "Fitting the seal opens the lock-down panel.")
		play(level)
		check(level.entities["work"][2].order.unit.seal_installed and not level.tasks.is_done("leak"), "Locking the seal in does not finish the leak.")
		act(level, 44, "interact")
		check(level.mini_game is HoldPressure and level.entities["liquids"][0].active, "The drain opens the pressure panel while the water stays.")
		play(level)
		check(level.tasks.is_done("leak") and not level.entities["liquids"][0].active, "Completed drain disables only its bound liquid.")
		level.restore_state(before)
		check(level.entities["liquids"][0].active, "Checkpoint rollback restores dangerous liquid.")
	level.queue_free()
	await process_frame
	tasks = [
		{"id": "rack", "type": "assemble_rack", "required": true, "sites": [[8, 3]], "resources": [{"kind": "chassis", "cell": [4, 3]}, {"kind": "psu", "cell": [12, 3]}, {"kind": "dimm", "cell": [16, 3]}]},
		{"id": "fire", "type": "extinguish_fire", "required": true, "sites": [[24, 3]], "resources": [{"kind": "extinguisher", "cell": [20, 3]}], "effect_cells": [[28, 3]]},
		{"id": "power", "type": "restore_power", "required": true, "sites": [[40, 3]], "resources": [{"kind": "fuse", "cell": [36, 3]}]},
	]
	row[32] = "."
	row[48] = "."
	row[28] = "f"
	header["tasks"] = tasks
	file = FileAccess.open("user://work-runtime.level", FileAccess.WRITE)
	file.store_string(JSON.stringify(header) + "\n---\n" + (".".repeat(56) + "\n").repeat(3) + row + "\n" + "#".repeat(56))
	file.close()
	level = LEVEL.instantiate()
	level.level_path = "user://work-runtime.level"
	root.add_child(level)
	level.set_physics_process(false)
	level.player.set_physics_process(false)
	check(level.error_message.is_empty(), "Rack, fire, and power load into the real level.")
	if level.error_message.is_empty():
		act(level, 12, "interact")
		act(level, 8, "interact")
		check(level.work_inventory.carried == "rack:1" and level.hud.prompt["status"].contains("chassis"), "Blocked rack keeps its resource and owns its prerequisite prompt.")
		act(level, 4, "interact")
		check(level.work_inventory.available("rack:1"), "Explicit exchange returns the previous resource to its source.")
		act(level, 8, "interact")
		for column: int in [12, 16]:
			act(level, column, "interact")
			act(level, 8, "interact")
		hold(level, 8, "interact", 50)
		act(level, 8, "")
		hold(level, 8, "interact", 50)
		check(not level.tasks.is_done("rack"), "Interrupted rack tests discard only their current hold.")
		hold(level, 8, "interact", 100)
		check(level.tasks.is_done("rack"), "Installed components survive interruption and permit the final test.")
		act(level, 20, "interact")
		var partial: Dictionary = level.capture_state()
		var flame = level.entities["hazards"][0]
		act(level, 24, "interact")
		check(level.mini_game is SweepFlames and level.entities["hazards"][0].active and not level.tasks.is_done("fire"), "The fire site opens the sweep panel and does not put the fire out by itself.")
		level.action_override = {}
		level.step(1.0 / 60.0)
		level.action_override = {"interact": true}
		for tick: int in range(60 * 30):
			level.step(1.0 / 60.0)
		check(level.mini_game is SweepFlames and level.mini_game.dry and level.mini_game.pressed_any and level.entities["hazards"][0].active and level.entities["work"][1].order.unit.intensity > 2.9, "Holding B for ever drains the tank and leaves the fire burning and the panel open.")
		level.action_override = {}
		level.step(1.0 / 60.0)
		play(level)
		check(level.mini_game == null and level.tasks.is_done("fire") and not level.entities["hazards"][0].active, "Winning the sweep puts out the bound fire.")
		check(is_equal_approx(flame.intensity, 0.0) and level.work_inventory.carried.is_empty(), "The room's fire is out and the extinguisher is used up.")
		level.restore_state(partial)
		check(level.entities["hazards"][0].active and is_equal_approx(level.entities["work"][1].order.unit.intensity, 3.0), "Rollback brings the fire back.")
		check("intensity" in flame and is_equal_approx(flame.intensity, level.entities["work"][1].order.unit.intensity), "Checkpoint restoration reapplies visible fire intensity.")
		act(level, 36, "interact")
		act(level, 40, "interact")
		act(level, 40, "interact")
		act(level, 40, "interact")
		check(level.mini_game != null and not level.tasks.is_done("power"), "The last power step opens the balance panel and does not finish by itself.")
		level.mini_game.start(1)
		level.action_override = {}
		level.step(1.0 / 60.0)
		for i: int in range(8):
			level.action_override = {"interact": true} if level.mini_game.left <= level.mini_game.right else {"jump": true}
			level.step(1.0 / 60.0)
			level.action_override = {}
			level.step(1.0 / 60.0)
		check(level.mini_game == null and level.tasks.is_done("power"), "Balancing the load completes the power branch at once.")
		check(level.entities["work"][2].order.unit.energized, "The branch is live the moment the last block lands.")
		var station = level.entities["work"][0]
		station.order.done = false
		station.sites[0] = Vector2(24 * 32 + 16, 128)
		station.order.unit.installed.clear()
		act(level, 24, "interact")
		check(level.hud.prompt["status"].contains("chassis"), "A selected blocked station keeps its prompt when another task overlaps its range.")
	level.queue_free()
	await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://work-runtime.level"))
	print("WORK_RUNTIME_TEST_COMPLETE: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func act(level: Node, column: int, action: String) -> void:
	level.player.position = Vector2(column * 32 + 16, 128)
	level.use_action_override = true
	level.action_override = {}
	level.step(1.0 / 60.0)
	if not action.is_empty():
		level.action_override = {action: true}
		level.step(1.0 / 60.0)


# Plays the open mini-game like a careful person until it closes.
func play(level: Node) -> void:
	level.action_override = {}
	level.step(1.0 / 60.0)
	var game: RefCounted = level.mini_game
	for tick: int in range(1800):
		if level.mini_game != game:
			break
		if game is LockDown:
			level.action_override = {"interact": game.distance() < 0.1}
		elif game is SweepFlames:
			var under: int = game.flame_under()
			level.action_override = {"interact": under >= 0 and game.heights[under] > 0.0 and game.tank > 0.06 and not game.dry}
		else:
			level.action_override = {"jump": game.needle < 0.63, "interact": game.needle > 0.7}
		level.step(1.0 / 60.0)
	level.action_override = {}
	for tick: int in range(40):
		level.step(1.0 / 60.0)


func hold(level: Node, column: int, action: String, ticks: int) -> void:
	act(level, column, "")
	level.action_override = {action: true}
	for tick: int in range(ticks):
		level.step(1.0 / 60.0)


func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		print("FAIL: " + message)
