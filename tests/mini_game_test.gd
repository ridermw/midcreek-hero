extends SceneTree

const Game = preload("res://game/mini_games/find_red_lights.gd")
const DT := 1.0 / 60.0

var checks: int = 0
var failures: int = 0


func _initialize() -> void:
	run.call_deferred()


func job(faults: Array[Vector2i]) -> Game:
	var game := Game.new()
	game.start(faults)
	return game


func tap(game: Game) -> Array[String]:
	return game.step(DT, {"a_down": true, "a_pressed": true})


func release(game: Game) -> Array[String]:
	return game.step(DT, {"a_released": true})


func tap_a(game: Game) -> void:
	tap(game)
	release(game)


func hold_a(game: Game, seconds: float) -> void:
	tap(game)
	for i: int in range(roundi(seconds * 60.0)):
		game.step(DT, {"a_down": true})
	release(game)


func press_b(game: Game) -> void:
	game.step(DT, {"b_pressed": true})


func settle(game: Game, seconds := 1.0) -> void:
	for i: int in range(roundi(seconds * 60.0)):
		game.step(DT, {})


func run() -> void:
	var game := job([Vector2i(2, 1)])
	tap_a(game)
	check(game.rack == 1 and not game.inside, "A tap moves to the next rack.")
	hold_a(game, 0.6)
	check(game.rack == 1 and game.inside and game.blade == 0, "A hold goes into the rack and does not also move the choice.")
	tap_a(game)
	check(game.blade == 1 and game.inside, "Inside, a tap moves to the next blade.")
	hold_a(game, 0.6)
	check(not game.inside and game.rack == 1, "Holding again goes back to the rack list.")
	var quick := job([Vector2i(2, 1)])
	quick.step(DT, {"a_pressed": true, "a_released": true})
	check(quick.rack == 1, "A tap that goes down and up in one step still counts.")
	var before := job([Vector2i(2, 1)])
	before.step(DT, {"a_down": true})
	before.step(DT, {"a_released": true})
	check(before.rack == 0, "A release with no press in the panel moves nothing.")

	var enter := job([Vector2i(0, 2)])
	press_b(enter)
	check(enter.inside and enter.blade == 0, "B on the rack list opens the rack.")

	var wrong := job([Vector2i(0, 2)])
	press_b(wrong)
	press_b(wrong)
	check(wrong.faults.size() == 1 and wrong.wrong == Vector2i(0, 0) and wrong.shake() > 0.0 and wrong.edge() == "bad", "B on the wrong blade shakes and fixes nothing.")
	settle(wrong)
	check(wrong.edge() == "" and wrong.faults.size() == 1 and not wrong.done, "A mistake wears off and leaves the job as it was.")
	tap_a(wrong)
	tap_a(wrong)
	press_b(wrong)
	settle(wrong, Game.REPAIR_SECONDS + 0.1)
	check(wrong.faults.is_empty() and wrong.done, "After a mistake the right blade can still be fixed.")

	var two := job([Vector2i(0, 1), Vector2i(0, 3)])
	press_b(two)
	tap_a(two)
	press_b(two)
	check(two.is_repairing(), "B on a blinking blade starts the repair.")
	check(not two.buttons()["a"]["enabled"], "A does nothing while the repair runs.")
	settle(two, Game.REPAIR_SECONDS + 0.1)
	check(two.faults == [Vector2i(0, 3)] and not two.done and two.inside, "Two faults in one rack: the rack stays open after the first is fixed.")
	tap_a(two)
	tap_a(two)
	press_b(two)
	settle(two, Game.REPAIR_SECONDS + 0.1)
	check(two.done and two.faults.is_empty(), "Fixing the second fault in the same rack finishes the job.")

	var three := job([Vector2i(0, 0), Vector2i(2, 4), Vector2i(5, 2)])
	var events: Array[String] = []
	for target: Vector2i in [Vector2i(0, 0), Vector2i(2, 4), Vector2i(5, 2)]:
		while three.rack != target.x:
			tap_a(three)
		press_b(three)
		while three.blade != target.y:
			tap_a(three)
		press_b(three)
		events.append_array(three.step(Game.REPAIR_SECONDS + 0.01, {}))
		check(not three.is_repairing(), "The repair ends on time.")
		if target != Vector2i(5, 2):
			check(not three.inside, "A rack with nothing left goes back to the rack list.")
	check(three.done and "done" in events and events.count("fixed") == 3, "Three faults: the job finishes only after all three are fixed.")

	var easy := job([Vector2i(0, 3)])
	press_b(easy)
	for i: int in range(Game.EASE_AFTER):
		press_b(easy)
		settle(easy, 0.4)
	check(easy.blade == 3, "After three mistakes in a row the choice moves to the blinking blade.")

	var assist := job([Vector2i(2, 1)])
	press_b(assist)
	for i: int in range(Game.EASE_AFTER):
		press_b(assist)
		settle(assist, 0.4)
	check(assist.inside and assist.rack == 2 and assist.blade == 1, "Mistake assistance finds a fault outside the selected rack.")

	var layouts_equal := true
	for seed_value: int in range(40):
		var one := Game.layout(seed_value)
		layouts_equal = layouts_equal and one == Game.layout(seed_value) and one.size() >= 1 and one.size() <= 3
		for fault: Vector2i in one:
			layouts_equal = layouts_equal and fault.x < Game.RACKS and fault.y < Game.BLADES and one.count(fault) == 1
	check(layouts_equal, "A layout has one to three different blades and the same seed gives the same layout.")
	var sizes := {}
	for seed_value: int in range(40):
		sizes[Game.layout(seed_value).size()] = true
	check(sizes.size() == 3, "Layouts of one, two and three faults all occur.")

	var inside := job([Vector2i(0, 3)])
	check(inside.buttons()["b"]["icon"] == "magnifier" and inside.buttons()["a"]["icon"] == "next", "On the rack list B shows the open picture and A shows next.")
	press_b(inside)
	check(inside.buttons()["b"]["icon"] == "wrench" and inside.buttons()["a"]["icon"] == "down", "Inside, B shows the wrench and A shows down.")
	check(inside.buttons()["a"]["ring"] == "extra", "A keeps a faint ring: holding does something extra.")

	print("MINI_GAME_TEST_COMPLETE: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)
