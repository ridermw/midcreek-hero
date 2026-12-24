# godot_test_args: --fixed-fps 60
extends SceneTree

const LEVEL := preload("res://game/level.tscn")
const Runner := preload("res://game/route_runner.gd")
const SaveStore := preload("res://game/save_store.gd")
const DT := 1.0 / 60.0
var checks := 0
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	await check_pump_station()
	await check_snag()
	await check_recovery()
	await check_lift()
	var count := 0
	for file: String in DirAccess.get_files_at("res://levels/routes"):
		if not file.ends_with(".route.json") or file.substr(0, 2) not in SaveStore.SHIPPED_IDS:
			continue
		var level := LEVEL.instantiate()
		level.explore = true
		level.level_path = "res://levels/" + file.trim_suffix(".route.json") + ".level"
		root.add_child(level)
		var steps: Array = JSON.parse_string(FileAccess.get_file_as_string("res://levels/routes/" + file))
		# Preserve lift timing while replacing all work inputs with idle time.
		for i in range(steps.size()):
			var step: Dictionary = steps[i]
			if step.get("tap", "") == "interact":
				steps[i] = {"wait": DT}
			elif "hold" in step:
				step.hold.erase("interact")
				if step.hold.is_empty():
					steps[i] = {"wait": step.seconds}
		var runner := Runner.new(steps)
		while not level.completed and not runner.failed and not runner.done() and not level.entities.exit.in_range(level.player.position):
			runner.apply(level, DT)
			await physics_frame
		level.use_action_override = false
		level.player.use_override = false
		await process_frame
		check(not level.completed and level.hud.prompt.action == "interact" and level.hud.prompt_model()["b"]["icon"] == "door", file + ": arrival offers the door on B.")
		Input.action_press("move_up")
		await process_frame
		Input.action_release("move_up")
		check(level.completed and not runner.failed and level.respawns == 0, file + ": movement reaches exit. " + runner.error_message)
		check(level.tasks.completed_ids().is_empty() and level.health.hits_taken == 0 and level.timer.elapsed == 0, file + ": no work, hits or time.")
		level.queue_free()
		await process_frame
		count += 1
	check(count == 10, "All 10 Explore routes ran.")
	print("EXPLORE_ROUTE_TEST_COMPLETE: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func check_pump_station() -> void:
	var level := LEVEL.instantiate()
	level.explore = true
	level.level_path = "res://levels/11-pump-station.level"
	root.add_child(level)
	Input.action_press("move_right")
	var crossed := false
	for frame in range(120):
		await physics_frame
		if level.entities.exit.in_range(level.player.position):
			crossed = true
		if level.completed or level.player.position.x >= 336:
			break
	Input.action_release("move_right")
	check(crossed and not level.completed and level.player.on_ladder and level.hud.prompt.action == "", "Walk past the Pump Station exit to the first ladder.")
	level.queue_free()
	await process_frame


func check_snag() -> void:
	var level := LEVEL.instantiate()
	level.explore = true
	level.level_path = "res://levels/01-cold-aisle.level"
	root.add_child(level)
	# The level opens with gaps in the floor that only a jump crosses.
	var floor_row: int = level.level["height"] - 1
	var gaps: Array[int] = []
	for x: int in range(1, level.level["width"]):
		if not level.level["solids"].has(Vector2i(x, floor_row)) and level.level["solids"].has(Vector2i(x - 1, floor_row)):
			gaps.append(x)
	var snag: Node2D = level.entities.hazards[0]
	Input.action_press("move_right")
	var contact := false
	var jump_frames := 0
	for frame in range(600):
		await physics_frame
		var edge_gap: float = gaps[0] * 32.0 - level.player.position.x
		if jump_frames == 0 and edge_gap > 0.0 and edge_gap < 40.0 and gaps.size() > 1:
			gaps.pop_front()
			jump_frames = 20
			Input.action_press("jump")
		elif jump_frames > 0:
			jump_frames -= 1
			if jump_frames == 0:
				Input.action_release("jump")
		if snag.hit_rect().intersects(level.player.hit_rect()):
			contact = true
		if contact and level.player.position.x > snag.position.x + 128.0:
			break
	check(contact and level.respawns == 0 and level.health.hits_taken == 0, "Run through a patrolling snag without damage.")
	for frame in range(600):
		await physics_frame
		if level.respawns > 0:
			break
	Input.action_release("move_right")
	check(level.respawns == 1 and level.player.position.distance_to(level.checkpoints.spawn_position) < 4, "Running off the first ledge returns to the start.")
	level.queue_free()
	await process_frame


func check_recovery() -> void:
	var level := LEVEL.instantiate()
	level.explore = true
	level.level_path = "res://tests/fixtures/liquid.level"
	root.add_child(level)
	Input.action_press("move_right")
	Input.action_press("interact")
	var contact := false
	for frame in range(150):
		await physics_frame
		if level.entities.liquids[0].hit_rect().intersects(level.player.hit_rect()):
			contact = true
	Input.action_release("move_right")
	Input.action_release("interact")
	check(contact and level.player.position.x > 416 and level.respawns == 0, "Run through live liquid without dying.")
	check(not level.player.locked and level.hud.task_lines().is_empty() and level.tasks.completed_ids().is_empty(), "Repair input cannot lock movement or start work.")
	var spawn: Vector2 = level.checkpoints.spawn_position
	check(level.checkpoints.index >= 0, "Reached a real checkpoint.")
	level.player.position.y = level.level.height * 32 + 60
	for frame in range(60):
		await physics_frame
		if level.respawns > 0:
			break
	check(level.respawns == 1 and level.player.position.distance_to(spawn) < 2, "Fall returns to checkpoint.")
	check(not level.timer.running and level.entities.exit.open and not level.player.locked, "Recovery cannot restore work or a deadline.")
	Input.action_press("move_right")
	for frame in range(10):
		await physics_frame
	Input.action_release("move_right")
	check(level.respawns == 1 and level.player.position.x > spawn.x, "Move after a single recovery.")
	level.queue_free()
	await process_frame


func check_lift() -> void:
	var level := LEVEL.instantiate()
	level.explore = true
	level.level_path = "res://levels/04-power-room.level"
	root.add_child(level)
	var lift: Node2D = level.entities.lifts[0]
	level.player.respawn(lift.position + Vector2.UP)
	var start: float = level.player.position.y
	for frame in range(235):
		await physics_frame
	check(level.player.is_on_floor() and level.player.position.y < start - 140, "The moving lift carries the hero up.")
	level.queue_free()
	await process_frame


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL: ", message)
