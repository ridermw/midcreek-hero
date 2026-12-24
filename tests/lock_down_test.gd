extends SceneTree

const Game = preload("res://game/mini_games/lock_down.gd")
const DT := 1.0 / 60.0

var checks: int = 0
var failures: int = 0


func _initialize() -> void:
	run.call_deferred()


func job(seed_value := 7) -> Game:
	var game := Game.new()
	game.start(seed_value)
	return game


# Presses B when the marker is on the notch. Returns the seconds it took.
func play(game: Game, limit := 40.0) -> float:
	var time := 0.0
	while not game.done and time < limit:
		game.step(DT, {"b_pressed": game.distance() < 0.12})
		time += DT
	return time


# One frame of pressing B, then a frame of nothing.
func press(game: Game, input: Dictionary) -> Array[String]:
	var events := game.step(DT, input)
	game.step(DT, {})
	return events


func run() -> void:
	var slowest := 0.0
	var fastest := INF
	var all_won := true
	for seed_value: int in range(1, 41):
		var game := job(seed_value)
		var took := play(game)
		all_won = all_won and game.done and game.misses == 0
		slowest = maxf(slowest, took)
		fastest = minf(fastest, took)
	check(all_won, "Pressing B when the marker crosses the notch locks all three bolts, whatever the notches.")
	check(slowest <= 6.0 and fastest > 0.5, "Three bolts take a few seconds, never none.")

	var game := job()
	check(game.buttons()["a"]["icon"] == "swap" and game.buttons()["b"]["icon"] == "stop", "A flips the direction and B tightens.")
	check(game.notches.size() == 3 and game.notches.min() >= 1.0 and game.notches.max() <= 5.0, "Each bolt has a notch.")
	var slow_speed := game.speed()
	game.bolt = 1
	var mid_speed := game.speed()
	game.bolt = 2
	check(mid_speed > slow_speed and game.speed() > mid_speed, "Each bolt is a little faster than the last.")

	game = job()
	game.step(DT, {"a_pressed": true})
	for i: int in range(10):
		game.step(DT, {})
	check(game.direction < 0.0 and game.angle > PI, "A flips the direction.")

	for direction: float in [1.0, -1.0]:
		game = job()
		game.direction = direction
		var cue_distance := Game.NEAR_SECONDS * game.speed() + game.window()
		var half_step := game.speed() * DT * 0.5
		game.angle = fposmod(game.notches[game.bolt] - direction * (cue_distance - half_step), TAU)
		var cue_events := game.step(DT, {})
		check("near" in cue_events and game.distance() > game.window(), "The marker gives a timing cue before the notch in either direction.")
		var cue_count := 1
		for i: int in range(60):
			if "near" in game.step(DT, {}):
				cue_count += 1
		check(cue_count == 1, "The marker gives one timing cue per approach.")

	game = job()
	var cue_distance := Game.NEAR_SECONDS * game.speed() + game.window()
	game.angle = fposmod(game.notches[game.bolt] - cue_distance + game.speed() * DT * 0.5, TAU)
	check("near" in game.step(DT, {}), "The marker cues an approach before a direction change.")
	var flip_events := game.step(DT, {"a_pressed": true})
	check("flip" in flip_events and "near" not in flip_events, "Flipping away from a notch does not repeat its cue.")
	var reverse_cues := 0
	for i: int in range(60 * 4):
		if "near" in game.step(DT, {}):
			reverse_cues += 1
			break
	check(reverse_cues == 1, "Flipping direction cues the next approach from the other side.")

	game = job()
	game.angle = 0.0
	var events := game.step(DT, {"b_pressed": true})
	check("miss" in events and game.bolt == 0 and game.edge() == "bad" and game.shake() > 0.0, "Pressing away from the notch misses and shakes the frame.")
	game.step(DT, {"b_pressed": true})
	check(game.misses == 1, "Presses during the moment after a miss do not count.")
	game.step(1.0, {})
	check(game.edge() == "" and game.shake() == 0.0, "The miss shake settles.")

	game = job()
	play_one(game)
	game.angle = fposmod(game.notches[1] + PI, TAU)
	var events_after := press(game, {"b_pressed": true})
	check(game.bolt == 1 and "miss" in events_after, "A miss does not undo a finished bolt.")

	for held: Dictionary in [{"a_down": true}, {"b_down": true}, {"a_down": true, "b_down": true}, {}]:
		game = job()
		for i: int in range(60 * 90):
			game.step(DT, held)
		check(not game.done and game.bolt == 0 and game.misses == 0, "Holding %s for ninety seconds never finishes it." % [held.keys()])
	for flip_only: bool in [true, false]:
		game = job()
		for i: int in range(60 * 30):
			game.step(DT, {"a_pressed": i % 2 == 0} if flip_only else {})
		check(not game.done, "Flipping the direction forever never finishes it.")

	game = job()
	var first_window: float = game.window()
	var first_speed: float = game.speed()
	for i: int in range(Game.EASE_AFTER):
		game.angle = fposmod(game.notches[0] + PI, TAU)
		press(game, {"b_pressed": true})
		game.step(1.0, {})
	check(game.eased and game.window() > first_window and game.speed() < first_speed, "After three misses in a row the notch gets wider and the marker slower.")
	play(game)
	check(game.done, "A job that was eased can be won.")

	game = job()
	game.angle = fposmod(game.notches[0] + PI, TAU)
	press(game, {"b_pressed": true})
	game.step(1.0, {})
	play_one(game)
	game.angle = fposmod(game.notches[1] + PI, TAU)
	press(game, {"b_pressed": true})
	game.step(1.0, {})
	check(game.misses == 1 and not game.eased, "A bolt that tightens clears the run of misses.")

	var one := job(3)
	var two := job(3)
	check(one.notches == two.notches and job(3).notches != job(4).notches, "The same seed puts the notches in the same places.")
	check(job().summary().contains("Bolt 1 of 3"), "The panel has a spoken summary.")
	print("LOCK_DOWN_TEST_COMPLETE: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


# Tightens the bolt being turned.
func play_one(game: Game) -> void:
	var target := game.bolt + 1
	for i: int in range(60 * 10):
		game.step(DT, {"b_pressed": game.distance() < 0.12})
		if game.bolt >= target:
			return


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		print("FAIL: " + message)
