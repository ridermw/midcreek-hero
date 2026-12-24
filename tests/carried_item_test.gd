extends SceneTree

const LEVEL = preload("res://game/level.tscn")
const LevelBuilder = preload("res://game/level_builder.gd")
const DT := 1.0 / 60.0
var checks := 0
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	await fetch_part()
	await work_order_items()
	print("CARRIED_ITEM_TEST_COMPLETE: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func fetch_part() -> void:
	var level := LEVEL.instantiate()
	level.level_path = "res://tests/fixtures/hot_aisle.level"
	root.add_child(level)
	level.set_physics_process(false)
	level.player.set_physics_process(false)
	level.use_action_override = true
	var hands = level.player.carried
	check(hands.kind.is_empty() and not hands.icon.visible, "Empty hands show nothing.")
	level.player.position = LevelBuilder.cell_to_world(Vector2i(9, 2))
	level.step(DT)
	var checkpoint_state: Dictionary = level.capture_state()
	level.player.position = LevelBuilder.cell_to_world(Vector2i(12, 2))
	level.action_override = {&"interact": true}
	level.step(DT)
	level.action_override = {}
	check(hands.kind == "psu" and hands.icon.visible and hands.icon.texture != null, "Picking up a part puts it in the hands.")
	check(not level.hud.carry_label.visible, "The carried part is no longer written on screen.")
	check(level.hud.carry_label.text == "Carrying PSU", "Screen readers can still find out what is held.")
	hands.icon.scale *= 1.2
	var pickup_scale: Vector2 = hands.icon.scale
	level._sync_held()
	check(hands._flying and hands.icon.scale == pickup_scale, "An unchanged held item keeps its pickup animation.")
	hands._process(1.0)
	hands.pose(1.0, &"idle")
	var right: Vector2 = hands.icon.global_position - level.player.global_position
	hands.pose(-1.0, &"idle")
	var left: Vector2 = hands.icon.global_position - level.player.global_position
	check(right.x > 0.0 and is_equal_approx(right.x, -left.x) and right.y == left.y, "The object turns with the hero.")
	check(right.y < -16.0 and right.y > -48.0, "The object is held at chest height, whatever the clip.")
	for clip: StringName in [&"run", &"jump", &"climb"]:
		hands.pose(1.0, clip)
		var spot: Vector2 = hands.icon.position
		check(spot.y < -8.0 and absf(spot.x) < 20.0, "The object stays against the body while %s." % clip)
	level.player.position = LevelBuilder.cell_to_world(Vector2i(6, 2))
	level.action_override = {&"interact": true}
	for i: int in range(40):
		level.step(DT)
	check(level.carried_part.is_empty() and hands.kind.is_empty() and not hands.icon.visible, "Fitting the part empties the hands.")
	level.restore_state(checkpoint_state)
	check(hands.kind.is_empty(), "A respawn before the pickup restores empty hands.")
	level.player.position = LevelBuilder.cell_to_world(Vector2i(12, 2))
	level.action_override = {}
	level.step(DT)
	level.action_override = {&"interact": true}
	level.step(DT)
	level.action_override = {}
	var held_state: Dictionary = level.capture_state()
	level.restore_state(checkpoint_state)
	check(hands.kind.is_empty() and level.hud.carry_label.text.is_empty(), "A respawn drops a part picked up after the checkpoint.")
	level.restore_state(held_state)
	check(hands.kind == "psu" and hands.icon.visible, "A respawn restores the part the checkpoint says is carried.")
	hands._flying = true
	hands.icon.scale *= 1.2
	level.restore_state(held_state)
	check(not hands._flying and is_equal_approx(hands.icon.scale.x, hands.held_scale(hands.icon.texture)), "Restoring the same held item settles its animation.")
	level.queue_free()
	await process_frame


func work_order_items() -> void:
	var tasks := [
		{"id": "rack", "type": "assemble_rack", "required": true, "sites": [[8, 3]], "resources": [{"kind": "chassis", "cell": [4, 3]}, {"kind": "psu", "cell": [12, 3]}, {"kind": "dimm", "cell": [16, 3]}]},
		{"id": "fire", "type": "extinguish_fire", "required": true, "sites": [[24, 3]], "resources": [{"kind": "extinguisher", "cell": [20, 3]}], "effect_cells": [[28, 3]]},
		{"id": "power", "type": "restore_power", "required": true, "sites": [[40, 3]], "resources": [{"kind": "fuse", "cell": [36, 3]}]},
	]
	var row := ".".repeat(56)
	for entry: Array in [[0, "P"], [2, "C"], [18, "C"], [34, "C"], [28, "f"], [55, "E"]]:
		row[entry[0]] = entry[1]
	var header := {"name": "Carried", "background": "cold-aisle", "music": "cold-aisle", "par_seconds": 100, "sla_seconds": 200, "tasks": tasks}
	var file := FileAccess.open("user://carried.level", FileAccess.WRITE)
	file.store_string(JSON.stringify(header) + "\n---\n" + (".".repeat(56) + "\n").repeat(3) + row + "\n" + "#".repeat(56))
	file.close()
	var level := LEVEL.instantiate()
	level.level_path = "user://carried.level"
	root.add_child(level)
	level.set_physics_process(false)
	level.player.set_physics_process(false)
	check(level.error_message.is_empty(), "The work order level loads: " + level.error_message)
	var hands = level.player.carried
	var start: Dictionary = level.capture_state()
	act(level, 4, "interact")
	hands._process(1.0)
	var chassis_x: float = hands.icon.position.x
	check(hands.kind == "chassis" and hands.icon.visible, "The tall chassis is shown when taken.")
	check(hands.bounds(hands.icon.texture).size.y * hands.icon.scale.y < 64.0, "The carried chassis is shorter than the hero.")
	check(chassis_x - hands.bounds(hands.icon.texture).size.x * hands.icon.scale.x / 2.0 >= 8.0, "The chassis is carried beside the hero, not over the body.")
	check(level.hud.carry_label.text.contains("chassis") and not level.hud.carry_label.visible, "The held work item is announced but not written on screen.")
	var ghosts: int = hands.get_child_count()
	act(level, 12, "interact")
	check(hands.kind == "psu", "Taking a second item swaps the hands to it.")
	check(hands.get_child_count() > ghosts, "The first item is shown going back to where it came from.")
	check(level.work_inventory.available("rack:0"), "The first item is available at its source again.")
	level.restore_state(start)
	check(hands.kind.is_empty() and not hands.icon.visible, "A respawn restores empty hands in a work order.")
	level.queue_free()
	await process_frame


func act(level: Node, column: int, action: String) -> void:
	level.player.position = Vector2(column * 32 + 16, 128)
	level.use_action_override = true
	level.action_override = {}
	level.step(DT)
	if not action.is_empty():
		level.action_override = {action: true}
		level.step(DT)


func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		print("FAIL: " + message)
