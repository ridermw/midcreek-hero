extends SceneTree

const Game = preload("res://game/mini_games/sweep_flames.gd")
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


# Sprays in short bursts while the nozzle is over a burning flame and lets go in between. Returns the seconds it took.
func play(game: Game, limit := 40.0) -> float:
	var time := 0.0
	while not game.done and time < limit:
		var under := game.flame_under()
		game.step(DT, {"b_down": under >= 0 and game.heights[under] > 0.0 and game.tank > 0.06 and not game.dry})
		time += DT
	return time


# A full row of tall flames, so a wasteful player cannot win by accident.
func relight(game: Game) -> void:
	for i: int in range(Game.FLAMES):
		game.heights[i] = 1.0


# Holds B until the tank is dry, then lets go long enough to refill.
func waste_a_tank(game: Game) -> void:
	relight(game)
	for i: int in range(60 * 3):
		game.step(DT, {"b_down": true})
		relight(game)
	for i: int in range(60 * 2):
		game.step(DT, {})


func run() -> void:
	var slowest := 0.0
	var fastest := INF
	var all_won := true
	for seed_value: int in range(1, 41):
		var game := job(seed_value)
		var took := play(game)
		all_won = all_won and game.done and game.mistakes == 0
		slowest = maxf(slowest, took)
		fastest = minf(fastest, took)
	check(all_won, "Short bursts over the flames put them all out, whatever the start.")
	check(fastest >= 3.0 and slowest <= 8.0, "A careful run takes a few seconds, never instant.")

	var game := job()
	var tank := game.tank
	game.step(DT, {"b_down": true})
	check(game.spraying and game.tank < tank, "Holding B sprays and empties the tank.")
	var turned := game.direction
	game.step(DT, {"a_pressed": true})
	check(game.direction == -turned, "A turns the nozzle around.")

	for held: Dictionary in [{"b_down": true}, {}, {"b_down": true, "a_pressed": true}]:
		game = job()
		for i: int in range(60 * 90):
			game.step(DT, held)
		check(not game.done and game.burning() > 0, "Holding %s for ninety seconds never puts the fire out." % [held.keys()])
	for seed_value: int in range(1, 21):
		game = job(seed_value)
		for i: int in range(60 * 90):
			game.step(DT, {"b_down": true})
		check(not game.done, "Holding B for ever never wins, seed %d." % seed_value)

	game = job()
	for i: int in range(60 * 6):
		game.step(DT, {"b_down": true})
	check(game.dry and game.tank == 0.0 and not game.spraying, "Holding B empties the tank and then nothing comes out.")
	var left := game.heights.duplicate()
	for i: int in range(60):
		game.step(DT, {"b_down": true})
	var regrown := true
	for i: int in range(Game.FLAMES):
		regrown = regrown and game.heights[i] >= left[i]
	check(regrown, "An empty tank puts out nothing, and the flames only grow back.")

	game = job()
	for i: int in range(60 * 6):
		game.step(DT, {"b_down": true})
	for i: int in range(20):
		game.step(DT, {})
	check(game.tank > 0.0 and game.dry, "Letting go refills the tank, and it stays off until there is a little water.")
	for i: int in range(120):
		game.step(DT, {})
	check(game.tank == 1.0 and not game.dry, "A full tank sprays again.")
	game.step(DT, {"b_down": true})
	check(game.spraying, "Spraying works again after a refill.")

	game = job()
	for i: int in range(60 * 2):
		game.step(DT, {"b_down": true})
	var low := game.tank
	for i: int in range(30):
		game.step(DT, {"b_down": true, "a_pressed": true})
	check(game.tank < low, "Turning the nozzle does not refill the tank; only letting go of B does.")

	game = job(3)
	var heights := game.heights.duplicate()
	for i: int in range(60 * 3):
		game.step(DT, {})
	var grown := true
	for i: int in range(Game.FLAMES):
		grown = grown and game.heights[i] >= heights[i]
	check(grown and not game.done, "With no input the flames stay and slowly grow back.")

	game = job(3)
	game.nozzle = 2.0
	game.direction = 1.0
	var over := game.heights[2]
	for i: int in range(15):
		game.step(DT, {"b_down": true})
	check(game.heights[2] < over - 0.2, "Spraying while the nozzle is over a flame brings it down.")
	game = job(3)
	game.nozzle = 0.0
	game.direction = -1.0
	var far := game.heights[4]
	for i: int in range(10):
		game.step(DT, {"b_down": true})
	check(game.heights[4] >= far, "Spraying away from a flame does not touch it.")

	game = job()
	var easy_at := 0
	for round: int in range(4):
		waste_a_tank(game)
		if game.eased and easy_at == 0:
			easy_at = round + 1
	check(easy_at == Game.EASE_AFTER and game.reach() > Game.REACH, "Running the tank dry is a mistake, and after three in a row the spray reaches further.")
	game.start(7)
	game.step(DT, {})
	for round: int in range(2):
		waste_a_tank(game)
	check(game.mistakes == 2 and not game.eased, "Two dry tanks do not ease it yet.")
	var good := false
	for i: int in range(60 * 10):
		var under := game.flame_under()
		var want := under >= 0 and game.heights[under] > 0.0 and game.tank > 0.06 and not game.dry
		game.step(DT, {"b_down": want})
		if game.mistakes == 0:
			good = true
			break
	check(good, "A good burst that is let go of in time starts the count again.")
	game.start(7)
	game.step(DT, {})
	for round: int in range(3):
		waste_a_tank(game)
	check(game.eased, "Three dry tanks ease it.")
	play(game)
	check(game.done, "An eased game can be won.")

	var last_drop := job()
	last_drop.step(DT, {})
	for i: int in range(Game.FLAMES):
		last_drop.heights[i] = 0.0
	last_drop.heights[2] = 0.01
	last_drop.nozzle = 2.0
	last_drop.direction = 0.0
	last_drop.tank = 0.001
	last_drop.step(DT, {"b_down": true})
	check(last_drop.done and last_drop.mistakes == 0 and last_drop.edge() == "good", "Using the last drop to put out the last flame is a win, not a mistake.")

	var quick := Game.new()
	quick.start(7)
	quick.step(DT, {"b_down": true, "b_pressed": true})
	check(quick.pressed_any and quick.spraying, "A fresh press counts even if the release between ticks was missed.")

	var held_open := Game.new()
	held_open.start(7)
	for i: int in range(120):
		held_open.step(DT, {"b_down": true})
	check(not held_open.pressed_any and not held_open.spraying and held_open.tank == 1.0, "A button already down when the panel opens does nothing until it is let go.")
	held_open.step(DT, {})
	held_open.step(DT, {"b_down": true})
	check(held_open.pressed_any and held_open.spraying, "It sprays after a release.")

	var quick_press := Game.new()
	quick_press.start(7)
	quick_press.step(DT, {"b_down": true})
	quick_press.step(DT, {"b_down": true, "b_pressed": true})
	check(quick_press.pressed_any and quick_press.spraying, "A fresh B press arms spray even if no up sample reaches the panel.")

	var one := job(3)
	var two := job(3)
	var same := true
	for i: int in range(600):
		one.step(DT, {"b_down": (i / 40) % 2 == 0})
		two.step(DT, {"b_down": (i / 40) % 2 == 0})
		same = same and is_equal_approx(one.nozzle, two.nozzle) and one.heights == two.heights
	check(same, "The same seed gives the same flames and sweep.")
	check(job(3).heights != job(4).heights or not is_equal_approx(job(3).nozzle, job(4).nozzle), "A different seed gives a different start.")

	game = job()
	check(game.buttons()["a"]["icon"] == "turn" and game.buttons()["b"]["icon"] == "spray" and game.buttons()["b"]["hold"] and not game.buttons()["a"]["hold"], "A turns and B is a hold button for the spray.")
	check(game.summary().contains("Tank") and game.summary().contains("Flames burning"), "The panel has a spoken summary that names the flames still burning.")
	var spoken := game.summary()
	var steady := true
	for i: int in range(120):
		game.step(DT, {})
		steady = steady and game.summary() == spoken
	check(steady, "The spoken summary does not change while the nozzle only sweeps.")
	check(game.buttons()["b"]["ring"] == "inside", "The spray button shows a hold ring inside its outline.")
	for i: int in range(60 * 6):
		game.step(DT, {"b_down": true})
	check(game.dry and game.edge() == "" and game.shake() == 0.0, "The shake settles on its own.")
	game = job()
	relight(game)
	for i: int in range(60 * 3):
		game.step(DT, {"b_down": true})
		relight(game)
		if game.dry:
			break
	check(game.edge() == "bad" and game.shake() > 0.0 and game.buttons()["b"]["ring"] == "", "An empty tank is marked as a mistake and the spray button loses its ring.")
	for i: int in range(60):
		game.step(DT, {})
	check(game.edge() == "" and game.shake() == 0.0, "The shake settles on its own.")
	print("SWEEP_FLAMES_TEST_COMPLETE: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		print("FAIL: " + message)
