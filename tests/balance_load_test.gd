extends SceneTree

const Game = preload("res://game/mini_games/balance_load.gd")
const DT := 1.0 / 60.0

var checks: int = 0
var failures: int = 0


func _initialize() -> void:
	run.call_deferred()


func job(seed_value := 7) -> Game:
	var game := Game.new()
	game.start(seed_value)
	return game


func send(game: Game, to_right: bool) -> Array[String]:
	var events := game.step(DT, {"a_pressed": to_right, "b_pressed": not to_right})
	game.step(DT, {})
	return events


func trip_once(game: Game) -> void:
	for i: int in range(Game.BLOCKS):
		if "trip" in send(game, true):
			return


# Every block goes to the lighter side.
func play_well(game: Game) -> void:
	while not game.done and game.placed < Game.BLOCKS:
		send(game, game.left > game.right)


func run() -> void:
	var game := job()
	play_well(game)
	check(game.done and game.trips == 0 and game.edge() == "good", "Placing eight blocks within three of each other wins.")
	check(game.buttons()["a"]["icon"] == "right" and game.buttons()["b"]["icon"] == "left", "A sends right and B sends left.")

	game = job()
	var events := send(game, true)
	check(events == ["place"] and game.right == game.queue[0] and game.placed == 1, "A block lands on the chosen side.")
	game = job()
	send(game, false)
	check(game.left == game.queue[0] and game.right == 0, "B sends the block left.")

	game = job()
	var tripped := false
	for i: int in range(Game.BLOCKS):
		if "trip" in send(game, true):
			tripped = true
			break
	check(tripped and not game.done and game.placed == 0 and game.left == 0 and game.right == 0, "Everything to one side trips the breaker and clears the blocks.")
	check(game.edge() == "bad" and game.shake() > 0.0, "A trip is shown by the frame and a shake.")
	game.step(1.0, {})
	check(game.edge() == "" and game.shake() == 0.0, "The trip shake settles.")
	send(game, false)
	check(game.placed == 1, "It is ready to start again at once.")

	for to_right: bool in [true, false]:
		game = job()
		for i: int in range(50):
			send(game, to_right)
		check(not game.done and game.trips >= 3, "Sending every block one side never finishes.")

	game = job()
	for i: int in range(200):
		game.step(DT, {"a_down": true, "b_down": true})
	check(not game.done and game.placed == 0 and not game.pressed_any, "Holding or pressing nothing never finishes.")
	game.step(DT, {"a_pressed": true, "b_pressed": true})
	check(game.placed == 1, "Pressing both at once sends one block.")

	game = job()
	var first := game.queue.duplicate()
	for i: int in range(3):
		trip_once(game)
	check(game.trips == 3 and game.eased and game.queue.max() <= 2 and game.queue != first, "After three trips in a row the blocks get smaller.")
	play_well(game)
	check(game.done, "A job that was eased can be won.")

	game = job()
	var again := job()
	check(game.queue == again.queue and Game.blocks(5) == Game.blocks(5) and Game.blocks(5) != Game.blocks(6), "The same seed deals the same blocks.")
	game = job()
	trip_once(game)
	check(game.queue == job().queue and game.placed == 0, "The same blocks come again after a trip.")

	var all_winnable := true
	var all_won := true
	for seed_value: int in range(400):
		for easier: bool in [false, true]:
			var list := Game.blocks(seed_value, easier)
			all_winnable = all_winnable and Game.winnable(list) and list.size() == Game.BLOCKS
		var sample := job(seed_value)
		play_well(sample)
		all_won = all_won and sample.done and sample.trips == 0
	check(all_winnable and all_won, "Whatever blocks come up, the job can be won.")
	var slow := job()
	check(slow.summary().contains("Block 1 of 8"), "The panel has a spoken summary.")
	var upcoming := slow.next_rects()
	var above := not upcoming.is_empty()
	for rect: Rect2 in upcoming:
		above = above and rect.end.y < slow.CENTER.y - 8.0
	check(above, "The next load is drawn above the beam, clear of the support.")
	print("BALANCE_LOAD_TEST_COMPLETE: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		print("FAIL: " + message)
