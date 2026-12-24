extends SceneTree

const LEVEL = preload("res://game/level.tscn")
const DT := 1.0 / 60.0
var checks := 0
var failures := 0
var level: Node


func _initialize() -> void:
	run.call_deferred()


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)
		print("FAIL: " + message)


func fixture() -> Dictionary:
	if is_instance_valid(level):
		level.free()
	level = LEVEL.instantiate()
	level.level_path = "res://tests/fixtures/hot_aisle.level"
	root.add_child(level)
	level.set_physics_process(false)
	level.player.set_physics_process(false)
	level.use_action_override = true
	var rack: Node2D
	for candidate in level.entities["racks"]:
		if candidate.kind == "diagnose_repair":
			rack = candidate
	var part: Node2D = level.entities["parts"][0]
	rack.position = part.position + Vector2(40, 0)
	return {"part": part, "rack": rack}


func stand(part: Node2D, offset: float) -> void:
	level.player.position = part.position + Vector2(offset, 0)
	level.step(DT)


func press_b() -> void:
	level.action_override = {&"interact": true}
	level.step(DT)
	level.action_override = {}
	level.step(DT)


func b_icon() -> String:
	return level.hud.prompt_model()["b"]["icon"]


func run() -> void:
	var things := fixture()
	var part: Node2D = things["part"]
	var rack: Node2D = things["rack"]
	stand(part, 4.0)
	check(level._focus == part and b_icon() == "hand", "B shows the hand when the part is the nearest thing.")
	stand(part, 30.0)
	check(level._focus == rack and b_icon() == "magnifier", "B moves to the rack once it is clearly nearer.")
	stand(part, 21.0)
	check(level._focus == rack, "A near tie keeps the rack, so B does not flicker.")
	stand(part, 19.0)
	check(level._focus == rack, "A slightly nearer part does not steal B.")
	stand(part, 4.0)
	check(level._focus == part, "A clearly nearer part takes B back.")

	things = fixture()
	part = things["part"]
	rack = things["rack"]
	stand(part, 4.0)
	stand(part, 21.0)
	press_b()
	check(not rack.diagnosed and level.carried_part == part.task_id, "B picks the part when it is nearest, not the rack.")

	things = fixture()
	part = things["part"]
	rack = things["rack"]
	stand(part, 30.0)
	press_b()
	check(rack.diagnosed and not part.taken, "B diagnoses the nearer rack and leaves the part.")
	level.queue_free()
	print("INTERACT_FOCUS_TEST_COMPLETE: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
