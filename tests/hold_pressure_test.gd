extends SceneTree

const Game = preload("res://game/mini_games/hold_pressure.gd")
const DT := 1.0 / 60.0

var checks: int = 0
var failures: int = 0


func _initialize() -> void:
	run.call_deferred()


func job(seed_value := 7) -> Game:
	var game := Game.new()
	game.start(seed_value)
	game.step(DT, {})
	return game


# Holds A below the green and B above it, like a careful person. Returns the seconds it took.
func play(game: Game, limit := 40.0) -> float:
	var time := 0.0
	while not game.done and time < limit:
		game.step(DT, {"a_down": game.needle < 0.63, "b_down": game.needle > 0.7})
		time += DT
	return time


func run() -> void:
	var slowest := 0.0
	var fastest := INF
	var all_won := true
	for seed_value: int in range(1, 41):
		var game := job(seed_value)
		var took := play(game)
		all_won = all_won and game.done and game.slips == 0
		slowest = maxf(slowest, took)
		fastest = minf(fastest, took)
	check(all_won, "Keeping the needle in the green fills the bar, whatever the drift.")
	check(fastest >= 2.4 and slowest <= 8.0, "A careful first try takes 4 to 8 seconds at most, never faster than the bar can fill.")

	var game := job()
	game.step(DT, {"a_down": true})
	var rose := game.needle
	game.step(DT, {"b_down": true})
	check(rose > Game.START and game.needle < rose, "A turns the pressure up and B turns it down.")
	check(game.buttons()["a"]["icon"] == "up" and game.buttons()["b"]["icon"] == "down" and game.buttons()["a"]["hold"] and game.buttons()["b"]["hold"], "A and B are both hold buttons with an up and a down arrow.")

	for held: Dictionary in [{"a_down": true}, {"b_down": true}, {"a_down": true, "b_down": true}, {}]:
		game = job()
		for i: int in range(60 * 90):
			game.step(DT, held)
		check(not game.done and game.fill < 1.0, "Holding %s for ninety seconds never finishes it." % [held.keys()])
	game = job()
	game.step(DT, {"a_down": true})
	check(game.pressed_any, "Pressing something is noticed.")

	game = job()
	var before := 0.0
	for i: int in range(60 * 2):
		game.step(DT, {"a_down": game.needle < 0.63, "b_down": game.needle > 0.7})
	before = game.fill
	check(before > 0.3 and not game.done, "Fill grows while the needle is in the green.")
	for i: int in range(60):
		game.step(DT, {"b_down": true})
	check(game.fill < before and game.fill > before - 0.2, "Outside the green the bar drains slowly and never empties at once.")

	game = job()
	var slips := 0
	for i: int in range(60 * 12):
		if "slip" in game.step(DT, {"b_down": true}):
			slips += 1
	check(slips == 1 and game.bad_left >= 0.0, "Pinning the needle to an end counts once.")
	game = job()
	game.step(DT, {"b_down": true})
	for i: int in range(60 * 3):
		game.step(DT, {"b_down": true})
	check(game.edge() == "" and game.shake() == 0.0, "The slip shake settles.")

	game = job()
	for i: int in range(60 * 20):
		game.step(DT, {"a_down": (i / 120) % 2 == 0, "b_down": (i / 120) % 2 == 1})
		if game.slips >= Game.EASE_AFTER:
			break
	check(game.eased and game.zone().y - game.zone().x > Game.ZONE.y - Game.ZONE.x, "After three slips in a row the green gets wider.")
	play(game)
	check(game.done, "A job that was eased can be won.")

	var held_open := Game.new()
	held_open.start(7)
	for i: int in range(120):
		held_open.step(DT, {"a_down": true, "b_down": true})
	check(not held_open.pressed_any, "Buttons already down when the panel opens do nothing until they are let go.")
	held_open.step(DT, {})
	held_open.step(DT, {"a_down": true})
	check(held_open.pressed_any, "They count again after a release.")

	var one := job(3)
	var two := job(3)
	var same := true
	for i: int in range(600):
		one.step(DT, {"a_down": one.needle < 0.63})
		two.step(DT, {"a_down": two.needle < 0.63})
		same = same and is_equal_approx(one.needle, two.needle)
	check(same, "The same seed gives the same drift.")
	check(not is_equal_approx(job(3)._phase, job(4)._phase), "A different seed gives a different drift.")
	check(job().summary().contains("Needle") and job().summary().contains("Bar"), "The panel has a spoken summary.")
	print("HOLD_PRESSURE_TEST_COMPLETE: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		print("FAIL: " + message)
